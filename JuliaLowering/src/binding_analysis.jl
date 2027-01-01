#-------------------------------------------------------------------------------
# Syntactic-block-local dominance analysis to optimize Box allocations.
# Nearly identical (by design) to flisp's `lambda-optimize-vars!` in julia-syntax.scm.
#
# This pass attempts to prove
# (for the special case of assigned-once variables):
#   1. A variable is always defined at every use / capture
#   2. A variable will not be modified anywhere after any capture
#
# Within inner syntactic blocks, an outer assignment effectively "guards" the
# variable so that uses / captures do not taint the "always-defined" status.
#
# A captured variable that is assigned inside a loop but was introduced outside
# of it always violates condition (2), since the next iteration assigns to it
# again. This is so even for straight-line captures (i.e. an assignment followed
# by a capture in the same block), so such a variable is never a candidate.
#
# In the implementation, any variables in `unused` / `live` are considered
# "always-defined- when-used-or-captured-and-only-modified-once-dynamically".
# These variables may temporarily lose their status when considering uses /
# captures in inner blocks, but this is restored later if dominated by an
# outer assignment.

"""
    analyze_def_and_use!(ctx, ex)

Perform tree-based def-use analysis to find captured variables that are assigned
before any closure captures them and not modified afterward. For such variables,
as an abuse of binding flags we can mark them as `unboxed=true` to avoid
unnecessary `Core.Box` allocations during closure conversion.

This is called on the outermost lambda, and recursively processes nested lambdas.
"""
function analyze_def_and_use!(ctx, ex)
    @stm ex begin
        [:lambda _ _ _ body] -> begin
            _analyze_nested_lambdas!(ctx, body)
            _analyze_lambda_vars!(ctx, ex)
        end
        [:toplevel_lambda _ _ _ body] -> begin
            _analyze_nested_lambdas!(ctx, body)
            _analyze_lambda_vars!(ctx, ex)
        end
        [:generated_lambda _ _ _ body] -> begin
            _analyze_nested_lambdas!(ctx, body)
            _analyze_lambda_vars!(ctx, ex)
        end
    end
end

function _analyze_nested_lambdas!(ctx, ex)
    k = head(ex)
    if k === :lambda || k === :toplevel_lambda || k === :generated_lambda
        analyze_def_and_use!(ctx, ex)
    elseif !is_leaf(ex) && !is_quoted(ex)
        for child in children(ex)
            _analyze_nested_lambdas!(ctx, child)
        end
    end
end

# At each label and forward goto, remember just the captures between
# their declaration and their single store. Allocate only on demand.
mutable struct JumpState
    const labels::Dict{NameKey,Set{IdTag}}
    const forward::Dict{NameKey,Vector{Set{IdTag}}}
    const boxes::Set{IdTag}
    backedge::Bool
    JumpState() = new(Dict{NameKey,Set{IdTag}}(), Dict{NameKey,Vector{Set{IdTag}}}(),
                      Set{IdTag}(), false)
end

"""
    DefUseState

State for def-use analysis (flisp-compatible tables for tracking variable def and use).

Fields:
- `unused`: candidate variables not yet used (read) in current block
- `live`: variables that have been assigned in current block
- `seen`: all variables we've seen assigned
- `decl`: variables scoped in current scope (via `local` or an argument)
- `decl_outside_loop`: variables scoped in scope outside loop (via `local` or an argument)
- `args`: argument variables (never undefined, special handling in mark_used!)
- `captured`: variables captured by any closure (special handling in assign!)
- `nbreaks`: number of break nodes visited in this lambda
- `jumps`: declarations and stores crossed by symbolic jumps
- `in_loop`: visiting the body or test of a loop
"""
mutable struct DefUseState
    const lambda_id::ScopeId
    const unused::Set{IdTag}
    const live::Set{IdTag}
    const seen::Set{IdTag}
    decl::Set{IdTag}
    decl_outside_loop::Set{IdTag}
    const args::Set{IdTag}
    const captured::Set{IdTag}
    nbreaks::Int
    jumps::Union{Nothing,JumpState}
    in_loop::Bool

    function DefUseState(lambda_id, ctx, candidates)
        unused = copy(candidates)
        live = Set{IdTag}()
        seen = Set{IdTag}()
        decl = Set{IdTag}()
        decl_outside_loop = Set{IdTag}()
        args = Set{IdTag}()
        captured = Set{IdTag}()
        # Initialize decl and args with arguments since they're implicitly declared outside any loop
        for id in candidates
            binfo = get_binding(ctx, id)
            if binfo.kind == :argument
                push!(decl, id)
                push!(args, id)
            end
            binfo.is_captured && push!(captured, id)
        end
        return new(lambda_id, unused, live, seen, decl, decl_outside_loop, args, captured, 0, nothing, false)
    end
end

# At CFG merge points, we lose certainty about which path was taken,
# so variables assigned in one branch may not have been assigned.
# Move live variables back to unused to require re-assignment.
# NOTE: This is NOT needed at branch points (return/break/goto) because
# code after them is unreachable - only at merge points (if/while/label).
function du_kill!(state::DefUseState)
    union!(state.unused, state.live)
    empty!(state.live)
end

# Restore live to a previous state, moving new additions back to unused
function du_restore!(state::DefUseState, prev)
    for id in state.live
        if !(id in prev)
            push!(state.unused, id)
        end
    end
    empty!(state.live)
    union!(state.live, prev)
end

# At the beginning of a loop, move all active decls into the "decl_outside_loop" set.
function du_enter_loop!(state::DefUseState)
    prev_decl_outside_loop = state.decl_outside_loop
    state.decl_outside_loop = state.decl
    state.decl = copy(state.decl)
    return prev_decl_outside_loop
end

# At the end of a loop, restore the previous set of "declared" variables.
function du_leave_loop!(state::DefUseState, prev_decl_outside_loop)
    state.decl = state.decl_outside_loop
    state.decl_outside_loop = prev_decl_outside_loop
end

# When a variable is used (read), remove from unused.
# Note: arguments are only "used" for purposes of this analysis when
# they are captured, since they are never undefined.
function du_mark_used!(state::DefUseState, var_id)
    if var_id in state.unused && !(var_id in state.args)
        delete!(state.unused, var_id)
    end
end

# When a variable is captured by a nested lambda before being assigned
function du_mark_captured!(state::DefUseState, var_id)
    if var_id in state.unused
        delete!(state.unused, var_id)
    end
end

# When a variable is assigned, move from unused to live, unless it is captured
# and declared outside of a loop. Then the assignment may execute again after the
# capture, wherever that is in the loop.
function du_assign!(state::DefUseState, var_id)
    if var_id in state.unused
        if !(var_id in state.captured && var_id in state.decl_outside_loop)
            push!(state.live, var_id)
        end
        push!(state.seen, var_id)
        delete!(state.unused, var_id)
    end
end

# Track local declarations for loop handling
function du_declare!(state::DefUseState, var_id)
    if var_id in state.unused
        push!(state.decl, var_id)
    end
end

function du_visit_test!(ctx, state::DefUseState, e)
    k = head(e)
    has_label = false
    if k === :&&
        for term in children(flatten_ex(e))
            has_label |= du_visit!(ctx, state, term)
        end
        return has_label
    elseif k === :block && numchildren(e) >= 1
        for child in children(e)[1:end-1]
            has_label |= du_visit!(ctx, state, child)
        end
        return has_label | du_visit_test!(ctx, state, e[end])
    else
        return du_visit!(ctx, state, e)
    end
end

function du_jumps!(state::DefUseState)
    isnothing(state.jumps) && (state.jumps = JumpState())
    return state.jumps
end

function du_jump!(state::DefUseState, e, islabel)
    isempty(state.captured) && return
    jumps = du_jumps!(state)
    key = NameKey(e)
    if !islabel && haskey(jumps.labels, key)
        # Jumping back past the declaration creates a fresh binding.
        # Only a target between declaration and store can repeat that
        # store for the same binding.
        jumps.backedge = true
        for id in jumps.labels[key]
            id in state.seen && push!(jumps.boxes, id)
        end
        return
    end
    pending = Set{IdTag}()
    for id in state.captured
        id in state.decl && !(id in state.seen) && push!(pending, id)
    end
    if !islabel
        push!(get!(Vector{Set{IdTag}}, jumps.forward, key), pending)
    else
        jumps.labels[key] = pending
        if haskey(jumps.forward, key)
            jumps.backedge |= state.in_loop
            for source in jumps.forward[key]
                # On reentry a forward goto may skip the fresh declaration,
                # or bypass a store and reach an earlier capture via a loop.
                for id in pending
                    id in source || push!(jumps.boxes, id)
                end
                for id in source
                    id in state.seen && push!(jumps.boxes, id)
                end
            end
        end
    end
end

# Returns whether e contained a symboliclabel
function du_visit!(ctx, state::DefUseState, e)
    k = head(e)

    if k == :bindingid
        du_mark_used!(state, syntax_id(e))
        return false

    elseif k == :symboliclabel
        # Must check BEFORE is_leaf since symboliclabel is a leaf node
        du_jump!(state, e, true)
        du_kill!(state)
        return true

    elseif k == :label
        du_kill!(state)
        return false

    elseif k === :break || k === :symbolicgoto
        k === :break && (state.nbreaks += 1)
        k === :symbolicgoto && du_jump!(state, e, false)
        # this kill!() is not required for soundness since these are branch points
        # not merge points, but it's here for parity with flisp
        has_label = k === :break && numchildren(e) >= 2 ? du_visit!(ctx, state, e[2]) : false
        du_kill!(state)
        return has_label

    elseif k == :(=)
        # Visit RHS first, then record assignment
        has_label = du_visit!(ctx, state, e[2])
        lhs = e[1]
        if head(lhs) == :bindingid
            # A local type declaration is deferred until a store. Its
            # closures see the RHS effects, even for a store textually
            # before the declaration.
            b = get_binding(ctx, lhs)
            if b.kind in (:local, :argument) && !isnothing(b.type) &&
                    !getmeta(e[2], :preconverted, false)
                has_label |= du_visit!(ctx, state, binding_type_ex(ctx, b))
            end
            du_assign!(state, syntax_id(lhs))
        end
        return has_label

    elseif k == :lambda
        # Check captures from nested lambda
        for (id, is_capt) in lambda_bindings(e[1]).locals_capt
            if is_capt
                du_mark_captured!(state, id)
            end
        end
        # Don't recurse into nested lambdas - they have their own analysis
        return false

    elseif k == :local
        # Track local declarations for loop handling
        # Note: For typed locals like `local x::T`, the :local node only
        # contains the BindingId after desugaring. The type info is in
        # a separate :decl node. So we only need to handle :bindingid here.
        for child in children(e)
            if head(child) == :bindingid
                du_declare!(state, syntax_id(child))
            end
        end
        return false

    elseif k == :decl
        # Only global declarations evaluate their type here.
        if numchildren(e) >= 2
            # The type is evaluated at assignments, not at the declaration.
            # A jump in it can go back even to a later label.
            if contains_unquoted(t -> head(t) in (:symboliclabel, :symbolicgoto), e[2])
                jumps = du_jumps!(state)
                union!(jumps.boxes, state.captured)
                jumps.backedge = true
            end
            if head(e[1]) === :bindingid && get_binding(ctx, e[1]).kind === :global
                return du_visit!(ctx, state, e[2])
            end
        end
        return false

    elseif k == :function_decl
        # [function_decl] defines and instantiates the closure type
        @assert head(e[1]) == :bindingid
        func_id = syntax_id(e[1])
        func_id in state.seen && return false
        ck = ClosureKey(func_id, state.lambda_id)
        if haskey(ctx.closure_bindings, ck)
            for lam in ctx.closure_bindings[ck].lambdas
                for (id, capt) in lam.locals_capt
                    capt && du_mark_captured!(state, id)
                end
            end
        end
        return false

    elseif k == :method_defs
        # XXX: the assignment is executed after the body, but flisp also makes
        # the mistake of modelling the assignment as dominating the body, so we
        # introduce boxes if it's corrected.
        if head(e[1]) === :bindingid
            du_assign!(state, syntax_id(e[1]))
        end
        has_label = false
        for child in children(e)
            has_label |= du_visit!(ctx, state, child)
        end
        return has_label

    elseif k == :no_method_defs
        du_assign!(state, syntax_id(e[1]))
        return false

    elseif k == :return
        has_label = numchildren(e) >= 1 ? du_visit!(ctx, state, e[1]) : false
        du_kill!(state) # not necessary, but included for flisp parity
        return has_label

    elseif k === :&& || k === :||
        prevs = Set{IdTag}[]
        has_label = false
        for (i, term) in enumerate(children(flatten_ex(e)))
            if i > 1
                push!(prevs, copy(state.live))
                du_kill!(state)
            end
            has_label |= du_visit!(ctx, state, term)
        end
        while !isempty(prevs)
            du_kill!(state)
            prev = pop!(prevs)
            has_label || du_restore!(state, prev)
        end
        return has_label

    elseif k === :if || k === :elseif || k === :trycatchelse || k === :tryfinally
        prev = copy(state.live)
        has_label = false
        for (i, child) in enumerate(children(e))
            has_label |= i == 1 && (k === :if || k === :elseif) ?
                du_visit_test!(ctx, state, child) : du_visit!(ctx, state, child)
            du_kill!(state)
        end
        if has_label
            # If there's a label inside, we could have skipped a prior
            # variable initialization
            return true
        else
            du_restore!(state, prev)
            return false
        end

    elseif k === :_while || k === :_do_while
        prev = copy(state.live)
        old_decl = du_enter_loop!(state)
        in_loop = state.in_loop
        state.in_loop = true
        has_label = false
        for (i, child) in enumerate(children(e))
            has_label |= i == 1 && k === :_while ?
                du_visit_test!(ctx, state, child) : du_visit!(ctx, state, child)
        end
        du_leave_loop!(state, old_decl)
        state.in_loop = in_loop
        if has_label
            du_kill!(state)
            return true
        else
            du_restore!(state, prev)
            return false
        end

    elseif k == :symbolicblock
        # Skip the first child (break target label) - it's not a @goto target
        prev = copy(state.live)
        nbreaks = state.nbreaks
        has_label = false
        for child in children(e)[2:end]
            has_label |= du_visit!(ctx, state, child)
        end
        # Without a break or a jump target the block just falls through.
        # A break even in a nested block could target this one.
        if has_label || state.nbreaks != nbreaks
            du_kill!(state)
            has_label || du_restore!(state, prev)
        end
        return has_label

    elseif is_leaf(e) || is_quoted(e) ||
        k in (:local, :always_defined, :meta, :inbounds, :boundscheck, :noinline,
              :loopinfo, :decl, :with_static_parameters, :toplevel_butfirst, :global,
              :globalref, :constdecl, :atomic, :toplevel, :module, :error,
              :gc_preserve_begin, :gc_preserve_end, :export, :public, :inline)

        # Forms that don't interact with locals or affect control flow (likely more than is necessary).
        # flisp: `lambda-opt-ignored-exprs`
        return false

    else
        has_label = false
        for child in children(e)
            has_label |= du_visit!(ctx, state, child)
        end
        return has_label
    end
end

function _analyze_lambda_vars!(ctx::VariableAnalysisContext, ex)
    candidates = Set{IdTag}()
    generated = nothing
    for (id, from_outer_lambda) in lambda_bindings(ex[1]).locals_capt
        b = get_binding(ctx, id)
        from_outer_lambda && continue
        # The emitted code can assign a binding captured by the return
        # annotation. We cannot see that assignment in the fallback body.
        if b.kind in (:argument, :local) && b.is_captured
            if isnothing(generated)
                generated = false
                for stmt in children(ex[4])
                    head(stmt) === :meta || continue
                    ids = getmeta(stmt, :generated_locals, nothing)
                    if !isnothing(ids)
                        generated = ids::Vector{IdTag}
                        break
                    end
                end
            end
            if generated !== false && (b.kind === :argument || id in generated)
                b.is_assigned = true
                b.is_assigned_once = false
            end
        end
        if b.is_assigned_once && b.kind in (:local, :argument)
            push!(candidates, id)
        end
    end
    isempty(candidates) && return

    state = DefUseState(lambda_bindings(ex[1]).scope_id, ctx, candidates)
    @stm ex begin
        [:lambda _ _ _ body] -> du_visit!(ctx, state, body)
        [:toplevel_lambda _ _ _ body] -> du_visit!(ctx, state, body)
        [:generated_lambda _ _ _ body] -> du_visit!(ctx, state, body)
    end

    jumps = state.jumps
    may_repeat(id) = !isnothing(jumps) && jumps.backedge && id in jumps.boxes
    for id in union(state.live, state.unused)
        if id in state.seen
            b = get_binding(ctx, id)
            b.unboxed = !may_repeat(id)
            b.is_always_defined = true
        end
    end

    # A single (scope-dominating) assignment implies unboxed even if we gave up above
    for id in candidates
        b = get_binding(ctx, id)
        # XXX: This uses is-always-defined to imply that the assignment is defined
        #      everywhere in its scope, which then implies that the one definition
        #      executes only once dynamically.
        #      (i.e. it forbids single-assignment to `x` in an inner loop)
        #
        #      If this flag becomes broader and only considers definedness-at-use
        #      then this check (taken from `julia-syntax.scm`) becomes unsound.
        if b.kind === :local && b.is_always_defined && b.is_assigned_once
            b.unboxed = !may_repeat(id)
        end
    end
end

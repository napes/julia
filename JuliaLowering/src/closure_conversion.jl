struct ClosureInfo
    closure_key::ClosureKey
    # Global name of the type of the closure
    type_name::SyntaxTree
    # Names of fields for use with getfield, in order
    field_names::Vector{SyntaxTree}
    # Map from the original BindingId of closed-over vars to the index of the
    # associated field in the closure type.
    field_inds::Dict{IdTag,Int}
    capt_sp::Vector{SyntaxTree}
end

mutable struct ClosureConversionCtx <: AbstractLoweringContext
    const bindings::Bindings
    const mod::Module
    const closure_bindings::Dict{ClosureKey,ClosureBindings}
    const capture_rewriting::Union{Nothing,ClosureInfo,
                                   Vector{SyntaxTree}}
    const top_bindings::LambdaBindings
    const lambda_bindings::LambdaBindings
    const sp_typevars::Dict{IdTag, IdTag}
    # True if we're in a section of code which preserves top-level sequencing
    # such that closure types can be emitted inline with other code.
    const toplevel::Bool
    # toplevel, or contained by method_defs and no lambda within it
    const lifted::Bool
    # True if this expression should not have toplevel effects, namely, it
    # should not declare the globals it references.  This allows generated
    # functions to refer to globals that have already been declared, without
    # triggering the "function body AST not pure" error.
    const toplevel_pure::Bool
    const toplevel_stmts::Vector{SyntaxTree}
    const closure_infos::Dict{ClosureKey,ClosureInfo}
    # Populated with function_decl, then unpopulated with the first
    # corresponding method_defs
    const closure_structs::Dict{ClosureKey,SyntaxTree}
    # Per expansion of a deferred type. An entry marks a closure constructed
    # here, and is true if a previous expansion already lifted its methods.
    const deferred::Union{Nothing,Dict{IdTag,Bool}}
    # Shared declarations for top-level locals must precede any branch
    # that might be the first to use them.
    const deferred_stmts::Vector{SyntaxTree}
end

function current_lambda_bindings(ctx::ClosureConversionCtx)
    ctx.lifted ? ctx.top_bindings : ctx.lambda_bindings
end

# Access captured variable from inside a closure
function captured_var_access(ctx, ex)
    cap_rewrite = ctx.capture_rewriting
    if cap_rewrite isa ClosureInfo
        field_sym = cap_rewrite.field_names[cap_rewrite.field_inds[syntax_id(ex)]]
        @ast ctx ex [:call
            "getfield"::core
            binding_ex(ctx, current_lambda_bindings(ctx).self)
            field_sym
        ]
    else
        interpolations = cap_rewrite
        @jl_assert !isnothing(cap_rewrite) ex
        if isempty(interpolations) || !is_same_identifier_like(interpolations[end], ex)
            push!(interpolations, ex)
        end
        @ast ctx ex [:captured_local length(interpolations)::value]
    end
end

# A closure in a deferred type has one definition, even if different
# lambdas read or write the variable. Construct its value at each use,
# since the first use need not dominate the others.
function convert_local_type(ctx, b)
    type = binding_type_ex(ctx, b)
    if isempty(ctx.closure_bindings) || !contains_unquoted(t -> head(t) === :function_decl, type)
        return _convert_closures(ctx, type)
    end
    is_top = b.lambda_id == ctx.top_bindings.scope_id
    stmts = is_top ? SyntaxList() : ctx.toplevel_stmts
    type_ctx = ClosureConversionCtx(
        ctx.bindings, ctx.mod, ctx.closure_bindings, ctx.capture_rewriting,
        ctx.top_bindings, ctx.lambda_bindings, ctx.sp_typevars,
        false, ctx.lifted, ctx.toplevel_pure, stmts,
        ctx.closure_infos, ctx.closure_structs, Dict{IdTag,Bool}(),
        is_top ? stmts : ctx.deferred_stmts)
    converted = _convert_closures(type_ctx, type)
    if !is_top
        converted
    elseif !uses_top_local(ctx, stmts)
        append!(ctx.deferred_stmts, stmts)
        converted
    # At the start of the thunk, its variables have no values yet for the signatures
    elseif ctx.toplevel
        @ast ctx type [:block stmts... converted]
    else
        append!(ctx.toplevel_stmts, stmts)
        converted
    end
end

# Do these statements read a variable of the top-level thunk that they don't assign?
function uses_top_local(ctx, stmts)
    used, assigned = Set{IdTag}(), Set{IdTag}()
    foreach(ex -> find_top_locals!(used, assigned, ctx, ex), stmts)
    return !issubset(used, assigned)
end

function find_top_locals!(used, assigned, ctx, ex)
    if head(ex) === :bindingid
        b = get_binding(ctx, ex)
        b.kind === :local && b.lambda_id == ctx.top_bindings.scope_id && push!(used, b.id)
    elseif head(ex) === :(=) && head(ex[1]) === :bindingid
        push!(assigned, syntax_id(ex[1]))
        find_top_locals!(used, assigned, ctx, ex[2])
    elseif !is_leaf(ex) && head(ex) !== :lambda
        foreach(e -> find_top_locals!(used, assigned, ctx, e), children(ex))
    end
end

function get_box_contents(ctx::ClosureConversionCtx, var, box_ex)
    b = get_binding(ctx, var)
    box = ssavar(ctx, box_ex)
    undef_var = new_local_binding(ctx, var, b.name; is_used_undef=true)
    box_access =
        @ast ctx var [:call "getfield"::core box "contents"::symbol]
    if !isnothing(b.type)
        box_access = @ast ctx var [:call
            "typeassert"::core
            box_access
            renumber_assigned_ssavalues(ctx, convert_local_type(ctx, b))
        ]
    end
    @ast ctx var [:block
        [:(=) box box_ex]
        # Lower in an UndefVar check to a similarly named variable
        # (ref #20016) so that closure lowering Box introduction
        # doesn't impact the error message and the compiler is expected
        # to fold away the extraneous null check
        #
        # TODO: Ideally the runtime would rely on provenance info for
        # this error and we can remove the isdefined check.
        [:if [:call "isdefined"::core box "contents"::symbol]
            (::tombstone)
            [:block [:newvar undef_var] undef_var]]
        box_access
    ]
end

# Convert `ex` to `type` by calling `convert(type, ex)` when necessary.
#
# Used for converting the right hand side of an assignment to a typed local or
# global and for converting the return value of a function call to the declared
# return type.
function convert_for_type_decl(ctx, srcref, ex, type, do_typeassert)
    # Use a slot to permit union-splitting this in inference
    tmp = new_local_binding(ctx, srcref, "tmp", is_always_defined=true)

    @ast ctx srcref [:block
        type_tmp := renumber_assigned_ssavalues(ctx, type)
        [:(=) tmp ex]
        [:if
            [:call "isa"::core tmp type_tmp]
            (::nothing)
            [:(=)
                tmp
                if do_typeassert
                    [:call
                        "typeassert"::core
                        [:call "convert"::top type_tmp tmp]
                        type_tmp
                    ]
                else
                    [:call "convert"::top type_tmp tmp]
                end
            ]
        ]
        tmp
    ]
end

# TODO: Avoid producing redundant calls to declare_global
function make_globaldecl(ctx, src_ex, mod, name, strong=false, type=nothing)
    decl = @ast ctx src_ex [:block
        [:call
            "declare_global"::core
            mod::value name::symbol strong::value
            type
        ]
        (::latestworld)
        (::nothing)
    ]
    ctx.toplevel_pure && return newleaf(decl, :tombstone)
    if !ctx.toplevel
        push!(ctx.toplevel_stmts, decl)
        newleaf(decl, :tombstone)
    else
        return decl
    end
end

function convert_global_assignment(ctx, ex, var, rhs0)
    binfo = get_binding(ctx, var)
    @jl_assert binfo.kind == :global ex var
    stmts = SyntaxList()
    decl = make_globaldecl(ctx, ex, binfo.mod, binfo.name, true)
    if head(decl) !== :tombstone
        push!(stmts, decl)
    end
    rhs1 = if is_simple_atom(ctx, rhs0)
        rhs0
    else
        tmp = ssavar(ctx, rhs0)
        push!(stmts, @ast ctx rhs0 [:(=) tmp rhs0])
        tmp
    end
    rhs = if binfo.is_const && isnothing(binfo.type)
        # const global assignments without a type declaration don't need us to
        # deal with the binding type at all.
        rhs1
    else
        type_var = ssavar(ctx, ex, "binding_type")
        push!(stmts, @ast ctx ex [:(=)
            type_var
            [:call
                "get_binding_type"::core
                binfo.mod::value
                binfo.name::symbol
            ]
        ])
        do_typeassert = false # Global assignment type checking is done by the runtime
        convert_for_type_decl(ctx, ex, rhs1, type_var, do_typeassert)
    end
    push!(stmts, @ast ctx ex [:(=) var rhs])
    @ast ctx ex [:block
        stmts...
        rhs1
    ]
end

# Convert assignment to a closed variable to a `setfield!` call and generate
# `convert` calls for variables with declared types.
#
# When doing this, the original value needs to be preserved, to ensure the
# expression `a=b` always returns exactly `b`.
function convert_assignment(ctx, ex)
    var = ex[1]
    rhs0 = _convert_closures(ctx, ex[2])
    if head(var) == :placeholder
        return @ast ctx ex [:(=) var rhs0]
    end
    @jl_assert head(var) == :bindingid ex
    binfo = get_binding(ctx, var)
    if binfo.kind == :global
        convert_global_assignment(ctx, ex, var, rhs0)
    else
        @jl_assert binfo.kind in (:local, :argument, :typevar) ex
        boxed = is_boxed(binfo)
        # A filtered generator packs converted values. This marker belongs
        # to one use of the unpacked value, never to later writes to var.
        needs_conversion = !isnothing(binfo.type) && !getmeta(ex[2], :preconverted, false)
        if !needs_conversion && !boxed
            @ast ctx ex [:(=) var rhs0]
        else
            # Typed local
            tmp_rhs0 = ssavar(ctx, rhs0)
            rhs = !needs_conversion ? tmp_rhs0 :
                convert_for_type_decl(
                    ctx, ex, tmp_rhs0,
                    convert_local_type(ctx, binfo),
                    true)
            assignment = if boxed
                store = @ast ctx ex [:call
                    "setfield!"::core
                    is_self_captured(ctx, var) ? captured_var_access(ctx, var) : var
                    "contents"::symbol
                    rhs
                ]
                # A jump into this scope can bypass the box initializer,
                # even if the assignment dominates all uses.
                if binfo.kind === :local && binfo.is_assigned_once &&
                        binfo.is_always_defined && !is_self_captured(ctx, var)
                    @ast ctx ex [:block
                        [:if [:isdefined var] (::tombstone) [:(=) var [:call "Box"::core]]]
                        store
                    ]
                elseif binfo.copy_id != 0 && !is_self_captured(ctx, var)
                    @ast ctx ex [:block
                        store
                        [:(=) binding_ex(ctx, binfo.copy_id) rhs]
                    ]
                else
                    store
                end
            else
                @ast ctx ex [:(=) var rhs]
            end
            @ast ctx ex [:block
                [:(=) tmp_rhs0 rhs0]
                assignment
                tmp_rhs0
            ]
        end
    end
end

# The signature of an inner function is evaluated in the top-level thunk, so it can't
# use the variables of the functions around it.  Throw if `b`, which is needed in the
# thunk, isn't one of the thunk's own variables `top`.
function check_signature_variable(top::LambdaBindings, srcref, b::BindingInfo)
    if b.kind in (:local, :argument) && !b.is_ssa && b.lambda_id != top.scope_id
        throw(LoweringError(srcref, "$(_var_str(b.kind)) `$(b.name)` cannot be used in \
                                     the signature of an inner function"))
    end
end

# Compute fields for a closure type, one field for each captured variable.
function closure_type_fields(ctx, srcref, closure_binds, is_opaque)
    capt_locals = Set{IdTag}()
    capt_sp = Set{IdTag}()
    add_capt(id) = push!(
        get_binding(ctx, id).kind !== :static_parameter || is_opaque ?
            capt_locals : capt_sp, id)
    for lambda_bindings in closure_binds.lambdas
        for (id, is_capt) in lambda_bindings.locals_capt
            is_capt && add_capt(id)
        end
    end
    foreach(add_capt, closure_binds.capt_sp)

    field_syms = SyntaxList()
    if is_opaque
        field_orig_bindings = sort!(collect(capt_locals))
        # For opaque closures we don't try to generate sensible names for the
        # fields as there's no closure type to generate.
        for i in eachindex(field_orig_bindings)
            push!(field_syms, @ast ctx srcref i::value)
        end
    else
        field_names = Dict{String,IdTag}()
        for id in sort!(collect(capt_locals))
            binfo = get_binding(ctx, id)
            # We name each field of the closure after the variable which was closed
            # over, for clarity. Adding a suffix can be necessary when collisions
            # occur due to macro expansion and generated bindings
            name0 = binfo.name
            name = name0
            i = 1
            while haskey(field_names, name)
                name = "$name0#$i"
                i += 1
            end
            field_names[name] = id
        end
        field_orig_bindings = Vector{IdTag}()
        for (name,id) in sort!(collect(field_names))
            push!(field_syms, @ast ctx srcref name::symbol)
            push!(field_orig_bindings, id)
        end
    end
    field_inds = Dict{IdTag,Int}()
    field_is_box = Vector{Bool}()
    for (i,id) in enumerate(field_orig_bindings)
        ctx.lifted &&
            check_signature_variable(ctx.top_bindings, srcref, get_binding(ctx, id))
        push!(field_is_box, is_boxed(ctx, id))
        field_inds[id] = i
    end
    capt_sp2 = SyntaxList()
    for sp in sort!(collect(capt_sp))
        push!(capt_sp2, binding_ex(ctx, sp))
    end

    return field_syms, field_orig_bindings, field_inds, field_is_box, capt_sp2
end

# No box needed for:
# - non-captured vars
# - static params (can't be reassigned)
# - any local our optimizations have determined to be unboxed
function is_boxed(binfo::BindingInfo)
    binfo.kind === :static_parameter && return false
    binfo.kind === :typevar && return false
    binfo.unboxed && return false
    binfo.kind === :argument && !binfo.is_assigned && return false
    return binfo.is_captured
end

function is_boxed(ctx, x)
    is_boxed(get_binding(ctx, x))
end

# Is a field in the closure argument `self`.  Exception: non-OC sparams are type
# params to the `self` type, and are rewritten later in linearization.
function is_self_captured(ctx, x)
    b = get_binding(ctx, x)
    out = get(current_lambda_bindings(ctx).locals_capt, b.id, false)
    if out && (b.kind === :static_parameter || b.kind === :typevar)
        ctx.capture_rewriting isa ClosureInfo &&
            haskey(ctx.capture_rewriting.field_inds, b.id)
    else
        out
    end
end

# Should comply with whatever `jl_demangle_typename` expects
function closure_type_name(ctx, ck)
    stack = ctx.closure_bindings[ck].name_stack
    counter() = module_unique_name(ctx.mod, first(stack))
    self = last(stack)
    # This should probably be a stack of identifiers instead of strings so
    # is_internal works.  Hygiene likely doesn't matter here.
    base = self == "#anon#" || self == "#->#" ? "#" * counter() :
        startswith(self, '#') ? self : "#" * self
    name_str = string(base, "#", counter())
end

function define_closure_type(ctx, ex, ck, field_syms, field_is_box, field_is_nospec, capt_sp)
    name_str = closure_type_name(ctx, ck)
    global_clstruct = new_global_binding(ctx, ex, name_str, ctx.mod)
    sp_syms = mapsyntax(sp->newleaf(sp, :symbol,
                                    get_binding(ctx, syntax_id(sp)).name),
                        capt_sp)
    nospec_arg = !any(field_is_nospec) ? nothing :
        @ast ctx ex [:call "svec"::core [f::value for f in field_is_nospec]...]
    define_clstruct = @ast ctx ex [:call
        eval_closure_type::value
        ctx.mod::value
        name_str::symbol
        [:call "svec"::core sp_syms...]
        [:call "svec"::core field_syms...]
        [:call "svec"::core [f::value for f in field_is_box]...]
        nospec_arg
    ]
    if !ctx.toplevel
        push!(ctx.toplevel_stmts, define_clstruct)
        push!(ctx.toplevel_stmts, @ast ctx ex (::latestworld_if_toplevel))
        define_clstruct = nothing
    end
    global_clstruct, define_clstruct
end

function convert_local_function_decl(ctx, ex)
    ck = closure_key(ctx, ex[1])
    deferred = ctx.deferred
    # Analysis uses the current lambda to find captures. Share the type
    # itself by the scope of the source binding.
    key = isnothing(deferred) ? ck : ClosureKey(ck.binding, get_binding(ctx, ck.binding).lambda_id)
    ci = get(ctx.closure_infos, key, nothing)
    if isnothing(deferred)
        isnothing(ci) || return @ast ctx ex (::tombstone)
    else
        haskey(deferred, ck.binding) && return @ast ctx ex (::tombstone)
        deferred[ck.binding] = !isnothing(ci)
    end
    field_syms, field_orig_bindings, field_inds, field_is_box, capt_sp =
        closure_type_fields(ctx, ex, ctx.closure_bindings[ck], false)
    field_is_nospec = Bool[
        !boxed && get_binding(ctx, id).is_nospecialize &&
            (!isnothing(deferred) || !is_self_captured(ctx, binding_ex(ctx, id)))
        for (id, boxed) in zip(field_orig_bindings, field_is_box)]
    define_clstruct = nothing
    if isnothing(ci)
        global_clstruct, define_clstruct =
            define_closure_type(ctx, ex, ck, field_syms, field_is_box, field_is_nospec, capt_sp)
        ci = ClosureInfo(ck, global_clstruct, field_syms, field_inds, capt_sp)
        ctx.closure_infos[key] = ci
    else
        global_clstruct = ci.type_name
    end
    ctx.closure_infos[ck] = ci
    type_params = mapsyntax(capt_sp) do sp
        is_self_captured(ctx, sp) ? captured_var_access(ctx, sp) : sp
    end
    init_closure_args = SyntaxList()
    for (id, boxed, nospec) in zip(field_orig_bindings, field_is_box, field_is_nospec)
        field_val = binding_ex(ctx, id)
        if is_self_captured(ctx, field_val)
            # Access from outer closure if necessary but do not
            # unbox to feed into the inner nested closure.
            field_val = captured_var_access(ctx, field_val)
        end
        push!(init_closure_args, field_val)
        if !boxed && !nospec
            push!(type_params, @ast ctx ex [:call
                  "_typeof_captured_variable"::core
                  field_val])
        end
    end
    ctx.closure_structs[ck] = clstruct = ssavar(ctx, ex[1])
    @ast ctx ex [:block
        define_clstruct
        (::latestworld_if_toplevel)
        closure_type := if isempty(type_params)
            global_clstruct
        else
            [:call "apply_type"::core global_clstruct type_params...]
        end
        [:(=) clstruct [:new closure_type init_closure_args...]]
        (::tombstone)
    ]
end

# We want to change the order of children as little as necessary to get all
# top-level-only forms out to top level (extra movement is hard to reason about,
# as there is currently a somewhat brittle ordering of forms enforced by
# desugaring).  For top-level `st`, this means setting up a new `toplevel_stmts`
# catcher for all children of `st` to add to.  Otherwise, expressions use their
# parent's catcher.  An exception to "as little as necessary" is made for loops
# for performance reasons.
function map_cl_convert(ctx::ClosureConversionCtx, ex)
    if !ctx.toplevel
        mapchildren(e->_convert_closures(ctx, e), ex)
    elseif head(ex) === :_while || head(ex) === :_do_while
        mapchildren(e->_convert_closures(
            ClosureConversionCtx(
                ctx.bindings, ctx.mod,
                ctx.closure_bindings, ctx.capture_rewriting, ctx.top_bindings,
                ctx.lambda_bindings, ctx.sp_typevars, false, ctx.lifted,
                ctx.toplevel_pure, ctx.toplevel_stmts, ctx.closure_infos,
                ctx.closure_structs, ctx.deferred, ctx.deferred_stmts),
            e), ex)
    else
        toplevel_stmts = SyntaxList()
        ctx2 = ClosureConversionCtx(
            ctx.bindings, ctx.mod,
            ctx.closure_bindings, ctx.capture_rewriting, ctx.top_bindings,
            ctx.lambda_bindings, ctx.sp_typevars, true, ctx.lifted,
            ctx.toplevel_pure, toplevel_stmts, ctx.closure_infos,
            ctx.closure_structs, ctx.deferred, ctx.deferred_stmts)
        res = mapchildren(e->_convert_closures(ctx2, e), ex)
        if isempty(toplevel_stmts)
            res
        else
            @ast ctx ex [:block toplevel_stmts... res]
        end
    end
end

function _convert_closures(ctx::ClosureConversionCtx, ex)
    k = head(ex)
    if k == :bindingid
        b = get_binding(ctx, ex)
        if ctx.lifted && haskey(ctx.sp_typevars, b.id)
            binding_ex(ctx, ctx.sp_typevars[b.id])
        else
            access = is_self_captured(ctx, ex) ? captured_var_access(ctx, ex) : ex
            !is_boxed(ctx, ex) ? access :
                b.copy_id != 0 && !is_self_captured(ctx, ex) ? binding_ex(ctx, b.copy_id) :
                get_box_contents(ctx, ex, access)
        end
    elseif is_leaf(ex) || k == :inert || k == :syntaxinert
        ex
    elseif k == :(=)
        convert_assignment(ctx, ex)
    elseif k == :isdefined
        if head(ex[1]) === :static_parameter
            ex
        elseif (b = get_binding(ctx, ex[1]); b.kind === :global)
            @ast ctx ex [:call "isdefinedglobal"::core b.mod::value b.name::symbol]
        elseif !b.is_captured
            ex
        elseif is_boxed(b)
            access = is_self_captured(ctx, ex[1]) ? captured_var_access(ctx, ex[1]) : ex[1]
            @ast ctx ex [:call "isdefined"::core access "contents"::symbol]
        else
            @ast ctx ex true::value
        end
    elseif k == :decl
        @jl_assert head(ex[1]) == :bindingid ex
        binfo = get_binding(ctx, ex[1])
        if binfo.kind == :global
            # flisp has this, but our :assert handling is in a previous pass
            # [:assert "toplevel_only"::symbol [:syntaxinert ex]]
            make_globaldecl(ctx, ex, binfo.mod, binfo.name, true, _convert_closures(ctx, ex[2]))
        else
            newleaf(ex, :tombstone)
        end
    elseif k == :global
        # Leftover `global` forms become weak globals.
        mod, name = if head(ex[1]) == :bindingid
            binfo = get_binding(ctx, ex[1])
            @jl_assert binfo.kind == :global ex
            binfo.mod, binfo.name
        else
            # See note about using eval on Expr(:global/:const, GlobalRef(...))
            @jl_assert ex[1].value isa GlobalRef ex[1]
            ex[1].value.mod, String(ex[1].value.name)
        end
        @ast ctx ex [:unused_only make_globaldecl(ctx, ex, mod, name, false)]
    elseif k == :local
        var = ex[1]
        binfo = get_binding(ctx, var)
        if is_boxed(binfo)
            @ast ctx ex [:(=) var [:call "Box"::core]]
        elseif !binfo.is_always_defined
            @ast ctx ex [:newvar var]
        else
            newleaf(ex, :tombstone)
        end
    elseif k == :lambda || k == :toplevel_lambda || k == :generated_lambda
        @jl_assert false (ex, "lambda should be at top level or in `method`")
    elseif k == :function_decl
        func_name = ex[1]
        @jl_assert head(func_name) == :bindingid ex
        if haskey(ctx.closure_bindings, closure_key(ctx, func_name))
            convert_local_function_decl(ctx, ex)
        else
            @ast ctx ex [:block [:method func_name] (::tombstone)]
        end
    elseif k == :method
        @jl_assert ctx.lifted ex
        # The method sp svec needs every sp the body and sig capture
        cr = ctx.capture_rewriting
        sp_ids = IdTag[syntax_id(c) for c in children(ex[3][3])]
        if cr isa ClosureInfo
            append!(sp_ids, syntax_id(sp) for sp in cr.capt_sp)
        end
        sort!(sp_ids)
        sps = SyntaxList()
        for id in sp_ids
            push!(sps, binding_ex(ctx, id))
        end
        tvs = mapsyntax(c->binding_ex(ctx, ctx.sp_typevars[syntax_id(c)]), sps)

        # rm method table argument if it's a closure id, since it's unnecessary
        # and requires the `(= id (new ...))` call to be lifted above the
        # method.  flisp might be messing up overlays when it does this, since
        # it removes all locals, not just closure ids.
        mtable = head(ex[1]) === :bindingid &&
            haskey(ctx.closure_bindings, closure_key(ctx, ex[1])) ?
            @ast(ctx, ex[1], (::nothing)) : _convert_closures(ctx, ex[1])
        @ast ctx ex [:method
            mtable
            [:call "svec"::core
                _convert_closures(ctx, ex[2])
                [:call "svec"::core tvs...]
                (::sourcelocation)]
            closure_convert_lambda(ctx, ex[3], sps)
        ]
    elseif k == :function_type
        func_name = ex[1]
        if head(func_name) == :bindingid && get_binding(ctx, func_name).kind === :local
            ck = closure_key(ctx, ex[1])
            @jl_assert(haskey(ctx.closure_infos, ck),
                       (ex, "function_type of local without known closure type"))
            ci = ctx.closure_infos[ck]
            if isempty(ci.capt_sp) || ci !== ctx.capture_rewriting
                ci.type_name
            else
                # flisp: fix-function-arg-type
                tvs = mapsyntax(
                    sp->binding_ex(ctx, ctx.sp_typevars[syntax_id(sp)]),
                    ci.capt_sp)
                @ast ctx ex [:call "apply_type"::core ci.type_name tvs...]
            end
        else
            @ast ctx ex [:call TypeEqOf::core _convert_closures(ctx, func_name)]
        end
    elseif k == :method_defs
        name = ex[1]
        is_closure = head(name) == :bindingid && get_binding(ctx, name).kind === :local
        cap_rewrite = is_closure ? ctx.closure_infos[closure_key(ctx, name)] : nothing
        ctx2 = ClosureConversionCtx(
            ctx.bindings, ctx.mod,
            ctx.closure_bindings, cap_rewrite,
            ctx.top_bindings, ctx.lambda_bindings, ctx.sp_typevars,
            ctx.toplevel, true, ctx.toplevel_pure, ctx.toplevel_stmts,
            ctx.closure_infos, ctx.closure_structs, ctx.deferred, ctx.deferred_stmts)
        reuse = is_closure && !isnothing(ctx.deferred) && ctx.deferred[syntax_id(name)]
        tvs = reuse ? nothing : map_cl_convert(ctx2, ex[2])
        assign_fname = !is_closure ? nothing : let ck = closure_key(ctx, name)
            cl_ssa = get(ctx.closure_structs, ck, nothing)
            if cl_ssa === nothing
                nothing
            else
                delete!(ctx.closure_structs, ck)
                convert_assignment(ctx, @ast ctx ex [:(=) name cl_ssa])
            end
        end
        if reuse
            @ast ctx ex [:block assign_fname (::tombstone)]
        elseif is_closure && !ctx.toplevel
            push!(ctx2.toplevel_stmts, tvs)
            push!(ctx2.toplevel_stmts, map_cl_convert(ctx2, ex[3]))
            @ast ctx ex [:block assign_fname (::tombstone)]
        else
            @ast ctx ex [:block tvs map_cl_convert(ctx2, ex[3]) assign_fname]
        end
    elseif k == :no_method_defs
        name = ex[1]
        if head(name) == :bindingid && get_binding(ctx, name).kind === :local
            ck = closure_key(ctx, name)
            cl_ssa = get(ctx.closure_structs, ck, nothing)
            if cl_ssa === nothing
                @ast ctx ex (::tombstone)
            else
                delete!(ctx.closure_structs, ck)
                convert_assignment(ctx, @ast ctx ex [:(=) name cl_ssa])
            end
        else
            @ast ctx ex (::tombstone)
        end
    elseif k == :_opaque_closure
        ck = closure_key(ctx, ex[1])
        closure_binds = ctx.closure_bindings[ck]
        field_syms, field_orig_bindings, field_inds, _field_is_box, capt_sp =
            closure_type_fields(ctx, ex, closure_binds, true)

        capture_rewrites = ClosureInfo(
            ck, ex #=unused=#, field_syms, field_inds, capt_sp)
        ctx2 = ClosureConversionCtx(
            ctx.bindings, ctx.mod,
            ctx.closure_bindings, capture_rewrites, ctx.top_bindings,
            ctx.lambda_bindings, ctx.sp_typevars, false, false,
            ctx.toplevel_pure, ctx.toplevel_stmts, ctx.closure_infos,
            ctx.closure_structs, ctx.deferred, ctx.deferred_stmts)
        argt = _convert_closures(ctx, ex[2])
        rt_lb = _convert_closures(ctx, ex[3])
        rt_ub = _convert_closures(ctx, ex[4])

        init_closure_args = SyntaxList()
        for id in field_orig_bindings
            init_arg = binding_ex(ctx, id)
            if is_self_captured(ctx, init_arg)
                init_arg = captured_var_access(ctx, init_arg)
            end
            push!(init_closure_args, init_arg)
        end
        @ast ctx ex [:new_opaque_closure
            argt # arg type tuple
            rt_lb # return_lower_bound
            rt_ub # return_upper_bound
            ex[5] # allow_partial
            [:opaque_closure_method
                (::nothing)
                ex[6] # nargs
                ex[7] # is_va
                ex[8] # functionloc
                closure_convert_lambda(ctx2, ex[9], SyntaxList())
            ]
            init_closure_args...
        ]
    else
        map_cl_convert(ctx, ex)
    end
end

# Does a function inside `ex` capture the binding `id`, or even assign it?
function captured_within(ex, id; assigned=false)
    contains_unquoted(ex) do e
        head(e) in (:lambda, :toplevel_lambda, :generated_lambda) || return false
        haskey(lambda_bindings(e[1]).locals_capt, id) || return false
        !assigned || contains_unquoted(e[4]) do a
            head(a) === :(=) && head(a[1]) === :bindingid && syntax_id(a[1]) == id
        end
    end
end

# A function in the return annotation can read an argument that the body assigns, so the
# argument needs a box. If only the annotation captures it and none of its functions
# assigns it, then every write is in the function that owns it. That one keeps an unboxed
# copy, whose type inference can follow (crutcher/verne#3839).
function can_keep_copy(ex, id)
    head(ex[4]) === :block || return false
    annotated = false
    for stmt in children(ex[4])
        if head(stmt) === :return_type
            captured_within(stmt, id; assigned=true) && return false
            annotated = true
        elseif captured_within(stmt, id)
            return false
        end
    end
    return annotated
end

function closure_convert_lambda(ctx, ex, sps)
    k = head(ex)
    @jl_assert k === :lambda || k === :toplevel_lambda || k === :generated_lambda ex
    lbs = lambda_bindings(ex[1])
    interpolations = nothing
    if isnothing(ctx.capture_rewriting)
        # Global method which may capture locals
        interpolations = SyntaxList()
        cap_rewrite = interpolations
    else
        cap_rewrite = ctx.capture_rewriting
    end
    ctx2 = ClosureConversionCtx(
        ctx.bindings, ctx.mod,
        ctx.closure_bindings, cap_rewrite, ctx.top_bindings,
        lbs, ctx.sp_typevars,
        k === :toplevel_lambda, k === :toplevel_lambda,
        ctx.toplevel_pure && k == :generated_lambda,
        ctx.toplevel_stmts, ctx.closure_infos, ctx.closure_structs, nothing, ctx.deferred_stmts)
    lambda_children = SyntaxList()
    push!(lambda_children, ex[1])
    push!(lambda_children, ex[2])
    push!(lambda_children, @ast ctx ex[3] [:block sps...])

    # Add box initializations for arguments which are captured by an inner lambda
    body_stmts = SyntaxList()
    for arg in children(ex[2])
        head(arg) != :placeholder || continue
        # A generated body reuses the box made by its return annotation.
        if k !== :generated_lambda && is_boxed(ctx, arg)
            binfo = get_binding(ctx, arg)
            if can_keep_copy(ex, binfo.id)
                copy = new_local_binding(ctx2, arg, string(ARGUMENT_COPY_PREFIX, binfo.name);
                                         is_read=true, is_assigned=true, is_always_defined=true)
                binfo.copy_id = syntax_id(copy)
                push!(body_stmts, @ast ctx arg [:(=) copy arg])
            end
            push!(body_stmts, @ast ctx arg [:(=)
                arg
                [:call "Box"::core arg]
            ])
        end
    end
    # Convert body.
    input_body_stmts = head(ex[4]) != :block ? ex[4:4] : ex[4][1:end]
    for e in input_body_stmts
        push!(body_stmts, _convert_closures(ctx2, e))
    end
    if k === :toplevel_lambda && !isempty(ctx.deferred_stmts)
        prepend!(body_stmts, ctx.deferred_stmts)
    end
    push!(lambda_children, @ast ctx2 ex[4] [:block body_stmts...])

    lam = @mknode(ex; children=lambda_children)
    if !isnothing(interpolations) && !isempty(interpolations)
        @ast ctx ex [:call
            replace_captured_locals::value
            lam
            [:call
                "svec"::core
                interpolations...
            ]
        ]
    else
        lam
    end
end


"""
For each local function decl with closure key `ck`, we:
1. Declare the closure type, populating `closure_infos[ck]`
2. Define all methods
3. Instantiate the closure with `new`, storing it in `closure_structs[ck]`, and
   assigning this to the function name

Also in this pass:
* Deal with typed variables (:decl) and their assignments
* Deal with const and non-const global assignments
* Lower variables captured by closures into boxes, etc, as necessary

Invariants:
* This pass must not introduce new :identifier - only :bindingid
* Any new binding IDs must be added to the enclosing lambda locals
"""
@fzone "JL: closures" function convert_closures(
    ctx::VariableAnalysisContext, ex::SyntaxTree
)
    # TODO: ctx.mod is used instead of syntax_module(ex) beyond this point,
    # which is dubious
    lbs = lambda_bindings(ex[1])
    ctx_out = ClosureConversionCtx(ctx.bindings, ctx.layer.mod,
                                   ctx.closure_bindings, nothing,
                                   lbs, lbs, ctx.sp_typevars,
                                   false, true, true, SyntaxList(),
                                   Dict{ClosureKey,ClosureInfo}(),
                                   Dict{ClosureKey,SyntaxTree}(), nothing, SyntaxList())
    ex_out = closure_convert_lambda(ctx_out, ex, children(ex[3]))
    # Only a top level lambda takes in the definitions for its variables' types.
    stray_stmts = head(ex) === :toplevel_lambda ? ctx_out.toplevel_stmts :
        [ctx_out.toplevel_stmts; ctx_out.deferred_stmts]
    if !isempty(stray_stmts)
        throw(LoweringError(first(stray_stmts), "top level code was found outside any top level context. `@generated` functions may not contain closures, including `do` syntax and generators/comprehension"))
    end
    ctx_out, flatten_blocks(ex_out)
end

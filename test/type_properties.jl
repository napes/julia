# This file is a part of Julia. License is MIT: https://julialang.org/license

# Included by reflection.jl. Run TypeProperties.scan() to also see the calls
# whose receiver might be a type. A method signature need not constrain it
# enough to decide. Generated methods and dynamic field names are out of scope.
module TypeProperties

const CC = Base.Compiler
const fields = (fieldnames(DataType)..., fieldnames(UnionAll)..., fieldnames(Union)...)

# Look for a literal field name in lowered code before paying for inference.
# An assignment can still contain the call at this stage.
function candidate(stmt)
    stmt isa Expr || return false
    stmt.head === :(=) && return candidate(stmt.args[2])
    stmt.head === :call && length(stmt.args) in (3, 4) || return false
    name = stmt.args[3]
    return name isa QuoteNode && name.value in fields
end

function inbase(mod)
    mod === Base && return true
    parentmodule(mod) === mod && return false
    return inbase(parentmodule(mod))
end

function scan()
    world = Base.get_world_counter()
    interp = Base.invoke_default_compiler(:_default_interp, world)
    methods = Method[]
    Base.visit(Core.methodtable) do m
        inbase(m.module) && m.primary_world <= world && push!(methods, m)
    end
    definite = Tuple[]
    possible = Tuple[]
    failed = Method[]
    skipped = candidates = ordinary = 0
    for m in methods
        if !isdefined(m, :source) || isdefined(m, :generator)
            skipped += 1
            continue
        end
        any(candidate, Base.uncompressed_ir(m).code) || continue
        candidates += 1
        # After slot promotion the receiver reflects local isa guards. Inlining
        # can already erase getproperty, so stop before that pass.
        sig, sp = Base.typeintersect_env(m.sig, m.sig)
        ir, _ = Base.invoke_default_compiler(:typeinf_ircode, interp, m, sig, sp, "CC: SLOT2REG")
        if ir === nothing
            push!(failed, m)
            continue
        end
        for (pc, stmt) in enumerate(ir.stmts.stmt)
            candidate(stmt) || continue
            f, obj, name = stmt.args
            CC.widenconst(CC.argextype(f, ir)) === typeof(getproperty) || continue
            T = CC.widenconst(CC.argextype(obj, ir))
            if typeintersect(T, Type) === Union{}
                ordinary += 1
                continue
            end
            line = CC.source_location(ir.debuginfo, pc).line
            push!(T <: Type ? definite : possible, (m.file, line, m.name, name.value, T))
        end
    end
    return (; definite, possible, failed, ordinary, candidates, skipped, total=length(methods))
end

end

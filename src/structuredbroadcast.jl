# This file is a part of Julia. License is MIT: https://julialang.org/license

## Broadcast styles
import Base.Broadcast
using Base.Broadcast: DefaultArrayStyle, Broadcasted

struct StructuredMatrixStyle{T} <: Broadcast.AbstractArrayStyle{2} end
StructuredMatrixStyle{T}(::Val{2}) where {T} = StructuredMatrixStyle{T}()
StructuredMatrixStyle{T}(::Val{N}) where {T,N} = Broadcast.DefaultArrayStyle{N}()

const StructuredMatrix{T} = Union{Diagonal{T},Bidiagonal{T},SymTridiagonal{T},Tridiagonal{T},
            LowerTriangular{T},UnitLowerTriangular{T},UpperTriangular{T},UnitUpperTriangular{T},
            UpperHessenberg{T},Symmetric{T},Hermitian{T}}
for ST in (Diagonal,Bidiagonal,SymTridiagonal,Tridiagonal,
            LowerTriangular,UnitLowerTriangular,UpperTriangular,UnitUpperTriangular,
            UpperHessenberg,Symmetric,Hermitian)
    @eval Broadcast.BroadcastStyle(::Type{<:$ST}) = $(StructuredMatrixStyle{ST}())
end

# Promotion of broadcasts between structured matrices. This is slightly unusual
# as we define them symmetrically. This allows us to have a fallback to DefaultArrayStyle{2}().
# Diagonal can cavort with all the other structured matrix types.
# Bidiagonal doesn't know if it's upper or lower, so it becomes Tridiagonal
Broadcast.BroadcastStyle(::StructuredMatrixStyle{Diagonal}, ::StructuredMatrixStyle{Diagonal}) =
    StructuredMatrixStyle{Diagonal}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{Diagonal}, ::StructuredMatrixStyle{Bidiagonal}) =
    StructuredMatrixStyle{Bidiagonal}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{Diagonal}, ::StructuredMatrixStyle{SymTridiagonal}) =
    StructuredMatrixStyle{SymTridiagonal}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{Diagonal}, ::StructuredMatrixStyle{Tridiagonal}) =
    StructuredMatrixStyle{Tridiagonal}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{Diagonal}, ::StructuredMatrixStyle{<:Union{LowerTriangular,UnitLowerTriangular}}) =
    StructuredMatrixStyle{LowerTriangular}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{Diagonal}, ::StructuredMatrixStyle{<:Union{UpperTriangular,UnitUpperTriangular}}) =
    StructuredMatrixStyle{UpperTriangular}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{Diagonal}, ::StructuredMatrixStyle{UpperHessenberg}) =
    StructuredMatrixStyle{UpperHessenberg}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{Diagonal}, ::StructuredMatrixStyle{Symmetric}) =
    StructuredMatrixStyle{Symmetric}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{Diagonal}, ::StructuredMatrixStyle{Hermitian}) =
    StructuredMatrixStyle{Hermitian}()

Broadcast.BroadcastStyle(::StructuredMatrixStyle{Bidiagonal}, ::StructuredMatrixStyle{Diagonal}) =
    StructuredMatrixStyle{Bidiagonal}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{Bidiagonal}, ::StructuredMatrixStyle{<:Union{Bidiagonal,SymTridiagonal,Tridiagonal}}) =
    StructuredMatrixStyle{Tridiagonal}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{Bidiagonal}, ::StructuredMatrixStyle{UpperHessenberg}) =
    StructuredMatrixStyle{UpperHessenberg}()

Broadcast.BroadcastStyle(::StructuredMatrixStyle{SymTridiagonal}, ::StructuredMatrixStyle{Diagonal}) =
    StructuredMatrixStyle{SymTridiagonal}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{SymTridiagonal}, ::StructuredMatrixStyle{<:Union{Bidiagonal,Tridiagonal}}) =
    StructuredMatrixStyle{Tridiagonal}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{SymTridiagonal}, ::StructuredMatrixStyle{UpperHessenberg}) =
    StructuredMatrixStyle{UpperHessenberg}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{SymTridiagonal}, ::StructuredMatrixStyle{Symmetric}) =
    StructuredMatrixStyle{Symmetric}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{SymTridiagonal}, ::StructuredMatrixStyle{Hermitian}) =
    StructuredMatrixStyle{Hermitian}()

Broadcast.BroadcastStyle(::StructuredMatrixStyle{Tridiagonal}, ::StructuredMatrixStyle{<:Union{Diagonal,Bidiagonal,SymTridiagonal,Tridiagonal}}) =
    StructuredMatrixStyle{Tridiagonal}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{Tridiagonal}, ::StructuredMatrixStyle{UpperHessenberg}) =
    StructuredMatrixStyle{UpperHessenberg}()

Broadcast.BroadcastStyle(::StructuredMatrixStyle{LowerTriangular}, ::StructuredMatrixStyle{<:Union{Diagonal,LowerTriangular,UnitLowerTriangular}}) =
    StructuredMatrixStyle{LowerTriangular}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{UpperTriangular}, ::StructuredMatrixStyle{<:Union{Diagonal,UpperTriangular,UnitUpperTriangular}}) =
    StructuredMatrixStyle{UpperTriangular}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{UpperTriangular}, ::StructuredMatrixStyle{UpperHessenberg}) =
    StructuredMatrixStyle{UpperHessenberg}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{UnitLowerTriangular}, ::StructuredMatrixStyle{<:Union{Diagonal,LowerTriangular,UnitLowerTriangular}}) =
    StructuredMatrixStyle{LowerTriangular}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{UnitUpperTriangular}, ::StructuredMatrixStyle{<:Union{Diagonal,UpperTriangular,UnitUpperTriangular}}) =
    StructuredMatrixStyle{UpperTriangular}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{UnitUpperTriangular}, ::StructuredMatrixStyle{UpperHessenberg}) =
    StructuredMatrixStyle{UpperHessenberg}()

function Broadcast.BroadcastStyle(::StructuredMatrixStyle{UpperHessenberg},
        ::StructuredMatrixStyle{<:Union{Diagonal,Bidiagonal,Tridiagonal,SymTridiagonal,UnitUpperTriangular,UpperTriangular}})
    StructuredMatrixStyle{UpperHessenberg}()
end

Broadcast.BroadcastStyle(::StructuredMatrixStyle{<:Union{LowerTriangular,UnitLowerTriangular}}, ::StructuredMatrixStyle{<:Union{UpperTriangular,UnitUpperTriangular,UpperHessenberg}}) =
    StructuredMatrixStyle{Matrix}()
Broadcast.BroadcastStyle(::StructuredMatrixStyle{<:Union{UpperTriangular,UnitUpperTriangular,UpperHessenberg}}, ::StructuredMatrixStyle{<:Union{LowerTriangular,UnitLowerTriangular}}) =
    StructuredMatrixStyle{Matrix}()

Broadcast.BroadcastStyle(::StructuredMatrixStyle{Symmetric}, ::StructuredMatrixStyle{<:Union{Diagonal,SymTridiagonal}}) =
    StructuredMatrixStyle{Symmetric}()
    Broadcast.BroadcastStyle(::StructuredMatrixStyle{Symmetric}, ::StructuredMatrixStyle{Hermitian}) =
    StructuredMatrixStyle{Hermitian}()

Broadcast.BroadcastStyle(::StructuredMatrixStyle{Hermitian}, ::StructuredMatrixStyle{<:Union{Diagonal,SymTridiagonal,Symmetric}}) =
    StructuredMatrixStyle{Hermitian}()

# Make sure that `StructuredMatrixStyle{Matrix}` doesn't ever end up falling
# through and give back `DefaultArrayStyle{2}`
Broadcast.BroadcastStyle(T::StructuredMatrixStyle{Matrix}, ::StructuredMatrixStyle) = T
Broadcast.BroadcastStyle(::StructuredMatrixStyle, T::StructuredMatrixStyle{Matrix}) = T
Broadcast.BroadcastStyle(T::StructuredMatrixStyle{Matrix}, ::StructuredMatrixStyle{Matrix}) = T

# A subsequent join may propose another structure. Validate it against
# every leaf before omitting any entries.
Broadcast.BroadcastStyle(::StructuredMatrixStyle, ::StructuredMatrixStyle) = DefaultArrayStyle{2}()

# And a definition akin to similar using the structured type:
structured_broadcast_alloc(bc, ::Type{Diagonal}, ::Type{ElType}, sz::NTuple{2,Integer}) where {ElType} =
    Diagonal(Array{ElType}(undef, sz[1]))
# Bidiagonal is tricky as we need to know if it's upper or lower. The promotion
# system will return Tridiagonal when there's more than one Bidiagonal, but when
# there's only one, we need to make figure out upper or lower
merge_uplos(::Nothing, ::Nothing) = nothing
merge_uplos(a, ::Nothing) = a
merge_uplos(::Nothing, b) = b
merge_uplos(a, b) = a == b ? a : 'T'

find_uplo(a::Union{Bidiagonal, Symmetric, Hermitian}) = a.uplo
find_uplo(a) = nothing
find_uplo(bc::Broadcasted) = mapfoldl(find_uplo, merge_uplos, Broadcast.cat_nested(bc), init=nothing)
# A reflected factor stores a triangle, but has entries on both sides.
# Only actual bidiagonal bands determine the orientation of this result.
find_uplo(bc::Broadcasted{StructuredMatrixStyle{Bidiagonal}}) =
    mapfoldl(x -> x isa Bidiagonal ? x.uplo : nothing, merge_uplos, Broadcast.cat_nested(bc), init=nothing)

function structured_broadcast_alloc(bc, ::Type{Bidiagonal},
        ::Type{ElType}, sz::NTuple{2,Integer}) where {ElType}
    n = sz[1]
    uplo = n > 0 ? find_uplo(bc) : 'U'
    n1 = max(n - 1, 0)
    if count_structedmatrix(Bidiagonal, bc) > 1 && uplo == 'T'
        return Tridiagonal(Array{ElType}(undef, n1), Array{ElType}(undef, n), Array{ElType}(undef, n1))
    end
    return Bidiagonal(Array{ElType}(undef, n),Array{ElType}(undef, n1), uplo)
end
function structured_broadcast_alloc(bc, ::Type{SymTridiagonal},
        ::Type{ElType}, sz::NTuple{2,Integer}) where {ElType}
    n = sz[1]
    SymTridiagonal(Array{ElType}(undef, n),Array{ElType}(undef, max(0,n-1)))
end
function structured_broadcast_alloc(bc, ::Type{Tridiagonal},
        ::Type{ElType}, sz::NTuple{2,Integer}) where {ElType}
    n = sz[1]
    n1 = max(0,n-1)
    Tridiagonal(Array{ElType}(undef, n1),Array{ElType}(undef, n),Array{ElType}(undef, n1))
end
function structured_broadcast_alloc(bc, ::Type{T}, ::Type{ElType},
        sz::NTuple{2,Integer}) where {ElType,T<:Union{UpperOrLowerTriangular, UpperHessenberg}}
    T(Array{ElType}(undef, sz))
end
function structured_broadcast_alloc(bc, ::Type{T}, ::Type{ElType},
        sz::NTuple{2,Integer}) where {ElType, T<:Union{Symmetric,Hermitian}}
    T(Array{ElType}(undef, sz), broadcast_uplo(bc))
end
function broadcast_uplo(bc)
    raw = find_uplo(bc)
    return sym_uplo(raw == 'T' ? 'U' : raw)
end
structured_broadcast_alloc(bc, ::Type{Matrix}, ::Type{ElType}, sz::NTuple{2,Integer}) where {ElType} =
    Array{ElType}(undef, sz)

# A _very_ limited list of structure-preserving functions known at compile-time. This list is
# derived from the formerly-implemented `broadcast` methods in 0.6. Note that this must
# preserve both zeros and ones (for Unit***erTriangular) and symmetry (for SymTridiagonal)
const TypeFuncs = Union{typeof(round),typeof(trunc),typeof(floor),typeof(ceil)}
isstructurepreserving(bc::Broadcasted) = isstructurepreserving(bc.f, bc.args...)
isstructurepreserving(::Union{typeof(abs),typeof(big)}, ::StructuredMatrix) = true
isstructurepreserving(::TypeFuncs, ::StructuredMatrix) = true
isstructurepreserving(::TypeFuncs, ::Ref{<:Type}, ::StructuredMatrix) = true
function isstructurepreserving(::typeof(Base.literal_pow), ::Ref{typeof(^)}, ::StructuredMatrix, ::Ref{Val{N}}) where N
    return N isa Integer && N > 0
end
isstructurepreserving(f, args...) = false

"""
    iszerodefined(T::Type)

Return a `Bool` indicating whether `iszero` is well-defined for objects of type
`T`. By default, this function returns `false` unless `T <: Number`. Note that
this function may return `true` even if `zero(::T)` is not defined as long as
`iszero(::T)` has a method that does not requires `zero(::T)`.

This function is used to determine if mapping the elements of an array with
a specific structure of nonzero elements preserve this structure.
For instance, it is used to determine whether the output of
`tuple.(Diagonal([1, 2]))` is `Diagonal([(1,), (2,)])` or
`[(1,) (0,); (0,) (2,)]`. For this, we need to determine whether `(0,)` is
considered to be zero. `iszero((0,))` falls back to `(0,) == zero((0,))` which
fails as `zero(::Tuple{Int})` is not defined. However,
`iszerodefined(::Tuple{Int})` is `false` hence we fall back to the comparison
`(0,) == 0` which returns `false` and decides that the correct output is
`[(1,) (0,); (0,) (2,)]`.
"""
iszerodefined(::Type) = false
iszerodefined(::Type{<:Number}) = true
iszerodefined(::Type{<:AbstractArray{T}}) where T = iszerodefined(T)
iszerodefined(::Type{<:UniformScaling{T}}) where T = iszerodefined(T)

count_structedmatrix(T, bc::Broadcasted) = sum(Base.Fix2(isa, T), Broadcast.cat_nested(bc); init = 0)

# Unit and ordinary triangles have the same zeros. The diagonal is
# handled separately when choosing the output wrapper.
fits_pattern(::StructuredMatrixStyle{UnitLowerTriangular}, A::StructuredMatrix) =
    fits_pattern(StructuredMatrixStyle{LowerTriangular}(), A)
fits_pattern(::StructuredMatrixStyle{UnitUpperTriangular}, A::StructuredMatrix) =
    fits_pattern(StructuredMatrixStyle{UpperTriangular}(), A)
# A style is only a candidate. In D .+ (T .+ U) the inner style has
# already fallen back to DefaultArrayStyle. The outer Diagonal candidate
# cannot supply structural zeros for either T or U.
fits_pattern(style, x) = true
fits_pattern(style, A::StructuredMatrix) =
    Broadcast.result_style(style, Broadcast.combine_styles(A)) === style
fits_pattern(::StructuredMatrixStyle{LowerTriangular}, A::Bidiagonal) = A.uplo == 'L'
fits_pattern(::StructuredMatrixStyle{UpperTriangular}, A::Bidiagonal) = A.uplo == 'U'
fits_pattern(::StructuredMatrixStyle{Diagonal}, A::UpperOrLowerTriangular) = parent(A) isa Diagonal

"""
    fzeropreserving(bc, dest=nothing, aligned=false)

Test the proposed zero pattern at the expanded output axes, through every fused call.
Only an unstretched structure covering the omitted positions supplies a structural zero.
Use actual scalar values and typed placeholders for varying factors and divisors.
When an exceptional value or a nested product makes the probe inconclusive, check
the omitted entries themselves. Exceptional values in stored positions are harmless.
"""
@inline function fzeropreserving(bc, dest=nothing, aligned=false)
    # map has already checked the shapes. In broadcast, one array cannot
    # expand on its own, but a destination can expand it.
    ax = aligned || isnothing(dest) && count(x -> x isa Union{AbstractArray,Tuple}, Broadcast.cat_nested(bc)) == 1 ?
        nothing : axes(bc)
    if isstructurepreserving(bc)
        return all(x -> covers(bc.style, ax, x), bc.args)
    end
    # Aligned structures and numbers give the exact value at every omitted
    # position. Keep this probe immutable so inference can fold it.
    if isnothing(ax) && all(x -> x isa Union{Number,StructuredMatrix}, bc.args)
        args = map(x -> x isa Number ? Some(x) : structural_zero(x), bc.args)
        return known_zero(probe_zero(bc.f, args))
    end
    probe = (; style=bc.style, ax, check=Ref(false))
    known_zero(fzero(probe, bc)) || return false
    return !probe.check[] || check_omitted(bc)
end

# Only visit the entries that would be replaced by implicit zeros. In
# particular, a diagonal Inf in a dense factor need not destroy a diagonal.
function check_omitted(bc::Broadcasted{StructuredMatrixStyle{T}}) where T
    m, n = size(bc)
    T === Matrix && return true
    T === UpperHessenberg || m == n || return false
    lo, hi = if T === Diagonal
        (0, 0)
    elseif T === Bidiagonal
        uplo = find_uplo(bc)
        (uplo == 'U' ? 0 : -1, uplo == 'L' ? 0 : 1)
    elseif T <: Union{Tridiagonal,SymTridiagonal}
        (-1, 1)
    elseif T <: Union{UpperTriangular,UnitUpperTriangular}
        (0, n)
    elseif T <: Union{LowerTriangular,UnitLowerTriangular}
        (-m, 0)
    elseif T === UpperHessenberg
        (-1, n)
    else
        return false
    end
    for j in 1:n
        for i in 1:j-hi-1
            known_zero(Some(bc[CartesianIndex(i, j)])) || return false
        end
        for i in j-lo+1:m
            known_zero(Some(bc[CartesianIndex(i, j)])) || return false
        end
    end
    return true
end

@inline function known_zero(v)
    isnothing(v) && return false
    y = something(v)
    return iszerodefined(typeof(y)) ? iszero(y) : isequal(y, 0)
end

covers(style, ax, x) = true
covers(style, ax, x::StructuredMatrix) =
    (isnothing(ax) || axes(x) == ax) && fits_pattern(style, x)

function issymmetrypreserving(bc::Broadcasted{StructuredMatrixStyle{SymTridiagonal}})
    all(x -> x isa Union{Number,Diagonal,Symmetric,SymTridiagonal}, bc.args) && return true
    # Opposing bands leave both off-diagonals zero. Do not infer symmetry
    # from coincidentally equal entries in two unrelated bands.
    bc.f === (*) && all(x -> x isa StructuredMatrix{<:Integer} && axes(x) == axes(bc), bc.args) || return false
    return any(x -> fits_pattern(StructuredMatrixStyle{UpperTriangular}(), x), bc.args) &&
           any(x -> fits_pattern(StructuredMatrixStyle{LowerTriangular}(), x), bc.args)
end

# Allocation and assignment need the same reflection law, even when the
# expression has a different style from the destination. For blocks, a
# scalar function need not commute with transpose or adjoint.
symmetric_arg(x) = x isa Union{Number,Diagonal{<:Number},Symmetric{<:Number},
                                SymTridiagonal{<:Number},Hermitian{<:Real}}
symmetric_arg(bc::Broadcasted) = all(symmetric_arg, bc.args)
preserves_reflection(::Type{Symmetric}, bc) = symmetric_arg(bc)
preserves_reflection(::Type{Hermitian}, bc) =
    reflection_candidate(Hermitian, bc) &&
    all(x -> !(x isa StructuredMatrix) || eltype(x) <: Real, bc.args)

# The broadcast rules nominate a wrapper. Complex arithmetic and block
# functions can break the reflection even for a nominated wrapper.
reflection_candidate(::Type{Symmetric}, bc) = isstructurepreserving(bc) ||
    all(x -> x isa Union{Number,Diagonal,Symmetric,SymTridiagonal}, bc.args)
reflection_candidate(::Type{Hermitian}, bc) = isstructurepreserving(bc) ||
    (bc.f isa HermitianPreservingFunction &&
     all(x -> x isa Union{Real,Diagonal{<:Real},SymTridiagonal{<:Real},
                          Symmetric{<:Real},Hermitian}, bc.args))

const HermitianPreservingFunction = Union{
    typeof(+),typeof(-),typeof(*),typeof(/),
    typeof(abs),typeof(abs2),typeof(real),typeof(conj),
    typeof(exp),typeof(sin),typeof(cos)
}

# Some(v) describes a candidate value at an omitted position. Nothing
# means unknown. An uncertain substitution requires checking the result.
fzero(probe, x::Number) = Some(x)
fzero(probe, ::Type{T}) where T = Some(T)
# A Ref or singleton tuple contributes the same value at every position,
# whatever the type of its contents. An empty output need not read an unset Ref.
fzero(probe, r::Base.RefValue) = isassigned(r) ? Some(r[]) : nothing
fzero(probe, r::Base.RefArray) = isassigned(r.x, r.i) ? Some(r[]) : nothing
fzero(probe, r::Ref) = Some(r[])
fzero(probe, t::Tuple{Any}) = Some(only(t))
fzero(probe, x) = nothing
function fzero(probe, x::StructuredMatrix)
    covers(probe.style, probe.ax, x) || (probe.check[] = true)
    return structural_zero(x)
end

function structural_zero(::StructuredMatrix{T}) where T
    # Empty and singleton inputs need not have any implicit zeros.
    # A vector can widen to Union{Missing,Real}. Its zero is zero(Real)
    # even though neither the union nor its numeric part is concrete.
    haszero(T) || ((isconcretetype(T) || T <: Union{Missing,Number}) &&
                   hasmethod(zero, Tuple{Type{T}})) || return nothing
    return Some(zero(T))
end
structural_zero(::StructuredMatrix{<:AbstractMatrix{T}}) where {T<:Number} =
    haszero(T) ? Some(zero(T)*I) : nothing

const ZeroAbsorbingFuncs = Union{typeof(*), typeof(dot), typeof(&), typeof(lcm)}

const _BuiltinReal = Union{Integer,Base.IEEEFloat,BigFloat,Rational{<:Integer}}
const _BuiltinNumber = Union{_BuiltinReal,Complex{<:_BuiltinReal}}

factor(probe, x) = nothing
function factor(probe, x::AbstractArray{T}) where {T<:Number}
    haszero(T) || return nothing
    # Whether a number of another type is finite can't be asked without more methods than
    # `f` needs, so look at the omitted elements
    probe.check[] || T <: Integer || all(x -> x isa _BuiltinNumber && isfinite(x), x) || (probe.check[] = true)
    return Some(zero(T))
end

# With a zero on the left these give a zero, unless the divisor is zero, NaN, or becomes zero in the
# type of the result. So look at the divisor, as `test/structuredbroadcast.jl` wants.
const LeftAbsorbingFuncs = Union{typeof(/), typeof(div), typeof(mod), typeof(rem)}
function divisor(probe, f, z, x::AbstractArray{T}, rest) where {T<:Number}
    for y in x
        iszero(y) && return nothing
        probe.check[] || iszero(f(z, y, rest...)) || (probe.check[] = true)
    end
    return Some(one(T))
end
divisor(probe, f, z, x, rest) = nothing

has_structure(x) = x isa StructuredMatrix
has_structure(bc::Broadcasted) = any(has_structure, bc.args)

@inline function fzero(probe, bc::Broadcasted)
    args = map(x -> fzero(probe, x), bc.args)::Tuple
    if bc.f isa ZeroAbsorbingFuncs && any(isnothing, args)
        # A placeholder alone cannot justify dropping entries in D .+ 2 .* A.
        # Even finite factors can overflow on conversion or in a partial product.
        if length(args) != 2 || eltype(bc.args[1]) !== eltype(bc.args[2]) ||
           !any(map((x, v) -> has_structure(x) && known_zero(v), bc.args, args))
            probe.check[] = true
        end
        args = map((x, v) -> isnothing(v) ? factor(probe, x) : v, bc.args, args)
    elseif bc.f isa LeftAbsorbingFuncs && length(args) >= 2 && isnothing(args[2])
        v = args[1]
        has_structure(bc.args[1]) && !isnothing(v) &&
            something(v) isa Number && iszero(something(v)) || return nothing
        # A rounding mode is part of the operation on each divisor.
        rest = Base.tail(Base.tail(args))
        any(isnothing, rest) && return nothing
        d = divisor(probe, bc.f, something(v), bc.args[2], map(something, rest))
        args = (v, d, rest...)
    end
    return probe_zero(bc.f, args)
end

@inline function probe_zero(f, args)
    any(isnothing, args) && return nothing
    vals = map(something, args)
    if f isa Union{typeof(+),typeof(-),typeof(*)} && all(x -> x isa Union{BitInteger,Base.IEEEFloat}, vals)
        return Some(f(vals...))
    end
    return try_probe(f, vals)
end

function try_probe(f, vals)
    # A probe may be outside the domain even though all real entries
    # are valid. Defer to the actual broadcast in that case.
    try
        return Some(f(vals...))
    catch e
        e isa Union{DivideError,DomainError,InexactError,OverflowError,ArgumentError,BoundsError} || rethrow()
        return nothing
    end
end

Base.similar(bc::Broadcasted{<:StructuredMatrixStyle}, ::Type{E}) where E = structured_similar(bc, E, false)
@inline function structured_similar(bc::Broadcasted{StructuredMatrixStyle{T}}, ::Type{ElType}, aligned) where {T,ElType}
    inds = axes(bc)
    fzerobc = fzeropreserving(bc, nothing, aligned)
    if fzerobc && (isstructurepreserving(bc) || !(T <: Union{UnitLowerTriangular,UnitUpperTriangular}))
        if T <: SymTridiagonal && !issymmetrypreserving(bc) && !isstructurepreserving(bc)
            return structured_similar(convert(Broadcasted{StructuredMatrixStyle{Tridiagonal}}, bc), ElType, aligned)
        end
        return structured_broadcast_alloc(bc, T, ElType, map(length, inds))
    elseif fzerobc && T <: UnitLowerTriangular
        return structured_similar(convert(Broadcasted{StructuredMatrixStyle{LowerTriangular}}, bc), ElType, aligned)
    elseif fzerobc && T <: UnitUpperTriangular
        return structured_similar(convert(Broadcasted{StructuredMatrixStyle{UpperTriangular}}, bc), ElType, aligned)
    end
    return similar(convert(Broadcasted{DefaultArrayStyle{ndims(bc)}}, bc), ElType)
end

function Base.similar(bc::Broadcasted{StructuredMatrixStyle{T}}, ::Type{ElType}) where {T<:Union{Symmetric,Hermitian},ElType}
    inds = axes(bc)
    # A symmetric value must support reflection, including on the diagonal.
    ElType <: Number || return similar(convert(Broadcasted{DefaultArrayStyle{2}}, bc), ElType)
    if preserves_reflection(T, bc)
        return structured_broadcast_alloc(bc, T, ElType, map(length, inds))
    end
    return similar(convert(Broadcasted{DefaultArrayStyle{2}}, bc), ElType)
end

isvalidstructbc(dest, bc::Broadcasted{T}) where {T<:StructuredMatrixStyle} =
    Broadcast.combine_styles(dest, bc) === Broadcast.combine_styles(dest) &&
    fzeropreserving(bc, dest)

isvalidstructbc(dest::Bidiagonal, bc::Broadcasted{StructuredMatrixStyle{Bidiagonal}}) =
    (size(dest, 1) < 2 || find_uplo(bc) == dest.uplo) &&
    fzeropreserving(bc, dest)

isvalidstructbc(dest::Symmetric, bc::Broadcasted{<:StructuredMatrixStyle}) =
    eltype(dest) <: Number && preserves_reflection(Symmetric, bc)
isvalidstructbc(dest::Hermitian, bc::Broadcasted{<:StructuredMatrixStyle}) =
    eltype(dest) <: Number && preserves_reflection(Hermitian, bc)

@inline function getindex(bc::Broadcasted, b::BandIndex)
    @boundscheck checkbounds(bc, b)
    @inbounds Broadcast._broadcast_getindex(bc, b)
end

Broadcast.newindex(A, b::BandIndex) = Broadcast.newindex(A, CartesianIndex(b))
function Broadcast.newindex(A::Union{Diagonal,Bidiagonal,Tridiagonal,SymTridiagonal,UpperOrLowerTriangular}, b::BandIndex)
    # Only square banded and triangular inputs can use a common index.
    size(A,1) > 1 ? b : BandIndex(0, 1)
end

# Recursively replace wrapped matrices by their parents to improve broadcasting performance
# We may do this because the indexing within `copyto!` is restricted to the stored indices
preprocess_broadcasted(::Type{T}, A) where {T} = _preprocess_broadcasted(T, A)
function preprocess_broadcasted(::Type{T}, bc::Broadcasted) where {T}
    args = map(x -> preprocess_broadcasted(T, x), bc.args)
    Broadcast.broadcasted(bc.f, args...)
end
# fallback case that doesn't unwrap at all
_preprocess_broadcasted(::Type, x) = x

_preprocess_broadcasted(::Type{Diagonal}, d::Diagonal) = d.diag
# A row or column stretches across the output diagonal. Its own
# diagonal would repeat just the first entry.
_preprocess_broadcasted(::Type{Diagonal}, A::AbstractMatrix) =
    size(A, 1) == size(A, 2) ? diagview(A) : vec(A)

_preprocess_broadcasted(::Type{LowerTriangular}, A) = lowertridata(A)
_preprocess_broadcasted(::Type{UpperTriangular}, A) = uppertridata(A)
_preprocess_broadcasted(::Type{UpperHessenberg}, A) = upperhessenbergdata(A)

_preprocess_broadcasted(::Type{Symmetric}, A::Symmetric) = parent(A)

# Unwrapped dense storage with equal axes needs neither singleton
# expansion nor another alias check. Use the same index in each parent.
@inline stored_value(bc, i) = bc.f(map(x -> x isa Number ? x : @inbounds(x[i]), bc.args)...)

# If the element type is not known, the values decide it. Take them from the
# full output, as for a `Matrix`: narrowing from the stored entries alone could
# choose a wrapper or lose the omitted zero.
dense_copy(bc) = copy(convert(Broadcasted{DefaultArrayStyle{2}}, bc))

@inline copy(bc::Broadcasted{<:StructuredMatrixStyle}) = structured_copy(bc, false)
@inline function structured_copy(bc::Broadcasted{<:StructuredMatrixStyle}, aligned)
    E = Broadcast.result_eltype(bc)
    isconcretetype(E) || return dense_copy(bc)
    return copyto!(structured_similar(bc, E, aligned), bc)
end

# Whether the types alone give a Hermitian result, which inference needs to see.
# Other calls compare both halves: a scale can be infinite, and `floor` isn't odd.
function reflects_by_type(bc, ::Type{E}) where {E}
    # Conjugation commutes with a product at one width, even at typemin.
    T = Union{Bool,BitInteger,BigInt}
    exact = Union{Hermitian{E},Hermitian{Complex{Bool}},HermOrSym{<:T},Diagonal{<:T}}
    bc.f === (*) && return E <: Complex{<:T} && all(x -> x isa exact, bc.args) ||
        all(x -> x isa Union{Integer,Hermitian}, bc.args) && count(x -> x isa Hermitian, bc.args) == 1
    bc.f isa Union{typeof(floor),typeof(ceil)} && return E <: Complex{<:Integer}
    bc.f === Base.literal_pow && return E <: Complex{<:T} && bc.args[1] isa Base.RefValue{typeof(^)} && bc.args[2] isa exact
    return !(bc.f isa typeof(/))
end

function structured_copy(bc::Broadcasted{StructuredMatrixStyle{T}}, aligned) where {T<:Union{Symmetric,Hermitian}}
    E = Broadcast.result_eltype(bc)
    isconcretetype(E) && reflection_candidate(T, bc) || return dense_copy(bc)
    if T === Hermitian && E <: Number && reflects_by_type(bc, E)
        dest = structured_broadcast_alloc(bc, T, E, map(length, axes(bc)))
        return copyto_triangle!(dest, bc)
    end
    if E <: Number && preserves_reflection(T, bc)
        return copyto!(similar(bc, E), bc)
    end
    # Compute once. The same matrix can back the wrapper or stand on its own.
    data = copyto!(Matrix{E}(undef, size(bc)), bc)
    wrapped = checked_reflection(T, data, broadcast_uplo(bc))
    return isnothing(wrapped) ? data : wrapped
end

function checked_reflection(T, data, uplo)
    try
        wrapped = T(data, uplo)
        # Include the diagonal: reading a Hermitian drops imaginary NaNs.
        for I in CartesianIndices(data)
            x, y = wrapped[I], data[I]
            isequal(x, y) || (x == y) === true || return nothing
        end
        return wrapped
    catch e
        # Some scalar types do not implement reflection, or are rectangular blocks.
        e isa Union{MethodError,TypeError,DimensionMismatch,ArgumentError} || rethrow()
        return nothing
    end
end

# Forward to vector broadcast even when inference does not know the output
# type. Check that narrowing still leaves a zero for the unstored entries.
function narrowed_diagonal(bc, ::Type{E}) where E
    D = Diagonal(copy(preprocess_broadcasted(Diagonal, bc)))
    # A nullable numeric vector narrows to numbers, a mix, or just missing.
    # Only the last case needs widening to represent the unstored zero.
    if E >: Missing && haszero(E) && D.diag isa Vector
        if eltype(D) === Missing && size(D, 1) >= 2
            return Diagonal(convert(Vector{E}, D.diag))
        end
        return D
    end
    (size(D, 1) < 2 || known_zero(structural_zero(D))) && return D
    return dense_copy(bc)
end

@inline function structured_copy(bc::Broadcasted{StructuredMatrixStyle{Diagonal}}, aligned)
    E = Broadcast.result_eltype(bc)
    fzeropreserving(bc, nothing, aligned) || return dense_copy(bc)
    if isconcretetype(E) && all(x -> x isa Number || (x isa Diagonal && x.diag isa Vector && axes(x) == axes(bc)), bc.args)
        src = preprocess_broadcasted(Diagonal, bc)
        data = similar(src, E)
        for i in eachindex(data)
            @inbounds data[i] = stored_value(src, i)
        end
        return Diagonal(data)
    end
    isconcretetype(E) || return narrowed_diagonal(bc, E)
    # Vector broadcast chooses storage, including ranges and sparse vectors.
    return Diagonal(copy(preprocess_broadcasted(Diagonal, bc)))
end

# Unalias the broadcast arguments from the destination, as `Broadcast.preprocess` does in the
# generic `copyto!`: the banded methods below write one band after the other, so an argument that
# shares band vectors with `dest` (e.g. `T .= T'` for a `Tridiagonal`) would be read after being
# overwritten. An argument that is `dest` itself is left alone, as elementwise writes are safe.
_unalias_bc(dest, bc::Broadcasted) =
    Broadcasted(bc.style, bc.f, map(arg -> _unalias_bc(dest, arg), bc.args), bc.axes)
_unalias_bc(dest, x) = Broadcast.broadcast_unalias(dest, x)

function copyto!(dest::Diagonal, bc::Broadcasted{<:StructuredMatrixStyle})
    isvalidstructbc(dest, bc) || return copyto!(dest, convert(Broadcasted{Nothing}, bc))
    bc = _unalias_bc(dest, bc)
    axs = axes(dest)
    axes(bc) == axs || Broadcast.throwdm(axes(bc), axs)
    for i in eachindex(dest.diag)
        dest.diag[i] = @inbounds bc[BandIndex(0, i)]
    end
    return dest
end

function copyto!(dest::Bidiagonal, bc::Broadcasted{<:StructuredMatrixStyle})
    isvalidstructbc(dest, bc) || return copyto!(dest, convert(Broadcasted{Nothing}, bc))
    bc = _unalias_bc(dest, bc)
    axs = axes(dest)
    axes(bc) == axs || Broadcast.throwdm(axes(bc), axs)
    for i in eachindex(dest.dv)
        dest.dv[i] = @inbounds bc[BandIndex(0, i)]
    end
    if dest.uplo == 'U'
        for i in eachindex(dest.ev)
            dest.ev[i] = @inbounds bc[BandIndex(1, i)]
        end
    else
        for i in eachindex(dest.ev)
            dest.ev[i] = @inbounds bc[BandIndex(-1, i)]
        end
    end
    return dest
end

function copyto!(dest::SymTridiagonal, bc::Broadcasted{<:StructuredMatrixStyle})
    isvalidstructbc(dest, bc) || return copyto!(dest, convert(Broadcasted{Nothing}, bc))
    bc = _unalias_bc(dest, bc)
    axs = axes(dest)
    axes(bc) == axs || Broadcast.throwdm(axes(bc), axs)
    for i in axs[1]
        dest.dv[i] = @inbounds bc[BandIndex(0, i)]
    end
    for i = 1:size(dest, 1)-1
        v = @inbounds bc[BandIndex(1, i)]
        isequal(v, transpose(@inbounds bc[BandIndex(-1, i)])) ||
            throw(ArgumentError(lazy"broadcasted assignment breaks symmetry between locations ($i, $(i+1)) and ($(i+1), $i)"))
        dest.ev[i] = v
    end
    return dest
end

function copyto!(dest::Tridiagonal, bc::Broadcasted{<:StructuredMatrixStyle})
    isvalidstructbc(dest, bc) || return copyto!(dest, convert(Broadcasted{Nothing}, bc))
    bc = _unalias_bc(dest, bc)
    axs = axes(dest)
    axes(bc) == axs || Broadcast.throwdm(axes(bc), axs)
    for i in eachindex(dest.d)
        dest.d[i] = @inbounds bc[BandIndex(0, i)]
    end
    for i in eachindex(dest.du)
        dest.du[i] = @inbounds bc[BandIndex(1, i)]
    end
    for i in eachindex(dest.dl)
        dest.dl[i] = @inbounds bc[BandIndex(-1, i)]
    end
    return dest
end

# A newly allocated triangle cannot alias an input. Check the shape and
# omitted zeros just once, before allocating its storage.
@inline function structured_copy(bc::Broadcasted{StructuredMatrixStyle{T}}, aligned) where {T<:Union{LowerTriangular,UpperTriangular}}
    E = Broadcast.result_eltype(bc)
    isconcretetype(E) || return dense_copy(bc)
    if fzeropreserving(bc, nothing, aligned)
        dest = structured_broadcast_alloc(bc, T, E, map(length, axes(bc)))
        axes(bc) == axes(dest) || Broadcast.throwdm(axes(bc), axes(dest))
        return copyto_triangle!(dest, preprocess_broadcasted(T, bc), T === UpperTriangular)
    end
    return copy(convert(Broadcasted{DefaultArrayStyle{2}}, bc))
end

function copyto!(dest::Union{LowerTriangular,UpperTriangular}, bc::Broadcasted{<:StructuredMatrixStyle})
    isvalidstructbc(dest, bc) || return copyto!(dest, convert(Broadcasted{Nothing}, bc))
    axes(bc) == axes(dest) || Broadcast.throwdm(axes(bc), axes(dest))
    T = dest isa UpperTriangular ? UpperTriangular : LowerTriangular
    return copyto_triangle!(dest, preprocess_broadcasted(T, _unalias_bc(dest, bc)), T === UpperTriangular)
end

function copyto!(dest::UpperHessenberg, bc::Broadcasted{<:StructuredMatrixStyle})
    isvalidstructbc(dest, bc) || return copyto!(dest, convert(Broadcasted{Nothing}, bc))
    axs = axes(dest)
    axes(bc) == axs || Broadcast.throwdm(axes(bc), axs)
    bc_unwrapped = preprocess_broadcasted(UpperHessenberg, _unalias_bc(dest, bc))
    for j in axs[2]
        for i in 1:min(size(dest.data,1), j+1)
            @inbounds dest.data[i,j] = bc_unwrapped[CartesianIndex(i, j)]
        end
    end
    return dest
end

# `preserves_reflection` looks at the expression and not at the values. If it
# cannot tell, compute the values and look at them. Do so before the first write:
# a refusal must leave `dest` as it was.
function copyto_reflected!(dest::Union{Symmetric,Hermitian}, bc)
    axes(bc) == axes(dest) || Broadcast.throwdm(axes(bc), axes(dest))
    # Reject incompatible halves before conversion. Widening may itself
    # break reflection if negating the smallest signed integer wrapped.
    src = dense_copy(bc)
    T, uplo = wrappertype(dest), sym_uplo(dest.uplo)
    # Compare elements directly: a temporary containing different kinds of
    # blocks may lack a wrapper even when each block can be stored in dest.
    for j in axes(src, 2), i in 1:j
        x, y = src[i,j], reflected(dest, src[j,i])
        isequal(x, y) || (x == y) === true ||
            throw(ArgumentError(LazyString("broadcast values cannot be represented by ", T)))
    end
    data = convert(Matrix{eltype(parent(dest))}, src)
    isnothing(checked_reflection(T, data, uplo)) &&
        throw(ArgumentError(LazyString("broadcast values cannot be represented by ", T)))
    upper = dest.uplo == 'U'
    for j in axes(data, 2), i in (upper ? (1:j) : (j:size(data, 1)))
        dest.data[i,j] = data[i,j]
    end
    return dest
end
reflected(::Symmetric, x) = x isa AbstractMatrix ? transpose(x) : x
reflected(::Hermitian, x) = x isa Union{Number,AbstractMatrix} ? adjoint(x) : x

@inline function copyto!(dest::Union{Symmetric,Hermitian}, bc::Broadcasted{<:StructuredMatrixStyle})
    isvalidstructbc(dest, bc) || return copyto_reflected!(dest, bc)
    axs = axes(dest)
    axes(bc) == axs || Broadcast.throwdm(axes(bc), axs)
    src = _unalias_bc(dest, bc)
    # Only matching storage permits reading a symmetric parent's data
    # directly. Always write the triangle observed by the destination.
    if find_uplo(src) == dest.uplo
        return copyto_triangle!(dest, preprocess_broadcasted(Symmetric, src))
    end
    return copyto_triangle!(dest, src)
end

@inline function copyto_triangle!(dest, src, upper=dest.uplo == 'U')
    axs = axes(dest)
    direct = all(x -> x isa Number || (x isa Matrix && axes(x) == axs), src.args)
    for j in axs[2]
        rows = upper ? (1:j) : (j:axs[1][end])
        for i in rows
            I = CartesianIndex(i, j)
            @inbounds dest.data[I] = direct ? stored_value(src, I) : src[I]
        end
    end
    return dest
end

# We can also implement `map` and its promotion in terms of broadcast with a stricter dimension check
function map(f::F, A::StructuredMatrix, Bs::Vararg{StructuredMatrix,N}) where {F,N}
    sz = size(A)
    for B in Bs
        size(B) == sz || Base.throw_promote_shape_mismatch(sz, size(B))
    end
    bc = Broadcast.broadcasted(f, A, Bs...)
    # Preserve the shape check through allocation when all the arguments
    # are structured and supply zeros outside the proposed pattern.
    if bc isa Broadcasted{<:StructuredMatrixStyle} &&
            all(x -> x isa StructuredMatrix && fits_pattern(bc.style, x), bc.args)
        return structured_copy(Broadcast.instantiate(bc), true)
    end
    return Broadcast.materialize(bc)
end

# A predicate has a Boolean result. If it rejects the implicit zero, the
# mask needs only the stored vector, without any widening to a dense matrix.
function Base.findall(testf::F, A::Diagonal) where {F<:Function}
    bc = Broadcast.broadcasted(testf, A)
    bc isa Broadcasted{StructuredMatrixStyle{Diagonal}} || return findall(Broadcast.materialize(bc))
    src = Broadcast.instantiate(bc)
    fzeropreserving(src) || return findall(dense_copy(src))
    return findall(Diagonal(copy(preprocess_broadcasted(Diagonal, src))))
end

# Keep Base's specialized membership search.
Base.findall(pred::Base.Fix2{typeof(in)}, A::Diagonal) =
    @invoke findall(pred, A::AbstractArray)

function Base.findall(D::Diagonal{Bool})
    indices = Vector{CartesianIndex{2}}(undef, count(D.diag))
    n = 0
    for i in eachindex(D.diag)
        if D.diag[i]
            n += 1
            indices[n] = CartesianIndex(i, i)
        end
    end
    return indices
end

# Mixed map always collects into a plain array. For equal axes the shape
# is already known. Start with the first value and use Base's widening
# loop without constructing a runtime type bound for a nullable result.
map(f::F, A::StructuredMatrix, B::Matrix) where F = map_dense(f, A, B)
map(f::F, A::Matrix, B::StructuredMatrix) where F = map_dense(f, A, B)
function map_dense(f::F, A, B) where F
    itr = Base.Generator(f, A, B)
    axes(A) == axes(B) || return collect(itr)
    y = iterate(itr)
    y === nothing && return collect(itr)
    v, state = y
    return Base.collect_to_with_first!(Matrix{typeof(v)}(undef, size(A)), v, itr, state)
end

# This file is a part of Julia. License is MIT: https://julialang.org/license

# Methods operating on different special matrix types

# Derive the dimensions of zero blocks from the diagonal blocks.
function Matrix(A::BandedMatrix)
    T = eltype(A)
    S = T <: AbstractMatrix ? T : promote_type(T, typeof(zero(T)))
    return Matrix{S}(A)
end
Array(A::BandedMatrix) = Matrix(A)

_zero_band!(v::AbstractVector{T}) where {T} = fill!(v, zero(T))
_zero_band!(v::AbstractVector{<:AbstractMatrix}) = map!(zero, v, v)

# An unassigned block has no shape. Moving the bands doesn't need one.
_all_assigned(v::AbstractVector) = all(i -> isassigned(v, i), eachindex(v))
_diagonal_band(A::Diagonal) = A.diag
_diagonal_band(A::Union{Bidiagonal,SymTridiagonal}) = A.dv
_diagonal_band(A::Tridiagonal) = A.d
_other_bands_assigned(A::Diagonal) = true
_other_bands_assigned(A::Union{Bidiagonal,SymTridiagonal}) = _all_assigned(A.ev)
_other_bands_assigned(A::Tridiagonal) = _all_assigned(A.dl) && _all_assigned(A.du)

function _map_assigned!(f, v::AbstractVector)
    for i in eachindex(v)
        isassigned(v, i) && (v[i] = f(v[i]))
    end
    return v
end

# Whether the zero blocks (i, j) and (j, i) have equal shapes for all i and j.
# Unassigned blocks fit. The blocks beside the diagonal aren't looked at.
_zero_blocks_fit(A::BandedMatrix) = _equal_axes(_diagonal_band(A))
function _zero_blocks_fit(A::Union{Tridiagonal,SymTridiagonal})
    n = size(A, 1)
    n <= 2 && return true
    d = _diagonal_band(A)
    n == 3 && return !_all_assigned(d) || axes(d[1]) == axes(d[3])
    return _equal_axes(d)
end
_equal_axes(d::AbstractVector) = !_all_assigned(d) || allequal(axes, d)

function permutedims(A::BandedMatrix)
    # Reading the blocks of another storage may fail, or compute them.
    if eltype(A) <: AbstractMatrix && _diagonal_band(A) isa DenseVector &&
            !_zero_blocks_fit(A) && _other_bands_assigned(A)
        # Moving a rectangular zero block without transposing it can change
        # its shape relative to the diagonal. Store those blocks explicitly.
        return @invoke permutedims(A::AbstractArray, (2, 1))
    end
    return _permutedims(A)
end
function permutedims(A::BandedMatrix, perm)
    Base.checkdims_perm(axes(A), axes(A), perm)
    NTuple{2}(perm) == (2, 1) ? permutedims(A) : A
end

# Interconversion between special matrix types

# conversions from Diagonal to other special matrix types
Bidiagonal(A::Diagonal) = Bidiagonal(_diag_and_zeros(A.diag)..., :U)
SymTridiagonal(A::Diagonal) = SymTridiagonal(_diag_and_zeros(A.diag)...)
function Tridiagonal(A::Diagonal)
    d, z = _diag_and_zeros(A.diag)
    Tridiagonal(z, d, copy(z))
end
# The bands of a matrix have one type. `similar` of a range or a view has another one.
function _diag_and_zeros(d::AbstractVector)
    z = fill!(similar(d, max(length(d)-1, 0)), 0)
    return (d isa typeof(z) ? d : convert(typeof(z), d)), z
end

# conversions from Bidiagonal to other special matrix types
Diagonal(A::Bidiagonal) = Diagonal(A.dv)
SymTridiagonal(A::Bidiagonal) =
    iszero(A.ev) ? SymTridiagonal(A.dv, A.ev) :
        throw(ArgumentError("matrix cannot be represented as SymTridiagonal"))
function Tridiagonal(A::Bidiagonal)
    # ensure that the types are identical, even if zero returns a different type
    z = zero(A.ev)
    V = z isa typeof(A.ev) ? typeof(A.ev) : typeof(similar(A.ev))
    dv, ev, z = convert(V, A.dv), convert(V, A.ev), convert(V, z)
    Tridiagonal(A.uplo == 'U' ? z : ev, dv, A.uplo == 'U' ? ev : z)
end

_diagview(S::SymTridiagonal{<:Number}) = S.dv
_diagview(S::SymTridiagonal) = diagview(S)

# conversions from SymTridiagonal to other special matrix types
Diagonal(A::SymTridiagonal) = Diagonal(_diagview(A))

Bidiagonal(A::SymTridiagonal{<:Number}) =
    iszero(A.ev) ? Bidiagonal(A.dv, A.ev, :U) :
        throw(ArgumentError("matrix cannot be represented as Bidiagonal"))
Tridiagonal(A::SymTridiagonal{<:Number}) =
    Tridiagonal(A.ev, A.dv, A.ev)

# conversions from Tridiagonal to other special matrix types
Diagonal(A::Tridiagonal) = Diagonal(A.d)
Bidiagonal(A::Tridiagonal) =
    iszero(A.dl) ? Bidiagonal(A.d, A.du, :U) :
    iszero(A.du) ? Bidiagonal(A.d, A.dl, :L) :
        throw(ArgumentError("matrix cannot be represented as Bidiagonal"))

# conversions from AbstractTriangular to special matrix types
Bidiagonal(A::AbstractTriangular) =
    isbanded(A, 0, 1) ? Bidiagonal(diag(A, 0), diag(A,  1), :U) : # is upper bidiagonal
    isbanded(A, -1, 0) ? Bidiagonal(diag(A, 0), diag(A, -1), :L) : # is lower bidiagonal
        throw(ArgumentError("matrix cannot be represented as Bidiagonal"))

_lucopy(A::Bidiagonal, T) = copymutable_oftype(Tridiagonal(A), T)
_lucopy(A::Diagonal, T)   = copymutable_oftype(Tridiagonal(A), T)
function _lucopy(A::SymTridiagonal, T)
    du = copy_similar(A.ev, T)
    dl = copy.(transpose.(du))
    d  = copy_similar(A.dv, T)
    return Tridiagonal(dl, d, du)
end

const ConvertibleSpecialMatrix = Union{Diagonal,Bidiagonal,SymTridiagonal,Tridiagonal,AbstractTriangular}
const PossibleTriangularMatrix = Union{Diagonal, Bidiagonal, AbstractTriangular}

convert(::Type{T}, m::ConvertibleSpecialMatrix) where {T<:Diagonal}       = m isa T ? m :
    isdiag(m) ? T(m)::T : throw(ArgumentError("matrix cannot be represented as Diagonal"))
convert(::Type{T}, m::ConvertibleSpecialMatrix) where {T<:SymTridiagonal} = m isa T ? m :
    issymmetric(m) && isbanded(m, -1, 1) ? T(m)::T : throw(ArgumentError("matrix cannot be represented as SymTridiagonal"))
convert(::Type{T}, m::ConvertibleSpecialMatrix) where {T<:Tridiagonal}    = m isa T ? m :
    isbanded(m, -1, 1) ? T(m)::T : throw(ArgumentError("matrix cannot be represented as Tridiagonal"))

convert(::Type{T}, m::Union{LowerTriangular,UnitLowerTriangular}) where {T<:LowerTriangular} = m isa T ? m : T(m)::T
convert(::Type{T}, m::Union{UpperTriangular,UnitUpperTriangular}) where {T<:UpperTriangular} = m isa T ? m : T(m)::T
convert(::Type{T}, m::UnitLowerTriangular) where {T<:UnitLowerTriangular} = m isa T ? m : T(m)::T
convert(::Type{T}, m::UnitUpperTriangular) where {T<:UnitUpperTriangular} = m isa T ? m : T(m)::T

convert(::Type{T}, m::PossibleTriangularMatrix) where {T<:LowerTriangular} = m isa T ? m :
    istril(m) ? T(m)::T : throw(ArgumentError("matrix cannot be represented as LowerTriangular"))
convert(::Type{T}, m::PossibleTriangularMatrix) where {T<:UpperTriangular} = m isa T ? m :
    istriu(m) ? T(m)::T : throw(ArgumentError("matrix cannot be represented as UpperTriangular"))

# Constructs two method definitions taking into account (assumed) commutativity
# e.g. @commutative f(x::S, y::T) where {S,T} = x+y is the same is defining
#     f(x::S, y::T) where {S,T} = x+y
#     f(y::T, x::S) where {S,T} = f(x, y)
macro commutative(myexpr)
    @assert Base.is_function_def(myexpr) # Make sure it is a function definition
    y = copy(myexpr.args[1].args[2:end])
    reverse!(y)
    reversed_call = Expr(:(=), Expr(:call,myexpr.args[1].args[1],y...), myexpr.args[1])
    esc(Expr(:block, myexpr, reversed_call))
end

for op in (:+, :-)
    for (matrixtype, uplo, converttype) in ((:UpperTriangular, 'U', :UpperTriangular),
                                            (:UnitUpperTriangular, 'U', :UpperTriangular),
                                            (:LowerTriangular, 'L', :LowerTriangular),
                                            (:UnitLowerTriangular, 'L', :LowerTriangular))
        @eval begin
            function ($op)(A::$matrixtype, B::Bidiagonal)
                if B.uplo == $uplo
                    ($op)(A, convert($converttype, B))
                else
                    ($op).(A, B)
                end
            end

            function ($op)(A::Bidiagonal, B::$matrixtype)
                if A.uplo == $uplo
                    ($op)(convert($converttype, A), B)
                else
                    ($op).(A, B)
                end
            end
        end
    end
end

(*)(Da::Diagonal, A::BandedMatrix, Db::Diagonal) = _tri_matmul(Da, A, Db)

# disambiguation between triangular and banded matrices, banded ones "dominate"
_mul!(C::AbstractMatrix, A::AbstractTriangular, B::BandedMatrix, alpha::Number, beta::Number) =
    @stable_muladdmul _mul!(C, A, B, MulAddMul(alpha, beta))
_mul!(C::AbstractMatrix, A::BandedMatrix, B::AbstractTriangular, alpha::Number, beta::Number) =
    @stable_muladdmul _mul!(C, A, B, MulAddMul(alpha, beta))

# specialized +/- for structured matrices. If these are removed, it falls
# back to broadcasting which has ~2-10x speed regressions.
# For the other structure matrix pairs, broadcasting works well.

# For structured matrix types with different non-zero diagonals the underlying
# representations must be promoted to the same type.
# For example, in Diagonal + Bidiagonal only the main diagonal is touched so
# the off diagonal could be a different type after the operation resulting in
# an error. See issue #28994

@commutative function (+)(A::Bidiagonal, B::Diagonal)
    newdv = A.dv + B.diag
    Bidiagonal(newdv, typeof(newdv)(A.ev), A.uplo)
end

function (-)(A::Bidiagonal, B::Diagonal)
    newdv = A.dv - B.diag
    Bidiagonal(newdv, typeof(newdv)(A.ev), A.uplo)
end

function (-)(A::Diagonal, B::Bidiagonal)
    newdv = A.diag - B.dv
    Bidiagonal(newdv, typeof(newdv)(-B.ev), B.uplo)
end

# Return a SymTridiagonal if the elements of `newdv` are
# statically known to be symmetric. Return a Tridiagonal otherwise
function _symtri_or_tri(dl, d, du)
    new_du = oftype(d, du)
    new_dl = oftype(d, dl)
    if symmetric_type(eltype(d)) == eltype(d)
        SymTridiagonal(d, new_du)
    else
        Tridiagonal(new_dl, d, new_du)
    end
end

@commutative function (+)(A::Diagonal, B::SymTridiagonal)
    newdv = A.diag + _diagview(B)
    _symtri_or_tri(_evview_transposed(B), newdv, B.ev)
end

function (-)(A::Diagonal, B::SymTridiagonal)
    newdv = A.diag - _diagview(B)
    _symtri_or_tri(-_evview_transposed(B), newdv, -B.ev)
end

function (-)(A::SymTridiagonal, B::Diagonal)
    newdv = _diagview(A) - B.diag
    _symtri_or_tri(_evview_transposed(A), newdv, A.ev)
end

# this set doesn't have the aforementioned problem
_evview_transposed(S::SymTridiagonal{<:Number}) = S.ev
_evview_transposed(S::SymTridiagonal) = transpose.(S.ev)
@commutative function (+)(A::Tridiagonal, B::SymTridiagonal)
    Tridiagonal(A.dl+_evview_transposed(B), A.d+_diagview(B), A.du+B.ev)
end
function -(A::Tridiagonal, B::SymTridiagonal)
    Tridiagonal(A.dl-_evview_transposed(B), A.d-_diagview(B), A.du-B.ev)
end
function -(A::SymTridiagonal, B::Tridiagonal)
    Tridiagonal(_evview_transposed(A)-B.dl, _diagview(A)-B.d, A.ev-B.du)
end

@commutative function (+)(A::Diagonal, B::Tridiagonal)
    newdv = A.diag + B.d
    Tridiagonal(typeof(newdv)(B.dl), newdv, typeof(newdv)(B.du))
end

function (-)(A::Diagonal, B::Tridiagonal)
    newdv = A.diag - B.d
    Tridiagonal(typeof(newdv)(-B.dl), newdv, typeof(newdv)(-B.du))
end

function (-)(A::Tridiagonal, B::Diagonal)
    newdv = A.d - B.diag
    Tridiagonal(typeof(newdv)(A.dl), newdv, typeof(newdv)(A.du))
end

@commutative function (+)(A::Bidiagonal, B::Tridiagonal)
    newdv = A.dv + B.d
    Tridiagonal((A.uplo == 'U' ? (typeof(newdv)(B.dl), newdv, A.ev+B.du) : (A.ev+B.dl, newdv, typeof(newdv)(B.du)))...)
end

function (-)(A::Bidiagonal, B::Tridiagonal)
    newdv = A.dv - B.d
    Tridiagonal((A.uplo == 'U' ? (typeof(newdv)(-B.dl), newdv, A.ev-B.du) : (A.ev-B.dl, newdv, typeof(newdv)(-B.du)))...)
end

function (-)(A::Tridiagonal, B::Bidiagonal)
    newdv = A.d - B.dv
    Tridiagonal((B.uplo == 'U' ? (typeof(newdv)(A.dl), newdv, A.du-B.ev) : (A.dl-B.ev, newdv, typeof(newdv)(A.du)))...)
end

@commutative function (+)(A::Bidiagonal, B::SymTridiagonal)
    newdv = A.dv + _diagview(B)
    Tridiagonal((A.uplo == 'U' ? (typeof(newdv)(_evview_transposed(B)), newdv, A.ev+B.ev) : (A.ev+_evview_transposed(B), newdv, typeof(newdv)(B.ev)))...)
end

function (-)(A::Bidiagonal, B::SymTridiagonal)
    newdv = A.dv - _diagview(B)
    Tridiagonal((A.uplo == 'U' ? (typeof(newdv)(-_evview_transposed(B)), newdv, A.ev-B.ev) : (A.ev-_evview_transposed(B), newdv, typeof(newdv)(-B.ev)))...)
end

function (-)(A::SymTridiagonal, B::Bidiagonal)
    newdv = _diagview(A) - B.dv
    Tridiagonal((B.uplo == 'U' ? (typeof(newdv)(_evview_transposed(A)), newdv, A.ev-B.ev) : (_evview_transposed(A)-B.ev, newdv, typeof(newdv)(A.ev)))...)
end

@commutative function (+)(A::Tridiagonal, B::UniformScaling)
    newd = A.d .+ Ref(B)
    Tridiagonal(typeof(newd)(A.dl), newd, typeof(newd)(A.du))
end

@commutative function (+)(A::SymTridiagonal, B::UniformScaling)
    newdv = A.dv .+ Ref(B)
    SymTridiagonal(newdv, typeof(newdv)(A.ev))
end

@commutative function (+)(A::Bidiagonal, B::UniformScaling)
    newdv = A.dv .+ Ref(B)
    Bidiagonal(newdv, typeof(newdv)(A.ev), A.uplo)
end

@commutative function (+)(A::Diagonal, B::UniformScaling)
    Diagonal(A.diag .+ Ref(B))
end

# StructuredMatrix - UniformScaling = StructuredMatrix + (-UniformScaling) =>
# no need to define reversed order
function (-)(A::UniformScaling, B::Tridiagonal)
    d = Ref(A) .- B.d
    Tridiagonal(convert(typeof(d), -B.dl), d, convert(typeof(d), -B.du))
end
function (-)(A::UniformScaling, B::SymTridiagonal)
    dv = Ref(A) .- B.dv
    SymTridiagonal(dv, convert(typeof(dv), -B.ev))
end
function (-)(A::UniformScaling, B::Bidiagonal)
    dv = Ref(A) .- B.dv
    Bidiagonal(dv, convert(typeof(dv), -B.ev), B.uplo)
end
function (-)(A::UniformScaling, B::Diagonal)
    Diagonal(Ref(A) .- B.diag)
end

for f in (:+, :-)
    @eval function $f(D::Diagonal{<:Number}, S::Symmetric)
        uplo = _sym_uplo(S.uplo)
        return Symmetric(parentof_applytri($f, Symmetric(D, uplo), S), uplo)
    end
    @eval function $f(S::Symmetric, D::Diagonal{<:Number})
        uplo = _sym_uplo(S.uplo)
        return Symmetric(parentof_applytri($f, S, Symmetric(D, uplo)), uplo)
    end
    @eval function $f(D::Diagonal{<:Real}, H::Hermitian)
        uplo = _sym_uplo(H.uplo)
        return Hermitian(parentof_applytri($f, Hermitian(D, uplo), H), uplo)
    end
    @eval function $f(H::Hermitian, D::Diagonal{<:Real})
        uplo = _sym_uplo(H.uplo)
        return Hermitian(parentof_applytri($f, H, Hermitian(D, uplo)), uplo)
    end
end

## Diagonal construction from UniformScaling
Diagonal{T}(s::UniformScaling, m::Integer) where {T} = Diagonal{T}(fill(T(s.λ), m))
Diagonal(s::UniformScaling, m::Integer) = Diagonal{eltype(s)}(s, m)

Base.muladd(A::Union{Diagonal, UniformScaling}, B::Union{Diagonal, UniformScaling}, z::Union{Diagonal, UniformScaling}) =
    Diagonal(_diag_or_value(A) .* _diag_or_value(B) .+ _diag_or_value(z))

_diag_or_value(A::Diagonal) = A.diag
_diag_or_value(A::UniformScaling) = A.λ

# fill[stored]! methods
"""
    fillstored!(A::AbstractMatrix, x)

Fill only the stored indices of a structured matrix `A` with the value `x`.

# Example
```jldoctest
julia> A = Tridiagonal(zeros(2), zeros(3), zeros(2))
3×3 Tridiagonal{Float64, Vector{Float64}}:
 0.0  0.0   ⋅
 0.0  0.0  0.0
  ⋅   0.0  0.0

julia> LinearAlgebra.fillstored!(A, 2)
3×3 Tridiagonal{Float64, Vector{Float64}}:
 2.0  2.0   ⋅
 2.0  2.0  2.0
  ⋅   2.0  2.0
```
"""
fillstored!(A::Diagonal, x) = (fill!(A.diag, x); A)
fillstored!(A::Bidiagonal, x) = (fill!(A.dv, x); fill!(A.ev, x); A)
fillstored!(A::Tridiagonal, x) = (fill!(A.dl, x); fill!(A.d, x); fill!(A.du, x); A)
function fillstored!(A::SymTridiagonal, x)
    issymmetric(x) || throw(ArgumentError("cannot set a diagonal entry of a SymTridiagonal to an asymmetric value"))
    (fill!(A.dv, x); fill!(A.ev, x); A)
end

_small_enough(A::Union{Diagonal, Bidiagonal}) = size(A, 1) <= 1
_small_enough(A::Tridiagonal) = size(A, 1) <= 2
_small_enough(A::SymTridiagonal) = size(A, 1) <= 2

function fill!(A::Union{Diagonal,Bidiagonal,Tridiagonal}, x)
    xT = convert(eltype(A), x)
    (iszero(xT) || _small_enough(A)) && return fillstored!(A, xT)
    throw(ArgumentError(lazy"array of type $(typeof(A)) and size $(size(A)) can
    not be filled with $x, since some of its entries are constrained."))
end
function fill!(A::SymTridiagonal, x)
    issymmetric(x) || throw(ArgumentError("cannot fill a SymTridiagonal with an asymmetric value"))
    xT = convert(eltype(A), x)
    (iszero(xT) || _small_enough(A)) && return fillstored!(A, xT)
    throw(ArgumentError(lazy"array of type $(typeof(A)) and size $(size(A)) can
    not be filled with $x, since some of its entries are constrained."))
end

one(D::Diagonal) = Diagonal(one.(D.diag))
one(A::Bidiagonal{T}) where T = Bidiagonal(fill!(similar(A.dv, typeof(one(T))), one(T)), fill!(similar(A.ev, typeof(one(T))), zero(one(T))), A.uplo)
one(A::Tridiagonal{T}) where T = Tridiagonal(fill!(similar(A.du, typeof(one(T))), zero(one(T))), fill!(similar(A.d, typeof(one(T))), one(T)), fill!(similar(A.dl, typeof(one(T))), zero(one(T))))
one(A::SymTridiagonal{T}) where T = SymTridiagonal(fill!(similar(A.dv, typeof(one(T))), one(T)), fill!(similar(A.ev, typeof(one(T))), zero(one(T))))
for t in (:LowerTriangular, :UnitLowerTriangular, :UpperTriangular, :UnitUpperTriangular)
    @eval one(A::$t) = $t(one(parent(A)))
    @eval oneunit(A::$t) = $t(oneunit(parent(A)))
end

zero(D::Diagonal) = Diagonal(zero.(D.diag))
oneunit(D::Diagonal) = Diagonal(oneunit.(D.diag))

isdiag(A::HermOrSym{<:Any,<:Diagonal}) = isdiag(parent(A))
dot(x::AbstractVector, A::RealHermSymComplexSym{<:Real,<:Diagonal}, y::AbstractVector) =
    dot(x, A.data, y)

# O(N) implementations using the banded structure
function copyto!(dest::BandedMatrix, src::BandedMatrix)
    if axes(dest) == axes(src)
        # the bands are copied one after the other, so a source sharing band vectors with `dest`
        # (e.g. `copyto!(T, T')` for a `Tridiagonal`) must be unaliased first
        _copyto_banded!(dest, Base.unalias(dest, src))
    else
        @invoke copyto!(dest::AbstractMatrix, src::AbstractMatrix)
    end
    return dest
end
function _copyto_banded!(T::Tridiagonal, D::Diagonal)
    T.d .= D.diag
    T.dl .= diagview(D, -1)
    T.du .= diagview(D,  1)
    return T
end
function _copyto_banded!(SymT::SymTridiagonal, D::Diagonal)
    issymmetric(D) || throw(ArgumentError("cannot copy a non-symmetric Diagonal matrix to a SymTridiagonal"))
    SymT.dv .= D.diag
    _ev = SymT.ev
    _ev .= diagview(D,  1)
    return SymT
end
function _copyto_banded!(B::Bidiagonal, D::Diagonal)
    B.dv .= D.diag
    B.ev .= diagview(D, _offdiagind(B.uplo))
    return B
end
function _copyto_banded!(D::Diagonal, B::Bidiagonal)
    isdiag(B) ||
        throw(ArgumentError("cannot copy a Bidiagonal with a non-zero off-diagonal band to a Diagonal"))
    D.diag .= B.dv
    return D
end
function _copyto_banded!(D::Diagonal, T::Tridiagonal)
    isdiag(T) ||
        throw(ArgumentError("cannot copy a Tridiagonal with a non-zero off-diagonal band to a Diagonal"))
    D.diag .= T.d
    return D
end
function _copyto_banded!(D::Diagonal, SymT::SymTridiagonal)
    isdiag(SymT) ||
        throw(ArgumentError("cannot copy a SymTridiagonal with a non-zero off-diagonal band to a Diagonal"))
    # we broadcast identity for numbers using the fact that symmetric(x::Number) = x
    # this potentially allows us to access faster copyto! paths
    _symmetric = eltype(SymT) <: Number ? identity : symmetric
    D.diag .= _symmetric.(SymT.dv)
    return D
end
function _copyto_banded!(T::Tridiagonal, B::Bidiagonal)
    T.d .= B.dv
    if B.uplo == 'U'
        T.du .= B.ev
        T.dl .= diagview(B,-1)
    else
        T.dl .= B.ev
        T.du .= diagview(B, 1)
    end
    return T
end
function _copyto_banded!(SymT::SymTridiagonal, B::Bidiagonal)
    issymmetric(B) || throw(ArgumentError("cannot copy a non-symmetric Bidiagonal matrix to a SymTridiagonal"))
    SymT.dv .= B.dv
    _ev = SymT.ev
    _ev .= B.ev
    return SymT
end
function _copyto_banded!(B::Bidiagonal, T::Tridiagonal)
    if B.uplo == 'U' && !iszero(T.dl)
        throw(ArgumentError("cannot copy a Tridiagonal with a non-zero subdiagonal to a Bidiagonal with uplo=:U"))
    elseif B.uplo == 'L' && !iszero(T.du)
        throw(ArgumentError("cannot copy a Tridiagonal with a non-zero superdiagonal to a Bidiagonal with uplo=:L"))
    end
    B.dv .= T.d
    B.ev .= B.uplo == 'U' ? T.du : T.dl
    return B
end
function _copyto_banded!(B::Bidiagonal, SymT::SymTridiagonal)
    isdiag(SymT) ||
        throw(ArgumentError("cannot copy a SymTridiagonal with a non-zero off-diagonal band to a Bidiagonal"))
    # we broadcast identity for numbers using the fact that symmetric(x::Number) = x
    # this potentially allows us to access faster copyto! paths
    _symmetric = eltype(SymT) <: Number ? identity : symmetric
    B.dv .= _symmetric.(SymT.dv)
    return B
end

# equals and approx equals methods for structured matrices
# SymTridiagonal == Tridiagonal is already defined in tridiag.jl

==(A::Diagonal, B::Bidiagonal) = iszero(B.ev) && A.diag == B.dv
==(A::Diagonal, B::SymTridiagonal) = iszero(B.ev) && A.diag == _diagview(B)
==(B::Bidiagonal, A::Diagonal) = A == B
==(A::Diagonal, B::Tridiagonal) = iszero(B.dl) && iszero(B.du) && A.diag == B.d
==(B::Tridiagonal, A::Diagonal) = A == B

function ==(A::Bidiagonal, B::Tridiagonal)
    if A.uplo == 'U'
        return iszero(B.dl) && A.dv == B.d && A.ev == B.du
    else
        return iszero(B.du) && A.dv == B.d && A.ev == B.dl
    end
end
==(B::Tridiagonal, A::Bidiagonal) = A == B

==(A::Bidiagonal, B::SymTridiagonal) = iszero(B.ev) && iszero(A.ev) && A.dv == _diagview(B)
==(B::SymTridiagonal, A::Bidiagonal) = A == B

# TODO: remove these deprecations (used by SparseArrays in the past)
const _DenseConcatGroup = Union{}
const _SpecialArrays = Union{}

promote_to_array_type(::Tuple) = Matrix

# promote_to_arrays(n,k, T, A...) promotes any UniformScaling matrices
# in A to matrices of type T and sizes given by n[k:end].  n is an array
# so that the same promotion code can be used for hvcat.  We pass the type T
# so that we can re-use this code for sparse-matrix hcat etcetera.
promote_to_arrays_(n::Int, ::Type, a::Number) = a
promote_to_arrays_(n::Int, ::Type{Matrix}, J::UniformScaling{T}) where {T} = Matrix(J, n, n)
promote_to_arrays_(n::Int, ::Type, A::AbstractArray) = A
promote_to_arrays_(n::Int, ::Type, A::AbstractQ) = collect(A)
promote_to_arrays(n,k, ::Type) = ()
promote_to_arrays(n,k, ::Type{T}, A) where {T} = (promote_to_arrays_(n[k], T, A),)
promote_to_arrays(n,k, ::Type{T}, A, B) where {T} =
    (promote_to_arrays_(n[k], T, A), promote_to_arrays_(n[k+1], T, B))
promote_to_arrays(n,k, ::Type{T}, A, B, C) where {T} =
    (promote_to_arrays_(n[k], T, A), promote_to_arrays_(n[k+1], T, B), promote_to_arrays_(n[k+2], T, C))
promote_to_arrays(n,k, ::Type{T}, A, B, Cs...) where {T} =
    (promote_to_arrays_(n[k], T, A), promote_to_arrays_(n[k+1], T, B), promote_to_arrays(n,k+2, T, Cs...)...)

_us2number(A) = A
_us2number(J::UniformScaling) = J.λ

for (f, _f, dim, name) in ((:hcat, :_hcat, 1, "rows"), (:vcat, :_vcat, 2, "cols"))
    @eval begin
        @inline $f(A::Union{AbstractArray,AbstractQ,UniformScaling}...) = $_f(A...)
        # if there's a Number present, J::UniformScaling must be 1x1-dimensional
        @inline $f(A::Union{AbstractArray,AbstractQ,UniformScaling,Number}...) = $f(map(_us2number, A)...)
        function $_f(A::Union{AbstractArray,AbstractQ,UniformScaling,Number}...; array_type = promote_to_array_type(A))
            n = -1
            for a in A
                if !isa(a, UniformScaling)
                    require_one_based_indexing(a)
                    na = size(a,$dim)
                    n >= 0 && n != na &&
                        throw(DimensionMismatch(string("number of ", $name,
                            " of each array must match (got ", n, " and ", na, ")")))
                    n = na
                end
            end
            n == -1 && throw(ArgumentError($("$f of only UniformScaling objects cannot determine the matrix size")))
            return cat(promote_to_arrays(fill(n, length(A)), 1, array_type, A...)..., dims=Val(3-$dim))
        end
    end
end

hvcat(rows::Tuple{Vararg{Int}}, A::Union{AbstractArray,AbstractQ,UniformScaling}...) = _hvcat(rows, A...)
hvcat(rows::Tuple{Vararg{Int}}, A::Union{AbstractArray,AbstractQ,UniformScaling,Number}...) = _hvcat(rows, A...)
function _hvcat(rows::Tuple{Vararg{Int}}, A::Union{AbstractArray,AbstractQ,UniformScaling,Number}...; array_type = promote_to_array_type(A))
    require_one_based_indexing(A...)
    nr = length(rows)
    sum(rows) == length(A) || throw(ArgumentError("mismatch between row sizes and number of arguments"))
    n = fill(-1, length(A))
    needcols = false # whether we also need to infer some sizes from the column count
    j = 0
    for i = 1:nr # infer UniformScaling sizes from row counts, if possible:
        ni = -1 # number of rows in this block-row, -1 indicates unknown
        for k = 1:rows[i]
            if !isa(A[j+k], UniformScaling)
                na = size(A[j+k], 1)
                ni >= 0 && ni != na &&
                    throw(DimensionMismatch("mismatch in number of rows"))
                ni = na
            end
        end
        if ni >= 0
            for k = 1:rows[i]
                n[j+k] = ni
            end
        else # row consisted only of UniformScaling objects
            needcols = true
        end
        j += rows[i]
    end
    if needcols # some sizes still unknown, try to infer from column count
        nc = -1
        j = 0
        for i = 1:nr
            nci = 0
            rows[i] > 0 && n[j+1] == -1 && (j += rows[i]; continue)
            for k = 1:rows[i]
                nci += isa(A[j+k], UniformScaling) ? n[j+k] : size(A[j+k], 2)
            end
            nc >= 0 && nc != nci && throw(DimensionMismatch("mismatch in number of columns"))
            nc = nci
            j += rows[i]
        end
        nc == -1 && throw(ArgumentError("sizes of UniformScalings could not be inferred"))
        j = 0
        for i = 1:nr
            if rows[i] > 0 && n[j+1] == -1 # this row consists entirely of UniformScalings
                nci, r = divrem(nc, rows[i])
                r != 0 && throw(DimensionMismatch("indivisible UniformScaling sizes"))
                for k = 1:rows[i]
                    n[j+k] = nci
                end
            end
            j += rows[i]
        end
    end
    Amat = promote_to_arrays(n, 1, array_type, A...)
    # We have two methods for promote_to_array_type, one returning Matrix and
    # another one returning SparseMatrixCSC (in SparseArrays.jl). In the dense
    # case, we cannot call hvcat for the promoted UniformScalings because this
    # causes a stack overflow. In the sparse case, however, we cannot call
    # typed_hvcat because we need a sparse output.
    if array_type == Matrix
        return typed_hvcat(promote_eltype(Amat...), rows, Amat...)
    else
        return hvcat(rows, Amat...)
    end
end

# tridiagonal cholesky factorization
function cholesky(S::RealSymHermitian{<:BiTriSym}, ::NoPivot = NoPivot(); check::Bool = true)
    T = choltype(S)
    B = Bidiagonal{T}(diag(S, 0), diag(S, S.uplo == 'U' ? 1 : -1), _sym_uplo(S.uplo))
    cholesky!(Hermitian(B, _sym_uplo(S.uplo)), NoPivot(); check = check)
end

# istriu/istril for triangular wrappers of structured matrices
_istril(A::LowerTriangular{<:Any, <:BandedMatrix}, k) = _iszerodiag(parent(A), 0) && (k == -1 || _iszerodiag(parent(A), -1))
_istriu(A::UpperTriangular{<:Any, <:BandedMatrix}, k) = _iszerodiag(parent(A), 0) && (k == 1 || _iszerodiag(parent(A), 1))
_istriu(A::UpperHessenberg{<:Any, <:BandedMatrix}, k) = istriu(parent(A), k)

# whether the `k`th diagonal of `A` is zero; true for diagonals outside the stored band
_iszerodiag(A::Diagonal, k::Integer) = k != 0 || iszero(A.diag)
_iszerodiag(A::Bidiagonal, k::Integer) = k == 0 ? iszero(A.dv) : k == _offdiagind(A.uplo) ? iszero(A.ev) : true
_iszerodiag(A::Tridiagonal, k::Integer) = k == -1 ? iszero(A.dl) : k == 0 ? iszero(A.d) : k == 1 ? iszero(A.du) : true
_iszerodiag(A::SymTridiagonal, k::Integer) = k == 0 ? all(iszero, _diagiter(A)) : abs(k) == 1 ? iszero(A.ev) : true

# op norm for structured matrices other than diagonal
# the _opnorm1Inf methods are housed in the structured type's respective files

function opnorm(A::Union{Bidiagonal,Tridiagonal,SymTridiagonal}, p::Real=2)
    if p == 2
        return opnorm2(A)
    elseif p == 1 || p == Inf
        return _opnorm1Inf(A, p)
    else
        throw(ArgumentError("invalid p-norm p=$p. Valid: 1, 2, Inf"))
    end
end

# Functions of Base that allocate their result with similar(A), which has the structure of A,
# although the entries of the result may not fit into it. These methods return a matrix with
# the structure of A if they do, and a dense one otherwise.

const StructuredResultMatrix = Union{BandedMatrix, UpperOrLowerTriangular, UpperHessenberg, HermOrSym}

# whether A[i,j] = x is possible, for a valid index
_can_store(A::AbstractMatrix, x, i, j) = true
_can_store(A::Diagonal, x, i, j) = i == j || _is_storable_zero(x)
_can_store(A::Bidiagonal, x, i, j) = i == j || j - i == _offdiagind(A.uplo) || _is_storable_zero(x)
_can_store(A::Tridiagonal, x, i, j) = abs(i - j) <= 1 || _is_storable_zero(x)
_can_store(A::SymTridiagonal, x, i, j) = i == j && issymmetric(x)
_can_store(A::Symmetric, x, i, j) = i == j && issymmetric(x) && _can_store(A.data, x, i, j)
_can_store(A::Hermitian, x, i, j) = i == j && ishermitian(x) && _can_store(A.data, x, i, j)
_can_store(A::UpperHessenberg, x, i, j) = i <= j + 1 ? _can_store(A.data, x, i, j) : _is_storable_zero(x)
_can_store(A::UpperOrLowerTriangular, x, i, j) =
    _shouldforwardindex(A, i, j) ? _can_store(A.data, x, i, j) :
    i == j ? eltype(A) !== Any && (x == oneunit(eltype(A))) === true : _is_storable_zero(x)

_is_storable_zero(x::Number) = iszero(x)
_is_storable_zero(x) = applicable(zero, x) && iszero(x) === true

# whether similar(A, T) is possible
_can_have_eltype(A::StructuredResultMatrix, ::Type) = true
_can_have_eltype(A::Union{HermOrSym,SymTridiagonal}, ::Type{T}) where {T} = T <: Union{Number, AbstractMatrix}
_can_have_eltype(A::UnitUpperOrUnitLowerTriangular, ::Type{T}) where {T} = T <: Union{Number, AbstractMatrix, Missing}

_similar_dense(A::StructuredResultMatrix, ::Type{T}=eltype(A)) where {T} = similar(A, T, axes(A))

# M with the structure of A, or M itself if it doesn't have it
function _restructure(A::StructuredResultMatrix, M::AbstractMatrix)
    _can_have_eltype(A, eltype(M)) || return M
    B = similar(A, eltype(M))
    for j in axes(M, 2), i in axes(M, 1)
        x = M[i,j]
        _can_store(B, x, i, j) || return M
        B[i,j] = x
    end
    return B
end

# Base writes accumulations in column order, but shifts and sorts write in
# other orders. Start the latter with a complete copy so that switching to
# dense storage never has to read an unwritten entry.
mutable struct StructuredOutput{T,S<:AbstractMatrix{T},mode} <: AbstractMatrix{T}
    data::S
    dense::Union{Nothing,Matrix{T}}
    shared::Bool
    signs::Union{Nothing,Vector{Tuple{Int,Int,T}}}
    StructuredOutput(A::S, ::Val{mode}) where {T,S<:AbstractMatrix{T},mode} =
        new{T,S,mode}(A, nothing, mode === :shared, nothing)
end

size(B::StructuredOutput) = size(B.data)
function _result(B::StructuredOutput)
    M = B.dense # read once, so that inference knows that it isn't nothing
    return isnothing(M) ? B.data : M
end
@propagate_inbounds getindex(B::StructuredOutput, i::Int, j::Int) = _result(B)[i,j]

@noinline function _densify!(B::StructuredOutput{T,S,mode}, i, j) where {T,S,mode}
    A = B.data
    M = Matrix{T}(undef, size(A))
    n = mode === :prefix ? LinearIndices(A)[i,j] - 1 : length(A)
    @inbounds for k in 1:n
        M[k] = A[k]
    end
    if !isnothing(B.signs)
        for (row, col, x) in B.signs
            M[row,col] = x
        end
    end
    B.dense = M
    return M
end

@propagate_inbounds function setindex!(B::StructuredOutput{T,S,mode}, x, i::Int, j::Int) where {T,S,mode}
    M = B.dense
    if isnothing(M)
        A = B.data
        mode === :shared && B.shared && A[i,j] === x && return B
        if _can_store(A, x, i, j) && !(mode === :shared && _diagonal_band(A) isa AbstractRange)
            if mode === :shared && B.shared
                A = B.data = Base.unaliascopy(A)
                B.shared = false
            end
            A[i,j] = x
            # Shifts and slice permutations visit each entry once. A
            # structural zero loses its sign, but a later write may need
            # a dense matrix in which that sign would be visible.
            if mode === :complete && x isa Union{AbstractFloat,Complex} && iszero(x) && !isequal(A[i,j], x)
                isnothing(B.signs) && (B.signs = Tuple{Int,Int,T}[])
                push!(B.signs, (i,j,x))
            end
            (mode !== :shared || isequal(A[i,j], x)) && return B
        end
        M = _densify!(B, i, j)
    end
    M[i,j] = x
    return B
end

# A symmetric destination rejects every off-diagonal write. For blocks
# it can also wrap an already wrapped diagonal entry a second time.
_dense_output(A, T) = false
_dense_output(A::UpperHessenberg{Missing}, T) = size(A,1) > 2
_dense_output(A::Union{HermOrSym,SymTridiagonal}, T) =
    size(A,1) > 1 || (!isempty(A) && A isa HermOrSym && T <: AbstractMatrix)

Base.circshift(A::StructuredResultMatrix, shiftamt::Real) = circshift(A, (Integer(shiftamt),))
Base.circshift(A::StructuredResultMatrix, shiftamt) = circshift(A, map(Integer, (shiftamt...,)))
function Base.circshift(A::StructuredResultMatrix, shiftamt::Base.DimsInteger)
    if A isa HermOrSym && !isempty(A) && eltype(A) <: AbstractMatrix
        return circshift!(_similar_dense(A), A, shiftamt)
    end
    if length(shiftamt) <= 2 && all(((s, n),) -> iszero(n) || iszero(mod(s, n)), zip(shiftamt, size(A)))
        return copyto!(similar(A), A) # nothing moves
    end
    if A isa Diagonal{<:Number} && length(shiftamt) == 2 &&
            mod(shiftamt[1], size(A,1)) == mod(shiftamt[2], size(A,2))
        B = similar(A)
        circshift!(B.diag, A.diag, (shiftamt[1],))
        return B
    end
    _dense_output(A, eltype(A)) && return circshift!(_similar_dense(A), A, shiftamt)
    B = StructuredOutput(copyto!(similar(A), A), Val(:complete))
    circshift!(B, A, shiftamt)
    return _result(B)
end

Base.rot180(A::StructuredResultMatrix) = reverse(A)
# The bands of the result can be written to, also where those of A are ranges
Base.rot180(A::Union{Bidiagonal,Tridiagonal,SymTridiagonal}) = reverse(copyto!(similar(A), A))
Base.rot180(A::HermOrSym{<:Number,<:BandedMatrix}) =
    wrappertype(A)(rot180(parent(A)), sym_uplo(A.uplo == 'U' ? 'L' : 'U'))
function Base.rot180(D::Diagonal)
    B = copyto!(similar(D), D)
    reverse!(B.diag)
    return B
end
# the opposite triangle, unless the result also fits into the triangle of A
Base.rot180(A::Union{UpperOrLowerTriangular, UpperHessenberg}) = _restructure(A, reverse(A))

_reverse_dims(A::StructuredResultMatrix, ::Tuple{}) = copyto!(similar(A), A)
_reverse_dims(A::StructuredResultMatrix, dims::Tuple{Vararg{Integer}}) =
    dims == (1, 2) || dims == (2, 1) ? rot180(A) : _restructure(A, reverse!(Matrix(A); dims))

function Base.sortslices(A::StructuredResultMatrix; dims::Union{Integer, Tuple{Vararg{Integer}}}, kws...)
    if _dense_output(A, eltype(A))
        M = _similar_dense(A)
        Base._sortslices!(M, A, Val{dims}(); kws...)
        return M
    end
    B = StructuredOutput(copyto!(similar(A), A), Val(:complete))
    Base._sortslices!(B, A, Val{dims}(); kws...)
    return _result(B)
end

# Sorting rows permutes the bands, which can share storage with A. Sort
# on a private copy from the first change, using the same order as Base.sort.
function Base.sort(A::BandedMatrix; dims::Integer, kws...)
    dims == 2 || return @invoke sort(A::AbstractArray; dims, kws...)
    P = permutedims(A)
    if P isa BandedMatrix && _diagonal_band(P) isa Union{Vector,BitVector,SubArray,AbstractRange}
        B = StructuredOutput(P, Val(:shared))
    else
        B = StructuredOutput(copyto!(similar(P), P), Val(:complete))
    end
    _sortrows!(B; kws...)
    return permutedims(_result(B))
end

function _sortrows!(B::StructuredOutput{T}; alg::Base.Sort.Algorithm=Base.Sort.defalg(B),
                    lt=isless, by=identity, rev::Union{Bool,Nothing}=nothing,
                    order::Base.Order.Ordering=Base.Order.Forward,
                    scratch::Union{Vector{T},Nothing}=nothing) where T
    Base.Sort.sort_chunks!(vec(B), size(B, 1), Base.Sort.maybe_apply_initial_optimizations(alg),
                           Base.Order.ord(lt, by, rev, order), scratch)
end

# For these empty bands, inferring the first diagonal element would
# require a symmetric type that does not exist.
_needs_dense_empty(A) = false
_needs_dense_empty(A::SymTridiagonal{T}) where T =
    Missing <: T && !applicable(symmetric_type, T) && isempty(A)

# F, so that the promoted type is known at compile time
function Base.accumulate(op::F, A::StructuredResultMatrix; dims::Union{Nothing,Integer}=nothing, kws...) where {F}
    # Empty symmetric wrappers can reject the promoted type even though
    # there is no element to store. No callback is run on an empty input.
    _needs_dense_empty(A) && return accumulate(op, _similar_dense(A); dims, kws...)
    if isempty(A) && A isa HermOrSym
        try
            return @invoke accumulate(op, A::Any; dims, kws...)
        catch err
            err isa Union{MethodError,TypeError} || rethrow()
            return accumulate(op, Matrix(A); dims, kws...)
        end
    end
    # An implicit Hessenberg zero may need a value to get its block shape.
    if A isa UpperHessenberg && size(A,1) > 2 && !isempty(A) &&
            (eltype(A) === Any || !applicable(zero, eltype(A)))
        return accumulate(op, Matrix(A); dims, kws...)
    end
    if dims === nothing || isempty(A) || !(isempty(kws) || keys(kws) === (:init,))
        return @invoke accumulate(op, A::Any; dims, kws...)
    end
    # Every off-diagonal prefix product contains a zero. An infinite
    # factor can still give NaN, which needs a dense destination.
    if op === (*) && isempty(kws) && A isa Diagonal{<:Union{Base.BitInteger,Base.IEEEFloat},<:Vector} &&
            all(isfinite, A.diag)
        return @invoke accumulate(op, A::Any; dims)
    end
    T = isempty(kws) ? Base._accumulate_promote_op(op, A) : Base._accumulate_promote_op(op, A; kws...)
    if _dense_output(A, T) || !_can_have_eltype(A, T)
        return accumulate!(op, _similar_dense(A, T), A; dims, kws...)
    end
    # Reading an implicit zero block can require a diagonal block that
    # has not yet been written. Check the structure after the last block.
    if T <: AbstractMatrix && size(A,1) > 1
        return _restructure(A, accumulate!(op, _similar_dense(A, T), A; dims, kws...))
    end
    B = StructuredOutput(similar(A, T), Val(:prefix))
    accumulate!(op, B, A; dims, kws...)
    return _result(B)
end
function Base.cumsum(A::StructuredResultMatrix; dims::Integer)
    if isempty(A)
        _needs_dense_empty(A) && return cumsum(_similar_dense(A); dims)
        try
            return @invoke cumsum(A::AbstractArray; dims)
        catch err
            A isa HermOrSym && err isa Union{MethodError,TypeError} || rethrow()
            return cumsum(Matrix(A); dims)
        end
    end
    return accumulate(Base.add_sum, A; dims)
end

# replace
Base._similar_or_copy(A::HermOrSym, ::Type{T}) where {T} =
    _can_have_eltype(A, T) ? similar(A, T) : _similar_dense(A, T)
Base._similar_or_copy(A::SymTridiagonal, ::Type{T}) where {T} =
    _can_have_eltype(A, T) || isempty(A) ? similar(A, T) : _similar_dense(A, T)
# Specialize the callable at the outer call so that a wrapper with packed
# or sparse storage need not be boxed on return from _replace!.
function Base.replace(new::F, A::StructuredResultMatrix; count::Integer=typemax(Int)) where {F<:Base.Callable}
    Base._replace!(new, Base._similar_or_copy(A), A, Base.check_count(count))
end
function Base._replace!(new::Base.Callable, res::StructuredResultMatrix, A::StructuredResultMatrix, count::Int)
    res === A && return @invoke Base._replace!(new, res::AbstractArray, A::AbstractArray, count) # replace!
    isempty(A) && return res
    T = eltype(res)
    # Abstract and nullable numbers also have implicit zeros. Keep the
    # dense path for blocks, where the shape of each zero can differ.
    T <: Union{Number,Missing} && T !== Missing ||
        return _restructure(res, Base._replace!(new, _similar_dense(res), A, count))
    # As in Base, an unlimited replacement needs no change counter.
    # Comparing an unchanged float to a widened result can box both.
    return _replace_copy!(new, res, A, count >= length(A) ? nothing : count)
end

function _replace_copy!(new::F, res, A, count) where F
    T = eltype(res)
    c = 0
    for j in axes(A, 2), i in axes(A, 1)
        x = @inbounds A[i,j]
        y = isnothing(count) || c < count ? new(x) : x
        # With a dense parent, test the implicit entry just once. In
        # particular, oneunit(T) can itself allocate on a unit diagonal.
        if res isa Union{UpperOrLowerTriangular,UpperHessenberg} && parent(res) isa Matrix
            stored = res isa UpperHessenberg ? i <= j + 1 : _shouldforwardindex(res, i, j)
            if stored
                @inbounds parent(res)[i,j] = y
            elseif !(i == j ? (y == oneunit(T)) === true : _is_storable_zero(y))
                return _replace_dense!(new, res, A, count, c, y, i, j)
            end
        else
            _try_replace!(res, y, i, j) || return _replace_dense!(new, res, A, count, c, y, i, j)
        end
        isnothing(count) || (c += x !== y)
    end
    return res
end

# Dispatch once on an abstract element for both the test and the write.
function _try_replace!(res, y, i, j)
    _can_store(res, y, i, j) || return false
    @inbounds res[i,j] = y
    return true
end

# go on in a dense matrix from the entry (i0, j0), whose new value y0 doesn't fit into res
function _replace_dense!(new, res, A, count, c, y0, i0, j0)
    count = something(count, typemax(Int))
    B = _similar_dense(res)
    for j in axes(A, 2), i in axes(A, 1)
        if j < j0 || j == j0 && i < i0
            B[i,j] = res[i,j]
        else
            x = A[i,j]
            y = i == i0 && j == j0 ? y0 : c < count ? new(x) : x
            B[i,j] = y
            c += x !== y
        end
    end
    return B
end

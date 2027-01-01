# This file is a part of Julia. License is MIT: https://julialang.org/license

## linalg.jl: Some generic Linear Algebra definitions

# Elements of `out` may not be defined (e.g., for `BigFloat`). To make
# `mul!(out, A, B)` work for such cases, `out .*ₛ beta` short-circuits
# `out * beta`.  Using `broadcasted` to avoid the multiplication
# inside this function.
function *ₛ end
Broadcast.broadcasted(::typeof(*ₛ), out, beta) =
    iszero(beta::Number) ? false : broadcasted(*, out, beta)

"""
    MulAddMul(alpha, beta)

A callable for operating short-circuiting version of `x * alpha + y * beta`.

# Examples
```jldoctest
julia> using LinearAlgebra: MulAddMul

julia> _add = MulAddMul(1, 0);

julia> _add(123, nothing)
123

julia> MulAddMul(12, 34)(56, 78) == 56 * 12 + 78 * 34
true
```
"""
struct MulAddMul{ais1, bis0, TA, TB}
    alpha::TA
    beta::TB
end

@inline function MulAddMul(alpha::TA, beta::TB) where {TA,TB}
    if isone(alpha)
        if iszero(beta)
            return MulAddMul{true,true,TA,TB}(alpha, beta)
        else
            return MulAddMul{true,false,TA,TB}(alpha, beta)
        end
    else
        if iszero(beta)
            return MulAddMul{false,true,TA,TB}(alpha, beta)
        else
            return MulAddMul{false,false,TA,TB}(alpha, beta)
        end
    end
end

"""
    @stable_muladdmul

Replaces a function call, that has a `MulAddMul(alpha, beta)` constructor as an
argument, with a branch over possible values of `isone(alpha)` and `iszero(beta)`
and constructs `MulAddMul{isone(alpha), iszero(beta)}` explicitly in each branch.
For example, 'f(x, y, MulAddMul(alpha, beta))` is transformed into
```
if isone(alpha)
    if iszero(beta)
        f(x, y, MulAddMul{true, true, typeof(alpha), typeof(beta)}(alpha, beta))
    else
        f(x, y, MulAddMul{true, false, typeof(alpha), typeof(beta)}(alpha, beta))
    end
else
    if iszero(beta)
        f(x, y, MulAddMul{false, true, typeof(alpha), typeof(beta)}(alpha, beta))
    else
        f(x, y, MulAddMul{false, false, typeof(alpha), typeof(beta)}(alpha, beta))
    end
end
```
This avoids the type instability of the `MulAddMul(alpha, beta)` constructor,
which causes runtime dispatch in case alpha and zero are not constants.
"""
macro stable_muladdmul(expr)
    expr.head == :call || throw(ArgumentError("Can only handle function calls."))
    for (i, e) in enumerate(expr.args)
        e isa Expr || continue
        if e.head == :call && e.args[1] == :MulAddMul && length(e.args) == 3
            local asym = e.args[2]
            local bsym = e.args[3]

            local e_sub11 = copy(expr)
            e_sub11.args[i] = :(MulAddMul{true, true, typeof($asym), typeof($bsym)}($asym, $bsym))

            local e_sub10 = copy(expr)
            e_sub10.args[i] = :(MulAddMul{true, false, typeof($asym), typeof($bsym)}($asym, $bsym))

            local e_sub01 = copy(expr)
            e_sub01.args[i] = :(MulAddMul{false, true, typeof($asym), typeof($bsym)}($asym, $bsym))

            local e_sub00 = copy(expr)
            e_sub00.args[i] = :(MulAddMul{false, false, typeof($asym), typeof($bsym)}($asym, $bsym))

            local e_out = quote
                if isone($asym)
                    if iszero($bsym)
                        $e_sub11
                    else
                        $e_sub10
                    end
                else
                    if iszero($bsym)
                        $e_sub01
                    else
                        $e_sub00
                    end
                end
            end
            return esc(e_out)
        end
    end
    throw(ArgumentError("No valid MulAddMul expression found."))
end

MulAddMul() = MulAddMul{true,true,Bool,Bool}(true, false)

@inline (::MulAddMul{true})(x) = x
@inline (p::MulAddMul{false})(x) = x * p.alpha
@inline (::MulAddMul{true, true})(x, _) = x
@inline (p::MulAddMul{false, true})(x, _) = x * p.alpha
@inline (p::MulAddMul{true, false})(x, y) = muladd(y, p.beta, x)
@inline (p::MulAddMul{false, false})(x, y) = muladd(y, p.beta, x * p.alpha)

_iszero_alpha(m::MulAddMul) = iszero(m.alpha)
_iszero_alpha(m::MulAddMul{true}) = false

"""
    _modify!(_add::MulAddMul, x, C, idx)

Short-circuiting version of `C[idx] = _add(x, C[idx])`.

Short-circuiting the indexing `C[idx]` is necessary for avoiding `UndefRefError`
when mutating an array of non-primitive numbers such as `BigFloat`.

# Examples
```jldoctest
julia> using LinearAlgebra: MulAddMul, _modify!

julia> _add = MulAddMul(1, 0);
       C = Vector{BigFloat}(undef, 1);

julia> _modify!(_add, 123, C, 1)

julia> C
1-element Vector{BigFloat}:
 123.0
```
"""
@inline @propagate_inbounds function _modify!(p::MulAddMul{ais1, bis0},
                                              x, C, idx′) where {ais1, bis0}
    # `idx′` may be an integer, a tuple of integer, or a `CartesianIndex`.
    #  Let `CartesianIndex` constructor normalize them so that it can be
    # used uniformly.  It also acts as a workaround for performance penalty
    # of splatting a number (#29114):
    idx = CartesianIndex(idx′)
    if bis0
        C[idx] = p(x)
    else
        C[idx] = p(x, C[idx])
    end
    return
end

@inline function _rmul_or_fill!(C::AbstractArray, beta::Number)
    if isempty(C)
        return C
    end
    if iszero(beta)
        fill!(C, zero(eltype(C)))
    else
        rmul!(C, beta)
    end
    return C
end


function generic_mul!(C::AbstractArray, X::AbstractArray, s::Number, alpha::Number, beta::Number)
    if length(C) != length(X)
        throw(DimensionMismatch(lazy"first array has length $(length(C)) which does not match the length of the second, $(length(X))."))
    end
    for (IC, IX) in zip(eachindex(C), eachindex(X))
        @inbounds @stable_muladdmul _modify!(MulAddMul(alpha,beta), X[IX] * s, C, IC)
    end
    C
end

function generic_mul!(C::AbstractArray, s::Number, X::AbstractArray, alpha::Number, beta::Number)
    if length(C) != length(X)
        throw(DimensionMismatch(LazyString(lazy"first array has length $(length(C)) which does not",
            lazy"match the length of the second, $(length(X)).")))
    end
    for (IC, IX) in zip(eachindex(C), eachindex(X))
        @inbounds @stable_muladdmul _modify!(MulAddMul(alpha,beta), s * X[IX], C, IC)
    end
    C
end

@inline mul!(C::AbstractArray, s::Number, X::AbstractArray, alpha::Number, beta::Number) =
    _lscale_add!(C, s, X, alpha, beta)

_lscale_add!(C::StridedArray, s::Number, X::StridedArray, alpha::Number, beta::Number) =
    generic_mul!(C, s, X, alpha, beta)
@inline function _lscale_add!(C::AbstractArray, s::Number, X::AbstractArray, alpha::Number, beta::Number)
    if axes(C) == axes(X)
        iszero(alpha) && return _rmul_or_fill!(C, beta)
        _lscale_add_nonzeroalpha!(C, s, X, alpha, beta)
    else
        generic_mul!(C, s, X, alpha, beta)
    end
    return C
end
function _lscale_add_nonzeroalpha!(C::AbstractArray, s::Number, X::AbstractArray, alpha::Number, beta::Number)
    if isone(alpha)
        # since alpha is unused, we might as well set to `true` to avoid recompiling
        # the branch if an `alpha` of a different type is used
        _lscale_add_nonzeroalpha!(C, s, X, true, beta)
    else
        if iszero(beta)
            @. C = s * X * alpha
        else
            @. C = s * X * alpha + C * beta
        end
    end
    C
end
function _lscale_add_nonzeroalpha!(C::AbstractArray, s::Number, X::AbstractArray, alpha::Bool, beta::Number)
    if iszero(beta)
        @. C = s * X
    else
        @. C = s * X + C * beta
    end
    C
end
@inline mul!(C::AbstractArray, X::AbstractArray, s::Number, alpha::Number, beta::Number) =
    _rscale_add!(C, X, s, alpha, beta)

_rscale_add!(C::StridedArray, X::StridedArray, s::Number, alpha::Number, beta::Number) =
    generic_mul!(C, X, s, alpha, beta)
@inline function _rscale_add!(C::AbstractArray, X::AbstractArray, s::Number, alpha::Number, beta::Number)
    if axes(C) == axes(X)
        if isone(alpha)
            # since alpha is unused, we might as well ignore it in this branch.
            # This avoids recompiling the branch if an `alpha` of a different type is used
            _rscale_add_alphaisone!(C, X, s, beta)
        else
            s_alpha = s * alpha
            _rscale_add_alphaisone!(C, X, s_alpha, beta)
        end
    else
        generic_mul!(C, X, s, alpha, beta)
    end
    return C
end
function _rscale_add_alphaisone!(C::AbstractArray, X::AbstractArray, s::Number, beta::Number)
    if iszero(beta)
        @. C = X * s
    else
        @. C = X * s + C * beta
    end
    C
end

# For better performance when input and output are the same array
# See https://github.com/JuliaLang/julia/issues/8415#issuecomment-56608729
"""
    rmul!(A::AbstractArray, b::Number)

Scale an array `A` by a scalar `b` overwriting `A` in-place.  Use
[`lmul!`](@ref) to multiply scalar from left.  The scaling operation
respects the semantics of the multiplication [`*`](@ref) between an
element of `A` and `b`.  In particular, this also applies to
multiplication involving non-finite numbers such as `NaN` and `±Inf`.

!!! compat "Julia 1.1"
    Prior to Julia 1.1, `NaN` and `±Inf` entries in `A` were treated
    inconsistently.

# Examples
```jldoctest
julia> A = [1 2; 3 4]
2×2 Matrix{Int64}:
 1  2
 3  4

julia> rmul!(A, 2)
2×2 Matrix{Int64}:
 2  4
 6  8

julia> rmul!([NaN], 0.0)
1-element Vector{Float64}:
 NaN
```
"""
function rmul!(X::AbstractArray, s::Number)
    isone(s) && return X
    @simd for I in eachindex(X)
        @inbounds X[I] *= s
    end
    X
end


"""
    lmul!(a::Number, B::AbstractArray)

Scale an array `B` by a scalar `a` overwriting `B` in-place.  Use
[`rmul!`](@ref) to multiply scalar from right.  The scaling operation
respects the semantics of the multiplication [`*`](@ref) between `a`
and an element of `B`.  In particular, this also applies to
multiplication involving non-finite numbers such as `NaN` and `±Inf`.

!!! compat "Julia 1.1"
    Prior to Julia 1.1, `NaN` and `±Inf` entries in `B` were treated
    inconsistently.

# Examples
```jldoctest
julia> B = [1 2; 3 4]
2×2 Matrix{Int64}:
 1  2
 3  4

julia> lmul!(2, B)
2×2 Matrix{Int64}:
 2  4
 6  8

julia> lmul!(0.0, [Inf])
1-element Vector{Float64}:
 NaN
```
"""
function lmul!(s::Number, X::AbstractArray)
    isone(s) && return X
    @simd for I in eachindex(X)
        @inbounds X[I] = s*X[I]
    end
    X
end

"""
    rdiv!(A::AbstractArray, b::Number)

Divide each entry in an array `A` by a scalar `b` overwriting `A`
in-place.  Use [`ldiv!`](@ref) to divide scalar from left.

# Examples
```jldoctest
julia> A = [1.0 2.0; 3.0 4.0]
2×2 Matrix{Float64}:
 1.0  2.0
 3.0  4.0

julia> rdiv!(A, 2.0)
2×2 Matrix{Float64}:
 0.5  1.0
 1.5  2.0
```
"""
function rdiv!(X::AbstractArray, s::Number)
    @simd for I in eachindex(X)
        @inbounds X[I] /= s
    end
    X
end

"""
    ldiv!(a::Number, B::AbstractArray)

Divide each entry in an array `B` by a scalar `a` overwriting `B`
in-place.  Use [`rdiv!`](@ref) to divide scalar from right.

# Examples
```jldoctest
julia> B = [1.0 2.0; 3.0 4.0]
2×2 Matrix{Float64}:
 1.0  2.0
 3.0  4.0

julia> ldiv!(2.0, B)
2×2 Matrix{Float64}:
 0.5  1.0
 1.5  2.0
```
"""
function ldiv!(s::Number, X::AbstractArray)
    @simd for I in eachindex(X)
        @inbounds X[I] = s\X[I]
    end
    X
end
ldiv!(Y::AbstractArray, s::Number, X::AbstractArray) = Y .= s .\ X

# Generic fallback. This assumes that B and Y have the same sizes.
ldiv!(Y::AbstractArray, A::AbstractMatrix, B::AbstractArray) = ldiv!(A, copyto!(Y, B))


# A machine float in the floating-point type of a result, which holds it exactly. Anything else as it is.
_widen_float(::Type, x) = x
_widen_float(::Type{T}, x::S) where {T<:Union{Base.IEEEFloat,BigFloat},S<:Base.IEEEFloat} = convert(promote_type(T, S), x)
_widen_float(::Type{T}, x::Complex{S}) where {T<:Union{Base.IEEEFloat,BigFloat},S<:Base.IEEEFloat} =
    convert(Complex{promote_type(T, S)}, x)
_widen_float(::Type{Complex{T}}, x::Union{S,Complex{S}}) where {T<:Union{Base.IEEEFloat,BigFloat},S<:Base.IEEEFloat} =
    _widen_float(T, x)

# Elements of one type, perhaps with `missing` beside it: all products have the type of the result.
_one_type(::Type{T}) where {T} = isconcretetype(T) || isconcretetype(nonmissingtype(T))

"""
    cross(x, y)
    ×(x,y)

Compute the cross product of two 3-vectors.

# Examples
```jldoctest
julia> a = [0;1;0]
3-element Vector{Int64}:
 0
 1
 0

julia> b = [0;0;1]
3-element Vector{Int64}:
 0
 0
 1

julia> cross(a,b)
3-element Vector{Int64}:
 1
 0
 0
```
"""
function cross(a::AbstractVector, b::AbstractVector)
    if !(length(a) == length(b) == 3)
        throw(DimensionMismatch("cross product is only defined for vectors of length 3"))
    end
    a1, a2, a3 = a
    b1, b2, b3 = b
    if !(_one_type(eltype(a)) && _one_type(eltype(b)))
        # The result has the widest type, so a narrow product mustn't overflow or round before.
        T = promote_type(typeof(a1), typeof(a2), typeof(a3), typeof(b1), typeof(b2), typeof(b3))
        a1, a2, a3 = _widen_float(T, a1), _widen_float(T, a2), _widen_float(T, a3)
        b1, b2, b3 = _widen_float(T, b1), _widen_float(T, b2), _widen_float(T, b3)
    end
    [a2*b3-a3*b2, a3*b1-a1*b3, a1*b2-a2*b1]
end

"""
    triu(M, k::Integer = 0)

Return the upper triangle of `M` starting from the `k`th superdiagonal.

# Examples
```jldoctest
julia> a = fill(1.0, (4,4))
4×4 Matrix{Float64}:
 1.0  1.0  1.0  1.0
 1.0  1.0  1.0  1.0
 1.0  1.0  1.0  1.0
 1.0  1.0  1.0  1.0

julia> triu(a,3)
4×4 Matrix{Float64}:
 0.0  0.0  0.0  1.0
 0.0  0.0  0.0  0.0
 0.0  0.0  0.0  0.0
 0.0  0.0  0.0  0.0

julia> triu(a,-3)
4×4 Matrix{Float64}:
 1.0  1.0  1.0  1.0
 1.0  1.0  1.0  1.0
 1.0  1.0  1.0  1.0
 1.0  1.0  1.0  1.0
```
"""
triu(M::AbstractMatrix, k::Integer = 0) = _triu(M, Val(haszero(eltype(M))), k)
function _triu(M::AbstractMatrix, ::Val{true}, k::Integer)
    d = similar(M)
    A = triu!(d,k) # a banded matrix checks k
    k = _clamp_band(M, k)
    if iszero(k)
        copytrito!(A, M, 'U')
    else
        for col in axes(A,2)
            rows = firstindex(A,1):min(col-k, lastindex(A,1))
            A[rows, col] = @view M[rows, col]
        end
    end
    return A
end
function _triu(M::AbstractMatrix, ::Val{false}, k::Integer)
    d = similar(M)
    # since the zero would need to be evaluated from the elements,
    # we copy the array to avoid undefined references in triu!
    copy!(d, M)
    A = triu!(d,k)
    return A
end

"""
    tril(M, k::Integer = 0)

Return the lower triangle of `M` starting from the `k`th superdiagonal.

# Examples
```jldoctest
julia> a = fill(1.0, (4,4))
4×4 Matrix{Float64}:
 1.0  1.0  1.0  1.0
 1.0  1.0  1.0  1.0
 1.0  1.0  1.0  1.0
 1.0  1.0  1.0  1.0

julia> tril(a,3)
4×4 Matrix{Float64}:
 1.0  1.0  1.0  1.0
 1.0  1.0  1.0  1.0
 1.0  1.0  1.0  1.0
 1.0  1.0  1.0  1.0

julia> tril(a,-3)
4×4 Matrix{Float64}:
 0.0  0.0  0.0  0.0
 0.0  0.0  0.0  0.0
 0.0  0.0  0.0  0.0
 1.0  0.0  0.0  0.0
```
"""
tril(M::AbstractMatrix,k::Integer=0) = _tril(M, Val(haszero(eltype(M))), k)
function _tril(M::AbstractMatrix, ::Val{true}, k::Integer)
    d = similar(M)
    A = tril!(d,k) # a banded matrix checks k
    k = _clamp_band(M, k)
    if iszero(k)
        copytrito!(A, M, 'L')
    else
        for col in axes(A,2)
            rows = max(firstindex(A,1),col-k):lastindex(A,1)
            A[rows, col] = @view M[rows, col]
        end
    end
    return A
end
function _tril(M::AbstractMatrix, ::Val{false}, k::Integer)
    d = similar(M)
    # since the zero would need to be evaluated from the elements,
    # we copy the array to avoid undefined references in tril!
    copy!(d, M)
    A = tril!(d,k)
    return A
end

"""
    triu!(M)

Upper triangle of a matrix, overwriting `M` in the process.
See also [`triu`](@ref).
"""
triu!(M::AbstractMatrix) = triu!(M,0)

"""
    tril!(M)

Lower triangle of a matrix, overwriting `M` in the process.
See also [`tril`](@ref).
"""
tril!(M::AbstractMatrix) = tril!(M,0)

diag(A::AbstractVector) = throw(ArgumentError("use diagm instead of diag to construct a diagonal matrix"))

###########################################################################################
# Dot products and norms

# special cases of norm; note that they don't need to handle isempty(x)
generic_normMinusInf(x) = float(mapreduce(norm, min, x))

generic_normInf(x) = float(mapreduce(norm, max, x))

_norm1_type(x) = _common_norm_type(x, typeof(float(norm(first(x)))))
_norm1_type(x::Tuple) = Base.promote_typeof(map(float ∘ norm, x)...) # known to the compiler
function generic_norm1(x)
    E = Base.@default_eltype(x)
    isconcretetype(nonmissingtype(E)) && return mapreduce(float ∘ norm, +, x)
    # The sum is in the type of the result from the start: one that begins
    # in a narrower type can overflow or round before the wider numbers come.
    T = _norm1_type(x)
    y = mapreduce(v -> _widen_float(T, float(norm(v))), +, x)
    R = Base.promote_op(float ∘ norm, E)
    return R <: Union{Missing, Base.IEEEFloat, BigFloat} ? y::R : y
end
function generic_norm1(x::AbstractArray{<:Number})
    T = float(_valeltype(x))
    res = zero(real(T))
    @simd for xᵢ ∈ x
        res += abs(convert(T, xᵢ))
    end
    return res
end

# faster computation of norm(x)^2, avoiding overflow for integers
norm_sqr(x) = norm(x)^2
norm_sqr(x::Number) = abs2(x)
norm_sqr(x::Union{T,Complex{T},Rational{T}}) where {T<:Integer} = abs2(float(x))
# The square in the type of the sum: in a narrower one it can overflow, vanish or round.
_norm_sqr(::Type, x) = norm_sqr(x)
_norm_sqr(::Type{S}, x::Union{Base.IEEEFloat,Complex{<:Base.IEEEFloat}}) where {S} = abs2(_widen_float(S, x))

function generic_norm2(x)
    maxabs = normInf(x)
    (ismissing(maxabs) || iszero(maxabs) || isinf(maxabs)) && return maxabs
    (v, s) = iterate(x)::Tuple
    T = typeof(maxabs)
    S = promote_type(Float64, T)
    m = _widen_float(S, maxabs)
    if isfinite(length(x)*m*m) && !iszero(m*m) # Scaling not necessary
        sum::S = _norm_sqr(S, v)
        for v in Iterators.rest(x, s)
            sum += _norm_sqr(S, v)
        end
        ismissing(sum) && return missing
        return convert(T, sqrt(sum))
    else
        sum = abs2(norm(v)/m)
        for v in Iterators.rest(x, s)
            sum += (norm(v)/m)^2
        end
        ismissing(sum) && return missing
        return convert(T, m*sqrt(sum))
    end
end

function generic_norm2(x::AbstractArray{<:Number})
    T = _valeltype(x)
    Tout = float(real(T))
    !(Tout <: AbstractFloat) && return invoke(generic_norm2, Tuple{Any}, x)
    Tsum = promote_type(Float64, T)
    norm² = sum(xᵢ -> abs2(convert(Tsum, xᵢ)), x)
    if isfinite(norm²) && (norm² ≥ floatmin(norm²))
        return convert(Tout, sqrt(norm²))  # fast path: no overflow/underflow or subnormals
    else
        k = exp2(floor(log2(floatmin(norm²))*3/4))
        scale = isinf(norm²) ? k : inv(k)
        res = sqrt(sum(x -> abs2(x * scale), x)) / scale
        return convert(Tout, res)
    end
end

# x^p, to the last bit as in Julia 1.14.0-rc2. Since crutcher/verne#917, `^` rounds its last step
# once, with `fma`. Each power is better for it, but after the sum and the root about half of the
# norms that change are further from the true value. So `norm` keeps the step with `muladd`. It
# makes a difference only where power by squaring multiplies at the end: not for 3, 2^k and -2^k.
_norm_pow(x, p) = x^p
_norm_pow(x::Base.IEEEFloat, p::Float64) =
    _is_rounded_once(p) ? _norm_pow_body(Float64(x), unsafe_trunc(Int, p)) : x^p
function _is_rounded_once(p::Union{Base.IEEEFloat, Base.BitInteger})
    # the limits of Base.Math.use_power_by_squaring
    isinteger(p) && -2^12 <= p <= 3 * 2^13 || return false
    n = unsafe_trunc(Int, p)
    return !(n == 0 || n == 3 || ispow2(abs(n)))
end
# Base.Math.pow_body of Julia 1.14.0-rc2
Base.@assume_effects :terminates_locally @noinline function _norm_pow_body(x::Float64, n::Int)
    y = 1.0
    xnlo = 0.0
    ynlo = 0.0
    if n < 0
        rx = inv(x)
        isfinite(x) && (xnlo = -fma(x, rx, -1.) * rx)
        x = rx
        n = -n
    end
    while n > 1
        if n&1 > 0
            err = muladd(y, xnlo, x*ynlo)
            y, ynlo = Base.Math.two_mul(x,y)
            ynlo += err
        end
        err = x*2*xnlo
        x, xnlo = Base.Math.two_mul(x, x)
        xnlo += err
        n >>>= 1
    end
    err = muladd(y, xnlo, x*ynlo)
    # x*y when err is zero, to keep the sign of a zero result
    return ifelse(isfinite(x) & isfinite(err) & !iszero(err), muladd(x, y, err), x*y)
end

# Compute L_p norm ‖x‖ₚ = sum(abs(x).^p)^(1/p)
# (Not technically a "norm" for p < 1.)
function generic_normp(x, p)
    # for a p of another type, _norm_pow looks at its value as a Float64
    same = p isa Union{Base.IEEEFloat, Base.BitInteger} && !_is_rounded_once(p)
    return same ? _generic_normp(x, p, ^) : _generic_normp(x, p, _norm_pow)
end
# for -1 <= p <= 1, in the type T that holds the norms of all elements
function _generic_normp(x, p, pow::F, ::Type{T}) where {F,T}
    spp = convert(promote_type(Float64, T), p)
    sum = zero(promote_type(Float64, T))
    for v in x
        ismissing(v) && return missing
        sum += pow(norm(v), spp)
    end
    return convert(T, _norm_pow(sum, inv(spp)))
end
# the type T of the norm of the first element promoted with those of the others
function _common_norm_type(x, ::Type{T}) where {T}
    S, last = T, Union{}
    for v in x
        ismissing(v) && break
        typeof(v) === last && continue
        last = typeof(v)
        N = Base.promote_op(float ∘ norm, last)
        S = promote_type(S, isconcretetype(N) ? N : typeof(float(norm(v))))
    end
    return isconcretetype(S) ? S : T
end
function _generic_normp(x, p, pow::F) where {F}
    (v, s) = iterate(x)::Tuple
    if p > 1 || p < -1 # might need to rescale to avoid overflow
        maxabs = p > 1 ? normInf(x) : normMinusInf(x)
        (ismissing(maxabs) || iszero(maxabs) || isinf(maxabs)) && return maxabs
        T = typeof(maxabs)
    else
        T = typeof(float(norm(v)))
        E = Base.@default_eltype(x)
        if !isconcretetype(nonmissingtype(E))
            # the first element doesn't decide for the others
            S = _common_norm_type(x, T)
            if S !== T
                R = Base.promote_op(float ∘ norm, E)
                y = _generic_normp(x, p, pow, S)
                return R <: Union{Missing, Base.IEEEFloat, BigFloat} ? y::R : y
            end
        end
    end
    spp::promote_type(Float64, T) = p
    if -1 <= p <= 1 || (isfinite(length(x)*pow(maxabs, spp)) && !iszero(pow(maxabs, spp))) # scaling not necessary
        sum::promote_type(Float64, T) = pow(norm(v), spp)
        for v in Iterators.rest(x, s)
            ismissing(v) && return missing
            sum += pow(norm(v), spp)
        end
        return convert(T, _norm_pow(sum, inv(spp)))
    else # rescaling
        sum = pow(norm(v)/maxabs, spp)
        ismissing(sum) && return missing
        for v in Iterators.rest(x, s)
            ismissing(v) && return missing
            sum += pow(norm(v)/maxabs, spp)
        end
        return convert(T, maxabs*_norm_pow(sum, inv(spp)))
    end
end

normMinusInf(x) = generic_normMinusInf(x)
normInf(x) = generic_normInf(x)
norm1(x) = generic_norm1(x)
norm2(x) = generic_norm2(x)
normp(x, p) = generic_normp(x, p)


"""
    norm(A, p::Real=2)

For any iterable container `A` (including arrays of any dimension) of numbers (or any
element type for which `norm` is defined), compute the `p`-norm (defaulting to `p=2`) as if
`A` were a vector of the corresponding length.

The `p`-norm is defined as
```math
\\|A\\|_p = \\left( \\sum_{i=1}^n | a_i | ^p \\right)^{1/p}
```
with ``a_i`` the entries of ``A``, ``| a_i |`` the [`norm`](@ref) of ``a_i``, and
``n`` the length of ``A``. Since the `p`-norm is computed using the [`norm`](@ref)s
of the entries of `A`, the `p`-norm of a vector of vectors is not compatible with
the interpretation of it as a block vector in general if `p != 2`.

`p` can assume any numeric value (even though not all values produce a
mathematically valid vector norm). In particular, `norm(A, Inf)` returns the largest value
in `abs.(A)`, whereas `norm(A, -Inf)` returns the smallest. If `A` is a matrix and `p=2`,
then this is equivalent to the Frobenius norm.

The second argument `p` is not necessarily a part of the interface for `norm`, i.e. a custom
type may only implement `norm(A)` without second argument.

Use [`opnorm`](@ref) to compute the operator norm of a matrix.

# Examples
```jldoctest
julia> v = [3, -2, 6]
3-element Vector{Int64}:
  3
 -2
  6

julia> norm(v)
7.0

julia> norm(v, 1)
11.0

julia> norm(v, Inf)
6.0

julia> norm([1 2 3; 4 5 6; 7 8 9])
16.881943016134134

julia> norm([1 2 3 4 5 6 7 8 9])
16.881943016134134

julia> norm(1:9)
16.881943016134134

julia> norm(hcat(v,v), 1) == norm(vcat(v,v), 1) != norm([v,v], 1)
true

julia> norm(hcat(v,v), 2) == norm(vcat(v,v), 2) == norm([v,v], 2)
true

julia> norm(hcat(v,v), Inf) == norm(vcat(v,v), Inf) != norm([v,v], Inf)
true
```
"""
Base.@constprop :aggressive function norm(itr, p::Real)
    _is_rereadable(itr) || return _norm_onepass(itr, p)
    isempty(itr) && return float(norm(zero(eltype(itr))))
    norm_recursive_check(itr)
    if p == 2
        return norm2(_norm_twice(itr))
    elseif p == 1
        return norm1(itr)
    elseif p == Inf
        return normInf(itr)
    elseif p == 0
        return typeof(float(norm(first(itr))))(count(!iszero, itr))
    elseif p == -Inf
        return normMinusInf(itr)
    else
        return normp(_norm_twice(itr), p)
    end
end
# Split into a separate method to reduce latency in norm(x) calls (#56330)
function norm(itr)
    _is_rereadable(itr) || return _norm_onepass(itr, 2)
    return _norm_rereadable(itr)
end
function _norm_rereadable(itr)
    isempty(itr) && return float(norm(zero(eltype(itr))))
    norm_recursive_check(itr)
    norm2(_norm_twice(itr))
end
function norm_recursive_check(itr, (v, s)=iterate(itr)::Tuple)
    !isnothing(s) && !ismissing(v) && v == itr && throw(ArgumentError(
        "cannot evaluate norm recursively if the type of the initial element is identical to that of the container"))
    return nothing
end

# Iterating these again gives the same elements. Any other iterator may be consumed by it
# (a `Channel`, an `Iterators.Stateful`, a generator that reads a file).
_is_rereadable(::Union{AbstractArray, Number, AbstractChar, AbstractString, Tuple, NamedTuple,
    Pair, Ref, AbstractSet, AbstractDict, Base.ValueIterator, Base.AbstractBroadcasted}) = true
_is_rereadable(itr) = false

# These are known to be consumed
_is_consumed(::Union{AbstractChannel, Iterators.Stateful, Base.EachLine}) = true
_is_consumed(itr::Base.Generator) = _is_consumed(itr.iter)
_is_consumed(itr::Union{Iterators.Filter, Iterators.Rest, Iterators.Accumulate}) = _is_consumed(itr.itr)
_is_consumed(itr::Union{Iterators.Take, Iterators.Drop, Iterators.TakeWhile, Iterators.DropWhile}) =
    _is_consumed(itr.xs)
_is_consumed(itr::Base.SkipMissing) = _is_consumed(itr.x)
_is_consumed(itr::Iterators.Flatten{<:Tuple}) = any(_is_consumed, itr.it)
_is_consumed(itr) = false

# The norm of any other iterator, which is read once. It is calculated by the same functions in
# the same order as for one that can be read again, so that the result is the same to the last bit.
function _norm_onepass(itr, p::Real)
    if _is_consumed(itr) && Base.@default_eltype(itr) <: Union{Number, Missing}
        return norm(collect(itr), p)
    end
    y = iterate(itr)
    y === nothing && return float(norm(zero(eltype(itr))))
    norm_recursive_check(itr, y)
    started = StartedIterator(itr, y)
    if p == 1
        if _is_consumed(itr)
            elements = _norm_elements(itr, y)
            isconcretetype(nonmissingtype(eltype(elements))) || return norm1(elements)
            return mapreduce(_norm_term, +, elements) # as for an array
        end
        itr isa Base.SkipMissing && _is_rereadable(itr.x) && return norm1(itr) # pairwise
        # the types of the elements are looked at first, so they are kept
        isconcretetype(nonmissingtype(Base.@default_eltype(itr))) ||
            return norm1(Base.Generator(identity, _norm_elements(itr, y)))
        return norm1(started)
    elseif p == Inf
        return normInf(started)
    elseif p == 0
        return typeof(float(norm(y[1])))(count(!iszero, started))
    elseif p == -Inf
        return normMinusInf(started)
    elseif -1 <= p <= 1 && nonmissingtype(Base.@default_eltype(itr)) <: Number &&
            isconcretetype(nonmissingtype(Base.@default_eltype(itr)))
        return normp(started, p)
    end
    elements = Base.Generator(identity, _norm_elements(itr, y))
    return p == 2 ? norm2(elements) : normp(elements, p)
end

# The sum of the norms of an array's elements isn't vectorized if each of them is a call. That
# changes the last bit, so it mustn't be for the norms that are kept either.
@noinline _norm_term(x) = float(norm(x))

# an iterator whose first step has been made
struct StartedIterator{I,Y}
    itr::I
    first::Y
end
Base.iterate(s::StartedIterator) = s.first
Base.iterate(s::StartedIterator, state) = iterate(s.itr, state)
Base.IteratorSize(::Type{<:StartedIterator}) = Base.SizeUnknown()
Base.IteratorEltype(::Type{<:StartedIterator}) = Base.EltypeUnknown()

# norm2 and normp take the norm of some or all elements twice, for the scale and the type. An
# element that isn't a number may contain an iterator that is consumed by the first of them.
function _norm_twice(itr)
    R = Union{Number, Missing, AbstractArray{<:Union{Number, Missing}}}
    if Base.@default_eltype(itr) <: R || itr isa Tuple{Vararg{R}} || all(x -> x isa R, itr)
        return itr
    end
    return Base.Generator(identity, _norm_elements(itr, iterate(itr)::Tuple))
end

function _norm_elements(itr, (v, s))
    T = Base.promote_op(_norm_element, Base.@default_eltype(itr))
    n = clamp(_norm_length(itr), 1, 2^16)
    elements = Vector{T}(undef, n)
    elements[1] = _norm_element(v)
    i = 1
    while (y = iterate(itr, s)) !== nothing
        v, s = y
        if (i += 1) <= n
            @inbounds elements[i] = _norm_element(v)
        else
            push!(elements, _norm_element(v))
        end
    end
    return i < n ? resize!(elements, i) : elements
end
# a guess, and only where length is sure to work and to be cheap
_norm_length(itr::Union{Array, Tuple, AbstractRange, Dict, Set}) = Int(length(itr))::Int
_norm_length(itr::Base.Generator) = _norm_length(itr.iter)
_norm_length(itr) = 1
# only the norm of an array is kept, as the iterator may write the next one into the same memory
_norm_element(x::Union{Number, Missing}) = x
function _norm_element(x)
    n = norm(x)
    return n isa Union{Number, Missing} ? n : x
end

"""
    norm(x::Number, p::Real=2)

For numbers, return ``\\left( |x|^p \\right)^{1/p}``.

# Examples
```jldoctest
julia> norm(2, 1)
2.0

julia> norm(-2, 1)
2.0

julia> norm(2, 2)
2.0

julia> norm(-2, 2)
2.0

julia> norm(2, Inf)
2.0

julia> norm(-2, Inf)
2.0
```
"""
@inline function norm(x::Number, p::Real=2)
    afx = abs(float(x))
    if p == 0
        if iszero(x)
            return zero(afx)
        elseif !isnan(x)
            return oneunit(afx)
        else
            return afx
        end
    else
        return afx
    end
end
norm(::Missing, p::Real=2) = missing

# special cases of opnorm
function opnorm1(A::AbstractMatrix{T}) where T
    require_one_based_indexing(A)
    Tnorm = typeof(float(real(zero(T))))
    Tsum = promote_type(Float64, Tnorm)
    nrm::Tsum = 0
    for j in axes(A,2)
        nrmj::Tsum = 0
        for i in axes(A,1)
            nrmj += norm(@inbounds A[i,j])
        end
        nrm = max(nrm,nrmj)
    end
    return convert(Tnorm, nrm)
end

function opnorm2(A::AbstractMatrix{T}) where T
    require_one_based_indexing(A)
    m,n = size(A)
    Tnorm = typeof(float(real(zero(T))))
    if m == 0 || n == 0 return zero(Tnorm) end
    if m == 1 || n == 1 return norm2(A) end
    return svdvals(A)[1]
end

function opnormInf(A::AbstractMatrix{T}) where T
    require_one_based_indexing(A)
    Tnorm = typeof(float(real(zero(T))))
    Tsum = promote_type(Float64, Tnorm)
    nrm::Tsum = 0
    for i in axes(A,1)
        nrmi::Tsum = 0
        for j in axes(A,2)
            nrmi += norm(@inbounds A[i,j])
        end
        nrm = max(nrm,nrmi)
    end
    return convert(Tnorm, nrm)
end


"""
    opnorm(A::AbstractMatrix, p::Real=2)

Compute the operator norm (or matrix norm) induced by the vector `p`-norm,
where valid values of `p` are `1`, `2`, or `Inf`. (Note that for sparse matrices,
`p=2` is currently not implemented.) Use [`norm`](@ref) to compute the Frobenius
norm.

When `p=1`, the operator norm is the maximum absolute column sum of `A`:
```math
\\|A\\|_1 = \\max_{1 ≤ j ≤ n} \\sum_{i=1}^m | a_{ij} |
```
with ``a_{ij}`` the entries of ``A``, and ``m`` and ``n`` its dimensions.

When `p=2`, the operator norm is the spectral norm, equal to the largest
singular value of `A`.

When `p=Inf`, the operator norm is the maximum absolute row sum of `A`:
```math
\\|A\\|_\\infty = \\max_{1 ≤ i ≤ m} \\sum _{j=1}^n | a_{ij} |
```

# Examples
```jldoctest
julia> A = [1 -2 -3; 2 3 -1]
2×3 Matrix{Int64}:
 1  -2  -3
 2   3  -1

julia> opnorm(A, Inf)
6.0

julia> opnorm(A, 1)
5.0
```
"""
Base.@constprop :aggressive function opnorm(A::AbstractMatrix, p::Real)
    if p == 2
        return opnorm2(A)
    elseif p == 1
        return opnorm1(A)
    elseif p == Inf
        return opnormInf(A)
    else
        throw(ArgumentError(lazy"invalid p-norm p=$p. Valid: 1, 2, Inf"))
    end
end
opnorm(A::AbstractMatrix) = opnorm2(A)

"""
    opnorm(x::Number, p::Real=2)

For numbers, return ``\\left( |x|^p \\right)^{1/p}``.
This is equivalent to [`norm`](@ref).
"""
@inline opnorm(x::Number, p::Real=2) = norm(x, p)

"""
    opnorm(A::Adjoint{<:Any,<:AbstractVector}, q::Real=2)
    opnorm(A::Transpose{<:Any,<:AbstractVector}, q::Real=2)

For Adjoint/Transpose-wrapped vectors, return the operator ``q``-norm of `A`, which is
equivalent to the `p`-norm with value `p = q/(q-1)`. They coincide at `p = q = 2`.
Use [`norm`](@ref) to compute the `p` norm of `A` as a vector.

The difference in norm between a vector space and its dual arises to preserve
the relationship between duality and the dot product, and the result is
consistent with the operator `p`-norm of a `1 × n` matrix.

# Examples
```jldoctest
julia> v = [1; im];

julia> vc = v';

julia> opnorm(vc, 1)
1.0

julia> norm(vc, 1)
2.0

julia> norm(v, 1)
2.0

julia> opnorm(vc, 2)
1.4142135623730951

julia> norm(vc, 2)
1.4142135623730951

julia> norm(v, 2)
1.4142135623730951

julia> opnorm(vc, Inf)
2.0

julia> norm(vc, Inf)
1.0

julia> norm(v, Inf)
1.0
```
"""
opnorm(v::TransposeAbsVec, q::Real) = q == Inf ? norm(v.parent, 1) : norm(v.parent, q/(q-1))
opnorm(v::AdjointAbsVec, q::Real) = q == Inf ? norm(conj(v.parent), 1) : norm(conj(v.parent), q/(q-1))
opnorm(v::AdjointAbsVec) = norm(conj(v.parent))
opnorm(v::TransposeAbsVec) = norm(v.parent)

norm(v::AdjOrTrans, p::Real) = norm(v.parent, p)

"""
    dot(x, y)
    x ⋅ y

Compute the dot product between two vectors. For complex vectors, the first
vector is conjugated.

`dot` also works on arbitrary iterable objects, including arrays of any dimension,
as long as `dot` is defined on the elements.

`dot` is semantically equivalent to `reduce(+, dot(vx,vy) for (vx,vy) in zip(x, y))`,
with the added restriction that the arguments must have equal lengths.

`x ⋅ y` (where `⋅` can be typed by tab-completing `\\cdot` in the REPL) is a synonym for
`dot(x, y)`.

# Examples
```jldoctest
julia> dot([1; 1], [2; 3])
5

julia> dot([im; im], [1; 1])
0 - 2im

julia> dot(1:5, 2:6)
70

julia> x = fill(2., (5,5));

julia> y = fill(3., (5,5));

julia> dot(x, y)
150.0
```
"""
function dot end

function dot(x, y) # arbitrary iterables
    ix = iterate(x)
    iy = iterate(y)
    if ix === nothing
        if iy !== nothing
            throw(DimensionMismatch("x and y are of different lengths!"))
        end
        return dot(zero(eltype(x)), zero(eltype(y)))
    end
    if iy === nothing
        throw(DimensionMismatch("x and y are of different lengths!"))
    end
    (vx, xs) = ix
    (vy, ys) = iy
    typeof(vx) == typeof(x) && typeof(vy) == typeof(y) && throw(ArgumentError(
            "cannot evaluate dot recursively if the type of an element is identical to that of the container"))
    s = dot(vx, vy)
    while true
        ix = iterate(x, xs)
        iy = iterate(y, ys)
        ix === nothing && break
        iy === nothing && break
        (vx, xs), (vy, ys) = ix, iy
        s += dot(vx, vy)
    end
    if !(iy === nothing && ix === nothing)
        throw(DimensionMismatch("x and y are of different lengths!"))
    end
    return s
end

# the unary + is for type promotion in the Boolean case, mimicking the reduction in usual dot
dot(x::Number, y::Number) = +(conj(x) * y)

function dot(x::AbstractArray, y::AbstractArray)
    lx = length(x)
    if lx != length(y)
        throw(DimensionMismatch(lazy"first array has length $(lx) which does not match the length of the second, $(length(y))."))
    end
    if lx == 0
        # make sure the returned result equals exactly the zero element
        return zero(dot(zero(eltype(x)), zero(eltype(y))))
    end
    s = zero(dot(first(x), first(y)))
    for (Ix, Iy) in zip(eachindex(x), eachindex(y))
        s += dot(@inbounds(x[Ix]), @inbounds(y[Iy]))
    end
    s
end

function dot(x::Adjoint{<:Union{Real,Complex}}, y::Adjoint{<:Union{Real,Complex}})
    return conj(dot(parent(x), parent(y)))
end
dot(x::Transpose, y::Transpose) = dot(parent(x), parent(y))

"""
    dot(x, A, y)

Compute the generalized dot product `dot(x, A*y)` between two vectors `x` and `y`,
without storing the intermediate result of `A*y`. As for the two-argument
[`dot(_,_)`](@ref), this acts recursively. Moreover, for complex vectors, the
first vector is conjugated.

!!! compat "Julia 1.4"
    Three-argument `dot` requires at least Julia 1.4.

# Examples
```jldoctest
julia> dot([1; 1], [1 2; 3 4], [2; 3])
26

julia> dot(1:5, reshape(1:25, 5, 5), 2:6)
4850

julia> ⋅(1:5, reshape(1:25, 5, 5), 2:6) == dot(1:5, reshape(1:25, 5, 5), 2:6)
true
```
"""
dot(x, A, y) = dot(x, A*y) # generic fallback for cases that are not covered by specialized methods

function dot(x::AbstractVector, A::AbstractMatrix, y::AbstractVector)
    (axes(x)..., axes(y)...) == axes(A) || throw(DimensionMismatch())
    # outermost zero call to avoid spurious sign ambiguity (like 0.0 - 0.0im)
    any(isempty, (x, y)) && return zero(dot(zero(eltype(x)), zero(eltype(A)), zero(eltype(y))))
    T = typeof(dot(first(x), first(A), first(y)))
    s = zero(T)
    i₁ = first(eachindex(x))
    x₁ = first(x)
    for j in eachindex(y)
        yj = @inbounds y[j]
        temp = zero(adjoint(@inbounds A[i₁,j]) * x₁)
        @inbounds @simd for i in eachindex(x)
            temp += adjoint(A[i,j]) * x[i]
        end
        s += dot(temp, yj)
    end
    return s
end
dot(x::AbstractVector, adjA::Adjoint, y::AbstractVector) = adjoint(dot(y, adjA.parent, x))
dot(x::AbstractVector, transA::Transpose{<:Real}, y::AbstractVector) = adjoint(dot(y, transA.parent, x))

###########################################################################################

"""
    rank(A::AbstractMatrix; atol::Number=0, rtol::Real=atol>0 ? 0 : n*ϵ)
    rank(A::AbstractMatrix, rtol::Real)

Compute the numerical rank of a matrix by counting how many outputs of
`svdvals(A)` are greater than `max(atol, rtol*σ₁)` where `σ₁` is `A`'s largest
calculated singular value. `atol` and `rtol` are the absolute and relative
tolerances, respectively. The default relative tolerance is `n*ϵ`, where `n`
is the size of the smallest dimension of `A`, and `ϵ` is the [`eps`](@ref) of
the element type of `A`.

!!! note
    Numerical rank can be a sensitive and imprecise characterization of
    ill-conditioned matrices with singular values that are close to the threshold
    tolerance `max(atol, rtol*σ₁)`. In such cases, slight perturbations to the
    singular-value computation or to the matrix can change the result of `rank`
    by pushing one or more singular values across the threshold. These variations
    can even occur due to changes in floating-point errors between different Julia
    versions, architectures, compilers, or operating systems.

!!! compat "Julia 1.1"
    The `atol` and `rtol` keyword arguments requires at least Julia 1.1.
    In Julia 1.0 `rtol` is available as a positional argument, but this
    will be deprecated in Julia 2.0.

# Examples
```jldoctest
julia> rank(Matrix(I, 3, 3))
3

julia> rank(diagm(0 => [1, 0, 2]))
2

julia> rank(diagm(0 => [1, 0.001, 2]), rtol=0.1)
2

julia> rank(diagm(0 => [1, 0.001, 2]), rtol=0.00001)
3

julia> rank(diagm(0 => [1, 0.001, 2]), atol=1.5)
1
```
"""
function rank(A::AbstractMatrix; atol::Number = zero(real(eltype(A))), rtol::Real = (min(size(A)...)*eps(real(float(one(eltype(A))))))*iszero(atol))
    isempty(A) && return 0 # 0-dimensional case
    s = svdvals(A)
    tol = max(atol, rtol*s[1])
    count(>(tol), s)
end
rank(x::Union{Number,AbstractVector}) = iszero(x) ? 0 : 1

"""
    tr(M)

Matrix trace. Sums the diagonal elements of `M`.

# Examples
```jldoctest
julia> A = [1 2; 3 4]
2×2 Matrix{Int64}:
 1  2
 3  4

julia> tr(A)
5
```
"""
function tr(A)
    checksquare(A)
    sum(diag(A))
end
tr(x::Number) = x

#kron(a::AbstractVector, b::AbstractVector)
#kron(a::AbstractMatrix{T}, b::AbstractMatrix{S}) where {T,S}

#det(a::AbstractMatrix)

"""
    inv(M)

Matrix inverse. Computes matrix `N` such that
`M * N = I`, where `I` is the identity matrix.
Computed by solving the left-division
`N = M \\ I`.

A [`SingularException`](@ref) is thrown if `M` fails numerical inversion.

# Examples
```jldoctest
julia> M = [2 5; 1 3]
2×2 Matrix{Int64}:
 2  5
 1  3

julia> N = inv(M)
2×2 Matrix{Float64}:
  3.0  -5.0
 -1.0   2.0

julia> M*N == N*M == Matrix(I, 2, 2)
true
```
"""
function inv(A::AbstractMatrix{T}) where T
    n = checksquare(A)
    S = typeof(zero(T)/one(T))      # dimensionful
    S0 = typeof(zero(T)/oneunit(T)) # dimensionless
    dest = Matrix{S0}(I, n, n)
    ldiv!(factorize(convert(AbstractMatrix{S}, A)), dest)
end
inv(A::Adjoint) = adjoint(inv(parent(A)))
inv(A::Transpose) = transpose(inv(parent(A)))

_pinvadjoint(v::AbstractVector{T}) where {T<:Real} = transpose(v)
_pinvadjoint(v::AbstractVector) = adjoint(v)

# v'/den for one element of v, as it is stored in the parent of the result. The conjugate of
# an unsigned number wraps, so divide first. A zero keeps the sign that it has without this.
_pinvelement(z::Number, den) = conj(conj(z) / den)
function _pinvelement(z::Complex{<:Unsigned}, den)
    w = z / den
    return iszero(imag(z)) ? conj(w) : w
end
_may_be_unsigned_complex(::Type{T}) where {T} =
    T <: Union{Missing,Number} && typeintersect(T, Complex{<:Unsigned}) !== Union{}

# Use a floating-point norm only if the integer sum can wrap.
function _pinvden(v, ::Type{T}) where {T}
    if T <: _BitIntOrComplex && isconcretetype(T) && _from_julia(typeof(v)) && !_abs2_fits(v, T)
        return sum(abs2 ∘ float(T), v)
    end
    return sum(abs2, v)
end
_maxpart(x) = abs(x)
_maxpart(z::Complex) = max(abs(real(z)), abs(imag(z)))
# v'/‖v‖² with ‖v‖² = c²s, where c is a power of two near the largest element
function _pinvscaled!(res, v, den)
    m = isempty(v) ? zero(den) : maximum(_maxpart, v)
    iszero(m) && return fill!(res, zero(eltype(res)))
    isfinite(m) || return res .= _pinvadjoint(v) ./ den
    c = 2.0^exponent(m)
    s = sum(x -> abs2(x / c), v)
    res .= _pinvadjoint(v) ./ c ./ s ./ c
    # zero where the inverse isn't finite, as for a number
    return all(isfinite, res) ? res : fill!(res, zero(eltype(res)))
end
function pinv(v::AbstractVector{T}, tol::Real = real(zero(T))) where {T}
    res = _pinvadjoint(similar(v, typeof(zero(T) / (abs2(one(T)) + abs2(one(T))))))
    den = _pinvden(v, T)
    # as tol is the threshold relative to the maximum singular value, for a vector with
    # single singular value σ=√den, σ ≦ tol*σ is equivalent to den=0 ∨ tol≥1
    if tol < one(tol) && den isa Base.IEEEFloat && !(length(v)*floatmin(den) <= den < Inf)
        # the squares may have left the range of den, while the result needn't
        return _pinvscaled!(res, v, den)
    elseif iszero(den) || tol >= one(tol)
        fill!(res, zero(eltype(res)))
    elseif _may_be_unsigned_complex(T) && _from_julia(typeof(v))
        parent(res) .= _pinvelement.(v, den)
    elseif T <: _BitIntOrComplex && T <: Complex && _from_julia(typeof(v)) && !_abs2_fits(v, T)
        # Conjugate only after division. Negating an integer component can wrap.
        parent(res) .= v ./ den
    else
        res .= _pinvadjoint(v) ./ den
    end
    return res
end

# this method is just an optimization: literal negative powers of A are
# already turned by literal_pow into powers of inv(A), but for A^-1 this
# would turn into inv(A)^1 = copy(inv(A)), which makes an extra copy.
@inline Base.literal_pow(::typeof(^), A::AbstractMatrix, ::Val{-1}) = inv(A)

"""
    \\(A, B)

Matrix division using a polyalgorithm. For input matrices `A` and `B`, the result `X` is
such that `A*X == B` when `A` is square. The solver that is used depends upon the structure
of `A`.  If `A` is upper or lower triangular (or diagonal), no factorization of `A` is
required and the system is solved with either forward or backward substitution.
For non-triangular square matrices, an LU factorization is used.

For rectangular `A` the result is the minimum-norm least squares solution computed by a
pivoted QR factorization of `A` and a rank estimate of `A` based on the R factor.

When `A` is sparse, a similar polyalgorithm is used. For indefinite matrices, the `LDLt`
factorization does not use pivoting during the numerical factorization and therefore the
procedure can fail even for invertible matrices.

See also: [`factorize`](@ref), [`pinv`](@ref).

# Examples
```jldoctest
julia> A = [1 0; 1 -2]; B = [32; -4];

julia> X = A \\ B
2-element Vector{Float64}:
 32.0
 18.0

julia> A * X == B
true
```
"""
function (\)(A::AbstractMatrix, B::AbstractVecOrMat)
    require_one_based_indexing(A, B)
    m, n = size(A)
    # an abstract `eltype(A)` is narrowed to the promoted type of the stored values, as in the factorizations
    # the scalar type of the solution: the elements of `B` may themselves be vectors
    TA0 = _valeltype(A)
    T = promote_op(\, TA0, _scalartype(eltype(B)))
    if m == n
        if istril(A)
            if istriu(A)
                return Diagonal(A) \ B
            else
                return LowerTriangular(A) \ B
            end
        end
        if istriu(A)
            return UpperTriangular(A) \ B
        end
    end
    # `T` is the type of the solution; promote the numeric type of `A` accordingly
    # (e.g. `Int` -> `Float64`), but keep the units of `A` (`one(T)` is dimensionless)
    TA = promote_type(TA0, typeof(oneunit(TA0) * one(T)))
    if m == n
        return lu(convert(AbstractArray{TA}, A)) \ B
    end
    return qr(convert(AbstractArray{TA}, A), ColumnNorm()) \ B
end

const _BitIntOrComplex = Union{BitInteger, Complex{<:BitInteger}}
const _MachineNumber = Union{_BitIntOrComplex, Base.IEEEFloat, Complex{<:Base.IEEEFloat}}
# For integer data the entire dot product can be smaller than the rounding
# error of one term. Accumulate before converting either sum to floating point.
function _integer_quotient(a::AbstractVector{A}, b::AbstractVector{B}, ::Type{W}) where {A,B,W}
    n = length(a)
    n == length(b) || throw(DimensionMismatch("vectors must have equal lengths"))
    X = A <: Real ? W : Complex{W}
    Y = B <: Real ? W : Complex{W}
    num = zero(promote_type(X, Y))
    den = zero(W)
    mask = zero(UInt64)
    @inbounds for i in 0:n-1
        x = X(a[firstindex(a) + i])
        y = Y(b[firstindex(b) + i])
        num += conj(x) * y
        den += abs2(x)
        if W === Int128
            mask |= (Base.uabs(real(x)) | Base.uabs(imag(x)) |
                     Base.uabs(real(y)) | Base.uabs(imag(y))) % UInt64
        end
    end
    if W === Int128 && n > 0
        # Each component sums at most 2n products. If the largest input
        # could overflow the signed accumulator, repeat with unbounded sums.
        bits = 64 - leading_zeros(mask)
        if 2bits + (64 - leading_zeros(UInt64(n - 1))) + 1 > 127
            return _integer_quotient(a, b, BigInt)
        end
    end
    R = float(promote_type(A, B))
    return R(num) / real(R)(iszero(den) ? one(W) : den)
end

function _integer_quotient(a::AbstractVector{A}, b::AbstractVector{B}) where {A,B}
    W = max(sizeof(real(A)), sizeof(real(B))) <= 8 ? Int128 : BigInt
    return _integer_quotient(a, b, W)
end


# Whether an array type and its parameters all come from Julia. The searches and wider sums
# below read single elements, count in the type of the length and make similar arrays, and
# an array from elsewhere may allow none of this. It gets the plain calculation.
Base.@assume_effects :foldable function _from_julia(T::DataType)
    M = Base.moduleroot(parentmodule(T))
    (M === Core || M === Base || M === @__MODULE__() || nameof(M) in (:SparseArrays, :SharedArrays)) || return false
    return all(P -> !(P isa DataType) || _from_julia(P), T.parameters)
end

# The number of bits of the largest component of v
_maxbits(v) = isempty(v) ? 0 : _bits(maximum(_componentsize, v))
# not for a StepRangeLen, whose elements can wrap between its ends
_maxbits(v::OrdinalRange{<:Real}) = isempty(v) ? 0 : _bits(max(Base.uabs(first(v)), Base.uabs(last(v))))
_componentsize(x::Real) = Base.uabs(x)
_componentsize(x::Complex) = Base.uabs(real(x)) | Base.uabs(imag(x))
_bits(n::Unsigned) = 8sizeof(n) - leading_zeros(n)
# The number of bits that an integer type has for the size of a number
_sizebits(::Type{T}) where {T} = 8sizeof(real(T)) - (real(T) <: Signed)
_countbits(n::Integer) = Base.top_set_bit(n) # the length of a range isn't always an Int

_nonmissingeltype(v) = isconcretetype(nonmissingtype(eltype(v))) ? nonmissingtype(eltype(v)) : _valeltype(v)
_has_missing(v) = eltype(v) >: Missing && any(ismissing, v)

# Whether all elements are of the type T, which is their promoted type
_has_only(v, ::Type{T}) where {T} = eltype(v) === T || all(x -> x isa T, v)

# Whether neither the squares nor their sum in sum(abs2, v) can wrap, for elements of the type T
function _abs2_fits(v, ::Type{T}, bits::Int=_maxbits(v)) where {T}
    _has_only(v, T) || return false
    S = typeof(Base.add_sum(zero(real(T)), zero(real(T)))) # wider than T for small integers
    square = 2bits + (T <: Complex)
    square <= _sizebits(T) && square + _countbits(length(v)) <= _sizebits(S) && return true
    # the bits decide only if they are few
    2bits - 1 > _sizebits(T) && return false
    W = sizeof(real(T)) <= 8 ? Int128 : BigInt
    return maximum(abs2 ∘ _widen_to(W), v) <= typemax(real(T)) && sum(abs2 ∘ _widen_to(W), v) <= typemax(S)
end
_widen_to(::Type{W}) where {W} = x -> x isa Real ? W(x) : Complex{W}(x)

# Whether no integer in transpose(a) * b / sum(abs2, a) can wrap
function _vecsolve_fits(a, b, ::Type{TA}, ::Type{TB}) where {TA,TB}
    bits = _maxbits(a)
    _abs2_fits(a, TA, bits) || return false
    TB <: _BitIntOrComplex || return true
    T = promote_type(TA, TB)
    _has_only(b, TB) || return false
    # a negative number in an unsigned type
    real(T) <: Signed || real(TA) <: Unsigned && real(TB) <: Unsigned ||
        T <: Real && !any(signbit, a) && !any(signbit, b) || return false
    product = bits + _maxbits(b) + (T <: Complex)
    return product + _countbits(length(a)) <= _sizebits(T)
end

# Whether the conjugate of an element wraps, as that of an unsigned number does
_conj_wraps(v, ::Type{T}) where {T} = T <: Complex{<:Unsigned} && any(x -> !iszero(imag(x)), v)
# BigInt only if it's needed: with it a product with a Float16 is rounded otherwise.
_widen_signed(v) = _maxbits(v) <= 127 ? convert(AbstractArray{Complex{Int128}}, v) :
    convert(AbstractArray{Complex{BigInt}}, v)
# a \ b and x / v as they are if nothing wraps or overflows
function _vecsolve_plain(a, b)
    den = sum(abs2, a)
    return _pinvadjoint(a) * b / (den == 0 ? one(den) : den)
end
function _div_plain(x, v)
    den = sum(abs2, v)
    return (x / (den == 0 ? one(den) : den)) * _pinvadjoint(v)
end
# The result x of a wider calculation. A zero in it gets the sign that the plain one gives.
function _keep_zeros(plain::F, x, args...) where {F}
    any(z -> iszero(real(z)) || z isa Complex && iszero(imag(z)), x) || return x
    y = plain(args...)
    return x isa Number ? oftype(x, _unwrapped(y, x)) : x .= _unwrapped.(y, x)
end
# The parts of the wrapped result y that are right stay as they are, with the signs of zeros.
_unwrapped(y::Real, x::Real) = _unwrapped_part(y, x)
_unwrapped(y::Number, x::Number) =
    oftype(y, Complex(_unwrapped_part(real(y), real(x)), _unwrapped_part(imag(y), imag(x))))
_unwrapped_part(y::Real, x::Real) = x == y ? y : oftype(y, x)
_unwrapped(y::AbstractArray, x::AbstractArray) = y .= _unwrapped.(y, x)

_map_result(f, x::Number) = f(x)
_map_result(f, x::AbstractArray) = map(f, x)
# f sees the elements of x, not those of its parent, for the sign of a zero imaginary part
_map_result(f, x::AdjOrTrans) = (w = wrapperop(x); w(map(w ∘ f ∘ w, parent(x))))

function _vecsolve_wide(wrap::F, a::AbstractVector{TA}, b::AbstractArray{TB}, ::Type{W}) where {F,TA,TB,W<:Integer}
    R = float(promote_type(TA, TB))
    num = wrap(_widen_all(W, a)) * _widen_all(W, b)
    den = isempty(a) ? zero(W) : sum(abs2 ∘ _widen_to(W), a)
    d = real(R)(iszero(den) ? one(den) : den)
    b isa AbstractVector && return (R(num) / d)::R
    return _map_result(x -> R(x) / d, num)
end
_widen_all(::Type{W}, x::AbstractArray{<:Real}) where {W} = convert(AbstractArray{W}, x)
_widen_all(::Type{W}, x::AbstractArray{<:Complex}) where {W} = convert(AbstractArray{Complex{W}}, x)

_one_based_vector(v, ::Type{T}=eltype(v)) where {T} = copyto!(Vector{T}(undef, Int(length(v))), v)

# transpose(a) * b / sum(abs2, a) where an integer can wrap
@noinline function _vecsolve_wide(a, b, ::Type{TA}, ::Type{TB}) where {TA,TB}
    b isa AbstractVector || require_one_based_indexing(b)
    # a scaled range has other rounding errors
    a1 = a isa AbstractRange || Base.has_offset_axes(a) ? _one_based_vector(a, TA) : convert(AbstractArray{TA}, a)
    b1 = Base.has_offset_axes(b) ? _one_based_vector(b, TB) : convert(AbstractArray{TB}, b)
    x = _vecsolve_wide(a isa AbstractVector{<:Real} ? transpose : adjoint, a1, b1)
    (x isa Number || Base.has_offset_axes(a, b) || a isa StridedVector{TA} && b isa StridedVecOrMat{TB}) && return x
    # the array that the calculation in \ gives, sparse or with missing allowed, whether or not an integer wrapped in it
    den = sum(abs2, a)
    y = (_pinvadjoint(a) * b) / (den == 0 ? one(den) : den)
    x == y && return y
    return x isa typeof(y) ? x : copyto!(y, x)
end
function _vecsolve_wide(wrap::F, a::AbstractVector{TA}, b::AbstractArray{TB}) where {F,TA,TB}
    R = float(promote_type(TA, TB))
    if TB <: _BitIntOrComplex
        if a isa StridedVector{TA} && b isa StridedVecOrMat{TB}
            b isa AbstractVector && return _integer_quotient(a, b)
            return wrap(map(col -> wrap(_integer_quotient(a, col)), eachcol(b)))
        end
        # the same operations as for integers that can't wrap, for any array type
        fits = 2max(_maxbits(a), _maxbits(b)) + _countbits(length(a)) + 1 <= 127
        return fits ? _vecsolve_wide(wrap, a, b, Int128) : _vecsolve_wide(wrap, a, b, BigInt)
    end
    T = float(TA)
    den = isempty(a) ? zero(real(T)) : sum(abs2 ∘ T, a)
    goodden = iszero(den) ? one(den) : den
    num = wrap(a) * b
    all(isfinite, num) && return _map_result(x -> R(x / goodden), num)
    # Normalize before multiplying, and narrow only the final result.
    # Even a single integer may overflow when converted to Float32.
    return _map_result(R, wrap(T.(a) ./ goodden) * b)
end

function (\)(a::AbstractVector, b::AbstractArray)
    if !(_from_julia(typeof(a)) && _from_julia(typeof(b)))
        den = sum(abs2, a)
        goodden = den == 0 ? one(den) : den
        return _pinvadjoint(a) * b / goodden
    end
    TA = _nonmissingeltype(a)
    TB = TA <: _BitIntOrComplex ? _nonmissingeltype(b) : eltype(b)
    machine = TA <: _BitIntOrComplex && TB <: _MachineNumber && isconcretetype(TA) && isconcretetype(TB) &&
        length(a) == size(b, 1) && !_has_missing(a) && !_has_missing(b)
    if machine && _conj_wraps(a, TA)
        # a product with a matrix conjugates b
        c = TB <: Complex{<:Unsigned} ? _widen_signed(b) : b
        return _unwrapped(_vecsolve_plain(a, b), _widen_signed(a) \ c)
    end
    if machine && !_vecsolve_fits(a, b, TA, TB)
        return _keep_zeros(_vecsolve_plain, _vecsolve_wide(a, b, TA, TB), a, b)
    end
    den = sum(abs2, a)
    goodden = den == 0 ? one(den) : den
    num = _pinvadjoint(a) * b
    if machine && TB <: Union{Base.IEEEFloat, Complex{<:Base.IEEEFloat}} &&
            !(isfinite(real(TB)(goodden)) && all(isfinite, num))
        return _keep_zeros(_vecsolve_plain, _vecsolve_wide(a, b, TA, TB), a, b)
    end
    if den isa Base.IEEEFloat && TA <: _MachineNumber && TB <: _MachineNumber &&
            !(_safe_range(den) && all(_safe_range, num)) && !isempty(a) && all(isfinite, a) && any(!iszero, a)
        return _vecsolve_exact(a, b, den, num)
    end
    return num / goodden
end

# Neither overflowed nor so small that a term of the sum can have lost digits
_safe_range(x::Base.IEEEFloat) = _safe_exponent(typeof(x)) <= _exponent2(x) && isfinite(x)
_safe_range(x::Complex) = _safe_range(real(x)) && _safe_range(imag(x))
_safe_exponent(::Type{T}) where {T} = exponent(floatmin(T)) + 2precision(T)

_exponent2(x::Real) = iszero(x) || !isfinite(x) ? typemin(Int) >> 2 : exponent(x)
_exponent2(x::Complex) = max(_exponent2(real(x)), _exponent2(imag(x)))

# `num / den` where a sum may have overflowed or lost digits to underflow. Those quotients are
# calculated exactly and rounded once: weights that are scaled first no longer cancel.
@noinline function _vecsolve_exact(a, b, den, num)
    x = num / (iszero(den) ? oneunit(den) : den)
    b isa AbstractVector && return _exact_quotient(a, b, den, num, x)
    for (j, k) in zip(axes(b, 2), eachindex(x, num))
        x[k] = _exact_quotient(a, view(b, :, j), den, num[k], x[k])
    end
    return x
end
function _exact_quotient(a, b, den, num, x::R) where {R}
    # the largest and the smallest term of the sum
    largest = maximum(((s, t),) -> _exponent2(s) + _exponent2(float(t)), zip(a, b))
    if _safe_range(den) && all(isfinite, num) &&
            (largest >= _safe_exponent(real(R)) || largest < typemin(Int) >> 3)
        return x
    end
    bits = 2(_exponent_span(a) + _exponent_span(b)) + 4precision(Float64) + 64 + _countbits(length(a))
    return setprecision(BigFloat, bits) do
        n = sum(((s, t),) -> conj(big(s)) * big(t), zip(a, b))
        _round_quotient(R, n / sum(abs2 ∘ big, a), x)
    end
end
function _exponent_span(v)
    lo, hi = typemax(Int), typemin(Int)
    for x in v, y in (real(x), imag(x))
        e = _exponent2(float(y))
        e < typemin(Int) >> 3 && continue
        lo, hi = min(lo, e), max(hi, e)
    end
    return max(hi - lo, 0)
end
_round_quotient(::Type{R}, q, x) where {R<:Real} = iszero(q) && iszero(x) ? x : R(q)
_round_quotient(::Type{R}, q, x) where {R<:Complex} =
    R(_round_quotient(real(R), real(q), real(x)), _round_quotient(real(R), imag(q), imag(x)))
"""
    A / B

Matrix right-division: `A / B` is equivalent to `(B' \\ A')'` where [`\\`](@ref) is the left-division operator.
For square matrices, the result `X` is such that `A == X*B`.

See also: [`rdiv!`](@ref).

# Examples
```jldoctest
julia> A = Float64[1 4 5; 3 9 2]; B = Float64[1 4 2; 3 4 2; 8 7 1];

julia> X = A / B
2×3 Matrix{Float64}:
 -0.65   3.75  -1.2
  3.25  -2.75   1.0

julia> isapprox(A, X*B)
true

julia> isapprox(X, A*pinv(B))
true
```
"""
function (/)(A::AbstractVecOrMat, B::AbstractVecOrMat)
    size(A,2) != size(B,2) && throw(DimensionMismatch("Both inputs should have the same number of columns"))
    return copy(adjoint(adjoint(B) \ adjoint(A)))
end
# \(A::StridedMatrix,x::Number) = inv(A)*x Should be added at some point when the old elementwise version has been deprecated long enough
# /(x::Number,A::StridedMatrix) = x*inv(A)
# x * pinv(v) if the sum of the squares wraps, or is too large for the type of x
@noinline function _div_wide(x::Number, v::AbstractVector{T}) where {T}
    # Narrow after scaling. A Float16 result can be finite even when
    # the denominator is too large for Float16.
    R = float(promote_type(typeof(x), T))
    c = x / sum(abs2 ∘ float(T), v)
    v isa AbstractRange && (v = _one_based_vector(v)) # each element is rounded by itself
    return T <: Real ? transpose(R.(c .* v)) : adjoint(R.(conj(c) .* v))
end
function (/)(x::Number, v::AbstractVector)
    T = eltype(v)
    machine = x isa _MachineNumber && T <: _BitIntOrComplex && isconcretetype(T) && _from_julia(typeof(v))
    machine && !_abs2_fits(v, T) && return _keep_zeros(_div_plain, _div_wide(x, v), x, v)
    den = sum(abs2, v)
    goodden = den == 0 ? one(den) : den
    machine && !isfinite(float(real(typeof(x)))(goodden)) && return _keep_zeros(_div_plain, _div_wide(x, v), x, v)
    if machine && _conj_wraps(v, T)
        return _unwrapped((x / goodden) * _pinvadjoint(v), (x / goodden) * adjoint(_widen_signed(v)))
    end
    return (x / goodden) * _pinvadjoint(v)
end

cond(x::Number) = iszero(x) ? Inf : 1.0
cond(x::Number, p) = cond(x)

#Skeel condition numbers
condskeel(A::AbstractMatrix, p::Real=Inf) = opnorm(abs.(inv(A))*abs.(A), p)

"""
    condskeel(M, [x, p::Real=Inf])

```math
\\kappa_S(M, p) = \\left\\Vert \\left\\vert M \\right\\vert \\left\\vert M^{-1} \\right\\vert \\right\\Vert_p \\\\
\\kappa_S(M, x, p) = \\frac{\\left\\Vert \\left\\vert M \\right\\vert \\left\\vert M^{-1} \\right\\vert \\left\\vert x \\right\\vert \\right\\Vert_p}{\\left \\Vert x \\right \\Vert_p}
```

Skeel condition number ``\\kappa_S`` of the matrix `M`, optionally with respect to the
vector `x`, as computed using the operator `p`-norm. ``\\left\\vert M \\right\\vert``
denotes the matrix of (entry wise) absolute values of ``M``;
``\\left\\vert M \\right\\vert_{ij} = \\left\\vert M_{ij} \\right\\vert``.
Valid values for `p` are `1`, `2` and `Inf` (default).

This quantity is also known in the literature as the Bauer condition number, relative
condition number, or componentwise relative condition number.
"""
function condskeel(A::AbstractMatrix, x::AbstractVector, p::Real=Inf)
    norm(abs.(inv(A))*(abs.(A)*abs.(x)), p) / norm(x, p)
end

issymmetric(A::AbstractMatrix{<:Real}) = ishermitian(A)

"""
    issymmetric(A) -> Bool

Test whether a matrix or number is symmetric.

# Examples
```jldoctest
julia> a = [1 2; 2 -1]
2×2 Matrix{Int64}:
 1   2
 2  -1

julia> issymmetric(a)
true

julia> b = [1 im; -im 1]
2×2 Matrix{Complex{Int64}}:
 1+0im  0+1im
 0-1im  1+0im

julia> issymmetric(b)
false
```
"""
function issymmetric(A::AbstractMatrix)
    indsm, indsn = axes(A)
    if indsm != indsn
        return false
    end
    for i = first(indsn):last(indsn), j = (i):last(indsn)
        if A[i,j] != transpose(A[j,i])
            return false
        end
    end
    return true
end

issymmetric(x::Number) = x == x

"""
    ishermitian(A) -> Bool

Test whether a matrix is Hermitian.

# Examples
```jldoctest
julia> a = [1 2; 2 -1]
2×2 Matrix{Int64}:
 1   2
 2  -1

julia> ishermitian(a)
true

julia> b = [1 im; -im 1]
2×2 Matrix{Complex{Int64}}:
 1+0im  0+1im
 0-1im  1+0im

julia> ishermitian(b)
true
```
"""
function ishermitian(A::AbstractMatrix)
    indsm, indsn = axes(A)
    if indsm != indsn
        return false
    end
    for i = indsn, j = i:last(indsn)
        if A[i,j] != adjoint(A[j,i])
            return false
        end
    end
    return true
end

ishermitian(x::Number) = (x == conj(x))

# helper function equivalent to `iszero(v)`, but potentially without the fast exit feature
# of `all` if this improves performance
_iszero(V) = iszero(V)
# A Base.FastContiguousSubArray view of a StridedArray
FastContiguousSubArrayStrided{T,N,P<:StridedArray,I<:Tuple{AbstractUnitRange, Vararg{Any}}} = Base.SubArray{T,N,P,I,true}
# Reducing over the entire array instead of calling `all` within `iszero` permits vectorization
# The loop is equivalent to a mapreduce, but is faster to compile
function _iszero(V::FastContiguousSubArrayStrided)
    ret = true
    for i in eachindex(V)
        ret &= iszero(@inbounds V[i])
    end
    ret
end

"""
    istriu(A::AbstractMatrix, k::Integer = 0) -> Bool

Test whether `A` is upper triangular starting from the `k`th superdiagonal.

# Examples
```jldoctest
julia> a = [1 2; 2 -1]
2×2 Matrix{Int64}:
 1   2
 2  -1

julia> istriu(a)
false

julia> istriu(a, -1)
true

julia> c = [1 1 1; 1 1 1; 0 1 1]
3×3 Matrix{Int64}:
 1  1  1
 1  1  1
 0  1  1

julia> istriu(c)
false

julia> istriu(c, -1)
true
```
"""
istriu(A::AbstractMatrix, k::Integer = 0) = _isbanded_impl(A, _clamp_band(A, k), Int(size(A,2))-1)
istriu(x::Number) = true

"""
    istril(A::AbstractMatrix, k::Integer = 0) -> Bool

Test whether `A` is lower triangular starting from the `k`th superdiagonal.

# Examples
```jldoctest
julia> a = [1 2; 2 -1]
2×2 Matrix{Int64}:
 1   2
 2  -1

julia> istril(a)
false

julia> istril(a, 1)
true

julia> c = [1 1 0; 1 1 1; 1 1 1]
3×3 Matrix{Int64}:
 1  1  0
 1  1  1
 1  1  1

julia> istril(c)
false

julia> istril(c, 1)
true
```
"""
istril(A::AbstractMatrix, k::Integer = 0) = _isbanded_impl(A, 1-Int(size(A,1)), _clamp_band(A, k))
istril(x::Number) = true

"""
    isbanded(A::AbstractMatrix, kl::Integer, ku::Integer) -> Bool

Test whether `A` is banded with lower bandwidth starting from the `kl`th superdiagonal
and upper bandwidth extending through the `ku`th superdiagonal.

# Examples
```jldoctest
julia> a = [1 2; 2 -1]
2×2 Matrix{Int64}:
 1   2
 2  -1

julia> LinearAlgebra.isbanded(a, 0, 0)
false

julia> LinearAlgebra.isbanded(a, -1, 1)
true

julia> b = [1 0; -im -1] # lower bidiagonal
2×2 Matrix{Complex{Int64}}:
 1+0im   0+0im
 0-1im  -1+0im

julia> LinearAlgebra.isbanded(b, 0, 0)
false

julia> LinearAlgebra.isbanded(b, -1, 0)
true
```
"""
isbanded(A::AbstractMatrix, kl::Integer, ku::Integer) = _isbanded(A, kl, ku)
_isbanded(A::AbstractMatrix, kl::Integer, ku::Integer) = istriu(A, kl) && istril(A, ku)
# Performance optimization for StridedMatrix by better utilizing cache locality
# The istriu and istril loops are merged
# the additional indirection allows us to reuse the isbanded loop within istriu/istril
# without encountering cycles
_isbanded(A::StridedMatrix, kl::Integer, ku::Integer) = _isbanded_impl(A, _clamp_band(A, kl), _clamp_band(A, ku))
function _isbanded_impl(A, kl, ku)
    Base.require_one_based_indexing(A)

    #=
    We split the column range into four possible groups, depending on the values of kl and ku.

    The first is the bottom left triangle, where bands below kl must be zero,
    but there are no bands above ku in that column.

    The second is where there are both bands below kl and above ku in the column.
    These are the middle columns typically.

    The third is the top right, where there are bands above ku but no bands below kl
    in the column.

    The fourth is mainly relevant for wide matrices, where there is a block to the right
    beyond ku, where the elements should all be zero. The reason we separate this from the
    third group is that we may loop over all the rows using A[:, col] instead of A[rowrange, col],
    which is usually faster.

    E.g., in the following 6x10 matrix with (kl,ku) = (-1,1):
     1  1  0  0  0  0  0  0  0  0
     1  2  2  0  0  0  0  0  0  0
     0  2  3  3  0  0  0  0  0  0
     0  0  3  4  4  0  0  0  0  0
     0  0  0  4  5  5  0  0  0  0
     0  0  0  0  5  6  6  0  0  0

    last_col_nonzeroblocks: 7, as every column beyond this is entirely zero
    last_col_emptytoprows: 2, as there are zeros above the stored bands beyond this column
    last_col_nonemptybottomrows: 4, as there are no zeros below the stored bands beyond this column
    colrange_onlybottomrows: 1:2, as these columns only have zeros below the stored bands
    colrange_topbottomrows: 3:4, as these columns have zeros both above and below the stored bands
    colrange_onlytoprows_nonzero: 5:7, as these columns only have zeros above the stored bands
    colrange_zero_block: 8:10, as every column in this range is filled with zeros

    These are used to determine which rows to check for zeros in each column.
    =#

    # Work in signed indices even for views with unsigned axes.
    m, n = Int.(size(A))
    cols = Base.OneTo(n)
    last_col_nonzeroblocks = m + ku # fully zero rectangular block beyond this column
    last_col_emptytoprows = ku + 1 # empty top rows before this column
    last_col_nonemptybottomrows = m + kl - 1 # empty bottom rows after this column

    colrange_onlybottomrows = 1:min(last_col_nonemptybottomrows, last_col_emptytoprows)
    col_topbotrows_start = max(last_col_emptytoprows, last(colrange_onlybottomrows))+1
    col_topbotrows_end = min(last_col_nonemptybottomrows, last_col_nonzeroblocks)
    colrange_topbottomrows = col_topbotrows_start:col_topbotrows_end
    colrange_onlytoprows_nonzero = last(colrange_topbottomrows)+1:last_col_nonzeroblocks
    colrange_zero_block = last_col_nonzeroblocks+1:n

    for col in intersect(cols, colrange_onlybottomrows) # only loop over the bottom rows
        botrowinds = max(1, col-kl+1):m
        bottomrows = @view A[botrowinds, col]
        _iszero(bottomrows) || return false
    end
    for col in intersect(cols, colrange_topbottomrows)
        toprowinds = 1:min(col-ku-1, m)
        toprows = @view A[toprowinds, col]
        _iszero(toprows) || return false
        botrowinds = max(1, col-kl+1):m
        bottomrows = @view A[botrowinds, col]
        _iszero(bottomrows) || return false
    end
    for col in intersect(cols, colrange_onlytoprows_nonzero)
        toprowinds = 1:min(col-ku-1, m)
        toprows = @view A[toprowinds, col]
        _iszero(toprows) || return false
    end
    for col in intersect(cols, colrange_zero_block)
        _iszero(@view A[:, col]) || return false
    end
    return true
end

"""
    isdiag(A) -> Bool

Test whether a matrix is diagonal in the sense that `iszero(A[i,j])` is true unless `i == j`.
Note that it is not necessary for `A` to be square;
if you would also like to check that, you need to check that `size(A, 1) == size(A, 2)`.

# Examples
```jldoctest
julia> a = [1 2; 2 -1]
2×2 Matrix{Int64}:
 1   2
 2  -1

julia> isdiag(a)
false

julia> b = [im 0; 0 -im]
2×2 Matrix{Complex{Int64}}:
 0+1im  0+0im
 0+0im  0-1im

julia> isdiag(b)
true

julia> c = [1 0 0; 0 2 0]
2×3 Matrix{Int64}:
 1  0  0
 0  2  0

julia> isdiag(c)
true

julia> d = [1 0 0; 0 2 3]
2×3 Matrix{Int64}:
 1  0  0
 0  2  3

julia> isdiag(d)
false
```
"""
isdiag(A::AbstractMatrix) = isbanded(A, 0, 0)
isdiag(x::Number) = true

"""
    axpy!(α, x::AbstractArray, y::AbstractArray)

Overwrite `y` with `x * α + y` and return `y`.
If `x` and `y` have the same axes, it's equivalent with `y .+= x .* a`.

# Examples
```jldoctest
julia> x = [1; 2; 3];

julia> y = [4; 5; 6];

julia> axpy!(2, x, y)
3-element Vector{Int64}:
  6
  9
 12
```
"""
function axpy!(α, x::AbstractArray, y::AbstractArray)
    n = length(x)
    if n != length(y)
        throw(DimensionMismatch(lazy"x has length $n, but y has length $(length(y))"))
    end
    iszero(α) && return y
    for (IY, IX) in zip(eachindex(y), eachindex(x))
        @inbounds y[IY] += x[IX]*α
    end
    return y
end

function axpy!(α, x::AbstractArray, rx::AbstractArray{<:Integer}, y::AbstractArray, ry::AbstractArray{<:Integer})
    if length(rx) != length(ry)
        throw(DimensionMismatch(lazy"rx has length $(length(rx)), but ry has length $(length(ry))"))
    elseif !checkindex(Bool, eachindex(IndexLinear(), x), rx)
        throw(BoundsError(x, rx))
    elseif !checkindex(Bool, eachindex(IndexLinear(), y), ry)
        throw(BoundsError(y, ry))
    end
    iszero(α) && return y
    for (IY, IX) in zip(eachindex(ry), eachindex(rx))
        @inbounds y[ry[IY]] += x[rx[IX]]*α
    end
    return y
end

"""
    axpby!(α, x::AbstractArray, β, y::AbstractArray)

Overwrite `y` with `x * α + y * β` and return `y`.
If `x` and `y` have the same axes, it's equivalent with `y .= x .* α .+ y .* β`.

# Examples
```jldoctest
julia> x = [1; 2; 3];

julia> y = [4; 5; 6];

julia> axpby!(2, x, 2, y)
3-element Vector{Int64}:
 10
 14
 18
```
"""
function axpby!(α, x::AbstractArray, β, y::AbstractArray)
    if length(x) != length(y)
        throw(DimensionMismatch(lazy"x has length $(length(x)), but y has length $(length(y))"))
    end
    iszero(α) && isone(β) && return y
    for (IX, IY) in zip(eachindex(x), eachindex(y))
        @inbounds y[IY] = x[IX]*α + y[IY]*β
    end
    y
end

DenseLike{T} = Union{DenseArray{T}, Base.StridedReshapedArray{T}, Base.StridedReinterpretArray{T}}
StridedVecLike{T} = Union{DenseLike{T}, Base.FastSubArray{T,<:Any,<:DenseLike{T}}}
axpy!(α::Number, x::StridedVecLike{T}, y::StridedVecLike{T}) where {T<:BlasFloat} = BLAS.axpy!(α, x, y)
axpby!(α::Number, x::StridedVecLike{T}, β::Number, y::StridedVecLike{T}) where {T<:BlasFloat} = BLAS.axpby!(α, x, β, y)
function axpy!(α::Number,
    x::StridedVecLike{T}, rx::AbstractRange{<:Integer},
    y::StridedVecLike{T}, ry::AbstractRange{<:Integer},
) where {T<:BlasFloat}
    if Base.has_offset_axes(rx, ry)
        return @invoke axpy!(α,
            x::AbstractArray, rx::AbstractArray{<:Integer},
            y::AbstractArray, ry::AbstractArray{<:Integer},
        )
    end
    @views BLAS.axpy!(α, x[rx], y[ry])
    return y
end

"""
    rotate!(x, y, c, s)

Overwrite `x` with `s*y + c*x` and `y` with `c*y - conj(s)*x`.
Returns `x` and `y`.

!!! compat "Julia 1.5"
    `rotate!` requires at least Julia 1.5.
"""
function rotate!(x::AbstractVector, y::AbstractVector, c, s)
    require_one_based_indexing(x, y)
    n = length(x)
    if n != length(y)
        throw(DimensionMismatch(lazy"x has length $(length(x)), but y has length $(length(y))"))
    end
    for i in eachindex(x,y)
        @inbounds begin
            xi, yi = x[i], y[i]
            x[i] = s*yi +      c *xi
            y[i] = c*yi - conj(s)*xi
        end
    end
    return x, y
end

"""
    reflect!(x, y, c, s)

Overwrite `x` with `c*x + s*y` and `y` with `conj(s)*x - c*y`.
Returns `x` and `y`.

!!! compat "Julia 1.5"
    `reflect!` requires at least Julia 1.5.
"""
function reflect!(x::AbstractVector, y::AbstractVector, c, s)
    require_one_based_indexing(x, y)
    n = length(x)
    if n != length(y)
        throw(DimensionMismatch(lazy"x has length $(length(x)), but y has length $(length(y))"))
    end
    for i in eachindex(x,y)
        @inbounds begin
            xi, yi = x[i], y[i]
            x[i] =      c *xi + s*yi
            y[i] = conj(s)*xi - c*yi
        end
    end
    return x, y
end

# Elementary reflection similar to LAPACK. The reflector is not Hermitian but
# ensures that tridiagonalization of Hermitian matrices become real. See lawn72
@inline function reflector!(x::AbstractVector{T}) where {T}
    require_one_based_indexing(x)
    n = length(x)
    n == 0 && return zero(eltype(x))
    ξ1 = @inbounds x[1]
    normu = norm(x)
    if iszero(normu)
        return zero(ξ1/normu)
    end
    ν = T(copysign(normu, real(ξ1)))
    ξ1 += ν
    @inbounds x[1] = -ν
    for i in 2:n
        @inbounds x[i] /= ξ1
    end
    ξ1/ν
end

"""
    reflectorApply!(x, τ, A)

Multiplies `A` in-place by a Householder reflection on the left. It is equivalent to `A .= (I - [1; x[2:end]] * conj(τ) * [1; x[2:end]]') * A`.

For `x` and `A` with numeric elements, the computation is carried out by
`reflectorApplyNumeric!`, which is based on `dot` and `axpy!`. Otherwise, e.g. if the
elements of `A` are vectors, `reflectorApplyLoop!` is used, which treats the elements
of `A` as opaque. Packages may add methods of `reflectorApply!` for their own types that
dispatch to either kernel.
"""
reflectorApply!(x::AbstractVector{<:Number}, τ::Number, A::AbstractVecOrMat{<:Number}) =
    reflectorApplyNumeric!(x, τ, A)
reflectorApply!(x::AbstractVector, τ::Number, A::AbstractVecOrMat) =
    reflectorApplyLoop!(x, τ, A)

function _checkreflector(x::AbstractVector, A::AbstractVecOrMat)
    require_one_based_indexing(x, A)
    m = size(A, 1)
    if length(x) != m
        throw(DimensionMismatch(lazy"reflector has length $(length(x)), which must match the first dimension of matrix A, $m"))
    end
    return m
end

"""
    reflectorApplyNumeric!(x, τ, A)

Kernel of `reflectorApply!` for numeric elements of `x` and `A`, based on `dot` and
`axpy!`, which dispatch to BLAS where possible.
"""
@inline function reflectorApplyNumeric!(x::AbstractVector, τ::Number, A::AbstractVecOrMat)
    m = _checkreflector(x, A)
    m == 0 && return A
    for j in axes(A,2)
        Aj, xj = @inbounds view(A, 2:m, j), view(x, 2:m)
        vAj = conj(τ)*(@inbounds(A[1, j]) + dot(xj, Aj))
        @inbounds A[1, j] -= vAj
        axpy!(-vAj, xj, Aj)
    end
    return A
end

"""
    reflectorApplyLoop!(x, τ, A)

Kernel of `reflectorApply!` with explicit loops over the elements of `A`. The elements
are only multiplied by the (scalar) entries of `x` and by `τ`, added and subtracted, so they
may be vectors themselves, for instance.
"""
@inline function reflectorApplyLoop!(x::AbstractVector, τ::Number, A::AbstractVecOrMat)
    m = _checkreflector(x, A)
    m == 0 && return A
    @inbounds for j in axes(A, 2)
        vAj = A[1, j]
        for i in 2:m
            vAj += conj(x[i])*A[i, j]
        end
        vAj = conj(τ)*vAj
        A[1, j] -= vAj
        for i in 2:m
            A[i, j] -= x[i]*vAj
        end
    end
    return A
end

"""
    reflectorApply!(A, x, τ)

Multiplies `A` in-place by a Householder reflection on the right. It is equivalent to
`A .= A * (I - [1; x[2:end]] * τ * [1; x[2:end]]')`.
"""
@inline function reflectorApply!(A::AbstractVecOrMat, x::AbstractVector, τ::Number)
    require_one_based_indexing(A, x)
    m, n = size(A, 1), size(A, 2)
    if length(x) != n
        throw(DimensionMismatch(lazy"reflector has length $(length(x)), which must match the second dimension of matrix A, $n"))
    end
    n == 0 && return A
    # the leading entry of the reflector is an implicit one, and `τ` multiplies `A*x` from
    # the right, opposite to the left-applying method above
    @inbounds for i in axes(A, 1)
        Avi = A[i, 1]
        for j in 2:n
            Avi += A[i, j]*x[j]
        end
        Avi *= τ
        A[i, 1] -= Avi
        for j in 2:n
            A[i, j] -= Avi*conj(x[j])
        end
    end
    return A
end

"""
    det(M)

Matrix determinant.

See also: [`logdet`](@ref) and [`logabsdet`](@ref).

# Examples
```jldoctest
julia> M = [1 0; 2 2]
2×2 Matrix{Int64}:
 1  0
 2  2

julia> det(M)
2.0
```
Note that, in general, `det` computes a floating-point approximation of the
determinant, even for integer matrices, typically via Gaussian elimination.
Julia includes an exact algorithm for integer determinants (the Bareiss algorithm),
but only uses it by default for `BigInt` matrices (since determinants quickly
overflow any fixed integer precision):
```jldoctest
julia> det(BigInt[1 0; 2 2]) # exact integer determinant
2
```
"""
function det(A::AbstractMatrix{T}) where {T}
    if istriu(A) || istril(A)
        return det(UpperTriangular(A))
    end
    return det(lu(A; check = false))
end
det(x::Number) = x

# Resolve Issue #40128
function det(A::AbstractMatrix{BigInt})
    if istriu(A) || istril(A)
        return det(UpperTriangular(A))
    end
    return det_bareiss(A)
end

"""
    logabsdet(M)

Log of absolute value of matrix determinant. Equivalent to
`(log(abs(det(M))), sign(det(M)))`, but may provide increased accuracy and/or speed.

# Examples
```jldoctest
julia> A = [-1. 0.; 0. 1.]
2×2 Matrix{Float64}:
 -1.0  0.0
  0.0  1.0

julia> det(A)
-1.0

julia> logabsdet(A)
(0.0, -1.0)

julia> B = [2. 0.; 0. 1.]
2×2 Matrix{Float64}:
 2.0  0.0
 0.0  1.0

julia> det(B)
2.0

julia> logabsdet(B)
(0.6931471805599453, 1.0)
```
"""
function logabsdet(A::AbstractMatrix)
    if istriu(A) || istril(A)
        return logabsdet(UpperTriangular(A))
    end
    return logabsdet(lu(A, check=false))
end
logabsdet(a::Number) = log(abs(a)), sign(a)

"""
    logdet(M)

Logarithm of matrix determinant. Equivalent to `log(det(M))`, but may provide
increased accuracy and avoids overflow/underflow.

# Examples
```jldoctest
julia> M = [1 0; 2 2]
2×2 Matrix{Int64}:
 1  0
 2  2

julia> logdet(M)
0.6931471805599453

julia> logdet(Matrix(I, 3, 3))
0.0
```
"""
function logdet(A::AbstractMatrix)
    d,s = logabsdet(A)
    return d + log(s)
end

logdet(A) = log(det(A))

const NumberArray{T<:Number} = AbstractArray{T}

exactdiv(a, b) = a/b
exactdiv(a::Integer, b::Integer) = div(a, b)

"""
    det_bareiss!(M)

Calculates the determinant of a matrix using the
[Bareiss Algorithm](https://en.wikipedia.org/wiki/Bareiss_algorithm) using
inplace operations.

# Examples
```jldoctest
julia> M = [1 0; 2 2]
2×2 Matrix{Int64}:
 1  0
 2  2

julia> LinearAlgebra.det_bareiss!(M)
2
```
"""
function det_bareiss!(M)
    Base.require_one_based_indexing(M)
    n = checksquare(M)
    sign, prev = Int8(1), one(eltype(M))
    for i in axes(M,2)[begin:end-1]
        if iszero(M[i,i]) # swap with another col to make nonzero
            swapto = findfirst(!iszero, @view M[i,i+1:end])
            isnothing(swapto) && return zero(prev)
            sign = -sign
            Base.swapcols!(M, i, i + swapto)
        end
        for k in i+1:n, j in i+1:n
            M[j,k] = exactdiv(M[j,k]*M[i,i] - M[j,i]*M[i,k], prev)
        end
        prev = M[i,i]
    end
    return sign * M[end,end]
end
"""
    LinearAlgebra.det_bareiss(M)

Calculates the determinant of a matrix using the
[Bareiss Algorithm](https://en.wikipedia.org/wiki/Bareiss_algorithm).
Also refer to [`det_bareiss!`](@ref).
"""
det_bareiss(M) = det_bareiss!(copymutable(M))



"""
    promote_leaf_eltypes(itr)

For an (possibly nested) iterable object `itr`, promote the types of leaf
elements.  Equivalent to `promote_type(typeof(leaf1), typeof(leaf2), ...)`.
Currently supports only numeric leaf elements. Homogeneous containers of a concrete leaf type
are not iterated.

# Examples
```jldoctest
julia> a = [[1,2, [3,4]], 5.0, [6im, [7.0, 8.0]]]
3-element Vector{Any}:
  Any[1, 2, [3, 4]]
 5.0
  Any[0 + 6im, [7.0, 8.0]]

julia> LinearAlgebra.promote_leaf_eltypes(a)
ComplexF64 (alias for Complex{Float64})
```
"""
promote_leaf_eltypes(x::Union{AbstractArray{T},Tuple{T,Vararg{T}}}) where {T<:Number} =
    isconcretetype(T) ? T : _promote_leaf_eltypes(x)
promote_leaf_eltypes(x::Union{AbstractArray{T},Tuple{T,Vararg{T}}}) where {T<:NumberArray} =
    isconcretetype(eltype(T)) ? eltype(T) : _promote_leaf_eltypes(x)
promote_leaf_eltypes(x::AbstractArray{Union{}}) = Bool
promote_leaf_eltypes(x::T) where {T} = T
# a homogeneous container of a concrete scalar type that is not a `Number` (e.g. of elements of
# a ring): the elements need not be inspected
promote_leaf_eltypes(x::Union{AbstractArray{T},Tuple{T,Vararg{T}}}) where {T} =
    (isconcretetype(T) && !(T <: Union{AbstractArray,Tuple})) ? T : _promote_leaf_eltypes(x)
promote_leaf_eltypes(x::Union{AbstractArray,Tuple}) = _promote_leaf_eltypes(x)
_promote_leaf_eltypes(x::Tuple) = mapreduce(promote_leaf_eltypes, promote_type, x; init=Bool)
function _promote_leaf_eltypes(x::AbstractArray)
    # loop instead of mapreduce, to avoid a dynamic call to promote_type for every element
    T = Bool
    for el in x
        S = el isa Number ? typeof(el) : promote_leaf_eltypes(el)
        S === T || (T = promote_type(T, S))
    end
    return T
end

# isapprox: approximate equality of arrays [like isapprox(Number,Number)]
# Supports nested arrays; e.g., for `a = [[1,2, [3,4]], 5.0, [6im, [7.0, 8.0]]]`
# `a ≈ a` is `true`.
function isapprox(x::AbstractArray, y::AbstractArray;
    atol::Number=zero(real(promote_leaf_eltypes(x))), # zero in the units of the elements
    rtol::Real=Base.rtoldefault(promote_leaf_eltypes(x),promote_leaf_eltypes(y),atol),
    nans::Bool=false, norm::Function=norm)
    d = norm_x_minus_y(x, y, norm)
    if isfinite(d)
        return iszero(rtol) ? d <= atol : d <= max(atol, rtol*max(norm(x), norm(y)))
    else
        # Fall back to a component-wise approximate comparison
        # (mapreduce instead of all for greater generality [#44893])
        return mapreduce((a, b) -> isapprox(a, b; rtol=rtol, atol=atol, nans=nans), &, x, y)
    end
end

norm_x_minus_y(x, y, nrm::F) where {F} = nrm(x - y)
FastContiguousArrayView{T,N,P<:Array,I<:Tuple{AbstractUnitRange, Vararg{Any}}} = Base.SubArray{T,N,P,I,true}
const ArrayOrFastContiguousArrayView = Union{Array, FastContiguousArrayView}
function norm_x_minus_y(x::ArrayOrFastContiguousArrayView, y::ArrayOrFastContiguousArrayView, ::typeof(norm))
    Base.promote_shape(size(x), size(y)) # ensure compatible size
    if isempty(x) && isempty(y)
        norm(zero(eltype(x)) - zero(eltype(y)))
    else
        _norm_rereadable(Iterators.map(splat(-), zip(x,y))) # x and y are arrays
    end
end

"""
    normalize!(a::AbstractArray, p::Real=2)

Normalize the array `a` in-place so that its `p`-norm equals unity,
i.e. `norm(a, p) == 1`.
See also [`normalize`](@ref) and [`norm`](@ref).
"""
function normalize!(a::AbstractArray, p::Real=2) #logic equal to normalize, should be kept in sync
    nrm = norm(a, p)
    if !issubnormal(nrm) # nrm is accurate and inverting won't overflow
        rmul!(a, inv(nrm))
    else # scale elements to be non-subnormal and re-normalize
        normalize!(rmul!(a, inv(floatmin(nrm))), p)
    end
    return a
end

"""
    normalize(a, p::Real=2)

Normalize `a` so that its `p`-norm equals unity,
i.e. `norm(a, p) == 1`. For scalars, this is similar to sign(a),
except normalize(0) = NaN.
See also [`normalize!`](@ref), [`norm`](@ref), and [`sign`](@ref).

# Examples
```jldoctest
julia> a = [1,2,4];

julia> b = normalize(a)
3-element Vector{Float64}:
 0.2182178902359924
 0.4364357804719848
 0.8728715609439696

julia> norm(b)
1.0

julia> c = normalize(a, 1)
3-element Vector{Float64}:
 0.14285714285714285
 0.2857142857142857
 0.5714285714285714

julia> norm(c, 1)
1.0

julia> a = [1 2 4 ; 1 2 4]
2×3 Matrix{Int64}:
 1  2  4
 1  2  4

julia> norm(a)
6.48074069840786

julia> normalize(a)
2×3 Matrix{Float64}:
 0.154303  0.308607  0.617213
 0.154303  0.308607  0.617213

julia> normalize(3, 1)
1.0

julia> normalize(-8, 1)
-1.0

julia> normalize(0, 1)
NaN
```
"""
function normalize(a::AbstractArray, p::Real = 2) #logic equal to normalize!, should be kept in sync
    nrm = norm(a, p)
    if !issubnormal(nrm)
        return a * inv(nrm)
    else
        return normalize(a * inv(floatmin(nrm)), p)
    end
end

normalize(x) = x / norm(x)
normalize(x, p::Real) = x / norm(x, p)

"""
    copytrito!(B, A, uplo) -> B

Copies a triangular part of a matrix `A` to another matrix `B`.
`uplo` specifies the part of the matrix `A` to be copied to `B`.
Set `uplo = 'L'` for the lower triangular part or `uplo = 'U'`
for the upper triangular part.

!!! compat "Julia 1.11"
    `copytrito!` requires at least Julia 1.11.

# Examples
```jldoctest
julia> A = [1 2 ; 3 4];

julia> B = [0 0 ; 0 0];

julia> copytrito!(B, A, 'L')
2×2 Matrix{Int64}:
 1  0
 3  4
```
"""
function copytrito!(B::AbstractMatrix, A::AbstractMatrix, uplo::AbstractChar)
    require_one_based_indexing(A, B)
    BLAS.chkuplo(uplo)
    B === A && return B
    m,n = size(A)
    d = min(m,n)
    A = Base.unalias(B, A)
    if uplo == 'U'
        LAPACK.lacpy_size_check(size(B), (d, n))
        # extract the parents for UpperTriangular matrices
        Bv, Av = uppertridata(B), uppertridata(A)
        for j in axes(A,2), i in axes(A,1)[begin : min(j,end)]
            @inbounds Bv[i,j] = Av[i,j]
        end
    else # uplo == 'L'
        LAPACK.lacpy_size_check(size(B), (m, d))
        # extract the parents for LowerTriangular matrices
        Bv, Av = lowertridata(B), lowertridata(A)
        for j in axes(A,2)[1:d], i in axes(A,1)[j:end]
            @inbounds Bv[i,j] = Av[i,j]
        end
    end
    return B
end
# Forward LAPACK-compatible strided matrices to lacpy
function copytrito!(B::StridedMatrixStride1{T}, A::StridedMatrixStride1{T}, uplo::AbstractChar) where {T<:BlasFloat}
    require_one_based_indexing(A, B)
    BLAS.chkuplo(uplo)
    B === A && return B
    A = Base.unalias(B, A)
    LAPACK.lacpy!(B, A, uplo)
    return B
end

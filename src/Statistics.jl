# This file is a part of Julia. License is MIT: https://julialang.org/license

"""
    Statistics

Standard library module for basic statistics functionality.
"""
module Statistics

using LinearAlgebra

using Base: has_offset_axes, require_one_based_indexing

export cor, cov, std, stdm, var, varm, mean!, mean,
    median!, median, middle, quantile!, quantile

##### mean #####

"""
    mean(itr)

Compute the mean of all elements in a collection.

!!! note
    If `itr` contains `NaN` or [`missing`](@ref) values, the result is also
    `NaN` or `missing` (`missing` takes precedence if array contains both).
    Use the [`skipmissing`](@ref) function to omit `missing` entries and compute the
    mean of non-missing values.

# Examples
```jldoctest
julia> using Statistics

julia> mean(1:20)
10.5

julia> mean([1, missing, 3])
missing

julia> mean(skipmissing([1, missing, 3]))
2.0
```
"""
mean(itr) = mean(identity, itr)

"""
    mean(f, itr)

Apply the function `f` to each element of collection `itr` and take the mean.

```jldoctest
julia> using Statistics

julia> mean(√, [1, 2, 3])
1.3820881233139908

julia> mean([√1, √2, √3])
1.3820881233139908
```
"""
function mean(f, itr)
    y = iterate(itr)
    if y === nothing
        return Base.mapreduce_empty_iter(f, +, itr,
                                         Base.IteratorEltype(itr)) / 0
    end
    count = 1
    value, state = y
    f_value = f(value)/1
    total = Base.reduce_first(+, f_value)
    y = iterate(itr, state)
    while y !== nothing
        value, state = y
        total += _mean_promote(total, f(value))
        count += 1
        y = iterate(itr, state)
    end
    return total/count
end

"""
    mean(f, A::AbstractArray; dims)

Apply the function `f` to each element of array `A` and take the mean over dimensions `dims`.

!!! compat "Julia 1.3"
    This method requires at least Julia 1.3.

```jldoctest
julia> using Statistics

julia> mean(√, [1, 2, 3])
1.3820881233139908

julia> mean([√1, √2, √3])
1.3820881233139908

julia> mean(√, [1 2 3; 4 5 6], dims=2)
2×1 Matrix{Float64}:
 1.3820881233139908
 2.2285192400943226
```
"""
mean(f, A::AbstractArray; dims=:) = _mean(f, A, dims)

function mean(f::Number, itr::Number)
    f_value = try
        f(itr)
    catch err
        if err isa MethodError && err.f === f && err.args == (itr,)
            rethrow(ArgumentError("""mean(f, itr) requires a function and an iterable.
                                     Perhaps you meant mean((x, y))?"""))
        else
            rethrow(err)
        end
    end
    Base.reduce_first(+, f_value)/1
end

"""
    mean!(r, v)

Compute the mean of `v` over the singleton dimensions of `r`, and write results to `r`.
Note that the target must not alias with the source.

# Examples
```jldoctest
julia> using Statistics

julia> v = [1 2; 3 4]
2×2 Matrix{Int64}:
 1  2
 3  4

julia> mean!([1., 1.], v)
2-element Vector{Float64}:
 1.5
 3.5

julia> mean!([1. 1.], v)
1×2 Matrix{Float64}:
 2.0  3.0
```
"""
function mean!(R::AbstractArray, A::AbstractArray)
    sum!(R, A; init=true)
    x = max(1, length(R)) // length(A)
    R .= R .* x
    return R
end

"""
    mean(A::AbstractArray; dims)

Compute the mean of an array over the given dimensions.

!!! compat "Julia 1.1"
    `mean` for empty arrays requires at least Julia 1.1.

# Examples
```jldoctest
julia> using Statistics

julia> A = [1 2; 3 4]
2×2 Matrix{Int64}:
 1  2
 3  4

julia> mean(A, dims=1)
1×2 Matrix{Float64}:
 2.0  3.0

julia> mean(A, dims=2)
2×1 Matrix{Float64}:
 1.5
 3.5
```
"""
mean(A::AbstractArray; dims=:) = _mean(identity, A, dims)

# as `promote` converts y, also if both have the same type
_mean_promote(x::T, y::S) where {T,S} = convert(promote_type(T, S), y)

# Two types of arrays may only have an abstract type in common, which converts nothing.
# Their sum doesn't widen small integers.
_mean_element(x, y) = _mean_promote(x, y)
function _mean_element(x::AbstractArray, y::AbstractArray)
    z = _mean_promote(x, y)
    return z isa AbstractArray{<:Union{Base.BitSignedSmall,Base.BitUnsignedSmall}} ? z .+ 0 : z
end

# ::Dims is there to force specializing on Colon (as it is a Function)
function _mean(f, A::AbstractArray, dims::Dims=:) where Dims
    isempty(A) && return sum(f, A, dims=dims)/0
    if dims === (:)
        n = length(A)
    else
        n = mapreduce(i -> size(A, i), *, unique(dims); init=1)
    end
    x1 = f(first(A)) / 1
    if dims === (:)
        return sum(x -> _mean_promote(x1, f(x)), A) / n
    elseif x1 isa Union{Missing,AbstractArray}
        # `missing` tells nothing about the type of the other values.
        return _mean_divide(sum(x -> _mean_element(x1, f(x)), A, dims=dims), n)
    else
        return sum(x -> _mean_promote(x1, f(x)), A, dims=dims) ./= n
    end
end

# Divide in place, unless the quotients don't fit there.
function _mean_divide(r::AbstractArray{T}, n) where T
    Q = Base.promote_op(/, T, typeof(n))
    (Q <: T || !isconcretetype(nonmissingtype(Q))) && return r ./= n
    return map!(x -> x / n, similar(r, Q), r)
end

function mean(r::AbstractRange{T}) where T
    isempty(r) && return zero(T)/0
    return first(r)/2 + last(r)/2
end

##### variances #####

# faster computation of real(conj(x)*y)
realXcY(x::Real, y::Real) = x*y
realXcY(x::Complex, y::Complex) = real(x)*real(y) + imag(x)*imag(y)
realXcY(x::Number, y::Number) = real(conj(x) * y)

var(iterable; corrected::Bool=true, mean=nothing) = _var(iterable, corrected, mean)

function _var(iterable, corrected::Bool, mean)
    y = iterate(iterable)
    if y === nothing
        T = eltype(iterable)
        # When `zero` cannot be called we throw an error
        if T === Union{} || !(T <: Number)
            throw(ArgumentError("cannot compute variance of an empty iterator with eltype $T"))
        end
        return oftype((abs2(zero(T)) + abs2(zero(T)))/2, NaN)
    end
    count = 1
    value, state = y
    y = iterate(iterable, state)
    if mean === nothing
        # Use Welford algorithm as seen in (among other places)
        # Knuth's TAOCP, Vol 2, page 232, 3rd edition.
        M = value / 1
        S = real(zero(M))
        while y !== nothing
            value, state = y
            y = iterate(iterable, state)
            count += 1
            new_M = M + (value - M) / count
            S = S + realXcY(value - M, value - new_M)
            M = new_M
        end
        return S / (count - Int(corrected))
    elseif isa(mean, Number) # mean provided
        # Cannot use a compensated version, e.g. the one from
        # "Updating Formulae and a Pairwise Algorithm for Computing Sample Variances."
        # by Chan, Golub, and LeVeque, Technical Report STAN-CS-79-773,
        # Department of Computer Science, Stanford University,
        # because user can provide mean value that is different to mean(iterable)
        sum2 = abs2(value - mean::Number)
        while y !== nothing
            value, state = y
            y = iterate(iterable, state)
            count += 1
            sum2 += abs2(value - mean)
        end
        return sum2 / (count - Int(corrected))
    else
        throw(ArgumentError("invalid value of mean, $(mean)::$(typeof(mean))"))
    end
end

centralizedabs2fun(m) = x -> abs2.(x - m)
centralize_sumabs2(A::AbstractArray, m) =
    mapreduce(centralizedabs2fun(m), +, A)
centralize_sumabs2(A::AbstractArray, m, ifirst::Int, ilast::Int) =
    Base.mapreduce_impl(centralizedabs2fun(m), +, A, ifirst, ilast)

function centralize_sumabs2!(R::AbstractArray{S}, A::AbstractArray, means::AbstractArray) where S
    # following the implementation of _mapreducedim! at base/reducedim.jl
    lsiz = Base.check_reducedims(R,A)
    for i in 1:max(ndims(R), ndims(means))
        if axes(means, i) != axes(R, i)
            throw(DimensionMismatch("dimension $i of `mean` should have indices $(axes(R, i)), but got $(axes(means, i))"))
        end
    end
    isempty(R) || fill!(R, zero(S))
    isempty(A) && return R

    if Base.has_fast_linear_indexing(A) && lsiz > 16 && !has_offset_axes(R, means)
        nslices = div(length(A), lsiz)
        ibase = first(LinearIndices(A))-1
        for i = 1:nslices
            @inbounds R[i] = centralize_sumabs2(A, means[i], ibase+1, ibase+lsiz)
            ibase += lsiz
        end
        return R
    end
    indsAt, indsRt = Base.safe_tail(axes(A)), Base.safe_tail(axes(R)) # handle d=1 manually
    keep, Idefault = Broadcast.shapeindexer(indsRt)
    if length(Base.axes1(R)) == 1
        i1 = first(Base.axes1(R))
        @inbounds for IA in CartesianIndices(indsAt)
            IR = Broadcast.newindex(IA, keep, Idefault)
            r = R[i1,IR]
            m = means[i1,IR]
            @simd for i in axes(A, 1)
                r += abs2(A[i,IA] - m)
            end
            R[i1,IR] = r
        end
    else
        @inbounds for IA in CartesianIndices(indsAt)
            IR = Broadcast.newindex(IA, keep, Idefault)
            @simd for i in axes(A, 1)
                R[i,IR] += abs2(A[i,IA] - means[i,IR])
            end
        end
    end
    return R
end

function varm!(R::AbstractArray{S}, A::AbstractArray, m::AbstractArray; corrected::Bool=true) where S
    if isempty(A)
        fill!(R, convert(S, NaN))
    else
        rn = div(length(A), length(R)) - Int(corrected)
        centralize_sumabs2!(R, A, m)
        R .= R .* (1 // rn)
    end
    return R
end

"""
    varm(itr, mean; dims, corrected::Bool=true)

Compute the sample variance of collection `itr`, with known mean(s) `mean`.

The algorithm returns an estimator of the generative distribution's variance
under the assumption that each entry of `itr` is a sample drawn from the same
unknown distribution, with the samples uncorrelated.
For arrays, this computation is equivalent to calculating
`sum(abs2.(itr .- mean(itr))) / (length(itr) - 1)`.
If `corrected` is `true`, then the sum is scaled with `n-1`,
whereas the sum is scaled with `n` if `corrected` is
`false` with `n` the number of elements in `itr`.

If `itr` is an `AbstractArray`, `dims` can be provided to compute the variance
over dimensions. In that case, `mean` must be an array with the same shape as
`mean(itr, dims=dims)` (additional trailing singleton dimensions are allowed).

!!! note
    If array contains `NaN` or [`missing`](@ref) values, the result is also
    `NaN` or `missing` (`missing` takes precedence if array contains both).
    Use the [`skipmissing`](@ref) function to omit `missing` entries and compute the
    variance of non-missing values.
"""
varm(A::AbstractArray, m::AbstractArray; corrected::Bool=true, dims=:) = _varm(A, m, corrected, dims)

_varm(A::AbstractArray{T}, m, corrected::Bool, region) where {T} =
    varm!(Base.reducedim_init(t -> abs2(t)/2, +, A, region), A, m; corrected=corrected)

varm(A::AbstractArray, m; corrected::Bool=true) = _varm(A, m, corrected, :)

function _varm(A::AbstractArray{T}, m, corrected::Bool, ::Colon) where T
    n = length(A)
    n == 0 && return oftype((abs2(zero(T)) + abs2(zero(T)))/2, NaN)
    return centralize_sumabs2(A, m) / (n - Int(corrected))
end


"""
    var(itr; corrected::Bool=true, mean=nothing[, dims])

Compute the sample variance of collection `itr`.

The algorithm returns an estimator of the generative distribution's variance
under the assumption that each entry of `itr` is a sample drawn from the same
unknown distribution, with the samples uncorrelated.
For arrays, this computation is equivalent to calculating
`sum(abs2.(itr .- mean(itr))) / (length(itr) - 1)`.
If `corrected` is `true`, then the sum is scaled with `n-1`,
whereas the sum is scaled with `n` if `corrected` is
`false` where `n` is the number of elements in `itr`.

If `itr` is an `AbstractArray`, `dims` can be provided to compute the variance
over dimensions.

A pre-computed `mean` may be provided. When `dims` is specified, `mean` must be
an array with the same shape as `mean(itr, dims=dims)` (additional trailing
singleton dimensions are allowed).

!!! note
    If array contains `NaN` or [`missing`](@ref) values, the result is also
    `NaN` or `missing` (`missing` takes precedence if array contains both).
    Use the [`skipmissing`](@ref) function to omit `missing` entries and compute the
    variance of non-missing values.
"""
var(A::AbstractArray; corrected::Bool=true, mean=nothing, dims=:) = _var(A, corrected, mean, dims)

function _var(A::AbstractArray, corrected::Bool, mean, dims)
  if mean === nothing
      mean = Statistics.mean(A, dims=dims)
  end
  return varm(A, mean; corrected=corrected, dims=dims)
end

function _var(A::AbstractArray, corrected::Bool, mean, ::Colon)
  if mean === nothing
      mean = Statistics.mean(A)
  end
  return real(varm(A, mean; corrected=corrected))
end

varm(iterable, m; corrected::Bool=true) = _var(iterable, corrected, m)

## variances over ranges

# For machine integers the closed form below multiplies in the type of the range,
# which may wrap, and rounds a first entry or a mean that no Float64 represents.
# Its answer stands unless it disagrees with one computed from the spacing.
# It needs a count of a built-in type, as others may lack `float`.
const _MachineRange{T<:Base.BitInteger,L<:Union{Base.BitInteger,BigInt}} = Union{
    Base.OneTo{T}, UnitRange{T}, StepRange{T,<:Base.BitInteger},
    StepRangeLen{T,<:Base.BitInteger,<:Base.BitInteger,L}}

# The variance about the true mean depends only on the spacing and the count.
_var(v::_MachineRange, corrected::Bool, ::Nothing, ::Colon) =
    _machine_varm(v, mean(v), corrected, false)
_varm(v::_MachineRange, m::Float64, corrected::Bool, ::Colon) =
    _machine_varm(v, m, corrected, true)
@inline function _varm(v::_MachineRange{<:Base.BitInteger,<:Base.BitInteger}, m::Base.BitInteger, corrected::Bool, ::Colon)
    # For a unit step, 16-bit endpoints of the subtraction give |f| < 2^16.
    # With at most 2^16 entries, every integer product in range_varm then
    # fits in 48 bits. Keep its rounding without computing a second answer.
    l = length(v)
    if v isa AbstractUnitRange{<:Signed} && m isa Int64 && l isa Int64 &&
            1 < l <= 65536 && -32768 <= first(v) < 32768 && -32768 <= m < 32768
        vv = range_varm(v, m)
        return corrected ? vv : vv * (l - 1) / l
    end
    return _machine_varm(v, m, corrected, true)
end

function _machine_varm(v::AbstractRange, m, corrected::Bool, given::Bool)
    l = length(v)
    (l == 1 || isempty(v)) && return _var(v, corrected, m)
    s = float(step(v))
    # The count itself may wrap, as for typemin(Int):typemax(Int).
    n = l > 0 ? float(l) : (float(last(v)) - float(first(v))) / s + 1
    other = abs2(s) * (n - 1) * (n + 1) / 12
    if given
        other += abs2(_offset(first(v), m) + s * ((n - 1) / 2))
    end
    other = corrected ? other * (n / (n - 1)) : other
    l > 0 || return other
    vv = range_varm(v, m)
    vv = corrected ? vv : vv * (l - 1) / l
    return !isfinite(m) || isapprox(vv, other; rtol=2.0^-40) ? vv : other
end

# Equal signs allow cancellation. Subtract the smaller from the larger
# before rounding, so even a difference near typemax(UInt128) fits.
function _offset(x::Base.BitInteger, m::Base.BitInteger)
    signbit(x) != signbit(m) && return Float64(x) - Float64(m)
    a, b = x % UInt128, m % UInt128
    return x < m ? -Float64(b - a) : Float64(a - b)
end

# x - m, with x taken in pieces that a Float64 represents
function _offset(x::Base.BitInteger, m::Float64)
    f = -m
    while !iszero(x)
        k = max(0, 8 * sizeof(x) - leading_zeros(unsigned(abs(x))) - precision(Float64))
        low = x & ((one(x) << k) - one(x))
        f += Float64(x - low)
        x = low
    end
    return f
end

# Specialize only the scalar reduction. With dims, the mean is an array
# and the ordinary array method must still apply.
function _varm(v::AbstractRange, m, corrected::Bool, ::Colon)
    l = length(v)
    l <= 1 && return _var(v, corrected, m)
    vv = if m === nothing
        s = step(v)
        abs2(s) * (l + 1) * l / 12
     else
         range_varm(v, m)
     end
    return corrected ? vv : vv * (l - 1) / l
end

function range_varm(v::AbstractRange, m)
    f  = first(v) - m
    s  = step(v)
    l  = length(v)
    return abs2(f) * l / (l - 1) + realXcY(f, s) * l + abs2(s) * l * (2 * l - 1) / 6
end

##### standard deviation #####

function sqrt!(A::AbstractArray)
    for i in eachindex(A)
        @inbounds A[i] = sqrt(A[i])
    end
    A
end

"""
    std(itr; corrected::Bool=true, mean=nothing[, dims])

Compute the sample standard deviation of collection `itr`.

The algorithm returns an estimator of the generative distribution's standard
deviation under the assumption that each entry of `itr` is a sample drawn from
the same unknown distribution, with the samples uncorrelated.
For arrays, this computation is equivalent to calculating
`sqrt.(sum(abs2.(itr .- mean(itr))) / (length(itr) - 1))`.
If `corrected` is `true`, then the sum is scaled with `n-1`,
whereas the sum is scaled with `n` if `corrected` is
`false` with `n` the number of elements in `itr`.

If `itr` is an `AbstractArray`, `dims` can be provided to compute the standard deviation
over dimensions.

A pre-computed `mean` may be provided. When `dims` is specified, `mean` must be
an array with the same shape as `mean(itr, dims=dims)` (additional trailing
singleton dimensions are allowed).

!!! note
    If array contains `NaN` or [`missing`](@ref) values, the result is also
    `NaN` or `missing` (`missing` takes precedence if array contains both).
    Use the [`skipmissing`](@ref) function to omit `missing` entries and compute the
    standard deviation of non-missing values.
"""
std(A::AbstractArray; corrected::Bool=true, mean=nothing, dims=:) = _std(A, corrected, mean, dims)

_std(A::AbstractArray, corrected::Bool, mean, dims) =
    sqrt.(var(A; corrected=corrected, mean=mean, dims=dims))

_std(A::AbstractArray, corrected::Bool, mean, ::Colon) =
    sqrt.(var(A; corrected=corrected, mean=mean))

_std(A::AbstractArray{<:AbstractFloat}, corrected::Bool, mean, dims) =
    sqrt!(var(A; corrected=corrected, mean=mean, dims=dims))

_std(A::AbstractArray{<:AbstractFloat}, corrected::Bool, mean, ::Colon) =
    sqrt.(var(A; corrected=corrected, mean=mean))

std(iterable; corrected::Bool=true, mean=nothing) =
    sqrt(var(iterable, corrected=corrected, mean=mean))

"""
    stdm(itr, mean; corrected::Bool=true[, dims])

Compute the sample standard deviation of collection `itr`, with known mean(s) `mean`.

The algorithm returns an estimator of the generative distribution's standard
deviation under the assumption that each entry of `itr` is a sample drawn from
the same unknown distribution, with the samples uncorrelated.
For arrays, this computation is equivalent to calculating
`sqrt.(sum(abs2.(itr .- mean(itr))) / (length(itr) - 1))`.
If `corrected` is `true`, then the sum is scaled with `n-1`,
whereas the sum is scaled with `n` if `corrected` is
`false` with `n` the number of elements in `itr`.

If `itr` is an `AbstractArray`, `dims` can be provided to compute the standard deviation
over dimensions. In that case, `mean` must be an array with the same shape as
`mean(itr, dims=dims)` (additional trailing singleton dimensions are allowed).

!!! note
    If array contains `NaN` or [`missing`](@ref) values, the result is also
    `NaN` or `missing` (`missing` takes precedence if array contains both).
    Use the [`skipmissing`](@ref) function to omit `missing` entries and compute the
    standard deviation of non-missing values.
"""
stdm(A::AbstractArray, m::AbstractArray; corrected::Bool=true, dims=:) =
    _std(A, corrected, m, dims)

stdm(iterable, m; corrected::Bool=true) =
    sqrt(var(iterable, corrected=corrected, mean=m))


###### covariance ######

# auxiliary functions

_conj(x::AbstractArray{<:Real}) = x
_conj(x::AbstractArray) = conj(x)

_getnobs(x::AbstractVector, vardim::Int) = length(x)
_getnobs(x::AbstractMatrix, vardim::Int) = size(x, vardim)

function _getnobs(x::AbstractVecOrMat, y::AbstractVecOrMat, vardim::Int)
    n = _getnobs(x, vardim)
    _getnobs(y, vardim) == n || throw(DimensionMismatch("dimensions of x and y mismatch"))
    return n
end

_vmean(x::AbstractVector, vardim::Int) = mean(x)
_vmean(x::AbstractMatrix, vardim::Int) = mean(x, dims=vardim)

# core functions

unscaled_covzm(x::AbstractVector{<:Number})    = sum(abs2, x)
unscaled_covzm(x::AbstractVector)              = sum(t -> t*t', x)
unscaled_covzm(x::AbstractMatrix, vardim::Int) = (vardim == 1 ? _conj(x'x) : x * x')

function unscaled_covzm(x::AbstractVector, y::AbstractVector)
    (isempty(x) || isempty(y)) &&
        throw(ArgumentError("covariance only defined for non-empty vectors"))
    return *(adjoint(y), x)
end
unscaled_covzm(x::AbstractVector, y::AbstractMatrix, vardim::Int) =
    (vardim == 1 ? *(transpose(x), _conj(y)) : *(transpose(x), transpose(_conj(y))))
unscaled_covzm(x::AbstractMatrix, y::AbstractVector, vardim::Int) =
    (c = vardim == 1 ? *(transpose(x), _conj(y)) :  x * _conj(y); reshape(c, length(c), 1))
unscaled_covzm(x::AbstractMatrix, y::AbstractMatrix, vardim::Int) =
    (vardim == 1 ? *(transpose(x), _conj(y)) : *(x, adjoint(y)))

# covzm (with centered data)

covzm(x::AbstractVector; corrected::Bool=true) = unscaled_covzm(x) / (length(x) - Int(corrected))
function covzm(x::AbstractMatrix, vardim::Int=1; corrected::Bool=true)
    C = unscaled_covzm(x, vardim)
    T = promote_type(typeof(first(C) / 1), eltype(C))
    A = convert(AbstractMatrix{T}, C)
    b = 1//(size(x, vardim) - corrected)
    A .= A .* b
    return A
end
covzm(x::AbstractVector, y::AbstractVector; corrected::Bool=true) =
    unscaled_covzm(x, y) / (length(x) - Int(corrected))
function covzm(x::AbstractVecOrMat, y::AbstractVecOrMat, vardim::Int=1; corrected::Bool=true)
    C = unscaled_covzm(x, y, vardim)
    T = promote_type(typeof(first(C) / 1), eltype(C))
    A = convert(AbstractArray{T}, C)
    b = 1//(_getnobs(x, y, vardim) - corrected)
    A .= A .* b
    return A
end

# covm (with provided mean)
## Use map(t -> t - xmean, x) instead of x .- xmean to allow for Vector{Vector}
## which can't be handled by broadcast
covm(x::AbstractVector, xmean; corrected::Bool=true) =
    covzm(map(t -> t - xmean, x); corrected=corrected)
covm(x::AbstractMatrix, xmean, vardim::Int=1; corrected::Bool=true) =
    covzm(x .- xmean, vardim; corrected=corrected)
covm(x::AbstractVector, xmean, y::AbstractVector, ymean; corrected::Bool=true) =
    covzm(map(t -> t - xmean, x), map(t -> t - ymean, y); corrected=corrected)
covm(x::AbstractVecOrMat, xmean, y::AbstractVecOrMat, ymean, vardim::Int=1; corrected::Bool=true) =
    covzm(x .- xmean, y .- ymean, vardim; corrected=corrected)

# cov (API)
"""
    cov(x::AbstractVector; corrected::Bool=true)

Compute the variance of the vector `x`. If `corrected` is `true` (the default) then the sum
is scaled with `n-1`, whereas the sum is scaled with `n` if `corrected` is `false` where `n = length(x)`.
"""
cov(x::AbstractVector; corrected::Bool=true) = covm(x, mean(x); corrected=corrected)

"""
    cov(X::AbstractMatrix; dims::Int=1, corrected::Bool=true)

Compute the covariance matrix of the matrix `X` along the dimension `dims`. If `corrected`
is `true` (the default) then the sum is scaled with `n-1`, whereas the sum is scaled with `n`
if `corrected` is `false` where `n = size(X, dims)`.
"""
cov(X::AbstractMatrix; dims::Int=1, corrected::Bool=true) =
    covm(X, _vmean(X, dims), dims; corrected=corrected)

"""
    cov(x::AbstractVector, y::AbstractVector; corrected::Bool=true)

Compute the covariance between the vectors `x` and `y`. If `corrected` is `true` (the
default), computes ``\\frac{1}{n-1}\\sum_{i=1}^n (x_i-\\bar x) (y_i-\\bar y)^*`` where
``*`` denotes the complex conjugate and `n = length(x) = length(y)`. If `corrected` is
`false`, computes ``\\frac{1}{n}\\sum_{i=1}^n (x_i-\\bar x) (y_i-\\bar y)^*``.
"""
function cov(x::AbstractVector, y::AbstractVector; corrected::Bool=true)
    if x === y
        cov(x; corrected=corrected)
    else
        covm(x, mean(x), y, mean(y); corrected=corrected)
    end
end

"""
    cov(X::AbstractVecOrMat, Y::AbstractVecOrMat; dims::Int=1, corrected::Bool=true)

Compute the covariance between the vectors or matrices `X` and `Y` along the dimension
`dims`. If `corrected` is `true` (the default) then the sum is scaled with `n-1`, whereas
the sum is scaled with `n` if `corrected` is `false` where `n = size(X, dims) = size(Y, dims)`.
"""
function cov(X::AbstractVecOrMat, Y::AbstractVecOrMat; dims::Int=1, corrected::Bool=true)
    if X === Y
        cov(X; dims=dims, corrected=corrected)
    else
        covm(X, _vmean(X, dims), Y, _vmean(Y, dims), dims; corrected=corrected)
    end
end

##### correlation #####

"""
    clampcor(x)

Clamp a real correlation to between -1 and 1, leaving complex correlations unchanged
"""
clampcor(x::Real) = clamp(x, -1, 1)
clampcor(x) = x

# cov2cor!

# the roots of variances don't fit into a matrix of fractions
_floatcov(C) = C
_floatcov(C::AbstractArray{<:Union{Rational,Complex{<:Rational}}}) = float(C)

function cov2cor!(C::AbstractMatrix{T}, xsd::AbstractArray=sqrt.(view(C, diagind(C)))) where T
    require_one_based_indexing(C, xsd)
    nx = length(xsd)
    size(C) == (nx, nx) || throw(DimensionMismatch("inconsistent dimensions"))
    for j = 1:nx
        for i = 1:j-1
            C[i,j] = adjoint(C[j,i])
        end
        C[j,j] = oneunit(T)
        for i = j+1:nx
            C[i,j] = clampcor(C[i,j] / (xsd[i] * xsd[j]))
        end
    end
    return C
end
function cov2cor!(C::AbstractMatrix, xsd, ysd::AbstractArray)
    require_one_based_indexing(C, ysd)
    nx, ny = size(C)
    length(ysd) == ny || throw(DimensionMismatch("inconsistent dimensions"))
    for (j, y) in enumerate(ysd)   # fixme (iter): here and in all `cov2cor!` we assume that `C` is efficiently indexed by integers
        for i in 1:nx
            C[i,j] = clampcor(C[i, j] / (xsd * y))
        end
    end
    return C
end
function cov2cor!(C::AbstractMatrix, xsd::AbstractArray, ysd)
    require_one_based_indexing(C, xsd)
    nx, ny = size(C)
    length(xsd) == nx || throw(DimensionMismatch("inconsistent dimensions"))
    for j in 1:ny
        for (i, x) in enumerate(xsd)
            C[i,j] = clampcor(C[i,j] / (x * ysd))
        end
    end
    return C
end
function cov2cor!(C::AbstractMatrix, xsd::AbstractArray, ysd::AbstractArray)
    require_one_based_indexing(C, xsd, ysd)
    nx, ny = size(C)
    (length(xsd) == nx && length(ysd) == ny) ||
        throw(DimensionMismatch("inconsistent dimensions"))
    for (i, x) in enumerate(xsd)
        for (j, y) in enumerate(ysd)
            C[i,j] = clampcor(C[i,j] / (x * y))
        end
    end
    return C
end

# corzm (non-exported, with centered data)

corzm(x::AbstractVector{T}) where {T} =
    T === Missing ? missing : one(float(nonmissingtype(T)))
function corzm(x::AbstractMatrix, vardim::Int=1)
    c = _floatcov(unscaled_covzm(x, vardim))
    return cov2cor!(c)
end
corzm(x::AbstractVector, y::AbstractMatrix, vardim::Int=1) =
    cov2cor!(_floatcov(unscaled_covzm(x, y, vardim)), sqrt(sum(abs2, x)), sqrt!(_floatcov(sum(abs2, y, dims=vardim))))
corzm(x::AbstractMatrix, y::AbstractVector, vardim::Int=1) =
    cov2cor!(_floatcov(unscaled_covzm(x, y, vardim)), sqrt!(_floatcov(sum(abs2, x, dims=vardim))), sqrt(sum(abs2, y)))
corzm(x::AbstractMatrix, y::AbstractMatrix, vardim::Int=1) =
    cov2cor!(_floatcov(unscaled_covzm(x, y, vardim)), sqrt!(_floatcov(sum(abs2, x, dims=vardim))),
             sqrt!(_floatcov(sum(abs2, y, dims=vardim))))

# corm

corm(x::AbstractVector{T}, xmean) where {T} =
    T === Missing ? missing : one(float(nonmissingtype(T)))
corm(x::AbstractMatrix, xmean, vardim::Int=1) = corzm(x .- xmean, vardim)
function corm(x::AbstractVector, mx, y::AbstractVector, my)
    r, ratio = _corm(x, mx, y, my)
    if ratio isa Base.IEEEFloat && ratio < floatmin(ratio)
        _builtin_numbers(x, mx) && _builtin_numbers(y, my) || return _corm_other(x, mx, y, my, r, ratio)
        iszero(ratio) && (all(==(mx), x) || all(==(my), y)) && return r
        s = _corm_far_apart(x, mx, y, my, r)
        # `r` stays unless it is off by more than the rounding of the less precise vector
        e = max(eps(typeof(abs(r))), eps(typeof(float(abs(one(x[1]))))), eps(typeof(float(abs(one(y[1]))))))
        return abs(s - r) <= 8e ? r : s
    end
    return r
end

# The correlation, and the ratio of the smaller sum of squares to the larger one. The
# rounding of this loop depends on the code around it, so anything else is kept out.
@noinline function _corm(x::AbstractVector, mx, y::AbstractVector, my)
    require_one_based_indexing(x, y)
    n = length(x)
    length(y) == n || throw(DimensionMismatch("inconsistent lengths"))
    n > 0 || throw(ArgumentError("correlation only defined for non-empty vectors"))

    @inbounds begin
        # Initialize the accumulators
        xx = zero(sqrt(abs2(one(x[1]))))
        yy = zero(sqrt(abs2(one(y[1]))))
        xy = zero(x[1] * y[1]')

        @simd for i in eachindex(x, y)
            xi = x[i] - mx
            yi = y[i] - my
            xx += abs2(xi)
            yy += abs2(yi)
            xy += xi * yi'
        end
    end
    ratio = min(xx, yy) / max(xx, yy)
    return clampcor(xy / max(xx, yy) / sqrt(ratio)), ratio
end

# The ratio of the sums of squares may underflow even though both norms are well
# within range. Then scale both vectors, since the smaller squares may be rounded, too.
# Otherwise the correlation is `r`.
@noinline function _corm_far_apart(x, mx, y, my, r)
    xx = zero(sqrt(abs2(one(x[1]))))
    yy = zero(sqrt(abs2(one(y[1]))))
    @inbounds for i in eachindex(x, y)
        xx += abs2(x[i] - mx)
        yy += abs2(y[i] - my)
    end
    if xx isa Base.IEEEFloat && yy isa Base.IEEEFloat && 1 < max(xx, yy) < Inf
        sx = maximum(v -> abs(v - mx), x)
        sy = maximum(v -> abs(v - my), y)
        if sx > floatmin(float(sx)) && sy > floatmin(float(sy))
            S = promote_type(typeof(float(sx)), typeof(float(sy)))
            u, w = (x .- mx) ./ S(sx), (y .- my) ./ S(sy)
            return first(_corm(u, zero(eltype(u)), w, zero(eltype(w))))
        end
    end
    return r
end

# The same for numbers of other types, which may lack `eps`, `float` or a division that
# scales them. This asks nothing of them that `_corm` doesn't. It needs sums of squares
# that are precise themselves, and returns `r` for others.
@noinline function _corm_other(x, mx, y, my, r, ratio)
    xx = zero(sqrt(abs2(one(x[1]))))
    yy = zero(sqrt(abs2(one(y[1]))))
    xy = zero(x[1] * y[1]')
    @inbounds for i in eachindex(x, y)
        xi = x[i] - mx
        yi = y[i] - my
        xx += abs2(xi)
        yy += abs2(yi)
        xy += xi * yi'
    end
    lo, hi = min(xx, yy), max(xx, yy)
    (lo isa Base.IEEEFloat && floatmin(lo) <= lo && hi < Inf) || return r
    s = clampcor(xy / sqrt(hi) / sqrt(lo))
    if r isa Union{Base.IEEEFloat,Complex{<:Base.IEEEFloat}}
        return abs(s - r) <= 8eps(typeof(abs(r))) ? r : s
    end
    # Only the rounding of the ratio sets `r` apart.
    return 32ratio >= floatmin(ratio) ? r : s
end

const _BuiltinInteger = Union{Bool,Base.BitInteger,BigInt}
const _BuiltinReal = Union{_BuiltinInteger,Base.IEEEFloat,BigFloat,Rational{<:_BuiltinInteger},AbstractIrrational}
const _BuiltinNumber = Union{_BuiltinReal,Complex{<:_BuiltinReal}}
_builtin_numbers(x, mx) =
    mx isa _BuiltinNumber && (eltype(x) <: _BuiltinNumber || all(v -> v isa _BuiltinNumber, x))

corm(x::AbstractVecOrMat, xmean, y::AbstractVecOrMat, ymean, vardim::Int=1) =
    corzm(x .- xmean, y .- ymean, vardim)

# cor
"""
    cor(x::AbstractVector)

Return the number one.
"""
cor(x::AbstractVector{T}) where {T} =
    T === Missing ? missing : one(float(nonmissingtype(T)))

"""
    cor(X::AbstractMatrix; dims::Int=1)

Compute the Pearson correlation matrix of the matrix `X` along the dimension `dims`.
"""
cor(X::AbstractMatrix; dims::Int=1) = corm(X, _vmean(X, dims), dims)

"""
    cor(x::AbstractVector, y::AbstractVector)

Compute the Pearson correlation between the vectors `x` and `y`.
"""
function cor(x::AbstractVector, y::AbstractVector)
    if x === y
        cor(x)
    else
        corm(x, mean(x), y, mean(y))
    end
end

"""
    cor(X::AbstractVecOrMat, Y::AbstractVecOrMat; dims=1)

Compute the Pearson correlation between the vectors or matrices `X` and `Y` along the dimension `dims`.
"""
function cor(x::AbstractVecOrMat, y::AbstractVecOrMat; dims::Int=1)
    if x === y
        cor(x; dims=dims)
    else
        corm(x, _vmean(x, dims), y, _vmean(y, dims), dims)
    end
end

##### median & quantiles #####

"""
    middle(x)

Compute the middle of a scalar value, which is equivalent to `x` itself, but of the type of `middle(x, x)` for consistency.
"""
middle(x::Union{Bool,Int8,Int16,Int32,Int64,Int128,UInt8,UInt16,UInt32,UInt64,UInt128}) = Float64(x)
# Specialized functions for number types allow for improved performance
middle(x::AbstractFloat) = x
middle(x::Number) = (x + zero(x)) / 1

"""
    middle(x, y)

Compute the middle of two numbers `x` and `y`, which is
equivalent in both value and type to computing their mean (`(x + y) / 2`).
"""
middle(x::Number, y::Number) = x/2 + y/2
# Halving first can round subnormals to zero or erase the low bits
# before large integers cancel. Split the operands only on overflow.
function middle(x::Base.IEEEFloat, y::Base.IEEEFloat)
    s = x + y
    return isfinite(s) ? s/2 : x/2 + y/2
end
function middle(x::Base.BitInteger, y::Base.BitInteger)
    # A signed and an unsigned operand can promote to unsigned. Subtract
    # or add in a type wide enough for both signs before conversion.
    if x isa Base.BitInteger64 && y isa Base.BitInteger64
        return (Int128(x) + Int128(y))/2
    end
    return _middle128(x, y)
end
# The sum of the operands can need 129 bits and a sign. Add or subtract the
# magnitudes, so that the exact sum is rounded once and nothing is allocated.
function _middle128(x::Base.BitInteger, y::Base.BitInteger)
    a, b = UInt128(Base.uabs(x)), UInt128(Base.uabs(y))
    if (x < 0) == (y < 0)
        s, carry = Base.add_with_overflow(a, b)
        # On a carry, halve the sum here; its lowest bit stays set if any
        # bit was dropped, which is all that rounding needs to know.
        m = carry ? Float64((s >> 1) | (s & 1) | (one(s) << 127)) : Float64(s)/2
        return x < 0 ? -m : m
    end
    a == b && return 0.0
    m = Float64(a > b ? a - b : b - a)/2
    return (a > b ? x < 0 : y < 0) ? -m : m
end
function middle(x::T, y::T) where {T<:Base.BitInteger}
    T <: Base.BitInteger32 && return (Int64(x) + Int64(y))/2
    s, overflow = Base.add_with_overflow(x, y)
    return overflow ? _middle_overflow(s) : s/2
end

function _middle_overflow(s::T) where {T<:Base.BitInteger}
    # The exact sum differs from s by ±2^n for an n-bit integer.
    # After halving, that changes just the top bit, even for signed s.
    half = (s >> 1) ⊻ (one(T) << (8sizeof(T) - 1))
    # Here n ≥ 64, so Float64 discards the low bit. Keep it set if
    # either of the sum's two low bits is set to break rounding ties.
    return Float64(half | (s & one(T)))
end

"""
    middle(a::AbstractArray)

Compute the middle of an array `a`, which consists of finding its
extrema and then computing their mean.

```jldoctest
julia> using Statistics

julia> middle(1:10)
5.5

julia> a = [1,2,3.6,10.9]
4-element Vector{Float64}:
  1.0
  2.0
  3.6
 10.9

julia> middle(a)
5.95
```
"""
middle(a::AbstractArray) = ((v1, v2) = extrema(a); middle(v1, v2))

function middle(a::AbstractRange)
    isempty(a) && throw(ArgumentError("middle of an empty range is undefined."))
    return middle(first(a), last(a))
end

"""
    median!(v)

Like [`median`](@ref), but may overwrite the input vector.
"""
function median!(v::AbstractVector)
    isempty(v) && throw(ArgumentError("median of an empty array is undefined, $(repr(v))"))
    eltype(v)>:Missing && any(ismissing, v) && return missing
    nanix = findfirst(x -> x isa Number && isnan(x), v)
    isnothing(nanix) || return v[nanix]
    inds = axes(v, 1)
    n = length(inds)
    mid = first(inds) + div(n - 1, 2)
    if isodd(n)
        return middle(partialsort!(v,mid))
    else
        m = partialsort!(v, mid:mid+1)
        return middle(m[1], m[2])
    end
end
median!(v::AbstractArray) = median!(vec(v))

"""
    median(itr)

Compute the median of all elements in a collection.
For an even number of elements no exact median element exists, so the result is
equivalent to calculating mean of two median elements.

!!! note
    If `itr` contains `NaN` or [`missing`](@ref) values, the result is also
    `NaN` or `missing` (`missing` takes precedence if `itr` contains both).
    Use the [`skipmissing`](@ref) function to omit `missing` entries and compute the
    median of non-missing values.

# Examples
```jldoctest
julia> using Statistics

julia> median([1, 2, 3])
2.0

julia> median([1, 2, 3, 4])
2.5

julia> median([1, 2, missing, 4])
missing

julia> median(skipmissing([1, 2, missing, 4]))
2.0
```
"""
median(itr) = median!(collect(itr))

"""
    median(A::AbstractArray; dims)

Compute the median of an array along the given dimensions.

# Examples
```jldoctest
julia> using Statistics

julia> median([1 2; 3 4], dims=1)
1×2 Matrix{Float64}:
 2.0  3.0
```
"""
median(v::AbstractArray; dims=:) = _median(v, dims)

_median(v::AbstractArray, dims) = mapslices(_median_slice!, v, dims = dims)
# `mapslices` copies each slice. That of a range or of a view of one can't be written.
_median_slice!(v::Array) = median!(v)
_median_slice!(v::AbstractArray) = median!(Base.copymutable(v))

_median(v::AbstractArray{T}, ::Colon) where {T} = median!(copyto!(Array{T,1}(undef, length(v)), v))

median(r::AbstractRange{<:Real}) = mean(r)

"""
    median(f, v)

Apply the function `f` to each element of collection `v`
and then compute the median.

```jldoctest
julia> using Statistics

julia> median(√, [1, 3, 2])
1.4142135623730951

julia> median([√1, √3, √2])
1.4142135623730951
```
"""
median(f::Function, v) = median!(f.(v))

"""
    quantile!([q::AbstractArray, ] v::AbstractVector, p; sorted=false, alpha::Real=1.0, beta::Real=alpha)

Compute the quantile(s) of a vector `v` at a specified probability or vector or tuple of
probabilities `p` on the interval [0,1]. If `p` is a vector, an optional
output array `q` may also be specified. (If not provided, a new output array is created.)
The keyword argument `sorted` indicates whether `v` can be assumed to be sorted; if
`false` (the default), then the elements of `v` will be partially sorted in-place.

Samples quantile are defined by `Q(p) = (1-γ)*x[j] + γ*x[j+1]`,
where `x[j]` is the j-th order statistic of `v`, `j = floor(n*p + m)`,
`m = alpha + p*(1 - alpha - beta)` and `γ = n*p + m - j`.

By default (`alpha = beta = 1`), quantiles are computed via linear interpolation between the points
`((k-1)/(n-1), x[k])`, for `k = 1:n` where `n = length(v)`. This corresponds to Definition 7
of Hyndman and Fan (1996), and is the same as the R and NumPy default.

The keyword arguments `alpha` and `beta` correspond to the same parameters in Hyndman and Fan,
setting them to different values allows to calculate quantiles with any of the methods 4-9
defined in this paper:
- Def. 4: `alpha=0`, `beta=1`
- Def. 5: `alpha=0.5`, `beta=0.5` (MATLAB default)
- Def. 6: `alpha=0`, `beta=0` (Excel `PERCENTILE.EXC`, Python default, Stata `altdef`)
- Def. 7: `alpha=1`, `beta=1` (Julia, R and NumPy default, Excel `PERCENTILE` and `PERCENTILE.INC`, Python `'inclusive'`)
- Def. 8: `alpha=1/3`, `beta=1/3`
- Def. 9: `alpha=3/8`, `beta=3/8`

!!! note
    An `ArgumentError` is thrown if `v` contains `NaN` or [`missing`](@ref) values.

# References
- Hyndman, R.J and Fan, Y. (1996) "Sample Quantiles in Statistical Packages",
  *The American Statistician*, Vol. 50, No. 4, pp. 361-365

- [Quantile on Wikipedia](https://en.wikipedia.org/wiki/Quantile) details the different quantile definitions

# Examples
```jldoctest
julia> using Statistics

julia> x = [3, 2, 1];

julia> quantile!(x, 0.5)
2.0

julia> x
3-element Vector{Int64}:
 1
 2
 3

julia> y = zeros(3);

julia> quantile!(y, x, [0.1, 0.5, 0.9]) === y
true

julia> y
3-element Vector{Float64}:
 1.2
 2.0
 2.8
```
"""
function quantile!(q::AbstractArray, v::AbstractVector, p::AbstractArray;
                   sorted::Bool=false, alpha::Real=1.0, beta::Real=alpha)
    require_one_based_indexing(q, v, p)
    if size(p) != size(q)
        throw(DimensionMismatch("size of p, $(size(p)), must equal size of q, $(size(q))"))
    end
    isempty(q) && return q

    minp, maxp = extrema(p)
    _quantilesort!(v, sorted, minp, maxp)

    for (i, j) in zip(eachindex(p), eachindex(q))
        @inbounds q[j] = _quantile(v,p[i], alpha=alpha, beta=beta)
    end
    return q
end

function quantile!(v::AbstractVector, p::Union{AbstractArray, Tuple{Vararg{Real}}};
                   sorted::Bool=false, alpha::Real=1., beta::Real=alpha)
    if !isempty(p)
        minp, maxp = extrema(p)
        _quantilesort!(v, sorted, minp, maxp)
    end
    return map(x->_quantile(v, x, alpha=alpha, beta=beta), p)
end
quantile!(a::AbstractArray, p::Union{AbstractArray,Tuple{Vararg{Real}}};
          sorted::Bool=false, alpha::Real=1.0, beta::Real=alpha) =
    quantile!(vec(a), p, sorted=sorted, alpha=alpha, beta=beta)

quantile!(q::AbstractArray, a::AbstractArray, p::Union{AbstractArray,Tuple{Vararg{Real}}};
          sorted::Bool=false, alpha::Real=1.0, beta::Real=alpha) =
    quantile!(q, vec(a), p, sorted=sorted, alpha=alpha, beta=beta)

quantile!(v::AbstractVector, p::Real; sorted::Bool=false, alpha::Real=1.0, beta::Real=alpha) =
    _quantile(_quantilesort!(v, sorted, p, p), p, alpha=alpha, beta=beta)

# Both the partial sort and the lookup need to distinguish adjacent ranks.
# Float16 and Float32 lose that ability above 2^11 and 2^24 respectively.
_quantileprob(p::Real) = p
_quantileprob(p::Union{Float16, Float32}) = Float64(p)

# Function to perform partial sort of v for quantiles in given range
function _quantilesort!(v::AbstractVector, sorted::Bool, minp::Real, maxp::Real)
    length(v) == 0 && throw(ArgumentError("empty data vector"))
    require_one_based_indexing(v)

    if !sorted
        lv = length(v)
        lo = floor(Int, _quantileprob(minp) * lv)
        hi = ceil(Int, 1 + _quantileprob(maxp) * lv)

        # only need to perform partial sort
        sort!(v, 1, lv, Base.Sort.PartialQuickSort(lo:hi), Base.Sort.Forward)
    end
    if (sorted && (ismissing(v[end]) || (v[end] isa Number && isnan(v[end])))) ||
        any(x -> ismissing(x) || (x isa Number && isnan(x)), v)
        throw(ArgumentError("quantiles are undefined in presence of NaNs or missing values"))
    end
    return v
end

# Core quantile lookup function: assumes `v` sorted
@inline function _quantile(v::AbstractVector, p::Real; alpha::Real=1.0, beta::Real=alpha)
    0 <= p <= 1 || throw(ArgumentError("input probability out of [0,1] range"))
    0 <= alpha <= 1 || throw(ArgumentError("alpha parameter out of [0,1] range"))
    0 <= beta <= 1 || throw(ArgumentError("beta parameter out of [0,1] range"))
    require_one_based_indexing(v)

    n = length(v)

    n > 0 || throw(ArgumentError("quantile is undefined for a length-0 data vector"))

    m = alpha + p * (one(alpha) - alpha - beta)
    # For integer probabilities the rank clips to the same endpoint
    # with any offset in [0,1]. A fractional one cannot convert to an integer.
    if p isa _BuiltinInteger && m isa Union{Base.IEEEFloat,BigFloat,Rational{<:_BuiltinInteger}} && !isinteger(m)
        m = one(p) - p
    end
    if p isa Union{Float16,Float32} && alpha isa _BuiltinReal && beta isa _BuiltinReal
        prob = Float64(p)
        return _quantile_narrow(v, p, m, Float64(alpha + prob * (one(alpha) - alpha - beta)))
    elseif p isa Rational{<:_BuiltinInteger} && m isa Union{Base.IEEEFloat,BigFloat} && 1 <= alpha && 1 <= beta
        return _quantile_rounded(_quantile_rational(v, p, m), v, p, 1, 1)
    elseif p isa Rational && !(alpha isa _BuiltinReal && beta isa _BuiltinReal)
        return _quantile_interp(v, _quantile_rank(n, p, oftype(p, m))...)
    end
    # The use of oftype supresses the promotion caused by alpha and beta
    return _quantile_rounded(_quantile_interp(v, _quantile_rank(n, p, oftype(p, m))...), v, p, alpha, beta)
end

# With a fraction as `p`, each weight and product is rounded, and so is their sum.
# Round only once, so that no answer depends on how a fraction becomes a float.
_quantile_rounded(value, v, p, alpha, beta) = value
function _quantile_rounded(value::Base.IEEEFloat, v, p::Rational{<:_BuiltinInteger}, alpha::_BuiltinReal, beta::_BuiltinReal)
    (alpha isa AbstractIrrational || beta isa AbstractIrrational) && return value
    q, l, r = Rational{BigInt}(p), Rational{BigInt}(alpha), Rational{BigInt}(beta)
    j, γ = _quantile_rank(length(v), q, l + q * (1 - l - r))
    a, b = _quantile_neighbors(v, j)
    a isa _BuiltinReal && b isa _BuiltinReal && isfinite(a) && isfinite(b) || return value
    # An irrational number is no fraction
    (a isa AbstractIrrational || b isa AbstractIrrational) && return value
    x = Rational{BigInt}(a)
    rounded = oftype(value, x + γ * (Rational{BigInt}(b) - x))
    return value == rounded ? value : rounded
end

@inline function _quantile_rank(n, p, m)
    # Using fma here avoids some rounding errors when aleph is an integer
    aleph = fma(n, p, m)
    j = clamp(trunc(Int, aleph), 1, n - 1)
    γ = clamp(aleph - j, 0, 1)
    return j, γ
end

# The same with `m = 1 - p`, where `n*p + m = 1 + (n-1)*p`. The numerator of that can
# overflow, but the weight has no larger denominator than `p`.
function _quantile_rank(n, p::Rational{T}) where {T<:_BuiltinInteger}
    k, r = divrem(widemul(n - 1, numerator(p)), denominator(p))
    j = clamp(Int(k) + 1, 1, n - 1)
    R = Rational{promote_type(Int, T)}
    return j, k < j ? R(T(r)//denominator(p)) : one(R)
end

_quantile_neighbors(v, j) = length(v) == 1 ? (v[1], v[1]) : (v[j], v[j + 1])

@inline function _quantile_interp(v, j, γ, weight=identity)
    a, b = _quantile_neighbors(v, j)
    # When a ≉ b, b-a may overflow
    # When a ≈ b, (1-γ)*a + γ*b may not be increasing with γ due to rounding
    if isfinite(a) && isfinite(b)
        if !(a isa Number) || !(b isa Number) || a ≈ b
            return a + weight(γ)*(b-a)
        end
        return weight(1-γ)*a + weight(γ)*b
    end
    value = weight(1-γ)*a + weight(γ)*b
    # At an interpolation point, avoid multiplying an infinity by zero.
    return iszero(γ) ? oftype(value, weight(one(γ))*a) : isone(γ) ? oftype(value, weight(γ)*b) : value
end

# Float16 and Float32 can't tell adjacent ranks apart above 2^11 and 2^24, and round
# the weights. Compute in Float64 as well, and correct the answer only if it is off.
function _quantile_narrow(v, p, m, m64)
    n = length(v)
    j64, γ64 = _quantile_rank(n, Float64(p), m64)
    j, γ = isfinite(fma(n, p, oftype(p, m))) ? _quantile_rank(n, p, oftype(p, m)) : (j64, oftype(p, γ64))
    a, b = _quantile_neighbors(v, j64)
    if a isa _BuiltinReal && b isa _BuiltinReal
        value, other = _quantile_interp(v, j, γ), _quantile_interp(v, j64, γ64)
        _quantile_agrees(value, other, v, j64, γ64) && return value
        return convert(promote_type(typeof(p), typeof(a), typeof(b)), other)
    end
    # Custom observations may only support weights of the original type.
    # Form both weights before narrowing so that 1-γ keeps its precision.
    j == j64 && γ == oftype(p, γ64) && return _quantile_interp(v, j, γ)
    return _quantile_interp(v, j64, γ64, typeof(p))
end

# With the floating-point defaults, `m` is rounded. Then the rank can overflow or fall
# just short of an integer, and an answer that is a fraction isn't exact.
function _quantile_rational(v, p, m)
    n = length(v)
    j, γ = _quantile_rank(n, p)
    a, b = _quantile_neighbors(v, j)
    if a isa _BuiltinReal && b isa _BuiltinReal
        other = _unless_inexact(() -> _quantile_interp(v, j, γ))
        # The rounded weights can fit where the exact ones don't
        isnothing(other) && return _quantile_interp(v, _quantile_rank(n, p, oftype(p, m))...)
        # At an interpolation point it is an observation, so exact
        (iszero(γ) || isone(γ)) && isfinite(other) && return other
        nonmissingtype(eltype(v)) <: Union{_BuiltinInteger,Rational} && return other
        value = _unless_inexact(() -> _quantile_interp(v, _quantile_rank(n, p, oftype(p, m))...))
        return !isnothing(value) && _quantile_agrees(value, other, v, j, γ) ? value : other
    elseif a isa Number && b isa Number
        rank = _unless_inexact(() -> _quantile_rank(n, p, oftype(p, m)))
        isnothing(rank) || return _quantile_interp(v, rank...)
    end
    return _quantile_interp(v, j, γ)
end

function _unless_inexact(f)
    try
        return f()
    catch e
        e isa Union{InexactError,OverflowError} || rethrow()
        return nothing
    end
end

# Whether `value` can be the rounded answer for `j` and `γ`, which is `other` before rounding
function _quantile_agrees(value, other, v, j, γ)
    isfinite(value) || return false
    isnan(other) && return true
    # The difference of two fractions can overflow.
    value isa AbstractFloat || other isa AbstractFloat || return value == other
    error = value isa AbstractFloat ? eps(value)/2 : zero(other)
    if other isa AbstractFloat
        # What the weights, the products and the sum of `other` can lose
        T = typeof(other)
        a, b = map(T, _quantile_neighbors(v, j)) # an integer or a fraction could overflow below
        error += 2eps(T) * (abs((1-γ)*a) + abs(γ*b))
        if γ isa AbstractFloat
            error += eps(one(γ)) * length(v) * (abs(a/2) + abs(b/2))
        end
        error = max(error, 2nextfloat(zero(T)))
    end
    return abs(value - other) <= error < Inf
end

"""
    quantile(itr, p; sorted=false, alpha::Real=1.0, beta::Real=alpha)

Compute the quantile(s) of a collection `itr` at a specified probability or vector or tuple of
probabilities `p` on the interval [0,1]. The keyword argument `sorted` indicates whether
`itr` can be assumed to be sorted.

Samples quantile are defined by `Q(p) = (1-γ)*x[j] + γ*x[j+1]`,
where `x[j]` is the j-th order statistic of `itr`, `j = floor(n*p + m)`,
`m = alpha + p*(1 - alpha - beta)` and `γ = n*p + m - j`.

By default (`alpha = beta = 1`), quantiles are computed via linear interpolation between the points
`((k-1)/(n-1), x[k])`, for `k = 1:n` where `n = length(itr)`. This corresponds to Definition 7
of Hyndman and Fan (1996), and is the same as the R and NumPy default.

The keyword arguments `alpha` and `beta` correspond to the same parameters in Hyndman and Fan,
setting them to different values allows to calculate quantiles with any of the methods 4-9
defined in this paper:
- Def. 4: `alpha=0`, `beta=1`
- Def. 5: `alpha=0.5`, `beta=0.5` (MATLAB default)
- Def. 6: `alpha=0`, `beta=0` (Excel `PERCENTILE.EXC`, Python default, Stata `altdef`)
- Def. 7: `alpha=1`, `beta=1` (Julia, R and NumPy default, Excel `PERCENTILE` and `PERCENTILE.INC`, Python `'inclusive'`)
- Def. 8: `alpha=1/3`, `beta=1/3`
- Def. 9: `alpha=3/8`, `beta=3/8`

!!! note
    An `ArgumentError` is thrown if `v` contains `NaN` or [`missing`](@ref) values.
    Use the [`skipmissing`](@ref) function to omit `missing` entries and compute the
    quantiles of non-missing values.

# References
- Hyndman, R.J and Fan, Y. (1996) "Sample Quantiles in Statistical Packages",
  *The American Statistician*, Vol. 50, No. 4, pp. 361-365

- [Quantile on Wikipedia](https://en.wikipedia.org/wiki/Quantile) details the different quantile definitions

# Examples
```jldoctest
julia> using Statistics

julia> quantile(0:20, 0.5)
10.0

julia> quantile(0:20, [0.1, 0.5, 0.9])
3-element Vector{Float64}:
  2.0
 10.0
 18.0

julia> quantile(skipmissing([1, 10, missing]), 0.5)
5.5
```
"""
quantile(itr, p; sorted::Bool=false, alpha::Real=1.0, beta::Real=alpha) =
    quantile!(collect(itr), p, sorted=sorted, alpha=alpha, beta=beta)


"""
    quantile(f, v)

Apply the function `f` to each element of collection `v`
and then compute the quantile(s) at a specified probability
or vector or tuple of probabilities `p` on the interval [0,1].

```jldoctest
julia> using Statistics

julia> quantile(√, [1, 3, 2], 0.3)
1.248528137423857

julia> quantile([√1, √3, √2], 0.3)
1.248528137423857

julia> quantile(√, [1, 3, 2], (0.3, 0.4, 0.5))
(1.248528137423857, 1.3313708498984762, 1.4142135623730951)

julia> quantile(.√[1, 3, 2], (0.3, 0.4, 0.5))
(1.248528137423857, 1.3313708498984762, 1.4142135623730951)
```
"""
quantile(f::Function, v, p; sorted::Bool=false, alpha::Real=1.0, beta::Real=alpha) =
    quantile!(f.(v), p; sorted=sorted, alpha=alpha, beta=beta)

quantile(v::AbstractVector, p; sorted::Bool=false, alpha::Real=1.0, beta::Real=alpha) =
    quantile!(sorted ? v : Base.copymutable(v), p; sorted=sorted, alpha=alpha, beta=beta)

end # module

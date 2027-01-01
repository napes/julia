# This file is a part of Julia. License is MIT: https://julialang.org/license

(:)(a::Real, b::Real) = (:)(promote(a, b)...)

(:)(start::T, stop::T) where {T<:Real} = UnitRange{T}(start, stop)

(:)(start::T, stop::T) where {T} = (:)(start, oftype(stop >= start ? stop - start : start - stop, 1), stop)

# promote start and stop, leaving step alone
(:)(start::A, step, stop::C) where {A<:Real, C<:Real} =
    (:)(convert(promote_type(A, C), start), step, convert(promote_type(A, C), stop))

# AbstractFloat specializations
(:)(a::T, b::T) where {T<:AbstractFloat} = (:)(a, T(1), b)

(:)(a::T, b::AbstractFloat, c::T) where {T<:Real} = (:)(promote(a, b, c)...)
(:)(a::T, b::AbstractFloat, c::T) where {T<:AbstractFloat} = (:)(promote(a, b, c)...)
(:)(a::T, b::Real, c::T) where {T<:AbstractFloat} = (:)(promote(a, b, c)...)

(:)(start::T, step::T, stop::T) where {T<:AbstractFloat} =
    _colon(OrderStyle(T), ArithmeticStyle(T), start, step, stop)
(:)(start::T, step::T, stop::T) where {T<:Real} =
    _colon(OrderStyle(T), ArithmeticStyle(T), start, step, stop)
_colon(::Ordered, ::Any, start::T, step, stop::T) where {T} = StepRange(start, step, stop)
# for T<:Union{Float16,Float32,Float64} see twiceprecision.jl
_colon(::Ordered, ::ArithmeticRounds, start::T, step, stop::T) where {T} =
    StepRangeLen(start, step, _colon_length(start, step, stop))
_colon(::Any, ::Any, start::T, step, stop::T) where {T} =
    StepRangeLen(start, step, _colon_length(start, step, stop))
function _colon_length(start, step, stop)
    # Use a zero distance for empty ranges. Even start - start can be NaN.
    # Keep the same division and conversion to preserve the length type.
    z = zero(step)
    empty = _isemptyrange(start, step, stop, z)
    distance = empty ? z - z : stop - start
    len = convert(Integer, fld(distance, step)) + 1
    return empty ? zero(len) : len
end

const _RangeWrappingInteger = Union{
    Int8, UInt8, Int16, UInt16, Int32, UInt32, Int64, UInt64, Int128, UInt128}

_range_wrapping_add(x::_RangeWrappingInteger, y::_RangeWrappingInteger) = x +% y
_range_wrapping_add(x, y) = x + y
_range_wrapping_sub(x::_RangeWrappingInteger, y::_RangeWrappingInteger) = x -% y
_range_wrapping_sub(x, y) = x - y
_range_wrapping_mul(x::_RangeWrappingInteger, y::_RangeWrappingInteger) = x *% y
_range_wrapping_mul(x, y) = x * y
# The absolute value of `x - y`. For integers of a fixed size, it always fits in the unsigned type
# of that size, but `x - y` can overflow, or be negative if they are unsigned.
_range_distance(x::T, y::T) where {T<:_RangeWrappingInteger} =
    x < y ? unsigned(y) -% unsigned(x) : unsigned(x) -% unsigned(y)

"""
    (:)(start, [step], stop)

Range operator. `a:b` constructs a range from `a` to `b` with a step size
equal to +1, which produces:

* a [`UnitRange`](@ref) when `a` and `b` are integers, or
* a [`StepRange`](@ref) when `a` and `b` are characters, or
* a [`StepRangeLen`](@ref) when `a` and/or `b` are floating-point.

`a:s:b` is similar but uses a step size of `s` (a [`StepRange`](@ref) or
[`StepRangeLen`](@ref)). See also [`range`](@ref) for more control.

To create a descending range, use `reverse(a:b)` or a negative step size, e.g. `b:-1:a`.
Otherwise, when `b < a`, an empty range will be constructed and normalized to `a:a-1`.

The operator `:` is also used in indexing to select whole dimensions, e.g. in `A[:, 1]`.

`:` is also used to [`quote`](@ref) code, e.g. `:(x + y) isa Expr` and `:x isa Symbol`.
Since `:2 isa Int`, it does *not* create a range in indexing: `v[:2] == v[2] != v[begin:2]`.
"""
(:)(::Any, ::Any, ::Any)

(:)(start::T, step, stop::T) where {T} = _colon(start, step, stop)
(:)(start::T, step, stop::T) where {T<:Real} = _colon(start, step, stop)
# without the second method above, the first method above is ambiguous with
# (:)(start::A, step, stop::C) where {A<:Real,C<:Real}
function _colon(start::T, step, stop::T) where T
    T′ = typeof(start+zero(step))
    StepRange(convert(T′,start), step, convert(T′,stop))
end

"""
    range(start, stop, length)
    range(start, stop; length, step)
    range(start; length, stop, step)
    range(;start, length, stop, step)

Construct a specialized array with evenly spaced elements and optimized storage (an [`AbstractRange`](@ref)) from the arguments.
Mathematically a range is uniquely determined by any three of `start`, `step`, `stop` and `length`.
Valid invocations of range are:
* Call `range` with any three of `start`, `step`, `stop`, `length`.
* Call `range` with two of `start`, `stop`, `length`. In this case `step` will be assumed
  to be positive one. If both arguments are Integers, a [`UnitRange`](@ref) will be returned.
* Call `range` with one of `stop` or `length`. `start` and `step` will be assumed to be positive one.

To construct a descending range, specify a negative step size, e.g. `range(5, 1; step = -1)` => [5,4,3,2,1]. Otherwise,
a `stop` value less than the `start` value, with the default `step` of `+1`, constructs an empty range. Empty ranges
are normalized such that the `stop` is one less than the `start`, e.g. `range(5, 1) == 5:4`.
If a zero length would put the other endpoint outside the signed integer type,
the given endpoint moves one unit inward when necessary to represent an empty range.

See Extended Help for additional details on the returned type.
See also [`logrange`](@ref) for logarithmically spaced points.

# Examples
```jldoctest
julia> range(1, length=100)
1:100

julia> range(1, stop=100)
1:100

julia> range(1, step=5, length=100)
1:5:496

julia> range(1, step=5, stop=100)
1:5:96

julia> range(1, 10, length=101)
1.0:0.09:10.0

julia> range(1, 100, step=5)
1:5:96

julia> range(stop=10, length=5)
6:10

julia> range(stop=10, step=1, length=5)
6:1:10

julia> range(start=1, step=1, stop=10)
1:1:10

julia> range(; length = 10)
Base.OneTo(10)

julia> range(; stop = 6)
Base.OneTo(6)

julia> range(; stop = 6.5)
1.0:1.0:6.0
```
If `length` is not specified and `stop - start` is not an integer multiple of `step`, a range that ends before `stop` will be produced.
```jldoctest
julia> range(1, 3.5, step=2)
1.0:2.0:3.0
```

Special care is taken to ensure intermediate values are computed rationally.
To avoid this induced overhead, see the [`LinRange`](@ref) constructor.

!!! compat "Julia 1.1"
    `stop` as a positional argument requires at least Julia 1.1.

!!! compat "Julia 1.7"
    The versions without keyword arguments and `start` as a keyword argument
    require at least Julia 1.7.

!!! compat "Julia 1.8"
    The versions with `stop` as a sole keyword argument,
    or `length` as a sole keyword argument require at least Julia 1.8.


# Extended Help

`range` will produce a `Base.OneTo` when the arguments are Integers and
* Only `length` is provided
* Only `stop` is provided

`range` will produce a `UnitRange` when the arguments are Integers and
* Only `start`  and `stop` are provided
* Only `length` and `stop` are provided

A `UnitRange` is not produced if `step` is provided even if specified as one.
"""
function range end

range(start; stop=nothing, length::Union{Integer,Nothing}=nothing, step=nothing) =
    _range(start, step, stop, length)
range(start, stop; length::Union{Integer,Nothing}=nothing, step=nothing) = _range(start, step, stop, length)
range(start, stop, length::Integer) = _range(start, nothing, stop, length)

range(;start=nothing, stop=nothing, length::Union{Integer, Nothing}=nothing, step=nothing) =
    _range(start, step, stop, length)

_range(start::Nothing, step::Nothing, stop::Nothing, len::Nothing) = range_error(start, step, stop, len)
_range(start::Nothing, step::Nothing, stop::Nothing, len::Any    ) = range_length(len)
_range(start::Nothing, step::Nothing, stop::Any    , len::Nothing) = range_stop(stop)
_range(start::Nothing, step::Nothing, stop::Any    , len::Any    ) = range_stop_length(stop, len)
_range(start::Nothing, step::Any    , stop::Nothing, len::Nothing) = range_error(start, step, stop, len)
_range(start::Nothing, step::Any    , stop::Nothing, len::Any    ) = range_error(start, step, stop, len)
_range(start::Nothing, step::Any    , stop::Any    , len::Nothing) = range_error(start, step, stop, len)
_range(start::Nothing, step::Any    , stop::Any    , len::Any    ) = range_step_stop_length(step, stop, len)
_range(start::Any    , step::Nothing, stop::Nothing, len::Nothing) = range_error(start, step, stop, len)
_range(start::Any    , step::Nothing, stop::Nothing, len::Any    ) = range_start_length(start, len)
_range(start::Any    , step::Nothing, stop::Any    , len::Nothing) = range_start_stop(start, stop)
_range(start::Any    , step::Nothing, stop::Any    , len::Any    ) = range_start_stop_length(start, stop, len)
_range(start::Any    , step::Any    , stop::Nothing, len::Nothing) = range_error(start, step, stop, len)
_range(start::Any    , step::Any    , stop::Nothing, len::Any    ) = range_start_step_length(start, step, len)
_range(start::Any    , step::Any    , stop::Any    , len::Nothing) = range_start_step_stop(start, step, stop)
_range(start::Any    , step::Any    , stop::Any    , len::Any    ) = range_error(start, step, stop, len)

# Length as the only argument
range_length(len::Integer) = OneTo(len)

# Stop as the only argument
range_stop(stop) = range_start_stop(oftype(stop, 1), stop)
range_stop(stop::Integer) = range_length(stop)

# The distance between two signed endpoints can need every bit, e.g.
# Int8(-128):Int8(127):Int8(126). Check the unsigned span against the
# distance to the limit, so only an impossible endpoint is rejected.
function _counted_step_endpoint(anchor::T, step::T, len::T, fromstop) where {T<:Signed}
    @inline
    descending = (step < 0) != fromstop
    limit = ifelse(descending, anchor -% typemin(T), typemax(T) -% anchor)
    span, overflow = mul_with_overflow(uabs(step), unsigned(len -% one(T)))
    (overflow | (span > unsigned(limit))) &&
        throw(OverflowError("range endpoint is not representable"))
    return ifelse(descending, anchor -% signed(span), anchor +% signed(span))
end

# An empty signed range needs endpoints one unit apart. At a type limit
# we may have to move the given endpoint to keep the range empty.
function _empty_endpoints(anchor::T, delta::T) where T
    @inline
    other, overflow = add_with_overflow(anchor, delta)
    return overflow ? (anchor -% delta, anchor) : (anchor, other)
end

function range_step_stop_length(step, a, len::Integer)
    start = _range_wrapping_sub(a, _range_wrapping_mul(step, len - oneunit(len)))
    if start isa Signed
        if start isa _RangeWrappingInteger && step isa Union{Bool,_RangeWrappingInteger} &&
                a isa Union{Bool,_RangeWrappingInteger} && len isa _RangeWrappingInteger && len > 0 && !iszero(step)
            T = typeof(start)
            start = _counted_step_endpoint(T(a), T(step), T(len), true)
            return _aligned_endpoints(start, step, T(a))
        elseif start isa _RangeWrappingInteger && step isa Union{Bool,_RangeWrappingInteger} && iszero(len)
            # Compute the full step in the endpoint type. An unsigned zero length
            # can wrap to a positive value before multiplication by the step.
            anchor = oftype(start, a)
            start, overflow = add_with_overflow(anchor, oftype(start, step))
            if overflow
                stop, start = _empty_endpoints(anchor, oftype(start, sign(step)))
                return _aligned_endpoints(start, step, stop)
            end
        end
        # overflow in recomputing length from stop is okay
        return StepRange{typeof(start),typeof(step)}(start, step, convert(typeof(start), a))
    end
    return StepRangeLen{typeof(start),typeof(start),typeof(step)}(start, step, len)
end

# Stop and length as the only argument
function range_stop_length(a, len::Integer)
    step = oftype(a - a, 1) # assert that step is representable
    start = if len isa Unsigned && iszero(len)
        _range_wrapping_add(_range_wrapping_sub(a, len), oneunit(len))
    else
        _range_wrapping_sub(a, len - oneunit(len))
    end
    if start isa Signed
        if start isa _RangeWrappingInteger && a isa Union{Bool,_RangeWrappingInteger} &&
                len isa _RangeWrappingInteger && len > 0
            T = typeof(start)
            start = checked_sub(T(a), T(len) -% one(T))
            return _aligned_endpoints(start, T(a))
        elseif start isa _RangeWrappingInteger && iszero(len)
            stop, start = _empty_endpoints(oftype(start, a), oneunit(start))
            return _aligned_endpoints(start, stop)
        end
        # overflow in recomputing length from stop is okay
        return UnitRange(start, oftype(start, a))
    end
    if start isa AbstractFloat && len > 0 # the end is exact, the start is rounded
        return StepRangeLen{typeof(start),typeof(start),typeof(step)}(oftype(start, a), step, len, len)
    end
    return StepRangeLen{typeof(start),typeof(start),typeof(step)}(start, step, len)
end

# Start and length as the only argument
function range_start_length(a, len::Integer)
    step = oftype(a - a, 1) # assert that step is representable
    unsigned_zero = len isa Unsigned && iszero(len)
    stop = _range_wrapping_add(a, unsigned_zero ? len : len - oneunit(len))
    if stop isa Signed
        unsigned_zero && (stop = _range_wrapping_sub(stop, oneunit(len)))
        if stop isa _RangeWrappingInteger && a isa Union{Bool,_RangeWrappingInteger} &&
                len isa _RangeWrappingInteger && len > 0
            T = typeof(stop)
            stop = checked_add(T(a), T(len) -% one(T))
            return _aligned_endpoints(T(a), stop)
        elseif stop isa _RangeWrappingInteger && iszero(len)
            start, stop = _empty_endpoints(oftype(stop, a), -oneunit(stop))
            return _aligned_endpoints(start, stop)
        end
        # overflow in recomputing length from stop is okay
        return UnitRange(oftype(stop, a), stop)
    end
    return StepRangeLen{typeof(stop),typeof(a),typeof(step)}(a, step, len)
end

range_start_stop(start, stop) = start:stop

function range_start_step_length(a, step, len::Integer)
    stop = _range_wrapping_add(a, _range_wrapping_mul(step, len - oneunit(len)))
    if stop isa Signed
        if stop isa _RangeWrappingInteger && step isa Union{Bool,_RangeWrappingInteger} &&
                a isa Union{Bool,_RangeWrappingInteger} && len isa _RangeWrappingInteger && len > 0 && !iszero(step)
            T = typeof(stop)
            stop = _counted_step_endpoint(T(a), T(step), T(len), false)
            return _aligned_endpoints(T(a), step, stop)
        elseif stop isa _RangeWrappingInteger && step isa Union{Bool,_RangeWrappingInteger} && iszero(len)
            start, stop = _empty_endpoints(oftype(stop, a), -oftype(stop, sign(step)))
            return StepRange{typeof(stop),typeof(step)}(start, step, stop)
        end
        # overflow in recomputing length from stop is okay
        return StepRange{typeof(stop),typeof(step)}(convert(typeof(stop), a), step, stop)
    end
    return StepRangeLen{typeof(stop),typeof(a),typeof(step)}(a, step, len)
end

range_start_step_stop(start, step, stop) = start:step:stop

function range_error(start, step, stop, length)
    hasstart  = start !== nothing
    hasstep   = step  !== nothing
    hasstop   = stop  !== nothing
    haslength = start !== nothing

    hint = if hasstart && hasstep && hasstop && haslength
        "Try specifying only three arguments"
    elseif !hasstop && !haslength
        "At least one of `length` or `stop` must be specified."
    elseif !hasstep && !haslength
        "At least one of `length` or `step` must be specified."
    elseif !hasstart && !hasstop
        "At least one of `start` or `stop` must be specified."
    else
        "Try specifying more arguments."
    end

    msg = """
    Cannot construct range from arguments:
    start = $start
    step = $step
    stop = $stop
    length = $length
    $hint
    """
    throw(ArgumentError(msg))
end

## 1-dimensional ranges ##

"""
    AbstractRange{T} <: AbstractVector{T}

Supertype for linear ranges with elements of type `T`.
[`UnitRange`](@ref), [`LinRange`](@ref) and other types are subtypes of this.

All subtypes must define [`step`](@ref).
Thus [`LogRange`](@ref Base.LogRange) is not a subtype of `AbstractRange`.
"""
abstract type AbstractRange{T} <: AbstractArray{T,1} end

RangeStepStyle(::Type{<:AbstractRange}) = RangeStepIrregular()
RangeStepStyle(::Type{<:AbstractRange{<:Integer}}) = RangeStepRegular()

convert(::Type{T}, r::AbstractRange) where {T<:AbstractRange} = r isa T ? r : T(r)::T

## ordinal ranges

"""
    OrdinalRange{T, S} <: AbstractRange{T}

Supertype for ordinal ranges with elements of type `T` with
spacing(s) of type `S`. The steps should be always-exact
multiples of [`oneunit`](@ref), and `T` should be a "discrete"
type, which cannot have values smaller than `oneunit`. For example,
`Integer` or `Date` types would qualify, whereas `Float64` would not (since this
type can represent values smaller than `oneunit(Float64)`.
[`UnitRange`](@ref), [`StepRange`](@ref), and other types are subtypes of this.
"""
abstract type OrdinalRange{T,S} <: AbstractRange{T} end

"""
    AbstractUnitRange{T} <: OrdinalRange{T, T}

Supertype for ranges with a step size of [`oneunit(T)`](@ref) with elements of type `T`.
[`UnitRange`](@ref) and other types are subtypes of this.
"""
abstract type AbstractUnitRange{T} <: OrdinalRange{T,T} end

"""
    StepRange{T, S} <: OrdinalRange{T, S}

Ranges with elements of type `T` with spacing of type `S`. The step
between each element is constant, and the range is defined in terms
of a `start` and `stop` of type `T` and a `step` of type `S`. Neither
`T` nor `S` should be floating point types. The syntax `a:b:c` with `b != 0`
and `a`, `b`, and `c` all integers creates a `StepRange`.

# Examples
```jldoctest
julia> collect(StepRange(1, Int8(2), 10))
5-element Vector{Int64}:
 1
 3
 5
 7
 9

julia> typeof(StepRange(1, Int8(2), 10))
StepRange{Int64, Int8}

julia> typeof(1:3:6)
StepRange{Int64, Int64}
```
"""
struct StepRange{T,S} <: OrdinalRange{T,S}
    start::T
    step::S
    stop::T

    function StepRange{T,S}(start, step, stop) where {T,S}
        start = convert(T, start)
        step = convert(S, step)
        stop = convert(T, stop)
        return new(start, step, steprange_last(start, step, stop))
    end
end

# whether `start:step:stop` is empty, without computing `stop - start`
# Check the order directly so an unordered endpoint reaches the length conversion.
function _isemptyrange(start, step, stop, z = zero(step))
    return ifelse(step > z, start > stop, stop > start)
end

# to make StepRange constructor inlineable, so optimizer can see `step` value
function steprange_last(start, step, stop)::typeof(stop)
    if isa(start, AbstractFloat) || isa(step, AbstractFloat)
        throw(ArgumentError("StepRange should not be used with floating point"))
    end
    if isa(start, Integer) && !isinteger(start + step)
        throw(ArgumentError("StepRange{<:Integer} cannot have non-integer step"))
    end
    z = zero(step)
    step == z && throw(ArgumentError("step cannot be zero"))

    if stop == start
        last = stop
    else
        if _isemptyrange(start, step, stop)
            last = steprange_last_empty(start, step, stop)
        else
            # Compute absolute value of difference between `start` and `stop`
            # (to simplify handling both signed and unsigned T and checking for signed overflow):
            absdiff, absstep = stop > start ? (_range_wrapping_sub(stop, start), step) :
                                                (_range_wrapping_sub(start, stop), -step)

            # Compute remainder as a non-negative number:
            if absdiff isa Signed && absdiff < zero(absdiff)
                # unlikely, but handle the signed overflow case with unsigned rem
                overflow_case(absdiff, absstep) = (@noinline; convert(typeof(absdiff), unsigned(absdiff) % absstep))
                remain = overflow_case(absdiff, absstep)
            else
                remain = convert(typeof(absdiff), absdiff % absstep)
            end
            # Move `stop` closer to `start` if there is a remainder:
            last = stop > start ? stop - remain : stop + remain
        end
    end
    return last
end

function steprange_last_empty(start::Integer, step, stop)::typeof(stop)
    # empty range has a special representation where stop = start-1,
    # which simplifies arithmetic for Signed numbers
    if step > zero(step)
        last = _range_wrapping_sub(start, oneunit(step))
    else
        last = _range_wrapping_add(start, oneunit(step))
    end
    return last
end
steprange_last_empty(start::Bool, step, stop) = start ⊻ (step > zero(step)) # isnegative(step) ? start : !start
# For types where x+oneunit(x) may not be well-defined use the user-given value for stop
steprange_last_empty(start, step, stop) = stop

StepRange{T}(start, step::S, stop) where {T,S} = StepRange{T,S}(start, step, stop)
StepRange(start::T, step::S, stop::T) where {T,S} = StepRange{T,S}(start, step, stop)

"""
    UnitRange{T<:Real}

A range parameterized by a `start` and `stop` of type `T`, filled
with elements spaced by `1` from `start` until `stop` is exceeded.
The syntax `a:b` with `a` and `b` both `Integer`s creates a `UnitRange`.

# Examples
```jldoctest
julia> collect(UnitRange(2.3, 5.2))
3-element Vector{Float64}:
 2.3
 3.3
 4.3

julia> typeof(1:10)
UnitRange{Int64}
```
"""
struct UnitRange{T<:Real} <: AbstractUnitRange{T}
    start::T
    stop::T
    UnitRange{T}(start::T, stop::T) where {T<:Real} = new(start, unitrange_last(start, stop))
end
UnitRange{T}(start, stop) where {T<:Real} = UnitRange{T}(convert(T, start), convert(T, stop))
UnitRange(start::T, stop::T) where {T<:Real} = UnitRange{T}(start, stop)
function UnitRange(start, stop)
    startstop_promoted = promote(start, stop)
    not_sametype((start, stop), startstop_promoted)
    UnitRange(startstop_promoted...)
end

# if stop and start are integral, we know that their difference is a multiple of 1
unitrange_last(start::Integer, stop::Integer) =
    stop >= start ? stop : convert(typeof(stop),
        _range_wrapping_sub(start, oneunit(_range_wrapping_sub(start, stop))))
# otherwise, use `floor` as a more efficient way to compute modulus with step=1
unitrange_last(start, stop) =
    stop >= start ? convert(typeof(stop), start + floor(stop - start)) :
                    convert(typeof(stop), start - oneunit(start - stop))

unitrange(x::AbstractUnitRange) = UnitRange(x) # convenience conversion for promoting the range type

if isdefined(Main, :Base)
    # Constant-fold-able indexing into tuples to functionally expose Base.tail and Base.front
    function getindex(@nospecialize(t::Tuple), r::AbstractUnitRange)
        @inline
        require_one_based_indexing(r)
        if length(r) <= 10
            return ntuple(i -> t[i + first(r) - 1], length(r))
        elseif first(r) == 1
            last(r) == length(t)   && return t
            last(r) == length(t)-1 && return front(t)
            last(r) == length(t)-2 && return front(front(t))
        elseif last(r) == length(t)
            first(r) == 2 && return tail(t)
            first(r) == 3 && return tail(tail(t))
        end
        return (eltype(t)[t[ri] for ri in r]...,)
    end
end

"""
    Base.AbstractOneTo

Abstract type for ranges that start at 1 and have a step size of 1.

!!! compat "Julia 1.13"
    This type requires at least Julia 1.13.
"""
abstract type AbstractOneTo{T} <: AbstractUnitRange{T} end

"""
    Base.OneTo(n)

Define an `AbstractUnitRange` that behaves like `1:n`, with the added
distinction that the lower limit is guaranteed (by the type system) to
be 1.
"""
struct OneTo{T<:Integer} <: AbstractOneTo{T}
    stop::T # invariant: stop >= zero(stop)
    function OneTo{T}(stop) where {T<:Integer}
        throwbool(r)  = (@noinline; throw(ArgumentError("invalid index: $r of type Bool")))
        T === Bool && throwbool(stop)
        return new(max(zero(T), stop))
    end

    function OneTo{T}(r::AbstractRange) where {T<:Integer}
        throwstart(r) = (@noinline; throw(ArgumentError("first element must be 1, got $(first(r))")))
        throwstep(r)  = (@noinline; throw(ArgumentError("step must be 1, got $(step(r))")))
        throwbool(r)  = (@noinline; throw(ArgumentError("invalid index: $r of type Bool")))
        first(r) == 1 || throwstart(r)
        step(r)  == 1 || throwstep(r)
        T === Bool && throwbool(r)
        return new(max(zero(T), last(r)))
    end

    global unchecked_oneto(stop::Integer) = new{typeof(stop)}(stop)
end
OneTo(stop::T) where {T<:Integer} = OneTo{T}(stop)
OneTo(r::AbstractRange{T}) where {T<:Integer} = OneTo{T}(r)
oneto(r) = OneTo(r)

## Step ranges parameterized by length

"""
    StepRangeLen(         ref::R, step::S, len, [offset=1]) where {  R,S}
    StepRangeLen{T,R,S}(  ref::R, step::S, len, [offset=1]) where {T,R,S}
    StepRangeLen{T,R,S,L}(ref::R, step::S, len, [offset=1]) where {T,R,S,L}

A range `r` where `r[i]` produces values of type `T` (in the first
form, `T` is deduced automatically), parameterized by a `ref`erence
value, a `step`, and the `len`gth. By default `ref` is the starting
value `r[1]`, but alternatively you can supply it as the value of
`r[offset]` for some other index `1 <= offset <= len`. The syntax `a:b`
or `a:b:c`, where any of `a`, `b`, or `c` are floating-point numbers, creates a
`StepRangeLen`.

!!! compat "Julia 1.7"
    The 4th type parameter `L` requires at least Julia 1.7.
"""
struct StepRangeLen{T,R,S,L<:Integer} <: AbstractRange{T}
    ref::R       # reference value (might be smallest-magnitude value in the range)
    step::S      # step value
    len::L       # length of the range
    offset::L    # the index of ref

    function StepRangeLen{T,R,S,L}(ref::R, step::S, len::Integer, offset::Integer = 1) where {T,R,S,L}
        if T <: Integer && !isinteger(ref + step)
            throw(ArgumentError("StepRangeLen{<:Integer} cannot have non-integer step"))
        end
        len = convert(L, len)
        len >= zero(len) || throw(ArgumentError("length cannot be negative, got $len"))
        offset = convert(L, offset)
        L1 = oneunit(typeof(len))
        L1 <= offset <= max(L1, len) || throw(ArgumentError("StepRangeLen: offset must be in [1,$len], got $offset"))
        return new(ref, step, len, offset)
    end
end

StepRangeLen{T,R,S}(ref::R, step::S, len::Integer, offset::Integer = 1) where {T,R,S} =
    StepRangeLen{T,R,S,promote_type(Int,typeof(len))}(ref, step, len, offset)
StepRangeLen(ref::R, step::S, len::Integer, offset::Integer = 1) where {R,S} =
    StepRangeLen{typeof(ref+zero(step)),R,S,promote_type(Int,typeof(len))}(ref, step, len, offset)
StepRangeLen{T}(ref::R, step::S, len::Integer, offset::Integer = 1) where {T,R,S} =
    StepRangeLen{T,R,S,promote_type(Int,typeof(len))}(ref, step, len, offset)

## range with computed step

"""
    LinRange{T,L}

A range with `len` linearly spaced elements between its `start` and `stop`.
The size of the spacing is controlled by `len`, which must
be an `Integer`.

# Examples
```jldoctest
julia> LinRange(1.5, 5.5, 9)
9-element LinRange{Float64, Int64}:
 1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 4.5, 5.0, 5.5
```

Compared to using [`range`](@ref), directly constructing a `LinRange` should
have less overhead but won't try to correct for floating point errors:
```jldoctest
julia> collect(range(-0.1, 0.3, length=5))
5-element Vector{Float64}:
 -0.1
  0.0
  0.1
  0.2
  0.3

julia> collect(LinRange(-0.1, 0.3, 5))
5-element Vector{Float64}:
 -0.1
  0.0
  0.1
  0.20000000000000004
  0.3
```

See also [`Base.LogRange`](@ref Base.LogRange) for logarithmically spaced points.
"""
struct LinRange{T,L<:Integer} <: AbstractRange{T}
    start::T
    stop::T
    len::L
    lendiv::L

    function LinRange{T,L}(start::T, stop::T, len::L) where {T,L<:Integer}
        len >= 0 || throw(ArgumentError("range($start, stop=$stop, length=$len): negative length"))
        onelen = oneunit(typeof(len))
        if len == onelen
            start == stop ||
                throw(ArgumentError("range($start, stop=$stop, length=$len): endpoints differ"))
            return new(start, stop, len, len)
        end
        lendiv = max(len - onelen, onelen)
        if T <: Integer
            # Only fixed-width endpoints need an unsigned distance. Other
            # integers can supply subtraction without an ordering.
            d = T <: _RangeWrappingInteger && _is_builtin_integer(len) ?
                _range_distance(start, stop) : stop - start
            iszero(mod(d, lendiv)) ||
                throw(ArgumentError("LinRange{<:Integer} cannot have non-integer step"))
        end
        return new(start, stop, len, lendiv)
    end

    # A range like `r` with the one element `x`, which may be a NaN
    global _linrange_of_one(r::LinRange{T,L}, x::T) where {T,L<:Integer} =
        new{T,L}(x, x, oneunit(L), oneunit(L))
end

function LinRange{T,L}(start, stop, len::Integer) where {T,L}
    LinRange{T,L}(convert(T, start), convert(T, stop), convert(L, len))
end

function LinRange{T}(start, stop, len::Integer) where T
    LinRange{T,promote_type(Int,typeof(len))}(start, stop, len)
end

function LinRange(start, stop, len::Integer)
    T = typeof((zero(stop) - zero(start)) / oneunit(len))
    LinRange{T}(start, stop, len)
end

range_start_stop_length(start, stop, len::Integer) =
    range_start_stop_length(promote(start, stop)..., len)
range_start_stop_length(start::T, stop::T, len::Integer) where {T} = LinRange(start, stop, len)
range_start_stop_length(start::T, stop::T, len::Integer) where {T<:Integer} =
    _linspace(float(T), start, stop, len)
## for Float16, Float32, and Float64 we hit twiceprecision.jl to lift to higher precision StepRangeLen
# for all other types we fall back to a plain old LinRange
_linspace(::Type{T}, start::Integer, stop::Integer, len::Integer) where T = LinRange{T}(start, stop, len)

function show(io::IO, r::LinRange{T}) where {T}
    print(io, "LinRange{")
    show(io, T)
    print(io, "}(")
    ioc = IOContext(io, :typeinfo=>T)
    show(ioc, first(r))
    print(io, ", ")
    show(ioc, last(r))
    print(io, ", ")
    show(io, length(r))
    print(io, ')')
end

"""
`print_range(io, r)` prints out a nice looking range r in terms of its elements
as if it were `collect(r)`, dependent on the size of the
terminal, and taking into account whether compact numbers should be shown.
It figures out the width in characters of each element, and if they
end up too wide, it shows the first and last elements separated by a
horizontal ellipsis. Typical output will look like `1.0, 2.0, …, 5.0, 6.0`.

`print_range(io, r, pre, sep, post, hdots)` uses optional
parameters `pre` and `post` characters for each printed row,
`sep` separator string between printed elements,
`hdots` string for the horizontal ellipsis.
"""
function print_range(io::IO, r::AbstractArray,
                     pre::AbstractString = " ",
                     sep::AbstractString = ", ",
                     post::AbstractString = "",
                     hdots::AbstractString = ", \u2026, ") # horiz ellipsis
    # This function borrows from print_matrix() in show.jl
    # and should be called by show and display
    sz = displaysize(io)
    if !haskey(io, :compact)
        io = IOContext(io, :compact => true)
    end
    _, screenwidth = sz[1] - 4, sz[2]
    screenwidth -= length(pre) + length(post)
    sepsize = length(sep)
    m = 1 # treat the range as a one-row matrix
    n = length(r)
    # Figure out spacing alignments for r, but only need to examine the
    # left and right edge columns, as many as could conceivably fit on the
    # screen, with the middle columns summarized by horz, vert, or diag ellipsis
    maxpossiblecols = div(screenwidth, 1+sepsize) # assume each element is at least 1 char + 1 separator
    colsr = n <= maxpossiblecols ? (1:n) : [1:div(maxpossiblecols,2)+1; (n-div(maxpossiblecols,2)):n]
    rowmatrix = reshape(r[colsr], 1, length(colsr)) # treat the range as a one-row matrix for print_matrix_row
    nrow, idxlast = size(rowmatrix, 2), last(axes(rowmatrix, 2))
    A = alignment(io, rowmatrix, 1:m, 1:length(rowmatrix), screenwidth, screenwidth, sepsize, nrow) # how much space range takes
    if n <= length(A) # cols fit screen, so print out all elements
        print(io, pre) # put in pre chars
        print_matrix_row(io,rowmatrix,A,1,1:n,sep,idxlast) # the entire range
        print(io, post) # add the post characters
    else # cols don't fit so put horiz ellipsis in the middle
        # how many chars left after dividing width of screen in half
        # and accounting for the horiz ellipsis
        c = div(screenwidth-length(hdots)+1,2)+1 # chars remaining for each side of rowmatrix
        alignR = reverse(alignment(io, rowmatrix, 1:m, length(rowmatrix):-1:1, c, c, sepsize, nrow)) # which cols of rowmatrix to put on the right
        c = screenwidth - sum(map(sum,alignR)) - (length(alignR)-1)*sepsize - length(hdots)
        alignL = alignment(io, rowmatrix, 1:m, 1:length(rowmatrix), c, c, sepsize, nrow) # which cols of rowmatrix to put on the left
        print(io, pre)   # put in pre chars
        print_matrix_row(io, rowmatrix,alignL,1,1:length(alignL),sep,idxlast) # left part of range
        print(io, hdots) # horizontal ellipsis
        print_matrix_row(io, rowmatrix,alignR,1,length(rowmatrix)-length(alignR)+1:length(rowmatrix),sep,idxlast) # right part of range
        print(io, post)  # post chars
    end
end

## interface implementations

length(r::AbstractRange) = error("length implementation missing") # catch mistakes
size(r::AbstractRange) = (@inline; (length(r),))

isempty(r::StepRange) =
    # steprange_last(r.start, r.step, r.stop) == r.stop
    _isemptyrange(r.start, r.step, r.stop)
isempty(r::AbstractUnitRange) = first(r) > last(r)
isempty(r::StepRangeLen) = length(r) == 0
isempty(r::LinRange) = length(r) == 0

"""
    step(r)

Get the step size of an [`AbstractRange`](@ref) object.

# Examples
```jldoctest
julia> step(1:10)
1

julia> step(1:2:10)
2

julia> step(2.5:0.3:10.9)
0.3

julia> step(range(2.5, stop=10.9, length=85))
0.1
```
"""
step(r::StepRange) = r.step
step(r::AbstractUnitRange{T}) where {T} = oneunit(T) - zero(T)
step(r::AbstractUnitRange{Bool}) = true
step(r::StepRangeLen) = r.step
step(r::StepRangeLen{T}) where {T<:AbstractFloat} = T(r.step)
function step(r::LinRange)
    if r isa LinRange{<:_RangeWrappingInteger} && _is_builtin_integer(r.lendiv)
        return _integer_lin_step(r)
    end
    return (last(r)-first(r))/r.lendiv
end
_linstride(r::LinRange) = _linstride(_range_distance(r.start, r.stop), r.lendiv)
_linstride(distance, lendiv) = div(distance, lendiv)
function _linstride(distance::_RangeWrappingInteger, lendiv::_RangeWrappingInteger)
    # The constructor sets lendiv to at least one. Keep the divisor positive
    # even for reinterpreted bits, ruling out both division errors.
    @_nothrow_meta
    return div(distance, max(lendiv, oneunit(lendiv)))
end
function _integer_lin_step(r::LinRange{<:_RangeWrappingInteger})
    st = _linstride(r) / oneunit(r.lendiv)
    return last(r) < first(r) ? -st : st
end

# high-precision step
step_hp(r::StepRangeLen) = r.step
step_hp(r::AbstractRange) = step(r)

function _step_product(::Type{T}, a, b) where T
    @inline
    if T <: IEEEFloat && a isa _RangeWrappingInteger && b isa _RangeWrappingInteger
        P = promote_type(typeof(a), typeof(b))
        isone(b) && (P <: Signed || a isa Unsigned) && return a % P
        # Promotion to unsigned can lose a sign even without overflow.
        if P <: Unsigned && ((a < 0 && !iszero(b)) || (b < 0 && !iszero(a)))
            p, overflow = mul_with_overflow(uabs(a) % P, uabs(b) % P)
            !overflow && p <= unsigned(typemin(signed(P))) && return signed(-p)
            return widemul(a, b)
        end
        p, overflow = mul_with_overflow(a % P, b % P)
        return overflow ? widemul(a, b) : p
    end
    return a * b
end

# Needed to ensure `has_offset_axes` can constant-fold.
has_offset_axes(::StepRange) = false

# n.b. checked_length for these is defined iff checked_add and checked_sub are
# defined between the relevant types
function checked_length(r::OrdinalRange{T}) where T
    s = step(r)
    start = first(r)
    if isempty(r)
        return Integer(div(start - start, oneunit(s)))
    end
    stop = last(r)
    if isless(s, zero(s))
        diff = checked_sub(start, stop)
        s = -s
    else
        diff = checked_sub(stop, start)
    end
    a = div(diff, s)
    return Integer(checked_add(a, oneunit(a)))
end

function checked_length(r::AbstractUnitRange{T}) where T
    # compiler optimization: remove dead cases from above
    if isempty(r)
        return Integer(first(r) - first(r))
    end
    a = checked_sub(last(r), first(r))
    return Integer(checked_add(a, oneunit(a)))
end

function length(r::OrdinalRange{T}) where T
    s = step(r)
    start = first(r)
    if isempty(r)
        return Integer(div(start - start, oneunit(s)))
    end
    stop = last(r)
    if isless(s, zero(s))
        diff = start - stop
        s = -s
    else
        diff = stop - start
    end
    a = div(diff, s)
    return Integer(a + oneunit(a))
end

function length(r::AbstractUnitRange{T}) where T
    @inline
    start, stop = first(r), last(r)
    a = oneunit(zero(stop) - zero(start))
    if a isa Signed || stop >= start
        a += stop - start # Signed are allowed to go negative
    else
        a = zero(a) # Unsigned don't necessarily underflow
    end
    return Integer(a)
end

length(r::OneTo) = Integer(r.stop - zero(r.stop))
length(r::StepRangeLen) = r.len
length(r::LinRange) = r.len

let bigints = Union{Int, UInt, Int64, UInt64, Int128, UInt128},
    smallints = (Int === Int64 ?
                Union{Int8, UInt8, Int16, UInt16, Int32, UInt32} :
                Union{Int8, UInt8, Int16, UInt16}),
    bitints = Union{bigints, smallints}
    global length, checked_length, firstindex
    # compile optimization for which promote_type(T, Int) == T
    length(r::OneTo{T}) where {T<:bigints} = r.stop
    # slightly more accurate length and checked_length in extreme cases
    # (near typemax) for types with known `unsigned` functions
    function length(r::OrdinalRange{T}) where T<:bigints
        s = step(r)
        diff = last(r) -% first(r)
        isempty(r) && return zero(diff)
        # Compute `(diff ÷ s) + 1` in a manner robust to signed overflow
        # by using the absolute values as unsigneds for non-empty ranges.
        # Note that `s` may be a different type from T and diff; it may not
        # even be a BitInteger that supports `unsigned`. Handle with care.
        a = div(unsigned(flipsign(diff, s)), s) % typeof(diff)
        return flipsign(a, s) + oneunit(a)
    end
    function checked_length(r::OrdinalRange{T}) where T<:bigints
        s = step(r)
        stop, start = last(r), first(r)
        ET = promote_type(typeof(stop), typeof(start))
        isempty(r) && return zero(ET)
        # n.b. !(s isa T)
        if s > 1
            diff = stop -% start
            a = convert(ET, div(unsigned(diff), s))
        elseif s < -1
            diff = start -% stop
            a = convert(ET, div(unsigned(diff), -s))
        elseif s > 0
            a = convert(ET, div(checked_sub(stop, start), s))
        else
            a = convert(ET, div(checked_sub(start, stop), -s))
        end
        return checked_add(a, oneunit(a))
    end
    firstindex(r::StepRange{<:bigints,<:bitints}) = one(last(r)-first(r))

    # some special cases to favor default Int type
    function length(r::OrdinalRange{<:smallints})
        s = step(r)
        isempty(r) && return 0
        # n.b. !(step isa T)
        return Int(div(Int(last(r)) - Int(first(r)), s)) + 1
    end
    length(r::AbstractUnitRange{<:smallints}) = Int(last(r)) - Int(first(r)) + 1
    length(r::OneTo{<:smallints}) = Int(r.stop)
    checked_length(r::OrdinalRange{<:smallints}) = length(r)
    checked_length(r::AbstractUnitRange{<:smallints}) = length(r)
    checked_length(r::OneTo{<:smallints}) = length(r)
    firstindex(::StepRange{<:smallints,<:bitints}) = 1
end

first(r::OrdinalRange{T}) where {T} = convert(T, r.start)
first(r::OneTo{T}) where {T} = oneunit(T)
first(r::StepRangeLen) = unsafe_getindex(r, 1)
first(r::LinRange) = r.start

function first(r::OneTo, n::Integer)
    n < 0 && throw(ArgumentError("Number of elements must be non-negative"))
    OneTo(oftype(r.stop, min(r.stop, n)))
end

last(r::OrdinalRange{T}) where {T} = convert(T, r.stop) # via steprange_last
last(r::StepRangeLen) = unsafe_getindex(r, length(r))
last(r::LinRange) = r.stop

minimum(r::AbstractUnitRange) = isempty(r) ? throw(ArgumentError("range must be non-empty")) : first(r)
maximum(r::AbstractUnitRange) = isempty(r) ? throw(ArgumentError("range must be non-empty")) : last(r)
minimum(r::AbstractRange)  = isempty(r) ? throw(ArgumentError("range must be non-empty")) : min(first(r), last(r))
maximum(r::AbstractRange)  = isempty(r) ? throw(ArgumentError("range must be non-empty")) : max(first(r), last(r))

"""
    argmin(r::AbstractRange)

Ranges can have multiple minimal elements. In that case
`argmin` will return a minimal index, but not necessarily the
first one.
"""
function argmin(r::AbstractRange)
    if isempty(r)
        throw(ArgumentError("range must be non-empty"))
    elseif step(r) > 0
        firstindex(r)
    else
        lastindex(r)
    end
end

"""
    argmax(r::AbstractRange)

Ranges can have multiple maximal elements. In that case
`argmax` will return a maximal index, but not necessarily the
first one.
"""
function argmax(r::AbstractRange)
    if isempty(r)
        throw(ArgumentError("range must be non-empty"))
    elseif step(r) > 0
        lastindex(r)
    else
        firstindex(r)
    end
end

extrema(r::AbstractRange) = (minimum(r), maximum(r))

# Ranges are immutable
copy(r::AbstractRange) = r


## iteration

function iterate(r::Union{StepRangeLen,LinRange}, i::Integer=zero(length(r)))
    @inline
    i >= length(r) && return nothing
    i += oneunit(i)
    unsafe_getindex(r, i), i
end

iterate(r::OrdinalRange) = isempty(r) ? nothing : (first(r), first(r))

function iterate(r::OrdinalRange{T}, i) where {T}
    @inline
    i == last(r) && return nothing
    next = convert(T, i + step(r))
    (next, next)
end

## indexing

function isassigned(r::AbstractRange, i::Integer)
    i isa Bool && throw(ArgumentError("invalid index: $i of type Bool"))
    firstindex(r) <= i <= lastindex(r)
end

# `_getindex` is like `getindex` but does not check if `i isa Bool`
function _getindex(v::AbstractRange, i::Integer)
    @boundscheck checkbounds(v, i)
    unsafe_getindex(v, i)
end

_in_unit_range(v::UnitRange, val, i::Integer) = i > 0 && val <= v.stop && val >= v.start

function _getindex(v::UnitRange{T}, i::Integer) where T
    val = convert(T, v.start + (i - oneunit(i)))
    @boundscheck _in_unit_range(v, val, i) || throw_boundserror(v, i)
    val
end

const OverflowSafe = Union{Bool,Int8,Int16,Int32,Int64,Int128,
                           UInt8,UInt16,UInt32,UInt64,UInt128}

function _getindex(v::UnitRange{T}, i::Integer) where {T<:OverflowSafe}
    val = v.start + (i - oneunit(i))
    @boundscheck _in_unit_range(v, val, i) || throw_boundserror(v, i)
    val % T
end

let BitInteger64 = Union{Int8,Int16,Int32,Int64,UInt8,UInt16,UInt32,UInt64} # for bootstrapping
    global function checkbounds(::Type{Bool}, v::StepRange{<:BitInteger64, <:BitInteger64}, i::BitInteger64)
        res = widemul(step(v), i-oneunit(i)) + first(v)
        (0 < i) & ifelse(0 < step(v), res <= last(v), res >= last(v))
    end
end

# A 128-bit step range may have 2^128 elements. For a nonempty range
# the last zero-based index fits in UInt128 even when the length wraps.
function checkbounds(::Type{Bool}, r::StepRange{<:Union{Int128,UInt128},<:_RangeWrappingInteger}, i::_RangeWrappingInteger)
    return i > 0 && !isempty(r) && i - oneunit(i) <= unsigned(length(r) -% one(eltype(r)))
end

# The stride and the index may both be narrower than the displacement.
function unsafe_getindex(r::StepRange{T,<:_RangeWrappingInteger}, i::_RangeWrappingInteger) where {T<:Union{Int128,UInt128}}
    return first(r) +% ((i % T -% one(T)) *% (step(r) % T))
end

# unsafe_getindex is separate to make it useful even when running with --check-bounds=yes
# it assumes the index is inbounds but does not segfault even if the index is out of bounds.
# it does not check if the index isa bool.
unsafe_getindex(v::OneTo{T}, i::Integer) where T = convert(T, i)
unsafe_getindex(v::AbstractRange{T}, i::Integer) where T = convert(T, first(v) + (i - oneunit(i))*step_hp(v))
function unsafe_getindex(r::StepRangeLen{T}, i::Integer) where T
    convert(T, _getindex_hiprec(r, i))
end
# Equal interpolation inputs give equal rounded interiors.
_linrange_key(a) = nothing
_linrange_key(a::AbstractFloat) = a isa Union{IEEEFloat,BigFloat} ? a : nothing
_range_input_supported(a) = _range_real_type(typeof(a))

function unsafe_getindex(r::LinRange, i::Integer)
    j = i - oneunit(i)
    x = lerpi(j, r.lendiv, r.start, r.stop)
    # The interpolation of the first element multiplies an infinite end by zero.
    _linrange_key(r.start) === nothing && return x
    return ifelse(isnan(x) & iszero(j), r.start, x)
end
function unsafe_getindex(r::LinRange{T}, i::Integer) where {T<:_RangeWrappingInteger}
    _is_builtin_integer(i) && _is_builtin_integer(r.lendiv) ||
        return lerpi(i - oneunit(i), r.lendiv, r.start, r.stop)
    # The constructor guarantees exact division. The unsigned distance
    # fits even when the two ends straddle zero.
    stride = _linstride(r)
    delta = (stride * (i - oneunit(i))) % T
    return r.start < r.stop ? r.start +% delta : r.start -% delta
end

lerpi(j::Integer, d::Integer, a::T, b::T) where {T<:Number} = T(_lerp(j/d, a, b))

function _lerp(t, a, b)
    s = one(t)
    a, b = s*a, s*b
    Δ = b - a
    x = ifelse(isfinite(Δ), a + t*Δ, (s-t)*a + t*b)
    return ifelse(t == s, b, x)
end

# non-scalar indexing

getindex(r::AbstractRange, ::Colon) = copy(r)

# `clamp(round(L, x), lo, hi)` for `hi::L`, but it only throws if `x` is not finite, and not if
# `L` can't represent `round(x)`
function _nearest_index(x::Real, hi::L, lo::L=oneunit(L)) where {L<:Integer}
    isfinite(x) || throw(InexactError(:round, L, x))
    x = round(x)
    return x > hi ? hi : x < lo ? lo : L(x)
end

# The endpoints of an empty slice have to fit the elements. If they don't, it is an
# error, as JuliaLang/julia#64284 wants.
function _empty_stop(start, step)
    if step > zero(step)
        stop = start - oneunit(step)
        stop < start && return stop
    else
        stop = start + oneunit(step)
        stop > start && return stop
    end
    throw(OverflowError(LazyString("cannot represent an empty range starting at ", start)))
end

function getindex(r::AbstractUnitRange, s::AbstractUnitRange{T}) where {T<:Integer}
    @inline
    @boundscheck checkbounds(r, s)

    if T === Bool
        return range(first(s) ? first(r) : last(r), length = last(s))
    else
        f = first(r)
        start = oftype(f, f + first(s) - firstindex(r))
        len = length(s)
        stop = oftype(f, isempty(s) ? _empty_stop(start, step(r)) : _range_wrapping_add(start, len - oneunit(len)))
        return range(start, stop)
    end
end

function getindex(r::OneTo{T}, s::OneTo) where T
    @inline
    @boundscheck checkbounds(r, s)
    return OneTo(T(s.stop))
end

function getindex(r::AbstractUnitRange, s::StepRange{T}) where {T<:Integer}
    @inline
    @boundscheck checkbounds(r, s)

    if T === Bool
        len = count(s)
        return range(first(s) ? first(r) : last(r), step=oneunit(eltype(r)), length=len)
    else
        f = first(r)
        start = oftype(f, f + s.start - firstindex(r))
        st = step(s)
        len = length(s)
        stop = oftype(f, isempty(s) ? _empty_stop(start, st) : start + (len - oneunit(len)) * st)
        return range(start, stop; step=st)
    end
end

# Decide once per slice. A negative step may become unsigned under promotion,
# or two narrow steps may have an unrepresentable product.
function _wide_slice_step(a, b)
    @inline
    a isa _RangeWrappingInteger && b isa _RangeWrappingInteger || return false
    T = promote_type(typeof(a), typeof(b))
    # A narrower unsigned index step promotes to the signed source step.
    # Keep the ordinary signed result type, including for non-unit steps.
    b isa Unsigned && T <: Signed && return false
    if (a isa Unsigned || b isa Unsigned) && (a < 0 || b < 0)
        return true
    end
    return sizeof(T) < sizeof(Int) && last(mul_with_overflow(a % T, b % T))
end

# The ordinary slice of signed elements by a signed index is right if the step fits the
# promoted signed type. The step of a single element matters only if it's zero.
function _signed_slice_step(f, i, a, b, s)
    @inline
    T = promote_type(typeof(a), typeof(b))
    f isa Signed && T <: Signed && i * a isa Signed || return false
    p, overflow = mul_with_overflow(a % T, b % T)
    return !overflow || (first(s) == last(s) && !iszero(p))
end

# Whether the step of a slice is negative, but its type is unsigned. Float elements don't wrap
# around with it, so only the last element can be the reference, if it is right itself: the
# displacements of the others are products with a negative difference of indices.
function _negative_unsigned_step(::Type{T}, ::Type{L}, a, b) where {T,L}
    a isa BitInteger && b isa BitInteger && !(T <: _RangeWrappingInteger) || return false
    P = promote_type(typeof(a), typeof(b))
    return P <: Unsigned && L <: BitInteger && sizeof(L) <= sizeof(P) &&
        !iszero(a) && ((a < 0) != (b < 0))
end

# Whether the step of a slice doesn't fit its type, though the elements are wider.
function _short_slice_step(::Type{T}, a, b) where {T<:_RangeWrappingInteger}
    a isa _RangeWrappingInteger && b isa _RangeWrappingInteger || return false
    P = promote_type(typeof(a), typeof(b))
    return sizeof(T) > sizeof(P) && last(mul_with_overflow(a % P, b % P))
end

# Whether the elements of a slice wrap around in `T`. Only the modular step gives these
# elements, and only if the step isn't narrower. `x` is the first element, `a * b` the step.
_slice_wraps(::Type, x, a, b, len) = false
function _slice_wraps(::Type{T}, x::Integer, a, b, len) where {T<:_RangeWrappingInteger}
    sizeof(T) > sizeof(promote_type(typeof(a), typeof(b))) && return false
    y = x % T
    y == x || return false
    d, o1 = mul_with_overflow(uabs(a) % UInt128, uabs(b) % UInt128)
    d, o2 = mul_with_overflow(d, (len - oneunit(len)) % UInt128)
    room = (a < 0) != (b < 0) ? y % UInt128 -% typemin(T) % UInt128 : typemax(T) % UInt128 -% y % UInt128
    return o1 | o2 | (d > room)
end

# A signed product that cannot represent the gap between two elements
# cannot be the step of the slice. Use the same overflow policy for a
# narrower unsigned index step that promotes to this signed type.
function _check_slice_step(a, b, s)
    @inline
    a isa _RangeWrappingInteger && b isa _RangeWrappingInteger || return nothing
    a isa Unsigned && return nothing
    T = promote_type(typeof(a), typeof(b))
    T <: Unsigned && return nothing
    if (sizeof(T) >= sizeof(Int) || b isa Unsigned) && last(mul_with_overflow(a % T, b % T)) && length(s) > 1
        _throw_slice_step(a, b)
    end
    return nothing
end
function _throw_slice_step(a, b)
    @noinline
    throw(OverflowError(LazyString("the step ", a, " * ", b, " of the slice doesn't fit in ", promote_type(typeof(a), typeof(b)))))
end

function _wide_slice(r::StepRange, s, st=widemul(step(r), step(s)))
    @noinline
    f = first(r)
    start = oftype(f, f + widemul(first(s) - firstindex(r), step(r)))
    stop = oftype(f, f + widemul(last(s) - firstindex(r), step(r)))
    return StepRange(start, st, stop)
end

# Dates has a method of its own, for calendar steps. A method of `getindex` for its ranges
# would be ambiguous with those that packages have for their own indices.
function _step_slice(r::StepRange, s::AbstractRange{<:Integer})
    @inline
    f, st = r.start, r.step
    start = oftype(f, f + (first(s) - firstindex(r)) * st)
    st *= step(s)
    len = length(s)
    stop = oftype(f, isempty(s) ? _empty_stop(start, st) : start + (len - oneunit(len)) * st)
    return range(start, stop; step=st)
end

function getindex(r::StepRange, s::AbstractRange{T}) where {T<:Integer}
    @inline
    @boundscheck checkbounds(r, s)

    if T === Bool
        # A range that repeats `true` picks every element.
        length(s) > 1 && first(s) && last(s) && return range(first(r), step=step(r), length=Int(length(r)))
        # treat as a zero, one, or two-element vector, where at most one element is true
        # staying inbounds on the original range (preserving either start or
        # stop as either stop or start, depending on the length)
        st = step(s)
        nonempty = st > zero(st) ? last(s) : first(s)
        # n.b. isempty(r) implies isempty(r) which means !nonempty and !first(s)
        range((first(s) ⊻ nonempty) ⊻ isempty(r) ? last(r) : first(r), step=step(r), length=Int(nonempty))
    else
        f = r.start
        st = r.step
        # An arbitrary range may compute its step. Read it just once, after
        # computing the first element, unless we know both strides.
        if !(f isa _RangeWrappingInteger && st isa _RangeWrappingInteger &&
                T <: _RangeWrappingInteger && s isa Union{UnitRange,OneTo,
                    StepRange{T,<:_RangeWrappingInteger},StepRangeLen{T,<:_RangeWrappingInteger,<:_RangeWrappingInteger},
                    LinRange{T,<:_RangeWrappingInteger}})
            return _step_slice(r, s)
        end
        fs = first(s)
        # An empty slice needs no exact step, only one that leaves it empty.
        if !(s isa AbstractUnitRange{<:Signed}) && !isempty(s)
            _wide_slice_step(st, step(s)) && !_signed_slice_step(f, fs - firstindex(r), st, step(s), s) &&
                return _wide_slice(r, s)
            _check_slice_step(st, step(s), s)
            # A StepRange can store its indices in a wider type than its stride.
            if T <: BitUnsigned && st isa BitSigned && st < 0 && step(s) isa BitUnsigned &&
                    promote_type(T, typeof(st)) <: Unsigned
                p = st * step(s)
                return _wide_slice(r, s, iszero(p) ? one(p) : p)
            end
        end
        x = f + (fs - firstindex(r)) * st
        st *= step(s)
        len = length(s)
        # A product that wrapped to zero cannot be stored as a stride.
        # No two elements are separated by it in an empty or singleton slice.
        if st isa _RangeWrappingInteger && s isa OrdinalRange && iszero(st) && len <= 1
            st = one(st)
        end
        start = oftype(f, x)
        stop = oftype(f, isempty(s) ? _empty_stop(start, st) : start + (len - oneunit(len)) * st)
        return range(start, stop; step=st)
    end
end

# Subtract indices exactly before converting. Large adjacent indices can
# round to the same float. Either index may be unsigned.
_index_delta(i, j) = i < j ? -float(j - i) : float(i - j)

# An empty slice can start anywhere, also where an unsigned offset has no number for it. The
# negative displacement of an unsigned rational doesn't exist either.
function _empty_slice_index(r::StepRangeLen, i)
    r.offset isa Unsigned || return i
    i >= (r.step isa Rational ? r.offset : 0) || return r.offset
    return r.offset isa BitUnsigned && i > typemax(r.offset) ? r.offset : i
end

function getindex(r::StepRangeLen{T}, s::OrdinalRange{S}) where {T, S<:Integer}
    @inline
    @boundscheck checkbounds(r, s)

    len = length(s)
    sstep = step_hp(s)
    rstep = step_hp(r)
    L = typeof(len)
    # Retain the original offset for an unsigned identity permutation.
    if T <: AbstractFloat && !(S <: Signed) && S !== Bool && len == length(r) && len > 0 && sstep == 1
        ref = r.ref
        if r.ref isa IEEEFloat && rstep isa Union{BitInteger,IEEEFloat,BigFloat,BigInt} &&
                r.offset isa Union{BitInteger,BigInt} && sstep isa Union{BitInteger,BigInt}
            ref = convert(promote_type(typeof(r.ref), typeof(rstep), typeof(r.offset)), r.ref)
            if rstep isa BitInteger || sstep isa BigInt
                rstep = rstep * one(sstep)
            end
        end
        # An ordinary slice promotes the fields. Only a negative displacement can't be unsigned.
        if rstep isa Rational{<:BitInteger} || r.ref isa BitInteger && rstep isa Union{BitInteger,IEEEFloat}
            if !(rstep isa IEEEFloat) && sstep isa BitInteger && rstep >= 0 &&
                    (len isa Signed || isone(r.offset) || iszero(rstep))
                rstep = rstep * one(sstep)
            end
            ref = convert(typeof(_getindex_hiprec(r, first(s))), ref)
        end
        return StepRangeLen{T}(ref, rstep, len, r.offset)
    end
    if S === Bool
        rstep *= one(sstep)
        if len == 0
            return StepRangeLen{T}(first(r), rstep, zero(L), oneunit(L))
        elseif len == 1
            if first(s)
                return StepRangeLen{T}(first(r), rstep, oneunit(L), oneunit(L))
            else
                return StepRangeLen{T}(first(r), rstep, zero(L), oneunit(L))
            end
        else # len == 2: `false:true` or `true:-1:false`
            return StepRangeLen{T}(first(s) ? first(r) : last(r), rstep, oneunit(L), oneunit(L))
        end
    elseif T <: _RangeWrappingInteger && !(s isa AbstractUnitRange{<:Signed}) &&
            (_wide_slice_step(rstep, sstep) || _short_slice_step(T, rstep, sstep)) &&
            !(len > 0 && _signed_slice_step(zero(T), r.offset, rstep, sstep, s)) &&
            !(len > 1 && _slice_wraps(T, _getindex_hiprec(r, first(s)), rstep, sstep, len))
        i = iszero(len) ? _empty_slice_index(r, first(s)) : first(s)
        return StepRangeLen{T}(_getindex_hiprec(r, i), widemul(rstep, sstep), len)
    else
        # A StepRangeLen may itself use modular arithmetic. Check the gap
        # only when indexing computes the displacement in a wider type.
        if T <: _RangeWrappingInteger && rstep isa BitSigned && sstep isa BitUnsigned &&
                (sizeof(T) > sizeof(rstep) || (r.offset isa BitInteger && sizeof(r.offset) > sizeof(rstep)))
            _check_slice_step(rstep, sstep, s)
        end
        # Find closest approach to offset by s
        # Add one as an integer: a float can lack the next index. An unsigned length of zero
        # has no predecessor.
        last0 = iszero(len) ? len : len - oneunit(len)
        offset = _nearest_index(_index_delta(r.offset, first(s))/sstep, last0, zero(L)) + oneunit(L)
        offset = max(oneunit(L), offset)
        if len > 1 && _negative_unsigned_step(T, L, rstep, sstep) &&
                (rstep < 0 ? r.offset isa Signed || last(s) <= r.offset : last(s) >= r.offset)
            offset = L(len)
        end
        i = first(s) + (offset - oneunit(offset)) * sstep
        ref = _getindex_hiprec(r, iszero(len) ? _empty_slice_index(r, i) : i)
        # A full slice still promotes both fields as an ordinary slice does.
        # At the reference, zero times infinity gives NaN, and adding a
        # positive zero can erase the negative zeros before the reference.
        if T <: AbstractFloat && S <: Signed && rstep isa AbstractFloat && len == length(r) &&
                len > 0 && sstep == 1 && (!isfinite(rstep) || (iszero(rstep) && r.offset > 1))
            ref = convert(typeof(ref), r.ref)
        end
        return _slice_scaled_zeros(r, s, StepRangeLen{T}(ref, rstep * sstep, len, offset))
    end
end

# `(i - j) * step` for two indices `i` and `j` of a range. An unsigned type can't represent a
# negative difference, so negate the product instead. (For floats, this compiles to code
# without branches, so that loops can be vectorized.)
function _range_offset(i::L, j::L, step) where {L<:Integer}
    # Only machine unsigned subtraction is known to wrap. A custom index
    # can return a signed displacement without defining an order.
    L <: BitUnsigned || return (i - j) * step
    x = (i < j ? j - i : i - j) * step
    # Negating a NaN product would flip its sign relative to a signed index.
    return i < j && !(x isa IEEEFloat && isnan(x)) ? -x : x
end

function _getindex_hiprec(r::StepRangeLen{T}, i::Integer) where T  # without rounding by T
    j = oftype(r.offset, i)
    # Form the offset in the element type if subtracting unsigned indices
    # or multiplying by a narrow stride could wrap before adding the reference.
    if T <: _RangeWrappingInteger && j isa _RangeWrappingInteger && r.step isa _RangeWrappingInteger &&
            sizeof(T) > sizeof(j)
        r.ref isa _RangeWrappingInteger && return r.ref + (j % T - r.offset % T) * (r.step % T)
        # A `BigInt` doesn't wrap around, so it needs the offset itself.
        r.ref isa BigInt && return r.ref + (big(j) - r.offset) * r.step
    end
    if r.ref isa IEEEFloat && j isa _RangeWrappingInteger && r.step isa _RangeWrappingInteger
        return r.ref + (j - r.offset) * r.step
    end
    # For a negative zero stride an unsigned displacement preserves the sign
    # of the product. At a nonfinite reference, changing its sign can
    # turn an infinite sum into NaN. Keep the original arithmetic here.
    if j isa Unsigned && r.ref isa IEEEFloat && r.step isa IEEEFloat &&
            isfinite(r.step) && (isequal(r.step, -zero(r.step)) || isinf(r.ref))
        return r.ref + (j - r.offset) * r.step
    end
    # An infinite rational step has no NaN for a zero displacement.
    # At the reference there is no displacement to apply.
    if r.step isa Rational && _range_real_parts(r) && isinf(r.step) && j == r.offset
        T <: Rational && return r.ref
        T <: AbstractFloat && return T(NaN)
    end
    shift = _range_offset(j, r.offset, r.step)
    # An unsigned length must not make a negative element unsigned.
    if j isa BitUnsigned && T <: BitSigned && r.ref isa BitSigned && r.step isa _RangeWrappingInteger
        return r.ref + signed(shift)
    end
    r.ref + shift
end

function getindex(r::LinRange{T}, s::OrdinalRange{S}) where {T, S<:Integer}
    @inline
    @boundscheck checkbounds(r, s)

    len = length(s)
    L = typeof(len)
    if S === Bool
        if len == 0
            return LinRange{T}(first(r), first(r), len)
        elseif len == 1
            if first(s)
                return LinRange{T}(first(r), first(r), len)
            else
                return LinRange{T}(first(r), first(r), zero(L))
            end
        else # length(s) == 2: `false:true` or `true:-1:false`
            x = first(s) ? first(r) : last(r)
            return LinRange{T}(x, x, oneunit(L))
        end
    else
        vfirst = unsafe_getindex(r, first(s))
        vlast  = unsafe_getindex(r, last(s))
        return LinRange{T}(vfirst, vlast, len)
    end
end

show(io::IO, r::AbstractRange) = print(io, repr(first(r)), ':', repr(step(r)), ':', repr(last(r)))
function show(io::IO, r::UnitRange)
    show(io, first(r))
    print(io, ':')
    show(io, last(r))
end
show(io::IO, r::OneTo) = print(io, "Base.OneTo(", r.stop, ")")
function show(io::IO, r::StepRangeLen)
    if !iszero(step(r))
        print(io, repr(first(r)), ':', repr(step(r)), ':', repr(last(r)))
    else
        # ugly temporary printing, to avoid 0:0:0 etc.
        print(io, "StepRangeLen(", repr(first(r)), ", ", repr(step(r)), ", ", repr(length(r)), ")")
    end
end

function ==(r::T, s::T) where {T<:AbstractRange}
    isempty(r) && return isempty(s)
    _has_length_one(r) && return _has_length_one(s) & (first(r) == first(s))
    (first(r) == first(s)) & (step(r) == step(s)) & (last(r) == last(s))
end

function ==(r::OrdinalRange, s::OrdinalRange)
    isempty(r) && return isempty(s)
    _has_length_one(r) && return _has_length_one(s) & (first(r) == first(s))
    (first(r) == first(s)) & (step(r) == step(s)) & (last(r) == last(s))
end

==(r::AbstractUnitRange, s::AbstractUnitRange) =
    (isempty(r) & isempty(s)) | ((first(r) == first(s)) & (last(r) == last(s)))

==(r::OneTo, s::OneTo) = last(r) == last(s)

# Equal big numbers need not share storage. Interpolation must see the same
# input type and sign of zero at each end.
_same_range_input(a, b) = a === b ||
    (a isa Union{BigInt,BigFloat,Rational{BigInt}} && typeof(a) === typeof(b) && isequal(a, b))

function ==(r::T, s::T) where {T<:LinRange}
    same = (isempty(r) & isempty(s)) |
           ((first(r) == first(s)) & (length(r) == length(s)) & (last(r) == last(s)))
    if same === true && _range_integer_type(typeof(length(r))) && !isempty(r) &&
            typeof(r.start) === typeof(r.stop)
        # Even at index one, zero times an infinite endpoint can give a NaN.
        # Endpoint types and signs of zero can also change the interpolation.
        a, b = first(r), last(r)
        if (_range_input_supported(a) && _range_input_supported(b)) &&
                (!isconcretetype(eltype(r)) || _linrange_key(a) !== nothing)
            # An abstract element type can still have identical inputs to
            # interpolation. Check the stored numbers, including their types.
            if _same_range_input(a, first(s)) && _same_range_input(b, last(s)) &&
                    typeof(a) === typeof(b) &&
                    isfinite(a) && isfinite(b)
                return true
            end
            return invoke(==, Tuple{AbstractRange,AbstractRange}, r, s)
        end
    end
    return same
end

# For a fixed integer element type even a wrapping progression is affine
# modulo the element width. A machine displacement added to a BigInt or
# fraction, however, must not have wrapped before the addition.
function _affine_range(r::StepRangeLen{T,R,S,L}) where {T,R,S,L}
    I = Union{_RangeWrappingInteger,BigInt}
    Q = Union{I,Rational{<:I}}
    T <: Q && R <: Q && S <: Q && L <: I || return false
    T <: _RangeWrappingInteger && R <: I && S <: I && return true
    isfinite(r.ref) && isfinite(r.step) || return false
    S <: _RangeWrappingInteger && L <: _RangeWrappingInteger || return true
    P = promote_type(S, L)
    P <: Signed || return isone(r.offset) && r.step >= 0 &&
        !last(mul_with_overflow((length(r) - r.offset) % P, r.step % P))
    left = one(P) - r.offset % P
    L <: Unsigned && left * (r.step % P) == typemin(P) && return false
    return !last(mul_with_overflow(left, r.step % P)) &&
           !last(mul_with_overflow((length(r) - r.offset) % P, r.step % P))
end

# Equal BigFloat values can have distinct storage. Compare the inputs to
# indexing, including the sign of zero, rather than the rounded endpoints.
function _same_srl_inputs(r, s)
    return _same_range_input(r.ref, s.ref) && _same_range_input(r.step, s.step) &&
           _same_range_input(r.offset, s.offset)
end

function ==(r::StepRangeLen, s::StepRangeLen)
    # Custom lengths need not support iteration over OneTo(length(r)).
    if typeof(r) === typeof(s) && !_range_integer_type(typeof(length(r)))
        return (isempty(r) & isempty(s)) |
               ((first(r) == first(s)) & (length(r) == length(s)) & (last(r) == last(s)))
    end
    if typeof(r) === typeof(s) && _same_srl_inputs(r, s) && length(r) == length(s) && !isempty(r)
        # All elements are equal to themselves, unless they are NaN. An infinite step gives
        # NaN at the offset; if there is any other NaN, the first or the last element is one.
        a, b, c = first(r), unsafe_getindex(r, r.offset), last(r)
        return (a == a) & (b == b) & (c == c)
    end
    if !_range_integer_type(typeof(length(r))) || !_range_integer_type(typeof(length(s)))
        return invoke(==, Tuple{AbstractRange,AbstractRange}, r, s)
    end
    # The elements are rounded after they are computed from the reference and the step, so
    # those in between can differ even if the first, the last and the rounded step are equal.
    length(r) == length(s) || return false
    # With different storage, the addition can wrap in just one range
    # before conversion to a wider element type.
    compatible = typeof(r) === typeof(s) || typeof(r.ref) === eltype(r) === eltype(s) === typeof(s.ref)
    if compatible && !isempty(r) && _affine_range(r) && _affine_range(s)
        # The last element shows whether all of them can be represented.
        return first(r) == first(s) && (isone(length(r)) ||
            (unsafe_getindex(r, 2) == unsafe_getindex(s, 2) && last(r) == last(s)))
    end
    anymissing = false
    for i in OneTo(length(r))
        eq = unsafe_getindex(r, i) == unsafe_getindex(s, i)
        if ismissing(eq)
            anymissing = true
        elseif !eq
            return false
        end
    end
    return anymissing ? missing : true
end

# Integer elements are exact, so the ends and the step determine them
function ==(r::StepRange{T,S}, s::StepRangeLen{T,T,S}) where {T<:Integer,S<:Integer}
    (isempty(r) | isempty(s)) && return isempty(r) & isempty(s)
    _has_length_one(r) && return _has_length_one(s) & (first(r) == first(s))
    (first(r) == first(s)) & (step(r) == step(s)) & (last(r) == last(s))
end
==(r::StepRangeLen{T,T,S}, s::StepRange{T,S}) where {T<:Integer,S<:Integer} = s == r

# Other ranges have the same elements if they compute them from the same numbers. Only compare the
# elements if those differ, since there can be billions, for example in a range of dates.
function ==(r::StepRange{T,S}, s::StepRangeLen{T,T,S}) where {T,S}
    if isone(s.offset) && length(r) == length(s) && first(r) == s.ref && step(r) == step(s)
        return true
    end
    return invoke(==, Tuple{AbstractRange,AbstractRange}, r, s)
end
==(r::StepRangeLen{T,T,S}, s::StepRange{T,S}) where {T,S} = s == r

_has_length_one(r::OrdinalRange) = first(r) == last(r)
_has_length_one(r::AbstractRange) = isone(length(r))

function ==(r::AbstractRange, s::AbstractRange)
    lr = length(r)
    if lr != length(s)
        return false
    elseif iszero(lr)
        return isempty(r) == isempty(s)
    end
    yr, ys = iterate(r), iterate(s)
    anymissing = false
    while yr !== nothing
        eq = yr[1] == ys[1]
        if ismissing(eq)
            anymissing = true
        elseif !eq
            return false
        end
        yr, ys = iterate(r, yr[2]), iterate(s, ys[2])
    end
    return anymissing ? missing : true
end

# A displacement need not have an ordering or a zero. Compare the last
# shared element instead of the steps for user-defined ranges.
function _cmp_range(r1, r2)
    typeof(r1) === typeof(r2) || return invoke(cmp, Tuple{AbstractVector,AbstractVector}, r1, r2)
    firstindex(r1) == firstindex(r2) || return cmp(firstindex(r1), firstindex(r2))
    (isempty(r1) || isempty(r2)) && return cmp(isempty(r2), isempty(r1))
    first(r1) != first(r2) && return cmp(first(r1), first(r2))
    n = min(lastindex(r1), lastindex(r2))
    x1, x2 = r1[n], r2[n]
    x1 != x2 && return cmp(x1, x2)
    cmp(length(r1), length(r2))
end

_range_integer_type(T) = T <: Union{_RangeWrappingInteger,Bool} || T === BigInt
function _range_real_type(T)
    # Machine integer ranges are used before the rest of Base is loaded.
    T <: Union{_RangeWrappingInteger,Bool} && return true
    # Avoid constructing the bounded Rational type for abstract float endpoints.
    T <: Union{BigInt,IEEEFloat,BigFloat} && return true
    I = Union{_RangeWrappingInteger,Bool,BigInt}
    return T <: Union{I,Rational{<:I},IEEEFloat,BigFloat}
end
# a concrete number type that is not Base's own
_range_foreign_type(T) = isconcretetype(T) && !_range_real_type(T)
# Only the endpoints and the step of such a range can be relied on. The elements between
# endpoints of two types can't be interpolated.
_range_step_only(r::StepRangeLen) = _range_foreign_type(eltype(r)) ||
    !(r.step isa TwicePrecision) && _range_foreign_type(typeof(r.step)) ||
    !isconcretetype(eltype(r)) && !(r.ref isa TwicePrecision) && _range_foreign_type(typeof(r.ref))
_range_step_only(r::LinRange) = _range_foreign_type(typeof(r.start)) || typeof(r.start) !== typeof(r.stop)
_range_real_parts(::OrdinalRange{E,S}) where {E,S} = _range_real_type(E) && _range_real_type(S)
function _range_real_parts(::StepRangeLen{T,R,S,L}) where {T,R,S,L}
    return _range_integer_type(L) && _range_real_type(T) &&
        (_range_real_type(R) || R <: TwicePrecision{<:Union{IEEEFloat,BigFloat}}) &&
        (_range_real_type(S) || S <: TwicePrecision{<:Union{IEEEFloat,BigFloat}})
end

# The first two elements determine an affine progression, including when
# the second has wrapped and comparing the raw steps would get the sign wrong.
function _cmp_affine_ranges(a, b)
    n = min(length(a), length(b))
    if n > 0
        c = cmp(first(a), first(b))
        iszero(c) || return c
        if n > 1
            # For exact interpolation rc2 sampled the last shared point.
            # Keep those arithmetic operations, including their overflow limits.
            i = a isa LinRange && eltype(a) <: Rational ? n : 2
            c = cmp(unsafe_getindex(a, i), unsafe_getindex(b, i))
            iszero(c) || return c
            # Throws if an element that both ranges have can't be represented.
            c = cmp(unsafe_getindex(a, n), unsafe_getindex(b, n))
            iszero(c) || return c
        end
    end
    return cmp(length(a), length(b))
end

_cmp_progression(r) = _range_real_parts(r)

function cmp(r1::T, r2::T) where {T<:StepRangeLen}
    _cmp_progression(r1) || return _cmp_range(r1, r2)
    # The length does not enter the indexing formula. Identical inputs give a
    # common prefix, including the signs of zeros and any NaNs.
    if _same_srl_inputs(r1, r2)
        n = min(length(r1), length(r2))
        # Throws if the first or the last shared element can't be represented.
        n > 0 && (first(r1); unsafe_getindex(r1, n))
        return cmp(length(r1), length(r2))
    end
    _affine_range(r1) && _affine_range(r2) && return _cmp_affine_ranges(r1, r2)
    return invoke(cmp, Tuple{AbstractVector, AbstractVector}, r1, r2)
end

function cmp(r1::T, r2::T) where {T<:LinRange}
    _range_integer_type(typeof(length(r1))) && _range_real_type(eltype(T)) || return _cmp_range(r1, r2)
    r1 === r2 && return 0
    length(r1) == length(r2) && _same_range_input(r1.start, r2.start) &&
        _same_range_input(r1.stop, r2.stop) && return 0
    exact = eltype(T) <: Rational{<:Union{_RangeWrappingInteger,BigInt}} &&
            length(r1) isa Union{_RangeWrappingInteger,BigInt} &&
            isfinite(r1.start) && isfinite(r1.stop) && isfinite(r2.start) && isfinite(r2.stop)
    if eltype(T) <: _RangeWrappingInteger || exact || (_constant_range(r1) && _constant_range(r2))
        return _cmp_affine_ranges(r1, r2)
    end
    return invoke(cmp, Tuple{AbstractVector, AbstractVector}, r1, r2)
end

function cmp(r1::T, r2::T) where {T<:OrdinalRange}
    _cmp_progression(r1) || return _cmp_range(r1, r2)
    # The first element and the step determine all elements of an `OrdinalRange` up to its end.
    # That is not so for `StepRangeLen` and `LinRange`, whose `step` may be rounded.
    if firstindex(r1) == firstindex(r2) && isequal(first(r1), first(r2)) && isequal(step(r1), step(r2))
        (isempty(r1) || isempty(r2)) && return cmp(isempty(r2), isempty(r1))
        # The endpoints give the order even when the length overflows.
        return isless(step(r1), zero(step(r1))) ? cmp(last(r2), last(r1)) : cmp(last(r1), last(r2))
    end
    # Usually finds a difference in the first two elements
    return invoke(cmp, Tuple{AbstractVector, AbstractVector}, r1, r2)
end

# The first two elements and the last one determine an integer range. Don't use `length` or
# `lastindex` here: they overflow for ranges such as `0:typemax(Int)`.
function cmp(r1::OrdinalRange{<:Integer}, r2::OrdinalRange{<:Integer})
    _range_real_parts(r1) && _range_real_parts(r2) || return _cmp_range(r1, r2)
    firstindex(r1) == firstindex(r2) || return cmp(firstindex(r1), firstindex(r2))
    (isempty(r1) || isempty(r2)) && return cmp(isempty(r2), isempty(r1))
    first(r1) == first(r2) || return cmp(first(r1), first(r2))
    one1, one2 = _has_length_one(r1), _has_length_one(r2)
    (one1 || one2) && return cmp(one2, one1)
    step(r1) == step(r2) || return cmp(step(r1), step(r2))
    # One range starts with the other, so the one that goes further is longer
    return step(r1) > zero(step(r1)) ? cmp(last(r1), last(r2)) : cmp(last(r2), last(r1))
end

intersect(r::OneTo, s::OneTo) = OneTo(min(r.stop,s.stop))
union(r::OneTo, s::OneTo) = OneTo(max(r.stop,s.stop))

function intersect(r::AbstractUnitRange{<:Integer}, s::AbstractUnitRange{<:Integer})
    lo = max(first(r), first(s))
    hi = min(last(r), last(s))
    if promote_typeof(lo, hi) <: Unsigned && hi < zero(hi)
        # No common element, but the type of the result can't represent `hi`, and neither
        # `lo - 1`, the stop of an empty range that starts at `lo`, if `lo` is zero.
        return max(lo, oneunit(lo)):zero(lo)
    end
    return lo:hi
end

intersect(i::Integer, r::AbstractUnitRange{<:Integer}) = range(max(i, first(r)), length=in(i, r))

intersect(r::AbstractUnitRange{<:Integer}, i::Integer) = intersect(i, r)

function intersect(r::AbstractUnitRange{<:Integer}, s::StepRange{<:Integer})
    if _range_foreign_type(eltype(r)) || _range_foreign_type(eltype(s)) || _range_foreign_type(typeof(step(s)))
        # Use only the operations that such a type has always needed.
        T = promote_type(eltype(r), eltype(s))
        isempty(s) && return StepRange{T}(first(r), +step(s), first(r)-step(s))
        sta, ste, sto = first_step_last_ascending(s)
        lo = first(r)
        hi = last(r)
        i0 = max(sta, lo + mod(sta - lo, ste))
        i1 = min(sto, hi - mod(hi - sta, ste))
        return StepRange{T}(i0, ste, i1)
    end
    if has_typemin_step(s)
        i = intersect_typemin_step(s, r)
        # Only a second element needs the negated step. The type doesn't have it,
        # so the elements come in the order of `s`.
        length(i) > 1 && return i
        return StepRange(first(i), oneunit(step(i)), last(i))
    end
    T = promote_type(eltype(r), eltype(s))
    sta, ste, sto = first_step_last_ascending(s)
    if ste < zero(ste)
        # Negating a step of `typemin` overflowed. Only a second element needs the step.
        sta < sto && throw(OverflowError("cannot negate a range step of typemin"))
        ste = oneunit(ste)
    end
    lo = max(first(r), sta)
    hi = min(last(r), sto)
    if lo <= hi
        lo = convert(T, _range_wrapping_add(lo, _mod_difference(sta, lo, ste)))
    end
    if lo > hi
        # The stop of an empty range is `start - 1`, which an unsigned type needs to be >= 0.
        if T <: Unsigned || ste isa Unsigned
            lo = max(lo, oneunit(lo))
        end
        return StepRange{T}(lo, ste, lo - oneunit(lo))
    end
    hi = convert(T, _range_wrapping_sub(hi, _mod_difference(hi, sta, ste)))
    return StepRange{T}(lo, ste, hi)
end

# `mod(x - y, m)` for `m > 0`, also if `x - y` overflows
function _mod_difference(x::Integer, y::Integer, m)
    a, b = mod(x, m), mod(y, m)
    d = a >= b ? a - b : m - (b - a)
    # A signed type makes it possible to add it to a negative number, with wrapping
    return d isa Unsigned ? d % promote_typeof(x, y) : d
end

function first_step_last_ascending(r::StepRange)
    if step(r) < zero(step(r))
        last(r), -step(r), first(r)
    else
        first(r), +step(r), last(r)
    end
end

# whether the step cannot be negated, because that overflows
has_typemin_step(r::StepRange) = step(r) < zero(step(r)) && -step(r) < zero(step(r))

# `intersect(r, s)` for a step of `typemin`, without negating the step
function intersect_typemin_step(r::StepRange{E}, s::AbstractUnitRange{<:Integer}) where {E<:Integer}
    T = promote_type(E, eltype(s))
    lo = max(last(r), first(s))
    hi = min(first(r), last(s))
    if lo <= hi
        lo, hi = convert(E, lo), convert(E, hi)
        # The size of the step is a power of two, so the remainder of a difference
        # consists of its low bits, which are right even if the difference overflows.
        mask = ~step(r) % E
        lo += (first(r) - lo) & mask
        hi -= (hi - first(r)) & mask
        lo <= hi && return StepRange{T}(hi, step(r), lo)
    end
    return StepRange{T}(oneunit(T), oneunit(step(r)), zero(T))
end

function intersect(r::StepRange{<:Integer}, s::AbstractUnitRange{<:Integer})
    if has_typemin_step(r)
        intersect_typemin_step(r, s)
    elseif step(r) < 0
        reverse(intersect(s, reverse(r)))
    else
        intersect(s, r)
    end
end

function intersect(r::StepRange, s::StepRange)
    R = StepRange{promote_type(eltype(r), eltype(s)), promote_type(typeof(step(r)), typeof(step(s)))}
    # The steps don't matter then, and may not have a common multiple (`Month` and `Day`)
    (isempty(r) || isempty(s)) && return _empty_steprange(R, first(r), step(r))

    start1, step1, stop1 = first_step_last_ascending(r)
    start2, step2, stop2 = first_step_last_ascending(s)
    # If negating a step of `typemin` wrapped around, `abs` corrects that in a wider type
    step1, step2 = map(abs, promote(step1, step2))
    ste = step(r) < zero(step(r)) ? -lcm(step1, step2) : lcm(step1, step2)

    lo, hi = max(start1, start2), min(stop1, stop2)
    if lo <= hi
        g = gcd(step1, step2)
        # The range that starts last contains `lo`
        i, j = start1 < start2 ?
            _common_offsets(promote(step2, step1, g, lo - start1, hi - lo)...) :
            _common_offsets(promote(step1, step2, g, lo - start2, hi - lo)...)
        if i <= j
            x, y = lo + i, lo + j
            return ste < zero(ste) ? R(y, ste, x) : R(x, ste, y)
        end
    end
    return _empty_steprange(R, first(r), ste)
end

# A user integer may support gcdx and ordinary arithmetic but provide neither
# wrapping operations nor a signed counterpart for invmod.
function _intersect_gcdx(r, s, ::Type{R}) where {R<:StepRange}
    (isempty(r) || isempty(s)) && return R(first(r), step(r), first(r) - step(r))
    a, u, b = first_step_last_ascending(r)
    c, v, d = first_step_last_ascending(s)
    h = lcm(u, v)
    descending = step(r) < zero(step(r))
    g, x, _ = gcdx(u, v)
    if !iszero(rem(a - c, g))
        return descending ? R(b, -h, b + h) : R(a, h, a - h)
    end
    # p is in both progressions. Clip p + k*h to their shared interval.
    p = a - x * div(a - c, g) * u
    lo = max(a + mod(p - a, h), c + mod(p - c, h))
    hi = min(b - mod(b - p, h), d - mod(d - p, h))
    return descending ? R(hi, -h, lo) : R(lo, h, hi)
end

# The same, but without overflow if the numbers are close to the limits of their type
function intersect(r::StepRange{<:Integer}, s::StepRange{<:Integer})
    R = StepRange{promote_type(eltype(r), eltype(s)), promote_type(typeof(step(r)), typeof(step(s)))}
    I = Union{Bool,BitInteger,BigInt}
    if !(r isa StepRange{<:I,<:I} && s isa StepRange{<:I,<:I})
        return _intersect_gcdx(r, s, R)
    end
    step1, step2 = Integer(step(r)), Integer(step(s))
    start1, stop1 = step1 < zero(step1) ? (last(r), first(r)) : (first(r), last(r))
    start2, stop2 = step2 < zero(step2) ? (last(s), first(s)) : (first(s), last(s))
    S = promote_typeof(step1, step2)
    # The result can't be descending if the type of the step is unsigned
    descending = step1 < zero(step1) && !(S <: Unsigned)

    # The size of a step and the difference of two elements of a range always fit in an unsigned
    # type that is as wide as the widest type, even if the elements themselves wrap around in it
    U = promote_typeof(start1, step1, start2, step2)
    if U <: Union{Bool,BitInteger}
        U = unsigned(U)
    end
    a = step1 < zero(step1) ? -%(step1 % U) : step1 % U
    b = step2 < zero(step2) ? -%(step2 % U) : step2 % U
    g = gcd(a, b)

    # If the least common multiple doesn't fit in the type of the step, use some other step.
    # That is only wrong if there are two or more elements.
    l, overflow = mul_with_overflow(a, div(b, g))
    l = descending ? -%(l) : l
    ste = l % S
    fits = !overflow && ste % U == l && (ste < zero(ste)) == descending
    if !fits
        ste = descending ? -oneunit(S) : oneunit(S)
    end

    lo, hi = max(start1, start2), min(stop1, stop2)
    if lo <= hi
        i, j = start1 < start2 ?
            _common_offsets(b, a, g, lo % U -% start1 % U, hi % U -% lo % U) :
            _common_offsets(a, b, g, lo % U -% start2 % U, hi % U -% lo % U)
        if i <= j
            fits || i == j ||
                throw(OverflowError(LazyString("step of the intersection does not fit in ", S)))
            x, y = lo +% i % typeof(lo), lo +% j % typeof(lo)
            return descending ? R(y, ste, x) : R(x, ste, y)
        end
    end
    start = first(r) % eltype(R)
    if S <: Unsigned
        # `StepRange` computes the end of an empty range in this type, so it can't be negative
        start = max(start, oneunit(start))
    end
    stop = (descending ? start +% oneunit(start) : start -% oneunit(start)) % eltype(R)
    return _empty_steprange(R, start, ste, stop)
end

# Find the multiples of `a` in `0:len` that are a multiple of `b` if `d` is added to them.
# Return the first and the last one, or if there are none, a first one that is greater.
# `g` is `gcd(a, b)`.
function _common_offsets(a::T, b::T, g::T, d::T, len::T) where {T}
    iszero(rem(d, g)) || return a, zero(a)
    # `d + i*a` is a multiple of `b` for one `i` in `0:m-1`, and then for every `m`-th one
    m = div(b, g)
    i = _mulmod(m - rem(div(d, g), m), invmod(div(a, g), m), m)
    n = div(len, a)
    i <= n || return a, zero(a)
    return i * a, (n - rem(n - i, m)) * a
end

# `mod(x * y, m)`, also if `x * y` overflows
function _mulmod(x::T, y::T, m::T) where {T<:Integer}
    xy, overflow = mul_with_overflow(x, y)
    return overflow ? oftype(m, mod(widemul(x, y), m)) : mod(xy, m)
end

function _empty_steprange(::Type{R}, start, step) where {R<:StepRange}
    start = convert(eltype(R), start)
    stop = step < zero(step) ? start + oneunit(step) : start - oneunit(step)
    return _empty_steprange(R, start, step, stop)
end

# `start` and `stop` differ by one. They are swapped if `stop` wrapped around, so that the
# range is always empty.
function _empty_steprange(::Type{R}, start, step, stop) where {R<:StepRange}
    lo, hi = minmax(start, stop)
    return step < zero(step) ? R(lo, step, hi) : R(hi, step, lo)
end

const _OrderedRealRange = Union{OrdinalRange{<:Real},LinRange{<:Real},StepRangeLen{<:Real}}

# Linear interpolation can change the first sign of zero. Other ranges
# have direct endpoints even when their length cannot be indexed by Int.
_range_descends(r) = isless(last(r), first(r))
_range_descends(r::LinRange{<:AbstractFloat}) = isless(r[end], r[begin])

# The clamped last element can reverse the order of a run of signed zeros.
# In that case neither sorting the matches nor reversing them is valid.
_ordered_for_intersection(r) = r isa _OrderedRealRange
function _ordered_for_intersection(r::LinRange{<:AbstractFloat})
    length(r) > 2 && iszero(last(r)) || return true
    a, b = r[end-1], r[end]
    return !iszero(a) || isequal(a, b) || isless(b, a) == _range_descends(r)
end
_ordered_for_intersection(r::StepRangeLen) = r isa _OrderedRealRange && !_wraps(r)
function _ordered_for_intersection(r::StepRangeLen{<:AbstractFloat})
    return (isfinite(step(r)) || length(r) <= 2) && !_wraps(r)
end
# Whether the distance of an end point from `r.ref` passes the end of its integer type.
function _wraps(r::StepRangeLen)
    r.step isa BitInteger && r.offset isa BitInteger || return false
    if !(r.step isa BitSigned && r.offset isa BitSigned && (r.ref isa BitSigned || !(r.ref isa BitInteger)))
        # An unsigned number in between can wrap around and the sum be right again,
        # so compare with the exact end points.
        W = sizeof(r.step) < 16 && sizeof(r.offset) < 16 && !(r.ref isa Union{Int128,UInt128}) ? Int128 : BigInt
        return any((1, length(r))) do i
            d = (oftype(r.offset, i) - r.offset) * r.step
            n = W(i) - W(r.offset)
            exact, over = W === Int128 ? mul_with_overflow(n, Int128(r.step)) : (n * r.step, false)
            over && return true
            r.ref isa BitInteger || return d != exact
            e = r.ref + d
            return (eltype(r) <: BitInteger ? e % eltype(r) : e) != W(r.ref) + exact
        end
    end
    return any((1, length(r))) do i
        n, over = sub_with_overflow(oftype(r.offset, i), r.offset)
        d, wide = mul_with_overflow(promote(n, r.step)...)
        over || wide || r.ref isa BitInteger && last(add_with_overflow(promote(r.ref, d)...))
    end
end

function intersect(r1::AbstractRange, r2::AbstractRange)::AbstractVector
    # As for a vector, only ask the longer range about membership.
    bymembership = _intersection_by_membership(r1) || _intersection_by_membership(r2)
    # An unordered second range still gives the right matches. Sort those
    # matches when reversing them cannot recover the first range's order.
    # Combine the two Boolean tests without narrowing r2 to a union of
    # range families at the recursive call. Keep dispatch on both ranges.
    # A second recursive call would lose the type for abstract inputs.
    # Without a common concrete type the matches are the shorter range's own elements.
    # A range of any type may not compare a number with another element, so it isn't asked then.
    mixed = !isconcretetype(promote_eltype(r1, r2)) && !isempty(r2) && (eltype(r1) <: Real ||
        isconcretetype(eltype(r1)) || (first(r1) isa Number) == (first(r2) isa Number))
    if length(r1) > length(r2) && (bymembership || mixed || (_ordered_for_intersection(r1) & (r2 isa _OrderedRealRange)))
        common = intersect(r2, r1)
        bymembership && return common
        if mixed
            length(common) > 1 || return common
            places = Int[something(findfirst(==(y), r1), 0) for y in common]
            return eltype(common)[common[i] for i in sortperm(places)]
        elseif length(common) > 1
            # The end points of `r2` don't tell the order of its elements if some of them wrap.
            rev = _range_descends(r1)
            issorted(common; rev) || sort!(common; rev)
        end
        return common
    end
    if bymembership
        u = unique(r1)
        T = promote_eltype(u, r2)
        return T[x for x in u if x in r2]
    end

    if eltype(r1) <: AbstractFloat
        # A zero step does not imply one sign of zero. Deduplicate matches.
        T = promote_eltype(r1, r2)
        # Only a single isequal class can match a constant progression.
        if r1 isa _RoundedRange && !isempty(r1) && _constant_range(r1)
            x = r1[begin]
            return _in_set(x, r2) ? T[x] : T[]
        end
        return unique!(T[x for x in r1 if _in_set(x, r2)])
    end
    # An element can come again where a range wraps around, whatever its step is.
    wraps = r1 isa StepRangeLen && _wraps(r1)
    wraps || (r1 = unique(r1))
    T = promote_eltype(r1, r2)

    common = T[x for x in r1 if _in_set(x, r2)]
    return wraps ? unique!(common) : common
end

function intersect(r1::AbstractRange, r2::AbstractRange, r3::AbstractRange, r::AbstractRange...)
    i = intersect(intersect(r1, r2), r3)
    for t in r
        i = intersect(i, t)
    end
    i
end

# _findin (the index of intersection)
function _findin(r::AbstractRange{<:Integer}, span::AbstractUnitRange{<:Integer})
    fspan = first(span)
    lspan = last(span)
    fr = first(r)
    lr = last(r)
    if isempty(r) || isempty(span) || max(fr, lr) < fspan || min(fr, lr) > lspan
        ifirst, ilast = 1, 0
    elseif step(r) >= 0
        ifirst = searchsortedfirst(r, fspan)
        ilast = searchsortedlast(r, lspan)
    else
        ifirst = searchsortedfirst(r, lspan, Reverse)
        ilast = searchsortedlast(r, fspan, Reverse)
    end
    # Keep the same empty range for a gap as for a span beyond either end.
    r isa LinRange && ifirst > ilast && return 1:1:0
    r isa AbstractUnitRange ? (ifirst:ilast) : (ifirst:1:ilast)
end

issubset(r::OneTo, s::OneTo) = r.stop <= s.stop

issubset(r::AbstractUnitRange{<:Integer}, s::AbstractUnitRange{<:Integer}) =
    isempty(r) || (first(r) >= first(s) && last(r) <= last(s))

## linear operations on ranges ##

-(r::OrdinalRange) = check_negated_step(range(-first(r), step=negate(step(r)), length=length(r)), r, -)

# `s` should be `f.(r)`, and was made with the step `negate(step(r))`. For a step of `typemin`,
# this overflows to `typemin` again.
function check_negated_step(s::AbstractRange, r::OrdinalRange, f)
    @inline
    # Only a fixed-width step can wrap. Do not ask a custom range for it again.
    r isa StepRange{<:Union{BitInteger,BigInt,Rational{<:BitInteger}},<:BitInteger} || return s
    return step(s) != step(r) ? s : check_typemin_step(s, r, f)
end
function check_typemin_step(s::AbstractRange, r::OrdinalRange, f)
    @noinline
    if isempty(r)
        return isempty(s) ? s : oftype(s, zero(first(s)):step(s):oneunit(first(s)))
    end
    # The wrong step does not matter for a single element, or if the elements wrap around as well
    n = length(r)
    n == length(s) && (n == 1 || unsafe_getindex(s, 2) == f(first(r) + step(r))) && return s
    throw(OverflowError(LazyString("negating the step of the range ", r, " overflows")))
end

# Dispatch on the step so each branch constructs a known range type.
-(r::StepRangeLen{T,R,S,L}) where {T,R,S,L} =
    _negated_zeros(StepRangeLen{T,R,S,L}(-r.ref, -r.step, r.len, r.offset), r)

# `s` is made of the negated parts of `r`. If zeros of both signs are added, the sum is 0.0 for `r`
# and for `s`, although the negative of 0.0 is -0.0.
function _negated_zeros(s::StepRangeLen{T,R,S,L}, r::StepRangeLen) where {T,R,S,L}
    T <: IEEEFloat && R <: Union{IEEEFloat,TwicePrecision} && S <: Union{IEEEFloat,TwicePrecision} || return s
    iszero(_parts(s.ref)[1]) && iszero(_parts(s.step)[1]) && s.len > 0 || return s
    a, b = T(-first(r)), T(-last(r))
    isequal(a, b) && !(isequal(a, first(s)) && isequal(b, last(s))) || return s
    return StepRangeLen{T,R,S,L}(_scale_part(R, a), _scale_part(S, a), s.len)
end
function -(r::LinRange)
    start = -r.start
    LinRange{typeof(start)}(start, -r.stop, length(r))
end

# promote eltype if at least one container wouldn't change, otherwise join container types.
el_same(::Type{T}, a::Type{<:AbstractArray{T,n}}, b::Type{<:AbstractArray{T,n}}) where {T,n}   = a # we assume a === b
el_same(::Type{T}, a::Type{<:AbstractArray{T,n}}, b::Type{<:AbstractArray{S,n}}) where {T,S,n} = a
el_same(::Type{T}, a::Type{<:AbstractArray{S,n}}, b::Type{<:AbstractArray{T,n}}) where {T,S,n} = b
el_same(::Type, a, b) = promote_typejoin(a, b)

promote_rule(a::Type{UnitRange{T1}}, b::Type{UnitRange{T2}}) where {T1,T2} =
    el_same(promote_type(T1, T2), a, b)
UnitRange{T}(r::UnitRange{T}) where {T<:Real} = r
UnitRange{T}(r::UnitRange) where {T<:Real} = UnitRange{T}(r.start, r.stop)

promote_rule(a::Type{OneTo{T1}}, b::Type{OneTo{T2}}) where {T1,T2} =
    el_same(promote_type(T1, T2), a, b)
OneTo{T}(r::OneTo{T}) where {T<:Integer} = r
OneTo{T}(r::OneTo) where {T<:Integer} = OneTo{T}(r.stop)

promote_rule(a::Type{OneTo{T1}}, ::Type{UR}) where {T1,UR<:AbstractUnitRange} =
    promote_rule(UnitRange{T1}, UR)

promote_rule(a::Type{UnitRange{T1}}, ::Type{UR}) where {T1,UR<:AbstractUnitRange} =
    promote_rule(a, UnitRange{eltype(UR)})
UnitRange{T}(r::AbstractUnitRange) where {T<:Real} = UnitRange{T}(first(r), last(r))
UnitRange(r::AbstractUnitRange) = UnitRange(first(r), last(r))

AbstractUnitRange{T}(r::AbstractUnitRange{T}) where {T} = r
AbstractUnitRange{T}(r::UnitRange) where {T} = UnitRange{T}(r)
AbstractUnitRange{T}(r::OneTo) where {T} = OneTo{T}(r)

OrdinalRange{T, S}(r::OrdinalRange) where {T, S} = StepRange{T, S}(r)
OrdinalRange{T, T}(r::AbstractUnitRange) where {T} = AbstractUnitRange{T}(r)

function promote_rule(::Type{StepRange{T1a,T1b}}, ::Type{StepRange{T2a,T2b}}) where {T1a,T1b,T2a,T2b}
    Tb = promote_type(T1b, T2b)
    # el_same only operates on array element type, so just promote second type parameter
    el_same(promote_type(T1a, T2a), StepRange{T1a,Tb}, StepRange{T2a,Tb})
end
StepRange{T1,T2}(r::StepRange{T1,T2}) where {T1,T2} = r
StepRange{T}(r::StepRange{T}) where {T} = r
StepRange(r::StepRange) = r

promote_rule(a::Type{StepRange{T1a,T1b}}, ::Type{UR}) where {T1a,T1b,UR<:AbstractUnitRange} =
    promote_rule(a, StepRange{eltype(UR), eltype(UR)})
StepRange{T1,T2}(r::AbstractRange) where {T1,T2} =
    StepRange{T1,T2}(convert(T1, first(r)), convert(T2, step(r)), convert(T1, last(r)))
StepRange(r::OrdinalRange{T,S}) where {T,S} = StepRange{T,S}(first(r), step(r), last(r))
StepRange{T}(r::OrdinalRange{<:Any,S}) where {T,S} = StepRange{T,S}(first(r), step(r), last(r))
(StepRange{T1,T2} where T1)(r::AbstractRange) where {T2} = StepRange{eltype(r),T2}(r)
StepRange(r::StepRangeLen) = StepRange{eltype(r)}(r)
StepRange{T}(r::StepRangeLen{<:Any,<:Any,S}) where {T,S} = StepRange{T,S}(r)

function promote_rule(::Type{StepRangeLen{T1,R1,S1,L1}},::Type{StepRangeLen{T2,R2,S2,L2}}) where {T1,T2,R1,R2,S1,S2,L1,L2}
    R, S, L = promote_type(R1, R2), promote_type(S1, S2), promote_type(L1, L2)
    el_same(promote_type(T1, T2), StepRangeLen{T1,R,S,L}, StepRangeLen{T2,R,S,L})
end
StepRangeLen{T,R,S,L}(r::StepRangeLen{T,R,S,L}) where {T,R,S,L} = r
StepRangeLen{T,R,S,L}(r::StepRangeLen) where {T,R,S,L} =
    StepRangeLen{T,R,S,L}(convert(R, r.ref), convert(S, r.step), convert(L, r.len), convert(L, r.offset))
StepRangeLen{T}(r::StepRangeLen) where {T} =
    StepRangeLen(convert(T, r.ref), convert(T, r.step), r.len, r.offset)

promote_rule(a::Type{StepRangeLen{T,R,S,L}}, ::Type{OR}) where {T,R,S,L,OR<:AbstractRange} =
    promote_rule(a, StepRangeLen{eltype(OR), eltype(OR), eltype(OR), Int})
StepRangeLen{T,R,S,L}(r::AbstractRange) where {T,R,S,L} =
    StepRangeLen{T,R,S,L}(R(first(r)), S(step(r)), length(r))
StepRangeLen{T}(r::AbstractRange) where {T} =
    StepRangeLen(T(first(r)), T(step(r)), length(r))
StepRangeLen(r::AbstractRange) = StepRangeLen{eltype(r)}(r)

function promote_rule(a::Type{LinRange{T1,L1}}, b::Type{LinRange{T2,L2}}) where {T1,T2,L1,L2}
    L = promote_type(L1, L2)
    el_same(promote_type(T1, T2), LinRange{T1,L}, LinRange{T2,L})
end
LinRange{T,L}(r::LinRange{T,L}) where {T,L} = r
LinRange{T,L}(r::AbstractRange) where {T,L} = LinRange{T,L}(first(r), last(r), length(r))
LinRange{T}(r::AbstractRange) where {T} = LinRange{T,typeof(length(r))}(first(r), last(r), length(r))
LinRange(r::AbstractRange{T}) where {T} = LinRange{T}(r)

promote_rule(a::Type{LinRange{T,L}}, ::Type{OR}) where {T,L,OR<:OrdinalRange} =
    promote_rule(a, LinRange{eltype(OR),L})

promote_rule(::Type{LinRange{A,L}}, b::Type{StepRangeLen{T2,R2,S2,L2}}) where {A,L,T2,R2,S2,L2} =
    promote_rule(StepRangeLen{A,A,A,L}, b)

## concatenation ##

function vcat(rs::AbstractRange{T}...) where T
    n::Int = 0
    for ra in rs
        n = checked_add(n, length(ra))
    end
    a = Vector{T}(undef, n)
    i = 1
    for ra in rs
        # The length can wrap, as in `Array{T,1}(r)`
        ra isa UnitRange{Int} && length(ra) <= 0 && !isempty(ra) && _collection_too_long()
        for x in ra
            !_fixed_count(ra) && i > n && _collection_too_long()
            @inbounds a[i] = x
            i += 1
        end
    end
    return _finish_collection(a, i)
end

# This method differs from that for AbstractArrays as it
# use iteration instead of indexing. This works even if certain
# non-standard ranges don't support indexing.
# See https://github.com/JuliaLang/julia/pull/27302
# Similarly, collect(r::AbstractRange) uses iteration
function Array{T,1}(r::AbstractRange{T}) where {T}
    a = Vector{T}(undef, length(r))
    if r isa UnitRange{Int} && isempty(a) && !isempty(r)
        _collection_too_long()
    end
    i = 1
    for x in r
        !_fixed_count(r) && i > length(a) && _collection_too_long()
        @inbounds a[i] = x
        i += 1
    end
    return _finish_collection(a, i, r)::Vector{T}
end
collect(r::AbstractRange) = Array(r)

function _reverse(r::OrdinalRange, ::Colon)
    @inline
    st = step(r)
    # Only fixed-width steps can wrap to themselves on negation.
    st isa _RangeWrappingInteger || return (:)(last(r), negate(st), first(r))
    if st isa Unsigned && st > typemax(signed(typeof(st)))
        return StepRange(last(r), -signed(widen(st)), first(r))
    end
    start, stop = last(r), first(r)
    revstep = negate(st)
    if revstep == st
        # The step is `typemin`, so negating it overflows. This matters only if there is a second element.
        start < stop && throw_reverse_overflow(r)
        start, stop = stop, start
    end
    if r isa StepRange{<:_RangeWrappingInteger} && typeof(revstep) === eltype(r) && revstep != st
        return _aligned_endpoints(start, revstep, stop)
    end
    return (:)(start, revstep, stop)
end
# Skip alignment only when the endpoints are known to be whole strides
# apart, either from a checked count or by reversing an aligned range.
@eval _aligned_endpoints(start::T, stop::T) where {T<:_RangeWrappingInteger} =
    $(Expr(:new, :(UnitRange{T}), :start, :stop))
@eval _aligned_endpoints(start::T, st::S, stop::T) where {T<:_RangeWrappingInteger,S<:Union{Bool,_RangeWrappingInteger}} =
    $(Expr(:new, :(StepRange{T,S}), :start, :st, :stop))
function throw_reverse_overflow(r)
    @noinline
    throw(OverflowError(LazyString("cannot reverse the range ", r, " because negating its step overflows")))
end
function _reverse(r::StepRangeLen{T,R,<:Any,L}, ::Colon) where {T,R,L}
    @inline
    # If `r` is empty, `length(r) - r.offset + 1 will be nonpositive hence
    # invalid. As `reverse(r)` is also empty, any offset would work so we keep
    # `r.offset`
    offset = isempty(r) ? r.offset : length(r)-r.offset+1
    if !isempty(r) && _has_zero_boundary(r)
        # The offset is the first element after the sign change.
        isone(r.offset) && return r
        offset += oneunit(offset)
    end
    step = negate(r.step)
    return StepRangeLen{T,R,typeof(step),L}(r.ref, step, length(r), offset)
end
_reverse(r::LinRange{T}, ::Colon) where {T} = typeof(r)(r.stop, r.start, length(r))

## sorting ##

const _RoundedRange = Union{LinRange{<:AbstractFloat},StepRangeLen{<:AbstractFloat}}

# Preserve constant-time operations on constant ranges too. A zero step
# with a negative zero reference can give *both* signs of zero.
function _constant_range(r::LinRange{T}) where T
    Sort._order_precision(T, length(r)) || return false
    a = r.start
    # BigFloat interpolation uses two fused operations. Underflow or a
    # smaller current precision can change the interior.
    return isfinite(a) && isequal(a, r.stop) && !isequal(a, -zero(T)) &&
           (T <: IEEEFloat || (precision(a) <= precision(T) &&
            (iszero(a) || abs(a) >= 2 * floatmin(T))))
end
function _constant_range(r::StepRangeLen{T}) where T
    Sort._order_precision(T, length(r)) || return false
    if r isa StepRangeLen{T,<:TwicePrecision,<:TwicePrecision}
        h = r.step.hi
        h isa IEEEFloat && typeof(r.ref.hi) === typeof(h) && iszero(r.step.lo) || return false
    elseif _range_real_parts(r) && r.step isa Union{Integer,Rational}
        return iszero(r.step) && isequal(first(r), last(r))
    else
        h = r.step
        (r.ref isa Union{IEEEFloat,BigFloat} && h isa Union{IEEEFloat,BigFloat}) ||
            (typeof(r.ref) === typeof(h) && Sort._order_precision(typeof(h), length(r))) || return false
    end
    return iszero(h) && isfinite(oftype(h, length(r))) && isequal(first(r), last(r))
end

# Non-strict order suffices for issorted and for comparing the extreme
# values in allequal. Rounded multiplication and addition are monotone.
# With zero low parts the final add12 rounds the same sum again. Exclude
# overflow in the split sum, which can put NaNs at either end.
function _monotone_rounded(r::StepRangeLen{T}) where T
    length(r) isa BitInteger || return false
    if r.ref isa IEEEFloat && r.step isa IEEEFloat
        return isfinite(r.ref) && isfinite(r.step) && !iszero(r.step) &&
               (T <: IEEEFloat || T === AbstractFloat)
    elseif T <: IEEEFloat && r isa StepRangeLen{T,TwicePrecision{T},TwicePrecision{T}}
        return iszero(r.ref.lo) && iszero(r.step.lo) && !iszero(r.step.hi) &&
               isfinite(first(r)) && isfinite(last(r))
    end
    return false
end
function _monotone_rounded(r::LinRange{T}) where T
    # With distinct finite endpoints the interpolated part is monotone.
    # The final value is forced to b, so check the join explicitly.
    T <: IEEEFloat && length(r) isa BitInteger && length(r) <= maxintfloat(Float64) || return false
    a, b = r.start, r.stop
    isfinite(Float64(b) - Float64(a)) && a != b || return false
    x = unsafe_getindex(r, length(r) - oneunit(length(r)))
    return a < b ? !isless(b, x) : !isless(x, b)
end

function issorted(r::_RoundedRange)
    length(r) <= 1 && return true
    # Another number type may have no more than the operations of `step`.
    _range_step_only(r) && return step(r) >= zero(step(r))
    _monotone_rounded(r) && return !isless(last(r), first(r))
    h = Sort._order_step(r; scan=false)
    !iszero(h) && return h > 0
    return _constant_range(r) || Sort._range_pairs((a, b) -> !isless(b, a), r, length(r))
end

# Use the ordinary range sort and permutation below. In particular,
# an empty comprehension needs the return type from the range type
# alone. A stable permutation of tied blocks need not be a range.
issorted(r::AbstractUnitRange) = true
# A machine step range can have a wrapped length. Other ranges can
# provide length without implementing either endpoint.
issorted(r::StepRange{<:_RangeWrappingInteger,<:_RangeWrappingInteger}) =
    isempty(r) || _has_length_one(r) || step(r) >= zero(step(r))
issorted(r::AbstractRange) = length(r) <= 1 || step(r) >= zero(step(r))

sort(r::AbstractUnitRange) = r
sort!(r::AbstractUnitRange) = r

# A range with an infinite end or step can contain a NaN and so not be sorted. The sign of
# the step decides then, unless the step has underflowed.
_sorts_forward(r::AbstractRange) = issorted(r)
_sorts_forward(r::_RoundedRange) = issorted(r) || step(r) >= zero(step(r)) && !(last(r) < first(r))

sort(r::AbstractRange) = _sorts_forward(r) ? r : reverse(r)

sortperm(r::AbstractUnitRange) = eachindex(r)
sortperm(r::AbstractRange) = _sorts_forward(r) ? (firstindex(r):1:lastindex(r)) : (lastindex(r):-1:firstindex(r))
# Match the accumulator of sum on a vector, even for an unsigned range
# with a signed length or step.
_range_sum_type(::Type{T}) where T = typeof(add_sum(zero(T), zero(T)))

function sum(r::OrdinalRange{T,<:_RangeWrappingInteger}) where {T<:_RangeWrappingInteger}
    # Distinguishing a wrapped count from an empty range needs extra
    # endpoint reads. Preserve the ordinary formula for user-defined ranges.
    Unit = Union{UnitRange{<:_RangeWrappingInteger},OneTo{<:_RangeWrappingInteger}}
    r isa Union{Unit,StepRange,IdentityUnitRange{<:Unit},Slice{<:Unit}} ||
        return invoke(sum, Tuple{AbstractRange{<:Real}}, r)
    # The common type of the count, the elements and the step, so an `Int` for a unit range of
    # small integers, also if they are unsigned (where the sum of a vector is a `UInt`), as
    # `test/reduce.jl` has it. provisional, crutcher/verne#3582
    P = promote_typeof(length(r), first(r), step(r))
    isempty(r) && return zero(P)
    # n - 1 fits in the unsigned word even if n itself wrapped to zero.
    # Pair opposite ends for even lengths, use the middle element for odd.
    n = length(r) % P
    h = (n - one(P)) >>> 1
    a = first(r) % P
    return iseven(n) ? (h + one(P)) * (a + last(r) % P) : n * (a + h * (step(r) % P))
end


function _integer_lin_sum(r::LinRange{<:_RangeWrappingInteger})
    if r isa LinRange{Int,Int}
        # The product is even because the stride is integral. For signed
        # endpoints and length the entire product fits in twice the width.
        ends, carry = add_with_overflow(first(r), last(r))
        product, overflow = mul_with_overflow(ends, length(r))
        !(carry | overflow) && return Float64(product >> 1)
        return Float64(((widen(first(r)) + last(r)) * length(r)) >> 1)
    end
    # Half the product fits in twice the larger word size. Divide the
    # even factor first and round just once, after the multiplication.
    W = widen(promote_type(eltype(r), signed(typeof(length(r)))))
    # The length is nonnegative and fits in W even when W is unsigned.
    n = length(r) isa _RangeWrappingInteger ? length(r) % W : W(length(r))
    ends = W(first(r)) + W(last(r))
    total = iseven(n) ? (n >> 1) * ends : n * (ends >> 1)
    return typeof(step(r))(total)
end

function _in_integer_linrange(x, r::LinRange{T}) where {T<:_RangeWrappingInteger}
    isempty(r) && return false
    a, b = first(r), last(r)
    isinteger(x) && min(a, b) <= x <= max(a, b) || return false
    a == b && return true
    return iszero(rem(_range_distance(a, T(x)), _linstride(r)))
end

function sum(r::AbstractRange{<:Real})
    if r isa LinRange{<:_RangeWrappingInteger} && _is_builtin_integer(r.len)
        return _integer_lin_sum(r)
    end
    l = length(r)
    # note that a little care is required to avoid overflow in l*(l-1)/2
    return l * first(r) + (iseven(l) ? (step(r) * (l-1)) * (l>>1)
                                     : (step(r) * l) * ((l-1)>>1))
end

# The element where the step leads to, if any. A step can wrap, and a sum can round, so that the
# elements are not in order. A search can miss one then that is found here.
function _element_near(x, r)
    h = step(r)
    n = (x - r[begin]) / h
    isfinite(n) && !iszero(h) || return nothing
    n = round(n)
    return 0 <= n < length(r) ? r[Integer(n) + 1] : nothing
end
function _in_range(x, r::AbstractRange)
    isempty(r) && return false
    f, l = first(r), last(r)
    # Separated LinRange endpoints are necessarily finite. Otherwise the
    # first indexed value can be NaN even when the stored start is finite.
    separated = r isa LinRange{<:IEEEFloat} && Sort._separated(r, f, step(r), l)
    if r isa LinRange{<:AbstractFloat} && !separated && !(isfinite(f) & isfinite(l))
        return r[begin] == x || r[end] == x
    elseif r isa StepRangeLen{<:AbstractFloat} && !(isfinite(f) & isfinite(l))
        # An infinite step can put a NaN between matching infinities.
        (f == x || l == x) && return true
    end
    # Check for NaN, Inf, and large x that may overflow in the next calculation.
    f <= x <= l || l <= x <= f || return false
    # A rounded step can place the estimate outside the range. Search with
    # numeric ordering here, since in treats opposite zero signs alike.
    if (r isa LinRange{<:AbstractFloat} && !separated) ||
            (r isa StepRangeLen{<:AbstractFloat} && !Sort._separated(r, f, step(r), l))
        _element_near(x, r) == x && return true
        order = f <= l ? Order.Lt(<) : Order.ReverseOrdering(Order.Lt(<))
        i = searchsortedfirst(r, x, order)
        return i <= lastindex(r) && r[i] == x
    end
    !separated && iszero(step(r)) && return true
    n = round(Integer, (x - f) / step(r)) + 1
    n >= 1 && n <= length(r) && r[n] == x
end
# Whether `x` is an element of a range that wraps around, where neither the end points nor
# the remainder by the step tell it. `nothing` if the range is too long to look.
function _in_wrapped(x, r::StepRangeLen{T}) where {T<:_RangeWrappingInteger}
    isinteger(x) && typemin(T) <= x <= typemax(T) || return false
    if !(r.ref isa BitInteger && sizeof(T) == sizeof(r.ref) == sizeof(r.step) == sizeof(r.offset))
        return length(r) <= 1 << 20 ? any(==(x), r) : nothing
    end
    # All is modulo a power of two: find the first `k` with `first(r) + k*step == x`
    s, d = unsigned(r.step), T(x) % unsigned(T) - first(r) % unsigned(T)
    iszero(s) && return iszero(d)
    t = trailing_zeros(s)
    trailing_zeros(d) >= t || return false
    odd = s >> t
    inverse = odd
    for _ in 1:6 # each step doubles the number of right bits, three at first
        inverse *= 0x02 - odd * inverse
    end
    k = ((d >> t) * inverse) & (typemax(d) >> t)
    return k < length(r)
end
in(x::Real, r::AbstractRange{<:Real}) = _in_range(x, r)
# This method needs to be defined separately since -(::T, ::T) can be implemented
# even if -(::T, ::Real) is not
in(x::T, r::AbstractRange{T}) where {T} = _in_range(x, r)

in(x::Integer, r::AbstractUnitRange{<:Integer}) = (first(r) <= x) & (x <= last(r))

function in(x::Real, r::AbstractRange{T}) where {T<:Integer}
    if r isa LinRange{<:_RangeWrappingInteger} && _is_builtin_real(x) && _is_builtin_integer(r.lendiv)
        return _in_integer_linrange(x, r)
    end
    if r isa StepRangeLen && T <: BitInteger && !isempty(r) && _wraps(r)
        found = _in_wrapped(x, r)
        found === nothing || return found
    end
    return isinteger(x) && !isempty(r) &&
        (iszero(step(r)) ? x == first(r) : (x >= minimum(r) && x <= maximum(r) &&
            (mod(convert(T,x),step(r))-mod(first(r),step(r)) == 0)))
end
in(x::AbstractChar, r::AbstractRange{<:AbstractChar}) =
    !isempty(r) &&
    (iszero(step(r)) ? x == first(r) : (x >= minimum(r) && x <= maximum(r) &&
        (mod(Int(x) - Int(first(r)), step(r)) == 0)))

# Addition/subtraction of ranges

function _define_range_op(@nospecialize f)
    @eval begin
        function $f(r1::OrdinalRange, r2::OrdinalRange)
            r1l = length(r1)
            (r1l == length(r2) ||
             throw(DimensionMismatch("argument dimensions must match: length of r1 is $r1l, length of r2 is $(length(r2))")))
            StepRangeLen($f(first(r1), first(r2)), $f(step(r1), step(r2)), r1l)
        end

        function $f(r1::LinRange{T}, r2::LinRange{T}) where T
            len = r1.len
            (len == r2.len ||
             throw(DimensionMismatch("argument dimensions must match: length of r1 is $len, length of r2 is $(r2.len)")))
            LinRange{T}(convert(T, $f(first(r1), first(r2))),
                        convert(T, $f(last(r1), last(r2))), len)
        end

        $f(r1::Union{StepRangeLen, OrdinalRange, LinRange},
           r2::Union{StepRangeLen, OrdinalRange, LinRange}) =
               $f(promote(r1, r2)...)
    end
end
_define_range_op(:+)
_define_range_op(:-)

function +(r1::StepRangeLen{T,S}, r2::StepRangeLen{T,S}) where {T,S}
    len = length(r1)
    (len == length(r2) ||
     throw(DimensionMismatch("argument dimensions must match: length of r1 is $len, length of r2 is $(length(r2))")))
    StepRangeLen(first(r1)+first(r2), step(r1)+step(r2), len)
end

-(r1::StepRangeLen, r2::StepRangeLen) = +(r1, -r2)

# Modular arithmetic on ranges

"""
    mod(x::Integer, r::AbstractUnitRange)

Find `y` in the range `r` such that `x` ≡ `y` (mod `n`), where `n = length(r)`,
i.e. `y = mod(x - first(r), n) + first(r)`.

See also [`mod1`](@ref).

# Examples
```jldoctest
julia> mod(0, Base.OneTo(3))  # mod1(0, 3)
3

julia> mod(3, 0:2)  # mod(3, 3)
0
```

!!! compat "Julia 1.3"
     This method requires at least Julia 1.3.
"""
mod(i::Integer, r::OneTo) = mod1(i, last(r))
function mod(i::Integer, r::AbstractUnitRange{<:Integer})
    a, n = first(r), length(r)
    if i isa _RangeWrappingInteger && a isa _RangeWrappingInteger && n isa _RangeWrappingInteger
        if typeof(i) === typeof(a)
            d, overflow = sub_with_overflow(i, a)
            !overflow && n > 0 && return mod(d, n) + a
        end
        # The count fits in an unsigned word except for a full domain.
        # Reduce before subtracting. Both residues lie between 0 and m-1.
        P = n isa Signed ? signed(promote_typeof(i, n)) : unsigned(promote_typeof(i, n))
        iszero(n) && !isempty(r) && return (i % typeof(a)) % P
        m = unsigned(n)
        x, y = mod(i, m), mod(a, m)
        t = x >= y ? x - y : m - (y - x)
        return a % P + t % P
    end
    return mod(i - a, n) + a
end


"""
    logrange(start, stop, length)
    logrange(start, stop; length)

Construct a specialized array whose elements are spaced logarithmically
between the given endpoints. That is, the ratio of successive elements is
a constant, calculated from the length.

This is similar to `geomspace` in Python. Unlike `PowerRange` in Mathematica,
you specify the number of elements not the ratio.
Unlike `logspace` in Python and Matlab, the `start` and `stop` arguments are
always the first and last elements of the result, not powers applied to some base.

# Examples
```jldoctest
julia> logrange(10, 4000, length=3)
3-element Base.LogRange{Float64, Base.TwicePrecision{Float64}}:
 10.0, 200.0, 4000.0

julia> ans[2] ≈ sqrt(10 * 4000)  # middle element is the geometric mean
true

julia> range(10, 40, length=3)[2] ≈ (10 + 40)/2  # arithmetic mean
true

julia> logrange(1f0, 32f0, 11)
11-element Base.LogRange{Float32, Float64}:
 1.0, 1.41421, 2.0, 2.82843, 4.0, 5.65685, 8.0, 11.3137, 16.0, 22.6274, 32.0

julia> logrange(1, 1000, length=4) ≈ 10 .^ (0:3)
true
```

See the [`LogRange`](@ref Base.LogRange) type for further details.

See also [`range`](@ref) for linearly spaced points.

!!! compat "Julia 1.11"
    This function requires at least Julia 1.11.
"""
logrange(start::Real, stop::Real, length::Integer) = LogRange(start, stop, Int(length))
logrange(start::Real, stop::Real; length::Integer) = logrange(start, stop, length)


"""
    LogRange{T}(start, stop, len) <: AbstractVector{T}

A range whose elements are spaced logarithmically between `start` and `stop`,
with spacing controlled by `len`. Returned by [`logrange`](@ref).

Like [`LinRange`](@ref), the first and last elements will be exactly those
provided, but intermediate values may have small floating-point errors.
These are calculated using the logs of the endpoints, which are
stored on construction, often in higher precision than `T`.

# Examples
```jldoctest
julia> logrange(1, 4, length=5)
5-element Base.LogRange{Float64, Base.TwicePrecision{Float64}}:
 1.0, 1.41421, 2.0, 2.82843, 4.0

julia> Base.LogRange{Float16}(1, 4, 5)
5-element Base.LogRange{Float16, Float64}:
 1.0, 1.414, 2.0, 2.828, 4.0

julia> logrange(1e-310, 1e-300, 11)[1:2:end]
6-element Vector{Float64}:
 1.0e-310
 9.999999999999974e-309
 9.999999999999981e-307
 9.999999999999988e-305
 9.999999999999994e-303
 1.0e-300

julia> prevfloat(1e-308, 5) == ans[2]
true
```

Note that integer eltype `T` is not allowed.
Use for instance `round.(Int, xs)`, or explicit powers of some integer base:

```jldoctest
julia> xs = logrange(1, 512, 4)
4-element Base.LogRange{Float64, Base.TwicePrecision{Float64}}:
 1.0, 8.0, 64.0, 512.0

julia> 2 .^ (0:3:9) |> println
[1, 8, 64, 512]
```

!!! compat "Julia 1.11"
    This type requires at least Julia 1.11.
"""
struct LogRange{T<:Real,X} <: AbstractArray{T,1}
    start::T
    stop::T
    len::Int
    extra::Tuple{X,X}
    function LogRange{T}(start::T, stop::T, len::Int) where {T<:Real}
        if T <: Integer
            # LogRange{Int}(1, 512, 4) produces InexactError: Int64(7.999999999999998)
            throw(ArgumentError("LogRange{T} does not support integer types"))
        end
        if iszero(start) || iszero(stop)
            throw(DomainError((start, stop),
                "LogRange cannot start or stop at zero"))
        elseif start < 0 || stop < 0
            # log would throw, but _log_twice64_unchecked does not
            throw(DomainError((start, stop),
                "LogRange does not accept negative numbers"))
        elseif !isfinite(start) || !isfinite(stop)
            throw(DomainError((start, stop),
                "LogRange is only defined for finite start & stop"))
        elseif len < 0
            throw(ArgumentError(LazyString(
                "LogRange(", start, ", ", stop, ", ", len, "): can't have negative length")))
        elseif len == 1 && start != stop
            throw(ArgumentError(LazyString(
                "LogRange(", start, ", ", stop, ", ", len, "): endpoints differ, while length is 1")))
        end
        ex = _logrange_extra(start, stop, len)
        new{T,typeof(ex[1])}(start, stop, len, ex)
    end
end

function LogRange{T}(start::Real, stop::Real, len::Integer) where {T}
    LogRange{T}(convert(T, start), convert(T, stop), convert(Int, len))
end
function LogRange(start::Real, stop::Real, len::Integer)
    T = float(promote_type(typeof(start), typeof(stop)))
    LogRange{T}(convert(T, start), convert(T, stop), convert(Int, len))
end

size(r::LogRange) = (r.len,)
length(r::LogRange) = r.len

first(r::LogRange) = r.start
last(r::LogRange) = r.stop

function _logrange_extra(a::Real, b::Real, len::Int)
    loga = log(1.0 * a)  # widen to at least Float64
    logb = log(1.0 * b)
    (loga/(len-1), logb/(len-1))
end
function _logrange_extra(a::Float64, b::Float64, len::Int)
    loga = _log_twice64_unchecked(a)
    logb = _log_twice64_unchecked(b)
    # The reason not to do linear interpolation on log(a)..log(b) in `getindex` is
    # that division of TwicePrecision is quite slow, so do it once on construction:
    (loga/(len-1), logb/(len-1))
end

function getindex(r::LogRange{T}, i::Int) where {T}
    @inline
    @boundscheck checkbounds(r, i)
    i == 1 && return r.start
    i == r.len && return r.stop
    # Main path uses Math.exp_impl for TwicePrecision, but is not perfectly
    # accurate, hence the special cases for endpoints above.
    logx = (r.len-i) * r.extra[1] + (i-1) * r.extra[2]
    x = _exp_allowing_twice64(logx)
    return T(x)
end

function show(io::IO, r::LogRange{T}) where {T}
    print(io, "LogRange{", T, "}(")
    ioc = IOContext(io, :typeinfo => T)
    show(ioc, first(r))
    print(io, ", ")
    show(ioc, last(r))
    print(io, ", ")
    show(io, length(r))
    print(io, ')')
end

# Implementation detail of @world
# The rest of this is defined in essentials.jl, but UnitRange is not available
function _resolve_in_world(worlds::UnitRange, gr::GlobalRef)
    # Validate that this binding's reference covers the entire world range
    bpart = lookup_binding_partition(UInt(first(worlds)), gr)
    if bpart.max_world < last(worlds)
        error("Binding does not cover the full world range")
    end
    _resolve_in_world(UInt(last(worlds)), gr)
end

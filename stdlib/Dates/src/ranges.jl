# This file is a part of Julia. License is MIT: https://julialang.org/license

# Whole days in Date and whole milliseconds in DateTime add associatively.
# A calendar period may clip a day, and a finer period may round to a tick.
function Base.:(==)(r::StepRange{T,S}, s::StepRangeLen{T,T,S,L}) where
        {T<:Union{Date,DateTime}, S<:Union{Week,Day,Hour,Minute,Second,Millisecond}, L<:Union{Int,BigInt}}
    length(r) == length(s) || return false
    isempty(r) && return true
    first(r) == first(s) || return false
    # Check both extremes of the displacement, including conversion from BigInt.
    isone(length(r)) && return true
    step(r) == step(s) && return last(r) == last(s)
    return invoke(==, Tuple{AbstractRange,AbstractRange}, r, s)
end

# Equal endpoints do not determine a calendar progression. A month and
# thirty days can reach the same last date through different dates.
function Base._cmp_progression(r::Union{StepRange{T},StepRangeLen{T}}) where {T<:Union{Date,DateTime,Time,Timestamp}}
    return step(r) isa Union{Year,Quarter,Month,Week,Day,Hour,Minute,Second,Millisecond,Microsecond,Nanosecond}
end

# Date/DateTime Ranges

StepRange{<:Dates.DatePeriod,<:Real}(_start, _step, _stop) =
    throw(ArgumentError("must specify step as a Period when constructing Dates ranges"))
Base.:(:)(a::T, b::T) where {T<:Date} = (:)(a, Day(1), b)

# Given a start and end date, how many steps/periods are in between
guess(a::DateTime, b::DateTime, c) = floor(Int64, (Int128(value(b)) - Int128(value(a))) / toms(c))
# Integer division keeps step counts above 2^53 exact
function guess(a::T, b::T, c) where {T<:Timestamp}
    scale = c isa Union{Year,Quarter,Month} ? tons(oneunit(c)) : timestamp_period_scale(typeof(c))
    return floor(Int64, div(widen(value(b)) * timestamp_scale(T) - widen(value(a)) * timestamp_scale(T), widen(value(c)) * scale))
end
guess(a::Date, b::Date, c) = Int64(div(value(b - a), days(c)))
len(a::Time, b::Time, c) = Int64(div(value(b - a), tons(c)))
# Count calendar steps from a. Adding one month twice can clip the day twice,
# whereas indexing a range adds both months in a single operation.
function len(a::T, b::T, c::Union{Month,Quarter,Year}) where {T<:Union{Date,DateTime,Timestamp}}
    ya, ma, da = yearmonthday(a)
    yb, mb, db = yearmonthday(b)
    months = 12 * (yb - ya) + (mb - ma)
    unit = c isa Year ? 12 : c isa Quarter ? 3 : 1
    # Divide separately so even the largest Year step fits.
    i = div(div(months, unit), value(c))
    if i * value(c) * unit == months
        # Only a landing in the last month can overshoot. Compare within
        # that month without constructing a potentially overflowing time.
        landing = (min(da, daysinmonth(yb, mb)), nsofday(a))
        stop = (db, nsofday(b))
        i -= value(c) > 0 ? landing > stop : landing < stop
    end
    return i
end

function len(a, b, c)
    lo, hi, st = min(a, b), max(a, b), abs(c)
    i = guess(a, b, c)
    v = lo + st * i
    prev = v  # Ensure `v` does not overflow
    while v <= hi && prev <= v
        prev = v
        v += st
        i += 1
    end
    return i - 1
end
Base.length(r::StepRange{<:TimeType}) = isempty(r) ? Int64(0) : len(r.start, r.stop, r.step) + 1
Base._slice_length(r::StepRange{<:TimeType}) = length(r)

# Months differ in length, so the generic method can't divide by the step.
function Base.findfirst(p::Union{Base.Fix2{typeof(isequal),T},Base.Fix2{typeof(==),T}}, r::StepRange{T}) where {T<:TimeType}
    isempty(r) && return nothing
    minimum(r) <= p.x <= maximum(r) || return nothing
    i = len(first(r), p.x, step(r)) + 1
    return r[i] == p.x ? i : nothing
end

# The declared step type may be DatePeriod or Period. Only its value
# tells us whether starting on a different day can change the schedule.
const _DateRange = StepRange{<:Union{Date,DateTime,Timestamp}}
const _CalendarStep = Union{Month,Quarter,Year}

# Reversing can also restart the schedule on a clipped day. In that case
# reverse the indices, so every element is counted from the same anchor.
function Base._reverse(r::_DateRange, ::Colon)
    if step(r) isa _CalendarStep && !isempty(r) && day(first(r)) != day(last(r))
        return _DateSlice(r, length(r):-1:1)
    end
    return invoke(Base._reverse, Tuple{Base.OrdinalRange,Colon}, r, :)
end

# Only a slice that cannot restart as a StepRange needs these operations.
# A caller's own SubArray still sorts and reverses to a mutable vector.
struct _DateSlice{T,R<:StepRange{T},I<:AbstractRange{<:Integer}} <: AbstractVector{T}
    range::R
    indices::I
end
Base.parent(v::_DateSlice) = v.range
Base.parentindices(v::_DateSlice) = (v.indices,)
Base.size(v::_DateSlice) = size(v.indices)
Base.axes(v::_DateSlice) = axes(v.indices)
Base.IndexStyle(::Type{<:_DateSlice}) = Base.IndexLinear()
Base.@propagate_inbounds Base.getindex(v::_DateSlice, i::Int) = v.range[v.indices[i]]
Base.step(v::_DateSlice) = step(v.range) * step(v.indices)
function Base.getindex(v::_DateSlice, s::AbstractRange{T}) where {T<:Integer}
    # Compose index ranges before checking the new first day. A subsequence
    # of clipped dates may again have an ordinary StepRange representation.
    if T === Bool || iszero(step(s))
        return invoke(getindex, Tuple{AbstractVector,AbstractRange{T}}, v, s)
    end
    return v.range[v.indices[s]]
end

function Base.extrema(v::_DateSlice)
    isempty(v) && throw(ArgumentError("range must be non-empty"))
    return minmax(first(v), last(v))
end
Base.minimum(v::_DateSlice) = first(extrema(v))
Base.maximum(v::_DateSlice) = last(extrema(v))
Base.issorted(v::_DateSlice) = isempty(v) || first(v) <= last(v)
Base.sortperm(v::_DateSlice) = issorted(v) ?
    (firstindex(v):1:lastindex(v)) : (lastindex(v):-1:firstindex(v))
function Base._reverse(v::_DateSlice, ::Colon)
    s = v.indices
    # Repeated indices cannot be represented by a zero-period StepRange.
    iszero(step(s)) && return invoke(Base._reverse, Tuple{AbstractVector,Colon}, v, :)
    return parent(v)[reverse(s)]
end
Base.sort(v::_DateSlice) = issorted(v) ? v : reverse(v)

function Base.in(x::T, v::_DateSlice{T}) where {T<:TimeType}
    # len assumes the target lies in the direction of the step. A miss
    # on the other side can make it walk twice the distance to the start.
    isempty(v) && return false
    lo, hi = extrema(v)
    lo <= x <= hi || return false
    r = parent(v)
    i = len(first(r), x, step(r)) + 1
    return i in v.indices && r[i] == x
end

# After a clipped start, a new anchor works exactly when no later day
# exceeds it. Month lengths repeat after 12 months, except for February.
# In February a single step either leaves the month or advances by whole
# years, whose leap pattern repeats after 400 years.
function _needs_anchor(r, s, a)
    d = day(a)
    d == day(first(r)) && return false
    for i in Iterators.take(Iterators.drop(s, 1), d == 30 ? 11 : 399)
        day(r[i]) > d && return true
    end
    return false
end

# Chunk starts repeat the same months after at most 12 advances.
# For a 29th we also need the 400-year leap cycle. A shorter final
# chunk cannot need an anchor if a full one at the same phase did not.
function _has_clipped_chunk(r, n)
    n == 1 && return false
    d = day(first(r))
    d <= 28 && return false
    l = length(r)
    l <= n && return false
    months = d == 29 ? 4800 : 12
    stride = mod(_months(step(r)), months) * n
    # The 29th is clipped only in February. Skip the leap cycle if
    # the chunk starts cannot reach that month.
    if d == 29 && !iszero(mod(2 - month(first(r)), gcd(stride, 12)))
        return false
    end
    cycle = div(months, gcd(months, stride))
    for k in 1:min(div(l - 2, n), Int(cycle) - 1)
        i = k*n + 1
        s = i:(i + min(n - 1, l - i))
        _needs_anchor(r, s, @inbounds(r[i])) && return true
    end
    return false
end

# Base expects each chunk to have the parent's type. A clipped chunk
# can instead be a view, and slicing an abstract step makes it concrete.
struct _DatePartition{R,E}
    parts::Base.Iterators.PartitionIterator{R}
end
Base.eltype(::Type{_DatePartition{R,E}}) where {R,E} = E
Base.length(p::_DatePartition) = length(p.parts)
Base.iterate(p::_DatePartition, state...) = iterate(p.parts, state...)
# With an abstract step, slicing constructs a more specific StepRange
# which is not a subtype of R. Do the same conversion as collect on iteration.
function Base.iterate(p::_DatePartition{R,R}, state...) where {R}
    item = iterate(p.parts, state...)
    item === nothing && return nothing
    chunk, next = item
    return convert(R, chunk), next
end

function Base.Iterators.partition(r::StepRange{T}, n::Integer) where {T<:Union{Date,DateTime,Timestamp,Time}}
    p = invoke(Base.Iterators.partition, Tuple{Any,Integer}, r, n)
    R = typeof(r)
    C = StepRange{T,typeof(step(r))}
    if step(r) isa _CalendarStep && _has_clipped_chunk(r, p.n)
        return _DatePartition{R,Union{C,_DateSlice{T,R,UnitRange{Int}}}}(p)
    end
    return R === C || isempty(r) ? p : _DatePartition{R,R}(p)
end

# The axis of a slice of a range starts at one, also for indices with an axis of their own.
_plain_indices(s) = s
_plain_indices(s::Union{Base.IdentityUnitRange,Base.Slice}) = _plain_indices(s.indices)

# A month-end slice may have no equivalent StepRange. For example, starting
# again on February 28 would turn March 31 into March 28. Keep the original
# anchor in a lazy view when the day has been clipped.
function Base._step_slice(r::_DateRange, s::AbstractRange{<:Integer})
    st = step(r)
    st isa _CalendarStep || return invoke(Base._step_slice, Tuple{StepRange,AbstractRange{<:Integer}}, r, s)
    # As in Base, read the stride of the indices once, after the first date.
    a = Base.unsafe_getindex(r, first(s))
    stride = step(s)
    iszero(stride) && return _DateSlice(r, s)
    st *= stride
    # Empty slices have no later dates to shift. Preserve the usual endpoints.
    isempty(s) && return range(a, oftype(a, Base._empty_stop(a, st)); step=st)
    if _needs_anchor(r, s, a)
        return _DateSlice(r, _plain_indices(s))
    end
    return a:st:Base.unsafe_getindex(r, last(s))
end
# A backward step has no product with an unsigned position.
function Base.unsafe_getindex(r::_DateRange, i::Base.BitUnsigned)
    if i <= typemax(Int64)
        return Base.unsafe_getindex(r, Int64(i))
    end
    return invoke(Base.unsafe_getindex, Tuple{AbstractRange,Integer}, r, i)
end
Base._slice_length(r::StepRange{<:Period}) = Base._slice_length(StepRange(value(r.start), value(r.step), value(r.stop)))
# A Timestamp range can have more than typemax(Int64) elements
Base.length(r::StepRange{<:Timestamp}) = isempty(r) ? Int64(0) :
    Base.Checked.checked_add(len(r.start, r.stop, r.step), Int64(1))
# Period ranges hook into Int64 overflow detection
Base.length(r::StepRange{<:Period}) = length(StepRange(value(r.start), value(r.step), value(r.stop)))
Base.checked_length(r::StepRange{<:Period}) = Base.checked_length(StepRange(value(r.start), value(r.step), value(r.stop)))

# Overload Base.steprange_last because `step::Period` may be a variable amount of time (e.g. for Month and Year)
function Base.steprange_last(start::T, step, stop) where T<:TimeType
    if isa(step, AbstractFloat)
        throw(ArgumentError("StepRange should not be used with floating point"))
    end
    z = zero(step)
    step == z && throw(ArgumentError("step cannot be zero"))

    if stop == start
        last = stop
    else
        if (step > z) != (stop > start)
            last = Base.steprange_last_empty(start, step, stop)
        else
            diff = stop - start
            if (diff > zero(diff)) != (stop > start)
                throw(OverflowError("Difference between stop and start overflowed"))
            end
            remain = stop - (start + step * len(start, stop, step))
            last = stop - remain
        end
    end
    return last
end

import Base.in
function in(x::T, r::StepRange{T}) where T<:TimeType
    # A view of a range can itself be a StepRange. In the wrong direction
    # the initial estimate in len can be negative or even overflow.
    if r isa _DateRange
        isempty(r) && return false
        lo, hi = minmax(first(r), last(r))
        lo <= x <= hi || return false
    end
    n = len(first(r), x, step(r)) + 1
    n >= 1 && n <= length(r) && r[n] == x
end

Base.iterate(r::StepRange{<:TimeType}) = length(r) <= 0 ? nothing : (r.start, (length(r), 1))
Base.iterate(r::StepRange{<:TimeType}, (l, i)) = l <= i ? nothing : (r.start + r.step * i, (l, i + 1))

+(x::Period, r::AbstractRange{<:TimeType}) = (x + first(r)):step(r):(x + last(r))
+(r::AbstractRange{<:TimeType}, x::Period) = x + r
-(r::AbstractRange{<:TimeType}, x::Period) = (first(r)-x):step(r):(last(r)-x)
*(x::Period, r::AbstractRange{<:Real}) = (x * first(r)):(x * step(r)):(x * last(r))
*(r::AbstractRange{<:Real}, x::Period) = x * r
/(r::AbstractRange{<:P}, x::P) where {P<:Period} = (first(r)/x):(step(r)/x):(last(r)/x)

# Combinations of types and periods for which the range step is regular
Base.RangeStepStyle(::Type{<:OrdinalRange{<:TimeType, <:FixedPeriod}}) =
    Base.RangeStepRegular()

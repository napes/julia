# This file is a part of Julia. License is MIT: https://julialang.org/license

# Convert # of Rata Die days to proleptic Gregorian calendar y,m,d,w
# Reference: https://www.researchgate.net/profile/Peter-Baum/publication/316558298_Date_Algorithms/links/5f90c3f992851c14bcdb0da6/Date-Algorithms.pdf
function yearmonthday(days)
    z = days + 306; h = 100z - 25; a = fld(h, 3652425); b = a - fld(a, 4)
    y = fld(100b + h, 36525); c = b + z - 365y - fld(y, 4); m = div(5c + 456, 153)
    d = c - div(153m - 457, 5); return m > 12 ? (y + 1, m - 12, d) : (y, m, d)
end
function year(days)
   z = days + 306; h = 100z - 25; a = fld(h, 3652425); b = a - fld(a, 4)
   y = fld(100b + h, 36525); c = b + z - 365y - fld(y, 4); m = div(5c + 456, 153)
   return m > 12 ? y + 1 : y
end
function yearmonth(days)
    z = days + 306; h = 100z - 25; a = fld(h,3652425); b = a - fld(a,4)
    y = fld(100b + h, 36525); c = b + z - 365y - fld(y, 4); m = div(5c + 456, 153)
    return m > 12 ? (y + 1, m - 12) : (y, m)
end
function month(days)
    z = days + 306; h = 100z - 25; a = fld(h,3652425); b = a - fld(a,4)
    y = fld(100b + h, 36525); c = b + z - 365y - fld(y, 4); m = div(5c + 456, 153)
    return m > 12 ? m - 12 : m
end
function monthday(days)
    z = days + 306; h = 100z - 25; a = fld(h,3652425); b = a - fld(a,4)
    y = fld(100b + h, 36525); c = b + z - 365y - fld(y, 4); m = div(5c + 456, 153)
    d = c - div(153m - 457, 5); return m > 12 ? (m - 12, d) : (m, d)
end
function day(days)
    z = days + 306; h = 100z - 25; a = fld(h,3652425); b = a - fld(a,4)
    y = fld(100b + h, 36525); c = b + z - 365y - fld(y, 4); m = div(5c + 456, 153)
    return c - div(153m - 457, 5)
end

# ISO year utils
# https://en.wikipedia.org/wiki/Talk:ISO_week_date#Algorithms
const WEEK_INDEX = (15, 23, 3, 11)
# Day 1 is a Monday. Reduce before subtracting to protect the minimum
# signed day and unsigned zero. Promote first to keep unsigned results.
const _DayInteger = Union{Base.BitInteger,Bool,BigInt}
week(days::_DayInteger) = _week(div(mod1(promote(days, 146097)...) - 1, 7))

# Keep the original distance calculation for inputs without an integral
# day count. In particular, abs can be defined even when mod is not.
_week_distance(days) = _week(div(abs(days - 1), 7) % 20871)
week(days) = _week_distance(days)
week(days::Rational{<:_DayInteger}) =
    isinteger(days) ? week(numerator(days)) : _week_distance(days)
const _DayFloat = Union{Float16,Float32,Float64,BigFloat}
function week(days::_DayFloat)
    isinteger(days) || return _week_distance(days)
    # Neither Float16 nor a BigFloat of fewer than 18 bits can represent
    # the length of a Gregorian cycle.
    d = if days isa Float16
        Int(mod(Float32(days), 146097))
    elseif days isa BigFloat && precision(BigFloat) < 18
        setprecision(() -> Int(mod(days, 146097)), BigFloat, 18)
    else
        Int(mod(days, 146097))
    end
    return oftype(days, week(d))
end
function week(days::Complex{<:Union{_DayInteger,_DayFloat}})
    isreal(days) && isinteger(real(days)) || return _week_distance(days)
    return oftype(abs(days - 1), week(real(days)))
end

function _week(w)
    c, w = divrem((w + (w >= 10435)), 5218)
    i = c + 1
    w = (w * 28 + WEEK_INDEX[i isa AbstractFloat ? Int(i) : i]) % 1461
    return div(w, 28) + 1
end

"""
Return the number of ISO weeks in the given year (see https://en.wikipedia.org/wiki/ISO_week_date).

# Examples
```jldoctest
julia> weeksinyear(Year(2022))
52

julia> weeksinyear(Year(2020))
53
```
!!! compat "Julia 1.13"
    This function requires Julia 1.13 or later.
"""
function weeksinyear(y::Year)
    firstday = firstdayofyear(Date(y))
    lastday = lastdayofyear(Date(y))

    if dayofweek(firstday) == 4 || dayofweek(lastday) == 4
        return 53
    end
    return 52
end

"""
Return the ISO year that contains `dt` (see https://en.wikipedia.org/wiki/ISO_week_date).

# Examples
```jldoctest
julia> isoyear(Date(2022, 1, 1))
2021 years

julia> isoyear(Date(2021, 12, 31))
2021 years
```
!!! compat "Julia 1.13"
    This function requires Julia 1.13 or later.
"""
function isoyear(dt::Union{Date,DateTime,Timestamp})
    # A raw UTInstant can exceed the advertised Date limits. In that
    # case the century calculation in yearmonth needs a wider product.
    y, m = if dt isa Date && !(typemin(Date) <= dt <= typemax(Date))
        yearmonth(Int128(value(dt)))
    else
        yearmonth(dt)
    end
    weeknumber = week(dt)
    if weeknumber >= 52 && m == 1
        # If it is january, then it's the iso year from before
        return Year(y - 1)
    elseif weeknumber == 1 && m == 12
        # If it is december, then it's the next year
        return Year(y + 1)
    else
        return Year(y)
    end
end

"""
Return the ISO week date that corresponds to `dt` (see
https://en.wikipedia.org/wiki/ISO_week_date).

The return type is a tuple of three `Int64` values: the ISO year, the ISO week
number, and the ISO weekday (from 1 through 7).

# Examples
```jldoctest
julia> isoweekdate(Date(2023, 03, 06))
(2023, 10, 1)

julia> isoweekdate(Date(2023, 01, 01))
(2022, 52, 7)
```
!!! compat "Julia 1.13"
    This function requires Julia 1.13 or later.
"""
isoweekdate(dt::Union{Date,DateTime,Timestamp}) = (isoyear(dt).value, week(dt), dayofweek(dt))

function quarter(days)
    m = month(days)
    return m < 4 ? 1 : m < 7 ? 2 : m < 10 ? 3 : 4
end


# Accessor functions
value(dt::TimeType) = dt.instant.periods.value
value(dt::Timestamp) = value(dt.instant.periods)
value(t::Time) = t.instant.value
days(dt::Date) = value(dt)
days(dt::DateTime) = fld(value(dt), 86400000)
days(dt::Timestamp{P}) where {P} = fld(value(dt), timestamp_ticks_per_day(P)) + UNIXEPOCHDAYS
# Nanoseconds since midnight
nsofday(::Date) = Int64(0)
nsofday(dt::DateTime) = 1000000 * mod(value(dt), 86400000)
nsofday(dt::Timestamp{P}) where {P} = mod(value(dt), timestamp_ticks_per_day(P)) * timestamp_scale(P)
year(dt::TimeType) = year(days(dt))
quarter(dt::TimeType) = quarter(days(dt))
month(dt::TimeType) = month(days(dt))
week(dt::TimeType) = week(days(dt))
day(dt::TimeType) = day(days(dt))
hour(dt::DateTime)   = mod(fld(value(dt), 3600000), 24)
minute(dt::DateTime) = mod(fld(value(dt), 60000), 60)
second(dt::DateTime) = mod(fld(value(dt), 1000), 60)
millisecond(dt::DateTime) = mod(value(dt), 1000)
hour(t::Time)   = mod(fld(value(t), 3600000000000), Int64(24))
minute(t::Time) = mod(fld(value(t), 60000000000), Int64(60))
second(t::Time) = mod(fld(value(t), 1000000000), Int64(60))
millisecond(t::Time) = mod(fld(value(t), Int64(1000000)), Int64(1000))
microsecond(t::Time) = mod(fld(value(t), Int64(1000)), Int64(1000))
nanosecond(t::Time) = mod(value(t), Int64(1000))
# A time field of `dt` that is `unit` nanoseconds long, counted modulo `modulus`
# (24 for hours).
@inline timestamp_part(dt::Timestamp{P}, unit, modulus) where {P} =
    Int64(mod(fld(nsofday(dt), unit), modulus))
hour(dt::Timestamp) = timestamp_part(dt, 3600000000000, Int64(24))
minute(dt::Timestamp) = timestamp_part(dt, 60000000000, Int64(60))
second(dt::Timestamp) = timestamp_part(dt, Int64(1000000000), Int64(60))
millisecond(dt::Timestamp) = timestamp_part(dt, Int64(1000000), Int64(1000))
microsecond(dt::Timestamp) = timestamp_part(dt, Int64(1000), Int64(1000))
nanosecond(dt::Timestamp) = timestamp_part(dt, Int64(1), Int64(1000))

dayofmonth(dt::TimeType) = day(dt)

yearmonth(dt::TimeType) = yearmonth(days(dt))
monthday(dt::TimeType) = monthday(days(dt))
yearmonthday(dt::TimeType) = yearmonthday(days(dt))

# Documentation for exported accessors
for func in (:year, :month, :quarter)
    name = string(func)
    @eval begin
        @doc """
            $($name)(dt::TimeType)::Int64

        The $($name) of a `Date`, `DateTime`, or `Timestamp` as an [`Int64`](@ref).
        """ $func(dt::TimeType)
    end
end

"""
    week(dt::TimeType)::Int64

Return the [ISO week number](https://en.wikipedia.org/wiki/ISO_week_date) of a
`Date`, `DateTime`, or `Timestamp` as an [`Int64`](@ref). Note that the first
week of a year is the week that contains the first Thursday of the year, which
can result in dates prior to January 4th being in the last week of the previous
year. For example, `week(Date(2005, 1, 1))` is the 53rd week of 2004.

# Examples
```jldoctest
julia> week(Date(1989, 6, 22))
25

julia> week(Date(2005, 1, 1))
53

julia> week(Date(2004, 12, 31))
53
```
"""
week(dt::TimeType)

for func in (:day, :dayofmonth)
    name = string(func)
    @eval begin
        @doc """
            $($name)(dt::TimeType)::Int64

        The day of month of a `Date`, `DateTime`, or `Timestamp` as an [`Int64`](@ref).
        """ $func(dt::TimeType)
    end
end

"""
    hour(dt::DateTime)::Int64

The hour of day of a `DateTime` as an [`Int64`](@ref).
"""
hour(dt::DateTime)

for func in (:minute, :second, :millisecond)
    name = string(func)
    @eval begin
        @doc """
            $($name)(dt::DateTime)::Int64

        The $($name) of a `DateTime` as an [`Int64`](@ref).
        """ $func(dt::DateTime)
    end
end

for parts in (["year", "month"], ["month", "day"], ["year", "month", "day"])
    name = join(parts)
    func = Symbol(name)
    @eval begin
        @doc """
            $($name)(dt::TimeType) -> ($(join(repeated(Int64, length($parts)), ", ")))

        Simultaneously return the $(join($parts, ", ", " and ")) parts of a `Date`,
        `DateTime`, or `Timestamp`.
        """ $func(dt::TimeType)
    end
end

for func in (:hour, :minute, :second, :millisecond, :microsecond, :nanosecond)
    name = string(func)
    @eval begin
        @doc """
            $($name)(t::Union{Time,Timestamp})::Int64

        The $($name) of a `Time` or `Timestamp` as an [`Int64`](@ref).
        """ $func(t::Time)
    end
end

# This file is a part of Julia. License is MIT: https://julialang.org/license

# Twice-precision arithmetic.

# Necessary for creating nicely-behaved ranges like r = 0.1:0.1:0.3
# that return r[3] == 0.3.  Otherwise, we have roundoff error due to
#     0.1 + 2*0.1 = 0.30000000000000004

"""
    hi, lo = splitprec(F::Type{<:AbstractFloat}, i::Integer)

Represent an integer `i` as a pair of floating-point numbers `hi` and
`lo` (of type `F`) such that:
- `widen(hi) + widen(lo) ≈ i`. It is exact if 1.5 * (number of precision bits in `F`) is greater than the number of bits in `i`.
- all bits in `hi` are more significant than any of the bits in `lo`
- `hi` can be exactly multiplied by the `hi` component of another call to `splitprec`.

In particular, while `convert(Float64, i)` can be lossy since Float64
has only 53 bits of precision, `splitprec(Float64, i)` is exact for
any Int64/UInt64.
"""
function splitprec(::Type{F}, i::Integer) where {F<:AbstractFloat}
    hi = truncbits(F(i), cld(precision(F), 2))
    ihi = oftype(i, hi)
    hi, F(i - ihi)
end

function truncmask(x::F, mask) where {F<:IEEEFloat}
    reinterpret(F, mask & reinterpret(uinttype(F), x))
end
truncmask(x, mask) = x

function truncbits(x::F, nb) where {F<:IEEEFloat}
    truncmask(x, typemax(uinttype(F)) << nb)
end
truncbits(x, nb) = x


## Dekker arithmetic

"""
    hi, lo = canonicalize2(big, little)

Generate a representation where all the nonzero bits in `hi` are more
significant than any of the nonzero bits in `lo`. `big` must be larger
in absolute value than `little`.
"""
function canonicalize2(big, little)
    h = big+little
    h, (big - h) + little
end

"""
    zhi, zlo = add12(x, y)

A high-precision representation of `x + y` for floating-point
numbers. Mathematically, `zhi + zlo = x + y`, where `zhi` contains the
most significant bits and `zlo` the least significant.

Because of the way floating-point numbers are printed, `lo` may not
look the way you might expect from the standpoint of decimal
representation, even though it is exact from the standpoint of binary
representation.

Example:
```jldoctest
julia> 1.0 + 1.0001e-15
1.000000000000001

julia> big(1.0) + big(1.0001e-15)
1.000000000000001000100000000000020165767380775934141445417482375879192346701529

julia> hi, lo = Base.add12(1.0, 1.0001e-15)
(1.000000000000001, -1.1012302462515652e-16)

julia> big(hi) + big(lo)
1.000000000000001000100000000000020165767380775934141445417482375879192346701529
```

`lo` differs from 1.0e-19 because `hi` is not exactly equal to
the first 16 decimal digits of the answer.
"""
function add12(x::T, y::T) where {T}
    x, y = ifelse(abs(y) > abs(x), (y, x), (x, y))
    canonicalize2(x, y)
end
add12(x, y) = add12(promote(x, y)...)

"""
    zhi, zlo = mul12(x, y)

A high-precision representation of `x * y` for floating-point
numbers. Mathematically, `zhi + zlo = x * y`, where `zhi` contains the
most significant bits and `zlo` the least significant.

Example:
```jldoctest
julia> x = Float32(π)
3.1415927f0

julia> x * x
9.869605f0

julia> Float64(x) * Float64(x)
9.869604950382893

julia> hi, lo = Base.mul12(x, x)
(9.869605f0, -1.140092f-7)

julia> Float64(hi) + Float64(lo)
9.869604950382893
```
"""
function mul12(x::T, y::T) where {T<:AbstractFloat}
    (h, l) = two_mul(x, y)
    ifelse(!isfinite(h), (h, h), (h, l))
end
mul12(x::T, y::T) where {T} = (p = x * y; (p, zero(p)))
mul12(x, y) = mul12(promote(x, y)...)

"""
    zhi, zlo = div12(x, y)

A high-precision representation of `x / y` for floating-point
numbers. Mathematically, `zhi + zlo ≈ x / y`, where `zhi` contains the
most significant bits and `zlo` the least significant.

Example:
```jldoctest
julia> x, y = Float32(π), 3.1f0
(3.1415927f0, 3.1f0)

julia> x / y
1.013417f0

julia> Float64(x) / Float64(y)
1.0134170444063078

julia> hi, lo = Base.div12(x, y)
(1.013417f0, 3.8867366f-8)

julia> Float64(hi) + Float64(lo)
1.0134170444063066
```
"""
function div12(x::T, y::T) where {T<:AbstractFloat}
    # We lose precision if any intermediate calculation results in a subnormal.
    # To prevent this from happening, standardize the values.
    xs, xe = frexp(x)
    ys, ye = frexp(y)
    r = xs / ys
    rh, rl = canonicalize2(r, -fma(r, ys, -xs)/ys)
    ifelse(iszero(r) | !isfinite(r), (r, r), (ldexp(rh, xe-ye), ldexp(rl, xe-ye)))
end
div12(x::T, y::T) where {T} = (p = x / y; (p, zero(p)))
div12(x, y) = div12(promote(x, y)...)


## TwicePrecision

"""
    TwicePrecision{T}(hi::T, lo::T)
    TwicePrecision{T}((num, denom))

A number with twice the precision of `T`, e.g., quad-precision if `T =
Float64`.

!!! warning
    `TwicePrecision` is an internal type used to increase the
    precision of floating-point ranges, and not intended for external use.
    If you encounter them in real code, the most likely explanation is
    that you are directly accessing the fields of a range. Use
    the function interface instead, `step(r)` rather than `r.step`

# Extended help

`hi` represents the high bits (most significant bits) and
`lo` the low bits (least significant bits). Rational values
`num//denom` can be approximated conveniently using the syntax
`TwicePrecision{T}((num, denom))`.

When used with `T<:Union{Float16,Float32,Float64}` to construct an "exact"
`StepRangeLen`, `ref` should be the range element with smallest
magnitude and `offset` set to the corresponding index.  For
efficiency, multiplication of `step` by the index is not performed at
twice precision: `step.hi` should have enough trailing zeros in its
`bits` representation that `(0:len-1)*step.hi` is exact (has no
roundoff error).  If `step` has an exact rational representation
`num//denom`, then you can construct `step` using

    step = TwicePrecision{T}((num, denom), nb)

where `nb` is the number of trailing zero bits of `step.hi`.  For
ranges, you can set `nb = ceil(Int, log2(len-1))`.
"""
struct TwicePrecision{T}
    hi::T    # most significant bits
    lo::T    # least significant bits
end

TwicePrecision{T}(x::T) where {T} = TwicePrecision{T}(x, zero(T))

TwicePrecision{T}(x::TwicePrecision{T}) where {T} = x

function TwicePrecision{T}(x) where {T}
    xT = T(x)
    Δx = x - xT
    TwicePrecision{T}(xT, T(Δx))
end

TwicePrecision{T}(i::Integer) where {T<:AbstractFloat} =
    TwicePrecision{T}(canonicalize2(splitprec(T, i)...)...)

TwicePrecision(x) = TwicePrecision{typeof(x)}(x)

# Numerator/Denominator constructors
function TwicePrecision{T}(nd::Tuple{Integer,Integer}) where {T<:Union{Float16,Float32}}
    n, d = nd
    TwicePrecision{T}(n/d)
end

function TwicePrecision{T}(nd::Tuple{Any,Any}) where {T}
    n, d = nd
    TwicePrecision{T}(TwicePrecision{T}(n) / d)
end

function TwicePrecision{T}(nd::Tuple{I,I}, nb::Integer) where {T,I}
    twiceprecision(TwicePrecision{T}(nd), nb)
end

# Fix #39798
# See steprangelen_hp(::Type{Float64}, ref::Tuple{Integer,Integer},
#                         step::Tuple{Integer,Integer}, nb::Integer,
#                         len::Integer, offset::Integer)
function TwicePrecision{T}(nd::Tuple{Integer,Integer}, nb::Integer) where T
    twiceprecision(TwicePrecision{T}(nd), nb)
end

# Truncating constructors. Useful for generating values that can be
# exactly multiplied by small integers.
function twiceprecision(val::T, nb::Integer) where {T<:IEEEFloat}
    hi = truncbits(val, nb)
    TwicePrecision{T}(hi, val - hi)
end

function twiceprecision(val::TwicePrecision{T}, nb::Integer) where {T<:IEEEFloat}
    hi = truncbits(val.hi, nb)
    TwicePrecision{T}(hi, (val.hi - hi) + val.lo)
end

nbitslen(r::StepRangeLen) = nbitslen(eltype(r), length(r), r.offset)
nbitslen(::Type{T}, len, offset) where {T<:IEEEFloat} =
    min(cld(precision(T), 2), nbitslen(len, offset))
# The +1 here is for safety, because the precision of the significand
# is 1 bit higher than the number that is explicitly stored.
nbitslen(len, offset) = len < 2 ? 0 : top_set_bit(max(offset-1, len-offset) - 1) + 1

eltype(::Type{TwicePrecision{T}}) where {T} = T

promote_rule(::Type{TwicePrecision{R}}, ::Type{TwicePrecision{S}}) where {R,S} =
    TwicePrecision{promote_type(R,S)}
promote_rule(::Type{TwicePrecision{R}}, ::Type{S}) where {R,S<:Number} =
    TwicePrecision{promote_type(R,S)}

(::Type{T})(x::TwicePrecision) where {T<:Number} = (T(x.hi) + T(x.lo))::T

convert(::Type{TwicePrecision{T}}, x::TwicePrecision{T}) where {T} = x
convert(::Type{TwicePrecision{T}}, x::TwicePrecision) where {T} =
    TwicePrecision{T}(convert(T, x.hi), convert(T, x.lo))::TwicePrecision{T}

convert(::Type{T}, x::TwicePrecision) where {T<:Number} = T(x)::T
convert(::Type{TwicePrecision{T}}, x::Number) where {T} = TwicePrecision{T}(x)::TwicePrecision{T}

float(x::TwicePrecision{<:AbstractFloat}) = x
float(x::TwicePrecision) = TwicePrecision(float(x.hi), float(x.lo))

big(x::TwicePrecision) = big(x.hi) + big(x.lo)

-(x::TwicePrecision) = TwicePrecision(-x.hi, -x.lo)

zero(x::TwicePrecision) = zero(typeof(x))
function zero(::Type{TwicePrecision{T}}) where {T}
    z = zero(T)
    TwicePrecision{T}(z, z)
end

# Arithmetic

function +(x::TwicePrecision, y::Number)
    s_hi, s_lo = add12(x.hi, y)
    TwicePrecision(canonicalize2(s_hi, s_lo+x.lo)...)
end
+(x::Number, y::TwicePrecision) = y+x

function +(x::TwicePrecision{T}, y::TwicePrecision{T}) where T
    r = x.hi + y.hi
    s = abs(x.hi) > abs(y.hi) ? (((x.hi - r) + y.hi) + y.lo) + x.lo : (((y.hi - r) + x.hi) + x.lo) + y.lo
    TwicePrecision(canonicalize2(r, s)...)
end
+(x::TwicePrecision, y::TwicePrecision) = +(promote(x, y)...)

-(x::TwicePrecision, y::TwicePrecision) = x + (-y)
-(x::TwicePrecision, y::Number) = x + (-y)
-(x::Number, y::TwicePrecision) = x + (-y)

function *(x::TwicePrecision, v::Number)
    v == 0 && return TwicePrecision(x.hi*v, x.lo*v)
    x * TwicePrecision(oftype(x.hi*v, v))
end
function *(x::TwicePrecision{<:IEEEFloat}, v::Integer)
    v == 0 && return TwicePrecision(x.hi*v, x.lo*v)
    nb = top_set_bit(abs(v)-1)
    u = truncbits(x.hi, nb)
    TwicePrecision(canonicalize2(u*v, ((x.hi-u) + x.lo)*v)...)
end
*(v::Number, x::TwicePrecision) = x*v

function *(x::TwicePrecision{T}, y::TwicePrecision{T}) where {T}
    zh, zl = mul12(x.hi, y.hi)
    ret = TwicePrecision{T}(canonicalize2(zh, (x.hi * y.lo + x.lo * y.hi) + zl)...)
    ifelse(iszero(zh) | !isfinite(zh), TwicePrecision{T}(zh, zh), ret)
end
*(x::TwicePrecision, y::TwicePrecision) = *(promote(x, y)...)

function /(x::TwicePrecision, v::Number)
    x / TwicePrecision(oftype(x.hi/v, v))
end

function /(x::TwicePrecision, y::TwicePrecision)
    hi = x.hi / y.hi
    uh, ul = mul12(hi, y.hi)
    lo = ((((x.hi - uh) - ul) + x.lo) - hi*y.lo)/y.hi
    ret = TwicePrecision(canonicalize2(hi, lo)...)
    ifelse(iszero(hi) | !isfinite(hi), TwicePrecision(hi, hi), ret)
end

## StepRangeLen

# Use TwicePrecision only for Float64; use Float64 for T<:Union{Float16,Float32}
# See also _linspace1
# Ratio-of-integers constructors
function steprangelen_hp(::Type{Float64}, ref::Tuple{Integer,Integer},
                         step::Tuple{Integer,Integer}, nb::Integer,
                         len::Integer, offset::Integer)
    StepRangeLen(TwicePrecision{Float64}(ref),
                 TwicePrecision{Float64}(step, nb), len, offset)
end

function steprangelen_hp(::Type{T}, ref::Tuple{Integer,Integer},
                         step::Tuple{Integer,Integer}, nb::Integer,
                         len::Integer, offset::Integer) where {T<:IEEEFloat}
    StepRangeLen{T}(ref[1]/ref[2], step[1]/step[2], len, offset)
end

# AbstractFloat constructors (can supply a single number or a 2-tuple
const F_or_FF = Union{AbstractFloat, Tuple{AbstractFloat,AbstractFloat}}
asF64(x::AbstractFloat) = Float64(x)
asF64(x::Tuple{AbstractFloat,AbstractFloat}) = Float64(x[1]) + Float64(x[2])

function steprangelen_hp(::Type{Float64}, ref::F_or_FF,
                         step::F_or_FF, nb::Integer,
                         len::Integer, offset::Integer)
    StepRangeLen(TwicePrecision{Float64}(ref...),
                 twiceprecision(TwicePrecision{Float64}(step...), nb), len, offset)
end

function steprangelen_hp(::Type{T}, ref::F_or_FF,
                         step::F_or_FF, nb::Integer,
                         len::Integer, offset::Integer) where {T<:IEEEFloat}
    StepRangeLen{T}(asF64(ref), asF64(step), len, offset)
end



StepRangeLen(ref::TwicePrecision{T}, step::TwicePrecision{T},
             len::Integer, offset::Integer=1) where {T} =
    StepRangeLen{T,TwicePrecision{T},TwicePrecision{T}}(ref, step, len, offset)

# Construct range for rational start=start_n/den, step=step_n/den
function floatrange(::Type{T}, start_n::Integer, step_n::Integer, len::Integer, den::Integer) where T
    len = len + 0 # promote with Int
    if len < 2 || step_n == 0
        return steprangelen_hp(T, (start_n, den), (step_n, den), 0, len, oneunit(len))
    end
    # index of smallest-magnitude value
    imin = _nearest_index(-start_n/step_n+1, len)
    # Compute smallest-magnitude element to 2x precision
    # (imin-1 <= abs(start_n), so this shouldn't overflow, so don't check)
    ref_n = start_n+oftype(start_n, imin-1)*step_n
    nb = nbitslen(T, len, imin)
    steprangelen_hp(T, (ref_n, den), (step_n, den), nb, len, imin)
end

function (:)(start::T, step::T, stop::T) where T<:IEEEFloat
    step == 0 && throw(ArgumentError("range step cannot be zero"))
    # see if the inputs have exact rational approximations (and if so,
    # perform all computations in terms of the rationals)
    step_n, step_d = rat(step)
    if step_d != 0 && T(step_n/step_d) == step
        start_n, start_d = rat(start)
        stop_n, stop_d = rat(stop)
        if start_d != 0 && stop_d != 0 &&
                T(start_n/start_d) == start && T(stop_n/stop_d) == stop
            den = lcm_unchecked(start_d, step_d) # use same denominator for start and step
            m = maxintfloat(T, Int)
            if den != 0 && abs(start*den) <= m && abs(step*den) <= m &&  # will round succeed?
                    rem(den, start_d) == 0 && rem(den, step_d) == 0      # check lcm overflow
                # scale the rationals exactly: start*den can round to a different
                # integer when T has little precision (e.g. Float16)
                start_n *= div(den, start_d)
                step_n *= div(den, step_d)
                len = max(0, Int(div(den*stop_n - stop_d*start_n + step_n*stop_d, step_n*stop_d)))
                # Integer ops could overflow, so check that this makes sense
                if isbetween(start, start + (len-1)*step, stop + step/2) &&
                        !isbetween(start, start + len*step, stop)
                    # Return a 2x precision range
                    return floatrange(T, start_n, step_n, len, den)
                end
            end
        end
    end
    # Fallback, taking start and step literally
    # n.b. we use Int as the default length type for IEEEFloats
    lf = (stop-start)/step
    if lf < 0
        len = 0
    elseif lf == 0
        len = 1
    else
        len = round(Int, lf) + 1
        stop′ = start + (len-1)*step
        # if we've overshot the end, subtract one:
        len -= (start < stop < stop′) + (start > stop > stop′)
    end
    steprangelen_hp(T, start, step, 0, len, 1)
end

step(r::StepRangeLen{T,TwicePrecision{T},TwicePrecision{T}}) where {T<:AbstractFloat} = T(r.step)
step(r::StepRangeLen{T,TwicePrecision{T},TwicePrecision{T}}) where {T} = T(r.step)

range_start_step_length(a::Real, st::IEEEFloat, len::Integer) =
    range_start_step_length(promote(a, st)..., len)

range_start_step_length(a::IEEEFloat, st::Real, len::Integer) =
    range_start_step_length(promote(a, st)..., len)

range_start_step_length(a::IEEEFloat, st::IEEEFloat, len::Integer) =
    range_start_step_length(promote(a, st)..., len)

function range_start_step_length(a::T, st::T, len::Integer) where T<:IEEEFloat
    len = len + 0 # promote with Int
    start_n, start_d = rat(a)
    step_n, step_d = rat(st)
    if start_d != 0 && step_d != 0 &&
            T(start_n/start_d) == a && T(step_n/step_d) == st
        den = lcm_unchecked(start_d, step_d)
        m = maxintfloat(T, Int)
        if abs(den*a) <= m && abs(den*st) <= m &&
                rem(den, start_d) == 0 && rem(den, step_d) == 0
            start_n *= div(den, start_d)
            step_n *= div(den, step_d)
            return floatrange(T, start_n, step_n, len, den)
        end
    end
    steprangelen_hp(T, a, st, 0, len, 1)
end

range_step_stop_length(step::Real, stop::IEEEFloat, len::Integer) =
    range_step_stop_length(promote(step, stop)..., len)

range_step_stop_length(step::IEEEFloat, stop::Real, len::Integer) =
    range_step_stop_length(promote(step, stop)..., len)

function range_step_stop_length(step::IEEEFloat, stop::IEEEFloat, len::Integer)
    r = range_start_step_length(stop, negate(step), len)
    reverse(r)
end

# As in TwicePrecision multiplication and division, both parts of a
# zero or infinite result can carry that value. Compensating the error
# would turn Inf - Inf into NaN, or add +0 to a negative zero.
@inline function _repeated_parts(r)
    eltype(r) <: Union{IEEEFloat,BigFloat} && _range_real_parts(r) || return false
    r.step.hi === r.step.lo && r.ref.hi === r.ref.lo &&
        (iszero(r.step.hi) || isinf(r.step.hi) || (r.len == 2 && isinf(r.step.hi + r.step.lo))) &&
        (iszero(r.ref.hi) || isinf(r.ref.hi))
end

@inline function _has_zero_boundary(r)
    eltype(r) <: Union{IEEEFloat,BigFloat} && _range_real_parts(r) || return false
    if r.ref isa Union{IEEEFloat,BigFloat} && r.step isa Union{IEEEFloat,BigFloat}
        return iszero(r.step) && iszero(r.ref) && signbit(r.ref)
    elseif r.ref isa TwicePrecision && r.step isa TwicePrecision
        return iszero(r.step.hi) && iszero(r.ref.hi) && signbit(r.ref.hi) && _repeated_parts(r)
    end
    return false
end

# The offset separates the two signs of zero. In the slice it is the
# first index on the other side of that boundary, not the nearest index.
@inline function _slice_scaled_zeros(r, s, t)
    _has_zero_boundary(r) && _range_real_parts(s) && !isempty(t) && return _slice_zero_boundary(r, s, t)
    return t
end
@noinline function _slice_zero_boundary(r, s, t::StepRangeLen{T,R,S}) where {T,R,S}
    a, b = r[first(s)], r[last(s)]
    isequal(a, b) && return typeof(t)(_scale_part(R, a), _scale_part(S, a), t.len)
    k = first(s) < r.offset ? cld(r.offset - first(s), step(s)) + 1 :
                             div(first(s) - r.offset, uabs(step(s))) + 2
    return typeof(t)(_scale_part(R, -zero(T)), _scale_part(S, b), t.len, k)
end

# This assumes that r.step has already been split so that (0:len-1)*r.step.hi is exact
function unsafe_getindex(r::StepRangeLen{T,<:TwicePrecision,<:TwicePrecision}, i::Integer) where T
    # Very similar to _getindex_hiprec, but optimized to avoid a 2nd call to add12
    i = oftype(r.offset, i)
    shift_hi = _range_offset(i, r.offset, r.step.hi)
    if _repeated_parts(r)
        x = r.ref.hi + shift_hi
        return T(x + x)
    end
    shift_lo = _range_offset(i, r.offset, r.step.lo)
    x_hi, x_lo = add12(r.ref.hi, shift_hi)
    T(x_hi + (x_lo + (shift_lo + r.ref.lo)))
end

function _getindex_hiprec(r::StepRangeLen{<:Any,<:TwicePrecision,<:TwicePrecision}, i::Integer)
    i isa Bool && throw(ArgumentError("invalid index: $i of type Bool"))
    i = oftype(r.offset, i)
    shift_hi = _range_offset(i, r.offset, r.step.hi)
    shift_lo = _range_offset(i, r.offset, r.step.lo)
    x_hi, x_lo = add12(r.ref.hi, shift_hi)
    x_hi, x_lo = add12(x_hi, x_lo + (shift_lo + r.ref.lo))
    TwicePrecision(x_hi, x_lo)
end

function getindex(r::StepRangeLen{T,<:TwicePrecision,<:TwicePrecision}, s::OrdinalRange{S}) where {T, S<:Integer}
    @boundscheck checkbounds(r, s)
    len = length(s)
    L = typeof(len)
    sstep = step_hp(s)
    rstep = step_hp(r)
    # A full permutation needs no new split of the two-part step.
    if T <: AbstractFloat && S !== Bool && _range_real_parts(r) && _range_real_parts(s) &&
            len == length(r) && len > 0
        sstep == 1 && return StepRangeLen{T}(r.ref, rstep, len, r.offset)
        # One element has no order to reverse, and keeps its step.
        if sstep == -1 && len > 1
            t = StepRangeLen{T}(r.ref, -rstep, len, len - L(r.offset) + oneunit(L))
            return _slice_scaled_zeros(r, s, t)
        end
    end
    if S === Bool
        #rstep *= one(sstep)
        if len == 0
            return StepRangeLen{T}(first(r), rstep, zero(L), oneunit(L))
        elseif len == 1
            if first(s)
                return StepRangeLen{T}(first(r), rstep, oneunit(L), oneunit(L))
            else
                return StepRangeLen{T}(first(r), rstep, zero(L), oneunit(L))
            end
        else # len == 2: `false:true` or `true:-1:false`
            return StepRangeLen{T}(first(s) ? first(r) : last(r), step(r), oneunit(L), oneunit(L))
        end
    else
        # An empty slice can extrapolate to a negative source index.
        if iszero(len) && r.offset isa Unsigned && L !== BigInt
            i = _empty_slice_index(r, first(s))
            return StepRangeLen{T}(i == r.offset ? r.ref : _getindex_hiprec(r, i), rstep, len)
        end
        soffset = _nearest_index(_index_delta(r.offset, first(s))/sstep + 1, len)
        ioffset = L(first(s) + (soffset - oneunit(L)) * sstep)
        if sstep == 1 || len < 2
            newstep = rstep #* one(sstep)
        else
            newstep = rstep * sstep
            newstep = twiceprecision(newstep, nbitslen(T, len, soffset))
        end
        soffset = max(oneunit(L), soffset)
        if ioffset == r.offset
            return _slice_scaled_zeros(r, s, StepRangeLen{T}(r.ref, newstep, len, soffset))
        else
            if !_range_real_parts(r) || !_range_real_parts(s)
                return StepRangeLen{T}(r.ref + (ioffset - r.offset) * rstep, newstep, len, soffset)
            end
            # A BigInt index shifts the reference in BigFloat precision.
            i, j = promote(ioffset, r.offset)
            ref = r.ref + _range_offset(i, j, rstep)
            if _repeated_parts(r) && sstep == 1 && len > 0
                # A contiguous slice missing the boundary is constant.
                a = r[ioffset]
                ref = _scale_part(typeof(ref), a)
                newstep = _scale_part(typeof(newstep), iszero(a) ? a : zero(a))
                return StepRangeLen{T}(ref, newstep, len)
            end
            return _slice_scaled_zeros(r, s, StepRangeLen{T}(ref, newstep, len, soffset))
        end
    end
end

*(x::Real, r::StepRangeLen{<:Real,<:TwicePrecision}) =
    _checked_range(Fix1(*, x), r, StepRangeLen(x*r.ref, twiceprecision(x*r.step, nbitslen(r)), length(r), r.offset))
*(r::StepRangeLen{<:Real,<:TwicePrecision}, x::Real) = x*r
/(r::StepRangeLen{<:Real,<:TwicePrecision}, x::Real) =
    _checked_range(Fix2(/, x), r, StepRangeLen(r.ref/x, twiceprecision(r.step/x, nbitslen(r)), length(r), r.offset))

# `s` is `f.(r)` for an `f` that adds or multiplies by a number, computed from the reference and the
# step of `r`. If an element isn't finite, as in `(1:3) * Inf` or `(1:3) * 1e308`, then the elements of
# `s` can be NaN where those of `f.(r)` are infinite, so check them. They change in one direction, so
# the ends tell whether all are finite.
# provisional, crutcher/verne#3775
_checked_range(f, r::AbstractRange, s) = s
# Scaling a custom range can require only its first element and stride.
# Checking the result by indexing would require additional operations.
_scale_range_supported(r) = r isa Union{StepRangeLen,StepRange,UnitRange,OneTo} && _range_real_parts(r)
_scale_range_supported(r::Union{Slice,IdentityUnitRange}) = _scale_range_supported(r.indices)
_scale_supported(f, r, s) = f isa Fix && _range_real_type(typeof(f.x)) &&
    _scale_range_supported(r) && _range_real_parts(s)

# A zero or infinite scale can collapse an entire progression to one
# value, or leave one boundary between signs. Scaling the stored step
# instead can introduce 0*Inf at the reference or lose the sign of zero.
function _exceptional_scale(f)
    return f isa Union{Fix1{typeof(*)},Fix2{typeof(*)},Fix2{typeof(/)},Fix1{typeof(\)}} &&
           (iszero(f.x) || !isfinite(f.x))
end

_scale_part(::Type{T}, x) where T = convert(T, x)
_scale_part(::Type{TwicePrecision{T}}, x) where T = TwicePrecision{T}(x, x)

@noinline function _scaled_range(f, r, s::StepRangeLen{T,R,S}) where {T,R,S}
    isempty(s) && return s
    t = _scale_progression(f, r, s)
    # An exact integer or rational part cannot store a negative zero.
    # Also, the endpoints of a wrapping progression need not bound it.
    zeroproduct = T <: AbstractFloat && f isa Union{Fix1{typeof(*)},Fix2{typeof(*)}} && iszero(f.x)
    exactpart = R <: Union{Integer,Rational} || S <: Union{Integer,Rational}
    # With unsigned indices a negative zero stride can also lose a sign.
    if (exactpart && (T <: AbstractFloat || eltype(r) <: AbstractFloat)) ||
            (zeroproduct && s.len isa Unsigned && R <: IEEEFloat && S <: IEEEFloat)
        a, b = f(first(r)), f(last(r))
        if !(isequal(first(t), a) && isequal(last(t), b))
            zeroproduct && iszero(a) && iszero(b) || _range_scale_error()
            # Two-part indexing keeps the displacement signed for unsigned lengths.
            z = s.len isa Unsigned ? TwicePrecision(0.0, 0.0) : 0.0
            t = _scale_progression(f, r, StepRangeLen{T}(z, z, s.len))
            isequal(first(t), a) && isequal(last(t), b) || _range_scale_error()
        end
    end
    if r isa StepRangeLen && (r.ref isa _RangeWrappingInteger || (zeroproduct && r.ref isa IEEEFloat)) &&
            r.step isa _RangeWrappingInteger && length(r) isa _RangeWrappingInteger &&
            length(r) > 2 && !iszero(r.step) && !isnan(f.x) &&
            !(eltype(r) <: Unsigned && iszero(first(t)) && iszero(last(t)))
        if r.ref isa IEEEFloat
            # The integer displacement can wrap before addition to the float.
            a, b = (one(r.len) - r.offset) * r.step, (r.len - r.offset) * r.step
        else
            a, b = _getindex_hiprec(r, firstindex(r)), _getindex_hiprec(r, lastindex(r))
        end
        if signbit(r.step) != (b < a) || div(_range_distance(a, b), uabs(r.step)) != length(r)-1
            for i in eachindex(r)
                isequal(t[i], f(r[i])) || _range_scale_error()
            end
        end
    end
    return t
end

function _scale_progression(f, r, s::StepRangeLen{T,R,S}) where {T,R,S}
    value(i) = T(f(r[firstindex(r) + (i - firstindex(s))]))
    lo, hi = firstindex(s), lastindex(s)
    a, b = value(lo), value(hi)
    if isequal(a, b) && !(isnan(a) && r isa StepRangeLen && !isnan(value(r.offset)))
        # Keep an already correct result, including its offset and step.
        if !(T <: Rational || S <: Rational) && isequal(first(s), a) && isequal(last(s), b) &&
                isequal(s[s.offset], value(s.offset))
            return s
        end
        # A rational reference cannot hold NaN, but a float stride can.
        if R <: Union{Integer,Rational} && S <: AbstractFloat && isnan(a)
            return typeof(s)(zero(R), S(a), s.len)
        end
        d = iszero(a) ? a : zero(T)
        return typeof(s)(_scale_part(R, a), _scale_part(S, d), s.len)
    end
    # Scalar false * NaN is zero. No step can preserve it next to a NaN.
    eltype(r) === Bool && isnan(f.x) && _range_scale_error()
    if s.len == 2 && T <: Rational && isinf(a) && iszero(b)
        return typeof(s)(R(b), S(-a), s.len, s.len)
    end
    if s.len == 2 && iszero(a) && isinf(b)
        # Bool multiplication preserves a signed zero at false. Where
        # possible store the infinite gap as a sum of two finite parts
        # (or in a wider step), so zero times the stored step is zero.
        if T === Float64 && S === TwicePrecision{Float64}
            d = copysign(floatmax(T), b)
            return typeof(s)(_scale_part(R, a), S(d, d), s.len)
        elseif T <: Union{Float16,Float32} && S === Float64
            return typeof(s)(R(a), copysign(floatmax(S), b), s.len)
        elseif T <: Rational
            return typeof(s)(R(a), S(b), s.len)
        end
    end
    if T <: AbstractFloat
        # Find the first value unlike a. Signed zeros change there. For
        # infinite steps the offset has to be exactly the NaN (0*Inf).
        while hi - lo > 1
            i = midpoint(lo, hi)
            isequal(value(i), a) ? (lo = i) : (hi = i)
        end
        if iszero(a) && iszero(b)
            t = typeof(s)(_scale_part(R, -zero(T)), _scale_part(S, b), s.len, hi)
            # An unsigned displacement cannot take the sign back.
            return isequal(first(t), a) && isequal(last(t), b) ? t : s
        end
        k = isnan(a) ? firstindex(s) : hi
        if isnan(value(k)) && (isinf(a) || isinf(b))
            d = isinf(b) ? b : -a
            t = typeof(s)(_scale_part(R, zero(T)), _scale_part(S, d), s.len, k)
            if isequal(first(t), a) && isequal(last(t), b) &&
                    (k == firstindex(s) || isequal(value(k - 1), -d)) &&
                    (k == lastindex(s) || isequal(value(k + 1), d))
                return t
            end
        end
    end
    _check_nonfinite_range(f, r, s)
    return s
end

function _checked_range(f, r::AbstractRange{<:Real}, s::StepRangeLen{T}) where T
    _scale_supported(f, r, s) || return s
    if T <: Rational
        (eltype(r) <: AbstractFloat || f isa Union{Fix1{typeof(*)},Fix2{typeof(*)}}) &&
            f isa Fix && f.x isa Rational && isinf(f.x) || return s
    elseif T !== BigFloat
        return s
    end
    _exceptional_scale(f) || return s
    return _scaled_range(f, r, s)
end
@inline function _checked_range(f::F, r::AbstractRange{<:Real}, s::StepRangeLen{<:IEEEFloat}) where F
    _scale_supported(f, r, s) || return s
    # No element is further from 0 than `m`, so nearly always there is nothing to compute. The call gets
    # numbers, as `s` and its parts would have to be in memory for it, also when it isn't made
    ref, step = _parts(s.ref), _parts(s.step)
    if !(ref[1] isa Union{IEEEFloat,BitInteger} && step[1] isa Union{IEEEFloat,BitInteger})
        return _check_range_result(f, r, s)
    end
    m = abs(Float64(ref[1])) + abs(Float64(step[1])) * Float64(length(s))
    if !(0 < m < floatmax(eltype(s)) / 2)
        return _check_finite_range(f, r, typeof(s), ref, step, s.len, s.offset)
    end
    return s
end
_parts(x::TwicePrecision) = (x.hi, x.lo)
_parts(x) = (x,)
@noinline function _check_finite_range(f, r, ::Type{S}, ref, step, len, offset) where S
    s = S(fieldtype(S, :ref)(ref...), fieldtype(S, :step)(step...), len, offset)
    return _check_range_result(f, r, s)
end
function _check_range_result(f, r, s)
    _exceptional_scale(f) && return _scaled_range(f, r, s)
    isempty(s) || (isfinite(first(s)) & isfinite(last(s))) || _check_nonfinite_range(f, r, s)
    return s
end
_range_scale_error() = throw(ArgumentError(
    "no range can hold the elements of the result; `collect` the range before the operation"))

function _check_nonfinite_range(f, r, s)
    function check(i)
        x = s[i]
        y = oftype(x, f(r[firstindex(r) + (i - firstindex(s))]))
        isequal(x, y) || (isfinite(x) && isfinite(y)) || _range_scale_error()
        return isfinite(x)
    end
    mid = oftype(firstindex(s), s.offset)
    if check(mid)
        # Every element on the way to an infinite end has to be right, too. So look at the first
        # one that isn't finite
        for k in (firstindex(s), lastindex(s))
            i = mid
            check(k) && continue
            while max(i, k) - min(i, k) > 1
                j = midpoint(minmax(i, k)...)
                isfinite(s[j]) ? (i = j) : (k = j)
            end
            check(k)
        end
    else
        check(firstindex(s))
        check(lastindex(s))
    end
    return nothing
end

StepRangeLen{T,R,S,L}(r::StepRangeLen{T,R,S,L}) where {T<:AbstractFloat,R<:TwicePrecision,S<:TwicePrecision,L} = r

StepRangeLen{T,R,S,L}(r::StepRangeLen) where {T<:AbstractFloat,R<:TwicePrecision,S<:TwicePrecision,L} =
    _convertSRL(StepRangeLen{T,R,S,L}, r)

StepRangeLen{Float64}(r::StepRangeLen) =
    _convertSRL(StepRangeLen{Float64,TwicePrecision{Float64},TwicePrecision{Float64},Int}, r)
StepRangeLen{T}(r::StepRangeLen) where {T<:IEEEFloat} =
    _convertSRL(StepRangeLen{T,Float64,Float64,Int}, r)

StepRangeLen{Float64}(r::AbstractRange) =
    _convertSRL(StepRangeLen{Float64,TwicePrecision{Float64},TwicePrecision{Float64},Int}, r)
StepRangeLen{T}(r::AbstractRange) where {T<:IEEEFloat} =
    _convertSRL(StepRangeLen{T,Float64,Float64,Int}, r)

function _convertSRL(::Type{StepRangeLen{T,R,S,L}}, r::StepRangeLen{<:Integer}) where {T,R,S,L}
    StepRangeLen{T,R,S,L}(R(r.ref), S(r.step), L(length(r)), L(r.offset))
end

function _convertSRL(::Type{StepRangeLen{T,R,S,L}}, r::AbstractRange{<:Integer}) where {T,R,S,L}
    StepRangeLen{T,R,S,L}(R(first(r)), S(step(r)), L(length(r)))
end

function _convertSRL(::Type{StepRangeLen{T,R,S,L}}, r::AbstractRange{U}) where {T,R,S,L,U}
    # if start and step have a rational approximation in the old type,
    # then we transfer that rational approximation to the new type
    f, s = first(r), step(r)
    start_n, start_d = rat(f)
    step_n, step_d = rat(s)
    if start_d != 0 && step_d != 0 &&
            U(start_n/start_d) == f && U(step_n/step_d) == s
        den = lcm_unchecked(start_d, step_d)
        m = maxintfloat(T, Int)
        if den != 0 && abs(f*den) <= m && abs(s*den) <= m &&
                rem(den, start_d) == 0 && rem(den, step_d) == 0
            start_n *= div(den, start_d)
            step_n *= div(den, step_d)
            return floatrange(T, start_n, step_n, L(length(r)), den)
        end
    end
    return __convertSRL(StepRangeLen{T,R,S,L}, r)
end

function __convertSRL(::Type{StepRangeLen{T,R,S,L}}, r::StepRangeLen{U}) where {T,R,S,L,U}
    StepRangeLen{T,R,S,L}(R(r.ref), S(r.step), L(length(r)), L(r.offset))
end
function __convertSRL(::Type{StepRangeLen{T,R,S,L}}, r::AbstractRange{U}) where {T,R,S,L,U}
    StepRangeLen{T,R,S,L}(R(first(r)), S(step(r)), L(length(r)))
end

# Sum in the same word as a vector. Neither ref * length nor the
# contribution of the step needs to fit separately. Halve before reducing
# the count, since it can be wider than the accumulator.
function sum(r::StepRangeLen{T,<:_RangeWrappingInteger,<:_RangeWrappingInteger,L}) where {T<:_RangeWrappingInteger,L<:Integer}
    L <: Union{Bool,BitInteger,BigInt} || return invoke(sum, Tuple{StepRangeLen}, r)
    P = _range_sum_type(T)
    l = length(r)
    iszero(l) && return zero(P)
    # An explicit narrow length can make indexing wrap *before* the
    # accumulator does. A unit stride can wrap at most once, since
    # even the length fits in one word.
    if l isa _RangeWrappingInteger && max(sizeof(l), sizeof(T), sizeof(r.step)) < sizeof(Int)
        if r isa StepRangeLen{T,T,T,T} && (isone(r.step) || r.step == -1)
            n, a, d = l % P, first(r) % P, r.step % P
            # The excess past the limit counts the wrapped terms, with sign.
            stop = Int(a) + (Int(n) - 1) * Int(d)
            excess = stop - clamp(stop, Int(typemin(T)), Int(typemax(T)))
            return n * a + ((n * (n - one(P))) >> 1) * d - ((excess % P) << (8 * sizeof(T)))
        end
        if Int128(first(r)) + (Int128(l) - 1) * r.step != last(r)
            return mapreduce(identity, add_sum, r)
        end
    end
    n, d = l % P, r.step % P
    a = r.ref % P + (one(P) - r.offset % P) * d
    h = (l >> 1) % P
    return n * a + (iseven(l) ? n - one(P) : n) * h * d
end

_sum_step(::Type{T}, step, n) where T = T(_step_product(T, step, n))

# Round the product of a 64-bit stride and a 128-bit index sum
# only once. When the product exceeds 128 bits, the top two words contain
# at least 65 bits. Only whether the low word is nonzero affects rounding.
function _sum_step(::Type{T}, step::BitInteger64, n::Int128) where {T<:IEEEFloat}
    a, b = UInt128(uabs(step)), uabs(n)
    lo = a * (b % UInt64)
    hi = a * (b >> 64) + (lo >> 64)
    tail = lo % UInt64
    p = if hi <= typemax(UInt64)
        T((hi << 64) | tail)
    else
        T(hi | !iszero(tail)) * T(0x1p64)
    end
    return signbit(step) != signbit(n) && !iszero(p) ? -p : p
end

function sum(r::StepRangeLen)
    l = length(r)
    # A custom step can dispatch on the signedness of the displacement
    # or on the width of the reference term. Keep its original arithmetic.
    I = Union{Bool,BitInteger,BigInt}
    R = Union{I,IEEEFloat,BigFloat,Rational{<:I}}
    N = Union{R,Complex{<:R},TwicePrecision{<:IEEEFloat}}
    builtin = r isa StepRangeLen{<:N,<:N,<:N,<:I}
    builtin && eltype(r) <: IEEEFloat && isconcretetype(eltype(r)) && iszero(l) && return zero(eltype(r))
    # Compute the contribution of step over all indices.
    # Indexes on opposite side of r.offset contribute with opposite sign,
    #    r.step * (sum(1:np) - sum(1:nn))
    np, nn = l - r.offset, r.offset - 1  # positive, negative
    # To prevent overflow in sum(1:n), multiply its factors by the step
    sp, sn = sumpair(np), sumpair(nn)
    W = builtin ? typeof(signed(widen(l))) : widen(typeof(l))
    Δn = W(sp[1]) * W(sp[2]) - W(sn[1]) * W(sn[2])
    if builtin && r.ref isa IEEEFloat && r.step isa _RangeWrappingInteger && l isa _RangeWrappingInteger
        s = _sum_step(typeof(r.ref), r.step, Δn)
    else
        s = r.step * Δn
    end
    # Add in contributions of ref
    # A negative reference times an unsigned count would wrap before
    # conversion to the floating element type. Form this term exactly.
    if builtin && eltype(r) <: IEEEFloat && r.ref isa _RangeWrappingInteger && l isa _RangeWrappingInteger
        ref = widemul(r.ref, l)
    else
        ref = r.ref * l
    end
    convert(eltype(r), s + ref)
end
# For one reduction block sum the represented values, pairing opposite
# ends before adding the centre. Scaling by a power of two prevents
# intermediate overflow. Keep constant cost for longer ranges.
function _sum_overflow(r, l, fallback)
    block = pairwise_blocksize(identity, add_sum)
    if 0 < l <= block
        total = TwicePrecision(0.0)
        # Both indices stay within 1:l. The loop runs at most block ÷ 2 times.
        @assume_effects :terminates_locally for i in one(l):(l >> 1)
            x = unsafe_getindex(r, i) / block
            y = unsafe_getindex(r, l - i + one(l)) / block
            total += TwicePrecision(add12(x, y)...)
        end
        if isodd(l)
            centre = unsafe_getindex(r, (l >> 1) + one(l))
            iszero(total.hi) && return centre
            total += centre / block
        end
        return total.hi * block
    end
    # For longer ranges the rounded endpoints cannot resolve cancellation
    # or a sum close to floatmax. Only recover clear overflow.
    a, b = first(r), last(r)
    mid = a / 2 + b / 2
    margin = 16 * eps(max(abs(a), abs(b)))
    return abs(mid) > floatmax(Float64) / Float64(l) + margin ? copysign(Inf, mid) : fallback
end

function sum(r::StepRangeLen{<:Any,<:TwicePrecision,<:TwicePrecision})
    l = length(r)
    # Compute the contribution of step over all indices.
    # Indexes on opposite side of r.offset contribute with opposite sign,
    #    r.step * (sum(1:np) - sum(1:nn))
    np, nn = l - r.offset, r.offset - 1  # positive, negative
    # To prevent overflow in sum(1:n), multiply its factors by the step
    sp, sn = sumpair(np), sumpair(nn)
    tp = _tp_prod(r.step, sp[1], sp[2])
    tn = _tp_prod(r.step, sn[1], sn[2])
    s_hi, s_lo = add12(tp.hi, -tn.hi)
    s_lo += tp.lo - tn.lo
    # Add in contributions of ref
    ref = r.ref * l
    sm_hi, sm_lo = add12(s_hi, ref.hi)
    total = add12(sm_hi, sm_lo + s_lo + ref.lo)[1]
    if _repeated_parts(r) && isnan(total)
        l == 2 && return oftype(total, first(r) + last(r))
        if iszero(r.step.hi) && isinf(r.ref.hi)
            return iszero(l) ? zero(total) : oftype(total, r.ref.hi)
        end
    end
    if r isa StepRangeLen{Float64,TwicePrecision{Float64},TwicePrecision{Float64}} && l isa BitInteger &&
            isnan(total) && isfinite(first(r)) && isfinite(last(r))
        return _sum_overflow(r, l, total)
    end
    return total
end

# sum(1:n) as a product of two integers
sumpair(n::Integer) = iseven(n) ? (n+1, n>>1) : (n, (n+1)>>1)

function +(r1::StepRangeLen{T,R}, r2::StepRangeLen{T,R}) where T where R<:TwicePrecision
    len = length(r1)
    (len == length(r2) ||
        throw(DimensionMismatch("argument dimensions must match")))
    if r1.offset == r2.offset
        imid = r1.offset
        ref = r1.ref + r2.ref
    else
        imid = round(typeof(len), (r1.offset+r2.offset)/2)
        ref1mid = _getindex_hiprec(r1, imid)
        ref2mid = _getindex_hiprec(r2, imid)
        ref = ref1mid + ref2mid
    end
    step = twiceprecision(r1.step + r2.step, nbitslen(T, len, imid))
    StepRangeLen{T,typeof(ref),typeof(step),typeof(len)}(ref, step, len, imid)
end

## LinRange

# For Float16, Float32, and Float64, this returns a StepRangeLen
function range_start_stop_length(start::T, stop::T, len::Integer) where {T<:IEEEFloat}
    len = len + 0 # promote with Int
    len < 2 && return _linspace1(T, start, stop, len)
    if start == stop
        return steprangelen_hp(T, start, zero(T), 0, len, 1)
    end
    # Attempt to find exact rational approximations
    _, start_d = rat(start)
    _, stop_d = rat(stop)
    if start_d != 0 && stop_d != 0
        den = lcm_unchecked(start_d, stop_d)
        m = maxintfloat(T, Int)
        if den != 0 && abs(den*start) <= m && abs(den*stop) <= m
            start_n = round(Int, den*start)
            stop_n = round(Int, den*stop)
            if T(start_n/den) == start && T(stop_n/den) == stop
                return _linspace(T, start_n, stop_n, len, den)
            end
        end
    end
    _linspace(start, stop, len)
end

function _linspace(start::T, stop::T, len::Integer) where {T<:IEEEFloat}
    len = len + 0 # promote with Int
    (isfinite(start) && isfinite(stop)) || throw(ArgumentError("start and stop must be finite, got $start and $stop"))
    # Find the index that returns the smallest-magnitude element
    Δ, Δfac = stop-start, 1
    if !isfinite(Δ)   # handle overflow for large endpoints
        Δ, Δfac = stop/len - start/len, len
    end
    L = typeof(len)
    lenn1 = len - oneunit(L)
    imin = if signbit(start) == signbit(stop)
        # The zero crossing lies outside the interval. Its index can overflow
        # even for small lengths when the endpoints are close in Float16.
        abs(start) < abs(stop) ? oneunit(L) : len
    else
        tmin = -(start/Δ)/Δfac
        _nearest_index(tmin*lenn1 + 1, len)
    end
    if 1 < imin < len
        # The smallest-magnitude element is in the interior
        t = (imin - 1)/lenn1
        ref = T((1-t)*start + t*stop)
        step = imin-1 < len-imin ? (ref-start)/(imin-1) : (stop-ref)/(len-imin)
    elseif imin <= 1
        imin = oneunit(L)
        ref = start
        step = (Δ/(lenn1))*Δfac
    else
        imin = len
        ref = stop
        step = (Δ/(lenn1))*Δfac
    end
    if len == 2 && !isfinite(step)
        # For very large endpoints where step overflows, exploit the
        # split-representation to handle the overflow
        return steprangelen_hp(T, start, (-start, stop), 0, len, oneunit(L))
    end
    # 2x calculations to get high precision endpoint matching while also
    # preventing overflow in ref_hi+(i-offset)*step_hi
    m, k = prevfloat(floatmax(T)), max(imin-1, len-imin)
    step_hi_pre = clamp(step, max(-(m+ref)/k, (-m+ref)/k), min((m-ref)/k, (m+ref)/k))
    nb = nbitslen(T, len, imin)
    step_hi = truncbits(step_hi_pre, nb)
    x1_hi, x1_lo = add12(_range_offset(oneunit(L), imin, step_hi), ref)
    x2_hi, x2_lo = add12((len-imin)*step_hi, ref)
    a, b = (start - x1_hi) - x1_lo, (stop - x2_hi) - x2_lo
    step_lo = (b - a)/(len - 1)
    ref_lo = a - _range_offset(oneunit(L), imin, step_lo)
    steprangelen_hp(T, (ref, ref_lo), (step_hi, step_lo), 0, len, imin)
end

# range for rational numbers, start = start_n/den, stop = stop_n/den
# Note this returns a StepRangeLen
_linspace(::Type{T}, start::Integer, stop::Integer, len::Integer) where {T<:IEEEFloat} = _linspace(T, start, stop, len, one(start))
function _linspace(::Type{T}, start_n::Integer, stop_n::Integer, len::Integer, den::Integer) where T<:IEEEFloat
    len = len + 0 # promote with Int
    len < 2 && return _linspace1(T, start_n/den, stop_n/den, len)
    L = typeof(len)
    start_n == stop_n && return steprangelen_hp(T, (start_n, den), (zero(start_n), den), 0, len, oneunit(L))
    # The endpoints can be wider than the length. The step can be negative.
    W = widen(signed(promote_typeof(start_n, stop_n, len)))
    a, b = W(start_n), W(stop_n)
    ref_denom = signed(widen(len-1)) * den
    if start_n isa Unsigned && stop_n isa Unsigned
        # The nearer endpoint is the reference. Multiplying it by an
        # unsigned length can overflow even the widened signed type.
        imin = a < b ? oneunit(L) : len
        ref = (min(a, b), den)
    else
        tmin = -Float64(a)/Float64(b - a)
        imin = _nearest_index(tmin*(len-1)+1, len)
        ref_num = W(len-imin) * a + W(imin-1) * b
        ref = (ref_num, ref_denom)
    end
    step_full = (b - a, ref_denom)
    steprangelen_hp(T, ref, step_full, nbitslen(T, len, imin), len, imin)
end

# For len < 2
function _linspace1(::Type{T}, start, stop, len::Integer) where T<:IEEEFloat
    len >= 0 || throw(ArgumentError("range($start, stop=$stop, length=$len): negative length"))
    if len <= 1
        len == 1 && (start == stop || throw(ArgumentError("range($start, stop=$stop, length=$len): endpoints differ")))
        # Ensure that first(r)==start and last(r)==stop even for len==0
        # The output type must be consistent with steprangelen_hp
        if T<:Union{Float32,Float16}
            return StepRangeLen{T}(Float64(start), Float64(start) - Float64(stop), len, 1)
        else # T == Float64
            return StepRangeLen(TwicePrecision(start, zero(T)), TwicePrecision(start, -stop), len, 1)
        end
    end
    throw(ArgumentError("should only be called for len < 2, got $len"))
end

### Numeric utilities

# Approximate x with a rational representation as a pair of Int values.
# Guaranteed to return, but not guaranteed to return a precise answer.
# https://en.wikipedia.org/wiki/Continued_fraction#Best_rational_approximations
function rat(x)
    y = x
    a = d = 1
    b = c = 0
    m = maxintfloat(narrow(typeof(x)), Int)
    while abs(y) <= m
        f = trunc(Int, y)
        y -= f
        a, c = f*a + c, a
        b, d = f*b + d, b
        max(abs(a), abs(b)) <= convert(Int,m) || return c, d
        oftype(x,a)/oftype(x,b) == x && break
        y = inv(y)
    end
    return a, b
end

# This version of lcm does not check for overflows
lcm_unchecked(a::T, b::T) where T<:Integer = a * div(b, gcd(a, b))

narrow(::Type{T}) where {T<:AbstractFloat} = Float64
narrow(::Type{Float64}) = Float32
narrow(::Type{Float32}) = Float16
narrow(::Type{Float16}) = Float16

function _tp_prod(t::TwicePrecision, x, y...)
    @inline
    _tp_prod(t * x, y...)
end
_tp_prod(t::TwicePrecision) = t
<(x::TwicePrecision{T}, y::TwicePrecision{T}) where {T} =
    x.hi < y.hi || ((x.hi == y.hi) & (x.lo < y.lo))

isbetween(a, x, b) = a <= x <= b || b <= x <= a

# These functions exist for use in LogRange:

_exp_allowing_twice64(x::Number) = exp(x)
_exp_allowing_twice64(x::TwicePrecision{Float64}) = Math.exp_impl(x.hi, x.lo, Val(:ℯ))

# No error on negative x, and for NaN/Inf this returns junk:
function _log_twice64_unchecked(x::Float64)
    xu = reinterpret(UInt64, x)
    if xu < (UInt64(1)<<52) # x is subnormal
        xu = reinterpret(UInt64, x * 0x1p52) # normalize x
        xu &= ~sign_mask(Float64)
        xu -%= (UInt64(52) << 52) # mess with the exponent
    end
    TwicePrecision(Math._log_ext(xu)...)
end

# This file is a part of Julia. License is MIT: https://julialang.org/license

# Div is truncating by default

"""
    div(x, y, r::RoundingMode=RoundToZero)

The quotient from Euclidean (integer) division. Computes `x / y`, rounded to
an integer according to the rounding mode `r`. In other words, the quantity

    round(x / y, r)

without any intermediate rounding.

!!! compat "Julia 1.4"
    The three-argument method taking a `RoundingMode` requires Julia 1.4 or later.

See also [`fld`](@ref) and [`cld`](@ref), which are special cases of this function.

!!! compat "Julia 1.9"
    `RoundFromZero` requires at least Julia 1.9.

# Examples:
```jldoctest
julia> div(4, 3, RoundToZero) # Matches div(4, 3)
1
julia> div(4, 3, RoundDown) # Matches fld(4, 3)
1
julia> div(4, 3, RoundUp) # Matches cld(4, 3)
2
julia> div(5, 2, RoundNearest)
2
julia> div(5, 2, RoundNearestTiesAway)
3
julia> div(-5, 2, RoundNearest)
-2
julia> div(-5, 2, RoundNearestTiesAway)
-3
julia> div(-5, 2, RoundNearestTiesUp)
-2
julia> div(4, 3, RoundFromZero)
2
julia> div(-4, 3, RoundFromZero)
-2
```
!!! note "Floating-point numbers"
    Accurate results for floating-point arguments are only guaranteed when the
    mathematical value ``\\frac{x}{y}`` is within the range of exactly representable
    integers for the given floating-point type, that is, when `eps(x/y) ≤ 1`, or
    in other words, given `a = div(x, y)`, when `abs(a) < maxintfloat(a)`.

    Because `div(x, y)` implements strict truncated rounding based on the quotient
    and remainder of the Euclidean division, and because the binary representation
    of floating-point numbers (in most cases) only approximates the decimal
    representation we use, unintuitive situations can arise. For example:
    ```jldoctest
    julia> div(6.0, 0.1)
    59.0
    julia> 6.0 / 0.1
    60.0
    julia> 6.0 / big(0.1)
    59.99999999999999666933092612453056361837965690217069245739573412231113406246995
    ```
    What is happening here is that the binary representation of the `Float64`
    number written as `0.1` is slightly larger than the numerical value ``0.1``
    (just like `0.3333333333333333` is less than ``1/3`` in decimal), while `6.0`
    represents the number ``6`` precisely. Therefore the mathematical result of
    `6.0` divided by (the `Float64` representation of) `0.1` is slightly less
    than ``60``. The result of the floating-point division is rounded to precisely
    `60.0`, but `div(6.0, 0.1, RoundToZero)` takes account of the quotient and
    (here non-zero) remainder of the Euclidean division, so the result is `59.0`.

    See also [`rem`](@ref), [`divrem`](@ref).
"""
div(x, y, r::RoundingMode)

div(a, b) = div(a, b, RoundToZero)

"""
    rem(x, y, r::RoundingMode=RoundToZero)

Compute the remainder of `x` after integer division by `y`, with the quotient rounded
according to the rounding mode `r`. In other words, the quantity

    x - y * round(x / y, r)

without any intermediate rounding.

- if `r == RoundNearest`, then the result is exact, and in the interval
  ``[-|y| / 2, |y| / 2]``. See also [`RoundNearest`](@ref).

- if `r == RoundToZero` (default), then the result is exact, and in the interval
  ``[0, |y|)`` if `x` is positive, or ``(-|y|, 0]`` otherwise. See also [`RoundToZero`](@ref).

- if `r == RoundDown`, then the result is in the interval ``[0, |y|)`` if `y` is positive, or
  ``(-|y|, 0]`` otherwise. The result may not be exact if `x` and `y` have different signs, and
  `abs(x) < abs(y)`. See also [`RoundDown`](@ref).

- if `r == RoundUp`, then the result is in the interval ``(-|y|, 0]`` if `y` is positive, or
  ``[0, |y|)`` otherwise. The result may not be exact if `x` and `y` have the same sign, and
  `abs(x) < abs(y)`. See also [`RoundUp`](@ref).

- if `r == RoundFromZero`, then the result is in the interval ``(-|y|, 0]`` if `x` is positive, or
  ``[0, |y|)`` otherwise. The result may not be exact if `x` and `y` have the same sign, and
  `abs(x) < abs(y)`. See also [`RoundFromZero`](@ref).

If `x` or `y` is an unsigned fixed-width integer, the remainder can still be negative with a rounding
mode other than `RoundToZero` and `RoundDown`. In these modes it has the signed type of the common
width wherever it can be negative, and an `InexactError` is thrown if it doesn't fit.

!!! compat "Julia 1.9"
    `RoundFromZero` requires at least Julia 1.9.

# Examples:
```jldoctest
julia> x = 9; y = 4;

julia> x % y  # same as rem(x, y)
1

julia> x ÷ y  # same as div(x, y)
2

julia> x == div(x, y) * y + rem(x, y)
true
```
"""
rem(x, y, r::RoundingMode)

# TODO: Make these primitive and have the two-argument version call these
rem(x, y, ::RoundingMode{:ToZero}) = rem(x, y)
rem(x, y, ::RoundingMode{:Down}) = mod(x, y)
function rem(x, y, r::RoundingMode{:Up})
    # Outside Base's numeric types the only operations needed are - and mod.
    _is_builtin_integer(y) && _is_builtin_real(x) || return mod(x, -y)
    # Negation can wrap for unsigned divisors and signed minima.
    x isa AbstractFloat && return rem(promote(x, y)..., r)
    if x isa BitSigned && typeof(x) === typeof(y)
        # Correct a truncated remainder only when it has the divisor’s sign.
        m = rem(x, y)
        return m - ifelse(!signbit(m ⊻ y) & !iszero(m), y, zero(y))
    end
    # Negating a Bool gives an Int. Keep that widening when it provides
    # a signed result for a fraction with a narrow unsigned numerator.
    if x isa Rational && y isa Bool && promote_typeof(x, -y) <: Rational{<:Signed}
        return mod(x, -y)
    end
    # For a reduced fraction only an integer can be an exact multiple. Check
    # before promotion can reject a negative numerator or the negated divisor.
    if x isa Rational && promote_typeof(x, y) <: Rational{<:Unsigned} &&
            isinteger(x) && iszero(rem(numerator(x), y))
        return zero(promote_typeof(x, y))
    end
    if y isa Signed && !(x isa Signed)
        # the common type of `x` and `y` can be unsigned
        z = -y
        z == y || return mod(x, z)
        # A minimum signed divisor has no opposite at its own width.
        # The denominator times its magnitude fits in twice the common width.
        if x isa Rational{<:BitInteger} && y isa BitSigned && !iszero(y)
            if x isa Rational{Int128}
                # The modulus may need the sign bit, or even exceed UInt128.
                # In the latter case a negative input would need a positive
                # numerator of at least 2^127. The fraction stays reduced.
                a, b = numerator(x), denominator(x)
                m, overflow = mul_with_overflow(unsigned(b), UInt128(uabs(y)))
                if overflow
                    a < 0 && throw(InexactError(:rem, Int128, (x, y)))
                    return x
                end
                t = rem(uabs(a), m)
                return unsafe_rational(Int128(a < 0 && !iszero(t) ? m - t : t), b)
            end
            W = widen(signed(promote_typeof(numerator(x), y)))
            return convert(promote_typeof(x, y), mod(x, -W(y)))
        end
    end
    x isa Integer || return rem(promote(x, y)..., r)
    x, y = _promote_if_signed(x, y)
    m = mod(x, y)
    return m - (iszero(m) ? zero(y) : y)
end
rem(x, y, r::RoundingMode{:Nearest}) = x - y * div(x, y, r)
rem(x::Integer, y::Integer, r::RoundingMode{:Nearest}) = divrem(x, y, r)[2]
function rem(x::Integer, y::Integer, rnd::Union{typeof(RoundNearestTiesAway),
                                                typeof(RoundNearestTiesUp)})
    divrem(x, y, rnd)[2]
end
# The parser calls ndigits before BigInt is defined.
_is_builtin_integer(x) = x isa Union{BitInteger,Bool} || x isa BigInt
_is_builtin_real(x) = _is_builtin_real_type(typeof(x))
_is_builtin_real_type(T) = T <: Union{BitInteger,Bool,IEEEFloat,Rational{<:BitInteger}} ||
    T <: Union{BigInt,BigFloat,Rational{BigInt},Rational{Bool}} || T <: MathConstants._KnownIrrational

# `mod` of a signed and a narrower unsigned integer is unsigned. That can't represent a negative
# remainder, but their common type can.
_promote_if_signed(x, y) = (x, y)
_promote_if_signed(x::Signed, y::BitUnsigned) =
    _is_builtin_integer(x) && promote_typeof(x, y) <: Signed ? promote(x, y) : (x, y)
function rem(x, y, ::typeof(RoundFromZero))
    x, y = _promote_if_signed(x, y)
    signbit(x) == signbit(y) ? rem(x, y, RoundUp) : rem(x, y, RoundDown)
end
function rem(x::AbstractFloat, y::AbstractFloat, rnd::Union{typeof(RoundNearestTiesAway),
                                                            typeof(RoundNearestTiesUp)})
    r = mod(x, y)
    isnan(r) && return r
    if !iszero(r)
        m, n = abs(r) < floatmax(r)/2 ? abs.((2r, y)) : abs.((r, y/2))
        m < n && return r
        m > n && return mod(x, -y)
        rnd === RoundNearestTiesAway && signbit(x) != signbit(y) &&
            abs(rem(x, y)) != abs(y)/2 && return mod(x, -y)
    end
    rnd === RoundNearestTiesUp || signbit(x) == signbit(y) ? mod(x, -y) : r
end

"""
    fld(x, y)

Largest integer less than or equal to `x / y`. Equivalent to `div(x, y, RoundDown)`.

See also [`div`](@ref), [`cld`](@ref), [`mod`](@ref), [`fldmod`](@ref).

# Examples
```jldoctest
julia> fld(7.3, 5.5)
1.0

julia> fld.(-5:5, 3)'
1×11 adjoint(::Vector{Int64}) with eltype Int64:
 -2  -2  -1  -1  -1  0  0  0  1  1  1
```
!!! note "Floating-point numbers"
    Accurate results for floating-point arguments are only guaranteed when the
    mathematical value ``\\frac{x}{y}`` is within the range of exactly representable
    integers for the given floating-point type, that is, when `eps(x/y) ≤ 1`, or
    in other words, given `a = fld(x, y)`, when `abs(a) < maxintfloat(a)`.

    Because `fld(x, y)` implements strict floored rounding based on the quotient
    and remainder of the Euclidean division, and because the binary representation
    of floating-point numbers (in most cases) only approximates the decimal
    representation we use, unintuitive situations can arise. For example:
    ```jldoctest
    julia> fld(6.0, 0.1)
    59.0
    julia> 6.0 / 0.1
    60.0
    julia> 6.0 / big(0.1)
    59.99999999999999666933092612453056361837965690217069245739573412231113406246995
    ```
    What is happening here is that the binary representation of the `Float64`
    number written as `0.1` is slightly larger than the numerical value ``0.1``
    (just like `0.3333333333333333` is less than ``1/3`` in decimal), while `6.0`
    represents the number ``6`` precisely. Therefore the mathematical result of
    `6.0` divided by (the `Float64` representation of) `0.1` is slightly less
    than ``60``. The result of the floating-point division is rounded to precisely
    `60.0`, but `fld(6.0, 0.1)` takes account of the quotient and (here non-zero)
    remainder of the Euclidean division, so the result is `59.0`.

    See also [`rem`](@ref), [`divrem`](@ref).
"""
fld(a, b) = div(a, b, RoundDown)

"""
    cld(x, y)

Smallest integer larger than or equal to `x / y`. Equivalent to `div(x, y, RoundUp)`.

See also [`div`](@ref), [`fld`](@ref), [`mod1`](@ref), [`cldmod1`](@ref).

# Examples
```jldoctest
julia> cld(5.5, 2.2)
3.0

julia> cld.(-5:5, 3)'
1×11 adjoint(::Vector{Int64}) with eltype Int64:
 -1  -1  -1  0  0  0  1  1  1  2  2
```
!!! note "Floating-point numbers"
    Accurate results for floating-point arguments are only guaranteed when the
    mathematical value ``\\frac{x}{y}`` is within the range of exactly representable
    integers for the given floating-point type, that is, when `eps(x/y) ≤ 1`, or
    in other words, given `a = cld(x, y)`, when `abs(a) < maxintfloat(a)`.

    Because `cld(x, y)` implements strict ceiled rounding based on the quotient
    and remainder of the Euclidean division, and because the binary representation
    of floating-point numbers (in most cases) only approximates the decimal
    representation we use, unintuitive situations can arise. For example:
    ```jldoctest
    julia> cld(3.0, 0.3)
    11.0
    julia> 3.0 / 0.3
    10.0
    julia> 3.0 / big(0.3)
    10.00000000000000037007434154171886050337904945061778828900298697586147515340753
    ```
    What is happening here is that the binary representation of the `Float64`
    number written as `0.3` is slightly less than the numerical value ``0.3``
    (just like `0.3333333333333333` is less than ``1/3`` in decimal), while `3.0`
    represents the number ``3`` precisely. Therefore the mathematical result of
    `3.0` divided by (the `Float64` representation of) `0.3` is slightly larger
    than ``10``. The result of the floating-point division is rounded to precisely
    `10.0`, but `cld(3.0, 0.3)` takes account of the quotient and (here non-zero)
    remainder of the Euclidean division, so the result is `11.0`.

    See also [`rem`](@ref), [`divrem`](@ref).
"""
cld(a, b) = div(a, b, RoundUp)

# Keep the promoted operation when both operands fit, including when the
# signed type is wider. Otherwise the operands have opposite signs, so
# adding y to the truncated remainder gives mod1 even for exact multiples.
_unsigned_promotion_fails(s, u) = promote_typeof(s, u) <: Unsigned && s < 0

function mod1(x::BitSigned, y::BitUnsigned)
    _unsigned_promotion_fails(x, y) && return y +% rem(x, y)
    return mod1(promote(x, y)...)
end
function mod1(x::BitUnsigned, y::BitSigned)
    _unsigned_promotion_fails(y, x) && return y + signed(rem(x, y))
    return mod1(promote(x, y)...)
end

"""
    fld1(a, b)

Legacy spelling of `cld(a, b)` for integers of the same type.

See also [`cld`](@ref).
"""
fld1(a, b) = cld(a, b)

# divrem
"""
    divrem(x, y, r::RoundingMode=RoundToZero)

The quotient and remainder from Euclidean division.
Equivalent to `(div(x, y, r), rem(x, y, r))`. Equivalently, with the default
value of `r`, this call is equivalent to `(x ÷ y, x % y)`.

For unsigned fixed-width integers the remainder can have a signed type, as described for
[`rem`](@ref). An `InexactError` is thrown if it doesn't fit, even if the quotient does.
[`div`](@ref) gives the quotient alone.

See also [`fldmod`](@ref), [`cldmod1`](@ref), [`div`](@ref), [`rem`](@ref).

# Examples
```jldoctest
julia> divrem(3, 7)
(0, 3)

julia> divrem(7, 3)
(2, 1)
```
"""
divrem(x, y) = divrem(x, y, RoundToZero)


function divrem(a, b, r::RoundingMode)
    if r === RoundToZero
        # For compat. Remove in 2.0.
        (div(a, b), rem(a, b))
    elseif r === RoundDown
        # For compat. Remove in 2.0.
        (fld(a, b), mod(a, b))
    else
        (div(a, b, r), rem(a, b, r))
    end
end
# With unlike signs, the general method for `RoundFromZero` would promote a negative remainder to
# unsigned. The other modes are handled in the method below.
divrem(a::BitSigned, b::BitUnsigned, r::typeof(RoundFromZero)) = (div(a, b, r), rem(a, b, r))
divrem(a::BitUnsigned, b::BitSigned, r::typeof(RoundFromZero)) = (div(a, b, r), rem(a, b, r))
# avoids calling rem for Integers-Integers (all modes),
# a - d * b not precise for Floats - AbstractFloat, AbstractIrrational.
# Rationals are still slower
function divrem(a::Integer, b::Integer, r::Union{typeof(RoundUp),
                                                typeof(RoundDown),
                                                typeof(RoundToZero)})
    # `fldmod(a, b)` is documented as `(fld(a, b), mod(a, b))`. Provisional, crutcher/verne#2851
    r === RoundDown && a isa BitUnsigned && b isa BitSigned && return (fld(a, b), mod(a, b))
    if r !== RoundDown && (a isa BitSigned && b isa BitUnsigned || a isa BitUnsigned && b isa BitSigned)
        # With unlike signs, reconstructing a remainder by subtraction can promote
        # a negative result to unsigned. Use the operation with the right sign.
        r === RoundToZero && return divrem(a, b)
        return (div(a, b, r), rem(a, b, r))
    end
    if r === RoundToZero
        # For compat. Remove in 2.0.
        d = div(a, b)
        (d, a - d * b)
    elseif r === RoundDown
        # For compat. Remove in 2.0.
        d = fld(a, b)
        (d, a - d * b)
    elseif r === RoundUp
        # For compat. Remove in 2.0.
        d = div(a, b, r)
        (d, a - d * b)
    end
end
# For fixed-width integers the floored/ceiled quotient times `b` lies in
# `(a - b, a + b]` and so wraps on valid inputs (e.g. `fld(typemin(Int), 3)*3`);
# the remainder is correct only through wrap-cancellation.  The truncated
# quotient satisfies `|d*b| <= |a|`, so the RoundToZero branch cannot overflow
# and stays on checkable operators.
function divrem(a::T, b::T, r::Union{typeof(RoundUp),
                                     typeof(RoundDown),
                                     typeof(RoundToZero)}) where T<:BitSigned
    if r === RoundToZero
        d = div(a, b)
        (d, a - d * b)
    elseif r === RoundDown
        d = fld(a, b)
        (d, a -% d *% b)
    elseif r === RoundUp
        d = div(a, b, r)
        (d, a -% d *% b)
    end
end
function divrem(x::Integer, y::Integer, rnd::typeof(RoundNearest))
    (q, r) = divrem(x, y)
    if x >= 0
        if y >= 0
            r >=        (y÷2) + (isodd(y) | iseven(q)) ? (q+true, r-y) : (q, r)
        else
            r >=       -(y÷2) + (isodd(y) | iseven(q)) ? (q-true, r+y) : (q, r)
        end
    else
        if y >= 0
            r <= -signed(y÷2) - (isodd(y) | iseven(q)) ? (q-true, r+y) : (q, r)
        else
            r <=        (y÷2) - (isodd(y) | iseven(q)) ? (q+true, r-y) : (q, r)
        end
    end
end
function divrem(x::Integer, y::Integer, rnd:: typeof(RoundNearestTiesAway))
    (q, r) = divrem(x, y)
    if x >= 0
        if y >= 0
            r >=        (y÷2) + isodd(y) ? (q+true, r-y) : (q, r)
        else
            r >=       -(y÷2) + isodd(y) ? (q-true, r+y) : (q, r)
        end
    else
        if y >= 0
            r <= -signed(y÷2) - isodd(y) ? (q-true, r+y) : (q, r)
        else
            r <=        (y÷2) - isodd(y) ? (q+true, r-y) : (q, r)
        end
    end
end
function divrem(x::Integer, y::Integer, rnd::typeof(RoundNearestTiesUp))
    (q, r) = divrem(x, y)
    if x >= 0
        if y >= 0
            r >=        (y÷2) + isodd(y) ? (q+true, r-y) : (q, r)
        else
            r >=       -(y÷2) + true     ? (q-true, r+y) : (q, r)
        end
    else
        if y >= 0
            r <= -signed(y÷2) - true     ? (q-true, r+y) : (q, r)
        else
            r <=        (y÷2) - isodd(y) ? (q+true, r-y) : (q, r)
        end
    end
end

function divrem(x, y, ::typeof(RoundFromZero))
    signbit(x) == signbit(y) ? divrem(x, y, RoundUp) : divrem(x, y, RoundDown)
end

# With these rounding modes the remainder can be negative although an argument is unsigned. It is
# given in the signed type of the common width, or it is an error, and it never wraps around.
#
# This is provisional, crutcher/verne#2851. Triage proposed it on 23 October 2025 for
# `rem(x, y::Unsigned, RoundUp)` (JuliaLang/julia#39318): "Return an object of type
# `mod(x, -signed(y))` or error." A comment there of 9 November 2025 says that `RoundNearest`,
# `RoundFromZero` and `divrem` have the same problem. Nothing is decided for them. The help of
# `rem` promises an exact result in the interval for `RoundNearest`, so they are treated alike.
# JuliaLang/julia#62283 is open and would let the remainder wrap around instead. If Julia decides
# so, revert the commit that added this comment. It has everything that belongs to the choice.
#
# A negative quotient of an unsigned `x` still wraps around. Triage wants that documented and not
# changed (JuliaLang/julia#57855). JuliaLang/julia#63557 writes it into the help of `div`: "the
# result has the signedness of `x`". `div(x, y, RoundToZero)` below follows it for a signed `x`.
const _BitIntOrBool = Union{Bool,BitInteger}
_signed_common(x, y) = typeof(signed(zero(promote_typeof(x, y))))
# `-d` or `d` as a signed integer
function _signed_rem(::Type{S}, neg::Bool, d::Unsigned, x, y) where {S<:BitSigned}
    d <= (neg ? unsigned(typemin(S)) : unsigned(typemax(S))) || throw(InexactError(:rem, S, x, y))
    return neg ? -%(d % S) : d % S
end
function rem(x::_BitIntOrBool, y::BitUnsigned, ::typeof(RoundUp))
    m = unsigned(mod(x, y)) % typeof(y)
    return _signed_rem(_signed_common(x, y), true, iszero(m) ? m : y - m, x, y)
end
function rem(x::_BitIntOrBool, y::BitUnsigned, ::typeof(RoundFromZero))
    signbit(x) || return rem(x, y, RoundUp)
    # This one isn't negative. It is `mod`, and may need all bits of `y`.
    m = mod(x, y)
    return sizeof(x) > sizeof(y) ? signed(m) : m
end
divrem(x::_BitIntOrBool, y::BitUnsigned, r::typeof(RoundUp)) = (div(x, y, r), rem(x, y, r))
divrem(x::_BitIntOrBool, y::BitUnsigned, r::typeof(RoundFromZero)) = (div(x, y, r), rem(x, y, r))
# The remainder to the nearest quotient is at most half of `y` and always fits.
function _rem_nearest(x, y, rnd)
    a, b = promote(uabs(x), uabs(y))
    q, m = divrem(a, b)
    h = b - m # compare `m` with `h` and not with half of `b`
    away = m > h || m == h && (rnd === RoundNearest ? isodd(q) :
        rnd === RoundNearestTiesAway || signbit(x) == signbit(y))
    return _signed_rem(_signed_common(x, y), signbit(x) ⊻ away, away ? h : m, x, y)
end
for rnd in (RoundNearest, RoundNearestTiesAway, RoundNearestTiesUp),
    (X, Y) in ((_BitIntOrBool, BitUnsigned), (BitUnsigned, BitSigned))
    @eval divrem(x::$X, y::$Y, r::$(typeof(rnd))) =
        (invoke(divrem, Tuple{Integer,Integer,$(typeof(rnd))}, x, y, r)[1], _rem_nearest(x, y, r))
end

"""
    fldmod(x, y)

The floored quotient and modulus after division. A convenience wrapper for
`divrem(x, y, RoundDown)`. Equivalent to `(fld(x, y), mod(x, y))`.

See also [`fld`](@ref), [`mod`](@ref), [`divrem`](@ref), [`cldmod1`](@ref).
"""
fldmod(x, y) = divrem(x, y, RoundDown)

# We define generic rounding methods for other rounding modes in terms of
# RoundToZero.
function div(x::Signed, y::Unsigned, ::typeof(RoundDown))
    (q, r) = divrem(x, y)
    q - (signbit(x) & (r != 0))
end
function div(x::Unsigned, y::Signed, ::typeof(RoundDown))
    (q, r) = divrem(x, y)
    q - (signbit(y) & (r != 0))
end

function div(x::Signed, y::Unsigned, ::typeof(RoundUp))
    (q, r) = divrem(x, y)
    q + (!signbit(x) & (r != 0))
end
function div(x::Unsigned, y::Signed, ::typeof(RoundUp))
    (q, r) = divrem(x, y)
    q + (!signbit(y) & (r != 0))
end

function div(x::Integer, y::Integer, rnd::Union{typeof(RoundNearest),
                                              typeof(RoundNearestTiesAway),
                                              typeof(RoundNearestTiesUp)})
    divrem(x, y, rnd)[1]
end

function div(x::Integer, y::Integer, ::typeof(RoundFromZero))
    signbit(x) == signbit(y) ? div(x, y, RoundUp) : div(x, y, RoundDown)
end

# For bootstrapping purposes, we define div for integers directly. Provide the
# generic signature also
div(a::T, b::T, ::typeof(RoundToZero)) where {T<:Union{BitSigned, BitUnsigned}} = div(a, b)
# As without a mode, where the quotient has the sign of `x`. Provisional, crutcher/verne#2851
div(x::BitSigned, y::BitUnsigned, ::typeof(RoundToZero)) = div(x, y)
div(a::Bool, b::Bool, r::RoundingMode) = div(a, b)
# Prevent ambiguities
for rm in (RoundUp, RoundDown, RoundToZero, RoundFromZero)
    @eval div(a::Bool, b::Bool, r::$(typeof(rm))) = div(a, b)
end
function div(x::Bool, y::Bool, rnd::Union{typeof(RoundNearest),
                                        typeof(RoundNearestTiesAway),
                                        typeof(RoundNearestTiesUp)})
    div(x, y)
end
fld(a::T, b::T) where {T<:Union{Integer,AbstractFloat}} = div(a, b, RoundDown)
cld(a::T, b::T) where {T<:Union{Integer,AbstractFloat}} = div(a, b, RoundUp)

# These are kept for compatibility with external packages overriding fld / cld.
# In 2.0, packages should extend div(a, b, r) instead, in which case, these can
# be removed.
fld(x::Real, y::Real) = div(promote(x, y)..., RoundDown)
cld(x::Real, y::Real) = div(promote(x, y)..., RoundUp)
fld(x::Signed, y::Unsigned) = div(x, y, RoundDown)
fld(x::Unsigned, y::Signed) = div(x, y, RoundDown)
cld(x::Signed, y::Unsigned) = div(x, y, RoundUp)
cld(x::Unsigned, y::Signed) = div(x, y, RoundUp)
fld(x::T, y::T) where {T<:Real} = throw(MethodError(div, (x, y, RoundDown)))
cld(x::T, y::T) where {T<:Real} = throw(MethodError(div, (x, y, RoundUp)))

# Promotion
function div(x::Real, y::Real, r::RoundingMode)
    typeof(x) === typeof(y) && throw(MethodError(div, (x, y, r)))
    if r === RoundToZero
        # For compat. Remove in 2.0.
        div(promote(x, y)...)
    else
        div(promote(x, y)..., r)
    end
end

# Integers
# fld(x, y) == div(x, y) - ((x >= 0) != (y >= 0) && rem(x, y) != 0 ? 1 : 0)
div(x::T, y::T, ::typeof(RoundDown)) where {T<:Unsigned} = div(x, y)
function div(x::T, y::T, ::typeof(RoundDown)) where T<:Integer
    d = div(x, y, RoundToZero)
    return d - (signbit(x ⊻ y) & (d * y != x))
end
# Granlund & Montgomery (1994), §6: nudge `x` one step toward zero when the signs differ so a
# single truncated division gives the floor. No multiply-back, so a constant `y` lowers to a bare
# multiply-shift. Division errors are checked on the original operands.
function div(x::T, y::T, ::typeof(RoundDown)) where T<:BitSigned
    (iszero(y) | ((x == typemin(T)) & (y == -1))) && throw(DivideError())
    k = 8sizeof(T) - 1
    dsign = y >> k
    nsign = (x | (x +% dsign)) >> k
    return _sdiv_nocheck(x +% (dsign - nsign), y) +% (nsign ⊻ dsign)
end

# cld(x, y) = div(x, y) + ((x > 0) == (y > 0) && rem(x, y) != 0 ? 1 : 0)
function div(x::T, y::T, ::typeof(RoundUp)) where T<:Unsigned
    d = div(x, y, RoundToZero)
    return d + (d * y != x)
end
function div(x::T, y::T, ::typeof(RoundUp)) where T<:Integer
    d = div(x, y, RoundToZero)
    return d + (((x > 0) == (y > 0)) & (d * y != x))
end
# as for `RoundDown`: step `x` toward zero when the signs agree, then round the truncation up
function div(x::T, y::T, ::typeof(RoundUp)) where T<:BitSigned
    (iszero(y) | ((x == typemin(T)) & (y == -1))) && throw(DivideError())
    s = ifelse(y < 0, -(x < 0) % T, (x > 0) % T)
    return _sdiv_nocheck(x -% s, y) +% (s != 0)
end
# caller has excluded `y == 0` and `typemin(T) ÷ -1`
_sdiv_nocheck(x::T, y::T) where {T<:BitSigned} =
    Core.sizeof(Int) == 4 && T === Int128 ? div(x, y) : sdiv_int(x, y)

# Floats
# NB. If eps(x/y) > 1, x/y rounds to an unsafe integer which can't be floored
# or ceiled if it needs to since x/y ± 1 is not representable.
# @see https://github.com/JuliaLang/julia/issues/49450#issuecomment-3694946121
div(x::T, y::T, r::RoundingMode) where {T<:AbstractFloat} = round(x / y - rem(x, y, r) / y)

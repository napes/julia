# This file is a part of Julia. License is MIT: https://julialang.org/license

using Random

is_effect_free(args...) = Core.Compiler.is_effect_free(Base.infer_effects(args...))

⟷(a::T, b::T) where T <: Union{Int8, UInt8, Int16, UInt16, Int32, UInt32, Int64, UInt64, Int128, UInt128} = a === b
⟷(a::T, b::T) where T <: BigInt = a == b

@testset "gcd/lcm" begin
    # The termination assertion belongs to the helper, even for zero and typemin.
    @test_throws OverflowError Base._gcd(Int8(0), typemin(Int8))
    @test Base._gcd(Int64(1), Int64(0)) === Int64(1)
    @test Base._gcd(UInt8(7), UInt8(0)) === UInt8(7)
    @test Base._gcd(typemin(Int8), Int8(1)) === Int8(1)
    # All Integer data types take different code paths -- test all
    for T in (Int8, UInt8, Int16, UInt16, Int32, UInt32, Int64, UInt64, Int128, UInt128, BigInt)
        @test gcd(T(3)) ⟷ T(3)
        @test gcd(T(3), T(5)) ⟷ T(1)
        @test gcd(T(3), T(15)) ⟷ T(3)
        @test gcd(T(0), T(15)) ⟷ T(15)
        @test gcd(T(15), T(0)) ⟷ T(15)
        if T <: Signed
            @test gcd(T(-12)) ⟷ T(12)
            @test gcd(T(0), T(-15)) ⟷ T(15)
            @test gcd(T(-15), T(0)) ⟷ T(15)
            @test gcd(T(3), T(-15)) ⟷ T(3)
            @test gcd(T(-3), T(-15)) ⟷ T(3)
        end
        @test gcd(T(0), T(0)) ⟷ T(0)

        @test gcd(T(2), T(4), T(6)) ⟷ T(2)
        if T <: Signed
            @test gcd(T(2), T(4), T(-6)) ⟷ T(2)
            @test gcd(T(2), T(-4), T(-6)) ⟷ T(2)
            @test gcd(T(-2), T(4), T(-6)) ⟷ T(2)
            @test gcd(T(-2), T(-4), T(-6)) ⟷ T(2)
        end

        if T != BigInt
            @test gcd(typemax(T), T(1)) === T(1)
            @test gcd(T(1), typemax(T)) === T(1)
            @test gcd(typemax(T), T(0)) === typemax(T)
            @test gcd(T(0), typemax(T)) === typemax(T)
            @test gcd(typemax(T), typemax(T)) === typemax(T)
            @test gcd(typemax(T), typemax(T)-T(1)) === T(1)     # gcd(n, n-1) = 1. n and n-1 are always coprime.
        end

        if T <: Signed && T != BigInt
            @test gcd(-typemax(T), T(1)) === T(1)
            @test gcd(T(1), -typemax(T)) === T(1)
            @test gcd(-typemax(T), T(0)) === typemax(T)
            @test gcd(T(0), -typemax(T)) === typemax(T)
            @test gcd(-typemax(T), -typemax(T)) === typemax(T)
            @test gcd(typemax(T), -typemax(T)) === typemax(T)
            @test gcd(-typemax(T), typemax(T)) === typemax(T)

            @test gcd(typemin(T), T(1)) === T(1)
            @test gcd(T(1), typemin(T)) === T(1)
            @test gcd(typemin(T), typemin(T)+T(1)) === T(1) # gcd(n, n+1) = 1. n and n+1 are always coprime.
            @test_throws OverflowError gcd(typemin(T), typemin(T))
            @test_throws OverflowError gcd(typemin(T), T(0))
            @test_throws OverflowError gcd(T(0), typemin(T))
        elseif T != BigInt
            negtmax = one(T)
            # For Unsigned Integer types, -typemax(T) == 1.
            @test gcd(negtmax, T(1)) === T(1)
            @test gcd(T(1), negtmax) === T(1)
            @test gcd(negtmax, T(0)) === T(1)
            @test gcd(T(0), negtmax) === T(1)
            @test gcd(negtmax, negtmax) === T(1)
            @test gcd(negtmax, typemax(T)) === T(1)
            @test gcd(typemax(T), negtmax) === T(1)

            # For Unsigned Integer types, typemin(T) == 0.
            @test gcd(typemin(T), T(1)) === T(1)
            @test gcd(T(1), typemin(T)) === T(1)
            @test gcd(typemin(T), typemin(T)+T(1)) === T(1) # gcd(n, n+1) = 1. n and n+1 are always coprime.
            @test gcd(typemin(T), typemin(T)) === T(0)
            @test gcd(typemin(T), T(0)) === T(0)
            @test gcd(T(0), typemin(T)) === T(0)
        end

        @test lcm(T(0)) ⟷ T(0)
        @test lcm(T(2)) ⟷ T(2)
        @test lcm(T(2), T(3)) ⟷ T(6)
        @test lcm(T(3), T(2)) ⟷ T(6)
        @test lcm(T(4), T(6)) ⟷ T(12)
        @test lcm(T(6), T(4)) ⟷ T(12)
        @test lcm(T(3), T(0)) ⟷ T(0)
        @test lcm(T(0), T(3)) ⟷ T(0)
        @test lcm(T(0), T(0)) ⟷ T(0)
        if T <: Signed
            @test lcm(T(-12)) ⟷ T(12)
            @test lcm(T(0), T(-4)) ⟷ T(0)
            @test lcm(T(-4), T(0)) ⟷ T(0)
            @test lcm(T(4), T(-6)) ⟷ T(12)
            @test lcm(T(-4), T(-6)) ⟷ T(12)
        end

        @test lcm(T(2), T(4), T(6)) ⟷ T(12)
        @test lcm(T(2), T(4), T(0)) ⟷ T(0)
        if T <: Signed
            @test lcm(T(2), T(4), T(-6)) ⟷ T(12)
            @test lcm(T(2), T(-4), T(-6)) ⟷ T(12)
            @test lcm(T(-2), T(-4), T(-6)) ⟷ T(12)
            @test lcm(T(-2), T(0), T(-6)) ⟷ T(0)
        end

        if T != BigInt
            @test lcm(typemax(T), T(1)) === typemax(T)
            @test lcm(T(1), typemax(T)) === typemax(T)
            @test lcm(typemax(T), T(0)) === T(0)
            @test lcm(T(0), typemax(T)) === T(0)
            @test lcm(typemax(T), typemax(T)) === typemax(T)
            @test_throws OverflowError lcm(typemax(T), typemax(T)-T(1)) # lcm(n, n-1) = n*(n-1). Since n and n-1 are always coprime.
            @test_throws OverflowError lcm(typemax(T), T(2))

            let x = isqrt(typemax(T))+T(1) # smallest number x such that x^2 > typemax(T)
                @test lcm(x, x) === x
                @test_throws OverflowError lcm(x, x+T(1))   # lcm(n, n+1) = n*(n+1). Since n and n+1 are always coprime.
            end

            if T <: Signed
                @test lcm(-typemax(T), T(1)) === typemax(T)
                @test lcm(T(1), -typemax(T)) === typemax(T)
                @test lcm(-typemax(T), T(0)) === T(0)
                @test lcm(T(0), -typemax(T)) === T(0)
                @test lcm(-typemax(T), -typemax(T)) === typemax(T)
                @test lcm(typemax(T), -typemax(T)) === typemax(T)
                @test lcm(-typemax(T), typemax(T)) === typemax(T)

                @test_throws OverflowError lcm(typemin(T), T(1))
                @test_throws OverflowError lcm(T(1), typemin(T))
                @test lcm(typemin(T), T(0)) === T(0)
                @test lcm(T(0), typemin(T)) === T(0)
                @test_throws OverflowError lcm(typemin(T), typemin(T)+T(1)) # lcm(n, n+1) = n*(n+1).
                @test_throws OverflowError lcm(typemin(T), typemin(T))
            else
                negtmax = one(T)
                # For Unsigned Integer types, -typemax(T) == 1.
                @test lcm(negtmax, T(1)) === T(1)
                @test lcm(T(1), negtmax) === T(1)
                @test lcm(negtmax, T(0)) === T(0)
                @test lcm(T(0), negtmax) === T(0)
                @test lcm(negtmax, negtmax) === T(1)
                @test lcm(negtmax, typemax(T)) === typemax(T)
                @test lcm(typemax(T), negtmax) === typemax(T)

                # For Unsigned Integer types, typemin(T) == 0.
                @test lcm(typemin(T), T(1)) === lcm(T(0), T(1)) === T(0)
                @test lcm(T(1), typemin(T)) === T(0)
                @test lcm(typemin(T), T(0)) === T(0)
                @test lcm(T(0), typemin(T)) === T(0)
                @test lcm(typemin(T), typemin(T)) === T(0)
                @test lcm(typemin(T), typemin(T)+T(1)) === T(0)
            end
        end
    end
    @test lcm(0x5, 3) == 15
    @test gcd(0xf, 20) == 5
    @test gcd(UInt32(6), Int8(-50)) == 2
    @test gcd(typemax(UInt), -16) == 1
    @test gcd(typemax(UInt), BigInt(1236189723689716298376189726398761298361892)) == 1

    # one signed and one unsigned argument, which is not narrower: |typemin| fits into the result
    for (S, U) in ((Int8, UInt8), (Int8, UInt16), (Int32, UInt32), (Int64, UInt64), (Int64, UInt128), (Int128, UInt128))
        m, n = typemin(S), U(typemax(S)) + U(1)
        for (x, y) in ((m, U(12)), (U(12), m))
            @test gcd(x, y) === U(4)
        end
        for (x, y) in ((m, U(4)), (U(4), m), (m, n), (n, m))
            @test lcm(x, y) === n
        end
        @test gcd(m, U(0)) === gcd(U(0), m) === n
        @test lcm(m, U(0)) === lcm(U(0), m) === U(0)
        for y in (U(0), U(3), U(12), n, typemax(U))
            d, u, v = gcdx(m, y)
            @test d === gcd(m, y)
            @test u * (m % U) + v * y == d # modulo 2^k
            @test gcdx(y, m) === (d, v, u)
        end
    end

    @testset "effects" begin
        @test is_effect_free(gcd, Tuple{Int,Int})
        @test is_effect_free(lcm, Tuple{Int,Int})
        for f in (gcd, lcm)
            @test Core.Compiler.is_foldable(Base.infer_effects(f, (Int16,Int8,Int8)))
        end
    end
end

@testset "gcd may shrink after the signed minimum" begin
    for T in (Int8, Int16, Int32, Int64, Int128)
        m, z, u = typemin(T), zero(T), one(T)
        for xs in ((u,m,z), (m,z,u), (z,m,u), (m,m,T(6)), (m,m,z,z,T(4)))
            expected = T(foldl(gcd, big.(xs)))
            @test gcd(xs...) === expected
            @test gcd(collect(xs)) === expected
        end
        @test gcd(T[m, T(2)]) === T(2)
        @test_throws OverflowError gcd(m,z,m)
        @test_throws OverflowError gcd(T[m,z,m])
    end
    @test gcd(Int16(1), typemin(Int8), Int8(0)) === Int16(1)
    @test gcd(UInt8(0), typemin(Int8), Int8(0)) === UInt8(128)
end

@testset "a zero anywhere makes the lcm zero" begin
    for T in Base.BitInteger_types
        m, z, u = typemax(T), zero(T), one(T)
        for xs in ((z,m,T(2)), (m,T(2),z), (m,T(2),u,z), (z,typemin(T),u), (u,typemin(T),z))
            @test lcm(xs...) === z
            @test lcm(collect(xs)) === z
        end
        @test_throws OverflowError lcm(m,T(2),u)
        @test_throws OverflowError lcm(T[m,T(2),u])
    end
    @test lcm(Int16(1), Int8(126), Int8(127)) === Int16(16002)
    @test lcm(UInt8(1), typemin(Int8), Int8(1)) === UInt8(128)
end

# The gcd is already one. A separate width scan would read a second element.
struct TailInteger <: Integer end
Base.zero(::Type{Union{TailInteger,BigInt}}) = 0
struct ShortGCD <: AbstractVector{Union{TailInteger,BigInt}}
    reads::Vector{Int}
end
Base.size(::ShortGCD) = (2,)
function Base.iterate(xs::ShortGCD, i::Int=1)
    push!(xs.reads, i)
    return i == 1 ? (big(1), 2) : i == 2 ? (TailInteger(), 3) : nothing
end
let xs = ShortGCD(Int[])
    @test gcd(xs) == 1
    @test xs.reads == [1]
end

struct ReductionPair{T} <: AbstractVector{T}
    a::T
    b::T
end
Base.size(::ReductionPair) = (2,)
Base.reduce(::typeof(lcm), xs::ReductionPair) = lcm(xs.a, xs.b)
Base.reduce(::typeof(gcd), xs::ReductionPair; init) = gcd(init, gcd(xs.a, xs.b))
@test lcm(ReductionPair{Integer}(4, 6)) == 12
@test lcm(ReductionPair(4, 6)) == 12
@test lcm(ReductionPair(2//3, 4//5)) == 4//1
@test gcd(ReductionPair(2//3, 4//5)) == 2//15

@testset "gcd/lcm for arrays" begin
    for T in (Bool, BigInt, Int8)
        for args in ((one(T), typemin(Int8), typemin(Int8)), (zero(T), Int8(127), Int8(2)))
            f = isone(first(args)) ? gcd : lcm
            @test f(args...) == f(Integer[args...]) == first(args)
        end
    end
    for f in (gcd, lcm), T in (Integer, Signed)
        @test f(T[big(-2)]) == f(big(-2)) == 2
    end
    @test gcd(Integer[typemin(Int8)]) === 128
    @test gcd(Signed[typemin(Int8), Int8(0)]) === 128
    @test gcd(Integer[typemin(Int),1]) == 1
    @test gcd(Integer[1:1024...]) === 1
    @test gcd(Integer[6, 10, 3, big(4)]) === 1 # stop before promoting to BigInt
    @test gcd(Integer[typemin(Int), false, Int8(6)]) === 2
    @test gcd(Integer[typemin(Int), big(0)]) == -big(typemin(Int))
    @test gcd(Union{Int8,BigInt}[Int8(2), big(4)]) == 2
    @test_throws OverflowError gcd(Integer[typemin(Int), 0])
    @test lcm(Integer[typemax(Int),2,0]) == 0
    for T in (Int8, UInt8, Int16, UInt16, Int32, UInt32, Int64, UInt64, Int128, UInt128, BigInt)
        @test gcd(T[]) ⟷ T(0)
        @test gcd(T[3, 5]) ⟷ T(1)
        @test gcd(T[3, 15]) ⟷ T(3)
        @test gcd(T[0, 15]) ⟷ T(15)
        if T <: Signed
            @test gcd(T[-12]) ⟷ T(12)
            @test gcd(T[3,-15]) ⟷ T(3)
            @test gcd(T[-3,-15]) ⟷ T(3)
        end
        @test gcd(T[0, 0]) ⟷ T(0)

        @test gcd(T[2, 4, 6]) ⟷ T(2)
        @test gcd(T[2, 4, 3, 5]) ⟷ T(1)

        @test lcm(T[]) ⟷ T(1)
        @test lcm(T[2, 3]) ⟷ T(6)
        @test lcm(T[4, 6]) ⟷ T(12)
        @test lcm(T[3, 0]) ⟷ T(0)
        @test lcm(T[0, 0]) ⟷ T(0)
        if T <: Signed
            @test lcm(T[-2]) ⟷ T(2)
            @test lcm(T[4, -6]) ⟷ T(12)
            @test lcm(T[-4, -6]) ⟷ T(12)
            T <: Base.BitSigned && @test_throws OverflowError lcm(T[typemin(T)])
        end

        @test lcm(T[2, 4, 6]) ⟷ T(12)
    end

    # Issue #55379
    @test lcm([1//2; 1//2]) === lcm([1//2, 1//2]) === lcm(1//2, 1//2) === 1//2
    @test gcd(Int[]) === 0
    @test lcm(Int[]) === 1
    @test gcd(Rational{Int}[]) === 0//1
    @test_throws ArgumentError("lcm has no identity for Rational{$Int}") lcm(Rational{Int}[])
end

⟷(a::Tuple{T, T, T}, b::Tuple{T, T, T}) where T <: Union{Int8, UInt8, Int16, UInt16, Int32, UInt32, Int64, UInt64, Int128, UInt128} = a === b
⟷(a::Tuple{T, T, T}, b::Tuple{T, T, T}) where T <: BigInt = a == b
@testset "gcd of a union with BigInt keeps the type of its elements" begin
    a = Union{Int,BigInt}[1, big(6)]
    @test gcd(a) === gcd(view(a, :)) === 1
    @test gcd(Union{Int,BigInt}[]) === 0
    @test gcd(Union{Int,BigInt}[4, 6]) === 2
    @test gcd(Union{Int,BigInt}[4, big(6)])::BigInt == 2
    @test gcd(Union{Int,BigInt}[typemin(Int)])::BigInt == big(2)^(Sys.WORD_SIZE - 1)
    @test gcd(Union{Int8,BigInt}[Int8(4), big(6)])::BigInt == 2
end

@testset "gcdx" begin
    for a in (Int8(-2), 0x02)
        d, u, v, w = gcdx(a//one(a), 0x03//0x01, Int16(87)//Int16(1))
        @test Int(a)*Int(u) + 3Int(v) + 87Int(w) == d == 1
    end
    for c in (Int16(87), UInt16(87), big(87))
        d, u, v, w = gcdx(0x02, 0x03, c)
        total = 2Int(u) + 3Int(v) + Int(c)*Int(w)
        @test (d isa Unsigned ? total % typeof(d) : total) == d == 1
    end
    for T in (Int8, Int16, Int32, Int64, Int128, BigInt)
        @test gcdx(T(5), T(12)) ⟷ (T(1), T(5), T(-2))
        @test gcdx(T(5), T(-12)) ⟷ (T(1), T(5), T(2))
        @test gcdx(T(-5), T(12)) ⟷ (T(1), T(-5), T(-2))
        @test gcdx(T(-5), T(-12)) ⟷ (T(1), T(-5), T(2))
        @test gcdx(T(-25), T(-4)) ⟷ (T(1), T(-1), T(6))
        @test gcdx(T(0), T(0)) ⟷ (T(0), T(0), T(0))
        @test gcdx(T(8), T(0)) ⟷ (T(8), T(1), T(0))
        @test gcdx(T(0), T(-8)) ⟷ (T(8), T(0), T(-1))
    end
    x, y = Int8(-12), UInt(100)
    d, u, v = gcdx(x, y)
    @test x*u + y*v == d

    for T in (Int8, Int16, Int32, Int64, Int128)
        @test_throws DomainError gcdx(typemin(T), typemin(T))
        @test_throws DomainError gcdx(typemin(T), T(0))
        @test_throws DomainError gcdx(T(0), typemin(T))
        d, u, v = gcdx(typemin(T), T(-1))
        @test d == T(1)
        @test typemin(T) * u + T(-1) * v == T(1)
        @test gcdx(T(-1), typemin(T)) == (d, v, u)
        d, u, v = gcdx(typemin(T), T(1))
        @test d == T(1)
        @test typemin(T) * u + T(1) * v == T(1)
        @test gcdx(T(1), typemin(T)) == (d, v, u)
    end
end

# issue #58025
@testset "Mixed signed/unsigned types" begin
    cases = [ # adapted from https://github.com/JuliaLang/julia/pull/59487#issuecomment-3258209203
        (UInt16(100), Int8(-101)),
        (Int8(-50), UInt16(75)),
        (UInt32(12), Int16(-18)),
        (Int64(-24), UInt8(36)),
        (UInt8(15), Int16(-25)),
        (Int32(-42), UInt64(56)),
        (UInt128(1000), Int32(-1500)),
        (UInt64(0), Int32(-5)),
        (Int16(-7), UInt8(0)),
        (Int8(-14), UInt8(13)),
    ]
    for (a, b) in cases
        g1 = gcd(a, b)
        g2, s, t = gcdx(a, b)
        @test g1 === g2
        @test s*a + t*b == g2
        @test g2 >= 0
        @test lcm(a, b) === convert(typeof(g1), lcm(widen(a), widen(b)))
    end

    @test gcdx(Int16(-32768), Int8(-128)) === (Int16(128), Int16(0), Int16(-1))
    @test gcdx(Int8(-128), UInt16(256)) === (0x0080, 0xffff, 0x0000)

    # The divisor of the first two has no signed value, but that of all has one
    @test gcdx(typemin(Int), 0, 1) === (1, 0, 0, 1)
    @test gcdx(Int8(-128), Int8(0), Int8(0), Int8(3)) === (Int8(1), Int8(1), Int8(0), Int8(0), Int8(43))
    @test gcdx(typemin(Int), 0, big(3)) == (1, 1, 0, 3074457345618258603) || Int === Int32
    @testset "gcdx of typemin and zeros in $T" for T in (Int8, Int16, Int32, Int64, Int128)
        for a in (typemin(T), T(0)), b in (typemin(T), T(0)), c in (typemin(T), T(-3), T(0), T(1), T(12), typemax(T)), cs in ((), (T(6),), (T(0),))
            args = (a, b, c, cs...)
            if gcd(big.(args)...) > typemax(T)
                @test_throws DomainError gcdx(args...)
            else
                d, us... = gcdx(args...)
                @test d === gcd(args...)
                @test sum(big.(us) .* args) == d
            end
        end
    end
    @test gcd(Int8(-128), UInt16(256)) === 0x0080
end

struct MagnitudeOnly <: Signed
    n::Int
end
Base.promote_rule(::Type{MagnitudeOnly}, ::Type{UInt}) = UInt
Base.convert(::Type{UInt}, x::MagnitudeOnly) = UInt(x.n)
Base.abs(x::MagnitudeOnly) = MagnitudeOnly(abs(x.n))
@test lcm(UInt(6), MagnitudeOnly(-4)) === UInt(12)

struct LeadingInteger <: Integer
    n::Int
end
Base.gcd(a::LeadingInteger, b::Real, c::Real...) = gcd(a.n, b, c...)
Base.lcm(a::LeadingInteger, b::Real, c::Real...) = lcm(a.n, b, c...)
@test gcd(LeadingInteger(6), 9, 12) == 3
@test lcm(LeadingInteger(6), 9, 12) == 36

mutable struct PairInteger <: Integer
    n::Int
end
Base.promote_rule(::Type{PairInteger}, ::Type{Int}) = Int
Base.convert(::Type{Int}, x::PairInteger) = x.n
@test gcd(big(24), PairInteger(8), 6) == 2
@test lcm(big(24), PairInteger(8), 6) == 24

@testset "gcd/lcm/gcdx for custom types" begin
    struct MyRational <: Real
        val::Rational{Int}
    end
    Base.promote_rule(::Type{MyRational}, T::Type{<:Real}) = promote_type(Rational{Int}, T)
    (T::Type{<:Real})(x::MyRational) = T(x.val)

    @test gcd(MyRational(2//3), 3) == gcd(2//3, 3) == gcd(Real[MyRational(2//3), 3])
    @test lcm(MyRational(2//3), 3) == lcm(2//3, 3) == lcm(Real[MyRational(2//3), 3])
    @test gcdx(MyRational(2//3), 3) == gcdx(2//3, 3)

    # test error path
    struct MyOtherRational <: Real
        val::Rational{Int}
    end
    @test_throws MethodError gcd(MyOtherRational(2//3), MyOtherRational(3//4))
    @test_throws MethodError lcm(MyOtherRational(2//3), MyOtherRational(3//4))
    @test_throws MethodError gcdx(MyOtherRational(2//3), MyOtherRational(3//4))
end

@testset "invmod(n, m)" begin
    @test invmod(6, 31) === 26
    @test invmod(-1, 3) === 2
    @test invmod(1, -3) === -2
    @test invmod(-1, -3) === -1
    @test invmod(0x2, 0x3) === 0x2
    @test invmod(2, 0x3) === UInt(2)
    @test invmod(0x8, -3) === -1
    @test_throws DomainError invmod(0, 3)

    # For issue 29971
    @test invmod(UInt8(1), typemax(UInt8))  === 0x01
    @test invmod(UInt16(1), typemax(UInt16)) === 0x0001
    @test invmod(UInt32(1), typemax(UInt32)) === 0x0000_0001
    @test invmod(UInt64(1), typemax(UInt64)) === 0x0000_0000_0000_0001

    for T in (UInt8, UInt16, UInt32, UInt64, UInt128, Int8, Int16, Int32, Int64, Int128, BigInt)
        @test invmod(T(3), T(124))::T == 83
    end

    for T in (Int8, Int16, Int32, Int64, Int128)
        @test invmod(T(3), unsigned(T)(124)) == 83
    end

    # Verify issue described in PR 58010 is fixed
    @test invmod(UInt8(3), UInt16(50000)) === 0x411b

    @test invmod(0x00000001, Int8(-128)) === Int32(-127)
    @test invmod(0xffffffff, Int8(-38)) === Int32(-15)
    @test invmod(Int8(-1), 0xffffffff) === 0xfffffffe
    @test invmod(Int32(-1), typemin(Int64)) === Int64(-1)
    @test invmod(0x3e81, Int16(-5716)) === Int16(-2407)

    for T in (Int8, UInt8)
        for x in typemin(T):typemax(T)
            for m in typemin(T):typemax(T)
                if !(
                    iszero(m) ||
                    iszero(mod(x, m)) && !isone(abs(m)) ||
                    !isone(gcd(x, m))
                )
                    y = invmod(x, m)
                    @test mod(widemul(y, x), m) == mod(1, m)
                    @test div(y, m) == 0
                else
                    @test_throws DomainError invmod(x, m)
                end
            end
        end
    end
end

@testset "invmod(n)" begin
    for T in (Int8,UInt8,Int16,UInt16,Int32,UInt32,Int64,UInt64,Int128,UInt128)
        if sizeof(T) ≤ 2
            # test full domain for small types
            for a = typemin(T)+true:T(2):typemax(T)
                b = invmod(a)
                @test a * b == 1
            end
        else
            # test random sample for large types
            for _ = 1:2^12
                a = rand(T) | true
                b = invmod(a)
                @test a * b == 1
            end
        end
    end
end

@testset "invmod(n, T)" begin
    for S in (Int8,UInt8,Int16,UInt16,Int32,UInt32,Int64,UInt64,Int128,UInt128),
        T in (Int8,UInt8,Int16,UInt16,Int32,UInt32,Int64,UInt64,Int128,UInt128)
        for _ = 1:2^8
            a = rand(S) | true
            b = invmod(a, T)
            @test (a * b) % T == 1
            @test (a % T) * b == 1
        end
    end
    # `Type{Union{}}` dispatches to its own method, which throws, instead of matching `Type{T}` methods
    for n in (3, big(3))
        @test_throws MethodError(invmod, (n, Union{})) invmod(n, Union{})
        @test which(invmod, (typeof(n), Type{Union{}})).sig == Tuple{typeof(invmod), Any, Type{Union{}}, Vararg}
    end
end

@testset "powermod" begin
    @test powermod(2, 3, 5) == 3
    @test powermod(2, 3, -5) == -2

    @test powermod(2, 0, 5) == 1
    @test powermod(2, 0, -5) == -4

    @test powermod(2, -1, 5) == 3
    @test powermod(2, -2, 5) == 4
    @test powermod(2, -1, -5) == -2
    @test powermod(2, -2, -5) == -1

    @test powermod(2, typemin(Int128), 5) == 1
    @test powermod(2, typemin(Int128), -5) == -4

    @test powermod(2, big(3), 5) == 3
    @test powermod(2, big(3), -5) == -2
    @inferred  powermod(2, -2, -5)
    @inferred  powermod(big(2), -2, UInt(5))

    @test powermod(-3, 0x80, 7) === 2
    @test powermod(0x03, 0x80, 0x07) === 0x02

    @test powermod(511, 1, 0x00000021) === 0x00000010
    @test powermod(Int8(-1), 0xff, Int8(33)) === Int8(32)
    @test powermod(0, 10, -5) === 0
end

struct PowerMask <: Unsigned
    n::UInt
end
PowerMask(x::PowerMask) = x
Base.promote_rule(::Type{PowerMask}, ::Type{Int}) = UInt
Base.convert(::Type{UInt}, x::PowerMask) = x.n
Base.:-(x::PowerMask, y::PowerMask) = x.n - y.n
Base.:(<<)(x::PowerMask, y::Int) = PowerMask(x.n << y)
@test nextpow(2, PowerMask(5)).n == 8

struct PowerTarget <: Real
    n::Int
    calls::Vector{Symbol}
end
Base.:<(n::Int, x::PowerTarget) = (push!(x.calls, :lt); n < x.n)
Base.:<=(n::Int, x::PowerTarget) = (push!(x.calls, :le); n <= x.n)
Base.:<(x::PowerTarget, n::Int) = (push!(x.calls, :revlt); x.n < n)
Base.:<=(x::PowerTarget, n::Int) = (push!(x.calls, :revle); x.n <= n)
Base.log(a::Int, x::PowerTarget) = log(a, x.n)
let x = PowerTarget(7, Symbol[])
    @test nextpow(3, x) == 9
    @test x.calls == [:revle, :revle, :lt, :revle, :revle]
    empty!(x.calls)
    @test prevpow(3, x) == 3
    @test x.calls == [:revlt, :lt, :le, :le]
end

@testset "nextpow/prevpow" begin
    @test nextpow(2, true) === prevpow(2, true) === true
    fs = (prevpow, nextpow)
    types = (Int8, BigInt, BigFloat)
    for f ∈ fs, P ∈ types, R ∈ types, p ∈ 1:20, r ∈ 2:5
        q = P(p)
        n = R(r)
        @test f(r, p) == f(n, q)
    end

    @test nextpow(2, 3) == 4
    @test nextpow(2, 4) == 4
    @test nextpow(2, 7) == 8
    @test_throws DomainError nextpow(0, 3)
    @test_throws DomainError nextpow(3, 0)

    @test prevpow(2, 3) == 2
    @test prevpow(2, 4) == 4
    @test prevpow(2, 5) == 4
    @test prevpow(Int64(8), typemax(Int64)) === Int64(8)^20
    for a in (UInt128(1) << 64) .+ UInt128[0, 1, 4096]
        @test prevpow(a, typemax(UInt128)) === a
    end
    @test prevpow(Int64(10), Int64(1234567890123456789)) === Int64(1000000000000000000)
    @test prevpow(10, 101.0) === 100
    @test prevpow(10.0, 101) === 100.0
    @test_throws DomainError prevpow(0, 3)
    @test_throws DomainError prevpow(3, 0)

    # "argument is beyond the range of type of the base"
    @test_throws DomainError prevpow(Int8(3), 243)
    @test_throws DomainError nextpow(Int8(3), 243)

    # "result is beyond the range of type of the base"
    @test_throws OverflowError nextpow(Int8(3), 82)
    @test_throws OverflowError nextpow(Int8(7), Int8(127))
    @test_throws OverflowError nextpow(Int8(17), 18)
    @test nextpow(Int8(17), big(18)) == big(289)
    @test_throws OverflowError nextpow(Int32(10), Int32(1000000001))
    @test_throws OverflowError nextpow(Int64(7), Int64(7)^22 + 1)
    for T in (Int8, UInt8, Int64, UInt64), a in T(3):T(20)
        p = a # the greatest power of `a` in `T`
        while p <= div(typemax(T), a)
            p *= a
        end
        @test nextpow(a, p) === p
        @test_throws OverflowError nextpow(a, p + one(T))
        @test_throws OverflowError nextpow(a, typemax(T))
    end

    # "result is beyond the range of the type of the argument"
    @test nextpow(2, Int8(64)) === Int8(64)
    @test nextpow(2, 0x80) === 0x80
    @test nextpow(2, big(2)^64 + 1) == big(2)^65
    @test_throws OverflowError nextpow(2, Int8(65))
    @test_throws OverflowError nextpow(2, 0x81)
    @test_throws OverflowError nextpow(2, 2^(Sys.WORD_SIZE - 2) + 1)
    @test_throws OverflowError nextpow(2, typemax(UInt))
end

@testset "ndigits/ndigits0z" begin
    @testset "issue #8266" begin
        @test ndigits(-15, base=10) == 2
        @test ndigits(-15, base=-10) == 2
        @test ndigits(-1, base=10) == 1
        @test ndigits(-1, base=-10) == 2
        @test ndigits(2, base=10) == 1
        @test ndigits(2, base=-10) == 1
        @test ndigits(10, base=10) == 2
        @test ndigits(10, base=-10) == 3
        @test ndigits(17, base=10) == 2
        @test ndigits(17, base=-10) == 3
        @test ndigits(unsigned(17), base=-10) == 3

        @test ndigits(146, base=-3) == 5
    end
    @testset "ndigits with base power of 2" begin
        @test ndigits(17, base = 2) == 5
        @test ndigits(123, base = 4) == 4
        @test ndigits(64, base = 8) == 3
        @test ndigits(8436, base = 16) == 4
        @test ndigits(159753, base = 32) == 4
        @test ndigits(3578951, base = 64) == 4
    end
    let (n, b) = rand(Int, 2)
        -1 <= b <= 1 && (b = 2) # invalid bases
        @test ndigits(n) == ndigits(big(n)) == ndigits(n, base=10)
        @test ndigits(n, base=b) == ndigits(big(n), base=b)
    end

    for b in -1:1
        @test_throws DomainError ndigits(rand(Int), base=b)
    end
    @test ndigits(Int8(5)) == ndigits(5)

    # issue #19367
    @test ndigits(Int128(2)^64, base=256) == 9

    # test unsigned bases
    @test ndigits(9, base=0x2) == 4
    @test ndigits(0x9, base=0x2) == 4

    # ndigits is defined for Bool
    @test iszero([Base.ndigits0z(false, b) for b in [-20:-2;2:20]])
    @test all(n -> n == 1, Base.ndigits0z(true, b) for b in [-20:-2;2:20])
    @test all(n -> n == 1, ndigits(x, base=b) for b in [-20:-2;2:20] for x in [true, false])

    # issue #29148
    @test ndigits(typemax(UInt64), base=-2) == ndigits(big(typemax(UInt64)), base=-2)
    for T in Base.BitInteger_types
        n = rand(T)
        b = -rand(2:100)
        @test ndigits(n, base=b) == ndigits(big(n), base=b)
    end

end

primitive type BitString128 128 end

@testset "bin/oct/dec/hex/bits" begin
    @test string(UInt32('3'), base = 2) == "110011"
    @test string(UInt32('3'), pad = 7, base = 2) == "0110011"
    @test string(3, base = 2) == "11"
    @test string(3, pad = 2, base = 2) == "11"
    @test string(3, pad = Int32(2), base = Int32(2)) == "11"
    @test string(3, pad = typemin(Int128) + 3, base = 0x2) == "11"
    @test string(3, pad = 3, base = 2) == "011"
    @test string(-3, base = 2) == "-11"
    @test string(-3, pad = 3, base = 2) == "-011"

    @test string(9, base = 8) == "11"
    @test string(-9, base = 8) == "-11"
    @test string(-9, base = 8, pad = 5) == "-00011"
    @test string(-9, base = 8, pad = Int32(5)) == "-00011"

    @test string(121, base = 10) == "121"
    @test string(121, base = 10, pad = 5) == "00121"
    @test string(121, base = 10, pad = 5) == "00121"

    @test string(12, base = 16) == "c"
    @test string(-12, pad = 3, base = 16) == "-00c"
    @test string(-12, pad = Int32(3), base = Int32(16)) == "-00c"

    @test string(5, pad = 7, base = 2) == "0000101"

    @test bitstring(Int16(3)) == "0000000000000011"
    @test bitstring('3') == "00110011000000000000000000000000"
    @test bitstring(1035) == (Int == Int32 ? "00000000000000000000010000001011" :
        "0000000000000000000000000000000000000000000000000000010000001011")
    @test bitstring(Int128(3)) == "00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000011"
    @test bitstring(reinterpret(BitString128, Int128(3))) == "00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000011"
    primitive type BitString6 <: Unsigned 6 end
    bit6(x::UInt64) = Core.Intrinsics.trunc_int(BitString6, x)
    @test bitstring(bit6(UInt64(0x11))) == "010001"
    primitive type BitString63 <: Unsigned 63 end
    bit63(x::UInt64) = Core.Intrinsics.trunc_int(BitString63, x)
    @test bitstring(bit63(0x7fff_ffff_ffff_ffff)) == repeat("1", 63)
    @test bitstring(bit63(0x4000_0000_0000_0001)) == "1" * repeat("0", 61) * "1"
end

# A primitive type whose logical width is not a multiple of 8 occupies more
# bytes than it uses, so the digit counts must come from the width, not from
# `sizeof`. These types carry just the methods `bin`, `oct` and `hex` call.
for nbits in (4, 6, 12, 21, 24, 63)
    T = Symbol(:OddUInt, nbits)
    # `% UInt8` widens the types narrower than a byte and truncates the rest
    to_u8 = nbits < 8 ? :(Core.Intrinsics.zext_int(UInt8, x)) :
                        :(Core.Intrinsics.trunc_int(UInt8, x))
    @eval begin
        primitive type $T <: Unsigned $nbits end
        $T(x::UInt64) = Core.Intrinsics.trunc_int($T, x)
        Base.UInt64(x::$T) = Core.Intrinsics.zext_int(UInt64, x)
        Base.rem(x::$T, ::Type{UInt8}) = $to_u8
        Base.leading_zeros(x::$T) =
            Int(Core.Intrinsics.zext_int(UInt64, Core.Intrinsics.ctlz_int(x)))
        Base.top_set_bit(x::$T) = $nbits - leading_zeros(x)
        Base.:(>>)(x::$T, k::UInt) = Core.Intrinsics.lshr_int(x, k)
    end
end

@testset "bin/oct/hex for primitive types of $nbits bits" for nbits in (4, 6, 12, 21, 24, 63)
    T = getfield(@__MODULE__, Symbol(:OddUInt, nbits))
    for v in UInt64[0, 1, 7, 8, 1000, 0x1234, UInt64(1) << (nbits - 1), (UInt64(1) << nbits) - 1]
        v < UInt64(1) << nbits || continue
        x = T(v)
        @test UInt64(x) === v
        # the same value in a wider type prints the same, without padding
        for base in (2, 8, 16)
            @test string(x, base = base) == string(v, base = base)
            @test string(x, base = base, pad = 20) == string(v, base = base, pad = 20)
        end
    end
end

struct SignedDigit <: Integer
    n::Int
    SignedDigit(n::Int) = new(n)
end
Base.convert(::Type{SignedDigit}, n::Int) = SignedDigit(n)
@test map(x -> x.n, digits(SignedDigit, 8; base=-3)) == [2, 1, 1]
@test digits(Union{Int,Int16}, 8; base=-3) == [2, 1, 1]

struct DigitInput <: Integer
    n::Int
end
Base.promote_rule(::Type{DigitInput}, ::Type{Int}) = Int
Base.convert(::Type{Int}, x::DigitInput) = x.n
@test digits(DigitInput(8); base=-3) == [2, 1, 1]

@testset "minimum signed and wide positive bases" begin
    @test digits(1; base=typemin(Int8)) == Int8[1]
    @test ndigits(0xff; base=typemin(Int8)) == 3
    @test digits(0xff; base=typemin(Int8)) == Int8[127, 127, 1]
    for T in (Int8, Int, Int128)
        b = typemin(T)
        @test digits(-1; base=b) == T[typemax(T), 1]
        @test digits(b; base=b) == T[0, 1]
    end
    @test_throws ArgumentError digits(Int8, 1; base=typemin(Int16))
    @test (@inferred ndigits(1; base=UInt(1) << (Sys.WORD_SIZE - 1))) == 1
    for b in (UInt64(1) << 63, typemax(UInt64), Int128(1) << 77, big(10)^21)
        n = typemax(UInt128)
        d = digits(n; base=b)
        @test length(d) == ndigits(n; base=b)
        @test !iszero(last(d))
        @test all(x -> 0 <= x < b, d)
        @test evalpoly(big(b), big.(d)) == n
    end
end

@testset "negative bases with a custom signed integer" begin
    struct SignedDigits <: Signed
        value::Int
    end
    Base.Int(x::SignedDigits) = x.value
    Base.UInt(x::SignedDigits) = UInt(x.value)
    Base.promote_rule(::Type{SignedDigits}, ::Type{T}) where {T<:Integer} = promote_type(Int, T)

    # Dividing by the unsigned magnitude would try to convert the input to UInt.
    @test digits(SignedDigits(-10); base=-2) == [0, 1, 0, 1]
    @test digits!(zeros(Int, 3), SignedDigits(-7); base=-2) == [1, 0, 0]
end

@testset "digits/base" begin
    @test digits(5, base = 3) == [2, 1]
    @test digits(5, pad = 3) == [5, 0, 0]
    @test digits(5, pad = Int32(3)) == [5, 0, 0]
    # The following have bases powers of 2, but don't enter the fast path
    @test digits(-3, base = 2) == -[1, 1]
    @test digits(-42, base = 4) == -[2, 2, 2]

    @test_throws DomainError string(5, base = typemin(Int128) + 10)

    @testset "digits/base with bases powers of 2" begin
        @test digits(4, base = 2) == [0, 0, 1]
        @test digits(5, base = Int32(2), pad=Int32(3)) == [1, 0, 1]
        @test digits(42, base = 4) == [2, 2, 2]
        @test digits(321, base = 8) == [1, 0, 5]
        @test digits(0x123456789abcdef, base = 16) == 15:-1:1
        @test digits(0x2b1a210a750, base = 64) == [16, 29, 10, 4, 34, 6, 43]
        @test digits(0x02a01407, base = Int128(1024)) == [7, 5, 42]
    end

    @testset "digits/base with negative bases" begin
        @testset "digits(n::$T, base = b)" for T in (Int, UInt, BigInt, Int32, UInt32)
            @test digits(T(8163), base = -10) == [3, 4, 2, 2, 1]
            if !(T<:Unsigned)
                @test digits(T(-8163), base = -10) == [7, 7, 9, 9]
            end
            if T !== BigInt
                b = rand(-32:-2)
                for n = T[rand(T), typemax(T), typemin(T)]
                    # issue #29183
                    @test digits(n, base=b) == digits(signed(widen(n)), base=b)
                end
            end
        end
        @test [string(n, base = b)
               for n = [-10^9, -10^5, -2^20, -2^10, -100, -83, -50, -34, -27, -16, -7, -3, -2, -1,
                        0, 1, 2, 3, 4, 7, 16, 27, 34, 50, 83, 100, 2^10, 2^20, 10^5, 10^9]
               for b = [-2, -3, -7, -10, -60]] ==
                   ["11000101101001010100101000000000", "11211100201202120012",
                    "144246601121", "1000000000", "2hANlK", "111000111010100000",
                    "122011122112", "615462", "100000", "1XlK", "1100000000000000000000",
                    "11000202101022", "25055043", "19169584", "59Hi", "110000000000",
                    "12102002", "3005", "1036", "Iu", "11101100", "121112", "1515",
                    "1900", "2K", "11111101", "120011", "1651", "97", "2b", "11010010",
                    "2121", "1616", "50", "1A", "100010", "2202", "51", "46", "1Q",
                    "100101", "1000", "41", "33", "1X", "110000", "1102", "35", "24",
                    "1i", "1001", "1202", "10", "13", "1r", "1101", "10", "14", "17",
                    "1v", "10", "11", "15", "18", "1w", "11", "12", "16", "19", "1x", "0",
                    "0", "0", "0", "0", "1", "1", "1", "1", "1", "110", "2", "2", "2",
                    "2", "111", "120", "3", "3", "3", "100", "121", "4", "4", "4",
                    "11011", "111", "160", "7", "7", "10000", "211", "152", "196", "G",
                    "1101111", "12000", "146", "187", "R", "1100110", "12111", "136",
                    "174", "Y", "1110110", "11022", "101", "150", "o", "1010111", "10002",
                    "236", "123", "1xN", "110100100", "10201", "202", "100", "1xe",
                    "10000000000", "2211011", "14012", "19184", "1h4",
                    "100000000000000000000", "2001112212121", "162132144", "1052636",
                    "1uqiG", "1101001101111100000", "21002022201", "1103425", "1900000",
                    "SEe", "1001100111011111101111000000000", "120220201100111010001",
                    "44642116066", "19000000000", "1xIpcEe"]
    end
end

@testset "leading_ones, count_zeros, etc." begin
    @test leading_ones(UInt32(Int64(2) ^ 32 - 2)) == 31
    @test leading_ones(1) == 0
    @test leading_zeros(Int32(1)) == 31
    @test leading_zeros(UInt32(Int64(2) ^ 32 - 2)) == 0

    @test Base.top_set_bit(3) == 2
    @test Base.top_set_bit(-Int64(17)) == 64
    @test Base.top_set_bit(big(15)) != Base.top_set_bit(big(16)) == Base.top_set_bit(big(17)) == 5
    @test_throws DomainError Base.top_set_bit(big(-17))

    struct MyInt <: Integer
        x::Int
    end
    MyInt(x::MyInt) = x
    Base.uabs(x::MyInt) = Base.uabs(x.x)

    for n in 0:100
        x = ceil(Int, log2(n + 1))
        @test x == Base.top_set_bit(Int128(n)) == Base.top_set_bit(unsigned(Int128(n)))
        @test x == Base.top_set_bit(Int32(n)) == Base.top_set_bit(unsigned(Int64(n)))
        @test x == Base.top_set_bit(Int8(n)) == Base.top_set_bit(unsigned(Int8(n)))
        @test x == Base.top_set_bit(big(n))   # BigInt fallback
        @test x == Base.top_set_bit(MyInt(n)) # generic fallback
    end

    for n in -10:-1
        @test 128 == Base.top_set_bit(Int128(n)) == Base.top_set_bit(unsigned(Int128(n)))
        @test 32  == Base.top_set_bit(Int32(n)) == Base.top_set_bit(unsigned(Int32(n)))
        @test 8   == Base.top_set_bit(Int8(n)) == Base.top_set_bit(unsigned(Int8(n)))
        @test_throws DomainError Base.top_set_bit(big(n))
    end

    @test count_zeros(Int64(1)) == 63
end

@testset "factorial" begin
    @test factorial(3) == 6
    @test factorial(Int8(3)) === 6
    @test_throws DomainError factorial(-3)
    @test_throws DomainError factorial(Int8(-3))
end

# provisional, crutcher/verne#3167
@testset "gcd and lcm throw only if the answer itself doesn't fit" begin
    @test lcm(0, typemin(Int), 1) == lcm(typemin(Int), 0) == 0
    @test gcd(1, typemin(Int), 0) == gcd(typemin(Int), 0, 1) == 1
    @test_throws OverflowError gcd(typemin(Int), 0)
    @test_throws OverflowError lcm(typemin(Int), 1)
end

@testset "isqrt" begin
    @test isqrt(4) == 2
    @test isqrt(5) == 2
    @test isqrt(Int8(4)) === Int8(2)
    @test isqrt(Int8(5)) === Int8(2)
end

@testset "exponent and top_set_bit consistency" begin
    for _T in (Int8, Int16, Int32, Int64, Int128)
        for issigned in (false, true)
            T = issigned ? _T : unsigned(_T)
            nbits = 8sizeof(T)
            @test_throws DomainError exponent(T(0))
            @test Base.top_set_bit(T(0)) == 0
            @test Base.top_set_bit(T(0)) == invoke(Base.top_set_bit, Tuple{Integer}, T(0))

            for i in 0:(nbits - (issigned ? 2 : 1))
                p2 = T(1) << i
                @test exponent(p2) == i
                @test exponent(p2) == invoke(exponent, Tuple{Integer}, p2)
                @test Base.top_set_bit(p2) == i + 1
                @test Base.top_set_bit(p2) == invoke(Base.top_set_bit, Tuple{Integer}, p2)

                p2m1 = p2 - T(1)
                if p2m1 != 0
                    @test exponent(p2m1) == i - 1
                    @test exponent(p2m1) == invoke(exponent, Tuple{Integer}, p2m1)
                    @test Base.top_set_bit(p2m1) == i
                    @test Base.top_set_bit(p2m1) == invoke(Base.top_set_bit, Tuple{Integer}, p2m1)
                end

                p2p1 = p2 + T(1)
                if p2p1 != 0
                    @test exponent(p2p1) == max(i, 1)
                    @test exponent(p2p1) == invoke(exponent, Tuple{Integer}, p2p1)
                    @test Base.top_set_bit(p2p1) == max(i, 1) + 1
                    @test Base.top_set_bit(p2p1) == invoke(Base.top_set_bit, Tuple{Integer}, p2p1)
                end
            end

            @test exponent(typemax(T)) == nbits - (issigned ? 2 : 1)
            @test exponent(typemax(T)) == invoke(exponent, Tuple{Integer}, typemax(T))
            expected_max = !issigned ? nbits : nbits - 1
            @test Base.top_set_bit(typemax(T)) == expected_max
            @test Base.top_set_bit(typemax(T)) == invoke(Base.top_set_bit, Tuple{Integer}, typemax(T))

            if issigned
                for val in [T(-1), T(-2), T(-17), typemin(T)]
                    expected = exponent(abs(BigInt(val)))
                    @test exponent(val) == expected
                    @test exponent(val) == invoke(exponent, Tuple{Integer}, val)
                    @test Base.top_set_bit(val) == nbits
                    @test invoke(Base.top_set_bit, Tuple{Integer}, val) == expected + 1
                end
            end
        end

        @test exponent(big(2)^100) == 100
        @test exponent(big(2)^100 - 1) == 99
        @test exponent(big(2)^100 + 1) == 100
        @test exponent(big(-1)) == 0
        @test_throws DomainError exponent(big(0))
        # multi-limb values on and around limb boundaries, with both signs
        for k in (1, 63, 64, 65, 127, 128, 200), d in (0, 1)
            x = big(2)^k + d * (big(2)^k - 1)
            @test exponent(x) == k
            @test exponent(-x) == k
        end
        # `exponent(::BigInt)` must dispatch to the GMP method, which does not allocate
        let x = big(2)^100 + 1, y = -x
            exponent(x); exponent(y) # compile
            @test @allocated(exponent(x)) == 0
            @test @allocated(exponent(y)) == 0
        end

        @test Base.top_set_bit(big(0)) == 0
        @test Base.top_set_bit(big(2)^100) == 101
        @test Base.top_set_bit(big(2)^100 - 1) == 100
        @test Base.top_set_bit(big(2)^100 + 1) == 101
        @test_throws DomainError Base.top_set_bit(big(-1))
    end

    @test @inferred(exponent(true)) === 0
    @test_throws DomainError exponent(false)
end

@testset "issue #4884" begin
    @test isqrt(9223372030926249000) == 3037000498
    @test isqrt(typemax(Int128)) == parse(Int128,"13043817825332782212")
    @test isqrt(Int128(typemax(Int64))^2-1) == 9223372036854775806
    @test isqrt(0) == 0
    for i = 1:1000
        n = rand(UInt128)
        s = isqrt(n)
        @test s*s <= n
        @test (s+1)*(s+1) > n
        n = rand(UInt64)
        s = isqrt(n)
        @test s*s <= n
        @test (s+1)*(s+1) > n
    end
end

# issue #9786
let ptr = Ptr{Cvoid}(typemax(UInt))
    for T in (Int, Cssize_t)
        @test T(ptr) == -1
        @test ptr == Ptr{Cvoid}(T(ptr))
        @test typeof(Ptr{Float64}(T(ptr))) == Ptr{Float64}
    end
end

# issue #15911
@inferred string(1)

# issue #22837
for b in [-100:-2; 2:100;]
    @test Base.ndigits0z(0, b) == 0
end

@testset "constant prop in gcd" begin
    ci = code_typed(() -> gcd(14, 21))[][1]
    @test ci.code == Any[Core.ReturnNode(7)]

    ci = code_typed(() -> 14 // 21)[][1]
    @test ci.code == Any[Core.ReturnNode(2 // 3)]
end
@testset "binomial" begin
    for T in (Int8, Int16, Int32, Int64)
        for x in rand(-isqrt(typemax(T)):isqrt(typemax(T)), 1000)
            @test binomial(x,T(1)) == x
            x>=0 && @test binomial(x,x-T(1)) == x
            @test binomial(x,T(2)) == div(x*(x-1), 2)
            x>=0 && @test binomial(x,x-T(2)) == div(x*(x-1), 2)
        end
        @test @inferred(binomial(one(T),one(T))) isa T

        # Arguments of different Integer types do not lead to computation of
        # generalized binomial coefficient (issue #54296)
        @test @inferred(binomial(Int64(5), T(2))) === Int64(10)

        # negative n where k - 1 - n overflows (issue #64201)
        @test binomial(typemin(T), one(T)) === typemin(T)
        @test binomial(-T(2), typemax(T)) === typemin(T)
        @test_throws OverflowError binomial(typemin(T), T(2))
        @test_throws OverflowError binomial(typemin(T) + one(T), T(2))
        @test_throws OverflowError binomial(-T(3), typemax(T))
    end
    # exhaustive check against BigInt for Int8
    for n in typemin(Int8):typemax(Int8), k in Int8(0):typemax(Int8)
        exact = binomial(big(n), big(k))
        if typemin(Int8) <= exact <= typemax(Int8)
            @test binomial(n, k) === Int8(exact)
        else
            @test_throws OverflowError binomial(n, k)
        end
    end
    for x in ((false,false), (false,true), (true,false), (true,true))
        @test binomial(x...) == (x != (false,true))
    end

    # binomial(x,k) for non-integer x
    @test @inferred(binomial(10.0,3)) === 120.0
    @test @inferred(binomial(10//1,3)) === 120//1
    @test binomial(2.5,3) ≈ 5//16 === binomial(5//2,3)
    @test binomial(2.5,0) == 1.0
    @test binomial(35.0, 30) ≈ binomial(35, 30) # naive method overflows
    @test binomial(2.5,-1) == 0.0
end

# concrete-foldability
@test Base.infer_effects(gcd, (Int,Int)) |> Core.Compiler.is_foldable
@test Base.infer_effects(gcdx, (Int,Int)) |> Core.Compiler.is_foldable
@test Base.infer_effects(invmod, (Int,Int)) |> Core.Compiler.is_foldable
@test Base.infer_effects(binomial, (Int,Int)) |> Core.Compiler.is_foldable
@testset "concrete-foldability: `hastypemax`" begin
    @test Base.infer_effects(Base.hastypemax, (Type,)) |> Core.Compiler.is_foldable
    @test Base.infer_effects(Base.hastypemax, (DataType,)) |> Core.Compiler.is_foldable
    for t in (Bool, Int, BigInt, Union{})
        @test Base.infer_effects(Base.hastypemax, (Type{t},)) |> Core.Compiler.is_foldable
    end
end

@testset "`hastypemax`" begin
    @test Base.hastypemax(Bool)
    @test Base.hastypemax(Int)
    @test !Base.hastypemax(BigInt)
    @test !Base.hastypemax(Union{})
end

@testset "literal power" begin
    @testset for T in Base.uniontypes(Base.HWReal)
        ns = (T(0), T(1), T(5))
        if T <: AbstractFloat
            ns = (ns..., T(3.14), T(-2.71))
        end
        for n in ns
            @test n ^ 0 === T(1)
            @test n ^ 1 === n
            @test n ^ 2 === n * n
            @test n ^ 3 === n * n * n
            @test n ^ -1 ≈ inv(n)
            @test n ^ -2 ≈ inv(n) * inv(n)
        end
    end
end

@testset "integer powers at low ambient precision" begin
    setprecision(4) do
        for a in (3, 8, 17), k in (16, 21, 99)
            p = big(a)^k
            @test prevpow(a, p - 1) == p ÷ a
            @test prevpow(a, p) == nextpow(a, p) == p
            @test nextpow(a, p + 1) == p*a
        end
        @test prevpow(8, BigFloat(2)^63) == big(2)^63
        for a in (big(3), big(2)^129 + 1)
            p = a^21
            @test prevpow(a, p - 1) == a^20
            @test nextpow(a, (p + 1)//1) == a^22
        end
    end
end

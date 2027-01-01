# This file is a part of Julia. License is MIT: https://julialang.org/license

using Base.Checked: checked_length
using InteractiveUtils: code_llvm

isdefined(Main, :OffsetArrays) || @eval Main include("testhelpers/OffsetArrays.jl")
using .Main.OffsetArrays

@testset "range construction" begin
    @test first(range(stop=5, step=3, length=0)) == 8
    @test first(range(stop=5, step=3, length=0x00)) == 8
    @test first(range(stop=5, step=-3, length=0x00)) == 2
    @test isempty(range(typemin(Int), step=true, length=0))
    @test isempty(range(stop=typemax(Int), step=true, length=0))
    @test_throws OverflowError range(true, step=typemax(Int), length=2)
    @test_throws OverflowError range(typemax(Int), step=Int8(2), length=0x02)
    @test_throws ArgumentError range(1, step=false, length=3)
    @test range(1, step=Int8(100), length=0x04) === StepRange(1, Int8(100), 301)
    for T in (Int8, Int, Int128)
        lo, hi, n = typemin(T), typemax(T), zero(T)
        @test_throws OverflowError range(hi, length=T(2))
        @test_throws OverflowError range(stop=lo, length=T(2))
        @test_throws OverflowError range(hi, step=true, length=T(2))
        @test_throws OverflowError range(hi, step=lo, length=T(3))
        @test_throws OverflowError range(stop=lo, step=lo, length=T(3))
        @test last(range(lo, step=hi, length=T(3))) == hi - one(T)
        @test first(range(stop=hi, step=hi, length=T(3))) == lo + one(T)
        @test range(lo, length=n) === (lo + one(T)):lo
        @test range(stop=hi, length=n) === hi:(hi - one(T))
        for r in (range(lo, step=hi, length=n), range(stop=hi, step=hi, length=n),
                  range(hi, step=lo, length=n), range(stop=lo, step=lo, length=n))
            @test isempty(r) && iszero(length(r)) && iterate(r) === nothing
        end
        @test_throws ArgumentError range(lo, step=n, length=n)
        @test isempty(range(hi, step=T(-2), length=n))
        @test isempty(range(stop=lo, step=T(-2), length=n))
        @test isempty(range(lo+one(T), step=T(2), length=n))
        @test isempty(range(stop=hi-one(T), step=T(2), length=n))
        @test isempty(range(n, step=lo, length=n))
    end
    @test_throws ArgumentError range(start=1, step=1, stop=2, length=10)
    @test_throws ArgumentError range(start=1, step=1, stop=10, length=11)

    r = 3.0:2:11
    @test r == range(start=first(r), step=step(r), stop=last(r)                  )
    @test r == range(start=first(r), step=step(r),               length=length(r))
    @test r == range(start=first(r),               stop=last(r), length=length(r))
    @test r == range(                step=step(r), stop=last(r), length=length(r))

    r = 4:9
    @test r === range(start=first(r), stop=last(r)                  )
    @test r === range(start=first(r),               length=length(r))
    @test r === range(                stop=last(r), length=length(r))
    @test r === range(first(r),       last(r)                       )
    # the next ones use ==, because it changes the eltype
    @test r ==  range(first(r),       last(r),      length(r)       )
    @test r ==  range(start=first(r), stop=last(r), length=length(r))
    @test r === range(                stop=last(r), length=length(r))

    r = 1:5
    o = Base.OneTo(5)
    let start=first(r), step=step(r), stop=last(r), length=length(r)
        @test o === range(;              stop        )
        @test o === range(;                    length)
        @test r === range(; start,       stop        )
        @test r === range(;              stop, length)
        # the next three lines uses ==, because it changes the eltype
        @test r ==  range(; start,       stop, length)
        @test r ==  range(; start, step,       length)
        @test r ==  range(; stop=Float64(stop))
    end

    for T = (Int8, UInt32, Float64, Char)
        @test typeof(range(start=T(5), length=3)) === typeof(range(stop=T(5), length=3))
        @test typeof(range(start=T(5), length=Int8(3))) === typeof(range(stop=T(5), length=Int8(3)))
    end
    let T = Rational{Int16}
        @test typeof(range(start=T(5), length=Int16(3))) === typeof(range(stop=T(5), length=Int16(3)))
    end


    @test first(10:3) === 10
    @test last(10:3) === 9
    @test step(10:3) === 1
    @test isempty(10:3)

    @test first(10:2:3) === 10
    @test last(10:2:3) === 9
    @test step(10:2:3) === 2
    @test isempty(10:2:3)

    @test first(10:0.2:3) === 10.0
    @test last(10:0.2:3) === 9.8
    @test step(10:0.2:3) === 0.2
    @test isempty(10:0.2:3)

    unitrangeerrstr = "promotion of types Char and Char failed to change any arguments"
    @test_throws unitrangeerrstr UnitRange('a', 'b')

    @test step(false:true) === true # PR 56405
    @test eltype((false:true) + (Int8(0):Int8(1))) === Int8
    @test eltype((false:true:true) + (Int8(0):Int8(1))) === Int8
end

using Dates, Random
isdefined(Main, :PhysQuantities) || @eval Main include("testhelpers/PhysQuantities.jl")
using .Main.PhysQuantities

# Compare precision in a manner sensitive to subnormals, which lose
# precision compared to widening.
function cmp_sn(w, hi, lo, slopbits=0)
    if !isfinite(hi)
        if abs(w) > floatmax(typeof(hi))
            return isinf(hi) && sign(w) == sign(hi)
        end
        if isnan(w) && isnan(hi)
            return true
        end
        return w == hi
    end
    if abs(w) < subnormalmin(typeof(hi))
        return (hi == zero(hi) || abs(w - widen(hi)) < abs(w)) && lo == zero(hi)
    end
    # Compare w == hi + lo unless `lo` issubnormal
    z = widen(hi) + widen(lo)
    if !issubnormal(lo) && lo != 0
        if slopbits == 0
            return z == w
        end
        wr, zr = roundshift(w, slopbits), roundshift(z, slopbits)
        return max(wr-1, zero(wr)) <= zr <= wr+1
    end
    # round w to the same number of bits as z
    zu = asbits(z)
    wu = asbits(w)
    lastbit = false
    while zu > 0 && !isodd(zu)
        lastbit = isodd(wu)
        zu = zu >> 1
        wu = wu >> 1
    end
    return wu <= zu <= wu + lastbit
end

asbits(x) = reinterpret(Base.uinttype(typeof(x)), x)

function roundshift(x, n)
    xu = asbits(x)
    lastbit = false
    for i = 1:n
        lastbit = isodd(xu)
        xu = xu >> 1
    end
    xu + lastbit
end

subnormalmin(::Type{T}) where T = reinterpret(T, Base.uinttype(T)(1))

function highprec_pair(x, y)
    slopbits = (Base.Math.significand_bits(typeof(widen(x))) + 1) -
        2*(Base.Math.significand_bits(typeof(x)) + 1)
    hi, lo = Base.add12(x, y)
    @test cmp_sn(widen(x) + widen(y), hi, lo)
    hi, lo = Base.mul12(x, y)
    @test cmp_sn(widen(x) * widen(y), hi, lo)
    y == 0 && return nothing
    hi, lo = Base.div12(x, y)
    @test cmp_sn(widen(x) / widen(y), hi, lo, slopbits)
    nothing
end
@testset "high precision" begin
    # Because ranges rely on high precision arithmetic, test those utilities first
    for (I, T) in ((Int16, Float16), (Int32, Float32), (Int64, Float64)), i = 1:10^3
        i = rand(I) >> 1  # test large values below
        hi, lo = Base.splitprec(T, i)
        @test widen(hi) + widen(lo) == i
        @test endswith(bitstring(hi), repeat('0', Base.Math.significand_bits(T) ÷ 2))
    end
    for (I, T) in ((Int16, Float16), (Int32, Float32), (Int64, Float64))
        x = T(typemax(I))
        Δi = ceil(I, eps(x))
        for i = typemax(I)-2Δi:typemax(I)-Δi
            hi, lo = Base.splitprec(T, i)
            @test widen(hi) + widen(lo) == i
            @test endswith(bitstring(hi), repeat('0', Base.Math.significand_bits(T) ÷ 2))
        end
        for i = typemin(I):typemin(I)+Δi
            hi, lo = Base.splitprec(T, i)
            @test widen(hi) + widen(lo) == i
            @test endswith(bitstring(hi), repeat('0', Base.Math.significand_bits(T) ÷ 2))
        end
    end

    # # This tests every possible pair of Float16s. It takes too long for
    # # ordinary use, which is why it's commented out.
    # function pair16()
    #     for yu in 0x0000:0xffff
    #         for xu in 0x0000:0xffff
    #             x, y = reinterpret(Float16, xu), reinterpret(Float16, yu)
    #             highprec_pair(x, y)
    #         end
    #     end
    # end

    for T in (Float16, Float32) # skip Float64 (bit representation of BigFloat is not available)
        for i = 1:10^5
            x, y = rand(T), rand(T)
            highprec_pair(x, y)
            highprec_pair(-x, y)
            highprec_pair(x, -y)
            highprec_pair(-x, -y)
        end
        # Make sure we test dynamic range too
        for i = 1:10^5
            x, y = rand(T), rand(T)
            x == 0 || y == 0 && continue
            x, y = log(x), log(y)
            highprec_pair(x, y)
        end
    end
end
asww(x) = widen(widen(x.hi)) + widen(widen(x.lo))
astuple(x) = (x.hi, x.lo)

function cmp_sn2(w, hi, lo, slopbits=0)
    if !isfinite(hi)
        if abs(w) > floatmax(typeof(hi))
            return isinf(hi) && sign(w) == sign(hi)
        end
        if isnan(w) && isnan(hi)
            return true
        end
        return w == hi
    end
    if abs(w) < subnormalmin(typeof(hi))
        return (hi == zero(hi) || abs(w - widen(hi)) < abs(w)) && lo == zero(hi)
    end
    z = widen(hi) + widen(lo)
    w == z && return true
    zu, wu = asbits(z), asbits(w)
    while zu > 0 && !isodd(zu)
        zu = zu >> 1
        wu = wu >> 1
    end
    zu = zu >> slopbits
    wu = wu >> slopbits
    return wu - 1 <= zu <= wu + 1
end
@testset "TwicePrecision" begin
    # TwicePrecision test. These routines lose accuracy if you form
    # intermediate subnormals; with Float16, this happens so frequently,
    # let's only test Float32.
    let T = Float32
        Tw = widen(T)
        slopbits = (Base.Math.significand_bits(Tw) + 1) -
            2*(Base.Math.significand_bits(T) + 1)
        for i = 1:10^5
            x = Base.TwicePrecision{T}(rand())
            y = Base.TwicePrecision{T}(rand())
            xw, yw = asww(x), asww(y)
            @test cmp_sn2(Tw(xw+yw), astuple(x+y)..., slopbits)
            @test cmp_sn2(Tw(xw-yw), astuple(x-y)..., slopbits)
            @test cmp_sn2(Tw(xw*yw), astuple(x*y)..., slopbits)
            @test cmp_sn2(Tw(xw/yw), astuple(x/y)..., slopbits+1) # see #59140 for justification for the `+1`
            y = rand(T)
            yw = widen(widen(y))
            @test cmp_sn2(Tw(xw+yw), astuple(x+y)..., slopbits)
            @test cmp_sn2(Tw(xw-yw), astuple(x-y)..., slopbits)
            @test cmp_sn2(Tw(xw*yw), astuple(x*y)..., slopbits)
            @test cmp_sn2(Tw(xw/yw), astuple(x/y)..., slopbits)
        end
    end
    @testset "high precision of varying types" begin
        x = Float32(π)
        y = Float64(Base.MathConstants.γ)
        @test Base.mul12(x, y)[1] ≈ Base.mul12(Float64(π), y)[1] rtol=1e-6
        @test Base.mul12(x, y)[2] ≈ Base.mul12(Float64(π), y)[2] atol=1e-15
        @test Base.div12(x, y)[1] ≈ Base.div12(Float64(π), y)[1] rtol=1e-6
        @test Base.div12(x, y)[2] ≈ Base.div12(Float64(π), y)[2] atol=1e-15
        xtp = Base.TwicePrecision{Float32}(π)
        ytp = Base.TwicePrecision{Float64}(Base.MathConstants.γ)
        @test Float32(xtp + ytp) ≈ Float32(Base.TwicePrecision{Float64}(π) + ytp)
    end

    x1 = Base.TwicePrecision{Float64}(1)
    x0 = Base.TwicePrecision{Float64}(0)
    @test eltype(x1) == Float64
    @test eltype(typeof(x1)) == Float64
    @test zero(typeof(x1)) === x0
    xinf = Base.TwicePrecision{Float64}(Inf)
    @test Float64(x1+x0)  == 1
    @test Float64(x1+0)   == 1
    @test Float64(x1+0.0) == 1
    @test Float64(x1*x0)  == 0
    @test Float64(x1*0)   == 0
    @test Float64(x1*0.0) == 0
    @test Float64(x1/x0)  == Inf
    @test Float64(x1/0)   == Inf
    @test Float64(xinf*x1) == Inf
    @test isnan(Float64(xinf*x0))
    @test isnan(Float64(xinf*0))
    @test isnan(Float64(xinf*0.0))
    @test isnan(Float64(x0/x0))
    @test isnan(Float64(x0/0))
    @test isnan(Float64(x0/0.0))

    x = Base.TwicePrecision(PhysQuantity{1}(4.0))
    @test x.hi*2 === PhysQuantity{1}(8.0)
    @test_throws ErrorException("Int is incommensurate with PhysQuantity") x*2   # not a MethodError for convert
    @test x.hi/2 === PhysQuantity{1}(2.0)
    @test_throws ErrorException("Int is incommensurate with PhysQuantity") x/2
    @test zero(typeof(x)) === Base.TwicePrecision(PhysQuantity{1}(0.0))

    function twiceprecision_roundtrip_is_not_lossy(
        ::Type{S},
        x::T,
    ) where {S<:Number, T<:Union{Number,Base.TwicePrecision}}
        tw = Base.TwicePrecision{S}(x)
        @test x == T(tw)
    end

    function twiceprecision_is_normalized(tw::Tw) where {Tw<:Base.TwicePrecision}
        (hi, lo) = (tw.hi, tw.lo)
        normalized = Tw(Base.canonicalize2(hi, lo)...)
        @test (abs(lo) ≤ abs(hi)) & (tw == normalized)
    end

    rand_twiceprecision(::Type{T}) where {T<:Number} = Base.TwicePrecision{T}(rand(widen(T)))

    # For this test the `BigFloat` mantissa needs to be just a bit
    # larger than the `Float64` mantissa
    setprecision(BigFloat, 70) do
        n = 10
        @testset "twiceprecision roundtrip is not lossy 1" for i ∈ 1:n
            twiceprecision_roundtrip_is_not_lossy(Float64, rand(BigFloat))
        end
        @testset "twiceprecision roundtrip is not lossy 2" for i ∈ 1:n
            twiceprecision_roundtrip_is_not_lossy(Float64, rand_twiceprecision(Float32))
        end
        @testset "twiceprecision normalization 1: Float64 to Float32" for i ∈ 1:n
            twiceprecision_is_normalized(Base.TwicePrecision{Float32}(rand_twiceprecision(Float64)))
        end
        @testset "twiceprecision normalization 2: Float32 to Float64" for i ∈ 1:n
            twiceprecision_is_normalized(Base.TwicePrecision{Float64}(rand_twiceprecision(Float32)))
        end
    end

    @testset "displaying a complex range (#52713)" begin
        r = 1.0*(1:5) .+ im
        @test startswith(repr(r), repr(first(r)))
        @test endswith(repr(r), repr(last(r)))
        @test occursin(repr(step(r)), repr(r))
    end
end
@testset "ranges" begin
    @test size(10:1:0) == (0,)
    @testset "colon" begin
        @inferred((:)(10, 1, 0))
        @inferred((:)(1, .2, 2))
        @inferred((:)(1., .2, 2.))
        @inferred((:)(2, -.2, 1))
        @inferred((:)(1, 0))
        @inferred((:)(0.0, -0.5))
    end

    @testset "indexing" begin
        L32 = @inferred(range(Int32(1), stop=Int32(4), length=4))
        L64 = @inferred(range(Int64(1), stop=Int64(4), length=4))
        @test @inferred(L32[1]) === 1.0 && @inferred(L64[1]) === 1.0
        @test L32[2] == 2 && L64[2] == 2
        @test L32[3] == 3 && L64[3] == 3
        @test L32[4] == 4 && L64[4] == 4
        @test @inferred(range(1.0, stop=2.0, length=2))[1] === 1.0
        @test @inferred(range(1.0f0, stop=2.0f0, length=2))[1] === 1.0f0
        @test @inferred(range(Float16(1.0), stop=Float16(2.0), length=2))[1] === Float16(1.0)

        let r = 5:-1:1
            @test r[1]==5
            @test r[2]==4
            @test r[3]==3
            @test r[4]==2
            @test r[5]==1
        end
        @test @inferred((0.1:0.1:0.3)[2]) === 0.2
        @test @inferred((0.1f0:0.1f0:0.3f0)[2]) === 0.2f0

        @test @inferred((1:5)[1:4]) === 1:4
        @test @inferred((1.0:5)[1:4]) === 1.0:4
        @test (2:6)[1:4] == 2:5
        @test (1:6)[2:5] === 2:5
        @test (1:6)[2:2:5] === 2:2:4
        @test (1:2:13)[2:6] === 3:2:11
        @test (1:2:13)[2:3:7] === 3:6:13

        @test isempty((1:4)[5:4])
        @test_throws BoundsError (1:10)[8:-1:-2]

        let r = typemax(Int)-5:typemax(Int)-1
            @test_throws BoundsError r[7]
        end
    end
    @testset "length" begin
        @test length(.1:.1:.3) == checked_length(.1:.1:.3) == 3
        @test length(1.1:1.1:3.3) == checked_length(1.1:1.1:3.3) == 3
        @test length(1.1:1.3:3) == checked_length(1.1:1.3:3) == 2
        @test length(1:1:1.8) == checked_length(1:1:1.8) == 1
        @test length(1:.2:2) == checked_length(1:.2:2) == 6
        @test length(1.:.2:2.) == checked_length(1.:.2:2.) == 6
        @test length(2:-.2:1) == checked_length(2:-.2:1) == 6
        @test length(2.:-.2:1.) == checked_length(2.:-.2:1.) == 6
        @test length(2:.2:1) == checked_length(2:.2:1) == 0
        @test length(2.:.2:1.) == 0

        @test length(1:0) == checked_length(1:0) == 0
        @test length(0.0:-0.5) == checked_length(0.0:-0.5) == 0
        @test length(1:2:0) == checked_length(1:2:0) == 0
        let r = Char(0):Char(0x001fffff)
            @test length(r) == 2097152
            @test_throws MethodError checked_length(r) == 2097152 # this would work if checked_sub is defined on Char
        end
        let r = typemax(UInt64)//one(UInt64):1:typemax(UInt64)//one(UInt64)
            @test length(r) == 1
            @test_throws MethodError checked_length(r) == 1 # this would work if checked_sub is defined on Rational
        end
    end
    @testset "keys/values" begin
        keytype_is_correct(r) = keytype(r) == eltype(keys(r))
        valtype_is_correct(r) = valtype(r) == eltype(values(r))
        @test keytype_is_correct(1:3)
        @test keytype_is_correct(1:.3:4)
        @test keytype_is_correct(.1:.1:.3)
        @test keytype_is_correct(Int8(1):Int8(5))
        @test keytype_is_correct(Int16(1):Int8(5))
        @test keytype_is_correct(Int16(1):Int8(3):Int8(5))
        @test keytype_is_correct(Int8(1):Int16(3):Int8(5))
        @test keytype_is_correct(Int8(1):Int8(3):Int16(5))
        @test keytype_is_correct(Int64(1):Int64(5))
        @test keytype_is_correct(Int64(1):Int64(5))
        @test keytype_is_correct(Int128(1):Int128(5))
        @test keytype_is_correct(Base.OneTo(4))
        @test keytype_is_correct(Base.OneTo(Int32(4)))

        @test valtype_is_correct(1:3)
        @test valtype_is_correct(1:.3:4)
        @test valtype_is_correct(.1:.1:.3)
        @test valtype_is_correct(Int8(1):Int8(5))
        @test valtype_is_correct(Int16(1):Int8(5))
        @test valtype_is_correct(Int16(1):Int8(3):Int8(5))
        @test valtype_is_correct(Int8(1):Int16(3):Int8(5))
        @test valtype_is_correct(Int8(1):Int8(3):Int16(5))
        @test valtype_is_correct(Int64(1):Int64(5))
        @test valtype_is_correct(Int64(1):Int64(5))
        @test valtype_is_correct(Int128(1):Int128(5))
        @test valtype_is_correct(Base.OneTo(4))
        @test valtype_is_correct(Base.OneTo(Int32(4)))
    end
    @testset "findall(::Base.Fix2{typeof(in)}, ::Array)" begin
        @test findall(in(3:20), [5.2, 3.3]) == findall(in(Vector(3:20)), [5.2, 3.3])

        let span = 5:20,
            r = -7:3:42
            @test findall(in(span), r) == 5:10
            r = 15:-2:-38
            @test findall(in(span), r) == 1:6
        end

        @test findall(in(1:3), LinRange{Int}(1, 9, 5)) === 1:1:2
        @test findall(in(1:3), LinRange{Int8}(-100, 100, 5)) === 1:1:0
        for r in (LinRange{Int}(9, 1, 5), LinRange{Int8}(-100, 100, 5),
                  StepRangeLen{Int}(1, 2.0, 5), StepRangeLen{Int}(9, -2//1, 5))
            v = collect(r)
            rev = first(r) > last(r)
            for x in (-50, -1, 0, 2, 5, 9, 10, 50)
                @test searchsorted(r, x; rev) === searchsorted(v, x; rev)
                @test findall(in(x:x+2), r) == findall(in(x:x+2), v)
            end
        end

        # issue #64453: overflow in endpoint difference for narrow/extreme/mixed integer ranges
        @test isempty(findall(in(Int8(50):Int8(100)), Int8(-100):Int8(-90)))
        @test findall(in(Int8(50):Int8(100)), Int8(-100):Int8(100)) == 151:201
        @test isempty(findall(in(UInt8(200):UInt8(255)), Int8(-128):Int8(127)))
        @test isempty(findall(in((typemax(Int64) - 10):typemax(Int64)), typemin(Int64):(typemin(Int64) + 10)))
        @test findall(in(Int32(0):Int32(10)), typemin(Int32):Int32(4):typemax(Int32)) == 536870913:1:536870915
        let u = UInt(typemax(Int)) + 1
            @test isempty(findall(in(u:(u + 5)), 1:typemax(Int)))
        end

        let spans = Any[
                Int8(-128):Int8(-100), Int8(-50):Int8(50), Int8(50):Int8(127), Int8(10):Int8(5),
                UInt8(0):UInt8(50), UInt8(100):UInt8(255), UInt8(10):UInt8(5),
                Int16(-200):Int16(200), Int64(-50):Int64(50), UInt64(1):UInt64(50),
                big(-50):big(50), false:true, true:false,
            ],
            ranges = Any[
                Int8(-128):Int8(127), Int8(-100):Int8(-90), Int8(50):Int8(100), Int8(5):Int8(1),
                Int8(-128):Int8(3):Int8(127), Int8(127):Int8(-1):Int8(-128),
                Int8(127):Int8(-3):Int8(-128), Int8(100):Int8(-128):Int8(-100),
                StepRangeLen(Int8(-100), Int8(0), 3), StepRangeLen(Int8(0), Int8(0), 0),
                UInt8(0):UInt8(255), UInt8(10):UInt8(20), UInt8(20):UInt8(10),
                UInt8(0):UInt8(50):UInt8(255), UInt8(200):Int8(-2):UInt8(10),
                Int16(-200):Int16(25):Int16(200), Int64(-100):Int64(15):Int64(100),
                UInt64(10):UInt64(20), UInt64(10):Int8(3):UInt64(100),
                big(-100):big(15):big(100), big(100):big(-15):big(-100),
                false:true, true:false, StepRange(true, Int8(-1), false),
            ]
            for r in ranges, span in spans
                @test findall(in(span), r) == findall(in(span), collect(r))
            end
        end
    end
    @testset "findfirst" begin
        @test findfirst(==(1), Base.IdentityUnitRange(-1:1)) == 1
        @test findfirst(isequal(3), Base.OneTo(10)) == 3
        @test findfirst(==(0), Base.OneTo(10)) === nothing
        @test findfirst(==(11), Base.OneTo(10)) === nothing
        @test @inferred((r -> Val(findfirst(iszero, r)))(Base.OneTo(10))) == Val(nothing)
        @test findfirst(isone, Base.OneTo(10)) === 1
        @test findfirst(isone, Base.OneTo(0)) === nothing
        @test findfirst(==(4), Int16(3):Int16(7)) === Int(2)
        @test findfirst(==(2), Int16(3):Int16(7)) === nothing
        @test findfirst(isequal(8), 3:7) === nothing
        @test findfirst(==(0), UnitRange(-0.5, 0.5)) === nothing
        @test findfirst(==(2), big(1):big(2)) === 2
        @test findfirst(isequal(7), 1:2:10) == 4
        @test findfirst(iszero, -5:5) == 6
        @test findfirst(iszero, 2:5) === nothing
        @test findfirst(iszero, 6:5) === nothing
        @test findfirst(isone, -5:5) == 7
        @test findfirst(isone, 2:5) === nothing
        @test findfirst(isone, 6:5) === nothing
        @test findfirst(==(7), 1:2:10) == 4
        @test findfirst(==(10), 1:2:10) === nothing
        @test findfirst(==(11), 1:2:10) === nothing
        @test findfirst(==(-7), 1:-1:-10) == 9
        @test findfirst(==(2),1:-1:2) === nothing
        @test findfirst(iszero, 5:-2:-5) === nothing
        @test findfirst(iszero, 6:-2:-6) == 4
        @test findfirst(==(Int128(2)), Int128(1):Int128(1):Int128(4)) === 2
        # ranges spanning more than half their element type
        for r in (Int8(-100):Int8(100), Int8(-100):Int8(3):Int8(100), Int8(100):Int8(-3):Int8(-100),
                  typemin(Int8):typemax(Int8), StepRange(Int8(-100), Int16(3), Int8(100)),
                  typemin(Int64):Int64(2)^62:typemax(Int64))
            v = collect(r)
            for x in unique([typemin(eltype(r)), typemax(eltype(r)), v..., (v .+ one(eltype(r)))...])
                @test findfirst(==(x), r) === findfirst(==(x), v)
            end
        end
        # indices that do not fit in `Int` throw rather than wrap
        @test_throws InexactError findfirst(==(Int128(typemax(Int)) + 1), Int128(0):Int128(typemax(Int)) + 2)
        # step ranges with non-integer elements (#64956)
        for r in (0//12:1//12:2//1, 2//1:-1//12:0//1, StepRange('a', 2, 'k'), StepRange('k', -2, 'a'))
            v = collect(r)
            for x in (v..., first(r) + step(r), last(r) + step(r), first(r) - step(r))
                @test findfirst(==(x), r) === findfirst(==(x), v)
                @test findfirst(isequal(x), r) === findfirst(isequal(x), v)
            end
        end
        @test findfirst(==(1//24), 0//12:1//12:2//1) === nothing
        @test findfirst(==('b'), StepRange('a', 2, 'k')) === nothing
    end
    @testset "findlast" begin
        @test findlast(==(1), Base.IdentityUnitRange(-1:1)) == 1
        @test findlast(isequal(3), Base.OneTo(10)) == 3
        @test findlast(==(0), Base.OneTo(10)) === nothing
        @test findlast(==(11), Base.OneTo(10)) === nothing
        @test @inferred((() -> Val(findlast(iszero, Base.OneTo(10))))()) == Val(nothing)
        @test findlast(isone, Base.OneTo(10)) == 1
        @test findlast(isone, Base.OneTo(0)) === nothing
        @test findlast(==(4), Int16(3):Int16(7)) === Int(2)
        @test findlast(==(2), Int16(3):Int16(7)) === nothing
        @test findlast(isequal(8), 3:7) === nothing
        @test findlast(==(0), UnitRange(-0.5, 0.5)) === nothing
        @test findlast(==(2), big(1):big(2)) === 2
        @test findlast(isequal(7), 1:2:10) == 4
        @test findlast(iszero, -5:5) == 6
        @test findlast(iszero, 2:5) === nothing
        @test findlast(iszero, 6:5) === nothing
        @test findlast(==(7), 1:2:10) == 4
        @test findlast(==(10), 1:2:10) === nothing
        @test findlast(==(11), 1:2:10) === nothing
        @test findlast(==(-7), 1:-1:-10) == 9
        @test findlast(==(2),1:-1:2) === nothing
        @test findlast(iszero, 5:-2:-5) === nothing
        @test findlast(iszero, 6:-2:-6) == 4
        @test findlast(==(Int128(2)), Int128(1):Int128(1):Int128(4)) === 2
    end
    @testset "reverse" begin
        @test reverse(reverse(1:10)) == 1:10
        @test reverse(reverse(typemin(Int):typemax(Int))) == typemin(Int):typemax(Int)
        @test reverse(reverse(typemin(Int):2:typemax(Int))) == typemin(Int):2:typemax(Int)
    end
    @testset "reverse `[Step|Unit]Range{$T}`" for T in (Int8, UInt8, Int, UInt, Int128, UInt128)
        @test reverse(T(1):T(10)) == T(10):-1:T(1)
        @test reverse(typemin(T):typemax(T)) == typemax(T):-1:typemin(T)
        @test reverse(typemin(T):2:typemax(T)) == typemax(T)-T(1):-2:typemin(T)
        @test reverse(reverse(T(1):T(10))) == T(1):T(10)
        @test reverse(reverse(typemin(T):typemax(T))) == typemin(T):typemax(T)
        @test reverse(reverse(typemin(T):2:typemax(T))) == typemin(T):2:typemax(T)
        @test reverse(StepRangeLen(T(1), T(2), 3)) == T[5, 3, 1]
    end
    @testset "reverse with a step of typemin($T)" for T in (Int8, Int16, Int32, Int64, Int128)
        s = typemin(T)
        @test_throws OverflowError reverse(T(0):s:s)
        @test_throws OverflowError sort(T(0):s:s)
        # The negated step does not matter for less than two elements
        @test reverse(T(3):s:T(3)) === T(3):s:T(3)
        @test isempty(reverse(T(3):s:T(5)))
    end
    @test_throws OverflowError reverse(1000:Int8(-128):0)
    @testset "intersect" begin
        @test intersect(1:5, 2:3) === 2:3
        @test intersect(-3:5, 2:8) === 2:5
        @test intersect(-8:-3, -8:-3) === -8:-3
        @test intersect(1:5, 5:13) === 5:5
        @test isempty(intersect(-8:-3, -2:2))
        @test isempty(intersect(-3:7, 2:1))
        @test intersect(-8:-3, -2:2) === -2:-3
        @test intersect(-3:7, 2:1) === 2:1
        @testset "unsigned and signed unit ranges" begin
            @test intersect(UInt(1):UInt(10), -5:5) === UInt(1):UInt(5)
            # The type of the result can't represent the negative end
            @test intersect(UInt(3):UInt(10), -5:-1) === UInt(3):UInt(2)
            @test intersect(-5:-1, UInt(3):UInt(10)) === UInt(3):UInt(2)
            @test intersect(UInt(0):UInt(10), -5:-1) === UInt(1):UInt(0)
            @test intersect(UInt(0):UInt(10), 0:-1) === UInt(1):UInt(0)
            @test intersect(Base.OneTo(UInt(5)), Int8(-5):Int8(-1)) === UInt(1):UInt(0)
            # Here it can
            @test intersect(0x00:0x05, -5:-1) === 0:-1
            for U in (UInt8, UInt, UInt128), S in (Int8, Int, Int128)
                rs = (U(a):U(b) for a in (0, 1, 50, 127), b in (0, 1, 50, 127))
                ss = (S(a):S(b) for a in (-128, -1, 0, 1, 50), b in (-128, -1, 0, 1, 50))
                @test all(Iterators.product(rs, ss)) do (r, s)
                    i = intersect(r, s)
                    i isa UnitRange{promote_type(U, S)} && i == intersect(s, r) == filter(in(s), collect(r))
                end
            end
        end
        @test intersect(1:11, -2:3:15) === 1:3:10
        @test intersect(1:11, -2:2:15) === 2:2:10
        @test intersect(1:11, -2:1:15) === 1:1:11
        @test intersect(1:11, 15:-1:-2) === 1:1:11
        @test intersect(1:11, 15:-4:-2) === 3:4:11
        @test intersect(-20:-5, -10:3:-2) === -10:3:-7
        @test isempty(intersect(-5:5, -6:13:20))
        @test isempty(intersect(1:11, 15:4:-2))
        @test isempty(intersect(11:1, 15:-4:-2))
        @test intersect(-5:5, 1 .+ 0 .* (1:3)) == 1:1
        @test isempty(intersect(-5:5, 6 .+ 0 .* (1:3)))
        @test intersect(-15:4:7, -10:-2) === -7:4:-3
        @test intersect(13:-2:1, -2:8) === 7:-2:1
        @test isempty(intersect(13:2:1, -2:8))
        @test isempty(intersect(13:-2:1, 8:-2))
        @test intersect(5 .+ 0 .* (1:4), 2:8) == 5:5
        @test isempty(intersect(5 .+ 0 .* (1:4), -7:3))
        @test intersect(0:3:24, 0:4:24) === 0:12:24
        @test intersect(0:4:24, 0:3:24) === 0:12:24
        @test intersect(0:3:24, 24:-4:0) === 0:12:24
        @test intersect(24:-3:0, 0:4:24) === 24:-12:0
        @test intersect(24:-3:0, 24:-4:0) === 24:-12:0
        @test intersect(1:3:24, 0:4:24) === 4:12:16
        @test intersect(0:6:24, 0:4:24) === 0:12:24
        @test isempty(intersect(1:6:2400, 0:4:2400))
        @test intersect(-51:5:100, -33:7:125) === -26:35:79
        @test intersect(-51:5:100, -32:7:125) === -11:35:94
        @test intersect(0:6:24, 6 .+ 0 .* (0:4:24)) == 6:6:6
        @test intersect(12 .+ 0 .* (0:6:24), 0:4:24) == 12:12 # forms StepRangeLen(12, 0, 5)
        @test isempty(intersect(6 .+ 0 .* (0:6:24), 0:4:24))
        @test intersect(-10:3:24, -10:3:24) === -10:3:23
        @test isempty(intersect(-11:3:24, -10:3:24))
        @test intersect(-11:3:24, -10:3:24) === -11:3:-14
        @test intersect(typemin(Int):2:typemax(Int),1:10) === 2:2:10
        @test intersect(1:10, typemin(Int):2:typemax(Int)) === 2:2:10

        @test intersect(reverse(typemin(Int):2:typemax(Int)),typemin(Int):2:typemax(Int)) == reverse(typemin(Int):2:typemax(Int))
        @test intersect(typemin(Int):2:typemax(Int),reverse(typemin(Int):2:typemax(Int))) == typemin(Int):2:typemax(Int)

        @testset "StepRange with a step of typemin($T)" for T in (Int8, Int16, Int32, Int64, Int128)
            s = T(5):typemin(T):typemin(T)+T(5)
            for r in (1:10, T(1):T(10), 0x01:0x0a, 5:5)
                @test intersect(r, s) == intersect(s, r) == [5]
            end
            for r in (6:10, -10:4, T(1):T(4), UInt128(0):UInt128(4), 10:1)
                @test isempty(intersect(r, s))
                @test isempty(intersect(s, r))
            end
            @test isempty(intersect(1:10, T(5):typemin(T):T(6)))
            @test isempty(intersect(T(5):typemin(T):T(6), 1:10))
            # With two common elements, only the descending result can be represented
            r = typemin(T):typemax(T)
            @test intersect(s, r) === s
            @test intersect(r, s) == s
        end
        # More than two elements, as the step has a smaller type than the elements
        @test intersect(1000:Int8(-128):0, 500:800) === 744:Int8(-128):616
        @test intersect(500:700, 1000:Int8(-128):0) == [616]
        @test intersect(500:800, 1000:Int8(-128):0) === 744:Int8(-128):616

        @test intersect(UnitRange(1, 2), 3) === UnitRange(3, 2)

        # differences and multiples of the steps that don't fit in the type
        @test intersect(UInt(5):UInt(10), UInt(1):UInt(3):UInt(20)) === UInt(7):UInt(3):UInt(10)
        @test intersect(UInt(5):UInt(3):UInt(26), UInt(2):UInt(5):UInt(40)) === UInt(17):UInt(15):UInt(17)
        @test isempty(intersect(0x00:0x00, 0x01:0x01:0x00))
        @test isempty(intersect(0x00:0x00, 0x01:0x02:0x01))
        @test intersect(Int8(-100):Int8(100), Int8(-120):Int8(7):Int8(125)) == -99:7:97
        @test intersect(0x00:0xfb:0xfb, 0x00:0xf1:0xf1) == [0x00]
        @test_throws OverflowError intersect(Int8(80):Int8(-6):Int8(-124), Int8(80):Int8(-44):Int8(-96)) # its step is -132
        for T in (Int8, UInt8)
            starts = T[typemin(T), typemin(T) + 1, 0, 9, typemax(T) - 5, typemax(T)]
            steps = T <: Signed ? T[1, 6, 9, 100, -1, -6, -9, -100] : T[1, 6, 9, 100, 200]
            ranges = [StepRange(a, d, b) for a in starts for d in steps for b in starts]
            for r in ranges[1:11:end]
                @test all(ranges) do s
                    common = filter(in(s), collect(r))
                    length(common) > 1 && abs(Int(common[2]) - Int(common[1])) > typemax(T) ||
                        collect(intersect(r, s)) == common
                end
            end
            for a in starts, b in starts
                @test all(ranges) do s
                    common = filter(in(s), a:b)
                    collect(intersect(a:b, s)) == common && sort!(collect(intersect(s, a:b))) == common
                end
            end
        end
        @test intersect(UnitRange(1, 2), UnitRange(1, 5), UnitRange(3, 7), UnitRange(4, 6)) === UnitRange(4, 2)

        @test intersect(1:3, 2) === intersect(2, 1:3) === 2:2
        @test intersect(1.0:3.0, 2) == intersect(2, 1.0:3.0) == [2.0]
        @test intersect(0:2, 1.0:-1.0:0.0) == [0.0, 1.0]
        @test intersect(4:-1:0, 0.0:2.0) == [2.0, 1.0, 0.0]
        @test intersect(4:-1:0, [2, 1, 3]) == [3, 2, 1]
        @test intersect(1:typemax(Int), [3, 1]) == [1, 3]

        @test intersect(1:typemax(Int), [1, 3]) == [1, 3]
        @test intersect([1, 3], 1:typemax(Int)) == [1, 3]

        @testset "Endpoint differences that overflow (#64123, #64131)" begin
            @test isempty(intersect(Int8(-128):Int8(-125), Int8(1):Int8(1):Int8(0)))
            @test intersect(Int8(-100):Int8(100), Int8(-120):Int8(7):Int8(125)) === Int8(-99):Int8(7):Int8(97)
            @test intersect(UInt8(0):UInt8(255), Int8(-100):Int8(7):Int8(117)) === StepRange(0x05, Int8(7), 0x75)
            @test intersect(UInt(5):UInt(15), UInt(2):UInt(3):UInt(14)) === UInt(5):UInt(3):UInt(14)
            for r in (typemin(Int):3:typemax(Int), typemin(Int):1:typemax(Int))
                @test intersect(typemin(Int):typemax(Int), r) === r
            end
            # Steps that are not of the same type as the elements
            @test isempty(intersect(Int8(-95):Int8(-93), StepRange(Int8(-100), 0x0a, Int8(20))))
            @test intersect(Int8(-100):Int8(99), StepRange(Int8(-100), 200, Int8(100))) == [-100]
            @test intersect(2:7, StepRange(1, 2//1, 9)) == 3:2:7
            # A step of `typemin` cannot be negated, but is not needed for less than two elements
            step128(start, stop) = StepRange(Int8(start), typemin(Int8), Int8(stop))
            @test isempty(intersect(Int8(1):Int8(5), step128(100, -28)))
            @test intersect(Int8(-50):Int8(100), step128(100, -28)) == [100, -28]
            @test intersect(Int8(1):Int8(5), step128(3, 3)) == [3]
            @test isempty(intersect(Int8(1):Int8(5), step128(3, 5)))
            # Elements that both ranges have, for endpoints all over the range of the types
            for R in (Int8, UInt8), S in (Int8, UInt8)
                rs = (a:b for a in typemin(R):R(51):typemax(R), b in typemin(R):R(51):typemax(R))
                ss = (StepRange(a, step, b) for a in typemin(S):S(51):typemax(S), b in typemin(S):S(51):typemax(S),
                      step in Int8.((1, 7, 100, -9)))
                @test all(Iterators.product(rs, ss)) do (r, s)
                    common = filter(in(r), collect(s))
                    intersect(s, r) == common && intersect(r, s) == sort!(common)
                end
            end
        end

        @testset "Support StepRange with a non-numeric step" begin
            start = Date(1914, 7, 28)
            stop = Date(1918, 11, 11)

            @test intersect(start:Day(1):stop, start:Day(1):stop) == start:Day(1):stop
            @test intersect(start:Day(1):stop, start:Day(5):stop) == start:Day(5):stop
            @test intersect(start-Day(10):Day(1):stop-Day(10), start:Day(5):stop) ==
                start:Day(5):stop-Day(10)-mod(stop-start, Day(5))

            # `Time` wraps around at midnight (#47577)
            @test isempty(intersect(Time(0):Hour(2):Time(23), Time(1):Hour(2):Time(23)))
            @test isempty(intersect(Time(22):Hour(-2):Time(0), Time(1):Hour(2):Time(23)))
            @test intersect(Time(0):Minute(7):Time(23), Time(1):Minute(5):Time(23)) ===
                Time(1, 10):Minute(35):Time(22, 45)
            # A product of the steps and the difference of the starts does not fit in an Int64
            r = DateTime(2000):Millisecond(100_001):DateTime(2024)
            s = DateTime(2020):Millisecond(99_999):DateTime(2024)
            @test intersect(r, s) == filter(in(r), s)
            # Different types of steps
            @test intersect(Time(0):Hour(3):Time(23), Time(1):Minute(40):Time(23)) == [Time(3), Time(9), Time(15), Time(21)]
            # Steps without a common multiple, which an empty range does not need
            @test isempty(intersect(stop:Month(1):start, start:Day(1):stop))
            @test isempty(intersect(start:Day(1):stop, stop:Month(1):start))
        end

        @testset "StepRanges with values that overflow (#47577)" begin
            steprange(::Type{T}, start, step, stop) where {T} = StepRange{T,T}(start, step, stop)
            @test isempty(intersect(steprange(Int8, -56, 121, -56), steprange(Int8, 35, 62, 34)))
            @test intersect(steprange(Int8, 0, 20, 120), steprange(Int8, 40, 50, 90)) == [40]
            for T in (UInt8, UInt, UInt128)
                @test intersect(steprange(T, 0, 3, 9), steprange(T, 3, 3, 9)) === steprange(T, 3, 3, 9)
                @test intersect(steprange(T, 0, 3, 30), steprange(T, 5, 7, 26)) == [12]
                @test isempty(intersect(steprange(T, 0, 2, 8), steprange(T, 1, 2, 9)))
            end
            @test intersect(Int64(0):2:Int64(2)^60, Int64(2)^60-60:9:Int64(2)^60) === Int64(2)^60-60:18:Int64(2)^60-6
            # Steps that are coprime, and whose product overflows
            for (T, n) in ((Int64, 40), (UInt64, 40), (Int128, 100), (UInt128, 100))
                a, b = T(2)^n + T(1), T(2)^n - T(1)
                r = T(0):a:typemax(T)
                @test intersect(r, 5a-3b:b:typemax(T)-b) == [5a]
                T <: Signed && @test intersect(5a+3b:-b:T(1), r) == [5a]
                @test isempty(intersect(r, 5a-3b:b:5a-b))
            end

            # The step only has to fit if it is needed
            @test intersect(0:Int8(100):899, 0:Int8(90):899) == [0]
            @test_throws OverflowError intersect(0:Int8(100):900, 0:Int8(90):900)
            r = steprange(Int8, 5, -128, -123)
            @test intersect(r, steprange(Int8, -128, 1, 127)) === r
            @test_throws OverflowError intersect(steprange(Int8, -128, 1, 127), r)

            # Signed and unsigned ranges. An unsigned step can't give a descending result.
            u = UInt(0):UInt(1):UInt(10)
            @test intersect(10:-1:0, u) === intersect(u, 10:-1:0) === u
            @test intersect(-1:2:5, UInt(1):UInt(2):UInt(6)) === UInt(1):UInt(2):UInt(5)
            @test isempty(intersect(-1:2:5, UInt(2):UInt(2):UInt(6)))
            @test isempty(intersect(StepRange(-5, UInt(2), 5), StepRange(-4, UInt(2), 4)))

            # Compare with the common elements, for endpoints all over the range of the types
            function test_intersect(r, s)
                common = filter(in(collect(s)), collect(r))
                S = promote_type(typeof(step(r)), typeof(step(s)))
                S <: Unsigned && sort!(common)
                fits = length(common) < 2 || typemin(S) <= Int(common[2]) - Int(common[1]) <= typemax(S)
                try
                    return intersect(r, s) == common && fits
                catch e
                    return e isa OverflowError && !fits
                end
            end
            for R in (Int8, UInt8), S in (Int8, UInt8)
                ranges(T) = (steprange(T, start, step, stop)
                    for start in typemin(T):T(51):typemax(T), stop in typemin(T):T(51):typemax(T),
                        step in (T === Int8 ? (1, 7, 100, -9, -128) : (1, 7, 100, 128)))
                @test all(splat(test_intersect), Iterators.product(ranges(R), ranges(S)))
            end
        end

        @testset "Two AbstractRanges" begin
            struct DummyRange{T} <: AbstractRange{T}
                r
            end
            Base.iterate(dr::DummyRange) = iterate(dr.r)
            Base.iterate(dr::DummyRange, state) = iterate(dr.r, state)
            Base.length(dr::DummyRange) = length(dr.r)
            Base.in(x::Int, dr::DummyRange) = in(x, dr.r)
            Base.unique(dr::DummyRange) = unique(dr.r)
            r1 = DummyRange{Int}([1, 2, 3, 3, 4, 5])
            r2 = DummyRange{Int}([3, 3, 4, 5, 6])
            @test intersect(r1, r2) == [3, 4, 5]
            @test intersect(r2, r1) == [3, 4, 5]
        end
    end
    @testset "issubset" begin
        @test issubset(1:3, 1:typemax(Int)) #32461
        @test issubset(1:3, 1:3)
        @test issubset(1:3, 1:4)
        @test issubset(1:3, 0:3)
        @test issubset(1:3, 0:4)
        @test !issubset(1:5, 2:5)
        @test !issubset(1:5, 1:4)
        @test !issubset(1:5, 2:4)
        @test issubset(Base.OneTo(5), Base.OneTo(10))
        @test !issubset(Base.OneTo(10), Base.OneTo(5))
        @test issubset(1:3:10, 1:10)
        @test !issubset(1:10, 1:3:10)
        # with empty ranges
        @test issubset(2:1, 3:4) #35225
        @test issubset(2:1, 3:2)
        @test issubset(Base.OneTo(0), Base.OneTo(3))
        @test issubset(Base.OneTo(0), Base.OneTo(-3))
    end
    @testset "sort/sort!/partialsort" begin
        @test sort(UnitRange(1,2)) == UnitRange(1,2)
        @test sort!(UnitRange(1,2)) == UnitRange(1,2)
        @test sort(1:10, rev=true) == 10:-1:1
        @test sort(-3:3, by=abs) == [0,-1,1,-2,2,-3,3]
        @test partialsort(1:10, 4) == 4

        @testset "offset ranges" begin
            x = OffsetArrays.IdOffsetRange(values=4:13, indices=4:13)
            @test sort(x) === x === sort!(x)
            @test sortperm(x) == eachindex(x)
            @test issorted(x[sortperm(x)])
        end
    end
    @testset "in" begin
        for T in (Float16, Float32, Float64)
            z = zero(T)
            for a in (z, T(Inf), T(-Inf), T(NaN)), b in (z, T(Inf), T(-Inf), T(NaN)), n in (0, 2, 3)
                r = LinRange(a, b, n)
                v = collect(r)
                for x in (a, b, z)
                    @test (x in r) == (x in v)
                end
            end
            for r in (LinRange(z, 2nextfloat(z), 4), LinRange(z, one(T), 0))
                for x in (z, nextfloat(z), T(0.5))
                    @test (x in r) == (x in collect(r))
                    @test searchsorted(r, x) === searchsorted(collect(r), x)
                end
            end
        end
        a = StepRangeLen(1., Inf, 3, 2)
        @test Inf in a && -Inf in a
        for s in (-1, 1), r in (StepRangeLen{Float64}(1f0, s*1f-8, 10),
                               LinRange(0., s*nextfloat(0.), 5))
            for x in (r..., -0., prevfloat(first(r)), nextfloat(last(r)))
                @test (x in r) == (x in collect(r))
            end
        end
        for r in (LinRange(-1e308, 1e308, 3), LinRange(floatmax(Float32), -floatmax(Float32), 5))
            for x in (r..., -0.0, 1.0)
                @test (x in r) == (x in collect(r))
                rev = first(r) > last(r)
                @test searchsorted(r, x; rev) == searchsorted(collect(r), x; rev)
            end
        end
        @test 0 in UInt(0):100:typemax(UInt)
        @test last(UInt(0):100:typemax(UInt)) in UInt(0):100:typemax(UInt)
        @test -9223372036854775790 in -9223372036854775790:100:9223372036854775710
        @test -9223372036854775690 in -9223372036854775790:100:9223372036854775710
        @test -90 in -9223372036854775790:100:9223372036854775710
        @test 10 in -9223372036854775790:100:9223372036854775710
        @test 110 in -9223372036854775790:100:9223372036854775710
        @test 9223372036854775610 in -9223372036854775790:100:9223372036854775710
        @test 9223372036854775710 in -9223372036854775790:100:9223372036854775710


        @test !(3.5 in 1:5)
        @test (3 in 1:5)
        @test (3 in 5:-1:1)
        @test (3 in 3 .+ 0*(1:5))
        @test !(4 in 3 .+ 0*(1:5))
        @test 0. in (0. .* (1:10))
        @test !(0.1 in (0. .* (1:10)))

        let r = 0.0:0.01:1.0
            @test (r[30] in r)
        end
        let r = (-4*Int64(maxintfloat(Int === Int32 ? Float32 : Float64))):5
            @test (3 in r)
            @test (3.0 in r)
        end

        @test !(1 in 1:0)
        @test !(1.0 in 1.0:0.0)

        for r = (1:10, 1//1:10//1, 1:2:5, 1//2:1//2:5//2, 1.0:5.0, LinRange(1.5, 5.5, 9)),
            x = (NaN16, Inf32, -Inf64, 1//0, -1//0)
            @test !(x in r)
        end

        @test 1e40 ∉ 0:1.0 # Issue #45747
        @test 1e20 ∉ 0:1e-20:1e-20
        @test 1e20 ∉ 0:1e-20
        @test 1.0  ∉ 0:1e-20:1e-20
        @test 0.5  ∉ 0:1e-20:1e-20
        @test 1    ∉ 0:1e-20:1e-20

        @test_broken 17.0 ∈ 0:1e40 # Don't support really long ranges
    end
    @testset "in() works across types, including non-numeric types (#21728 and #45646)" begin
        @test 1//1 in 1:3
        @test 1//1 in 1.0:3.0
        @test !(5//1 in 1:3)
        @test !(5//1 in 1.0:3.0)
        @test Complex(1, 0) in 1:3
        @test Complex(1, 0) in 1.0:3.0
        @test Complex(1.0, 0.0) in 1:3
        @test Complex(1.0, 0.0) in 1.0:3.0
        @test !(Complex(1, 1) in 1:3)
        @test !(Complex(1, 1) in 1.0:3.0)
        @test !(Complex(1.0, 1.0) in 1:3)
        @test !(Complex(1.0, 1.0) in 1.0:3.0)
        @test !(π in 1:3)
        @test !(π in 1.0:3.0)
        @test !("a" in 1:3)
        @test !("a" in 1.0:3.0)
        @test !(1 in Date(2017, 01, 01):Dates.Day(1):Date(2017, 01, 05))
        @test !(Complex(1, 0) in Date(2017, 01, 01):Dates.Day(1):Date(2017, 01, 05))
        @test !(π in Date(2017, 01, 01):Dates.Day(1):Date(2017, 01, 05))
        @test !("a" in Date(2017, 01, 01):Dates.Day(1):Date(2017, 01, 05))

        # We use Ducks because of their propensity to stand in a row and because we know
        # that no additional methods (e.g. isfinite) are defined specifically for Ducks.
        struct Duck
            location::Int
        end
        Base.:+(x::Duck, y::Int) = Duck(x.location + y)
        Base.:-(x::Duck, y::Int) = Duck(x.location - y)
        Base.:-(x::Duck, y::Duck) = x.location - y.location
        Base.isless(x::Duck, y::Duck) = isless(x.location, y.location)

        @test Duck(3) ∈ Duck(1):2:Duck(5)
        @test Duck(3) ∈ Duck(5):-2:Duck(2)
        @test Duck(4) ∉ Duck(5):-2:Duck(1)
        @test Duck(4) ∈ Duck(1):Duck(5)
        @test Duck(0) ∉ Duck(1):Duck(5)
    end
    @testset "unique" begin
        struct MyStepRangeLen{T,R} <: AbstractRange{T}
           x :: R
        end
        MyStepRangeLen(s::StepRangeLen{T}) where {T} = MyStepRangeLen{T,typeof(s)}(s)
        Base.first(s::MyStepRangeLen) = first(s.x)
        Base.last(s::MyStepRangeLen) = last(s.x)
        Base.length(s::MyStepRangeLen) = length(s.x)
        Base.step(s::MyStepRangeLen) = step(s.x)
        sr = StepRangeLen(1,0,4)
        @test unique(MyStepRangeLen(sr)) == unique(sr)
    end
end
struct ReverseKey <: Real
    n::Int
end
Base.:(==)(x::ReverseKey,y::ReverseKey)=x.n==y.n
Base.:(==)(x::ReverseKey,y::Int)=x.n==y
Base.:(==)(x::Int,y::ReverseKey)=y==x
Base.hash(x::ReverseKey,h::UInt)=hash(x.n,h)
Base.isless(x::ReverseKey,y::ReverseKey)=x.n>y.n
Base.in(x::ReverseKey,r::UnitRange{Int})=x.n in r
struct IntersectionTag
    n::Int
end
Base.:(==)(x::IntersectionTag, y::Integer) = x.n == y
Base.:(==)(x::Integer, y::IntersectionTag) = y == x
Base.hash(x::IntersectionTag, h::UInt) = hash(x.n, h)

struct IntersectionBytes <: AbstractRange{UInt8} end
Base.length(::IntersectionBytes) = 3
Base.first(::IntersectionBytes) = 0x01
Base.step(::IntersectionBytes) = 0x01

struct IntersectionLookup <: AbstractRange{UInt8} end
Base.in(x::Int8, ::IntersectionLookup) = 1 <= x <= 3

struct IntersectionOutside <: Real end
Base.in(::IntersectionOutside, ::UnitRange{UInt8}) = false
Base.promote_rule(::Type{IntersectionOutside}, ::Type{UInt8}) = UInt8

@testset "range intersection promotes only matches" begin
    @test intersect(IntersectionBytes(), Int8[-1, 1])::Vector{UInt8} == [0x01]
    @test intersect(IntersectionLookup(), Int8[-1, 3, 1, 3]) == [0x03, 0x01]
    @test intersect(Int8[-1, 3, 1, 3], IntersectionLookup()) == [0x03, 0x01]
    @test isempty(intersect([IntersectionOutside()], 0x01:0x03))
    @test isempty(intersect(0x01:0x03, Any[IntersectionOutside()]))
    @test isempty(intersect(0x01:0x03, [IntersectionOutside()]))
end

# somebody else's range as the first argument: the equal elements come from the other vector
struct IntersectionSpan <: AbstractRange{Float64}; n::Int; end
Base.length(r::IntersectionSpan) = r.n
Base.first(::IntersectionSpan) = 1.0
Base.last(r::IntersectionSpan) = Float64(r.n)
Base.step(::IntersectionSpan) = 1.0
Base.getindex(r::IntersectionSpan, i::Int) = Float64(i)
@testset "intersect of a custom range and a vector of another type" begin
    for r in (intersect(IntersectionSpan(3), Any[1, 2, 3]), intersect(Any[1, 2, 3], IntersectionSpan(3)))
        @test r isa Vector{Any} && all(map(===, r, Any[1, 2, 3])) && length(r) == 3
    end
end

@testset "order of iterated range elements" begin
    order_keys = ReverseKey[ReverseKey(1), ReverseKey(2)]
    @test intersect(1:3, order_keys) == intersect([1,2,3], order_keys)
    r = LinRange(-0.0, -0.0, 2)
    v = collect(r)
    @test isequal(intersect(r, v), intersect(v, v))
    tags = IntersectionTag[IntersectionTag(0), IntersectionTag(1)]
    @test intersect(0:2, tags) == [0, 1]
    @test intersect(2:-1:0, tags) == [1, 0]
    @test intersect(typemin(Int):typemax(Int), [1, 0]) == [0, 1]
    @test intersect(0:typemax(Int), [1, 0]) == [0, 1]
    @test intersect(0:typemax(Int), Any[1, 0]) == [0, 1]
    @test intersect(1:typemax(Int), [5, nothing])::Vector{Union{Nothing,Int}} == [5]
    @test intersect(typemax(Int):-1:1, Any[3, nothing, 5, missing, 3]) == [5, 3]
    @test isempty(intersect(1:typemax(Int), StepRangeLen(1., Inf, 3)))
    descending = StepRangeLen(0., -floatmax(Float64), 5, 3)
    @test intersect(descending, StepRangeLen(1., Inf, 3, 2)) == [Inf, -Inf]
    for r in (LinRange(-nextfloat(0.), -0., 6), StepRangeLen(1., Inf, 3, 2))
        v = collect(r)
        @test isequal(intersect(r, v), intersect(v, v))
        @test isequal(intersect(v, r), intersect(v, v))
    end
end

# equal to an integer, but with a hash of its own
struct IntersectionUnhashed
    n::Int
end
Base.:(==)(x::IntersectionUnhashed, y::Integer) = x.n == y
Base.:(==)(x::Integer, y::IntersectionUnhashed) = y == x

# crutcher/verne#4198: the range gives the order, the vector the elements
@testset "intersect of a range and a vector returns the vector's elements" begin
    same(a, b) = typeof(a) === typeof(b) && length(a) == length(b) && all(map(===, a, b))
    @test same(intersect(1:2, Any[true, 2//1, pi]), Any[true, 2//1])
    @test same(intersect(Base.OneTo(2), Any[2//1, pi, true]), Any[true, 2//1])
    @test same(intersect(2:-1:1, Any[true, 2//1, pi]), Any[2//1, true])
    @test same(intersect(1:3, Any[true, 1, 1.0, pi, 3.0, 3]), Any[true, 3.0])
    @test same(intersect(1:2:9, Any[9.0, pi, true, 4]), Any[true, 9.0])
    @test same(intersect(1.0:0.5:3.0, Any[3, pi, 1//1]), Any[1//1, 3])
    @test same(intersect(LinRange(3, 1, 3), Any[1, pi, 3//1]), Any[3//1, 1])
    @test same(intersect(typemin(Int8):typemax(Int8), Any[127, -128.0, pi]), Any[-128.0, 127])
    @test same(intersect(big(1):big(3), Any[3.0, pi, true]), Any[true, 3.0])
    # what else is in the vector doesn't matter
    for x in (pi, "a", [], 7, nothing, missing, 1.0im)
        @test same(intersect(1:3, Any[3.0, x, 1//1]), Any[1//1, 3.0])
    end
    for x in (pi, "a", nothing, missing)
        @test same(intersect(1:typemax(Int), Any[3.0, x, 1//1]), Any[1//1, 3.0])
    end
    # elements of other types
    @test same(intersect(1:3, ReverseKey[ReverseKey(3), ReverseKey(1)]), Real[ReverseKey(1), ReverseKey(3)])
    @test same(intersect(1:typemax(Int), ReverseKey[ReverseKey(typemax(Int)), ReverseKey(1)]),
        Real[ReverseKey(1), ReverseKey(typemax(Int))])
    @test same(intersect(3:-1:1, Any[IntersectionTag(1), 2, IntersectionTag(3)]), Any[IntersectionTag(3), 2, IntersectionTag(1)])
    @test same(intersect(1:typemax(Int), Any[IntersectionUnhashed(3), 2, IntersectionUnhashed(1)]),
        Any[IntersectionUnhashed(1), 2, IntersectionUnhashed(3)])
    @test same(intersect(1:100_000, Any[IntersectionTag(90_000), IntersectionTag(80_000)]),
        Any[IntersectionTag(80_000), IntersectionTag(90_000)])
    @test same(intersect(1//1:1//1:10^15//1, Any[2.0^40, pi, true]), Any[true, 2.0^40])
    @test same(intersect('a':'e', ['d', 'a', 'z']), ['a', 'd'])
    @test same(intersect('e':-1:'a', Any['a', 'd', 1]), Any['d', 'a'])
end

@testset "indexing range with empty range (#4309)" begin
    @test (@inferred (3:6)[5:4]) === 7:6
    @test_throws BoundsError (3:6)[5:5]
    @test_throws BoundsError (3:6)[5]
    @test (@inferred (0:2:10)[7:6]) === 12:2:11
    @test_throws BoundsError (0:2:10)[7:7]
    @test_throws OverflowError (typemin(Int):typemin(Int)+5)[1:0]
    @test_throws OverflowError (UInt8(0):UInt8(10))[1:0]
    @test_throws OverflowError (typemin(Int):typemin(Int)+5)[1:1:0]
    @test_throws OverflowError (UInt(0):UInt(1):UInt(10))[1:0]
    @test_throws OverflowError (typemax(Int):-1:typemax(Int)-5)[1:0]
    @test (Date(2000):Day(1):Date(2001))[1:0] === Date(2000):Day(1):Date(1999, 12, 31)

    for start in [true], stop in [true, false]
        @test (@inferred (start:stop)[1:0]) === true:false
    end
    @test (@inferred (true:false)[true:false]) == true:false

    @testset "issue #40760" begin
        empty_range = 1:0
        r = range(false, length = 0)
        @test r isa UnitRange && first(r) == 0 && last(r) == -1
        r = (true:true)[empty_range]
        @test r isa UnitRange && first(r) == true && last(r) == false
        @testset for r in Any[true:true, true:true:true, 1:2, 1:1:2]
            @test (@inferred r[1:0]) isa AbstractRange
            @test r[1:0] == empty_range
            @test (@inferred r[1:1:0]) isa AbstractRange
            @test r[1:1:0] == empty_range
        end
    end
end
# indexing with negative ranges (#8351)
for a=AbstractRange[3:6, 0:2:10], b=AbstractRange[0:1, 2:-1:0]
    @test_throws BoundsError a[b]
end

# avoiding intermediate overflow (#5065)
@test length(1:4:typemax(Int)) == div(typemax(Int), 4) + 1
@test checked_length(1:4:typemax(Int)) == div(typemax(Int), 4) + 1 # computed exactly in modulo arithmetic

@testset "overflow in length" begin
    Tset = Int === Int64 ? (Int, UInt, Int128, UInt128) :
                           (Int, UInt, Int64, UInt64, Int128, UInt128)
    for T in Tset
        @test length(zero(T):typemax(T)) == typemin(T)
        @test length(typemin(T):typemax(T)) == T(0)
        @test length(zero(T):one(T):typemax(T)) == typemin(T)
        @test length(typemin(T):one(T):typemax(T)) == T(0)
        @test length(StepRange{T,BigInt}(zero(T), 1, typemax(T))) == typemin(T)
        @test length(StepRange{T,BigInt}(typemin(T), 1, typemax(T))) == T(0)
        @test_throws OverflowError checked_length(zero(T):typemax(T))
        @test_throws OverflowError checked_length(typemin(T):typemax(T))
        @test_throws OverflowError checked_length(zero(T):one(T):typemax(T))
        @test_throws OverflowError checked_length(typemin(T):one(T):typemax(T))
        @test length(one(T):typemax(T)) == checked_length(one(T):typemax(T)) == typemax(T)
        if T <: Signed
            @test length(-one(T):typemax(T)-one(T)) == typemin(T)
            @test length(-one(T):one(T):typemax(T)-one(T)) == typemin(T)
            @test length(-one(T):typemax(T)) == typemin(T) + T(1)
            @test length(zero(T):typemin(T):typemin(T)) == 2
            @test length(one(T):typemin(T):typemin(T)) == 2
            @test length(typemax(T):typemin(T):typemin(T)) == 2
            @test length(-one(T):typemin(T):typemin(T)) == 1
            @test length(zero(T):typemin(T):zero(T)) == 1
            @test length(zero(T):typemin(T):one(T)) == 0
            @test_throws OverflowError checked_length(-one(T):typemax(T)-one(T))
            @test_throws OverflowError checked_length(-one(T):one(T):typemax(T)-one(T))
            @test_throws InexactError checked_length(zero(T):typemin(T):typemin(T)) == 2 # this can be improved
            @test_throws InexactError checked_length(one(T):typemin(T):typemin(T)) == 2 # this can  be improved
            @test_throws InexactError checked_length(typemax(T):typemin(T):typemin(T)) == 2 # this can  be improved
        end
    end
end

# A number type with the overflow behavior of `UInt8`. Conversion to `Integer` returns an
# `Int32`, i.e., a type with different `typemin`/`typemax`. See  #41479
struct OverflowingReal <: Real
    val::UInt8
end
OverflowingReal(x::OverflowingReal) = x
Base.:<(x::OverflowingReal, y::OverflowingReal) = x.val < y.val
Base.:(==)(x::OverflowingReal, y::OverflowingReal) = x.val == y.val
Base.:<=(x::OverflowingReal, y::OverflowingReal) = x.val <= y.val
Base.:+(x::OverflowingReal, y::OverflowingReal) = OverflowingReal(x.val + y.val)
Base.:-(x::OverflowingReal, y::OverflowingReal) = OverflowingReal(x.val - y.val)
Base.round(x::OverflowingReal, ::RoundingMode) = x
Base.Integer(x::OverflowingReal) = Int32(x.val)
@test length(OverflowingReal(1):OverflowingReal(0)) == 0

@testset "loops involving typemin/typemax" begin
    n = 0
    s = 0
    # loops ending at typemax(Int)
    for i = (typemax(Int)-1):typemax(Int)
        s += 1
        @test s <= 2
    end
    @test s == 2

    s = 0
    for i = (typemax(Int)-2):(typemax(Int)-1)
        s += 1
        @test s <= 2
    end
    @test s == 2

    s = 0
    for i = typemin(Int):(typemin(Int)+1)
        s += 1
        @test s <= 2
    end
    @test s == 2

    # loops covering the full range of integers
    s = 0
    for i = typemin(UInt8):typemax(UInt8)
        s += 1
    end
    @test s == 256

    s = 0
    for i = typemin(UInt):typemax(UInt)
        i == 10 && break
        s += 1
    end
    @test s == 10

    s = 0
    for i = typemin(UInt8):one(UInt8):typemax(UInt8)
        s += 1
    end
    @test s == 256

    s = 0
    for i = typemin(UInt):1:typemax(UInt)
        i == 10 && break
        s += 1
    end
    @test s == 10

    # loops past typemax(Int)
    n = 0
    s = Int128(0)
    for i = typemax(UInt64)-2:typemax(UInt64)
        n += 1
        s += i
    end
    @test n == 3
    @test s == 3*Int128(typemax(UInt64)) - 3

    # loops over empty ranges
    s = 0
    for i = 0xff:0x00
        s += 1
    end
    @test s == 0

    s = 0
    for i = Int128(typemax(Int128)):Int128(typemin(Int128))
        s += 1
    end
    @test s == 0
end

@testset "sums of ranges" begin
    @test sum(1:100) == 5050
    @test sum(0:100) == 5050
    @test sum(-100:100) == 0
    @test sum(0:2:100) == 2550
end
@testset "overflowing sums (see #5798)" begin
    if Sys.WORD_SIZE == 64
        @test sum(Int128(1):10^18) == div(10^18 * (Int128(10^18)+1), 2)
        @test sum(Int128(1):10^18-1) == div(10^18 * (Int128(10^18)-1), 2)
    else
        @test sum(Int64(1):10^9) == div(10^9 * (Int64(10^9)+1), 2)
        @test sum(Int64(1):10^9-1) == div(10^9 * (Int64(10^9)-1), 2)
    end
end
@testset "Tricky sums of StepRangeLen #8272" begin
    @test sum(10000.:-0.0001:0) == 5.00000005e11
    @test sum(0:0.001:1) == 500.5
    @test sum(0:0.000001:1) == 500000.5
    @test sum(0:0.1:10) == 505.
end
@testset "sum(::StepRangeLen) includes the low word of the step contribution" begin
    # the low part `s_lo` of the step sum used to be dropped, giving a 1-2 ULP error
    # (e.g. 43.65000000000001 instead of 43.65)
    @test sum(range(-3.5, 4.4, length=97)) == 43.65
    @test sum(range(-3.5, 4.4, length=97)) == Float64(sum(big, range(-3.5, 4.4, length=97)))
end
@testset "broadcasted operations with scalars" for T in (Int, UInt, Int128)
    @test broadcast(-, T(1):3, 2) === T(1)-2:1
    @test broadcast(-, T(1):3, 0.25) === range(T(1)-0.25, length=T(3)) == T(1)-0.25:3-0.25
    @test broadcast(+, T(1):3) === T(1):3
    @test broadcast(+, T(1):3, 2) === T(3):5
    @test broadcast(+, T(1):3, 0.25) === range(T(1)+0.25, length=T(3)) == T(1)+0.25:3+0.25
    @test broadcast(+, T(1):2:6, 1) === T(2):2:6
    @test broadcast(+, T(1):2:6, 0.3) === range(T(1)+0.3, step=2, length=T(3)) == T(1)+0.3:2:5+0.3
    @test broadcast(-, T(1):2:6, 1) === T(0):2:4
    @test broadcast(-, T(1):2:6, 0.3) === range(T(1)-0.3, step=2, length=T(3)) == T(1)-0.3:2:5-0.3
    is_unsigned = T <: Unsigned
    @test length(broadcast(-, T(1):3, 2)) === length(T(1)-2:T(3)-2) === (is_unsigned ? T(0) : T(3))
    @test broadcast(-, T(1):3) == -T(1):-1:-T(3)
    @test broadcast(-, 2, T(1):3) == T(1):-1:-T(1)
end
@testset "negating a step of typemin($T)" for T in (Int8, Int16, Int32, Int64, Int128)
    s = typemin(T)
    r = T(5):s:s+T(5)
    @test_throws OverflowError (-r)
    @test_throws OverflowError (.-r)
    @test_throws OverflowError (T(0) .- r)
    @test_throws OverflowError ((T(1)//T(2)) .- r)
    # The step of the result is a float
    @test 1.5 .- r == 1.5 .- Vector(r)
    @test π .- r == π .- Vector(r)
    # The elements of the result wrap around, and differ by `typemin` again
    @test T(7) .- r == T(7) .- Vector(r)
    @test -(T(0):s:s) == .-(T(0):s:s) == T(0) .- (T(0):s:s) == [T(0), s]
    # Fewer than two elements don't need the negated step
    for start in (T(-1), T(0), T(5)), x in (T(0), T(7), s, typemax(T), 1.5)
        r1 = start:s:start
        @test -r1 == .-r1 == [-start]
        @test x .- r1 == [x - start]
        r0 = start:s:T(6)
        @test isempty(r0) && isempty(-r0) && isempty(.-r0) && isempty(x .- r0)
        @test typeof(-r0) === typeof(-r1) && typeof(x .- r0) === typeof(x .- r1)
    end
end
@testset "negating a step of typemin of a smaller type than the elements" begin
    r = 1000:Int8(-128):0
    @test_throws OverflowError (-r)
    @test_throws OverflowError (.-r)
    @test_throws OverflowError (7 .- r)
    @test 0.5 .- r == 0.5 .- Vector(r)
end
@testset "subtracting a range with an integer step from a float" begin
    # The negated step doesn't fit into the signed type
    @test 1.5 .- StepRange(0x00, 0x82, 0x82) == [1.5, -128.5]
    # A `BigInt` step makes the result a range of `BigFloat`s, as for `.+`
    r = StepRange(1, big(2), 5)
    @test eltype(1.5 .- r) === eltype(1.5 .+ r) === BigFloat
    @test 1.5 .- r == [0.5, -1.5, -3.5]
end
@testset "operations between ranges and arrays" for T in (Int, UInt, Int128)
    @test all(([T(1):5;] + (T(5):-1:1)) .=== T(6))
    @test all(((T(5):-1:1) + [T(1):5;]) .=== T(6))
    @test all(([T(1):5;] - (T(1):5)) .=== T(0))
    @test all(((T(1):5) - [T(1):5;]) .=== T(0))
end
@testset "issue #32442: Broadcasting over views with non-`Int` indices" begin
    a=rand(UInt32,20)
    c=rand(UInt64,5)
    @test reinterpret(UInt64,view(a,UInt64.(11:20))) .- c ==
          reinterpret(UInt64,view(a,(11:20))) .- c ==
          reinterpret(UInt64,view(a,(UInt64(11):UInt64(20)))) .- c ==
          copy(reinterpret(UInt64,view(a,(UInt64(11):UInt64(20))))) .- c

    @test view(a,(Int32(11):Int32(20))) .+ [1] == a[11:20] .+ 1
end
@testset "tricky floating-point ranges" begin
    for (start, step, stop, len) in ((1, 1, 3, 3), (0, 1, 3, 4),
                                    (3, -1, -1, 5), (1, -1, -3, 5),
                                    (0, 1, 10, 11), (0, 7, 21, 4),
                                    (0, 11, 33, 4), (1, 11, 34, 4),
                                    (0, 13, 39, 4), (1, 13, 40, 4),
                                    (11, 11, 33, 3), (3, 1, 11, 9),
                                    (0, 10, 55, 0), (0, -1, 5, 0), (0, 10, 5, 0),
                                    (0, 1, 5, 0), (0, -10, 5, 0), (0, -10, 0, 1),
                                    (0, -1, 1, 0), (0, 1, -1, 0), (0, -1, -10, 11))
        r = start/10:step/10:stop/10
        a = Vector(start:step:stop)./10
        ra = Vector(r)

        @test r == a
        @test isequal(r, a)

        @test r == ra
        @test isequal(r, ra)

        @test hash(r) == hash(a)
        @test hash(r) == hash(ra)

        if len > 0
            l = range(start/10, stop=stop/10, length=len)
            la = Vector(l)

            @test a == l
            @test r == l
            @test isequal(a, l)
            @test isequal(r, l)

            @test l == la
            @test isequal(l, la)

            @test hash(l) == hash(a)
            @test hash(l) == hash(la)
        end
    end

    @test 1.0:1/49:27.0 == range(1.0, stop=27.0, length=1275) == [49:1323;]./49
    @test isequal(1.0:1/49:27.0, range(1.0, stop=27.0, length=1275))
    @test isequal(1.0:1/49:27.0, Vector(49:1323)./49)
    @test hash(1.0:1/49:27.0) == hash(range(1.0, stop=27.0, length=1275)) == hash(Vector(49:1323)./49)

    @test [prevfloat(0.1):0.1:0.3;] == [prevfloat(0.1), 0.2, 0.3]
    @test [nextfloat(0.1):0.1:0.3;] == [nextfloat(0.1), 0.2]
    @test [prevfloat(0.0):0.1:0.3;] == [prevfloat(0.0), 0.1, 0.2]
    @test [nextfloat(0.0):0.1:0.3;] == [nextfloat(0.0), 0.1, 0.2]
    @test [0.1:0.1:prevfloat(0.3);] == [0.1, 0.2]
    @test [0.1:0.1:nextfloat(0.3);] == [0.1, 0.2, nextfloat(0.3)]
    @test [0.0:0.1:prevfloat(0.3);] == [0.0, 0.1, 0.2]
    @test [0.0:0.1:nextfloat(0.3);] == [0.0, 0.1, 0.2, nextfloat(0.3)]
    @test [0.1:prevfloat(0.1):0.3;] == [0.1, 0.2, 0.3]
    @test [0.1:nextfloat(0.1):0.3;] == [0.1, 0.2]
    @test [0.0:prevfloat(0.1):0.3;] == [0.0, prevfloat(0.1), prevfloat(0.2), 0.3]
    @test [0.0:nextfloat(0.1):0.3;] == [0.0, nextfloat(0.1), nextfloat(0.2)]
end

function loop_range_values(::Type{T}) where T
    for a = -5:25,
        s = [-5:-1; 1:25; ],
        d = 1:25,
        n = -1:15

        denom = convert(T, d)
        strt = convert(T, a)/denom
        Δ     = convert(T, s)/denom
        stop  = convert(T, (a + (n - 1) * s)) / denom
        vals  = T[a:s:(a + (n - 1) * s); ] ./ denom
        r = strt:Δ:stop
        @test [r;] == vals
        @test [range(strt, stop=stop, length=length(r));] == vals
        n = length(r)
        @test [r[1:n];] == [r;]
        @test [r[2:n];] == [r;][2:end]
        @test [r[1:3:n];] == [r;][1:3:n]
        @test [r[2:2:n];] == [r;][2:2:n]
        @test [r[n:-1:2];] == [r;][n:-1:2]
        @test [r[n:-2:1];] == [r;][n:-2:1]
    end
end

@testset "issue #7420 for type $T" for T = (Float32, Float64,) # BigFloat),
    loop_range_values(T)
end

@testset "issue #20373 (unliftable ranges with exact end points)" begin
    @test [3*0.05:0.05:0.2;]    == [range(3*0.05, stop=0.2, length=2);]   == [3*0.05,0.2]
    @test [0.2:-0.05:3*0.05;]   == [range(0.2, stop=3*0.05, length=2);]   == [0.2,3*0.05]
    @test [-3*0.05:-0.05:-0.2;] == [range(-3*0.05, stop=-0.2, length=2);] == [-3*0.05,-0.2]
    @test [-0.2:0.05:-3*0.05;]  == [range(-0.2, stop=-3*0.05, length=2);] == [-0.2,-3*0.05]
end

function range_fuzztests(::Type{T}, niter, nrange) where {T}
    for i = 1:niter, n in nrange
        strt, Δ = randn(T), randn(T)
        Δ == 0 && continue
        stop = strt + (n-1)*Δ
        # `n` is not necessarily unique s.t. `strt + (n-1)*Δ == stop`
        # so test that `length(strt:Δ:stop)` satisfies this identity
        # and is the closest value to `(stop-strt)/Δ` to do so
        lo = hi = n
        while strt + (lo-1)*Δ == stop; lo -= 1; end
        while strt + (hi-1)*Δ == stop; hi += 1; end
        m = clamp(round(Int, (stop-strt)/Δ) + 1, lo+1, hi-1)
        r = strt:Δ:stop
        @test m == length(r)
        @test strt == first(r)
        @test Δ == step(r)
        # potential floating point error:
        #   stop = strt + (n-1)*Δ
        #      *          error <= eps((n-1)*Δ)/2 <= abs((n-1)*Δ)/2 * eps(T)
        #      +          error <= eps(stop)/2    <= abs(stop)/2    * eps(T)
        #   last(r)
        #     rat(strt)   error <= eps(strt)/2    <= abs(strt)/2    * eps(T)
        #     rat(Δ)      error <= (n-1)*eps(Δ)/2 <= abs((n-1)*Δ)/2 * eps(T)
        #     T(...)      error <= eps(last(r))/2 <= abs(stop)/2    * eps(T)
        @test stop ≈ last(r) atol = (abs(strt)/2 + (n-1)*abs(Δ) + abs(stop)) * eps(T)
        l = range(strt, stop=stop, length=n)
        @test n == length(l)
        @test strt == first(l)
        @test stop == last(l)
    end
end
@testset "range fuzztests for $T" for T = (Float32, Float64,)
    range_fuzztests(T, 2^15, 1:5)
end

@testset "Inexact errors on 32 bit architectures. #22613" begin
    @test first(range(log(0.2), stop=log(10.0), length=10)) == log(0.2)
    @test last(range(log(0.2), stop=log(10.0), length=10)) == log(10.0)
end

@testset "ranges with a step much smaller than the endpoints (#58138)" begin
    for x in (0.7071067811865475, 1.0, 2.0^53 - 1), a in (x, -x), len in (1450, 10^6)
        for (start, stop) in ((a, nextfloat(a)), (nextfloat(a), a))
            r = range(start, stop; length=len)
            @test length(r) == len
            @test first(r) == r[len÷4] == start
            @test last(r) == r[3len÷4] == stop
        end
    end
    # integers that are equal when converted to Float64
    @test range(Int64(10)^16, Int64(10)^16 + 1; length=5) == fill(1.0e16, 5)
end

@testset "integer endpoints wider than the range length" begin
    x = Int128(1) << 126
    @test collect(range(x, x+1; length=3)) == fill(2.0^126, 3)
    @test collect(range(-x, x; length=UInt(3))) == [-2.0^126, 0.0, 2.0^126]
    y = UInt128(1) << 127
    @test collect(range(zero(y), y; length=UInt(2))) == [0.0, 2.0^127]
    @test collect(range(y, zero(y); length=UInt(2))) == [2.0^127, 0.0]
    # Both factors fit in UInt64, but their product can exceed typemax(Int128).
    a, b = UInt64(3) << 62, UInt64(7) << 61
    for (start, stop) in ((a, b), (b, a))
        r = range(start, stop; length=typemax(UInt64))
        @test (first(r), last(r)) == (Float64(start), Float64(stop))
    end
end

@testset "float ranges with unsigned numbers (#57113)" begin
    for T in (Float32, Float64), L in (UInt32, UInt64, UInt128)
        for f in (n -> range(T(0.1), T(5); length=n), n -> range(-1, T(1); length=n),
                  n -> range(-T(pi), T(1); length=n), n -> range(T(1), -T(pi); length=n),
                  n -> range(T(-1); step=T(0.5), length=n), n -> range(; stop=1, step=T(0.5), length=n))
            r, u = f(101), f(L(101))
            v = collect(r)
            @test collect(u) == v
            @test (first(u), step(u), last(u)) === (first(r), step(r), last(r))
            @test sum(u) === sum(r)
            @test collect(reverse(u)) == reverse(v)
            @test collect(u .+ u) == collect(r .+ r)
            for (i, j) in ((1, 3), (40, 60), (99, 101)), I in (Int, L)
                @test collect(u[I(i):I(j)]) == collect(r[i:j])
                @test collect(u[I(i):I(2):I(j)]) == collect(r[i:2:j])
                @test collect(u[I(j):-1:I(i)]) == collect(r[j:-1:i])
            end
        end
    end
    # the length of a range of `UInt`s is a `UInt`, too (#64191)
    r = UInt(1):UInt(2):UInt(5)
    @test r .- 2.0 == [-1.0, 1.0, 3.0]
    @test 2.0 .- r == [1.0, -1.0, -3.0]
    @test -2.0 .* r == [-2.0, -6.0, -10.0]
    @test r ./ -2.0 == [-0.5, -1.5, -2.5]
    @test r .* (1//2) == [1//2, 3//2, 5//2]
    # differences of indices that only fit in an unsigned type
    @test last(range(0.0, 1.0; length=typemax(UInt))) == 1.0
    @test range(-1.0, 1.0; length=typemax(UInt))[[begin, end]] == [-1.0, 1.0]
    # unsigned endpoints
    @test range(UInt(1), UInt(5); length=5) == range(UInt(1), UInt(5); length=UInt(5)) == 1.0:5.0
    @test range(UInt(5), UInt(1); length=3) == 5.0:-2.0:1.0
end

@testset "ranges with very small endpoints for type $T" for T = (Float32, Float64)
    z = zero(T)
    u = eps(z)
    @test first(range(u, stop=u, length=0)) == u
    @test last(range(u, stop=u, length=0)) == u
    @test first(range(-u, stop=u, length=0)) == -u
    @test last(range(-u, stop=u, length=0)) == u
    @test [range(-u, stop=u, length=0);] == []
    @test [range(-u, stop=-u, length=1);] == [-u]
    @test [range(-u, stop=u, length=2);] == [-u,u]
    @test [range(-u, stop=u, length=3);] == [-u,0,u]
    @test first(range(-u, stop=-u, length=0)) == -u
    @test last(range(-u, stop=-u, length=0)) == -u
    @test first(range(u, stop=-u, length=0)) == u
    @test last(range(u, stop=-u, length=0)) == -u
    @test [range(u, stop=-u, length=0);] == []
    @test [range(u, stop=u, length=1);] == [u]
    @test [range(u, stop=-u, length=2);] == [u,-u]
    @test [range(u, stop=-u, length=3);] == [u,0,-u]
    v = range(-u, stop=u, length=12)
    @test length(v) == 12
    @test [-3u:u:3u;] == [range(-3u, stop=3u, length=7);] == [-3:3;].*u
    @test [3u:-u:-3u;] == [range(3u, stop=-3u, length=7);] == [3:-1:-3;].*u
end

@testset "range with very large endpoints for type $T" for T = (Float32, Float64)
    largeint = Int(min(maxintfloat(T), typemax(Int)))
    a = floatmax()
    for i = 1:5
        @test [range(a, stop=a, length=1);] == [a]
        @test [range(-a, stop=-a, length=1);] == [-a]
        b = floatmax()
        for j = 1:5
            @test [range(-a, stop=b, length=0);] == []
            @test [range(-a, stop=b, length=2);] == [-a,b]
            @test [range(-a, stop=b, length=3);] == [-a,(b-a)/2,b]
            @test [range(a, stop=-b, length=0);] == []
            @test [range(a, stop=-b, length=2);] == [a,-b]
            @test [range(a, stop=-b, length=3);] == [a,(a-b)/2,-b]
            for c = largeint-3:largeint
                s = range(-a, stop=b, length=c)
                @test first(s) == -a
                @test last(s) == b
                @test length(s) == c
                s = range(a, stop=-b, length=c)
                @test first(s) == a
                @test last(s) == -b
                @test length(s) == c
            end
            b = prevfloat(b)
        end
        a = prevfloat(a)
    end
    @test (1:2:3)[StepRangeLen{Bool}(true,-1,2)] == [1]
end

# issue #20380
let r = LinRange(1,4,4)
    @test isa(r[1:4], LinRange)
end

@testset "range with 1 or 0 elements (whose step length is NaN)" begin
    @test issorted(range(1, stop=1, length=0))
    @test issorted(range(1, stop=1, length=1))
end
@testset "sorting a range whose length overflows" begin
    r = typemax(Int):-1:typemin(Int)
    @test !issorted(r)
    @test sort(r) == typemin(Int):1:typemax(Int)
end
# near-equal ranges
@test 0.0:0.1:1.0 != 0.0f0:0.1f0:1.0f0

# comparing and hashing ranges
@testset "comparing and hashing ranges" begin
    Rs = AbstractRange[1:1, 1:1:1, 1:2, 1:1:2,
                       map(Int32,1:3:17), map(Int64,1:3:17), 1:0, 1:-1:0, 17:-3:0,
                       0.0:0.1:1.0, map(Float32,0.0:0.1:1.0),map(Float32,LinRange(0.0, 1.0, 11)),
                       1.0:eps():1.0 .+ 10eps(), 9007199254740990.:1.0:9007199254740994,
                       range(0, stop=1, length=20), map(Float32, range(0, stop=1, length=20)),
                       3:2, 5:-2:7, range(0.0, step=2.0, length=0), 3//2:3//2:0//1, LinRange(2,3,0),
                       Base.OneTo(1), 1:1, 1:-3:1, 1//1:1//3:1//1, range(1.0, step=2.5, length=1),
                       LinRange(1,1,1), LinRange(1,1,2), StepRangeLen(1, 0, 2), StepRangeLen(1, 0, 3)]
    for r in Rs
        local r
        ar = Vector(r)
        @test r == ar
        @test isequal(r,ar)
        @test hash(r) == hash(ar)
        for s in Rs
            as = Vector(s)
            @test isequal(r,s) == (hash(r)==hash(s))
            @test (r==s) == (ar==as)
        end
    end
end

@testset "StepRangeLen equality with missing values" begin
    r = StepRangeLen(missing, 1, 2)
    s = StepRangeLen(missing, 1, 2, 2)
    @test (r == s) === (s == r) === missing
    @test (r == StepRangeLen(0, 1, 2)) === missing
    @test r != StepRangeLen(missing, 1, 1)
    @test StepRangeLen(missing, 1, 0) == StepRangeLen(0, 1, 0)
    # A definite mismatch after an unknown comparison still decides the result.
    @test StepRangeLen([missing, 0], [0, 1], 2) != StepRangeLen([missing, 0], [0, 2], 2)
end

@testset "comparing ranges that differ only between their ends" begin
    for (r, s) in [(0:1/24:365-1/48-0.001, 0:1/24:365-1/48),
                   # Float64 is enough to compute the elements of Float32 ranges
                   (StepRangeLen{Float32}(0.0, 0.1, 1001), StepRangeLen{Float32}(0.0, 0.1*(1+1e-8), 1001)),
                   # the same step, but another reference
                   (StepRangeLen(0.0, 0.1, 11), StepRangeLen(0.5, 0.1, 11, 6)),
                   (StepRangeLen(0.0, 0.1, 11), StepRangeLen{Float64,Float64,Float64,Int128}(0.5, 0.1, 11, 6))]
        @test first(r) == first(s) && step(r) == step(s) && last(r) == last(s) && length(r) == length(s)
        @test collect(r) != collect(s)
        @test r != s
        @test s != r
        @test r == r == copy(r) == collect(r)
        @test s == s == copy(s) == collect(s)
    end
    # equal elements from another reference or step
    @test 0.0:0.5:5.0 == StepRangeLen(0.0, 0.5, 11) == StepRangeLen(2.5, 0.5, 11, 6)
    @test StepRangeLen(1e16, 0.1, 3) == StepRangeLen(1e16, 0.2, 3)
    @test StepRangeLen(2, 0, 3) == StepRangeLen(2, 0, 3, 2) != StepRangeLen(2, 0, 4)
    @test 1:2:5 == StepRangeLen(3, 2, 3, 2) == 1:2:5 != StepRangeLen(3, 2, 4, 2)
    # an integer range with a float step rounds, and an unsigned step can wrap around
    let r = Int64(2)^53-1:Int64(1):Int64(2)^53+2, s = StepRangeLen{Int64}(first(r), 1.0, 4)
        @test first(r) == first(s) && step(r) == step(s) && last(r) == last(s)
        @test collect(r) != collect(s)
        @test r != s
        @test s != r
    end
    @test UInt(5):-1:UInt(3) == UInt(1) .* (UInt(5):-1:UInt(3)) == UInt(5):-1:UInt(3)
    @test 0x00:0x02:0x06 != StepRangeLen(0x00, 0x02, 0) != 0x00:0x02:0x06
    # NaN is not equal to itself
    for r in (StepRangeLen(NaN, 1.0, 3), StepRangeLen(0.0, NaN, 3), StepRangeLen(0.0, Inf, 3, 2))
        @test any(isnan, r)
        @test r != r
        @test isequal(r, r)
    end
end

@testset "comparing UnitRanges and OneTo" begin
    @test 1:2:10 == 1:2:10 != 1:3:10 != 1:3:13 != 2:3:13 == 2:3:11 != 2:11
    @test 1:1:10 == 1:10 == 1:10 == Base.OneTo(10) == Base.OneTo(10)
    @test 1:10 != 2:10 != 2:11 != Base.OneTo(11)
    @test Base.OneTo(10) != Base.OneTo(11) != 1:10
    @test Base.OneTo(0) == 5:4
end
# issue #2959
@test 1.0:1.5 == 1.0:1.0:1.5 == 1.0:1.0
@test_broken 1.0:(.3-.1)/.1 == 1.0:2.0 # (this is just shy of 2.0)

@testset "length with typemin/typemax" begin
    let r = typemin(Int64):2:typemax(Int64)
        @test first(r) == typemin(Int64)
        @test last(r) == typemax(Int64) - 1
        @test length(r) == typemin(Int64)
        @test_throws OverflowError checked_length(r)
    end
    let r = typemax(Int64):-2:typemin(Int64)
        @test first(r) == typemax(Int64)
        @test last(r) == typemin(Int64) + 1
        @test length(r) == typemin(Int64)
        @test_throws OverflowError checked_length(r)
    end

    let r = typemin(Int64):3:typemax(Int64)
        @test length(r) == checked_length(r) == 6148914691236517206
    end
    let r = typemax(Int64):-3:typemin(Int64)
        @test length(r) == checked_length(r) == 6148914691236517206
    end

    for s in 3:100
        r = typemin(Int):s:typemax(Int)
        br = big(typemin(Int)):big(s):big(typemax(Int))
        @test length(r) == checked_length(r) == length(br)

        r = typemax(Int):-s:typemin(Int)
        br = big(typemax(Int)):big(-s):big(typemin(Int))
        @test length(r) == checked_length(r) == length(br)
    end

    @test length(UInt(1):UInt(1):UInt(0)) == checked_length(UInt(1):UInt(1):UInt(0)) == 0
    @test length(typemax(UInt):UInt(1):(typemax(UInt)-1)) == checked_length(typemax(UInt):UInt(1):(typemax(UInt)-1)) == 0
    @test length(typemax(UInt):UInt(2):(typemax(UInt)-1)) == checked_length(typemax(UInt):UInt(2):(typemax(UInt)-1)) == 0
    @test length((typemin(Int)+3):5:(typemin(Int)+1)) == checked_length((typemin(Int)+3):5:(typemin(Int)+1)) == 0
end

# issue #6364
@test length((1:64)*(pi/5)) == 64

@testset "issue #6973" begin
    r1 = 1.0:0.1:2.0
    r2 = 1.0f0:0.2f0:3.0f0
    r3 = 1:2:21
    @test r1 + r1 == 2*r1
    @test r1 + r2 == 2.0:0.3:5.0
    @test (r1 + r2) - r2 == r1
    @test r1 + r3 == convert(StepRangeLen{Float64}, r3) + r1
    @test r3 + r3 == 2 * r3
end

@testset "issue #7114" begin
    let r = -0.004532318104333742:1.2597349521122731e-5:0.008065031416788989
        @test length(r[1:end-1]) == length(r) - 1
        @test isa(r[1:2:end],AbstractRange) && length(r[1:2:end]) == div(length(r)+1, 2)
        @test r[3:5][2] ≈ r[4]
        @test r[5:-2:1][2] ≈ r[3]
        @test_throws BoundsError r[0:10]
        @test_throws BoundsError r[1:10000]
    end

    let r = range(1/3, stop=5/7, length=6)
        @test length(r) == 6
        @test r[1] == 1/3
        @test abs(r[end] - 5/7) <= eps(5/7)
    end

    let r = range(0.25, stop=0.25, length=1)
        @test length(r) == 1
        @test_throws ArgumentError range(0.25, stop=0.5, length=1)
    end
end

# issue #7426
@test [typemax(Int):1:typemax(Int);] == [typemax(Int)]

#issue #7484
let r7484 = 0.1:0.1:1
    @test [reverse(r7484);] == reverse([r7484;])
end

@testset "issue #7387" begin
    for r in (0:1, 0.0:1.0)
        local r
        @test [r .+ im;] == [r;] .+ im
        @test [r .- im;] == [r;] .- im
        @test [r * im;] == [r;] * im
        @test [r / im;] == [r;] / im
    end
end
# Preservation of high precision upon addition
let r = (-0.1:0.1:0.3) + broadcast(+, -0.3:0.1:0.1, 1e-12)
    @test r[3] == 1e-12
end

@testset "issue #7709" begin
    @test length(map(identity, 0x01:0x05)) == 5
    @test length(map(identity, 0x0001:0x0005)) == 5
    @test length(map(identity, UInt64(1):UInt64(5))) == 5
    @test length(map(identity, UInt128(1):UInt128(5))) == 5
end
@testset "issue #8531, issue #29801" begin
    smallint = (Int === Int64 ?
                (Int8, UInt8, Int16, UInt16, Int32, UInt32) :
                (Int8, UInt8, Int16, UInt16))
    for T in smallint
        s = typemin(T):typemax(T)
        @test length(s) === checked_length(s) === 2^(8*sizeof(T))
        s = T(10):typemax(T):T(10)
        @test length(s) === checked_length(s) === 1
        s = T(10):typemax(T):T(0)
        @test length(s) === checked_length(s) === 0
        s = T(10):typemax(T):typemin(T)
        @test length(s) === checked_length(s) === 0
    end
end

# issue #8584
@test (0:1//2:2)[1:2:3] == 0:1//1:1

# issue #12278
@test length(1:UInt(0)) == checked_length(1:UInt(0)) == 0

@testset "zip" begin
    i = 0
    x = 1:2:8
    y = 2:2:8
    xy = 1:8
    for (thisx, thisy) in zip(x, y)
        @test thisx == xy[i+=1]
        @test thisy == xy[i+=1]
    end
end

@testset "issue #9962" begin
    @test eltype(0:1//3:10) <: Rational
    @test (0:1//3:10)[1] == 0
    @test (0:1//3:10)[2] == 1//3
end
@testset "converting ranges (issue #10965)" begin
    @test promote(0:1, UInt8(2):UInt8(5)) === (0:1, 2:5)
    @test convert(UnitRange{Int}, 0:5) === 0:5
    @test convert(UnitRange{Int128}, 0:5) === Int128(0):Int128(5)

    @test promote(0:1:1, UInt8(2):UInt8(1):UInt8(5)) === (0:1:1, 2:1:5)
    @test convert(StepRange{Int,Int}, 0:1:1) === 0:1:1
    @test convert(StepRange{Int128,Int128}, 0:1:1) === Int128(0):Int128(1):Int128(1)

    @test promote(0:1:1, 2:5) === (0:1:1, 2:1:5)
    @test convert(StepRange{Int128,Int128}, 0:5) === Int128(0):Int128(1):Int128(5)
    @test convert(StepRange, 0:5) === 0:1:5
    @test convert(StepRange{Int128,Int128}, 0.:5) === Int128(0):Int128(1):Int128(5)

    @test StepRange(1:1:4) === 1:1:4
    @test StepRange{Int32}(1:1:4) === StepRange{Int32,Int}(1,1,4)

    struct MyStepRange57718{T,S} <: OrdinalRange{T,S}
        r :: StepRange{T,S}
    end
    Base.first(mr::MyStepRange57718) = first(mr.r)
    Base.last(mr::MyStepRange57718) = last(mr.r)
    Base.step(mr::MyStepRange57718) = step(mr.r)
    Base.length(mr::MyStepRange57718) = length(mr.r)

    @test StepRange(MyStepRange57718(1:1:4)) === 1:1:4
    @test StepRange{Int32}(MyStepRange57718(1:1:4)) === StepRange{Int32,Int}(1,1,4)

    @test_throws ArgumentError StepRange(1.1,1,5.1)

    @test promote(0f0:inv(3f0):1f0, 0.:2.:5.) === (0:1/3:1, 0.:2.:5.)

    @test convert(StepRangeLen{Float64}, 0:1/3:1) === 0:1/3:1
    @test convert(StepRangeLen{Float64}, 0f0:inv(3f0):1f0) === 0:1/3:1

    @test promote(0:1/3:1, 0:5) === (0:1/3:1, 0.:1.:5.)
    @test convert(StepRangeLen{Float64}, 0:5) === 0.:1.:5.
    @test convert(StepRangeLen{Float64}, 0:1:5) === 0.:1.:5.
    @test convert(StepRangeLen, 0:5) == 0:5
    @test convert(StepRangeLen, 0:1:5) == 0:1:5

    @test convert(LinRange{Float64}, 0.0:0.1:0.3) === LinRange{Float64}(0.0, 0.3, 4)
    @test convert(LinRange, 0.0:0.1:0.3) === LinRange{Float64}(0.0, 0.3, 4)
    @test convert(LinRange, 0:3) === LinRange{Int}(0, 3, 4)

    @test promote('a':'z', 1:2) === ('a':'z', 1:1:2)
    @test eltype(['a':'z', 1:2]) == (StepRange{T,Int} where T)
end

@testset "Ranges with <:Integer eltype but non-integer step (issue #32419)" begin
    @test eltype(StepRange(1, 1//1, 2)) === Int
    @test_throws ArgumentError StepRange(1, 1//2, 2)
    @test eltype(StepRangeLen{Int}(1, 1//1, 2)) === Int
    @test_throws ArgumentError StepRangeLen{Int}(1, 1//2, 2)
    @test eltype(LinRange{Int}(1, 5, 3)) === Int
    @test_throws ArgumentError LinRange{Int}(1, 5, 4)
end

@testset "extrema of a descending unsigned LinRange follow its elements" begin
    r = LinRange{UInt8}(2, 1, 2)
    @test (argmax(r), argmin(r)) == (1, 2)
end

@test length(LinRange{Int8}(typemin(Int8), typemax(Int8), big(4))) == 4
struct LinLength <: Integer
    n::Int
end
LinLength(x::LinLength) = x
Base.:<=(n::Int, x::LinLength) = n <= x.n
Base.:<(a::LinLength, b::LinLength) = a.n < b.n
Base.:-(a::LinLength, b::LinLength) = LinLength(a.n - b.n)
Base.mod(a::Int, b::LinLength) = mod(a, b.n)
Base.:/(a::Int, b::LinLength) = a / b.n
Base.iseven(a::LinLength) = iseven(a.n)
Base.:*(a::LinLength, b::Int) = a.n * b
Base.:*(a::Float64, b::LinLength) = a * b.n
Base.:-(a::LinLength, b::Int) = a.n - b
let r = LinRange{Int,LinLength}(1, 5, LinLength(3))
    @test step(r) == 2.0
    @test sum(r) == 9.0
end

struct LinIndex <: Integer
    n::Int
end
LinIndex(x::LinIndex) = x
Base.:<=(i::Int, x::LinIndex) = i <= x.n
Base.:<=(x::LinIndex, i::Int) = x.n <= i
Base.:-(a::LinIndex, b::LinIndex) = LinIndex(a.n - b.n)
Base.:/(a::LinIndex, b::Int) = a.n / b
@test LinRange{Int}(1, 5, 3)[LinIndex(2)] == 3
@test LinRange(1.0, 5.0, 3)[LinIndex(2)] == 3.0

struct LinNeedle <: Real
    n::Int
end
Base.isinteger(::LinNeedle) = true
Base.convert(::Type{Int}, x::LinNeedle) = x.n
Base.:<=(a::Int, b::LinNeedle) = a <= b.n
Base.:<=(a::LinNeedle, b::Int) = a.n <= b
@test LinNeedle(3) in LinRange{Int}(1, 5, 3)
@test LinNeedle(4) ∉ LinRange{Int}(1, 5, 3)

struct LinEndpoint <: Integer
    v::Int
end
Base.:-(a::LinEndpoint, b::LinEndpoint) = a.v - b.v
@test length(LinRange{LinEndpoint}(LinEndpoint(1), LinEndpoint(5), 3)) == 3
@test_throws ArgumentError LinRange{LinEndpoint}(LinEndpoint(1), LinEndpoint(6), 3)

@testset "LinRange{<:Integer} with ends whose difference doesn't fit in their type" begin
    for f in (step, sum), T in (UInt8, UInt)
        @test Core.Compiler.is_nothrow(Base.infer_effects(f, (LinRange{T,Int},)))
    end
    for r in (LinRange{UInt}(5, 1, 5), LinRange{UInt}(5, 2, 4), LinRange{UInt8}(200, 20, 4), LinRange{Int8}(-100, 100, 5),
              LinRange{Int8}(100, -100, UInt(5)), LinRange{Int}(typemin(Int), 0, 3), LinRange{UInt128}(4, 0, 2))
        v = big.(collect(r))
        @test diff(v) == fill(v[2] - v[1], length(r) - 1)
        @test (@inferred step(r)) === Float64(v[2] - v[1])
        @test (@inferred sum(r)) === Float64(sum(v))
        @test issorted(r) == issorted(v)
        @test sort(r) == sort(v)
        @test all(in(r), v)
        # `argmin` and `argmax` of a range agree with those of its elements (crutcher/verne#3045)
        @test (argmin(r), argmax(r)) == (argmin(v), argmax(v))
    end
    # a `LinRange` with integer elements gives each of them (crutcher/verne#3430)
    @test collect(LinRange{Int}(1, 100, 100)) == 1:100
    @test_throws ArgumentError LinRange{UInt}(5, 1, 4)
    x = Int64(2)^53 + 1
    @test only(LinRange{Int64}(x, x, 1)) == x
    r = LinRange{Int64}(x, x+4, 3)
    @test all(y -> (y in r) == (y in collect(r)), x:x+4)
    @test sum(LinRange{Int64}(typemin(Int64), typemax(Int64), 2)) == -1
    @test sum(LinRange{Int64}(x+2, 6-x, 3)) == 12
    for a in (typemin(Int), typemax(Int), typemax(Int) ÷ 3, -11)
        r = LinRange{Int}(a, a, typemax(Int))
        @test (@inferred sum(r)) === Float64(big(a) * length(r))
    end
    @test step(LinRange{UInt64}(x, 0, 4)) == -Float64(div(x, 3))
    for T in (Int64, UInt64), _ in 1:20
        a = rand(T) >> 1
        r = LinRange{T}(a, a+T(4), 5)
        @test sum(r) == Float64(sum(big, collect(r)))
    end
    @test collect(LinRange{Int64}(x+4, x, 3)) == [x+4, x+2, x]
end
@testset "LinRange ops" begin
    @test 2*LinRange(0,3,4) == LinRange(0,6,4)
    @test LinRange(0,3,4)*2 == LinRange(0,6,4)
    @test LinRange(0,3,4)/3 == LinRange(0,1,4)
    @test broadcast(-, 2, LinRange(0,3,4)) == LinRange(2,-1,4)
    @test broadcast(+, 2, LinRange(0,3,4)) == LinRange(2,5,4)
    @test -LinRange{Int}(0,3,4) === LinRange{Int}(0,-3,4)
    @test -LinRange{Float64}(0.,3.,4) === LinRange{Float64}(-0.,-3.,4)
    @test reverse(LinRange{Int}(0,3,4)) === LinRange{Int}(3,0,4)
    @test reverse(LinRange{Float64}(0.,3.,4)) === LinRange{Float64}(3.,0.,4)
end

# issue #11245
@test repr(range(1, stop=2, length=3)) == "1.0:0.5:2.0"

@testset "issue 10950" begin
    r = 1//2:3
    @test length(r) == 3
    @test checked_length(r) == 3
    i = 1
    for x in r
        @test x == i//2
        i += 2
    end
    @test i == 7
end

@testset "repr" begin
    # repr/show should display the range nicely
    # to test print_range in range.jl
    replrepr(x) = repr("text/plain", x; context=IOContext(stdout, :limit=>true, :displaysize=>(24, 80)))
    nb = Sys.WORD_SIZE
    @test replrepr(1:4) == "1:4"
    @test repr("text/plain", 1:4) == "1:4"
    @test repr("text/plain", range(1, stop=5, length=7)) == "1.0:0.6666666666666666:5.0"
    @test repr("text/plain", LinRange{Float64}(1,5,7)) == "7-element LinRange{Float64, Int$nb}:\n 1.0, 1.66667, 2.33333, 3.0, 3.66667, 4.33333, 5.0"
    @test repr(range(1, stop=5, length=7)) == "1.0:0.6666666666666666:5.0"
    @test repr(LinRange{Float64}(1,5,7)) == "LinRange{Float64}(1.0, 5.0, 7)"
    @test replrepr(0:100.) == "0.0:1.0:100.0"
    # next is to test a very large range, which should be fast because print_range
    # only examines spacing of the left and right edges of the range, sufficient
    # to cover the designated screen size.
    @test replrepr(range(0, stop=100, length=10000)) == "0.0:0.010001000100010001:100.0"
    @test replrepr(LinRange{Float64}(0,100, 10000)) == "10000-element LinRange{Float64, Int$nb}:\n 0.0, 0.010001, 0.020002, 0.030003, …, 99.96, 99.97, 99.98, 99.99, 100.0"

    @test sprint(show, UnitRange(1, 2)) == "1:2"
    @test sprint(show, StepRange(1, 2, 5)) == "1:2:5"

    @test sprint(show, LinRange{Float32}(1.5, 2.5, 10)) == "LinRange{Float32}(1.5, 2.5, 10)"
end

@testset "Issue 11049, and related" begin
    @test promote(range(0f0, stop=1f0, length=3), range(0., stop=5., length=2)) ===
        (range(0., stop=1., length=3), range(0., stop=5., length=2))
    @test convert(LinRange{Float64}, range(0., stop=1., length=3)) === LinRange(0., 1., 3)
    @test convert(LinRange{Float64}, range(0f0, stop=1f0, length=3)) === LinRange(0., 1., 3)

    @test promote(range(0., stop=1., length=3), 0:5) === (range(0., stop=1., length=3),
                                                 range(0., stop=5., length=6))
    @test convert(LinRange{Float64}, 0:5) === LinRange(0., 5., 6)
    @test convert(LinRange{Float64}, 0:1:5) === LinRange(0., 5., 6)
    @test convert(LinRange, 0:5) === LinRange{Int}(0, 5, 6)
    @test convert(LinRange, 0:1:5) === LinRange{Int}(0, 5, 6)

    function test_range_index(r, s)
        @test typeof(r[s]) == typeof(r)
        @test [r;][s] == [r[s];]
    end
    test_range_index(range(0.1, stop=0.3, length=3), 1:2)
    test_range_index(range(0.1, stop=0.3, length=3), 1:0)
    test_range_index(range(1.0, stop=1.0, length=1), 1:1)
    test_range_index(range(1.0, stop=1.0, length=1), 1:0)
    test_range_index(range(1.0, stop=2.0, length=0), 1:0)

    function test_range_identity(r::AbstractRange{T}, mr) where T
        @test -r == mr
        @test -Vector(r) == Vector(mr)
        @test isa(-r, typeof(r))

        @test broadcast(+, broadcast(+, 1, r), -1) == r
        @test 1 .+ Vector(r) == Vector(1 .+ r) == Vector(r .+ 1)
        @test isa(broadcast(+, broadcast(+, 1, r), -1), typeof(r))
        @test broadcast(-, broadcast(-, 1, r), 1) == mr
        @test 1 .- Vector(r) == Vector(1 .- r) == Vector(1 .+ mr)
        @test Vector(r) .- 1 == Vector(r .- 1) == -Vector(mr .+ 1)
        @test isa(broadcast(-, broadcast(-, 1, r), 1), typeof(r))

        @test 1 * r * 1 == r
        @test 2 * r * T(0.5) == r
        @test isa(1 * r * 1, typeof(r))
        @test r / 1 == r
        @test r / 2 * 2 == r
        @test r / T(0.5) * T(0.5) == r
        @test isa(r / 1, typeof(r))

        @test (2 * Vector(r) == Vector(r * 2) == Vector(2 * r) ==
               Vector(r * T(2.0)) == Vector(T(2.0) * r) ==
               Vector(r / T(0.5)) == -Vector(mr * T(2.0)))
    end

    test_range_identity(range(1.0, stop=27.0, length=10), range(-1.0, stop=-27.0, length=10))
    test_range_identity(range(1f0, stop=27f0, length=10), range(-1f0, stop=-27f0, length=10))

    test_range_identity(range(1.0, stop=27.0, length=0), range(-1.0, stop=-27.0, length=0))
    test_range_identity(range(1f0, stop=27f0, length=0), range(-1f0, stop=-27f0, length=0))

    test_range_identity(range(1.0, stop=1.0, length=1), range(-1.0, stop=-1.0, length=1))
    test_range_identity(range(1f0, stop=1f0, length=1), range(-1f0, stop=-1f0, length=1))

    @test reverse(range(1.0, stop=27.0, length=1275)) == range(27.0, stop=1.0, length=1275)
    @test [reverse(range(1.0, stop=27.0, length=1275));] ==
        reverse([range(1.0, stop=27.0, length=1275);])
end

@testset "PR 12200 and related" begin
    for _r in (1:2:100, 1:100, 1f0:2f0:100f0, 1.0:2.0:100.0, LinRange(1, 10, 10),
               range(1, stop=100, length=10), range(1f0, stop=100f0, length=10))
        float_r = float(_r)
        big_r = broadcast(big, _r)
        big_rdot = big.(_r)
        @test big_rdot == big_r
        @test typeof(big_r) == typeof(big_rdot)
        @test typeof(big_r).name === typeof(_r).name
        if eltype(_r) <: AbstractFloat
            @test isa(float_r, typeof(_r))
            @test eltype(big_r) === BigFloat
        else
            @test isa(float_r, AbstractRange)
            @test eltype(float_r) <: AbstractFloat
            @test eltype(big_r) === BigInt
        end
    end

    @test_throws DimensionMismatch range(1., stop=5., length=5) + range(1., stop=5., length=6)
    @test_throws DimensionMismatch range(1., stop=5., length=5) - range(1., stop=5., length=6)
    @test_throws DimensionMismatch range(1., stop=5., length=5) .* range(1., stop=5., length=6)
    @test_throws DimensionMismatch range(1., stop=5., length=5) ./ range(1., stop=5., length=6)

    @test_throws DimensionMismatch (1:5) + (1:6)
    @test_throws DimensionMismatch (1:5) - (1:6)
    @test_throws DimensionMismatch (1:5) .* (1:6)
    @test_throws DimensionMismatch (1:5) ./ (1:6)

    @test_throws DimensionMismatch (1.:5.) + (1.:6.)
    @test_throws DimensionMismatch (1.:5.) - (1.:6.)
    @test_throws DimensionMismatch (1.:5.) .* (1.:6.)
    @test_throws DimensionMismatch (1.:5.) ./ (1.:6.)

    function test_range_sum_diff(r1, r2, r_sum, r_diff)
        @test r1 + r2 == r_sum
        @test r2 + r1 == r_sum
        @test r1 - r2 == r_diff
        @test r2 - r1 == -r_diff

        @test Vector(r1) + Vector(r2) == Vector(r_sum)
        @test Vector(r2) + Vector(r1) == Vector(r_sum)
        @test Vector(r1) - Vector(r2) == Vector(r_diff)
        @test Vector(r2) - Vector(r1) == Vector(-r_diff)
    end

    test_range_sum_diff(1:5, 0:2:8, 1:3:13, 1:-1:-3)
    test_range_sum_diff(1.:5., 0.:2.:8., 1.:3.:13., 1.:-1.:-3.)
    test_range_sum_diff(range(1., stop=5., length=5), range(0., stop=-4., length=5),
                        range(1., stop=1., length=5), range(1., stop=9., length=5))

    test_range_sum_diff(1:5, 0.:2.:8., 1.:3.:13., 1.:-1.:-3.)
    test_range_sum_diff(1:5, range(0, stop=8, length=5),
                        range(1, stop=13, length=5), range(1, stop=-3, length=5))
    test_range_sum_diff(1.:5., range(0, stop=8, length=5),
                        range(1, stop=13, length=5), range(1, stop=-3, length=5))
end
# Issue #12388
let r = 0x02:0x05
    @test r[2:3] == 0x03:0x04
end

@testset "Issue #13738" begin
    for r in (big(1):big(2), UInt128(1):UInt128(2), 0x1:0x2)
        local r
        rr = r[r]
        @test typeof(rr) == typeof(r)
        @test r[r] == r
        # these calls to similar must not throw:
        @test size(similar(r, size(r))) == size(similar(r, length(r)))
    end
end

@testset "sign, conj, ~ (Issue #16067)" begin
    A = -1:1
    B = -1.0:1.0
    @test sign.(A) == [-1,0,1]
    @test sign.(B) == [-1,0,1]
    @test typeof(sign.(A)) === Vector{Int}
    @test typeof(sign.(B)) === Vector{Float64}

    @test conj(A) === A
    @test conj(B) === B

    @test .~A == [0,-1,-2]
    @test typeof(.~A) == Vector{Int}
end

@testset "conversion to Array" begin
    r = 1:3
    a = [1,2,3]
    @test convert(Array, r) == a
    @test convert(Array{Int}, r) == a
    @test convert(Array{Float64}, r) == a
    @test convert(Array{Int,1}, r) == a
    @test convert(Array{Float64,1}, r) == a
end

@testset "extrema" begin
    @test_throws ArgumentError minimum(1:2:-1)
    @test_throws ArgumentError argmin(Base.OneTo(-1))
    @test_throws ArgumentError maximum(Base.OneTo(-1))
    @test_throws ArgumentError argmax(1:-1)

    for (r, imin, imax) in [
            (Base.OneTo(5), 1, 5),
            (1:10, 1, 10),
            (10:-1:0, 11, 1),
            (range(10, stop=20, length=5), 1, 5),
            (range(10.3, step=-2, length=7), 7, 1),
           ]
        @test minimum(r) === minimum(r, init=typemax(eltype(r))) === r[imin]
        @test maximum(r) === maximum(r, init=typemin(eltype(r))) === r[imax]
        @test imin === argmin(r)
        @test imax === argmax(r)
        @test extrema(r) === (r[imin], r[imax])
    end

    r = 1f8-10:1f8
    rv = collect(r)
    @test argmin(r) == argmin(rv) == 1
    @test r[argmax(r)] == r[argmax(rv)] == 1f8
    @test argmax(r) == lastindex(r)
    @test argmax(rv) != lastindex(r)
end

@testset "OneTo" begin
    let r = Base.OneTo(-5)
        @test isempty(r)
        @test length(r) == checked_length(r) == 0
        @test size(r) == (0,)
        @test first(r) === 1
        @test last(r) === 0
    end
    let r = Base.OneTo(3)
        @test !isempty(r)
        @test length(r) == checked_length(r) == 3
        @test size(r) == (3,)
        @test step(r) == 1
        @test first(r) == 1
        @test first(r,2) === Base.OneTo(2)
        @test first(r,20) === r
        @test_throws ArgumentError first(r,-20)
        @test last(r) == 3
        @test minimum(r) == 1
        @test maximum(r) == 3
        @test argmin(r) == 1
        @test argmax(r) == 3
        @test r[2] == 2
        @test r[2:3] === 2:3
        @test_throws BoundsError r[4]
        @test_throws BoundsError r[0]
        @test broadcast(+, r, 1) === 2:4
        @test 2*r == 2:2:6
        @test r + r == 2:2:6
        k = 0
        for i in r
            @test i == (k += 1)
        end
        @test intersect(r, Base.OneTo(2)) == Base.OneTo(2)
        @test union(r, Base.OneTo(4)) == Base.OneTo(4)
        @test intersect(r, 0:5) == 1:3
        @test intersect(r, 2) === intersect(2, r) === 2:2
        @test findall(in(r), r) === findall(in(1:length(r)), r) ===
              findall(in(r), 1:length(r)) === 1:length(r)
        io = IOBuffer()
        show(io, r)
        str = String(take!(io))
        @test str == "Base.OneTo(3)"
    end
    let r = Base.OneTo(7)
        @test findall(in(2:(length(r) - 1)), r) === 2:(length(r) - 1)
        @test findall(in(r), 2:(length(r) - 1)) === 1:(length(r) - 2)
    end
    let r = Base.OneTo(Int8(4))
        @test first(r,4) === r
    end
    @test convert(Base.OneTo, 1:2) === Base.OneTo{Int}(2)
    @test_throws ArgumentError("first element must be 1, got 2") convert(Base.OneTo, 2:3)
    @test_throws ArgumentError("step must be 1, got 2") convert(Base.OneTo, 1:2:5)
    @test Base.OneTo(1:2) === Base.OneTo{Int}(2)
    @test Base.OneTo(1:1:2) === Base.OneTo{Int}(2)
    @test Base.OneTo{Int32}(1:2) === Base.OneTo{Int32}(2)
    @test Base.OneTo(Int32(1):Int32(2)) === Base.OneTo{Int32}(2)
    @test Base.OneTo{Int16}(3.0) === Base.OneTo{Int16}(3)
    @test_throws InexactError(:Int16, Int16, 3.2) Base.OneTo{Int16}(3.2)
end

@testset "stop and length only: the last element is stop" begin
    for T in (Float16, Float32, Float64, BigFloat), x in (0.1, -0.3, 1e-20, 1e20, 5), n in (1, 2, 5)
        r = @inferred range(stop=T(x), length=n)
        @test last(r) == r[n] == T(x)
        @test collect(r) == [T(x) - (n - i) for i in 1:n]
    end
    @test isempty(range(stop=0.1, length=0))
    @test collect(range(stop=Inf, length=2)) == [Inf, Inf]
end

@testset "range of complex fractions" begin
    z = Complex(1//3, 1//7)
    @test range(z, z, 1)[1] === z
    @test collect(range(z, z + 1, 3)) == [z, z + 1//2, z + 1]
    @test collect(LinRange(z, 2z, 3)) == [z, 3z/2, 2z]
end

@testset "ends of a wrapped range of small integers" for wrap in (Base.Slice, Base.IdentityUnitRange)
    r = wrap(Int8(-64):Int8(64))
    @test first(r) === -64
    @test last(r) === 64
    @test length(r) === 129
    @test collect(r) == -64:64
    @test sum(r) == 0
    @test length(wrap(0x00:0xff)) == 256
    @test isempty(wrap(Int8(1):Int8(0)))
end

@testset "range of other types" begin
    let r = range(0, stop=3//10, length=4)
        @test eltype(r) == Rational{Int}
        @test r[2] === 1//10
    end

    let a = 1.0,
        b = nextfloat(1.0),
        ba = BigFloat(a),
        bb = BigFloat(b),
        r = range(ba, stop=bb, length=3)
        @test eltype(r) == BigFloat
        @test r[1] == a && r[3] == b
        @test r[2] == (ba+bb)/2
    end

    let (a, b) = (rand(10), rand(10)),
        r = range(a, stop=b, length=5)
        @test r[1] == a && r[5] == b
        for i = 2:4
            x = a + ((i - 1) // 4) * (b - a)
            @test r[i] == x
        end
    end
end
@testset "issue #23178" begin
    r = range(Float16(0.1094), stop=Float16(0.9697), length=300)
    @test r[1] == Float16(0.1094)
    @test r[end] == Float16(0.9697)
end
@testset "Float16 ranges start at their start value" begin
    a, st, b = Float16(-0.31), Float16(0.18), Float16(2.932)
    @test first(a:st:b) === a
    @test first(range(a, step=st, length=10)) === a
    @test first(StepRangeLen{Float16}(a:st:b)) === a
    for i in -999:7:999, j in 1:13:300
        a, st = Float16(i / 100), Float16(j / 100)
        @test first(a:st:Float16(a + 5st)) === a
        @test first(range(a, step=st, length=5)) === a
    end
end

# issue #20382
let r = @inferred((:)(big(1.0),big(2.0),big(5.0)))
    @test eltype(r) == BigFloat
end

@testset "issue #14420" begin
    for r in (range(0.10000000000000045, stop=1, length=50), 0.10000000000000045:(1-0.10000000000000045)/49:1)
        local r
        @test r[1] === 0.10000000000000045
        @test r[end] === 1.0
    end
end
@testset "issue #20381" begin
    r = range(-big(1.0), stop=big(1.0), length=4)
    @test isa(@inferred(r[2]), BigFloat)
    @test r[2] ≈ big(-1.0)/3
end

@testset "issue #20520" begin
    r = range(1.3173739f0, stop=1.3173739f0, length=3)
    @test length(r) == checked_length(r) == 3
    @test first(r) === 1.3173739f0
    @test last(r)  === 1.3173739f0
    @test r[2]     === 1.3173739f0
    r = range(1.0, stop=3+im, length=4)
    @test r[1] === 1.0+0.0im
    @test r[2] ≈ (5/3)+(1/3)im
    @test r[3] ≈ (7/3)+(2/3)im
    @test r[4] === 3.0+im
end

# ambiguity between (:) methods (#20988)
struct NotReal; val; end
Base.:+(x, y::NotReal) = x + y.val
Base.zero(y::NotReal) = zero(y.val)
Base.rem(x, y::NotReal) = rem(x, y.val)
Base.isless(x, y::NotReal) = isless(x, y.val)
@test (:)(1, NotReal(1), 5) isa StepRange{Int,NotReal}

isdefined(Main, :Furlongs) || @eval Main include("testhelpers/Furlongs.jl")
using .Main.Furlongs

@testset "dimensional correctness" begin
    @test_throws TypeError Furlong(2):Furlong(10)
    @test_throws TypeError range(Furlong(2), length=9)
    @test length(Vector(Furlong(2):Furlong(1):Furlong(10))) == 9
    @test length(range(Furlong(2), step=Furlong(1), length=9)) == checked_length(range(Furlong(2), step=Furlong(1), length=9)) == 9
    @test @inferred(length(StepRange(Furlong(2), Furlong(1), Furlong(1)))) == 0
    @test Vector(Furlong(2):Furlong(1):Furlong(10)) == Vector(range(Furlong(2), step=Furlong(1), length=9)) == Furlong.(2:10)
    @test Vector(Furlong(1.0):Furlong(0.5):Furlong(10.0)) ==
          Vector(Furlong(1):Furlong(0.5):Furlong(10)) == Furlong.(1:0.5:10)
end

@testset "sum arbitrary types" begin
    @test sum(Furlong(1):Furlong(0.5):Furlong(10)) == Furlong{1,Float64}(104.5)
    @test sum(StepRangeLen(Furlong(1), Furlong(0.5), 19)) == Furlong{1,Float64}(104.5)
    @test sum(0f0:0.001f0:1f0) == 500.5
    @test sum(0f0:0.000001f0:1f0) == 500000.5
    @test sum(0f0:0.1f0:10f0) == 505.
    @test sum(Float16(0):Float16(0.001):Float16(1)) ≈ 500.5
    @test sum(Float16(0):Float16(0.1):Float16(10)) == 505.
end

@testset "issue #22270" begin
    linsp = range(1.0, stop=2.0, length=10)
    @test typeof(linsp.ref) == Base.TwicePrecision{Float64}
    @test Float32(linsp.ref) === convert(Float32, linsp.ref)
    @test Float32(linsp.ref) ≈ linsp.ref.hi + linsp.ref.lo
end

@testset "issue #23300" begin
    x = -5:big(1.0):5
    @test map(Float64, x) === -5.0:1.0:5.0
    @test map(Float32, x) === -5.0f0:1.0f0:5.0f0
    @test map(Float16, x) === Float16(-5.0):Float16(1.0):Float16(5.0)
    @test map(BigFloat, x) === x
end

@testset "broadcasting returns ranges" begin
    x, r = 2, 1:5
    @test @inferred(x .+ r) === 3:7
    @test @inferred(r .+ x) === 3:7
    @test @inferred(r .- x) === -1:3
    @test @inferred(x .- r) === 1:-1:-3
    @test @inferred(x .* r) == 2:2:10
    @test @inferred(r .* x) == 2:2:10
    @test @inferred(r ./ x) === 0.5:0.5:2.5
    @test @inferred(x ./ r) == 2 ./ [r;] && isa(x ./ r, Vector{Float64})
    @test @inferred(r .\ x) == 2 ./ [r;] && isa(x ./ r, Vector{Float64})
    @test @inferred(x .\ r) === 0.5:0.5:2.5

    @test @inferred(2 .* (r .+ 1) .+ 2) == 6:2:14

    # issue #42291
    @test length((1:5) .- 1/7) == 5
    @test length((1:5) .+ -1/7) == 5
    @test length(-1/7 .+ (1:5)) == 5
end

@testset "Bad range calls" begin
    @test_throws ArgumentError range(1)
    @test_throws ArgumentError range(nothing)
    @test_throws ArgumentError range(1, step=4)
    @test_throws ArgumentError range(; step=1, length=6)
    @test_throws ArgumentError range(; step=2, stop=7.5)
    @test_throws ArgumentError range(1.0, step=0.25, stop=2.0, length=5)
    @test_throws ArgumentError range(; stop=nothing)
    @test_throws ArgumentError range(; length=nothing)
    @test_throws TypeError range(; length=5.5)
end

@testset "issue #23300#issuecomment-371575548" begin
    for (start, stop) in ((-5, 5), (-5.0, 5), (-5, 5.0), (-5.0, 5.0))
        @test @inferred(range(big(start), stop=big(stop), length=11)) isa LinRange{BigFloat}
        @test Float64.(@inferred(range(big(start), stop=big(stop), length=11))) == range(start, stop=stop, length=11)
        @test Float64.(@inferred(map(exp, range(big(start), stop=big(stop), length=11)))) == map(exp, range(start, stop=stop, length=11))
    end
end

@testset "StepRange indexing with a wrapped 128-bit length" begin
    for T in (Int128, UInt128)
        lo, hi = typemin(T), typemax(T)
        for r in (lo:one(T):hi, hi:-1:lo, lo:2:hi)
            @test r[2] == big(first(r)) + step(r)
            @test r[typemax(Int)] == first(r) + (big(typemax(Int)) - 1) * step(r)
            @test_throws BoundsError r[0]
        end
        @test_throws BoundsError (hi:one(T):lo)[1]
        @test_throws BoundsError (lo:one(T):lo)[2]
    end
end

@testset "Iteration stops at the largest representable count" begin
    for L in (Int8, UInt8, Int, UInt, Int128, UInt128)
        n = typemax(L)
        for r in (StepRangeLen{Float64,Float64,Float64,L}(1., 1., n),
                  LinRange{Float64,L}(0., 1., n))
            @test iterate(r, n) === nothing
            @test last(iterate(r, n-one(L))) == n
        end
    end
end

@testset "Adjacent Float16 endpoints far from zero" begin
    a = Float16(0.1)
    b = nextfloat(a)
    for (x, y) in ((a, b), (b, a), (-a, -b), (-b, -a))
        r = range(x, y, length=100)
        @test first(r) == x && last(r) == y
        @test issorted(collect(r), rev=x > y)
    end
end

@testset "Equality of all rounded range elements" begin
    for r in (StepRangeLen(-0., 0., 3, 2), StepRangeLen(1., eps()/8, 3),
              LinRange(-0., 0., 2), LinRange(1., 1., 4), 0.0:0.1:1.0)
        @test allequal(r) == allequal(collect(r))
    end
end

@testset "Range results for distinct or constant rounded elements" begin
    for r in (StepRangeLen(1., -Inf, 5), StepRangeLen(-Inf, -floatmax(Float64), 5, 3),
              StepRangeLen(Base.TwicePrecision(0.), Base.TwicePrecision(-floatmax(Float64)), 5, 5))
        @test sort(r) isa typeof(r)
        @test isequal(collect(sort(r)), sort(collect(r)))
        @test_broken collect(sortperm(r)) == sortperm(collect(r)) # tied blocks, #373
    end
    for r in (StepRangeLen(2e15, 1., 10^12), StepRangeLen(1., 1//1, 10^12))
        @test Base.Sort._order_step(r; scan=false) == 1
    end
    for r in (range(1e308, 0.0; length=5), LinRange(1e308, -1e308, 5),
              StepRangeLen(1., -0.25, UInt(5)), LinRange(2., 1., Int128(5)),
              StepRangeLen(big"1.0", big"-0.25", 5), LinRange(big"1.0", big"0.0", 5),
              StepRangeLen(Base.TwicePrecision(1f0), Base.TwicePrecision(-0.25f0), 5),
              StepRangeLen(0., -floatmax(Float64), 5, 3),
              StepRangeLen(1., -0.25f0, 5), StepRangeLen(1f0, -0.25, 5),
              StepRangeLen(1., -eps(), 5), StepRangeLen(1., -1, 5))
        v = collect(r)
        @test allunique(r)
        @test unique(r) === r
        @test sort(r) isa typeof(r)
        @test isequal(collect(sort(r)), sort(v))
        @test sortperm(r) isa StepRange
        @test collect(sortperm(r)) == sortperm(v)
        @test isequal(collect(r[sortperm(r)]), sort(v))
    end
    for r in (StepRangeLen(1., 0., 3), LinRange(1., 1., 3),
              StepRangeLen(-0., -0., UInt(3)), LinRange(1f0, 1f0, Int128(3)),
              StepRangeLen(1., 0//1, 5), StepRangeLen(1., big(0), 5),
              StepRangeLen(1., BigFloat(0), 5), StepRangeLen(big"1.", 0, 5),
              StepRangeLen(1., 0, big(5)),
              StepRangeLen(1., 0, 5), range(1., 1.; length=3))
        u = unique(r)
        @test u isa typeof(r)
        @test isequal(collect(u), [first(r)])
    end
    r = StepRangeLen(1., -eps()/4, 10)
    @test sort(r) isa typeof(r)
    @test isequal(collect(sort(r)), sort(collect(r)))
    # Ties need a stable permutation. Even equal endpoints can hide other values.
    for r in (StepRangeLen(1f0, -eps(Float32)/4, UInt(9)), LinRange(-0., -0., 4),
              LinRange(floatmin(BigFloat), floatmin(BigFloat), 5))
        v = collect(r)
        r isa LinRange{BigFloat} && @test collect(sortperm(r)) == sortperm(v)
        @test isequal(collect(unique(r)), unique(v))
        @test allunique(r) == allunique(v)
        @test allequal(r) == allequal(v)
    end
end

@testset "Singleton reference follows the rounded element" begin
    for T in (Float16, Float32), a in (1.0 + 2.0^-30, 0.1, -1.0 - 2.0^-30)
        r = StepRangeLen{T}(a, 0., 3)
        u = @inferred unique(r)
        @test u === (T(a):T(a))
        @test only(u .- 1.) === only((T(a):T(a)) .- 1.)
    end
end

@testset "Unique has a concrete range type even for empty input" begin
    r = LinRange(1., 3., 0)
    @test eltype([unique(c) for c in Iterators.partition(r, 3)]) === typeof(r)
    for s in (LinRange(big"1.", big"2.", 3), StepRangeLen(1., 1., UInt(3)),
              range(1., step=-1e-17, length=2), LinRange(1., nextfloat(1.), 5))
        @test isequal(collect(@inferred unique(s)), unique(collect(s)))
        @test typeof(unique(s)) === typeof(s)
    end
    @test allequal(collect(LinRange(floatmin(BigFloat), floatmin(BigFloat), 5)))
end

@testset "Distinct rounded range elements" begin
    for r in (LinRange(1., nextfloat(1.), 5), LinRange(-0., 0., 2),
              StepRangeLen(-0., 0., 5, 3), StepRangeLen(1., eps()/4, 10),
              StepRangeLen(NaN, 0., 4), StepRangeLen(1., Inf, 3, 2),
              LinRange(NaN, NaN, 5), StepRangeLen(1., Inf, 5, 3),
              StepRangeLen(Inf, floatmax(), 5, 3), StepRangeLen(-Inf, floatmax(), 5),
              range(2., 2., length=20), StepRangeLen(1., 0., 0))
        v = collect(r)
        @test isequal(collect(unique(r)), unique(v))
        @test allunique(r) == allunique(v)
    end
    r = 0.0:0.1:1.0
    @test unique(r) === r
end

@testset "The type of a sorted range does not depend on ties" begin
    for r in (range(1e308, 0.; length=5), StepRangeLen(1., 0., 3), LinRange(1., 1., 3))
        @test (@inferred sort(r)) isa typeof(r)
        @test (@inferred sortperm(r)) isa StepRange
    end
end

# A StepRange cannot permute whole tied blocks in stable order (#373).
# Keep the value and indexing tests separate from that open question.
@testset "Stable permutations that are not arithmetic progressions" begin
    for r in (LinRange(nextfloat(1.), 1., 5), LinRange(NaN, 1., 4),
              StepRangeLen(1., -eps()/4, 10), StepRangeLen(1f0, -eps(Float32)/4, UInt(9)))
        v = collect(r)
        @test isequal(collect(sort(r)), sort(v))
        @test_broken collect(sortperm(r)) == sortperm(v)
        @test isequal(collect(r[sortperm(r)]), sort(v))
        @test issorted(r) == issorted(v)
    end
    for r in (LinRange(-0., -0., 4), StepRangeLen(1., Inf, 3, 2))
        v = collect(r)
        @test_broken isequal(collect(sort(r)), sort(v))
        @test_broken collect(sortperm(r)) == sortperm(v)
        @test_broken isequal(collect(r[sortperm(r)]), sort(v))
        @test issorted(r) == issorted(v)
    end
    # Reversing this step changes the sign of the reference at zero.
    r = StepRangeLen(-0., -1., 5, 3)
    v = collect(r)
    @test_broken isequal(collect(sort(r)), sort(v))
    @test collect(sortperm(r)) == sortperm(v)
    @test_broken isequal(collect(r[sortperm(r)]), sort(v))
    @test issorted(r) == issorted(v)
end

@testset "Order of rounded range elements" begin
    for r in (range(1., 2., length=UInt(5)), StepRangeLen(1., 0.25, UInt(5)))
        @test isequal(collect(@inferred r[1:5]), collect(r))
        @test isequal(collect(@inferred r[5:-1:1]), reverse(collect(r)))
    end
    # Reversing the order of interpolation can change the last bit (#3429).
r = LinRange(1., 0., 4)
v = collect(r)
@test_broken isequal(collect(sort(r)), sort(v))
@test collect(sortperm(r)) == sortperm(v)
@test_broken isequal(collect(r[sortperm(r)]), sort(v))
@test issorted(r) == issorted(v)
for r in (LinRange(-0., 0., 3),
              StepRangeLen(-0., 0., 5, 3),
              StepRangeLen(-Inf, Inf, 2, 2), range(3.1, -1.0, length=9),
              StepRangeLen{Float64,Float64,Float64,UInt8}(-Inf, Inf, 2, 2),
              StepRangeLen{AbstractFloat}(1., -1., 4),
              LinRange{Union{Float32,Float64}}(1f0, 0f0, 2))
        v = collect(r)
        @test isequal(collect(sort(r)), sort(v))
        @test collect(sortperm(r)) == sortperm(v)
        @test isequal(collect(r[sortperm(r)]), sort(v))
        @test issorted(r) == issorted(v)
    end
    r = 0.0:0.1:1.0
    @test sort(r) === r
    @test sort(reverse(r)) === r
    @test sortperm(reverse(r)) isa AbstractRange
end

@testset "Range fields after deduplication and full slices" begin
    r = StepRangeLen(-0., 0., 3)
    @test first(-(@inferred unique(r))) === -0.0
    @test first(-(@inferred r[1:3])) === -0.0
    u = @inferred unique(range(0.1, 0.1, length=4))
    @test first(u .+ 0.2) === 0.3
    @test u === oftype(u, 0.1:0.1)
    t = StepRangeLen{Float64}(1, 0, 3)
    @test step(@inferred unique(t)) === 1.
    @test Base._constant_range(t)
    r = StepRangeLen{Float64}(Int8(1), typemin(Int8), 3)
    @test (@inferred r[1:3]).step === Int(typemin(Int8))
    @test collect(reverse(r[1:3])) == reverse(collect(r))
    r = StepRangeLen(1., Int8(1)//Int8(2), 3)
    @test (@inferred r[1:3]).step === 1//2
    r = StepRangeLen{Float64,Float64,Real,Int}(1., 1, 3)
    @test (@inferred -r) isa typeof(r)
end

@testset "Unsigned displacements preserve NaN bits" begin
    for T in (Float16, Float32, Float64), x in (T(NaN), -T(NaN))
        r = StepRangeLen(one(T), x, UInt(5), UInt(3))
        @test bitstring.(collect(r)) == bitstring.(collect(StepRangeLen(one(T), x, 5, 3)))
    end
end

@testset "Unsigned offsets at negative zero and infinity" begin
    for L in (UInt8, UInt, UInt128), i in (3, 5)
        for (a, h) in ((-0., -0.), (Inf, floatmax()))
            r = StepRangeLen{Float64,Float64,Float64,L}(a, h, 5, i)
            @test all(isequal(a), r)
            @test isequal(collect(sort(r)), fill(a, 5))
            @test collect(sortperm(r)) == 1:5
            L === UInt8 || @test isequal(collect(r[sortperm(r)]), fill(a, 5))
        end
    end
end

@testset "LinRange reversal keeps the public interpolation fields" begin
    r = LinRange(0., 1., 4)
    s = @inferred reverse(r)
    @test s === LinRange(1., 0., 4)
    @test s.lendiv == 3
    @test s[2] === 1 - 1/s.lendiv
    @test_broken s[2] === r[3] # #3429 requires more than the endpoints.
    @test (LinRange(1., 2., 6) .- (1:6))[2] === -0.8
    @test (-r)[2] === (.-r)[2] === -r[2]
    @test (2 .* r)[2] === 2 * r[2]
    @test (LinRange(1., 1., 4) - r)[2] === 1 - r[2]
    for T in (Float16, Float32, Float64, BigFloat), L in (Int, UInt)
        for n in (3, 4, 5, 17)
            x = LinRange{T,L}(1, 0, n)
            y = reverse(x)
            @test y.lendiv === L(n-1)
            @test isequal(collect(y), collect(LinRange{T,L}(0, 1, n)))
        end
    end
    for b in (big"-0.0", big"-Inf"), n in (3, 5)
        x = LinRange(big"-Inf", b, n)
        @test isequal(collect(sort(x)), sort(collect(x)))
        @test collect(sortperm(x)) == sortperm(collect(x))
    end
end

@testset "Issue #64272" begin
    @test all(==(0.1), LinRange(0.1, 0.1, 6))
    @test issorted(collect(LinRange(0.9, nextfloat(0.9), 10)))
    @test collect(LinRange(-90:60:90)) == [-90, -30, 30, 90]

    m = floatmax()
    @test all(isfinite, LinRange(-m, m, 10))
    @test issorted(collect(LinRange(m, -m, 10)); rev=true)
    @test LinRange([1.0, -m], [3.0, m], 3)[2] == [2.0, 0.0]
    @test issorted(collect(LinRange(Float16(3.514), Float16(0.02235), 16190)); rev=true)
end

@testset "Issue #26532" begin
    x = range(3, stop=3, length=5)
    @test step(x) == 0.0
    @test x isa StepRangeLen{Float64,Base.TwicePrecision{Float64},Base.TwicePrecision{Float64}}
end

@testset "Issue #44292" begin
    let x = @inferred range(0, step=0.2, length=5)
        @test x isa StepRangeLen{Float64,Base.TwicePrecision{Float64},Base.TwicePrecision{Float64}}
        @test x == [0.0, 0.2, 0.4, 0.6, 0.8]
    end

    let x = @inferred range(0.0, step=2, length=5)
        @test x isa StepRangeLen{Float64,Base.TwicePrecision{Float64},Base.TwicePrecision{Float64}}
        @test x == [0.0, 2.0, 4.0, 6.0, 8.0]
        @test x === range(0.0, step=2.0, length=5)
        @test x === range(0.0f0, step=2e0, length=5)
        @test x === range(0e0, step=2.0f0, length=5)
    end

    # start::IEEEFloat and step::Complex
    let x = @inferred range(2.0, step=1im, length=3)
        @test typeof(x) === StepRangeLen{ComplexF64, Float64, Complex{Int}, Int}
        @test x == range(2, step=1im, length=3)  # compare with integer range
        @test x == 2.0 .+ [0im, 1im, 2im]
    end

    # start::Complex and step::IEEEFloat
    let x = @inferred range(2im, step=1.0, length=3)
        @test typeof(x) === StepRangeLen{ComplexF64, Complex{Int}, Float64, Int}
        @test x == range(2im, step=1, length=3)  # compare with integer range
    end

    # stop::IEEEFloat and step::Complex
    let x = @inferred range(stop=2.0, step=1im, length=3)
        @test typeof(x) === StepRangeLen{ComplexF64, ComplexF64, Complex{Int}, Int}
        @test x == range(stop=2, step=1im, length=3)  # compare with integer range
        @test x == 2.0 .- [2im, 1im, 0im]
    end

    # stop::Complex and step::IEEEFloat
    let x = @inferred range(stop=2im, step=1.0, length=3)
        @test typeof(x) === StepRangeLen{ComplexF64, ComplexF64, Float64, Int}
        @test x == range(stop=2im, step=1, length=3)  # compare with integer range
    end

    let x = @inferred range(stop=10, step=2.0, length=5)
        @test x isa StepRangeLen{Float64,Base.TwicePrecision{Float64},Base.TwicePrecision{Float64}}
        @test x === @inferred range(stop=10.0, step=2.0, length=5)
        @test x === @inferred range(stop=10f0, step=2.0, length=5)
        @test x === @inferred range(stop=10e0, step=2.0f0, length=5)
        @test x == [2, 4, 6, 8, 10]
    end

    let x = @inferred range(stop=10.0, step=2, length=4)
        @test x isa StepRangeLen{Float64,Base.TwicePrecision{Float64},Base.TwicePrecision{Float64}}
        @test x == [4.0, 6.0, 8.0, 10.0]
    end
end

@testset "Views of ranges" begin
    @test view(Base.OneTo(10), Base.OneTo(5)) === Base.OneTo(5)
    @test view(1:10, 1:5) === 1:5
    @test view(1:10, 1:2:5) === 1:2:5
    @test view(1:2:9, 1:5) === 1:2:9
    @test view(1:10, :) === 1:10
    @test view(1:2:9, :) === 1:2:9

    # Ensure we don't hit a fallback `view` if there's a better `getindex` implementation
    vmt = collect(methods(view, Tuple{AbstractRange, AbstractRange}))
    for m in methods(getindex, Tuple{AbstractRange, AbstractRange})
        tt = Base.tuple_type_tail(m.sig)
        tt == Tuple{AbstractArray,Vararg{Any,N}} where N && continue
        vm = findfirst(sig->tt <: Base.tuple_type_tail(sig.sig), vmt)
        @test vmt[vm].sig != Tuple{typeof(view),AbstractArray,Vararg{Any,N}} where N
    end
end

@testset "Issue #26608" begin
    @test_throws BoundsError (Int8(-100):Int8(100))[400]
    @test_throws BoundsError (-100:100)[typemax(UInt)]
    @test_throws BoundsError (false:true)[3]
end

module NonStandardIntegerRangeTest

using Test

using Base.Checked: checked_length
import Base.Checked: checked_add, checked_sub

struct Position <: Integer
    val::Int
end
Position(x::Position) = x # to resolve ambiguity with boot.jl:770

struct Displacement <: Integer
    val::Int
end
Displacement(x::Displacement) = x # to resolve ambiguity with boot.jl:770

Base.:-(x::Displacement) = Displacement(-x.val)
Base.:-(x::Position, y::Position) = Displacement(x.val - y.val)
Base.:-(x::Position, y::Displacement) = Position(x.val - y.val)
Base.:-(x::Displacement, y::Displacement) = Displacement(x.val - y.val)
Base.:+(x::Position, y::Displacement) = Position(x.val + y.val)
Base.:+(x::Displacement, y::Displacement) = Displacement(x.val + y.val)
Base.:(<=)(x::Position, y::Position) = x.val <= y.val
Base.:(<)(x::Position, y::Position) = x.val < y.val
Base.:(<)(x::Displacement, y::Displacement) = x.val < y.val

# for StepRange computation:
Base.Unsigned(x::Displacement) = Unsigned(x.val)
Base.rem(x::Displacement, y::Displacement) = Displacement(rem(x.val, y.val))
Base.div(x::Displacement, y::Displacement) = Displacement(div(x.val, y.val))

# required for collect (summing lengths); alternatively, should length return Int by default?
Base.promote_rule(::Type{Displacement}, ::Type{Int}) = Int
Base.convert(::Type{Int}, x::Displacement) = x.val
Base.Int(x::Displacement) = x.val

# Unsigned complement, for testing checked_length
struct UPosition <: Unsigned
    val::UInt
end
UPosition(x::UPosition) = x # to resolve ambiguity with boot.jl:770

struct UDisplacement <: Unsigned
    val::UInt
end
UDisplacement(x::UDisplacement) = x # to resolve ambiguity with boot.jl:770

Base.show(io::IO, x::Union{Position, UPosition, Displacement, UDisplacement}) =
    # should use show if we were to do this properly (instead of just a test-helper)
    print(io, typeof(x).name.name, "(", x.val, ")")

Base.:-(x::UPosition, y::UPosition) = UDisplacement(x.val - y.val)
Base.:-(x::UPosition, y::UDisplacement) = UPosition(x.val - y.val)
Base.:+(x::UPosition, y::UDisplacement) = UPosition(x.val + y.val)
Base.:+(x::UDisplacement, y::Displacement) = UDisplacement(x.val + y.val)
Base.:+(x::UDisplacement, y::UDisplacement) = UDisplacement(x.val + y.val)
Base.:-(x::UPosition, y::Displacement) = UPosition(x.val - y.val)
checked_sub(x::UPosition, y::UPosition) = UDisplacement(checked_sub(x.val, y.val))
checked_sub(x::UPosition, y::UDisplacement) = UPosition(checked_sub(x.val, y.val))
checked_sub(x::UDisplacement, y::UDisplacement) = UDisplacement(checked_sub(x.val, y.val))
checked_add(x::UPosition, y::UDisplacement) = UPosition(checked_add(x.val, y.val))
checked_add(x::UDisplacement, y::UDisplacement) = UDisplacement(checked_add(x.val, y.val))
Base.:+(x::UPosition, y::Displacement) = UPosition(x.val + y.val)
Base.:(<=)(x::UPosition, y::UPosition) = x.val <= y.val
Base.:(<)(x::UPosition, y::UPosition) = x.val < y.val
Base.:(<)(x::UDisplacement, y::UDisplacement) = x.val < y.val

# for StepRange computation:
Base.rem(x::UDisplacement, y::Displacement) = UDisplacement(rem(x.val, y.val))
Base.div(x::UDisplacement, y::Displacement) = UDisplacement(div(x.val, y.val))
Base.rem(x::UDisplacement, y::UDisplacement) = UDisplacement(rem(x.val, y.val))
Base.div(x::UDisplacement, y::UDisplacement) = UDisplacement(div(x.val, y.val))

#Base.promote_rule(::Type{UDisplacement}, ::Type{Int}) = Int
#Base.convert(::Type{Int}, x::UDisplacement) = Int(x.val)

@testset "Ranges with nonstandard Integers" begin
    for (start, stop) in [(2, 4), (3, 3), (3, -2)]
        r = Position(start) : Position(stop)
        @test length(r) === Displacement(stop >= start ? stop - start + 1 : 0)
        start >= 0 && stop >= 0 && @test UDisplacement(length(r).val) ===
              checked_length(UPosition(start) : UPosition(stop)) ===
              checked_length(UPosition(start) : Displacement(1) : UPosition(stop)) ===
              checked_length(UPosition(start) : UDisplacement(1) : UPosition(stop))
        @test collect(r) == Position.(start : stop)
    end

    @test length(UPosition(3):Displacement(7):UPosition(100)) === checked_length(UPosition(3):Displacement(7):UPosition(100)) === UDisplacement(14)
    @test length(UPosition(100):Displacement(7):UPosition(3)) === checked_length(UPosition(100):Displacement(7):UPosition(3)) === UDisplacement(0)
    @test length(UPosition(100):Displacement(-7):UPosition(3)) === checked_length(UPosition(100):Displacement(-7):UPosition(3)) === UDisplacement(14)
    @test length(UPosition(3):Displacement(-7):UPosition(100)) === checked_length(UPosition(3):Displacement(-7):UPosition(100)) === UDisplacement(0)
    @test_throws OverflowError checked_length(zero(UPosition):UPosition(typemax(UInt)))
    @test_throws OverflowError checked_length(zero(UPosition):Displacement(1):UPosition(typemax(UInt)))
    @test_throws OverflowError checked_length(UPosition(typemax(UInt)):Displacement(-1):zero(UPosition))

    for start in [3, 0, -2]
        @test collect(Base.OneTo(Position(start))) == Position.(Base.OneTo(start))
    end

    for step in [-3, -2, -1, 1, 2, 3]
        for start in [-1, 0, 2]
            for stop in [start, start - 1, start + 2 * step, start + 2 * step + 1]
                r1 = StepRange(Position(start), Displacement(step), Position(stop))
                @test collect(r1) == Position.(start : step : stop)

                r2 = Position(start) : Displacement(step) : Position(stop)
                @test r1 === r2
            end
        end
    end
end

# Intersection must not require checked multiplication or a signed counterpart.
struct RangeInt <: Integer
    val::Int
end
RangeInt(x::RangeInt) = x
Base.:-(a::RangeInt) = RangeInt(-a.val)
for op in (:+, :-, :*, :div, :rem, :mod, :gcd, :lcm)
    @eval Base.$op(a::RangeInt, b::RangeInt) = RangeInt($op(a.val, b.val))
end
Base.gcdx(a::RangeInt, b::RangeInt) = map(RangeInt, gcdx(a.val, b.val))
Base.:<(a::RangeInt, b::RangeInt) = a.val < b.val
Base.:<=(a::RangeInt, b::RangeInt) = a.val <= b.val
Base.promote_rule(::Type{RangeInt}, ::Type{Int}) = RangeInt
Base.convert(::Type{RangeInt}, a::Int) = RangeInt(a)

@testset "Intersection with a user integer" begin
    r(a, b, c) = RangeInt(a):RangeInt(b):RangeInt(c)
    @test intersect(r(1, 2, 10), r(1, 3, 10)) === r(1, 6, 7)
    @test intersect(r(9, -2, 1), r(2, 3, 9)) === r(5, -6, 5)
    @test isempty(intersect(r(1, 2, 9), r(2, 2, 10)))
end

Base.:+(x::Float64, y::RangeInt) = x + y.val
@testset "A user step without a Float64 conversion" begin
    r = StepRangeLen(0.5, RangeInt(1), 5, 3)
    v = collect(r)
    @test collect(2 .- r) == 2 .- v
    @test collect(2 .* r) == collect(r .* 2) == 2 .* v
end

end # module NonStandardIntegerRangeTest

@testset "Issue #26619" begin
    @test length(UInt(100) : -1 : 1) == checked_length(UInt(100) : -1 : 1) === UInt(100)
    @test collect(UInt(5) : -1 : 3) == [UInt(5), UInt(4), UInt(3)]

    let r = UInt(5) : -2 : 2
        @test r.start === UInt(5)
        @test r.step === -2
        @test r.stop === UInt(3)
        @test collect(r) == [UInt(5), UInt(3)]
    end

    for step in [-3, -2, -1, 1, 2, 3]
        for start in [0, 15]
            for stop in [0, 15]
                @test collect(UInt(start) : step : UInt(stop)) == start : step : stop
            end
        end
    end
end

@testset "constant-valued ranges (issues #10391 and #29052)" begin
    @testset "with $(nameof(typeof(r))) of $(eltype(r))" for r in ((1:4), (1:1:4), StepRangeLen(1,1,4), (1.0:4.0))
        @test @inferred(0 * r) == [0.0, 0.0, 0.0, 0.0]
        @test @inferred(0 .* r) == [0.0, 0.0, 0.0, 0.0]
        @test @inferred(r .* 0) == [0.0, 0.0, 0.0, 0.0]
        @test @inferred(r + (4:-1:1)) == [5.0, 5.0, 5.0, 5.0]
        @test @inferred(r .+ (4:-1:1)) == [5.0, 5.0, 5.0, 5.0]
        @test @inferred(r - r) == [0.0, 0.0, 0.0, 0.0]
        @test @inferred(r .- r) == [0.0, 0.0, 0.0, 0.0]

        @test @inferred(r .+ (4.0:-1:1)) == [5.0, 5.0, 5.0, 5.0]
        @test @inferred(0.0 * r) == [0.0, 0.0, 0.0, 0.0]
        @test @inferred(0.0 .* r) == [0.0, 0.0, 0.0, 0.0]
        @test @inferred(r / Inf) == [0.0, 0.0, 0.0, 0.0]
        @test @inferred(r ./ Inf) == [0.0, 0.0, 0.0, 0.0]

        @test eval(Meta.parse(repr(0 * r))) == [0.0, 0.0, 0.0, 0.0]

        # Not constant-valued, but related methods:
        @test @inferred(-1 * r) == [-1,-2,-3,-4]
        @test @inferred(r * -1) == [-1,-2,-3,-4]
        @test @inferred(r / -1) == [-1,-2,-3,-4]

        @test @inferred(-1.0 .* r) == [-1,-2,-3,-4]
        @test @inferred(r .* -1.0) == [-1,-2,-3,-4]
        @test @inferred(r ./ -1.0) == [-1,-2,-3,-4]

        @test @inferred(-1 * reverse(r)) == [-4,-3,-2,-1]
        @test @inferred(-1.0 .* reverse(r)) == [-4,-3,-2,-1]
        @test @inferred(reverse(r) ./ -1.0) == [-4,-3,-2,-1]
    end

    @test_broken @inferred(range(0, step=0, length=4)) == [0, 0, 0, 0]
    @test @inferred(range(0, stop=0, length=4)) == [0, 0, 0, 0]
    @test @inferred(range(0.0, step=0.0, length=4)) == [0.0, 0.0, 0.0, 0.0]
    @test @inferred(range(0.0, stop=0.0, length=4)) == [0.0, 0.0, 0.0, 0.0]
    @test @inferred(range(0, step=0.0, length=4)) == [0.0, 0.0, 0.0, 0.0]
    @test @inferred(range(0.0, step=0, length=4)) == [0.0, 0.0, 0.0, 0.0]
    @test @inferred(range(0, stop=0.0, length=4)) == [0.0, 0.0, 0.0, 0.0]
    @test @inferred(range(0.0, stop=0, length=4)) == [0.0, 0.0, 0.0, 0.0]

    z4 = 0.0 * (1:4)
    @test @inferred(z4 .+ (1:4)) == 1.0:1.0:4.0
    @test @inferred(z4 .+ z4) === z4
end

@testset "getindex" begin
    @test getindex((typemax(UInt64)//one(UInt64):typemax(UInt64)//one(UInt64)), 1) == typemax(UInt64)//one(UInt64)
end

@testset "Issue #30006" begin
    @test Base.Slice(Base.OneTo(5))[Int32(1)] == Int32(1)
    @test Base.Slice(Base.OneTo(3))[Int8(2)] == Int8(2)
    @test Base.Slice(1:10)[Int32(2)] == Int32(2)
    @test Base.Slice(1:10)[Int8(2)] == Int8(2)
    @test Base.Slice(3:5)[Int8(3)] === 3
    @test Base.Slice(3:5)[UInt(4)] === 4
end

@testset "allocation of TwicePrecision call" begin
    let
        @test @allocated(0:286.493442:360) == 0
        @test @allocated(0:286:360) == 0
    end
end

@testset "range with start and stop" begin
    for starts in [-1, 0, 1, 10]
        for stops in [-2, 0, 2, 100]
            for lengths in [2, 10, 100]
                if stops >= starts
                    @test range(starts, stops, length=lengths) === range(starts, stop=stops, length=lengths)
                end
            end
            for steps in [0.01, 1, 2]
                @test range(starts, stops, step=steps) === range(starts, stop=stops, step=steps)
            end
        end
    end
end

@testset "Reverse empty ranges" begin
    @test reverse(1:0) === 0:-1:1
    @test reverse(Base.OneTo(0)) === 0:-1:1
    # Almost `1.0:-1.0:2.0`, only different is the step which is
    # `Base.TwicePrecision(-1.0, 0.0)`
    @test reverse(1.0:0.0) === StepRangeLen(Base.TwicePrecision(1.0, 0.0),
                                            Base.TwicePrecision(-1.0, -0.0), 0)
    @test reverse(reverse(1.0:0.0)) === 1.0:0.0
end

@testset "issue #64408: empty ranges with non-IEEEFloat types" begin
    for r in (BigFloat(1):BigFloat(-1), BigFloat(1):BigFloat(1):BigFloat(-1),
              BigFloat(-1):BigFloat(-1):BigFloat(1),
              range(BigFloat(1), BigFloat(-1); step=1),
              range(BigFloat(1); stop=BigFloat(-1), step=BigFloat(1)))
        @test isempty(r)
        @test length(r) == 0
        @test eltype(r) == BigFloat
        @test collect(r) == BigFloat[]
    end
    @test BigFloat(1):BigFloat(0) == BigFloat[]
    @test BigFloat(-1):BigFloat(1) == BigFloat[-1, 0, 1]
    @test BigFloat(1):BigFloat(-1):BigFloat(-1) == BigFloat[1, 0, -1]
    @test length(BigFloat(1):BigFloat(1)) == 1
end

@testset "Empty ranges starting at infinity" begin
    for T in (Float64, BigFloat)
        x, y = T(1), T(Inf)
        @test isempty(range(y, x))
        for (a, s, b) in ((y, x, x), (y, x, -y), (-y, -x, x), (-y, -x, y))
            @test isempty(a:s:b)
            @test length(a:s:b) isa typeof(length(x:x))
        end
        @test_throws InexactError y:y
        @test_throws InexactError y:-x:x
    end
end

@testset "NaN cannot determine a range length" begin
    for T in (Float64, BigFloat)
        x, y = T(1), T(NaN)
        @test_throws InexactError x:y
        for s in (x, -x)
            @test_throws InexactError x:s:y
            @test_throws InexactError y:s:x
            @test_throws InexactError range(x, s; step=y)
        end
    end
end

@testset "Issue #30944 ranges with non-IEEEFloat types" begin
    # We want to test the creation of a range with BigFloat start or step
    @test range(big(1.0), length=10) == big(1.0):1:10
    @test range(1, step = big(1.0), length=10) == big(1.0):1:10
    @test range(1.0, step = big(1.0), length=10) == big(1.0):1:10
end

@testset "mod with ranges" begin
    for n in -10:10
        @test mod(n, 0:4) == mod(n, 5)
        @test mod(n, 1:5) == mod1(n, 5)
        @test mod(n, 2:6) == 2 + mod(n-2, 5)
        @test mod(n, Base.OneTo(5)) == mod1(n, 5)
    end
    @test mod(Int32(3), 1:5) == 3
    @test mod(big(typemax(Int))+99, 0:4) == mod(big(typemax(Int))+99, 5)
    @test_throws MethodError mod(3.141, 1:5)
    @test_throws MethodError mod(3, UnitRange(1.0,5.0))
    @test_throws MethodError mod(3, 1:2:7)
    @test_throws DivideError mod(3, 1:0)
end

@testset "clamp with unitrange" begin
    for n in -10:10
        @test clamp(n, 0:4) == clamp(n, 0, 4)
        @test clamp(n, Base.OneTo(5)) == clamp(n, 1, 5)
    end
    @test clamp(Int32(3), 1:5) === Int(3)
    @test clamp(big(typemax(Int))+99, 0:4) == 4
    @test_throws MethodError clamp(3.141, 1:5)
    @test_throws MethodError clamp(3, UnitRange(1.0,5.0))
    @test_throws MethodError clamp(3, 1:2:7)
    @test clamp(3, 1:0) == clamp(3, 1, 0) == 0
    @test clamp(-3, 1:0) == clamp(-3, 1, 0) == 1
end

@testset "issue #33882" begin
    r = StepRangeLen('a',2,4)
    @test step(r) === 2
    @test collect(r) == ['a','c','e','g']
end

@testset "diff of ranges, #36116" begin
    for r in (0:2, 0:1:2, 0.0:1.0:2.0, LinRange(0,2,3))
        @test diff(r) == diff(collect(r)) == fill(1, 2)
        @test_throws ArgumentError diff(r, dims=2)
    end
    for r in (0:2:5, 0.1:0.1:2.0, LinRange(0,2,33))
        @test diff(r) == diff(collect(r)) == [r[i+1] - r[i] for i in 1:length(r)-1]
    end
end

@testset "Return type of indexing with ranges" begin
    for T = (Base.OneTo{Int}, UnitRange{Int}, StepRange{Int,Int}, StepRangeLen{Int}, LinRange{Int})
        @test eltype(T(1:5)) === eltype(T(1:5)[1:2])
    end
end

@testset "Type-stable intersect (#32410)" begin
    for T = (StepRange{Int,Int}, StepRange{BigInt,Int}, StepRange{BigInt,BigInt})
        @test @inferred(intersect(T(1:2:5), 1:5)) == 1:2:5
        @test @inferred(intersect(1:5, T(1:2:5))) == 1:2:5
        @test @inferred(intersect(T(5:-2:1), 1:5)) == 5:-2:1
        @test @inferred(intersect(1:5, T(5:-2:1))) == 1:2:5
        @test isempty(@inferred(intersect(T(5:2:3), 1:5)))
        @test isempty(@inferred(intersect(1:5, T(5:2:3))))
    end
    @test @inferred(intersect(1:2:5, 1//1:1:5//1)) == 1:2:5
    @test @inferred(intersect(1//1:1:5//1, 1:2:5)) == 1:2:5
    @test @inferred(intersect(big(1):big(5), 3)) == 3:3
    @test @inferred(intersect(3, big(1):big(5))) == 3:3
end

@testset "eltype of range(::Integer; step::Rational, length) (#37295)" begin
    r = range(1, step=1//2, length=3)
    @test r == [1//1, 3//2, 2//1]
    @test eltype(r) === Rational{Int}
    @test typeof(step(r)) === Rational{Int}

    r = range(1//1, step=2, length=3)
    @test r == [1, 3, 5]
    @test eltype(r) === Rational{Int}
    @test typeof(step(r)) === Int

    r = range(Int16(1), step=Rational{Int8}(1,2), length=Int16(3))
    @test r == [1//1, 3//2, 2//1]
    @test eltype(r) === Rational{Int16}
    @test typeof(step(r)) === Rational{Int8}

    r = range(Rational{Int8}(1), step=Int16(2), length=Int8(3))
    @test r == [1, 3, 5]
    @test eltype(r) === Rational{Int16}
    @test typeof(step(r)) === Int16

    r = range('a', step=2, length=3)
    @test r == ['a', 'c', 'e']
    @test eltype(r) === Char
    @test typeof(step(r)) === Int

    r = range(typemax(Int)//1, step=1, length=0)
    @test isempty(r)
    @test eltype(r) === Rational{Int}
    @test typeof(step(r)) === Int

    r = range(typemin(Int), step=-1//1, length=0)
    @test isempty(r)
    @test eltype(r) === Rational{Int}
    @test typeof(step(r)) === Rational{Int}

    r = StepRangeLen(Int8(1), Int8(2), 3)
    @test r == Int8[1, 3, 5]
    @test eltype(r) === Int8
    @test typeof(step(r)) === Int8

    r = StepRangeLen(Int8(1), Int8(2), 3, 2)
    @test r == Int8[-1, 1, 3]
    @test eltype(r) === Int8
    @test typeof(step(r)) === Int8
end

@testset "length(StepRange()) type stability" begin
    for SR in (StepRange{Int,Int128}, StepRange{Int8,Int128})
        r1, r2 = SR(1, 1, 1), SR(1, 1, 0)
        @test typeof(length(r1)) == typeof(checked_length(r1)) ==
              typeof(length(r2)) == typeof(checked_length(r2))
    end
    SR = StepRange{Union{Int64,Int128},Int}
    test_length(r, l) = length(r) === checked_length(r) === l
    @test test_length(SR(Int64(1), 1, Int128(1)), Int128(1))
    @test test_length(SR(Int64(1), 1, Int128(0)), Int128(0))
    @test test_length(SR(Int64(1), 1, Int64(1)), Int64(1))
    @test test_length(SR(Int64(1), 1, Int64(0)), Int64(0))
end

@testset "LinRange eltype for element types that wrap integers" begin
    struct RealWrapper{T <: Real} <: Real
        x :: T
    end
    Base.promote_rule(::Type{S}, ::Type{RealWrapper{T}}) where {T,S<:Real} = RealWrapper{promote_type(S, T)}
    Base.:(-)(w::RealWrapper) = RealWrapper(-w.x)
    for f in [:(+), :(-), :(*), :(/)]
        @eval Base.$f(w::RealWrapper, y::RealWrapper) = RealWrapper($f(w.x, y.x))
    end
    for f in [:(<), :(==), :(<=)]
        @eval Base.$f(w::RealWrapper, y::RealWrapper) = $f(w.x, y.x)
    end
    for T in [:Float32, :Float64]
        @eval Base.$T(w::RealWrapper) = $T(w.x)
    end
    (::Type{RealWrapper{T}})(w::RealWrapper) where {T<:Real} = RealWrapper{T}(T(w.x))
    (::Type{T})(w::RealWrapper{T}) where {T<:Real} = T(w.x)
    Base.:(==)(w::RealWrapper, y::RealWrapper) = w.x == y.x
    Base.isfinite(w::RealWrapper) = isfinite(w.x)
    Base.signbit(w::RealWrapper) = signbit(w.x)

    x = RealWrapper(2)
    r1 = range(x, stop = 2x, length = 10)
    r2 = range(Int(x), stop = Int(2x), length = 10)
    for i in eachindex(r1, r2)
        @test r1[i] ≈ r2[i]
    end
    r3 = LinRange(x, 2x, 10)
    r4 = LinRange(x, 2x, 10)
    for i in eachindex(r3, r4)
        @test r3[i] ≈ r4[i]
    end
end

@testset "Bool indexing of ranges" begin
    for r in (0.0:1.0, 0:1, 0:1:1, LinRange(0, 1, 2), StepRangeLen(0, 1, 2), 0.0f0:1.0f0), s in (false:true, StepRange(true, -1, false))
        @test r[s] == collect(r)[s] == collect(r)[collect(s)]
    end

    @test_throws ArgumentError Base.OneTo(true)
    @test_throws ArgumentError Base.OneTo(true:true:true)

    @test_throws ArgumentError (1:2)[true]
    @test_throws ArgumentError (big(1):big(2))[true]
    @test_throws ArgumentError Base.OneTo(10)[true]
    @test_throws ArgumentError (1:2:5)[true]
    @test_throws ArgumentError LinRange(1,2,2)[true]
    @test_throws ArgumentError (1.0:2.0:5.0)[true]
    r = 3:2
    r2 = r[true:false]
    @test r2 == collect(r)[true:false]
    @test r.start == r2.start && r.stop == r2.stop
    @test_throws BoundsError r[true:true]
    @test_throws BoundsError r[false:true]
    r = 3:3
    r2 = r[true:true]
    @test r2 == collect(r)[true:true]
    @test r.start == r2.start && r.stop == r2.stop
    r2 = r[false:false]
    @test r2.start == 3 && r2.stop == 2
    @test_throws BoundsError r[true:false]
    @test_throws BoundsError r[false:true]
    r = 2:3
    r2 = r[false:true]
    @test r2 == collect(r)[false:true]
    @test r2.start == r2.stop == 3
    @test_throws BoundsError r[true:false]
    @test_throws BoundsError r[true:true]

    r = 2:1
    r2 = r[true:true:false]
    @test r2 == collect(r)[true:true:false]
    @test r2 isa StepRange && r2.start == 2 && r2.step == 1 && r2.stop == 1
    @test_throws BoundsError r[false:true:false]

    r = 2:2
    r2 = r[false:true:false]
    @test r2 == collect(r)[false:true:false]
    @test r2 isa StepRange && r2.start == 2 && r2.step == 1 && r2.stop == 1
    r2 = r[true:true:true]
    @test r2 == collect(r)[true:true:true]
    @test r2 isa StepRange && r2.start == 2 && r2.step == 1 && r2.stop == 2
    @test_throws BoundsError r[true:true:false]
    @test_throws BoundsError r[false:true:true]

    r = 1:2
    r2 = r[false:true:true]
    @test r2 == collect(r)[false:true:true]
    @test r2 isa StepRange && r2.start == 2 && r2.step == 1 && r2.stop == 2
    s = StepRange(true, -1, false)
    @test r[s] == collect(r)[collect(s)] == [1]
    @test Base.IdentityUnitRange(r)[s] == [1]
    @test_throws BoundsError r[true:true:false]
    @test_throws BoundsError r[true:true:true]

    r = 2:1:1
    r2 = r[true:true:false]
    @test r2 == collect(r)[true:true:false]
    @test r2 isa StepRange && r2.start == 2 && r2.step == 1 && r2.stop == 1
    @test_throws BoundsError r[false:true:false]

    r = 2:1:2
    r2 = r[false:true:false]
    @test r2 == collect(r)[false:true:false]
    @test r2 isa StepRange && r2.start == 2 && r2.step == 1 && r2.stop == 1
    r2 = r[true:true:true]
    @test r2 == collect(r)[true:true:true]
    @test r2 isa StepRange && r2.start == 2 && r2.step == 1 && r2.stop == 2
    @test_throws BoundsError r[true:true:false]
    @test_throws BoundsError r[false:true:true]

    r = 1:1:2
    r2 = r[false:true:true]
    @test r2 == collect(r)[false:true:true]
    @test r2 isa StepRange && r2.start == 2 && r2.step == 1 && r2.stop == 2
    @test_throws BoundsError r[true:true:false]
    @test_throws BoundsError r[true:true:true]

    r = 2.0:1.0:1.0
    r2 = r[true:true:false]
    @test r2 == collect(r)[true:true:false]
    @test r2 isa StepRangeLen && r2 == 2:1
    @test_throws BoundsError r[false:true:false]

    r = 2.0:1.0:2.0
    r2 = r[false:true:false]
    @test r2 == collect(r)[false:true:false]
    @test r2 isa StepRangeLen && r2 == 2:1
    r2 = r[true:true:true]
    @test r2 == collect(r)[true:true:true]
    @test r2 isa StepRangeLen && r2 == 2:2
    @test_throws BoundsError r[true:true:false]
    @test_throws BoundsError r[false:true:true]

    r = 1.0:1.0:2.0
    r2 = r[false:true:true]
    @test r2 == collect(r)[false:true:true]
    @test r2 isa StepRangeLen && r2 == 2:2
    @test_throws BoundsError r[true:true:false]
    @test_throws BoundsError r[true:true:true]

    r = StepRangeLen(2, 1, 0)
    r2 = r[true:true:false]
    @test r2 == collect(r)[true:true:false]
    @test r2 isa StepRangeLen && r2 == 2:1
    @test_throws BoundsError r[false:true:false]

    r = StepRangeLen(2, 1, 1)
    r2 = r[false:true:false]
    @test r2 == collect(r)[false:true:false]
    @test r2 isa StepRangeLen && r2 == 2:1
    r2 = r[true:true:true]
    @test r2 == collect(r)[true:true:true]
    @test r2 isa StepRangeLen && r2 == 2:2
    @test_throws BoundsError r[true:true:false]
    @test_throws BoundsError r[false:true:true]

    r = StepRangeLen(1, 1, 2)
    r2 = r[false:true:true]
    @test r2 == collect(r)[false:true:true]
    @test r2 isa StepRangeLen && r2 == 2:2
    @test_throws BoundsError r[true:true:false]
    @test_throws BoundsError r[true:true:true]

    r = LinRange(2, 1, 0)
    r2 = r[true:true:false]
    @test r2 == collect(r)[true:true:false]
    @test r2 isa LinRange && r2 == 2:1
    @test_throws BoundsError r[false:true:false]

    r = LinRange(2, 2, 1)
    r2 = r[false:true:false]
    @test r2 == collect(r)[false:true:false]
    @test r2 isa LinRange && r2 == 2:1
    r2 = r[true:true:true]
    @test r2 == collect(r)[true:true:true]
    @test r2 isa LinRange && r2 == 2:2
    @test_throws BoundsError r[true:true:false]
    @test_throws BoundsError r[false:true:true]

    r = LinRange(1, 2, 2)
    r2 = r[false:true:true]
    @test r2 == collect(r)[false:true:true]
    @test r2 isa LinRange && r2 == 2:2
    @test_throws BoundsError r[true:true:false]
    @test_throws BoundsError r[true:true:true]
end

@testset "Non-Int64 endpoints that are identical (#39798)" begin
    for T in DataType[Float16,Float32,Float64,Bool,Int8,Int16,Int32,Int64,Int128,UInt8,UInt16,UInt32,UInt64,UInt128],
        r in [ LinRange(1, 1, 10), StepRangeLen(7, 0, 5) ]
        if first(r) > typemax(T)
            continue
        end
        let start=T(first(r)), stop=T(last(r)), step=T(step(r)), length=length(r)
            @test range(  start, stop,       length) == r
            @test range(  start, stop;       length) == r
            @test range(  start; stop,       length) == r
            @test range(; start, stop,       length) == r
        end
    end
end
@testset "PR 40320 fixes" begin
    # found by nanosoldier
    @test 0.2 * (-2:2) == -0.4:0.2:0.4  # from tests of AbstractFFTs, needs Base.TwicePrecision
    @test 0.2f0 * (-2:2) == Float32.(-0.4:0.2:0.4)  # likewise needs Float64
    @test 0.2 * (-2:1:2) == -0.4:0.2:0.4

    # https://github.com/JuliaLang/julia/issues/40846
    @test 0.1 .* (3:-1:1) ≈ [0.3, 0.2, 0.1]
    @test (10:-1:1) * 0.1 == 1:-0.1:0.1
    @test 0.2 * (-2:2:2) == [-0.4, 0, 0.4]
end

@testset "IdentityUnitRange indexing" begin
    @testset "Indexing into an IdentityUnitRange" begin
        @testset for r in Any[-1:20, Base.OneTo(20)]
            ri = Base.IdentityUnitRange(r)
            @test_throws "invalid index" ri[true]
            @testset for s in Any[Base.OneTo(6), Base.OneTo{BigInt}(6), 3:6, big(3):big(6), 3:2:7]
                @test mapreduce(==, &, ri[s], ri[s[begin]]:step(s):ri[s[end]])
                @test axes(ri[s]) == axes(s)
                @test eltype(ri[s]) == eltype(ri)
            end
        end
        @testset "Bool indices" begin
            r = 1:1
            @test Base.IdentityUnitRange(r)[true:true] == r[true:true]
            @test Base.IdentityUnitRange(r)[true:true:true] == r[true:true:true]
            @test_throws BoundsError Base.IdentityUnitRange(1:2)[true:true]
            @test_throws BoundsError Base.IdentityUnitRange(1:2)[true:true:true]
        end
    end
    @testset "Indexing with IdentityUnitRange" begin
        @testset "OneTo" begin
            @testset for endpt in Any[10, big(12), UInt(11)]
                r = Base.OneTo(endpt)
                inds = Base.IdentityUnitRange(3:5)
                rs = r[inds]
                @test rs == inds
                @test axes(rs) == axes(inds)
                @test_throws BoundsError r[Base.IdentityUnitRange(-1:100)]
            end
        end
        @testset "IdentityUnitRange" begin
            @testset for r in Any[Base.IdentityUnitRange(1:4), Base.IdentityUnitRange(Base.OneTo(4)), Base.Slice(1:4), Base.Slice(Base.OneTo(4))]
                @testset for s in Any[Base.IdentityUnitRange(3:3), Base.IdentityUnitRange(Base.OneTo(2)), Base.Slice(3:3), Base.Slice(Base.OneTo(2))]
                    rs = r[s]
                    @test rs == s
                    @test axes(rs) == axes(s)
                end
                @test_throws BoundsError r[Base.IdentityUnitRange(first(r):last(r) + 1)]
            end
        end
    end
end

@testset "non 1-based ranges indexing" begin
    struct ZeroBasedUnitRange{T,A<:AbstractUnitRange{T}} <: AbstractUnitRange{T}
        a :: A
        function ZeroBasedUnitRange(a::AbstractUnitRange{T}) where {T}
            @assert !Base.has_offset_axes(a)
            new{T, typeof(a)}(a)
        end
    end

    Base.parent(A::ZeroBasedUnitRange) = A.a
    Base.first(A::ZeroBasedUnitRange) = first(parent(A))
    Base.length(A::ZeroBasedUnitRange) = length(parent(A))
    Base.last(A::ZeroBasedUnitRange) = last(parent(A))
    Base.size(A::ZeroBasedUnitRange) = size(parent(A))
    Base.axes(A::ZeroBasedUnitRange) = map(x -> Base.IdentityUnitRange(0:x-1), size(parent(A)))
    Base.getindex(A::ZeroBasedUnitRange, i::Int) = parent(A)[i + 1]
    Base.getindex(A::ZeroBasedUnitRange, i::Integer) = parent(A)[i + 1]
    Base.firstindex(A::ZeroBasedUnitRange) = 0
    function Base.show(io::IO, A::ZeroBasedUnitRange)
        show(io, parent(A))
        print(io, " with indices $(axes(A,1))")
    end

    r = ZeroBasedUnitRange(5:8)
    @test r[0:2] == r[0]:r[2]
    @test r[0:1:2] == r[0]:1:r[2]
end

@test length(range(1, 100, length=big(100)^100)) == big(100)^100
@test length(range(big(1), big(100)^100, length=big(100)^100)) == big(100)^100
@test length(0 * (1:big(100)^100)) == big(100)^100

@testset "issue #41784" begin
    # tests `in` when step equals 0
    # test for Int
    x = 41784
    @test (x in StepRangeLen(x, 0, 0)) == false
    @test (x in StepRangeLen(x, 0, rand(1:100))) == true
    @test ((x - 1) in StepRangeLen(x, 0, rand(1:100))) == false
    @test ((x + 1) in StepRangeLen(x, 0, rand(1:100))) == false

    # test for Char
    x = 'z'
    @test (x in StepRangeLen(x, 0, 0)) == false
    @test (x in StepRangeLen(x, 0, rand(1:100))) == true
    @test ((x - 1) in StepRangeLen(x, 0, rand(1:100))) == false
    @test ((x + 1) in StepRangeLen(x, 0, rand(1:100))) == false
end

@testset "issue #42528" begin
    struct Fix42528 <: Unsigned
        val::UInt
    end
    Fix42528(a::Fix42528) = a
    Base.:(<)(a::Fix42528, b::Fix42528) = a.val < b.val
    Base.:(>=)(a::Fix42528, b::Fix42528) = a.val >= b.val
    Base.:(+)(a::Fix42528, b::Fix42528) = a.val+b.val
    Base.promote_rule(::Type{Fix42528}, ::Type{<:Unsigned}) = Fix42528
    Base.show(io::IO, ::MIME"text/plain", a::Fix42528) = print(io, "Fix42528(", a.val, ')')
    Base.show(io::IO, a::Fix42528) = print(io, "Fix42528(", a.val, ')')
    function Base.:(-)(a::Fix42528, b::Fix42528)
        a.val < b.val && throw(DomainError("Can't subtract, result outside of domain"))
        return a.val - b.val
    end
    Base.one(::Type{Fix42528}) = Fix42528(0x1)
    @test Fix42528(0x0):Fix42528(0x1) == [Fix42528(0x0), Fix42528(0x01)]
    @test iszero(length(Fix42528(0x1):Fix42528(0x0)))
    @test_throws DomainError Fix42528(0x0) - Fix42528(0x1)
end

let r = Ptr{Cvoid}(20):-UInt(2):Ptr{Cvoid}(10)
    @test isempty(r)
    @test length(r) == 0
    @test count(i -> true, r) == 0
    @test isempty(collect(r))
    @test first(r) === Ptr{Cvoid}(20)
    @test step(r) === -UInt(2)
    @test last(r) === Ptr{Cvoid}(10)
end

# test behavior of wrap-around and promotion of empty ranges (#35711)
@test length(range(0, length=UInt(0))) === UInt(0)
@test isempty(range(0, length=UInt(0)))
@test length(range(typemax(Int), length=UInt(0))) === UInt(0)
@test isempty(range(typemax(Int), length=UInt(0)))
@test length(range(0, length=UInt(0), step=UInt(2))) == UInt(0)
@test isempty(range(0, length=UInt(0), step=UInt(2)))
@test length(range(typemax(Int), length=UInt(0), step=UInt(2))) === UInt(0)
@test isempty(range(typemax(Int), length=UInt(0), step=UInt(2)))
@test length(range(typemax(Int), length=UInt(0), step=2)) === UInt(0)
@test isempty(range(typemax(Int), length=UInt(0), step=2))
@test length(range(typemax(Int), length=0, step=UInt(2))) === 0
@test isempty(range(typemax(Int), length=0, step=UInt(2)))

@testset "range with an unsigned length of zero" begin
    for L in (UInt8, UInt16, UInt32, UInt64, UInt128)
        # `L` can be narrower than the type of the start or stop, or not
        for T in (Int8, Int16, Int32, Int64, Int128, BigInt, UInt64, Float64, Rational{Int})
            r = @inferred range(T(5); length=L(0))
            @test isempty(r)
            @test length(r) == 0
            @test first(r) == 5
            @test typeof(r) === typeof(range(T(5); length=L(1)))
            r = @inferred range(; stop=T(5), length=L(0))
            @test isempty(r)
            @test length(r) == 0
            @test first(r) == 6
            @test typeof(r) === typeof(range(; stop=T(5), length=L(1)))
        end
        @test range(5; length=L(0)) == 5:4
        @test isempty(range('c'; length=L(0)))
        @test isempty(range(; stop='c', length=L(0)))
        # shorter by one than a range with one element
        @test range(5; length=L(1)) == range(; stop=5, length=L(1)) == 5:5
    end
    # the empty range is the same as with a signed length
    @test range(5; length=0x00) === range(5; length=0) === 5:4
    @test range(; stop=5, length=0x00) === range(; stop=5, length=0) === 6:5
end

@test length(range(1, length=typemax(Int128))) === typemax(Int128)

@testset "firstindex(::StepRange{<:Base.BitInteger})" begin
    test_firstindex(x) = firstindex(x) === first(Base.axes1(x))
    for T in Base.BitInteger_types, S in Base.BitInteger_types
        @test test_firstindex(StepRange{T,S}(1, 1, 1))
        @test test_firstindex(StepRange{T,S}(1, 1, 0))
    end
    @test test_firstindex(StepRange{Union{Int64,Int128},Int}(Int64(1), 1, Int128(1)))
    @test test_firstindex(StepRange{Union{Int64,Int128},Int}(Int64(1), 1, Int128(0)))
end

@testset "PR 49516" begin
    struct PR49516 <: Signed
        n::Int
    end
    PR49516(f::PR49516) = f
    Base.:*(x::Integer, f::PR49516) = PR49516(*(x, f.n))
    Base.:+(f1::PR49516, f2::PR49516) = PR49516(+(f1.n, f2.n))
    Base.show(io::IO, f::PR49516) = print(io, "PR49516(", f.n, ")")

    srl = StepRangeLen(PR49516(1), PR49516(2), 10)
    @test sprint(show, srl) == "PR49516(1):PR49516(2):PR49516(19)"
end

@testset "Inline StepRange Construction #49270" begin
    x = rand(Float32, 80)
    a = rand(round(Int, length(x) / 2):length(x), 10^6)

    function test(x, a)
        c = zero(Float32)

        @inbounds for j in a
            for i in 1:8:j
                c += x[i]
            end
        end

        return c
    end

    llvm_ir(f, args) = sprint((io, args...) -> code_llvm(io, args...; debuginfo=:none), f, Base.typesof(args...))

    ir = llvm_ir(test, (x, a))
    @test !occursin("steprange_last", ir)
    @test !occursin("_colon", ir)
    @test !occursin("StepRange", ir)
end

# DimensionMismatch and LazyString
function check_ranges(rx, ry)
    if length(rx) != length(ry)
        throw(DimensionMismatch(lazy"length of rx, $(length(rx)), does not equal length of ry, $(length(ry))"))
    end
    rx, ry
end
@test Core.Compiler.is_foldable(Base.infer_effects(check_ranges, (UnitRange{Int},UnitRange{Int})))
# TODO JET.@test_opt check_ranges(1:2, 3:4)

@testset "checkbounds overflow (#26623)" begin
    # the reported issue:
    @test_throws BoundsError (1:3:4)[typemax(Int)÷3*2+3]

    # a case that using mul_with_overflow & add_with_overflow might get wrong:
    @test (-10:2:typemax(Int))[typemax(Int)÷2+2] == typemax(Int)-9
end

@testset "collect with specialized vcat" begin
    # Specialized range concatenation must check its aggregate allocation length.
    overflow_dim = Int(typemax(UInt) ÷ 3 + 1)
    overflow_range = 1:overflow_dim
    @test_throws OverflowError vcat(overflow_range, overflow_range, overflow_range)

    struct OneToThree <: AbstractUnitRange{Int} end
    Base.size(r::OneToThree) = (3,)
    Base.first(r::OneToThree) = 1
    Base.length(r::OneToThree) = 3
    Base.last(r::OneToThree) = 3
    function Base.getindex(r::OneToThree, i::Int)
        checkbounds(r, i)
        i
    end
    Base.vcat(r::OneToThree) = r
    r = OneToThree()
    a = Array(r)
    @test a isa Vector{Int}
    @test a == r
    @test collect(r) isa Vector{Int}
    @test collect(r) == r
end

@testset "isassigned" begin
    for (r, val) in ((1:3, 3), (1:big(2)^65, big(2)^65))
        @test isassigned(r, lastindex(r))
        # test that the indexing actually succeeds
        @test r[end] == val
        @test_throws ArgumentError isassigned(r, true)
    end

end

@testset "unsigned index #44895" begin
    x = range(-1,1,length=11)
    @test x[UInt(1)] == -1.0
    a = StepRangeLen(1,2,3,2)
    @test a[UInt(1)] == -1
end

@testset "StepRangeLen of CartesianIndex-es" begin
    CIstart = CartesianIndex(2,3)
    CIstep = CartesianIndex(1,1)
    r = StepRangeLen(CIstart, CIstep, 4)
    @test length(r) == 4
    @test first(r) == CIstart
    @test step(r) == CIstep
    @test last(r) == CartesianIndex(5,6)
    @test r[2] == CartesianIndex(3,4)

    @test repr(r) == "StepRangeLen($CIstart, $CIstep, 4)"

    r = StepRangeLen(CartesianIndex(), CartesianIndex(), 3)
    @test all(==(CartesianIndex()), r)
    @test length(r) == 3
    @test repr(r) == "StepRangeLen(CartesianIndex(), CartesianIndex(), 3)"

    errmsg = ("deliberately unsupported for CartesianIndex", "StepRangeLen")
    @test_throws errmsg range(CartesianIndex(1), step=CartesianIndex(1), length=3)
end

@testset "logrange" begin
    # basic idea
    @test logrange(2, 16, 4) ≈ [2, 4, 8, 16]
    @test logrange(1/8, 8.0, 7) ≈ [0.125, 0.25, 0.5, 1.0, 2.0, 4.0, 8.0]
    @test logrange(1000, 1, 4) ≈ [1000, 100, 10, 1]
    @test logrange(1, 10^9, 19)[1:2:end] ≈ 10 .^ (0:9)

    # endpoints
    @test logrange(0.1f0, 100, 33)[1] === 0.1f0
    @test logrange(0.789, 123_456, 135_790)[[begin, end]] == [0.789, 123_456]
    @test logrange(nextfloat(0f0), floatmax(Float32), typemax(Int))[end] === floatmax(Float32)
    @test logrange(nextfloat(Float16(0)), floatmax(Float16), 66_000)[end] === floatmax(Float16)
    @test first(logrange(pi, 2pi, 3000)) === logrange(pi, 2pi, 3000)[1] === Float64(pi)
    if Int == Int64
        @test logrange(0.1, 1000, 2^54)[end] === 1000.0
    end

    # empty, only, constant
    @test first(logrange(1, 2, 0)) === 1.0
    @test last(logrange(1, 2, 0)) === 2.0
    @test collect(logrange(1, 2, 0)) == Float64[]
    @test only(logrange(2pi, 2pi, 1)) === logrange(2pi, 2pi, 1)[1] === 2pi
    @test logrange(1, 1, 3) == fill(1.0, 3)

    # subnormal Float64
    x = logrange(1e-320, 1e-300, 21) .* 1e300
    @test x ≈ logrange(1e-20, 1, 21) rtol=1e-6

    # types
    @test eltype(logrange(1, 10, 3)) == Float64
    @test eltype(logrange(1, 10, Int32(3))) == Float64
    @test eltype(logrange(1, 10f0, 3)) == Float32
    @test eltype(logrange(1f0, 10, 3)) == Float32
    @test eltype(logrange(1, big(10), 3)) == BigFloat
    @test logrange(big"0.3", big(pi), 50)[1] == big"0.3"
    @test logrange(big"0.3", big(pi), 50)[end] == big(pi)

    # more constructors
    @test logrange(1,2,length=3) === Base.LogRange(1,2,3) == Base.LogRange{Float64}(1,2,3)
    @test logrange(1f0, 2f0, length=3) == Base.LogRange{Float32}(1,2,3)

    # errors
    @test_throws UndefKeywordError logrange(1, 10)  # no default length
    @test_throws ArgumentError logrange(1, 10, -1)  # negative length
    @test_throws ArgumentError logrange(1, 10, 1) # endpoints must not differ
    @test_throws DomainError logrange(1, -1, 3)   # needs complex numbers
    @test_throws DomainError logrange(-1, -2, 3)  # not supported, for now
    @test_throws MethodError logrange(1, 2+3im, length=4)  # not supported, for now
    @test_throws ArgumentError logrange(1, 10, 2)[true]  # bad index
    @test_throws BoundsError logrange(1, 10, 2)[3]
    @test_throws ArgumentError Base.LogRange{Int}(1,4,5)  # no integer ranges
    @test_throws MethodError Base.LogRange(1,4, length=5)  # type does not take keyword
    # (not sure if these should ideally be DomainError or ArgumentError)
    @test_throws DomainError logrange(1, Inf, 3)
    @test_throws DomainError logrange(0, 2, 3)
    @test_throws DomainError logrange(1, NaN, 3)
    @test_throws DomainError logrange(NaN, 2, 3)

    # printing
    @test repr(Base.LogRange(1,2,3)) == "LogRange{Float64}(1.0, 2.0, 3)"  # like 2-arg show
    @test repr("text/plain", Base.LogRange(1,2,3)) == "3-element Base.LogRange{Float64, Base.TwicePrecision{Float64}}:\n 1.0, 1.41421, 2.0"
    @test repr("text/plain", Base.LogRange(1,2,0)) == "LogRange{Float64}(1.0, 2.0, 0)"  # empty case
end

@testset "_log_twice64_unchecked" begin
    # it roughly works
    @test big(Base._log_twice64_unchecked(exp(1))) ≈ 1.0
    @test big(Base._log_twice64_unchecked(exp(123))) ≈ 123.0

    # it gets high accuracy
    @test abs(big(log(4.0)) - log(big(4.0))) < 1e-16
    @test abs(big(Base._log_twice64_unchecked(4.0)) - log(big(4.0))) < 1e-30

    # it handles subnormals
    @test abs(big(Base._log_twice64_unchecked(1e-310)) - log(big(1e-310))) < 1e-20

    # it accepts negative, NaN, etc without complaint:
    @test Base._log_twice64_unchecked(-0.0).lo isa Float64
    @test Base._log_twice64_unchecked(-1.23).lo isa Float64
    @test Base._log_twice64_unchecked(NaN).lo isa Float64
    @test Base._log_twice64_unchecked(Inf).lo isa Float64
end

@testset "OneTo promotion" begin
    struct MyUnitRange{T} <: AbstractUnitRange{T}
        range::UnitRange{T}
    end
    Base.first(r::MyUnitRange) = first(r.range)
    Base.last(r::MyUnitRange) = last(r.range)
    Base.size(r::MyUnitRange) = size(r.range)
    Base.length(r::MyUnitRange) = length(r.range)
    Base.getindex(r::MyUnitRange, i::Int) = getindex(r.range, i)
    @test promote(MyUnitRange(2:3), Base.OneTo(3)) == (2:3, 1:3)
    @test promote(MyUnitRange(UnitRange(3.0, 4.0)), Base.OneTo(3)) == (3.0:4.0, 1.0:3.0)
end

@testset "StepRangeLen indexing with implicit conversion (#61580) " begin
    # testing direct path where the result type of range arithmetic
    # will implicitly convert to element type.
    struct Num61580
        x::Float64
        global _mknum(x::Float64) = new(x)
    end
    Base.convert(::Type{Num61580}, x::Real) = _mknum(Float64(x))
    r1 = StepRangeLen{Num61580,Float64,Float64,Int64}(0.0, 1.0, 5, 1)
    @test r1[1] === convert(Num61580, 0.0)

    # a more concrete example where the result of range arithmetic
    # is already of the element type.
    r2 = range(Time(0), step = Hour(9), length = 3)
    @test r2[begin:end] == [Time(0), Time(9), Time(18)]  # can be indexed
end

@testset "StepRange(::StepRangeLen)" begin
    ind = StepRangeLen(2, -1, 2)
    @test StepRange(ind) == ind
    @test StepRange(ind) isa StepRange{eltype(ind), typeof(step(ind))}
    @test StepRange{Int8}(ind) == ind
    @test StepRange{Int8}(ind) isa StepRange{Int8}
    @test StepRange{Int8,Int8}(ind) == ind
    @test StepRange{Int8,Int8}(ind) isa StepRange{Int8,Int8}

    r = StepRangeLen(3, 0, 4)
    @test_throws "step cannot be zero" StepRange(r)

    r = StepRangeLen(Date(2020,1,1), Day(1), 4)
    @test StepRange(r) == r
    @test StepRange(r) isa StepRange{Date,Day}
end

@testset "cmp of a long range with a prefix" begin
    lo, hi = typemin(Int), typemax(Int)
    for r in (lo:hi, 0:hi, hi:-1:lo, 0//1:hi//1, hi//1:-1//1:0//1)
        v = eltype(r)[]
        for x in Iterators.take(r, 4)
            @test cmp(r, v) == 1
            @test cmp(v, r) == -1
            push!(v, x)
        end
    end
    @test cmp(0//1:hi//1, 0//1:3//1) == 1
    @test cmp(hi//1:-1//1:0//1, hi//1:-1//1:(hi-3)//1) == 1
end

@testset "long ranges with empty axes" begin
    for r in (typemin(Int):typemax(Int), typemax(Int):-1:typemin(Int), zero(UInt):typemax(UInt)),
        v in (Int[], LinRange(0, 1, 0), StepRangeLen(1, 1, 0))
        @test r != v
        @test v != r
        @test !isequal(r, v)
        @test !isequal(v, r)
    end
end

@testset "cmp of integer ranges whose length overflows" begin
    lo, hi = typemin(Int), typemax(Int)
    # In lexicographic order
    ranges = AbstractRange[
        1:0,
        lo:lo,
        lo:0,
        lo:hi,
        lo:2:0,
        lo:2:hi,
        0:0,
        0:-1:lo,
        0:5,
        0:1:6,
        0:hi,
        0:2:4,
        0:2:hi,
        5:5,
        5:-1:lo,
        hi:hi,
        hi:-1:5,
        hi:-1:0,
        hi:-1:lo,
        Base.IdentityUnitRange(2:3),
        Base.IdentityUnitRange(2:hi),
    ]
    for (i, a) in pairs(ranges), (j, b) in pairs(ranges)
        @test cmp(a, b) == cmp(i, j)
    end
    @test sort([0:hi, 0:5]) == [0:5, 0:hi]
    @test cmp(UInt(0):typemax(UInt), UInt(0):UInt(5)) == 1
    @test cmp(Int128(0):typemax(Int128), 0:5) == 1
end

const EXAMPLE_RANGES = AbstractRange[
    1:10,
    1:5,
    1:0,
    1:1,
    3:2,
    3:0,
    10:-1:1,
    1:2:10,
    10:-2:1,
    LinRange(1.0, 10.0, 10),
    LinRange(10.0, 1.0, 10),
    1e10:1.99:(1e10 + 2),
    1e10:(1.99+eps()):(1e10 + 2),
    StepRangeLen(1, 2, 5),
    StepRangeLen(10, -2, 5),
    UInt8(1):UInt8(10),
    UInt8(10):-UInt8(1):UInt8(1),
    'a':'z',
    LinRange(0.3376448676263234, 1.509664528429199, 3),
    range(0.3376448676263234, step=0.5860098304014378, length=3),
    # Some of these share the first and the last element, but not those in between
    0:0.1:0.30000000000000004,
    range(0, 0.30000000000000004, length=4),
    0:0.1:0.5000000000000001,
    LinRange(0.0, 0.8, 5),
    LinRange(0.0, 1.0, 6),
    StepRange{Date,Period}(Date(2019, 1, 1), Month(1), Date(2019, 4, 1)),
    StepRange{Date,Period}(Date(2019, 1, 1), Day(30), Date(2019, 4, 1)),
    # `==` and `isequal` disagree about the first elements
    StepRangeLen(NaN, 1.0, 3),
    StepRangeLen(NaN, 1.0, 4),
    UnitRange(-0.0, 2.0),
    UnitRange(0.0, 2.0),
]

@testset "cmp(::AbstractRange, ::AbstractRange)" begin
    # StepRangeLen uses the same reference, step and offset throughout a shared prefix.
    n = 10^9
    for a in (LinRange(0., 1., n), LinRange{Int}(1, n, n), 0.:n-1, StepRangeLen(1, 1, n))
        @test a == copy(a)
        @test cmp(a, copy(a)) == 0
    end
    @test cmp(StepRangeLen(0., 0.1, n), StepRangeLen(0., 0.1, n+1)) == -1
    @test cmp(StepRangeLen(1, 1, n+1), StepRangeLen(1, 1, n)) == 1

    for a in EXAMPLE_RANGES, b in EXAMPLE_RANGES
        @test try cmp(a, b) catch e; e end == try cmp(collect(a), collect(b)) catch e; e end
    end

    # Too long to compare all elements
    n = Int64(10)^15
    @test cmp(1:n, 1:n) == 0
    @test cmp(1:n, 1:n+1) == -1
    @test cmp(n:-2:1, n:-2:3) == 1
    @test cmp(1:2:n, 1:3:n) == -1
end

@testset "Machine steps with BigInt references" begin
    for T in (Int8, Int16, Int32, Int64, Int128)
        r = StepRangeLen(big(1), T(1), 3)
        @test step(@inferred reverse(r)) === -one(T)
        @test step(@inferred -r) === -one(T)
        @test step(@inferred broadcast(-, r, r)) === zero(T)
        @test step(@inferred 2r) === step(@inferred r*2) === 2*one(T)
        for d in (typemin(T), typemax(unsigned(T)))
            s = StepRangeLen(big(1), d, 3)
            @test step(s .- s) === zero(d)
        end
    end
    r = StepRangeLen(big(1), true, 3)
    @test step(@inferred reverse(r)) === -1
    @test step(@inferred 2r) === step(@inferred r*2) === 2
    z = StepRangeLen(big(1), UInt(0), 3)
    @test step(z * -1) === step(-1 * z) === UInt(0)
    @test step(StepRangeLen(big(1), typemin(Int), 1) * 2) === 0
    # The machine step and displacement can still overflow.
    a = StepRangeLen(big(1), big(1), 3)
    b = StepRangeLen(big(1), typemin(Int), 3)
    @test_broken step(a .- b) == 1 - big(typemin(Int))
    r = StepRangeLen(big(1), typemax(Int), 3)
    @test_broken first(reverse(r)) == 1 + 2 * big(typemax(Int))

    # These steps wrap in their machine types. The displacement must use
    # the same arithmetic to recover the elements on the left of the reference.
    for T in (Int, Int128)
        d = typemin(T)
        r = @inferred reverse(StepRangeLen(big(1), d, 2))
        @test step(r) === -d
        @test collect(r) == [1 + big(d), big(1)]
        for d in (one(unsigned(T)), typemax(unsigned(T)) ÷ 2)
            r = StepRangeLen(big(1), d, 3, 3)
            for s in ((@inferred -r), (@inferred r * -1), (@inferred -1 * r))
                @test step(s) === -d
                @test collect(s) == [2 * big(d) - 1, big(d) - 1, big(-1)]
            end
        end
    end
    for T in (Int8, Int16, Int32, Int64), d in (-one(T), typemin(T))
        T === Int && d == typemin(T) && continue
        sizeof(T) > sizeof(UInt) && continue
        r = StepRangeLen(big(1), d, 3, 3)
        for s in ((@inferred UInt(2) * r), (@inferred r * UInt(2)))
            @test step(s) === UInt(2) * d
            @test collect(s) == [2 - 4 * big(d), 2 - 2 * big(d), big(2)]
        end
    end
end

@testset "narrow steps with wide elements" begin
    for d in (Int8(1), Int16(1), Int32(1))
        r = StepRangeLen(7, d, 3)
        @test typeof(@inferred reverse(r)) === typeof(@inferred -r) === typeof(r)
        @test typeof(@inferred broadcast(-, r)) === typeof(@inferred broadcast(-, 1, r)) === typeof(r)
        for s in (r, 7:d:9)
            @test typeof(@inferred broadcast(*, d, s)) === typeof(@inferred broadcast(*, s, d)) === typeof(r)
        end
    end
    # A wider step would change the type even when no arithmetic overflows.
    r = StepRangeLen(1000, Int8(-128), 8)
    v = collect(r)
    @test_broken collect(reverse(r)) == reverse(v)
    @test_broken collect(-r) == collect(.-r) == -v
    @test_broken collect(1 .- r) == 1 .- v
    for a in (Int8(-1), Int8(3)) # the product of the steps is no Int8
        @test_throws OverflowError a .* r
        @test_throws OverflowError r .* a
    end
    r = StepRangeLen(0, Int8(100), 4)
    v = collect(r)
    @test collect(reverse(r)) == reverse(v)
    @test collect(-r) == collect(.-r) == -v
    @test collect(1 .- r) == 1 .- v
    @test collect(Int8(-1) .* r) == collect(r .* Int8(-1)) == -v
    @test_throws OverflowError Int8(3) .* r
    @test_throws OverflowError r .* Int8(3)
    @test collect(3 .* r) == collect(r .* 3) == 3 .* v
end

@testset "a scaled step that wraps around in its narrow type" begin
    for (r, x) in ((0:Int8(2):2, Int8(127)), (0:Int16(300):900, Int16(200)), (0:0xc8:600, 0x02),
                   (0x0000000000000005:Int8(-1):0x0000000000000003, Int8(-128)), (big(0):Int8(100):200, Int8(3)),
                   (StepRangeLen(1.5, Int8(100), 3), Int8(3)), (StepRangeLen(1//2, Int8(100), 3), Int8(3)))
        @test_throws OverflowError r .* x
        @test_throws OverflowError x .* r
    end
    # the step is not used, or every element wraps around as the step does, or none can show the step
    for (r, x) in ((0:Int8(2):0, Int8(127)), (0:Int8(2):-1, Int8(127)), (Int8(0):Int8(100):Int8(100), Int8(3)),
                   (0:typemax(Int)÷2+1:typemax(Int)÷2+1, 4), (0:typemax(Int):typemax(Int), typemax(Int)), (StepRangeLen(1e300, Int8(100), 3), Int8(3)))
        @test collect(r .* x) == collect(x .* r) == collect(r) .* x
        @test typeof(step(r .* x)) === typeof(step(r) * x)
    end
    r = 0:Int8(2):8
    @test (@inferred broadcast(*, r, Int8(15))) === (@inferred broadcast(*, Int8(15), r)) === StepRangeLen(0, Int8(30), 5)
end

@testset "signed strides on unsigned ranges and overflowing step products" begin
    for T in (UInt8, UInt16, UInt32, UInt64, UInt128)
        # an empty slice at the end of the type has no room for a step of -1, but it's no error
        for (r, i) in ((typemax(T):one(T):typemax(T), 1), (T(5):one(T):T(5), 1), (T(5):one(T):T(5), 2))
            u = r[Int8(i):Int8(-1):Int8(i+1)]
            @test isempty(u) && eltype(u) === T
        end
        for r in (T(0):T(1):T(9), StepRangeLen(T(0), T(1), 10)),
                s in (3:-1:1, Int8(4):Int8(-2):Int8(2))
            u = r[s]
            @test eltype(u) === T
            @test collect(u) == collect(r)[s]
            @test step(u) == step(s)
            @test !issorted(u)
            @test sum(u) == sum(collect(u))
        end
        @test (1:-1:-2)[T(1):T(2):T(3)] == [1, -1]
    end
    for T in (Int8, Int16, Int32, Int64, Int128)
        r = zero(T):typemin(T):typemin(T)
        if sizeof(T) < sizeof(Int)
            @test collect(r[2:-1:1]) == reverse(collect(r))
        else # the step 2^63 or 2^127 doesn't fit
            @test_throws OverflowError r[2:-1:1]
        end
        @test r[2:-1:2] == [typemin(T)]
        sizeof(T) < sizeof(Int) || @test (@inferred r[1:1:0]) isa StepRange{T,T}
    end
end

@testset "counted ends of ordinal ranges" begin
    for r in ('a':'c', 'f':-2:'a', 1//3:1//3:5//3, Date(2024):Day(1):Date(2024,1,5)),
            f in (first, last), n in 0:6
        @test f(r, n) == f(collect(r), n)
    end
    for T in (Int8, Int16, Int32, Int64, Int128), f in (first, last), n in 0:3
        r = zero(T):typemin(T):typemin(T)
        @test f(r, n) == f(collect(r), n)
    end
end

@testset "reverse with a large unsigned step" begin
    for T in (UInt8, UInt16, UInt32, UInt64, UInt128), st in (typemax(T), one(T) << (8sizeof(T)-1))
        r = StepRange(zero(T), st, st)
        @test collect(reverse(r)) == reverse(collect(r))
    end
end

@testset "positive strides with a narrow signed step" begin
    for r in (Int8(-128):Int8(65):Int8(127), Int8(127):Int8(-65):Int8(-128),
              StepRangeLen(Int8(-128), Int8(65), 4), StepRangeLen(Int8(127), Int8(-65), 4))
        for s in (Int8(1):Int8(2):Int8(3), Int8(3):Int8(-2):Int8(1))
            @test collect(r[s]) == collect(r)[s]
        end
    end
end

# The type of a sum is the common one of the length, the elements and the step,
# provisional, crutcher/verne#3582
@testset "type of the sum of a range from $T by $S" for T in (Int8, UInt8, Int32, UInt32, Int, UInt, Int128),
        S in (Int8, UInt8, UInt16, Int, UInt, UInt128)
    r = StepRange(T(1), S(2), T(7))
    @test (@inferred sum(r)) === promote_type(typeof(length(r)), T, S)(16)
    @test sum(r[1:0]) === promote_type(typeof(length(r)), T, S)(0)
end
# So ranges of small integers with a step of their type have an `Int` as their sum
range_sum_type(T) = sizeof(T) < sizeof(Int) ? Int : typeof(sum(T[]))
@testset "integer range sums" begin
    for T in (Int8, UInt8, Int16, UInt16, Int32, UInt32, Int64, UInt64, Int128, UInt128)
        lo, hi = typemin(T), typemax(T)
        for r in (T(2):T(1), T(0):T(3), T(0):T(3):T(12), T(8):-2:T(0), hi-T(9):hi)
            @test (@inferred sum(r)) === sum(collect(r)) % range_sum_type(T)
        end
        for r in (lo:hi, lo:hi-one(T), zero(T):hi, lo:T(2):hi, StepRange(hi, -1, lo))
            n = abs(big(last(r))-first(r)) ÷ abs(big(step(r))) + 1
            s = (big(first(r)) + last(r)) * n ÷ 2
            @test (@inferred sum(r)) === s % range_sum_type(T)
        end
    end
end

@testset "integer sums when the stored count is narrow" begin
    for T in (Int8, Int16, Int32, UInt8, UInt16, UInt32), n in (3, 64, 126), off in (1, 2)
        for d in (T <: Signed ? (1, -1) : (1,))
            a = d > 0 ? typemax(T) : typemin(T)
            r = StepRangeLen{T,T,T,T}(a, T(d), n, off)
            @test (@inferred sum(r)) === sum(collect(r))
        end
    end
    r = StepRangeLen{Int16,Int16,Int16,Int16}(Int16(32704), Int16(1), 128)
    @test sum(r) === sum(collect(r)) === -64
    for T in (Int8, UInt8, Int16, UInt16), a in (one(T), typemax(T))
        r = StepRangeLen{T,T,T,T}(a, one(T), 2)
        @test (@inferred sum(r)) === sum(collect(r))
    end
end

@testset "Floating reference and integer stride" begin
    # A machine step and displacement can wrap together. Changing just
    # the step, or changing just the displacement, loses these results.
    for T in (Int, Int128)
        d = typemin(T)
        r = StepRangeLen(0.5, d, 2)
        s = @inferred reverse(r)
        @test s === StepRangeLen(0.5, d, 2, 2)
        @test collect(s) == reverse(collect(r))
        @test_broken first(StepRangeLen(0.5, d, 2, 2)) == 0.5 - Float64(d) # direct construction, #376
        u = StepRangeLen(0.5, one(unsigned(T)), 3, 3)
        @test collect(@inferred -u) == [1.5, 0.5, -0.5]
        # A zero multiplier may require a floating step to keep signed zeros.
        Z = StepRangeLen{Float64,Float64,Float64,Int}
        @test collect(@inferred Z u * -1) == collect(@inferred Z -1 * u) == [1.5, 0.5, -0.5]
    end
    for d in (UInt(1), UInt128(2), typemax(UInt128), typemin(Int)), n in (5, UInt(5))
        for k in (2, 4)
            r = StepRangeLen(0.5, d, n, k)
            v = [0.5 + Float64((i-k)*big(d)) for i in 1:5]
            @test_broken collect(r) == v
            if n isa Int && (d == 1 || d == 2)
                @test collect(reverse(r)) == reverse(v)
            else
                @test_broken collect(reverse(r)) == reverse(v)
            end
            @test_broken collect(r[5:-1:1]) == reverse(v)
            @test_broken collect(r[5:-2:1]) == v[5:-2:1]
            @test sum(r) == sum(v)
        end
    end
end

@testset "Integer strides of floating ranges have a fixed type" begin
    for n in (5, big(5)), d in (1, 1.), i in (1, big(1))
        r = StepRangeLen(1., d, n)
        @test typeof(r[i:5i]) === typeof(r[i:4i])
        @test isequal(collect(r[i:5i]), collect(r))
    end
    for d in (big(1), big(0.5), 0.5)
        r = StepRangeLen(0.5f0, d, 5)
        @test typeof(r[1:5]) === typeof(r[1:4])
        @test isequal(collect(r[1:5]), collect(r))
    end
    r = StepRangeLen(1.0, 1, 5)
    @test (@inferred r[1:4][1:3]) === StepRangeLen(1.0, 1, 3)
    @test (@inferred reverse(@inferred reverse(r))) === (@inferred -(@inferred -r)) === r
    Z = StepRangeLen{Float64,Float64,Float64,Int}
    @test (@inferred Z broadcast(*, 2, r)) === StepRangeLen(2.0, 2, 5)
    @test 2 .* (2 .* r) === (r .* 2) .* 2 === StepRangeLen(4.0, 4, 5)
    for d in (Int8(1), Int(1), UInt(1), Int128(1), UInt128(1))
        r = StepRangeLen(0.5, d, 5)
        @test (@inferred r[1:5]).step === (@inferred r[1:4]).step === d * 1
        @test reverse(r).step === (.-r).step === (2 .- r).step === -signed(d)
        @test (r .* 2).step === (2 .* r).step === 2 * d
    end
    for d in (typemin(Int), typemax(UInt), typemin(Int128), typemax(UInt128))
        r = StepRangeLen(0.5, d, 5, 3)
        v = [0.5 + Float64((i-3)*big(d)) for i in 1:5]
        @test_broken collect(-r) == -v
        @test_broken collect(.-r) == -v
        @test_broken collect(2 .* r) == collect(r .* 2) == 2 .* v
        @test_broken collect(r[5:-2:1]) == v[5:-2:1]
    end
end

@testset "Integer reference and floating stride" begin
    r = StepRangeLen{Float64,UInt8,Float64,UInt8}(0xff, 0., 200)
    @test sum(r) == sum(collect(r)) == 51000.0
    # an unsigned offset doesn't wrap (crutcher/verne#3585)
    @test collect(StepRangeLen(-1, 0.5, UInt(5), UInt(3))) == [-2.0, -1.5, -1.0, -0.5, 0.0]
    @test sum(StepRangeLen{Union{Float32,Float64}}(0.5, 1., 0)) == 0.0
    for a in (-1, typemin(Int), Int8(-127)), d in (0.5, -0.25),
        n in (UInt(0), UInt(5), 5), k in 1:max(1,n)
        r = StepRangeLen(a, d, n, k)
        @test sum(r) == sum(collect(r))
    end
end

@testset "StepRangeLen sums with integer storage" begin
    for T in (Int8, UInt8, Int16, UInt16, Int, UInt, Int128, UInt128)
        for r in (StepRangeLen{T}(1, 1, 100), StepRangeLen{T}(1, 1, 0),
                  StepRangeLen(T(20), T(1), UInt(31), UInt(21)),
                  StepRangeLen(T(0), T(1), 24), StepRangeLen(typemax(T), -1, 10))
            @test (@inferred sum(r)) === sum(collect(r))
        end
    end
    y = typemax(Int) ÷ 16
    @test (@inferred sum(y .* (-10:10))) === 0
end

@testset "offsets narrower than the elements" begin
    for T in (Int128, UInt128)
        r = StepRangeLen(T(20), T(1), UInt(31), UInt(21))
        @test collect(r) == T.(0:30)
        @test collect(r[1:10]) == T.(0:9)
    end
end

@testset "empty slices at integer boundaries" begin
    for T in (Int8, UInt8, Int, UInt, Int128, UInt128)
        a, b = typemin(T), typemax(T)
        # an empty slice whose ends don't fit is an error, see JuliaLang/julia#64284
        @test_throws Union{OverflowError,InexactError} (a:one(T):a)[1:0]
        @test_throws Union{OverflowError,InexactError} (b:b)[2:1]
        @test_throws Union{OverflowError,InexactError} StepRange(b, -1, b)[1:0]
        @test first((a+one(T):b)[1:0]) == a+one(T)
    end
end

struct SliceIndex <: AbstractRange{Int}
    calls::Base.RefValue{Int}
end
Base.first(::SliceIndex) = 1
Base.last(::SliceIndex) = 3
Base.length(::SliceIndex) = 3
Base.step(s::SliceIndex) = (s.calls[] += 1; 1)
let s = SliceIndex(Ref(0))
    @test (2:2:8)[s] == 2:2:6
    @test s.calls[] == 1
end

@testset "unsigned slice stride products" begin
    for T in (UInt, UInt128)
        r = T(1):(typemax(T) ÷ T(2) + one(T)):typemax(T)
        @test r[T(1):T(2):T(2)] == [one(T)]
        @test isempty(r[T(1):T(2):T(0)])
    end
    for T in (UInt8, UInt16, UInt32)
        sizeof(T) < sizeof(Int) || continue
        d = typemax(T) ÷ 2 + 1
        for r in (T(0):T(d):typemax(T), T(1):T(d):T(0), StepRangeLen(T(0), T(d), 2))
            for s in (T(1):T(2):T(0), T(1):T(2):T(length(r)))
                isempty(s) && first(r) == 0 && r isa StepRange && continue # no room for the end
                @test collect(r[s]) == collect(r)[s]
                isempty(s) || @test step(r[s]) == 2d
            end
        end
    end
end

@testset "mod with wrapped differences or counts" begin
    for T in (Int8, UInt8, Int, UInt, Int128, UInt128)
        a, b = typemin(T), typemax(T)
        for r in (a:b, a:b-one(T), T(1):T(3), b-T(5):b, T(0):b)
            m = big(last(r)) - first(r) + 1
            for S in (Int8, UInt8, Int, UInt, Int128, UInt128), i in (typemin(S), one(S), typemax(S))
                @test (@inferred mod(i, r)) == first(r) + mod(big(i) - first(r), m)
            end
        end
        @test_throws DivideError mod(T(1), T(2):T(1))
    end
end

@testset "negative offsets with unsigned lengths" begin
    for T in (Int8, Int, Int128), L in (UInt, UInt128)
        r = StepRangeLen(T(0), T(1), L(3), L(2))
        @test (@inferred r[1]) === -one(T)
        @test collect(r) == [-1, 0, 1]
    end
    for T in (Float32, Float64, Int, Int128), L in (Int, UInt)
        r = StepRangeLen(T(20), T(1), L(31), L(21))
        @test collect(r) == T.(0:30)
        @test (@inferred r[1]) === zero(T)
        @test collect(r[1:10]) == T.(0:9)
    end
end

@testset "slice offsets before conversion" begin
    for L in (UInt, UInt128)
        @test StepRangeLen(0, 0x01, L(3), L(2))[1] === -1
        for r in (range(1., 2., length=L(5)), StepRangeLen(1., 0.25, L(5)))
            @test isempty(@inferred r[0:-1])
            @test isempty(@inferred r[1:2:0])
        end
    end
    for L in (Int64, UInt64)
        k = L(2)^53
        r = StepRangeLen(0.1, 1., k+2, k+1)
        @test r[k:k+2][2] === r[k+1] === 0.1
    end
end

@testset "LinRange equality with identical finite endpoints" begin
    same_range(a, b) = a == b
    for T in (AbstractFloat, Real, Number)
        r = LinRange{T}(0., 1., 100_000)
        s = LinRange{T}(0., 1., 100_000)
        @test same_range(r, s)
        @test @allocated(same_range(r, s)) < 1024
        r = LinRange{T}(BigFloat(0), BigFloat(1), 100_000)
        s = LinRange{T}(BigFloat(0), BigFloat(1), 100_000)
        @test same_range(r, s)
        @test @allocated(same_range(r, s)) < 1024
        t = LinRange{T}(-Inf, Inf, 3)
        @test t != t
    end
end

@testset "LinRange equality includes the interpolated values" begin
    for T in (Float16, Float32, Float64, BigFloat)
        r = LinRange(T(Inf), T(Inf), 1)
        @test (r == r) == (collect(r) == collect(r))
    end
    for T in (Float16, Float32, Float64, BigFloat), n in (0, 2, 3, 7),
        (a, b) in ((-Inf, Inf), (Inf, 1.), (Inf, Inf), (NaN, 1.), (-0., 0.))
        r = LinRange{T}(T(a), T(b), n)
        @test (r == r) == (collect(r) == collect(r))
    end
    r = LinRange(complex(-0., 1.), complex(0., 0.), 4)
    s = LinRange(complex(0., 1.), complex(-0., 0.), 4)
    @test (r == s) == (collect(r) == collect(s))
    for T in (AbstractFloat, Real, Number)
        r = LinRange{T}(0., 0.1, 4)
        s = LinRange{T}(big(0.), big(0.1), 4)
        @test (r == s) == (collect(r) == collect(s))
    end
end

# A sum of a range and a number is a range, also for small integers and without elements.
@testset "shifted ranges are ranges" begin
    for T in Base.BitInteger_types, r in (T(1):T(3), T(2):T(1), T(1):T(2):T(5))
        for v in (r .+ T(1), T(1) .+ r, r .- T(1))
            @test v isa OrdinalRange{T}
            @test first(v) isa T
        end
    end
end

@testset "dotted addition and subtraction expand a singleton integer range" begin
    for T in (Int, Int8, Int128), a in (T(1):T(1), T(1):T(2):T(1), Base.OneTo(T(1))),
            b in (T(1):T(2), T(2):T(1), T(3):T(-1):T(1), Base.OneTo(T(3))), f in (+, -)
        @test (@inferred broadcast(f, a, b)) == broadcast(f, collect(a), collect(b))
        @test (@inferred broadcast(f, b, a)) == broadcast(f, collect(b), collect(a))
        @test_throws DimensionMismatch f(a, b)
        @test broadcast(f, a, a) === f(a, a)
    end
    @test_throws DimensionMismatch (1:2) .+ (1:3)
    @test_throws DimensionMismatch (1:0) .- (1:2)
end

# crutcher/verne#3652
struct CountedRange3652 <: AbstractUnitRange{Int}; n::Base.RefValue{Int}; end
Base.first(r::CountedRange3652) = (r.n[] += 1; 1)
Base.last(r::CountedRange3652) = (r.n[] += 1; 2)
@testset "a shifted empty range stays empty" begin
    for T in (Int8, UInt8, Int, UInt), r in Any[T(1):T(0), Base.OneTo(T(0)), typemin(T)+T(1):typemin(T), T(3):T(2):T(2), typemin(T)+T(1):T(3):typemin(T)]
        for x in T[typemin(T), typemin(T)+T(1), 0, 1, 3, typemax(T)]
            for s in (r .+ x, x .+ r, r .- x, x .- r, .-r)
                @test isempty(s) && isempty(collect(s))
            end
            @test typeof(r .+ x) === typeof((T(1):T(1)) .+ x) || r isa StepRange
        end
    end
    for r in (true:false, Base.IdentityUnitRange(1:0), Base.Slice(1:0)), x in (0, 1, typemax(Int), typemin(Int))
        @test isempty(r .+ x) && isempty(x .+ r) && isempty(r .- x) && isempty(x .- r)
    end
    # Elements are never lost without a word
    for f in (() -> (0xfe:0xff) .+ 0x01, () -> 0x01 .+ (0xfe:0xff), () -> (0x00:0x02) .- 0x01, () -> 0x01 .- (0x00:0x02),
              () -> .-(0x00:0x02), () -> (0x00:0x80:0x80) .+ 0x80, () -> (Int8(126):Int8(127)) .+ Int8(1),
              () -> (typemax(Int32)-Int32(1):typemax(Int32)) .+ Int32(1), () -> (Int8(-1):Int8(1)) .+ 0x0000)
        @test_throws OverflowError f()
    end
    @test (0xfe:0xff) .+ 0x02 === 0x00:0x01
    @test (Int8(100):Int8(101)) .+ Int8(100) === Int8(-56):Int8(-55)
    @test isempty((UInt(1):3) .- 2)
    @test (0x01:0x00) .- 0x00 === 0x01:0x00
    @test (0x01:0x02) .- 0x01 === 0x00:0x01
    @inferred (() -> (UInt(1):UInt(0)) .- UInt(1))()
    # Another type's methods aren't called for it
    n = Ref(0); r = CountedRange3652(n)
    @test r .+ 1 === 2:3 && n[] == 2
end

@testset "a range times or plus a number has the right elements or throws" begin
    # (a range doesn't keep the sign of a zero)
    eq(r, v) = all(i -> isfinite(v[i]) ? r[i] ≈ v[i] : isequal(r[i], v[i]), eachindex(r, v))
    right(f) = try eq(f(identity), f(collect)); catch e; e isa ArgumentError; end
    for x in (Inf, -Inf, NaN, 1e308, -1e308, 0.0, 1.5), T in (Float64, Float32, Float16)
        y = T(x)
        for r in Any[1:3, 1:1, 1:0, 0:2, 0:0, -2:0, -2:2, 3:-1:-3, -3:2:3, UInt8(1):UInt8(3), T(1):T(3), T(-1.5):T(0.5):T(1.5), T(-1.5):T(1.5)]
            for f in (c -> c(r) * y, c -> y * c(r), c -> c(r) .* y, c -> c(r) / y, c -> c(r) ./ y,
                      c -> c(r) .+ y, c -> y .+ c(r), c -> c(r) .- y, c -> y .- c(r))
                @test right(f)
            end
        end
    end
    for r in Any[1:3, 0:2, -2:2, 1.0:3.0, -1.0:0.5:2.0]
        for f in (r -> r * Inf, r -> Inf * r, r -> r .* Inf, r -> r / 0, r -> r ./ 0,
                  r -> -Inf .* r, r -> -0.0 .\ r, r -> r ./ -Inf, r -> -0.0 * r)
            @test isequal(collect(f(r)), f(collect(r)))
        end
    end
    for f in (r -> r * Inf, r -> Inf * r, r -> r .* Inf, r -> r / 0, r -> r ./ 0)
        @test_throws ArgumentError f(-3:2:3)  # both signs of infinity without a NaN
    end
    for r in Any[1:3, 0:2, -2:2, -3:2:3, 1.0:3.0, -1.0:0.5:2.0]
        @test_throws ArgumentError r * 1.7e308
    end
    @test collect((1:3) .* Inf32) == fill(Inf32, 3)
    @test_throws ArgumentError (1.0:2.0) .+ Inf
    @test_throws ArgumentError Inf .- (1//2:1//2:3//2)
    @test collect(Base.IdentityUnitRange(2:4) ./ 0) == fill(Inf, 3)
    @test_throws ArgumentError (-1.5f0:1f0:2.5f0) .* 1e308 # only the first infinite one would be wrong
    # what a range can hold stays
    @test collect((-3f0:-1f0) * floatmax(Float32)) == [-Inf32, -Inf32, -floatmax(Float32)]
    @test collect((1f0:3f0) * floatmax(Float32)) == collect((3f0:-1f0:1f0) * floatmax(Float32))[3:-1:1] == [floatmax(Float32), Inf32, Inf32]
    @test isequal(collect(Base.IdentityUnitRange(2:4) .* NaN), [NaN, NaN, NaN])
    @test isequal(collect((1:3) * NaN), [NaN, NaN, NaN])
    @test collect((1:3) .+ Inf) == [Inf, Inf, Inf]
    @test collect((1:3) / Inf) == [0, 0, 0]
    @test collect((1:3) * 5e307) == [5e307, 1e308, 1.5e308]
    @test isempty((1:0) * Inf)
    @test Base.infer_return_type(*, (UnitRange{Int}, Float64)) === typeof((1:3) * 2.0)
end

@testset "vcat of a range with a length that wraps" begin
    for r in Any[typemin(Int):typemax(Int), typemin(UInt):typemax(UInt), typemin(Int):1:typemax(Int), typemax(Int):-1:typemin(Int)]
        small = one(eltype(r)):eltype(r)(2)
        @test_throws ArgumentError vcat(r)
        @test_throws ArgumentError [r;]
        @test_throws ArgumentError vcat(r, r)
        @test_throws ArgumentError vcat(r, small)
        @test_throws ArgumentError vcat(small, r)
    end
    @test_throws ArgumentError vcat(1:3, typemin(Int):typemax(Int)-1)
    @test vcat(1:2, 5:6) == [1:2; 5:6] == [1, 2, 5, 6]
    @test vcat(1:2:3, 2:1:1, 6:-1:5) == [1, 3, 6, 5]
    @test vcat(typemin(Int8):typemax(Int8)) == collect(typemin(Int8):typemax(Int8))
end

@testset "left division of floating ranges" begin
    for r in (1.0:3.0, 1.0:30.0, 2.0:-0.125:-1.0, 3.0:2.0, range(2.0, 2.0; length=1)),
            x in (2.0, 3, -2//3)
        @test (@inferred x \ r) === r / x
        @test (@inferred x .\ r) === r / x
    end
end

@testset "overflow and cancellation in sums of floating ranges" begin
    for s in (1.0, -1.0)
        @test (@inferred sum(range(s*1e307, s*9e307; length=9))) === s*Inf
        @test sum(range(s*1e308, s*1e308; length=3)) === s*Inf
        for n in (2, 6, 9)
            @test sum(range(-s*1e308, s*1e308; length=n)) == 0.0
        end
        r = range(-s*1e308, s*9e307; length=9)
        @test sum(r) == Float64(sum(big, collect(r)))
    end
    # Rounding the midpoint before multiplication would give a finite sum.
    r = range(1.7976931348623158e307, 5.393079404586948e307; length=5)
    @test sum(r) === Inf
end

@testset "overflow between rounded endpoints" begin
    r = range(-3.932453732511313e307; step=5.617791046444735e307, length=4)
    @test sum(r) === Inf
    for x in (1.0, nextfloat(0.0))
        @test sum(range(-1e308, 1e308; length=9) .+ x) === x
    end
end

@testset "foldable floating range sums" begin
    for s in (-1.0, 1.0)
        @test sum(range(s*1e307, s*9e307; length=10^6)) === s*Inf
    end
    for L in (Int, UInt, Int32, UInt32)
        T = Base.TwicePrecision{Float64}
        effects = Base.infer_effects(sum, (StepRangeLen{Float64,T,T,L},))
        @test Core.Compiler.is_foldable(effects)
        @test Core.Compiler.is_nothrow(effects)
    end
end

@testset "equality across StepRangeLen offsets" begin
    # Conversion to BigInt happens after adding the machine reference.
    q = typemax(Int) - 1
    @test StepRangeLen{BigInt}(q, 1, 4) != StepRangeLen{BigInt}(Int128(q), 1, 4)
    a, b = StepRangeLen(big(1), 1, 4096), StepRangeLen(big(2), Int32(1), 4096, 2)
    @test a == b
    @test (@allocated a == b) < 100_000
    # With allocating arithmetic, walking the common prefix costs at least
    # one allocation per element. Warm up each comparison first.
    for x in (big(1), big(1)//2)
        a, b = StepRangeLen(x, x, 4096), StepRangeLen(2x, x, 4096, 2)
        @test a == b
        @test (@allocated a == b) < 100_000
    end
end

@testset "cmp across long common prefixes" begin
    n = 4096
    for x in (big(1), big(1)//2)
        a, b = StepRangeLen(x, x, n), StepRangeLen(2x, x, n+1, 2)
        @test cmp(a, b) == -1
        @test (@allocated cmp(a, b)) < 100_000
    end
    x = big(1)//2
    a, b = LinRange(x, n*x, n), LinRange(x, (n+1)*x, n+1)
    @test cmp(a, b) == -1
    @test (@allocated cmp(a, b)) < 100_000
    x = BigFloat(1)
    a, b = LinRange(x, x, n), LinRange(x, x, n+1)
    @test cmp(a, b) == -1
    @test (@allocated cmp(a, b)) < 100_000
end

@testset "constant range intersections" begin
    r = 1.0:1.0:100_000.0
    for c in (StepRangeLen(1.0, 0.0, 50_000), LinRange(1.0, 1.0, 50_000),
              StepRangeLen{Float64}(1, 0, 50_000), StepRangeLen{Float64}(1//1, 0//1, 50_000))
        for (a, b) in ((c, r), (r, c))
            @test intersect(a, b) == [1.0]
            @test (@allocated intersect(a, b)) < 100_000
        end
    end
end

@testset "Compiler effects of rounded range predicates" begin
    for r in (1.:0.1:2., StepRangeLen(1., 1., 5), LinRange(1., 2., 5)),
            f in (issorted, allequal, allunique)
        effects = Base.infer_effects(f, (typeof(r),))
        @test Core.Compiler.is_nothrow(effects)
        @test Core.Compiler.is_foldable(effects)
    end
    # Integer displacements wrap. A value inside the previous extrema
    # can be new or it can repeat an earlier, non-adjacent element.
    for r in (StepRangeLen(0., typemax(Int), 5),
              StepRangeLen(0., typemin(Int) ÷ 2, 5),
              StepRangeLen(1., eps()/8, 5), StepRangeLen(-0., 0., 5, 3))
        for f in (issorted, allequal, allunique)
            @test f(r) == f(collect(r))
        end
    end
    # Most elements of these are between earlier ones.
    for len in (100, 100_000, Int128(100)), step in (1 << 61 + 1 << 12, 1 << 61)
        r = StepRangeLen(0.0, step, len)
        @test allunique(r) == allunique(collect(r))
    end
end

@testset "narrow unsigned slice indices preserve the signed step" begin
    for (T, U) in ((Int16, UInt8), (Int, UInt8), (Int128, UInt))
        s = U(1):U(3)
        r = T(10):T(-2):T(0)
        @test (@inferred r[s]) === T(10):T(-2):T(6)
        @test (@inferred view(r, s)) === r[s]
        a = StepRangeLen(T(10), T(-2), 6)
        @test (@inferred a[s]) === StepRangeLen{T}(promote_type(T, Int)(10), T(-2), length(s))
        t = U(1):U(2):U(3)
        @test (@inferred r[t]) === T(10):T(-4):T(6)
        @test (@inferred a[t]) === StepRangeLen{T}(promote_type(T, Int)(10), T(-4), length(t))
    end
end

struct CountedStride3775
    calls::Ref{Int}
    x::Float64
end
Base.:*(i::Int, s::CountedStride3775) = (s.calls[] += 1; i * s.x)
Base.:*(s::CountedStride3775, i::Int) = i * s

struct CountedScalar3775 <: Real
    calls::Ref{Int}
end
Base.:+(x::Float64, y::CountedScalar3775) = (y.calls[] += 1; x + 5e307)

@testset "checking broadcast ranges leaves custom arithmetic alone" begin
    calls = Ref(0)
    for a in (1.0, 1e308)
        r = StepRangeLen{Float64}(a, CountedStride3775(calls, 1.0), 3)
        calls[] = 0
        s = r .+ 0.0
        @test calls[] == 0
        @test collect(s) == [a, a + 1, a + 2]
    end
    # The result alone has only built-in fields, but indexing the input
    # or applying the scalar again would still run user code.
    calls[] = 0
    @test collect(StepRangeLen{Float64}(5e307, CountedStride3775(calls, 5e307), 2) .* 2) == [1e308, Inf]
    @test calls[] == 1
    calls[] = 0
    @test collect(StepRangeLen(1e308, 5e307, 2) .+ CountedScalar3775(calls)) == [1.5e308, Inf]
    @test calls[] == 2
end

struct EndpointUnitRange <: AbstractUnitRange{Int}
    stop::Int
    calls::Vector{Symbol}
end
struct EndpointStepRange <: OrdinalRange{Int,Int}
    stop::Int
    calls::Vector{Symbol}
end
Base.first(r::Union{EndpointUnitRange,EndpointStepRange}) = (push!(r.calls, :first); 1)
Base.last(r::Union{EndpointUnitRange,EndpointStepRange}) = (push!(r.calls, :last); r.stop)
Base.step(r::EndpointStepRange) = (push!(r.calls, :step); 2)
Base.isempty(r::EndpointStepRange) = (push!(r.calls, :empty); r.stop < 1)

@testset "sum reads a custom range's length, first and step once" begin
    for n in (0, 1, 4, 5)
        calls = Symbol[]
        @test sum(EndpointUnitRange(n, calls)) == sum(1:n)
        @test calls == [:first, :last, :first]
        empty!(calls)
        @test sum(EndpointStepRange(2n-1, calls)) == n^2
        @test calls == [:step, :last, :first, :empty, :first, :step]
    end
end

struct SumStride
    x::Float64
end
Base.:*(n::Union{Int,UInt}, s::SumStride) = n * s.x
Base.:*(s::SumStride, n::widen(UInt)) = s.x * n
Base.:*(s::SumStride, n::widen(Int)) = SumStride(s.x * n)
Base.:+(s::SumStride, x::Int) = s.x + x

@testset "sum preserves custom step arithmetic" begin
    for r in (StepRangeLen{Float64}(1.0, SumStride(2.0), UInt(3)),
              StepRangeLen{Float64}(1, SumStride(2.0), 3))
        @test sum(r) === sum(collect(r)) === 9.0
    end
end

struct SumLength <: Integer
    n::Int
end
SumLength(a::SumLength) = a
Base.:(<=)(a::SumLength, b::SumLength) = a.n <= b.n
Base.:(<)(a::SumLength, b::SumLength) = a.n < b.n
Base.:-(a::SumLength, b::SumLength) = a.n - b.n
Base.:-(a::SumLength, b::Int) = a.n - b
Base.:*(a::Union{Int,Float64}, b::SumLength) = a * b.n
Base.widen(::Type{SumLength}) = widen(Int)

@testset "sum uses widen on the type of a custom length" begin
    r = StepRangeLen{Int,Int,Int,SumLength}(1, 2, 3)
    @test sum(r) === 9
end

struct KnownLengthRange <: OrdinalRange{Int,Int}
    n::Int
end
Base.length(r::KnownLengthRange) = r.n
Base.step(::KnownLengthRange) = -1
Base.first(::KnownLengthRange) = error("unnecessary endpoint read")

@testset "issorted respects a custom length" begin
    @test issorted(KnownLengthRange(0))
    @test issorted(KnownLengthRange(1))
    @test !issorted(KnownLengthRange(2))
    @test !issorted(typemax(Int):-1:typemin(Int))
end

@testset "negating a custom range reads the step once outside length" begin
    calls = Symbol[]
    r = EndpointStepRange(5, calls)
    for f in (-, x -> .-x, x -> 1 .- x, x -> 1.5 .- x)
        empty!(calls)
        @test f(r) == f(1:2:5)
        @test count(==(:step), calls) == 1 + count(==(:empty), calls)
    end
end

@testset "Order without scanning small, exactly split steps" begin
    P = Base.TwicePrecision
    for h in (eps(), 2eps(), -2eps()), offset in (1, 1_000_000, 2_000_000)
        r = StepRangeLen(P(1.), P(h), 2_000_000, offset)
        @test Base.Sort._order_step(r; scan=false) == h
        @test issorted(r) == (h > 0)
        @test allunique(r)
        @test unique(r) === r
    end
    for r in (StepRangeLen(P(1., eps()/2), P(eps()), 5),
              StepRangeLen(P(Float16(1.5), Float16(0.0674)),
                           P(Float16(0.001094), Float16(-4.21e-5)), 8))
        @test !allunique(collect(r))
        @test iszero(Base.Sort._order_step(r; scan=false))
        @test !allunique(r)
    end
end

@testset "Intersection through abstract range and vector arguments" begin
    F, R = AbstractRange{Float64}, UnitRange{Int}
    V, A = AbstractVector{Float64}, AbstractVector{Int}
    S = typeof(1.:0.5:3.)
    @test Vector{Float64} <: Base.infer_return_type(intersect, Tuple{F,F}) <: AbstractVector
    for sig in (Tuple{R,F}, Tuple{LinRange{Float64,Int},F},
                Tuple{StepRangeLen{Float64,Float64,Float64,Int},F},
                Tuple{R,V}, Tuple{V,R}, Tuple{R,R,V}, Tuple{A,S}, Tuple{S,A})
        @test Vector{Float64} <: Base.infer_return_type(intersect, sig) <: Vector
    end
end

@testset "Sorting ranges with rational, large or machine integer displacements" begin
    for sign in (1, -1)
        for r in (StepRangeLen(1., sign//2, 5), StepRangeLen(1., big(sign), 5),
                  StepRangeLen{Float64,Int,Int,Int}(5, sign, 5, 1))
            @test !iszero(Base.Sort._order_step(r; scan=false))
            @test typeof(sort(r)) === typeof(r)
            @test sortperm(r) isa StepRange
            @test isequal(collect(sort(r)), sort(collect(r)))
            @test collect(sortperm(r)) == sortperm(collect(r))
        end
    end
    for f in (issorted, allequal, allunique)
        for r in (StepRangeLen(1., 1//2, 5), StepRangeLen{Float64,Int,Int,Int}(5, 1, 5))
            effects = Base.infer_effects(f, (typeof(r),))
            @test Core.Compiler.is_foldable(effects)
            @test Core.Compiler.is_nothrow(effects)
        end
        for r in (StepRangeLen(2.0^60, -1//2, 5), StepRangeLen(1., 1//3, 8, 3),
                  StepRangeLen(1., typemax(Int)//2, 3), StepRangeLen(Inf, -1//2, 5))
            @test f(r) == f(collect(r))
        end
    end
    r = StepRangeLen(1., typemax(Int)//1, 5)
    @test issorted(r)
    @test !allequal(r)
    @test allunique(r)
    r = StepRangeLen(1., 1//0, 5) # [NaN, Inf, Inf, Inf, Inf]
    @test issorted(r)
    @test !allequal(r)
    @test !allunique(r)
    r = StepRangeLen{Float64,Int,Int,Int}(typemax(Int), 1, 3)
    @test !issorted(r)
    @test iszero(Base.Sort._order_step(r; scan=false))
end

@testset "Concrete arithmetic in a range of AbstractFloat" begin
    for T in (Float32, Float64), (a, b) in ((1, 5), (5, 1))
        for r in (LinRange{AbstractFloat}(T(a), T(b), 5),
                  StepRangeLen{AbstractFloat}(T(a), T(sign(b-a)), 5))
            @test !iszero(Base.Sort._order_step(r; scan=false))
            @test typeof(sort(r)) === typeof(r)
            @test sortperm(r) isa StepRange
            @test isequal(collect(sort(r)), sort(collect(r)))
            @test collect(sortperm(r)) == sortperm(collect(r))
        end
    end
    r = StepRangeLen{AbstractFloat}(1., eps()/8, 5)
    @test !allunique(r)
    for f in (issorted, allequal, allunique)
        e = Base.infer_effects(f, (typeof(r),))
        @test Core.Compiler.is_nothrow(e)
        @test Core.Compiler.is_foldable(e)
    end
end

@testset "Order with BigInt indices and configurable precision" begin
    for mode in (RoundNearest, RoundUp, RoundDown, RoundToZero)
        setrounding(BigFloat, mode) do
            for (a, b) in ((1, 5), (5, 1))
                r = StepRangeLen(Float64(a), Float64(sign(b-a)), big(5))
                @test !iszero(Base.Sort._order_step(r; scan=false))
                @test sort(r) isa typeof(r)
                @test sortperm(r) isa StepRange{BigInt,Int}
                @test isequal(collect(sort(r)), sort(collect(r)))
                @test collect(sortperm(r)) == sortperm(collect(r))
                setprecision(BigFloat, 32) do
                    s = LinRange(BigFloat(a), BigFloat(b), 5)
                    @test !iszero(Base.Sort._order_step(s; scan=false))
                    @test sort(s) isa typeof(s)
                    @test sortperm(s) isa StepRange{Int,Int}
                    @test isequal(collect(sort(s)), sort(collect(s)))
                    @test collect(sortperm(s)) == sortperm(collect(s))
                    t = LinRange(BigFloat(a), nextfloat(BigFloat(a)), 5)
                    @test iszero(Base.Sort._order_step(t; scan=false))
                    @test !allunique(t)
                end
            end
        end
    end
end

@testset "Two-ulp interpolation and rational steps" begin
    for step in (2eps(), -2eps())
        n = 2_000_000
        for r in (LinRange(1., 1. + step * (n-1), n),
                  StepRangeLen(1., Rational{Int}(step), n))
            @test !iszero(Base.Sort._order_step(r; scan=false))
            @test issorted(r) == (step > 0)
            @test allunique(r)
            @test unique(r) === r
        end
    end
end

@testset "Subnormal interpolation products can round away a gap" begin
    a = 4 * floatmin()
    r = LinRange(a, nextfloat(a, 23), 21)
    @test iszero(Base.Sort._order_step(r; scan=false))
    @test !allunique(collect(r))
    @test !allunique(r)
end

@testset "Directed rounding of an underflowing interpolation" begin
    setrounding(BigFloat, RoundDown) do
        setprecision(BigFloat, 32) do
            t = floatmin(BigFloat)
            r = LinRange(-t, 3t, 4)
            @test iszero(Base.Sort._order_step(r; scan=false))
            @test !allunique(collect(r))
            @test !allunique(r)
        end
    end
end

@testset "Non-strict monotonicity does not certify uniqueness" begin
    r = StepRangeLen(Float16(0.25), Float16(0.0002465), 97)
    @test Base._monotone_rounded(r)
    @test issorted(r)
    @test !allunique(r)
    @test !allunique(collect(r))
    for h in (eps()/8, -eps()/8, eps(), -eps())
        r = StepRangeLen(Base.TwicePrecision(1.), Base.TwicePrecision(h), 97)
        for s in (r, LinRange(first(r), last(r), length(r)))
            @test Base._monotone_rounded(s)
            @test issorted(s) == issorted(collect(s))
            @test allequal(s) == allequal(collect(s))
        end
    end
end

@testset "Hash concrete values while preserving an abstract float range" begin
    for T in (Float16, Float32, Float64)
        r = StepRangeLen{AbstractFloat}(one(T), one(T), 5)
        e = Base.infer_effects(unique, (typeof(r),))
        @test e.nonoverlayed == Core.Compiler.ALWAYS_TRUE
        @test unique(r) === r
        s = StepRangeLen{AbstractFloat}(one(T), zero(T), 5)
        @test unique(s) === StepRangeLen{AbstractFloat}(one(T), zero(T), 1)
        t = StepRangeLen{AbstractFloat}(one(T), eps(T)/T(8), 3)
        @test isequal(collect(unique(t)), unique(collect(t)))
    end
end

@testset "Effects across machine widths and index signs" begin
    for T in (Float16, Float32, Float64), n in (5, UInt(5)),
            h in (Int128(1), 1, Int32(1)//Int32(2), 1//2)
        r = StepRangeLen(one(T), h, n)
        @test !iszero(Base.Sort._order_step(r; scan=false))
        for f in (issorted, allequal, allunique)
            e = Base.infer_effects(f, (typeof(r),))
            @test Core.Compiler.is_foldable(e)
            @test Core.Compiler.is_nothrow(e)
            @test f(r) == f(collect(r))
        end
    end
    for h in (typemax(Int32)//2, -typemax(Int32)//2), k in (1, 5)
        r = StepRangeLen(Float16(Inf), h, 5, k)
        @test issorted(r) == issorted(collect(r))
    end
    r = StepRangeLen(1., typemax(Int128), 3)
    @test iszero(Base.Sort._order_step(r; scan=false))
    @test issorted(r) == issorted(collect(r))
end

@testset "Aligned one-ulp interpolation and exact rational displacements" begin
    n = 2_000_000
    for r in (LinRange(1., 1. + (n-1)*eps(), n), StepRangeLen(1., 1//2^52, n))
        for s in (r, reverse(r))
            @test !iszero(Base.Sort._order_step(s; scan=false))
            @test allunique(s)
            @test unique(s) === s
        end
    end
    for T in (Float16, Float32, Float64), a in (one(T), floatmin(T), -one(T))
        b = copysign(nextfloat(abs(a), 96), a)
        for r in (LinRange(a, b, 97), LinRange(b, a, 97))
            @test !iszero(Base.Sort._order_step(r; scan=false))
            @test allunique(collect(r))
        end
        r = LinRange(a, b, 98)
        @test iszero(Base.Sort._order_step(r; scan=false))
        @test !allunique(r)
    end
    # At 1, a half-ulp starting offset can create interior midpoint ties.
    r = StepRangeLen(prevfloat(1.), 1//2^52, 11)
    @test iszero(Base.Sort._order_step(r; scan=false))
    @test !allunique(collect(r))
    @test !allunique(r)
end


@testset "BigInt indices shift a two-part range reference at higher precision" begin
    F = Base.TwicePrecision{Float64}
    unchanged = StepRangeLen{Float64,F,F,BigInt}
    shifted = StepRangeLen{Float64,Base.TwicePrecision{BigFloat},F,BigInt}
    r = 0.0:0.5:1.5
    @test (@inferred shifted first(r, big(3))) isa unchanged
    @test (@inferred unchanged last(r, big(3))) isa shifted
    @test collect(last(r, big(3))) == [0.5, 1.0, 1.5]
    @test first(-1.5:0.5:0.0, big(3)) isa shifted
    for s in (big(2):big(3), big(2):big(1):big(3), big(3):-1:big(2))
        @test (@inferred unchanged r[s]) isa shifted
        @test collect(r[s]) == [r[i] for i in s]
    end
    @test (@inferred r[2:3]) isa typeof(r)
    u = StepRangeLen(r.ref, r.step, UInt(4))
    for v in (r, u), f in (first, last)
        t = f(v, big(0))
        @test t isa shifted && isempty(t)
        @test isempty(f(v, UInt(0)))
    end
end

@testset "Complex interpolation with identical inputs" begin
    cost(r, s) = (r == s; @allocated(r == s))
    for T in (Int, BigInt, Float64, BigFloat, Rational{Int}, Rational{BigInt})
        make() = LinRange{Complex}(complex(T(1), T(2)), complex(T(4097), T(4098)), 4097)
        r, s = make(), make()
        @test r == s
        @test cost(r, s) < (T === Float64 ? 1024 : 8192)
    end
    z = complex(floatmax(BigFloat), BigFloat(0))
    r = LinRange{Complex}(z, -z, 3)
    setprecision(8) do
        @test isnan(r[2])
        @test r != r
    end
end

@testset "Equal BigFloat progressions in independent storage" begin
    cost(f, r, s) = (f(r, s); @allocated(f(r, s)))
    r = StepRangeLen(BigFloat(1), BigFloat(1), 4096)
    s = StepRangeLen(BigFloat(1), BigFloat(1), 4096)
    @test r == s
    @test cmp(r, s) == 0
    @test cost(==, r, s) < 8192
    @test cost(cmp, r, s) < 8192
    @test cmp(r, StepRangeLen(BigFloat(1), BigFloat(1), 4095)) > 0
    for d in (Inf, NaN)
        a, b = ntuple(_ -> StepRangeLen(BigFloat(1), BigFloat(d), 3, 2), 2)
        @test a != b
        @test cmp(a, b) == 0
    end
    a, b = map(x -> StepRangeLen(BigFloat(x), BigFloat(-0.0), 3, 2), (0.0, -0.0))
    @test cmp(a, b) == cmp(collect(a), collect(b)) == 1
    setprecision(3) do
        a = StepRangeLen(BigFloat(1), BigFloat(10), 3, 2)
        b = StepRangeLen(BigFloat(-8), BigFloat(10), 3)
        @test a != b
        @test cmp(a, b) == cmp(collect(a), collect(b)) != 0
    end
end

@testset "Sum of a floating range with an integer stride" begin
    effects = Base.infer_effects(sum, (StepRangeLen{Float64,Float64,Int,Int},))
    @test Core.Compiler.is_foldable(effects)
    @test Core.Compiler.is_nothrow(effects)

    # At this length the first stride gives a tie. The next stride
    # leaves a nonzero low word and must round up.
    n = (Int64(1) << 43) + 1
    d = (Int64(1) << 43) + (Int64(1) << 33)
    for s in (d, d + 1, typemin(Int64), typemax(UInt64)), k in (1, n)
        r = StepRangeLen(0.0, s, n, k)
        @test sum(r) === Float64(big(s) * n * (n + 1 - 2k) ÷ 2)
    end
end

@testset "scaling a range by zero or a nonfinite number" begin
    @test isequal(collect(false:true) .* NaN, [0.0, NaN])
    for f in (r -> r * NaN, r -> NaN * r, r -> r .* NaN, r -> NaN .* r)
        @test_throws ArgumentError f(false:true)
        @test isequal(collect(f(false:false)), [0.0])
        @test isequal(collect(f(true:true)), [NaN])
        @test isequal(collect(f(1:2)), [NaN, NaN])
    end
    for x in (Inf16, -Inf16, Inf32, -Inf32, Inf, -Inf, 1//0, -1//0)
        @test isequal(collect((false:true) * x), [false, true] .* x)
        @test isequal(collect(x .* (false:true)), x .* [false, true])
    end
    @test isequal(collect((0:0) / 0), [NaN])
    @test isequal(collect((0:0) * Inf), [NaN])
    @test isequal(collect((1:2) / Inf), [0.0, 0.0])
    @test isempty((1:0) * NaN)
    for r in (0:-1, 1:3, 1//2:1//2:3//2, StepRangeLen{Bool}(0, 0, 3), StepRangeLen(2, 0, 3))
        @test isequal(collect(r * (1//0)), collect(r) .* (1//0))
        @test isequal(collect((1//0) .* r), (1//0) .* collect(r))
    end
    @test_throws DivideError (0:2) * (1//0)
    for T in (Float16, Float32, Float64), d in (-1, 0, 1, 1//2), k in (1, 3, 5)
        r = StepRangeLen(T(0.1), d, 5, k)
        for f in (r -> r * 0, r -> 0 * r, r -> r .* 0, r -> 0 .* r)
            @test isequal(collect(f(r)), f(collect(r)))
        end
    end
    @test isequal(collect(StepRangeLen(-1.0, 1, 1) * 0), [-0.0])
    @test isempty(StepRangeLen(-1.0, 1, 0) * 0)
    r = StepRangeLen(-1.0, -1.0, UInt(3), 2)
    @test isequal(collect(r * 0), collect(r) * 0)
    r = StepRangeLen(-0.5, 1, UInt(5), 5)
    @test isequal(collect(r * 0), collect(r) * 0)
    @test_throws ArgumentError StepRangeLen(1.0, typemin(Int), 4) * 0
    @test_throws ArgumentError StepRangeLen(-0.5, 1, UInt(5), 3) * 0
    @test isequal(collect((-1:1) * 0.0), [-0.0, 0.0, 0.0])
    @test isequal(collect((-1.0:1.0) / -Inf), [0.0, -0.0, -0.0])
    @test isequal(collect((big"1.0":big"3.0") .* Inf), fill(Inf, 3))
    @test isequal(collect(@inferred((1:3) / -0.0)), fill(-Inf, 3))
    @test sum((1:3) * Inf) === Inf
    @test collect(((0:3) * Inf)[2:end]) == fill(Inf, 3)
    @test isequal(collect(((1:3) * -0.0)[2:end]), fill(-0.0, 2))
    for r in (StepRangeLen(-1., 1, 3), StepRangeLen(0, 1., 1), StepRangeLen(0, 1., 3),
              StepRangeLen(1., 0, 3), StepRangeLen{Bool}(1, -1, 2))
        @test isequal(collect(r * (1//0)), collect(r) .* (1//0))
        @test isequal(collect((1//0) .* r), (1//0) .* collect(r))
    end
    @test isequal(collect((false:true) / false), [NaN, Inf])
    @test_throws ArgumentError StepRangeLen(-1., 1, 3) / (1//0)
    wrapped = StepRangeLen(typemin(Int), typemin(Int), 3)
    @test_throws ArgumentError wrapped * Inf  # [-Inf, NaN, -Inf]
    @test_throws ArgumentError wrapped * 0.0  # [-0.0, 0.0, -0.0]
    @test_throws ArgumentError StepRangeLen{Float64}(typemin(Int), typemin(Int), 3) * Inf
    @test_throws ArgumentError (1//0) \ StepRangeLen{Float64}(-1, 1, 3)
    for s in ((1:3) * -0.0, (-1:1) * 0.0, StepRangeLen(-2., 1., 7) / -Inf)
        @test isequal(collect(reverse(s)), reverse(collect(s)))
        for indices in (length(s):-1:1, 1:2:length(s), length(s):-2:1)
            @test isequal(collect(s[indices]), collect(s)[indices])
        end
    end
end

module TestUnorderedRangeStep
using Test
# The elements are ordered integers. The distances need no ordering.
struct Stride
    n::Int
end
Base.oneunit(::Type{Stride}) = Stride(1)
Base.:+(x::Int, s::Stride) = x + s.n
Base.:*(x::Int, s::Stride) = Stride(x * s.n)

struct Steps <: OrdinalRange{Int,Stride}
    start::Int
    stop::Int
    stride::Stride
end
Base.step(r::Steps) = r.stride
Base.length(r::Steps) = (r.stop - r.start) ÷ r.stride.n + 1

a, b = Steps(1, 3, Stride(1)), Steps(1, 5, Stride(2))
for x in (a, b, Steps(1, 4, Stride(1))), y in (a, b)
    @test cmp(x, y) == cmp(collect(x), collect(y))
end
end

module TestWeightedRangeSample
using Test
# Multiplication by the interpolation weights gives ordinary floats.
struct Sample <: AbstractFloat
    x::Float64
end
Base.:*(w::Float64, a::Sample) = w * a.x
r = LinRange{Sample}(Sample(1.0), Sample(3.0), 3)
@test [x.x for x in r] == [1.0, 2.0, 3.0]
@test reverse(r)[2].x == 2.0
end

module TestReversePositiveStep
using Test
# Negation produces an ordinary signed integer. It needs no promotion
# between positive steps and their negatives.
struct PositiveStep <: Integer
    n::Int
end
Base.oneunit(::Type{PositiveStep}) = PositiveStep(1)
Base.:+(x::Int, s::PositiveStep) = x + s.n
Base.:*(x::Int, s::PositiveStep) = x * s.n
Base.:-(s::PositiveStep) = -s.n

struct Odds <: OrdinalRange{Int,PositiveStep}
    start::Int
    stop::Int
end
Base.length(r::Odds) = (r.stop - r.start) ÷ 2 + 1
Base.step(::Odds) = PositiveStep(2)

r = Odds(1, 5)
@test reverse(r) === 5:-2:1
@test -r == -1:-2:-5
@test collect(reverse(StepRangeLen{Int}(1, PositiveStep(2), 3))) == [5, 3, 1]
end

module TestUnsignedRangeIndices
using Test
struct U <: Unsigned
    v::Int
end
Base.promote_rule(::Type{U}, ::Type{Int}) = U
Base.:-(a::U, b::Int) = U(a.v-b)
Base.:*(a::U, b::Int) = a.v*b
Base.:(<=)(a::Int,b::U) = a <= b.v
Base.:(<=)(a::U,b::Int) = a.v <= b
Base.:*(a::Int,b::U) = a*b.v
struct Indices <: AbstractRange{U} end
Base.first(::Indices) = U(2)
Base.last(::Indices) = U(3)
Base.step(::Indices) = U(1)
Base.length(::Indices) = 2
@test collect((3:-1:1)[Indices()]) == [2, 1]
end

module TestCustomScale
using Test
# Scaling the step does not require indexing the original range.
struct Stride end
Base.:*(x::Float64, ::Stride) = x
r = StepRangeLen{Float64}(1.0, Stride(), 3)
@test collect(0.0 .* r) == zeros(3)

# Neither the stride nor a rational scalar needs to define iszero.
struct Unit <: Integer end
Base.one(::Unit) = Unit()
Base.:*(x::Int, ::Rational{Unit}) = Float64(x)
Base.:*(::Rational{Unit}, x::Float64) = x
q = Rational(Unit())
@test collect(StepRangeLen{Float64}(1.0, q, 3)) == [1.0, 2.0, 3.0]
@test collect(q .* StepRangeLen(1.0, 1.0, 3)) == [1.0, 2.0, 3.0]
Base.:*(x::Rational{Int}, ::Unit) = x * 1.0
@test length((1//0) .* StepRangeLen{BigFloat}(big"1.0", Unit(), 3)) == 3
end

module TestCustomRangeParts
using Test
struct Component end
Base.:*(n::Int, ::Component) = Float64(n)
z = Base.TwicePrecision(0.0, 0.0)
p = Base.TwicePrecision(Component(), Component())
@test collect(StepRangeLen{Float64}(z, p, 2)) == [0.0, 2.0]

struct Wrapped
    x::Float64
end
r = StepRangeLen{Wrapped}(z, z, 2)
@test collect(r[2:2]) == [Wrapped(0.0)]
s = StepRangeLen{Wrapped}(Base.TwicePrecision(Inf, Inf), z, 2)
@test isnan(sum(s))
end

module TestCustomRangeCount
using Test
struct Count <: Unsigned
    n::Int
end
Base.oneunit(::Type{Count}) = Count(1)
Base.zero(::Count) = Count(0)
Base.:(==)(x::Count,y::Int) = x.n == y
Base.:(==)(x::Count,y::Count) = x.n == y.n
Base.:(<=)(x::Count,y::Count) = x.n <= y.n
Base.max(x::Count,y::Count) = x <= y ? y : x
Base.:-(x::Count,y::Count) = x.n-y.n
r = StepRangeLen{Float64,Float64,Float64,Count}(1.,1.,Count(3),Count(1))
s = StepRangeLen{Float64,Float64,Float64,Count}(2.,1.,Count(3),Count(2))
@test (first(s), last(s)) == (1., 3.)
@test r == s
end

module TestRangeStepMembership
using Test
struct MembershipStep end
r = StepRangeLen{Float64}(1., MembershipStep(), 3)
Base.in(x::Real, ::StepRangeLen{Float64,Float64,MembershipStep,Int}) = x == 2
for (v, expected) in (([2., 8.], [2.]), (2:3, [2.]), (0:0, Float64[]))
    @test intersect(r, v) == expected
    @test intersect(v, r) == expected
end
end

# a float type with only what `step` of a LinRange needs
struct FewFloat <: AbstractFloat
    v::Float64
end
Base.:-(x::FewFloat, y::FewFloat) = FewFloat(x.v - y.v)
Base.:/(x::FewFloat, n::Int) = FewFloat(x.v / n)
Base.zero(::Type{FewFloat}) = FewFloat(0.0)
Base.:<=(x::FewFloat, y::FewFloat) = x.v <= y.v
FewFloat(x::Int) = FewFloat(Float64(x))
@testset "issorted of a LinRange of floats with few methods" begin
    @test issorted(LinRange{FewFloat}(FewFloat(1.0), FewFloat(2.0), 3))
    @test !issorted(LinRange{FewFloat}(FewFloat(2.0), FewFloat(1.0), 3))
end

# an integer type with only what the intersection with a UnitRange needs
struct FewInteger <: Integer
    v::Int
end
Base.convert(::Type{FewInteger}, n::Int) = FewInteger(n)
for op in (:+, :-, :rem, :mod)
    @eval Base.$op(x::FewInteger, y::FewInteger) = FewInteger($op(x.v, y.v))
end
Base.:<(x::FewInteger, y::FewInteger) = x.v < y.v
Base.:<(x::FewInteger, y::Int) = x.v < y
Base.:<(x::Int, y::FewInteger) = x < y.v
Base.:-(x::FewInteger, y::Int) = FewInteger(x.v - y)
Base.:-(x::Int, y::FewInteger) = FewInteger(x - y.v)
Base.:+(x::Int, y::FewInteger) = FewInteger(x + y.v)
Base.mod(x::FewInteger, y::Int) = FewInteger(mod(x.v, y))
@testset "intersect of a StepRange of integers with few methods" begin
    r = FewInteger(1):FewInteger(2):FewInteger(7)
    for i in (intersect(r, 2:6), intersect(2:6, r))
        @test (first(i), step(i), last(i)) === (FewInteger(3), FewInteger(2), FewInteger(5))
    end
end

@testset "scaled ranges and slices of two-part ranges keep the values they had" begin
    T = Base.TwicePrecision
    @test collect(StepRangeLen(T(0.0, 0.0), T(1.0, 1.0), 2, 1)[2:2]) == [2.0]
    @test StepRangeLen(T(0.0, 0.0), T(0.5, 0.5), 2, 1)[2:2][1] === 1.0
    @test StepRangeLen(T(0.0, 0.0), T(floatmax()/2, floatmax()/2), 2, 1)[2:2][1] === floatmax()
    @test first(StepRangeLen(1.0, -1.0, UInt(5)) * 0.0) === 0.0
    r = StepRangeLen(1, 1, big(5))
    @test r * 0.0 == r / Inf == r * big(0.0) == zeros(5)
end
@testset "one-element ranges of NaN and of rounded elements" begin
    @test_throws ArgumentError LinRange(NaN, NaN, 1)
    @test isequal(collect(unique(LinRange(NaN, NaN, 5))), [NaN])
    @test unique(StepRangeLen{Float32}(1.0, 0, 5))::StepRangeLen{Float32,Float64,Int,Int} == [1]
    @test unique(StepRangeLen{Float32}(1.0, 0//1, 5))::StepRangeLen{Float32,Float64,Rational{Int},Int} == [1]
    a = big(1.0)
    @test isnan(Base.lerpi(0, 0, a, a))
    @test LinRange(a, a, 5)[1] == a && LinRange(a, a, 5)[1] !== a
end
@testset "comparing ranges with an element that can't be represented" begin
    a = StepRangeLen{Int8,Int64,Int64,Int64}(120, 5, 3, 1)
    b = StepRangeLen{Int8,Int64,Int64,Int64}(125, 5, 3, 2)
    for f in (==, cmp), (x, y) in ((a, b), (a, a))
        @test_throws InexactError f(x, y)
    end
    c = StepRangeLen{Int8,Int64,Int64,Int64}(110, 5, 3, 1)
    @test a != c && cmp(a, c) == 1
end

@testset "sorting ranges with an infinite end or step" begin
    for r in (LinRange(0.0, Inf, 3), LinRange(-Inf, 0.0, 3), StepRangeLen(0.0, Inf, 5, 3),
              StepRangeLen(1.0, Inf, 3), LinRange(big(0.0), big(Inf), 3))
        @test isequal(collect(sort(r)), collect(r))
        @test sortperm(r) === 1:1:length(r)
    end
    for r in (LinRange(Inf, 0.0, 3), StepRangeLen(0.0, -Inf, 5, 3))
        @test isequal(collect(sort(r)), collect(reverse(r)))
        @test sortperm(r) === length(r):-1:1
    end
    # the step underflows to -0.0
    r = LinRange(nextfloat(0.0), 0.0, 3)
    @test sort(r) == reverse(r) && sortperm(r) === 3:-1:1
end

@testset "ranges of two endpoint types and empty ends" begin
    for T in (AbstractFloat, Union{Float32,Float64})
        r = LinRange{T}(1.0, 2.0f0, 3)
        @test r == r && issorted(r) && allunique(r) && !allequal(r)
    end
    for r in (Int8(10):Int8(-128):Int8(10), Int8(10):Int8(-128):Int8(-120))
        @test isempty(first(r, 0)) && typeof(first(r, 0)) === typeof(r[1:0])
        @test isempty(last(r, 0)) && typeof(last(r, 0)) === typeof(r[1:0])
    end
end

@testset "LinRange with an infinite end has its ends as elements" begin
    for T in (Float16, Float32, Float64, BigFloat, AbstractFloat, ComplexF64)
        E = T === AbstractFloat ? Float64 : T
        i, o = E(Inf), E(0)
        @test isequal([LinRange{T}(o, i, 3)...], [o, i, i])
        @test [LinRange{T}(o, -i, 3)...] == [o, -i, -i]
        @test isequal([LinRange{T}(i, o, 3)...], [i, i, o])
        @test isequal([LinRange{T}(i, i, 3)...], [i, i, i])
        @test isequal(LinRange{T}(-i, i, 3)[1:2:3], [-i, i])
        @test isequal(LinRange{T}(E(1), E(NaN), 3)[1], E(1))
    end
    r = LinRange(0.0, Inf, 4)
    @test r == r && issorted(r) && sort(r) === r && sort(r; rev=true) == [Inf, Inf, Inf, 0.0]
    @test isequal(collect(r[1:2]), [0.0, Inf]) && isequal(collect(reverse(r)), reverse(collect(r)))
    @test r .+ 1 == [1.0, Inf, Inf, Inf] && -1 .* r == [0.0, -Inf, -Inf, -Inf]
    @test 0.0 in r && findfirst(iszero, r) == 1 && searchsortedfirst(r, 1.0) == 2
    @test isnan(Base.lerpi(0, 3, 0.0, Inf)) # just the range knows its ends
end

# a float type with a step, but without `isless` or `hash`
struct StepFloat <: AbstractFloat
    x::Float64
    StepFloat(x::Float64) = new(x)
    StepFloat(x::StepFloat) = x
end
Base.:+(a::StepFloat, b::StepFloat) = StepFloat(a.x + b.x)
Base.:-(a::StepFloat, b::StepFloat) = StepFloat(a.x - b.x)
Base.:*(a::Int, b::StepFloat) = StepFloat(a * b.x)
Base.:/(a::StepFloat, b::Real) = StepFloat(a.x / b)
Base.zero(::Union{StepFloat,Type{StepFloat}}) = StepFloat(0.0)
Base.iszero(a::StepFloat) = iszero(a.x)
Base.:(>=)(a::StepFloat, b::StepFloat) = a.x >= b.x
Base.:(==)(a::StepFloat, b::StepFloat) = a.x == b.x
@testset "order and uniqueness of ranges with other floats" begin
    for T in (StepFloat, AbstractFloat)
        for r in (StepRangeLen{T}(StepFloat(1.0), StepFloat(1.0), 3, 1), LinRange{T}(StepFloat(1.0), StepFloat(3.0), 3))
            @test issorted(r) && allunique(r) && !allequal(r)
            @test unique(r) === r
        end
    end
    r = LinRange{AbstractFloat}(1.0f0, 2.0, 3)
    @test unique(r) === r
end

@testset "cmp of a range with an end that can't be represented" begin
    for r in (StepRangeLen{Int8,Int64,Int64,Int64}(-120, 5, 3, 3), StepRangeLen(Rational{Int8}(-100), Rational{Int8}(1), 130, 130))
        @test_throws InexactError cmp(r, r)
    end
end

@testset "types of slices by unsigned steps and indices" begin
    @test StepRange(1, UInt8(1), 10)[5:-1:1]::StepRange{Int,Int} == 5:-1:1
    @test StepRange(1, UInt64(1), 10)[Int128(5):Int128(-1):Int128(1)]::StepRange{Int128,Int128} == 5:-1:1
    @test StepRangeLen(1, UInt8(1), 10)[5:-1:1]::StepRangeLen{Int,Int,Int,Int} == 5:-1:1
    # the step of a single element needs no wider type, unless it wraps to zero
    r = Int16(0):Int8(10):Int16(1000)
    @test r[Int8(1):Int8(20):Int8(1)]::StepRange{Int16,Int8} == 0:0
    @test r[Int8(1):Int8(20):Int8(41)] == 0:200:400
    @test (Int8(0):Int8(64):Int8(64))[Int8(1):Int8(4):Int8(1)] == 0:0
    # elements that a signed index doesn't reach in the type of the step
    @test StepRange(-100, UInt64(1), -90)[Int8(5):Int8(-1):Int8(1)] == -96:-1:-100

    s = UInt(1):UInt(5)
    @test StepRangeLen(1.0, 1//2, 5)[s]::StepRangeLen{Float64,Float64,Rational{UInt},UInt} == 1:0.5:3
    @test StepRangeLen{Float64,Int,Int,Int}(1, 1, 5, 1)[s]::StepRangeLen{Float64,Int,UInt,UInt} == 1:5
    @test StepRangeLen{Float64,Int,Float64,Int}(1, 1.0, 5, 3)[s]::StepRangeLen{Float64,Float64,Float64,UInt} == -1:3
end

@testset "comparing equal ranges doesn't go through the elements" begin
    n = 10^12
    @test StepRangeLen(0+0im, 1+1im, n, 1) == StepRangeLen(1+1im, 1+1im, n, 2)
    @test StepRangeLen(0+0im, 1+1im, n, 1) != StepRangeLen(0+0im, 1+1im, n, 2)
    @test cmp(LinRange(big(0.0), big(1.0), n), LinRange(big(0.0), big(1.0), n)) == 0
end

@testset "inferred type of intersect for abstract ranges" begin
    A = AbstractRange{Real}
    @test Base.infer_return_type(intersect, Tuple{A,A}) <: AbstractVector
    for (r, s) in ((LinRange(1, 5, 5), 1:3), (Base.IdentityUnitRange(1:9), 2.0:4.0), (1:9, LinRange(4, 2, 3)))
        @test intersect(r, s) == intersect(collect(r), collect(s))
        @test intersect(s, r) == intersect(collect(s), collect(r))
    end
end

@testset "intersect of characters with a range of any elements" begin
    @test isempty(intersect('a':'e', StepRangeLen{Any}(1, 1, 3)))
    @test isempty(intersect(StepRangeLen{Any}(1, 1, 3), 'a':'e'))
    @test isempty(intersect(1:9, StepRangeLen{Any}('b', 1, 3)))
    @test intersect('a':'e', StepRangeLen{Any}('d', -1, 3)) == ['b', 'c', 'd']
    @test intersect('e':-1:'a', StepRangeLen{Any}('b', 1, 3)) == ['d', 'c', 'b']
end

@testset "a backwards slice of one element keeps the step" begin
    for x in (-0.3, 0.1, 0.0)
        r = range(x, step=0.1, length=1)
        @test r[end:-1:1] === r[1:1] === r
        @test step(reverse(r)) === -0.1
    end
    r = range(-0.3, step=0.1, length=2)
    @test step(r[end:-1:1]) === -0.1 && r[end:-1:1] == [r[2], r[1]]
end

@testset "ranges with a step that is a 128-bit fraction" begin
    for T in (Float16, Float32, Float64)
        for h in (0, 1//2, -1//3, 1//10^20, -1//10^20, 10^30//7, typemax(Int128)//3, 1//0, -1//0), n in (0, 1, 2, 5), k in (1, 2)
            r = StepRangeLen(one(T), Rational{Int128}(h), n, min(k, max(n, 1)))
            for f in (issorted, allequal, allunique)
                e = Base.infer_effects(f, (typeof(r),))
                @test Core.Compiler.is_foldable(e) && Core.Compiler.is_nothrow(e)
                c = try collect(r) catch; continue end
                @test f(r) == f(c)
            end
        end
    end
end

module TestBareFloatLinRange
using Test
# a number type with no methods at all, and one with only what `cmp` needs
struct Bare <: AbstractFloat; v::Float64; end
struct Scaled <: AbstractFloat; v::Float64; end
Base.:*(w::Float64, a::Scaled) = w * a.v
Base.:(==)(a::Scaled, b::Scaled) = a.v == b.v
Base.isless(a::Scaled, b::Scaled) = isless(a.v, b.v)

r = LinRange{Bare}(Bare(1.0), Bare(3.0), 3)
@test r == r
s = LinRange{Scaled}(Scaled(1.0), Scaled(3.0), 3)
@test s == s
@test cmp(s, LinRange{Scaled}(Scaled(1.0), Scaled(0.5), 3)) === 1
end

@testset "a fraction as step with a length that can't be negated" begin
    # The range can't be collected, but its elements are all 1
    for r in (StepRangeLen(Float16(1), -1//10^5, UInt(3), 1), StepRangeLen(Float16(1), -1//10^17, UInt(3), 1), StepRangeLen(Float16(1), 1//2^54, UInt(3), 2))
        @test issorted(r)
        @test allequal(r)
        @test !allunique(r)
    end
    # The third element overflows
    @test !allunique(StepRangeLen(NaN, typemax(Int128)//1, 3))
end

@testset "intersect of ranges without a common concrete type has the shorter range's elements" begin
    ints = StepRangeLen{Any}(1, 1, 3)
    @test intersect(0.0:0.5:3.0, ints)::Vector{Any} == [1, 2, 3]
    @test all(x -> x isa Int, intersect(0.0:0.5:3.0, ints))
    @test repr(intersect(3.0:-0.5:0.0, ints)) == "Any[3, 2, 1]"
    @test repr(intersect(0.0:0.5:3.0, ints, 1:9)) == "Any[1, 2, 3]"
    @test isempty(intersect(StepRangeLen{Any}('b', 1, 3), StepRangeLen{Number}(1, 1, 2)))
end

@testset "the negative of a range of zeros has the sign of its elements" begin
    for z in (0.0, -0.0, 0.0f0, -0.0f0, Float16(0.0), Float16(-0.0))
        for r in (range(z, z, length=3), range(z, step=z, length=3), range(z, step=-z, length=1),
                  StepRangeLen(z, z, 3), StepRangeLen(z, -z, 5, 3)[1:2], range(z, z, length=7)[2:4])
            @test typeof(-r) === typeof(r)
            @test isequal(collect(-r), -collect(r))
            @test isequal(collect(.-r), -collect(r))
            @test isequal(collect(reverse(-r)), -collect(r)[end:-1:1])
        end
    end
    @test isempty(-range(-0.0, -0.0, length=0))
end

@testset "a slice of one element keeps the step, whatever the length of the range" begin
    for n in 1:4, r in (range(-0.3, step=0.1, length=n), range(1.0, step=-0.25, length=n)), i in 1:n
        @test step(r[i:-1:i]) === step(r[i:i])
        @test r[i:-1:i][1] === r[i]
    end
    @test step(range(-0.3, step=0.1, length=1)[1:-1:1]) === 0.1
end

@testset "a range of Bools that repeats true picks every element" begin
    for n in 2:4, s in (LinRange{Bool}(true, true, n), StepRangeLen{Bool}(1, 0, n))
        for r in (3:2:(2n + 1), (2n + 1):-2:3, 0x03:0x02:UInt8(2n + 1), 'a':2:('a' + 2n - 2), big(3):2:(2n + 1))
            @test r[s] == r[collect(s)] == collect(r)
            @test typeof(r[s]) === typeof(r[LinRange{Bool}(false, false, n)])
        end
    end
    r = 3:2:7
    @test isempty(r[StepRangeLen{Bool}(0, 0, 3)])
    @test (3:2:5)[LinRange{Bool}(false, true, 2)] == [5]
    @test (3:2:5)[LinRange{Bool}(true, false, 2)] == [3]
    @test_throws BoundsError r[LinRange{Bool}(true, true, 2)]
end

@testset "== of ranges with a missing element" begin
    m = StepRangeLen(missing, 1, 2)
    @test ismissing(m == 0:1)
    @test ismissing(0:1 == m)
    @test (m == 0:2) === false
    @test ismissing(m == StepRangeLen(0, 1, 2))
    @test @inferred(1:3 == LinRange(1, 3, 3))
end

@testset "membership in a range that isn't in order" begin
    r = StepRangeLen(1.0, typemax(Int), 5)
    @test 1.0 in r && 1 in r && intersect(r, 0:1) == [1] && !isdisjoint([1.0], r)
    r = StepRangeLen{Float64,Int8,Int8,Int8}(Int8(127), Int8(1), 3, 2)
    @test r[1] == 126 && 126.0 in r
    r = StepRangeLen(0.0, typemax(Int), 3)
    @test 0.0 in r && intersect(Set(0.0), r) == Set(0.0) && !isdisjoint(Set(0.0), r) && isdisjoint(Set(-0.0), r)
    setprecision(BigFloat, 3) do
        r = LinRange(BigFloat(3), BigFloat(5), 12)
        @test r[3] == 3.5 && 3.5 in r && intersect(r, 3.5:3.5) == [3.5]
    end
    # What the step leads to can lie outside
    for r in (range(big(0.1), big(0.9), length=5), LinRange(big(0.1), big(0.9), 5), range(big(0.9), big(0.1), length=5)), x in (-0.1, 0.0, 0.95, 1.0, 1.05, 1.2)
        @test !(x in r) && isempty(intersect(r, [x])) && isempty(intersect([x], r)) && isdisjoint(r, [x])
    end
    # The order is that of the first argument
    @testset for r in (StepRangeLen{Int8,Int8,Int8,Int8}(Int8(0), Int8(64), 4), StepRangeLen{Float64}(2, 3, UInt64(6), 4),
                       StepRangeLen{Float64}(Float16(-0.0), 9223372036854775806, Int8(4), 3), StepRangeLen(2, 3, 6, 4), 8.0:-3.0:-7.0)
        for v in (0:100, 100:-1:0, -20:7, [64, 0, 5, 2, 4, 8])
            v isa AbstractRange && @test intersect(v, r) == [x for x in v if x in collect(r)]
            @test intersect(r, v) == [x for x in r if x in v]
        end
    end
end

mutable struct CountedPositions <: AbstractUnitRange{Int}; reads::Int; end
Base.first(s::CountedPositions) = (s.reads += 1; 2)
Base.last(::CountedPositions) = 4
Base.length(::CountedPositions) = 3
@testset "a slice of a long range" begin
    if Sys.WORD_SIZE == 64
        n = 2^53 + 1
        r = StepRangeLen(1.0, 2.0^54, n, n)
        @test r[1:n][n] === r[n] && r[2:n][n-1] === r[n] && r[1:n][1] === r[1] && r[1:n-1][n-1] === r[n-1]
        r = StepRangeLen(1.0, 2.0^54, n + 1, n)
        @test r[1:n+1][n+1] === r[n+1] && r[1:n][n] === r[n]
    end
    for T in (Int8, Int64, UInt8, UInt64, Float64), I in (Int64, UInt8, UInt64, UInt128), L in (Int64, UInt64), o in 1:4, a in 1:5
        r = StepRangeLen(T(5), T(2), L(4), L(o))
        @test isempty(r[I(a):I(a-1)]) && isempty(r[I(a):I(2):I(a-1)])
    end
    for T in (UInt64, UInt128), (x, st) in ((T(5), T(2)), (typemax(T), T(1)), (T(0), typemax(T))), o in (1, 2, 4)
        r = StepRangeLen(x, st, 4, o) # some of these wrap around
        for s in (4:-1:1, 3:-1:2, 4:-3:1, Int8(3):Int8(-1):Int8(1), 1:2:3, UInt(2):UInt(4))
            @test collect(r[s]) == [r[i] for i in s]
        end
    end
    for r in (StepRangeLen(UInt128(0), 0x01, big(5), big(1)), StepRangeLen(UInt128(5), 1, big(5), big(2)))
        @test r[4:-1:1] == [r[i] for i in 4:-1:1] && r[1:4] == [r[i] for i in 1:4]
    end
    # The step of the slice doesn't fit the type of the step, but the elements do.
    for r in (StepRangeLen(UInt128(5), typemax(Int), big(5)), StepRangeLen(typemax(UInt128), typemax(UInt) - 2, big(5), big(5))),
            s in (5:-2:1, 5:-4:1, 1:2:5, 0x01:0x03:0x04)
        @test collect(r[s]) == [r[i] for i in s]
    end
    # The step of the slice is negative, but its type is unsigned.
    for S in (Int8, Int64), s in (UInt(2):UInt(2):UInt(4), UInt(2):UInt(2):UInt(5), UInt128(1):UInt128(3)), o in (1, 2, 4)
        @test StepRangeLen(5.0, S(-3), 5, o)[s] == [5.0 - 3 * (Int(i) - o) for i in s]
    end
    # An empty slice starts where its first index points, if the offset's type has a number for it.
    for U in (UInt8, UInt, UInt128)
        r = StepRangeLen(1.0, -1.0, U(5))
        @test first(r[4:3]) === -2.0
        @test first(r[U(4):U(3)]) === -2.0
        @test first((r * 0.0)[1:0]) == 0.0
        @test isempty(r[1:0]) && isempty(r[0:-1]) && isempty(r[U(3):U(2)])
    end
    s = CountedPositions(0)
    @test (1:2:9)[s] == 3:2:7 && s.reads == 4
end

@testset "integer ranges that wrap around, of mixed types (crutcher/verne#4225)" begin
    @test intersect(StepRangeLen(UInt64(5), UInt64(0), 3, 2), UInt64(1):UInt64(9)) == [5]
    @test intersect(0x04:0x07, StepRangeLen(0x0c, 127, 0x00, 0x01)) == []
    down = StepRangeLen(7, typemax(UInt), 5, 2) # 8, 7, 6, 5, 4
    @test intersect(down, 5:9) == [8, 7, 6, 5]
    @test [x in down for x in 1:9] == [x in collect(down) for x in 1:9]
    Ts = (Int8, Int64, UInt64, UInt128)
    for R in Ts, S in Ts, L in Ts, a in (0, 5, typemin(R), typemax(R)), s in (0, 1, 3, -1, -2, 4, typemin(S), typemax(S)), (n, o) in ((4, 1), (5, 3), (2, 2))
        r = StepRangeLen(a % R, s % S, L(n), L(o))
        v = try collect(r) catch; continue end
        for x in Any[0:9; v; typemin(R); typemax(R); 3.0; 2.5]
            (x in r) === any(==(x), v) || @test (r, x, x in r) === nothing
        end
        iszero(s % S) || @test intersect(r, 0:9) == intersect(v, 0:9)
    end
    # a long one is not searched element by element
    long = StepRangeLen(typemax(UInt64) - 5, UInt64(6), 2^60)
    @test long[2^59] in long && long[end] in long && !(long[2^59] + 1 in long)
end

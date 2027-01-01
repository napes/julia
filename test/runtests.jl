# This file is a part of Julia. License is MIT: https://julialang.org/license

using Statistics, Test, Random, LinearAlgebra, SparseArrays, Dates
using Test: guardseed

Random.seed!(123)

@testset "middle" begin
    @test middle(3) === 3.0
    @test middle(2, 3) === 2.5
    let x = ((floatmax(1.0)/4)*3)
        @test middle(x, x) === x
    end
    @test middle(1:8) === 4.5
    @test middle([1:8;]) === 4.5

    @test middle(5.0 + 2.0im, 2.0 + 3.0im) == 3.5 + 2.5im
    @test middle(5.0 + 2.0im) == 5.0 + 2.0im

    # ensure type-correctness
    for T in [Bool,Int8,Int16,Int32,Int64,Int128,UInt8,UInt16,UInt32,UInt64,UInt128,Float16,Float32,Float64]
        @test middle(one(T)) === middle(one(T), one(T))
    end

    @test_throws Union{MethodError, ArgumentError} middle(Int[])
    @test_throws ArgumentError middle(1:0)

    @test middle(0:typemax(Int)) === typemax(Int) / 2
end

@testset "median" begin
    @test median([1.]) === 1.
    @test median([1.,3]) === 2.
    @test median([1.,3,2]) === 2.

    @test median([1,3,2]) === 2.0
    @test median([1,3,2,4]) === 2.5

    @test median([0.0,Inf]) == Inf
    @test median([0.0,-Inf]) == -Inf
    @test median([0.,Inf,-Inf]) == 0.0
    @test median([1.,-1.,Inf,-Inf]) == 0.0
    @test isnan(median([-Inf,Inf]))

    X = [2 3 1 -1; 7 4 5 -4]
    @test all(median(X, dims=2) .== [1.5, 4.5])
    @test all(median(X, dims=1) .== [4.5 3.5 3.0 -2.5])
    @test X == [2 3 1 -1; 7 4 5 -4] # issue #17153

    @test_throws ArgumentError median([])
    @test isnan(median([NaN]))
    @test isnan(median([0.0,NaN]))
    @test isnan(median([NaN,0.0]))
    @test isnan(median([NaN,0.0,1.0]))
    @test isnan(median(Any[NaN,0.0,1.0]))
    @test isequal(median([NaN 0.0; 1.2 4.5], dims=2), reshape([NaN; 2.85], 2, 1))
    # slices that can't be written (Verne #3787)
    for r in (1:3, 1.0:3, LinRange(1, 3, 3), Base.OneTo(3), view(0:4, 2:4))
        @test median(r; dims=1) == [2.0]
    end
    @test median(reshape(1:4, 2, 2); dims=1) == [1.5 3.5]
    @test median(reshape(1:4, 2, 2); dims=(1, 2)) == [2.5;;]

    # the specific NaN value is propagated from the input
    @test median([NaN]) === NaN
    @test median([0.0,NaN]) === NaN
    @test median([0.0,NaN,NaN]) === NaN
    @test median([-NaN]) === -NaN
    @test median([0.0,-NaN]) === -NaN
    @test median([0.0,-NaN,-NaN]) === -NaN

    @test ismissing(median([1, missing]))
    @test ismissing(median([1, 2, missing]))
    @test ismissing(median([NaN, 2.0, missing]))
    @test ismissing(median([NaN, missing]))
    @test ismissing(median([missing, NaN]))
    @test ismissing(median(Any[missing, 2.0, 3.0, 4.0, NaN]))
    @test median(skipmissing([1, missing, 2])) === 1.5

    @test median!([1 2 3 4]) == 2.5
    @test median!([1 2; 3 4]) == 2.5

    @test invoke(median, Tuple{AbstractVector}, 1:10) == median(1:10) == 5.5

    @test @inferred(median(Float16[1, 2, NaN])) === Float16(NaN)
    @test @inferred(median(Float16[1, 2, 3]))   === Float16(2)
    @test @inferred(median(Float32[1, 2, NaN])) === NaN32
    @test @inferred(median(Float32[1, 2, 3]))   === 2.0f0

    # custom type implementing minimal interface
    struct A
        x
    end
    Statistics.middle(x::A, y::A) = A(middle(x.x, y.x))
    Base.isless(x::A, y::A) = isless(x.x, y.x)
    @test median([A(1), A(2)]) === A(1.5)
    @test median(Any[A(1), A(2)]) === A(1.5)
end

struct LoggedColumn <: AbstractVector{Union{Missing,Int}}
    indices::Vector{Int}
end
Base.size(::LoggedColumn) = (3,)
Base.getindex(a::LoggedColumn, i::Int) = (push!(a.indices, i); i)
@testset "Dimensional means avoid a scan for missing values (#3587)" begin
    a = LoggedColumn(Int[])
    @test mean(a; dims=1) == [2.0]
    @test a.indices == [1, 1, 2, 3]
end

@testset "mean" begin
    # missing in the first element (Verne #3799)
    @test isequal(mean([missing 2; 3 5]; dims=1), [missing 3.5])
    @test isequal(mean([missing 2; 3 5]; dims=2), [missing; 4.0;;])
    @test isequal(mean(fill(missing, 2, 2); dims=1), [missing missing])
    # the function is called once for each element, and for the first one and a start
    calls = Ref(0)
    @test isequal(mean(x -> (calls[] += 1; x), Union{Missing,Float64}[fill(missing, 100) ones(100)]; dims=1), [missing 1])
    @test calls[] <= 202
    # and the type of one slice is not that of another
    @test isequal(mean(Union{Missing,Real}[missing Float16(1) 65536]; dims=1), [missing 1 65536])
    @test isequal(mean([missing 2^55; missing 2-2^55]; dims=1), [missing 1])
    # arrays as elements (Verne #3789)
    @test mean(eachcol([1 2; 3 4]); dims=1)::Vector{Vector{Float64}} == [[1.5, 3.5]]
    @test mean([[1 2; 3 4]', [2 2; 2 3]']; dims=1) == [[1.5 2.5; 2 3.5]]
    @test mean([[1, 3], view([2, 4], :)]; dims=1) == [[1.5, 3.5]]
    @test mean(x -> 2x, [1:2, 2:3]; dims=1) == [[3, 5]]
    # their sum is exact, as for other integers
    @test mean(eachcol([2^55 2-2^55]); dims=1) == [[1]]
    @test mean(eachcol(Int8[100 100]); dims=1) == [[100]]
    @test mean((1,2,3)) === 2.
    @test mean([0]) === 0.
    @test mean([1.]) === 1.
    @test mean([1.,3]) == 2.
    @test mean([1,2,3]) == 2.
    @test mean([0 1 2; 4 5 6], dims=1) == [2.  3.  4.]
    @test mean([1 2 3; 4 5 6], dims=1) == [2.5 3.5 4.5]
    @test mean(-, [1 2 3 ; 4 5 6], dims=1) == [-2.5 -3.5 -4.5]
    @test mean(-, [1 2 3 ; 4 5 6], dims=2) == transpose([-2.0 -5.0])
    @test mean(-, [1 2 3 ; 4 5 6], dims=(1, 2)) == -3.5 .* ones(1, 1)
    @test mean(-, [1 2 3 ; 4 5 6], dims=(1, 1)) == [-2.5 -3.5 -4.5]
    @test mean(-, [1 2 3 ; 4 5 6], dims=()) == Float64[-1 -2 -3 ; -4 -5 -6]
    @test mean(i->i+1, 0:2) === 2.
    @test mean(isodd, [3]) === 1.
    @test mean(x->3x, (1,1)) === 3.

    # mean of iterables:
    n = 10; a = randn(n); b = randn(n)
    @test mean(Tuple(a)) ≈ mean(a)
    @test mean(Tuple(a + b*im)) ≈ mean(a + b*im)
    @test mean(cos, Tuple(a)) ≈ mean(cos, a)
    @test mean(x->x/2, a + b*im) ≈ mean(a + b*im) / 2.
    @test ismissing(mean(Tuple((1, 2, missing, 4, 5))))

    @test isnan(mean([NaN]))
    @test isnan(mean([0.0,NaN]))
    @test isnan(mean([NaN,0.0]))
    @test isnan(mean([-NaN]))
    @test isnan(mean([0.0,-NaN]))
    @test isnan(mean([0.0,-NaN,-NaN]))

    @test isnan(mean([0.,Inf,-Inf]))
    @test isnan(mean([1.,-1.,Inf,-Inf]))
    @test isnan(mean([-Inf,Inf]))
    @test isequal(mean([NaN 0.0; 1.2 4.5], dims=2), reshape([NaN; 2.85], 2, 1))

    @test ismissing(mean([1, missing]))
    @test ismissing(mean([NaN, missing]))
    @test ismissing(mean([missing, NaN]))
    @test isequal(mean([missing 1.0; 2.0 3.0], dims=1), [missing 2.0])
    A = Matrix{Union{Missing,Int}}(fill(typemax(Int), 17, 3))
    @test mean(A; dims=1)::Matrix{Float64} == fill(Float64(typemax(Int)), 1, 3)
    # A whole mean has the type of any other mean, also when the first value is missing.
    @test mean(Union{Missing,Int}[missing 2; 3 4]; dims=1) isa Matrix{Union{Missing,Float64}}
    # A mapping that handles missing itself keeps its own result type.
    @test mean(x -> coalesce(x, 0), Union{Missing,Int}[1 missing]; dims=1)::Matrix{Float64} == [1 0]
    @test mean(skipmissing([1, missing, 2])) === 1.5
    @test isequal(mean(Complex{Float64}[]), NaN+NaN*im)
    @test mean(Complex{Float64}[]) isa Complex{Float64}
    @test isequal(mean(skipmissing(Complex{Float64}[])), NaN+NaN*im)
    @test mean(skipmissing(Complex{Float64}[])) isa Complex{Float64}
    @test isequal(mean(abs, Complex{Float64}[]), NaN)
    @test mean(abs, Complex{Float64}[]) isa Float64
    @test isequal(mean(abs, skipmissing(Complex{Float64}[])), NaN)
    @test mean(abs, skipmissing(Complex{Float64}[])) isa Float64
    @test isequal(mean(Int[]), NaN)
    @test mean(Int[]) isa Float64
    @test isequal(mean(skipmissing(Int[])), NaN)
    @test mean(skipmissing(Int[])) isa Float64
    @test_throws Exception mean([])
    @test_throws Exception mean(skipmissing([]))
    @test_throws ArgumentError mean((1 for i in 2:1))
    if VERSION >= v"1.6.0-DEV.83"
        @test_throws ArgumentError mean(())
        @test_throws ArgumentError mean(Union{}[])
    end

    # Check that small types are accumulated using wider type
    for T in (Int8, UInt8)
        x = [typemax(T) typemax(T)]
        g = (v for v in x)
        @test mean(x) == mean(g) == typemax(T)
        @test mean(identity, x) == mean(identity, g) == typemax(T)
        @test mean(x, dims=2) == [typemax(T)]'
    end
    # Check that mean avoids integer overflow (#22)
    let x = fill(typemax(Int), 10), a = tuple(x...)
        @test (mean(x) == mean(x, dims=1)[] == mean(float, x)
               == mean(a) == mean(v for v in x)  == mean(v for v in a)
               ≈ float(typemax(Int)))
    end
    let x = rand(10000)  # mean should use sum's accurate pairwise algorithm
        @test mean(x) == sum(x) / length(x)
    end
    @test mean(Number[1, 1.5, 2+3im]) === 1.5+1im # mixed-type array
    @test mean(v for v in Number[1, 1.5, 2+3im]) === 1.5+1im
    @test isnan(@inferred mean(Int[]))
    @test isnan(@inferred mean(Float32[]))
    @test isnan(@inferred mean(Float64[]))
    @test isnan(@inferred mean(Iterators.filter(x -> true, Int[])))
    @test isnan(@inferred mean(Iterators.filter(x -> true, Float32[])))
    @test isnan(@inferred mean(Iterators.filter(x -> true, Float64[])))

    # using a number as a "function"
    @test_throws "ArgumentError: mean(f, itr) requires a function and an iterable.\nPerhaps you meant mean((x, y))" mean(1, 2)
    struct T <: Number
        x::Int
    end
    (t::T)(y) = t.x == 0 ? t(y, y + 1, y + 2) : t.x * y
    @test mean(T(2), 3) === 6.0
    @test_throws MethodError mean(T(0), 3)
    struct U <: Number
        x::Int
    end
    (t::U)(y) = t.x == 0 ? throw(MethodError(T)) : t.x * y
    @test @inferred mean(U(2), 3) === 6.0
end

@testset "mean/median for ranges" begin
    for f in (mean, median)
        for n = 2:5
            @test f(2:n) == f([2:n;])
            @test f(2:0.1:n) ≈ f([2:0.1:n;])
        end
    end
    @test mean(2:0.1:4) === 3.0  # N.B. mean([2:0.1:4;]) != 3
    @test mean(LinRange(2im, 4im, 21)) === 3.0im
    @test mean(2:1//10:4) === 3//1
    @test isnan(@inferred(mean(2:1))::Float64)
    @test isnan(@inferred(mean(big(2):1))::BigFloat)
    z = @inferred(mean(LinRange(2im, 1im, 0)))::ComplexF64
    @test isnan(real(z)) & isnan(imag(z))
    @test_throws DivideError mean(2//1:1)
    @test mean(typemax(Int):typemax(Int)) === float(typemax(Int))
    @test mean(prevfloat(Inf):prevfloat(Inf)) === prevfloat(Inf)
end

@testset "means (etc) of ranges; issue #120" begin
    @test (@inferred mean(Int8(123):Int8(123))) === 123.0
    @test (@inferred median(Int8(123):Int8(123))) === 123.0
    @test (@inferred mean(Int8(126):Int8(127))) === 126.5
    @test (@inferred median(Int8(126):Int8(127))) === 126.5
    @test (@inferred mean(typemax(Int):typemax(Int))) === typemax(Int)/1
    @test (@inferred median(typemax(Int):typemax(Int))) === typemax(Int)/1
    @test (@inferred mean(UInt8(255):UInt8(255))) === 255.0
    @test (@inferred median(UInt8(255):UInt8(255))) === 255.0
    @test (@inferred mean(Float16(12345):Float16(12345))) === Float16(12345)
    @test (@inferred median(Float16(12345):Float16(12345))) === Float16(12345)
    @test (@inferred mean(Float16(12345):Float16(54321))) === Float16(33333)
    @test (@inferred median(Float16(12345):Float16(54321))) === Float16(33333)

    for T in (Int8, UInt8, Int32, UInt32, Int64, UInt64)
        @test (@inferred mean(typemin(T):typemin(T))) === typemin(T)/1
        @test (@inferred median(typemin(T):typemin(T))) === typemin(T)/1
        @test (@inferred mean(typemax(T):typemax(T))) === typemax(T)/1
        @test (@inferred median(typemax(T):typemax(T))) === typemax(T)/1
        @test (@inferred mean(typemin(T):typemin(T))) === typemin(T)/1
        @test (@inferred median(typemin(T):typemin(T))) === typemin(T)/1
    end
end

@testset "var & std" begin
    # edge case: empty vector
    # iterable; this has to throw for type stability
    @test_throws ArgumentError var(())
    @test_throws ArgumentError var((); corrected=false)
    @test_throws ArgumentError var((); mean=2)
    @test_throws ArgumentError var((); mean=2, corrected=false)
    # reduction
    @test isnan(var(Int[]))
    @test isnan(var(Int[]; corrected=false))
    @test isnan(var(Int[]; mean=2))
    @test isnan(var(Int[]; mean=2, corrected=false))
    # reduction across dimensions
    @test isequal(var(Int[], dims=1), [NaN])
    @test isequal(var(Int[], dims=1; corrected=false), [NaN])
    @test isequal(var(Int[], dims=1; mean=[2]), [NaN])
    @test isequal(var(Int[], dims=1; mean=[2], corrected=false), [NaN])

    # edge case: one-element vector
    # iterable
    @test isnan(@inferred(var((1,))))
    @test var((1,); corrected=false) === 0.0
    @test var((1,); mean=2) === Inf
    @test var((1,); mean=2, corrected=false) === 1.0
    # reduction
    @test isnan(@inferred(var([1])))
    @test var([1]; corrected=false) === 0.0
    @test var([1]; mean=2) === Inf
    @test var([1]; mean=2, corrected=false) === 1.0
    # reduction across dimensions
    @test isequal(@inferred(var([1], dims=1)), [NaN])
    @test var([1], dims=1; corrected=false) ≈ [0.0]
    @test var([1], dims=1; mean=[2]) ≈ [Inf]
    @test var([1], dims=1; mean=[2], corrected=false) ≈ [1.0]

    @test var(1:8) == 6.
    @test varm(1:8, 1) == varm(Vector(1:8), 1)
    @test var(1:8; mean=1) == var(Vector(1:8); mean=1)
    @test var(1:8; corrected=false) == var(Vector(1:8); corrected=false)
    @test varm(1:8, 1; corrected=false) == varm(Vector(1:8), 1; corrected=false)
    @test var(1:8; mean=1, corrected=false) == var(Vector(1:8); mean=1, corrected=false)
    @test isnan(varm(1:1,1))
    @test isnan(var(1:1))
    @test isnan(var(1:1; mean=1))
    @test !isnan(var(1:1; corrected=false))
    @test isnan(var(1:0; corrected=false))
    @test !isnan(varm(1:1, 1; corrected=false))
    @test isnan(varm(1:0, 1; corrected=false))
    @test isnan(var(1:-1))
    @test isnan(varm(1:-1,1))
    @test isnan(var(1:-1; mean=1))
    @test isnan(var(1:-1; corrected=false))
    @test isnan(varm(1:-1, 1; corrected=false))

    let r = LinRange(1 + 2im, 3 + 4im, 11), m = mean(r)
        @test (@inferred var(r))::Float64 ≈ var(r; mean=m)
        @test (@inferred var(r; mean=m))::Float64 ≈ var(r)
        @test (@inferred varm(r, m))::Float64 ≈ varm(collect(r), m)
    end

    @test @inferred(var(1.0:8.0)) == 6.
    @test varm(1.0:8.0,1.0) == varm(Vector(1.0:8.0),1)
    @test isnan(varm(1.0:1.0,1.0))
    @test isnan(var(1.0:1.0))
    @test isnan(var(1.0:-1.0))

    @test @inferred(var(1.0f0:8.0f0)) === 6.f0
    @test varm(1.0f0:8.0f0,1.0f0) == varm(Vector(1.0f0:8.0f0),1)
    @test isnan(varm(1.0f0:1.0f0,1.0f0))
    @test isnan(var(1.0f0:1.0f0))
    @test isnan(var(1.0f0:-1.0f0))

    @test varm([1,2,3], 2) ≈ 1.
    @test var([1,2,3]) ≈ 1.
    @test var([1,2,3]; corrected=false) ≈ 2.0/3
    @test var([1,2,3]; mean=0) ≈ 7.
    @test var([1,2,3]; mean=0, corrected=false) ≈ 14.0/3

    @test varm((1,2,3), 2) ≈ 1.
    @test var((1,2,3)) ≈ 1.
    @test var((1,2,3); corrected=false) ≈ 2.0/3
    @test var((1,2,3); mean=0) ≈ 7.
    @test var((1,2,3); mean=0, corrected=false) ≈ 14.0/3
    @test_throws ArgumentError var((1,2,3); mean=())

    @test var([1 2 3 4 5; 6 7 8 9 10], dims=2) ≈ [2.5 2.5]'
    @test var([1 2 3 4 5; 6 7 8 9 10], dims=2; corrected=false) ≈ [2.0 2.0]'

    @test var(collect(1:99), dims=1) ≈ [825]
    @test var(Matrix(transpose(collect(1:99))), dims=2) ≈ [825]

    @test stdm([1,2,3], 2) ≈ 1.
    @test std([1,2,3]) ≈ 1.
    @test std([1,2,3]; corrected=false) ≈ sqrt(2.0/3)
    @test std([1,2,3]; mean=0) ≈ sqrt(7.0)
    @test std([1,2,3]; mean=0, corrected=false) ≈ sqrt(14.0/3)

    @test stdm([1.0,2,3], 2) ≈ 1.
    @test std([1.0,2,3]) ≈ 1.
    @test std([1.0,2,3]; corrected=false) ≈ sqrt(2.0/3)
    @test std([1.0,2,3]; mean=0) ≈ sqrt(7.0)
    @test std([1.0,2,3]; mean=0, corrected=false) ≈ sqrt(14.0/3)

    @test stdm([1.0,2,3], [0]; dims=1, corrected=false)[] ≈ sqrt(14.0/3)
    @test std([1.0,2,3]; dims=1)[] ≈ 1.
    @test std([1.0,2,3]; dims=1, corrected=false)[] ≈ sqrt(2.0/3)
    @test std([1.0,2,3]; dims=1, mean=[0])[] ≈ sqrt(7.0)
    @test std([1.0,2,3]; dims=1, mean=[0], corrected=false)[] ≈ sqrt(14.0/3)

    @test stdm((1,2,3), 2) ≈ 1.
    @test std((1,2,3)) ≈ 1.
    @test std((1,2,3); corrected=false) ≈ sqrt(2.0/3)
    @test std((1,2,3); mean=0) ≈ sqrt(7.0)
    @test std((1,2,3); mean=0, corrected=false) ≈ sqrt(14.0/3)

    @test stdm([1 2 3 4 5; 6 7 8 9 10], [3.0,8.0], dims=2) ≈ sqrt.([2.5 2.5]')
    @test stdm([1 2 3 4 5; 6 7 8 9 10], [3.0,8.0], dims=2; corrected=false) ≈ sqrt.([2.0 2.0]')
    @test std([1 2 3 4 5; 6 7 8 9 10], dims=2) ≈ sqrt.([2.5 2.5]')
    @test std([1 2 3 4 5; 6 7 8 9 10], dims=2; corrected=false) ≈ sqrt.([2.0 2.0]')

    let A = ComplexF64[exp(i*im) for i in 1:10^4]
        @test varm(A, 0.) ≈ sum(map(abs2, A)) / (length(A) - 1)
        @test varm(A, mean(A)) ≈ var(A)
    end

    @test var([1//1, 2//1]) isa Rational{Int}
    @test var([1//1, 2//1], dims=1) isa Vector{Rational{Int}}

    @test std([1//1, 2//1]) isa Float64
    @test std([1//1, 2//1], dims=1) isa Vector{Float64}

    @testset "var: empty cases" begin
        A = Matrix{Int}(undef, 0,1)
        @test var(A) === NaN

        @test isequal(var(A, dims=1), fill(NaN, 1, 1))
        @test isequal(var(A, dims=2), fill(NaN, 0, 1))
        @test isequal(var(A, dims=(1, 2)), fill(NaN, 1, 1))
        @test isequal(var(A, dims=3), fill(NaN, 0, 1))
    end

    # issue #6672
    @test std(AbstractFloat[1,2,3], dims=1) == [1.0]

    for f in (var, std)
        @test ismissing(f([1, missing]))
        @test ismissing(f([NaN, missing]))
        @test ismissing(f([missing, NaN]))
        @test isequal(f([missing 1.0; 2.0 3.0], dims=1), [missing f([1.0, 3.0])])
        @test f(skipmissing([1, missing, 2])) === f([1, 2])
    end
    for f in (varm, stdm)
        @test ismissing(f([1, missing], 0))
        @test ismissing(f([1, 2], missing))
        @test ismissing(f([1, NaN], missing))
        @test ismissing(f([NaN, missing], 0))
        @test ismissing(f([missing, NaN], 0))
        @test ismissing(f([NaN, missing], missing))
        @test ismissing(f([missing, NaN], missing))
        @test f(skipmissing([1, missing, 2]), 0) === f([1, 2], 0)
    end

    @test isequal(var(Complex{Float64}[]), NaN)
    @test var(Complex{Float64}[]) isa Float64
    @test isequal(var(skipmissing(Complex{Float64}[])), NaN)
    @test var(skipmissing(Complex{Float64}[])) isa Float64
    @test_throws Exception var([])
    @test_throws Exception var(skipmissing([]))
    @test_throws Exception var((1 for i in 2:1))
    @test isequal(var(Int[]), NaN)
    @test var(Int[]) isa Float64
    @test isequal(var(skipmissing(Int[])), NaN)
    @test var(skipmissing(Int[])) isa Float64

    # over dimensions with provided means
    for x in ([1 2 3; 4 5 6], sparse([1 2 3; 4 5 6]))
        @test var(x, dims=1, mean=mean(x, dims=1)) == var(x, dims=1)
        @test var(x, dims=1, mean=reshape(mean(x, dims=1), 1, :, 1)) == var(x, dims=1)
        @test var(x, dims=2, mean=mean(x, dims=2)) == var(x, dims=2)
        @test var(x, dims=2, mean=reshape(mean(x, dims=2), :)) == var(x, dims=2)
        @test var(x, dims=2, mean=reshape(mean(x, dims=2), :, 1, 1)) == var(x, dims=2)
        @test_throws DimensionMismatch var(x, dims=1, mean=ones(size(x, 1)))
        @test_throws DimensionMismatch var(x, dims=1, mean=ones(size(x, 1), 1))
        @test_throws DimensionMismatch var(x, dims=2, mean=ones(1, size(x, 2)))
        @test_throws DimensionMismatch var(x, dims=1, mean=ones(1, 1, size(x, 2)))
        @test_throws DimensionMismatch var(x, dims=2, mean=ones(1, size(x, 2), 1))
        @test_throws DimensionMismatch var(x, dims=2, mean=ones(size(x, 1), 1, 5))
        @test_throws DimensionMismatch var(x, dims=1, mean=ones(1, size(x, 2), 5))
    end
end

function safe_cov(x, y, zm::Bool, cr::Bool)
    n = length(x)
    if !zm
        x = x .- mean(x)
        y = y .- mean(y)
    end
    dot(vec(x), vec(y)) / (n - Int(cr))
end
X = [1.0  5.0;
     2.0  4.0;
     3.0  6.0;
     4.0  2.0;
     5.0  1.0]
Y = [6.0  2.0;
     1.0  7.0;
     5.0  8.0;
     3.0  4.0;
     2.0  3.0]

@testset "covariance" begin
    for vd in [1, 2], zm in [true, false], cr in [true, false]
        # println("vd = $vd: zm = $zm, cr = $cr")
        if vd == 1
            k = size(X, 2)
            Cxx = zeros(k, k)
            Cxy = zeros(k, k)
            for i = 1:k, j = 1:k
                Cxx[i,j] = safe_cov(X[:,i], X[:,j], zm, cr)
                Cxy[i,j] = safe_cov(X[:,i], Y[:,j], zm, cr)
            end
            x1 = vec(X[:,1])
            y1 = vec(Y[:,1])
        else
            k = size(X, 1)
            Cxx = zeros(k, k)
            Cxy = zeros(k, k)
            for i = 1:k, j = 1:k
                Cxx[i,j] = safe_cov(X[i,:], X[j,:], zm, cr)
                Cxy[i,j] = safe_cov(X[i,:], Y[j,:], zm, cr)
            end
            x1 = vec(X[1,:])
            y1 = vec(Y[1,:])
        end

        c = zm ? Statistics.covm(x1, 0, corrected=cr) :
                 cov(x1, corrected=cr)
        @test isa(c, Float64)
        @test c ≈ Cxx[1,1]
        @inferred cov(x1, corrected=cr)

        @test cov(X) == Statistics.covm(X, mean(X, dims=1))
        C = zm ? Statistics.covm(X, 0, vd, corrected=cr) :
                 cov(X, dims=vd, corrected=cr)
        @test size(C) == (k, k)
        @test C ≈ Cxx
        @inferred cov(X, dims=vd, corrected=cr)

        @test cov(x1, y1) == Statistics.covm(x1, mean(x1), y1, mean(y1))
        c = zm ? Statistics.covm(x1, 0, y1, 0, corrected=cr) :
                 cov(x1, y1, corrected=cr)
        @test isa(c, Float64)
        @test c ≈ Cxy[1,1]
        @inferred cov(x1, y1, corrected=cr)

        if vd == 1
            @test cov(x1, Y) == Statistics.covm(x1, mean(x1), Y, mean(Y, dims=1))
        end
        C = zm ? Statistics.covm(x1, 0, Y, 0, vd, corrected=cr) :
                 cov(x1, Y, dims=vd, corrected=cr)
        @test size(C) == (1, k)
        @test vec(C) ≈ Cxy[1,:]
        @inferred cov(x1, Y, dims=vd, corrected=cr)

        if vd == 1
            @test cov(X, y1) == Statistics.covm(X, mean(X, dims=1), y1, mean(y1))
        end
        C = zm ? Statistics.covm(X, 0, y1, 0, vd, corrected=cr) :
                 cov(X, y1, dims=vd, corrected=cr)
        @test size(C) == (k, 1)
        @test vec(C) ≈ Cxy[:,1]
        @inferred cov(X, y1, dims=vd, corrected=cr)

        @test cov(X, Y) == Statistics.covm(X, mean(X, dims=1), Y, mean(Y, dims=1))
        C = zm ? Statistics.covm(X, 0, Y, 0, vd, corrected=cr) :
                 cov(X, Y, dims=vd, corrected=cr)
        @test size(C) == (k, k)
        @test C ≈ Cxy
        @inferred cov(X, Y, dims=vd, corrected=cr)
    end

    @testset "floating point accuracy for `cov`" begin
        # Large numbers
        A = [4.0, 7.0, 13.0, 16.0]
        C = A .+ 1.0e10
        @test cov(A) ≈ cov(A, A) ≈
            cov(reshape(A, :, 1))[1] ≈ cov(reshape(A, :, 1))[1] ≈
            cov(C, C) ≈ var(C)

        # Large Vector{Float32}
        A = 20*randn(Float32, 10_000_000) .+ 100
        @test cov(A) ≈ cov(A, A) ≈
            cov(reshape(A, :, 1))[1] ≈ cov(reshape(A, :, 1))[1] ≈
            var(A)
    end

    @testset "cov with missing" begin
        @test cov([missing]) === cov([1, missing]) === missing
        @test cov([1, missing], [2, 3]) === cov([1, 3], [2, missing]) === missing
        @test_throws Exception cov([1 missing; 2 3])
        @test_throws Exception cov([1 missing; 2 3], [1, 2])
        @test_throws Exception cov([1, 2], [1 missing; 2 3])
        @test isequal(cov([1 2; 2 3], [1, missing]), [missing missing]')
        @test isequal(cov([1, missing], [1 2; 2 3]), [missing missing])
    end
end

function safe_cor(x, y, zm::Bool)
    if !zm
        x = x .- mean(x)
        y = y .- mean(y)
    end
    x = vec(x)
    y = vec(y)
    dot(x, y) / (sqrt(dot(x, x)) * sqrt(dot(y, y)))
end
@testset "correlation" begin
    for vd in [1, 2], zm in [true, false]
        # println("vd = $vd: zm = $zm")
        if vd == 1
            k = size(X, 2)
            Cxx = zeros(k, k)
            Cxy = zeros(k, k)
            for i = 1:k, j = 1:k
                Cxx[i,j] = safe_cor(X[:,i], X[:,j], zm)
                Cxy[i,j] = safe_cor(X[:,i], Y[:,j], zm)
            end
            x1 = vec(X[:,1])
            y1 = vec(Y[:,1])
        else
            k = size(X, 1)
            Cxx = zeros(k, k)
            Cxy = zeros(k, k)
            for i = 1:k, j = 1:k
                Cxx[i,j] = safe_cor(X[i,:], X[j,:], zm)
                Cxy[i,j] = safe_cor(X[i,:], Y[j,:], zm)
            end
            x1 = vec(X[1,:])
            y1 = vec(Y[1,:])
        end

        c = zm ? Statistics.corm(x1, 0) : cor(x1)
        @test isa(c, Float64)
        @test c ≈ Cxx[1,1]
        @inferred cor(x1)

        @test cor(X) == Statistics.corm(X, mean(X, dims=1))
        C = zm ? Statistics.corm(X, 0, vd) : cor(X, dims=vd)
        @test size(C) == (k, k)
        @test C ≈ Cxx
        @inferred cor(X, dims=vd)

        @test cor(x1, y1) == Statistics.corm(x1, mean(x1), y1, mean(y1))
        c = zm ? Statistics.corm(x1, 0, y1, 0) : cor(x1, y1)
        @test isa(c, Float64)
        @test c ≈ Cxy[1,1]
        @inferred cor(x1, y1)

        if vd == 1
            @test cor(x1, Y) == Statistics.corm(x1, mean(x1), Y, mean(Y, dims=1))
        end
        C = zm ? Statistics.corm(x1, 0, Y, 0, vd) : cor(x1, Y, dims=vd)
        @test size(C) == (1, k)
        @test vec(C) ≈ Cxy[1,:]
        @inferred cor(x1, Y, dims=vd)

        if vd == 1
            @test cor(X, y1) == Statistics.corm(X, mean(X, dims=1), y1, mean(y1))
        end
        C = zm ? Statistics.corm(X, 0, y1, 0, vd) : cor(X, y1, dims=vd)
        @test size(C) == (k, 1)
        @test vec(C) ≈ Cxy[:,1]
        @inferred cor(X, y1, dims=vd)

        @test cor(X, Y) == Statistics.corm(X, mean(X, dims=1), Y, mean(Y, dims=1))
        C = zm ? Statistics.corm(X, 0, Y, 0, vd) : cor(X, Y, dims=vd)
        @test size(C) == (k, k)
        @test C ≈ Cxy
        @inferred cor(X, Y, dims=vd)
    end

    @test cor(repeat(1:17, 1, 17))[2] <= 1.0
    @test cor(1:17, 1:17) <= 1.0
    @test cor(1:17, 18:34) <= 1.0
    @test cor(Any[1, 2], Any[1, 2]) == 1.0
    @test isnan(cor([0], Int8[81]))
    let tmp = range(1, stop=85, length=100)
        tmp2 = Vector(tmp)
        @test cor(tmp, tmp) <= 1.0
        @test cor(tmp, tmp2) <= 1.0
    end

    @test cor(Int[]) === 1.0
    @test cor([im]) === 1.0 + 0.0im
    @test_throws Exception cor([])
    @test_throws Exception cor(Any[1.0])

    @test cor([1, missing]) === 1.0
    @test ismissing(cor([missing]))
    @test_throws Exception cor(Any[1.0, missing])

    @test Statistics.corm([true], 1.0) === 1.0
    @test_throws Exception Statistics.corm(Any[0.0, 1.0], 0.5)
    @test Statistics.corzm([true]) === 1.0
    @test_throws Exception Statistics.corzm(Any[0.0, 1.0])

    @testset "fractions" begin
        X = [0//1 1; 1 2; 2 4]
        @test @inferred(cor(X)) isa Matrix{Float64}
        @test cor(X) ≈ cor(float(X))
        @test cor(X, dims=2) ≈ cor(float(X), dims=2)
        @test @inferred(cor(X, copy(X))) ≈ cor(float(X))
        @test @inferred(cor(X[:, 1], X)) ≈ cor(float(X[:, 1]), float(X))
        @test @inferred(cor(X, X[:, 2])) ≈ cor(float(X), float(X[:, 2]))
        @test cor([0//1; 1;;], [0//1; 1;;]) ≈ [1.0;;]
        @test cor(X .+ im) ≈ cor(float(X) .+ im)
        @test cor(big.(X)) isa Matrix{BigFloat}
    end

    @testset "cor with missing" begin
        @test cor([missing]) === missing
        @test cor([1, missing]) == 1
        @test cor([1, missing], [2, 3]) === cor([1, 3], [2, missing]) === missing
        @test_throws Exception cor([1 missing; 2 3])
        @test_throws Exception cor([1 missing; 2 3], [1, 2])
        @test_throws Exception cor([1, 2], [1 missing; 2 3])
        @test isequal(cor([1 2; 2 3], [1, missing]), [missing missing]')
        @test isequal(cor([1, missing], [1 2; 2 3]), [missing missing])
    end
end

@testset "quantile" begin
    @test quantile([1,2,3,4],0.5) ≈ 2.5
    @test quantile([1,2,3,4],[0.5]) ≈ [2.5]
    @test quantile([1., 3],[.25,.5,.75])[2] ≈ median([1., 3])
    @test quantile(100.0:-1.0:0.0, 0.0:0.1:1.0) ≈ 0.0:10.0:100.0
    @test quantile(0.0:100.0, 0.0:0.1:1.0, sorted=true) ≈ 0.0:10.0:100.0
    @test quantile(100f0:-1f0:0.0, 0.0:0.1:1.0) ≈ 0f0:10f0:100f0
    @test quantile([Inf,Inf],0.5) == Inf
    @test quantile([-Inf,1],0.5) == -Inf

    @testset "integer probabilities with fractional parameters" begin
        @test @inferred(quantile([1, 2], 0; alpha=0.5)) === 1
        @test quantile([1, 2], UInt(0); alpha=0.5) == 1
        @test quantile([1, 2], 1; beta=0.25) === 2
        @test quantile!([3, 1, 2], [1, 0]; alpha=1//3, beta=1//4) == [3, 1]
        @test quantile([1.0, Inf], (0, 1); alpha=0.5) === (1.0, Inf)
        @test_throws ArgumentError quantile([1, 2], 0; alpha=-0.5)
    end

    @testset "infinite observations at interpolation points" begin
        @test quantile([0, 1, Inf], 0.5) === 1.0
        @test quantile([0, 1, Inf, Inf], 1//3) === 1.0
        @test quantile([-Inf, 1], 1.0) === 1.0
        @test quantile([1, Inf], 0.0) === 1.0
        @test quantile([Inf], (0.0, 1.0)) == (Inf, Inf)
        @test quantile!([Inf, -Inf], [0.0, 1.0]) == [-Inf, Inf]
        @test isnan(quantile([-Inf, Inf], 0.5))
    end

    @testset "ranks with low precision probabilities" begin
        @test quantile([zeros(2048); 1], Float16(1)) === 1.0
        @test quantile(4097.0:-1:1, Float16(0.5)) === 2049.0
        @test quantile(1.0:4096, Float16(0.5); sorted=true) === 2048.5
        @test quantile!(zeros(1), [ones(32768); zeros(32768)], Float16[0.5]) == [0.5]
        @test quantile(-(2^24):0, 1f0; sorted=true) === 0f0
        @test quantile(Float16[-Inf; zeros(4095)], Float16(2^-12)) === -Inf16
    end

    @testset "custom observations with matching weight types" begin
        struct Sample{T}
            x::T
        end
        Base.isfinite(a::Sample) = isfinite(a.x)
        Base.isless(a::Sample, b::Sample) = isless(a.x, b.x)
        Base.:-(a::Sample, b::Sample) = Sample(a.x - b.x)
        Base.:+(a::Sample, b::Sample) = Sample(a.x + b.x)
        Base.:*(w::T, a::Sample{T}) where T = Sample(w * a.x)
        for T in (Float16, Float32)
            v = Sample.(T[3, 1])
            @test quantile(v, T(0.5)) === Sample(T(2))
            @test quantile!(v, T[0.25, 0.75]) == Sample.(T[1.5, 2.5])
            @test quantile(Sample.(T[1, Inf]), zero(T)) === Sample(one(T))
        end
        v = Sample.([zeros(Float16, 2048); ones(Float16, 2048)])
        @test quantile(v, Float16(0.5)) === Sample(Float16(0.5))
        v[1] = Sample(-Inf16)
        @test quantile(v, Float16(2^-12)) === Sample(-Inf16)
    end

    # here it is required to introduce an absolute tolerance because the calculated value is 0
    @test quantile([0,1],1e-18) ≈ 1e-18 atol=1e-18
    @test quantile([1, 2, 3, 4],[]) == []
    @test quantile([1, 2, 3, 4], (0.5,)) == (2.5,)
    @test quantile([4, 9, 1, 5, 7, 8, 2, 3, 5, 17, 11],
                   (0.1, 0.2, 0.4, 0.9)) == (2.0, 3.0, 5.0, 11.0)
    @test quantile(Union{Int, Missing}[4, 9, 1, 5, 7, 8, 2, 3, 5, 17, 11],
                   [0.1, 0.2, 0.4, 0.9]) ≈ [2.0, 3.0, 5.0, 11.0]
    @test quantile(Any[4, 9, 1, 5, 7, 8, 2, 3, 5, 17, 11],
                   [0.1, 0.2, 0.4, 0.9]) ≈ [2.0, 3.0, 5.0, 11.0]
    @test quantile([4, 9, 1, 5, 7, 8, 2, 3, 5, 17, 11],
                   Any[0.1, 0.2, 0.4, 0.9]) ≈ [2.0, 3.0, 5.0, 11.0]
    @test quantile([4, 9, 1, 5, 7, 8, 2, 3, 5, 17, 11],
                   Any[0.1, 0.2, 0.4, 0.9]) isa Vector{Float64}
    @test quantile(Any[4, 9, 1, 5, 7, 8, 2, 3, 5, 17, 11],
                   Any[0.1, 0.2, 0.4, 0.9]) ≈ [2, 3, 5, 11]
    @test quantile(Any[4, 9, 1, 5, 7, 8, 2, 3, 5, 17, 11],
                   Any[0.1, 0.2, 0.4, 0.9]) isa Vector{Float64}
    @test quantile([1, 2, 3, 4], ()) == ()
    @test isempty(quantile([1, 2, 3, 4], Float64[]))
    @test quantile([1, 2, 3, 4], Float64[]) isa Vector{Float64}
    @test quantile([1, 2, 3, 4], []) isa Vector{Any}
    @test quantile([1, 2, 3, 4], [0, 1]) isa Vector{Int}

    @test quantile(Any[1, 2, 3], 0.5) isa Float64
    @test quantile(Any[1, big(2), 3], 0.5) isa BigFloat
    @test quantile(Any[1, 2, 3], Float16(0.5)) isa Float16
    @test quantile(Any[1, Float16(2), 3], Float16(0.5)) isa Float16
    @test quantile(Any[1, big(2), 3], Float16(0.5)) isa BigFloat

    @test quantile(reshape(1:100, (10, 10)), [0.00, 0.25, 0.50, 0.75, 1.00]) ==
        [1.0, 25.75, 50.5, 75.25, 100.0]

    # Need a large vector to actually check consequences of partial sorting
    x = rand(50)
    for sorted in (false, true)
        x[10] = NaN
        @test_throws ArgumentError quantile(x, 0.5, sorted=sorted)
        x = Vector{Union{Float64, Missing}}(x)
        x[10] = missing
        @test_throws ArgumentError quantile(x, 0.5, sorted=sorted)
    end
    @test quantile(skipmissing([1, missing, 2]), 0.5) === 1.5
    @test quantile([1], 0.5) === 1.0

    # length overflows to 0. Same error as an empty vector.
    let r = typemin(Int):typemax(Int)
        @test length(r) == 0
        @test !isempty(r)
        @test_throws ArgumentError("empty data vector") quantile!([0], r, [1])
        @test_throws ArgumentError("empty data vector") quantile(r, 0.5; sorted=true)
    end
    @test_throws ArgumentError quantile(Int[], 0.5)

    # make sure that type inference works correctly in normal cases
    for T in [Int, BigInt, Float64, Float16, BigFloat, Rational{Int}, Rational{BigInt}]
        for S in [Float64, Float16, BigFloat, Rational{Int}, Rational{BigInt}]
            @inferred quantile(T[1, 2, 3], S(0.5))
            @inferred quantile(T[1, 2, 3], S(0.6))
            @inferred quantile(T[1, 2, 3], S[0.5, 0.6])
            @inferred quantile(T[1, 2, 3], (S(0.5), S(0.6)))
        end
    end
    x = [3; 2; 1]
    y = zeros(3)
    @test quantile!(y, x, [0.1, 0.5, 0.9]) === y
    @test y ≈ [1.2, 2.0, 2.8]

    x = reshape(collect(1:100), (10, 10))
    y = zeros(5)
    @test quantile!(y, x, [0.00, 0.25, 0.50, 0.75, 1.00]) === y
    @test y ≈ [1.0, 25.75, 50.5, 75.25, 100.0]

    #tests for quantile calculation with configurable alpha and beta parameters
    v = [2, 3, 4, 6, 9, 2, 6, 2, 21, 17]

    # tests against scipy.stats.mstats.mquantiles method
    @test quantile(v, 0.0, alpha=0.0, beta=0.0) ≈ 2.0
    @test quantile(v, 0.2, alpha=1.0, beta=1.0) ≈ 2.0
    @test quantile(v, 0.4, alpha=0.0, beta=0.0) ≈ 3.4
    @test quantile(v, 0.4, alpha=0.0, beta=0.2) ≈ 3.32
    @test quantile(v, 0.4, alpha=0.0, beta=0.4) ≈ 3.24
    @test quantile(v, 0.4, alpha=0.0, beta=0.6) ≈ 3.16
    @test quantile(v, 0.4, alpha=0.0, beta=0.8) ≈ 3.08
    @test quantile(v, 0.4, alpha=0.0, beta=1.0) ≈ 3.0
    @test quantile(v, 0.4, alpha=0.2, beta=0.0) ≈ 3.52
    @test quantile(v, 0.4, alpha=0.2, beta=0.2) ≈ 3.44
    @test quantile(v, 0.4, alpha=0.2, beta=0.4) ≈ 3.36
    @test quantile(v, 0.4, alpha=0.2, beta=0.6) ≈ 3.28
    @test quantile(v, 0.4, alpha=0.2, beta=0.8) ≈ 3.2
    @test quantile(v, 0.4, alpha=0.2, beta=1.0) ≈ 3.12
    @test quantile(v, 0.4, alpha=0.4, beta=0.0) ≈ 3.64
    @test quantile(v, 0.4, alpha=0.4, beta=0.2) ≈ 3.56
    @test quantile(v, 0.4, alpha=0.4, beta=0.4) ≈ 3.48
    @test quantile(v, 0.4, alpha=0.4, beta=0.6) ≈ 3.4
    @test quantile(v, 0.4, alpha=0.4, beta=0.8) ≈ 3.32
    @test quantile(v, 0.4, alpha=0.4, beta=1.0) ≈ 3.24
    @test quantile(v, 0.4, alpha=0.6, beta=0.0) ≈ 3.76
    @test quantile(v, 0.4, alpha=0.6, beta=0.2) ≈ 3.68
    @test quantile(v, 0.4, alpha=0.6, beta=0.4) ≈ 3.6
    @test quantile(v, 0.4, alpha=0.6, beta=0.6) ≈ 3.52
    @test quantile(v, 0.4, alpha=0.6, beta=0.8) ≈ 3.44
    @test quantile(v, 0.4, alpha=0.6, beta=1.0) ≈ 3.36
    @test quantile(v, 0.4, alpha=0.8, beta=0.0) ≈ 3.88
    @test quantile(v, 0.4, alpha=0.8, beta=0.2) ≈ 3.8
    @test quantile(v, 0.4, alpha=0.8, beta=0.4) ≈ 3.72
    @test quantile(v, 0.4, alpha=0.8, beta=0.6) ≈ 3.64
    @test quantile(v, 0.4, alpha=0.8, beta=0.8) ≈ 3.56
    @test quantile(v, 0.4, alpha=0.8, beta=1.0) ≈ 3.48
    @test quantile(v, 0.4, alpha=1.0, beta=0.0) ≈ 4.0
    @test quantile(v, 0.4, alpha=1.0, beta=0.2) ≈ 3.92
    @test quantile(v, 0.4, alpha=1.0, beta=0.4) ≈ 3.84
    @test quantile(v, 0.4, alpha=1.0, beta=0.6) ≈ 3.76
    @test quantile(v, 0.4, alpha=1.0, beta=0.8) ≈ 3.68
    @test quantile(v, 0.4, alpha=1.0, beta=1.0) ≈ 3.6
    @test quantile(v, 0.6, alpha=0.0, beta=0.0) ≈ 6.0
    @test quantile(v, 0.6, alpha=1.0, beta=1.0) ≈ 6.0
    @test quantile(v, 0.8, alpha=0.0, beta=0.0) ≈ 15.4
    @test quantile(v, 0.8, alpha=0.0, beta=0.2) ≈ 14.12
    @test quantile(v, 0.8, alpha=0.0, beta=0.4) ≈ 12.84
    @test quantile(v, 0.8, alpha=0.0, beta=0.6) ≈ 11.56
    @test quantile(v, 0.8, alpha=0.0, beta=0.8) ≈ 10.28
    @test quantile(v, 0.8, alpha=0.0, beta=1.0) ≈ 9.0
    @test quantile(v, 0.8, alpha=0.2, beta=0.0) ≈ 15.72
    @test quantile(v, 0.8, alpha=0.2, beta=0.2) ≈ 14.44
    @test quantile(v, 0.8, alpha=0.2, beta=0.4) ≈ 13.16
    @test quantile(v, 0.8, alpha=0.2, beta=0.6) ≈ 11.88
    @test quantile(v, 0.8, alpha=0.2, beta=0.8) ≈ 10.6
    @test quantile(v, 0.8, alpha=0.2, beta=1.0) ≈ 9.32
    @test quantile(v, 0.8, alpha=0.4, beta=0.0) ≈ 16.04
    @test quantile(v, 0.8, alpha=0.4, beta=0.2) ≈ 14.76
    @test quantile(v, 0.8, alpha=0.4, beta=0.4) ≈ 13.48
    @test quantile(v, 0.8, alpha=0.4, beta=0.6) ≈ 12.2
    @test quantile(v, 0.8, alpha=0.4, beta=0.8) ≈ 10.92
    @test quantile(v, 0.8, alpha=0.4, beta=1.0) ≈ 9.64
    @test quantile(v, 0.8, alpha=0.6, beta=0.0) ≈ 16.36
    @test quantile(v, 0.8, alpha=0.6, beta=0.2) ≈ 15.08
    @test quantile(v, 0.8, alpha=0.6, beta=0.4) ≈ 13.8
    @test quantile(v, 0.8, alpha=0.6, beta=0.6) ≈ 12.52
    @test quantile(v, 0.8, alpha=0.6, beta=0.8) ≈ 11.24
    @test quantile(v, 0.8, alpha=0.6, beta=1.0) ≈ 9.96
    @test quantile(v, 0.8, alpha=0.8, beta=0.0) ≈ 16.68
    @test quantile(v, 0.8, alpha=0.8, beta=0.2) ≈ 15.4
    @test quantile(v, 0.8, alpha=0.8, beta=0.4) ≈ 14.12
    @test quantile(v, 0.8, alpha=0.8, beta=0.6) ≈ 12.84
    @test quantile(v, 0.8, alpha=0.8, beta=0.8) ≈ 11.56
    @test quantile(v, 0.8, alpha=0.8, beta=1.0) ≈ 10.28
    @test quantile(v, 0.8, alpha=1.0, beta=0.0) ≈ 17.0
    @test quantile(v, 0.8, alpha=1.0, beta=0.2) ≈ 15.72
    @test quantile(v, 0.8, alpha=1.0, beta=0.4) ≈ 14.44
    @test quantile(v, 0.8, alpha=1.0, beta=0.6) ≈ 13.16
    @test quantile(v, 0.8, alpha=1.0, beta=0.8) ≈ 11.88
    @test quantile(v, 0.8, alpha=1.0, beta=1.0) ≈ 10.6
    @test quantile(v, 1.0, alpha=0.0, beta=0.0) ≈ 21.0
    @test quantile(v, 1.0, alpha=1.0, beta=1.0) ≈ 21.0

    @testset "avoid some rounding" begin
        @test [quantile(1:10, i/9) for i in 0:9] == 1:10
        @test [quantile(1:14, i/13) for i in 0:13] == 1:14
    end

    # Statistics issue 204
    @testset "vector and abstract array methods should agree" begin
        @test quantile!(reshape([1.,2,3,4,5],5,1), [.25,.5,.75]; alpha=0, beta=1) ≈ [1.25, 2.5, 3.75]
    end
end

# StatsBase issue 164
let y = [0.40003674665581906, 0.4085630862624367, 0.41662034698690303, 0.41662034698690303, 0.42189053966652057, 0.42189053966652057, 0.42553514344518345, 0.43985732442991354]
    @test issorted(quantile(y, range(0.01, stop=0.99, length=17)))
end

@testset "issue #144: no overflow with quantile" begin
    @test quantile(Float16[-9000, 100], 1.0) ≈ 100
    @test quantile(Float16[-9000, 100], 0.999999999) ≈ 99.99999
    @test quantile(Float32[-1e9, 100], 1) ≈ 100
    @test quantile(Float32[-1e9, 100], 0.9999999999) ≈ 99.89999998
    @test quantile(Float64[-1e20, 100], 1) ≈ 100
    @test quantile(Float32[-1e15, -1e14, -1e13, -1e12, -1e11, -1e10, -1e9, 100], 1) ≈ 100
    @test quantile(Int8[-68, 60], 0.5) ≈ -4
    @test quantile(Int32[-1e9, 2e9], 1.0) ≈ 2.0e9
    @test quantile(Int64[-5e18, -2e18, 9e18], 1.0) ≈ 9.0e18

    # check that quantiles are increasing with a, b and p even in corner cases
    @test issorted(quantile([1.0, 1.0, 1.0+eps(), 1.0+eps()], range(0, 1, length=100)))
    @test issorted(quantile([1.0, 1.0+1eps(), 1.0+2eps(), 1.0+3eps()], range(0, 1, length=100)))
    @test issorted(quantile([1.0, 1.0+2eps(), 1.0+4eps(), 1.0+6eps()], range(0, 1, length=100)))
end

@testset "quantiles with Date and DateTime" begin
    # this is the historical behavior
    @test quantile([Date(2023, 09, 02)], .1) == Date(2023, 09, 02)
    @test quantile([Date(2023, 09, 02), Date(2023, 09, 02)], .1) == Date(2023, 09, 02)
    @test_throws InexactError quantile([Date(2023, 09, 02), Date(2023, 09, 03)], .1)

    @test quantile([DateTime(2023, 09, 02)], .1) == DateTime(2023, 09, 02)
    @test quantile([DateTime(2023, 09, 02), DateTime(2023, 09, 02)], .1) == DateTime(2023, 09, 02)
    @test_throws InexactError quantile([DateTime(2023, 09, 02), DateTime(2023, 09, 03)], .1)
end

@testset "quantile and median with functions (issue #141, PR #186)" begin
    xvec = [3, 1, 2, 4]
    for p in (0.2, 0.5, 0.8)
        @test quantile(√, xvec, p) ≈ quantile(.√xvec, p)
        @test quantile(x -> x^2, xvec, p) ≈ quantile(xvec.^2, p)
        @test median(√, xvec) ≈ median(.√xvec)
        @test median(x -> x^2, xvec) ≈ median(xvec.^2)
    end

    y = rand(4)
    @test all(quantile(√, y, (0.3, 0.4, 0.5)) .≈ quantile(.√y, (0.3, 0.4, 0.5)))
end

@testset "variance of complex arrays (#13309)" begin
    z = rand(ComplexF64, 10)
    @test var(z) ≈ invoke(var, Tuple{Any}, z) ≈ cov(z) ≈ var(z,dims=1)[1] ≈ sum(abs2, z .- mean(z))/9
    @test isa(var(z), Float64)
    @test isa(invoke(var, Tuple{Any}, z), Float64)
    @test isa(cov(z), Float64)
    @test isa(var(z,dims=1), Vector{Float64})
    @test varm(z, 0.0) ≈ invoke(varm, Tuple{Any,Float64}, z, 0.0) ≈ sum(abs2, z)/9
    @test isa(varm(z, 0.0), Float64)
    @test isa(invoke(varm, Tuple{Any,Float64}, z, 0.0), Float64)
    @test cor(z) === 1.0+0.0im
    v = varm([1.0+2.0im], 0; corrected = false)
    @test v ≈ 5
    @test isa(v, Float64)
end

@testset "cov and cor of complex arrays (issue #21093)" begin
    x = [2.7 - 3.3im, 0.9 + 5.4im, 0.1 + 0.2im, -1.7 - 5.8im, 1.1 + 1.9im]
    y = [-1.7 - 1.6im, -0.2 + 6.5im, 0.8 - 10.0im, 9.1 - 3.4im, 2.7 - 5.5im]
    @test cov(x, y) ≈ 4.8365 - 12.119im
    @test cov(y, x) ≈ 4.8365 + 12.119im
    @test cov(x, reshape(y, :, 1)) ≈ reshape([4.8365 - 12.119im], 1, 1)
    @test cov(reshape(x, :, 1), y) ≈ reshape([4.8365 - 12.119im], 1, 1)
    @test cov(reshape(x, :, 1), reshape(y, :, 1)) ≈ reshape([4.8365 - 12.119im], 1, 1)
    @test cov([x y]) ≈ [21.779 4.8365-12.119im;
                        4.8365+12.119im 54.548]
    @test cor(x, y) ≈ 0.14032104449218274 - 0.35160772008699703im
    @test cor(y, x) ≈ 0.14032104449218274 + 0.35160772008699703im
    @test cor(x, reshape(y, :, 1)) ≈ reshape([0.14032104449218274 - 0.35160772008699703im], 1, 1)
    @test cor(reshape(x, :, 1), y) ≈ reshape([0.14032104449218274 - 0.35160772008699703im], 1, 1)
    @test cor(reshape(x, :, 1), reshape(y, :, 1)) ≈ reshape([0.14032104449218274 - 0.35160772008699703im], 1, 1)
    @test cor([x y]) ≈ [1.0                                          0.14032104449218274-0.35160772008699703im
                        0.14032104449218274+0.35160772008699703im  1.0]
end

@testset "Issue #17153 and PR #17154" begin
    a = rand(10,10)
    b = copy(a)
    x = median(a, dims=1)
    @test b == a
    x = median(a, dims=2)
    @test b == a
    x = mean(a, dims=1)
    @test b == a
    x = mean(a, dims=2)
    @test b == a
    x = var(a, dims=1)
    @test b == a
    x = var(a, dims=2)
    @test b == a
    x = std(a, dims=1)
    @test b == a
    x = std(a, dims=2)
    @test b == a
end

# dimensional correctness
const BASE_TEST_PATH = joinpath(Sys.BINDIR, "..", "share", "julia", "test")
isdefined(Main, :Furlongs) || @eval Main include(joinpath($(BASE_TEST_PATH), "testhelpers", "Furlongs.jl"))
using .Main.Furlongs

Statistics.middle(x::Furlong{p}) where {p} = Furlong{p}(middle(x.val))
Statistics.middle(x::Furlong{p}, y::Furlong{p}) where {p} = Furlong{p}(middle(x.val, y.val))

@testset "Unitful elements" begin
    r = Furlong(1):Furlong(1):Furlong(2)
    a = Vector(r)
    @test sum(r) == sum(a) == Furlong(3)
    @test cumsum(r) == Furlong.([1,3])
    @test mean(r) == mean(a) == median(a) == median(r) == Furlong(1.5)
    @test var(r) == var(a) == Furlong{2}(0.5)
    @test std(r) == std(a) == Furlong{1}(sqrt(0.5))

    @test var(r; corrected=false) == var(a; corrected=false)

    m = Furlong(100)
    @test var(r; mean=m) == var(a; mean=m)
    @test var(r; mean=m, corrected=false) == var(a; mean=m, corrected=false)
    @test std(r; mean=m) == std(a; mean=m)
    @test std(r; mean=m, corrected=false) == std(a; mean=m, corrected=false)

    # Issue #21786
    A = [Furlong{1}(rand(-5:5)) for i in 1:2, j in 1:2]
    @test mean(mean(A, dims=1), dims=2)[1] === mean(A)
    @test var(A, dims=1)[1] === var(A[:, 1])
    @test std(A, dims=1)[1] === std(A[:, 1])
end

# Issue #22901
@testset "var and quantile of Any arrays" begin
    x = Any[1, 2, 4, 10]
    y = Any[1, 2, 4, 10//1]
    @test var(x) === 16.25
    @test var(y) === 16.25
    @test std(x) === sqrt(16.25)
    @test quantile(x, 0.5)  === 3.0
    @test quantile(x, 1//2) === 3//1
end

@testset "Promotion in covzm. Issue #8080" begin
    A = [1 -1 -1; -1 1 1; -1 1 -1; 1 -1 -1; 1 -1 1]
    @test Statistics.covzm(A) - mean(A, dims=1)'*mean(A, dims=1)*size(A, 1)/(size(A, 1) - 1) ≈ cov(A)
    A = [1//1 -1 -1; -1 1 1; -1 1 -1; 1 -1 -1; 1 -1 1]
    @test (A'A - size(A, 1)*mean(A, dims=1)'*mean(A, dims=1))/4 == cov(A)
end

@testset "Mean along dimension of empty array" begin
    a0  = zeros(0)
    a00 = zeros(0, 0)
    a01 = zeros(0, 1)
    a10 = zeros(1, 0)
    @test isequal(mean(a0, dims=1)      , fill(NaN, 1))
    @test isequal(mean(a00, dims=(1, 2)), fill(NaN, 1, 1))
    @test isequal(mean(a01, dims=1)     , fill(NaN, 1, 1))
    @test isequal(mean(a10, dims=2)     , fill(NaN, 1, 1))
end

@testset "cov/var/std of Vector{Vector}" begin
    x = [[2,4,6],[4,6,8]]
    @test var(x) ≈ vec(var([x[1] x[2]], dims=2))
    @test std(x) ≈ vec(std([x[1] x[2]], dims=2))
    @test cov(x) ≈ cov([x[1] x[2]], dims=2)
end

@testset "var of sparse array" begin
    se33 = SparseMatrixCSC{Float64}(I, 3, 3)
    sA = sprandn(3, 7, 0.5)
    pA = sparse(rand(3, 7))

    for arr in (se33, sA, pA)
        farr = Array(arr)
        @test var(arr) ≈ var(farr)
        @test var(arr, dims=1) ≈ var(farr, dims=1)
        @test var(arr, dims=2) ≈ var(farr, dims=2)
        @test var(arr, dims=(1, 2)) ≈ [var(farr)]
        @test isequal(var(arr, dims=3), var(farr, dims=3))
    end

    @testset "empty cases" begin
        @test var(sparse(Int[])) === NaN
        @test isequal(var(spzeros(0, 1), dims=1), var(Matrix{Int}(I, 0, 1), dims=1))
        @test isequal(var(spzeros(0, 1), dims=2), var(Matrix{Int}(I, 0, 1), dims=2))
        @test isequal(var(spzeros(0, 1), dims=(1, 2)), var(Matrix{Int}(I, 0, 1), dims=(1, 2)))
        @test isequal(var(spzeros(0, 1), dims=3), var(Matrix{Int}(I, 0, 1), dims=3))
    end
end

# Faster covariance function for sparse matrices
# Prevents densifying the input matrix when subtracting the mean
# Test against dense implementation
# PR https://github.com/JuliaLang/julia/pull/22735
# Part of this test needed to be hacked due to the treatment
# of Inf in sparse matrix algebra
# https://github.com/JuliaLang/julia/issues/22921
# The issue will be resolved in
# https://github.com/JuliaLang/julia/issues/22733
@testset "optimizing sparse $elty covariance" for elty in (Float64, Complex{Float64})
    n = 10
    p = 5
    np2 = div(n*p, 2)
    nzvals, x_sparse = guardseed(1) do
        if elty <: Real
            nzvals = randn(np2)
        else
            nzvals = complex.(randn(np2), randn(np2))
        end
        nzvals, sparse(rand(1:n, np2), rand(1:p, np2), nzvals, n, p)
    end
    x_dense  = convert(Matrix{elty}, x_sparse)
    @testset "Test with no Infs and NaNs, vardim=$vardim, corrected=$corrected" for vardim in (1, 2),
                                                                                 corrected in (true, false)
        @test cov(x_sparse, dims=vardim, corrected=corrected) ≈
              cov(x_dense , dims=vardim, corrected=corrected)
    end

    @testset "Test with $x11, vardim=$vardim, corrected=$corrected" for x11 in (NaN, Inf),
                                                                     vardim in (1, 2),
                                                                  corrected in (true, false)
        x_sparse[1,1] = x11
        x_dense[1 ,1] = x11

        cov_sparse = cov(x_sparse, dims=vardim, corrected=corrected)
        cov_dense  = cov(x_dense , dims=vardim, corrected=corrected)
        @test cov_sparse[2:end, 2:end] ≈ cov_dense[2:end, 2:end]
        @test isfinite.(cov_sparse) == isfinite.(cov_dense)
        @test isfinite.(cov_sparse) == isfinite.(cov_dense)
    end

    @testset "Test with NaN and Inf, vardim=$vardim, corrected=$corrected" for vardim in (1, 2),
                                                                            corrected in (true, false)
        x_sparse[1,1] = Inf
        x_dense[1 ,1] = Inf
        x_sparse[2,1] = NaN
        x_dense[2 ,1] = NaN

        cov_sparse = cov(x_sparse, dims=vardim, corrected=corrected)
        cov_dense  = cov(x_dense , dims=vardim, corrected=corrected)
        @test cov_sparse[(1 + vardim):end, (1 + vardim):end] ≈
              cov_dense[ (1 + vardim):end, (1 + vardim):end]
        @test isfinite.(cov_sparse) == isfinite.(cov_dense)
        @test isfinite.(cov_sparse) == isfinite.(cov_dense)
    end
end

@testset "covariance of a sparse matrix of integers or fractions" begin
    A = [1 0 5; 0 2 7; 0 0 3; 4 0 0]
    @testset "$T" for T in (Bool, Int8, UInt8, Int, UInt, BigInt, Rational{Int}, Rational{BigInt},
                            BigFloat, Complex{Int}, Complex{Rational{Int}})
        X = T == Bool ? A .!= 0 : T <: Complex ? T.(A .+ im .* reverse(A)) : T.(A)
        for dims in (1, 2), corrected in (true, false)
            C = cov(sparse(X); dims, corrected)
            D = cov(X; dims, corrected)
            @test eltype(C) == eltype(D)
            if T <: Union{Rational, Complex{<:Rational}}
                @test C == D
            else
                @test C ≈ D
            end
        end
    end
    @test cov(sparse(Int8[-9; 9;;])) == [162;;]
    @test cov(sparse([0//1; 1; 1; 0;;])) == [1//3;;]
end

@testset "var, std, cov and cor on empty inputs" begin
    @test isnan(var(Int[]))
    @test isnan(std(Int[]))
    @test isequal(cov(Int[]), -0.0)
    @test isequal(cor(Int[]), 1.0)

    @test_throws ArgumentError cov(Int[], Int[])
    @test_throws ArgumentError cor(Int[], Int[])

    mx = Matrix{Int}(undef, 0, 2)
    my = Matrix{Int}(undef, 0, 3)

    @test isequal(var(mx, dims=1), fill(NaN, 1, 2))
    @test isequal(std(mx, dims=1), fill(NaN, 1, 2))
    @test isequal(var(mx, dims=2), fill(NaN, 0, 1))
    @test isequal(std(mx, dims=2), fill(NaN, 0, 1))

    @test isequal(cov(mx, my), fill(-0.0, 2, 3))
    @test isequal(cor(mx, my), fill(NaN, 2, 3))
    @test isequal(cov(my, mx, dims=1), fill(-0.0, 3, 2))
    @test isequal(cor(my, mx, dims=1), fill(NaN, 3, 2))

    @test isequal(cov(mx, Int[]), fill(-0.0, 2, 1))
    @test isequal(cor(mx, Int[]), fill(NaN, 2, 1))
    @test isequal(cov(Int[], my), fill(-0.0, 1, 3))
    @test isequal(cor(Int[], my), fill(NaN, 1, 3))
end

@testset "variance with a reduction dimension" begin
    for v in (1:5, 0x00:0x10:0x10, 1.0:0.5:3.0)
        @test var(v; dims=1) ≈ [var(v)]
        @test std(v; dims=1) ≈ [std(v)]
        @test varm(v, [1.0]; dims=1) ≈ [varm(v, 1.0)]
        @test stdm(v, [1.0]; dims=1) ≈ [stdm(v, 1.0)]
    end
end

@testset "integer range variance without integer products" begin
    for r in (0x00:0x10:0x10, Int8(-1):Int8(126):Int8(127), 90000:-50000:-90000),
        corrected in (true, false)
        v = Float64.(collect(r))
        @test var(r; corrected) ≈ var(v; corrected)
        @test std(r; corrected) ≈ std(v; corrected)
        m = float(last(r))
        @test varm(r, m; corrected) ≈ varm(v, m; corrected)
        @test stdm(r, m; corrected) ≈ stdm(v, m; corrected)
    end
    if Int === Int64
        n = 10^10
        expected = n * (n + 1.0) / 12
        @test @inferred(var(1:n)) ≈ expected
        @test std(1:n) ≈ sqrt(expected)
        @test var(1:n; mean=mean(1:n)) ≈ expected
        @test var(1:n; mean=0.0, corrected=false) ≈ (n + 1.0) * (2n + 1.0) / 6
    end
    h = typemax(Int)
    @test var(h-1:h) == 0.5
    h64 = typemax(Int64)
    @test varm(h64-1:h64, Float64(h64)) == 5
    @test varm(typemax(UInt64)-1:typemax(UInt64), 2.0^64) == 5
end

@testset "integer ranges about a supplied integer mean" begin
    # Keep the rounding of the direct formula when its products fit.
    @test @inferred(varm(Int32(1):Int32(4097), Int64(0))) === 5.598551500244141e6
    r = Int64(32767):Int64(98302)
    @test varm(r, Int64(-32768)) === 1.0021448362666666e10
    @test varm(r, Int64(-32768); corrected=false) === 1.00212954475e10
    for corrected in (false, true)
        r = 0x00:0x10:0x10
        @test varm(r, 0; corrected) == 256 / (2 - corrected)
        @test stdm(r, 8; corrected) == sqrt(128 / (2 - corrected))
        n = Int64(10)^10
        expected = n * (n + 1.0) * (2n + 1.0) / (6 * (n - corrected))
        @test @inferred(var(1:n; mean=0, corrected)) ≈ expected
    end
    @test varm(StepRangeLen(1, 1, UInt(3)), 2) == 1
    # Subtract before rounding even when the endpoints straddle a large mean.
    h = typemax(UInt128)
    @test varm(h-2:h, h-1) == 1
    @test varm(h-1:h, -1) ≈ 2.0^257
end

@testset "correlation across different units" begin
    for (a, b) in ((1e100, 1e-100), (1f10, 1f-20), (Float16(128), Float16(1/128)))
        x, y = [a, -a, zero(a)], [zero(b), b, -b]
        @test cor(x, y) ≈ -0.5
        @test cor(y, x) ≈ -0.5
        @test cor(x, -y) ≈ 0.5
        @test cor(x, [b, b, -2b]) ≈ 0 atol=eps(typeof(b))
        z, w = complex(x), complex(y)
        for (u, v) in ((z, w), (w, z), (z, y), (x, w))
            c = cor(u, v)
            @test c isa Complex{typeof(b)}
            @test c ≈ -0.5
            @test c ≈ cor(reshape(u, :, 1), v)[1]
        end
        @test cor(z, im * w) ≈ 0.5im
        @test cor(im * z, w) ≈ -0.5im
        # the ratio of the sums of squares can also be subnormal
        s = sqrt(sqrt(floatmin(b)))
        @test cor(z / a / (s / 2), w / b * (s / 2)) ≈ -0.5
    end
    # deviations that aren't floating point
    @test cor([1//1, -1//1], [2.0^-514, -2.0^-514]) ≈ 1
    @test cor([1, -1], [2.0^-514, -2.0^-514]) ≈ 1
    # a good result keeps its last bit, and different precisions don't lose digits
    @test cor([1.0im, -1.0im], [2.0^-514, -2.0^-514]) === 0.0 + 1.0im
    @test cor([4, 3, 0, 4] * 2.0^-514, Float16[4, 0, 4, 4]) ≈ -0.08804509063256238
    @test cor([1, 3], [2, 1] * 1f-23) == -1
    # and a result that is right for the less precise vector stays as it is
    for (x, y) in ((Float32[4, 1, 3, 0, 0], [4, 4, 0, 1, 1] * 2.0^-514), (Float16[1, 2, 4], [1, 3, 3] * 2.0^-514))
        @test cor(x, y) === first(Statistics._corm(x, mean(x), y, mean(y)))
        @test cor(y, x) === first(Statistics._corm(y, mean(y), x, mean(x)))
    end
end

struct ShiftedVector{T} <: AbstractVector{T}
    data::Vector{T}
    shift::Int
end
Base.size(v::ShiftedVector) = size(v.data)
Base.axes(v::ShiftedVector) = (Base.IdentityUnitRange(axes(v.data, 1) .+ v.shift),)
Base.getindex(v::ShiftedVector, i::Int) = v.data[i - v.shift]
Base.setindex!(v::ShiftedVector, x, i::Int) = (v.data[i - v.shift] = x; v)

@testset "median! on offset axes" begin
    for shift in (-10, -3, -1, 0, 10, typemax(Int) - 10), n in (3, 4)
        data = collect(n:-1:1)
        @test median!(ShiftedVector(data, shift)) == (n + 1) / 2
    end
end

@testset "middle at the limits of precision" begin
    for T in (Float16, Float32, Float64)
        x = nextfloat(zero(T))
        @test @inferred(middle(x, x)) === x
        @test middle(-x, -x) === -x
        @test middle(x, 3x) === 2x
        @test median(T[x, x]) === x
        @test middle(floatmax(T), floatmax(T)) === floatmax(T)
        @test middle(-floatmax(T), floatmax(T)) === zero(T)
    end
    a = Int64(1) << 53
    @test middle(a + 1, -a) == 0.5
    @test middle(a+1, -Int128(a)) == 0.5
    @test middle(UInt64(a+1), -a) == 0.5
    @test middle(typemin(Int128), UInt128(1)<<127) == 0.0
    @test middle(typemax(Int), typemin(Int)) == -0.5
end

@testset "middle of 128-bit integers of two types" begin
    # The exact sum, rounded once
    vals(T) = unique(T[typemin(T), typemin(T)+1, 0, 1, 2, 3, 10, typemax(T)>>1,
                       typemax(T)-1, typemax(T), (T(1) << 54)+1, (T(1) << 54)+3])
    wide = (Int128, UInt128)
    for T in (Int64, UInt64, wide...), S in (Int64, UInt64, wide...)
        T === S || (T in wide || S in wide) || continue
        T === S && continue
        for x in vals(T), y in vals(S)
            @test middle(x, y) === Float64(big(x) + big(y))/2
        end
    end
    @test middle(typemax(UInt128), typemax(Int128)) === 0x1.8p127
    @test middle(typemin(Int128), typemin(Int64)) === -0x1p126
end

middle_allocated(args...) = (middle(args...); @allocated middle(args...))

@testset "middle doesn't allocate for $T" for T in (Bool, Base.BitInteger_types..., Float16, Float32, Float64)
    x = T(1)
    @test middle_allocated(x) == 0
    for S in (Bool, Base.BitInteger_types..., Float16, Float32, Float64)
        @test middle_allocated(x, S(1)) == 0
    end
    T === Bool || @test middle_allocated(T(1):T(3)) == 0
    @test middle_allocated(T[1, 0, 1]) == 0
end

@testset "middle when the integer sum overflows" begin
    for T in (Int64, UInt64, Int128, UInt128)
        x = typemax(T)
        # One Float64 spacing below the next power of two.
        step = T(eps(prevfloat(Float64(x))))
        for n in (1, 3), d in 1:3
            # Straddle two ties so rounding to even goes both ways.
            y = x - T(n)*step + T(d)
            ref = Float64(big(x) + big(y))/2
            @test @inferred(middle(x, y)) === ref
            T <: Signed && @test middle(-x, -y) === -ref
        end
        @test middle(typemin(T), typemin(T)) === Float64(typemin(T))
    end
end

@testset "middle of mixed 128-bit integers" begin
    # The sum is 2^128 + 2^75 + 1. The last bit breaks a rounding tie.
    h = UInt128(1) << 127
    step = Int128(1) << 74
    x, y = h + 3step + 1, Int128(h - step)
    @test middle(x, y) === nextfloat(2.0^127)
    @test middle(typemin(Int128), Int64(-1)) === -2.0^126
    cost(x, y) = @allocated middle(x, y)
    for (a, b) in ((Int128(10), Int64(20)), (UInt128(10), Int128(20)), (y, x))
        cost(a, b)
        @test cost(a, b) == 0
    end
end

# A range of integers whose variance is a fraction.
struct ExactRange <: AbstractUnitRange{Int}
    data::UnitRange{Int}
end
Base.first(r::ExactRange) = first(r.data)
Base.last(r::ExactRange) = last(r.data)
Statistics.varm(r::ExactRange, m; corrected::Bool=true) =
    sum(x -> abs2(x - rationalize(m)), r.data) // (length(r) - corrected)

@testset "integer ranges keep the answers that were right" begin
    # Around a mean of 2: for 1:3 the squares add up to 2.
    for T in (Int8, UInt8, Int32, Int64, UInt64, Int128)
        r = T(1):T(3)
        @test var(r) === varm(r, 2.0) === 1.0
        T <: Signed && @test varm(r, T(2)) === 1.0
        @test varm(r, 0.1f0) === abs2(T(1) - 0.1f0) * 3 / 2 + (T(1) - 0.1f0) * 3 + 1 * 3 * 5 / 6
    end
    @test varm(1:3, BigFloat(2)) isa BigFloat
    @test varm(1:1, 1//3; corrected=false) === 4//9
    @test varm(1:1, Float16(3); corrected=false) === Float16(4)
    @test isnan(varm(1:3, Inf))
    @test var(ExactRange(1:4)) === 5//3
    # Entries and means that no Float64 represents
    h = Int64(2)^54
    for m in ((h + 1)//1, big(h + 1), complex(h + 1), BigFloat(h + 1), h + 1)
        @test varm(h:h+2, m) == 1
    end
    @test setprecision(() -> varm(Int128(h):h+3, Int128(h)), BigFloat, 8) == 14/3
    @test var(h:h+2) === 1.0
    r = range(h + 1, length=16)
    about(r, m) = @allocated varm(r, m)
    about(r, mean(r))
    @test about(r, mean(r)) == 0
    # A Float64 mean next to entries that need more bits
    for T in (Int64, UInt64, Int128, UInt128)
        x = T(2)^60 + T(3)
        @test varm(x:x+T(2), 2.0^60) ≈ (9 + 16 + 25) / 2
        @test varm(typemax(T)-T(1):typemax(T), float(typemax(T))) == 5
    end
    @test varm(typemin(Int128):typemin(Int128)+1, -2.0^127) == 1
    @test varm(typemin(Int64):typemax(Int64), 0.0) ≈ 2.0^126 / 3
    @test varm(1:Int64(10)^10, 0.5) ≈ (Int64(10)^10 + 0.5)^2 / 3
    @test_throws ArgumentError varm(1:1, missing)
end

@testset "correlation keeps small and mixed precision" begin
    for T in (Float16, Float32, Float64)
        k = sqrt(nextfloat(zero(T)))
        x, y = T[k, -k, 0, 0], T[k, 0, k, -2k]
        @test cor(x, y) ≈ inv(sqrt(T(12)))
        @test cor(y, x) ≈ inv(sqrt(T(12)))
        for n in 3:12
            @test cor(T.(1:n), Float64.(1:n)) ≈ 1
            @test cor(Float64.(1:n), T.(1:n)) ≈ 1
        end
    end
    @test cor(Float16.(1:4), Float64.(1:4)) == 1
    @test isnan(cor([1e160, -1e160, 0], [0, 1, -1]))
    @test cor(Float32[1f-15, -1f-15, 0], [0, 1e150, -1e150]) ≈ -0.5
end

# Numbers with the methods that `cor` has always needed, and without `eps`
struct BareFloat <: AbstractFloat
    v::Float64
end
Base.:+(a::BareFloat, b::BareFloat) = BareFloat(a.v + b.v)
Base.:-(a::BareFloat, b::BareFloat) = BareFloat(a.v - b.v)
Base.:*(a::BareFloat, b::BareFloat) = BareFloat(a.v * b.v)
Base.:/(a::BareFloat, b::Integer) = BareFloat(a.v / b)
Base.:/(a::BareFloat, b::Float64) = a.v / b
Base.abs2(a::BareFloat) = a.v * a.v
Base.one(::Type{BareFloat}) = BareFloat(1.0)
Base.zero(::Type{BareFloat}) = BareFloat(0.0)
Base.promote_rule(::Type{BareFloat}, ::Type{Float64}) = Float64
Base.Float64(a::BareFloat) = a.v

# Not a real number, and without `abs`
struct BareGaussian <: Number
    re::Float64
    im::Float64
end
Base.:+(a::BareGaussian, b::BareGaussian) = BareGaussian(a.re + b.re, a.im + b.im)
Base.:-(a::BareGaussian, b::BareGaussian) = BareGaussian(a.re - b.re, a.im - b.im)
Base.:*(a::BareGaussian, b::BareGaussian) =
    BareGaussian(a.re * b.re - a.im * b.im, a.re * b.im + a.im * b.re)
Base.:/(a::BareGaussian, b::Real) = BareGaussian(a.re / b, a.im / b)
Base.adjoint(a::BareGaussian) = BareGaussian(a.re, -a.im)
Base.abs2(a::BareGaussian) = a.re^2 + a.im^2
Base.convert(::Type{BareGaussian}, x::Real) = BareGaussian(x, 0)

struct BareCount <: Integer
    n::Int
end
BareCount(a::BareCount) = a
Base.Int(a::BareCount) = a.n
Base.Int64(a::BareCount) = a.n
Base.Float64(a::BareCount) = Float64(a.n)
Base.promote_rule(::Type{BareCount}, ::Type{Int}) = Int
Base.promote_rule(::Type{BareCount}, ::Type{Float64}) = Float64
Base.:+(a::BareCount, b::BareCount) = BareCount(a.n + b.n)
Base.:-(a::BareCount, b::BareCount) = BareCount(a.n - b.n)
Base.:*(a::BareCount, b::BareCount) = BareCount(a.n * b.n)
Base.:<(a::BareCount, b::BareCount) = a.n < b.n
Base.:<=(a::BareCount, b::BareCount) = a.n <= b.n

@testset "types with few methods" begin
    x, y = [1e150, -1e150, 0.0], [0.0, 1e-5, -1e-5]
    for (a, b) in ((BareFloat.(x), y), (y, BareFloat.(x)), (x, BareFloat.(y)))
        @test cor(a, b) isa Float64
        @test cor(a, b) ≈ -0.5 atol=1e-14
        @test Statistics.corm(a, mean(a), b, mean(b)) ≈ -0.5 atol=1e-14
    end
    @test cor(BareFloat.([1e160, -1e160, 0.0]./1e10), y ./ 1e10) ≈ -0.5 atol=1e-14
    z, w = ComplexF64[1+2im, im, -1+im], ComplexF64[2, 1-im, 3im]
    bare(v) = map(c -> BareGaussian(c.re, c.im), v)
    r, s = cor(bare(z .* 1e150), bare(w .* 1e-10)), cor(z, w)
    @test r isa BareGaussian
    @test Complex(r.re, r.im) ≈ s atol=1e-14

    v = StepRangeLen{Int,Int,Int,BareCount}(1, 2, BareCount(5), BareCount(1))
    @test length(v) isa BareCount
    @test var(v) == 10.0
    @test std(v) == sqrt(10.0)
    @test Statistics.varm(v, 4.5) == 10.3125
end

struct QuantileAlpha <: Real
    v::Float32
end
Base.one(::Type{QuantileAlpha}) = QuantileAlpha(1.0f0)
Base.one(::QuantileAlpha) = QuantileAlpha(1.0f0)
Base.isnan(a::QuantileAlpha) = isnan(a.v)
Base.:-(a::QuantileAlpha, b::QuantileAlpha) = QuantileAlpha(a.v - b.v)
Base.:+(a::QuantileAlpha, b::Float32) = a.v + b
Base.:*(a::Float32, b::QuantileAlpha) = a * b.v
Base.:<=(a::Int, b::QuantileAlpha) = a <= b.v
Base.:<=(a::QuantileAlpha, b::Int) = a.v <= b

@testset "quantile with a narrow p and parameters of another type" begin
    # Only operations of QuantileAlpha with a Float32 are defined
    h = QuantileAlpha(0.5f0)
    @test quantile(Float32[1, 2, 3], 0.5f0; alpha=h, beta=h) == 2
    @test quantile(Float32[1, 2, 3], [0.0f0, 0.5f0, 1.0f0]; alpha=h, beta=h) == [1, 2, 3]
end

struct QuantileFewMethods <: Real
    v::Float64
end
Base.one(::QuantileFewMethods) = 1
Base.isnan(a::QuantileFewMethods) = isnan(a.v)
Base.:-(a::Int, b::QuantileFewMethods) = a - b.v
Base.:-(a::Float64, b::QuantileFewMethods) = a - b.v
Base.:+(a::QuantileFewMethods, b::Real) = a.v + b
Base.:<=(a::Int, b::QuantileFewMethods) = a <= b.v
Base.:<=(a::QuantileFewMethods, b::Int) = a.v <= b

@testset "quantile with a fraction and parameters without isone" begin
    # Comparing QuantileFewMethods with == is an error
    for v in (0.0, 0.5, 1.0)
        a = QuantileFewMethods(v)
        @test quantile([1, 2, 3, 4, 5], 1//2; alpha=a, beta=a) === 3//1
    end
    a = QuantileFewMethods(1.0)
    @test quantile([1.0, 2.0, 4.0], 1//4; alpha=a, beta=1.0) === 1.5
    @test quantile([1, 2, 3, 4, 5], [1//4, 1//2]; alpha=1, beta=a) == [2, 3]
end

@testset "quantile with a fraction rounds once" begin
    # A product with a whole number is a fraction and is divided in the same way
    @test quantile(Real[1, 2.5, 7//2], 2//7; alpha=QuantileFewMethods(0.0)) === reinterpret(Float64, 0x3ff36db6db6db6db)
    # Parameters of another type keep the formula of 1.14.0-rc2
    for v in ([1.0, 1.1, 3.3, 7.7], Any[1.0, 2.5, 4.0]), k in 0:7
        h, p = QuantileFewMethods(0.0), k//7
        rank = length(v)*p + Rational(Float64(k)/7)
        j = clamp(trunc(Int, rank), 1, length(v) - 1)
        w = clamp(rank - j, 0, 1)
        x, y = (Float64(z) for z in (1 - w, w))
        @test quantile(v, p; alpha=h, beta=h) === x*v[j] + y*v[j+1]
    end
    @test quantile([1.0, 2.0, 4.0], 48//49) === Float64(192//49)
    @test quantile([1.0, 2.0, 4.0], [1//3, 48//49]) == [Float64(5//3), Float64(192//49)]
    for v in ([1.0, 1.1, 3.3, 7.7], Float32[0.1, 0.7, 3.3], [-1e300, 1.0, 1e300]), d in (3, 7, 49, 127), k in 0:d,
            (a, b) in ((1.0, 1.0), (1//3, 1//3), (0.4, 0.4), (0, 1))
        p, l, r = big(k)//d, Rational{BigInt}(a), Rational{BigInt}(b)
        rank = length(v)*p + l + p*(1 - l - r)
        j = clamp(floor(Int, rank), 1, length(v) - 1)
        x, y = Rational{BigInt}.((v[j], v[j+1]))
        w = clamp(rank - j, 0, 1)
        q = quantile(v, k//d; alpha=a, beta=b)
        @test q == oftype(q, (1 - w)*x + w*y)
    end
end

@testset "quantile keeps answers that were right" begin
    @test quantile(logrange(1, 4, 3), 1//3) === 1.6666666666666667
    @test quantile([1.0, 2.0, 4.0], 1//3) === 1.6666666666666667
    # Exact, and where the rank can't be computed from a rounded offset
    @test quantile([1, 2, 4], 1//3) === 5//3
    @test quantile([1.0, 2.0, 4.0], 1//10007) ≈ 1 + 2/10007
    @test quantile([1e300, 0.0, 1.0, 2.0], 1//3) === 1.0
    # The answer has the common type, also where an infinity has no weight
    @test quantile(Real[-Inf32, 1.0], 0.0) === -Inf
    @test quantile(Real[1f0, Inf], 0.0) === 1.0
    # Neighbors of different types
    @test quantile(Any[UInt64(2)^63, 0.25f0, -2^60, Float16(0.75)], big(2)//3) == 0.75
    @test quantile(Real[-3, 1, Float16(1), 2.0, 5, 7], 2//5) == 1
    @test quantile(Any[7, 1.0, UInt(3)], 5//6) == 17//3
    # Float32 and Float16 probabilities round an answer once
    for v in ([3, 7, 8, 20], [0.1, 0.7, 0.9]), T in (Float16, Float32), k in 0:16
        p = T(k/16)
        h = (length(v) - 1) * Rational{BigInt}(p)
        i = min(floor(Int, h), length(v) - 2)
        exact = (1 - (h - i)) * big(v[i+1]) + (h - i) * big(v[i+2])
        S = promote_type(T, eltype(v))
        @test quantile(v, p) ≈ S(exact) atol=eps(S(exact)) rtol=0
        @test quantile(v, p) isa S
    end
end

@testset "quantile where a rank or a weight overflows a machine integer" begin
    @test quantile([1.0, 2.0, 3.0, 4.0], (2^61 + 1)//2^62) === 2.5
    for k in (60, 61, 62), n in (1, 2, 4, 8), d in (-1, 0, 1)
        p = (2^(k-1) + d)//2^k
        @test quantile(collect(1.0:n), p) === Float64(1 + (n - 1)*big(p))
    end
    # The products with the exact weights overflow, those with the rounded ones do not
    @test quantile([3, 5], (2^61 - 1)//2^62) ≈ 4.0 # by rounded weights
    @test quantile(Real[2^62//3, Inf], 1//3) === Inf
    @test quantile(1.0:300, UInt8(1)//UInt8(255)) === Float64(1 + 299//255)
    # Only the check of a rounded answer multiplies the whole number or the fraction
    @test quantile([1//2^62], 0.5f0) === 2f0^-62
    @test quantile([1//2^62], Float16(0.5)) === Float16(0)
    @test quantile(Real[typemax(Int64), 2.0^63], 1//4) === 2.0^63
end

@testset "quantile with irrational observations or parameters" begin
    @test quantile(Real[3.0, π], 1//2) === (3 + π)/2
    @test quantile(Real[π, 4.0], 0//1) === quantile(Real[3.0, π], 1//1) === Float64(π)
    for c in (MathConstants.eulergamma, MathConstants.catalan)
        @test quantile([1.0, 2.0, 4.0], 1//2; alpha=c) ≈ quantile([1.0, 2.0, 4.0], 0.5; alpha=Float64(c))
    end
end

@testset "element type of an empty selection of quantiles" begin
    for p in (Int[], Bool[], Float32[], 0.5:0.1:0.4, Rational{Int}[], zeros(Int, 0, 3))
        for v in ([1, missing], [1.0, missing], [1f0, missing])
            T = typeof(quantile(collect(skipmissing(v)), oneunit(eltype(p))))
            @test eltype(quantile(v, p)) == Union{Missing,T}
            @test eltype(quantile(collect(skipmissing(v)), p)) == T
            @test size(quantile(v, p)) == size(p)
        end
    end
    @test quantile((1, missing), zeros(Int, 0, 3)) isa Matrix{Union{Missing,Int}}
end

@testset "mean converts a rational as arithmetic does" begin
    q, r = 18014398509481979//27021597764222977, 40923441//64000220
    @test mean(Real[q, 0.5f0, r]) === 0.60203105f0
    @test mean(Real[0.5, q]) === (0.5 + q)/2
end

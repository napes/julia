# This file is a part of Julia. License is MIT: https://julialang.org/license

using Base.Iterators
using Random
using Base: IdentityUnitRange
using Dates: Date, Day

isdefined(Main, :OffsetArrays) || @eval Main include("testhelpers/OffsetArrays.jl")
using .Main.OffsetArrays

@test (@inferred Base.IteratorSize(Any)) isa Base.SizeUnknown

# zip and filter iterators
# issue #4718
@test collect(Iterators.filter(x->x[1], zip([true, false, true, false],"abcd"))) == [(true,'a'),(true,'c')]

# issue #45085
@test_throws ArgumentError Iterators.reverse(zip("abc", "abcd"))
@test_throws ArgumentError Iterators.reverse(zip("abc", Iterators.cycle("ab")))

let z = zip(1:2)
    @test (@inferred size(z)) == (2,)
    @test collect(z) == [(1,), (2,)]
    # Issue #13979
    @test (@inferred eltype(z)) == Tuple{Int}
end

for z in (zip(1:2, 3:4), zip(1:2, 3:5))
    @test collect(z) == [(1,3), (2,4)]
    @test (@inferred eltype(z)) == Tuple{Int,Int}
    @test (@inferred size(z)) == (2,)
    @test (@inferred axes(z)) == (Base.OneTo(2),)
    @test (@inferred length(z)) == 2
end

let z = zip(1:2, Iterators.countfrom(3))
    @test collect(z) == [(1,3), (2,4)]
    @test (@inferred eltype(z)) == Tuple{Int,Int}
    @test_throws MethodError size(z) # by convention, the zip of a finite and
                         # an infinite iterator has only `length`
    @test_throws MethodError axes(z)
    @test (@inferred length(z)) == 2
end

let z = zip([i*j for i in 1:3, j in -1:2:1], 1:6)
    @test collect(z) == [(-1, 1)
                         (-2, 2)
                         (-3, 3)
                         (1, 4)
                         (2, 5)
                         (3, 6) ]
    @test (@inferred eltype(z)) == Tuple{Int,Int}
    @test_throws DimensionMismatch size(z)
    @test_throws DimensionMismatch axes(z)
    @test (@inferred length(z)) == 6
end

let z = zip([i*j for i in 1:3, j in -1:2:1], [i*j for i in 1:3, j in -1:2:1])
    @test collect(z) == [(-1, -1) (1, 1)
                        (-2, -2) (2, 2)
                        (-3, -3) (3, 3)]
    @test (@inferred eltype(z)) == Tuple{Int,Int}
    @test (@inferred size(z)) == (3, 2)
    @test (@inferred axes(z)) == (Base.OneTo(3), Base.OneTo(2))
    @test (@inferred length(z)) == 6
end

let z = zip(1:2, 3:4, 5:6)
    @test (@inferred size(z)) == (2,)
    @test collect(z) == [(1,3,5), (2,4,6)]
    @test (@inferred eltype(z)) == Tuple{Int,Int,Int}
end

@test (@inferred eltype(Iterators.filter(isodd, 1:5))) == Int

# typed `collect`
@test collect(Float64, Iterators.filter(isodd, [1,2,3,4]))[1] === 1.0

# check direct EachLine constructor
let b = IOBuffer("foo\n")
    @test collect(Base.EachLine(b)) == ["foo"]
    seek(b, 0)
    @test collect(Base.EachLine(b, keep=true)) == ["foo\n"]
    seek(b, 0)
    @test collect(Base.EachLine(b, ondone=()->0)) == ["foo"]
    seek(b, 0)
    @test collect(Base.EachLine(b, keep=true, ondone=()->0)) == ["foo\n"]
end

# enumerate (issue #6284)
let b = IOBuffer("1\n2\n3\n"), a = []
    for (i,x) in enumerate(eachline(b))
        push!(a, (i,x))
    end
    @test a == [(1,"1"),(2,"2"),(3,"3")]
end

# zip eachline (issue #7369)
let zeb = IOBuffer("1\n2\n3\n4\n5\n"),
    letters = ['a', 'b', 'c', 'd', 'e'],
    res     = []
    for (number, letter) in zip(eachline(zeb), letters)
        push!(res, (parse(Int,strip(number)), letter))
    end
    @test res == [(1, 'a'), (2, 'b'), (3, 'c'), (4, 'd'), (5, 'e')]
end

@test (@inferred length(zip(cycle(1:3), 1:7))) == 7
@test (@inferred length(zip(cycle(1:3), 1:7, cycle(1:3)))) == 7
@test (@inferred length(zip(1:3,product(1:7,cycle(1:3))))) == 3
@test (@inferred length(zip(1:3,product(1:7,cycle(1:3)),8))) == 1
@test_throws ArgumentError length(zip()) # length of zip of empty tuple

# map
# ----
@testset "Iterators.map" begin
    @test collect(Iterators.map(string, 1:3)::Base.Generator) == map(string, 1:3)
    @test collect(Iterators.map(tuple, 1:3, 4:6)::Base.Generator) == map(tuple, 1:3, 4:6)
end

# rest
# ----
let s = "hello"
    _, st = iterate(s)
    c = collect(rest(s, st))
    @test c == ['e','l','l','o']
    @test c isa Vector{Char}
    @test rest(s, st) == rest(rest(s,4),st)
end

@test_throws MethodError collect(rest(countfrom(1), 5))

# countfrom
# ---------
let i = 0, k = 1, l = 0
    for j = countfrom(0, 2)
        @test j == i*2
        i += 1
        i <= 10 || break
    end
    for j = countfrom()
        @test j == k
        k += 1
        k <= 10 || break
    end
    # test that `start` promotes to `typeof(start+step)`
    for j = countfrom(Int[0, 0], Float64[1.0, 2.0])
        @test j isa Vector{Float64}
        @test j == l*[1, 2]
        l += 1
        l <= 10 || break
    end
    # test with `start` and `step` having different types
    @test collect(take(countfrom(Date(2020,12,25), Day(1)), 12)) == range(Date(2020,12,25), step=Day(1), length=12)
    # the sum of two `Bool`s is an `Int`
    @test collect(take(countfrom(true), 3))::Vector{Int} == 1:3
    @test collect(take(countfrom(false, true), 3))::Vector{Int} == 0:2
    @test collect(take(countfrom(true, false), 2))::Vector{Int} == [1, 1]
    @test all(x -> x isa eltype(countfrom(false)), take(countfrom(false), 3))
end

# take
# ----
let t = take(0:2:8, 10), i = 0
    @test length(collect(t)) == 5 == @inferred length(t)

    for j = t
        @test j == i*2
        i += 1
    end
    @test i == 5
end

let i = 0
    for j = take(0:2:100, 10)
        @test j == i*2
        i += 1
    end
    @test i == 10
end

@test @inferred isempty(take(0:2:8, 0))
@test_throws ArgumentError take(0:2:8, -1)
@test (@inferred length(take(1:3,typemax(Int)))) == 3
@test (@inferred length(take(countfrom(1),3))) == 3
@test (@inferred length(take(1:6,3))) == 3
for T in (Int, UInt, Int128, UInt128)
    a, b = typemin(T), typemax(T)
    for r in (a:b, b:-1:a, a:one(T):b, a:one(T):b-one(T))
        @test length(take(r, 0)) == 0
        @test length(take(r, typemax(Int))) == typemax(Int)
        @test collect(take(r, 2)) == [first(r), r[2]]
    end
end

# drop
# ----
let i = 0
    for j = drop(0:2:10, 2)
        @test j == (i+2)*2
        i += 1
    end
    @test i == 4
end

@test @inferred isempty(drop(0:2:10, 100))
@test @inferred isempty(collect(drop(0:2:10, 100)))
@test_throws ArgumentError drop(0:2:8, -1)
@test (@inferred length(drop(1:3,typemax(Int)))) == 0
@test (@inferred length(drop(UInt(1):2, 3))) == 0
@test (@inferred length(drop(StepRangeLen(1, 1, UInt(2)), 3))) == 0
@test (@inferred Base.IteratorSize(drop(countfrom(1),3))) == Base.IsInfinite()
@test_throws MethodError length(drop(countfrom(1), 3))
@test (@inferred Base.IteratorSize(Iterators.drop(Iterators.filter(i -> i>0, 1:10), 2))) == Base.SizeUnknown()

let x = Iterators.drop(Iterators.Stateful("abc"), 2)
    @test !Base.isdone(x, nothing)
    iterate(x)
    @test Base.isdone(x, nothing)
end

# double take
# and take/drop canonicalization
# -----------
for xs in Any["abc", [1, 2, 3]]
    @test take(take(xs, 2), 3) === take(xs, 2)
    @test take(take(xs, 4), 2) === take(xs, 2)
    @test drop(drop(xs, 1), 1) === drop(xs, 2)
    @test take(drop(xs, 1), 1) === drop(take(xs, 2), 1)
    @test take(drop(xs, 3), 0) === drop(take(xs, 2), 3)
    @test @inferred isempty(drop(drop(xs, 2), 2))
    @test drop(take(drop(xs, 1), 2), 1) === take(drop(xs, 2), 1)
    @test take(drop(take(xs, 3), 1), 1) === take(drop(xs, 1), 1)
    @test_throws ArgumentError drop(drop(xs, 2), -1)
    @test_throws ArgumentError drop(take(drop(xs, 2), 1), -1)
    @test drop(drop(xs, 1), typemax(Int)) === drop(xs, typemax(Int))
    @test drop(drop(xs, typemax(Int)), 1) === drop(xs, typemax(Int))
    @test (@inferred drop(drop(xs, 1), 1)) === drop(xs, 2)
    @test drop(take(drop(xs, 1), 2), typemax(Int)) === take(drop(xs, typemax(Int)), 0)
end

let n = big(typemax(Int)) + 1
    @test length(drop(drop(1:n, typemax(Int)), 1)) == 0
end

# takewhile
# --------
@testset begin
    @test collect(takewhile(<(4),1:10)) == [1,2,3]
    @test collect(takewhile(<(4),Iterators.countfrom(1))) == [1,2,3]
    @test collect(takewhile(<(4),5:10)) == []
    @test collect(takewhile(Returns(true),5:10)) == 5:10
    @test collect(takewhile(isodd,[1,1,2,3])) == [1,1]
    @test collect(takewhile(<(2), takewhile(<(3), [1,1,2,3]))) == [1,1]
    @test (@inferred Base.IteratorEltype(typeof(takewhile(<(4),Iterators.map(identity, 1:10))))) isa Base.EltypeUnknown
end

# dropwhile
# --------
@testset begin
    @test collect(dropwhile(<(4), 1:10)) == 4:10
    @test collect(dropwhile(<(4), 1:10)) isa Vector{Int}
    @test @inferred isempty(dropwhile(<(4), []))
    @test collect(dropwhile(Returns(false),1:3)) == 1:3
    @test @inferred isempty(dropwhile(Returns(true), 1:3))
    @test collect(dropwhile(isodd,[1,1,2,3])) == [2,3]
    @test collect(dropwhile(iseven,dropwhile(isodd,[1,1,2,3]))) == [3]
    @test (@inferred Base.IteratorEltype(typeof(dropwhile(<(4),Iterators.map(identity, 1:10))))) isa Base.EltypeUnknown
end

# findeach
# ----------------
@testset "Iterators.findeach" begin
    let findeach = Iterators.findeach
        f = findeach(isnumeric, "abc257wf")
        @test !(f isa AbstractArray) # it's lazy
        @test collect(f) == [4,5,6]

        f = findeach(isodd, Dict(1 => 2, 2 => 4, 3 => 6))
        @test isempty(f)
        @test isnothing(iterate(f)) # test isempty works correctly

        f = findeach(isodd, Dict(1 => 2, 2 => 3, 3 => 4))
        @test only(f) == 2

        @test collect(findeach([true,false,true])) == [1,3]
    end
end

# provisional, crutcher/verne#1584
@testset "an iterator that can't go backwards says so at the first step" begin
    r = Iterators.reverse(Set([1]))
    @test_throws MethodError iterate(r)
    @test_throws MethodError first(r)
end

# cycle
# -----
let i = 0
    for j = cycle(0:3)
        @test j == i % 4
        i += 1
        i <= 10 || break
    end
    @test Base.isdone(cycle(0:3)) === Base.isdone(0:3) === missing
    @test !Base.isdone(cycle(0:3), 1)
end

# provisional, crutcher/verne#4462: Julia 1.13 and 1.14.0-rc2 say `false`, which is a guess here
struct ReadOnceOrAgain; n::Int; end
Base.iterate(x::ReadOnceOrAgain, i=1) = i > x.n ? nothing : (i, i + 1)
@testset "whether a cycle is done after its input was read" begin
    state(c, k) = foldl((s, _) -> iterate(c, s)[2], 2:k; init=iterate(c)[2])
    @test Base.isdone(cycle(ReadOnceOrAgain(2)), state(cycle(ReadOnceOrAgain(2)), 2)) === missing
    @test Base.isdone(cycle([1, 2]), state(cycle([1, 2]), 2)) === false
    once = cycle(Iterators.Stateful(4:4))
    @test Base.isdone(once, state(once, 1)) === true
    @test collect(zip(1:3, cycle(Iterators.Stateful(4:4)))) == [(1, 4)]
end

@testset "bounded consumers of cycles with oversized inputs" begin
    whole = typemin(Int):typemax(Int)
    many = cycle((1, 2), typemax(Int))
    dropped = drop(many, 1)
    # Only ask the size. Walking this many skipped elements is infeasible.
    @test @inferred(length(take(cycle(drop(many, typemax(Int))), 1))) == 1
    @test @inferred(length(zip(1:2, cycle(drop(flatten(whole), typemax(Int)))))) == 2
    @test_throws OverflowError length(many)
    for xs in (flatten(whole), flatten(zip(whole, whole)), many, take(whole, 1),
               Iterators.accumulate(+, whole), drop(whole, 1), drop(-1:typemax(Int), 1),
               flatten(1:0), flatten([(), ()]), cycle((), 2), cycle((1, 2), 0),
               cycle(Int[], 2), take(whole, 0), drop(1:2, 2), cycle(Int[]),
               cycle(dropped, 3), flatten(Iterators.map(x -> (x,), dropped)), cycle(dropped),
               dropped, drop(flatten(whole), 1), drop(flatten(zip(whole, whole)), 3),
               drop(enumerate(many), 2), drop(Iterators.map(identity, many), 1),
               drop(Iterators.accumulate(+, many), 3), drop(zip(many, 1:2), 2),
               drop(cycle((1, 2), 3), 5), drop(cycle((1, 2), 3), 6),
               drop(flatten([(), ()]), 1), drop(flatten(()), 1),
               drop(product(whole, 1:3), 1), drop(flatten(product(whole, 1:3)), 3),
               drop(CartesianIndices((whole,)), 1), drop(CartesianIndices((1:typemax(Int), 1:3)), 3),
               drop(CartesianIndices((1:2, 1:3)), 6),
               drop(product(1:typemax(Int), 1:2), 3), drop(product(1:2, 1:3), 6),
               drop(zip(cycle(Set{Int}()), 1:3), 1))
        for n in (0, 1, 3)
            c = cycle(xs)
            want = Any[]
            for x in take(c, n)
                push!(want, x)
            end
            @test length(take(c, n)) == length(want)
            @test collect(take(c, n)) == want
            @test length(zip(c, 1:n)) == length(want)
            @test collect(zip(c, 1:n)) == collect(zip(want, 1:n))
            @test collect(zip(1:n, c)) == collect(zip(1:n, want))
        end
    end
end

@testset "cycle(iter, n)"  begin
    whole = typemin(Int):typemax(Int)
    for xs in (whole, Iterators.map(identity, whole), product(whole), CartesianIndices((whole,)),
               product(1:typemax(Int), 1:2), enumerate(whole), zip(whole, 1:2))
        expected = [first(xs), iterate(xs, iterate(xs)[2])[1]]
        @test collect(take(cycle(xs), 2)) == expected
        @test collect(zip(1:2, cycle(xs))) == collect(zip(1:2, expected))
    end
    for xs in (Int[], 1:0, ())
        @test isempty(collect(take(cycle(xs), 2)))
        @test isempty(collect(zip(1:3, cycle(xs))))
    end
    @test collect(take(cycle(Iterators.Stateful(1:2)), 4)) == [1, 2]
    @test collect(cycle(0:3, 2)) == [0, 1, 2, 3, 0, 1, 2, 3]
    @test collect(cycle(Iterators.filter(iseven, 1:4), 2)) == [2, 4, 2, 4]
    @test collect(take(cycle(countfrom(11), 3), 4)) == 11:14

    @test (@inferred isempty(cycle(1:0))) == (@inferred isempty(cycle(1:0, 3))) == true
    @test @inferred isempty(cycle(1:5, 0))
    @test @inferred isempty(cycle(Iterators.filter(iseven, 1:4), 0))

    @test (@inferred eltype(cycle(0:3, 2))) === Int
    @test (@inferred Base.IteratorEltype(cycle(0:3, 2))) == Base.HasEltype()

    Base.haslength(cycle(0:3, 2)) == false  # but not sure we should test these
    (@inferred Base.IteratorSize(cycle(0:3, 2))) == Base.SizeUnknown()
end

# repeated
# --------
let i = 0
    for j = repeated(1, 10)
        @test j == 1
        i += 1
    end
    @test i == 10
end
let i = 0
    for j = repeated(1)
        @test j == 1
        i += 1
        i <= 10 || break
    end
end
@test (@inferred eltype(repeated(0)))    == Int
@test (@inferred eltype(repeated(0, 5))) == Int
@test (@inferred Base.IteratorSize(repeated(0)))      == Base.IsInfinite()
@test (@inferred Base.IteratorSize(repeated(0, 5)))   == Base.HasLength()
@test (@inferred Base.IteratorEltype(repeated(0)))    == Base.HasEltype()
@test (@inferred Base.IteratorEltype(repeated(0, 5))) == Base.HasEltype()
@test (@inferred Base.IteratorSize(zip(repeated(0), repeated(0)))) == Base.IsInfinite()

# product
# -------

# empty?
for itr in [product(1:0),
            product(1:2, 1:0),
            product(1:0, 1:2),
            product(1:0, 1:1, 1:2),
            product(1:1, 1:0, 1:2),
            product(1:1, 1:2 ,1:0)]
    @test @inferred isempty(itr)
    @test @inferred isempty(collect(itr))
end

# collect a product - first iterators runs faster
@test collect(product(1:2))           == [(i,)      for i=1:2]
@test collect(product(1:2, 3:4))      == [(i, j)    for i=1:2, j=3:4]
@test collect(product(1:2, 3:4, 5:6)) == [(i, j, k) for i=1:2, j=3:4, k=5:6]

# iteration order
let expected = [(1,3,5), (2,3,5), (1,4,5), (2,4,5), (1,3,6), (2,3,6), (1,4,6), (2,4,6)]
    actual = product(1:2, 3:4, 5:6)
    for (exp, act) in zip(expected, actual)
        @test exp == act
    end
end

# collect multidimensional array
let (a, b) = (1:3, [4 6;
                    5 7])
    p = product(a, b)
    @test (@inferred size(p))    == (3, 2, 2)
    @test (@inferred length(p))  == 12
    @test (@inferred ndims(p))   == 3
    @test (@inferred eltype(p))  == NTuple{2, Int}
    cp = collect(p)
    for i = 1:3
        @test cp[i, :, :] == [(i, 4) (i, 6);
                              (i, 5) (i, 7)]
    end
end

# collect stateful iterator
let itr
    itr = Iterators.Stateful(Iterators.map(identity, 1:5))
    @test collect(itr) == 1:5
    @test collect(itr) == Int[] # Stateful does not preserve shape
    itr = (i+1 for i in Base.Stateful([1, 2, 3]))
    @test collect(itr) == [2, 3, 4]
    @test collect(itr) == Int[] # Stateful do not preserve shape
    itr = (i-1 for i in Base.Stateful(zeros(Int, 0, 0)))
    @test collect(itr) == Int[] # Stateful do not preserve shape
    itr = Iterators.Stateful(Iterators.Stateful(1:1))
    @test collect(itr) == [1]
end

# with 1D inputs
let a = 1:2,
    b = 1.0:10.0,
    c = Int32(1):Int32(0)

    # length
    @test (@inferred length(product()))        == 1
    @test (@inferred length(product(a)))       == 2
    @test (@inferred length(product(a, b)))    == 20
    @test (@inferred length(product(a, b, c))) == 0

    # size
    @test (@inferred size(product()))          == tuple()
    @test (@inferred size(product(a)))         == (2,)
    @test (@inferred size(product(a, b)))      == (2, 10)
    @test (@inferred size(product(a, b, c)))   == (2, 10, 0)
    p = product(zeros(2, 3), 1:4)
    for itr in (p, (x for x in p), enumerate(p), zip(p, p), Iterators.reverse(p))
        @test size(itr, 2) == 3
        @test size(itr, 3) == 4
        @test size(itr, 4) == 1
        @test_throws BoundsError size(itr, 0)
    end
    @test size(product(), 1) == 1

    # eltype
    @test (@inferred eltype(product()))        == Tuple{}
    @test (@inferred eltype(product(a)))       == Tuple{Int}
    @test (@inferred eltype(product(a, b)))    == Tuple{Int, Float64}
    @test (@inferred eltype(product(a, b, c))) == Tuple{Int, Float64, Int32}

    # ndims
    @test (@inferred ndims(product()))         == 0
    @test (@inferred ndims(product(a)))        == 1
    @test (@inferred ndims(product(a, b)))     == 2
    @test (@inferred ndims(product(a, b, c)))  == 3
end

# with multidimensional inputs
let a = randn(4, 4),
    b = randn(3, 3, 3),
    c = randn(2, 2, 2, 2)

    args = Any[(a,),
               (a, a),
               (a, b),
               (a, a, a),
               (a, b, c)]
    sizes = Any[(4, 4),
                (4, 4, 4, 4),
                (4, 4, 3, 3, 3),
                (4, 4, 4, 4, 4, 4),
                (4, 4, 3, 3, 3, 2, 2, 2, 2)]
    for (method, fun) in zip([size, ndims, length], [x->x, length, prod])
        for i in 1:length(args)
            @test (@inferred method(product(args[i]...))) == method(collect(product(args[i]...))) == fun(sizes[i])
        end
    end
end

# more tests on product with iterators of various type
let iters = (1:2,
             rand(2, 2, 2),
             take(1:4, 2),
             product(1:2, 1:3),
             product(rand(2, 2), rand(1, 1, 1)),
             repeated([1, -1], 2)  # 28497
             )
    for method in [size, length, ndims, eltype]
        for i = 1:length(iters)
            args = (iters[i],)
            @test (@inferred method(product(args...))) == method(collect(product(args...)))
            for j = 1:length(iters)
                args = iters[i], iters[j]
                @test method(product(args...)) == method(collect(product(args...)))
                for k = 1:length(iters)
                    args = iters[i], iters[j], iters[k]
                    @test method(product(args...)) == method(collect(product(args...)))
                end
            end
        end
    end
end

# product of finite length and infinite length iterators
let a = 1:2,
    b = countfrom(1),
    ab = product(a, b),
    ba = product(b, a),
    abexp = [(1, 1), (2, 1), (1, 2), (2, 2), (1, 3), (2, 3)],
    baexp = [(1, 1), (2, 1), (3, 1), (4, 1), (5, 1), (6, 1)]
    for (expected, actual) in zip([abexp, baexp], [ab, ba])
        for (i, el) in enumerate(actual)
            @test el == expected[i]
            i == length(expected) && break
        end
        @test_throws ArgumentError length(actual)
        @test_throws ArgumentError size(actual)
        @test_throws ArgumentError ndims(actual)
    end

    # size infinite or unknown raises an error
    for itr in Any[countfrom(1), Iterators.filter(Returns(0), 1:10)]
        @test_throws ArgumentError length(product(itr))
        @test_throws ArgumentError   size(product(itr))
        @test_throws ArgumentError  ndims(product(itr))
    end

    @test_throws OverflowError length(product(1:typemax(Int), 1:typemax(Int)))
end

# IteratorSize trait business
let f1 = Iterators.filter(i->i>0, 1:10)
    @test (@inferred Base.IteratorSize(product(f1)))               == Base.SizeUnknown()
    @test (@inferred Base.IteratorSize(product(1:2, f1)))          == Base.SizeUnknown()
    @test (@inferred Base.IteratorSize(product(f1, 1:2)))          == Base.SizeUnknown()
    @test (@inferred Base.IteratorSize(product(f1, f1)))           == Base.SizeUnknown()
    @test (@inferred Base.IteratorSize(product(f1, countfrom(1)))) == Base.IsInfinite()
    @test (@inferred Base.IteratorSize(product(countfrom(1), f1))) == Base.IsInfinite()
end
@test (@inferred Base.IteratorSize(product(1:2, countfrom(1))))          == Base.IsInfinite()
@test (@inferred Base.IteratorSize(product(countfrom(2), countfrom(1)))) == Base.IsInfinite()
@test (@inferred Base.IteratorSize(product(countfrom(1), 1:2)))          == Base.IsInfinite()
@test (@inferred Base.IteratorSize(product(1:2)))                        == Base.HasShape{1}()
@test (@inferred Base.IteratorSize(product(1:2, 1:2)))                   == Base.HasShape{2}()
@test (@inferred Base.IteratorSize(product(take(1:2, 1), take(1:2, 1)))) == Base.HasShape{2}()
@test (@inferred Base.IteratorSize(product(take(1:2, 2))))               == Base.HasShape{1}()
@test (@inferred Base.IteratorSize(product([1 2; 3 4])))                 == Base.HasShape{2}()
@test (@inferred Base.IteratorSize(product((1,2,3,4), (5, 6, 7, 8))))    == Base.HasShape{2}()  # product of ::HasLength and ::HasLength
@test (@inferred Base.IteratorSize(product(1:2, 3:5, 5:6)))              == Base.HasShape{3}()  # product of 3 iterators
@test (@inferred Base.IteratorSize(product([1 2; 3 4], 1:4)))            == Base.HasShape{3}()  # product of ::HasShape{2} with ::HasShape{1}
@test (@inferred Base.IteratorSize(product([1 2; 3 4], (1,2))))          == Base.HasShape{3}()  # product of ::HasShape{2} with ::HasLength

# IteratorEltype trait business
let f1 = Iterators.filter(i->i>0, 1:10)
    @test (@inferred Base.IteratorEltype(product(f1)))               == Base.HasEltype() # FIXME? eltype(f1) is Any
    @test (@inferred Base.IteratorEltype(product(1:2, f1)))          == Base.HasEltype() # FIXME? eltype(f1) is Any
    @test (@inferred Base.IteratorEltype(product(f1, 1:2)))          == Base.HasEltype() # FIXME? eltype(f1) is Any
    @test (@inferred Base.IteratorEltype(product(f1, f1)))           == Base.HasEltype() # FIXME? eltype(f1) is Any
    @test (@inferred Base.IteratorEltype(product(f1, countfrom(1)))) == Base.HasEltype() # FIXME? eltype(f1) is Any
    @test (@inferred Base.IteratorEltype(product(countfrom(1), f1))) == Base.HasEltype() # FIXME? eltype(f1) is Any
end
@test (@inferred Base.IteratorEltype(product(1:2, countfrom(1))))          == Base.HasEltype()
@test (@inferred Base.IteratorEltype(product(countfrom(1), 1:2)))          == Base.HasEltype()
@test (@inferred Base.IteratorEltype(product(1:2)))                        == Base.HasEltype()
@test (@inferred Base.IteratorEltype(product(1:2, 1:2)))                   == Base.HasEltype()
@test (@inferred Base.IteratorEltype(product(take(1:2, 1), take(1:2, 1)))) == Base.HasEltype()
@test (@inferred Base.IteratorEltype(product(take(1:2, 2))))               == Base.HasEltype()
@test (@inferred Base.IteratorEltype(product([1 2; 3 4])))                 == Base.HasEltype()
@test (@inferred Base.IteratorEltype(product()))                           == Base.HasEltype()

@test collect(product(1:2,3:4)) == [(1,3) (1,4); (2,3) (2,4)]
@test @inferred isempty(collect(product(1:0,1:2)))
@test (@inferred length(product(1:2,1:10,4:6))) == 60
@test (@inferred Base.IteratorSize(product(1:2, countfrom(1)))) == Base.IsInfinite()

@test Base.iterate(product()) == ((), true)
@test Base.iterate(product(), 1) === nothing

# intersection
@test intersect(product(1:3, 4:6), product(2:4, 3:5)) == Iterators.ProductIterator((2:3, 4:5))
@test intersect(product(1:3, [4 5 ; 6 7]), product(2:4, [7 6 ; 5 4])).iterators == (2:3, [4, 6, 5, 7])

# flatten
# -------
@test collect(flatten(Any[1:2, 4:5])) == Any[1,2,4,5]
@test collect(flatten(Any[flatten(Any[1:2, 6:5]), flatten(Any[10:7, 10:9])])) == Any[1,2]
@test collect(flatten(Any[flatten(Any[1:2, 4:5]), flatten(Any[6:7, 8:9])])) == Any[1,2,4,5,6,7,8,9]
@test collect(flatten(Any[flatten(Any[1:2, 6:5]), flatten(Any[6:7, 8:9])])) == Any[1,2,6,7,8,9]
@test collect(flatten(Any[2:1])) == Any[]
@test (@inferred eltype(flatten(UnitRange{Int8}[1:2, 3:4]))) == Int8
@test (@inferred eltype(flatten(([1, 2], [3.0, 4.0])))) == Real
@test (@inferred eltype(flatten((a = [1, 2], b = Int8[3, 4])))) == Signed
@test (@inferred eltype(flatten((Int[], Nothing[], Int[])))) == Union{Int, Nothing}
@test (@inferred eltype(flatten((String[],)))) == String
@test (@inferred eltype(flatten((Int[], UInt[], Int8[],)))) == Integer
@test (@inferred eltype(flatten((; a = Int[], b = Nothing[], c = Int[])))) == Union{Int, Nothing}
@test (@inferred eltype(flatten((; a = String[],)))) == String
@test (@inferred eltype(flatten((; a = Int[], b = UInt[], c = Int8[],)))) == Integer
@test (@inferred eltype(flatten(()))) == Union{}
@test (@inferred eltype(flatten((;)))) == Union{}
@test (@inferred length(flatten(zip(1:3, 4:6)))) == 6
@test (@inferred length(flatten(1:6))) == 6
@test collect(flatten(Any[])) == Any[]
@test collect(flatten(())) == Union{}[]
@test last(flatten([1:3, 5:4])) == 3
@test_throws ArgumentError last(flatten([1:0, 5:4]))
@test_throws ArgumentError last(flatten(UnitRange{Int}[]))

struct FlattenReversible{T}
    items::T
end
Base.iterate(x::FlattenReversible, s...) = iterate(x.items, s...)
Base.iterate(x::Iterators.Reverse{<:FlattenReversible}, s...) =
    iterate(Iterators.reverse(x.itr.items), s...)
struct FlattenWithEnd end
Base.iterate(::FlattenWithEnd, s...) = iterate((2, 3), s...)
Base.lastindex(::FlattenWithEnd) = 2
Iterators.reverse(::FlattenWithEnd) = (3, 2)
struct FlattenLastOnly end
Base.iterate(::FlattenLastOnly, s...) = iterate((1, 2), s...)
Base.last(::FlattenLastOnly) = 2
@test last(flatten((FlattenReversible((1, 2)),))) == 2
@test last(flatten(FlattenReversible(((1, 2), ())))) == 2
@test last(flatten(((1,), FlattenReversible((2, nothing)), ()))) === nothing
@test last(flatten((FlattenLastOnly(),))) == 2
@test last(flatten((FlattenWithEnd(),))) == 3
@test last(flatten(((2x for x in FlattenReversible((1, 3))),))) == 6
struct FlattenFailing end
Base.iterate(::FlattenFailing, s...) = iterate((1,), s...)
Base.last(::FlattenFailing) = throw(ArgumentError("last failed"))
@test_throws ArgumentError last(flatten((FlattenFailing(),)))

# `BitSet` has `last`, but no reverse iteration
@test (@inferred last(flatten([BitSet([1, 5])]))) == 5
@test last(flatten(BitSet([1, 2]))) == 2
@test last(y for x in BitSet(1:3) for y in 1:x) == 3
@test last(flatten([BitSet(1:3), BitSet()])) == 3
@test_throws ArgumentError last(flatten([BitSet()]))
@test_throws ArgumentError last(flatten(BitSet()))
# `skipmissing` and `eachline` have reverse iteration
@test last(flatten([skipmissing([1, missing]), skipmissing([2, 3, missing])])) == 3
@test last(flatten([skipmissing([1, missing]), skipmissing([missing])])) == 1
@test last(flatten(skipmissing([[1, 2], missing]))) == 2
@test_throws ArgumentError last(flatten([skipmissing([missing])]))
let odds = Iterators.filter(isodd, Any[nothing, 1]), seen = Int[]
    @test last(flatten([odds])) == 1
    for T in (Int8, Int, Int128)
        m = typemin(T)
        tail = zero(T):m:m
        @test last(flatten(((42,), Iterators.filter(isodd, tail)))) == 42
        @test last(flatten((Iterators.filter(iseven, tail),))) === m
        @test last(flatten((Iterators.filter(iszero, tail),))) === zero(T)
    end
    empty_odds = Iterators.filter(x -> (push!(seen, x); isodd(x)), (2, 4))
    @test last(flatten((odds, empty_odds))) == 1
    @test seen == [4, 2]
    forward_only = Iterators.filter(isodd, take(2:2, 1))
    @test last(flatten(((42,), forward_only))) == 42
    @test last(flatten([Iterators.filter(isnothing, (1, nothing))])) === nothing
    @test_throws ArgumentError last(flatten([Iterators.filter(isodd, 2:2:4)]))
end
@test last(flatten(eachline(IOBuffer("ab\ncd")))) == 'd'
@test last(flatten(eachline(IOBuffer("ab\ncd\n\n")))) == 'd'
@test_throws ArgumentError last(flatten(eachline(IOBuffer("\n\n"))))
@test_throws ArgumentError length(flatten(NTuple[(1,), ()])) # #16680
@test_throws ArgumentError length(flatten([[1], [1]]))

# Flattened iterator lengths must not wrap before comprehension allocation.
overflow_length = Int(typemax(UInt) ÷ 3 + 1)
overflow_flatten = flatten(Iterators.repeated((1, 2, 3), overflow_length))
@test_throws OverflowError collect(identity(x) for x in overflow_flatten)

@testset "IteratorSize trait for flatten" begin
    @test (@inferred Base.IteratorSize(Base.Flatten((i for i=1:2) for j=1:1))) == Base.SizeUnknown()
    @test (@inferred Base.IteratorSize(Base.Flatten((1,2)))) == Base.HasLength()
    @test (@inferred Base.IteratorSize(Base.Flatten(1:2:4))) == Base.HasLength()
end

@test (@inferred Base.IteratorEltype(Base.Flatten((i for i=1:2) for j=1:1))) == Base.EltypeUnknown()
# see #29112, #29464, #29548
@test Base.return_types(Base.IteratorEltype, Tuple{Array}) == [Base.HasEltype]

# flatmap
# -------
@test flatmap(1:3) do j flatmap(1:3) do k
    j!=k ? ((j,k),) : ()
end end |> collect == [(j,k) for j in 1:3 for k in 1:3 if j!=k]
# Test inspired by the monad associativity law
fmf(x) = x<0 ? () : (x^2,)
fmg(x) = x<1 ? () : (x/2,)
fmdata = -2:0.75:2
fmv1 = flatmap(tuple.(fmdata)) do h
    flatmap(h) do x
        gx = fmg(x)
        flatmap(gx) do x
            fmf(x)
        end
    end
end
fmv2 = flatmap(tuple.(fmdata)) do h
    gh = flatmap(h) do x fmg(x) end
    flatmap(gh) do x fmf(x) end
end
@test all(fmv1 .== fmv2)

# partition(c, n)
let v = collect(partition([1,2,3,4,5], 1))
    @test all(i->v[i][1] == i, v)
end

let v1 = collect(partition([1,2,3,4,5], 2)),
    v2 = collect(partition(flatten([[1,2],[3,4],5]), 2)) # collecting partition with SizeUnknown
    @test v1[1] == v2[1] == [1,2]
    @test v1[2] == v2[2] == [3,4]
    @test v1[3] == v2[3] == [5]
end

let v = collect(partition([1,2,3,4,5], 2))
    @test v[1] == [1,2]
    @test v[2] == [3,4]
    @test v[3] == [5]
end

let v = collect(partition(enumerate([1,2,3,4,5]), 3))
    @test v[1] == [(1,1),(2,2),(3,3)]
    @test v[2] == [(4,4),(5,5)]
end

for n in [5,6]
    @test collect(partition([1,2,3,4,5], n))[1] == [1,2,3,4,5]
    @test collect(partition(enumerate([1,2,3,4,5]), n))[1] ==
          [(1,1),(2,2),(3,3),(4,4),(5,5)]
end

function iterate_length(iter)
    n=0
    for i in iter
        n += 1
    end
    return n
end
function simd_iterate_length(iter)
    n=0
    @simd for i in iter
        n += 1
    end
    return n
end
function simd_trip_count(iter)
    return sum(Base.SimdLoop.simd_inner_length(iter, i) for i in Base.SimdLoop.simd_outer_range(iter))
end
function iterate_elements(iter)
    vals = Vector{eltype(iter)}(undef, length(iter))
    i = 1
    for v in iter
        @inbounds vals[i] = v
        i += 1
    end
    return vals
end
function simd_iterate_elements(iter)
    vals = Vector{eltype(iter)}(undef, length(iter))
    i = 1
    @simd for v in iter
        @inbounds vals[i] = v
        i += 1
    end
    return vals
end
function index_elements(iter)
    vals = Vector{eltype(iter)}(undef, length(iter))
    i = 1
    for j in eachindex(iter)
        @inbounds vals[i] = iter[j]
        i += 1
    end
    return vals
end

@testset "CartesianPartition optimizations" for dims in ((1,), (64,), (101,),
                                                         (1,1), (8,8), (11, 13),
                                                         (1,1,1), (8, 4, 2), (11, 13, 17)),
                                                part in (1, 7, 8, 11, 63, 64, 65, 142, 143, 144)
    for fun in (i -> 1:i, i -> 1:2:2i, i -> Base.IdentityUnitRange(-i:i))
        iter = CartesianIndices(map(fun, dims))
        P = partition(iter, part)
        for I in P
            @test length(I) == iterate_length(I) == simd_iterate_length(I) == simd_trip_count(I)
            @test collect(I) == iterate_elements(I) == simd_iterate_elements(I) == index_elements(I)
        end
        @test all(Base.splat(==), zip(Iterators.flatten(map(collect, P)), iter))
    end
end
@testset "empty/invalid partitions" begin
    @test_throws ArgumentError partition(1:10, 0)
    @test_throws ArgumentError partition(1:10, -1)
    @test_throws ArgumentError partition(1:0, 0)
    @test_throws ArgumentError partition(1:0, -1)
    @test @inferred isempty(partition(1:0, 1))
    @test @inferred isempty(partition(CartesianIndices((0,1)), 1))
end
@testset "exact partition eltypes" for a in (Base.OneTo(24), 1:24, 1:1:24, LinRange(1,10,24), .1:.1:2.4, Vector(1:24),
                                             CartesianIndices((4, 6)), Dict((1:24) .=> (1:24)))
    P = partition(a, 2)
    @test (@inferred eltype(P)) === typeof(first(P))
    @test (@inferred Iterators.IteratorEltype(P)) == Iterators.HasEltype()
    if a isa AbstractArray
        P = partition(vec(a), 2)
        @test (@inferred eltype(P)) === typeof(first(P))
        P = partition(reshape(a, 6, 4), 2)
        @test (@inferred eltype(P)) === typeof(first(P))
        P = partition(reshape(a, 2, 3, 4), 2)
        @test (@inferred eltype(P)) === typeof(first(P))
    end
end

@test join(map(x->string(x...), partition("Hello World!", 5)), "|") ==
      "Hello| Worl|d!"

let s = "Monkey 🙈🙊🙊"
    tf = (n)->join(map(x->string(x...), partition(s,n)), "|")
    @test tf(10) == s
    @test tf(9) == "Monkey 🙈🙊|🙊"
    @test tf(8) == "Monkey 🙈|🙊🙊"
    @test tf(7) == "Monkey |🙈🙊🙊"
    @test tf(6) == "Monkey| 🙈🙊🙊"
    @test tf(5) == "Monke|y 🙈🙊🙊"
    @test tf(4) == "Monk|ey 🙈|🙊🙊"
    @test tf(3) == "Mon|key| 🙈🙊|🙊"
    @test tf(2) == "Mo|nk|ey| 🙈|🙊🙊"
    @test tf(1) == "M|o|n|k|e|y| |🙈|🙊|🙊"
end

@test (@inferred Base.IteratorEltype(partition([1,2,3,4], 2))) == Base.HasEltype()
@test (@inferred Base.IteratorEltype(partition((2x for x in 1:3), 2))) == Base.EltypeUnknown()

# take and friends with arbitrary integers (#19214)
for T in (UInt8, UInt16, UInt32, UInt64, UInt128, Int8, Int16, Int128, BigInt)
    @test (@inferred length(take(1:6, T(3)))) == 3
    @test (@inferred length(drop(1:6, T(3)))) == 3
    @test (@inferred length(repeated(1, T(5)))) == 5
    @test collect(partition(1:5, T(5)))[1] == 1:5
end

@testset "collect finite iterators issue #12009" begin
    @test (@inferred eltype(collect(enumerate(Iterators.Filter(x -> x>0, randn(10)))))) == Tuple{Int, Float64}
end

@testset "product iterator infinite loop" begin
    @test collect(product(1:1, (1, "2"))) == [(1, 1) (1, "2")]
end

@testset "product of iterators that are all done" begin
    for n in 1:4
        s = Iterators.Stateful(1:6)
        @test length(collect(zip(s, product(take(zip(), n))))) == n
        @test peek(s) == n + 1
    end
    @test collect(product(Iterators.Stateful([1, 2]))) == [(1,), (2,)]
    @test collect(product(eachline(IOBuffer("a\nb")))) == [("a",), ("b",)]
end

@testset "filter empty iterable #16704" begin
    arr = filter(Returns(true), 1:0)
    @test (@inferred length(arr)) == 0
    @test (@inferred eltype(arr)) == Int
end

@testset "get of pairs finds only their keys" begin
    p = pairs((a=7, b=8))
    @test get(p, :a, 0) === get(() -> 0, p, :a) === 7
    @test get(p, :c, 0) === get(() -> 0, p, :c) === 0
    @test get(p, 1, 0) === get(() -> 0, p, 1) === 0
    @test get(p, "a", 0) === 0
    @test !((1 => 7) in p)
    @test Dict(1 => 7, 2 => 8) != p != Dict(1 => 7, 2 => 8)
    @test Dict(:a => 7, :b => 8) == p == Dict(:a => 7, :b => 8)
    f(; kw...) = get(kw, 1, 0), get(kw, :a, 0)
    @test f(a=7) === (0, 7)
    q = Base.Pairs((a=7, b=8), (:a,))
    @test get(q, :a, 0) === 7
    @test get(q, :b, 0) === 0
    A = [1 2; 3 4]
    c = pairs(IndexCartesian(), A)
    @test get(c, CartesianIndex(2, 1), 0) === 3
    @test get(c, CartesianIndex(3, 1), 0) === 0
    @test get(c, 2, 0) === get(() -> 0, c, 2) === 0
    @test get(pairs(IndexLinear(), A), 2, 0) === 3
    @test get(pairs(IndexLinear(), A), 5, 0) === 0
    @test get(pairs((3, 4)), 2, 0) === 4
    @test get(pairs((3, 4)), 3, 0) === 0
end

@testset "Pairs type" begin
    for A in ([4.0 5.0 6.0],
              [],
              (4.0, 5.0, 6.0),
              (a=4.0, b=5.0, c=6.0),
              (),
              NamedTuple(),
              (a=1.1, b=2.0),
             )
        d = pairs(A)
        @test d === pairs(d)
        @test (@inferred isempty(d)) == isempty(A)
        @test (@inferred length(d)) == length(A)
        @test keys(d) == keys(A)
        @test values(d) == A
        @test (@inferred Base.IteratorSize(d)) == Base.IteratorSize(A)
        @test (@inferred Base.IteratorEltype(d)) == Base.HasEltype()
        @test (@inferred Base.IteratorSize(pairs([1 2;3 4]))) isa Base.HasShape{2}
        @test (@inferred isempty(d)) || haskey(d, first(keys(d)))
        @test collect(v for (k, v) in d) == collect(A)
        if A isa NamedTuple
            K = Symbol
            V = isempty(d) ? Union{} : Float64
            @test (@inferred isempty(d)) || haskey(d, :a)
            @test !haskey(d, :abc)
            @test !haskey(d, 1)
            @test get(A, :key) do; 99; end == 99
        elseif A isa Tuple
            K = Int
            V = isempty(d) ? Union{} : Float64
        else
            K = A isa AbstractVector ? Int : CartesianIndex{2}
            V = isempty(d) ? Any : Float64
            @test get(A, 4, "not found") === "not found"
            if !isempty(A)
                @test get(A, 2, "not found") === 5.0
                @test getindex(d, 3) === 6.0
                @test setindex!(d, 9, 3) === d
                @test A[3] === 9.0
            end
        end
        @test keytype(d) == K
        @test valtype(d) == V
        @test (@inferred eltype(d)) == Pair{K, V}
    end

    let io = IOBuffer()
        Base.showarg(io, pairs([1,2,3]), true)
        @test String(take!(io)) == "pairs(::Vector{$Int})"
        Base.showarg(io, pairs((a=1, b=2)), true)
        @test String(take!(io)) == "pairs(::NamedTuple)"
        Base.showarg(io, pairs(IndexLinear(), zeros(3,3)), true)
        @test String(take!(io)) == "pairs(IndexLinear(), ::Matrix{Float64})"
        Base.showarg(io, pairs(IndexCartesian(), zeros(3)), true)
        @test String(take!(io)) == "pairs(IndexCartesian(), ::Vector{Float64})"
    end
end

@testset "reverse iterators" begin
    squash(x::Number) = x
    squash(A) = reshape(A, length(A))
    Z = Array{Int,0}(undef); Z[] = 17 # zero-dimensional test case
    for itr in (2:10, "∀ϵ>0", 1:0, "", (2,3,5,7,11), [2,3,5,7,11], rand(5,6), Z, 3, true, 'x', 4=>5,
                eachindex("∀ϵ>0"), view(Z), view(rand(5,6),2:4,2:6), (x^2 for x in 1:10),
                Iterators.Filter(isodd, 1:10), flatten((1:10, 50:60)), enumerate("foo"),
                pairs(50:60), zip(1:10,21:30,51:60), product(1:3, 10:12), repeated(3.14159, 5),
                (a=2, b=3, c=5, d=7, e=11))
        arr = reverse(squash(collect(itr)))
        itr = Iterators.reverse(itr)
        @test squash(collect(itr)) == arr
        if !isempty(arr)
            @test first(itr) == first(arr)
            @test last(itr) == last(arr)
        end
    end
    @test collect(take(Iterators.reverse(cycle(1:3)), 7)) == collect(take(cycle(3:-1:1), 7))
    let r = repeated(3.14159)
        @test Iterators.reverse(r) === r
        @test last(r) === 3.14159
    end
    for t in [(1,), (2, 3, 5, 7, 11), (a=1,), (a=2, b=3, c=5, d=7, e=11)]
        @test Iterators.reverse(Iterators.reverse(t)) === t
        @test first(Iterators.reverse(t)) === last(t)
        @test last(Iterators.reverse(t)) === first(t)
        @test collect(Iterators.reverse(t)) == reverse(collect(t))
    end
end

@testset "Iterators.Stateful" begin
    let a = @inferred(Iterators.Stateful("abcdef"))
        @test !(@inferred isempty(a))
        @test popfirst!(a) == 'a'
        @test collect(Iterators.take(a, 3)) == ['b','c','d']
        @test collect(a) == ['e', 'f']
        @test_throws EOFError popfirst!(a) # trying to pop from an empty stateful iterator.
    end
    let a = @inferred(Iterators.Stateful([1, 1, 1, 2, 3, 4]))
        for x in a; x == 1 || break; end
        @test peek(a) == 3
        @test sum(a) == 7
    end
    # the second argument of `peek` is a sentinel value here, so `Union{}` is returned like any other value
    @test peek(Iterators.Stateful(Int[]), Union{}) === Union{}
    @test peek(Iterators.Stateful([1]), Union{}) === 1
    @test (@inferred eltype(Iterators.Stateful("a"))) == Char
    # Interaction of zip/Stateful
    let a = Iterators.Stateful("a"), b = ""
    @test @inferred isempty(collect(zip(a,b)))
    @test !(@inferred isempty(a))
    @test @inferred isempty(collect(zip(b,a)))
    @test !(@inferred isempty(a))
    end
    let a = Iterators.Stateful("a"), b = "", c = Iterators.Stateful("c")
        @test @inferred isempty(collect(zip(a,b,c)))
        @test !(@inferred isempty(a))
        @test !(@inferred isempty(c))
        @test @inferred isempty(collect(zip(a,c,b)))
        @test !(@inferred isempty(a))
        @test !(@inferred isempty(c))
        @test @inferred isempty(collect(zip(b,a,c)))
        @test !(@inferred isempty(a))
        @test !(@inferred isempty(c))
        @test @inferred isempty(collect(zip(b,c,a)))
        @test !(@inferred isempty(a))
        @test !(@inferred isempty(c))
        @test @inferred isempty(collect(zip(c,a,b)))
        @test !(@inferred isempty(a))
        @test !(@inferred isempty(c))
        @test @inferred isempty(collect(zip(c,b,a)))
        @test !(@inferred isempty(a))
        @test !(@inferred isempty(c))
    end
    let a = Iterators.Stateful("aa"), b = "b", c = Iterators.Stateful("cc")
        @test (@inferred length(collect(zip(a,b,c)))) == 1
        @test !(@inferred isempty(a))
        @test !(@inferred isempty(c))
    end
    let a = Iterators.Stateful("aa"), b = "b", c = Iterators.Stateful("cc")
        @test (@inferred length(collect(zip(a,c,b)))) == 1
        @test !(@inferred isempty(a))
        @test !(@inferred isempty(c))
    end
    let a = Iterators.Stateful("aa"), b = "b", c = Iterators.Stateful("cc")
        @test (@inferred length(collect(zip(b,a,c)))) == 1
        @test !(@inferred isempty(a))
        @test !(@inferred isempty(c))
    end
    let a = Iterators.Stateful("aa"), b = "b", c = Iterators.Stateful("cc")
        @test (@inferred length(collect(zip(b,c,a)))) == 1
        @test !(@inferred isempty(a))
        @test !(@inferred isempty(c))
    end
    let a = Iterators.Stateful("aa"), b = "b", c = Iterators.Stateful("cc")
        @test (@inferred length(collect(zip(c,a,b)))) == 1
        @test !(@inferred isempty(a))
        @test !(@inferred isempty(c))
    end
    let a = Iterators.Stateful("aa"), b = "b", c = Iterators.Stateful("cc")
        @test (@inferred length(collect(zip(c,b,a)))) == 1
        @test !(@inferred isempty(a))
        @test !(@inferred isempty(c))
    end
    let z = zip(Iterators.Stateful("ab"), Iterators.Stateful("b"), Iterators.Stateful("c"))
        v, s = iterate(z)
        @test Base.isdone(z, s)
    end
    # Stateful does not define length
    let s = Iterators.Stateful(Iterators.Stateful(1:5))
        @test_throws MethodError length(s)
    end
end

@testset "pair for Svec" begin
    ps = pairs(Core.svec(:a, :b))
    @test ps isa Iterators.Pairs
    @test collect(ps) == [1 => :a, 2 => :b]
end

@testset "inference for large zip #26765" begin
    x = zip(1:2, ["a", "b"], (1.0, 2.0), Base.OneTo(2), Iterators.repeated("a"), 1.0:0.2:2.0,
            (1 for i in 1:2), Iterators.Stateful(["a", "b", "c"]), (1.0 for i in 1:2, j in 1:3))
    @test (@inferred Base.IteratorSize(x)) isa Base.SizeUnknown
    x = zip(1:2, ["a", "b"], (1.0, 2.0), Base.OneTo(2), Iterators.repeated("a"), 1.0:0.2:2.0,
            (1 for i in 1:2), Iterators.cycle(Iterators.Stateful(["a", "b", "c"])), (1.0 for i in 1:2, j in 1:3))
    @test (@inferred Base.IteratorSize(x)) isa Base.HasLength
    @test @inferred(length(x)) == 2
    z = Iterators.filter(x -> x[1] >= 1, x)
    @test @inferred(eltype(z)) <: Tuple{Int,String,Float64,Int,String,Float64,Any,String,Any}
    @test @inferred(first(z)) == (1, "a", 1.0, 1, "a", 1.0, 1, "a", 1.0)
    @test @inferred(first(Iterators.drop(z, 1))) == (2, "b", 2.0, 2, "a", 1.2, 1, "c", 1.0)
end

@testset "Stateful fix #30643" begin
    @test (@inferred Base.IteratorSize(1:10)) isa Base.HasShape{1}
    a = Iterators.Stateful(1:10)
    @test (@inferred Base.IteratorSize(a)) isa Base.SizeUnknown
    @test !Base.isdone(a)
    @test length(collect(a)) == 10
    @test Base.isdone(a)
    b = Iterators.Stateful(Iterators.take(1:10,3))
    @test (@inferred Base.IteratorSize(b)) isa Base.SizeUnknown
    @test !Base.isdone(b)
    @test length(collect(b)) == 3
    @test Base.isdone(b)
    c = Iterators.Stateful(Iterators.countfrom(1))
    @test (@inferred Base.IteratorSize(c)) isa Base.IsInfinite
    @test !Base.isdone(Iterators.take(c,3))
    @test length(collect(Iterators.take(c,3))) == 3
    d = Iterators.Stateful(Iterators.filter(isodd,1:10))
    @test (@inferred Base.IteratorSize(d)) isa Base.SizeUnknown
    @test length(collect(Iterators.take(d,3))) == 3
    @test length(collect(d)) == 2
    @test length(collect(d)) == 0
end

@testset "zip with Take" begin
    @test collect(zip(take(zip(1:3, 1:3), 2), 1:5)) == [((1, 1), 1), ((2, 2), 2)]
    # isdone(::Take, state) infers as Union{Bool,Missing} here
    f(z) = (s = 0.0; for (_, b) in z; s += b; end; s)
    z = zip(1:100, repeated(1.0, 100))
    f(z)
    @test @allocated(f(z)) == 0
    # an exhausted Take must stop zip before a preceding stateful iterator is advanced
    c = Channel{Int}(5); foreach(i -> put!(c, i), 1:5); close(c)
    @test collect(zip(c, take(1:10, 2))) == [(1, 1), (2, 2)]
    @test collect(c) == [3, 4, 5]
    # take(itr, 0) is done before iteration starts, even for a nonempty stateful itr
    x = Iterators.Stateful([1, 2, 3])
    @test isempty(take(x, 0))
    y = Iterators.Stateful([10, 20, 30])
    @test isempty(collect(zip(y, take(x, 0))))
    @test collect(y) == [10, 20, 30]
end

@testset "only" begin
    @test only([3]) === 3
    @test_throws ArgumentError only([])
    @test_throws ArgumentError only([3, 2])

    @test only(fill(42)) === 42 # zero dimensional array containing a single value.

    @test @inferred(only((3,))) === 3
    @test_throws ArgumentError only(())
    @test_throws ArgumentError only((3, 2))

    @test only(Dict(1=>3)) === (1=>3)
    @test_throws ArgumentError only(Dict{Int,Int}())
    @test_throws ArgumentError only(Dict(1=>3, 2=>2))

    @test only(Set([3])) === 3
    @test_throws ArgumentError only(Set(Int[]))
    @test_throws ArgumentError only(Set([3,2]))

    @test @inferred(only((;a=1))) === 1
    @test_throws ArgumentError only(NamedTuple())
    @test_throws ArgumentError only((a=3, b=2.0))

    @test @inferred(only(1)) === 1
    @test @inferred(only('a')) === 'a'
    @test @inferred(only(Ref([1, 2]))) == [1, 2]
    @test_throws ArgumentError only(Pair(10, 20))

    @test only(1 for ii in 1:1) === 1
    @test only(1 for ii in 1:10 if ii < 2) === 1
    @test_throws ArgumentError only(1 for ii in 1:10)
    @test_throws ArgumentError only(1 for ii in 1:10 if ii > 2)
    @test_throws ArgumentError only(1 for ii in 1:10 if ii > 200)
end

@testset "flatten empty tuple" begin
    @test @inferred isempty(collect(Iterators.flatten(())))
end

@testset "Iterators.accumulate" begin
    @test collect(Iterators.accumulate(+, [])) == []
    @test collect(Iterators.accumulate(+, [1])) == [1]
    @test collect(Iterators.accumulate(+, [1,2])) == [1,3]
    @test collect(Iterators.accumulate(+, [1,2,3])) == [1,3,6]
    @test collect(Iterators.accumulate(=>, [:a,:b,:c])) == [:a, :a => :b, (:a => :b) => :c]
    @test collect(Iterators.accumulate(+, (x for x in [true])))::Vector{Int} == [1]
    @test collect(Iterators.accumulate(+, (x for x in [true, true, false])))::Vector{Int} == [1, 2, 2]
    @test collect(Iterators.accumulate(+, (x for x in [true]), init=10.0))::Vector{Float64} == [11.0]
    @test (@inferred length(Iterators.accumulate(+, [10,20,30]))) == 3
    @test (@inferred size(Iterators.accumulate(max, rand(2,3)))) == (2,3)
    @test (@inferred Base.IteratorSize(Iterators.accumulate(max, rand(2,3)))) === Base.IteratorSize(rand(2,3))
    @test (@inferred Base.IteratorEltype(Iterators.accumulate(*, ()))) isa Base.EltypeUnknown
end

@testset "Base.accumulate" begin
    @test cumsum(x^2 for x in 1:3) == [1, 5, 14]
    @test cumprod(x + 1 for x in 1:3) == [2, 6, 24]
    @test accumulate(+, (x^2 for x in 1:3); init=100) == [101, 105, 114]
end

@testset "issue #58109" begin
    i = Iterators.map(identity, 3)
    j = Iterators.map(sqrt, 7)
    @test (@inferred Base.IteratorSize(i)) === @inferred Base.IteratorSize(eltype([i, j]))
end

@testset "IteratorSize trait for zip" begin
    @test (@inferred Base.IteratorSize(zip())) == Base.IsInfinite()                     # for zip of empty tuple
    @test (@inferred Base.IteratorSize(zip((1,2,3), repeated(0)))) == Base.HasLength()  # for zip of ::HasLength and ::IsInfinite
    @test (@inferred Base.IteratorSize(zip( 1:5, repeated(0) ))) == Base.HasLength()    # for zip of ::HasShape and ::IsInfinite
    @test (@inferred Base.IteratorSize(zip(repeated(0), (1,2,3)))) == Base.HasLength()  # for zip of ::IsInfinite and ::HasLength
    @test (@inferred Base.IteratorSize(zip(repeated(0), 1:5 ))) == Base.HasLength()     # for zip of ::IsInfinite and ::HasShape
    @test (@inferred Base.IteratorSize(zip((1,2,3), 1:5) )) == Base.HasLength()         # for zip of ::HasLength and ::HasShape
    @test (@inferred Base.IteratorSize(zip(1:5, (1,2,3)) )) == Base.HasLength()         # for zip of ::HasShape and ::HasLength
    @test (@inferred Base.IteratorSize(zip(1:4, [1 2; 3 4]))) == Base.HasLength()       # for zip of mismatched ::HasShape
end

@testset "foldability inference" begin
    functions = (eltype, Base.IteratorSize, Base.IteratorEltype)
    helper(type::UnionAll) = (type{n} for n ∈ 1:10) # helper for trying with multiple iterator counts
    iterator_types = (  # each element here takes an iterator type as first parameter
        Base.Generator,
        Iterators.Reverse,
        Iterators.Enumerate,
        Iterators.Filter{F, I} where {I, F},
        Iterators.Accumulate{F, I} where {I, F},
        Iterators.Rest,
        Iterators.Count,
        Iterators.Take,
        Iterators.Drop,
        Iterators.TakeWhile,
        Iterators.DropWhile,
        Iterators.Cycle,
        Iterators.Repeated,
        Iterators.PartitionIterator,
        Iterators.Stateful,
        helper(Iterators.ProductIterator{Tuple{Vararg{I, N}}} where {N, I})...,
    )
    iterator_types_extra = (
        iterator_types...,
        helper(Iterators.Zip{Tuple{Vararg{I, N}}} where {N, I})...,
        helper(Iterators.Flatten{Tuple{Vararg{I, N}}} where {N, I})...,
    )
    simple_types = (Vector, NTuple, NamedTuple{X, Y} where {X, Y <: NTuple})
    example_type = Tuple{Bool, Int8, Vararg{Int16, 20}}
    function test_foldability_inference(f, S::Type)
        @test Core.Compiler.is_foldable(Base.infer_effects(f, Tuple{S}))
        @test Core.Compiler.is_foldable(Base.infer_effects(f, Tuple{Type{<:S}}))
    end
    @testset "concrete" begin  # weaker test, only checks foldability for certain concrete types
        @testset "f: $f" for f ∈ functions
            for U ∈ iterator_types_extra
                test_foldability_inference(f, U{example_type})
            end
        end
    end
    @testset "nonconcrete" begin  # stronger test, checks foldability for large families of types
        @testset "f: $f" for f ∈ functions
            for V ∈ simple_types
                test_foldability_inference(f, V)  # sanity check
                for U ∈ iterator_types
                    test_foldability_inference(f, U{<:V})
                end
            end
        end
    end
end

@testset "proper partition for non-1-indexed vector" begin
    @test partition(IdentityUnitRange(11:19), 5) |> collect == [11:15,16:19] # IdentityUnitRange
end

@testset "Iterators.peel" begin
    @test Iterators.peel([]) === nothing
    @test Iterators.peel(1:10)[1] == 1
    @test Iterators.peel(1:10)[2] |> collect == 2:10
    @test Iterators.peel(x^2 for x in 2:4)[1] == 4
    @test Iterators.peel(x^2 for x in 2:4)[2] |> collect == [9, 16]
    let (x, r) = Iterators.peel(Iterators.take(Iterators.Stateful([1, 2, 3]), 1))
        @test x == 1
        @test isempty(r)
        @test collect(r) == Int[]
    end
end

@testset "last of a product that restarts a stream" begin
    lines() = eachline(IOBuffer("A\nB"))
    mixed() = product(flatten(((1,), lines())), 1:2)
    @test last(product(flatten(((1,), lines(), ())), 1:2)) == (1, 2)
    @test last(product(Iterators.filter(!isempty, Iterators.reverse(lines())), 1:2)) == ("A", 1)
    for suffix in (1:1, (1,), [1], Iterators.map(identity, 1:1))
        parsed = (parse(Int, x) for x in eachline(IOBuffer("x\n2")))
        @test last(product(parsed, suffix)) == (2, 1)
    end
    @test last(mixed()) == (1, 2)
    @test last(mixed(), 2) == [("B", 1), (1, 2)]
    @test last(product(flatten(((1,), lines())), 1:1), 1) isa Vector{Tuple{String,Int}}
    @test last(flatten((mixed(),))) == (1, 2)
    @test last(product(lines(), 1:3)) == ("B", 1)
    @test last(product(Iterators.reverse(lines()), 1:3)) == ("A", 1)
    @test last(product(flatten([lines()]), 1:3)) == ("B", 1)
    @test last(product(1:2, lines(), 1:3)) == (2, "B", 1)
    shared = lines()
    @test last(product(shared, shared)) == ("A", "B")
    @test last(product(Iterators.map(lowercase, lines()), 1:3)) == ("b", 1)
    @test last(product(lines(), 1:3), 5) == [("A", 1), ("B", 1)]
    @test_throws ArgumentError last(product(eachline(IOBuffer("")), 1:2))
    @test_throws ArgumentError last(product(lines(), 1:0))
    @test_throws BoundsError last(product(lines(), Int[]))
    @test_throws MethodError last(product(flatten(((1,), lines())), countfrom()))
    calls = Ref(0)
    @test last(product((calls[] += 1 for _ in 1:3), 1:2)) == (1, 2)
    @test calls[] == 1
end

@testset "last for iterators" begin
    @test last(Iterators.filter(iseven, BitSet(1:4))) == 4
    @test last(Iterators.filter(isodd, BitSet([-65, 0, 128]))) == -65
    @test_throws ArgumentError last(Iterators.filter(isodd, BitSet([2])))
    @test_throws ArgumentError last(product(1:0, 1:2))
    for I in (LinearIndices, CartesianIndices), dims in ((1:0,), (1:2, 1:0))
        @test_throws BoundsError last(product(I(dims), 1:2))
        @test_throws BoundsError last(Iterators.map(identity, I(dims)))
    end
    @test_throws ArgumentError last(product(1:2, 4:3))
    @test_throws ArgumentError last(product((x for x in 1:0), 1:2))
    @test_throws ArgumentError last(Iterators.map(identity, 2:1))
    @test_throws ArgumentError last(enumerate(1:0))
    @test_throws ArgumentError last(cycle(1:0))
    @test last(product()) == ()
    for idx in (LinearIndices((0,)), CartesianIndices((0, 2)))
        @test_throws BoundsError last(product(idx))
        @test_throws BoundsError last(enumerate(idx))
        @test_throws BoundsError last(cycle(idx))
        # `first` of an empty index array has an answer, as for a range
        @test last(Iterators.reverse(idx)) === first(idx)
        @test_throws BoundsError last(product(Iterators.reverse(idx)))
        @test_throws BoundsError last(enumerate(Iterators.reverse(idx)))
    end
    @test last(product(CartesianIndices(()))) == (CartesianIndex(),)
    whole = typemin(Int):typemax(Int)
    for a in (whole, Iterators.map(identity, whole), product(whole), CartesianIndices((whole,)))
        @test last(enumerate(a)) == (0, last(a))
    end
    @test last(Iterators.map(identity, 1:3)) == 3
    @test last(Iterators.filter(iseven, (Iterators.map(identity, 1:3)))) == 2
    @test last(enumerate(Iterators.flatten((1,2,3)))) == (3,3)
end

@testset "isempty and isdone for Generators" begin
    itr = eachline(IOBuffer("foo\n"))
    gen = (x for x in itr)
    @test !(@inferred isempty(gen))
    @test !Base.isdone(gen)
    @test collect(gen) == ["foo"]
end

@testset "empty product iterators" begin
    v = nothing
    for (z,) in zip(Iterators.product())
        v = z
    end
    @test v == ()
end

@testset "collect partition substring" begin
    @test collect(Iterators.partition(lstrip("01111", '0'), 2)) == ["11", "11"]
end

@testset "IterableStringPairs" begin
    for s in ["", "a", "abcde", "γ", "∋γa"]
        for T in (String, SubString, GenericString)
            sT = T(s)
            p = pairs(sT)
            @test collect(p) == [k=>v for (k,v) in zip(keys(sT), sT)]
            rv = Iterators.reverse(p)
            @test collect(rv) == reverse([k=>v for (k,v) in zip(keys(sT), sT)])
            rrv = Iterators.reverse(rv)
            @test collect(rrv) == collect(p)
        end
    end
end

let itr = (i for i in 1:9) # Base.eltype == Any
    @test first(Iterators.partition(itr, 3)) isa Vector{Any}
    @test collect(zip(repeat([Iterators.Stateful(itr)], 3)...)) == [(1, 2, 3), (4, 5, 6), (7, 8, 9)]
end

@testset "map/reduce/mapreduce without an iterator argument" begin
    maps = map(Returns, (nothing, 3, 3:2, 3:3, (), (3,)))
    mappers1 = (Iterators.map, map, foreach, reduce, foldl, foldr)
    mappers2 = (mapreduce, mapfoldl, mapfoldr)

    @testset "map/reduce" begin
        @testset "r: $r" for r ∈ mappers1
            @testset "f: $f" for f ∈ maps
                @test_throws MethodError r(f)
                @test !applicable(r, f)
                @test !hasmethod(r, Tuple{typeof(f)})
            end
        end
    end

    @testset "mapreduce" begin
        @testset "mr: $mr" for mr ∈ mappers2
            @testset "f: $f" for f ∈ maps
                @testset "g: $g" for g ∈ maps
                    @test_throws MethodError mr(f, g)
                    @test !applicable(mr, f, g)
                    @test !hasmethod(mr, Tuple{typeof(f),typeof(g)})
                end
            end
        end
    end
end

struct IncrementOnRead <: AbstractVector{Int}
    xs::Vector{Int}
end
Base.size(::IncrementOnRead) = (2,)
Base.getindex(a::IncrementOnRead, i::Int) = (a.xs[1] += 1)

@testset "nth" begin
    Z = Array{Int,0}(undef)
    Z[] = 17
    it_result_pairs = Dict(
        (Z, 1) => 17,
        (collect(1:100), 23) => 23,
        (10:6:1000, 123) => 10 + 6 * 122,
        ("∀ϵ>0", 3) => '>',
        ((1, 3, 5, 10, 78), 2) => 3,
        (reshape(1:30, (5, 6)), 21) => 21,
        (3, 1) => 3,
        (true, 1) => true,
        ('x', 1) => 'x',
        (4 => 5, 2) => 5,
        (view(Z), 1) => 17,
        (view(reshape(1:30, (5, 6)), 2:4, 2:6), 10) => 22,
        ((x^2 for x in 1:10), 9) => 81,
        (Iterators.Filter(isodd, 1:10), 3) => 5,
        (Iterators.flatten((1:10, 50:60)), 15) => 54,
        (pairs(50:60), 7) => 7 => 56,
        (zip(1:10, 21:30, 51:60), 6) => (6, 26, 56),
        (Iterators.product(1:3, 10:12), 3) => (3, 10),
        (Iterators.repeated(3.14159, 5), 4) => 3.14159,
        ((a=2, b=3, c=5, d=7, e=11), 4) => 7,
        (Iterators.cycle(collect(1:100)), 9999) => 99,
        (Iterators.cycle([1, 2, 3, 4, 5], 5), 25) => 5,
        (Iterators.cycle("String", 10), 16) => 'i',
        (Iterators.cycle(((),)), 1000) => ()
    )

    @testset "iter: $IT" for (IT, n) in keys(it_result_pairs)
        @test it_result_pairs[(IT, n)] == nth(IT, n)
        @test_throws BoundsError nth(IT, -42)

        IT isa Iterators.Cycle && continue # cycles are infinite so never OOB
        @test_throws BoundsError nth(IT, 999999999)
    end

    empty_cycle = Iterators.cycle([])
    @test_throws BoundsError nth(empty_cycle, 42)

    for n in 1:4
        s = Iterators.Stateful(1:8)
        @test nth(zip(s, s), n) == (2n-1, 2n)
        s = Iterators.Stateful(1:8)
        @test nth(zip((x for x in s), s), n) == (2n-1, 2n)
    end
    @test nth(zip(), 5) === ()
    @test_throws BoundsError nth(zip(), 0)
    @test_throws BoundsError nth(zip(), -3)

    @test (@inferred nth(zip(cycle(1:3), 1:100_000), 100_000)) == (1, 100_000)
    ziprow(n) = nth(zip(cycle(1:3), 1:n), n)
    @test Core.Compiler.is_terminates(Base.infer_effects(ziprow, (Int,)))
    @test nth(zip(cycle([1, 2]), cycle(1:3)), 5) == (1, 2)
    @test_throws BoundsError nth(zip(empty_cycle, 1:3), 1)
    @test nth(zip(cycle(typemin(Int):typemax(Int)), 1:2), 2) == (typemin(Int)+1, 2)
    shared_zip(xs) = zip(cycle(xs), IncrementOnRead(xs))
    @test nth(shared_zip([0]), 2) == last(first(shared_zip([0]), 2))

    # test the size unknown branch for cycles
    # only generate odd numbers so we know the actual length
    # but the iterator is still SizeUnknown()
    it_size_unknown = Iterators.filter(isodd, 1:2:10)
    @test Base.IteratorSize(it_size_unknown) isa Base.SizeUnknown
    @test length(collect(it_size_unknown)) == 5

    cycle_size_unknown = Iterators.cycle(it_size_unknown)
    finite_cycle_size_unknown = Iterators.cycle(it_size_unknown, 5)
    @test nth(cycle_size_unknown, 2) == 3
    @test nth(cycle_size_unknown, 20) == 9 # mod1(20, 5) = 5, wraps 4 times
    @test nth(finite_cycle_size_unknown, 2) == 3
    @test nth(finite_cycle_size_unknown, 20) == 9
    @test_throws BoundsError nth(finite_cycle_size_unknown, 30) # only wraps 5 times, max n is 5 * 5 = 25

    # unsigned n with a negative first index
    @test nth(Base.IdentityUnitRange(-5:-3), UInt(1)) == -5
    for n in (typemax(UInt), big(2)^64, -big(2)^64)
        @test_throws BoundsError nth([42], n)
    end
    @test nth(big(1):big(2)^65, big(2)^64) == big(2)^64
    for T in (Int, UInt, Int128, UInt128)
        lo, hi = typemin(T), typemax(T)
        n = big(hi) - lo + 1
        @test nth(lo:hi, n) === hi
        @test nth(lo:hi, n-1) === hi - one(T)
        @test_throws BoundsError nth(lo:hi, n+1)
    end
    @test nth(typemax(Int):-1:typemin(Int), big(typemax(UInt))+1) == typemin(Int)
    for T in (Int, UInt, Int128, UInt128)
        a, b = typemin(T), typemax(T)
        for r in (a:b, b:-1:a, a:one(T):b, a:one(T):b-one(T))
            n = big(b) - a + 1 - (last(r) == b-one(T))
            @test nth(cycle(r), 2) == r[2]
            @test nth(cycle(r), n) == last(r)
            @test nth(cycle(r), n+1) == first(r)
            @test nth(cycle(r, 2), 2n) == last(r)
            @test_throws BoundsError nth(cycle(r, 2), 2n + 1)
            @test_throws BoundsError nth(cycle(r, 0), 1)
        end
    end
    # length(v) * cycles overflows Int
    @test nth(Iterators.cycle([1, 2, 3], typemax(Int) ÷ 2), 1) == 1
    @test nth(Iterators.cycle([1, 2, 3], typemax(Int)), typemax(Int)) == 1
end

@testset "Iterators docstrings" begin
    @test isempty(Docs.undocumented_names(Iterators))
end

# Filtered list comprehension (`Filter` construct) type inference
@test Base.infer_return_type((Vector{Any},)) do xs
    [x for x in xs if x isa Int]
end == Vector{Int}

@testset "issue #58922" begin
    # `last` short circuits correctly
    @test last(zip(1:10, 2:11)) == (10, 11)  # same length
    @test last(zip(1:3, 2:11)) == (3, 4)     # different length

    # Finite-guarded zip iterator: one iterator bounded and the other is not
    @test last(zip(1:3, Iterators.countfrom(2))) == (3, 4)
    @test last(zip(1:3, Iterators.cycle(('x', 'y')))) == (3, 'x')
    @test last(zip(1:3, Iterators.repeated('x'))) == (3, 'x')
    @test last(zip(OffsetArray(1:10, 2), OffsetArray(1:10, 3))) == (10, 10)

    # Cannot statically know length of zipped iterator if any of its components are of
    # unknown length
    @test_throws MethodError last(zip(1:3, Iterators.filter(x -> x > 0, -5:5))) # (3, 3)
    @test_throws MethodError last(zip(Iterators.filter(x -> x > 0, -5:5), 1:3)) # (3, 3)
    @test_throws MethodError last(zip(1:10, Iterators.filter(x -> x > 0, -5:5))) # (5, 5)

    # We also can't know the length of zipped iterators when all constituents are of an
    # unknown length.  In this test, the answer is (5, 4), but we can't know that without
    # a greedy algorithm
    @test_throws MethodError last(zip(Iterators.filter(x -> x > 0, -5:5), Iterators.filter(x -> x % 2 == 0, -5:5)))  # (5, 4)
end

@testset "zip and product keep an element that belongs to no row" begin
    for f in (zip, product), done in (1:0, (), "", Int[], Iterators.Stateful(1:0), cycle(1:0))
        s = Iterators.Stateful(1:3)
        @test iterate(f(enumerate(s), done)) === nothing
        @test iterate(f(cycle(enumerate(s)), done)) === nothing
        @test iterate(f(done, enumerate(s))) === nothing
        @test peek(s) == 1
    end
    for (n, bound) in ((1, cycle(Iterators.Stateful(4:4))), (2, "ab"), (3, 1:3))
        s = Iterators.Stateful(1:5)
        @test length([x for x in zip(enumerate(s), bound)]) == n
        @test peek(s) == n + 1
    end
    # Nobody reads the undefined second element.
    s, v = Iterators.Stateful(1:3), Vector{Any}(undef, 2)
    v[1] = 4
    @test [x for x in zip(enumerate(s), cycle(v), 9:9)] == [((1, 1), 4, 9)]
    @test peek(s) == 2
    s = Iterators.Stateful(1:3)
    @test [x for x in zip(s, cycle(Iterators.Stateful(4:4)))] == [(1, 4)]
    @test peek(s) == 2
end

# Look ahead only where no outside code can tell, or change what has ended.
struct RefillingIsdone
    f
end
Base.IteratorSize(::Type{RefillingIsdone}) = Base.SizeUnknown()
Base.isdone(x::RefillingIsdone, i=1) = (x.f(); i > 1)
Base.iterate(x::RefillingIsdone, i=1) = i == 1 ? (3, 2) : nothing
@testset "an earlier input can refill a later one" begin
    for f in (zip, product), wrap in (identity, enumerate, cycle)
        s = Iterators.Stateful(Int[])
        @test first(f((Iterators.reset!(s, [7]) === s for _ in 1:1), enumerate(s))) == (true, (1, 7))
        v = Int[]
        @test first(f((push!(v, 7) === v for _ in 1:1), wrap(v))) == (true, first(wrap([7])))
        v = Int[]
        @test first(f(wrap(v), RefillingIsdone(() -> push!(v, 7)))) == (first(wrap([7])), 3)
    end
end

@testset "zip pulls from uncertain inputs in order" begin
    # The first filter ends, so nothing to its right may be read. Whatever
    # hides a one-shot input, it must keep its next element.
    wraps = (identity, enumerate, s -> flatten((s,)), s -> flatten([s]), s -> flatten(Any[s]),
             s -> flatten(i for i in [s]), s -> cycle(s, 1), s -> partition(s, 2),
             s -> Iterators.filter(isodd, s), s -> (popfirst!(s) for _ in 1:3))
    for wrap in wraps
        s = Iterators.Stateful(1:3)
        @test iterate(zip(Iterators.filter(isodd, Iterators.Stateful([2])), wrap(s))) === nothing
        @test peek(s) == 1
    end
    c = Channel{Int}(3)
    foreach(i -> put!(c, i), 1:3)
    for wrap in wraps[1:end-1]
        @test iterate(zip(Iterators.filter(isodd, Iterators.Stateful([2])), wrap(c))) === nothing
        @test Base.n_avail(c) == 3
    end
    # An open channel without a message would wait here for ever.
    @test iterate(zip(Iterators.filter(isodd, Iterators.Stateful([2])), Channel{Int}(1))) === nothing
    s = Iterators.Stateful([1, 3])
    @test iterate(zip(Iterators.filter(isodd, s), Iterators.filter(isodd, [2]))) === nothing
    @test peek(s) == 3
    # Inputs that share a source see its elements in the same order as always.
    s = Iterators.Stateful(1:8)
    @test collect(Iterators.filter(_ -> true, zip(enumerate(s), Iterators.filter(isodd, s)))) ==
        [((1, 1), 3), ((2, 4), 5), ((3, 6), 7)]
    s = Iterators.Stateful(1:6)
    @test collect(product(Iterators.filter(iseven, s), take(s, 1))) == [(2, 3), (4, 3), (6, 3)]
end

@testset "zip does not ask a wrapped stream whether it has ended" begin
    # The answer to a question arrives only after the question was sent.
    questions, answers = Channel{Int}(1), Base.BufferStream()
    t = @async for q in questions
        println(answers, 2q)
    end
    z = zip((put!(questions, q) for q in 1:3), enumerate(eachline(answers)))
    @test [parse(Int, l) for (_, (_, l)) in z] == [2, 4, 6]
    close(questions)
    wait(t)
end

@testset "a bounded cycle of unknown size keeps its length and shape" begin
    # The length is that of the bound, as long as the cycle isn't known to be
    # empty. Asking for it neither pulls an element nor calls a predicate.
    s = Iterators.Stateful(1:5)
    for xs in (eachsplit("a b"), s, Iterators.filter(error, 1:3), flatten(Iterators.map(tuple, 1:2)))
        for wrap in (identity, enumerate, x -> Iterators.map(identity, x), x -> drop(x, 0))
            z = zip(1:3, wrap(cycle(xs)))
            @test (@inferred Base.IteratorSize(z)) isa Base.HasLength
            @test (@inferred length(z)) == 3
            @test length(take(wrap(cycle(xs)), 3)) == 3
        end
    end
    @test peek(s) == 1
    z = zip(1:3, cycle(eachsplit("a b")))
    @test [x for (_, x) in z, _ in 1:2] == ["a" "a"; "b" "b"; "a" "a"]
    @test size(product(z, 1:2)) == (3, 2)
    # No unwritten element is ever returned.
    @test collect(zip(1:3, cycle(Iterators.Stateful(4:4)))) == [(1, 4)]
end

@testset "the last row of a bounded zip pulls nothing past it" begin
    s = Iterators.Stateful(1:5)
    @test last(zip(cycle(s), [1, 2, 3])) == (3, 3)
    @test peek(s) == 4
    @test last(zip(1:3, cycle(eachsplit("a,b", ',')))) == (3,"a")
    @test_throws BoundsError last(zip(1:3, cycle(Iterators.Stateful(Int[]))))
end

@testset "chunks of a floating range are ranges of its own type" begin
    r = -0.3:0.1:0.3
    p = only(partition(r, 7))
    @test p === r
    # The exact zero survives next to the parent in a vector of ranges.
    @test [r, p][2][4] === 0.0
    @test step(only(partition(LinRange(1., 2., 3), 3))) == 0.5
    for r in (r, 0f0:0.1f0:1f0, LinRange(1., 2., 5), StepRangeLen(1, 2, 5))
        chunks = collect(partition(r, 3))
        @test chunks isa Vector{typeof(r)}
        @test chunks == [r[1:3], r[4:min(6, end)], (r[i:min(i+2, end)] for i in 7:3:length(r))...]
        @test all(p -> step(p) == step(r), chunks)
    end
end

@testset "isempty leaves the first Stateful element in place" begin
    for f in (zip, product), peer in (1:2, 1:0, [1], (), "s", Base.OneTo(1)), rev in (true, false)
        calls = Int[]
        s = Iterators.Stateful((push!(calls, i); i) for i in 1:3)
        z = rev ? f(s, peer) : f(peer, s)
        @test (@inferred isempty(z)) == isempty(peer)
        @test peek(s) == 1
        @test calls == [1]
    end
    for f in (zip, product)
        s = Iterators.Stateful(1:3)
        @test !isempty(f((1,), s, [2]))
        @test first(s) == 1
        @test isempty(f(1:2, Iterators.Stateful(1:0)))
        @test_throws UndefRefError isempty(f(Vector{Any}(undef, 1), s))
    end
end

@testset "a finite zip can bound an overflowing range or product" begin
    lo, hi = typemin(Int), typemax(Int)
    h = lo:hi
    for r in (h, lo:1:hi, lo:2:hi, hi:-1:lo, 0:hi, product(h))
        for z in (zip(r, 1:2), zip([1, 2], r), zip(r, h, Base.OneTo(2)))
            @test (@inferred length(z)) === 2
            @test (@inferred size(z)) === (2,)
            @test (@inferred axes(z)) === (Base.OneTo(2),)
        end
    end
    @test collect(zip(h, 1:2)) == [(lo, 1), (lo+1, 2)]
    @test (@inferred length(zip(h, ntuple(_ -> 1:2, 31)...))) === 2
    for p in (product(h, 1:2), product(1:hi, 1:3), product(1:3, h))
        @test (@inferred length(zip(p, 1:2))) === 2
        @test (@inferred length(zip(1:0, p))) === 0
    end
    @test length(zip(product(1:hi, 1:3, 1:0), 1:2)) === 0
    @test_throws OverflowError length(zip(product(1:hi, 1:3), h))
end

# crutcher/verne#3765
@testset "partition up to the largest index" begin
    M, m = typemax(Int), typemin(Int)
    for (r, n, chunks) in Any[(m:M, M, [m:-2, -1:M-2, M-1:M]), (1:M, M, [1:M]), (1:M, M-1, [1:M-1, M:M]),
            (0:M, M, [0:M-1, M:M]), (M:-1:m, M, [M:-1:1, 0:-1:m+2, m+1:-1:m]), (m:2:M, M÷2+1, [m:2:-2, 0:2:M-1]),
            (Base.OneTo(M), M-1, [1:M-1, M:M]), (M-2:M, 2, [M-2:M-1, M:M]),
            (UInt(0):typemax(UInt), M, [UInt(0):UInt(M)-1, UInt(M):2UInt(M)-1, 2UInt(M):typemax(UInt)])]
        p = partition(r, n)
        @test length(p) == length(chunks)
        @test Iterators.take(p, 4) |> collect == chunks
        v = @inferred collect(p)
        @test v == chunks && v isa Vector{eltype(p)}
    end
    # The last chunk of these starts at an index that is a multiple of 2^64
    @test last(collect(partition(m:M, 0x5555555555555555))) == M:M
    @test_throws OverflowError length(partition(m:M, 1))
    @test first(partition(typemin(Int128):typemax(Int128), 3)) === typemin(Int128):typemin(Int128)+2
    @test collect(partition(typemin(Int8):typemax(Int8), M)) == [typemin(Int8):typemax(Int8)]
    # An array whose first index isn't 1
    @test collect(partition(IdentityUnitRange(3:9), M)) == [3:9]
    @test collect(partition(IdentityUnitRange(M-2:M), 2)) == [M-2:M-1, M:M]
    p = partition(IdentityUnitRange(m:M), M)
    @test [first(p), iterate(p, -1)[1], iterate(p, M-1)[1]] == [m:-2, -1:M-2, M-1:M] && iterate(p, iterate(p, M-1)[2]) === nothing
end

# crutcher/verne#530
struct CountedFirst530 <: AbstractVector{Int}; v::Vector{Int}; n::Base.RefValue{Int}; end
Base.size(a::CountedFirst530) = size(a.v)
Base.firstindex(a::CountedFirst530) = (a.n[] += 1; 1)
Base.getindex(a::CountedFirst530, i::Int) = a.v[i]
@testset "partition asks for the first index once" begin
    a = CountedFirst530(1:6, Ref(0))
    @test collect(partition(a, 2)) == [1:2, 3:4, 5:6] && a.n[] == 1
end

# crutcher/verne#3614
struct Counted3614; n::Base.RefValue{Int}; end
Base.iterate(c::Counted3614, i=1) = (c.n[] += 1; i > 3 ? nothing : (i, i + 1))
Base.isdone(c::Counted3614, i...) = (c.n[] += 1; missing)
Base.IteratorSize(::Type{Counted3614}) = Base.SizeUnknown()
struct Unknown3614; n::Int; end
Base.iterate(u::Unknown3614, i=1) = i > u.n ? nothing : (i, i + 1)
Base.length(u::Unknown3614) = u.n
struct AskedIfDone3614; asked::Base.RefValue{Bool}; end
Base.iterate(::AskedIfDone3614, i=1) = (i, i + 1)
Base.IteratorSize(::Type{AskedIfDone3614}) = Base.IsInfinite()
Base.isdone(a::AskedIfDone3614, i...) = (a.asked[] = true; false)
@testset "isdone of a cycle whose source has ended" begin
    S = Iterators.Stateful
    for (make, n) in Any[(() -> S(4:4), 1), (() -> S([4, 5]), 2), (() -> S("aéb"), 3), (() -> S((1, 2.0)), 2),
            (() -> S(2x for x in 4:5), 2), (() -> enumerate(S(4:5)), 2), (() -> (2x for x in S(4:5)), 2),
            (() -> Iterators.take(S(4:6), 5), 3), (() -> Iterators.drop(S(4:6), 1), 2), (() -> cycle(S(4:5)), 2),
            (() -> S(Iterators.filter(isodd, 1:3)), 2), (() -> partition(S(1:3), 2), 2), (() -> zip(1:9, S(1:3)), 3)]
        c, k = cycle(make()), 0
        y = iterate(c)
        while y !== nothing
            k += 1
            @test (Base.isdone(c, y[2]) === true) == (k == n)
            y = iterate(c, y[2])
        end
        # so zip leaves the next element of its first input alone
        s = S(1:9)
        for _ in zip(s, cycle(make())) end
        @test collect(s) == n+1:9
    end
    @test Base.isdone(cycle(1:2), 2) === false
    @test Base.isdone(cycle(S(1:2)), nothing) === false
    let io = IOBuffer("a\nb"), c = cycle(eachline(io)), (_, st) = iterate(c)
        @test Base.isdone(c, st) === false
        @test Base.isdone(c, iterate(c, st)[2]) === true
    end
    # An input that can be read again never ends
    F = Iterators.filter
    for xs in (F(isodd, [1, 2, 3]), F(x -> x[1] < 3, enumerate(1:3)), Iterators.take("abc", 2), Iterators.drop((1, 2), 1),
               zip(1:2, F(isodd, 1:3)), product(1:2, "ab"), Iterators.flatten((1:2, F(isodd, [1]))),
               Iterators.flatten(1:i for i in 1:3), Iterators.rest([1, 2], 2), Iterators.partition(F(isodd, 1:5), 2),
               (2x for x in values(Dict(1 => 2))), Iterators.accumulate(+, view([1, 2], 1:2)), cycle(F(isodd, 1:3)),
               Iterators.flatten([F(isodd, 1:3), F(isodd, 1:5)]), Iterators.flatten(Any[1:2, F(isodd, 1:3)]),
               Iterators.flatten((1:2, Iterators.flatten(1:i for i in 1:2))), takewhile(<(3), 1.0:4.0), skipmissing([1, missing]), eachsplit("a b"), pairs((a=1,)))
        c = cycle(xs)
        st = iterate(c)[2]
        for _ in 1:4
            @test Base.isdone(c, st) === false
            @test Base.isdone((x for x in c), st) === false
            st = iterate(c, st)[2]
        end
    end
    # but one that may be read only once can, and so can a type that Base doesn't know
    for xs in (F(isodd, S(1:3)), Iterators.flatten((F(isodd, S(1:3)), 1:1)), Iterators.flatten(S(1:2) for _ in 1:2),
               zip(1:3, F(isodd, S(1:3))), Unknown3614(2),
               F(isodd, Iterators.flatten((F(isodd, S(1:1)), F(isodd, 2:3)))))
        c = cycle(xs)
        @test Base.isdone(c, iterate(c)[2]) === missing
    end
    # Something that isn't a state reaches the general method
    for x in (enumerate(1:3), Iterators.accumulate(+, 1:3), enumerate(Iterators.take(1:3, 2)),
              Iterators.accumulate(+, zip(Iterators.take(1:3, 2), 1:2)), enumerate(product(Iterators.take(1:3, 2), 1:2)))
        for s in (nothing, 1, "a", (), (1,), (1, 5), (2, (5, 6)), (1, 2, 3))
            @test Base.isdone(x, s) === missing
        end
    end
    # wrappers pass on what their input says
    for wrap in (enumerate, s -> Iterators.accumulate(+, s), s -> enumerate(enumerate(s)))
        w = wrap(S(1:2))
        @test Base.isdone(w) === false
        (_, st) = iterate(w)
        @test Base.isdone(w, st) === false
        (_, st) = iterate(w, st)
        @test Base.isdone(w, st) === true && Base.isdone(w) === true
    end
    @test Base.isdone(enumerate([1])) === missing
    # Asking and zipping read no more of an input than before
    for wrap in (enumerate, s -> F(isodd, s), s -> Iterators.accumulate(+, s), s -> Iterators.take(enumerate(s), 2),
                 s -> (x for x in enumerate(s)), s -> zip(1:0, enumerate(s)))
        n = Ref(0)
        c = cycle(wrap(Counted3614(n)))
        for x in (zip(1:0, c), product(1:0, c), zip(1:0, enumerate(c)), Iterators.take(c, 0))
            Base.isdone(x)
            @test isempty(x) && iterate(x) === nothing
        end
        for x in (enumerate(c), Iterators.accumulate(+, c), enumerate(zip(c, c)), enumerate(product(c, c)))
            Base.isdone(x)
        end
        @test n[] == 0
    end
    s = S([1, 3, 5])
    c = cycle(F(isodd, s)); st = iterate(c)[2]
    @test !isempty(Iterators.rest(c, st)) && !isempty(Iterators.take(Iterators.rest(c, st), 1)) && first(s) == 3
    # `true` only if nothing that zip reads before can start the Stateful again
    for wrap in (enumerate, s -> Iterators.accumulate(+, s), s -> F(isodd, s), s -> Iterators.drop(s, 0))
        s = S(1:1)
        again(n) = ((Iterators.reset!(s); i) for i in 1:n)
        c = cycle(zip(again(2), wrap(s))); st = iterate(c)[2]
        @test Base.isdone(c, st) === missing && iterate(c, st) !== nothing
        for f in (zip, product)
            iterate(s); w = enumerate(f(again(2), enumerate(s)))
            @test Base.isdone(w) === missing && iterate(w) !== nothing
        end
        iterate(s)
        z = zip(cycle(zip(again(2), wrap(s))), 1:3); st = iterate(z)[2]
        @test length(collect(Iterators.rest(z, st))) == 2
        s = S(1:1); c = cycle(zip(1:2, wrap(s))); st = iterate(c)[2]
        @test Base.isdone(c, st) === true && iterate(c, st) === nothing
        s = S(1:1); c = cycle(zip(again(2), s)); st = iterate(c)[2]
        @test Base.isdone(c, st) === true && iterate(c, st) === nothing
    end
    # zip still asks a cycle that can't tell last, and no stream before its turn
    s = S(1:3)
    @test collect(zip(cycle(Iterators.filter(isodd, s)), 1:1)) == [(1, 1)] && first(s) == 2
    asked = Ref(false)
    lazy = enumerate(AskedIfDone3614(asked))
    @test collect(zip(1:1, lazy)) == [(1, (1, 1))]
    @test isempty(zip(1:0, lazy)) && isempty(product(1:0, lazy)) && isempty(Iterators.take(lazy, 0))
    @test isempty(zip(zip(1:0, lazy), 1:3)) && !asked[]
    z = zip(1:3, cycle(F(isodd, 1:3)))
    @test Base.isdone(z, iterate(z)[2]) === missing
    for f in (zip, product), c in (cycle(F(isodd, 1:3)), cycle("ab"), zip(cycle(1:2), cycle(F(isodd, 1:3))))
        z = f(cycle(1:2), c)
        @test Base.isdone(z, iterate(z)[2]) === false
    end
    z = zip(cycle(1:2), cycle(F(isodd, S(1:3))))
    @test Base.isdone(z, iterate(z)[2]) === missing
    # A cycle over an array that is emptied ends
    for f in (identity, v -> F(isodd, v), enumerate, v -> zip(v, 1:3), v -> cycle(F(isodd, v)))
        v = [1]; c = cycle(f(v)); st = iterate(c)[2]
        z = zip(c, cycle(1:2)); zst = iterate(z)[2]; empty!(v)
        @test Base.isdone(c, st) === true && iterate(c, st) === nothing
        @test Base.isdone(z, zst) === missing && iterate(z, zst) === nothing
    end
    for f in (v -> Iterators.flatten((v, v)), v -> product(v, 1:2)) # may hold something already read
        v = [1, 2]; c = cycle(f(v)); st = iterate(c)[2]; empty!(v)
        @test Base.isdone(c, st) === missing
    end
end

# crutcher/verne#334, crutcher/verne#361
@testset "last(::Flatten) reads from the end" begin
    v1 = Vector{Any}(undef, 3); v1[3] = [10, 20]
    v2 = Vector{Any}(undef, 3); v2[3] = 42
    @test last(Iterators.flatten(Iterators.filter(Returns(true), v1))) == 20
    @test last(Iterators.flatten(v1)) == last(Iterators.flatten((v1[3], Int[]))) == 20
    @test last(Iterators.flatten((zip(v2, 1:3),))) == (42, 3)
    @test last(Iterators.flatten((enumerate(v2),))) == (3, 42)
    @test last(Iterators.flatten(((x + 1 for x in v2),))) == 43
    # The inner iterators come from a function, which runs once for each
    calls = Int[]
    @test last(Iterators.flatten((push!(calls, i); i > 2 ? Int[] : [i, 9i]) for i in 1:4)) == 18
    @test calls == [4, 3, 2]
    @test last(Iterators.flatten((zip(1:3, 1:2), zip((), ())))) == (2, 2)
    @test_throws ArgumentError last(Iterators.flatten((zip((), ()), Int[])))
end

@testset "a product of an empty and an infinite iterator" begin
    p = product(1:0, countfrom(1))
    for q in (p, product(countfrom(1), Int[]), product((), repeated('a'), 1:2), enumerate(p), drop(p, 1), (x for x in p))
        @test length(take(q, 2)) == 0
        @test isempty(collect(take(q, 2)))
        @test length(zip(1:3, q)) == length(zip(q, 1:3)) == 0
        @test isempty(collect(zip(1:3, q)))
        @test isempty([x for x in zip(q, 1:3)])
    end
    @test length(take(product(1:2, countfrom(1)), 3)) == 3
    @test collect(take(product(1:2, countfrom(1)), 3)) == [(1, 1), (2, 1), (1, 2)]
    @test length(zip(product(1:2, countfrom(1)), 1:3)) == 3
end

# crutcher/verne#3427
struct Short3427 end
Base.length(::Short3427) = 3
Base.iterate(::Short3427, i=1) = i > 1 ? nothing : (i, i + 1)
@testset "collect an iterator with a cycle that ends" begin
    none() = Iterators.filter(isodd, [2])
    odd() = Iterators.Stateful(Iterators.filter(isodd, 1:3))
    @test collect(zip(1:3, cycle(none()))) == Tuple{Int,Int}[]
    @test (@inferred collect(zip(["a", "b"], cycle(none())))) isa Vector{Tuple{String,Int}}
    @test collect(Any, zip(1:3, cycle(none()))) == Any[]
    @test collect(zip(1:3, cycle(odd()))) == [(1, 1), (2, 3)]
    @test collect(Any, zip(1:3, cycle(odd()))) == [(1, 1), (2, 3)]
    @test map(tuple, 1:3, cycle(odd())) == [(1, 1), (2, 3)]
    @test [a for (a, _) in zip(1:3, cycle(none()))] == Int[]
    @test collect(Iterators.take((x for x in cycle(odd())), 5)) == [1, 3]
    @test collect(enumerate(zip(1:3, cycle(odd())))) == [(1, (1, 1)), (2, (2, 3))]
    @test collect(partition(zip(1:3, cycle(odd())), 1)) == [[(1, 1)], [(2, 3)]]
    # Here the function lengthens the source
    v = [1, 2]
    grow(x) = (length(v) < 9 && push!(v, x + 2); x)
    @test collect(Iterators.take(Iterators.map(grow, cycle(Iterators.Stateful(v))), 4)) == 1:4
    # No element that nobody uses is read
    @test collect(Any, zip(1:0, cycle(enumerate(Vector{Any}(undef, 1))))) == Any[]
    # A cycle leaves the number of elements open, so what a loop finds is collected
    @test collect(zip(Short3427(), cycle([1]))) == [(1, 1)]
    @test_throws ArgumentError collect(zip(Short3427(), cycle((1,))))
end

@testset "a cycle whose source another input fills or empties" begin
    fill1(a, n=2) = (begin push!(a, x); x end for x in 1:n)
    function looped(z)
        r = Any[]
        for x in z; push!(r, x); end
        return r
    end
    empties(a) = (begin x == 2 && empty!(a); x end for x in 1:3)
    # Each case makes the iterators anew, since reading them changes the source
    for make in Any[() -> (a = Int[]; zip(fill1(a), cycle(a))),
            () -> (a = Int[]; zip(map(x -> (push!(a, x); x), 1:1), cycle(a))),
            () -> (a = Int[]; zip(fill1(a), take(cycle(a), 5))),
            () -> (a = Int[]; zip(fill1(a), enumerate(cycle(a)))),
            () -> (a = Int[]; zip(fill1(a), cycle(x for x in a))),
            () -> (a = Int[]; enumerate(zip(fill1(a), cycle(a)))),
            () -> (a = Int[]; (x for x in zip(fill1(a), cycle(a)))),
            () -> (a = Int[]; take(zip(fill1(a, 3), cycle(a)), 2)),
            () -> (a = Int[]; drop(zip(fill1(a, 3), cycle(a)), 1)),
            () -> (a = [1]; zip(empties(a), cycle(a))),
            () -> (a = [1]; zip(empties(a), enumerate(cycle(a))))]
        want = looped(make())
        @test !isempty(want)
        @test collect(make()) == collect(Any, make()) == [x for x in make()] == Any[x for x in make()] == want
        @test map(identity, make()) == identity.(make()) == want
        make() isa Union{Iterators.Take,Iterators.Drop} || @test last(make()) == want[end]
        @test append!(Any[], make()) == prepend!(Any[], make()) == want
        @test foldl((r, x) -> push!(r, x), make(); init=Any[]) == want
        @test copyto!(similar(want), 1, make()) == want
        @test Set(make()) == union!(Set(), make()) == Set(want)
        @test allunique(make()) && allequal(make()) == (length(want) == 1)
        # A shape has to be known before
        length(want) > 1 && @test collect(product(make(), 1:1)) == [(x, 1) for x in want, _ in 1:1]
    end
    # A function that empties the source
    make() = (a = [1, 2]; Iterators.map(x -> (x[1] == 2 && empty!(a); x), zip(1:4, cycle(a))))
    @test collect(make()) == [x for x in make()] == Any[x for x in make()] == [(1, 1), (2, 2)]
    a = Int[]
    @test BitArray(x == y for (x, y) in zip(fill1(a), cycle(a))) == [true, true]
    # `length` doesn't say 0 where the first input may fill the source
    for f in (cycle, a -> take(cycle(a), 1), a -> cycle(x for x in a))
        a = Int[]
        z = zip(fill1(a, 1), f(a))
        @test (length(z), count(Returns(true), z)) == (1, 1)
    end
    # but it does where nothing can
    @test length(zip((x for x in 1:2), cycle(()))) == length(zip((x for x in 1:2), take(cycle(1:0), 2))) == 0
    @test length(zip(view([1, 2], 1:2), cycle(Int[]))) == 0
    # The first input writes what the cycle reads
    for f in (last, z -> Iterators.nth(z, 2), z -> last(x for x in z), z -> last(enumerate(z))[2])
        io = Base.BufferStream()
        p = (begin println(io, "l$i"); i end for i in 1:2)
        t = @async f(zip(p, cycle(eachline(io))))
        done = timedwait(() -> istaskdone(t), 60) === :ok
        close(io)
        @test done && fetch(t) == (2, "l2")
    end
end

struct NoEOF3427 <: IO end
Base.eof(::NoEOF3427) = error("asked")
struct CycleSource; n::Int; end
Base.length(c::CycleSource) = c.n
Base.iterate(c::CycleSource, i=1) = i > c.n ? nothing : (i, i + 1)
# crutcher/verne#332
@testset "nth(::Zip) reads one row where it can" begin
    v = Vector{Any}(undef, 2); v[2] = 42
    nth = Iterators.nth
    @test nth(zip(v, cycle((1, 2))), 2) === (42, 2)
    @test nth(zip(v, Iterators.repeated(9)), 2) === (42, 9)
    for n in (UInt(2), 0x02, big(2))
        @test nth(zip(v, cycle([1, 2])), n) === (42, 2)
        @test nth(zip((1, 2, 3), cycle(5:7), 1.0:3.0), n) === (2, 6, 2.0)
    end
    @test nth(zip(1:10^17, cycle((10, 20))), 10^17) === (10^17, 20) # one step, not 10^17
    for z in (zip((1, 2), cycle(1:3)), zip(1:9, cycle(())), zip([1, 2], Iterators.repeated(1))), n in (0, 3, UInt(3))
        @test_throws BoundsError nth(z, n)
    end
end

# crutcher/verne#3427, after JuliaLang/julia#54187
@testset "the size of a cycle is unknown" begin
    U, L = Base.SizeUnknown(), Base.HasLength()
    @test Base.IteratorSize(cycle(1:3)) == Base.IteratorSize(cycle(1:0)) == U
    @test Base.IteratorSize(cycle(7)) == Base.IteratorSize(cycle(countfrom(1))) == Base.IsInfinite()
    @test (@inferred collect(cycle(1:0))) == Int[]
    @test_throws MethodError collect(cycle(CycleSource(0)))
    @test collect(cycle(Iterators.Stateful(1:3))) == 1:3
    @test collect(enumerate(cycle(Int[]))) == Tuple{Int,Int}[]
    @test [2x for x in cycle(Int[])] == Int[]
    # one that starts again and again must not fill the memory
    # also if its iterator's own size is unknown, or it isn't one of Base's
    for x in (1:3, [1, 2], (1, 2), "ab", Iterators.filter(isodd, 1:3), Iterators.takewhile(<(9), countfrom(1)),
            CycleSource(2), cycle(1:2)), f in (identity, enumerate, c -> (y for y in c), c -> drop(c, 1),
            c -> partition(c, 2), c -> Iterators.accumulate((a, b) -> b, c))
        @test_throws MethodError collect(f(cycle(x)))
        @test_throws MethodError collect(Any, f(cycle(x)))
        @test_throws MethodError Any[y for y in f(cycle(x))]
    end
    @test_throws ArgumentError BitArray(cycle([true]))
    @test_throws ArgumentError BitVector(cycle((true, false)))
    @test BitArray(cycle(Bool[])) == Bool[] == Bool[x for x in cycle(Bool[])]
    # beside something finite the length counts as before
    for wrap in (identity, enumerate, c -> (y for y in c), c -> drop(c, 1), c -> partition(c, 2),
            Iterators.Stateful, c -> Iterators.accumulate((a, b) -> b, c), c -> product(1:2, c))
        c = wrap(cycle(1:3))
        @test Base.IteratorSize(zip(1:4, c)) == Base.IteratorSize(take(c, 4)) == L
        @test (@inferred length(zip(1:4, c))) == length(collect(zip(1:4, wrap(cycle(1:3))))) == 4
        @test (@inferred length(take(c, 4))) == length(collect(take(wrap(cycle(1:3)), 4))) == 4
    end
    @test length(zip(1:3, cycle(Int[]))) == length(take(cycle(Int[]), 3)) == 0
    @test last(zip(1:3, cycle((1, 2)))) == (3, 1)
    # `take` has a length, so a product with it has a shape, whatever the cycle runs over
    for (x, T) in ((Iterators.filter(isodd, 1:5), Int), ((y for y in 1:5 if isodd(y)), Int),
                   (CycleSource(3), Any), (cycle([1, 3, 5]), Int))
        @test Base.IteratorSize(take(cycle(x), 2)) == Base.HasLength()
        m = @inferred collect(product(1:2, take(cycle(x), 4)))
        @test m isa Matrix{Tuple{Int,T}}
        @test m == [(i, j) for i in 1:2, j in collect(take(cycle(x), 4))]
    end
    @test collect(product(1:2, take(cycle(Iterators.Stateful(1:5)), 3))) == [(i, j) for i in 1:2, j in 1:3]
    @test_throws ArgumentError collect(product(1:2, take(cycle(Iterators.Stateful(1:2)), 3)))
    # an input that has ended decides, and an open stream isn't asked
    function done_at_once(f)
        b = Base.BufferStream()
        t = @async f(eachline(b))
        yield()
        done = istaskdone(t)
        close(b)
        return done, fetch(t)
    end
    @test done_at_once(x -> length(zip((), cycle(x)))) == (true, 0)
    @test done_at_once(x -> isempty(zip((), cycle(enumerate(x))))) == (true, true)
    @test done_at_once(x -> isempty(zip(1:0, cycle(enumerate(x))))) == (true, true)
    @test isempty(zip(1:0, cycle(enumerate(eachline(NoEOF3427())))))
    @test done_at_once(x -> length(zip(cycle(enumerate(x)), 1:2, Int[]))) == (true, 0)
    @test done_at_once(x -> length(zip(take(cycle(x), 2), ()))) == (true, 0)
    @test done_at_once(x -> collect(zip((), cycle(enumerate(x))))) == (true, Union{}[])
    @test done_at_once(x -> isempty(zip((), cycle(Iterators.accumulate(*, x))))) == (true, true)
    @test @inferred(length(zip(1:0, cycle(1:3), big(1):big(3)))) isa BigInt
end

struct ZipLengthProbe end
const zip_length_queries = Int[]
function Base.length(v::Vector{ZipLengthProbe})
    n = first(size(v))
    push!(zip_length_queries, n)
    return n
end
@testset "zip length preserves query order and reuses product sizes" begin
    a, b = fill(ZipLengthProbe(), 2), fill(ZipLengthProbe(), 3)
    empty!(zip_length_queries)
    @test length(zip(a, b)) == 2
    @test zip_length_queries == [3, 2]
    empty!(zip_length_queries)
    @test length(zip(product(a), product(b))) == 2
    @test size(zip(a, 1:0)) == (0,)
    @test isempty(zip_length_queries)
end

struct ZipTraitProbe end
const zip_trait_calls = Symbol[]
Base.IteratorSize(::Type{Vector{ZipTraitProbe}}) =
    (push!(zip_trait_calls, :trait); Base.HasLength())
Base.length(v::Vector{ZipTraitProbe}) =
    (push!(zip_trait_calls, :length); first(size(v)))
Base.length(p::Iterators.ProductIterator{Tuple{Vector{ZipTraitProbe}}}) =
    (push!(zip_trait_calls, :product); length(only(p.iterators)))
@testset "zip respects element-specific vector traits and product methods" begin
    v = [ZipTraitProbe()]
    empty!(zip_trait_calls)
    @test length(zip(v, 1:3)) == 1
    @test zip_trait_calls == [:trait, :length]
    empty!(zip_trait_calls)
    @test length(zip(product(v), 1:3)) == 1
    @test zip_trait_calls == [:trait, :product, :length]
    empty!(zip_trait_calls)
    @test length(zip(product(v, v), 1:3)) == 1
    @test zip_trait_calls == [:trait, :trait, :trait, :length, :trait, :length]
end

struct EmptyPeer3626 end
Base.isempty(::Vector{EmptyPeer3626}) = error("unnecessary isempty on peer")
Base.isassigned(::Base.GenericMemoryRef{:not_atomic,EmptyPeer3626}) = error("unnecessary isassigned on peer")
Base.isempty(::Iterators.Stateful{Vector{EmptyPeer3626},S}) where S = error("unnecessary isempty on Stateful")

@testset "testing a cached element does not call a peer's isempty method" begin
    for f in (zip, product)
        v = [EmptyPeer3626()]
        @test isempty(f(v, Iterators.Stateful(1:0)))
        @test !isempty(f(v, Iterators.Stateful(1:1)))
        @test !isempty(f(1:2, Iterators.Stateful(v)))
    end
end

# How often the methods of somebody's own type are called
const own_calls = Dict{Symbol,Int}()
own_call(s) = (own_calls[s] = get(own_calls, s, 0) + 1)
struct OwnVector <: AbstractVector{Int}; n::Int; end # with nothing but what an array needs
struct OwnFull <: AbstractVector{Int}; n::Int; end
struct OwnLength; n::Int; end
struct OwnShape; n::Int; end
for T in (OwnVector, OwnFull, OwnLength, OwnShape)
    @eval Base.size(x::$T) = (own_call(:size); (x.n,))
    T <: AbstractVector && @eval Base.getindex(x::$T, i::Int) = i
    T === OwnVector && continue
    @eval Base.length(x::$T) = (own_call(:length); x.n)
    @eval Base.axes(x::$T) = (own_call(:axes); (Base.OneTo(x.n),))
    @eval Base.iterate(x::$T, i=1) = (own_call(:iterate); i > x.n ? nothing : (i, i + 1))
    @eval Base.IteratorSize(::Type{$T}) = (own_call(:IteratorSize); $(T === OwnLength ? Base.HasLength() : Base.HasShape{1}()))
    @eval Base.eltype(::Type{$T}) = Int
end
struct OwnStream; itr::Iterators.Stateful; n::Int; end
Base.length(x::OwnStream) = x.n
Base.iterate(x::OwnStream, s...) = iterate(x.itr, s...)
@testset "zip, enumerate and cycle ask somebody's own type no more than needed" begin
    wraps = Dict("zip" => x -> zip(x, 1:2), "zip, twice" => x -> zip(x, x), "zip, tuple" => x -> zip(x, [1, 2], (1, 2, 3)),
                 "enumerate" => enumerate, "enumerate of a zip" => x -> enumerate(zip(x, 1:2)),
                 "cycle" => cycle, "cycle in a zip" => x -> zip(1:3, cycle(x)))
    # The most calls of length, size, axes, IteratorSize and iterate, for each of the functions
    # below, with two elements and with none. These are the counts from before the changes to
    # cycles. Only a cycle in a zip has more (*): its length has to ask once whether the source
    # is empty, and `last` reads the rows, since a source needn't give the same again. An array
    # is asked for its axes there, since it may lack a usable `length` or `size`.
    funs = (length, size, axes, collect, last, isempty)
    for (name, T, two, none) in [
            ("zip", OwnVector, "01000 01000 01000 02000 02000 01000", "01000 01000 01000 02000 01000 01000"),
            ("zip", OwnFull, "10010 01000 00100 00113 10120 00001", "10010 01000 00100 00111 10020 00001"),
            ("zip", OwnLength, "10010 01000 00100 10023 10032 00001", "10010 01000 00100 10021 10020 00001"),
            ("zip", OwnShape, "10010 01000 00100 00113 10032 00001", "10010 01000 00100 00111 10020 00001"),
            ("zip, twice", OwnVector, "02000 02000 02000 04000 04000 02000", "02000 02000 02000 03000 02000 01000"),
            ("zip, twice", OwnFull, "20020 02000 00200 00225 20240 00002", "20020 02000 00200 00221 20040 00001"),
            ("zip, twice", OwnLength, "20020 02000 00200 20045 20064 00002", "20020 02000 00200 20041 20040 00001"),
            ("zip, twice", OwnShape, "20020 02000 00200 00225 20064 00002", "20020 02000 00200 00221 20040 00001"),
            ("zip, tuple", OwnVector, "01000 01000 01000 02000 02000 01000", "01000 01000 01000 02000 01000 01000"),
            ("zip, tuple", OwnFull, "10010 01000 00100 10023 10120 00001", "10010 01000 00100 10021 10020 00001"),
            ("zip, tuple", OwnLength, "10010 01000 00100 10023 10032 00001", "10010 01000 00100 10021 10020 00001"),
            ("zip, tuple", OwnShape, "10010 01000 00100 10023 10032 00001", "10010 01000 00100 10021 10020 00001"),
            ("enumerate", OwnVector, "01000 01000 01000 02000 02000 01000", "01000 01000 01000 02000 02000 01000"),
            ("enumerate", OwnFull, "10000 01000 01000 01013 10100 00001", "10000 01000 01000 01011 10100 00001"),
            ("enumerate", OwnLength, "10000 01000 01000 10013 10000 00001", "10000 01000 01000 10011 10000 00001"),
            ("enumerate", OwnShape, "10000 01000 01000 01013 10000 00001", "10000 01000 01000 01011 10000 00001"),
            ("enumerate of a zip", OwnVector, "01000 01000 01000 02000 03000 01000", "01000 01000 01000 02000 02000 01000"),
            ("enumerate of a zip", OwnFull, "10010 01000 01000 01013 20130 00001", "10010 01000 01000 01011 20030 00001"),
            ("enumerate of a zip", OwnLength, "10010 01000 01000 10023 20042 00001", "10010 01000 01000 10021 20030 00001"),
            ("enumerate of a zip", OwnShape, "10010 01000 01000 01013 20042 00001", "10010 01000 01000 01011 20030 00001"),
            ("cycle", OwnVector, "00000 00000 00000 - - 01000", "00000 00000 00000 - - 01000"),
            ("cycle", OwnFull, "00000 00000 00000 - - 00001", "00000 00000 00000 - - 00001"),
            ("cycle", OwnLength, "00000 00000 00000 - - 00001", "00000 00000 00000 - - 00001"),
            ("cycle", OwnShape, "00000 00000 00000 - - 00001", "00000 00000 00000 - - 00001"),
            ("cycle in a zip", OwnVector, "01000* 00000 00000 02000 02000 01000", "01000* 00000 00000 01000 01000 01000"),
            ("cycle in a zip", OwnFull, "00100* 00000 00000 00004 00004* 00001", "00100* 00000 00000 00001 00001* 00001"),
            ("cycle in a zip", OwnLength, "10010* 00000 00000 00004 00004* 00001", "10010* 00000 00000 00001 00001* 00001"),
            ("cycle in a zip", OwnShape, "10010* 00000 00000 00004 00004* 00001", "10010* 00000 00000 00001 00001* 00001"),]
        for (n, limits) in (2 => two, 0 => none), (f, limit) in zip(funs, split(limits))
            limit == "-" && continue
            z = wraps[name](T(n))
            empty!(own_calls)
            try f(z) catch end
            calls = [get(own_calls, s, 0) for s in (:length, :size, :axes, :IteratorSize, :iterate)]
            @test all(calls .<= parse.(Int, collect(strip(limit, '*'))))
        end
    end
    # A length that says more than the source gives the second time
    z = zip(1:5, cycle(OwnStream(Iterators.Stateful([1, 2]), 2)))
    @test last(z) == (2, 2)
end

@testset "a product whose factor another input of a zip starts again" begin
    for f in Any[(g, s) -> zip(g, product(s, 1:2)), (g, s) -> zip(1:3, g, product(s, 1:2)),
                 (g, s) -> zip(g, take(product(s, 1:2), 9)), (g, s) -> zip(g, zip(product(s, 1:2)))]
        s = Iterators.Stateful(1:1)
        @test count(Returns(true), f((begin Iterators.reset!(s, 1:1); i end for i in 1:3), s)) == 3
    end
    # Nothing is lost where nothing starts it again
    for f in (identity, enumerate, x -> zip(x))
        s = Iterators.Stateful(1:9)
        @test length(collect(zip(f(s), product(Iterators.Stateful(1:1), 1:2)))) == 1
        @test collect(s) == 2:9
    end
end

@testset "an empty input decides the length beside a cycle of an open stream" begin
    function open_length(f, empty)
        io = Base.BufferStream()
        t = @async f(empty, Iterators.cycle(eachline(io)))
        done = timedwait(() -> istaskdone(t), 20.0) === :ok
        close(io)
        return done ? fetch(t) : :waits
    end
    @testset for empty in (Set{Int}(), Dict{Int,Int}(), "", Iterators.take(1:5, 0), (), Int[], 1:0)
        @test open_length((x, c) -> length(zip(x, c)), empty) == 0
        @test open_length((x, c) -> length(zip(c, x)), empty) == 0
        @test open_length((x, c) -> length(Iterators.product(x, Iterators.take(c, 0))), empty) == 0
    end
end

@testset "nth and last of a zip read only the row asked for" begin
    v = Vector{Any}(undef, 2)
    v[2] = 42
    for (x, y) in ((Iterators.take(1:5, 3), 2), (Iterators.cycle("ab"), 'b'), (Iterators.cycle((1, 2)), 2), ("ab", 'b'),
                   (enumerate("ab"), (2, 'b')), (Iterators.drop(1:5, 1), 3), ((2i for i in 1:2), 4), (Iterators.Stateful(1:3), 2))
        @test Iterators.nth(zip(v, deepcopy(x)), 2) === (42, y)
        @test Iterators.nth(zip(deepcopy(x), view(v, 1:2)), 2) === (y, 42)
    end
    @test last(zip(v, Iterators.take(1:5, 2))) === (42, 2)
    @test last(zip(v, Iterators.cycle("ab"))) === (42, 'b')
    # not one row after the other
    n = typemax(Int) - 1
    @test Iterators.nth(zip(1:n, Iterators.cycle("ab")), n) === (n, 'b')
    @test_throws BoundsError Iterators.nth(zip(v, Iterators.take(1:5, 3)), 3)
    calls = 0
    @test_throws BoundsError Iterators.nth(zip(v, (calls += 1 for i in 1:3)), 3)
    @test calls == 0
    @test_throws BoundsError Iterators.nth(zip([1, 2], Iterators.cycle("")), 1)
end

@testset "last of a flatten calls a function once for each element" begin
    calls = Int[]
    @test last(Iterators.flatten((push!(calls, i); i == 5 ? Int[] : [i]) for i in 1:2:5)) == 3
    @test calls == [5, 3]
    v = Vector{Any}(undef, 3)
    v[3] = 42
    @test last(Iterators.flatten((zip(1:2:5, v),))) === (5, 42)
    @test last(Iterators.flatten((view(v, 1:3), ()))) === 42
    @test last(Iterators.flatten((Iterators.product(1:2, v),))) === (2, 42)
    # steps that can't be negated
    @test last(Iterators.flatten((typemax(Int):typemin(Int):typemin(Int),))) == -1
    @test last(Iterators.flatten((0:0xff:300,))) == 255
end

@testset "types where the type of an argument is only partly known" begin
    P, Z = Iterators.ProductIterator, Iterators.Zip
    @test Base.infer_return_type(size, Tuple{P}) <: Tuple
    @test Base.infer_return_type(size, Tuple{P{<:Tuple{Vector{Int},Any}}}) <: Tuple{Int,Vararg}
    @test Base.infer_return_type(axes, Tuple{P}) <: Tuple
    @test Base.infer_return_type(isempty, Tuple{P}) === Bool
    @test Base.infer_return_type(isempty, Tuple{Z{<:Tuple{Vector{Int},Any}}}) === Bool
    @test Base.infer_return_type(isempty, Tuple{Iterators.Enumerate}) === Bool
    @test Base.infer_return_type(isempty, Tuple{Iterators.Accumulate}) === Bool
    for T in (Iterators.Enumerate, Iterators.Accumulate, Iterators.Cycle, Iterators.Take{Vector{Int}})
        @test Base.infer_return_type(Base.isdone, Tuple{T,Any}) <: Union{Bool,Missing}
    end
    @test Base.infer_return_type(last, Tuple{Z{<:Tuple{Vector{Int},Any}}}) <: Tuple{Int,Any}
    dropped(x, m, n) = Iterators.drop(Iterators.drop(x, m), n)
    for x in (Iterators.countfrom(1), Iterators.filter(isodd, 1:5), Iterators.Stateful(1:5), Iterators.cycle([1]))
        @test Base.infer_return_type(dropped, Tuple{typeof(x),Int,Int}) === Iterators.Drop{typeof(x)}
    end
end

@testset "last of a zip beside a cycle reads nothing behind the shortest input" begin
    for f in (last, z -> last(enumerate(z))[2])
        s = Iterators.Stateful(Iterators.countfrom(1))
        z = zip(enumerate(Iterators.take(s, 3)), 1:2, Iterators.cycle([9]))
        @test f(z) == ((2, 2), 2, 9)
        @test first(s) == 3
    end
end

# An array with states of its own: byte offsets
struct ByteCell
    id::Int
end
function Base.iterate(v::Vector{ByteCell}, offset::Int=0)
    i = div(offset, sizeof(ByteCell)) + 1
    i > length(v) && return nothing
    return v[i], offset + sizeof(ByteCell)
end
@testset "zip asks an array with states of its own whether it has ended" begin
    v = [ByteCell(1), ByteCell(2)]
    @test [x.id + y for (x, y) in zip(v, Iterators.Stateful(3:4))] == [4, 6]
    @test [x.id + y for (y, x) in zip(Iterators.Stateful(3:4), v)] == [4, 6]
    s = Iterators.Stateful(3:9)
    @test length(collect(zip(v, s))) == 2
    @test collect(s) == 5:9
    x, y = Iterators.nth(zip(v, (i for i in 3:4)), 2)
    @test (x.id, y) == (2, 4)
end

struct CountedCell end
const counted_cell_calls = Ref(0)
function Base.iterate(v::Vector{CountedCell}, i::Int=0)
    counted_cell_calls[] += 1
    return 8length(v) <= i ? nothing : (v[i ÷ 8 + 1], i + 8)
end

@testset "zip with a Stateful asks an array with states of its own as often as before" begin
    v = fill(CountedCell(), 3)
    for (n, asked) in ((3, 3), (2, 2), (4, 4)), f in (s -> zip(v, s), s -> zip(s, v))
        counted_cell_calls[] = 0
        s = Iterators.Stateful(1:n)
        @test length(collect(f(s))) == min(n, 3)
        @test counted_cell_calls[] == asked
        @test length(collect(s)) == max(n - 3, 0)
    end
    # An enumerate doesn't say what its Stateful has. No element of it is lost.
    s = Iterators.Stateful(1:4)
    @test length(collect(zip(enumerate(s), v))) == 3
    @test collect(s) == [4]
end

mutable struct CountsDone
    calls::Int
end
Base.length(::CountsDone) = 2
Base.iterate(::CountsDone, i=1) = i > 2 ? nothing : (i, i + 1)
Base.isdone(x::CountsDone, i=1) = (x.calls += 1; i > 2)
@testset "isdone of a product asks a factor once" begin
    for (f, asked) in ((x -> Iterators.product(x), 1), (x -> Iterators.product(x, 1:2), 1), (x -> Iterators.product(1:2, x), 0))
        x = CountsDone(0)
        p = f(x)
        _, state = iterate(p)
        x.calls = 0
        @test Base.isdone(p, state) !== true
        @test x.calls == asked
        z = zip(p, Iterators.cycle((0,)))
        _, state = iterate(z)
        x.calls = 0
        @test Base.isdone(z, state) !== true
        @test x.calls == asked
    end
end

# Many iterators have only `iterate`, though the default size says that they have a length.
struct OnlyIterates end
Base.iterate(::OnlyIterates, i=1) = i > 3 ? nothing : (i, i + 1)
@testset "a cycle beside a finite input doesn't ask its source for a length" begin
    c = Iterators.cycle(OnlyIterates())
    @testset for w in (identity, enumerate, x -> (y for y in x), x -> Iterators.accumulate(+, x), x -> Iterators.cycle(x), x -> Iterators.drop(x, 0),
                       x -> zip(x), x -> Iterators.product(x), x -> Iterators.rest(x, 1))
        for x in (Iterators.cycle(w(OnlyIterates())), w(c))
            @test length(zip((1, 2), x)) == 2
            @test length(zip(x, 1:2)) == 2
            @test length(collect(zip(1:2, x))) == 2
            @test last(zip(1:2, x))[1] == 2
            @test !isempty(zip(1:2, x))
            @test length(Iterators.take(x, 2)) == 2
        end
    end
    @test length(Iterators.take(c, 4)) == 4
    @test collect(Iterators.take(c, 4)) == [1, 2, 3, 1]
    @test size(Iterators.product(1:2, Iterators.take(c, 4))) == (2, 4)
    @test size(collect(Iterators.product(1:2, Iterators.take(c, 4)))) == (2, 4)
    @test_throws MethodError collect(c)
    # What Base knows to be empty ends the zip
    @testset for x in (Int[], (), "", Set(), Dict(), Iterators.Stateful(1:0), Core.svec(), skipmissing([]), 1:0, pairs([]), keys(Dict()),
                       enumerate([]), Iterators.partition([], 2), (i for i in []), Iterators.product(1:2, []), Iterators.drop([1], 1))
        @test length(zip((1, 2), Iterators.cycle(x))) == 0
    end
end

@testset "a length that wraps or overflows isn't taken for zero" begin
    T = typemax(Int)
    g() = (x for x in 1:10)
    P = Iterators.product(1:2, 1:T)
    @testset for x in (typemin(Int):T, UInt(0):typemax(UInt), CartesianIndices((T, T)), P, Iterators.partition(P, 2),
                       Iterators.drop(typemin(Int):T, 1), Iterators.drop(P, 1), enumerate(typemin(Int):T))
        @test_throws MethodError collect(Iterators.cycle(x))
        @test length(zip(1:3, Iterators.cycle(x), g())) == 3
    end
    @testset for (x, y) in (0:T => 1, typemin(Int):T => typemin(Int) + 1, UInt(0):typemax(UInt) => UInt(1), P => (2, 1),
                            Iterators.drop(0:T, 1) => 2, Iterators.drop(P, 1) => (1, 2), Iterators.partition(P, 2) => [(1, 2), (2, 2)])
        @test Iterators.nth(zip(x, g()), 2) == (y, 2)
    end
    # Where the length fits, no function is called in vain
    calls = Ref(0)
    @testset for x in (1:2, Iterators.drop(1:3, 1), Iterators.partition(1:3, 2), Iterators.product(1:1, 1:2))
        @test_throws BoundsError Iterators.nth(zip((calls[] += 1 for _ in 1:5), x), 3)
        @test calls[] == 0
    end
    @test size(Iterators.product(P, Iterators.take(Iterators.cycle(Int[]), 3), g())) == (2, T, 3, 10)
end

struct EmptyVectorElement
    x::Int
end
Base.iterate(::Vector{EmptyVectorElement}) = nothing
@testset "isempty of a zip goes through an array's own iterate" begin
    v = [EmptyVectorElement(1)]
    @test isempty(zip(v, Iterators.Stateful([1])))
    @test isempty(Iterators.product(v, Iterators.Stateful([1])))
end

@testset "last of a flatten reads a cycle, a pair and the like from the end" begin
    v = Vector{Any}(undef, 2)
    v[2] = 42
    @test last(flatten((cycle(v),))) == 42
    @test last(flatten((product(cycle(v), [10, 20]),))) == (42, 20)
    @testset for (x, y) in (Iterators.reverse("ab") => 'a', Iterators.reverse((1, 2)) => 1, (1 => 2) => 2, repeated(1) => 1, 7 => 7, 'c' => 'c')
        @test last(flatten((product(x, v),))) == (y, 42)
    end
end

mutable struct AskedIO <: IO
    asked::Int
end
Base.eof(io::AskedIO) = (io.asked += 1; true)
@testset "a length never waits for a stream (provisional, crutcher/verne#3885)" begin
    lengths(x) = (length(zip((1, 2), cycle(x))), length(take(cycle(x), 2)), size(product(1:2, take(cycle(x), 2))),
        length(enumerate(zip(cycle(x), (1, 2)))), length(zip((1, 2), cycle(Iterators.map(identity, enumerate(x))))))
    full, none = (2, 2, (2, 2), 2, 2), (0, 0, (2, 0), 0, 0)
    # closes the pipe if the answer takes too long, so that a wait ends
    function within(f, p)
        t = @async f()
        ok = timedwait(() -> istaskdone(t), 60) === :ok
        ok || close(p)
        return ok ? fetch(t) : :waits
    end
    @testset for each in (eachline, io -> readeach(io, UInt8)), wrap in (identity, io -> IOContext(io, :a => 1))
        p = Pipe()
        Base.link_pipe!(p; reader_supports_async=true, writer_supports_async=true)
        x = each(wrap(p))
        @test within(() -> lengths(x), p) == full
        write(p, "a\nb\n")
        @test within(() -> lengths(x), p) == full
        close(p.in)
        @test within(() -> lengths(x), p) == full
        @test within(() -> length(collect(zip((1, 2), cycle(x)))), p) == 2
        read(p)
        @test lengths(x) == none
        # the writer has gone, but no one has read the end yet: the length is as for an open pipe, and what is collected is right
        p = Pipe()
        Base.link_pipe!(p; reader_supports_async=true, writer_supports_async=true)
        close(p.in)
        x = each(wrap(p))
        @test within(() -> lengths(x), p) == full
        @test within(() -> isempty(collect(zip((1, 2), cycle(x)))), p) === true
        @test lengths(x) == none
        @test isempty(collect(take(cycle(x), 2))) && isempty([y for y in zip((1, 2), cycle(x))])
        close(p)
        for f in (x -> collect(take(cycle(x), 2)), x -> [y for y in zip((1, 2), cycle(x))], x -> map(tuple, (1, 2), cycle(x)),
                x -> collect(enumerate(zip(cycle(x), (1, 2)))), x -> append!(Any[], zip((1, 2), cycle(x))))
            p = Pipe()
            Base.link_pipe!(p; reader_supports_async=true, writer_supports_async=true)
            close(p.in)
            @test within(() -> isempty(f(each(wrap(p)))), p) === true
            close(p)
        end
    end
    b = Base.BufferStream()
    @test within(() -> lengths(eachline(b)), b) == full
    write(b, "a\n")
    close(b)
    @test lengths(eachline(b)) == full
    c = Channel{Int}(1)
    @test within(() -> lengths(c), c) == full
    close(c)
    @test lengths(eachline(IOBuffer())) == lengths(eachline(devnull)) == none
    mktemp() do path, io
        write(io, "a\n")
        seekstart(io)
        @test lengths(eachline(io)) == full
        @test position(io) == 0
        seekend(io)
        @test lengths(eachline(io)) == none
    end
    io = AskedIO(0)
    @test lengths(eachline(io)) == full
    @test io.asked == 0
end

@testset "last of a flatten reads reversed pairs and the like from the end" begin
    v = Vector{Any}(undef, 2)
    v[2] = 42
    for (x, y) in ((Iterators.reverse(pairs([1, 2])), 1 => 1), (Iterators.reverse(enumerate([1, 2])), (1, 1)),
                   (Iterators.reverse(pairs((a=1, b=2))), :a => 1), (Iterators.repeated(7, 2), 7))
        @test last(Iterators.flatten((Iterators.product(x, v),))) == (y, 42)
        @test last(Iterators.flatten((Iterators.product(v, x),))) == (42, y)
        @test last(Iterators.flatten((x, Int[]))) == y
    end
    @test_throws ArgumentError last(Iterators.flatten((Iterators.reverse(enumerate(Int[])), Iterators.repeated(7, 0))))
end

@testset "a length that overflows isn't asked to see whether a product is empty" begin
    w = Iterators.partition(typemin(Int):typemax(Int), 1)
    for p in (Iterators.product(w, 1:2), Iterators.product(1:2, w))
        d = Iterators.drop(p, 1)
        @test length(Iterators.take(Iterators.cycle(d), 5)) == 5
        @test_throws MethodError collect(Iterators.cycle(d))
        @test length(Iterators.take(Iterators.cycle(Iterators.product(d, 1:0)), 5)) == 0
    end
    for n in 0:7
        d = Iterators.drop(Iterators.product(1:2, [1, 2, 3]), n)
        @test length(Iterators.take(Iterators.cycle(d), 5)) == (n < 6 ? 5 : 0)
    end
end

struct NoLengthVector <: AbstractVector{Int}
    n::Int
end
Base.size(v::NoLengthVector) = (v.n,)
Base.length(::NoLengthVector) = error("no length")
Base.getindex(::NoLengthVector, i::Int) = i

@testset "a cycle asks an array only for its size" begin
    for k in 0:2, n in 0:5
        v = NoLengthVector(k)
        @test length(zip(1:3, Iterators.cycle(v))) == (k == 0 ? 0 : 3)
        for p in (Iterators.product(v, 1:2), Iterators.product([1, 2], v))
            c = Iterators.cycle(Iterators.drop(p, n))
            @test length(Iterators.take(c, 5)) == (n < 2k ? 5 : 0)
        end
    end
end

struct Countdown
    n::Int
end
Base.length(x::Countdown) = x.n
Base.iterate(x::Countdown, i=x.n) = i < 1 ? nothing : (i, i - 1)
Base.iterate(x::Iterators.Reverse{Countdown}, i=1) = i > x.itr.n ? nothing : (i, i + 1)

@testset "last of a flatten reverses an iterator that a package can reverse" begin
    v = Vector{Any}(undef, 2)
    v[2] = 42
    @test last(Iterators.flatten((Iterators.product(v, Countdown(3)),))) == (42, 1)
    @test last(Iterators.flatten((Iterators.product(v, enumerate(Countdown(3))),))) == (42, (3, 1))
    @test last(Iterators.flatten((Iterators.reverse(Countdown(3)), Int[]))) == 3
end

struct IndexLog <: AbstractVector{Int}; log::Vector{Int}; end
Base.size(::IndexLog) = (3,)
Base.getindex(a::IndexLog, i::Int) = (push!(a.log, i); i)
@testset "nth and last of a zip skip what comes before" begin
    g() = (i for i in 1:2)
    a = Vector{Tuple{String}}(undef, 2); a[2] = ("b",)
    m = Matrix{String}(undef, 1, 2); m[1, 2] = "b"
    v = Vector{String}(undef, 2); v[2] = "b"
    for (x, y) in (a => ("b",), PermutedDimsArray(m, (2, 1)) => "b", view(v, :) => "b", reshape(v, 1, 2) => "b", v => "b")
        @test Iterators.nth(zip(x, g()), 2) == last(zip(x, g())) == (y, 2)
        @test Iterators.nth(zip(g(), x), 2) == last(zip(g(), x)) == (2, y)
    end
    @test Iterators.nth(zip(Iterators.cycle(v), g()), 2) == ("b", 2)
    @test last(zip(v, Iterators.cycle(view([1, 2], :)))) == ("b", 2)
    # An input can fill those behind it
    fill1(q) = (push!(q, i)[end] for i in 1:1)
    for f in (first, last, Iterators.nth(1))
        q = Int[]; f === last || @test f(zip(fill1(q), q)) == (1, 1)
        q = Int[]; @test f(zip(fill1(q), Iterators.take(Iterators.cycle(q), 1))) == (1, 1)
        q = Int[]; @test f(zip(fill1(q), Iterators.partition(Iterators.take(Iterators.cycle(q), 1), 1))) == (1, [1])
    end
    p = IndexLog(Int[]); w = view(["a", "b", "c"], p); empty!(p.log)
    @test last(zip(w, (i for i in 1:3))) == ("c", 3)
    @test p.log == [3]
end

struct PackageReverse; n::Int; end
Base.length(b::PackageReverse) = b.n
Base.iterate(b::PackageReverse, i=1) = i > b.n ? nothing : (i, i + 1)
Iterators.reverse(b::PackageReverse) = b.n:-1:1
struct PackageReverseNoLength; end
Base.iterate(::PackageReverseNoLength, i=1) = i <= 2 ? (i, i + 1) : nothing
Base.IteratorSize(::Type{PackageReverseNoLength}) = Base.SizeUnknown()
Iterators.reverse(::PackageReverseNoLength) = 2:-1:1
@testset "last of a flatten with a reverse of a package's own" begin
    x, y = PackageReverse(2), PackageReverseNoLength()
    for (it, v) in (Iterators.product(x, 1:1) => (2, 1), enumerate(x) => (2, 2), enumerate(y) => (2, 2), zip(x, x) => (2, 2), x => 2, y => 2)
        @test last(Iterators.flatten((it,))) == v
    end
    calls = Ref(0)
    @test last(Iterators.flatten(Iterators.flatten(((calls[] += 1; (i,)),) for i in 1:3))) == 3
    @test calls[] == 1
end

struct OnlyAxes <: AbstractVector{Int}; end
Base.axes(::OnlyAxes) = (Base.IdentityUnitRange(0:1),)
Base.length(::OnlyAxes) = 2
Base.getindex(a::OnlyAxes, i::Int) = i
struct HugeGrid <: AbstractMatrix{Int}; n::Int; end
Base.size(g::HugeGrid) = (widen(typemax(Int32)) + 1, g.n)
Base.length(g::HugeGrid) = prod(Int128.(size(g)))
Base.getindex(::HugeGrid, i::Int, j::Int) = i
@testset "a take of a cycle asks an array for its axes" begin
    t = Iterators.take(Iterators.cycle(OnlyAxes()), 3)
    @test length(t) == 3 && collect(t) == [0, 1, 0]
    if Sys.WORD_SIZE == 64
        @test length(Iterators.take(Iterators.cycle(Iterators.drop(HugeGrid(2^32), 1)), 3)) == 3
        @test length(Iterators.take(Iterators.cycle(Iterators.drop(HugeGrid(2^33), 1)), 3)) == 3
        @test length(Iterators.take(Iterators.cycle(Iterators.drop(Iterators.product(HugeGrid(2^33), 1:2), 1)), 3)) == 3
    end
    @test isempty(Iterators.take(Iterators.cycle(Iterators.drop(zeros(3, 2), 6)), 3))
    @test length(Iterators.take(Iterators.cycle(Iterators.drop(zeros(3, 2), 5)), 3)) == 3
end

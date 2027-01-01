# This file is a part of Julia. License is MIT: https://julialang.org/license

kwf1(ones; tens=0, hundreds=0) = ones + 10*tens + 100*hundreds
@testset "simple keyword args case" begin
    @test kwf1(2) == 2
    @test kwf1(2, hundreds=6) == 602
    @test kwf1(2, tens=6) == 62
    @test kwf1(1, hundreds=2, tens=7) == 271
    @test kwf1(3, tens=7, hundreds=2) == 273
    let tens = 2, hundreds = 4
        @test kwf1(8; tens, hundreds) == 428
        nt = (hundreds = 5,)
        @test kwf1(7; nt.hundreds) == 507
    end

    @test_throws MethodError kwf1()             # no method, too few args
    @test_throws MethodError kwf1(1, z=0)       # unsupported keyword
    @test_throws MethodError kwf1(1, 2)         # no method, too many positional args
end
kwf2(x, rest...; y=1) = (x, y, rest)
@testset "keyword args plus varargs" begin
    @test isequal(kwf2(0), (0, 1, ()))
    @test isequal(kwf2(0,1,2), (0, 1, (1,2)))
    @test isequal(kwf2(0,1,2,y=88), (0, 88, (1,2)))
    @test isequal(kwf2(0,y=88,1,2), (0, 88, (1,2)))
    @test_throws MethodError kwf2(0, z=1)
    @test_throws MethodError kwf2(y=1)
end
@testset "Issue #13919" begin
    test13919(x::Vararg{Int}; key=100) = (x, key)
    @test test13919(1, 1)[1] === (1, 1)
    @test test13919(1, 1)[2] === 100
    @test test13919(1, 1, key=10)[1] === (1, 1)
    @test test13919(1, 1, key=10)[2] === 10
end
@testset "keyword arg with declared type" begin
    kwf3(x; y::Float64 = 1.0) = x + y
    @test kwf3(2) == 3.0
    @test kwf3(2, y=3.0) == 5.0
    @test_throws TypeError kwf3(2, y=3)  # wrong type keyword
end
@testset "function with only keyword args" begin
    kwf4(;a=1,b=2) = (a,b)
    @test isequal(kwf4(), (1,2))
    @test isequal(kwf4(b=10), (1,10))
end
@testset "in-order evaluation of keyword args" begin
    kwf9(;read=true,write=!read) = (read,write)
    @test kwf9() === (true,false)
    @test kwf9(read=false) === (false,true)
    @test kwf9(write=true) === (true,true)
end
# rest keywords
kwdelegator(ones;kw...) = kwf1(ones;kw...)
@test kwdelegator(4,hundreds=8) == 804

@testset "optional positional args" begin
    opaf1(a,b=1,c=2,d=3) = (a,b,c,d)
    @test isequal(opaf1(0), (0,1,2,3))
    @test isequal(opaf1(0,2), (0,2,2,3))
    @test isequal(opaf1(0,2,4), (0,2,4,3))
    @test isequal(opaf1(0,2,4,6), (0,2,4,6))
    @test_throws MethodError opaf1()
    @test_throws MethodError opaf1(0,1,2,3,4)

    @testset "dispatch with positional defaults" begin
        # Renaming a local in a later default cannot change dispatch.
        f(x::T=1, y=(let U=1; U end)) where {T} = y
        f(::Int) = 2
        g(x::T=1, y=(let T=1; T end)) where {T} = y
        g(::Int) = 2
        @test f() == g() == 1
        @test f(1) == g(1) == 2
        @test f(1.0) == g(1.0) == 1

        # A lambda can shadow T or capture the outer binding.
        shadow(x::T=1, y=((T -> T)(3))) where T = y
        shadow(::Int) = 2
        capture(x::T=1, y=(() -> T)()) where T = y
        capture(::Int) = 2
        @test shadow() == 3
        @test capture() == 2
        @test capture(1.0) === Float64

        # Supply both values even when no method accepts the first alone.
        fallback(x::String=1, y=2) = 0
        fallback(x, y) = 3
        @test fallback() == 3
        shared(x=(t=1), y=t) = y
        @test shared() == 1
        function annotated(a, b=1, c=2)
            @nospecialize a b c
            (a, b, c)
        end
        @test annotated(5) == (5, 1, 2)
        ordered(x, y=1, z=(x=y=2), w=0) = (x, y, z, w)
        @test ordered(5) == (5, 1, 2, 0)
        # #3034. Save each argument for the call, but keep its binding
        # live for later defaults. Compare with ordinary explicit calls.
        live(x, y=(x=10; 1), z=x) = (x, y, z)
        @test live(2) == (let x=2; live(x, (x=10; 1), x) end) == (2, 1, 10)
        twice(x::T=2, y::Int=3, z=(x=y=10; 1), w=(x+=1; x+y)) where T = (x,y,z,w,T)
        @test twice() == twice(2) == twice(2,3) ==
            (let x=2,y=3; twice(x, y, (x=y=10; 1), (x+=1; x+y)) end)
        # Keyword defaults share the bindings that the body sees, as before.
        kwshared(x; y=(x=10; 1), z=x) = (x, y, z)
        @test kwshared(2) == (10, 1, 10)
        @test kwshared(2; y=1) == (2, 1, 2)

        # Simple calls need no extra save slots.
        chain(a, b=a+1, c=b+1, d=c+1) = d
        @test chain(1) == 4
        @test length(only(code_lowered(chain, (Int,))).slotnames) <= 4
        nested(x, y=identity(begin x=2 end), z=x) = (x, y, z)
        @test nested(1) == (let x=1; nested(x, identity(begin x=2 end), x) end)

        captured(x=1, y=()->(x=2)) = x
        @test (@inferred captured()) === 1
        @test (@inferred captured(5)) === 5
        saved(x=1, y=()->(x+=1)) = (x, y(), y())
        @test saved() === (1, 2, 3)
        separate(x=1, y=()->x, z=()->(x=2)) = (z(), y())
        @test separate() == (let x=1; separate(x, ()->x, ()->(x=2)) end) == (2, 2)
        shared_closure(x=1, y=(t=()->x; 3), z=()->(x=2; t())) = z()
        @test shared_closure() == (let x=1; shared_closure(x, (t=()->x; 3), ()->(x=2; t())) end) == 2

        # The first argument binds T through a bound on S.
        h(x::S=[1], y=T) where {T,S<:AbstractVector{T}} = y
        @test h() === Int
        @test h([1.0]) === Float64

        # T requires dispatch before the second default. Forward keywords
        # without evaluating a default that the selected method skips.
        k(x::T=1, y=error("unused", T); z=0) where T = y + z
        k(::Int; z=2) = z
        @test k() == 2
        @test k(z=3) == 3

        # With independent defaults the intermediate method is skipped.
        both(x=1, y=error("unused"); z=0) = y + z
        both(::Int; z=2) = z
        @test_throws ErrorException("unused") both()
        @test_throws ErrorException("unused") both(z=3)
        @test both(1) == 2
        @test both(1; z=3) == 3
    end

    @testset "with varargs" begin
        opaf2(a=1,rest...) = (a,rest)
        @test isequal(opaf2(), (1,()))
        @test isequal(opaf2(2), (2,()))
        @test isequal(opaf2(2,3), (2,(3,)))
    end
    @testset "with keyword args" begin
        opkwf1(a=0,b=1;k=2) = (a,b,k)
        @test isequal(opkwf1(), (0,1,2))
        @test isequal(opkwf1(10), (10,1,2))
        @test isequal(opkwf1(10,20), (10,20,2))
        @test_throws MethodError opkwf1(10,20,30)
        @test isequal(opkwf1(10,20,k=8), (10,20,8))
        @test isequal(opkwf1(11;k=8),    (11, 1,8))
        @test isequal(opkwf1(k=8),       ( 0, 1,8))
    end
end
# dictionaries as keywords
@test kwf1(4; Dict(:hundreds=>9, :tens=>5)...) == 954

@testset "with inner function" begin
    function kwf_maker()
        f(;k=0) = 2k+1
    end
    kwf5 = kwf_maker()
    @test kwf5() == 1
    @test kwf5(k=2) == 5
    @test_throws MethodError kwf5(1)
end

extravagant_args(x,y=0,rest...;color="blue",kw...) = (x,y,rest,color,kwf1(6;tens=8,kw...))
@testset "with every feature!" begin
    @test isequal(extravagant_args(1), (1,0,(),"blue",86))
    @test isequal(extravagant_args(1;hundreds=7), (1,0,(),"blue",786))
    @test isequal(extravagant_args(1,2,3;Dict(:color=>"red", :hundreds=>3)...),
                  (1,2,(3,),"red",386))
    # passing junk kw container
    @test_throws BoundsError extravagant_args(1; Any[[]]...)
end
# passing empty kw container to function with no kwargs
@test sin(1.0) == sin(1.0; Dict()...)
f18845() = 2
@testset "issue #18845" begin
    @test (@eval sin(1.0; $([]...))) == sin(1.0)
    @test f18845(;) == 2
    @test f18845(; []...) == 2
    @test (@eval f18845(; $([]...))) == 2
end

@testset "forward write-only keyword arguments" begin
    ignored(; _::Int=1, __=2) = 3
    @test ignored() == ignored(_=4) == ignored(__=5) == 3
    @test_throws TypeError ignored(_=nothing)
end

@testset "keyword args with static parameters" begin
    # T is bound by the keyword argument alone, even if the positional
    # default uses the same name for a local variable.
    kwlocal(x=(let T=1; T end); k::T) where T = (x, k, T)
    @test kwlocal(k=2.0) === (1, 2.0, Float64)
    @test kwlocal(3; k=4) === (3, 4, Int)

    # A bound on another keyword-only parameter cannot bind T either.
    kwbound(; k::S, y::T) where {T,S<:AbstractVector{T}} = (y, T)
    @test kwbound(k=[1], y=1) === (1, Int)

    kwf6(x; k::T=1) where {T} = T
    @test kwf6(1) === Int
    @test kwf6(1;k=2.5) === Float64

    kwf7(x::T; k::T=1) where {T} = T
    @test kwf7(2) === Int
    @test kwf7(1.5;k=2.5) === Float64
    @test_throws MethodError kwf7(1.5)
    @test_throws TypeError kwf7(1.5; k=2)

    # issue #30792
    g30792(a::C; b=R(1)) where {R <: Real, C <: Union{R, Complex{R}}} = R
    @test g30792(1.0) === Float64
    @test g30792(1.0im) === Float64
    @test g30792(1.0im, b=1) === Float64
    @test_throws MethodError g30792("")
    f30792(a::C; b::R=R(1)) where {R <: Real, C <: Union{R, Complex{R}}} = R
    @test f30792(2im) === Int
    @test f30792(2im, b=3) === Int
    @test_throws TypeError f30792(2im, b=3.0)
end
# try to confuse it with quoted symbol
kwf8(x::MIME{:T};k::T=0) where {T} = 0
@test kwf8(MIME{:T}()) === 0

macro TEST4538()
    quote
        function $(esc(:test4538))(x=1)
            return x
        end
    end
end

macro TEST4538_2()
    quote
        function $(esc(:test4538_2))(;x=1)
            return x
        end
    end
end

module Foo4538
macro TEST()
    quote
        function $(esc(:test4538_foo_2))(;x=1)
            return x
        end
    end
end
end

f4538_3(;x=1) = x
macro TEST4538_3()
    quote
        x = 2
        f4538_3(x=3)
    end
end
@testset "issue #4538" begin
    @TEST4538
    @test test4538() == 1
    @test test4538(2) == 2
    @TEST4538_2
    @test test4538_2() == 1
    @test_throws MethodError test4538_2(2)
    @test test4538_2(x=2) == 2

    # that, but in a module
    Foo4538.@TEST()
    @test test4538_foo_2() == 1
    @test test4538_foo_2(x=2) == 2

    @test (@TEST4538_3) == 3
end
# issue #4801
mutable struct T4801{X}
    T4801{X}(;k=0) where X = new()
end
@test isa(T4801{Any}(k=0), T4801{Any})

# issue #4974
function Foo4974(f; kwargs...)
    (f(), kwargs)
end

function test4974(;kwargs...)
    Foo4974(;kwargs...) do
        2
    end
end

@test test4974(a=1) == (2, pairs((a=1,)))

@testset "issue #7704, computed keywords" begin
    @test kwf1(1; :tens => 2) == 21
    let p = (:hundreds, 3),
        q = (:tens, 1)
        @test kwf1(0; p[1]=>p[2], q[1]=>q[2]) == 310
        @test kwf1(0; q[1]=>q[2], hundreds=4) == 410
    end
end
@testset "with anonymous functions, issue #2773" begin
    f = (x;a=1,b=2)->(x, a, b)
    @test f(0) === (0, 1, 2)
    @test f(1,a=10,b=20) === (1,10,20)
    @test f(0,b=88) === (0, 1, 88)
    @test_throws MethodError f(0,z=1)
end

@test ((a=2)->10a)(3) == 30
@test ((a=2)->10a)() == 20
@test ((a=1,b=2)->(a,b))() == (1,2)
@test ((a=1,b=2)->(a,b))(5) == (5,2)
@test ((a=1,b=2)->(a,b))(5,6) == (5,6)

@testset "issue #9948" begin
    f9948, getx9948 = let x
        x = 3
        h(;x=x) = x
        getx() = x
        h, getx
    end
    @test f9948() == 3
    @test getx9948() == 3
    @test f9948(x=5) == 5
    @test f9948() == 3
    @test getx9948() == 3
end
@testset "issue #17785 - handle all sources of kwargs left-to-right" begin
    g17785(; a=1, b=2) = (a, b)
    let opts = (:a=>3, :b=>4)
        @test g17785(; a=5, opts...) == (3, 4)
        @test g17785(; opts..., a=5) == (5, 4)
        @test g17785(; opts..., a=5, b=6) == (5, 6)
        @test g17785(; b=0, opts..., a=5) == (5, 4)
    end
end
# pr #18396, kwargs before Base is defined
@eval Core.Compiler begin
    f18396(;kwargs...) = g18396(;kwargs...)
    g18396(;x=1,y=2) = x+y
end
@test Core.Compiler.f18396() == 3
@testset "issue #7045, `invoke` with keyword args" begin
    f7045(x::Float64; y=true) = y ? 1 : invoke(f7045,Tuple{Real},x,y=y)
    f7045(x::Real; y=true) = y ? 2 : 3
    @test f7045(1) === 2
    @test f7045(1.0) === 1
    @test f7045(1, y=false) === 3
    @test f7045(1.0, y=false) === 3
end

struct T20804{T}
    y::T
end
(f::T20804)(;x=10) = f.y + x
@testset "issue #20804" begin
    x = T20804(4)
    @test x() == 14
    @test x(x=8) == 12
end
@testset "issue #21147" begin
    function f21147(f::Tuple{A}; kwargs...) where {B,A<:Tuple{B}}
        return B
    end
    @test f21147(((1,),)) === Int
    @test f21147(((1,),), k = 2) === Int
    function g21147(f::Tuple{A}, k = 2) where {B,A<:Tuple{B}}
        return B
    end
    @test g21147(((1,),)) === Int
    @test g21147(((1,),), 2) === Int
end
@testset "issue #21510" begin
    f21510(; @nospecialize a = 2) = a
    @test f21510(a=:b) === :b
    @test f21510() == 2
end
@testset "issue #34516" begin
    f34516(; @nospecialize(x)) = 0
    f34516(y; @nospecialize(x::Any)) = 1
    @test_throws UndefKeywordError f34516()
    @test_throws UndefKeywordError f34516(1)
    g34516(@nospecialize(x); k=0) = 0
    @test only(methods(Core.kwcall, (Any, typeof(g34516), Vararg))).nospecialize != 0
    # issue #65901: a nospecialized keyword applies to the NamedTuple argument
    h34516(a; j=0, @nospecialize(k=0)) = 0
    @test only(methods(Core.kwcall, (Any, typeof(h34516), Vararg))).nospecialize == 0b001
    i34516(a; j=0, k=0) = (@nospecialize k; 0)
    @test only(methods(Core.kwcall, (Any, typeof(i34516), Vararg))).nospecialize == 0b001
    j34516(a; j=0, k=0) = (@nospecialize a k; 0)
    @test only(methods(Core.kwcall, (Any, typeof(j34516), Vararg))).nospecialize == 0b101
end
@testset "issue #21518" begin
    a = 0
    f21518(;kw=nothing) = kw
    g21518() = (a+=1; f21518)
    g21518()(kw=1)
    @test a == 1
    g21518()(; :kw=>1)
    @test a == 2
end

@testset "issue #17240 - evaluate default expressions in nested scopes" begin
    a = 10
    f17240(;a=a-1, b=2a) = (a, b)
    @test f17240() == (9, 18)
    @test f17240(a=2) == (2, 4)
    @test f17240(b=3) == (9, 3)
    @test f17240(a=2, b=1) == (2, 1)
end

# Assignments in later defaults must not capture names in earlier ones.
# A global here keeps the test independent of local variable capture.
const kw_scope_outer = 7
kw_scope_a(; a=kw_scope_outer, b=(kw_scope_outer=2), c=(let v=1; v end)) = (a,b,c)
kw_scope_b(; a=kw_scope_outer, b=(kw_scope_outer=2), c=(let a=1; a end)) = (a,b,c)
@test kw_scope_a() == kw_scope_b() == (7,2,1)
@test kw_scope_a(c=3) == kw_scope_b(c=3) == (7,2,3)
# A local declaration also shadows a global, even without an assignment.
kw_lambda_a(; a=kw_scope_outer, b=(local kw_scope_outer; 2), c=(v->v)) = (a,b)
kw_lambda_b(; a=kw_scope_outer, b=(local kw_scope_outer; 2), c=(a->a)) = (a,b)
@test kw_lambda_a() == kw_lambda_b() == (7,2)
@test kw_lambda_a(c=3) == kw_lambda_b(c=3) == (7,2)

@testset "issue #9535 - evaluate all arguments left-to-right" begin
    counter = 0
    function get_next()
        counter += 1
        return counter
    end
    f(args...; kws...) = (args, values(kws))
    @test f(get_next(), a=get_next(), get_next(),
            b=get_next(), get_next(),
            [get_next(), get_next()]...; c=get_next(),
            (d = get_next(), f = get_next())...) ==
                ((1, 3, 5, 6, 7),
                 (a = 2, b = 4, c = 8, d = 9, f = 10))
end

@testset "required keyword arguments" begin
    f(x; y, z=3) = x + 2y + 3z
    @test f(1, y=2) === 14 === f(10, y=2, z=0)
    @test_throws UndefKeywordError f(1)
    @test_throws UndefKeywordError f(1, z=2)
    g(x; y::Int, z=3) = x + 2y + 3z
    @test g(1, y=2) === 14 === g(10, y=2, z=0)
    @test_throws TypeError g(1, y=2.3)
    @test_throws UndefKeywordError g(1)
    @test_throws UndefKeywordError g(1, z=2)
end

@testset "issue #26916 - anonymous function with 1 keyword arg and 1 optional arg" begin
    f = (x=1;y=2)->(x,y)
    @test f() == (1,2)
    @test f(10) == (10,2)
    @test f(y=20) == (1,20)
    @test f(20, y=30) == (20,30)
    g = (x=1;)->(x,x)
    @test g() == (1,1)
    @test g(2) == (2,2)
end

# issue #32074
function g32074(i::Float32; args...)
    hook(i; args...) = args
    hook(i; args...)
end
function g32074(i::Int32; args...)
    hook(i; args...) = args
    hook(i; args...)
end
@test isempty(g32074(Int32(1)))

# issue #33026
using InteractiveUtils
@test (@which kwf1(1, tens=2)).line > 0

no_kw_args(x::Int) = 0
@test_throws MethodError no_kw_args(1, k=1)
@test_throws MethodError no_kw_args("", k=1)

# issue #40964
f40964(xs::Int...=1; k = 2) = (xs, k)
@test f40964() === ((1,), 2)
@test f40964(7, 8) === ((7,8), 2)
@test f40964(7, 8, k=0) === ((7,8), 0)
# issue #41416
@test f40964(; k = 1) === ((1,), 1)
f41416(a...="a"; b=true) = (b, a)
@test f41416()           === (true, ("a",))
@test f41416(;b=false)   === (false, ("a",))
@test f41416(33)         === (true, (33,))
@test f41416(3; b=false) === (false, (3,))

Core.kwcall(i::Int) = "hi $i"
let m = first(methods(Core.kwcall, (NamedTuple,typeof(kwf1),Vararg)))
    @test m.name === :kwf1
    @test Core.kwcall(1) == "hi 1"
    @test which(Core.kwcall, (Int,)).name === :kwcall
end

# issue #50518
function f50518(xs...=["a", "b", "c"]...; debug=false)
    return xs[1]
end
@test f50518() == f50518(;debug=false) == "a"

# issue #62277
struct Issue62277
    S::Vector{Symbol}
    Issue62277(s::Vector{Symbol}; cached=false) = new(s)
end
Issue62277(s::AbstractVector{<:Union{Char,AbstractString,Symbol}}; cached=false) =
    Issue62277(Symbol.(s); cached)
@test Issue62277([:a, :b]; cached=false).S == [:a, :b]
@test Issue62277(['a', 'b']).S == [:a, :b]

@testset "local names inside argument types" begin
    kshadow(x::(let T=Int; T end)=1; k::T) where T = (x,k,T)
    ksequence(x::(let T=Int, U=T; U end)=1; k::T) where T = (x,k,T)
    ktuple(x::(let (T,U)=(Int,String); T end)=1; k::T) where T = (x,k,T)
    kouter(x::(let T=T; T end); k::T) where T = (x,k,T)
    kwhere(x::(Vector{T} where T)=[1]; k::T) where T = (x,k,T)
    klocal(x::(let id(v::S) where S = v; id(Int) end); k::T) where T = k
    kbound(x::(Vector{S} where S<:T); k::T) where T = (x,k,T)
    @test kshadow(k=2.0) === (1, 2.0, Float64)
    @test ksequence(k=2.0) === (1, 2.0, Float64)
    @test ktuple(k=2.0) === (1, 2.0, Float64)
    @test kouter(1; k=2) === (1, 2, Int)
    @test_throws TypeError kouter(1; k=2.0)
    @test kwhere(k=2.0) == ([1], 2.0, Float64)
    @test klocal(1; k=2.0) === 2.0
    @test kbound([1]; k=2) == ([1], 2, Int)
end

module KeywordOperandOrder
using Test

k(a...; kw...) = (a, (;kw...))
q(a...; kw...) = :other
g(x) = k(x; b=(x=2))
h(x) = string(x; base=(x=2))
uninit() = (local x; k(x; b=(x=2)))
global_x = 1
setglobalx() = (global global_x = 2)

struct KeyedView end
Base.view(::KeyedView, j; i) = (j, i)

struct Options{F}
    bump::F
end
Base.iterate(o::Options) = (o.bump(); (:b=>2, nothing))
Base.iterate(::Options, ::Nothing) = nothing

@testset "keyword operands in source order" begin
    @test g(5) == ((5,), (b=2,))
    i = 1
    got = @view KeyedView()[i, (i=2)]
    @test got == (1, 2)
    @test h(5) == "101"
    @test_throws UndefVarError uninit()
    @test k(global_x; b=setglobalx()) == ((1,), (b=2,))
    x = 1
    opts = Options(() -> (x=2))
    @test k(x; opts...) == ((1,), (b=2,))
    f = k
    @test f(1; b=(f=q; 2)) == ((1,), (b=2,))
    a = [1]
    @test k(a...; b=(a[1]=2; a=[3]; 2)) == ((2,), (b=2,))
    x = 1
    @test k(b=x, begin x=2 end) == ((2,), (b=1,))
    x = 1
    @test k.(x; b=(x=2)) == ((1,), (b=2,))
    log = Int[]
    mark(i) = (push!(log, i); i)
    k.(mark(1), b=mark(2), k.(mark(3), c=mark(4), mark(5)))
    @test log == 1:5
    x = 1
    r = k(x; b=(x=2)) do
        0
    end
    @test (last(r[1]), r[2]) == (1, (b=2,))
end
end

# Evaluate with one of the lowerers, whichever is active
function eval_lowered(flisp, m, ex)
    lower = flisp ? Base.fl_lower : Base.JuliaLowering.core_lowering_hook
    Core.eval(m, lower(m, ex, Base.get_world_counter(), false, LineNumberNode(0, :none))[1])
end

# Lower each statement with the default lowerer and with the older one
function eval_both(src)
    map((false, true)) do flisp
        m, value = Module(), nothing
        # `a; b` on one line is another `toplevel`, which fl_lower leaves alone
        exprs = mapreduce(ex -> Meta.isexpr(ex, :toplevel) ? ex.args : [ex], vcat,
                          Meta.parseall(src).args)
        for ex in exprs
            ex isa LineNumberNode && continue
            value = eval_lowered(flisp, m, ex)
        end
        value
    end
end

@testset "a keyword default can't declare an argument global" begin
    # The older lowerer accepts it
    for (def, value) in ("f(x; y=(global x = 2)) = (x, y)" => (2, 2),
                         "f(x; y=(global x = 2), z=x) = (x, y, z)" => (2, 2, 2),
                         "f(x::T; y=(global T = 2)) where T = (x, y, T)" => (1, 2, Int),
                         "f(x; a=1, b=(global x = 2)) = (x, a, b)" => (2, 1, 2),
                         "f(x; a=t, b=(global x = 2)) = (x, b)" => (2, 2),
                         "f(x; a=()->t, b=(global x = 5; t = 2)) = (x, b)" => (5, 2),
                         "f(x; a=(local z = 1; 1), b=(global x = 2)) = (x, a, b)" => (2, 1, 2),
                         "f(x; a=1, b=[i for i in (global x = 2; 1:1)]) = (x, a, b)" => (2, 1, [1]))
        @test_throws ErrorException eval_lowered(false, Module(), Meta.parse(def))
        m = Module()
        Core.eval(m, :(t = 7))
        eval_lowered(true, m, Meta.parse(def))
        @test Core.eval(m, :(f(1))) == value
    end
    for flisp in (false, true)
        m = Module()
        # One that has a scope of its own can
        eval_lowered(flisp, m, :(f(x; a=1, b=(let; global x = 2; end), c=3) = (x, a, b, c)))
        @test Core.eval(m, :(f(1))) == (1, 1, 2, 3)
        eval_lowered(flisp, m, :(g(x; a=1, b=(a; global x = 2)) = (x, a, b)))
        @test Core.eval(m, :(g(1))) == (2, 1, 2)
        for def in ("f(x, z; y=(local z=1; global x=2)) = y",
                    # The defaults share a scope, so their declarations can clash
                    "f(; a=(global t=3), b=(local t=2)) = (a, b)",
                    "f(; a=(local t=3), b=(global t=2)) = (a, b)",
                    "f(; a=(local t::Int=1), b=(local t::Int=2)) = (a, b)")
            @test_throws ErrorException eval_lowered(flisp, m, Meta.parse(def))
        end
    end
end

@testset "a property assignment as a default evaluates its operands in order" begin
    # `lhs()` runs before `x` is read, as in the plain statement `lhs().x = x`
    for def in ("g(y=(lhs().x = x)) = y", "g(y=(lhs().x = x), z=1) = y",
                "g(; y=(lhs().x = x)) = y", "g(; y=(lhs().x = x), z=y) = y",
                "g(; y::Int=(lhs().x = x), z...) = y"), call in ("g()", "g(; z=2)")
        occursin(";", def) || call == "g()" || continue
        occursin("z", def) || call == "g()" || continue
        @test eval_both("""
            r = Ref(0); x = 1
            lhs() = (global x = 5; r)
            $def
            ($call, r[])""") == ((5, 5), (5, 5))
    end
end

@testset "scopes of default values" begin
    for (def, value) in [
            "t = 7; f(v, a=map(x->x+t, v), b=(t=0; for a in v; t+=a; end; t)) = (a[2], b); f(1:2)" => (9, 3),
            "t = 7; f(a=t, b=(t=2)) = (a, b); f()" => (7, 2),
            "b = 7; f(a=()->b, b=(t=2)) = a(); f()" => 7,
            "f(x::T=1, a=(for outer x in 1:3; end; T)) where T = a; f()" => Int,
            # Keyword defaults share a scope if none of them names a keyword
            "f(x; a=()->t, b=(t=2)) = a(); f(1)" => 2,
            "t = 7; f(; a=()->t, b=(t=2)) = a(); f()" => 2,
            "f(x::T; a::Function=()->t, b::Int=(t=2)) where T = (a(), T); f(1)" => (2, Int),
            "f(; a=()->(t+=1), m=0, b=(local t=2; t), c...) = (a(), a()); f()" => (3, 4),
            "f(; a=()->t(), b=(function t() 2 end), c=1) = a(); (f(), f(c=3))" => (2, 2),
            "f(; a=()->t(), b=(t() = 2), c=1) = a(); f()" => 2,
            "f(; a=(t=4; ()->t), b=(local t=2; t)) = a(); f()" => 2,
            "f(; a=()->(t+=1), b=(global t=2)) = a(); f()" => 3,
            "f(; a=(t=2; ()->t), b=(global t=3)) = a(); f()" => 3,
            "t = 7; f(; a=()->t, b=(t=1; for outer t in 2:3; end)) = a(); f()" => 3,
            "f(; a=()->t(), b=(t() = 2), c=[i for i in 1:3]) = a(); f()" => 2,
            "t = 7; f(; a=(@isdefined(t) ? t : 0), b=(t=2)) = (a, b); f()" => (0, 2),
            "t = 7; f(; a=()->t, b=(t=2; :a)) = a(); f()" => 2,
            "f(; a=1, b=Base.@locals(), c=2) = length(b); (f(), f(c=3))" => (0, 0),
            # but not in a call with keywords, or if one does
            "t = 7; f(; a=()->t, b=(t=2)) = a(); f(b=1)" => 7,
            "t = 7; f(; a=()->t, b=a(), c=(t=2)) = (b, c); f()" => (7, 2),
            "t = 7; f(; a=1, b=()->t, c=(global a=9; t=2)) = (a, b(), c); f()" => (9, 7, 2),
            # The first defaults can't read a variable that a later one makes
            "t = 7; f(; a=t, b=(t=2)) = (a, b); f()" => (7, 2),
            "t = 7; f(; a=(t, [t+1;]), b=()->t, c=(t=2)) = (a[1], a[2][1], b()); f()" => (7, 8, 2),
        ]
        @test eval_both(def) === (value, value)
    end
end

# provisional, crutcher/verne#3142
@testset "an omitted argument that a later default uses is supplied by itself" begin
    for (def, value) in [
            "f(x=nothing, y=length(x)) = y; f(::Nothing) = 0; f()" => 0,
            "f(x=1, y=2, z=y) = :all; f(x::Int) = :one; f()" => :one,
            "f(x=1, y=2, z=y) = :all; f(x::Int, y::Int) = :two; f()" => :two,
            "f(x=1, y=(x=5)) = y; f(x::Int) = :one; f()" => :one,
            "f(x=1, y=@isdefined(x)) = y; f(x::Int) = :one; f()" => :one,
            "f(x=1, y=()->x) = y; f(x::Int) = :one; f()" => :one,
            "f(x=1, y=x; k=2) = y; f(x::Int; k=3) = k; (f(), f(k=4))" => (3, 4),
            "f(x=1, y=(x=2), z=x+y) = x + y + z; f()" => 6,
            "f(x, y=(x=2), z=x+y) = x + y + z; f(1)" => 6,
            # A static parameter is one too
            "f(x::T=1, y=ccall(:jl_value_ptr, Ptr{T}, (Any,), nothing)) where T = y isa Ptr{T}; f()" => true,
            "f(x, a=()->x, b=(for outer x in 1:3; end)) = (x, a()); f(0)" => (0, 3),
            # Each method asks again: nothing uses `y`
            "f(x=1, y=x, z=2) = (x, y, z); f(x::Int, y::Int) = :two; f()" => (1, 1, 2),
            # These don't use `x`
            "f(x=1, y=2) = :all; f(x::Int) = :one; f()" => :all,
            "f(x=1, y=:x) = y; f(x::Int) = :one; f()" => :x,
            "f(x=1, y=(let x=5; x end)) = y; f(x::Int) = :one; f()" => 5,
            "f(x::Int=1, y=Int(2)) = y; f(x::Int) = :one; f()" => 2,
            "x = 7; f(y=x, x=2) = (y, x); f(y::Int) = :one; f()" => (7, 2),
        ]
        @test eval_both(def) === (value, value)
    end
    # Can a closure in a positional default see what a later one assigns? Not with the
    # default lowerer. With the older one it can, if no default names an omitted argument.
    undef = "try f() catch e; e isa UndefVarError ? :undef : e end"
    for (def, new, old) in [
            ("f(a=()->t, b=(t=3)) = a(); $undef", :undef, 3),
            ("t = 7; f(a=()->t, b=(t=2)) = a(); f()", 7, 2),
            ("f(a::Function=()->t, b::Int=(t=3)) = a(); $undef", :undef, 3),
            ("f(a=()->t, b=(t=3); k=1) = a() + k; $undef", :undef, 4),
            ("t = 7; f(x, a=()->t, b=(x=3; t=2)) = (x, a()); f(1)", (1, 7), (1, 2)),
            ("f(a=()->(t+=1), m=0, b=(local t=2; t), c...) = (a(), a()); $undef", :undef, (3, 4)),
            ("f(a=()->t(), b=(t() = 2), c=1) = a(); $undef", :undef, 2),
            ("f(a=()->(@isdefined(t) ? t : -1), b=(t=2)) = a(); f()", -1, 2),
            ("t = 7; f(a=(@isdefined(t) ? t : 0), b=(t=2)) = (a, b); f()", (7, 2), (0, 2)),
            ("f(a=1, b=Base.@locals()) = length(b); f()", 1, 0),
            # Here a default names an argument that is left out
            ("t = 7; f(a=()->t, b=(t=2), c=b) = (a(), c); f()", (7, 2), (7, 2)),
            # and then each default has its own variables with the older lowerer
            ("f(a=(t=3), b=t+1, c=a) = (a, b, c); $undef", (3, 4, 3), :undef),
            ("t = 7; f(a=(t=3), b=t, c=a) = (a, b, c); f()", (3, 3, 3), (3, 7, 3)),
            ("t = 7; f(a=(t=3; 1), b=()->t, c=a) = b(); f()", 3, 7),
            ("f(a=(b=5), b=b, c=a) = (a, b, c); $undef", (5, 5, 5), :undef),
            ("f(a=(t=3), b=[t for _ in 1:1][1], c=a) = b; $undef", 3, :undef),
            # A more specific method can't step in there with the default lowerer
            ("f(a=(t=3), b=t, c=a) = b; f(::Int) = :one; f()", 3, :one),
            # but if they share no variable, whatever its name is
            ("f(a=(t=3), b=(let t=1; t end), c=a) = b; f(::Int) = :one; f()", :one, :one),
            ("f(a=(let t=3; t end), b=(let u=1; u end), c=a) = b; f(::Int) = :one; f()", :one, :one),
            ("f(a=0, b=(t=3), c=t, d=a) = c; f(::Int) = :one; $undef", :one, :one),
        ]
        @test eval_both(def) === (new, old)
    end
end

@testset "a default can use var\"#self#\", the function itself" begin
    for def in ("f(x=S) = x; (f() === f, 2)",
                "f(x=1, y=S) = y; (f() === f === f(1), 2)",
                "f = (x=S) -> x; (f() === f, 2)",
                "f(n, x=n == 0 ? 1 : n*S(n - 1)) = x; (f(5) == 120, 2)",
                "f(; x=S, y=1) = x; (f() === f === f(y=2), 2)",
                "f(x; y=S, z=1) = y; (f(3) === f === f(3; z=2), 2)",
                "f(x=S; k=1) = x; (f() === f === f(k=2), 2)",
                "h(q) = (f(a=q; y=S, z=1) = (y === f, a); f(z=2)); h(2)")
        @test eval_both(replace(def, "S" => "var\"#self#\"")) === ((true, 2), (true, 2))
    end
    # not where the default binds the name, or in a call in the signature
    @test eval_both("""
        f(x=[var"#self#" for var"#self#" in 1:2]) = x
        f() == [1, 2]""") === (true, true)
    @test eval_both("""
        var"#self#" = 5; g(; k=1) = k
        f(x::typeof(g(k=var"#self#"))) = x
        f(2)""") === (2, 2)
end

@testset "a default with a declaration for an argument" begin
    for (def, value) in [
            # A branch that isn't taken converts nothing
            "f(x, y=(false && (x::String = \"a\"); 1)) = (x, y); f(1)" => (1, 1),
            "f(x, y=(false && (x::String = \"a\"); 1), z=x) = (x, y, z); f(1)" => (1, 1, 1),
            "f(x, y=(x::Int8 = 2; 1), z=()->x) = (y, z() isa Int8); f(1)" => (1, true),
        ]
        @test eval_both(def) === (value, value)
    end
    for def in ("(local x = 2; x)", "(x() = 2; x)")
        for flisp in (false, true)
            m = Module()
            ex = Meta.parse("f(x, y=$def) = (x, y)")
            @test_throws ErrorException begin
                flisp && (ex = Base.fl_lower(m, ex, Base.get_world_counter(), false,
                                             LineNumberNode(0, :none))[1])
                Core.eval(m, ex)
            end
        end
    end
end

@testset "the function's name leaves var\"#self#\" to an argument" begin
    for (def, value) in [
            "(s::S)(x=y) = x; S(7)()" => 42,
            "(s::S)(y) = 1; S(7)(10)" => 1,
            "(s::S)(y) = y; S(7)(10)" => 10,
            "(s::S)(y) = (y = 9; y); S(7)(10)" => 9,
            "(s::S)(y::T) where T = (y, s.v, T); S(7)(10)" => (10, 7, Int),
            "(s::S)(y::Int, x=y)::Int = x; S(7)(10)" => 10,
            "(s::S)(; y=3) = y; (S(7)(), S(7)(; y=4))" => (3, 4),
            "(s::S)((y, x)) = y; S(7)((1, 2))" => 1,
        ]
        src = "y = 42; struct S; v::Int; end; " * replace(def, r"\by\b" => "var\"#self#\"")
        @test eval_both(replace(src, r"^y" => "var\"#self#\"")) === (value, value)
    end
end

@testset "a short function in a keyword's default" begin
    # The older lowerer nests the scopes here, so that `t` is defined in either call
    m = Module()
    Core.eval(m, :(t() = 7))
    ex = Meta.parse("f(; a=()->t(), b=(t() = 2)) = a()")
    Core.eval(m, Base.fl_lower(m, ex, Base.get_world_counter(), false,
                               LineNumberNode(0, :none))[1])
    @test (@invokelatest(m.f()), @invokelatest(m.f(b=99))) == (2, 7)
end

@testset "reflection finds each keyword once" begin
    for def in ("f(; a=1, b=()->2) = (a, b())", "f(; a=1, b=2) = a", "f(; a=1, b=a) = a")
        @test eval_both(def * "; Base.kwarg_decl(only(methods(f)))") == ([:a, :b], [:a, :b])
    end
end

@testset "a `local` in a keyword's default for an argument or static parameter" begin
    for def in ("f(x::T; a=1, b=(local T = Float64; T)) where T = (T, a, b)",
                "f(x; a=1, b=(local x = 2; x)) = (x, a, b)",
                "f(x; a=(global x = 1; 1), b=(local x = 2; x)) = (x, a, b)",
                "f(x; a=1, b=(local (x, y) = (2, 3); x)) = (x, a, b)",
                "f(x::T; a=1, b=[local T = Float64]) where T = (T, a, b)",
                "f(x; a=(global x = 1; 1), b=Int[local x = 2; 3]) = (x, a, b)",
                "f(x; a=1, b=[1;;; (local x = 2)]) = (x, a, b)",
                "f(x; a=1, b=(c = (local x = 2; 3); c += (local x; 1))) = (x, a, b)",
                "f(x; a=1, b=(local function x() 1 end; 1)) = (x, a, b)",
                "f(x, y=(function x end; 1)) = (x, y)",
                # These parts run in the scope of the default
                "f(x; a=1, b=(let q = (local x = 2; 1); q; end)) = (x, a, b)",
                "f(x; a=1, b=(for i in (local x = 2; 1:1); end)) = (x, a, b)",
                "f(x; a=1, b=(while (local x::Int = 2; false); end)) = (x, a, b)",
                "f(x; a=1, b=[i for i in (local (x, y) = (2, 3); 1:1)]) = (x, a, b)",
                "f(x; a=1, b=(local l = (local x = 2; 1))) = (x, a, b)",
                "f(x; a=1, b=map(i -> i, (local x = 2; 1:1))) = (x, a, b)",
                "f(x; a=1, b=map((local x = 2; 1:1)) do i; i; end) = (x, a, b)"),
        flisp in (false, true)

        @test_throws ErrorException eval_lowered(flisp, Module(), Meta.parse(def))
    end
    # but these don't
    for d in ("(let q = 1, r = (local x = 2; 1); q; end)", "(for i in 1:1; local x = 2; end; 1)",
              "(() -> (local x = 2; 1))()", "(try; local x = 2; 1; catch; end)")
        @test eval_both("f(x; a=1, b=$d) = (x, a, b); f(1)") == ((1, 1, 1), (1, 1, 1))
    end
end

@testset "a `local` for an argument that an earlier default declares global" begin
    # `b` depends on `a`, so that it has a scope of its own
    ex = :(f(x; a=(global x = 1; 1), b=(local x = 2; a + x)) = (x, a, b))
    @test_throws ErrorException eval_lowered(false, Module(), ex)
end

@testset "a default that names `#self#` in an inner function of a callable" begin
    @test eval_both("""
        struct S end
        (s::S)(var"#self#") = (f(x = var"#self#") = x; f() === f)
        S()(1)
        """) == (true, true)
    # The inner function can't have an argument of this name
    for sig in ("f(var\"#self#\")", "f(x; var\"#self#\"=1)", "f((var\"#self#\", x))")
        @test_throws ErrorException eval_both("""
            struct S end
            (s::S)(var"#self#") = ($sig = 1; f)
            """)
    end
end

@testset "a trailing Core.Vararg is passed on like a Vararg" begin
    r = (((1, 2), 0), ((1,), 2), ((), 0), (1, (2, 3), 2))
    @test eval_both("""
        f(x::Core.Vararg{Any}; k=0) = (x, k)
        g(y, x::Base.Vararg{Int,N}; k=N) where {N} = (y, x, k)
        (f(1, 2), f(1; k=2), f(), g(1, 2, 3))
        """) == (r, r)
end

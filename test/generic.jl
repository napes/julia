# This file is a part of Julia. License is MIT: https://julialang.org/license

module TestGeneric

isdefined(Main, :pruned_old_LA) || @eval Main include("prune_old_LA.jl")

using Test, LinearAlgebra, Random
using Test: GenericArray
using LinearAlgebra: isbanded

const TESTDIR = joinpath(dirname(pathof(LinearAlgebra)), "..", "test")
const TESTHELPERS = joinpath(TESTDIR, "testhelpers", "testhelpers.jl")
isdefined(Main, :LinearAlgebraTestHelpers) || Base.include(Main, TESTHELPERS)

using Main.LinearAlgebraTestHelpers.Quaternions
using Main.LinearAlgebraTestHelpers.OffsetArrays
using Main.LinearAlgebraTestHelpers.DualNumbers
using Main.LinearAlgebraTestHelpers.FillArrays
using Main.LinearAlgebraTestHelpers.SizedArrays
using Main.LinearAlgebraTestHelpers.Furlongs
using Main.LinearAlgebraTestHelpers: COMPREHENSIVE

Random.seed!(123)

n = 5 # should be odd

@testset for elty in (Int, Rational{BigInt}, Float32, Float64, BigFloat, ComplexF32, ComplexF64, Complex{BigFloat})
    # In the long run, these tests should step through Strang's
    #  axiomatic definition of determinants.
    # If all axioms are satisfied and all the composition rules work,
    #  all determinants will be correct except for floating point errors.
    if elty != Rational{BigInt}
        @testset "det(A::Matrix)" begin
            # The determinant of the identity matrix should always be 1.
            for i = 1:10
                A = Matrix{elty}(I, i, i)
                @test det(A) ≈ one(elty)
            end

            # The determinant of a Householder reflection matrix should always be -1.
            for i = 1:10
                A = Matrix{elty}(I, 10, 10)
                A[i, i] = -one(elty)
                @test det(A) ≈ -one(elty)
            end

            # The determinant of a rotation matrix should always be 1.
            if elty != Int
                for theta = convert(Vector{elty}, pi ./ [1:4;])
                    R = [cos(theta) -sin(theta);
                         sin(theta) cos(theta)]
                    @test convert(elty, det(R)) ≈ one(elty)
                end
            end
        end
    end
    if elty <: Int
        A = rand(-n:n, n, n) + 10I
    elseif elty <: Rational
        A = Rational{BigInt}[rand(-n:n)/rand(1:n) for i = 1:n, j = 1:n] + 10I
    elseif elty <: Real
        A = convert(Matrix{elty}, randn(n,n)) + 10I
    else
        A = convert(Matrix{elty}, complex.(randn(n,n), randn(n,n)))
    end

    @testset "logdet and logabsdet" begin
        @test logdet(A[1,1]) == log(det(A[1,1]))
        @test logdet(A) ≈ log(det(A))
        @test logabsdet(A)[1] ≈ log(abs(det(A)))
        @test logabsdet(Matrix{elty}(-I, n, n))[2] == -1
        infinity = convert(float(elty), Inf)
        @test logabsdet(zeros(elty, n, n)) == (-infinity, zero(elty))
        if elty <: Real
            @test logabsdet(A)[2] == sign(det(A))
            @test_throws DomainError logdet(Matrix{elty}(-I, n, n))
        else
            @test logabsdet(A)[2] ≈ sign(det(A))
        end
        # logabsdet for Number"
        x = A[1, 1] # getting a number of type elty
        X = fill(x, 1, 1)
        @test logabsdet(x)[1] ≈ logabsdet(X)[1]
        @test logabsdet(x)[2] ≈ logabsdet(X)[2]
        # Diagonal, upper, and lower triangular matrices
        chksign(s1, s2) = if elty <: Real s1 == s2 else s1 ≈ s2 end
        D = Matrix(Diagonal(A))
        v, s = logabsdet(D)
        @test v ≈ log(abs(det(D))) && chksign(s, sign(det(D)))
        R = triu(A)
        v, s = logabsdet(R)
        @test v ≈ log(abs(det(R))) && chksign(s, sign(det(R)))
        L = tril(A)
        v, s = logabsdet(L)
        @test v ≈ log(abs(det(L))) && chksign(s, sign(det(L)))
    end

    @testset "det with nonstandard Number type" begin
        elty <: Real && @test det(Dual.(triu(A), zero(A))) isa Dual
    end
    if elty <: Int
        @testset "det no overflow - triangular" begin
            A = diagm([typemax(elty), typemax(elty)])
            @test det(A) == det(float(A))
        end
    end
    @testset "det with units - triangular" begin
        for dim in 0:4
            A = diagm(Furlong.(ones(elty, dim)))
            @test det(A) == Furlong{dim}(one(elty))
        end
    end
end

@testset "diag" begin
    A = Matrix(1.0I, 4, 4)
    @test diag(A) == fill(1, 4)
    @test diag(view(A, 1:3, 1:3)) == fill(1, 3)
    @test diag(view(A, 1:2, 1:2)) == fill(1, 2)
    @test_throws ArgumentError diag(rand(10))
end

@testset "generic axpy" begin
    x = ['a','b','c','d','e']
    y = ['a','b','c','d','e']
    α, β = 'f', 'g'
    @test_throws DimensionMismatch axpy!(α, x, ['g'])
    @test_throws DimensionMismatch axpby!(α, x, β, ['g'])
    @test_throws BoundsError axpy!(α, x, Vector(-1:5), y, Vector(1:7))
    @test_throws BoundsError axpy!(α, x, Vector(1:7), y, Vector(-1:5))
    @test_throws BoundsError axpy!(α, x, Vector(1:7), y, Vector(1:7))
    @test_throws DimensionMismatch axpy!(α, x, Vector(1:3), y, Vector(1:5))
end

@testset "generic syrk & herk" begin
    for T ∈ (BigFloat, Complex{BigFloat}, Quaternion{Float64})
        α = randn(T)
        a = randn(T, 3, 4)
        csmall = similar(a, 3, 3)
        csmall_fallback = similar(a, 3, 3)
        cbig = similar(a, 4, 4)
        cbig_fallback = similar(a, 4, 4)
        mul!(csmall, a, a', real(α), false)
        LinearAlgebra._generic_matmatmul!(csmall_fallback, a, a', real(α), false)
        @test ishermitian(csmall)
        @test csmall ≈ csmall_fallback
        mul!(cbig, a', a, real(α), false)
        LinearAlgebra._generic_matmatmul!(cbig_fallback, a', a, real(α), false)
        @test ishermitian(cbig)
        @test cbig ≈ cbig_fallback
        mul!(csmall, a, transpose(a), α, false)
        LinearAlgebra._generic_matmatmul!(csmall_fallback, a, transpose(a), α, false)
        @test csmall ≈ csmall_fallback
        mul!(cbig, transpose(a), a, α, false)
        LinearAlgebra._generic_matmatmul!(cbig_fallback, transpose(a), a, α, false)
        @test cbig ≈ cbig_fallback
        if T <: Union{Real, Complex}
            @test issymmetric(csmall)
            @test issymmetric(cbig)
        end
        #make sure generic herk is not called for non-real α
        mul!(csmall, a, a', α, false)
        LinearAlgebra._generic_matmatmul!(csmall_fallback, a, a', α, false)
        @test csmall ≈ csmall_fallback
        mul!(cbig, a', a, α, false)
        LinearAlgebra._generic_matmatmul!(cbig_fallback, a', a, α, false)
        @test cbig ≈ cbig_fallback
    end
end

@test !issymmetric(fill(1,5,3))
@test !ishermitian(fill(1,5,3))
@test (x = fill(1,3); cross(x,x) == zeros(3))
@test_throws DimensionMismatch cross(fill(1,3), fill(1,4))
@test_throws DimensionMismatch cross(fill(1,2), fill(1,3))

@test tr(Bidiagonal(fill(1,5),fill(0,4),:U)) == 5


@testset "array and subarray" begin
    for aa in (reshape([1.:6;], (2,3)), fill(float.(rand(Int8,2,2)), 2,3))
        for a in (aa, view(aa, 1:2, 1:2))
            am, an = size(a)
            @testset "Scaling with rmul! and lmul" begin
                @test rmul!(copy(a), 5.) == a*5
                @test lmul!(5., copy(a)) == a*5
                b = randn(2048)
                subB = view(b, :, :)
                @test rmul!(copy(b), 5.) == b*5
                @test rmul!(copy(subB), 5.) == subB*5
                @test lmul!(Diagonal([1.; 2.]), copy(a)) == a.*[1; 2]
                @test lmul!(Diagonal([1; 2]), copy(a)) == a.*[1; 2]
                @test rmul!(copy(a), Diagonal(1.:an)) == a.*Vector(1:an)'
                @test rmul!(copy(a), Diagonal(1:an)) == a.*Vector(1:an)'
                @test_throws DimensionMismatch lmul!(Diagonal(Vector{Float64}(undef,am+1)), a)
                @test_throws DimensionMismatch rmul!(a, Diagonal(Vector{Float64}(undef,an+1)))
            end

            @testset "Scaling with rdiv! and ldiv!" begin
                @test rdiv!(copy(a), 5.) == a/5
                @test ldiv!(5., copy(a)) == a/5
                @test ldiv!(zero(a), 5., copy(a)) == a/5
            end

            @testset "Scaling with 3-argument mul!" begin
                @test mul!(similar(a), 5., a) == a*5
                @test mul!(similar(a), a, 5.) == a*5
                @test mul!(similar(a), Diagonal([1.; 2.]), a) == a.*[1; 2]
                @test mul!(similar(a), Diagonal([1; 2]), a)   == a.*[1; 2]
                @test_throws DimensionMismatch mul!(similar(a), Diagonal(Vector{Float64}(undef, am+1)), a)
                @test_throws DimensionMismatch mul!(Matrix{Float64}(undef, 3, 2), a, Diagonal(Vector{Float64}(undef, an+1)))
                @test_throws DimensionMismatch mul!(similar(a), a, Diagonal(Vector{Float64}(undef, an+1)))
                @test mul!(similar(a), a, Diagonal(1.:an)) == a.*Vector(1:an)'
                @test mul!(similar(a), a, Diagonal(1:an))  == a.*Vector(1:an)'

                @testset "different axes" begin
                    O = OffsetArray(similar(a), ntuple(_->2, ndims(a)))
                    @test mul!(O, a, 2) == OffsetArray(2a, axes(O))
                    @test mul!(O, 2, a) == OffsetArray(2a, axes(O))
                end
            end

            @testset "Scaling with 5-argument mul!" begin
                @test mul!(copy(a), 5., a, 10, 100) == a*150
                @test mul!(copy(a), a, 5., 10, 100) == a*150
                @test mul!(vec(copy(a)), 5., a, 10, 100) == vec(a*150)
                @test mul!(vec(copy(a)), a, 5., 10, 100) == vec(a*150)
                @test_throws DimensionMismatch mul!([vec(copy(a)); 0], 5., a, 10, 100)
                @test_throws DimensionMismatch mul!([vec(copy(a)); 0], a, 5., 10, 100)
                @test mul!(copy(a), Diagonal([1.; 2.]), a, 10, 100) == 10a.*[1; 2] .+ 100a
                @test mul!(copy(a), Diagonal([1; 2]), a, 10, 100)   == 10a.*[1; 2] .+ 100a
                @test mul!(copy(a), a, Diagonal(1.:an), 10, 100) == 10a.*Vector(1:an)' .+ 100a
                @test mul!(copy(a), a, Diagonal(1:an), 10, 100)  == 10a.*Vector(1:an)' .+ 100a

                @testset "different axes" begin
                    if eltype(a) <: Number
                        O = OffsetArray(ones(size(a)), ntuple(_->2, ndims(a)))
                        @test mul!(copy(O), a, 2, 3, 4) == OffsetArray(6a .+ 4, axes(O))
                        @test mul!(copy(O), 2, a, 3, 4) == OffsetArray(6a .+ 4, axes(O))
                        @test mul!(copy(O), a, 2, 3, 0) == OffsetArray(6a, axes(O))
                        @test mul!(copy(O), 2, a, 3, 0) == OffsetArray(6a, axes(O))
                        @test mul!(copy(O), a, 2, 1, 4) == OffsetArray(2a .+ 4, axes(O))
                        @test mul!(copy(O), 2, a, 1, 4) == OffsetArray(2a .+ 4, axes(O))
                        @test mul!(copy(O), a, 2, 1, 0) == OffsetArray(2a, axes(O))
                        @test mul!(copy(O), 2, a, 1, 0) == OffsetArray(2a, axes(O))
                    end
                end
            end
        end
    end
end

@testset "scale real matrix by complex type" begin
    @test_throws InexactError rmul!([1.0], 2.0im)
    @test isequal([1.0] * 2.0im,             ComplexF64[2.0im])
    @test isequal(2.0im * [1.0],             ComplexF64[2.0im])
    @test isequal(Float32[1.0] * 2.0f0im,    ComplexF32[2.0im])
    @test isequal(Float32[1.0] * 2.0im,      ComplexF64[2.0im])
    @test isequal(Float64[1.0] * 2.0f0im,    ComplexF64[2.0im])
    @test isequal(Float32[1.0] * big(2.0)im, Complex{BigFloat}[2.0im])
    @test isequal(Float64[1.0] * big(2.0)im, Complex{BigFloat}[2.0im])
    @test isequal(BigFloat[1.0] * 2.0im,     Complex{BigFloat}[2.0im])
    @test isequal(BigFloat[1.0] * 2.0f0im,   Complex{BigFloat}[2.0im])
end
@testset "* and mul! for non-commutative scaling" begin
    q = Quaternion(0.44567, 0.755871, 0.882548, 0.423612)
    qmat = [Quaternion(0.015007, 0.355067, 0.418645, 0.318373)]
    @test lmul!(q, copy(qmat)) != rmul!(copy(qmat), q)
    @test q*qmat ≉ qmat*q
    @test conj(q*qmat) ≈ conj(qmat)*conj(q)
    @test q * (q \ qmat) ≈ qmat ≈ (qmat / q) * q
    @test q\qmat ≉ qmat/q
    alpha = Quaternion(rand(4)...)
    beta = Quaternion(0, 0, 0, 0)
    @test mul!(copy(qmat), qmat, q, alpha, beta) ≈ qmat * q * alpha
    @test mul!(copy(qmat), q, qmat, alpha, beta) ≈ q * qmat * alpha
end
@testset "ops on Numbers" begin
    @testset for elty in [Float32,Float64,ComplexF32,ComplexF64]
        a = rand(elty)
        @test tr(a)            == a
        @test rank(zero(elty)) == 0
        @test rank(one(elty))  == 1
        @test !isfinite(cond(zero(elty)))
        @test cond(a)          == one(elty)
        @test cond(a,1)        == one(elty)
        @test issymmetric(a)
        @test ishermitian(one(elty))
        @test det(a) == a
        @test norm(a) == abs(a)
        @test norm(a, 0) == 1
        @test norm(0, 0) == 0
    end

    @test !issymmetric(NaN16)
    @test !issymmetric(NaN32)
    @test !issymmetric(NaN)
    @test norm(NaN)    === NaN
    @test norm(NaN, 0) === NaN
end

@test rank(zeros(4)) == 0
@test rank(1:10) == 1
@test rank(fill(0, 0, 0)) == 0
@test rank([1.0 0.0; 0.0 0.9],0.95) == 1
@test rank([1.0 0.0; 0.0 0.9],rtol=0.95) == 1
@test rank([1.0 0.0; 0.0 0.9],atol=0.95) == 1
@test rank([1.0 0.0; 0.0 0.9],atol=0.95,rtol=0.95)==1
@test qr(big.([0 1; 0 0])).R == [0 1; 0 0]

@test norm([2.4e-322, 4.4e-323]) ≈ 2.47e-322
@test norm([2.4e-322, 4.4e-323], 3) ≈ 2.4e-322
@test_throws ArgumentError opnorm(Matrix{Float64}(undef,5,5),5)

# operator norm for zero-dimensional domain is zero (see #40370)
@testset "opnorm" begin
    for m in (0, 1, 2)
        @test @inferred(opnorm(fill(1,0,m))) == 0.0
        @test @inferred(opnorm(fill(1,m,0))) == 0.0
    end
    for m in (1, 2)
        @test @inferred(opnorm(fill(1im,1,m))) ≈ sqrt(m)
        @test @inferred(opnorm(fill(1im,m,1))) ≈ sqrt(m)
    end
    @test @inferred(opnorm(fill(1,2,2))) ≈ 2
end

@testset "norm > opnorm" begin
    X = [1 0; 0 1]; Y = X + [1 0; 0 2]*1e-3
    @test !isapprox(X, Y, atol=0.0021) # norm(X - Y) > opnorm(X - Y)
    for (X, Y) in ((X, Y), (Diagonal(X), Diagonal(Y)))
        @test isapprox(X, Y, atol=0.0021, norm=opnorm) && !isapprox(X, Y, atol=0.00199, norm=opnorm)
    end
end

@testset "the type of norm(x, p) is that of all elements for -1 <= p <= 1, p != 0 (Verne #3817)" begin
    for v in ((Float16(300), 7.0e4), (7.0e4, Float16(300)))
        @test norm(v, 0.5) === norm((x for x in v), 0.5) === norm(Any[v...], 0.5) ≈ (sqrt(300) + sqrt(7.0e4))^2
        @test norm(v, -1) isa Float64
        @test norm(v, 0) === typeof(v[1])(2) # a count is exact in either type
    end
    for p in (-1, -0.5, 0.5, 1)
        @test norm(Any[0.1f0, big"0.3"], p)::BigFloat == norm(Any[big"0.3", 0.1f0], p)::BigFloat
    end
end

@testset "values of norm for iterators that Julia 1.14 had right (Verne #3773)" begin
    @test norm(skipmissing([Iterators.Stateful([0.0, Inf])]), 1) === Inf
    @test norm(x for x in Float16[108, 132, 166]) === Float16(238)
    @test norm(x for x in Float16.(1:2330)) === Float16(64960)
    @test norm(x for x in Complex{Rational{Int8}}[12, 1//0]) === Inf
end

@testset "the last bit of norm(x, p) doesn't depend on the repair of x^p (Verne #917)" begin
    for (x, p, r) in (([3.1, 3.2], 5, 3.620221543398496), ([8.1, 8.2], 5, 9.362596223328081),
                      ([3.1, 3.2], 6, 3.537979619830357), ([10.1, 10.2], 7, 11.207324248340353),
                      ([4.1, 4.2, 4.3], -3, 2.909916413601036))
        @test norm(x, p) === norm(Tuple(x), p) === norm((y for y in x), p) === norm(x, float(p)) === norm(x, p//1) === norm(x, big(p)) === r
        @test norm([-1e200x; 0.0][1:length(x)], p) ≈ 1e200r
    end
end

@testset "norm reads the elements of an iterator once (Verne #3773)" begin
    channel(v) = Channel{eltype(v)}(c -> foreach(x -> put!(c, x), v))
    for v in ([1, 2, 3], [3.0, -1.0, 0.0, 2.0], [1e200, -3e200, 1e-3], [1e-200, 3e-200, 2e-200],
              [1e-200, 2.0, 1e180], [1f30, 2f30], Float16[300, 400], [1.0, Inf, 2.0], [1.0, NaN],
              [im, 2 + im], [[1, 2], [3, 4]], [0.0, 0.0], [5]),
        p in (2, 1, Inf, -Inf, 0, 3, 0.5, -1, -2)
        expected = norm(v, p)
        for itr in (Iterators.Stateful(v), channel(v), (x for x in Iterators.Stateful(v)), (x for x in v))
            @test norm(itr, p) ≈ expected nans=true
        end
        @test norm(Iterators.Stateful(v)) ≈ norm(v) nans=true
    end
    # to the last bit as for an iterator that can be read again
    for v in (Any[1, big(3)], Any[0.1f0, big"0.3", 7], Any[1.0, big(2)], Any[3f0, big"2.0", 1], Real[0.1, 0.2f0, 1//3],
              [0.1, 0.2, 0.3], [1e200, 3e199, 1e180], [1e-200, 3e-190, 7e-200], Float32[1e30, 3e29]),
        p in (-3, -1, 0.5, 1, 2, 3, 4.7, big"1.5")
        a = norm((x for x in v), p)
        b = norm(Base.Generator(identity, v), p)
        c = p == 2 ? LinearAlgebra.generic_norm2(Base.Generator(identity, v)) :
            p == 1 ? mapfoldl(float ∘ norm, +, v) : LinearAlgebra.generic_normp(Base.Generator(identity, v), p)
        @test a === b || a isa BigFloat && a == b
        @test a === c || a isa BigFloat && a == c
        @test norm(Iterators.Stateful(v), p) == norm(v, p)
    end
    @test norm((x for x in Any[0.1f0, big"0.3", 7]), 3) == norm(Any[0.1f0, big"0.3", 7], 3)
    # an iterator that writes each element into the same array
    buffer = zeros(2)
    @test norm(copyto!(buffer, x) for x in ([1.0, 2.0], [2.0, 4.0])) == 5
    @test norm(skipmissing([1, missing, -2]), 1) === 3.0
    # elements that are consumed
    for p in (-Inf, -2, -1, 0.5, 1, 2, 3, Inf)
        nested() = [Iterators.Stateful([3.0, 4.0]), Iterators.Stateful([12.0])]
        @test norm(nested(), p) === norm(Tuple(nested()), p) === norm((x for x in nested()), p) === norm([5.0, 12.0], p)
        @test norm([nested(), nested()], p) === norm([[[3.0, 4.0], [12.0]], [[3.0, 4.0], [12.0]]], p)
    end
    # the length isn't needed for these, and some iterators don't have it
    nolength = Iterators.Stateful(Iterators.takewhile(<(4), Any[1, 2.0, 3, 4]))
    @test norm(nolength, 0.5) == norm(Any[1, 2.0, 3], 0.5)
    x = [sin(i) for i in 1:100]
    @test norm(Iterators.take(Iterators.Stateful(x), 60), 1) === norm(x[1:60], 1)
    x = [[sin(i), cos(i)] * exp(i / 50) for i in 1:1100]
    @test all(n -> norm(Iterators.Stateful(x[1:n]), 1) === norm(x[1:n], 1), 1:1100)
    @test norm(Iterators.Stateful([1, 2, 3]), 1) === 6.0
    @test norm(Iterators.Stateful(Int[])) === norm(channel(Float64[]), 1) === 0.0
    @test norm(Iterators.Stateful([1, missing]), 2) === missing
    # the length needn't be known
    @test norm(x for x in 1:4 if iseven(x)) ≈ sqrt(20)
    @test norm(skipmissing([3, missing, 4])) === 5.0
    calls = Ref(0)
    @test norm((calls[] += 1; x) for x in [3, 4]) === 5.0
    @test calls[] == 2
    f(v) = norm(2x for x in v)
    v = [1.0, 2.0]
    @test @inferred(f(v)) === norm(2v)
    # only the 2-norm and p-norms with abs(p) > 1 keep the elements
    g(v, p) = norm((2x for x in v), p)
    g(v, 1); g(v, Inf); g(v, 0.5)
    @test (@allocated g(v, 1)) == (@allocated g(v, Inf)) == (@allocated g(v, 0.5)) == 0
end

@testset "generic norm for arrays of arrays" begin
    x = Vector{Int}[[1,2], [3,4]]
    @test @inferred(norm(x)) ≈ sqrt(30)
    @test norm(x, 0) == length(x)
    @test norm(x, 1) ≈ 5+sqrt(5)
    @test norm(x, 3) ≈ cbrt(5^3  +sqrt(5)^3)
end

@testset "norm of transpose/adjoint equals norm of parent #32739" begin
    for t in (transpose, adjoint), elt in (Float32, Float64, BigFloat, ComplexF32, ComplexF64, Complex{BigFloat})
        # Vector/matrix of scalars
        for sz in ((2,), (2, 3))
            A = rand(elt, sz...)
            Aᵀ = t(A)
            @test norm(Aᵀ) ≈ norm(Matrix(Aᵀ))
        end

        # Vector/matrix of vectors/matrices
        for sz_outer in ((2,), (2, 3)), sz_inner in ((3,), (1, 2))
            A = [rand(elt, sz_inner...) for _ in CartesianIndices(sz_outer)]
            Aᵀ = t(A)
            @test norm(Aᵀ) ≈ norm(Matrix(Matrix.(Aᵀ)))
        end
    end
end

@testset "rotate! and reflect!" begin
    x = rand(ComplexF64, 10)
    y = rand(ComplexF64, 10)
    c = rand(Float64)
    s = rand(ComplexF64)

    x2 = copy(x)
    y2 = copy(y)
    rotate!(x, y, c, s)
    @test x ≈ c*x2 + s*y2
    @test y ≈ -conj(s)*x2 + c*y2
    @test_throws DimensionMismatch rotate!([x; x], y, c, s)

    x3 = copy(x)
    y3 = copy(y)
    reflect!(x, y, c, s)
    @test x ≈ c*x3 + s*y3
    @test y ≈ conj(s)*x3 - c*y3
    @test_throws DimensionMismatch reflect!([x; x], y, c, s)
end

@testset "LinearAlgebra.reflectorApply!" begin
    for T in (Float64, ComplexF64)
        x = rand(T, 6)
        τ = rand(T)
        A = rand(T, 6)
        B = LinearAlgebra.reflectorApply!(x, τ, copy(A))
        C = LinearAlgebra.reflectorApply!(x, τ, reshape(copy(A), (length(A), 1)))
        @test B[1] ≈ C[1] ≈ A[1] - conj(τ)*(A[1] + dot(x[2:end], A[2:end]))
        @test B[2:end] ≈ C[2:end] ≈ A[2:end] - conj(τ)*(A[1] + dot(x[2:end], A[2:end]))*x[2:end]
    end
    # the two kernels agree with each other and with the definition, also for non-commutative
    # elements
    for T in (Float64, ComplexF64, Quaternion{Float64})
        x = randn(T, 6)
        τ = randn(T)
        A = randn(T, 6, 3)
        v = [one(T); x[2:end]]
        H = I - v*conj(τ)*v'
        B = LinearAlgebra.reflectorApplyNumeric!(x, τ, copy(A))
        C = LinearAlgebra.reflectorApplyLoop!(x, τ, copy(A))
        @test B ≈ C ≈ H*A
        @test LinearAlgebra.reflectorApply!(x, τ, copy(A)) == B   # numeric elements: `dot`-based kernel
    end
    # elements of `A` that are vectors: apply the reflector to each component
    x = randn(6)
    τ = randn()
    A1, A2 = randn(6, 3), randn(6, 3)
    A = [SizedArray{(2,)}([A1[i, j], A2[i, j]]) for i in axes(A1, 1), j in axes(A1, 2)]
    B = LinearAlgebra.reflectorApply!(x, τ, copy(A))
    @test B == LinearAlgebra.reflectorApplyLoop!(x, τ, copy(A))
    @test all(b -> b isa SizedArray{(2,),Float64}, B)
    B1, B2 = LinearAlgebra.reflectorApply!(x, τ, copy(A1)), LinearAlgebra.reflectorApply!(x, τ, copy(A2))
    @test all(i -> B[i].data ≈ [B1[i], B2[i]], eachindex(B))
    @test_throws DimensionMismatch LinearAlgebra.reflectorApplyLoop!(x[1:5], τ, copy(A))
end

@testset "axp(b)y! for element type without commutative multiplication" begin
    α = [1 2; 3 4]
    β = [5 6; 7 8]
    x = fill([ 9 10; 11 12], 3)
    y = fill([13 14; 15 16], 3)
    axpy = axpy!(α, x, deepcopy(y))
    axpby = axpby!(α, x, β, deepcopy(y))
    @test axpy == x .* [α] .+ y
    @test axpy != [α] .* x .+ y
    @test axpby == x .* [α] .+ y .* [β]
    @test axpby != [α] .* x .+ [β] .* y
    axpy = axpy!(zero(α), x, deepcopy(y))
    axpby = axpby!(zero(α), x, one(β), deepcopy(y))
    @test axpy == y
    @test axpy == y
    @test axpby == y
    @test axpby == y
end

@testset "axpy! for x and y of different dimensions" begin
    α = 5
    x = 2:5
    y = fill(1, 2, 4)
    rx = [1 4]
    ry = [2 8]
    @test axpy!(α, x, rx, y, ry) == [1 1 1 1; 11 1 1 26]
end

@testset "axp(b)y! for non strides input" begin
    a = rand(5, 5)
    @test axpby!(1, Hermitian(a), 1, zeros(size(a))) == Hermitian(a)
    @test axpby!(1, 1.:5, 1, zeros(5)) == 1.:5
    @test axpy!(1, Hermitian(a), zeros(size(a))) == Hermitian(a)
    @test axpy!(1, 1.:5, zeros(5)) == 1.:5
end

@testset "LinearAlgebra.axp(b)y! for stride-vector like input" begin
    for T in (Float32, Float64, ComplexF32, ComplexF64)
        a = rand(T, 5, 5)
        @test axpby!(1, view(a, :, 1:5), 1, zeros(T, size(a))) == a
        @test axpy!(1, view(a, :, 1:5), zeros(T, size(a))) == a
        b = view(a, 25:-2:1)
        @test axpby!(1, b, 1, zeros(T, size(b))) == b
        @test axpy!(1, b, zeros(T, size(b))) == b
    end
end

@testset "norm and normalize!" begin
    vr = [3.0, 4.0]
    for Tr in (Float32, Float64)
        for T in (Tr, Complex{Tr})
            v = convert(Vector{T}, vr)
            @test norm(v) == 5.0
            w = normalize(v)
            @test norm(w - [0.6, 0.8], Inf) < eps(Tr)
            @test norm(w) == 1.0
            @test norm(normalize!(copy(v)) - w, Inf) < eps(Tr)
            @test isempty(normalize!(T[]))
        end
    end
    a = [[1,2], [3,4]]
    na = @inferred normalize(a)
    @test norm(na) ≈ 1
    @test na isa Vector{Vector{Float64}}
    @test normalize!(convert(Vector{Vector{Float64}}, a)) ≈ na
end

@testset "normalize for multidimensional arrays" begin

    for arr in (
        fill(10.0, ()),  # 0 dim
        [1.0],           # 1 dim
        [1.0 2.0 3.0; 4.0 5.0 6.0], # 2-dim
        rand(1,2,3),                # higher dims
        rand(1,2,3,4),
        Dual.(randn(2,3), randn(2,3)),
        OffsetArray([-1,0], (-2,))  # no index 1
    )
        @test normalize(arr) == normalize!(copy(arr))
        @test size(normalize(arr)) == size(arr)
        @test axes(normalize(arr)) == axes(arr)
        @test vec(normalize(arr)) == normalize(vec(arr))
    end

    @test typeof(normalize([1 2 3; 4 5 6])) == Array{Float64,2}
end

@testset "normalize for scalars" begin
    @test normalize(8.0) == 1.0
    @test normalize(-3.0) == -1.0
    @test normalize(-3.0, 1) == -1.0
    @test isnan(normalize(0.0))
end

@testset "Issue #30466" begin
    @test norm([typemin(Int), typemin(Int)], Inf) == -float(typemin(Int))
    @test norm([typemin(Int), typemin(Int)], 1) == -2float(typemin(Int))
end

@testset "potential overflow in normalize!" begin
    δ = nextfloat(0.0)
    v = [δ, -δ]

    @test norm(v) === 5.0e-324
    w = normalize(v)
    @test w ≈ [1/√2, -1/√2]
    @test norm(normalize!(v) - w, Inf) < eps()
end

@testset "normalize with Infs. Issue 29681." begin
    for f in (normalize, normalize!)
        @test all(isequal.(f([1, -1, Inf]),
                           [0.0, -0.0, NaN]))
        @test all(isequal.(f([complex(1), complex(0, -1), complex(Inf, -Inf)]),
                           [0.0 + 0.0im, 0.0 - 0.0im, NaN + NaN*im]))
    end
end

@testset "norm correctly promotes abstractly-typed vectors" begin
    v = Real[1, randn(), 2f0, big(π)]
    w = Number[1, randn(ComplexF64), 2f0, big(π)]
    for p in (1, 2, Inf), x in (v, w)
        @test norm(x, p) == norm(big.(x), p)
    end
end

@testset "Issue 14657" begin
    @test det([true false; false true]) == det(Matrix(1I, 2, 2))
end

@test_throws ArgumentError LinearAlgebra.char_uplo(:Z)

@testset "Issue 17650" begin
    @test [0.01311489462160816, Inf] ≈ [0.013114894621608135, Inf]
end

@testset "Issue 19035" begin
    @test LinearAlgebra.promote_leaf_eltypes([1, 2, [3.0, 4.0]]) == Float64
    @test LinearAlgebra.promote_leaf_eltypes([[1,2, [3,4]], 5.0, [6im, [7.0, 8.0]]]) == ComplexF64
    @test [1, 2, 3] ≈ [1, 2, 3]
    @test [[1, 2], [3, 4]] ≈ [[1, 2], [3, 4]]
    @test [[1, 2], [3, 4]] ≈ [[1.0-eps(), 2.0+eps()], [3.0+2eps(), 4.0-1e8eps()]]
    @test [[1, 2], [3, 4]] ≉ [[1.0-eps(), 2.0+eps()], [3.0+2eps(), 4.0-1e9eps()]]
    @test [[1,2, [3,4]], 5.0, [6im, [7.0, 8.0]]] ≈ [[1,2, [3,4]], 5.0, [6im, [7.0, 8.0]]]
end

@testset "promote_leaf_eltypes with non-concrete eltypes (issue #1083)" begin
    P = LinearAlgebra.promote_leaf_eltypes
    # abstract eltypes are narrowed to the promoted types of the leaves
    for T in (Any, Number, Real, AbstractFloat, Union{Number,Missing}, Union{Real,Missing},
              Union{AbstractFloat,Missing}, Union{AbstractFloat,Int}, Union{Float32,Float64},
              Union{Int,Float64})
        @test P(T[824.9999999999999]) === Float64
        @test T[824.9999999999999] ≈ [825]
        @test [825] ≈ T[824.9999999999999]
        @test T[824.9999999999999] ≉ [825] rtol=0
    end
    @test P(Real[1, 2.0]) === Float64
    @test P(Number[1, 2.0f0]) === Float32
    @test P(Number[1, 2.0im]) === ComplexF64
    @test P(Real[1, 2//3]) === Rational{Int}
    @test P(Real[1.0f0, big(2.0)]) === BigFloat
    @test P(Tuple{Real,Real}((1, 2.0))) === Float64
    # nested arrays with abstract element types
    @test P(Vector{Real}[[1, 2.0], [3]]) === Float64
    @test P(AbstractVector{Real}[Real[1, 2.0f0], Int[3]]) === Float32
    @test P(Vector{Number}[Number[1], Number[2, 3.0im]]) === ComplexF64
    @test P(Vector{Any}[Any[1], Any[2, [3.0im]]]) === ComplexF64
    @test Vector{Real}[Real[1.0, 2.0], Real[3.0]] ≈ [[1.0, 2.0], [3.0 + 1e-10]]
    # empty arrays with abstract or bottom eltypes
    @test P(Number[]) === Bool
    @test P(Vector{Real}[]) === Bool
    @test P(Union{}[]) === Bool
    @test AbstractFloat[] ≈ Int[]
    # concrete eltypes still short-circuit, and remain inferrable
    @test @inferred(P([1.0, 2.0])) === Float64
    @test @inferred(P([[1.0f0], [2.0f0]])) === Float32
    @test @inferred(P((1.0, 2.0))) === Float64
    @test @inferred(P((1, 2.0))) === Float64
    @test @inferred(P((1, (2.0f0, 3)))) === Float32
    @test @inferred(P(AbstractVector{Float64}[[1.0]])) === Float64
    @test P(Complex{Real}[1 + 2im]) === Complex{Real}
    # UniformScaling comparisons
    @test Real[1.0 0; 0 1.0+1e-10] ≈ I
    @test Real[1.0 0; 0 1.0+1e-10] ≉ I(2) rtol=0
end

@testset "Issue 40128" begin
    @test det(BigInt[9 1 8 0; 0 0 8 7; 7 6 8 3; 2 9 7 7])::BigInt == -1
    @test det(BigInt[1 big(2)^65+1; 3 4])::BigInt == (4 - 3*(big(2)^65+1))
    @test det(BigInt[big(2)^65+1 1; 0 big(2)^65-1])::BigInt == big(2)^130 - 1
end

# Minimal modulo number type - but not subtyping Number
struct ModInt{n}
    k
    ModInt{n}(k) where {n} = new(mod(k,n))
    ModInt{n}(k::ModInt{n}) where {n} = k
end
Base.:+(a::ModInt{n}, b::ModInt{n}) where {n} = ModInt{n}(a.k + b.k)
Base.:-(a::ModInt{n}, b::ModInt{n}) where {n} = ModInt{n}(a.k - b.k)
Base.:*(a::ModInt{n}, b::ModInt{n}) where {n} = ModInt{n}(a.k * b.k)
Base.:-(a::ModInt{n}) where {n} = ModInt{n}(-a.k)
Base.inv(a::ModInt{n}) where {n} = ModInt{n}(invmod(a.k, n))
Base.:/(a::ModInt{n}, b::ModInt{n}) where {n} = a*inv(b)

Base.isfinite(a::ModInt{n}) where {n} = isfinite(a.k)
Base.zero(::Type{ModInt{n}}) where {n} = ModInt{n}(0)
Base.zero(::ModInt{n}) where {n} = ModInt{n}(0)
Base.one(::Type{ModInt{n}}) where {n} = ModInt{n}(1)
Base.one(::ModInt{n}) where {n} = ModInt{n}(1)
Base.conj(a::ModInt{n}) where {n} = a
LinearAlgebra.lupivottype(::Type{ModInt{n}}) where {n} = RowNonZero()
Base.adjoint(a::ModInt{n}) where {n} = ModInt{n}(conj(a))
Base.transpose(a::ModInt{n}) where {n} = a  # see Issue 20978
LinearAlgebra.Adjoint(a::ModInt{n}) where {n} = adjoint(a)
LinearAlgebra.Transpose(a::ModInt{n}) where {n} = transpose(a)

@testset "scalar type of the right-hand side in ldiv" begin
    _scalartype = LinearAlgebra._scalartype
    @test _scalartype(Float64) === Float64
    @test _scalartype(Complex{Int}) === Complex{Int}
    @test _scalartype(Furlong{1,Float64}) === Furlong{1,Float64}
    @test _scalartype(ModInt{2}) === ModInt{2}          # a scalar type that is not a `Number`
    @test _scalartype(Vector{Float64}) === Float64      # vector-valued elements
    @test _scalartype(Vector{Vector{ComplexF32}}) === ComplexF32
    @test _scalartype(Any) === Any
    # homogeneous containers of a concrete scalar type are not iterated by `promote_leaf_eltypes`
    @test LinearAlgebra.promote_leaf_eltypes(ModInt{2}.([1, 0])) === ModInt{2}
    @test LinearAlgebra.promote_leaf_eltypes((ModInt{2}(1), ModInt{2}(0))) === ModInt{2}
    # the factorization is promoted to the scalar type of the solution, keeping its units
    A = [4.0 1.0; 1.0 3.0]
    x = lu(Float32.(A)) \ Furlong.([1.0, 2.0])
    @test x isa Vector{Furlong{1,Float64}}
    @test map(x -> x.val, x) ≈ A \ [1.0, 2.0]
    @test lu(Float32.(A)) \ [1.0, 2.0] isa Vector{Float64}
    # vector-valued right-hand side (#904): the elements of `b` are (static) vectors
    b = [SizedArray{(2,)}([1.0, 2.0]), SizedArray{(2,)}([3.0, 4.0])]
    @test _scalartype(eltype(b)) === Float64
    X = A \ [1.0 2.0; 3.0 4.0]   # the same system, component by component
    for F in (lu(A), lu(Float32.(A)), cholesky(A), qr(A))
        x = F \ b
        @test x isa Vector{<:SizedArray{(2,),Float64}}
        @test all(i -> x[i].data ≈ X[i, :], 1:2)
        @test all(((y, z),) -> y.data ≈ z.data, zip(A * x, b))
    end
    @test ldiv!(lu(A), copy(b)) isa Vector{<:SizedArray{(2,),Float64}}
    # the generic `\` derives the solution type from the scalar type of the right-hand side
    for M in (A, Float32.(A), [4 1; 1 3], Tridiagonal(A), hessenberg(A))
        x = M \ b
        @test x isa Vector{<:SizedArray{(2,),Float64}}
        @test all(i -> x[i].data ≈ X[i, :], 1:2)
    end
    # least squares, through the pivoted QR
    At = [A; 1.0 1.0]
    Xt = At \ [1.0 2.0; 3.0 4.0; 1.0 2.0]
    x = At \ vcat(b, [b[1]])
    @test x isa Vector{<:SizedArray{(2,),Float64}}
    @test all(i -> x[i].data ≈ Xt[i, :], 1:2)
end

@testset "Issue 22042" begin
    A = [ModInt{2}(1) ModInt{2}(0); ModInt{2}(1) ModInt{2}(1)]
    b = [ModInt{2}(1), ModInt{2}(0)]

    @test A*(A\b) == b
    @test A*(lu(A)\b) == b
    @test A*(lu(A, NoPivot())\b) == b
    @test A*(lu(A, RowNonZero())\b) == b
    @test_throws MethodError lu(A, RowMaximum())

    # Needed for pivoting:
    Base.abs(a::ModInt{n}) where {n} = a
    Base.:<(a::ModInt{n}, b::ModInt{n}) where {n} = a.k < b.k
    @test A*(lu(A, RowMaximum())\b) == b

    A = [ModInt{2}(0) ModInt{2}(1); ModInt{2}(1) ModInt{2}(1)]
    @test A*(A\b) == b
    @test A*(lu(A)\b) == b
    @test A*(lu(A, RowMaximum())\b) == b
    @test A*(lu(A, RowNonZero())\b) == b
end

@testset "Issue 18742" begin
    @test_throws DimensionMismatch ones(4,5)/zeros(3,6)
    @test_throws DimensionMismatch ones(4,5)\zeros(3,6)
end
@testset "fallback throws properly for AbstractArrays with dimension > 2" begin
    @test_throws ErrorException adjoint(rand(2,2,2,2))
    @test_throws ErrorException transpose(rand(2,2,2,2))
end

@testset "generic functions for checking whether matrices have banded structure" begin
    pentadiag = [1 2 3; 4 5 6; 7 8 9]
    tridiag   = diagm(-1=>1:6, 1=>1:6)
    tridiagG  = GenericArray(tridiag)
    Tridiag   = Tridiagonal(tridiag)
    ubidiag   = [1 2 0; 0 5 6; 0 0 9]
    ubidiagG  = GenericArray(ubidiag)
    uBidiag   = Bidiagonal(ubidiag, :U)
    lbidiag   = [1 0 0; 4 5 0; 0 8 9]
    lbidiagG  = GenericArray(lbidiag)
    lBidiag   = Bidiagonal(lbidiag, :L)
    adiag     = [1 0 0; 0 5 0; 0 0 9]
    adiagG    = GenericArray(adiag)
    aDiag     = Diagonal(adiag)
    @testset "istriu" begin
        @test !istriu(pentadiag)
        @test istriu(pentadiag, -2)
        @test !istriu(tridiag)
        @test istriu(tridiag) == istriu(tridiagG) == istriu(Tridiag)
        @test istriu(tridiag, -1)
        @test istriu(tridiag, -1) == istriu(tridiagG, -1) == istriu(Tridiag, -1)
        @test istriu(ubidiag)
        @test istriu(ubidiag) == istriu(ubidiagG) == istriu(uBidiag)
        @test !istriu(ubidiag, 1)
        @test istriu(ubidiag, 1) == istriu(ubidiagG, 1) == istriu(uBidiag, 1)
        @test !istriu(lbidiag)
        @test istriu(lbidiag) == istriu(lbidiagG) == istriu(lBidiag)
        @test istriu(lbidiag, -1)
        @test istriu(lbidiag, -1) == istriu(lbidiagG, -1) == istriu(lBidiag, -1)
        @test istriu(adiag)
        @test istriu(adiag) == istriu(adiagG) == istriu(aDiag)
    end
    @testset "istril" begin
        @test !istril(pentadiag)
        @test istril(pentadiag, 2)
        @test !istril(tridiag)
        @test istril(tridiag) == istril(tridiagG) == istril(Tridiag)
        @test istril(tridiag, 1)
        @test istril(tridiag, 1) == istril(tridiagG, 1) == istril(Tridiag, 1)
        @test !istril(ubidiag)
        @test istril(ubidiag) == istril(ubidiagG) == istril(ubidiagG)
        @test istril(ubidiag, 1)
        @test istril(ubidiag, 1) == istril(ubidiagG, 1) == istril(uBidiag, 1)
        @test istril(lbidiag)
        @test istril(lbidiag) == istril(lbidiagG) == istril(lBidiag)
        @test !istril(lbidiag, -1)
        @test istril(lbidiag, -1) == istril(lbidiagG, -1) == istril(lBidiag, -1)
        @test istril(adiag)
        @test istril(adiag) == istril(adiagG) == istril(aDiag)
    end
    @testset "isbanded" begin
        @test isbanded(pentadiag, -2, 2)
        @test !isbanded(pentadiag, -1, 2)
        @test !isbanded(pentadiag, -2, 1)
        @test isbanded(tridiag, -1, 1)
        @test isbanded(tridiag, -1, 1) == isbanded(tridiagG, -1, 1) == isbanded(Tridiag, -1, 1)
        @test !isbanded(tridiag, 0, 1)
        @test isbanded(tridiag, 0, 1) == isbanded(tridiagG, 0, 1) == isbanded(Tridiag, 0, 1)
        @test !isbanded(tridiag, -1, 0)
        @test isbanded(tridiag, -1, 0) == isbanded(tridiagG, -1, 0) == isbanded(Tridiag, -1, 0)
        @test isbanded(ubidiag, 0, 1)
        @test isbanded(ubidiag, 0, 1) == isbanded(ubidiagG, 0, 1) == isbanded(uBidiag, 0, 1)
        @test !isbanded(ubidiag, 1, 1)
        @test isbanded(ubidiag, 1, 1) == isbanded(ubidiagG, 1, 1) == isbanded(uBidiag, 1, 1)
        @test !isbanded(ubidiag, 0, 0)
        @test isbanded(ubidiag, 0, 0) == isbanded(ubidiagG, 0, 0) == isbanded(uBidiag, 0, 0)
        @test isbanded(lbidiag, -1, 0)
        @test isbanded(lbidiag, -1, 0) == isbanded(lbidiagG, -1, 0) == isbanded(lBidiag, -1, 0)
        @test !isbanded(lbidiag, 0, 0)
        @test isbanded(lbidiag, 0, 0) == isbanded(lbidiagG, 0, 0) == isbanded(lBidiag, 0, 0)
        @test !isbanded(lbidiag, -1, -1)
        @test isbanded(lbidiag, -1, -1) == isbanded(lbidiagG, -1, -1) == isbanded(lBidiag, -1, -1)
        @test isbanded(adiag, 0, 0)
        @test isbanded(adiag, 0, 0) == isbanded(adiagG, 0, 0) == isbanded(aDiag, 0, 0)
        @test !isbanded(adiag, -1, -1)
        @test isbanded(adiag, -1, -1) == isbanded(adiagG, -1, -1) == isbanded(aDiag, -1, -1)
        @test !isbanded(adiag, 1, 1)
        @test isbanded(adiag, 1, 1) == isbanded(adiagG, 1, 1) == isbanded(aDiag, 1, 1)
    end
    @testset "isdiag" begin
        @test !isdiag(tridiag)
        @test isdiag(tridiag) == isdiag(tridiagG) == isdiag(Tridiag)
        @test !isdiag(ubidiag)
        @test isdiag(ubidiag) == isdiag(ubidiagG) == isdiag(uBidiag)
        @test !isdiag(lbidiag)
        @test isdiag(lbidiag) == isdiag(lbidiagG) == isdiag(lBidiag)
        @test isdiag(adiag)
        @test isdiag(adiag) ==isdiag(adiagG) == isdiag(aDiag)
    end
end

@testset "isbanded/istril/istriu with rectangular matrices" begin
    @testset "$(size(A))" for A in [zeros(0,4), zeros(2,5), zeros(5,2), zeros(4,0)]
        @testset for m in -(size(A,1)-1):(size(A,2)-1)
            A .= 0
            A[diagind(A, m)] .= 1
            G = GenericArray(A)
            @testset for (kl,ku) in Iterators.product(-6:6, -6:6)
                @test isbanded(A, kl, ku) == isbanded(G, kl, ku) == isempty(A) || (m in (kl:ku))
            end
            @testset for k in -6:6
                @test istriu(A,k) == istriu(G,k) == isempty(A) || (k <= m)
                @test istril(A,k) == istril(G,k) == isempty(A) || (k >= m)
            end
        end
    end

    tridiag   = diagm(-1=>1:6, 1=>1:6)
    A = [tridiag zeros(size(tridiag,1), 2)]
    G = GenericArray(A)
    @testset for (kl,ku) in Iterators.product(-10:10, -10:10)
        @test isbanded(A, kl, ku) == isbanded(G, kl, ku)
    end
    @testset for k in -10:10
        @test istriu(A,k) == istriu(G,k)
        @test istril(A,k) == istril(G,k)
    end
end

@testset "missing values" begin
    @test ismissing(norm(missing))
    x = [5, 6, missing]
    y = [missing, 5, 6]
    for p in (-Inf, -1, 1, 2, 3, Inf)
        @test ismissing(norm(x, p))
        @test ismissing(norm(y, p))
    end
    @test_broken ismissing(norm(x, 0))
end

@testset "avoid stackoverflow of norm on AbstractChar" begin
    @test_throws ArgumentError norm('a')
    @test_throws ArgumentError norm(['a', 'b'])
    @test_throws ArgumentError norm("s")
    @test_throws ArgumentError norm(["s", "t"])
end

@testset "peakflops" begin
    @test LinearAlgebra.peakflops(1024, eltype=Float32, ntrials=2) > 0
end

@testset "NaN handling: Issue 28972" begin
    @test all(isnan, rmul!([NaN], 0.0))
    @test all(isnan, rmul!(Any[NaN], 0.0))
    @test all(isnan, lmul!(0.0, [NaN]))
    @test all(isnan, lmul!(0.0, Any[NaN]))

    @test all(!isnan, rmul!([NaN], false))
    @test all(!isnan, rmul!(Any[NaN], false))
    @test all(!isnan, lmul!(false, [NaN]))
    @test all(!isnan, lmul!(false, Any[NaN]))
end

@testset "adjtrans dot" begin
    for t in (transpose, adjoint), T in (ComplexF64, Quaternion{Float64})
        x, y = t(rand(T, 10)), t(rand(T, 10))
        X, Y = copy(x), copy(y)
        @test dot(x, y) ≈ dot(X, Y)
        x, y = t([rand(T, 2, 2) for _ in 1:5]), t([rand(T, 2, 2) for _ in 1:5])
        X, Y = copy(x), copy(y)
        @test dot(x, y) ≈ dot(X, Y)
        x, y = t(rand(T, 10, 5)), t(rand(T, 10, 5))
        X, Y = copy(x), copy(y)
        @test dot(x, y) ≈ dot(X, Y)
        x = t([rand(T, 2, 2) for _ in 1:5, _ in 1:5])
        y = t([rand(T, 2, 2) for _ in 1:5, _ in 1:5])
        X, Y = copy(x), copy(y)
        @test dot(x, y) ≈ dot(X, Y)
        x, y = t([rand(T, 2, 2) for _ in 1:5]), t([rand(T, 2, 2) for _ in 1:5])
    end
end

@testset "avoid stackoverflow in dot" begin
    @test_throws "cannot evaluate dot recursively" dot('a', 'c')
    @test_throws "cannot evaluate dot recursively" dot('a', 'b':'c')
    @test_throws "x and y are of different lengths" dot(1, 1:2)
end

@testset "generalized dot #32739" begin
    for elty in (Bool, Int, Float32, Float64, BigFloat, ComplexF32, ComplexF64, Complex{BigFloat})
        n = 10
        if elty <: Int
            A = rand(-n:n, n, n)
            x = rand(-n:n, n)
            y = rand(-n:n, n)
        elseif elty <: Bool
            A = rand(elty, n, n)
            x = rand(elty, n)
            y = rand(elty, n)
        elseif elty <: Real
            A = convert(Matrix{elty}, randn(n,n))
            x = rand(elty, n)
            y = rand(elty, n)
        else
            A = convert(Matrix{elty}, complex.(randn(n,n), randn(n,n)))
            x = rand(elty, n)
            y = rand(elty, n)
        end
        @test (@inferred dot(x, A, y)) ≈ dot(A'x, y) ≈ *(x', A, y) ≈ (x'A)*y
        @test dot(x, A', y) ≈ dot(A*x, y) ≈ *(x', A', y) ≈ (x'A')*y
        elty <: Real && @test dot(x, transpose(A), y) ≈ dot(x, transpose(A)*y) ≈ *(x', transpose(A), y) ≈ (x'*transpose(A))*y
        B = reshape([A], 1, 1)
        x = [x]
        y = [y]
        @test dot(x, B, y) ≈ dot(B'x, y)
        @test dot(x, B', y) ≈ dot(B*x, y)
        elty <: Real && @test dot(x, transpose(B), y) ≈ dot(x, transpose(B)*y)
    end
    for (m, n) in ((0, 0), (1, 0), (0, 1))
        v = zeros(ComplexF64, m); a = zeros(ComplexF64, m, n); w = zeros(Float64, n)
        @test dot(v, a, w) === zero(ComplexF64)
    end
    # zeros in y are not strong zeros (#1836)
    @test isnan(dot([1.0], [Inf;;], [0.0]))
    @static if COMPREHENSIVE
        @test isnan(dot([1.0], [NaN;;], [0.0]))
        for i in 1:3, j in 1:3
            A = ones(3, 3); A[i, j] = Inf
            y = ones(3); y[j] = 0
            @test isnan(dot(ones(3), A, y))
        end
    end
end

@testset "condskeel #34512" begin
    A = rand(3, 3)
    @test condskeel(A) ≈ condskeel(A, [8,8,8])
end

@testset "copytrito!" begin
    n = 10
    @testset "square" begin
        for A in (rand(n, n), rand(Int8, n, n)), uplo in ('L', 'U')
            for AA in (A, view(A, reverse.(axes(A))...))
                C = uplo == 'L' ? tril(AA) : triu(AA)
                for B in (zeros(n, n), zeros(n+1, n+2))
                    copytrito!(B, AA, uplo)
                    @test view(B, 1:n, 1:n) == C
                end
            end
        end
    end
    @testset "wide" begin
        for A in (rand(n, 2n), rand(Int8, n, 2n))
            for AA in (A, view(A, reverse.(axes(A))...))
                C = tril(AA)
                for (M, N) in ((n, n), (n+1, n), (n, n+1), (n+1, n+1))
                    B = zeros(M, N)
                    copytrito!(B, AA, 'L')
                    @test view(B, 1:n, 1:n) == view(C, 1:n, 1:n)
                end
                @test_throws DimensionMismatch copytrito!(zeros(n-1, 2n), AA, 'L')
                C = triu(AA)
                for (M, N) in ((n, 2n), (n+1, 2n), (n, 2n+1), (n+1, 2n+1))
                    B = zeros(M, N)
                    copytrito!(B, AA, 'U')
                    @test view(B, 1:n, 1:2n) == view(C, 1:n, 1:2n)
                end
                @test_throws DimensionMismatch copytrito!(zeros(n+1, 2n-1), AA, 'U')
            end
        end
    end
    @testset "tall" begin
        for A in (rand(2n, n), rand(Int8, 2n, n))
            for AA in (A, view(A, reverse.(axes(A))...))
                C = triu(AA)
                for (M, N) in ((n, n), (n+1, n), (n, n+1), (n+1, n+1))
                    B = zeros(M, N)
                    copytrito!(B, AA, 'U')
                    @test view(B, 1:n, 1:n) == view(C, 1:n, 1:n)
                end
                @test_throws DimensionMismatch copytrito!(zeros(n-1, n+1), AA, 'U')
                C = tril(AA)
                for (M, N) in ((2n, n), (2n, n+1), (2n+1, n), (2n+1, n+1))
                    B = zeros(M, N)
                    copytrito!(B, AA, 'L')
                    @test view(B, 1:2n, 1:n) == view(C, 1:2n, 1:n)
                end
                @test_throws DimensionMismatch copytrito!(zeros(n-1, n+1), AA, 'L')
            end
        end
    end
    @testset "aliasing" begin
        M = Matrix(reshape(1:36, 6, 6))
        A = view(M, 1:5, 1:5)
        A2 = Matrix(A)
        B = view(M, 2:6, 2:6)
        copytrito!(B, A, 'U')
        @test UpperTriangular(B) == UpperTriangular(A2)
    end
end

@testset "immutable arrays" begin
    A = FillArrays.Fill(big(3), (4, 4))
    M = Array(A)
    @test triu(A) == triu(M)
    @test triu(A, -1) == triu(M, -1)
    @test tril(A) == tril(M)
    @test tril(A, 1) == tril(M, 1)
    @test det(A) == det(M)
end

struct Band <: Integer
    value::Int
end
Base.promote_rule(::Type{Band}, ::Type{Int}) = Int
Base.convert(::Type{Int}, k::Band) = k.value

@testset "tril/triu" begin
    @testset "band arithmetic" begin
        A = [1 2; 3 4]
        @test triu!(copy(A), Band(1)) == [0 2; 0 0]
        @test tril!(copy(A), Band(-1)) == [0 0; 3 0]
        r = UInt(1):UInt(2)
        B = tril(view(BigInt.(A), r, :))
        @test isassigned(B, 1, 1)
        @test B == [1 0; 3 4]
        for (rows, cols) in ((r, :), (:, r), (r, r))
            V = view(copy(A), rows, cols)
            @test !istriu(V)
            @test !istril(V)
            @test !isbanded(V, 0, 0)
            @test triu!(V) == [1 2; 0 4]
            @test tril!(V, -1) == zeros(Int, 2, 2)
        end
        W = view([1 0 0], :, UInt(1):UInt(3))
        @test !istriu(W, 3)
        @test !isbanded(W, 3, 3)
        for wrap in (Hermitian, Symmetric)
            Z = wrap(zeros(Int, 2, 2))
            @test triu!(Z, typemax(Int)) === Z
            @test tril!(Z, typemin(Int)) === Z
            @test_throws ArgumentError triu!(wrap(copy(A)), typemax(Int))
            D = wrap([1.0 -0.0; 3.0 4.0])
            @test isequal(parent(triu!(D, typemax(Int))), [0.0 -0.0; 3.0 0.0])
        end
    end

    @testset "with partly initialized matrices" begin
        function test_triu(M, k=nothing)
            M[1,1] = M[2,2] = M[1,2] = M[1,3] = M[2,3] = 3
            if isnothing(k)
                MU = triu(M)
            else
                MU = triu(M, k)
            end
            @test iszero(MU[2,1])
            @test MU[1,1] == MU[2,2] == MU[1,2] == MU[1,3] == MU[2,3] == 3
        end
        test_triu(Matrix{BigInt}(undef, 2, 3))
        test_triu(Matrix{BigInt}(undef, 2, 3), 0)
        test_triu(SizedArrays.SizedArray{(2,3)}(Matrix{BigInt}(undef, 2, 3)))
        test_triu(SizedArrays.SizedArray{(2,3)}(Matrix{BigInt}(undef, 2, 3)), 0)

        function test_tril(M, k=nothing)
            M[1,1] = M[2,2] = M[2,1] = 3
            if isnothing(k)
                ML = tril(M)
            else
                ML = tril(M, k)
            end
            @test ML[1,2] == ML[1,3] == ML[2,3] == 0
            @test ML[1,1] == ML[2,2] == ML[2,1] == 3
        end
        test_tril(Matrix{BigInt}(undef, 2, 3))
        test_tril(Matrix{BigInt}(undef, 2, 3), 0)
        test_tril(SizedArrays.SizedArray{(2,3)}(Matrix{BigInt}(undef, 2, 3)))
        test_tril(SizedArrays.SizedArray{(2,3)}(Matrix{BigInt}(undef, 2, 3)), 0)
    end

    @testset "block arrays" begin
        for nrows in 0:3, ncols in 0:3
            M = [randn(2,2) for _ in 1:nrows, _ in 1:ncols]
            Mu = triu(M)
            for col in axes(M,2)
                rowcutoff = min(col, size(M,1))
                @test @views Mu[1:rowcutoff, col] == M[1:rowcutoff, col]
                @test @views Mu[rowcutoff+1:end, col] == zero.(M[rowcutoff+1:end, col])
            end
            Ml = tril(M)
            for col in axes(M,2)
                @test @views Ml[col:end, col] == M[col:end, col]
                rowcutoff = min(col-1, size(M,1))
                @test @views Ml[1:rowcutoff, col] == zero.(M[1:rowcutoff, col])
            end
        end
    end
end

@testset "scaling mul" begin
    v = 1:4
    w = similar(v)
    @test mul!(w, 2, v) == 2v
    @test mul!(w, v, 2) == 2v
    # 5-arg equivalent to the 3-arg method, but with non-Bool alpha
    @test mul!(copy!(similar(v), v), 2, v, 1, 0) == 2v
    @test mul!(copy!(similar(v), v), v, 2, 1, 0) == 2v
    # 5-arg tests with alpha::Bool
    @test mul!(copy!(similar(v), v), 2, v, true, 1) == 3v
    @test mul!(copy!(similar(v), v), v, 2, true, 1) == 3v
    @test mul!(copy!(similar(v), v), 2, v, false, 2) == 2v
    @test mul!(copy!(similar(v), v), v, 2, false, 2) == 2v
    # 5-arg tests
    @test mul!(copy!(similar(v), v), 2, v, 1, 3) == 5v
    @test mul!(copy!(similar(v), v), v, 2, 1, 3) == 5v
    @test mul!(copy!(similar(v), v), 2, v, 2, 3) == 7v
    @test mul!(copy!(similar(v), v), v, 2, 2, 3) == 7v
    @test mul!(copy!(similar(v), v), 2, v, 2, 0) == 4v
    @test mul!(copy!(similar(v), v), v, 2, 2, 0) == 4v
end

@testset "aliasing in copytrito! for strided matrices" begin
    M = rand(4, 1)
    A = view(M, 1:3, 1:1)
    A2 = copy(A)
    B = view(M, 2:4, 1:1)
    copytrito!(B, A, 'L')
    @test B == A2
end

@testset "isapprox for Arrays" begin
    A = rand(3,3)
    n = @allocated isapprox(A, A)
    @test n == 0
    @test Int[] ≈ Int[]

    @testset "norm keyword (issue #1675)" begin
        x = [0.057618841449997994, -0.055947092101983294, 0.7492941853741162]
        y = [0.057618841449997994, -0.055947092101983335, 0.7492941853741162]
        # if the specified norm isn't finite, fall back to an elementwise comparison
        for nonfinitenorm in (v -> NaN, v -> Inf)
            @test isapprox(x, y; norm=nonfinitenorm, rtol=4e-11, atol=4e-11)
            @test !isapprox(x, y .+ 1; norm=nonfinitenorm, rtol=4e-11, atol=4e-11)
            @test isapprox(Diagonal(x), Diagonal(y); norm=nonfinitenorm, rtol=4e-11, atol=4e-11)
            @test isapprox(view(x, :), view(y, :); norm=nonfinitenorm, rtol=4e-11, atol=4e-11)
        end
        # the specified norm is used to evaluate the distance
        @test isapprox(x, y; norm=v -> 0.0, atol=0, rtol=0)
        @test !isapprox(x, x; norm=v -> 1.0, atol=0, rtol=0)
        @test !isapprox(Diagonal(x), Diagonal(x); norm=v -> 1.0, atol=0, rtol=0)
        @test !isapprox(view(x, :), view(x, :); norm=v -> 1.0, atol=0, rtol=0)
        @test isapprox(x, y; norm=v -> 1.0, atol=2)
    end
end

@testset "issue 930" begin
    A = rand(Int, 2, 2)
    B = rand(Int, 2, 3)
    C = rand(Int, 2)
    for T ∈ (Float32, BigFloat)
        v = randn(T, 2)
        x = @inferred C \ v
        @test eltype(x) <: T
        x = @inferred zero(C) \ v
        @test eltype(x) <: T
        x = @inferred T(1) / C
        @test eltype(x) <: T
        x = @inferred T(1) / zero(C)
        @test eltype(x) <: T
        for M ∈ (A, B)
            x = @inferred M \ v
            @test eltype(x) <: T
        end
    end
end

@testset "$fn requires square matrices" for fn in (det, logdet, logabsdet)
    # general rectangular matrix, G
    @test_throws DimensionMismatch fn(ones(3, 2))
    @test_throws DimensionMismatch fn(ones(BigInt, 3, 2))
    # rectangular matrices where istriu(A) or istril(A) is true
    @test_throws DimensionMismatch fn([I ones(2, 1)])
    @test_throws DimensionMismatch fn([I; ones(1, 2)])
    @test_throws DimensionMismatch fn([I ones(BigInt, 2, 1)])
    @test_throws DimensionMismatch fn([I; ones(BigInt, 1, 2)])
end

@static if COMPREHENSIVE
@testset "vector division does not overflow before division" begin
    a = [1, 1]
    b = [Int64(2)^53 + 1, -Int64(2)^53]
    @test (@inferred a \ b) == 0.5
    @test (@inferred view(a, :) \ hcat(b, -b)) == [0.5 -0.5]
    @test (@inferred (a .+ im) \ b) == 0.25 - 0.25im
    @test ((a .+ im) \ hcat(b, -b)) == [0.25-0.25im -0.25+0.25im]
    for T in (Int64, UInt64, Int128, UInt128)
        v = fill(typemax(T), 4)
        @test (@inferred v \ v) == 1
        @test (@inferred v \ hcat(v, v)) == [1.0 1.0]
    end
    @test [typemin(Int64), typemin(Int64)] \ [1, -1] == 0
    @test [1, -1] \ UInt64[typemax(UInt64), typemax(UInt64) - 1] == 0.5
    for T in (Int8, UInt8, Int32, UInt64, Complex{Int8})
        for k in (1, 3, 6)
            a = T[10, 20]
            b = T[10k, 20k]
            @test (@inferred a \ b) ≈ k
            @test view(a, :) \ hcat(b, b) ≈ [k k]
        end
    end
    @test UInt8[10] \ UInt8[100] == 10.0
    @test UInt8[20] \ Float32[100] === 5f0
    m = typemax(UInt128)
    y = @inferred [m] \ Float32[1 1]
    @test eltype(y) === Float32
    @test y == fill(Float32(1 / Float64(m)), 1, 2)
    @test [1e-100, 0.0] \ [0.0, 1e308] == 0.0
    @test fill(Float16(2048), 2) \ fill(Float16(2^-13), 2) == nextfloat(Float16(0))
    @test Real[UInt8(20)] \ Real[UInt8(100)] == 5.0
    @test Int8[0, 0] \ Int8[1, 2] == 0.0
    @test Int8[] \ UInt8[] == 0.0
    @test_throws DimensionMismatch Int8[1] \ Int8[2, 3]
    for (x, y) in ((Float16(100), Float16(1000)), (1f15, 1f25), (1e100, 1e250),
                   (1e-100, 1e-250), (1e200, 1e200), (2.0^-223, floatmin(Float64)))
        @test [x] \ [y] ≈ y / x
        @test [x] \ [y y] ≈ [y y] ./ x
    end
end
end

@testset "the conjugate of an unsigned complex vector" begin
    for T in (UInt8, UInt16, UInt32, UInt64, UInt128)
        v = Complex{T}[im]
        @test pinv(v) == pinv(view(v, 1:1)) == [-im;;]
        @test pinv(Complex[v[1]]) == [-im;;]
        @test pinv(v') == [im]
        for b in (Float32[1], [1.0], [1.0im], UInt8[1], [1], T[1])
            c = Complex{Int}(b[1])
            @test (@inferred v \ b) == -im * c
            @test v \ [b 2b] == [-im * c -2im * c]
        end
        @test v \ v == 1
        @test 1.0 / v == 1 / v == [-im;;]
        @test [1.0] / v == [-im;;]
        w = Complex{T}[3+4im, 5, 0]
        @test pinv(w) ≈ pinv(ComplexF64.(w)) rtol=1e-14
        for B in (Complex{T}[1+2im 3; 4im 5+6im; 7 8+9im], Complex{T}[1+2im; 4im; 7], T[1 2; 3 4; 5 6], [1 -2; 3 4; 5im 6])
            @test w \ B ≈ ComplexF64.(w) \ ComplexF64.(B) rtol=1e-14
        end
        @test w \ [1.0, 2.0, 3.0] ≈ ComplexF64.(w) \ [1.0, 2.0, 3.0] rtol=1e-14
        # the signs of zeros don't change where no conjugate wraps
        @test isequal(pinv(Complex{T}[2, 0])[1], 0.5 + 0.0im)
        @test isequal(pinv(w)[2], complex(5 / 50, 0.0))
    end
    @test Complex{UInt8}[im] \ Float32[1] === complex(0f0, -1f0)
    @test Complex{UInt8}[im] \ Float32[0] === 0f0im
end

@testset "the signs of zeros in a division by a vector whose squares wrap" begin
    @test isequal(0 / Complex{Int8}[74, 19, 42], [0.0+0.0im 0.0+0.0im 0.0+0.0im])
    @test isequal(0 / Complex{UInt8}[90+68im], [0.0+0.0im;;])
    for T in (Int8, UInt8, Int16, Int64, UInt64), p in (0, 1, 57, 100), q in (0, 1, 85), k in (1, big(2)^(8sizeof(T) - 8))
        v = Complex{T}[complex(k*p, k*q), 3]
        den = sum(abs2, v)
        den += iszero(den)
        for x in (0, 0.0, -0.0, 0f0, false, 0x00, 0im, complex(0.0, -0.0))
            @test isequal(x / v, (x / den) * v')
            @test isequal(v \ [x, x], v' * [x, x] / den)
            @test isequal(v \ [x x; x x], v' * [x x; x x] / den)
            w = real(v)
            den2 = sum(abs2, w)
            @test isequal(x / w, (x / den2) * transpose(w))
        end
    end
end

@testset "solves with an integer vector keep the calculation where nothing overflows" begin
    # a scalar divided by a range: each element is that of the dense row
    for r in (LinRange{Int}(-1, 4, 6), 1:3, 5:-1:1, Base.OneTo(4), 10^10:10^10:5*10^10),
            x in (3, 1.0e300, Inf, -0.0, Int8(100), 1.0f0)
        @test all(collect(x / r) .=== collect(x / collect(r)))
        @test typeof(x / r) == typeof(x / collect(r))
    end
    @test (3 / LinRange{Int}(-1, 4, 6))[2] === 0.0
    @test (1.0e300 / LinRange{Int}(-1, 4, 6))[2] === 0.0
    @test Inf / (1:3) == [Inf Inf Inf]
    @test all(x -> x === -0.0, -0.0 / (1:3))
    @test (Int8(100) / (5:-1:1))[3] === 60 / 11
    @test ((5:-1:1) \ [1, 2, 3, 4, 5]) === ([5, 4, 3, 2, 1] \ [1, 2, 3, 4, 5])
    # the element type of the result, also as inferred
    @test [1, 2] \ Float32[1 2; 3 4] isa Transpose{Float32, Vector{Float32}}
    @test [1+im, 2] \ Float32[1 2; 3 4] isa Adjoint{ComplexF32, Vector{ComplexF32}}
    for a in ([1, 2], Int8[1, 2], 1:2, [1+im, 2]), b in ([1, 2], Float32[1, 2], [1 2; 3 4], [1.0 2; 3 4])
        @test (@inferred a \ b) ≈ float(a) \ b
    end
    @test Base.infer_return_type(\, Tuple{Vector{Union{Missing, Int}}, Vector{Int}}) == Union{Missing, Float64}
    # offset axes
    B = view([1 2; 3 4; 5 6], Base.IdentityUnitRange(2:3), 1:1)
    @test_throws ArgumentError [1, 2] \ B
    a = view([1, 2, 3], Base.IdentityUnitRange(2:3))
    @test a \ a === 1.0
    # structured right side
    H = UpperHessenberg([1 2 3; 4 5 6; 7 8 9])
    @test (Memory{Int}([1, 2, 3]) \ H)[1] === ([1, 2, 3] \ H)[1] === 9 / 14
    # abstract element types, and integers that overflow
    @test Union{Missing, Int}[2^40] \ [2^40] === 1.0
    @test isequal(Union{Missing, Int}[1, 2] \ [1, missing], missing)
    @test Real[Int8(100), Int8(100)] \ Int8[100, 100] === 1.0
    @test [2^40, 2^40] \ [2^40 1; 2^40 1] ≈ [1 2.0^-40]
    # the calculation in wide integers gives the same as the usual one
    a, b = [1+2im, 3-1im], [2 0; 1 4]
    for W in (Int128, BigInt)
        @test LinearAlgebra._vecsolve_wide(adjoint, a, b, W) == a \ b
        @test all(isequal.(LinearAlgebra._vecsolve_wide(adjoint, [1+0im, 2+0im], b, W), [1+0im, 2+0im] \ b))
        @test LinearAlgebra._vecsolve_wide(transpose, [1, 2], b, W) == [1, 2] \ b
    end
    # signs of zeros in the pseudoinverse
    @test imag(pinv([1+2im, 3])[2]) === 0.0
    @test imag(pinv([1+2im, 3]')[2]) === -0.0
end

@testset "division by a range of any length type, and with elements that wrap" begin
    rs = (Int128(1):Int128(2), UInt(1):UInt(2), UInt128(1):UInt128(2), 1:big(3), StepRangeLen(1, 1, big(2)),
        StepRangeLen(typemin(Int), typemin(Int), 3), StepRangeLen(typemin(Int), typemin(Int), 3, 2))
    for r in rs
        v = collect(r)
        for x in (3, 1.5, Inf, -0.0, 1.0f0)
            @test isequal(x / r, x / v)
            @test typeof(x / r) == typeof(x / v)
        end
        @test isequal(pinv(r), pinv(v))
        @test isequal(r \ v, v \ v)
        @test isequal(r \ [v v], v \ [v v])
    end
    # the largest element isn't at an end
    @test 1.0 / StepRangeLen(typemin(Int), typemin(Int), 3, 2) == [0.0 inv(float(typemin(Int))) 0.0]
end

# None of these allows what a search for the largest element or a wider sum needs
struct SolveLength <: Integer
    n::Int
end
SolveLength(n::SolveLength) = n
Base.Int(a::SolveLength) = a.n
Base.convert(::Type{SolveLength}, n::Int) = SolveLength(n)
Base.promote_rule(::Type{SolveLength}, ::Type{Int}) = Int
Base.zero(::Type{SolveLength}) = SolveLength(0)
Base.one(::Type{SolveLength}) = SolveLength(1)
Base.:+(a::SolveLength, b::SolveLength) = SolveLength(a.n + b.n)
Base.:-(a::SolveLength, b::SolveLength) = SolveLength(a.n - b.n)
Base.:<(a::SolveLength, b::SolveLength) = a.n < b.n
Base.:(==)(a::SolveLength, b::SolveLength) = a.n == b.n

struct OnlyIntMatrix <: AbstractMatrix{Int}
    m::Matrix{Int}
end
Base.size(a::OnlyIntMatrix) = size(a.m)
Base.getindex(a::OnlyIntMatrix, i::Int, j::Int) = a.m[i, j]
Base.similar(a::OnlyIntMatrix, ::Type{T}, dims::Dims) where {T} =
    T === Int ? OnlyIntMatrix(Matrix{Int}(undef, dims)) : throw(ArgumentError("only Int"))

struct NoScalarVector{T} <: AbstractVector{T}
    v::Vector{T}
end
Base.size(a::NoScalarVector) = size(a.v)
Base.getindex(::NoScalarVector, ::Int) = error("no scalar indexing")
Base.sum(f::typeof(abs2), a::NoScalarVector) = sum(f, a.v)
Base.:*(x::Number, a::Transpose{T,NoScalarVector{T}}) where {T} = x * transpose(a.parent.v)
Base.:*(a::Transpose{T,NoScalarVector{T}}, b::Vector{T}) where {T} = transpose(a.parent.v) * b
Base.:*(a::Transpose{T,NoScalarVector{T}}, b::Matrix{T}) where {T} = transpose(a.parent.v) * b
Base.:*(a::Transpose{Int,Vector{Int}}, b::NoScalarVector{Int}) = a * b.v

@testset "solves with array types from elsewhere" begin
    r = StepRangeLen{Int,Int,Int,SolveLength}(1, 1, SolveLength(3), 1)
    @test r \ [1, 2, 3] === 1.0
    @test (1 / r)[1] === pinv(r)[1] === 1/14
    @test [1, 2] \ OnlyIntMatrix([10^18 0; 0 10^18]) == [2.0e17 4.0e17]
    for T in (Int, Int8, Float64)
        a = NoScalarVector(T[1, 2])
        @test a \ T[1, 2] === 1.0
        @test a \ T[1 2; 3 4] == [1.4 2.0]
        @test 1 / a == [0.2 0.4]
    end
    @test [1, 2] \ NoScalarVector([1, 2]) === 1.0
end

@testset "rationals are converted as in arithmetic" begin
    v = [34170061005758229//13058887418382881, 5575837148834831//24033453843962703, 4159935124301081//44770757846338570]
    @test norm(v) === norm(float(v)) === 2.628521462058819
    v = [14900233798341557//12716837684584061, 18373945606894737//43473432777559291, 10311897589042227//5777991406678078]
    @test norm(v, 1) === norm(float(v), 1) === 3.3790265232600807
    for q in (40923441//64000220, 70000009//30000011, 18014398509481979//27021597764222977), T in (Float32, Float64)
        x, y = T[1.5, 1.0414389], T[1, -7]
        @test axpy!(q, x, zeros(T, 2)) == q .* x
        @test axpby!(q, x, 2//1, copy(y)) == axpby!(T(q), x, T(2), copy(y))
    end
end

@testset "solving with rationals converts them as in arithmetic" begin
    A = [34170061005758229//13058887418382881 5575837148834831//24033453843962703 4159935124301081//44770757846338570;
         14900233798341557//12716837684584061 18373945606894737//43473432777559291 10311897589042227//5777991406678078;
         -8014398509481979//27021597764222977 40923441//64000220 -70000009//30000011]
    for T in (Float32, Float64), M in (A, complex.(A, reverse(A)))
        d(x::Rational) = T(x)
        d(z::Complex) = complex(d(real(z)), d(imag(z)))
        D, B = d.(M), T[1.5 2.25 -1; 0.75 -3 2; 1 0.625 4]
        @test D == convert(Matrix{eltype(D)}, M)
        for W in (identity, adjoint, UpperTriangular, LowerTriangular, UnitUpperTriangular, UnitLowerTriangular, Diagonal)
            @test W(M) \ B[:, 1] == W(D) \ B[:, 1]
            @test W(M) \ B == W(D) \ B
            @test B / W(M) == B / W(D)
            @test typeof(W(M) \ W(B)) == typeof(W(D) \ W(B))
            W(M) isa LinearAlgebra.UpperOrLowerTriangular || continue
            @test W(M) * B == W(D) * B
            @test B * W(M) == B * W(D)
        end
        for F in (M === A ? (lu(B), qr(B), lq(B), lu(Tridiagonal(B)), cholesky(Symmetric(B'B)), UpperTriangular(B), LowerTriangular(B)) : ())
            @test F \ M == F \ D
            @test F \ M[:, 1] == F \ D[:, 1]
        end
        @test T(1.5)*I - M == T(1.5)*I - D
        @test UpperHessenberg(M) \ B ≈ UpperHessenberg(D) \ B
        @test UpperTriangular(B) * M == UpperTriangular(B) * D
        @test M / UpperTriangular(B) == D / UpperTriangular(B)
        @test M[:, 1:2] \ B == D[:, 1:2] \ B
        @test M[1:2, :] \ B[1:2, :] == D[1:2, :] \ B[1:2, :]
        # a product with a vector, a given destination, and conversions of a part
        for W in (M === A ? (identity, adjoint, transpose, UpperTriangular) : ())
            @test W(B) * M[:, 1] == W(B) * D[:, 1]
            @test M[:, 1]' * W(B) == D[:, 1]' * W(B)
        end
        for F in (M === A ? (lu(B), qr(B), qr(B, ColumnNorm()), lq(B), hessenberg(B), qr(B).Q, qr(B)', UpperTriangular(B)) : ())
            F isa LinearAlgebra.AbstractQ || @test ldiv!(similar(D), F, M) == ldiv!(similar(D), F, D)
            F isa LinearAlgebra.AbstractQ && @test mul!(similar(D), F, M) == mul!(similar(D), F, D)
        end
        @test rdiv!(copy(D), UpperHessenberg(M)) ≈ rdiv!(copy(D), UpperHessenberg(D))
        T === Float64 && @test sqrt(UpperTriangular(M)) == sqrt(UpperTriangular(D))
        @test qr(B).Q * (M[1]*I) == qr(B).Q * (D[1]*I)
        @test Tridiagonal(M[1:2, 1], B[:, 1], B[1:2, 2]) == Tridiagonal(D[1:2, 1], B[:, 1], B[1:2, 2])
        @test Bidiagonal(M[:, 1], B[1:2, 1], :U) == Bidiagonal(D[:, 1], B[1:2, 1], :U)
        @test lu!(lu(D), M).factors == lu(D).factors
        # rationals among floats
        X, Y = Matrix{Number}(M), copy(D)
        X[2, 2] = Y[2, 2] = 1.5
        T === Float64 && @test qr(X).R == qr(Y).R
        @test X \ B ≈ Y \ B
        T === Float64 && @test hessenberg(X).H == hessenberg(Y).H
        # factors that are rational are converted after an exact elimination
        S = Rational{Int}[2 1//3 0; 1//3 3 1//7; 0 1//7 5//3]
        for F in (lu(Tridiagonal(S)), lu(S), bunchkaufman(Symmetric(S)))
            @test F \ B ≈ Matrix{T}(S) \ B
        end
    end
    @test qr(A).R == qr(float(A)).R
    q = 18014398509481979//27021597764222977 # Float64(q) isn't the quotient of the numerator and the denominator
    @test norm([1.5, 2.25, 3.0], q) == norm([1.5, 2.25, 3.0], Float64(q))
    @test (1.5I) / Diagonal([q, 1//3]) == 1.5 * Diagonal([1 / q, 3.0])
    @test cholesky(SymTridiagonal([q, 3//1], [1//7])).U[1] == sqrt(Float64(q))
    @test cholesky(Symmetric(A + 9I)).U isa UpperTriangular{Float64}
    @test Matrix{Float64}(A) == convert(Matrix{Float64}, A) == [Float64(x) for x in A]
end

@testset "a \\ b where a sum overflows or loses digits to underflow" begin
    # what cancels still does
    @testset for p in (-300, -200, 0), q in (-400, 0, 500, 900), T in (Float64, ComplexF64)
        a, b = T[5, 1] * 2.0^p, T[1, -5] * 2.0^q
        @test iszero(a \ b)
        @test iszero(a \ [b b])
        @test a \ [b a] == [0 1]
    end
    # one column doesn't change another
    @test [5.0, 1.0] * 2.0^-300 \ [2.0^900 2.0^-1000; -5 * 2.0^900 0] == [0 5 * 2.0^-700 / 26]
    # the exact quotient, rounded once
    a, b = [8.821705039068154e-155, 0.0], [-6.092050937033251e61, 4.0]
    @test a \ b == Float64(big(b[1]) / big(a[1]))
    a, b = [2.0^10, 3 * 2.0^-1070], [0, 2.0^1000]
    @test a \ b == 3 * 2.0^-90
    @test Float32[1f-30, 1f-30] \ Float32[1f-30, 3f-30] == 2
    @test Float16[200, 300] \ Float16[400, 600] == 2
    @test isinf([1e-200, 0.0] \ [Inf, 1.0])
    @test isnan([1e-200, 0.0] \ [NaN, 1.0])
    @test iszero([1e-200, 0.0] \ [0.0, 1.0])
    @test [1e-200, 0.0] \ [1.0 2.0; 0.0 0.0] isa Transpose{Float64}
end

@testset "copies with rationals don't read the entries that a wrapper hides" begin
    q = 18014398509481979//27021597764222977 # Float64(q) isn't the quotient of the numerator and the denominator
    d = Float64(q)
    # an imaginary diagonal under a unit diagonal, and undefined or complex entries in the other triangle
    A = [im*q q; 2im im]
    B = Matrix{Real}(undef, 2, 2)
    B[1, 1], B[1, 2], B[2, 2] = 2, q, 3
    # a complex fraction can become real
    @test copyto!([0.0], [complex(q)]) == [d]
    @test BLAS.axpy!(complex(q), [1.0], [0.0]) == [d]
    @test_throws InexactError BLAS.axpy!(im*q, [1.0], [0.0])
    UB = UpperTriangular([1.0 0; 0 1])
    @testset for (U, D) in ((UnitUpperTriangular(A), [1 d; 0 1]), (UnitLowerTriangular(transpose(A)), [1 0; d 1]),
            (transpose(UnitUpperTriangular(A)), [1 0; d 1]), (Adjoint(UnitUpperTriangular(A)), [1 0; d 1]),
            (UnitUpperTriangular(view(A, :, :)), [1 d; 0 1]), (view(UnitUpperTriangular(A), :, :), [1 d; 0 1]),
            (UpperTriangular(B), [2 d; 0 3]), (Symmetric(B), [2 d; d 3]), (Hermitian(B), [2 d; d 3]),
            (UpperHessenberg([im*q-im*q q 0; 1 1 q; 5im 1 1]), [0 d 0; 1 1 d; 0 1 1]))
        n = size(D, 1)
        O = UpperTriangular(Matrix(1.0I, n, n))
        @test mul!(zeros(n, n), O, U) == mul!(zeros(n, n), U, O) == D
        @test mul!(ones(n, n), O, U, 2, -1) == 2D .- 1
        @test ldiv!(zeros(n, n), O, U) == D
        @test LinearAlgebra._rdiv!(zeros(n, n), U, O) == D
        @test ldiv!(zeros(n, n), lu(Matrix(O)), U) == ldiv!(zeros(n, n), qr(Matrix(O)), U) == D
        @test LinearAlgebra.copy_similar(U, Float64) == D
        U isa UpperTriangular{Real} || @test O \ U == U / O == D # else there is no zero(Any)
    end
    @test eigvals(Symmetric(B)) == eigvals(Hermitian(B)) == eigvals(Symmetric([2 d; d 3]))
    @test bunchkaufman(Symmetric(B)) \ [2.0, 3.0] ≈ [2 d; d 3] \ [2.0, 3.0]
    @test eigvals(Symmetric(transpose(B), :L)) == eigvals(Symmetric([2 d; d 3], :L))
    # the diagonal of a `Hermitian` matrix is real, whatever is stored
    H = Hermitian([1//2+5im 1//3; 7im 1//5])
    @test LinearAlgebra.copy_similar(H, Float64) == mul!(zeros(2, 2), UB, H) == [1/2 1/3; 1/3 1/5]
    # conjugated before the conversion: the sign of a zero imaginary part
    C = [1//1+0im 2//3+0im; 5//7+0im 3//1+0im]
    @testset for W in (C', Adjoint(UnitUpperTriangular(C)), transpose(Hermitian(C)), view(C', :, :))
        @test !any(signbit ∘ imag, LinearAlgebra.copy_similar(W, ComplexF64))
        @test !any(signbit ∘ imag, copyto!(zeros(ComplexF64, 2, 2), W))
    end
    @test !any(signbit ∘ imag, hessenberg(C').H)
    # but a dense copy of a `Hermitian` conjugates the converted triangle
    @testset for uplo in (:U, :L)
        @test isequal(LinearAlgebra.copy_similar(Hermitian(C, uplo), ComplexF64), Matrix(Hermitian(ComplexF64.(C), uplo)))
    end
    # what can only be written in a part
    @testset for W in (Hermitian(C), Symmetric(C), SymTridiagonal([q, 1//3], [1//7]), Diagonal([q, 1//3]),
            Bidiagonal([q, 1//3], [1//7], :L), Tridiagonal([1//7], [q, 1//3], [1//5]), UpperTriangular(C), C[:, 1]')
        S = eltype(W) <: Real ? Float64 : ComplexF64
        M = LinearAlgebra.copymutable_oftype(W, S)
        @test M ≈ W
        @test typeof(M) == typeof(similar(W, S))
        eltype(W) <: Real && !(W isa Diagonal) || continue
        eltype(W) <: Real && @test M[1, 1] == d
    end
    # as in Base, a conversion of an `Array` leaves out what isn't assigned, and `sqrt` reads the triangle
    @testset for U in (UpperTriangular(B), UnitUpperTriangular(B))
        D = UpperTriangular([U[1, 1] d; 0 U[2, 2]] * 1.0)
        @test inv(U)::typeof(U).name.wrapper == inv(D)
        @test cond(U, 1) ≈ opnorm(D, 1) * opnorm(inv(D), 1)
        @test sqrt(U) == sqrt(D)
        @test LinearAlgebra.copy_similar(U', Float64) == D'
    end
    G = Matrix{Real}(undef, 3, 3)
    foreach(I -> I[1] <= I[2] + 1 && (G[I] = (I[1] + 1)//(I[2] + 1)), CartesianIndices(G))
    @test eigvals(UpperHessenberg(G)) == eigvals(UpperHessenberg([(i + 1) / (j + 1) for i in 1:3, j in 1:3]))
    Q = Matrix{Union{Missing,Rational{Int}}}([1 q; 0 1])
    Q[2, 1] = missing
    @test sqrt(UpperTriangular(Q)) == [1 d/2; 0 1]
end

@testset "pinv of a vector whose squares leave the range (crutcher/verne#4055)" begin
    for T in (Float16, Float32, Float64, ComplexF16, ComplexF32, ComplexF64)
        R = real(T)
        for e in (exponent(floatmin(R)) + 4, exponent(floatmin(R)) ÷ 2 - 3, 0, exponent(floatmax(R)) ÷ 2 + 3, exponent(floatmax(R)) - 4)
            v = T <: Complex ? T[3 + 4im, 0, 5im] : T[3, 0, 4]
            w = ldexp(one(R), e) * v
            @test pinv(w)::typeof(pinv(v)) ≈ pinv(v) / ldexp(one(R), e) rtol=8eps(R)
            @test pinv(w) * w ≈ 1
            @test pinv(w) ≈ pinv(reshape(w, :, 1)) rtol=32eps(R)
            @test iszero(pinv(w, 1))
            @test pinv(w, 0.5) == pinv(w)
        end
    end
    @test pinv([1e200, 1e200]) ≈ transpose([5e-201, 5e-201])
    @test all(==(Float16(2)^-16), pinv(ones(Float16, 65536)))
    @test [1e200, 1e200] \ [1e200, 1e200] ≈ 1
    @test pinv([5e-324]) == [pinv(5e-324);;] == [0.0;;]
    @test isequal(pinv([Inf, 1.0]), transpose([NaN, 0.0]))
    @test pinv([0.0, 0.0]) == transpose([0.0, 0.0])
end

# crutcher/verne#3816, crutcher/verne#4248
@testset "norm and cross calculate in the type of the result" begin
    two(x) = (x, Tuple(x), (v for v in x), Iterators.Stateful(x), skipmissing(Any[x..., missing]))
    for (v, n1, n2) in ((Any[1f20, 1.0], 1f20 + 1.0, Float64(1f20)),
                        (Any[Float16(40000), Float16(40000), 1.0], 80001.0, sqrt(2*40000.0^2 + 1)),
                        (Any[1.0, Float16(40000), Float16(40000)], 80001.0, sqrt(2*40000.0^2 + 1)),
                        (Any[1f-30im, 2f-30, 0.0], Float64(1f-30) + Float64(2f-30), hypot(Float64(1f-30), Float64(2f-30))),
                        (Any[0.1f0, 0.2f0, 1.0], Float64(0.1f0) + Float64(0.2f0) + 1.0, sqrt(abs2(Float64(0.1f0)) + abs2(Float64(0.2f0)) + 1)))
        for x in two(v)
            @test norm(x, 1) === n1
        end
        for x in two(v)
            @test norm(x) ≈ n2 rtol=4eps()
        end
    end
    @test norm(Union{Float32,Float64}[1f20, 1.0]) ≈ Float64(1f20)
    @test norm(Any[0.1f0, big"0.3", 7]) ≈ norm([big(0.1f0), big"0.3", big(7)])
    @test norm(Any[0.1f0, big"0.3", 7], 1) == big(0.1f0) + big"0.3" + 7
    # elements of one type keep the type of the result
    @test norm((3f0, 4f0)) === norm((3f0, 4f0), 2) === 5f0
    @test norm((1f0, 2f0), 1) === 3f0
    @test norm((1f-30, 1f-30)) === norm([1f-30, 1f-30])
    @test ismissing(norm(Any[1f0, missing, 2.0], 1))
    @test ismissing(norm(Any[missing, 1f0]))
    @test isnan(norm(Any[NaN32, 1.0], 1)) && norm(Any[Inf32, 1.0], 1) === Inf

    a = Real[2f0^64, 0f0, 0.0]; b = Real[0f0, 2f0^64, 0.0]
    @test cross(a, b) == [0, 0, 2.0^128]
    @test cross(a .* 2f0^-120, b .* 2f0^-120) == [0, 0, 2.0^-112]
    # whole numbers are multiplied as they are
    n = 2^31 + 1
    @test cross(Any[n, 0, 0.0], Any[0, n, 0.0]) == [0, 0, Float64(n^2)]
    @test cross(Real[1f0, 2f0, 3f0], Real[4f0, 5f0, 6f0]) isa Vector{Float32}
    @test cross(Any[1f0im, 2.0, 3], Any[1, 2f0, 3]) == cross([1.0im, 2, 3], [1, 2, 3])
    # `missing` beside one type costs nothing
    for A in (Vector{Union{Missing,Float64}}, Vector{Union{Missing,Int8}}), B in (A, Vector{Int8}, BitVector, Vector{Float64})
        @test Base.infer_return_type(cross, Tuple{A,B}) <: Vector
        @test Base.infer_return_type(cross, Tuple{B,A}) <: Vector
    end
    @test isequal(cross([1.0, missing, 3.0], [4, 5, 6]), [missing, 6.0, missing])
    @test cross(Union{Missing,Float32}[1, 2, 3], [4.0, 5, 6]) == [-3, 6, -3]
    @test occursin("cross product", string(@doc cross))
end

end # module TestGeneric

# This file is a part of Julia. License is MIT: https://julialang.org/license

module TestStructuredBroadcast

isdefined(Main, :pruned_old_LA) || @eval Main include("prune_old_LA.jl")

using Test, LinearAlgebra

const TESTDIR = joinpath(dirname(pathof(LinearAlgebra)), "..", "test")
const TESTHELPERS = joinpath(TESTDIR, "testhelpers", "testhelpers.jl")
isdefined(Main, :LinearAlgebraTestHelpers) || Base.include(Main, TESTHELPERS)

using Main.LinearAlgebraTestHelpers.SizedArrays

@testset "broadcast[!] over combinations of scalars, structured matrices, and dense vectors/matrices" begin
    @testset for N in (0,1,2,10) # some edge cases, and a structured case
        s = rand()
        fV = rand(N)
        fA = rand(N, N)
        Z = copy(fA)
        D = Diagonal(rand(N))
        B = Bidiagonal(rand(N), rand(max(0,N-1)), :U)
        T = Tridiagonal(rand(max(0,N-1)), rand(N), rand(max(0,N-1)))

        U = UpperTriangular(rand(N,N))
        L = LowerTriangular(rand(N,N))
        UH = UpperHessenberg(rand(N,N))
        M = Matrix(rand(N,N))
        structuredarrays = (D, B, T, U, L, M, UH)
        fstructuredarrays = map(Array, structuredarrays)
        @testset "$(nameof(typeof(X)))" for (X, fX) in zip(structuredarrays, fstructuredarrays)
            @test (Q = broadcast(sin, X); typeof(Q) == typeof(X) && Q == broadcast(sin, fX))
            @test broadcast!(sin, Z, X) == broadcast(sin, fX)
            @test (Q = broadcast(cos, X); Q isa Matrix && Q == broadcast(cos, fX))
            @test broadcast!(cos, Z, X) == broadcast(cos, fX)
            @test (Q = broadcast(*, s, X); typeof(Q) == typeof(X) && Q == broadcast(*, s, fX))
            @test broadcast!(*, Z, s, X) == broadcast(*, s, fX)
            @test (Q = broadcast(+, fV, fA, X); Q isa Matrix && Q == broadcast(+, fV, fA, fX))
            @test broadcast!(+, Z, fV, fA, X) == broadcast(+, fV, fA, fX)
            @test (Q = broadcast(*, s, fV, fA, X); Q isa typeof(X) && Q == broadcast(*, s, fV, fA, fX))
            @test broadcast!(*, Z, s, fV, fA, X) == broadcast(*, s, fV, fA, fX)

            @test X .* 2.0 == X .* (2.0,) == fX .* 2.0
            @test X .* 2.0 isa typeof(X)
            @test X .* (2.0,) isa typeof(X)
            @test isequal(X .* Inf, fX .* Inf)

            two = 2
            @test X .^ 2 ==  X .^ (2,) == fX .^ 2 == X .^ two
            @test X .^ 2 isa typeof(X)
            @test X .^ (2,) isa typeof(X)
            @test X .^ two isa typeof(X)
            @test X .^ 0 == fX .^ 0
            @test X .^ -1 == fX .^ -1

            for (Y, fY) in zip(structuredarrays, fstructuredarrays)
                @test broadcast(+, X, Y) == broadcast(+, fX, fY)
                @test broadcast!(+, Z, X, Y) == broadcast(+, fX, fY)
                @test broadcast(*, X, Y) == broadcast(*, fX, fY)
                @test broadcast!(*, Z, X, Y) == broadcast(*, fX, fY)
            end
        end
        diagonals = (D, B, T)
        fdiagonals = map(Array, diagonals)
        for (X, fX) in zip(diagonals, fdiagonals)
            for (Y, fY) in zip(diagonals, fdiagonals)
                @test broadcast(+, X, Y)::Union{Diagonal,Bidiagonal,Tridiagonal} == broadcast(+, fX, fY)
                @test broadcast!(+, Z, X, Y) == broadcast(+, fX, fY)
                @test broadcast(*, X, Y)::Union{Diagonal,Bidiagonal,Tridiagonal} == broadcast(*, fX, fY)
                @test broadcast!(*, Z, X, Y) == broadcast(*, fX, fY)
            end
        end
        UU = UnitUpperTriangular(rand(N,N))
        UL = UnitLowerTriangular(rand(N,N))
        unittriangulars = (UU, UL)
        Ttris = typeof.((UpperTriangular(parent(UU)), LowerTriangular(parent(UU))))
        funittriangulars = map(Array, unittriangulars)
        for (X, fX, Ttri) in zip(unittriangulars, funittriangulars, Ttris)
            @test (Q = broadcast(sin, X); typeof(Q) == Ttri && Q == broadcast(sin, fX))
            @test broadcast!(sin, Z, X) == broadcast(sin, fX)
            @test (Q = broadcast(cos, X); Q isa Matrix && Q == broadcast(cos, fX))
            @test broadcast!(cos, Z, X) == broadcast(cos, fX)
            @test (Q = broadcast(*, s, X); typeof(Q) == Ttri && Q == broadcast(*, s, fX))
            @test broadcast!(*, Z, s, X) == broadcast(*, s, fX)
            @test (Q = broadcast(+, fV, fA, X); Q isa Matrix && Q == broadcast(+, fV, fA, fX))
            @test broadcast!(+, Z, fV, fA, X) == broadcast(+, fV, fA, fX)
            @test (Q = broadcast(*, s, fV, fA, X); typeof(Q) == Ttri && Q == broadcast(*, s, fV, fA, fX))
            @test broadcast!(*, Z, s, fV, fA, X) == broadcast(*, s, fV, fA, fX)

            @test X .* 2.0 == X .* (2.0,) == fX .* 2.0
            @test X .* 2.0 isa Ttri
            @test X .* (2.0,) isa Ttri
            @test isequal(X .* Inf, fX .* Inf)

            two = 2
            @test X .^ 2 ==  X .^ (2,) == fX .^ 2 == X .^ two
            @test X .^ 2 isa typeof(X) # special cased, as isstructurepreserving
            @test X .^ (2,) isa Ttri
            @test X .^ two isa Ttri
            @test X .^ 0 == fX .^ 0
            @test X .^ -1 == fX .^ -1

            for (Y, fY) in zip(unittriangulars, funittriangulars)
                @test broadcast(+, X, Y) == broadcast(+, fX, fY)
                @test broadcast!(+, Z, X, Y) == broadcast(+, fX, fY)
                @test broadcast(*, X, Y) == broadcast(*, fX, fY)
                @test broadcast!(*, Z, X, Y) == broadcast(*, fX, fY)
            end
        end

        S = SymTridiagonal(rand(N), rand(max(0,N-1)))
        fS = Array(S)
        Stri = typeof(S)

        @test (Q = broadcast(sin, S); typeof(Q) == Stri && Q == broadcast(sin, fS))
        @test broadcast!(sin, Z, S) == broadcast(sin, fS)
        @test (Q = broadcast(cos, S); Q isa Matrix && Q == broadcast(cos, fS))
        @test broadcast!(cos, Z, S) == broadcast(cos, fS)
        @test (Q = broadcast(*, s, S); typeof(Q) == Stri && Q == broadcast(*, s, fS))
        @test broadcast!(*, Z, s, S) == broadcast(*, s, fS)
        @test (Q = broadcast(+, fV, fA, S); Q isa Matrix && Q == broadcast(+, fV, fA, fS))
        @test broadcast!(+, Z, fV, fA, S) == broadcast(+, fV, fA, fS)
        @test (Q = broadcast(*, s, fV, fA, S); Q isa Tridiagonal && Q == broadcast(*, s, fV, fA, fS))
        @test broadcast!(*, Z, s, fV, fA, S) == broadcast(*, s, fV, fA, fS)

        @test S .* 2.0 == S .* (2.0,) == fS .* 2.0
        @test S .* 2.0 isa Stri
        @test S .* (2.0,) isa Tridiagonal
        @test isequal(S .* Inf, fS .* Inf)

        two = 2
        @test S .^ 2 ==  S .^ (2,) == fS .^ 2 == S .^ two
        @test S .^ 2 isa Stri
        @test S .^ (2,) isa Tridiagonal
        @test S .^ two isa Stri
        @test S .^ 0 == fS .^ 0
        @test S .^ -1 == fS .^ -1

        @testset "type-stability in Bidiagonal" begin
            B2 = @inferred (B -> .- B)(B)
            @test B2 isa Bidiagonal
            @test B2 == -1 * B
            B2 = @inferred (B -> B .* 2)(B)
            @test B2 isa Bidiagonal
            @test B2 == B + B
            B2 = @inferred (B -> 2 .* B)(B)
            @test B2 isa Bidiagonal
            @test B2 == B + B
            B2 = @inferred (B -> B ./ 1)(B)
            @test B2 isa Bidiagonal
            @test B2 == B
            B2 = @inferred (B -> 1 .\ B)(B)
            @test B2 isa Bidiagonal
            @test B2 == B
        end

        @testset "left zero absorbing functions" begin
            fD = fdiagonals[1]
            @test (Q = broadcast(/, D, fV); Q isa Diagonal && Q == broadcast(/, fD, fV))
            @test (Q = broadcast(/, fV, D); Q isa Matrix && Q == broadcast(/, fV, fD))
            if N > 0
                a = copy(fV)
                a[1] = 0
                @test (Q = broadcast(/, D, a); Q isa Matrix
                    && Q[2:end, :] == broadcast(/, fD, a)[2:end, :]
                    && Q[1, 1] == Inf
                    && all(isnan, Q[1, 2:end]))
            end
        end
    end
end

@testset "broadcast! where the destination is a structured matrix" begin
    @testset for N in (0,1,2,5)
        A = rand(N, N)
        sA = A + copy(A')
        D = Diagonal(rand(N))
        Bu = Bidiagonal(rand(N), rand(max(0,N-1)), :U)
        Bl = Bidiagonal(rand(N), rand(max(0,N-1)), :L)
        T = Tridiagonal(rand(max(0,N-1)), rand(N), rand(max(0,N-1)))
        ◣ = LowerTriangular(rand(N,N))
        ◥ = UpperTriangular(rand(N,N))
        UH = UpperHessenberg(rand(N,N))
        M = Matrix(rand(N,N))

        @test broadcast!(sin, copy(D), D)::Diagonal == sin.(D)::Diagonal
        @test broadcast!(sin, copy(Bu), Bu)::Bidiagonal == sin.(Bu)::Bidiagonal
        @test broadcast!(sin, copy(Bl), Bl)::Bidiagonal == sin.(Bl)::Bidiagonal
        @test broadcast!(sin, copy(T), T)::Tridiagonal == sin.(T)::Tridiagonal
        @test broadcast!(sin, copy(◣), ◣)::LowerTriangular == sin.(◣)::LowerTriangular
        @test broadcast!(sin, copy(◥), ◥)::UpperTriangular == sin.(◥)::UpperTriangular
        @test broadcast!(sin, copy(UH), UH)::UpperHessenberg == sin.(UH)::UpperHessenberg
        @test broadcast!(sin, copy(M), M)::Matrix == sin.(M)::Matrix
        @test broadcast!(*, copy(D), D, A) == Diagonal(broadcast(*, D, A))
        @test broadcast!(*, copy(Bu), Bu, A) == Bidiagonal(broadcast(*, Bu, A), :U)
        @test broadcast!(*, copy(Bl), Bl, A) == Bidiagonal(broadcast(*, Bl, A), :L)
        @test broadcast!(*, copy(T), T, A) == Tridiagonal(broadcast(*, T, A))
        @test broadcast!(*, copy(◣), ◣, A) == LowerTriangular(broadcast(*, ◣, A))
        @test broadcast!(*, copy(◥), ◥, A) == UpperTriangular(broadcast(*, ◥, A))
        @test broadcast!(*, copy(UH), UH, A) == UpperHessenberg(broadcast(*, UH, A))
        @test broadcast!(*, copy(M), M, A) == Matrix(broadcast(*, M, A))

        if N > 2
            @test_throws ArgumentError broadcast!(cos, copy(D), D)
            @test_throws ArgumentError broadcast!(cos, copy(Bu), Bu)
            @test_throws ArgumentError broadcast!(cos, copy(Bl), Bl)
            @test_throws ArgumentError broadcast!(cos, copy(T), T)
            @test_throws ArgumentError broadcast!(cos, copy(◣), ◣)
            @test_throws ArgumentError broadcast!(cos, copy(◥), ◥)
            @test_throws ArgumentError broadcast!(+, copy(D), D, A)
            @test_throws ArgumentError broadcast!(+, copy(Bu), Bu, A)
            @test_throws ArgumentError broadcast!(+, copy(Bl), Bl, A)
            @test_throws ArgumentError broadcast!(+, copy(T), T, A)
            @test_throws ArgumentError broadcast!(+, copy(◣), ◣, A)
            @test_throws ArgumentError broadcast!(+, copy(◥), ◥, A)
            @test_throws ArgumentError broadcast!(*, copy(◥), ◣, 2)
            @test_throws ArgumentError broadcast!(*, copy(Bu), Bl, 2)
        end
    end
end

@testset "map[!] over combinations of structured matrices" begin
    N = 3
    fA = rand(N, N)
    Z = copy(fA)
    D = Diagonal(rand(N))
    B = Bidiagonal(rand(N), rand(N - 1), :U)
    T = Tridiagonal(rand(N - 1), rand(N), rand(N - 1))
    S = SymTridiagonal(rand(N), rand(N - 1))
    U = UpperTriangular(rand(N,N))
    L = LowerTriangular(rand(N,N))
    UH = UpperHessenberg(rand(N,N))
    Sy = Symmetric(rand(N,N))
    H = Hermitian(rand(N,N))
    M = Matrix(rand(N,N))
    structuredarrays = (M, D, B, T, S, U, L, UH, Sy, H)
    fstructuredarrays = map(Array, structuredarrays)
    for (X, fX) in zip(structuredarrays, fstructuredarrays)
        @test (Q = map(sin, X); typeof(Q) == typeof(X) && Q == map(sin, fX))
        @test map!(sin, Z, X) == map(sin, fX)
        @test map(cos, X) == map(cos, fX)
        @test map!(cos, Z, X) == map(cos, fX)
        @test (Q = map(+, fA, X); Q isa Matrix && Q == map(+, fA, fX))
        @test map!(+, Z, fA, X) == map(+, fA, fX)
        for (Y, fY) in zip(structuredarrays, fstructuredarrays)
            @test map(+, X, Y) == map(+, fX, fY)
            @test map!(+, Z, X, Y) == map(+, fX, fY)
            @test map(*, X, Y) == map(*, fX, fY)
            @test map!(*, Z, X, Y) == map(*, fX, fY)
            @test map(+, X, fA, Y) == map(+, fX, fA, fY)
            @test map!(+, Z, X, fA, Y) == map(+, fX, fA, fY)
        end
    end
    diagonals = (D, B, T)
    fdiagonals = map(Array, diagonals)
    for (X, fX) in zip(diagonals, fdiagonals)
        for (Y, fY) in zip(diagonals, fdiagonals)
            @test map(+, X, Y)::Union{Diagonal,Bidiagonal,Tridiagonal} == broadcast(+, fX, fY)
            @test map!(+, Z, X, Y) == broadcast(+, fX, fY)
            @test map(*, X, Y)::Union{Diagonal,Bidiagonal,Tridiagonal} == broadcast(*, fX, fY)
            @test map!(*, Z, X, Y) == broadcast(*, fX, fY)
        end
    end
    # these would be valid for broadcast, but not for map
    @test_throws DimensionMismatch map(+, D, Diagonal(rand(1)))
    @test_throws DimensionMismatch map(+, D, Diagonal(rand(1)), D)
    @test_throws DimensionMismatch map(+, D, D, Diagonal(rand(1)))
    @test_throws DimensionMismatch map(+, Diagonal(rand(1)), D, D)
end

@testset "Issue #33397" begin
    N = 5
    U = UpperTriangular(rand(N, N))
    L = LowerTriangular(rand(N, N))
    UnitU = UnitUpperTriangular(rand(N, N))
    UnitL = UnitLowerTriangular(rand(N, N))
    D = Diagonal(rand(N))
    @test U .+ L .+ D == U + L + D
    @test L .+ U .+ D == L + U + D
    @test UnitU .+ UnitL .+ D == UnitU + UnitL + D
    @test UnitL .+ UnitU .+ D == UnitL + UnitU + D
    @test U .+ UnitL .+ D == U + UnitL + D
    @test L .+ UnitU .+ D == L + UnitU + D
    @test L .+ U .+ L .+ U == L + U + L + U
    @test U .+ L .+ U .+ L == U + L + U + L
    @test L .+ UnitL .+ UnitU .+ U .+ D == L + UnitL + UnitU + U + D
    @test L .+ U .+ D .+ D .+ D .+ D == L + U + D + D + D + D
end
@testset "Broadcast Returned Types" begin
    # Issue 35245
    N = 3
    dV = rand(N)
    evu = rand(N-1)
    evl = rand(N-1)

    Bu = Bidiagonal(dV, evu, :U)
    Bl = Bidiagonal(dV, evl, :L)
    T = Tridiagonal(evl, dV * 2, evu)

    @test typeof(Bu .+ Bl) <: Tridiagonal
    @test typeof(Bl .+ Bu) <: Tridiagonal
    @test typeof(Bu .+ Bu) <: Bidiagonal
    @test typeof(Bl .+ Bl) <: Bidiagonal
    @test Bu .+ Bl == T
    @test Bl .+ Bu == T
    @test Bu .+ Bu == Bidiagonal(dV * 2, evu * 2, :U)
    @test Bl .+ Bl == Bidiagonal(dV * 2, evl * 2, :L)


    @test typeof(Bu .* Bl) <: Tridiagonal
    @test typeof(Bl .* Bu) <: Tridiagonal
    @test typeof(Bu .* Bu) <: Bidiagonal
    @test typeof(Bl .* Bl) <: Bidiagonal

    @test Bu .* Bl == Tridiagonal(zeros(N-1), dV .* dV, zeros(N-1))
    @test Bl .* Bu == Tridiagonal(zeros(N-1), dV .* dV, zeros(N-1))
    @test Bu .* Bu == Bidiagonal(dV .* dV, evu .* evu, :U)
    @test Bl .* Bl == Bidiagonal(dV .* dV, evl .* evl, :L)

    Bu2 =  Bu .* 2
    @test typeof(Bu2) <: Bidiagonal && Bu2.uplo == 'U'
    Bu2 = 2 .* Bu
    @test typeof(Bu2) <: Bidiagonal && Bu2.uplo == 'U'
    Bl2 =  Bl .* 2
    @test typeof(Bl2) <: Bidiagonal && Bl2.uplo == 'L'
    Bu2 = 2 .* Bl
    @test typeof(Bl2) <: Bidiagonal && Bl2.uplo == 'L'

    # Example of Nested Broadcasts
    tmp = (1 .* 2) .* (Bidiagonal(1:3, 1:2, 'U') .* (3 .* 4)) .* (5 .* Bidiagonal(1:3, 1:2, 'L'))
    @test typeof(tmp) <: Tridiagonal

end

struct Zero36193 end
Base.iszero(::Zero36193) = true
LinearAlgebra.iszerodefined(::Type{Zero36193}) = true
@testset "PR #36193" begin
    f(::Union{Int, Zero36193}) = Zero36193()
    function test(el)
        M = [el el
             el el]
        v = [el, el]
        U = UpperTriangular(M)
        L = LowerTriangular(M)
        D = Diagonal(v)
        for (T, A) in [(UpperTriangular, U), (LowerTriangular, L), (Diagonal, D)]
            @test identity.(A) isa typeof(A)
            @test map(identity, A) isa typeof(A)
            @test f.(A) isa T{Zero36193}
            @test map(f, A) isa T{Zero36193}
        end
    end
    # This should not need `zero(::Type{Zero36193})` to be defined
    test(1)
    Base.zero(::Type{Zero36193}) = Zero36193()
    # This should not need `==(::Zero36193, ::Int)` to be defined as `iszerodefined`
    # returns true.
    test(Zero36193())
end

# structured broadcast with function returning non-number type
@test tuple.(Diagonal([1, 2])) == [(1,) (0,); (0,) (2,)]

@testset "Broadcast with missing (#54467)" begin
    select_first(x, y) = x
    diag = Diagonal([1,2])
    @test select_first.(diag, missing) == diag
    @test select_first.(diag, missing) isa Diagonal{Int}
    @test isequal(select_first.(missing, diag), fill(missing, 2, 2))
    @test select_first.(missing, diag) isa Matrix{Missing}
end

@testset "broadcast over structured matrices with matrix elements" begin
    function standardbroadcastingtests(D, T)
        M = [x for x in D]
        Dsum = D .+ D
        @test Dsum isa T
        @test Dsum == M .+ M
        Dcopy = copy.(D)
        @test Dcopy isa T
        @test Dcopy == D
        Df = float.(D)
        @test Df isa T
        @test Df == D
        @test eltype(eltype(Df)) <: AbstractFloat
        @test (x -> (x,)).(D) == (x -> (x,)).(M)
        @test (x -> 1).(D) == ones(Int,size(D))
        @test all(==(2), ndims.(D))
        @test_throws MethodError size.(D)
    end
    @testset "Diagonal" begin
        @testset "square" begin
            A = [1 3; 2 4]
            D = Diagonal([A, A])
            standardbroadcastingtests(D, Diagonal)
            @test sincos.(D) == sincos.(Matrix{eltype(D)}(D))
            M = [x for x in D]
            @test cos.(D) == cos.(M)
        end

        @testset "different-sized square blocks" begin
            D = Diagonal([ones(3,3), fill(3.0,2,2)])
            standardbroadcastingtests(D, Diagonal)
        end

        @testset "rectangular blocks" begin
            D = Diagonal([ones(Bool,3,4), ones(Bool,2,3)])
            standardbroadcastingtests(D, Diagonal)
        end

        @testset "incompatible sizes" begin
            A = reshape(1:12, 4, 3)
            B = reshape(1:12, 3, 4)
            D1 = Diagonal(fill(A, 2))
            D2 = Diagonal(fill(B, 2))
            @test_throws DimensionMismatch D1 .+ D2
        end
    end
    @testset "Bidiagonal" begin
        A = [1 3; 2 4]
        B = Bidiagonal(fill(A,3), fill(A,2), :U)
        standardbroadcastingtests(B, Bidiagonal)
    end
    @testset "UpperTriangular" begin
        A = [1 3; 2 4]
        U = UpperTriangular([(i+j)*A for i in 1:3, j in 1:3])
        standardbroadcastingtests(U, UpperTriangular)
    end
    @testset "SymTridiagonal" begin
        m = SizedArrays.SizedArray{(2,2)}([1 2; 3 4])
        S = SymTridiagonal(fill(m,4), fill(m,3))
        standardbroadcastingtests(S, SymTridiagonal)
    end
end

@testset "newindex with BandIndex" begin
    ind = Broadcast.newindex(rand(2,2),LinearAlgebra.BandIndex(0,1))
    @test ind == CartesianIndex(1,1)
end

@testset "nested triangular broadcast" begin
    for T in (LowerTriangular, UpperTriangular)
        L = T(rand(Int,4,4))
        M = Matrix(L)
        @test L .+ L .+ 0 .+ L .+ 0 .- L == 2M
    end
end

@testset "Rectangular UpperHessenberg" begin
    UH = UpperHessenberg(ones(4,3))
    UH2 = UH .+ UH .- UH
    @test UH2 == UH
    @test UH2 isa UpperHessenberg
end

@testset "forwarding broadcast to the diag for a Diagonal" begin
    D = Diagonal(1:4)
    D2 = D .* 2
    @test D2 isa Diagonal{Int, <:AbstractRange{Int}}

    # test for wrappers that opt into Diagonal-like broadcasting
    U = UpperTriangular(D)
    bc = Broadcast.broadcasted(+, D, U)
    bcD = Broadcast.broadcasted(+, D, D)
    S = typeof(Broadcast.BroadcastStyle(typeof(bcD)))
    bc2 = convert(Broadcast.Broadcasted{S}, bc)
    @test copy(bc2) == copy(bc) == copy(bcD)
    @test copy(bc2) isa Diagonal
end

@testset "Symmetric/Hermitian broadcasting scalar" begin
    S = Symmetric(randn(ComplexF64, 3,3))
    H = Hermitian(randn(ComplexF64, 3,3))
    for M in (S, H)
        for f in (abs, abs2, real, conj, exp, sin, cos)
            fM = broadcast(f, M)
            @test fM isa LinearAlgebra.wrappertype(M)
            @test fM == broadcast(f, Matrix(M))
        end
        for f in (log, sqrt, imag)
            fM = broadcast(f, M)
            if M isa Symmetric
                @test fM isa Symmetric
            end
            @test fM == broadcast(f, Matrix(M))
        end
        M .^ 2 isa LinearAlgebra.wrappertype(M)
        M .^ 2 == Matrix(M) .^ 2
    end
    for f in (+, -, *, /)
        for k in (2, 2im)
            fS = broadcast(f, S, k)
            @test fS isa Symmetric
            @test fS == broadcast(f, Matrix(S), k)
        end
        fH = broadcast(f, H, 2)
        @test fH isa Hermitian
        @test fH == broadcast(f, Matrix(H), 2)
        fH = broadcast(f, H, 2im)
        @test fH == broadcast(f, Matrix(H), 2im)
    end
    @test_throws ArgumentError H .*= im
end

@testset "Symmetric/Hermitian broadcasting matrix" begin
    Dr = Diagonal(randn(3))
    Dc = Diagonal(randn(ComplexF64, 3))
    Tr = SymTridiagonal(randn(3),randn(2))
    Tc = SymTridiagonal(randn(ComplexF64, 3),randn(ComplexF64, 2))
    Sr = Symmetric(randn(3,3))
    Sc = Symmetric(randn(ComplexF64, 3,3))
    Hr = Hermitian(randn(3,3))
    Hc = Hermitian(randn(ComplexF64, 3,3))
    # Diagonal, SymTridiagonal
    @test Dr .+ Tr isa SymTridiagonal{<:Real}
    @test Dr .+ Tr == Matrix(Dr) + Matrix(Tr)
    @test Dr .+ Tc isa SymTridiagonal
    @test Dr .+ Tc == Matrix(Dr) + Matrix(Tc)
    @test Dc .+ Tr isa SymTridiagonal
    @test Dc .+ Tr == Matrix(Dc) + Matrix(Tr)
    @test Dc .+ Tc isa SymTridiagonal
    @test Dc .+ Tc == Matrix(Dc) + Matrix(Tc)
    # Diagonal, Symmetric
    @test Dr .+ Sr isa Symmetric{<:Real}
    @test Dr .+ Sr == Matrix(Dr) + Matrix(Sr)
    @test Dr .+ Sc isa Symmetric
    @test Dr .+ Sc == Matrix(Dr) + Matrix(Sc)
    @test Dc .+ Sr isa Symmetric
    @test Dc .+ Sr == Matrix(Dc) + Matrix(Sr)
    @test Dc .+ Sc isa Symmetric
    @test Dc .+ Sc == Matrix(Dc) + Matrix(Sc)
    # Diagonal, Hermitian
    @test Dr .+ Hr isa Hermitian{<:Real}
    @test Dr .+ Hr == Matrix(Dr) + Matrix(Hr)
    @test Dr .+ Hc isa Hermitian
    @test Dr .+ Hc == Matrix(Dr) + Matrix(Hc)
    @test Dc .+ Hr == Matrix(Dc) + Matrix(Hr)
    @test_throws ArgumentError Hr .+= Dc
    @test Dc .+ Hc == Matrix(Dc) + Matrix(Hc)
    @test_throws ArgumentError Hc .+= Dc
    # SymTridiagonal, Symmetric
    @test Tr .+ Sr isa Symmetric{<:Real}
    @test Tr .+ Sr == Matrix(Tr) + Matrix(Sr)
    @test Tr .+ Sc isa Symmetric
    @test Tr .+ Sc == Matrix(Tr) + Matrix(Sc)
    @test Tc .+ Sr isa Symmetric
    @test Tc .+ Sr == Matrix(Tc) + Matrix(Sr)
    @test Tc .+ Sc isa Symmetric
    @test Tc .+ Sc == Matrix(Tc) + Matrix(Sc)
    # SymTridiagonal, Hermitian
    @test Tr .+ Hr isa Hermitian{<:Real}
    @test Tr .+ Hr == Matrix(Tr) + Matrix(Hr)
    @test Tr .+ Hc == Matrix(Tr) + Matrix(Hc)
    @test Tr .+ Hc isa Hermitian
    @test Tc .+ Hr == Matrix(Tc) + Matrix(Hr)
    @test_throws ArgumentError Hr .+= Tc
    @test Tc .+ Hc == Matrix(Tc) + Matrix(Hc)
    @test_throws ArgumentError Hc .+= Tc
    for uplo1 in (:U, :L), uplo2 in (:U, :L)
        # Symmetric, Hermitian
        Sr = Symmetric(randn(3,3), uplo1)
        Sc = Symmetric(randn(ComplexF64, 3,3), uplo1)
        Hr = Hermitian(randn(3,3), uplo2)
        Hc = Hermitian(randn(ComplexF64, 3,3), uplo2)
        @test Sr .+ Hr isa Hermitian{<:Real}
        @test Sr .+ Hr == Matrix(Sr) + Matrix(Hr)
        @test Sr .+ Hc isa Hermitian
        @test Sr .+ Hc == Matrix(Sr) + Matrix(Hc)
        @test Sc .+ Hr == Matrix(Sc) + Matrix(Hr)
        @test_throws ArgumentError Hr .+= Sc
        @test Sc .+ Hc == Matrix(Sc) + Matrix(Hc)
        @test_throws ArgumentError Hc .+= Sc
        # Symmetric, Symmetric
        Sr1 = Symmetric(randn(3,3), uplo1)
        Sc1 = Symmetric(randn(ComplexF64, 3,3), uplo1)
        Sr2 = Symmetric(randn(3,3), uplo2)
        Sc2 = Symmetric(randn(ComplexF64, 3,3), uplo2)
        @test Sr1 .+ Sr2 isa Symmetric{<:Real}
        @test Sr1 .+ Sr2 == Matrix(Sr1) + Matrix(Sr2)
        @test Sr1 .+ Sc2 isa Symmetric
        @test Sr1 .+ Sc2 == Matrix(Sr1) + Matrix(Sc2)
        @test Sc1 .+ Sc2 isa Symmetric
        @test Sc1 .+ Sc2 == Matrix(Sc1) + Matrix(Sc2)
        # Hermitian, Hermitian
        Hr1 = Hermitian(randn(3,3), uplo1)
        Hc1 = Hermitian(randn(ComplexF64, 3,3), uplo1)
        Hr2 = Hermitian(randn(3,3), uplo2)
        Hc2 = Hermitian(randn(ComplexF64, 3,3), uplo2)
        @test Hr1 .+ Hr2 isa Hermitian{<:Real}
        @test Hr1 .+ Hr2 == Matrix(Hr1) + Matrix(Hr2)
        @test Hr1 .+ Hc2 isa Hermitian
        @test Hr1 .+ Hc2 == Matrix(Hr1) + Matrix(Hc2)
        @test Hc1 .+ Hc2 isa Hermitian
        @test Hc1 .+ Hc2 == Matrix(Hc1) + Matrix(Hc2)
    end
end


@testset "broadcast into SymTridiagonal with NaN off-diagonal (#1911)" begin
    S = SymTridiagonal([1.0, 2.0, 3.0], [NaN, 5.0])
    R = S .* 2
    @test R isa SymTridiagonal
    @test R.dv == [2.0, 4.0, 6.0]
    @test isequal(R.ev, [NaN, 10.0])
    @test isequal(Matrix(S .+ 0), Matrix(S))
    @test isequal(Matrix(identity.(S)), Matrix(S))
    T = SymTridiagonal([1.0, 2.0], [NaN])
    T .*= 2
    @test isequal(T.ev, [NaN])
end

@testset "in-place assignment into a banded matrix aliasing its source (#1909)" begin
    mk() = Tridiagonal([1, 2], [3, 4, 5], [6, 7])
    T = mk(); T .= T'
    @test T == Matrix(mk()')
    T = mk(); copyto!(T, T')
    @test T == Matrix(mk()')
    T = mk(); T .+= T'
    @test T == Matrix(mk()) .+ Matrix(mk()')
    mkf() = Tridiagonal([1.0, 2], [3.0, 4, 5], [6.0, 7])
    T = mkf(); T .= (T .+ T') ./ 2
    @test T == (Matrix(mkf()) .+ Matrix(mkf()')) ./ 2
    D = Diagonal([1, 2, 3]); D .= Diagonal(view(D.diag, 3:-1:1))
    @test D.diag == [3, 2, 1]
    # a destination that is itself an argument is updated elementwise, as before
    T = mk(); T .= 2 .* T
    @test T == 2 .* Matrix(mk())
    S = SymTridiagonal([1, 2, 3], [4, 5]); S .= 2 .* S
    @test S == 2 .* Matrix(SymTridiagonal([1, 2, 3], [4, 5]))
end

@testset "unknown zeros and non-numeric results" begin
    for d in (String[], ["a"])
        @test identity.(Diagonal(d)) == reshape(d, length(d), length(d))
    end
    D = Diagonal([1, 2])
    for T in (Real, Number, Integer, AbstractFloat, Any)
        A = T[1 2; 3 4]
        @test D .* A == Matrix(D) .* A
        @test D ./ A == Matrix(D) ./ A
    end
    S = Symmetric([1 2; 2 3])
    for f in (string, Char, tuple, x -> x => 1)
        @test f.(S) == f.(Matrix(S))
        @test map(f, S) == map(f, Matrix(S))
    end
end

@testset "structure after singleton expansion and fusion" begin
    for n in (0, 1, 3)
        A = reshape(collect(1:n^2), n, n)
        D = Diagonal(1:n)
        U = UpperTriangular(A)
        row = reshape(1:n, 1, n)
        col = reshape(1:n, n, 1)
        for X in (D, U, LowerTriangular(A), UpperHessenberg(A), Tridiagonal(A))
            M = Matrix(X)
            @test X .+ 2 .* A == M .+ 2 .* A
            @test X .+ col .* row == M .+ col .* row
            @test X .* row == M .* row
            @test X .* col == M .* col
            @test X .* (1:n)' == M .* (1:n)'
            @test X .+ Diagonal([3]) == M .+ 3
            @test X .+ cos.(D) == M .+ cos.(Matrix(D))
        end
        @test Diagonal([3]) .* A == 3 .* A
        for X in (Symmetric(A), Hermitian(A), Tridiagonal(A))
            @test X .+ U .- D == Matrix(X) .+ Matrix(U) .- Matrix(D)
            @test D .+ (X .+ U) == Matrix(D) .+ (Matrix(X) .+ Matrix(U))
        end
    end
    D = Diagonal([1., 2.])
    @test_throws ArgumentError copy(D) .= Diagonal([3.])
    @test isequal((D .* [1. Inf; 2. 3.])::Matrix, [1. NaN; 0. 6.])
    # A scalar reference can be backed by an array entry.
    a = [1.]
    @test (D .* Ref(1.)) isa Diagonal
    @test (D .* Ref(a, 1))::Diagonal == Matrix(D)
    a[1] = Inf
    @test isequal((D .* Ref(a, 1))::Matrix, Matrix(D) .* Inf)
    @test isempty(Diagonal(Int[]) .* Ref(Vector{BigInt}(undef, 1), 1))
    @test isnan((D .+ (0 .* 1) .* [1. Inf; 2. 3.])[1, 2])
    for x in (NaN, Inf, -Inf)
        A = [1. x; 1. 1.]
        for f in (/, mod, rem)
            # a zero that isn't stored has no sign
            @test isequal(f.(D, A) .+ 0.0, f.(Matrix(D), A) .+ 0.0)
            @test f.(D, [1. -2.; 3. 4.]) isa Diagonal
        end
        @test isequal(dot.(D, A), dot.(Matrix(D), A))
        @test isequal(A .* D, A .* Matrix(D))
        @test_throws ArgumentError copy(D) .= D .* A
        @test isequal(D .* x, Matrix(D) .* x)
        @test isequal(D .* A .* x, Matrix(D) .* A .* x)
    end
    T = Tridiagonal([1], [1, 2], [1])
    U = UpperTriangular([1 2; 3 4])
    @test broadcast(*, D, T, U) isa Diagonal
    @test broadcast(+, U, U, Bidiagonal([1, 2], [3], :U)) isa UpperTriangular
    B = Bidiagonal([1, 2], [3], :U)
    for W in (Symmetric, Hermitian), u in (:U, :L)
        S = W([1 2; 3 4], u)
        result = broadcast(*, B, S, U)
        @test result isa Bidiagonal
        @test Matrix(result) == Matrix(B) .* Matrix(S) .* Matrix(U)
    end
    @test broadcast(+, UnitUpperTriangular(U), B, U) isa UpperTriangular
    @test broadcast(*, SymTridiagonal([1, 2], [3]), B, LowerTriangular(ones(Int, 2, 2))) isa SymTridiagonal
    @test broadcast(+, D, T, U) == Matrix(D) + Matrix(T) + Matrix(U)
    @test broadcast(+, D, T, U) isa Matrix
    half = Diagonal(Float16[1, 2])
    large = [1 100000; 3 4]
    small = [1 1//1000000000; 3 4]
    # 100000 becomes Inf on conversion to Float16, even though it is a finite Int.
    @test isequal(half .* large, Matrix(half) .* large)
    @test isequal(large .* half, large .* Matrix(half))
    @test isequal(half ./ small, Matrix(half) ./ small)
    @test isequal(broadcast(*, half, Tridiagonal(large), UpperTriangular(large)),
                  broadcast(*, Matrix(half), large, Matrix(UpperTriangular(large))))
    A = fill(1e300, 2, 2)
    @test isequal(A .* A .* D, [Inf NaN; NaN Inf])
    @test Diagonal([3]) .* ones(2, 3) == fill(3., 2, 3)
    @test UpperHessenberg(ones(3, 1)) .+ ones(3, 3) == [2 2 2; 2 2 2; 1 1 1]
end

@testset "the destination determines the reflection and stored triangle" begin
    A = [1 2 3; 4 5 6; 7 8 9]
    for W in (Symmetric, Hermitian), u in (:U, :L), v in (:U, :L)
        dest = W(zeros(Int, 3, 3), u)
        src = W(A, v)
        dest .= src
        @test Matrix(dest) == Matrix(src)
        dest .= src .* 2
        @test Matrix(dest) == 2 .* Matrix(src)
        if W === Symmetric
            dest .= src .+ dest .- dest
            @test Matrix(dest) == Matrix(src)
        end
        dest .= Diagonal([1, 2, 3])
        @test Matrix(dest) == Matrix(Diagonal([1, 2, 3]))
        T = SymTridiagonal([1, 2, 3], [4, 5])
        dest .= T .* 2
        @test Matrix(dest) == Matrix(T) .* 2
        @test_throws ArgumentError dest .= T .* [1 2 3]
        @test_throws ArgumentError dest .= T .* [1, 2, 3]
        data = copy(A)
        dst = W(data, u)
        other = W(view(data, 3:-1:1, 3:-1:1), v)
        expected = Matrix(other) .* 2
        dst .= other .* 2
        @test Matrix(dst) == expected
    end
    H = Hermitian(zeros(ComplexF64, 2, 2))
    @test_throws ArgumentError H .= Symmetric([1 2im; 2im 3])
    @test_throws ArgumentError H .= Diagonal([1im, 2])
    @test_throws ArgumentError H .= SymTridiagonal([1, 3], [2im])
    @test_throws ArgumentError H .= (x -> x * im).(Symmetric([1 2; 2 3]))
    H .= Symmetric([1 2; 2 3])
    @test Matrix(H) == [1 2; 2 3]
    @test isequal(H .* Inf, Matrix(H) .* Inf)
    @test isequal(H ./ 0, Matrix(H) ./ 0)
    for x in (1., Inf, NaN)
        h = Hermitian(fill(complex(x), 1, 1))
        @test isequal(h .^ 2, Matrix(h) .^ 2)
        @test isequal(h .* h, Matrix(h) .* Matrix(h))
    end
    block(x) = [x 2; 3 4]
    dest = Symmetric(fill(zeros(Int, 2, 2), 2, 2))
    @test_throws ArgumentError dest .= block.(Symmetric([1 2; 2 3]))
end

@testset "overlapping views in triangular broadcast" begin
    for W in (UpperTriangular, LowerTriangular)
        A = W([1 2; 3 4])
        @test (A .+ A) isa W
        @test A .+ W(fill(3, 1, 1)) == Matrix(A) .+ 3
        @test W(fill(3, 1, 1)) .+ A == 3 .+ Matrix(A)
    end
    for W in (UpperTriangular, LowerTriangular, UpperHessenberg)
        data = [1 2 3; 4 5 6; 7 8 9]
        dest = W(data)
        src = W(view(data, 3:-1:1, 3:-1:1))
        expected = Matrix(src) .* 2
        dest .= src .* 2
        @test Matrix(dest) == expected
    end
end

@testset "integer division with no structural zeros" begin
    for op in (div, mod, rem, fld, cld, //), n in (0, 1)
        D = Diagonal(ones(Int, n))
        @test op.(D, D) == op.(Matrix(D), Matrix(D))
    end
    D = Diagonal([1, 2])
    @test_throws DivideError div.(D, D)
end

@testset "the implicit zero participates in type narrowing" begin
    @test (2 .* Diagonal(Real[1, 2])) isa Diagonal
    for make in (Diagonal, UpperTriangular, Symmetric)
        # A diagonal narrows its stored vector. Other wrappers narrow the full matrix.
        for x in (Real[1 2; 3 4], Real[1. 2.; 3. 4.])
            got = identity.(make(x))
            want = make === Diagonal ? Diagonal(identity.(diag(x))) : identity.(Matrix(make(x)))
            @test got == want && eltype(got) === eltype(want)
        end
    end
    D = Diagonal([1, 2])
    for nonzero in (missing, "yes")
        f(x) = iszero(x) ? 0 : nonzero
        @test isequal(f.(D), f.(Matrix(D)))
    end
end

@testset "a structural zero absorbs only finite values" begin
    for X in (Diagonal([1., 2.]), Bidiagonal([1., 2.], [3.], :U), UpperTriangular([1. 2.; 3. 4.]),
              LowerTriangular([1. 2.; 3. 4.]), Tridiagonal([1.], [2., 3.], [4.]))
        fX = Matrix(X)
        for x in (Inf, -Inf, NaN), M in ([1. x; 2. 3.], [1. 2.; x 3.])
            @test isequal(X .* M, fX .* M)
            @test isequal(M .* X, M .* fX)
            @test isequal(X .* (2 .* M), fX .* (2 .* M))
            @test isequal(2 .* X .* M, 2 .* fX .* M)
            @test isequal(X .* view(M, :, :), fX .* M)
        end
        M = [1. 2.; 3. 4.]
        @test typeof(X .* M) == typeof(X)
        @test isequal(X .* (floatmax() .* M), fX .* (floatmax() .* M))
        @test typeof(X .* [1 2; 3 4]) == typeof(X)
    end
    D = Diagonal([1., 2.])
    @test_throws ArgumentError copy(D) .= D .* [1. Inf; 2. 3.]
    @test (copy(D) .= D .* [1. 2.; 3. 4.]) == Diagonal([1., 8.])
end

@testset "exceptional values in stored positions retain the wrapper" begin
    D = Diagonal([1., 2.])
    A = [Inf 2.; 3. 4.]
    U = UpperTriangular([1. 2.; 3. 4.])
    V = [1. NaN; 3. 4.]
    for (got, want, X) in ((D .* A, Matrix(D) .* A, D), (U .* V, Matrix(U) .* V, U),
                           (D .* (A .* A), Matrix(D) .* (A .* A), D), (2 .* (D .* A), 2 .* (Matrix(D) .* A), D))
        @test typeof(got) === typeof(X)
        @test isequal(got, want)
    end
    # finite factors, but not a finite product
    A[1, 1], A[1, 2] = 1., 1e300
    @test D .* A isa Diagonal
    @test isequal(D .* (A .* A), Matrix(D) .* (A .* A))
    @test (Diagonal([2.]) .* D) isa Diagonal
    @test Diagonal([2.]) .* D == 2 .* Matrix(D)
end

@testset "writing into a symmetric matrix checks the values before the first write" begin
    for uplo in (:U, :L)
        H = Hermitian(ComplexF64[2 1+2im; 1-2im 3], uplo)
        want = Matrix(H) .* Matrix(H)
        @test (H .*= H) == want
        @test (H .= H .^ 2) == want .^ 2
        S = Symmetric(fill([1;;], 2, 2), uplo)
        @test (S .*= 2) == fill([2;;], 2, 2)
        # not a reflection: refuse, and change nothing
        for (dest, src) in ((Symmetric([1 2; 2 4], uplo), Diagonal([1, 2]) .+ [0 5; 6 0]),
                            (Symmetric([1 2; 2 4], uplo), UpperTriangular([7 8; 0 9])),
                            (Hermitian([1.0+0im 2im; -2im 4], uplo), Bidiagonal([1, 2], [3], :U)))
            old = copy(dest)
            @test_throws ArgumentError dest .= src .+ Diagonal([1, 1])
            @test dest == old
        end
        S = Symmetric([1.0 2.0; 2.0 4.0], uplo)
        @test isequal(Matrix(S .= Tridiagonal([NaN], [1.0, 2.0], [NaN]) .+ Diagonal([1.0, 1.0])), [2.0 NaN; NaN 3.0])
    end
end

@testset "an element type that isn't inferred comes from the values" begin
    D = Diagonal([1, 2])
    for v in (Real[1, 2], Any[1, 2], Union{Int,Float64}[1, 2.5], Real[1 2; 3 4])
        for A in (D, UpperTriangular([1 2; 0 3]), Symmetric([1 2; 2 3]), Tridiagonal([1], [2, 3], [4]))
            got, want = A .+ v, Matrix(A) .+ v
            @test got == want && eltype(got) === eltype(want)
        end
    end
end

@testset "a lookup outside its domain defers to the real entries" begin
    prices = [7, 9]
    cost(i) = prices[i]
    D = Diagonal([1])
    @test cost.(D) == cost.(Matrix(D))
    @test cost.(UpperTriangular([1;;])) == [7;;]
    @test cost.(LowerTriangular([2;;])) == [9;;]
    @test cost.(D .+ 1) == cost.(Matrix(D) .+ 1)
    out = Diagonal([2])
    @test (out .= cost.(D)) == [7;;]
    @test_throws BoundsError cost.(Diagonal([1, 2]))
    @test_throws ArgumentError Diagonal([2, 2]) .= cost.(D)
end

@testset "known structural zeros need no zero of the input type" begin
    D = Diagonal(Any[-1, 2])
    @test abs.(D) == Diagonal([1, 2])
    @test abs.(D) isa Diagonal{Int}
    M = Diagonal(Union{Missing,Int}[missing, missing])
    @test isequal(abs.(M), abs.(Matrix(M)))
end

@testset "diagonal vector broadcast determines the numeric element type" begin
    for v in (Real[1, 2.0], Real[1, 2], Real[1.0, 2.0], Real[])
        D = Diagonal(v)
        @test typeof(2 .* D) === typeof(Diagonal(2 .* v))
        @test typeof(D .+ D) === typeof(Diagonal(v .+ v))
        @test (2 .* D).diag == 2 .* v
        @test (D .+ D).diag == v .+ v
    end
end

@testset "a narrowed diagonal must still represent the unstored zero" begin
    D = Diagonal(Union{Missing,Int}[1, missing])
    for result in (2 .* D, D .+ D)
        @test typeof(result) === typeof(D)
        @test isequal(result, [2 0; 0 missing])
    end
    M = Diagonal(Union{Missing,Int}[missing, missing])
    @test isequal(2 .* M, 2 .* Matrix(M))
end

@testset "array division includes the rounding mode" begin
    D = Diagonal([1, 2])
    A = [1 2; 3 4]
    for (op, mode) in ((div, RoundUp), (rem, RoundDown), (div, RoundNearest))
        result = op.(D, A, mode)
        @test result isa Diagonal{Int}
        @test result == op.(Matrix(D), A, mode)
    end
    @test_throws DivideError div.(D, [1 0; 3 4], RoundUp)
end

struct BroadcastRef{T} <: Ref{T}
    value::T
end
Base.getindex(r::BroadcastRef) = r.value

@testset "the contents of a scalar container need not be numbers" begin
    D = Diagonal([1, 2])
    f(x, t) = x * t[1]
    for t in (Ref((3, 4)), ((3, 4),), Ref([3, 4]), BroadcastRef((3, 4)))
        @test f.(D, t) isa Diagonal{Int}
        @test f.(D, t) == f.(Matrix(D), t)
    end
    @test isequal(f.(D, Ref((Inf, 0))), f.(Matrix(D), Ref((Inf, 0))))
end

@testset "a reflected result must reproduce both halves and its diagonal" begin
    for uplo in (:U, :L)
        H = Hermitian(Complex{Int}[1 2im; -2im 3], uplo)
        S = Symmetric([1 2; 2 3], uplo)
        @test H .* S isa typeof(H)
        @test H .* S == Matrix(H) .* Matrix(S)
        @test H .^ 2 isa typeof(H)
        @test H .^ 2 == Matrix(H) .^ 2
        @test identity.(H) isa Matrix
        block(x) = [x 0; 0 1]
        @test block.(S) isa Symmetric
        @test block.(S) == block.(Matrix(S))
        h = Hermitian(ComplexF64[Inf;;], uplo)
        @test isequal(h .^ 2, Matrix(h) .^ 2)
        dest = Hermitian(ComplexF64[42;;], uplo)
        @test_throws ArgumentError dest .= h .^ 2
        @test dest[1,1] == 42
    end
    H = Hermitian(Complex{Int8}[1 1-128im; 4 5])
    dest = Hermitian(zeros(ComplexF64, 2, 2))
    @test_throws ArgumentError dest .= H
    @test iszero(dest)
end

using SparseArrays

@testset "diagonal broadcast retains vector storage across matrix operands" begin
    D = Diagonal(sparse([1, 0, 2]))
    A = [1 2 3; 4 5 6; 7 8 9]
    @test typeof(D .* A) === typeof(D)
    @test typeof(A .* D) === typeof(D)
    for B in (A, A[:, 1:1], A[1:1, :], A[1:1, 1:1])
        @test D .* B == Matrix(D) .* B
        @test B .* D == B .* Matrix(D)
    end
    @test isone.(Diagonal([1, 2])).diag isa BitVector
end

@testset "opposite triangles use the original Boolean matrix storage" begin
    A = Bool[1 1; 0 1]
    L, U = LowerTriangular(A), UpperTriangular(A)
    for f in (&, |, !=)
        @test f.(L, U) isa Matrix{Bool}
        @test f.(L, U) == f.(Matrix(L), Matrix(U))
    end
    @test (L .== U) isa BitMatrix
end

@testset "only omitted positions must be zero" begin
    D = Diagonal([1., 2.])
    A = [NaN 2.; 3. 4.]
    for op in (*, /)
        @test op.(D, A) isa Diagonal
        @test isequal(op.(D, A), op.(Matrix(D), A))
        B = transpose(reverse(A, dims=1))
        @test op.(D, B) isa Matrix
        @test isequal(op.(D, B), op.(Matrix(D), B))
    end
    @test (D .+ 2 .* Matrix(D)) isa Diagonal
    @test D .+ 2 .* ones(2,2) == Matrix(D) .+ 2
    @test (D .+ 1) .* ones(2,2) == Matrix(D) .+ 1
end

@testset "map keeps a packed Boolean diagonal" begin
    D = Diagonal(ones(Int, 8192))
    result = map(isempty, D)
    @test result.diag isa BitVector
    @test sizeof(result.diag) == 1024
    @test !any(result.diag)
    @test map(Bool, Diagonal(Int[])).diag isa BitVector
end

@testset "map preserves a diagonal when a later value widens its element type" begin
    D = Diagonal([1, 2, missing])
    result = map(identity, D)
    @test typeof(result) === typeof(D)
    @test isequal(result, D)
    @test result[1, 3] == 0
end

@testset "abstract numeric unions have a structural zero after map widens" begin
    f(x) = x == 1 ? missing : x == 2 ? 2.0 : x
    D = Diagonal([1, 2, 3])
    M = map(f, D)
    @test M isa Diagonal{Union{Missing,Real}}
    @test isequal(M, map(f, Matrix(D)))
    @test typeof(map(identity, M)) === typeof(M)
    @test map(ismissing, M).diag isa BitVector
end

@testset "an entirely missing mapped band still leaves numeric zeros" begin
    for T in (Int, Float64)
        d = Union{Missing,T}[missing, missing]
        D = Diagonal(d)
        M = map(identity, D)
        @test typeof(M) === typeof(D)
        @test isequal(M, Matrix(D))
        @test map(identity, Diagonal(d[1:1])) isa Diagonal{Missing}
        @test map(identity, Diagonal(Union{Missing,T}[1,2])) isa Diagonal{T}
    end
end

@testset "multi-input map checks shape before choosing storage" begin
    A = [1 2 3; 4 5 6; 7 8 9]
    for X in (Diagonal(A), SymTridiagonal([1,5,9], [2,6]), Tridiagonal(A),
              UpperTriangular(A), UnitLowerTriangular(A), UpperHessenberg(A))
        Y = @inferred map(*, X, X)
        @test Y == Matrix(X) .* Matrix(X)
        @test mapreduce(*, +, X, X) == sum(Y)
        @test_throws DimensionMismatch map(*, X, Diagonal([2]))
    end
end

@testset "inferred type of a broadcast with complex Hermitian matrices" begin
    for T in (ComplexF64, ComplexF32, ComplexF16, Complex{Int}, Complex{BigFloat}), u in (:U, :L)
        H = Hermitian(T[1 2+3im; 4+5im 6], u)
        J = Hermitian(ComplexF64[7 8-2im; 9+1im 3], u == :U ? :L : :U)
        A, B = Matrix(H), Matrix(J)
        for f in (+, -)
            @test (@inferred broadcast(f, H, J))::Hermitian == f.(A, B)
            @test (@inferred broadcast(f, H, 2))::Hermitian == f.(A, 2)
            @test (@inferred broadcast(f, 2.5, H))::Hermitian == f.(2.5, A)
            @test (@inferred broadcast(f, H, Diagonal([1, 2])))::Hermitian == f.(A, [1 0; 0 2])
        end
        for f in (+, -, conj, real, abs, abs2, exp, sin, cos, round, trunc, big)
            @test (@inferred broadcast(f, H))::Hermitian == f.(A)
        end
        @test (@inferred broadcast(*, 2, H))::Hermitian == 2 .* A
    end
    # The values decide these
    H = Hermitian(ComplexF64[1 2.5im; 0 1])
    @test floor.(H)::Matrix == floor.(Matrix(H))
    @test isequal(Inf .* H, Inf .* Matrix(H))
end

@testset "integer Hermitian maps respect conjugation at a fixed width" begin
    A = Hermitian(Complex{Int8}[1 1-128im; 3 4], :U)
    B = Hermitian(Complex{Int8}[3 4; 2+3im 1], :L)
    for f in (+, -, *)
        R = @inferred map(f, A, B)
        @test R isa typeof(A)
        @test R == map(f, Matrix(A), Matrix(B))
    end
    @test mapreduce(*, +, A, B) == mapreduce(*, +, Matrix(A), Matrix(B))
end

@testset "integer Hermitian powers and products have one inferred type" begin
    A = Hermitian(Complex{Int8}[1 1-128im; 3 4], :U)
    for S in (Symmetric(Int8[1 -128; 0 127], :L), Hermitian(Int8[1 -128; 0 127], :U), Symmetric([true true; false false]),
              Diagonal(Int8[-128, 127]))
        for (X, Y) in ((A, S), (S, A))
            R = @inferred broadcast(*, X, Y)
            @test R isa typeof(A)
            @test R == Matrix(X) .* Matrix(Y)
        end
    end
    for f in (H -> H .^ 1, H -> H .^ 2, H -> H .^ 3)
        R = @inferred f(A)
        @test R isa typeof(A)
        @test R == f(Matrix(A))
    end
    # The width changes after the conjugation, so the values decide these
    for S in (Symmetric([2 2; 2 2]), Hermitian(Complex{Int}[2 2; 2 2]))
        @test A .* S == Matrix(A) .* Matrix(S)
    end
end

@testset "diagonal predicate masks" begin
    D = Diagonal(Real[1, 0, 2.5])
    for f in (!iszero, iszero, in([0,1]))
        @test findall(f, D) == findall(f, Matrix(D))
    end
    @test findall(Diagonal(BitVector([1,0,1]))) == [CartesianIndex(1,1), CartesianIndex(3,3)]
    @test isempty(findall(Diagonal(Bool[])))
end

# With "or" as the sum there is no difference, so `isfinite` doesn't answer
struct OrAnd <: Number
    value::Bool
end
Base.zero(::Type{OrAnd}) = OrAnd(false)
Base.iszero(x::OrAnd) = !x.value
Base.:+(x::OrAnd, y::OrAnd) = OrAnd(x.value | y.value)
Base.:*(x::OrAnd, y::OrAnd) = OrAnd(x.value & y.value)
@testset "products with numbers that have no subtraction" begin
    M = OrAnd.([true true; false true])
    for S in (Diagonal(M), UpperTriangular(M), Bidiagonal(M, :U), Tridiagonal(M))
        for (R, D) in ((S .* M, Matrix(S) .* M), (M .* S, M .* Matrix(S)))
            @test typeof(R) === typeof(S)
            @test Matrix(R) == D
        end
    end
    # numbers of Base that an abstract element type hides are still asked
    @test Diagonal(Real[1, 2]) .* [1 2; 3 4] isa Diagonal
    @test Diagonal(Real[1, 2]) .* Real[1 2; 3 4] == [1 0; 0 8]
    @test isequal(Diagonal(Real[1, 2]) .* Real[1 Inf; 3 4], [1 NaN; 0 8])
end

@testset "map with a dense operand collects a plain matrix" begin
    D = Diagonal([1,2,missing])
    B = [1 2 3; 4 5 6; 7 8 9]
    for (X,Y) in ((D,B), (B,D), (Diagonal(Int[]), zeros(Int,0,0)))
        for f in (*, isequal)
            expected = map(f, Matrix(X), Matrix(Y))
            result = map(f, X, Y)
            @test typeof(result) === typeof(expected)
            @test isequal(result, expected)
        end
    end
    @test (@inferred map(*, Diagonal(B), B)) == Matrix(Diagonal(B)) .* B
    @test_throws DimensionMismatch map(*, D, ones(Int, 2, 2))
    seen = Int[]
    R = map((x,y) -> (push!(seen, y); x), D, B)
    @test isequal(R, Matrix(D))
    @test seen == vec(B)
end

end

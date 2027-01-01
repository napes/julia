# This file is a part of Julia. License is MIT: https://julialang.org/license

module TestLDLT

isdefined(Main, :pruned_old_LA) || @eval Main include("prune_old_LA.jl")

using Test, LinearAlgebra, Random

Random.seed!(123)

@testset "Factorization conversions of LDLT" begin
    S = SymTridiagonal(randn(5), randn(4))
    F = ldlt(S)
    @test Factorization{eltype(S)}(F) === F
    @test Array(Factorization{complex(eltype(S))}(F)) ≈ Array(ldlt(complex(S)))
    @test eltype(Factorization{complex(eltype(S))}) == complex(eltype(S))
end

@testset "eltype conversions of LDLT" begin
    S = SymTridiagonal(randn(5), randn(4))
    F = ldlt(S)
    Fc = LDLt{ComplexF32}(F.data)
    @test Fc isa LDLt{ComplexF32}
    @test Array(Fc) ≈ ComplexF32.(Array(S))
end

@testset "Accessing fields of LDLT" begin
    S = SymTridiagonal(randn(5), randn(4))
    F = ldlt(S)
    @test getproperty(F, :L) == transpose(getproperty(F, :Lt))
    @test getproperty(F, :d) == diag(getproperty(F, :D), 0)
end

@testset "solves that need pivoting" begin
    for T in (Float32, Float64, ComplexF64)
        for (d, e) in (([1e-20, 1], [1]), ([0, 1], [1]), ([0, 0, 0, 0], [1, 2, 3]), ([0.1, 0.01, 0.1, 1], [0.1, 1, 1]))
            S = SymTridiagonal(T.(d), T.(e))
            A, b = Matrix(S), T.(1:length(d))
            x = lu(A) \ b
            @test S \ b ≈ x
            @test factorize(S) \ b ≈ x
            @test ldiv!(S, copy(b)) ≈ x
            @test transpose(b) / S ≈ transpose(x)
            @test inv(S) ≈ inv(A)
            @test all(logabsdet(S) .≈ logabsdet(A))
            T <: Real && @test hessenberg(Hermitian(A)) \ b ≈ x
            @test ldiv!(S, copy(b); shift = 3) ≈ (A + 3I) \ b
        end
        S = SymTridiagonal(T[0, 1], T[0])
        @test_throws SingularException S \ T[1, 2]
        @test logabsdet(S)[1] == -Inf
    end
    # exact numbers only need another pivot if one is zero
    S = SymTridiagonal([0//1, 1//1], [1//1])
    @test S \ [1, 2] == [1, 1]
    # without a growing pivot it stays an LDLt factorization
    S = SymTridiagonal([4.0, 5.0, 6.0], [1.0, 2.0])
    @test factorize(S) isa LinearAlgebra.LDLt
    @test S \ [1, 2, 3] == ldlt(S) \ [1, 2, 3]
end

@testset "REPL printing of LDLT" begin
    S = SymTridiagonal(randn(5), randn(4))
    F = ldlt(S)
    ldltstring = sprint((t, s) -> show(t, "text/plain", s), F)
    lstring = sprint((t, s) -> show(t, "text/plain", s), F.L)
    dstring = sprint((t, s) -> show(t, "text/plain", s), F.D)
    @test ldltstring == "$(summary(F))\nL factor:\n$lstring\nD factor:\n$dstring"
end

end # module TestLDLT

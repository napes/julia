# This file is a part of Julia. License is MIT: https://julialang.org/license

module TestPinv

isdefined(Main, :pruned_old_LA) || @eval Main include("prune_old_LA.jl")

using Test, LinearAlgebra, Random

Random.seed!(12345)

function hilb(T::Type, n::Integer)
    a = Matrix{T}(undef, n, n)
    for i=1:n
        for j=1:n
            a[j,i]=one(T)/(i+j-one(T))
        end
    end
    return a
end
hilb(n::Integer) = hilb(Float64,n)

function hilb(T::Type, m::Integer, n::Integer)
    a = Matrix{T}(undef, m, n)
    for i=1:n
        for j=1:m
            a[j,i]=one(T)/(i+j-one(T))
        end
    end
    return a
end
hilb(m::Integer, n::Integer) = hilb(Float64,m,n)

function onediag(T::Type, m::Integer, n::Integer)
    a=zeros(T,m,n)
    for i=1:min(n,m)
        a[i,i]=one(T)/(float(i)^5)
    end
    a[1,1] = 0
    a[min(m,n),min(m,n)] = 0
    return a
end
onediag(m::Integer, n::Integer) = onediag(Float64, m::Integer, n::Integer)

function onediag_sparse(T::Type, n::Integer)
    a=zeros(T,n)
    for i=1:n
        a[i]=one(T)/(float(i)^5)
    end
    a[1] = 0
    a[n] = 0
    return Diagonal(a)
end
onediag_sparse(n::Integer) = onediag_sparse(Float64, n::Integer)

function tridiag(T::Type, m::Integer, n::Integer)
    a=zeros(T,m,n)
    for i=1:min(n,m)
        a[i,i]=one(T)/(float(i)^5)
    end
    for i=1:min(n,m)-1
        a[i+1,i]=2*one(T)/(float(i)^5)
        a[1,i+1]=2*one(T)/(float(i)^5)
    end
    return a
end
tridiag(m::Integer, n::Integer) = tridiag(Float64, m::Integer, n::Integer)

function test_pinv(a,tol1,tol2)
    m,n = size(a)

    apinv = @inferred pinv(a)
    @test size(apinv) == (n,m)
    @test norm(a*apinv*a-a)/norm(a) ≈ 0 atol=tol1
    @test norm(apinv*a*apinv-apinv)/norm(apinv) ≈ 0 atol=tol1
    b = a*randn(n)
    x = apinv*b
    @test norm(a*x-b)/norm(b) ≈ 0 atol=tol1

    apinv = @inferred pinv(a,sqrt(eps(real(one(eltype(a))))))
    @test size(apinv) == (n,m)
    @test norm(a*apinv*a-a)/norm(a) ≈ 0 atol=tol2
    @test norm(apinv*a*apinv-apinv)/norm(apinv) ≈ 0 atol=tol2
    b = a*randn(n)
    x = apinv*b
    @test norm(a*x-b)/norm(b) ≈ 0 atol=tol2
end

@testset for eltya in (Float32, Float64, ComplexF32, ComplexF64)
    @testset for (m, n) in [(1000, 100), (100, 100), (100, 1000)]
        default_tol = (real(one(eltya))) * max(m,n) * 10
        tol1 = 1e-2
        tol2 = 1e-5
        if real(eltya) == Float32
            tol1 = 1e0
            tol2 = 1e-2
        end
        @testset "dense/ill-conditioned matrix" begin
            a = hilb(eltya, m, n)
            test_pinv(a, tol1, tol2)
        end
        @testset "dense/diagonal matrix" begin
            a = onediag(eltya, m, n)
            test_pinv(a, default_tol, default_tol)
        end
        @testset "dense/tri-diagonal matrix" begin
            a = tridiag(eltya, m, n)
            test_pinv(a, default_tol, tol2)
        end
        @testset "Diagonal matrix" begin
            a = onediag_sparse(eltya, m)
            test_pinv(a, default_tol, default_tol)
        end
        @testset "Vector" begin
            a = rand(eltya, m)
            apinv = @inferred pinv(a)
            @test pinv(hcat(a)) ≈ apinv
            @test isa(apinv, eltya <: Complex ? Adjoint{eltya} : Transpose{eltya})
        end
        @testset "Adjoint/Transpose vector" begin
            a = rand(eltya, m)'
            apinv = @inferred pinv(a)
            @test pinv(vcat(a)) ≈ apinv
            @test apinv isa Vector{eltya}
        end
    end

    @testset "zero valued numbers/vectors/matrices" begin
        a = pinv(zero(eltya))
        @test a ≈ 0.0

        a = pinv([zero(eltya); zero(eltya)])
        @test a[1] ≈ 0.0
        @test a[2] ≈ 0.0

        a = pinv([zero(eltya); zero(eltya)]')
        @test a[1] ≈ 0.0
        @test a[2] ≈ 0.0

        a = pinv(Diagonal([zero(eltya); zero(eltya)]))
        @test a.diag[1] ≈ 0.0
        @test a.diag[2] ≈ 0.0
    end

    @testset "hermitian matrices" begin
        Q = ones(2,2)
        C = pinv(Hermitian(Q))/0.25
        @test C ≈ ones(2,2)
    end

    @testset "non-square diagonal matrices" begin
        A = eltya[1 0 ; 0 1 ; 0 0]
        B = pinv(A)
        @test A*B*A ≈ A
        @test B*A*B ≈ B

        A = eltya[1 0 0 ; 0 1 0]
        B = pinv(A)
        @test A*B*A ≈ A
        @test B*A*B ≈ B
    end

    if eltya <: LinearAlgebra.BlasReal
        @testset "sub-normal numbers/vectors/matrices" begin
            a = pinv(floatmin(eltya)/100)
            @test a ≈ 0.0
            # Complex subnormal
            a = pinv(floatmin(eltya)/100*(1+1im))
            @test a ≈ 0.0

            a = pinv([floatmin(eltya); floatmin(eltya)]/100)
            @test a[1] ≈ 0.0
            @test a[2] ≈ 0.0
            # Complex subnormal
            a = pinv([floatmin(eltya); floatmin(eltya)]/100*(1+1im))
            @test a[1] ≈ 0.0
            @test a[2] ≈ 0.0
            a = pinv(Diagonal([floatmin(eltya); floatmin(eltya)]/100))
            @test a.diag[1] ≈ 0.0
            @test a.diag[2] ≈ 0.0
            # Complex subnormal
            a = pinv(Diagonal([floatmin(eltya); floatmin(eltya)]/100*(1+1im)))
            @test a.diag[1] ≈ 0.0
            @test a.diag[2] ≈ 0.0
        end
    end
end

@testset "integer vector pseudoinverses" begin
    for v in (UInt8[20], Int8[20, 10], Complex{UInt8}[10+20im], Int[typemax(Int)])
        @test pinv(v) * v ≈ 1
        @test (100 / v) * v ≈ 100
        @test iszero(pinv(v, 1))
    end
    @test isempty(pinv(UInt8[]))
    @test iszero(1 / UInt8[0])
    @test (100f0 / UInt8[20])[1] === 5f0
    @test (Float16(1) / Int16[400])[1] === Float16(1 / 400)
end

@testset "pinv and nullspace of singular symmetric matrices" begin
    for A in ([1 1 0; 1 2 1; 0 1 1], [1 -1 0; -1 2 -1; 0 -1 1], [0 -3 0; -3 1 -1; 0 -1 0]), T in (Float32, Float64, ComplexF64)
        M = T.(A)
        for S in (Symmetric(real(M)), Symmetric(real(M), :L), Hermitian(M), Hermitian(M, :L))
            @test pinv(S) ≈ pinv(M)
            N = nullspace(S)
            @test size(N) == (3, 1)
            @test norm(M * N) < 100eps(real(T))
            F = svd(S)
            @test rank(F) == rank(S) == 2
            @test issorted(F.S; rev=true)
            @test Matrix(F) ≈ M
            @test F \ T[1, 2, 3] ≈ pinv(M) * T[1, 2, 3]
        end
    end
    for n in 2:6, r in 1:n-1, _ in 1:20
        B = randn(n, r); M = B * B'
        @test size(nullspace(Symmetric(M)), 2) == n - r
        @test pinv(Symmetric(M)) ≈ pinv(M) rtol = 1e-6 * cond(B)^2
    end
    # The small singular values of a graded matrix are no zeros, and keep their digits.
    for d in (Float32[1, 1e-11, 1e-7], Float32[1, -1e-9, 1e-7], Float32[1, -1e-11, -1e-7], [1, 1e-9, 1e-16], [1, -1e-8, 1e-16])
        S = Symmetric(Matrix(SymTridiagonal(d, sqrt.(abs.(d[1:2] .* d[2:3])) ./ 10)))
        @test prod(big.(svd(S).S)) ≈ abs(det(big.(Matrix(S)))) rtol = 20eps(eltype(d))
    end
end

# A package's type that knows the integers of fixed size, but not `BigInt`
struct OwnTolerance <: Real
    x::Float64
end
Base.promote_rule(::Type{OwnTolerance}, ::Type{<:Union{Base.BitInteger,Base.IEEEFloat}}) = OwnTolerance
Base.convert(::Type{OwnTolerance}, x::Union{Base.BitInteger,Base.IEEEFloat}) = OwnTolerance(Float64(x))
Base.:*(a::OwnTolerance, b::OwnTolerance) = OwnTolerance(a.x * b.x)
Base.:<(a::OwnTolerance, b::OwnTolerance) = a.x < b.x
Base.isless(a::OwnTolerance, b::OwnTolerance) = isless(a.x, b.x)
Base.zero(::Type{OwnTolerance}) = OwnTolerance(0.0)
Base.iszero(a::OwnTolerance) = iszero(a.x)

@testset "pinv of integers with a tolerance of any type (crutcher/verne#4002)" begin
    want = [1/2, 1/3]
    for T in (Int8, UInt8, Int, UInt, Int128, UInt128), tol in (-7//2, Int16(-7), Int8(-1), 0, 0x00, 1//3, 0.1, big(0))
        @test pinv(Diagonal(T[2, 3]), tol) == Diagonal(want)
        @test pinv(Matrix(Diagonal(T[2, 3])); rtol=tol) == Diagonal(want)
    end
    for T in (Int8, Int32, Int64, Int128), tol in (0, 1//4, 0.25, Float16(0.25))
        @test pinv(Diagonal([typemin(T)]), tol)[1] == inv(typemin(T))
        @test pinv(Diagonal(T[typemin(T), 3]), tol)[2, 2] == (iszero(tol) ? 1/3 : 0)
    end
    for T in (Int8, UInt8, Int32, Int, UInt, Int128, UInt128), x in (-7.0, 0.0, 2.5)
        D = Diagonal(T[2, 3])
        @test pinv(D, OwnTolerance(x)) == pinv(D, x)
        @test pinv(Matrix(D); rtol=OwnTolerance(x)) == pinv(Matrix(D); rtol=x)
        @test pinv(Matrix(D); atol=OwnTolerance(x)) == pinv(Matrix(D); atol=x)
        T <: Signed && @test pinv(Diagonal(T[typemin(T), 3]), OwnTolerance(x)) == pinv(Diagonal(T[typemin(T), 3]), x)
    end
end

end # module TestPinv

# This file is a part of Julia. License is MIT: https://julialang.org/license

module TestUpdateLocation
using Test

struct OnRead{T,F}
    data::T
    hook::F
end
Base.getindex(x::OnRead, i) = (x.hook(); x.data[i])
Base.setindex!(x::OnRead, value, i) = (x.data[i] = value)

# `v[i] += x` is `v[i] = v[i] + x`. A plain name is read again for the store, so the right-hand
# side can move it. Everything else in the location is evaluated once.
@testset "Updating assignments evaluate the calls in their location once" begin
    let v = [0, 0], i = 1
        result = (v[i] += (i = 2))
        @test (v, i, result) == ([0, 2], 2, 2)
        v, i = [0, 0], 1
        v[i] = v[i] + (i = 2)
        @test v == [0, 2]
    end
    let v = [0, 0], i = 1
        v[i + 0] += (i = 2)
        @test v == [2, 0]
    end
    let v = [3], old = v
        v[1] *= (v = [5]; 2)
        @test (old, v) == ([3], [6])
    end
    let a = Ref(3), old = a
        rebind() = (a = Ref(5); 2)
        a.x -= rebind()
        @test (old[], a[]) == (3, 1)
    end
    let a = (b = [3, 4],), old = a, i = 1
        a.b[i] += (a = (b = [5, 6],); i = 2)
        @test (old.b, a.b) == ([3, 5], [5, 6])
    end
    let v = [1 2; 3 4], i = 1, j = 2
        v[i, j] += (i = 2; j = 1; 10)
        @test v == [1 2; 12 4]
    end
    let v = [1 2; 3 4], i = 1
        v[i, (i = 2; i)] += 10
        @test v == [1 2; 3 14]
    end
    let v = [1 2; 3 4], old = v, inds = (1,)
        v[inds..., 2] += (v = zeros(Int, 2, 2); inds = (2,); 10)
        @test old == [1 2; 3 4]
        @test v == [0 12; 0 0]
    end
    let v = [1 2; 3 4], old = v, inds = (1,)
        v[inds..., (() -> end)()] += (v = zeros(Int, 2, 2); inds = (2,); 10)
        @test old == [1 12; 3 4]
        @test iszero(v)
    end
    let v = [1, 2, 3], old = v
        v[begin + end - 2]::Int += (v = [4]; 10)
        @test (old, v) == ([1, 12, 3], [4])
    end
    let i = 1
        x = OnRead([1, 2], () -> (i = 2))
        x[i] += 10
        @test (x.data, i) == ([1, 11], 2)
    end
    let i = 1
        # dotview calls getindex, which changes i before the broadcast read.
        x = OnRead([[1], [2]], () -> (i = 2))
        x[i] .+= 10
        @test (x.data, i) == ([[12], [2]], 2)
    end
    let v = [1, 2], I = [1]
        v[I...] += (I[1] = 2)
        @test v == [3, 2]
    end
    let v = [[1], [2]], I = Iterators.Stateful((1,))
        v[I...] .+= 10
        @test v == [[11], [2]]
    end
    let v = [1 2; 3 4], I = [1]
        # As in getindex(v, I..., f()), evaluate f() before expanding I.
        v[I..., (I[1] = 2; 1)] += 10
        @test v == [1 2; 13 4]
    end
    let v = [0, 0], n = 0
        index() = (n += 1)
        v[index()] += 5
        v[index()]::Int += 6
        @test (v, n) == ([5, 6], 2)
    end
end

@testset "Updates of a field with a computed name" begin
    for flisp in (false, true)
        run(code) = withenv(() -> success(pipeline(`$(Base.julia_cmd()) --startup-file=no -e $code`; stderr)),
                            "JULIA_USE_FLISP_LOWERING" => flisp ? "1" : "0")
        @test run(raw"""
            mutable struct Box; a; end
            function f()
                w, v, n = Box(1), :a, 0
                name() = (n += 1; :a)
                w.:($v) += 1
                w.:($(name())) += 1
                w.a == 3 && n == 1 || error("+=")
                w.:($v)::Int = 7
                w.:($(name()))::Int = w.a + 1
                w.a == 8 && n == 2 || error("typed")
                w.:($v)::Int += 1
                w.:($(name()))::Int += 1
                w.a == 10 && n == 3 || error("typed +=")
                w.a = [1, 2]
                w.:($v) .+= 1
                w.:($(name())) .+= 1
                w.a == [3, 4] && n == 4 || error(".+=")
                a = [0, 0]; i = 1
                a[i] += (i = 2)
                a == [0, 2] || error("index")
                i = 1
                a[i]::Int = (i = 2; 3)
                a == [0, 3] || error("typed index")
            end
            f()
            """)
    end
end
end

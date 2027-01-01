# This file is a part of Julia. License is MIT: https://julialang.org/license

module UnassignedGlobal
    using Test

    # Lowering the writer reserves c, but has not stored a value.
    write_c() = (global c; c = 1)
    read_c() = c
    @test_throws UndefVarError read_c()
    w = Base.get_world_counter()
    const c = 2
    @test read_c() === 2
    @test_throws "invalid assignment to constant" write_c()

    # Old code keeps its original mutable slot.
    @test_throws UndefVarError Base.invoke_in_world(w, read_c)
    @test Base.invoke_in_world(w, write_c) === 1
    @test Base.invoke_in_world(w, read_c) === 1
    @test read_c() === 2

    # An actual store or an explicit type, even Any, prevents replacement.
    write_x() = (global x = nothing)
    write_x()
    global y::Any
    write_y() = (global y = 1)
    write_z() = (global z = 1)
    global z::Any
    for name in (:x, :y, :z)
        @test_throws "already declared global" Core.eval(@__MODULE__, :(const $name = 2))
    end
    @test x === nothing

    # Assignment still blocks named imports before the first store.
    module Source
        const a = 3
    end
    write_a() = (global a = 1)
    @test_warn "conflicts with an existing identifier" Core.eval(@__MODULE__, :(import .Source: a))
    @test !isdefined(@__MODULE__, :a)
    write_a()
    @test a === 1
end

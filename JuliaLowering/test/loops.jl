@testset "while loops" begin

test_mod = Module()
Base.set_syntax_version(test_mod, JL_OLD_EDITION)

@test JuliaLowering.include_string(test_mod, """
let
    a = []
    i = 0
    while i < 5
        i = i + 1
        push!(a, i)
    end
    a
end
""") == [1,2,3,4,5]

@test JuliaLowering.include_string(test_mod, """
let
    a = []
    i = 0
    while i < 5
        i = i + 1
        if i == 3
            break
        end
        push!(a, i)
    end
    a
end
""") == [1,2]

@test JuliaLowering.include_string(test_mod, """
let
    a = []
    i = 0
    while i < 5
        i = i + 1
        if isodd(i)
            continue
        end
        push!(a, i)
    end
    a
end
""") == [2,4]

end

@testset "for loops" begin

test_mod = Module()
Base.set_syntax_version(test_mod, JL_OLD_EDITION)

# iteration
@test JuliaLowering.include_string(test_mod, """
let
    a = []
    for i = 1:3
        push!(a, i)
    end
    a
end
""") == [1,2,3]

@test JuliaLowering.include_string(test_mod, """
let
    a = []
    for i = 1:0
        push!(a, i)
    end
    a
end
""") == []

@test JuliaLowering.include_string(test_mod, """
let
    a = []
    for _ = 1:3
        push!(a, 1)
    end
    a
end
""") == [1, 1, 1]

# break
@test JuliaLowering.include_string(test_mod, """
let
    a = []
    for i = 1:6
        if i == 3
            break
        end
        push!(a, i)
    end
    a
end
""") == [1, 2]
# Break from inner nested loop
@test JuliaLowering.include_string(test_mod, """
let
    a = []
    for i in 1:2
       for j in 3:4
           push!(a, (i, j))
           j == 6 && break
       end
    end
    a
end
""") == [(1, 3), (1, 4), (2, 3), (2, 4)]

# continue
@test JuliaLowering.include_string(test_mod, """
let
    a = []
    for i = 1:6
        if isodd(i)
            continue
        end
        push!(a, i)
    end
    a
end
""") == [2, 4, 6]

# Loop variable scope
@test JuliaLowering.include_string(test_mod, """
let
    a = []
    for i = 1:3
        push!(a, i)
        i = 100
    end
    a
end
""") == [1,2,3]

@test JuliaLowering.include_string(test_mod, """
let
    i = 100
    for i = 1:3
    end
    i
end
""") == 100

@test JuliaLowering.include_string(test_mod, """
let
    i = 100
    for outer i = 1:2
        nothing
    end
    i
end
""") == 2

# Fancy for loop left hand side - unpacking and scoping
@test JuliaLowering.include_string(test_mod, """
let
    a = []
    i = 100
    j = 200
    for (i,j) in [('a', 'b'), (1,2)]
        push!(a, (i,j))
    end
    (a, i, j)
end
""") == ([('a', 'b'), (1,2)], 100, 200)

# `continue` in the bounds of type parameters and in the indices of assignments
@testset "continue in $ex" for (ex, results) in [
        "Vector{<:X}" => [Vector{<:Int}, Vector{<:Real}]
        "Vector{>:X}" => [Vector{>:Int}, Vector{>:Real}]
        "Vector{T} where T<:X" => [Vector{<:Int}, Vector{<:Real}]
        "Vector{T} where X<:T<:Any" => [Vector{>:Int}, Vector{>:Real}]
        "(struct S{T<:X} end; S.var.ub)" => [Int, Real]
        "(abstract type A{T<:X} end; A.var.ub)" => [Int, Real]
        "(d = Dict(); d[X] = 1; d)" => [Dict(Int=>1), Dict(Real=>1)]
        "(d = Dict(); (d[X], y) = (1, 2); d)" => [Dict(Int=>1), Dict(Real=>1)]
    ]
    @test jl_eval(Module(), """
    let a = []
        for x = Any[Int, nothing, Real]
            push!(a, $(replace(ex, "X" => "@something(x, continue)")))
        end
        a
    end
    """) == results
end

@test jl_eval(test_mod, """
let a = [0, 0]
    @label outer for i = Any[1, nothing, 2]
        a[@something(i, break outer a)] = 1
    end
end
""") == [1, 0]

# ... also if the whole loop is there
@test jl_eval(test_mod, """
let a = [0, 0, 0]
    a[map(x -> (for i = 1:3; i < x && continue; return i; end), 2:3)] = [4, 5]
    a
end
""") == [0, 4, 5]

end


@testset "multidimensional for loops" begin

test_mod = Module()
Base.set_syntax_version(test_mod, JL_OLD_EDITION)

@test JuliaLowering.include_string(test_mod, """
let
    a = []
    for i = 1:2, j = 3:4
        push!(a, (i,j))
    end
    a
end
""") == [(1,3), (1,4), (2,3), (2,4)]

@testset "break/continue" begin

@test JuliaLowering.include_string(test_mod, """
let
    a = []
    for i = 1:2, j = 3:4
        push!(a, (i,j))
        break
    end
    a
end
""") == [(1,3)]

@test JuliaLowering.include_string(test_mod, """
let
    a = []
    for i = 1:4, j = 3:4
        if isodd(i)
            continue
        end
        push!(a, (i,j))
    end
    a
end
""") == [(2,3), (2,4), (4,3), (4,4)]

@test JuliaLowering.include_string(test_mod, """
let
    a = []
    for i = 1:2, j = 1:4
        if isodd(j)
            continue
        end
        push!(a, (i,j))
    end
    a
end
""") == [(1,2), (1,4), (2,2), (2,4)]

# Labeled continue skips to next iteration of the named outer loop
@test JuliaLowering.include_string(test_mod, """
let
    a = []
    @label outer for i = 1:3
        for j = 1:3
            if j == 2
                continue outer
            end
            push!(a, (i,j))
        end
    end
    a
end
""") == [(1,1), (2,1), (3,1)]

# `continue` in the iterator or condition of an inner loop belongs to the outer loop
@testset "continue in inner loop head" for run in (jl_eval, fl_eval)
    @test run(test_mod, """
    let a = []
        for i = 1:3
            for j = (i == 2 ? continue : 1:2)
                push!(a, (i, j))
            end
        end
        a
    end
    """) == [(1, 1), (1, 2), (3, 1), (3, 2)]

    @test run(test_mod, """
    let a = []
        for i = 1:3
            for j = 1:2, k = (i == 2 ? continue : j:2)
                push!(a, (i, j, k))
            end
        end
        a
    end
    """) == [(1, 1, 1), (1, 1, 2), (1, 2, 2), (3, 1, 1), (3, 1, 2), (3, 2, 2)]

    @test run(test_mod, """
    let a = []
        for i = 1:3
            while (i == 2 && continue; true)
                push!(a, i)
                break
            end
        end
        a
    end
    """) == [1, 3]

    # but not in an anonymous `@label` block, neither around the inner loop nor in its head
    for code in ("""
        for i = 1:3
            @label begin
                while (i == 2 && continue; true)
                    break
                end
            end
        end
        """, """
        for i = 1:3
            for j = (@label begin; i == 2 && continue; 1:2; end)
            end
        end
        """)
        @test_throws "`continue` inside an anonymous `@label` block is not allowed" run(test_mod, code)
    end
end

# An unlabeled break exits an anonymous `@label` block
@test JuliaLowering.include_string(test_mod, """
@label begin
    break
    error("unreached")
end
""") === nothing

# ... but breaking through a named block is still an error
@test_throws LoweringError JuliaLowering.include_string(test_mod, """
@label named begin
    break
end
""")

# `break` in the iterator of a `for` loop exits that loop, but `continue` there
# belongs to a loop around it
@testset "break in for iterator" for run in (jl_eval, fl_eval)
    @test run(test_mod, """
    let a = []
        for x in Any[1:2, nothing, 5:6], y in @something(x, break)
            push!(a, y)
        end
        a
    end
    """) == [1, 2]

    @test run(test_mod, "for i in (true ? break : 1:1); error(); end") === nothing
    @test_throws "`continue`" run(test_mod, "for i in (true ? continue : 1:1); end")
end

# The first iterators of a comprehension or generator are evaluated outside of its
# functions, so `break` and `continue` there belong to the surrounding loop
@testset "break and continue in iterator of $ex" for (ex, results) in [
        "[y for y in X]" => [[1, 2], [3]]
        "Int[y for y in X]" => [[1, 2], [3]]
        "sum(y for y in X)" => [3, 3]
        "[y for y in X if y > 1]" => [[2], [3]]
        "Int[y for y in X if y > 1]" => [[2], [3]]
        "[y + z for z in 1:1, y in X]" => [[2 3], [4;;]]
        "Int[y + z for z in 1:1, y in X]" => [[2 3], [4;;]]
        "[z for y in X for z in 1:y]" => [[1, 1, 2], [1, 2, 3]]
        "[y for y in [z for z in X]]" => [[1, 2], [3]]
    ], run in (jl_eval, fl_eval)
    code(jump) = """
    let a = []
        for x in Any[1:2, nothing, 3:3]
            push!(a, $(replace(ex, "X" => "@something(x, $jump)")))
        end
        a
    end
    """
    @test run(test_mod, code("continue")) == results
    @test run(test_mod, code("break")) == results[1:1]
end

# ... unlike the rest of it
@testset "$jump in $ex" for ex in [
        "[X for y in 1:2]"
        "Int[X for y in 1:2]"
        "[y for y in 1:2 if X]"
        "[z for y in 1:2 for z in X]"
        "[[z for z in X] for y in 1:2]"
        "[0 for a[X] in 1:2]"
        "Int[0 for a[X] in 1:2]"
    ], jump in ("continue", "break")
    @test_throws "`$jump` outside of a `while` or `for` loop" jl_eval(test_mod, """
    let a = [0]
        for x in 1:2
            $(replace(ex, "X" => "@something(nothing, $jump)"))
        end
    end
    """)
end

# Values of labeled breaks are scope-resolved: variables (not just
# literals) work as break values, including from inside nested scopes
@test JuliaLowering.include_string(test_mod, """
@label begin
    let
        local t = 1
        break _ t
    end
    0
end
""") == 1

@test JuliaLowering.include_string(test_mod, """
@label myblock begin
    let v = 21
        break myblock 2v
    end
    0
end
""") == 42

# A closure in the value of a labeled break captures variables like any other
@test JuliaLowering.include_string(test_mod, """
let
    local x
    f = @label myblock begin
        break myblock (() -> x)
    end
    x = 1
    f()
end
""") == 1

@test JuliaLowering.include_string(test_mod, """
let a = []
    @label outer for i = 1:10
        x = i * 2
        i == 3 && break outer x
        push!(a, i)
    end
end
""") == 6

# All passes have to look into the value, and must not take the label for a variable
@testset "break value: $body" for (body, result) in [
        "(() -> @label l begin; break l (y = (T, x); y); end)()"                 => (Int, 3)
        "(() -> @label x begin; x > 3 && break x; break x x; end)()"             => 3
        "(g(::(@label S begin; break S Int; end), y::S) where {S} = y; g(1, x))" => 3
    ], run in (jl_eval, fl_eval)
    @test run(@newmod(), "f(x::T) where {T} = $body; f(3)") == result
end
# As above, but JuliaLowering needs the fix for issue #37690 to see that `y` needs a box
@test fl_eval(@newmod(), """
let
    g = @label l begin; break l (() -> y); end
    y = 5
    g()
end
""") == 5
# In a macro, the labels and the variables in the value are hygienic, and a label can be escaped
let mod = @newmod()
    fl_eval(mod, raw"""
    macro exit(l, val)
        :(break $(esc(l)) $(esc(val)))
    end
    macro loop(ex)
        :(@label l for i in 1:3
            i == 1 && continue l
            $(esc(ex))
            @exit(l, (y = i; y))
        end)
    end
    """)
    @test fl_eval(mod, """
    let y = 0
        @label l begin
            z = @loop(y += 1)
            z = @loop(break l (y, z))
        end
    end
    """) == (1, 2)
end
let mod = @newmod()
    fl_eval(mod, """
    macro skip_first()
        :(@label outer for i in 1:2
            i == 1 && continue outer
            break outer 5
        end)
    end
    """)
    @test fl_eval(mod, "@skip_first") == 5
end

# `break` in `while` condition
@test jl_eval(test_mod, """
let
    i = 0
    while (i += 1; i > 3 && break; true)
    end
    i
end
""") == 4

@test jl_eval(test_mod, """
let
    a = []
    for j = 1:2
        i = 0
        while (i += 1; i > 2 && break; true)
        end
        push!(a, i)
    end
    a
end
""") == [3, 3]

# `break` without a value gives `nothing`, also after a `break` with one
for run in (jl_eval, fl_eval)
    # In a `finally` block it keeps the value of the `break` that ran the block.
    @test run(test_mod, "@label l begin; try; break l 1; finally; break l; end; end") === 1
    @test run(test_mod, """
    let out = Any[], n = 0
        for i in 1:3
            v = while true
                n += 1
                n in (2, 4) && break
                try
                    break _ n
                finally
                    n == 1 && continue
                end
            end
            push!(out, v)
        end
        out
    end
    """) == [1, 3, nothing]
    # A `@goto` into the loop skips its start.
    @test run(test_mod, """
    let out = Any[], n = 0
        @label again
        n += 1
        n > 1 && @goto inside
        v = while true
            n == 1 && break _ 7
            @label inside
            break
        end
        push!(out, v)
        n < 3 && @goto again
        out
    end
    """) == [7, nothing, nothing]
    @test run(test_mod, """
    let out = Any[]
        for i in 1:3
            v = while true
                i == 1 && break _ 7
                break
            end
            push!(out, v)
        end
        out
    end
    """) == [7, nothing, nothing]
    @test run(test_mod, "@label l begin; try; break l 1; finally; nothing; end; end") === 1
end

end


@testset "Loop variable scope" begin

# Test that `i` is copied in the inner loop
@test JuliaLowering.include_string(test_mod, """
let
    a = []
    for i = 1:2, j = 3:4
        push!(a, (i,j))
        i = 100
    end
    a
end
""") == [(1,3), (1,4), (2,3), (2,4)]

@test JuliaLowering.include_string(test_mod, """
let
    i = 100
    j = 200
    for i = 1:2, j = 3:4
        nothing
    end
    (i,j)
end
""") == (100,200)

@test JuliaLowering.include_string(test_mod, """
let
    i = 100
    j = 200
    for outer i = 1:2, j = 3:4
        nothing
    end
    (i,j)
end
""") == (2,200)

@test JuliaLowering.include_string(test_mod, """
let
    i = 100
    j = 200
    for i = 1:2, outer j = 3:4
        nothing
    end
    (i,j)
end
""") == (100,4)

end

end

@testset "user labels with a hash" for run in (jl_eval, fl_eval)
    for name in ("x#y", "x#cont", "outer")
        @test_throws "plain `break` inside" run(@newmod(), """
            for i = 1:2
                @label var"$name" begin
                    break
                end
            end
        """)
        @test run(@newmod(), """
            @label var"$name" for i = 1:2
                break
            end
        """) === nothing
    end
end

########################################
# Simple destructuring
let
    (x,y) = as
end
#---------------------
1   TestMod.as
2   (call top.indexed_iterate %₁ 1)
3   (= slot₂/x (call core.getfield %₂ 1))
4   (= slot₁/ (call core.getfield %₂ 2))
5   (call top.indexed_iterate %₁ 2 slot₁/)
6   (= slot₃/y (call core.getfield %₅ 1))
7   (return %₁)

########################################
# Trivial slurping
let
    (xs...,) = as
end
#---------------------
1   TestMod.as
2   (= slot₁/xs (call top.rest %₁))
3   (return %₁)

########################################
# Slurping last arg
let
    (x, ys...) = as
end
#---------------------
1   TestMod.as
2   (call top.indexed_iterate %₁ 1)
3   (= slot₂/x (call core.getfield %₂ 1))
4   (= slot₁/ (call core.getfield %₂ 2))
5   (= slot₃/ys (call top.rest %₁ slot₁/))
6   (return %₁)

########################################
# Slurping, first arg
let
    (xs..., y, z) = as
end
#---------------------
1   TestMod.as
2   (call top.split_rest %₁ 2)
3   (= slot₂/xs (call core.getfield %₂ 1))
4   (call core.getfield %₂ 2)
5   (call top.indexed_iterate %₄ 1)
6   (= slot₃/y (call core.getfield %₅ 1))
7   (= slot₁/ (call core.getfield %₅ 2))
8   (call top.indexed_iterate %₄ 2 slot₁/)
9   (= slot₄/z (call core.getfield %₈ 1))
10  (return %₁)

########################################
# Slurping, middle arg
let
    (x, ys..., z) = as
end
#---------------------
1   TestMod.as
2   (call top.indexed_iterate %₁ 1)
3   (= slot₂/x (call core.getfield %₂ 1))
4   (= slot₁/ (call core.getfield %₂ 2))
5   (call top.split_rest %₁ 1 slot₁/)
6   (= slot₃/ys (call core.getfield %₅ 1))
7   (call core.getfield %₅ 2)
8   (call top.indexed_iterate %₇ 1)
9   (= slot₄/z (call core.getfield %₈ 1))
10  (return %₁)

########################################
# Error: Slurping multiple args
(xs..., ys...) = x
#---------------------
syntax: multiple `...` in destructuring assignment are ambiguous
@ :1
(xs..., ys...) = x
└────────────┘

########################################
# Recursive destructuring
let
    ((x,y), (z,w)) = as
end
#---------------------
1   TestMod.as
2   (call top.indexed_iterate %₁ 1)
3   (call core.getfield %₂ 1)
4   (= slot₁/ (call core.getfield %₂ 2))
5   (call top.indexed_iterate %₁ 2 slot₁/)
6   (call core.getfield %₅ 1)
7   (call top.indexed_iterate %₃ 1)
8   (= slot₅/x (call core.getfield %₇ 1))
9   (= slot₂/ (call core.getfield %₇ 2))
10  (call top.indexed_iterate %₃ 2 slot₂/)
11  (= slot₆/y (call core.getfield %₁₀ 1))
12  (call top.indexed_iterate %₆ 1)
13  (= slot₇/z (call core.getfield %₁₂ 1))
14  (= slot₃/ (call core.getfield %₁₂ 2))
15  (call top.indexed_iterate %₆ 2 slot₃/)
16  (= slot₄/w (call core.getfield %₁₅ 1))
17  (return %₁)

########################################
# Recursive destructuring with slurping
let
    ((x,ys...), z) = as
end
#---------------------
1   TestMod.as
2   (call top.indexed_iterate %₁ 1)
3   (call core.getfield %₂ 1)
4   (= slot₁/ (call core.getfield %₂ 2))
5   (call top.indexed_iterate %₁ 2 slot₁/)
6   (= slot₅/z (call core.getfield %₅ 1))
7   (call top.indexed_iterate %₃ 1)
8   (= slot₃/x (call core.getfield %₇ 1))
9   (= slot₂/ (call core.getfield %₇ 2))
10  (= slot₄/ys (call top.rest %₃ slot₂/))
11  (return %₁)

########################################
# Destructuring with simple tuple elimination
let
    (x, y) = (a, b)
end
#---------------------
1   TestMod.a
2   TestMod.b
3   (= slot₁/x %₁)
4   (= slot₂/y %₂)
5   (call core.tuple %₁ %₂)
6   (return %₅)

########################################
# Destructuring with tuple elimination where variables are repeated
let
    (x, y, z) = (y, a, x)
end
#---------------------
1   slot₂/y
2   TestMod.a
3   slot₁/x
4   (= slot₁/x %₁)
5   (= slot₂/y %₂)
6   (= slot₃/z %₃)
7   (call core.tuple %₁ %₂ %₃)
8   (return %₇)

########################################
# Destructuring with simple tuple elimination and rhs with side effects
let
    (x, y) = (f(), b)
end
#---------------------
1   TestMod.f
2   (call %₁)
3   TestMod.b
4   (= slot₁/x %₂)
5   (= slot₂/y %₃)
6   (call core.tuple %₂ %₃)
7   (return %₆)

########################################
# Destructuring with simple tuple elimination and lhs with side effects
let
    (x[10], y[20]) = (1,2)
end
#---------------------
1   TestMod.x
2   (call top.setindex! %₁ 1 10)
3   TestMod.y
4   (call top.setindex! %₃ 2 20)
5   (call core.tuple 1 2)
6   (return %₅)

########################################
# Destructuring materializes a trailing rhs splat
let
    (x, y) = (a, rhs...)
end
#---------------------
1   TestMod.a
2   TestMod.rhs
3   (call core._apply_iterate top.iterate core.tuple %₂)
4   (= slot₁/x %₁)
5   (call top.indexed_iterate %₃ 1)
6   (= slot₂/y (call core.getfield %₅ 1))
7   (call core.tuple %₁)
8   (call core._apply_iterate top.iterate core.tuple %₇ %₃)
9   (return %₈)

########################################
# Destructuring with non-trailing rhs `...` does not use tuple elimination
# (though we could do it for the `x = a` part here)
let
    (x, y, z) = (a, rhs..., b)
end
#---------------------
1   TestMod.a
2   (call core.tuple %₁)
3   TestMod.rhs
4   TestMod.b
5   (call core.tuple %₄)
6   (call core._apply_iterate top.iterate core.tuple %₂ %₃ %₅)
7   (call top.indexed_iterate %₆ 1)
8   (= slot₂/x (call core.getfield %₇ 1))
9   (= slot₁/ (call core.getfield %₇ 2))
10  slot₁/
11  (call top.indexed_iterate %₆ 2 %₁₀)
12  (= slot₃/y (call core.getfield %₁₁ 1))
13  (= slot₁/ (call core.getfield %₁₁ 2))
14  slot₁/
15  (call top.indexed_iterate %₆ 3 %₁₄)
16  (= slot₄/z (call core.getfield %₁₅ 1))
17  (return %₆)

########################################
# Destructuring with tuple elimination and final ... on lhs
let
    (x, ys...) = (a,b,c)
end
#---------------------
1   TestMod.a
2   TestMod.b
3   TestMod.c
4   (= slot₁/x %₁)
5   (call core.tuple %₂ %₃)
6   (= slot₂/ys %₅)
7   (call core.tuple %₁ %₂ %₃)
8   (return %₇)

########################################
# Destructuring with tuple elimination, slurping, and completely effect free right hand sides
let
    (x, ys...) = (1,2,3)
end
#---------------------
1   (= slot₁/x 1)
2   (call core.tuple 2 3)
3   (= slot₂/ys %₂)
4   (call core.tuple 1 2 3)
5   (return %₄)

########################################
# Destructuring with tuple elimination and non-final ... on lhs
let
    (x, ys..., z) = (a,b,c)
end
#---------------------
1   TestMod.a
2   TestMod.b
3   TestMod.c
4   (= slot₁/x %₁)
5   (call core.tuple %₂)
6   (= slot₂/ys %₅)
7   (= slot₃/z %₃)
8   (call core.tuple %₁ %₂ %₃)
9   (return %₈)

########################################
# Error: Destructuring with tuple elimination and too few RHS elements
(x,) = ()
#---------------------
syntax: more variables on left hand side than right hand in tuple assignment
@ :1
(x,) = ()
└───────┘

########################################
# Error: Destructuring with tuple elimination, slurping, and too few RHS elements
(x,y,ys...) = (1,)
#---------------------
syntax: more variables on left hand side than right hand in tuple assignment
@ :1
(x,y,ys...) = (1,)
└────────────────┘

########################################
# Destructuring with tuple elimination but not in value position never creates
# the tuple
let
    (x, ys...) = (a,b,c)
    nothing
end
#---------------------
1   TestMod.a
2   TestMod.b
3   TestMod.c
4   (= slot₁/x %₁)
5   (call core.tuple %₂ %₃)
6   (= slot₂/ys %₅)
7   TestMod.nothing
8   (return %₇)

########################################
# Property destructuring
let
    (; x, y) = rhs
end
#---------------------
1   TestMod.rhs
2   (= slot₁/x (call top.getproperty %₁ :x))
3   (= slot₂/y (call top.getproperty %₁ :y))
4   (return %₁)

########################################
# Property destructuring with colliding symbolic lhs/rhs
let
    local x
    (; x, y) = x
end
#---------------------
1   slot₁/x
2   (= slot₁/x (call top.getproperty %₁ :x))
3   (= slot₂/y (call top.getproperty %₁ :y))
4   (return %₁)

########################################
# Property destructuring with nontrivial rhs
let
    (; x, y) = f()
end
#---------------------
1   TestMod.f
2   (call %₁)
3   (= slot₁/x (call top.getproperty %₂ :x))
4   (= slot₂/y (call top.getproperty %₂ :y))
5   (return %₂)

########################################
# Property destructuring with type decl
let
    (; x::T) = rhs
end
#---------------------
1   TestMod.rhs
2   (call top.getproperty %₁ :x)
3   TestMod.T
4   (= slot₂/tmp %₂)
5   (call core.isa slot₂/tmp %₃)
6   (gotoifnot %₅ label₈)
7   (goto label₁₀)
8   (call top.convert %₃ slot₂/tmp)
9   (= slot₂/tmp (call core.typeassert %₈ %₃))
10  slot₂/tmp
11  (= slot₁/x %₁₀)
12  (return %₁)

########################################
# Error: Property destructuring with frankentuple
(x ; a, b) = rhs
#---------------------
syntax: property destructuring must use a single `;` before the property names, e.g. `(; a, b) = rhs`
@ :1
(x ; a, b) = rhs
# └─────┘

########################################
# Error: Property destructuring with values for properties
(; a=1, b) = rhs
#---------------------
syntax: expected identifier or `identifier::type`
@ :1
(; a=1, b) = rhs
#  └─┘

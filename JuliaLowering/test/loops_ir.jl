########################################
# Basic while loop
while f(a)
    body1
    body2
end
#---------------------
1   (= slot₁/ core.nothing)
2   TestMod.f
3   TestMod.a
4   (call %₂ %₃)
5   (gotoifnot %₄ label₉)
6   TestMod.body1
7   TestMod.body2
8   (goto label₂)
9   (= slot₁/ core.nothing)
10  (isdefined slot₁/)
11  (gotoifnot %₁₀ label₁₃)
12  (goto label₁₄)
13  (= slot₁/ core.nothing)
14  slot₁/
15  (= slot₁/ core.nothing)
16  (return %₁₄)

########################################
# While loop with short circuit condition
while a && b
    body
end
#---------------------
1   (= slot₁/ core.nothing)
2   TestMod.a
3   (gotoifnot %₂ label₈)
4   TestMod.b
5   (gotoifnot %₄ label₈)
6   TestMod.body
7   (goto label₂)
8   (= slot₁/ core.nothing)
9   (isdefined slot₁/)
10  (gotoifnot %₉ label₁₂)
11  (goto label₁₃)
12  (= slot₁/ core.nothing)
13  slot₁/
14  (= slot₁/ core.nothing)
15  (return %₁₃)

########################################
# While loop with break and continue
while cond
    body1
    break
    body2
    continue
    body3
end
#---------------------
1   (= slot₁/ core.nothing)
2   TestMod.cond
3   (gotoifnot %₂ label₁₀)
4   TestMod.body1
5   (goto label₁₁)
6   TestMod.body2
7   (goto label₉)
8   TestMod.body3
9   (goto label₂)
10  (= slot₁/ core.nothing)
11  (isdefined slot₁/)
12  (gotoifnot %₁₁ label₁₄)
13  (goto label₁₅)
14  (= slot₁/ core.nothing)
15  slot₁/
16  (= slot₁/ core.nothing)
17  (return %₁₅)

########################################
# Basic for loop
for x in xs
    body
end
#---------------------
1   (= slot₃/ core.nothing)
2   TestMod.xs
3   (= slot₁/ (call top.iterate %₂))
4   slot₁/
5   (call core.=== %₄ core.nothing)
6   (call top.not_int %₅)
7   (gotoifnot %₆ label₂₀)
8   slot₁/
9   (= slot₂/x (call core.getfield %₈ 1))
10  (call core.getfield %₈ 2)
11  TestMod.body
12  (= slot₁/ (call top.iterate %₂ %₁₀))
13  slot₁/
14  (call core.=== %₁₃ core.nothing)
15  (call top.not_int %₁₄)
16  (gotoifnot %₁₅ label₁₈)
17  (goto label₈)
18  (= slot₄/ core.nothing)
19  (goto label₂₁)
20  (= slot₄/ core.nothing)
21  slot₄/
22  (= slot₃/ %₂₁)
23  (isdefined slot₃/)
24  (gotoifnot %₂₃ label₂₆)
25  (goto label₂₇)
26  (= slot₃/ core.nothing)
27  slot₃/
28  (= slot₃/ core.nothing)
29  (return %₂₇)

########################################
# Syntax sugar for nested for loop
for x in xs, y in ys
    x = 10 # Copy of x; does not overwrite x iteration var
end
#---------------------
1   (= slot₆/ core.nothing)
2   TestMod.xs
3   (= slot₁/ (call top.iterate %₂))
4   slot₁/
5   (call core.=== %₄ core.nothing)
6   (call top.not_int %₅)
7   (gotoifnot %₆ label₃₇)
8   slot₁/
9   (= slot₂/x (call core.getfield %₈ 1))
10  (call core.getfield %₈ 2)
11  TestMod.ys
12  (= slot₃/ (call top.iterate %₁₁))
13  slot₃/
14  (call core.=== %₁₃ core.nothing)
15  (call top.not_int %₁₄)
16  (gotoifnot %₁₅ label₂₉)
17  slot₂/x
18  (= slot₄/x %₁₇)
19  slot₃/
20  (= slot₅/y (call core.getfield %₁₉ 1))
21  (call core.getfield %₁₉ 2)
22  (= slot₄/x 10)
23  (= slot₃/ (call top.iterate %₁₁ %₂₁))
24  slot₃/
25  (call core.=== %₂₄ core.nothing)
26  (call top.not_int %₂₅)
27  (gotoifnot %₂₆ label₂₉)
28  (goto label₁₇)
29  (= slot₁/ (call top.iterate %₂ %₁₀))
30  slot₁/
31  (call core.=== %₃₀ core.nothing)
32  (call top.not_int %₃₁)
33  (gotoifnot %₃₂ label₃₅)
34  (goto label₈)
35  (= slot₇/ core.nothing)
36  (goto label₃₈)
37  (= slot₇/ core.nothing)
38  slot₇/
39  (= slot₆/ %₃₈)
40  (isdefined slot₆/)
41  (gotoifnot %₄₀ label₄₃)
42  (goto label₄₄)
43  (= slot₆/ core.nothing)
44  slot₆/
45  (= slot₆/ core.nothing)
46  (return %₄₄)

########################################
# Error: break outside for/while
break
#---------------------
syntax: unlabeled `break` outside of a `while` or `for` loop
@ :1
break
└───┘

########################################
# Error: continue outside for/while
continue
#---------------------
syntax: `continue` outside of a `while` or `for` loop
@ :1
continue
└──────┘

########################################
# Error: `outer` without outer local variable
let
    for outer i = 1:2
        nothing
    end
    i
end
#---------------------
syntax: `outer` annotations must match with a local variable in an outer scope but no such variable was found
@ :2
let
    for outer i = 1:2
#             ⊔
        nothing
    end

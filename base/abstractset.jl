# This file is a part of Julia. License is MIT: https://julialang.org/license

eltype(::Type{<:AbstractSet{T}}) where {T} = @isdefined(T) ? T : Any
sizehint!(s::AbstractSet, n) = s

function copy!(dst::AbstractSet, src::AbstractSet)
    dst === src && return dst
    union!(empty!(dst), src)
end

## set operations (union, intersection, symmetric difference)

"""
    union(s, itrs...)
    ∪(s, itrs...)

Construct an object containing all distinct elements from all of the arguments.

The first argument controls what kind of container is returned.
If this is an array, it maintains the order in which elements first appear.

Unicode `∪` can be typed by writing `\\cup` then pressing tab in the Julia REPL, and in many editors.
This is an infix operator, allowing `s ∪ itr`.

See also [`unique`](@ref), [`intersect`](@ref), [`isdisjoint`](@ref), [`vcat`](@ref), [`Iterators.flatten`](@ref).

# Examples
```jldoctest; filter = r"^\\s+\\d\$"m
julia> union([1, 2], [3])
3-element Vector{Int64}:
 1
 2
 3

julia> union([4 2 3 4 4], 1:3, 3.0)
4-element Vector{Float64}:
 4.0
 2.0
 3.0
 1.0

julia> (0, 0.0) ∪ (-0.0, NaN)
3-element Vector{Real}:
   0
  -0.0
 NaN

julia> union(Set([1, 2]), 2:3)
Set{Int64} with 3 elements:
  2
  3
  1
```
"""
function union end

union(s, sets...) = union!(emptymutable(s, setop_eltype(s, sets...)), s, sets...)
union(s::AbstractSet) = copy(s)

# Element type of the result of a set operation. `IdSet` overrides this, since converting
# an element would change its identity. See also #48448.
setop_eltype(s, itrs...) = promote_eltype(s, itrs...)

const ∪ = union

"""
    union!(s::Union{AbstractSet,AbstractVector}, itrs...)

Construct the [`union`](@ref) of passed in sets and overwrite `s` with the result.
Maintain order with arrays.

$(_DOCS_ALIASING_WARNING)

# Examples
```jldoctest; filter = r"^\\s+\\d\$"m
julia> a = Set([3, 4, 5]);

julia> union!(a, 1:2:7);

julia> a
Set{Int64} with 5 elements:
  5
  4
  7
  3
  1
```
"""
function union!(s::AbstractSet, sets...)
    for x in sets
        union!(s, x)
    end
    return s
end

max_values(::Type) = typemax(Int)
max_values(T::Union{map(X -> Type{X}, BitIntegerSmall_types)...}) = 1 << (8*sizeof(T))
# saturated addition to prevent overflow with typemax(Int)
function max_values(T::Union)
    a = max_values(getfield(T, :a))::Int
    b = max_values(getfield(T, :b))::Int
    r, o = add_with_overflow(a, b)
    o && return typemax(Int)
    return r
end
max_values(::Type{Bool}) = 2
max_values(::Type{Nothing}) = 1

function union!(s::AbstractSet{T}, itr) where T
    _sure_length(itr) && sizehint!(s, length(s) + Int(length(itr))::Int; shrink = false)
    for x in itr
        push!(s, x)
        eltype(itr) <: T && length(s) == max_values(T) && break
    end
    return s
end

"""
    intersect(s, itrs...)
    ∩(s, itrs...)

Construct the set containing those elements which appear in all of the arguments.

The first argument controls what kind of container is returned.
If this is an array, it maintains the order in which elements first appear.

Unicode `∩` can be typed by writing `\\cap` then pressing tab in the Julia REPL, and in many editors.
This is an infix operator, allowing `s ∩ itr`.

See also [`setdiff`](@ref), [`isdisjoint`](@ref), [`issubset`](@ref Base.issubset), [`issetequal`](@ref).

!!! compat "Julia 1.8"
    As of Julia 1.8 intersect returns a result with the eltype of the
    type-promoted eltypes of the two inputs

# Examples
```jldoctest
julia> intersect([1, 2, 3], [3, 4, 5])
1-element Vector{Int64}:
 3

julia> intersect([1, 4, 4, 5, 6], [6, 4, 6, 7, 8])
2-element Vector{Int64}:
 4
 6

julia> intersect(1:16, 7:99)
7:16

julia> (0, 0.0) ∩ (-0.0, 0)
1-element Vector{Real}:
 0

julia> intersect(Set([1, 2]), BitSet([2, 3]), 1.0:10.0)
Set{Float64} with 1 element:
  2.0
```
"""
function intersect(s::AbstractSet, itr, itrs...)
    # heuristics to try to `intersect` with the shortest Set on the left
    if length(s)>50 && _sure_length(itr) && all(_sure_length, itrs)
        min_length, min_idx = findmin(length, itrs)
        if length(itr) > min_length
            new_itrs = setindex(itrs, itr, min_idx)
            return intersect(s, itrs[min_idx], new_itrs...)
        end
    end
    T = setop_eltype(s, itr, itrs...)
    if T == setop_eltype(s, itr)
        out = intersect(s, itr)
    else
        out = union!(emptymutable(s, T), s)
        intersect!(out, itr)
    end
    return intersect!(out, itrs...)
end
intersect(s) = union(s)
function intersect(s::AbstractSet, itr)
    if haslength(itr) && hasfastin(itr) && length(s) < length(itr)
        return mapfilter(Fix2(_in_set, itr), push!, s, emptymutable(s, setop_eltype(s, itr)))
    else
        return mapfilter(in(s), push!, itr, emptymutable(s, setop_eltype(s, itr)))
    end
end

const ∩ = intersect

"""
    intersect!(s::Union{AbstractSet,AbstractVector}, itrs...)

Intersect all passed in sets and overwrite `s` with the result.
Maintain order with arrays.

$(_DOCS_ALIASING_WARNING)
"""
function intersect!(s::AbstractSet, itrs...)
    for x in itrs
        intersect!(s, x)
    end
    return s
end
intersect!(s::AbstractSet, s2::AbstractSet) = filter!(in(s2), s)
intersect!(s::AbstractSet, itr) =
    intersect!(s, union!(emptymutable(s, eltype(itr)), itr))

"""
    setdiff(s, itrs...)

Construct the set of elements in `s` but not in any of the iterables in `itrs`.
Maintain order with arrays. The result will have the same element type as `s`.

See also [`setdiff!`](@ref), [`union`](@ref), [`intersect`](@ref).

# Examples
```jldoctest
julia> setdiff([1,2,3], [3,4,5])
2-element Vector{Int64}:
 1
 2

julia> setdiff([1,2,3], [1.0, 2.0])
1-element Vector{Int64}:
 3
```
"""
setdiff(s::AbstractSet, itrs...) = setdiff!(copymutable(s), itrs...)
setdiff(s) = union(s)

"""
    setdiff!(s, itrs...)

Remove from set `s` (in-place) each element of each iterable from `itrs`.
Maintain order with arrays.

$(_DOCS_ALIASING_WARNING)

# Examples
```jldoctest
julia> a = Set([1, 3, 4, 5]);

julia> setdiff!(a, 1:2:6);

julia> a
Set{Int64} with 1 element:
  4
```
"""
function setdiff!(s::AbstractSet, itrs...)
    for x in itrs
        setdiff!(s, x)
    end
    return s
end
function setdiff!(s::AbstractSet, itr)
    for x in itr
        delete!(s, x)
    end
    return s
end


"""
    symdiff(s, itrs...)

Construct the symmetric difference of elements in the passed in sets.
When `s` is not an `AbstractSet`, the order is maintained.

See also [`symdiff!`](@ref), [`setdiff`](@ref), [`union`](@ref), [`intersect`](@ref).

# Examples
```jldoctest
julia> symdiff([1,2,3], [3,4,5], [4,5,6])
3-element Vector{Int64}:
 1
 2
 6

julia> symdiff([1,2,1], [2, 1, 2])
Int64[]
```
"""
symdiff(s, sets...) = symdiff!(emptymutable(s, setop_eltype(s, sets...)), s, sets...)
function symdiff(s)
    # Iterators like eachline need not support copy. Keep copy for containers
    # like BitVector whose type would change with union.
    !applicable(copy, s) && applicable(iterate, s) && return union(s)
    return symdiff!(copy(s))
end

"""
    symdiff!(s::Union{AbstractSet,AbstractVector}, itrs...)

Construct the symmetric difference of the passed in sets, and overwrite `s` with the result.
When `s` is an array, the order is maintained.
Note that in this case the multiplicity of elements matters.

$(_DOCS_ALIASING_WARNING)
"""
function symdiff!(s::AbstractSet, itrs...)
    for x in itrs
        symdiff!(s, x)
    end
    return s
end

symdiff!(s::AbstractSet, itr) = symdiff!(s::AbstractSet, Set(itr))

function symdiff!(s::AbstractSet, itr::AbstractSet)
    for x in itr
        x in s ? delete!(s, x) : push!(s, x)
    end
    return s
end

## non-strict subset comparison

const ⊆ = issubset
function ⊇ end
"""
    issubset(a, b)::Bool
    ⊆(a, b)::Bool
    ⊇(b, a)::Bool

Determine whether every element of `a` is also in `b`, using [`in`](@ref).

See also [`⊊`](@ref), [`⊈`](@ref), [`∩`](@ref intersect), [`∪`](@ref union), [`contains`](@ref).

# Examples
```jldoctest
julia> issubset([1, 2], [1, 2, 3])
true

julia> [1, 2, 3] ⊆ [1, 2]
false

julia> [1, 2, 3] ⊇ [1, 2]
true
```
"""
issubset, ⊆, ⊇

const FASTIN_SET_THRESHOLD = 70

# Disjointness follows intersection, which compares by isequal.
function _in_set(x, itr)
    # A set decides itself what is in it.
    (itr isa AbstractSet || hasfastin(itr) || !applicable(iterate, itr)) && return x in itr
    return any(isequal(x), itr)::Bool
end
# Only Base's dictionaries are known to support a value comparator. A
# custom dictionary can implement pair membership without implementing get.
function _in_set(x::Pair, d::AbstractDict)
    if d isa Union{Dict,IdDict,ImmutableDict,PersistentDict,WeakKeyDict,WeakValueIdDict,Pairs,EnvDict}
        return in(x, d, isequal)
    end
    return x in d
end

# Types whose comparisons are Base's own. `sort` treats `missing` faster beside them.
const _PlainMember = Union{Bool,BitInteger,IEEEFloat,Char,String,Symbol,Nothing,Missing}

_one_zero(x) = x isa AbstractFloat && iszero(x) ? zero(x) : x
_is_negative_zero(_, x) = x isa Union{IEEEFloat,BigFloat} && iszero(x) && signbit(x)
_is_other_zero(_, x) = _is_base_type(typeof(x)) && isequal(x, 0)
# A longer set needs a positive membership result for every element.
# Array membership uses ==, even when the element is NaN.
_is_member(x, b) = (x in b) === true
_is_member(x, b::AbstractDict) = x isa Pair && (x in b) === true

function issubset(a, b)
    # Compiler bootstrap uses issubset before Set is defined.
    if @isdefined(Set) && _maybe_once(b) && _only_base_in(a, b) && _never_missing(a, b)
        return _issubset_once(a, b)
    elseif @isdefined(Set) && haslength(b) && (isa(a, AbstractSet) || !hasfastin(b))
        blen = length(b) # conditions above make this length computed only when needed
        # check a for too many unique elements
        if a isa AbstractSet && length(a) > blen
            long = !hasfastin(b) && blen > FASTIN_SET_THRESHOLD
            # Longer, so this is `false` unless several elements are equal, as 0.0 and
            # -0.0, or those of an `IdSet`. It must not be an error in either case.
            table = a isa Union{Set,KeySet{<:Any,<:Dict}} ? a.dict : nothing
            if table !== nothing
                # Only the two signs of zero can merge here. Look them up.
                (b isa Set || length(a) > blen + 1 || keytype(table) <: Union{Bool,BitInteger} ||
                    ht_keyindex(table, -0.0, _is_negative_zero) < 0 ||
                    ht_keyindex(table, 0.0, _is_other_zero) < 0) && return false
            elseif a isa Union{BitSet,IdSet,KeySet{<:Any,<:IdDict}} && isconcretetype(eltype(a)) &&
                    eltype(a) <: Union{Bool,BitInteger}
                return false
            end
            # The elements are only compared if everything is Base's own. With somebody
            # else's types the count decides, without a call to their methods.
            _only_base(a, b) || return false
            long && return _each_in(a, b, Set(b))
            table !== nothing || length(Set(_one_zero(x) for x in a)) <= blen || return false
            return all(x -> _is_member(x, b), a)::Bool
        end
        # when `in` would be too slow and b is big enough, convert it to a Set
        # this threshold was empirically determined (cf. #26198)
        if !hasfastin(b) && blen > FASTIN_SET_THRESHOLD
            set = Set(b)
            a isa AbstractSet && !(a isa Set) && length(a) > length(set) &&
                return _only_base(a, b) && _each_in(a, b, set)
            return issubset(a, set)
        end
    end
    for elt in a
        elt in b || return false
    end
    return true
end

# Does `in` find each element of `a` in the long list `b`, whose set is `set`? Base's
# `in` compares by `==`, and finds what `set` has, except for elements that aren't equal
# to themselves, such as NaN. Search `b` only for others, as -0.0 for 0.0.
_each_in(a, b, set) = all(x -> (x in set ? x == x : x in b) === true, a)::Bool

# Are the collections and all their elements of Base's own types? Reads what can be read again.
@noinline _only_base(a, b) = _is_base_type(typeof(a)) && _is_base_type(typeof(b)) &&
    _has_base_elements(a) && _has_base_elements(b)
function _has_base_elements(c)
    _only_base_in(c, c) && return true
    c isa Array && return all(i -> isassigned(c, i) && _is_base_query(typeof(c[i])), eachindex(c))
    return !_maybe_once(c) && all(x -> _is_base_query(typeof(x)), c)::Bool
end

# Is `b` known to be readable only once, like `eachline` and iterators over it? Other types
# may have an `in` of their own.
_maybe_once(b) = false

# Remembering what was read replaces `x in b`. It is right only where nobody can have
# defined that `in`: for elements and a stream made of Base's own types alone.
# An abstract element type says too little. To look at all elements could take far longer
# than the first answer of the stream, so it is asked itself then.
_only_base_in(a, b) = _is_base_type(typeof(b)) &&
    _is_base_query(_return_type(_iterator_upper_bound, Tuple{typeof(a)}))

# With `missing` an answer from what was read before can be an error where the rest of the
# stream gives `false`. So remember only if every comparison is known to be a `Bool`.
_never_missing(a, b) = _return_type(_equal_elements, Tuple{typeof(b),typeof(a)}) === Bool
_equal_elements(b, a) = _iterator_upper_bound(b) == _iterator_upper_bound(a)

# A method can name a type that is an element, as in `in(::Type{T}, b)`, also in a tuple.
function _is_base_query(@nospecialize T)
    @_foldable_meta
    T === Union{} && return true
    T isa Union && return _is_base_query(getfield(T, :a)) && _is_base_query(getfield(T, :b))
    isconcretetype(T) && !(T <: Type) || return false
    T <: Tuple || return _is_base_type(T)
    for p in getfield(T::DataType, :parameters)
        _is_base_query(p) || return false
    end
    return true
end

# Is `T` defined in Base or Core, and everything that it is made of?
function _is_base_type(@nospecialize T)
    @_foldable_meta
    T === Union{} && return true
    T isa Union && return _is_base_type(getfield(T, :a)) && _is_base_type(getfield(T, :b))
    # The bounds of a variable are checked where it is introduced.
    T isa TypeVar && return true
    T isa UnionAll &&
        return _is_base_type(getfield(T, :var).lb) && _is_base_type(getfield(T, :var).ub) &&
               _is_base_type(getfield(T, :body))
    T isa DataType || return false
    _is_base_module(getfield(T, :name).module) || return false
    for p in getfield(T, :parameters)
        if p isa Module
            _is_base_module(p) || return false
        else
            _is_base_type(p isa Union{Type,TypeVar,Core.TypeofVararg} ? p : typeof(p)) || return false
        end
    end
    return true
end

function _is_base_module(m::Module)
    while m !== Base && m !== Core
        p = parentmodule(m)
        p === m && return false
        m = p
    end
    return true
end

# Use ordinary stream order on finite sources. On a channel that could
# block, or an unbounded iterator, check earlier matches before reading on.
_stream_order(b) = false
_issubset_once(a, b) = _issubset_stored(a, b, _stream_order(b))
function _issubset_stored(a, b, forward)
    restore = forward && b isa Iterators.Stateful{<:Array}
    seen = Vector{@default_eltype(b, false)}()
    next = nothing
    ended = false
    for elt in a
        n = length(seen)
        checkpoint = restore ? b.nextvalstate : nothing
        found = forward ? false : elt in seen
        while !ended && found !== true
            next = next === nothing ? iterate(b) : iterate(b, next[2])
            if next === nothing
                ended = true
                break
            end
            y = next[1]
            # Keep the actual match. Equality need not be transitive.
            push!(seen, y)
            eq = y == elt
            if eq !== false
                found = eq
            end
        end
        if forward && found !== true
            found |= elt in Iterators.take(seen, n)
            if restore && found === true
                setfield!(b, :nextvalstate, checkpoint)
                resize!(seen, n)
                next = nothing
                ended = false
            end
        end
        found || return false
    end
    return true
end

"""
    Base.hasfastin(T)

Determine whether the computation `x ∈ collection` where `collection::T` can be considered
as a "fast" operation (typically constant or logarithmic complexity).
The definition `hasfastin(x) = hasfastin(typeof(x))` is provided for convenience so that instances
can be passed instead of types.
However the form that accepts a type argument should be defined for new types.

The default for `hasfastin(T)` is `true` for subtypes of
[`AbstractSet`](@ref), [`AbstractDict`](@ref) and [`AbstractRange`](@ref)
and `false` otherwise.
"""
hasfastin(::Type) = false
hasfastin(::Union{Type{<:AbstractSet},Type{<:AbstractDict},Type{<:AbstractRange}}) = true
hasfastin(x) = hasfastin(typeof(x))

⊇(a, b) = b ⊆ a

"""
    issubset(x)

Create a function that compares its argument to `x` using [`issubset`](@ref), i.e.
a function equivalent to `y -> issubset(y, x)`.
The returned function is of type `Base.Fix2{typeof(issubset)}`, which can be
used to implement specialized methods.

!!! compat "Julia 1.11"
    This functionality requires at least Julia 1.11.
"""
issubset(a) = Fix2(issubset, a)

"""
    ⊇(x)

Create a function that compares its argument to `x` using [`⊇`](@ref), i.e.
a function equivalent to `y -> y ⊇ x`.
The returned function is of type `Base.Fix2{typeof(⊇)}`, which can be
used to implement specialized methods.

!!! compat "Julia 1.11"
    This functionality requires at least Julia 1.11.
"""
⊇(a) = Fix2(⊇, a)
## strict subset comparison

function ⊊ end
function ⊋ end
"""
    ⊊(a, b)::Bool
    ⊋(b, a)::Bool

Determine if `a` is a subset of, but not equal to, `b`.

See also [`issubset`](@ref) (`⊆`), [`⊈`](@ref).

# Examples
```jldoctest
julia> (1, 2) ⊊ (1, 2, 3)
true

julia> (1, 2) ⊊ (1, 2)
false
```
"""
⊊, ⊋

⊊(a::AbstractSet, b::AbstractSet) = length(a) < length(b) && a ⊆ b
⊊(a::AbstractSet, b) = a ⊊ Set(b)
⊊(a, b::AbstractSet) = Set(a) ⊊ b
⊊(a, b) = Set(a) ⊊ Set(b)
⊋(a, b) = b ⊊ a

"""
    ⊋(x)

Create a function that compares its argument to `x` using [`⊋`](@ref), i.e.
a function equivalent to `y -> y ⊋ x`.
The returned function is of type `Base.Fix2{typeof(⊋)}`, which can be
used to implement specialized methods.

!!! compat "Julia 1.11"
    This functionality requires at least Julia 1.11.
"""
⊋(a) = Fix2(⊋, a)
"""
    ⊊(x)

Create a function that compares its argument to `x` using [`⊊`](@ref), i.e.
a function equivalent to `y -> y ⊊ x`.
The returned function is of type `Base.Fix2{typeof(⊊)}`, which can be
used to implement specialized methods.

!!! compat "Julia 1.11"
    This functionality requires at least Julia 1.11.
"""
⊊(a) = Fix2(⊊, a)

function ⊈ end
function ⊉ end
"""
    ⊈(a, b)::Bool
    ⊉(b, a)::Bool

Negation of `⊆` and `⊇`, i.e. checks that `a` is not a subset of `b`.

See also [`issubset`](@ref) (`⊆`), [`⊊`](@ref).

# Examples
```jldoctest
julia> (1, 2) ⊈ (2, 3)
true

julia> (1, 2) ⊈ (1, 2, 3)
false
```
"""
⊈, ⊉

⊈(a, b) = !⊆(a, b)
⊉(a, b) = b ⊈ a

"""
    ⊉(x)

Create a function that compares its argument to `x` using [`⊉`](@ref), i.e.
a function equivalent to `y -> y ⊉ x`.
The returned function is of type `Base.Fix2{typeof(⊉)}`, which can be
used to implement specialized methods.

!!! compat "Julia 1.11"
    This functionality requires at least Julia 1.11.
"""
⊉(a) = Fix2(⊉, a)

"""
    ⊈(x)

Create a function that compares its argument to `x` using [`⊈`](@ref), i.e.
a function equivalent to `y -> y ⊈ x`.
The returned function is of type `Base.Fix2{typeof(⊈)}`, which can be
used to implement specialized methods.

!!! compat "Julia 1.11"
    This functionality requires at least Julia 1.11.
"""
⊈(a) = Fix2(⊈, a)

## set equality comparison

"""
    issetequal(a, b)::Bool

Determine whether `a` and `b` have the same elements. Equivalent
to `a ⊆ b && b ⊆ a` but more efficient when possible.

See also [`isdisjoint`](@ref), [`union`](@ref).

# Examples
```jldoctest
julia> issetequal([1, 2], [1, 2, 3])
false

julia> issetequal([1, 2], [2, 1])
true
```
"""
issetequal(a::AbstractSet, b::AbstractSet) = a == b
issetequal(a::AbstractSet, b) = issetequal(a, Set(b))

function issetequal(a, b::AbstractSet)
    if _sure_length(a)
        # check b for too many unique elements
        length(a) < length(b) && return false
    end
    return issetequal(Set(a), b)
end

function issetequal(a, b)
    haslength(a) && return issetequal(a, Set(b))
    haslength(b) && return issetequal(b, Set(a))
    return issetequal(Set(a), Set(b))
end

"""
    issetequal(x)

Create a function that compares its argument to `x` using [`issetequal`](@ref), i.e.
a function equivalent to `y -> issetequal(y, x)`.
The returned function is of type `Base.Fix2{typeof(issetequal)}`, which can be
used to implement specialized methods.

!!! compat "Julia 1.11"
    This functionality requires at least Julia 1.11.
"""
issetequal(a) = Fix2(issetequal, a)

## set disjoint comparison
"""
    isdisjoint(a, b)::Bool

Determine whether the collections `a` and `b` are disjoint.
Equivalent to `isempty(a ∩ b)` but more efficient when possible.

See also [`intersect`](@ref), [`isempty`](@ref), [`issetequal`](@ref).

!!! compat "Julia 1.5"
    This function requires at least Julia 1.5.

# Examples
```jldoctest
julia> isdisjoint([1, 2], [2, 3, 4])
false

julia> isdisjoint([3, 1], [2, 4])
true
```
"""
function isdisjoint(a, b)
    function _isdisjoint(a, b)
        hasfastin(b) && return !any(Fix2(_in_set, b), a)
        hasfastin(a) && return !any(Fix2(_in_set, a), b)
        (_sure_length(b) ? length(b) < FASTIN_SET_THRESHOLD :
            _may_stop_early(b) && Iterators._capped(b, FASTIN_SET_THRESHOLD - 1)) &&
            return !any(Fix2(_in_set, b), a)
        return !any(in(Set(b)), a)
    end
    if _sure_length(a) && _sure_length(b) && length(b) < length(a)
        return _isdisjoint(b, a)
    end
    _isdisjoint(a, b)
end

function isdisjoint(a::AbstractRange{T}, b::AbstractRange{T}) where T
    (isempty(a) || isempty(b)) && return true
    fa, la = extrema(a)
    fb, lb = extrema(b)
    if (la < fb) | (lb < fa)
        return true
    else
        return _overlapping_range_isdisjoint(a, b)
    end
end

"""
    isdisjoint(x)

Create a function that compares its argument to `x` using [`isdisjoint`](@ref), i.e.
a function equivalent to `y -> isdisjoint(y, x)`.
The returned function is of type `Base.Fix2{typeof(isdisjoint)}`, which can be
used to implement specialized methods.

!!! compat "Julia 1.11"
    This functionality requires at least Julia 1.11.
"""
isdisjoint(a) = Fix2(isdisjoint, a)

_overlapping_range_isdisjoint(a::AbstractRange{T}, b::AbstractRange{T}) where T = invoke(isdisjoint, Tuple{Any,Any}, a, b)

function _overlapping_range_isdisjoint(a::AbstractRange{T}, b::AbstractRange{T}) where T<:Integer
    if abs(step(a)) == abs(step(b))
        iszero(step(a)) && return false # they overlap in their only value
        return mod(minimum(a), step(a)) != mod(minimum(b), step(a))
    else
        return invoke(isdisjoint, Tuple{Any,Any}, a, b)
    end
end

## partial ordering of sets by containment

==(a::AbstractSet, b::AbstractSet) = length(a) == length(b) && a ⊆ b
# convenience functions for AbstractSet
# (if needed, only their synonyms ⊊ and ⊆ must be specialized)
<( a::AbstractSet, b::AbstractSet) = a ⊊ b
<=(a::AbstractSet, b::AbstractSet) = a ⊆ b

## filtering sets

filter(pred, s::AbstractSet) = mapfilter(pred, push!, s, emptymutable(s))

# it must be safe to delete the current element while iterating over s:
unsafe_filter!(pred, s::AbstractSet) = mapfilter(!pred, delete!, s, s)

# TODO: delete mapfilter in favor of comprehensions/foldl/filter when competitive
function mapfilter(pred, f, itr, res)
    for x in itr
        pred(x) && f(res, x)
    end
    res
end

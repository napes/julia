# This file is a part of Julia. License is MIT: https://julialang.org/license

"""
Methods for working with Iterators.
"""
baremodule Iterators

# small dance to make this work from Base or Intrinsics
import Base: @__MODULE__, parentmodule
const Base = parentmodule(@__MODULE__)
using .Base:
    @inline, Pair, Pairs, IndexLinear, AbstractVector, Vector,
    SizeUnknown, HasLength, HasShape, IsInfinite, EltypeUnknown, HasEltype, OneTo,
    @propagate_inbounds, @boundscheck, @inbounds, Generator, IdDict,
    AbstractRange, AbstractUnitRange, UnitRange, LinearIndices, TupleOrBottom,
    :, |, +, -, *, !==, !, ==, !=, <=, <, >, >=, =>, missing,
    any, eachindex, ntuple, zero, identity, reduce, in, firstindex, lastindex,
    tail, fieldtypes, min, max, typemax, zero, oneunit, promote, promote_shape, LazyString,
    afoldl, mod1, @default_eltype, isempty
using .Core
using Core: @doc

using Base:
    cld, resize!, IndexCartesian, Checked
using .Checked: checked_mul

import Base:
    first, last,
    length, size, axes, ndims,
    eltype, IteratorSize, IteratorEltype, promote_typejoin,
    haskey, keys, values, pairs,
    getindex, setindex!, get, iterate,
    popfirst!, isdone, peek, intersect, _is_rereadable, _maybe_once, _issubset_once, _stream_order

export enumerate, zip, rest, countfrom, take, drop, takewhile, dropwhile, cycle, repeated, product, flatten, flatmap, partition, nth, findeach
public accumulate, filter, map, peel, reverse, Reverse, Stateful

"""
    Iterators.map(f, iterators...)

Create a lazy mapping.  This is another syntax for writing
`(f(args...) for args in zip(iterators...))`.

!!! compat "Julia 1.6"
    This function requires at least Julia 1.6.

# Examples
```jldoctest
julia> collect(Iterators.map(x -> x^2, 1:3))
3-element Vector{Int64}:
 1
 4
 9
```
"""
map(f, arg, args...) = Base.Generator(f, arg, args...)

const _WordRange = Union{UnitRange{<:Base.BitInteger},Base.StepRange{<:Base.BitInteger,<:Base.BitInteger}}
_wrapped_length(xs, n) = xs isa _WordRange && n <= 0 && !isempty(xs)
_min_length(a, b, ::IsInfinite, ::IsInfinite) = min(length(a),length(b)) # inherit behaviour, error
_min_length(a, b, A, ::IsInfinite) = length(a)
_min_length(a, b, ::IsInfinite, B) = length(b)
_min_length(a, b, A, B) = min(length(a),length(b))

_diff_length(a, b, A, ::IsInfinite) = 0
_diff_length(a, b, ::IsInfinite, ::IsInfinite) = 0
_diff_length(a, b, ::IsInfinite, B) = length(a) # inherit behaviour, error
function _diff_length(a, b, A, B)
    m, n = length(a), length(b)
    return m > n ? m - n : zero(n - m)
end

and_iteratorsize(isz::T, ::T) where {T} = isz
and_iteratorsize(::HasLength, ::HasShape) = HasLength()
and_iteratorsize(::HasShape, ::HasLength) = HasLength()
and_iteratorsize(::HasShape{N}, ::HasShape{N}) where {N} = HasShape{N}()
and_iteratorsize(::HasShape, ::HasShape) = HasLength()
and_iteratorsize(a, b) = SizeUnknown()

and_iteratoreltype(iel::T, ::T) where {T} = iel
and_iteratoreltype(a, b) = EltypeUnknown()

## Reverse-order iteration for arrays and other collections.  Collections
## should implement iterate etcetera if possible/practical.
"""
    Iterators.reverse(itr)

Given an iterator `itr`, then `reverse(itr)` is an iterator over the
same collection but in the reverse order.
This iterator is "lazy" in that it does not make a copy of the collection in
order to reverse it; see [`Base.reverse`](@ref) for an eager implementation.

(By default, this returns
an `Iterators.Reverse` object wrapping `itr`, which is iterable
if the corresponding [`iterate`](@ref) methods are defined, but some `itr` types
may implement more specialized `Iterators.reverse` behaviors.)

Not all iterator types `T` support reverse-order iteration.  If `T`
doesn't, then iterating over `Iterators.reverse(itr::T)` will throw a [`MethodError`](@ref)
because of the missing `iterate` methods for `Iterators.Reverse{T}`.
(To implement these methods, the original iterator
`itr::T` can be obtained from an `r::Iterators.Reverse{T}` object by `r.itr`;
more generally, one can use `Iterators.reverse(r)`.)

# Examples
```jldoctest
julia> foreach(println, Iterators.reverse(1:5))
5
4
3
2
1
```
"""
reverse(itr) = Reverse(itr)

"""
    Iterators.Reverse{T}

A type representing a reverse-order iterator for an iterator of type `T`, which
is stored in the `itr` field.  Typically returned by [`Iterators.reverse(itr::T)`](@ref),
which constructs an `Iterators.Reverse{T}` wrapper around `itr` by default.

To support lazy reverse-order iteration, a type `T` should either implement an [`iterate`](@ref)
method for `Iterators.Reverse{T}` or overload `Iterators.reverse` to return a different type.
"""
struct Reverse{T}
    itr::T
end
eltype(::Type{Reverse{T}}) where {T} = eltype(T)
length(r::Reverse) = length(r.itr)
size(r::Reverse) = size(r.itr)
IteratorSize(::Type{Reverse{T}}) where {T} = IteratorSize(T)
IteratorEltype(::Type{Reverse{T}}) where {T} = IteratorEltype(T)
last(r::Reverse) = first(r.itr) # the first shall be last
Base._check_endpoint(r::Reverse) = (Base._check_endpoint(r.itr); r)

function iterate(r::Reverse{Base.BitSet}, start::Int=64 * length(r.itr.bits) - 1)
    s = r.itr
    idx = Base._bits_findprev(s.bits, min(start, 64 * length(s.bits) - 1))
    idx == -1 && return nothing
    return idx + Base.intoffset(s), idx - 1
end

# reverse-order array iterators: assumes more-specialized Reverse for eachindex
@propagate_inbounds function iterate(A::Reverse{<:AbstractArray}, state=(reverse(eachindex(A.itr)),))
    y = iterate(state...)
    y === nothing && return y
    idx, itrs = y
    (A.itr[idx], (state[1], itrs))
end

# Fallback method of `iterate(::Reverse{T})` which assumes the collection has `getindex(::T) and `reverse(eachindex(::T))`
# don't propagate inbounds for this just in case
function iterate(A::Reverse, state=(reverse(eachindex(A.itr)),))
    y = iterate(state...)
    y === nothing && return y
    idx, itrs = y
    (A.itr[idx], (state[1], itrs))
end

# Guard against invalidations due to spurious `Reverse{Union{}}` intersections
iterate(r::Reverse{Union{}}) = throw(ArgumentError("cannot iterate a reversed iterator of type Union{}"))
iterate(r::Reverse{Union{}}, state) = throw(ArgumentError("cannot iterate a reversed iterator of type Union{}"))

reverse(R::AbstractRange) = Base.reverse(R) # copying ranges is cheap
reverse(G::Generator) = Generator(G.f, reverse(G.iter))
reverse(r::Reverse) = r.itr
reverse(x::Union{Number,AbstractChar}) = x
reverse(p::Pair) = Base.reverse(p) # copying pairs is cheap

iterate(r::Reverse{<:Union{Tuple, NamedTuple}}, i::Int = length(r.itr)) = i < 1 ? nothing : (r.itr[i], i-1)

# enumerate

struct Enumerate{I}
    itr::I
end

"""
    enumerate(iter)

An iterator that yields `(i, x)` where `i` is a counter starting at 1,
and `x` is the `i`th value from the given iterator. It's useful when
you need not only the values `x` over which you are iterating, but
also the number of iterations so far.

Note that `i` may not be valid for indexing `iter`, or may index a
different element. This will happen if `iter` has indices that do not
start at 1, and may happen for strings, dictionaries, etc.
See the `pairs(IndexLinear(), iter)` method if you want to ensure that `i` is an index.

# Examples
```jldoctest
julia> a = ["a", "b", "c"];

julia> for (index, value) in enumerate(a)
           println("\$index \$value")
       end
1 a
2 b
3 c

julia> str = "naïve";

julia> for (i, val) in enumerate(str)
           print("i = ", i, ", val = ", val, ", ")
           try @show(str[i]) catch e println(e) end
       end
i = 1, val = n, str[i] = 'n'
i = 2, val = a, str[i] = 'a'
i = 3, val = ï, str[i] = 'ï'
i = 4, val = v, StringIndexError("naïve", 4)
i = 5, val = e, str[i] = 'v'
```
"""
enumerate(iter) = Enumerate(iter)

length(e::Enumerate) = length(e.itr)
size(e::Enumerate) = size(e.itr)
isdone(e::Enumerate) = _known(_told(e.itr)) # provisional, crutcher/verne#3614
isdone(e::Enumerate, state::Tuple{Int,Any}) = _known(_told(e.itr, state[2]))
# So the answer is one of three also where the type of the input isn't known
_known(d) = d isa Bool ? d : missing
@propagate_inbounds function iterate(e::Enumerate, state=(1,))
    i, rest = state[1], tail(state)
    n = iterate(e.itr, rest...)
    n === nothing && return n
    (i, n[1]), (i+1, n[2])
end
# Length may wrap to zero for a nonempty range. Check the source itself.
last(e::Enumerate) = Base._may_stop_early(e) && Base.haslength(e) ? _last_row(e.itr) :
    (length(e.itr), Base._lastelt(e.itr))

eltype(::Type{Enumerate{I}}) where {I} = TupleOrBottom(Int, eltype(I))

IteratorSize(::Type{Enumerate{I}}) where {I} = IteratorSize(I)
IteratorEltype(::Type{Enumerate{I}}) where {I} = IteratorEltype(I)

@inline function iterate(r::Reverse{<:Enumerate})
    ri = reverse(r.itr.itr)
    iterate(r, (length(ri), ri))
end
@inline function iterate(r::Reverse{<:Enumerate}, state)
    i, ri, rest = state[1], state[2], tail(tail(state))
    n = iterate(ri, rest...)
    n === nothing && return n
    (i, n[1]), (i-1, ri, n[2])
end

"""
    pairs(IndexLinear(), A)
    pairs(IndexCartesian(), A)
    pairs(IndexStyle(A), A)

An iterator that accesses each element of the array `A`, returning
`i => x`, where `i` is the index for the element and `x = A[i]`.
Identical to `pairs(A)`, except that the style of index can be selected.
Also similar to `enumerate(A)`, except `i` will be a valid index
for `A`, while `enumerate` always counts from 1 regardless of the indices
of `A`.

Specifying [`IndexLinear()`](@ref) ensures that `i` will be an integer;
specifying [`IndexCartesian()`](@ref) ensures that `i` will be a
[`Base.CartesianIndex`](@ref); specifying `IndexStyle(A)` chooses whichever has
been defined as the native indexing style for array `A`.

Mutation of the bounds of the underlying array will invalidate this iterator.

# Examples
```jldoctest
julia> A = ["a" "d"; "b" "e"; "c" "f"];

julia> for (index, value) in pairs(IndexStyle(A), A)
           println("\$index \$value")
       end
1 a
2 b
3 c
4 d
5 e
6 f

julia> S = view(A, 1:2, :);

julia> for (index, value) in pairs(IndexStyle(S), S)
           println("\$index \$value")
       end
CartesianIndex(1, 1) a
CartesianIndex(2, 1) b
CartesianIndex(1, 2) d
CartesianIndex(2, 2) e
```

See also [`Base.IndexStyle`](@ref), [`axes`](@ref).
"""
pairs(::IndexLinear,    A::AbstractArray) = Pairs(A, LinearIndices(A))

# preserve indexing capabilities for known indexable types
# faster than zip(keys(a), values(a)) for arrays
pairs(tuple::Tuple) = Pairs{Int}(tuple, keys(tuple))
pairs(nt::NamedTuple) = Pairs{Symbol}(nt, nothing)
pairs(v::Core.SimpleVector) = Pairs(v, LinearIndices(v))
pairs(A::AbstractVector) = pairs(IndexLinear(), A)
# pairs(v::Pairs) = v # listed for reference, but already defined from being an AbstractDict

pairs(::IndexCartesian, A::AbstractArray) = Pairs(A, Base.CartesianIndices(axes(A)))
pairs(A::AbstractArray)  = pairs(IndexCartesian(), A)

length(v::Pairs) = length(keys(v))
axes(v::Pairs) = axes(keys(v))
size(v::Pairs) = size(keys(v))

Base.@eval @propagate_inbounds function _pairs_elt(p::Pairs{K, V}, idx) where {K, V}
    return $(Expr(:new, :(Pair{K, V}), :idx, :(getfield(p, :data)[idx])))
end

@propagate_inbounds function iterate(p::Pairs{K, V}, state...) where {K, V}
    x = iterate(keys(p), state...)
    x === nothing && return x
    idx, next = x
    return (_pairs_elt(p, idx), next)
end

@propagate_inbounds function iterate(r::Reverse{<:Pairs}, state=(reverse(keys(r.itr)),))
    x = iterate(state...)
    x === nothing && return x
    idx, next = x
    return (_pairs_elt(r.itr, idx), (state[1], next))
end

@inline isdone(v::Pairs, state...) = isdone(keys(v), state...)

IteratorSize(::Type{<:Pairs{<:Any, <:Any, I}}) where {I} = IteratorSize(I)
IteratorSize(::Type{<:Pairs{<:Any, <:Any, <:AbstractUnitRange, <:Tuple}}) = HasLength()

function last(v::Pairs{K, V}) where {K, V}
    idx = last(keys(v))
    return Pair{K, V}(idx, v[idx])
end

haskey(v::Pairs, key) = key in keys(v)
keys(v::Pairs) = getfield(v, :itr) === nothing ? keys(getfield(v, :data)) : getfield(v, :itr)
values(v::Pairs) = getfield(v, :data) # TODO: this should be a view of data subset by itr
getindex(v::Pairs, key) = values(v)[key]
setindex!(v::Pairs, value, key) = (values(v)[key] = value; v)
# The data can have more keys than the pairs: positions in a named tuple, linear indices in a matrix
get(v::Pairs, key, default) = haskey(v, key) ? get(values(v), key, default) : default
get(f::Base.Callable, v::Pairs, key) = haskey(v, key) ? get(f, values(v), key) : f()
# (a search in the indices of an array would take long)
get(v::Pairs{<:Any,<:Any,<:AbstractArray}, key, default) = get(values(v), key, default)
get(f::Base.Callable, v::Pairs{<:Any,<:Any,<:AbstractArray}, key) = get(f, values(v), key)

# zip

struct Zip{Is<:Tuple}
    is::Is
end

"""
    zip(iters...)

Run multiple iterators at the same time, until any of them is exhausted. The value type of
the `zip` iterator is a tuple of values of its subiterators.

!!! note
    `zip` orders the calls to its subiterators in such a way that stateful iterators will
    not advance when another iterator finishes in the current iteration.

!!! note

    `zip()` with no arguments yields an infinite iterator of empty tuples.

See also: [`enumerate`](@ref), [`Base.splat`](@ref).

# Examples
```jldoctest
julia> a = 1:5
1:5

julia> b = ["e","d","b","c","a"]
5-element Vector{String}:
 "e"
 "d"
 "b"
 "c"
 "a"

julia> c = zip(a,b)
zip(1:5, ["e", "d", "b", "c", "a"])

julia> length(c)
5

julia> first(c)
(1, "e")
```
"""
zip(a...) = Zip(a)
function length(z::Zip)
    n = _zip_min_length(z.is)
    n === nothing && throw(ArgumentError("iterator is of undefined length"))
    return n
end
# An empty input decides the length. Then no cycle is asked whether it is empty, since
# one over an open stream would have to wait (provisional, crutcher/verne#3427).
#
# Reading another input can fill the source of a cycle, if that input runs outside code.
# So a cycle is asked only if no other input does, or if its source never changes.
# Without such a cycle nothing is asked beyond the lengths.
function _zip_min_length(is, decided=_any_open_cycle(is, false) && _zip_any_empty(is), moving=_moving(is))
    i = is[1]
    n = _zip_min_length(tail(is), decided, moving)
    ask = !decided && _may_ask(i, moving)
    if _joint_size(typeof(i)) isa IsInfinite
        empty = i isa Cycle ? (ask || _fixed(i.xs)) && _cycle_empty(i) : ask && _known_empty(i)
        return !empty ? n : n === nothing ? 0 : zero(n)
    else
        l = ask ? length(i) : _open_length(i)
        return n === nothing ? l : min(n, l)
    end
end
_zip_min_length(is::Tuple{}, decided=false, moving=0) = nothing
_moving(is::Tuple) = (_still(is[1]) ? 0 : 1) + _moving(tail(is))
_moving(::Tuple{}) = 0
_may_ask(x, moving) = moving == 0 || moving == 1 && !_still(x)
# Only what runs no outside code is looked at. If another input does, no cycle is asked anyway.
_zip_any_empty(is::Tuple) = _still(is[1]) && Base.haslength(is[1]) && _known_empty(is[1]) || _zip_any_empty(tail(is))
_zip_any_empty(::Tuple{}) = false

# For a collection of iterators `is`, returns a tuple (b, n), where
# `b` is true when every component of `is` has a statically-known finite
# length and all such lengths are equal. Otherwise, `b` is false.
# `n` is an implementation detail, and will be the `length` of the first
# iterator if it is statically-known and finite. Otherwise, `n` is `nothing`.
function _zip_lengths_finite_equal(is)
    i = is[1]
    if IteratorSize(i) isa Union{IsInfinite, SizeUnknown}
        return (false, nothing)
    else
        m = length(i)
        b, n = _zip_lengths_finite_equal(tail(is))
        return (b && (n === nothing || n == m), m)
    end
end
_zip_lengths_finite_equal(is::Tuple{}) = (true, nothing)
size(z::Zip) = _promote_tuple_shape(Base.map(size, z.is)...)
axes(z::Zip) = _promote_tuple_shape(Base.map(axes, z.is)...)
_promote_tuple_shape((a,)::Tuple{OneTo}, (b,)::Tuple{OneTo}) = (intersect(a, b),)
_promote_tuple_shape((m,)::Tuple{Integer}, (n,)::Tuple{Integer}) = (min(m, n),)
_promote_tuple_shape(a, b) = promote_shape(a, b)
_promote_tuple_shape(a, b...) = _promote_tuple_shape(a, _promote_tuple_shape(b...))
_promote_tuple_shape(a) = a
# bind the tuple length `N` as a static parameter: `fieldtypes` needs an
# egality-pinned `Is` to fold, while the sparam binds through `==` (#61323).
# NOTE: an indefinite-length `Is` (e.g. `Tuple{Vararg{Vector{Int}}}`) matches
# no `N`, so type-level queries on such (necessarily abstract) `Zip`/`Product`
# types skip these methods and fall back to the generic trait defaults (they
# used to raise a TypeError from `_counttuple`)
eltype(::Type{Zip{Is}}) where {N, Is<:Tuple{Vararg{Any, N}}} = TupleOrBottom(ntuple(n -> eltype(fieldtype(Is, n)), N)...)
#eltype(::Type{Zip{Tuple{}}}) = Tuple{}
#eltype(::Type{Zip{Tuple{A}}}) where {A} = Tuple{eltype(A)}
#eltype(::Type{Zip{Tuple{A, B}}}) where {A, B} = Tuple{eltype(A), eltype(B)}

@inline isdone(z::Zip) = _zip_any_isdone(z.is, Base.map(_ -> (), z.is))
@inline isdone(z::Zip, ss) = _over(z) || _unless(_unsure, _ask(z, ss), z, ss)

@inline function _zip_any_isdone(is::Tuple, ss::Tuple)
    d1 = _ask(is[1], ss[1]...)
    d1 === true && return true
    return d1 | _zip_any_isdone(tail(is), tail(ss))
end
@inline _zip_any_isdone(::Tuple{}, ::Tuple{}) = false

# What zip and product ask. The answer also sets the order in which zip iterates, so
# it stays as it was: a cycle says `false` and comes last, else an element of
# another input would be lost, and enumerate asks no stream, which could wait although
# another input has ended (provisional, crutcher/verne#3614).
_ask(x, state...) = isdone(x, state...)

@propagate_inbounds iterate(z::Zip) = _zip_iterate_all(z.is, Base.map(_ -> (), z.is))
@propagate_inbounds iterate(z::Zip, ss) = _zip_iterate_all(z.is, Base.map(tuple, ss))

# This first queries isdone from every iterator. If any gives true, it immediately returns
# nothing. It then iterates all those where isdone returned missing, afterwards all those
# it returned false, again terminating immediately if any iterator is exhausted.
# Passes are selected by value, so an isdone inferred as Union{Bool,Missing}
# (e.g. Take of a range) stays type-stable.
@propagate_inbounds function _zip_iterate_all(is, ss)
    d, ds = _zip_isdone(is, ss)
    d && _may_refill(is) && ((d, ds) = _zip_isdone(is, ss, _ask_all))
    (d || !_zip_all(_read_last, is) && _zip_ended(is, ss) || _alone(_over, is)) && return nothing
    if _zip_all_missing(ds)
        xs = _zip_iterate_in_order(is, ss)
    else
        xs1 = _zip_iterate_unknown(is, ss, ds)
        xs1 === nothing && return nothing
        xs = _zip_iterate_rest(is, ss, xs1)
    end
    xs === nothing && return nothing
    return (Base.map(first, xs), Base.map(last, xs))
end

_zip_all_missing(ds::Tuple) = ds[1] === missing && _zip_all_missing(tail(ds))
_zip_all_missing(::Tuple{}) = true

@propagate_inbounds function _zip_iterate_in_order(is::Tuple, ss::Tuple)
    x = iterate(is[1], ss[1]...)
    x === nothing && return nothing
    y = _zip_iterate_in_order(tail(is), tail(ss))
    y === nothing && return nothing
    return (x, y...)
end
_zip_iterate_in_order(::Tuple{}, ::Tuple{}) = ()

struct _ZipSkip end

# Returns a nested (x, rest) list: splatting a tuple whose element types are
# Unions lowers to Core._apply_iterate, which allocates.
@propagate_inbounds function _zip_iterate_unknown(is::Tuple, ss::Tuple, ds::Tuple)
    x = ds[1] === missing ? iterate(is[1], ss[1]...) : _ZipSkip()
    x === nothing && return nothing
    y = _zip_iterate_unknown(tail(is), tail(ss), tail(ds))
    y === nothing && return nothing
    return (x, y)
end
_zip_iterate_unknown(::Tuple{}, ::Tuple{}, ::Tuple{}) = ()

@propagate_inbounds function _zip_iterate_rest(is::Tuple, ss::Tuple, xs::Tuple)
    x = xs[1] isa _ZipSkip ? iterate(is[1], ss[1]...) : xs[1]
    x === nothing && return nothing
    y = _zip_iterate_rest(tail(is), tail(ss), xs[2])
    y === nothing && return nothing
    return (x, y...)
end
_zip_iterate_rest(::Tuple{}, ::Tuple{}, ::Tuple{}) = ()

function _zip_isdone(is::Tuple, ss::Tuple, ask=_ask)
    d = ask(is[1], ss[1]...)
    d´, ds = _zip_isdone(tail(is), tail(ss), ask)
    return (d === true || d´, (d, ds...))
end
_zip_isdone(::Tuple{}, ::Tuple{}, ask=_ask) = (false, ())

IteratorSize(::Type{Zip{Is}}) where {N, Is<:Tuple{Vararg{Any, N}}} = zip_iteratorsize(ntuple(n -> _joint_size(fieldtype(Is, n)), N)...)
IteratorEltype(::Type{Zip{Is}}) where {N, Is<:Tuple{Vararg{Any, N}}} = zip_iteratoreltype(ntuple(n -> IteratorEltype(fieldtype(Is, n)), N)...)

zip_iteratorsize() = IsInfinite()
zip_iteratorsize(I) = I
zip_iteratorsize(a, b) = and_iteratorsize(a,b) # as `and_iteratorsize` but inherit `Union{HasLength,IsInfinite}` of the shorter iterator
zip_iteratorsize(::HasLength, ::IsInfinite) = HasLength()
zip_iteratorsize(::HasShape, ::IsInfinite) = HasLength()
zip_iteratorsize(a::IsInfinite, b) = zip_iteratorsize(b,a)
zip_iteratorsize(a::IsInfinite, b::IsInfinite) = IsInfinite()
zip_iteratorsize(a, b, tail...) = zip_iteratorsize(a, zip_iteratorsize(b, tail...))

zip_iteratoreltype() = HasEltype()
zip_iteratoreltype(a) = a
zip_iteratoreltype(a, tail...) = and_iteratoreltype(a, zip_iteratoreltype(tail...))

# A cycle isn't asked whether it is empty before the first input is read
# (provisional, crutcher/verne#3427).
last(z::Zip) = Base._may_stop_early(z) && Base.haslength(z) && !_still(z) ? _typed_row(z.is, _last_row(z)[2]) : nth(z, length(z))

function reverse(z::Zip)
    if !first(_zip_lengths_finite_equal(z.is))
        throw(ArgumentError("Cannot reverse zipped iterators of unknown, infinite, or unequal lengths"))
    end
    Zip(Base.map(reverse, z.is))
end

# filter

struct Filter{F,I}
    flt::F
    itr::I
end

"""
    Iterators.filter(flt, itr)

Given a predicate function `flt` and an iterable object `itr`, return an
iterable object which upon iteration yields the elements `x` of `itr` that
satisfy `flt(x)`. The order of the original iterator is preserved.

This function is *lazy*; that is, it is guaranteed to return in ``Θ(1)`` time
and use ``Θ(1)`` additional space, and `flt` will not be called by an
invocation of `filter`. Calls to `flt` will be made when iterating over the
returned iterable object. These calls are not cached and repeated calls will be
made when reiterating.

!!! warning
    Subsequent *lazy* transformations on the iterator returned from `filter`, such
    as those performed by `Iterators.reverse` or `cycle`, will also delay calls to `flt`
    until collecting or iterating over the returned iterable object. If the filter
    predicate is nondeterministic or its return values depend on the order of iteration
    over the elements of `itr`, composition with lazy transformations may result in
    surprising behavior. If this is undesirable, either ensure that `flt` is a pure
    function or collect intermediate `filter` iterators before further transformations.

See [`Base.filter`](@ref) for an eager implementation of filtering for arrays.

# Examples
```jldoctest
julia> f = Iterators.filter(isodd, [1, 2, 3, 4, 5])
Base.Iterators.Filter{typeof(isodd), Vector{Int64}}(isodd, [1, 2, 3, 4, 5])

julia> foreach(println, f)
1
3
5

julia> [x for x in [1, 2, 3, 4, 5] if isodd(x)]  # collects a generator over Iterators.filter
3-element Vector{Int64}:
 1
 3
 5
```
"""
filter(flt, itr) = Filter(flt, itr)

function iterate(f::Filter, state...)
    y = iterate(f.itr, state...)
    while y !== nothing
        v, s = y
        if f.flt(v)
            if y isa Tuple{Any,Any}
                return (v, s) # incorporate type information that may be improved by user-provided `f.flt`
            else
                return y
            end
        end
        y = iterate(f.itr, s)
    end
    nothing
end

eltype(::Type{Filter{F,I}}) where {F,I} = eltype(I)
IteratorEltype(::Type{Filter{F,I}}) where {F,I} = IteratorEltype(I)
IteratorSize(::Type{<:Filter}) = SizeUnknown()

reverse(f::Filter) = Filter(f.flt, reverse(f.itr))
last(f::Filter) = first(reverse(f))

# Accumulate -- partial reductions of a function over an iterator

struct Accumulate{F,I,T}
    f::F
    itr::I
    init::T
end

"""
    Iterators.accumulate(f, itr; [init])

Given a 2-argument function `f` and an iterator `itr`, return a new
iterator that successively applies `f` to the previous value and the
next element of `itr`.

This is effectively a lazy version of [`Base.accumulate`](@ref).

!!! compat "Julia 1.5"
    Keyword argument `init` is added in Julia 1.5.

# Examples
```jldoctest
julia> a = Iterators.accumulate(+, [1,2,3,4]);

julia> foreach(println, a)
1
3
6
10

julia> b = Iterators.accumulate(/, (2, 5, 2, 5); init = 100);

julia> collect(b)
4-element Vector{Float64}:
 50.0
 10.0
  5.0
  1.0
```
"""
accumulate(f, itr; init = Base._InitialValue()) = Accumulate(f, itr, init)

function iterate(itr::Accumulate)
    state = iterate(itr.itr)
    if state === nothing
        return nothing
    end
    val = Base.BottomRF(itr.f)(itr.init, state[1])
    return (val, (val, state[2]))
end

function iterate(itr::Accumulate, state)
    nxt = iterate(itr.itr, state[2])
    if nxt === nothing
        return nothing
    end
    val = itr.f(state[1], nxt[1])
    return (val, (val, nxt[2]))
end

length(itr::Accumulate) = length(itr.itr)
size(itr::Accumulate) = size(itr.itr)
isdone(itr::Accumulate) = _known(_told(itr.itr)) # provisional, crutcher/verne#3614
isdone(itr::Accumulate, state::Tuple{Any,Any}) = _known(_told(itr.itr, state[2]))

IteratorSize(::Type{<:Accumulate{<:Any,I}}) where {I} = IteratorSize(I)
IteratorEltype(::Type{<:Accumulate}) = EltypeUnknown()

# Rest -- iterate starting at the given state

struct Rest{I,S}
    itr::I
    st::S
end

"""
    rest(iter, state)

An iterator that yields the same elements as `iter`, but starting at the given `state`, which
must be a state obtainable via a sequence of one or more calls to `iterate(iter[, state])`

See also: [`Iterators.drop`](@ref), [`Iterators.peel`](@ref), [`Base.rest`](@ref).

# Examples
```jldoctest
julia> iter = [1,2,3,4];

julia> val, state = iterate(iter)
(1, 2)

julia> collect(Iterators.rest(iter, state))
3-element Vector{Int64}:
 2
 3
 4
```
"""
rest(itr,state) = Rest(itr,state)
rest(itr::Rest,state) = Rest(itr.itr,state)
rest(itr) = itr

"""
    peel(iter)

Returns the first element and an iterator over the remaining elements.

If the iterator is empty return `nothing` (like `iterate`).

!!! compat "Julia 1.7"
    Prior versions throw a BoundsError if the iterator is empty.

See also: [`Iterators.drop`](@ref), [`Iterators.take`](@ref).

# Examples
```jldoctest
julia> (a, rest) = Iterators.peel("abc");

julia> a
'a': ASCII/Unicode U+0061 (category Ll: Letter, lowercase)

julia> collect(rest)
2-element Vector{Char}:
 'b': ASCII/Unicode U+0062 (category Ll: Letter, lowercase)
 'c': ASCII/Unicode U+0063 (category Ll: Letter, lowercase)
```
"""
function peel(itr)
    y = iterate(itr)
    y === nothing && return y
    val, s = y
    val, rest(itr, s)
end

@propagate_inbounds iterate(i::Rest, st=i.st) = iterate(i.itr, st)
isdone(i::Rest, st=i.st) = isdone(i.itr, st)

eltype(::Type{<:Rest{I}}) where {I} = eltype(I)
IteratorEltype(::Type{<:Rest{I}}) where {I} = IteratorEltype(I)
rest_iteratorsize(a) = SizeUnknown()
rest_iteratorsize(::IsInfinite) = IsInfinite()
IteratorSize(::Type{<:Rest{I}}) where {I} = rest_iteratorsize(IteratorSize(I))

# Count -- infinite counting

struct Count{T,S}
    start::T
    step::S
end

"""
    countfrom(start=1, step=1)

An iterator that counts forever, starting at `start` and incrementing by `step`.

# Examples
```jldoctest
julia> for v in Iterators.countfrom(5, 2)
           v > 10 && break
           println(v)
       end
5
7
9
```
"""
countfrom(start::T, step::S) where {T,S} = Count{typeof(start+step),S}(start, step)
countfrom(start::Number, step::Number)   = Count(promote(start, step)...)
countfrom(start::Bool, step::Bool)       = Count{Int,Bool}(start, step) # `true + true` is an `Int`
countfrom(start::Bool)                   = countfrom(start, true)
countfrom(start)                         = Count(start, oneunit(start))
countfrom()                              = Count(1, 1)


eltype(::Type{<:Count{T}}) where {T} = T

iterate(it::Count, state=it.start) = (state, state + it.step)

IteratorSize(::Type{<:Count}) = IsInfinite()

# Take -- iterate through the first n elements

struct Take{I}
    xs::I
    n::Int
    function Take(xs::I, n::Integer) where {I}
        n < 0 && throw(ArgumentError("Take length must be non-negative"))
        return new{I}(xs, n)
    end
end

"""
    take(iter, n)

An iterator that generates at most the first `n` elements of `iter`.

See also: [`drop`](@ref Iterators.drop), [`peel`](@ref Iterators.peel), [`first`](@ref), [`Base.take!`](@ref).

# Examples
```jldoctest
julia> a = 1:2:11
1:2:11

julia> collect(a)
6-element Vector{Int64}:
  1
  3
  5
  7
  9
 11

julia> collect(Iterators.take(a,3))
3-element Vector{Int64}:
 1
 3
 5
```
"""
take(xs, n::Integer) = Take(xs, Int(n))
take(xs::Take, n::Integer) = Take(xs.xs, min(Int(n), xs.n))

eltype(::Type{Take{I}}) where {I} = eltype(I)
IteratorEltype(::Type{Take{I}}) where {I} = IteratorEltype(I)
take_iteratorsize(a) = HasLength()
take_iteratorsize(::SizeUnknown) = SizeUnknown()
IteratorSize(::Type{Take{I}}) where {I} = take_iteratorsize(_joint_size(I))
function length(t::Take)
    S = _joint_size(typeof(t.xs))
    # The type of a product or a cycle can't say that nothing comes.
    S isa IsInfinite && _known_empty(t.xs) && return 0
    return _min_length(t.xs, 1:t.n, S, HasLength())
end
function length(t::Take{<:_WordRange})
    k = length(t.xs)
    # The bound is an Int, so it fits within any wrapped range.
    return min(_wrapped_length(t.xs, k) ? typeof(k)(t.n) : k, t.n)
end
isdone(t::Take) = t.n <= 0 || isdone(t.xs)
isdone(t::Take, state) = state[1] <= 0 ? true : isdone(t.xs, tail(state)...)

@propagate_inbounds function iterate(it::Take, state=(it.n,))
    n, rest = state[1], tail(state)
    n <= 0 && return nothing
    y = iterate(it.xs, rest...)
    y === nothing && return nothing
    return y[1], (n - 1, y[2])
end

# Drop -- iterator through all but the first n elements

struct Drop{I}
    xs::I
    n::Int
    function Drop(xs::I, n::Integer) where {I}
        n < 0 && throw(ArgumentError("Drop length must be non-negative"))
        return new{I}(xs, n)
    end
end

"""
    drop(iter, n)

An iterator that generates all but the first `n` elements of `iter`.

# Examples
```jldoctest
julia> a = 1:2:11
1:2:11

julia> collect(a)
6-element Vector{Int64}:
  1
  3
  5
  7
  9
 11

julia> collect(Iterators.drop(a,4))
2-element Vector{Int64}:
  9
 11
```
"""
drop(xs, n::Integer) = Drop(xs, Int(n))
drop(xs::Take, n::Integer) = Take(drop(xs.xs, Int(n)), max(0, xs.n - Int(n)))
function drop(xs::Drop, n::Integer)
    m = Int(n)
    # check this here, since the sum can be non-negative even if `m` is negative
    m < 0 && throw(ArgumentError("Drop length must be non-negative"))
    if m > typemax(Int) - xs.n
        # Saturation only works when the whole input fits in Int, or if its length isn't known.
        if Base.haslength(xs.xs)
            len = length(xs.xs)
            # Expose the common case to inference before comparing wider lengths.
            len isa Int || len <= typemax(Int) || return Drop(xs, m)
        end
        # Nobody gets to the end of so many elements one by one.
        return Drop(xs.xs, typemax(Int))
    end
    return Drop(xs.xs, m + xs.n)
end

eltype(::Type{Drop{I}}) where {I} = eltype(I)
IteratorEltype(::Type{Drop{I}}) where {I} = IteratorEltype(I)
drop_iteratorsize(::SizeUnknown) = SizeUnknown()
drop_iteratorsize(::Union{HasShape, HasLength}) = HasLength()
drop_iteratorsize(::IsInfinite) = IsInfinite()
IteratorSize(::Type{Drop{I}}) where {I} = drop_iteratorsize(IteratorSize(I))
length(d::Drop) = _diff_length(d.xs, 1:d.n, IteratorSize(d.xs), HasLength())

function iterate(it::Drop)
    y = iterate(it.xs)
    for _ in 1:it.n
        y === nothing && return y
        y = iterate(it.xs, y[2])
    end
    y
end
iterate(it::Drop, state) = iterate(it.xs, state)
isdone(it::Drop, state) = isdone(it.xs, state)


# takewhile

struct TakeWhile{I,P<:Function}
    pred::P
    xs::I
end

"""
    takewhile(pred, iter)

An iterator that generates elements from `iter` as long as predicate `pred` is true,
afterwards, drops every element.

!!! compat "Julia 1.4"
    This function requires at least Julia 1.4.

# Examples

```jldoctest
julia> s = collect(1:5)
5-element Vector{Int64}:
 1
 2
 3
 4
 5

julia> collect(Iterators.takewhile(<(3),s))
2-element Vector{Int64}:
 1
 2
```
"""
takewhile(pred,xs) = TakeWhile(pred,xs)

function iterate(ibl::TakeWhile, itr...)
    y = iterate(ibl.xs,itr...)
    y === nothing && return nothing
    ibl.pred(y[1]) || return nothing
    y
end

IteratorSize(::Type{<:TakeWhile}) = SizeUnknown()
eltype(::Type{TakeWhile{I,P}} where P) where {I} = eltype(I)
IteratorEltype(::Type{TakeWhile{I, P}} where P) where {I} = IteratorEltype(I)


# dropwhile

struct DropWhile{I,P<:Function}
    pred::P
    xs::I
end

"""
    dropwhile(pred, iter)

An iterator that drops elements from `iter` as long as predicate `pred` is true,
afterwards, returns every element.

!!! compat "Julia 1.4"
    This function requires at least Julia 1.4.

# Examples

```jldoctest
julia> s = collect(1:5)
5-element Vector{Int64}:
 1
 2
 3
 4
 5

julia> collect(Iterators.dropwhile(<(3),s))
3-element Vector{Int64}:
 3
 4
 5
```
"""
dropwhile(pred,itr) = DropWhile(pred,itr)

iterate(ibl::DropWhile,itr) = iterate(ibl.xs, itr)
function iterate(ibl::DropWhile)
    y = iterate(ibl.xs)
    while y !== nothing
        ibl.pred(y[1]) || break
        y = iterate(ibl.xs,y[2])
    end
    y
end

IteratorSize(::Type{<:DropWhile}) = SizeUnknown()
eltype(::Type{DropWhile{I,P}}) where {I,P} = eltype(I)
IteratorEltype(::Type{DropWhile{I,P}}) where {I,P} = IteratorEltype(I)

"""
    findeach(f, it)
    findeach(it)

An iterator that generates every key from the key/value pairs of `pairs(it)`,
where `f(value)` returns `true`.

If `f` is not specified, default to `identity`.

`Iterators.findeach` is the lazy equivalent of `findall`.

!!! compat "Julia 1.13"
    `findeach` requires at least Julia 1.13.

# Examples
```jldoctest
julia> collect(Iterators.findeach(isodd, Dict(2 => 3, 3 => 2)))
1-element Vector{Int64}:
 2

julia> only(Iterators.findeach(==(1), [3,6,2,1]))
4
```
"""
findeach(f, it) = (k for (k, v) in pairs(it) if f(v))

findeach(it) = findeach(identity, it)


# Cycle an iterator forever

struct Cycle{I}
    xs::I
end

"""
    cycle(iter[, n::Int])

An iterator that cycles through `iter` forever.
If `n` is specified, then it cycles through `iter` that many times.
When `iter` is empty, so are `cycle(iter)` and `cycle(iter, n)`.

`Iterators.cycle(iter, n)` is the lazy equivalent of [`Base.repeat`](@ref)`(vector, n)`,
while [`Iterators.repeated`](@ref)`(iter, n)` is the lazy [`Base.fill`](@ref)`(item, n)`.

!!! compat "Julia 1.11"
    The method `cycle(iter, n)` was added in Julia 1.11.

# Examples
```jldoctest
julia> for (i, v) in enumerate(Iterators.cycle("hello"))
           print(v)
           i > 10 && break
       end
hellohelloh

julia> foreach(print, Iterators.cycle(['j', 'u', 'l', 'i', 'a'], 3))
juliajuliajulia

julia> repeat([1,2,3], 4) == collect(Iterators.cycle([1,2,3], 4))
true

julia> fill([1,2,3], 4) == collect(Iterators.repeated([1,2,3], 4))
true
```
"""
cycle(xs) = Cycle(xs)
cycle(xs, n::Integer) = flatten(repeated(xs, n))

eltype(::Type{Cycle{I}}) where {I} = eltype(I)
IteratorEltype(::Type{Cycle{I}}) where {I} = IteratorEltype(I)
# A cycle ends if its iterator is empty, or becomes empty, and the type doesn't say that.
# provisional, crutcher/verne#3427, after JuliaLang/julia#54187
IteratorSize(::Type{Cycle{I}}) where {I} = cycle_iteratorsize(IteratorSize(I))
cycle_iteratorsize(::Union{IsInfinite,HasShape{0}}) = IsInfinite()
cycle_iteratorsize(::IteratorSize) = SizeUnknown()

# The size that an iterator contributes where another one bounds it, as in `zip`,
# `take` and `product`. There a cycle counts as infinite, and `length` looks whether it is empty.
_joint_size(::Type{T}) where {T} = IteratorSize(T)
_joint_size(::Type{Union{}}) = IteratorSize(Union{})
_joint_size(::Type{<:Cycle}) = IsInfinite()
_joint_size(::Type{Reverse{I}}) where {I} = _joint_size(I)
_joint_size(::Type{Enumerate{I}}) where {I} = _joint_size(I)
_joint_size(::Type{Generator{I,F}}) where {I,F} = _joint_size(I)
_joint_size(::Type{<:Accumulate{<:Any,I}}) where {I} = _joint_size(I)
_joint_size(::Type{<:Rest{I}}) where {I} = rest_iteratorsize(_joint_size(I))
_joint_size(::Type{Drop{I}}) where {I} = drop_iteratorsize(_joint_size(I))

# A finite consumer cannot assume the cycle has even one element. Avoid
# counting ranges or products: length can wrap to zero or overflow.
_cycle_empty(it::Cycle) = _known_empty(it.xs)
# Only what Base knows is asked. Another type may lack `length`, though its size says otherwise.
# There a cycle counts as infinite.
function _known_empty(xs)
    _countable(xs) || return _emptied(xs) === true
    return Base.haslength(xs) ? length(xs) == 0 : _surely_done(xs)
end
# A length never waits for a stream: it is 0 only if the end is already known (provisional, crutcher/verne#3885).
_surely_done(xs) = isdone(xs) === true
_countable(xs) = _still(xs) || xs isa Union{AbstractArray,Pair,Base.Ref,Core.SimpleVector,Base.ExponentialBackOff} ||
    _only_once(typeof(xs))
# An array may lack a usable `length`, or a `size`, but not both and the `axes`. That of a wide range can wrap.
_known_empty(xs::AbstractArray) = xs isa Union{AbstractRange,Base.CartesianIndices} ? isempty(xs) : any(isempty, axes(xs))
_has_at_most(xs::AbstractArray, n) = _known_empty(xs) || n > 0 && _lengths_at_most(Base.map(length, axes(xs)), n)
# The product of the lengths can overflow.
_lengths_at_most(ls::Tuple, n) = ls[1] <= n && _lengths_at_most(tail(ls), Base.div(n, ls[1]))
_lengths_at_most(::Tuple{}, n) = true
_array_length(xs) = xs isa AbstractArray ? Base.prod(Base.map(length, axes(xs))) : length(xs)
_known_empty(xs::Union{Enumerate,Reverse,Accumulate}) = _known_empty(xs.itr)
_known_empty(xs::Generator) = _known_empty(xs.iter)
_known_empty(xs::Pairs) = _known_empty(keys(xs))
_known_empty(xs::Zip) = any(_known_empty, xs.is)
# A nested cycle or a repeated inner iterator may have no usable length.
_noncounting_empty(xs) = _countable(xs) && _surely_done(xs)
_noncounting_empty(xs::Union{AbstractArray,Tuple,AbstractString}) = isempty(xs)
_known_empty(xs::Cycle) = _noncounting_empty(xs.xs)
_known_empty(xs::Take) = xs.n == 0 || _known_empty(xs.xs)
_known_empty(xs::Take{<:Cycle}) = xs.n == 0 || _cycle_empty(xs.xs)
_known_empty(xs::Drop) = _known_empty(xs.xs) || Base.haslength(xs) && _has_at_most(xs.xs, xs.n)

# A dropped input is empty when its size does not exceed the skip count.
# Pass this bound through wrappers without materializing the full size.
_has_at_most(xs, n) = n == 0 || !_countable(xs) ? _known_empty(xs) : Base.haslength(xs) && length(xs) <= n
# Whether a `take` allows at most `n` elements, whatever is in it. This reads nothing.
_capped(xs, n) = false
_capped(xs::Take, n) = xs.n <= n
_capped(xs::Generator, n) = _capped(xs.iter, n)
_capped(xs::Zip, n) = Base.any(x -> _capped(x, n), xs.is)
_capped(xs::_WordRange, n) = _has_at_most(xs, n)
_has_at_most(xs::Union{Enumerate,Reverse,Accumulate}, n) = _has_at_most(xs.itr, n)
_has_at_most(xs::Generator, n) = _has_at_most(xs.iter, n)
_has_at_most(xs::Cycle, n) = _cycle_empty(xs)
_has_at_most(xs::Zip, n) = any(x -> (x isa Cycle || Base.haslength(x)) && _has_at_most(x, n), xs.is)
_has_at_most(xs::Take, n) = xs.n <= n || _has_at_most(xs.xs, n)
_has_at_most(xs::Drop, n) = Base.haslength(xs) && _has_at_most(xs.xs, n > typemax(Int) - xs.n ? typemax(Int) : n + xs.n)
function _has_at_most(xs::Base.OrdinalRange{<:Base.BitInteger}, n)
    # A nonempty integer range with a nonpositive wrapped length is
    # longer than any Int drop count.
    return isempty(xs) || 0 < length(xs) <= n
end

length(t::Take{<:Cycle}) = _known_empty(t) ? 0 : t.n

iterate(it::Cycle) = iterate(it.xs)
isdone(it::Cycle) = isdone(it.xs)
# At the end of `it.xs` a new start decides. An element has been given, so there is always
# a next one if `it.xs` can be read again. It is `missing` where nobody can tell
# (provisional, crutcher/verne#3614).
function isdone(it::Cycle, state)
    d = _told(it, state)
    return _known(d === missing && _again(it.xs, state, false) ? _emptied(it.xs) : d)
end
function iterate(it::Cycle, state)
    y = iterate(it.xs, state)
    y === nothing && return iterate(it)
    y
end

reverse(it::Cycle) = Cycle(reverse(it.xs))
last(it::Cycle) = Base._lastelt(it.xs)


# Repeated - repeat an object infinitely many times

struct Repeated{O}
    x::O
end
repeated(x) = Repeated(x)

"""
    repeated(x[, n::Int])

An iterator that generates the value `x` forever. If `n` is specified, generates `x` that
many times (equivalent to `take(repeated(x), n)`).

See also [`fill`](@ref Base.fill), and compare [`Iterators.cycle`](@ref).

# Examples
```jldoctest
julia> a = Iterators.repeated([1 2], 4);

julia> collect(a)
4-element Vector{Matrix{Int64}}:
 [1 2]
 [1 2]
 [1 2]
 [1 2]

julia> ans == fill([1 2], 4)
true

julia> Iterators.cycle([1 2], 4) |> collect |> println
[1, 2, 1, 2, 1, 2, 1, 2]
```
"""
repeated(x, n::Integer) = take(repeated(x), Int(n))

eltype(::Type{Repeated{O}}) where {O} = O

iterate(it::Repeated, state...) = (it.x, nothing)

IteratorSize(::Type{<:Repeated}) = IsInfinite()
IteratorEltype(::Type{<:Repeated}) = HasEltype()

reverse(it::Union{Repeated,Take{<:Repeated}}) = it
last(it::Union{Repeated,Take{<:Repeated}}) = first(it)

# Product -- cartesian product of iterators
struct ProductIterator{T<:Tuple}
    iterators::T
end

"""
    product(iters...)

Return an iterator over the product of several iterators. Each generated element is
a tuple whose `i`th element comes from the `i`th argument iterator. The first iterator
changes the fastest.

See also: [`zip`](@ref), [`Iterators.flatten`](@ref).

# Examples
```jldoctest
julia> collect(Iterators.product(1:2, 3:5))
2×3 Matrix{Tuple{Int64, Int64}}:
 (1, 3)  (1, 4)  (1, 5)
 (2, 3)  (2, 4)  (2, 5)

julia> ans == [(x,y) for x in 1:2, y in 3:5]  # collects a generator involving Iterators.product
true
```
"""
product(iters...) = ProductIterator(iters)

IteratorSize(::Type{ProductIterator{Tuple{}}}) = HasShape{0}()
IteratorSize(::Type{ProductIterator{T}}) where {N, T<:Tuple{Vararg{Any, N}}} =
    prod_iteratorsize(ntuple(n -> _joint_size(fieldtype(T, n)), N)..., HasShape{0}())

prod_iteratorsize() = HasShape{0}()
prod_iteratorsize(I) = I

prod_iteratorsize(::HasLength, ::HasLength) = HasShape{2}()
prod_iteratorsize(::HasLength, ::HasShape{N}) where {N} = HasShape{N+1}()
prod_iteratorsize(::HasShape{N}, ::HasLength) where {N} = HasShape{N+1}()
prod_iteratorsize(::HasShape{M}, ::HasShape{N}) where {M,N} = HasShape{M+N}()

# products can have an infinite iterator
prod_iteratorsize(::IsInfinite, ::IsInfinite) = IsInfinite()
prod_iteratorsize(a, ::IsInfinite) = IsInfinite()
prod_iteratorsize(::IsInfinite, b) = IsInfinite()
prod_iteratorsize(a, b) = SizeUnknown()
prod_iteratorsize(a, b, tail...) = prod_iteratorsize(a, prod_iteratorsize(b, tail...))

size(P::ProductIterator) = _asks_none(P) ? _axes_lengths(axes(P)) : _prod_size(P.iterators)
_axes_lengths(::Tuple{}) = ()
_axes_lengths(t::Tuple) = (length(t[1]), _axes_lengths(tail(t))...)
# Whether another factor may fill a cycle, as in `length(::Zip)`.
_asks_none(P) = Base._may_stop_early(P) && _moving(P.iterators) > 0
function size(itr::Union{ProductIterator,Generator,Enumerate,Reverse,Pairs,Zip,Accumulate}, dim::Integer)
    s = size(itr)
    return dim <= length(s) ? s[dim] : 1
end
_prod_size(::Tuple{}) = ()
_prod_size(t::Tuple) = (_prod_size1(t[1], IteratorSize(t[1]))..., _prod_size(tail(t))...)
_prod_size1(a, ::HasShape)  = size(a)
_prod_size1(a, ::HasLength) = (length(a),)
_prod_size1(a, A) =
    throw(ArgumentError(LazyString("Cannot compute size for object of type ", typeof(a))))

axes(P::ProductIterator) = _asks_none(P) ? _open_axes(P.iterators, _zip_any_empty(P.iterators) ? 2 : _moving(P.iterators))::Tuple :
    _prod_indices(P.iterators)
_prod_indices(::Tuple{}) = ()
_prod_indices(t::Tuple) = (_prod_axes1(t[1], IteratorSize(t[1]))..., _prod_indices(tail(t))...)
_prod_axes1(a, ::HasShape)  = axes(a)
_prod_axes1(a, ::HasLength) = (OneTo(length(a)),)
_prod_axes1(a, A) =
    throw(ArgumentError(LazyString("Cannot compute indices for object of type ", typeof(a))))

ndims(p::ProductIterator) = length(axes(p))
length(P::ProductIterator) = reduce(checked_mul, size(P); init=1)

# Compare before narrowing. All these iterators have Int lengths and standard
# axes. A count above typemax(Int) need only sort after every possible bound.
# A package can specialize IteratorSize or product length on its element type.
# Leave such vectors to the generic zip methods.
const _ZipVector = Union{UnitRange{Int},Base.StepRange{Int,Int},OneTo{Int},Vector{Any},
                         Vector{<:Union{Base.BitInteger,Base.IEEEFloat,Bool,Char,String,Symbol}}}
const _ZipFactor = Union{_ZipVector,ProductIterator{<:Tuple{Vararg{_ZipVector}}}}
const _ZipLine = Union{_ZipVector,ProductIterator{<:Tuple{_ZipVector}}}
function _zip_count(x, n=length(x))
    return _wrapped_length(x, n) ? typemax(UInt) : Base.unsigned(n)
end
_zip_count(p::ProductIterator) = _zip_count(p.iterators)
_zip_count(::Tuple{}) = UInt(1)
# Product lengths use the sizes of their factors. Zip consults its
# iterators from right to left. Reuse any shapes already requested.
function _zip_count(is::Tuple)
    x = is[1]
    n, overflow = Checked.mul_with_overflow(_zip_count(x, first(size(x))), _zip_count(tail(is)))
    return overflow ? typemax(UInt) : n
end
_zip_smallest(is) = min(_zip_smallest(tail(is)), _zip_count(is[1]))
_zip_smallest(::Tuple{}) = typemax(UInt)

_zip_axis_count(x, (n,)) = _zip_count(x, n isa OneTo ? length(n) : n)
_zip_axis_count(x::ProductIterator, sh) = _zip_axis_count(first(x.iterators), sh)
_zip_smallest(is, sh) = min(_zip_axis_count(is[1], sh[1]), _zip_smallest(tail(is), tail(sh)))
_zip_smallest(::Tuple{}, ::Tuple{}) = typemax(UInt)
@inline function _zip_shape(f, z)
    shapes = Base.map(f, z.is)
    shape = _promote_tuple_shape(shapes...)
    # Keep ordinary array maps small enough to inline into their callers.
    z.is isa Tuple{Vararg{Union{Vector,OneTo{Int}}}} && return shape
    if f === size ? first(shape) <= 0 : shape === (OneTo(0),)
        n = _zip_smallest(z.is, shapes)
        n <= typemax(Int) && return (f === size ? Base.signed(n) : OneTo(Base.signed(n)),)
    end
    return shape
end
function length(z::Zip{<:Tuple{_ZipFactor,_ZipFactor,Vararg{_ZipFactor}}})
    n = _zip_smallest(z.is)
    # If even the minimum is too large, retain the existing overflow behaviour.
    return n > typemax(Int) ? _zip_min_length(z.is) : Base.signed(n)
end
size(z::Zip{<:Tuple{_ZipLine,_ZipLine,Vararg{_ZipLine}}}) = _zip_shape(size, z)
axes(z::Zip{<:Tuple{_ZipLine,_ZipLine,Vararg{_ZipLine}}}) = _zip_shape(axes, z)

IteratorEltype(::Type{ProductIterator{Tuple{}}}) = HasEltype()
IteratorEltype(::Type{ProductIterator{Tuple{I}}}) where {I} = IteratorEltype(I)

function IteratorEltype(::Type{ProductIterator{T}}) where {N, T<:Tuple{Vararg{Any, N}}}
    E = ntuple(n -> IteratorEltype(fieldtype(T, n)), N)
    any(I -> I == EltypeUnknown(), E) && return EltypeUnknown()
    return E[end]
end

eltype(::Type{ProductIterator{I}}) where {I} = _prod_eltype(I)
_prod_eltype(::Type{Tuple{}}) = Tuple{}
_prod_eltype(::Type{I}) where {N, I<:Tuple{Vararg{Any, N}}} = TupleOrBottom(ntuple(n -> eltype(fieldtype(I, n)), N)...)

iterate(::ProductIterator{Tuple{}}) = (), true
iterate(::ProductIterator{Tuple{}}, state) = nothing

@inline isdone(P::ProductIterator) = any(_ask, P.iterators)
_known_empty(xs::ProductIterator) = any(_known_empty, xs.iterators)
function _has_at_most(xs::ProductIterator, n)
    _known_empty(xs) && return true
    n == 0 && return false
    _zip_all(_countable, xs.iterators) || return false
    # No factor is empty. A length is asked only if it is within the bound, since it can overflow.
    return _factors_at_most(xs.iterators, n)
end
_factors_at_most(is::Tuple, n) = _has_at_most(is[1], n) && _factors_at_most(tail(is), Base.div(n, _array_length(is[1])))
_factors_at_most(::Tuple{}, n) = true
@inline _pisdone(::Tuple{}, ::Tuple{}, unsure=nothing) = true
@inline function _pisdone(iters, states, unsure=nothing)
    iter1 = first(iters)
    done1 = _ask(iter1, first(states)[2]) # check step
    done1 === true || # false or missing
        return unsure === nothing ? done1 : _unless(unsure, done1, iter1, first(states)[2])
    # To continue, both restarting this factor and advancing the tail must work.
    return _ask(iter1) | _pisdone(tail(iters), tail(states), unsure)
end
@inline isdone(::ProductIterator{Tuple{}}, states) = true
@inline isdone(P::ProductIterator, states) = _over(P) || _pisdone(P.iterators, states, _unsure)

@inline _piterate() = ()
@inline function _piterate(iter1, rest...)
    next = iterate(iter1)
    next === nothing && return nothing
    restnext = _piterate(rest...)
    restnext === nothing && return nothing
    VS = @default_eltype(iter1)
    next = Pair{VS, typeof(next[2])}(next[1], next[2])
    return (next, restnext...)
end
@inline function iterate(P::ProductIterator)
    isdone(P) === true && return nothing
    _zip_ended(P.iterators, Base.map(_ -> (), P.iterators)) && return nothing
    next = _piterate(P.iterators...)
    next === nothing && return nothing
    return (Base.map(x -> x[1], next), next)
end

@inline _piterate1(::Tuple{}, ::Tuple{}) = nothing
@inline function _piterate1(iters, states)
    iter1 = first(iters)
    state1, restnext... = states
    next = iterate(iter1, state1[2])
    if next === nothing
        _ask(iter1) === true && return nothing
        restnext = _piterate1(tail(iters), restnext)
        restnext === nothing && return nothing
        next = iterate(iter1)
        next === nothing && return nothing
    end
    next = Pair{fieldtype(typeof(state1), 1), typeof(next[2])}(next[1], next[2])
    return (next, restnext...)
end
@inline function iterate(P::ProductIterator, states)
    (_ask(P, states) === true || _over(P)) && return nothing
    next = _piterate1(P.iterators, states)
    next === nothing && return nothing
    return (Base.map(x -> x[1], next), next)
end

reverse(p::ProductIterator) = ProductIterator(Base.map(reverse, p.iterators))
# Only factors before the last have to start again. A stream can give fewer
# elements on the next pass, or none at all. Follow the product's own loop in
# that case, but never start scanning a cycle or an unbounded input for its end.
_walk_product(p::ProductIterator) = _restarts_stream(p.iterators) && _zip_all(_walk_factor, p.iterators)
_restarts_stream(::Union{Tuple{},Tuple{Any}}) = false
_restarts_stream(xs::Tuple) = (_stream_factor(xs[1]) && !_zip_all(_single_factor, tail(xs))) ||
    _restarts_stream(tail(xs))

# A singleton suffix never advances. Preserve the endpoint shortcut so a
# generator need not read elements before the last.
_single_factor(x) = x isa Union{Array,Tuple,NamedTuple,Base.AbstractString,Number,Base.AbstractChar} && length(x) == 1
_single_factor(x::AbstractRange) = Base._has_length_one(x)
_single_factor(x::Generator) = _single_factor(x.iter)
_single_factor(x::Union{Enumerate,Reverse}) = _single_factor(x.itr)
_single_factor(x::ProductIterator) = _zip_all(_single_factor, x.iterators)
_stream_factor(x) = _maybe_once(x)
_stream_factor(x::Union{Enumerate,Filter,Reverse}) = _stream_factor(x.itr)
_stream_factor(x::Generator) = _stream_factor(x.iter)
_stream_factor(x::ProductIterator) = any(_stream_factor, x.iterators)

# Keep a factor's own exception on empty input. An empty part inside
# flatten, however, need not make the factor itself empty.
_walk_factor(x) = _bounded_factor(x) &&
    !(x isa Union{AbstractArray,Tuple,Base.AbstractString} && isempty(x)) &&
    !(_maybe_once(x) && _counted(x) && length(x) == 0)
_bounded_factor(x) = _counted(x) || x isa Base.EachLine && x.stream isa Union{Base.GenericIOBuffer,Base.IOStream}
_bounded_factor(x::Generator) = _bounded_factor(x.iter)
_bounded_factor(x::Union{Enumerate,Filter,Reverse}) = _bounded_factor(x.itr)
_bounded_factor(x::ProductIterator) = _zip_all(_bounded_factor, x.iterators)

function _product_tail(p)
    row = nothing
    for x in p
        row = x
    end
    return row
end

function last(p::ProductIterator)
    _walk_product(p) || return Base.map(Base._lastelt, p.iterators)
    row = _product_tail(p)
    row === nothing && throw(ArgumentError("collection must be non-empty"))
    return row
end

function last(p::ProductIterator, n::Integer)
    n > 0 && _walk_product(p) || return invoke(last, Tuple{Any,Integer}, p, n)
    # Retain at most n rows. Reversing the factors separately has the same
    # problem as taking their endpoints separately.
    r = take(reverse(p), n)
    limit = r.n
    rows = Vector{IteratorEltype(r) isa HasEltype ? eltype(r) : Any}()
    i = 1
    for x in p
        if length(rows) < limit
            Base.push!(rows, x)
        else
            rows[i] = x
            i = i == limit ? 1 : i + 1
        end
    end
    i == 1 || (rows = Base.circshift(rows, 1 - i))
    # Match collect on the reverse iterator, including the type of an empty result.
    IteratorEltype(r) isa HasEltype && return rows
    return Base.reverse!(Base.grow_to!(Vector{@default_eltype(r)}(), reverse(rows)))
end

# The result of a `Generator` may depend on more than its argument, so it isn't here.
_is_rereadable(x::Union{Enumerate,Filter}) = _is_rereadable(x.itr)
_is_rereadable(x::Union{Take,Drop,TakeWhile,DropWhile}) = _is_rereadable(x.xs)

intersect(a::ProductIterator, b::ProductIterator) = ProductIterator(intersect.(a.iterators, b.iterators))

# flatten an iterator of iterators

struct Flatten{I}
    it::I
end

"""
    flatten(iter)

Given an iterator that yields iterators, return an iterator that yields the
elements of those iterators.
Put differently, the elements of the argument iterator are concatenated.

# Examples
```jldoctest
julia> collect(Iterators.flatten((1:2, 8:9)))
4-element Vector{Int64}:
 1
 2
 8
 9

julia> [(x,y) for x in 0:1 for y in 'a':'c']  # collects generators involving Iterators.flatten
6-element Vector{Tuple{Int64, Char}}:
 (0, 'a')
 (0, 'b')
 (0, 'c')
 (1, 'a')
 (1, 'b')
 (1, 'c')
```
"""
flatten(itr) = Flatten(itr)
_stream_factor(x::Flatten{<:Tuple}) = any(_stream_factor, x.it)
_bounded_factor(x::Flatten) = _counted(x) || (x.it isa Union{Tuple,Array} ? _all_inner(_bounded_factor, x.it) :
    x.it isa Base.EachLine && _bounded_factor(x.it))

eltype(::Type{Flatten{I}}) where {I} = eltype(eltype(I))

# For tuples, we statically know the element type of each index, so we can compute
# this at compile time. Like `Zip`'s `eltype`, bind the length `N` as a static
# parameter: `fieldtypes` needs an egality-pinned `I` to fold (#61323).
function eltype(::Type{Flatten{I}}) where {N, I<:Tuple{Vararg{Any, N}}}
    afoldl((T, i) -> promote_typejoin(T, eltype(i)), Union{}, ntuple(n -> fieldtype(I, n), N)...)
end
function eltype(::Type{Flatten{I}}) where {I<:NamedTuple}
    afoldl((T, i) -> promote_typejoin(T, eltype(i)), Union{}, fieldtypes(I)...)
end

IteratorEltype(::Type{Flatten{I}}) where {I} = _flatteneltype(I, IteratorEltype(I))
IteratorEltype(::Type{Flatten{Tuple{}}}) = IteratorEltype(Tuple{})
_flatteneltype(I, ::HasEltype) = IteratorEltype(eltype(I))
_flatteneltype(I, et) = EltypeUnknown()

flatten_iteratorsize(::Union{HasShape, HasLength}, ::Type{Union{}}) = HasLength() # length==0
flatten_iteratorsize(sz::Union{HasShape, HasLength}, ::Type{Union{}}, slurp...) =
    throw(MethodError(flatten_iteratorsize, (sz, Union{}, slurp...)))
flatten_iteratorsize(::Union{HasShape, HasLength}, ::Type{<:NTuple{N,Any}}) where {N} = HasLength()
flatten_iteratorsize(::Union{HasShape, HasLength}, ::Type{<:Tuple}) = SizeUnknown()
flatten_iteratorsize(::Union{HasShape, HasLength}, ::Type{<:Number}) = HasLength()
flatten_iteratorsize(a, b) = SizeUnknown()

_flatten_iteratorsize(sz, ::EltypeUnknown, I) = SizeUnknown()
_flatten_iteratorsize(sz, ::HasEltype, I) = flatten_iteratorsize(sz, eltype(I))
_flatten_iteratorsize(sz, ::HasEltype, ::Type{Tuple{}}) = HasLength()

IteratorSize(::Type{Flatten{I}}) where {I} = _flatten_iteratorsize(IteratorSize(I), IteratorEltype(I), I)

flatten_length(f, T::Type{Union{}}) = 0
flatten_length(f, ::Type{Union{}}, slurp...) = throw(MethodError(flatten_length, (f, Union{}, slurp...)))
function flatten_length(f, T::Type{<:NTuple{N,Any}}) where {N}
    return checked_mul(N, length(f.it))
end
flatten_length(f, ::Type{<:Number}) = length(f.it)
flatten_length(f, T) = throw(ArgumentError(
    "Iterates of the argument to Flatten are not known to have constant length"))
length(f::Flatten{I}) where {I} = flatten_length(f, eltype(I))
length(f::Flatten{Tuple{}}) = 0

# A length-known flatten yields one number or a fixed number of tuple
# fields per outer item. Test for zero width without multiplying lengths.
function _known_empty(f::Flatten{I}) where I
    Base.haslength(f) || return isdone(f) === true
    return eltype(I) <: Tuple{} || _known_empty(f.it)
end
# cycle(xs, n) repeats the same inner iterator, which may itself be empty.
_known_empty(f::Flatten{<:Take{<:Repeated}}) = f.it.n == 0 || _noncounting_empty(f.it.xs.x)

function _has_at_most(f::Flatten{I}, n) where I
    Base.haslength(f) || return _known_empty(f)
    T = eltype(I)
    T <: Tuple{} && return true
    # Each outer item yields width elements. Divide the bound instead of
    # multiplying the outer length, which can overflow.
    width = T <: Number ? 1 : Base._counttuple(T)
    return _has_at_most(f.it, Base.div(n, width))
end

@propagate_inbounds function iterate(fl::Flatten)
    it_result = iterate(fl.it)
    it_result === nothing && return nothing

    inner_iterator, next_outer_state = it_result
    inner_it_result = iterate(inner_iterator)

    while inner_it_result === nothing
        it_result = iterate(fl.it, next_outer_state)
        it_result === nothing && return nothing

        inner_iterator, next_outer_state = it_result
        inner_it_result = iterate(inner_iterator)
    end

    item, next_inner_state = inner_it_result
    return item, (next_outer_state, inner_iterator, next_inner_state)
end

@propagate_inbounds function iterate(fl::Flatten, state)
    next_outer_state, inner_iterator, next_inner_state = state

    # try to advance the inner iterator
    inner_it_result = iterate(inner_iterator, next_inner_state)
    if inner_it_result !== nothing
        item, next_inner_state = inner_it_result
        return item, (next_outer_state, inner_iterator, next_inner_state)
    end

    # advance the outer iterator
    while true
        outer_it_result = iterate(fl.it, next_outer_state)
        outer_it_result === nothing && return nothing

        inner_iterator, next_outer_state = outer_it_result
        inner_it_result = iterate(inner_iterator)

        if inner_it_result !== nothing
            item, next_inner_state = inner_it_result
            return item, (next_outer_state, inner_iterator, next_inner_state)
        end
    end
end

reverse(f::Flatten) = Flatten(reverse(itr) for itr in reverse(f.it))

# last falls back to indexing, but a reversible iterator need not have indices.
# Prefer its own last method when it has one (it may not support reverse).
function _flatten_last(itr)
    itr isa Union{Base.AbstractArray,Tuple,Base.AbstractString,Number} && return last(itr)
    try
        return last(itr)
    catch err
        if err isa MethodError && ((err.f === lastindex && err.args === (itr,)) ||
                (err.f === Base.getindex && length(err.args) == 2 && err.args[1] === itr))
            return first(reverse(itr))
        end
        Base.rethrow()
    end
end

_flatten_last(g::Generator) = g.f(_flatten_last(g.iter))
# What can be read from the end is read only there, as `first(reverse(itr))` does: the
# elements before may be undefined, and a function is called once for each element.
_from_end(x) = x isa Union{AbstractArray,Tuple,NamedTuple,Base.AbstractString,Number,Base.AbstractChar,Pair,Repeated} ||
    Base._return_type(_first_from_end, Tuple{typeof(x)}) !== Union{} # a type of one's own that can be reversed
# A type can have a method for `reverse` itself, which then gives something else than a `Reverse`.
_first_from_end(x) = iterate(reverse(x))
# Reversing a range negates its step, which isn't possible for every number.
_from_end(x::Base.StepRange{<:Any,<:Base.BitInteger}) = x.step isa Base.BitSigned ? x.step != Base.typemin(x.step) || Base._has_length_one(x) :
    x.step <= Base.typemax(Base.signed(typeof(x.step)))
_from_end(x::Generator) = _from_end(x.iter)
_from_end(x::Filter) = _from_end(x.itr)
_from_end(x::Enumerate) = (Base.haslength(x.itr) || Base._return_type(_length_from_end, Tuple{typeof(x.itr)}) !== Union{}) && _from_end(x.itr)
_length_from_end(x) = length(reverse(x)) # what the reverse of `enumerate` counts from
_from_end(x::Reverse) = x.itr isa Reverse || _from_start(x.itr)
_from_end(::Take{<:Repeated}) = true
_from_end(x::Cycle) = _from_end(x.xs)
_from_end(x::Pairs) = getfield(x, :data) isa AbstractArray || _from_end(getfield(x, :data))
_from_end(x::Zip) = _zip_all(_from_end, x.is) && first(_zip_lengths_finite_equal(x.is))
_from_end(x::ProductIterator) = _zip_all(_from_end, x.iterators)
_from_end(x::Flatten) = x.it isa Tuple && _zip_all(_from_end, x.it) || x.it isa AbstractArray &&
    eltype(x.it) <: Union{Base.DenseArray,Tuple,NamedTuple,Base.AbstractString}
_from_end(x::Flatten{<:Generator}) = _from_end(x.it) && (@default_eltype(x.it)) <: Tuple
# Only a reverse iterator inside may lack a start.
_from_start(x) = true
_from_start(x::Reverse) = x.itr isa AbstractArray || _from_end(x.itr)
_from_start(x::Union{Enumerate,Filter}) = _from_start(x.itr)
_from_start(x::Generator) = _from_start(x.iter)
_from_start(x::Zip) = _zip_all(_from_start, x.is)
_from_start(x::ProductIterator) = _zip_all(_from_start, x.iterators)
function _flatten_tail(itr)
    if itr isa ProductIterator && _walk_product(itr)
        row = _product_tail(itr)
        return row === nothing ? nothing : Base.Some(row)
    end
    if _from_end(itr)
        v = iterate(reverse(itr))
        return v === nothing ? nothing : Base.Some(v[1])
    end
    return isempty(itr) ? nothing : Base.Some(_flatten_last(itr))
end
function _flatten_tail(g::Generator)
    v = _flatten_tail(g.iter)
    return v === nothing ? nothing : Base.Some(g.f(v.value))
end
_flatten_tail(f::Flatten) = _flatten_end(f)
function _flatten_tail(z::Zip)
    if _from_end(z) # so `reverse(z)` needn't ask for the lengths again
        v = iterate(Zip(Base.map(reverse, z.is)))
        return v === nothing ? nothing : Base.Some(v[1])
    end
    return isempty(z) ? nothing : Base.Some(_flatten_last(z))
end
# A reverse wrapper need not support iteration. Keep the forward emptiness
# check for other backings, such as Take.
function _flatten_tail(itr::Filter{<:Any,<:Union{AbstractArray,Tuple,Base.AbstractString}})
    # Like last(::Filter), run the predicate only from the back. The first
    # reverse step also tells us whether this filter is empty.
    r = itr.itr
    # Reversing a range normally negates its step. For the minimum signed
    # step, walk the indices backwards instead.
    if r isa Base.StepRange{<:Base.BitInteger,<:Base.BitSigned} && r.step == Base.typemin(typeof(r.step))
        v = iterate(Filter(itr.flt, Reverse(r)))
    else
        v = iterate(reverse(itr))
    end
    return v === nothing ? nothing : Base.Some(v[1])
end

function last(f::Flatten)
    v = _flatten_end(f)
    v === nothing && throw(ArgumentError("collection must be non-empty"))
    return v.value
end
function _flatten_end(f::Flatten)
    if _from_end(f.it)
        for itr in reverse(f.it)
            tail = _flatten_tail(itr)
            tail === nothing || return tail
        end
    elseif !isempty(f.it)
        tail = _flatten_tail(_flatten_last(f.it))
        tail === nothing || return tail
        # get past empty collections at the end, which needs `f.it` in reverse
        for itr in drop(reverse(f.it), 1)
            tail = _flatten_tail(itr)
            tail === nothing || return tail
        end
    end
    return nothing
end

"""
    Iterators.flatmap(f, iterators...)

Equivalent to `flatten(map(f, iterators...))`.

See also [`Iterators.flatten`](@ref), [`Iterators.map`](@ref).

!!! compat "Julia 1.9"
    This function was added in Julia 1.9.

# Examples
```jldoctest
julia> Iterators.flatmap(n -> -n:2:n, 1:3) |> collect
9-element Vector{Int64}:
 -1
  1
 -2
  0
  2
 -3
 -1
  1
  3

julia> stack(n -> -n:2:n, 1:3)
ERROR: DimensionMismatch: stack expects uniform slices, got axes(x) == (1:3,) while first had (1:2,)
[...]

julia> Iterators.flatmap(n -> (-n, 10n), 1:2) |> collect
4-element Vector{Int64}:
 -1
 10
 -2
 20

julia> ans == vec(stack(n -> (-n, 10n), 1:2))
true
```
"""
flatmap(f, c...) = flatten(map(f, c...))

@doc """
    partition(collection, n)

Iterate over a collection `n` elements at a time.

# Examples
```jldoctest
julia> collect(Iterators.partition([1,2,3,4,5], 2))
3-element Vector{SubArray{Int64, 1, Vector{Int64}, Tuple{UnitRange{Int64}}, true}}:
 [1, 2]
 [3, 4]
 [5]
```
""" function partition(c, n::Integer)
    n < 1 && throw(ArgumentError("cannot create partitions of length $n"))
    return PartitionIterator(c, Int(n))
end

struct PartitionIterator{T}
    c::T
    n::Int
end
# Partitions are explicitly a linear indexing operation, so reshape to 1-d immediately
PartitionIterator(A::AbstractArray, n::Int) = PartitionIterator(Base.vec(A), n)
PartitionIterator(v::AbstractVector, n::Int) = PartitionIterator{typeof(v)}(v, n)

eltype(::Type{PartitionIterator{T}}) where {T} = Vector{eltype(T)}
# Arrays use a generic `view`-of-a-`vec`, so we cannot exactly predict what we'll get back
eltype(::Type{PartitionIterator{T}}) where {T<:AbstractArray} = AbstractVector{eltype(T)}
# But for some common implementations in Base we know the answer exactly
eltype(::Type{PartitionIterator{T}}) where {T<:Vector} = Base.SubArray{eltype(T), 1, T, Tuple{UnitRange{Int}}, true}

IteratorEltype(::Type{PartitionIterator{T}}) where {T} = IteratorEltype(T)
IteratorEltype(::Type{PartitionIterator{T}}) where {T<:AbstractArray} = EltypeUnknown()
IteratorEltype(::Type{PartitionIterator{T}}) where {T<:Vector} = IteratorEltype(T)

partition_iteratorsize(::HasShape) = HasLength()
partition_iteratorsize(isz) = isz
function IteratorSize(::Type{PartitionIterator{T}}) where {T}
    partition_iteratorsize(IteratorSize(T))
end
_joint_size(::Type{PartitionIterator{T}}) where {T} = partition_iteratorsize(_joint_size(T))

_known_empty(xs::PartitionIterator) = _known_empty(xs.c)
_has_at_most(xs::PartitionIterator, n) = _has_at_most(xs.c, n > Base.div(typemax(Int), xs.n) ? typemax(Int) : n * xs.n)
function length(itr::PartitionIterator)
    l = length(itr.c)
    return cld(l, itr.n)
end
# The length of these ranges has as many bits as their elements, so it can wrap.
const _WideRange{T<:Union{Int,UInt,Int64,UInt64,Int128,UInt128}} = Union{UnitRange{T},Base.StepRange{T,<:Base.BitInteger}}
function length(itr::PartitionIterator{<:_WideRange})
    l = length(itr.c)
    _wrapped_length(itr.c, l) || return cld(l, itr.n)
    q = Base.div(Base.unsigned(l - oneunit(l)), Base.unsigned(itr.n))
    q < typemax(typeof(l)) || throw(Base.OverflowError("number of partitions overflows"))
    return Base.oftype(l, q) + oneunit(l)
end

# The state after a chunk that ends at the largest index wraps around.
_index_wrapped(state, c) = state isa Base.BitInteger && state == Base.typemin(state)
_index_wrapped(state, ::Array) = false
function _partition_stop(state, n, l)
    r = state + n - 1
    stop = min(r, l)
    return r < state ? Base.oftype(stop, l) : stop
end
function _partition_chunk(f, c, n, state, l)
    r = _partition_stop(state, n, l)
    return @inbounds(f(c, state:r)), r + 1
end

function iterate(itr::PartitionIterator{<:AbstractRange})
    state, l = firstindex(itr.c), lastindex(itr.c)
    state > l && return nothing
    return _partition_chunk(getindex, itr.c, itr.n, state, l)
end
function iterate(itr::PartitionIterator{<:AbstractRange}, state)
    l = lastindex(itr.c)
    (state > l || _index_wrapped(state, itr.c)) && return nothing
    return _partition_chunk(getindex, itr.c, itr.n, state, l)
end

function iterate(itr::PartitionIterator{<:AbstractArray})
    state, l = firstindex(itr.c), lastindex(itr.c)
    state > l && return nothing
    return _partition_chunk(Base.view, itr.c, itr.n, state, l)
end
function iterate(itr::PartitionIterator{<:AbstractArray}, state)
    l = lastindex(itr.c)
    (state > l || _index_wrapped(state, itr.c)) && return nothing
    return _partition_chunk(Base.view, itr.c, itr.n, state, l)
end

function iterate(itr::PartitionIterator{<:_WideRange})
    isempty(itr.c) && return nothing
    return _partition_range(itr.c, itr.n, firstindex(itr.c), lastindex(itr.c))
end
function iterate(itr::PartitionIterator{<:_WideRange}, state)
    l = lastindex(itr.c)
    done = _wrapped_length(itr.c, l) ? state == l + oneunit(l) : (state > l || state < oneunit(state))
    done && return nothing
    return _partition_range(itr.c, itr.n, state, l)
end
function _partition_range(c, n, state, l)
    if !_wrapped_length(c, l)
        r = _partition_stop(state, n, l)
        return @inbounds c[state:r], r + 1
    end
    R = typeof(min(state + n, l))
    r = Base.rem(state, R) + Base.rem(min(Base.unsigned(l - state), Base.unsigned(n - 1)), R)
    T = eltype(c)
    a, b = Base.map(i -> first(c) + Base.rem(i - 1, T) * Base.rem(Base.step(c), T), (state, r))
    chunk = c isa UnitRange ? typeof(c)(a, b) : typeof(c)(a, Base.step(c), b)
    return chunk, r + 1
end

struct IterationCutShort; end

function iterate(itr::PartitionIterator, state...)
    # This is necessary to remember whether we cut the
    # last element short. In such cases, we do return that
    # element, but not the next one
    state === (IterationCutShort(),) && return nothing
    v = Vector{eltype(itr.c)}(undef, itr.n)
    i = 0
    y = iterate(itr.c, state...)
    while y !== nothing
        i += 1
        v[i] = y[1]
        if i >= itr.n
            break
        end
        y = iterate(itr.c, y[2])
    end
    i === 0 && return nothing
    return resize!(v, i), y === nothing ? IterationCutShort() : y[2]
end

@doc """
    Stateful(itr)

There are several different ways to think about this iterator wrapper:

1. It provides a mutable wrapper around an iterator and
   its iteration state.
2. It turns an iterator-like abstraction into a `Channel`-like
   abstraction.
3. It's an iterator that mutates to become its own rest iterator
   whenever an item is produced.

`Stateful` provides the regular iterator interface. Like other mutable iterators
(e.g. [`Base.Channel`](@ref)), if iteration is stopped early (e.g. by a [`break`](@ref) in a [`for`](@ref) loop),
iteration can be resumed from the same spot by continuing to iterate over the
same iterator object (in contrast, an immutable iterator would restart from the
beginning).

# Examples
```jldoctest
julia> a = Iterators.Stateful("abcdef");

julia> isempty(a)
false

julia> popfirst!(a)
'a': ASCII/Unicode U+0061 (category Ll: Letter, lowercase)

julia> collect(Iterators.take(a, 3))
3-element Vector{Char}:
 'b': ASCII/Unicode U+0062 (category Ll: Letter, lowercase)
 'c': ASCII/Unicode U+0063 (category Ll: Letter, lowercase)
 'd': ASCII/Unicode U+0064 (category Ll: Letter, lowercase)

julia> collect(a)
2-element Vector{Char}:
 'e': ASCII/Unicode U+0065 (category Ll: Letter, lowercase)
 'f': ASCII/Unicode U+0066 (category Ll: Letter, lowercase)

julia> Iterators.reset!(a); popfirst!(a)
'a': ASCII/Unicode U+0061 (category Ll: Letter, lowercase)

julia> Iterators.reset!(a, "hello"); popfirst!(a)
'h': ASCII/Unicode U+0068 (category Ll: Letter, lowercase)
```

```jldoctest
julia> a = Iterators.Stateful([1,1,1,2,3,4]);

julia> for x in a; x == 1 || break; end

julia> peek(a)
3

julia> sum(a) # Sum the remaining elements
7
```
"""
mutable struct Stateful{T, VS}
    itr::T
    # A bit awkward right now, but adapted to the new iteration protocol
    nextvalstate::Union{VS, Nothing}
    @inline function Stateful{<:Any, Any}(itr::T) where {T}
        return new{T, Any}(itr, iterate(itr))
    end
    @inline function Stateful(itr::T) where {T}
        VS = approx_iter_type(T)
        return new{T, VS}(itr, iterate(itr)::VS)
    end
end

function reset!(s::Stateful)
    setfield!(s, :nextvalstate, iterate(s.itr)) # bypass convert call of setproperty!
    return s
end
function reset!(s::Stateful{T}, itr::T) where {T}
    s.itr = itr
    reset!(s)
    return s
end


# Try to find an appropriate type for the (value, state tuple),
# by doing a recursive unrolling of the iteration protocol up to
# fixpoint.
approx_iter_type(itrT::Type) = _approx_iter_type(itrT, Base._return_type(iterate, Tuple{itrT}))
# Not actually called, just passed to return type to avoid
# having to typesplit on Nothing
function doiterate(itr, valstate::Union{Nothing, Tuple{Any, Any}})
    valstate === nothing && return nothing
    _, st = valstate
    return iterate(itr, st)
end
function _approx_iter_type(itrT::Type, vstate::Type)
    vstate <: Union{Nothing, Tuple{Any, Any}} || return Any
    vstate <: Union{} && return Union{}
    itrT <: Union{} && return Union{}
    nextvstate = Base._return_type(doiterate, Tuple{itrT, vstate})
    return (nextvstate <: vstate ? vstate : Any)
end

Stateful(x::Stateful) = x
convert(::Type{Stateful}, itr) = Stateful(itr)
@inline isdone(s::Stateful, st=nothing) = s.nextvalstate === nothing

# A plain collection never says that it has ended, and enumerate doesn't pass on
# that its Stateful still has an element. zip and product would then pull an element
# out of the Stateful that belongs to no row. They look ahead only where nothing
# else can differ: one input holds a Stateful, and no input runs any outside code.
const _Plain = Union{Array,Tuple,Base.String,_WordRange,OneTo{<:Base.BitInteger}}
_calm(x) = x isa _Plain
_calm(x::Union{Enumerate,Stateful}) = _calm(x.itr)
_calm(x::Cycle) = _calm(x.xs)
_reusable(x) = !(x isa Stateful)
_reusable(x::Enumerate) = _reusable(x.itr)
_reusable(x::Cycle) = _reusable(x.xs)

# zip reads a Stateful itself only after the plain collections, and needn't look ahead for it.
_read_last(x) = x isa Stateful || _reusable(x)

_ended(x, state...) = iterate(x, state...) === nothing
# The element may be undefined. A package may have states of its own for its own
# elements, so past the last index the array is asked, too.
_ended(x::Array) = _peek_empty(x) && iterate(x) === nothing
_ended(x::Array, i) = i isa Int && i > length(x) && iterate(x, i) === nothing
_ended(x::Stateful, state=nothing) = isdone(x)
_ended(x::Enumerate, state=(1,)) = _ended(x.itr, tail(state)...)
_ended(x::Cycle, state...) = _ended(x.xs, state...) && _ended(x.xs)

@inline _zip_all(f, is::Tuple) = f(is[1]) && _zip_all(f, tail(is))
@inline _zip_all(f, ::Tuple{}) = true
@inline _zip_any_ended(is::Tuple, ss::Tuple) = _ended(is[1], ss[1]...) || _zip_any_ended(tail(is), tail(ss))
@inline _zip_any_ended(::Tuple{}, ::Tuple{}) = false
@inline _zip_ended(is, ss) = !_zip_all(_reusable, is) && _zip_all(_calm, is) && _zip_any_ended(is, ss)

# Whether a Stateful inside has ended, so that not even a new start gives an element.
# This never runs outside code. False if it isn't certain.
const _Wrapper = Union{Enumerate,Accumulate,Filter,Rest,Take,Drop,TakeWhile,DropWhile}
_spent(x) = false
_spent(x::Stateful) = isdone(x)
_spent(x::_Wrapper) = _spent(_source(x))
_spent(x::Generator) = _spent(x.iter)
_spent(x::Cycle) = _spent(x.xs)
_spent(x::PartitionIterator) = _spent(x.c)
# What zip reads before may run outside code that starts the Stateful again. But it asks
# all of them first.
_spent(x::Zip) = _shown(x) || _alone(_spent, x.is)
_alone(f, is::Tuple, quiet=true) = quiet &&
    (f(is[1]) && _zip_all(_quiet, tail(is)) || _alone(f, tail(is), _quiet(is[1])))
_alone(f, ::Tuple{}, quiet=true) = false
# The same for a cycle inside, where zip and product would read others first and lose
# what they give.
_over(x) = false
_over(x::Cycle) = _spent(x.xs)
_over(x::Union{Rest,Take,Drop}) = _over(_source(x))
_over(x::Generator) = _over(x.iter)
_over(x::Zip) = _alone(_over, x.is)
_over(x::ProductIterator) = !(x.iterators isa Tuple{}) && _over(x.iterators[1]) && _zip_all(_quiet, tail(x.iterators))
_source(x::Union{Enumerate,Accumulate,Filter,Rest}) = x.itr
_source(x::Union{Take,Drop,TakeWhile,DropWhile}) = x.xs
# Whether zip sees by asking that a Stateful has ended.
_shown(x) = false
_shown(x::Stateful) = isdone(x)
_shown(x::Union{Rest,Take}) = _shown(_source(x))
_shown(x::Generator) = _shown(x.iter)
_shown(x::Zip) = any(_shown, x.is)
# Whether reading `x` runs no outside code.
_quiet(x) = false
_quiet(::Union{_Plain,Base.BitArray,Base.BitSet,IdDict,Base.IdSet,Repeated}) = true
_quiet(x::Union{Enumerate,Rest,Take,Drop}) = _quiet(_source(x))
_quiet(x::Stateful) = _quiet(x.itr)
_quiet(x::Cycle) = _quiet(x.xs)
_quiet(x::PartitionIterator) = _quiet(x.c)
_quiet(x::Zip) = _zip_all(_quiet, x.is)
_quiet(x::ProductIterator) = _zip_all(_quiet, x.iterators)

# Whether `x` gives an element again on a new start, if it has given one on the way to state
# `s` (`nothing` if the state isn't known). False for what may be read only once, and for
# types that Base doesn't know. If `whole`, it has to give all of them again, as for a filter.
const _Stored = Union{Base.AbstractArray,Base.AbstractString,Base.AbstractDict,Base.AbstractSet,
    Tuple,NamedTuple,Number,Base.AbstractChar,Pair,Base.Ref,Core.SimpleVector,Count,Repeated,
    Base.ValueIterator,Base.ExponentialBackOff}
_again(x, s, whole) = false
_again(::_Stored, s, whole) = true
_again(x::Pairs, s, whole) = _again(keys(x), s, whole)
_again(x::Union{Enumerate,Accumulate,Take}, s, whole) =
    _again(_source(x), s isa Tuple{Any,Any} ? s[2] : nothing, whole)
_again(x::Rest, s, whole) = _again(x.itr, s, whole)
_again(x::Union{Filter,Drop,TakeWhile,DropWhile}, s, whole) = _again(_source(x), s, true)
_again(x::Generator, s, whole) = _again(x.iter, s, whole)
_again(x::Cycle, s, whole) = _again(x.xs, s, whole)
_again(x::PartitionIterator, s, whole) = _again(x.c, s, whole)
_again(x::Reverse, s, whole) = _again(x.itr, nothing, true)
_again(x::Zip, s, whole) = _all_again(x.is, s, whole)
_again(x::ProductIterator, s, whole) =
    _all_again(x.iterators, s isa Tuple{Vararg{Union{Pair,Tuple{Any,Any}}}} ? Base.map(last, s) : nothing, whole)
_all_again(is::Tuple, s, whole) = _again(is[1], s isa Tuple{Any,Vararg} ? s[1] : nothing, whole) &&
    _all_again(tail(is), s isa Tuple{Any,Vararg} ? tail(s) : nothing, whole)
_all_again(::Tuple{}, s, whole) = true
# The inner iterator that gave the last element is in the state. A tuple or an array may
# hold both kinds. Otherwise it stands for the rest.
function _again(x::Flatten, s, whole)
    T = eltype(x.it)
    known = s isa Tuple{Any,Any,Any}
    T <: _Stored && return _again(x.it, known ? s[1] : nothing, true)
    if x.it isa Tuple || x.it isa Array && !Base.isconcretetype(T)
        _all_inner(y -> _again(y, nothing, true), x.it) && return true
        whole && return false
    end
    return known && _again(x.it, s[1], true) && _again(s[2], s[3], whole)
end
_all_inner(f, xs::Tuple) = Base.all(f, xs)
_all_inner(f, xs::Array) = Base.all(i -> Base.isassigned(xs, i) && f(xs[i]), eachindex(xs))

# Whether the collection of Base that `x` reads is empty, so that `x` has ended. It reads no
# element, and calls no method of a package.
_emptied(x) = false
_emptied(x::Union{_Plain,Base.BitArray,Base.BitSet,IdDict,Base.IdSet}) = isempty(x)
_emptied(x::Pairs) = _emptied(keys(x))
_emptied(x::Union{Base.KeySet,Base.ValueIterator}) = _emptied(x.dict)
_emptied(x::_Wrapper) = _emptied(_source(x))
_emptied(x::Generator) = _emptied(x.iter)
_emptied(x::Cycle) = _emptied(x.xs)
_emptied(x::PartitionIterator) = _emptied(x.c)
_emptied(x::Zip) = _any_emptied(x.is)
# These may still hold elements that they have read before.
_emptied(x::ProductIterator) = _any_emptied(x.iterators) === false ? false : missing
function _emptied(x::Flatten)
    # Stops at the first that isn't empty.
    x.it isa Union{Tuple,Array} && _all_inner(y -> _emptied(y) !== false, x.it) && return missing
    return _emptied(x.it) === false ? false : missing
end
_any_emptied(is::Tuple) = _emptied(is[1]) | _any_emptied(tail(is))
_any_emptied(::Tuple{}) = false

# What enumerate and accumulate pass on, and a cycle before `_again`: what a Stateful inside
# knows, and a buffer (see there). It asks nothing else, since a stream may wait.
_told(x, state...) = missing
_told(x::Stateful, state...) = isdone(x)
_told(x::Union{Enumerate,Accumulate}, state...) = isdone(x, state...)
_told(x::Cycle) = _told(x.xs)
function _told(x::Cycle, state)
    _spent(x.xs) && return true
    _calm(x.xs) && _reusable(x.xs) && return _emptied(x.xs)
    d = _told(x.xs, state)
    return d === true ? _told(x.xs) : d
end
_told(x::Generator, state...) = _told(x.iter, state...)
_told(x::Rest, state=x.st) = _told(x.itr, state)
_told(x::Take) = x.n <= 0 || _told(x.xs)
_told(x::Take, state) = _fits(x, state) ? state[1] <= 0 || _told(x.xs, state[2]) : missing
_told(x::Drop, state) = _told(x.xs, state)
_told(x::Zip) = _if_sure(_told_any(x.is), x, x.is)
_told(x::Zip, ss) = _fits(x, ss) ? _if_sure(_told_any(x.is, ss), x, x.is) : missing
_told(x::ProductIterator) = _if_sure(_told_any(x.iterators), x, x.iterators)
_told(x::ProductIterator, ss) = _fits(x, ss) ? _if_sure(_told_product(x.iterators, ss), x, x.iterators) : missing
# One input may start another again, or use up what it has.
_if_sure(d, x, is) = (d === true ? _spent(x) || _quiet(x) : length(is) < 2) ? d : missing
_told_any(is::Tuple) = _told(is[1]) | _told_any(tail(is))
_told_any(is::Tuple, ss) = _told(is[1], ss[1]) | _told_any(tail(is), tail(ss))
_told_any(::Tuple{}, ss=()) = false
function _told_product(is::Tuple, ss)
    d = _told(is[1], ss[1][2])
    return d === true ? _told(is[1]) | _told_product(tail(is), tail(ss)) : d
end
_told_product(::Tuple{}, ss) = true
# Whether `s` has the shape of a state of `x`, as far as `isdone` takes it apart.
_fits(x) = true
_fits(x, s) = true
_fits(x::Take, s) = s isa Tuple{Integer,Any} && _fits(x.xs, s[2])
_fits(x::Union{Rest,Drop}, s) = _fits(_source(x), s)
_fits(x::Generator, s) = _fits(x.iter, s)
_fits(x::Zip, s) = _all_fit(x.is, s)
_fits(x::ProductIterator, s) =
    s isa Tuple{Vararg{Union{Pair,Tuple{Any,Any}}}} && _all_fit(x.iterators, Base.map(last, s))
_all_fit(is::Tuple, s) = s isa Tuple{Any,Vararg} && _fits(is[1], s[1]) && _all_fit(tail(is), tail(s))
_all_fit(::Tuple{}, s) = s === ()

# How zip and product ask; see `_ask` there.
_ask(x::Cycle) = _ask(x.xs)
_ask(x::Cycle, state) = false
_ask(::Union{Enumerate,Accumulate}, state...) = missing
_ask(x::Generator, state...) = _ask(x.iter, state...)
_ask(x::Rest, state=x.st) = _ask(x.itr, state)
_ask(x::Take) = x.n <= 0 || _ask(x.xs)
_ask(x::Take, state) = state[1] <= 0 || _ask(x.xs, tail(state)...)
_ask(x::Drop, state) = _ask(x.xs, state)
_ask(x::Zip) = _zip_any_isdone(x.is, Base.map(_ -> (), x.is))
_ask(x::Zip, ss) = _zip_any_isdone(x.is, Base.map(tuple, ss))
_ask(x::ProductIterator) = any(_ask, x.iterators)
_ask(::ProductIterator{Tuple{}}, states) = true
_ask(x::ProductIterator, states) = _pisdone(x.iterators, states)

# A product has ended if a factor can't start again, or if no later one goes on. But if another
# input of a zip runs outside code, that may still start the factor again. Then a product says
# that it has ended only if both hold. A stream isn't such an input: what it gives would be lost.
_ask_all(x, state...) = _ask(x, state...)
_ask_all(x::Generator, state) = _ask_all(x.iter, state)
_ask_all(x::Union{Rest,Drop}, state) = _ask_all(_source(x), state)
_ask_all(x::Take, state) = state[1] <= 0 || _ask_all(x.xs, tail(state)...)
_ask_all(x::Zip, ss) = _any_ask_all(x.is, ss)
_any_ask_all(::Tuple{}, ::Tuple{}) = false
function _any_ask_all(is::Tuple, ss::Tuple)
    d = _ask_all(is[1], ss[1])
    return d === true || d | _any_ask_all(tail(is), tail(ss))
end
_ask_all(x::ProductIterator, states) = _all_factors(x.iterators, states)
_all_factors(::Tuple{}, states) = true
function _all_factors(is::Tuple, states)
    d = _ask_all(is[1], states[1][2])
    d === true && (d = _ask(is[1]))
    return d === true ? _all_factors(tail(is), tail(states)) : d
end
_may_refill(is::Tuple) = !_zip_all(x -> !_has_product(x), is) && !_zip_all(x -> !_refills(x), is)
_has_product(x) = false
_has_product(::ProductIterator{<:Tuple{Any,Any,Vararg}}) = true
_has_product(x::Union{Rest,Drop,Take}) = _has_product(_source(x))
_has_product(x::Generator) = _has_product(x.iter)
_has_product(x::Zip) = !_zip_all(x -> !_has_product(x), x.is)
_refills(x) = !_still(x) && !_only_once(typeof(x))
_refills(x::Union{Enumerate,Rest,Take,Drop}) = _refills(_source(x))
_refills(x::Stateful) = _refills(x.itr)
_refills(x::Zip) = !_zip_all(x -> !_refills(x), x.is)
_refills(x::ProductIterator) = !_zip_all(x -> !_refills(x), x.iterators)

# A cycle that can't tell doesn't make isempty read an element.
function Base.isempty(x::Union{Rest,Take})
    d = _ask(x)
    d === missing && (d = _told(x))
    return d === missing ? iterate(x) === nothing : d
end

# `_ask` says `false` for a cycle that can't tell. That isn't an answer for outside.
_unless(unsure, d, x, s) = d === false && unsure(x, s) ? missing : d
_unsure(x, s) = false
_unsure(x::Cycle, s) = _calm(x.xs) || x.xs isa Stateful ? isdone(x, s) !== false :
    !_again(x.xs, s, false) || _emptied(x.xs) !== false
_unsure(x::Union{Rest,Drop}, s) = _unsure(_source(x), s)
_unsure(x::Take, s) = _unsure(x.xs, s[2])
_unsure(x::Generator, s) = _unsure(x.iter, s)
_unsure(x::Zip, ss) = _zip_unsure(x.is, ss)
_zip_unsure(is::Tuple, ss) = _unsure(is[1], ss[1]) || _zip_unsure(tail(is), tail(ss))
_zip_unsure(::Tuple{}, ss) = false
# The first factor that hasn't ended decides.
# Without a cycle no factor is asked again.
_unsure(x::ProductIterator, ss) = _has_cycle(x) && _product_unsure(x.iterators, ss)
_has_cycle(x) = false
_has_cycle(::Cycle) = true
_has_cycle(x::Union{Rest,Drop,Take}) = _has_cycle(_source(x))
_has_cycle(x::Generator) = _has_cycle(x.iter)
_has_cycle(x::Zip) = !_zip_all(x -> !_has_cycle(x), x.is)
_has_cycle(x::ProductIterator) = !_zip_all(x -> !_has_cycle(x), x.iterators)
_product_unsure(is::Tuple, ss) = _ask(is[1], ss[1][2]) === true ? _product_unsure(tail(is), tail(ss)) :
    _unsure(is[1], ss[1][2])
_product_unsure(::Tuple{}, ss) = false

# A cycle ends if a new start gives nothing. Arrays and the like always start again.
# Collecting a cycle that starts again and again would fill the memory. So it has to be certain
# that the cycle ends, and all others are an error, as they were when a cycle was `IsInfinite`.
Base._may_end(x::Cycle) = _ends_in_cycle(x.xs)
_ends_in_cycle(xs) = _counted(xs) && _known_empty(xs)
_ends_in_cycle(xs::Stateful) = _counted(xs.itr)
_counted(xs) = IteratorSize(xs) isa Union{HasLength,HasShape}
Base._may_end(x::Union{Enumerate,Accumulate,Drop,Rest}) = Base._may_end(_source(x))
Base._may_end(x::Reverse) = Base._may_end(x.itr)
Base._may_end(x::Generator) = Base._may_end(x.iter)
Base._may_end(x::PartitionIterator) = Base._may_end(x.c)
Base._may_end(x::Stateful) = Base._may_end(x.itr)
# Over an array a cycle may change, if another input or a function runs outside code. All
# other sources are asked too early before the first element.
Base._may_stop_early(x::Union{_Wrapper,Generator,PartitionIterator,Zip,ProductIterator}) =
    _open_cycle(x, !_still(x))
_open_cycle(x, outside) = false
_open_cycle(x::Cycle, outside) =
    outside ? !_fixed(x.xs) : !(_calm(x.xs) && _reusable(x.xs))
_open_cycle(x::_Wrapper, outside) = _open_cycle(_source(x), outside)
_open_cycle(x::Generator, outside) = _open_cycle(x.iter, outside)
_open_cycle(x::PartitionIterator, outside) = _open_cycle(x.c, outside)
_open_cycle(x::Zip, outside) = _any_open_cycle(x.is, outside)
_open_cycle(x::ProductIterator, outside) = _any_open_cycle(x.iterators, outside)
_any_open_cycle(is::Tuple, outside) =
    _open_cycle(is[1], outside) || _any_open_cycle(tail(is), outside)
_any_open_cycle(::Tuple{}, outside) = false
# Whether the number of elements never changes.
_fixed(x) = x isa _Plain && !(x isa Array)
_fixed(x::Union{Enumerate,Reverse,Accumulate}) = _fixed(x.itr)
_fixed(x::Generator) = _fixed(x.iter)
# Whether reading `x` runs no outside code, with Base's own views and dictionaries.
# Their methods are in set.jl, since they are defined later.
_still(x) = _quiet(x) || x isa Union{NamedTuple,Base.GenericMemory,Number,Base.AbstractChar}
_still(x::Union{Enumerate,Rest,Take,Drop}) = _still(_source(x))
_still(x::Cycle) = _still(x.xs)
_still(x::Reverse) = _still(x.itr)
_still(x::Zip) = _moving(x.is) == 0
_still(x::ProductIterator) = _moving(x.iterators) == 0
# The size if no cycle is empty, and without asking them.
_open_length(x) = length(x)
_open_length(x::Union{Enumerate,Accumulate}) = _open_length(x.itr)
_open_length(x::Generator) = _open_length(x.iter)
_open_length(x::Take{<:Cycle}) = _fixed(x.xs.xs) ? length(x) : x.n
_open_length(x::Zip) = _zip_min_length(x.is, true)
_open_length(x::PartitionIterator) = _open_cycle(x.c, true) ? cld(_open_length(x.c), x.n) : length(x)
_open_axes(x) = axes(x)
_open_axes(x::Union{Enumerate,Accumulate}) = _open_axes(x.itr)
_open_axes(x::Generator) = _open_axes(x.iter)
_open_axes(x::ProductIterator) = _open_axes(x.iterators, 2)
_open_axes(::Tuple{}, moving) = ()
_open_axes(is::Tuple, moving) =
    (_open_axes1(is[1], IteratorSize(is[1]), _may_ask(is[1], moving))..., _open_axes(tail(is), moving)...)
_open_axes1(x, ::HasShape, ask) = ask ? axes(x) : _open_axes(x)
_open_axes1(x, ::HasLength, ask) = (OneTo(ask ? length(x) : _open_length(x)),)
_open_axes1(x, isz, ask) = _prod_axes1(x, isz)
# The number of elements and the last one, as a loop finds them.
function _last_row(itr)
    # Behind the end of a finite input nothing is read, as with `nth`: it would be lost.
    m = _most_rows(itr)
    n, y = 1, m < 1 ? nothing : _first_row(itr)
    y === nothing && throw(BoundsError(itr, 0))
    while n < m
        z = iterate(itr, y[2])
        z === nothing && break
        n, y = n + 1, z
    end
    return (n, y[1])
end
_most_rows(x) = typemax(Int)
_most_rows(x::Generator) = _most_rows(x.iter)
_most_rows(x::Union{Enumerate,Accumulate}) = _most_rows(x.itr)
_most_rows(x::Take) = min(x.n, _most_rows(x.xs))
function _most_rows(x::Zip)
    n = _zip_min_length(x.is, true)
    return n === nothing ? typemax(Int) : n
end
# A zip first asks all inputs whether they have ended. A cycle over a stream would then wait,
# although an input to its left writes what it reads. Later a cycle isn't asked any more.
_first_row(itr) = iterate(itr)
function _first_row(g::Generator)
    y = _first_row(g.iter)
    return y === nothing ? nothing : (g.f(y[1]), y[2])
end
function _first_row(z::Zip)
    _zip_all(x -> !_may_wait(x), z.is) && return iterate(z)
    xs = _zip_iterate_in_order(z.is, Base.map(_ -> (), z.is))
    return xs === nothing ? nothing : (Base.map(first, xs), Base.map(last, xs))
end
_may_wait(x) = false
_may_wait(x::Cycle) = !(x.xs isa Stateful) && !_again(x.xs, nothing, false)
_may_wait(x::_Wrapper) = _may_wait(_source(x))
_may_wait(x::Generator) = _may_wait(x.iter)
_may_wait(x::Zip) = !_zip_all(x -> !_may_wait(x), x.is)

# Test the cached element without popping it. With two Stateful inputs
# the same source could occur twice, so keep the usual iteration order.
const _Peekable = Tuple{Vararg{Union{_Plain,Stateful}}}
Base.isempty(z::Zip{<:_Peekable}) = _isempty(z, z.is)
Base.isempty(p::ProductIterator{<:_Peekable}) = _isempty(p, p.iterators)
# Check the cached state and array shape without asking a peer's
# specialized isempty method to run.
_peek_empty(x::Stateful) = isdone(x)
_peek_empty(x::Tuple) = x === ()
_peek_empty(x::Array) = 0 in getfield(x, :size)
_peek_empty(x) = isempty(x)
function _isempty(itr, xs)
    # Let iteration report an undefined first array entry as usual. A package may have its own
    # `iterate` for arrays of its elements.
    if Base.count(x -> x isa Stateful, xs) == 1 &&
            _zip_all(x -> !(x isa Array) || eltype(x) <: Base._PlainMember &&
                (_peek_empty(x) || Core.memoryref_isassigned(getfield(x, :ref), :not_atomic, true)), xs)
        return any(_peek_empty, xs)::Bool
    end
    return invoke(isempty, Tuple{Any}, itr)
end

_is_rereadable(x::Flatten) = x.it isa Tuple ? Base.all(_is_rereadable, x.it) : x.it isa AbstractArray{<:Base._Rereadable}

_maybe_once(::Stateful) = true
_stream_order(s::Stateful) = _ordered_inside(s.itr)
_ordered_inside(x) = _stream_order(x)
_ordered_inside(::Union{_Plain,AbstractArray}) = true
_ordered_inside(x::Union{Enumerate,Filter,Accumulate,Rest}) = _ordered_inside(x.itr)
_ordered_inside(x::Union{Take,Drop,TakeWhile,DropWhile}) = _ordered_inside(x.xs)
_ordered_inside(x::Generator) = _ordered_inside(x.iter)
_stream_order(x::Union{Enumerate,Filter,Accumulate,Rest}) = _stream_order(x.itr)
_stream_order(x::Union{Take,Drop,TakeWhile,DropWhile}) = _stream_order(x.xs)
_stream_order(x::Generator) = _stream_order(x.iter)

# Restart a plain source at its original cursor only when a forward search
# fails. Never replay the queries: a filter can run arbitrary code.
function _issubset_once(a, b::Stateful{<:_Plain})
    # A user callback could overwrite the array while we are reading it.
    if b.itr isa Array && !(a isa _Plain && eltype(a) <: Base._PlainMember &&
                             eltype(b) <: Base._PlainMember)
        return Base._issubset_stored(a, b, true)
    end
    start = b.nextvalstate
    for x in a
        checkpoint = b.nextvalstate
        found = x in b
        if found !== true
            cursor = start
            while cursor !== nothing && cursor !== checkpoint
                y, state = cursor
                found |= y == x
                found === true && break
                cursor = iterate(b.itr, state)
            end
            found || return false
            setfield!(b, :nextvalstate, checkpoint)
        end
    end
    return true
end

_maybe_once(x::Union{Enumerate,Filter,Accumulate,Rest}) = _maybe_once(x.itr)
_maybe_once(x::Union{Take,Drop,TakeWhile,DropWhile}) = _maybe_once(x.xs)
_maybe_once(x::Generator) = _maybe_once(x.iter)
_maybe_once(x::PartitionIterator) = _maybe_once(x.c)
_maybe_once(x::Zip) = any(_maybe_once, x.is)
_only_once(::Type{T}) where {T} = T !== Union{} && T <: Union{Stateful,Base.EachLine,Base.ReadEachIterator,Base.Channel}
# Inspect tuple parts without walking an arbitrary collection (which may
# even contain undefined entries). For arrays, use the declared type.
_maybe_once(x::Flatten) = _flatten_once(x.it)
_flatten_once(xs) = _maybe_once(xs)
_flatten_once(xs::Tuple) = any(_maybe_once, xs)
_flatten_once(::AbstractArray{T}) where {T} = _only_once(T)
_flatten_once(g::Generator{<:Array,typeof(identity)}) = _flatten_once(g.iter)
_stream_order(x::Flatten{<:Tuple}) = _streams_first(x.it)
# A part that can be read again is read again for each element. So no stream may follow one.
_streams_first(::Tuple{}) = true
_streams_first(t::Tuple) = _stream_order(t[1]) ? _streams_first(tail(t)) : Base.all(y -> y isa _Plain, t)
_stream_order(x::Flatten{<:Array{<:Stateful{<:_Plain}}}) = true
_stream_order(x::Flatten{<:Generator{<:Array{<:Stateful{<:_Plain}},typeof(identity)}}) = true
_stream_order(x::PartitionIterator) = _stream_order(x.c)
_stream_order(x::Zip) = Base.all(y -> y isa _Plain || _stream_order(y), x.is)
_maybe_once(x::ProductIterator{<:Tuple{Any}}) = _maybe_once(x.iterators[1])
_stream_order(x::ProductIterator{<:Tuple{Any}}) = _stream_order(x.iterators[1])

@inline function popfirst!(s::Stateful)
    vs = s.nextvalstate
    if vs === nothing
        throw(Base.EOFError())
    else
        val, state = vs
        setfield!(s, :nextvalstate, iterate(s.itr, state))
        return val
    end
end

@inline function peek(s::Stateful, sentinel=nothing)
    ns = s.nextvalstate
    return ns !== nothing ? ns[1] : sentinel
end
@inline iterate(s::Stateful, state=nothing) = s.nextvalstate === nothing ? nothing : (popfirst!(s), nothing)
IteratorSize(::Type{<:Stateful{T}}) where {T} = IteratorSize(T) isa IsInfinite ? IsInfinite() : SizeUnknown()
_joint_size(::Type{<:Stateful{T}}) where {T} = _joint_size(T) isa IsInfinite ? IsInfinite() : SizeUnknown()
eltype(::Type{<:Stateful{T}}) where {T} = eltype(T)
IteratorEltype(::Type{<:Stateful{T}}) where {T} = IteratorEltype(T)

"""
    only(x)

Return the one and only element of collection `x`, or throw an [`ArgumentError`](@ref) if the
collection has zero or multiple elements.

See also [`first`](@ref), [`last`](@ref).

!!! compat "Julia 1.4"
    This method requires at least Julia 1.4.

# Examples
```jldoctest
julia> only(["a"])
"a"

julia> only("a")
'a': ASCII/Unicode U+0061 (category Ll: Letter, lowercase)

julia> only(())
ERROR: ArgumentError: Tuple contains 0 elements, must contain exactly 1 element
Stacktrace:
[...]

julia> only(('a', 'b'))
ERROR: ArgumentError: Tuple contains 2 elements, must contain exactly 1 element
Stacktrace:
[...]
```
"""
@propagate_inbounds only(x) = _only(x, iterate)

@propagate_inbounds function _only(x, ::typeof(iterate))
    i = iterate(x)
    @boundscheck if i === nothing
        throw(ArgumentError("Collection is empty, must contain exactly 1 element"))
    end
    (ret, state) = i::NTuple{2,Any}
    @boundscheck if iterate(x, state) !== nothing
        throw(ArgumentError("Collection has multiple elements, must contain exactly 1 element"))
    end
    return ret
end

@inline function _only(x, ::typeof(first))
    @boundscheck if length(x) != 1
        throw(ArgumentError("Collection must contain exactly 1 element"))
    end
    @inbounds first(x)
end

@propagate_inbounds only(x::IdDict) = _only(x, first)

# Specific error messages for tuples and named tuples
only(x::Tuple{Any}) = x[1]
only(x::Tuple) = throw(
    ArgumentError("Tuple contains $(length(x)) elements, must contain exactly 1 element")
)
only(x::NamedTuple{<:Any, <:Tuple{Any}}) = first(x)
only(x::NamedTuple) = throw(
    ArgumentError("NamedTuple contains $(length(x)) elements, must contain exactly 1 element")
)

"""
    IterableStatePairs(x)

This internal type is returned by [`pairs`](@ref), when the key is the same as
the state of `iterate`. This allows the iterator to determine the key => value
pairs by only calling iterate on the values.

"""
struct IterableStatePairs{T}
    x::T
end

IteratorSize(::Type{<:IterableStatePairs{T}}) where T = IteratorSize(T)
length(x::IterableStatePairs) = length(x.x)
Base.eltype(::Type{IterableStatePairs{T}}) where T = Pair{<:Any, eltype(T)}

function iterate(x::IterableStatePairs, state=first(keys(x.x)))
    it = iterate(x.x, state)
    it === nothing && return nothing
    (state => first(it), last(it))
end

reverse(x::IterableStatePairs) = IterableStatePairs(Iterators.reverse(x.x))
_from_end(x::IterableStatePairs) = _from_end(x.x)
reverse(x::IterableStatePairs{<:Iterators.Reverse}) = IterableStatePairs(x.x.itr)

function iterate(x::IterableStatePairs{<:Iterators.Reverse}, state=last(keys(x.x.itr)))
    it = iterate(x.x, state)
    it === nothing && return nothing
    (state => first(it), last(it))
end

# According to the docs of iterate(::AbstractString), the iteration state must
# be the same as the keys, so this is a valid optimization (see #51631)
pairs(s::AbstractString) = IterableStatePairs(s)

"""
    nth(itr, n::Integer)

Get the `n`th element of an iterable collection. Throw a [`BoundsError`](@ref) if not existing.
Will advance any [`Stateful`](@ref) iterator.

See also: [`first`](@ref), [`last`](@ref)

# Examples
```jldoctest
julia> Iterators.nth(2:2:10, 4)
8

julia> Iterators.nth(reshape(1:30, (5,6)), 6)
6

julia> stateful = Iterators.Stateful(1:10); Iterators.nth(stateful, 7)
7

julia> first(stateful)
8
```

!!! compat "Julia 1.13"
    This function requires at least Julia 1.13.
"""
nth(itr, n::Integer) = _nth(IteratorSize(itr), itr, n)
nth(itr::Cycle{I}, n::Integer) where I = _nth(IteratorSize(I), itr, n)
nth(itr::Flatten{Take{Repeated{O}}}, n::Integer) where O = _nth(IteratorSize(O), itr, n)
@propagate_inbounds function nth(itr::AbstractArray, n::Integer)
    n > 0 || throw(BoundsError(itr, n))
    if !(n isa Int) && n > typemax(Int)
        # The length of a machine integer range can wrap even though both
        # endpoints are representable. Compute this rare wide offset exactly.
        if itr isa _WordRange
            x = first(itr) + (Base.big(n) - 1) * Base.step(itr)
            lo, hi = Base.minmax(first(itr), last(itr))
            lo <= x <= hi || throw(BoundsError(itr, n))
            return eltype(itr)(x)
        end
        n <= length(itr) || throw(BoundsError(itr, n))
        return itr[begin + (n - 1)]
    end
    return itr[begin + (Int(n) - 1)]
end


function _nth_cycle(itr, xs, n, cycles)
    k = length(xs)
    if _wrapped_length(xs, k)
        # A wrapped period exceeds typemax(Int). Only wider indices
        # can reach later cycles, where we need its exact value.
        cycles === 0 && throw(BoundsError(itr, n))
        n isa Int && return nth(xs, n)
        k = Base.div(Base.big(last(xs)) - first(xs), Base.step(xs)) + 1
    end
    (k == 0 || (cycles !== nothing && cld(n, k) > cycles)) && throw(BoundsError(itr, n))
    return nth(xs, n > 0 ? mod1(n, k) : n)
end

function _nth(::Union{HasShape, HasLength}, itr::Cycle, n::Integer)
    return _nth_cycle(itr, itr.xs, n, nothing)
end

# Flatten{Take{Repeated{O}}} is the actual type of an Iterators.cycle(iterable::O, m) iterator
function _nth(::Union{HasShape, HasLength}, itr::Flatten{Take{Repeated{O}}}, n::Integer) where {O}
    return _nth_cycle(itr, itr.it.xs.x, n, itr.it.n)
end
_nth(::IteratorSize, itr, n::Integer) = _nth_iterate(itr, n)
function _nth_iterate(itr, n::Integer)
    # unrolled version of `first(drop)`
    n > 0 || throw(BoundsError(itr, n))
    y = _first_row(itr)
    for _ in 1:n-1
        y === nothing && break
        y = iterate(itr, y[2])
    end
    y === nothing && throw(BoundsError(itr, n))
    y[1]
end

function _nth(::IteratorSize, z::Zip, n::Integer)
    n > 0 || throw(BoundsError(z, n))
    # Even indexing a custom array could change the source of a cycle.
    _zip_all(_can_skip, z.is) || !_any_open_cycle(z.is, true) && _zip_all(x -> x isa AbstractArray || _can_skip(x), z.is) ||
        return _nth_step(z, n)
    return _typed_row(z.is, Base.map(x -> _nth_skip(x, n), z.is))
end
# Step through all inputs, but read only the last element of an array. Those before may be undefined.
_nth_step(z::Zip, n) = _typed_row(z.is, _nth_step1(z, n))
# Where another input isn't inferred, the elements of arrays still are.
_typed_row(is::Tuple, y) = (_typed(is[1], y[1]), _typed_row(tail(is), tail(y))...)
_typed_row(::Tuple{}, y) = ()
_typed(x::Union{Array{T},Base.GenericMemory{<:Any,T}}, y) where {T} = y::T
_typed(x::_WordRange, y) = y::eltype(x)
_typed(x, y) = y
function _nth_step1(z::Zip, n)
    # Known beforehand, so no function of another input is called in vain
    _too_short(z.is, n - 1, false) && throw(BoundsError(z, n))
    n > 1 && !_zip_all(x -> !_has_undefined(x, n), z.is) || return _nth_iterate(z, n)
    unread = Zip(Base.map(x -> _has_undefined(x, n) ? _unread(x) : x, z.is))
    y = _first_row(unread)
    for _ in 1:n-2
        y === nothing && break
        y = iterate(unread, y[2])
    end
    y === nothing && throw(BoundsError(z, n))
    y = iterate(z, y[2])
    y === nothing && throw(BoundsError(z, n))
    return y[1]
end
# Whether an input has at most `n` elements. One that runs outside code can still fill those behind it.
_too_short(::Tuple{}, n, outside) = false
function _too_short(is::Tuple, n, outside)
    x = is[1]
    (!outside || _fixed_length(x)) && _can_skip(x) && Base.haslength(x) && _has_at_most(x, n) && return true
    return _too_short(tail(is), n, outside || !_still(x))
end
_fixed_length(x) = _fixed(x)
_fixed_length(x::Union{Take,Drop}) = _fixed_length(x.xs)
_fixed_length(x::PartitionIterator) = _fixed_length(x.c)
_fixed_length(x::ProductIterator) = _zip_all(_fixed_length, x.iterators)
_has_undefined(x, n) = false
_has_undefined(x::Union{Array,Base.GenericMemory}, n) = _is_undefined(x, n)
_has_undefined(x::Cycle{<:Array}, n) = _has_undefined(x.xs, n)
# An element that is stored inline can hold a reference, as `Tuple{String}` does.
_is_undefined(x, n) = !Base.isbitstype(eltype(x)) && !Base.isbitsunion(eltype(x)) &&
    !Base.all(i -> Base.isassigned(x, i), take(eachindex(x), n - 1))
_unread(x) = _Unread(x)
_unread(x::Cycle) = Cycle(_Unread(x.xs))
# An array of which only the indices are gone through, with the states of the array itself
struct _Unread{A<:AbstractArray}
    itr::A
end
iterate(x::_Unread{<:Union{Array,Base.GenericMemory}}, i=1) = i > length(x.itr) ? nothing : (nothing, i + 1)
function iterate(x::_Unread, state=(eachindex(x.itr),))
    y = iterate(state...)
    return y === nothing ? nothing : (nothing, (state[1], tail(y)...))
end
_calm(::_Unread) = true
_quiet(::_Unread) = true
# What can be read at one place without outside code, as often as one likes.
_can_skip(x) = _still(x)
_can_skip(::Stateful) = false
_can_skip(::Count{<:Base.BitInteger,<:Base.BitInteger}) = true
_can_skip(x::Union{Enumerate,Rest,Take,Drop}) = _can_skip(_source(x))
_can_skip(x::Cycle) = _can_skip(x.xs) && !(x.xs isa Repeated)
_can_skip(x::Reverse) = _can_skip(x.itr)
_can_skip(x::PartitionIterator) = _can_skip(x.c)
_can_skip(x::Zip) = _zip_all(_can_skip, x.is)
_can_skip(x::ProductIterator) = _zip_all(_can_skip, x.iterators)
_nth_skip(x, n) = nth(x, n)
_nth_skip(x::Repeated, n) = x.x
_nth_skip(x::Union{Tuple,NamedTuple}, n) = 0 < n <= length(x) ? x[Int(n)] : throw(BoundsError(x, n))
_nth_skip(x::Cycle, n) = x.xs isa Union{Tuple,NamedTuple} && !isempty(x.xs) ? x.xs[Int(mod1(n, length(x.xs)))] : nth(x, n)

"""
    nth(n::Integer)

Return a function that gets the `n`-th element from any iterator passed to it.
Equivalent to `Base.Fix2(nth, n)` or `itr -> nth(itr, n)`.

See also: [`nth`](@ref), [`Base.Fix2`](@ref)
# Examples
```jldoctest
julia> fifth_element = Iterators.nth(5)
(::Base.Fix2{typeof(Base.Iterators.nth), Int64}) (generic function with 2 methods)

julia> fifth_element(reshape(1:30, (5,6)))
5

julia> map(fifth_element, ("Willis", "Jovovich", "Oldman"))
('i', 'v', 'a')
```
"""
nth(n::Integer) = Base.Fix2(nth, n)

end

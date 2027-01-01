# This file is a part of Julia. License is MIT: https://julialang.org/license

"""
    raw_substring(s::AbstractString, first_index::Int, n_codeunits::Int)::SubString{typeof(s)}
    raw_substring(s::SubString{S}, first_index::Int, n_codeunits::Int)::SubString{S}

Create a substring of `s` spanning the codeunits `first_index:(first_index + n_codeunits - 1)`.

If `first_index` < 1, or `first_index + n_codeunits - 1 > ncodeunits(s)`, throw a `BoundsError`.

This function does check bounds, but does not validate that the arguments correspond to valid
start and end indices in `s`, and so the resulting substring may contain truncated characters.
The presence of truncated characters is safe and well-defined for `String`, `StringView`, and
substrings of these, but may not be permitted for custom subtypes of `AbstractString`.
For UTF-8 strings, a truncated fragment decodes as it would in a copy of the same bytes.

!!! warning
    For `AbstractString` other than `String`, `StringView` or substrings of those, callers should
    ensure that the value of `n_codeunits` does not result in truncated codeunits.

# Examples
```jldoctest
julia> s = "Hello, Bjørn!";

julia> ss = Base.raw_substring(s, 3, 10)
"llo, Bjør"

julia> typeof(ss)
SubString{String}

julia> ss2 = Base.raw_substring(ss, 3, 7)
"o, Bjø"

julia> typeof(ss2)
SubString{String}

julia> ss3 = Base.raw_substring(s, 11, 4); ss3[1] == String(ss3)[1]
true
```

!!! compat "Julia 1.14"
    This function requires at least Julia 1.14.

"""
function raw_substring end

"""
    SubString(s::AbstractString, i::Integer, j::Integer=lastindex(s))
    SubString(s::AbstractString, r::UnitRange{<:Integer})

Like [`getindex`](@ref), but returns a view into the parent string `s`
within range `i:j` or `r` respectively instead of making a copy.

The [`@views`](@ref) macro converts any string slices `s[i:j]` into
substrings `SubString(s, i, j)` in a block of code.

# Examples
```jldoctest
julia> SubString("abc", 1, 2)
"ab"

julia> SubString("abc", 1:2)
"ab"

julia> SubString("abc", 2)
"bc"
```
"""
struct SubString{T<:AbstractString} <: AbstractString
    string::T
    offset::Int
    ncodeunits::Int

    function SubString{T}(s::T, i::Int, j::Int) where T<:AbstractString
        i ≤ j || return new(s, 0, 0)
        @boundscheck begin
            checkbounds(s, i:j)
            @inbounds isvalid(s, i) || string_index_err(s, i)
            @inbounds isvalid(s, j) || string_index_err(s, j)
        end
        return new(s, i-1, nextind(s,j)-i)
    end

    global function raw_substring(s::T, first_index::Int, n_codeunits::Int) where {T <: AbstractString}
        @boundscheck if n_codeunits < 0 || first_index < 1 || (n_codeunits > ncodeunits(s) - first_index + 1)
            throw(BoundsError(s, first_index:(first_index+n_codeunits-1)))
        end
        new{T}(s, first_index - 1, n_codeunits)
    end

    global function raw_substring(s::SubString{T}, first_index::Int, n_codeunits::Int) where {T <: AbstractString}
        @boundscheck if n_codeunits < 0 || first_index < 1 || (n_codeunits > ncodeunits(s) - first_index + 1)
            throw(BoundsError(s, first_index:(first_index+n_codeunits-1)))
        end
        new{T}(s.string, first_index + s.offset - 1, n_codeunits)
    end

    # Unlike the un-parameterized SubString constructor, this function must allow creating
    # e.g. a SubString{SubString{String}}, as this type is what the user may have explicitly
    # requested.
    function SubString{T}(s::T) where {T <: AbstractString}
        new{T}(s, 0, ncodeunits(s))
    end
end

# The cases are methods of `_substring`: with more than three methods of `SubString` for an
# `AbstractString`, inference would no longer know that the result is a `SubString`.
@propagate_inbounds SubString(s::AbstractString, i::Int, j::Int) = _substring(s, i, j)::SubString
@propagate_inbounds _substring(s::T, i::Int, j::Int) where {T<:AbstractString} = SubString{T}(s, i, j)
@propagate_inbounds SubString(s::AbstractString, i::Integer, j::Integer=lastindex(s)) = SubString(s, Int(i)::Int, Int(j)::Int)
@propagate_inbounds SubString(s::AbstractString, r::AbstractUnitRange{<:Integer}) = SubString(s, first(r), last(r))

# Compute the end in the slice before flattening. The parent may have more
# continuation bytes after its last character fragment.
@propagate_inbounds function _substring_view(s::SubString, i::Int, j::Int)
    # Empty SubStrings start at the beginning of the underlying string.
    i > j && return SubString(s.string, 1, 0)
    part = SubString{typeof(s)}(s, i, j)
    return @inbounds raw_substring(s.string, s.offset + part.offset + 1, part.ncodeunits)
end
@propagate_inbounds _substring(s::SubString{<:Union{String, StringView}}, i::Int, j::Int) =
    _substring_view(s, i, j)

@propagate_inbounds function _substring(s::SubString, i::Int, j::Int)
    @boundscheck i ≤ j && checkbounds(s, i:j)
    SubString(s.string, s.offset+i, s.offset+j)
end

SubString(s::AbstractString) = @inbounds raw_substring(s, 1, Int(ncodeunits(s))::Int)
SubString(s::SubString) = s

@propagate_inbounds view(s::AbstractString, r::AbstractUnitRange{<:Integer}) = SubString(s, r)
@propagate_inbounds maybeview(s::AbstractString, r::AbstractUnitRange{<:Integer}) = view(s, r)
@propagate_inbounds maybeview(s::AbstractString, args...) = getindex(s, args...)

convert(::Type{SubString{S}}, s::AbstractString) where {S<:AbstractString} =
    SubString(convert(S, s))::SubString{S}
convert(::Type{T}, s::T) where {T<:SubString} = s

# Regex match allows only Union{String, SubString{String}} so define conversion to this type
convert(::Type{Union{String, SubString{String}}}, s::String) = s
convert(::Type{Union{String, SubString{String}}}, s::SubString{String}) = s
convert(::Type{Union{String, SubString{String}}}, s::AbstractString) = convert(String, s)::String

function String(s::SubString{String})
    parent = s.string
    copy = GC.@preserve parent unsafe_string(pointer(parent, s.offset+1), s.ncodeunits)
    return copy
end

ncodeunits(s::SubString) = s.ncodeunits
codeunit(s::SubString) = codeunit(s.string)::CodeunitType
length(s::SubString) = length(s.string, s.offset+1, s.offset+s.ncodeunits)
length(s::SubString{<:StringView}) = _length(s)
# nothrow: SubString invariants guarantee 0 ≤ offset and offset+ncodeunits ≤ ncodeunits(string),
# so the bounds-check inside `_length` cannot fail. The others are needed because of the @inbounds
# after that check.
@assume_effects :consistent :effect_free :noub :nothrow length(s::SubString{String}) = _length(s)

# If `s` starts inside a character of its parent (see `raw_substring`), iteration gives the
# continuation bytes there as characters of their own. The 3-arg `length` of the parent does
# not count them, so count from the first code unit of `s` here.
@inline function _length(s::SubString{<:Union{String, StringView}})
    i, j = s.offset+1, s.offset+s.ncodeunits
    # Always check: inference can evaluate this for an `s` that breaks the invariants above.
    checkbounds(s.string, i:j)
    return @inbounds length_continued(s.string, i, j, s.ncodeunits)
end

function codeunit(s::SubString, i::Integer)
    @boundscheck checkbounds(s, i)
    @inbounds return codeunit(s.string, s.offset + i)
end

function iterate(s::SubString, i::Integer=firstindex(s))
    i == ncodeunits(s)+1 && return nothing
    @boundscheck checkbounds(s, i)
    y = iterate(s.string, s.offset + i)
    y === nothing && return nothing
    c, i = y::Tuple{AbstractChar,Int}
    return c, i - s.offset
end

# A raw substring can also end partway through a character. Decode only its own bytes.
@inline function iterate(s::SubString{<:Union{String, StringView}}, i::Integer=firstindex(s))
    i == ncodeunits(s)+1 && return nothing
    @boundscheck checkbounds(s, i)
    return _iterate_utf8(s, Int(i))
end

# Decode in the slice in either direction, including leading continuation bytes.
@inline isvalid(s::SubString{String}, i::Integer) =
    checkbounds(Bool, s, i) && _thisind_str(s, Int(i)) == i
function iterate(r::Iterators.Reverse{<:SubString{<:Union{String, StringView}}}, i=lastindex(r.itr))
    i < 1 && return nothing
    c, _ = iterate(r.itr, i)::Tuple{Char,Int}
    return c, thisind(r.itr, i-1)
end
iterate(r::Iterators.Reverse{<:EachStringIndex{<:SubString{<:Union{String, StringView}}}}, i=lastindex(r.itr.s)) =
    i < 1 ? nothing : (i, thisind(r.itr.s, i-1))

@propagate_inbounds function getindex(s::SubString{<:Union{String, StringView}}, i::Integer)
    @boundscheck checkbounds(s, i)
    return @inbounds _getindex_utf8(s, Int(i))
end

function getindex(s::SubString, i::Integer)
    @boundscheck checkbounds(s, i)
    @inbounds return getindex(s.string, s.offset + i)
end

# `isascii(::AbstractVector)` reduces to `@inbounds codeunit(::Union{String, SubString{String}}, ::Int)`, total.
isascii(s::Union{String, SubString{String}}) = @assume_effects :nothrow :foldable isascii(codeunits(s))

function isvalid(s::SubString, i::Integer)
    ib = true
    @boundscheck ib = checkbounds(Bool, s, i)
    @inbounds return ib && isvalid(s.string, s.offset + i)::Bool
end

# This and `lastindex` are one method for both types: with more than three methods for an
# `AbstractString`, inference would no longer know the result for one.
@propagate_inbounds thisind(s::Union{String, SubString{String}}, i::Int) = _thisind_str(s, i)
@propagate_inbounds nextind(s::SubString{String}, i::Int) = _nextind_str(s, i)

# nothrow: i == ncodeunits(s) always satisfies the bounds check inside _thisind_str
# (it short-circuits when i == 0, otherwise 1 ≤ i ≤ n).
@assume_effects :nothrow lastindex(s::Union{String, SubString{String}}) = thisind(s, ncodeunits(s)::Int)

parent(s::SubString) = s.string
parentindices(s::SubString) = (s.offset + 1 : thisind(s.string, s.offset + s.ncodeunits),)

function ==(a::Union{String, SubString{String}}, b::Union{String, SubString{String}})
    sizeof(a) == sizeof(b) && _memcmp(a, b) == 0
end

function cmp(a::SubString{String}, b::SubString{String})
    c = _memcmp(a, b)
    return c < 0 ? -1 : c > 0 ? +1 : cmp(sizeof(a), sizeof(b))
end

# don't make unnecessary copies when passing substrings to C functions
cconvert(::Type{Ptr{UInt8}}, s::SubString{String}) = s
cconvert(::Type{Ptr{Int8}}, s::SubString{String}) = s

function unsafe_convert(::Type{Ptr{R}}, s::SubString{String}) where R<:Union{Int8, UInt8}
    convert(Ptr{R}, pointer(s.string)) + s.offset
end

hash(data::SubString{String}, h::UInt) =
    GC.@preserve data hash_bytes(pointer(data), sizeof(data), UInt64(h), HASH_SECRET) % UInt

_isannotated(::SubString{T}) where {T} = _isannotated(T)

string(a::String)            = String(a)
string(a::SubString{String}) = String(a)


@inline function __unsafe_string!(out, c::Char, offs::Integer) # out is a (new) String (or StringVector)
    x = bswap(reinterpret(UInt32, c))
    n = ncodeunits(c)
    GC.@preserve out begin
        unsafe_store!(pointer(out, offs), x % UInt8)
        n == 1 && return n
        x >>= 8
        unsafe_store!(pointer(out, offs+1), x % UInt8)
        n == 2 && return n
        x >>= 8
        unsafe_store!(pointer(out, offs+2), x % UInt8)
        n == 3 && return n
        x >>= 8
        unsafe_store!(pointer(out, offs+3), x % UInt8)
    end
    return n
end

@assume_effects :nothrow @inline function __unsafe_string!(out, s::String, offs::Integer)
    n = sizeof(s)
    GC.@preserve s out unsafe_copyto!(pointer(out, offs), pointer(s), n)
    return n
end

@inline function __unsafe_string!(out, s::SubString{String}, offs::Integer)
    n = sizeof(s)
    GC.@preserve s out unsafe_copyto!(pointer(out, offs), pointer(s), n)
    return n
end

@assume_effects :nothrow @inline function __unsafe_string!(out, s::Symbol, offs::Integer)
    n = sizeof(s)
    GC.@preserve s out unsafe_copyto!(pointer(out, offs), unsafe_convert(Ptr{UInt8},s), n)
    return n
end

# nothrow needed here because for v in a can't prove the indexing is inbounds.
@assume_effects :foldable :nothrow string(a::Union{Char, String, Symbol}...) = _string(a...)

string(a::Union{Char, String, SubString{String}, Symbol}...) = _string(a...)

function _string(a::Union{Char, String, SubString{String}, Symbol}...)
    n = 0
    for v in a
        # 4 types is too many for automatic Union-splitting, so we split manually
        # and allow one specializable call site per concrete type
        if v isa Char
            n += ncodeunits(v)
        elseif v isa String
            n += sizeof(v)
        elseif v isa SubString{String}
            n += sizeof(v)
        else
            n += sizeof(v::Symbol)
        end
    end
    out = _string_n(n)
    offs = 1
    for v in a
        if v isa Char
            offs += __unsafe_string!(out, v, offs)
        elseif v isa String || v isa SubString{String}
            offs += __unsafe_string!(out, v, offs)
        else
            offs += __unsafe_string!(out, v::Symbol, offs)
        end
    end
    return out
end

# don't assume effects for general integers since we cannot know their implementation
# not nothrow because r<0 throws
@assume_effects :foldable repeat(s::String, r::BitInteger) = @invoke repeat(s::String, r::Integer)

function repeat(s::Union{String, SubString{String}}, r::Integer)
    r < 0 && throw(ArgumentError(LazyString("can't repeat a string ", r, " times")))
    r = UInt(r)::UInt
    r == 0 && return ""
    r == 1 && return String(s)
    n = sizeof(s)
    n == 0 && return ""
    r > typemax(UInt) ÷ UInt(n) && throw(OutOfMemoryError())
    out = _string_n(n*r)
    if n == 1 # common case: repeating a single-byte string
        @inbounds b = codeunit(s, 1)
        memset(unsafe_convert(Ptr{UInt8}, out), b, r)
    else
        for i = 0:r-1
            GC.@preserve s out unsafe_copyto!(pointer(out, i*n+1), pointer(s), n)
        end
    end
    return out
end

function filter(f, s::Union{String, SubString{String}})
    out = StringVector(sizeof(s))
    offset = 1
    for c in s
        if f(c)
            offset += __unsafe_string!(out, c, offset)
        end
    end
    resize!(out, offset-1)
    sizehint!(out, offset-1)
    return String(out)
end

getindex(s::AbstractString, r::AbstractUnitRange{<:Integer}) = SubString(s, r)

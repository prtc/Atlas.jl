# The abundance recipe: the file a person edits (spec 04 §4).
#
# The Kurucz card stays the machine interchange — ATLAS12 reads it, other codes
# read it. What a person edits is this: a small TOML file that says, in words,
# which scale the numbers are on and which conservation rule was used. The five
# rules of §4 are what make it honest, and each one shows up as a check here:
#
#   1. the scale is always declared, never implied   -> `reference` and `kind` required
#   2. absolute vs relative is a property of the kind -> `_KINDS`, and `fill` for absolute kinds
#   3. H and He are their own block                   -> [hydrogen_helium]
#   4. conservation is explicit                       -> [hold]
#   5. whatever you type is echoed back in every scale -> `describe`, and `write_recipe(...; full=true)`

using TOML: TOML

"""
The `kind` values a recipe may declare, and whether they are relative to the
solar table or absolute (§4 rule 2).

- `xfe`, `xh` are **relative**: an element not listed is solar, by definition.
- `logeps`, `mass_fraction`, `number_fraction` are **absolute**: they must be
  complete, or the recipe must say `fill = "reference"` to take the rest from
  the solar table.
"""
const _KINDS = Dict(
    :xfe             => :relative,
    :xh              => :relative,
    :logeps          => :absolute,
    :mass_fraction   => :absolute,
    :number_fraction => :absolute,
)

"""
    read_recipe(path) -> Abundances

Read an abundance recipe (spec 04 §4) and build the `Abundances` it describes.

```toml
reference = "Asplund2009"          # required: what "solar" means

[values]
kind = "xfe"                       # required: the language the numbers are in
Fe = -1.30                         # under kind = "xfe", Fe means [Fe/H]
Ca = -0.2
Mg = +0.3

[hydrogen_helium]
Y = 0.35                           # mass fraction; or y_number; omit -> reference value

[hold]
rule = "H"                         # "H" | "Z" | "total" | "group"
```

What is checked, and why each check exists:

- `reference` and `values.kind` are **required**. A recipe that does not say
  which solar table and which scale its numbers are on is exactly the file the
  audit found on disk in 2022, and no default can recover the intent.
- An **absolute** kind must list every element, or say `fill = "reference"`. A
  partially-specified absolute composition is not a composition.
- Under a **relative** kind, an unlisted element is solar — that is what
  relative means, and it is stated in the docstring rather than left to be
  discovered.
- `[hold]` with `rule = "group"` needs `group = [...]`.

The resulting `Abundances` records the recipe path and its sha256 in its
provenance, per §4.
"""
function read_recipe(path::AbstractString)
    d = TOML.parsefile(path)
    ab = _abundances_from_recipe(d, path)
    ab
end

"""
    parse_recipe(text) -> Abundances

[`read_recipe`](@ref) from a string rather than a file, for tests and for a
recipe that arrives inside another document.
"""
parse_recipe(text::AbstractString) = _abundances_from_recipe(TOML.parse(text), "(string)")

function _abundances_from_recipe(d::AbstractDict, path)
    haskey(d, "reference") || throw(ArgumentError(
        "$path: recipe has no `reference`. Spec 04 §4 rule 1: the scale is always " *
        "declared, never implied. Add e.g. reference = \"Asplund2009\"."))
    t = solar_table(Symbol(d["reference"]))

    vals = get(d, "values", Dict{String,Any}())
    haskey(vals, "kind") || throw(ArgumentError(
        "$path: [values] has no `kind`. Spec 04 §4 rule 1: say which language the " *
        "numbers are in (xfe, xh, logeps, mass_fraction, number_fraction)."))
    kind = Symbol(vals["kind"])
    haskey(_KINDS, kind) || throw(ArgumentError(
        "$path: unknown kind $(repr(String(vals["kind"]))); expected one of " *
        join(sort(string.(collect(keys(_KINDS)))), ", ")))
    style = _KINDS[kind]

    fill_ref = lowercase(string(get(vals, "fill", ""))) == "reference"
    elements = Dict{Int,Float64}()
    for (k, v) in vals
        k in ("kind", "fill") && continue
        elements[atomic_number(Symbol(k))] = Float64(v)
    end

    hh = get(d, "hydrogen_helium", Dict{String,Any}())
    Ymass = haskey(hh, "Y") ? Float64(hh["Y"]) : nothing
    ynum = haskey(hh, "y_number") ? Float64(hh["y_number"]) : nothing
    Ymass !== nothing && ynum !== nothing && throw(ArgumentError(
        "$path: [hydrogen_helium] gives both Y and y_number; pick the one you have"))

    hold = get(d, "hold", Dict{String,Any}())
    rule = _hold_rule(hold, path)

    ab = if style === :relative
        _from_relative(kind, elements, Ymass, ynum, t, rule, path)
    else
        _from_absolute(kind, elements, fill_ref, Ymass, ynum, t, path)
    end

    prov = Provenance(source = path == "(string)" ? "recipe (string)" : abspath(path),
                      sha256 = path == "(string)" ? "" : _sha256_file(path),
                      code = "Atlas.jl read_recipe",
                      note = string("recipe kind = ", kind, ", reference = ", t.name,
                                    ", hold = ", _hold_string(rule),
                                    "; ", ab.provenance.note))
    Abundances(ab.frac_h, ab.frac_he, ab.yabund, ab.abund, ab.xrelative;
               reference = ab.reference, provenance = prov)
end

function _hold_rule(hold::AbstractDict, path)
    isempty(hold) && return :H
    r = Symbol(get(hold, "rule", "H"))
    if r === :group
        haskey(hold, "group") || throw(ArgumentError(
            "$path: [hold] rule = \"group\" needs group = [\"C\", \"N\", \"O\"]"))
        return :group => Tuple(Symbol.(hold["group"]))
    end
    r in (:H, :Z, :total) || throw(ArgumentError(
        "$path: unknown hold rule $(repr(String(r))); expected H, Z, total or group"))
    r
end

_hold_string(r) = r isa Pair ? string("group ", last(r)) : string(r)

"Relative kinds (`xfe`, `xh`): unlisted elements are solar, Fe carries the metallicity."
function _from_relative(kind, elements, Ymass, ynum, t, rule, path)
    fehv = 0.0
    offsets = Dict{Symbol,Float64}()
    for (Z, v) in elements
        if Z == 26
            # Under kind = "xfe", Fe means [Fe/H] (§4's own comment on the example
            # file); under kind = "xh" it means the same thing by definition.
            fehv = v
        elseif Z <= 2
            throw(ArgumentError("$path: hydrogen and helium belong in [hydrogen_helium], " *
                                "not in [values] (spec 04 §4 rule 3)"))
        else
            offsets[element_symbol(Z)] = v
        end
    end

    Yarg = _Y_argument(Ymass, ynum, t, path)
    ab = kind === :xfe ?
        Abundances(; feh = fehv, xfe = offsets, Y = Yarg, reference = t.name) :
        Abundances(; feh = fehv, xh = offsets, Y = Yarg, reference = t.name)

    # A non-default conservation rule is applied element by element, on top of
    # the scaled-solar base, so that the rule is what the file says rather than
    # what the constructor happens to do.
    if rule !== :H
        for (el, d) in sort(collect(offsets); by = first)
            ab = vary(_without_offset(ab, el, d), el, d; hold = rule)
        end
    end
    ab
end

"Undo a dex offset the constructor already applied, so `vary` can apply it under the declared rule."
function _without_offset(ab::Abundances, el, d)
    Z = atomic_number(el)
    yab = copy(ab.yabund); xrel = copy(ab.xrelative)
    yab[Z] -= d
    xrel[Z] -= d
    Abundances(ab.frac_h, ab.frac_he, yab, ab.abund, xrel;
               reference = ab.reference, provenance = ab.provenance)
end

function _Y_argument(Ymass, ynum, t, path)
    ynum === nothing || throw(ArgumentError(
        "$path: y_number is not implemented yet — the constructor solves from the helium " *
        "*mass* fraction Y (spec 00 §B.5 trap 2). Convert, or give Y."))
    Ymass
end

"Absolute kinds: the numbers stand alone and must be complete unless `fill = \"reference\"`."
function _from_absolute(kind, elements, fill_ref, Ymass, ynum, t, path)
    ynum === nothing || throw(ArgumentError("$path: y_number is not implemented yet; give Y"))

    listed = Set(keys(elements))
    if !fill_ref
        missing_metals = [Z for Z in 3:NELEM if t.abund[Z] > -19.99 && !(Z in listed)]
        isempty(missing_metals) || throw(ArgumentError(
            "$path: kind = \"$kind\" is absolute (spec 04 §4 rule 2), so it must be complete, " *
            "but $(length(missing_metals)) elements are missing (first: " *
            join(string.(element_symbol.(missing_metals[1:min(5,end)])), ", ") *
            "). Add them, or set fill = \"reference\" in [values] to take the rest from $(t.name)."))
    end

    kind === :logeps || throw(ArgumentError(
        "$path: kind = \"$kind\" is recognised by the format but not implemented yet; " *
        "logeps is. Mass- and number-fraction entry needs the porch to say whether a " *
        "partially-listed set renormalizes (see the T3 session note)."))

    # A(X) = card + 12 - log10(nx)  =>  card = A(X) - 12 + log10(nx)
    nx = Ymass === nothing ? t.frac_h : NaN
    ny = Ymass === nothing ? t.frac_he : NaN
    if Ymass !== nothing
        # Solve H/He from Y and the metal mass fraction the listed abundances imply.
        # Done iteratively because Z depends on nx, which depends on Z: two passes
        # converge to machine precision here because the metals are ~1e-3 of the total.
        nx, ny = t.frac_h, t.frac_he
        for _ in 1:50
            cards = Dict(Z => (get(elements, Z, logeps(t, Z)) - 12 + log10(nx)) for Z in 3:NELEM)
            nzv = sum(exp10(v) for v in values(cards))
            mzv = sum(exp10(cards[Z]) * ATOMIC_WEIGHT[Z] for Z in 3:NELEM) / nzv
            nx2, ny2, _ = _solve_nx_ny_nz_from_YZ(
                Ymass,
                # Z mass fraction implied by the listed A(X) at the current nx
                let M = nx*ATOMIC_WEIGHT[1] + ny*ATOMIC_WEIGHT[2] + nzv*mzv
                    nzv * mzv / M
                end,
                ATOMIC_WEIGHT[1], ATOMIC_WEIGHT[2], mzv)
            converged = abs(nx2 - nx) < 1e-14 && abs(ny2 - ny) < 1e-14
            nx, ny = nx2, ny2
            converged && break
        end
    end

    yab = fill(NaN, NELEM)
    abund = zeros(NELEM)
    xrel = zeros(NELEM)
    for Z in 3:NELEM
        ax = get(elements, Z, logeps(t, Z))
        card = ax - 12 + log10(nx)
        abund[Z] = card
        xrel[Z] = 0.0
        yab[Z] = card
    end
    yab[1] = nx
    yab[2] = ny
    Abundances(nx, ny, yab, abund, xrel; reference = string(t.name),
               provenance = Provenance(source = "computed", code = "Atlas.jl read_recipe",
                                       note = "absolute kind $kind" * (fill_ref ? ", rest filled from reference" : "")))
end

"""
    write_recipe(io, ab; kind=:xfe, full=false, hold=:H)
    write_recipe(path, ab; kwargs...)

Write the recipe that would rebuild `ab` (spec 04 §4).

`full=false` writes the short form: only the elements that differ from the
reference, which is the file a person hand-edits. `full=true` writes the
**full-table form** of §4 — every element on its own line in the declared kind —
which is rule 5's echo saved to a file: edit any line, read it back.

`kind` is the language the numbers are written in (`:xfe`, `:xh`, `:logeps`).
Whichever it is, it is written into the file, because §4 rule 1 says the scale
is never implied.
"""
function write_recipe(io::IO, ab::Abundances; kind::Symbol = :xfe,
                      full::Bool = false, hold = :H)
    haskey(_KINDS, kind) || throw(ArgumentError(
        "unknown kind $(repr(kind)); expected one of " *
        join(sort(string.(collect(keys(_KINDS)))), ", ")))
    kind in (:xfe, :xh, :logeps) || throw(ArgumentError(
        "write_recipe can write xfe, xh and logeps; $(kind) is recognised by the " *
        "format but not implemented (see the T3 session note)"))
    _has_reference(ab) || throw(ArgumentError(
        "this Abundances states no solar reference, and a recipe without one is exactly " *
        "what spec 04 §4 rule 1 forbids"))
    t = _reference_table(ab.reference)

    println(io, "# written by Atlas.jl write_recipe")
    println(io, "# ", ab.provenance.note)
    println(io, "reference = ", repr(string(t.name)))
    println(io)
    println(io, "[values]")
    println(io, "kind = ", repr(string(kind)))
    if kind !== :logeps
        println(io, @sprintf("Fe = %+.4f", feh(ab)),
                "   # [Fe/H]; every other element below is [", kind === :xfe ? "X/Fe" : "X/H", "]")
    end
    for Z in 3:NELEM
        isnan(ab.yabund[Z]) && continue
        ab.abund[Z] <= -19.99 && !full && continue
        Z == 26 && kind !== :logeps && continue
        v = kind === :xfe ? xfe(ab, Z) : kind === :xh ? xh(ab, Z) : logeps(ab, Z)
        if !full && kind !== :logeps && abs(v) < 5e-5
            continue                       # solar by definition under a relative kind
        end
        println(io, @sprintf("%-2s = %+.4f", strip(ELEM[Z]), v))
    end

    X, Yv, Zv = mass_fractions(ab)
    println(io)
    println(io, "[hydrogen_helium]")
    println(io, @sprintf("Y = %.5f            # helium MASS fraction (X = %.5f, Z = %.6f)", Yv, X, Zv))
    println(io)
    println(io, "[hold]")
    if hold isa Pair
        println(io, "rule = \"group\"")
        println(io, "group = [", join(repr.(string.(last(hold))), ", "), "]")
    else
        println(io, "rule = ", repr(string(hold)))
    end
    println(io)
    println(io, @sprintf("# Σ number fractions of the card this describes: %.8f", sum_fractions(ab)))
    nothing
end

function write_recipe(path::AbstractString, ab::Abundances; kwargs...)
    open(path, "w") do io
        write_recipe(io, ab; kwargs...)
    end
end

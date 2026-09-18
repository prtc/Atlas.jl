# The abundance recipe: the file a person edits (spec 04 §4).
#
# The Kurucz card stays the machine interchange — ATLAS12 reads it, other codes
# read it. What a person edits is this: a small TOML file that says, in words,
# which scale the numbers are on and which conservation rule was used. The five
# rules of §4 are what make it honest, and each one shows up as a check here:
#
#   1. the scale is always declared, never implied   -> `reference` and `kind` required
#   2. absolute vs relative is a property of the kind -> `_KINDS`; for absolute kinds the
#      partial-list rule of the 2026-09-18 porch ruling (listed binds exactly, unlisted
#      fills from the reference at [X/H] = 0, a declared total scales only the fill)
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

    # Under kind = "mass_fraction" an isochrone user writes X, Y and Z in
    # [values] as the three totals (spec 04 §4: "writes kind = "mass_fraction"
    # with X, Y, Z and is done"). Everywhere else `Y` is yttrium and `X` is not
    # an element at all, so the totals are only recognised under that kind —
    # a bare `Y = 0.28` under kind = "logeps" still means yttrium, loudly.
    totals_kind = kind === :mass_fraction
    Xtot = totals_kind && haskey(vals, "X") ? Float64(vals["X"]) : nothing
    Ytot = totals_kind && haskey(vals, "Y") ? Float64(vals["Y"]) : nothing
    Ztot = totals_kind && haskey(vals, "Z") ? Float64(vals["Z"]) : nothing

    elements = Dict{Int,Float64}()
    for (k, v) in vals
        k in ("kind", "fill") && continue
        totals_kind && k in ("X", "Y", "Z") && continue    # totals, not elements
        elements[atomic_number(Symbol(k))] = Float64(v)
    end
    # Rule 3's declared total travels to _from_absolute under its own key.
    Ztot === nothing || (elements[_TOTAL_Z] = Ztot)

    if Xtot !== nothing && Ytot !== nothing && Ztot !== nothing
        s3 = Xtot + Ytot + Ztot
        isapprox(s3, 1.0; atol = 1e-6) || throw(ArgumentError(
            "$path: [values] declares X + Y + Z = $s3, not 1. Mass fractions of a " *
            "composition sum to one by definition; fix them or give only two of the three."))
    end

    hh = get(d, "hydrogen_helium", Dict{String,Any}())
    Ymass = haskey(hh, "Y") ? Float64(hh["Y"]) : nothing
    ynum = haskey(hh, "y_number") ? Float64(hh["y_number"]) : nothing
    Ymass !== nothing && ynum !== nothing && throw(ArgumentError(
        "$path: [hydrogen_helium] gives both Y and y_number; pick the one you have"))
    # A Y declared among the mass-fraction totals means the same thing as one in
    # [hydrogen_helium]; saying it twice, differently, is a contradiction.
    if Ytot !== nothing
        if Ymass === nothing && ynum === nothing
            Ymass = Ytot
        elseif Ymass !== nothing && !isapprox(Ymass, Ytot; atol = 1e-9)
            throw(ArgumentError(
                "$path: [values] Y = $Ytot and [hydrogen_helium] Y = $Ymass disagree"))
        end
    end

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

"""
    _Y_argument(Ymass, ynum, t, path) -> Union{Nothing,Float64}

The helium **mass** fraction to hand the constructor, from whichever of `Y` or
`y_number` the recipe gave (spec 04 §4 rule 3).

`Y` passes through. `y_number` is the helium *number* fraction of all nuclei,
which is what a Kurucz card states directly and what some people have; converting
it to a mass fraction needs the metals' mass, and the metals' share depends on
the hydrogen fraction, so the reference's metal-to-hydrogen ratio is what closes
it.

§B.5 trap 2 in the other direction: a person who writes `y_number = 0.12120` and
a person who writes `Y = 0.35` are not saying the same thing, and the recipe has
to carry which one they meant.
"""
function _Y_argument(Ymass, ynum, t, path)
    Ymass === nothing || return Float64(Ymass)
    ynum === nothing && return nothing

    ny = Float64(ynum)
    0 < ny < 1 || throw(ArgumentError(
        "$path: y_number = $ny is not a number fraction in (0, 1)"))

    # nz/nx is held at the reference ratio (the metals are scaled-solar unless the
    # recipe says otherwise), so ny plus nx + ny + nz = 1 pins nx and nz, and the
    # helium MASS fraction follows from the three masses.
    k = total_metal_fraction(t) / t.frac_h          # nz / nx at the reference
    nx = (1 - ny) / (1 + k)
    nz = k * nx
    mz = mean_metal_weight(t)
    M = nx * ATOMIC_WEIGHT[1] + ny * ATOMIC_WEIGHT[2] + nz * mz
    ny * ATOMIC_WEIGHT[2] / M
end

"The pseudo-element key a declared total metal mass fraction `Z` is parked under."
const _TOTAL_Z = -1

"""
    _from_absolute(kind, elements, fill_ref, Ymass, ynum, t, path) -> Abundances

The absolute recipe kinds — `logeps`, `mass_fraction`, `number_fraction` —
under the porch's rule of 2026-09-18 (spec 04 §4 rule 2):

1. **Listed elements bind exactly as written.** Whatever the recipe declares, the
   result carries, in that element's declared kind. Nothing the recipe stated is
   rescaled.
2. **Unlisted elements fill from the reference at `[X/H] = 0`** — the solar
   pattern relative to hydrogen, not a renormalized version of it.
3. **A declared total binds too.** If `Z` is declared, the *unlisted* metals are
   the reference pattern scaled so that `Σ_metals = Z − Σ_listed`. The listed
   ones keep their declared values; only the fill moves.

So `fill = "reference"` is no longer the only thing that makes a partial list
legal: rule 2 gives an unlisted element a meaning. `fill` is still accepted, and
a declared total also unlocks a partial list; without either, an incomplete
absolute list still errors, because silently filling ninety elements a person
forgot is the implicit decision §4 exists to prevent.

All three kinds reduce to one thing — a target number fraction per element — so
they share a single solver. The circularity (a mass fraction depends on the total
mass, which depends on every other element) is resolved by a fixed point, the
same one the `logeps` path already used; the metals are ~1e-3 of the total, so it
contracts in a handful of passes.
"""
function _from_absolute(kind, elements, fill_ref, Ymass, ynum, t, path)
    Yarg = _Y_argument(Ymass, ynum, t, path)

    # A declared total metal mass fraction is not an element; it was parked under
    # _TOTAL_Z by the caller and comes out before anything else looks at `elements`.
    Zdecl = pop!(elements, _TOTAL_Z, nothing)

    kind in (:logeps, :mass_fraction, :number_fraction) || throw(ArgumentError(
        "$path: unknown absolute kind $(repr(kind))"))
    Zdecl === nothing || kind === :mass_fraction || throw(ArgumentError(
        "$path: a declared total Z is a mass fraction, so it belongs with " *
        "kind = \"mass_fraction\"; this recipe says kind = \"$kind\""))

    listed = Set(keys(elements))
    if !fill_ref && Zdecl === nothing
        missing_metals = [Z for Z in 3:NELEM if t.abund[Z] > -19.99 && !(Z in listed)]
        isempty(missing_metals) || throw(ArgumentError(
            "$path: kind = \"$kind\" is absolute (spec 04 §4 rule 2), so it must be complete, " *
            "but $(length(missing_metals)) elements are missing (first: " *
            join(string.(element_symbol.(missing_metals[1:min(5,end)])), ", ") *
            "). Add them, set fill = \"reference\" in [values] to take the rest from " *
            "$(t.name) at [X/H] = 0, or declare a total Z so the fill can be scaled to it."))
    end

    # ---- the fixed point --------------------------------------------------
    # Unknowns are nx and ny; everything else is a function of them plus the
    # recipe. Start at the reference and iterate to machine precision.
    nx, ny = t.frac_h, t.frac_he
    # The total mass of the current iterate. A declared mass fraction is relative
    # to it, so it is part of the fixed point rather than a constant.
    M = nx * ATOMIC_WEIGHT[1] + ny * ATOMIC_WEIGHT[2] +
        sum(exp10(t.abund[z]) * ATOMIC_WEIGHT[z] for z in 3:NELEM)
    nmetal = Dict{Int,Float64}()
    converged = false
    for _ in 1:200
        nmetal = Dict{Int,Float64}()
        for Z in 3:NELEM
            haskey(elements, Z) || continue
            nmetal[Z] = _target_number_fraction(kind, elements[Z], Z, nx, ny, t, M)
        end
        # rule 2: the unlisted elements are the reference pattern at [X/H] = 0
        fill_zs = [Z for Z in 3:NELEM if !haskey(elements, Z)]
        nfill = Dict(Z => exp10(t.abund[Z]) * (nx / t.frac_h) for Z in fill_zs)
        # rule 3: a declared total scales the fill, never the listed values
        Zdecl === nothing || (nfill = _scale_fill_to_total(Zdecl, nmetal, nfill, nx, ny, path))
        merge!(nmetal, nfill)

        nz = sum(values(nmetal))
        mz = nz > 0 ? sum(nmetal[Z] * ATOMIC_WEIGHT[Z] for Z in keys(nmetal)) / nz :
                      mean_metal_weight(t)

        nx2, ny2 = if Yarg !== nothing
            M = nx * ATOMIC_WEIGHT[1] + ny * ATOMIC_WEIGHT[2] + nz * mz
            a, b, _ = _solve_nx_ny_nz_from_YZ(Yarg, nz * mz / M,
                                              ATOMIC_WEIGHT[1], ATOMIC_WEIGHT[2], mz)
            (a, b)
        else
            # No helium statement: hold the reference's H:He number ratio and let
            # the metals take their share, so the fractions sum to one.
            r = t.frac_he / t.frac_h
            x = (1 - nz) / (1 + r)
            (x, r * x)
        end
        (nx2 > 0 && ny2 > 0) || throw(ArgumentError(
            "$path: the declared values leave no room for hydrogen and helium " *
            "(nx = $nx2, ny = $ny2). Check the totals against the listed abundances."))
        M2 = nx2 * ATOMIC_WEIGHT[1] + ny2 * ATOMIC_WEIGHT[2] +
             sum(nmetal[Z] * ATOMIC_WEIGHT[Z] for Z in keys(nmetal))
        converged = abs(nx2 - nx) < 1e-15 && abs(ny2 - ny) < 1e-15 &&
                    abs(M2 - M) < 1e-14 * max(1.0, abs(M))
        nx, ny, M = nx2, ny2, M2
        converged && break
    end
    converged || throw(ArgumentError(
        "$path: the absolute-kind solve did not converge. That usually means the declared " *
        "totals contradict the listed abundances."))

    yab = fill(NaN, NELEM)
    abund = zeros(NELEM)
    xrel = zeros(NELEM)
    for Z in 3:NELEM
        n = nmetal[Z]
        card = n > 0 ? log10(n) : -20.0
        abund[Z] = card
        xrel[Z] = 0.0
        yab[Z] = card
    end
    yab[1] = nx
    yab[2] = ny

    nlisted = length(elements)
    note = string("absolute kind ", kind,
                  @sprintf(", %d element(s) declared", nlisted),
                  nlisted == 97 ? "" : ", unlisted filled from reference at [X/H] = 0",
                  Zdecl === nothing ? "" : @sprintf(", fill scaled to declared Z = %.6f", Zdecl),
                  Yarg === nothing ? "" : @sprintf(", Y = %.5f", Yarg))
    Abundances(nx, ny, yab, abund, xrel; reference = string(t.name),
               provenance = Provenance(source = "computed", code = "Atlas.jl read_recipe",
                                       note = note))
end

"""
    _target_number_fraction(kind, value, Z, nx, ny, t) -> Float64

What a listed element's declared value means as a number fraction of all nuclei,
evaluated at the current H and He fractions.

- `logeps`          : A(X) = 12 + log10(N_X/N_H)  ⟹  N_X = nx · 10^(A(X) − 12)
- `number_fraction` : the value already *is* N_X/N_total, so it binds directly —
  this is the one kind with no conversion and no iteration.
- `mass_fraction`   : the value is m_X/M, so N_X = value · M / m_X. `M` is the
  total mass of the **current** iterate, passed in by the caller; using a
  reference-pattern estimate instead leaves a declared mass fraction a few parts
  in 1e-3 off its declared value, which breaks rule 1.
"""
function _target_number_fraction(kind, value, Z, nx, ny, t, M)
    v = Float64(value)
    if kind === :logeps
        nx * exp10(v - 12)
    elseif kind === :number_fraction
        v
    else                                     # :mass_fraction
        v * M / ATOMIC_WEIGHT[Z]
    end
end

"""
    _scale_fill_to_total(Zdecl, nmetal, nfill, nx, ny, path) -> Dict

Rule 3: a declared total binds. Scale the **unlisted** metals by one factor so
that the metals reach the declared metal mass fraction `Zdecl`, leaving every
listed element exactly as the recipe wrote it.

With `mh` the hydrogen-plus-helium mass, `m_listed` the declared metals' mass and
`m_fill` the fill's mass at factor one, `Z = (m_listed + f·m_fill) / (mh +
m_listed + f·m_fill)` gives

    f = (Z·mh − (1 − Z)·m_listed) / ((1 − Z)·m_fill)

A non-positive `f` means the listed metals alone already reach the declared
total. That is a contradiction in the recipe, so it is reported rather than
absorbed by quietly clipping the fill to zero.
"""
function _scale_fill_to_total(Zdecl, nmetal, nfill, nx, ny, path)
    isempty(nfill) && return nfill
    target = Float64(Zdecl)
    0 < target < 1 || throw(ArgumentError("$path: declared Z = $target is not in (0, 1)"))

    m_listed = isempty(nmetal) ? 0.0 : sum(nmetal[Z] * ATOMIC_WEIGHT[Z] for Z in keys(nmetal))
    m_fill = sum(nfill[Z] * ATOMIC_WEIGHT[Z] for Z in keys(nfill))
    mh = nx * ATOMIC_WEIGHT[1] + ny * ATOMIC_WEIGHT[2]

    f = (target * mh - (1 - target) * m_listed) / ((1 - target) * m_fill)
    f > 0 || throw(ArgumentError(
        "$path: the listed metals alone already reach or exceed the declared Z = $target, " *
        "so nothing is left for the unlisted ones. Lower a listed value or raise Z."))
    Dict(Z => v * f for (Z, v) in nfill)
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

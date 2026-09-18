# The human interface to `Abundances` (T3, spec 00 §B.5 and spec 04 §4).
#
# T2 built the struct and the card block a .mod header carries. This file is
# everything a person touches: the keyword constructor an astronomer would
# write, the accessors that answer "what is [Fe/H]" in each of the scales people
# actually use, the standalone card reader/writer for ~/calc_stars/xyz/*.txt, the
# `vary` constraint API, and the TOML recipe format.
#
# One rule runs through all of it (§B.5, normalization policy): **the Julia side
# never assumes and never silently fixes.** ATLAS12 uses XABUND exactly as the
# card states it, so a card whose fractions do not sum to one changes the total
# particle count and nothing downstream notices. Here, reading such a card warns
# or errors, writing one is refused unless the caller says which fix they want,
# and every derived quantity is computed from what the card says rather than
# from what it ought to say.

using Printf: @sprintf

# ---------------------------------------------------------------------------
# element symbols <-> atomic number
# ---------------------------------------------------------------------------

"""
Atomic number by element symbol, built from [`ELEM`](@ref).

Keys are the symbols with Kurucz's blank padding stripped and `Symbol`-ised, so
`:Fe`, `:H`, `:C`. Element 93 is keyed both as `:NP` (Kurucz's spelling, which
the `.mod` files carry and the writer must preserve) and as `:Np`, so a person
writing the correct symbol is not punished for it.
"""
const ELEM_Z = let d = Dict{Symbol,Int}()
    for Z in 1:NELEM
        d[Symbol(strip(ELEM[Z]))] = Z
    end
    d[:Np] = 93                       # ELEM[93] is "NP"; accept the real spelling too
    d
end

"""
    atomic_number(x) -> Int

The atomic number of an element given as a symbol (`:Fe`), a string (`"Fe"`) or
an integer (returned unchanged after a range check).

Throws on an unknown symbol rather than guessing: a typo in an abundance recipe
is a science error, not a formatting one.
"""
function atomic_number(sym::Symbol)
    haskey(ELEM_Z, sym) || throw(ArgumentError("unknown element symbol $(repr(sym))"))
    ELEM_Z[sym]
end
atomic_number(s::AbstractString) = atomic_number(Symbol(strip(s)))
function atomic_number(Z::Integer)
    1 <= Z <= NELEM || throw(ArgumentError("atomic number $Z outside 1:$NELEM"))
    Int(Z)
end

"""
    element_symbol(Z) -> Symbol

The element symbol for atomic number `Z`, as ATLAS12 spells it (so `93` gives
`:NP`, see [`ELEM`](@ref)).
"""
element_symbol(Z::Integer) = Symbol(strip(ELEM[atomic_number(Z)]))

# ---------------------------------------------------------------------------
# the quantities a card states, read off the struct
# ---------------------------------------------------------------------------

"""
    number_fraction(ab, Z) -> Float64

`XABUND(Z)`: the number fraction of element `Z` among all nuclei, exactly as
ATLAS12 forms it (atlas12.for 2223-2228).

- `Z = 1, 2` : the stored `frac_h`, `frac_he`, used as written.
- `Z ≥ 3`    : `10^(yabund[Z])` — the printed `ABUNDANCE CHANGE` value, which
  already carries the scaling, because `READIN` folds `log10(SCALE)` into
  `XRELATIVE` and the card states `ABUND + XRELATIVE`.

Not renormalized. `sum(number_fraction(ab, Z) for Z in 1:99)` is
[`sum_fractions`](@ref) and need not be 1.
"""
function number_fraction(ab::Abundances, el)
    z = atomic_number(el)
    z == 1 && return ab.frac_h
    z == 2 && return ab.frac_he
    v = ab.yabund[z]
    isnan(v) ? 0.0 : exp10(v)
end

"""
    sum_fractions(ab) -> Float64

`nx + ny + Σ_{Z≥3} XABUND(Z)`: the total number fraction the card actually
states.

**This is the number the normalization policy of §B.5 is about.** ATLAS12 does
not renormalize, so a card summing to 1.00014 silently carries 0.014 % more
nuclei than it claims to. The 2022 element-varied cards do exactly that, by
design (`vary(...; hold=:H)` adds atoms rather than redistributing them), and
the audit measured it. Nothing here corrects it; [`describe`](@ref) prints it and
[`write_kurucz_card`](@ref) refuses to write an unnormalized card silently.
"""
sum_fractions(ab::Abundances) =
    ab.frac_h + ab.frac_he + sum(number_fraction(ab, Z) for Z in 3:NELEM)

"""
    logeps(ab, el) -> Float64

A(X) = 12 + log10(N_X / N_H), the scale the literature quotes.

**The trap this function exists to remove** (§B.5 trap 1, and the "0.04 dex"
that bit the JPAS work): Kurucz's Z ≥ 3 card value is log10(N_Z / N_total), not
log10(N_Z / N_H). The conversion is

    A(X) = card + 12 − log10(frac_h)

and with the solar `frac_h = 0.92068` that last term is **−0.0359 dex**. It
cancels in any ratio of two elements, which is why `[X/Fe]` never noticed, and
does not cancel in an absolute abundance, which is why A(X) did.

For hydrogen this returns 12.0 by definition.
"""
function logeps(ab::Abundances, el)
    Z = atomic_number(el)
    Z == 1 && return 12.0
    log10(number_fraction(ab, Z) / ab.frac_h) + 12.0
end

"""
    logeps(table::SolarTable, el) -> Float64

The same quantity for a shipped solar table, so `[X/H]` comparisons have
something to be relative to.
"""
function logeps(t::SolarTable, el)
    Z = atomic_number(el)
    Z == 1 && return 12.0
    Z == 2 && return log10(t.frac_he / t.frac_h) + 12.0
    log10(exp10(t.abund[Z]) / t.frac_h) + 12.0
end

"""
    xh(ab, el; reference=ab.reference) -> Float64

`[X/H]` = A(X) − A(X)_⊙ against the named solar table.

The `log10(N/N_total)` offset cancels here only if both sides use the same
`frac_h`; they generally do not (a metal-poor card has a larger `frac_h` than
the Sun), and this function does the arithmetic properly rather than assuming.
"""
xh(ab::Abundances, el; reference = ab.reference) =
    logeps(ab, el) - logeps(_reference_table(reference), el)

"""
    feh(ab; reference=ab.reference) -> Float64

`[Fe/H]`, the grid's own coordinate.

Identical to `xh(ab, :Fe)`, spelled out because it is the quantity every card in
`~/calc_stars/xyz/` is labelled by, and because the audit's
`reference_abundance_cards.csv` column `feh` is defined exactly this way:
`log10(SCALE · 10^abund_Fe / nx) − log10(10^abund_Fe,⊙ / nx_⊙)`, which is the
same expression once the scale has been folded into the printed card value.
"""
feh(ab::Abundances; reference = ab.reference) = xh(ab, :Fe; reference)

"""
    xfe(ab, el; reference=ab.reference) -> Float64

`[X/Fe]` = `[X/H]` − `[Fe/H]`. Zero for iron by construction.
"""
xfe(ab::Abundances, el; reference = ab.reference) =
    xh(ab, el; reference) - feh(ab; reference)

"""
    mass_fractions(ab) -> (X, Y, Z)

Hydrogen, helium and metal **mass** fractions, computed from the number
fractions the card states and the package's atomic-weight table
([`ATOMIC_WEIGHT`](@ref), NIST via `~/calc_stars/xyz/atomic_weights.txt`).

    X = nx·m_H / M,  Y = ny·m_He / M,  Z = Σ_{Z≥3} n_Z·m_Z / M,
    M = nx·m_H + ny·m_He + Σ n_Z·m_Z

Note `X + Y + Z == 1` **always**, even for a card whose number fractions do not
sum to one, because the mass fractions are normalized by the card's own total
mass `M`. That is what makes them views rather than independent state, and it is
why an unnormalized card is invisible here and visible in [`sum_fractions`](@ref).
This matches how the audit computed the `Y` and `Z` columns of
`reference_abundance_cards.csv`.

**Trap 2 of §B.5**: the `Y0.15` / `Y0.35` cards vary this `Y`, the *mass*
fraction, not `frac_he`.
"""
function mass_fractions(ab::Abundances)
    mh = ab.frac_h * ATOMIC_WEIGHT[1]
    mhe = ab.frac_he * ATOMIC_WEIGHT[2]
    mz = 0.0
    for Z in 3:NELEM
        mz += number_fraction(ab, Z) * ATOMIC_WEIGHT[Z]
    end
    M = mh + mhe + mz
    (mh / M, mhe / M, mz / M)
end

"""
    mean_metal_weight(t::SolarTable) -> Float64

`mz`, the number-weighted mean atomic weight of the metals of a solar table:
`Σ n_Z m_Z / Σ n_Z` over Z ≥ 3.

For Asplund 2009 this is 17.5528, which is the value Yong's derivation uses and
which the audit reproduced. It is the constant that makes the (Y, Z) → (nx, ny, nz)
system linear: it lets `Z_mass = nz·mz / M` stand in for the full sum.
"""
function mean_metal_weight(t::SolarTable)
    num = 0.0
    den = 0.0
    for Z in 3:NELEM
        n = exp10(t.abund[Z])
        num += n * ATOMIC_WEIGHT[Z]
        den += n
    end
    num / den
end

"""
    total_metal_fraction(t::SolarTable) -> Float64

`nz`, the summed number fraction of the metals of a solar table: `Σ_{Z≥3} 10^abund_Z`.
For Asplund 2009, 9.496128e-4.
"""
total_metal_fraction(t::SolarTable) = sum(exp10(t.abund[Z]) for Z in 3:NELEM)

_reference_table(r) = solar_table(r isa AbstractString ? Symbol(_reference_key(r)) : r)

# A stored `reference` is free text ("Asplund 2009 (Kurucz convention), ...").
# Map the ones we ship onto their key; anything else is an error rather than a
# guess, because §4 rule 1 says the scale is never implied.
function _reference_key(s::AbstractString)
    t = lowercase(s)
    occursin("asplund", t) && return :Asplund2009
    (occursin("grevesse", t) || occursin("gs98", t)) && return :GS98
    isempty(strip(s)) && throw(ArgumentError(
        "this Abundances carries no solar reference, so [X/H] is undefined; " *
        "pass reference=:Asplund2009 or :GS98 explicitly"))
    throw(ArgumentError("unrecognised solar reference $(repr(s)); " *
                        "pass a key explicitly (:Asplund2009, :GS98)"))
end

# ---------------------------------------------------------------------------
# the constructor an astronomer would write
# ---------------------------------------------------------------------------

"""
    _solve_nx_ny_nz_from_YZ(Ymass, Zmass, mx, my, mz) -> (nx, ny, nz)

The (Y, Z) → (nx, ny, nz) problem as one 3×3 linear system, which is the
reference implementation the 2026-09-17 audit settled on
(`test/reference/abundances/reference_abundances.py`; Yong's A…I terms and
`xyz.R` give the same numbers and stay as a cross-check, not as the definition).

The three equations, with M = nx·mx + ny·my + nz·mz:

    Y·M = ny·my        →  Y·mx·nx + (Y·my − my)·ny + Y·mz·nz = 0
    Z·M = nz·mz        →  Z·mx·nx + Z·my·ny + (Z·mz − mz)·nz = 0
    nx + ny + nz = 1

`mz` is the solar table's mean metal weight, which is what makes the metals
collapse to a single unknown: the composition is scaled-solar, so their relative
proportions — and hence their mean weight — do not change with the scaling.
"""
function _solve_nx_ny_nz_from_YZ(Ymass::Float64, Zmass::Float64,
                                 mx::Float64, my::Float64, mz::Float64)
    A = [Ymass*mx  (Ymass*my - my)  Ymass*mz
         Zmass*mx  Zmass*my         (Zmass*mz - mz)
         1.0       1.0              1.0]
    v = A \ [0.0, 0.0, 1.0]
    (v[1], v[2], v[3])
end

"""
    _solve_nx_ny_nz_from_Y_feh(Ymass, feh, nx_sun, nz_sun, mx, my, mz) -> (nx, ny, nz)

The (Y, [Fe/H]) → (nx, ny, nz) variant. Same first and third rows; the second
row says that [Fe/H] fixes the *ratio* nz/nx, because the metals are scaled-solar
and so [Fe/H] = log10((nz/nx)/(nz_⊙/nx_⊙)):

    nz = k·nx  with  k = 10^feh · nz_⊙ / nx_⊙   →  −k·nx + nz = 0

This is the path the He-varied grid cards were built along: they hold [Fe/H]
while moving Y, which is why the audit found Z/X constant across them.
"""
function _solve_nx_ny_nz_from_Y_feh(Ymass::Float64, feh::Float64,
                                    nx_sun::Float64, nz_sun::Float64,
                                    mx::Float64, my::Float64, mz::Float64)
    k = exp10(feh) * nz_sun / nx_sun
    A = [Ymass*mx  (Ymass*my - my)  Ymass*mz
         -k        0.0              1.0
         1.0       1.0              1.0]
    v = A \ [0.0, 0.0, 1.0]
    (v[1], v[2], v[3])
end

"""
    Abundances(; feh=0.0, xfe=Dict(), xh=Dict(), Y=nothing, Z=nothing,
                 reference=:Asplund2009, scale=nothing, provenance=..., note="")

Build an abundance set the way an astronomer states one: a metallicity, some
per-element offsets, optionally a helium mass fraction.

Arguments, all keyword:

- `feh`       : `[Fe/H]`, i.e. the scaled-solar metallicity of every metal
                before `xfe`/`xh` are applied. Default 0.
- `xfe`       : `Dict(:Mg => +0.3, :Ca => -0.2)`, per-element `[X/Fe]` offsets in
                dex. Elements not named are scaled-solar. Iron may not appear
                here (`[Fe/Fe]` is zero by construction); use `feh`.
- `xh`        : per-element `[X/H]` offsets, as an alternative spelling. An
                element may appear in `xfe` or `xh`, not both.
- `Y`         : helium **mass** fraction (§B.5 trap 2). When given, H and He
                number fractions are solved for; when omitted, they are the
                solar table's, scaled per `hold=:H` semantics (see below).
- `Z`         : metal **mass** fraction. Give `Y` with either `feh` or `Z`, not
                both metallicity specifications at once.
- `reference` : which solar table (`:Asplund2009`, `:GS98`). Required in
                substance, defaulted here to the JPAS grids' table; it is always
                recorded in the struct and printed by [`describe`](@ref), never
                left implicit in a file.
- `scale`     : override the computed `SCALE`. Almost never wanted; exists so a
                card with a known SCALE can be rebuilt exactly.

**What is solved and what is assumed.** With `Y` given, (nx, ny, nz) come from
the 3×3 solve of the audit's reference implementation — from (Y, [Fe/H]) when
`feh` is given, from (Y, Z) when `Z` is. Without `Y`, the plain ATLAS12
semantics apply: the solar H and He number fractions are kept and the metals are
scaled, which is `hold=:H` and is what `ABUNDANCE SCALE s` means. In that case
`sum_fractions` moves away from 1 by however much the metals changed, exactly as
the grid's `feh` cards do — and exactly as [`sum_fractions`](@ref) will report.

The per-element `xfe`/`xh` offsets are applied on top as pure dex shifts of that
element's card value, which adds or removes atoms (`hold=:H`); use [`vary`](@ref)
when a different conservation rule is wanted.

# Examples

```julia
Abundances(feh = -1.30, xfe = Dict(:Mg => +0.3, :Ca => +0.3))
Abundances(feh = +0.25, Y = 0.35)          # a He-varied grid node
Abundances(Y = 0.28, Z = 0.017)            # what an isochrone user has
```
"""
function Abundances(; feh::Real = 0.0,
                      xfe::AbstractDict = Dict{Symbol,Float64}(),
                      xh::AbstractDict = Dict{Symbol,Float64}(),
                      Y::Union{Nothing,Real} = nothing,
                      Z::Union{Nothing,Real} = nothing,
                      reference = :Asplund2009,
                      scale::Union{Nothing,Real} = nothing,
                      note::AbstractString = "",
                      provenance::Union{Nothing,Provenance} = nothing)
    t = solar_table(reference)
    mx, my = ATOMIC_WEIGHT[1], ATOMIC_WEIGHT[2]
    mz = mean_metal_weight(t)
    nz_sun = total_metal_fraction(t)

    # --- the metallicity/helium solve -------------------------------------
    feh_given = Float64(feh)
    local nx, ny, nz, scale_used, how
    if Z !== nothing && Y === nothing
        throw(ArgumentError("Z given without Y: the (nx, ny, nz) solve needs both. " *
                            "Give Y as well, or use feh alone for a scaled-solar composition."))
    elseif Y !== nothing && Z !== nothing
        nx, ny, nz = _solve_nx_ny_nz_from_YZ(Float64(Y), Float64(Z), mx, my, mz)
        scale_used = nz / nz_sun
        how = @sprintf("solved (nx, ny, nz) from Y = %.5f and Z = %.5f", Y, Z)
    elseif Y !== nothing
        nx, ny, nz = _solve_nx_ny_nz_from_Y_feh(Float64(Y), feh_given,
                                                t.frac_h, nz_sun, mx, my, mz)
        scale_used = nz / nz_sun
        how = @sprintf("solved (nx, ny, nz) from Y = %.5f and [Fe/H] = %+.5f", Y, feh_given)
    else
        # plain ATLAS12 semantics: H and He as the solar table has them, metals scaled
        nx, ny = t.frac_h, t.frac_he
        scale_used = exp10(feh_given)
        nz = scale_used * nz_sun
        how = @sprintf("scaled-solar metals at [Fe/H] = %+.5f, solar H and He (hold = :H)", feh_given)
    end
    scale !== nothing && (scale_used = Float64(scale))

    # --- per-element offsets ----------------------------------------------
    offsets = _merge_offsets(xfe, xh, feh_given)

    # --- assemble the card -------------------------------------------------
    yab = fill(NaN, NELEM)
    abund = zeros(NELEM)
    xrel = zeros(NELEM)
    logscale = log10(scale_used)
    for Zi in 3:NELEM
        abund[Zi] = t.abund[Zi]
        xrel[Zi] = logscale + get(offsets, Zi, 0.0)
        yab[Zi] = abund[Zi] + xrel[Zi]
    end
    yab[1] = nx
    yab[2] = ny

    prov = provenance === nothing ?
        Provenance(source = "computed",
                   code = "Atlas.jl Abundances(; ...)",
                   note = strip(string(how, "; reference = ", t.name,
                                       isempty(note) ? "" : "; " * note))) :
        provenance

    Abundances(nx, ny, yab, abund, xrel;
               reference = string(t.name), provenance = prov)
end

"Merge `xfe` and `xh` offset dicts into Z => dex-offset-on-the-card, and reject the ambiguous cases."
function _merge_offsets(xfe::AbstractDict, xh::AbstractDict, feh::Float64)
    out = Dict{Int,Float64}()
    for (el, v) in xfe
        Z = atomic_number(el)
        Z == 26 && throw(ArgumentError(
            "[Fe/Fe] is zero by construction; set iron with the `feh` keyword, not xfe"))
        Z <= 2 && throw(ArgumentError(
            "xfe/xh are for metals (Z >= 3); set hydrogen and helium with Y"))
        out[Z] = Float64(v)                      # [X/Fe] is a shift on top of the scaling
    end
    for (el, v) in xh
        Z = atomic_number(el)
        Z <= 2 && throw(ArgumentError(
            "xfe/xh are for metals (Z >= 3); set hydrogen and helium with Y"))
        haskey(out, Z) && throw(ArgumentError(
            "element $(element_symbol(Z)) given in both xfe and xh; pick one"))
        out[Z] = Float64(v) - feh                # [X/H] = [X/Fe] + [Fe/H]
    end
    out
end

# ---------------------------------------------------------------------------
# variation under an explicit conservation rule
# ---------------------------------------------------------------------------

"""
    vary(ab, el, delta; hold=:H) -> Abundances

Shift element `el` by `delta` dex under an **explicit** conservation rule.

§B.5 (Paula, 2026-09-17): element-varied grids are built under different rules
and the rule must be in the API, never implied. The four `hold` values:

- `:H`   — keep N_X/N_H for every other element. The varied element's atoms are
  simply added or removed, so the total number of nuclei changes and
  [`sum_fractions`](@ref) moves away from 1. This is plain ATLAS12 semantics and
  what the 2022 Mg cards do (their sums reach 1.00014).
- `:Z`   — keep the metal **mass** fraction Z. The other metals are scaled down
  (or up) uniformly in dex to compensate, so a CNO enhancement is paid for by
  everything else. H and He are untouched.
- `:group => (:C, :N, :O)` — keep the summed *number* fraction of the named
  group constant while moving one member, the globular-cluster
  multiple-population rule. `el` must be in the group; the other members share
  the compensation in proportion to their current number fractions.
- `:total` — keep nx + ny + nz = 1 by rescaling H and He proportionally, so the
  card stays normalized and the metals' own ratios are preserved.

Returns a new `Abundances` whose provenance note records the rule and the shift.
The input is not modified.

The three grid conventions of §B.5 are reproducible from these: the Fe nodes
from the constructor's `feh`, the He nodes from `Abundances(; feh, Y)`, and the
Mg nodes from `vary(base, :Mg, +0.5; hold=:H)`.
"""
function vary(ab::Abundances, el, delta::Real; hold = :H)
    Z = atomic_number(el)
    Z >= 3 || throw(ArgumentError(
        "vary is for metals (Z >= 3); change hydrogen or helium through Y in the constructor"))
    isnan(ab.yabund[Z]) && throw(ArgumentError(
        "element $(element_symbol(Z)) has no ABUNDANCE CHANGE card in this set, so there is " *
        "nothing to vary; construct it with the element present first"))
    d = Float64(delta)

    yab = copy(ab.yabund)
    xrel = copy(ab.xrelative)
    nx, nhe = ab.frac_h, ab.frac_he

    rule_note = ""
    if hold === :H
        yab[Z] += d
        xrel[Z] += d
        rule_note = "hold = :H (N_X/N_H fixed for all other elements; total nuclei change)"

    elseif hold === :Z
        Zmass_before = mass_fractions(ab)[3]
        # metal mass before/after moving el alone, in units of the card's own totals
        mz_el = number_fraction(ab, Z) * ATOMIC_WEIGHT[Z]
        mz_rest = sum(number_fraction(ab, z) * ATOMIC_WEIGHT[z]
                      for z in 3:NELEM if z != Z; init = 0.0)
        mz_el_new = mz_el * exp10(d)
        mz_rest > 0 || throw(ArgumentError(
            "hold = :Z needs other metals to compensate with; this set has only $(element_symbol(Z))"))
        # Solve for the uniform factor f on the other metals that restores the
        # metal *mass* fraction. Because X, Y, Z are normalized by the card's
        # own total mass M, holding Z means holding mz_total/M with H and He
        # fixed, i.e. holding mz_total itself relative to the unchanged
        # mh + mhe. So: mz_el_new + f*mz_rest = mz_el + mz_rest.
        f = (mz_el + mz_rest - mz_el_new) / mz_rest
        f > 0 || throw(ArgumentError(
            "hold = :Z cannot absorb a shift of $(d) dex in $(element_symbol(Z)): " *
            "it would need the other metals to go negative"))
        lf = log10(f)
        for z in 3:NELEM
            isnan(yab[z]) && continue
            if z == Z
                yab[z] += d
                xrel[z] += d
            else
                yab[z] += lf
                xrel[z] += lf
            end
        end
        rule_note = @sprintf("hold = :Z (metal mass fraction held at %.6f; other metals shifted %+.6f dex)",
                             Zmass_before, lf)

    elseif hold === :total
        # move the element, then rescale H and He so the fractions sum to one again
        yab[Z] += d
        xrel[Z] += d
        nz_new = sum(isnan(yab[z]) ? 0.0 : exp10(yab[z]) for z in 3:NELEM)
        hhe = ab.frac_h + ab.frac_he
        hhe > 0 || throw(ArgumentError("hold = :total needs a nonzero H+He fraction"))
        g = (1.0 - nz_new) / hhe
        g > 0 || throw(ArgumentError(
            "hold = :total cannot absorb a shift of $(d) dex in $(element_symbol(Z)): " *
            "the metals alone would exceed unity"))
        nx = ab.frac_h * g
        nhe = ab.frac_he * g
        rule_note = @sprintf("hold = :total (nx + ny + nz = 1 restored; H and He scaled by %.8f)", g)

    elseif hold isa Pair && first(hold) === :group
        members = [atomic_number(m) for m in last(hold)]
        Z in members || throw(ArgumentError(
            "hold = :group needs $(element_symbol(Z)) to be one of the group members"))
        others = filter(!=(Z), members)
        isempty(others) && throw(ArgumentError(
            "hold = :group needs at least one other member to compensate with"))
        n_el = number_fraction(ab, Z)
        n_others = sum(number_fraction(ab, z) for z in others)
        n_others > 0 || throw(ArgumentError(
            "hold = :group: the other members have zero abundance, nothing to compensate with"))
        n_el_new = n_el * exp10(d)
        f = (n_el + n_others - n_el_new) / n_others
        f > 0 || throw(ArgumentError(
            "hold = :group cannot absorb a shift of $(d) dex in $(element_symbol(Z)): " *
            "the other members would go negative"))
        lf = log10(f)
        yab[Z] += d
        xrel[Z] += d
        for z in others
            yab[z] += lf
            xrel[z] += lf
        end
        rule_note = @sprintf("hold = :group %s (summed number fraction held; others shifted %+.6f dex)",
                             string(Tuple(element_symbol(z) for z in members)), lf)
    else
        throw(ArgumentError("unknown hold rule $(repr(hold)); " *
                            "expected :H, :Z, :total or :group => (:C, :N, :O)"))
    end

    yab[1] = nx
    yab[2] = nhe
    prov = Provenance(source = ab.provenance.source,
                      sha256 = ab.provenance.sha256,
                      code = "Atlas.jl vary",
                      note = strip(string(@sprintf("vary(%s, %+.4f dex) with ", element_symbol(Z), d),
                                          rule_note,
                                          isempty(ab.provenance.note) ? "" : "; from: " * ab.provenance.note)))
    Abundances(nx, nhe, yab, ab.abund, xrel; reference = ab.reference, provenance = prov)
end

# ---------------------------------------------------------------------------
# the standalone Kurucz card
# ---------------------------------------------------------------------------

"""
The `|Σ fractions − 1|` above which [`read_kurucz_card`](@ref) warns.

**Measured, not chosen.** Over the 25 cards in `~/calc_stars/xyz/`, the 24
legitimate ones deviate by at most 1.38e-4 — and the largest of those are the
`mg+0.5` cards, whose deviation is the intended physics of `hold = :H` (adding
magnesium atoms adds nuclei) rather than an error. The known hybrid
`abund_feh+0.25Y0.35.txt` sits at 7.08e-4, a factor of 5 clear of them. 2e-4 is
in that gap: silent on every card built correctly, loud on the one that was not.

A tighter threshold would flag the deliberate element-varied cards, which would
train whoever sees it to ignore the warning — the failure mode worth avoiding
more than a missed 2e-4.
"""
const CARD_SUM_WARN_TOL = 2e-4

"""
The `|Σ fractions − 1|` above which [`read_kurucz_card`](@ref) throws (unless
`strict=false`). §B.5's normalization policy names 1e-3; nothing on disk reaches
it, so this bound has never fired on real data.
"""
const CARD_SUM_ERROR_TOL = 1e-3

"""
    read_kurucz_card(path; reference=:Asplund2009, warn_tol=CARD_SUM_WARN_TOL,
                     error_tol=CARD_SUM_ERROR_TOL, strict=true) -> Abundances

Read a standalone ATLAS12 abundance card of the kind in `~/calc_stars/xyz/`.

The format, which is ATLAS12's `READIN` input rather than its punched output:

```
ABUNDANCE SCALE   1.00000 ABUNDANCE CHANGE 1 0.92068 2 0.07836
 ABUNDANCE CHANGE  3 -10.99  4 -10.66 ...
```

Semantics (atlas12.for 800-852, confirmed in the 2026-09-17 audit):
`ABUNDANCE SCALE s` sets `xrelative(Z) = log10(s)` for every Z ≥ 3 and then
`XSCALE = 1`; `ABUNDANCE CHANGE 1/2 v` are number fractions of all nuclei;
`ABUNDANCE CHANGE Z v` for Z ≥ 3 is the **solar-before-scaling**
`log10(N_Z/N_total)`. So the struct this returns holds `abund` = the card value,
`xrelative` = log10(SCALE), and `yabund` = their sum — which is what ATLAS12
will actually use, and is why a card read here and written back is byte-identical.

**Normalization** (§B.5 policy). `sum_fractions` of the result is checked:
`|sum − 1| > warn_tol` emits a warning, `> error_tol` throws unless
`strict=false`. Nothing is renormalized either way; the check is a report. The
known hybrid card `abund_feh+0.25Y0.35.txt` sums to 1.00071 and therefore warns,
which is the flag the audit asked for; see
[`CARD_SUM_WARN_TOL`](@ref) for where the threshold came from.

`reference` names the solar table the Z ≥ 3 values are taken to be on. It is
recorded and never inferred: two cards with identical numbers can be on
different scales only in the mind of whoever wrote them, so §4 rule 1 makes the
caller say.
"""
function read_kurucz_card(path::AbstractString;
                          reference = :Asplund2009,
                          warn_tol::Real = CARD_SUM_WARN_TOL,
                          error_tol::Real = CARD_SUM_ERROR_TOL,
                          strict::Bool = true)
    text = read(path, String)
    scale, values = _parse_card(text, path)

    haskey(values, 1) && haskey(values, 2) ||
        throw(ArgumentError("$path: card states no ABUNDANCE CHANGE 1/2 (H and He number fractions)"))

    yab = fill(NaN, NELEM)
    abund = zeros(NELEM)
    xrel = zeros(NELEM)
    logscale = log10(scale)
    for (Z, v) in values
        Z <= 2 && continue
        abund[Z] = v
        xrel[Z] = logscale
        yab[Z] = v + logscale
    end
    nx, ny = values[1], values[2]
    yab[1] = nx
    yab[2] = ny

    t = solar_table(reference)
    prov = Provenance(source = abspath(path),
                      sha256 = _sha256_file(path),
                      code = "Atlas.jl read_kurucz_card",
                      note = @sprintf("ABUNDANCE SCALE %.5f; %d ABUNDANCE CHANGE entries; reference %s",
                                      scale, length(values), t.name))

    ab = Abundances(nx, ny, yab, abund, xrel; reference = string(t.name), provenance = prov)

    s = sum_fractions(ab)
    dev = abs(s - 1)
    if dev > error_tol
        strict && throw(ArgumentError(string(
            @sprintf("%s: number fractions sum to %.6f, %.1e from unity (> error_tol %.1e). ",
                     path, s, dev, error_tol),
            "ATLAS12 would use this card as written, changing the total particle count. ",
            "Pass strict=false to read it anyway.")))
        @warn @sprintf("%s: number fractions sum to %.6f (%.1e from unity); read as written, not renormalized",
                       path, s, dev)
    elseif dev > warn_tol
        @warn @sprintf("%s: number fractions sum to %.6f (%.1e from unity); read as written, not renormalized",
                       path, s, dev)
    end
    ab
end

"""
    _parse_card(text, path) -> (scale, Dict(Z => value))

Pull `ABUNDANCE SCALE` and every `ABUNDANCE CHANGE Z v` pair out of a card.

Deliberately tolerant of the layout (the cards vary in how many pairs sit on a
line and where the leading blank is) and deliberately strict about the content:
a duplicate element, a missing SCALE or an out-of-range Z throws. `ABUNDANCE
TABLE` blocks are rejected here — those belong to a punched model header, which
is `read_mod`'s job, and silently accepting one would hide the fact that its
two statements can disagree.
"""
function _parse_card(text::AbstractString, path)
    occursin("ABUNDANCE TABLE", text) && throw(ArgumentError(
        "$path: contains an ABUNDANCE TABLE block, so it is a punched model header, " *
        "not an input card; read it with read_mod"))
    occursin(r"READ DECK\d"i, text) && throw(ArgumentError(
        "$path: contains a READ DECK card, so it is a model file, not an abundance card; " *
        "read it with read_mod and take its `.abundances`"))

    m = match(r"ABUNDANCE\s+SCALE\s+([-+]?[0-9]*\.?[0-9]+(?:[EeDd][-+]?[0-9]+)?)", text)
    m === nothing && throw(ArgumentError("$path: no ABUNDANCE SCALE card"))
    scale = parse(Float64, replace(m.captures[1], r"[Dd]" => "e"))
    scale > 0 || throw(ArgumentError("$path: ABUNDANCE SCALE $scale is not positive"))

    values = Dict{Int,Float64}()
    for mm in eachmatch(r"ABUNDANCE\s+CHANGE((?:\s+\d+\s+[-+]?[0-9]*\.?[0-9]+)+)", text)
        toks = split(mm.captures[1])
        length(toks) % 2 == 0 || throw(ArgumentError(
            "$path: an ABUNDANCE CHANGE card has an odd number of fields: $(mm.match)"))
        for i in 1:2:length(toks)
            Z = parse(Int, toks[i])
            1 <= Z <= NELEM || throw(ArgumentError("$path: ABUNDANCE CHANGE for Z = $Z, outside 1:$NELEM"))
            haskey(values, Z) && throw(ArgumentError("$path: element $Z appears twice"))
            values[Z] = parse(Float64, toks[i+1])
        end
    end
    isempty(values) && throw(ArgumentError("$path: no ABUNDANCE CHANGE cards"))
    (scale, values)
end

function _sha256_file(path)
    try
        out = read(`sha256sum $path`, String)
        first(split(out))
    catch
        ""
    end
end

"""
    write_kurucz_card(io, ab; scale=nothing, renormalize=false,
                      allow_unnormalized=false)
    write_kurucz_card(path, ab; kwargs...)

Write a standalone ATLAS12 abundance card, in the exact layout the cards in
`~/calc_stars/xyz/` use: the SCALE and the H/He fractions on line 1, then six
`Z value` pairs per line at `I3, F7.2`, with a leading blank on every
continuation line.

**The normalization gate** (§B.5). The card is *refused* when `sum_fractions`
is not one, because ATLAS12 will use it as written and nothing downstream will
notice. The caller chooses:

- `renormalize=true` — divide every fraction by the sum before writing, so the
  card sums to 1;
- `allow_unnormalized=true` — write it as it is, on purpose.

Either way the choice is stated in the returned provenance note, so the file and
the record of how it was made agree. A card that already sums to one within
1e-9 needs neither flag.

**`scale`.** By default the card is written with `ABUNDANCE SCALE 1.00000` and
the scaling folded into the per-element values — which is what `yabund` already
holds, and what makes read→write byte-identical for a card whose SCALE is 1. For
a card that carried a non-unit SCALE, pass the scale back in (`scale = 0.22362`)
and the per-element values are written as `yabund − log10(scale)`, reproducing
the original file. [`kurucz_card_scale`](@ref) recovers it from a card read by
[`read_kurucz_card`](@ref), so a plain round trip needs no argument at all.

Returns the `Provenance` describing what was written.
"""
function write_kurucz_card(io::IO, ab::Abundances;
                           scale::Union{Nothing,Real} = nothing,
                           renormalize::Bool = false,
                           allow_unnormalized::Bool = false)
    renormalize && allow_unnormalized && throw(ArgumentError(
        "renormalize and allow_unnormalized are mutually exclusive: say which one you mean"))

    s = sum_fractions(ab)
    fixnote = ""
    nx, ny = ab.frac_h, ab.frac_he
    shift = 0.0
    if abs(s - 1) > 1e-9
        if renormalize
            nx /= s
            ny /= s
            shift = -log10(s)   # dividing a number fraction by s is subtracting log10(s) in dex
            fixnote = @sprintf("renormalized: fractions divided by %.8f (card as given summed to %.8f)", s, s)
            # The division is exact in Float64; what lands on disk is then rounded
            # to F8.5 (H, He) and F7.2 (metals), so re-reading the written card
            # gives a sum within ~2e-5 of one rather than one exactly. That is the
            # card format's floor, not a defect of the arithmetic.
        elseif allow_unnormalized
            fixnote = @sprintf("written unnormalized on purpose: fractions sum to %.8f", s)
        else
            throw(ArgumentError(string(
                @sprintf("refusing to write a card whose number fractions sum to %.8f rather than 1. ", s),
                "ATLAS12 uses XABUND as written, so this silently changes the total particle ",
                "count. Pass renormalize=true to scale it to unity, or ",
                "allow_unnormalized=true to write it as is.")))
        end
    end

    sc = scale === nothing ? 1.0 : Float64(scale)
    logsc = log10(sc)

    # line 1
    print(io, "ABUNDANCE SCALE ", fmt_f(sc, 9, 5),
          " ABUNDANCE CHANGE 1 ", fmt_f(nx, 7, 5),
          " 2 ", fmt_f(ny, 7, 5), "\n")

    # Z >= 3, six pairs per line
    present = [Z for Z in 3:NELEM if !isnan(ab.yabund[Z])]
    for chunk in Iterators.partition(present, 6)
        print(io, " ABUNDANCE CHANGE")
        for Z in chunk
            print(io, fmt_i(Z, 3), fmt_f(ab.yabund[Z] + shift - logsc, 7, 2))
        end
        print(io, "\n")
    end

    Provenance(source = "computed",
               code = "Atlas.jl write_kurucz_card",
               note = strip(string(@sprintf("ABUNDANCE SCALE %.5f, %d elements", sc, length(present)),
                                   isempty(fixnote) ? "" : "; " * fixnote)))
end

function write_kurucz_card(path::AbstractString, ab::Abundances; kwargs...)
    open(path, "w") do io
        write_kurucz_card(io, ab; kwargs...)
    end
end

"""
    kurucz_card_scale(ab) -> Float64

Recover the `ABUNDANCE SCALE` that an `Abundances` should be written with: the
**most common** `xrelative` among the elements the card mentions, as a linear
factor.

For a card straight from [`read_kurucz_card`](@ref) every element shares one
offset, `log10(SCALE)`, and this returns that SCALE exactly. After
[`vary`](@ref) one or a few elements carry a different offset, and the majority
value is still the card's SCALE — which is how the 2022 element-varied cards are
written: `abund_feh+0.25mg+0.5.txt` keeps `ABUNDANCE SCALE 1.77772` and changes
only element 12, rather than folding 1.77772 into all 97 values at SCALE 1.

Taking the mode rather than requiring unanimity is what lets
`vary(base, :Mg, +0.5; hold=:H)` reproduce those cards byte for byte. The
alternative — SCALE 1 with everything folded in — is arithmetically the same
composition and a different file, and the acceptance criterion is the file.

Ties, and a set with no elements, give 1.0.
"""
function kurucz_card_scale(ab::Abundances)
    counts = Dict{Float64,Int}()
    for Z in 3:NELEM
        isnan(ab.yabund[Z]) && continue
        # Bin to 1e-9 dex so that offsets equal up to round-off count as one value.
        key = round(ab.xrelative[Z]; digits = 9)
        counts[key] = get(counts, key, 0) + 1
    end
    isempty(counts) && return 1.0
    # Sort so the answer never depends on Dict iteration order: most frequent
    # first, and among equally frequent offsets the smallest, so a tie is
    # reproducible rather than whatever the hash happened to give.
    best = first(sort!(collect(counts); by = p -> (-p.second, p.first))).first
    exp10(best)
end

# ---------------------------------------------------------------------------
# show and describe
# ---------------------------------------------------------------------------

function Base.show(io::IO, ab::Abundances)
    X, Yv, Zv = mass_fractions(ab)
    f = try
        @sprintf("%+.3f", feh(ab))
    catch
        "n/a"
    end
    print(io, "Abundances([Fe/H] = ", f,
          @sprintf(", X = %.4f, Y = %.4f, Z = %.5f, Σn = %.6f", X, Yv, Zv, sum_fractions(ab)),
          isempty(ab.reference) ? "" : ", ref = " * ab.reference, ")")
end

"""
    show(io, ::MIME"text/plain", ab)

The readable table §B.5 asks for: one row per element the card mentions, sorted
by Z, with A(X), [X/H], [X/Fe] and the card's own two numbers.

Elements at Kurucz's floor value of −20.00 (his "absent") are collapsed into a
trailing count rather than printed as 80 rows of nothing.
"""
function Base.show(io::IO, ::MIME"text/plain", ab::Abundances)
    X, Yv, Zv = mass_fractions(ab)
    println(io, "Abundances")
    println(io, "  reference     : ", isempty(ab.reference) ? "(none stated)" : ab.reference)
    have_ref = _has_reference(ab)
    if have_ref
        println(io, @sprintf("  [Fe/H]        : %+.4f", feh(ab)))
    else
        println(io, "  [Fe/H]        : (no solar reference stated; pass reference= to compute it)")
    end
    println(io, @sprintf("  X, Y, Z       : %.5f  %.5f  %.6f   (mass fractions)", X, Yv, Zv))
    println(io, @sprintf("  nx, ny        : %.5f  %.5f          (number fractions)", ab.frac_h, ab.frac_he))
    s = sum_fractions(ab)
    println(io, @sprintf("  Σ fractions   : %.8f%s", s,
                         abs(s - 1) > 1e-5 ? @sprintf("   <- %.1e from unity, NOT renormalized", abs(s-1)) : ""))
    sc = kurucz_card_scale(ab)
    println(io, @sprintf("  card SCALE    : %.5f", sc))

    println(io, "\n   Z  el      A(X)    [X/H]   [X/Fe]     card   offset")
    nfloor = 0
    for Z in 1:NELEM
        Z >= 3 && isnan(ab.yabund[Z]) && continue
        if Z >= 3 && ab.abund[Z] <= -19.99
            nfloor += 1
            continue
        end
        ax = logeps(ab, Z)
        if have_ref && Z >= 3
            print(io, @sprintf("  %2d  %-2s  %8.3f %8.3f %8.3f %8.2f %8.3f",
                               Z, strip(ELEM[Z]), ax, xh(ab, Z), xfe(ab, Z),
                               ab.yabund[Z], ab.xrelative[Z]))
        elseif Z <= 2
            print(io, @sprintf("  %2d  %-2s  %8.3f %8s %8s %8.5f %8s",
                               Z, strip(ELEM[Z]), ax, "-", "-", ab.yabund[Z], "-"))
        else
            print(io, @sprintf("  %2d  %-2s  %8.3f %8s %8s %8.2f %8.3f",
                               Z, strip(ELEM[Z]), ax, "-", "-", ab.yabund[Z], ab.xrelative[Z]))
        end
        println(io)
    end
    nfloor > 0 && println(io, @sprintf("  (+ %d elements at Kurucz's floor, card value -20.00)", nfloor))

    if !isempty(ab.provenance.note)
        println(io, "\n  provenance: ", ab.provenance.note)
    end
end

_has_reference(ab::Abundances) = try
    _reference_table(ab.reference); true
catch
    false
end

"""
    describe(ab; io=stdout) -> nothing

Spec 04 §4 rule 5: **whatever you type is echoed back in every scale before
anything runs.**

Prints the full table — A(X), [X/H], [X/Fe], mass fraction and number fraction
side by side for every element the set mentions — plus the resulting Kurucz card
and the sum of fractions. This is the check that removes the doubt, and it is
the one that would have caught the 2026 hybrid card: its Σ of 1.00071 and its Y
of 0.3469 against a filename saying 0.35 are both on this page.
"""
function describe(ab::Abundances; io::IO = stdout)
    X, Yv, Zv = mass_fractions(ab)
    have_ref = _has_reference(ab)
    s = sum_fractions(ab)
    M = ab.frac_h * ATOMIC_WEIGHT[1] + ab.frac_he * ATOMIC_WEIGHT[2] +
        sum(number_fraction(ab, Z) * ATOMIC_WEIGHT[Z] for Z in 3:NELEM)

    println(io, "=== Abundances ", "="^54)
    println(io, "  solar reference : ", isempty(ab.reference) ? "(none stated)" : ab.reference)
    have_ref && println(io, "  citation        : ", solar_citation(_reference_key(ab.reference)))
    println(io, have_ref ? @sprintf("  [Fe/H]          : %+.4f", feh(ab)) :
                           "  [Fe/H]          : (no solar reference stated)")
    println(io, @sprintf("  X, Y, Z (mass)  : %.5f   %.5f   %.6f", X, Yv, Zv))
    println(io, @sprintf("  nx, ny (number) : %.5f   %.5f", ab.frac_h, ab.frac_he))
    println(io, @sprintf("  card SCALE      : %.5f", kurucz_card_scale(ab)))
    println(io, @sprintf("  Σ fractions     : %.8f%s", s,
                         abs(s - 1) > 1e-9 ?
                         @sprintf("   <- %.2e from unity; ATLAS12 uses this as written", abs(s - 1)) :
                         "   (normalized)"))

    println(io, "\n   Z  el      A(X)     [X/H]    [X/Fe]     mass frac    number frac      card")
    println(io, "  " * "-"^74)
    nfloor = 0
    for Z in 1:NELEM
        Z >= 3 && isnan(ab.yabund[Z]) && continue
        if Z >= 3 && ab.abund[Z] <= -19.99
            nfloor += 1
            continue
        end
        n = number_fraction(ab, Z)
        mf = n * ATOMIC_WEIGHT[Z] / M
        ax = logeps(ab, Z)
        if have_ref && Z >= 3
            println(io, @sprintf("  %2d  %-2s  %8.3f  %8.3f  %8.3f   %.4e   %.4e   %8.2f",
                                 Z, strip(ELEM[Z]), ax, xh(ab, Z), xfe(ab, Z), mf, n, ab.yabund[Z]))
        else
            println(io, @sprintf("  %2d  %-2s  %8.3f  %8s  %8s   %.4e   %.4e   %8.5f",
                                 Z, strip(ELEM[Z]), ax, "-", "-", mf, n, ab.yabund[Z]))
        end
    end
    nfloor > 0 && println(io, @sprintf("  (+ %d elements at Kurucz's floor, card value -20.00)", nfloor))

    println(io, "\n  --- Kurucz card that would be written ---")
    buf = IOBuffer()
    try
        # `allow_unnormalized` here on purpose: describe's job is to SHOW what
        # would be written, including a card that does not sum to one — the Σ
        # line above has already said so, in the same breath. Refusing here
        # would hide exactly the card a person opened `describe` to look at.
        write_kurucz_card(buf, ab; scale = kurucz_card_scale(ab), allow_unnormalized = true)
        print(io, String(take!(buf)))
    catch e
        println(io, "  (refused: ", sprint(showerror, e), ")")
    end
    isempty(ab.provenance.note) || println(io, "\n  provenance: ", ab.provenance.note)
    println(io, "="^70)
    nothing
end

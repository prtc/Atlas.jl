# Abundances: the struct and just enough card IO for the .mod header (T2).
#
# Spec 00 §B.5 gives this type its fields and, around it, an astronomer-facing
# API: `Abundances(; feh, xfe, Y, reference)`, `logeps`, `feh`, `xfe`,
# `mass_fractions`, `show`, `vary`, and the standalone `read_kurucz_card` /
# `write_kurucz_card` pair for ~/calc_stars/xyz/*.txt. **None of that is here.**
# T2 owns only what an ATLAS model header carries, so this file has the fields
# and the card-block parser/emitter that `read_mod`/`write_mod` need. The
# constructors, the accessors and the `vary` constraint API are T3's.

const NELEM = 99

"""
Element symbols indexed by atomic number, exactly as ATLAS12's `DATA ELEM`
declares them (atlas12.for 1668-1678). Two characters, right-padded with a
blank. Note element 93: Kurucz writes `NP`, not `Np`, and the `.mod` files
punched on pleiad carry that spelling, so the writer must too.
"""
const ELEM = ("H ", "He",
    "Li", "Be", "B ", "C ", "N ", "O ", "F ", "Ne", "Na", "Mg",
    "Al", "Si", "P ", "S ", "Cl", "Ar", "K ", "Ca", "Sc", "Ti",
    "V ", "Cr", "Mn", "Fe", "Co", "Ni", "Cu", "Zn", "Ga", "Ge",
    "As", "Se", "Br", "Kr", "Rb", "Sr", "Y ", "Zr", "Nb", "Mo",
    "Tc", "Ru", "Rh", "Pd", "Ag", "Cd", "In", "Sn", "Sb", "Te",
    "I ", "Xe", "Cs", "Ba", "La", "Ce", "Pr", "Nd", "Pm", "Sm",
    "Eu", "Gd", "Tb", "Dy", "Ho", "Er", "Tm", "Yb", "Lu", "Hf",
    "Ta", "W ", "Re", "Os", "Ir", "Pt", "Au", "Hg", "Tl", "Pb",
    "Bi", "Po", "At", "Rn", "Fr", "Ra", "Ac", "Th", "Pa", "U ",
    "NP", "Pu", "Am", "Cm", "Bk", "Cf", "Es")

"""
    Abundances(frac_h, frac_he, abund, xrelative, reference, provenance)

The abundance state ATLAS12 actually carries (spec 00 §B.5), in Kurucz's own
representation rather than a friendlier one:

- `frac_h`, `frac_he` : number fractions of all nuclei (Kurucz's `ABUND(1)`,
  `ABUND(2)`, written by the `ABUNDANCE CHANGE 1 … 2 …` card).
- `abund`     : length 99, `log10(N_Z / N_total)` *before scaling*, for Z ≥ 3
  (Kurucz's `ABUND`). Entries 1 and 2 mirror `frac_h`/`frac_he` so that the
  vector is indexable by Z throughout; the two fractions are the authority.
- `xrelative` : length 99, per-element offset in dex (Kurucz's `XRELATIVE`).
  `ABUNDANCE SCALE s` folds in here as `log10(s)` for every Z ≥ 3, which is why
  the struct has no separate scale field: ATLAS12 sets `XSCALE = 1` the moment
  it reads the card (atlas12.for 810-815).
- `reference` : which solar table `abund` came from.

ATLAS12 punches `YABUND(IZ) = ABUND(IZ) + XRELATIVE(IZ)` on the `ABUNDANCE
CHANGE` cards and the two columns `ABUND`, `XRELATIVE` in the `ABUNDANCE TABLE`
block (atlas12.for 2229-2232, 576-587), so a model header carrying both states
the same numbers twice at different precision. `read_mod` checks that.

The astronomer-facing interface of §B.5 — the keyword constructor, `logeps`,
`feh`, `xfe`, `mass_fractions`, `sum_fractions`, `vary`, `show`, and
`read_kurucz_card`/`write_kurucz_card` for the standalone cards in
`~/calc_stars/xyz/` — is **not implemented yet**; it is task T3.
"""
struct Abundances
    frac_h::Float64
    frac_he::Float64
    abund::Vector{Float64}
    xrelative::Vector{Float64}
    reference::String
    provenance::Provenance
end

"""
    Abundances(frac_h, frac_he, abund, xrelative; reference="", provenance=Provenance())

Positional constructor over the four arrays/scalars the file formats carry.
Does not construct abundances from astronomical quantities — that is T3.
"""
function Abundances(frac_h::Real, frac_he::Real,
                    abund::AbstractVector{<:Real},
                    xrelative::AbstractVector{<:Real};
                    reference::AbstractString = "",
                    provenance::Provenance = Provenance())
    length(abund) == NELEM ||
        throw(ArgumentError("abund must have length $NELEM, got $(length(abund))"))
    length(xrelative) == NELEM ||
        throw(ArgumentError("xrelative must have length $NELEM, got $(length(xrelative))"))
    Abundances(Float64(frac_h), Float64(frac_he),
               collect(Float64, abund), collect(Float64, xrelative),
               String(reference), provenance)
end

"""
    yabund(ab, Z)

Kurucz's `YABUND`: the final log abundance ATLAS12 punches on the `ABUNDANCE
CHANGE` cards. `YABUND(1) = ABUND(1)`, `YABUND(2) = ABUND(2)` (they are number
fractions, not logs); for Z ≥ 3, `YABUND(Z) = ABUND(Z) + XRELATIVE(Z)`.
Port of atlas12.for 2229-2232.
"""
function yabund(ab::Abundances, Z::Integer)
    Z == 1 && return ab.frac_h
    Z == 2 && return ab.frac_he
    ab.abund[Z] + ab.xrelative[Z]
end

yabund(ab::Abundances) = [yabund(ab, Z) for Z in 1:NELEM]

Base.:(==)(a::Abundances, b::Abundances) =
    a.frac_h == b.frac_h && a.frac_he == b.frac_he &&
    a.abund == b.abund && a.xrelative == b.xrelative

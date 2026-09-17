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
    Abundances(frac_h, frac_he, yabund, abund, xrelative, reference, provenance)

The abundance state a Kurucz header states, in Kurucz's own representation
rather than a friendlier one, and **stored exactly as the file prints it**
(spec 00 §B.5).

A punched ATLAS12 header states the abundances twice, at two precisions:

- the `ABUNDANCE CHANGE` cards carry `YABUND = ABUND + XRELATIVE` at **F7.2**,
- the `ABUNDANCE TABLE` block carries `ABUND` at **F7.3** and `XRELATIVE` at
  **F6.3**.

Neither statement is necessarily the `REAL*8` ATLAS12 held, and the two need not
agree to better than their own rounding. So all three printed things are stored
verbatim and none is derived from the others:

- `frac_h`, `frac_he` : H and He number fractions of all nuclei (`ABUND(1)`,
  `ABUND(2)`; the `ABUNDANCE CHANGE 1 … 2 …` card, F8.5, or the TABLE's F10.6
  when a TABLE is present).
- `yabund`    : length 99, the `ABUNDANCE CHANGE` card values as printed.
  `NaN` where no card mentions the element. Entries 1 and 2 mirror
  `frac_h`/`frac_he`, which are number fractions, not logs.
- `abund`     : length 99, the TABLE's `log10(N_Z / N_total)` before scaling, for
  Z ≥ 3. All zero when the file has no TABLE block (ATLAS9).
- `xrelative` : length 99, the TABLE's per-element offset in dex. All zero
  without a TABLE block.
- `reference` : which solar table `abund` came from.

**Why `yabund` is stored and not computed.** It is what ATLAS12 would actually
*use* if this model were fed back as `fort.3`: `READIN` reads the `ABUNDANCE
SCALE`/`CHANGE` cards and never sees the `ABUNDANCE TABLE` block on input
(atlas12.for 800-852 — `TABLE` is reachable only from a separate input deck).
The printed cards are therefore the file's own semantics; the TABLE is a second,
lossier statement of the same thing. Deriving one from the other would be an
inference beyond what the file carries, and §B.5's normalization policy says the
Julia side never assumes and never silently fixes.

Where the two statements disagree by more than their rounding, that is a real
property of the file and [`abundance_consistency`](@ref) reports it; the reader
flags it in the provenance note rather than papering over it.

The astronomer-facing interface of §B.5 — the keyword constructor, `logeps`,
`feh`, `xfe`, `mass_fractions`, `sum_fractions`, `vary`, `show`, and
`read_kurucz_card`/`write_kurucz_card` for the standalone cards in
`~/calc_stars/xyz/` — is **not implemented yet**; it is task T3.
"""
struct Abundances
    frac_h::Float64
    frac_he::Float64
    yabund::Vector{Float64}
    abund::Vector{Float64}
    xrelative::Vector{Float64}
    reference::String
    provenance::Provenance
end

"""
    Abundances(frac_h, frac_he, yabund, abund, xrelative; reference="", provenance=Provenance())

Positional constructor over the printed values the file formats carry. Does not
construct abundances from astronomical quantities — that is T3.
"""
function Abundances(frac_h::Real, frac_he::Real,
                    yabund::AbstractVector{<:Real},
                    abund::AbstractVector{<:Real},
                    xrelative::AbstractVector{<:Real};
                    reference::AbstractString = "",
                    provenance::Provenance = Provenance())
    for (name, v) in (("yabund", yabund), ("abund", abund), ("xrelative", xrelative))
        length(v) == NELEM ||
            throw(ArgumentError("$name must have length $NELEM, got $(length(v))"))
    end
    Abundances(Float64(frac_h), Float64(frac_he),
               collect(Float64, yabund), collect(Float64, abund),
               collect(Float64, xrelative), String(reference), provenance)
end

"""
    abundance_consistency(ab) -> (; residual, maxband, flagged, nchecked)
    abundance_consistency(atm)

Compare the two statements an ATLAS12 header makes about the abundances:
the printed `ABUNDANCE CHANGE` value against the printed `ABUNDANCE TABLE` pair.

Returns a named tuple:

- `residual` : length 99, `yabund[Z] - (abund[Z] + xrelative[Z])` for Z ≥ 3,
  `NaN` where there is no card or no table.
- `maxband`  : the largest `|residual|`, or `0.0` if nothing was comparable.
- `nchecked` : how many elements were actually compared — so a caller can tell
  "they all agree" from "there was nothing to compare".
- `flagged`  : `true` when `maxband` exceeds what the two print precisions can
  explain on their own.

**The threshold.** `yabund` is printed F7.2 (half-ulp 0.005) and the table's two
columns F7.3 and F6.3 (half-ulps 0.0005 each). Two numbers that are really equal
can therefore differ by up to 0.006 purely from rounding. The flag uses
`ABUNDANCE_CONSISTENCY_TOL = 0.0055`, the value the porch set: above the F7.2
half-ulp that dominates, below the full 0.006, and comfortably below the 0.01
that a genuine one-digit disagreement would produce.

A flag is not an error. It means the file's own two statements are further apart
than rounding explains, which is a fact about the file — see the 47
`grid_Y/*feh-0.65Y0.15.mod` models, built from `ABUNDANCE SCALE 0.23197` whose
`log10` the TABLE can only print as `-0.635`.
"""
const ABUNDANCE_CONSISTENCY_TOL = 0.0055

function abundance_consistency(ab::Abundances)
    residual = fill(NaN, NELEM)
    maxband = 0.0
    nchecked = 0
    for Z in 3:NELEM
        isnan(ab.yabund[Z]) && continue
        # Without a TABLE block there is no second statement to compare against.
        (ab.abund[Z] == 0.0 && ab.xrelative[Z] == 0.0) && continue
        r = ab.yabund[Z] - (ab.abund[Z] + ab.xrelative[Z])
        residual[Z] = r
        maxband = max(maxband, abs(r))
        nchecked += 1
    end
    (; residual, maxband, flagged = maxband > ABUNDANCE_CONSISTENCY_TOL, nchecked)
end

"""
    yabund(ab, Z)

The `ABUNDANCE CHANGE` card value for element `Z`, as printed. `Z = 1` and
`Z = 2` return the H and He number fractions.

This reads the stored field; it does **not** recompute `ABUND + XRELATIVE`. The
sum of the table's two columns is a different number in general, and
[`abundance_consistency`](@ref) is how you compare them. Kurucz forms his
`YABUND` that way at atlas12.for 2229-2232, but by the time the header is on
disk both have been rounded, independently.
"""
function yabund(ab::Abundances, Z::Integer)
    Z == 1 && return ab.frac_h
    Z == 2 && return ab.frac_he
    ab.yabund[Z]
end

yabund(ab::Abundances) = [yabund(ab, Z) for Z in 1:NELEM]

Base.:(==)(a::Abundances, b::Abundances) =
    a.frac_h == b.frac_h && a.frac_he == b.frac_he &&
    _same(a.yabund, b.yabund) && a.abund == b.abund && a.xrelative == b.xrelative

"Vector equality that treats NaN as equal to NaN, for the sparse `yabund`."
_same(x::Vector{Float64}, y::Vector{Float64}) =
    length(x) == length(y) && all(((a, b),) -> a === b || a == b, zip(x, y))

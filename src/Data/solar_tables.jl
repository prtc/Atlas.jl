# Solar reference tables and atomic weights (T3, spec 04 §4).
#
# Two tables ship, deliberately (spec 04 §4): Asplund et al. 2009, the scale of
# the JPAS grids, and Grevesse & Sauval 1998, the scale of Kurucz's ODFNEW grids
# and of the ATLAS9 solar header. Both are stored **in Kurucz's card convention**
# — log10(N_Z / N_total) for Z >= 3, number fractions of all nuclei for H and He
# — because that is the form the cards on disk carry and the form ATLAS12 reads.
# Converting to A(X) is `logeps`, which subtracts log10(frac_h); see its
# docstring for the -0.036 dex that catches everyone.
#
# Every number here was transcribed from a file on pleiad, not from a paper:
# transcribing the paper would introduce a second convention and a second
# rounding. The provenance of each table names the file it came from. Both
# files are committed under test/data/ and a test re-parses them and asserts
# the tables here match, so the transcription is checked rather than trusted.

"""
Atomic weights by atomic number, Z = 1…99, from `~/calc_stars/xyz/atomic_weights.txt`
(NIST / CIAAW, downloaded 2022-08-25; committed as `test/data/abundances/atomic_weights.txt`).

These are the weights the 2022 JPAS tooling used (`xyz.R`), so mass fractions
computed here are comparable with the numbers in the grid papers. Spec 04 §4
requires the package's own table to be this file.

Value for Z where the source lists no weight: `NaN`. (The source covers 1…99
with no gaps, so no entry is `NaN` today; the fill exists so that a future table
with a gap fails loudly in arithmetic rather than silently contributing zero.)
"""
const ATOMIC_WEIGHT = (
    1.00797, 4.0026, 6.941, 9.01218, 10.81, 12.011, 14.0067, 15.9994,
    18.998403, 20.179, 22.98977, 24.305, 26.98154, 28.0855, 30.97376, 32.06,
    35.453, 39.948, 39.0983, 40.08, 44.9559, 47.9, 50.9415, 51.996,
    54.938, 55.847, 58.9332, 58.7, 63.546, 65.38, 69.72, 72.59,
    74.9216, 78.96, 79.904, 83.8, 85.4678, 87.62, 88.9059, 91.22,
    92.9064, 95.94, 98.0, 101.07, 102.9055, 106.4, 107.868, 112.41,
    114.82, 118.69, 121.75, 127.6, 126.9045, 131.3, 132.9054, 137.33,
    138.9055, 140.12, 140.9077, 144.24, 145.0, 150.4, 151.96, 157.25,
    158.9254, 162.5, 164.9304, 167.26, 168.9342, 173.04, 174.967, 178.49,
    180.9479, 183.85, 186.207, 190.2, 192.22, 195.09, 196.9665, 200.59,
    204.37, 207.2, 208.9804, 209.0, 210.0, 222.0, 223.0, 226.0254,
    227.0278, 232.0381, 231.0359, 238.029, 237.0482, 242.0, 243.0, 247.0,
    247.0, 251.0, 252.0)

"""
    SolarTable

A solar composition in Kurucz's card convention, with its citation.

- `frac_h`, `frac_he` : number fractions of all nuclei (the `ABUNDANCE CHANGE 1 … 2 …` card).
- `abund`             : length 99, `log10(N_Z / N_total)` for Z ≥ 3; entries 1
                        and 2 are `NaN` (H and He are number fractions, not logs,
                        in this convention — keeping them `NaN` makes a caller
                        that forgets say so rather than compute nonsense).
- `name`              : the key, e.g. `:Asplund2009`.
- `citation`          : bibliographic.
- `source`            : the file on pleiad these numbers were transcribed from.
"""
struct SolarTable
    name::Symbol
    frac_h::Float64
    frac_he::Float64
    abund::Vector{Float64}
    citation::String
    source::String
end

_solar_abund(metals::NTuple{97,Float64}) = [NaN, NaN, metals...]

"""
Asplund, Grevesse, Sauval & Scott (2009), ARA&A 47, 481, in Kurucz's card
convention as `~/calc_stars/xyz/abundances_a+09.txt` states it. This is the
scale of every JPAS grid card (`abund_feh*.txt`) and therefore of
`~/grids/jpas_2026.07/`.

Verified in the 2026-09-17 abundance audit: A(X) = card + 12 − log10(0.92068)
reproduces the published A09 values for C, N, O, Na, Mg, Si, Ca, Fe and Ni to
the card's two decimals.
"""
const SOLAR_ASPLUND2009 = SolarTable(:Asplund2009, 0.92068, 0.07836,
    _solar_abund((
        -10.99, -10.66, -9.34, -3.61, -4.21, -3.35, -7.48, -4.11,
        -5.80, -4.44, -5.59, -4.53, -6.63, -4.92, -6.54, -5.64,
        -7.01, -5.70, -8.89, -7.09, -8.11, -6.40, -6.61, -4.54,
        -7.05, -5.82, -7.85, -7.48, -9.00, -8.39, -9.74, -8.70,
        -9.50, -8.79, -9.52, -9.17, -9.83, -9.46, -10.58, -10.16,
        -20.00, -10.29, -11.13, -10.47, -11.10, -10.33, -11.24, -10.00,
        -11.03, -9.86, -10.49, -9.80, -10.96, -9.86, -10.94, -10.46,
        -11.32, -10.62, -20.00, -11.08, -11.52, -10.97, -11.74, -10.94,
        -11.56, -11.12, -11.94, -11.20, -11.94, -11.19, -12.16, -11.19,
        -11.78, -10.64, -10.66, -10.42, -11.12, -10.87, -11.14, -10.29,
        -11.39, -20.00, -20.00, -20.00, -20.00, -20.00, -20.00, -12.02,
        -20.00, -12.58, -20.00, -20.00, -20.00, -20.00, -20.00, -20.00,
        -20.00)),
    "Asplund, Grevesse, Sauval & Scott (2009), ARA&A 47, 481",
    "~/calc_stars/xyz/abundances_a+09.txt (committed as test/data/abundances/abundances_a+09.txt)")

"""
Grevesse & Sauval (1998), Space Sci. Rev. 85, 161 — the scale of Kurucz's
ODFNEW grids, transcribed from the `ABUNDANCE` block of the ATLAS9 solar model
`test/data/models/ap00t5777g44377k1odfnew.dat`.

Identified per spec 04 §4 by A(Fe) = 7.50: the card says `26 -4.54` with
`frac_h = 0.92040`, so A(Fe) = −4.54 + 12 − log10(0.92040) = 7.496, i.e. 7.50 to
the card's precision, with the −0.036 dex log(N/N_total) offset that §4 names.

This is the table `Fidelity` work wants, because it is the one on the solar
model header ATLAS9 shipped.
"""
const SOLAR_GREVESSE_SAUVAL1998 = SolarTable(:GS98, 0.92040, 0.07834,
    _solar_abund((
        -10.94, -10.64, -9.49, -3.52, -4.12, -3.21, -7.48, -3.96,
        -5.71, -4.46, -5.57, -4.49, -6.59, -4.71, -6.54, -5.64,
        -6.92, -5.68, -8.87, -7.02, -8.04, -6.37, -6.65, -4.54,
        -7.12, -5.79, -7.83, -7.44, -9.16, -8.63, -9.67, -8.63,
        -9.41, -8.73, -9.44, -9.07, -9.80, -9.44, -10.62, -10.12,
        -20.00, -10.20, -10.92, -10.35, -11.10, -10.27, -10.38, -10.04,
        -11.04, -9.80, -10.53, -9.87, -10.91, -9.91, -10.87, -10.46,
        -11.33, -10.54, -20.00, -11.03, -11.53, -10.92, -11.69, -10.90,
        -11.78, -11.11, -12.04, -10.96, -11.98, -11.16, -12.17, -10.93,
        -11.76, -10.59, -10.69, -10.24, -11.03, -10.91, -11.14, -10.09,
        -11.33, -20.00, -20.00, -20.00, -20.00, -20.00, -20.00, -11.95,
        -20.00, -12.54, -20.00, -20.00, -20.00, -20.00, -20.00, -20.00,
        -20.00)),
    "Grevesse & Sauval (1998), Space Sci. Rev. 85, 161",
    "ATLAS9 ODFNEW solar model header, test/data/models/ap00t5777g44377k1odfnew.dat")

"""
The solar tables the package ships, by key. Spec 04 §4: deliberately minimal;
others are added when a use appears, each with a citation and a test against a
Kurucz-convention card.

`:GS98` and `:GrevesseSauval1998` are the same table; `:Asplund2009` and `:A09`
likewise.
"""
const SOLAR_TABLES = Dict{Symbol,SolarTable}(
    :Asplund2009         => SOLAR_ASPLUND2009,
    :A09                 => SOLAR_ASPLUND2009,
    :GS98                => SOLAR_GREVESSE_SAUVAL1998,
    :GrevesseSauval1998  => SOLAR_GREVESSE_SAUVAL1998,
)

"""
    solar_table(name) -> SolarTable

Look a shipped solar table up by key (`:Asplund2009`, `:A09`, `:GS98`,
`:GrevesseSauval1998`). Passing a `SolarTable` returns it unchanged, so callers
can accept either.

Throws on an unknown key, listing what exists — an unknown reference is never
silently replaced by a default, because which solar table you meant is exactly
the thing spec 04 §4 rule 1 says must never be implied.
"""
function solar_table(name::Symbol)
    haskey(SOLAR_TABLES, name) || throw(ArgumentError(
        "unknown solar table $(repr(name)); shipped: " *
        join(sort(string.(collect(keys(SOLAR_TABLES)))), ", ")))
    SOLAR_TABLES[name]
end
solar_table(t::SolarTable) = t

"""
    solar_citation(name) -> String

The bibliographic citation of a shipped solar table. Spec 04 §4 requires every
table to carry one; this is how a provenance note or a paper gets it.
"""
solar_citation(name) = solar_table(name).citation

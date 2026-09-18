# LineList: the in-memory twin of the spec 04 2.2 line-data schema, and the
# reader for Kurucz's gfall fixed-width ASCII format.
#
# Field names follow spec 04 2.2 (`wl_vac`, `wl_published`, `loggf`, `species`,
# ...) rather than the Fortran variable names of spec 00 B.4, by porch ruling of
# 2026-09-18: the 2.2 schema was decided after B.4 and the in-memory and HDF5
# forms must round-trip. The Fortran names survive in `GFALL_COLUMNS` and in the
# parser's docstring, which is the verbatim layer.

"""
    GFALL_COLUMNS

FORMAT 140 of `upstream/castelli/source_codes/syntheg/rgfalllinesnew.for`
(line 135-136), as `(fortran_name, first_column, last_column, edit_descriptor)`,
1-based and inclusive:

```
      READ(11,140,END=145)WL,GFLOG,CODE,E,XJ,LABEL,EP,XJP,LABELP,
     1 GR,GS,GW,REF,NBLO,NBUP,ISO1,X1,ISO2,X2,OTHER1,
     2 OTHER2,LANDE,LANDEP,ISOSHIFT,alpha
  140 FORMAT(F11.4,F7.3,F6.2,F12.3,F5.1,1X,A10,F12.3,F5.1,1X,A10,
     1 F6.2,F6.2,F6.2,A4,I2,I2,I3,F6.3,I3,F6.3,A10,A10,2I5,I6,f6.3)
```

| cols | name | descriptor | meaning |
|---|---|---|---|
| 1-11 | `WL` | F11.4 | wavelength, **nm**; air at and above 200 nm, vacuum below (line 16) |
| 12-18 | `GFLOG` | F7.3 | log10(gf) |
| 19-24 | `CODE` | F6.2 | Z.ion, e.g. 26.01 = Fe II |
| 25-36 | `E` | F12.3 | lower level energy, cm⁻¹; **negative = predicted (unmeasured) level** |
| 37-41 | `XJ` | F5.1 | lower level J |
| 42 | | 1X | blank |
| 43-52 | `LABEL` | A10 | lower level configuration label |
| 53-64 | `EP` | F12.3 | upper level energy, cm⁻¹; sign convention as `E` |
| 65-69 | `XJP` | F5.1 | upper level J |
| 70 | | 1X | blank |
| 71-80 | `LABELP` | A10 | upper level configuration label |
| 81-86 | `GR` | F6.2 | log10 γ_rad [s⁻¹] |
| 87-92 | `GS` | F6.2 | log10 γ_Stark per electron |
| 93-98 | `GW` | F6.2 | log10 γ_vdW per H atom at 10 000 K |
| 99-102 | `REF` | A4 | source reference for gf and damping |
| 103-104 | `NBLO` | I2 | departure-coefficient index, lower level |
| 105-106 | `NBUP` | I2 | departure-coefficient index, upper level |
| 107-109 | `ISO1` | I3 | isotope number, component 1 |
| 110-115 | `X1` | F6.3 | log fractional isotopic abundance, component 1 |
| 116-118 | `ISO2` | I3 | isotope number, component 2 |
| 119-124 | `X2` | F6.3 | log fractional isotopic abundance, component 2 |
| 125-134 | `OTHER1` | A10 | hyperfine shifts, re-read as `2I5` in units of 0.001 cm⁻¹ |
| 135-144 | `OTHER2` | A10 | re-read as `A6,I1,A3` = IXFIXFP, LINESIZE, AUTO |
| 145-149 | `LANDE` | I5 | Landé g, lower, in units of 0.001 |
| 150-154 | `LANDEP` | I5 | Landé g, upper, in units of 0.001 |
| 155-160 | `ISOSHIFT` | I6 | isotope shift, mÅ (0.0001 nm); see the dated comments at line 50-51 |
| 161-166 | `alpha` | F6.3 | van der Waals temperature exponent |

Both `F12.3` energy fields are wider than `gfall2023.dat` ever needs: **column 25
and column 53, their first columns, are blank in all 1 124 440 records**. So no
record in that file can tell `E` at 25-36 from `E` at 26-36, and a one-column
error in either field is invisible to any test built from it. The widths above
are the format's, not the file's, and `test_linelist.jl` pins them with a
synthetic record that fills both.

Note that `ISOSHIFT`'s unit changed twice in Kurucz's own header comments
(mK → mÅ, 25 June 2005); the live code is `DWLISO = ISOSHIFT*.0001` (line 162),
i.e. mÅ, and that is what this reader records.

`alpha` occupies columns 161-166 but **no record in `gfall2023.dat` is longer
than 160 characters**, so it is always absent there. Fortran's formatted READ
pads a short record with blanks, and a blank F6.3 field reads as 0.0; this
reader does the same, so `alpha_vdw` is 0 throughout that file rather than
missing. Records are also short at the tail generally: 2 579 of the first
200 000 lines stop at column 154 (no `ISOSHIFT`).
"""
const GFALL_COLUMNS = (
    (:WL,       1,  11, "F11.4"),
    (:GFLOG,   12,  18, "F7.3"),
    (:CODE,    19,  24, "F6.2"),
    (:E,       25,  36, "F12.3"),
    (:XJ,      37,  41, "F5.1"),
    (:LABEL,   43,  52, "A10"),
    (:EP,      53,  64, "F12.3"),
    (:XJP,     65,  69, "F5.1"),
    (:LABELP,  71,  80, "A10"),
    (:GR,      81,  86, "F6.2"),
    (:GS,      87,  92, "F6.2"),
    (:GW,      93,  98, "F6.2"),
    (:REF,     99, 102, "A4"),
    (:NBLO,   103, 104, "I2"),
    (:NBUP,   105, 106, "I2"),
    (:ISO1,   107, 109, "I3"),
    (:X1,     110, 115, "F6.3"),
    (:ISO2,   116, 118, "I3"),
    (:X2,     119, 124, "F6.3"),
    (:OTHER1, 125, 134, "A10"),
    (:OTHER2, 135, 144, "A10"),
    (:LANDE,  145, 149, "I5"),
    (:LANDEP, 150, 154, "I5"),
    (:ISOSHIFT, 155, 160, "I6"),
    (:ALPHA,  161, 166, "F6.3"),
)

# Flag bits (spec 04 2.2, `flags` column).
const LINE_PREDICTED   = 0x01   # bit0: predicted line (E or EP negative)
const LINE_AUTOIONIZING = 0x02  # bit1: AUTO == "AUT" in OTHER2
const LINE_NLTE         = 0x04  # bit2: from nltelines.bin (not this reader)
const LINE_WL_FROM_LEVELS = 0x08 # bit3: no published wavelength
# Bits 2 and 3 are declared because spec 04 2.2 lists them, and are never set by
# `read_gfall`: gfall carries no NLTE marking (that is `nltelines.bin`, task T4d)
# and every one of its records has a published wavelength. They are here so the
# bit numbering is fixed now rather than renegotiated when those readers land.

"""
    LINE_LEVELS_SWAPPED

bit4: the source record printed the *upper* level in its first energy field.

Kurucz's `E`/`EP` are "a suffix P stands for prime indicating the second
configuration" (`rgfalllinesnew.for` line 19-20) — first and second
configuration, **not** lower and upper level; his own reader takes
`ELO=DMIN1(DABS(E),DABS(EP))` (line 189) to get the lower one. `LineList`
stores `e_low`/`e_up` ordered by |E|, which is what every consumer wants, so for
469 501 of the 1 124 440 records in `gfall2023.dat` (42 %) the stored order is
not the printed order. This bit remembers that, and [`write_gfall`](@ref) uses
it to put the pair back the way the file had it. Without it the writer would be
correct physics and a different file.
"""
const LINE_LEVELS_SWAPPED = 0x10

"""
    LINE_RECORD_SHIFTED

bit5: the source record's fixed-width columns are **misaligned**, so the fields
after `REF` do not sit where FORMAT 140 says they do.

18 records of `gfall2023.dat` are like this: an `A4` `REF` value that ran long
(`FW06`, `PTP `, `C05  `) pushed everything to its right by a character or two.
Kurucz's reader absorbs them because Fortran's `BLANK='NULL'` ignores blanks
inside a numeric field (see [`_i`](@ref)), so `'0 0'` reads as 0 and `'9  92'`
as 992 — the *values* survive, the *layout* does not.

The consequence for [`write_gfall`](@ref): such a record cannot be reproduced by
printing its fields at their nominal columns, because that would silently
straighten a crooked record into a different byte string. The writer emits the
stored raw record instead (`raw`), and this bit is what tells it to.
"""
const LINE_RECORD_SHIFTED = 0x20

"""
    LineList

Columnar line data — a struct of vectors, one entry per transition — holding
atomic *and* molecular lines in one table (spec 00 B.4, decided 2026-09-17).
Column names and units follow spec 04 2.2.

Every wavelength is in **nanometres**. `wl_vac` is vacuum (spec 00 B.4, "Vacuum
everywhere"); `wl_published` is the source's own scale, kept verbatim so the
conversion is auditable and reversible.

```julia
wl_vac          Vector{Float64}   nm, vacuum
wl_published    Vector{Float64}   nm, as printed in the source (air >= 200 nm for gfall)
wl_from_levels  Vector{Float64}   nm, vacuum, 1e7/(e_up - e_low); consistency check only
loggf           Vector{Float32}   log10(gf), per species, nothing folded in
species         Vector{Int32}     Kurucz CODE x 100: 2600 = Fe I, 2601 = Fe II
isotope         Vector{Int16}     ISO1 (component 1); 0 = natural mix
e_low, e_up     Vector{Float64}   cm^-1, sign kept (negative = predicted level)
j_low, j_up     Vector{Float32}
log_gamma_rad   Vector{Float32}   log10 gamma_rad [s^-1]; NaN where the source has none
log_gamma_stark Vector{Float32}   log10 gamma_Stark / N_e
log_gamma_vdw   Vector{Float32}   log10 gamma_vdW / N_H at 10 000 K
alpha_vdw       Vector{Float32}   vdW temperature exponent; NaN = default
label_low/up    Vector{String}    10 characters, trailing blanks stripped
ref             Vector{String}    4 characters
flags           Vector{UInt8}     bit0 predicted, bit1 autoionizing, bit2 NLTE, bit3 wl from levels
lande_low/up    Vector{Int16}     Lande g in units of 0.001
iso_shift       Vector{Int32}     isotope shift, mA
hyperfine_low/up Vector{Int16}    hyperfine shift from OTHER1, units of 0.001 cm^-1
nblo, nbup      Vector{Int16}     departure-coefficient indices
x1, x2          Vector{Float32}   log fractional isotopic abundances
iso2            Vector{Int16}     isotope number, component 2
other1          Vector{String}    OTHER1 verbatim (2I5 hyperfine shifts, or blank)
other2          Vector{String}    OTHER2 verbatim (A6,I1,A3 = IXFIXFP, LINESIZE, AUTO)
raw             Vector{String}    the source record, trailing blanks stripped; "" if not from a file
provenance      Provenance
```

`raw` is the record as it was read. It costs ~160 bytes a line (a fifth of the
`LineList`'s footprint) and it buys the only honest answer to "what did the file
actually say", which matters for a source with 1 728 non-conformant numeric
fields and 18 misaligned records. [`write_gfall`](@ref) falls back to it when a
record cannot be reproduced from its fields.

`other1` and `other2` are kept as raw text as well as decoded, in the spirit of
T2's verbatim abundance storage, because neither survives a decode-and-reprint:

- `OTHER1` is blank on most records and `'    0    0'` on others. Fortran's
  `2I5` read gives 0 for both, so the decoded `hyperfine_low`/`hyperfine_up`
  cannot tell them apart, and a writer that reprints from the integers turns
  every blank field into `'    0    0'` — a different file with the same
  meaning. 49 646 of the first 50 000 records differ in exactly this way.
- `OTHER2` packs three fields of which only `AUTO` is decoded here; 273 061
  records in `gfall2023.dat` carry something there.

The decoded columns are what physics should read; the verbatim ones are what
[`write_gfall`](@ref) prints.

Columns a source does not carry are NaN (floats), empty (strings) or a
sentinel; `columns_present` reports which are real, mirroring the HDF5
attribute of spec 04 2.2.

`length(ll)` is the number of lines; `ll[i]` returns a `NamedTuple` of row `i`.
"""
struct LineList
    wl_vac::Vector{Float64}
    wl_published::Vector{Float64}
    wl_from_levels::Vector{Float64}
    loggf::Vector{Float32}
    species::Vector{Int32}
    isotope::Vector{Int16}
    e_low::Vector{Float64}
    e_up::Vector{Float64}
    j_low::Vector{Float32}
    j_up::Vector{Float32}
    log_gamma_rad::Vector{Float32}
    log_gamma_stark::Vector{Float32}
    log_gamma_vdw::Vector{Float32}
    alpha_vdw::Vector{Float32}
    label_low::Vector{String}
    label_up::Vector{String}
    ref::Vector{String}
    flags::Vector{UInt8}
    lande_low::Vector{Int16}
    lande_up::Vector{Int16}
    iso_shift::Vector{Int32}
    hyperfine_low::Vector{Int16}
    hyperfine_up::Vector{Int16}
    nblo::Vector{Int16}
    nbup::Vector{Int16}
    x1::Vector{Float32}
    x2::Vector{Float32}
    iso2::Vector{Int16}
    other1::Vector{String}
    other2::Vector{String}
    raw::Vector{String}
    provenance::Provenance
end

"The column names of `LineList`, in declaration order, excluding `provenance`."
const LINELIST_COLUMNS = Tuple(f for f in fieldnames(LineList) if f !== :provenance)

Base.length(ll::LineList) = length(ll.wl_vac)
Base.size(ll::LineList) = (length(ll),)
Base.isempty(ll::LineList) = length(ll) == 0

"""
    LineList(; n=0, provenance=Provenance())

An empty `LineList` with `n` uninitialised rows, or with all columns sized 0.
Used by the readers, which fill the columns in place.
"""
function LineList(; n::Integer = 0, provenance::Provenance = Provenance())
    f(::Type{T}) where {T} = Vector{T}(undef, n)
    return LineList(
        f(Float64), f(Float64), f(Float64),          # wl_vac, wl_published, wl_from_levels
        f(Float32), f(Int32), f(Int16),              # loggf, species, isotope
        f(Float64), f(Float64), f(Float32), f(Float32),  # e_low, e_up, j_low, j_up
        f(Float32), f(Float32), f(Float32), f(Float32),  # gammas, alpha
        f(String), f(String), f(String),             # label_low, label_up, ref
        f(UInt8),                                    # flags
        f(Int16), f(Int16), f(Int32),                # lande_low, lande_up, iso_shift
        f(Int16), f(Int16),                          # hyperfine_low, hyperfine_up
        f(Int16), f(Int16),                          # nblo, nbup
        f(Float32), f(Float32), f(Int16),            # x1, x2, iso2
        f(String), f(String), f(String),              # other1, other2, raw
        provenance,
    )
end

"""
    getindex(ll::LineList, i::Integer) -> NamedTuple

Row `i` as a `NamedTuple` over [`LINELIST_COLUMNS`](@ref). Copies; a `LineList`
is a store of columns, not of row objects.
"""
Base.getindex(ll::LineList, i::Integer) =
    NamedTuple{LINELIST_COLUMNS}(map(c -> getfield(ll, c)[i], LINELIST_COLUMNS))

"""
    getindex(ll::LineList, idx) -> LineList

A `LineList` of the selected rows (any index a `Vector` accepts: a range, a
vector of indices, a `BitVector` mask). Provenance is carried over with the
selection recorded in its note.
"""
function Base.getindex(ll::LineList, idx::AbstractVector)
    p = ll.provenance
    note = isempty(p.note) ? "subset of $(length(ll)) lines" :
                             p.note * "; subset of $(length(ll)) lines"
    cols = map(c -> getfield(ll, c)[idx], LINELIST_COLUMNS)
    return LineList(cols..., Provenance(p.source, p.sha256, p.created, p.code, note))
end

"""
    columns_present(ll) -> NamedTuple

Which columns carry real data, as the HDF5 attribute `columns_present` of spec
04 2.4 will record. A float column counts as present when at least one entry is
not `NaN`; a string column when at least one entry is non-empty; an integer
column is always present (it has no missing sentinel that is distinguishable
from a real zero).
"""
function columns_present(ll::LineList)
    present(v::AbstractVector{<:AbstractFloat}) = any(!isnan, v)
    present(v::AbstractVector{<:AbstractString}) = any(!isempty, v)
    present(v::AbstractVector) = true
    return NamedTuple{LINELIST_COLUMNS}(map(c -> present(getfield(ll, c)), LINELIST_COLUMNS))
end

function Base.show(io::IO, ::MIME"text/plain", ll::LineList)
    n = length(ll)
    print(io, "LineList: ", n, " line", n == 1 ? "" : "s")
    if n > 0
        lo, hi = extrema(ll.wl_vac)
        nsp = length(unique(ll.species))
        npred = count(f -> f & LINE_PREDICTED != 0, ll.flags)
        print(io, ", ", round(lo, digits = 4), "-", round(hi, digits = 4),
              " nm (vacuum), ", nsp, " species")
        npred > 0 && print(io, ", ", npred, " with a predicted level")
    end
    isempty(ll.provenance.source) || print(io, "\n  source: ", ll.provenance.source)
    return nothing
end

Base.show(io::IO, ll::LineList) = print(io, "LineList(", length(ll), " lines)")

# ---------------------------------------------------------------------------
# Fixed-width field parsing
#
# Fortran's formatted READ is more forgiving than `parse`, in two ways this file
# actually meets, so both are reproduced rather than worked around:
#   - an all-blank numeric field reads as zero, not as an error;
#   - a record shorter than the format is padded with blanks, so its trailing
#     fields read as zero / empty.
# ---------------------------------------------------------------------------

"Columns `a:b` of `s`, or `\"\"` when the record stops before `a` (Fortran's blank padding)."
@inline function _slice(s::AbstractString, a::Int, b::Int)
    n = ncodeunits(s)
    a > n && return SubString(s, 1, 0)
    return SubString(s, a, min(b, n))
end

"""
Fortran `Fw.d` read: an all-blank field is 0.0, and embedded blanks are ignored
(`BLANK='NULL'`), exactly as for `Iw` — see [`_i`](@ref) for why that matters
here.

The `d` of `Fw.d` is *not* applied: it supplies an implied decimal point only
when the field has none, and every numeric field in `gfall2023.dat` prints its
own point. 1 728 records (0.15 %) print a different number of decimals than the
format declares — `' -1.08 '` in an `F7.3` `GFLOG` field, `'   102.641 '` in an
`F11.4` `WL` field — and Fortran reads those at face value because the point is
there. So does this.
"""
@inline function _f(s::AbstractString, a::Int, b::Int)
    t = strip(_slice(s, a, b))
    isempty(t) && return 0.0
    occursin(' ', t) && (t = replace(t, " " => ""))
    isempty(t) && return 0.0
    return parse(Float64, t)
end

"""
Fortran `Iw` read: an all-blank field is 0, and **embedded blanks are ignored**.

Both are Fortran's behaviour, not leniency added here. A formatted READ under
the default `BLANK='NULL'` mode drops blanks inside a numeric field, so `'9  92'`
reads as 992 and `'0 0'` as 0.

This is not a hypothetical. 18 records of `gfall2023.dat` have their tail fields
shifted one column right because the `A4` `REF` field ran long — `FW06`, `PTP `,
`C05  ` — pushing `NBLO` onward by a character, e.g.

    ...-7.65K03  0 0  0 0.000...     the normal case
    ...-7.95FW06  0 0  0 0.000...    line 522316, shifted

Kurucz's reader swallows these without comment because of the blank rule; a
strict parser rejects them. Reproducing the rule keeps this reader on the
oracle's side of that difference. The affected records are at lines 454240,
460420, 501264, 507067, 522316, 528647 and twelve others; `ISO1` and `LANDEP`
are the fields that catch it.
"""
@inline function _i(s::AbstractString, a::Int, b::Int)
    t = strip(_slice(s, a, b))
    isempty(t) && return 0
    occursin(' ', t) && (t = replace(t, " " => ""))
    isempty(t) && return 0
    return parse(Int, t)
end

"Fortran `Aw` read, trailing blanks stripped."
@inline _a(s::AbstractString, a::Int, b::Int) = String(rstrip(_slice(s, a, b)))

"""
    parse_gfall_line(record) -> NamedTuple

One gfall record parsed per FORMAT 140, returning the Fortran quantities under
their Fortran names ([`GFALL_COLUMNS`](@ref)). This is the verbatim layer: no
unit conversion, no air→vacuum, no sign fixing. `read_gfall` builds the spec 04
columns from it.

Blank numeric fields read as zero and short records are blank-padded, which is
what Fortran's formatted READ does; see [`GFALL_COLUMNS`](@ref) on `alpha`.
"""
function parse_gfall_line(record::AbstractString)
    other1 = _slice(record, 125, 134)
    # OTHER1 is re-read as 2I5 hyperfine shifts, rgfalllinesnew.for 157-160.
    hf_lo = _i(other1, 1, 5)
    hf_up = _i(other1, 6, 10)
    other2 = _a(record, 135, 144)
    # OTHER2 is re-read as A6,I1,A3 = IXFIXFP, LINESIZE, AUTO (line 158).
    auto = String(strip(_slice(other2, 8, 10)))
    return (
        WL       = _f(record,   1,  11),
        GFLOG    = _f(record,  12,  18),
        CODE     = _f(record,  19,  24),
        E        = _f(record,  25,  36),
        XJ       = _f(record,  37,  41),
        LABEL    = _a(record,  43,  52),
        EP       = _f(record,  53,  64),
        XJP      = _f(record,  65,  69),
        LABELP   = _a(record,  71,  80),
        GR       = _f(record,  81,  86),
        GS       = _f(record,  87,  92),
        GW       = _f(record,  93,  98),
        REF      = _a(record,  99, 102),
        NBLO     = _i(record, 103, 104),
        NBUP     = _i(record, 105, 106),
        ISO1     = _i(record, 107, 109),
        X1       = _f(record, 110, 115),
        ISO2     = _i(record, 116, 118),
        X2       = _f(record, 119, 124),
        OTHER1   = _a(record, 125, 134),
        OTHER2   = other2,
        LANDE    = _i(record, 145, 149),
        LANDEP   = _i(record, 150, 154),
        ISOSHIFT = _i(record, 155, 160),
        ALPHA    = _f(record, 161, 166),
        HYPERFINE_LOW = hf_lo,
        HYPERFINE_UP  = hf_up,
        AUTO     = auto,
        SHIFTED  = _shifted(record),
    )
end

"""
    _shifted(record) -> Bool

Whether this record's columns are misaligned, detected the only way the file
allows: an **embedded blank inside an integer field**. A well-formed `I2`/`I3`/
`I5`/`I6` field is blanks then digits; a blank *between* digits means the value
was pushed out of its box by a neighbour that overran — in `gfall2023.dat`,
always an `A4` `REF` that was really 5 or 6 characters.

Sets [`LINE_RECORD_SHIFTED`](@ref). 18 records of `gfall2023.dat` trip it.
"""
function _shifted(record::AbstractString)
    for (a, b) in ((103, 104), (105, 106), (107, 109), (116, 118),
                   (145, 149), (150, 154), (155, 160))
        t = strip(_slice(record, a, b))
        (!isempty(t) && occursin(' ', t)) && return true
    end
    return false
end

"""
    species_code(code::Real) -> Int32

Kurucz's `CODE` (F6.2, `Z.ion`) as the integer species code of spec 04 2.2:
`CODE × 100` rounded, so 26.01 → 2601 (Fe II), 1.00 → 100 (H I), 606.00 → 60600
(C₂).

Rounding, not truncation: `CODE` arrives from an F6.2 read as the nearest
`Float64` to a two-decimal literal, and 26.01 is below 26.01 in binary, so
`Int(26.01 * 100)` truncates to 2600 — the wrong ion. ATLAS/SYNTHE hits the same
hazard and adds a fudge: `ICHARGE=(CODE-FLOAT(NELEM))*100.+.1`
(`rgfalllinesnew.for` line 199). `round` is the clean equivalent and agrees with
it on every code in `gfall2023.dat`.
"""
species_code(code::Real) = Int32(round(Float64(code) * 100))

"""
    read_gfall(path; max_lines=nothing, wl_range=nothing) -> LineList

Read a Kurucz gfall fixed-width ASCII line list into a [`LineList`](@ref),
parsing FORMAT 140 of `rgfalllinesnew.for` ([`GFALL_COLUMNS`](@ref)).

What the reader does beyond parsing, and why each is here:

- **`wl_vac`**. The published wavelength is air at and above 200 nm and vacuum
  below (`rgfalllinesnew.for` line 16), and `Atlas.Data` is vacuum throughout
  (spec 00 B.4), so `wl_published` is converted once, here, by
  [`gfall_wl_vacuum`](@ref). SYNTHE's own reader does *not* do this — see that
  function's docstring — so this step has no Fortran counterpart and is a
  decision of the port, not a port of a decision.
- **`e_low` / `e_up`** are the *lower* and *upper* level, assigned by energy:
  Kurucz's `E`/`EP` are "first and second configuration", not low and high
  (`rgfalllinesnew.for` line 20-21 and the `NBLO`/`NBUP` comment at line 42-43),
  and `ELO=DMIN1(DABS(E),DABS(EP))` at line 189 is the Fortran taking the
  smaller |E| as the lower level. **Signs are kept**: a negative energy marks a
  predicted (unmeasured) level in Kurucz's convention and is never `abs()`ed
  away, though the comparison that orders the two levels uses |E| as the Fortran
  does. The `LINE_PREDICTED` flag records that either level was negative.
- **`wl_from_levels`** = `1e7/(|e_up| - |e_low|)` nm, vacuum — the wavelength
  the levels imply, which is what `IFVAC=1` would have used (line 165-166,
  without the hyperfine and isotope shifts, which belong to the line not the
  levels). Stored beside `wl_vac` as a consistency check, per spec 04 2.3;
  nothing is "fixed" from it. `Inf` where the two levels are equal.
- **Damping**: `GR`, `GS`, `GW` of exactly 0.00 mean *absent*, not
  log₁₀γ = 0. The Fortran substitutes its own value in that case — for γ_rad,
  `GAMMAR=2.223D13/WLVAC**2` (line 195-197), and the header comment at line
  30-32 says γ_vdW falls back to Aller and γ_Stark to Peytremann. Those
  substitutions are *physics*, applied at load time by `Atlas.Synthe`, not data;
  spec 04 2.2 says so explicitly ("NaN when the source has none ... and the
  reader's rule applies at load"). So this reader stores `NaN`, and the rules
  are line 1's job.
- **`alpha_vdw`**: 0.0 in the file means "default", so it too is stored as
  `NaN`. In `gfall2023.dat` the field is never present at all (records stop at
  column 160), so the column is `NaN` throughout.

Keyword arguments:

- `max_lines`: stop after this many records. For sampling a large file.
- `wl_range`: `(lo, hi)` in nm on the **published** scale, inclusive; records
  outside are skipped. Cheap because the file is sorted by wavelength, but no
  early exit is taken — a corrupted or unsorted file must still be read whole.

Blank lines are skipped. A record that fails to parse raises, naming the line
number and the record, rather than being dropped silently.
"""
function read_gfall(path::AbstractString;
                    max_lines::Union{Nothing,Integer} = nothing,
                    wl_range::Union{Nothing,Tuple{Real,Real}} = nothing)

    wl_vac          = Float64[]
    wl_published    = Float64[]
    wl_from_levels  = Float64[]
    loggf           = Float32[]
    species         = Int32[]
    isotope         = Int16[]
    e_low           = Float64[]
    e_up            = Float64[]
    j_low           = Float32[]
    j_up            = Float32[]
    log_gamma_rad   = Float32[]
    log_gamma_stark = Float32[]
    log_gamma_vdw   = Float32[]
    alpha_vdw       = Float32[]
    label_low       = String[]
    label_up        = String[]
    ref             = String[]
    flags           = UInt8[]
    lande_low       = Int16[]
    lande_up        = Int16[]
    iso_shift       = Int32[]
    hyperfine_low   = Int16[]
    hyperfine_up    = Int16[]
    nblo            = Int16[]
    nbup            = Int16[]
    x1              = Float32[]
    x2              = Float32[]
    iso2            = Int16[]
    other1          = String[]
    other2          = String[]
    raw             = String[]

    nread = 0
    open(path, "r") do io
        for (lineno, record) in enumerate(eachline(io))
            isempty(strip(record)) && continue

            r = try
                parse_gfall_line(record)
            catch err
                throw(ArgumentError(
                    "gfall parse failed at $(path):$(lineno): $(sprint(showerror, err))\n" *
                    "  record: $(repr(record))"))
            end

            if wl_range !== nothing
                (r.WL < wl_range[1] || r.WL > wl_range[2]) && continue
            end

            # Lower/upper by |E|, as ELO=DMIN1(DABS(E),DABS(EP)) does; signs kept.
            inorder = abs(r.E) <= abs(r.EP)
            elo, eup = inorder ? (r.E, r.EP) : (r.EP, r.E)
            jlo, jup = inorder ? (r.XJ, r.XJP) : (r.XJP, r.XJ)
            llo, lup = inorder ? (r.LABEL, r.LABELP) : (r.LABELP, r.LABEL)
            hlo, hup = inorder ? (r.HYPERFINE_LOW, r.HYPERFINE_UP) :
                                 (r.HYPERFINE_UP, r.HYPERFINE_LOW)
            nlo, nup = inorder ? (r.NBLO, r.NBUP) : (r.NBUP, r.NBLO)

            fl = UInt8(0)
            (r.E < 0 || r.EP < 0) && (fl |= LINE_PREDICTED)
            r.AUTO == "AUT" && (fl |= LINE_AUTOIONIZING)
            inorder || (fl |= LINE_LEVELS_SWAPPED)
            r.SHIFTED && (fl |= LINE_RECORD_SHIFTED)

            push!(wl_published,   r.WL)
            push!(wl_vac,         gfall_wl_vacuum(r.WL))
            push!(wl_from_levels, 1.0e7 / (abs(eup) - abs(elo)))
            push!(loggf,          r.GFLOG)
            push!(species,        species_code(r.CODE))
            push!(isotope,        r.ISO1)
            push!(e_low,          elo)
            push!(e_up,           eup)
            push!(j_low,          jlo)
            push!(j_up,           jup)
            # 0.00 in the file means "absent"; the substitution rule is load-time physics.
            push!(log_gamma_rad,   r.GR == 0 ? NaN32 : Float32(r.GR))
            push!(log_gamma_stark, r.GS == 0 ? NaN32 : Float32(r.GS))
            push!(log_gamma_vdw,   r.GW == 0 ? NaN32 : Float32(r.GW))
            push!(alpha_vdw,       r.ALPHA == 0 ? NaN32 : Float32(r.ALPHA))
            push!(label_low,      llo)
            push!(label_up,       lup)
            push!(ref,            r.REF)
            push!(flags,          fl)
            push!(lande_low,      r.LANDE)
            push!(lande_up,       r.LANDEP)
            push!(iso_shift,      r.ISOSHIFT)
            push!(hyperfine_low,  hlo)
            push!(hyperfine_up,   hup)
            push!(nblo,           nlo)
            push!(nbup,           nup)
            push!(x1,             r.X1)
            push!(x2,             r.X2)
            push!(iso2,           r.ISO2)
            push!(other1,         r.OTHER1)
            push!(other2,         r.OTHER2)
            push!(raw,            String(rstrip(record)))

            nread += 1
            max_lines !== nothing && nread >= max_lines && break
        end
    end

    prov = Provenance(
        source = String(path),
        sha256 = "",
        code   = "Atlas.jl read_gfall",
        note   = "Kurucz gfall FORMAT 140 (rgfalllinesnew.for 135-136); " *
                 "wl_vac from wl_published via Kurucz VACAIR inverted above 200 nm",
    )

    return LineList(wl_vac, wl_published, wl_from_levels, loggf, species, isotope,
                    e_low, e_up, j_low, j_up,
                    log_gamma_rad, log_gamma_stark, log_gamma_vdw, alpha_vdw,
                    label_low, label_up, ref, flags,
                    lande_low, lande_up, iso_shift, hyperfine_low, hyperfine_up,
                    nblo, nbup, x1, x2, iso2, other1, other2, raw, prov)
end

"""
    write_gfall(io, ll)
    write_gfall(path, ll)

Write a [`LineList`](@ref) back out in gfall FORMAT 140, so that
`read_gfall ∘ write_gfall` is the identity on everything the format carries.

The fields written are the *published* ones: `wl_published`, not `wl_vac`, and
the NaN damping columns go back to the `0.00` that meant "absent".
`wl_vac`, `wl_from_levels` and the decoded `AUTO` bit are not written, because
the format does not carry them — they are derived at read time and derived again
on the next read.

Two places where writing the physics would give a *different file*, and the
file wins:

- the level pair is put back in the record's own order when
  `LINE_LEVELS_SWAPPED` is set (42 % of `gfall2023.dat`), together with its J,
  label and departure-index partners;
- `other1` and `other2` are written verbatim from the columns of the same name,
  not rebuilt from `hyperfine_low`/`hyperfine_up` and the `AUTO` flag. A blank
  `OTHER1` and an `OTHER1` of `'    0    0'` both decode to (0, 0), so
  reprinting from the integers would turn one into the other on 49 646 of the
  first 50 000 records. The hyperfine pair is therefore *not* un-swapped on
  write; it does not need to be, because the verbatim field already carries the
  record's own order.

Field widths are those of [`GFALL_COLUMNS`](@ref); `fmt_f` and `fmt_i` supply
Fortran's `Fw.d` and `Iw`, including its round-half-to-even and its asterisk
overflow. Records are written to column 160, matching `gfall2023.dat`, so the
absent `alpha` field (161-166) stays absent. `OTHER1` (125-134) is rebuilt from
the hyperfine pair as `2I5`, which is how the Fortran reads it back
(`rgfalllinesnew.for` line 157).
"""
function write_gfall(io::IO, ll::LineList)
    g(x) = isnan(x) ? 0.0 : Float64(x)
    for i in 1:length(ll)
        # A misaligned record cannot be rebuilt from its fields without
        # straightening it; emit what was read. See LINE_RECORD_SHIFTED.
        if ll.flags[i] & LINE_RECORD_SHIFTED != 0 && !isempty(ll.raw[i])
            println(io, ll.raw[i])
            continue
        end
        swapped = ll.flags[i] & LINE_LEVELS_SWAPPED != 0
        e1, e2 = swapped ? (ll.e_up[i], ll.e_low[i]) : (ll.e_low[i], ll.e_up[i])
        j1, j2 = swapped ? (ll.j_up[i], ll.j_low[i]) : (ll.j_low[i], ll.j_up[i])
        l1, l2 = swapped ? (ll.label_up[i], ll.label_low[i]) :
                           (ll.label_low[i], ll.label_up[i])
        n1, n2 = swapped ? (ll.nbup[i], ll.nblo[i]) : (ll.nblo[i], ll.nbup[i])
        print(io,
            fmt_f(ll.wl_published[i], 11, 4),
            fmt_f(ll.loggf[i],         7, 3),
            fmt_f(ll.species[i] / 100, 6, 2),
            fmt_f(e1,                 12, 3),
            fmt_f(j1,                  5, 1),
            " ",
            rpad(l1, 10),
            fmt_f(e2,                 12, 3),
            fmt_f(j2,                  5, 1),
            " ",
            rpad(l2, 10),
            fmt_f(g(ll.log_gamma_rad[i]),   6, 2),
            fmt_f(g(ll.log_gamma_stark[i]), 6, 2),
            fmt_f(g(ll.log_gamma_vdw[i]),   6, 2),
            rpad(ll.ref[i], 4),
            fmt_i(n1, 2),
            fmt_i(n2, 2),
            fmt_i(ll.isotope[i], 3),
            fmt_f(ll.x1[i], 6, 3),
            fmt_i(ll.iso2[i], 3),
            fmt_f(ll.x2[i], 6, 3),
            rpad(ll.other1[i], 10),         # OTHER1 (125-134), verbatim
            rpad(ll.other2[i], 10),         # OTHER2 (135-144), verbatim
            fmt_i(ll.lande_low[i], 5),
            fmt_i(ll.lande_up[i], 5))
        # ISOSHIFT (155-160) is the last field any gfall2023 record carries, and
        # 2 579 records in 200 000 simply stop before it. Fortran's blank padding
        # makes an absent field read as 0, so printing `     0` would round-trip
        # the *value* while lengthening the record. Emit it only when the source
        # had it, which `raw` records; for a LineList built in memory (`raw`
        # empty) always emit it, since there is no source length to respect.
        had_isoshift = isempty(ll.raw[i]) || length(ll.raw[i]) > 154
        had_isoshift && print(io, fmt_i(ll.iso_shift[i], 6))
        println(io)
    end
    return nothing
end

function write_gfall(path::AbstractString, ll::LineList)
    open(io -> write_gfall(io, ll), path, "w")
    return path
end

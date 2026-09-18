# Spectrum and the legacy SYNTHE `.flx.gz` reader/writer (spec 00 §B.4, T5).
#
# The format's oracle is the Fortran program that writes it:
# `upstream/castelli/source_codes/syntheg/fluxaverage1a_nmtoa.for`, the last
# stage of `~/calc_stars/pipeline/scripts/synthe_driver.bash`. Its WRITE
# statements are the whole specification, so they are quoted where they apply:
#
#     WRITE(2,3)TEFF,GLOG
#   3 FORMAT(5X,F7.0,9X,F8.5,5X)              ! header line 1
#     WRITE(2,334)TITLE
# 334 FORMAT(74A1/)                           ! header line 2, then a blank line 3
#     write(2,335)
# 335 format(4x,'Wavelength',10x,'Flux'/5x,'Angstrom',2x,'erg/sec/cm2/Angstrom')
#                                             ! header lines 4 and 5
#     WRITE(2,67)FLAMC(I),FLUXLAM
#  67 FORMAT(3X,F9.1,3X,1PE18.12)             ! one data line per point
#
# So: five header lines, then `λ(Å)  F(erg s⁻¹ cm⁻² Å⁻¹)`. The trailing `5X` of
# FORMAT 3 and the blank line of FORMAT 334 are why line 1 is 29 characters (the
# trailing blanks are not emitted) and line 3 is empty. Line 3 carries no
# information in any file the Fortran wrote; `write_flx` uses it for the
# wavelength-scale statement spec 04 §2.3 asks for when it is writing a *new*
# spectrum, and reproduces whatever it read when round-tripping.

using Printf: @sprintf

"""
    Spectrum

One emergent spectrum: the output of SYNTHE, or of a Julia synthesis.

Fields (spec 00 §B.4):

- `wavelength` : **nanometres** (see the unit decision in §B.4 and the note on
                 air below). The `.flx.gz` writer emits Ångström.
- `flux`       : erg s⁻¹ cm⁻² Å⁻¹, per Ångström of wavelength regardless of the
                 unit `wavelength` is stored in — that is the unit the file's
                 own header line 5 states and the quantity `fluxaverage1a`
                 computes (`FLUXLAM = 4ν/λ · H̄`).
- `continuum`  : same units, or `nothing`. The legacy `.flx.gz` carries only the
                 line flux — `fluxaverage1a` computes `AVERCONTIN` but never
                 writes it — so `read_flx` always leaves this `nothing`.
- `teff`       : K, header line 1.
- `logg`       : cgs, header line 1.
- `title`      : header line 2, trailing blanks stripped.
- `provenance` : where it came from (§B.4).

`wavelength` and `flux` have the same length; the constructor enforces it.

!!! note "Wavelength scale"
    Legacy `.flx.gz` files are on an **air** scale above 200 nm (spec 04 §2.3:
    production SYNTHE runs `synbeg` with `AIR`) and say so nowhere in the file.
    `read_flx` therefore stores the wavelengths numerically as read, converted
    from Å to nm only, and records the scale in `provenance.note`. See
    `read_flx` for the porch ruling behind that.
"""
struct Spectrum
    wavelength::Vector{Float64}
    flux::Vector{Float64}
    continuum::Union{Nothing,Vector{Float64}}
    teff::Float64
    logg::Float64
    title::String
    provenance::Provenance
end

"""
    Spectrum(wavelength, flux; continuum=nothing, teff=0.0, logg=0.0,
             title="", provenance=Provenance())

Keyword constructor. Errors when `flux` (or `continuum`) does not have the same
length as `wavelength`.
"""
function Spectrum(wavelength::AbstractVector{<:Real},
                  flux::AbstractVector{<:Real};
                  continuum::Union{Nothing,AbstractVector{<:Real}} = nothing,
                  teff::Real = 0.0,
                  logg::Real = 0.0,
                  title::AbstractString = "",
                  provenance::Provenance = Provenance())
    length(wavelength) == length(flux) ||
        throw(ArgumentError("wavelength has $(length(wavelength)) points but flux has $(length(flux))"))
    continuum === nothing || length(continuum) == length(wavelength) ||
        throw(ArgumentError("wavelength has $(length(wavelength)) points but continuum has $(length(continuum))"))
    Spectrum(collect(Float64, wavelength),
             collect(Float64, flux),
             continuum === nothing ? nothing : collect(Float64, continuum),
             Float64(teff), Float64(logg), String(title), provenance)
end

Base.length(s::Spectrum) = length(s.wavelength)

function Base.show(io::IO, s::Spectrum)
    n = length(s)
    if n == 0
        print(io, "Spectrum(empty)")
    else
        print(io, "Spectrum(", n, " points, ",
              @sprintf("%.1f", first(s.wavelength)), "-",
              @sprintf("%.1f", last(s.wavelength)), " nm, Teff ",
              @sprintf("%.0f", s.teff), ", logg ", @sprintf("%.5f", s.logg), ")")
    end
end

# ---------------------------------------------------------------------------
# Reading
# ---------------------------------------------------------------------------

"Number of header lines before the data, fixed by FORMATs 3, 334 and 335."
const FLX_NHEADER = 5

"""
Å per nm. The file is in Å; `Atlas.Data` is in nm (spec 00 §B.4), so the reader
divides by this and the writer multiplies by it.

It is a divisor rather than a factor of 0.1 on purpose. IEEE division by 10 is
correctly rounded, so `(a/10)*10 === a` for every whole Ångström the files carry;
multiplying by the nearest Float64 to 0.1 is not, and loses the round trip for
1,908 of the 10,001 whole Ångström values between 2000 and 12000 — 2904 Å among
them, which is real grid data. The sweep against `flux.py` caught it: the
wavelengths came back differing by ~2e-12 Å. Cheap to get right, invisible when
wrong, so: divide.
"""
const ANGSTROM_PER_NM = 10.0

"""
    read_flx(path) -> Spectrum

Read a legacy SYNTHE `.flx.gz` (or uncompressed `.flx`) emergent-flux file.

The format is written by `fluxaverage1a_nmtoa.for` (quoted at the top of this
file): five header lines, then one `F9.1` wavelength in Ångström and one
`1PE18.12` flux per line. Teff and log g come from header line 1, the title from
line 2.

Wavelengths are returned in **nanometres** (`Å/10`), flux in
erg s⁻¹ cm⁻² Å⁻¹ unchanged.

# [porch-open: air→vac conversion at read, pending T4a and spec 01's Observation object]

The legacy files are on an air scale above 200 nm and do not say so. The
air↔vacuum relation is T4a's to establish and is not available here, so this
reader performs **no** air→vacuum conversion: the numbers are exactly those on
disk, divided by ten, and `provenance.note` records the scale. When the
conversion exists, converting here would change what this function returns, so
it is a deliberate, recorded gap, not an oversight.

Two properties of real files that this reader must not "fix" (T2b note,
2026-09-17; confirmed here on all 4,388 grid files):

- **The range varies by model at both ends.** 2900–11509 Å (8,610 points) and
  3000–10999 Å (8,000 points) both occur. Nothing is hard-coded; the grid is
  taken from the file.
- **The last flux value is always exactly zero.** `fluxaverage1a` loops
  `I=1,NPTI` but stops advancing `K` at the last *completed* wavelength bin, so
  the final element of `AVERHSURF` is never assigned and prints as zero. It is
  an unfilled bin, not a measurement, and it is the established convention on
  disk. It is read and kept as it is.

Parsing follows `~/calc_stars/pipeline/lib/flux.py:read_flx`, which is the
acceptance oracle (spec 00 T5): skip five lines, then take every line with at
least two whitespace-separated fields whose first field parses as a float and is
strictly positive. A line that does not meet that test is skipped, not an error —
that is what the Python does, and matching it is the acceptance criterion.
"""
function read_flx(path::AbstractString)
    lines = _flx_readlines(path)
    length(lines) >= FLX_NHEADER ||
        throw(ArgumentError("$path has $(length(lines)) lines, fewer than the $FLX_NHEADER header lines"))

    teff, logg = _parse_flx_header1(lines[1], path)
    title = rstrip(lines[2])

    wl = Float64[]
    fx = Float64[]
    for i in (FLX_NHEADER + 1):length(lines)
        fields = split(lines[i])
        length(fields) >= 2 || continue
        w = tryparse(Float64, fields[1])
        w === nothing && continue
        w > 0 || continue
        f = tryparse(Float64, fields[2])
        f === nothing && continue
        push!(wl, w / ANGSTROM_PER_NM)
        push!(fx, f)
    end

    # `sha256` is left empty, as T2's `read_mod` leaves it: whether readers
    # checksum their source is a package-wide decision, not this reader's.
    prov = Provenance(source = String(path),
                      code   = "read_flx (Atlas.Data)",
                      note   = "wavelengths: air (legacy Kurucz convention), not converted")

    Spectrum(wl, fx; continuum = nothing, teff = teff, logg = logg,
             title = String(title), provenance = prov)
end

"Read a `.gz` or plain text file into a vector of lines, without the newlines."
function _flx_readlines(path::AbstractString)
    if endswith(path, ".gz")
        open(path) do io
            readlines(GzipDecompressorStream(io))
        end
    else
        readlines(path)
    end
end

"""
Parse header line 1, `FORMAT(5X,F7.0,9X,F8.5,5X)`.

Read by fields rather than by column, so that a file written by something other
than `fluxaverage1a` (a wider Teff field, a hand-edited header) still reads.
"""
function _parse_flx_header1(line::AbstractString, path::AbstractString)
    fields = split(line)
    length(fields) >= 2 ||
        throw(ArgumentError("$path: header line 1 is $(repr(line)), expected Teff and log g"))
    teff = tryparse(Float64, fields[1])
    logg = tryparse(Float64, fields[2])
    (teff === nothing || logg === nothing) &&
        throw(ArgumentError("$path: header line 1 is $(repr(line)), expected two numbers"))
    teff, logg
end

# ---------------------------------------------------------------------------
# Writing
# ---------------------------------------------------------------------------

"""
    write_flx(path, s::Spectrum; scale_note=nothing)
    write_flx(io, s::Spectrum; scale_note=nothing)

Write `s` in the legacy SYNTHE `.flx.gz` format, imitating the existing grids
(spec 04 §2.3): Ångström, 1 Å sampling, the trailing zero kept, the five header
lines of `fluxaverage1a_nmtoa.for` reproduced with its edit descriptors —
`5X,F7.0,9X,F8.5` for Teff and log g, `74A1` for the title, then the two fixed
column-heading lines, and `3X,F9.1,3X,1PE18.12` per point.

Writing to a path ending in `.gz` gzips; anything else is written as plain text.

`scale_note` goes on header line 3, which `fluxaverage1a` leaves blank (its
FORMAT 334 ends in `/`). Spec 04 §2.3 asks a *new* legacy-format file to state
`wavelengths: air (legacy Kurucz convention)` there. The default is `nothing`,
which writes the blank line the Fortran writes, so that `read_flx` → `write_flx`
reproduces a grid file byte for byte. Pass the string explicitly when emitting a
spectrum Atlas.jl computed.

Wavelengths are converted nm → Å on the way out (the inverse of `read_flx`);
no air/vacuum conversion is applied in either direction.
"""
function write_flx(path::AbstractString, s::Spectrum; scale_note = nothing)
    if endswith(path, ".gz")
        open(path, "w") do io
            stream = GzipCompressorStream(io)
            try
                _write_flx(stream, s, scale_note)
            finally
                close(stream)
            end
        end
    else
        open(path, "w") do io
            _write_flx(io, s, scale_note)
        end
    end
    path
end

write_flx(io::IO, s::Spectrum; scale_note = nothing) = _write_flx(io, s, scale_note)

"Title field width, `FORMAT(74A1)`."
const FLX_TITLE_WIDTH = 74

function _write_flx(io::IO, s::Spectrum, scale_note)
    # WRITE(2,3)TEFF,GLOG / 3 FORMAT(5X,F7.0,9X,F8.5,5X)
    # The trailing 5X emits nothing, so the line is 29 characters on disk.
    println(io, " "^5, fmt_f(s.teff, 7, 0), " "^9, fmt_f(s.logg, 8, 5))

    # WRITE(2,334)TITLE / 334 FORMAT(74A1/): 74 characters, then a blank line.
    println(io, rpad(_truncate(s.title, FLX_TITLE_WIDTH), FLX_TITLE_WIDTH))
    println(io, scale_note === nothing ? "" : String(scale_note))

    # 335 format(4x,'Wavelength',10x,'Flux'/5x,'Angstrom',2x,'erg/sec/cm2/Angstrom')
    println(io, "    Wavelength          Flux")
    println(io, "     Angstrom  erg/sec/cm2/Angstrom")

    # WRITE(2,67)FLAMC(I),FLUXLAM / 67 FORMAT(3X,F9.1,3X,1PE18.12)
    for i in eachindex(s.wavelength)
        println(io, " "^3, fmt_f(s.wavelength[i] * ANGSTROM_PER_NM, 9, 1),
                    " "^3, fmt_e(s.flux[i], 18, 12; scale = 1))
    end
    io
end

_truncate(str::AbstractString, w::Integer) = length(str) > w ? String(first(str, w)) : String(str)

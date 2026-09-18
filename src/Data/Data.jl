"""
    Atlas.Data

Types and file IO shared by every line of work: the in-memory representations
of an ATLAS model, an abundance card, a line list and a spectrum, plus the
readers and writers for the corresponding Fortran file formats.

Specified in spec 00 (`00_contract_and_protocol.md`), Part B.

Status: `Provenance` and the `Mode` dispatch types (T1); `Atmosphere` with
`read_mod`/`write_mod`, and the `Abundances` struct with the card block an
ATLAS12 model header carries (T2). The astronomer-facing `Abundances` API —
constructors, `logeps`, `feh`, `xfe`, `mass_fractions`, `vary`, and the
standalone `read_kurucz_card`/`write_kurucz_card` — is T3; `Spectrum` with
`read_flx`/`write_flx` for the legacy SYNTHE `.flx.gz` format (T5). `LineList`
is T4.
"""
module Data

export Provenance
export Mode, Fidelity, Default
export Abundances, Atmosphere, Spectrum
export read_mod, write_mod
export read_flx, write_flx
export LineList, read_gfall, write_gfall, parse_gfall_line
export columns_present, species_code, GFALL_COLUMNS, LINELIST_COLUMNS
export air_to_vacuum, vacuum_to_air, refractive_index_air, gfall_wl_vacuum
export abundance_consistency

using Dates: today
using CodecZlib: GzipDecompressorStream, GzipCompressorStream

include("provenance.jl")
include("mode.jl")
include("fortran_format.jl")
include("abundances.jl")
include("atmosphere.jl")
include("spectrum.jl")
include("airvac.jl")
include("linelist.jl")

end # module Data

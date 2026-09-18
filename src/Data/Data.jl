"""
    Atlas.Data

Types and file IO shared by every line of work: the in-memory representations
of an ATLAS model, an abundance card, a line list and a spectrum, plus the
readers and writers for the corresponding Fortran file formats.

Specified in spec 00 (`00_contract_and_protocol.md`), Part B.

Status: `Provenance` and the `Mode` dispatch types (T1); `Atmosphere` with
`read_mod`/`write_mod`, and the `Abundances` struct with the card block an
ATLAS12 model header carries (T2); the astronomer-facing `Abundances` API —
the keyword constructor, `logeps`/`feh`/`xfe`/`xh`, `mass_fractions`,
`sum_fractions`, `vary`, `describe`, the standalone
`read_kurucz_card`/`write_kurucz_card` pair and the TOML recipe format of spec
04 §4 (T3); `Spectrum` with `read_flx`/`write_flx` for the legacy SYNTHE
`.flx.gz` format (T5); `LineList` with `read_gfall`/`write_gfall` and the
air/vacuum conversion (T4a).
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
# T3: the human interface to Abundances (spec 00 §B.5, spec 04 §4)
export SolarTable, solar_table, solar_citation
export SOLAR_ASPLUND2009, SOLAR_GREVESSE_SAUVAL1998, SOLAR_TABLES, ATOMIC_WEIGHT
export atomic_number, element_symbol
export logeps, feh, xfe, xh, number_fraction, mass_fractions, sum_fractions
export vary, describe
export read_kurucz_card, write_kurucz_card, kurucz_card_scale
export CARD_SUM_WARN_TOL, CARD_SUM_ERROR_TOL
export read_recipe, parse_recipe, write_recipe

using Dates: today
using CodecZlib: GzipDecompressorStream, GzipCompressorStream

include("provenance.jl")
include("mode.jl")
include("fortran_format.jl")
include("abundances.jl")
include("solar_tables.jl")
include("abundance_api.jl")
include("abundance_recipe.jl")
include("atmosphere.jl")
include("spectrum.jl")
include("airvac.jl")
include("linelist.jl")

end # module Data

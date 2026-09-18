"""
    Atlas

A Julia port of Robert Kurucz's ATLAS12 and SYNTHE, built against the Fortran
that runs on pleiad as its oracle (spec 00, `00_contract_and_protocol.md`).

Submodules:

- [`Atlas.Data`](@ref)    — shared types and file IO (spec 00 Part B)
- [`Atlas.Physics`](@ref) — physics shared by both codes
- [`Atlas.Synthe`](@ref)  — SYNTHE-specific routines
- [`Atlas.Atlas12`](@ref) — ATLAS12-specific routines

Every physics routine that could reasonably be done better than Kurucz did it
takes a mode argument: `Fidelity()` is judged only against Fortran reference
CSVs in `test/reference/`, `Default()` only against exact physics or published
benchmarks. See §B.3.
"""
module Atlas

include("Data/Data.jl")
include("Physics/Physics.jl")
include("Synthe/Synthe.jl")
include("Atlas12/Atlas12.jl")

using .Data: Provenance, Mode, Fidelity, Default,
             Abundances, Atmosphere, Spectrum,
             read_mod, write_mod, read_flx, write_flx,
             abundance_consistency,
             LineList, read_gfall, write_gfall, parse_gfall_line,
             columns_present, species_code,
             air_to_vacuum, vacuum_to_air, refractive_index_air, gfall_wl_vacuum,
             SolarTable, solar_table, solar_citation,
             SOLAR_ASPLUND2009, SOLAR_GREVESSE_SAUVAL1998, SOLAR_TABLES, ATOMIC_WEIGHT,
             atomic_number, element_symbol,
             logeps, feh, xfe, xh, number_fraction, mass_fractions, sum_fractions,
             vary, describe,
             read_kurucz_card, write_kurucz_card, kurucz_card_scale,
             CARD_SUM_WARN_TOL, CARD_SUM_ERROR_TOL,
             read_recipe, parse_recipe, write_recipe
export Provenance, Mode, Fidelity, Default
export Abundances, Atmosphere, Spectrum
export read_mod, write_mod, read_flx, write_flx
export abundance_consistency
export LineList, read_gfall, write_gfall, parse_gfall_line
export columns_present, species_code
export air_to_vacuum, vacuum_to_air, refractive_index_air, gfall_wl_vacuum
export SolarTable, solar_table, solar_citation
export SOLAR_ASPLUND2009, SOLAR_GREVESSE_SAUVAL1998, SOLAR_TABLES, ATOMIC_WEIGHT
export atomic_number, element_symbol
export logeps, feh, xfe, xh, number_fraction, mass_fractions, sum_fractions
export vary, describe
export read_kurucz_card, write_kurucz_card, kurucz_card_scale
export CARD_SUM_WARN_TOL, CARD_SUM_ERROR_TOL
export read_recipe, parse_recipe, write_recipe

end # module Atlas

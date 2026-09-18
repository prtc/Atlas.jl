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
             abundance_consistency
export Provenance, Mode, Fidelity, Default
export Abundances, Atmosphere, Spectrum
export read_mod, write_mod, read_flx, write_flx
export abundance_consistency

end # module Atlas

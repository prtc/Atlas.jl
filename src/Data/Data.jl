"""
    Atlas.Data

Types and file IO shared by every line of work: the in-memory representations
of an ATLAS model, an abundance card, a line list and a spectrum, plus the
readers and writers for the corresponding Fortran file formats.

Specified in spec 00 (`00_contract_and_protocol.md`), Part B.

Status: skeleton. Only `Provenance` and the `Mode` dispatch types exist so far;
`Abundances`, `Atmosphere`, `LineList` and `Spectrum` land with tasks T2–T5.
"""
module Data

export Provenance
export Mode, Fidelity, Default

using Dates: today

include("provenance.jl")
include("mode.jl")

end # module Data

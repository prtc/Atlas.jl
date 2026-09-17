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
standalone `read_kurucz_card`/`write_kurucz_card` — is T3. `LineList` is T4 and
`Spectrum` is T5.
"""
module Data

export Provenance
export Mode, Fidelity, Default
export Abundances, Atmosphere
export read_mod, write_mod
export abundance_consistency

using Dates: today

include("provenance.jl")
include("mode.jl")
include("fortran_format.jl")
include("abundances.jl")
include("atmosphere.jl")

end # module Data

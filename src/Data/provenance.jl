"""
    Provenance(source, sha256, created, code, note)

Where a piece of data came from. Every type in `Atlas.Data` carries one, so that
a number in memory can always be traced back to the file or the run that made it.

Fields (spec 00 §B.4):

- `source`  : file path it was read from, or `"computed"`.
- `sha256`  : SHA-256 of the source file; `""` when computed.
- `created` : ISO date, e.g. `"2026-09-17"`.
- `code`    : what produced it, e.g. `"Atlas.jl <git sha>"`,
              `"ATLAS12 pleiad gfortran 7.x"`.
- `note`    : free text.
"""
struct Provenance
    source::String
    sha256::String
    created::String
    code::String
    note::String
end

"""
    Provenance(; source="computed", sha256="", created=..., code="Atlas.jl", note="")

Keyword constructor. `created` defaults to today's date in ISO form.
"""
function Provenance(; source::AbstractString = "computed",
                      sha256::AbstractString = "",
                      created::AbstractString = string(today()),
                      code::AbstractString = "Atlas.jl",
                      note::AbstractString = "")
    Provenance(String(source), String(sha256), String(created), String(code), String(note))
end

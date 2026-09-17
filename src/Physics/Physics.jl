"""
    Atlas.Physics

Physics shared by ATLAS12 and SYNTHE: `pops`, `pfsaha`, `kapp` and the continuum
opacity routines, `josh`, `voigt`, `tabvoigt`, `map1`, `integ`.

Kurucz keeps two copies of these (inside `atlas12.for` and inside `atlas7v.for`)
and they have drifted; `Atlas.Physics` holds one Julia version per routine, and
where the two Fortran copies differ the difference becomes a documented mode
(spec 00 §B.3) with a reference CSV for each.

Status: empty. First routine is `voigt` (task T6).
"""
module Physics

using ..Data: Mode, Fidelity, Default, Provenance

end # module Physics

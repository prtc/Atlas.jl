"""
    Mode

Abstract supertype for the two ways a physics routine can be evaluated
(spec 00 §B.3). Dispatch, never an `if` inside the physics.
"""
abstract type Mode end

"""
    Fidelity <: Mode

As close to the original Fortran as we can get: the routine is ported literally,
quirks included. Judged *only* against a Fortran-generated reference CSV in
`test/reference/`, never against `Default`.
"""
struct Fidelity <: Mode end

"""
    Default <: Mode

Our best understanding of the physics today. Judged against exact physics,
published benchmark values, or Korg — never against `Fidelity`.

`Default` is the default: a function `f(x, ::Mode)` also gets `f(x) = f(x, Default())`.
"""
struct Default <: Mode end

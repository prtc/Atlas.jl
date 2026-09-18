# Air <-> vacuum wavelength conversion, Kurucz's relation.
#
# Port of FUNCTION VACAIR, upstream/castelli/source_codes/syntheg/rpredict.for
# lines 458-465. The identical function, character for character in its
# executable statements, also appears in syntheg/rh2ofast.for 196-203,
# synthe/rh2ofast.for 182-189 and synthe/rschwenk.for 214-221. It is the ONLY
# air/vacuum relation in the Castelli SYNTHE sources (verified 2026-09-18 by
# grepping the whole of upstream/castelli/source_codes/ and ~/calc_stars/synthe/src/).
#
# Direction: Kurucz only ever goes vacuum -> air. He has no closed-form
# air -> vacuum routine; `rh2ofast`/`rschwenk` even precompute the shift on a
# 0.1 nm grid (SUBROUTINE TABVACAIR) rather than inverting. `air_to_vacuum`
# below is therefore the *numerical* inverse, which is what spec 04 2.3 asks
# for: "the exact inverse of the formula Kurucz used to make the lists air",
# so that vac -> air -> vac round-trips to the last printed digit.

"""
    N_AIR_KURUCZ_COEFFS

The three coefficients of Kurucz's refractive index of air, exactly as the
Fortran literals read (`rpredict.for` 463-464):

    n(s) = 1.0000834213 + 2406030/(1.30e10 - s^2) + 15997/(3.89e9 - s^2)

with `s = 1e7/λ_vac` the vacuum wavenumber in cm⁻¹ and λ in nm.

This is the two-term Sellmeier dispersion formula for standard air of
**Edlén (1966), Metrologia 2, 71**, eq. (3) — Edlén writes

    (n − 1)·1e8 = 8342.13 + 2406030/(130 − σ²) + 15997/(38.9 − σ²)

with σ in µm⁻¹. Kurucz's form is that identity with σ [µm⁻¹] replaced by
s [cm⁻¹] = 1e4·σ, which scales the two poles by 1e8 (130 → 1.30e10,
38.9 → 3.89e9) and leaves the numerators alone, and with the constant written
as 1 + 8342.13e-8 = 1.0000834213. The commented-out line just below it in
`rschwenk.for` (line 220), `1.000064328 + 2949810/(1.46e10 − s²) +
25540/(4.1e9 − s²)`, is the superseded **Edlén (1953)** constant set, kept as a
comment; the deep dive `docs/archaeology/DEEP_DIVES/12_SYNTHE_LINE_READERS.md`
line 577 calls the live formula "Edlén (1953)" and is wrong on that point —
1953 is the commented one.

Standard air here means dry air at 15 °C and 101 325 Pa with 0.03 % CO₂, and
the relation is quoted for 200–2000 nm; Kurucz applies it outside that range
without comment and so do we (see `vacuum_to_air`).
"""
const N_AIR_KURUCZ_COEFFS = (1.0000834213, 2406030.0, 1.30e10, 15997.0, 3.89e9)

"""
    refractive_index_air(λ_vac_nm) -> Float64

Kurucz's refractive index of standard air at vacuum wavelength `λ_vac_nm`
(**nanometres**, vacuum). Dimensionless.

Port of the denominator of FUNCTION VACAIR, `rpredict.for` 463-464; see
[`N_AIR_KURUCZ_COEFFS`](@ref) for the citation (Edlén 1966).

The two poles sit at s² = 1.30e10 and s² = 3.89e9, i.e. λ_vac = 87.706 nm and
160.343 nm. Below ~200 nm the formula is outside its stated range and between
the poles it is not even monotone; Kurucz never evaluates it there in practice
because every reader that calls it is working above 200 nm. Nothing is guarded
here — this is the Fidelity port and it reproduces the Fortran's arithmetic,
including where that arithmetic is meaningless.
"""
function refractive_index_air(λ_vac_nm::Real)
    s = 1.0e7 / λ_vac_nm                     # WAVEN, cm^-1
    a, b1, p1, b2, p2 = N_AIR_KURUCZ_COEFFS
    return a + b1 / (p1 - s^2) + b2 / (p2 - s^2)
end

"""
    vacuum_to_air(λ_vac_nm) -> Float64

Vacuum → air wavelength, both in **nanometres**.

Port of FUNCTION VACAIR, `upstream/castelli/source_codes/syntheg/rpredict.for`
458-465: `VACAIR = W / n(1e7/W)`. Reference CSV
`test/reference/vacair_synthe.csv` (41 wavelengths, 100 nm to 10 µm, ES24.16).

This is a straight division, exactly as the Fortran writes it, so the Julia
matches to round-off. No 200 nm cut is applied here: the *callers* decide where
the conversion applies (Kurucz's gfall convention is air at and above 200 nm),
and that rule lives in [`gfall_wl_vacuum`](@ref), not in this function.
"""
vacuum_to_air(λ_vac_nm::Real) = λ_vac_nm / refractive_index_air(λ_vac_nm)

"""
    air_to_vacuum(λ_air_nm; maxiter=50, rtol=0) -> Float64

Air → vacuum wavelength, both in **nanometres**. The numerical inverse of
[`vacuum_to_air`](@ref), iterated to the last bit of a `Float64`.

There is no Kurucz routine for this direction (see the file header): he
converts vacuum → air only. Spec 04 2.3 requires that `vac → air → vac` return
the original to the last printed digit, so the inverse must be exact rather
than the usual one-shot approximation `λ_vac ≈ λ_air · n(λ_air)`, which is off
by ~1e-8 nm in the optical — small, but it would make the round trip lossy and
put a floor under any later comparison.

Fixed-point iteration `λ_vac ← λ_air · n(λ_vac)` starting from
`λ_vac₀ = λ_air · n(λ_air)`. `n` varies so slowly with λ that the map is a
strong contraction (|dn/dλ| ~ 1e-9 nm⁻¹ in the optical): it reaches the
floating-point fixed point in 2-3 iterations. Converged when the update stops
changing the `Float64`, or at `maxiter`; `rtol > 0` stops earlier at that
relative tolerance.
"""
function air_to_vacuum(λ_air_nm::Real; maxiter::Integer = 50, rtol::Real = 0)
    λ = float(λ_air_nm)
    v = λ * refractive_index_air(λ)          # first guess: n evaluated at air λ
    for _ in 1:maxiter
        vnew = λ * refractive_index_air(v)
        if vnew == v || (rtol > 0 && abs(vnew - v) <= rtol * abs(v))
            return vnew
        end
        v = vnew
    end
    return v
end

"""
    gfall_wl_vacuum(λ_published_nm) -> Float64

The wavelength scale rule of Kurucz's gfall lists, applied: the published
wavelength is **vacuum below 200 nm and air at 200 nm and above**
(`rgfalllinesnew.for` line 16, `C     WL IS THE AIR WAVELENGTH IF WL .GT. 200 NM`),
so returns `λ_published_nm` unchanged below 200 nm and
[`air_to_vacuum`](@ref) of it at and above.

Note what this is *not*: SYNTHE's own reader does no such conversion.
`rgfalllinesnew.for` line 163 sets `WLVAC = ABS(WL) + DWL` — it takes the
published number verbatim, air scale and all, and names the variable WLVAC
anyway. Its `IFVAC=1` branch (line 165) does not convert either; it *recomputes*
λ from the level energies, `1e7/|E_up − E_low|`, and `synbeg.for` line 78 warns
that mode "does not work properly for all lines". Production SYNTHE on pleiad
runs `AIR` (`IFVAC=0`), so the Fortran works on the published air scale
throughout and this function has no Fortran counterpart to be checked against.

It exists because spec 00 B.4 ("Vacuum everywhere") and spec 04 2.3 decided
that `Atlas.Data` is vacuum, converted once at read time. The boundary is
tested as a boundary: 199.9999 nm is left alone, 200.0 nm is converted.
"""
function gfall_wl_vacuum(λ_published_nm::Real)
    λ = float(λ_published_nm)
    return λ < 200.0 ? λ : air_to_vacuum(λ)
end

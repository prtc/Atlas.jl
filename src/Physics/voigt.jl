# Kurucz's fast Voigt function and the two routines that build its tables.
#
# Port of FUNCTION VOIGT (atlas12.for 15994-16026), SUBROUTINE TABVOIGT
# (atlas12.for 15007-15037) and FUNCTION MAP4 (atlas12.for 14953-15006).
#
# Fidelity note that governs the whole file: the Fortran COMMON block
#
#     COMMON /H1TAB/H0TAB(2001),H1TAB(2001),H2TAB(2001)
#
# is implicitly typed, so all three tables are REAL*4, and MAP4's internal
# arithmetic (its A, B, C, D, CFOR, CBAC, ... are all implicitly typed too) is
# REAL*4 as well. `tabvoigt` below reproduces that by computing in Float32.
# VOIGT itself returns REAL*4, but its own arithmetic is done here in Float64
# from Float32 table values, which is what a Float64 Julia caller wants and is
# well inside the 1e-5 acceptance (see test/unit/test_voigt.jl).

"""
    map4(xold, fold, xnew) -> Vector

Port of `FUNCTION MAP4`, atlas12.for 14953-15006.

Kurucz's parabolic interpolation: for each new abscissa it fits a quadratic
`A + (B + C*x)*x` through three old points and evaluates it. Two quadratics are
available at an interior interval — the "backward" one through
`(L-2, L-1, L)` and the "forward" one through `(L-1, L, L+1)` — and they are
blended with the weight

    WT = |CFOR| / (|CFOR| + |CBAC|)        (0 if CFOR == 0)

so the fit leans on whichever parabola has the smaller curvature. At the first
and last intervals (Fortran label 30 and label 22) it degenerates: label 30
falls back to a straight line through the two bracketing points, label 22 keeps
the backward quadratic. The `LL` bookkeeping means the coefficients are recomputed
only when the bracketing interval changes; that is a speed device, not physics,
and is reproduced here only because it changes *which* branch is taken.

Arithmetic is done in the element type of the inputs. `tabvoigt` calls it with
Float32 inputs, matching the Fortran's implicit REAL*4 typing; that choice is
what makes the reference CSV reproducible.

`xold` must be sorted ascending. The Fortran's return value (`MAP4=LL-1`) is
commented out in the vendor source, so this returns the interpolated vector.
"""
function map4(xold::AbstractVector{T}, fold::AbstractVector{T},
              xnew::AbstractVector{T}) where {T<:AbstractFloat}
    nold = length(xold)
    length(fold) == nold || throw(ArgumentError("xold and fold must have equal length"))
    nnew = length(xnew)
    fnew = Vector{T}(undef, nnew)

    # Fortran scalars, kept across iterations of the K loop exactly as the
    # COMMON-less local storage of MAP4 does (they persist because Fortran
    # locals in this routine are effectively SAVEd within one call).
    a = b = c = zero(T)
    afor = bfor = cfor = zero(T)
    abac = bbac = cbac = zero(T)

    l = 2
    ll = 0

    @inbounds for k in 1:nnew
        # Label 10: advance L until XNEW(K) < XOLD(L), or L runs off the end.
        ran_off = false
        while true
            if xnew[k] < xold[l]
                break
            end
            l += 1
            if l > nold
                ran_off = true
                break
            end
        end

        if ran_off
            # Label 30, entered from the top of the loop.
            if l != ll
                l = min(nold, l)
                c = zero(T)
                b = (fold[l] - fold[l-1]) / (xold[l] - xold[l-1])
                a = fold[l] - xold[l] * b
                ll = l
            end
        else
            # Label 20.
            if l != ll
                if l == 2
                    # Label 30, the leading-edge linear fallback.
                    l = min(nold, l)
                    c = zero(T)
                    b = (fold[l] - fold[l-1]) / (xold[l] - xold[l-1])
                    a = fold[l] - xold[l] * b
                    ll = l
                else
                    l1 = l - 1
                    # Fortran: IF(L.GT.LL+1.OR.L.EQ.3)GO TO 21
                    # i.e. recompute the backward parabola unless we can inherit
                    # the previous step's forward parabola (L == LL+1 and L > 3).
                    recompute_back = (l > ll + 1) || (l == 3)
                    if recompute_back
                        # Label 21.
                        l2 = l - 2
                        d = (fold[l1] - fold[l2]) / (xold[l1] - xold[l2])
                        cbac = fold[l] / ((xold[l] - xold[l1]) * (xold[l] - xold[l2])) +
                               (fold[l2] / (xold[l] - xold[l2]) -
                                fold[l1] / (xold[l] - xold[l1])) /
                               (xold[l1] - xold[l2])
                        bbac = d - (xold[l1] + xold[l2]) * cbac
                        abac = fold[l2] - xold[l2] * d + xold[l1] * xold[l2] * cbac
                    else
                        # Inherit the forward parabola of the previous interval.
                        cbac = cfor
                        bbac = bfor
                        abac = afor
                    end

                    if l >= nold
                        # Label 22: no forward parabola exists past the last point.
                        c = cbac
                        b = bbac
                        a = abac
                        ll = l
                    else
                        # Label 25: build the forward parabola and blend.
                        d = (fold[l] - fold[l1]) / (xold[l] - xold[l1])
                        cfor = fold[l+1] / ((xold[l+1] - xold[l]) * (xold[l+1] - xold[l1])) +
                               (fold[l1] / (xold[l+1] - xold[l1]) -
                                fold[l] / (xold[l+1] - xold[l])) /
                               (xold[l] - xold[l1])
                        bfor = d - (xold[l] + xold[l1]) * cfor
                        afor = fold[l1] - xold[l1] * d + xold[l] * xold[l1] * cfor
                        wt = zero(T)
                        if abs(cfor) != zero(T)
                            wt = abs(cfor) / (abs(cfor) + abs(cbac))
                        end
                        a = afor + wt * (abac - afor)
                        b = bfor + wt * (bbac - bfor)
                        c = cfor + wt * (cbac - cfor)
                        ll = l
                    end
                end
            end
        end

        # Label 50.
        fnew[k] = a + (b + c * xnew[k]) * xnew[k]
    end

    return fnew
end

# TABVI/TABH1, the DATA statements of SUBROUTINE TABVOIGT, atlas12.for
# 15009-15024. TABH1 is H1(v), the first-order (linear-in-a) term of the Voigt
# expansion, tabulated by Harris (1948); TABVI is its abscissa in Doppler
# widths. Transcribed verbatim, including the varying number of digits Kurucz
# wrote (that is the table's own precision, and it is REAL*4 in Fortran).
const TABVI = Float32[
    0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9,
    1.0, 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.8, 1.9,
    2.0, 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 2.7, 2.8, 2.9,
    3.0, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8, 3.9,
    4.0, 4.2, 4.4, 4.6, 4.8, 5.0, 5.2, 5.4, 5.6, 5.8,
    6.0, 6.2, 6.4, 6.6, 6.8, 7.0, 7.2, 7.4, 7.6, 7.8,
    8.0, 8.2, 8.4, 8.6, 8.8, 9.0, 9.2, 9.4, 9.6, 9.8,
    10.0, 10.2, 10.4, 10.6, 10.8, 11.0, 11.2, 11.4, 11.6, 11.8,
    12.0,
]

const TABH1 = Float32[
    -1.12838, -1.10596, -1.04048, -0.93703, -0.80346, -0.64945,
    -0.48552, -0.32192, -0.16772, -0.03012, 0.08594, 0.17789,
    0.24537, 0.28981, 0.31394, 0.32130, 0.31573, 0.30094,
    0.28027, 0.25648, 0.231726, 0.207528, 0.184882, 0.164341,
    0.146128, 0.130236, 0.116515, 0.104739, 0.094653, 0.086005,
    0.078565, 0.072129, 0.066526, 0.061615, 0.057281, 0.053430,
    0.049988, 0.046894, 0.044098, 0.041561, 0.039250, 0.035195,
    0.031762, 0.028824, 0.026288, 0.024081, 0.022146, 0.020441,
    0.018929, 0.017582, 0.016375, 0.015291, 0.014312, 0.013426,
    0.012620, 0.0118860, 0.0112145, 0.0105990, 0.0100332, 0.0095119,
    0.0090306, 0.0085852, 0.0081722, 0.0077885, 0.0074314, 0.0070985,
    0.0067875, 0.0064967, 0.0062243, 0.0059688, 0.0057287, 0.0055030,
    0.0052903, 0.0050898, 0.0049006, 0.0047217, 0.0045526, 0.0043924,
    0.0042405, 0.0040964, 0.0039595,
]

"""
    tabvoigt(vsteps, n) -> (h0tab, h1tab, h2tab)

Port of `SUBROUTINE TABVOIGT`, atlas12.for 15007-15037.

Builds the three REAL*4 tables that `voigt(v, a, ::Fidelity)` reads, on the
uniform grid `v_i = (i-1)/vsteps`, `i = 1…n`:

- `h1tab` — Harris's H1(v), the term linear in `a`, obtained by interpolating
  the 81-point `TABH1` table onto the fine grid with [`map4`]. The Fortran
  abuses `H0TAB` as scratch for the abscissa during this call (15027-15030),
  which is why H0TAB is filled twice.
- `h0tab` = `exp(-v²)` — the Doppler profile, H0(v). This is the normalization:
  `H(v, 0) = exp(-v²)`, *not* `1/(√π) exp(-v²)`.
- `h2tab` = `H0*(1 - 2v²)` — Harris's H2(v), the term quadratic in `a`.

The whole computation is in Float32, matching the Fortran's implicit REAL*4
COMMON block and MAP4 locals. Doing it in Float64 changes `h1tab` at the fifth
digit in the wings and would break the 1e-5 match against
`test/reference/voigt_atlas12.csv`.

Kurucz's own comment on accuracy (15025-15026):
`100 STEPS PER DOPPLER WIDTH GIVES 2 PER CENT ACCURACY`.
ATLAS12 calls `TABVOIGT(200., 2001)`, i.e. 200 steps per Doppler width out to
`v = 10`, which is what the reference CSV and [`VOIGT_TABLES`] use.
"""
function tabvoigt(vsteps::Real, n::Integer)
    vs = Float32(vsteps)
    # DO 1: H0TAB is scratch for the abscissa of the MAP4 call.
    vgrid = Float32[Float32(i - 1) / vs for i in 1:n]
    h1tab = map4(TABVI, TABH1, vgrid)
    h0tab = Vector{Float32}(undef, n)
    h2tab = Vector{Float32}(undef, n)
    # DO 2.
    @inbounds for i in 1:n
        vv = (Float32(i - 1) / vs)^2
        h0 = exp(-vv)
        h0tab[i] = h0
        h2tab[i] = h0 - (vv + vv) * h0
    end
    return h0tab, h1tab, h2tab
end

"""
    VOIGT_TABLES

The tables ATLAS12 itself uses: `tabvoigt(200.0, 2001)`, i.e. `H0`, `H1`, `H2`
on `v = 0, 0.005, …, 10.0`. Built once at load time, as the Fortran builds its
COMMON block once at the top of a run. A `NamedTuple` of three `Vector{Float32}`.
"""
const VOIGT_TABLES = let (h0, h1, h2) = tabvoigt(200.0, 2001)
    (h0 = h0, h1 = h1, h2 = h2)
end

"""
    voigt(v, a, ::Fidelity) -> Float64

Port of `FUNCTION VOIGT`, atlas12.for 15994-16026 ("FAST VOIGT"), with
[`tabvoigt`] (atlas12.for 15007) and [`map4`] (atlas12.for 14953) as its
helpers. Tables are `VOIGT_TABLES`, i.e. `TABVOIGT(200., 2001)`, the call
ATLAS12 makes.

Normalization is Kurucz's: `H(v, 0) = exp(-v²)`, peak 1 at `v = 0`, *not* the
area-normalized `1/(a√π)·…` form. Both arguments are dimensionless: `v` in
Doppler widths, `a` the damping parameter. `v` is expected `≥ 0`
(`FUNCTION VOIGT` is called with `|v|` throughout ATLAS12 and SYNTHE); the
profile is even in `v`, and this method takes `abs(v)` so a negative argument is
not silently indexed out of the table — see the fidelity note below.

The table index is Kurucz's, verbatim (15997):

    IV = V*200. + 1.5

Fortran integer assignment truncates toward zero, so for `v ≥ 0` this is
round-to-nearest on the 1/200 grid, one-based. There is no interpolation between
table entries; the 1.5 offset *is* the accuracy statement, and it is the single
largest source of Fidelity-vs-Default disagreement (see the note in
`workbench-notes/2026-09-17_t6-voigt.md`).

Four regimes, in the order the Fortran tests them:

| Fortran lines | condition | what it computes |
|---|---|---|
| 16008-16021 (labels 2..) | `a ≥ 0.2` and (`a > 1.4` or `a + v > 3.2`) | asymptotic Lorentz-like expansion in `1/(a²+v²)` |
| 15998-16007 | `a ≥ 0.2`, `a ≤ 1.4`, `a + v ≤ 3.2` | 5-term Harris series in `a` (H0..H4) with a quartic correction factor |
| 16022-16023 (label 11) | `a < 0.2`, `v ≤ 10` | 3-term Harris series `H0 + a·H1 + a²·H2` |
| 16024-16025 (label 12) | `a < 0.2`, `v > 10` | pure Lorentz wing `0.5642·a/v²` |

Regime notes:

- **Harris series, `a < 0.2`** (label 11). Straight table lookup of the three
  tabulated terms. Beyond `v = 10` the tables run out (index 2001), which is
  exactly why label 12 exists.
- **Harris series, `0.2 ≤ a ≤ 1.4` near the core** (15998-16007). Kurucz builds
  H1..H4 from H0, H1, H2 by recurrence (`1.12838 = 2/√π`, `0.37613 = 1/(2√π)`,
  `0.66667 = 2/3`), evaluates the quintic in `a` by Horner, then multiplies by
  `(((-0.122727278a + 0.532770573)a - 0.96284325)a + 0.979895032)`. That last
  factor is an empirical fit that patches up the truncated series; it is not in
  Harris. Note it is *not* 1 at `a = 0` (it is 0.9799), so this regime does not
  join continuously onto label 11 at `a = 0.2`.
- **Asymptotic wing** (label 2). `U = (a²+v²)·1.4142`, leading term
  `0.79788·a/U` (`0.79788 = √(2/π)`; combined with the √2 in U this is the
  Lorentz `a/(π(a²+v²))` in Kurucz's normalization, times √π). For `a > 100` the
  correction is skipped entirely (16014) and the leading term is returned.
- **Lorentz wing** (label 12). `0.5642 = 1/√π`.

Kurucz's own accuracy claim for this function is about 2 per cent
(atlas12.for 15025-15026, the TABVOIGT comment). Use `Default()` when you want
the real Voigt function; use `Fidelity()` when you want the number ATLAS12 used.

# Fidelity-unclear
- `# [fidelity-unclear]` The Fortran does not guard `IV`. With `v < 0` it indexes
  below 1, and with `v > 10` in the `a ≥ 0.2` regimes it indexes past 2001 —
  both out of bounds, reading adjacent COMMON storage. In practice callers pass
  `0 ≤ v`, and `a ≥ 0.2` with `v > 10` always satisfies `a + v > 3.2` so it goes
  to label 2 which never touches the tables. This port takes `abs(v)` and
  asserts the index is in range rather than reproducing an out-of-bounds read.

See `test/unit/test_voigt.jl`; validated against
`test/reference/voigt_atlas12.csv` (Fortran driver
`test/fortran_drivers/atlas12_voigt/`).
"""
function voigt(v::Real, a::Real, ::Fidelity)
    vf = abs(Float64(v))
    af = Float64(a)
    h0tab = VOIGT_TABLES.h0
    h1tab = VOIGT_TABLES.h1
    h2tab = VOIGT_TABLES.h2

    # 15997: IV=V*200.+1.5 -- Fortran truncation toward zero on a positive value
    # is round-to-nearest on the 1/200 grid.
    iv = trunc(Int, vf * 200.0 + 1.5)

    if af < 0.2
        # 16022: label 10.
        if vf > 10.0
            # 16024-16025: label 12, pure Lorentz wing.
            return 0.5642 * af / vf^2
        end
        # 16023: label 11.
        @boundscheck checkbounds(h0tab, iv)
        @inbounds return (h2tab[iv] * af + h1tab[iv]) * af + h0tab[iv]
    end

    if af > 1.4 || af + vf > 3.2
        # 16008-16021: label 2, the asymptotic expansion.
        aa = af * af
        vv = vf * vf
        u = (aa + vv) * 1.4142
        lead = af * 0.79788 / u
        if af > 100.0
            # 16014: correction skipped for very large a.
            return lead
        end
        aau = aa / u
        vvu = vv / u
        uu = u * u
        return ((((aau - 10.0 * vvu) * aau * 3.0 + 15.0 * vvu * vvu) +
                 3.0 * vv - aa) / uu + 1.0) * lead
    end

    # 15998-16007: 0.2 <= a <= 1.4 and a + v <= 3.2, the 5-term Harris series.
    @boundscheck checkbounds(h0tab, iv)
    @inbounds begin
        h0 = Float64(h0tab[iv])
        h1 = Float64(h1tab[iv])
        h2 = Float64(h2tab[iv])
    end
    vv = vf * vf
    hh1 = h1 + h0 * 1.12838
    hh2 = h2 + hh1 * 1.12838 - h0
    hh3 = (1.0 - h2) * 0.37613 - hh1 * 0.66667 * vv + hh2 * 1.12838
    hh4 = (3.0 * hh3 - hh1) * 0.37613 + h0 * 0.66667 * vv * vv
    return ((((hh4 * af + hh3) * af + hh2) * af + hh1) * af + h0) *
           (((-0.122727278 * af + 0.532770573) * af - 0.96284325) * af + 0.979895032)
end

"""
    voigt(v, a, ::Default) -> Float64
    voigt(v, a) -> Float64

The Voigt function to machine precision, via the Faddeeva function:

    H(v, a) = Re[w(v + i·a)],    w(z) = erfcx(-i·z)

using `SpecialFunctions.erfcx` on a `Complex{Float64}`. Both arguments are
dimensionless (`v` in Doppler widths, `a` the damping parameter).

Normalization is **the same as the `Fidelity` method's**, Kurucz's:
`H(v, 0) = exp(-v²)`, peak 1 at `v = 0`. `Re[w(v+ia)]` already has that
normalization, so no factor is applied. The two methods are therefore
interchangeable; they differ only by Kurucz's approximation error, which is a
few per cent (spec 00 §B.3, and the table in
`workbench-notes/2026-09-17_t6-voigt.md`).

Equivalent to the defining integral

    H(v, a) = (a/π) ∫ exp(-y²) / ((v-y)² + a²) dy

which is what `test/unit/test_voigt.jl` checks it against, to rtol 1e-10.

`voigt(v, a)` with no mode is this method (spec 00 §B.3).
"""
function voigt(v::Real, a::Real, ::Default)
    vf = Float64(v)
    af = Float64(a)
    # w(z) = erfcx(-i z); H = Re w(v + i a). With z = v + i a, -i z = a - i v.
    return real(erfcx(complex(af, -vf)))
end

voigt(v::Real, a::Real) = voigt(v, a, Default())

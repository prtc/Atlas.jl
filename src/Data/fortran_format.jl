# Fortran edit descriptors, just the handful the .mod files use.
#
# The .mod writer must reproduce, byte for byte, what ATLAS12's and ATLAS9's
# WRITE statements produce (atlas12.for 576-602, atlas9mem.for 675-697). Julia's
# Printf covers Fw.d and Iw but not Fortran's scale-factor E form, so the three
# descriptors the decks need are written out here.
#
# All of them share Fortran's overflow rule: a value that does not fit the field
# width is not widened, it is replaced by `w` asterisks. Nothing on disk triggers
# that, but reproducing it is cheaper than pretending it cannot happen.

using Printf: @sprintf

"Right-justify `s` in `w` columns; `w` asterisks if it does not fit (Fortran's rule)."
function _fit(s::AbstractString, w::Integer)
    length(s) > w ? "*"^w : lpad(s, w)
end

"""
    fmt_i(n, w)

Fortran `Iw`: integer right-justified in `w` columns.
"""
fmt_i(n::Integer, w::Integer) = _fit(string(n), w)

"""
    fmt_f(x, w, d)

Fortran `Fw.d`: fixed-point, `d` decimals, right-justified in `w` columns.

Two places where this is not `@sprintf("%.*f", d, x)`:

- `d = 0` keeps the decimal point (`F7.0` of 5777 is `  5777.`, not `   5777`),
  which is how the TEFF card reads on every model on disk. C drops it.
- Fortran prints `-0.00` for a negative value that rounds to zero; `@sprintf`
  drops the sign.

**Ties round half to even**, not half away from zero. The `.mod` files settle
this: `grid_Y` was built with a per-element offset of exactly −0.635 dex, so the
`ABUNDANCE CHANGE` cards of its 47 `feh-0.65Y0.15` models are full of exact F7.2
ties (`-10.99 + -0.635 = -11.625`), and ATLAS12 punched `-11.62`. That is what
gfortran's formatted output does on pleiad and what `@sprintf` does here, so no
rounding of our own is applied on top.
"""
function fmt_f(x::Real, w::Integer, d::Integer)
    y = float(x)
    isfinite(y) || return "*"^w
    s = @sprintf("%.*f", d, y)
    d == 0 && (s *= ".")
    # @sprintf drops the sign when the rounded value is zero; Fortran keeps it
    if signbit(y) && !startswith(s, "-") && parse(Float64, rstrip(s, '.')) == 0.0
        s = "-" * s
    end
    _fit(s, w)
end

"""
    fmt_e(x, w, d; scale=1)

Fortran `kP Ew.d` with scale factor `k` (only `k = 0` and `k = 1` occur here).

With `k = 1` — Kurucz's `1PE15.8`, `1PE10.3`, `1PE11.4` — the mantissa carries
one digit before the decimal point and `d` after, and the exponent is reduced by
one to compensate: `1.67776525E-03`. With `k = 0` the mantissa is `0.ddd`.

Zero prints as `0.000E+00` (mantissa zero, exponent zero), which is what the
decks show for the FLXCNV and VCONV columns in a radiative layer.
"""
function fmt_e(x::Real, w::Integer, d::Integer; scale::Integer = 1)
    y = float(x)
    isfinite(y) || return "*"^w
    if y == 0
        return _fit(string(@sprintf("%.*f", d, 0.0), "E+00"), w)
    end
    ex = floor(Int, log10(abs(y))) + 1          # y = 0.mmm * 10^ex
    mant = y / 10.0^ex                          # in [0.1, 1)
    m = mant * 10.0^(scale)                     # apply the scale factor
    ms = @sprintf("%.*f", d, m)
    # Rounding can push the mantissa to the next decade (9.9995 -> 10.000).
    lim = 10.0^scale
    if abs(parse(Float64, ms)) >= lim
        ex += 1
        m = (y / 10.0^ex) * 10.0^scale
        ms = @sprintf("%.*f", d, m)
    end
    e = ex - scale                              # exponent printed alongside
    esign = e < 0 ? "-" : "+"
    ea = abs(e)
    es = ea < 100 ? string(esign, lpad(ea, 2, '0')) : string(esign, ea)
    _fit(string(ms, "E", es), w)
end

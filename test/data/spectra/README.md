# `test/data/spectra/` — `.flx.gz` fixtures for T5

Three SYNTHE emergent-flux files, copied unmodified, used by
`test/test_spectrum.jl` (`read_flx` / `write_flx`, spec 00 §B.4, T5).

The full acceptance — agreement with `~/calc_stars/pipeline/lib/flux.py:read_flx`
on all 4,388 grid fluxes — is `test/sweep_flux.jl`, run by hand. These three are
what the committed suite can afford to carry, chosen to span what the format
actually does on disk.

| file | sha256 | source | Teff / log g | range | points |
|---|---|---|---|---|---|
| `sun.flx.gz` | `337995e7a2226d402fed9c85c8260975e4fe8a1f60c5e10579f4db63d552d152` | `test/reference/sun/sun.flx.gz` (T2b, run on pleiad 2026-09-17) | 5777 / 4.43770 | 3000.0–10999.0 Å | 8000 |
| `t04000g0.5feh+0.00.mod.flx.gz` | `6c493c4b57a5e64b34f2af34a6e5167ba3c2e0db5c40437cdb13e50f85a58d67` | `~/grids/jpas_2026.07/synthe/grid_feh/` | 4000 / 0.50000 | 2900.0–11509.0 Å | 8610 |
| `t06000g4.5feh+0.00na+0.5.mod.flx.gz` | `c76f8d4537bdba3207fc7372a7b561bbbcf88005cda209c10182d867c8834cf2` | `~/grids/jpas_2026.07/synthe/grid_na/` | 6000 / 4.50000 | 3000.0–10999.0 Å | 8000 |

Why these three:

- **the Sun** — the validation model of T2b, the one file here whose full run log
  and inputs are in the repo (`test/reference/sun/`);
- **the cool giant** `t04000g0.5feh+0.00` — the widest range on disk, 2900–11509 Å
  in 8,610 points, the file the T2b note used to show that the range moves at
  *both* ends;
- **an ordinary grid file** `t06000g4.5feh+0.00na+0.5` — a warm dwarf from the
  2026-07 na recompute, on the narrower 3000–10999 Å / 8,000-point range, so the
  fixtures carry one of each range family without either being the Sun.

## The format

Written by `fluxaverage1a_nmtoa.for`, the last stage of
`~/calc_stars/pipeline/scripts/synthe_driver.bash`. Its WRITE statements are the
whole specification:

```fortran
    WRITE(2,3)TEFF,GLOG
  3 FORMAT(5X,F7.0,9X,F8.5,5X)     ! line 1  (the trailing 5X emits nothing: 29 chars)
    WRITE(2,334)TITLE
334 FORMAT(74A1/)                  ! line 2, and the `/` makes line 3 blank
335 format(4x,'Wavelength',10x,'Flux'/5x,'Angstrom',2x,'erg/sec/cm2/Angstrom')
                                   ! lines 4 and 5
    WRITE(2,67)FLAMC(I),FLUXLAM
 67 FORMAT(3X,F9.1,3X,1PE18.12)    ! one point per line, 33 chars
```

Every one of the 4,388 grid files has the identical header lines 2–5 (title
`ATLAS12` padded to 74, line 3 blank) — checked, not assumed.

## Two things that look like defects and are not

- **The last flux value is exactly zero, in all 4,388 files.** `fluxaverage1a`'s
  final loop runs `I=1,NPTI`, but `K` stops advancing at the last *completed*
  wavelength bin, so `AVERHSURF(NPTI)` is never assigned and prints as zero. An
  unfilled bin, not a measurement. Spec 00 T5: do not "fix" it.
- **The wavelength range varies by model, at both ends.** Two families exist:
  2900–11509 Å / 8,610 points (3,445 files) and 3000–10999 Å / 8,000 points (943
  files). The split is *not* physical — both span Teff 4000–50000 — it is
  chronological: the narrower range is essentially exactly `grid_na` and `grid_Y`,
  the two subgrids recomputed in 2026-07. See the session note for the four 2023
  stragglers that survived inside them.

## Wavelength scale

These files are on an **air** scale above 200 nm and say so nowhere in the file
(spec 04 §2.3: production SYNTHE runs `synbeg` with `AIR`). Per the porch ruling
of 2026-09-18, `read_flx` stores the wavelengths in nm numerically as read
(Å/10), applies **no** air→vacuum conversion, and records the scale in
`provenance.note`. The conversion is T4a's.

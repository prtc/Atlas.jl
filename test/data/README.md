# `test/data/` — what is actually here

Small input files the test suite reads. Anything large (the full line lists, the
grids) stays outside the repo; see the paths named below.

This file replaces the November 2025 one, which listed files that were never
added under a heading of "Required Files (Paula to provide)". Nothing is
aspirational here: everything listed exists.

## `atomic/`

| file | what it is |
|---|---|
| `gfall2023_sample20.dat` | 20 records drawn from `~/calc_stars/synthe/input/gfall2023.dat`, chosen to exercise every edge case `read_gfall` handles. See `atomic/README.md` for the provenance and the line-by-line rationale. |
| `gf0600_sample.dat` | November 2025 sample, kept only because `gfall2023_sample20.dat` supersedes it and git would lose it otherwise. Not read by any test. Provenance unrecorded — do not use it as a reference. |

## `molecular/`

| file | what it is |
|---|---|
| `mgh_sample.asc` | November 2025 sample of a Kurucz molecular ASCII list. Not read by any test; the molecular reader is task T4c, and that task will cut its own sample with recorded provenance. Provenance unrecorded. |

## `models/`

| file | what it is |
|---|---|
| `ap00t5777g44377k1odfnew.dat` | Kurucz **ATLAS9** solar model, the `odfnew` grid, Grevesse & Sauval (1998) abundances. Used by the T2 `.mod` reader tests as a reader exercise only. The *validation* Sun — the one lines 1 and 2 are judged against — is the ATLAS12 model rebuilt on pleiad under `test/reference/sun/` (T2b), not this file. |

## Not here, by design

- The full `gfall2023.dat` (181 MB) and the molecular and binary line lists:
  `~/calc_stars/synthe/input/`, read-only vendor data. Tests that need the whole
  file skip themselves when it is absent, so the suite runs off pleiad.
- The 4 388 ATLAS12 models and their spectra: `~/grids/jpas_2026.07/`.
- Fortran-generated reference CSVs: `test/reference/`, which has its own index.

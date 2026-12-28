# test/reference — Fortran-generated reference data

Every file here was produced by the original Fortran on pleiad, never by Julia. Each carries
its provenance (a `#` header in CSVs, a README in directories). Julia tests read these and
must match them at the tolerance stated in the spec; nothing is "validated" without one.

| path | what | produced by | date |
|---|---|---|---|
| `voigt_atlas12.csv` | Kurucz `FUNCTION VOIGT` H(v,a) on a 6×401 grid | `../fortran_drivers/atlas12_voigt/` | 2026-09-02 |
| `vacair_synthe.csv` | Kurucz `FUNCTION VACAIR`, vacuum→air wavelength (nm), 41 points from 100 nm to 10 µm | `../fortran_drivers/synthe_vacair/` | 2026-09-18 |
| `readin_atlas12.csv` | ATLAS12 `READIN` abundance cards: `XABUND` for 27 cards (25 grid cards and two written by hand) | `../fortran_drivers/atlas12_readin/` | 2026-09-18 |
| `fmt_f7_2_atlas12.csv` | how gfortran rounds the F7.2 of the abundance cards | `../fortran_drivers/atlas12_modio/` | 2026-09-17 |
| `abundances/` | audited semantics and per-card values of the 25 grid abundance cards | porch audit, `reference_abundances.py` | 2026-09-17 |
| `sun/` | reference solar model (ATLAS12) and spectrum (SYNTHE), Asplund 2009 card, with logs | `~/calc_stars/pipeline` wrappers (T2b) | 2026-09-17 |

Levels of agreement (spec 00, "Agreement ceiling"): subroutine-level references (the CSV) to
round-off. Model-level references (`sun/`): given the same starting model and the same line
list, the Fortran repeats itself, so the Julia is expected to agree far better than the 10–25 K
this file used to allow. The number is set when the first complete Julia model exists.

The November 2025 version of this file described four CSVs that were never generated; it is
in git history (`git log -- test/reference/README.md`).

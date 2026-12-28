# test/fortran_drivers — small Fortran programs that produce the references

Each folder isolates one routine of the original code. The routine is extracted **verbatim** from
`upstream/castelli/source_codes/`, linked to a small driver, and run on a grid of inputs. The output is a CSV with a
provenance header, committed under `../reference/`. The Julia tests read the CSV; they do not need a Fortran compiler.

| folder | what it runs | reference |
|---|---|---|
| `atlas12_voigt/` | `FUNCTION VOIGT` and its tables | `voigt_atlas12.csv` |
| `atlas12_readin/` | `READIN`, for the abundance cards | `readin_atlas12.csv` |
| `atlas12_modio/` | the F7.2 output format of the abundance cards | `fmt_f7_2_atlas12.csv` |
| `synthe_vacair/` | `FUNCTION VACAIR`, vacuum to air wavelength | `vacair_synthe.csv` |

To rebuild a reference (needs `gfortran`):

```bash
make -C test/fortran_drivers/atlas12_voigt
make -C test/fortran_drivers/atlas12_voigt install
```

The first command writes the CSV in the driver's folder; `install` copies it to `../reference/`. (`atlas12_modio` writes
there directly.)

Rule: no Julia physics is written before its reference exists.

Three drivers written in November 2025 (`test_voigt.f`, `test_hminus.f`, `test_pops.f`) were removed on 2026-12-28; no
output of theirs was ever committed. They are in git under the tag `november-2025-draft`.

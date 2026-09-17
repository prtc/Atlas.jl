# Model atmosphere fixtures

`.mod` files the `read_mod`/`write_mod` tests run against. Three of the four are
copies of grid models; the grid itself (4,388 files, read-only) stays at
`~/grids/jpas_2026.07/atlas12/` and is not in the repo.

| file | code | provenance |
|---|---|---|
| `ap00t5777g44377k1odfnew.dat` | ATLAS9 | Kurucz's solar ODFNEW model, already in the repo. 10-column deck with `VELSND`, no `ABUNDANCE TABLE` block. Reader test only — the validation Sun is rebuilt with ATLAS12 by task T2b. |
| `t05000g0.5feh+0.25.mod` | ATLAS12 | `~/grids/jpas_2026.07/atlas12/grid_feh/`. Cool giant, 4-digit TEFF, positive `XRELATIVE` column. The ordinary case. |
| `t10000g3.5feh+0.00.mod` | ATLAS12 | `~/grids/jpas_2026.07/atlas12/grid_feh/`. Hot, 5-digit TEFF (`TEFF  10000.`), zero offsets. |
| `t04000g0.5feh-0.65Y0.15.mod` | ATLAS12 | `~/grids/jpas_2026.07/atlas12/grid_Y/`. One of the 47 models built from `abund_feh-0.65Y0.15.txt`, whose `ABUNDANCE SCALE 0.23197` makes `XRELATIVE = log10(0.23197) = -0.63457`. The `ABUNDANCE TABLE` prints that at F6.3 as `-0.635`, which does *not* reproduce the F7.2 `ABUNDANCE CHANGE` cards — the case `_refine_xrelative!` exists for. |

All four are punched by the Fortran, so they are the writer's acceptance
criterion byte for byte, not just numerically.

The full sweep over all 4,388 grid models is not part of `Pkg.test()` — it reads
40 MB from `~/grids/` and takes about a minute. `test/sweep_grid.jl` runs it on
demand; the result as of 2026-09-17 is in the task note.

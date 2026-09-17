# Reference solar model and spectrum (task T2b)

The validation Sun for lines 1 (SYNTHE spine) and 2 (ATLAS12). Produced with the original
Fortran **on pleiad**, through the `~/calc_stars/pipeline` wrappers, on **2026-09-17**.
This is the *model-level* oracle: expect agreement only to the convergence-basin width
(~10-25 K in photospheric T, ~1-3 % in continuum flux; spec 00, "Agreement ceiling"),
not to round-off.

## Stellar parameters

| quantity | value |
|---|---|
| Teff | 5777 K |
| log g | 4.4377 |
| microturbulence | 1.11E+05 cm/s (= 1.11 km/s) |
| abundances | Asplund et al. (2009) solar card, `abundances_a+09.txt` |
| starting model | Kurucz ATLAS9 solar deck `test/data/models/ap00t5777g44377k1odfnew.dat` |

Microturbulence from the toolkit prescription, not chosen by hand:

```
$ python3 /home/pcoelho/calc_stars/pipeline/lib/vturb.py 5777 4.4377
1.11E+05
```

(2.13 - 0.23 * 4.4377 = 1.1093 km/s, rounded by the script to 1.11 km/s = 1.11E+05 cm/s.)

## Exact command lines

A scratch directory `/tmp/t2b_sun_eMJrja` was created with `mktemp -d`; the ATLAS9 start and
the abundance card were copied into it (nothing under `~/calc_stars` was written to). Each
command was run **once**, in the foreground.

```bash
SCRATCH=$(mktemp -d /tmp/t2b_sun_XXXXXX)
cp ~/Atlas.jl/test/data/models/ap00t5777g44377k1odfnew.dat $SCRATCH/start.mod
cp ~/calc_stars/xyz/abundances_a+09.txt                    $SCRATCH/abundances_a+09.txt

~/calc_stars/pipeline/bin/run_atlas12.bash \
    $SCRATCH/start.mod $SCRATCH/sun.mod $SCRATCH/abundances_a+09.txt \
    5777 4.4377 1.11E+05

~/calc_stars/pipeline/bin/run_synthe.bash $SCRATCH/sun.mod $SCRATCH/sun.flx.gz
```

`run_atlas12.bash` internally does the two Kurucz passes: run1 reads `start.mod` as `fort.3`
(`READ PUNCH`), 1 iteration with molecule opacity; run2 rebuilds the tau grid with
`SCALE MODEL 72 -6.875 0.125 5777 4.4377` and runs 45 iterations with full line opacity,
PUNCH at 1/15/30/45.

**The ATLAS9 start was accepted without complaint.** run1 read the 97-line ATLAS9 deck
(10-column `READ DECK6 ... VELSND` format) and completed with 7,531,264 lines total; run2's
`SCALE MODEL` then rebuilt the atmosphere, as the HOWTO says it does. The output is a
119-line ATLAS12 deck (9 columns, plus the `ABUNDANCE TABLE` block).

## Runtimes (wall clock, `/usr/bin/time -v`, pleiad, unloaded)

| step | wall clock | user CPU | max RSS |
|---|---|---|---|
| `run_atlas12.bash` (run1 + run2) | **13:22.93** | 730.25 s | 15.4 MB |
| `run_synthe.bash` | **5:15.10** | 275.83 s | 8.2 MB |

run1 alone took about 1 minute (17:17 -> 17:18); the remaining ~12.5 min was run2's 45
iterations. SYNTHE's own stage timings are in `sun.synthe.log` (synthe 4.5 min of the 5.25).

## Convergence

`grep "PRADK\|ITERATION" sun.mod.run2.log`. The PRINT/PUNCH cards print only at iterations
1, 15, 30, 45, so there are exactly four PRADK values in run2. Verbatim, in order:

```
0PRADK0  1.4856E+00     (iteration  1)
0PRADK0  1.4876E+00     (iteration 15)
0PRADK0  1.4876E+00     (iteration 30)
0PRADK0  1.4875E+00     (iteration 45)
```

The final model's footer carries `PRADK 1.4875E+00` / `BEGIN ITERATION 45 COMPLETED`.

Checks against the HOWTO's failure modes, all clean:

- **Settled, not cycling**: last change 1e-4 between iterations 30 and 45, below the 0.0005
  threshold; the sequence approaches a value rather than alternating between two.
- **No hard fail**: `grep -c 0ERROR` is 0 in both run1 and run2; `fort.7` was written.
- **No outer-layer thermal collapse**: coolest layer is 3750.2 K (layer 1), monotonic
  inward to 9947.4 K; no T -> ~2000 K, no negative electron density.
- **PUNCH reached**: iteration 45 punched, so this is not the PUNCH early-exit case.

## Output sanity

`sun.mod` — 119 lines, `TEFF 5777. GRAVITY 4.43770 LTE`, 72-layer `READ DECK6 72
RHOX,T,P,XNE,ABROSS,ACCRAD,VTURB` deck (9 columns), VTURB 1.110E+05 cm/s at every layer,
plus the ATLAS12 `ABUNDANCE TABLE` block.

`sun.flx.gz` — 5 header lines then 8000 points, 3000.0-10999.0 A at 1 A, flux in
erg/s/cm2/A. The final point (10999.0) is 0.000000000000E+00; this is the driver's
flux-averaging edge artefact and is **normal** — every `.flx.gz` in
`~/grids/jpas_2026.07/synthe/` ends the same way. Readers should expect it.

Note for the `.flx.gz` reader (T5): **the wavelength range is not fixed**. This
model gave 3000.0-10999.0 A / 8000 points, but `grid_feh/t04000g0.5feh+0.00` in
the grid runs 2900.0-11509.0 A / 8610 points. Both bounds move with the model.
Take the grid from the file; do not hard-code 3000-10999 or 8000 points.

## Binaries and environment

| item | value |
|---|---|
| machine | pleiad, `Linux 5.4.0-216-generic #236-Ubuntu SMP x86_64` (Ubuntu 20.04) |
| ATLAS12 binary | `/home/pcoelho/calc_stars/atlas12/bin/atlas12.exe`, dated 2022-08-04, sha256 `1dd362750bf1423d96b93676262f42916629e91c50a4a0c9b956c40e28b43336` |
| SYNTHE binaries | `/home/pcoelho/calc_stars/synthe/bin/` (xnfpelsyn, synbeg, rgfalllinesnew, rpredict, rmolecasc, synthe, spectrv, fluxaverage1a_nmtoa), dated 2024-08-29 |
| SYNTHE driver | `/home/pcoelho/calc_stars/pipeline/scripts/synthe_driver.bash` (via `run_synthe.bash`) |
| line list | `gfall2023.dat` (atomic) + predicted + molecular .asc (C2 CH CN CO H2 MgH NH OH SiH SiO); no TiO/H2O in SYNTHE at Teff 5777 (that switches on below 4500 K) |
| gfortran on pleiad today | `GNU Fortran (Ubuntu 9.4.0-1ubuntu1~20.04.2) 9.4.0` |

**Caveat on the compiler.** `gfortran --version` above is *today's* compiler on pleiad. The
binaries were not rebuilt for this run: `atlas12.exe` dates from 2022-08-04 and the HOWTO
records it as built with gfortran 7.x, and the SYNTHE binaries date from 2024-08-29. The
committed outputs came from those prebuilt binaries, which is the point (they are what
produced the grids). Do not read the 9.4.0 line as the compiler that made them.

## Committed files (sha256)

```
f6bb4ae3e0d5dcd8a1c2dfa06aec955bf62a9e18ae6006fb5649c229f1629fd0  abundances_a+09.txt
0e0465fbb6a53fb340e0783ce4b2a801cb8bf38a36bc049852a182ab47917a9f  sun.mod
337995e7a2226d402fed9c85c8260975e4fe8a1f60c5e10579f4db63d552d152  sun.flx.gz
707539f4f39d57f34611154ff5e1fa50ec006fe676be2db4c44c8628cf1e64b5  sun.mod.run1.log.gz
47fbff4d007db2a3c0ee2a7bbd0f90be2a2a19d05c0a3246cf5d18483a982064  sun.mod.run2.log.gz
e2cb228d6c4c744f8754f56ac04d132a9750528460cf5bf536713fb0bcc06801  sun.synthe.log
```

Inputs (not committed here, for traceability):

```
118134eb679f6c45de97f3ec7f5a55cc8a0999fef244efb94b122a5ed5e1af3a  test/data/models/ap00t5777g44377k1odfnew.dat
f6bb4ae3e0d5dcd8a1c2dfa06aec955bf62a9e18ae6006fb5649c229f1629fd0  ~/calc_stars/xyz/abundances_a+09.txt
```

`abundances_a+09.txt` here is byte-identical to the vendor card (same sha256), committed so
the reference is self-contained.

The two run logs are gzipped (`gzip -9`), **complete, not truncated**: run1 710,216 bytes ->
165 KB, run2 1,525,405 bytes -> 254 KB. `zcat` them. Total directory size ~520 KB.

## What this is not

Nothing here has been compared against a Julia implementation. These are Fortran outputs
only. Any later claim of agreement must name the test, the tolerance, and which of these
files it read.

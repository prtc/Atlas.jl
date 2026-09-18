# test/data/abundances — the 2022 JPAS abundance cards, verbatim

Copied unchanged from `~/calc_stars/xyz/` on pleiad (2026-09-18, task T3). That
directory is vendor and read-only per spec 00 §A.7; these are the working copies
the tests read, so the suite does not depend on a path outside the repo.

| file | what it is |
|---|---|
| `abundances_a+09.txt` | Asplund et al. (2009) in Kurucz's card convention. The solar table `SOLAR_ASPLUND2009` was transcribed from this file, and a test re-parses it and asserts the transcription. |
| `abund_feh{+0.00,+0.25,-0.65,-1.30,-2.00}.txt` | the five [Fe/H] nodes of the JPAS grid. `abund_feh+0.00.txt` is a symlink to the solar card on pleiad; here it is a regular file with identical contents. |
| `abund_feh<node>Y{0.15,0.35}.txt` | the helium-varied nodes. They hold [Fe/H] and move the helium **mass** fraction (spec 00 §B.5, trap 2). |
| `abund_feh<node>mg{+0.5,-0.3}.txt` | the magnesium-varied nodes, built under `hold = :H`: only element 12 moves, so the number fractions no longer sum to one. That is the intended physics, not an error. |
| `atomic_weights.txt` | NIST / CIAAW weights, downloaded 2022-08-25. `ATOMIC_WEIGHT` was transcribed from this file, and a test re-parses it and asserts all 99 entries. |

## The one card that is wrong

`abund_feh+0.25Y0.35.txt` is the **hybrid** the 2026-09-17 audit found: a June
2026 fix changed its `ABUNDANCE SCALE` to 1.71389 but left the H and He
fractions of the `feh+0.00 Y0.35` card. It therefore states Y = 0.3469 while its
name says 0.35, [Fe/H] = +0.2547 against its node's +0.2505, and its fractions
sum to 1.00071.

It is kept here **unchanged, on purpose**: it is the test fixture for the
normalization warning, and `test_abundances.jl` asserts both that it round-trips
byte for byte (the reader stores what a file says, it does not fix it) and that
reading it warns. The audit's consistent replacement would be SCALE 1.69364,
nx 0.87583, ny 0.12256, which is what `Abundances(; feh = +0.250510, Y = 0.35)`
produces — also asserted.

Whether the five affected models get recomputed is Paula's call; the effect is
0.004 dex and 0.3 % in Y, far below the convergence-basin floor.

## Reference values

`test/reference/abundances/reference_abundance_cards.csv` holds the [Fe/H], Y, Z
and sum of fractions of every card, computed independently in the porch audit by
`reference_abundances.py`. See the T3 session note for the one place our
arithmetic and that script deliberately differ (the mean metal weight of the
element-varied cards).

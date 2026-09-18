# test/data/abundances — the 2022 JPAS abundance cards, verbatim

Copied unchanged from `~/calc_stars/xyz/` on pleiad (2026-09-18, task T3b).
That directory is vendor and read-only per spec 00 §A.7; these are the working
copies `test/fortran_drivers/atlas12_readin/` reads.

**Provenance note for this copy**: task T3 (`wb/t3-abundances`) creates the
same directory with the same 25 files plus `atomic_weights.txt` and its own,
more complete README (it documents the hybrid card and the reference CSV that
T3's Julia tests check against). This branch, `wb/t3b-readin-driver`, was cut
from `main` before T3 was merged (spec 00 Part C T3b was dispatched
2026-09-18 alongside T3, not after it), so T3b copies only the 25
`abund_feh*.txt` cards plus the solar file `abundances_a+09.txt` — everything
this driver's Makefile and `test/test_readin_reference.jl` need, nothing
T3-specific. **When T3 merges, its version of this directory and README
supersedes this one**; the file lists are compatible (T3's is a superset), so
a normal merge should not conflict on content, only add `atomic_weights.txt`
and replace this README.

| file | what it is |
|---|---|
| `abundances_a+09.txt` | Asplund et al. (2009) in Kurucz's card convention (the solar card). |
| `abund_feh{+0.00,+0.25,-0.65,-1.30,-2.00}.txt` | the five [Fe/H] nodes of the JPAS grid. `abund_feh+0.00.txt` is a symlink to the solar card on pleiad; here it is a regular file with identical contents (verified with `diff` at copy time). |
| `abund_feh<node>Y{0.15,0.35}.txt` | the helium-varied nodes. They hold [Fe/H] and move the helium **mass** fraction (spec 00 §B.5, trap 2). |
| `abund_feh<node>mg{+0.5,-0.3}.txt` | the magnesium-varied nodes, built under `hold = :H`: only element 12 moves, so the number fractions no longer sum to one. That is the intended physics, not an error. |

25 `abund_feh*.txt` files in total (5 plain + 10 Y-varied + 10 Mg-varied).

The two hand-written cards exercising `ABUNDANCE ABSOLUTE` and `ABUNDANCE
RELATIVE` (spec 00 Part C T3b: "the two branches no file on disk uses") are
**not** here; they live next to the driver that needs them,
`test/fortran_drivers/atlas12_readin/hand_absolute.txt` and `hand_relative.txt`,
since they are driver fixtures, not vendor data.

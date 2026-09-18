# `gfall2023_sample20.dat` — provenance and the hand check

## Where it came from

| | |
|---|---|
| source | `~/calc_stars/synthe/input/gfall2023.dat` on pleiad |
| source sha256 | `b49b04390a7e2bf25229bd6c06fb851208448b4d8a97780ab6e4da05741ea398` |
| source size | 181 007 171 bytes, 1 124 440 records, dated 22 March 2023 |
| sample sha256 | `1da7281de3ade805ea33b43c3100ddb9739bcf92ad57c6649bfdf485e8f46573` |
| cut on | 2026-09-18, task T4a |
| how | 20 whole records copied byte for byte, then sorted by wavelength so the sample reads like a gfall file. No field was edited. |

**Use `gfall2023.dat` only.** The 2022 files on pleiad were corrupted by an awk
filter that dropped records whose wavelength and gf fields touched — hydrogen
lines among them — and are renamed `*.BUG_corrupted_awk.dat`. History:
`3 - slipbox/gfall bug and fix 2023.md` in the vault.

## Why these 20

Not a contiguous block. Each record is here because it breaks something a naive
fixed-width parser would get wrong, and together they cover every branch in
`read_gfall`. Source line numbers are in the 1 124 440-record file.

| λ (nm) | source line | why it is here |
|---|---|---|
| 80.0048 | 1 | first record of the file; below 200 nm, so the published λ **is** vacuum and no conversion applies |
| 80.0049 | 2 | `E` > `EP`: the record prints the upper level first (42 % of the file does), so `LINE_LEVELS_SWAPPED` is set and `write_gfall` must put the pair back |
| 80.0127 | 18 | ion stage 5 (`28.05`, Ni VI): `species_code` must give 2805, not 2804 — the F6.2 rounding trap |
| 80.0365 | 59 | `GFLOG` printed `' -1.08 '`, two decimals in an `F7.3` field. One of 1 673 such records; the writer reprints it as `-1.080`, which is the same number and a different byte string |
| 81.4905 | 3 142 | `LANDE` = −2: a negative Landé g, which an unsigned parse would lose |
| 82.9529 | 6 272 | short record — stops at column 154, so `ISOSHIFT` is absent and reads as 0 by Fortran's blank padding |
| 89.5027 | 21 479 | isotope fields in use: `ISO1` 27, `X1` −0.653, and an `OTHER2` of `F2 -1 0` (hyperfine notation) |
| 92.8980 | 30 152 | autoionizing: `AUT` in `OTHER2`, so `LINE_AUTOIONIZING` is set. Also carries the file's most extreme damping, `GS` = −16.29 |
| 106.9415 | 65 298 | `E` and `EP` printed with two decimals in `F12.3` fields (`52367.06`, `145876.13`) |
| 110.0675 | 73 048 | **`EP` = −90853.359**: a predicted (unmeasured) level. The sign is kept, never `abs()`ed, and `LINE_PREDICTED` is set |
| 173.1875 | 233 883 | `ISOSHIFT` = 1 (mÅ), the only nonzero one in the sample; also `ISO2` 61 with `X2` −1.947 |
| 200.0007 | 295 532 | the first record at or above 200 nm: the air/vacuum boundary itself. Converted; 199.9999 would not be |
| 302.4669 | 452 473 | one of 53 records that sit *below* their predecessor in wavelength — the source file is not perfectly sorted, and the reader does not reorder it |
| 305.1670 | 454 240 | `REF` `'KP  '` ran long and shifted the tail one column right, so `ISO1` reads `'0 0'`. Fortran's `BLANK='NULL'` ignores the embedded blank and reads 0; a strict parser throws |
| 412.9602 | 513 895 | **`E` = −0.642**, a predicted level with a tiny negative energy (Eu II). The `|E|` comparison that orders the levels must use the magnitude, as `ELO=DMIN1(DABS(E),DABS(EP))` does, or this line's levels come out inverted |
| 430.3176 | 522 316 | `REF` `'FW06'` shifted `LANDEP` to `'0 115'` — the same blank rule, in a different field |
| 486.1323 | 544 732 | **Hβ**, air. Vacuum 486.2681 nm |
| 656.1010 | 590 287 | the **deuterium** Hα component, `ISO1` 2 with `X1` −5.000. Sits 0.18 nm blueward of Hα and is easy to mistake for it |
| 656.2797 | 590 319 | **Hα**, air. Vacuum 656.4610 nm |
| 3200.0183 | 1 124 440 | last record of the file and its longest wavelength |

## The hand check

Checked by reading the columns off the record against FORMAT 140 (widths in
`GFALL_COLUMNS`), independently of the Julia parser.

**Hα**, source line 590 319:

```
   656.2797  0.710  1.00   82259.105  1.5 AVERAGE      97492.302  2.5 ENERGIES    8.76  0.00  0.00     2 3  0 0.000  2 0.000    0    0              0    0
```

| field | cols | raw | parsed |
|---|---|---|---|
| `WL` | 1-11 | `   656.2797` | 656.2797 nm, **air** (≥ 200 nm) |
| `GFLOG` | 12-18 | `  0.710` | log gf = +0.710 |
| `CODE` | 19-24 | `  1.00` | H I → `species` 100 |
| `E` | 25-36 | `   82259.105` | 82 259.105 cm⁻¹ (n = 2) |
| `XJ` | 37-41 | `  1.5` | J = 1.5 |
| `LABEL` | 43-52 | `AVERAGE   ` | Kurucz's averaged-multiplet label |
| `EP` | 53-64 | `   97492.302` | 97 492.302 cm⁻¹ (n = 3) |
| `XJP` | 65-69 | `  2.5` | J′ = 2.5 |
| `GR` | 81-86 | `  8.76` | log γ_rad = 8.76 |
| `GS`, `GW` | 87-98 | `  0.00`, `  0.00` | both **absent**, not zero → `NaN` |
| `NBLO`, `NBUP` | 103-106 | ` 2`, ` 3` | the principal quantum numbers, as it happens |

Energy difference: 97 492.302 − 82 259.105 = 15 233.197 cm⁻¹, so
λ_vac = 1e7/15 233.197 = **656.4610 nm**. Converting the published air value
with the inverse of Kurucz's `VACAIR` gives **656.4610 nm** as well: the two
routes agree to every printed digit, which is the check that the air→vacuum
formula is the right one. `test_linelist.jl` asserts both.

Note that this is an *internal* consistency check — the published λ and the
level energies of the same record agreeing — not a check against an external
line-position standard. Kurucz's `AVERAGE`/`ENERGIES` labels say this record is
an averaged multiplet, so its λ is a fine-structure centroid and would not be
expected to match a single NIST component to the last digit. Comparing against
NIST is worth doing and is not done here; it needs a source we can cite, which
this session had no way to fetch on pleiad.

**Hβ**, source line 544 732: `E` 82 259.105, `EP` 102 823.893, difference
20 564.788 cm⁻¹ → λ_vac = **486.2681 nm**, and air→vacuum of the published
486.1323 nm gives **486.2681 nm**. Same agreement.

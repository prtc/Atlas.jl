# 2026-12-28 — The data layer, and why we want to fail loud

*Paula Coelho and Claude. Covers September to December 2026.*

## Starting again, with a judge

In early September we came back to the project after nine months and read the November 2025 Julia code with fresh eyes, this time on a computer where the original Fortran runs. The code did not hold up. The clearest example is one figure, [`2026-09-02_voigt_fresh_eyes.png`](2026-09-02_voigt_fresh_eyes.png), which compares our "Fortran-exact" Voigt profile with the real one. Nobody had lied. We had written down our goals so often that they started to read like results, and nothing in the loop could say "this is wrong".

So we started again with one rule: first a small Fortran program that runs one original routine and writes down its answers, then the Julia, then a test that compares the two.

## What exists now

In a few days of September, this rule gave us the data layer: model atmospheres, abundances, the `gfall` line list, spectra, and the Voigt profile. The readers were also run over whole collections of real files, because real files contain things no one would invent for a test. Some of what they showed us:

- In `gfall`, 42 % of the lines list the upper level first. A reader that trusts the column order gets the excitation energy wrong, and nothing complains.
- The last point of every flux file is a zero that was never computed. It is an empty bin, not a measurement.
- An ATLAS12 model states its own abundances twice, with different rounding.

We worked in two kinds of sessions: one that thinks and decides, with Paula, and others that build one piece each and report back. More than once a building session told us that our own reference was wrong. It was right.

## Silence

In parallel, Paula was finishing a large grid of models computed with the original codes, and that taught us the other half. Missing input files were read as empty ones. Runs that failed ended as if they had succeeded. A cool star started from a hot one lost its molecular lines and never got them back; that story is told in [The basin that wasn't](../../chronicles/2026-12_the_basin_that_wasnt.md). None of these gave an error message.

This is not a complaint about Kurucz, who knew his codes and read his printouts. The knowledge was in the person, and it did not travel with the code. It is also not only about old code: our own November draft failed in the same way.

That is why Atlas.jl should fail loud, check itself, and give the same answer whatever model it starts from.

## Cleaning

Today we removed the November draft from the package (it stays in git, under the tag `november-2025-draft`), put a dated note on the documents that describe it, corrected two errors in the documentation of the line readers, and rewrote the README.

## Next

The spectrum of the Sun, from 5000 to 5250 Å, one routine at a time.

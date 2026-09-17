# The T2 acceptance sweep: read -> write -> read on every ATLAS12 model in the
# JPAS grid, plus the ABUNDANCE TABLE / ABUNDANCE CHANGE consistency check.
#
# Not part of Pkg.test(): it reads ~40 MB from ~/grids/ (read-only vendor data,
# outside the repo) and takes about a minute. Run it by hand after any change to
# the reader or the writer:
#
#     julia --project=. test/sweep_grid.jl
#
# Exits nonzero if anything fails. The result as of 2026-09-17 is in
# workbench-notes/2026-09-17_t2-atmosphere-io.md.

using Atlas
using Atlas.Data: NELEM, abundance_card_values

const GRID = get(ENV, "ATLAS_GRID",
                 "/home/pcoelho/grids/jpas_2026.07/atlas12")

isdir(GRID) || error("grid not found: $GRID (set ATLAS_GRID to point elsewhere)")

paths = String[]
for (root, _, files) in walkdir(GRID), f in files
    endswith(f, ".mod") && push!(paths, joinpath(root, f))
end
sort!(paths)
println("sweeping $(length(paths)) .mod files under $GRID")

nparse = nbytes = nreread = nabund = nflagged = nverbatim = 0
worst_abund = 0.0
failures = String[]
note!(s) = length(failures) < 20 && push!(failures, s)

for path in paths
    local atm
    try
        atm = read_mod(path)
    catch e
        global nparse += 1
        note!("PARSE     $path : $e")
        continue
    end

    buf = IOBuffer()
    write_mod(buf, atm)
    if String(take!(buf)) != read(path, String)
        global nbytes += 1
        note!("NOT BYTE-IDENTICAL  $path")
    end

    tmp = tempname()
    try
        write_mod(tmp, atm)
        b = read_mod(tmp)
        same = b.teff == atm.teff && b.logg == atm.logg && b.title == atm.title &&
               b.ifop == atm.ifop && b.nrhox == atm.nrhox &&
               b.rhox == atm.rhox && b.t == atm.t && b.p == atm.p &&
               b.xne == atm.xne && b.abross == atm.abross &&
               b.accrad == atm.accrad && b.vturb == atm.vturb &&
               b.flxcnv == atm.flxcnv && b.vconv == atm.vconv &&
               b.velsnd == atm.velsnd && b.pradk == atm.pradk &&
               b.iteration == atm.iteration && b.abundances == atm.abundances
        if !same
            global nreread += 1
            note!("REREAD DIFFERS      $path")
        end
    finally
        isfile(tmp) && rm(tmp)
    end

    if atm.has_abundance_table
        # The two statements the header makes, compared against each other.
        # Note this is NOT the round-trip check: `yabund` is stored verbatim, so
        # comparing it to the cards it came from would be vacuous. This compares
        # the cards to the TABLE block's (abund + xrelative), which are
        # independent numbers in the file.
        c = abundance_consistency(atm)
        global worst_abund = max(worst_abund, c.maxband)
        if c.nchecked != NELEM - 2
            global nabund += 1
            note!("INCOMPLETE COMPARISON $path  nchecked=$(c.nchecked)")
        elseif c.flagged
            global nflagged += 1
            note!("FLAGGED  $path  max |yabund - (abund+xrelative)| = " *
                  "$(round(c.maxband, digits=5))")
        end

        # Independently: the cards as re-parsed off the file must be exactly the
        # numbers the struct kept, or storage is not verbatim after all.
        cards = abundance_card_values(path)
        for Z in 3:NELEM
            if !isnan(cards[Z]) && cards[Z] != atm.abundances.yabund[Z]
                global nverbatim += 1
                note!("NOT VERBATIM $path  Z=$Z file=$(cards[Z]) " *
                      "stored=$(atm.abundances.yabund[Z])")
                break
            end
        end
    end
end

println()
println("parse failures                  : $nparse")
println("write not byte-identical        : $nbytes")
println("re-read not numerically identical: $nreread")
println("ABUNDANCE CHANGE values not stored verbatim: $nverbatim")
println("incomplete TABLE/CHANGE comparisons          : $nabund")
println("models flagged inconsistent (> 0.0055 dex)   : $nflagged")
println("worst |yabund - (abund+xrelative)|           : $worst_abund")
println("    (F7.2 half-ulp 0.005 + two F6.3/F7.3 half-ulps 0.0005 = 0.006 is")
println("     the most that rounding alone can produce)")
for f in failures
    println("  ", f)
end

# A flagged model is a fact about the file, not a failure, so nflagged
# is reported but does not fail the sweep.
total = nparse + nbytes + nreread + nabund + nverbatim
println()
println(total == 0 ? "ALL $(length(paths)) MODELS PASS" : "$total FAILURES")
exit(total == 0 ? 0 : 1)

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
using Atlas.Data: NELEM, yabund, abundance_card_values

const GRID = get(ENV, "ATLAS_GRID",
                 "/home/pcoelho/grids/jpas_2026.07/atlas12")

isdir(GRID) || error("grid not found: $GRID (set ATLAS_GRID to point elsewhere)")

paths = String[]
for (root, _, files) in walkdir(GRID), f in files
    endswith(f, ".mod") && push!(paths, joinpath(root, f))
end
sort!(paths)
println("sweeping $(length(paths)) .mod files under $GRID")

nparse = nbytes = nreread = nabund = 0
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
        cards = abundance_card_values(path)
        bad = false
        for Z in 3:NELEM
            isnan(cards[Z]) && continue
            d = abs(cards[Z] - yabund(atm.abundances, Z))
            global worst_abund = max(worst_abund, d)
            if d > 0.005 + 1e-9 && !bad
                bad = true
                note!("ABUNDANCE MISMATCH  $path  Z=$Z " *
                      "card=$(cards[Z]) table-sum=$(yabund(atm.abundances, Z))")
            end
        end
        bad && (global nabund += 1)
    end
end

println()
println("parse failures                  : $nparse")
println("write not byte-identical        : $nbytes")
println("re-read not numerically identical: $nreread")
println("ABUNDANCE TABLE vs CHANGE cards : $nabund mismatched models")
println("worst |card - (abund+xrelative)|: $worst_abund   (half an F7.2 ulp is 0.005)")
for f in failures
    println("  ", f)
end

total = nparse + nbytes + nreread + nabund
println()
println(total == 0 ? "ALL $(length(paths)) MODELS PASS" : "$total FAILURES")
exit(total == 0 ? 0 : 1)

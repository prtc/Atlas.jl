# Sweep: `read_flx` against `~/calc_stars/pipeline/lib/flux.py:read_flx` on every
# `.flx.gz` in ~/grids/jpas_2026.07/synthe/ — spec 00 T5's acceptance.
#
# Run by hand, like T2's sweep_grid.jl, NOT part of Pkg.test():
#
#     julia --project=. test/sweep_flux.jl
#     julia --project=. test/sweep_flux.jl /some/other/dir      # a subtree
#
# It reads ~370 MB of gzip from a read-only vendor tree, so it does not belong in
# a suite that is supposed to run in seconds. The suite covers the same code on
# the three fixtures in test/data/spectra/.
#
# The Python is the oracle for the *parse*: which lines become points, and what
# floats they become. This script asks Python for the arrays (it is the one that
# must be matched, so it runs unmodified from ~/calc_stars/pipeline/lib/) and
# compares element by element against what `read_flx` returns.
#
# Two conversions on the Julia side are deliberate and are undone before the
# comparison, not treated as disagreements:
#   - wavelengths are stored in nm (spec 00 §B.4), the Python returns Angstrom,
#     so the Julia wavelengths are multiplied by 10 again;
#   - no air->vacuum conversion is applied at read (porch ruling 2026-09-18), so
#     there is nothing to undo there. If that ruling changes, this sweep must
#     change with it, and that is the point of saying so here.
#
# It also re-checks, on every file rather than on three, the two conventions the
# reader must not "fix": the varying wavelength range and the trailing zero.

using Atlas
using Printf: @printf

const GRID = length(ARGS) >= 1 ? ARGS[1] :
             joinpath(homedir(), "grids", "jpas_2026.07", "synthe")

const FLUXPY = joinpath(homedir(), "calc_stars", "pipeline", "lib")

"Every .flx.gz under `dir`, sorted."
function flux_files(dir)
    out = String[]
    for (root, _, files) in walkdir(dir)
        for f in files
            endswith(f, ".flx.gz") && push!(out, joinpath(root, f))
        end
    end
    sort!(out)
end

"""
Ask the reference Python reader for (wavelength[A], flux) for a *batch* of files
and return a vector of pairs, in the order given.

`flux.py` is imported unmodified from ~/calc_stars/pipeline/lib — it is the thing
being matched, so it is not reimplemented or edited here. The arrays come back
through a temporary binary file rather than through text, so that nothing is lost
to formatting on the way.

Batched because the comparison is one `python3 -c` per call otherwise, and
interpreter startup then costs more than all 4,388 files of actual work
(~0.4 s/file → ~31 min; batched, the sweep is a couple of minutes).
"""
function python_read_batch(paths::Vector{String}, tmp::AbstractString)
    listfile = tmp * ".list"
    open(listfile, "w") do io
        for p in paths
            println(io, p)
        end
    end
    script = """
import sys, numpy as np, struct
sys.path.insert(0, $(repr(FLUXPY)))
from flux import read_flx
paths = [l.rstrip('\\n') for l in open($(repr(listfile)))]
with open($(repr(tmp * ".bin")), 'wb') as out:
    for p in paths:
        w, f = read_flx(p)
        out.write(struct.pack('<q', len(w)))
        np.asarray(w, dtype='<f8').tofile(out)
        np.asarray(f, dtype='<f8').tofile(out)
"""
    run(pipeline(`python3 -c $script`))

    out = Tuple{Vector{Float64},Vector{Float64}}[]
    open(tmp * ".bin") do io
        for _ in paths
            n = read(io, Int64)
            w = Vector{Float64}(undef, n); read!(io, w)
            f = Vector{Float64}(undef, n); read!(io, f)
            push!(out, (w, f))
        end
    end
    rm(listfile; force = true)
    rm(tmp * ".bin"; force = true)
    out
end

function main()
    files = flux_files(GRID)
    isempty(files) && error("no .flx.gz files under $GRID")
    @info "sweeping" nfiles = length(files) grid = GRID

    tmp = tempname()
    t0 = time()

    nfail       = 0          # files where the two readers disagree at all
    worst_abs   = 0.0        # worst absolute difference in flux
    worst_rel   = 0.0        # worst relative difference in flux
    worst_wl    = 0.0        # worst absolute difference in wavelength (Angstrom)
    worst_abs_f = ""
    worst_rel_f = ""
    npoints     = 0
    ranges      = Dict{Tuple{Float64,Float64,Int},Int}()
    no_zero_end = String[]   # files whose last flux is not exactly zero

    batch   = 200
    pycache = Dict{String,Tuple{Vector{Float64},Vector{Float64}}}()

    for (k, path) in enumerate(files)
        # Refill the Python side a batch at a time (see python_read_batch).
        if !haskey(pycache, path)
            empty!(pycache)
            chunk = files[k:min(k + batch - 1, end)]
            for (p, wf) in zip(chunk, python_read_batch(chunk, tmp))
                pycache[p] = wf
            end
        end
        s = read_flx(path)
        pw, pf = pycache[path]

        ok = true
        if length(s) != length(pw)
            @warn "point count differs" path julia = length(s) python = length(pw)
            ok = false
        else
            # Julia stores nm; the Python returns Angstrom. The reader divides
            # by 10 (not multiplies by 0.1) precisely so that this comparison is
            # exact rather than good to ~2e-12; see ANGSTROM_PER_NM.
            jw = s.wavelength .* 10
            dw = maximum(abs.(jw .- pw))
            dw > worst_wl && (worst_wl = dw)

            da = maximum(abs.(s.flux .- pf))
            if da > worst_abs
                worst_abs = da
                worst_abs_f = path
            end
            denom = max.(abs.(pf), eps())
            dr = maximum(abs.(s.flux .- pf) ./ denom)
            if dr > worst_rel
                worst_rel = dr
                worst_rel_f = path
            end
            (da == 0.0 && dw == 0.0) || (ok = false)
        end
        ok || (nfail += 1)

        npoints += length(s)
        key = (s.wavelength[1] * 10, s.wavelength[end] * 10, length(s))
        ranges[key] = get(ranges, key, 0) + 1
        s.flux[end] === 0.0 || push!(no_zero_end, path)

        k % 250 == 0 && @info "progress" done = k of = length(files)
    end

    dt = time() - t0
    println()
    println("files sweeped       : ", length(files))
    println("points compared     : ", npoints)
    println("files with any diff : ", nfail)
    @printf("worst |dflux|       : %.3e   (%s)\n", worst_abs, basename(worst_abs_f))
    @printf("worst rel dflux     : %.3e   (%s)\n", worst_rel, basename(worst_rel_f))
    @printf("worst |dlambda| (A) : %.3e\n", worst_wl)
    println("wavelength ranges   :")
    for (k, v) in sort(collect(ranges); by = last, rev = true)
        @printf("    %8.1f - %8.1f A, %5d points : %5d files\n", k[1], k[2], k[3], v)
    end
    println("files whose last flux is not 0.0 : ", length(no_zero_end))
    isempty(no_zero_end) || println("    ", first(no_zero_end, 5))
    @printf("elapsed             : %.1f s\n", dt)

    nfail == 0 || error("$nfail file(s) disagree with flux.py:read_flx")
    println("\nPASS: read_flx agrees with flux.py:read_flx on all $(length(files)) files.")
end

main()

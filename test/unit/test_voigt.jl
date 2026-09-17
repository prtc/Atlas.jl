# Task T6 (spec 00 Part C): Atlas.Physics.voigt, both modes.
#
# Fidelity is judged ONLY against the Fortran CSV (spec 00 §B.3); Default ONLY
# against exact physics -- here the defining integral, evaluated by a composite
# Gauss-Legendre rule whose panels are clustered on the Lorentz pole so that it
# stays accurate down to a = 0.001. The two modes are compared to each other
# only as a documented sanity check at Kurucz's own stated accuracy, never as an
# acceptance test of either.

using Test
using LinearAlgebra: SymTridiagonal, eigen
using Atlas
using Atlas.Physics: voigt, tabvoigt, map4

const REFDIR = joinpath(@__DIR__, "..", "reference")

"Read `test/reference/voigt_atlas12.csv`, skipping `#` provenance lines and the header."
function read_voigt_reference(path)
    rows = NTuple{3,Float64}[]
    for line in eachline(path)
        s = strip(line)
        (isempty(s) || startswith(s, "#") || startswith(s, "v,")) && continue
        f = split(line, ",")
        push!(rows, (parse(Float64, f[1]), parse(Float64, f[2]), parse(Float64, f[3])))
    end
    return rows
end

# ---------------------------------------------------------------------------
# Exact reference for Default mode: H(v,a) = (a/pi) int exp(-y^2)/((v-y)^2+a^2) dy
# ---------------------------------------------------------------------------

function _gausslegendre(n::Int)
    b = [k / sqrt(4k^2 - 1) for k in 1:n-1]
    E = eigen(SymTridiagonal(zeros(n), b))
    return E.values, 2 .* (E.vectors[1, :] .^ 2)
end

const GLX, GLW = _gausslegendre(200)

function _panel(f, lo, hi)
    c, h = (lo + hi) / 2, (hi - lo) / 2
    s = 0.0
    @inbounds for i in eachindex(GLX)
        s += GLW[i] * f(c + h * GLX[i])
    end
    return h * s
end

"""
    voigt_quadrature(v, a)

`H(v,a) = (a/π) ∫ exp(-y²)/((v-y)² + a²) dy` by composite Gauss-Legendre.
Panel edges are placed at `v ± a·2ᵏ` so the Lorentzian pole is resolved even
when `a` is 1e-3; verified self-consistent to ~1e-14.
"""
function voigt_quadrature(v::Float64, a::Float64)
    f(y) = exp(-y * y) / ((v - y)^2 + a * a)
    bps = Float64[-30.0, -12.0, -6.0, -3.0, 0.0, 3.0, 6.0, 12.0, 30.0, v]
    for m in (1, 2, 4, 8, 16, 32, 64, 128, 256, 1024, 4096)
        push!(bps, v - a * m, v + a * m)
    end
    sort!(bps); unique!(bps)
    tot = 0.0
    for p in 1:length(bps)-1
        tot += _panel(f, bps[p], bps[p+1])
    end
    return a / pi * tot
end

@testset "voigt" begin

    @testset "tables (tabvoigt / map4)" begin
        h0, h1, h2 = tabvoigt(200.0, 2001)
        @test length(h0) == length(h1) == length(h2) == 2001
        # The Fortran COMMON block is REAL*4; the tables must be Float32.
        @test eltype(h0) === Float32
        @test eltype(h1) === Float32
        @test eltype(h2) === Float32
        # H0 = exp(-v^2) on v = (i-1)/200: this is Kurucz's normalization.
        @test h0[1] == 1.0f0
        @test h0[201] ≈ exp(-1.0f0) rtol = 1e-6         # v = 1
        @test h0[2001] ≈ exp(-100.0f0) rtol = 1e-5      # v = 10
        # H2 = H0*(1 - 2 v^2).
        for i in (1, 101, 401, 1001, 2001)
            vv = ((i - 1) / 200)^2
            @test h2[i] ≈ h0[i] * (1 - 2vv) rtol = 1e-5
        end
        # H1 at v = 0 is TABH1(1) exactly -- MAP4's leading interval is linear
        # through the first two points, and v = 0 is the first point.
        @test h1[1] ≈ -1.12838f0 rtol = 1e-6
        # MAP4 reproduces a quadratic exactly on every interior interval (its
        # fits are quadratics, and both the forward and backward parabola are
        # then the same one, so the WT blend is irrelevant) ...
        x = Float64[0.0, 1.0, 2.0, 3.0, 4.0, 5.0]
        g = Float64[2 + 3u - 0.5u^2 for u in x]
        xn = Float64[1.7, 2.5, 3.9]
        @test map4(x, g, xn) ≈ [2 + 3u - 0.5u^2 for u in xn] rtol = 1e-12
        # ... and on the last interval, where label 22 keeps the backward fit.
        @test map4(x, g, [4.4, 4.9]) ≈ [2 + 3u - 0.5u^2 for u in (4.4, 4.9)] rtol = 1e-12
        # ... but NOT on the first interval: Fortran label 30 degenerates to a
        # straight line through XOLD(1), XOLD(2) there. This is Kurucz's choice,
        # it is what shapes H1TAB near v = 0, and it is ported deliberately.
        @test map4(x, g, [0.3])[1] ≈ g[1] + 0.3 * (g[2] - g[1]) rtol = 1e-12
        @test map4(x, g, [0.3])[1] != 2 + 3 * 0.3 - 0.5 * 0.3^2
        # The tabulated points themselves come back, first point included.
        @test map4(x, g, x) ≈ g rtol = 1e-12
    end

    @testset "Fidelity vs Fortran reference CSV" begin
        csv = joinpath(REFDIR, "voigt_atlas12.csv")
        @test isfile(csv)
        rows = read_voigt_reference(csv)
        @test length(rows) == 2406        # 6 values of a x 401 values of v
        # Acceptance (spec 00 Part C, T6): rtol 1e-6 on every row.
        # Measured worst: 6.20e-7 at v = 1.86, a = 1.0 -- set by the CSV's own
        # E16.8 (8 significant digit) formatting, not by the Float32 tables.
        # The 1e-5 fallback the spec allows for REAL*4 was not needed.
        worst = 0.0
        worstrow = rows[1]
        for (v, a, h) in rows
            j = voigt(v, a, Fidelity())
            @test j ≈ h rtol = 1e-6
            e = abs(j - h) / abs(h)
            if e > worst
                worst = e
                worstrow = (v, a, h)
            end
        end
        @test worst < 1e-6
        @info "voigt Fidelity vs voigt_atlas12.csv" worst_rtol = worst v = worstrow[1] a = worstrow[2]
    end

    @testset "Fidelity regime structure" begin
        # The four regimes of FUNCTION VOIGT are reachable and finite.
        @test voigt(0.0, 0.0, Fidelity()) == 1.0            # H(0,0) = exp(0)
        @test voigt(0.5, 0.01, Fidelity()) > 0              # a < 0.2, v <= 10
        @test voigt(20.0, 0.01, Fidelity()) ≈ 0.5642 * 0.01 / 400 rtol = 1e-12  # label 12
        @test voigt(0.5, 1.0, Fidelity()) > 0               # Harris 5-term
        @test voigt(5.0, 1.0, Fidelity()) > 0               # label 2, a+v > 3.2
        @test voigt(0.0, 200.0, Fidelity()) ≈ 200.0 * 0.79788 / (200.0^2 * 1.4142) rtol = 1e-12  # a > 100
        # Even in v (the port takes abs(v); the Fortran assumes v >= 0).
        for (v, a) in ((0.7, 0.05), (1.3, 0.5), (4.0, 2.0))
            @test voigt(-v, a, Fidelity()) == voigt(v, a, Fidelity())
        end
        # Kurucz's index rounding: IV = V*200 + 1.5 puts v and v+1/400 on the
        # same table entry, so the Fidelity profile is a staircase in v.
        @test voigt(1.0, 0.01, Fidelity()) == voigt(1.0 + 1 / 400 - 1e-9, 0.01, Fidelity())
    end

    @testset "Default vs the defining integral" begin
        vs = [0.0, 0.1, 0.25, 0.5, 0.75, 1.0, 1.5, 2.0, 3.0, 6.0]
        as = [0.001, 0.01, 0.1, 0.5, 1.0, 3.0]
        worst = 0.0
        npts = 0
        for v in vs, a in as
            ref = voigt_quadrature(v, a)
            j = voigt(v, a, Default())
            @test j ≈ ref rtol = 1e-10
            worst = max(worst, abs(j - ref) / abs(ref))
            npts += 1
        end
        @test npts == 60
        @info "voigt Default vs quadrature" points = npts worst_rtol = worst
    end

    @testset "Default analytic properties" begin
        # Exactly even in v.
        for (v, a) in ((0.3, 0.01), (1.0, 0.2), (2.5, 1.0), (5.0, 3.0))
            @test voigt(-v, a, Default()) == voigt(v, a, Default())
        end
        # a -> 0 Gaussian limit, in Kurucz's normalization H(v,0) = exp(-v^2).
        for v in (0.0, 0.5, 1.0, 2.0, 3.0)
            @test voigt(v, 0.0, Default()) ≈ exp(-v^2) rtol = 1e-14
            @test voigt(v, 1e-9, Default()) ≈ exp(-v^2) atol = 1e-8
        end
        @test voigt(0.0, 0.0, Default()) == 1.0
        # v -> infinity Lorentz limit: H -> a/(sqrt(pi) v^2).
        for a in (0.01, 0.1, 1.0)
            @test voigt(60.0, a, Default()) ≈ a / (sqrt(pi) * 3600) rtol = 1e-3
        end
        # Monotone decreasing in v at fixed a.
        for a in (0.01, 0.3, 1.0)
            hs = [voigt(v, a, Default()) for v in 0.0:0.1:5.0]
            @test all(diff(hs) .< 0)
        end
        # The no-mode method is Default (spec 00 §B.3).
        @test voigt(1.3, 0.4) === voigt(1.3, 0.4, Default())
    end

    @testset "the two modes agree to Kurucz's stated accuracy" begin
        # atlas12.for 15025-15026: "100 STEPS PER DOPPLER WIDTH GIVES 2 PER CENT
        # ACCURACY", and ATLAS12 runs at 200 steps. In the line core at small
        # damping -- the regime that sets equivalent widths -- the two modes
        # must agree to a few per cent. Measured worst in this box: 0.53 %.
        worst = 0.0
        for a in (0.001, 0.01, 0.05, 0.1, 0.15), v in 0.0:0.01:2.0
            d = voigt(v, a, Default())
            f = voigt(v, a, Fidelity())
            worst = max(worst, abs(f - d) / d)
        end
        @test worst < 0.03
        @info "voigt Fidelity vs Default, core (v<=2, a<=0.15)" worst_relative = worst
        # Exactly equal where Kurucz's own table is exact: a = 0, v on the grid.
        for v in (0.0, 0.5, 1.0, 2.0)
            @test voigt(v, 0.0, Fidelity()) ≈ voigt(v, 0.0, Default()) rtol = 1e-6
        end
        # NOT asserted, only documented (see workbench-notes/2026-09-17_t6-voigt.md):
        # the largest disagreement is ~13 % near v ~ 1.2, a = 1.4, the far corner
        # of the 5-term Harris box, and there is a ~1 % step across the a = 0.2
        # regime boundary. Those are properties of Kurucz's approximation, not
        # bugs in the port; the Fortran CSV is the only judge of Fidelity.
    end

end

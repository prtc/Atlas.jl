# T2: Atmosphere + .mod reader/writer (spec 00 §B.4).
#
# Acceptance is a round trip against files the Fortran punched: read -> write
# must be byte-identical, and read -> write -> read must give the same numbers.
# The fixtures in test/data/models/ cover the structural variety the sweep over
# all 4,388 grid models found (see that directory's README); the sweep itself is
# test/sweep_grid.jl, run on demand because it reads ~/grids.

using Test
using Atlas
using Atlas.Data: NELEM, ELEM, yabund, abundance_card_values,
                  fmt_f, fmt_e, fmt_i, ncolumns

const MODELS = joinpath(@__DIR__, "data", "models")

const ATLAS9_SUN = joinpath(MODELS, "ap00t5777g44377k1odfnew.dat")
const A12_GIANT  = joinpath(MODELS, "t05000g0.5feh+0.25.mod")
const A12_HOT    = joinpath(MODELS, "t10000g3.5feh+0.00.mod")
const A12_HELIUM = joinpath(MODELS, "t04000g0.5feh-0.65Y0.15.mod")

const ATLAS12_FIXTURES = (A12_GIANT, A12_HOT, A12_HELIUM)
const ALL_FIXTURES = (ATLAS9_SUN, ATLAS12_FIXTURES...)

"Read `path`, write it back to a string, and return that string."
function rewrite(path)
    buf = IOBuffer()
    write_mod(buf, read_mod(path))
    String(take!(buf))
end

@testset "Atmosphere and .mod IO (T2)" begin

    @testset "Fortran edit descriptors" begin
        # Fw.d. d=0 keeps the point, which is how every TEFF card reads.
        @test fmt_f(5777.0, 7, 0) == "  5777."
        @test fmt_f(10000.0, 7, 0) == " 10000."
        @test fmt_f(4.4377, 8, 5) == " 4.43770"
        @test fmt_f(-4.54, 7, 3) == " -4.540"
        @test fmt_f(0.25, 6, 3) == " 0.250"
        @test fmt_f(-0.635, 6, 3) == "-0.635"
        @test fmt_f(1.25, 6, 2) == "  1.25"
        # A value too wide for the field becomes asterisks, as Fortran does.
        @test fmt_f(123456.0, 4, 1) == "****"

        # kP Ew.d with the scale factor Kurucz uses throughout: 1PE...
        @test fmt_e(1.67776525e-3, 15, 8) == " 1.67776525E-03"
        @test fmt_e(0.0, 10, 3) == " 0.000E+00"
        @test fmt_e(5.301e-3, 10, 3) == " 5.301E-03"
        @test fmt_e(2.102e6, 10, 3) == " 2.102E+06"
        @test fmt_e(1.4879, 11, 4) == " 1.4879E+00"
        @test fmt_e(8.3193e-1, 11, 4) == " 8.3193E-01"
        @test fmt_e(-2.5e-3, 10, 3) == "-2.500E-03"

        @test fmt_i(72, 3) == " 72"
        @test fmt_i(1, 2) == " 1"
    end

    @testset "reading the ATLAS9 solar model" begin
        atm = read_mod(ATLAS9_SUN)

        @test atm.teff == 5777.0
        @test atm.logg == 4.4377
        @test occursin("VTURB=1.0 KM/SEC", atm.title)
        @test atm.convection
        @test atm.mixing_length == 1.25
        @test !atm.turbulence
        @test atm.turb == (0.0, 0.0, 0.0, 0.0)
        @test atm.ifop == (1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,0,0,0,0,0)

        # ATLAS9: 10-column deck with VELSND, no ABUNDANCE TABLE block.
        @test atm.velsnd !== nothing
        @test ncolumns(atm) == 10
        @test !atm.has_abundance_table
        @test occursin("VELSND", atm.deck_header)

        @test atm.nrhox == 72
        @test length(atm.rhox) == 72
        @test all(length(v) == 72 for v in (atm.t, atm.p, atm.xne, atm.abross,
                                            atm.accrad, atm.vturb, atm.flxcnv,
                                            atm.vconv, atm.velsnd))

        # First and last deck rows, read straight off the file.
        @test atm.rhox[1]   == 5.85641157e-04
        @test atm.t[1]      == 3650.6
        @test atm.p[1]      == 1.604e+01
        @test atm.xne[1]    == 2.691e+09
        @test atm.abross[1] == 2.277e-04
        @test atm.accrad[1] == 4.614e-02
        @test atm.vturb[1]  == 1.000e+05
        @test atm.flxcnv[1] == 0.0
        @test atm.vconv[1]  == 0.0
        @test atm.velsnd[1] == 6.696e+05

        @test atm.t[72]      == 9971.8
        @test atm.velsnd[72] == 9.134e+05

        @test atm.pradk == 1.4879
        @test atm.iteration == 15

        # rhox is column mass and increases monotonically inward. If this ever
        # reads like an optical depth (starting near 1e-7, say), the reader has
        # regressed to November's tau_ross mistake (§B.6).
        @test issorted(atm.rhox)
        @test atm.rhox[1] < atm.rhox[end]

        # H and He come off the CHANGE card as number fractions, not logs.
        @test atm.abundances.frac_h  == 0.92040
        @test atm.abundances.frac_he == 0.07834
        # SCALE is 1.0 here, so abund is the card value unchanged.
        @test atm.abundances.abund[26] == -4.54
        @test atm.abundances.xrelative[26] == 0.0
    end

    @testset "reading an ATLAS12 model" begin
        atm = read_mod(A12_GIANT)
        @test atm.teff == 5000.0
        @test atm.logg == 0.5
        @test rstrip(atm.title) == "ATLAS12"
        @test atm.ifop == (1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,0,1,0,0,0)

        # ATLAS12: 9-column deck, no VELSND, with an ABUNDANCE TABLE block.
        @test atm.velsnd === nothing
        @test ncolumns(atm) == 9
        @test atm.has_abundance_table
        @test !occursin("VELSND", atm.deck_header)

        @test atm.nrhox == 72
        @test atm.rhox[1] == 1.67776525e-03
        @test atm.t[1] == 2944.9
        @test atm.vturb[1] == 2.010e+05
        @test atm.pradk == 8.3193e-01
        @test atm.iteration == 45

        # The TABLE's two columns for Fe, read at their own precision.
        @test atm.abundances.abund[26] == -4.540
        @test atm.abundances.xrelative[26] == 0.250
        @test atm.abundances.frac_h == 0.919310
        @test atm.abundances.frac_he == 0.079000
    end

    @testset "ABUNDANCE TABLE agrees with the ABUNDANCE CHANGE cards" begin
        # The acceptance test §C/T2 asks for: an ATLAS12 header states the
        # abundances twice, and the two statements must be the same numbers.
        # ATLAS12 punches YABUND = ABUND + XRELATIVE on the CHANGE cards
        # (atlas12.for 2232) and the (ABUND, XRELATIVE) pair in the TABLE, so
        # the cards must equal the table's sum to within half an F7.2 ulp.
        for path in ATLAS12_FIXTURES
            atm = read_mod(path)
            @test atm.has_abundance_table
            cards = abundance_card_values(path)

            # H and He: the card is F8.5, the table F10.6 — same number.
            @test cards[1] ≈ atm.abundances.frac_h atol = 5e-6
            @test cards[2] ≈ atm.abundances.frac_he atol = 5e-6

            nchecked = 0
            for Z in 3:NELEM
                isnan(cards[Z]) && continue
                @test abs(cards[Z] - yabund(atm.abundances, Z)) <= 0.005 + 1e-9
                nchecked += 1
            end
            # Every element must be on a card; a silent gap would make the
            # comparison vacuous.
            @test nchecked == NELEM - 2
        end
    end

    @testset "read -> write is byte-identical" begin
        for path in ALL_FIXTURES
            @test rewrite(path) == read(path, String)
        end
    end

    @testset "read -> write -> read is numerically identical" begin
        for path in ALL_FIXTURES
            a = read_mod(path)
            tmp = tempname()
            try
                write_mod(tmp, a)
                b = read_mod(tmp)

                @test b.teff == a.teff
                @test b.logg == a.logg
                @test b.title == a.title
                @test b.ifop == a.ifop
                @test b.convection == a.convection
                @test b.mixing_length == a.mixing_length
                @test b.turbulence == a.turbulence
                @test b.turb == a.turb
                @test b.nrhox == a.nrhox

                # The deck, exactly — not approximately. The file carries the
                # decimal digits the Fortran printed, so a correct writer emits
                # the same digits and a correct reader parses them back to the
                # same Float64.
                @test b.rhox == a.rhox
                @test b.t == a.t
                @test b.p == a.p
                @test b.xne == a.xne
                @test b.abross == a.abross
                @test b.accrad == a.accrad
                @test b.vturb == a.vturb
                @test b.flxcnv == a.flxcnv
                @test b.vconv == a.vconv
                @test b.velsnd == a.velsnd

                @test b.pradk == a.pradk
                @test b.iteration == a.iteration
                @test b.has_abundance_table == a.has_abundance_table
                @test b.abundances == a.abundances
            finally
                isfile(tmp) && rm(tmp)
            end
        end
    end

    @testset "XRELATIVE recovered past the table's three decimals" begin
        # abund_feh-0.65Y0.15.txt carries ABUNDANCE SCALE 0.23197, so ATLAS12
        # held XRELATIVE = log10(0.23197) = -0.6345682 and printed it as -0.635.
        # Re-adding the printed -0.635 moves about twenty elements across an
        # F7.2 boundary, which is why these 47 models are the only ones in the
        # grid that do not round-trip from the table value alone.
        atm = read_mod(A12_HELIUM)
        x = atm.abundances.xrelative[26]

        # Closer to the truth than the F6.3 the file prints.
        truth = log10(0.23197)
        @test abs(x - truth) < abs(-0.635 - truth)
        @test abs(x - truth) < 5e-4

        # And still consistent with the F6.3 the file prints, so writing the
        # table back reproduces it.
        @test abs(x - (-0.635)) <= 0.0005
        @test fmt_f(x, 6, 3) == "-0.635"

        # Every element shares the one offset here.
        @test all(atm.abundances.xrelative[Z] == x for Z in 3:NELEM)

        # The naive value would have failed the card check; this one passes it.
        cards = abundance_card_values(A12_HELIUM)
        @test any(Z -> abs(atm.abundances.abund[Z] - 0.635 - cards[Z]) > 0.005, 3:NELEM)
        @test all(Z -> abs(yabund(atm.abundances, Z) - cards[Z]) <= 0.005 + 1e-9, 3:NELEM)
    end

    @testset "nrhox comes from the card, never assumed" begin
        # atlas12.for is kw=72 and atlas7v.for is kw=99; the deck card carries
        # the count and the reader must use it. Truncate a fixture's deck and
        # check the reader follows the card rather than a hardcoded 72.
        lines = readlines(A12_GIANT)
        ideck = findfirst(l -> startswith(l, "READ DECK"), lines)
        @test ideck !== nothing
        n = 40
        short = vcat(lines[1:ideck-1],
                     replace(lines[ideck], " 72 " => " $n "),
                     lines[ideck+1 : ideck+n],
                     lines[end-1:end])
        tmp = tempname()
        try
            write(tmp, join(short, "\n") * "\n")
            atm = read_mod(tmp)
            @test atm.nrhox == n
            @test length(atm.rhox) == n
            @test length(atm.t) == n
            @test atm.rhox == read_mod(A12_GIANT).rhox[1:n]
        finally
            isfile(tmp) && rm(tmp)
        end
    end

    @testset "malformed files are rejected, not guessed at" begin
        # §A.5: never skip a line silently.
        tmp = tempname()
        try
            write(tmp, "not a model at all\n" ^ 10)
            @test_throws ArgumentError read_mod(tmp)

            # A header that stops before the deck.
            write(tmp, join(readlines(A12_GIANT)[1:10], "\n") * "\n")
            @test_throws ArgumentError read_mod(tmp)

            # A deck that claims more layers than it has.
            lines = readlines(A12_GIANT)
            ideck = findfirst(l -> startswith(l, "READ DECK"), lines)
            bad = copy(lines)
            bad[ideck] = replace(bad[ideck], " 72 " => " 99 ")
            write(tmp, join(bad, "\n") * "\n")
            @test_throws ArgumentError read_mod(tmp)
        finally
            isfile(tmp) && rm(tmp)
        end
    end

    @testset "element symbols match ATLAS12's DATA ELEM" begin
        @test length(ELEM) == NELEM
        @test ELEM[1] == "H "
        @test ELEM[2] == "He"
        @test ELEM[26] == "Fe"
        @test ELEM[99] == "Es"
        # Kurucz spells element 93 "NP", not "Np" (atlas12.for 1678), and the
        # punched models carry that spelling, so the writer must too.
        @test ELEM[93] == "NP"
        @test occursin("93NP", read(A12_GIANT, String))
    end

    @testset "F7.2 rounding matches gfortran on pleiad" begin
        # test/fortran_drivers/atlas12_modio/ builds a driver that prints the
        # near-tie values from grid_Y through the same F7.2 the punch uses.
        # Reference CSV committed per §A.2.
        csv = joinpath(@__DIR__, "reference", "fmt_f7_2_atlas12.csv")
        if isfile(csv)
            rows = filter(l -> !startswith(l, "#") && !startswith(l, "Z,"),
                          readlines(csv))
            @test !isempty(rows)
            for row in rows
                f = split(row, ",")
                a = parse(Float64, f[2])
                x = parse(Float64, f[3])
                want = strip(f[4])
                @test strip(fmt_f(a + x, 7, 2)) == want
            end
        else
            # The CSV is committed; if it is missing, say so loudly rather than
            # passing quietly.
            @test isfile(csv)
        end
    end

end

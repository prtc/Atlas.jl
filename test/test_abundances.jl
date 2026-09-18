# T3: the human interface to Abundances (spec 00 §B.5, spec 04 §4).
#
# Acceptance (spec 00 Part C, T3, plus the audit note's "For T3" paragraph):
#
#   1. card round trip on every file in ~/calc_stars/xyz/abund_feh*.txt,
#      byte-identical except the flagged hybrid — which in the event is also
#      byte-identical, because the reader stores what the file says; what the
#      hybrid gets instead is the *warning*, which is tested;
#   2. feh, Y, Z, sum_fractions reproduce reference_abundance_cards.csv to 1e-6;
#   3. Abundances(; Y=0.35, feh=+0.25) gives SCALE 1.69364, nx 0.87583, ny 0.12256;
#   4. the vary constraints regenerate the He and Mg cards from their base cards;
#   5. show output reviewed by Paula (a rendering test here; the review is hers).
#
# The reference for 2 and 3 is test/reference/abundances/, produced in the
# 2026-09-17 porch audit by reference_abundances.py from the vendor cards. The
# cards themselves are copied verbatim under test/data/abundances/.

using Test
using Atlas
using Atlas.Data: NELEM, ELEM, SolarTable, mean_metal_weight, total_metal_fraction,
                  _solve_nx_ny_nz_from_YZ, _solve_nx_ny_nz_from_Y_feh,
                  _parse_card, CARD_SUM_WARN_TOL, CARD_SUM_ERROR_TOL

const ABUND_DIR = joinpath(@__DIR__, "data", "abundances")
const REF_CSV   = joinpath(@__DIR__, "reference", "abundances", "reference_abundance_cards.csv")

const SOLAR_CARD = joinpath(ABUND_DIR, "abundances_a+09.txt")
const HYBRID_CARD = joinpath(ABUND_DIR, "abund_feh+0.25Y0.35.txt")

"Every `abund_feh*.txt` card, sorted, as absolute paths."
const CARDS = sort([joinpath(ABUND_DIR, f) for f in readdir(ABUND_DIR)
                    if startswith(f, "abund_feh") && endswith(f, ".txt")])

"The reference CSV as a Vector of NamedTuples, one per card."
const REF_ROWS = let
    lines = [l for l in eachline(REF_CSV) if !startswith(l, "#") && !isempty(strip(l))]
    hdr = split(lines[1], ",")
    [(; (Symbol(hdr[i]) => (i == 1 ? String(f[i]) : parse(Float64, f[i])) for i in eachindex(hdr))...)
     for f in (split(l, ",") for l in lines[2:end])]
end

"Read a card without the normalization warning, for the many places that do not test it."
readcard(p) = read_kurucz_card(p; warn_tol = Inf)

"The card text `ab` writes, at the SCALE it implies."
function cardtext(ab::Abundances)
    io = IOBuffer()
    write_kurucz_card(io, ab; scale = kurucz_card_scale(ab), allow_unnormalized = true)
    String(take!(io))
end

@testset "T3 Abundances (B.5, spec 04 §4)" begin

    # -----------------------------------------------------------------------
    @testset "fixtures are present" begin
        # A test that silently checks nothing is worse than no test; assert the
        # data this file depends on actually exists before relying on it.
        @test length(CARDS) == 25
        @test isfile(SOLAR_CARD)
        @test isfile(REF_CSV)
        @test length(REF_ROWS) == 25
        @test Set(basename.(CARDS)) == Set(r.file for r in REF_ROWS)
    end

    # -----------------------------------------------------------------------
    @testset "element symbols" begin
        @test atomic_number(:H) == 1
        @test atomic_number(:Fe) == 26
        @test atomic_number("Fe") == 26
        @test atomic_number(26) == 26
        @test element_symbol(26) === :Fe
        # Kurucz's spelling of element 93 survives, and the real one is accepted.
        @test element_symbol(93) === :NP
        @test atomic_number(:NP) == 93
        @test atomic_number(:Np) == 93
        @test_throws ArgumentError atomic_number(:Xx)
        @test_throws ArgumentError atomic_number(0)
        @test_throws ArgumentError atomic_number(100)
        # every symbol round-trips
        @test all(atomic_number(element_symbol(Z)) == Z for Z in 1:NELEM if Z != 93)
    end

    # -----------------------------------------------------------------------
    @testset "solar tables ship with citations (spec 04 §4)" begin
        for key in (:Asplund2009, :A09, :GS98, :GrevesseSauval1998)
            t = solar_table(key)
            @test t isa SolarTable
            @test !isempty(t.citation)
            @test !isempty(t.source)
            @test length(t.abund) == NELEM
            @test isnan(t.abund[1]) && isnan(t.abund[2])   # H, He are fractions, not logs
            @test 0.8 < t.frac_h < 1.0
            @test 0.0 < t.frac_he < 0.2
        end
        @test solar_table(:A09) === solar_table(:Asplund2009)
        @test solar_table(:GS98) === solar_table(:GrevesseSauval1998)
        @test occursin("Asplund", solar_citation(:Asplund2009))
        @test occursin("Grevesse", solar_citation(:GS98))
        # An unknown reference is an error, never a silent default (§4 rule 1).
        @test_throws ArgumentError solar_table(:MadeUp2099)
        # passing a table through is allowed, so callers can accept either
        @test solar_table(SOLAR_ASPLUND2009) === SOLAR_ASPLUND2009
    end

    @testset "the shipped tables match the files they were transcribed from" begin
        # The tables are literals in the source; these assertions are what makes
        # them transcriptions rather than assertions of faith.
        sun = readcard(SOLAR_CARD)
        t = SOLAR_ASPLUND2009
        @test t.frac_h == sun.frac_h == 0.92068
        @test t.frac_he == sun.frac_he == 0.07836
        nchecked = 0
        for Z in 3:NELEM
            isnan(sun.yabund[Z]) && continue
            @test t.abund[Z] == sun.yabund[Z]       # solar card has SCALE 1, so card == abund
            nchecked += 1
        end
        @test nchecked == 97

        # GS98 came off the ATLAS9 ODFNEW solar header.
        atm = read_mod(joinpath(@__DIR__, "data", "models", "ap00t5777g44377k1odfnew.dat"))
        g = SOLAR_GREVESSE_SAUVAL1998
        @test g.frac_h == atm.abundances.frac_h == 0.92040
        @test g.frac_he == atm.abundances.frac_he == 0.07834
        nchecked = 0
        for Z in 3:NELEM
            isnan(atm.abundances.yabund[Z]) && continue
            @test g.abund[Z] == atm.abundances.yabund[Z]
            nchecked += 1
        end
        @test nchecked == 97

        # The identification of GS98 per spec 04 §4: A(Fe) = 7.50.
        @test logeps(g, :Fe) ≈ 7.50 atol = 0.005
        # and A09's own A(Fe), which is the -0.036 dex offset in action
        @test logeps(t, :Fe) ≈ 7.50 atol = 0.005
        @test t.abund[26] == -4.54                       # the card value, not A(X)
        @test logeps(t, :Fe) - (t.abund[26] + 12) ≈ 0.0359 atol = 1e-4
    end

    @testset "atomic weights come from the NIST file" begin
        weights = Dict{Int,Float64}()
        for l in eachline(joinpath(ABUND_DIR, "atomic_weights.txt"))
            p = split(l)
            length(p) >= 4 && all(isdigit, p[1]) && (weights[parse(Int, p[1])] = parse(Float64, p[4]))
        end
        nchecked = 0
        for Z in 1:NELEM
            haskey(weights, Z) || continue
            @test ATOMIC_WEIGHT[Z] == weights[Z]
            nchecked += 1
        end
        @test nchecked == 99
        @test length(ATOMIC_WEIGHT) == NELEM
    end

    @testset "derived solar constants match the audit" begin
        # These two are what make the (Y, Z) solve linear; the audit printed them.
        @test mean_metal_weight(SOLAR_ASPLUND2009) ≈ 17.55280 atol = 1e-5
        @test total_metal_fraction(SOLAR_ASPLUND2009) ≈ 0.0009496 atol = 1e-7
    end

    # -----------------------------------------------------------------------
    @testset "card parsing" begin
        scale, vals = _parse_card(read(SOLAR_CARD, String), SOLAR_CARD)
        @test scale == 1.0
        @test length(vals) == 99                 # 1, 2 and 97 metals
        @test vals[1] == 0.92068
        @test vals[2] == 0.07836
        @test vals[26] == -4.54

        # a card with a non-unit scale
        scale2, _ = _parse_card(read(joinpath(ABUND_DIR, "abund_feh-0.65.txt"), String), "x")
        @test scale2 == 0.22362

        # malformed input is rejected, not guessed at
        @test_throws ArgumentError _parse_card("nothing here", "x")
        @test_throws ArgumentError _parse_card("ABUNDANCE SCALE 1.0", "x")             # no CHANGE
        @test_throws ArgumentError _parse_card("ABUNDANCE SCALE 1.0\n ABUNDANCE CHANGE 3 -1.0 3 -2.0", "x")  # dup
        @test_throws ArgumentError _parse_card("ABUNDANCE SCALE -1.0\n ABUNDANCE CHANGE 3 -1.0", "x")        # scale <= 0
        @test_throws ArgumentError _parse_card("ABUNDANCE SCALE 1.0\n ABUNDANCE CHANGE 120 -1.0", "x")       # Z range
        # A punched model header is not an input card, and saying so beats
        # silently reading the half of it that ATLAS12 ignores. Two different
        # markers catch it: an ATLAS12 header has an ABUNDANCE TABLE block, an
        # ATLAS9 one has only the cards plus a READ DECK line.
        @test_throws ArgumentError _parse_card("ABUNDANCE SCALE 1.0\nABUNDANCE TABLE\n", "x")
        @test_throws ArgumentError read_kurucz_card(
            joinpath(@__DIR__, "data", "models", "ap00t5777g44377k1odfnew.dat"))
        @test_throws ArgumentError read_kurucz_card(
            joinpath(@__DIR__, "data", "models", "t05000g0.5feh+0.25.mod"))
    end

    # -----------------------------------------------------------------------
    @testset "card round trip is byte-identical (acceptance 1)" begin
        nident = 0
        for p in CARDS
            ab = readcard(p)
            @test cardtext(ab) == read(p, String)
            cardtext(ab) == read(p, String) && (nident += 1)
        end
        @test nident == 25                      # not vacuous: all 25 compared and all matched

        # read -> write -> read gives the same struct, numerically
        for p in CARDS
            ab = readcard(p)
            tmp = tempname()
            write_kurucz_card(tmp, ab; scale = kurucz_card_scale(ab), allow_unnormalized = true)
            ab2 = read_kurucz_card(tmp; warn_tol = Inf)
            @test ab2 == ab
            rm(tmp)
        end
    end

    # -----------------------------------------------------------------------
    @testset "feh, Y, Z, sum_fractions vs the reference CSV (acceptance 2)" begin
        # Since the porch ruling of 2026-09-18 the reference CSV sums the metal
        # mass per element, as this package does, so all four columns agree to
        # 1e-6 on all 25 cards — including the element-varied ones, which v1 of
        # the script got wrong. The old shortcut is kept as a separate assertion
        # below so the reason survives in the tests.
        worst = Dict(:feh => 0.0, :sum => 0.0, :Y => 0.0, :Z => 0.0)
        nchecked = 0
        for r in REF_ROWS
            ab = readcard(joinpath(ABUND_DIR, r.file))
            X, Yv, Zv = mass_fractions(ab)

            @test feh(ab) ≈ r.feh atol = 1e-6
            @test sum_fractions(ab) ≈ r.sum_fractions atol = 1e-6
            @test Yv ≈ r.Y atol = 1e-6
            @test Zv ≈ r.Z atol = 1e-6

            worst[:feh] = max(worst[:feh], abs(feh(ab) - r.feh))
            worst[:sum] = max(worst[:sum], abs(sum_fractions(ab) - r.sum_fractions))
            worst[:Y] = max(worst[:Y], abs(Yv - r.Y))
            worst[:Z] = max(worst[:Z], abs(Zv - r.Z))

            # X + Y + Z is exactly one by construction, even when the card's
            # number fractions do not sum to one
            @test X + Yv + Zv ≈ 1.0 atol = 1e-12
            nchecked += 1
        end
        @test nchecked == 25                 # not vacuous: every card was compared
        for k in (:feh, :sum, :Y, :Z)
            @test worst[k] < 1e-6
        end
    end

    @testset "why the reference changed: the solar-mean-metal-weight shortcut" begin
        # v1 of reference_abundances.py (2026-09-17) computed the metal mass as
        # nz × mz_⊙ with the solar mean metal weight, instead of summing per
        # element. This testset is the reason, kept executable:
        #
        #   - for a SCALED-SOLAR card the two are identical, because scaling
        #     every metal by one factor leaves their number-weighted mean weight
        #     unchanged. That is why v1 looked right for four years;
        #   - for an ELEMENT-VARIED card they differ, because the varied element
        #     moves the mean weight. Magnesium is heavier than the solar mean, so
        #     a Mg-enhanced card's real Z is larger than the shortcut says.
        #
        # Porch ruling 2026-09-18: per element is correct, v1 was wrong, the CSV
        # was regenerated. If someone reintroduces the shortcut, this fails.
        mz_sun = mean_metal_weight(SOLAR_ASPLUND2009)
        @test mz_sun ≈ 17.55280 atol = 1e-5

        "Z the v1 way: nz × mz_⊙ over the card's own total mass."
        function z_shortcut(ab)
            nz = sum(number_fraction(ab, Z) for Z in 3:NELEM)
            M = ab.frac_h * ATOMIC_WEIGHT[1] + ab.frac_he * ATOMIC_WEIGHT[2] + nz * mz_sun
            nz * mz_sun / M
        end

        "The card's own number-weighted mean metal weight."
        function mz_card(ab)
            num = sum(number_fraction(ab, Z) * ATOMIC_WEIGHT[Z] for Z in 3:NELEM)
            den = sum(number_fraction(ab, Z) for Z in 3:NELEM)
            num / den
        end

        nsolar = 0
        nvaried = 0
        worst_varied = 0.0
        for r in REF_ROWS
            ab = readcard(joinpath(ABUND_DIR, r.file))
            Zv = mass_fractions(ab)[3]
            d = abs(Zv - z_shortcut(ab))
            if occursin("mg", r.file)
                # The varied cards: the shortcut is wrong. How wrong scales with
                # how much metal there is to be wrong about, so at [Fe/H] = -2.00
                # the error is down at 1e-6 — real, but the same size as the
                # card's own printing precision. The assertion that bites is
                # therefore on the mean weight, which is wrong at every node.
                @test mz_card(ab) != mz_sun
                @test d > 1e-7
                occursin("-2.00", r.file) || @test d > 1e-6
                worst_varied = max(worst_varied, d)
                nvaried += 1
            else
                # the scaled-solar cards: the shortcut is exact, to round-off
                @test d < 1e-9
                @test mz_card(ab) ≈ mz_sun atol = 1e-9
                nsolar += 1
            end
        end
        @test nsolar == 15
        @test nvaried == 10

        # the size and direction the porch measured
        @test worst_varied ≈ 7.2e-4 atol = 5e-5
        mgplus = readcard(joinpath(ABUND_DIR, "abund_feh+0.00mg+0.5.txt"))
        @test mz_card(mgplus) ≈ 18.0684 atol = 1e-3       # heavier than the solar mean
        @test mz_card(mgplus) > mz_sun
        @test mass_fractions(mgplus)[3] ≈ 0.014740 atol = 1e-6   # per element (v2, correct)
        @test z_shortcut(mgplus) ≈ 0.014326 atol = 1e-6          # nz × mz_⊙  (v1, wrong)
        # and a Mg-DEPLETED card goes the other way
        mgminus = readcard(joinpath(ABUND_DIR, "abund_feh+0.00mg-0.3.txt"))
        @test mz_card(mgminus) < mz_sun
        @test mass_fractions(mgminus)[3] < z_shortcut(mgminus)
    end

    # -----------------------------------------------------------------------
    @testset "logeps, xh, xfe" begin
        sun = readcard(SOLAR_CARD)
        # the solar card is its own reference, so every [X/H] is zero
        nchecked = 0
        for Z in 3:NELEM
            isnan(sun.yabund[Z]) && continue
            @test xh(sun, Z) ≈ 0.0 atol = 1e-12
            @test xfe(sun, Z) ≈ 0.0 atol = 1e-12
            nchecked += 1
        end
        @test nchecked == 97
        @test logeps(sun, :H) == 12.0
        @test feh(sun) ≈ 0.0 atol = 1e-12

        # trap 1 of §B.5: the card value is log(N/N_total), A(X) is log(N/N_H)
        @test logeps(sun, :Fe) ≈ sun.yabund[26] + 12 - log10(sun.frac_h)
        @test logeps(sun, :Fe) - (sun.yabund[26] + 12) ≈ 0.0359 atol = 1e-4

        # a metal-poor card: every [X/H] equals [Fe/H] because the metals are scaled-solar
        mp = readcard(joinpath(ABUND_DIR, "abund_feh-1.30.txt"))
        f = feh(mp)
        @test f ≈ -1.302741 atol = 1e-6
        nchecked = 0
        for Z in 3:NELEM
            isnan(mp.yabund[Z]) && continue
            mp.abund[Z] <= -19.99 && continue        # Kurucz's floor is not scaled-solar
            @test xh(mp, Z) ≈ f atol = 1e-9
            @test xfe(mp, Z) ≈ 0.0 atol = 1e-9
            nchecked += 1
        end
        @test nchecked > 80

        # the Mg card: exactly one element moved, by exactly the stated amount
        mg = readcard(joinpath(ABUND_DIR, "abund_feh+0.00mg+0.5.txt"))
        @test xfe(mg, :Mg) ≈ 0.5 atol = 1e-9
        for Z in 3:NELEM
            (isnan(mg.yabund[Z]) || Z == 12 || mg.abund[Z] <= -19.99) && continue
            @test xfe(mg, Z) ≈ 0.0 atol = 1e-9
        end

        # an explicit reference overrides the stored one, and a nonsense one throws
        @test feh(mp; reference = :GS98) != feh(mp; reference = :Asplund2009)
        @test_throws ArgumentError feh(mp; reference = :MadeUp2099)
    end

    # -----------------------------------------------------------------------
    @testset "number_fraction and sum_fractions" begin
        sun = readcard(SOLAR_CARD)
        @test number_fraction(sun, 1) == sun.frac_h
        @test number_fraction(sun, 2) == sun.frac_he
        @test number_fraction(sun, :Fe) ≈ 10.0^(-4.54)
        @test sum_fractions(sun) ≈ 0.999990 atol = 1e-6

        # the element-varied cards deliberately do not sum to one (§B.5, hold=:H)
        @test sum_fractions(readcard(joinpath(ABUND_DIR, "abund_feh+0.25mg+0.5.txt"))) > 1.0001
        # and the hybrid is the worst of them
        @test sum_fractions(readcard(HYBRID_CARD)) ≈ 1.000708 atol = 1e-6
    end

    # -----------------------------------------------------------------------
    @testset "normalization policy: warn, error, refuse (§B.5)" begin
        # The measured threshold: every correctly-built card is quiet...
        for p in CARDS
            p == HYBRID_CARD && continue
            @test abs(sum_fractions(readcard(p)) - 1) < CARD_SUM_WARN_TOL
        end
        # ...and the hybrid is not. That is the flag the audit asked for.
        @test abs(sum_fractions(readcard(HYBRID_CARD)) - 1) > CARD_SUM_WARN_TOL
        @test (@test_logs (:warn,) match_mode = :any read_kurucz_card(HYBRID_CARD)) isa Abundances

        # error_tol throws unless the caller says otherwise
        @test_throws ArgumentError read_kurucz_card(HYBRID_CARD; error_tol = 1e-5)
        @test read_kurucz_card(HYBRID_CARD; error_tol = 1e-5, strict = false) isa Abundances

        # the writer refuses an unnormalized card rather than writing it silently.
        # Exercised on several sets, not just the hybrid: the gate is the whole
        # point of the normalization policy, so it should not hang on one file.
        hyb = readcard(HYBRID_CARD)
        @test_throws ArgumentError write_kurucz_card(IOBuffer(), hyb)
        nrefused = 0
        for p in CARDS
            ab = readcard(p)
            if abs(sum_fractions(ab) - 1) > 1e-9
                @test_throws ArgumentError write_kurucz_card(IOBuffer(), ab)
                nrefused += 1
            end
        end
        @test nrefused == 25                     # every grid card trips it; none is exempt
        # a set built by vary under hold=:H is unnormalized by construction
        @test_throws ArgumentError write_kurucz_card(
            IOBuffer(), vary(readcard(SOLAR_CARD), :Mg, 0.5; hold = :H))
        # and one built under hold=:total is not
        @test write_kurucz_card(
            IOBuffer(), vary(readcard(SOLAR_CARD), :Mg, 0.5; hold = :total)) isa Provenance
        # ...and says which fix it applied when told
        pr = write_kurucz_card(IOBuffer(), hyb; allow_unnormalized = true)
        @test occursin("unnormalized", pr.note)
        io = IOBuffer()
        pr2 = write_kurucz_card(io, hyb; renormalize = true)
        @test occursin("renormalized", pr2.note)
        # and renormalizing really does produce a card that sums to one
        tmp = tempname(); write(tmp, String(take!(io)))
        # The division is exact in Float64; the card then prints the metals at
        # F7.2, so re-reading lands within the card format's own precision of
        # one, not at one exactly. 3e-5 is that floor; asserting 1e-7 here would
        # be asserting something the file cannot carry.
        @test sum_fractions(read_kurucz_card(tmp; warn_tol = Inf)) ≈ 1.0 atol = 3e-5
        @test abs(sum_fractions(read_kurucz_card(tmp; warn_tol = Inf)) - 1) <
              abs(sum_fractions(hyb) - 1) / 10          # and it really did improve
        rm(tmp)
        # the two fixes are mutually exclusive
        @test_throws ArgumentError write_kurucz_card(IOBuffer(), hyb;
                                                     renormalize = true, allow_unnormalized = true)
        # a normalized card needs no flag at all
        @test write_kurucz_card(IOBuffer(), Abundances(; feh = 0.0, Y = 0.25)) isa Provenance
    end

    # -----------------------------------------------------------------------
    @testset "constructor: the audit's target numbers (acceptance 3)" begin
        # The audit's consistent replacement for the hybrid card is built from the
        # +0.25 node's ACTUAL [Fe/H] (+0.250510), not the round label — that is
        # where SCALE 1.69364 comes from. See the session note.
        base = readcard(joinpath(ABUND_DIR, "abund_feh+0.25.txt"))
        @test feh(base) ≈ 0.250510 atol = 1e-6
        ab = Abundances(; feh = feh(base), Y = 0.35)
        @test kurucz_card_scale(ab) ≈ 1.69364 atol = 5e-6
        @test ab.frac_h ≈ 0.87583 atol = 5e-6
        @test ab.frac_he ≈ 0.12256 atol = 5e-6
        # it is a consistent card, unlike the hybrid it replaces
        @test sum_fractions(ab) ≈ 1.0 atol = 1e-9
        @test mass_fractions(ab)[2] ≈ 0.35 atol = 2e-5
        @test feh(ab) ≈ feh(base) atol = 1e-6
        # the hybrid it replaces really is off in both respects
        hyb = readcard(HYBRID_CARD)
        @test mass_fractions(hyb)[2] ≈ 0.3469 atol = 1e-4
        @test sum_fractions(hyb) ≈ 1.00071 atol = 1e-5

        # T2's cross-check (its note, Blockers item 2): feh=-0.65, Y=0.15 must give
        # SCALE 0.23197, the number T2 had to reverse-engineer out of a rounded
        # printout. Two independent paths, one answer.
        b65 = readcard(joinpath(ABUND_DIR, "abund_feh-0.65.txt"))
        y15 = readcard(joinpath(ABUND_DIR, "abund_feh-0.65Y0.15.txt"))
        got = Abundances(; feh = feh(y15), Y = 0.15)
        @test kurucz_card_scale(got) ≈ 0.23197 atol = 5e-6
        @test got.frac_h ≈ y15.frac_h atol = 5e-6
        @test got.frac_he ≈ y15.frac_he atol = 5e-6
        # and log10(SCALE) lands inside the interval T2's infer_scale_offset bounds
        @test -0.635 <= log10(kurucz_card_scale(got)) <= -0.6345
    end

    @testset "constructor: plain scaled-solar" begin
        for fehv in (0.0, +0.25, -0.65, -1.30, -2.00)
            ab = Abundances(; feh = fehv)
            @test feh(ab) ≈ fehv atol = 1e-9
            @test kurucz_card_scale(ab) ≈ 10.0^fehv atol = 1e-9
            # without Y, H and He are the solar table's: this is hold=:H semantics
            @test ab.frac_h == SOLAR_ASPLUND2009.frac_h
            @test ab.frac_he == SOLAR_ASPLUND2009.frac_he
            # and so the fractions drift away from one, exactly as the grid cards do
            @test abs(sum_fractions(ab) - 1) < 2e-2
            @test occursin("hold = :H", ab.provenance.note)
        end
        # the [Fe/H]=0 case reproduces the solar card's own fractions
        @test Abundances(; feh = 0.0).frac_h == readcard(SOLAR_CARD).frac_h
    end

    @testset "constructor: per-element offsets" begin
        ab = Abundances(; feh = -1.30, xfe = Dict(:Mg => 0.3, :Ca => -0.2, :Ti => 0.3))
        @test feh(ab) ≈ -1.30 atol = 1e-9
        @test xfe(ab, :Mg) ≈ 0.3 atol = 1e-9
        @test xfe(ab, :Ca) ≈ -0.2 atol = 1e-9
        @test xfe(ab, :Ti) ≈ 0.3 atol = 1e-9
        @test xfe(ab, :Si) ≈ 0.0 atol = 1e-9        # unlisted is solar
        @test xh(ab, :Mg) ≈ -1.0 atol = 1e-9

        # xh spelling gives the same composition by a different route
        ab2 = Abundances(; feh = -1.30, xh = Dict(:Mg => -1.0))
        @test xfe(ab2, :Mg) ≈ 0.3 atol = 1e-9

        # the ways of saying something contradictory are all errors
        @test_throws ArgumentError Abundances(; feh = 0.0, xfe = Dict(:Fe => 0.3))
        @test_throws ArgumentError Abundances(; feh = 0.0, xfe = Dict(:He => 0.3))
        @test_throws ArgumentError Abundances(; feh = 0.0,
                                              xfe = Dict(:Mg => 0.3), xh = Dict(:Mg => 0.3))
        @test_throws ArgumentError Abundances(; Z = 0.017)     # Z without Y
        @test_throws ArgumentError Abundances(; reference = :MadeUp2099)
    end

    @testset "constructor: from (Y, Z), what an isochrone user has" begin
        ab = Abundances(; Y = 0.28, Z = 0.017)
        X, Yv, Zv = mass_fractions(ab)
        @test Yv ≈ 0.28 atol = 1e-6
        @test Zv ≈ 0.017 atol = 1e-5
        @test X + Yv + Zv ≈ 1.0 atol = 1e-12
        @test sum_fractions(ab) ≈ 1.0 atol = 1e-9
        @test occursin("Y = 0.28000", ab.provenance.note)
    end

    @testset "the 3x3 solves agree with each other" begin
        # The two entry points must describe the same physics: solving from
        # (Y, feh) and then re-solving from (Y, the Z that produced) is a fixed point.
        t = SOLAR_ASPLUND2009
        mx, my = ATOMIC_WEIGHT[1], ATOMIC_WEIGHT[2]
        mz = mean_metal_weight(t)
        for (Yv, fehv) in ((0.25, 0.0), (0.35, 0.25), (0.15, -0.65), (0.30, -2.0))
            nx, ny, nz = _solve_nx_ny_nz_from_Y_feh(Yv, fehv, t.frac_h, total_metal_fraction(t), mx, my, mz)
            @test nx + ny + nz ≈ 1.0 atol = 1e-12
            M = nx*mx + ny*my + nz*mz
            @test ny*my/M ≈ Yv atol = 1e-12
            Zv = nz*mz/M
            nx2, ny2, nz2 = _solve_nx_ny_nz_from_YZ(Yv, Zv, mx, my, mz)
            @test nx2 ≈ nx atol = 1e-12
            @test ny2 ≈ ny atol = 1e-12
            @test nz2 ≈ nz atol = 1e-12
        end
    end

    # -----------------------------------------------------------------------
    @testset "vary: the Mg cards, byte for byte (acceptance 4)" begin
        n = 0
        for node in ("+0.00", "+0.25", "-0.65", "-1.30", "-2.00"),
            (suf, d) in (("mg+0.5", 0.5), ("mg-0.3", -0.3))

            base = readcard(joinpath(ABUND_DIR, "abund_feh$node.txt"))
            want = joinpath(ABUND_DIR, "abund_feh$node$suf.txt")
            got = vary(base, :Mg, d; hold = :H)
            @test cardtext(got) == read(want, String)
            cardtext(got) == read(want, String) && (n += 1)
            @test occursin("hold = :H", got.provenance.note)
        end
        @test n == 10                        # all ten compared, all ten matched
    end

    @testset "vary: the He cards, from feh and Y (acceptance 4)" begin
        # The He nodes hold [Fe/H] while moving Y, so the constructor is the
        # primitive, not `vary`. Reconstructed from each card's own [Fe/H], the
        # H and He number fractions come back to the card's five printed digits.
        n = 0
        for node in ("+0.00", "+0.25", "-0.65", "-1.30", "-2.00"), Yv in (0.15, 0.35)
            p = joinpath(ABUND_DIR, "abund_feh$(node)Y$(Yv).txt")
            want = readcard(p)
            got = Abundances(; feh = feh(want), Y = Yv)
            if p == HYBRID_CARD
                # The known hybrid is the one card whose own numbers are mutually
                # inconsistent, so it cannot be reproduced and must not be.
                @test !isapprox(got.frac_h, want.frac_h; atol = 1e-5)
            else
                @test got.frac_h ≈ want.frac_h atol = 1e-5
                @test got.frac_he ≈ want.frac_he atol = 1e-5
                @test mass_fractions(got)[2] ≈ Yv atol = 1e-6
                n += 1
            end
        end
        @test n == 9                         # nine reproduced, the hybrid excluded on purpose
    end

    @testset "vary: the four hold rules do what they say (§B.5)" begin
        base = readcard(SOLAR_CARD)
        bX, bY, bZ = mass_fractions(base)
        bsum = sum_fractions(base)

        # :H — other elements keep N/N_H, the total moves
        h = vary(base, :C, 0.4; hold = :H)
        @test xfe(h, :C) ≈ 0.4 atol = 1e-9
        @test logeps(h, :O) ≈ logeps(base, :O) atol = 1e-12      # oxygen untouched
        @test h.frac_h == base.frac_h
        @test sum_fractions(h) > bsum                             # atoms were added
        @test mass_fractions(h)[3] > bZ

        # :Z — the metal mass fraction is held, the other metals pay for it
        z = vary(base, :C, 0.4; hold = :Z)
        @test mass_fractions(z)[3] ≈ bZ atol = 1e-9
        @test logeps(z, :C) ≈ logeps(base, :C) + 0.4 atol = 1e-9
        @test logeps(z, :O) < logeps(base, :O)                    # everything else scaled down
        @test z.frac_h == base.frac_h                             # H and He untouched
        @test occursin("hold = :Z", z.provenance.note)

        # :total — the card stays normalized, H and He absorb the change
        tt = vary(base, :C, 0.4; hold = :total)
        @test sum_fractions(tt) ≈ 1.0 atol = 1e-12
        @test tt.frac_h != base.frac_h
        @test tt.frac_h / tt.frac_he ≈ base.frac_h / base.frac_he atol = 1e-12  # scaled together
        # A(X) is relative to hydrogen, and :total moved hydrogen, so A(C) shifts
        # by slightly more than 0.4. The card value is what moved by exactly 0.4.
        @test tt.yabund[6] - base.yabund[6] ≈ 0.4 atol = 1e-12
        @test logeps(tt, :C) - logeps(base, :C) ≈ 0.4 atol = 1e-3
        @test logeps(tt, :C) - logeps(base, :C) > 0.4

        # :group — the summed NUMBER fraction of C+N+O is conserved
        g = vary(base, :C, 0.4; hold = :group => (:C, :N, :O))
        before = sum(number_fraction(base, e) for e in (:C, :N, :O))
        after = sum(number_fraction(g, e) for e in (:C, :N, :O))
        @test after ≈ before atol = 1e-15
        @test number_fraction(g, :C) ≈ number_fraction(base, :C) * 10^0.4 atol = 1e-15
        @test number_fraction(g, :N) < number_fraction(base, :N)
        @test number_fraction(g, :O) < number_fraction(base, :O)
        @test logeps(g, :Mg) ≈ logeps(base, :Mg) atol = 1e-12     # outside the group, untouched
        @test occursin("group", g.provenance.note)

        # the four rules really are four different compositions
        cards = unique([cardtext(h), cardtext(z), cardtext(tt), cardtext(g)])
        @test length(cards) == 4

        # and the input was not mutated by any of them
        @test sum_fractions(base) == bsum
        @test mass_fractions(base) == (bX, bY, bZ)
    end

    @testset "vary: the errors" begin
        base = readcard(SOLAR_CARD)
        @test_throws ArgumentError vary(base, :H, 0.1)              # H is not a metal
        @test_throws ArgumentError vary(base, :He, 0.1)
        @test_throws ArgumentError vary(base, :Mg, 0.1; hold = :nonsense)
        @test_throws ArgumentError vary(base, :Mg, 0.1; hold = :group => (:C, :N, :O))  # not a member
        # a shift too large for the group to absorb is refused, not silently clipped
        @test_throws ArgumentError vary(base, :O, 5.0; hold = :group => (:C, :N, :O))
        # an element with no card has nothing to vary
        sparse = Abundances(base.frac_h, base.frac_he,
                            [i == 26 ? -4.54 : NaN for i in 1:NELEM],
                            zeros(NELEM), zeros(NELEM); reference = "Asplund2009")
        @test_throws ArgumentError vary(sparse, :Mg, 0.3)
    end

    @testset "kurucz_card_scale" begin
        # a card straight off disk: the SCALE it states
        @test kurucz_card_scale(readcard(joinpath(ABUND_DIR, "abund_feh-0.65.txt"))) ≈ 0.22362 atol = 1e-9
        @test kurucz_card_scale(readcard(SOLAR_CARD)) == 1.0
        # after vary, the MAJORITY offset — which is what the varied cards on
        # disk are written with, and what makes the round trip above work
        v = vary(readcard(joinpath(ABUND_DIR, "abund_feh+0.25.txt")), :Mg, 0.5; hold = :H)
        @test kurucz_card_scale(v) ≈ 1.77772 atol = 1e-8
        # an empty set is 1.0 rather than an error
        @test kurucz_card_scale(Abundances(0.92, 0.078, fill(NaN, NELEM),
                                           zeros(NELEM), zeros(NELEM))) == 1.0
    end

    # -----------------------------------------------------------------------
    @testset "show and describe (acceptance 5)" begin
        ab = Abundances(; feh = -1.30, xfe = Dict(:Mg => 0.3), Y = 0.35)

        one = sprint(show, ab)
        @test occursin("[Fe/H]", one)
        @test occursin("-1.300", one)
        @test occursin("Asplund2009", one)
        @test length(split(one, "\n")) == 1          # the one-line form really is one line

        full = sprint(show, MIME"text/plain"(), ab)
        @test occursin("Abundances", full)
        @test occursin("reference", full)
        @test occursin("Fe", full)
        @test occursin("Mg", full)
        @test occursin("A(X)", full)
        @test occursin("[X/Fe]", full)
        @test occursin("Σ fractions", full)
        # sorted by Z: hydrogen appears before iron
        @test findfirst("  1  H", full)[1] < findfirst(" 26  Fe", full)[1]
        # the -20.00 floor elements are collapsed, not printed as 80 empty rows
        @test occursin("at Kurucz's floor", full)
        # the collapse is real: fewer lines than one per element
        @test count(==('\n'), full) < 99

        d = sprint(io -> describe(ab; io = io))
        # §4 rule 5: every scale side by side, plus the card and the sum
        for s in ("A(X)", "[X/H]", "[X/Fe]", "mass frac", "number frac",
                  "ABUNDANCE SCALE", "Σ fractions", "citation", "Asplund")
            @test occursin(s, d)
        end
        # describe on the hybrid shows both of its problems at once, which is
        # the claim spec 04 §4 rule 5 makes for it
        dh = sprint(io -> describe(readcard(HYBRID_CARD); io = io))
        @test occursin("1.00070", dh)                       # the sum
        @test occursin("from unity", dh)
        @test occursin("0.34687", dh)                       # Y, not the 0.35 of the filename
        @test !occursin("0.35000", dh)
        @test occursin("ABUNDANCE SCALE", dh)               # and the card is shown, not refused

        # a set with no reference still shows, and says what it cannot compute
        noref = Abundances(0.92068, 0.07836, [i >= 3 ? -5.0 : NaN for i in 1:NELEM],
                           zeros(NELEM), zeros(NELEM))
        s = sprint(show, MIME"text/plain"(), noref)
        @test occursin("no solar reference", s)
        @test !occursin("NaN", sprint(show, noref))
    end

    # -----------------------------------------------------------------------
    @testset "recipes (spec 04 §4)" begin
        r = """
        reference = "Asplund2009"
        [values]
        kind = "xfe"
        Fe = -1.30
        Ca = -0.2
        Mg = 0.3
        Ti = 0.3
        [hydrogen_helium]
        Y = 0.35
        [hold]
        rule = "H"
        """
        ab = parse_recipe(r)
        @test feh(ab) ≈ -1.30 atol = 1e-9
        @test xfe(ab, :Mg) ≈ 0.3 atol = 1e-9
        @test xfe(ab, :Ca) ≈ -0.2 atol = 1e-9
        @test xfe(ab, :Ti) ≈ 0.3 atol = 1e-9
        @test xfe(ab, :Si) ≈ 0.0 atol = 1e-9          # rule 2: unlisted is solar
        @test mass_fractions(ab)[2] ≈ 0.35 atol = 2e-5
        @test occursin("recipe kind = xfe", ab.provenance.note)
        @test occursin("Asplund2009", ab.provenance.note)

        # rule 1: both declarations are required, and their absence is an error.
        # Checked on more than one shape of recipe, and on the message, so that
        # dropping the check cannot pass by failing for an unrelated reason.
        for bad in ("[values]\nkind = \"xfe\"\nFe = 0.0\n",
                    "[values]\nkind = \"xfe\"\nFe = -1.3\nMg = 0.3\n[hydrogen_helium]\nY = 0.3\n",
                    "[values]\nkind = \"logeps\"\nfill = \"reference\"\nFe = 7.0\n")
            @test_throws ArgumentError parse_recipe(bad)
            e = try; parse_recipe(bad); nothing; catch err; err; end
            @test e isa ArgumentError && occursin("reference", e.msg)
        end
        @test_throws ArgumentError parse_recipe("reference = \"Asplund2009\"\n[values]\nFe = 0.0\n")
        e = try
            parse_recipe("reference = \"Asplund2009\"\n[values]\nFe = 0.0\n"); nothing
        catch err; err; end
        @test e isa ArgumentError && occursin("kind", e.msg)
        @test_throws ArgumentError parse_recipe(
            "reference = \"Asplund2009\"\n[values]\nkind = \"nonsense\"\n")
        # rule 3: H and He belong in their own block
        @test_throws ArgumentError parse_recipe(
            "reference = \"Asplund2009\"\n[values]\nkind = \"xfe\"\nHe = 0.1\n")
        # rule 4: a group rule must name its group
        @test_throws ArgumentError parse_recipe(
            "reference = \"Asplund2009\"\n[values]\nkind = \"xfe\"\nFe = 0.0\n[hold]\nrule = \"group\"\n")
        @test_throws ArgumentError parse_recipe(
            "reference = \"Asplund2009\"\n[values]\nkind = \"xfe\"\nFe = 0.0\n[hold]\nrule = \"wat\"\n")

        # rule 2: an absolute kind must be complete, or say fill = "reference"
        @test_throws ArgumentError parse_recipe(
            "reference = \"Asplund2009\"\n[values]\nkind = \"logeps\"\nFe = 7.5\n")
        filled = parse_recipe(
            "reference = \"Asplund2009\"\n[values]\nkind = \"logeps\"\nfill = \"reference\"\nFe = 7.0\n")
        @test logeps(filled, :Fe) ≈ 7.0 atol = 1e-9
        @test logeps(filled, :Mg) ≈ logeps(SOLAR_ASPLUND2009, :Mg) atol = 1e-9

        # a hold rule other than :H really changes the answer
        rz = replace(r, "rule = \"H\"" => "rule = \"Z\"")
        abz = parse_recipe(rz)
        @test occursin("hold = Z", abz.provenance.note)
        @test !isapprox(mass_fractions(abz)[3], mass_fractions(ab)[3]; atol = 1e-9)

        # A group rule needs members that can absorb the shift: moving Mg +0.3
        # against Ca and Ti alone cannot be done (Mg outweighs them), and the
        # code says so rather than silently clipping.
        rg_bad = replace(r, "rule = \"H\"" => "rule = \"group\"\ngroup = [\"Mg\", \"Ca\", \"Ti\"]")
        @test_throws ArgumentError parse_recipe(rg_bad)

        rg = """
        reference = "Asplund2009"
        [values]
        kind = "xfe"
        Fe = -1.30
        N = 0.3
        [hydrogen_helium]
        Y = 0.28
        [hold]
        rule = "group"
        group = ["C", "N", "O"]
        """
        abg = parse_recipe(rg)
        @test occursin("group", abg.provenance.note)
        # the group's summed number fraction is what was conserved
        @test number_fraction(abg, :N) > 0
    end

    @testset "absolute kinds: the partial-list rule (porch, 2026-09-18)" begin
        # Spec 04 §4 rule 2 as the porch settled it:
        #   1. listed elements bind exactly as written;
        #   2. unlisted elements fill from the reference at [X/H] = 0;
        #   3. a declared total binds too — the UNLISTED metals are scaled to it,
        #      never the listed ones.
        # The three named cases, plus the two kinds that were unimplemented.

        @testset "case 1: X, Y, Z only (the isochrone user)" begin
            ab = parse_recipe("""
            reference = "Asplund2009"
            [values]
            kind = "mass_fraction"
            X = 0.703
            Y = 0.280
            Z = 0.017
            """)
            X, Y, Z = mass_fractions(ab)
            # all three totals bind
            @test X ≈ 0.703 atol = 1e-6
            @test Y ≈ 0.280 atol = 1e-6
            @test Z ≈ 0.017 atol = 1e-6
            @test sum_fractions(ab) ≈ 1.0 atol = 1e-9
            # nothing was listed, so every metal is the reference pattern: the
            # composition is scaled-solar and every [X/Fe] is zero
            nchecked = 0
            for Zi in 3:NELEM
                isnan(ab.yabund[Zi]) && continue
                ab.abund[Zi] <= -19.99 && continue
                @test xfe(ab, Zi) ≈ 0.0 atol = 1e-9
                nchecked += 1
            end
            @test nchecked > 80
            # and [Fe/H] is whatever Z = 0.017 implies, not zero
            @test feh(ab) ≈ 0.1292 atol = 1e-3
            @test occursin("mass_fraction", ab.provenance.note)
        end

        @testset "case 2: Z plus one listed metal" begin
            ab = parse_recipe("""
            reference = "Asplund2009"
            [values]
            kind = "mass_fraction"
            Z = 0.017
            Fe = 0.0015
            """)
            X, Y, Z = mass_fractions(ab)
            M = ab.frac_h * ATOMIC_WEIGHT[1] + ab.frac_he * ATOMIC_WEIGHT[2] +
                sum(number_fraction(ab, z) * ATOMIC_WEIGHT[z] for z in 3:NELEM)
            mfe = number_fraction(ab, :Fe) * ATOMIC_WEIGHT[26] / M

            # rule 1: the listed element binds exactly...
            @test mfe ≈ 0.0015 atol = 1e-9
            # rule 3: ...and so does the declared total, at the same time
            @test Z ≈ 0.017 atol = 1e-9
            @test sum_fractions(ab) ≈ 1.0 atol = 1e-9

            # the fill is what moved: the unlisted metals are no longer at
            # [X/Fe] = 0, because iron was pinned and they were scaled
            @test abs(xfe(ab, :Mg)) > 1e-3
            # every unlisted metal moved by the SAME amount — one scale factor,
            # applied to the reference pattern, exactly as rule 3 says
            offs = [xfe(ab, Zi) for Zi in 3:NELEM
                    if !isnan(ab.yabund[Zi]) && ab.abund[Zi] > -19.99 && Zi != 26]
            @test length(offs) > 80
            @test maximum(offs) - minimum(offs) < 1e-9
            @test occursin("declared Z", ab.provenance.note)
        end

        @testset "case 3: no total, one listed metal" begin
            ab = parse_recipe("""
            reference = "Asplund2009"
            [values]
            kind = "logeps"
            fill = "reference"
            Fe = 7.0
            """)
            # rule 1: the listed element binds
            @test logeps(ab, :Fe) ≈ 7.0 atol = 1e-9
            # rule 2: everything unlisted is the reference at [X/H] = 0 —
            # NOT renormalized, NOT scaled to make some total come out
            nchecked = 0
            for Zi in 3:NELEM
                Zi == 26 && continue
                isnan(ab.yabund[Zi]) && continue
                ab.abund[Zi] <= -19.99 && continue
                @test xh(ab, Zi) ≈ 0.0 atol = 1e-9
                nchecked += 1
            end
            @test nchecked == 80          # the 81 non-floor metals, less iron
            # iron alone is displaced, and downward from solar
            @test xh(ab, :Fe) ≈ 7.0 - logeps(SOLAR_ASPLUND2009, :Fe) atol = 1e-9
            @test xh(ab, :Fe) < -0.4
            @test sum_fractions(ab) ≈ 1.0 atol = 1e-9
        end

        @testset "number_fraction binds with no conversion at all" begin
            ab = parse_recipe("""
            reference = "Asplund2009"
            [values]
            kind = "number_fraction"
            fill = "reference"
            Fe = 1.0e-5
            """)
            @test number_fraction(ab, :Fe) ≈ 1.0e-5 atol = 1e-15
            @test xh(ab, :Mg) ≈ 0.0 atol = 1e-9         # rule 2 again
            @test sum_fractions(ab) ≈ 1.0 atol = 1e-9
        end

        @testset "y_number" begin
            # y_number is the helium NUMBER fraction, Y is the MASS fraction
            # (§B.5 trap 2). The solar card states 0.07836 as a number fraction
            # and that is Y = 0.2493 by mass, so the two must not be confused.
            ab = parse_recipe("""
            reference = "Asplund2009"
            [values]
            kind = "xfe"
            Fe = 0.0
            [hydrogen_helium]
            y_number = 0.12120
            """)
            @test ab.frac_he ≈ 0.12120 atol = 1e-5
            @test mass_fractions(ab)[2] ≈ 0.35004 atol = 1e-4
            @test mass_fractions(ab)[2] > ab.frac_he      # He is heavy: mass > number
            @test feh(ab) ≈ 0.0 atol = 1e-9

            # the reference's own number fraction round-trips to its mass fraction
            solar = parse_recipe("""
            reference = "Asplund2009"
            [values]
            kind = "xfe"
            Fe = 0.0
            [hydrogen_helium]
            y_number = 0.07836
            """)
            @test mass_fractions(solar)[2] ≈ 0.2493 atol = 1e-3

            # saying it both ways at once is a contradiction, not a preference
            @test_throws ArgumentError parse_recipe("""
            reference = "Asplund2009"
            [values]
            kind = "xfe"
            Fe = 0.0
            [hydrogen_helium]
            Y = 0.35
            y_number = 0.12120
            """)
            @test_throws ArgumentError parse_recipe("""
            reference = "Asplund2009"
            [values]
            kind = "xfe"
            Fe = 0.0
            [hydrogen_helium]
            y_number = 1.5
            """)
        end

        @testset "Y is yttrium unless the kind makes it a total" begin
            # The one genuinely ambiguous spelling in the format. Under
            # kind = "mass_fraction", X/Y/Z are the totals an isochrone user
            # writes; under every other kind, `Y` is element 39 and nothing else.
            ab = parse_recipe("""
            reference = "Asplund2009"
            [values]
            kind = "xfe"
            Fe = 0.0
            Y = 0.5
            """)
            @test xfe(ab, :Y) ≈ 0.5 atol = 1e-9          # yttrium, Z = 39
            @test atomic_number(:Y) == 39
            @test mass_fractions(ab)[2] ≈ 0.24925 atol = 1e-4   # helium untouched

            # ...and under mass_fraction it is helium's mass fraction
            ab2 = parse_recipe("""
            reference = "Asplund2009"
            [values]
            kind = "mass_fraction"
            X = 0.703
            Y = 0.280
            Z = 0.017
            """)
            @test mass_fractions(ab2)[2] ≈ 0.280 atol = 1e-6
        end

        @testset "the contradictions are reported, not absorbed" begin
            # X + Y + Z that does not sum to one
            @test_throws ArgumentError parse_recipe("""
            reference = "Asplund2009"
            [values]
            kind = "mass_fraction"
            X = 0.70
            Y = 0.28
            Z = 0.10
            """)
            # listed metals alone already exceed the declared total
            @test_throws ArgumentError parse_recipe("""
            reference = "Asplund2009"
            [values]
            kind = "mass_fraction"
            Z = 0.001
            Fe = 0.05
            """)
            # a declared Z under a kind where it is not a mass fraction
            @test_throws ArgumentError parse_recipe("""
            reference = "Asplund2009"
            [values]
            kind = "logeps"
            fill = "reference"
            Z = 0.017
            """)
            # an incomplete absolute list with neither fill nor a total is still
            # an error: rule 2 gives an unlisted element a meaning, but it does
            # not make forgetting ninety elements silent
            @test_throws ArgumentError parse_recipe("""
            reference = "Asplund2009"
            [values]
            kind = "logeps"
            Fe = 7.0
            """)
            # two Y statements that disagree
            @test_throws ArgumentError parse_recipe("""
            reference = "Asplund2009"
            [values]
            kind = "mass_fraction"
            Y = 0.28
            Z = 0.017
            [hydrogen_helium]
            Y = 0.35
            """)
        end

        @testset "describe echoes an absolute recipe (rule 5)" begin
            ab = parse_recipe("""
            reference = "Asplund2009"
            [values]
            kind = "mass_fraction"
            X = 0.703
            Y = 0.280
            Z = 0.017
            """)
            d = sprint(io -> describe(ab; io = io))
            @test occursin("0.70300", d)
            @test occursin("0.28000", d)
            @test occursin("0.017000", d)
            @test occursin("ABUNDANCE SCALE", d)
        end
    end

    @testset "recipe round trip" begin
        ab = Abundances(; feh = -1.30, xfe = Dict(:Mg => 0.3, :Ca => -0.2), Y = 0.35)
        for kind in (:xfe, :xh, :logeps)
            io = IOBuffer()
            write_recipe(io, ab; kind = kind)
            text = String(take!(io))
            @test occursin("reference = \"Asplund2009\"", text)
            @test occursin("kind = \"$kind\"", text)
            back = parse_recipe(text)
            # the composition survives to the precision the file is written at
            @test feh(back) ≈ feh(ab) atol = 1e-4
            @test xfe(back, :Mg) ≈ xfe(ab, :Mg) atol = 1e-4
            @test xfe(back, :Ca) ≈ xfe(ab, :Ca) atol = 1e-4
            @test mass_fractions(back)[2] ≈ mass_fractions(ab)[2] atol = 1e-4
        end

        # the short form omits the solar elements; the full form does not
        short = sprint(io -> write_recipe(io, ab; kind = :xfe))
        full  = sprint(io -> write_recipe(io, ab; kind = :xfe, full = true))
        @test count(==('\n'), full) > count(==('\n'), short)
        @test !occursin("\nSi ", short)
        @test occursin("\nSi ", full)

        # a file on disk, and its provenance
        tmp = tempname() * ".abund.toml"
        write_recipe(tmp, ab)
        back = read_recipe(tmp)
        @test occursin(basename(tmp), back.provenance.source)
        @test !isempty(back.provenance.sha256)
        rm(tmp)

        # a set with no reference cannot be written as a recipe (§4 rule 1)
        noref = Abundances(0.92068, 0.07836, [i >= 3 ? -5.0 : NaN for i in 1:NELEM],
                           zeros(NELEM), zeros(NELEM))
        @test_throws ArgumentError write_recipe(IOBuffer(), noref)
        @test_throws ArgumentError write_recipe(IOBuffer(), ab; kind = :mass_fraction)
        @test_throws ArgumentError write_recipe(IOBuffer(), ab; kind = :nonsense)
    end

    # -----------------------------------------------------------------------
    @testset "T2 is unchanged by T3" begin
        # The .mod reader must still build the same Abundances it did before, and
        # the new accessors must work on what it builds.
        atm = read_mod(joinpath(@__DIR__, "data", "models", "t05000g0.5feh+0.25.mod"))
        ab = atm.abundances
        @test ab isa Abundances
        @test sum_fractions(ab) ≈ 1.0 atol = 1e-3
        @test feh(ab; reference = :Asplund2009) ≈ 0.2505 atol = 1e-3
        @test logeps(ab, :Fe) ≈ 7.75 atol = 0.02
        @test abundance_consistency(ab).nchecked == 97
    end
end

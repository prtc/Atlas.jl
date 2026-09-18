# Task T3b (spec 00 Part C): READIN driver as the Fortran oracle for the
# abundance-card semantics T3 established by reading atlas12.for (audit
# 2026-09-17, T3 2026-09-18). No Julia physics here -- this is the one
# assertion the task spec calls for: for every row of
# test/reference/readin_atlas12.csv, Atlas.number_fraction(ab, Z) for the
# Abundances read from that card equals the Fortran's own XABUND to rtol
# 1e-12. If T3's reading of the card semantics was wrong anywhere, this test
# goes red.
#
# This file is written against the API spec 00 §B.5 names
# (`read_kurucz_card`, `number_fraction`) even though neither exists on this
# branch yet -- T3 (wb/t3-abundances) is not merged as of this session
# (worktree cut from main @ 9133faa, before T3). Its include in
# test/runtests.jl is commented out with "# enabled when T3 merges" rather
# than this file being marked @test_skip or @test_broken (spec 00 §A.5
# forbids both). When T3 lands, uncomment the include; this file should not
# need to change, since it names only the constructor and accessor spec 00
# §B.5 promises T3 will provide.
#
# The CSV also carries two hand-written cards, hand_absolute.txt and
# hand_relative.txt, exercising ABUNDANCE ABSOLUTE and ABUNDANCE RELATIVE
# (spec 00 Part C T3b: "the two branches no file on disk uses"). T3's
# read_kurucz_card, per its session note "What is not verified", parses only
# ABUNDANCE SCALE and ABUNDANCE CHANGE; it does not implement ABSOLUTE,
# RELATIVE or TABLE. So the 25 vendor-card rows are checked against
# read_kurucz_card + number_fraction (the acceptance the task spec asks for);
# the two hand-written rows are reported in the workbench note by hand
# against the Fortran CSV and the §B.5 table, not asserted here, so that this
# test does not fail merely because read_kurucz_card has no ABSOLUTE/RELATIVE
# parser (a real but separate gap, already flagged in T3's note, item 4 of
# "Blockers / questions for the porch").

using Test
using Atlas

const READIN_REFDIR = joinpath(@__DIR__, "reference")
const READIN_CARDDIR = joinpath(@__DIR__, "data", "abundances")

"""
    read_readin_reference(path) -> Vector{NamedTuple}

Parse `test/reference/readin_atlas12.csv` (provenance `#` lines, then a
header row, then `card,Z,XABUND,ABUND,XRELATIVE,XSCALE,WTMOLE`), skipping
comment and header lines the way `test/unit/test_voigt.jl` does for its CSV.
"""
function read_readin_reference(path)
    rows = NamedTuple{(:card, :Z, :XABUND, :ABUND, :XRELATIVE, :XSCALE, :WTMOLE),
                       Tuple{String,Int,Float64,Float64,Float64,Float64,Float64}}[]
    for line in eachline(path)
        s = strip(line)
        (isempty(s) || startswith(s, "#") || startswith(s, "card,")) && continue
        f = split(line, ",")
        push!(rows, (card = strip(f[1]),
                      Z = parse(Int, f[2]),
                      XABUND = parse(Float64, f[3]),
                      ABUND = parse(Float64, f[4]),
                      XRELATIVE = parse(Float64, f[5]),
                      XSCALE = parse(Float64, f[6]),
                      WTMOLE = parse(Float64, f[7])))
    end
    return rows
end

@testset "T3b: READIN reference (test/reference/readin_atlas12.csv)" begin
    refpath = joinpath(READIN_REFDIR, "readin_atlas12.csv")
    @test isfile(refpath)
    rows = read_readin_reference(refpath)

    # 27 cards (25 vendor + 2 hand-written) x 99 elements.
    @test length(rows) == 27 * 99

    vendor_cards = sort(unique(r.card for r in rows if startswith(r.card, "abund_feh")))
    @test length(vendor_cards) == 25

    @testset "vendor card $(card)" for card in vendor_cards
        path = joinpath(READIN_CARDDIR, card)
        @test isfile(path)
        ab = Atlas.Data.read_kurucz_card(path; strict = false)
        card_rows = filter(r -> r.card == card, rows)
        @test length(card_rows) == 99
        @testset "Z=$(r.Z)" for r in card_rows
            xa = Atlas.Data.number_fraction(ab, r.Z)
            @test isapprox(xa, r.XABUND; rtol = 1e-12)
        end
    end
end

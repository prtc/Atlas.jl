# Atlas.jl test suite.
#
# Protocol (spec 00 §A.2, §A.5): no Julia physics function exists before a
# Fortran-generated reference CSV for it exists in test/reference/, and no test
# is marked @test_skip or @test_broken to get green.
#
# This file replaces the November 2025 suite, which included unit/ and
# integration/ tests of the superseded src/Synthe/ draft. Those files are still
# in the repo and in git history; they are not run, because the code they test
# is not part of the Atlas package.

using Test
using Atlas

@testset "Atlas" begin

    @testset "package loads" begin
        @test isdefined(Main, :Atlas)
        @test Atlas isa Module
    end

    @testset "submodules exist (B.1)" begin
        for sub in (:Data, :Physics, :Synthe, :Atlas12)
            @test isdefined(Atlas, sub)
            @test getfield(Atlas, sub) isa Module
        end
    end

    @testset "Mode dispatch types (B.3)" begin
        @test isdefined(Atlas.Data, :Mode)
        @test Atlas.Mode isa Type
        @test isabstracttype(Atlas.Mode)

        @test Atlas.Fidelity <: Atlas.Mode
        @test Atlas.Default  <: Atlas.Mode
        @test isconcretetype(Atlas.Fidelity)
        @test isconcretetype(Atlas.Default)

        # They are singletons, so `f(x, ::Fidelity)` costs nothing to call.
        @test Atlas.Fidelity() isa Atlas.Mode
        @test Atlas.Default()  isa Atlas.Mode
        @test Atlas.Fidelity() === Atlas.Fidelity()

        # Fidelity and Default are distinct; never judged against each other.
        @test Atlas.Fidelity !== Atlas.Default
    end

    @testset "Provenance (B.4)" begin
        @test isdefined(Atlas.Data, :Provenance)

        p = Atlas.Provenance("a/file.mod", "deadbeef", "2026-09-17",
                             "ATLAS12 pleiad gfortran 7.x", "a note")
        @test p.source  == "a/file.mod"
        @test p.sha256  == "deadbeef"
        @test p.created == "2026-09-17"
        @test p.code    == "ATLAS12 pleiad gfortran 7.x"
        @test p.note    == "a note"

        # All five fields are Strings, in the order the spec gives them.
        @test fieldnames(Atlas.Provenance) == (:source, :sha256, :created, :code, :note)
        @test all(==(String), fieldtypes(Atlas.Provenance))

        # Keyword constructor: computed data, today's date.
        q = Atlas.Provenance()
        @test q.source == "computed"
        @test q.sha256 == ""
        @test occursin(r"^\d{4}-\d{2}-\d{2}$", q.created)

        r = Atlas.Provenance(source = "test/reference/voigt_atlas12.csv",
                             note   = "kw")
        @test r.source == "test/reference/voigt_atlas12.csv"
        @test r.note   == "kw"
    end

    # T2: Atmosphere + .mod reader/writer (§B.4).
    include("test_atmosphere.jl")

    # T5: Spectrum + .flx.gz reader/writer (§B.4).
    include("test_spectrum.jl")
    # T4a: LineList + gfall reader/writer, and the air/vacuum conversion (§B.4).
    include("test_linelist.jl")
    # T3: the human interface to Abundances (§B.5, spec 04 §4).
    include("test_abundances.jl")

    # Physics, one file per Fortran routine (spec 00 §A.3).
    include("unit/test_voigt.jl")      # T6

    # T3b: READIN driver, the Fortran oracle for T3's abundance-card
    # semantics (spec 00 Part C). Needs Atlas.Data.read_kurucz_card and
    # Atlas.Data.number_fraction, which are T3 (wb/t3-abundances), not
    # merged on this branch as of this session -- see
    # workbench-notes/2026-09-18_t3b-readin-driver.md.
    include("test_readin_reference.jl")   # T3b: Fortran READIN oracle vs number_fraction (enabled at merge, 2026-09-18)

end

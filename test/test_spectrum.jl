# T5 — Spectrum + the legacy SYNTHE `.flx.gz` reader/writer (spec 00 §B.4).
#
# The oracle for the format is the Fortran that writes it,
# `upstream/castelli/source_codes/syntheg/fluxaverage1a_nmtoa.for`, and the
# oracle for the *parse* is `~/calc_stars/pipeline/lib/flux.py:read_flx`, which
# spec 00 T5 names as the acceptance criterion. Agreement with the Python on all
# 4,388 grid fluxes is checked by `test/sweep_flux.jl`, run by hand (it reads
# ~370 MB from ~/grids); what is here is everything that fits in a test suite:
# header parsing, the two conventions that must not be "fixed" (the varying
# range and the trailing zero), and byte-for-byte read→write on the fixtures.
#
# Fixtures: test/data/spectra/, three files, provenance in its README.

using Test
using Atlas
using CodecZlib: GzipDecompressorStream

const SPECDIR  = joinpath(@__DIR__, "data", "spectra")
const SUN      = joinpath(SPECDIR, "sun.flx.gz")
const GIANT    = joinpath(SPECDIR, "t04000g0.5feh+0.00.mod.flx.gz")
const ORDINARY = joinpath(SPECDIR, "t06000g4.5feh+0.00na+0.5.mod.flx.gz")
const FIXTURES = (SUN, GIANT, ORDINARY)

"The file's own bytes, ungzipped — what a byte-for-byte writer test compares to."
function raw_text(path)
    open(path) do io
        read(GzipDecompressorStream(io), String)
    end
end

"Write `s` to a string with the same writer the file form uses."
function written_text(s::Spectrum; scale_note = nothing)
    buf = IOBuffer()
    write_flx(buf, s; scale_note = scale_note)
    String(take!(buf))
end

@testset "Spectrum + .flx.gz (T5)" begin

    @testset "type (B.4)" begin
        @test fieldnames(Spectrum) ==
            (:wavelength, :flux, :continuum, :teff, :logg, :title, :provenance)

        s = Spectrum([300.0, 301.0], [1.0, 2.0]; teff = 5777.0, logg = 4.4377,
                     title = "a title")
        @test length(s) == 2
        @test s.continuum === nothing
        @test s.teff == 5777.0
        @test s.title == "a title"
        @test s.provenance isa Provenance

        # A continuum is allowed and keeps its length.
        c = Spectrum([300.0, 301.0], [1.0, 2.0]; continuum = [3.0, 4.0])
        @test c.continuum == [3.0, 4.0]

        # Mismatched lengths are an error, not a silent truncation.
        @test_throws ArgumentError Spectrum([300.0, 301.0], [1.0])
        @test_throws ArgumentError Spectrum([300.0], [1.0]; continuum = [1.0, 2.0])
    end

    @testset "header parsing" begin
        sun = read_flx(SUN)
        # FORMAT(5X,F7.0,9X,F8.5): "       5777.          4.43770"
        @test sun.teff == 5777.0
        @test sun.logg == 4.4377
        @test sun.title == "ATLAS12"          # trailing blanks of 74A1 stripped
        @test sun.continuum === nothing       # fluxaverage1a never writes AVERCONTIN

        giant = read_flx(GIANT)
        @test giant.teff == 4000.0
        @test giant.logg == 0.5
        @test giant.title == "ATLAS12"

        ordinary = read_flx(ORDINARY)
        @test ordinary.teff == 6000.0
        @test ordinary.logg == 4.5
        @test ordinary.title == "ATLAS12"

        # Every fixture carries the source path and the scale note.
        for p in FIXTURES
            s = read_flx(p)
            @test s.provenance.source == p
            @test occursin("air", s.provenance.note)
        end

        # The porch ruling: the scale is recorded, not converted (see read_flx).
        @test occursin("air (legacy Kurucz convention), not converted",
                       sun.provenance.note)
        @test sun.provenance.source == SUN
    end

    @testset "wavelengths are nm, flux untouched" begin
        sun = read_flx(SUN)
        # 3000 A -> 300 nm; the file's first flux verbatim.
        @test sun.wavelength[1] == 300.0
        @test sun.wavelength[2] == 300.1
        @test sun.flux[1] == 5.632623736702e5
        # last point of this file, 10999 A
        @test sun.wavelength[end] == 1099.9
        # Flux is stored exactly as parsed: no scaling, no unit change.
        @test sun.flux[2] == 3.530201894533e5
    end

    @testset "Å → nm → Å is exact (divide by 10, never × 0.1)" begin
        # Caught by the sweep against flux.py: reading with `w * 0.1` and writing
        # with `/ 0.1` does not round-trip. 2904 A is in the grid and is one of
        # the 1,908 whole Angstrom values in 2000-12000 for which it fails.
        for a in (2904.0, 2909.0, 3000.0, 4567.0, 10999.0, 11509.0)
            @test (a / Atlas.Data.ANGSTROM_PER_NM) * Atlas.Data.ANGSTROM_PER_NM === a
        end
        # Exhaustively, over every whole Angstrom the format can carry.
        @test all(a -> (a / Atlas.Data.ANGSTROM_PER_NM) *
                        Atlas.Data.ANGSTROM_PER_NM === Float64(a), 2000:12000)

        # And on real data: every fixture's wavelengths come back as the exact
        # integers the file states.
        for p in FIXTURES
            s = read_flx(p)
            back = s.wavelength .* Atlas.Data.ANGSTROM_PER_NM
            @test all(x -> x == round(x), back)
        end
    end

    @testset "the range varies by model, at both ends" begin
        # T2b note, 2026-09-17: a reader that hard-codes 3000-10999 or 8000
        # points breaks on the grid. Both families are on disk; these two
        # fixtures are one of each.
        sun   = read_flx(SUN)
        giant = read_flx(GIANT)

        @test length(sun) == 8000
        @test sun.wavelength[1] ≈ 300.0 && sun.wavelength[end] ≈ 1099.9

        @test length(giant) == 8610
        @test giant.wavelength[1] ≈ 290.0 && giant.wavelength[end] ≈ 1150.9

        # Different ranges, so nothing about the grid may be hard-coded.
        @test length(sun) != length(giant)
        @test sun.wavelength[1] != giant.wavelength[1]
        @test sun.wavelength[end] != giant.wavelength[end]

        # 1 A sampling in both (spec 04 §2.3).
        @test all(≈(0.1), diff(sun.wavelength))
        @test all(≈(0.1), diff(giant.wavelength))
    end

    @testset "the last flux value is exactly zero, and is kept" begin
        # fluxaverage1a_nmtoa.for: the DO 200 loop runs I=1,NPTI but K stops
        # advancing at the last completed bin, so AVERHSURF(NPTI) is never
        # assigned. It is an unfilled bin, it is the convention on every file on
        # disk, and spec 00 T5 says explicitly: do not "fix" it.
        for p in FIXTURES
            s = read_flx(p)
            @test s.flux[end] === 0.0
            @test s.flux[end-1] > 0.0        # only the last one
            @test count(==(0.0), s.flux) == 1
        end

        # It must survive the round trip as an exact zero, printed by the
        # 1PE18.12 zero branch as 0.000000000000E+00.
        s = read_flx(SUN)
        text = written_text(s)
        @test endswith(rstrip(text), "0.000000000000E+00")
        @test occursin("10999.0   0.000000000000E+00", text)
    end

    @testset "writer reproduces the fixtures byte for byte" begin
        for p in FIXTURES
            s = read_flx(p)
            @test written_text(s) == raw_text(p)
        end
    end

    @testset "writer: legacy conventions" begin
        s = read_flx(SUN)
        lines = split(written_text(s), "\n")

        # FORMAT(5X,F7.0,9X,F8.5,5X): the trailing 5X emits nothing, so 29 chars.
        @test lines[1] == "       5777.          4.43770"
        @test length(lines[1]) == 29
        # FORMAT(74A1/): 74 columns, then a blank line.
        @test length(lines[2]) == 74
        @test lines[2] == rpad("ATLAS12", 74)
        @test lines[3] == ""
        # FORMAT 335, both column-heading lines, verbatim.
        @test lines[4] == "    Wavelength          Flux"
        @test lines[5] == "     Angstrom  erg/sec/cm2/Angstrom"
        # FORMAT(3X,F9.1,3X,1PE18.12): 33 columns per data line.
        @test lines[6] == "      3000.0   5.632623736702E+05"
        @test all(l -> length(l) == 33, lines[6:end-1])
        @test lines[end] == ""                # the file ends with a newline

        # Angstrom on the way out, so 300 nm prints as 3000.0.
        @test occursin("      3000.0", lines[6])
    end

    @testset "writer: header line 3 carries the scale statement when asked" begin
        # Spec 04 §2.3: a *new* legacy-format file states the wavelength scale on
        # header line 3, which fluxaverage1a leaves blank. Default is blank, so
        # that round-tripping a grid file stays byte-identical.
        s = read_flx(SUN)
        note = "wavelengths: air (legacy Kurucz convention)"
        lines = split(written_text(s; scale_note = note), "\n")
        @test lines[3] == note
        # Everything else is unchanged.
        @test lines[1] == "       5777.          4.43770"
        @test lines[4] == "    Wavelength          Flux"
        @test lines[6] == "      3000.0   5.632623736702E+05"
        # And it is no longer byte-identical to the file, by construction.
        @test written_text(s; scale_note = note) != raw_text(SUN)
    end

    @testset "read → write → read is a fixed point" begin
        for p in FIXTURES
            a = read_flx(p)
            tmp = tempname() * ".flx.gz"
            try
                write_flx(tmp, a)
                b = read_flx(tmp)
                @test b.wavelength == a.wavelength
                @test b.flux == a.flux
                @test b.teff == a.teff
                @test b.logg == a.logg
                @test b.title == a.title
                # F9.1 and 1PE18.12 carry the file's own digits, so the numbers
                # survive exactly, not just to a tolerance.
                @test b.flux[end] === 0.0
            finally
                isfile(tmp) && rm(tmp)
            end
        end
    end

    @testset "uncompressed .flx reads and writes too" begin
        s = read_flx(SUN)
        tmp = tempname() * ".flx"
        try
            write_flx(tmp, s)
            @test read(tmp, String) == raw_text(SUN)   # plain text, not gzip
            b = read_flx(tmp)
            @test b.flux == s.flux
            @test b.wavelength == s.wavelength
        finally
            isfile(tmp) && rm(tmp)
        end
    end

    @testset "the header is exactly five lines" begin
        # FORMATs 3, 334 (which ends in `/`) and 335 (two lines) make five, and
        # flux.py hard-codes `lines[5:]`. The reader survives a wrong count by
        # accident — header line 5 starts with "Angstrom", which fails the
        # numeric test and is skipped anyway — so the count is pinned here
        # rather than left to that accident, because the *writer* and the
        # oracle both depend on it.
        @test Atlas.Data.FLX_NHEADER == 5
        for p in FIXTURES
            lines = split(raw_text(p), "\n")
            @test lines[Atlas.Data.FLX_NHEADER] == "     Angstrom  erg/sec/cm2/Angstrom"
            # The first data line, and nothing before it, is a number pair.
            first_data = lines[Atlas.Data.FLX_NHEADER + 1]
            @test tryparse(Float64, split(first_data)[1]) !== nothing
        end

        # A file whose 5th line *would* parse as data is the case the accident
        # does not cover: with the right count it is header, and is not read.
        tmp = tempname() * ".flx"
        try
            write(tmp, """
                   5777.          4.43770
            ATLAS12
            $("")
                Wavelength          Flux
              1.0  2.0
                  3000.0   1.000000000000E+00
            """)
            s = read_flx(tmp)
            @test length(s) == 1                    # the 1.0 2.0 line is header
            @test s.wavelength == [300.0]
        finally
            isfile(tmp) && rm(tmp)
        end
    end

    @testset "parse rule matches flux.py:read_flx" begin
        # The Python keeps a line when it has >= 2 fields, field 1 parses as a
        # float, and that float is > 0. Everything else is skipped silently.
        # Built here as a synthetic file so the rules are visible.
        body = """
                   5777.          4.43770
        ATLAS12
        $("")
            Wavelength          Flux
             Angstrom  erg/sec/cm2/Angstrom
              3000.0   1.000000000000E+00
              not_a_number   2.000000000000E+00
                 0.0   3.000000000000E+00
              3001.0
              3002.0   4.000000000000E+00

              3003.0   5.000000000000E+00  extra_field
        """
        tmp = tempname() * ".flx"
        try
            write(tmp, body)
            s = read_flx(tmp)
            # kept: 3000, 3002, 3003 (three fields is fine, extra ignored)
            # dropped: non-numeric wavelength, wavelength 0.0, the 1-field line,
            #          and the blank line
            @test s.wavelength ≈ [300.0, 300.2, 300.3]
            @test s.flux == [1.0, 4.0, 5.0]
        finally
            isfile(tmp) && rm(tmp)
        end
    end

    @testset "malformed input" begin
        # A file with nothing but headers reads as an empty spectrum, not an
        # error: that is what the Python does (lines[5:] is empty).
        tmp = tempname() * ".flx"
        try
            write(tmp, "       5777.          4.43770\nATLAS12\n\n a\n b\n")
            s = read_flx(tmp)
            @test length(s) == 0
            @test s.teff == 5777.0
        finally
            isfile(tmp) && rm(tmp)
        end

        # Too few lines to hold a header at all: an error naming the file.
        tmp2 = tempname() * ".flx"
        try
            write(tmp2, "       5777.          4.43770\nATLAS12\n")
            @test_throws ArgumentError read_flx(tmp2)
        finally
            isfile(tmp2) && rm(tmp2)
        end

        # A header line 1 that is not two numbers.
        tmp3 = tempname() * ".flx"
        try
            write(tmp3, "not a header\nATLAS12\n\n a\n b\n  3000.0  1.0E+00\n")
            @test_throws ArgumentError read_flx(tmp3)
        finally
            isfile(tmp3) && rm(tmp3)
        end
    end

    @testset "long titles are truncated to the 74A1 field" begin
        s = Spectrum([300.0], [1.0]; teff = 5777.0, logg = 4.4377,
                     title = "x"^100)
        lines = split(written_text(s), "\n")
        @test length(lines[2]) == 74
        @test lines[2] == "x"^74
    end

end

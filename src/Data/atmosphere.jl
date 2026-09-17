# Atmosphere: the ATLAS model, and the .mod reader/writer (spec 00 §B.4, task T2).
#
# Authority for every format in this file is the Fortran that punched the models
# on pleiad:
#
#   ATLAS12  atlas12.for   576-602   (WRITE 552, 553, 554, 555, 571)
#   ATLAS9   atlas9mem.for 675-697   (WRITE 552, 554, 555, 571)
#   READIN   atlas12.for  1960-2005  (the ABUNDANCE card semantics, FORMAT 851)
#
# The two codes punch an identical header down to the abundance cards. ATLAS12
# then adds an `ABUNDANCE TABLE` block and punches a 9-column deck; ATLAS9 punches
# a 10-column deck with VELSND and no table. `read_mod` accepts both and records
# which it saw, so `write_mod` reproduces it.

"""
    Atmosphere

One ATLAS model atmosphere: exactly what a `.mod` file carries, in the units the
Fortran uses (cgs). Field names are the Fortran's own array names (spec 00 §B.2).

Header fields (`.mod` lines 1-4, punched by atlas12.for FORMAT 552):

- `teff`, `logg`     : K, and log10 of surface gravity in cm s⁻².
- `title`            : the TITLE card, 74 characters as punched.
- `ifop`             : the 20 `OPACITY IFOP` switches.
- `convection`, `mixing_length` : the `CONVECTION ON/OFF` card and l/H.
- `turbulence`, `turb` : the `TURBULENCE ON/OFF` card and
  `(TRBFDG, TRBPOW, TRBSND, TRBCON)`.
- `abundances`       : the `ABUNDANCE SCALE`/`CHANGE` cards, plus ATLAS12's
  `ABUNDANCE TABLE` block when present.

Deck (`READ DECK6 n …`, one row per layer):

- `nrhox`   : number of layers. The models on pleiad all have 72, which is
  `PARAMETER (kw=72)` in atlas12.for, but `atlas7v.for` uses 99 and the card
  carries the count, so nothing here assumes a value.
- `rhox`    : column mass, g cm⁻². **Not** Rosseland optical depth; the November
  2025 reader named this field `tau_ross` and was wrong (§B.6).
- `t`       : K. `p` : gas pressure, dyn cm⁻². `xne` : electron number density,
  cm⁻³. `abross` : Rosseland mean opacity, cm² g⁻¹. `accrad` : radiative
  acceleration. `vturb` : cm s⁻¹. `flxcnv`, `vconv` : convective flux and
  velocity.
- `velsnd`  : sound speed, cm s⁻¹ — ATLAS9 punches it as a tenth column,
  ATLAS12 does not, so it is `nothing` for an ATLAS12 model.

Trailer:

- `pradk`     : `PRADK0`, the `PRADK` card.
- `iteration` : the `n` of `BEGIN … ITERATION n COMPLETED`.

`deck_header` and `has_abundance_table` are the provenance the writer needs in
order to reproduce the file it read; see [`write_mod`](@ref).
"""
struct Atmosphere
    teff::Float64
    logg::Float64
    title::String
    ifop::NTuple{20,Int}
    convection::Bool
    mixing_length::Float64
    turbulence::Bool
    turb::NTuple{4,Float64}
    abundances::Abundances
    nrhox::Int
    rhox::Vector{Float64}
    t::Vector{Float64}
    p::Vector{Float64}
    xne::Vector{Float64}
    abross::Vector{Float64}
    accrad::Vector{Float64}
    vturb::Vector{Float64}
    flxcnv::Vector{Float64}
    vconv::Vector{Float64}
    velsnd::Union{Nothing,Vector{Float64}}
    pradk::Float64
    iteration::Int
    deck_header::String
    has_abundance_table::Bool
    provenance::Provenance
end

"Number of deck columns: 10 when VELSND is present (ATLAS9), 9 otherwise (ATLAS12)."
ncolumns(atm::Atmosphere) = atm.velsnd === nothing ? 9 : 10

"""
    abundance_consistency(atm)

The two statements this model's header makes about its abundances, compared.
See the [`Abundances`](@ref) method for what the fields mean. An ATLAS9 model,
which has no `ABUNDANCE TABLE` block, has nothing to compare and comes back with
`nchecked == 0`.
"""
abundance_consistency(atm::Atmosphere) = abundance_consistency(atm.abundances)

function Base.show(io::IO, ::MIME"text/plain", atm::Atmosphere)
    flavour = atm.velsnd === nothing ? "ATLAS12" : "ATLAS9"
    println(io, "Atmosphere($flavour, $(atm.nrhox) layers)")
    println(io, "  Teff  = ", atm.teff, " K")
    println(io, "  log g = ", atm.logg)
    println(io, "  title = ", repr(rstrip(atm.title)))
    println(io, "  iteration ", atm.iteration, ", PRADK ", atm.pradk)
    print(io,   "  from  ", atm.provenance.source)
end

# ---------------------------------------------------------------------------
# reading
# ---------------------------------------------------------------------------

_f64(s::AbstractString) = parse(Float64, strip(s))
_int(s::AbstractString) = parse(Int, strip(s))

"Substring of `line` over Fortran columns `a:b`, blank-padded if the line is short."
function _cols(line::AbstractString, a::Integer, b::Integer)
    n = lastindex(line)
    b <= n && return line[a:b]
    a > n && return " "^(b - a + 1)
    line[a:n] * " "^(b - n)
end

"""
    read_mod(path) -> Atmosphere

Read a Kurucz `.mod` model atmosphere, ATLAS9 or ATLAS12 flavour.

Parsing follows the WRITE statements that produced the file rather than
whitespace splitting, because two fields on the `ABUNDANCE TABLE` block run
together whenever the offset is negative (`26Fe -4.540-0.250`) and no amount of
splitting recovers them. The keywords are located by name, the numbers by column,
exactly as `READIN`'s `FORMAT 851` reads them back (atlas12.for 2003).

Sets `rhox` from the first deck column: it is column mass in g cm⁻², not optical
depth.

Errors, with the line number, on anything it does not recognise; it never skips
a line silently.
"""
function read_mod(path::AbstractString)
    lines = readlines(path)
    length(lines) >= 5 ||
        throw(ArgumentError("$path: only $(length(lines)) lines, not a .mod file"))

    # --- line 1: 5HTEFF ,F7.0,9H  GRAVITY,F8.5,1X,A4 -----------------------
    l1 = lines[1]
    startswith(l1, "TEFF ") ||
        throw(ArgumentError("$path:1: expected a TEFF card, got $(repr(l1))"))
    teff = _f64(_cols(l1, 6, 12))
    occursin("GRAVITY", l1) ||
        throw(ArgumentError("$path:1: no GRAVITY on the TEFF card: $(repr(l1))"))
    logg = _f64(_cols(l1, 22, 29))

    # --- line 2: 6HTITLE ,74A1 ---------------------------------------------
    startswith(lines[2], "TITLE") ||
        throw(ArgumentError("$path:2: expected a TITLE card, got $(repr(lines[2]))"))
    title = _cols(lines[2], 7, 80)

    # --- line 3: 13H OPACITY IFOP,20I2 -------------------------------------
    l3 = lines[3]
    occursin("OPACITY IFOP", l3) ||
        throw(ArgumentError("$path:3: expected an OPACITY IFOP card, got $(repr(l3))"))
    ifop = ntuple(k -> _int(_cols(l3, 12 + 2k, 13 + 2k)), 20)

    # --- line 4: 12H CONVECTION,A3,F6.2,12H TURBULENCE,A3,4F6.2 ------------
    l4 = lines[4]
    occursin("CONVECTION", l4) ||
        throw(ArgumentError("$path:4: expected a CONVECTION card, got $(repr(l4))"))
    conv_word = strip(_cols(l4, 13, 15))
    convection = conv_word == "ON"
    convection || conv_word == "OFF" ||
        throw(ArgumentError("$path:4: CONVECTION is neither ON nor OFF: $(repr(conv_word))"))
    mixing_length = _f64(_cols(l4, 16, 21))
    turb_word = strip(_cols(l4, 34, 36))
    turbulence = turb_word == "ON"
    turbulence || turb_word == "OFF" ||
        throw(ArgumentError("$path:4: TURBULENCE is neither ON nor OFF: $(repr(turb_word))"))
    turb = ntuple(k -> _f64(_cols(l4, 31 + 6k, 36 + 6k)), 4)

    # --- lines 5…: the abundance cards, then optionally the table ----------
    ab, has_table, i = _read_abundance_block(lines, 5, path)

    # --- READ DECK6 --------------------------------------------------------
    i <= length(lines) && startswith(lines[i], "READ DECK") ||
        throw(ArgumentError("$path:$i: expected a READ DECK card, got " *
                            repr(i <= length(lines) ? lines[i] : "<eof>")))
    deck_header = lines[i]
    nrhox = _int(_cols(deck_header, 11, 13))
    nrhox > 0 || throw(ArgumentError("$path:$i: deck says $nrhox layers"))
    nvelsnd = occursin("VELSND", deck_header)
    ncol = nvelsnd ? 10 : 9
    i += 1

    rhox   = Vector{Float64}(undef, nrhox)
    t      = Vector{Float64}(undef, nrhox)
    p      = Vector{Float64}(undef, nrhox)
    xne    = Vector{Float64}(undef, nrhox)
    abross = Vector{Float64}(undef, nrhox)
    accrad = Vector{Float64}(undef, nrhox)
    vturb  = Vector{Float64}(undef, nrhox)
    flxcnv = Vector{Float64}(undef, nrhox)
    vconv  = Vector{Float64}(undef, nrhox)
    velsnd = nvelsnd ? Vector{Float64}(undef, nrhox) : nothing

    # 1PE15.8, 0PF9.1, then (ncol-2) fields of 1PE10.3: columns 25..24+10k.
    for j in 1:nrhox
        i + j - 1 <= length(lines) ||
            throw(ArgumentError("$path: deck ended after $(j-1) of $nrhox layers"))
        row = lines[i + j - 1]
        rhox[j] = _f64(_cols(row, 1, 15))
        t[j]    = _f64(_cols(row, 16, 24))
        col(k)  = _f64(_cols(row, 15 + 10k, 24 + 10k))
        p[j]      = col(1)
        xne[j]    = col(2)
        abross[j] = col(3)
        accrad[j] = col(4)
        vturb[j]  = col(5)
        flxcnv[j] = col(6)
        vconv[j]  = col(7)
        nvelsnd && (velsnd[j] = col(8))
    end
    i += nrhox

    # --- PRADK, BEGIN ------------------------------------------------------
    i <= length(lines) && startswith(lines[i], "PRADK") ||
        throw(ArgumentError("$path:$i: expected a PRADK card, got " *
                            repr(i <= length(lines) ? lines[i] : "<eof>")))
    pradk = _f64(_cols(lines[i], 6, 16))
    i += 1

    i <= length(lines) && startswith(lines[i], "BEGIN") ||
        throw(ArgumentError("$path:$i: expected a BEGIN ITERATION card, got " *
                            repr(i <= length(lines) ? lines[i] : "<eof>")))
    iteration = _int(_cols(lines[i], 36, 38))

    Atmosphere(teff, logg, title, ifop, convection, mixing_length, turbulence, turb,
               ab, nrhox, rhox, t, p, xne, abross, accrad, vturb, flxcnv, vconv,
               velsnd, pradk, iteration, deck_header, has_table,
               Provenance(source = String(path),
                          code   = "read_mod (Atlas.Data)",
                          note   = "$ncol-column deck, $nrhox layers" *
                                   (has_table ? ", ABUNDANCE TABLE block" : "")))
end

"""
Read the `ABUNDANCE SCALE`/`CHANGE` cards starting at line `i0`, then the
`ABUNDANCE TABLE` block if ATLAS12 punched one. Returns
`(Abundances, has_table, next_line)`.

Card semantics are READIN's (atlas12.for 800-852):

- `ABUNDANCE SCALE s` sets `xrelative[3:99] = log10(s)`, then `XSCALE = 1`;
- `ABUNDANCE CHANGE 1 v 2 v` sets the H and He *number fractions*;
- `ABUNDANCE CHANGE Z v` for Z ≥ 3 sets `abund[Z] = v` (logged if positive).

**Everything is stored as printed.** The `ABUNDANCE CHANGE` values go to
`yabund`, the TABLE's two columns to `abund` and `xrelative`, and nothing is
derived from anything else. That is deliberate: `READIN` never sees a TABLE block
when reading a model back in, so the printed cards *are* the file's semantics and
the TABLE is a second, lossier statement of the same thing. Where the two
disagree by more than their print precisions allow, the disagreement is real and
is recorded in the provenance note rather than resolved — see
[`abundance_consistency`](@ref).

Note that on a punched model the SCALE field is always `1.00000`: READIN folds
the input card's scale into `XRELATIVE` and sets `XSCALE = 1` (atlas12.for
810-816), and `XSCALE` is what FORMAT 552 prints. The original scale is not
recoverable from the file, only bounded; [`infer_scale_offset`](@ref) is a
diagnostic for that and the reader does not call it.
"""
function _read_abundance_block(lines::Vector{String}, i0::Int, path::AbstractString)
    abund     = fill(0.0, NELEM)
    xrelative = fill(0.0, NELEM)

    i = i0
    # ABUNDANCE SCALE s ABUNDANCE CHANGE 1 x 2 y
    l = lines[i]
    startswith(strip(l), "ABUNDANCE SCALE") ||
        throw(ArgumentError("$path:$i: expected an ABUNDANCE SCALE card, got $(repr(l))"))
    scale = _f64(_cols(l, 17, 25))
    # On a punched model this is always 1.00000, so this sets nothing; it matters
    # only for a hand-written input card, where the TABLE block is absent and the
    # SCALE card is the only statement of the offsets.
    if scale > 0
        xrelative[3:NELEM] .= log10(scale)
    end
    occursin("ABUNDANCE CHANGE", l) ||
        throw(ArgumentError("$path:$i: SCALE card carries no CHANGE fields: $(repr(l))"))
    # 17H ABUNDANCE CHANGE at columns 26-42, then 2(I2,F8.5).
    _int(_cols(l, 43, 44)) == 1 ||
        throw(ArgumentError("$path:$i: first CHANGE field is not element 1: $(repr(l))"))
    frac_h = _f64(_cols(l, 45, 52))
    _int(_cols(l, 53, 54)) == 2 ||
        throw(ArgumentError("$path:$i: second CHANGE field is not element 2: $(repr(l))"))
    frac_he = _f64(_cols(l, 55, 62))
    i += 1

    # ( 17H ABUNDANCE CHANGE, 6(I3,F7.2) ), one card per six elements.
    change = fill(NaN, NELEM)
    while i <= length(lines) && occursin("ABUNDANCE CHANGE", lines[i])
        l = lines[i]
        for k in 0:5
            zs = _cols(l, 18 + 10k, 20 + 10k)
            all(isspace, zs) && continue
            Z = _int(zs)
            1 <= Z <= NELEM ||
                throw(ArgumentError("$path:$i: atomic number $Z out of range"))
            change[Z] = _f64(_cols(l, 21 + 10k, 27 + 10k))
        end
        i += 1
    end
    # Stored as printed. READIN would log a positive value (atlas12.for 823),
    # so that conversion is applied, but nothing else is: no SCALE is undone and
    # no table value is folded in.
    yab = fill(NaN, NELEM)
    for Z in 3:NELEM
        isnan(change[Z]) && continue
        yab[Z] = change[Z] > 0 ? log10(change[Z]) : change[Z]
    end

    has_table = i <= length(lines) && strip(lines[i]) == "ABUNDANCE TABLE"
    if has_table
        i += 1
        # FORMAT(7X,F10.6,10X,F10.6 / (5(I5,A2,F7.3,F6.3))) — atlas12.for 851.
        l = lines[i]
        frac_h  = _f64(_cols(l, 8, 17))
        frac_he = _f64(_cols(l, 28, 37))
        i += 1
        Z = 3
        while Z <= NELEM
            i <= length(lines) ||
                throw(ArgumentError("$path: ABUNDANCE TABLE ended at Z=$(Z-1)"))
            l = lines[i]
            for k in 0:4
                Z > NELEM && break
                base = 20k
                zs = _cols(l, base + 1, base + 5)
                all(isspace, zs) && continue
                Zc = _int(zs)
                Zc == Z ||
                    throw(ArgumentError("$path:$i: ABUNDANCE TABLE out of order: " *
                                        "expected Z=$Z, read Z=$Zc"))
                a = _f64(_cols(l, base + 8, base + 14))
                abund[Z]     = a > 0 ? log10(a) : a
                xrelative[Z] = _f64(_cols(l, base + 15, base + 20))
                Z += 1
            end
            i += 1
        end
    end

    what = has_table ? "ABUNDANCE SCALE/CHANGE cards + ABUNDANCE TABLE block" :
                       "ABUNDANCE SCALE/CHANGE cards only"

    # Build once with a plain note, check the two statements against each other,
    # then rebuild with the verdict recorded. The flag belongs in the
    # provenance because it is a property of the file, not of the numbers.
    ab = Abundances(frac_h, frac_he, yab, abund, xrelative;
                    reference = "",
                    provenance = Provenance(source = String(path),
                                            code = "read_mod (Atlas.Data)",
                                            note = what))
    if has_table
        c = abundance_consistency(ab)
        if c.flagged
            note = string(what,
                "; ABUNDANCE CHANGE cards and ABUNDANCE TABLE disagree by up to ",
                round(c.maxband, digits = 4), " dex over ", c.nchecked,
                " elements, more than F7.2/F6.3 rounding explains",
                " (tolerance ", ABUNDANCE_CONSISTENCY_TOL, ")")
            ab = Abundances(frac_h, frac_he, yab, abund, xrelative;
                            reference = "",
                            provenance = Provenance(source = String(path),
                                                    code = "read_mod (Atlas.Data)",
                                                    note = note))
        end
    end
    return ab, has_table, i
end

"""
    infer_scale_offset(ab) -> Union{Nothing,NamedTuple}

**Diagnostic only. `read_mod` never calls this, and neither should the reader.**

Estimate the shared `XRELATIVE` offset that ATLAS12 actually held, more precisely
than either printed form carries, by treating both as interval constraints and
intersecting them.

Returns `nothing` when the file gives nothing to work with (no TABLE block, or
the elements do not share one offset — an element-varied card). Otherwise
`(; lo, hi, midpoint, printed, nconstraints)`, the band every printed number
agrees on and its midpoint.

**Why this exists, and why it is not used.** A punched model's `ABUNDANCE SCALE`
field is always `1.00000` (READIN folds the input scale into `XRELATIVE` and sets
`XSCALE = 1`, atlas12.for 810-816), so the original scale is nowhere in the file.
The 47 models under `grid_Y/*feh-0.65Y0.15.mod` were built from `ABUNDANCE SCALE
0.23197`, i.e. `XRELATIVE = log10(0.23197) = -0.63456818`, which the TABLE can
only print as `-0.635`. Re-deriving the cards from that printed value moves about
twenty elements by one in the last F7.2 digit.

Intersecting `|x - printed| <= 0.0005` with the 97 constraints
`|abund[Z] + x - yabund[Z]| <= 0.005` pins `x` to a band whose midpoint lands
within about 1.8e-4 dex of `log10(0.23197)`, against 4.3e-4 for the printed
value. That is a good estimate — and it is still an estimate, reconstructing a
number the file does not contain.

The porch decided (2026-09-17) that the reader must not do this: §B.5's
normalization policy is that the Julia side never assumes and never silently
fixes, and what ATLAS12 would *use* if this model were fed back as `fort.3` is
exactly the printed cards, since `READIN` never sees a TABLE block on input. So
`Abundances` stores all three printed values verbatim,
[`abundance_consistency`](@ref) reports where they disagree, and this function
stays here as a labelled inference for whoever wants to ask the question
deliberately.
"""
function infer_scale_offset(ab::Abundances)
    zs = [Z for Z in 3:NELEM
          if !isnan(ab.yabund[Z]) && !(ab.abund[Z] == 0.0 && ab.xrelative[Z] == 0.0)]
    isempty(zs) && return nothing
    printed = ab.xrelative[zs[1]]
    all(Z -> ab.xrelative[Z] == printed, zs) || return nothing   # not one offset

    lo, hi = printed - 0.0005, printed + 0.0005   # half an F6.3 ulp
    for Z in zs
        d = ab.yabund[Z] - ab.abund[Z]
        lo = max(lo, d - 0.005)                   # half an F7.2 ulp
        hi = min(hi, d + 0.005)
    end
    lo <= hi || return nothing                    # constraints inconsistent
    (; lo, hi, midpoint = (lo + hi) / 2, printed, nconstraints = length(zs))
end

"""
    abundance_card_values(path) -> Vector{Float64}

The 99 numbers the `ABUNDANCE SCALE`/`CHANGE` cards of `path` carry, verbatim,
with no SCALE arithmetic applied. Entries 1 and 2 are the H and He number
fractions; Z ≥ 3 are `YABUND(Z) = ABUND(Z) + XRELATIVE(Z)` at the cards' F7.2
precision. `NaN` where no card mentions the element.

This exists so that a test can compare the two independent statements of the
abundances an ATLAS12 header makes — the cards and the `ABUNDANCE TABLE` block —
without going through `Abundances`, which resolves them into one.
"""
function abundance_card_values(path::AbstractString)
    v = fill(NaN, NELEM)
    for l in readlines(path)
        s = strip(l)
        startswith(s, "READ DECK") && break
        if startswith(s, "ABUNDANCE SCALE")
            v[1] = _f64(_cols(l, 45, 52))
            v[2] = _f64(_cols(l, 55, 62))
        elseif startswith(s, "ABUNDANCE CHANGE")
            for k in 0:5
                zs = _cols(l, 18 + 10k, 20 + 10k)
                all(isspace, zs) && continue
                v[_int(zs)] = _f64(_cols(l, 21 + 10k, 27 + 10k))
            end
        end
    end
    v
end

# ---------------------------------------------------------------------------
# writing
# ---------------------------------------------------------------------------

"""
    write_mod(io, atm)
    write_mod(path, atm)

Write `atm` as a Kurucz `.mod` file, reproducing the punch of whichever code
produced it: ATLAS12's 9-column deck plus `ABUNDANCE TABLE` block
(atlas12.for 576-602), or ATLAS9's 10-column deck with VELSND
(atlas9mem.for 675-697). The choice follows the model — `has_abundance_table`,
and whether `velsnd` is present — so that `read_mod` then `write_mod` returns
the bytes it was given.

Every field goes through the Fortran edit descriptor its FORMAT statement names,
quoted beside each line below. Lines end with `\\n`; F and E descriptors are
fixed-width, so a deck row is exactly `15 + 9 + 10(ncol-2)` characters.

The `ABUNDANCE SCALE` field is written as `1.00000` unconditionally, because
that is what ATLAS12 punches: READIN folds the card's scale into `XRELATIVE` and
sets `XSCALE = 1` (atlas12.for 810-816), and `XSCALE` is what FORMAT 552 emits.
"""
function write_mod(io::IO, atm::Atmosphere)
    ab = atm.abundances

    # 552: 5HTEFF ,F7.0,9H  GRAVITY,F8.5,1X,A4
    println(io, "TEFF ", fmt_f(atm.teff, 7, 0), "  GRAVITY", fmt_f(atm.logg, 8, 5), " LTE ")
    # 552: 6HTITLE ,74A1
    println(io, "TITLE ", rpad(atm.title, 74)[1:74])
    # 552: 13H OPACITY IFOP,20I2
    println(io, " OPACITY IFOP", join(fmt_i(k, 2) for k in atm.ifop))
    # 552: 12H CONVECTION,A3,F6.2,12H TURBULENCE,A3,4F6.2
    println(io, " CONVECTION ", rpad(atm.convection ? "ON" : "OFF", 3),
                fmt_f(atm.mixing_length, 6, 2),
                " TURBULENCE ", rpad(atm.turbulence ? "ON" : "OFF", 3),
                join(fmt_f(x, 6, 2) for x in atm.turb))

    # 552: 16HABUNDANCE SCALE ,F9.5,17H ABUNDANCE CHANGE,2(I2,F8.5)
    println(io, "ABUNDANCE SCALE ", fmt_f(1.0, 9, 5), " ABUNDANCE CHANGE",
                fmt_i(1, 2), fmt_f(ab.frac_h, 8, 5),
                fmt_i(2, 2), fmt_f(ab.frac_he, 8, 5))
    # 552: (17H ABUNDANCE CHANGE,6(I3,F7.2)). These come from the stored
    # `yabund`, the values the cards printed, not from re-adding the table's two
    # columns — that sum is a different number wherever the file's two
    # statements disagree (abundance_consistency reports it), and the cards are
    # what READIN would read back.
    Z = 3
    while Z <= NELEM
        parts = String[]
        for _ in 1:6
            Z > NELEM && break
            push!(parts, fmt_i(Z, 3), fmt_f(yabund(ab, Z), 7, 2))
            Z += 1
        end
        println(io, " ABUNDANCE CHANGE", join(parts))
    end

    # 553: ' ABUNDANCE TABLE' / '    1',A2,F10.6,'       2',A2,F10.6
    #                         / (5(I5,A2,F7.3,F6.3))
    if atm.has_abundance_table
        println(io, " ABUNDANCE TABLE")
        println(io, "    1", ELEM[1], fmt_f(ab.frac_h, 10, 6),
                    "       2", ELEM[2], fmt_f(ab.frac_he, 10, 6))
        Z = 3
        while Z <= NELEM
            parts = String[]
            for _ in 1:5
                Z > NELEM && break
                push!(parts, fmt_i(Z, 5), ELEM[Z],
                      fmt_f(ab.abund[Z], 7, 3), fmt_f(ab.xrelative[Z], 6, 3))
                Z += 1
            end
            println(io, join(parts))
        end
    end

    # 554: the deck card, then (1PE15.8,0PF9.1,1P7E10.3), or 1P8E10.3 for ATLAS9.
    println(io, atm.deck_header)
    for j in 1:atm.nrhox
        print(io, fmt_e(atm.rhox[j], 15, 8), fmt_f(atm.t[j], 9, 1))
        for x in (atm.p[j], atm.xne[j], atm.abross[j], atm.accrad[j],
                  atm.vturb[j], atm.flxcnv[j], atm.vconv[j])
            print(io, fmt_e(x, 10, 3))
        end
        atm.velsnd === nothing || print(io, fmt_e(atm.velsnd[j], 10, 3))
        println(io)
    end

    # 555: 5HPRADK,1PE11.4
    println(io, "PRADK", fmt_e(atm.pradk, 11, 4))
    # 571: 5HBEGIN,20X,10HITERATION ,I3,10H COMPLETED
    println(io, "BEGIN", " "^20, "ITERATION ", fmt_i(atm.iteration, 3), " COMPLETED")
    return nothing
end

write_mod(path::AbstractString, atm::Atmosphere) = open(io -> write_mod(io, atm), path, "w")

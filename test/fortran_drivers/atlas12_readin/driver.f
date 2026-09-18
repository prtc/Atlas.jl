C     Reference generator for ATLAS12's READIN card dispatch (atlas12.for
C     1737-2585, extracted verbatim into readin.f) and its fold into XABUND
C     (atlas12.for 2211-2232, inside the same extract, reached from the BEGIN
C     card at label 1500/1510).
C
C     Approach (spec 00 SS B.7, task T3b): link, not extract-only.  READIN
C     shares COMMON state with the rest of ATLAS12 (TEFF, GRAV, RHOX, ELEM,
C     ATMASS, XABUND, ...) and calls FREEFF/FREEFR/IWORDF (free-format card
C     tokenizer, atlas12.for 2594-2789, self-contained, extracted verbatim
C     into freeform.f) and, on branches this driver never takes, TTAUP,
C     INTEG, READMOL, VTURBSTANDARD and DUMMYR.  Those five are stubbed
C     (stubs.f) or extracted verbatim when trivial (dummyr.f) rather than
C     linking the rest of atlas12.for, because atlas12.for line 1 is
C     `PROGRAM ATLAS12` -- a second PROGRAM in the same link is not legal --
C     and pulling in the real TTAUP/INTEG/READMOL would drag in the whole
C     model-iteration machinery this task must not run (spec 00 SS A.7:
C     "do not run ATLAS12 or SYNTHE batches").  No card deck below uses
C     CALCULATE, READ DECK, READ MOLECULES or VTURB, so the stubs' bodies are
C     never executed; they exist only to satisfy the linker.
C
C     BLOCKE (atlas12.for 1620-1681, extracted verbatim into blocke.f) is
C     ATLAS12's own initializer for ABUND, ATMASS, ELEM and XRELATIVE (the
C     Solar Anders & Grevesse 1989 default card baked into the binary before
C     any ABUNDANCE card is read).  CALL BLOCKE before each card resets this
C     state so cards are independent of each other and ATMASS/ELEM are the
C     real atomic weights and symbols, not zeros.
C
C     Driving READIN: MODE=2 ("read a previously calculated model") skips the
C     MODE.EQ.1 completeness check at label 1500 (atlas12.for ~2197-2210)
C     that otherwise CALL EXITs if NUMITS, TEFF or GRAV are unset -- this
C     driver sets none of those, only the abundance cards, because the task
C     is READIN's card dispatch and the XABUND fold, not a model iteration.
C     NRHOX is set to 1 directly via COMMON /RHOX/ before the call, because
C     the XABUND fold loops DO J=1,NRHOX (atlas12.for ~2221) and NRHOX is
C     otherwise left at its COMMON-block zero, which would skip the fold
C     entirely.  RHOX(1) is set to a representative column mass so the
C     driver's contract does not depend on an unset value, though READIN's
C     XABUND fold does not use RHOX itself (only J=1 is populated here).
C
C     Cards are fed as 132-column text records on a scratch unit, ending
C     with a synthetic "BEGIN ITERATION" card, exactly the shape a real
C     fort.3 deck gives READIN (the BEGIN keyword alone is what label 1500
C     dispatches on; IWORDF only reads letters up to the first blank, so
C     "BEGIN" alone is sufficient and matches what a full deck would have
C     before "ITERATION n").
C
C     Output: test/reference/readin_atlas12.csv, one row per (card, Z),
C     Z=1..99, columns XABUND, ABUND, XRELATIVE, XSCALE, WTMOLE (WTMOLE is
C     per-card, repeated on every row of that card for a flat CSV).  REAL*8
C     columns at ES24.16 per spec 00 SS B.7.
      PROGRAM DRVREADIN
      IMPLICIT REAL*8 (A-H,O-Z)
      PARAMETER (kw=72,mion=1006)
      COMMON /ELEM/ABUND(99),ATMASS(99),YABUND(99),ELEM(99)
      CHARACTER*2 ELEM
      COMMON /JUNK/TITLE(74),FREQID(6),WLTE,XSCALE,INPUTDATA
      COMMON /RHOX/RHOX(kw),NRHOX
      COMMON /TEFF/TEFF,GRAV,GLOG
      COMMON /XABUND/XABUND(kw,99),WTMOLE(kw),XRELATIVE(99)
      COMMON /IF/IFCORR,IFPRES,IFSURF,IFSCAT,IFMOL,IFREADLINES
      COMMON /ITER/ ITER,ifprnt(60),ifpnch(60),NUMITS

      CHARACTER*80 CARDFILES(27), LABELS(27)
      CHARACTER*200 DATADIR, PATH
      INTEGER NCARDS, ICF, IZ
      REAL*8 SAVE_XABUND(99), SAVE_ABUND(99), SAVE_XRELATIVE(99)
      REAL*8 SAVE_XSCALE, SAVE_WTMOLE
      REAL*8 DEFAULT_ABUND(99), DEFAULT_XRELATIVE(99)
      REAL*8 DEFAULT_ATMASS(99)
      CHARACTER*2 DEFAULT_ELEM(99)

C     `make decks` (run by `make all` before this binary) copies each of the
C     25 vendor cards plus the 2 hand-written cards into decks/<name> with a
C     trailing "BEGIN" line appended, so this driver reads a complete little
C     deck on unit 5 without ever writing into test/data/abundances/ (the
C     vendor copies must stay byte-identical to ~/calc_stars/xyz/) or into
C     this directory's hand_absolute.txt/hand_relative.txt fixtures.
      DATADIR = 'decks/'

C     The 25 vendor cards (copied read-only from ~/calc_stars/xyz/, T3b
C     session, since T3 is not merged on this branch) plus two hand-written
C     cards exercising the ABSOLUTE and RELATIVE branches, which no file on
C     disk uses (spec 00 Part C T3b).
      NCARDS = 27
      CARDFILES(1)  = 'abund_feh+0.00.txt'
      CARDFILES(2)  = 'abund_feh+0.00mg-0.3.txt'
      CARDFILES(3)  = 'abund_feh+0.00mg+0.5.txt'
      CARDFILES(4)  = 'abund_feh+0.00Y0.15.txt'
      CARDFILES(5)  = 'abund_feh+0.00Y0.35.txt'
      CARDFILES(6)  = 'abund_feh+0.25.txt'
      CARDFILES(7)  = 'abund_feh+0.25mg-0.3.txt'
      CARDFILES(8)  = 'abund_feh+0.25mg+0.5.txt'
      CARDFILES(9)  = 'abund_feh+0.25Y0.15.txt'
      CARDFILES(10) = 'abund_feh+0.25Y0.35.txt'
      CARDFILES(11) = 'abund_feh-0.65.txt'
      CARDFILES(12) = 'abund_feh-0.65mg-0.3.txt'
      CARDFILES(13) = 'abund_feh-0.65mg+0.5.txt'
      CARDFILES(14) = 'abund_feh-0.65Y0.15.txt'
      CARDFILES(15) = 'abund_feh-0.65Y0.35.txt'
      CARDFILES(16) = 'abund_feh-1.30.txt'
      CARDFILES(17) = 'abund_feh-1.30mg-0.3.txt'
      CARDFILES(18) = 'abund_feh-1.30mg+0.5.txt'
      CARDFILES(19) = 'abund_feh-1.30Y0.15.txt'
      CARDFILES(20) = 'abund_feh-1.30Y0.35.txt'
      CARDFILES(21) = 'abund_feh-2.00.txt'
      CARDFILES(22) = 'abund_feh-2.00mg-0.3.txt'
      CARDFILES(23) = 'abund_feh-2.00mg+0.5.txt'
      CARDFILES(24) = 'abund_feh-2.00Y0.15.txt'
      CARDFILES(25) = 'abund_feh-2.00Y0.35.txt'
      CARDFILES(26) = 'hand_absolute.txt'
      CARDFILES(27) = 'hand_relative.txt'
      DO 5 ICF=1,27
    5 LABELS(ICF) = CARDFILES(ICF)

      OPEN(UNIT=20,FILE='readin_atlas12.csv',STATUS='REPLACE')
      WRITE(20,900)
      WRITE(20,901)
      WRITE(20,902)
      WRITE(20,903)
      WRITE(20,904)
      WRITE(20,905)
      WRITE(20,906)
      WRITE(20,907)
      WRITE(20,908)
      WRITE(20,'(A)')
     1  'card,Z,XABUND,ABUND,XRELATIVE,XSCALE,WTMOLE'

C     CALL BLOCKE loads its DATA-initialized ABUND/ATMASS/ELEM/XRELATIVE the
C     first time only: Fortran DATA statements initialize storage once, at
C     program start, and a SUBROUTINE's DATA does not re-execute on a second
C     CALL. This was verified the hard way: hand_relative.txt's Fe entry
C     showed ABUND(26)=-4.40 (hand_absolute.txt's ABSOLUTE value from the
C     card run immediately before it) instead of BLOCKE's own -4.37 default,
C     because the second CALL BLOCKE below was a no-op for ABUND. So BLOCKE
C     is called exactly once here, its result is copied into DEFAULT_*, and
C     every card below is reset by explicit assignment from that copy
C     instead of by calling BLOCKE again.
      CALL BLOCKE
      DO 6 IZ=1,99
        DEFAULT_ABUND(IZ) = ABUND(IZ)
        DEFAULT_XRELATIVE(IZ) = XRELATIVE(IZ)
        DEFAULT_ATMASS(IZ) = ATMASS(IZ)
        DEFAULT_ELEM(IZ) = ELEM(IZ)
    6 CONTINUE

      DO 100 ICF=1,NCARDS
C       Reset to ATLAS12's own compiled-in default (Solar, AG89) before every
C       card, so cards are independent and CHANGE-only cards (which touch
C       only the elements they mention) do not inherit a previous card's
C       state. (Not CALL BLOCKE again -- see the note above.)
        DO 7 IZ=1,99
          ABUND(IZ) = DEFAULT_ABUND(IZ)
          XRELATIVE(IZ) = DEFAULT_XRELATIVE(IZ)
          ATMASS(IZ) = DEFAULT_ATMASS(IZ)
          ELEM(IZ) = DEFAULT_ELEM(IZ)
    7   CONTINUE
        NRHOX = 1
        RHOX(1) = 1.0D-2
        TEFF = 0.
        GRAV = 0.
        NUMITS = 0

C       READIN's very first executable statement is INPUTDATA=5
C       (atlas12.for 1801, readin.f line 65): it always reads its top-level
C       deck from Fortran unit 5, unconditionally, regardless of what the
C       caller sets beforehand. So the only way to feed it a card file is to
C       associate unit 5 with that file before the call (gfortran allows
C       OPEN on unit 5 to redirect it from its default stdin association).
        PATH = TRIM(DATADIR)//TRIM(CARDFILES(ICF))
        OPEN(UNIT=5,FILE=PATH,STATUS='OLD',ACTION='READ')
        CALL READIN(2)
        CLOSE(UNIT=5)

        DO 20 IZ=1,99
          SAVE_XABUND(IZ) = XABUND(1,IZ)
   20   CONTINUE
        DO 21 IZ=1,99
          SAVE_ABUND(IZ) = ABUND(IZ)
          SAVE_XRELATIVE(IZ) = XRELATIVE(IZ)
   21   CONTINUE
        SAVE_XSCALE = XSCALE
        SAVE_WTMOLE = WTMOLE(1)

        DO 30 IZ=1,99
          WRITE(20,910) TRIM(LABELS(ICF)), IZ, SAVE_XABUND(IZ),
     1      SAVE_ABUND(IZ), SAVE_XRELATIVE(IZ), SAVE_XSCALE,
     2      SAVE_WTMOLE
   30   CONTINUE
  100 CONTINUE

      CLOSE(UNIT=20)
      STOP

  900 FORMAT('# routine: READIN card dispatch and XABUND fold')
  901 FORMAT('# file: upstream/castelli/source_codes/atlas12/',
     1  'atlas12.for, SUBROUTINE READIN lines 1737-2585 (verbatim ',
     2  'extract: readin.f); ABUNDANCE branches (label 800) at ',
     3  '1963-2008; XABUND fold (label 1510-1515) at 2210-2232')
  902 FORMAT('# also extracted verbatim: FREEFF/FREEFR/IWORDF ',
     1  '(atlas12.for 2594-2789, freeform.f, free-format card ',
     2  'tokenizer), BLOCKE (atlas12.for 1620-1681, blocke.f, ',
     3  'default Solar AG89 ABUND/ATMASS/ELEM/XRELATIVE), DUMMYR ',
     4  '(atlas12.for 2586-2593, dummyr.f)')
  903 FORMAT('# link-only stubs (never executed by these decks, see ',
     1  'stubs.f): TTAUP, INTEG, READMOL, VTURBSTANDARD')
  904 FORMAT('# driven as: CALL BLOCKE (reset to default card); ',
     1  'NRHOX=1, RHOX(1)=1e-2, TEFF=0, GRAV=0 via COMMON; ',
     2  'CALL READIN(2) reading the named card file on unit 5 as ',
     3  'the whole deck, ending in a BEGIN card')
  905 FORMAT('# MODE=2 (not 1): skips the NUMITS/NRHOX/TEFF/GRAV ',
     1  'completeness CALL EXIT at label 1500 (atlas12.for ~2197), ',
     2  'since this task drives READIN only, not a model iteration ',
     3  '(spec 00 SS A.7)')
  906 FORMAT('# machine: pleiad; compiler: gfortran; flags: ',
     1  '-std=legacy -O0; depth convention: kw=72 (atlas12.for), ',
     2  'only J=1 populated (NRHOX=1)')
  907 FORMAT('# date: 2026-09-18; driver: ',
     1  'test/fortran_drivers/atlas12_readin/driver.f')
  908 FORMAT('# columns: card (source file, or hand_absolute.txt / ',
     1  'hand_relative.txt, see their headers), Z (1-99), XABUND ',
     2  '(COMMON /XABUND/, the number fraction ATLAS12 actually ',
     3  'uses), ABUND (COMMON /ELEM/, log10(N/Ntotal) pre-scaling ',
     4  'for Z>=3), XRELATIVE (COMMON /XABUND/, dex offset), XSCALE ',
     5  '(COMMON /JUNK/, always 1.0 after READIN folds SCALE into ',
     6  'XRELATIVE), WTMOLE (COMMON /XABUND/, per-card mean ',
     7  'molecular weight, repeated on every row of the card)')
  910 FORMAT(A,',',I2,',',ES24.16,',',ES24.16,',',ES24.16,',',
     1  ES24.16,',',ES24.16)
      END

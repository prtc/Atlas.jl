C     Does Julia's F7.2 agree with this machine's gfortran F7.2 on a tie?
C
C     The .mod writer must reproduce ATLAS12's FORMAT 552 byte for byte, so its
C     rounding has to be the rounding gfortran does on pleiad, not whatever
C     Julia's @sprintf happens to do. The eight values below are ABUND from
C     .../grid_Y/t04000g0.5feh-0.65Y0.15.mod plus an offset of exactly -0.635,
C     which puts most of them on or beside an F7.2 tie. They are summed in
C     REAL*8 the way ATLAS12 forms YABUND (atlas12.for 2232) and printed with
C     the F7.2 of the punch (atlas12.for 552).
C
C     NB: these are NOT the strings in that .mod file. The model was built from
C     ABUNDANCE SCALE 0.23197, so ATLAS12's XRELATIVE was log10(0.23197) =
C     -0.63456818, and the file's ABUNDANCE TABLE shows -0.635 only because
C     F6.3 rounds it. Feeding the displayed -0.635 back in shifts about twenty
C     elements by one in the last F7.2 digit. That is a fact about the file
C     format losing precision, not about rounding, and the Julia reader handles
C     it in _refine_xrelative!. This driver answers only the rounding question.
C
C     Writes a CSV with a provenance header; the Julia test reads it.
      PROGRAM FMTPROBE
      IMPLICIT REAL*8 (A-H,O-Z)
      REAL*8 A(8), X
      INTEGER Z(8)
      CHARACTER*7 OUT
      DATA Z /3, 6, 9, 10, 12, 23, 26, 34/
      DATA A /-10.99D0, -3.61D0, -7.48D0, -4.11D0, -4.44D0,
     1        -8.11D0, -4.54D0, -8.70D0/
      X = -0.635D0
      OPEN(UNIT=10, FILE='../../reference/fmt_f7_2_atlas12.csv',
     1     STATUS='UNKNOWN')
      WRITE(10,'(A)') '# routine: F7.2 edit descriptor of FORMAT 552'
      WRITE(10,'(A)') '# file: atlas12.for, FORMAT 552 at line 580'
      WRITE(10,'(A)') '# what: YABUND=ABUND+XRELATIVE REAL*8, then F7.2'
      WRITE(10,'(A)') '# abund values from: grid_Y/'
      WRITE(10,'(A)') '#   t04000g0.5feh-0.65Y0.15.mod; XREL=-0.635'
      WRITE(10,'(A)') '# machine: pleiad'
      WRITE(10,'(A)') '# compiler: gfortran 9.4.0 (Ubuntu 20.04)'
      WRITE(10,'(A)') '# flags: -std=legacy -O2'
      WRITE(10,'(A)') '# driver: atlas12_modio/fmt_probe.f'
      WRITE(10,'(A)') '# date: 2026-09-17'
      WRITE(10,'(A)') '# depth convention: n/a, formatting only'
      WRITE(10,'(A)') 'Z,abund,xrelative,yabund_f7_2'
      DO 10 I = 1, 8
        Y = A(I) + X
        WRITE(OUT,'(F7.2)') Y
        WRITE(10,'(I2,A,F8.3,A,F7.3,A,A7)')
     1    Z(I), ',', A(I), ',', X, ',', OUT
   10 CONTINUE
      CLOSE(10)
      END

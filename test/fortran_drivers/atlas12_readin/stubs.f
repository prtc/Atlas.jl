C     Link-only stubs for the four READIN subroutine calls that this driver's
C     card decks never reach (atlas12.for: TTAUP called from the CALCULATE
C     card branch at label 700/702; INTEG and READMOL from READ DECK6 and
C     READ MOLECULES, labels 1140/1160; VTURBSTANDARD from the VTURB card,
C     label 2900). No test deck below uses CALCULATE, READ DECK, READ
C     MOLECULES or VTURB, so these bodies are never executed; they exist only
C     so the linker can resolve READIN's external references without pulling
C     in the rest of ATLAS12 (which would require its own COMMON-block state
C     and its own PROGRAM ATLAS12, conflicting with this driver's PROGRAM).
C     Argument lists match the real subroutines (atlas12.for 1557, 1241, 2790,
C     5106) so the compiler's argument-count checking (none, under
C     -std=legacy, but this keeps the intent legible) is satisfied either way.
      SUBROUTINE TTAUP(T,TAU,ABSTD,PTOTAL,P,PRAD,PTURB,VTURB,
     1GRAV,NUMTAU)
      IMPLICIT REAL*8 (A-H,O-Z)
      DIMENSION T(1),TAU(1),ABSTD(1),PTOTAL(1),P(1),PRAD(1),PTURB(1),
     1VTURB(1)
      RETURN
      END
      SUBROUTINE INTEG(X,F,FINT,N,START)
      IMPLICIT REAL*8 (A-H,O-Z)
      DIMENSION X(1),F(1),FINT(1)
      RETURN
      END
      SUBROUTINE READMOL
      RETURN
      END
      SUBROUTINE VTURBSTANDARD(VNEW)
      IMPLICIT REAL*8 (A-H,O-Z)
      RETURN
      END
C     MAP1 (an interpolation function called from the CHANGE RHOX and
C     WAVELENGTH branches, neither exercised by these decks) is used as
C     IDUM=MAP1(...) in readin.f; stub it as a FUNCTION returning 0.
      FUNCTION MAP1(XOLD,FOLD,NOLD,XNEW,FNEW,NNEW)
      IMPLICIT REAL*8 (A-H,O-Z)
      DIMENSION XOLD(1),FOLD(1),XNEW(1),FNEW(1)
      MAP1 = 0
      RETURN
      END

C     Reference generator for Kurucz's FUNCTION VACAIR (vacuum -> air, nm).
C     Writes fortran.csv: wl_vac_nm, wl_air_nm, n = wl_vac/wl_air.
C     REAL*8 columns are written ES24.16 per spec 00 B.7.
      PROGRAM DRVVAC
      IMPLICIT NONE
      REAL*8 VACAIR
      EXTERNAL VACAIR
      REAL*8 W, A, RN
      INTEGER I, NW
      PARAMETER (NW=41)
      REAL*8 WLS(NW)
C     A spread over the gfall range: below the 200 nm switch (where the
C     reader does NOT convert, but the function is still defined), through
C     the optical, to the near infrared.  Hydrogen Balmer lines included at
C     their gfall air wavelengths so the test can name them.
      DATA WLS/
     1  100.0000D0, 150.0000D0, 199.9000D0, 200.0000D0, 200.1000D0,
     2  210.0000D0, 250.0000D0, 300.0000D0, 350.0000D0, 393.3663D0,
     3  400.0000D0, 410.1734D0, 430.0000D0, 434.0462D0, 450.0000D0,
     4  486.1323D0, 500.0000D0, 517.2684D0, 550.0000D0, 589.5924D0,
     5  600.0000D0, 630.0000D0, 656.1010D0, 656.2797D0, 670.7760D0,
     6  700.0000D0, 750.0000D0, 800.0000D0, 850.0000D0, 866.2140D0,
     7  900.0000D0, 950.0000D0, 1000.0000D0, 1100.0000D0, 1200.0000D0,
     8  1500.0000D0, 2000.0000D0, 3000.0000D0, 5000.0000D0,
     9  8000.0000D0, 10000.0000D0/

      OPEN(UNIT=7,FILE='fortran.csv',STATUS='UNKNOWN')
      WRITE(7,900)
      WRITE(7,901)
      WRITE(7,902)
      WRITE(7,903)
      WRITE(7,904)
      WRITE(7,905)
      DO 10 I=1,NW
        W = WLS(I)
        A = VACAIR(W)
        RN = W/A
        WRITE(7,910) W, A, RN
   10 CONTINUE
      CLOSE(7)
      STOP
  900 FORMAT('# reference: Kurucz FUNCTION VACAIR, ',
     1 'upstream/castelli/source_codes/syntheg/rpredict.for lines ',
     2 '458-465 (identical copy in rh2ofast.for 196-203 and ',
     3 'synthe/rschwenk.for 214-221)')
  901 FORMAT('# VACAIR(W) = W / (1.0000834213 + ',
     1 '2406030/(1.30D10 - s^2) + 15997/(3.89D9 - s^2)), ',
     2 's = 1e7/W [cm-1], W in nm')
  902 FORMAT('# direction: vacuum -> air.  Air -> vacuum is the ',
     1 'numerical inverse; Kurucz has no closed-form air->vac routine.')
  903 FORMAT('# generated on pleiad, driver ',
     1 'test/fortran_drivers/synthe_vacair/driver.f')
  904 FORMAT('# columns: wl_vac_nm, wl_air_nm, n = wl_vac/wl_air')
  905 FORMAT('wl_vac_nm,wl_air_nm,n')
  910 FORMAT(ES24.16,',',ES24.16,',',ES24.16)
      END

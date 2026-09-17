      PROGRAM DRV
      COMMON /H1TAB/H0TAB(2001),H1TAB(2001),H2TAB(2001)
      CALL TABVOIGT(200.,2001)
      OPEN(10,FILE='fortran.csv',STATUS='REPLACE')
      WRITE(10,'(A)') 'v,a,H'
      DO IA=1,6
        IF(IA.EQ.1) A=0.001
        IF(IA.EQ.2) A=0.01
        IF(IA.EQ.3) A=0.1
        IF(IA.EQ.4) A=0.3
        IF(IA.EQ.5) A=1.0
        IF(IA.EQ.6) A=3.0
        DO IV=0,400
          V=FLOAT(IV)*0.02
          H=VOIGT(V,A)
          WRITE(10,'(F8.3,A,F8.4,A,E16.8)') V,',',A,',',H
        ENDDO
      ENDDO
      CLOSE(10)
      END

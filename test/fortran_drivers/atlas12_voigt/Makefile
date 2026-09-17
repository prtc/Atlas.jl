# Reference generator for Kurucz VOIGT (atlas12.for). The three .f files are verbatim
# extracts of FUNCTION VOIGT, SUBROUTINE TABVOIGT and FUNCTION MAP4 from
# upstream/castelli/source_codes/atlas12/atlas12.for (lines 15994, 15007, 14953).
# Extracted 2026-09-02; re-extract with `make extract` if upstream changes.
FC=gfortran
FFLAGS=-std=legacy -O0
SRC=../../../upstream/castelli/source_codes/atlas12/atlas12.for
all: voigt_atlas12.csv
driver: driver.f voigt.f tabvoigt.f map4.f
	$(FC) $(FFLAGS) -o driver driver.f voigt.f tabvoigt.f map4.f
voigt_atlas12.csv: driver
	./driver && mv fortran.csv voigt_atlas12.csv
extract:
	awk '/^      FUNCTION VOIGT/,/^      END/' $(SRC) > voigt.f
	awk '/^      SUBROUTINE TABVOIGT/,/^      END/' $(SRC) > tabvoigt.f
	awk '/^      FUNCTION MAP4/,/^      END/' $(SRC) > map4.f
install: voigt_atlas12.csv
	cp voigt_atlas12.csv ../../reference/voigt_atlas12.csv
clean:
	rm -f driver fortran.csv voigt_atlas12.csv

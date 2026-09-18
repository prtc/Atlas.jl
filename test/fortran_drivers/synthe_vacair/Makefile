# Reference generator for Kurucz's FUNCTION VACAIR (vacuum -> air wavelength, nm).
#
# vacair.f is a verbatim extract of FUNCTION VACAIR from
# upstream/castelli/source_codes/syntheg/rpredict.for (lines 458-465).
# The same function, character for character in its executable statements,
# also appears in syntheg/rh2ofast.for (196-203), synthe/rh2ofast.for (182-189)
# and synthe/rschwenk.for (214-221).  Extracted 2026-09-18; re-extract with
# `make extract` if upstream changes.
#
# rgfalllinesnew.for does NOT call it: it takes the gfall wavelength as given
# (WLVAC = ABS(WL) + DWL, line 163).  See the session note.
FC=gfortran
FFLAGS=-std=legacy -O0
SRC=../../../upstream/castelli/source_codes/syntheg/rpredict.for

all: vacair_synthe.csv

driver: driver.f vacair.f
	$(FC) $(FFLAGS) -o driver driver.f vacair.f

vacair_synthe.csv: driver
	./driver && mv fortran.csv vacair_synthe.csv

extract:
	awk '/^      FUNCTION VACAIR/,/^      END/' $(SRC) > vacair.f

install: vacair_synthe.csv
	cp vacair_synthe.csv ../../reference/vacair_synthe.csv

clean:
	rm -f driver fortran.csv vacair_synthe.csv

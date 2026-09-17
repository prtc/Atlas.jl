# Driver for the F7.2 edit descriptor of ATLAS12's punch (FORMAT 552).
#
# Conventions per spec 00 §B.7. This one needs no extract: the question is what
# gfortran's formatted output does with a value sitting on an F7.2 tie, so the
# driver is self-contained and only has to be the same compiler on the same
# machine that built the grid.
#
#   make        build and run, producing ../../reference/fmt_f7_2_atlas12.csv
#   make clean  remove the binary and the CSV

FC      = gfortran
FFLAGS  = -std=legacy -O2

all: ../../reference/fmt_f7_2_atlas12.csv

fmt_probe: fmt_probe.f
	$(FC) $(FFLAGS) -o $@ $<

../../reference/fmt_f7_2_atlas12.csv: fmt_probe
	./fmt_probe

# There is nothing to extract from the vendor source for this driver; the target
# exists so that every driver directory answers `make extract`.
extract:
	@echo "nothing to extract: fmt_probe.f is self-contained (see the header)"

clean:
	rm -f fmt_probe ../../reference/fmt_f7_2_atlas12.csv

.PHONY: all extract clean

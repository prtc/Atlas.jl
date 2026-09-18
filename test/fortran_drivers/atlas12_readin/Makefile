# Reference generator for ATLAS12's READIN card dispatch (T3b, spec 00 Part C).
#
# readin.f, freeform.f, blocke.f and dummyr.f are verbatim extracts from
# upstream/castelli/source_codes/atlas12/atlas12.for (see driver.f's header
# for exact line ranges and why each was chosen). stubs.f supplies link-only
# bodies for the four subroutines READIN calls on branches these card decks
# never exercise (CALCULATE, READ DECK, READ MOLECULES, VTURB) — linking the
# real ones would mean linking the rest of atlas12.for, which has its own
# PROGRAM ATLAS12 and would drag in a model iteration this task must not run
# (spec 00 SS A.7).
#
# The 25 vendor cards live in test/data/abundances/ (copied read-only from
# ~/calc_stars/xyz/ for this task, since T3 is not merged on this branch —
# see README.md in that directory). `make decks` copies each one plus the
# two hand-written cards here (hand_absolute.txt, hand_relative.txt) into
# decks/<name>, appending a trailing BEGIN line, without ever writing into
# the vendor-copy directory or the hand-written fixtures themselves.
#
#   make        extract (if not already done) + build + run + decks
#   make extract    re-extract the .f files from upstream (only if it changes)
#   make install     copy the CSV to ../../reference/readin_atlas12.csv
#   make clean       remove the binary, decks/, and the local CSV

FC      = gfortran
FFLAGS  = -std=legacy -O0
SRC     = ../../../upstream/castelli/source_codes/atlas12/atlas12.for
CARDDIR = ../../data/abundances

VENDOR_CARDS := $(wildcard $(CARDDIR)/abund_feh*.txt)
DECKS := $(patsubst $(CARDDIR)/%.txt,decks/%.txt,$(VENDOR_CARDS)) \
         decks/hand_absolute.txt decks/hand_relative.txt

all: readin_atlas12.csv

driver: driver.f readin.f freeform.f blocke.f dummyr.f stubs.f
	$(FC) $(FFLAGS) -o driver driver.f readin.f freeform.f blocke.f \
		dummyr.f stubs.f

decks/%.txt: $(CARDDIR)/%.txt
	@mkdir -p decks
	cp $< $@
	echo 'BEGIN ITERATION  1 COMPLETED' >> $@

decks/hand_absolute.txt: hand_absolute.txt
	@mkdir -p decks
	cp $< $@
	echo 'BEGIN ITERATION  1 COMPLETED' >> $@

decks/hand_relative.txt: hand_relative.txt
	@mkdir -p decks
	cp $< $@
	echo 'BEGIN ITERATION  1 COMPLETED' >> $@

decks: $(DECKS)

readin_atlas12.csv: driver decks
	./driver

extract:
	awk 'NR==1737,NR==2585' $(SRC) > /dev/null; \
	sed -n '1737,2585p' $(SRC) > readin.f; \
	sed -n '2594,2789p' $(SRC) > freeform.f; \
	sed -n '2586,2593p' $(SRC) > dummyr.f; \
	sed -n '1620,1681p' $(SRC) > blocke.f; \
	echo "extracted readin.f freeform.f dummyr.f blocke.f from $(SRC)"

install: readin_atlas12.csv
	cp readin_atlas12.csv ../../reference/readin_atlas12.csv

clean:
	rm -f driver readin_atlas12.csv
	rm -rf decks

.PHONY: all extract install clean decks

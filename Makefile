#------------------------------------------------------------------------------
# Runs the VHDL testbenches of the GCSG project with nvc
#
# Build Targets:
#      all          - run every testbench in tb/ (default)
#      tb_<block>   - run one testbench, e.g. make tb_sens_in
#      cover        - run every testbench with code coverage (nvc)
#      doc          - build the HTML and PDF documentation in docs/doxygen
#      doc-short    - build the short design PDF, copy it to docs/
#      clean        - remove the nvc library and the log
#
# Optional Switches:
#      STD=2008     - VHDL standard for nvc (default 1993)
#------------------------------------------------------------------------------

# VHDL standard given to nvc
STD = 1993

# nvc needs the files in compile order: package, entities, architectures
PKG = src/gcsg_pkg.vhd
ENT = $(wildcard src/*_e.vhd)
ARCH = $(wildcard src/*_a.vhd)

# One target per file tb/tb_<block>.vhd, so a new testbench needs no edit here
TBS = $(basename $(notdir $(wildcard tb/tb_*.vhd)))

# Log of the last run, searched for the success line in the same way as CI
LOG = run.log

# Kinds of code coverage that nvc collects for the target cover
COVER = statement,branch,expression,fsm-state

# Folder of the coverage files and the report; sim/ is not in git
COVDIR = sim/cover

.PHONY: all cover doc doc-short clean $(TBS)

all: $(TBS)

# Compiles the sources and one testbench, runs it, needs the success line
$(TBS):
	@echo "== $@_e"
	@nvc --std=$(STD) -a $(PKG) $(ENT) $(ARCH) tb/$@.vhd -e $@_e -r 2>&1 \
	  | tee $(LOG)
	@grep -q "Everything is fine" $(LOG)

# Runs every testbench with code coverage. Only the block under test is
# counted (tb_<block> counts <block>_e), not the testbench and not the
# other blocks in it. Prints one row per testbench and writes one report
# per testbench to $(COVDIR)/tb_<block>/index.html
cover:
	@mkdir -p $(COVDIR)
	@printf "%-13s %-10s %-10s %-11s %s\n" \
	  "testbench" "statement" "branch" "expression" "FSM state"
	@for tb in $(TBS); do \
	  echo "+block $${tb#tb_}_e" > $(COVDIR)/$$tb.spec; \
	  nvc --std=$(STD) -a $(PKG) $(ENT) $(ARCH) tb/$$tb.vhd \
	    -e --cover=$(COVER) --cover-spec=$(COVDIR)/$$tb.spec \
	    --cover-file=$(COVDIR)/$$tb.ncdb $${tb}_e -r \
	    > $(COVDIR)/$$tb.log 2>&1; \
	  grep -q "Everything is fine" $(COVDIR)/$$tb.log \
	    || { echo "$$tb failed, see $(COVDIR)/$$tb.log"; exit 1; }; \
	  nvc --cover-report -o $(COVDIR)/$$tb $(COVDIR)/$$tb.ncdb \
	    > $(COVDIR)/$$tb.txt 2>&1; \
	  awk -v tb=$$tb '/statement:/ { s = $$NF } /branch:/ { b = $$NF } \
	    /expression:/ { e = $$NF } /FSM state:/ { f = $$NF } \
	    END { printf "%-13s %-10s %-10s %-11s %s\n", tb, s, b, e, f }' \
	    $(COVDIR)/$$tb.txt; \
	done

# Build the HTML and PDF documentation into docs/doxygen
doc:
	mkdir -p docs/doxygen
	doxygen Doxyfile
	cd docs/doxygen/latex && tectonic refman.tex

# Build the short PDF (design only) and copy it to docs/ for GitHub
doc-short:
	mkdir -p docs/doxygen/short
	doxygen Doxyfile.short
	cd docs/doxygen/short/latex && tectonic refman.tex
	cp docs/doxygen/short/latex/refman.pdf docs/GCSG_design_manual.pdf

# work/ is the library folder nvc creates
clean:
	rm -rf work $(LOG) $(COVDIR)
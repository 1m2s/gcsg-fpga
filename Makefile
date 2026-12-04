#------------------------------------------------------------------------------
# Runs the VHDL testbenches of the GCSG project with nvc
#
# Build Targets:
#      all          - run every testbench in tb/ (default)
#      tb_<block>   - run one testbench, e.g. make tb_sens_in
#      doc          - build the HTML and PDF documentation in docs/doxygen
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

.PHONY: all doc clean $(TBS)

all: $(TBS)

# Compiles the sources and one testbench, runs it, needs the success line
$(TBS):
	@echo "== $@_e"
	@nvc --std=$(STD) -a $(PKG) $(ENT) $(ARCH) tb/$@.vhd -e $@_e -r 2>&1 \
	  | tee $(LOG)
	@grep -q "Everything is fine" $(LOG)

# Build the HTML and PDF documentation into docs/doxygen
doc:
	mkdir -p docs/doxygen
	doxygen Doxyfile
	cd docs/doxygen/latex && tectonic refman.tex

# work/ is the library folder nvc creates
clean:
	rm -rf work $(LOG)
#------------------------------------------------------------------------------
# Builds the PC program of the GCSG project and its test programs
#
# Build Targets:
#      all          - build gcsg_pc and the test programs (default)
#      test         - build the test programs and run them
#      replay       - build gcsg_pc and run it with the replay file
#      replay_file  - write test/replay_lines.txt again
#      doc          - build the PDF manual, copy it to ../docs/
#      clean        - remove the folder build
#
# Optional Switches:
#      CXX=clang++  - compiler (default g++; on a Mac g++ is clang)
#------------------------------------------------------------------------------

# Folder for everything that make creates, not committed
BUILD = build

# The program
PROGRAM = $(BUILD)/gcsg_pc

# Every file in src/ except main.cpp is a module. The program and the test
# programs all use the modules, so a new module needs no edit here.
HEADERS = $(wildcard src/*.h test/*.h)
MODULE_SOURCES = $(filter-out src/main.cpp, $(wildcard src/*.cpp))
MODULE_OBJECTS = $(MODULE_SOURCES:src/%.cpp=$(BUILD)/%.o)

# One test program per file test/test_<module>.cpp, so a new test file needs
# no edit here. test_check.cpp is no test program: it counts the checks and
# every test program is linked with it.
TEST_CHECK_SOURCE = test/test_check.cpp
TEST_CHECK_OBJECT = $(TEST_CHECK_SOURCE:test/%.cpp=$(BUILD)/%.o)
TEST_SOURCES = $(filter-out $(TEST_CHECK_SOURCE), \
       $(sort $(wildcard test/test_*.cpp)))
TEST_PROGRAMS = $(TEST_SOURCES:test/%.cpp=$(BUILD)/%)

# Input of the target replay, and the pendulum length that it is run with:
# the length of the example in the specification, m
REPLAY_FILE = test/replay_lines.txt
REPLAY_LENGTH_M = 0.56

# Lines of the replay file: 4 periods with a timeout between them, 4 lines
# that are no message, 3 replies
REPLAY_LINES = \
       P1503274 P1503274 T P1400000 P1600000 \
       P15O3274 P150327 E7 X \
       R0047 W010C E6

# Output folder of doxygen (OUTPUT_DIRECTORY in Doxyfile) and the place of
# the PDF in the repository
DOC_DIR = $(BUILD)/doxygen
DOC_PDF = ../docs/GCSG_pc_manual.pdf

# Main LaTeX file that doxygen writes, tectonic makes the PDF of it
DOC_TEX = $(DOC_DIR)/latex/refman.tex

# C++17, optimised (some warnings need it), every warning is an error
CXXFLAGS = \
       -std=c++17 \
       -O2 \
       -Wall \
       -Wextra \
       -Wpedantic \
       -Werror \
       -Wconversion \
       -Wsign-conversion \
       -Wshadow \
       -Wundef \
       -Wcast-qual \
       -Wdouble-promotion \
       -Wformat=2 \
       -Wnull-dereference \
       -Wswitch-enum \
       -Wold-style-cast \
       -Wmissing-declarations

# test is also the name of a folder, so make must be told it is no file
.PHONY: all test replay replay_file doc clean

# The @ hides the commands, each step prints one short line instead

all: $(PROGRAM) $(TEST_PROGRAMS)

# Links main and the modules to the program
$(PROGRAM): $(BUILD)/main.o $(MODULE_OBJECTS)
	@echo "== link $@"
	@$(CXX) $(CXXFLAGS) $^ -o $@

# Links one test file, the check counter and the modules to a test program,
# without main.cpp
$(TEST_PROGRAMS): $(BUILD)/%: $(BUILD)/%.o $(TEST_CHECK_OBJECT) \
       $(MODULE_OBJECTS)
	@echo "== link $@"
	@$(CXX) $(CXXFLAGS) $^ -o $@

# Compiles one file of src/. A changed header compiles every file again.
$(BUILD)/%.o: src/%.cpp $(HEADERS)
	@mkdir -p $(BUILD)
	@echo "== compile $<"
	@$(CXX) $(CXXFLAGS) -Isrc -c $< -o $@

# Compiles one file of test/, it finds the headers in src/
$(BUILD)/%.o: test/%.cpp $(HEADERS)
	@mkdir -p $(BUILD)
	@echo "== compile $<"
	@$(CXX) $(CXXFLAGS) -Isrc -c $< -o $@

# A test program returns an error when a check fails, so make stops then
test: $(TEST_PROGRAMS)
	@for program in $(TEST_PROGRAMS); do \
	  echo "== run $$program"; \
	  ./$$program || exit 1; \
	done

# Runs the program with the replay file as its input
replay: $(PROGRAM)
	@echo "== run $(PROGRAM) $(REPLAY_LENGTH_M) $(REPLAY_FILE)"
	@./$(PROGRAM) $(REPLAY_LENGTH_M) $(REPLAY_FILE)

# Writes the replay file. printf uses the format once for each line, so each
# line ends with CR LF as the FPGA sends it. An editor may drop the CR or
# the last line end.
replay_file:
	@echo "== write $(REPLAY_FILE)"
	@printf '%s\r\n' $(REPLAY_LINES) > $(REPLAY_FILE)

# Builds the PDF manual: doxygen writes LaTeX, tectonic makes the PDF of it.
# The copy in ../docs/ is committed, so it can be read on GitHub.
#
# The space between paragraphs loses its "minus 2ex". With it, text ran
# onto the footer in front of a table: tabularray 2022A in tectonic starts
# a table that does not fit with a skip of \pagegoal - \pagetotal. That
# skip is negative when the page only fits by this shrink, so the shrink
# is never used and the text sticks out at the bottom. make stops if
# doxygen writes the line in another way.
doc:
	@mkdir -p $(DOC_DIR)
	@echo "== doxygen Doxyfile"
	@doxygen Doxyfile
	@echo "== paragraph space without shrink in $(DOC_TEX)"
	@sed -i.orig 's/{3ex plus 2ex minus 2ex}/{3ex plus 2ex}/' $(DOC_TEX)
	@grep -q '{3ex plus 2ex}}' $(DOC_TEX) || \
	  { echo "== paragraph space not found in $(DOC_TEX)"; exit 1; }
	@echo "== tectonic $(DOC_DIR)/latex/refman.tex"
	@cd $(DOC_DIR)/latex && tectonic refman.tex
	@echo "== copy the PDF to $(DOC_PDF)"
	@cp $(DOC_DIR)/latex/refman.pdf $(DOC_PDF)

clean:
	rm -rf $(BUILD)

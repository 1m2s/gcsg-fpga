#------------------------------------------------------------------------------
# Builds the PC program of the GCSG project and its test program
#
# Build Targets:
#      all          - build gcsg_pc and the test program (default)
#      test         - build the test program and run it
#      clean        - remove the folder build
#
# Optional Switches:
#      CXX=clang++  - compiler (default g++; on a Mac g++ is clang)
#------------------------------------------------------------------------------

# Folder for everything that make creates, not committed
BUILD = build

# The two programs
PROGRAM = $(BUILD)/gcsg_pc
TEST_PROGRAM = $(BUILD)/test_gcsg_pc

# Every file in src/ except main.cpp is a module. The program and the test
# program both use the modules, so a new module needs no edit here.
HEADERS = $(wildcard src/*.h)
MODULE_SOURCES = $(filter-out src/main.cpp, $(wildcard src/*.cpp))
MODULE_OBJECTS = $(MODULE_SOURCES:src/%.cpp=$(BUILD)/%.o)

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
.PHONY: all test clean

# The @ hides the commands, each step prints one short line instead

all: $(PROGRAM) $(TEST_PROGRAM)

# Links main and the modules to the program
$(PROGRAM): $(BUILD)/main.o $(MODULE_OBJECTS)
	@echo "== link $@"
	@$(CXX) $(CXXFLAGS) $^ -o $@

# Links the tests and the modules to the test program, without main.cpp
$(TEST_PROGRAM): $(BUILD)/test_gcsg_pc.o $(MODULE_OBJECTS)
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

# The test program returns an error when a check fails, so make stops then
test: $(TEST_PROGRAM)
	@echo "== run $(TEST_PROGRAM)"
	@./$(TEST_PROGRAM)

clean:
	rm -rf $(BUILD)
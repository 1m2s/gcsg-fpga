#------------------------------------------------------------------------------
# Compiles the group top level of the GCSG project with nvc
#
# Build Targets:
#      all             - compile every block, elaborate gcsg_top_e (default)
#      tb_gcsg_top     - run the testbench of the group top level
#      tb_uart_top_br  - run the UART testbench of P. Princejot
#      regblock_tb     - run the Registers testbench of S. Puthur Jose
#      clean           - remove the nvc library
#
# Optional Switches:
#      STD=2008     - VHDL standard for nvc (default 1993)
#------------------------------------------------------------------------------

# VHDL standard given to nvc
STD = 1993

# UART of P. Princejot, in his compile order (README.txt)
UART = blocks/uart/uart_p.vhd \
       blocks/uart/uart_baudrate_dual.vhd \
       blocks/uart/uart_rx.vhd \
       blocks/uart/uart_tx.vhd \
       blocks/uart/uart_top_br.vhd

# DataPath of A. Karki: each entity before its architecture, the top last
DATAPATH = blocks/datapath/src/gpio_debounce_e.vhdl \
           blocks/datapath/src/gpio_debounce_a.vhdl \
           blocks/datapath/src/tof_control_fsm_e.vhdl \
           blocks/datapath/src/tof_control_fsm_a.vhdl \
           blocks/datapath/src/bcd_counter_e.vhdl \
           blocks/datapath/src/bcd_counter_a.vhdl \
           blocks/datapath/src/datapath_top_e.vhdl \
           blocks/datapath/src/datapath_top_a.vhdl

# Registers of S. Puthur Jose, in his compile order (README.md)
REGISTERS = blocks/registers/src/regpkg_p.vhd \
            blocks/registers/src/regfile_e.vhd \
            blocks/registers/src/regfile_a.vhd \
            blocks/registers/src/regctrl_e.vhd \
            blocks/registers/src/regctrl_a.vhd \
            blocks/registers/src/regblock_e.vhd \
            blocks/registers/src/regblock_a.vhd

# Top: the package needs uart_p and regpkg_p, so it comes after the UART
# and the Registers
TOP = src/gcsg_pkg.vhd \
      src/rst_sync_e.vhd src/rst_sync_a.vhd \
      src/gcsg_top_e.vhd src/gcsg_top_a.vhd

# Log of the last run of tb_gcsg_top, searched for the success line
LOG = run.log

.PHONY: all tb_gcsg_top tb_uart_top_br regblock_tb clean

# Compiles all files in order and builds the whole design, no simulation
all:
	@echo "== gcsg_top_e"
	@nvc --std=$(STD) -a $(UART) $(DATAPATH) $(REGISTERS) $(TOP) \
	  -e gcsg_top_e

# Compiles all files and the testbench of the top level, runs it, needs
# the success line
tb_gcsg_top:
	@echo "== tb_gcsg_top_e"
	@nvc --std=$(STD) -a $(UART) $(DATAPATH) $(REGISTERS) $(TOP) \
	  tb/tb_gcsg_top.vhd -e tb_gcsg_top_e -r 2>&1 | tee $(LOG)
	@grep -q "Everything is fine" $(LOG)

# The testbench of the UART block as it was delivered, it checks itself
tb_uart_top_br:
	@echo "== tb_uart_top_br_e"
	@nvc --std=$(STD) -a $(UART) blocks/uart/tb_uart_top_br.vhd \
	  -e tb_uart_top_br_e -r

# The testbench of the Registers block as it was delivered, it checks itself
regblock_tb:
	@echo "== regblock_tb"
	@nvc --std=$(STD) -a $(REGISTERS) blocks/registers/tb/regblock_tb.vhd \
	  -e regblock_tb -r

# work/ is the library folder nvc creates
clean:
	rm -rf work $(LOG)

STD = 1993

UART = blocks/uart/uart_p.vhd \
       blocks/uart/uart_baudrate_dual.vhd \
       blocks/uart/uart_rx.vhd \
       blocks/uart/uart_tx.vhd \
       blocks/uart/uart_top_br.vhd

DATAPATH = blocks/datapath/src/gpio_debounce_e.vhdl \
           blocks/datapath/src/gpio_debounce_a.vhdl \
           blocks/datapath/src/tof_control_fsm_e.vhdl \
           blocks/datapath/src/tof_control_fsm_a.vhdl \
           blocks/datapath/src/bcd_counter_e.vhdl \
           blocks/datapath/src/bcd_counter_a.vhdl \
           blocks/datapath/src/datapath_top_e.vhdl \
           blocks/datapath/src/datapath_top_a.vhdl

REGISTERS = blocks/registers/src/regpkg_p.vhd \
            blocks/registers/src/regfile_e.vhd \
            blocks/registers/src/regfile_a.vhd \
            blocks/registers/src/regctrl_e.vhd \
            blocks/registers/src/regctrl_a.vhd \
            blocks/registers/src/regblock_e.vhd \
            blocks/registers/src/regblock_a.vhd

TOP = src/gcsg_pkg.vhd \
      src/rst_sync_e.vhd src/rst_sync_a.vhd \
      src/gcsg_top_e.vhd src/gcsg_top_a.vhd

LOG = run.log

.PHONY: all tb_gcsg_top tb_uart_top_br regblock_tb clean

all:
	@echo "== gcsg_top_e"
	@nvc --std=$(STD) -a $(UART) $(DATAPATH) $(REGISTERS) $(TOP) \
	  -e gcsg_top_e

tb_gcsg_top:
	@echo "== tb_gcsg_top_e"
	@nvc --std=$(STD) -a $(UART) $(DATAPATH) $(REGISTERS) $(TOP) \
	  tb/tb_gcsg_top.vhd -e tb_gcsg_top_e -r 2>&1 | tee $(LOG)
	@grep -q "Everything is fine" $(LOG)

tb_uart_top_br:
	@echo "== tb_uart_top_br_e"
	@nvc --std=$(STD) -a $(UART) blocks/uart/tb_uart_top_br.vhd \
	  -e tb_uart_top_br_e -r

regblock_tb:
	@echo "== regblock_tb"
	@nvc --std=$(STD) -a $(REGISTERS) blocks/registers/tb/regblock_tb.vhd \
	  -e regblock_tb -r

clean:
	rm -rf work $(LOG)

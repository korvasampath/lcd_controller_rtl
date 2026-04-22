#!/bin/bash
# Simulate lcd_pp_ctrl using Vivado xsim (command-line)
# Usage: bash sim/run_pp_ctrl.sh
# Output: sim/pp_ctrl_xsim/ directory

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$SCRIPT_DIR/pp_ctrl_xsim"
RTL="$SCRIPT_DIR/../rtl"
TB="$SCRIPT_DIR/../tb"

source /tools/AMD/2025.2/Vivado/settings64.sh

mkdir -p "$WORK_DIR"
cd "$WORK_DIR"
rm -rf xsim.dir *.log *.pb *.jou *.wdb

echo "=== Compiling RTL (SystemVerilog) ==="
xvlog -sv \
    "$RTL/lcd_pp_sram.sv" \
    "$RTL/lcd_pp_ctrl.sv" \
    2>&1 | tee compile.log

echo "=== Compiling testbench (Verilog) ==="
xvlog \
    "$TB/lcd_pp_ctrl_tb.v" \
    2>&1 | tee -a compile.log

echo "=== Elaborating ==="
xelab lcd_pp_ctrl_tb -s pp_ctrl_sim -debug typical \
    2>&1 | tee elab.log

echo "=== Running simulation ==="
xsim pp_ctrl_sim --runall --log sim.log

echo ""
grep -E "PASS|FAIL|error|Error" sim.log || true
echo "Full log: $WORK_DIR/sim.log"
echo "VCD    : $WORK_DIR/pp_ctrl_tb.vcd"

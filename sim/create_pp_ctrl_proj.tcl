# create_pp_ctrl_proj.tcl
# Creates a Vivado simulation project for lcd_pp_ctrl.
#
# Usage (from project root):
#   vivado -mode batch -source sim/create_pp_ctrl_proj.tcl
#   vivado -mode gui   -source sim/create_pp_ctrl_proj.tcl   (opens GUI after)
#
# Opens the project in GUI if already in GUI mode.

set proj_name "pp_ctrl_sim"
set proj_dir  "[file dirname [file normalize [info script]]]/pp_ctrl_sim"
set rtl_dir   "[file dirname [file normalize [info script]]]/../rtl"
set tb_dir    "[file dirname [file normalize [info script]]]/../tb"

# --- Create project (any 7-series part; simulation only) -----------------
create_project $proj_name $proj_dir -part xc7z020clg484-1 -force
set_property simulator_language Mixed [current_project]
set_property target_simulator XSim   [current_project]

# --- RTL sources (SystemVerilog) ----------------------------------------
add_files [list \
    $rtl_dir/lcd_pp_sram.sv \
    $rtl_dir/lcd_pp_ctrl.sv \
]
set_property file_type SystemVerilog [get_files *.sv]

# --- Testbench (Verilog) -------------------------------------------------
add_files -fileset sim_1 $tb_dir/lcd_pp_ctrl_tb.v

# --- Simulation settings -------------------------------------------------
set_property top                lcd_pp_ctrl_tb [get_filesets sim_1]
set_property top_lib            xil_defaultlib [get_filesets sim_1]
set_property xsim.simulate.runtime "500us"    [get_filesets sim_1]

update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

# --- Done ----------------------------------------------------------------
puts ""
puts "=== Project created: $proj_dir/$proj_name.xpr ==="
puts "    To open: vivado $proj_dir/$proj_name.xpr"
puts "    To run sim from GUI: Flow → Run Simulation → Run Behavioral Simulation"
puts ""

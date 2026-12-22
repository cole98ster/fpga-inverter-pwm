# Usage: quartus_sh -t build.tcl
# Resource and timing estimate only: no board pins are assigned.
load_package flow
project_new spwm -overwrite
set_global_assignment -name FAMILY "Cyclone II"
set_global_assignment -name DEVICE EP2C35F672C6
set_global_assignment -name TOP_LEVEL_ENTITY three_phase_spwm
set_global_assignment -name VERILOG_FILE ../rtl/dead_time.v
set_global_assignment -name VERILOG_FILE ../rtl/three_phase_spwm.v
set_global_assignment -name SEARCH_PATH ../sim
set_global_assignment -name SDC_FILE spwm.sdc
execute_flow -compile
project_close

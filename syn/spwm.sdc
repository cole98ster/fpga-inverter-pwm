create_clock -name clk -period 20.0 [get_ports clk]
derive_clock_uncertainty
# Inputs and outputs are not timed in this estimate.
set_false_path -from [all_inputs]
set_false_path -to [all_outputs]

project_open ap_core
create_timing_netlist
set f [open ../../build/register-array-audit.txt w]
# The g_direct memories appear here as M10K port registers. Use the
# Fitter RAM Summary for storage bits and the number of physical blocks.
foreach pattern {
    *|u_cpu|iram_lo_shadow_q*
    *|u_cpu|g_direct*.mem*
    *|u_cpu|iram_write_q*
    *|u_cpu|iram_clear_q*
    *|u_cpu|g_direct*.forward*
    *|u_cpu|sg0w_q*
    *|u_cpu|sg1w_q*
    *|u_gp_store|shadow_q*
    *|u_cpu|gp_shadow_q*
    *|u_cpu|reg_bank_q*
    *|u_cpu|sfr_shadow_q*
    *|u_cpu|lowmem_q*
    *|u_cheat_engine|*
} {
    puts $f "$pattern [get_collection_size [get_registers -nowarn $pattern]]"
}
close $f
delete_timing_netlist
project_close

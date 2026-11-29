#----------------------------------------------------------------------
# Load technology independent helpers
#----------------------------------------------------------------------
if { [ info exists VE_HOME ] == 0 } {    
    if { [ info exists ::env(VE_HOME) ]  == 1 } {        
        set VE_HOME $env(VE_HOME)    
    } else {
        puts "VE_HOME must be set before executing innovus_stylus.tcl or genus_stylus.tcl"    
    }
}
puts "NOTE: uncomment BOTH set tcl_interactive lines to reduce noise!"
set tcl_interactive false  
source ${VE_HOME}/scripts/helpers/env.tcl
source  $cfg_env(VE_HOME)/scripts/helpers/ve.tcl
source  $cfg_env(VE_HOME)/scripts/helpers/timing.tcl
source  $cfg_env(VE_HOME)/scripts/helpers/tech.tcl
source  $cfg_env(VE_HOME)/scripts/helpers/firm.tcl
source  $cfg_env(BASE_DIR)/setup/required_delays.tcl
if {[file exists  $cfg_env(BASE_DIR)/setup/site.tcl] == 1 } {    
    source $cfg_env(BASE_DIR)/setup/site.tcl
}
set tcl_interactive true
report_cfg_env 

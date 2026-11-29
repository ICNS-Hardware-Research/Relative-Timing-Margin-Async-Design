#**************************************************************************************
# Copyright 2026 The University of Manchester
# This code is part of a set of technology independent scripts to allow a design to be ported
# between processes / libraries without sharing proprietery information. 
#**************************************************************************************

#######################################################################
# Basic Genus (Common UI)synthesis script (technology independent)
#
#######################################################################


if { [ info exists VE_HOME ] == 0 } {
    if { [ info exists ::env(VE_HOME) ]  == 1 } {
        set VE_HOME $env(VE_HOME)
    } else {
        puts "VE_HOME must be set before executing genus_synth.tcl"
    }
}

#----------------------------------------------------------------------
# Load technology independent helpers
#----------------------------------------------------------------------
set tcl_interactive false
include ${VE_HOME}/scripts/helpers/env.tcl
include  ${VE_HOME}/scripts/helpers/ve.tcl
if { $ve::tool == "" } {
    puts "We failed to derive a tool"
    return 1
}
set tcl_interactive true
report_cfg_env
#----------------------------------------------------------------------
# Setup and check
#----------------------------------------------------------------------
set err 0

foreach f [list $::cfg_env(TOP_DESIGN_VC) $::cfg_env(MMMC_FILE) ] {
    if {![file exists $f]} { puts "ERROR: required file $f not found"; set err [expr $err + 1] }
}
if { $err > 0 } {exit 1 }
foreach f $cfg_env(LEF_FILES) {
    if {![file exists $f]} { puts "ERROR: LEF file $f not found"; }
}

set SYN_EFFORT medium
set FLATTEN 0
set_db max_cpus_per_server 8
set_db information_level 0

#----------------------------------------------------------------------
# Synthesis effort and general settings
#----------------------------------------------------------------------
set_db syn_generic_effort $SYN_EFFORT
set_db syn_map_effort     $SYN_EFFORT
set_db syn_opt_effort     $SYN_EFFORT

# Keep names readable and avoid hierarchy bus naming surprises
set_db hdl_track_filename_row_col true
set_db auto_ungroup none
if {$FLATTEN} { set_db auto_ungroup both }


#----------------------------------------------------------------------
# Read MMMC (libraries, RC corners, constraints, analysis views)
#----------------------------------------------------------------------
read_mmmc $cfg_env(MMMC_FILE)

#----------------------------------------------------------------------
# Read physical data (LEF) - enables physical-aware / iSpatial flows
#----------------------------------------------------------------------
if { [llength  $cfg_env(LEF_FILES) ] } {
 read_physical -lef $cfg_env(LEF_FILES)
}


#----------------------------------------------------------------------
# Read and elaborate RTL
#----------------------------------------------------------------------
# The .vc file supplies include dirs, defines and the RTL file list

read_hdl -sv -f $::cfg_env(TOP_DESIGN_VC)




elaborate $::cfg_env(TOP_DESIGN)
current_design $::cfg_env(TOP_DESIGN)

ve::report_flow_setup $::cfg_env(TOP_DESIGN)/deliverables/pnr_setup.rpt

#If we don't presserve the nets then they will be removes as removing them is logically equivalent to them being there!
#Genus appears to not honour the appropriate attributes so we force it here
if { [get_db current_design .name ] == "pipeline"  } {
    ungroup [get_db hinsts *]
}

ve::preserveNets [list "*intermediate_data*"  "*intermediate_req*" "delayElement*"]
set_db [get_db insts * -if { .base_cell != "" } ] .preserve true


set_db optimize_merge_latches false

if {[check_design -unresolved -status]} {
    check_design -unresolved
    return 1
}

#----------------------------------------------------------------------
# Load power intent if provided
#----------------------------------------------------------------------


#----------------------------------------------------------------------
# Initialise design (applies MMMC views and constraints)
#----------------------------------------------------------------------
init_design
ve::doOutputs "init" 


#----------------------------------------------------------------------
# Synthesis
#----------------------------------------------------------------------
syn_generic
ve::doOutputs "syn_generic" 

syn_map
ve::doOutputs "syn_map" 

syn_opt
ve::doOutputs "syn_opt" 

puts "INFO: Genus synthesis of $::cfg_env(TOP_DESIGN) complete"

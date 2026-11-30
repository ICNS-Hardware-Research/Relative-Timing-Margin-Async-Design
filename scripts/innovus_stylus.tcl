#**************************************************************************************
# Copyright 2026 The University of Manchester
# This code is part of a set of technology independent scripts to allow a design to be ported
# between processes / libraries without sharing proprietery information. 
#**************************************************************************************
#######################################################################
# This script is for Innovus (Common UI) 
# Technology independent - all process data comes from the environment.
#


set tcl_interactive true
set stages {floorplan pre_cts post_cts post_route opt verify}
#----------------------------------------------------------------------
# 1. Load design
#----------------------------------------------------------------------
if { [get_db current_design] == "" } {
    if {[file exists $::cfg_env(TOP_DESIGN)/cds/dbs/syn_opt.cui]} {
        puts "VE: Loading cadence CUI (Stylus) database"
        read_db $::cfg_env(TOP_DESIGN)/cds/dbs/syn_opt.cui
        ve::getSpec
    } else  {
        if {$::cfg_env(MMMC_FILE) ne ""}     { read_mmmc $::cfg_env(MMMC_FILE)}
        if {$::cfg_env(LEF_FILES) ne ""}     { set_db init_lef_file $::cfg_env(LEF_FILES) }
        if {$::cfg_env(VERILOG_FILE) ne ""}  { set_db init_verilog_file $::cfg_env(VERILOG_FILE) }
        if {$::cfg_env(TOP_DESIGN) ne ""}    { set_db init_top_cell ${$::cfg_env(TOP_DESIGN)} }
        init_design
        ve::getSpec
    }
}
ve::report_flow_setup $::cfg_env(TOP_DESIGN)/deliverables/pnr_setup.rpt

if {[llength ve::get_supplies] < 2 } {
    ve::loadPowerIntent $::cfg_env(POWER_INTENT)    
}



#Misc setup
tech::disable_clk_buffers

if {[file exists  $::cfg_env(BASE_DIR)/setup/post_load.tcl] } {
    source $::cfg_env(BASE_DIR)/setup/post_load.tcl
}

if {$::cfg_env(TOP_RT_LAYER) ne ""} { 
    set_db design_top_routing_layer $::cfg_env(TOP_RT_LAYER)
} 
set_db design_process_node 28
if {$ve::tool_info(version) < 23.0 } {
    check_design -type {assign_statements }
} else {
    check_design -type {netlist assign }
}

ve::doOutputs  "init"

#----------------------------------------------------------------------
# 2. Floorplan
#----------------------------------------------------------------------
if { [llength [get_db insts -if { .base_cell.class == core_welltap && .place_status == fixed } ]] == 0 } {

    # If we set flootplan as {width  height margin} then duplicate marging for the other 3 side
    if {  [llength $::cfg_env(FLOORPLAN_DIMENSIONS)] == 3 }  { 
        set ::cfg_env(FLOORPLAN_DIMENSIONS) [concat $::cfg_env(FLOORPLAN_DIMENSIONS) [lindex $::cfg_env(FLOORPLAN_DIMENSIONS) 2]  [lindex $::cfg_env(FLOORPLAN_DIMENSIONS) 2]  [lindex $::cfg_env(FLOORPLAN_DIMENSIONS) 2] ]
    }
    create_floorplan  -floorplan_origin llcorner -core_size $::cfg_env(FLOORPLAN_DIMENSIONS)  -core_margins_by die 
    tech::add_endcaps 



    if { [info exists ve::system_spec] == 1  && $ve::system_spec(num_exps) > 1  && $::cfg_env(FIRM_MACRO_FILE) != "" }  {
        #This will add encaps and welltaps along with "Firm macros" which are preplaced cells 
        firm::place_firm_macros  $::cfg_env(FIRM_MACRO_FILE)
    } else {
        # The following are use data  from the standard cell libraies / technology libraries and environmer
        tech::add_endcaps 
        # Add welltaps, if we have 2 power nets then pick a welltap with 2 power pins (convenvetional)
        # If however we have >2 power supplies and taps with 4 power connections  assume we are triple-well
        tech::add_welltaps 
    }
    
    # Optional: pin placement, macro placement, blockages, etc.
    if {[ info exists ::cfg_env(IO_FILE)] && $::cfg_env(IO_FILE) ne "" && [file exists $::cfg_env(IO_FILE)] } { 
        source $::cfg_env(IO_FILE) 
    } else {
        ve::add_pins [tech::get_layer_name 4]
    }
    tech::add_port_buffers

    ve::doOutputs  "floorplan"
} else {
    puts "INFO: Floorplan already done  SKIPPING "
}
#----------------------------------------------------------------------
# 3. Power planning
#----------------------------------------------------------------------
#Check we have power supplies defined (hopefullty via cpf / upf) else create VDD VSS and connect them
if { [llength [ve::get_supplies]] < 2 } {
    create_net  -power -name VDD
    create_net  -ground -name VSS
    foreach supply [list VDD VSS] {
        connect_global_net $supply  -type pg_pin -pin_base_name $supply -all -verbose 
    }
}

#ve::isPowerPlanned checks to see if we have routed powe already
if { [ve::isPowerPlanned] == false } {
    # Based on top layer metal and the margin maximise the metal
    tech::add_power_rings $::cfg_env(TOP_RT_LAYER)
    # Add stripes these are in the top 2 routing layers
    # Between the start of one tap and the start of thenext there are 3 sets of stripes
    # Stripes are sized to fit over welltap cell
    # and are placed on welltaps (vertical stripes) and  
    tech::add_power_stripes $::cfg_env(TOP_RT_LAYER) 3
    # Add pins to the top layer of metal
    tech::add_power_pins $::cfg_env(TOP_RT_LAYER) 

    route_special -nets [get_db [ve::get_supplies] .name] -connect {core_pin block_pin pad_pin} \
        -allow_layer_change 1

    if { [tech::is_colored] == true } {
        add_power_mesh_colors
    }

    ve::doOutputs  "powerplan"
} else {
    puts "INFO: Power plan already done  SKIPPING "
}
#----------------------------------------------------------------------
# 4. Placement
#----------------------------------------------------------------------
if {[get_db current_design .is_placed] == false } {
    set_db place_global_place_io_pins true
    set y  [get_db [get_db current_design .core_bbox.ur.y]]
    set xs [get_db [get_db current_design .core_bbox.ll.x]]
    set xe [get_db [get_db current_design .core_bbox.ur.x]]
  
    place_opt_design
    tech::add_tie_cells

    ve::doOutputs "placed"
} else {
    puts "INFO: place already done  SKIPPING "
}
#----------------------------------------------------------------------
# 5. Clock tree synthesis (CCOpt)
#----------------------------------------------------------------------
if { [get_db current_design .is_clock_synthesized] == false } {
    tech::delete_filler_cells
    ve::defineClocks
    tech::setup_clock_tree
    if {$ve::tool_info(version) >=23  && [get_db opt_enable_podv2_clock_opt_flow]} {
        clock_opt_design -report_dir $::cfg_env(TOP_DESIGN)/cds/cts -report_prefix $::cfg_env(TOP_DESIGN)/cds/post_route
    } else {
        ccopt_design -report_dir $::cfg_env(TOP_DESIGN)/cds/cts 
    }
    place_eco
    tech::add_filler_cells
    ve::doOutputs "cts"
} else {
    puts "INFO:CTS already done  SKIPPING "
}

#----------------------------------------------------------------------
# 6. Routing
#----------------------------------------------------------------------
if { [get_db current_design .is_detail_routed] == false } {
    set_db route_design_with_timing_driven true
    set_db route_design_with_si_driven     true
    route_design
    if { [llength [get_db markers -if {.type == *drc  || .sub_type == *DRC* }]] > 0 } {
        route_eco -fix_drc 
    }
    ve::doOutputs "routed"
} else {
    puts "INFO: Routing already done  SKIPPING "
}
#----------------------------------------------------------------------
# 7. tune -- this should only be for pipeline or non hard / firm macro based block
#----------------------------------------------------------------------
set is_pipeline [expr $ve::system_spec(num_exps) == 1]
set uses_hardmacro [expr [llength [get_db insts *u_pipeline\[0\]]] == 1]
set uses_firmmacro [expr {$is_pipeline == 0} &&  { $uses_hardmacro == 0 } && {$cfg_env(FIRM_MACRO_FILE)!= ""} ]
puts "INFO: tune status is_pipeline: ${is_pipeline} uses_hardmacro: ${uses_hardmacro} uses_firmacro: ${uses_firmmacro}"
if { $is_pipeline || !($uses_hardmacro || $uses_firmmacro) } {
    puts "INFO: Tuning system"
    set_db extract_rc_engine post_route
    extract_rc
    set_db delaycal_enable_si true
    opt_design -post_route -setup -hold

    timing::tune_delaylines
    timing::tune_request
    ve::doOutputs "tuned"
} else {
    puts "INFO: Tuning is disabled due to using firm/hard macro"
}
#----------------------------------------------------------------------
#8. Finalise - tidy up 
#----------------------------------------------------------------------
    #Check and fix if possible
    delete_drc_markers
    file mkdir  $::cfg_env(TOP_DESIGN)/cds/final
    check_filler -out_file $::cfg_env(TOP_DESIGN)/cds/tuned/reports/need_fix_filler.rpt
    if { [llength [get_db markers -if {.type == *place  &&  .sub_type ==  no_filler_violation} ]] > 0 } {
        tech::delete_filler_cells
        tech::add_filler_cells
    }
    check_place  $::cfg_env(TOP_DESIGN)/cds/final/reports/need_fix_place.rpt
    if { [llength [get_db markers -if {.type == *place   &&  .sub_type != no_filler_violation} ]] > 0 } {
        place_eco  
    }
    check_drc -out_file  $::cfg_env(TOP_DESIGN)/cds/final/reports/need_fix_drc.rpt
    if { [llength [get_db markers -if {.type == *drc  || .sub_type == *DRC* }]] > 0 } {
        route_eco -fix_drc 
    }
    check_drc -out_file  $::cfg_env(TOP_DESIGN)/cds/final/reports/need_fix2_drc.rpt
    if { [llength [get_db markers -if {.type == *drc  || .sub_type == *DRC* }]] > 0 } {
        route_eco  
    }
    ve::doOutputs "final"

#----------------------------------------------------------------------
# 9. Outputs
#----------------------------------------------------------------------
set_db extract_rc_engine post_route
extract_rc

set OUT_DIR   $::cfg_env(TOP_DESIGN)/deliverables 
file mkdir    $OUT_DIR
foreach dir [list gds lef def model/verilog model/timing firm] {
    file mkdir ${OUT_DIR}/$dir
}

write_netlist ${OUT_DIR}/model/verilog/$::cfg_env(TOP_DESIGN)_pnr.v
write_netlist ${OUT_DIR}/model/verilog/$::cfg_env(TOP_DESIGN)_pnr_pg.v -include_pg_ports 
write_sdf     ${OUT_DIR}/model/verilog/$::cfg_env(TOP_DESIGN).sdf

if {$ve::system_spec(num_exps) == 1 } {
    firm::dump_macro ${OUT_DIR}/firm/$::cfg_env(TOP_DESIGN)_firm_macro.tcl
}
foreach view [get_db [get_db analysis_views -if { .is_setup || .is_hold}] .name] {
    write_timing_model -view $view -lib_name $::cfg_env(TOP_DESIGN)_${view} ${OUT_DIR}/model/timing/$::cfg_env(TOP_DESIGN)_${view}.lib

}
foreach view [get_db [get_db analysis_views -if .is_setup] .name] {
    write_sdc -view $view ${OUT_DIR}/$::cfg_env(TOP_DESIGN)_${view}.sdc
}

# Physical
write_lef_abstract -stripe_pins \
    -pg_pin_layers [list [tech::get_layer_name $cfg_env(TOP_RT_LAYER)]  [tech::get_layer_name [expr $cfg_env(TOP_RT_LAYER) -1 ]]]\
     ${OUT_DIR}/lef/$::cfg_env(TOP_DESIGN).lef
write_def           ${OUT_DIR}/def/$::cfg_env(TOP_DESIGN).def

# GDSII
set stream_args [list -map_file $::cfg_env(GDS_LAYER_MAP) -lib_name DesignLib -unit 1000 -mode ALL]
if {$::cfg_env(GDS_MERGE_FILES) ne ""} { lappend stream_args -merge $::cfg_env(GDS_MERGE_FILES) }
write_stream ${OUT_DIR}/gds/$::cfg_env(TOP_DESIGN).gds {*}${stream_args}

puts "INFO: Innovus Stylus flow complete - GDSII: ${OUT_DIR}/gds/$::cfg_env(TOP_DESIGN).gds"


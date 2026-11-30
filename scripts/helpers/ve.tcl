#**************************************************************************************
# Copyright 2026 The University of Manchester
# This code is part of a set of technology independent scripts to allow a design to be ported
# between processes / libraries without sharing proprietery information. 
#**************************************************************************************

puts "ve::Loading generic P&R helper script"
if { [info exist ve::tool] == 1 } {
    namespace delete ve::
	puts "Updating helpers"
}

namespace eval ve {
    set tool ""
    set vendor ""
    array set system_spec  {}
    global BASE_DESIGN 
    array set tool_info {}
    # Get tool information
    proc getToolInfo {} {
        variable tool_info
        array unset tool_info
        set execname [info nameofexecutable]
        set ve::tool  [lindex [split $execname "/"] end]
        set vendor ""
        set version "UNKNOWN"
        set API "UNKNOWN"
        set description "UNKNOWN"
        switch $ve::tool {
            "innovus" { set ve::vendor "cadence" }
            "genus"  { set ve::vendor "cadence" }
            "lec"  { set ve::vendor "cadence" }
            "dc_shell" { set ve::vendor "synopsys" }
            default { set ve::vendor "UNKNOWN" }
        }
        if {$ve::vendor == "cadence" } {
            if { [is_common_ui_mode] } {
                set API "CUI (Stylus)"
                set version [get_db program_version]
                set description [get_db program_name]
            } else {
                set API "Legacy"
                set version [get_db program_version]
                set description [get_db program_name]			
            }
        }
        set tool_info(exec_name) $execname
        set tool_info(vendor) $ve::vendor
        set tool_info(tool) $ve::tool
        set tool_info(version) [lindex  [split $version "-" ] 0]
        set tool_info(api) $API
        puts "Vendor: $ve::vendor\nTool: $description\nVersion: $version\nInterface: $API"
    }
    proc report_flow_setup { {filename "" }} {
        if {$filename == "" } {
            set fp stdout
        } else {
            file mkdir [file dirname $filename]
            set fp [open $filename "w"]
        }
        puts $fp "\n\n/***************************************************"
        puts $fp "/ Run details"
        puts $fp "/***************************************************/"    
        puts $fp " User: $::tcl_platform(user)"
        puts $fp " Date: [clock format [clock seconds] -format "%Y-%m-%d"] "
        puts $fp " Time: [clock format [clock seconds] -format "%H:%M:%S"] "
        puts $fp " Host: [info hostname]"
        puts $fp " OS kernel: $::tcl_platform(osVersion)"

        ve::getToolInfo
        puts $fp "/***************************************************"
        puts $fp "/ Tools used"
        puts $fp "/***************************************************/"    
        puts $fp " Vendor: $ve::tool_info(vendor)"
        puts $fp " Tool: $ve::tool_info(tool)/"
        puts $fp " Version: $ve::tool_info(version)"
        puts $fp " Interface: $ve::tool_info(api)"


        if { [info exists ::cfg_env(TOP_DESIGN)] == 1 } {
            puts $fp "\n\n/***************************************************"
            puts $fp "/ Summary of variables used in implementation $::cfg_env(TOP_DESIGN)"
            puts $fp "/***************************************************/"
        } else   {
            puts $fp "/***************************************************"
            puts $fp "/ Summary of variables used in implementation UNDEFINED TOP_DESIGN"
            puts $fp "/***************************************************/"  
        }     
        foreach key [lsort [array names ::cfg_env]] {
            puts $fp "${key}:\t$::cfg_env($key)"
        }
        array set spec [ve::getSpec]
        puts $fp "\n\n/***************************************************"
        puts $fp "/ System specification"
        puts $fp "/***************************************************/"     
        foreach val [lsort [array names spec]] {
            puts $fp "${val}:\t$spec($val)"
        }
        set err_count 0
        if { $spec(num_exps) <1 } {
            puts $fp "SYS_ERROR: num_exps was 0 - likely cause verilog for pipline not loaded"
            puts "SYS_ERROR: num_exps was 0 - likely cause verilog for pipline not loaded"
            incr err_count
        }

        set errors [check_cfg_env -quiet ]
        foreach err $errors {
            puts $fp "$err"
            puts "$err"
            incr err_count
        }
        
        if { $filename != "" } {
            close $fp
        }
        if { $err_count> 0 } {
            puts "Exiting due to $err_count errors "
            exit
        }
        return $err_count
    } 
    proc get_supplies { } {		
        return [concat [get_db nets -if {.is_power==true && .is_physical_only==true}] [get_db nets -if {.is_ground==true && .is_physical_only==true}] ]
    }
	proc preserveNets { names } {
		set nets {}
		set drivers {}
		puts "KEEP NETS: $names"
        if {$ve::vendor == "cadence" } {
            foreach name $names {
                set nets [concat $nets  [get_db nets $name]]
            }
            
            set new {}
            foreach net $nets {
                if {[get_db $net .driver.obj_type] == "pin"} {
                    set driver  [get_db $net .driver.inst]
                    if { [expr [get_db $driver .is_buffer] || [get_db $driver .is_inverter] ] } {
                        set net_name [lindex [split [get_db $net .name] "/."] end]
                        set_db 		[get_db $net .driver.inst.pins] .preserve true			
                        set driver_name [get_db $net .driver.inst.name]
                        set driver_name_parts  [split ${driver_name} "/."] 
                        set last_len [string length [lindex $driver_name_parts end]]
                    
                        set driver_name "\{[string range ${driver_name} 0 [expr [string length ${driver_name}]-$last_len-1] ]u_${net_name}\}"                    
                        rename_obj -slash_allowed -flexible $driver $driver_name
                    }
                }
            }
        }
		
	}
    proc loadPowerIntent {POWER_INTENT} {
        if {  [file exists ${POWER_INTENT}] == 1  } {
            set loaded 0
            set format ""
            if { [file extension  ${POWER_INTENT}] == ".upf"} {
                read_power_intent -1801 -version 2.1 ${POWER_INTENT}
                set loaded 1
                set format "-1801"
            }    
            if { [file extension  ${POWER_INTENT}] == ".cpf"} {
                read_power_intent -cpf ${POWER_INTENT}
                set loaded 1
            }

            if { $loaded == 1 } {
                if { $ve::tool == "genus" } {
                    apply_power_intent
                    check_power_intent  -detail
                } else {
                    commit_power_intent  
                    check_power_intent  $format -hierarchical

                }
                puts -nonewline "CHECK power intent: "
            } else {
                puts "INFO: No power intent specified"
            }
        }
    }
    
    proc isPowerPlanned {} {
        set done true
        foreach supply [ve::get_supplies] {
            if { [ llength [get_db $supply .special_wires]] == 0 } {
                return  false
            }
            if { [ llength [get_db $supply  -if { .special_wires.status != "routed" }]] > 0 } {
                return  false
            }
        }
        return  $done
    }
    proc add_pins { layer } {
       set primary_ports [list SI ENABLE_L1 SE  CLK NRESET PRIME_L2  SO ]
       set port_offset [expr [get_db current_design .core_bbox.ll.x] + ([get_db current_design .core_bbox.dx] * 0.1)]
       set port_stride [expr ([get_db current_design .core_bbox.dx] * 0.8) / ( [llength $primary_ports$] - 1) ]
       set top [get_db current_design .bbox.ur.y]
       foreach port $primary_ports {  
            set offset $port_offset
            foreach  pin [get_db [get_db ports ${port}*] .name] {
                edit_pin -pin $pin -edge 1 -assign [list ${offset} $top]  -layer $layer -snap TRACK 
                set offset [expr $offset + 2 ]
            }
            set port_offset [expr $port_offset + $port_stride]
        }
    }
    proc defineClocks {} {
        set clk_tree_names [get_db [get_db clock_trees] .name]

        if { [get_db current_design ] == "pipeline" } {
            if { [lsearch $clk_tree_names  "enable_l1_sync" ] <0  } {
                set nets [get_db nets *en_l1_sync ]
                create_clock
                create_clock_tree -name en_l1_clk_tree    -source  [get_db [get_pins ${BASE_DESIGN}enable_l1_sync_reg/Q] .name]
            }
        }
        if { [lsearch $clk_tree_names  "nreset" ] <0  } {
            create_clock_tree -name nreset_clk   -source  NRESET
        }
         if { [lsearch $clk_tree_names  "clk" ] <0  } {
            create_clock_tree -name clk   -source  CLK
        }
    }
    proc unplace_all  {} {
		set_db [get_db insts * ] .place_status unplaced
	}

    #Do checks and reports depending on staged
    proc doOutputs { stage } {
        variable system_spec
        global BASE_DESIGN
        #getSpec
        puts "VE: Doing outputs for $stage"
        set  doAsyncReport 0

        set sub "cds" 
        set stageOp $::cfg_env(TOP_DESIGN)/${sub}/${stage}
        file mkdir ${stageOp}
        set reportDir  ${stageOp}/reports
        file mkdir ${reportDir}
      
        puts "ve:: Writing reports to ${reportDir}"    

        if { $stage == "init2" } {
            check_design -all > ${reportDir}/$::cfg_env(TOP_DESIGN)_check_design.chk
            check_power_intent -design $::cfg_env(TOP_DESIGN) -detail  -show_full_names > ${reportDir}/$::cfg_env(TOP_DESIGN)_power_intent.chk
            puts "Done"
        }
    
        report_timing -max_paths 10 > ${reportDir}/timing.rpt
        report_timing -path_type summary      > ${reportDir}/timing_summary.rpt
        if {$ve::tool == "genus"} {
            report_qor   >  ${reportDir}/qor.rpt
        } else {
            report_qor -format html -out_file  ${reportDir}/qor.html
        }
        report_area                 > ${reportDir}/area.rpt
        if {[info command report_gate_count] != "" } {
            report_gate_count -out_file ${reportDir}/gates.rpt
        } else {
            if {[info command report_gates] != "" } {
                report_gates                > ${reportDir}/gates.rpt
            }
        }
        report_power                > ${reportDir}/power.rpt
        report_messages             > ${reportDir}/messages.rpt

        if  { $ve::tool == "genus" }   {
            write_netlist > ${stageOp}/$::cfg_env(TOP_DESIGN).v
            write_sdf -design $::cfg_env(TOP_DESIGN)  >  ${stageOp}/$::cfg_env(TOP_DESIGN).sdf
            puts "ve:: Writing genus database to  $::cfg_env(TOP_DESIGN)/${sub}/dbs/${stage}.db"
            write_db -design $::cfg_env(TOP_DESIGN)  $::cfg_env(TOP_DESIGN)/${sub}/dbs/${stage}.db
            
            if  { $stage == "syn_opt" }   {
                puts "ve:: Writing innovus database to  $::cfg_env(TOP_DESIGN)/${sub}/dbs/${stage}.cui "
                write_db -design $::cfg_env(TOP_DESIGN)  -common $::cfg_env(TOP_DESIGN)/${sub}/dbs/${stage}.cui 
            }
        }

        if  { $ve::tool == "innovus" }  {
            delete_drc_markers

            gui_fit 
            set drcs ""
            write_netlist  -exclude_leaf_cells ${stageOp}/$::cfg_env(TOP_DESIGN).v
            write_sdf  ${stageOp}/$::cfg_env(TOP_DESIGN).sdf
            write_db $::cfg_env(TOP_DESIGN)/${sub}/dbs/${stage}.cui
            puts "Check design "
            set con_flags ""
            if { [llength [get_db insts * -if { .base_cell.class == core_spacer } ]] == 0 } {
                set con_flags "$con_flags -ignore_soft_pg_connects "
            }
        
            check_connectivity > ${reportDir}/check_connectivity.chk

            if { [llength [get_db insts * -if { .place_status == placed } ]] > 0 } {
                check_place -ignore_filler_in_density > ${reportDir}/check_place.chk
                check_floorplan > ${reportDir}/check_floorplan.chk
                check_endcaps -triple_well > ${reportDir}/check_endcaps.chk
                check_well_taps -max_distance $::cfg_env(WELLTAP_SPACING)   > ${reportDir}/check_well_taps.chk
            }

            if { [get_db current_design .is_clock_synthesized]   }  {
                report_clock_trees > ${reportDir}/clock_trees.rpt
                report_clock_tree_structure > ${reportDir}/clock_tree_structure.rpt
                report_skew_groups >  ${reportDir}skew_groups.rpt
            }
            if { [get_db current_design .is_detail_routed]   }  {
                timing::check_all_paths ${reportDir}/$::cfg_env(TOP_DESIGN)_timing.rpt
                check_drc -out_file ${reportDir}/check_drc.chk                
            }
            set fp [open  "${reportDir}/$::cfg_env(TOP_DESIGN)_${stage}_issues.rpt" "w"]
            set count 0
            
            foreach st [get_db markers .sub_type -unique] {
                set ct [llength [get_db markers -if { .sub_type == $st} ]]
                set count [expr $count + $ct]
                puts $fp "$st count: [llength [get_db markers -if { .sub_type == $st} ]]\n"
            }

            puts $fp "Total issues: $count"
            close $fp

            write_to_gif  ${reportDir}/$::cfg_env(TOP_DESIGN)_${stage}.gif

            puts "=========================================== DONE  stage $stage ========================"
        }
    }


    proc getBASE_DESIGN { {expt 0}} {
        global BASE_DESIGN
        set BASE_DESIGN ""
        if { [llength [get_db insts *experiment[$expt].u_pipeline/*]] > 0 } {
            set BASE_DESIGN "experiment\[$expt\].u_pipeline/"
        } else {
            if { [llength [get_db insts *experiment[$expt].u_pipeline_*]] > 0 } {
                set BASE_DESIGN "experiment\[$expt\].u_pipeline_"
            } else {
                if { [llength [get_db insts *u_pipeline\[$expt\]/*]] > 0 } { 
                    set BASE_DESIGN "u_pipeline\[$expt\]/"
                } else {
                    if { [llength [get_db insts *u_pipeline\[$expt\]_*]] > 0 } { 
                        set BASE_DESIGN "u_pipeline\[$expt\]_"
                    }

                }
            }
        }

        return $BASE_DESIGN
    }

    proc getSpec {} {
        variable system_spec
        global BASE_DESIGN
        set BASE_DESIGN [getBASE_DESIGN 0]
        array unset system_spec
        set system_spec(dataWidth) [llength [get_db insts "*${BASE_DESIGN}word_out_reg\[*\]"] ]
        set system_spec(scanLength)  [llength [get_db insts "*${BASE_DESIGN}scan_chain_reg[*]"] ]
        set system_spec(scanLengthAll)  [llength [get_db insts "*scan_chain_reg[*]" ] ]
        set system_spec(muxSelWidth) [expr $system_spec(scanLength) - 1 - $system_spec(dataWidth)]
        set system_spec(exp0) $BASE_DESIGN
        set num_exps  -1
        if { $system_spec(dataWidth) == 0} {
            set system_spec(muxSelWidth) 2
        }
        if { $num_exps <= 0 } {
            set system_spec(num_exps)  [expr $system_spec(scanLengthAll) / $system_spec(scanLength)]
        }
        for {set i 1} { $i < $system_spec(num_exps) } {incr i} {
            set system_spec(exp${i}) [ getBASE_DESIGN $i ]
        }
        return [array get system_spec]
    }
    proc dump {arrName} {
        upvar 1 $arrName a
        foreach k [array names a] { 
            puts "$k = $a($k)" 
            }
    }
    ve::getToolInfo

    if { $ve::tool == "innovus" } {
        if { [get_db current_design] != "" } {
            array set system_spec [ve::getSpec]
        }
    }


}
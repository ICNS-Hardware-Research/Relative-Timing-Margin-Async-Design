#**************************************************************************************
# Copyright 2026 The University of Manchester
# This code is part of a set of technology independent scripts to allow a design to be ported
# between processes / libraries without sharing proprietery information. 
#**************************************************************************************

puts "Loading helpers/timing.tcl:  check / tune timing"
if { [info exist timing::loaded] == 1 } {
    namespace delete timing
	puts "Updating timing"
}

set tdebug 0
global BASE_DESIGN
array set buffer2time {}
array set time2buffer {}
namespace eval timing {
    set loaded 1
    set current_req_state -1
    array set  exp_req_case {}
    proc  getLimits { collection {flag ""}} {
        set delays {}
        foreach_in_collection p $collection {
            set delay  [get_db $p .path_delay]
            lappend delays $delay
        }

        set delays [lsort -real $delays]
        #puts "[llength $delays] paths: $delays"
        #puts "Shortest delay: [lindex $delays 0]"
        #puts "Longest delay:  [lindex $delays end]"
        if { $flag == "-shortest"}  {
            return [lindex $delays 0]
        } else {
            return [lindex $delays end]
        }
    }

    proc report_dataline { line {exp 0}} {
        global BASE_DESIGN
        set  BASE_DESIGN [ve::getBASE_DESIGN $exp ]
        timing::check_constraints_mode

        set start "${BASE_DESIGN}intermediate_data_reg\[$line\]/CLK"
        set start  "${BASE_DESIGN}intermediate_data_reg\[${line}\]/Q"
        set end  "${BASE_DESIGN}word_out_reg\[${line}\]/D"
        puts "report_timing -from ${start} -to  ${end}  -unconstrained -point_to_point" 

        report_timing -from ${start} -to  ${end}  -unconstrained  -point_to_point
        if { [info exists ::required_delay($line)] } {
            set c [get_dataline $line $exp]
            set delay [ get_db $c .path_delay_mean ]
            set err [expr ($delay - $::required_delay($line))/ $::required_delay($line) ]
            set err [expr 100 * $err]
            puts "Required delay: $::required_delay($line) actual: $delay error: ${err}%"
        }
    }

    proc get_dataline { line {exp 0}} {
        global BASE_DESIGN
        timing::check_constraints_mode

        set start   "${BASE_DESIGN}intermediate_data_reg\[$line\]/CLK"
        set start  "${BASE_DESIGN}intermediate_data_reg\[${line}\]/Q"
        set end  "${BASE_DESIGN}word_out_reg\[${line}\]/D"
        set collection [report_timing -from ${start} -to  ${end}  -unconstrained  -point_to_point -collection]
        return ${collection}
    }
    proc check_constraints_mode {} {
        if { [get_interactive_constraint_modes] == "" } {
            set_interactive_constraint_modes [all_constraint_modes -active]
        }
    }
    proc report_req {{sel 0} {exp 0 }} {
        global report
        timing::check_constraints_mode

        set_req_case $sel $exp
        set BASE_DESIGN $::ve::system_spec(exp${exp})
        puts $BASE_DESIGN
        if { 0 == 1 } {
            set start    ${BASE_DESIGN}intermediate_req_reg[0]/CLK
            set end_reqs  ${BASE_DESIGN}word_out_reg[*]/CLK
            report_timing -from ${start} -to  ${end_reqs}  -unconstrained    -nworst 1
        } else {
            set start      ${BASE_DESIGN}u_dl_req[1]/A
            set end_reqs   ${BASE_DESIGN}u_mux/Z
            puts "report_timing -from ${start} -to  ${end_reqs}  -unconstrained   -point_to_point  -nworst 1"
            report_timing -from ${start} -to  ${end_reqs}  -unconstrained   -point_to_point  -nworst 1
        }
         if { [info exists ::required_req($sel)] } {
            set c [get_req $sel $exp]
            set delay [ get_db $c .path_delay_mean ]
            set err [expr ($delay - $::required_req($sel))/ $::required_req($sel) ]
            set err [expr 100 * $err]
            puts "Required req: $::required_req($sel) actual: $delay error: ${err}%"
        }

    }

    proc get_req {{sel 0} {exp 0 }} {
        global report
        timing::check_constraints_mode
        set_req_case $sel $exp
        set BASE_DESIGN $::ve::system_spec(exp${exp})
        
            if { 0 == 1 } {
                set start [get_db [get_db pins *  -if { .name == "${BASE_DESIGN}intermediate_req_reg[0]/CLK" }] .name]
                set end_reqs   [get_db [get_db pins *  -if { .name == "${BASE_DESIGN}word_out_reg[*]/CLK"   || .name ==  "${BASE_DESIGN}req_out_reg/CLK"}] .name]
                return [report_timing -from ${start} -to  ${end_reqs}    -collection ]
            } else {
                set start      "${BASE_DESIGN}u_dl_req[1]/A" 
                set end_reqs   "${BASE_DESIGN}u_mux/Z"
                return [report_timing -from ${start} -to  ${end_reqs}  -point_to_point   -collection ]
            }
            
    }

    proc set_req_case {{mux_sel 0} {exp 0 } } {
        global BASE_DESIGN
        set BASE_DESIGN [ve::getBASE_DESIGN $exp]
        if { [info exists exp_req_case($exp)] == 1  && $exp_req_case($exp) == $mux_sel } {  
            puts "State not changed"
            return
        }
        set exp_req_case($exp) $mux_sel

        timing::check_constraints_mode

        reset_case_analysis [get_db pins *]
        puts "Setting case analysis for $BASE_DESIGN to: $mux_sel"
        
        set req_lat_enables [get_db [get_db pins *  -if { .name == "${BASE_DESIGN}req_out_reg/CLK" } ] .name ]
        set_interactive_constraint_modes [all_constraint_modes -active] 
        set dataWidth [llength [get_db insts "*${BASE_DESIGN}word_out_reg\[*\]"] ]
        set scanLength  [llength [get_db insts "*${BASE_DESIGN}scan_chain_reg[*]"] ]
        set scanLengthAll  [llength [get_db insts "*scan_chain_reg[*]" ] ]
        set muxSelWidth [expr $scanLength - 1 - $dataWidth]
        set num_exps  -1
        if { $dataWidth == 0} {
            set muxSelWidth 2
        }
        if { $num_exps <= 0 } {
            set num_exps  [expr $scanLengthAll / $scanLength]
        }

        set selects {}
        for {set  sel 1 } { $sel <= $muxSelWidth} { incr sel } {
            if { $dataWidth != 0 } {
                set scan_element [expr $dataWidth + $sel]
            } else {
                set scan_element [expr $scanLength - $muxSelWidth - 1 + $sel]
                puts "Scan element $scan_element"

            }
            lappend selects [get_db [get_db pins *  -if { .name == "${BASE_DESIGN}scan_chain_reg\[$scan_element\]/Q" } ] .name ]
        }
        for {set sbit 0} {$sbit <  [llength $selects] } {incr sbit} {
            foreach sel [lindex $selects  $sbit] {
                set_case_analysis [expr ($mux_sel >> $sbit) & 1] $sel
            }
        }
        set_case_analysis  1 $req_lat_enables
        set_case_analysis  0 SE
        set_case_analysis  1 NRESET
        set exp_req_case($exp) $mux_sel
        report_case_analysis
    }
 
    proc check_all_paths {  {filename "" }  } {
        global BASE_DESIGN
        global required_delay
        set results []
        timing::check_constraints_mode

        set num_exps  $::ve::system_spec(num_exps)       
        for {set exp 0 } { $exp < $num_exps } {incr exp } {
            puts "EXP: $exp"
            set results []
            for {set i 0 } { $i < $::ve::system_spec(dataWidth)} {incr i } {
                set col [timing::get_dataline $i $exp]
                lappend dl [list [get_db $col .path_delay_mean] $required_delay($i)]
            }
            
            
            set rl []
            for {set i 0 } { $i <  [expr 2**$::ve::system_spec(muxSelWidth)] } {incr i } {
                set col [timing::get_req $i $exp]
                lappend rl [list [get_db $col .path_delay_mean] $::required_req($i)]
            }
            lappend results [list $rl $dl]

        }
        if {$filename != ""} {
            set file [open $filename "w"]
            set i 0
            foreach result $results {
                puts $file  "Experiment $exp"
                puts $file  "Actual\tRequired\terror(ps)\t% error"
                foreach req $rl {
                    puts $file  $req
                    set delta [expr [lindex $req 0] - [lindex $req 1]]
                    puts "req: $i delay: [_ft [lindex $req 0]] required: [_ft [lindex $req 1]] error: ${delta} percent: [_fp [expr (${delta}*100)/[lindex $req 1] ]]%"
                    incr i
                }
                set i 0
                foreach data  $dl {
                    set a [lindex $data 0]
                    if {$a == "" } {
                        set a 0
                    }
                    set r [lindex $data 1]
                    set delta [expr $a - $r]
                    puts $file  "$a $r $delta [expr ($delta*100)/$r]%"
                    puts "delayline: ${i} delay: [_ft ${a}] required: [_ft ${r}] error: [_ft ${delta}] percent: [_fp [expr ($delta*100)/$r]]%"
                    incr i
                }
                incr i
            }
            close $file
        }
        return $results
    }
    proc _ft { val } {
        return [format "%7.2f" $val]
    }
    proc _fp { val } {
        return [format "%6.3f" $val]
    }
    proc analyze_buffer_delays {  } {
        global time2buffer
        global buffer2time 
        set delayCollection [timing::get_dataline 1]
        set buffers [timing::getBufferPath $delayCollection]
        set working [lindex $buffers 0]
        set original [get_db $working .base_cell]
        set message "Original cell: $[get_db $original .name]" 
        foreach possible [tech::get_swappable_buffer $working] {
            set_db $working .dont_touch false
            eco_update_cell -insts [get_db $working .name ] -cells [get_db $possible .name]
            set_db $working  .dont_touch true
            set delayCollection [timing::get_dataline 1]
            set times([get_db $delayCollection .path_delay_mean]) [get_db $possible .name]
            set message "$message [get_db $possible .name]  [get_db $delayCollection .path_delay_mean]\n"
        }
       
        set_db $working .dont_touch false
        eco_update_cell -insts [get_db $working .name ] -cells [get_db $original .name]
        set_db $working  .dont_touch true
        set first 0
        foreach delay [lsort -real -increasing  [array names times ] ] {
            if { $first == 0 } { set first $delay }
            set rt [expr $delay - $first]
            set time2buffer($rt) $times($delay)
            foreach cell $times($delay) {
                set buffer2time($cell)  $rt
            }
            set message "$message $time2buffer($rt) $rt\n"
        }
        puts "$message   "
	}

   
    proc  tune_delaylines {{start 0} {end -1 }} {
        if { $end == -1 } {
            set end $::ve::system_spec(dataWidth)
        }
        for { set i $start  } { $i <  $end  } { incr i } {
            tunePath $i
        }
    }
    
    proc reset_path {delaylineNum} {
        timing::check_constraints_mode
        set delayCollection [get_dataline $delaylineNum]
        set buffers [getBufferPath $delayCollection]
        set_db $buffers .dont_touch false
        eco_update_cell -insts [get_db $buffers .name] -cells SC8T_BUFX1_CSC24H
        set_db $buffers .dont_touch true
    } 

    proc update_buffer { inst req_change } {
        global buffer2time
        global time2buffer
        set base_cell [get_db $inst .base_cell] 
        set ct $buffer2time([get_db $base_cell .name])
        set times [array names time2buffer]
        set best 9999
        set replace_with ""
        foreach t [lsort -real -increasing $times] {
            set impact  [expr  $t - $ct]
            set close [expr abs ($req_change - $impact) ]
            if { $close < $best} {
                set best $close
                set replace_with $time2buffer($t)
            }
        } 
        if { $replace_with != "" && $replace_with != [get_db $base_cell .name] } {
            set_db $inst .dont_touch false
            eco_update_cell -insts [get_db $inst .name] -cells $replace_with
            set_db $inst .dont_touch true
            return true
        }
        return false
    }
     proc tune_request {  } {
        global BASE_DESIGN
        global buffer2time
        global time2buffers
        global required_req
        timing::check_constraints_mode

        if {[llength [array names buffer2time] ] == 0 } {
            analyze_buffer_delays
        }
        set start 0
        set allMessages ""
        for {set r 0} { $r < 4 } {incr r} {
            set_db eco_update_timing true
            set requiredDelay $required_req($r)
            set delayCollection [get_req $r]
            set currentDelay [get_db $delayCollection .path_delay]
            set buffers [getBufferPath $delayCollection]
            set message "#################################################################################\n"
            set message "${message}# Tuning request: $r\n"
            set message "${message}# Required delay: $required_req($r)\n"
            set message "${message}# Initial delay: $currentDelay\n"
            set message "${message}# Initial error: [expr 100 * [expr ($currentDelay - $required_req($r))/$required_req($r)]]%\n"
            set update_timing false
            set changes 0
            foreach buffer [lrange $buffers $start end] {
                if { $update_timing == true } {
                    set delayCollection [get_req $r]
                    set currentDelay [get_db $delayCollection .path_delay] 
                }
                set delta [expr $currentDelay - $requiredDelay]
                
                set abs_delta [expr abs($delta)]
                set results($abs_delta)  [get_db [getBufferPath $delayCollection] .base_cell.name]
                set  update_timing false
                if { [update_buffer $buffer [expr $requiredDelay - $currentDelay]] == true} {
                    set changes [expr $changes+1]
                    set update_timing true
                }
            }
            set start [llength $buffers]
            set delayCollection [get_req $r]
            set currentDelay [get_db $delayCollection .path_delay]

       
            set message "${message}# Updated cells: $changes\n"
            set message "${message}# Final delay: $currentDelay\n"
            set message "${message}# Final error: [expr 100 * [expr ($currentDelay - $required_req($r))/$required_req($r)]]%\n"
            set message "${message}#################################################################################\n"
            puts $message
            set $allMessages "${allMessages}\n\n${message}"   

        }
        puts $allMessages
        return
        set done 1
        set been "none"
        array set results {} 
        set message "#################################################################################\n"
        set message "${message}# Tuning request: $\n"
        set message "${message}# Required delay: $required_delay($delaylineNum)\n"
        set message "${message}# Initial delay: $currentDelay\n"
        set message "${message}# Initial error: [expr 100 * [expr ($currentDelay - $required_delay($delaylineNum))/$required_delay($delaylineNum)]]%\n"
        set update_timing true
        set changes 0

        if { $update_timing == true } {
            set delayCollection [get_dataline $delaylineNum]
            set currentDelay [get_db $delayCollection .path_delay] 
            if { $currentDelay > $requiredDelay } {
                set excess_buffers  [expr ($currentDelay - $requiredDelay) / ( $currentDelay / [llength $buffers])]
                
                if { $excess_buffers  > 1 } {
                    set stride [ expr int([llength $buffers] / $excess_buffers) ]
                    set names   [get_db $buffers .name ]
                    for { set i 0} { $i<[llength $buffers]} {set i [expr $i + $stride]} {
                        eco_delete_repeater -insts  [lindex $names $i]
                        set message "${message}Removed buffer [lindex $names $i]"
                    }
                }

            }

        }

        foreach buffer $buffers  {
            if { $update_timing == true } {
                set delayCollection [get_dataline $delaylineNum]
                set currentDelay [get_db $delayCollection .path_delay] 
            }
            set delta [expr $currentDelay - $requiredDelay]
              
            set abs_delta [expr abs($delta)]
            set results($abs_delta)  [get_db [getBufferPath $delayCollection] .base_cell.name]
            set done 0
            if { [update_buffer $buffer [expr $requiredDelay - $currentDelay]] == true} {
                set changes [expr $changes+1]
                set update_timing true
            }
        }
                                    

        set delayCollection [get_dataline $delaylineNum]
        set currentDelay [get_db $delayCollection .path_delay]

       
        set message "${message}# Updated cells: $changes\n"
        set message "${message}# Final delay: $currentDelay\n"
        set message "${message}# Final error: [expr 100 * [expr ($currentDelay - $required_delay($delaylineNum))/$required_delay($delaylineNum)]]%\n"
        set message "${message}#################################################################################\n"
        puts $message    
    }

    proc tunePath { delaylineNum } {
        global BASE_DESIGN
        global buffer2time
        global time2buffers
        global required_delay
        timing::check_constraints_mode

        if {[llength [array names buffer2time] ] == 0 } {
            analyze_buffer_delays
        }
        set_db eco_update_timing true
        set requiredDelay $required_delay($delaylineNum)
        set delayCollection [get_dataline $delaylineNum]
        set currentDelay [get_db $delayCollection .path_delay]
        set buffers [getBufferPath $delayCollection]
   
        

        set done 1
        set been "none"
        array set results {} 
        set message "#################################################################################\n"
        set message "${message}# Tuning data delayline: $delaylineNum\n"
        set message "${message}# Required delay: $required_delay($delaylineNum)\n"
        set message "${message}# Initial delay: $currentDelay\n"
        set message "${message}# Initial error: [expr 100 * [expr ($currentDelay - $required_delay($delaylineNum))/$required_delay($delaylineNum)]]%\n"
        set update_timing true
        set changes 0
        set removed 0
        if { $update_timing == true } {
            set delayCollection [get_dataline $delaylineNum]
            set currentDelay [get_db $delayCollection .path_delay] 
            if { $currentDelay > $requiredDelay } {
                set excess_buffers  [expr ($currentDelay - $requiredDelay) / ( $currentDelay / [llength $buffers])]
                if { $excess_buffers  > 1 } {
                    set stride [ expr int([llength $buffers] / $excess_buffers) ]
                    set names   [get_db $buffers .name ]
                    for { set i 0} { $i<[llength $buffers]} {set i [expr $i + $stride]} {
                        set_db  [lindex $buffers $i] .dont_touch false
                        eco_delete_repeater -insts  [get_db [lindex $buffers $i] .name]
                        set removed [expr $removed  +1]
                    }
                }

            }

        }
        if { $removed > 0 } {
            set delayCollection [get_dataline $delaylineNum]
            set currentDelay [get_db $delayCollection .path_delay]
            set buffers [getBufferPath $delayCollection]
            set update_timing false
        }
        foreach buffer $buffers  {
            if { $update_timing == true } {
                set delayCollection [get_dataline $delaylineNum]
                set currentDelay [get_db $delayCollection .path_delay] 
            }
            set delta [expr $currentDelay - $requiredDelay]
              
            set abs_delta [expr abs($delta)]
            set results($abs_delta)  [get_db [getBufferPath $delayCollection] .base_cell.name]
            set done 0
             set update_timing false
            if { [update_buffer $buffer [expr $requiredDelay - $currentDelay]] == true} {
                set changes [expr $changes+1]
                set update_timing true
            } 
        }
                                    

        set delayCollection [get_dataline $delaylineNum]
        set currentDelay [get_db $delayCollection .path_delay]
 
    }
    
    proc getBufferPath {collection} {
        set path [get_db $collection .timing_points]
        set buffers {}
        foreach hop $path {
            set instance [get_db $hop .pin.inst]
            if { [get_db $instance .is_buffer]} {
                if {[get_db $instance .name ] != [get_db [lindex $buffers end] .name]} {
                    lappend buffers $instance
                }
            }
        }
        return $buffers
    }
}
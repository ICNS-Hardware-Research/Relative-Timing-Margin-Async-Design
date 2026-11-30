#**************************************************************************************
# Copyright 2026 The University of Manchester
# This code is part of a set of technology independent scripts to allow a design to be ported
# between processes / libraries without sharing proprietery information. 
#**************************************************************************************
if { [info exist firm::loaded] == 1 } {
	namespace delete firm::
	puts "Updating firm"
}
namespace eval firm {
    set loaded 1
    # Map an instance/row orientation to the row flip it needs (R0-type or MX-type)
    proc _rowFlipClass { orient } {
        switch -- $orient {
            R0   - MY   - N - FN { return R0 }
            r0   - my   - n - fn { return r0 }
            MX   - R180 - S - FS { return MX }
            mx   - r180 - s - fs { return mx }
            default              { return "" }
        }
    }
    proc _snapToRow { x y width flipClass } {
        set bestRow  ""
        set bestDist ""
        set rows [get_db rows]
        foreach row $rows {
            if { [_rowFlipClass [get_db $row .orient]] ne $flipClass } { continue }
            set r [get_db $row .rect]
            if { [llength $r] == 1 } { set r [lindex $r 0] }
            lassign $r rllx rlly rurx rury
            if { $x < $rllx || ($x + $width) > $rurx } { continue }
            set d [expr { abs($rlly - $y) }]
            if { $bestDist eq "" || $d < $bestDist } {
                set bestDist $d
                set bestRow  $row
                set bestLlx  $rllx
                set bestLly  $rlly
            }
        }
        if { $bestRow eq "" } { return "" }

        set siteW [get_db [get_db $bestRow .site.size] .x]
        set sx [expr { $bestLlx + round(($x - $bestLlx) / $siteW) * $siteW }]
        
        return [list $sx $bestLly]
    }
  
    proc dump_macro {{filename ""}} {
		if { $filename == "" } {
			set filename "[get_db [get_db current_design] .name]_preplace.tcl"
		}
		
		set fp [open $filename w]
		set required [get_db insts -if { .base_cell.class != "core_endcap*" &&  .base_cell.class != "core_spacer*" } ]
		set lowestY  99999
		set lowestY_inst ""
		set lowestX  99999
		set lowestXs_inst ""
	    set highestY  -99999
		set highestY_inst ""
		set highestX  -99999
		set highestX_inst ""   
		# Find the lower left instance of a instance inside endcaps
		foreach inst [get_db insts -if { .base_cell.class != "core_endcap*" } ] {
			set location [get_db $inst .location ]
			set x [get_db $location .x ]
			set y [get_db $location .y ]
			if {  $y  < $lowestY } {
				if { [get_db $inst .base_cell.class ] !=  "core_welltap" } {
					set lowestY $y
					set lowestY_inst $inst
				}				
			} 
			if {  [get_db $inst .bbox.ur.y]  > $highestY } {
				if { [get_db $inst .base_cell.class ] !=  "core_welltap" } {
					set highestY  [get_db $inst .bbox.ur.y] 
					set highestY_inst $inst
				}				
			} 

			if {  $x  < $lowestX } {
				set lowestX $x
				set lowestX_inst $inst
			}

			if {  [get_db $inst .bbox.ur.x]   > $highestX } {
				set highestX  [get_db $inst .bbox.ur.x]
				set highestX_inst $inst
			} 
		}
		puts "BBOX $lowestX $lowestY $highestX $highestY" 
		puts "macro will be rebased to 0 0"	 
		set instances ""
		foreach inst  [get_db insts -if { .base_cell.class != "core_endcap*" &&  .base_cell.class != "core_spacer*" } ] {
			set orient  [get_db $inst .orient ]
			set x [expr [get_db $inst .bbox.ll.x ] - $lowestX ]
			set y [expr [get_db $inst .bbox.ll.y ] - $lowestY ]
			if { [expr [expr $x >= 0] && [expr $y >= 0 ] && [expr [get_db $inst .bbox.ur.x ] <= $highestX]  && [expr [get_db $inst .bbox.ur.y ] <= $highestY ] ]  } {
				set instances "$instances[get_db $inst .name] $x $y [get_db $inst .orient ]\n"
			}
		}
		#puts "Lowest row instance $lowestY_inst"
		#puts "Left most instance $lowestX_inst"
		
		puts $fp "core_bbox 0.0 0.0 [expr $highestX - $lowestX] [expr  $highestY -  $lowestY]  bottom_row_orient [_rowFlipClass [get_db $lowestY_inst .orient]]"

		puts  $fp $instances
		close $fp
	}
    proc place_firm_macros { filename  } {
        delete_all_power_preroutes
        ve::unplace_all
        tech::add_endcaps
        
        set ll [get_db current_design .core_bbox.ll]
        set x  [get_db $ll .x]
        set y  [get_db $ll .y]
        set li [get_db insts -if { .bbox.ll.x == $x && .bbox.ll.y == $y }]
        set ur [get_db current_design .core_bbox.ur]
        set rx [get_db $ur .x] 
        set ri [lindex [get_db insts -if { .bbox.ur.x == $rx  } ] 0]
        puts "ll [get_db $li .bbox] ur [get_db $ri .bbox]"
        set availiable_width [expr [get_db $ri .bbox.ll.x]  - [get_db $li .bbox.ur.x ]]

        set macro_range {}
        array set spec [ve::getSpec]
        set message ""
        set bounds {}
        set gap -1
        set x [get_db $li .bbox.ur.x]
        
        for {set i [expr $spec(num_exps) - 1 ]} { $i >= 0 } {set i [expr $i -1 ]} {            
            set name [ve::getBASE_DESIGN $i]
            set lx $x
            place_firm_macro $filename $name $x $y
            set message "${message}\ninst: $name $x $y"
            foreach inst  [get_db insts  -if {.place_status != unplaced &&  .base_cell.lib_cells.pin_count > 0  }] {
                set rx  [get_db $inst  .bbox.ur.x]
                if { $rx > $x } {
                    lappend bounds [list $x $rx]
                    set x $rx
                }
            } 
            lappend macro_range [list $lx $x] 
            set macro_width [expr $x - $lx ]
            if { $gap == -1 } {
                puts "Macro width: $macro_width avaliable width: $availiable_width "
                set gap [expr $availiable_width - ($spec(num_exps) * $macro_width)]
                puts "Spare space: $gap"
                set gap [expr $gap / ($spec(num_exps) -1)]
                set gap [expr int($gap/[get_db sites .size.x ]) * [get_db sites .size.x ]]
                puts "Spacing: $gap"
            }
            set x [expr $x + $gap]
        }
        puts "Macro width: $macro_width  gap: $gap"
        puts $macro_range
        puts $message
       # puts $bounds
    }
   
    proc place_firm_macro { filename name {x UNDEFINED} {y UNDEFINED} } {
        puts "Running place_firm_macro $name $x $y "
        array set tap_locations {}
        if { ![file exists $filename] } {
            puts "ERROR: placeMacro: file '$filename' not found"
            return
        }
  
        set fp [open $filename r]
        set originX ""
        set entries {}
        while { [gets $fp line] >= 0 } {
            set line [string trim $line]
            if { $line eq "" || [string index $line 0] eq "#" } { continue }
            if { [regexp {^core_bbox\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+bottom_row_orient\s+(\S+)} \
                    $line -> originX originY bboxW bboxH bottomOrient] } {
                continue
            }
            if { [regexp {^(\S+)\s+(\S+)\s+(\S+)\s+(\S+)} $line -> instName ix iy orient] } {
                lappend entries [list $instName $ix $iy $orient]
            } else {
                puts "WARNING: placeMacro: could not parse line: $line"
            }
        }
        close $fp

        if { $originX eq "" } {
            puts "ERROR: placeMacro: no valid 'core_bbox llx lly w h bottom_row_orient o' line in $filename"
            return
        }

        # Snap the requested base to a row matching the block's bottom-row orientation
        set flipClass [_rowFlipClass $bottomOrient]
        if { $flipClass eq "" } {
            puts "ERROR: placeMacro: bottom_row_orient '$bottomOrient' is not a row orientation"
            return
        }
        puts "_snapToRow $x $y $bboxW $flipClass"
        set snapped [_snapToRow $x $y $bboxW $flipClass]
        if { $snapped eq "" } {
            puts "ERROR: placeMacro: no $flipClass row spans x=$x to [expr {$x + $bboxW}]"
            return
        }
        lassign $snapped baseX baseY

        puts "INFO: placeMacro: requested ($x, $y) snapped to ($baseX, $baseY) on a $flipClass row"
        puts "INFO: placeMacro: block bbox {$baseX $baseY [expr {$baseX + $bboxW}] [expr {$baseY + $bboxH}]}"

        # Place every instance relative to the new base
        set placed 0
        set missing 0
        puts "INFO: moving macro"
        foreach e $entries {
            lassign $e instName ix iy orient
            set fullName "${name}${instName}"
            set inst [get_db insts $fullName]
            if { $inst eq "" } {
                if { [ string first "WELLTAP" $instName] < 0 } { 
                    puts "WARNING: placeMacro: instance '$fullName' not found!"
                    incr missing
                } else {
                    set pos [expr { $baseX + ($ix - $originX) }]
                    set tap_locations($pos) 1
                }
                continue
            }

            set newX [expr { $baseX + ($ix - $originX) }]
            set newY [expr { $baseY + ($iy - $originY) }]
            set_db $inst .location [list $newX $newY]
            set_db $inst .orient $orient
            set_db $inst .place_status fixed
            incr placed
        }

        puts "INFO: placeMacro: placed $placed instances under '$name', $missing not found"
        puts "Need taps at [array names tap_locations]"
        set welltap_cells [tech::get_welltap]
        set welltap  [get_db [lindex $welltap_cells 0] .name]
        set wtW [get_db [lindex $welltap_cells 0] .bbox.dx] 
        set lly [get_db current_design .core_bbox.ll.y ]
        set ury [get_db current_design .core_bbox.ur.y ]
        set pd  [get_db [lindex [get_db power_domains ] 0] .name]
        foreach posX [array names tap_locations] { 
            if {[is_common_ui_mode] == 1 } {
                add_well_taps -cell $welltap \
                            -cell_interval $::cfg_env(WELLTAP_SPACING) \
                            -area [list $posX $lly [expr $posX + $wtW] $ury]  \
                            -prefix WELLTAP  \
                            -power_domain $pd	
            } else {
                puts "I shouldn't be here!"
                addWellTap -cell  $welltap -cellInterval $::cfg_env(WELLTAP_SPACING) -powerDomain $pd -area [list $posX $lly [expr $posX + $wtW] $ury] -fixedGap
            }
        }
    }

}
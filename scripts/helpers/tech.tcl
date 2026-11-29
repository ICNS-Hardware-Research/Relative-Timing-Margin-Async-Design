#**************************************************************************************
# Copyright 2026 The University of Manchester
# This code is part of a set of technology independent scripts to allow a design to be ported
# between processes / libraries without sharing proprietery information. 
#**************************************************************************************

puts "Loading helpers/technology.tcl:  technology independent functions "

if { [info exist tech::loaded] == 1 } {
	namespace delete tech::
	puts "Updating tech"
}
namespace eval tech {
	set loaded 1
    set triple_well -1
    set routing_layers [get_db layers * -if { .type == routing}] 
	set done_setup 0
	set welltap ""
	array set _cell_sig_cache {}
	proc _setupEndcaps { {primary_lib ""} } {
		#The following are for  edges
		if { $primary_lib == ""} {
			set  primary_lib $::cfg_env(PRIMARY_LIB)
		}
		set_db  add_endcaps_right_edge 			[get_db [get_db base_cells *${primary_lib}* -if { .class == core_endcap_right_edge } ] .name ]
		set_db  add_endcaps_left_edge  		 	[get_db [get_db base_cells *${primary_lib}* -if { .class == core_endcap_left_edge }  ] .name ]
		set_db  add_endcaps_top_edge 		 	[get_db [get_db base_cells *${primary_lib}* -if { .class == core_endcap_top_edge } ] .name ]
		set_db  add_endcaps_bottom_edge  		  [get_db [get_db base_cells *${primary_lib}* -if { .class == core_endcap_bottom_edge } ] .name ]

		#The following are for concave corners i.e. one that enclose cells
		set_db  add_endcaps_left_top_edge       [get_db [get_db base_cells *${primary_lib}* -if { .class == core_endcap_left_top_edge } ] .name ]
		set_db  add_endcaps_right_top_edge      [get_db [get_db base_cells *${primary_lib}* -if { .class == core_endcap_right_top_edge}] .name ]
		set_db  add_endcaps_left_bottom_edge    [get_db [get_db base_cells *${primary_lib}* -if { .class == core_endcap_left_bottom_edge}] .name ]
		set_db  add_endcaps_right_bottom_edge   [get_db [get_db base_cells *${primary_lib}* -if { .class == core_endcap_right_bottom_edge}] .name ]
		
		#The following are for convex corners i.e. one that surround macros
		set_db  add_endcaps_left_bottom_corner  [get_db [get_db base_cells *${primary_lib}* -if { .class == core_endcap_left_bottom_corner}] .name ]
		set_db  add_endcaps_right_bottom_corner [get_db [get_db base_cells *${primary_lib}* -if { .class == core_endcap_right_bottom_corner}] .name ]
		set_db  add_endcaps_right_top_corner 	[get_db [get_db base_cells *${primary_lib}* -if { .class == core_endcap_right_top_corner}] .name ]
		set_db  add_endcaps_left_top_corner     [get_db [get_db base_cells *${primary_lib}*  -if { .class == core_endcap_left_top_corner}] .name ]
		set welltap_cells 						[get_db base_cells *${primary_lib}* -if { .class ==  core_welltap}] 
		set tech::done_setup 1
	}

    proc get_welltap { {lib ""} } {
		if { [llength [ve::get_supplies]] == 0 } {
			puts "ERROR: when running tech::get_welltap power nets were not defined]"
			return
		}
        if {$lib=="" } {set lib $::cfg_env(PRIMARY_LIB)}
        set welltaps [get_db base_cells  *${lib}* -if { .class ==  core_welltap} ]        
		foreach tap $welltaps {
            set pins [get_db $tap .pg_base_pins ]
            set routable_pins []
            foreach pin $pins {
                set name [file tail [get_db $pin .name]]
                foreach physical [get_db $pin .physical_pins.layer_shapes.layer ] {
                    if { [expr [lsearch [get_db layers * -if { .type == routing}]  $physical] >= 0 ] && [expr [lsearch $routable_pins $name] < 0 ] }  {
                        lappend routable_pins $name
                    }
                }  
            }
            if {[llength $routable_pins]>2} {
               set tech::triple_well 1
            }
			set possibles([llength $routable_pins]) $tap
        }
        if { $tech::triple_well == -1} {
            set tech::triple_well 0
        }
		set num_supply_nets [llength [ve::get_supplies]]
		if { [info exists possibles($num_supply_nets)] !=0 } {
			set tech::welltap [get_db $possibles($num_supply_nets) .name]
			return $possibles($num_supply_nets)
		}
    }
	proc add_endcaps {{lib ""}} {
		if {$lib=="" } {set lib $::cfg_env(PRIMARY_LIB)}
		if { $tech::done_setup == 0 } {
			_setupEndcaps $lib
		}
		::add_endcaps -prefix "ENDCAP"
        
		
		if { $tech::triple_well == -1 } {
            get_welltap $lib
        }
        if { $tech::triple_well } {
		    check_endcaps -triple_well 
        } else {
            check_endcaps
        }
	}
	proc add_welltaps { { lib ""} } {
		if { $lib == "" } {set lib $::cfg_env(PRIMARY_LIB) }
		if { [ llength [get_db insts ENDCAP*]] == 0 } {
			if { $tech::done_setup == 0 } {
				_setupEndcaps $lib
			}
			::add_endcaps -prefix "ENDCAP"
		}
        if {$tech::welltap == ""} {
            set tech::welltap [get_db [tech::get_welltap $lib] .name ]
        }
        if { $tech::triple_well == 1 } {
		    check_endcaps -triple_well 
        } else {
            check_endcaps
        }
        
        set strips [expr [get_db current_design  .core_bbox.dx] /  $::cfg_env(WELLTAP_SPACING) ]
		set full_distance [expr floor($strips) * $::cfg_env(WELLTAP_SPACING)]
		set remainder [expr [get_db current_design  .core_bbox.dx] - $full_distance ]
		set remainder [expr $remainder - [get_db [get_db base_cells -if { .name == $tech::welltap }] .bbox.dx ]]
		set offset [expr $remainder / 2.0 ]
		add_well_taps -cell $tech::welltap -cell_interval $::cfg_env(WELLTAP_SPACING)  \
			-prefix WELLTAP  \
			-in_row_offset $offset -fixed_gap 
	}
	proc delete_welltaps {} {
		if { $tech::welltap == "" } {
			tech::get_welltap
		}
		set insts [get_db insts -if { .base_cell.name == $tech::welltap} ]
		if  {[llength $insts] >0 } {
			set_db $insts .dont_touch false
			delete_obj $insts
		}	
	}
	
	proc delete_endcaps {}  {
	   _setupEndcaps

	  foreach edge [list   top left right bottom] {
		set comps  [get_db  add_endcaps_${edge}_edge]
		if { [llength $comps] > 0 } {
			delete_filler -cells $comps
		}
	  }
	  foreach edge [list   top bottom] {
	  	foreach side [list   left right] {
	  		foreach type [list   edge corner] {
	  			set comps  [get_db  add_endcaps_${side}_${edge}_${type}]
				if { [llength $comps] > 0 } {
	  				delete_filler -cells $comps
				}
	  		}
	  	}
	  }
	}

    proc get_layer_name { layerNum } {
		set routing [get_db layers * -if { .type == routing}] 
		set layerName [get_db layers [get_db $routing .name]  -if { .route_index == $layerNum } ]
		return [get_db $layerName .name]
	}
	proc _getFillers {{max 128} {min 1} {type "fill"}} {
		set cap_cells  [get_db base_cells -if { .class ==  core_spacer  && .name == *CAP*} ]
		set fill_cells  [get_db base_cells -if { .class ==  core_spacer  && .name != *CAP*} ]
		if { $type == "both" } {
			set fill_cells [concat $cap_cells $fill_cells ]
		} else {
			if { $type == "cap" } {
				set fill_cells $cap_cells
			}
		}
		
		array unset sized
		foreach filler $fill_cells {
			set width [get_db $filler .bbox.dx]
			if { [info exists sized($width)] == 0 } {
				set sized($width) [list $filler]
			} else {
				set sized($width)  [lappend sized($width) $filler]
			}
		}
		
		set ordered [lsort -real -decreasing [array names sized]]
		set smallest [lindex $ordered end] 
		set cells []
		foreach size $ordered {
			set x [expr floor($size / $smallest)]
			if { $x >= $min  && $x <= $max } {
				set cells [concat $cells [get_db $sized($size) .name ]]
			}
		}
		return $cells
	}

	proc _getMaximalStripePair { layer w d {table_idx 0}} {
		if { [string is int $layer] == 1 } {
			set layer_name [tech::get_layer_name $layer ]
		} else {
			set layer_name $layer
		}
		set layer  [get_db layers $layer_name] 
		if {$layer eq ""} {
			puts "ERROR: Layer '$layer_name' not found in the design."
			return -1
		}

		set layer_type [get_db $layer .type]
		if {$layer_type ne "routing"} {
			puts "ERROR: Layer '$layer_name' is of type '$layer_type', not a routing layer."
			return -1
		}
		set all_tables [get_db $layer .spacing_tables]

		# all_tables is double-wrapped: { {table0 table1} }
		# unwrap the outer list
		set all_tables [lindex $all_tables 0]

		if {[llength $all_tables] == 0} {
			set sp [get_db $layer .min_spacing]
			puts "WARNING: No spacing tables on '$layer_name', returning min_spacing=$sp"
			return $sp
		}

		if {$table_idx >= [llength $all_tables]} {
			puts "ERROR: table_idx=$table_idx out of range \
				([llength $all_tables] tables available)."
			return -1
		}

		set table [lindex $all_tables $table_idx]
 		foreach row $table {
			if {[lindex $row 0] eq "WIDTH"} {
				lappend rows $row
			} else {
				if {[lindex $row 0] eq "PARALLELRUNLENGTH"} {
					set parallel_lengths $row
					for {set i 1} {$i < [llength $row]} {incr i} {
						if { $d >= [lindex  $row $i] } {
							set pindex $i 
						}
					}
					#puts "Length $d   bin $pindex  $parallel_lengths"
				} else {
					#puts "Stripped $row"
				}
			}
    	}
		set pindex [expr $pindex + 1]
		set widest 0
		set i 0
		foreach row $rows {
			incr i
			set mw [lindex $row 1]
			set sp [lindex $row $pindex ]
			#puts "$row  - mw: $mw sp:$sp w: $w"
			
			if {[expr  [expr ($mw + $sp) * 2  ]   > $w ] || [ expr $i == [llength $rows]] } {
				#puts  "STOP mw: $mw sp:$sp w: $w [llength $rows]"
				set bw [expr [expr ($w - $sp)/2 ] - [lindex $row 2] ]  
				set bw [expr [expr ($w - $sp -$sp)/2 ] - [lindex $row 2] ] 
				set bs $sp 
				set bo [expr  [lindex $row 2] / 2]
				break
			}

		}
		set offset [expr [expr $w - $bw - $bw - $bs] / 2]
		puts "layer $layer_name width: $bw spacing: $bs offset: $offset"
		return [list "layer" $layer_name  "width" $bw "spacing" $bs "offset" $offset ]

	} 
	proc _get_cell_signature { bc } {
		variable _cell_sig_cache
		set key [get_db $bc .name]
		if { [info exists _cell_sig_cache($key)] } { return $_cell_sig_cache($key) }

		set sig {}

		# Pin shapes: name, layer, geometry (this also covers pin position)
		foreach pin [get_db $bc .base_pins] {
			set pname [lindex [split [get_db $pin .name] "/"] end]
			foreach pp [get_db $pin .physical_pins] {
				foreach ls [get_db $pp .layer_shapes] {
		#			if { [get_db $ls .layer.type] == "routing"} { continue }				
					set layer [get_db $ls .layer.name]
					
					foreach shp [get_db $ls .shapes] {
						lappend sig [list PIN $pname $layer [_shape_coords $shp]]
					}
					
				}
			}
		}

		# Obstruction shapes on all layers
		foreach ls [get_db $bc .obs_layer_shapes] {
			set layer [get_db $ls .layer.name]
			if { [string first vt [string tolower $layer] ] >= 0 } {
				set layer VT
			}
		#	if { [get_db $ls .layer.type] == "routing"} { continue }
			foreach shp [get_db $ls .shapes] {
								

				lappend sig [list OBS $layer [_shape_coords $shp]]
			}
		}

		# Sort so ordering differences between cells don't matter
		set sig [lsort $sig]
		set _cell_sig_cache($key) $sig
		return $sig
	}

	# Normalise shape coordinates (rect, else polygon, else path) to fixed precision
	proc _shape_coords { shp } {
		set c [get_db $shp .rect]
		if { $c eq "" } { set c [get_db $shp .polygon] }
		if { $c eq "" } { set c [get_db $shp .path] }
		set out {}
		foreach v [join [join $c]] { lappend out [format %.4f $v] }
		return $out
	}

	proc get_swappable_buffer { inst } {
		variable _cell_sig_cache
		unset _cell_sig_cache 
		array set _cell_sig_cache {}
		set bc     [get_db $inst .base_cell]
		set width  [get_db $bc .bbox.dx]
		set height [get_db $bc .bbox.dy]
		set ref_sig [_get_cell_signature $bc]

		set candidates [get_db base_cells * -if { .is_buffer && .bbox.dx == $width && .bbox.dy == $height && .dont_use == false }]

		set swaps {}
		foreach cand $candidates {
			if { [_get_cell_signature $cand] eq $ref_sig } {
				lappend swaps $cand
			}
		}

    	return $swaps
	}

	proc getBuffersPhysicallySized { } {
		set buffers [get_db base_cells  -if {.is_buffer  && .dont_use == false} ]  
		foreach buffer $buffers {
			set width [get_db $buffer .bbox.dx]
			if { [info exists widths($width)] == 0 }  {
				set widths($width) []
			}
			lappend widths($width) $buffer
		}
		foreach size [lsort [array names widths] ] {
			puts "$size [get_db $widths($size) .name]"
		}
		return [array get widths ]
	}

	proc getTapColumns { } {
		set tie_cells [get_db insts * -if {.base_cell.class ==  core_welltap && .place_status==fixed}] 
		array set cols  {}
		foreach cell $tie_cells {
			set x [get_db $cell .bbox.ll.x]
			set w [get_db $cell .bbox.dx]
			set pos [list $x $w]
			if {  $pos ni [array names cols ] } {			
				set cols($pos) 1
			}
		}
		set ret [array names cols] 
		set ret [lsort -index 0 -increasing -real $ret]
		return  $ret
	}

    proc add_filler_cells { {max 64} {type "fill"}} {
		
		# Add filler cells from large to small - skip the X1 on the first pass as in preference we woulsn't use them
		add_fillers -base_cells [tech::_getFillers $max 2 $type ]
		# Add X1 fillers if we need to
		add_fillers -base_cells [tech::_getFillers 1 1 "fill" ]
	}

	proc delete_filler_cells { } {
		delete_filler  -cells [get_db [get_db base_cells * -if { .class ==  core_spacer}] .name ] 
	}

	proc add_power_rings { high} {
		set tl [get_db layers * -if { .type == routing  & .route_index == $high}] 
		set low [expr $high - 1]
		set bl [get_db layers * -if { .type == routing  & .route_index == $low}]
		
		set width [ get_db current_design .bbox.dx]
		set height [ get_db current_design .bbox.dy]
        set margin [expr [expr [ get_db current_design .bbox.dy] -  [ get_db current_design .core_bbox.dy]] /2.0]

		if { [get_db $tl .direction] == "horizontal"} {
			array set horizontal [tech::_getMaximalStripePair $high $margin $width]
			array set vertical   [tech::_getMaximalStripePair $low $margin $height]
		} else {
			array set  horizontal [tech::_getMaximalStripePair $low $margin $width]
			array set  vertical   [tech::_getMaximalStripePair $high $margin $width]			
		}

		puts " horizontal"
		add_rings -nets [get_db [ve::get_supplies] .name] \
			-layer   [list top $horizontal(layer)   bottom $horizontal(layer)   left $vertical(layer)   right $vertical(layer) ] \
			-offset  [list top $horizontal(offset)  bottom $horizontal(offset)  left $vertical(offset)  right $vertical(offset) ] \
			-spacing [list top $horizontal(spacing) bottom $horizontal(spacing) left $vertical(spacing) right $vertical(spacing) ] \
			-width   [list top $horizontal(width)   bottom $horizontal(width)   left $vertical(width)   right $vertical(width) ] \
			-type core_rings -follow core
	}
	proc _split_by_pitch {taps} {
		set groups {}
		set cur [list [lindex [lindex $taps 0] 0]]
		set pitch ""
		foreach t [lrange $taps 1 end] {
			set d [format %.4f [expr { [lindex $t 0]  - [lindex $cur end 0]}]]
			if {$pitch eq "" || $d == $pitch} {
				set pitch $d
				lappend cur [lindex $t 0]
			} else {
				lappend groups $cur
				set cur [list [lindex $t 0] ]
				set pitch ""
			}
		}
		lappend groups $cur
		return $groups
	}
	proc add_power_stripes { high {per_tap 2}} {
		set low [expr $high -1 ]
		set tl [get_db layers * -if { .type == routing  & .route_index == $high}] 
		set bl [get_db layers * -if { .type == routing  & .route_index == $low }]
		set width  [ get_db current_design .bbox.dx]
		set height [ get_db current_design .bbox.dy]

		set taps [tech::getTapColumns]
		set margin [lindex [lindex $taps 0] 1]
		set groups [_split_by_pitch $taps]
		if { [get_db $tl .direction] == "horizontal"} {
			array set horizontal [tech::_getMaximalStripePair $high $margin $width]
			array set vertical   [tech::_getMaximalStripePair $low $margin $height]
		} else {
			array set  horizontal [tech::_getMaximalStripePair $low $margin $width]
			array set  vertical   [tech::_getMaximalStripePair $high $margin $width]			
		}

		foreach group $groups {
			set pitch [expr [expr [lindex [lindex $group 1] 0] -  [lindex [lindex $group 0] 0]] / $per_tap]
			add_stripes -nets [get_db [ve::get_supplies] .name] \
				-layer $vertical(layer) \
				-direction vertical \
				-width $vertical(width)\
				-spacing $vertical(spacing)\
				-set_to_set_distance $pitch  \
				-start [expr [lindex $group 0] + $vertical(offset)] \
				-stop [expr [lindex $group end] + $margin] 

		}
		set number [expr floor ([expr [ get_db current_design .core_bbox.dy] / $pitch ])]
		set number [expr $number -1 ]
		set dist [expr $number * $pitch]
		
		set offset [expr [expr ([ get_db current_design .core_bbox.dy] - $dist)/2 ] + [ get_db current_design .core_bbox.ll.y]]
		
		add_stripes -nets [get_db [ve::get_supplies] .name] \
			-layer $horizontal(layer) \
			-direction horizontal \
			-width $horizontal(width)\
			-spacing $horizontal(spacing)\
			-set_to_set_distance $pitch \
			-start $offset \
			-stop [ get_db current_design .core_bbox.dy]
		
		puts "pitch $pitch  layer: $horizontal(layer) width: $horizontal(width) spacing: $horizontal(spacing) start: $offset stop: [ get_db current_design .core_bbox.dy] "
		puts "height: [ get_db current_design .core_bbox.dy] spread: $dist offset: $offset"
	}

	proc add_power_pins { { layer 6 } } {
		set tl [get_db layers * -if { .type == routing  & .route_index == $layer}] 
		set power 	 [get_db [get_db nets -if {.is_power==true && .is_physical_only==true}] .special_wires  -if { .layer.route_index == $layer }]
		set ground 	 [get_db [get_db nets -if {.is_ground==true && .is_physical_only==true}] .special_wires  -if { .layer.route_index == $layer }]

		foreach sw [concat $power $ground] {			
			set ll  [get_db $sw .rect.ll]
			set ur  [get_db $sw .rect.ur]
			create_pg_pin  -name [get_db $sw .net.name ] -net  [get_db $sw .net.name] -geometry  $layer [lindex  $ll 0] [lindex  $ll 1 ] [lindex  $ur 0] [lindex  $ur 1 ]
		}
	}
	proc add_port_buffers { } {
		
		if { [info exists ::INPUT_BUFFERS] == 0 || $::INPUT_BUFFERS == "" } {
			if { [info exists ::IO_BUFFERS] == 0 || $::IO_BUFFERS == "" } {
				array set sized [tech::getBuffersPhysicallySized]
				set names [lsort [array names sized]]
				set bc [get_db $sized([lindex $names 4 ]) .name  ]
				set INPUT_BUFFERS [get_db $sized([lindex $names 4 ]) .name  ]
				puts "TECH: Using $INPUT_BUFFERS for I buffers"
			} else {
				set INPUT_BUFFERS $::IO_BUFFERS
			}
		} else {
			set INPUT_BUFFERS $::INPUT_BUFFERS
		}
		if { [info exists ::OUTPUT_BUFFERS] == 0 || $::OUTPUT_BUFFERS == "" } {
			if { [info exists IO_BUFFERS] == 0 || $IO_BUFFERS == "" } {
				array set sized [tech::getBuffersPhysicallySized]
				set names [lsort [array names sized]]
				set OUTPUT_BUFFERS [get_db $sized([lindex $names 4 ]) .name  ]
				puts "TECH: Using $OUTPUT_BUFFERS for O buffers"
				
			}
		} else {
			set OUTPUT_BUFFERS $::OUTPUT_BUFFERS
		}
		puts "$OUTPUT_BUFFERS"
		puts "$INPUT_BUFFERS"
	    add_io_buffers  -port -exclude_clock_nets  -in_cells $INPUT_BUFFERS -status fixed -suffix "_I_BUF"
    	add_io_buffers  -port -exclude_clock_nets -out_cells $OUTPUT_BUFFERS -status fixed -suffix  "_O_BUF"
	}
	proc delete_port_buffers {} {
		set i [get_db [get_db insts *_I_BUF* ] .name]
		set o [get_db [get_db insts *_O_BUF* ] .name]

		set toplevel [list] 
		foreach name [concat $i $o] {
			if { [string first / $name ] <0 } {
				lappend toplevel $name
				
			}
		}
		delete_buffer -buffer $toplevel
		puts "TECH: Removed [llength $toplevel] IO buffers - $toplevel"

	}
	proc add_tie_cells {} {
		set tl [lindex [get_db [get_db base_cells *$::cfg_env(PRIMARY_LIB)*  -if { .class==core_tie_low  }] .name] 0]
		set th [lindex [get_db [get_db base_cells *$::cfg_env(PRIMARY_LIB)*  -if { .class==core_tie_high  }] .name] 0]
		set_db add_tieoffs_cells  [list $tl $th]
		set_db add_tieoffs_max_distance 10
		set_db add_tieoffs_max_fanout   10
		add_tieoffs  -prefix TIE
	}
	proc disable_clk_buffers { } {
		set clkb  [get_db base_cells *CLK* -if { .is_buffer == true}] 
		set ckb [get_db base_cells *CK* -if { .is_buffer == true}] 
	    if { [llength $clkb] > 0  ||  [llength $ckb] >0 } { 
			if {[llength $clkb] > 0} {
				puts "TECH: Disabled clock buffers:  [get_db $clkb .name]"
				set_db $clkb .dont_use true
			}
			if {[llength $ckb] > 0} {
				puts "TECH: Disabled clock buffers:  [get_db $ckb .name]"
				set_db $ckb .dont_use true
			}
		} else {
			puts "TECH: ERROR tech No clock buffer detected"
		}

		set clki [get_db base_cells *CLK* -if { .is_inverter == true}] 
		set cki [get_db base_cells *CK* -if { .is_inverter == true}] 
		
		if { [llength $clki] > 0  ||  [llength $cki] >0 } { 
			if {[llength $clki] > 0} {
				puts "TECH: Disabled clock inverters:  [get_db $clki .name]"
				set_db $clkb .dont_use true
			}
			if {[llength $ckb] > 0} {
				puts "TECH: Disabled clock inverters:  [get_db $cki .name]"
				set_db $cki .dont_use true
			}
		} else {
			puts "TECH: ERROR tech No clock buffer detected"
		}
	}

	proc setup_clock_tree { {high 6}} {

		set_db design_top_routing_layer $high
		set_db design_bottom_routing_layer 2
		set_db cts_target_max_transition_time_top 50
		set_db cts_target_max_transition_time_trunk 50
		set_db cts_target_max_transition_time_leaf 50

		set chk [get_db [get_db base_cells *CLK* -if { .is_buffer == true}] .name]
		if { [llength $chk] > 0 } {
			set_db cts_buffer_cells ${chk}
		} else {
			set_db cts_buffer_cells [get_db [get_db base_cells *CK* -if { .is_buffer == true}] .name]
		}
		set chk [get_db [get_db base_cells *CLK* -if { .is_inverter == true}] .name]
		if { [llength $chk] > 0 } {
			set_db cts_inverter_cells ${chk}
		} else {
			set_db cts_inverter_cells [get_db [get_db base_cells *CK* -if { .is_inverter == true}] .name]
		}
		set_db cts_max_fanout 20
		set_db cts_target_skew 25

		foreach b [get_db cts_buffer_cells * ] {
				set_db [ get_db base_cells $b ] .dont_use false
		}
		foreach b [get_db cts_inverter_cells * ] {
				set_db [ get_db base_cells $b ] .dont_use false
		}
		foreach b [get_db cts_clock_gating_cells * ] {
				set_db [ get_db base_cells $b ] .dont_use false
		}
		set ndrs [get_db [get_db route_rules -if { .name != default } ] .name]
		if { [lsearch  $ndrs cts_2w2s] ==-1 } {
			create_route_rule -name cts_2w2s   -width_multiplier [list [tech::get_layer_name 2 ] 2  [tech::get_layer_name 3] 2  [tech::get_layer_name 4] 2 ] -spacing_multiplier [list [tech::get_layer_name 2] 2  [tech::get_layer_name 3] 2  [tech::get_layer_name 4] 2 ]
		}
		if { [lsearch  $ndrs cts_2w2p5s] ==-1 } {
			create_route_rule -name cts_2w2p5s -width_multiplier [list [tech::get_layer_name 3] 2  [tech::get_layer_name 4] 2  [tech::get_layer_name 5] 2 ] -spacing_multiplier [list [tech::get_layer_name 3] 2.5  [tech::get_layer_name 4] 2.5 [tech::get_layer_name 5] 2.5]
		}
		if { [lsearch  $ndrs cts_2w4s] ==-1 } {
			create_route_rule -name cts_2w4s   -width_multiplier [list [tech::get_layer_name 5] 2  [tech::get_layer_name 6] 2 ]   -spacing_multiplier [list [tech::get_layer_name 5] 4  [tech::get_layer_name 6] 4 ] 
		}
		set rts [get_db [get_db route_types * ] .name]
		if { [lsearch $rts cts_leaf] == -1 } {
			create_route_type -name cts_leaf   -em_route_rule cts_2w2s -top_preferred_layer [tech::get_layer_name 3] -bottom_preferred_layer [tech::get_layer_name 2]
		}
		if { [lsearch $rts cts_trunk] == -1 } {
			create_route_type -name cts_trunk  -em_route_rule cts_2w2p5s -top_preferred_layer  [tech::get_layer_name 4] -bottom_preferred_layer  [tech::get_layer_name 3]
		}
		if { [lsearch $rts cts_top] == -1 } {
			create_route_type -name cts_top    -em_route_rule cts_2w4s -top_preferred_layer  [tech::get_layer_name 4] -bottom_preferred_layer [tech::get_layer_name 3]
		}
		set_db timing_analysis_type ocv
		set_db cts_route_type_top  cts_top
		set_db cts_route_type_trunk cts_trunk
		set_db cts_route_type_leaf  cts_leaf
		commit_clock_tree_route_attributes
		
		if {[llength [get_db clock_trees]] == 0} {
			create_clock_tree_spec -keep_all_sdc_clocks -out_file clock_trees.spec
		}
	}

	proc is_colored { } {
		set ret false
		foreach layers [get_db [get_db layers -if { .type==routing}] .num_masks] {
			if {$layers > 0} {
				set ret true 
			}
		}
		return $ret
	}
}
    
    
    
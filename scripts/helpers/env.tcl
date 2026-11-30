#**************************************************************************************
# Copyright 2026 The University of Manchester
# This code is part of a set of technology independent scripts to allow a design to be ported
# between processes / libraries without sharing proprietery information. 
#**************************************************************************************

#***************************************************************************************
# This file is sourced and will either import specific environment variables to TCL variables
# or if the variable doesn't exist in the environment it will default to a predefined value.
#
#***************************************************************************************
puts "Loading helpers/env.tcl:  setup environment"

set report ""
proc addReport { line } {
  global report
  set report "${report}${line}\n"
} 


proc reset_cfg_env { } {
  puts "reset_cfg_env"
  if { [info exists ::cfg_env] == 1  } {
    
    foreach name [array names ::cfg_env] {
      
      upvar 1 $name raw
      if { [info exists raw] == 1} {
        if { $name != "VE_HOME"  && $name != "BASE_DIR" } {
         unset raw
        }
      }
    }
    unset ::cfg_env
  }
  array set ::cfg_env {}
  set ::cfg_env(VE_HOME) $::env(VE_HOME)
}


proc set_cfg_env { name {default ""} } {
    global cfg_env
    upvar 1 $name raw
    puts "|${name} | [info exists ::env($name)]"
    if { [info exists raw] } {
        set cfg_env($name) $raw
        addReport "NOTE: $name set to $cfg_env($name) from existing tcl"
    } else {
      if { [info exists ::env($name)] } {
        # split on whitespace, collapsing runs of spaces/tabs
        set cfg_env($name) [regexp -inline -all -- {\S+} $::env($name)]
        set raw $cfg_env($name)
        addReport "NOTE: $name set to $cfg_env($name) from linux environment"
      } else {
          set cfg_env($name) $default
          set raw $default
          addReport "NOTE: $name set to $default (default)"
      }
    }
    return $cfg_env($name)
}

proc _if_exists { filename } {
  if { [file exists $filename] == 1} {
    return $filename
  }
  return ""
}

proc load_cfg_env  {} {
    global cfg_env
    set primary_variables [list "BASE_DIR" "VE_HOME"  ]

    foreach param $primary_variables {
      set_cfg_env $param
       
    }

    set_cfg_env LOGICAL_PATH        $cfg_env(VE_HOME)/logical
    set_cfg_env INCLUDE_PATH        $cfg_env(BASE_DIR)/include 
    set_cfg_env TOP_DESIGN          "UNDEFINED"   
    set_cfg_env TOP_DESIGN_VC       $cfg_env(LOGICAL_PATH)/$cfg_env(TOP_DESIGN).vc
    set_cfg_env IMPLEMENTAION_DIR   $cfg_env(BASE_DIR)/implementation
    set_cfg_env CONSTRAINTS_PATH    $cfg_env(BASE_DIR)/constraints
    set_cfg_env DEF_FLOORPLAN       [_if_exists $cfg_env(BASE_DIR)/constraints/$cfg_env(TOP_DESIGN).def]
    set_cfg_env FLOORPLAN_FILE      [_if_exists $cfg_env(BASE_DIR)/constraints/$cfg_env(TOP_DESIGN).fp]
    set_cfg_env FLOORPLAN_DIMENSIONS ""
    set_cfg_env POWER_INTENT        [_if_exists $cfg_env(BASE_DIR)/constraints/$cfg_env(TOP_DESIGN).upf]
    set_cfg_env MMMC_FILE           [_if_exists $cfg_env(BASE_DIR)/constraints/$cfg_env(TOP_DESIGN)_mmmc.tcl]
    set_cfg_env LEF_FILES           "UNDEFINED"
    set_cfg_env TOP_RT_LAYER        6
    set_cfg_env WELLTAP_SPACING     "UNDEFINED"
    set_cfg_env IO_BUFFER           "UNDEFINED"
    set_cfg_env I_BUFFER            $cfg_env(IO_BUFFER)
    set_cfg_env O_BUFFER            $cfg_env(IO_BUFFER)
    set_cfg_env FIRM_MACRO_FILE     ""
    set_cfg_env PRIMARY_LIB         "UNDEFINED"
    set_cfg_env PROCESS_NODE        28
    set_cfg_env GDS_LAYER_MAP        ""
    set_cfg_env GDS_MERGE_FILES      ""

}

proc report_cfg_env { } {
  if { [info exists ::cfg_env(TOP_DESIGN)] == 1 } {
    puts "/***************************************************
/ Summary of variables used in implementation $::cfg_env(TOP_DESIGN)
/***************************************************/"
  } else   {
    puts "/***************************************************
/ Summary of variables used in implementation UNDEFINED TOP_DESIGN
/***************************************************/"  
  }
  
  foreach key [lsort [array names ::cfg_env]] {
    puts "${key}:\t$::cfg_env($key)"
  }
}
proc check_cfg_env { {quiet ""}} {
  set errors []
  foreach element [array names ::cfg_env ] {
    if {[string first "/" $::cfg_env($element)] >=  0} {
      foreach file [regexp -inline -all --  {\S+} $::cfg_env($element)] {
        if { [file exists $file] == 0 } {
          set err  "ENV_ERROR: $element $file - file does not exist"
          if {$quiet == "" } {
            puts $err
          }
          lappend  errors $err
        }
      }
    }
  }
  return $errors
}

reset_cfg_env
load_cfg_env
report_cfg_env 
check_cfg_env

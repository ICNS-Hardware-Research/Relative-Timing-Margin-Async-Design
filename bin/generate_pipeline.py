#!/usr/bin/env python3
import argparse
import datetime
import getpass
import math
import os
import sys
import pipeline_diagram
import pipeline_docs

cli = argparse.ArgumentParser()
cli.add_argument("-t","--target_delay", help="Add target target delay ", type=int, action="append", default=[])
cli.add_argument("-r","--range", help="Range of experiments (+- percent) default 50 percent ", type=int, default=50)
cli.add_argument("-s","--step", help="step size within range ( percent) ", type=int, default=5)
cli.add_argument("-b","--buffer_delay", help="Typical buffer delay", type=float, default=9)
cli.add_argument("-m","--mousetrap_delay", help="Delay between req hitting latch D and disabling latch", type=float, default=0)
cli.add_argument("-x","--mux4_delay", help="Delay through mux4 (assuming select preset)", type=float, default=20)
cli.add_argument("-l","--clk2q_latch", help="Delay through mux4 (assuming select preset)", type=float, default=20)
cli.add_argument("-o","--output_dir", help="Base directory for all generated files (include/, setup/, doc/, implementation/). Default: current directory", default=".")
cli.add_argument("-d","--doc_template", help="HTML skeleton the documentation is built from. Default: doc_templates/pipeline_doc_template.html next to this script", default=None)
cli.add_argument("-c","--compact", help="Share delay buffer across target_delays", action="store_true",  default=False)



args=cli.parse_args()

def out(*parts):
    """Path inside the output directory"""
    return os.path.join(args.output_dir, *parts)

delays_required=[]

commandline=sys.argv[0]+" "
for td in args.target_delay:
    commandline+="--target_delay="+str(td)+" "
commandline+="--range="+str(args.range)+" "
commandline+="--step="+str(args.step)+" "
commandline+="--buffer_delay="+str(args.buffer_delay)+" "
commandline+="--mux4_delay="+str(args.mux4_delay)+" "
commandline+="--mousetrap_delay="+str(args.mousetrap_delay)+" "
commandline+="--clk2q_latch="+str(args.clk2q_latch)+" "
commandline+="--compact="+str(args.clk2q_latch)
if args.compact:
    commandline+=" --compact"
if args.output_dir != ".":
    commandline+=" --output_dir="+args.output_dir
if args.doc_template:
    commandline+=" --doc_template="+args.doc_template
total_buffers=0
diagram_lines=[]

delay_table=[]
for target in args.target_delay:
    row=[]
    for p in range(args.range, -args.range - args.step , -args.step):

        value=target/((p/100.0)+1)
        value=int(value*1000.0)
        value=value/1000.0
        row.append((p,value))
        if not args.compact:
            if value not in delays_required:
                delays_required.append(value)
        else:
            delays_required.append(value)
    delay_table.append((target,row))

num=0     
if not args.compact:
    delays_required.sort(key=float)     
for d in ("include", "setup", "doc", "implementation", "constraints"):
    os.makedirs(out(d), exist_ok=True)

with open(out("setup","core.setup"),"w") as fdelay:
    fdelay.write("export VE_HOME="+os.path.abspath(os.path.dirname(sys.argv[0])+"/..")+"\n")
    fdelay.write("export LOGICAL_PATH=${VE_HOME}/logical\n")
    fdelay.write("export CONSTRAINTS_PATH=\n")
    fdelay.write("export IMPLEMENTATION_DIR=${BASE_DIR}/implementation\n")
    fdelay.write("export INCLUDE_PATH=${BASE_DIR}/include\n")
    fdelay.write("export MMMC_FILE=\n")
    fdelay.write("export LEF_FILES=\"\"\n")
    fdelay.write("export PRIMARY_LIB=\"\"\n")
    fdelay.write("export GDS_LAYER_MAP=\"\"\n")
    fdelay.write("export GDS_MERGE_FILES=\"\"\n")
    fdelay.write("export WELLTAP_SPACING=\"\"\n")

for s in ["pipeline", "VE_block", "VE_block_firm"]:
    with open(out("setup",s+".setup"),"w") as fdelay:
        fdelay.write("#!/usr/bin/env bash\n")
        fdelay.write("# DO NOT MODIFY ---------------------------------------------\n")
        fdelay.write("SOURCE=${BASH_SOURCE[0]}\n")
        fdelay.write("while [ -L \"$SOURCE\" ]; do  # resolve $SOURCE until the file is no longer a symlink\n")
        fdelay.write("  BASE_DIR=$( cd -P \"$( dirname \"$SOURCE\" )\" >/dev/null 2>&1 && pwd )\n")
        fdelay.write("  SOURCE=$(readlink \"$SOURCE\")\n")
        fdelay.write("  [[ $SOURCE != /* ]] && SOURCE=$DIR/$SOURCE # if $SOURCE was a relative symlink, we need to resolve it relative to the path where the symlink file was located\n")
        fdelay.write("done\n")
        fdelay.write("BASE_DIR=$( cd -P \"$( dirname \"$SOURCE\" )\" >/dev/null 2>&1 && pwd )\n")
        fdelay.write("#---------------------------------------------\n")
        fdelay.write("export BASE_DIR=`dirname $BASE_DIR`\n")
        fdelay.write(". ${BASE_DIR}/setup/core.setup\n")
        if s == "VE_block_firm":
            fdelay.write("export TOP_DESIGN=VE_block\n")
            fdelay.write("export TOP_DESIGN_VC=${BASE_DIR}/setup/VE_block_firm.vc\n")
            fdelay.write("export CDS_LOG_DIR=${BASE_DIR}/implementation/${TOP_DESIGN}/cds/logs\n")

            fdelay.write("export FIRM_MACRO_FILE=${IMPLEMENTATION_DIR}/pipeline/deliverables/firm/pipeline_firm_macro.tcl\n")
        else:
            fdelay.write("export TOP_DESIGN="+s+"\n")
            fdelay.write("export TOP_DESIGN_VC=${VE_HOME}/logical/${TOP_DESIGN}.vc\n")
            fdelay.write("export FIRM_MACRO_FILE=\"\"\n")
        fdelay.write("export POWER_INTENT=${BASE_DIR}/constraints/${TOP_DESIGN}.upf\n")
        fdelay.write("export FLOORPLAN_DIMENSIONS=\"<dx_core> <dy_core> <margin>\"\n")


for s in ["pipeline", "VE_block"]:
    with open(out("constraints",s+".upf"),"w") as fdelay:
        fdelay.write("# ==============================================================================\n")
        fdelay.write("# Power Intent Script (UPF 2.1)\n")
        fdelay.write("# Top-Level Domain: pd_top\n")
        fdelay.write("# ==============================================================================\n")
        fdelay.write("upf_version 2.1\n")
        fdelay.write("# ------------------------------------------------------------------------------\n")
        fdelay.write("# Power Domain - -include_scope ties the domain to the current design scope\n")
        fdelay.write("# ------------------------------------------------------------------------------\n")
        fdelay.write("create_power_domain pd_top -include_scope\n")
        fdelay.write("\n")
        fdelay.write("# ------------------------------------------------------------------------------\n")
        fdelay.write("# Supply Ports - only primary power and ground\n")
        fdelay.write("# ------------------------------------------------------------------------------\n")
        fdelay.write("create_supply_port VDD -direction in -domain pd_top\n")
        fdelay.write("create_supply_port VSS -direction in -domain pd_top\n")
        fdelay.write("\n")
        fdelay.write("# ------------------------------------------------------------------------------\n")
        fdelay.write("# Supply Nets - only primary rails needed; well bias reuses these directly\n")
        fdelay.write("# ------------------------------------------------------------------------------\n")
        fdelay.write("create_supply_net VDD -domain pd_top\n")
        fdelay.write("create_supply_net VSS -domain pd_top\n")
        fdelay.write("\n")
        fdelay.write("# ------------------------------------------------------------------------------\n")
        fdelay.write("# Supply Net Connections - primary rails connected to external ports\n")
        fdelay.write("# ------------------------------------------------------------------------------\n")
        fdelay.write("connect_supply_net VDD -ports {VDD}\n")
        fdelay.write("connect_supply_net VSS -ports {VSS}\n")
        fdelay.write("\n")
        fdelay.write("# ------------------------------------------------------------------------------\n")
        fdelay.write("# Supply Set - nwell and pwell reference VDD/VSS directly\n")
        fdelay.write("# No separate VPW_P/VPW_N nets needed\n")
        fdelay.write("# ------------------------------------------------------------------------------\n")
        fdelay.write("create_supply_set ss_top \\\n")
        fdelay.write("    -function {power  VDD} \\\n")
        fdelay.write("    -function {ground VSS} \\\n")
        fdelay.write("    -function {nwell  VSS} \\\n")
        fdelay.write("    -function {pwell  VSS}\n")
        fdelay.write("\n")
        fdelay.write("# ------------------------------------------------------------------------------\n")
        fdelay.write("# Port States - only VDD and VSS have external ports\n")
        fdelay.write("# ------------------------------------------------------------------------------\n")
        fdelay.write("add_port_state VDD \\\n")
        fdelay.write("    -state {LOW_V  0.7} \\\n")
        fdelay.write("    -state {STD_V  0.8} \\\n")
        fdelay.write("    -state {HIGH_V 0.9} \n")
        fdelay.write("\n")
        fdelay.write("add_port_state VSS \\\n")
        fdelay.write("    -state {GND 0.0}\n")
        fdelay.write("\n")
        fdelay.write("set_port_attributes \\\n")
        if (s == "pipeline\n"):
            fdelay.write("    -ports {SE SI SO CLK ENABLE_L1 PRIME_L2}\\\n")
        else:
            fdelay.write("    -ports {SE SI SO CLK ENABLE_L1 PRIME_L2 SO_EXT SO_RET}\\\n")
        fdelay.write("    -receiver_supply ss_top \\\n")
        fdelay.write("    -driver_supply ss_top\n")
        fdelay.write("# ------------------------------------------------------------------------------\n")
        fdelay.write("# Associate the supply set to the power domain as its primary supply\n")
        fdelay.write("# Done last so ss_top is fully defined before being linked to pd_top\n")
        fdelay.write("# ------------------------------------------------------------------------------\n")
        fdelay.write("create_power_domain pd_top -update -supply {primary ss_top}\n")
        fdelay.write("\n")
        fdelay.write("# ------------------------------------------------------------------------------\n")
        fdelay.write("# Global Power State Table\n")
        fdelay.write("# ------------------------------------------------------------------------------\n")
        fdelay.write("\n")
        fdelay.write("add_power_state ss_top \\\n")
        fdelay.write("    -state {LOW_V  \\\n")
        fdelay.write("        -supply_expr {(ss_top.power  == {FULL_ON 0.7 0.7 0.7}) && \\\n")
        fdelay.write("                      (ss_top.ground == {FULL_ON 0.0 0.0 0.0})} \\\n")
        fdelay.write("        -simstate NORMAL} \\\n")
        fdelay.write("    -state {STD_V  \\\n")
        fdelay.write("        -supply_expr {(ss_top.power  == {FULL_ON 0.8 0.8 0.8}) && \\\n")
        fdelay.write("                      (ss_top.ground == {FULL_ON 0.0 0.0 0.0})} \\\n")
        fdelay.write("        -simstate NORMAL} \\\n")
        fdelay.write("    -state {HIGH_V \\\n")
        fdelay.write("        -supply_expr {(ss_top.power  == {FULL_ON 0.9 0.9 0.9}) && \\\n")
        fdelay.write("                      (ss_top.ground == {FULL_ON 0.0 0.0 0.0})} \\\n")
        fdelay.write("        -simstate NORMAL} \n")
        fdelay.write("\n")
        fdelay.write("\n")
        fdelay.write("# Domain states (the \"power modes\" MSMV needs): reference ss_top's states.\n")
        fdelay.write("add_power_state pd_top -domain \\\n")
        fdelay.write("    -state {LOW_V  -logic_expr {ss_top == LOW_V}} \\\n")
        fdelay.write("    -state {STD_V  -logic_expr {ss_top == STD_V}} \\\n")
        fdelay.write("    -state {HIGH_V -logic_expr {ss_top == HIGH_V}}\n")
for s in ["pipeline", "VE_block"]:
    with open(out("constraints",s+".sdc"),"w") as fdelay:
        fdelay.write("set period 1000\n")
        fdelay.write("create_clock -name clk -period $period [get_ports CLK]\n")
        fdelay.write("\n")
        fdelay.write("set_clock_uncertainty -setup 75 [all_clocks]\n")
        fdelay.write("set_clock_uncertainty -hold  50 [all_clocks]\n")
        fdelay.write("set_clock_transition 50 [all_clocks] \n")         
        fdelay.write("\n")
        fdelay.write("\n")
        fdelay.write("set nonclk_inputs [remove_from_collection [all_inputs] [get_ports CLK]]\n")
        fdelay.write("\n")
        fdelay.write("set_driving_cell -lib_cell $::cfg_env(I_BUFFER) [all_inputs]\n")
        fdelay.write("set_input_delay  -clock clk [expr {$period/4.0}] $nonclk_inputs\n")
        fdelay.write("set_output_delay -clock clk [expr {$period/4.0}] [all_outputs]\n")
        fdelay.write("set_load 5.0 [all_outputs]\n")


with open(out("setup","VE_block_firm.vc"),"w") as fdelay:
    fdelay.write("+incdir+${INCLUDE_PATH} +libext+.v+.sv\n")
    fdelay.write("${IMPLEMENTATION_DIR}/pipeline/deliverables/model/verilog/pipeline_pnr.v\n")
    fdelay.write("${LOGICAL_PATH}/VarExperiment/verilog/VE_block.sv\n")

with open(out("implementation","helpers.tcl"),"w") as fdelay:
    fdelay.write("#----------------------------------------------------------------------\n")
    fdelay.write("# Load technology independent helpers\n")
    fdelay.write("#----------------------------------------------------------------------\n")
    fdelay.write("if { [ info exists VE_HOME ] == 0 } {\n")
    fdelay.write("    if { [ info exists ::env(VE_HOME) ]  == 1 } {\n")
    fdelay.write("        set VE_HOME $env(VE_HOME)\n")
    fdelay.write("    } else {\n")
    fdelay.write("        puts \"VE_HOME must be set before executing innovus_stylus.tcl or genus_stylus.tcl\"\n")
    fdelay.write("    }\n")
    fdelay.write("}\n")
    fdelay.write("puts \"NOTE: uncomment BOTH set tcl_interactive lines to reduce noise!\"\n")
    fdelay.write("#set tcl_interactive false\n")
    fdelay.write("source  ${VE_HOME}/scripts/helpers/env.tcl\n")
    fdelay.write("source  $cfg_env(VE_HOME)/scripts/helpers/ve.tcl\n")
    fdelay.write("source  $cfg_env(VE_HOME)/scripts/helpers/timing.tcl\n")
    fdelay.write("source  $cfg_env(VE_HOME)/scripts/helpers/tech.tcl\n")
    fdelay.write("source  $cfg_env(VE_HOME)/scripts/helpers/firm.tcl\n")
    fdelay.write("source  $cfg_env(BASE_DIR)/setup/required_delays.tcl\n")
    fdelay.write("if {[file exists  $cfg_env(BASE_DIR)/setup/site.tcl] } {\n")
    fdelay.write("    source $cfg_env(BASE_DIR)/setup/site.tcl\n")
    fdelay.write("}\n")
    fdelay.write("#set tcl_interactive true\n")
    fdelay.write("report_cfg_env\n")


with open(out("setup","required_delays.tcl"),"w") as fdelay:
    fdelay.write("# This contains the expected delay for each part of the experiment\n")
    dl=0
    for value in args.target_delay:
            fdelay.write("set required_req("+str(dl)+") "+str(value)+"\n")
            dl=dl+1
    dl=0
    for value in delays_required:
        fdelay.write("set required_delay("+str(dl)+") "+str(value)+"\n")
        dl=dl+1
    
    fdelay.close()

with open(out("include","delays.v"),"w") as fdelay:
    longest_req = max(args.target_delay) 
    gc=math.ceil((longest_req-args.mux4_delay-args.mousetrap_delay)/args.buffer_delay)
    req_buffers=gc
    tap_delays=sorted(args.target_delay)
    taps = []
    for d in args.target_delay:
        taps.append( math.ceil((d - args.mux4_delay - args.mousetrap_delay)/args.buffer_delay) )
    
    fdelay.write("/**************************************************\n* Generated: "+str(datetime.datetime.now())+"\n* Generated by: "+getpass.getuser()+"\n* COmmand line:\n*    "+commandline+"\n*********************************************/\n\n")
    fdelay.write("(* preserve = \"true\" *) logic ["+str(gc)+":0] intermediate_req;\n")
    fdelay.write("(* preserve = \"true\" *) `LOGIC_BUFFER u_dl_req["+str(gc)+":1] (.Z(intermediate_req["+str(gc )+":1]), .A(intermediate_req["+str(gc-1)+":0]) );\n")
    fdelay.write("(* preserve = \"true\" *) `LOGIC_MUX4  u_mux (.Z(l2_req),\n") 
    fdelay.write("    .D0(intermediate_req["+str(taps[0])+"]), .D1(intermediate_req["+str(taps[1])+"]), .D2(intermediate_req["+str(taps[2])+"]), .D3(intermediate_req["+str(taps[3])+"]),\n") 
    fdelay.write("    .S0(delay_ctrl[0]), .S1(delay_ctrl[1])\n") 
    fdelay.write(");\n\n")


    if(args.compact==False):
        for value in delays_required:
            gc=math.ceil((value-args.mousetrap_delay)/args.buffer_delay)
            total_buffers=total_buffers+gc
            diagram_lines.append(dict(target=value, buffers=gc))
            fdelay.write("// delayline "+str(num)+" Target: "+str(round(value,7))+" num_buffers "+str(gc)+" -> "+str(gc* args.buffer_delay)+"\n")
            fdelay.write("(* preserve = \"true\" *) wire["+str(gc)+":1] delayElement"+str(num)+";\n")
            fdelay.write("(* preserve = \"true\" *) `LOGIC_BUFFER  u_delay"+str(num)+"["+str(gc)+":1] (.Z({delayed_data["+str(num)+"],delayElement"+str(num)+"["+str(gc-1)+":1]}),   .A({delayElement"+str(num)+"["+str(gc-1)+":1],intermediate_data["+str(num)+"]}));\n\n")
            num=num+1
    else:
        num_delaylines = int(((2*args.range) / args.step) + 1)
        print(num_delaylines)
        print(len(delays_required))
        last_tap=len(args.target_delay)-1
        num=0   
        
        for dl in range(num_delaylines):
            tap_delays=[]
            gc=[]
            for tap in range (len(args.target_delay)):
                value=delays_required[(tap*num_delaylines)+dl]
                value=value-args.mux4_delay
                tap_delays.append(value)    
                gc.append(int(((value-args.mousetrap_delay)/args.buffer_delay)+0.5))

            value=delays_required[(last_tap*num_delaylines)+dl]  
            fdelay.write("/**************************************************\n* Generated: "+str(datetime.datetime.now())+"\n* Generated by: "+getpass.getuser()+"\n* Command line\n*    "+commandline+"\n*********************************************/\n\n")
          
            fdelay.write("// delayline "+str(num)+" Target: "+str(round(value,7))+" num_buffers "+str(gc[last_tap])+" -> "+str(gc[last_tap]* args.buffer_delay)+"\n")
            fdelay.write("(* preserve = \"true\" *) wire["+str(gc)+":1] delayElement"+str(num)+";\n")
            fdelay.write("(* preserve = \"true\" *) `LOGIC_BUFFER  u_delay"+str(num)+"["+str(gc[last_tap])+":1] (.Z(delayElement"+str(num)+"["+str(gc[last_tap])+":1]}),   .A({delayElement"+str(num)+"["+str(gc[last_tap]-1)+":1],intermediate_data["+str(num)+"]}));\n")
            fdelay.write("(* preserve = \"true\" *) d`LOGIC_MUX4  u_mux_dl"+str(num)+" (\n    .Z(delayed_data["+str(num)+"]),\n") 
            for d in range(4):
                if ( d< len(tap_delays) ) :
                    fdelay.write("    .D"+str(d)+"(delayElement"+str(num)+"["+str(gc[d])+"]),\n")
                else:
                    fdelay.write("    .D"+str(d)+"(1'b0),\n")
            fdelay.write("    .S0(delay_ctrl[0]),\n    .S1(delay_ctrl[1])\n);\n") 
            num=num+1
            total_buffers=total_buffers+gc[last_tap]
            diagram_lines.append(dict(target=value, buffers=gc[last_tap], taps=list(gc)))
        fdelay.close()

    with open(out("include","system_defines"),"w") as fdelay:
        fdelay.write("/**************************************************\n* Generated: "+str(datetime.datetime.now())+"\n* Generated by: "+getpass.getuser()+"\n* Command line\n*    "+commandline+"\n*********************************************/\n\n")
        fdelay.write("`ifndef SYSTEM_DEFINES\n  `define SYSTEM_DEFINES 1\n")
        fdelay.write("  `define NUM_EXPS 7\n")
        fdelay.write("  `define DELAY_CTRL_BITS 2\n")
        if(args.compact==False):
            delays=len(delays_required)
        else:
            delays=int(len(delays_required)/len(args.target_delay))

        fdelay.write("  `define DATAPATH_WIDTH "+str(delays)+"\n") 
        fdelay.write("`endif\n\n")
        fdelay.write("//The library cells (LOGIC_BUFFER, LOGIC_MUX4 ...) are in cell_defines, which is never overwritten\n")
        fdelay.write("`include \"cell_defines\"\n")
        fdelay.close()

# The library cells live in their own file that is created once and then left alone,
# so that a technology mapping edited by hand survives later runs.
cell_defines=out("include","cell_defines")
if not os.path.exists(cell_defines):
    with open(cell_defines,"w") as fcell:
        fcell.write("/**************************************************\n* Created: "+str(datetime.datetime.now())+"\n* Created by: "+getpass.getuser()+"\n*\n"
                    "* Library cells used by the generated pipeline.\n"
                    "* generate_pipeline.py only creates this file if it does not exist.\n"
                    "* It is NEVER overwritten: edit it to map to a specific technology library\n"
                    "* (delete it to get these generic names back).\n*********************************************/\n\n")
        fcell.write("`ifndef CELL_DEFINES\n  `define CELL_DEFINES 1\n")
        fcell.write("  `define IP_DRIVER    PAD_DRIVER_I\n")
        fcell.write("  `define IO_DRIVER    PAD_DRIVER_IO\n")
        fcell.write("  `define LOGIC_BUFFER BUFFER\n")
        fcell.write("  `define LOGIC_MUX4   MUX4\n")
        fcell.write("  `define LOGIC_XNOR2  XNOR2\n")
        fcell.write("  `define LOGIC_INV    INV\n")
        fcell.write("`endif\n")
    print("Created "+cell_defines+" (edit it to map to your library; it will not be overwritten) by future runs")
else:
    print(cell_defines+" already exists - left unchanged")

pipeline_diagram.write_svg(out("doc","pipeline.svg"), taps=taps, req_buffers=req_buffers, lines=diagram_lines,
    buffer_delay=args.buffer_delay, mux4_delay=args.mux4_delay, mousetrap_delay=args.mousetrap_delay,
    clk2q_latch=args.clk2q_latch, delay_ctrl_bits=2, commandline=commandline, compact=args.compact)
pipeline_docs.write_html(out("doc","pipeline_doc.html"), svg_path=out("doc","pipeline.svg"), template=args.doc_template, parser=cli, args=args,
    commandline=commandline, table=delay_table, lines=diagram_lines, taps=taps, req_buffers=req_buffers,
    total_buffers=total_buffers)
print("Total buffers used "+str(total_buffers))

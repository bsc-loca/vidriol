#!/bin/bash
#use -batch as a flag to run in batch mode
#use -c as a flag to run in command line mode

INCLUDES=./../includes
RTL_DIR=./../rtl

CYCLES=-all
VLOG_FLAGS="-svinputport=compat"

rm -rf work

vlog $VLOG_FLAGS +acc=rn +incdir+ $INCLUDES/*.sv -F $RTL_DIR/*.f *.sv 

if [ -z "$1" ] 
then 
    vsim work.tb_top_icache -do "view wave" -do "run $CYCLES"
else
    vsim work.tb_top_icache $1 -do "run $CYCLES"
fi

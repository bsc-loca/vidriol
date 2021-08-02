#!/bin/bash
#use -batch as a flag to run in batch mode

INCLUDES=./../../includes
RTL_DIR=./../../rtl

CYCLES=-all
#VLOG_FLAGS="-svinputport=compat"
VLOG_FLAGS="-svinputport=compat +define+ICACHE_MONITOR"
#VLOG_FLAGS="+define+ICACHE_MONITOR"

rm -rf work

vlog $VLOG_FLAGS +acc=rn +incdir+ $INCLUDES/*.sv $RTL_DIR/icache_lfsr.sv *.sv 

if [ -z "$1" ] 
then 
    vsim work.tb_lfsr -do "view wave" -do "run $CYCLES"
else
    vsim work.tb_lfsr $1 -do "run $CYCLES"
fi

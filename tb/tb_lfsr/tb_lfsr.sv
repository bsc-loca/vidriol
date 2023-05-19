/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : tb_lfsr.sv
 * Organization   : Barcelona Supercomputing Center
 * Author(s)      : Neiel I. Leyva Santes. 
 * Email(s)       : neiel.leyva@bsc.es
 * References     : 
 * -----------------------------------------------
 * Revision History
 *  Revision   | Author    | Commit | Description
 *  ******     | Neiel L.  |        | 
 * -----------------------------------------------
 */

import drac_icache_pkg::*;

`timescale 1 ns/ 1 ns
module tb_lfsr();

`define LFSR tb_lfsr.__DUT__
parameter NUM_TESTS = 50000;

logic          clk     ;
logic          rstn    ;
logic          enable  ;
wayidx_t       way     ;

icache_lfsr __DUT__(
    .clk_i      ( clk    ),
    .rstn_i     ( rstn   ),
    .enable_i   ( enable ),
    .way_sel_o  ( way    )
);

initial clk  = 1'b1;
always #25 clk  = ~clk ;

/***********************************/
initial begin
    set();
    reset();
    
    for(int i = 0; i < NUM_TESTS; i++) begin
        test();
        #50;
    end

    displayResults();
 
    $finish;
end
/***********************************/

task automatic set;
    begin
        clk               <= 1'b1;
        rstn              <= 1'b0;
        enable            <= 1'b0;
        $display("\n*** Running testbench ***\n");
    end
endtask

task automatic reset;
    begin
        #50;
        rstn  <= 1'b1;
    end
endtask

task automatic test;
    begin
        #100
        enable            <= 1'b1;
        #50
        enable            <= 1'b0; 
    end
endtask

task automatic displayResults;
    begin
        $display ("---------------------------- \n");
        $display ("Absolute frequency, results: \n");
        $display ("---------------------------- \n");
        for (int i=0; i<ASSOCIATIVITY; i++ )begin
            $display ("way %0d : %0d \n",i, count_q[i]);
        end
    end
endtask


// Counters
logic [63:0] count_d [0:ASSOCIATIVITY-1] ;
logic [63:0] count_q [0:ASSOCIATIVITY-1] ;

genvar i;
generate
for ( i=0; i<ASSOCIATIVITY; i++ )begin 
    always_ff @(posedge clk or negedge rstn) begin 
        if (!rstn) 
            count_q[i] <= '0;
        else if(`LFSR.enable_i && `LFSR.shift_q[ASSOCIATIVITY_CLOG2-1:0] == i) 
            count_q[i] <= count_q[i]+1;
        else 
            count_q[i] <= count_q[i];
    end
end
endgenerate


endmodule



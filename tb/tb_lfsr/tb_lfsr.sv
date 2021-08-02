/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : tb_top_icache.sv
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

logic          clk     ;
logic          rstn    ;
logic          enable  ;
wayidx_t       way     ;

icache_lfsr __DUT__(
    .clk_i          ( clk    ),
    .rst_ni         ( rstn   ),
    .en_i           ( enable ),
    .refill_way_o   ( way    )
);

initial clk  = 1'b1;
always #25 clk  = ~clk ;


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

initial begin
    set();
    reset();
    test();
    test();
    test();
    test();
    test();
    test();
    test();
    //test();
    //test();
    //test();
    //test();
    //test();
    //test();
    //test();
    //test();
    //test();
    //test();
    //test();
    //test();
    //test();
    //test();
    //test();
    //test();
    #50;
    $finish;
end

task automatic test;
    begin
        #100
        enable            <= 1'b1;
        #50
        enable            <= 1'b0; 
    end
endtask




endmodule



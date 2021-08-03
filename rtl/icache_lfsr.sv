/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : icache_lfsr.sv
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

// Linear feedback shift register 8bit (lfsr)
module icache_lfsr (
    input  logic    clk_i           ,
    input  logic    rstn_i          ,
    input  logic    enable_i        ,
    output wayidx_t way_sel_o                
);

parameter N_WAY = 9;

logic [7:0] shift_d, shift_q;
logic shift_in;

// feedback polynomial  x^7 + x^3 + x^2 + x + 1    
assign shift_in = !(shift_q[7] ^ shift_q[3] ^ shift_q[2] ^ shift_q[1]);

// shift
assign shift_d  = (enable_i) ? {shift_q[6:0], shift_in} : shift_q;

// way selected
assign way_sel_o = shift_q[ICACHE_N_WAY_CLOG2-1:0];

// 
always_ff @(posedge clk_i or negedge rstn_i) begin 
    if (!rstn_i) shift_q <= '0;
    else         shift_q <= shift_d;
end

`ifdef ICACHE_MONITOR
    always_comb begin
        if (enable_i) $display ("lfsr: way selected : %h\n", way_sel_o);
        if (way_sel_o >= ICACHE_N_WAY) 
            $fatal (1,"lfsr: a way number out-of-range has been chosen, which is (0-%0d). The way selected was: %h\n", ICACHE_N_WAY-1, way_sel_o);
        //TODO:
        //if (N_WAY > 4'h8 ) $fatal(1,"WIDTH needs to be less than 8 because of the 8-bit LFSR");
    end
`endif

endmodule

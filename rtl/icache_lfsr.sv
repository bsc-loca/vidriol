/* -----------------------------------------------------------------------------
 * Copyright (c) 2021-2026 Barcelona Supercomputing Center (BSC)
 * SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
 *
 * Licensed under the Solderpad Hardware License v 2.1 (the "License"); you may
 * not use this file except in compliance with the License, or, at your option,
 * the Apache License version 2.0. You may obtain a copy of the License at
 * https://solderpad.org/licenses/SHL-2.1/
 *
 * Unless required by applicable law or agreed to in writing, any work
 * distributed under the License is distributed on an "AS IS" BASIS, WITHOUT
 * WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the
 * License for the specific language governing permissions and limitations
 * under the License.
 * -----------------------------------------------------------------------------
 * Project                  : Vidriol
 * File                     : icache_lfsr.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * Original code            : Neiel Leyva
 * Contributors             : Víctor Jiménez
 * -----------------------------------------------------------------------------
 */

// Linear feedback shift register 8bit (lfsr)
module icache_lfsr 
import `ICACHE_PKG_NAME::*;
#(
    parameter int unsigned  P_ASSOCIATIVITY     = `ICACHE_PKG_NAME::ASSOCIATIVITY    ,
    parameter int unsigned  P_ASSOCIATIVITY_IDX = $clog2(P_ASSOCIATIVITY)           ,
    parameter type          p_wayidx_t          = logic[P_ASSOCIATIVITY_IDX-1:0]
)
(
    input  logic        clk_i     ,
    input  logic        rstn_i    ,
    input  logic        enable_i  ,
    output p_wayidx_t   way_sel_o                
);

logic [7:0] shift_d, shift_q;
logic shift_in;

// feedback polynomial  x^7 + x^3 + x^2 + x + 1    
assign shift_in = !(shift_q[7] ^ shift_q[3] ^ shift_q[2] ^ shift_q[1]);

// shift
assign shift_d  = (enable_i) ? {shift_q[6:0], shift_in} : shift_q;

// random way selected
assign way_sel_o = shift_q[P_ASSOCIATIVITY_IDX-1:0];

// register 
always_ff @(posedge clk_i or negedge rstn_i) begin 
    if (!rstn_i) shift_q <= '0;
    else         shift_q <= shift_d;
end

`ifdef ICACHE_MONITOR
    //always_comb begin
    always_ff @(negedge clk_i) begin 
        if (enable_i) $display ("lfsr: way selected : %h\n", way_sel_o);
        if (way_sel_o >= ASSOCIATIVITY) 
            $fatal (1,"lfsr: a way out-of-range has been chosen, which is (0-%0d). The way selected was: %h\n", P_ASSOCIATIVITY-1, way_sel_o);
    end
`endif

endmodule

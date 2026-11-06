/* -----------------------------------------------------------------------------
 * Copyright (c) 2023-2026 Barcelona Supercomputing Center (BSC)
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
 * File                     : reg_ff_sr.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * Original code            : Neiel Leyva
 * -----------------------------------------------------------------------------
 */

module reg_ff_sr
#(
    parameter type vector_t = logic 
)(
    input  logic     clk   , // clock 
    input  logic     rstn  , // system reset
    input  logic     s     , // set value
    input  logic     r     , // reset value
    input  vector_t  d     , // input value
    output vector_t  q       // register value
);

logic reset;
assign reset = !rstn | r;

always_ff @(posedge clk or negedge rstn) begin
    if(!rstn)   q <= '0        ;
    else if (r) q <= '0        ;
    else        q <= s ? d : q ;
end

endmodule

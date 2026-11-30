/* -----------------------------------------------------------------------------
 * Copyright (c) 2022-2026 Barcelona Supercomputing Center (BSC)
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
 * File                     : vidriol_sram.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * Original code            : Neiel Leyva
 * Contributors             : Víctor Jiménez
 * -----------------------------------------------------------------------------
 */

module vidriol_sram
#(
    parameter P_SRAM_WIDTH = 32 , 
    parameter P_SRAM_DEPTH = 64  
)(
    input  logic                             clk_i       ,
    input  logic                             req_i       ,
    input  logic                             we_i        ,
    input  logic  [P_SRAM_WIDTH-1:0]         data_i      ,
    input  logic  [$clog2(P_SRAM_DEPTH)-1:0] addr_i      ,
    output logic  [P_SRAM_WIDTH-1:0]         data_o
);

logic [P_SRAM_WIDTH-1:0] memory [P_SRAM_DEPTH-1:0];

always_ff @(posedge clk_i) begin
    if(req_i) begin
        if(we_i)
            memory[addr_i] <= data_i;
        data_o <= memory[addr_i];
    end
end

endmodule


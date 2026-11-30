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
 * File                     : data_sram.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * Original code            : Neiel Leyva
 * Contributors             : Víctor Jiménez
 * -----------------------------------------------------------------------------
 */

module data_sram
    #(
        parameter int unsigned  P_ASSOCIATIVITY = `ICACHE_PKG_NAME::ASSOCIATIVITY            ,
        parameter int unsigned  P_WAY_WIDTH     = `ICACHE_PKG_NAME::WAY_WIDTH                ,
        parameter int unsigned  P_WAY_DEPTH     = `ICACHE_PKG_NAME::WAY_DEPTH                ,
        parameter int unsigned  P_INDEX_WIDTH   = $clog2(P_WAY_DEPTH)                       ,
        parameter type          p_nway_t        = logic[P_ASSOCIATIVITY-1:0]                ,
        parameter type          p_cline_t       = logic[P_WAY_WIDTH-1:0]                    , 
        parameter type          p_idx_t         = logic[P_INDEX_WIDTH-1:0]                  ,
        parameter type          p_data_o        = logic[P_ASSOCIATIVITY-1:0][P_WAY_WIDTH-1:0]
)
( 
    input   logic        clk_i  ,
    input   p_nway_t     req_i  , // way id - valid request
    input   logic        we_i   , // write enable
    input   p_cline_t    data_i ,
    input   p_idx_t      addr_i ,
    output  p_data_o     data_o  
);

// The srams are built according to the number of ways.
for (genvar k = 0; k < P_ASSOCIATIVITY; k++) begin: way
    vidriol_sram #(
        .P_SRAM_WIDTH ( P_WAY_WIDTH ) ,
        .P_SRAM_DEPTH ( P_WAY_DEPTH )
    ) sram_ (
        .clk_i   ( clk_i      ),
        .req_i   ( req_i[k]   ), // valid request
        .we_i    ( we_i       ), // write enable
        .data_i  ( data_i     ),
        .addr_i  ( addr_i     ),
        .data_o  ( data_o[k]  )
    );
end //way

endmodule


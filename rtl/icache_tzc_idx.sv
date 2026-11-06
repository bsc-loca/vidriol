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
 * File                     : icache_tzc_idx.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * Original code            : Neiel Leyva
 * Contributors             : Golnaz Korkian, Víctor Jiménez
 * -----------------------------------------------------------------------------
 */

// A trailing zero counter

module icache_tzc_idx
#(
    parameter int unsigned  P_ASSOCIATIVITY     = `ICACHE_PKG_NAME::ASSOCIATIVITY,
    parameter int unsigned  P_ASSOCIATIVITY_IDX = $clog2(P_ASSOCIATIVITY)           ,
    parameter type          p_nway_t            = logic[P_ASSOCIATIVITY-1:0]        ,
    parameter type          p_wayidx_t          = logic[P_ASSOCIATIVITY_IDX-1:0]                
)
(
  input  p_nway_t   in_i   ,
  output p_wayidx_t way_o   
);

// $assert (P_ASSOCIATIVITY == 4)
// else   $error(1, "iCache configuration error: icache_tzc_idx (decoder) associativity is 4. Recommendation to change the RTL in order to fit it!");

// zeros counter
always_comb begin
    way_o    = '0;
   /* if (in_i[0]) way_o = 2'b00;
    else if (in_i[1]) way_o = 2'b01;
    else if (in_i[2]) way_o = 2'b10;
    else if (in_i[3]) way_o = 2'b11;
    else way_o = '0;*/

    for (int unsigned i = 0; i < P_ASSOCIATIVITY; i++) begin
        if (in_i[i]) begin
            way_o = p_wayidx_t'(i);
            break ;
        end
    end
end

endmodule 

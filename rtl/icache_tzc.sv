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
 * File                     : icache_tzc.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * Original code            : Neiel Leyva
 * Contributors             : Golnaz Korkian, Víctor Jiménez
 * -----------------------------------------------------------------------------
 */

// A trailing zero counter

module icache_tzc 
#(
    parameter int unsigned  P_ARRAY_SIZE        = 0     ,
    parameter int unsigned  P_ARRAY_SIZE_IDX    = $clog2(P_ARRAY_SIZE),
    parameter type          p_array_t           = logic[P_ARRAY_SIZE-1:0] ,
    parameter type          p_idx_t             = logic[P_ARRAY_SIZE_IDX-1:0]                           
)(
  input  p_array_t in_i     , // array to evaluate
  output p_idx_t   sel_o    , // element from the array selected
  output logic   empty_o    // Asserted if all bits in in_i are zero
); 

// zeros counter
always_comb begin
    sel_o    = '0;
    /*if (in_i[0]) sel_o = 2'b00;
    else if (in_i[1]) sel_o = 2'b01;
    else if (in_i[2]) sel_o = 2'b10;
    else if (in_i[3]) sel_o = 2'b11;
    else sel_o = '0;*/
    
    for (int unsigned i = 0; i < P_ARRAY_SIZE; i++) begin
        if (in_i[i]) begin
            sel_o = p_idx_t'(i);
            break ;
        end
    end
end

assign empty_o = ~|in_i ;

endmodule 

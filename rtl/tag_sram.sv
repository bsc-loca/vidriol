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
 * File                     : tag_sram.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * Original code            : Neiel Leyva
 * Contributors             : Guillem Nieto, Víctor Jiménez
 * -----------------------------------------------------------------------------
 */

module tag_sram 
#(
        parameter int unsigned  P_ASSOCIATIVITY     = `ICACHE_PKG_NAME::ASSOCIATIVITY             ,
        parameter int unsigned  P_TAG_WIDTH         = `ICACHE_PKG_NAME::TAG_WIDTH                 ,
        parameter int unsigned  P_TAG_DEPTH         = `ICACHE_PKG_NAME::TAG_DEPTH                 ,        
        parameter int unsigned  P_TAG_INDEX_WIDTH   = $clog2(P_TAG_DEPTH)                        ,
        parameter type          p_nway_t            = logic[P_ASSOCIATIVITY-1:0]                 ,
        parameter type          p_tag_t             = logic[P_TAG_WIDTH-1:0]                     ,
        parameter type          p_tagidx_t          = logic[P_TAG_INDEX_WIDTH-1:0]               ,
        parameter type          p_vvec_t            = logic[P_TAG_DEPTH-1:0]                     ,
        parameter type          p_vtab_t            = logic[P_ASSOCIATIVITY-1:0][P_TAG_DEPTH-1:0],
        parameter type          p_data_o            = logic[P_ASSOCIATIVITY-1:0][P_TAG_WIDTH-1:0]
    )
(
    input  logic            clk_i   ,    
    input  logic            rstn_i  ,       
    input  p_nway_t         req_i   ,       
    input  logic            we_i    ,       
    input  logic            vbit_i  ,        
    input  logic            flush_i ,   
    input  p_tag_t          data_i  ,    
    input  p_tagidx_t       addr_i  ,
    input  p_nway_t         inv_clr_i ,   // Ways whose valid bit is cleared at set inv_idx_i (invalidation), independent of the tag port
    input  p_tagidx_t       inv_idx_i ,   // Set index of the invalidation
    output p_data_o         data_o  ,
    output p_nway_t         vbit_o  ,
    output p_vtab_t         vbit_tab_o
);

for (genvar i = 0; i < P_ASSOCIATIVITY; i++) begin: tag_way
    //------------------------------
    //         TAG Memory
    //------------------------------
    vidriol_sram #(
        .P_SRAM_WIDTH ( P_TAG_WIDTH ),
        .P_SRAM_DEPTH ( P_TAG_DEPTH )
    ) tag_way_ (
        .clk_i       ( clk_i        ),
        .req_i       ( req_i[i]     ),
        .we_i        ( we_i         ),
        .data_i      ( data_i       ),
        .addr_i      ( addr_i       ),
        .data_o      ( data_o[i]    )
    );
                
    //------------------------------
    //      Valid bit Vector
    //------------------------------
    p_vvec_t vbit_vec; 
    
    always_ff @(posedge clk_i) begin
        if(!rstn_i || flush_i) begin 
            vbit_vec  <= '0;
            vbit_o[i] <= '0;
        end 
        else begin
            // Invalidation: only clears the valid bit, so it does not need the tag port.
            if(inv_clr_i[i]) vbit_vec[inv_idx_i] <= 1'b0;
            // Tag port (fill write / read). Written after the clear: on the same set and way, the fill wins.
            if(req_i[i]) begin
                if(we_i) vbit_vec[addr_i] <= vbit_i;
                else vbit_o[i] <= vbit_vec[addr_i];
            end
        end
    end

    // Valid bit table
    assign vbit_tab_o[i] = vbit_vec;

end //tag_way

endmodule


/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : tag_sram.sv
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

module tag_sram 
import instance_icache_pkg::*;
#(
        parameter int unsigned  P_ASSOCIATIVITY     = instance_icache_pkg::ASSOCIATIVITY             ,
        parameter int unsigned  P_TAG_WIDTH         = instance_icache_pkg::TAG_WIDTH                 ,
        parameter int unsigned  P_TAG_DEPTH         = instance_icache_pkg::TAG_DEPTH                 ,        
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
    output p_data_o         data_o  ,        
    output p_nway_t         vbit_o  ,
    output p_vtab_t         vbit_tab_o
);

for (genvar i = 0; i < P_ASSOCIATIVITY; i++) begin: tag_way
    //------------------------------
    //         TAG Memory
    //------------------------------
    hpic_sram #(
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
        else if(req_i[i]) begin
            if(we_i) vbit_vec[addr_i] <= vbit_i;
            else vbit_o[i] <= vbit_vec[addr_i];
        end
    end

    // Valid bit table
    assign vbit_tab_o[i] = vbit_vec;

end //tag_way

endmodule


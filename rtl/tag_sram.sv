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
import drac_icache_pkg::*;
(
    input  logic            clk_i   ,    
    input  logic            rstn_i  ,       
    input  nway_t           req_i   ,       
    input  logic            we_i    ,       
    input  logic            vbit_i  ,        
    input  logic            flush_i ,   
    input  tag_t            data_i  ,    
    input  tagidx_t         addr_i  ,    
    output rdtagport_t      data_o  ,        
    output nway_t           vbit_o       
);

logic [TAG_INDEX-1:0] tagaddr;

// aling to 64byte mem block
assign tagaddr = addr_i[TAG_IDX_WIDTH-1:TAG_OFF];

for ( genvar i=0; i<ASSOCIATIVITY; i++ ) begin:tag_way
    //------------------------------
    //         TAG Memory
    //------------------------------
    sram #(
    TAG_WIDTH , // SRAM_WIDTH
    TAG_DEPTH   // SRAM_DEPTH   
    ) _tag_way_ (
        .clk_i       ( clk_i    ),
        .req_i       ( req_i[i] ),
        .we_i        ( we_i     ),
        .data_i      ( data_i   ),
        .addr_i      ( tagaddr  ),
        .data_o      ( data_o[i])
    );
                
    //------------------------------
    //      Valid bit Vector
    //------------------------------
    vvec_t vbit_vec; 
    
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
end //tag_way

endmodule


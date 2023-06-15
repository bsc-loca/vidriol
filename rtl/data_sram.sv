/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : data_sram.sv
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

module data_sram 
import drac_icache_pkg::*;
(
    input  logic            clk_i  ,
    input  nway_t           req_i  , // way id - valid request
    input  logic            we_i   , // write enable
    input  cline_t          data_i ,
    input  datidx_t         addr_i ,
    output rdclineport_t    data_o     
);

logic [WAY_IDX_WIDTH-1:0]                addr           ;
logic [ASSOCIATIVITY-1:0][WAY_WIDTH-1:0] rd_data        ;
logic [NSUBLINE-1:0]                     subline_req    ,    
                                         subline_req_q  ;

// address whitout subline offset
assign addr = addr_i[DATA_INDEX-1:SUBLINE_IDX] ;

// translate to Onehot
always_comb begin
   subline_req = '0;
   subline_req[addr_i[SUBLINE_IDX-1:0]] = 1'b1; 
end

// The srams are built according to the number of sublines.
// each sram holds all ways
for (genvar k=0; k<ASSOCIATIVITY; k++ ) begin:way
    for (genvar i=0; i<NSUBLINE; i++ ) begin:subline
        sram #(
            SUBLINE_WIDTH , // SRAM_WIDTH
            WAY_DEPTH       // SRAM_DEPTH
        ) _subline_ (
            .clk_i   ( clk_i  ),
            .req_i   ( req_i[k] & subline_req[i] ), // valid request
            .we_i    ( we_i   ), // write enable
            .data_i  ( data_i[((i+1)*SUBLINE_WIDTH)-1:i*SUBLINE_WIDTH]),
            .addr_i  ( addr   ),
            .data_o  ( rd_data[k][((i+1)*SUBLINE_WIDTH)-1:i*SUBLINE_WIDTH])
        );
    end //subline
end //way

// Select a valid subline 
for (genvar k=0; k<ASSOCIATIVITY; k++ ) begin:sline_sel //TODO: pending parameterize
    always_comb begin
        case(subline_req_q)
            4'b0000: data_o[k] = rd_data[k][(1*SUBLINE_WIDTH)-1:0*SUBLINE_WIDTH];
            4'b0010: data_o[k] = rd_data[k][(2*SUBLINE_WIDTH)-1:1*SUBLINE_WIDTH];
            4'b0100: data_o[k] = rd_data[k][(3*SUBLINE_WIDTH)-1:2*SUBLINE_WIDTH];
            4'b1000: data_o[k] = rd_data[k][(4*SUBLINE_WIDTH)-1:3*SUBLINE_WIDTH];
            default: data_o[k] = '0 ;
        endcase
    end
end //sline_sel

// used to select a valid subline one cycle after
reg_ff_d #(logic [NSUBLINE-1:0]) ff_dreq (clk_i, rstn_i, subline_req, subline_req_q);


endmodule


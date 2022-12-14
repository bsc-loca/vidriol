/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : data_bypass.sv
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
import drac_icache_pkg::*;

module data_bypass (
    input  logic    clk_i                       ,  
    input  logic    rstn_i                      ,  
    input  logic    bypass_request_i            ,
    input  frsp_t   fresp_i                     , 
    input  logic    bypass_enable_i             , 
    input  idx_t    dreq_idx_i                  ,
    input  idx_t    idx_reg_i                   ,
    input  ppn_t    req_ppn_i                   ,
    input  ppn_t    tag_reg_i                   ,
    output bypass_t bypass_o                         
);


cline_t cline_bypassed_d    , cline_bypassed_q    ; 
cline_t next_cline_bypass_q , next_cline_bypass_d ;

//logic beatid_sel            ;   
logic req_idx_is_equal      ;   
logic req_tag_is_equal      ;    
logic req_idx_hit           ;
logic next_beat_is_equal    ;
logic next_beatid_valid     ;
logic beat_bypass_enable    ;
logic idx_cmp               ;

logic [1:0] next_beat_bypass_q , next_beat_bypass_d ; 
logic [1:0] next_beatid  ;
logic [1:0] idx_reg_beat ;
logic [1:0] idx_req_beat ;

assign idx_reg_beat = idx_reg_i[ICACHE_OFFSET+1:ICACHE_OFFSET]  ;
assign idx_req_beat = dreq_idx_i[ICACHE_OFFSET+1:ICACHE_OFFSET] ;

assign idx_cmp = bypass_request_i ? dreq_idx_i[ICACHE_INDEX_WIDTH-1:ICACHE_OFFSET+2] == idx_reg_i[ICACHE_INDEX_WIDTH-1:ICACHE_OFFSET+2] : 1'b0;

// waiting for the chunck requested by the core.
// When the chunck is delivered, it is sent to the core.
assign beat_bypass_enable = bypass_enable_i & fresp_i.valid ? idx_reg_beat == fresp_i.beat : '0 ;

// new request from core while a block of memory is being delivered.
// this request is valid for a bypass
assign bypass_o.grnt = req_idx_hit | bypass_o.next_beat_ena | beat_bypass_enable  ;

//Only the block being delivered can be bypassed.
assign req_idx_is_equal = bypass_request_i ? idx_req_beat == idx_reg_beat : 1'b0 ;
assign req_tag_is_equal = bypass_request_i ? req_ppn_i == tag_reg_i : 1'b0 ; 
assign req_idx_hit      = req_idx_is_equal & req_tag_is_equal & idx_cmp  ;

//Request to next chunck, we can bypassed next chunck
assign next_beat_is_equal = bypass_request_i ? (idx_req_beat == next_beatid) & (idx_req_beat == next_beat_bypass_d) : 1'b0 ;
assign bypass_o.next_beat_ena = next_beat_is_equal & req_tag_is_equal & idx_cmp ;

// It is a request for a different block.
assign bypass_o.unp_req = bypass_request_i &~ req_idx_hit &~ bypass_o.next_beat_ena ;

always_comb begin
    if(fresp_i.valid | bypass_request_i) begin
        case(idx_reg_beat) 
            2'b00:next_beatid=2'b01;
            2'b01:next_beatid=2'b10;
            2'b10:next_beatid=2'b11;
            2'b11:next_beatid=2'b11;
        endcase
    end
    else next_beatid=2'b00;
end

// We save the next chunck after chunck bypassed to have it available while the
// sram is blocked. 
assign next_beatid_valid  = bypass_enable_i & fresp_i.valid ? next_beatid == fresp_i.beat : '0 ;

// bypassed data to the core
assign bypass_o.data = (beat_bypass_enable) ? fresp_i.data : (req_idx_hit | bypass_o.next_beat_ena) ? cline_bypassed_d : '0 ; 
assign bypass_o.beat_byps = beat_bypass_enable ;

// internal registers
assign cline_bypassed_d    = beat_bypass_enable ? fresp_i.data : (bypass_o.next_beat_ena) ? next_cline_bypass_d : cline_bypassed_q ;
assign next_cline_bypass_d = next_beatid_valid ? fresp_i.data : next_cline_bypass_q ;
assign next_beat_bypass_d  = next_beatid_valid ? fresp_i.beat : fresp_i.valid &~ |fresp_i.beat ? '0 : next_beat_bypass_q ;


always_ff @(posedge clk_i or negedge rstn_i) begin
    if(!rstn_i) begin
        cline_bypassed_q     <= '0   ;
        next_cline_bypass_q  <= '0   ;
        next_beat_bypass_q   <= '0   ;
    end
    else begin
        cline_bypassed_q     <= cline_bypassed_d      ;
        next_cline_bypass_q  <= next_cline_bypass_d   ;
        next_beat_bypass_q   <= next_beat_bypass_d    ;
    end
end

endmodule

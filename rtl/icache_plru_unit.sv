/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : icache_lru_unit.sv
 * Organization   : Barcelona Supercomputing Center
 * Author(s)      : Guillem Nieto Ribó 
 * Email(s)       : guillem.nieto@bsc.es
 * References     : 
 * -----------------------------------------------
 */

import drac_icache_pkg::*;

module icache_plru_unit 
import instance_icache_pkg::*;
#(
    parameter int unsigned P_NWAYS    = 1,
    parameter int unsigned P_WDEPTH   = 1,
    parameter type         p_array_t  = logic[P_NWAYS-1:0],
    parameter type         p_setidx_t = logic[P_WDEPTH-1:0],
    parameter type         p_wayidx_t = logic[P_NWAYS-1:0]
)(
    input  logic      clk_i,
    input  logic      rstn_i,
    input  logic      flush_i,
    input  logic      lru_enable_i,
    input  logic      replace_i,
    input  logic      update_i,
    input  logic      invalidation_i,
    input  p_array_t  way_valid_bits_i,
    input  p_array_t  inv_valid_bits_i,
    input  p_setidx_t addr_i,
    input  p_setidx_t set_idx_i,
    input  p_setidx_t inv_idx_i,
    input  p_wayidx_t rep_way_i,
    input  p_wayidx_t upd_way_i,
    input  p_wayidx_t inv_way_i,
    output p_wayidx_t lru_way_o                   
);

typedef logic [P_NWAYS-1:0][$clog2(P_NWAYS)-1:0] access_order_t; // structure to save the access order of one way

logic [P_WDEPTH-1:0] valid; // valid signals for aot_regs
// ACCESS ORDER TABLE
access_order_t [P_WDEPTH-1:0] aot_d;
access_order_t [P_WDEPTH-1:0] aot_q;

p_wayidx_t lru_way;

//------------------------
// pLRU VALUES REGS
//------------------------

for (genvar i=0; i < P_WDEPTH; ++i) begin
    for (genvar j=0; j < P_NWAYS; ++j) begin
        reg_ff_sr #(logic [$clog2(P_NWAYS)-1:0]) aot_reg (.clk(clk_i), .rstn(rstn_i), .s(valid[i]), .r(flush_i), .d(aot_d[i][j]), .q(aot_q[i][j]));
    end
end

//------------------------
// pLRU WAY SELECT
//------------------------

always_comb
begin : select_lru_way
    lru_way = '0;
    if (lru_enable_i) begin
        for (int unsigned i = 0; i < P_NWAYS; ++i) begin
            if (aot_q[addr_i][i] == (P_NWAYS-1)) begin
                lru_way = p_wayidx_t'(i);
                break;
            end
        end
    end
end

assign lru_way_o = lru_way;

//------------------------
// pLRU VALUES UPDATE
//------------------------

always_comb
begin : update_lru_values
    valid = '0;
    aot_d = aot_q;

    case (1'b1)
        // When invalidating a cache-block, adjust other values
        invalidation_i: begin
            valid[inv_idx_i] = 1;
            for (int i = 0; i < P_NWAYS; ++i) begin
               if ((i != inv_way_i) & inv_valid_bits_i[i] & (aot_q[inv_idx_i][i] > aot_q[inv_idx_i][inv_way_i]))
                    aot_d[inv_idx_i][i] = aot_q[inv_idx_i][i] - 1;
            end
        end

        // When replacing a cache-block, replaced block value = 0 and +1 to all other values
        replace_i: begin
            aot_d[set_idx_i][rep_way_i] = 0;
            valid[set_idx_i] = 1;
	   // logic [$clog2(P_NWAYS):0] i;
            for (int i = 0; i < P_NWAYS; ++i) begin
             //   if ((i[$clog2(P_NWAYS)-1:0] != rep_way_i) & way_valid_bits_i[i])
   	          if (((i & ((1 << $clog2(P_NWAYS)) - 1)) != rep_way_i) & way_valid_bits_i[i])
                    aot_d[set_idx_i][i] = aot_q[set_idx_i][i] + 1;
            end
        end

        // When accessing a cache-block, accessed block value = 0 and adjust other values
        update_i: begin
            aot_d[set_idx_i][upd_way_i] = 0;
            valid[set_idx_i] = 1;
            for (int i = 0; i < P_NWAYS; ++i) begin
                 if ((i != upd_way_i) & way_valid_bits_i[i] & (aot_q[set_idx_i][i] < aot_q[set_idx_i][upd_way_i]))
                    aot_d[set_idx_i][i] = aot_q[set_idx_i][i] + 1;
            end
        end

        default: begin
            // do nothing
        end
    endcase
end

endmodule

/* -----------------------------------------------------------------------------
 * Copyright (c) 2025-2026 Barcelona Supercomputing Center (BSC)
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
 * File                     : nic_buffer.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * -----------------------------------------------------------------------------
 */

module nic_buffer
#(
  parameter int unsigned P_NC_PCK_WIDTH    = 64 , // in bits
  parameter int unsigned P_FETCH_WIDTH     = `ICACHE_PKG_NAME::FETCH_WIDTH  , // in bits
  parameter int unsigned P_NUM_NC_PER_LINE = P_FETCH_WIDTH/P_NC_PCK_WIDTH      ,
  parameter int unsigned P_NUM_NC_LOG      = $clog2(P_NUM_NC_PER_LINE)         ,

  parameter type         p_nc_line_t       = logic[P_NC_PCK_WIDTH-1:0]         ,
  parameter type         p_fetch_t         = logic[P_FETCH_WIDTH-1:0]          ,
  parameter type         p_log_pckt_num    = logic[P_NUM_NC_LOG-1:0]
)(
  input  logic       clk_i           ,
  input  logic       rstn_i          ,
  input  logic       flush_i         ,
  input  logic       write_nc_pckt_i ,
  input  p_nc_line_t nc_pckt_i       ,
  input  logic       read_nc_pckt_i  ,
  output p_fetch_t   cline_o
);

function p_log_pckt_num trunc_ptr(input [P_NUM_NC_LOG:0] val_in);
    trunc_ptr = val_in[P_NUM_NC_LOG-1:0];
endfunction

p_nc_line_t    pckt_buffer_d[P_NUM_NC_PER_LINE-1:0];
p_nc_line_t    pckt_buffer_q[P_NUM_NC_PER_LINE-1:0];
p_log_pckt_num pckt_ptr_d, pckt_ptr_q;
logic[P_NUM_NC_PER_LINE-1:0] save_word;
logic[P_NUM_NC_PER_LINE*P_NC_PCK_WIDTH-1:0] pckts_flat;

// The packets must exactly fill the fetch, and the packet pointer wraps by truncation
if (P_NUM_NC_PER_LINE*P_NC_PCK_WIDTH != P_FETCH_WIDTH) begin: chk_fetch_width
  $fatal(1, "nic_buffer: %0d packets of %0d bits don't fill the %0d-bit fetch", P_NUM_NC_PER_LINE, P_NC_PCK_WIDTH, P_FETCH_WIDTH);
end
if ((P_NUM_NC_PER_LINE < 2) || (P_NUM_NC_PER_LINE != 2**P_NUM_NC_LOG)) begin: chk_num_pckts
  $fatal(1, "nic_buffer: P_NUM_NC_PER_LINE (%0d) must be a power of two >= 2", P_NUM_NC_PER_LINE);
end

assign pckt_ptr_d = trunc_ptr(pckt_ptr_q + 1);

reg_ff_sr #(p_log_pckt_num) ff_pckt_ptr (.clk(clk_i),.rstn(rstn_i),.s(write_nc_pckt_i),.r(flush_i | read_nc_pckt_i),.d(pckt_ptr_d),.q(pckt_ptr_q));
for(genvar i=0;i<P_NUM_NC_PER_LINE;i++) begin: genfor_buffer
  
  assign save_word[i] = (write_nc_pckt_i & (i == pckt_ptr_q));

  always_ff @(posedge clk_i or negedge rstn_i) begin: ff_pckt_buffer
    if      (!rstn_i)                  pckt_buffer_q[i] <= '0        ;
    else if (flush_i)                  pckt_buffer_q[i] <= '0        ;
    else                               pckt_buffer_q[i] <= save_word[i] ? nc_pckt_i : pckt_buffer_q[i] ;
  end

  assign pckts_flat[(P_NC_PCK_WIDTH*i)+:P_NC_PCK_WIDTH] = pckt_buffer_q[i];
end

// Sized to the output (truncated or zero-extended): every bit of cline_o is driven and no write is out of range
assign cline_o = p_fetch_t'(pckts_flat);

endmodule
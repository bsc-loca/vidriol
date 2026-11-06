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
 * Project    : Vidriol
 * File       : vidriol_replacement_snoopy.sv
 * Author     : Nara Díaz
 * Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * -----------------------------------------------------------------------------
 */

module vidriol_replacement_snoopy
import `ICACHE_PKG_NAME::*;
#(
  parameter int unsigned NUM_WAYS = `ICACHE_PKG_NAME::ASSOCIATIVITY,
  parameter int unsigned NUM_IDXS = `ICACHE_PKG_NAME::WAY_DEPTH,
  parameter type srams_val_t = logic [NUM_WAYS-1:0][NUM_IDXS-1:0],
  parameter type srams_t = logic [NUM_WAYS-1:0][NUM_IDXS-1:0][`ICACHE_PKG_NAME::TAG_WIDTH-1:0]
)
(
  input  logic        clk_i,
  input  logic        rstn_i,
  output logic        replacement_valid_o [NUM_WAYS],
  output logic [63:0] replacement_addr_o [NUM_WAYS]
);

`define DUT vidriol_wrapper.dut
`define TSRAM `DUT.tag_sram_
`define TSRAM_VALID(way, idx) `TSRAM.tag_way[way].vbit_vec[idx]
`define TSRAM_DATA(way, idx) `TSRAM.tag_way[way].tag_way_.memory[idx]

tagidx_t replacement_index;
assign replacement_index = `TSRAM.addr_i;

generate
for (genvar way = 0; way < NUM_WAYS; way++) begin : gen_srams_way
  tag_t replacement_tag;
  assign replacement_tag = `TSRAM_DATA(way, replacement_index);

  always_comb begin : snoopy_output
    replacement_valid_o[way] =
      `TSRAM.we_i &&
      `TSRAM.req_i[way] &&
      `TSRAM_VALID(way, replacement_index);
  
    replacement_addr_o[way] = {replacement_tag, replacement_index, {BLOCK_OFFSET{1'b0}}};
  end
end
endgenerate

endmodule

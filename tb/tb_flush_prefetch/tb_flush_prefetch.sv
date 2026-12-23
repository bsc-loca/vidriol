/* -----------------------------------------------------------------------------
 * Copyright (c) 2026 Barcelona Supercomputing Center (BSC)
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
 * File                     : tb_flush_prefetch.sv
 * -----------------------------------------------------------------------------
 */

// Directed regression test for bsc-loca/sargantana#200:
// A prefetch requested before a cache flush (fence.i) whose response arrives
// after the flush must not enter the prefetch buffer with stale data.
module tb_flush_prefetch
  import sargantana_vidriol_pkg::*;
;

  logic clk = 0, rstn = 0;
  always #5 clk = ~clk;

  dreq_t dreq; drsp_t dresp;
  trsp_t tresp; treq_t treq;
  frsp_t fresp; freq_t freq;
  logic [15:0] csr_degree;

  vidriol_icache_top #(
    .CACHE_SIZE_KB   (CACHE_SIZE_KB),
    .ASSOCIATIVITY   (ASSOCIATIVITY),
    .FETCH_REQ_SIZE  (16),
    .FSTATUS_SIZE    (FSTATUS_SIZE),
    .DEGREE          (DEGREE),
    .PB_ASSOCIATIVITY(PB_ASSOCIATIVITY),
    .N_PB_DBLOCK     (N_PB_DBLOCK),
    .ITLB_CYCLE      (0),
    .NC_LINE_WIDTH   (64)
  ) dut (
    .clk_i(clk), .rstn_i(rstn),
    .dreq_i(dreq), .dresp_o(dresp),
    .tresp_i(tresp), .treq_o(treq),
    .fresp_i(fresp), .freq_o(freq),
    .imiss_time_pmu_o(), .imiss_kill_pmu_o(),
    .csr_degree_i(csr_degree)
  );

  // Identity-mapped always-hit cacheable TLB
  always @* begin
    tresp = '0;
    tresp.ppn           = treq.xaddr[39:12];
    tresp.ptw_v         = treq.valid;
    tresp.pma.cacheable = treq.valid;
  end

  // Versioned memory: data is captured when a request is accepted by L1.5
  localparam logic [39:0] LINE0_PA = 40'h00_8000_0000;
  localparam logic [39:0] LINE1_PA = 40'h00_8000_0040;
  localparam logic [31:0] OLD_WORD = 32'h0010_0513; // li a0, 1
  localparam logic [31:0] NEW_WORD = 32'h0020_0513; // li a0, 2

  logic [31:0] line1_word = OLD_WORD;
  int unsigned pf_latency = 40;
  int unsigned demand_latency = 4;

  typedef struct {
    logic [39:0]  paddr;
    logic [3:0]   id;
    logic         pf;
    logic [511:0] data;
    int unsigned  due;
  } pend_t;

  pend_t pend[$];
  int unsigned cyc = 0;
  int unsigned pf_seen = 0;
  int unsigned pf_delivered = 0;
  logic acked = 0;

  function automatic logic [511:0] make_line(logic [39:0] pa);
    logic [511:0] d;
    logic [31:0] w0 = (pa == LINE1_PA) ? line1_word : 32'h0000_0013;
    for (int w = 0; w < 16; w++) d[w*32 +: 32] = w0 + w;
    return d;
  endfunction

  always @(posedge clk) begin
    if (!rstn) begin
      cyc <= 0;
      pend.delete();
      fresp <= '0;
      acked <= 0;
      pf_seen <= 0;
      pf_delivered <= 0;
    end else begin
      cyc <= cyc + 1;
      fresp <= '0;
      if (freq.valid && !acked) begin
        automatic pend_t p;
        p.paddr = {freq.paddr[39:6], 6'h0};
        p.id    = freq.id;
        p.pf    = freq.prefetch;
        p.data  = make_line(p.paddr);
        p.due   = cyc + (freq.prefetch ? pf_latency : demand_latency);
        pend.push_back(p);
        fresp.noc_ack <= 1'b1;
        acked <= 1'b1;
        if (freq.prefetch && p.paddr == LINE1_PA) pf_seen <= pf_seen + 1;
      end else begin
        acked <= 1'b0;
      end

      for (int i = 0; i < pend.size(); i++) begin
        if (pend[i].due <= cyc) begin
          fresp.valid <= 1'b1;
          fresp.id    <= pend[i].id;
          fresp.data  <= pend[i].data;
          if (pend[i].pf && pend[i].paddr == LINE1_PA) pf_delivered <= pf_delivered + 1;
          pend.delete(i);
          break;
        end
      end
    end
  end

  task automatic fetch_block(input logic [39:0] va, output logic [127:0] data);
    int unsigned timeout = 0;
    @(negedge clk);
    while (!dresp.ready) begin
      @(negedge clk);
      timeout++;
      if (timeout > 500) $fatal(1, "Timeout waiting for dresp.ready for va=%h", va);
    end
    dreq.valid = 1'b1;
    dreq.xaddr = {24'h0, va};
    @(posedge clk);
    @(negedge clk);
    dreq.valid = 1'b0;
    timeout = 0;
    while (!dresp.valid) begin
      @(negedge clk);
      timeout++;
      if (timeout > 500) $fatal(1, "Timeout waiting for dresp.valid for va=%h", va);
    end
    data = dresp.data;
  endtask

  initial begin
    logic [127:0] got;
    int unsigned wait_cyc;

    dreq = '0;
    csr_degree = 16'd4;
    rstn = 0;
    repeat (5) @(posedge clk);
    rstn = 1;
    repeat (2) @(posedge clk);

    // 1. Fetch LINE0_PA to trigger a prefetch of LINE1_PA (captures OLD_WORD).
    fetch_block(LINE0_PA, got);

    // 2. Wait until the prefetch of LINE1_PA has been accepted and is in flight.
    wait_cyc = 0;
    while (pf_seen == 0) begin
      @(posedge clk);
      wait_cyc++;
      if (wait_cyc > 200) $fatal(1, "Prefetch for LINE1_PA was never issued");
    end

    // 3. Simulate store to LINE1_PA followed by fence.i (cache flush) while prefetch is in flight.
    line1_word = NEW_WORD;
    @(negedge clk);
    dreq.flush = 1'b1;
    @(posedge clk);
    @(negedge clk);
    dreq.flush = 1'b0;

    // 4. Wait for the stale in-flight prefetch response to arrive after the flush.
    wait_cyc = 0;
    while (pf_delivered == 0) begin
      @(posedge clk);
      wait_cyc++;
      if (wait_cyc > 200) $fatal(1, "In-flight prefetch response was never delivered");
    end
    repeat (5) @(posedge clk);

    // 5. Fetch LINE1_PA: must observe NEW_WORD, never OLD_WORD.
    fetch_block(LINE1_PA, got);
    if (got[31:0] !== NEW_WORD) begin
      $display("FAIL: fetched stale word 0x%08x (expected NEW_WORD=0x%08x, OLD_WORD=0x%08x)",
               got[31:0], NEW_WORD, OLD_WORD);
      $fatal(1, "Stale prefetched line survived cache flush");
    end

    $display("PASS: fetched updated word 0x%08x after flush with in-flight prefetch", got[31:0]);
    $finish;
  end

endmodule

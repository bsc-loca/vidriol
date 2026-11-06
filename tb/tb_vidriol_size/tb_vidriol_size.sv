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
 * File                     : tb_vidriol_size.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * -----------------------------------------------------------------------------
 */

// Directed TB to check the Vidriol behaviour when CACHE_SIZE_KB / ASSOCIATIVITY change
// (way size smaller, equal or bigger than the 4KB page). Run it with run.sh.
//
// Memory model: every 64-bit word contains its own physical address, so the
// data returned to the core tells which paddr was really read.
// TLB model: VPN -> PPN table, always hits except for one "cold" VPN (miss + PTW response).
// The address widths of the models assume PADDR_SIZE = VADDR_SIZE = 40 and 4KB pages.
//
//   T1  Non-cacheable fetch from a page with PPN != 0 reads the right paddr
//   T2  Invalidation of a line whose VA and PA index bits differ (VA bit12 != PA bit12)
//   T3  Invalidation in the same cycle as a hit to that line blocks the response
//   T4  Prefetcher never crosses the 4KB page of its trigger
//   T4b Prefetcher does not stop at the cache-index boundary inside a page
//   T5  ITLB miss + replay with VA bit12 != PA bit12, then hit
//   T6  Synonyms (two VAs, one PA) share a single copy and one invalidation removes it
module tb_vidriol_size
  import sargantana_vidriol_pkg::*;
#(
  parameter int unsigned CS = 16,
  parameter int unsigned AS = 4
);

  localparam int unsigned NC_PPN_BASE = 28'h90000; // PPNs >= this are non-cacheable

  logic clk = 0, rstn = 0;
  always #5 clk = ~clk;

  dreq_t dreq; drsp_t dresp;
  trsp_t tresp; treq_t treq;
  frsp_t fresp; freq_t freq;
  logic [15:0] csr_degree;

  vidriol_icache_top #(
    .CACHE_SIZE_KB   (CS),
    .ASSOCIATIVITY   (AS),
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

  // ---------------- TLB model: VPN -> PPN table, always hits ----------------
  logic [27:0] vpn2ppn [logic [27:0]];
  function automatic logic [27:0] xlate(logic [63:0] va);
    logic [27:0] vpn = va[39:12];
    return vpn2ppn.exists(vpn) ? vpn2ppn[vpn] : vpn;
  endfunction
  logic        cold_v = 0;  logic [27:0] cold_vpn;
  logic        ptw_busy = 0; int ptw_cnt; logic ptw_pulse = 0;
  always @* begin
    tresp = '0;
    if (ptw_pulse) begin               // PTW response for the missing VPN
      tresp.ptw_v         = 1'b1;
      tresp.ppn           = xlate({24'h0, cold_vpn, 12'h0});
      tresp.pma.cacheable = 1'b1;
    end else if (treq.valid && cold_v && treq.xaddr[39:12] == cold_vpn) begin
      tresp.miss = 1'b1;
    end else begin
      tresp.ppn           = xlate(treq.xaddr);
      tresp.ptw_v         = treq.valid;
      tresp.pma.cacheable = treq.valid & (tresp.ppn < NC_PPN_BASE);
    end
  end
  always @(posedge clk) begin
    ptw_pulse <= 0;
    if (cold_v && !ptw_busy && treq.valid && treq.xaddr[39:12] == cold_vpn) begin ptw_busy <= 1; ptw_cnt <= 5; end
    else if (ptw_busy) begin
      if (ptw_cnt == 0) begin ptw_busy <= 0; ptw_pulse <= 1; cold_v <= 0; end
      else ptw_cnt <= ptw_cnt - 1;
    end
  end

  // ---------------- Memory model ----------------
  typedef struct { logic [39:0] paddr; logic [3:0] id; logic nc; int due; } pend_t;
  pend_t pend[$];
  logic [39:0] req_log[$];       // every request accepted (paddr)
  logic        req_pf_log[$];    // prefetch flag
  logic        req_nc_log[$];    // nc flag
  int cyc = 0;
  logic        inj_inv; logic [39:0] inj_inv_paddr;
  logic        acked;

  function automatic logic [511:0] line_data(logic [39:0] pa, logic nc);
    logic [511:0] d;
    if (nc) begin d = '0; d[63:0] = {24'h0, pa[39:3], 3'b0}; end
    else for (int w = 0; w < 8; w++) d[w*64 +: 64] = {24'h0, pa[39:6], w[2:0], 3'b0};
    return d;
  endfunction

  always @(posedge clk) begin
    cyc <= cyc + 1;
    fresp <= '0;
    if (!rstn) begin acked <= 0; end
    else if (inj_inv) begin
      fresp.valid     <= 1'b1;
      fresp.inv.valid <= 1'b1;
      fresp.inv.paddr <= inj_inv_paddr;
    end else begin
      // ack a newly presented request (one cycle pulse)
      if (freq.valid && !acked) begin
        fresp.noc_ack <= 1'b1;
        acked <= 1'b1;
        begin pend_t e; e.paddr=freq.paddr; e.id=freq.id; e.nc=freq.nc_req; e.due=cyc+6; pend.push_back(e); end
        req_log.push_back(freq.paddr); req_pf_log.push_back(freq.prefetch); req_nc_log.push_back(freq.nc_req);
      end else begin
        if (!freq.valid) acked <= 1'b0;
        if (pend.size() && pend[0].due <= cyc) begin
          fresp.valid <= 1'b1;
          fresp.id    <= pend[0].id;
          fresp.data  <= line_data(pend[0].paddr, pend[0].nc);
          void'(pend.pop_front());
        end
      end
    end
  end
  // freq_o drops the cycle after noc_ack; re-arm the acker then
  always @(posedge clk) if (fresp.noc_ack) acked <= 1'b1;

  // ---------------- Core model ----------------
  int errors = 0;
  task automatic idle(int n); repeat (n) @(negedge clk); endtask
  task automatic drain(); // wait until no request outstanding
    int t = 0;
    while ((freq.valid || pend.size()) && t < 2000) begin @(negedge clk); t++; end
    idle(10);
  endtask

  // Fetch one 16B chunk; returns data and how many L2 requests happened meanwhile
  task automatic fetch(input logic [63:0] va, output logic [127:0] data, output int nreq,
                       input logic inv_same_cycle = 0, input logic [39:0] inv_pa = '0,
                       output logic got_valid_first);
    int n0 = req_log.size(); int t = 0;
    while (!dresp.ready) @(negedge clk);
    // inv registered by mem model (1 cyc) + inv_q (1 cyc) -> lands in the s2 cycle of this dreq
    if (inv_same_cycle) begin inj_inv = 1; inj_inv_paddr = inv_pa; @(negedge clk); inj_inv = 0; end
    dreq.valid = 1; dreq.xaddr = va;
    @(negedge clk);           // request now in s2
    dreq.valid = 0;
    got_valid_first = dresp.valid;
    while (!(dresp.valid && dresp.xaddr == va) && t < 3000) begin @(negedge clk); t++; end
    data = dresp.data; nreq = req_log.size() - n0;
    if (t >= 3000) begin $display("  !! fetch timeout va=%h", va); errors++; end
  endtask

  task automatic invalidate(logic [39:0] pa);
    @(negedge clk); inj_inv = 1; inj_inv_paddr = pa;
    @(negedge clk); inj_inv = 0;
    idle(5);
  endtask

  task automatic chk(string t, logic [127:0] dd, logic [39:0] pa);
    if (dd[63:0] !== {24'h0, pa[39:3], 3'b0}) begin
      $display("  FAIL %s: data from PA 0x%010h, expected 0x%010h", t, dd[39:0], pa); errors++; end
  endtask
  function automatic string hx(logic [39:0] a); return $sformatf("0x%010h", a); endfunction

  logic [127:0] d; int n; logic v1;
  initial begin
    dreq = '0; inj_inv = 0; inj_inv_paddr = '0; csr_degree = '0;
    $display("\n==== Vidriol size test: CACHE_SIZE_KB=%0d ASSOC=%0d  (sets=%0d, INDEX_END=%0d, pkg INDEX_END=%0d) ====",
             CS, AS, dut.WAY_DEPTH, dut.INDEX_END, sargantana_vidriol_pkg::INDEX_END);
    repeat (5) @(negedge clk); rstn = 1; idle(5);

    // ---------- T1: non-cacheable fetch with PPN != 0 ----------
    vpn2ppn[28'h3] = 28'h90123;               // NC page
    fetch(64'h3_240, d, n, 0, '0, v1); drain();
    begin
      logic [39:0] exp = 40'h90123_240;
      logic [39:0] got0 = d[63:0];
      $display("[T1 NC fetch] VA=0x3240 -> PA %s : L2 NC reqs:", hx(exp));
      foreach (req_log[i]) if (req_nc_log[i]) $display("      nc req paddr %s", hx(req_log[i]));
      if (got0 !== {exp[39:3],3'b0}) begin
        $display("  FAIL: core got data from PA %s, expected %s", hx(got0), hx(exp)); errors++;
      end else $display("  PASS");
    end

    // ---------- T2: invalidation of a line whose VA and PA index differ ----------
    // VA 0x1000 (bit12=1) -> PA 0x80000000 (bit12=0)
    vpn2ppn[28'h1] = 28'h80000;
    fetch(64'h1_000, d, n, 0, '0, v1); drain();
    fetch(64'h1_000, d, n, 0, '0, v1); drain();
    if (n != 0) begin $display("  FAIL T2: second fetch of a filled line missed (fill/lookup index mismatch)"); errors++; end
    chk("T2", d, 40'h80000_000);
    invalidate(40'h80000_000); drain();
    fetch(64'h1_000, d, n, 0, '0, v1); drain();
    $display("[T2 inval VIPT] VA 0x1000 -> PA 0x80000000, invalidate PA, refetch: L2 reqs=%0d", n);
    if (n == 0) begin $display("  FAIL: line survived the invalidation (stale hit)"); errors++; end
    else $display("  PASS");

    // ---------- T3: invalidation in the same cycle as a hit to that line ----------
    vpn2ppn[28'h2] = 28'h80002;
    fetch(64'h2_040, d, n, 0, '0, v1); drain();
    fetch(64'h2_040, d, n, 1, 40'h80002_040, v1);
    $display("[T3 inv/hit race] dresp.valid in the invalidation cycle = %0b (expected 0)", v1);
    if (v1) begin $display("  FAIL: hit returned while its line was being invalidated (block not detected)"); errors++; end
    else $display("  PASS");
    drain();

    // ---------- T4: prefetcher page boundary ----------
    csr_degree = 16'd4;
    vpn2ppn[28'h4] = 28'h80004;
    begin
      int n0; int ncross = 0, pf = 0;
      idle(100); drain(); n0 = req_log.size();
      fetch(64'h4_fc0, d, n, 0, '0, v1); idle(200); drain();
      begin logic [27:0] dpg; dpg = req_log[n0-1][39:12];
      for (int i = n0; i < req_log.size(); i++) begin
        if (!req_pf_log[i]) begin dpg = req_log[i][39:12]; $display("      demand paddr   %s", hx(req_log[i])); end
        else begin
          pf++;
          if (req_log[i][39:12] != dpg) ncross++;
          $display("      prefetch paddr %s%s", hx(req_log[i]), (req_log[i][39:12] != dpg) ? "  <-- different 4KB page than its trigger" : "");
        end
      end end
      $display("[T4 prefetch @ end of page] VA 0x4fc0 (last line) -> PA 0x80004fc0 : %0d prefetches, %0d outside the page", pf, ncross);
      if (ncross) begin $display("  FAIL: prefetcher crossed the 4KB page"); errors++; end
      else $display("  PASS");
    end
    begin
      int n0 = req_log.size(); int pf = 0;
      vpn2ppn[28'h5] = 28'h80005;
      fetch(64'h5_780, d, n, 0, '0, v1); idle(200); drain();
      for (int i = n0; i < req_log.size(); i++) begin
        $display("      %s paddr %s", req_pf_log[i] ? "prefetch" : "demand  ", hx(req_log[i]));
        if (req_pf_log[i] && req_log[i] >= 40'h80005800) pf++;
      end
      $display("[T4b prefetch across 2KB boundary inside page] VA 0x5780: %0d prefetches past 0x80005800", pf);
      if (pf == 0) begin $display("  FAIL: prefetcher stopped at a 2KB boundary (page check uses cache index, not page offset)"); errors++; end
      else $display("  PASS");
    end

    // ---------- T5: ITLB miss + replay, VA bit12 != PA bit12 ----------
    csr_degree = 16'd0; idle(50); drain();
    vpn2ppn[28'h7] = 28'h80006; cold_vpn = 28'h7; cold_v = 1;
    fetch(64'h7_040, d, n, 0, '0, v1); drain(); chk("T5 miss", d, 40'h80006_040);
    fetch(64'h7_040, d, n, 0, '0, v1); drain(); chk("T5 hit", d, 40'h80006_040);
    $display("[T5 ITLB miss/replay] VA 0x7040 -> PA 0x80006040 (TLB miss first), refetch L2 reqs=%0d", n);
    if (n != 0) begin $display("  FAIL: refetch after ITLB miss + fill did not hit"); errors++; end
    else $display("  PASS");

    // ---------- T6: synonyms (two VAs, one PA) ----------
    vpn2ppn[28'h8] = 28'h80008; vpn2ppn[28'h9] = 28'h80008;
    fetch(64'h8_040, d, n, 0, '0, v1); drain(); chk("T6 a", d, 40'h80008_040);
    fetch(64'h9_040, d, n, 0, '0, v1); drain(); chk("T6 b", d, 40'h80008_040);
    $display("[T6 synonyms] VA 0x8040 and 0x9040 -> PA 0x80008040 : 2nd alias L2 reqs=%0d (0 = single copy)", n);
    invalidate(40'h80008_040); drain();
    fetch(64'h9_040, d, n, 0, '0, v1); drain();
    $display("              after invalidating PA, refetch via VA 0x9040: L2 reqs=%0d", n);
    if (n == 0) begin $display("  FAIL: an alias copy survived the invalidation"); errors++; end
    else $display("  PASS");

    $display("==== RESULT CS=%0d AS=%0d : %0d failure(s) ====\n", CS, AS, errors);
    if (errors) $fatal(1, "tb_vidriol_size: %0d failure(s)", errors);
    $finish;
  end
  initial begin #2ms $fatal(1, "tb_vidriol_size: global timeout"); end
endmodule

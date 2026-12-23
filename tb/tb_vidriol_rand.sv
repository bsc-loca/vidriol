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
 * File                     : tb_vidriol_rand.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * Original code            : Guillem López-Paradís
 * -----------------------------------------------------------------------------
 */

// tb_vidriol_rand: constrained-random unit test of the Vidriol (vidriol_icache_top) with the Komodo/Sargantana
// instantiation parameters, written to find fetch blocks delivered for the wrong line (the Linux
// crash on the FPGA: PC 0x4cafc executed with the word of 0x4cb3c, same offset in the next line).
//
// Models, all in this file:
//  - core: one fetch stream of 16-byte blocks, requests gated by dresp_o.ready like
//    top_tile (icache_req_valid = core_fetch_req_valid & icache_resp_ready), pipelined (a new
//    request may go out in the cycle a response arrives). Branches redirect WITHOUT killing the
//    outstanding request (Sargantana only kills on exceptions / CSR flushes), calls and returns
//    (return into the line the call left), random kills (traps: the stream continues at a far
//    "vector" or re-fetches the current block), rare fence.i flushes.
//  - ITLB: 4 entries, a page walk of 8..40 cycles on a miss (ptw_v pulse), VA->PA page scramble.
//  - L1.5: noc_ack after 0..3 cycles, fills out of order (L2 hit 8..30 cycles, miss 150..400),
//    back-invalidations of already-filled lines (inv.valid with fresp.valid, never in a data cycle).
// Checks: every response while a request is outstanding must carry the 16 bytes of that request
// (memory word = {line number, word index}, so a wrong block names its source line); responses
// with no outstanding request are counted (the core may latch them); a request unanswered for
// 20000 cycles is a hang.
//
// Plusargs: +seed=N +cycles=N +p_kill=permille +p_branch=permille +p_inv=permille +p_tlbmiss=
// (permille of new pages) +degree=N +pages=N (code region size) +inv_inflight (allow invalidations of
// lines with a fill in flight) +verbose
`timescale 1ns/1ps
module tb_vidriol_rand;
  import drac_icache_pkg::*;

  // ---------------------------------------------------------------- knobs
  int unsigned seed = 1, cycles = 2000000, p_kill = 10, p_branch = 150, p_inv = 20, p_tlbmiss = 300;
  int unsigned pages = 16, deg = 4, verbose = 0, inv_inflight = 0;
  initial begin
    void'($value$plusargs("seed=%d", seed));
    void'($value$plusargs("cycles=%d", cycles));
    void'($value$plusargs("p_kill=%d", p_kill));
    void'($value$plusargs("p_branch=%d", p_branch));
    void'($value$plusargs("p_inv=%d", p_inv));
    void'($value$plusargs("p_tlbmiss=%d", p_tlbmiss));
    void'($value$plusargs("pages=%d", pages));
    void'($value$plusargs("degree=%d", deg));
    verbose = $test$plusargs("verbose");
    inv_inflight = $test$plusargs("inv_inflight");
    void'($urandom(seed));
  end
  function automatic bit chance(int unsigned permille); return ($urandom % 1000) < permille; endfunction

  // ---------------------------------------------------------------- DUT
  logic clk = 0, rstn = 0;
  always #5 clk = ~clk;

  `ICACHE_PKG_NAME::dreq_t dreq;
  `ICACHE_PKG_NAME::drsp_t dresp;
  `ICACHE_PKG_NAME::trsp_t tresp;
  `ICACHE_PKG_NAME::treq_t treq;
  `ICACHE_PKG_NAME::frsp_t fresp;
  `ICACHE_PKG_NAME::freq_t freq;
  logic [`ICACHE_PKG_NAME::CSR_PREFETCHER_BITS-1:0] degree;
  logic pmu_miss, pmu_kill;

  vidriol_icache_top #(
    .ASSOCIATIVITY    ( 4 ),
    .CACHE_SIZE_KB    ( 16 ),
    .FETCH_REQ_SIZE   ( 16 ),
    .FSTATUS_SIZE     ( `ICACHE_PKG_NAME::FSTATUS_SIZE ),
    .DEGREE           ( `ICACHE_PKG_NAME::DEGREE ),
    .PB_ASSOCIATIVITY ( `ICACHE_PKG_NAME::PB_ASSOCIATIVITY ),
    .N_PB_DBLOCK      ( `ICACHE_PKG_NAME::N_PB_DBLOCK ),
    .ITLB_CYCLE       ( 0 ),
    .NC_LINE_WIDTH    ( 64 ),
    .inv_t            ( `ICACHE_PKG_NAME::inv_t ),
    .dreq_t           ( `ICACHE_PKG_NAME::dreq_t ),
    .drsp_t           ( `ICACHE_PKG_NAME::drsp_t ),
    .treq_t           ( `ICACHE_PKG_NAME::treq_t ),
    .trsp_t           ( `ICACHE_PKG_NAME::trsp_t ),
    .freq_t           ( `ICACHE_PKG_NAME::freq_t ),
    .frsp_t           ( `ICACHE_PKG_NAME::frsp_t ),
    .preq_t           ( `ICACHE_PKG_NAME::preq_t ),
    .freq_status_t    ( `ICACHE_PKG_NAME::freq_status_t )
  ) dut (
    .clk_i(clk), .rstn_i(rstn), .dreq_i(dreq), .dresp_o(dresp), .tresp_i(tresp), .treq_o(treq),
    .fresp_i(fresp), .freq_o(freq), .imiss_time_pmu_o(pmu_miss), .imiss_kill_pmu_o(pmu_kill),
    .csr_degree_i(degree)
  );

  // ---------------------------------------------------------------- address map and memory
  localparam logic [39:0] VA_BASE = 40'h00_0040_0000;
  localparam logic [27:0] PPN_BASE = 28'h800_0040;
  function automatic logic [27:0] va2ppn(logic [39:0] va);
    int unsigned i = (va[39:12] - VA_BASE[39:12]);
    return PPN_BASE + ((i * 5 + 3) % pages);               // bijection on the region (pages odd/pow2)
  endfunction
  function automatic logic [39:0] va2pa(logic [39:0] va); return {va2ppn(va), va[11:0]}; endfunction
  // memory word = {line number [27:0], word index [3:0]}
  function automatic logic [511:0] mem_line(logic [39:0] pa);
    logic [511:0] l;
    for (int w = 0; w < 16; w++) l[w*32 +: 32] = {pa[33:6], 4'(w)};
    return l;
  endfunction
  function automatic logic [127:0] mem_block(logic [39:0] pa);
    logic [511:0] l = mem_line(pa);
    return l[pa[5:4]*128 +: 128];
  endfunction

  // ---------------------------------------------------------------- ITLB model (combinational lookup)
  logic [27:0] tlb_vpn [4];
  bit          tlb_v   [4];
  bit          walk_busy, ptw_now;
  logic [27:0] walk_vpn;
  int unsigned walk_left;
  function automatic bit tlb_hit(logic [27:0] vpn);
    for (int i = 0; i < 4; i++) if (tlb_v[i] && tlb_vpn[i] == vpn) return 1;
    return 0;
  endfunction
  always_comb begin
    tresp = '0;
    tresp.pma.cacheable = 1'b1;
    // like Sargantana's tlb.sv, ptw_v is tlb_ready: a level, 1 whenever no walk is in progress
    tresp.ptw_v = !walk_busy;
    if (walk_busy == 0) tresp.ppn = va2ppn({walk_vpn, 12'h0});
    if (treq.valid) begin
      if (tlb_hit(treq.xaddr[39:12])) tresp.ppn = va2ppn(treq.xaddr[39:0]);
      else tresp.miss = 1'b1;
    end
  end

  // ---------------------------------------------------------------- core model state
  bit          want;           // core wants to fetch next_va this cycle
  logic [39:0] next_va;
  assign dreq.valid = want & dresp.ready & rstn;
  assign dreq.xaddr = {24'h0, next_va};
  bit          kill_now, flush_now;
  assign dreq.kill  = kill_now;
  assign dreq.flush = flush_now;
  assign degree     = `ICACHE_PKG_NAME::CSR_PREFETCHER_BITS'(deg);

  // what the DUT sampled at the last posedge (the TB process runs at the negedge, when dreq.valid
  // already reflects the next cycle's ready)
  bit          acc_q, kill_q, miss_q;
  `ICACHE_PKG_NAME::freq_t ackreq_q;
  logic [27:0] miss_vpn_q;
  int unsigned notready_cnt;
  logic [39:0] acc_va_q;
  always_ff @(posedge clk) begin
    acc_q    <= dreq.valid;
    acc_va_q <= dreq.xaddr[39:0];
    kill_q   <= dreq.kill | dreq.flush;
    miss_q   <= treq.valid & tresp.miss;
    ackreq_q <= freq;
    miss_vpn_q <= treq.xaddr[39:12];
    if (!rstn || dresp.ready) notready_cnt <= 0; else notready_cnt <= notready_cnt + 1;
  end
  bit          redirect_pending;
  logic [39:0] redirect_target;
  bit          outst;          // a request is outstanding
  logic [39:0] outst_va;
  bit          outst_discard;  // its response will be dropped (redirected stream)
  longint unsigned outst_since;
  logic [39:0] ret_stack[$];
  longint unsigned now, n_over, n_req, n_resp, n_bad, n_spur, n_kill, n_flush, n_branch, n_inv, n_fill, n_pf, n_walk;

  // ---------------------------------------------------------------- L1.5 model state
  typedef struct { logic [3:0] id; logic [39:0] pa; longint unsigned due; bit pf; } pend_t;
  pend_t pend[$];
  logic [39:0] filled[$];       // lines filled at least once (back-invalidation candidates)
  bit          ack_now;
  int unsigned ack_wait;
  bit          resp_now, inv_now;
  logic [3:0]  resp_id;
  logic [39:0] resp_pa, inv_pa;
  always_comb begin
    fresp = '0;
    fresp.noc_ack = ack_now;
    if (resp_now) begin
      fresp.valid = 1'b1;
      fresp.id    = resp_id;
      fresp.data  = mem_line(resp_pa);
    end else if (inv_now) begin
      fresp.valid     = 1'b1;
      fresp.inv.valid = 1'b1;
      fresp.inv.paddr = inv_pa;
    end
  end

  function automatic logic [39:0] pick_target(logic [39:0] from, bit far);
    logic [39:0] t;
    if (far) t = VA_BASE + 40'(($urandom % (pages * 256)) * 16);
    else begin
      int signed d = int'($urandom % 257) - 128;           // +-2 KiB
      t = from + 40'(d * 16);
      if (t < VA_BASE || t >= VA_BASE + 40'(pages * 4096)) t = VA_BASE + 40'(($urandom % (pages * 256)) * 16);
    end
    return {t[39:4], 4'h0};
  endfunction

  // ---------------------------------------------------------------- per-cycle TB process
  // Everything is evaluated at the negative edge: DUT outputs of the current cycle are stable, and
  // the inputs for the next cycle are set up here (the DUT samples them at the next posedge).
  initial begin
    want = 0; next_va = VA_BASE; kill_now = 0; redirect_pending = 0; flush_now = 0; outst = 0;
    ack_now = 0; ack_wait = 0; resp_now = 0; inv_now = 0; ptw_now = 0; walk_busy = 0;
    for (int i = 0; i < 4; i++) tlb_v[i] = 0;
    now = 0;
    repeat (5) @(posedge clk);
    rstn = 1;
    forever begin
      @(negedge clk);
      now++;

      // -- core, step 1: a kill sampled at the last posedge abandons the outstanding request; then
      // the request accepted at that posedge (never in a kill cycle) becomes the outstanding one.
      // A redirect decided last cycle puts that (sequential) request on a wrong path, unkilled.
      if (kill_q) outst = 0;
      if (acc_q) begin
        if (outst) begin n_over++; if (n_over <= 10) $display("[%0d] request va=%h accepted while va=%h still outstanding", now, acc_va_q, outst_va); end
        outst = 1; outst_va = acc_va_q; outst_since = now; n_req++;
        outst_discard = redirect_pending;
        next_va = acc_va_q + 16;                 // sequential prediction
      end
      if (redirect_pending) begin next_va = redirect_target; redirect_pending = 0; end
      // -- core, step 2: kill decision for this cycle (a trap or CSR flush at commit)
      kill_now = 0; flush_now = 0;
      if (chance(p_kill)) begin
        automatic int unsigned k = $urandom % 4;
        kill_now = 1; n_kill++;
        if (chance(30)) begin flush_now = 1; n_flush++; end
        // trap vector (far), or a re-fetch near the current point: the same block, or one or two
        // blocks back (a CSR flush or xret into code the fetch had already run past)
        if (k == 0) next_va = pick_target(next_va, 1);
        else begin
          automatic logic [39:0] cur = outst ? outst_va : next_va;
          next_va = cur - 40'((k - 1) * 16);
          if (next_va < VA_BASE) next_va = VA_BASE;
        end
      end
      // -- core, step 3: the response of this cycle (ignored in a kill cycle: IF2 is flushed)
      if (dresp.valid && !kill_now) begin
        n_resp++;
        if (!outst) begin
          n_spur++;
          if (n_spur <= 10 || verbose) $display("[%0d] SPURIOUS response with no request outstanding: data=%h", now, dresp.data);
        end else begin
          automatic logic [39:0]  pa  = va2pa(outst_va);
          automatic logic [127:0] exp = mem_block(pa);
          if (dresp.xcpt_valid) $display("[%0d] unexpected xcpt for va=%h", now, outst_va);
          else if (dresp.data !== exp) begin
            n_bad++;
            $display("[%0d] MISMATCH va=%h pa=%h blk=%0d: got line pa=%h blk=%0d (got=%h exp=%h)%s", now, outst_va, pa,
                     outst_va[5:4], {pa[39:34], dresp.data[31:4], 6'h0}, dresp.data[3:2], dresp.data, exp,
                     outst_discard ? " [on a path the core already left]" : "");
          end
          outst = 0;
          // the core decodes the block: maybe a branch, call or return (redirect next cycle, no kill)
          if (!outst_discard && chance(p_branch)) begin
            automatic int unsigned k = $urandom % 10;
            n_branch++; redirect_pending = 1;
            if (k < 3 && ret_stack.size() < 64) begin ret_stack.push_back(outst_va + 16); redirect_target = pick_target(outst_va, chance(500)); end
            else if (k < 6 && ret_stack.size() > 0) redirect_target = ret_stack.pop_back();
            else redirect_target = pick_target(outst_va, chance(300));
          end
        end
      end
      want = !kill_now;
      if ((outst && (now - outst_since) > 20000) || notready_cnt > 20000) begin
        $display("[%0d] HANG: request va=%h outstanding for 20000 cycles", now, outst_va);
        $display("RESULT seed=%0d HANG req=%0d resp=%0d bad=%0d spurious=%0d", seed, n_req, n_resp, n_bad, n_spur);
        $finish;
      end

      // -- L1.5: acknowledge and record the request of this cycle
      if (ack_now) begin
        automatic pend_t p;
        p.id = ackreq_q.id; p.pa = {ackreq_q.paddr[39:6], 6'h0}; p.pf = ackreq_q.prefetch;
        if (!ackreq_q.valid) $display("[%0d] TB: noc_ack without a request", now);
        p.due = now + (chance(700) ? 8 + $urandom % 23 : 150 + $urandom % 251);
        pend.push_back(p); n_fill++; if (p.pf) n_pf++;
        if (verbose) $display("[%0d] freq id=%0d pa=%h pf=%0d due=%0d", now, p.id, p.pa, p.pf, p.due);
      end
      if (resp_now) begin
        filled.push_back(resp_pa);
        if (filled.size() > 256) void'(filled.pop_front());
      end
      // -- L1.5: next cycle's ack, data response or invalidation
      if (ack_now) begin ack_now = 0; ack_wait = $urandom % 4; end
      else if (freq.valid) begin
        if (ack_wait == 0) ack_now = 1; else ack_wait--;
      end
      resp_now = 0; inv_now = 0;
      begin
        automatic int due[$]; due.delete(); // rebuilt every cycle: stale indices would make pend[j] read an empty queue (phantom response)
        foreach (pend[i]) if (pend[i].due <= now) due.push_back(i);
        if (due.size() > 0) begin
          automatic int j = due[$urandom % due.size()];
          resp_now = 1; resp_id = pend[j].id; resp_pa = pend[j].pa;
          pend.delete(j);
        end else if (filled.size() > 0 && chance(p_inv)) begin
          automatic logic [39:0] c = filled[$urandom % filled.size()];
          automatic bit inflight = 0;
          foreach (pend[i]) if (pend[i].pa == c) inflight = 1;
          if (!inflight || inv_inflight) begin inv_now = 1; inv_pa = c; n_inv++; end
        end
      end

      // -- ITLB: walks
      if (walk_busy) begin
        if (walk_left == 0) begin
          automatic int v = $urandom % 4;
          tlb_v[v] = 1; tlb_vpn[v] = walk_vpn; walk_busy = 0;   // entry written, back to idle
        end else walk_left--;
      end else if (miss_q) begin
        walk_busy = 1; walk_vpn = miss_vpn_q; walk_left = 8 + $urandom % 33; n_walk++;
      end
      // occasional TLB eviction keeps the miss rate up
      if (chance(p_tlbmiss / 50)) tlb_v[$urandom % 4] = 0;

      if (now >= cycles) begin
        $display("RESULT seed=%0d %s req=%0d resp=%0d bad=%0d spurious=%0d overtaken=%0d kills=%0d flushes=%0d branches=%0d fills=%0d prefetches=%0d invals=%0d walks=%0d",
                 seed, n_bad ? "FAIL" : "PASS", n_req, n_resp, n_bad, n_spur, n_over, n_kill, n_flush, n_branch, n_fill, n_pf, n_inv, n_walk);
        $finish;
      end
    end
  end

  // WRCHECK: every write of a line into the cache must carry the data of the line its tag and index
  // name (memory word 0 of line pa = pa[33:6] << 4)
  longint unsigned n_wrbad;
  always @(negedge clk) if (rstn && dut.control.wr && !dut.invalidation_valid && dut.tsram_write_enable) begin
    automatic logic [33:0] line = {dut.tag_q, dut.vaddr_q[11:6]};
    automatic logic [27:0] got  = dut.fresp_mem.data[31:4];
    if (got !== line[27:0]) begin
      n_wrbad++;
      if (n_wrbad <= 20) $display("[%0d] WRCHECK cache line pa=%h written with the data of line pa=%h (st=%0d tmphit=%0d fmem.id=%0d fstatus pa=%h s2kill=%0d)",
        now, {line, 6'h0}, {line[33:28], got, 6'h0}, dut.icache_ctrl.state_q, dut.tmp_hit, dut.fresp_mem.id,
        dut.fstatus[dut.fresp_mem.id].paddr, dut.s2_kill_q);
    end
  end
  // ARRAYCHECK: after any data or tag SRAM write, every valid way at the written index must hold the
  // data of the line its tag names
  bit         arr_chk;
  logic [5:0] arr_idx [2];
  always @(posedge clk) begin
    arr_chk    <= rstn && (((|dut.dsram_req_valid) && dut.control.wr && !dut.invalidation_valid) || ((|dut.tsram_req_valid) && dut.tsram_write_enable));
    arr_idx[0] <= dut.dsram_index;
    arr_idx[1] <= dut.tsram_index;
  end
  longint unsigned n_arrbad;
  for (genvar k = 0; k < 4; k++) begin : arrchk
    always @(negedge clk) if (arr_chk) for (int j = 0; j < 2; j++) begin
      automatic logic [5:0]  ix  = arr_idx[j];
      automatic logic [27:0] tg  = dut.tag_sram_.tag_way[k].tag_way_.memory[ix];
      automatic logic [27:0] got = dut.data_sram_.way[k].sram_.memory[ix][31:4];
      automatic logic [33:0] line = {tg, ix};
      if (dut.tag_sram_.tag_way[k].vbit_vec[ix] && got !== line[27:0]) begin
        n_arrbad++;
        if (n_arrbad <= 20) $display("[%0d] ARRAYCHECK way %0d idx %h: tag names line pa=%h, data is line pa=%h (st=%0d wr=%0d dreq.v=%0d s1fv=%0d dsram_req=%b tsram_req=%b tsram_we=%0d inv=%0d tmphit=%0d)",
          now, k, ix, {line, 6'h0}, {line[33:28], got, 6'h0}, dut.icache_ctrl.state_q, dut.control.wr, dreq.valid,
          dut.s1_fetch_valid, dut.dsram_req_valid, dut.tsram_req_valid, dut.tsram_write_enable, dut.invalidation_valid, dut.tmp_hit);
      end
    end
  end
  // per-cycle dump of Vidriol internals in a cycle window (+dbg_from=N +dbg_to=N)
  int unsigned dbg_from = 0, dbg_to = 0;
  initial begin void'($value$plusargs("dbg_from=%d", dbg_from)); void'($value$plusargs("dbg_to=%d", dbg_to)); end
  always @(negedge clk) if (now >= dbg_from && now < dbg_to)
    $display("DBG %0d st=%0d dreq(v%0d k%0d %h) rdy=%0d | s2(dv%0d fv%0d hit%0d miss%0d) va_q=%h tag_d=%h | pbrd_q=%0d rdv=%0d s2rdv=%0d s2stall=%0d inprog=%0d done=%0d tmphit=%0d hasn=%0d | s3(v%0d dm%0d) s3fv=%0d s3pa=%h infl=%0d | fgnt=%0d pgnt=%0d pv=%0d freq(v%0d %h pf%0d id%0d) | fresp(v%0d id%0d inv%0d) fmem(v%0d id%0d) bp=%0d wr=%0d resp=%0d",
      now, dut.icache_ctrl.state_q, dreq.valid, dreq.kill, dreq.xaddr[39:0], dresp.ready,
      dut.s2_dreq_valid_q, dut.s2_fetch_valid_q, dut.s2_hit, dut.s2_tresp.miss, dut.vaddr_q[39:0], dut.tag_d,
      dut.pb_read_valid_q, dut.pref_buf_.read_valid, dut.pref_buf_.s2_read_valid, dut.pref_buf_.s2_stall_read,
      dut.pref_buf_.match_check_in_progress, dut.pb_check_done, dut.tmp_hit, dut.tmp_has_dreq_n,
      dut.s3_req_ctrl_q.valid, dut.s3_req_ctrl_q.dmiss, dut.s3_freq_valid, dut.s3_freq_paddr, dut.s3_dreq_in_flight,
      dut.control.freq_gnt, dut.control.pfreq_gnt, dut.prefetch_valid, freq.valid, freq.paddr, freq.prefetch, freq.id,
      fresp.valid, fresp.id, fresp.inv.valid, dut.fresp_mem.valid, dut.fresp_mem.id, dut.control.bypass_gnt, dut.control.wr, dresp.valid);
endmodule

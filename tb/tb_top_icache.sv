/* -----------------------------------------------------------------------------
 * Copyright (c) 2021-2026 Barcelona Supercomputing Center (BSC)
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
 * File       : tb_top_icache.sv
 * Author     : Neiel Leyva
 * Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * -----------------------------------------------------------------------------
 */

import drac_icache_pkg::*;

`timescale 1 ns/ 1 ns
module tb_top_icache();

`define VBIT tb_top_icache.__DUT__._tag_sram_.tag_way[0].vbit_vec

parameter CLK        = 50;
parameter CLK_HALF   = CLK / 2;

parameter _CHUNK0_ = 128'hCCCC_CCCC_8888_8888_4444_4444_0000_0000 ;
parameter _CHUNK1_ = 128'h1C1C_1C1C_1818_1818_1414_1414_1010_1010 ;
parameter _CHUNK2_ = 128'h2C2C_2C2C_2828_2828_2424_2424_2020_2020 ;
parameter _CHUNK3_ = 128'h4C4C_4C4C_4848_4848_3434_3434_3030_3030 ;

int idx_off, ppn_off, reset_idx ;
logic   clk                ;
logic   rstn               ;
logic   flush              ;
logic   rst_idx            ;
dreq_t  lagarto_ireq       ;       
frsp_t  ifill_resp         ;       
trsp_t  mmu_tresp          ;       
drsp_t  icache_resp        ;       
treq_t  icache_treq        ;       
freq_t  icache_ifill_req   ;           

top_icache __DUT__(
    .clk_i             ( clk                ),       
    .rstn_i            ( rstn               ),
    .flush_i           ( flush              ),
    .dreq_i            ( lagarto_ireq       ),
    .fresp_i           ( ifill_resp         ),
    .tresp_i           ( mmu_tresp          ),
    .dresp_o           ( icache_resp        ),
    .treq_o            ( icache_treq        ),
    .freq_o            ( icache_ifill_req   ),
    .imiss_time_pmu_o  (  ),
    .imiss_kill_pmu_o  (  )
);

`ifdef ICACHE_MONITOR
icache_monitor __monitor__(
    .clk_i(clk)
);
`endif

// Clock
always #CLK_HALF clk = ~clk ;

// block delivery
always @* begin 
    if(icache_ifill_req.valid) ifill_process();
end

// valid request to instruction cache
always @* begin 
    if(icache_resp.ready & rstn) 
        lagarto_ireq.valid = 1'b1 ;
    else
        lagarto_ireq.valid = 1'b0 ;
end

//PC+4 emulator
always_ff @ (posedge clk) begin
    if(rst_idx)
        idx_off = reset_idx ;
    else if(lagarto_ireq.valid)
        idx_off = idx_off+4 ;
    else                            
        idx_off = idx_off   ;
end 

//instruction cache inputs
always @* begin
    if (rstn) begin
        lagarto_ireq.vpn = 28'h0          ;
        lagarto_ireq.idx = 12'h40+idx_off ;
        mmu_tresp.ppn    = 20'h12+ppn_off ;
    end
end


// Tests
initial begin
    set();
    reset();
    test_fill();
    test_fill_way();
    //test_kill();
    repeat (2) @(posedge clk);
    $finish;
end

task automatic reset;
        rstn  = 1'b1;
endtask

task automatic set;
    begin
        clk          <=  1'b1        ;
        rstn         <=  1'b0        ;
        flush        <=  '{default:0};   
        lagarto_ireq <=  '{default:0};  
        ifill_resp   <=  '{default:0};  
        mmu_tresp    <=  '{default:0}; 
        idx_off      <= 0 ;
        ppn_off      <= 0 ;    
        rst_idx      <= 1'b0 ;    
        reset_idx    <= 0 ;
        $display("\n*** Running testbench ***\n");
        #CLK;
    end
endtask

task automatic test_fill;
begin 
    $display ("\n:: test fill ::\n") ;
    repeat (80) begin
        @(posedge clk);
    end
end
endtask

task automatic test_fill_way;
begin 
    $display ("\n:: test fill 4 way ::\n");
    rst_idx = 1'b1;
    ppn_off=ppn_off+1; 
    repeat (60) begin
        repeat (160) begin
            @(posedge clk);
            rst_idx = 1'b0;
        end
        rst_idx = 1'b1;
        ppn_off=ppn_off+1; 
    end
end
endtask

task automatic test_kill;
begin 
    $display ("\n:: test kill ::\n") ;
    repeat (4) @(posedge clk);
    lagarto_ireq.kill = 1'b1 ;
    rst_idx           = 1'b1 ;
    reset_idx         = 'h40 ;
    @(posedge clk);
    rst_idx           = 1'b0 ;
    lagarto_ireq.kill = 1'b0 ;
    repeat (16) @(posedge clk);
end
endtask

task automatic ifill_process;
begin
    repeat(10) @(posedge clk);
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b00;
    ifill_resp.data  <= _CHUNK0_;
    @(posedge clk);
    ifill_resp.valid <= 1'b0;
    @(posedge clk);
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b01;
    ifill_resp.data  <= _CHUNK1_;
    @(posedge clk);
    ifill_resp.valid <= 1'b0;
    @(posedge clk);
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b10;
    ifill_resp.data  <= _CHUNK2_;
    @(posedge clk);
    ifill_resp.valid <= 1'b0;
    @(posedge clk);
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b11;
    ifill_resp.data  <= _CHUNK3_;
    @(posedge clk);
    ifill_resp.valid <= 1'b0;
    end
endtask

endmodule



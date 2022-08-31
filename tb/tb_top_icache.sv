/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : tb_top_icache.sv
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

`timescale 1 ns/ 1 ns
module tb_top_icache();

`define VBIT tb_top_icache.__DUT__._tag_sram_.tag_way[0].vbit_vec

parameter CLK_PERIOD = 50;
parameter CLK_HALF   = CLK_PERIOD / 2;

parameter _CHUNK0_ = 128'hCCCC_CCCC_8888_8888_4444_4444_0000_0000 ;
parameter _CHUNK1_ = 128'h1C1C_1C1C_1818_1818_1414_1414_1010_1010 ;
parameter _CHUNK2_ = 128'h2C2C_2C2C_2828_2828_2424_2424_2020_2020 ;
parameter _CHUNK3_ = 128'h4C4C_4C4C_4848_4848_3434_3434_3030_3030 ;

int idx_off,ppn_off;
logic   clk                ;
logic   rstn               ;
logic   flush              ;   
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
always #CLK_HALF clk  = ~clk ;

// Tests
initial begin
    set();
    @(posedge clk);
    reset();
    test_fill();
    //test_fill_way();
    repeat (2) @(posedge clk) ;
    $finish;
end

// block delivery
always @* begin 
    if(icache_ifill_req.valid) ifill_process();
    else @(posedge clk) ;
end

task automatic reset;
    begin
        rstn  = 1'b1;
    end
endtask

task automatic set;
    begin
        clk               =  1'b1        ;
        rstn              =  1'b0        ;
        flush             =  '{default:0};   
        lagarto_ireq      =  '{default:0};  
        ifill_resp        =  '{default:0};  
        mmu_tresp         =  '{default:0}; 
        idx_off           = 0 ;
        ppn_off           = 0 ;    
        $display("\n*** Running testbench ***\n");
    end
endtask

task automatic test_fill;
begin 
    $display ("\n:: test fill ::\n");
    repeat (40) begin
        #0.5 
        if(icache_resp.ready) new_req(idx_off,ppn_off);
        if(icache_resp.valid) idx_off=idx_off+4;
        if(~icache_resp.ready) lagarto_ireq.valid   =  1'b0      ;
        @(posedge clk);
    end
end
endtask

task automatic test_fill_way;
begin 
    int idx_off,ppn_off;
    $display ("\n:: test fill 4 way ::\n");

    idx_off = 0;
    ppn_off = 4;    
    repeat (20) begin
        repeat (4) begin
            if(icache_resp.ready) begin
                new_req(idx_off,ppn_off);
                idx_off=idx_off+4;
            end    
            else if(!icache_resp.ready) begin
                lagarto_ireq.valid = 1'b0 ;  
            end
            @(posedge clk);
        end
       @(posedge clk);
       idx_off = 0;
       ppn_off=ppn_off+4; 
    end
end
endtask

task automatic new_req(input int idx, input int ppn);
begin
    lagarto_ireq.valid   =  1'b1      ;  
    lagarto_ireq.vpn     = 28'h0      ;
    lagarto_ireq.idx     = 12'h40+idx ;
    mmu_tresp.ppn        = 20'h12+ppn ;
    //@(posedge clk);
    //lagarto_ireq.valid   =  1'b0      ;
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



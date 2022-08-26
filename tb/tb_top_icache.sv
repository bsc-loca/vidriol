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
    reset();
    test_miss();
    //test_hit();
    //test_miss_kill();
    //test_miss_flush();
    //test_fill_ways();
    #100;
    $finish;
end

// block delivery
always begin 
    if(icache_ifill_req.valid) ifill_process();
    else @(posedge clk);
end


task automatic reset;
    begin
        #50;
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
        $display("\n*** Running testbench ***\n");
    end
endtask

task automatic test_miss;
begin
    int idx_off,ppn_off;
    idx_off  = 0;
    ppn_off = 0;
    
    $display (":: test_miss ::");
    
    repeat (15) begin
        #1
        if(icache_resp.ready) begin
            new_req(idx_off,ppn_off);
            idx_off=idx_off+4;
        end    
        else if(!icache_resp.ready) begin
            lagarto_ireq.valid = 1'b0 ;  
            idx_off=idx_off;
        end
        @(posedge clk); 
    end 
         
end
endtask


task automatic new_req(input int idx, input int ppn);
begin
    lagarto_ireq.valid   =  1'b1      ;  
    lagarto_ireq.vpn     = 28'h0      ;
    lagarto_ireq.idx     = 12'h40+idx ;
    mmu_tresp.ppn        = 20'h12+ppn ;
end
endtask



task automatic test_hit;
    begin
    $display (":: test_hit  ::");    
    lagarto_ireq.valid   <=  1'b1  ;  
    lagarto_ireq.vpn     <= 28'h0  ;
    lagarto_ireq.idx     <= 12'h4C ; 
    #50 
    lagarto_ireq.valid   <=  1'b0 ;
    end
endtask

task automatic test_miss_kill;
    begin
    $display (":: test_miss_kill  ::");    
    lagarto_ireq.valid   <=  1'b1  ;  
    lagarto_ireq.vpn     <= 28'h0  ;
    lagarto_ireq.idx     <= 12'h104 ;
    mmu_tresp.ppn        <= 20'h12 ; 
    #50 
    lagarto_ireq.valid   <=  1'b0 ;
    #250 //ifill valid return
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b00;
    ifill_resp.data  <= _CHUNK0_;
    #50
    lagarto_ireq.kill   <=  1'b1  ;  
    ifill_resp.valid    <=  1'b0  ;
    #50
    lagarto_ireq.kill   <=  1'b0  ;  
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b01;
    ifill_resp.data  <= _CHUNK1_;
    #50
    ifill_resp.valid    <=  1'b0  ;
    #50
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b10;
    ifill_resp.data  <= _CHUNK2_;
    #50
    ifill_resp.valid    <=  1'b0  ;
    #50
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b11;
    //ifill_resp.ack   <= 1'b1;
    ifill_resp.data  <= _CHUNK3_;
    #50
    ifill_resp.valid <= 1'b0;
    //ifill_resp.ack   <= 1'b0;
    #50 
    if (icache_resp.ready && !icache_resp.valid && !`VBIT[lagarto_ireq.idx[11:6]]) begin
        $display ("\nTime %0d ns", $time);
        $display ("test  -->>  PASS!\n");    
    end
    else begin     
        $error   ("test  -->>  FAIL!\n");
        $finish;
    end
    end
endtask

task automatic test_miss_flush;
    begin
    $display (":: test_miss_flush  ::");    
    lagarto_ireq.valid   <=  1'b1  ;  
    lagarto_ireq.vpn     <= 28'h0  ;
    lagarto_ireq.idx     <= 12'h104 ;
    mmu_tresp.ppn        <= 20'h12 ; 
    #50 
    lagarto_ireq.valid   <=  1'b0 ;
    #250 //ifill valid return
    ifill_process();
    lagarto_ireq.valid   <=  1'b1  ;  
    lagarto_ireq.vpn     <= 28'h0  ;
    lagarto_ireq.idx     <= 12'h104 ;
    mmu_tresp.ppn        <= 20'h13 ; 
    #50 
    lagarto_ireq.valid   <=  1'b0 ;
    #250 //ifill valid return 
    ifill_process();
    lagarto_ireq.valid   <=  1'b1  ;  
    lagarto_ireq.vpn     <= 28'h0  ;
    lagarto_ireq.idx     <= 12'h104 ;
    mmu_tresp.ppn        <= 20'h14 ; 
    #50 
    lagarto_ireq.valid   <=  1'b0 ;
    #250 //ifill valid return 
    flush            <=  1'b1  ;  
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b00;
    ifill_resp.data  <= _CHUNK0_;
    #50
    flush            <=  1'b0  ;  
    ifill_resp.valid <=  1'b0;
    #50
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b01;
    ifill_resp.data  <= _CHUNK1_;
    #50
    ifill_resp.valid <=  1'b0;
    #50
    flush            <= 1'b0 ;  
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b10;
    ifill_resp.data  <= _CHUNK2_;
    #50
    ifill_resp.valid <=  1'b0;
    #50
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b11;
    //ifill_resp.ack   <= 1'b1;
    ifill_resp.data  <= _CHUNK3_;
    #50
    ifill_resp.valid <= 1'b0;
    //ifill_resp.ack   <= 1'b0;
    #50 
    if (icache_resp.ready && !icache_resp.valid && !(|`VBIT)) begin
        $display ("\nTime %0d ns", $time);
        $display ("test  -->>  PASS!\n");    
    end
    else begin     
        $error   ("test  -->>  FAIL!\n");
        $finish;
    end
    end
endtask


task automatic test_fill_ways;
    begin
    $display (":: test_fill_ways ::");    
    lagarto_ireq.valid   <=  1'b1  ;  
    lagarto_ireq.vpn     <= 28'h0  ;
    lagarto_ireq.idx     <= 12'h50 ;
    mmu_tresp.ppn        <= 20'h13 ;
    #50 
    lagarto_ireq.valid   <=  1'b0 ; 
    #250 
    ifill_process();
    #100
    ////dataresp_verif();
    lagarto_ireq.valid   <=  1'b1  ;  
    lagarto_ireq.vpn     <= 28'h0  ;
    lagarto_ireq.idx     <= 12'h50 ;
    mmu_tresp.ppn        <= 20'h14 ;
    #50 
    lagarto_ireq.valid   <=  1'b0 ; 
    #250 
    ifill_process();
    #100
    ////dataresp_verif();
    lagarto_ireq.valid   <=  1'b1  ;  
    lagarto_ireq.vpn     <= 28'h0  ;
    lagarto_ireq.idx     <= 12'h50 ;
    mmu_tresp.ppn        <= 20'h15 ;
    #50 
    lagarto_ireq.valid   <=  1'b0 ; 
    #250 
    ifill_process();
    #100
    //dataresp_verif();
    lagarto_ireq.valid   <=  1'b1  ;  
    lagarto_ireq.vpn     <= 28'h0  ;
    lagarto_ireq.idx     <= 12'h50 ;
    mmu_tresp.ppn        <= 20'h16 ;
    #50 
    lagarto_ireq.valid   <=  1'b0 ; 
    #250 
    ifill_process();
    #100
    //dataresp_verif();
    lagarto_ireq.valid   <=  1'b1  ;  
    lagarto_ireq.vpn     <= 28'h0  ;
    lagarto_ireq.idx     <= 12'h50 ;
    mmu_tresp.ppn        <= 20'h17 ;
    #50 
    lagarto_ireq.valid   <=  1'b0 ; 
    #250 
    ifill_process();
    //#100
    //dataresp_verif();
    end
endtask

task automatic ifill_process;
    begin
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b00;
    ifill_resp.data  <= _CHUNK0_;
    #50
    ifill_resp.valid <= 1'b0;
    #50
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b01;
    ifill_resp.data  <= _CHUNK1_;
    #50
    ifill_resp.valid <= 1'b0;
    #50
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b10;
    ifill_resp.data  <= _CHUNK2_;
    #50
    ifill_resp.valid <= 1'b0;
    #50
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b11;
    ifill_resp.data  <= _CHUNK3_;
    #50
    ifill_resp.valid <= 1'b0;
    end
endtask

endmodule



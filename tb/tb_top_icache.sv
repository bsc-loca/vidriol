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

`define RAM tb_top_icache.__DUT__.icache_memory
`define LRU tb_top_icache.__DUT__.replace_unit
`define FSM tb_top_icache.__DUT__.icache_ctrl
 

`timescale 1 ns/ 1 ns
module tb_top_icache();

logic          clk                ;
logic          rstn               ;
logic          flush              ;   
ireq_i_t       lagarto_ireq       ;       
ifill_resp_i_t ifill_resp         ;       
tresp_i_t      mmu_tresp          ;       
iresp_o_t      icache_resp        ;       
treq_o_t       icache_treq        ;       
ifill_req_o_t  icache_ifill_req   ;           

top_icache __DUT__(
    .clk_i             ( clk                ),       
    .rstn_i            ( rstn               ),
    .flush_i           ( flush              ),
    .lagarto_ireq_i    ( lagarto_ireq       ),
    .ifill_resp_i      ( ifill_resp         ),
    .mmu_tresp_i       ( mmu_tresp          ),
    .icache_resp_o     ( icache_resp        ),
    .icache_treq_o     ( icache_treq        ),
    .icache_ifill_req_o( icache_ifill_req   ),
    .imiss_time_pmu_o  (  ),
    .imiss_kill_pmu_o  (  )
);

initial clk  = 1'b1;
always #25 clk  = ~clk ;

task automatic reset;
    begin
        rstn  <= 1'b0; 
        #50;
        rstn  <= 1'b1;
    end
endtask


task automatic set;
    begin
        clk               <= 1'b1;
        rstn              <= 1'b0;
        flush             <=  '{default:0};   
        lagarto_ireq      <=  '{default:0};  
        ifill_resp        <=  '{default:0};  
        mmu_tresp         <=  '{default:0}; 
        $display("\n*** Running testbench ***\n");
    end
endtask

initial begin
    set();
    reset();
    test();
    test();
    #50;
    $finish;
end

task automatic test;
    begin
    lagarto_ireq.valid   <=  1'b1 ;  
    lagarto_ireq.vpn     <= 28'h0 ;
    lagarto_ireq.idx     <= 12'h14;
    
    #50 
    lagarto_ireq.valid   <=  1'b0 ;
    
    #250 //ifill valid return
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b00;
    ifill_resp.data  <= 128'hCCCC_CCCC_8888_8888_4444_4444_0000_0000;
    #50
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b01;
    ifill_resp.data  <= 128'h1C1C_1C1C_1818_1818_1414_1414_1010_1010;
    #50
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b10;
    ifill_resp.data  <= 128'h2C2C_2C2C_2828_2828_2424_2424_2020_2020;
    #50
    ifill_resp.valid <= 1'b1;
    ifill_resp.beat  <= 2'b11;
    ifill_resp.ack   <= 1'b1;
    ifill_resp.data  <= 128'h4C4C_4C4C_4848_4848_3434_3434_3030_3030;
    #50
    ifill_resp.valid <= 1'b0;
    ifill_resp.ack   <= 1'b0;
    #100 
        if(icache_resp.data == 128'h1C1C_1C1C_1818_1818_1414_1414_1010_1010) begin
            $display ("Time %-d ns", $time);
            $display ("Test 0,  TEST PASSED!\n");
            //$display ("Write enable =  %h", `FSM.cache_wr_ena_o   );
            //$display ("ADDR         =  %h", `RAM.addr_i           );
            //$display ("WAY          =  %h", `LRU.way_to_replace_d );
        end
        else begin 
            $error   ("Test 0.");
            $finish;
        end
    end
endtask




endmodule



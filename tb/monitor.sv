/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : monitor.sv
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

module icache_monitor (
    input  logic  clk_i 
);

parameter _CHUNK0_ = 128'hCCCC_CCCC_8888_8888_4444_4444_0000_0000 ;
parameter _CHUNK1_ = 128'h1C1C_1C1C_1818_1818_1414_1414_1010_1010 ;
parameter _CHUNK2_ = 128'h2C2C_2C2C_2828_2828_2424_2424_2020_2020 ;
parameter _CHUNK3_ = 128'h4C4C_4C4C_4848_4848_3434_3434_3030_3030 ;


`define TOP tb_top_icache
`define RAM tb_top_icache.__DUT__._data_sram_
`define TAG tb_top_icache.__DUT__._tag_sram_

logic clearreg1,clearreg2;

logic [3:0] dway,tway;
logic [11:0] reg1_d, reg1_q;
logic [2:0] reg2_d, reg2_q;


always_comb begin
        if (`RAM.req_i &~`RAM.we_i) $display ("mem, rd enable. ADDR = %h     ",`RAM.addr_i);
        if (`RAM.req_i & `RAM.we_i) $display ("mem, wr enable. ADDR = %h [%h]",`RAM.addr_i,dway);
        if (`TAG.req_i &~`TAG.we_i) $display ("tag, rd enable. ADDR = %h     ",`TAG.addr_i);
        if (`TAG.req_i & `TAG.we_i) $display ("tag, wr enable. ADDR = %h [%h]",`TAG.addr_i,tway);
end

always_comb begin
    if (|`TOP.lagarto_ireq.idx[1:0] ) $fatal (1,"The target address is not four-byte aligned\n");
end

always_comb begin
    case(`RAM.req_i)
        4'b0001: dway = 4'h1;
        4'b0010: dway = 4'h2;
        4'b0100: dway = 4'h3;
        4'b1000: dway = 4'h4;
        default: dway = 4'h0;
    endcase
end

always_comb begin
    case(`TAG.req_i)
        4'b0001: tway = 4'h1;
        4'b0010: tway = 4'h2;
        4'b0100: tway = 4'h3;
        4'b1000: tway = 4'h4;
        default: tway = 4'h0;
    endcase
end

assign reg1_d    = (`TOP.lagarto_ireq.valid) ? `TOP.lagarto_ireq.idx : reg1_q ;


//registers
always_ff @ (posedge clk_i) begin
    if (!`TOP.rstn) begin
        reg1_q = 12'hF;
    end
    else begin
        reg1_q = reg1_d;
    end
end

always_comb begin
    if(`TOP.icache_resp.vaddr == reg1_q & `TOP.lagarto_ireq.valid &~ `TOP.__DUT__.dresp_o.valid & `TOP.__DUT__.dresp_o.ready) begin
            $error   ("idx %h -->> LOST request !\n",reg1_q); 
    end
end

always_comb begin
    if (`TOP.__DUT__.dresp_o.valid & `TOP.icache_resp.vaddr[3:2] == reg1_q[3:2] & `TOP.icache_resp.data == _CHUNK0_ ) begin
            $display ("Time %0d ns  -  idx %h  -->>  PASSED!", $time,`TOP.icache_resp.vaddr[11:0]);
    end
    else if (`TOP.__DUT__.dresp_o.valid & `TOP.icache_resp.vaddr[3:2] == reg1_q[3:2] & `TOP.icache_resp.data == _CHUNK1_) begin
            $display ("Time %0d ns  -  idx %h  -->>  PASSED!", $time,`TOP.icache_resp.vaddr[11:0]);
    end
    else if (`TOP.__DUT__.dresp_o.valid & `TOP.icache_resp.vaddr[3:2] == reg1_q[3:2] & `TOP.icache_resp.data == _CHUNK2_) begin
            $display ("Time %0d ns  -  idx %h  -->>  PASSED!", $time,`TOP.icache_resp.vaddr[11:0]);
    end
    else if (`TOP.__DUT__.dresp_o.valid & `TOP.icache_resp.vaddr[3:2] == reg1_q[3:2] & `TOP.icache_resp.data == _CHUNK3_) begin
            $display ("Time %0d ns  -  idx %h  -->>  PASSED!", $time,`TOP.icache_resp.vaddr[11:0]);
    end
    else if (`TOP.__DUT__.dresp_o.valid & `TOP.icache_resp.vaddr[3:2] == reg1_q[3:2] & `TOP.icache_resp.data != _CHUNK0_) begin
            $error   ("idx %h -->> DATA fail!\n",`TOP.icache_resp.vaddr[11:0]);    
    end
    else if (`TOP.__DUT__.dresp_o.valid & `TOP.icache_resp.vaddr[3:2] == reg1_q[3:2] & `TOP.icache_resp.data != _CHUNK1_) begin
            $error   ("idx %h -->> DATA fail!\n",`TOP.icache_resp.vaddr[11:0]);    
    end
    else if (`TOP.__DUT__.dresp_o.valid & `TOP.icache_resp.vaddr[3:2] == reg1_q[3:2] & `TOP.icache_resp.data != _CHUNK2_) begin
            $error   ("idx %h -->> DATA fail!\n",`TOP.icache_resp.vaddr[11:0]);    
    end
    else if (`TOP.__DUT__.dresp_o.valid & `TOP.icache_resp.vaddr[3:2] == reg1_q[3:2] & `TOP.icache_resp.data != _CHUNK3_) begin
            $error   ("idx %h -->> DATA fail!\n",`TOP.icache_resp.vaddr[11:0]);    
    end
end



endmodule

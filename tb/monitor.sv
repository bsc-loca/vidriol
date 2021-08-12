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

module icache_monitor (
    input  logic  clk_i 
);

`define TOP tb_top_icache
`define RAM tb_top_icache.__DUT__.icache_memory

logic [3:0] way;

always_comb begin 
    //if (`TOP.icache_resp.valid && (`TOP.icache_resp.data == _CHUNK3_)) begin     
    //    $display ("\nTime %0d ns", $time);
    //    $display ("Test 0,  TEST PASSED!\n");    
    //end
    //else begin
    //    $error   ("Test 0.");
    //    $finish;
    //end
    
    if (`RAM.data_req_i && `RAM.data_we_i) begin
        $display ("mem, wr enable. %h ADDR = %h",way,`RAM.addr_i);
    end
    
    if (`RAM.data_req_i && !`RAM.data_we_i) begin
        $display ("\nmem, rd enable. ADDR = %h\n",`RAM.addr_i);
    end

    if (|`TOP.lagarto_ireq.idx[1:0] ) begin     
        $fatal (1,"The target address is not four-byte aligned\n");
    end
end



always_comb begin
    case(`RAM.data_req_i)
        4'b0001: way = 4'h1;
        4'b0010: way = 4'h2;
        4'b0100: way = 4'h3;
        4'b1000: way = 4'h4;
        default: way = 4'h0;
    endcase
end





endmodule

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

//import drac_icache_pkg::*;

module icache_monitor (
    input  logic  clk_i 
);

`define RAM tb_top_icache.__DUT__.icache_memory

always_comb begin 
    if ( `RAM.data_req_i && `RAM.data_we_i ) begin
        $display ("Write enabled ADDR = %h", `RAM.addr_i);
    end
end

endmodule

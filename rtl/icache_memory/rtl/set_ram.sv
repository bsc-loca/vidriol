/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : set_ram.sv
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

/* Memory used to build a set*/
module set_ram(
    input  logic                  clk_i       ,
    input  logic                  rstn_i      ,
    input  logic                  req_i       ,
    input  logic                  we_i        ,
    input  logic  [SET_WIDHT-1:0] data_i      ,
    input  ramidx_t               addr_i      ,
    output logic  [SET_WIDHT-1:0] data_o
);

`ifdef QUARTUS_ALTERA

    //TODO: Parametrizar
    //logic [15:0][7:0] memory [0:ICACHE_DEPTH-1];
    logic [SET_WIDHT-1:0] memory [0:ICACHE_DEPTH-1];
                                                          
    always_ff @(posedge clk_i) begin
        if(req_i) begin
            if(we_i) begin // needs to be static, otherwise Altera wont infer it
                memory[addr_i] <= data_i;
                //memory[addr_i][0]  <= data_i[7:0]       ;
                //memory[addr_i][1]  <= data_i[15:8]      ;
                //memory[addr_i][2]  <= data_i[23:16]     ;
                //memory[addr_i][3]  <= data_i[31:24]     ;
                //memory[addr_i][4]  <= data_i[39:32]     ;
                //memory[addr_i][5]  <= data_i[47:40]     ;
                //memory[addr_i][6]  <= data_i[55:48]     ;
                //memory[addr_i][7]  <= data_i[63:56]     ;
                //memory[addr_i][8]  <= data_i[71:64]     ;
                //memory[addr_i][9]  <= data_i[79:72]     ;
                //memory[addr_i][10] <= data_i[87:80]     ;
                //memory[addr_i][11] <= data_i[95:88]     ;
                //memory[addr_i][12] <= data_i[103:96]    ;
                //memory[addr_i][13] <= data_i[111:104]   ;
                //memory[addr_i][14] <= data_i[119:112]   ;
                //memory[addr_i][15] <= data_i[127:120]   ;
            end 
            data_o <= memory[addr_i];
        end
    end

`else

    logic [SET_WIDHT-1:0] memory [0:ICACHE_DEPTH-1];

    always_ff @(posedge clk_i) begin
        if (!rstn_i) begin
            data_o <= '0;
            memory <= '{default:'0};
        end
        else if(req_i) begin
            if (we_i) memory[addr_i] <= data_i;
            else data_o <= memory[addr_i];
        end
    end

`endif

endmodule


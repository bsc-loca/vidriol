/* -----------------------------------------------
 * Project Name   : HPIC Package
 * File           : tb_pkg.sv
 * Organization   : Barcelona Supercomputing Center
 * Author(s)      : Joaquín Borràs Sarsa 
 * Email(s)       : joaquim.borras@bsc.es
 * References     : 
 * -----------------------------------------------
 * Revision History
 *  Revision   | Author    | Commit | Description
 *  *          | Joaquin B.|        | 
 * -----------------------------------------------
 */

package riscv_pkg;
localparam int unsigned XLEN = 64;
endpackage

package escher_riscv_pkg;
parameter type exception_code_et = logic[1:0];
endpackage

package escher_ctrl_pkg;
typedef struct {
  logic cacheable;
} physical_memory_attributes_t;
endpackage
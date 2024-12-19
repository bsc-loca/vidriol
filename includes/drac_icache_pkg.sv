/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : drac_icache_pkg.sv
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

package drac_icache_pkg;

  //-----------------------------------------
  //      PARAMETERS
  //---------------------------------------   
  localparam int unsigned  BLOCK_SIZE = 64     ; //
  localparam int unsigned  PADDR_SIZE = 32     ; //
  localparam int unsigned  TAG_OFF    = 1      ; //
  localparam int unsigned  PFETCH_OFF = 'h40   ;

  // Sv39 configuration    
  localparam int unsigned  PAGE_OFFSET = 12  ; //
  localparam int unsigned  VPN_WIDTH   = 27  ; //
  localparam int unsigned  VADDR_SIZE  = 40  ; // ToDo change this value to 39 and debug the error
  localparam int unsigned  PPN_WIDTH   = 20  ;//

//-----------------------------------------
//      CONTROL
//-----------------------------------------

typedef enum logic[3:0] {
    IDLE,
    DMISS_REQ, 
    DMISS, 
    TLB_MISS, 
    FILL, 
    KILL,
    REPLAY_TLB,
    WAIT_FSTATUS,
    WAIT_PREF_REQ,
    KILL_TLB
} ictrl_state_t ; // This structure is not instantiation-dependent

typedef struct packed {
    logic valid         ;
    logic tlbmiss       ;
    logic xcpt          ;
    logic dmiss         ;
    logic flush_kill    ;
    logic kill          ;
    logic flush         ;
} req_ctrl_t;

typedef struct packed {
    logic ready      ; // the cache is ready
    logic wr         ; // cache write enable
    logic freq_gnt   ; // dmiss request has been granted
    logic pfreq_gnt  ; // prefetch request has been granted
    logic bypass_gnt ; // data bypass has been granted
    logic replay_alloc_verify_valid;
    logic fill_ack   ; // dmiss request has been sent to L2
    logic stall_s3   ;
} ctrl_t;

endpackage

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
  localparam int unsigned  BLOCK_SIZE          = 64   ; //
  localparam int unsigned  XLEN                = 64   ; //
  localparam int unsigned  PADDR_SIZE          = 40   ; //
  localparam int unsigned  TAG_OFF             = 1    ; //
  localparam int unsigned  PFETCH_OFF          = 'h40 ;
  localparam int unsigned  CSR_PREFETCHER_BITS = 16   ;

  // Sv39 configuration    
  localparam int unsigned  PAGE_OFFSET         = 12   ; //
  localparam int unsigned  VPN_WIDTH           = 28   ; //
  localparam int unsigned  VADDR_SIZE          = 40   ; //
  localparam int unsigned  PPN_WIDTH           = 28   ; //

//-----------------------------------------
//      CONTROL
//-----------------------------------------

typedef enum logic[3:0] {
    IDLE          = 4'b0000,
    DMISS_REQ     = 4'b0001, 
    DMISS         = 4'b0010, 
    TLB_MISS      = 4'b0011, 
    FILL          = 4'b0100, 
    KILL          = 4'b0101,
    REPLAY_TLB    = 4'b0110,
    WAIT_FSTATUS  = 4'b0111,
    WAIT_PREF_REQ = 4'b1000,
    KILL_TLB      = 4'b1001,
    NC_MISS       = 4'b1010,
    NC_WAIT_ACK   = 4'b1011,
    NC_REQ        = 4'b1100
} ictrl_state_t ; // It must stay on the package, as it is accessed and cannot be declared in any other.

typedef struct packed {
    logic valid         ;
    logic tlbmiss       ;
    logic xcpt          ;
    logic dmiss         ;
    logic flush_kill    ;
    logic kill          ;
    logic flush         ;
    logic nc_req        ;
} req_ctrl_t;

typedef struct packed {
    logic ready      ; // the cache is ready
    logic wr         ; // cache write enable
    logic freq_gnt   ; // dmiss request has been granted
    logic nc_grant   ;
    logic pfreq_gnt  ; // prefetch request has been granted
    logic bypass_gnt ; // data bypass has been granted
    logic replay_alloc_verify_valid;
    logic fill_ack   ; // dmiss request has been sent to L2
    logic stall_s3   ;
} ctrl_t;

endpackage

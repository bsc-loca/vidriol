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
} ictrl_state_t ; // It must stay on the package, as it is accessed and cannot be declared in any other.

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

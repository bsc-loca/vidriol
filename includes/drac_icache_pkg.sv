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

//localparam int unsigned WORD_SIZE    = 64           ; //- Word size in a set.
//localparam int unsigned SET_WIDHT    = WORD_SIZE*2  ; //- Size of a set.
//localparam int unsigned ASSOCIATIVE  = 4            ; //- 
localparam int unsigned ICACHE_N_WAY = 4            ; //- Ways number.
localparam int unsigned ICACHE_WIDTH = 128          ; //- line size
localparam int unsigned ICACHE_DEPTH = 256          ; //- cache depth

localparam int unsigned TAG_WIDTH    = 20                        ; //- Tag size.
localparam int unsigned TAG_DEPTH    = ICACHE_DEPTH/ICACHE_N_WAY ; //- .
//localparam int unsigned WAY_WIDHT    = SET_WIDHT ; //- 

localparam int unsigned PADDR_SIZE          = 26  ;
localparam int unsigned VADDR_SIZE          = 40  ;
localparam int unsigned ICACHE_INDEX_WIDTH  = 12  ;
localparam int unsigned ICACHE_OFFSET_WIDTH = 4   ;
localparam int unsigned IDX_SIZE            = 12;
localparam int unsigned VPN_SIZE            = 28;


localparam int unsigned ICACHE_N_WAY_CLOG2 = $clog2(ICACHE_N_WAY) ;
localparam int unsigned RAM_IDX_WIDTH      = $clog2(ICACHE_DEPTH) ; 
localparam int unsigned TAG_IDX_WIDTH      = $clog2(TAG_DEPTH)    ; 


typedef logic [IDX_SIZE-1:0]           idx_t     ; //idx core request
typedef logic [VPN_SIZE-1:0]           vpn_t     ; //vpn core request
typedef logic [TAG_WIDTH-1:0]          tag_t     ;
typedef logic [RAM_IDX_WIDTH-1:0]      ramidx_t  ;
typedef logic [TAG_IDX_WIDTH-1:0]      tagidx_t  ;
typedef logic [ICACHE_N_WAY_CLOG2-1:0] wayidx_t  ;
typedef logic [ICACHE_N_WAY-1:0]       nway_t    ;
typedef logic [ICACHE_WIDTH-1:0]       cline_t   ;

//read ports
typedef logic [ICACHE_N_WAY-1:0][TAG_WIDTH-1:0]    rdtagport_t     ;
typedef logic [ICACHE_N_WAY-1:0][ICACHE_WIDTH-1:0] rdclineport_t   ;

`ifdef FETCH_ONE_INST
    localparam int unsigned FETCH_WIDHT = 32 ; // an instruction
`else
    localparam int unsigned FETCH_WIDHT = 128; // a line  
`endif

//------------------------------------------------------- exception
typedef struct packed {
    logic [63:0] cause;  // cause of exception
    logic [63:0] tval ;  // additional information of causing exception 
    logic        valid;
} xcpt_t;


//--------------------------------------------------------- iCache

typedef struct packed {
    logic             valid  ;   // we request a new word
    logic             kill   ;   // kill the current request
    idx_t             idx    ;
    vpn_t             vpn    ;  
} ireq_i_t;

typedef struct packed {
    logic                    ready;  // icache is ready
    logic                    valid;  // signals a valid read
    logic [FETCH_WIDHT-1 :0] data ;  // 2+ cycle out: tag
    logic   [VADDR_SIZE-1:0] vaddr;  // virtual address out
    logic                    xcpt ;  // we've encountered an exception
} iresp_o_t;


typedef enum logic[2:0] {NO_REQ, 
                         READ, 
                         MISS, 
                         TLB_MISS, 
                         REPLAY, 
                         KILL,
                         REPLAY_TLB,
                         KILL_TLB
                     } ictrl_state_t;

//------------------------------------------------------
//------------------------------------------------- MMU
    typedef struct packed {    
        logic                  miss ;
        logic                  ptw_v;  // ptw response valid
        logic   [19:0]         ppn  ;  // physical address in
        logic                  xcpt ;  // exception occurred during fetch
    } tresp_i_t;

    typedef struct packed {
        logic                  valid;       // address translation request
        vpn_t                  vpn  ;  
    } treq_o_t;


// ifill ports 
  
typedef struct packed {
    logic                            valid  ; //- valid invalidation and
                                              //  invalidate only affected way
    logic                            all    ; //- invalidate all ways
    logic [ICACHE_INDEX_WIDTH-1:0]   idx    ; //- index to invalidate
    logic [$clog2(ICACHE_N_WAY)-1:0] way    ; //- way to invalidate
} inval_t;
  
typedef struct packed {
    logic                 valid ; // Valid response
    //logic                 ack   ; // IFILL request was received
    logic [ICACHE_WIDTH-1:0] data  ; // Full cache line
    logic           [1:0] beat  ;
} ifill_resp_i_t;
                                                                          
typedef struct packed {
    logic                            valid  ;  // valid request
    //logic [$clog2(ICACHE_N_WAY)-1:0] way    ;  // way to replace
    logic [PADDR_SIZE-1:0]           paddr  ;  // physical address
} ifill_req_o_t;

// data read 
typedef struct packed {
    nway_t         val_bits ; // valid bits    
    rdtagport_t    tags     ; // tags 
    rdclineport_t  data     ; // cache lines
} memrd_t;



endpackage


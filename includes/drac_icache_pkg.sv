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
//-----------------------------------------

// data sram configuration
localparam int unsigned 
    ASSOCIATIVITY = 4           , // Number of ways.
    WAY_WIDTH     = 512         , // Line size
    WAY_DEPTH     = 64          , // cache depth
    NSUBLINE      = 4           , // Number of sublines
    TAG_WIDTH     = 20          , // 
    TAG_DEPTH     = WAY_DEPTH   ; //

`ifdef PITON_LAGARTO_TILE // 32 byte memory block        
    localparam int unsigned 
        BLOCK_SIZE = 32          , //  
        PADDR_SIZE = 40          , //
        TAG_OFF    = 1           , //
        VVEC_WIDTH = TAG_DEPTH*2 , //
        PFETCH_OFF = 'h40        ;
`else  // LAGARTO-LOWRISC 64 byte memory block           
    localparam int unsigned 
        BLOCK_SIZE = 64         , 
        PADDR_SIZE = 26         , //
        TAG_OFF    = 0          , //
        VVEC_WIDTH = TAG_DEPTH  , //
        PFETCH_OFF = 'h1       ;
`endif // ifdef PITON_LAGARTO_TILE

// general configuration
localparam int unsigned 
    FETCH_WIDHT = 128 , //   
    VADDR_SIZE  = 40  , //
    PPN_WIDTH   = 20  ; //

// cache index
localparam int unsigned 
    ASSOCIATIVITY_IDX = $clog2(ASSOCIATIVITY) , // 
    FSTATUS_SIZE_IDX  = $clog2(FSTATUS_SIZE)  , // 
    TAG_IDX_WIDTH     = $clog2(TAG_DEPTH)     , //  
    TAG_INDEX         = $clog2(WAY_DEPTH)     , //  
    NCHUNKS_IDX       = $clog2(NCHUNKS)       , //  
    SUBLINE_IDX       = $clog2(NSUBLINE)      , // 
    BLOCK_OFFSET      = $clog2(BLOCK_SIZE)    , // 
    SLINE_OFFSET      = $clog2(SUBLINE_SIZE)  , // 
    WAY_IDX_WIDTH     = $clog2(WAY_DEPTH)     ; // 
localparam int unsigned 
    SUBLINE_WIDTH = WAY_WIDTH/NSUBLINE         , //
    SUBLINE_SIZE  = SUBLINE_WIDTH/8            , //
    INDEX_WIDTH   = WAY_IDX_WIDTH+SUBLINE_IDX+SLINE_OFFSET , //
    VPN_WIDTH     = VADDR_SIZE-INDEX_WIDTH     , //
    DATA_INDEX    = WAY_IDX_WIDTH+SUBLINE_IDX  ; //

// prefetch configuration
localparam int unsigned 
    FSTATUS_SIZE  = 2   , // request to L2 in-fly supported
    NCHUNKS       = 4   , // data block splitted
    NCHUNKS_WIDTH = 128 , // 
    N_TMP_DBLOCK  = 2   ; // num of mem blocks saved by prefech


localparam int unsigned N_TMP_REG = N_TMP_DBLOCK * NCHUNKS ; 

//-----------------------------------------
//      DATA-TYPE DECLARATIONS
//-----------------------------------------

typedef logic [INDEX_WIDTH-1:0]       idx_t         ; //
typedef logic [VPN_WIDTH-1:0]         vpn_t         ; //
typedef logic [PPN_WIDTH-1:0]         ppn_t         ; 
typedef logic [TAG_WIDTH-1:0]         tag_t         ;
typedef logic [DATA_INDEX-1:0]        datidx_t      ; //
typedef logic [TAG_IDX_WIDTH-1:0]     tagidx_t      ;
typedef logic [ASSOCIATIVITY_IDX-1:0] wayidx_t      ;
typedef logic [ASSOCIATIVITY-1:0]     nway_t        ;
typedef logic [WAY_WIDTH-1:0]         cline_t       ;
typedef logic [PADDR_SIZE-1:0]        paddr_t       ;
typedef logic [FSTATUS_SIZE-1:0]      nfstatus_t    ;
typedef logic [FSTATUS_SIZE_IDX-1:0]  idxfstatus_t  ;
typedef logic [NCHUNKS-1:0]           nchunk_t      ;
typedef logic [N_TMP_REG-1:0]         ndblock_t     ;
typedef logic [NCHUNKS_IDX-1:0]       cnt_chunk_t   ;
typedef logic [VVEC_WIDTH-1:0]        vvec_t        ;

// read ports
typedef logic [ASSOCIATIVITY-1:0][TAG_WIDTH-1:0]   rdtagport_t   ;
typedef logic [ASSOCIATIVITY-1:0][FETCH_WIDHT-1:0] rdclineport_t ;

// tmp register used by the prefetch to save prefeched mem blocks
typedef logic [N_TMP_REG-1:0][WAY_WIDTH-1:0] datablock_t ;

//-----------------------------------------
//      CONTROL
//-----------------------------------------

`ifdef PITON_LAGARTO_TILE         
typedef enum logic[2:0] {
    IDLE, 
    DMISS_REQ, 
    DMISS, 
    TLB_MISS, 
    FILL, 
    KILL,
    REPLAY_TLB,
    KILL_TLB
} ictrl_state_t ;
`else             
typedef enum logic[2:0] {
    IDLE, 
    DMISS, 
    TLB_MISS, 
    FILL, 
    KILL,
    REPLAY_TLB,
    KILL_TLB
} ictrl_state_t ;
`endif // PITON_LAGARTO_TILE         


//-----------------------------------------
//      STRUCTS
//-----------------------------------------

typedef struct packed {
    logic valid ; // valid request
    logic kill  ; // kill a request in-fly
    idx_t idx   ; //
    vpn_t vpn   ; // 
} dreq_t; // data req port

typedef struct packed {
    logic                    ready;  // icache is ready
    logic                    valid;  // signals a valid read
    logic [FETCH_WIDHT-1 :0] data ;  // 2+ cycle out: tag
    logic   [VADDR_SIZE-1:0] vaddr;  // virtual address out
    logic                    xcpt ;  // we've encountered an exception
} drsp_t; // data response port

typedef struct packed {    
    logic   miss ;
    logic   ptw_v;  // ptw response valid
    ppn_t   ppn  ;  // physical address in
    logic   xcpt ;  // exception occurred during fetch
} trsp_t;
                
typedef struct packed {
    logic   valid;       // address translation request
    vpn_t   vpn  ;  
} treq_t;


// ifill ports  
typedef struct packed {
    logic                            valid  ; //- valid invalidation and
                                              //  invalidate only affected way
    logic                            all    ; //- invalidate all ways
    logic [INDEX_WIDTH-1:0]   idx    ; //- index to invalidate
    logic [$clog2(ASSOCIATIVITY)-1:0] way    ; //- way to invalidate
} inval_t;
  
typedef struct packed {
    logic           valid   ; // Valid response
    cline_t         data    ; // Full cache line
    logic   [1:0]   beat    ; // chunk id. 1 block = 4 chunks
    logic           id      ; // response id
    logic           req_ack ; //
} frsp_t;
                                                                          
typedef struct packed {
    logic   valid    ;  // valid request
    paddr_t paddr    ;  // physical address
    logic   id       ;  // request id
    logic   prefetch ;  // is a prefetch request
} freq_t;

typedef struct packed {
    logic   valid       ;  // valid prefetch request
    paddr_t paddr       ;  // physical address
`ifdef PITON_LAGARTO_TILE         
    logic   valid_grant ; 
`endif // PITON_LAGARTO_TILE         
} preq_t;

// internal 
typedef struct packed {
    logic valid         ;
    logic tlbmiss       ;
    logic xcpt          ;
    logic dmiss         ;
    logic flush_kill    ;
    logic kill          ;
    logic flush         ;
} ctrls3_t;

typedef struct packed {
    logic   grnt;
    logic   next_beat_ena;
    cline_t data ;
    logic   unp_req;
    logic   beat_byps;
} bypass_t;

// register status for request to L2 in-fly
typedef struct packed {
    paddr_t paddr    ;  // physical address
    logic   valid    ;  // 1 is valid yet, 0 should be ignored.
    logic   id       ;  // request id
    logic   prefetch ;  // is a prefetch req
    logic   infly    ;  // is a infly request. Disable when the response is complete.
} freq_status_t;

endpackage
//`define L15_CACHE_INDEX_MASK `L15_CACHE_INDEX_WIDTH-1:0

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

//import drac_pkg::*;

//-----------------------------------------
//           USER CONFIGURATION
//       This seccion can be modified
//-----------------------------------------

// Cache size in kBytes.
localparam int unsigned CACHE_SIZE_KB  = 16 ;  
// Cache associativity
localparam int unsigned ASSOCIATIVITY  = 4  ;  
// Fetch stage request size in bytes
localparam int unsigned FETCH_REQ_SIZE = 16 ;  


//-----------------------------------------
//      PARAMETERS
//-----------------------------------------

`ifdef PITON_LAGARTO_TILE // 32 byte memory block        
    localparam int unsigned 
        BLOCK_SIZE = 32          , //  
        PADDR_SIZE = 40          , //
        TAG_OFF    = 1           , // TODO especificar/comentar su funcionamiento
        PFETCH_OFF = 'h20        ;
`else  // LAGARTO-LOWRISC 64 byte memory block           
    localparam int unsigned 
        BLOCK_SIZE = 64         , 
        PADDR_SIZE = 26         , //
        TAG_OFF    = 0          , //
        PFETCH_OFF = 'h1        ;
`endif // ifdef PITON_LAGARTO_TILE

// data sram configuration
localparam int unsigned
    WAY_SIZE   = (CACHE_SIZE_KB*1024)/ASSOCIATIVITY , //
    WAY_WIDTH  = BLOCK_SIZE*8                       , // Line size
    WAY_DEPTH  = WAY_SIZE/BLOCK_SIZE                , // cache depth
    TAG_WIDTH  = 20                                 , // 
    TAG_DEPTH  = WAY_DEPTH                          ; //

// general configuration
localparam int unsigned
    FETCH_WIDHT  = FETCH_REQ_SIZE*8 , // ToDo correct typo
    SUBLINE_SIZE = 128              ; //

// cache index
localparam int unsigned 
    ASSOCIATIVITY_IDX = $clog2( ASSOCIATIVITY   ) , // 
    FSTATUS_SIZE_IDX  = $clog2( FSTATUS_SIZE    ) , // 
    TAG_IDX_WIDTH     = $clog2( TAG_DEPTH       ) , //  
    TAG_INDEX         = $clog2( WAY_DEPTH       ) , //  
    NCHUNKS_IDX       = $clog2( NCHUNKS         ) , //  
    BLOCK_OFFSET      = $clog2( BLOCK_SIZE      ) , //
    SLINE_OFFSET      = $clog2( SUBLINE_SIZE    ) , //  
    INDEX_WIDTH       = $clog2( WAY_DEPTH       ) , // 
    N_TMP_DBLOCK_IDX  = $clog2( N_TMP_DBLOCK    ) ,
    INDEX_END         = INDEX_WIDTH + BLOCK_OFFSET; // TODO Maybe add INDEX_START so its clearer the meaning of INDEX_END
    
// Sv39 configuration
localparam int unsigned 
    PAGE_OFFSET = 12  , //
    VPN_WIDTH   = 28  , //
    VADDR_SIZE  = 40  , //
    PPN_WIDTH   = 20  ; //

// prefetch configuration
localparam int unsigned 
    FSTATUS_SIZE  = 2   , // request to L2 in-fly supported
    NCHUNKS       = 4   , // data block splitted
    NCHUNKS_WIDTH = 128 , // 
    N_TMP_DBLOCK  = 2   ; // num of mem blocks saved by prefech

//-----------------------------------------
//      DATA-TYPE DECLARATIONS
//-----------------------------------------

typedef logic [PADDR_SIZE-1:0]        paddr_t       ;
typedef logic [VADDR_SIZE-1:0]        vaddr_t       ;
typedef logic [INDEX_WIDTH-1:0]       idx_t         ; //
typedef logic [VPN_WIDTH-1:0]         vpn_t         ; //
typedef logic [PPN_WIDTH-1:0]         ppn_t         ; 
typedef logic [TAG_WIDTH-1:0]         tag_t         ;
typedef logic [TAG_IDX_WIDTH-1:0]     tagidx_t      ;
typedef logic [ASSOCIATIVITY_IDX-1:0] wayidx_t      ;
typedef logic [ASSOCIATIVITY-1:0]     nway_t        ;
typedef logic [WAY_WIDTH-1:0]         cline_t       ;
typedef logic [FSTATUS_SIZE-1:0]      nfstatus_t    ;
typedef logic [FSTATUS_SIZE_IDX-1:0]  idxfstatus_t  ;
typedef logic [NCHUNKS-1:0]           nchunk_t      ;
typedef logic [N_TMP_DBLOCK-1:0]      ndblock_t     ;
typedef logic [N_TMP_DBLOCK_IDX-1:0]  idxdblock_t   ;
typedef logic [NCHUNKS_IDX-1:0]       cnt_chunk_t   ;
typedef logic [TAG_DEPTH-1:0]         vvec_t        ;
typedef logic [FETCH_WIDHT-1:0]       fetch_t       ;

// read ports
typedef logic [ASSOCIATIVITY-1:0][TAG_WIDTH-1:0] rdtagport_t   ;
typedef logic [ASSOCIATIVITY-1:0][WAY_WIDTH-1:0] rdclineport_t ;

// tmp register used by the prefetch to save prefeched mem blocks
typedef logic [N_TMP_DBLOCK-1:0][WAY_WIDTH-1:0] datablock_t ;

//-----------------------------------------
//      CONTROL
//-----------------------------------------

`ifdef PITON_LAGARTO_TILE         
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
} ictrl_state_t ;
`else             
typedef enum logic[2:0] {
    IDLE, 
    DMISS, 
    TLB_MISS, 
    FILL, 
    KILL,
    REPLAY_TLB,
    KILL_TLB,
    WAIT_FSTATUS
} ictrl_state_t ;
`endif // PITON_LAGARTO_TILE         

typedef struct packed {
    logic        valid  ; //- valid invalidation and
    logic [11:0] paddr  ; //- index to invalidate
} inv_t;

//-----------------------------------------
//      STRUCTS
//-----------------------------------------

typedef struct packed {
    logic    valid ; // valid request
    logic    kill  ; // in-fly request will be cancel
    logic    flush ; // all cache lines will be invalidate
    vaddr_t  vaddr ; // virtual address
} dreq_t; // data req port

typedef struct packed {
    logic                    ready;  // icache is ready
    logic                    valid;  // signals a valid read
    fetch_t                  data ;  // 2+ cycle out: tag
    vaddr_t                  vaddr;  // virtual address out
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
    logic           noc_ack ; //
    inv_t           inv     ;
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
    logic ready      ; // the cache is ready
    logic wr         ; // cache write enable
    logic freq_gnt   ; // dmiss request has been granted
    logic pfreq_gnt  ; // prefetch request has been granted
    logic bypass_gnt ; // data baypass has been granted
    logic replay_alloc_verify_valid;
`ifdef PITON_LAGARTO_TILE         
    logic fill_ack   ; // dmiss request has been sent to L2
`endif // PITON_LAGARTO_TILE         
} ctrl_t;

typedef struct packed {
    logic   grnt;
    logic   next_beat_ena;
    cline_t data ;
    logic   unp_req;
    logic   beat_byps;
} bypass_t;

// register status for request to L2 in-fly
typedef struct packed {
    //bit extra hit is unused
    //logic   hit      ; // Cuando un MISS esta esperando la direccion // Traducir
    paddr_t paddr    ;  // physical address
    logic   id       ;  // request id
    logic   infly    ;  // is a infly request. Disable when the response is complete.
} freq_status_t;

endpackage
//`define L15_CACHE_INDEX_MASK `L15_CACHE_INDEX_WIDTH-1:0

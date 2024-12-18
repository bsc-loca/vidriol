package instance_icache_pkg;

  import drac_icache_pkg::*;

  //-----------------------------------------
  //           USER CONFIGURATION
  //       This seccion can be modified
  //-----------------------------------------
  
  localparam int unsigned CACHE_SIZE_KB   = 64 ;
  // Cache associativity
  localparam int unsigned ASSOCIATIVITY   = 8  ;  
  // Fetch stage request size in bytes
  localparam int unsigned FETCH_REQ_SIZE  = 16 ;  


  //-----------------------------------------
  //      PARAMETERS
  //---------------------------------------   
  localparam int unsigned  BLOCK_SIZE = 64     ; //
  localparam int unsigned  PADDR_SIZE = 32     ; //
  localparam int unsigned  TAG_OFF    = 1      ; //
  localparam int unsigned  PFETCH_OFF = 'h40   ;

  // data sram configurati    
  localparam int unsigned  WAY_SIZE   = (CACHE_SIZE_KB*1024)/ASSOCIATIVITY ; //
  localparam int unsigned  WAY_WIDTH  = BLOCK_SIZE*8                       ; // Line size
  localparam int unsigned  WAY_DEPTH  = WAY_SIZE/BLOCK_SIZE                ; // cache depth
  localparam int unsigned  TAG_WIDTH  = 20                                 ; // 
  localparam int unsigned  TAG_DEPTH  = WAY_DEPTH                          ;   

  // general configuration    
  localparam int unsigned  FETCH_WIDTH      = FETCH_REQ_SIZE*8          ; //
  localparam int unsigned  NUM_FETCH        = BLOCK_SIZE/FETCH_REQ_SIZE ;
  localparam int unsigned  NUM_FETCH_IDX    = $clog2(NUM_FETCH)         ;
  localparam int unsigned  SUBLINE_SIZE     = 128                       ;  // ToDo check if it might become parametric

  // prefetch configuration
  localparam int unsigned  FSTATUS_SIZE  = 64  ; // request to L2 in-fly supported
  localparam int unsigned  DEGREE        = 8   ;
  localparam int unsigned  NCHUNKS       = 4   ; // data block splitted
  localparam int unsigned  NCHUNKS_WIDTH = 128 ;

  // prefetch buffer configuration
  localparam int unsigned  PB_ASSOCIATIVITY    = 2;
  localparam int unsigned  N_TMP_DBLOCK        = 64  ; // num of mem blocks saved by prefech
  localparam int unsigned  N_PB_DBLOCK         = N_TMP_DBLOCK;

  // Sv39 configuratio    
  localparam int unsigned  PAGE_OFFSET = 12  ; //
  localparam int unsigned  VPN_WIDTH   = 28  ; //
  localparam int unsigned  VADDR_SIZE  = 39  ; //
  localparam int unsigned  PPN_WIDTH   = 20  ;//

  // cache index
  localparam int unsigned  ASSOCIATIVITY_IDX = $clog2( ASSOCIATIVITY   ) ; // 
  localparam int unsigned  FSTATUS_SIZE_IDX  = $clog2( FSTATUS_SIZE    ) ; // 
  localparam int unsigned  TAG_IDX_WIDTH     = $clog2( TAG_DEPTH       ) ; //  
  localparam int unsigned  TAG_INDEX         = $clog2( WAY_DEPTH       ) ; //  
  localparam int unsigned  NCHUNKS_IDX       = $clog2( NCHUNKS         ) ; //  
  localparam int unsigned  BLOCK_OFFSET      = $clog2( BLOCK_SIZE      ) ; //
  localparam int unsigned  SLINE_OFFSET      = $clog2( SUBLINE_SIZE    ) ; //  
  localparam int unsigned  INDEX_WIDTH       = $clog2( WAY_DEPTH       ) ; // 
  localparam int unsigned  N_TMP_DBLOCK_IDX  = $clog2( N_TMP_DBLOCK    ) ;
  localparam int unsigned  INDEX_END         = INDEX_WIDTH + BLOCK_OFFSET;

  parameter type          paddr_t         = logic [PADDR_SIZE-1:0];
  parameter type          vaddr_t         = logic [VADDR_SIZE-1:0];
  parameter type          idx_t           = logic [INDEX_WIDTH-1:0];
  parameter type          vpn_t           = logic [VPN_WIDTH-1:0];
  parameter type          ppn_t           = logic [PPN_WIDTH-1:0];
  parameter type          tag_t           = logic [TAG_WIDTH-1:0];
  parameter type          tagidx_t        = logic [TAG_IDX_WIDTH-1:0];
  parameter type          wayidx_t        = logic [ASSOCIATIVITY_IDX-1:0];
  parameter type          nway_t          = logic [ASSOCIATIVITY-1:0];
  parameter type          cline_t         = logic [WAY_WIDTH-1:0];
  parameter type          nfstatus_t      = logic [FSTATUS_SIZE-1:0];
  parameter type          idxfstatus_t    = logic [FSTATUS_SIZE_IDX-1:0];
  parameter type          nchunk_t        = logic [NCHUNKS-1:0];
  parameter type          ndblock_t       = logic [N_TMP_DBLOCK-1:0];
  parameter type          idxdblock_t     = logic [N_TMP_DBLOCK_IDX-1:0];
  parameter type          cnt_chunk_t     = logic [NCHUNKS_IDX-1:0];
  parameter type          vvec_t          = logic [TAG_DEPTH-1:0];
  parameter type          fetch_t         = logic [FETCH_WIDTH-1:0];

// read ports
  parameter type          rdtagport_t     = logic [ASSOCIATIVITY-1:0][TAG_WIDTH-1:0];
  parameter type          rdclineport_t   = logic [ASSOCIATIVITY-1:0][WAY_WIDTH-1:0];
// tmp register used by the prefetch to save prefeched mem blocks
  parameter type          datablock_t     = logic [N_TMP_DBLOCK-1:0][WAY_WIDTH-1:0];

//-----------------------------------------
//      Instantiation-dependent structures
//-----------------------------------------

typedef struct packed {
    logic        valid  ; //- valid invalidation and
    paddr_t     paddr   ; // full address to invalidate
} inv_t;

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
  
typedef struct packed {
    logic                   valid   ; // Valid response
    cline_t                 data    ; // Full cache line
    logic   [1:0]           beat    ; // chunk id. 1 block = 4 chunks
    logic[FSTATUS_SIZE_IDX-1:0] id      ; // response id
    logic                   noc_ack ; //
    inv_t                   inv     ;
} frsp_t;

typedef struct packed {
    logic   valid    ;  // valid request
    paddr_t paddr    ;  // physical address
    logic[FSTATUS_SIZE_IDX-1:0]   id       ;  // request id
    logic   prefetch ;  // is a prefetch request
} freq_t;

typedef struct packed {
    logic   valid       ;  // valid prefetch request
    paddr_t paddr       ;  // physical address
    logic   valid_grant ; 
} preq_t;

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

// register status for request to L2 in-fly
typedef struct packed {
    paddr_t paddr    ;  // physical address
    logic[FSTATUS_SIZE_IDX-1:0]   id       ;  // request id
    logic   in_flight    ;  // is a in_flight request. Disable when the response is complete.
} freq_status_t;

endpackage

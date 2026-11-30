/* -----------------------------------------------------------------------------
 * Copyright (c) 2024-2026 Barcelona Supercomputing Center (BSC)
 * SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
 *
 * Licensed under the Solderpad Hardware License v 2.1 (the "License"); you may
 * not use this file except in compliance with the License, or, at your option,
 * the Apache License version 2.0. You may obtain a copy of the License at
 * https://solderpad.org/licenses/SHL-2.1/
 *
 * Unless required by applicable law or agreed to in writing, any work
 * distributed under the License is distributed on an "AS IS" BASIS, WITHOUT
 * WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the
 * License for the specific language governing permissions and limitations
 * under the License.
 * -----------------------------------------------------------------------------
 * Project                  : Vidriol
 * File                     : sargantana_vidriol_pkg.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * Contributors             : Raul Gilabert, Nara Díaz
 * -----------------------------------------------------------------------------
 */

`define ICACHE_PKG_NAME sargantana_vidriol_pkg

package sargantana_vidriol_pkg;

  import drac_icache_pkg::*;
  import riscv_pkg::*;

  //-----------------------------------------
  //           USER CONFIGURATION
  //       This section can be modified
  //-----------------------------------------
  
  localparam int unsigned CACHE_SIZE_KB   = 16 ;
  // Cache associativity
  localparam int unsigned ASSOCIATIVITY   = 4  ;  
  // Fetch stage request size in bytes
  localparam int unsigned FETCH_REQ_SIZE  = 16 ;  
  
  // Prefetch configuration
    // Number of in-flight requests to L2 supported
  localparam int unsigned  FSTATUS_SIZE  = 16  ; 
    // Prefetch degree -> Number of blocks prefetched ahead of the block that triggered the prefetch
  localparam int unsigned  DEGREE        = 8   ;

    // prefetch buffer configuration
  localparam int unsigned  PB_ASSOCIATIVITY    = 2;
  localparam int unsigned  N_PB_DBLOCK         = 32  ; // num of mem blocks saved by prefech

  // Address configuration -> must match the core and the memory hierarchy
  localparam int unsigned  XLEN          = 64   ; // Core register width
  localparam int unsigned  PADDR_SIZE    = 42   ; // Physical address size (host PA, = core_tile PHY_ADDR_SIZE: ICACHE_PPN_SIZE 30 + 12)
  localparam int unsigned  VADDR_SIZE    = 40   ; // Virtual address size
  localparam int unsigned  PAGE_OFFSET   = 12   ; // Sv39 page offset (4KB pages)
  localparam int unsigned  BLOCK_SIZE    = 64   ; // Cache line size in bytes
  localparam int unsigned  TAG_OFF       = 1    ;
  localparam int unsigned  PFETCH_OFF    = 'h40 ; // Prefetch stride in bytes
  localparam int unsigned  CSR_PREFETCHER_BITS = 16 ; // Width of the prefetch degree CSR
  

  //-----------------------------------------
  //             CONFIGURATION
  //   This section should not be modified
  //-----------------------------------------

  // address configuration
  localparam int unsigned  VPN_WIDTH  = VADDR_SIZE - PAGE_OFFSET         ; //
  localparam int unsigned  PPN_WIDTH  = PADDR_SIZE - PAGE_OFFSET         ; //

  // data sram configuration   
  localparam int unsigned  WAY_SIZE   = (CACHE_SIZE_KB*1024)/ASSOCIATIVITY ; //
  localparam int unsigned  WAY_WIDTH  = BLOCK_SIZE*8                       ; // Line size
  localparam int unsigned  WAY_DEPTH  = WAY_SIZE/BLOCK_SIZE                ; // cache depth
  localparam int unsigned  TAG_WIDTH  = PPN_WIDTH                          ; // The tag is the PPN
  localparam int unsigned  TAG_DEPTH  = WAY_DEPTH                          ;   
  // general configuration    
  localparam int unsigned  FETCH_WIDTH     = FETCH_REQ_SIZE*8          ; //
  localparam int unsigned  NUM_FETCHES     = BLOCK_SIZE/FETCH_REQ_SIZE ;
  localparam int unsigned  NUM_FETCHES_IDX = $clog2(NUM_FETCHES)       ;
  localparam int unsigned  SUBLINE_SIZE    = 128                       ;  // ToDo check if it might become parametric

  localparam int unsigned  NCHUNKS       = 4   ; // data block splitted
  localparam int unsigned  NCHUNKS_WIDTH = 128 ;

  localparam int unsigned  N_TMP_DBLOCK        = N_PB_DBLOCK;

  // cache index
  localparam int unsigned  ASSOCIATIVITY_IDX = $clog2( ASSOCIATIVITY   ) ; // 
  localparam int unsigned  FSTATUS_SIZE_IDX  = $clog2( FSTATUS_SIZE    ) ; // 
  localparam int unsigned  TAG_IDX_WIDTH     = $clog2( TAG_DEPTH       ) ; //  
  localparam int unsigned  TAG_INDEX         = $clog2( WAY_DEPTH       ) ; //  
  localparam int unsigned  NCHUNKS_IDX       = $clog2( NCHUNKS         ) ; //  
  localparam int unsigned  BLOCK_OFFSET      = $clog2( BLOCK_SIZE      ) ; //
  localparam int unsigned  SLINE_OFFSET      = $clog2( SUBLINE_SIZE    ) ; //  
  localparam int unsigned  INDEX_WIDTH       = $clog2( WAY_DEPTH       ) ; // 
  localparam int unsigned  N_PB_DBLOCK_IDX   = $clog2( N_PB_DBLOCK     ) ;
  localparam int unsigned  N_TMP_DBLOCK_IDX  = N_PB_DBLOCK_IDX           ;
  localparam int unsigned  INDEX_END         = INDEX_WIDTH + BLOCK_OFFSET;

  parameter type          xaddr_t         = logic [riscv_pkg::XLEN-1:0]; // Temporal. Change it by XLEN
  parameter type          paddr_t         = logic [PADDR_SIZE-1:0];
  parameter type          vaddr_t         = logic [VADDR_SIZE-1:0];
  parameter type          idx_t           = logic [INDEX_WIDTH-1:0];
  parameter type          vpn_t           = logic [VPN_WIDTH-1:0];
  parameter type          ppn_t           = logic [PPN_WIDTH-1:0];
  typedef logic [43:0] guest_ppn_t; // Full RV64 PTE page number (44 bits) for trap reporting; independent of PADDR_SIZE (host PA).
  parameter type          tag_t           = logic [TAG_WIDTH-1:0];
  parameter type          tagidx_t        = logic [TAG_IDX_WIDTH-1:0];
  parameter type          wayidx_t        = logic [ASSOCIATIVITY_IDX-1:0];
  parameter type          nway_t          = logic [ASSOCIATIVITY-1:0];
  parameter type          cline_t         = logic [WAY_WIDTH-1:0];
  parameter type          nfstatus_t      = logic [FSTATUS_SIZE-1:0];
  parameter type          idxfstatus_t    = logic [FSTATUS_SIZE_IDX-1:0];
  parameter type          nchunk_t        = logic [NCHUNKS-1:0];
  parameter type          ndblock_t       = logic [N_PB_DBLOCK-1:0];
  parameter type          idxdblock_t     = logic [N_PB_DBLOCK_IDX-1:0];
  parameter type          cnt_chunk_t     = logic [NCHUNKS_IDX-1:0];
  parameter type          vvec_t          = logic [TAG_DEPTH-1:0];
  parameter type          fetch_t         = logic [FETCH_WIDTH-1:0];

// read ports
  parameter type          rdtagport_t     = logic [ASSOCIATIVITY-1:0][TAG_WIDTH-1:0];
  parameter type          rdclineport_t   = logic [ASSOCIATIVITY-1:0][WAY_WIDTH-1:0];
// tmp register used by the prefetch to save prefeched mem blocks
  parameter type          datablock_t     = logic [N_PB_DBLOCK-1:0][WAY_WIDTH-1:0];

typedef struct packed {
  logic cacheable;
} pma_t;

  parameter type          PMA_TYPE  = pma_t;//escher_ctrl_pkg::physical_memory_attributes_t;
  parameter type          XCPT_TYPE = riscv_pkg::exception_cause_t;//escher_riscv_pkg::exception_code_et;

//-----------------------------------------
//      Instantiation-dependent structures
//-----------------------------------------

typedef struct packed {
    logic        valid  ; //- valid invalidation and
    paddr_t      paddr  ; // full address to invalidate
} inv_t;

typedef struct packed {
    logic    valid ; // valid request
    logic    kill  ; // in-fly request will be cancel
    logic    flush ; // all cache lines will be invalidate
    xaddr_t  xaddr ; // virtual address
} dreq_t; // data req port

typedef struct packed {
    logic     ready            ;  // icache is ready
    logic     valid            ;  // signals a valid read
    fetch_t   data             ;  // 2+ cycle out: tag
    xaddr_t   xaddr            ;  // virtual address out
    logic     nc_resp          ;
    logic     xcpt_valid       ;  // exception occurred during fetch
    XCPT_TYPE xcpt_cause       ;
    guest_ppn_t guest_ppn      ;
    logic     guest_xcpt_valid ;  // exception occurred during fetch
    XCPT_TYPE guest_xcpt_cause ;
    PMA_TYPE  pma              ;
} drsp_t; // data response port

typedef struct packed {    
    logic     miss             ;
    logic     ptw_v            ;  // ptw response valid
    ppn_t     ppn              ;  // physical address in
    logic     xcpt_valid       ;  // exception occurred during fetch
    XCPT_TYPE xcpt_cause       ;
    guest_ppn_t guest_ppn      ;  // Hypervisor implementation
    logic     guest_xcpt_valid ;  // exception occurred during fetch
    XCPT_TYPE guest_xcpt_cause ;
    PMA_TYPE  pma              ;
} trsp_t;
                
typedef struct packed {
    logic    valid;       // address translation request
    xaddr_t  xaddr;  
} treq_t;
  
typedef struct packed {
    logic                   valid   ; // Valid response
    cline_t                 data    ; // Full cache line
    logic[FSTATUS_SIZE_IDX-1:0] id      ; // response id
    logic                   noc_ack ; //
    inv_t                   inv     ;
} frsp_t;

typedef struct packed {
    logic   valid    ;  // valid request
    paddr_t paddr    ;  // physical address
    logic[FSTATUS_SIZE_IDX-1:0]   id       ;  // request id
    logic   prefetch ;  // is a prefetch request
    logic   nc_req   ;
} freq_t;

typedef struct packed {
    logic   valid       ;  // valid prefetch request
    paddr_t paddr       ;  // physical address
    logic   valid_grant ; 
} preq_t;

// register status for request to L2 in-fly
typedef struct packed {
    paddr_t paddr    ;  // physical address
    logic[FSTATUS_SIZE_IDX-1:0]   id       ;  // request id
    logic   in_flight    ;  // is a in_flight request. Disable when the response is complete.
} freq_status_t;

endpackage

module icache_dos_replacement_snoopy
import instance_icache_pkg::*;
#(
  parameter int unsigned NUM_WAYS = instance_icache_pkg::ASSOCIATIVITY,
  parameter int unsigned NUM_IDXS = instance_icache_pkg::WAY_DEPTH,
  parameter type srams_val_t = logic [NUM_WAYS-1:0][NUM_IDXS-1:0],
  parameter type srams_t = logic [NUM_WAYS-1:0][NUM_IDXS-1:0][instance_icache_pkg::TAG_WIDTH-1:0]
)
(
  input  logic        clk_i,
  input  logic        rstn_i,
  output logic        replacement_valid_o,
  output logic [63:0] replacement_addr_o
);

`define DUT icache_dos_wrapper.dut
`define SRAM_VAL(way, idx) `DUT.tag_sram_.tag_way[way].vbit_vec[idx]
`define SRAM(way,idx) `DUT.tag_sram_.tag_way[way].tag_way_.memory[idx]

// Flattened SRAMs, from previous cycle
srams_val_t prev_srams_val;
srams_t prev_srams;

generate
for (genvar way = 0; way < NUM_WAYS; way++) begin : gen_srams_way
  for (genvar idx = 0; idx < NUM_IDXS; idx++) begin : gen_srams_idx
    always @ (posedge clk_i) prev_srams_val[way][idx] <= `SRAM_VAL(way,idx);
    always @ (posedge clk_i) prev_srams[way][idx] <= `SRAM(way,idx);
    // assign prev_srams[way][idx] = `SRAM(way,idx);
  end
end
endgenerate

wayidx_t replacement_way;
tagidx_t replacement_index;
tag_t replacement_tag;

function wayidx_t nway_to_wayidx(input nway_t nway);
  nway_to_wayidx = wayidx_t'($clog2(nway));
endfunction

always_comb begin
  replacement_way = nway_to_wayidx(`DUT.sram_way_to_replace);
  replacement_index = `DUT.tsram_index;
  replacement_tag = prev_srams[replacement_way][replacement_index];
end

always @ (posedge clk_i, negedge rstn_i) begin
  if (~rstn_i)
    replacement_valid_o <= 0;
  else begin
    replacement_valid_o <= 
      `DUT.tsram_write_enable &&
      `DUT.tsram_write_way_valid &&
      prev_srams_val[replacement_way][replacement_index] &&
      (`DUT.tsram_req_valid != 0);

    replacement_addr_o <= {replacement_tag, replacement_index, {BLOCK_OFFSET{1'b0}}};
  end
end

endmodule

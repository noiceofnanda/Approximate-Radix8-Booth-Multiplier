module image_memory #(
    parameter IMG_W    = 256,
    parameter IMG_H    = 256,
    parameter COE_FILE = "savitri_256.hex"   // ← renamed from HEX_FILE to match TB
)(
    input  wire        clk,
    input  wire        rd_en,
    input  wire [15:0] rd_addr,
    output wire [15:0] pixel_out,
    output reg         pixel_valid
);
    localparam DEPTH = IMG_W * IMG_H;
    reg [15:0] mem [0:DEPTH-1];
    reg [15:0] rd_addr_reg;

    initial begin
        $readmemh(COE_FILE, mem);   // ← use the correct parameter
        $display("[image_memory] Loaded %0d pixels from '%s'", DEPTH, COE_FILE);
        $display("[image_memory] First 5 pixels: %h %h %h %h %h",
                 mem[0], mem[1], mem[2], mem[3], mem[4]);
    end

    always @(posedge clk) begin
        if (rd_en) begin
            rd_addr_reg <= rd_addr;
            pixel_valid <= 1'b1;
        end else
            pixel_valid <= 1'b0;
    end

    assign pixel_out = mem[rd_addr];  // combinational read kept
endmodule
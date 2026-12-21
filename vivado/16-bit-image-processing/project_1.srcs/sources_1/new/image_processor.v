`timescale 1ns / 1ps
module image_processor #(
    parameter WE = 12,
    parameter WC = 12
)(
    input wire clk,
    input wire rst_n,
    input wire start,
    input wire [2:0] filter_sel,
    output reg mem_rd_en,
    output reg [15:0] mem_rd_addr,
    input wire [15:0] mem_rd_data,
    input wire mem_rd_valid,
    output wire [7:0] pixel_out,
    output wire pixel_out_valid,
    input wire pixel_out_ready,
    output wire done,
    output wire [31:0] cycle_count
);
    localparam W = 256;
    localparam H = 256;
    // ── Kernel (8.8 fixed-point) ──────────────────────────────────────────
    reg signed [15:0] k [0:8];
    reg [3:0] shift_extra;
    reg [3:0] shift_extra;
    wire [4:0] shift_total = 5'd18;
    always @(*) begin
        case (filter_sel)
            3'b000: begin // Gaussian
                k[0]=16'sh0100; k[1]=16'sh0200; k[2]=16'sh0100;
                k[3]=16'sh0200; k[4]=16'sh0400; k[5]=16'sh0200;
                k[6]=16'sh0100; k[7]=16'sh0200; k[8]=16'sh0100;
                shift_extra = 4'd0;
            end
            3'b001: begin // Sobel X
                k[0]=-16'sh0100; k[1]=16'sh0000; k[2]=16'sh0100;
                k[3]=-16'sh0200; k[4]=16'sh0000; k[5]=16'sh0200;
                k[6]=-16'sh0100; k[7]=16'sh0000; k[8]=16'sh0100;
                shift_extra = 4'd0;
            end
            3'b010: begin // Sobel Y
                k[0]=-16'sh0100; k[1]=-16'sh0200; k[2]=-16'sh0100;
                k[3]=16'sh0000; k[4]=16'sh0000; k[5]=16'sh0000;
                k[6]=16'sh0100; k[7]=16'sh0200; k[8]=16'sh0100;
                shift_extra = 4'd0;
            end
            3'b011: begin // Laplacian
                k[0]=16'sh0000; k[1]=-16'sh0100; k[2]=16'sh0000;
                k[3]=-16'sh0100; k[4]=16'sh0400; k[5]=-16'sh0100;
                k[6]=16'sh0000; k[7]=-16'sh0100; k[8]=16'sh0000;
                shift_extra = 4'd0;
            end
             3'b100: begin // Unsharp Mask (α≈0.5) in Q14 - sum = 16384
                 k[0]= -16'sd512;  k[1]=-16'sd1024; k[2]= -16'sd512;
                 k[3]=-16'sd1024;  k[4]= 16'sd22528; k[5]=-16'sd1024;
                 k[6]= -16'sd512;  k[7]=-16'sd1024; k[8]= -16'sd512;
                 shift_extra = 4'd0;
            end
            3'b101: begin // Box blur
                k[0]=16'sh0100; k[1]=16'sh0100; k[2]=16'sh0100;
                k[3]=16'sh0100; k[4]=16'sh0100; k[5]=16'sh0100;
                k[6]=16'sh0100; k[7]=16'sh0100; k[8]=16'sh0100;
                shift_extra = 4'd0;
            end
            3'b110: begin // Identity
                k[0]=16'sh0000; k[1]=16'sh0000; k[2]=16'sh0000;
                k[3]=16'sh0000; k[4]=16'sh0100; k[5]=16'sh0000;
                k[6]=16'sh0000; k[7]=16'sh0000; k[8]=16'sh0000;
                shift_extra = 4'd0;
            end
            default: begin // Emboss
                k[0]=-16'sh0200; k[1]=-16'sh0100; k[2]=16'sh0000;
                k[3]=-16'sh0100; k[4]=16'sh0100; k[5]=16'sh0100;
                k[6]=16'sh0000; k[7]=16'sh0100; k[8]=16'sh0200;
                shift_extra = 4'd0;
            end
        endcase
    end

    // ── Line buffers: 3 rows × 256 cols × 16-bit ─────────────────────────
    reg [15:0] lbuf [0:2][0:W-1];
    // FIX 2: correct circular wr_row counter (0→1→2→0)
    reg [1:0] wr_row;
    reg [7:0] wr_col;
    // FIX 3: snapshot row pointers BEFORE wr_row can change this cycle.
    // We register them one cycle ahead so PRIME/RUN always see stable values.
    // Computed combinationally from the CURRENT wr_row (before any update):
    wire [1:0] row_bot_w = wr_row;
    wire [1:0] row_mid_w = (wr_row == 2'd0) ? 2'd2 :
                           (wr_row == 2'd1) ? 2'd0 : 2'd1;
    wire [1:0] row_top_w = (wr_row == 2'd0) ? 2'd1 :
                           (wr_row == 2'd1) ? 2'd2 : 2'd0;
    // Registered snapshot - safe to use one cycle after wr_row settles
    reg [1:0] row_bot, row_mid, row_top;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            row_bot <= 2'd0; row_mid <= 2'd2; row_top <= 2'd1;
        end else begin
            row_bot <= row_bot_w;
            row_mid <= row_mid_w;
            row_top <= row_top_w;
        end
    end
    // ── 3×3 window ───────────────────────────────────────────────────────
    reg [15:0] win [0:8];
    // ── 9-multiplier combinational array ─────────────────────────────────
    wire signed [31:0] prod [0:8];
    genvar gi;
    generate
        for (gi = 0; gi < 9; gi = gi + 1) begin : mult_array
            top #(.WE(WE), .WC(WC)) u_mult (
                .A($signed(win[gi])),
                .B(k[gi]),
                .P(prod[gi])
            );
        end
    endgenerate
    // ── Pipeline stage 1: add all 9 products ─────────────────────────────────
    reg signed [31:0] sum_reg;
    reg [4:0] shift_extra;   // dynamic shift per filter (0 for unsharp mask)

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sum_reg      <= 32'sd0;
            shift_extra <= 5'd0;
        end else begin
            // Sum of the 9 multipliers (unsharp mask or other kernels)
            sum_reg <= (prod[0] + prod[1] + prod[2]) +
                       (prod[3] + prod[4] + prod[5]) +
                       (prod[6] + prod[7] + prod[8]);

            // Correct shift amount depending on kernel scaling
            case (filter_sel)
                3'b100:  shift_extra <= 5'd0;     // Unsharp Mask (kernel sum = 16384 == 1.0 in Q14) → NO extra shift
                3'b000:  shift_extra <= 5'd8;     // Gaussian (adjust if needed)
                3'b101:  shift_extra <= 5'd3;     // Box blur
                default: shift_extra<= 5'd0;     // Sobel, Laplacian, Emboss, Identity
            endcase
        end
    end

    // ── Pipeline stage 2: shift + clip to 8-bit unsigned ─────────────────────
    wire signed [31:0] shifted = sum_reg >>> shift_extra;   // arithmetic shift

    reg [7:0] clip_reg;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) 
            clip_reg <= 8'd0;
        else begin
            if (shifted < 32'sd0)
                clip_reg <= 8'd0;                    // clip negative → black
            else if (shifted > 32'sd255)
                clip_reg <= 8'd255;                  // clip too bright → white
            else
                clip_reg <= shifted[7:0];            // take lower 8 bits
        end
    end
    // ── Valid shift register (2 pipeline stages) ──────────────────────────
    reg [1:0] vld;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) vld[1] <= 1'b0;
        else vld[1] <= vld[0];
    end
    // ── State machine ─────────────────────────────────────────────────────
    localparam ST_IDLE = 3'd0;
    localparam ST_PRELOAD = 3'd1;
    localparam ST_PRIME = 3'd2;
    localparam ST_RUN = 3'd3;
    localparam ST_LOAD_ROW = 3'd4;
    localparam ST_DONE = 3'd5;
    reg [2:0] state;
    reg [15:0] rd_next;
    reg [7:0] col;
    reg [7:0] out_row;
    reg [1:0] prime_cnt;
    reg [7:0] load_col;
    reg [31:0] cyc_cnt;
    integer ii, jj;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= ST_IDLE;
            mem_rd_en <= 1'b0;
            mem_rd_addr <= 16'd0;
            rd_next <= 16'd0;
            wr_row <= 2'd0;
            wr_col <= 8'd0;
            col <= 8'd0;
            out_row <= 8'd1;
            prime_cnt <= 2'd0;
            load_col <= 8'd0;
            cyc_cnt <= 32'd0;
            vld[0] <= 1'b0;
            for (ii = 0; ii < 3; ii = ii+1)
                for (jj = 0; jj < W; jj = jj+1)
                    lbuf[ii][jj] <= 16'd0;
            for (ii = 0; ii < 9; ii = ii+1)
                win[ii] <= 16'd0;
        end else begin
            cyc_cnt <= cyc_cnt + 1;
            mem_rd_en <= 1'b0;
            vld[0] <= 1'b0;
            // ── Write incoming data into current line-buffer row ──────────
            // FIX 2: corrected circular increment (0→1→2→0)
            if (mem_rd_valid) begin
                lbuf[wr_row][wr_col] <= mem_rd_data;
                if (wr_col == 8'd255) begin
                    wr_col <= 8'd0;
                    wr_row <= (wr_row == 2'd2) ? 2'd0 :
                              (wr_row == 2'd1) ? 2'd2 : // BUG WAS HERE
                                                 2'd1;
                end else
                    wr_col <= wr_col + 8'd1;
            end
            case (state)
                ST_IDLE: begin
                    if (start) begin
                        state <= ST_PRELOAD;
                        rd_next <= 16'd0;
                        wr_row <= 2'd0;
                        wr_col <= 8'd0;
                        out_row <= 8'd1;
                        cyc_cnt <= 32'd0;
                        for (ii = 0; ii < 9; ii = ii+1) win[ii] <= 16'd0;
                    end
                end
                // FIX 4: stream 768 reads then wait until wr_row wraps
                // back to 0 AND wr_col == 0 so the last pixel has truly
                // landed before we move to PRIME.
                ST_PRELOAD: begin
                    if (rd_next < 16'd768) begin
                        mem_rd_en <= 1'b1;
                        mem_rd_addr <= rd_next;
                        rd_next <= rd_next + 16'd1;
                    end
                    // All 768 reads issued and all data has landed:
                    // wr_row wrapped to 0, wr_col back to 0
                    if (rd_next == 16'd768 && wr_row == 2'd0 && wr_col == 8'd0) begin
                        state <= ST_PRIME;
                        prime_cnt <= 2'd0;
                        col <= 8'd0;
                    end
                end
                // FIX 6: read lbuf directly (no genvar col_bundle array)
                // using the registered row_top/mid/bot snapshot
                ST_PRIME: begin
                    win[0] <= win[1]; win[1] <= win[2];
                    win[3] <= win[4]; win[4] <= win[5];
                    win[6] <= win[7]; win[7] <= win[8];
                    win[2] <= lbuf[row_top][col];
                    win[5] <= lbuf[row_mid][col];
                    win[8] <= lbuf[row_bot][col];
                    col <= col + 8'd1;
                    prime_cnt <= prime_cnt + 2'd1;
                    if (prime_cnt == 2'd1)
                        state <= ST_RUN;
                end
                ST_RUN: begin
                    win[0] <= win[1]; win[1] <= win[2];
                    win[3] <= win[4]; win[4] <= win[5];
                    win[6] <= win[7]; win[7] <= win[8];
                    win[2] <= lbuf[row_top][col];
                    win[5] <= lbuf[row_mid][col];
                    win[8] <= lbuf[row_bot][col];
                    if (col >= 8'd2 && col <= 8'd255)
                        vld[0] <= 1'b1;
                    if (col == 8'd255) begin
                        col <= 8'd0;
                        if (out_row == 8'd254)
                            state <= ST_DONE;
                        else begin
                            state <= ST_LOAD_ROW;
                            load_col <= 8'd0;
                            // Issue first read of the new row immediately
                            mem_rd_en <= 1'b1;
                            mem_rd_addr <= rd_next;
                            rd_next <= rd_next + 16'd1;
                        end
                    end else
                        col <= col + 8'd1;
                end
                // FIX 5: issue the 256th (last) read BEFORE exiting the state
                ST_LOAD_ROW: begin
                    if (load_col < 8'd255) begin
                        mem_rd_en <= 1'b1;
                        mem_rd_addr <= rd_next;
                        rd_next <= rd_next + 16'd1;
                        load_col <= load_col + 8'd1;
                    end else begin
                        // Issue final (256th) pixel read, then wait for it to land
                        mem_rd_en <= 1'b1;
                        mem_rd_addr <= rd_next;
                        rd_next <= rd_next + 16'd1;
                        // Give one extra cycle for last data to settle,
                        // then re-prime for the new row
                        out_row <= out_row + 8'd1;
                        state <= ST_PRIME;
                        prime_cnt <= 2'd0;
                        col <= 8'd0;
                    end
                end
                ST_DONE: state <= ST_IDLE;
                default: state <= ST_IDLE;
            endcase
        end
    end
    assign pixel_out = clip_reg;
    assign pixel_out_valid = vld[1];
    assign done = (state == ST_DONE);
    assign cycle_count = cyc_cnt;
endmodule
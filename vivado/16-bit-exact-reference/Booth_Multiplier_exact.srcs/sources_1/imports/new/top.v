`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 19.04.2026 17:18:03
// Design Name: 
// Module Name: top
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////
module top #(
    parameter integer WE = 0,
    parameter integer WC = 0
)(
    input  wire signed [7:0]   A,
    input  wire signed [7:0]   B,
    output wire signed [15:0] P
);
    localparam integer G      = 3;
    localparam integer OUT    = 16;
    localparam integer PP_W   = 10;
    localparam integer BEXT_W = 3 * G + 1;
    // ── B extension ──────────────────────────────────────────────────────────
    wire [BEXT_W-1:0] B_ext;
    genvar k;
    generate
        assign B_ext[0] = 1'b0;
        for (k = 1; k <= 8; k = k + 1) begin : bext_d
            assign B_ext[k] = B[k-1];
        end
        for (k = 9; k < BEXT_W; k = k + 1) begin : bext_s
            assign B_ext[k] = B[7];
        end
    endgenerate
    // ── PP generation ─────────────────────────────────────────────────────────
    //   For group gi:
    //     n_approx = max(0, WE - 3*gi)  for gi in [0 .. G-3]
    //     n_approx = 0                  for gi in [G-2, G-1]  (always exact)
    // ─────────────────────────────────────────────────────────────────────────
    wire signed [OUT-1:0] pp [0:G-1];
    generate
        genvar gi;
        for (gi = 0; gi < G; gi = gi + 1) begin : pp_gen
            wire [3:0] wi = B_ext[3*gi+3 : 3*gi];
            wire signed [PP_W-1:0] pp_raw;
          //  localparam integer RAW_NA = WE - 3*gi;
         //   localparam integer NA = (gi > G-3) ? 0 : (RAW_NA <= 0) ? 0 : (RAW_NA >= PP_W)? PP_W : RAW_NA;
            localparam integer NA = 3;
            if (NA > 0) begin : gen_hybrid
                approx_encoder u (.A(A), .w(wi), .pp(pp_raw));
            end else begin : gen_exact
                exact_encoder u (.A(A), .w(wi), .pp(pp_raw));
            end
            assign pp[gi] = {{(OUT-PP_W){pp_raw[PP_W-1]}}, pp_raw} <<< (3*gi);
        end
    endgenerate
    // ── PPA ───────────────────────────────────────────────────────────────────
    // Introduce a new wire to hold the result of the original multiplication logic
    wire signed [15:0] P_calculated_approx; 
    generate
            // Stage 1 (only): x1=pp0, x2=pp1, x3=pp2
            wire [OUT-1:0] s1, c1;
            genvar col;
            for (col = 0; col < OUT; col = col + 1) begin : st1
                if (col < WC) begin : ap
                    approx_comp_32 u (.x1(pp[0][col]), .x2(pp[1][col]), .x3(pp[2][col]),
                                 .Sum(s1[col]),   .Carry(c1[col]));
                end else begin : ex
                    exact_comp_32  u (.x1(pp[0][col]), .x2(pp[1][col]), .x3(pp[2][col]),
                                 .Sum(s1[col]),   .Carry(c1[col]));
                end
            end
            assign P_calculated_approx = $signed(s1) + $signed({c1[OUT-2:0], 1'b0});
    endgenerate

    // ── Logic to force output to 0 if A or B is 0 ──────────────────────────
    // If input A is 0 or input B is 0, set the output P to 0.
    // Otherwise, use the result from the approximate multiplication.
    assign P = (A == 8'sd0 || B == 8'sd0) ? 16'sd0 : P_calculated_approx;
    // ─────────────────────────────────────────────────────────────────────────

endmodule
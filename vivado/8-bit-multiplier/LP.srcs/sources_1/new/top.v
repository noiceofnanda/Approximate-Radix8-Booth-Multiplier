`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Approximate Radix-8 Booth Multiplier - all bugs fixed
//
// BUG 1 FIXED - Double-counted carry:
//   Old code ripple-chained carry inside generate AND added carry<<1 at the end.
//   Fix: pure CSA - FA outputs go to csa_sum[]/csa_carry[], no cross-column cin.
//   Final: P = $signed(csa_sum) + $signed(csa_carry << 1)
//
// BUG 2 FIXED - Missing sign-extension bits at cols 10-15:
//   Old code: cols 10-12 used only pp[1]+pp[2], cols 13-15 used only pp[2].
//   pp[0] is sign-extended to 16 bits; its bits at cols 10-15 are valid contributions.
//   Fix: exact_fa(pp[0], pp[1], pp[2]) at ALL columns WC_EFF..15,
//   which automatically includes sign-extension bits of pp[0] and pp[1].
//
// BUG 3 FIXED - 10-bit PP overflow for A = -128:
//   w=1000 → pp = -4*A = -4*(-128) = +512 overflows 10-bit signed (max 511).
//   Fix: 11-bit partial products throughout (range -1024..1023 covers ±512).
//
// Correct column structure (16-bit sign-extended, shifted PPs):
//   pp[0]: data at [10:0], sign-ext at [15:11]  (no shift)
//   pp[1]: data at [13:3], sign-ext at [15:14], zeros at [2:0]  (shift left 3)
//   pp[2]: data at [15:6], zeros at [5:0]  (shift left 6; 11+6-1=15, fits exactly)
//
//   col 0-2     : pp[0] only          → wire-through
//   col 3-5     : pp[0]+pp[1]         → comp_21  (always approx, carry dropped)
//   col 6..WC-1 : pp[0]+pp[1]+pp[2]  → comp_31  (approx: pp[2] & carry dropped)
//   col WC..15  : pp[0]+pp[1]+pp[2]  → exact_fa (all sign-ext bits included)
//
// Parameters:
//   WE - encoder approx bits per PP (0 = fully exact encoder)
//   WC - first column with exact FA (effective min = 6 since pp[2] starts at col 6)
//         WC = 0 or WC <= 6 → exact from col 6 onward (most accurate)
//         WC = 9             → approx at cols 6-8, exact at 9-15
//////////////////////////////////////////////////////////////////////////////////


// exact_encoder and hybrid_encoder are defined in hybrid_encoder.v
// Include that file in your project alongside this one.
//
// hybrid_encoder uses generate-if at the MODULE level to conditionally
// instantiate exact_encoder only when N_APPROX < 11, giving the synthesis
// tool a structural signal to remove the 3A adder and A4 shifter entirely
// when all bits are approximated.  See hybrid_encoder.v for full explanation.


// ── comp_21: 2-input approx compressor (HA sum only, carry discarded) ─────────
module comp_21 (
    input  wire x1, x2,
    output wire Sum
);
    assign Sum = x1;
endmodule


// ── comp_31: 3-input approx compressor (aggressive: x3 dropped, no carry) ─────
module comp_31 (
    input  wire x1, x2, x3,
    output wire Sum
);
    assign Sum = x1 ^ x2 ^ x3;   // x3 intentionally omitted → small negative bias
endmodule


// ── exact_fa: exact full adder for CSA tree ───────────────────────────────────
// In CSA mode: x3 is the third PP bit (NOT a carry-in from a previous column).
// Cout goes to csa_carry[], not to the next column's FA input.
module exact_fa (
    input  wire x1, x2, x3,
    output wire Sum,
    output wire Cout
);
    assign Sum  = x1 ^ x2 ^ x3;
    assign Cout = (x1 & x2) | (x2 & x3) | (x1 & x3);
endmodule


// ── top1: approximate signed 8×8 multiplier ───────────────────────────────────
module top1 #(
    parameter integer WE = 8,   // approx encoder bits per PP from LSB  (0 = exact)
    parameter integer WC = 8    // first column with exact FA  (0 or <=6 = fully exact tree)
)(
    input  wire signed [7:0]  A,
    input  wire signed [7:0]  B,
    output wire signed [15:0] P
);
    // Zero shortcut - guarantees correct 0×x = 0 even with approx encoding
    wire zero_out = (~|A) | (~|B);
    wire signed [15:0] P_core;
    assign P = zero_out ? 16'sd0 : P_core;


    wire [9:0] B_ext = {B[7], B[7:0], 1'b0};

    // Clamp N_APPROX parameters to [0..11]
    localparam integer NA0 = (WE   < 0) ?  0 : (WE   > 11) ? 11 : WE;
    localparam integer NA1 = (WE-3 < 0) ?  0 : (WE-3 > 11) ? 11 : WE-3;
    localparam integer NA2 = (WE-6 < 0) ?  0 : (WE-6 > 11) ? 11 : WE-6;

    // Effective WC: pp[2] data starts at col 6, so WC < 6 behaves same as WC = 6
    localparam integer WC_EFF = (WC < 6) ? 6 : WC;

    // Three 11-bit partial products from hybrid encoders
    wire signed [10:0] pp18 [0:2];

    hybrid_encoder #(.N_APPROX(NA0)) u0 (.A(A), .w(B_ext[3:0]), .pp(pp18[0]));
    hybrid_encoder #(.N_APPROX(NA1)) u1 (.A(A), .w(B_ext[6:3]), .pp(pp18[1]));
    hybrid_encoder #(.N_APPROX(NA2)) u2 (.A(A), .w(B_ext[9:6]), .pp(pp18[2]));

    
    wire signed [15:0] pp [0:2];
    assign pp[0] = {{5{pp18[0][10]}}, pp18[0]};
    assign pp[1] = {{5{pp18[1][10]}}, pp18[1]} <<< 3;
    assign pp[2] = {{5{pp18[2][10]}}, pp18[2]} <<< 6;

    wire [15:0] csa_sum;
    wire [15:0] csa_carry;

    genvar col;
    generate
        for (col = 0; col < 16; col = col + 1) begin : csa_tree

            // ── Cols 0-2: single input - pp[0] only ──────────────────────────
            if (col < 3) begin : pass_pp0
                assign csa_sum[col]   = pp[0][col];
                assign csa_carry[col] = 1'b0;

            // ── Cols 3-5: two inputs - comp_21 (always approx) ───────────────
            end else if (col < 6) begin : col_21
                comp_21 u_c21 (
                    .x1 (pp[0][col]),
                    .x2 (pp[1][col]),
                    .Sum(csa_sum[col])
                );
                assign csa_carry[col] = 1'b0;   // carry discarded by design

            // ── Cols 6..WC_EFF-1: three inputs - comp_31 (approx) ────────────
            end else if (col < WC_EFF) begin : col_31
                comp_31 u_c31 (
                    .x1 (pp[0][col]),
                    .x2 (pp[1][col]),
                    .x3 (pp[2][col]),
                    .Sum(csa_sum[col])
                );
                assign csa_carry[col] = 1'b0;   // carry discarded by design

     
            end else begin : col_fa
                exact_fa u_fa (
                    .x1  (pp[0][col]),
                    .x2  (pp[1][col]),
                    .x3  (pp[2][col]),
                    .Sum (csa_sum[col]),
                    .Cout(csa_carry[col])
                );
            end

        end
    endgenerate


    assign P_core = $signed(csa_sum)
                  + $signed({csa_carry[14:0], 1'b0});

endmodule


module exact_encoder (
    input  wire signed  [7:0]  A,
    input  wire         [3:0]  w,
    output reg  signed [10:0]  pp
);
    wire signed [10:0] Ae = {{3{A[7]}}, A};   // sign-extend to 11 bits
    wire signed [10:0] A2 = Ae <<< 1;
    wire signed [10:0] A3 = Ae + A2;          // the expensive adder
    wire signed [10:0] A4 = Ae <<< 2;         // -128<<<2 = -512 (fits in 11b)

    always @(*) begin
        case (w)
            4'b0000: pp = 11'sd0;   4'b0001: pp =  Ae;
            4'b0010: pp =  Ae;      4'b0011: pp =  A2;
            4'b0100: pp =  A2;      4'b0101: pp =  A3;
            4'b0110: pp =  A3;      4'b0111: pp =  A4;
            4'b1000: pp = -A4;      4'b1001: pp = -A3;
            4'b1010: pp = -A3;      4'b1011: pp = -A2;
            4'b1100: pp = -A2;      4'b1101: pp = -Ae;
            4'b1110: pp = -Ae;      4'b1111: pp = 11'sd0;
            default: pp = 11'sd0;
        endcase
    end
endmodule


module hybrid_encoder #(parameter integer N_APPROX = 3)(
    input  wire signed  [7:0]  A,
    input  wire         [3:0]  w,
    output wire signed [10:0]  pp
);
    generate
        if (N_APPROX >= 11) begin : all_approx

            genvar j;
            for (j = 0; j < 11; j = j + 1) begin : xor_all
                // Replicate A[7] (MSB) for bit positions 8, 9, 10
                wire aj = (j < 8) ? A[j] : A[7];
                assign pp[j] = aj ^ w[3];
            end
        end else if (N_APPROX == 0) begin : all_exact

            wire signed [10:0] pp_ex;
            exact_encoder u_ex (.A(A), .w(w), .pp(pp_ex));
            assign pp = pp_ex;
        end else begin : mixed

            wire signed [10:0] pp_ex;
            exact_encoder u_ex (.A(A), .w(w), .pp(pp_ex));

            genvar j;
            for (j = 0; j < 11; j = j + 1) begin : bitmux
                if (j < N_APPROX) begin : xor_bit
                    wire aj = (j < 8) ? A[j] : A[7];
                    assign pp[j] = aj ^ w[3];
                end else begin : exact_bit
                    assign pp[j] = pp_ex[j];
                end
            end

        end
    endgenerate

endmodule
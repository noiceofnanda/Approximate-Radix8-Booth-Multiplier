`timescale 1ns / 1ps

module comp_21 (
    input  wire x1, x2,
    output wire Sum
);
    assign Sum = x1 ^ x2;
endmodule


// ── comp_31: 3-input approx compressor (aggressive: x3 dropped, no carry) ─────
module comp_31 (
    input  wire x1, x2, x3,
    output wire Sum
);
    assign Sum = x1 ^ x2;   // x3 intentionally omitted → small negative bias
endmodule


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
    parameter integer WE = 3,   // approx encoder bits per PP from LSB  (0 = exact)
    parameter integer WC = 6    // first column with exact FA  (0 or <=6 = fully exact tree)
)(
    input  wire signed [7:0]  A,
    input  wire signed [7:0]  B,
    output wire signed [15:0] P
);
    // Zero shortcut - guarantees correct 0×x = 0 even with approx encoding
    wire zero_out = (~|A) | (~|B);
    wire signed [15:0] P_core;
    assign P = zero_out ? 16'sd0 : P_core;

    // Radix-8 Booth recoding: {B[7], B[7:0], 0} = 10 bits → three 4-bit windows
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

    // Sign-extend each 11-bit PP to 16 bits then apply position shift:
    //   pp[0]: bits [10:0] = data, bits [15:11] = sign-ext  (no shift)
    //   pp[1]: bits [13:3] = data, bits [15:14] = sign-ext  (shift left 3)
    //   pp[2]: bits [15:6] = data                           (shift left 6, exact fit)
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

/*<-------- top module for image processing, 
for biasing the output as a 8 bit signed booth multiplier 
can't reach upto 255 pixel value ------------->*/

module top #(
    parameter WE_APPROX = 8,
    parameter WC_APPROX = 8
)(
    input  wire [7:0]  A,          
    input  wire [7:0]  B,          
    output wire [15:0] P_approx,   
    output wire [15:0] P_exact     
);
    
    // Signed conversion
    wire signed [7:0] A_s = $signed(A);
    wire signed [7:0] B_s = $signed(B);

    wire signed [15:0] P_approx_s, P_exact_s;

    // Approximate multiplier
    top1 #(
        .WE(WE_APPROX),
        .WC(WC_APPROX)
    ) u_approx (
        .A(A_s),
        .B(B_s),
        .P(P_approx_s)
    );

    // Exact multiplier
    top1 #(
        .WE(0),
        .WC(0)
    ) u_exact (
        .A(A_s),
        .B(B_s),
        .P(P_exact_s)
    );

    // Sign correction (for signed multiplication)
    wire [15:0] correction = A[7] ? {B, 8'b0} : 16'b0;

    assign P_approx = P_approx_s + correction;
    assign P_exact  = P_exact_s  + correction;

endmodule 
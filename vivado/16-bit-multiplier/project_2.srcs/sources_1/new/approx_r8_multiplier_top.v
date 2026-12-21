`timescale 1ns / 1ps

`ifndef WE_16
  `define WE_16 12
`endif
`ifndef WC_16
  `define WC_16 12
`endif


module exact_pp18 (
    input  wire signed [15:0] A,
    input  wire        [3:0]  w,
    output reg  signed [17:0] pp
);
    wire signed [17:0] Ae = {{2{A[15]}}, A};
    wire signed [17:0] A2 = Ae <<< 1;
    wire signed [17:0] A3 = Ae + A2;   // 3A adder - critical path
    wire signed [17:0] A4 = Ae <<< 2;

    always @(*) begin
        case (w)
            4'b0000: pp =  18'sd0;
            4'b0001: pp =  Ae;
            4'b0010: pp =  Ae;
            4'b0011: pp =  A2;
            4'b0100: pp =  A2;
            4'b0101: pp =  A3;   // +3A
            4'b0110: pp =  A3;   // +3A
            4'b0111: pp =  A4;   // +4A
            4'b1000: pp = -A4;   // -4A
            4'b1001: pp = -A3;   // -3A
            4'b1010: pp = -A3;   // -3A
            4'b1011: pp = -A2;
            4'b1100: pp = -A2;
            4'b1101: pp = -Ae;
            4'b1110: pp = -Ae;
            4'b1111: pp =  18'sd0;
            default: pp =  18'sd0;
        endcase
    end
endmodule


module hybrid_pp18 #(
    parameter integer N_APPROX = 12   // number of LSBs using XOR approximation
)(
    input  wire signed [15:0] A,
    input  wire        [3:0]  w,      // Booth window {b3i+2, b3i+1, b3i, b3i-1}
    output wire signed [17:0] pp
);
    // Exact PP for the upper non-approximated bits
    wire signed [17:0] pp_ex;
    exact_pp18 u_ex (.A(A), .w(w), .pp(pp_ex));

    genvar j;
    generate
        for (j = 0; j < 18; j = j + 1) begin : bitmux
            if (j < N_APPROX) begin : xor_approx
                wire aj = (j < 16) ? A[j] : A[15];
                assign pp[j] = aj ^ w[3];   
            end else begin : exact_bit
                assign pp[j] = pp_ex[j];
            end
        end
    endgenerate
endmodule

module exact_comp42_16 (
    input  wire x1, x2, x3, x4, Cin,
    output wire Sum, Carry, Cout
);
    wire w12  = x1 ^ x2;
    wire w34  = x3 ^ x4;
    wire wall = w12 ^ w34;
    assign Sum   =  wall ^ Cin;
    assign Carry = (wall & Cin)  | (~wall & x4);
    assign Cout  = (w12  & x3)   | (~w12  & x1);
endmodule



module approx_comp42_16 (
    input  wire x1, x2, x3, x4,
    output wire Sum, Carry
);
    assign Sum   = x2;
    assign Carry = x4;
endmodule



// TOP MODULE: 16×16 Approximate Radix-8 Booth Multiplier

module top1 #(
    parameter integer WE = `WE_16,   // encoder  approx window [0..18]
    parameter integer WC = `WC_16    // compressor approx window [0..32]
)(
    input  wire signed [15:0] A,
    input  wire signed [15:0] B,
    output wire signed [31:0] P
);


    wire a_zero = ~|A;   // 1 if A == 0
    wire b_zero = ~|B;   // 1 if B == 0
    wire zero_input = a_zero | b_zero;

    wire signed [31:0] P_approx;
    assign P = zero_input ? 32'sd0 : P_approx;

    // ── B extension ───────────────────────────────────────────────────────────
    // B_ext[18:0] = { B[15], B[15], B[15:0], 1'b0 }
    // Extra sign replica so group-5 window B_ext[18:15] is always correct.
    wire [18:0] B_ext = {B[15], B[15], B[15:0], 1'b0};

    // ── Partial Product Generation ─────────────────────────────────────────────
    // Group i: shift = 3i, n_approx = max(0, WE - 3i) for i=0..3, 0 for i=4,5
    // The hybrid_pp18 module handles n_approx=0 identically to exact_pp18.
    wire signed [17:0] pp18 [0:5];
    wire signed [31:0] pp   [0:5];

    // Group 0: n_approx = clamp(WE,    0, 18)
    // Group 1: n_approx = clamp(WE-3,  0, 18)
    // Group 2: n_approx = clamp(WE-6,  0, 18)
    // Group 3: n_approx = clamp(WE-9,  0, 18)
    // Groups 4,5: always exact (n_approx=0)

    localparam integer NA0 = (WE    > 18) ? 18 : (WE    < 0) ? 0 : WE;
    localparam integer NA1 = (WE-3  > 18) ? 18 : (WE-3  < 0) ? 0 : WE-3;
    localparam integer NA2 = (WE-6  > 18) ? 18 : (WE-6  < 0) ? 0 : WE-6;
    localparam integer NA3 = (WE-9  > 18) ? 18 : (WE-9  < 0) ? 0 : WE-9;
    localparam integer NA4 = (WE-12 > 18) ? 18 : (WE-12 < 0) ? 0 : WE-12;
    // Group 5 always exact: NA5=0

    hybrid_pp18 #(.N_APPROX(NA0)) u_pp0(.A(A), .w(B_ext[ 3: 0]), .pp(pp18[0]));
    hybrid_pp18 #(.N_APPROX(NA1)) u_pp1(.A(A), .w(B_ext[ 6: 3]), .pp(pp18[1]));
    hybrid_pp18 #(.N_APPROX(NA2)) u_pp2(.A(A), .w(B_ext[ 9: 6]), .pp(pp18[2]));
    hybrid_pp18 #(.N_APPROX(NA3)) u_pp3(.A(A), .w(B_ext[12: 9]), .pp(pp18[3]));
    exact_pp18                    u_pp4(.A(A), .w(B_ext[15:12]), .pp(pp18[4]));
    exact_pp18                    u_pp5(.A(A), .w(B_ext[18:15]), .pp(pp18[5]));

    // Sign-extend 18→32 bits and shift each group
    assign pp[0] = {{14{pp18[0][17]}}, pp18[0]};          // × 2^0
    assign pp[1] = {{14{pp18[1][17]}}, pp18[1]} <<< 3;    // × 2^3
    assign pp[2] = {{14{pp18[2][17]}}, pp18[2]} <<< 6;    // × 2^6
    assign pp[3] = {{14{pp18[3][17]}}, pp18[3]} <<< 9;    // × 2^9
    assign pp[4] = {{14{pp18[4][17]}}, pp18[4]} <<< 12;   // × 2^12
    assign pp[5] = {{14{pp18[5][17]}}, pp18[5]} <<< 15;   // × 2^15

    // ── PPA Stage 1: {pp0,pp1,pp2,pp3} → {s1,c1} ─────────────────────────────
    // Input assignment (per paper Fig.1):
    //   x1 = pp[2]  - discarded in approx zone (negi truncation for group 2)
    //   x2 = pp[0]  - KEPT (dominant low-shift PP)
    //   x3 = pp[3]  - discarded in approx zone (negi truncation for group 3)
    //   x4 = pp[1]  - KEPT (second low-shift PP)
    wire [31:0] s1, c1, cout1;

    genvar col;
    generate
        for (col = 0; col < 32; col = col + 1) begin : stage1
            if (col < WC) begin : s1_ap
                approx_comp42_16 u_ac (
                    .x1(pp[2][col]), .x2(pp[0][col]),
                    .x3(pp[3][col]), .x4(pp[1][col]),
                    .Sum(s1[col]),   .Carry(c1[col])
                );
                assign cout1[col] = 1'b0;
            end else begin : s1_ex
                wire cin_s1 = (col == WC) ? 1'b0 : cout1[col-1];
                exact_comp42_16 u_ec (
                    .x1(pp[2][col]), .x2(pp[0][col]),
                    .x3(pp[3][col]), .x4(pp[1][col]),
                    .Cin(cin_s1),
                    .Sum(s1[col]),   .Carry(c1[col]), .Cout(cout1[col])
                );
            end
        end
    endgenerate

    // c1[col] has weight 2^(col+1) → shift left by 1
    wire [31:0] c1s = {c1[30:0], 1'b0};

    // ── PPA Stage 2: {s1, c1s, pp4, pp5} → {s2,c2} ───────────────────────────
    // Input assignment:
    //   x1 = c1s    - discarded in approx zone (carry correction from neg terms)
    //   x2 = s1     - KEPT (carries all pp0+pp1 information)
    //   x3 = pp[5]  - discarded in approx zone (pp5 starts at col=15; zero for col<15)
    //   x4 = pp[4]  - KEPT (pp4 starts at col=12; zero for col<12, so Carry=0 in approx zone)
    wire [31:0] s2, c2, cout2;

    generate
        for (col = 0; col < 32; col = col + 1) begin : stage2
            if (col < WC) begin : s2_ap
                approx_comp42_16 u_ac (
                    .x1(c1s[col]),   .x2(s1[col]),
                    .x3(pp[5][col]), .x4(pp[4][col]),
                    .Sum(s2[col]),   .Carry(c2[col])
                );
                assign cout2[col] = 1'b0;
            end else begin : s2_ex
                wire cin_s2 = (col == WC) ? 1'b0 : cout2[col-1];
                exact_comp42_16 u_ec (
                    .x1(c1s[col]),   .x2(s1[col]),
                    .x3(pp[5][col]), .x4(pp[4][col]),
                    .Cin(cin_s2),
                    .Sum(s2[col]),   .Carry(c2[col]), .Cout(cout2[col])
                );
            end
        end
    endgenerate

    // ── Final CPA ─────────────────────────────────────────────────────────────
    wire [31:0] c2s = {c2[30:0], 1'b0};
    assign P_approx = $signed(s2) + $signed(c2s);

endmodule

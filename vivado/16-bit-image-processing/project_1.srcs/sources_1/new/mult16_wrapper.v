`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 22.04.2026 18:19:38
// Design Name: 
// Module Name: mult16_wrapper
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
    parameter WE_APPROX = 8,
    parameter WC_APPROX = 8
)(
    input  wire [15:0]  A,          
    input  wire [15:0]  B,          
    output wire [31:0] P_approx,   
    output wire [31:0] P_exact     
);

    // Sign extraction
    wire sign_A = A[15];
    wire sign_B = B[15];
    wire sign_P = sign_A ^ sign_B;

    // ABS values (IMPORTANT: make them signed)
    wire signed [15:0] A_mag = sign_A ? -A : A;
    wire signed [15:0] B_mag = sign_B ? -B : B;

    // Multiplier outputs (positive domain)
    wire signed [31:0] P_approx_mag;
    wire signed [31:0] P_exact_mag;

    top1 #(.WE(WE_APPROX), .WC(WC_APPROX)) u_approx (
        .A(A_mag),
        .B(B_mag),
        .P(P_approx_mag)
    );

    top1 #(.WE(0), .WC(0)) u_exact (
        .A(A_mag),
        .B(B_mag),
        .P(P_exact_mag)
    );

    // Restore sign
    assign P_approx = sign_P ? -P_approx_mag : P_approx_mag;
    assign P_exact  = sign_P ? -P_exact_mag  : P_exact_mag;

endmodule
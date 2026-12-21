`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 19.04.2026 19:12:54
// Design Name: 
// Module Name: approx_encoder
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

module approx_encoder (
    input  wire signed [7:0]  A,
    input  wire        [3:0]  w,
    output reg  signed [9:0]  pp
);
    wire signed [9:0] Ae = {{2{A[7]}}, A};
    wire signed [9:0] A2 = Ae <<< 1;
    // A3 intentionally absent - that is the entire point of this approximation
    wire signed [9:0] A4 = Ae <<< 2;
 
    always @(*) begin
        case (w)
            4'b0000: pp =  10'sd0;
            4'b0001: pp =  Ae;
            4'b0010: pp =  Ae;
            4'b0011: pp =  A2;
            4'b0100: pp =  A2;
            4'b0101: pp =  10'sd0;  // +3A → 0   (error = -3A, negative bias)
            4'b0110: pp =  10'sd0;  // +3A → 0   (error = -3A, negative bias)
            4'b0111: pp =  A4;
            4'b1000: pp = -A4;
            4'b1001: pp =  Ae;      // -3A → +1A (error = +4A, positive bias)
            4'b1010: pp =  Ae;      // -3A → +1A (error = +4A, positive bias)
            4'b1011: pp = -A2;
            4'b1100: pp = -A2;
            4'b1101: pp = -Ae;
            4'b1110: pp = -Ae;
            4'b1111: pp =  10'sd0;
            default: pp =  10'sd0;
        endcase
    end
endmodule
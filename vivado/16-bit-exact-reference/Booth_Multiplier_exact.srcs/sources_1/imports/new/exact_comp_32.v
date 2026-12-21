`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 19.04.2026 17:16:53
// Design Name: 
// Module Name: exact_comp_32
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

module exact_comp_32 (
    input  wire x1, x2, x3,
    output wire Sum, Carry
);
    assign Sum   = x1 ^ x2 ^ x3;
    assign Carry = (x1 & x2) | (x2 & x3) | (x1 & x3);
endmodule
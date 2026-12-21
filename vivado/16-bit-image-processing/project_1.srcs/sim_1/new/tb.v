`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 19.04.2026 17:23:30
// Design Name: 
// Module Name: top_tb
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

module top_tb;

    // DUT inputs
    reg signed [15:0] A;
    reg signed [15:0] B;

    // DUT output
    wire signed [31:0] P;

    // Reference (exact)
    wire signed [31:0] P_ref;

    // Instantiate DUT
    top#(12,12) uut (
        .A(A),
        .B(B),
        .P(P)
    );

    // Instantiate DUT
    top #( 0,0) uut1 (
        .A(A),
        .B(B),
        .P(P_ref)
    );

    // Metrics
    integer i, j;
    integer total_cases;

    real error;
    real abs_error;

    real MED;    // Mean Error Distance
    real MRED;   // Mean Relative Error Distance
    real NMED;   // Normalized MED

    real sum_ED;
    real sum_RED;

    initial begin
        sum_ED  = 0.0;
        sum_RED = 0.0;
        total_cases = 0;

        // Sweep ALL combinations
        for (i = -32767; i < 32768; i = i + 1000) begin
            for (j = -32767; j < 32768; j = j + 1000) begin

                A = i;
                B = j;

                #1; // wait for DUT


                // Error
                error = P - P_ref;

                // Absolute Error
                if (error < 0)
                    abs_error = -error;
                else
                    abs_error = error;

                sum_ED = sum_ED + abs_error;

                // Relative error (avoid divide by zero)
                if (P_ref != 0) begin
                    sum_RED = sum_RED + (abs_error / (P_ref < 0 ? -P_ref : P_ref));
                end

                total_cases = total_cases + 1;
            end
        end

        // Final metrics
        MED  = sum_ED / total_cases;
        MRED = sum_RED / total_cases;

        // Max possible output = 127 * 127
        NMED = MED / (127.0 * 127.0);

        $display("=======================================");
        $display("Total cases = %0d", total_cases);
        $display("MED  = %f", MED);
        $display("MRED = %f", MRED);
        $display("NMED = %f", NMED);
        $display("=======================================");

        $finish;
    end

endmodule
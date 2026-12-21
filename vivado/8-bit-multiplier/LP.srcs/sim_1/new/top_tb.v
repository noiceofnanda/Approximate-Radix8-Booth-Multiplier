`timescale 1ns / 1ps
// ============================================================================
// top1_tb_multi  -  Sweep six (WE,WC) configurations for the 8-bit multiplier
//                   and print a comparison table of MED, MRED, NMED metrics.
//
// Configurations:
//   (WE= 0, WC= 0) - exact baseline
//   (WE= 3, WC= 3)
//   (WE= 6, WC= 6)
//   (WE= 8, WC= 8)
//   (WE= 9, WC= 9)
//   (WE=10, WC=10) - maximum (full XOR approx for 8-bit)
//
// All six instances share the same A/B stimulus.
// Errors are measured relative to the exact (WE=0,WC=0) output.
// Sweep is exhaustive: all 256x256 = 65536 signed 8-bit input pairs.
// ============================================================================
module top_tb;

    // ── Shared stimulus ───────────────────────────────────────────────────────
    reg signed [7:0] A;
    reg signed [7:0] B;

    // ── One output wire per configuration ─────────────────────────────────────
    wire signed [15:0] P_0_0;    // WE= 0, WC= 0  (exact reference)
    wire signed [15:0] P_3_3;    // WE= 3, WC= 3
    wire signed [15:0] P_6_6;    // WE= 6, WC= 6
    wire signed [15:0] P_8_8;    // WE= 8, WC= 8
    wire signed [15:0] P_9_9;    // WE= 9, WC= 9
    wire signed [15:0] P_10_10;  // WE=10, WC=10

    // ── DUT instantiations ────────────────────────────────────────────────────
    top1 #(.WE( 0),.WC( 0)) u0  (.A(A),.B(B),.P(P_0_0));
    top1 #(.WE( 3),.WC( 3)) u1  (.A(A),.B(B),.P(P_3_3));
    top1 #(.WE( 3),.WC( 6)) u2  (.A(A),.B(B),.P(P_6_6));
    top1 #(.WE( 4),.WC( 4)) u3  (.A(A),.B(B),.P(P_8_8));
    top1 #(.WE( 6),.WC( 6)) u4  (.A(A),.B(B),.P(P_9_9));
    top1 #(.WE(6),.WC(7)) u5  (.A(A),.B(B),.P(P_10_10));

    // ── Accumulators (one set per configuration) ──────────────────────────────
    integer i, j, k;
    integer total_cases;

    real error_val, abs_error, ref_abs;

    real sum_ED  [0:5];
    real sum_RED [0:5];
    real MED     [0:5];
    real MRED    [0:5];
    real NMED    [0:5];

    // Max unsigned magnitude for 8-bit signed: 128*128 = 16384
    // NMED normalised by max|product| = 128 * 128
    real NORM;

    // Latch array for indexed access inside the k-loop
    reg signed [15:0] P_arr [0:5];

    // ── Test ──────────────────────────────────────────────────────────────────
    initial begin
        NORM = 128.0 * 128.0;   // = 16384

        for (k = 0; k < 6; k = k + 1) begin
            sum_ED[k]  = 0.0;
            sum_RED[k] = 0.0;
        end
        total_cases = 0;

        // Exhaustive sweep of all signed 8-bit pairs (-128 .. 127)
        for (i = -128; i < 128; i = i + 1) begin
            for (j = -128; j < 128; j = j + 1) begin
                A = i[7:0];
                B = j[7:0];
                #1;

                // Latch outputs into array
                P_arr[0] = P_0_0;
                P_arr[1] = P_3_3;
                P_arr[2] = P_6_6;
                P_arr[3] = P_8_8;
                P_arr[4] = P_9_9;
                P_arr[5] = P_10_10;

                ref_abs = (P_0_0 < 0) ? -$itor(P_0_0) : $itor(P_0_0);

                for (k = 0; k < 6; k = k + 1) begin
                    error_val = $itor(P_arr[k]) - $itor(P_0_0);
                    abs_error = (error_val < 0.0) ? -error_val : error_val;
                    sum_ED[k]  = sum_ED[k] + abs_error;
                    if (P_0_0 != 0)
                        sum_RED[k] = sum_RED[k] + (abs_error / ref_abs);
                end
                total_cases = total_cases + 1;
            end
        end

        // ── Compute final metrics ─────────────────────────────────────────────
        for (k = 0; k < 6; k = k + 1) begin
            MED[k]  = sum_ED[k]  / total_cases;
            MRED[k] = sum_RED[k] / total_cases;
            NMED[k] = MED[k]     / NORM;
        end

        // ── Print results table ───────────────────────────────────────────────
        $display("");
        $display("=================================================================");
        $display("  8-bit Approximate Multiplier (top1) - Error Metrics");
        $display("  Exhaustive sweep: %0d pairs  (all signed 8-bit inputs)",
                 total_cases);
        $display("  NORM = 128 x 128 = %.0f", NORM);
        $display("=================================================================");
        $display("  %-14s | %12s | %14s | %14s",
                 "(WE, WC)", "MED", "MRED", "NMED (x10^-4)");
        $display("  ---------------|--------------|----------------|----------------");
        $display("  %-14s | %12.4f | %14.10f | %14.6f",
                 "( 0,  0) exact",
                 MED[0], MRED[0], NMED[0]*1e4);
        $display("  %-14s | %12.4f | %14.10f | %14.6f",
                 "( 3,  3)",
                 MED[1], MRED[1], NMED[1]*1e4);
        $display("  %-14s | %12.4f | %14.10f | %14.6f",
                 "( 3,  6)",
                 MED[2], MRED[2], NMED[2]*1e4);
        $display("  %-14s | %12.4f | %14.10f | %14.6f",
                 "( 4,  4)",
                 MED[3], MRED[3], NMED[3]*1e4);
        $display("  %-14s | %12.4f | %14.10f | %14.6f",
                 "( 6,  6)",
                 MED[4], MRED[4], NMED[4]*1e4);
        $display("  %-14s | %12.4f | %14.10f | %14.6f",
                 "(6, 7) max",
                 MED[5], MRED[5], NMED[5]*1e4);
        $display("=================================================================");
        $display("");
        $finish;
    end

endmodule
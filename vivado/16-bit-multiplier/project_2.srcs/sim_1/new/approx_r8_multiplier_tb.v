`timescale 1ns / 1ps
// ============================================================================
// top_tb_multi  -  Sweep five (WE,WC) configurations and print a comparison
//                  table of MED, MRED, NMED error metrics.
//
// Configurations tested:
//   (WE=0,  WC=0 ) - exact baseline
//   (WE=6,  WC=6 )
//   (WE=9,  WC=9 )
//   (WE=12, WC=12) - paper default
//   (WE=14, WC=14) - paper aggressive
//   (WE=18, WC=18) - maximum approximation
// ============================================================================
module top_tb_multi;

    // ── Shared stimulus ───────────────────────────────────────────────────────
    reg signed [15:0] A;
    reg signed [15:0] B;

    // ── DUT outputs - one wire per configuration ──────────────────────────────
    wire signed [31:0] P_0_0;    // WE= 0, WC= 0  (exact reference)
    wire signed [31:0] P_6_6;    // WE= 6, WC= 6
    wire signed [31:0] P_9_9;    // WE= 9, WC= 9
    wire signed [31:0] P_12_12;  // WE=12, WC=12
    wire signed [31:0] P_14_14;  // WE=14, WC=14
    wire signed [31:0] P_18_18;  // WE=18, WC=18

    // ── DUT instantiations ────────────────────────────────────────────────────
    top1 #(.WE( 0),.WC( 0)) u0  (.A(A),.B(B),.P(P_0_0));
    top1 #(.WE( 6),.WC( 6)) u1  (.A(A),.B(B),.P(P_6_6));
    top1 #(.WE( 9),.WC( 9)) u2  (.A(A),.B(B),.P(P_9_9));
    top1 #(.WE(12),.WC(12)) u3  (.A(A),.B(B),.P(P_12_12));
    top1 #(.WE(14),.WC(14)) u4  (.A(A),.B(B),.P(P_14_14));
    top1 #(.WE(18),.WC(18)) u5  (.A(A),.B(B),.P(P_18_18));

    // ── Metrics accumulators ──────────────────────────────────────────────────
    integer i, j;
    integer total_cases;

    real error_val, abs_error, ref_abs;

    // Six sets of accumulators (index 0..5 mirrors the six instances)
    real sum_ED   [0:5];
    real sum_RED  [0:5];
    real MED      [0:5];
    real MRED     [0:5];
    real NMED     [0:5];

    // Normalisation constant: max |product| for 16-bit signed inputs = 32768*32768
    real NORM;

    // Temporary storage for the six DUT outputs (avoids repeated wire references)
    reg signed [31:0] P_arr [0:5];

    // ── Test ──────────────────────────────────────────────────────────────────
    integer k;
    initial begin
        NORM = 32768.0 * 32768.0;

        // Initialise accumulators
        for (k = 0; k < 6; k = k + 1) begin
            sum_ED[k]  = 0.0;
            sum_RED[k] = 0.0;
        end
        total_cases = 0;

        // ── Stimulus sweep ────────────────────────────────────────────────────
        // Step of 1000 gives 66 x 66 = 4356 cases - fast but representative.
        // Change step to 1 for full exhaustive run (takes much longer).
        for (i = -32767; i < 32768; i = i + 1000) begin
            for (j = -32767; j < 32768; j = j + 1000) begin
                A = i[15:0];
                B = j[15:0];
                #1;   // propagate

                // Latch all outputs into an array for clean indexed access
                P_arr[0] = P_0_0;
                P_arr[1] = P_6_6;
                P_arr[2] = P_9_9;
                P_arr[3] = P_12_12;
                P_arr[4] = P_14_14;
                P_arr[5] = P_18_18;

                ref_abs = (P_0_0 < 0) ? -$itor(P_0_0) : $itor(P_0_0);

                // Accumulate per configuration (compare against exact, index 0)
                for (k = 0; k < 6; k = k + 1) begin
                    error_val = $itor(P_arr[k]) - $itor(P_0_0);
                    abs_error = (error_val < 0.0) ? -error_val : error_val;
                    sum_ED[k] = sum_ED[k] + abs_error;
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
        $display("  Approximate Multiplier Error Metrics");
        $display("  Sweep: %0d input pairs (A,B step=1000 over [-32767,32767])",
                 total_cases);
        $display("  NORM = 2^30 = %.0f", NORM);
        $display("=================================================================");
        $display("  %-12s | %14s | %14s | %14s",
                 "(WE,WC)", "MED", "MRED", "NMED (x10^-6)");
        $display("  -------------|----------------|----------------|----------------");

        // Row 0: exact baseline
        $display("  %-12s | %14.4f | %14.10f | %14.6f",
                 "( 0,  0) exact",
                 MED[0], MRED[0], NMED[0]*1e6);
        // Row 1: WE=6, WC=6
        $display("  %-12s | %14.4f | %14.10f | %14.6f",
                 "( 6,  6)",
                 MED[1], MRED[1], NMED[1]*1e6);
        // Row 2: WE=9, WC=9
        $display("  %-12s | %14.4f | %14.10f | %14.6f",
                 "( 9,  9)",
                 MED[2], MRED[2], NMED[2]*1e6);
        // Row 3: WE=12, WC=12
        $display("  %-12s | %14.4f | %14.10f | %14.6f",
                 "(12, 12)",
                 MED[3], MRED[3], NMED[3]*1e6);
        // Row 4: WE=14, WC=14
        $display("  %-12s | %14.4f | %14.10f | %14.6f",
                 "(14, 14)",
                 MED[4], MRED[4], NMED[4]*1e6);
        // Row 5: WE=18, WC=18
        $display("  %-12s | %14.4f | %14.10f | %14.6f",
                 "(18, 18) max",
                 MED[5], MRED[5], NMED[5]*1e6);

        $display("=================================================================");
        $display("");
        $finish;
    end

endmodule
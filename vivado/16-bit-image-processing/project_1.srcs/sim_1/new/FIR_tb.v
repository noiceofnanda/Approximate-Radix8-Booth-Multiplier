`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 20.04.2026 11:12:39
// Design Name: 
// Module Name: FIR_tb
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

module fir_tb;

    reg  clk, rst_n, x_valid;
    reg  signed [15:0] x_in;

    // Approx filter output (WE=12, WC=12)
    wire signed [31:0] y_approx;
    wire               y_valid_approx;

    // Exact filter output (WE=0, WC=0 - for SNR comparison)
    wire signed [31:0] y_exact;
    wire               y_valid_exact;

    FIR_filter #(.WE(12), .WC(12)) u_approx (
        .clk(clk), .rst_n(rst_n), .x_valid(x_valid), .x_in(x_in),
        .y_out(y_approx), .y_valid(y_valid_approx)
    );

    FIR_filter #(.WE(0), .WC(0)) u_exact (
        .clk(clk), .rst_n(rst_n), .x_valid(x_valid), .x_in(x_in),
        .y_out(y_exact), .y_valid(y_valid_exact)
    );

    // ── 10 ns clock ──────────────────────────────────────────────────────────
    initial clk = 0;
    always #5 clk = ~clk;

    // ── Parameters ───────────────────────────────────────────────────────────
    localparam FS       = 100000;
    localparam F1       = 1000;    // in-band (should pass through)
    localparam F2       = 15000;   // stopband (should be attenuated)
    localparam F3       = 20000;   // stopband (should be attenuated)
    localparam N_SAMP   = 2000;    // number of test samples

    // ── Signal generation ─────────────────────────────────────────────────────
    // s(t) = A1*sin(2π*f1*n/fs) + A2*sin(2π*f2*n/fs) + A3*sin(2π*f3*n/fs) + noise
    // Amplitudes chosen so overall SNRin ≈ 2.93 dB (paper)
    // A1=8192 (dominant signal), A2=A3=4096, noise ≈ 200 RMS
    localparam real PI = 3.14159265358979;
    localparam real A1 = 8192.0;
    localparam real A2 = 4096.0;
    localparam real A3 = 4096.0;
    localparam real NOISE_AMP = 100.0;

    // LFSR for pseudo-random noise
    reg [31:0] lfsr;
    function [31:0] lfsr_next;
        input [31:0] s;
        begin
            lfsr_next = {s[30:0], s[31]^s[21]^s[1]^s[0]};
        end
    endfunction
function real gauss_noise;
    input integer dummy; // required input, can be ignored
    real u1, u2;
    begin
        u1 = $urandom_range(1, 10000) / 10000.0;
        u2 = $urandom_range(1, 10000) / 10000.0;
        gauss_noise = 31.62 * $sqrt(-2.0*$ln(u1)) * $cos(2.0*PI*u2);
    end
endfunction



function real gen_sample;
    input integer n;
    real s1, s2, s3, noise;
    begin
        s1 = A1 * $sin(2.0*PI*F1*n/FS);
        s2 = A2 * $sin(2.0*PI*F2*n/FS);
        s3 = A3 * $sin(2.0*PI*F3*n/FS);
        noise = gauss_noise(1'b1);
        gen_sample = s1 + s2 + s3 + noise;
    end
endfunction


    // ── Output files and accumulators ─────────────────────────────────────────
    integer fd_in, fd_approx, fd_exact;
    real    sq_err_sum, sq_ref_sum;
    integer sample_n;
    integer valid_count;

    // ── Main test ─────────────────────────────────────────────────────────────
    integer i;
    real noise_val;

    initial begin
        rst_n = 0; x_valid = 0; x_in = 0;
        lfsr = 32'hACE1_2345;
        sq_err_sum = 0.0; sq_ref_sum = 0.0;
        sample_n = 0; valid_count = 0;

        fd_in     = $fopen("fir_input.txt",          "w");
        fd_approx = $fopen("fir_output_approx.txt",  "w");
        fd_exact  = $fopen("fir_output_exact.txt",   "w");

        repeat(4) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);

        // Feed N_SAMP samples into the filter at rate fs
        for (i = 0; i < N_SAMP; i = i + 1) begin
            @(posedge clk);
            lfsr    = lfsr_next(lfsr);
            // Pseudo-noise: map 32-bit LFSR to [-NOISE_AMP, +NOISE_AMP]
            noise_val = NOISE_AMP * ($signed(lfsr[15:0]) / 32768.0);
            x_in    = $rtoi(gen_sample(i) + noise_val);
            x_valid = 1;
            $fwrite(fd_in, "%0d\n", $signed(x_in));
        end

        @(posedge clk);
        x_valid = 0;

        // Wait for pipeline to drain (73 tap delay + 5 adder levels)
        repeat(100) @(posedge clk);

        $display("=================================================");
        $display("  73-tap FIR Filter with Approx Booth Multiplier");
        $display("  WE=12, WC=12");
        $display("=================================================");
        $display("  Input samples:  %0d", N_SAMP);
        $display("  Valid outputs:  %0d", valid_count);
        $display("  Signals: f1=%0dHz (in-band) + f2=%0dHz + f3=%0dHz (stopband)",
                 F1, F2, F3);
        $display("  See fir_output_approx.txt vs fir_output_exact.txt for SNR analysis");
        $display("=================================================");

        $fclose(fd_in);
        $fclose(fd_approx);
        $fclose(fd_exact);
        $finish;
    end

    // Capture valid output samples
    always @(posedge clk) begin
        if (y_valid_approx) begin
            $fwrite(fd_approx, "%0d\n", $signed(y_approx));
            valid_count = valid_count + 1;
        end
        if (y_valid_exact) begin
            $fwrite(fd_exact, "%0d\n", $signed(y_exact));
        end
    end

endmodule

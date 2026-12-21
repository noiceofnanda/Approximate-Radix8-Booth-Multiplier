`timescale 1ns / 1ps
/*
module image_processor_16bit;

    parameter IMG_W = 256;
    parameter IMG_H = 256;
    parameter N_PIX = IMG_W * IMG_H;

    // ── Memory ─────────────────────────────────────────────
    reg [15:0] gray_in_raw [0:N_PIX-1];
    reg [7:0]  gray_in     [0:N_PIX-1];
    reg [7:0]  gray_out_approx [0:N_PIX-1];
    reg [7:0]  gray_out_exact  [0:N_PIX-1];

    // ── Multiplier Interface ───────────────────────────────
    reg  signed [15:0] mult_A, mult_B;
    wire signed [31:0] mult_P_approx, mult_P_exact;

    // Instantiate your 16-bit multiplier wrapper
    // WE=10, WC=10 for approximate; WE=0, WC=0 for exact (as per your description)
    top u_mult (
        .A(mult_A), .B(mult_B),
        .P_approx(mult_P_approx),
        .P_exact (mult_P_exact)
    );

    // ── Sobel Edge Detection Kernels ─────────────────────
    integer k_gx[0:8];  // Horizontal Sobel kernel
    integer k_gy[0:8];  // Vertical Sobel kernel
    integer kshift;    // Set to 0 for direct clamping of combined gradients

    initial begin
        // Sobel Gx Kernel (Horizontal Edge Detection)
        k_gx[0] = -1; k_gx[1] = 0; k_gx[2] = 1;
        k_gx[3] = -2; k_gx[4] = 0; k_gx[5] = 2;
        k_gx[6] = -1; k_gx[7] = 0; k_gx[8] = 1;

        // Sobel Gy Kernel (Vertical Edge Detection)
        k_gy[0] = -1; k_gy[1] = -2; k_gy[2] = -1;
        k_gy[3] = 0;  k_gy[4] = 0;  k_gy[5] = 0;
        k_gy[6] = 1;  k_gy[7] = 2;  k_gy[8] = 1;

        kshift = 0; // The combined gradient magnitude |Gx| + |Gy| will be directly clamped to 0-255.
                    // No need for a shift/division by sum of coefficients.
    end

    // ── Offsets for 3x3 kernel ────────────────────────────
    integer row_off [0:8];
    integer col_off [0:8];

    initial begin
        row_off[0]=-1; row_off[1]=-1; row_off[2]=-1;
        row_off[3]= 0; row_off[4]= 0; row_off[5]= 0;
        row_off[6]= 1; row_off[7]= 1; row_off[8]= 1;

        col_off[0]=-1; col_off[1]= 0; col_off[2]= 1;
        col_off[3]=-1; col_off[4]= 0; col_off[5]= 1;
        col_off[6]=-1; col_off[7]= 0; col_off[8]= 1;
    end

    // ── Clamp Function ────────────────────────────────────
    function [7:0] clamp8;
        input signed [31:0] v;
        begin
            if (v < 0) clamp8 = 0;
            else if (v > 255) clamp8 = 255;
            else clamp8 = v[7:0];
        end
    endfunction

    // ── Mirror (Border Handling) Function ─────────────────
    function integer mirror;
        input integer idx, dim;
        begin
            if (idx < 0) mirror = -idx - 1;       // Mirroring negative indices
            else if (idx >= dim) mirror = 2*dim - idx - 1; // Mirroring indices > dimension
            else mirror = idx;                     // Within bounds
        end
    endfunction

    // ── Multiply Task (Uses mult16_wrapper) ────────────────
    task do_mult;
        input [7:0] pixel;
        input integer coeff;
        output signed [31:0] pa, pe;
        begin
            // Convert 8-bit unsigned pixel to 16-bit signed, assumes pixel values are positive
            mult_A = $signed({8'b0, pixel});
            // Convert kernel coefficient to 16-bit signed
            mult_B = $signed(coeff);
            #5; // Allow multiplier propagation delay
            pa = mult_P_approx;
            pe = mult_P_exact;
        end
    endtask

    // ── Variables for Convolution and Gradient Combination ──
    integer r,c,i,k_idx;
    integer nr,nc,idx;

    reg signed [31:0] acc_gx_a, acc_gy_a; // Accumulators for approximate Gx, Gy
    reg signed [31:0] acc_gx_e, acc_gy_e; // Accumulators for exact Gx, Gy

    reg signed [31:0] pa, pe; // Temporary product outputs

    // ── MAIN Simulation Block ─────────────────────────────
    initial begin

        $display("=== Image Processing (Sobel Edge Detection) START ===");

        // Initialize multiplier inputs
        mult_A = 0;
        mult_B = 0;

        // Load image data from a hex file (e.g., savitri_256.hex)
        $readmemh("image.hex", gray_in_raw);

        // Convert 16-bit raw data (assuming LSB 8-bits are 0, MSB 8-bits contain pixel) to 8-bit
        for (i=0;i<N_PIX;i=i+1) begin
            gray_in[i] = gray_in_raw[i][15:8]; // Assuming your raw image is MSB 8-bit wide
        end

        $display("Sample pixels (top-left): %d %d %d %d %d",
            gray_in[0], gray_in[1], gray_in[2],
            gray_in[3], gray_in[4]);

        // ── Sobel Convolution ──────────────────────────────
        for (r=0;r<IMG_H;r=r+1) begin
            for (c=0;c<IMG_W;c=c+1) begin

                // Reset accumulators for each pixel
                acc_gx_a = 0;
                acc_gy_a = 0;
                acc_gx_e = 0;
                acc_gy_e = 0;

                // Apply 3x3 convolution kernel
                for (k_idx=0;k_idx<9;k_idx=k_idx+1) begin

                    // Calculate neighborhood pixel coordinates with mirror padding
                    nr = mirror(r + row_off[k_idx], IMG_H);
                    nc = mirror(c + col_off[k_idx], IMG_W);
                    idx = nr*IMG_W + nc;

                    // Apply Gx kernel coefficient for current neighbor
                    do_mult(gray_in[idx], k_gx[k_idx], pa, pe);
                    acc_gx_a = acc_gx_a + pa;
                    acc_gx_e = acc_gx_e + pe;

                    // Apply Gy kernel coefficient for current neighbor
                    do_mult(gray_in[idx], k_gy[k_idx], pa, pe);
                    acc_gy_a = acc_gy_a + pa;
                    acc_gy_e = acc_gy_e + pe;
                end
                
                // Combine Gx and Gy gradients using Manhattan distance |Gx| + |Gy|
                // The kshift is 0, so no division. Direct clamping after sum of absolute values.
                gray_out_approx[r*IMG_W+c] = clamp8(abs32(acc_gx_a) + abs32(acc_gy_a));
                gray_out_exact [r*IMG_W+c] = clamp8(abs32(acc_gx_e) + abs32(acc_gy_e));
            end

            // Progress indicator
            if ((r % 32)==31)
                $display("Row %0d done", r+1);
        end

        // Save processed images to hex files
        $writememh("gray_approx16.hex", gray_out_approx);
        $writememh("gray_exact16.hex",  gray_out_exact);

        $display("=== Sobel Edge Detection DONE ===");
        $finish; // End simulation
    end
    function signed [31:0] abs32;
        input signed [31:0] x;
        begin
            abs32 = (x < 0) ? -x : x;
        end
    endfunction
endmodule */


module image_processor_multi_comparison;

    // ── Image parameters ────────────────────────────────────────────────────────
    parameter IMG_W     = 256;
    parameter IMG_H     = 256;
    parameter N_PIX     = IMG_W * IMG_H;

    // ── Four (WE_APPROX, WC_APPROX) combinations for the 16-bit multiplier ─────
    // These parameters are passed to the 'top' module instances.
    // Adjust these four pairs as needed for your analysis.
    parameter WE0 = 6;  parameter WC0 = 6;   // Combo 0: light approximation
    parameter WE1 = 6;  parameter WC1 = 9;   // Combo 1: medium approximation (similar to your original u_approx)
    parameter WE2 = 12; parameter WC2 = 12;  // Combo 2: heavy approximation
    parameter WE3 = 13; parameter WC3 = 14;  // Combo 3: very heavy approximation

    // ── Pixel memories ──────────────────────────────────────────────────────────
    reg [15:0] gray_in_raw      [0:N_PIX-1]; // Raw 16-bit data from hex file
    reg  [7:0] gray_in          [0:N_PIX-1]; // Processed 8-bit grayscale input
    reg  [7:0] gray_out_exact   [0:N_PIX-1]; // Exact output
    reg  [7:0] gray_out_approx0 [0:N_PIX-1]; // Approx output for combo 0
    reg  [7:0] gray_out_approx1 [0:N_PIX-1]; // Approx output for combo 1
    reg  [7:0] gray_out_approx2 [0:N_PIX-1]; // Approx output for combo 2
    reg  [7:0] gray_out_approx3 [0:N_PIX-1]; // Approx output for combo 3

    // ── Multiplier Interface (shared inputs for all DUTs) ──────────────────────
    reg  signed [15:0] mult_A; // Pixel value (8-bit to 16-bit signed)
    reg  signed [15:0] mult_B; // Kernel coefficient (integer to 16-bit signed)

    // ── Outputs from four top module instances + shared exact output ──────────
    wire signed [31:0] P_approx0_out, P_exact0_out;
    wire signed [31:0] P_approx1_out, P_exact1_out;
    wire signed [31:0] P_approx2_out, P_exact2_out;
    wire signed [31:0] P_approx3_out, P_exact3_out;

    // All exact outputs are identical, so we can use one common wire
    wire signed [31:0] P_exact_common = P_exact0_out;

    // ── Instantiate four 'top' modules for different approximations ──────────
    // Each 'top' module takes 16-bit signed inputs and gives 32-bit signed outputs.
    // Each also provides its own exact calculation for comparison (P_exactX_out).
    top #(.WE_APPROX(WE0), .WC_APPROX(WC0)) u0 (
        .A(mult_A), .B(mult_B), .P_approx(P_approx0_out), .P_exact(P_exact0_out)
    );
    top #(.WE_APPROX(WE1), .WC_APPROX(WC1)) u1 (
        .A(mult_A), .B(mult_B), .P_approx(P_approx1_out), .P_exact(P_exact1_out)
    );
    top #(.WE_APPROX(WE2), .WC_APPROX(WC2)) u2 (
        .A(mult_A), .B(mult_B), .P_approx(P_approx2_out), .P_exact(P_exact2_out)
    );
    top #(.WE_APPROX(WE3), .WC_APPROX(WC3)) u3 (
        .A(mult_A), .B(mult_B), .P_approx(P_approx3_out), .P_exact(P_exact3_out)
    );

    // ── Sobel Edge Detection Kernels ──────────────────────────────────────────
    // Coefficients for the Sobel filter (Gx and Gy)
    integer k_gx[0:8];  // Horizontal Sobel kernel
    integer k_gy[0:8];  // Vertical Sobel kernel

    initial begin
        // Sobel Gx Kernel (Horizontal Edge Detection)
        k_gx[0] = -1; k_gx[1] = 0; k_gx[2] = 1;
        k_gx[3] = -2; k_gx[4] = 0; k_gx[5] = 2;
        k_gx[6] = -1; k_gx[7] = 0; k_gx[8] = 1;

        // Sobel Gy Kernel (Vertical Edge Detection)
        k_gy[0] = -1; k_gy[1] = -2; k_gy[2] = -1;
        k_gy[3] = 0;  k_gy[4] = 0;  k_gy[5] = 0;
        k_gy[6] = 1;  k_gy[7] = 2;  k_gy[8] = 1;
    end

    // ── Offsets for 3x3 kernel ────────────────────────────────────────────────
    integer row_off [0:8];
    integer col_off [0:8];

    initial begin
        row_off[0]=-1; row_off[1]=-1; row_off[2]=-1;
        row_off[3]= 0; row_off[4]= 0; row_off[5]= 0;
        row_off[6]= 1; row_off[7]= 1; row_off[8]= 1;

        col_off[0]=-1; col_off[1]= 0; col_off[2]= 1;
        col_off[3]=-1; col_off[4]= 0; col_off[5]= 1;
        col_off[6]=-1; col_off[7]= 0; col_off[8]= 1;
    end

    // ── Clamp Function (8-bit output) ─────────────────────────────────────────
    function [7:0] clamp8;
        input signed [31:0] v; // Input can be 32-bit signed
        begin
            if (v < 0) clamp8 = 8'd0;
            else if (v > 255) clamp8 = 8'd255;
            else clamp8 = v[7:0];
        end
    endfunction

    // ── Mirror (Border Handling) Function ─────────────────────────────────────
    function integer mirror;
        input integer idx, dim;
        begin
            if (idx < 0) mirror = -idx - 1;       // Mirroring negative indices
            else if (idx >= dim) mirror = 2*dim - idx - 1; // Mirroring indices > dimension
            else mirror = idx;                     // Within bounds
        end
    endfunction

    // ── Absolute Value Function (32-bit signed) ───────────────────────────────
    function signed [31:0] abs32;
        input signed [31:0] x;
        begin
            abs32 = (x < 0) ? -x : x;
        end
    endfunction

    // ── Variables for Convolution and Gradient Combination ────────────────────
    integer r,c,i,k_idx;
    integer nr,nc,idx;
    reg  [7:0]  pix_val; // 8-bit current pixel value

    // Accumulators for Gx and Gy results for each approximation combo and exact
    // Sum of 9 products, max product (255 * 2) = 510. Max sum (9 * 510) = 4590.
    // This comfortably fits in a 32-bit signed integer.
    reg signed [31:0] acc_gx_a [0:3]; // Approximate Gx accumulators for combos 0-3
    reg signed [31:0] acc_gy_a [0:3]; // Approximate Gy accumulators for combos 0-3
    reg signed [31:0] acc_gx_e;       // Exact Gx accumulator
    reg signed [31:0] acc_gy_e;       // Exact Gy accumulator

    real t_start, t_end; // For timing statistics

    // ── MAIN Simulation Block ─────────────────────────────────────────────────
    initial begin
        $display("=====================================================");
        $display(" 16-bit Signed Approximate Multiplier Image Processor");
        $display(" Application: Sobel Edge Detection");
        $display("=====================================================");

        // Initialize multiplier inputs
        mult_A = 0;
        mult_B = 0;

        // ── Load image data ─────────────────────────────────────────────────────
        $display("Loading image from image.hex ...");
        $readmemh("keerthi_256.hex", gray_in_raw);

        // Convert 16-bit raw data to 8-bit grayscale pixels.
        // This handles cases where 8-bit data might be in MSB or LSB of 16-bit word.
        for (i=0;i<N_PIX;i=i+1) begin
            gray_in[i] = (gray_in_raw[i][15:8] != 8'h00) // If MSB is not zero, assume pixel is in MSB
                         ? gray_in_raw[i][15:8]
                         : gray_in_raw[i][7:0];          // Otherwise, assume pixel is in LSB
        end
        $display("Loaded %0d pixels.", N_PIX);
        $display("Sample pixels (top-left): %0d %0d %0d %0d %0d",
            gray_in[0], gray_in[1], gray_in[2],
            gray_in[3], gray_in[4]);


        t_start = $realtime; // Start timing the convolution

        // ── Sobel Convolution ──────────────────────────────────────────────────
        for (r=0;r<IMG_H;r=r+1) begin
            for (c=0;c<IMG_W;c=c+1) begin

                // Reset accumulators for each pixel
                for(i=0; i<4; i=i+1) begin
                    acc_gx_a[i] = 0;
                    acc_gy_a[i] = 0;
                end
                acc_gx_e = 0;
                acc_gy_e = 0;

                // Apply 3x3 convolution kernel
                for (k_idx=0;k_idx<9;k_idx=k_idx+1) begin

                    // Calculate neighborhood pixel coordinates with mirror padding
                    nr = mirror(r + row_off[k_idx], IMG_H);
                    nc = mirror(c + col_off[k_idx], IMG_W);
                    idx = nr*IMG_W + nc;
                    pix_val = gray_in[idx];

                    // Multiply for Gx
                    mult_A = $signed({8'b0, pix_val}); // Extend 8-bit unsigned pixel to 16-bit signed
                    mult_B = $signed(k_gx[k_idx]);     // Convert integer kernel coefficient to 16-bit signed
                    #1; // Allow multiplier propagation delay

                    // Accumulate Gx products for all instances
                    acc_gx_a[0] = acc_gx_a[0] + P_approx0_out;
                    acc_gx_a[1] = acc_gx_a[1] + P_approx1_out;
                    acc_gx_a[2] = acc_gx_a[2] + P_approx2_out;
                    acc_gx_a[3] = acc_gx_a[3] + P_approx3_out;
                    acc_gx_e    = acc_gx_e    + P_exact_common;

                    // Multiply for Gy
                    mult_B = $signed(k_gy[k_idx]); // Use Gy kernel coefficient
                    #1; // Allow multiplier propagation delay

                    // Accumulate Gy products for all instances
                    acc_gy_a[0] = acc_gy_a[0] + P_approx0_out;
                    acc_gy_a[1] = acc_gy_a[1] + P_approx1_out;
                    acc_gy_a[2] = acc_gy_a[2] + P_approx2_out;
                    acc_gy_a[3] = acc_gy_a[3] + P_approx3_out;
                    acc_gy_e    = acc_gy_e    + P_exact_common;
                end
                
                // Combine Gx and Gy gradients using Manhattan distance |Gx| + |Gy|
                // and clamp to 8-bit (0-255)
                gray_out_approx0[r*IMG_W+c] = clamp8(abs32(acc_gx_a[0]) + abs32(acc_gy_a[0]));
                gray_out_approx1[r*IMG_W+c] = clamp8(abs32(acc_gx_a[1]) + abs32(acc_gy_a[1]));
                gray_out_approx2[r*IMG_W+c] = clamp8(abs32(acc_gx_a[2]) + abs32(acc_gy_a[2]));
                gray_out_approx3[r*IMG_W+c] = clamp8(abs32(acc_gx_a[3]) + abs32(acc_gy_a[3]));
                gray_out_exact  [r*IMG_W+c] = clamp8(abs32(acc_gx_e)    + abs32(acc_gy_e));
            end

            // Progress indicator
            if ((r % 32)==31)
                $display("  Row %0d / %0d done", r+1, IMG_H);
        end

        t_end = $realtime; // End timing
        $display("\nConvolution done in %0.0f ns.", t_end - t_start);

        // ── Save processed images to hex files ──────────────────────────────────
        $writememh("gray_exact.hex", gray_out_exact);
        $display("Written: gray_exact.hex");

        $writememh("0.hex", gray_out_approx0);
        $display("Written: gray_approx_sobel_WE4_WC4.hex");
        
        $writememh("1.hex", gray_out_approx1);
        $display("Written: gray_approx_sobel_WE8_WC8.hex");
        
        $writememh("2.hex", gray_out_approx2);
        $display("Written: gray_approx_sobel_WE12_WC12.hex");
        
        $writememh("3.hex", gray_out_approx3);
        $display("Written: gray_approx_sobel_WE14_WC14.hex");
      
        $display("=====================================================");
        $finish; // End simulation
    end

endmodule
`timescale 1ns / 1ps

module image_processor;

    // ── Image parameters ────────────────────────────────────────────────────────
    parameter IMG_W     = 256;
    parameter IMG_H     = 256;
    parameter N_PIX     = IMG_W * IMG_H;
    parameter FILTER_ID = 2;   // 0-9: which filter to apply

    // ── Four (WE, WC) combinations ──────────────────────────────────────────────
    // Adjust these four pairs to whatever you want to compare.
    parameter WE0 = 3;  parameter WC0 = 3;   // combo 0: light approx
    parameter WE1 = 3;  parameter WC1 = 6;   // combo 1: medium approx
    parameter WE2 = 5;  parameter WC2 = 6;  // combo 2: heavy approx
    parameter WE3 = 6; parameter WC3 = 7;  // combo 3: very heavy approx

    // ── Pixel memories ──────────────────────────────────────────────────────────
    reg [15:0] gray_in_raw      [0:N_PIX-1];
    reg  [7:0] gray_in          [0:N_PIX-1];
    reg  [7:0] gray_out_exact   [0:N_PIX-1];
    reg  [7:0] gray_out_approx0 [0:N_PIX-1];
    reg  [7:0] gray_out_approx1 [0:N_PIX-1];
    reg  [7:0] gray_out_approx2 [0:N_PIX-1];
    reg  [7:0] gray_out_approx3 [0:N_PIX-1];

    // ── DUT signals - one set per approx combo + one exact ─────────────────────
    reg  [7:0]  mult_A, mult_B;

    wire [15:0] P_exact_out;   // shared exact output from any instance (all identical)

    wire [15:0] P_approx0, P_exact0;
    wire [15:0] P_approx1, P_exact1;
    wire [15:0] P_approx2, P_exact2;
    wire [15:0] P_approx3, P_exact3;

    // Four top instances, one per (WE, WC) combination.
    // All share mult_A / mult_B; exact outputs are the same for all.
    top #(.WE_APPROX(WE0), .WC_APPROX(WC0)) u0 (.A(mult_A),.B(mult_B),.P_approx(P_approx0),.P_exact(P_exact0));
    top #(.WE_APPROX(WE1), .WC_APPROX(WC1)) u1 (.A(mult_A),.B(mult_B),.P_approx(P_approx1),.P_exact(P_exact1));
    top #(.WE_APPROX(WE2), .WC_APPROX(WC2)) u2 (.A(mult_A),.B(mult_B),.P_approx(P_approx2),.P_exact(P_exact2));
    top #(.WE_APPROX(WE3), .WC_APPROX(WC3)) u3 (.A(mult_A),.B(mult_B),.P_approx(P_approx3),.P_exact(P_exact3));

    assign P_exact_out = P_exact0;   // all exact outputs are identical

    // ── Kernel storage ──────────────────────────────────────────────────────────
    integer kcoeff [0:9][0:8];
    integer kdiv   [0:9];
    integer kbias  [0:9];

    initial begin
        // Filter 0: Gaussian Blur  [1,2,1;2,4,2;1,2,1]/16
        kcoeff[0][0]=1; kcoeff[0][1]=2; kcoeff[0][2]=1;
        kcoeff[0][3]=2; kcoeff[0][4]=4; kcoeff[0][5]=2;
        kcoeff[0][6]=1; kcoeff[0][7]=2; kcoeff[0][8]=1;
        kdiv[0]=16; kbias[0]=0;

        // Filter 1: Box Blur  [1,1,1;1,1,1;1,1,1]/8
        kcoeff[1][0]=1; kcoeff[1][1]=1; kcoeff[1][2]=1;
        kcoeff[1][3]=1; kcoeff[1][4]=1; kcoeff[1][5]=1;
        kcoeff[1][6]=1; kcoeff[1][7]=1; kcoeff[1][8]=1;
        kdiv[1]=8; kbias[1]=0;

        // Filter 2: Sharpen  [0,-1,0;-1,5,-1;0,-1,0]/1
        kcoeff[2][0]=0;  kcoeff[2][1]=-1; kcoeff[2][2]=0;
        kcoeff[2][3]=-1; kcoeff[2][4]=5;  kcoeff[2][5]=-1;
        kcoeff[2][6]=0;  kcoeff[2][7]=-1; kcoeff[2][8]=0;
        kdiv[2]=1; kbias[2]=0;

        // Filter 3: Soft Sharpen  [0,-1,0;-1,9,-1;0,-1,0]/5
        kcoeff[3][0]=0;  kcoeff[3][1]=-1; kcoeff[3][2]=0;
        kcoeff[3][3]=-1; kcoeff[3][4]=9;  kcoeff[3][5]=-1;
        kcoeff[3][6]=0;  kcoeff[3][7]=-1; kcoeff[3][8]=0;
        kdiv[3]=5; kbias[3]=0;

        // Filter 4: Unsharp Mask  [-1,-2,-1;-2,12,-2;-1,-2,-1]/8
        kcoeff[4][0]=-1; kcoeff[4][1]=-2; kcoeff[4][2]=-1;
        kcoeff[4][3]=-2; kcoeff[4][4]=12; kcoeff[4][5]=-2;
        kcoeff[4][6]=-1; kcoeff[4][7]=-2; kcoeff[4][8]=-1;
        kdiv[4]=8; kbias[4]=0;

        // Filter 5: Local Contrast  [-1,-1,-1;-1,9,-1;-1,-1,-1]/9
        kcoeff[5][0]=-1; kcoeff[5][1]=-1; kcoeff[5][2]=-1;
        kcoeff[5][3]=-1; kcoeff[5][4]=9;  kcoeff[5][5]=-1;
        kcoeff[5][6]=-1; kcoeff[5][7]=-1; kcoeff[5][8]=-1;
        kdiv[5]=9; kbias[5]=0;

        // Filter 6: Sobel-X  [1,0,-1;2,0,-2;1,0,-1]/4
        kcoeff[6][0]=1; kcoeff[6][1]=0; kcoeff[6][2]=-1;
        kcoeff[6][3]=2; kcoeff[6][4]=0; kcoeff[6][5]=-2;
        kcoeff[6][6]=1; kcoeff[6][7]=0; kcoeff[6][8]=-1;
        kdiv[6]=4; kbias[6]=0;

        // Filter 7: Emboss  [-2,-1,0;-1,1,1;0,1,2]/2 + 128
        kcoeff[7][0]=-2; kcoeff[7][1]=-1; kcoeff[7][2]=0;
        kcoeff[7][3]=-1; kcoeff[7][4]=1;  kcoeff[7][5]=1;
        kcoeff[7][6]=0;  kcoeff[7][7]=1;  kcoeff[7][8]=2;
        kdiv[7]=2; kbias[7]=128;

        // Filter 8: Soft Glow  [1,2,1;2,52,2;1,2,1]/64
        kcoeff[8][0]=1; kcoeff[8][1]=2;  kcoeff[8][2]=1;
        kcoeff[8][3]=2; kcoeff[8][4]=52; kcoeff[8][5]=2;
        kcoeff[8][6]=1; kcoeff[8][7]=2;  kcoeff[8][8]=1;
        kdiv[8]=64; kbias[8]=0;

        // Filter 9: Cross Blur  [0,1,0;1,1,1;0,1,0]/5
        kcoeff[9][0]=0; kcoeff[9][1]=1; kcoeff[9][2]=0;
        kcoeff[9][3]=1; kcoeff[9][4]=1; kcoeff[9][5]=1;
        kcoeff[9][6]=0; kcoeff[9][7]=1; kcoeff[9][8]=0;
        kdiv[9]=5; kbias[9]=0;
    end

    // ── Mirror-pad boundary helper ───────────────────────────────────────────────
    function integer mirror_idx;
        input integer idx, dim;
        begin
            if      (idx < 0)    mirror_idx = -idx - 1;
            else if (idx >= dim) mirror_idx = 2*dim - idx - 1;
            else                 mirror_idx = idx;
        end
    endfunction

    // ── 8-bit clamp ──────────────────────────────────────────────────────────────
    function [7:0] clamp8;
        input integer v;
        begin
            if      (v < 0)   clamp8 = 8'd0;
            else if (v > 255) clamp8 = 8'd255;
            else              clamp8 = v[7:0];
        end
    endfunction

    // ── 3×3 neighbourhood offsets ────────────────────────────────────────────────
    integer row_off [0:8];
    integer col_off [0:8];
    initial begin
        row_off[0]=-1; row_off[1]=-1; row_off[2]=-1;
        row_off[3]= 0; row_off[4]= 0; row_off[5]= 0;
        row_off[6]=+1; row_off[7]=+1; row_off[8]=+1;
        col_off[0]=-1; col_off[1]= 0; col_off[2]=+1;
        col_off[3]=-1; col_off[4]= 0; col_off[5]=+1;
        col_off[6]=-1; col_off[7]= 0; col_off[8]=+1;
    end

    // ── Variables ────────────────────────────────────────────────────────────────
    integer r, c, k, i, combo;
    integer neigh_r, neigh_c, pix_idx;
    integer coeff, abs_coeff;
    // accumulators: [combo] 0-3 approx, 4 = exact
    integer acc_a [0:3];
    integer acc_e;
    real    t_start, t_end;
    integer diff, diff_count, max_diff;
    integer sum_a [0:3], sum_e_stat;
    integer max_a [0:3], min_a [0:3], max_e_stat, min_e_stat;
    reg [15:0] pa [0:3];   // approx products for four combos
    reg [15:0] pe;          // exact product (same for all)
    reg [7:0]  pix_val;
    reg [127:0] fname;

    // ── MAIN ─────────────────────────────────────────────────────────────────────
    initial begin
        $display("=====================================================");
        $display(" 8-bit Approximate Booth Multiplier Image Processor");
        $display(" Filter ID = %0d", FILTER_ID);
        $display("=====================================================");

        // ── Load image ──────────────────────────────────────────────────────────
        $display("Loading image from savitri_256.hex ...");
        $readmemh("i4.hex", gray_in_raw);
        for (i = 0; i < N_PIX; i = i + 1)
            gray_in[i] = (gray_in_raw[i][15:8] != 8'h00)
                         ? gray_in_raw[i][15:8]
                         : gray_in_raw[i][7:0];
        $display("Loaded %0d pixels.", N_PIX);
        $display("Kernel  [ %3d %3d %3d ; %3d %3d %3d ; %3d %3d %3d ] / %0d  bias=%0d",
            kcoeff[FILTER_ID][0], kcoeff[FILTER_ID][1], kcoeff[FILTER_ID][2],
            kcoeff[FILTER_ID][3], kcoeff[FILTER_ID][4], kcoeff[FILTER_ID][5],
            kcoeff[FILTER_ID][6], kcoeff[FILTER_ID][7], kcoeff[FILTER_ID][8],
            kdiv[FILTER_ID], kbias[FILTER_ID]);


        t_start = $realtime;

        for (r = 0; r < IMG_H; r = r + 1) begin
            for (c = 0; c < IMG_W; c = c + 1) begin

                // Clear accumulators
                acc_a[0]=0; acc_a[1]=0; acc_a[2]=0; acc_a[3]=0; acc_e=0;

                for (k = 0; k < 9; k = k + 1) begin
                    coeff = kcoeff[FILTER_ID][k];
                    if (coeff != 0) begin
                        neigh_r = mirror_idx(r + row_off[k], IMG_H);
                        neigh_c = mirror_idx(c + col_off[k], IMG_W);
                        pix_idx = neigh_r * IMG_W + neigh_c;
                        pix_val = gray_in[pix_idx];
                        abs_coeff = (coeff < 0) ? -coeff : coeff;

                        // Drive DUT - all four instances share mult_A, mult_B
                        mult_A = pix_val;
                        mult_B = abs_coeff[7:0];
                        #1;

                        // Sample all outputs
                        pa[0] = P_approx0;
                        pa[1] = P_approx1;
                        pa[2] = P_approx2;
                        pa[3] = P_approx3;
                        pe    = P_exact_out;

                        // Accumulate with sign
                        if (coeff > 0) begin
                            acc_a[0] = acc_a[0] + pa[0];
                            acc_a[1] = acc_a[1] + pa[1];
                            acc_a[2] = acc_a[2] + pa[2];
                            acc_a[3] = acc_a[3] + pa[3];
                            acc_e    = acc_e    + pe;
                        end else begin
                            acc_a[0] = acc_a[0] - pa[0];
                            acc_a[1] = acc_a[1] - pa[1];
                            acc_a[2] = acc_a[2] - pa[2];
                            acc_a[3] = acc_a[3] - pa[3];
                            acc_e    = acc_e    - pe;
                        end
                    end
                end

                // Normalise + bias + clamp
                gray_out_exact  [r*IMG_W+c] = clamp8(acc_e    / kdiv[FILTER_ID] + kbias[FILTER_ID]);
                gray_out_approx0[r*IMG_W+c] = clamp8(acc_a[0] / kdiv[FILTER_ID] + kbias[FILTER_ID]);
                gray_out_approx1[r*IMG_W+c] = clamp8(acc_a[1] / kdiv[FILTER_ID] + kbias[FILTER_ID]);
                gray_out_approx2[r*IMG_W+c] = clamp8(acc_a[2] / kdiv[FILTER_ID] + kbias[FILTER_ID]);
                gray_out_approx3[r*IMG_W+c] = clamp8(acc_a[3] / kdiv[FILTER_ID] + kbias[FILTER_ID]);
            end

            if ((r % 32) == 31)
                $display("  Row %0d / %0d done", r+1, IMG_H);
        end

        t_end = $realtime;
        $display("\nConvolution done in %0.0f ns.", t_end - t_start);

        // ── Write exact output (once) ────────────────────────────────────────
        $writememh("gray_exact.hex", gray_out_exact);
        $display("Written: gray_exact.hex");

        // ── Write one approx hex per combo ───────────────────────────────────
        $writememh("0.hex", gray_out_approx0);
        $display("Written: gray_approx_WE03_WC06.hex  (WE=%0d WC=%0d)", WE0, WC0);
        $writememh("1.hex", gray_out_approx1);
        $display("Written: gray_approx_WE06_WC08.hex  (WE=%0d WC=%0d)", WE1, WC1);
        $writememh("2.hex", gray_out_approx2);
        $display("Written: gray_approx_WE09_WC10.hex  (WE=%0d WC=%0d)", WE2, WC2);
        $writememh("3.hex", gray_out_approx3);
        $display("Written: gray_approx_WE11_WC12.hex  (WE=%0d WC=%0d)", WE3, WC3);

        // ── Statistics for each combo vs exact ────────────────────────────────
        $display("\n=====================================================");
        $display(" STATISTICS  (Filter %0d)", FILTER_ID);
        $display("=====================================================");

        // Exact stats
        begin : exact_stats
            integer s, mn, mx;
            s=0; mn=255; mx=0;
            for (i=0; i<N_PIX; i=i+1) begin
                s  = s  + gray_out_exact[i];
                if (gray_out_exact[i] > mx) mx = gray_out_exact[i];
                if (gray_out_exact[i] < mn) mn = gray_out_exact[i];
            end
            $display(" Exact:  mean=%0d  min=%0d  max=%0d", s/N_PIX, mn, mx);
        end

        // Approx combo 0
        begin : stats0
            integer s, mn, mx, dc, md, d;
            s=0; mn=255; mx=0; dc=0; md=0;
            for (i=0; i<N_PIX; i=i+1) begin
                s  = s  + gray_out_approx0[i];
                if (gray_out_approx0[i] > mx) mx = gray_out_approx0[i];
                if (gray_out_approx0[i] < mn) mn = gray_out_approx0[i];
                d = (gray_out_approx0[i] > gray_out_exact[i])
                    ? gray_out_approx0[i] - gray_out_exact[i]
                    : gray_out_exact[i]   - gray_out_approx0[i];
                if (d > 0) dc = dc + 1;
                if (d > md) md = d;
            end
            $display(" WE=%2d WC=%2d: mean=%0d  min=%0d  max=%0d  |  diff_pix=%0d  max_diff=%0d",
                     WE0, WC0, s/N_PIX, mn, mx, dc, md);
        end

        begin : stats1
            integer s, mn, mx, dc, md, d;
            s=0; mn=255; mx=0; dc=0; md=0;
            for (i=0; i<N_PIX; i=i+1) begin
                s  = s  + gray_out_approx1[i];
                if (gray_out_approx1[i] > mx) mx = gray_out_approx1[i];
                if (gray_out_approx1[i] < mn) mn = gray_out_approx1[i];
                d = (gray_out_approx1[i] > gray_out_exact[i])
                    ? gray_out_approx1[i] - gray_out_exact[i]
                    : gray_out_exact[i]   - gray_out_approx1[i];
                if (d > 0) dc = dc + 1;
                if (d > md) md = d;
            end
            $display(" WE=%2d WC=%2d: mean=%0d  min=%0d  max=%0d  |  diff_pix=%0d  max_diff=%0d",
                     WE1, WC1, s/N_PIX, mn, mx, dc, md);
        end

        begin : stats2
            integer s, mn, mx, dc, md, d;
            s=0; mn=255; mx=0; dc=0; md=0;
            for (i=0; i<N_PIX; i=i+1) begin
                s  = s  + gray_out_approx2[i];
                if (gray_out_approx2[i] > mx) mx = gray_out_approx2[i];
                if (gray_out_approx2[i] < mn) mn = gray_out_approx2[i];
                d = (gray_out_approx2[i] > gray_out_exact[i])
                    ? gray_out_approx2[i] - gray_out_exact[i]
                    : gray_out_exact[i]   - gray_out_approx2[i];
                if (d > 0) dc = dc + 1;
                if (d > md) md = d;
            end
            $display(" WE=%2d WC=%2d: mean=%0d  min=%0d  max=%0d  |  diff_pix=%0d  max_diff=%0d",
                     WE2, WC2, s/N_PIX, mn, mx, dc, md);
        end

        begin : stats3
            integer s, mn, mx, dc, md, d;
            s=0; mn=255; mx=0; dc=0; md=0;
            for (i=0; i<N_PIX; i=i+1) begin
                s  = s  + gray_out_approx3[i];
                if (gray_out_approx3[i] > mx) mx = gray_out_approx3[i];
                if (gray_out_approx3[i] < mn) mn = gray_out_approx3[i];
                d = (gray_out_approx3[i] > gray_out_exact[i])
                    ? gray_out_approx3[i] - gray_out_exact[i]
                    : gray_out_exact[i]   - gray_out_approx3[i];
                if (d > 0) dc = dc + 1;
                if (d > md) md = d;
            end
            $display(" WE=%2d WC=%2d: mean=%0d  min=%0d  max=%0d  |  diff_pix=%0d  max_diff=%0d",
                     WE3, WC3, s/N_PIX, mn, mx, dc, md);
        end

        $display("=====================================================");
        $finish;
    end

endmodule
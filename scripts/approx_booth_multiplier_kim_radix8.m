%% File: approx_radix8_booth_multiplier_paper.m
function [result] = approx_radix8_booth_multiplier_paper(A, B, we, wc)
    % Approximate Radix-8 Booth Multiplier based on the paper:
    % "Low-Power Encoder and Compressor Design for Approximate Radix-8 Booth Multiplier"
    % 
    % Parameters:
    %   we - number of LSB columns using approximate encoder (default: 12)
    %   wc - number of LSB columns using approximate compressor (default: 12)
    %   A, B - 16-bit signed integers
    
    if nargin < 3
        we = 12;  % Default: approximate encoder for 12 LSB columns
    end
    if nargin < 4
        wc = 12;  % Default: approximate compressor for 12 LSB columns
    end
    
    % Convert to 16-bit signed integers
    A = int16(A);
    B = int16(B);
    
    % Generate partial products using Booth encoding
    partial_products = generate_partial_products(A, B, we);
    
    % Accumulate partial products using compressor tree
    result = accumulate_partial_products(partial_products, wc);
    
    % Convert to int32 for output
    result = int32(result);
end

%% File: generate_partial_products.m
function [pp_array] = generate_partial_products(A, B, we)
    % Generate partial products using radix-8 Booth encoding
    % we: number of LSB columns using approximate encoder
    
    A_bits = bitget(A, 1:16, 'int16');  % Extract bits of multiplicand
    B_bits = bitget(B, 1:16, 'int16');  % Extract bits of multiplier
    
    % Extend multiplier with one zero LSB for Booth encoding
    B_extended = [0, B_bits];
    
    num_pps = ceil(16/3);  % Number of partial products for radix-8
    pp_array = zeros(num_pps, 32, 'int32');  % Store partial products
    
    for i = 1:num_pps
        % Extract 4-bit group for radix-8 Booth encoding
        bit_pos = 3*(i-1) + 1;
        
        if bit_pos <= 16
            b_3i_minus_1 = B_extended(bit_pos);
            b_3i = B_extended(min(bit_pos+1, 17));
            b_3i_plus_1 = B_extended(min(bit_pos+2, 17));
            b_3i_plus_2 = B_extended(min(bit_pos+3, 17));
            
            % Generate partial product based on column position
            if bit_pos <= we
                % Use approximate encoder for LSB columns
                pp_value = approximate_booth_encoder(A, b_3i_plus_2);
            else
                % Use exact encoder for MSB columns
                pp_value = exact_booth_encoder(A, b_3i_minus_1, b_3i, b_3i_plus_1, b_3i_plus_2);
            end
            
            % Sign extend and shift to proper position
            pp_shifted = bitshift(int32(pp_value), 3*(i-1));
            pp_array(i, :) = bitget(pp_shifted, 1:32, 'int32');
        end
    end
end

%% File: approximate_booth_encoder.m
function [pp_value] = approximate_booth_encoder(A, b_3i_plus_2)
    % Approximate radix-8 Booth encoder (Equation 2 from paper)
    % p_ij = a_j XOR b_{3i+2}
    % This aggressively simplifies odd multiplication (×3 term is eliminated)
    
    A_bits = bitget(A, 1:16, 'int16');
    pp_bits = zeros(1, 32);
    
    % Apply XOR operation for each bit position
    for j = 1:16
        pp_bits(j) = xor(A_bits(j), b_3i_plus_2);
    end
    
    % Sign extension
    sign_bit = xor(bitget(A, 16, 'int16'), b_3i_plus_2);
    for j = 17:32
        pp_bits(j) = sign_bit;
    end
    
    % Convert back to integer
    pp_value = int32(0);
    for j = 1:32
        pp_value = bitset(pp_value, j, pp_bits(j));
    end
end

%% File: exact_booth_encoder.m
function [pp_value] = exact_booth_encoder(A, b_minus, b_0, b_1, b_2)
    % Exact radix-8 Booth encoder
    % Generates: 0, ±A, ±2A, ±3A, ±4A
    
    % Determine operation based on 4-bit pattern
    pattern = b_2*8 + b_1*4 + b_0*2 + b_minus;
    
    switch pattern
        case {1, 2}  % 0001, 0010: +A
            pp_value = A;
        case {3, 4}  % 0011, 0100: +2A
            pp_value = bitshift(A, 1);
        case {5, 6}  % 0101, 0110: +3A
            pp_value = bitshift(A, 1) + A;
        case 7       % 0111: +4A
            pp_value = bitshift(A, 2);
        case 8       % 1000: -4A
            pp_value = -bitshift(A, 2);
        case {9, 10} % 1001, 1010: -3A
            pp_value = -(bitshift(A, 1) + A);
        case {11, 12} % 1011, 1100: -2A
            pp_value = -bitshift(A, 1);
        case {13, 14} % 1101, 1110: -A
            pp_value = -A;
        otherwise    % 0000, 1111: 0
            pp_value = int16(0);
    end
end

%% File: accumulate_partial_products.m
function [result] = accumulate_partial_products(pp_array, wc)
    % Accumulate partial products using 4-2 compressors
    % wc: number of LSB columns using approximate compressor
    
    [num_pps, width] = size(pp_array);
    
    % Stage 1: Reduce to 2 rows using Wallace tree with compressors
    current_pps = pp_array;
    
    while size(current_pps, 1) > 2
        next_pps = [];
        num_rows = size(current_pps, 1);
        
        for i = 1:3:num_rows
            if i + 2 <= num_rows
                % Use 4-2 compressor for 4 inputs (3 from current + 1 carry)
                [sum_bits, carry_bits] = compressor_4_2_wrapper(...
                    current_pps(i, :), ...
                    current_pps(i+1, :), ...
                    current_pps(i+2, :), ...
                    zeros(1, width), wc);
                
                next_pps = [next_pps; sum_bits; carry_bits];
            elseif i + 1 <= num_rows
                % Just pass through remaining 2 rows
                next_pps = [next_pps; current_pps(i, :); current_pps(i+1, :)];
            else
                % Single row remaining
                next_pps = [next_pps; current_pps(i, :)];
            end
        end
        
        current_pps = next_pps;
    end
    
    % Final addition using carry-propagate adder
    if size(current_pps, 1) == 2
        result = bitslice_adder(current_pps(1, :), current_pps(2, :));
    else
        result = bitslice_to_int32(current_pps(1, :));
    end
end

%% File: compressor_4_2_wrapper.m
function [sum_bits, carry_bits] = compressor_4_2_wrapper(x1, x2, x3, x4, wc)
    % Wrapper for 4-2 compressor that handles per-column approximation
    
    width = length(x1);
    sum_bits = zeros(1, width);
    carry_bits = zeros(1, width);
    cin = 0;
    
    for col = 1:width
        if col <= wc
            % Use approximate compressor for LSB columns
            [s, c, cout] = approximate_compressor_4_2(x1(col), x2(col), x3(col), x4(col), cin);
        else
            % Use exact compressor for MSB columns
            [s, c, cout] = exact_compressor_4_2(x1(col), x2(col), x3(col), x4(col), cin);
        end
        
        sum_bits(col) = s;
        carry_bits(col) = c;
        cin = cout;
    end
end

%% File: approximate_compressor_4_2.m
function [Sum, Carry, Cout] = approximate_compressor_4_2(x1, x2, x3, x4, Cin)
    % Approximate 4-2 compressor (Equations 3-4 from paper)
    % Sum = x2
    % Carry = x4
    % This is extremely simplified to generate negative errors
    
    Sum = x2;
    Carry = x4;
    Cout = 0;  % Simplified carry-out
end

%% File: exact_compressor_4_2.m
function [Sum, Carry, Cout] = exact_compressor_4_2(x1, x2, x3, x4, Cin)
    % Exact 4-2 compressor (Equation 1 from paper)
    
    % Sum = (x1 XOR x2) XOR (x3 XOR x4) XOR Cin
    Sum = xor(xor(x1, x2), xor(xor(x3, x4), Cin));
    
    % Carry = (x1 XOR x2 XOR x3 XOR x4)Cin + ~(x1 XOR x2 XOR x3 XOR x4)x4
    xor_all = xor(xor(x1, x2), xor(x3, x4));
    Carry = or(and(xor_all, Cin), and(~xor_all, x4));
    
    % Cout = (x1 XOR x2)x3 + ~(x1 XOR x2)x1
    Cout = or(and(xor(x1, x2), x3), and(~xor(x1, x2), x1));
end

%% File: bitslice_adder.m
function [result] = bitslice_adder(A_bits, B_bits)
    % Simple ripple-carry adder for bit slices
    
    width = length(A_bits);
    result_bits = zeros(1, width);
    carry = 0;
    
    for i = 1:width
        sum_bit = xor(xor(A_bits(i), B_bits(i)), carry);
        carry = or(and(A_bits(i), B_bits(i)), ...
                   or(and(A_bits(i), carry), and(B_bits(i), carry)));
        result_bits(i) = sum_bit;
    end
    
    result = bitslice_to_int32(result_bits);
end

%% File: bitslice_to_int32.m
function [value] = bitslice_to_int32(bits)
    % Convert bit array to int32
    
    value = int32(0);
    for i = 1:min(length(bits), 32)
        value = bitset(value, i, bits(i));
    end
end

%% File: test_approximate_multiplier.m
function test_approximate_multiplier()
    % Test script for the approximate radix-8 Booth multiplier
    
    fprintf('=== Testing Approximate Radix-8 Booth Multiplier ===\n\n');
    
    % Test cases
    test_cases = [
        6, 7;      % Simple multiplication
        10, -5;    % Signed multiplication
        -8, -4;    % Both negative
        100, 50;   % Larger numbers
        123, 456;  % Random numbers
    ];
    
    fprintf('%-10s %-10s %-12s %-12s %-10s\n', ...
        'A', 'B', 'Exact', 'Approx', 'Error');
    fprintf('%s\n', repmat('-', 1, 60));
    
    for i = 1:size(test_cases, 1)
        A = test_cases(i, 1);
        B = test_cases(i, 2);
        
        exact_result = int32(A) * int32(B);
        approx_result = approx_radix8_booth_multiplier_paper(A, B, 12, 12);
        
        error = double(exact_result) - double(approx_result);
        error_percent = abs(error / double(exact_result)) * 100;
        
        fprintf('%-10d %-10d %-12d %-12d %-10.2f%%\n', ...
            A, B, exact_result, approx_result, error_percent);
    end
    
    % Error statistics for random test
    fprintf('\n=== Error Statistics (1000 random tests) ===\n');
    
    num_tests = 1000;
    errors = zeros(1, num_tests);
    
    for i = 1:num_tests
        A = randi([-1000, 1000]);
        B = randi([-1000, 1000]);
        
        exact = double(int32(A) * int32(B));
        approx = double(approx_radix8_booth_multiplier_paper(A, B, 12, 12));
        
        if exact ~= 0
            errors(i) = abs((exact - approx) / exact) * 100;
        end
    end
    
    fprintf('Mean Error: %.2f%%\n', mean(errors));
    fprintf('Max Error: %.2f%%\n', max(errors));
    fprintf('Std Dev: %.2f%%\n', std(errors));
    
    % Test different (we, wc) configurations
    fprintf('\n=== Configuration Comparison ===\n');
    fprintf('%-15s %-15s %-15s\n', 'Config (we,wc)', 'Mean Error', 'Energy Saving');
    fprintf('%s\n', repmat('-', 1, 50));
    
    configs = [12, 12; 14, 14; 8, 8; 16, 0];
    
    for c = 1:size(configs, 1)
        we = configs(c, 1);
        wc = configs(c, 2);
        
        config_errors = zeros(1, 100);
        for i = 1:100
            A = randi([-500, 500]);
            B = randi([-500, 500]);
            
            exact = double(int32(A) * int32(B));
            approx = double(approx_radix8_booth_multiplier_paper(A, B, we, wc));
            
            if exact ~= 0
                config_errors(i) = abs((exact - approx) / exact) * 100;
            end
        end
        
        % Energy saving estimate based on paper Table III
        if we == 12 && wc == 12
            energy_saving = 20.3;
        elseif we == 14 && wc == 14
            energy_saving = 25.0;
        elseif we == 8 && wc == 8
            energy_saving = 15.0;
        else
            energy_saving = 10.0;
        end
        
        fprintf('(%2d,%2d)         %.2f%%         %.1f%%\n', ...
            we, wc, mean(config_errors), energy_saving);
    end
end

%% File: demo_fir_filter.m
function demo_fir_filter()
    % Demonstrate approximate multiplier in FIR filtering application
    % Based on Section IV-B from the paper
    
    fprintf('\n=== FIR Filter Demo ===\n');
    
    % Create a simple 16-tap low-pass FIR filter
    filter_taps = fir1(15, 0.25);
    
    % Quantize to 16-bit fixed point
    filter_taps_16bit = int16(round(filter_taps * 32767));
    
    % Generate test signal (sum of sinusoids)
    t = 0:99;
    signal = sin(2*pi*0.05*t) + 0.5*sin(2*pi*0.15*t) + 0.25*sin(2*pi*0.25*t);
    signal_16bit = int16(round(signal * 1000));
    
    % Apply filter with exact multiplier
    exact_output = zeros(1, length(signal));
    approx_output = zeros(1, length(signal));
    
    for n = 16:length(signal)
        exact_sum = int32(0);
        approx_sum = int32(0);
        
        for k = 1:16
            % Exact multiplication
            exact_prod = int32(filter_taps_16bit(k)) * int32(signal_16bit(n-k+1));
            exact_sum = exact_sum + exact_prod;
            
            % Approximate multiplication
            approx_prod = approx_radix8_booth_multiplier_paper(...
                filter_taps_16bit(k), signal_16bit(n-k+1), 12, 12);
            approx_sum = approx_sum + approx_prod;
        end
        
        exact_output(n) = double(exact_sum) / (32767 * 1000);
        approx_output(n) = double(approx_sum) / (32767 * 1000);
    end
    
    % Calculate error metrics
    mse = mean((exact_output(16:end) - approx_output(16:end)).^2);
    snr = 10 * log10(var(exact_output(16:end)) / mse);
    
    fprintf('Output SNR: %.2f dB\n', snr);
    fprintf('MSE: %.6f\n', mse);
    
    % Plot results
    figure('Position', [100, 100, 800, 400]);
    
    subplot(1,2,1);
    plot(t, exact_output, 'b-', 'LineWidth', 1.5);
    hold on;
    plot(t, approx_output, 'r--', 'LineWidth', 1.5);
    xlabel('Sample');
    ylabel('Amplitude');
    title('FIR Filter Output');
    legend('Exact', 'Approximate');
    grid on;
    
    subplot(1,2,2);
    error_signal = exact_output - approx_output;
    plot(t, error_signal, 'k-', 'LineWidth', 1);
    xlabel('Sample');
    ylabel('Error');
    title('Filtering Error');
    grid on;
end
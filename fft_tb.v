// =============================================================================
//  TESTBENCH
//
//  All values shown in decimal Q(2,6) bits (integer representation).
//  To convert to real: divide by 64.
//  To convert from real to Q(2,6): multiply by 64 and round (must be in [-128,127]).
//
//  Three test cases:
//
//  TEST 1 -- Impulse  x[0] = 1.0  (bits=64), rest = 0
//    Expected: X[k] = 1.0 for all k  (output bits = 64 in Q5.6)
//
//  TEST 2 -- Ramp  x[n] = (n+1)/8  (bits = n+1  for n=0..7)
//    Values: 1/8, 2/8, ..., 8/8  all within Q(2,6) range.
//    Reference DFT (exact Q-arithmetic):
//      X[0] = 36/64  = 0.5625  -> bits = 36
//      X[1] = (-4 + 9j)/64     -> bits = (-4, 9)
//      X[2] = (-4 + 4j)/64     -> bits = (-4, 4)
//      X[3] = (-4 + 1j)/64     -> bits = (-4, 1)
//      X[4] = -4/64            -> bits = (-4, 0)
//      X[5] = (-4 - 1j)/64     -> bits = (-4,-1)
//      X[6] = (-4 - 4j)/64     -> bits = (-4,-4)
//      X[7] = (-4 - 9j)/64     -> bits = (-4,-9)
//
//  TEST 3 -- Cosine at k=1  x[n] = round(cos(2*pi*n/8) * 64) / 64
//    x bits: [64, 45, 0, -45, -64, -45, 0, 45]  (all in Q(2,6) range)
//    Expected: X[1] ~= 2.0 (bits ~128), X[7] ~= 2.0 (bits ~128), rest ~= 0
//    (sum of two unit-amp cosines contributes 2*N/2 = N = 8... actually amplitude 1
//     split into positive and negative freq bins: each gets N/2 * amplitude = 4 * 1 = 4
//     but twiddle approx adds 1-2 bit error -> expect ~128 in Q5.6)
// =============================================================================
module tb_fft8_q26;

    reg        clk=0, rst_n=0;
    always #5  clk=~clk;   // 10 ns clock period

    reg              valid_in=0;
    reg signed [7:0] in_real=0, in_imag=0;
    wire             valid_out;
    wire signed [10:0] o0r,o0i,o1r,o1i,o2r,o2i,o3r,o3i;
    wire signed [10:0] o4r,o4i,o5r,o5i,o6r,o6i,o7r,o7i;

    fft8_q26 dut (
        .clk(clk), .rst_n(rst_n),
        .valid_in(valid_in), .in_real(in_real), .in_imag(in_imag),
        .valid_out(valid_out),
        .out0r(o0r),.out0i(o0i), .out1r(o1r),.out1i(o1i),
        .out2r(o2r),.out2i(o2i), .out3r(o3r),.out3i(o3i),
        .out4r(o4r),.out4i(o4i), .out5r(o5r),.out5i(o5i),
        .out6r(o6r),.out6i(o6i), .out7r(o7r),.out7i(o7i)
    );

    // -----------------------------------------------------------------------
    //  Helper: send one 8-sample block (real-only; imag forced to 0)
    //  blk_r[0..7] are Q(2,6) bit-values (integer, range -128..127)
    // -----------------------------------------------------------------------
    reg signed [7:0] blk_r [0:7];
    reg signed [7:0] blk_i [0:7];

    task send_block;
        integer ii;
        begin
            for (ii=0; ii<8; ii=ii+1) begin
                @(posedge clk); #1;
                valid_in <= 1;
                in_real  <= blk_r[ii];
                in_imag  <= blk_i[ii];
            end
            @(posedge clk); #1;
            valid_in <= 0;
            in_real  <= 8'sd0;
            in_imag  <= 8'sd0;
        end
    endtask

    // -----------------------------------------------------------------------
    //  Helper: wait for valid_out, then print decoded results
    //  Shows both the raw bits and the Q(5,6) floating-point value.
    // -----------------------------------------------------------------------
    task wait_and_print;
        input [31:0] test_num;
        reg   [31:0] tc;
        begin
            tc = 0;
            while (!valid_out && tc < 60) begin
                @(posedge clk);
                tc = tc + 1;
            end
            if (valid_out) begin
                $display("--- Test %0d Output (Q5.6: bits / 64 = real value) ---", test_num);
                $display("  X[0]: bits=(%5d,%5d)  val=(%8.5f,%8.5f)",
                    $signed(o0r),$signed(o0i),
                    $signed(o0r)/64.0, $signed(o0i)/64.0);
                $display("  X[1]: bits=(%5d,%5d)  val=(%8.5f,%8.5f)",
                    $signed(o1r),$signed(o1i),
                    $signed(o1r)/64.0, $signed(o1i)/64.0);
                $display("  X[2]: bits=(%5d,%5d)  val=(%8.5f,%8.5f)",
                    $signed(o2r),$signed(o2i),
                    $signed(o2r)/64.0, $signed(o2i)/64.0);
                $display("  X[3]: bits=(%5d,%5d)  val=(%8.5f,%8.5f)",
                    $signed(o3r),$signed(o3i),
                    $signed(o3r)/64.0, $signed(o3i)/64.0);
                $display("  X[4]: bits=(%5d,%5d)  val=(%8.5f,%8.5f)",
                    $signed(o4r),$signed(o4i),
                    $signed(o4r)/64.0, $signed(o4i)/64.0);
                $display("  X[5]: bits=(%5d,%5d)  val=(%8.5f,%8.5f)",
                    $signed(o5r),$signed(o5i),
                    $signed(o5r)/64.0, $signed(o5i)/64.0);
                $display("  X[6]: bits=(%5d,%5d)  val=(%8.5f,%8.5f)",
                    $signed(o6r),$signed(o6i),
                    $signed(o6r)/64.0, $signed(o6i)/64.0);
                $display("  X[7]: bits=(%5d,%5d)  val=(%8.5f,%8.5f)",
                    $signed(o7r),$signed(o7i),
                    $signed(o7r)/64.0, $signed(o7i)/64.0);
            end else begin
                $display("TIMEOUT waiting for valid_out (test %0d)", test_num);
            end
        end
    endtask

    // -----------------------------------------------------------------------
    //  Task: check a single output bin (with tolerance in bits)
    // -----------------------------------------------------------------------
    integer pass_cnt, fail_cnt;

    task check_bin;
        input [2:0]  k;
        input signed [10:0] got_r, got_i;
        input signed [10:0] exp_r, exp_i;
        input [10:0] tol;           // tolerance in bits
        reg          ok;
        begin
            ok = ( ($signed(got_r)-$signed(exp_r) <= $signed(tol)) &&
                   ($signed(exp_r)-$signed(got_r) <= $signed(tol)) &&
                   ($signed(got_i)-$signed(exp_i) <= $signed(tol)) &&
                   ($signed(exp_i)-$signed(got_i) <= $signed(tol)) );
            if (ok) begin
                pass_cnt = pass_cnt + 1;
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("    FAIL X[%0d]: got=(%5d,%5d) exp=(%5d,%5d) tol=%0d",
                    k, $signed(got_r), $signed(got_i),
                    $signed(exp_r), $signed(exp_i), tol);
            end
        end
    endtask

    integer k;
    reg [31:0] tc;

    initial begin
        $dumpfile("fft8_q26.vcd");
        $dumpvars(0, tb_fft8_q26);

        // Reset
        @(posedge clk); rst_n = 0;
        repeat(4) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);

        pass_cnt = 0; fail_cnt = 0;

        // ===================================================================
        //  TEST 1: Impulse  x[0]=1.0 (bits=64), x[1..7]=0
        //  Expected: all X[k] = 1.0 -> bits = 64 in Q(5,6)
        //  Tolerance: 0 (exact, since W0 and W2 are exact in Q2.6)
        // ===================================================================
        $display("");
        $display("========================================");
        $display("TEST 1: Impulse  x[0]=64/64=1.0, rest=0");
        $display("  Expected: all X[k] = 64 (=1.0 in Q5.6), 0j");
        $display("========================================");

        blk_r[0]=8'sd64; blk_i[0]=8'sd0;
        for (k=1; k<8; k=k+1) begin blk_r[k]=8'sd0; blk_i[k]=8'sd0; end
        send_block;
        wait_and_print(1);

        // Check all bins
        tc=0;
        while (!valid_out && tc<5) begin @(posedge clk); tc=tc+1; end
        // valid_out was consumed in wait_and_print; wait for next posedge after print
        // Note: wait_and_print already captures at valid_out posedge; re-send to check
        // We'll send again for check:
        repeat(6) @(posedge clk);   // pipeline drain gap
        send_block;                  // send impulse again for automated check
        tc=0;
        while (!valid_out && tc<60) begin @(posedge clk); tc=tc+1; end
        if (valid_out) begin
            check_bin(0, o0r,o0i, 11'sd64, 11'sd0, 11'd0);
            check_bin(1, o1r,o1i, 11'sd64, 11'sd0, 11'd0);
            check_bin(2, o2r,o2i, 11'sd64, 11'sd0, 11'd0);
            check_bin(3, o3r,o3i, 11'sd64, 11'sd0, 11'd0);
            check_bin(4, o4r,o4i, 11'sd64, 11'sd0, 11'd0);
            check_bin(5, o5r,o5i, 11'sd64, 11'sd0, 11'd0);
            check_bin(6, o6r,o6i, 11'sd64, 11'sd0, 11'd0);
            check_bin(7, o7r,o7i, 11'sd64, 11'sd0, 11'd0);
        end

        // ===================================================================
        //  TEST 2: Ramp  x[n]=(n+1)/8  bits=[1,2,3,4,5,6,7,8]
        //  All values in [-2, 1.984] range. Q(2,6) exact.
        //  Expected output (exact Q-arithmetic, computed by Python):
        //    X[0]=( 36,  0)  X[1]=( -4,  9)  X[2]=( -4,  4)  X[3]=( -4,  1)
        //    X[4]=( -4,  0)  X[5]=( -4, -1)  X[6]=( -4, -4)  X[7]=( -4, -9)
        //  Tolerance: 1 bit (accounts for arithmetic right-shift truncation)
        // ===================================================================
        $display("");
        $display("========================================");
        $display("TEST 2: Ramp x[n]=(n+1)/8, bits=[1..8]");
        $display("  Expected Q5.6 output bits:");
        $display("  X[0]=(36,0) X[1]=(-4,9) X[2]=(-4,4) X[3]=(-4,1)");
        $display("  X[4]=(-4,0) X[5]=(-4,-1) X[6]=(-4,-4) X[7]=(-4,-9)");
        $display("========================================");

        repeat(6) @(posedge clk);
        for (k=0; k<8; k=k+1) begin blk_r[k]=k+1; blk_i[k]=8'sd0; end
        send_block;
        wait_and_print(2);

        // Automated check
        repeat(6) @(posedge clk);
        for (k=0; k<8; k=k+1) begin blk_r[k]=k+1; blk_i[k]=8'sd0; end
        send_block;
        tc=0;
        while (!valid_out && tc<60) begin @(posedge clk); tc=tc+1; end
        if (valid_out) begin
            check_bin(0, o0r,o0i, 11'sd36,  11'sd0,  11'd1);
            check_bin(1, o1r,o1i, -11'sd4,  11'sd9,  11'd1);
            check_bin(2, o2r,o2i, -11'sd4,  11'sd4,  11'd1);
            check_bin(3, o3r,o3i, -11'sd4,  11'sd1,  11'd1);
            check_bin(4, o4r,o4i, -11'sd4,  11'sd0,  11'd1);
            check_bin(5, o5r,o5i, -11'sd4, -11'sd1,  11'd1);
            check_bin(6, o6r,o6i, -11'sd4, -11'sd4,  11'd1);
            check_bin(7, o7r,o7i, -11'sd4, -11'sd9,  11'd1);
        end

        // ===================================================================
        //  TEST 3: Cosine at k=1  x[n]=round(cos(2*pi*n/8)*64)
        //  Bit values: [64, 45, 0, -45, -64, -45, 0, 45]
        //  All within Q(2,6) range [-128, 127].
        //  For a real cosine A*cos(2*pi*k0*n/N):
        //    X[k0]  = N*A/2   (positive freq)
        //    X[N-k0]= N*A/2   (negative freq)
        //    Rest   = 0
        //  Here A = 64/64 = 1.0, k0=1, N=8:
        //    Ideal X[1] = X[7] = 8*1/2 = 4.0 -> bits = 4*64 = 256
        //    But twiddle W1 has 0.5 LSB error -> expect ~253-258 bits
        //  Tolerance: 4 bits
        // ===================================================================
        $display("");
        $display("========================================");
        $display("TEST 3: Cosine k=1, A=1.0");
        $display("  x bits: [64,45,0,-45,-64,-45,0,45]");
        $display("  Expected: X[1]~256 bits (=4.0), X[7]~256 bits, rest~0");
        $display("  (W1 twiddle approx adds ~2-bit error)");
        $display("========================================");

        repeat(6) @(posedge clk);
        blk_r[0]=8'sd64;  blk_r[1]=8'sd45;  blk_r[2]=8'sd0;   blk_r[3]=-8'sd45;
        blk_r[4]=-8'sd64; blk_r[5]=-8'sd45; blk_r[6]=8'sd0;   blk_r[7]=8'sd45;
        for (k=0; k<8; k=k+1) blk_i[k]=8'sd0;
        send_block;
        wait_and_print(3);

        // Automated check (tolerance 4 bits for W1 approx error)
        repeat(6) @(posedge clk);
        blk_r[0]=8'sd64;  blk_r[1]=8'sd45;  blk_r[2]=8'sd0;   blk_r[3]=-8'sd45;
        blk_r[4]=-8'sd64; blk_r[5]=-8'sd45; blk_r[6]=8'sd0;   blk_r[7]=8'sd45;
        for (k=0; k<8; k=k+1) blk_i[k]=8'sd0;
        send_block;
        tc=0;
        while (!valid_out && tc<60) begin @(posedge clk); tc=tc+1; end
        if (valid_out) begin
            check_bin(0, o0r,o0i, 11'sd0,   11'sd0,   11'd4);
            check_bin(1, o1r,o1i, 11'sd256, 11'sd0,   11'd4);
            check_bin(2, o2r,o2i, 11'sd0,   11'sd0,   11'd4);
            check_bin(3, o3r,o3i, 11'sd0,   11'sd0,   11'd4);
            check_bin(4, o4r,o4i, 11'sd0,   11'sd0,   11'd4);
            check_bin(5, o5r,o5i, 11'sd0,   11'sd0,   11'd4);
            check_bin(6, o6r,o6i, 11'sd0,   11'sd0,   11'd4);
            check_bin(7, o7r,o7i, 11'sd256, 11'sd0,   11'd4);
        end

        // ===================================================================
        //  Summary
        // ===================================================================
        $display("");
        $display("========================================");
        $display("RESULT: PASS %0d / FAIL %0d  (out of %0d checks)",
            pass_cnt, fail_cnt, pass_cnt+fail_cnt);
        $display("========================================");

        $finish;
    end

endmodule

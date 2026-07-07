
`timescale 1ns/1ps

module fft8_q26 (
    input  wire        clk,
    input  wire        rst_n,

    // ---- Input: Q(2,6), 8-bit signed, natural time order x[0]..x[7] ----
    input  wire        valid_in,
    input  wire signed [7:0] in_real,   // Q2.6
    input  wire signed [7:0] in_imag,   // Q2.6

    // ---- Output: Q(5,6), 11-bit signed, natural frequency order ----
    output reg         valid_out,
    output reg  signed [10:0] out0r, out0i,  // X[0]
    output reg  signed [10:0] out1r, out1i,  // X[1]
    output reg  signed [10:0] out2r, out2i,  // X[2]
    output reg  signed [10:0] out3r, out3i,  // X[3]
    output reg  signed [10:0] out4r, out4i,  // X[4]
    output reg  signed [10:0] out5r, out5i,  // X[5]
    output reg  signed [10:0] out6r, out6i,  // X[6]
    output reg  signed [10:0] out7r, out7i   // X[7]
);

// ---------------------------------------------------------------------------
//  Twiddle constants  (Q2.6 = 8-bit signed)
// ---------------------------------------------------------------------------
localparam signed [7:0] TW0R =  8'sd64;    // W0 real  = +1.000000
localparam signed [7:0] TW0I =  8'sd0;     // W0 imag  =  0
localparam signed [7:0] TW1R =  8'sd45;    // W1 real  = +0.703125  (ideal 0.70711)
localparam signed [7:0] TW1I = -8'sd45;    // W1 imag  = -0.703125
localparam signed [7:0] TW2R =  8'sd0;     // W2 real  =  0
localparam signed [7:0] TW2I = -8'sd64;    // W2 imag  = -1.000000
localparam signed [7:0] TW3R = -8'sd45;    // W3 real  = -0.703125
localparam signed [7:0] TW3I = -8'sd45;    // W3 imag  = -0.703125

// ---------------------------------------------------------------------------
//  Complex multiply  (general: AR-bit input, 8-bit twiddle)
//  Result width = AR bits  (twiddle <= 1 in magnitude, no width growth)
//  Hardware: full product (AR+8 bits), arithmetic right-shift by 6.
// ---------------------------------------------------------------------------
// Instantiated as functions per stage width using the bit-slice trick.

// Q3.6 (9-bit) * Q2.6 (8-bit) twiddle -> Q3.6 (9-bit) result
function signed [8:0] cmul9_r;
    input signed [8:0] ar, ai;
    input signed [7:0] wr, wi;
    reg   signed [16:0] tmp;
    begin tmp = (ar*wr) - (ai*wi); cmul9_r = tmp[14:6]; end
endfunction
function signed [8:0] cmul9_i;
    input signed [8:0] ar, ai;
    input signed [7:0] wr, wi;
    reg   signed [16:0] tmp;
    begin tmp = (ar*wi) + (ai*wr); cmul9_i = tmp[14:6]; end
endfunction

// Q4.6 (10-bit) * Q2.6 (8-bit) twiddle -> Q4.6 (10-bit) result
function signed [9:0] cmul10_r;
    input signed [9:0] ar, ai;
    input signed [7:0] wr, wi;
    reg   signed [17:0] tmp;
    begin tmp = (ar*wr) - (ai*wi); cmul10_r = tmp[15:6]; end
endfunction
function signed [9:0] cmul10_i;
    input signed [9:0] ar, ai;
    input signed [7:0] wr, wi;
    reg   signed [17:0] tmp;
    begin tmp = (ar*wi) + (ai*wr); cmul10_i = tmp[15:6]; end
endfunction

// ---------------------------------------------------------------------------
//  Butterfly tasks per stage
//   sum  = a + W*b
//   diff = a - W*b
// ---------------------------------------------------------------------------

// Stage-0:  W0 = 1+0j  ->  trivial add/sub, no multiply
//   a   : Q3.6 (9-bit, from d0 register)
//   b   : Q2.6 (8-bit live input, sign-extended at call site)
//   sum, diff : Q3.6 (9-bit)
task bf0;
    input  signed [8:0] ar, ai, br, bi;   // both sign-extended to 9-bit
    output signed [8:0] sr, si, dr, di;
    begin
        sr = ar + br; si = ai + bi;
        dr = ar - br; di = ai - bi;
    end
endtask

// Stage-1:  a=Q4.6 (10-bit, from d1), b=Q3.6 (9-bit, from stage0), twiddle Q2.6
//   tw_sel: 0=W0, 2=W2
//   output Q4.6 (10-bit)  -- b sign-extended to 9-bit before call
task bf1;
    input  signed [9:0] ar, ai;   // Q4.6 (from d1)
    input  signed [8:0] br, bi;   // Q3.6 (from stage0 output)
    input  [1:0]         tw_sel;
    output signed [9:0] sr, si, dr, di;
    reg    signed [7:0] wr, wi;
    reg    signed [8:0] wbr, wbi;
    begin
        case (tw_sel)
            2'd0: begin wr=TW0R; wi=TW0I; end
            2'd2: begin wr=TW2R; wi=TW2I; end
            default: begin wr=TW0R; wi=TW0I; end
        endcase
        wbr = cmul9_r(br,bi,wr,wi);
        wbi = cmul9_i(br,bi,wr,wi);
        sr = ar + wbr; si = ai + wbi;
        dr = ar - wbr; di = ai - wbi;
    end
endtask

// Stage-2:  Q4.6 inputs, Q2.6 twiddle, Q5.6 (11-bit) outputs
//   tw_sel: 0=W0, 1=W1, 2=W2, 3=W3
task bf2;
    input  signed [9:0]  ar, ai, br, bi;
    input  [1:0]          tw_sel;
    output signed [10:0] sr, si, dr, di;
    reg    signed [7:0]  wr, wi;
    reg    signed [9:0]  wbr, wbi;
    begin
        case (tw_sel)
            2'd0: begin wr=TW0R; wi=TW0I; end
            2'd1: begin wr=TW1R; wi=TW1I; end
            2'd2: begin wr=TW2R; wi=TW2I; end
            2'd3: begin wr=TW3R; wi=TW3I; end
            default: begin wr=TW0R; wi=TW0I; end
        endcase
        wbr = cmul10_r(br,bi,wr,wi);
        wbi = cmul10_i(br,bi,wr,wi);
        sr = ar + wbr; si = ai + wbi;
        dr = ar - wbr; di = ai - wbi;
    end
endtask

// ===========================================================================
//  STAGE 0  --  4-deep delay register,  Q2.6 -> Q3.6
//  States: S0_FILL (0), S0_BF (1), S0_DRAIN (2)
// ===========================================================================
localparam S0_FILL=2'd0, S0_BF=2'd1, S0_DRAIN=2'd2;

reg signed [8:0] d0r [0:3];  reg signed [8:0] d0i [0:3];  // Q3.6 (9-bit)
reg [2:0]  d0_cnt;
reg [1:0]  s0_state;
reg [3:0]  s0_in_cnt;

reg               v_s0;
reg signed [8:0]  s0r, s0i;    // Q3.6

always @(posedge clk or negedge rst_n) begin : STAGE0
    reg signed [8:0] sr0,si0,dr0,di0;
    integer j;
    if (!rst_n) begin
        v_s0<=0; d0_cnt<=0; s0_state<=S0_FILL; s0_in_cnt<=0;
        for(j=0;j<4;j=j+1) begin d0r[j]<=0; d0i[j]<=0; end
    end else begin
        v_s0 <= 1'b0;
        case (s0_state)

        S0_FILL: begin
            if (valid_in) begin
                d0r[0]<=d0r[1]; d0i[0]<=d0i[1];
                d0r[1]<=d0r[2]; d0i[1]<=d0i[2];
                d0r[2]<=d0r[3]; d0i[2]<=d0i[3];
                d0r[3]<={{1{in_real[7]}},in_real}; // sign-extend Q2.6->Q3.6
                d0i[3]<={{1{in_imag[7]}},in_imag};
                d0_cnt<=d0_cnt+1; s0_in_cnt<=s0_in_cnt+1;
                if (d0_cnt==3'd3) s0_state<=S0_BF;
            end
        end

        S0_BF: begin
            if (valid_in) begin
                // W0=1: BF is trivial add/sub, no multiply, result is Q3.6 (9-bit)
                bf0(d0r[0],d0i[0],{{1{in_real[7]}},in_real},{{1{in_imag[7]}},in_imag},
                    sr0,si0,dr0,di0);
                s0r<=sr0; s0i<=si0; v_s0<=1'b1;
                d0r[0]<=d0r[1]; d0i[0]<=d0i[1];
                d0r[1]<=d0r[2]; d0i[1]<=d0i[2];
                d0r[2]<=d0r[3]; d0i[2]<=d0i[3];
                d0r[3]<=dr0; d0i[3]<=di0;  // diff is Q3.6 (9-bit), store full width
                s0_in_cnt<=s0_in_cnt+1;
                if (s0_in_cnt==4'd7) begin s0_in_cnt<=0; s0_state<=S0_DRAIN; end
            end
        end

        S0_DRAIN: begin
            if (d0_cnt>0) begin
                s0r<=d0r[0];  // already Q3.6 (9-bit), no extension needed
                s0i<=d0i[0];
                v_s0<=1'b1;
                d0r[0]<=d0r[1]; d0i[0]<=d0i[1];
                d0r[1]<=d0r[2]; d0i[1]<=d0i[2];
                d0r[2]<=d0r[3]; d0i[2]<=d0i[3];
                d0r[3]<=9'sd0;  d0i[3]<=9'sd0;
                d0_cnt<=d0_cnt-1;
            end else s0_state<=S0_FILL;
        end

        default: s0_state<=S0_FILL;
        endcase
    end
end

// ===========================================================================
//  STAGE 1  --  2-deep delay register,  Q3.6 -> Q4.6
//  Group-1 twiddle: W0   Group-2 twiddle: W2
//  States: S1_FILL(0) S1_BF_GRP1(1) S1_DRAIN_REF(2) S1_BF_GRP2(3) S1_DRAIN2(4)
// ===========================================================================
localparam S1_FILL=3'd0, S1_BF_GRP1=3'd1, S1_DRAIN_REF=3'd2,
           S1_BF_GRP2=3'd3, S1_DRAIN2=3'd4;

reg signed [9:0] d1r [0:1];  reg signed [9:0] d1i [0:1];  // Q4.6 (to handle W2 growth)
reg [2:0] s1_state;
reg [1:0] s1_iter;

reg               v_s1;
reg signed [9:0]  s1r, s1i;   // Q4.6

always @(posedge clk or negedge rst_n) begin : STAGE1
    reg signed [9:0] sr1,si1,dr1,di1;
    if (!rst_n) begin
        v_s1<=0; s1_state<=S1_FILL; s1_iter<=0;
        d1r[0]<=0; d1i[0]<=0; d1r[1]<=0; d1i[1]<=0;
    end else begin
        v_s1 <= 1'b0;
        case (s1_state)

        S1_FILL: begin
            if (v_s0) begin
                d1r[0]<=d1r[1]; d1i[0]<=d1i[1];
                d1r[1]<={{1{s0r[8]}},s0r};  // sign-extend Q3.6->Q4.6
                d1i[1]<={{1{s0i[8]}},s0i};
                s1_iter<=s1_iter+1;
                if (s1_iter==2'd1) begin s1_iter<=0; s1_state<=S1_BF_GRP1; end
            end
        end

        S1_BF_GRP1: begin  // W0
            if (v_s0) begin
                bf1(d1r[0],d1i[0],s0r,s0i,2'd0, sr1,si1,dr1,di1);
                s1r<=sr1; s1i<=si1; v_s1<=1'b1;
                d1r[0]<=d1r[1]; d1i[0]<=d1i[1];
                d1r[1]<=dr1;    d1i[1]<=di1;   // store full Q4.6 diff
                s1_iter<=s1_iter+1;
                if (s1_iter==2'd1) begin s1_iter<=0; s1_state<=S1_DRAIN_REF; end
            end
        end

        S1_DRAIN_REF: begin
            if (v_s0) begin
                s1r<=d1r[0]; s1i<=d1i[0];  // Q4.6 direct (d1 is now 10-bit)
                v_s1<=1'b1;
                d1r[0]<=d1r[1]; d1i[0]<=d1i[1];
                d1r[1]<={{1{s0r[8]}},s0r};  // sign-extend Q3.6->Q4.6 for refill
                d1i[1]<={{1{s0i[8]}},s0i};
                s1_iter<=s1_iter+1;
                if (s1_iter==2'd1) begin s1_iter<=0; s1_state<=S1_BF_GRP2; end
            end
        end

        S1_BF_GRP2: begin  // W2
            if (v_s0) begin
                bf1(d1r[0],d1i[0],s0r,s0i,2'd2, sr1,si1,dr1,di1);
                s1r<=sr1; s1i<=si1; v_s1<=1'b1;
                d1r[0]<=d1r[1]; d1i[0]<=d1i[1];
                d1r[1]<=dr1;    d1i[1]<=di1;
                s1_iter<=s1_iter+1;
                if (s1_iter==2'd1) begin s1_iter<=0; s1_state<=S1_DRAIN2; end
            end
        end

        S1_DRAIN2: begin
            s1r<=d1r[0]; s1i<=d1i[0];  // Q4.6 direct
            v_s1<=1'b1;
            d1r[0]<=d1r[1]; d1i[0]<=d1i[1];
            d1r[1]<=10'sd0; d1i[1]<=10'sd0;
            s1_iter<=s1_iter+1;
            if (s1_iter==2'd1) begin s1_iter<=0; s1_state<=S1_FILL; end
        end

        default: s1_state<=S1_FILL;
        endcase
    end
end

// ===========================================================================
//  STAGE 2  --  1-deep delay register,  Q4.6 -> Q5.6 (11-bit output)
//  BF pairs:  (W0)->(X[0],X[4])  (W2)->(X[2],X[6])
//             (W1)->(X[1],X[5])  (W3)->(X[3],X[7])
// ===========================================================================
reg signed [9:0] d2r, d2i;   // Q4.6
reg        d2_valid;
reg [2:0]  s2_bf_cnt;

reg signed [10:0] Xr [0:7];
reg signed [10:0] Xi [0:7];
reg        s2_done;

always @(posedge clk or negedge rst_n) begin : STAGE2
    reg signed [10:0] sr2,si2,dr2,di2;
    reg [1:0] s2_tw;
    reg [2:0] s2_si, s2_di;
    integer   k;
    if (!rst_n) begin
        d2_valid<=0; d2r<=0; d2i<=0;
        s2_bf_cnt<=0; s2_done<=0;
        for(k=0;k<8;k=k+1) begin Xr[k]<=0; Xi[k]<=0; end
    end else begin
        s2_done <= 1'b0;
        if (v_s1) begin
            if (!d2_valid) begin
                d2r<=s1r; d2i<=s1i; d2_valid<=1'b1;
            end else begin
                case (s2_bf_cnt)
                    3'd0: begin s2_tw=2'd0; s2_si=3'd0; s2_di=3'd4; end // W0
                    3'd1: begin s2_tw=2'd2; s2_si=3'd2; s2_di=3'd6; end // W2
                    3'd2: begin s2_tw=2'd1; s2_si=3'd1; s2_di=3'd5; end // W1
                    3'd3: begin s2_tw=2'd3; s2_si=3'd3; s2_di=3'd7; end // W3
                    default: begin s2_tw=2'd0; s2_si=3'd0; s2_di=3'd0; end
                endcase
                bf2(d2r,d2i,s1r,s1i,s2_tw, sr2,si2,dr2,di2);
                Xr[s2_si]<=sr2; Xi[s2_si]<=si2;
                Xr[s2_di]<=dr2; Xi[s2_di]<=di2;
                d2_valid<=1'b0;
                s2_bf_cnt<=s2_bf_cnt+1;
                if (s2_bf_cnt==3'd3) begin s2_bf_cnt<=0; s2_done<=1'b1; end
            end
        end
    end
end

// ===========================================================================
//  Output register  -- latches X[0..7] (Q5.6, 11-bit signed)
// ===========================================================================
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        valid_out<=0;
        {out0r,out0i,out1r,out1i,out2r,out2i,out3r,out3i}<=0;
        {out4r,out4i,out5r,out5i,out6r,out6i,out7r,out7i}<=0;
    end else begin
        valid_out<=s2_done;
        if (s2_done) begin
            out0r<=Xr[0]; out0i<=Xi[0];
            out1r<=Xr[1]; out1i<=Xi[1];
            out2r<=Xr[2]; out2i<=Xi[2];
            out3r<=Xr[3]; out3i<=Xi[3];
            out4r<=Xr[4]; out4i<=Xi[4];
            out5r<=Xr[5]; out5i<=Xi[5];
            out6r<=Xr[6]; out6i<=Xi[6];
            out7r<=Xr[7]; out7i<=Xi[7];
        end
    end
end

endmodule




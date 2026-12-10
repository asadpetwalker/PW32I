`default_nettype none
`include "defines.vh"

module FPU (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,
    input  wire        q16_mode,
    input  wire [6:0]  funct7,
    input  wire [2:0]  funct3,
    input  wire        sub_op,
    input  wire [31:0] a,
    input  wire [31:0] b,
    input  wire [31:0] q16_in,

    output reg         done,
    output reg  [31:0] out,
    output reg  [31:0] comb_out,
    output wire [31:0] rs1_q16,
    output wire [31:0] rs2_q16
);

    localparam FPU_IDLE  = 3'd0;
    localparam FPU_MUL   = 3'd1;
    localparam FPU_DIV   = 3'd2;
    localparam FPU_NORM  = 3'd3;
    localparam FPU_ROUND = 3'd4;

    localparam [31:0] QNAN = 32'h7FC0_0000;

    function [31:0] float_to_q16;
        input [31:0] f;
        reg        s;
        reg [7:0]  e;
        reg [23:0] m;
        reg [31:0] mag;
        begin
            s = f[31];
            e = f[30:23];
            m = {1'b1, f[22:0]};
            if (e == 8'h00 || e < 8'd111) begin
                mag = 32'h0;
            end else if (e >= 8'd142) begin
                mag = 32'h7FFF_FFFF;
            end else if (e >= 8'd134) begin
                mag = {8'h0, m} << (e - 8'd134);
            end else begin
                mag = {8'h0, m} >> (8'd134 - e);
            end
            float_to_q16 = s ? (~mag + 32'd1) : mag;
        end
    endfunction

    assign rs1_q16 = float_to_q16(a);
    assign rs2_q16 = float_to_q16(b);

    wire        sa     = a[31];
    wire [7:0]  ea     = a[30:23];
    wire [22:0] fa     = a[22:0];
    wire        sb_raw = b[31];
    wire [7:0]  eb     = b[30:23];
    wire [22:0] fb     = b[22:0];

    wire is_fsub = (funct7 == FSUB_F7);
    wire sb      = is_fsub ? ~sb_raw : sb_raw;

    wire a_zero = (ea == 8'h00);
    wire b_zero = (eb == 8'h00);
    wire a_inf  = (ea == 8'hFF) && (fa == 23'h0);
    wire b_inf  = (eb == 8'hFF) && (fb == 23'h0);
    wire a_nan  = (ea == 8'hFF) && (fa != 23'h0);
    wire b_nan  = (eb == 8'hFF) && (fb != 23'h0);

    wire f_eq = !(a_nan || b_nan) && ((a == b) || (a_zero && b_zero));
    wire f_lt = !(a_nan || b_nan) && !(a_zero && b_zero) &&
                ((sa != sb_raw) ? sa :
                 (!sa           ? ({ea, fa} < {eb, fb}) : ({ea, fa} > {eb, fb})));
    wire f_le = f_lt || f_eq;

    wire [9:0] fclass_mask = {
        a_nan && a[22],
        a_nan && !a[22],
        a_inf && !sa,
        !a_zero && !a_inf && !a_nan && !sa,
        1'b0,
        a_zero && !sa,
        a_zero && sa,
        1'b0,
        !a_zero && !a_inf && !a_nan && sa,
        a_inf && sa
    };

    reg [31:0] fcvt_ws_res;
    reg [7:0]  fcvt_sh;
    reg [31:0] fcvt_mag;
    always @(*) begin
        fcvt_sh     = 8'h0;
        fcvt_mag    = 32'h0;
        fcvt_ws_res = 32'h0;

        if (a_nan) begin
            fcvt_ws_res = sub_op ? 32'hFFFF_FFFF : 32'h7FFF_FFFF;
        end else if (a_zero || ea < 8'd127) begin
            fcvt_ws_res = 32'h0;
        end else if (sub_op && sa) begin
            fcvt_ws_res = 32'h0;
        end else if (a_inf || ea >= (sub_op ? 8'd159 : 8'd158)) begin
            if (!sub_op && sa && ea == 8'd158 && fa == 23'h0)
                fcvt_ws_res = 32'h8000_0000;
            else
                fcvt_ws_res = sub_op ? 32'hFFFF_FFFF : (sa ? 32'h8000_0000 : 32'h7FFF_FFFF);
        end else begin
            fcvt_sh     = ea - 8'd127;
            fcvt_mag    = (fcvt_sh >= 8'd23) ? ({8'h0, 1'b1, fa} << (fcvt_sh - 8'd23)) :
                                               ({8'h0, 1'b1, fa} >> (8'd23 - fcvt_sh));
            fcvt_ws_res = sa ? (~fcvt_mag + 32'd1) : fcvt_mag;
        end
    end

    always @(*) begin
        comb_out = 32'h0;
        case (funct7)
            FSGNJ_F7: begin
                case (funct3)
                    FSGNJ_F3:  comb_out = {sb_raw, a[30:0]};
                    FSGNJN_F3: comb_out = {~sb_raw, a[30:0]};
                    FSGNJX_F3: comb_out = {sa ^ sb_raw, a[30:0]};
                    default:   comb_out = 32'h0;
                endcase
            end
            FMINMAX_F7: begin
                if (a_nan && b_nan)
                    comb_out = QNAN;
                else if (a_nan)
                    comb_out = b;
                else if (b_nan)
                    comb_out = a;
                else if (a_zero && b_zero)
                    comb_out = (funct3 == FMAX_F3) ? ((!sa) ? a : b) : (sa ? a : b);
                else
                    comb_out = (funct3 == FMAX_F3) ? (f_lt ? b : a) : (f_lt ? a : b);
            end
            FCMP_F7: begin
                case (funct3)
                    FLE_F3:  comb_out = {31'h0, f_le};
                    FLT_F3:  comb_out = {31'h0, f_lt};
                    FEQ_F3:  comb_out = {31'h0, f_eq};
                    default: comb_out = 32'h0;
                endcase
            end
            FCLASS_F7:  comb_out = {22'h0, fclass_mask};
            FCVT_WS_F7: comb_out = fcvt_ws_res;
            default:    comb_out = 32'h0;
        endcase
    end

    wire        a_ge_b      = ({ea, fa} >= {eb, fb});
    wire [26:0] mant_l      = a_ge_b ? {1'b1, fa, 3'b000} : {1'b1, fb, 3'b000};
    wire [26:0] mant_s0     = a_ge_b ? {1'b1, fb, 3'b000} : {1'b1, fa, 3'b000};
    wire [7:0]  exp_diff    = a_ge_b ? (ea - eb) : (eb - ea);
    wire [26:0] mant_s_sh   = (exp_diff >= 8'd27) ? 27'd0 : (mant_s0 >> exp_diff);
    wire [26:0] mant_s_mask = (exp_diff >= 8'd27) ? 27'h7FF_FFFF : ((27'd1 << exp_diff) - 27'd1);
    wire        add_sticky  = |(mant_s0 & mant_s_mask);
    wire [26:0] mant_s      = {mant_s_sh[26:1], mant_s_sh[0] | add_sticky};
    wire [27:0] add_sum     = (sa ^ sb) ? ({1'b0, mant_l} - {1'b0, mant_s}) : ({1'b0, mant_l} + {1'b0, mant_s});

    wire [31:0] cvt_src     = q16_mode ? q16_in : a;
    wire        cvt_s       = (q16_mode || !sub_op) & cvt_src[31];
    wire [31:0] cvt_mag     = cvt_s ? (~cvt_src + 32'd1) : cvt_src;

    reg  [2:0]  fstate;
    reg         res_sign;
    reg signed [9:0] exp_r;
    reg  [32:0] mant_work;
    reg  [4:0]  fpu_cnt;
    reg  [24:0] mul_acc;
    reg  [23:0] mul_a;
    reg  [23:0] mul_b;
    reg  [24:0] div_rem;
    reg  [24:0] div_den;
    reg  [26:0] div_quot;

    wire [24:0] mul_next_acc = mul_b[0] ? (mul_acc + {1'b0, mul_a}) : mul_acc;
    wire [47:0] mul_prod48   = {mul_next_acc, mul_b[23:1]};

    wire        div_ge       = (div_rem >= div_den);
    wire [24:0] div_sub      = div_ge ? (div_rem - div_den) : div_rem;
    wire [26:0] div_q_next   = {div_quot[25:0], div_ge};

    wire        round_sticky = |mant_work[5:0];
    wire        round_up     = mant_work[7] & (mant_work[6] | round_sticky | mant_work[8]);
    wire [24:0] rounded      = {1'b0, mant_work[31:8]} + {24'h0, round_up};
    wire signed [9:0] exp_final = rounded[24] ? (exp_r + 10'sd1) : exp_r;
    wire [22:0] frac_final   = rounded[24] ? rounded[23:1] : rounded[22:0];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            fstate    <= FPU_IDLE;
            done      <= 1'b0;
            out       <= 32'h0;
            res_sign  <= 1'b0;
            exp_r     <= 10'sd0;
            mant_work <= 33'h0;
            fpu_cnt   <= 5'd0;
            mul_acc   <= 25'h0;
            mul_a     <= 24'h0;
            mul_b     <= 24'h0;
            div_rem   <= 25'h0;
            div_den   <= 25'h0;
            div_quot  <= 27'h0;
        end else begin
            done <= 1'b0;

            if (start) begin
                fpu_cnt <= 5'd0;

                if (q16_mode || funct7 == FCVT_SW_F7) begin
                    if (cvt_mag == 32'h0) begin
                        out    <= 32'h0;
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else begin
                        res_sign  <= cvt_s;
                        exp_r     <= q16_mode ? 10'sd142 : 10'sd158;
                        mant_work <= {1'b0, cvt_mag};
                        fstate    <= FPU_NORM;
                    end
                end else if (funct7 == FADD_F7 || funct7 == FSUB_F7) begin
                    if (a_nan || b_nan) begin
                        out    <= QNAN;
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else if (a_inf && b_inf) begin
                        out    <= (sa != sb) ? QNAN : {sa, 8'hFF, 23'h0};
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else if (a_inf) begin
                        out    <= {sa, 8'hFF, 23'h0};
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else if (b_inf) begin
                        out    <= {sb, 8'hFF, 23'h0};
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else if (a_zero && b_zero) begin
                        out    <= {sa & sb, 31'h0};
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else if (a_zero) begin
                        out    <= {sb, eb, fb};
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else if (b_zero) begin
                        out    <= {sa, ea, fa};
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else begin
                        res_sign  <= a_ge_b ? sa : sb;
                        exp_r     <= a_ge_b ? {2'b00, ea} : {2'b00, eb};
                        mant_work <= {add_sum, 5'b0};
                        fstate    <= FPU_NORM;
                    end
                end else if (funct7 == FMUL_F7) begin
                    if (a_nan || b_nan || (a_inf && b_zero) || (b_inf && a_zero)) begin
                        out    <= QNAN;
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else if (a_inf || b_inf) begin
                        out    <= {sa ^ sb_raw, 8'hFF, 23'h0};
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else if (a_zero || b_zero) begin
                        out    <= {sa ^ sb_raw, 31'h0};
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else begin
                        res_sign <= sa ^ sb_raw;
                        exp_r    <= $signed({2'b00, ea}) + $signed({2'b00, eb}) - 10'sd127;
                        mul_acc  <= 25'h0;
                        mul_a    <= {1'b1, fa};
                        mul_b    <= {1'b1, fb};
                        fstate   <= FPU_MUL;
                    end
                end else if (funct7 == FDIV_F7) begin
                    if (a_nan || b_nan || (a_inf && b_inf) || (a_zero && b_zero)) begin
                        out    <= QNAN;
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else if (a_inf || b_zero) begin
                        out    <= {sa ^ sb_raw, 8'hFF, 23'h0};
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else if (a_zero || b_inf) begin
                        out    <= {sa ^ sb_raw, 31'h0};
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else begin
                        res_sign <= sa ^ sb_raw;
                        exp_r    <= $signed({2'b00, ea}) - $signed({2'b00, eb}) + 10'sd127;
                        div_rem  <= {2'b01, fa};
                        div_den  <= {2'b01, fb};
                        div_quot <= 27'h0;
                        fstate   <= FPU_DIV;
                    end
                end
            end else begin
                case (fstate)
                    FPU_MUL: begin
                        mul_acc <= {1'b0, mul_next_acc[24:1]};
                        mul_b   <= {mul_next_acc[0], mul_b[23:1]};
                        if (fpu_cnt == 5'd23) begin
                            if (mul_prod48[47]) begin
                                exp_r     <= exp_r + 10'sd1;
                                mant_work <= {1'b0, mul_prod48[47:17], |mul_prod48[16:0]};
                            end else begin
                                mant_work <= {1'b0, mul_prod48[46:16], |mul_prod48[15:0]};
                            end
                            fstate <= FPU_ROUND;
                        end else begin
                            fpu_cnt <= fpu_cnt + 5'd1;
                        end
                    end

                    FPU_DIV: begin
                        div_rem  <= {div_sub[23:0], 1'b0};
                        div_quot <= div_q_next;
                        if (fpu_cnt == 5'd26) begin
                            mant_work <= {1'b0, div_q_next, 4'b0, (div_sub != 25'h0)};
                            fstate    <= FPU_NORM;
                        end else begin
                            fpu_cnt <= fpu_cnt + 5'd1;
                        end
                    end

                    FPU_NORM: begin
                        if (mant_work == 33'h0) begin
                            out    <= 32'h0;
                            done   <= 1'b1;
                            fstate <= FPU_IDLE;
                        end else if (mant_work[32]) begin
                            mant_work <= {1'b0, mant_work[32:2], mant_work[1] | mant_work[0]};
                            exp_r     <= exp_r + 10'sd1;
                            fstate    <= FPU_ROUND;
                        end else if (exp_r <= 10'sd0) begin
                            out    <= {res_sign, 31'h0};
                            done   <= 1'b1;
                            fstate <= FPU_IDLE;
                        end else if (!mant_work[31]) begin
                            mant_work <= {mant_work[31:0], 1'b0};
                            exp_r     <= exp_r - 10'sd1;
                        end else begin
                            fstate <= FPU_ROUND;
                        end
                    end

                    FPU_ROUND: begin
                        if (exp_final >= 10'sd255)
                            out <= {res_sign, 8'hFF, 23'h0};
                        else if (exp_final <= 10'sd0)
                            out <= {res_sign, 31'h0};
                        else
                            out <= {res_sign, exp_final[7:0], frac_final};
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end

                    default: begin
                        fstate <= FPU_IDLE;
                    end
                endcase
            end
        end
    end

endmodule
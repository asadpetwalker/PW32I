`default_nettype none
`include "defines.vh"

module FPU (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,
    input  wire        f2i_mode,
    input  wire        q16_mode,
    input  wire        q16_conv,
    input  wire        q16_sel_b,
    input  wire [6:0]  funct7,
    input  wire [2:0]  funct3,
    input  wire        sub_op,
    input  wire [31:0] a,
    input  wire [31:0] b,
    input  wire [31:0] q16_in,

    output reg         done,
    output reg  [31:0] out,
    output reg  [31:0] comb_out
);

    localparam FPU_IDLE    = 3'd0;
    localparam FPU_ALIGN   = 3'd1;
    localparam FPU_MUL     = 3'd2;
    localparam FPU_DIV     = 3'd3;
    localparam FPU_F2I     = 3'd4;
    localparam FPU_I2F_NEG = 3'd5;
    localparam FPU_NORM    = 3'd6;
    localparam FPU_ROUND   = 3'd7;

    localparam [31:0] QNAN = 32'h7FC0_0000;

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

    wire mag_lt = ({ea, fa} < {eb, fb});
    wire mag_eq = ({ea, fa} == {eb, fb});
    wire a_ge_b = ~mag_lt;
    wire mag_gt = ~mag_lt & ~mag_eq;

    wire f_eq = !(a_nan || b_nan) && ((sa == sb_raw && mag_eq) || (a_zero && b_zero));
    wire f_lt = !(a_nan || b_nan) && !(a_zero && b_zero) &&
                ((sa != sb_raw) ? sa : (!sa ? mag_lt : mag_gt));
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
            FCLASS_F7: comb_out = {22'h0, fclass_mask};
            default:   comb_out = 32'h0;
        endcase
    end

    wire [31:0] f2i_src = q16_sel_b ? b : a;
    wire        f2i_s   = f2i_src[31];
    wire [7:0]  f2i_e   = f2i_src[30:23];
    wire [22:0] f2i_f   = f2i_src[22:0];

    wire [7:0]  exp_diff = a_ge_b ? (ea - eb) : (eb - ea);
    wire [31:0] cvt_src  = q16_mode ? q16_in : a;
    wire        cvt_s    = (q16_mode || !sub_op) & cvt_src[31];

    reg  [2:0]  fstate;
    reg         res_sign;
    reg         add_eff_sub;
    reg signed [9:0] exp_r;
    reg  [32:0] mant_work;
    reg  [24:0] fpu_acc;
    reg  [4:0]  fpu_cnt;

    wire round_sticky = |mant_work[5:0];
    wire round_up     = mant_work[7] & (mant_work[6] | round_sticky | mant_work[8]);

    reg  [32:0] fpu_add_a;
    reg  [32:0] fpu_add_b;
    reg         fpu_add_sub;
    always @(*) begin
        fpu_add_a   = 33'h0;
        fpu_add_b   = 33'h0;
        fpu_add_sub = 1'b0;
        case (fstate)
            FPU_ALIGN: begin
                fpu_add_a   = {1'b0, fpu_acc[23:0], 8'h0};
                fpu_add_b   = (fpu_cnt == 5'd27) ? 33'h20 : mant_work;
                fpu_add_sub = add_eff_sub;
            end
            FPU_MUL: begin
                fpu_add_a   = {8'h0, fpu_acc};
                fpu_add_b   = mant_work[0] ? {10'b01, fa} : 33'h0;
                fpu_add_sub = 1'b0;
            end
            FPU_DIV: begin
                fpu_add_a   = {8'h0, fpu_acc};
                fpu_add_b   = {10'b01, fb};
                fpu_add_sub = 1'b1;
            end
            FPU_F2I, FPU_I2F_NEG: begin
                fpu_add_a   = 33'h0;
                fpu_add_b   = mant_work;
                fpu_add_sub = 1'b1;
            end
            FPU_ROUND: begin
                fpu_add_a   = {9'h0, mant_work[31:8]};
                fpu_add_b   = {32'h0, round_up};
                fpu_add_sub = 1'b0;
            end
            default: begin
                fpu_add_a   = 33'h0;
                fpu_add_b   = 33'h0;
                fpu_add_sub = 1'b0;
            end
        endcase
    end

    wire [33:0] fpu_add_ext = {1'b0, fpu_add_a} + {1'b0, (fpu_add_sub ? ~fpu_add_b : fpu_add_b)} + {33'h0, fpu_add_sub};
    wire [32:0] fpu_sum     = fpu_add_ext[32:0];
    wire        fpu_cout    = fpu_add_ext[33];

    wire [47:0] mul_prod48  = {fpu_sum[24:0], mant_work[23:1]};
    wire [24:0] div_sub     = fpu_cout ? fpu_sum[24:0] : fpu_acc;
    wire [26:0] div_q_next  = {mant_work[25:0], fpu_cout};

    wire signed [9:0] exp_final  = fpu_sum[24] ? (exp_r + 10'sd1) : exp_r;
    wire [22:0]       frac_final = fpu_sum[24] ? fpu_sum[23:1] : fpu_sum[22:0];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            fstate      <= FPU_IDLE;
            done        <= 1'b0;
            out         <= 32'h0;
            res_sign    <= 1'b0;
            add_eff_sub <= 1'b0;
            exp_r       <= 10'sd0;
            mant_work   <= 33'h0;
            fpu_acc     <= 25'h0;
            fpu_cnt     <= 5'd0;
        end else begin
            done <= 1'b0;

            if (start) begin
                fpu_cnt <= 5'd0;

                if (f2i_mode) begin
                    if (f2i_e == 8'hFF && f2i_f != 23'h0) begin
                        out    <= (q16_conv || !sub_op) ? 32'h7FFF_FFFF : 32'hFFFF_FFFF;
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else if (f2i_e == 8'h00 || f2i_e < (q16_conv ? 8'd111 : 8'd127)) begin
                        out    <= 32'h0;
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else if (!q16_conv && sub_op && f2i_s) begin
                        out    <= 32'h0;
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else if (f2i_e >= (q16_conv ? 8'd142 : (sub_op ? 8'd159 : 8'd158))) begin
                        if (!q16_conv && !sub_op && f2i_s && f2i_e == 8'd158 && f2i_f == 23'h0)
                            out <= 32'h8000_0000;
                        else if (!q16_conv && sub_op)
                            out <= 32'hFFFF_FFFF;
                        else
                            out <= f2i_s ? 32'h8000_0000 : 32'h7FFF_FFFF;
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else begin
                        res_sign  <= (q16_conv || !sub_op) & f2i_s;
                        exp_r     <= $signed({2'b00, f2i_e}) - (q16_conv ? 10'sd134 : 10'sd150);
                        mant_work <= {9'h0, 1'b1, f2i_f};
                        fstate    <= FPU_F2I;
                    end
                end else if (q16_mode || funct7 == FCVT_SW_F7) begin
                    if (cvt_src == 32'h0) begin
                        out    <= 32'h0;
                        done   <= 1'b1;
                        fstate <= FPU_IDLE;
                    end else begin
                        res_sign  <= cvt_s;
                        exp_r     <= q16_mode ? 10'sd142 : 10'sd158;
                        mant_work <= {1'b0, cvt_src};
                        fstate    <= cvt_s ? FPU_I2F_NEG : FPU_NORM;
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
                        res_sign    <= a_ge_b ? sa : sb;
                        add_eff_sub <= sa ^ sb;
                        exp_r       <= a_ge_b ? {2'b00, ea} : {2'b00, eb};
                        fpu_acc     <= a_ge_b ? {2'b01, fa} : {2'b01, fb};
                        mant_work   <= a_ge_b ? {2'b01, fb, 8'h0} : {2'b01, fa, 8'h0};
                        fpu_cnt     <= (exp_diff >= 8'd27) ? 5'd27 : exp_diff[4:0];
                        fstate      <= FPU_ALIGN;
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
                        res_sign  <= sa ^ sb_raw;
                        exp_r     <= $signed({2'b00, ea}) + $signed({2'b00, eb}) - 10'sd127;
                        fpu_acc   <= 25'h0;
                        mant_work <= {10'b01, fb};
                        fstate    <= FPU_MUL;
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
                        res_sign  <= sa ^ sb_raw;
                        exp_r     <= $signed({2'b00, ea}) - $signed({2'b00, eb}) + 10'sd127;
                        fpu_acc   <= {2'b01, fa};
                        mant_work <= 33'h0;
                        fstate    <= FPU_DIV;
                    end
                end
            end else begin
                case (fstate)
                    FPU_ALIGN: begin
                        if (fpu_cnt == 5'd27 || fpu_cnt == 5'd0) begin
                            mant_work <= fpu_sum;
                            fstate    <= FPU_NORM;
                        end else begin
                            mant_work <= {1'b0, mant_work[32:7], mant_work[6] | mant_work[5], 5'b0};
                            fpu_cnt   <= fpu_cnt - 5'd1;
                        end
                    end

                    FPU_MUL: begin
                        fpu_acc   <= {1'b0, fpu_sum[24:1]};
                        mant_work <= {9'b0, fpu_sum[0], mant_work[23:1]};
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
                        fpu_acc   <= {div_sub[23:0], 1'b0};
                        mant_work <= {6'b0, div_q_next};
                        if (fpu_cnt == 5'd26) begin
                            mant_work <= {1'b0, div_q_next, 4'b0, (div_sub != 25'h0)};
                            fstate    <= FPU_NORM;
                        end else begin
                            fpu_cnt <= fpu_cnt + 5'd1;
                        end
                    end

                    FPU_F2I: begin
                        if (exp_r > 10'sd0) begin
                            mant_work <= {mant_work[31:0], 1'b0};
                            exp_r     <= exp_r - 10'sd1;
                        end else if (exp_r < 10'sd0) begin
                            mant_work <= {1'b0, mant_work[32:1]};
                            exp_r     <= exp_r + 10'sd1;
                        end else begin
                            out    <= res_sign ? fpu_sum[31:0] : mant_work[31:0];
                            done   <= 1'b1;
                            fstate <= FPU_IDLE;
                        end
                    end

                    FPU_I2F_NEG: begin
                        mant_work <= {1'b0, fpu_sum[31:0]};
                        fstate    <= FPU_NORM;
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
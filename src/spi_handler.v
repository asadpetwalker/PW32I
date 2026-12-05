`default_nettype none
`include "defines.vh"

module SPIHandler(
    input wire clk,
    input wire sck,
    input wire mosi,
    input wire cs_n,

    input wire rst_n,
    input wire en_run,

    output reg mem_we,
    output reg [7:0] ram_dout,
    output reg [ADDRw - 1:0] ram_addr
);

    reg [7:0] datin;
    reg [2:0] bit_cnt;

    reg csn1, csn2;
    reg sck1, sck2, sck_prev;
    reg mosi1, mosi2;
    reg run1, run2;

    wire _unused_spi = &{datin[7], 1'b0};

    // SCK/CLK sync
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            csn1     <= 1'b1;
            csn2     <= 1'b1;
            sck1     <= 1'b0;
            sck2     <= 1'b0;
            sck_prev <= 1'b0;
            mosi1    <= 1'b0;
            mosi2    <= 1'b0;
            run1     <= 1'b0;
            run2     <= 1'b0;
        end else begin
            csn1 <= cs_n; csn2 <= csn1;
            sck1 <= sck; sck2 <= sck1; sck_prev <= sck2;
            mosi1 <= mosi; mosi2 <= mosi1;
            run1 <= en_run; run2 <= run1;
        end
    end

    wire pos_sck   = sck2 & ~sck_prev; // posedge for sck
    wire csn_act   = ~csn2;            // is csn in action
    wire exec_mode = csn2 & run2;      // execute mode when cs_n high and en_run high

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mem_we   <= 1'b0;
            datin    <= 8'h00;
            ram_addr <= {ADDRw{1'b0}};
            ram_dout <= 8'h00;
            bit_cnt  <= 3'd0;
        end else begin
            if (mem_we)
                ram_addr <= ram_addr + {{(ADDRw - 1){1'b0}}, 1'b1};

            mem_we <= 1'b0;

            if (csn_act && !exec_mode) begin
                if (pos_sck) begin
                    datin <= {datin[6:0], mosi2};

                    if (bit_cnt == 3'd7) begin
                        mem_we   <= 1'b1;
                        ram_dout <= {datin[6:0], mosi2};
                        bit_cnt  <= 3'd0;
                    end else begin
                        bit_cnt <= bit_cnt + 3'd1;
                    end
                end
            end else begin
                bit_cnt <= 3'd0;
            end
        end
    end

endmodule
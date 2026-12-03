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

    reg [7:0] datin = 8'h00; // data in from spi
    
    reg [2:0] bit_cnt = 3'd0; // bit counter
    reg data_rst = 1'b0; // data reset
    reg full_byte = 1'b0; // check if full byte has been written

    reg csn1; reg csn2; reg csn_prev; // states for cs_n
    reg sck1; reg sck2; reg sck_prev; // states for sck
    reg mosi1; reg mosi2; reg mosi_prev; // states for mosi
    reg run1; reg run2; // synchronized en_run states

    // SCK/CLK sync
    always @(posedge clk) begin
        if (!rst_n) begin
            csn1 <= 1'b1;
            csn2 <= 1'b1;
            csn_prev <= 1'b1;

            sck1 <= 1'b0;
            sck2 <= 1'b0;
            sck_prev <= 1'b0;

            mosi1 <= 1'b0;
            mosi2 <= 1'b0;
            mosi_prev <= 1'b0;

            run1 <= 1'b0;
            run2 <= 1'b0;
        end else begin
            csn1 <= cs_n; csn2 <= csn1; csn_prev <= csn2;
            sck1 <= sck; sck2 <= sck1; sck_prev <= sck2;
            mosi1 <= mosi; mosi2 <= mosi1; mosi_prev <= mosi2;
            run1 <= en_run; run2 <= run1;
        end
    end

    wire pos_sck = (sck2 == 1'b1) && !sck_prev; // posedge for sck
    
    wire csn_act = (csn2 == 1'b0); // is csn in action
    wire pos_cs = (csn2 == 1'b1) && !csn_prev; // posedge for csn
    wire exec_mode = csn2 & run2; // execute mode when cs_n high and en_run high

    always @(posedge clk) begin
        if (!rst_n) begin
            mem_we    <= 1'b0;
            datin     <= 8'h00;
            ram_addr  <= { (ADDRw){1'b0} };
            ram_dout  <= 8'h00;
            bit_cnt   <= 3'd0;
            full_byte <= 1'b0;
            data_rst  <= 1'b0;
        end else begin
            mem_we <= 1'b0;

            if (csn_act && !exec_mode) begin
                if (data_rst == 1'b1) begin
                    datin <= 8'h00;
                    data_rst <= 1'b0;
                end

                if (pos_sck) begin
                    datin <= {datin[6:0], mosi2};

                    if (bit_cnt == 3'd7) begin
                        mem_we    <= 1'b1;
                        ram_dout  <= {datin[6:0], mosi2};
                        full_byte <= 1'b1;
                        bit_cnt   <= 3'd0;
                        data_rst  <= 1'b1;
                    end else begin
                        bit_cnt <= bit_cnt + 3'd1;
                    end
                end
            end else begin
                bit_cnt <= 3'd0;
                data_rst <= 1'b0;

                if (mem_we)
                    ram_addr <= ram_addr + { (ADDRw-1) {1'b0}, 1'b1 };
            end
        end
    end

endmodule
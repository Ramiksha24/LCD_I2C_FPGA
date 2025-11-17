`timescale 1ns / 1ps

module clk_div(
    input wire clk,           // 200 MHz system clock
    input wire reset,         // Active-high reset
    input wire scl_en,        // Enable signal
    output reg scl_tick       // Tick output
);

    // For 100 kHz I2C with 200 MHz clock:
    // 200 MHz / 500 = 400 kHz tick rate
    // 4 ticks per I2C bit = 100 kHz I2C clock
    localparam integer SCL_DIV = 250;
    
    reg [8:0] clk_count;
    
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            clk_count <= 9'd0;
            scl_tick  <= 1'b0;
        end
        else if (scl_en) begin
            if (clk_count == (SCL_DIV - 1)) begin
                clk_count <= 9'd0;
                scl_tick  <= 1'b1;
            end
            else begin
                clk_count <= clk_count + 1'b1;
                scl_tick  <= 1'b0;
            end
        end
        else begin
            clk_count <= 9'd0;
            scl_tick  <= 1'b0;
        end
    end

endmodule

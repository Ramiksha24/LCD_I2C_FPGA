module lcd_top (
    input wire clk_200mhz,
    input wire btn_reset,
    input wire btn_write,
    output wire lcd_scl,
    inout wire lcd_sda,
    output wire led_busy,
    output wire led_done,
    output wire led_ack_error,
    output wire [3:0] led_debug_state  // Shows current state
    
);

    wire reset = ~btn_reset;  // Active low button -> active high reset
    wire busy;
    wire write_done;
    wire ack_error;
    wire [3:0] debug_state;
    wire [3:0] dbg_state       = debug_state;
    wire dbg_done        = write_done;
    wire dbg_busy        = busy;
    wire dbg_scl         = lcd_scl;
    wire dbg_sda         = lcd_sda;
    wire dbg_init_done;   // output from lcd_writer
    
    // Debounced button with edge detection
    reg [19:0] debounce_cnt;
    reg btn_stable;
    reg [2:0] write_sync;
    
    ila_0 ila_inst (
    .clk(clk_200mhz),     // ILA sampling clock (200 MHz)
    .probe0(dbg_state),   // 4 bits
    .probe1(dbg_done),    // 1 bit
    .probe2(dbg_scl),     // 1 bit
    .probe3(dbg_sda),     // 1 bit
    .probe4(dbg_init_done) // 1 bit
);
    // Button debouncing (20ms at 200MHz = 4,000,000 cycles)
    always @(posedge clk_200mhz or posedge reset) begin
        if (reset) begin
            debounce_cnt <= 20'd0;
            btn_stable <= 1'b1;  // Buttons are active low
        end
        else begin
            if (~btn_write == btn_stable) begin
                debounce_cnt <= 20'd0;
            end
            else if (debounce_cnt < 20'd4_000_000) begin
                debounce_cnt <= debounce_cnt + 1'b1;
            end
            else begin
                btn_stable <= ~btn_write;
            end
        end
    end
    
    // Edge detection on stable button
    always @(posedge clk_200mhz or posedge reset) begin
        if (reset) begin
            write_sync <= 3'b000;
        end
        else begin
            write_sync <= {write_sync[1:0], btn_stable};
        end
    end
    
    // Rising edge detection (button press)
    wire start_write = (write_sync[1] && !write_sync[2]) && !busy;
    
    lcd_writer lcd (
        .clk(clk_200mhz),
        .reset(reset),
        .start_write(start_write),
        .scl(lcd_scl),
        .sda(lcd_sda),
        .busy(busy),
        .write_done(write_done),
        .ack_error(ack_error),
        .debug_state(debug_state),
        .init_complete_flag(dbg_init_done)
    );
    
    assign led_busy = busy;
    assign led_done = write_done;
    assign led_ack_error = ack_error;
    assign led_debug_state = debug_state;

endmodule

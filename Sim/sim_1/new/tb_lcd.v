`timescale 1ns / 1ps

// Very simple testbench - just watches the signals
module tb_lcd_top;

    // Signals
    reg clk;
    reg btn_reset;
    reg btn_write;
    wire lcd_scl;
    wire lcd_sda;
    wire led_busy;
    wire led_done;
    
    // Pull-up on SDA (simulates real hardware)
    pullup(lcd_sda);
    
    // Instantiate the design
    lcd_top dut (
        .clk_200mhz(clk),
        .btn_reset(btn_reset),
        .btn_write(btn_write),
        .lcd_scl(lcd_scl),
        .lcd_sda(lcd_sda),
        .led_busy(led_busy),
        .led_done(led_done)
    );
    
    // Generate 200 MHz clock (5ns period)
    initial begin
        clk = 0;
        forever #2.5 clk = ~clk;
    end
    
    // Test sequence
    initial begin
        // Initial state
        btn_reset = 0;  // Active LOW button (pressed)
        btn_write = 1;  // Active LOW button (not pressed)
        
        // Reset
        #100;
        btn_reset = 1;  // Release reset
        #1000;
        
        // Press write button
        $display("Time=%0t: Pressing WRITE button", $time);
        btn_write = 0;  // Press button
        #100;
        btn_write = 1;  // Release button
        
        // Wait and watch
        wait(led_busy == 1);
        $display("Time=%0t: LCD is BUSY (initialization + writing)", $time);
        
        wait(led_done == 1);
        $display("Time=%0t: LCD DONE! Hello World written!", $time);
        
        // Run a bit more then finish
        #100000;
        $display("Time=%0t: Test Complete!", $time);
        $finish;
    end
    
    // Monitor key signals
    initial begin
        $monitor("Time=%0t | BUSY=%b | DONE=%b | SCL=%b | SDA=%b", 
                 $time, led_busy, led_done, lcd_scl, lcd_sda);
    end
    
    // Optional: Create VCD file for viewing waveforms
    initial begin
        $dumpfile("lcd_test.vcd");
        $dumpvars(0, tb_lcd_top);
    end
    
    // Timeout safety
    initial begin
        #100_000_000;  // 100ms timeout
        $display("TIMEOUT - Test took too long!");
        $finish;
    end

endmodule
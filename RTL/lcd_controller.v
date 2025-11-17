module lcd_controller(
    input wire clk,
    input wire reset,
    input wire start,
    input wire [7:0] char_data,
    input wire cmd_mode,
    output wire scl,
    inout wire sda,
    output reg busy,
    output reg done,
    output reg ack_error,
    output wire init_complete_flag
);
 
    localparam [6:0] LCD_ADDR = 7'h27;  
    
    localparam Rs_cmd = 1'b0;
    localparam Rs_data = 1'b1;
    localparam RW_Write = 1'b0;
    localparam En_low = 1'b0;
    localparam En_high = 1'b1;
    localparam Bk_ON = 1'b1;
    
    localparam DELAY_50MS   = 32'd10_000_000;
    localparam DELAY_5MS    = 32'd1_000_000;
    localparam DELAY_150US  = 32'd30_000;
    localparam DELAY_2MS    = 32'd400_000;
    localparam DELAY_50US   = 32'd10_000;
    
    localparam CMD_CLEAR        = 8'h01;
    localparam CMD_HOME         = 8'h02;
    localparam CMD_ENTRY_MODE   = 8'h06;
    localparam CMD_DISPLAY_OFF  = 8'h08;
    localparam CMD_DISPLAY_ON   = 8'h0C;
    localparam CMD_FUNCTION_SET = 8'h28;
    localparam CMD_4BIT_INIT    = 8'h02;
    localparam CMD_8BIT_INIT    = 8'h03;
    
    localparam [5:0] 
        IDLE = 6'd0,
        INIT_POWER_ON = 6'd1,
        INIT_8BIT_1 = 6'd2,
        INIT_8BIT_2 = 6'd3,
        INIT_8BIT_3 = 6'd4,
        INIT_4BIT = 6'd5,
        INIT_FUNC_SET = 6'd6,
        INIT_DISPLAY_OFF = 6'd7,
        INIT_CLEAR = 6'd8,
        INIT_ENTRY = 6'd9,
        INIT_DISPLAY_ON = 6'd10,
        INIT_COMPLETE = 6'd11,
        SEND_HIGH_EN = 6'd12,
        WAIT_HIGH_EN = 6'd13,
        SEND_HIGH_EN_LOW = 6'd14,
        WAIT_HIGH_EN_LOW = 6'd15,
        SEND_LOW_EN = 6'd16,
        WAIT_LOW_EN = 6'd17,
        SEND_LOW_EN_LOW = 6'd18,
        WAIT_LOW_EN_LOW = 6'd19,
        DELAY_WAIT = 6'd20,
        COMPLETE = 6'd21;
    
    reg [5:0] state, next_state, prev_state;
    
    reg i2c_start;
    reg [7:0] i2c_data;
    wire i2c_done;
    wire i2c_ack_error;
    reg [7:0] current_data;
    reg current_rs;
    reg init_complete_flag;
    reg [31:0] delay_counter;
    reg [31:0] delay_target;
    reg send_low_nibble;
    
    i2c_master_lcd i2c_master (
        .clk(clk),
        .reset(reset),
        .start(i2c_start),
        .slave_addr(LCD_ADDR),
        .data(i2c_data),
        .scl(scl),
        .sda(sda),
        .done(i2c_done),
        .ack_error(i2c_ack_error)
    );
    
    function [7:0] build_LCD_BYTE;
        input [3:0] nibble;
        input rs;
        input en;
        input bl;
        begin
            build_LCD_BYTE = {nibble, bl, en, RW_Write, rs};
        end
    endfunction
    
    // State register with previous state tracking
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            state <= IDLE;
            prev_state <= IDLE;
        end
        else begin
            prev_state <= state;
            state <= next_state;
        end
    end
    
    // Datapath
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            busy <= 1'b0;
            done <= 1'b0;
            ack_error <= 1'b0;
            i2c_start <= 1'b0;
            i2c_data <= 8'h00;
            current_data <= 8'h00;
            current_rs <= Rs_cmd;
            init_complete_flag <= 1'b0;
            delay_counter <= 32'd0;
            delay_target <= 32'd0;
            send_low_nibble <= 1'b0;
        end
        else begin
            i2c_start <= 1'b0;
            done <= 1'b0;
            
            // Capture I2C errors
            if (i2c_ack_error && state != IDLE) begin
                ack_error <= 1'b1;
            end
            
            case (state) 
                IDLE: begin
                    busy <= 1'b0;
                    delay_counter <= 32'd0;
                    
                    if (start) begin
                        busy <= 1'b1;
                        ack_error <= 1'b0;  // Clear on new transaction
                        current_data <= char_data;
                        current_rs <= cmd_mode ? Rs_cmd : Rs_data;
                        send_low_nibble <= 1'b1;
                    end 
                end 
                
                INIT_POWER_ON: begin
                    busy <= 1'b1;
                    if (delay_counter == 0) begin
                        delay_target <= DELAY_50MS;
                    end
                    if (delay_counter < delay_target)
                        delay_counter <= delay_counter + 1;
                    else
                        delay_counter <= 32'd0;
                end
                
                INIT_8BIT_1: begin
                    if (delay_counter == 0) begin
                        current_data <= {CMD_8BIT_INIT, 4'h0};
                        current_rs <= Rs_cmd;
                        send_low_nibble <= 1'b0;
                        delay_target <= DELAY_5MS;
                    end
                end
                
                INIT_8BIT_2: begin
                    if (delay_counter == 0) begin
                        current_data <= {CMD_8BIT_INIT, 4'h0};
                        current_rs <= Rs_cmd;
                        send_low_nibble <= 1'b0;
                        delay_target <= DELAY_150US;
                    end
                end
                
                INIT_8BIT_3: begin
                    if (delay_counter == 0) begin
                        current_data <= {CMD_8BIT_INIT, 4'h0};
                        current_rs <= Rs_cmd;
                        send_low_nibble <= 1'b0;
                        delay_target <= DELAY_150US;
                    end
                end
                
                INIT_4BIT: begin
                    if (delay_counter == 0) begin
                        current_data <= {CMD_4BIT_INIT, 4'h0};
                        current_rs <= Rs_cmd;
                        send_low_nibble <= 1'b0;
                        delay_target <= DELAY_150US;
                    end
                end
                
                INIT_FUNC_SET: begin
                    if (delay_counter == 0) begin
                        current_data <= CMD_FUNCTION_SET;
                        current_rs <= Rs_cmd;
                        send_low_nibble <= 1'b1;
                        delay_target <= DELAY_50US;
                    end
                end
                
                INIT_DISPLAY_OFF: begin
                    if (delay_counter == 0) begin
                        current_data <= CMD_DISPLAY_OFF;
                        current_rs <= Rs_cmd;
                        send_low_nibble <= 1'b1;
                        delay_target <= DELAY_50US;
                    end
                end
                
                INIT_CLEAR: begin
                    if (delay_counter == 0) begin
                        current_data <= CMD_CLEAR;
                        current_rs <= Rs_cmd;
                        send_low_nibble <= 1'b1;
                        delay_target <= DELAY_2MS;
                    end
                end
                
                INIT_ENTRY: begin
                    if (delay_counter == 0) begin
                        current_data <= CMD_ENTRY_MODE;
                        current_rs <= Rs_cmd;
                        send_low_nibble <= 1'b1;
                        delay_target <= DELAY_50US;
                    end
                end
                
                INIT_DISPLAY_ON: begin
                    if (delay_counter == 0) begin
                        current_data <= CMD_DISPLAY_ON;
                        current_rs <= Rs_cmd;
                        send_low_nibble <= 1'b1;
                        delay_target <= DELAY_50US;
                    end
                end
                
                INIT_COMPLETE: begin
                    init_complete_flag <= 1'b1;
                    delay_counter <= 32'd0;
                end
                
                SEND_HIGH_EN: begin
                    i2c_data <= build_LCD_BYTE(current_data[7:4], current_rs, En_high, Bk_ON);
                    i2c_start <= 1'b1;
                end 
                
                WAIT_HIGH_EN: begin 
                    // Wait for I2C
                end
                
                SEND_HIGH_EN_LOW: begin
                    i2c_data <= build_LCD_BYTE(current_data[7:4], current_rs, En_low, Bk_ON);
                    i2c_start <= 1'b1;
                end
                
                WAIT_HIGH_EN_LOW: begin
                    // Wait
                end
                
                SEND_LOW_EN: begin
                    i2c_data <= build_LCD_BYTE(current_data[3:0], current_rs, En_high, Bk_ON);
                    i2c_start <= 1'b1;
                end
                
                WAIT_LOW_EN: begin
                    // Wait
                end
                
                SEND_LOW_EN_LOW: begin
                    i2c_data <= build_LCD_BYTE(current_data[3:0], current_rs, En_low, Bk_ON);
                    i2c_start <= 1'b1;
                end
                
                WAIT_LOW_EN_LOW: begin
                    // Wait
                end
                  
                DELAY_WAIT: begin
                    if (delay_counter < delay_target) 
                        delay_counter <= delay_counter + 1;
                    else
                        delay_counter <= 32'd0;
                end 
                    
                COMPLETE: begin
                    done <= 1'b1;
                    if (delay_counter < DELAY_50US)
                        delay_counter <= delay_counter + 1;
                    else
                        delay_counter <= 32'd0;
                end
                    
                default: begin
                    // Error recovery
                end
            endcase
        end
    end
    
    // Next state logic - FIXED
    always @(*) begin
        next_state = state;
        
        case (state)
            IDLE: begin
                if (start) begin
                    if (!init_complete_flag)
                        next_state = INIT_POWER_ON;
                    else
                        next_state = SEND_HIGH_EN;
                end
            end
            
            INIT_POWER_ON: begin
                if (delay_counter >= delay_target)
                    next_state = INIT_8BIT_1;
            end
            
            INIT_8BIT_1, INIT_8BIT_2, INIT_8BIT_3, INIT_4BIT,
            INIT_FUNC_SET, INIT_DISPLAY_OFF, INIT_CLEAR, 
            INIT_ENTRY, INIT_DISPLAY_ON: begin
                if (delay_counter == 0)
                    next_state = SEND_HIGH_EN;
            end
            
            INIT_COMPLETE: begin
                next_state = COMPLETE;
            end
            
            SEND_HIGH_EN: begin
                next_state = WAIT_HIGH_EN;
            end
            
            WAIT_HIGH_EN: begin
                if (i2c_done)
                    next_state = SEND_HIGH_EN_LOW;
            end
            
            SEND_HIGH_EN_LOW: begin
                next_state = WAIT_HIGH_EN_LOW;
            end
            
            WAIT_HIGH_EN_LOW: begin
                if (i2c_done) begin
                    if (send_low_nibble)
                        next_state = SEND_LOW_EN;
                    else
                        next_state = DELAY_WAIT;
                end
            end
            
            SEND_LOW_EN: begin
                next_state = WAIT_LOW_EN;
            end
            
            WAIT_LOW_EN: begin
                if (i2c_done)
                    next_state = SEND_LOW_EN_LOW;
            end
            
            SEND_LOW_EN_LOW: begin
                next_state = WAIT_LOW_EN_LOW;
            end
            
            WAIT_LOW_EN_LOW: begin
                if (i2c_done)
                    next_state = DELAY_WAIT;
            end
            
            DELAY_WAIT: begin
                if (delay_counter >= delay_target) begin
                    if (!init_complete_flag) begin
                        // Use prev_state to determine next init step
                        case (prev_state)
                            INIT_8BIT_1: next_state = INIT_8BIT_2;
                            INIT_8BIT_2: next_state = INIT_8BIT_3;
                            INIT_8BIT_3: next_state = INIT_4BIT;
                            INIT_4BIT: next_state = INIT_FUNC_SET;
                            INIT_FUNC_SET: next_state = INIT_DISPLAY_OFF;
                            INIT_DISPLAY_OFF: next_state = INIT_CLEAR;
                            INIT_CLEAR: next_state = INIT_ENTRY;
                            INIT_ENTRY: next_state = INIT_DISPLAY_ON;
                            INIT_DISPLAY_ON: next_state = INIT_COMPLETE;
                            default: next_state = COMPLETE;
                        endcase
                    end
                    else begin
                        next_state = COMPLETE;
                    end
                end
            end
            
            COMPLETE: begin
                if (delay_counter >= DELAY_50US)
                    next_state = IDLE;
            end
            
            default: begin
                next_state = IDLE;
            end
        endcase
    end

endmodule
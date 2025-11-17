module lcd_writer (
    input wire clk,
    input wire reset,
    input wire start_write,
    output wire scl,
    inout wire sda,
    output wire busy,
    output reg write_done,
    output reg ack_error,
    output wire [3:0] debug_state,
    output wire init_complete_flag
);
    reg lcd_start;
    reg [7:0] lcd_char;
    reg lcd_cmd_mode;
    wire lcd_busy;
    wire lcd_done;
    wire lcd_ack_error;
    
    lcd_controller lcd_ctrl (
        .clk(clk),
        .reset(reset),
        .start(lcd_start),
        .char_data(lcd_char),
        .cmd_mode(lcd_cmd_mode),
        .scl(scl),
        .sda(sda),
        .busy(lcd_busy),
        .done(lcd_done),
        .ack_error(lcd_ack_error),
        .init_complete_flag(init_complete_flag)
    );
    
    assign busy = (state != IDLE) || lcd_busy;
    assign debug_state = state;
    
    localparam STR_LEN = 12;
    reg [7:0] hello_string [0:STR_LEN-1];
    
    initial begin
        hello_string[0]  = "H";
        hello_string[1]  = "e";
        hello_string[2]  = "l";
        hello_string[3]  = "l";
        hello_string[4]  = "o";
        hello_string[5]  = " ";
        hello_string[6]  = "W";
        hello_string[7]  = "o";
        hello_string[8]  = "r";
        hello_string[9]  = "l";
        hello_string[10] = "d";
        hello_string[11] = "!";
    end
    
    localparam [3:0]
        IDLE          = 4'd0,
        START_INIT    = 4'd1,
        WAIT_INIT     = 4'd2,
        SET_CURSOR    = 4'd3,
        WAIT_CURSOR   = 4'd4,
        DELAY_BEFORE_WRITE = 4'd5,
        WRITE_CHAR    = 4'd6,
        WAIT_CHAR     = 4'd7,
        INTER_CHAR_DELAY = 4'd8,
        DONE_ST       = 4'd9,
        ERROR_ST      = 4'd10;
    
    reg [3:0] state;
    reg [7:0] char_index;
    reg [31:0] delay_counter;
    reg init_done_flag;
    
    localparam DELAY_100MS = 32'd20_000_000;
    localparam DELAY_1MS   = 32'd200_000;
    localparam DELAY_100US = 32'd20_000;
    
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            state <= IDLE;
            lcd_start <= 1'b0;
            lcd_char <= 8'h00;
            lcd_cmd_mode <= 1'b0;
            char_index <= 8'd0;
            write_done <= 1'b0;
            delay_counter <= 32'd0;
            init_done_flag <= 1'b0;
            ack_error <= 1'b0;
        end
        else begin
            // Capture any ACK errors
            if (lcd_ack_error && state != IDLE && state != ERROR_ST) begin
                ack_error <= 1'b1;
            end
            
            case (state)
                IDLE: begin
                    lcd_start <= 1'b0;
                    write_done <= 1'b0;
                    char_index <= 8'd0;
                    delay_counter <= 32'd0;
                    
                    if (start_write) begin
                        ack_error <= 1'b0;  // Clear error flag on new start
                        if (!init_done_flag) begin
                            state <= START_INIT;
                        end
                        else begin
                            state <= SET_CURSOR;
                        end
                    end
                end
                
                START_INIT: begin
                    lcd_start <= 1'b1;
                    lcd_cmd_mode <= 1'b1;
                    lcd_char <= 8'h01;
                    state <= WAIT_INIT;
                end
                
                WAIT_INIT: begin
                    lcd_start <= 1'b0;
                    if (lcd_done) begin
                        if (lcd_ack_error) begin
                            state <= ERROR_ST;
                        end
                        else begin
                            init_done_flag <= 1'b1;
                            delay_counter <= 32'd0;
                            state <= DELAY_BEFORE_WRITE;
                        end
                    end
                end
                
                SET_CURSOR: begin
                    lcd_start <= 1'b1;
                    lcd_cmd_mode <= 1'b1;
                    lcd_char <= 8'h80;
                    state <= WAIT_CURSOR;
                end
                
                WAIT_CURSOR: begin
                    lcd_start <= 1'b0;
                    if (lcd_done) begin
                        if (lcd_ack_error) begin
                            state <= ERROR_ST;
                        end
                        else begin
                            delay_counter <= 32'd0;
                            state <= DELAY_BEFORE_WRITE;
                        end
                    end
                end
                
                DELAY_BEFORE_WRITE: begin
                    if (delay_counter < DELAY_1MS) begin
                        delay_counter <= delay_counter + 1;
                    end
                    else begin
                        delay_counter <= 32'd0;
                        state <= WRITE_CHAR;
                    end
                end
                
                WRITE_CHAR: begin
                    if (char_index < STR_LEN) begin
                        lcd_start <= 1'b1;
                        lcd_cmd_mode <= 1'b0;
                        lcd_char <= hello_string[char_index];
                        state <= WAIT_CHAR;
                    end
                    else begin
                        state <= DONE_ST;
                    end
                end
                
                WAIT_CHAR: begin
                    lcd_start <= 1'b0;
                    if (lcd_done) begin
                        if (lcd_ack_error) begin
                            state <= ERROR_ST;
                        end
                        else begin
                            char_index <= char_index + 1;
                            delay_counter <= 32'd0;
                            state <= INTER_CHAR_DELAY;
                        end
                    end
                end
                
                INTER_CHAR_DELAY: begin
                    if (delay_counter < DELAY_100US) begin
                        delay_counter <= delay_counter + 1;
                    end
                    else begin
                        state <= WRITE_CHAR;
                    end
                end
                
                DONE_ST: begin
                    write_done <= 1'b1;
                    // Stay here until reset or new start
                end
                
                ERROR_ST: begin
                    // Stay in error state - ack_error LED will be lit
                    write_done <= 1'b0;
                end
                
                default: state <= IDLE;
            endcase
        end
    end
endmodule

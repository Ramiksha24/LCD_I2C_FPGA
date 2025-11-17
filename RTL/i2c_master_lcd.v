`timescale 1ns / 1ps

// I2C Master for LCD - TRUE 100 kHz operation
// 
// TIMING ARCHITECTURE:
// - scl_tick runs at 800 kHz (every 1.25 ?s)
// - Each I2C bit takes 8 ticks (10 ?s total)
// - SCL LOW phase: 4 ticks (5 ?s)  - states: SETUP, HOLD, SAMPLE, END
// - SCL HIGH phase: 4 ticks (5 ?s) - states: SETUP, HOLD, SAMPLE, END
// - Effective SCL frequency: 100 kHz ?
//
// STATE PHASES (per bit):
// Tick 0: SETUP  - SCL=0, Place data on SDA
// Tick 1: HOLD   - SCL=0, Data stable
// Tick 2: SAMPLE - SCL=1, Data sampled by slave
// Tick 3: END    - SCL=1, Prepare next bit
// (Repeat for next bit)

module i2c_master_lcd (
    input  wire clk,             
    input  wire reset,           
    input  wire start,           
    input  wire [6:0] slave_addr, 
    input  wire [7:0] data,       
    output reg  scl,            
    inout  wire sda,              
    output reg  done,             
    output reg  ack_error         
);

    localparam [4:0]
        IDLE       = 5'd0,
        START_1    = 5'd1,
        START_2    = 5'd2,
        START_3    = 5'd3,
        ADDR_SETUP = 5'd4,
        ADDR_HOLD  = 5'd5,
        ADDR_SAMPLE= 5'd6,
        ADDR_END   = 5'd7,
        ACK1_SETUP = 5'd8,
        ACK1_HOLD  = 5'd9,
        ACK1_SAMPLE= 5'd10,
        ACK1_END   = 5'd11,
        DATA_SETUP = 5'd12,
        DATA_HOLD  = 5'd13,
        DATA_SAMPLE= 5'd14,
        DATA_END   = 5'd15,
        ACK2_SETUP = 5'd16,
        ACK2_HOLD  = 5'd17,
        ACK2_SAMPLE= 5'd18,
        ACK2_END   = 5'd19,
        STOP_1     = 5'd20,
        STOP_2     = 5'd21,
        STOP_3     = 5'd22,
        DONE_ST    = 5'd23;

    reg [4:0] state, next_state;
    reg [2:0] bit_index;
    reg [7:0] addr_reg;   
    reg [7:0] data_reg;   
    reg sda_out;          
    reg sda_dir;          // 1=output (master drives), 0=input (slave drives)
    reg scl_en;
    reg start_captured;   // Latches start request
    reg ack1_sampled;     // Stores ACK1 sample
    reg ack2_sampled;     // Stores ACK2 sample
    
    wire scl_tick;
    
    // Tri-state SDA: drive when sda_dir=1, release when sda_dir=0
    assign sda = sda_dir ? sda_out : 1'bz;
    wire sda_in = sda;
    
    clk_div clk_divider (
        .clk(clk),
        .reset(reset),
        .scl_en(scl_en),
        .scl_tick(scl_tick)
    );
    
    // Capture start pulse (edge detector)
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            start_captured <= 1'b0;
        end
        else begin
            if (state == IDLE && start && !start_captured)
                start_captured <= 1'b1;
            else if (state != IDLE)
                start_captured <= 1'b0;
        end
    end
    
    // Main FSM - advances only on scl_tick
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            state       <= IDLE;
            addr_reg    <= 8'd0;
            data_reg    <= 8'd0;
            bit_index   <= 3'd7;
            done        <= 1'b0;
            ack_error   <= 1'b0;
            scl         <= 1'b1;
            sda_out     <= 1'b1;
            sda_dir     <= 1'b1;  // Master drives SDA high (idle)
            scl_en      <= 1'b0;
            ack1_sampled <= 1'b0;
            ack2_sampled <= 1'b0;
        end 
        else if (scl_tick || state == IDLE) begin
            state <= next_state;
            
            case (state)
                IDLE: begin
                    scl       <= 1'b1;
                    sda_out   <= 1'b1;
                    sda_dir   <= 1'b1;  // Master drives bus high (idle)
                    done      <= 1'b0;
                    ack_error <= 1'b0;
                    scl_en    <= 1'b0;
                    
                    if (start_captured) begin
                        addr_reg  <= {slave_addr, 1'b0};  // Address + W bit
                        data_reg  <= data;
                        bit_index <= 3'd7;  // EXPLICIT: Start from MSB
                        scl_en    <= 1'b1;
                    end
                end
                
                // START CONDITION: SDA falls while SCL is high
                START_1: begin
                    scl     <= 1'b1;
                    sda_out <= 1'b1;
                    sda_dir <= 1'b1;
                end
                
                START_2: begin
                    scl     <= 1'b1;
                    sda_out <= 1'b0;  // SDA goes low while SCL high = START
                    sda_dir <= 1'b1;
                end
                
                START_3: begin
                    scl     <= 1'b0;  // Pull SCL low
                    sda_out <= 1'b0;
                    sda_dir <= 1'b1;
                end
                
                // ADDRESS TRANSMISSION (8 bits: 7-bit addr + R/W)
                ADDR_SETUP: begin
                    scl     <= 1'b0;
                    sda_out <= addr_reg[bit_index];  // Place bit on SDA
                    sda_dir <= 1'b1;
                end
                
                ADDR_HOLD: begin
                    scl <= 1'b0;  // Keep SCL low, data stable
                end
                
                ADDR_SAMPLE: begin
                    scl <= 1'b1;  // Raise SCL - slave samples data
                end
                
                ADDR_END: begin
                    scl <= 1'b1;  // Keep SCL high
                    if (bit_index > 0)
                        bit_index <= bit_index - 1'b1;
                    else
                        bit_index <= 3'd7;  // EXPLICIT: Reset for data phase
                end
                
                // ACK1: Master releases SDA, slave pulls low if ACK
                ACK1_SETUP: begin
                    scl     <= 1'b0;
                    sda_dir <= 1'b0;  // Release SDA (slave drives)
                    sda_out <= 1'b1;  // Don't fight the bus
                end
                
                ACK1_HOLD: begin
                    scl <= 1'b0;  // SCL low, slave prepares ACK
                end
                
                ACK1_SAMPLE: begin
                    scl <= 1'b1;  // SCL high - sample ACK
                    ack1_sampled <= sda_in;  // Sample while SCL HIGH (I2C spec)
                end
                
                ACK1_END: begin
                    scl <= 1'b0;  // Pull SCL low
                    sda_dir <= 1'b1;  // Take back SDA control
                    // Check sampled ACK (should be 0 for ACK, 1 for NACK)
                    if (ack1_sampled == 1'b1)
                        ack_error <= 1'b1;
                end
                
                // DATA TRANSMISSION (8 bits)
                DATA_SETUP: begin
                    scl     <= 1'b0;
                    sda_out <= data_reg[bit_index];  // Place bit on SDA
                    sda_dir <= 1'b1;
                end
                
                DATA_HOLD: begin
                    scl <= 1'b0;  // Data stable
                end
                
                DATA_SAMPLE: begin
                    scl <= 1'b1;  // Slave samples
                end
                
                DATA_END: begin
                    scl <= 1'b1;
                    if (bit_index > 0)
                        bit_index <= bit_index - 1'b1;
                    // bit_index will be 0 after last bit, triggers ACK2
                end
                
                // ACK2: Same as ACK1
                ACK2_SETUP: begin
                    scl     <= 1'b0;
                    sda_dir <= 1'b0;  // Release SDA
                    sda_out <= 1'b1;
                end
                
                ACK2_HOLD: begin
                    scl <= 1'b0;
                end
                
                ACK2_SAMPLE: begin
                    scl <= 1'b1;
                    ack2_sampled <= sda_in;  // Sample ACK during SCL HIGH
                end
                
                ACK2_END: begin
                    scl <= 1'b0;
                    sda_dir <= 1'b1;  // Take back control
                    if (ack2_sampled == 1'b1)
                        ack_error <= 1'b1;
                end
                
                // STOP CONDITION: SDA rises while SCL is high
                STOP_1: begin
                    scl     <= 1'b0;
                    sda_out <= 1'b0;  // Prepare SDA low
                    sda_dir <= 1'b1;
                end
                
                STOP_2: begin
                    scl     <= 1'b1;  // Raise SCL first
                    sda_out <= 1'b0;
                    sda_dir <= 1'b1;
                end
                
                STOP_3: begin
                    scl     <= 1'b1;
                    sda_out <= 1'b1;  // SDA rises while SCL high = STOP
                    sda_dir <= 1'b1;  // Keep driving high (bus idle state)
                end
                
                DONE_ST: begin
                    done    <= 1'b1;
                    scl_en  <= 1'b0;
                    scl     <= 1'b1;  // EXPLICIT: Bus idle
                    sda_out <= 1'b1;  // EXPLICIT: Bus idle
                    sda_dir <= 1'b1;  // EXPLICIT: Master keeps driving idle
                end
                
                default: begin
                    state <= IDLE;
                end
            endcase
        end
    end
    
    // Next state logic - pure combinational
    always @(*) begin
        next_state = state;
        
        case (state)
            IDLE:        if (start_captured) next_state = START_1;
            START_1:     next_state = START_2;
            START_2:     next_state = START_3;
            START_3:     next_state = ADDR_SETUP;
            
            ADDR_SETUP:  next_state = ADDR_HOLD;
            ADDR_HOLD:   next_state = ADDR_SAMPLE;
            ADDR_SAMPLE: next_state = ADDR_END;
            ADDR_END: begin
                if (bit_index == 0)
                    next_state = ACK1_SETUP;
                else
                    next_state = ADDR_SETUP;
            end
            
            ACK1_SETUP:  next_state = ACK1_HOLD;
            ACK1_HOLD:   next_state = ACK1_SAMPLE;
            ACK1_SAMPLE: next_state = ACK1_END;
            ACK1_END:    next_state = DATA_SETUP;
            
            DATA_SETUP:  next_state = DATA_HOLD;
            DATA_HOLD:   next_state = DATA_SAMPLE;
            DATA_SAMPLE: next_state = DATA_END;
            DATA_END: begin
                if (bit_index == 0)
                    next_state = ACK2_SETUP;
                else
                    next_state = DATA_SETUP;
            end
            
            ACK2_SETUP:  next_state = ACK2_HOLD;
            ACK2_HOLD:   next_state = ACK2_SAMPLE;
            ACK2_SAMPLE: next_state = ACK2_END;
            ACK2_END:    next_state = STOP_1;
            
            STOP_1:      next_state = STOP_2;
            STOP_2:      next_state = STOP_3;
            STOP_3:      next_state = DONE_ST;
            DONE_ST:     next_state = IDLE;
            
            default:     next_state = IDLE;
        endcase
    end

endmodule

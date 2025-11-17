# LCD I2C FPGA Interface

A Verilog-based implementation of an I²C LCD controller on FPGA using Vivado.  
Includes debounced button input, I²C master, LCD initialization, and debug-state monitoring.

---

## Features

- **I²C Master Controller**
  - START / STOP generation  
  - ACK / NACK handling  
  - Byte-level transmit logic  

- **LCD Initialization + Write Logic**

- **Button Debouncing**
  - 20 ms debounce on 200 MHz clock  

- **Debug Indicators**
  - `led_busy` — I²C transaction active  
  - `led_done` — Write complete  
  - `led_ack_error` — No ACK from LCD  
  - `led_debug_state[3:0]` — FSM debug state  

- **ILA (Integrated Logic Analyzer) Ready**
  - Probe: `debug_state`, `i2c_done`, `scl`, `sda`, `init_complete_flag`

---

---

## 🚀 Getting Started

### 1️⃣ Clone the repository

```bash
git clone https://github.com/Ramiksha24/LCD_I2C_FPGA.git



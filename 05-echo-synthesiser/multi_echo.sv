//------------------------------
// Module name: processor  (file: multi_echo.sv)
// Function:    Lab 6 Task 4 Step 3 - multiple echoes (feedback loop)
//              y = x - 1/2 * y(t - K), K = 8192 samples (~0.82 s at 10 kHz)
//------------------------------
module processor (
    input  logic       sysclk,       // 50 MHz system clock
    input  logic [9:0] data_in,      // from ADC (offset binary)
    input  logic       data_valid,   // from the ADC: high when a new sample is ready
    output logic [9:0] data_out      // to DAC (offset binary)
);
    parameter ADC_OFFSET = 10'd512;
    parameter DAC_OFFSET = 10'd512;

    logic signed [9:0]  x, y, echo;  // samples in 2's complement
    logic signed [10:0] sum;         // one extra bit so x - echo cannot overflow
    logic        [9:0]  q;           // y from K samples ago (FIFO output)
    logic               wren, rdreq, full;

    // ---- offset correction (right side of the diagram) ----
    assign x = data_in - ADC_OFFSET;                 // offset binary -> 2's complement

    // ---- rise_pulse: one write pulse per new sample ----
    rise_pulse PULSE (.clk(sysclk), .rst(1'b0), .in(data_valid), .pulse(wren));

    // ---- FSM: don't read until the FIFO has filled once ----
    typedef enum logic {FILLING, RUNNING} state_t;
    state_t fifo_state;
    initial fifo_state = FILLING;

    always_ff @(posedge sysclk)
        case (fifo_state)
            FILLING: if (full) fifo_state <= RUNNING;
            RUNNING:           fifo_state <= RUNNING;  // stay forever
        endcase

    // ---- the "&" gate: read on every write once the FIFO is full ----
    assign rdreq = wren & (fifo_state == RUNNING);

    // ---- 8192 x 10 FIFO ----
    fifo DELAY (
        .clock (sysclk),
        .data  (y),        // RED change 1: store the OUTPUT y (was x for the single echo)
        .wrreq (wren),
        .rdreq (rdreq),
        .q     (q),
        .full  (full)
    );

    // ---- echo synthesizer (feedback) ----
    assign echo = $signed(q) >>> 1;                 // x 1/2: arithmetic shift keeps the sign
    assign sum  = x - echo;                          // RED change 2: SUBTRACT the delayed echo

    // Not on the diagram: clip to the 10-bit range. In a feedback loop, a value that
    // wraps round (e.g. +600 becoming -424) would keep coming back as a loud click.
    always_comb
        if      (sum >  511) y = 10'sd511;           // clip at the top
        else if (sum < -512) y = 10'sb10_0000_0000;  // clip at the bottom (-512)
        else                 y = sum[9:0];

    // ---- back to offset binary for the DAC, once per sample ----
    always_ff @(posedge sysclk)
        if (wren)
            data_out <= y + DAC_OFFSET;

endmodule
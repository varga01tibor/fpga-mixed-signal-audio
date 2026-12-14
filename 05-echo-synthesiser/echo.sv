module processor (
    input  logic       sysclk,       // 50 MHz
    input  logic [9:0] data_in,      // from ADC
    input  logic       data_valid,   // from the ADC
    output logic [9:0] data_out      // to DAC
);
    parameter ADC_OFFSET = 10'd512;
    parameter DAC_OFFSET = 10'd512;

    logic signed [9:0] x, y, echo;
    logic        [9:0] q;            // delayed sample from FIFO
    logic              enable, full, rdreq;

    assign x = data_in - ADC_OFFSET;             // 2's complement input

    rise_pulse PULSE (.clk(sysclk), .rst(1'b0), .in(data_valid), .pulse(enable));

    // ---- 2-state FSM: don't read until the FIFO has filled once ----
    typedef enum logic {FILLING, RUNNING} state_t;
    state_t state;
    initial state = FILLING;

    always_ff @(posedge sysclk)
        case (state)
            FILLING: if (full) state <= RUNNING;
            RUNNING: state <= RUNNING;           // stay forever
        endcase

    assign rdreq = enable & (state == RUNNING);  // the "&" gate in the diagram

    // ---- delay line: 8192 x 10-bit FIFO ----
    fifo DELAY (
        .clock (sysclk),
        .data  (x),
        .wrreq (enable),                         // write every sample
        .rdreq (rdreq),
        .q     (q),
        .full  (full)
    );

    // ---- echo: y = x + 0.5 * x(t - K) ----
    assign echo = $signed(q) >>> 1;              // arithmetic shift = ÷2, keeps sign
    assign y    = x + echo;

    always_ff @(posedge sysclk)
        if (enable)
            data_out <= y + DAC_OFFSET;

endmodule
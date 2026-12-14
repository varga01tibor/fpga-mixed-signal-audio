//------------------------------------------------------------------------------
// rise_pulse.sv - one-cycle pulse after each rising edge of 'in'
//
// 'pulse' is high for exactly one clk cycle: the cycle after the first clock edge
// at which 'in' is seen high after being low. The processors use it to turn the
// ADC's 'idle' level (high once a new sample is ready) into one write per sample.
//------------------------------------------------------------------------------
module rise_pulse (
    input  logic clk,
    input  logic rst,      // synchronous
    input  logic in,
    output logic pulse
);
    logic in_q, in_qq;     // 'in' at the last two clock edges

    always_ff @(posedge clk)
        if (rst) {in_q, in_qq} <= 2'b00;
        else     {in_q, in_qq} <= {in, in_q};

    assign pulse = in_q & ~in_qq;

endmodule

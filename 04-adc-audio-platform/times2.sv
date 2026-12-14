//------------------------------
// Module name: processor  (file: times2.sv)
// Function:    Lab 6 Task 3 test-yourself - doubles the input (y = 2x),
//              clipped to the 10-bit range instead of wrapping round
//------------------------------
module processor (
    input  logic       sysclk,       // 50 MHz system clock
    input  logic [9:0] data_in,      // from ADC (offset binary)
    input  logic       data_valid,   // high when a new sample is ready
    output logic [9:0] data_out      // to DAC (offset binary)
);
    parameter ADC_OFFSET = 10'd512;
    parameter DAC_OFFSET = 10'd512;

    logic signed [9:0]  x, y;        // samples in 2's complement
    logic signed [10:0] x2;          // 2x needs 11 bits (-1024 ... +1022)
    logic               enable;

    // offset binary -> 2's complement (0 = silence)
    assign x  = data_in - ADC_OFFSET;

    // times 2: shift left by one bit into an 11-bit result, so nothing is lost yet
    assign x2 = {x, 1'b0};

    // clip to the 10-bit range instead of letting it wrap round
    always_comb
        if      (x2 >  511) y = 10'sd511;            // clip at the top
        else if (x2 < -512) y = 10'sb10_0000_0000;   // clip at the bottom (-512)
        else                y = x2[9:0];

    // one register load per sample
    rise_pulse PULSE (.clk(sysclk), .rst(1'b0), .in(data_valid), .pulse(enable));

    // 2's complement -> offset binary for the DAC
    always_ff @(posedge sysclk)
        if (enable)
            data_out <= y + DAC_OFFSET;

endmodule
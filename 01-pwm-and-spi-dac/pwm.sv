//------------------------------------------------------------------------------
// pwm.sv - pulse-width modulator
//
// A ramp counts 0, 1, ..., max and starts again, so one PWM period is max + 1
// clocks. The output is high while the ramp is below the duty value, which
// makes it high for 'duty' clocks of every period: duty = 0 is always low and
// duty > max is always high. 'load' takes a new duty value from data_in. The
// output is registered, so it follows the ramp one clock later.
//   e.g. max = 999 at 50 MHz -> 50 kHz PWM, duty in steps of 0.1 %
//------------------------------------------------------------------------------
module pwm #(
    parameter int WIDTH = 10
)(
    input  logic             clk,
    input  logic [WIDTH-1:0] data_in,          // new duty value
    input  logic             load,             // take data_in on this edge
    input  logic [WIDTH-1:0] max,              // last ramp value
    output logic             pwm_out
);
    logic [WIDTH-1:0] duty = '0;               // power-up values
    logic [WIDTH-1:0] ramp = '0;

    always_ff @(posedge clk) begin
        if (load)
            duty <= data_in;

        if (ramp == max)
            ramp <= '0;
        else
            ramp <= ramp + 1'b1;

        pwm_out <= (ramp < duty);
    end

endmodule

module task1_top (
    input  logic       MAX10_CLK1_50,
    input  logic [1:0] KEY,
    input  logic [9:0] SW,
    output logic [6:0] HEX0, HEX1, HEX2, HEX3,
    output logic       PWM_OUT
);

    logic [19:0] bcd;
    logic        tick_50k;

    tick_gen #(.PERIOD(1000)) CLKTICK (   // one tick every 1000 clocks
        .clk  (MAX10_CLK1_50),
        .rst  (~KEY[0]),
        .tick (tick_50k)
    );

    pwm #(.WIDTH(10)) PWM (
        .clk     (MAX10_CLK1_50),
        .data_in (SW),
        .load    (tick_50k),
        .max     (10'd999),
        .pwm_out (PWM_OUT)
    );

    bin2bcd #(.BITS(16), .DIGITS(5)) BIN2BCD (
        .bin ({6'b0, SW}),
        .bcd (bcd)
    );

    hexto7seg SEG0 (.in(bcd[3:0]),   .out(HEX0));
    hexto7seg SEG1 (.in(bcd[7:4]),   .out(HEX1));
    hexto7seg SEG2 (.in(bcd[11:8]),  .out(HEX2));
    hexto7seg SEG3 (.in(bcd[15:12]), .out(HEX3));
endmodule
module task3_top (
    input  logic       MAX10_CLK1_50,
    input  logic [1:0] KEY,
    input  logic [9:0] SW,
    output logic [6:0] HEX0, HEX1, HEX2, HEX3,
    output logic       PWM_OUT,
	 output logic 		  DAC_CS, DAC_SDI, DAC_SCK
);

    logic [19:0] bcd;
    logic        tick_50k;
	 logic [9:0]	  wave;
	 
	 ncounter #(.WIDTH(10)) CTR10 (
		  .clk   (MAX10_CLK1_50),
		  .rst   (~KEY[0]),
		  .en    (tick_50k),
		  .n 		(SW),
		  .count (wave)
	 );

    tick_gen #(.PERIOD(1000)) CLKTICK (   // one tick every 1000 clocks
        .clk  (MAX10_CLK1_50),
        .rst  (~KEY[0]),
        .tick (tick_50k)
    );

    pwm #(.WIDTH(10)) PWM (
        .clk     (MAX10_CLK1_50),
        .data_in (wave),
        .load    (tick_50k),
        .max     (10'd999),
        .pwm_out (PWM_OUT)
    );
	 
	 // same frames as the measured setup: 1 MHz SCK, 10 data bits then 2 zeros,
	 // and buffered VREF as the course's driver sent it (mcp4921_dac.sv explains
	 // why unbuffered suits VREF = 3.3 V better)
	 mcp4921_dac #(.SCK_HALF(25), .VREF_BUF(1'b1)) SPI2DAC (
	     .clk      (MAX10_CLK1_50),
	     .rst      (1'b0),
	     .start    (tick_50k),
	     .code     ({wave, 2'b00}),
	     .busy     (),
	     .done     (),
	     .dac_cs_n (DAC_CS),
	     .dac_sck  (DAC_SCK),
	     .dac_sdi  (DAC_SDI)
	 );

    bin2bcd #(.BITS(16), .DIGITS(5)) BIN2BCD (
        .bin ({6'b0, wave}),
        .bcd (bcd)
    );

    hexto7seg SEG0 (.in(bcd[3:0]),   .out(HEX0));
    hexto7seg SEG1 (.in(bcd[7:4]),   .out(HEX1));
    hexto7seg SEG2 (.in(bcd[11:8]),  .out(HEX2));
    hexto7seg SEG3 (.in(bcd[15:12]), .out(HEX3));
endmodule
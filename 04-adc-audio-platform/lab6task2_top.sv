module lab6task2_top (
    input  logic        MAX10_CLK1_50,
    input  logic [9:0]  SW,
    input  logic        ADC_DOUT,
    output logic        ADC_CS, ADC_CLK,
    output logic        DAC_CS, DAC_SDI, DAC_SCK,
    output logic [7:0]  HEX0, HEX1, HEX2, HEX3   // [7] = decimal point (low active)
);

    logic        tick_10k;
    logic [9:0]  data_in;      // from ADC
    logic [11:0] adc_code;     // 12-bit ADC result
    logic        data_valid;
    logic [21:0] product;
    logic [15:0] mv;
    logic [3:0]  bcd0, bcd1, bcd2, bcd3, bcd4;

    // 10 kHz sampling tick (divide by 5000)
    tick_gen #(.PERIOD(5000)) GEN_10K (   // one tick every 5000 clocks
        .clk  (MAX10_CLK1_50),
        .rst  (1'b0),
        .tick (tick_10k)
    );

    // Switches -> DAC -> VOUT (pin 8)
    // same frames as the measured setup: 1 MHz SCK, 10 data bits then 2 zeros,
    // and buffered VREF as the course's driver sent it (mcp4921_dac.sv explains
    // why unbuffered suits VREF = 3.3 V better)
    mcp4921_dac #(.SCK_HALF(25), .VREF_BUF(1'b1)) SPI_DAC (
        .clk      (MAX10_CLK1_50),
        .rst      (1'b0),
        .start    (tick_10k),
        .code     ({SW, 2'b00}),
        .busy     (),
        .done     (),
        .dac_cs_n (DAC_CS),
        .dac_sck  (DAC_SCK),
        .dac_sdi  (DAC_SDI)
    );

    // VIN (pin 2) -> ADC -> data_in
    mcp3201_adc #(.SCK_HALF(25)) SPI_ADC (   // 1 MHz SCK, 16 clocks per frame
        .clk      (MAX10_CLK1_50),
        .rst      (1'b0),
        .start    (tick_10k),
        .adc_dout (ADC_DOUT),
        .code     (adc_code),
        .idle     (data_valid),
        .done     (),
        .adc_cs_n (ADC_CS),
        .adc_sck  (ADC_CLK)
    );
    assign data_in = adc_code[11:2];   // top 10 of the 12 bits

    // Convert to mV: data_in * 3.3  (3.3 ~= 3379/1024)
    assign product = data_in * 12'd3379;
    assign mv      = product[21:10];

    bin2bcd #(.BITS(16), .DIGITS(5)) BCD_CONVERTER (
        .bin (mv),
        .bcd ({bcd4, bcd3, bcd2, bcd1, bcd0})
    );

    hexto7seg DISP0 (.out(HEX0[6:0]), .in(bcd0));
    hexto7seg DISP1 (.out(HEX1[6:0]), .in(bcd1));
    hexto7seg DISP2 (.out(HEX2[6:0]), .in(bcd2));
    hexto7seg DISP3 (.out(HEX3[6:0]), .in(bcd3));

    assign HEX3[7] = 1'b0;   // decimal point on: "V.mmm"
    assign HEX2[7] = 1'b1;
    assign HEX1[7] = 1'b1;
    assign HEX0[7] = 1'b1;

endmodule
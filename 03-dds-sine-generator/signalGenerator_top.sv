//------------------------------
// Module name: signalGenerator_top
// Function:    Challenge 3 - variable frequency sine wave generator.
//              The Lab 5 address counter adds SW[9:0] every 20 us (50 kHz) and its
//              value is used as the address of a 1K x 10 sine ROM -> DAC.
//              Frequency = SW x 50000/1024 Hz = SW x 48.83 Hz.
//              HEX4..HEX0 show the frequency in Hz (Step 4, stretched goal).
//              Hold KEY[0] for the ROM test (Step 2): SW = ROM address and
//              HEX3..HEX0 show the number stored there (compare with rom_data.mif).
//------------------------------
module signalGenerator_top (
    input  logic       MAX10_CLK1_50,              // 50 MHz system clock
    input  logic [1:0] KEY,                        // KEY[0] held = ROM test
    input  logic [9:0] SW,                         // frequency step (or ROM address in test)
    output logic [6:0] HEX0, HEX1, HEX2, HEX3, HEX4,
    output logic       DAC_CS, DAC_SDI, DAC_SCK    // DAC SPI signals
);
    logic        tick_50k;     // one tick per sample, every 20 us
    logic [9:0]  phase;        // address counter (the sawtooth from Lab 5)
    logic [9:0]  address;      // ROM address
    logic [9:0]  sine;         // ROM output, offset binary 1..1023
    logic        rom_test;     // high while KEY[0] is held
    logic [9:0]  step;         // SW folded about 512 (see Step 4 below)
    logic [21:0] f_x64;        // 64 x frequency
    logic [15:0] freq;         // frequency in Hz
    logic [15:0] shown;        // number for the 7-segment displays
    logic [19:0] bcd;

    assign rom_test = ~KEY[0];                     // keys are active low

    // ---- 50 kHz sample tick: 50 MHz / 1000 ----
    tick_gen #(.PERIOD(1000)) GEN_50K (   // one tick every 1000 clocks
        .clk  (MAX10_CLK1_50),
        .rst  (1'b0),
        .tick (tick_50k)
    );

    // ---- Lab 5 address counter: count <= count + SW on every tick ----
    ncounter #(.WIDTH(10)) ADDR_CTR (
        .clk   (MAX10_CLK1_50),
        .rst   (1'b0),
        .en    (tick_50k),
        .n     (SW),
        .count (phase)
    );

    assign address = rom_test ? SW : phase;

    // ---- 1K x 10 sine ROM made with the IP Catalog (ROM.v + rom_data.mif) ----
    ROM SINE_ROM (
        .address (address),
        .clock   (MAX10_CLK1_50),
        .q       (sine)
    );

    // ---- DAC: one new sample every tick ----
    // same frames as the measured setup: 1 MHz SCK, 10 data bits then 2 zeros,
    // and buffered VREF as the course's driver sent it (mcp4921_dac.sv explains
    // why unbuffered suits VREF = 3.3 V better)
    mcp4921_dac #(.SCK_HALF(25), .VREF_BUF(1'b1)) DAC (
        .clk      (MAX10_CLK1_50),
        .rst      (1'b0),
        .start    (tick_50k),
        .code     ({sine, 2'b00}),
        .busy     (),
        .done     (),
        .dac_cs_n (DAC_CS),
        .dac_sck  (DAC_SCK),
        .dac_sdi  (DAC_SDI)
    );

    // ---- Step 4: frequency in Hz ----
    // f = SW x 50000 / 1024 = SW x 3125 / 64, so multiply by 3125, then shift right 6.
    // Above SW = 512 the sine aliases (fewer than 2 samples per cycle): SW = 1024 - k
    // sounds exactly like SW = k, so fold SW back before converting.
    assign step  = SW[9] ? (10'd0 - SW) : SW;      // 1024 - SW when SW >= 512
    assign f_x64 = step * 22'd3125;
    assign freq  = (f_x64 + 22'd32) >> 6;          // +32 rounds to the nearest Hz

    assign shown = rom_test ? {6'b0, sine} : freq;

    bin2bcd #(.BITS(16), .DIGITS(5)) BIN2BCD (
        .bin (shown),
        .bcd (bcd)
    );

    hexto7seg SEG0 (.in(bcd[3:0]),   .out(HEX0));
    hexto7seg SEG1 (.in(bcd[7:4]),   .out(HEX1));
    hexto7seg SEG2 (.in(bcd[11:8]),  .out(HEX2));
    hexto7seg SEG3 (.in(bcd[15:12]), .out(HEX3));
    hexto7seg SEG4 (.in(bcd[19:16]), .out(HEX4));

endmodule

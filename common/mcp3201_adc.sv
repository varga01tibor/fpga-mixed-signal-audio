//------------------------------------------------------------------------------
// mcp3201_adc.sv - SPI driver for the Microchip MCP3201 12-bit ADC (read only)
//
// A one-cycle 'start' pulse reads one sample. CS falls, then 16 SCK clocks in
// SPI mode 0 (SCK idles low). The MCP3201 samples its input during the first
// 1.5 clocks, sends a null bit, then the result MSB first, changing DOUT on each
// falling edge of SCK. This driver reads DOUT on the rising edges, half a clock
// after it changed:
//
//   SCK rising edge:  1   2   3     4    5    ...  15   16
//   bit read:         -   -   null  B11  B10  ...  B0   (LSB-first repeat, ignored)
//
// After the 16th clock CS goes high, 'code' updates and 'done' pulses for one
// clock cycle. 'idle' is high whenever CS is high, so its rising edge also marks
// a new sample, unless 'rst' cut the frame short ('code' then keeps the old
// value). CS stays high for at least CS_GAP clk cycles between frames (the
// MCP3201 needs 625 ns), and 'start' is ignored during a frame and that gap.
//
// SCK = f_clk / (2 x SCK_HALF): 1 MHz with SCK_HALF = 25 at 50 MHz, so a frame
// takes 16.5 us. The MCP3201 is rated to about 1 MHz at 3.3 V.
//------------------------------------------------------------------------------
module mcp3201_adc #(
    parameter int SCK_HALF = 25,           // clk cycles per SCK half period (>= 2)
    parameter int CS_GAP   = 50            // min clk cycles CS stays high (1 us at 50 MHz)
)(
    input  logic        clk,
    input  logic        rst,               // synchronous: stops a frame, CS goes high
    input  logic        start,             // one-cycle pulse: read one sample (ignored while busy)
    input  logic        adc_dout,          // MCP3201 DOUT
    output logic [11:0] code,              // the last result, B11..B0
    output logic        idle,              // high while CS is high
    output logic        done,              // one-cycle pulse: 'code' has just updated
    output logic        adc_cs_n,
    output logic        adc_sck
);
    localparam int            DW       = $clog2(SCK_HALF);
    localparam logic [DW-1:0] DIV_LAST = SCK_HALF - 1;
    localparam int            GW       = $clog2(CS_GAP + 1);
    localparam logic [GW-1:0] GAP_LAST = CS_GAP - 1;

    logic          active;                 // CS is low: a frame is running
    logic [DW-1:0] div;                    // clk cycles into the current half period
    logic [4:0]    nrise;                  // SCK rising edges so far in this frame
    logic [11:0]   shreg;
    logic [GW-1:0] gap;                    // clk cycles CS has been high, up to GAP_LAST

    assign adc_cs_n = ~active;             // all-zero power-up state = CS high
    assign idle     = ~active;

    always_ff @(posedge clk) begin
        done <= 1'b0;
        if (rst) begin
            active  <= 1'b0;
            adc_sck <= 1'b0;
            div     <= '0;
            nrise   <= '0;
            gap     <= '0;
        end else if (!active) begin
            div <= '0;
            if (gap != GAP_LAST) begin
                gap <= gap + 1'b1;         // CS has not been high long enough yet
            end else if (start) begin
                active <= 1'b1;            // CS falls; SCK stays low for half a period
                nrise  <= '0;
            end
        end else if (div != DIV_LAST) begin
            div <= div + 1'b1;
        end else begin
            div <= '0;
            if (adc_sck) begin
                adc_sck <= 1'b0;           // falling edge: the ADC moves on to the next bit
            end else if (nrise == 5'd16) begin
                active <= 1'b0;            // 16 clocks done: CS rises
                code   <= shreg;
                done   <= 1'b1;
                gap    <= '0;
            end else begin
                adc_sck <= 1'b1;           // rising edge: read the bit the ADC put out
                nrise   <= nrise + 1'b1;
                if (nrise >= 5'd3 && nrise <= 5'd14)   // rising edges 4..15 carry B11..B0
                    shreg <= {shreg[10:0], adc_dout};
            end
        end
    end

endmodule

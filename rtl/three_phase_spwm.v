// Three-phase sinusoidal PWM generator with dead time and a latched fault trip.
//
// Defaults for a 50 MHz clock: 10.08 kHz triangular carrier, 60 Hz output
// (168 carrier periods per cycle) and 1 us dead time.
//
// One sine ROM and one multiplier are shared by the three phases. New compare
// values are calculated after the carrier peak and all loaded at the valley.
module three_phase_spwm #(
    parameter HALF_PERIOD = 2480,         // clocks from carrier valley to peak
    parameter DEAD_CLKS   = 50,
    parameter LUT_FILE    = "sine_lut.hex"
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        enable,
    input  wire        fault_n,           // active low, may be asynchronous
    input  wire        fault_clear,
    input  wire [10:0] mod_index,         // 1024 = 1.0, larger values are clamped
    input  wire [31:0] phase_inc,         // 2^32 * f_out / f_carrier
    output wire [2:0]  gate_hi,           // {C, B, A}
    output wire [2:0]  gate_lo,
    output reg  [2:0]  pwm_cmd,           // before dead time
    output reg         valley,            // one-clock pulse as new values load
    output reg         fault_latched
);
    localparam [31:0] SHIFT_120 = 32'h55555555;
    localparam signed [12:0] CENTRE = HALF_PERIOD / 2;

    // Fault input: two-stage synchroniser, then latch until cleared.
    reg [1:0] fault_sync;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            fault_sync    <= 2'b11;
            fault_latched <= 1'b0;
        end else begin
            fault_sync <= {fault_sync[0], fault_n};
            if (!fault_sync[1])   fault_latched <= 1'b1;
            else if (fault_clear) fault_latched <= 1'b0;
        end
    end

    // Triangular carrier.
    reg [12:0] carrier;
    reg        down;
    wire at_peak   = !down && (carrier == HALF_PERIOD - 1);
    wire at_valley =  down && (carrier == 1);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            carrier <= 13'd0;
            down    <= 1'b0;
        end else begin
            carrier <= down ? carrier - 13'd1 : carrier + 13'd1;
            if (at_peak)        down <= 1'b1;
            else if (at_valley) down <= 1'b0;
        end
    end

    // Shared sine ROM: 1024 signed 12-bit samples over one cycle.
    reg signed [11:0] sine_rom [0:1023];
    initial $readmemh(LUT_FILE, sine_rom);
    reg         [9:0]  rom_addr;
    reg  signed [11:0] sine;
    always @(posedge clk) sine <= sine_rom[rom_addr];

    wire signed [11:0] mod_limited = (mod_index > 11'd1024) ? 12'sd1024 : {1'b0, mod_index};
    reg  signed [23:0] scaled;            // sine * modulation index
    wire signed [36:0] scaled_wide = scaled * CENTRE;
    // sine full scale 2^11 * index full scale 2^10 = 2^21
    wire signed [12:0] offset = scaled_wide >>> 21;

    // Sequencer: phase 0, 1, 2 with four clocks each.
    reg  [31:0] phase;
    reg  [3:0]  step;
    reg         busy;
    reg  [12:0] next_a, next_b, next_c;
    reg  [12:0] cmp_a, cmp_b, cmp_c;
    wire [31:0] phase_b = phase - SHIFT_120;
    wire [31:0] phase_c = phase + SHIFT_120;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            phase    <= 32'd0;
            step     <= 4'd0;
            busy     <= 1'b0;
            rom_addr <= 10'd0;
            scaled   <= 24'sd0;
            valley   <= 1'b0;
            next_a <= CENTRE; next_b <= CENTRE; next_c <= CENTRE;
            cmp_a  <= CENTRE; cmp_b  <= CENTRE; cmp_c  <= CENTRE;
        end else begin
            valley <= at_valley;
            if (at_peak) begin
                busy <= 1'b1;
                step <= 4'd0;
            end else if (busy) begin
                step <= step + 4'd1;
                case (step[1:0])
                    2'd0: rom_addr <= (step[3:2] == 2'd0) ? phase[31:22]
                                    : (step[3:2] == 2'd1) ? phase_b[31:22] : phase_c[31:22];
                    2'd1: ;                              // ROM read
                    2'd2: scaled <= sine * mod_limited;
                    2'd3: begin
                        case (step[3:2])
                            2'd0:    next_a <= CENTRE + offset;
                            2'd1:    next_b <= CENTRE + offset;
                            default: next_c <= CENTRE + offset;
                        endcase
                        if (step[3:2] == 2'd2) busy <= 1'b0;
                    end
                endcase
            end
            if (at_valley) begin
                cmp_a <= next_a;
                cmp_b <= next_b;
                cmp_c <= next_c;
                phase <= phase + phase_inc;
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) pwm_cmd <= 3'b000;
        else        pwm_cmd <= {carrier < cmp_c, carrier < cmp_b, carrier < cmp_a};
    end

    wire run = enable && !fault_latched;
    genvar i;
    generate
        for (i = 0; i < 3; i = i + 1) begin : leg
            dead_time #(.DEAD_CLKS(DEAD_CLKS)) u_dead_time (
                .clk(clk), .rst_n(rst_n), .enable(run), .cmd(pwm_cmd[i]),
                .gate_hi(gate_hi[i]), .gate_lo(gate_lo[i])
            );
        end
    endgenerate
endmodule

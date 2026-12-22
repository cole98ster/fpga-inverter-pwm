// Turns one PWM command into two gate signals that are never on together.
// Both gates turn off as soon as the command changes, then the selected gate
// turns on after DEAD_CLKS. Pulses shorter than the dead time are dropped.
module dead_time #(
    parameter DEAD_CLKS = 50
) (
    input  wire clk,
    input  wire rst_n,
    input  wire enable,
    input  wire cmd,
    output reg  gate_hi,
    output reg  gate_lo
);
    reg        last;
    reg [15:0] count;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            gate_hi <= 1'b0;
            gate_lo <= 1'b0;
            last    <= 1'b0;
            count   <= 16'd0;
        end else if (!enable || cmd != last) begin
            gate_hi <= 1'b0;
            gate_lo <= 1'b0;
            last    <= cmd;
            count   <= 16'd0;
        end else if (count < DEAD_CLKS) begin
            count   <= count + 16'd1;
        end else begin
            gate_hi <= last;
            gate_lo <= ~last;
        end
    end
endmodule

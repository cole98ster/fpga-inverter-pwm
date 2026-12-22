`timescale 1ns/1ps
// Self-checking testbench. Plusargs: +MOD=<0..2047> +CSV=<edge log path>
module tb_three_phase_spwm;
    parameter  DEAD_CLKS   = 50;          // given to the design
    localparam MIN_DEAD    = 50;          // required by the checker
    localparam HALF_PERIOD = 2480;
    localparam CARRIERS    = 168;

    reg clk = 0, rst_n = 0, enable = 0, fault_n = 1, fault_clear = 0;
    reg [10:0] mod_index;
    wire [2:0] gate_hi, gate_lo, pwm_cmd;
    wire valley, fault_latched;
    always #10 clk = ~clk;                // 50 MHz

    three_phase_spwm #(.HALF_PERIOD(HALF_PERIOD), .DEAD_CLKS(DEAD_CLKS)) dut (
        .clk(clk), .rst_n(rst_n), .enable(enable), .fault_n(fault_n),
        .fault_clear(fault_clear), .mod_index(mod_index), .phase_inc(32'd25565282),
        .gate_hi(gate_hi), .gate_lo(gate_lo), .pwm_cmd(pwm_cmd), .valley(valley),
        .fault_latched(fault_latched));

    integer errors = 0, turn_ons = 0, csv = 0, cycle = 0, start = 0, k, n;
    integer off_since [0:5];              // clock at which each gate last went low
    reg [5:0] gates_q = 0;
    reg [2:0] cmd_q = 0;
    reg logging = 0;
    reg [2047:0] csv_path;
    wire [5:0] gates = {gate_lo, gate_hi};

    task fail(input [8*40-1:0] what);
        begin
            errors = errors + 1;
            if (errors <= 5) $display("ERROR at %0t: %0s", $time, what);
        end
    endtask

    // Checked on every clock, away from the active edge.
    always @(negedge clk) begin
        cycle = cycle + 1;
        if (gate_hi & gate_lo) fail("shoot-through");
        for (k = 0; k < 6; k = k + 1) begin
            if (gates_q[k] && !gates[k]) off_since[k] = cycle;
            if (!gates_q[k] && gates[k]) begin
                turn_ons = turn_ons + 1;
                if (cycle - off_since[(k + 3) % 6] < MIN_DEAD) fail("dead time too short");
            end
        end
        gates_q = gates;
        if (logging && pwm_cmd !== cmd_q)
            $fdisplay(csv, "%0d,%b,%b,%b", cycle - start, pwm_cmd[0], pwm_cmd[1], pwm_cmd[2]);
        cmd_q = pwm_cmd;
    end

    initial begin
        for (n = 0; n < 6; n = n + 1) off_since[n] = -1000;
        if (!$value$plusargs("MOD=%d", mod_index)) mod_index = 11'd819;
        repeat (5) @(negedge clk);
        rst_n = 1;
        repeat (3 * HALF_PERIOD) @(negedge clk);
        if (gates !== 6'b0) fail("gates active while disabled");

        // One full output cycle, starting at a carrier valley.
        enable = 1;
        @(posedge valley); @(posedge valley); @(negedge clk); #1;
        turn_ons = 0;
        if ($value$plusargs("CSV=%s", csv_path)) begin
            csv = $fopen(csv_path, "w");
            $fdisplay(csv, "clk,a,b,c");
            $fdisplay(csv, "0,%b,%b,%b", pwm_cmd[0], pwm_cmd[1], pwm_cmd[2]);
            start = cycle; logging = 1;
        end
        repeat (CARRIERS) @(posedge valley);
        @(negedge clk); #1;
        if (logging) begin
            logging = 0;
            $fdisplay(csv, "%0d,%b,%b,%b", cycle - start, pwm_cmd[0], pwm_cmd[1], pwm_cmd[2]);
            $fclose(csv);
        end
        if (turn_ons < 5 * CARRIERS) fail("too few gate transitions");
        $display("INFO turn_ons=%0d", turn_ons);

        // Trip while at least one gate is on.
        while (gates === 6'b0) @(negedge clk);
        fault_n = 0;
        repeat (4) @(negedge clk);
        if (gates !== 6'b0 || !fault_latched) fail("fault did not turn gates off");
        fault_clear = 1;
        repeat (5) @(negedge clk);
        if (!fault_latched) fail("cleared while fault still active");
        fault_clear = 0; fault_n = 1;
        for (n = 0; n < 2 * HALF_PERIOD; n = n + 1) begin
            @(negedge clk);
            if (gates !== 6'b0) fail("restarted without clear");
        end
        fault_clear = 1; @(negedge clk); fault_clear = 0;
        repeat (2 * HALF_PERIOD) @(negedge clk);
        if (gates === 6'b0 || fault_latched) fail("did not restart after clear");

        if (errors == 0) $display("RESULT PASS");
        else             $display("RESULT FAIL errors=%0d", errors);
        $finish;
    end
endmodule

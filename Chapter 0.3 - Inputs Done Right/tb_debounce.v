// tb_debounce -- self-checking testbench for Step 0.3 (Inputs done right).
//
// Copy to sim/tb_debounce.v. Expects a module `debounce` in rtl/ (for example
// rtl/common/debounce.v):
//
//   module debounce #(parameter integer CLK_HZ      = 25_000_000,
//                     parameter integer DEBOUNCE_MS = 10)
//                    (input  wire i_clk,
//                     input  wire i_in,       // already synchronized
//                     output reg  o_out);     // a wire output is fine too
//
// With N = CLK_HZ / 1000 * DEBOUNCE_MS (the number of clocks in DEBOUNCE_MS):
//   * o_out is 0 at time zero and never X or Z.
//   * o_out takes the value of i_in only after i_in has differed from o_out
//     for N consecutive rising edges. Any run shorter than N clocks is ignored,
//     however many such runs there are in a row.
//   * After a clean change of i_in, o_out follows within N to N+2 clocks
//     (the slack allows for slightly different counter designs).
//
// Four instances run side by side:
//   * chk_a:     (100_000, 10) -> N = 1000, initial i_in = 0
//   * chk_b:     ( 50_000,  4) -> N =  200, initial i_in = 0
//   * chk_pow2:  ( 64_000,  4) -> N =  256, initial i_in = 0 (power-of-two N)
//   * chk_init1: ( 50_000,  4) -> N =  200, initial i_in = 1 (active-low idle)
// Different N values catch hard-coded counts; a power-of-two N catches
// off-by-one counter width ($clog2(N) vs $clog2(N+1)); initial i_in = 1 catches
// an uninitialized counter stuck at X; and a #0 check at posedge i_clk catches
// blocking '=' assignments in sequential logic. The stimulus is synchronous (it
// changes just after rising edges), since the debouncer sits behind a
// synchronizer.
//
// Prints exactly one PASS or FAIL line, then $finish. Run with +vcd to dump
// tb_debounce.vcd.

`timescale 1ns/1ps
`default_nettype none

module tb_debounce_check #(
    parameter integer CLK_HZ      = 100_000,
    parameter integer DEBOUNCE_MS = 10,
    parameter integer SEED        = 1,
    parameter         INIT_IN     = 1'b0
) (
    input wire i_clk
);
    localparam integer N         = CLK_HZ / 1000 * DEBOUNCE_MS;
    localparam integer MAX_SHOWN = 5;

    reg  in = INIT_IN;
    wire out;

    debounce #(.CLK_HZ(CLK_HZ), .DEBOUNCE_MS(DEBOUNCE_MS)) dut (
        .i_clk(i_clk), .i_in(in), .o_out(out)
    );

    integer errors      = 0;
    integer cyc         = 0;   // rising edges so far
    integer changes     = 0;   // o_out changes so far
    integer last_change = 0;   // cyc of the most recent o_out change
    integer t_set       = 0;   // cyc at which i_in was last changed
    integer seed        = SEED;
    reg     prev_out    = 1'b0;
    reg     done        = 1'b0;

    always @(posedge i_clk) cyc = cyc + 1;

    // Catch blocking '=' assignments to o_out: after active-region updates
    // settle (#0) but before NBA ('<=') commits, o_out must still match prev_out.
    always @(posedge i_clk) if (!done) begin
        #0;
        if ((out === 1'b0 || out === 1'b1) && out !== prev_out) begin
            if (errors < MAX_SHOWN)
                $display("  [N=%0d, init=%0b] o_out changed before NBA phase (blocking '=' instead of '<=') at clock %0d",
                         N, INIT_IN, cyc);
            errors = errors + 1;
        end
    end

    // Watch o_out in the middle of the low phase.
    always @(negedge i_clk) if (!done) begin
        if (out !== 1'b0 && out !== 1'b1) begin
            if (errors < MAX_SHOWN) $display("  [N=%0d, init=%0b] o_out is %b at clock %0d", N, INIT_IN, out, cyc);
            errors = errors + 1;
        end else if (out !== prev_out) begin
            changes     = changes + 1;
            last_change = cyc;
            prev_out    = out;
        end
    end

    // Change i_in just after the next rising edge. The DUT first sees the new
    // value at the edge after that.
    task set(input v);
        begin
            @(posedge i_clk); #1;
            in    = v;
            t_set = cyc;
        end
    endtask

    // Hold i_in for n more samples (set() already started the first one).
    task hold(input integer n);
        begin
            if (n > 1) repeat (n - 1) @(posedge i_clk);
        end
    endtask

    task error(input [8*64-1:0] what, input integer got, input integer lo, input integer hi);
        begin
            if (errors < MAX_SHOWN) begin
                if (lo == hi)
                    $display("  [N=%0d, init=%0b] %0s: got %0d, expected %0d", N, INIT_IN, what, got, lo);
                else
                    $display("  [N=%0d, init=%0b] %0s: got %0d, expected %0d..%0d", N, INIT_IN, what, got, lo, hi);
            end
            errors = errors + 1;
        end
    endtask

    // A pulse of exactly len samples away from the current output, then
    // back, then a long quiet stretch. o_out must not move.
    task pulse(input integer len);
        integer n_before;
        begin
            n_before = changes;
            set(~out);
            hold(len);
            set(out);
            hold(N + 5);
            if (changes != n_before) error("o_out changes after a short pulse", changes - n_before, 0, 0);
        end
    endtask

    // A clean change: o_out must follow within N..N+2 clocks, exactly once.
    task step(input v);
        integer n_before;
        begin
            n_before = changes;
            set(v);
            hold(N + 10);
            if (changes != n_before + 1)
                error("o_out changes after a clean step", changes - n_before, 1, 1);
            else if (last_change - t_set < N || last_change - t_set > N + 2)
                error("clocks from clean step to o_out change", last_change - t_set, N, N + 2);
        end
    endtask

    // Bouncing: runs of random length 1..N/4 alternating, for about 2N clocks
    // in total (longer than the debounce time), ending on v and then holding.
    // o_out must change once, N..N+2 clocks after the last bounce.
    task bounce(input v);
        integer n_before, total, len;
        begin
            n_before = changes;
            total  = 0;
            while (total < 2 * N) begin
                len = 1 + ($random(seed) & 32'h7fff_ffff) % (N / 4);
                set(~in);
                hold(len);
                total = total + len;
            end
            if (in !== v) set(v);
            hold(N + 10);
            if (changes != n_before + 1)
                error("o_out changes for one bouncy transition", changes - n_before, 1, 1);
            else if (last_change - t_set < N || last_change - t_set > N + 2)
                error("clocks from last bounce to o_out change", last_change - t_set, N, N + 2);
            else if (out !== v)
                error("o_out after bouncy transition", out, v, v);
        end
    endtask

    integer k;
    integer step_clocks;

    // Reverse i_in on the exact clock o_out finishes transitioning, leaving no
    // idle cycle with i_in == o_out. Catches counters that fail to reset to 0
    // when o_out updates (taking 2^WIDTH clocks instead of N on the return).
    task back_to_back(input integer len);
        integer n_before;
        begin
            n_before = changes;
            set(1'b1);
            hold(len);
            set(1'b0);
            hold(2 * N + 10);
            if (changes != n_before + 2)
                error("o_out changes after back-to-back reversal", changes - n_before, 2, 2);
            else if (last_change - t_set < N || last_change - t_set > N + 2)
                error("clocks from back-to-back reversal to o_out change", last_change - t_set, N, N + 2);
            else if (out !== 1'b0)
                error("o_out after back-to-back reversal", out, 0, 0);
        end
    endtask

    initial begin
        #1;
        if (out !== 1'b0) error("o_out at time zero", out, 0, 0);

        if (INIT_IN !== 1'b0) begin
            // Input starts at 1 while o_out starts at 0: o_out must settle to 1.
            repeat (N + 10) @(posedge i_clk);
            if (changes != 1)
                error("o_out changes when i_in starts at 1", changes, 1, 1);
            else if (last_change < N || last_change > N + 2)
                error("clocks from t=0 to o_out change when i_in starts at 1", last_change, N, N + 2);
            else if (out !== 1'b1)
                error("o_out after settling from i_in=1", out, 1, 1);

            if (out === 1'b1) begin
                step(1'b0);
            end else begin
                set(1'b0);
                hold(N + 10);
            end
        end else begin
            // Quiet input: nothing happens.
            hold(3 * N);
            if (changes != 0) error("o_out changes with i_in held at 0", changes, 0, 0);
        end

        // Short high pulses from a low output.
        pulse(1); pulse(2); pulse(3); pulse(N / 2); pulse(N - 2); pulse(N - 1);

        step(1'b1);
        step_clocks = (last_change - t_set >= N && last_change - t_set <= N + 2) ? (last_change - t_set) : N;

        // Short low pulses from a high output.
        pulse(1); pulse(N / 3); pulse(N - 1);

        step(1'b0);

        // Bouncy presses and releases.
        for (k = 0; k < 5; k = k + 1) begin
            bounce(1'b1);
            bounce(1'b0);
        end

        // Exact-duration transition immediately followed by reversal.
        back_to_back(step_clocks);

        done = 1'b1;
    end
endmodule

module tb_debounce;
    reg clk = 1'b0;
    always #5 clk = ~clk;

    tb_debounce_check #(.CLK_HZ(100_000), .DEBOUNCE_MS(10), .SEED(3),  .INIT_IN(1'b0)) chk_a     (.i_clk(clk));
    tb_debounce_check #(.CLK_HZ(50_000),  .DEBOUNCE_MS(4),  .SEED(9),  .INIT_IN(1'b0)) chk_b     (.i_clk(clk));
    tb_debounce_check #(.CLK_HZ(64_000),  .DEBOUNCE_MS(4),  .SEED(15), .INIT_IN(1'b0)) chk_pow2  (.i_clk(clk));
    tb_debounce_check #(.CLK_HZ(50_000),  .DEBOUNCE_MS(4),  .SEED(21), .INIT_IN(1'b1)) chk_init1 (.i_clk(clk));

    integer total_errors;

    initial begin
        if ($test$plusargs("vcd")) begin
            $dumpfile("tb_debounce.vcd");
            $dumpvars(0, tb_debounce);
        end

        wait (chk_a.done && chk_b.done && chk_pow2.done && chk_init1.done);
        #1;
        total_errors = chk_a.errors + chk_b.errors + chk_pow2.errors + chk_init1.errors;
        if (total_errors == 0)
            $display("PASS tb_debounce: short pulses and bounces ignored, clean changes follow after N clocks (N = 1000, 200, 256, and init=1)");
        else
            $display("FAIL tb_debounce: %0d error(s)", total_errors);
        $finish;
    end

    // Watchdog: the N = 1000 instance needs about 60,000 clocks (600,000 ns).
    initial begin
        #3_000_000;
        $display("FAIL tb_debounce: timeout");
        $finish;
    end
endmodule

`default_nettype wire

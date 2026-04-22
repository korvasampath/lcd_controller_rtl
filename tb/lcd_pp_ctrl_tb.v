`timescale 1ns/1ps
// Testbench : lcd_pp_ctrl_tb
// DUT       : lcd_pp_ctrl (ping-pong buffer controller)
// LINE_WORDS: 4 (small - fast sim, same logic paths as 120)
// Coverage  : 28 corner cases

module lcd_pp_ctrl_tb;

// -----------------------------------------------------------------------
// Parameters
// -----------------------------------------------------------------------
localparam LINE_WORDS = 4;
localparam ADDR_W     = 2;      // $clog2(4) = 2
localparam CLK_HALF   = 1.25;   // 400 MHz  → 2.5 ns period

// -----------------------------------------------------------------------
// DUT ports
// -----------------------------------------------------------------------
reg                 clk;
reg                 rst_n;
reg                 soft_rst_i;
reg                 buf_flush_i;

reg                 wr_en_i;
reg  [ADDR_W-1:0]   wr_addr_i;
reg  [31:0]         wr_data_i;
wire                wr_buf_sel_o;
wire                wr_busy_o;

wire                pp_valid_o;
wire [8:0]          pp_data_o;
reg                 pp_ready_i;

reg                 buf_swap_mode_i;
reg                 sw_buf_wr_sel_i;
reg  [ADDR_W:0]     line_words_i;
reg                 byte_swap_i;

wire                buf_a_full_o;
wire                buf_b_full_o;
wire                buf_a_empty_o;
wire                buf_b_empty_o;
wire                active_wr_buf_o;
wire                active_rd_buf_o;
wire                buf_empty_irq_o;

// -----------------------------------------------------------------------
// Bookkeeping
// -----------------------------------------------------------------------
integer err_cnt;
integer test_num;

// -----------------------------------------------------------------------
// DUT
// -----------------------------------------------------------------------
lcd_pp_ctrl #(
    .LINE_WORDS (LINE_WORDS),
    .ADDR_W     (ADDR_W)
) dut (
    .clk             (clk),
    .rst_n           (rst_n),
    .soft_rst_i      (soft_rst_i),
    .buf_flush_i     (buf_flush_i),
    .wr_en_i         (wr_en_i),
    .wr_addr_i       (wr_addr_i),
    .wr_data_i       (wr_data_i),
    .wr_buf_sel_o    (wr_buf_sel_o),
    .wr_busy_o       (wr_busy_o),
    .pp_valid_o      (pp_valid_o),
    .pp_data_o       (pp_data_o),
    .pp_ready_i      (pp_ready_i),
    .buf_swap_mode_i (buf_swap_mode_i),
    .sw_buf_wr_sel_i (sw_buf_wr_sel_i),
    .line_words_i    (line_words_i),
    .byte_swap_i     (byte_swap_i),
    .buf_a_full_o    (buf_a_full_o),
    .buf_b_full_o    (buf_b_full_o),
    .buf_a_empty_o   (buf_a_empty_o),
    .buf_b_empty_o   (buf_b_empty_o),
    .active_wr_buf_o (active_wr_buf_o),
    .active_rd_buf_o (active_rd_buf_o),
    .buf_empty_irq_o (buf_empty_irq_o)
);

// -----------------------------------------------------------------------
// Clock
// -----------------------------------------------------------------------
initial clk = 0;
always  #CLK_HALF clk = ~clk;

// -----------------------------------------------------------------------
// Task: apply_reset
// -----------------------------------------------------------------------
task apply_reset;
begin
    rst_n           = 1'b0;
    soft_rst_i      = 1'b0;
    buf_flush_i     = 1'b0;
    wr_en_i         = 1'b0;
    wr_addr_i       = {ADDR_W{1'b0}};
    wr_data_i       = 32'h0;
    pp_ready_i      = 1'b0;
    buf_swap_mode_i = 1'b0;
    sw_buf_wr_sel_i = 1'b0;
    line_words_i    = LINE_WORDS[ADDR_W:0];
    byte_swap_i     = 1'b0;
    repeat(4) @(posedge clk);
    rst_n = 1'b1;
    repeat(2) @(posedge clk);
end
endtask

// -----------------------------------------------------------------------
// Task: write_line
//   Writes LINE_WORDS words. Data = base + word_index.
//   Respects wr_busy_o - waits at posedge until bus is free.
// -----------------------------------------------------------------------
task write_line;
    input [31:0] base;
    integer i;
begin
    for (i = 0; i < LINE_WORDS; i = i + 1) begin
        while (wr_busy_o) @(posedge clk);
        wr_en_i   = 1'b1;
        wr_addr_i = i[ADDR_W-1:0];
        wr_data_i = base + i;
        @(posedge clk);
        #1;             // wait past NBA - SRAM has committed the write before we deassert
        wr_en_i   = 1'b0;
    end
end
endtask

// -----------------------------------------------------------------------
// Task: drain_and_check
//   Consumes all LINE_WORDS*4 bytes. Checks value and dc_flag.
// -----------------------------------------------------------------------
task drain_and_check;
    input [31:0] base;
    input        bswap;
    integer      i;
    integer      b;
    reg [31:0]   word;
    reg [7:0]    expected;
    integer      timeout;
begin
    pp_ready_i = 1'b1;
    for (i = 0; i < LINE_WORDS; i = i + 1) begin
        word = base + i;
        for (b = 0; b < 4; b = b + 1) begin
            timeout = 0;
            // #1 waits past NBA region so pp_valid_o/pp_data_o reflect
            // the just-registered byte_cnt_r and data_valid_r values.
            while (!pp_valid_o) begin
                if (timeout >= 200) begin
                    $display("  FAIL [T%0d] pp_valid timeout word=%0d byte=%0d",
                             test_num, i, b);
                    err_cnt    = err_cnt + 1;
                    pp_ready_i = 1'b0;
                    disable drain_and_check;
                end
                @(posedge clk); #1;
                timeout = timeout + 1;
            end

            if (!bswap) begin
                case (b)
                    0: expected = word[7:0];
                    1: expected = word[15:8];
                    2: expected = word[23:16];
                    3: expected = word[31:24];
                    default: expected = 8'hxx;
                endcase
            end else begin
                case (b)
                    0: expected = word[15:8];
                    1: expected = word[7:0];
                    2: expected = word[31:24];
                    3: expected = word[23:16];
                    default: expected = 8'hxx;
                endcase
            end

            if (pp_data_o[7:0] !== expected) begin
                $display("  FAIL [T%0d] word=%0d byte=%0d: got=0x%02h exp=0x%02h",
                         test_num, i, b, pp_data_o[7:0], expected);
                err_cnt = err_cnt + 1;
            end
            if (pp_data_o[8] !== 1'b1) begin
                $display("  FAIL [T%0d] word=%0d byte=%0d: dc_flag=0", test_num, i, b);
                err_cnt = err_cnt + 1;
            end

            @(posedge clk); #1;  // consume - #1 ensures next check sees updated byte_cnt_r
        end
    end
    pp_ready_i = 1'b0;
end
endtask

// -----------------------------------------------------------------------
// Task: wait_for_full
//   Polls at posedge until wr_busy_o=1.
// -----------------------------------------------------------------------
task wait_for_full;
    integer timeout;
begin
    timeout = 0;
    while (!wr_busy_o) begin
        @(posedge clk);
        timeout = timeout + 1;
        if (timeout > 300) begin
            $display("  FAIL [T%0d] wait_for_full timed out", test_num);
            err_cnt = err_cnt + 1;
            disable wait_for_full;
        end
    end
end
endtask

// -----------------------------------------------------------------------
// Main test sequence
// -----------------------------------------------------------------------
initial begin : tb_main
    integer irq_cycles, wait_cnt, j;

    err_cnt  = 0;
    test_num = 0;

    $dumpfile("pp_ctrl_tb.vcd");
    $dumpvars(0, lcd_pp_ctrl_tb);

    // ==================================================================
    // T1  Basic HW write → auto-swap → drain → buf_empty_irq
    // ==================================================================
    test_num = 1;
    $display("\n--- T%0d: Basic HW write -> drain (BYTE_SWAP=0) ---", test_num);
    apply_reset;

    if (buf_a_empty_o !== 1'b1) begin $display("  FAIL [T1] A not EMPTY after reset");  err_cnt=err_cnt+1; end
    if (buf_b_empty_o !== 1'b1) begin $display("  FAIL [T1] B not EMPTY after reset");  err_cnt=err_cnt+1; end
    if (wr_busy_o     !== 1'b0) begin $display("  FAIL [T1] wr_busy != 0 after reset"); err_cnt=err_cnt+1; end

    write_line(32'h1000_0000);
    repeat(5) @(posedge clk);  // A FULL + swap + SRAM first read

    drain_and_check(32'h1000_0000, 1'b0);

    repeat(3) @(posedge clk);
    if (buf_a_empty_o !== 1'b1) begin
        $display("  FAIL [T1] A not EMPTY after full drain"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T1] A EMPTY after drain");

    // ==================================================================
    // T2  Back-to-back frames
    // ==================================================================
    test_num = 2;
    $display("\n--- T%0d: Back-to-back frames ---", test_num);
    apply_reset;

    write_line(32'hAAAA_0000);
    repeat(5) @(posedge clk);
    drain_and_check(32'hAAAA_0000, 1'b0);
    repeat(3) @(posedge clk);

    write_line(32'hBBBB_0000);
    repeat(5) @(posedge clk);
    drain_and_check(32'hBBBB_0000, 1'b0);
    repeat(3) @(posedge clk);

    if (buf_b_empty_o !== 1'b1) begin
        $display("  FAIL [T2] B not EMPTY after frame 2 drain"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T2] back-to-back frames passed");

    // ==================================================================
    // T3  wr_busy backpressure - fill both buffers, then try extra write
    // ==================================================================
    test_num = 3;
    $display("\n--- T%0d: wr_busy backpressure ---", test_num);
    apply_reset;

    write_line(32'hDEAD_0000);          // fill A → swap (A DRAINING, wr_buf→B)
    repeat(4) @(posedge clk);           // swap done; pp_ready=0 → A stays DRAINING

    write_line(32'hDEAD_1000);          // fill B → wr_busy=1 (A DRAINING, no swap)
    wait_for_full;

    if (wr_busy_o !== 1'b1) begin
        $display("  FAIL [T3] wr_busy not asserted"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T3] wr_busy=1 sustained");

    wr_en_i   = 1'b1;
    wr_addr_i = 2'b00;
    wr_data_i = 32'hDEAD_BEEF;
    @(posedge clk);
    wr_en_i   = 1'b0;

    if (buf_b_full_o !== 1'b1) begin
        $display("  FAIL [T3] B not FULL after write-while-full"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T3] extra write suppressed, B stays FULL");

    pp_ready_i = 1'b1;
    repeat(100) @(posedge clk);
    pp_ready_i = 1'b0;

    // ==================================================================
    // T4  soft_rst mid-write
    // ==================================================================
    test_num = 4;
    $display("\n--- T%0d: soft_rst mid-write ---", test_num);
    apply_reset;

    wr_en_i=1'b1; wr_addr_i=2'd0; wr_data_i=32'hCAFE_0001; @(posedge clk); wr_en_i=1'b0;
    wr_en_i=1'b1; wr_addr_i=2'd1; wr_data_i=32'hCAFE_0002; @(posedge clk); wr_en_i=1'b0;

    if (buf_a_full_o !== 1'b0) begin
        $display("  FAIL [T4] A FULL after only 2 writes"); err_cnt=err_cnt+1;
    end

    soft_rst_i = 1'b1;
    @(posedge clk);
    soft_rst_i = 1'b0;
    @(posedge clk);

    if (buf_a_empty_o !== 1'b1) begin $display("  FAIL [T4] A not EMPTY after soft_rst"); err_cnt=err_cnt+1; end
    if (buf_b_empty_o !== 1'b1) begin $display("  FAIL [T4] B not EMPTY after soft_rst"); err_cnt=err_cnt+1; end
    if (wr_busy_o     !== 1'b0) begin $display("  FAIL [T4] wr_busy!=0 after soft_rst");  err_cnt=err_cnt+1; end
    if (pp_valid_o    !== 1'b0) begin $display("  FAIL [T4] pp_valid!=0 after soft_rst");  err_cnt=err_cnt+1; end
    $display("  OK [T4] soft_rst mid-write cleared all state");

    // ==================================================================
    // T5  buf_flush mid-drain
    // ==================================================================
    test_num = 5;
    $display("\n--- T%0d: buf_flush mid-drain ---", test_num);
    apply_reset;

    write_line(32'hFACE_0000);
    repeat(5) @(posedge clk);

    pp_ready_i = 1'b1;
    repeat(5) @(posedge clk);
    pp_ready_i = 1'b0;

    buf_flush_i = 1'b1;
    @(posedge clk);
    buf_flush_i = 1'b0;
    @(posedge clk);

    if (buf_a_empty_o !== 1'b1) begin $display("  FAIL [T5] A not EMPTY after buf_flush"); err_cnt=err_cnt+1; end
    if (buf_b_empty_o !== 1'b1) begin $display("  FAIL [T5] B not EMPTY after buf_flush"); err_cnt=err_cnt+1; end
    if (pp_valid_o    !== 1'b0) begin $display("  FAIL [T5] pp_valid!=0 after flush");     err_cnt=err_cnt+1; end
    $display("  OK [T5] buf_flush mid-drain cleared correctly");

    // ==================================================================
    // T6  pp_ready stall - valid holds, resumes correctly
    // ==================================================================
    test_num = 6;
    $display("\n--- T%0d: pp_ready stall ---", test_num);
    apply_reset;

    write_line(32'h5A5A_0000);
    repeat(5) @(posedge clk);

    pp_ready_i = 1'b1;
    repeat(2) @(posedge clk);
    pp_ready_i = 1'b0;

    repeat(10) @(posedge clk);
    if (pp_valid_o !== 1'b1) begin
        $display("  FAIL [T6] pp_valid dropped during ready stall"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T6] pp_valid held during stall");

    pp_ready_i = 1'b1;
    repeat(50) @(posedge clk);
    pp_ready_i = 1'b0;
    repeat(3) @(posedge clk);

    if (buf_a_empty_o !== 1'b1) begin
        $display("  FAIL [T6] A not EMPTY after stalled drain"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T6] stalled drain completed cleanly");

    // ==================================================================
    // T7  BYTE_SWAP=0 - LSByte-first: 0xD4C3B2A1 → A1 B2 C3 D4
    // ==================================================================
    test_num = 7;
    $display("\n--- T%0d: BYTE_SWAP=0 byte order ---", test_num);
    apply_reset;
    byte_swap_i = 1'b0;

    write_line(32'hD4C3B2A1);
    repeat(5) @(posedge clk);
    drain_and_check(32'hD4C3B2A1, 1'b0);
    $display("  OK [T7] BYTE_SWAP=0 verified");

    // ==================================================================
    // T8  BYTE_SWAP=1 - within-pixel swap: 0xD4C3B2A1 → B2 A1 D4 C3
    // ==================================================================
    test_num = 8;
    $display("\n--- T%0d: BYTE_SWAP=1 byte order ---", test_num);
    apply_reset;
    byte_swap_i = 1'b1;

    write_line(32'hD4C3B2A1);
    repeat(5) @(posedge clk);
    drain_and_check(32'hD4C3B2A1, 1'b1);
    $display("  OK [T8] BYTE_SWAP=1 verified");
    byte_swap_i = 1'b0;

    // ==================================================================
    // T9  SW mode - write A, flip selector, drain A
    // ==================================================================
    test_num = 9;
    $display("\n--- T%0d: SW mode ---", test_num);
    apply_reset;
    buf_swap_mode_i = 1'b1;
    sw_buf_wr_sel_i = 1'b0;   // wr→A, rd→B

    write_line(32'hEE00_0000);
    repeat(2) @(posedge clk);

    if (buf_a_full_o !== 1'b1) begin
        $display("  FAIL [T9] A not FULL in SW mode"); err_cnt=err_cnt+1;
    end

    sw_buf_wr_sel_i = 1'b1;   // wr→B, rd→A; A FULL → DRAINING
    repeat(3) @(posedge clk);

    if (active_rd_buf_o !== 1'b0) begin
        $display("  FAIL [T9] rd_buf not A after SW selector change"); err_cnt=err_cnt+1;
    end

    drain_and_check(32'hEE00_0000, 1'b0);
    repeat(3) @(posedge clk);

    if (buf_a_empty_o !== 1'b1) begin
        $display("  FAIL [T9] A not EMPTY after SW mode drain"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T9] SW mode write/drain passed");

    buf_swap_mode_i = 1'b0;
    sw_buf_wr_sel_i = 1'b0;

    // ==================================================================
    // T10  line_words_i change latched at swap, not mid-frame
    // ==================================================================
    test_num = 10;
    $display("\n--- T%0d: line_words_i latched at swap ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];

    write_line(32'h1234_0000);
    repeat(5) @(posedge clk);

    line_words_i = 3'd2;                         // change mid-drain
    drain_and_check(32'h1234_0000, 1'b0);        // still drains 4 words
    repeat(3) @(posedge clk);

    if (buf_a_empty_o !== 1'b1) begin
        $display("  FAIL [T10] current frame corrupted by mid-drain change"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T10] current frame (4 words) unaffected");

    // buf_flush latches new line_words_i=2
    buf_flush_i = 1'b1;
    @(posedge clk);
    buf_flush_i = 1'b0;
    @(posedge clk);

    // Write 2 words - #1 after each posedge: commits SRAM write + settles NBA
    wr_en_i=1'b1; wr_addr_i=2'd0; wr_data_i=32'hABCD_0001; @(posedge clk); #1; wr_en_i=1'b0;
    wr_en_i=1'b1; wr_addr_i=2'd1; wr_data_i=32'hABCD_0002; @(posedge clk); #1; wr_en_i=1'b0;
    // wr_busy_o now reflects FULL - NBA has settled after the #1 above
    if (wr_busy_o !== 1'b1) begin
        $display("  FAIL [T10] wr_busy not asserted after 2-word write (line_words=2)"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T10] line_words=2 latched via buf_flush");

    line_words_i = LINE_WORDS[ADDR_W:0];

    // ==================================================================
    // T11  Write-to-FULL defensive - fill both bufs, extra write suppressed
    // ==================================================================
    test_num = 11;
    $display("\n--- T%0d: Write-to-FULL defensive ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];

    write_line(32'hBEEF_0000);   // fill A → swap (A DRAINING, wr_buf→B)
    repeat(4) @(posedge clk);

    write_line(32'hBEEF_1000);   // fill B → wr_busy=1 (A still DRAINING)
    wait_for_full;

    if (buf_b_full_o !== 1'b1) begin
        $display("  FAIL [T11] B not FULL before defensive test"); err_cnt=err_cnt+1;
    end

    wr_en_i   = 1'b1;
    wr_addr_i = 2'b00;
    wr_data_i = 32'hDEAD_DEAD;
    @(posedge clk);
    wr_en_i   = 1'b0;

    if (buf_b_full_o !== 1'b1) begin
        $display("  FAIL [T11] B not FULL after suppressed write"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T11] extra write suppressed, B stays FULL");

    if (wr_busy_o !== 1'b1) begin
        $display("  FAIL [T11] wr_busy dropped unexpectedly"); err_cnt=err_cnt+1;
    end

    pp_ready_i = 1'b1;
    repeat(120) @(posedge clk);
    pp_ready_i = 1'b0;

    // ==================================================================
    // T12  buf_empty_irq_o - exactly 1-cycle pulse
    // ==================================================================
    test_num = 12;
    $display("\n--- T%0d: buf_empty_irq one-cycle pulse ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];

    write_line(32'hC0DE_0000);
    repeat(5) @(posedge clk);

    irq_cycles = 0;
    pp_ready_i = 1'b1;
    for (wait_cnt = 0; wait_cnt < 120; wait_cnt = wait_cnt + 1) begin
        @(posedge clk);
        if (buf_empty_irq_o) irq_cycles = irq_cycles + 1;
    end
    pp_ready_i = 1'b0;

    if (irq_cycles !== 1) begin
        $display("  FAIL [T12] buf_empty_irq_o high for %0d cycles, expected 1", irq_cycles);
        err_cnt = err_cnt + 1;
    end else
        $display("  OK [T12] buf_empty_irq_o exactly 1 cycle");

    // ==================================================================
    // T13  soft_rst mid-drain - drain resets, buffer goes EMPTY
    // ==================================================================
    test_num = 13;
    $display("\n--- T%0d: soft_rst mid-drain ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];

    write_line(32'hFACE_0000);
    repeat(5) @(posedge clk);       // A FULL → swap → A DRAINING, first SRAM read in flight

    pp_ready_i = 1'b1;
    repeat(3) @(posedge clk);       // consume a few bytes mid-drain

    soft_rst_i = 1'b1;
    @(posedge clk);
    soft_rst_i = 1'b0;
    pp_ready_i = 1'b0;
    @(posedge clk);

    if (buf_a_empty_o !== 1'b1) begin
        $display("  FAIL [T13] A not EMPTY after soft_rst mid-drain"); err_cnt=err_cnt+1;
    end else if (buf_b_empty_o !== 1'b1) begin
        $display("  FAIL [T13] B not EMPTY after soft_rst mid-drain"); err_cnt=err_cnt+1;
    end else if (pp_valid_o !== 1'b0) begin
        $display("  FAIL [T13] pp_valid still asserted after soft_rst"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T13] soft_rst mid-drain: both bufs EMPTY, pp_valid=0");

    // ==================================================================
    // T14  buf_flush mid-write - write resets, buffer goes EMPTY
    // ==================================================================
    test_num = 14;
    $display("\n--- T%0d: buf_flush mid-write ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];

    // Write 2 of 4 words then flush
    wr_en_i=1'b1; wr_addr_i=2'd0; wr_data_i=32'hDEAD_0001; @(posedge clk); #1; wr_en_i=1'b0;
    wr_en_i=1'b1; wr_addr_i=2'd1; wr_data_i=32'hDEAD_0002; @(posedge clk); #1; wr_en_i=1'b0;

    buf_flush_i = 1'b1;
    @(posedge clk);
    buf_flush_i = 1'b0;
    @(posedge clk);

    if (buf_a_empty_o !== 1'b1) begin
        $display("  FAIL [T14] A not EMPTY after buf_flush mid-write"); err_cnt=err_cnt+1;
    end else if (wr_busy_o !== 1'b0) begin
        $display("  FAIL [T14] wr_busy still asserted after flush"); err_cnt=err_cnt+1;
    end else if (pp_valid_o !== 1'b0) begin
        $display("  FAIL [T14] pp_valid asserted after flush"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T14] buf_flush mid-write: A EMPTY, wr_busy=0, pp_valid=0");

    // ==================================================================
    // T15  Hard rst_n mid-operation - all state clears
    // ==================================================================
    test_num = 15;
    $display("\n--- T%0d: rst_n mid-operation ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];

    write_line(32'hBEEF_0000);
    repeat(5) @(posedge clk);       // A DRAINING

    pp_ready_i = 1'b1;
    repeat(2) @(posedge clk);       // mid-drain

    rst_n = 1'b0;
    @(posedge clk);
    rst_n = 1'b1;
    pp_ready_i = 1'b0;
    @(posedge clk);

    if (buf_a_empty_o !== 1'b1) begin
        $display("  FAIL [T15] A not EMPTY after rst_n"); err_cnt=err_cnt+1;
    end else if (buf_b_empty_o !== 1'b1) begin
        $display("  FAIL [T15] B not EMPTY after rst_n"); err_cnt=err_cnt+1;
    end else if (pp_valid_o !== 1'b0) begin
        $display("  FAIL [T15] pp_valid still asserted after rst_n"); err_cnt=err_cnt+1;
    end else if (wr_buf_sel_o !== 1'b0) begin
        $display("  FAIL [T15] wr_buf_sel not reset to 0"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T15] rst_n mid-operation: full state cleared");

    // ==================================================================
    // T16  Write B while A is DRAINING - verify SRAM banks stay separate
    //       Fills A (AA data), swap fires, writes B (BB data) while A=DRAINING
    //       (pp_ready=0 so A not yet consuming). Then drains A and B in order
    //       and checks both data payloads are intact.
    // ==================================================================
    test_num = 16;
    $display("\n--- T%0d: write B while A draining (bank separation) ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];

    write_line(32'hAA00_0000);    // fill A → swap → wr→B, rd→A(DRAINING)
    repeat(3) @(posedge clk);

    // Write B while A sits in DRAINING state (pp_ready=0 → A not consuming)
    // SRAM A addr = rd_word_cnt_r, SRAM B addr = wr_addr_i - different banks, no conflict
    write_line(32'hBB00_0000);    // B=FULL; no swap yet (A not EMPTY)
    repeat(3) @(posedge clk);

    // Drain A - verify AA data intact despite B write occurring in parallel bank
    drain_and_check(32'hAA00_0000, 1'b0);
    repeat(3) @(posedge clk);
    // A=EMPTY + B=FULL → auto-swap → B=DRAINING, wr→A

    // Drain B - verify BB data intact
    repeat(3) @(posedge clk);    // let swap + first SRAM read settle
    drain_and_check(32'hBB00_0000, 1'b0);
    repeat(3) @(posedge clk);

    if (buf_b_empty_o !== 1'b1) begin
        $display("  FAIL [T16] B not EMPTY after drain"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T16] bank separation: AA and BB data both intact");

    // ==================================================================
    // T17  pp_ready stall mid-word
    //       Uses distinct byte pattern per position so stall can be verified.
    //       Phase 1: stall before any consumption - byte 0 must still be presented.
    //       Phase 2: consume 2 bytes, stall - byte 2 must be held (not byte 0 again).
    // ==================================================================
    test_num = 17;
    $display("\n--- T%0d: pp_ready stall mid-word ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];

    // Write 4 words with fully distinct bytes so every position is unique
    wr_en_i=1'b1; wr_addr_i=2'd0; wr_data_i=32'hD3D2D1D0; @(posedge clk); #1; wr_en_i=1'b0;
    wr_en_i=1'b1; wr_addr_i=2'd1; wr_data_i=32'hD7D6D5D4; @(posedge clk); #1; wr_en_i=1'b0;
    wr_en_i=1'b1; wr_addr_i=2'd2; wr_data_i=32'hDBDAD9D8; @(posedge clk); #1; wr_en_i=1'b0;
    wr_en_i=1'b1; wr_addr_i=2'd3; wr_data_i=32'hDFDEDDDC; @(posedge clk); #1; wr_en_i=1'b0;
    repeat(5) @(posedge clk);     // A DRAINING, pp_valid=1, byte_cnt=0

    // --- Phase 1: stall before consuming anything ---
    repeat(10) @(posedge clk);
    @(posedge clk); #1;
    if (pp_valid_o !== 1'b1) begin
        $display("  FAIL [T17] pp_valid dropped during pre-consume stall"); err_cnt=err_cnt+1;
    end else if (pp_data_o[7:0] !== 8'hD0) begin
        $display("  FAIL [T17] byte advanced during stall: got=0x%02h exp=0xD0", pp_data_o[7:0]); err_cnt=err_cnt+1;
    end else
        $display("  OK [T17] phase1: pp_valid stable, byte 0=0xD0 held during stall");

    // --- Phase 2: consume 2 bytes then stall mid-word ---
    pp_ready_i = 1'b1;
    @(posedge clk); #1;    // consume byte 0 (D0) → byte_cnt=1
    @(posedge clk); #1;    // consume byte 1 (D1) → byte_cnt=2
    pp_ready_i = 1'b0;     // stall - byte_cnt must hold at 2

    repeat(10) @(posedge clk);
    @(posedge clk); #1;
    if (pp_valid_o !== 1'b1) begin
        $display("  FAIL [T17] pp_valid dropped during mid-word stall"); err_cnt=err_cnt+1;
    end else if (pp_data_o[7:0] !== 8'hD2) begin
        $display("  FAIL [T17] byte_cnt not held: got=0x%02h exp=0xD2", pp_data_o[7:0]); err_cnt=err_cnt+1;
    end else
        $display("  OK [T17] phase2: byte_cnt held at 2 (0xD2) during mid-word stall");

    // Drain remaining 14 bytes (bytes 2,3 of word 0 + all of words 1-3).
    // Need 14 consume cycles + 3 bubble cycles (1-cycle SRAM latency per word boundary) = 17.
    // Use 20 to cover any pipeline settling margin.
    pp_ready_i = 1'b1;
    repeat(20) begin
        @(posedge clk); #1;
    end
    pp_ready_i = 1'b0;
    repeat(5) @(posedge clk);

    if (buf_a_empty_o !== 1'b1) begin
        $display("  FAIL [T17] A not EMPTY after mid-word stall drain"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T17] drain completed after mid-word stall");

    // ==================================================================
    // T18  line_words=1 (minimum) - single-word line
    //       apply_reset latches line_words_i at reset time. Since apply_reset
    //       internally sets line_words_i=LINE_WORDS, we use buf_flush after
    //       setting line_words_i=1 to latch the new value.
    // ==================================================================
    test_num = 18;
    $display("\n--- T%0d: line_words=1 minimum ---", test_num);
    apply_reset;
    line_words_i = 3'd1;
    buf_flush_i = 1'b1; @(posedge clk); buf_flush_i = 1'b0;  // latch line_words=1
    @(posedge clk);

    // Write 1 word → FULL → swap → DRAINING
    wr_en_i=1'b1; wr_addr_i=2'd0; wr_data_i=32'hDDDD_1234; @(posedge clk); #1; wr_en_i=1'b0;
    repeat(5) @(posedge clk);

    pp_ready_i = 1'b1;
    repeat(30) @(posedge clk);    // drain 4 bytes (1 word)
    pp_ready_i = 1'b0;
    repeat(3) @(posedge clk);

    if (buf_a_empty_o !== 1'b1) begin
        $display("  FAIL [T18] A not EMPTY after line_words=1 drain"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T18] line_words=1: single-word line drained correctly");

    line_words_i = LINE_WORDS[ADDR_W:0];

    // ==================================================================
    // T19  Double consecutive flush
    // ==================================================================
    test_num = 19;
    $display("\n--- T%0d: double consecutive flush ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];

    write_line(32'hEE00_0000);    // fill A
    repeat(3) @(posedge clk);

    buf_flush_i = 1'b1; @(posedge clk); buf_flush_i = 1'b0;  // flush 1
    @(posedge clk);
    buf_flush_i = 1'b1; @(posedge clk); buf_flush_i = 1'b0;  // flush 2
    @(posedge clk);

    if (buf_a_empty_o !== 1'b1) begin
        $display("  FAIL [T19] A not EMPTY after double flush"); err_cnt=err_cnt+1;
    end else if (buf_b_empty_o !== 1'b1) begin
        $display("  FAIL [T19] B not EMPTY after double flush"); err_cnt=err_cnt+1;
    end else if (pp_valid_o !== 1'b0) begin
        $display("  FAIL [T19] pp_valid asserted after double flush"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T19] double flush: clean state");

    // Verify can write normally after double flush
    write_line(32'hFF00_0000);
    repeat(5) @(posedge clk);
    drain_and_check(32'hFF00_0000, 1'b0);
    repeat(3) @(posedge clk);
    if (buf_a_empty_o !== 1'b1) begin
        $display("  FAIL [T19] write/drain after double flush failed"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T19] write/drain after double flush works");

    // ==================================================================
    // T20  Simultaneous wr_en + soft_rst - flush must win
    //       wr_en and soft_rst arrive on the same posedge.
    //       SRAM may get written on that cycle (wr_en_safe is combinational)
    //       but buf state and wr_cnt must reset to EMPTY/0. Verify by
    //       writing a fresh full line afterwards and draining correctly.
    // ==================================================================
    test_num = 20;
    $display("\n--- T%0d: simultaneous wr_en + soft_rst ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];

    // Write 2 of 4 words to put buffer in FILLING state
    wr_en_i=1'b1; wr_addr_i=2'd0; wr_data_i=32'hCAFE_0001; @(posedge clk); #1; wr_en_i=1'b0;
    wr_en_i=1'b1; wr_addr_i=2'd1; wr_data_i=32'hCAFE_0002; @(posedge clk); #1; wr_en_i=1'b0;

    // Issue wr_en=1 and soft_rst=1 on the SAME posedge
    wr_en_i   = 1'b1;
    wr_addr_i = 2'd2;
    wr_data_i = 32'hBAD_BEEF;
    soft_rst_i = 1'b1;
    @(posedge clk); #1;
    wr_en_i    = 1'b0;
    soft_rst_i = 1'b0;
    @(posedge clk); #1;

    // Flush must win: both buffers EMPTY, wr_cnt=0, pp_valid=0
    if (buf_a_empty_o !== 1'b1) begin
        $display("  FAIL [T20] A not EMPTY after simultaneous flush+write"); err_cnt=err_cnt+1;
    end else if (buf_b_empty_o !== 1'b1) begin
        $display("  FAIL [T20] B not EMPTY after simultaneous flush+write"); err_cnt=err_cnt+1;
    end else if (pp_valid_o !== 1'b0) begin
        $display("  FAIL [T20] pp_valid asserted after flush"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T20] flush won: both EMPTY, pp_valid=0");

    // Verify clean operation after: write a full line and drain it
    write_line(32'hC0DE_0000);
    repeat(5) @(posedge clk);
    drain_and_check(32'hC0DE_0000, 1'b0);
    repeat(3) @(posedge clk);
    if (buf_a_empty_o !== 1'b1) begin
        $display("  FAIL [T20] normal write/drain failed after flush+write collision"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T20] clean write/drain after simultaneous flush+write");

    // ==================================================================
    // T21  pp_valid_o de-asserts after last byte consumed
    // ==================================================================
    test_num = 21;
    $display("\n--- T%0d: pp_valid de-asserts after last byte ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];

    write_line(32'hABCD_0000);
    repeat(5) @(posedge clk);

    // Drain all bytes except the last one
    pp_ready_i = 1'b1;
    // LINE_WORDS*4 - 1 = 15 bytes to consume, plus bubbles between words (3)
    repeat(18) begin
        @(posedge clk); #1;
    end
    // At this point we should be on the last byte (byte 3 of word 3)
    // pp_valid must still be 1
    if (pp_valid_o !== 1'b1) begin
        $display("  FAIL [T21] pp_valid dropped before last byte"); err_cnt=err_cnt+1;
    end

    // Consume the last byte - pp_valid must drop the cycle after
    @(posedge clk); #1;   // last byte consumed (drain_done fires)
    pp_ready_i = 1'b0;

    // pp_valid_o = rd_buf_state==DRAINING & data_valid_r
    // After drain_done: data_valid_r→0 and buf_a_state→EMPTY, so pp_valid=0
    if (pp_valid_o !== 1'b0) begin
        $display("  FAIL [T21] pp_valid did not deassert after last byte"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T21] pp_valid cleanly deasserts after last byte");

    repeat(2) @(posedge clk);
    if (buf_a_empty_o !== 1'b1) begin
        $display("  FAIL [T21] A not EMPTY after full drain"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T21] buf_a EMPTY after drain");

    // ==================================================================
    // T22  buf_empty_irq fires on every frame (multi-frame check)
    // ==================================================================
    test_num = 22;
    $display("\n--- T%0d: buf_empty_irq fires every frame ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];

    for (j = 0; j < 3; j = j + 1) begin : frame_loop
        write_line(32'hF000_0000 + j);
        repeat(5) @(posedge clk);

        irq_cycles = 0;
        pp_ready_i = 1'b1;
        for (wait_cnt = 0; wait_cnt < 120; wait_cnt = wait_cnt + 1) begin
            @(posedge clk);
            if (buf_empty_irq_o) irq_cycles = irq_cycles + 1;
        end
        pp_ready_i = 1'b0;
        repeat(3) @(posedge clk);

        if (irq_cycles !== 1) begin
            $display("  FAIL [T22] frame %0d: irq high for %0d cycles, expected 1", j, irq_cycles);
            err_cnt = err_cnt + 1;
        end else
            $display("  OK [T22] frame %0d: buf_empty_irq fired exactly 1 cycle", j);
    end

    // ==================================================================
    // T23  wr_busy_o deasserts exactly 1 cycle after swap
    // ==================================================================
    test_num = 23;
    $display("\n--- T%0d: wr_busy deasserts after swap ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];

    write_line(32'hBEEF_0000);   // fills A → A=FULL
    // write_line returns at last_write_posedge+1ps: NBA settled, A=FULL, swap not yet fired
    if (wr_busy_o !== 1'b1) begin
        $display("  FAIL [T23] wr_busy not asserted when A=FULL"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T23] wr_busy=1 when A=FULL");

    // One posedge: swap fires (A=FULL & B=EMPTY) → wr→B(EMPTY), wr_busy drops
    @(posedge clk); #1;
    if (wr_busy_o !== 1'b0) begin
        $display("  FAIL [T23] wr_busy did not deassert after swap"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T23] wr_busy=0 one cycle after swap");

    pp_ready_i = 1'b1;
    repeat(50) @(posedge clk);
    pp_ready_i = 1'b0;

    // ==================================================================
    // T24  Write-while-FULL: extra wr_en dropped, SRAM not corrupted
    // ==================================================================
    test_num = 24;
    $display("\n--- T%0d: write-while-FULL dropped silently ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];

    // Fill A (4 words: 0xAA00-0xAA03)
    write_line(32'hAA00_0000);
    // write_line returns at last_write_posedge+1ps: A=FULL, swap not yet fired
    if (wr_busy_o !== 1'b1) begin
        $display("  FAIL [T24] wr_busy not asserted when A=FULL"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T24] wr_busy=1 when A=FULL");

    // Issue rogue write: signals set NOW, sampled at next posedge (= swap posedge).
    // At that posedge wr_buf_state is still combinationally FULL → wr_en_safe=0 → dropped.
    wr_en_i   = 1'b1;
    wr_addr_i = 2'd0;
    wr_data_i = 32'hDEAD_BEEF;   // must NOT appear in drain
    @(posedge clk); #1;           // swap fires; rogue write gated by wr_en_safe=0
    wr_en_i   = 1'b0;

    // After swap: wr→B(EMPTY), wr_busy=0. Drain A and verify original data intact.
    repeat(2) @(posedge clk);
    drain_and_check(32'hAA00_0000, 1'b0);
    $display("  OK [T24] drain data correct - rogue write was dropped");

    // ==================================================================
    // T25  Flush during DRAINING clears mid-drain state
    // ==================================================================
    test_num = 25;
    $display("\n--- T%0d: flush during DRAINING ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];

    write_line(32'hCC00_0000);
    // Wait for DRAINING to start (swap fires 1 cycle after FULL)
    @(posedge clk); #1;   // swap
    repeat(3) @(posedge clk);

    // Consume 1 byte then flush mid-drain
    pp_ready_i = 1'b1;
    @(posedge clk); #1;
    pp_ready_i = 1'b0;

    buf_flush_i = 1'b1;
    @(posedge clk); #1;
    buf_flush_i = 1'b0;

    // Both buffers must be EMPTY, pp_valid must be 0
    if (buf_a_empty_o !== 1'b1 || buf_b_empty_o !== 1'b1) begin
        $display("  FAIL [T25] buffers not EMPTY after mid-drain flush"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T25] mid-drain flush -> both EMPTY");
    if (pp_valid_o !== 1'b0) begin
        $display("  FAIL [T25] pp_valid still high after flush"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T25] pp_valid=0 after flush");

    // Verify clean write+drain after flush
    write_line(32'hDD00_0000);
    repeat(3) @(posedge clk);
    drain_and_check(32'hDD00_0000, 1'b0);
    $display("  OK [T25] clean write/drain after mid-drain flush");

    // ==================================================================
    // T26  active_wr_buf_o / active_rd_buf_o / wr_buf_sel_o track swap
    // ==================================================================
    test_num = 26;
    $display("\n--- T%0d: active_wr/rd_buf_o track swap ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];

    // After reset: wr→A(0), rd→B(1)
    @(posedge clk); #1;
    if (active_wr_buf_o !== 1'b0) begin
        $display("  FAIL [T26] active_wr_buf should be 0 after reset"); err_cnt=err_cnt+1;
    end else $display("  OK [T26] active_wr_buf=0 after reset");
    if (active_rd_buf_o !== 1'b1) begin
        $display("  FAIL [T26] active_rd_buf should be 1 after reset"); err_cnt=err_cnt+1;
    end else $display("  OK [T26] active_rd_buf=1 after reset");
    if (wr_buf_sel_o !== 1'b0) begin
        $display("  FAIL [T26] wr_buf_sel_o should be 0 after reset"); err_cnt=err_cnt+1;
    end else $display("  OK [T26] wr_buf_sel_o=0 after reset");

    // Fill A → swap → wr→B, rd→A
    write_line(32'hEE00_0000);
    @(posedge clk); #1;   // swap fires
    if (active_wr_buf_o !== 1'b1) begin
        $display("  FAIL [T26] active_wr_buf should be 1 after swap"); err_cnt=err_cnt+1;
    end else $display("  OK [T26] active_wr_buf=1 after swap (wr→B)");
    if (active_rd_buf_o !== 1'b0) begin
        $display("  FAIL [T26] active_rd_buf should be 0 after swap"); err_cnt=err_cnt+1;
    end else $display("  OK [T26] active_rd_buf=0 after swap (rd→A)");

    pp_ready_i = 1'b1;
    repeat(60) @(posedge clk);
    pp_ready_i = 1'b0;

    // ==================================================================
    // T27  line_words_i change mid-fill is ignored; latches at next swap
    // ==================================================================
    test_num = 27;
    $display("\n--- T%0d: line_words change mid-fill ignored ---", test_num);
    apply_reset;
    line_words_i = LINE_WORDS[ADDR_W:0];  // 4 words

    // Write first 2 of 4 words
    @(posedge clk);
    wr_en_i   = 1'b1;
    wr_addr_i = 2'd0;
    wr_data_i = 32'hFF00_0000;
    @(posedge clk); #1; wr_en_i = 1'b0;

    @(posedge clk);
    wr_en_i   = 1'b1;
    wr_addr_i = 2'd1;
    wr_data_i = 32'hFF00_0001;
    @(posedge clk); #1; wr_en_i = 1'b0;

    // Change line_words_i mid-fill - must be ignored for current frame
    line_words_i = 3'd2;

    // A must still be FILLING (not FULL yet - latched value is 4)
    @(posedge clk); #1;
    if (buf_a_full_o !== 1'b0) begin
        $display("  FAIL [T27] A went FULL at word 2 - mid-fill change was NOT ignored"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T27] A still FILLING after 2 words (mid-fill change ignored)");

    // Complete the 4-word fill
    @(posedge clk);
    wr_en_i   = 1'b1;
    wr_addr_i = 2'd2;
    wr_data_i = 32'hFF00_0002;
    @(posedge clk); #1; wr_en_i = 1'b0;

    @(posedge clk);
    wr_en_i   = 1'b1;
    wr_addr_i = 2'd3;
    wr_data_i = 32'hFF00_0003;
    @(posedge clk); #1; wr_en_i = 1'b0;
    // At 4th_write_posedge+1ps: NBA settled, buf_a_state_r=FULL. Check immediately
    // before the next posedge fires the swap (FULL→DRAINING).
    if (buf_a_full_o !== 1'b1) begin
        $display("  FAIL [T27] A not FULL after 4 words"); err_cnt=err_cnt+1;
    end else
        $display("  OK [T27] A FULL after correct 4-word fill");

    // swap fires; next frame latches line_words_i=2
    @(posedge clk); #1;   // swap
    // drain the 4-word first frame (line_words_latched still = 4 until next swap)
    pp_ready_i = 1'b1;
    repeat(30) @(posedge clk);
    pp_ready_i = 1'b0;

    // ==================================================================
    // T28  SW mode: sw_buf_wr_sel_i selects write buffer
    // ==================================================================
    test_num = 28;
    $display("\n--- T%0d: SW mode sw_buf_wr_sel_i selects write buffer ---", test_num);
    apply_reset;
    line_words_i    = LINE_WORDS[ADDR_W:0];
    buf_swap_mode_i = 1'b1;
    sw_buf_wr_sel_i = 1'b0;   // SW: wr→A, rd→B
    @(posedge clk); #1;

    if (active_wr_buf_o !== 1'b0) begin
        $display("  FAIL [T28] SW mode: wr should be A when sw_buf_wr_sel=0"); err_cnt=err_cnt+1;
    end else $display("  OK [T28] SW mode wr→A when sw_buf_wr_sel_i=0");

    // Write a line to A
    write_line(32'hAB00_0000);
    repeat(3) @(posedge clk); #1;
    if (buf_a_full_o !== 1'b1) begin
        $display("  FAIL [T28] A not FULL after SW-mode write"); err_cnt=err_cnt+1;
    end else $display("  OK [T28] A FULL in SW mode");

    // SW switch: wr→B, rd→A
    sw_buf_wr_sel_i = 1'b1;
    @(posedge clk); #1;
    if (active_wr_buf_o !== 1'b1) begin
        $display("  FAIL [T28] SW mode: wr should be B after sw_buf_wr_sel=1"); err_cnt=err_cnt+1;
    end else $display("  OK [T28] SW mode wr→B after sw_buf_wr_sel_i=1");
    if (active_rd_buf_o !== 1'b0) begin
        $display("  FAIL [T28] SW mode: rd should be A after sw_buf_wr_sel=1"); err_cnt=err_cnt+1;
    end else $display("  OK [T28] SW mode rd→A (complement) after sw_buf_wr_sel_i=1");

    // Drain A (which is FULL → DRAINING now that rd_buf=A).
    // Keep pp_ready=0 for 3 cycles so SRAM pipeline fills without consuming bytes,
    // then hand off to drain_and_check which starts from word 0 byte 0.
    repeat(3) @(posedge clk);
    drain_and_check(32'hAB00_0000, 1'b0);
    $display("  OK [T28] SW mode drain A correct");

    buf_swap_mode_i = 1'b0;

    // ==================================================================
    // Summary
    // ==================================================================
    repeat(5) @(posedge clk);
    $display("\n========================================");
    if (err_cnt == 0)
        $display("  ALL TESTS PASSED  (%0d tests)", test_num);
    else
        $display("  FAILED: %0d error(s) across %0d tests", err_cnt, test_num);
    $display("========================================\n");

    $finish;
end

// -----------------------------------------------------------------------
// Watchdog
// -----------------------------------------------------------------------
initial begin
    #500000;
    $display("WATCHDOG: simulation exceeded 500 us");
    $finish;
end

endmodule

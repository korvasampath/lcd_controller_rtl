`timescale 1ns/1ps
// Module      : lcd_cmd_fifo
// Description : CMD FIFO — apb_clk write side, sys_clk read side.
//               SW writes 2×32-bit words per command (Word0 then Word1).
//               Shadow register assembles 64-bit entry; pushed after Word1 write.
//               Core FIFO: lcd_async_fifo (DSIZE=64, ASIZE=4 → 16 entries × 64-bit).
//               Unpacker FSM streams {dc_flag, data[7:0]} bytes to Priority MUX.
//               Occupancy (level_o) tracked in apb_clk via push counter +
//               toggle-sync on rinc — no changes to lcd_async_fifo needed.
//
//               soft_rst_i behavior (1-cycle pulse, sys_clk domain):
//                 - Resets unpacker FSM to IDLE.
//                 - If mid-unpack (UNPACK state), asserts rinc to advance rptr past
//                   the partial entry — entry is dropped, not retried.
//                 - Remaining unread FIFO entries are preserved (rptr NOT reset to 0).
//                 - Note: note_cmd_fifo.md states rd_ptr=0 on soft_rst; this is
//                   corrected here — resetting rptr to 0 while wptr stays ahead
//                   would re-expose already-consumed locations. Design decision:
//                   soft_rst drops only the current in-progress entry.
//                 - level_r decrements correctly via toggle-sync on the drop rinc.
//                 - cmd_valid_o is gated with ~soft_rst_i to suppress spurious
//                   1-cycle valid on the reset edge.
//
//               push_data uses wr_data_i directly for [63:32] on push cycle to
//               avoid the same-edge timing hazard of reading shadow_r[63:32]
//               while it is being written.
// Author      : Sampath Korva
// Revision    : 1.0 — 2026-04-21
// Clocks      : apb_clk (write side), sys_clk (400 MHz, read side)
// Resets      : apb_rst_n (write domain, active-low async), sys_rst_n (read domain, active-low async)

module lcd_cmd_fifo (
    // Write side — apb_clk domain
    input  logic        apb_clk,
    input  logic        apb_rst_n,
    input  logic        wr_en_i,
    input  logic [31:0] wr_data_i,
    output logic        full_o,
    output logic        half_empty_o,
    output logic [4:0]  level_o,

    // Read side — sys_clk domain
    input  logic        sys_clk,
    input  logic        sys_rst_n,
    input  logic        soft_rst_i,     // 1-cycle self-clearing pulse from LCD_CTRL reg
    output logic        cmd_valid_o,
    output logic [8:0]  cmd_data_o,     // {dc_flag, data[7:0]}
    input  logic        cmd_ready_i,
    output logic        empty_o
);

    // -------------------------------------------------------------------------
    // Internal signals
    // -------------------------------------------------------------------------

    // Write domain (apb_clk)
    logic [31:0] word0_r;
    logic        word_sel_r;        // 0=awaiting Word0, 1=awaiting Word1
    logic [63:0] push_data;
    logic        push_en;

    // Read domain (sys_clk)
    logic [63:0] fifo_rdata;
    logic        fifo_empty;
    logic        rinc;

    // Toggle sync — rinc (sys_clk) → pop_pulse (apb_clk)
    logic        rinc_toggle_r;
    logic        rinc_toggle_sync;
    logic        rinc_toggle_prev_r;
    logic        pop_pulse;

    // Level counter (apb_clk)
    logic [4:0]  level_r;

    // Unpacker FSM (sys_clk)
    typedef enum logic [0:0] {IDLE, UNPACK} unpack_t;
    unpack_t     state_r;
    logic [63:0] entry_r;
    logic [1:0]  payload_len_r;
    logic [1:0]  byte_idx_r;

    // -------------------------------------------------------------------------
    // Write side — shadow register + push logic (apb_clk)
    // -------------------------------------------------------------------------
    always_ff @(posedge apb_clk or negedge apb_rst_n) begin
        if (!apb_rst_n) begin
            word0_r    <= '0;
            word_sel_r <= 1'b0;
        end else if (wr_en_i && !full_o) begin
            if (!word_sel_r)
                word0_r <= wr_data_i;
            word_sel_r <= ~word_sel_r;
        end
    end

    // push_en on Word1 write. push_data uses wr_data_i directly for [63:32]
    // to avoid the same-edge timing hazard of reading shadow_r on the push cycle.
    assign push_en   = wr_en_i & word_sel_r & ~full_o;
    assign push_data = {wr_data_i, word0_r};    // {Word1[63:32], Word0[31:0]}

    // -------------------------------------------------------------------------
    // Async FIFO core — 16 entries × 64-bit
    // -------------------------------------------------------------------------
    lcd_async_fifo #(.DSIZE(64), .ASIZE(4)) u_fifo (
        .wclk     (apb_clk),
        .wrst_n   (apb_rst_n),
        .wdata_i  (push_data),
        .winc_i   (push_en),
        .wfull_o  (full_o),

        .rclk     (sys_clk),
        .rrst_n   (sys_rst_n),
        .rdata_o  (fifo_rdata),
        .rinc_i   (rinc),
        .rempty_o (fifo_empty)
    );

    // Mask empty to Priority MUX during soft reset so no stale bytes leak out
    assign empty_o = fifo_empty | soft_rst_i;

    // -------------------------------------------------------------------------
    // Level tracking — apb_clk domain
    // Toggle-synchronize rinc (sys_clk) into apb_clk to get a pop_pulse.
    // -------------------------------------------------------------------------
    // Do NOT reset on soft_rst_i — rinc fires on the same cycle (drop path),
    // so the toggle must propagate to give pop_pulse and decrement level_r.
    always_ff @(posedge sys_clk or negedge sys_rst_n) begin
        if (!sys_rst_n) rinc_toggle_r <= 1'b0;
        else            rinc_toggle_r <= rinc_toggle_r ^ rinc;
    end

    lcd_2ff_sync #(.SIZE(1)) u_sync_rinc (
        .clk   (apb_clk),
        .rst_n (apb_rst_n),
        .din_i (rinc_toggle_r),
        .q2_o  (rinc_toggle_sync)
    );

    always_ff @(posedge apb_clk or negedge apb_rst_n) begin
        if (!apb_rst_n) rinc_toggle_prev_r <= 1'b0;
        else            rinc_toggle_prev_r <= rinc_toggle_sync;
    end

    assign pop_pulse = rinc_toggle_sync ^ rinc_toggle_prev_r;

    always_ff @(posedge apb_clk or negedge apb_rst_n) begin
        if (!apb_rst_n) level_r <= '0;
        else case ({push_en, pop_pulse})
            2'b10:   level_r <= level_r + 5'd1;
            2'b01:   level_r <= level_r - 5'd1;
            default: level_r <= level_r;    // 2'b00 no change, 2'b11 simultaneous push+pop
        endcase
    end

    assign level_o      = level_r;
    assign half_empty_o = (level_r <= 5'd8);

    // -------------------------------------------------------------------------
    // Unpacker FSM — sys_clk domain
    // Reads one 64-bit entry, streams bytes in order:
    //   byte_idx=0 : {1'b0, entry[7:0]}   — CMD_BYTE,  dc_flag=0
    //   byte_idx=1 : {1'b1, entry[39:32]} — Byte1,     dc_flag=1
    //   byte_idx=2 : {1'b1, entry[47:40]} — Byte2,     dc_flag=1
    //   byte_idx=3 : {1'b1, entry[55:48]} — Byte3,     dc_flag=1
    // FIFO read pointer advances (rinc) only after last byte consumed.
    // -------------------------------------------------------------------------
    always_ff @(posedge sys_clk or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            state_r       <= IDLE;
            entry_r       <= '0;
            payload_len_r <= '0;
            byte_idx_r    <= '0;
        end else if (soft_rst_i) begin
            state_r       <= IDLE;
            entry_r       <= '0;
            payload_len_r <= '0;
            byte_idx_r    <= '0;
        end else begin
            case (state_r)
                IDLE: begin
                    if (!fifo_empty) begin
                        entry_r       <= fifo_rdata;
                        payload_len_r <= (fifo_rdata[23:16] > 8'd3) ? 2'd3 : fifo_rdata[17:16];
                        byte_idx_r    <= 2'd0;
                        state_r       <= UNPACK;
                    end
                end

                UNPACK: begin
                    if (cmd_ready_i) begin
                        if (byte_idx_r == payload_len_r)
                            state_r <= IDLE;
                        else
                            byte_idx_r <= byte_idx_r + 2'd1;
                    end
                end

                default: state_r <= IDLE;
            endcase
        end
    end

    // Normal: advance rptr when last byte consumed.
    // soft_rst drop path: advance rptr on soft_rst_i if mid-unpack (UNPACK state)
    // so the partial entry is discarded and not retried after reset.
    assign rinc = ((state_r == UNPACK) & cmd_ready_i & (byte_idx_r == payload_len_r))
                | (soft_rst_i & (state_r == UNPACK));

    // Gated with ~soft_rst_i to suppress spurious 1-cycle valid on the reset edge
    // (state_r is still UNPACK combinationally on the soft_rst cycle).
    assign cmd_valid_o = (state_r == UNPACK) & ~soft_rst_i;

    always_comb begin
        case (byte_idx_r)
            2'd0:    cmd_data_o = {1'b0, entry_r[7:0]};    // CMD_BYTE,  dc=0
            2'd1:    cmd_data_o = {1'b1, entry_r[39:32]};  // Byte1,     dc=1
            2'd2:    cmd_data_o = {1'b1, entry_r[47:40]};  // Byte2,     dc=1
            default: cmd_data_o = {1'b1, entry_r[55:48]};  // Byte3,     dc=1
        endcase
    end

endmodule

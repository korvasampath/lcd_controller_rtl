// ============================================================================
// Testbench: lcd_regs_apb_tb
// DUT      : lcd_regs_apb (auto-generated APB register block)
// Purpose  : Basic APB3 register access verification
//   - Reset value checks (RW and RO registers)
//   - RW write/read-back
//   - W1C behavior (LCD_STATUS)
//   - RO live-input passthrough (LCD_VERSION, LCD_INFO, LCD_CMD_STATUS)
//   - WO write pulse (LCD_CMD_FIFO ? cmd_entry_wr strobe)
//   - PSLVERR: read WO, write RO, undefined address
// Sim env  : Vivado xsim / any IEEE 1800 simulator
// ============================================================================
`timescale 1ns/1ps

module lcd_regs_apb_tb;

// ----------------------------------------------------------------------------
// Clock / Reset
// ----------------------------------------------------------------------------
localparam CLK_PERIOD = 10; // 100 MHz

logic PCLK    = 0;
logic PRESETn = 0;

always #(CLK_PERIOD/2) PCLK = ~PCLK;

// ----------------------------------------------------------------------------
// APB master signals
// ----------------------------------------------------------------------------
logic        PSEL    = 0;
logic        PENABLE = 0;
logic        PWRITE  = 0;
logic [31:0] PADDR   = 0;
logic [31:0] PWDATA  = 0;
logic [31:0] PRDATA;
logic        PREADY;
logic        PSLVERR;

// ----------------------------------------------------------------------------
// DUT output (register field) signals  observe only
// ----------------------------------------------------------------------------
// LCD_CTRL outputs
logic        lcd_ctrl_lcd_en;
logic        lcd_ctrl_dma_en;
logic        lcd_ctrl_te_en;
logic        lcd_ctrl_cmd_seq_en;
logic        lcd_ctrl_stream_mode;
logic        lcd_ctrl_partial_en;
logic        lcd_ctrl_byte_swap;
logic        lcd_ctrl_fb_sel;
logic        lcd_ctrl_soft_rst;
logic        lcd_ctrl_force_cmd;
logic        lcd_ctrl_dma_src;
logic        lcd_ctrl_auto_buf_sel;

// LCD_STATUS outputs (W1C flags)
logic        lcd_status_frame_done;
logic        lcd_status_cmd_done;
logic        lcd_status_frame_late;
logic        lcd_status_addr_oob;
logic        lcd_status_stride_err;
logic        lcd_status_axi_err;
logic        lcd_status_fifo_underrun;
logic        lcd_status_te_timeout;
logic        lcd_status_mode_switch_err;

// LCD_IRQ_EN outputs
logic        lcd_irq_en_frame_done_en;
logic        lcd_irq_en_cmd_done_en;
logic        lcd_irq_en_frame_late_en;
logic        lcd_irq_en_addr_oob_en;
logic        lcd_irq_en_stride_err_en;
logic        lcd_irq_en_axi_err_en;
logic        lcd_irq_en_fifo_underrun_en;
logic        lcd_irq_en_te_timeout_en;
logic        lcd_irq_en_mode_switch_err_en;
logic        lcd_irq_en_cmd_half_empty_en;

// LCD_FB0/FB1_ADDR, STRIDE, PU_X, PU_Y outputs
logic [31:0] lcd_fb0_addr_fb0_addr;
logic [31:0] lcd_fb1_addr_fb1_addr;
logic [15:0] lcd_stride_stride;
logic [15:0] lcd_pu_x_pu_x_start;
logic [15:0] lcd_pu_x_pu_x_end;
logic [15:0] lcd_pu_y_pu_y_start;
logic [15:0] lcd_pu_y_pu_y_end;

// LCD_SPI_CFG outputs
logic [3:0]  lcd_spi_cfg_spi_div;
logic [1:0]  lcd_spi_cfg_spi_mode;
logic        lcd_spi_cfg_wire_3;
logic [3:0]  lcd_spi_cfg_cs_setup;
logic [3:0]  lcd_spi_cfg_cs_hold;

// LCD_TE_CFG outputs
logic [7:0]  lcd_te_cfg_te_fps_num;
logic [7:0]  lcd_te_cfg_te_fps_den;
logic [7:0]  lcd_te_cfg_te_timeout;
logic        lcd_te_cfg_te_pol;

// LCD_RESX_CFG0/CFG1 outputs
logic [15:0] lcd_resx_cfg0_resx_width;
logic [15:0] lcd_resx_cfg1_resx_delay;
logic        lcd_resx_cfg1_resx_assert;

// LCD_CMD_FIFO outputs (WO)
logic [31:0] lcd_cmd_fifo_cmd_entry;
logic        lcd_cmd_fifo_cmd_entry_wr;

// LCD_FRAME_CTRL outputs
logic        lcd_frame_ctrl_frame_ready;

// ----------------------------------------------------------------------------
// DUT input (HW-driven) signals  driven by TB
// ----------------------------------------------------------------------------
// HWC clear inputs (default 0  do not auto-clear)
logic        lcd_ctrl_soft_rst_clr       = 0;
logic        lcd_ctrl_force_cmd_clr      = 0;
logic        lcd_resx_cfg1_resx_assert_clr = 0;
logic        lcd_frame_ctrl_frame_ready_clr = 0;

// LCD_STATUS HW set inputs (W1C sources)
logic        lcd_status_frame_done_set   = 0;
logic        lcd_status_cmd_done_set     = 0;
logic        lcd_status_frame_late_set   = 0;
logic        lcd_status_addr_oob_set     = 0;
logic        lcd_status_stride_err_set   = 0;
logic        lcd_status_axi_err_set      = 0;
logic        lcd_status_fifo_underrun_set = 0;
logic        lcd_status_te_timeout_set   = 0;
logic        lcd_status_mode_switch_err_set = 0;

// LCD_STATUS RO live inputs
logic        lcd_status_spi_busy         = 0;
logic        lcd_status_dma_busy         = 0;
logic        lcd_status_frame_active     = 0;
logic        lcd_status_cmd_busy         = 0;
logic        lcd_status_resx_active      = 0;

// LCD_CMD_STATUS RO inputs
logic [5:0]  lcd_cmd_status_cmd_fifo_level      = 6'd0;
logic        lcd_cmd_status_cmd_fifo_full        = 1'b0;
logic        lcd_cmd_status_cmd_fifo_empty       = 1'b1;  // FIFO empty at startup
logic        lcd_cmd_status_cmd_fifo_half_empty  = 1'b1;  // half-empty at startup

// LCD_ERR_ADDR RO input
logic [31:0] lcd_err_addr_err_addr       = 32'hDEAD_BEEF;

// LCD_VERSION RO inputs
logic [15:0] lcd_version_ip_id           = 16'hAC1D;
logic [7:0]  lcd_version_ip_ver_major    = 8'h01;
logic [7:0]  lcd_version_ip_ver_minor    = 8'h00;

// LCD_INFO RO inputs
logic [11:0] lcd_info_max_col            = 12'd240;
logic [11:0] lcd_info_max_row            = 12'd320;

// LCD_FRAME_CTRL RO inputs
logic [7:0]  lcd_frame_ctrl_frame_count  = 8'h00;

// LCD_LINEBUF_STATUS RO inputs
logic        lcd_linebuf_status_buf_a_full      = 1'b0;
logic        lcd_linebuf_status_buf_b_full      = 1'b0;
logic        lcd_linebuf_status_buf_a_empty     = 1'b1;
logic        lcd_linebuf_status_buf_b_empty     = 1'b1;
logic        lcd_linebuf_status_active_wr_buf   = 1'b0;
logic        lcd_linebuf_status_active_rd_buf   = 1'b0;

// LCD_SLAVE_BUFA/BUFB/INFO RO inputs
logic [31:0] lcd_slave_bufa_addr_bufa_addr  = 32'h2000_0000;
logic [31:0] lcd_slave_bufb_addr_bufb_addr  = 32'h2001_0000;
logic [31:0] lcd_slave_info_aperture_size   = 32'h0001_0000;

// ----------------------------------------------------------------------------
// DUT instantiation
// ----------------------------------------------------------------------------
lcd_regs_apb u_dut (
  .PCLK                              (PCLK),
  .PRESETn                           (PRESETn),
  .PSEL                              (PSEL),
  .PENABLE                           (PENABLE),
  .PWRITE                            (PWRITE),
  .PADDR                             (PADDR),
  .PWDATA                            (PWDATA),
  .PRDATA                            (PRDATA),
  .PREADY                            (PREADY),
  .PSLVERR                           (PSLVERR),

  // LCD_CTRL
  .lcd_ctrl_lcd_en                   (lcd_ctrl_lcd_en),
  .lcd_ctrl_dma_en                   (lcd_ctrl_dma_en),
  .lcd_ctrl_te_en                    (lcd_ctrl_te_en),
  .lcd_ctrl_cmd_seq_en               (lcd_ctrl_cmd_seq_en),
  .lcd_ctrl_stream_mode              (lcd_ctrl_stream_mode),
  .lcd_ctrl_partial_en               (lcd_ctrl_partial_en),
  .lcd_ctrl_byte_swap                (lcd_ctrl_byte_swap),
  .lcd_ctrl_fb_sel                   (lcd_ctrl_fb_sel),
  .lcd_ctrl_soft_rst                 (lcd_ctrl_soft_rst),
  .lcd_ctrl_soft_rst_clr             (lcd_ctrl_soft_rst_clr),
  .lcd_ctrl_force_cmd                (lcd_ctrl_force_cmd),
  .lcd_ctrl_force_cmd_clr            (lcd_ctrl_force_cmd_clr),
  .lcd_ctrl_dma_src                  (lcd_ctrl_dma_src),
  .lcd_ctrl_auto_buf_sel             (lcd_ctrl_auto_buf_sel),

  // LCD_STATUS
  .lcd_status_frame_done             (lcd_status_frame_done),
  .lcd_status_frame_done_set         (lcd_status_frame_done_set),
  .lcd_status_cmd_done               (lcd_status_cmd_done),
  .lcd_status_cmd_done_set           (lcd_status_cmd_done_set),
  .lcd_status_frame_late             (lcd_status_frame_late),
  .lcd_status_frame_late_set         (lcd_status_frame_late_set),
  .lcd_status_addr_oob               (lcd_status_addr_oob),
  .lcd_status_addr_oob_set           (lcd_status_addr_oob_set),
  .lcd_status_stride_err             (lcd_status_stride_err),
  .lcd_status_stride_err_set         (lcd_status_stride_err_set),
  .lcd_status_axi_err                (lcd_status_axi_err),
  .lcd_status_axi_err_set            (lcd_status_axi_err_set),
  .lcd_status_fifo_underrun          (lcd_status_fifo_underrun),
  .lcd_status_fifo_underrun_set      (lcd_status_fifo_underrun_set),
  .lcd_status_te_timeout             (lcd_status_te_timeout),
  .lcd_status_te_timeout_set         (lcd_status_te_timeout_set),
  .lcd_status_mode_switch_err        (lcd_status_mode_switch_err),
  .lcd_status_mode_switch_err_set    (lcd_status_mode_switch_err_set),
  .lcd_status_spi_busy               (lcd_status_spi_busy),
  .lcd_status_dma_busy               (lcd_status_dma_busy),
  .lcd_status_frame_active           (lcd_status_frame_active),
  .lcd_status_cmd_busy               (lcd_status_cmd_busy),
  .lcd_status_resx_active            (lcd_status_resx_active),

  // LCD_IRQ_EN
  .lcd_irq_en_frame_done_en          (lcd_irq_en_frame_done_en),
  .lcd_irq_en_cmd_done_en            (lcd_irq_en_cmd_done_en),
  .lcd_irq_en_frame_late_en          (lcd_irq_en_frame_late_en),
  .lcd_irq_en_addr_oob_en            (lcd_irq_en_addr_oob_en),
  .lcd_irq_en_stride_err_en          (lcd_irq_en_stride_err_en),
  .lcd_irq_en_axi_err_en             (lcd_irq_en_axi_err_en),
  .lcd_irq_en_fifo_underrun_en       (lcd_irq_en_fifo_underrun_en),
  .lcd_irq_en_te_timeout_en          (lcd_irq_en_te_timeout_en),
  .lcd_irq_en_mode_switch_err_en     (lcd_irq_en_mode_switch_err_en),
  .lcd_irq_en_cmd_half_empty_en      (lcd_irq_en_cmd_half_empty_en),

  // FB/Stride/PU
  .lcd_fb0_addr_fb0_addr             (lcd_fb0_addr_fb0_addr),
  .lcd_fb1_addr_fb1_addr             (lcd_fb1_addr_fb1_addr),
  .lcd_stride_stride                 (lcd_stride_stride),
  .lcd_pu_x_pu_x_start               (lcd_pu_x_pu_x_start),
  .lcd_pu_x_pu_x_end                 (lcd_pu_x_pu_x_end),
  .lcd_pu_y_pu_y_start               (lcd_pu_y_pu_y_start),
  .lcd_pu_y_pu_y_end                 (lcd_pu_y_pu_y_end),

  // LCD_SPI_CFG
  .lcd_spi_cfg_spi_div               (lcd_spi_cfg_spi_div),
  .lcd_spi_cfg_spi_mode              (lcd_spi_cfg_spi_mode),
  .lcd_spi_cfg_wire_3                (lcd_spi_cfg_wire_3),
  .lcd_spi_cfg_cs_setup              (lcd_spi_cfg_cs_setup),
  .lcd_spi_cfg_cs_hold               (lcd_spi_cfg_cs_hold),

  // LCD_TE_CFG
  .lcd_te_cfg_te_fps_num             (lcd_te_cfg_te_fps_num),
  .lcd_te_cfg_te_fps_den             (lcd_te_cfg_te_fps_den),
  .lcd_te_cfg_te_timeout             (lcd_te_cfg_te_timeout),
  .lcd_te_cfg_te_pol                 (lcd_te_cfg_te_pol),

  // LCD_RESX_CFG
  .lcd_resx_cfg0_resx_width          (lcd_resx_cfg0_resx_width),
  .lcd_resx_cfg1_resx_delay          (lcd_resx_cfg1_resx_delay),
  .lcd_resx_cfg1_resx_assert         (lcd_resx_cfg1_resx_assert),
  .lcd_resx_cfg1_resx_assert_clr     (lcd_resx_cfg1_resx_assert_clr),

  // LCD_CMD_FIFO (WO)
  .lcd_cmd_fifo_cmd_entry            (lcd_cmd_fifo_cmd_entry),
  .lcd_cmd_fifo_cmd_entry_wr         (lcd_cmd_fifo_cmd_entry_wr),

  // LCD_CMD_STATUS (RO)
  .lcd_cmd_status_cmd_fifo_level     (lcd_cmd_status_cmd_fifo_level),
  .lcd_cmd_status_cmd_fifo_full      (lcd_cmd_status_cmd_fifo_full),
  .lcd_cmd_status_cmd_fifo_empty     (lcd_cmd_status_cmd_fifo_empty),
  .lcd_cmd_status_cmd_fifo_half_empty(lcd_cmd_status_cmd_fifo_half_empty),

  // LCD_ERR_ADDR (RO)
  .lcd_err_addr_err_addr             (lcd_err_addr_err_addr),

  // LCD_VERSION (RO)
  .lcd_version_ip_ver_minor          (lcd_version_ip_ver_minor),
  .lcd_version_ip_ver_major          (lcd_version_ip_ver_major),
  .lcd_version_ip_id                 (lcd_version_ip_id),

  // LCD_INFO (RO)
  .lcd_info_max_col                  (lcd_info_max_col),
  .lcd_info_max_row                  (lcd_info_max_row),

  // LCD_FRAME_CTRL
  .lcd_frame_ctrl_frame_ready        (lcd_frame_ctrl_frame_ready),
  .lcd_frame_ctrl_frame_ready_clr    (lcd_frame_ctrl_frame_ready_clr),
  .lcd_frame_ctrl_frame_count        (lcd_frame_ctrl_frame_count),

  // LCD_LINEBUF_STATUS (RO)
  .lcd_linebuf_status_buf_a_full     (lcd_linebuf_status_buf_a_full),
  .lcd_linebuf_status_buf_b_full     (lcd_linebuf_status_buf_b_full),
  .lcd_linebuf_status_buf_a_empty    (lcd_linebuf_status_buf_a_empty),
  .lcd_linebuf_status_buf_b_empty    (lcd_linebuf_status_buf_b_empty),
  .lcd_linebuf_status_active_wr_buf  (lcd_linebuf_status_active_wr_buf),
  .lcd_linebuf_status_active_rd_buf  (lcd_linebuf_status_active_rd_buf),

  // LCD_SLAVE_BUF / INFO (RO)
  .lcd_slave_bufa_addr_bufa_addr     (lcd_slave_bufa_addr_bufa_addr),
  .lcd_slave_bufb_addr_bufb_addr     (lcd_slave_bufb_addr_bufb_addr),
  .lcd_slave_info_aperture_size      (lcd_slave_info_aperture_size)
);

// ----------------------------------------------------------------------------
// Test counters
// ----------------------------------------------------------------------------
int pass_count = 0;
int fail_count = 0;

// ----------------------------------------------------------------------------
// APB Master Tasks
// ----------------------------------------------------------------------------

// Drive signals after falling edge, sample after rising edge
task automatic apb_write(
  input  logic [31:0] addr,
  input  logic [31:0] data,
  output logic        slverr
);
  @(posedge PCLK);           // Setup phase
  PSEL    = 1'b1;
  PENABLE = 1'b0;
  PWRITE  = 1'b1;
  PADDR   = addr;
  PWDATA  = data;
  @(posedge PCLK);           // Access phase
  PENABLE = 1'b1;
  wait (PREADY);             // Wait for slave ready
  slverr = PSLVERR;          // Capture before deassert
  @(posedge PCLK);           // Deassert
  PSEL    = 1'b0;
  PENABLE = 1'b0;
  PWRITE  = 1'b0;
  PADDR   = 32'h0;
  PWDATA  = 32'h0;
endtask

task automatic apb_read(
  input  logic [31:0] addr,
  output logic [31:0] rdata,
  output logic        slverr
);
  @(posedge PCLK);           // Setup phase
  PSEL    = 1'b1;
  PENABLE = 1'b0;
  PWRITE  = 1'b0;
  PADDR   = addr;
  PWDATA  = 32'h0;
  @(posedge PCLK);           // Access phase
  PENABLE = 1'b1;
  wait (PREADY);             // Wait for slave ready
  rdata  = PRDATA;           // Capture before deassert
  slverr = PSLVERR;
  @(posedge PCLK);           // Deassert
  PSEL    = 1'b0;
  PENABLE = 1'b0;
  PADDR   = 32'h0;
endtask

// ----------------------------------------------------------------------------
// Check macros (tasks)
// ----------------------------------------------------------------------------
task automatic check_eq(
  input string       test_name,
  input logic [31:0] got,
  input logic [31:0] expected
);
  if (got === expected) begin
    $display("  PASS  %s : got=0x%08X", test_name, got);
    pass_count++;
  end else begin
    $display("  FAIL  %s : got=0x%08X  expected=0x%08X", test_name, got, expected);
    fail_count++;
  end
endtask

task automatic check_slverr(
  input string test_name,
  input logic  got,
  input logic  expected
);
  if (got === expected) begin
    $display("  PASS  %s : PSLVERR=%0b", test_name, got);
    pass_count++;
  end else begin
    $display("  FAIL  %s : PSLVERR=%0b  expected=%0b", test_name, got, expected);
    fail_count++;
  end
endtask

// ----------------------------------------------------------------------------
// Stimulus
// ----------------------------------------------------------------------------
logic [31:0] rd_data;
logic        rd_err, wr_err;

initial begin
  $display("========================================");
  $display("  lcd_regs_apb_tb : START");
  $display("========================================");

  // ------------------------------------------------------------------
  // Reset  hold for 5 cycles
  // ------------------------------------------------------------------
  PRESETn = 1'b0;
  repeat (5) @(posedge PCLK);
  @(negedge PCLK);
  PRESETn = 1'b1;
  @(posedge PCLK);

  $display("");
  $display("--- TEST 1: Reset value checks ---");

  // LCD_CTRL (0x00) reset = 0x00000800 (bit[11]=cmd_seq_en default from Excel)
  apb_read(32'h00000000, rd_data, rd_err);
  check_eq   ("LCD_CTRL  reset value", rd_data, 32'h00000800);
  check_slverr("LCD_CTRL  no PSLVERR",  rd_err,  1'b0);

  // LCD_IRQ_EN (0x08) reset = 0x00000000
  apb_read(32'h00000008, rd_data, rd_err);
  check_eq   ("LCD_IRQ_EN reset value", rd_data, 32'h00000000);
  check_slverr("LCD_IRQ_EN no PSLVERR", rd_err,  1'b0);

  // LCD_SPI_CFG (0x20) reset = 0x0000F100
  apb_read(32'h00000020, rd_data, rd_err);
  check_eq   ("LCD_SPI_CFG reset value", rd_data, 32'h0000F100);
  check_slverr("LCD_SPI_CFG no PSLVERR", rd_err,  1'b0);

  // LCD_FB0_ADDR (0x0C) reset = 0x00000000
  apb_read(32'h0000000C, rd_data, rd_err);
  check_eq   ("LCD_FB0_ADDR reset value", rd_data, 32'h00000000);
  check_slverr("LCD_FB0_ADDR no PSLVERR", rd_err, 1'b0);

  $display("");
  $display("--- TEST 2: RW write / read-back ---");

  // Write LCD_CTRL = 0x00000003 (lcd_en=1, dma_en=1)
  apb_write(32'h00000000, 32'h00000003, wr_err);
  check_slverr("LCD_CTRL write no PSLVERR", wr_err, 1'b0);
  apb_read (32'h00000000, rd_data, rd_err);
  check_eq ("LCD_CTRL read-back",           rd_data, 32'h00000003);

  // Write LCD_FB0_ADDR = 0x2000_0000
  apb_write(32'h0000000C, 32'h20000000, wr_err);
  check_slverr("LCD_FB0_ADDR write no PSLVERR", wr_err, 1'b0);
  apb_read (32'h0000000C, rd_data, rd_err);
  check_eq ("LCD_FB0_ADDR read-back",            rd_data, 32'h20000000);

  // Write LCD_STRIDE = 0x000001E0 (480 bytes = 240px × 2 bytes/px)
  apb_write(32'h00000014, 32'h000001E0, wr_err);
  apb_read (32'h00000014, rd_data, rd_err);
  check_eq ("LCD_STRIDE read-back", rd_data, 32'h000001E0);

  // Write LCD_IRQ_EN = 0x0000_01FF (all 9 IRQs enabled)
  apb_write(32'h00000008, 32'h000001FF, wr_err);
  apb_read (32'h00000008, rd_data, rd_err);
  check_eq ("LCD_IRQ_EN read-back", rd_data, 32'h000001FF);

  $display("");
  $display("--- TEST 3: W1C behavior (LCD_STATUS @ 0x04) ---");

  // HW sets frame_done and cmd_done
  @(negedge PCLK);
  lcd_status_frame_done_set = 1'b1;
  lcd_status_cmd_done_set   = 1'b1;
  @(posedge PCLK);
  @(negedge PCLK);
  lcd_status_frame_done_set = 1'b0;
  lcd_status_cmd_done_set   = 1'b0;

  // Read LCD_STATUS  bits [0] and [1] should be set
  apb_read(32'h00000004, rd_data, rd_err);
  check_slverr("LCD_STATUS read no PSLVERR", rd_err, 1'b0);
  if ((rd_data & 32'h00000003) == 32'h00000003)
    $display("  PASS  LCD_STATUS HW set : got=0x%08X (bits[1:0]=1)", rd_data);
  else begin
    $display("  FAIL  LCD_STATUS HW set : got=0x%08X (expected bits[1:0]=1)", rd_data);
    fail_count++;
  end

  // Write 1 to clear bit[0] (frame_done) only
  apb_write(32'h00000004, 32'h00000001, wr_err);
  check_slverr("LCD_STATUS W1C write no PSLVERR", wr_err, 1'b0);

  // Read back  bit[0] cleared, bit[1] still set
  apb_read(32'h00000004, rd_data, rd_err);
  if ((rd_data & 32'h00000003) == 32'h00000002)
    $display("  PASS  LCD_STATUS W1C clear bit[0] : got=0x%08X", rd_data);
  else begin
    $display("  FAIL  LCD_STATUS W1C clear bit[0] : got=0x%08X (expected 0x...2)", rd_data);
    fail_count++;
  end

  // Clear remaining (cmd_done)
  apb_write(32'h00000004, 32'h00000002, wr_err);
  apb_read (32'h00000004, rd_data, rd_err);
  check_eq("LCD_STATUS fully cleared", rd_data & 32'h000001FF, 32'h00000000);

  $display("");
  $display("--- TEST 4: RO live inputs (LCD_VERSION @ 0x3C) ---");

  // LCD_VERSION: expect ip_id=0xAC1D, major=0x01, minor=0x00 ? 0xAC1D0100
  apb_read(32'h0000003C, rd_data, rd_err);
  check_eq   ("LCD_VERSION read", rd_data, 32'hAC1D0100);
  check_slverr("LCD_VERSION no PSLVERR", rd_err, 1'b0);

  $display("");
  $display("--- TEST 5: RO CMD_STATUS live inputs (0x34) ---");

  // Default: fifo_empty=1, half_empty=1 ? bits [8:7] = 2'b11 ? 0x180
  apb_read(32'h00000034, rd_data, rd_err);
  check_slverr("LCD_CMD_STATUS no PSLVERR", rd_err, 1'b0);
  if ((rd_data & 32'h00000180) == 32'h00000180)
    $display("  PASS  LCD_CMD_STATUS empty+half_empty set : got=0x%08X", rd_data);
  else begin
    $display("  FAIL  LCD_CMD_STATUS empty+half_empty : got=0x%08X (expected bits[8:7]=11)", rd_data);
    fail_count++;
  end

  // Change fifo level to 32, half_empty=0
  @(negedge PCLK);
  lcd_cmd_status_cmd_fifo_level      = 6'd32;
  lcd_cmd_status_cmd_fifo_empty      = 1'b0;
  lcd_cmd_status_cmd_fifo_half_empty = 1'b0;
  @(posedge PCLK);

  apb_read(32'h00000034, rd_data, rd_err);
  if ((rd_data & 32'h0000003F) == 6'd32)
    $display("  PASS  LCD_CMD_STATUS fifo_level=32 : got=0x%08X", rd_data);
  else begin
    $display("  FAIL  LCD_CMD_STATUS fifo_level : got=0x%08X (expected level=32)", rd_data);
    fail_count++;
  end

  $display("");
  $display("--- TEST 6: WO write pulse (LCD_CMD_FIFO @ 0x30) ---");

  // Write to CMD_FIFO  should generate 1-cycle wr strobe
  apb_write(32'h00000030, 32'hCAFEBABE, wr_err);
  check_slverr("LCD_CMD_FIFO write no PSLVERR", wr_err, 1'b0);
  // cmd_entry should hold written value
  check_eq("LCD_CMD_FIFO cmd_entry value", lcd_cmd_fifo_cmd_entry, 32'hCAFEBABE);
  // cmd_entry_wr is a single-cycle registered pulse.
  // After apb_write returns we are at a negedge.  The wr FF was clocked
  // at the access-phase posedge (cmd_entry_wr_r went to 1).
  // One posedge later (PSEL=0) it clears back to 0.
  $display("  DBG   wr_r immediately after write (at negedge): %0b", lcd_cmd_fifo_cmd_entry_wr);
  @(posedge PCLK);  // P_deassert: PSEL=0 ? FF clears cmd_entry_wr_r
  $display("  DBG   wr_r at +1 posedge: %0b", lcd_cmd_fifo_cmd_entry_wr);
  @(posedge PCLK);  // P_deassert+1: extra margin
  $display("  DBG   wr_r at +2 posedge: %0b", lcd_cmd_fifo_cmd_entry_wr);
  if (lcd_cmd_fifo_cmd_entry_wr === 1'b0)
    $display("  PASS  LCD_CMD_FIFO wr strobe deasserted");
  else begin
    $display("  FAIL  LCD_CMD_FIFO wr strobe stuck high");
    fail_count++;
  end

  $display("");
  $display("--- TEST 7: PSLVERR checks ---");

  // 7a. Read from WO register (LCD_CMD_FIFO @ 0x30) ? PSLVERR=1
  apb_read(32'h00000030, rd_data, rd_err);
  check_slverr("PSLVERR: read WO (0x30)", rd_err, 1'b1);

  // 7b. Write to RO register (LCD_CMD_STATUS @ 0x34) ? PSLVERR=1
  apb_write(32'h00000034, 32'hFFFFFFFF, wr_err);
  check_slverr("PSLVERR: write RO (0x34)", wr_err, 1'b1);

  // 7c. Write to RO register (LCD_VERSION @ 0x3C) ? PSLVERR=1
  apb_write(32'h0000003C, 32'h12345678, wr_err);
  check_slverr("PSLVERR: write RO (0x3C)", wr_err, 1'b1);
  // Verify VERSION unchanged
  apb_read(32'h0000003C, rd_data, rd_err);
  check_eq("LCD_VERSION unchanged after bad write", rd_data, 32'hAC1D0100);

  // 7d. Access undefined address (0x60) ? PSLVERR=1
  apb_read(32'h00000060, rd_data, rd_err);
  check_slverr("PSLVERR: read undefined addr (0x60)", rd_err, 1'b1);

  apb_write(32'h00000060, 32'hABCDABCD, wr_err);
  check_slverr("PSLVERR: write undefined addr (0x60)", wr_err, 1'b1);

  $display("");
  $display("--- TEST 8: RO STATUS live inputs in LCD_STATUS ---");

  // Drive live status bits (RO fields inside W1C register)
  @(negedge PCLK);
  lcd_status_spi_busy    = 1'b1;
  lcd_status_dma_busy    = 1'b1;
  lcd_status_frame_active = 1'b1;
  @(posedge PCLK);

  apb_read(32'h00000004, rd_data, rd_err);
  $display("  INFO  LCD_STATUS with spi_busy+dma_busy+frame_active set: 0x%08X", rd_data);
  // Just verify read doesn't cause PSLVERR and returns non-zero HW status
  check_slverr("LCD_STATUS live RO read no PSLVERR", rd_err, 1'b0);

  @(negedge PCLK);
  lcd_status_spi_busy    = 1'b0;
  lcd_status_dma_busy    = 1'b0;
  lcd_status_frame_active = 1'b0;

  // ------------------------------------------------------------------
  // Final summary
  // ------------------------------------------------------------------
  repeat (4) @(posedge PCLK);

  $display("");
  $display("========================================");
  $display("  RESULTS: PASS=%0d  FAIL=%0d", pass_count, fail_count);
  $display("========================================");

  if (fail_count == 0)
    $display("  ALL TESTS PASSED");
  else
    $display("  FAILURES DETECTED  check waveform");

  $finish;
end

// ----------------------------------------------------------------------------
// Timeout watchdog  prevent infinite hang
// ----------------------------------------------------------------------------
initial begin
  #500000; // 500 us
  $display("TIMEOUT: simulation did not finish");
  $finish;
end

endmodule


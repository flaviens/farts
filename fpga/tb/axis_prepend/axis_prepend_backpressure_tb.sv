`timescale 1ns / 1ps

module axis_prepend_backpressure_tb;
  localparam [63:0] PREPEND_VALUE = 64'hfedcba9876543210;
  localparam [63:0] PAYLOAD_VALUE = 64'h0123456789abcdef;

  reg clk = 1'b0;
  reg rst = 1'b1;
  reg [63:0] s_axis_tdata = PAYLOAD_VALUE;
  reg s_axis_tvalid = 1'b0;
  reg s_axis_tlast = 1'b1;
  wire s_axis_tready;
  reg s_axis_tuser = 1'b1;
  reg [7:0] s_axis_tkeep = 8'hff;

  wire [63:0] m_axis_tdata;
  wire m_axis_tvalid;
  reg m_axis_tready = 1'b1;
  wire m_axis_tlast;
  wire m_axis_tuser;
  wire [7:0] m_axis_tkeep;

  reg start_packet = 1'b0;
  integer output_count = 0;

  always #4 clk = ~clk;

  axis_prepend #(
    .DATA_WIDTH(64),
    .KEEP_WIDTH(8),
    .PREPEND_VALUE_WIDTH(64),
    .USER_WIDTH(1),
    .DELAY(0),
    .LITTLE_ENDIAN(1)
  ) dut (
    .clk(clk),
    .rst(rst),
    .s_axis_tdata(s_axis_tdata),
    .s_axis_tvalid(s_axis_tvalid),
    .s_axis_tlast(s_axis_tlast),
    .s_axis_tready(s_axis_tready),
    .s_axis_tuser(s_axis_tuser),
    .s_axis_tkeep(s_axis_tkeep),
    .m_axis_tdata(m_axis_tdata),
    .m_axis_tvalid(m_axis_tvalid),
    .m_axis_tready(m_axis_tready),
    .m_axis_tlast(m_axis_tlast),
    .m_axis_tuser(m_axis_tuser),
    .m_axis_tkeep(m_axis_tkeep),
    .prepend_value(PREPEND_VALUE),
    .start_packet(start_packet)
  );

  always @(posedge clk) begin
    if (!rst && m_axis_tvalid && m_axis_tready) begin
      case (output_count)
        0: begin
          if (m_axis_tdata !== PREPEND_VALUE || m_axis_tlast !== 1'b0)
            $fatal(1, "first output beat is not the prepended value");
        end
        1: begin
          if (m_axis_tdata !== PAYLOAD_VALUE || m_axis_tlast !== 1'b1)
            $fatal(1, "payload beat was dropped after header insertion");
          if (m_axis_tkeep !== 8'hff || m_axis_tuser !== 1'b1)
            $fatal(1, "payload sideband values changed");
        end
        default: $fatal(1, "unexpected extra output beat");
      endcase
      output_count <= output_count + 1;
    end
  end

  initial begin
    $dumpfile("axis_prepend_backpressure.vcd");
    $dumpvars(0, axis_prepend_backpressure_tb);

    repeat (2) @(posedge clk);
    @(negedge clk);
    rst = 1'b0;

    // Present the first payload beat in the same cycle as the prepend trigger.
    // The source must be backpressured until the header occupies the pipeline.
    @(negedge clk);
    start_packet = 1'b1;
    s_axis_tvalid = 1'b1;
    #1;
    if (s_axis_tready !== 1'b0)
      $fatal(1, "payload was accepted while the header was inserted");

    @(negedge clk);
    start_packet = 1'b0;
    #1;
    if (s_axis_tready !== 1'b1)
      $fatal(1, "payload remained backpressured after header insertion");

    @(posedge clk);
    @(negedge clk);
    s_axis_tvalid = 1'b0;

    repeat (4) @(posedge clk);
    if (output_count !== 2)
      $fatal(1, "expected a header beat followed by one payload beat");

    $display("PASS: payload is preserved during header insertion");
    $finish;
  end
endmodule

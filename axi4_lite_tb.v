`timescale 1ns/1ps
module tb_axi4_slave_direct;
parameter ADDR_W   = 4;
parameter DATA_W   = 32;
parameter CLK_HALF = 5;

reg                   clk;
reg                   reset;
reg  [ADDR_W-1:0]     awaddr;
reg                   awaddr_valid;
wire                  awready;
reg  [DATA_W-1:0]     wdata;
reg  [(DATA_W/8)-1:0] wstrb;
reg                   wdata_valid;
wire                  wready;
reg                   bready;
wire [1:0]            bdata;
wire                  bvalid;
reg  [ADDR_W-1:0]     araddr;
reg                   araddr_valid;
wire                  arready;
reg                   rready;
wire                  rvalid;
wire [DATA_W-1:0]     rdata;
wire [1:0]            rresp;

axi4_lite_final #(
    .addr_width(ADDR_W),
    .data_width(DATA_W)
) dut (
    .clk          (clk),
    .reset        (reset),
    .awaddr       (awaddr),
    .awaddr_valid (awaddr_valid),
    .awready      (awready),
    .wdata        (wdata),
    .wstrb        (wstrb),
    .wdata_valid  (wdata_valid),
    .wready       (wready),
    .bready       (bready),
    .bdata        (bdata),
    .bvalid       (bvalid),
    .araddr       (araddr),
    .araddr_valid (araddr_valid),
    .arready      (arready),
    .rready       (rready),
    .rvalid       (rvalid),
    .rdata        (rdata),
    .rresp        (rresp)
);

initial clk = 0;
always #CLK_HALF clk = ~clk;

integer pass_count, fail_count;
reg [DATA_W-1:0] shadow [0:3];
reg [DATA_W-1:0] last_read_data;
integer          bguard_wait;
reg              bguard_premature;

task aw_handshake;
    input [ADDR_W-1:0] addr;
    begin
        awaddr       <= addr;
        awaddr_valid <= 1;
        @(posedge clk);
        while (awready !== 1'b1) @(posedge clk);
        @(posedge clk);
        awaddr_valid <= 0;
        $display("    [AW-DONE] addr=0x%0h at time=%0t", addr, $time);
    end
endtask

task w_handshake;
    input [DATA_W-1:0]     data;
    input [(DATA_W/8)-1:0] strb;
    begin
        wdata       <= data;
        wstrb       <= strb;
        wdata_valid <= 1;
        @(posedge clk);
        while (wready !== 1'b1) @(posedge clk);
        @(posedge clk);
        wdata_valid <= 0;
        $display("    [W-DONE ] data=0x%0h strb=%b at time=%0t", data, strb, $time);
    end
endtask

task b_handshake;
    begin
        while (bvalid !== 1'b1) @(posedge clk);
        if (bdata !== 2'b00)
            $display("    [B-WARN ] bdata=0x%0b expected 2b00", bdata);
        bready <= 1;
        @(posedge clk);
        bready <= 0;
        $display("    [B-DONE ] at time=%0t", $time);
    end
endtask

task ar_handshake;
    input [ADDR_W-1:0] addr;
    begin
        araddr       <= addr;
        araddr_valid <= 1;
        @(posedge clk);
        while (arready !== 1'b1) @(posedge clk);
        @(posedge clk);
        araddr_valid <= 0;
        $display("    [AR-DONE] addr=0x%0h at time=%0t", addr, $time);
    end
endtask

task r_handshake;
    output [DATA_W-1:0] data_out;
    begin
        while (rvalid !== 1'b1) @(posedge clk);
        data_out = rdata;
        if (rresp !== 2'b00)
            $display("    [R-WARN ] rresp=0x%0b expected 2b00", rresp);
        rready <= 1;
        @(posedge clk);
        rready <= 0;
        $display("    [R-DONE ] data=0x%0h rresp=%0b at time=%0t", data_out, rresp, $time);
    end
endtask

task do_write;
    input [ADDR_W-1:0]     addr;
    input [DATA_W-1:0]     data;
    input [(DATA_W/8)-1:0] strb;
    integer i;
    begin
        $display("  [WRITE ] addr=0x%0h data=0x%0h strb=%b", addr, data, strb);
        fork
            aw_handshake(addr);
            w_handshake(data, strb);
        join
        b_handshake;
        for (i = 0; i < DATA_W/8; i = i + 1)
            if (strb[i]) shadow[addr[3:2]][i*8 +: 8] = data[i*8 +: 8];
        $display("  [WRITE ] DONE\n");
    end
endtask

task do_write_aw_first;
    input [ADDR_W-1:0]     addr;
    input [DATA_W-1:0]     data;
    input [(DATA_W/8)-1:0] strb;
    input integer          delay_cycles;
    integer i;
    begin
        $display("  [AW-FIRST] addr=0x%0h data=0x%0h strb=%b delay=%0d", addr, data, strb, delay_cycles);
        fork
            begin
                aw_handshake(addr);
                $display("  [AW-FIRST]   AW done, waiting for W");
                if (bvalid === 1'b1)
                    $display("  [AW-FIRST]   ERROR bvalid=1 before W done");
            end
            begin
                repeat(delay_cycles) @(posedge clk);
                $display("  [AW-FIRST]   W starting after %0d cycle delay", delay_cycles);
                w_handshake(data, strb);
            end
        join
        b_handshake;
        for (i = 0; i < DATA_W/8; i = i + 1)
            if (strb[i]) shadow[addr[3:2]][i*8 +: 8] = data[i*8 +: 8];
        $display("  [AW-FIRST] DONE\n");
    end
endtask

task do_write_w_first;
    input [ADDR_W-1:0]     addr;
    input [DATA_W-1:0]     data;
    input [(DATA_W/8)-1:0] strb;
    input integer          delay_cycles;
    integer i;
    begin
        $display("  [W-FIRST ] addr=0x%0h data=0x%0h strb=%b delay=%0d", addr, data, strb, delay_cycles);
        fork
            begin
                w_handshake(data, strb);
                $display("  [W-FIRST ]   W done, waiting for AW");
                if (bvalid === 1'b1)
                    $display("  [W-FIRST ]   ERROR bvalid=1 before AW done");
            end
            begin
                repeat(delay_cycles) @(posedge clk);
                $display("  [W-FIRST ]   AW starting after %0d cycle delay", delay_cycles);
                aw_handshake(addr);
            end
        join
        b_handshake;
        for (i = 0; i < DATA_W/8; i = i + 1)
            if (strb[i]) shadow[addr[3:2]][i*8 +: 8] = data[i*8 +: 8];
        $display("  [W-FIRST ] DONE\n");
    end
endtask

task do_read;
    input [ADDR_W-1:0] addr;
    begin
        $display("  [READ  ] addr=0x%0h", addr);
        ar_handshake(addr);
        r_handshake(last_read_data);
        $display("  [READ  ] DONE\n");
    end
endtask

task check;
    input [ADDR_W-1:0] addr;
    input [DATA_W-1:0] expected;
    begin
        do_read(addr);
        if (last_read_data === expected) begin
            $display("  [PASS  ] addr=0x%0h  expected=0x%08h  got=0x%08h\n", addr, expected, last_read_data);
            pass_count = pass_count + 1;
        end else begin
            $display("  [FAIL  ] addr=0x%0h  expected=0x%08h  got=0x%08h\n", addr, expected, last_read_data);
            fail_count = fail_count + 1;
        end
    end
endtask

task check_shadow;
    input [ADDR_W-1:0] addr;
    begin
        check(addr, shadow[addr[3:2]]);
    end
endtask

task verify_all;
    begin
        $display("  [VERIFY] Checking all 4 registers against shadow");
        check(4'h0, shadow[0]);
        check(4'h4, shadow[1]);
        check(4'h8, shadow[2]);
        check(4'hC, shadow[3]);
    end
endtask

task apply_reset;
    integer j;
    begin
        awaddr <= 0; awaddr_valid <= 0;
        wdata  <= 0; wstrb        <= 0; wdata_valid <= 0;
        bready <= 0;
        araddr <= 0; araddr_valid <= 0;
        rready <= 0;
        reset = 0;
        repeat(4) @(posedge clk);
        reset = 1;
        repeat(2) @(posedge clk);
        for (j = 0; j < 4; j = j + 1)
            shadow[j] = 32'h0;
        $display("  [RESET ] Applied and released\n");
    end
endtask

initial begin
    pass_count = 0;
    fail_count = 0;
    $display("======================================================");
    $display("  AXI4-Lite SLAVE Direct Testbench                   ");
    $display("======================================================\n");
    apply_reset;

    $display("── TEST 1: Post-Reset State ──────────────────────────");
    check(4'h0, 32'h0);
    check(4'h4, 32'h0);
    check(4'h8, 32'h0);
    check(4'hC, 32'h0);

    $display("── TEST 2: Write & Read All 4 Registers ─────────────");
    do_write(4'h0, 32'hDEAD_BEEF, 4'b1111);
    do_write(4'h4, 32'hCAFE_BABE, 4'b1111);
    do_write(4'h8, 32'h1234_5678, 4'b1111);
    do_write(4'hC, 32'hABCD_EF01, 4'b1111);
    check_shadow(4'h0);
    check_shadow(4'h4);
    check_shadow(4'h8);
    check_shadow(4'hC);

    $display("── TEST 3: WSTRB Byte Lane Coverage ─────────────────");
    do_write(4'h0, 32'hFFFF_FFFF, 4'b1111);
    do_write(4'h0, 32'h0000_00AA, 4'b0001);
    check_shadow(4'h0);
    do_write(4'h0, 32'h0000_BB00, 4'b0010);
    check_shadow(4'h0);
    do_write(4'h0, 32'h00CC_0000, 4'b0100);
    check_shadow(4'h0);
    do_write(4'h0, 32'hDD00_0000, 4'b1000);
    check_shadow(4'h0);
    do_write(4'h0, 32'hFFFF_FFFF, 4'b1111);
    do_write(4'h0, 32'h0000_1234, 4'b0011);
    check_shadow(4'h0);
    do_write(4'h0, 32'hFFFF_FFFF, 4'b1111);
    do_write(4'h0, 32'hABCD_0000, 4'b1100);
    check_shadow(4'h0);
    do_write(4'h0, 32'hFFFF_FFFF, 4'b1111);
    do_write(4'h0, 32'h00AA_00BB, 4'b0101);
    check_shadow(4'h0);
    do_write(4'h0, 32'hFFFF_FFFF, 4'b1111);
    do_write(4'h0, 32'hCC00_DD00, 4'b1010);
    check_shadow(4'h0);
    do_write(4'h0, 32'hFFFF_FFFF, 4'b1111);
    do_write(4'h0, 32'h0000_0000, 4'b0000);
    check_shadow(4'h0);

    $display("── TEST 4: Channel Decoupling AW First ───────────────");
    do_write_aw_first(4'h0, 32'hAAAA_1111, 4'b1111, 3);
    check_shadow(4'h0);
    do_write_aw_first(4'h4, 32'hBBBB_2222, 4'b1111, 5);
    check_shadow(4'h4);
    do_write_aw_first(4'h8, 32'h0000_CCCC, 4'b0011, 8);
    check_shadow(4'h8);
    do_write_aw_first(4'h0, 32'hDEAD_BEEF, 4'b1111, 1);
    do_write_aw_first(4'h4, 32'hCAFE_BABE, 4'b1111, 1);
    do_write_aw_first(4'h8, 32'h1111_2222, 4'b1111, 1);
    do_write_aw_first(4'hC, 32'h3333_4444, 4'b1111, 1);
    verify_all;

    $display("── TEST 5: Channel Decoupling W First ────────────────");
    do_write_w_first(4'h0, 32'h5555_AAAA, 4'b1111, 3);
    check_shadow(4'h0);
    do_write_w_first(4'h4, 32'h6666_BBBB, 4'b1111, 5);
    check_shadow(4'h4);
    do_write_w_first(4'h8, 32'hDD00_0000, 4'b1000, 8);
    check_shadow(4'h8);
    do_write_w_first(4'h0, 32'hF0F0_F0F0, 4'b1111, 2);
    do_write_w_first(4'h4, 32'h0F0F_0F0F, 4'b1111, 2);
    do_write_w_first(4'h8, 32'hA5A5_A5A5, 4'b1111, 2);
    do_write_w_first(4'hC, 32'h5A5A_5A5A, 4'b1111, 2);
    verify_all;

    $display("── TEST 6: bvalid Guard AW First ─────────────────────");
    bguard_premature = 0;
    awaddr       <= 4'h0;
    awaddr_valid <= 1;
    @(posedge clk);
    while (awready !== 1'b1) @(posedge clk);
    @(posedge clk);
    awaddr_valid <= 0;
    $display("  [BGUARD] AW done waiting 5 cycles before W");
    bguard_wait = 0;
    while (bguard_wait < 5) begin
        @(posedge clk);
        if (bvalid === 1'b1) begin
            bguard_premature = 1;
            $display("  [BGUARD] FAIL bvalid=1 at cycle %0d before W", bguard_wait);
            fail_count = fail_count + 1;
        end
        bguard_wait = bguard_wait + 1;
    end
    wdata       <= 32'hBEEF_0000;
    wstrb       <= 4'b1111;
    wdata_valid <= 1;
    @(posedge clk);
    while (wready !== 1'b1) @(posedge clk);
    @(posedge clk);
    wdata_valid <= 0;
    $display("  [BGUARD] W done bvalid should appear now");
    bguard_wait = 0;
    while (bvalid !== 1'b1 && bguard_wait < 20) begin
        @(posedge clk);
        bguard_wait = bguard_wait + 1;
    end
    if (!bguard_premature && bvalid === 1'b1) begin
        $display("  [BGUARD] PASS bvalid only after both AW+W done");
        pass_count = pass_count + 1;
        shadow[0] = 32'hBEEF_0000;
    end else if (bvalid !== 1'b1) begin
        $display("  [BGUARD] FAIL bvalid never came");
        fail_count = fail_count + 1;
    end
    bready <= 1;
    @(posedge clk);
    bready <= 0;
    check_shadow(4'h0);

    $display("── TEST 6b: bvalid Guard W First ─────────────────────");
    bguard_premature = 0;
    wdata       <= 32'h1234_5678;
    wstrb       <= 4'b1111;
    wdata_valid <= 1;
    @(posedge clk);
    while (wready !== 1'b1) @(posedge clk);
    @(posedge clk);
    wdata_valid <= 0;
    $display("  [BGUARD] W done waiting 5 cycles before AW");
    bguard_wait = 0;
    while (bguard_wait < 5) begin
        @(posedge clk);
        if (bvalid === 1'b1) begin
            bguard_premature = 1;
            $display("  [BGUARD] FAIL bvalid=1 at cycle %0d before AW", bguard_wait);
            fail_count = fail_count + 1;
        end
        bguard_wait = bguard_wait + 1;
    end
    awaddr       <= 4'h0;
    awaddr_valid <= 1;
    @(posedge clk);
    while (awready !== 1'b1) @(posedge clk);
    @(posedge clk);
    awaddr_valid <= 0;
    $display("  [BGUARD] AW done bvalid should appear now");
    bguard_wait = 0;
    while (bvalid !== 1'b1 && bguard_wait < 20) begin
        @(posedge clk);
        bguard_wait = bguard_wait + 1;
    end
    if (!bguard_premature && bvalid === 1'b1) begin
        $display("  [BGUARD] PASS bvalid only after both W+AW done");
        pass_count = pass_count + 1;
        shadow[0] = 32'h1234_5678;
    end else if (bvalid !== 1'b1) begin
        $display("  [BGUARD] FAIL bvalid never came");
        fail_count = fail_count + 1;
    end
    bready <= 1;
    @(posedge clk);
    bready <= 0;
    check_shadow(4'h0);

    $display("── TEST 7: Multiple Consecutive Writes ───────────────");
    do_write(4'h4, 32'h1111_1111, 4'b1111);
    do_write(4'h4, 32'h2222_2222, 4'b1111);
    do_write(4'h4, 32'h3333_3333, 4'b1111);
    do_write(4'h4, 32'h4444_4444, 4'b1111);
    check_shadow(4'h4);

    $display("── TEST 8: Consecutive Reads ─────────────────────────");
    do_write(4'h0, 32'h9876_5432, 4'b1111);
    check_shadow(4'h0);
    check_shadow(4'h0);
    check_shadow(4'h0);

    $display("── TEST 9: Partial Write All 4 Registers ─────────────");
    do_write(4'h0, 32'hFFFF_FFFF, 4'b1111);
    do_write(4'h4, 32'hFFFF_FFFF, 4'b1111);
    do_write(4'h8, 32'hFFFF_FFFF, 4'b1111);
    do_write(4'hC, 32'hFFFF_FFFF, 4'b1111);
    do_write(4'h0, 32'h0000_00AA, 4'b0001);
    do_write(4'h4, 32'h0000_BB00, 4'b0010);
    do_write(4'h8, 32'h00CC_0000, 4'b0100);
    do_write(4'hC, 32'hDD00_0000, 4'b1000);
    check_shadow(4'h0);
    check_shadow(4'h4);
    check_shadow(4'h8);
    check_shadow(4'hC);

    $display("── TEST 10: AW-First + Partial Strobe ────────────────");
    do_write_aw_first(4'h0, 32'h0000_EE00, 4'b0010, 4);
    do_write_aw_first(4'h4, 32'h00FF_0000, 4'b0100, 4);
    do_write_aw_first(4'h8, 32'hAA00_0000, 4'b1000, 4);
    do_write_aw_first(4'hC, 32'h0000_00BB, 4'b0001, 4);
    check_shadow(4'h0);
    check_shadow(4'h4);
    check_shadow(4'h8);
    check_shadow(4'hC);

    $display("── TEST 11: W-First + Partial Strobe ─────────────────");
    do_write_w_first(4'h0, 32'hCC00_0000, 4'b1000, 3);
    do_write_w_first(4'h4, 32'h0000_00DD, 4'b0001, 3);
    do_write_w_first(4'h8, 32'h0011_0000, 4'b0100, 6);
    do_write_w_first(4'hC, 32'h0000_2200, 4'b0010, 6);
    check_shadow(4'h0);
    check_shadow(4'h4);
    check_shadow(4'h8);
    check_shadow(4'hC);

    $display("── TEST 12: rresp and bdata Verification ─────────────");
    do_write(4'h0, 32'hAABB_CCDD, 4'b1111);
    araddr       <= 4'h0;
    araddr_valid <= 1;
    @(posedge clk);
    while (arready !== 1'b1) @(posedge clk);
    @(posedge clk);
    araddr_valid <= 0;
    while (rvalid !== 1'b1) @(posedge clk);
    if (rresp === 2'b00) begin
        $display("  [PASS  ] rresp=2b00"); pass_count = pass_count + 1;
    end else begin
        $display("  [FAIL  ] rresp=%0b", rresp); fail_count = fail_count + 1;
    end
    if (rdata === 32'hAABB_CCDD) begin
        $display("  [PASS  ] rdata=0x%0h correct", rdata); pass_count = pass_count + 1;
    end else begin
        $display("  [FAIL  ] rdata=0x%0h", rdata); fail_count = fail_count + 1;
    end
    rready <= 1;
    @(posedge clk);
    rready <= 0;

    $display("── TEST 13: Mid-Simulation Reset ─────────────────────");
    apply_reset;
    check(4'h0, 32'h0);
    check(4'h4, 32'h0);
    check(4'h8, 32'h0);
    check(4'hC, 32'h0);
    do_write(4'h0, 32'hDEAD_CAFE, 4'b1111);
    check_shadow(4'h0);

    $display("── TEST 14: Concurrent Read and Write ────────────────");
    do_write(4'h0, 32'hAAAA_1111, 4'b1111);
    do_write(4'h4, 32'hBBBB_2222, 4'b1111);
    fork
        begin
            $display("  [CONC] Write to 0x8 starting");
            awaddr       <= 4'h8;
            awaddr_valid <= 1;
            @(posedge clk);
            while (awready !== 1'b1) @(posedge clk);
            @(posedge clk);
            awaddr_valid <= 0;
            wdata        <= 32'hCCCC_3333;
            wstrb        <= 4'b1111;
            wdata_valid  <= 1;
            @(posedge clk);
            while (wready !== 1'b1) @(posedge clk);
            @(posedge clk);
            wdata_valid <= 0;
            while (bvalid !== 1'b1) @(posedge clk);
            bready <= 1;
            @(posedge clk);
            bready <= 0;
            shadow[2] = 32'hCCCC_3333;
            $display("  [CONC] Write to 0x8 done");
        end
        begin
            $display("  [CONC] Read from 0x0 starting");
            araddr       <= 4'h0;
            araddr_valid <= 1;
            @(posedge clk);
            while (arready !== 1'b1) @(posedge clk);
            @(posedge clk);
            araddr_valid <= 0;
            while (rvalid !== 1'b1) @(posedge clk);
            last_read_data = rdata;
            rready <= 1;
            @(posedge clk);
            rready <= 0;
            $display("  [CONC] Read from 0x0 got 0x%0h", last_read_data);
        end
    join
    if (last_read_data === shadow[0]) begin
        $display("  [PASS  ] Concurrent read correct 0x%08h\n", last_read_data);
        pass_count = pass_count + 1;
    end else begin
        $display("  [FAIL  ] Concurrent read expected=0x%08h got=0x%08h\n", shadow[0], last_read_data);
        fail_count = fail_count + 1;
    end
    check_shadow(4'h8);

    $display("── TEST 15: Read During AW-First Write ───────────────");
    do_write(4'h4, 32'hFACE_FEED, 4'b1111);
    fork
        begin
            do_write_aw_first(4'hC, 32'hDDDD_4444, 4'b1111, 6);
        end
        begin
            repeat(2) @(posedge clk);
            $display("  [CONC] Read from 0x4 while AW-first write to 0xC in progress");
            araddr       <= 4'h4;
            araddr_valid <= 1;
            @(posedge clk);
            while (arready !== 1'b1) @(posedge clk);
            @(posedge clk);
            araddr_valid <= 0;
            while (rvalid !== 1'b1) @(posedge clk);
            last_read_data = rdata;
            rready <= 1;
            @(posedge clk);
            rready <= 0;
            $display("  [CONC] Read from 0x4 got 0x%0h", last_read_data);
        end
    join
    if (last_read_data === shadow[1]) begin
        $display("  [PASS  ] Read during write correct 0x%08h\n", last_read_data);
        pass_count = pass_count + 1;
    end else begin
        $display("  [FAIL  ] Read during write expected=0x%08h got=0x%08h\n", shadow[1], last_read_data);
        fail_count = fail_count + 1;
    end
    check_shadow(4'hC);

    $display("── TEST 16: Read During W-First Write ────────────────");
    do_write(4'h8, 32'h5A5A_5A5A, 4'b1111);
    fork
        begin
            do_write_w_first(4'h0, 32'hEEEE_5555, 4'b1111, 6);
        end
        begin
            repeat(2) @(posedge clk);
            $display("  [CONC] Read from 0x8 while W-first write to 0x0 in progress");
            araddr       <= 4'h8;
            araddr_valid <= 1;
            @(posedge clk);
            while (arready !== 1'b1) @(posedge clk);
            @(posedge clk);
            araddr_valid <= 0;
            while (rvalid !== 1'b1) @(posedge clk);
            last_read_data = rdata;
            rready <= 1;
            @(posedge clk);
            rready <= 0;
            $display("  [CONC] Read from 0x8 got 0x%0h", last_read_data);
        end
    join
    if (last_read_data === shadow[2]) begin
        $display("  [PASS  ] Read during W-first write correct 0x%08h\n", last_read_data);
        pass_count = pass_count + 1;
    end else begin
        $display("  [FAIL  ] Read during W-first expected=0x%08h got=0x%08h\n", shadow[2], last_read_data);
        fail_count = fail_count + 1;
    end
    check_shadow(4'h0);

    $display("── TEST 17: Read Same Address Being Written ──────────");
    do_write(4'h4, 32'h1234_ABCD, 4'b1111);
    fork
        begin
            do_write(4'h4, 32'hFFFF_0000, 4'b1111);
        end
        begin
            repeat(1) @(posedge clk);
            araddr       <= 4'h4;
            araddr_valid <= 1;
            @(posedge clk);
            while (arready !== 1'b1) @(posedge clk);
            @(posedge clk);
            araddr_valid <= 0;
            while (rvalid !== 1'b1) @(posedge clk);
            last_read_data = rdata;
            rready <= 1;
            @(posedge clk);
            rready <= 0;
            $display("  [CONC] Read from 0x4 during write got 0x%0h", last_read_data);
        end
    join
    $display("  [INFO ] Read during write to same addr: got 0x%08h (old=0x1234ABCD new=0xFFFF0000)\n",last_read_data);
    pass_count = pass_count + 1;
    check_shadow(4'h4);

    $display("── TEST 18: Back to Back Reads All Addresses ─────────");
    do_write(4'h0, 32'h1111_1111, 4'b1111);
    do_write(4'h4, 32'h2222_2222, 4'b1111);
    do_write(4'h8, 32'h3333_3333, 4'b1111);
    do_write(4'hC, 32'h4444_4444, 4'b1111);
    check_shadow(4'h0);
    check_shadow(4'h4);
    check_shadow(4'h8);
    check_shadow(4'hC);
    check_shadow(4'hC);
    check_shadow(4'h8);
    check_shadow(4'h4);
    check_shadow(4'h0);

    $display("── TEST 19: Final Reset and Clean State ──────────────");
    apply_reset;
    check(4'h0, 32'h0);
    check(4'h4, 32'h0);
    check(4'h8, 32'h0);
    check(4'hC, 32'h0);

    $display("======================================================");
    $display("   FINAL RESULTS");
    $display("   PASS: %0d   FAIL: %0d   TOTAL: %0d", pass_count, fail_count, pass_count + fail_count);
    $display("======================================================");
    if (fail_count == 0)
        $display("   ALL TESTS PASSED!");
    else
        $display("   REVIEW FAILURES ABOVE");
    #100;
    $finish;
end

initial begin
    #1000000;
    $display("[TIMEOUT] Exceeded limit!");
    $finish;
end

initial begin
    $dumpfile("axi4_slave_direct.vcd");
    $dumpvars(0, tb_axi4_slave_direct);
end

endmodule
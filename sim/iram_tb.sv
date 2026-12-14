`timescale 1ns/1ps
// Exercise the direct window through real SM8521 instructions and the same
// save-state interface the Pocket uses. No access to the backing arrays.
module iram_tb;
    reg clk = 0, reset = 1, warm = 0, run = 0;
    reg [1:0] phase = 0;
    always #1 clk = ~clk;
    always @(posedge clk) phase <= phase + 1'b1;
    reg active = 0, wr = 0;
    reg [24:0] addr = 0;
    reg [7:0] data = 0;
    wire [7:0] q;
    wire [20:0] cart_addr;
    localparam integer IRAM = 288;

    // The reset MMU maps PC 2000h to ROM offset zero.
    localparam [7:0] ROM [0:57] = '{
        8'h4b,8'h8f,8'h12,8'hf8,   // MOVW 8f,#12f8 (odd address)
        8'h61,8'h81,8'h8f,         // ADDW 8f,81 reads four distinct bytes
        8'h4a,8'h8f,8'h84,         // preserve the sum before adding an immediate
        8'h69,8'h8f,8'h00,8'hc1,
        8'h5e,8'h91,8'hf0,8'h82,   // MOVM 91,#f0,82
        8'hc0,8'h8f,8'h28,8'h48,   // R0=8f, R1=@R0+
        8'hb9,8'h92,8'hb8,8'h93,
        8'h4b,8'h96,8'h12,8'h34,   // 1234h / 0dh = 0166h remainder 6
        8'h5c,8'h94,8'h96,
        8'h4b,8'h98,8'h01,8'h03,   // DIV aliases destination and source
        8'h5c,8'h98,8'h98,         // remainder overwrites quotient.high
        8'h78,8'h00,8'h9c,         // RR0=009c
        8'hc2,8'hd6,8'h39,8'h10,   // @RR0=R2 through the memory bus
        8'h38,8'h18,8'hbb,8'h9d,   // R3=@RR0, 9d=R3
        8'h4b,8'hff,8'hbe,8'hef,   // low byte wraps to R0
        8'hb8,8'h9e,8'hf1          // 9e=R0, HALT
    };
    GameCom #(.DMA_ROM_WAIT(1'b1), .ENABLE_CHEATS(1'b0)) machine(
        .clk_sys(clk), .clk_vid(clk), .phi0(run && phase == 0), .phi1(run && phase == 2),
        .reset(reset), .video_reset_i(reset), .stop_disable_i(1'b0), .warm_boot_i(warm),
        .cart_addr_o(cart_addr), .cart_din_i(ROM[cart_addr[5:0]]), .rom_read_ready_i(1'b1),
        .uart_rxd_i(1'b1), .uart_cts_i(1'b1), .uart_dsr_i(1'b1),
        .buttons_i(12'b0), .touch_active_i(1'b0), .touch_x_i(4'b0), .touch_y_i(4'b0),
        .video_60hz_i(1'b1), .palette_four_color_i(1'b1), .cursor_enable_i(1'b0),
        .cursor_x_i(4'b0), .cursor_y_i(4'b0), .save_din_i(8'hff), .rtc_i(65'b0),
        .savestate_pause_req_i(1'b0), .savestate_mem_active_i(active),
        .savestate_mem_type_i(3'd4), .savestate_mem_addr_i(addr),
        .savestate_mem_rd_i(active && !wr), .savestate_mem_wr_i(wr),
        .savestate_mem_wdata_i(data), .savestate_mem_rdata_o(q),
        .cheat_clear_i(1'b0), .cheat_code_i(129'b0));

    task put(input integer offset, input [7:0] value);
        addr = offset[24:0]; data = value; wr = 1;
        @(negedge clk); wr = 0;
    endtask

    reg [7:0] expected [128:255];
    task check_window;
        for (integer i = 128; i < 256; i++) begin
            addr = 25'(IRAM + i);
            @(negedge clk);
            if (q !== expected[i])
                $fatal(1, "IRAM[%02h] = %h, expected %h", i[7:0], q, expected[i]);
        end
    endtask

    task restart(input bit warm_boot);
        active = 0; warm = warm_boot; reset = 1;
        repeat (8) @(negedge clk);
        reset = 0;
        repeat (160) @(negedge clk);
        active = 1;
        if (!warm_boot) begin
            for (integer i = 128; i < 256; i++) expected[i] = 0;
            expected['hbc] = 1; // SYSFLAG power-on hint
        end
        check_window();
    endtask

    initial begin
        restart(0);
        for (integer i = 128; i < 256; i++) expected[i] = i[7:0] ^ 8'ha5;
        expected['h81] = 8'h03; expected['h82] = 8'h47;
        expected['h91] = 8'ha5; expected['h95] = 8'h0d;
        for (integer i = 128; i < 256; i++) put(IRAM + i, expected[i]);
        check_window();
        put(0, 0); put(1, 8'h20);
        put(106, 0); put(107, 0); put(108, 0); // skip reset warm-up
        put(103, 1); // ST_FETCH_SETUP
        active = 0; run = 1;
        wait (machine.u_cpu.halted_q);
        repeat (8) @(negedge clk);
        run = 0; active = 1;
        {expected['h84], expected['h85]} = 16'h163f;
        {expected['h8f], expected['h90]} = 16'h1700;
        expected['h91] = 8'he7; expected['h92] = 8'h17; expected['h93] = 8'h90;
        expected['h94] = 6;
        {expected['h96], expected['h97]} = 16'h0166;
        {expected['h98], expected['h99]} = 16'h0156;
        expected['h9c] = 8'hd6; expected['h9d] = 8'hd6;
        expected['hff] = 8'hbe; expected['h9e] = 8'hef;
        check_window();
        restart(1);
        restart(0);
        $display("PASS low IRAM reset, restore, word, masked, indirect, DIV and bus accesses");
        $finish;
    end
    initial begin #100000; $fatal(1, "Timeout at PC %h", machine.u_cpu.pc_q); end
endmodule

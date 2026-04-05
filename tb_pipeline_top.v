`timescale 1ns/1ps
`include "defines.v"

`define IMEM_IP blk_mem_gen_0
`define DMEM_IP blk_mem_gen_1

module tb_pipeline_top;

    parameter CLK_PERIOD = 10;
    parameter MAX_CYCLES = 200;

    reg clk;
    reg rst_n;

    integer cycle_cnt;
    integer commit_cnt;

    initial begin
        clk = 1'b0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    initial begin
        rst_n      = 1'b0;
        cycle_cnt  = 0;
        commit_cnt = 0;

        #(CLK_PERIOD * 10);
        rst_n = 1'b1;

        $display("============================================================");
        $display(" TB start: pipeline + cpu_core_top + IMEM + DMEM           ");
        $display("============================================================");
    end

    // ============================================================
    // cpu_core_top <-> IMEM AXI-Lite
    // ============================================================
    wire [31:0] ifu_m_axi_araddr;
    wire        ifu_m_axi_arvalid;
    wire        ifu_m_axi_arready;
    wire [31:0] ifu_m_axi_rdata;
    wire        ifu_m_axi_rvalid;
    wire [1:0]  ifu_m_axi_rresp;
    wire        ifu_m_axi_rready;

    // ============================================================
    // cpu_core_top <-> DMEM AXI-Lite
    // ============================================================
    wire [31:0] dmem_axi_awaddr;
    wire [2:0]  dmem_axi_awprot;
    wire        dmem_axi_awvalid;
    wire        dmem_axi_awready;

    wire [31:0] dmem_axi_wdata;
    wire [3:0]  dmem_axi_wstrb;
    wire        dmem_axi_wvalid;
    wire        dmem_axi_wready;

    wire [1:0]  dmem_axi_bresp;
    wire        dmem_axi_bvalid;
    wire        dmem_axi_bready;

    wire [31:0] dmem_axi_araddr;
    wire [2:0]  dmem_axi_arprot;
    wire        dmem_axi_arvalid;
    wire        dmem_axi_arready;

    wire [31:0] dmem_axi_rdata;
    wire [1:0]  dmem_axi_rresp;
    wire        dmem_axi_rvalid;
    wire        dmem_axi_rready;

    // ============================================================
    // Debug outputs from cpu_core_top
    // ============================================================
    wire        wb_commit_valid;
    wire [31:0] wb_commit_pc;
    wire [31:0] wb_commit_instr;
    wire        wb_commit_exception;

    wire        rf_we;
    wire [4:0]  rf_waddr;
    wire [31:0] rf_wdata;

    wire        lsu_stall_req;
    wire        lsu_busy;
    wire        ctrl_redirect;
    wire [31:0] ctrl_redirect_pc;

    // ============================================================
    // DUT: cpu_core_top
    // ============================================================
    cpu_core_top u_core (
        .clk                    (clk),
        .rst_n                  (rst_n),

        .ifu_m_axi_arready      (ifu_m_axi_arready),
        .ifu_m_axi_araddr       (ifu_m_axi_araddr),
        .ifu_m_axi_arvalid      (ifu_m_axi_arvalid),
        .ifu_m_axi_rdata        (ifu_m_axi_rdata),
        .ifu_m_axi_rvalid       (ifu_m_axi_rvalid),
        .ifu_m_axi_rresp        (ifu_m_axi_rresp),
        .ifu_m_axi_rready       (ifu_m_axi_rready),

        .dmem_axi_awaddr        (dmem_axi_awaddr),
        .dmem_axi_awprot        (dmem_axi_awprot),
        .dmem_axi_awvalid       (dmem_axi_awvalid),
        .dmem_axi_awready       (dmem_axi_awready),
        .dmem_axi_wdata         (dmem_axi_wdata),
        .dmem_axi_wstrb         (dmem_axi_wstrb),
        .dmem_axi_wvalid        (dmem_axi_wvalid),
        .dmem_axi_wready        (dmem_axi_wready),
        .dmem_axi_bresp         (dmem_axi_bresp),
        .dmem_axi_bvalid        (dmem_axi_bvalid),
        .dmem_axi_bready        (dmem_axi_bready),
        .dmem_axi_araddr        (dmem_axi_araddr),
        .dmem_axi_arprot        (dmem_axi_arprot),
        .dmem_axi_arvalid       (dmem_axi_arvalid),
        .dmem_axi_arready       (dmem_axi_arready),
        .dmem_axi_rdata         (dmem_axi_rdata),
        .dmem_axi_rresp         (dmem_axi_rresp),
        .dmem_axi_rvalid        (dmem_axi_rvalid),
        .dmem_axi_rready        (dmem_axi_rready),

        .wb_commit_valid_o      (wb_commit_valid),
        .wb_commit_pc_o         (wb_commit_pc),
        .wb_commit_instr_o      (wb_commit_instr),
        .wb_commit_exception_o  (wb_commit_exception),
        .rf_we_o                (rf_we),
        .rf_waddr_o             (rf_waddr),
        .rf_wdata_o             (rf_wdata),
        .lsu_stall_req_o        (lsu_stall_req),
        .lsu_busy_o             (lsu_busy),
        .redirect_o             (ctrl_redirect),
        .redirect_pc_o          (ctrl_redirect_pc)
    );

    // ============================================================
    // Instruction memory IP
    // ============================================================
    `IMEM_IP u_imem (
        .rsta_busy      (),
        .rstb_busy      (),

        .s_aclk         (clk),
        .s_aresetn      (rst_n),

        .s_axi_awaddr   (32'd0),
        .s_axi_awvalid  (1'b0),
        .s_axi_awready  (),

        .s_axi_wdata    (32'd0),
        .s_axi_wstrb    (4'b0000),
        .s_axi_wvalid   (1'b0),
        .s_axi_wready   (),

        .s_axi_bresp    (),
        .s_axi_bvalid   (),
        .s_axi_bready   (1'b0),

        .s_axi_araddr   (ifu_m_axi_araddr),
        .s_axi_arvalid  (ifu_m_axi_arvalid),
        .s_axi_arready  (ifu_m_axi_arready),

        .s_axi_rdata    (ifu_m_axi_rdata),
        .s_axi_rresp    (ifu_m_axi_rresp),
        .s_axi_rvalid   (ifu_m_axi_rvalid),
        .s_axi_rready   (ifu_m_axi_rready)
    );

    // ============================================================
    // Data memory IP
    // ============================================================
    `DMEM_IP u_dmem (
        .rsta_busy      (),
        .rstb_busy      (),

        .s_aclk         (clk),
        .s_aresetn      (rst_n),

        .s_axi_awaddr   (dmem_axi_awaddr),
        .s_axi_awvalid  (dmem_axi_awvalid),
        .s_axi_awready  (dmem_axi_awready),

        .s_axi_wdata    (dmem_axi_wdata),
        .s_axi_wstrb    (dmem_axi_wstrb),
        .s_axi_wvalid   (dmem_axi_wvalid),
        .s_axi_wready   (dmem_axi_wready),

        .s_axi_bresp    (dmem_axi_bresp),
        .s_axi_bvalid   (dmem_axi_bvalid),
        .s_axi_bready   (dmem_axi_bready),

        .s_axi_araddr   (dmem_axi_araddr),
        .s_axi_arvalid  (dmem_axi_arvalid),
        .s_axi_arready  (dmem_axi_arready),

        .s_axi_rdata    (dmem_axi_rdata),
        .s_axi_rresp    (dmem_axi_rresp),
        .s_axi_rvalid   (dmem_axi_rvalid),
        .s_axi_rready   (dmem_axi_rready)
    );

    // ============================================================
    // Debug task
    // ============================================================
    task dump_regfile_rv32e;
    begin
        $display("    RF[x00~x07] : x0=%08x x1=%08x x2=%08x x3=%08x x4=%08x x5=%08x x6=%08x x7=%08x",
                 u_core.regfile[0], u_core.regfile[1], u_core.regfile[2], u_core.regfile[3],
                 u_core.regfile[4], u_core.regfile[5], u_core.regfile[6], u_core.regfile[7]);
        $display("    RF[x08~x15] : x8=%08x x9=%08x x10=%08x x11=%08x x12=%08x x13=%08x x14=%08x x15=%08x",
                 u_core.regfile[8], u_core.regfile[9], u_core.regfile[10], u_core.regfile[11],
                 u_core.regfile[12], u_core.regfile[13], u_core.regfile[14], u_core.regfile[15]);
    end
    endtask

    // ============================================================
    // Per-cycle summary
    // ============================================================
    always @(negedge clk) begin
        if (rst_n) begin
            cycle_cnt = cycle_cnt + 1;

            $display("\n==================== CYCLE %0d  (time=%0t) ====================", cycle_cnt, $time);
            $display("CTRL : stall_if=%b stall_if_id=%b stall_id_ex=%b stall_ex_ls=%b | flush_if=%b flush_if_id=%b flush_id_ex=%b | redirect=%b target=%08x",
                     u_core.stall_if, u_core.stall_if_id, u_core.stall_id_ex, u_core.stall_ex_ls,
                     u_core.flush_if, u_core.flush_if_id, u_core.flush_id_ex,
                     ctrl_redirect, ctrl_redirect_pc);

            $display("IFU  : valid=%b pc=%08x instr=%08x | pc_next=%08x outstanding=%b drop_resp=%b | AR(v/r)=%b/%b addr=%08x | R(v/r)=%b/%b data=%08x resp=%0d",
                     u_core.if_valid, u_core.if_pc, u_core.if_instr,
                     u_core.u_ifu.pc_next_reg, u_core.u_ifu.outstanding_reg, u_core.u_ifu.drop_resp_reg,
                     ifu_m_axi_arvalid, ifu_m_axi_arready, ifu_m_axi_araddr,
                     ifu_m_axi_rvalid, ifu_m_axi_rready, ifu_m_axi_rdata, ifu_m_axi_rresp);

            $display("IFID : valid=%b pc=%08x instr=%08x",
                     u_core.id_valid, u_core.id_pc, u_core.id_instr);

            $display("IDU  : valid=%b pc=%08x instr=%08x | rs1=x%0d(%08x) rs2=x%0d(%08x) rd=x%0d imm=%08x | alu_op=%02x s1sel=%0d s2sel=%0d | br=%b jt=%b | mem_en=%b re=%b we=%b size=%0d | reg_we=%b wb_sel=%0d",
                     u_core.idu_inst_valid, u_core.idu_id_pc, u_core.idu_id_instr,
                     u_core.idu_rs1_addr, u_core.idu_rs1_data, u_core.idu_rs2_addr, u_core.idu_rs2_data, u_core.idu_rd_addr, u_core.idu_imm,
                     u_core.idu_alu_op, u_core.idu_alu_src1_sel, u_core.idu_alu_src2_sel,
                     u_core.idu_branch_en, u_core.idu_jump_en,
                     u_core.idu_mem_en, u_core.idu_mem_re, u_core.idu_mem_we, u_core.idu_mem_size,
                     u_core.idu_reg_we, u_core.idu_wb_sel);

            $display("IDEX : valid=%b pc=%08x instr=%08x | rs1=x%0d(%08x) rs2=x%0d(%08x) rd=x%0d imm=%08x | mem_en=%b re=%b we=%b | reg_we=%b wb_sel=%0d",
                     u_core.ex_valid, u_core.ex_pc, u_core.ex_instr,
                     u_core.ex_rs1_addr, u_core.ex_rs1_data, u_core.ex_rs2_addr, u_core.ex_rs2_data, u_core.ex_rd_addr, u_core.ex_imm,
                     u_core.ex_mem_en, u_core.ex_mem_re, u_core.ex_mem_we,
                     u_core.ex_reg_we, u_core.ex_wb_sel);

            $display("EXU  : valid=%b pc=%08x instr=%08x | alu_result=%08x store_data=%08x | branch_taken=%b redirect=%b target=%08x | ls_en=%b ls_re=%b ls_we=%b size=%0d | reg_we=%b wb_sel=%0d",
                     u_core.exu_valid, u_core.exu_pc, u_core.exu_instr,
                     u_core.exu_alu_result, u_core.exu_store_data,
                     u_core.ex_branch_taken, u_core.ex_pc_update_en, u_core.ex_pc_update,
                     u_core.exu_ls_en, u_core.exu_ls_re, u_core.exu_ls_we, u_core.exu_ls_size,
                     u_core.exu_reg_we, u_core.exu_wb_sel);

            $display("EXLS : valid=%b pc=%08x instr=%08x | addr/alu=%08x store=%08x | mem_en=%b re=%b we=%b size=%0d | reg_we=%b wb_sel=%0d rd=x%0d",
                     u_core.exls_valid, u_core.exls_pc, u_core.exls_instr,
                     u_core.exls_alu_result, u_core.exls_store_data,
                     u_core.exls_mem_en, u_core.exls_mem_re, u_core.exls_mem_we, u_core.exls_mem_size,
                     u_core.exls_reg_we, u_core.exls_wb_sel, u_core.exls_rd_addr);

            $display("LSU  : state=%0d busy=%b stall_req=%b | mem_valid=%b pc=%08x instr=%08x exc=%b | load_data=%08x | AW(v/r)=%b/%b addr=%08x | W(v/r)=%b/%b data=%08x strb=%b | B(v/r)=%b/%b resp=%0d | AR(v/r)=%b/%b addr=%08x | R(v/r)=%b/%b data=%08x resp=%0d",
                     u_core.u_lsu.state, lsu_busy, lsu_stall_req,
                     u_core.mem_valid, u_core.mem_pc, u_core.mem_instr, u_core.mem_exception,
                     u_core.mem_load_data,
                     dmem_axi_awvalid, dmem_axi_awready, dmem_axi_awaddr,
                     dmem_axi_wvalid, dmem_axi_wready, dmem_axi_wdata, dmem_axi_wstrb,
                     dmem_axi_bvalid, dmem_axi_bready, dmem_axi_bresp,
                     dmem_axi_arvalid, dmem_axi_arready, dmem_axi_araddr,
                     dmem_axi_rvalid, dmem_axi_rready, dmem_axi_rdata, dmem_axi_rresp);

            $display("LSWB : valid=%b pc=%08x instr=%08x | rd=x%0d reg_we=%b wb_sel=%0d | alu=%08x load=%08x exc=%b",
                     u_core.wb_valid, u_core.wb_pc, u_core.wb_instr,
                     u_core.wb_rd_addr, u_core.wb_reg_we, u_core.wb_wb_sel,
                     u_core.wb_alu_result, u_core.wb_load_data, u_core.wb_exception);

            $display("WBU  : commit_valid=%b pc=%08x instr=%08x exc=%b | rf_we=%b rf_waddr=x%0d rf_wdata=%08x",
                     wb_commit_valid, wb_commit_pc, wb_commit_instr, wb_commit_exception,
                     rf_we, rf_waddr, rf_wdata);

            if (cycle_cnt >= MAX_CYCLES) begin
                $display("\n[TB] Reach MAX_CYCLES=%0d, stop simulation.", MAX_CYCLES);
                $display("[TB] Total commit count = %0d", commit_cnt);
                dump_regfile_rv32e();
                $finish;
            end
        end
    end

    // ============================================================
    // IFU AXI events
    // ============================================================
    always @(negedge clk) begin
        if (rst_n) begin
            if (ifu_m_axi_arvalid && ifu_m_axi_arready) begin
                $display("[IFU-AR ] Fetch request accepted, araddr = %08x", ifu_m_axi_araddr);
            end

            if (ifu_m_axi_rvalid && ifu_m_axi_rready) begin
                $display("[IFU-R  ] Fetch response accepted, req_pc = %08x, instr = %08x, rresp = %0d, drop = %b",
                         u_core.u_ifu.req_pc_reg, ifu_m_axi_rdata, ifu_m_axi_rresp, u_core.u_ifu.drop_resp_reg);
            end
        end
    end

    // ============================================================
    // Redirect event
    // ============================================================
    always @(negedge clk) begin
        if (rst_n && u_core.ex_pc_update_en) begin
            $display("[CTRL  ] Redirect asserted: pc_update = %08x, ex_pc = %08x, ex_instr = %08x, branch_taken = %b",
                     u_core.ex_pc_update, u_core.exu_pc, u_core.exu_instr, u_core.ex_branch_taken);
        end
    end

    // ============================================================
    // LSU AXI events
    // ============================================================
    always @(negedge clk) begin
        if (rst_n) begin
            if (dmem_axi_awvalid && dmem_axi_awready)
                $display("[LSU-AW ] Write address accepted, awaddr = %08x", dmem_axi_awaddr);

            if (dmem_axi_wvalid && dmem_axi_wready)
                $display("[LSU-W  ] Write data accepted, wdata = %08x, wstrb = %b", dmem_axi_wdata, dmem_axi_wstrb);

            if (dmem_axi_bvalid && dmem_axi_bready)
                $display("[LSU-B  ] Write response accepted, bresp = %0d", dmem_axi_bresp);

            if (dmem_axi_arvalid && dmem_axi_arready)
                $display("[LSU-AR ] Read address accepted, araddr = %08x", dmem_axi_araddr);

            if (dmem_axi_rvalid && dmem_axi_rready)
                $display("[LSU-R  ] Read data accepted, rdata = %08x, rresp = %0d", dmem_axi_rdata, dmem_axi_rresp);

            if (u_core.mem_valid) begin
                $display("[LSU-OUT] mem_valid=1, pc=%08x instr=%08x rd=x%0d reg_we=%b wb_sel=%0d alu=%08x load=%08x exc=%b",
                         u_core.mem_pc, u_core.mem_instr, u_core.mem_rd_addr, u_core.mem_reg_we, u_core.mem_wb_sel,
                         u_core.mem_alu_result, u_core.mem_load_data, u_core.mem_exception);
            end
        end
    end

    // ============================================================
    // Commit / writeback monitor
    // ============================================================
    always @(negedge clk) begin
        if (rst_n && wb_commit_valid) begin
            commit_cnt = commit_cnt + 1;

            $display("[COMMIT] #%0d pc=%08x instr=%08x exc=%b | rf_we=%b rd=x%0d data=%08x",
                     commit_cnt, wb_commit_pc, wb_commit_instr, wb_commit_exception,
                     rf_we, rf_waddr, rf_wdata);

            if (rf_we && (rf_waddr != 5'd0))
                $display("[RF-WR ] x%0d <= %08x", rf_waddr, rf_wdata);

            dump_regfile_rv32e();

            if ((wb_commit_instr == `INST_EBREAK) ||
                (wb_commit_instr == `INST_ECALL ) ||
                (wb_commit_instr == `INST_RET   ) ||
                (wb_commit_instr == `INST_MRET  )) begin
                $display("\n[TB] Program stop instruction committed, finish simulation.");
                $display("[TB] Total commit count = %0d", commit_cnt);
                $finish;
            end
        end
    end

endmodule

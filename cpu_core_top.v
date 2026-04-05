`include "defines.v"

module cpu_core_top (
    input  wire        clk,
    input  wire        rst_n,

    // ============================================================
    // Instruction memory AXI4-Lite read master interface
    // ============================================================
    input  wire        ifu_m_axi_arready,
    output wire [31:0] ifu_m_axi_araddr,
    output wire        ifu_m_axi_arvalid,
    input  wire [31:0] ifu_m_axi_rdata,
    input  wire        ifu_m_axi_rvalid,
    input  wire [1:0]  ifu_m_axi_rresp,
    output wire        ifu_m_axi_rready,

    // ============================================================
    // Data memory AXI4-Lite master interface
    // ============================================================
    output wire [31:0] dmem_axi_awaddr,
    output wire [2:0]  dmem_axi_awprot,
    output wire        dmem_axi_awvalid,
    input  wire        dmem_axi_awready,

    output wire [31:0] dmem_axi_wdata,
    output wire [3:0]  dmem_axi_wstrb,
    output wire        dmem_axi_wvalid,
    input  wire        dmem_axi_wready,

    input  wire [1:0]  dmem_axi_bresp,
    input  wire        dmem_axi_bvalid,
    output wire        dmem_axi_bready,

    output wire [31:0] dmem_axi_araddr,
    output wire [2:0]  dmem_axi_arprot,
    output wire        dmem_axi_arvalid,
    input  wire        dmem_axi_arready,

    input  wire [31:0] dmem_axi_rdata,
    input  wire [1:0]  dmem_axi_rresp,
    input  wire        dmem_axi_rvalid,
    output wire        dmem_axi_rready,

    // ============================================================
    // Debug / trace outputs (for TB observation)
    // ============================================================
    output wire        wb_commit_valid_o,
    output wire [31:0] wb_commit_pc_o,
    output wire [31:0] wb_commit_instr_o,
    output wire        wb_commit_exception_o,

    output wire        rf_we_o,
    output wire [4:0]  rf_waddr_o,
    output wire [31:0] rf_wdata_o,

    output wire        lsu_stall_req_o,
    output wire        lsu_busy_o,
    output wire        redirect_o,
    output wire [31:0] redirect_pc_o
);

    // ============================================================
    // Internal register file
    // ============================================================
    reg [31:0] regfile [0:31];
    integer i;

    wire [4:0]  reg1_raddr;
    wire [4:0]  reg2_raddr;
    wire [31:0] reg1_rdata;
    wire [31:0] reg2_rdata;

    // assign reg1_rdata = (reg1_raddr == 5'd0) ? 32'd0 : regfile[reg1_raddr];
    // assign reg2_rdata = (reg2_raddr == 5'd0) ? 32'd0 : regfile[reg2_raddr];

    // 如果这拍 WBU 正在写 xN，而 IDU 这拍正好要读 xN，那就直接把 rf_wdata 送给 IDU，不等寄存器堆下一个时序点再更新
    assign reg1_rdata =
        (reg1_raddr == 5'd0) ? 32'd0 :
        (rf_we_o && (rf_waddr_o != 5'd0) && (rf_waddr_o == reg1_raddr)) ? rf_wdata_o :
        regfile[reg1_raddr];

    assign reg2_rdata =
        (reg2_raddr == 5'd0) ? 32'd0 :
        (rf_we_o && (rf_waddr_o != 5'd0) && (rf_waddr_o == reg2_raddr)) ? rf_wdata_o :
        regfile[reg2_raddr];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < 32; i = i + 1)
                regfile[i] <= 32'd0;
        end else begin
            if (rf_we_o && (rf_waddr_o != 5'd0))
                regfile[rf_waddr_o] <= rf_wdata_o;
            regfile[0] <= 32'd0;
        end
    end

    // ============================================================
    // Pipeline control
    // ============================================================
    wire ex_pc_update_en;
    wire [31:0] ex_pc_update;
    assign redirect_o    = ex_pc_update_en;
    assign redirect_pc_o = ex_pc_update;

    wire stall_if;
    wire stall_if_id;
    wire stall_id_ex;
    wire stall_ex_ls;
    wire stall_ls_wb;

    wire flush_if;
    wire flush_if_id;
    wire flush_id_ex;
    wire flush_ex_ls;
    wire flush_ls_wb;

    // ============================================================
    // IFU <-> IF/ID wires
    // ============================================================
    wire        if_valid;
    wire [31:0] if_pc;
    wire [31:0] if_instr;

    wire        id_valid;
    wire [31:0] id_pc;
    wire [31:0] id_instr;

    // ============================================================
    // IDU outputs
    // ============================================================
    wire [31:0] idu_id_pc;
    wire [31:0] idu_id_instr;
    wire [4:0]  idu_rs1_addr;
    wire [4:0]  idu_rs2_addr;
    wire [4:0]  idu_rd_addr;
    wire [31:0] idu_rs1_data;
    wire [31:0] idu_rs2_data;
    wire [31:0] idu_imm;
    wire [5:0]  idu_alu_op;
    wire [1:0]  idu_alu_src1_sel;
    wire [1:0]  idu_alu_src2_sel;
    wire        idu_branch_en;
    wire [2:0]  idu_branch_type;
    wire        idu_jump_en;
    wire [2:0]  idu_jump_type;
    wire        idu_mem_en;
    wire        idu_mem_we;
    wire        idu_mem_re;
    wire [1:0]  idu_mem_size;
    wire        idu_mem_unsigned;
    wire        idu_reg_we;
    wire [1:0]  idu_wb_sel;
    wire        idu_inst_valid;
    wire        idu_rs1_used;
    wire        idu_rs2_used;

    // ============================================================
    // ID/EX outputs
    // ============================================================
    wire        ex_valid;
    wire [31:0] ex_pc;
    wire [31:0] ex_instr;
    wire [4:0]  ex_rs1_addr;
    wire [4:0]  ex_rs2_addr;
    wire [4:0]  ex_rd_addr;
    wire [31:0] ex_rs1_data;
    wire [31:0] ex_rs2_data;
    wire [31:0] ex_imm;
    wire [5:0]  ex_alu_op;
    wire [1:0]  ex_alu_src1_sel;
    wire [1:0]  ex_alu_src2_sel;
    wire        ex_branch_en;
    wire [2:0]  ex_branch_type;
    wire        ex_jump_en;
    wire [2:0]  ex_jump_type;
    wire        ex_mem_en;
    wire        ex_mem_we;
    wire        ex_mem_re;
    wire [1:0]  ex_mem_size;
    wire        ex_mem_unsigned;
    wire        ex_reg_we;
    wire [1:0]  ex_wb_sel;

    // ============================================================
    // EXU outputs
    // ============================================================
    wire        exu_valid;
    wire [31:0] exu_pc;
    wire [31:0] exu_instr;
    wire [4:0]  exu_rd_addr;
    wire        exu_reg_we;
    wire [1:0]  exu_wb_sel;
    wire [31:0] exu_alu_result;
    wire [31:0] exu_store_data;
    wire        exu_ls_en;
    wire        exu_ls_we;
    wire        exu_ls_re;
    wire [1:0]  exu_ls_size;
    wire        exu_ls_unsigned;
    wire        ex_branch_taken;

    // ============================================================
    // EX/LS outputs
    // ============================================================
    wire        exls_valid;
    wire [31:0] exls_pc;
    wire [31:0] exls_instr;
    wire [4:0]  exls_rd_addr;
    wire        exls_reg_we;
    wire [1:0]  exls_wb_sel;
    wire [31:0] exls_alu_result;
    wire [31:0] exls_store_data;
    wire        exls_mem_en;
    wire        exls_mem_we;
    wire        exls_mem_re;
    wire [1:0]  exls_mem_size;
    wire        exls_mem_unsigned;

    // ============================================================
    // LSU outputs
    // ============================================================
    wire        mem_valid;
    wire [31:0] mem_pc;
    wire [31:0] mem_instr;
    wire [4:0]  mem_rd_addr;
    wire        mem_reg_we;
    wire [1:0]  mem_wb_sel;
    wire [31:0] mem_alu_result;
    wire [31:0] mem_load_data;
    wire        mem_exception;

    // ============================================================
    // LS/WB outputs
    // ============================================================
    wire        wb_valid;
    wire [31:0] wb_pc;
    wire [31:0] wb_instr;
    wire [4:0]  wb_rd_addr;
    wire        wb_reg_we;
    wire [1:0]  wb_wb_sel;
    wire [31:0] wb_alu_result;
    wire [31:0] wb_load_data;
    wire        wb_exception;

    // ============================================================
    // Hazard + forwarding control
    // ============================================================
    wire        load_use_stall;
    wire [1:0]  forward_a_sel;
    wire [1:0]  forward_b_sel;

    // Forward data candidates
    wire [31:0] exls_fwd_data;
    wire [31:0] lswb_fwd_data;

    // EX/LS forwarding candidate:
    // for ALU / AUIPC / LUI / JAL / JALR, exls_alu_result is already the
    // correct write-back value. EX/LS load is explicitly blocked by hazard_unit.
    assign exls_fwd_data = exls_alu_result;

    // // LS/WB forwarding candidate: choose the final WB data.
    // assign lswb_fwd_data = (wb_wb_sel == `WB_SEL_MEM) ? wb_load_data :
    //                        (wb_wb_sel == `WB_SEL_PC4) ? (wb_pc + 32'd4) :
    //                                                       wb_alu_result;

    // LS/WB forwarding candidate: ?????? mem_fwd_data
    wire [31:0] mem_fwd_data;

    assign mem_fwd_data = (mem_wb_sel == `WB_SEL_MEM) ? mem_load_data :
                      (mem_wb_sel == `WB_SEL_PC4) ? (mem_pc + 32'd4) :
                                                    mem_alu_result;

    // Stall / flush policy
    assign stall_if     = lsu_stall_req_o | load_use_stall;
    assign stall_if_id  = lsu_stall_req_o | load_use_stall;
    assign stall_id_ex  = lsu_stall_req_o;
    assign stall_ex_ls  = lsu_stall_req_o;
    assign stall_ls_wb  = 1'b0;

    assign flush_if     = redirect_o;
    assign flush_if_id  = redirect_o;
    assign flush_id_ex  = redirect_o | load_use_stall;
    assign flush_ex_ls  = 1'b0;
    assign flush_ls_wb  = 1'b0;

    // ============================================================
    // Hazard unit
    // ============================================================
    hazard_unit u_hazard_unit (
        // ID stage (load-use detection)
        .id_valid_i         (idu_inst_valid),
        .id_rs1_addr_i      (idu_rs1_addr),
        .id_rs2_addr_i      (idu_rs2_addr),
        .id_rs1_used_i      (idu_rs1_used),
        .id_rs2_used_i      (idu_rs2_used),

        // EX stage (previous producer for load-use detection)
        .ex_valid_i         (ex_valid),
        .ex_rd_addr_i       (ex_rd_addr),
        .ex_mem_re_i        (ex_mem_re),

        // EX stage current consumer for forwarding selection
        .ex_rs1_addr_i      (ex_rs1_addr),
        .ex_rs2_addr_i      (ex_rs2_addr),

        // EX/LS stage producer
        .exls_valid_i       (exls_valid),
        .exls_rd_addr_i     (exls_rd_addr),
        .exls_reg_we_i      (exls_reg_we),
        .exls_mem_re_i      (exls_mem_re),

        // LS/WB stage producer
        .lswb_valid_i       (mem_valid),
        .lswb_rd_addr_i     (mem_rd_addr),
        .lswb_reg_we_i      (mem_reg_we),

        // outputs
        .load_use_stall_o   (load_use_stall),
        .forward_a_sel_o    (forward_a_sel),
        .forward_b_sel_o    (forward_b_sel)
    );

    // ============================================================
    // IFU
    // ============================================================
    ifu u_ifu (
        .clk            (clk),
        .rst_n          (rst_n),
        .pc_update      (redirect_pc_o),
        .pc_update_en   (redirect_o),
        .stall_if       (stall_if),
        .flush_if       (flush_if),
        .if_pc_out      (if_pc),
        .if_instr_out   (if_instr),
        .if_valid_out   (if_valid),
        .m_axi_arready  (ifu_m_axi_arready),
        .m_axi_araddr   (ifu_m_axi_araddr),
        .m_axi_arvalid  (ifu_m_axi_arvalid),
        .m_axi_rdata    (ifu_m_axi_rdata),
        .m_axi_rvalid   (ifu_m_axi_rvalid),
        .m_axi_rresp    (ifu_m_axi_rresp),
        .m_axi_rready   (ifu_m_axi_rready)
    );

    // ============================================================
    // IF/ID
    // ============================================================
    if_id_reg u_if_id_reg (
        .clk            (clk),
        .rst_n          (rst_n),
        .stall_if_id    (stall_if_id),
        .flush_if_id    (flush_if_id),
        .if_valid_in    (if_valid),
        .if_pc_in       (if_pc),
        .if_instr_in    (if_instr),
        .id_valid_out   (id_valid),
        .id_pc_out      (id_pc),
        .id_instr_out   (id_instr)
    );

    // ============================================================
    // IDU
    // ============================================================
    idu u_idu (
        .clk            (clk),
        .rst_n          (rst_n),
        .if_id_valid_in (id_valid),
        .if_pc_in       (id_pc),
        .if_instr_in    (id_instr),
        .reg1_rdata_i   (reg1_rdata),
        .reg2_rdata_i   (reg2_rdata),
        .reg1_raddr_o   (reg1_raddr),
        .reg2_raddr_o   (reg2_raddr),
        .id_pc_out      (idu_id_pc),
        .id_instr_out   (idu_id_instr),
        .rs1_addr_o     (idu_rs1_addr),
        .rs2_addr_o     (idu_rs2_addr),
        .rd_addr_o      (idu_rd_addr),
        .rs1_data_o     (idu_rs1_data),
        .rs2_data_o     (idu_rs2_data),
        .imm_o          (idu_imm),
        .alu_op         (idu_alu_op),
        .alu_src1_sel   (idu_alu_src1_sel),
        .alu_src2_sel   (idu_alu_src2_sel),
        .branch_en      (idu_branch_en),
        .branch_type    (idu_branch_type),
        .jump_en        (idu_jump_en),
        .jump_type      (idu_jump_type),
        .mem_en         (idu_mem_en),
        .mem_we         (idu_mem_we),
        .mem_re         (idu_mem_re),
        .mem_size       (idu_mem_size),
        .mem_unsigned   (idu_mem_unsigned),
        .reg_we         (idu_reg_we),
        .wb_sel         (idu_wb_sel),
        .inst_valid     (idu_inst_valid),
        .rs1_used_o     (idu_rs1_used),
        .rs2_used_o     (idu_rs2_used)
    );

    // ============================================================
    // ID/EX
    // ============================================================
    id_ex_reg u_id_ex_reg (
        .clk                (clk),
        .rst_n              (rst_n),
        .stall_id_ex        (stall_id_ex),
        .flush_id_ex        (flush_id_ex),
        .id_valid_in        (idu_inst_valid),
        .id_pc_in           (idu_id_pc),
        .id_instr_in        (idu_id_instr),
        .rs1_addr_in        (idu_rs1_addr),
        .rs2_addr_in        (idu_rs2_addr),
        .rd_addr_in         (idu_rd_addr),
        .rs1_data_in        (idu_rs1_data),
        .rs2_data_in        (idu_rs2_data),
        .imm_in             (idu_imm),
        .alu_op_in          (idu_alu_op),
        .alu_src1_sel_in    (idu_alu_src1_sel),
        .alu_src2_sel_in    (idu_alu_src2_sel),
        .branch_en_in       (idu_branch_en),
        .branch_type_in     (idu_branch_type),
        .jump_en_in         (idu_jump_en),
        .jump_type_in       (idu_jump_type),
        .mem_en_in          (idu_mem_en),
        .mem_we_in          (idu_mem_we),
        .mem_re_in          (idu_mem_re),
        .mem_size_in        (idu_mem_size),
        .mem_unsigned_in    (idu_mem_unsigned),
        .reg_we_in          (idu_reg_we),
        .wb_sel_in          (idu_wb_sel),
        .ex_valid_out       (ex_valid),
        .ex_pc_out          (ex_pc),
        .ex_instr_out       (ex_instr),
        .rs1_addr_out       (ex_rs1_addr),
        .rs2_addr_out       (ex_rs2_addr),
        .rd_addr_out        (ex_rd_addr),
        .rs1_data_out       (ex_rs1_data),
        .rs2_data_out       (ex_rs2_data),
        .imm_out            (ex_imm),
        .alu_op_out         (ex_alu_op),
        .alu_src1_sel_out   (ex_alu_src1_sel),
        .alu_src2_sel_out   (ex_alu_src2_sel),
        .branch_en_out      (ex_branch_en),
        .branch_type_out    (ex_branch_type),
        .jump_en_out        (ex_jump_en),
        .jump_type_out      (ex_jump_type),
        .mem_en_out         (ex_mem_en),
        .mem_we_out         (ex_mem_we),
        .mem_re_out         (ex_mem_re),
        .mem_size_out       (ex_mem_size),
        .mem_unsigned_out   (ex_mem_unsigned),
        .reg_we_out         (ex_reg_we),
        .wb_sel_out         (ex_wb_sel)
    );

    // ============================================================
    // EXU
    // ============================================================
    exu u_exu (
        .id_ex_valid_in     (ex_valid),
        .id_pc_in           (ex_pc),
        .id_instr_in        (ex_instr),
        .rs1_addr_in        (ex_rs1_addr),
        .rs2_addr_in        (ex_rs2_addr),
        .rd_addr_in         (ex_rd_addr),
        .rs1_data_in        (ex_rs1_data),
        .rs2_data_in        (ex_rs2_data),
        .imm_in             (ex_imm),
        .alu_op_in          (ex_alu_op),
        .alu_src1_sel_in    (ex_alu_src1_sel),
        .alu_src2_sel_in    (ex_alu_src2_sel),
        .branch_en_in       (ex_branch_en),
        .branch_type_in     (ex_branch_type),
        .jump_en_in         (ex_jump_en),
        .jump_type_in       (ex_jump_type),
        .mem_en_in          (ex_mem_en),
        .mem_we_in          (ex_mem_we),
        .mem_re_in          (ex_mem_re),
        .mem_size_in        (ex_mem_size),
        .mem_unsigned_in    (ex_mem_unsigned),
        .reg_we_in          (ex_reg_we),
        .wb_sel_in          (ex_wb_sel),

        .forward_a_sel_i    (forward_a_sel),
        .forward_b_sel_i    (forward_b_sel),
        .exls_fwd_data_i    (exls_fwd_data),
        .lswb_fwd_data_i    (mem_fwd_data),

        .ex_valid_out       (exu_valid),
        .ex_pc_out          (exu_pc),
        .ex_instr_out       (exu_instr),
        .ex_rd_addr_out     (exu_rd_addr),
        .ex_reg_we_out      (exu_reg_we),
        .ex_wb_sel_out      (exu_wb_sel),
        .alu_result_out     (exu_alu_result),
        .store_data_out     (exu_store_data),
        .ex_ls_en_out       (exu_ls_en),
        .ex_ls_we_out       (exu_ls_we),
        .ex_ls_re_out       (exu_ls_re),
        .ex_ls_size_out     (exu_ls_size),
        .ex_ls_unsigned_out (exu_ls_unsigned),
        .branch_taken_out   (ex_branch_taken),
        .pc_update_en_out   (ex_pc_update_en),
        .pc_update_out      (ex_pc_update)
    );

    // ============================================================
    // EX/LS
    // ============================================================
    ex_ls_reg u_ex_ls_reg (
        .clk                (clk),
        .rst_n              (rst_n),
        .stall_i            (stall_ex_ls),
        .flush_i            (flush_ex_ls),
        .ex_valid_i         (exu_valid),
        .ex_pc_i            (exu_pc),
        .ex_instr_i         (exu_instr),
        .ex_rd_addr_i       (exu_rd_addr),
        .ex_reg_we_i        (exu_reg_we),
        .ex_wb_sel_i        (exu_wb_sel),
        .ex_alu_result_i    (exu_alu_result),
        .ex_store_data_i    (exu_store_data),
        .ex_ls_en_i         (exu_ls_en),
        .ex_ls_we_i         (exu_ls_we),
        .ex_ls_re_i         (exu_ls_re),
        .ex_ls_size_i       (exu_ls_size),
        .ex_ls_unsigned_i   (exu_ls_unsigned),
        .exls_valid_o       (exls_valid),
        .exls_pc_o          (exls_pc),
        .exls_instr_o       (exls_instr),
        .exls_rd_addr_o     (exls_rd_addr),
        .exls_reg_we_o      (exls_reg_we),
        .exls_wb_sel_o      (exls_wb_sel),
        .exls_alu_result_o  (exls_alu_result),
        .exls_store_data_o  (exls_store_data),
        .exls_mem_en_o      (exls_mem_en),
        .exls_mem_we_o      (exls_mem_we),
        .exls_mem_re_o      (exls_mem_re),
        .exls_mem_size_o    (exls_mem_size),
        .exls_mem_unsigned_o(exls_mem_unsigned)
    );

    // ============================================================
    // LSU
    // ============================================================
    lsu u_lsu (
        .clk                (clk),
        .rst_n              (rst_n),
        .exls_valid_i       (exls_valid),
        .exls_pc_i          (exls_pc),
        .exls_instr_i       (exls_instr),
        .exls_rd_addr_i     (exls_rd_addr),
        .exls_reg_we_i      (exls_reg_we),
        .exls_wb_sel_i      (exls_wb_sel),
        .exls_alu_result_i  (exls_alu_result),
        .exls_store_data_i  (exls_store_data),
        .exls_mem_en_i      (exls_mem_en),
        .exls_mem_we_i      (exls_mem_we),
        .exls_mem_re_i      (exls_mem_re),
        .exls_mem_size_i    (exls_mem_size),
        .exls_mem_unsigned_i(exls_mem_unsigned),
        .mem_valid_o        (mem_valid),
        .mem_pc_o           (mem_pc),
        .mem_instr_o        (mem_instr),
        .mem_rd_addr_o      (mem_rd_addr),
        .mem_reg_we_o       (mem_reg_we),
        .mem_wb_sel_o       (mem_wb_sel),
        .mem_alu_result_o   (mem_alu_result),
        .mem_load_data_o    (mem_load_data),
        .mem_exception_o    (mem_exception),
        .lsu_stall_req_o    (lsu_stall_req_o),
        .lsu_busy_o         (lsu_busy_o),
        .M_AXI_AWADDR       (dmem_axi_awaddr),
        .M_AXI_AWPROT       (dmem_axi_awprot),
        .M_AXI_AWVALID      (dmem_axi_awvalid),
        .M_AXI_AWREADY      (dmem_axi_awready),
        .M_AXI_WDATA        (dmem_axi_wdata),
        .M_AXI_WSTRB        (dmem_axi_wstrb),
        .M_AXI_WVALID       (dmem_axi_wvalid),
        .M_AXI_WREADY       (dmem_axi_wready),
        .M_AXI_BRESP        (dmem_axi_bresp),
        .M_AXI_BVALID       (dmem_axi_bvalid),
        .M_AXI_BREADY       (dmem_axi_bready),
        .M_AXI_ARADDR       (dmem_axi_araddr),
        .M_AXI_ARPROT       (dmem_axi_arprot),
        .M_AXI_ARVALID      (dmem_axi_arvalid),
        .M_AXI_ARREADY      (dmem_axi_arready),
        .M_AXI_RDATA        (dmem_axi_rdata),
        .M_AXI_RRESP        (dmem_axi_rresp),
        .M_AXI_RVALID       (dmem_axi_rvalid),
        .M_AXI_RREADY       (dmem_axi_rready)
    );

    // ============================================================
    // LS/WB
    // ============================================================
    ls_wb_reg u_ls_wb_reg (
        .clk                (clk),
        .rst_n              (rst_n),
        .stall_i            (stall_ls_wb),
        .flush_i            (flush_ls_wb),
        .mem_valid_i        (mem_valid),
        .mem_pc_i           (mem_pc),
        .mem_instr_i        (mem_instr),
        .mem_rd_addr_i      (mem_rd_addr),
        .mem_reg_we_i       (mem_reg_we),
        .mem_wb_sel_i       (mem_wb_sel),
        .mem_alu_result_i   (mem_alu_result),
        .mem_load_data_i    (mem_load_data),
        .mem_exception_i    (mem_exception),
        .wb_valid_o         (wb_valid),
        .wb_pc_o            (wb_pc),
        .wb_instr_o         (wb_instr),
        .wb_rd_addr_o       (wb_rd_addr),
        .wb_reg_we_o        (wb_reg_we),
        .wb_wb_sel_o        (wb_wb_sel),
        .wb_alu_result_o    (wb_alu_result),
        .wb_load_data_o     (wb_load_data),
        .wb_exception_o     (wb_exception)
    );

    // ============================================================
    // WBU
    // ============================================================
    wbu u_wbu (
        .wb_valid_i             (wb_valid),
        .wb_pc_i                (wb_pc),
        .wb_instr_i             (wb_instr),
        .wb_rd_addr_i           (wb_rd_addr),
        .wb_reg_we_i            (wb_reg_we),
        .wb_wb_sel_i            (wb_wb_sel),
        .wb_alu_result_i        (wb_alu_result),
        .wb_load_data_i         (wb_load_data),
        .wb_exception_i         (wb_exception),
        .rf_we_o                (rf_we_o),
        .rf_waddr_o             (rf_waddr_o),
        .rf_wdata_o             (rf_wdata_o),
        .wb_commit_valid_o      (wb_commit_valid_o),
        .wb_commit_pc_o         (wb_commit_pc_o),
        .wb_commit_instr_o      (wb_commit_instr_o),
        .wb_commit_exception_o  (wb_commit_exception_o)
    );

endmodule

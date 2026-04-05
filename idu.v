`include "defines.v"

module idu (
    input  wire        clk,
    input  wire        rst_n,

    // 来自 IF/ID 的有效标志�?�指令和 PC
    input  wire        if_id_valid_in,
    input  wire [31:0] if_pc_in,
    input  wire [31:0] if_instr_in,

    // 来自寄存器堆的读数据
    input  wire [31:0] reg1_rdata_i,
    input  wire [31:0] reg2_rdata_i,

    // 发给寄存器堆的读地址
    output wire [4:0]  reg1_raddr_o,
    output wire [4:0]  reg2_raddr_o,

    // ========== 输出�? ID/EX 寄存�? ==========

    // 指令地址和指令内�?
    output wire [31:0] id_pc_out,
    output wire [31:0] id_instr_out,

    // 指令解码后的寄存器地�?
    output wire [4:0]  rs1_addr_o,
    output wire [4:0]  rs2_addr_o,
    output wire [4:0]  rd_addr_o,

    // 从寄存器堆读出的数据和立即数
    output wire [31:0] rs1_data_o,
    output wire [31:0] rs2_data_o,
    output reg  [31:0] imm_o,

    // ALU 控制信号
    output reg  [5:0]  alu_op,           // ALU 操作选择
    output reg  [1:0]  alu_src1_sel,     // 00-rs1, 01-PC, 10-0
    output reg  [1:0]  alu_src2_sel,     // 00-rs2, 01-imm, 10-4

    // 分支/跳转相关控制
    output reg         branch_en,        // 分支使能
    output reg  [2:0]  branch_type,      // 分支类型
    output reg         jump_en,          // 跳转使能
    output reg  [2:0]  jump_type,        // 跳转类型

    // 访存相关控制
    output reg         mem_en,           // 访存使能
    output reg         mem_we,           // 写使�?
    output reg         mem_re,           // 读使�?
    output reg  [1:0]  mem_size,         // 00-byte, 01-half, 10-word
    output reg         mem_unsigned,     // 无符号访问标�?

    // 写回相关控制
    output reg         reg_we,
    output reg  [1:0]  wb_sel,

    // 成功译码标志（同时也可视�? ID 级对下游�? valid�?
    output reg         inst_valid,

    // 用于判断load-use stall的信�?
    output reg rs1_used_o,
    output reg rs2_used_o
);

    // ============================================================
    // 1. 指令字段拆分
    // ============================================================
    wire [6:0] opcode;
    wire [4:0] rd;
    wire [2:0] func3;
    wire [4:0] rs1;
    wire [4:0] rs2;
    wire [6:0] func7;

    assign opcode = if_instr_in[6:0];
    assign rd     = if_instr_in[11:7];
    assign func3  = if_instr_in[14:12];
    assign rs1    = if_instr_in[19:15];
    assign rs2    = if_instr_in[24:20];
    assign func7  = if_instr_in[31:25];

    // ============================================================
    // 2. 原始立即数字�?
    // ============================================================
    wire [11:0] imm_i;   // I-type
    wire [11:0] imm_s;   // S-type
    wire [12:0] imm_b;   // B-type
    wire [19:0] imm_u;   // U-type
    wire [20:0] imm_j;   // J-type

    assign imm_i = if_instr_in[31:20];
    assign imm_s = {if_instr_in[31:25], if_instr_in[11:7]};
    assign imm_b = {if_instr_in[31], if_instr_in[7], if_instr_in[30:25], if_instr_in[11:8], 1'b0};
    assign imm_u = if_instr_in[31:12];
    assign imm_j = {if_instr_in[31], if_instr_in[19:12], if_instr_in[20], if_instr_in[30:21], 1'b0};

    // ============================================================
    // 3. 扩展后的 32 位立即数
    // ============================================================
    wire [31:0] imm_i_sext;
    wire [31:0] imm_s_sext;
    wire [31:0] imm_b_sext;
    wire [31:0] imm_u_ext;
    wire [31:0] imm_j_sext;

    assign imm_i_sext = {{20{imm_i[11]}}, imm_i};
    assign imm_s_sext = {{20{imm_s[11]}}, imm_s};
    assign imm_b_sext = {{19{imm_b[12]}}, imm_b};
    assign imm_u_ext  = {imm_u, 12'b0};
    assign imm_j_sext = {{11{imm_j[20]}}, imm_j};

    // ============================================================
    // 4. RV32E 寄存器合法�?�检�?
    //    RV32E 仅允�? x0 ~ x15，因此寄存器编号 bit[4] 必须�? 0
    // ============================================================
    wire rs1_legal;
    wire rs2_legal;
    wire rd_legal;

    assign rs1_legal = (rs1[4] == 1'b0);
    assign rs2_legal = (rs2[4] == 1'b0);
    assign rd_legal  = (rd[4]  == 1'b0);

    // ============================================================
    // 5. 直接连线：寄存器堆读地址、�?�传数据、�?�传 PC/指令
    //
    //    �? if_id_valid_in=0 时：
    //    - 读地�?强制�? x0，避免无意义读口抖动
    //    - 透传给下�?级的指令改为 NOP
    //    - 透传 PC 清零
    // ============================================================
    assign reg1_raddr_o = if_id_valid_in ? rs1 : 5'd0;
    assign reg2_raddr_o = if_id_valid_in ? rs2 : 5'd0;

    assign rs1_addr_o = if_id_valid_in ? rs1 : 5'd0;
    assign rs2_addr_o = if_id_valid_in ? rs2 : 5'd0;
    assign rd_addr_o  = if_id_valid_in ? rd  : 5'd0;

    assign rs1_data_o = if_id_valid_in ? reg1_rdata_i : 32'b0;
    assign rs2_data_o = if_id_valid_in ? reg2_rdata_i : 32'b0;

    assign id_pc_out    = if_id_valid_in ? if_pc_in    : 32'b0;
    assign id_instr_out = if_id_valid_in ? if_instr_in : `INST_NOP;

    // ============================================================
    // 6. 组合译码逻辑
    //    本版先实现一组代表�?? RV32E 指令�?
    //    ADD/SUB/AND/OR/XOR
    //    ADDI/ANDI/ORI/XORI
    //    LW/SW
    //    BEQ/BNE
    //    JAL/JALR
    //    LUI/AUIPC
    //
    //    未实现的指令统一 inst_valid = 0
    // ============================================================
    always @(*) begin
        // -----------------------------
        // 缺省值：默认视为“无�?/不使能�??
        // -----------------------------
        imm_o        = 32'b0;

        alu_op       = `ALU_ADD;
        alu_src1_sel = `ALU_SRC1_RS1;
        alu_src2_sel = `ALU_SRC2_RS2;

        branch_en    = 1'b0;
        branch_type  = `BRANCH_BEQ;
        jump_en      = 1'b0;
        jump_type    = `JUMP_JAL;

        mem_en       = 1'b0;
        mem_we       = 1'b0;
        mem_re       = 1'b0;
        mem_size     = `MEM_WORD;
        mem_unsigned = 1'b0;

        reg_we       = 1'b0;
        wb_sel       = `WB_SEL_ALU;

        inst_valid   = 1'b0;

        // 只有�? IF/ID 确认当前这拍真有�?条有效指令时，才进入译码
        if (if_id_valid_in) begin
            case (opcode)

                // ====================================================
                // R-type：ADD / SUB / AND / OR / XOR
                // opcode = 7'b0110011
                // ====================================================
                7'b0110011: begin
                    if (rs1_legal && rs2_legal && rd_legal) begin
                        alu_src1_sel = `ALU_SRC1_RS1;
                        alu_src2_sel = `ALU_SRC2_RS2;
                        reg_we       = 1'b1;
                        wb_sel       = `WB_SEL_ALU;
                        inst_valid   = 1'b1;

                        case ({func7, func3})
                            {7'b0000000, 3'b000}: alu_op = `ALU_ADD; // ADD
                            {7'b0100000, 3'b000}: alu_op = `ALU_SUB; // SUB
                            {7'b0000000, 3'b111}: alu_op = `ALU_AND; // AND
                            {7'b0000000, 3'b110}: alu_op = `ALU_OR;  // OR
                            {7'b0000000, 3'b100}: alu_op = `ALU_XOR; // XOR
                            default: begin
                                reg_we     = 1'b0;
                                inst_valid = 1'b0;
                            end
                        endcase
                    end
                end

                // ====================================================
                // I-type 算术立即数：ADDI / ANDI / ORI / XORI
                // opcode = 7'b0010011
                // ====================================================
                7'b0010011: begin
                    if (rs1_legal && rd_legal) begin
                        imm_o        = imm_i_sext;
                        alu_src1_sel = `ALU_SRC1_RS1;
                        alu_src2_sel = `ALU_SRC2_IMM;
                        reg_we       = 1'b1;
                        wb_sel       = `WB_SEL_ALU;
                        inst_valid   = 1'b1;

                        case (func3)
                            3'b000: alu_op = `ALU_ADD; // ADDI
                            3'b111: alu_op = `ALU_AND; // ANDI
                            3'b110: alu_op = `ALU_OR;  // ORI
                            3'b100: alu_op = `ALU_XOR; // XORI
                            default: begin
                                reg_we     = 1'b0;
                                inst_valid = 1'b0;
                            end
                        endcase
                    end
                end

                // ====================================================
                // Load：本版先实现 LW
                // opcode = 7'b0000011
                // ====================================================
                7'b0000011: begin
                    if (rs1_legal && rd_legal) begin
                        if (func3 == 3'b010) begin
                            imm_o        = imm_i_sext;
                            alu_op       = `ALU_ADD;
                            alu_src1_sel = `ALU_SRC1_RS1;
                            alu_src2_sel = `ALU_SRC2_IMM;

                            mem_en       = 1'b1;
                            mem_re       = 1'b1;
                            mem_we       = 1'b0;
                            mem_size     = `MEM_WORD;
                            mem_unsigned = 1'b0;

                            reg_we       = 1'b1;
                            wb_sel       = `WB_SEL_MEM;
                            inst_valid   = 1'b1;
                        end
                    end
                end

                // ====================================================
                // Store：本版先实现 SW
                // opcode = 7'b0100011
                // ====================================================
                7'b0100011: begin
                    if (rs1_legal && rs2_legal) begin
                        if (func3 == 3'b010) begin
                            imm_o        = imm_s_sext;
                            alu_op       = `ALU_ADD;
                            alu_src1_sel = `ALU_SRC1_RS1;
                            alu_src2_sel = `ALU_SRC2_IMM;

                            mem_en       = 1'b1;
                            mem_re       = 1'b0;
                            mem_we       = 1'b1;
                            mem_size     = `MEM_WORD;
                            mem_unsigned = 1'b0;

                            reg_we       = 1'b0;
                            inst_valid   = 1'b1;
                        end
                    end
                end

                // ====================================================
                // Branch：本版先实现 BEQ / BNE
                // opcode = 7'b1100011
                // ====================================================
                7'b1100011: begin
                    if (rs1_legal && rs2_legal) begin
                        imm_o        = imm_b_sext;
                        branch_en    = 1'b1;
                        reg_we       = 1'b0;
                        inst_valid   = 1'b1;

                        case (func3)
                            3'b000: branch_type = `BRANCH_BEQ; // BEQ
                            3'b001: branch_type = `BRANCH_BNE; // BNE
                            default: begin
                                branch_en  = 1'b0;
                                inst_valid = 1'b0;
                            end
                        endcase
                    end
                end

                // ====================================================
                // JAL
                // opcode = 7'b1101111
                // ====================================================
                7'b1101111: begin
                    if (rd_legal) begin
                        imm_o      = imm_j_sext;
                        jump_en    = 1'b1;
                        jump_type  = `JUMP_JAL;
                        reg_we     = 1'b1;
                        wb_sel     = `WB_SEL_PC4;
                        inst_valid = 1'b1;
                    end
                end

                // ====================================================
                // JALR
                // opcode = 7'b1100111
                // ====================================================
                7'b1100111: begin
                    if (rs1_legal && rd_legal) begin
                        if (func3 == 3'b000) begin
                            imm_o        = imm_i_sext;
                            jump_en      = 1'b1;
                            jump_type    = `JUMP_JALR;

                            alu_op       = `ALU_ADD;
                            alu_src1_sel = `ALU_SRC1_RS1;
                            alu_src2_sel = `ALU_SRC2_IMM;

                            reg_we       = 1'b1;
                            wb_sel       = `WB_SEL_PC4;
                            inst_valid   = 1'b1;
                        end
                    end
                end

                // ====================================================
                // LUI
                // opcode = 7'b0110111
                // ====================================================
                7'b0110111: begin
                    if (rd_legal) begin
                        imm_o        = imm_u_ext;
                        alu_op       = `ALU_ADD;
                        alu_src1_sel = `ALU_SRC1_ZERO;
                        alu_src2_sel = `ALU_SRC2_IMM;

                        reg_we       = 1'b1;
                        wb_sel       = `WB_SEL_ALU;
                        inst_valid   = 1'b1;
                    end
                end

                // ====================================================
                // AUIPC
                // opcode = 7'b0010111
                // ====================================================
                7'b0010111: begin
                    if (rd_legal) begin
                        imm_o        = imm_u_ext;
                        alu_op       = `ALU_ADD;
                        alu_src1_sel = `ALU_SRC1_PC;
                        alu_src2_sel = `ALU_SRC2_IMM;

                        reg_we       = 1'b1;
                        wb_sel       = `WB_SEL_ALU;
                        inst_valid   = 1'b1;
                    end
                end

                // ====================================================
                // 其他 opcode：本版暂不支�?
                // ====================================================
                default: begin
                    inst_valid = 1'b0;
                end

            endcase
        end
    end

endmodule

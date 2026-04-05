`include "defines.v"

module exu (
    // ============================================================
    // From ID/EX
    // ============================================================
    input  wire        id_ex_valid_in,
    input  wire [31:0] id_pc_in,
    input  wire [31:0] id_instr_in,

    input  wire [4:0]  rs1_addr_in,
    input  wire [4:0]  rs2_addr_in,
    input  wire [4:0]  rd_addr_in,

    input  wire [31:0] rs1_data_in,
    input  wire [31:0] rs2_data_in,
    input  wire [31:0] imm_in,

    input  wire [5:0]  alu_op_in,
    input  wire [1:0]  alu_src1_sel_in,
    input  wire [1:0]  alu_src2_sel_in,

    input  wire        branch_en_in,
    input  wire [2:0]  branch_type_in,
    input  wire        jump_en_in,
    input  wire [2:0]  jump_type_in,

    input  wire        mem_en_in,
    input  wire        mem_we_in,
    input  wire        mem_re_in,
    input  wire [1:0]  mem_size_in,
    input  wire        mem_unsigned_in,

    input  wire        reg_we_in,
    input  wire [1:0]  wb_sel_in,

    // ============================================================
    // Forwarding control / data
    // forward sel encoding:
    //   00 -> original ID/EX value
    //   01 -> EX/LS forwarded value
    //   10 -> LS/WB forwarded value
    // ============================================================
    input  wire [1:0]  forward_a_sel_i,
    input  wire [1:0]  forward_b_sel_i,
    input  wire [31:0] exls_fwd_data_i,
    input  wire [31:0] lswb_fwd_data_i,

    // ============================================================
    // To EX/LS
    // ============================================================
    output reg         ex_valid_out,
    output reg  [31:0] ex_pc_out,
    output reg  [31:0] ex_instr_out,

    output reg  [4:0]  ex_rd_addr_out,
    output reg         ex_reg_we_out,
    output reg  [1:0]  ex_wb_sel_out,

    output reg  [31:0] alu_result_out,
    output reg  [31:0] store_data_out,

    output reg         ex_ls_en_out,
    output reg         ex_ls_we_out,
    output reg         ex_ls_re_out,
    output reg  [1:0]  ex_ls_size_out,
    output reg         ex_ls_unsigned_out,

    // Redirect info to front-end
    output reg         branch_taken_out,
    output reg         pc_update_en_out,
    output reg  [31:0] pc_update_out
);

    // ============================================================
    // Internal signals
    // ============================================================
    reg [31:0] rs1_fwd_data;
    reg [31:0] rs2_fwd_data;

    reg [31:0] alu_src1;
    reg [31:0] alu_src2;
    reg [31:0] alu_result;

    reg        branch_taken;
    reg [31:0] branch_target;
    reg [31:0] jump_target;

    // ------------------------------------------------------------
    // Forwarding muxes
    // 同时fwd_data也相当于�?终的rs1/rs2数据�?
    // ------------------------------------------------------------
    always @(*) begin
        case (forward_a_sel_i)
            2'b01: rs1_fwd_data = exls_fwd_data_i;
            2'b10: rs1_fwd_data = lswb_fwd_data_i;
            default: rs1_fwd_data = rs1_data_in;
        endcase
    end

    always @(*) begin
        case (forward_b_sel_i)
            2'b01: rs2_fwd_data = exls_fwd_data_i;
            2'b10: rs2_fwd_data = lswb_fwd_data_i;
            default: rs2_fwd_data = rs2_data_in;
        endcase
    end

    // ------------------------------------------------------------
    // Main EX combinational logic
    // ------------------------------------------------------------
    always @(*) begin
        // Defaults
        ex_valid_out         = 1'b0;
        ex_pc_out            = 32'b0;
        ex_instr_out         = `INST_NOP;

        ex_rd_addr_out       = 5'd0;
        ex_reg_we_out        = 1'b0;
        ex_wb_sel_out        = `WB_SEL_ALU;

        alu_result_out       = 32'b0;
        store_data_out       = 32'b0;

        ex_ls_en_out         = 1'b0;
        ex_ls_we_out         = 1'b0;
        ex_ls_re_out         = 1'b0;
        ex_ls_size_out       = `MEM_WORD;
        ex_ls_unsigned_out   = 1'b0;

        branch_taken_out     = 1'b0;
        pc_update_en_out     = 1'b0;
        pc_update_out        = 32'b0;

        alu_src1             = 32'b0;
        alu_src2             = 32'b0;
        alu_result           = 32'b0;
        branch_taken         = 1'b0;
        branch_target        = 32'b0;
        jump_target          = 32'b0;

        if (id_ex_valid_in) begin
            // Basic pass-through fields
            ex_valid_out         = 1'b1;
            ex_pc_out            = id_pc_in;
            ex_instr_out         = id_instr_in;

            ex_rd_addr_out       = rd_addr_in;
            ex_reg_we_out        = reg_we_in;
            ex_wb_sel_out        = wb_sel_in;

            ex_ls_en_out         = mem_en_in;
            ex_ls_we_out         = mem_we_in;
            ex_ls_re_out         = mem_re_in;
            ex_ls_size_out       = mem_size_in;
            ex_ls_unsigned_out   = mem_unsigned_in;

            // Store data also needs forwarding.
            store_data_out       = rs2_fwd_data;

            // ALU source selection
            case (alu_src1_sel_in)
                `ALU_SRC1_RS1 : alu_src1 = rs1_fwd_data;
                `ALU_SRC1_PC  : alu_src1 = id_pc_in;
                `ALU_SRC1_ZERO: alu_src1 = 32'b0;
                default       : alu_src1 = 32'b0;
            endcase

            case (alu_src2_sel_in)
                `ALU_SRC2_RS2 : alu_src2 = rs2_fwd_data;
                `ALU_SRC2_IMM : alu_src2 = imm_in;
                `ALU_SRC2_FOUR: alu_src2 = 32'd4;
                default       : alu_src2 = 32'b0;
            endcase

            // ALU core
            case (alu_op_in)
                `ALU_ADD : alu_result = alu_src1 + alu_src2;
                `ALU_SUB : alu_result = alu_src1 - alu_src2;
                `ALU_SLL : alu_result = alu_src1 << alu_src2[4:0];
                `ALU_SLT : alu_result = ($signed(alu_src1) <  $signed(alu_src2)) ? 32'd1 : 32'd0;
                `ALU_SLTU: alu_result = (alu_src1 < alu_src2) ? 32'd1 : 32'd0;
                `ALU_XOR : alu_result = alu_src1 ^ alu_src2;
                `ALU_SRL : alu_result = alu_src1 >> alu_src2[4:0];
                `ALU_SRA : alu_result = $signed(alu_src1) >>> alu_src2[4:0];
                `ALU_OR  : alu_result = alu_src1 | alu_src2;
                `ALU_AND : alu_result = alu_src1 & alu_src2;
                default  : alu_result = 32'b0;
            endcase

            alu_result_out = alu_result;

            // Branch compare must use forwarded operand values.
            if (branch_en_in) begin
                case (branch_type_in)
                    `BRANCH_BEQ : branch_taken = (rs1_fwd_data == rs2_fwd_data);
                    `BRANCH_BNE : branch_taken = (rs1_fwd_data != rs2_fwd_data);
                    `BRANCH_BLT : branch_taken = ($signed(rs1_fwd_data) <  $signed(rs2_fwd_data));
                    `BRANCH_BGE : branch_taken = ($signed(rs1_fwd_data) >= $signed(rs2_fwd_data));
                    `BRANCH_BLTU: branch_taken = (rs1_fwd_data < rs2_fwd_data);
                    `BRANCH_BGEU: branch_taken = (rs1_fwd_data >= rs2_fwd_data);
                    default     : branch_taken = 1'b0;
                endcase
                branch_target = id_pc_in + imm_in;
            end

            if (jump_en_in) begin
                case (jump_type_in)
                    `JUMP_JAL: begin
                        jump_target    = id_pc_in + imm_in;
                        alu_result_out = id_pc_in + 32'd4;
                    end

                    `JUMP_JALR: begin
                        // JALR base register may also need forwarding.
                        jump_target    = (rs1_fwd_data + imm_in) & 32'hFFFF_FFFE;
                        alu_result_out = id_pc_in + 32'd4;
                    end

                    default: begin
                        jump_target = 32'b0;
                    end
                endcase
            end

            branch_taken_out = branch_taken;

            if (jump_en_in) begin
                pc_update_en_out = 1'b1;
                pc_update_out    = jump_target;
            end else if (branch_en_in && branch_taken) begin
                pc_update_en_out = 1'b1;
                pc_update_out    = branch_target;
            end else begin
                pc_update_en_out = 1'b0;
                pc_update_out    = 32'b0;
            end
        end
    end

endmodule

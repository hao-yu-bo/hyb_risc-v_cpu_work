`include "defines.v"

module id_ex_reg (
    input  wire        clk,
    input  wire        rst_n,

    // 流水控制
    input  wire        stall_id_ex,
    input  wire        flush_id_ex,

    // 来自 IDU 的输入
    input  wire        id_valid_in,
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

    // 送往 EXU 的输出
    output reg         ex_valid_out,
    output reg  [31:0] ex_pc_out,
    output reg  [31:0] ex_instr_out,

    output reg  [4:0]  rs1_addr_out,
    output reg  [4:0]  rs2_addr_out,
    output reg  [4:0]  rd_addr_out,

    output reg  [31:0] rs1_data_out,
    output reg  [31:0] rs2_data_out,
    output reg  [31:0] imm_out,

    output reg  [5:0]  alu_op_out,
    output reg  [1:0]  alu_src1_sel_out,
    output reg  [1:0]  alu_src2_sel_out,

    output reg         branch_en_out,
    output reg  [2:0]  branch_type_out,
    output reg         jump_en_out,
    output reg  [2:0]  jump_type_out,

    output reg         mem_en_out,
    output reg         mem_we_out,
    output reg         mem_re_out,
    output reg  [1:0]  mem_size_out,
    output reg         mem_unsigned_out,

    output reg         reg_we_out,
    output reg  [1:0]  wb_sel_out
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ex_valid_out        <= 1'b0;
            ex_pc_out           <= 32'b0;
            ex_instr_out        <= `INST_NOP;

            rs1_addr_out        <= 5'd0;
            rs2_addr_out        <= 5'd0;
            rd_addr_out         <= 5'd0;

            rs1_data_out        <= 32'b0;
            rs2_data_out        <= 32'b0;
            imm_out             <= 32'b0;

            alu_op_out          <= 6'b0;
            alu_src1_sel_out    <= 2'b0;
            alu_src2_sel_out    <= 2'b0;

            branch_en_out       <= 1'b0;
            branch_type_out     <= 3'b0;
            jump_en_out         <= 1'b0;
            jump_type_out       <= 3'b0;

            mem_en_out          <= 1'b0;
            mem_we_out          <= 1'b0;
            mem_re_out          <= 1'b0;
            mem_size_out        <= 2'b10;
            mem_unsigned_out    <= 1'b0;

            reg_we_out          <= 1'b0;
            wb_sel_out          <= 2'b0;
        end
        else if (flush_id_ex) begin
            // 向 EX 级注入 bubble
            ex_valid_out        <= 1'b0;
            ex_pc_out           <= 32'b0;
            ex_instr_out        <= `INST_NOP;

            rs1_addr_out        <= 5'd0;
            rs2_addr_out        <= 5'd0;
            rd_addr_out         <= 5'd0;

            rs1_data_out        <= 32'b0;
            rs2_data_out        <= 32'b0;
            imm_out             <= 32'b0;

            alu_op_out          <= 6'b0;
            alu_src1_sel_out    <= 2'b0;
            alu_src2_sel_out    <= 2'b0;

            branch_en_out       <= 1'b0;
            branch_type_out     <= 3'b0;
            jump_en_out         <= 1'b0;
            jump_type_out       <= 3'b0;

            mem_en_out          <= 1'b0;
            mem_we_out          <= 1'b0;
            mem_re_out          <= 1'b0;
            mem_size_out        <= 2'b10;
            mem_unsigned_out    <= 1'b0;

            reg_we_out          <= 1'b0;
            wb_sel_out          <= 2'b0;
        end
        else if (stall_id_ex) begin
            // 保持当前内容
            ex_valid_out        <= ex_valid_out;
            ex_pc_out           <= ex_pc_out;
            ex_instr_out        <= ex_instr_out;

            rs1_addr_out        <= rs1_addr_out;
            rs2_addr_out        <= rs2_addr_out;
            rd_addr_out         <= rd_addr_out;

            rs1_data_out        <= rs1_data_out;
            rs2_data_out        <= rs2_data_out;
            imm_out             <= imm_out;

            alu_op_out          <= alu_op_out;
            alu_src1_sel_out    <= alu_src1_sel_out;
            alu_src2_sel_out    <= alu_src2_sel_out;

            branch_en_out       <= branch_en_out;
            branch_type_out     <= branch_type_out;
            jump_en_out         <= jump_en_out;
            jump_type_out       <= jump_type_out;

            mem_en_out          <= mem_en_out;
            mem_we_out          <= mem_we_out;
            mem_re_out          <= mem_re_out;
            mem_size_out        <= mem_size_out;
            mem_unsigned_out    <= mem_unsigned_out;

            reg_we_out          <= reg_we_out;
            wb_sel_out          <= wb_sel_out;
        end
        else begin
            // 正常推进
            ex_valid_out        <= id_valid_in;
            ex_pc_out           <= id_pc_in;
            ex_instr_out        <= id_instr_in;

            rs1_addr_out        <= rs1_addr_in;
            rs2_addr_out        <= rs2_addr_in;
            rd_addr_out         <= rd_addr_in;

            rs1_data_out        <= rs1_data_in;
            rs2_data_out        <= rs2_data_in;
            imm_out             <= imm_in;

            alu_op_out          <= alu_op_in;
            alu_src1_sel_out    <= alu_src1_sel_in;
            alu_src2_sel_out    <= alu_src2_sel_in;

            branch_en_out       <= branch_en_in;
            branch_type_out     <= branch_type_in;
            jump_en_out         <= jump_en_in;
            jump_type_out       <= jump_type_in;

            mem_en_out          <= mem_en_in;
            mem_we_out          <= mem_we_in;
            mem_re_out          <= mem_re_in;
            mem_size_out        <= mem_size_in;
            mem_unsigned_out    <= mem_unsigned_in;

            reg_we_out          <= reg_we_in;
            wb_sel_out          <= wb_sel_in;
        end
    end

endmodule
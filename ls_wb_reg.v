`include "defines.v"

module ls_wb_reg (
    //==================================================
    // Global
    //==================================================
    input  wire         clk,
    input  wire         rst_n,

    //==================================================
    // Pipeline control
    //==================================================
    input  wire         stall_i,   // 1: 保持当前 LS/WB 寄存器内容
    input  wire         flush_i,   // 1: 向 WBU 注入 bubble

    //==================================================
    // From LSU
    //==================================================
    input  wire         mem_valid_i,
    input  wire [31:0]  mem_pc_i,
    input  wire [31:0]  mem_instr_i,

    input  wire [4:0]   mem_rd_addr_i,
    input  wire         mem_reg_we_i,
    input  wire [1:0]   mem_wb_sel_i,

    input  wire [31:0]  mem_alu_result_i,
    input  wire [31:0]  mem_load_data_i,

    input  wire         mem_exception_i,

    //==================================================
    // To WBU
    //==================================================
    output reg          wb_valid_o,
    output reg  [31:0]  wb_pc_o,
    output reg  [31:0]  wb_instr_o,

    output reg  [4:0]   wb_rd_addr_o,
    output reg          wb_reg_we_o,
    output reg  [1:0]   wb_wb_sel_o,

    output reg  [31:0]  wb_alu_result_o,
    output reg  [31:0]  wb_load_data_o,

    output reg          wb_exception_o
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // 复位：清空 LS/WB 流水寄存器
            wb_valid_o       <= 1'b0;
            wb_pc_o          <= 32'd0;
            wb_instr_o       <= `INST_NOP;

            wb_rd_addr_o     <= 5'd0;
            wb_reg_we_o      <= 1'b0;
            wb_wb_sel_o      <= `WB_SEL_ALU;

            wb_alu_result_o  <= 32'd0;
            wb_load_data_o   <= 32'd0;

            wb_exception_o   <= 1'b0;
        end
        else if (flush_i) begin
            // flush：向 WBU 注入一个 bubble
            wb_valid_o       <= 1'b0;
            wb_pc_o          <= 32'd0;
            wb_instr_o       <= `INST_NOP;

            wb_rd_addr_o     <= 5'd0;
            wb_reg_we_o      <= 1'b0;
            wb_wb_sel_o      <= `WB_SEL_ALU;

            wb_alu_result_o  <= 32'd0;
            wb_load_data_o   <= 32'd0;

            wb_exception_o   <= 1'b0;
        end
        else if (stall_i) begin
            // stall：保持当前内容
            wb_valid_o       <= wb_valid_o;
            wb_pc_o          <= wb_pc_o;
            wb_instr_o       <= wb_instr_o;

            wb_rd_addr_o     <= wb_rd_addr_o;
            wb_reg_we_o      <= wb_reg_we_o;
            wb_wb_sel_o      <= wb_wb_sel_o;

            wb_alu_result_o  <= wb_alu_result_o;
            wb_load_data_o   <= wb_load_data_o;

            wb_exception_o   <= wb_exception_o;
        end
        else begin
            // 正常推进：锁存 LSU 输出，送给 WBU
            wb_valid_o       <= mem_valid_i;
            wb_pc_o          <= mem_pc_i;
            wb_instr_o       <= mem_instr_i;

            wb_rd_addr_o     <= mem_rd_addr_i;
            wb_reg_we_o      <= mem_reg_we_i;
            wb_wb_sel_o      <= mem_wb_sel_i;

            wb_alu_result_o  <= mem_alu_result_i;
            wb_load_data_o   <= mem_load_data_i;

            wb_exception_o   <= mem_exception_i;
        end
    end

endmodule
`include "defines.v"

module ex_ls_reg (
    //==================================================
    // Global
    //==================================================
    input  wire         clk,
    input  wire         rst_n,

    //==================================================
    // Pipeline control
    //==================================================
    input  wire         stall_i,   // 1: 保持当前 EX/LS 寄存器内容
    input  wire         flush_i,   // 1: 向 LSU 注入 bubble

    //==================================================
    // From EXU
    //==================================================
    input  wire         ex_valid_i,
    input  wire [31:0]  ex_pc_i,
    input  wire [31:0]  ex_instr_i,

    input  wire [4:0]   ex_rd_addr_i,
    input  wire         ex_reg_we_i,
    input  wire [1:0]   ex_wb_sel_i,

    input  wire [31:0]  ex_alu_result_i,
    input  wire [31:0]  ex_store_data_i,

    input  wire         ex_ls_en_i,
    input  wire         ex_ls_we_i,
    input  wire         ex_ls_re_i,
    input  wire [1:0]   ex_ls_size_i,
    input  wire         ex_ls_unsigned_i,

    //==================================================
    // To LSU
    //==================================================
    output reg          exls_valid_o,
    output reg  [31:0]  exls_pc_o,
    output reg  [31:0]  exls_instr_o,

    output reg  [4:0]   exls_rd_addr_o,
    output reg          exls_reg_we_o,
    output reg  [1:0]   exls_wb_sel_o,

    output reg  [31:0]  exls_alu_result_o,
    output reg  [31:0]  exls_store_data_o,

    output reg          exls_mem_en_o,
    output reg          exls_mem_we_o,
    output reg          exls_mem_re_o,
    output reg  [1:0]   exls_mem_size_o,
    output reg          exls_mem_unsigned_o
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // 复位：清空 EX/LS 流水寄存器
            exls_valid_o         <= 1'b0;
            exls_pc_o            <= 32'd0;
            exls_instr_o         <= `INST_NOP;

            exls_rd_addr_o       <= 5'd0;
            exls_reg_we_o        <= 1'b0;
            exls_wb_sel_o        <= `WB_SEL_ALU;

            exls_alu_result_o    <= 32'd0;
            exls_store_data_o    <= 32'd0;

            exls_mem_en_o        <= 1'b0;
            exls_mem_we_o        <= 1'b0;
            exls_mem_re_o        <= 1'b0;
            exls_mem_size_o      <= `MEM_WORD;
            exls_mem_unsigned_o  <= 1'b0;
        end
        else if (flush_i) begin
            // flush：注入一个 bubble 到 LSU
            exls_valid_o         <= 1'b0;
            exls_pc_o            <= 32'd0;
            exls_instr_o         <= `INST_NOP;

            exls_rd_addr_o       <= 5'd0;
            exls_reg_we_o        <= 1'b0;
            exls_wb_sel_o        <= `WB_SEL_ALU;

            exls_alu_result_o    <= 32'd0;
            exls_store_data_o    <= 32'd0;

            exls_mem_en_o        <= 1'b0;
            exls_mem_we_o        <= 1'b0;
            exls_mem_re_o        <= 1'b0;
            exls_mem_size_o      <= `MEM_WORD;
            exls_mem_unsigned_o  <= 1'b0;
        end
        else if (stall_i) begin
            // stall：保持当前内容，不更新
            exls_valid_o         <= exls_valid_o;
            exls_pc_o            <= exls_pc_o;
            exls_instr_o         <= exls_instr_o;

            exls_rd_addr_o       <= exls_rd_addr_o;
            exls_reg_we_o        <= exls_reg_we_o;
            exls_wb_sel_o        <= exls_wb_sel_o;

            exls_alu_result_o    <= exls_alu_result_o;
            exls_store_data_o    <= exls_store_data_o;

            exls_mem_en_o        <= exls_mem_en_o;
            exls_mem_we_o        <= exls_mem_we_o;
            exls_mem_re_o        <= exls_mem_re_o;
            exls_mem_size_o      <= exls_mem_size_o;
            exls_mem_unsigned_o  <= exls_mem_unsigned_o;
        end
        else begin
            // 正常推进：锁存 EXU 输出，送给 LSU
            exls_valid_o         <= ex_valid_i;
            exls_pc_o            <= ex_pc_i;
            exls_instr_o         <= ex_instr_i;

            exls_rd_addr_o       <= ex_rd_addr_i;
            exls_reg_we_o        <= ex_reg_we_i;
            exls_wb_sel_o        <= ex_wb_sel_i;

            exls_alu_result_o    <= ex_alu_result_i;
            exls_store_data_o    <= ex_store_data_i;

            exls_mem_en_o        <= ex_ls_en_i;
            exls_mem_we_o        <= ex_ls_we_i;
            exls_mem_re_o        <= ex_ls_re_i;
            exls_mem_size_o      <= ex_ls_size_i;
            exls_mem_unsigned_o  <= ex_ls_unsigned_i;
        end
    end

endmodule
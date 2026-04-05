`include "defines.v"

module if_id_reg (
    input  wire        clk,
    input  wire        rst_n,

    // 流水控制信号
    input  wire        stall_if_id,   // 1：保持当前 IF/ID 寄存器内容不变
    input  wire        flush_if_id,   // 1：向 ID 级注入一条 bubble（NOP）

    // 来自 IFU 的输入
    input  wire        if_valid_in,
    input  wire [31:0] if_pc_in,
    input  wire [31:0] if_instr_in,

    // 送往 IDU 的输出
    output reg         id_valid_out,
    output reg  [31:0] id_pc_out,
    output reg  [31:0] id_instr_out
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            id_valid_out <= 1'b0;
            id_pc_out    <= 32'b0;
            id_instr_out <= `INST_NOP;
        end
        else if (flush_if_id) begin
            // flush 优先级高于 stall
            id_valid_out <= 1'b0;
            id_pc_out    <= 32'b0;
            id_instr_out <= `INST_NOP;
        end
        else if (stall_if_id) begin
            // 保持当前寄存器内容
            id_valid_out <= id_valid_out;
            id_pc_out    <= id_pc_out;
            id_instr_out <= id_instr_out;
        end
        else if (if_valid_in) begin
            // 正常推进一条新的有效指令
            id_valid_out <= 1'b1;
            id_pc_out    <= if_pc_in;
            id_instr_out <= if_instr_in;
        end
        else begin
            // IFU 当前没有新指令可推进时，向 ID 级明确送出 bubble
            id_valid_out <= 1'b0;
            id_pc_out    <= 32'b0;
            id_instr_out <= `INST_NOP;
        end
    end

endmodule

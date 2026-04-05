`include "defines.v"

module ifu (
    input         clk,
    input         rst_n,

    // PC 更新控制
    input  [31:0] pc_update,
    input         pc_update_en,
    input         stall_if,
    input         flush_if,

    // 对后级输出：这里输出的是“已经成功取回、等待送入 IF/ID 的那条指令”
    output [31:0] if_pc_out,
    output [31:0] if_instr_out,
    output        if_valid_out,

    // ========== AXI Master 读接口 ==========
    input         m_axi_arready,
    output [31:0] m_axi_araddr,
    output        m_axi_arvalid,

    input  [31:0] m_axi_rdata,
    input         m_axi_rvalid,
    input  [1:0]  m_axi_rresp,
    output        m_axi_rready
);

    // ------------------------------------------------------------
    // 设计语义（本版）
    // 1) flush_if      : 只清空当前 IFU 输出缓冲，不改变 PC 流向
    // 2) pc_update_en  : 执行真正的 PC 重定向，并丢弃旧路径在途返回
    // 3) 单 outstanding 读请求
    // 4) if_pc_out / if_instr_out / if_valid_out 为一组输出缓冲
    // ------------------------------------------------------------

    reg [31:0] pc_next_reg;       // 下一次准备发起取指的 PC
    reg [31:0] araddr_reg;        // 当前 AR 通道上锁存的地址
    reg        arvalid_reg;       // 当前 ARVALID
    reg        outstanding_reg;   // 是否存在 1 笔已发出、等待 R 返回的请求
    reg [31:0] req_pc_reg;        // 当前 outstanding 请求对应的 PC

    reg [31:0] if_pc_reg;         // 输出给后级的 PC（与 instr_reg 配对）
    reg [31:0] instr_reg;         // 输出给后级的指令
    reg        if_valid_reg;      // 输出缓冲当前是否有效

    reg        drop_resp_reg;     // 标记：下一笔返回数据需要被丢弃

    reg [31:0] pc_next_n;
    reg [31:0] araddr_n;
    reg        arvalid_n;
    reg        outstanding_n;
    reg [31:0] req_pc_n;

    reg [31:0] if_pc_n;
    reg [31:0] instr_n;
    reg        if_valid_n;

    reg        drop_resp_n;

    wire ar_hs;
    wire r_hs;
    wire if_consume;

    // AR 握手：当前拍 ARVALID/ARREADY 同时为 1
    assign ar_hs = arvalid_reg & m_axi_arready;

    // R 握手：只有 outstanding 存在时才认为是合法返回
    // stall_if=1 时，默认不接收新返回；但若 drop_resp_reg=1，允许把旧返回吞掉并丢弃。
    assign m_axi_rready = rst_n & (~stall_if | drop_resp_reg);
    assign r_hs         = outstanding_reg & m_axi_rvalid & m_axi_rready;

    // IF/ID 在本拍会消费当前输出缓冲中的有效指令。
    // 这里沿用现有 stall_if 作为“后级暂不接收”的控制。
    assign if_consume   = if_valid_reg & (~stall_if);

    // ------------------------------------------------------------
    // Next-state 组合逻辑
    // ------------------------------------------------------------
    always @(*) begin
        // 默认保持
        pc_next_n     = pc_next_reg;
        araddr_n      = araddr_reg;
        arvalid_n     = arvalid_reg;
        outstanding_n = outstanding_reg;
        req_pc_n      = req_pc_reg;

        if_pc_n       = if_pc_reg;
        instr_n       = instr_reg;
        if_valid_n    = if_valid_reg;

        drop_resp_n   = drop_resp_reg;

        // 0) 先处理“当前输出缓冲被后级消费”
        //    注意：这里只清 valid，不改 payload，便于波形观察。
        if (if_consume) begin
            if_valid_n = 1'b0;
        end

        // 1) 处理本拍已经发生的 AR 握手
        if (ar_hs) begin
            arvalid_n     = 1'b0;
            outstanding_n = 1'b1;
            req_pc_n      = araddr_reg;
            pc_next_n     = araddr_reg + 32'd4;
        end

        // 2) 处理本拍已经发生的 R 握手
        if (r_hs) begin
            outstanding_n = 1'b0;
            if (drop_resp_reg) begin
                // 旧路径返回：只吞掉，不更新输出
                drop_resp_n = 1'b0;
            end else begin
                if_pc_n    = req_pc_reg;
                if_valid_n = 1'b1;
                if (m_axi_rresp == 2'b00)
                    instr_n = m_axi_rdata;
                else
                    instr_n = `INST_NOP;
            end
        end

        // 3) flush_if：只清空当前输出缓冲，不改变 PC 流
        if (flush_if) begin
            if_valid_n = 1'b0;
            instr_n    = `INST_NOP;
        end

        // 4) pc_update_en：真正的重定向，切换 PC，并丢弃旧路径在途返回
        if (pc_update_en) begin
            pc_next_n  = pc_update;
            if_valid_n = 1'b0;
            instr_n    = `INST_NOP;

            // 只要当前还存在旧请求（未握手 AR 或已 outstanding 的 R），
            // 就把未来那一笔返回标记为丢弃。
            if (arvalid_n | outstanding_n) begin
                drop_resp_n = 1'b1;
            end else begin
                // 当前没有旧请求在路上，可以直接启动新取指
                if (!stall_if) begin
                    araddr_n  = pc_update;
                    arvalid_n = 1'b1;
                end else begin
                    arvalid_n = 1'b0;
                end
            end
        end
        else begin
            // 5) 正常情况下：当没有待握手 AR、也没有 outstanding R 时，发起下一笔取指
            if (!stall_if && !arvalid_n && !outstanding_n) begin
                araddr_n  = pc_next_n;
                arvalid_n = 1'b1;
            end
        end
    end

    // ------------------------------------------------------------
    // 时序寄存器
    // ------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pc_next_reg     <= 32'h0000_0000;
            araddr_reg      <= 32'h0000_0000;
            arvalid_reg     <= 1'b0;
            outstanding_reg <= 1'b0;
            req_pc_reg      <= 32'h0000_0000;

            if_pc_reg       <= 32'h0000_0000;
            instr_reg       <= `INST_NOP;
            if_valid_reg    <= 1'b0;

            drop_resp_reg   <= 1'b0;
        end else begin
            pc_next_reg     <= pc_next_n;
            araddr_reg      <= araddr_n;
            arvalid_reg     <= arvalid_n;
            outstanding_reg <= outstanding_n;
            req_pc_reg      <= req_pc_n;

            if_pc_reg       <= if_pc_n;
            instr_reg       <= instr_n;
            if_valid_reg    <= if_valid_n;

            drop_resp_reg   <= drop_resp_n;
        end
    end

    assign if_pc_out     = if_pc_reg;
    assign if_instr_out  = instr_reg;
    assign if_valid_out  = if_valid_reg;
    assign m_axi_araddr  = araddr_reg;
    assign m_axi_arvalid = arvalid_reg;

endmodule

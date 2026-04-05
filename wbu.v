module wbu (

    //==================================================
    // From LS/WB pipeline reg
    //==================================================
    input  wire         wb_valid_i,
    input  wire [31:0]  wb_pc_i,
    input  wire [31:0]  wb_instr_i,

    input  wire [4:0]   wb_rd_addr_i,
    input  wire         wb_reg_we_i,
    input  wire [1:0]   wb_wb_sel_i,

    input  wire [31:0]  wb_alu_result_i,
    input  wire [31:0]  wb_load_data_i,

    input  wire         wb_exception_i,

    //==================================================
    // To RegFile
    //==================================================
    output reg          rf_we_o,
    output reg  [4:0]   rf_waddr_o,
    output reg  [31:0]  rf_wdata_o,

    //==================================================
    // Optional: commit/debug outputs
    //==================================================
    output reg          wb_commit_valid_o,
    output reg  [31:0]  wb_commit_pc_o,
    output reg  [31:0]  wb_commit_instr_o,
    output reg          wb_commit_exception_o
);

    //==================================================
    // Local params: write-back select
    //==================================================
    localparam [1:0] WB_SEL_ALU  = 2'b00;
    localparam [1:0] WB_SEL_MEM  = 2'b01;
    localparam [1:0] WB_SEL_PC4  = 2'b10;
    localparam [1:0] WB_SEL_RSVD = 2'b11;

    //==================================================
    // Internal selected write-back data
    //==================================================
    reg [31:0] wb_data;

    // 写回数据选择
    always @(*) begin
        case (wb_wb_sel_i)
            WB_SEL_ALU:  wb_data = wb_alu_result_i;
            WB_SEL_MEM:  wb_data = wb_load_data_i;
            WB_SEL_PC4:  wb_data = wb_pc_i + 32'd4;
            default:     wb_data = 32'd0;
        endcase
    end

    // 输出到寄存器堆 + 调试/提交信息
    always @(*) begin
        // 默认值
        rf_we_o                = 1'b0;
        rf_waddr_o             = wb_rd_addr_i;
        rf_wdata_o             = wb_data;

        wb_commit_valid_o      = wb_valid_i;
        wb_commit_pc_o         = wb_pc_i;
        wb_commit_instr_o      = wb_instr_i;
        wb_commit_exception_o  = wb_exception_i;

        // 真正允许写回的条件：
        // 1) 当前 WB 级有效
        // 2) 指令本身允许写寄存器
        // 3) 没有异常
        // 4) 目标寄存器不是 x0
        // 5) wb_sel 合法
        if (wb_valid_i &&
            wb_reg_we_i &&
            !wb_exception_i &&
            (wb_rd_addr_i != 5'd0)) begin

            case (wb_wb_sel_i)
                WB_SEL_ALU,
                WB_SEL_MEM,
                WB_SEL_PC4: begin
                    rf_we_o = 1'b1;
                end

                default: begin
                    rf_we_o = 1'b0;
                end
            endcase
        end
    end

endmodule
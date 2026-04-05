module lsu (

    //==================================================
    // Global
    //==================================================
    input  wire         clk,
    input  wire         rst_n,

    //==================================================
    // From EX/LS pipeline reg
    //==================================================
    input  wire         exls_valid_i,
    input  wire [31:0]  exls_pc_i,
    input  wire [31:0]  exls_instr_i,

    input  wire [4:0]   exls_rd_addr_i,
    input  wire         exls_reg_we_i,
    input  wire [1:0]   exls_wb_sel_i,

    input  wire [31:0]  exls_alu_result_i,   // 非访存时为ALU结果；访存时为有效地址
    input  wire [31:0]  exls_store_data_i,   // store待写数据

    input  wire         exls_mem_en_i,
    input  wire         exls_mem_we_i,
    input  wire         exls_mem_re_i,
    input  wire [1:0]   exls_mem_size_i,     // 00=byte, 01=half, 10=word, 11=illegal
    input  wire         exls_mem_unsigned_i, // load: 1=zero extend, 0=sign extend

    //==================================================
    // To LS/WB pipeline reg
    //==================================================
    output reg          mem_valid_o,
    output reg  [31:0]  mem_pc_o,
    output reg  [31:0]  mem_instr_o,

    output reg  [4:0]   mem_rd_addr_o,
    output reg          mem_reg_we_o,
    output reg  [1:0]   mem_wb_sel_o,

    output reg  [31:0]  mem_alu_result_o,    // 直通 EX 阶段主结果
    output reg  [31:0]  mem_load_data_o,     // 仅 load 时有效

    output reg          mem_exception_o,

    //==================================================
    // Pipeline control
    //==================================================
    output wire         lsu_stall_req_o,
    output wire         lsu_busy_o,

    //==================================================
    // AXI4-Lite Master Interface
    //==================================================

    // Write address channel
    output reg  [31:0]  M_AXI_AWADDR,
    output reg  [2:0]   M_AXI_AWPROT,
    output reg          M_AXI_AWVALID,
    input  wire         M_AXI_AWREADY,

    // Write data channel
    output reg  [31:0]  M_AXI_WDATA,
    output reg  [3:0]   M_AXI_WSTRB,
    output reg          M_AXI_WVALID,
    input  wire         M_AXI_WREADY,

    // Write response channel
    input  wire [1:0]   M_AXI_BRESP,
    input  wire         M_AXI_BVALID,
    output reg          M_AXI_BREADY,

    // Read address channel
    output reg  [31:0]  M_AXI_ARADDR,
    output reg  [2:0]   M_AXI_ARPROT,
    output reg          M_AXI_ARVALID,
    input  wire         M_AXI_ARREADY,

    // Read data channel
    input  wire [31:0]  M_AXI_RDATA,
    input  wire [1:0]   M_AXI_RRESP,
    input  wire         M_AXI_RVALID,
    output reg          M_AXI_RREADY
);

    //==================================================
    // State
    //==================================================
    localparam [2:0] ST_IDLE    = 3'd0;
    localparam [2:0] ST_RD_ADDR = 3'd1;
    localparam [2:0] ST_RD_DATA = 3'd2;
    localparam [2:0] ST_WR_REQ  = 3'd3;
    localparam [2:0] ST_WR_RESP = 3'd4;

    reg [2:0] state;

    //==================================================
    // Latched request info
    //==================================================
    reg         req_valid_r;
    reg [31:0]  req_pc_r;
    reg [31:0]  req_instr_r;

    reg [4:0]   req_rd_addr_r;
    reg         req_reg_we_r;
    reg [1:0]   req_wb_sel_r;

    reg [31:0]  req_alu_result_r;
    reg [31:0]  req_store_data_r;

    reg         req_mem_en_r;
    reg         req_mem_we_r;
    reg         req_mem_re_r;
    reg [1:0]   req_mem_size_r;
    reg         req_mem_unsigned_r;

    //==================================================
    // Decode
    //==================================================
    wire exls_is_non_mem   = exls_valid_i && !exls_mem_en_i;
    wire exls_is_load      = exls_valid_i &&  exls_mem_en_i &&  exls_mem_re_i && !exls_mem_we_i;
    wire exls_is_store     = exls_valid_i &&  exls_mem_en_i &&  exls_mem_we_i && !exls_mem_re_i;
    wire exls_mem_ctrl_err = exls_valid_i &&  exls_mem_en_i && (exls_mem_re_i == exls_mem_we_i);
    wire exls_size_err     = exls_valid_i &&  exls_mem_en_i && (exls_mem_size_i == 2'b11);

    wire exls_word_misalign = (exls_mem_size_i == 2'b10) && (|exls_alu_result_i[1:0]);
    wire exls_half_misalign = (exls_mem_size_i == 2'b01) && ( exls_alu_result_i[0]);
    wire exls_misalign      = exls_word_misalign || exls_half_misalign;

    wire exls_mem_req_illegal = exls_mem_ctrl_err || exls_size_err || exls_misalign;

    wire [31:0] exls_aligned_addr = {exls_alu_result_i[31:2], 2'b00};

    assign lsu_busy_o = (state != ST_IDLE);

    // 只对真正需要发AXI事务的访存请求发stall
    assign lsu_stall_req_o = (state != ST_IDLE);
                            //  ((state == ST_IDLE) && exls_valid_i && exls_mem_en_i && !exls_mem_req_illegal);

    //==================================================
    // Helpers
    //==================================================
    function [3:0] gen_wstrb;
        input [1:0] size;
        input [1:0] addr_lsb;
        begin
            case (size)
                2'b00: begin
                    case (addr_lsb)
                        2'b00: gen_wstrb = 4'b0001;
                        2'b01: gen_wstrb = 4'b0010;
                        2'b10: gen_wstrb = 4'b0100;
                        2'b11: gen_wstrb = 4'b1000;
                        default: gen_wstrb = 4'b0000;
                    endcase
                end
                2'b01: begin
                    case (addr_lsb[1])
                        1'b0:   gen_wstrb = 4'b0011; // addr[1:0]=00
                        1'b1:   gen_wstrb = 4'b1100; // addr[1:0]=10
                        default: gen_wstrb = 4'b0000;
                    endcase
                end
                2'b10: gen_wstrb = 4'b1111;
                default: gen_wstrb = 4'b0000;
            endcase
        end
    endfunction

    function [31:0] gen_wdata;
        input [31:0] data_in;
        input [1:0]  size;
        input [1:0]  addr_lsb;
        begin
            case (size)
                2'b00: begin
                    case (addr_lsb)
                        2'b00: gen_wdata = {24'b0, data_in[7:0]};
                        2'b01: gen_wdata = {16'b0, data_in[7:0], 8'b0};
                        2'b10: gen_wdata = {8'b0,  data_in[7:0], 16'b0};
                        2'b11: gen_wdata = {data_in[7:0], 24'b0};
                        default: gen_wdata = 32'b0;
                    endcase
                end
                2'b01: begin
                    case (addr_lsb[1])
                        1'b0:   gen_wdata = {16'b0, data_in[15:0]};
                        1'b1:   gen_wdata = {data_in[15:0], 16'b0};
                        default: gen_wdata = 32'b0;
                    endcase
                end
                2'b10: gen_wdata = data_in;
                default: gen_wdata = 32'b0;
            endcase
        end
    endfunction

    function [31:0] extract_load_data;
        input [31:0] rdata;
        input [1:0]  size;
        input        is_unsigned;
        input [1:0]  addr_lsb;
        reg   [7:0]  b;
        reg   [15:0] h;
        begin
            case (size)
                2'b00: begin
                    case (addr_lsb)
                        2'b00: b = rdata[7:0];
                        2'b01: b = rdata[15:8];
                        2'b10: b = rdata[23:16];
                        2'b11: b = rdata[31:24];
                        default: b = 8'b0;
                    endcase

                    if (is_unsigned)
                        extract_load_data = {24'b0, b};
                    else
                        extract_load_data = {{24{b[7]}}, b};
                end

                2'b01: begin
                    case (addr_lsb[1])
                        1'b0:   h = rdata[15:0];
                        1'b1:   h = rdata[31:16];
                        default: h = 16'b0;
                    endcase

                    if (is_unsigned)
                        extract_load_data = {16'b0, h};
                    else
                        extract_load_data = {{16{h[15]}}, h};
                end

                2'b10: begin
                    extract_load_data = rdata;
                end

                default: begin
                    extract_load_data = 32'b0;
                end
            endcase
        end
    endfunction

    //==================================================
    // Main FSM
    //==================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state               <= ST_IDLE;

            mem_valid_o         <= 1'b0;
            mem_pc_o            <= 32'd0;
            mem_instr_o         <= 32'd0;
            mem_rd_addr_o       <= 5'd0;
            mem_reg_we_o        <= 1'b0;
            mem_wb_sel_o        <= 2'd0;
            mem_alu_result_o    <= 32'd0;
            mem_load_data_o     <= 32'd0;
            mem_exception_o     <= 1'b0;

            req_valid_r         <= 1'b0;
            req_pc_r            <= 32'd0;
            req_instr_r         <= 32'd0;
            req_rd_addr_r       <= 5'd0;
            req_reg_we_r        <= 1'b0;
            req_wb_sel_r        <= 2'd0;
            req_alu_result_r    <= 32'd0;
            req_store_data_r    <= 32'd0;
            req_mem_en_r        <= 1'b0;
            req_mem_we_r        <= 1'b0;
            req_mem_re_r        <= 1'b0;
            req_mem_size_r      <= 2'd0;
            req_mem_unsigned_r  <= 1'b0;

            M_AXI_AWADDR        <= 32'd0;
            M_AXI_AWPROT        <= 3'b000;
            M_AXI_AWVALID       <= 1'b0;

            M_AXI_WDATA         <= 32'd0;
            M_AXI_WSTRB         <= 4'b0000;
            M_AXI_WVALID        <= 1'b0;

            M_AXI_BREADY        <= 1'b0;

            M_AXI_ARADDR        <= 32'd0;
            M_AXI_ARPROT        <= 3'b000;
            M_AXI_ARVALID       <= 1'b0;

            M_AXI_RREADY        <= 1'b0;
        end
        else begin
            // 默认：输出 valid/exc 为单拍脉冲
            mem_valid_o     <= 1'b0;
            mem_exception_o <= 1'b0;

            case (state)

                //==============================================
                // IDLE
                //==============================================
                ST_IDLE: begin
                    M_AXI_AWVALID <= 1'b0;
                    M_AXI_WVALID  <= 1'b0;
                    M_AXI_BREADY  <= 1'b0;
                    M_AXI_ARVALID <= 1'b0;
                    M_AXI_RREADY  <= 1'b0;

                    // 非访存：直通
                    if (exls_is_non_mem) begin
                        mem_valid_o       <= 1'b1;
                        mem_pc_o          <= exls_pc_i;
                        mem_instr_o       <= exls_instr_i;
                        mem_rd_addr_o     <= exls_rd_addr_i;
                        mem_reg_we_o      <= exls_reg_we_i;
                        mem_wb_sel_o      <= exls_wb_sel_i;
                        mem_alu_result_o  <= exls_alu_result_i;
                        mem_load_data_o   <= 32'd0;
                        mem_exception_o   <= 1'b0;
                    end
                    // 访存但控制/大小/对齐非法：直接报异常，不发AXI
                    else if (exls_valid_i && exls_mem_en_i && exls_mem_req_illegal) begin
                        mem_valid_o       <= 1'b1;
                        mem_pc_o          <= exls_pc_i;
                        mem_instr_o       <= exls_instr_i;
                        mem_rd_addr_o     <= exls_rd_addr_i;
                        mem_reg_we_o      <= 1'b0;
                        mem_wb_sel_o      <= exls_wb_sel_i;
                        mem_alu_result_o  <= exls_alu_result_i;
                        mem_load_data_o   <= 32'd0;
                        mem_exception_o   <= 1'b1;
                    end
                    // 合法 load/store：锁存请求并发AXI
                    else if (exls_is_load || exls_is_store) begin
                        req_valid_r        <= exls_valid_i;
                        req_pc_r           <= exls_pc_i;
                        req_instr_r        <= exls_instr_i;
                        req_rd_addr_r      <= exls_rd_addr_i;
                        req_reg_we_r       <= exls_reg_we_i;
                        req_wb_sel_r       <= exls_wb_sel_i;
                        req_alu_result_r   <= exls_alu_result_i;
                        req_store_data_r   <= exls_store_data_i;
                        req_mem_en_r       <= exls_mem_en_i;
                        req_mem_we_r       <= exls_mem_we_i;
                        req_mem_re_r       <= exls_mem_re_i;
                        req_mem_size_r     <= exls_mem_size_i;
                        req_mem_unsigned_r <= exls_mem_unsigned_i;

                        if (exls_is_load) begin
                            M_AXI_ARADDR  <= exls_aligned_addr;
                            M_AXI_ARPROT  <= 3'b000;
                            M_AXI_ARVALID <= 1'b1;
                            state         <= ST_RD_ADDR;
                        end
                        else begin
                            M_AXI_AWADDR  <= exls_aligned_addr;
                            M_AXI_AWPROT  <= 3'b000;
                            M_AXI_AWVALID <= 1'b1;

                            M_AXI_WDATA   <= gen_wdata(exls_store_data_i, exls_mem_size_i, exls_alu_result_i[1:0]);
                            M_AXI_WSTRB   <= gen_wstrb(exls_mem_size_i, exls_alu_result_i[1:0]);
                            M_AXI_WVALID  <= 1'b1;

                            state         <= ST_WR_REQ;
                        end
                    end
                end

                //==============================================
                // READ ADDRESS
                //==============================================
                ST_RD_ADDR: begin
                    if (M_AXI_ARVALID && M_AXI_ARREADY) begin
                        M_AXI_ARVALID <= 1'b0;
                        M_AXI_RREADY  <= 1'b1;
                        state         <= ST_RD_DATA;
                    end
                end

                //==============================================
                // READ DATA
                //==============================================
                ST_RD_DATA: begin
                    if (M_AXI_RVALID && M_AXI_RREADY) begin
                        M_AXI_RREADY     <= 1'b0;

                        mem_valid_o      <= 1'b1;
                        mem_pc_o         <= req_pc_r;
                        mem_instr_o      <= req_instr_r;
                        mem_rd_addr_o    <= req_rd_addr_r;
                        mem_reg_we_o     <= req_reg_we_r & (M_AXI_RRESP == 2'b00);
                        mem_wb_sel_o     <= req_wb_sel_r;
                        mem_alu_result_o <= req_alu_result_r;
                        mem_load_data_o  <= extract_load_data(
                                                M_AXI_RDATA,
                                                req_mem_size_r,
                                                req_mem_unsigned_r,
                                                req_alu_result_r[1:0]
                                             );
                        mem_exception_o  <= (M_AXI_RRESP != 2'b00);

                        state            <= ST_IDLE;
                    end
                end

                //==============================================
                // WRITE ADDRESS + WRITE DATA
                //==============================================
                ST_WR_REQ: begin
                    if (M_AXI_AWVALID && M_AXI_AWREADY)
                        M_AXI_AWVALID <= 1'b0;

                    if (M_AXI_WVALID && M_AXI_WREADY)
                        M_AXI_WVALID  <= 1'b0;

                    if ((!M_AXI_AWVALID || M_AXI_AWREADY) &&
                        (!M_AXI_WVALID  || M_AXI_WREADY)) begin
                        M_AXI_BREADY <= 1'b1;
                        state        <= ST_WR_RESP;
                    end
                end

                //==============================================
                // WRITE RESPONSE
                //==============================================
                ST_WR_RESP: begin
                    if (M_AXI_BVALID && M_AXI_BREADY) begin
                        M_AXI_BREADY     <= 1'b0;

                        mem_valid_o      <= 1'b1;
                        mem_pc_o         <= req_pc_r;
                        mem_instr_o      <= req_instr_r;
                        mem_rd_addr_o    <= req_rd_addr_r;
                        mem_reg_we_o     <= 1'b0;  // store 不写回
                        mem_wb_sel_o     <= req_wb_sel_r;
                        mem_alu_result_o <= req_alu_result_r;
                        mem_load_data_o  <= 32'd0;
                        mem_exception_o  <= (M_AXI_BRESP != 2'b00);

                        state            <= ST_IDLE;
                    end
                end

                default: begin
                    state <= ST_IDLE;
                end
            endcase
        end
    end

endmodule
module hazard_unit (
    // ============================================================
    // ID stage info (current consumer for load-use detection)
    // ============================================================
    input  wire        id_valid_i,
    input  wire [4:0]  id_rs1_addr_i,
    input  wire [4:0]  id_rs2_addr_i,
    input  wire        id_rs1_used_i,
    input  wire        id_rs2_used_i,

    // ============================================================
    // EX stage info (previous producer, from ID/EX outputs)
    // Used for load-use stall detection.
    // ============================================================
    input  wire        ex_valid_i,
    input  wire [4:0]  ex_rd_addr_i,
    input  wire        ex_mem_re_i,

    // ============================================================
    // EX stage current source registers (current consumer for
    // forwarding selection)
    // ============================================================
    input  wire [4:0]  ex_rs1_addr_i,
    input  wire [4:0]  ex_rs2_addr_i,

    // ============================================================
    // EX/LS stage producer info
    // Note: load data is NOT ready in EX/LS, so exls_mem_re_i must be
    // checked before allowing EX/LS forwarding.
    // ============================================================
    input  wire        exls_valid_i,
    input  wire [4:0]  exls_rd_addr_i,
    input  wire        exls_reg_we_i,
    input  wire        exls_mem_re_i,

    // ============================================================
    // LS/WB stage producer info
    // ============================================================
    input  wire        lswb_valid_i,
    input  wire [4:0]  lswb_rd_addr_i,
    input  wire        lswb_reg_we_i,

    // ============================================================
    // Hazard outputs
    // forward sel encoding:
    //   2'b00 : use original ID/EX value
    //   2'b01 : forward from EX/LS
    //   2'b10 : forward from LS/WB
    // ============================================================
    output wire        load_use_stall_o,
    output reg  [1:0]  forward_a_sel_o,
    output reg  [1:0]  forward_b_sel_o
);

    // ------------------------------------------------------------
    // Load-use detection
    // ------------------------------------------------------------
    wire rs1_hazard;
    wire rs2_hazard;

    assign rs1_hazard = id_rs1_used_i && (id_rs1_addr_i == ex_rd_addr_i);
    assign rs2_hazard = id_rs2_used_i && (id_rs2_addr_i == ex_rd_addr_i);

    assign load_use_stall_o = id_valid_i &&
                              ex_valid_i &&
                              ex_mem_re_i &&
                              (ex_rd_addr_i != 5'd0) &&
                              (rs1_hazard || rs2_hazard);

    // ------------------------------------------------------------
    // Forwarding selection for current EX stage operands
    // Priority: EX/LS > LS/WB
    // EX/LS load cannot forward because it only has the address,
    // not the returned load data.
    // ------------------------------------------------------------
    always @(*) begin
        // A path (rs1)
        if (exls_valid_i && exls_reg_we_i && !exls_mem_re_i &&
            (exls_rd_addr_i != 5'd0) &&
            (exls_rd_addr_i == ex_rs1_addr_i)) begin
            forward_a_sel_o = 2'b01;
        end else if (lswb_valid_i && lswb_reg_we_i &&
                     (lswb_rd_addr_i != 5'd0) &&
                     (lswb_rd_addr_i == ex_rs1_addr_i)) begin
            forward_a_sel_o = 2'b10;
        end else begin
            forward_a_sel_o = 2'b00;
        end

        // B path (rs2)
        if (exls_valid_i && exls_reg_we_i && !exls_mem_re_i &&
            (exls_rd_addr_i != 5'd0) &&
            (exls_rd_addr_i == ex_rs2_addr_i)) begin
            forward_b_sel_o = 2'b01;
        end else if (lswb_valid_i && lswb_reg_we_i &&
                     (lswb_rd_addr_i != 5'd0) &&
                     (lswb_rd_addr_i == ex_rs2_addr_i)) begin
            forward_b_sel_o = 2'b10;
        end else begin
            forward_b_sel_o = 2'b00;
        end
    end

endmodule

// I type inst
`define INST_TYPE_I 7'b0010011
`define INST_ADDI   3'b000
`define INST_SLTI   3'b010
`define INST_SLTIU  3'b011
`define INST_XORI   3'b100
`define INST_ORI    3'b110
`define INST_ANDI   3'b111
`define INST_SLLI   3'b001
`define INST_SRI    3'b101

// L type inst
`define INST_TYPE_L 7'b0000011
`define INST_LB     3'b000
`define INST_LH     3'b001
`define INST_LW     3'b010
`define INST_LBU    3'b100
`define INST_LHU    3'b101

// S type inst
`define INST_TYPE_S 7'b0100011
`define INST_SB     3'b000
`define INST_SH     3'b001
`define INST_SW     3'b010

// R and M type inst
`define INST_TYPE_R_M 7'b0110011
// R type inst
`define INST_ADD_SUB 3'b000
`define INST_SLL    3'b001
`define INST_SLT    3'b010
`define INST_SLTU   3'b011
`define INST_XOR    3'b100
`define INST_SR     3'b101
`define INST_OR     3'b110
`define INST_AND    3'b111
// M type inst
`define INST_MUL    3'b000
`define INST_MULH   3'b001
`define INST_MULHSU 3'b010
`define INST_MULHU  3'b011
`define INST_DIV    3'b100
`define INST_DIVU   3'b101
`define INST_REM    3'b110
`define INST_REMU   3'b111

// J type inst
`define INST_JAL    7'b1101111
`define INST_JALR   7'b1100111

`define INST_LUI    7'b0110111
`define INST_AUIPC  7'b0010111
`define INST_NOP    32'h00000013
`define INST_NOP_OP 7'b0000001
`define INST_MRET   32'h30200073
`define INST_RET    32'h00008067

`define INST_FENCE  7'b0001111
`define INST_ECALL  32'h73
`define INST_EBREAK 32'h00100073

// J type inst
`define INST_TYPE_B 7'b1100011
`define INST_BEQ    3'b000
`define INST_BNE    3'b001
`define INST_BLT    3'b100
`define INST_BGE    3'b101
`define INST_BLTU   3'b110
`define INST_BGEU   3'b111

// ALU 操作码定义
`define ALU_ADD    6'b000001   // ADD, ADDI
`define ALU_SUB    6'b000010   // SUB
`define ALU_SLL    6'b000011   // SLL, SLLI
`define ALU_SLT    6'b000100   // SLT, SLTI
`define ALU_SLTU   6'b000101   // SLTU, SLTIU
`define ALU_XOR    6'b000110   // XOR, XORI
`define ALU_SRL    6'b000111   // SRL, SRLI
`define ALU_SRA    6'b001000   // SRA, SRAI
`define ALU_OR     6'b001001   // OR, ORI
`define ALU_AND    6'b001010   // AND, ANDI

// ALU 源操作数1选择
`define ALU_SRC1_RS1   2'b00
`define ALU_SRC1_PC    2'b01
`define ALU_SRC1_ZERO  2'b10

// ALU 源操作数2选择
`define ALU_SRC2_RS2   2'b00
`define ALU_SRC2_IMM   2'b01
`define ALU_SRC2_FOUR  2'b10

// 分支类型定义
`define BRANCH_BEQ  3'b000
`define BRANCH_BNE  3'b001
`define BRANCH_BLT  3'b100
`define BRANCH_BGE  3'b101
`define BRANCH_BLTU 3'b110
`define BRANCH_BGEU 3'b111

// 跳转类型定义
`define JUMP_JAL   3'b000
`define JUMP_JALR  3'b001

// 访存宽度
`define MEM_BYTE  2'b00
`define MEM_HALF  2'b01
`define MEM_WORD  2'b10

// 写回数据来源
`define WB_SEL_ALU   2'b00
`define WB_SEL_MEM   2'b01
`define WB_SEL_PC4   2'b10
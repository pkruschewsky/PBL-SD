// ============================================================================
// teste_sem_hps_top.v  —  PLANO B (sem HPS / sem Platform Designer)
//
// Top-level minimo para testar a unidade de busca na placa usando o
// "ARM simulado" dentro da FPGA. Os nomes das portas sao os mesmos do .qsf
// da DE1-SoC, entao basta defini-lo como top-level no projeto da fase 1:
//   Project -> Set as Top-Level Entity  (com este arquivo selecionado)
//
// Uso: deixe SW[9] = 1. KEY[3] envia, KEY[1] busca, KEY[0] reset.
// ============================================================================
module teste_sem_hps_top (
    input  wire        CLOCK_50,
    input  wire [3:0]  KEY,
    input  wire [9:0]  SW,
    output wire [9:0]  LEDR,
    output wire [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5
);
    wire [31:0] status_nao_usado;

    teste_busca_placa u_teste (
        .CLOCK_50   (CLOCK_50),
        .KEY        (KEY),
        .SW         ({1'b1, SW[8:0]}),   // forca a fonte "ARM simulado"
        .pio_instr  (32'd0),
        .pio_ctrl   (2'b00),
        .pio_status (status_nao_usado),
        .LEDR       (LEDR),
        .HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2), .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5)
    );
endmodule

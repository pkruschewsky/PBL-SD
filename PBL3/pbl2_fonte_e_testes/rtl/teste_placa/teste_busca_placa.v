// ============================================================================
// teste_busca_placa.v
// Teste de bancada da UNIDADE DE BUSCA na DE1-SoC.
//
// Mostra na placa o caminho:  ARM (ou ARM simulado) -> handshake -> FIFO -> IR
//
// Fonte das instrucoes (SW[9]):
//   SW[9] = 0 -> PIOs do HPS (ARM de verdade, programa envia_teste.c)
//   SW[9] = 1 -> "ARM simulado" dentro da FPGA: cada aperto de KEY[3] envia
//                a proxima palavra do programa de exemplo da ISA (19 palavras)
//
// Controles:
//   KEY[0] : reset
//   KEY[1] : faz o papel da UC -> busca a proxima instrucao da fila para o IR
//   KEY[3] : (so com SW[9]=1) ARM simulado envia a proxima palavra
//   SW[0]  : 0 -> HEX5..HEX0 mostram IR[31:8] (6 digitos de cima)
//            1 -> HEX5..HEX0 mostram IR[23:0] (6 digitos de baixo)
//
// LEDs:
//   LEDR[0] ack   LEDR[1] fila cheia   LEDR[2] fila vazia
//   LEDR[3] instrucao disponivel       LEDR[9:4] quantidade na fila (binario)
//
// Exemplo: apos enviar SPR_POS 0, r10, r11 (0xC014B000) e apertar KEY[1],
//          com SW[0]=0 os displays mostram  C 0 1 4 B 0
//          com SW[0]=1 os displays mostram  1 4 B 0 0 0
// ============================================================================
`timescale 1ns/1ps
module teste_busca_placa (
    input  wire        CLOCK_50,
    input  wire [3:0]  KEY,
    input  wire [9:0]  SW,

    // Ligacoes com os PIOs (vindos do soc_system). Sem HPS, ligue em 0.
    input  wire [31:0] pio_instr,
    input  wire [1:0]  pio_ctrl,        // [0] valid, [1] reset do coprocessador
    output wire [31:0] pio_status,

    output wire [9:0]  LEDR,
    output wire [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5
);

    // ---------------- clock de 25 MHz (divide CLOCK_50 por 2) ----------------
    // (valor inicial 0: o Quartus aplica como valor de power-up do registrador)
    reg clk25 = 1'b0;
    always @(posedge CLOCK_50) clk25 <= ~clk25;

    // ---------------- reset: KEY[0] ou bit 1 do pio_ctrl ----------------
    reg rst_s1, rst_s2;
    always @(posedge clk25) begin
        rst_s1 <= ~KEY[0] | (pio_ctrl[1] & ~SW[9]);
        rst_s2 <= rst_s1;
    end
    wire reset = rst_s2;

    // ---------------- botoes com debounce ----------------
    wire pulso_busca, pulso_envia;
    botao_pulso u_b1 (.clk(clk25), .reset(reset), .key_n(KEY[1]), .pulso(pulso_busca));
    botao_pulso u_b3 (.clk(clk25), .reset(reset), .key_n(KEY[3]), .pulso(pulso_envia));

    // ---------------- ARM simulado (plano B, sem HPS) ----------------
    wire [31:0] sim_instr;
    wire        sim_valid;
    wire        ack;
    arm_simulado u_arm_sim (
        .clk(clk25), .reset(reset), .envia(pulso_envia & SW[9]),
        .ack(ack), .instr(sim_instr), .valid(sim_valid)
    );

    wire [31:0] fonte_instr = SW[9] ? sim_instr : pio_instr;
    wire        fonte_valid = SW[9] ? sim_valid : pio_ctrl[0];

    // ---------------- unidade de busca (o que esta sendo testado) ----------------
    wire [31:0] ir;
    wire        ir_valido, instr_disponivel, fifo_full, fifo_empty;
    wire [5:0]  fifo_count;

    unidade_busca u_busca (
        .clk(clk25), .reset(reset),
        .pio_instr(fonte_instr), .pio_valid(fonte_valid), .ack(ack),
        .busca(pulso_busca), .instr_disponivel(instr_disponivel),
        .ir(ir), .ir_valido(ir_valido),
        .fifo_full(fifo_full), .fifo_empty(fifo_empty), .fifo_count(fifo_count)
    );

    // ---------------- status para o ARM (mesmo formato da ISA) ----------------
    // [0] busy (sem UC ainda: 0)  [1] done  [2] fifo_full  [3] fifo_empty
    // [4] ack  [5] vblank (0)     [6] err (0)  [31:16] fifo_count
    assign pio_status = {10'd0, fifo_count,        // [31:16] contagem (bits 21:16 usados)
                         9'd0,                     // [15:7]  reservado
                         1'b0, 1'b0,               // [6] err, [5] vblank
                         ack,                      // [4]
                         fifo_empty, fifo_full,    // [3], [2]
                         fifo_empty,               // [1] done (sem UC: fila vazia)
                         1'b0};                    // [0] busy

    // ---------------- LEDs ----------------
    assign LEDR = {fifo_count, instr_disponivel, fifo_empty, fifo_full, ack};

    // ---------------- displays ----------------
    wire [23:0] mostra = SW[0] ? ir[23:0] : ir[31:8];
    hex7seg h0 (.valor(mostra[3:0]),   .seg(HEX0));
    hex7seg h1 (.valor(mostra[7:4]),   .seg(HEX1));
    hex7seg h2 (.valor(mostra[11:8]),  .seg(HEX2));
    hex7seg h3 (.valor(mostra[15:12]), .seg(HEX3));
    hex7seg h4 (.valor(mostra[19:16]), .seg(HEX4));
    hex7seg h5 (.valor(mostra[23:20]), .seg(HEX5));

endmodule


// ============================================================================
// botao_pulso: sincroniza um KEY (ativo baixo), filtra o repique mecanico
// (~10 ms estavel) e gera um pulso de 1 ciclo quando o botao e apertado.
// ============================================================================
module botao_pulso #(parameter ESTAVEL = 18'd250_000) (   // 10 ms a 25 MHz
    input  wire clk,
    input  wire reset,
    input  wire key_n,
    output reg  pulso
);
    reg s1, s2, estado;
    reg [17:0] cont;
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            s1 <= 1'b0; s2 <= 1'b0; estado <= 1'b0; cont <= 18'd0; pulso <= 1'b0;
        end else begin
            s1 <= ~key_n;  s2 <= s1;          // 1 = apertado
            pulso <= 1'b0;
            if (s2 == estado) cont <= 18'd0;
            else if (cont == ESTAVEL) begin
                estado <= s2;
                cont   <= 18'd0;
                if (s2) pulso <= 1'b1;        // borda de aperto
            end else cont <= cont + 18'd1;
        end
    end
endmodule


// ============================================================================
// arm_simulado: faz o papel do ARM sem precisar do HPS. A cada pulso em
// 'envia', manda a proxima palavra do programa de exemplo usando o MESMO
// handshake de 4 fases (valid / ack) que o ARM real usa.
// ============================================================================
module arm_simulado (
    input  wire        clk,
    input  wire        reset,
    input  wire        envia,
    input  wire        ack,
    output reg  [31:0] instr,
    output reg         valid
);
    reg [4:0] idx;
    reg [1:0] estado;
    localparam PARADO = 2'd0, ESPERA_ACK = 2'd1, ESPERA_ACK_BAIXAR = 2'd2;

    // Programa de exemplo da ISA (aba Codificador da planilha)
    function [31:0] prog(input [4:0] i);
        case (i)
            5'd0:  prog = 32'h40000003;  // SET_TILE 0, 0, 3
            5'd1:  prog = 32'h48000000;  // SET_SCROLL r0, r0
            5'd2:  prog = 32'h084000A0;  // LI r1, 160
            5'd3:  prog = 32'h08800028;  // LI r2, 40
            5'd4:  prog = 32'h80022000;  // POLY_VTX 0, 0, r1, r2
            5'd5:  prog = 32'h08400078;  // LI r1, 120
            5'd6:  prog = 32'h08800078;  // LI r2, 120
            5'd7:  prog = 32'h80022001;  // POLY_VTX 0, 1, r1, r2
            5'd8:  prog = 32'h084000C8;  // LI r1, 200
            5'd9:  prog = 32'h80022002;  // POLY_VTX 0, 2, r1, r2
            5'd10: prog = 32'h880002E0;  // POLY_CFG 0, TRI, 224
            5'd11: prog = 32'h0A800064;  // LI r10, 100
            5'd12: prog = 32'h0AC00050;  // LI r11, 80
            5'd13: prog = 32'h0B000002;  // LI r12, 2
            5'd14: prog = 32'hC014B000;  // SPR_POS 0, r10, r11
            5'd15: prog = 32'hC8000104;  // SPR_ATTR 0, 4, EN
            5'd16: prog = 32'h38000000;  // WAITV
            5'd17: prog = 32'h1294C000;  // ADD r10, r10, r12
            default: prog = 32'hC014B000; // SPR_POS 0, r10, r11
        endcase
    endfunction

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            idx <= 5'd0; estado <= PARADO; valid <= 1'b0; instr <= 32'd0;
        end else begin
            case (estado)
                PARADO:
                    if (envia && !ack) begin
                        instr  <= prog(idx);
                        valid  <= 1'b1;
                        estado <= ESPERA_ACK;
                    end
                ESPERA_ACK:
                    if (ack) begin
                        valid  <= 1'b0;
                        estado <= ESPERA_ACK_BAIXAR;
                    end
                ESPERA_ACK_BAIXAR:
                    if (!ack) begin
                        idx    <= (idx == 5'd18) ? 5'd0 : idx + 5'd1;
                        estado <= PARADO;
                    end
                default: estado <= PARADO;
            endcase
        end
    end
endmodule


// ============================================================================
// hex7seg: valor de 4 bits -> display de 7 segmentos da DE1-SoC (ativo baixo)
// seg = {g, f, e, d, c, b, a}
// ============================================================================
module hex7seg (
    input  wire [3:0] valor,
    output reg  [6:0] seg
);
    always @(*) begin
        case (valor)
            4'h0: seg = 7'b1000000;  4'h1: seg = 7'b1111001;
            4'h2: seg = 7'b0100100;  4'h3: seg = 7'b0110000;
            4'h4: seg = 7'b0011001;  4'h5: seg = 7'b0010010;
            4'h6: seg = 7'b0000010;  4'h7: seg = 7'b1111000;
            4'h8: seg = 7'b0000000;  4'h9: seg = 7'b0010000;
            4'hA: seg = 7'b0001000;  4'hB: seg = 7'b0000011;
            4'hC: seg = 7'b1000110;  4'hD: seg = 7'b0100001;
            4'hE: seg = 7'b0000110;  default: seg = 7'b0001110; // F
        endcase
    end
endmodule

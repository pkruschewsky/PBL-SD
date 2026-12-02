// ULA de 16 bits do coprocessador
//
// op 00 = soma, 01 = subtracao, 10 = AND, 11 = OR
//
// flags que saem daqui (a UC e que decide se guarda ou nao):
// N = bit 15 do resultado (deu negativo)
// Z = resultado deu 0
// C = na soma e o vai-um; na subtracao e 1 quando a >= b (sem sinal),
//     igual no ARM; no AND e no OR fica 0
// V = overflow com sinal, so na soma e na subtracao
`timescale 1ns/1ps
module ula (
    input  wire [15:0] a,
    input  wire [15:0] b,
    input  wire [1:0]  op,
    output reg  [15:0] resultado,
    output wire [3:0]  flags          // N, Z, C, V
);

    localparam OP_ADD = 2'b00, OP_SUB = 2'b01, OP_AND = 2'b10, OP_OR = 2'b11;

    wire [16:0] soma = {1'b0, a} + {1'b0, b};
    wire [16:0] subt = {1'b0, a} + {1'b0, ~b} + 17'd1;   // a - b

    reg c, v;
    always @(*) begin
        c = 1'b0;
        v = 1'b0;
        case (op)
            OP_ADD: begin
                resultado = soma[15:0];
                c = soma[16];
                v = (a[15] == b[15]) && (resultado[15] != a[15]);
            end
            OP_SUB: begin
                resultado = subt[15:0];
                c = subt[16];                               // 1 = nao precisou pegar emprestado
                v = (a[15] != b[15]) && (resultado[15] != a[15]);
            end
            OP_AND: resultado = a & b;
            default: resultado = a | b;                     // OR
        endcase
    end

    wire n = resultado[15];
    wire z = (resultado == 16'd0);
    assign flags = {n, z, c, v};

endmodule

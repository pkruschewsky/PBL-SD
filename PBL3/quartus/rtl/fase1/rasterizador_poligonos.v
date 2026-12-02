`timescale 1ns/1ps
// diz se o pixel (jogo_x, jogo_y) esta dentro de um retangulo ou de um
// triangulo, e devolve a cor
//
// as coordenadas entram com 9 bits sem sinal, mas o teste do triangulo usa
// subtracoes que podem dar negativo. por isso cada coordenada e aumentada
// pra 11 bits com sinal antes das contas
module rasterizador_poligonos (
    input wire clk,
    input wire [8:0] jogo_x,
    input wire [7:0] jogo_y,

    // dados do poligono
    input wire [1:0] modo_ativo,   // 0 = nada, 1 = retangulo, 2 = triangulo
    input wire [8:0] x0, y0,       // retangulo: canto de cima a esquerda
    input wire [8:0] x1, y1,       // retangulo: canto de baixo a direita / triangulo: vertice B
    input wire [8:0] x2, y2,       // triangulo: vertice C (o retangulo nao usa)
    input wire [7:0] cor_indice,   // cor

    output reg [7:0] poly_color,
    output reg       poly_ativo    // 1 = o pixel esta dentro do poligono
);

    // retangulo: e so comparar, sem conta com sinal
    // (so precisa deixar jogo_y e y0/y1 com o mesmo tamanho)
    wire [8:0] jogo_y9 = {1'b0, jogo_y};

    wire dentro_retangulo = (jogo_x  >= x0) && (jogo_x  < x1) &&
                            (jogo_y9 >= y0) && (jogo_y9 < y1);

    // triangulo: passa as coordenadas pra 11 bits com sinal
    // (o valor nao muda, so ganha espaco pro sinal)
    wire signed [10:0] x0s = {2'b00, x0};
    wire signed [10:0] x1s = {2'b00, x1};
    wire signed [10:0] x2s = {2'b00, x2};
    wire signed [10:0] y0s = {2'b00, y0};
    wire signed [10:0] y1s = {2'b00, y1};
    wire signed [10:0] y2s = {2'b00, y2};
    wire signed [10:0] jxs = {2'b00, jogo_x};
    wire signed [10:0] jys = {3'b000, jogo_y};

    // diferencas entre os vertices e entre o pixel e cada vertice
    wire signed [11:0] dx01 = x1s - x0s;
    wire signed [11:0] dy01 = y1s - y0s;
    wire signed [11:0] dx12 = x2s - x1s;
    wire signed [11:0] dy12 = y2s - y1s;
    wire signed [11:0] dx20 = x0s - x2s;
    wire signed [11:0] dy20 = y0s - y2s;

    wire signed [11:0] pjx0 = jxs - x0s;
    wire signed [11:0] pjy0 = jys - y0s;
    wire signed [11:0] pjx1 = jxs - x1s;
    wire signed [11:0] pjy1 = jys - y1s;
    wire signed [11:0] pjx2 = jxs - x2s;
    wire signed [11:0] pjy2 = jys - y2s;

    // produto vetorial de cada lado com o vetor ate o pixel
    wire signed [23:0] e01 = (dx01 * pjy0) - (dy01 * pjx0);
    wire signed [23:0] e12 = (dx12 * pjy1) - (dy12 * pjx1);
    wire signed [23:0] e20 = (dx20 * pjy2) - (dy20 * pjx2);

    // o pixel esta dentro se ficar do mesmo lado dos 3 lados
    wire dentro_triangulo = (e01 >= 0 && e12 >= 0 && e20 >= 0) ||
                            (e01 <= 0 && e12 <= 0 && e20 <= 0);

    always @(*) begin
        poly_ativo = 1'b0;
        poly_color = 8'd0;
        case (modo_ativo)
            2'd1: if (dentro_retangulo) begin
                poly_ativo = 1'b1;
                poly_color = cor_indice;
            end
            2'd2: if (dentro_triangulo) begin
                poly_ativo = 1'b1;
                poly_color = cor_indice;
            end
            default: ; // modo 0: nao desenha nada
        endcase
    end

endmodule

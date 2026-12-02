// compositor: escolhe, pra cada pixel, qual camada aparece na tela
//
// ordem, de quem fica mais na frente pra quem fica mais atras:
// sprite da frente, poligono, sprite de tras (BACK = 1) e o fundo
// a cor 0 e transparente nos sprites e poligonos, os sinais *_ativo
// ja chegam em 0 quando o pixel e transparente
`timescale 1ns/1ps
module compositor (
    input  wire [7:0] bg_color,

    input  wire       poly_ativo,
    input  wire [7:0] poly_color,

    input  wire       sprite_ativo,
    input  wire [7:0] sprite_color,
    input  wire       sprite_back,

    output reg  [7:0] cor_final
);
    always @(*) begin
        if (sprite_ativo && !sprite_back)
            cor_final = sprite_color;          // sprite da frente
        else if (poly_ativo)
            cor_final = poly_color;            // poligono
        else if (sprite_ativo)
            cor_final = sprite_color;          // sprite de tras
        else
            cor_final = bg_color;              // fundo
    end
endmodule

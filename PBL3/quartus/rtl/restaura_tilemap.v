// copia o mapa inicial (ROM) pra RAM do tilemap toda vez que tem reset
//
// a RAM do tilemap so pega o conteudo do .mif quando a FPGA e gravada.
// o reset zera sprites, poligonos e scroll, mas o que o SET_TILE escreveu
// continuava na tela. esse modulo resolve isso copiando o mapa de novo
//
// sao 1200 posicoes, uma por ciclo, entao leva uns 48 us
// enquanto copia, ocupado = 1 e o topo segura o nucleo em reset,
// assim nenhuma instrucao mexe no tilemap ao mesmo tempo
// a ROM demora 2 ciclos pra responder, por isso o endereco e o valido
// passam por 2 registradores pra chegar junto com o dado
`timescale 1ns/1ps
module restaura_tilemap #(
    parameter TAMANHO = 1200                  // 40 x 30 tiles
) (
    input  wire        clk,
    input  wire        reset,                 // reset sincrono, ativo em 1

    // ROM com o mapa inicial (demora 2 ciclos)
    output wire [10:0] rom_addr,
    input  wire [7:0]  rom_data,

    // escrita no tilemap (o topo escolhe entre essa e a do nucleo)
    output wire        we,
    output wire [10:0] wr_addr,
    output wire [7:0]  wr_data,

    output wire        ocupado
);
    reg [10:0] cont;
    reg        ativo;
    reg [10:0] a1, a2;                         // endereco atrasado 1 e 2 ciclos
    reg        v1, v2;                         // valido atrasado 1 e 2 ciclos

    always @(posedge clk) begin
        if (reset) begin
            cont  <= 11'd0;
            ativo <= 1'b1;                     // saiu do reset, comeca a copiar
            v1    <= 1'b0;
            v2    <= 1'b0;
        end else begin
            if (ativo) begin
                cont <= cont + 11'd1;
                if (cont == TAMANHO - 1) ativo <= 1'b0;
            end
            v1 <= ativo;  a1 <= cont;
            v2 <= v1;     a2 <= a1;
        end
    end

    assign rom_addr = cont;
    assign we       = v2 & ~reset;          // nao deixa escrever se entrar outro reset no meio
    assign wr_addr  = a2;
    assign wr_data  = rom_data;
    assign ocupado  = reset | ativo | v1 | v2;
endmodule

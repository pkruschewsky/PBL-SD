// unidade de quadro: acompanha a varredura do VGA e avisa em que parte
// do quadro a gente esta. roda o tempo todo, nao depende das instrucoes
//
// v_ativo vem do vga_driver e fica em 1 enquanto as 480 linhas visiveis
// estao sendo desenhadas
// vblank = 1 quando esta fora da parte visivel (uns 1,4 ms)
// inicio_vblank = pulso de 1 ciclo quando acaba a parte visivel,
// e ele que libera o WAITV
// contador_quadros = quantos quadros ja foram mostrados
`timescale 1ns/1ps
module unidade_quadro (
    input  wire        clk,
    input  wire        reset,
    input  wire        v_ativo,

    output wire        vblank,
    output reg         inicio_vblank,
    output reg  [15:0] contador_quadros
);

    reg v_ativo_ant;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            v_ativo_ant      <= 1'b0;
            inicio_vblank    <= 1'b0;
            contador_quadros <= 16'd0;
        end else begin
            v_ativo_ant   <= v_ativo;
            // v_ativo caiu = acabou a ultima linha visivel
            inicio_vblank <= v_ativo_ant & ~v_ativo;
            if (v_ativo_ant & ~v_ativo)
                contador_quadros <= contador_quadros + 16'd1;
        end
    end

    assign vblank = ~v_ativo;

endmodule

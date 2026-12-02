`timescale 1ns/1ps
// acesso ao tilemap (40x30): o video le o tempo todo e da pra escrever
// uma posicao quando precisa
module motor_tilemap (
	input  [10:0] endereco_leitura,   // posicao lida pelo video
	input  [10:0] endereco_escrita,   // posicao que vai ser escrita
	input  [7:0]  dado_escrita,       // tile pra gravar
	input         escreve,            // 1 = escreve
	input         clk,
	output [7:0]  tile_id             // tile lido (demora 1 ciclo)
	);

	ram_tilemap tilemap_pre_def (
	.clock     (clk),
	.data      (dado_escrita),
	.rdaddress (endereco_leitura),
	.wraddress (endereco_escrita),
	.wren      (escreve),
	.q         (tile_id)
	);
endmodule

`timescale 1ns/1ps
// leitura da ROM de tiles: recebe o endereco do motor_background
// e devolve a cor do pixel
module motor_tile (
	input [13:0] endereco,
	input clk,
	input read,
	output [7:0] dado_saida_tiles
	);
	
	rom_cenario_tile tiles_pre_def(
	.address(endereco),
	.clock(clk),
	.rden(read),
	.q(dado_saida_tiles)
	);

endmodule

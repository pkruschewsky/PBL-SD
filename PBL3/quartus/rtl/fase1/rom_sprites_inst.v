`timescale 1ns/1ps
// leitura da ROM de sprites: recebe o endereco do motor_sprites
// e devolve a cor do pixel
module rom_sprites_inst (
	input [12:0] endereco,
	input clk,
	input read,
	output [7:0] dado_saida_sprites
	);

	rom_sprites rom_dos_sprites(
	.address(endereco),
	.clock(clk),
	.rden(read),
	.q(dado_saida_sprites)
	);
	
endmodule

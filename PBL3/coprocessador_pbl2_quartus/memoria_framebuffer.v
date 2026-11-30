`timescale 1ns/1ps
module memoria_framebuffer (
	 input  [17:0] endereco_leitura,
	 input  [17:0] endereco_escrita,
	 input  [7:0]  dado_escrita,
	 input 		   escreve,
	 input         clk,
	 output [7:0]  cor_lida
	 );
	 
	 ram_framebuffer framebuffer_duplo (
	 .clock     (clk),
	 .data      (dado_escrita),
	 .rdaddress (endereco_leitura),
	 .wraddress (endereco_escrita),
	 .wren      (escreve),
	 .q         (cor_lida)
	 );
	 endmodule
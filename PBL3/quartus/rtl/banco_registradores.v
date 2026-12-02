// banco de registradores: 32 registradores de 16 bits
//
// tem duas leituras ao mesmo tempo (rs e rt), igual no MIPS,
// o valor sai na hora, sem esperar clock
// a escrita (rd) acontece na subida do clock
// r0 e sempre 0: escrever nele nao faz nada e ler da 0
// (por isso da pra fazer SET_SCROLL r0, r0 pra voltar o scroll pra 0)
// no reset todos voltam pra 0
`timescale 1ns/1ps
module banco_registradores (
    input  wire        clk,
    input  wire        reset,      // reset ativo em 1

    // leitura
    input  wire [4:0]  ra1,        // qual registrador e o rs
    input  wire [4:0]  ra2,        // qual registrador e o rt
    output wire [15:0] rd1,        // valor do rs
    output wire [15:0] rd2,        // valor do rt

    // escrita
    input  wire        we,         // 1 = escreve
    input  wire [4:0]  wa,         // qual registrador e o rd
    input  wire [15:0] wd          // valor pra escrever
);

    reg [15:0] regs [1:31];        // o r0 nem existe, ele sempre le 0
    integer i;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            for (i = 1; i < 32; i = i + 1)
                regs[i] <= 16'd0;
        end else if (we && (wa != 5'd0)) begin
            regs[wa] <= wd;
        end
    end

    assign rd1 = (ra1 == 5'd0) ? 16'd0 : regs[ra1];
    assign rd2 = (ra2 == 5'd0) ? 16'd0 : regs[ra2];

endmodule

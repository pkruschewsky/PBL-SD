// fila de instrucoes do coprocessador
// guarda as palavras que o ARM manda ate a UC pegar cada uma
// roda no clk25, o mesmo clock do nucleo
//
// a instrucao mais antiga ja fica em dout sempre que a fila nao esta vazia,
// a UC copia dout pro IR e da um pulso em rd_en pra passar pra proxima
//
// se escrever com a fila cheia a palavra se perde (o ARM tem que olhar o full)
// ler com a fila vazia nao faz nada
// pode escrever e ler no mesmo ciclo, ai o count fica igual
//
// os ponteiros tem 1 bit a mais: se o endereco for igual e esse bit tambem,
// a fila ta vazia; se so o bit extra for diferente, ta cheia
`timescale 1ns/1ps
module fifo_instr #(
    parameter WIDTH = 32,            // tamanho da instrucao
    parameter DEPTH = 32,            // quantas posicoes (tem que ser potencia de 2)
    parameter AW    = 5              // log2 de DEPTH
)(
    input  wire             clk,
    input  wire             reset,   // reset ativo em 1

    // escrita (vem do ARM)
    input  wire             wr_en,
    input  wire [WIDTH-1:0] din,

    // leitura (vai pra UC)
    input  wire             rd_en,
    output wire [WIDTH-1:0] dout,

    // estado da fila, vai pro registrador de status
    output wire             empty,
    output wire             full,
    output wire [AW:0]      count    // de 0 ate DEPTH
);

    reg [WIDTH-1:0] mem [0:DEPTH-1];
    reg [AW:0]      wr_ptr;
    reg [AW:0]      rd_ptr;

    assign empty = (wr_ptr == rd_ptr);
    assign full  = (wr_ptr[AW-1:0] == rd_ptr[AW-1:0]) && (wr_ptr[AW] != rd_ptr[AW]);
    assign count = wr_ptr - rd_ptr;

    // a saida ja mostra a instrucao mais antiga, sem esperar clock
    assign dout = mem[rd_ptr[AW-1:0]];

    wire do_write = wr_en && !full;
    wire do_read  = rd_en && !empty;

    // a memoria nao precisa de reset, so vale o que esta entre rd_ptr e wr_ptr
    always @(posedge clk) begin
        if (do_write)
            mem[wr_ptr[AW-1:0]] <= din;
    end

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            wr_ptr <= {(AW+1){1'b0}};
            rd_ptr <= {(AW+1){1'b0}};
        end else begin
            if (do_write) wr_ptr <= wr_ptr + 1'b1;
            if (do_read)  rd_ptr <= rd_ptr + 1'b1;
        end
    end

endmodule

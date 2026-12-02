// unidade de busca + registrador de instrucao (IR)
//
// a busca e assincrona: o ARM coloca as instrucoes na fila no ritmo dele
// e a UC pega a proxima quando termina a anterior, no ritmo dela
//
// caminho: ARM -> ponte -> PIOs -> receptor -> fila -> IR -> UC
//
// receptor (handshake de 4 fases):
// o ARM escreve a palavra no pio_instr e depois sobe o pio_valid.
// o valid vem de outro clock (50 MHz), entao passa por 2 flip-flops antes.
// quando ve valid = 1 e tem espaco na fila, guarda a palavra e sobe o ack.
// o ARM ve o ack e baixa o valid, ai o receptor baixa o ack.
// a palavra nao muda enquanto valid = 1, entao da pra copiar ela tranquilo.
// se a fila estiver cheia o ack so sobe quando abrir espaco, nao perde nada
//
// fila: guarda as instrucoes ate a UC pegar (fifo_instr.v)
//
// IR: quando a UC da o pulso de busca, a instrucao mais antiga sai da fila
// e vai pro IR. no ciclo seguinte ir_valido fica 1 por um ciclo pra avisar
// a UC que tem instrucao nova
`timescale 1ns/1ps
module unidade_busca (
    input  wire        clk,             // clk25 do nucleo
    input  wire        reset,           // reset ativo em 1

    // lado do ARM (vem dos PIOs)
    input  wire [31:0] pio_instr,       // a instrucao
    input  wire        pio_valid,       // bit 0 do pio_ctrl
    output reg         ack,             // vai pro pio_status (bit 4)

    // lado da UC
    input  wire        busca,           // pulso de 1 ciclo pra carregar o IR
    output wire        instr_disponivel,// tem instrucao na fila
    output reg  [31:0] ir,              // registrador de instrucao
    output reg         ir_valido,       // fica 1 um ciclo depois da busca

    // estado da fila (vai pro status)
    output wire        fifo_full,
    output wire        fifo_empty,
    output wire [5:0]  fifo_count
);

    // sincroniza o valid com 2 flip-flops (ele vem de outro clock)
    reg valid_s1, valid_s2;
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            valid_s1 <= 1'b0;
            valid_s2 <= 1'b0;
        end else begin
            valid_s1 <= pio_valid;
            valid_s2 <= valid_s1;
        end
    end

    // receptor: maquina de 2 estados do handshake
    localparam ESPERA_VALID  = 1'b0;    // esperando o ARM subir o valid
    localparam ESPERA_BAIXAR = 1'b1;    // ja deu ack, esperando o ARM baixar o valid

    reg  estado;
    wire grava_fifo = (estado == ESPERA_VALID) && valid_s2 && !fifo_full;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            estado <= ESPERA_VALID;
            ack    <= 1'b0;
        end else begin
            case (estado)
                ESPERA_VALID:
                    if (grava_fifo) begin       // coloca a palavra na fila
                        ack    <= 1'b1;
                        estado <= ESPERA_BAIXAR;
                    end
                ESPERA_BAIXAR:
                    if (!valid_s2) begin        // o ARM terminou o handshake
                        ack    <= 1'b0;
                        estado <= ESPERA_VALID;
                    end
            endcase
        end
    end

    // fila de instrucoes
    wire [31:0] fifo_dout;
    wire        le_fifo = busca && !fifo_empty;

    fifo_instr #(.WIDTH(32), .DEPTH(32), .AW(5)) u_fifo (
        .clk   (clk),
        .reset (reset),
        .wr_en (grava_fifo),
        .din   (pio_instr),
        .rd_en (le_fifo),
        .dout  (fifo_dout),
        .empty (fifo_empty),
        .full  (fifo_full),
        .count (fifo_count)
    );

    assign instr_disponivel = !fifo_empty;

    // registrador de instrucao
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            ir        <= 32'd0;             // 0 = NOP
            ir_valido <= 1'b0;
        end else begin
            ir_valido <= le_fifo;
            if (le_fifo)
                ir <= fifo_dout;
        end
    end

endmodule

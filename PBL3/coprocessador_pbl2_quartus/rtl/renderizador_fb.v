// ============================================================================
// renderizador_fb.v
// Camada de poligonos com framebuffer duplo.
//
// Em vez de um rasterizador por slot testando o pixel do VGA ao mesmo tempo,
// um UNICO rasterizador desenha todos os poligonos da tabela (32 slots) num
// framebuffer, pixel por pixel. Sao dois buffers:
//   - buffer EXIBIDO : lido pelo VGA (camada de poligonos do compositor)
//   - buffer DESENHO : onde o renderizador desenha o proximo quadro
// No inicio do vblank, se o desenho terminou, os dois trocam de papel.
//
// Estados: LIMPA (zera o buffer) -> SLOT (le o slot k e calcula o retangulo
// envolvente) -> VARRE (1 pixel por ciclo) -> PROX (slot seguinte, 31..0)
// -> PRONTO (espera o vblank para trocar os buffers).
// Slot 0 e desenhado por ultimo, entao fica na frente. Cor 0 = transparente.
// Leitura pelo VGA com 3 ciclos de latencia, igual as outras camadas.
// ============================================================================
`timescale 1ns/1ps
module renderizador_fb (
    input  wire        clk,
    input  wire        reset,
    input  wire        inicio_vblank,

    // ---- leitura da tabela de poligonos (no datapath) ----
    output wire [4:0]  rd_slot,
    input  wire [8:0]  rd_x0, rd_x1, rd_x2,
    input  wire [7:0]  rd_y0, rd_y1, rd_y2,
    input  wire [1:0]  rd_tipo,
    input  wire [7:0]  rd_cor,

    // ---- leitura pelo VGA ----
    input  wire [9:0]  next_x,
    input  wire [9:0]  next_y,
    output wire        poly_ativo,
    output wire [7:0]  poly_cor,

    output wire        desenhando
);
    localparam LARG = 320, ALT = 240, TAM_BUF = 17'd76800;
    localparam R_LIMPA = 3'd0, R_SLOT = 3'd1, R_VARRE = 3'd2,
               R_PROX  = 3'd3, R_PRONTO = 3'd4;

    reg  [2:0]  estado;
    reg         buf_exib;
    reg  [16:0] limpa_addr;
    reg  [4:0]  k;

    assign rd_slot    = k;
    assign desenhando = (estado != R_PRONTO);

    // ---- retangulo envolvente do slot k ----
    function [8:0] min3x(input [8:0] a, input [8:0] b, input [8:0] c);
        min3x = (a < b) ? ((a < c) ? a : c) : ((b < c) ? b : c);
    endfunction
    function [8:0] max3x(input [8:0] a, input [8:0] b, input [8:0] c);
        max3x = (a > b) ? ((a > c) ? a : c) : ((b > c) ? b : c);
    endfunction
    function [7:0] min3y(input [7:0] a, input [7:0] b, input [7:0] c);
        min3y = (a < b) ? ((a < c) ? a : c) : ((b < c) ? b : c);
    endfunction
    function [7:0] max3y(input [7:0] a, input [7:0] b, input [7:0] c);
        max3y = (a > b) ? ((a > c) ? a : c) : ((b > c) ? b : c);
    endfunction

    reg  [8:0] bb_xa, bb_xb;
    reg  [7:0] bb_ya, bb_yb;
    reg        bb_vazio;
    always @(*) begin
        bb_vazio = 1'b0;
        if (rd_tipo == 2'd1) begin                       // RECT: [x0, x1) x [y0, y1)
            bb_xa = rd_x0;  bb_xb = rd_x1 - 9'd1;
            bb_ya = rd_y0;  bb_yb = rd_y1 - 8'd1;
            if (rd_x1 == 9'd0 || rd_y1 == 8'd0) bb_vazio = 1'b1;
        end else begin                                   // TRI
            bb_xa = min3x(rd_x0, rd_x1, rd_x2);  bb_xb = max3x(rd_x0, rd_x1, rd_x2);
            bb_ya = min3y(rd_y0, rd_y1, rd_y2);  bb_yb = max3y(rd_y0, rd_y1, rd_y2);
        end
        if (bb_xb > LARG - 1) bb_xb = LARG - 1;          // recorte na tela
        if (bb_yb > ALT - 1)  bb_yb = ALT - 1;
        if (bb_xa > bb_xb || bb_ya > bb_yb)                       bb_vazio = 1'b1;
        if (rd_tipo == 2'd0 || rd_tipo == 2'd3 || rd_cor == 8'd0) bb_vazio = 1'b1;
    end

    // ---- copia do slot sendo desenhado ----
    reg [8:0]  px0, px1, px2;
    reg [7:0]  py0, py1, py2;
    reg [1:0]  ptipo;
    reg [7:0]  pcor;
    reg [8:0]  xa, xb, cx;
    reg [7:0]  yb, cy;
    reg [16:0] linha;                                    // cy * 320

    wire       dentro;
    wire [7:0] cor_teste;
    rasterizador_poligonos u_rast (
        .clk(clk), .jogo_x(cx), .jogo_y(cy), .modo_ativo(ptipo),
        .x0(px0), .y0({1'b0, py0}), .x1(px1), .y1({1'b0, py1}), .x2(px2), .y2({1'b0, py2}),
        .cor_indice(pcor), .poly_ativo(dentro), .poly_color(cor_teste)
    );

    // ---- escrita no framebuffer ----
    wire [17:0] base_des = buf_exib ? 18'd0 : {1'b0, TAM_BUF};
    reg         we;
    reg  [17:0] waddr;
    reg  [7:0]  wdata;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            estado <= R_LIMPA;  buf_exib <= 1'b0;  limpa_addr <= 17'd0;  k <= 5'd31;
            we <= 1'b0;  waddr <= 18'd0;  wdata <= 8'd0;
            px0 <= 9'd0; px1 <= 9'd0; px2 <= 9'd0;
            py0 <= 8'd0; py1 <= 8'd0; py2 <= 8'd0;
            ptipo <= 2'd0; pcor <= 8'd0;
            xa <= 9'd0; xb <= 9'd0; cx <= 9'd0;
            yb <= 8'd0; cy <= 8'd0; linha <= 17'd0;
        end else begin
            we <= 1'b0;
            case (estado)
                R_LIMPA: begin
                    we    <= 1'b1;
                    waddr <= base_des + {1'b0, limpa_addr};
                    wdata <= 8'd0;
                    if (limpa_addr == TAM_BUF - 17'd1) begin
                        limpa_addr <= 17'd0;  k <= 5'd31;  estado <= R_SLOT;
                    end else
                        limpa_addr <= limpa_addr + 17'd1;
                end
                R_SLOT: begin
                    px0 <= rd_x0; px1 <= rd_x1; px2 <= rd_x2;
                    py0 <= rd_y0; py1 <= rd_y1; py2 <= rd_y2;
                    ptipo <= rd_tipo; pcor <= rd_cor;
                    xa <= bb_xa;  xb <= bb_xb;  cx <= bb_xa;
                    yb <= bb_yb;  cy <= bb_ya;
                    linha <= ({9'd0, bb_ya} << 8) + ({9'd0, bb_ya} << 6);   // ya * 320
                    estado <= bb_vazio ? R_PROX : R_VARRE;
                end
                R_VARRE: begin
                    we    <= dentro;
                    waddr <= base_des + {1'b0, linha} + {9'd0, cx};
                    wdata <= pcor;
                    if (cx == xb) begin
                        cx <= xa;
                        if (cy == yb) estado <= R_PROX;
                        else begin cy <= cy + 8'd1;  linha <= linha + LARG; end
                    end else
                        cx <= cx + 9'd1;
                end
                R_PROX: begin
                    if (k == 5'd0) estado <= R_PRONTO;
                    else begin k <= k - 5'd1;  estado <= R_SLOT; end
                end
                R_PRONTO: begin
                    if (inicio_vblank) begin
                        buf_exib <= ~buf_exib;
                        estado   <= R_LIMPA;
                    end
                end
                default: estado <= R_LIMPA;
            endcase
        end
    end

    // ---- leitura pelo VGA (buffer exibido) -> 3 ciclos ----
    wire [8:0]  vx = next_x[9:1];
    wire [7:0]  vy = next_y[8:1];
    wire [17:0] base_exib = buf_exib ? {1'b0, TAM_BUF} : 18'd0;
    wire [17:0] raddr_c = base_exib + ({10'd0, vy} << 8) + ({10'd0, vy} << 6) + {9'd0, vx};

    reg  [17:0] raddr;
    wire [7:0]  q;
    reg  [7:0]  cor3;
    always @(posedge clk) begin
        raddr <= raddr_c;      // ciclo 1
        cor3  <= q;            // ciclo 3 (a RAM entrega q no ciclo 2)
    end

    memoria_framebuffer u_fb (
        .endereco_leitura(raddr),
        .endereco_escrita(waddr),
        .dado_escrita(wdata),
        .escreve(we),
        .clk(clk),
        .cor_lida(q)
    );
	 
    assign poly_cor   = cor3;
    assign poly_ativo = (cor3 != 8'd0);
endmodule

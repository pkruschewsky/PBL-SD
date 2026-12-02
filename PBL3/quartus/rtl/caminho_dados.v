// datapath do coprocessador: banco de registradores, ULA, flags, os muxes
// e os registradores que ficam aqui (scroll e a tabela dos 32 slots de poligono)
//
// recebe o IR (de onde tira rs, rt, imediato...) e os sinais da UC,
// e manda os comandos pros motores de fundo, sprites e poligonos
//
// campos do IR:
// bits 26:22 = A (rd, numero do sprite, slot ou linha do tilemap)
// bits 21:17 = B (rs), bits 16:12 = C (rt)
// bits 15:0 = imediato (LI e ADDI)
// bits 21:16 = coluna (SET_TILE), bits 7:0 = tile ou cor
// bits 1:0 = vertice (POLY_VTX), bits 9:8 = tipo (POLY_CFG)
// bits 11:0 = atributos do sprite (BACK, FY, FX, EN e o tile)
`timescale 1ns/1ps
module caminho_dados (
    input  wire        clk,
    input  wire        reset,

    input  wire [31:0] ir,

    // sinais de controle que vem da UC
    input  wire        rf_we,
    input  wire        rf_fonte,
    input  wire [1:0]  ula_op,
    input  wire        ula_fonte_a,
    input  wire [1:0]  ula_fonte_b,
    input  wire        flags_we,
    input  wire        tm_we,
    input  wire        scroll_we,
    input  wire        poly_vtx_we,
    input  wire        poly_cfg_we,
    input  wire        poly_coord_we,
    input  wire        spr_pos_we,
    input  wire        spr_pos_fonte,
    input  wire        spr_attr_we,
    input  wire        spr_tmp_we,
    input  wire [2:0]  passo,
	 

    // pro registrador de status
    output reg  [3:0]  flags,            // N, Z, C, V

    // saida pro fundo
    output wire        tm_wr_en,
    output wire [10:0] tm_wr_addr,
    output wire [7:0]  tm_wr_data,
    output reg  [8:0]  scroll_x,
    output reg  [7:0]  scroll_y,

	 // saida pros poligonos (o renderizador le a tabela de 32 slots por aqui)
    input  wire [4:0]  poly_rd_slot,
    output wire [8:0]  poly_rd_x0, poly_rd_x1, poly_rd_x2,
    output wire [7:0]  poly_rd_y0, poly_rd_y1, poly_rd_y2,
    output wire [1:0]  poly_rd_tipo,
    output wire [7:0]  poly_rd_cor,
	 
    // saida pros sprites
    output wire        spr_wr_pos,
    output wire        spr_wr_attr,
    output wire [4:0]  spr_idx,
    output wire [8:0]  spr_x,
    output wire [7:0]  spr_y,
    output wire [11:0] spr_attr,
    input  wire [8:0]  spr_cur_x,        // posicao atual do sprite spr_idx
    input  wire [7:0]  spr_cur_y
);

    // campos do IR
    wire [4:0]  campo_a = ir[26:22];
    wire [4:0]  rs      = ir[21:17];
    wire [4:0]  rt      = ir[16:12];
    wire [15:0] imm16   = ir[15:0];
    wire [4:0]  opcode  = ir[31:27];

    // banco de registradores
    wire [15:0] val_rs, val_rt, resultado_ula;
    wire [15:0] dado_rf = rf_fonte ? imm16 : resultado_ula;

    banco_registradores u_banco (
        .clk(clk), .reset(reset),
        .ra1(rs), .ra2(rt), .rd1(val_rs), .rd2(val_rt),
        .we(rf_we), .wa(campo_a), .wd(dado_rf)
    );

    // poligonos: cada slot tem 3 vertices, tipo e cor
	 localparam N_SLOTS = 32;
	 reg [8:0] vx [0:N_SLOTS-1][0:2];
	 reg [7:0] vy [0:N_SLOTS-1][0:2];
	 reg [1:0] tipo [0:N_SLOTS-1];
	 reg [7:0] cor  [0:N_SLOTS-1];
	 
	 wire [4:0] slot       = campo_a;
	 
    wire [1:0] vtx        = ir[1:0];
    wire [1:0] vtx_passo  = passo[2:1];                 // passos 0 e 1 = v0, 2 e 3 = v1, 4 e 5 = v2

    // coordenada que o MOVE vai somar (entra no A da ULA)
    reg [15:0] coord_atual;
    always @(*) begin
        if (opcode == 5'd26)                            // SPR_MOVE
            coord_atual = passo[0] ? {8'd0, spr_cur_y} : {7'd0, spr_cur_x};
        else                                            // POLY_MOVE
            coord_atual = passo[0] ? {8'd0, vy[slot][vtx_passo]} : {7'd0, vx[slot][vtx_passo]};
    end

    // ULA
    reg  [15:0] ula_a, ula_b;
    wire [3:0]  flags_ula;
    always @(*) begin
        ula_a = ula_fonte_a ? coord_atual : val_rs;
        case (ula_fonte_b)
            2'd1:    ula_b = imm16;                     // ADDI
            2'd2:    ula_b = val_rs;                    // MOVE, coordenada x
            default: ula_b = val_rt;
        endcase
    end

    ula u_ula (.a(ula_a), .b(ula_b), .op(ula_op), .resultado(resultado_ula), .flags(flags_ula));

    // registradores: flags, scroll, poligonos e o x temporario
    reg [8:0] spr_tmp_x;
    integer s, v;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            flags     <= 4'd0;
            scroll_x  <= 9'd0;
            scroll_y  <= 8'd0;
            spr_tmp_x <= 9'd0;
            for (s = 0; s < N_SLOTS; s = s + 1) begin
                tipo[s] <= 2'd0;                        // desligado
                cor[s]  <= 8'd0;
                for (v = 0; v < 3; v = v + 1) begin
                    vx[s][v] <= 9'd0;
                    vy[s][v] <= 8'd0;
                end
            end
        end else begin
            // AND e OR so mexem em N e Z, soma e subtracao mexem nas 4
            if (flags_we)
                flags <= (ula_op[1]) ? {flags_ula[3:2], flags[1:0]} : flags_ula;

            if (scroll_we) begin
                scroll_x <= val_rs[8:0];
                scroll_y <= val_rt[7:0];
            end

            if (poly_vtx_we && vtx != 2'd3) begin
                vx[slot][vtx] <= val_rs[8:0];
                vy[slot][vtx] <= val_rt[7:0];
            end

            if (poly_cfg_we) begin
                tipo[slot] <= ir[9:8];
                cor[slot]  <= ir[7:0];
            end

            if (poly_coord_we) begin
                if (passo[0]) vy[slot][vtx_passo] <= resultado_ula[7:0];
                else          vx[slot][vtx_passo] <= resultado_ula[8:0];
            end

            if (spr_tmp_we)
                spr_tmp_x <= resultado_ula[8:0];
        end
    end

    // saidas pro fundo
    wire [10:0] linha = {6'd0, campo_a};
    assign tm_wr_en   = tm_we;
    assign tm_wr_addr = (linha << 5) + (linha << 3) + {5'd0, ir[21:16]};   // linha*40 + coluna
    assign tm_wr_data = ir[7:0];

    // saidas pros poligonos
	 assign poly_rd_x0 = vx[poly_rd_slot][0];
	 assign poly_rd_x1 = vx[poly_rd_slot][1];
	 assign poly_rd_x2 = vx[poly_rd_slot][2];
	 assign poly_rd_y0 = vy[poly_rd_slot][0];
	 assign poly_rd_y1 = vy[poly_rd_slot][1];
	 assign poly_rd_y2 = vy[poly_rd_slot][2];
	 assign poly_rd_tipo = tipo[poly_rd_slot];
	 assign poly_rd_cor  = cor[poly_rd_slot];

    // saidas pros sprites
    assign spr_wr_pos  = spr_pos_we;
    assign spr_wr_attr = spr_attr_we;
    assign spr_idx     = campo_a;
    assign spr_x       = spr_pos_fonte ? spr_tmp_x : val_rs[8:0];
    assign spr_y       = spr_pos_fonte ? resultado_ula[7:0] : val_rt[7:0];
    assign spr_attr    = ir[11:0];

endmodule

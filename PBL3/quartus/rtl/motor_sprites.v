// motor de sprites: guarda os 32 sprites e decide qual aparece em cada pixel
//
// o que mudou da fase 1 pra ca:
// - o nucleo escreve por campo: pos_we grava so x e y (SPR_POS e SPR_MOVE),
//   attr_we grava so tile e flags (SPR_ATTR). assim um nao apaga o outro
// - da pra ler a posicao de um sprite (rd_idx -> rd_x, rd_y), o SPR_MOVE
//   precisa disso pra somar o deslocamento
// - atributo BACK (bit 28): 1 = o sprite fica atras dos poligonos
// - no reset todos os sprites ficam desligados
// - a ROM demora 2 ciclos, entao hit e back tambem atrasam 2 ciclos
//   pra chegar junto com a cor
//
// cada sprite ocupa 32 bits:
// x nos bits 8:0, y 16:9, tile 24:17, flip_x 25, flip_y 26, enable 27,
// back 28 (o resto nao e usado)
// se dois sprites se encostam, o de numero menor fica na frente
`timescale 1ns/1ps
module motor_sprites (
    input  wire        clk,
    input  wire        reset,
    // posicao da varredura (vem do vga_driver, 640x480)
    input  wire [9:0]  next_x,
    input  wire [9:0]  next_y,
    // escrita por campo (vem do nucleo)
    input  wire        pos_we,
    input  wire        attr_we,
    input  wire [4:0]  wr_idx,
    input  wire [8:0]  wr_x,
    input  wire [7:0]  wr_y,
    input  wire [11:0] wr_attr,      // back, flip_y, flip_x, enable e o tile
    // leitura da posicao (pro SPR_MOVE)
    input  wire [4:0]  rd_idx,
    output wire [8:0]  rd_x,
    output wire [7:0]  rd_y,
    // ROM de sprites (8192 x 8, demora 2 ciclos)
    output wire [12:0] rom_addr,
    input  wire [7:0]  rom_data,
    // saida pro compositor (2 ciclos depois de next_x/next_y)
    output wire        sprite_ativo,
    output wire [7:0]  sprite_color,
    output wire        sprite_back
);
    wire [8:0] logical_x = next_x[9:1];
    wire [7:0] logical_y = next_y[9:1];

    // tabela dos sprites
    reg [31:0] sprite_ram [0:31];
    integer k;
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            for (k = 0; k < 32; k = k + 1)
                sprite_ram[k] <= 32'd0;              // desliga todos
        end else begin
            if (pos_we) begin
                sprite_ram[wr_idx][8:0]  <= wr_x;
                sprite_ram[wr_idx][16:9] <= wr_y;
            end
            if (attr_we) begin
                sprite_ram[wr_idx][24:17] <= wr_attr[7:0];   // tile
                sprite_ram[wr_idx][27]    <= wr_attr[8];     // enable
                sprite_ram[wr_idx][25]    <= wr_attr[9];     // flip_x
                sprite_ram[wr_idx][26]    <= wr_attr[10];    // flip_y
                sprite_ram[wr_idx][28]    <= wr_attr[11];    // back
            end
        end
    end

    assign rd_x = sprite_ram[rd_idx][8:0];
    assign rd_y = sprite_ram[rd_idx][16:9];

    // ve quais sprites cobrem o pixel atual, um bit por sprite
    wire [31:0] hit_mask;
    wire [4:0]  dx_arr [0:31];
    wire [4:0]  dy_arr [0:31];
    genvar i;
    generate
        for (i = 0; i < 32; i = i + 1) begin : gen_hit
            wire [8:0] spr_x      = sprite_ram[i][8:0];
            wire [7:0] spr_y      = sprite_ram[i][16:9];
            wire       spr_enable = sprite_ram[i][27];
            wire [8:0] diff_x = logical_x - spr_x;
            wire [7:0] diff_y = logical_y - spr_y;
            assign hit_mask[i] = spr_enable && (diff_x < 9'd16) && (diff_y < 8'd16);
            assign dx_arr[i]   = diff_x[4:0];
            assign dy_arr[i]   = diff_y[4:0];
        end
    endgenerate

    // o de numero menor ganha
    reg [4:0] winner_idx;
    reg       winner_hit;
    integer j;
    always @(*) begin
        winner_hit = 1'b0;
        winner_idx = 5'd0;
        for (j = 31; j >= 0; j = j - 1) begin
            if (hit_mask[j]) begin
                winner_hit = 1'b1;
                winner_idx = j[4:0];
            end
        end
    end

    // espelhamento e qual quarto do desenho (igual a fase 1)
    wire [31:0] sel_attr  = sprite_ram[winner_idx];
    wire [7:0]  base_tile = sel_attr[24:17];
    wire        flip_x    = sel_attr[25];
    wire        flip_y    = sel_attr[26];
    wire        back      = sel_attr[28];

    wire [3:0] raw_dx  = dx_arr[winner_idx][3:0];
    wire [3:0] raw_dy  = dy_arr[winner_idx][3:0];
    wire [3:0] local_x = flip_x ? (4'd15 - raw_dx) : raw_dx;
    wire [3:0] local_y = flip_y ? (4'd15 - raw_dy) : raw_dy;

    wire [1:0] sub_tile_quad = {local_y[3], local_x[3]};
    wire [7:0] active_tile   = base_tile + {6'd0, sub_tile_quad};

    wire [7:0] safe_tile = winner_hit ? active_tile : 8'd0;
    wire [3:0] safe_x    = winner_hit ? local_x     : 4'd0;
    wire [3:0] safe_y    = winner_hit ? local_y     : 4'd0;

    assign rom_addr = {safe_tile[6:0], safe_y[2:0], safe_x[2:0]};

    // atrasa 2 ciclos pra alinhar com a ROM
    reg hit_r1, hit_r2, back_r1, back_r2;
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            hit_r1 <= 1'b0; hit_r2 <= 1'b0; back_r1 <= 1'b0; back_r2 <= 1'b0;
        end else begin
            hit_r1  <= winner_hit;  hit_r2  <= hit_r1;
            back_r1 <= back;        back_r2 <= back_r1;
        end
    end

    assign sprite_color = rom_data;
    assign sprite_ativo = hit_r2 && (rom_data != 8'd0);   // cor 0 = transparente
    assign sprite_back  = back_r2;

endmodule

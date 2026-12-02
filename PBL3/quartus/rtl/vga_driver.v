`timescale 1ns/1ps
module vga_driver (
    input wire clock,     // 25 MHz
    input wire reset,     // reset ativo em 1
    input [7:0] color_in, // cor do pixel (RRRGGGBB)
    output [9:0] next_x,  // x do PROXIMO pixel que vai ser desenhado
    output [9:0] next_y,  // y do PROXIMO pixel que vai ser desenhado
    output wire hsync,    // HSYNC pro conector VGA
    output wire vsync,    // VSYNC pro conector VGA
    output [7:0] red,     // vermelho pro DAC do VGA
    output [7:0] green,   // verde pro DAC do VGA
    output [7:0] blue,    // azul pro DAC do VGA
    output sync,          // SYNC pro conector VGA
    output clk,           // clock pro conector VGA
    output blank,         // BLANK pro conector VGA
    output v_ativo        // 1 durante as 480 linhas visiveis (vai pra unidade de quadro)
);

    // tempos da horizontal (em ciclos de clock)
    parameter [9:0] H_ACTIVE  =  10'd639 ;
    parameter [9:0] H_FRONT   =  10'd15 ;
    parameter [9:0] H_PULSE   =  10'd95 ;
    parameter [9:0] H_BACK    =  10'd47 ;

    // tempos da vertical (em linhas)
    parameter [9:0] V_ACTIVE   =  10'd479 ;
    parameter [9:0] V_FRONT    =  10'd9 ;
    parameter [9:0] V_PULSE =  10'd1 ;
    parameter [9:0] V_BACK  =  10'd32 ;

    // nomes pra ficar mais facil de ler
    parameter   LOW     = 1'b0 ;
    parameter   HIGH    = 1'b1 ;

    // estados
    parameter   [7:0]    H_ACTIVE_STATE    = 8'd0 ;
    parameter   [7:0]   H_FRONT_STATE     = 8'd1 ;
    parameter   [7:0]   H_PULSE_STATE   = 8'd2 ;
    parameter   [7:0]   H_BACK_STATE     = 8'd3 ;

    parameter   [7:0]    V_ACTIVE_STATE    = 8'd0 ;
    parameter   [7:0]   V_FRONT_STATE    = 8'd1 ;
    parameter   [7:0]   V_PULSE_STATE   = 8'd2 ;
    parameter   [7:0]   V_BACK_STATE     = 8'd3 ;

    // registradores
    reg              hysnc_reg ;
    reg              vsync_reg ;
    reg     [7:0]   red_reg ;
    reg     [7:0]   green_reg ;
    reg     [7:0]   blue_reg ;
    reg              line_done ;

    // registradores de controle
    reg     [9:0]   h_counter ;
    reg     [9:0]   v_counter ;

    reg     [7:0]    h_state ;
    reg     [7:0]    v_state ;

    // maquina de estados
    always@(posedge clock) begin
        // no reset...
        if (reset) begin
            // zera os contadores
            h_counter   <= 10'd0 ;
            v_counter   <= 10'd0 ;
            // volta os estados pra ACTIVE
            h_state     <= H_ACTIVE_STATE  ;
            v_state     <= V_ACTIVE_STATE  ;
            // baixa o fim de linha
            line_done   <= LOW ;
        end
        else begin
            // horizontal
            if (h_state == H_ACTIVE_STATE) begin
                // conta os pixels e zera no fim da parte visivel
                h_counter <= (h_counter==H_ACTIVE)?10'd0:(h_counter + 10'd1) ;
                // hsync em 1
                hysnc_reg <= HIGH ;
                // baixa o fim de linha
                line_done <= LOW ;
                // muda de estado
                h_state <= (h_counter == H_ACTIVE)?H_FRONT_STATE:H_ACTIVE_STATE ;
            end
            if (h_state == H_FRONT_STATE) begin
                // conta e zera no fim do front porch
                h_counter <= (h_counter==H_FRONT)?10'd0:(h_counter + 10'd1) ;
                // hsync em 1
                hysnc_reg <= HIGH ;
                // muda de estado
                h_state <= (h_counter == H_FRONT)?H_PULSE_STATE:H_FRONT_STATE ;
            end
            if (h_state == H_PULSE_STATE) begin
                // conta e zera no fim do pulso
                h_counter <= (h_counter==H_PULSE)?10'd0:(h_counter + 10'd1) ;
                // hsync em 0
                hysnc_reg <= LOW ;
                // muda de estado
                h_state <= (h_counter == H_PULSE)?H_BACK_STATE:H_PULSE_STATE ;
            end
            if (h_state == H_BACK_STATE) begin
                // conta e zera no fim do back porch
                h_counter <= (h_counter==H_BACK)?10'd0:(h_counter + 10'd1) ;
                // hsync em 1
                hysnc_reg <= HIGH ;
                // muda de estado
                h_state <= (h_counter == H_BACK)?H_ACTIVE_STATE:H_BACK_STATE ;
                // avisa que a linha acabou (1 ciclo antes, por causa da troca de estado sincrona)
                line_done <= (h_counter == (H_BACK-1))?HIGH:LOW ;
            end
            // vertical
            if (v_state == V_ACTIVE_STATE) begin
                // conta uma linha no fim de cada linha e zera quando muda de estado
                v_counter<=(line_done==HIGH)?((v_counter==V_ACTIVE)?10'd0:(v_counter+10'd1)):v_counter ;
                // vsync em 1 na parte visivel
                vsync_reg <= HIGH ;
                // so muda de estado no fim de uma linha
                v_state<=(line_done==HIGH)?((v_counter==V_ACTIVE)?V_FRONT_STATE:V_ACTIVE_STATE):V_ACTIVE_STATE ;
            end
            if (v_state == V_FRONT_STATE) begin
                // conta uma linha no fim de cada linha e zera quando muda de estado
                v_counter<=(line_done==HIGH)?((v_counter==V_FRONT)?10'd0:(v_counter + 10'd1)):v_counter ;
                // vsync em 1 no front porch
                vsync_reg <= HIGH ;
                // muda de estado
                v_state<=(line_done==HIGH)?((v_counter==V_FRONT)?V_PULSE_STATE:V_FRONT_STATE):V_FRONT_STATE;
            end
            if (v_state == V_PULSE_STATE) begin
                // conta uma linha no fim de cada linha e zera quando muda de estado
                v_counter<=(line_done==HIGH)?((v_counter==V_PULSE)?10'd0:(v_counter + 10'd1)):v_counter ;
                // vsync em 0 no pulso
                vsync_reg <= LOW ;
                // muda de estado
                v_state<=(line_done==HIGH)?((v_counter==V_PULSE)?V_BACK_STATE:V_PULSE_STATE):V_PULSE_STATE;
            end
            if (v_state == V_BACK_STATE) begin
                // conta uma linha no fim de cada linha e zera quando muda de estado
                v_counter<=(line_done==HIGH)?((v_counter==V_BACK)?10'd0:(v_counter + 10'd1)):v_counter ;
                // vsync em 1 no back porch
                vsync_reg <= HIGH ;
                // muda de estado
                v_state<=(line_done==HIGH)?((v_counter==V_BACK)?V_ACTIVE_STATE:V_BACK_STATE):V_BACK_STATE ;
            end

            // cor de saida: so manda cor na parte visivel
            red_reg<=(h_state==H_ACTIVE_STATE)?((v_state==V_ACTIVE_STATE)?{color_in[7:5],5'd0}:8'd0):8'd0 ;
            green_reg<=(h_state==H_ACTIVE_STATE)?((v_state==V_ACTIVE_STATE)?{color_in[4:2],5'd0}:8'd0):8'd0 ;
            blue_reg<=(h_state==H_ACTIVE_STATE)?((v_state==V_ACTIVE_STATE)?{color_in[1:0],6'd0}:8'd0):8'd0 ;

        end
    end
    // saidas pro conector VGA
    assign hsync = hysnc_reg ;
    assign vsync = vsync_reg ;
    assign red = red_reg ;
    assign green = green_reg ;
    assign blue = blue_reg ;
    assign clk = clock ;
    assign sync = 1'b0 ;
    assign blank = hysnc_reg & vsync_reg ;
    // x e y que vao valer no proximo ciclo
    assign next_x = (h_state==H_ACTIVE_STATE)?h_counter:10'd0 ;
    assign next_y = (v_state==V_ACTIVE_STATE)?v_counter:10'd0 ;
    // avisa a unidade de quadro se esta na parte visivel na vertical
    assign v_ativo = (v_state==V_ACTIVE_STATE);

endmodule
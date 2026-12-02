/*
 * copro.h - funcoes do driver do coprocessador
 *
 * o codigo de verdade esta em assembly (driver_copro.s), esse arquivo
 * so diz pro C quais funcoes existem. pra compilar junto:
 *   gcc -o programa programa.c driver_copro.s
 *
 * as funcoes que devolvem int dao 0 quando deu certo e -1 quando o
 * coprocessador nao respondeu (por exemplo, FPGA sem o .sof gravado)
 */
#ifndef COPRO_H
#define COPRO_H
#include <stdint.h>

/* bits do pio_status */
#define COPRO_ST_BUSY   (1u << 0)   /* UC trabalhando (ou restaurando o fundo) */
#define COPRO_ST_DONE   (1u << 1)   /* fila vazia e UC parada */
#define COPRO_ST_FULL   (1u << 2)   /* fila cheia */
#define COPRO_ST_EMPTY  (1u << 3)   /* fila vazia */
#define COPRO_ST_ACK    (1u << 4)   /* ack do handshake */
#define COPRO_ST_VBLANK (1u << 5)   /* tela no vblank */
#define COPRO_ST_ERR    (1u << 6)   /* chegou opcode invalido (fica ate o reset) */
#define COPRO_FLAGS(s)  (((s) >> 8) & 0xF)      /* flags N Z C V */
#define COPRO_FILA(s)   (((s) >> 16) & 0x3F)    /* quantas instrucoes tem na fila */

/* constantes das instrucoes */
#define COPRO_OFF  0                /* tipos de poligono (POLY_CFG), slots de 0 a 31 */
#define COPRO_RECT 1                /* no retangulo o vertice 0 e o canto de cima a esquerda e o 1 o de baixo a direita */
#define COPRO_TRI  2
#define COPRO_EN   1                /* flags do sprite (SPR_ATTR) */
#define COPRO_FX   2                /* espelha na horizontal */
#define COPRO_FY   4                /* espelha na vertical */
#define COPRO_BACK 8                /* fica atras dos poligonos */

/* funcoes basicas */
int      copro_abre(void);          /* 0 ok, -1 sem acesso ao /dev/mem (rodar com sudo), -2 erro no mmap */
void     copro_fecha(void);
void     copro_reinicia(void);      /* reseta: apaga tudo e o fundo volta ao inicial */
uint32_t copro_status(void);
int      copro_envia(uint32_t instrucao);                         /* manda 1 instrucao */
int      copro_envia_bloco(const uint32_t *inicio, const uint32_t *fim);
int      copro_espera_fim(void);    /* espera terminar tudo que foi mandado */

/*
 * funcoes prontas (cada uma manda de 1 a 3 instrucoes)
 * as que recebem x e y usam r1 e r2 do coprocessador pra guardar os valores:
 * LI r1, x / LI r2, y / instrucao
 */
int copro_li(int rd, int valor);                          /* LI rd, valor */
int copro_espera_quadro(void);                            /* WAITV */
int copro_tile(int lin, int col, int tile);               /* SET_TILE */
int copro_scroll(int x, int y);                           /* SET_SCROLL */
int copro_vertice(int slot, int v, int x, int y);         /* POLY_VTX */
int copro_poligono(int slot, int tipo, int cor);          /* POLY_CFG */
int copro_move_poligono(int slot, int dx, int dy);        /* POLY_MOVE */
int copro_sprite_pos(int n, int x, int y);                /* SPR_POS */
int copro_sprite_attr(int n, int tile, int flags);        /* SPR_ATTR */
int copro_move_sprite(int n, int dx, int dy);             /* SPR_MOVE */

/*
 * historico: o driver guarda as ultimas 64 palavras enviadas
 * zere copro_hist_n pra comecar de novo (o menu usa isso pra mostrar
 * as instrucoes que foram geradas)
 */
extern uint32_t copro_hist[64];
extern int      copro_hist_n;

/* monta a palavra da instrucao (pra quem quiser usar copro_envia direto) */
#define COPRO_R(op, a, b, c)  (((uint32_t)(op) << 27) | ((uint32_t)(a) << 22) | \
                               ((uint32_t)(b) << 17) | ((uint32_t)(c) << 12))
#define ISA_LI(rd, imm)           (COPRO_R(1, rd, 0, 0) | ((uint32_t)(imm) & 0xFFFF))
#define ISA_ADD(rd, rs, rt)       COPRO_R(2, rd, rs, rt)
#define ISA_SUB(rd, rs, rt)       COPRO_R(3, rd, rs, rt)
#define ISA_ADDI(rd, rs, imm)     (COPRO_R(4, rd, rs, 0) | ((uint32_t)(imm) & 0x1FFFF))
#define ISA_AND(rd, rs, rt)       COPRO_R(5, rd, rs, rt)
#define ISA_OR(rd, rs, rt)        COPRO_R(6, rd, rs, rt)
#define ISA_WAITV                 COPRO_R(7, 0, 0, 0)
#define ISA_SET_TILE(l, c, t)     (COPRO_R(8, l, 0, 0) | ((uint32_t)(c) << 16) | ((t) & 0xFF))
#define ISA_SET_SCROLL(rs, rt)    COPRO_R(9, 0, rs, rt)
#define ISA_POLY_VTX(s, v, rs, rt) (COPRO_R(16, s, rs, rt) | ((v) & 3))
#define ISA_POLY_CFG(s, tp, cor)  (COPRO_R(17, s, 0, 0) | ((uint32_t)(tp) << 8) | ((cor) & 0xFF))
#define ISA_POLY_MOVE(s, rs, rt)  COPRO_R(18, s, rs, rt)
#define ISA_SPR_POS(n, rs, rt)    COPRO_R(24, n, rs, rt)
#define ISA_SPR_ATTR(n, t, flags) (COPRO_R(25, n, 0, 0) | ((uint32_t)((flags) & 15) << 8) | ((t) & 0xFF))
#define ISA_SPR_MOVE(n, rs, rt)   COPRO_R(26, n, rs, rt)

#endif

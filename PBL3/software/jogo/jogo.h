/*
 * jogo.h - coisas que todos os arquivos do jogo usam
 *
 * o jogo: la em cima, num predio de vigas, o professor joga pecas de hardware
 * (CPU, memoria RAM, HD e disquete). o aluno comeca embaixo e tem que subir
 * pelas escadas desviando das pecas ate pegar o diploma. as pecas rolam pelas
 * vigas e caem na caixa de componentes, no canto de baixo a direita.
 * quando 3 ou mais pecas iguais se encostam na caixa, elas somem e dao pontos.
 * se a caixa encher, perdeu. cada diploma e um semestre, e quem pega o do
 * 10o semestre se forma
 *
 * tudo que aparece na tela e desenhado pelo coprocessador (tiles, sprites
 * e poligonos). o jogo nao mexe nos registradores, so chama as funcoes
 * do copro.h
 */
#ifndef JOGO_H
#define JOGO_H
#include <stdint.h>

/* tela e fase */
#define TELA_W      320
#define TELA_H      240
#define N_VIGAS     5                 /* 0 = chao, 4 = viga de cima */
#define N_SEMESTRES 10                /* pegou o diploma do 10o, se formou */

/* y da parte de cima de cada viga, do chao pra cima */
extern const int VIGA_Y[N_VIGAS];     /* 224, 184, 144, 104, 64 */
#define VIGA_X0     16                /* as vigas 1 a 4 vao de x=16 ate x=264 */
#define VIGA_X1     264
#define BARREIRA_X  252               /* lombada no chao, antes da caixa */

/* o professor (32x32) anda na viga de cima, so na metade da esquerda */
#define PROF_Y      32                /* VIGA_Y[4] - 32 */
#define PROF_XMIN   24
#define PROF_XMAX   150
#define DIPLOMA_X   256

/* caixa de componentes (onde os grupos somem) */
#define POCO_COLS   3
#define POCO_LINS   4
#define POCO_X      272               /* a celula (c,l) fica em x = POCO_X + 16*c */
#define POCO_Y_BASE 224               /* fundo da caixa (em cima do chao) */
#define GRUPO_MIN   3                 /* quantas pecas iguais precisa pra sumir */

/* pecas que o professor joga */
#define MAX_PECAS   6
#define N_TIPOS_MAX 4                 /* CPU, RAM, HD, disquete */

typedef struct {
    int   ativa;
    int   tipo;                       /* 0 a 3 (posicao em PECA_DESENHO) */
    float x, y, vy;
    int   dir;                        /* +1 direita, -1 esquerda */
    int   caindo;
    int   viga;                       /* em qual viga esta rolando */
    int   pulada;                     /* o aluno ja ganhou ponto pulando essa */
    int   viu_escada;                 /* ja decidiu se desce a escada dessa viga */
} Peca;

/* aluno */
typedef struct {
    float x, y, vy;
    int   no_chao;                    /* esta em cima de uma viga */
    int   na_escada;
    int   andando;                    /* andou nesse quadro (pra animar o passo) */
    int   esc_topo, esc_fundo;        /* na escada: y dos pes em cima e embaixo */
    int   olhando_esq;
    int   invulneravel;               /* quadros que ainda faltam piscando */
} Aluno;

/* estados do jogo */
typedef enum { ABERTURA, MENU, PARTIDA, PAUSA, FIM } Estado;

/* estado geral */
typedef struct {
    Estado estado;
    int    fase;                      /* semestre: 1, 2, 3... */
    int    vidas;
    long   pontos;
    int    opcao_menu;                /* 0 = iniciar, 1 = sair */

    Aluno  aluno;
    Peca   peca[MAX_PECAS];
    int    poco[POCO_COLS][POCO_LINS];   /* -1 vazio, 0 a 3 = tipo da peca */
    int    n_poco;                       /* quantas celulas estao ocupadas */

    float  prof_x;                    /* posicao do professor */
    int    prof_dir;
    int    prof_arremessa;            /* quadros que faltam na pose de arremesso */
    int    solta_em;                  /* quadros ate jogar a proxima peca */
    int    solta_total;               /* tempo atual entre um arremesso e outro */

    int    explosao_t;                /* quadros que faltam da faisca */
    int    explosao_x, explosao_y;    /* centro da faisca */
    int    estilhaca;                 /* 1 = soltar estilhacos nesse quadro */
    int    formado;                   /* 1 = se formou (ganhou o jogo) */
    int    quadro;                    /* conta os quadros da partida */
} Jogo;

extern Jogo J;

/* entrada (entrada.c) */
typedef struct {
    int esq, dir, cima, baixo;        /* teclas seguradas */
    int pulo, enter, pausa, reinicia, sair;   /* apertadas nesse quadro */
    int pula_fase;                    /* F na pausa: pula o semestre (pra apresentacao) */
    int mouse_x, mouse_y;             /* posicao do cursor na tela */
    int clique;                       /* clicou com o botao esquerdo nesse quadro */
    double t_evento_ms;               /* hora em que chegou o 1o evento do quadro (0 = nenhum) */
} Entrada;

int  entrada_abre(void);              /* acha o teclado e o mouse e cria as threads */
void entrada_le(Entrada *e);          /* copia o que as threads de entrada leram */
void entrada_fecha(void);             /* para as threads e fecha os dispositivos */

/* fase e texto (fase.c) */
void fase_desenha(int fase);          /* desenha o tilemap todo da fase */
void texto(int lin, int col, const char *s);      /* usa a fonte que esta nos tiles 160 em diante */
void texto_apaga(int lin, int col, int n);
void hud_atualiza(void);              /* pontos, vidas e semestre (so o que mudou) */
void hud_reseta(void);
int  tile_solido(int px, int py);     /* 1 se (px,py) e viga, chao ou lombada */
int  escada_em(int px, int py);       /* 1 se tem escada nesse ponto */

/* poligonos (efeitos.c) */
void efeitos_desliga_todos(void);     /* desliga os 32 slots */
void efeitos_nova_fase(void);         /* lousa e cursor, e zera os efeitos */
void efeitos_quadro(int mouse_x, int mouse_y);   /* tudo que muda no quadro */
void cursor_liga(void);
void cursor_envia(int mx, int my);
void lousa_desenha(void);
void estilhacos_apaga(void);
void confetes_inicia(void);           /* tela de formatura */
void confetes_passo(int quadro);

/* logica (logica.c) */
void logica_nova_partida(void);
void logica_nova_fase(void);
void logica_perdeu_vida(void);        /* tira as pecas e coloca o aluno no comeco */
/* devolve 0 nada, 1 perdeu vida, 2 pegou o diploma, 3 caixa encheu */
int  logica_passo(const Entrada *e);

/* numeros dos sprites (usados no SPR_POS e SPR_ATTR) */
#define SPR_ALUNO    0
#define SPR_DIPLOMA  1
#define SPR_PROF0    2                /* 2 a 5 = professor (4 pedacos de 16x16) */
#define SPR_PECA0    6                /* 6 a 11 = pecas rolando */
#define SPR_FAISCA   12
#define SPR_POCO0    13               /* 13 a 24 = celulas da caixa */

/*
 * desenhos da ROM de sprites (o SPR_ATTR recebe desenho*4)
 * feitos pelo ferramentas/gera_sprites_jogo.py
 */
#define DES_PROF_PARADO    0          /* 0 a 3: cima esq, cima dir, baixo esq, baixo dir */
#define DES_PROF_ARREMESSA 4          /* 4 a 7: mesma ordem */
#define DES_ALUNO_PARADO   8
#define DES_ALUNO_ANDA     9
#define DES_ALUNO_ESCADA   10
#define DES_DIPLOMA        15
#define DES_FAISCA         16

/*
 * slots de poligono (o slot menor fica na frente)
 * eles sao desenhados no framebuffer da camada de poligonos, que fica
 * na frente do fundo e atras dos sprites
 */
#define PL_CURSOR_H   0               /* cursor do mouse: risco horizontal */
#define PL_CURSOR_V   1               /* risco vertical */
#define PL_ESTILHACO0 2               /* 2 a 7: estilhacos (triangulos) */
#define N_ESTILHACOS  6
#define PL_FURIA0     8               /* 8 e 9: raios de raiva do professor */
#define PL_SETA0      10              /* 10 e 11: setas de ajuda (1o semestre) */
#define PL_BARRA_CX   12              /* barra que mostra o quanto a caixa esta cheia */
#define PL_GIZ        13              /* giz na lousa: tempo ate o proximo arremesso */
#define PL_LOUSA      14              /* lousa verde atras do professor */
#define PL_MOLDURA    15              /* moldura de madeira da lousa */
#define PL_CONFETE0   16              /* 16 a 31: confetes da formatura */
#define N_CONFETES    16
extern const int PECA_DESENHO[N_TIPOS_MAX];   /* CPU, RAM, HD, disquete */
extern const char *PECA_NOME[N_TIPOS_MAX];

#endif

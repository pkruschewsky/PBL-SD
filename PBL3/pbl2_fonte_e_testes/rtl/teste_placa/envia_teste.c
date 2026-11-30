/* ============================================================================
 * envia_teste.c
 * Programa de TESTE para o ARM (HPS): envia palavras de 32 bits para a
 * unidade de busca do coprocessador, usando o handshake de 4 fases.
 *
 * (O PBL pede o programa final em Assembly ARM; este em C serve so para
 *  validar o caminho ARM -> PIO -> FPGA o quanto antes.)
 *
 * Compilar na placa:   gcc -o envia envia_teste.c
 * Usar:
 *   sudo ./envia                     envia o programa de exemplo (19 palavras)
 *   sudo ./envia C014B000 38000000   envia as palavras dadas (hexadecimal)
 *   sudo ./envia status              so mostra o registrador de status
 *
 * IMPORTANTE: confira os offsets abaixo com os enderecos que o Platform
 * Designer atribuiu (aba "Address Map" ou arquivo hps_0.h gerado com
 *   sopc-create-header-files "./soc_system.sopcinfo" --single hps_0.h --module hps_0 )
 * ========================================================================== */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/mman.h>

#define LW_BRIDGE_BASE   0xFF200000
#define LW_BRIDGE_SPAN   0x00005000

#define PIO_INSTR_BASE   0x00      /* saida, 32 bits: palavra da instrucao   */
#define PIO_CTRL_BASE    0x10      /* saida, 2 bits: [0] valid, [1] reset    */
#define PIO_STATUS_BASE  0x20      /* entrada, 32 bits: status do coprocessador */

/* bits do registrador de status (mesmos da planilha da ISA) */
#define ST_BUSY     (1u << 0)
#define ST_DONE     (1u << 1)
#define ST_FULL     (1u << 2)
#define ST_EMPTY    (1u << 3)
#define ST_ACK      (1u << 4)

#define LIMITE_ESPERA 1000000      /* evita travar para sempre se algo falhar */

static volatile uint32_t *pio_instr, *pio_ctrl, *pio_status;

static void mostra_status(void)
{
    uint32_t s = *pio_status;
    printf("  status=0x%08X  fila=%2u  ack=%u full=%u empty=%u done=%u busy=%u\n",
           s, (s >> 16) & 0x3F, !!(s & ST_ACK), !!(s & ST_FULL),
           !!(s & ST_EMPTY), !!(s & ST_DONE), !!(s & ST_BUSY));
}

/* espera ate (status & mascara) == valor; devolve 0 se ok, -1 se estourou */
static int espera(uint32_t mascara, uint32_t valor, const char *o_que)
{
    long i;
    for (i = 0; i < LIMITE_ESPERA; i++)
        if ((*pio_status & mascara) == valor) return 0;
    printf("  ERRO: tempo esgotado esperando %s\n", o_que);
    mostra_status();
    return -1;
}

/* handshake de 4 fases: valid sobe -> ack sobe -> valid desce -> ack desce */
static int envia_palavra(uint32_t palavra)
{
    if (espera(ST_FULL, 0, "espaco na fila (fifo_full = 0)")) return -1;
    if (espera(ST_ACK, 0, "ack = 0 antes de enviar")) return -1;
    *pio_instr = palavra;                       /* 1. palavra no PIO          */
    *pio_ctrl  = 0x1;                           /*    valid = 1               */
    if (espera(ST_ACK, ST_ACK, "ack = 1")) {    /* 2. FPGA gravou na fila     */
        *pio_ctrl = 0x0;
        return -1;
    }
    *pio_ctrl = 0x0;                            /* 3. valid = 0               */
    if (espera(ST_ACK, 0, "ack = 0 no fim")) return -1;  /* 4. ack desce      */
    return 0;
}

static const uint32_t programa_exemplo[] = {
    0x40000003, /* SET_TILE   0, 0, 3          */
    0x48000000, /* SET_SCROLL r0, r0           */
    0x084000A0, /* LI         r1, 160          */
    0x08800028, /* LI         r2, 40           */
    0x80022000, /* POLY_VTX   0, 0, r1, r2     */
    0x08400078, /* LI         r1, 120          */
    0x08800078, /* LI         r2, 120          */
    0x80022001, /* POLY_VTX   0, 1, r1, r2     */
    0x084000C8, /* LI         r1, 200          */
    0x80022002, /* POLY_VTX   0, 2, r1, r2     */
    0x880002E0, /* POLY_CFG   0, TRI, 224      */
    0x0A800064, /* LI         r10, 100         */
    0x0AC00050, /* LI         r11, 80          */
    0x0B000002, /* LI         r12, 2           */
    0xC014B000, /* SPR_POS    0, r10, r11      */
    0xC8000104, /* SPR_ATTR   0, 4, EN         */
    0x38000000, /* WAITV                       */
    0x1294C000, /* ADD        r10, r10, r12    */
    0xC014B000, /* SPR_POS    0, r10, r11      */
};

int main(int argc, char *argv[])
{
    int fd, i, n_ok = 0;
    void *lw;

    if ((fd = open("/dev/mem", O_RDWR | O_SYNC)) == -1) {
        printf("ERRO: nao abriu /dev/mem (rode com sudo)\n");
        return 1;
    }
    lw = mmap(NULL, LW_BRIDGE_SPAN, PROT_READ | PROT_WRITE, MAP_SHARED, fd, LW_BRIDGE_BASE);
    if (lw == MAP_FAILED) {
        printf("ERRO: mmap falhou\n");
        close(fd);
        return 1;
    }
    pio_instr  = (volatile uint32_t *)((char *)lw + PIO_INSTR_BASE);
    pio_ctrl   = (volatile uint32_t *)((char *)lw + PIO_CTRL_BASE);
    pio_status = (volatile uint32_t *)((char *)lw + PIO_STATUS_BASE);

    *pio_ctrl = 0x0;                            /* garante valid = 0 */
    printf("Status inicial:\n");
    mostra_status();

    if (argc == 2 && strcmp(argv[1], "status") == 0) {
        /* so mostrar o status */
    } else if (argc > 1) {
        for (i = 1; i < argc; i++) {
            uint32_t p = (uint32_t)strtoul(argv[i], NULL, 16);
            printf("Enviando 0x%08X ...\n", p);
            if (envia_palavra(p) == 0) { n_ok++; mostra_status(); }
            else break;
        }
    } else {
        int n = sizeof(programa_exemplo) / sizeof(programa_exemplo[0]);
        for (i = 0; i < n; i++) {
            printf("[%2d] Enviando 0x%08X ...\n", i, programa_exemplo[i]);
            if (envia_palavra(programa_exemplo[i]) == 0) { n_ok++; mostra_status(); }
            else break;
        }
    }
    printf("Palavras aceitas pela FPGA: %d\n", n_ok);

    munmap(lw, LW_BRIDGE_SPAN);
    close(fd);
    return 0;
}

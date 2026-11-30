/* ============================================================================
 * hardware_falso.c - simula, NO PC, os 3 PIOs + o handshake da unidade de busca
 *
 * Serve para testar o demo_arm.s (rodando no emulador qemu-arm) sem a placa:
 * o programa ARM, montado com TESTE_PC, mapeia o arquivo pio_falso.bin no lugar
 * do /dev/mem; este programa mapeia o MESMO arquivo e responde como o FPGA:
 *
 *   valid=1 e ack=0  -> grava a palavra do pio_instr no log e sobe ack
 *   valid=0 e ack=1  -> desce ack
 *   ctrl bit1        -> reset (registra "RESET" no log)
 *
 * De vez em quando finge que a fila esta cheia (bit full) para exercitar a
 * espera do programa ARM.
 *
 * Modo "fila" (3o argumento): simula tambem a FIFO de 32 instrucoes e a UC,
 * que executa cada instrucao na hora mas fica parada em cada WAITV ate o
 * proximo quadro (a cada 16,7 ms). O status passa a mostrar a fila
 * (bits 21:16), full, empty, busy e done como no hardware de verdade.
 *
 * Uso:  ./hardware_falso pio_falso.bin palavras.log [fila]   (Ctrl+C / kill para parar)
 * ========================================================================== */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <signal.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/mman.h>
#include <string.h>
#include <sys/time.h>

#define SPAN 0x5000
#define ST_BUSY  (1u << 0)
#define ST_DONE  (1u << 1)
#define ST_FULL  (1u << 2)
#define ST_EMPTY (1u << 3)
#define ST_ACK   (1u << 4)

static volatile sig_atomic_t parar = 0;

static double agora_ms(void)
{
    struct timeval t;
    gettimeofday(&t, NULL);
    return t.tv_sec * 1000.0 + t.tv_usec / 1000.0;
}
static void trata_sinal(int s) { (void)s; parar = 1; }

int main(int argc, char *argv[])
{
    if (argc < 3) { fprintf(stderr, "uso: %s pio_falso.bin palavras.log\n", argv[0]); return 1; }
    int fd = open(argv[1], O_RDWR | O_CREAT | O_TRUNC, 0644);
    if (fd < 0 || ftruncate(fd, SPAN) != 0) { perror("arquivo"); return 1; }
    volatile uint32_t *m = mmap(NULL, SPAN, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (m == MAP_FAILED) { perror("mmap"); return 1; }
    volatile uint32_t *instr = m + 0x00 / 4, *ctrl = m + 0x10 / 4, *status = m + 0x20 / 4;
    FILE *log = fopen(argv[2], "w");
    signal(SIGTERM, trata_sinal); signal(SIGINT, trata_sinal);

    int modo_fila = (argc > 3 && strcmp(argv[3], "fila") == 0);
    uint32_t fila[32];
    int ini = 0, n = 0, parado_waitv = 0;
    double t0 = agora_ms(), libera = 0;
    *status = ST_DONE | ST_EMPTY;          /* coprocessador ocioso */
    long palavras = 0, cheia_ate = 0, voltas = 0, violacoes = 0;
    int em_reset = 0, em_violacao = 0;
    while (modo_fila && !parar) {
        uint32_t c = *ctrl, s = *status & ST_ACK;
        double t = agora_ms();
        if (c & 2) {                                   /* reset */
            if (!em_reset) { fprintf(log, "RESET\n"); fflush(log); }
            em_reset = 1; n = 0; parado_waitv = 0;
            *status = ST_DONE | ST_EMPTY;
            continue;
        }
        em_reset = 0;
        /* UC: executa da fila; WAITV segura ate o proximo quadro */
        if (parado_waitv && t >= libera) parado_waitv = 0;
        while (!parado_waitv && n > 0) {
            uint32_t w = fila[ini]; ini = (ini + 1) % 32; n--;
            if ((w >> 27) == 7) {                      /* WAITV */
                double quadro = 1000.0 / 60.0;
                libera = t0 + ((long)((t - t0) / quadro + 1e-3) + 1) * quadro;   /* +1e-3: na fronteira, vai para o PROXIMO quadro */
                parado_waitv = 1;
            }
        }
        /* unidade de busca: aceita a palavra se ha espaco */
        if ((c & 1) && !(s & ST_ACK) && n < 32) {
            fila[(ini + n) % 32] = *instr; n++;
            fprintf(log, "%08X\n", *instr); fflush(log);
            palavras++;
            s |= ST_ACK;
        } else if (!(c & 1) && (s & ST_ACK)) {
            s &= ~ST_ACK;
        }
        if (n == 32) s |= ST_FULL;
        if (n == 0) s |= ST_EMPTY;
        if (parado_waitv || n > 0) s |= ST_BUSY; else if (n == 0) s |= ST_DONE;
        *status = s | ((uint32_t)n << 16);
    }

    while (!modo_fila && !parar) {
        uint32_t c = *ctrl, s = *status;
        voltas++;
        if (c & 2) {                           /* reset */
            if (!em_reset) { fprintf(log, "RESET\n"); fflush(log); }
            em_reset = 1;
            *status = ST_DONE | ST_EMPTY;
            continue;
        }
        em_reset = 0;
        if (cheia_ate && voltas >= cheia_ate) { s &= ~ST_FULL; cheia_ate = 0; }
        if (!(c & 1)) em_violacao = 0;
        if ((c & 1) && !(s & ST_ACK)) {         /* nova palavra */
            if (s & ST_FULL) {                  /* o ARM NAO deveria subir valid com a fila cheia */
                if (!em_violacao) violacoes++;  /* conta cada ocorrencia uma vez so */
                em_violacao = 1;
                *status = s; continue;
            }
            fprintf(log, "%08X\n", *instr);
            fflush(log);
            palavras++;
            s |= ST_ACK;
            if (palavras % 37 == 0) { s |= ST_FULL; cheia_ate = voltas + 20000; }  /* finge fila cheia */
        } else if (!(c & 1) && (s & ST_ACK)) {
            s &= ~ST_ACK;
        }
        *status = s;
    }
    fprintf(stderr, "hardware_falso: %ld palavras recebidas, %ld violacoes do protocolo\n", palavras, violacoes);
    fclose(log);
    munmap((void *)m, SPAN);
    close(fd);
    return 0;
}

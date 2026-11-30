# Teste de bancada da unidade de busca (DE1-SoC)

Objetivo: provar na placa que uma instrução sai do ARM, passa pela ponte e pelo PIO,
atravessa o handshake, entra na fila e chega ao IR. O resultado aparece nos displays HEX.

## Arquivos

| Arquivo | Para quê |
|---|---|
| `teste_busca_placa.v` | Módulo de teste (HEX, LEDs, botões e "ARM simulado") |
| `unidade_busca.v`, `fifo_instr.v` | O que está sendo testado (pasta `rtl/`) |
| `teste_sem_hps_top.v` | Plano B: top-level sem HPS |
| `envia_teste.c` | Programa do ARM que envia as palavras |

## Plano B primeiro (5 min de compilação, sem HPS)

Serve para confirmar que a unidade de busca funciona no hardware, isolando qualquer
problema de Platform Designer.

1. No projeto da fase 1, adicione ao projeto: `fifo_instr.v`, `unidade_busca.v`,
   `teste_busca_placa.v` e `teste_sem_hps_top.v`.
2. Selecione `teste_sem_hps_top.v` → **Project → Set as Top-Level Entity**.
3. Compile e grave o `.sof`.
4. Teste:
   - `KEY[0]`: reset. Esperado: **LEDR[2]** aceso (fila vazia), displays em `000000`.
   - Aperte `KEY[3]` 3 vezes. Esperado: LEDR[9:4] = `000011` (3 na fila), LEDR[2] apagado.
   - Aperte `KEY[1]`. Esperado: displays `400000` (`SW[0]=0`) e `000003` (`SW[0]=1`)
     → IR = `0x40000003` = `SET_TILE 0, 0, 3`.
   - `KEY[1]` de novo: `480000` (`SET_SCROLL r0, r0`). De novo: `084000` / `4000A0` (`LI r1, 160`).
   - Com a fila vazia, `KEY[1]` não muda o display.

## Plano A: ARM de verdade (HPS + PIOs)

### 1. Platform Designer (no projeto do lab, `soc_system.qsys`)

Adicione 3 componentes **PIO (Parallel I/O)**, ligando `clk`, `reset` e o `s1` de cada um
ao `h2f_lw_axi_master` do `hps_0`, como no lab:

| Nome | Width | Direction | Exportar `external_connection` como |
|---|---|---|---|
| `pio_instr` | 32 | Output | `pio_instr_external_connection` |
| `pio_ctrl` | 2 | Output | `pio_ctrl_external_connection` |
| `pio_status` | 32 | Input | `pio_status_external_connection` |

Endereços sugeridos: `pio_instr` = `0x0000`, `pio_ctrl` = `0x0010`, `pio_status` = `0x0020`.
Se o Platform Designer der outros, **atualize os `#define` no `envia_teste.c`**.
Depois: **Generate HDL**.

### 2. Top-level do projeto do lab

Declare os fios e acrescente as 3 linhas na instância `soc_system u0`
(confira os nomes em *Generate → Show Instantiation Template*):

```verilog
wire [31:0] pio_instr;
wire [1:0]  pio_ctrl;
wire [31:0] pio_status;

soc_system u0 (
    .pio_instr_external_connection_export  (pio_instr),
    .pio_ctrl_external_connection_export   (pio_ctrl),
    .pio_status_external_connection_export (pio_status),
    // ... resto igual ao lab (clk_clk, reset_reset_n, memory_*, hps_0_hps_io_*)
);

teste_busca_placa u_teste (
    .CLOCK_50(CLOCK_50), .KEY(KEY), .SW(SW),
    .pio_instr(pio_instr), .pio_ctrl(pio_ctrl), .pio_status(pio_status),
    .LEDR(LEDR),
    .HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2), .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5)
);
```

Se o top do lab já liga `LEDR`/`SW` a `pio_led`/`pio_sw`, remova essas duas ligações
(ou os dois PIOs) para não haver dois drivers no `LEDR`.

Adicione ao projeto `fifo_instr.v`, `unidade_busca.v` e `teste_busca_placa.v`, compile e grave.

### 3. Lado ARM

Copie `envia_teste.c` para a placa e rode:

```
gcc -o envia envia_teste.c
sudo ./envia status            # deve mostrar fila=0 empty=1
sudo ./envia C014B000          # fila=1; LEDR[9:4] = 000001
```

Na placa: `SW[9] = 0` (fonte = PIOs). Aperte `KEY[1]` → displays `C014B0`.

```
sudo ./envia                   # envia as 19 palavras do programa de exemplo
```

Cada `KEY[1]` mostra a próxima palavra no display, na mesma ordem da lista.

## O que olhar se algo der errado

| Sintoma | Provável causa |
|---|---|
| `./envia status` mostra `0x00000000` com tudo zerado | offset de `pio_status` errado, ou PIO não ligado ao `h2f_lw_axi_master` |
| "tempo esgotado esperando ack = 1" | `pio_ctrl` com offset errado, ou `SW[9]` = 1 (fonte errada) |
| fila sobe mas o display mostra outra palavra | offset de `pio_instr` errado |
| funciona no plano B mas não no A | problema na parte Platform Designer / top-level |

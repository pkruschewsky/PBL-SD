# coprocessador_pbl2 (v2) — coprocessador gráfico completo

Projeto Quartus com HPS + 3 PIOs + **coprocessador completo**:
unidade de busca → unidade de controle → datapath → motores da fase 1 → VGA.

## O que mudou em relação à v1 (teste da unidade de busca)

| Arquivo | Mudança |
|---|---|
| `ghrd_top.v` | o `teste_busca_placa` saiu; entraram `coprocessador_top` (ligado ao VGA) e `painel_depuracao` (LEDs/HEX) |
| `rtl/` | todos os módulos do coprocessador |
| `rtl/fase1/` | motores da fase 1 usados sem mudança (background, tilemap, rasterizador, interfaces das ROMs) |
| raiz | IPs de memória da fase 1 (`ram_tilemap`, `rom_cenario_tile`, `rom_sprites`) e seus `.mif` |
| `soc_system.qsf` | lista de arquivos atualizada |
| `soc_system_timing.sdc` | restrição do clock de 25 MHz (`clk25`) |
| `software/demo.c` | demonstração animada (C) |
| `software/driver/driver_copro.s` + `copro.h` | **driver em Assembly** (biblioteca usada pelos programas) |
| `software/menu/menu.c` | **menu interativo** para enviar instrucoes sem programar |
| `software/arm/demo_arm.s` | **programa em Assembly do ARM** (requisito 3.2) |
| `software/isa/demo.asm` + `montador.py` | **programa no Assembly da nossa ISA** (requisito 4.2) e seu montador |
| `soc_system.qsys` | **sem mudança** (os mesmos 3 PIOs da v1) |

## Passo a passo

1. Descompacte num caminho sem espaços e sem acentos e abra `soc_system.qpf`.
2. **Platform Designer → `soc_system.qsys` → Generate HDL.** (Necessário só se você não estiver
   reaproveitando a pasta da v1 já gerada. Na dúvida, gere de novo.)
3. **Start Compilation.**
4. **Programmer:** grave `output_files/soc_system.sof` no `5CSEMA5`.
5. Ligue um monitor na saída **VGA** da placa.
6. No Linux da placa, copie para uma pasta os arquivos de `software/driver/`, `software/menu/`,
   `software/arm/` e o `software/demo.c`, e compile:
   ```
   gcc -o menu menu.c driver_copro.s                 # MENU interativo (para o professor)
   gcc -o demo demo.c driver_copro.s                 # demonstracao em C
   as -o demo_arm.o demo_arm.s                       # demonstracao 100% Assembly
   as -o programa_isa.o programa_isa.s
   as -o driver_copro.o driver_copro.s
   ld -o demo_arm demo_arm.o programa_isa.o driver_copro.o
   ```
   Rode com `sudo ./menu`, `sudo ./demo` ou `sudo ./demo_arm`.
   O **driver** (`driver_copro.s`, em Assembly) e a biblioteca que acessa o hardware; os tres programas
   usam ele. Detalhes em `software/LEIA-ME.md`.

## O que deve aparecer

- **No terminal:** `Status apos reset: 0x0000000A` (ou `0x0000002A`), depois `Cena montada. Animando...`.
- **No monitor:** uma **cidade** (céu, nuvens, montanhas, prédios, rua) andando devagar para o lado (scroll),
  o letreiro **TEC499 PBL2** no céu, as janelas do prédio cinza da esquerda **apagando e acendendo**,
  um **triângulo vermelho**, um **retângulo azul** subindo e descendo,
  o **sprite 0** indo e voltando na horizontal e o **sprite 1** andando na diagonal
  (ele passa **por trás** do triângulo e do retângulo, por causa do atributo BACK).
- **LEDs:** LEDR[1] (done) aceso quando o programa termina; LEDR[5] piscando rápido (vblank).
- **Displays:** a última instrução executada (`SW[0]` alterna a metade mostrada).

Outros usos (valem para `demo_arm` e `demo`): `sudo ./demo_arm 0` anima até Ctrl+C; `sudo ./demo_arm reset` só reinicia o coprocessador.
O `envia_teste.c` da v1 continua funcionando para enviar palavras soltas (`sudo ./envia C014B000`).

## Poligonos e sprites

- **4 slots de poligono** (0 a 3): o slot 0 fica na frente e o 3 atras.
- **32 desenhos de sprite** (0 a 31): veja `pbl2_fonte_e_testes/ferramentas/sprites/catalogo_sprites.png`.

## Reset

`KEY[0]` (ou `sudo ./demo_arm reset`) reinicia o coprocessador: sprites e polígonos somem, o scroll volta a 0
e o **fundo volta à cena inicial** (o `restaura_tilemap` copia o mapa inicial de volta para a RAM do
tilemap em ~48 µs; durante a cópia o bit busy fica em 1).

## Trocar o fundo

Os tiles e o mapa inicial são gerados por `pbl2_fonte_e_testes/ferramentas/gera_fundo.py`
(veja `ferramentas/fundo/catalogo_tiles.png` e `tabela_tiles.md`). Depois de gerar, copie
`rtl/memorias/bg_tiles.mif` e `rtl/memorias/mapa_inicial.mif` para esta pasta e recompile.

## Se algo der errado

| Sintoma | O que verificar |
|---|---|
| Monitor sem sinal | cabo VGA; `.sof` gravado no `5CSEMA5`; KEY[0] não está pressionado |
| Monitor com fundo, mas nada se move | rode `sudo ./demo` e veja se o terminal mostra erro; confira LEDR[6] (err) |
| "tempo esgotado" no terminal | sistema não gerado no Platform Designer, ou `.sof` antigo |
| Erro de compilação citando `altsyncram` / `.mif` | os `.mif` e os `.qip` precisam estar na raiz do projeto (como estão no zip) |
| Aviso de timing citando `clk25` | normal se a restrição não casar com o nome do registrador; anote e me mande |

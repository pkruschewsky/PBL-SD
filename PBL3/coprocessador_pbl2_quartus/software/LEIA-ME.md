# software/ — programas que usam o coprocessador

```
software/
├── driver/
│   ├── driver_copro.s   DRIVER em Assembly ARM (biblioteca, sem main): unico codigo que acessa os PIOs
│   └── copro.h          prototipos do driver para C + constantes + macros das instrucoes
├── menu/
│   └── menu.c           MENU interativo (fundo, poligonos, sprites, reset, instrucao em hex)
├── isa/
│   ├── demo.asm         programa de demonstracao no ASSEMBLY DA NOSSA ISA   (requisito 4.2)
│   ├── montador.py      montador: demo.asm -> codigo de maquina
│   └── demo.lst         listagem gerada (palavra hex de cada linha)
├── arm/
│   ├── demo_arm.s       demonstracao em ASSEMBLY DO ARM (usa o driver)      (requisito 3.2)
│   └── programa_isa.s   GERADO pelo montador: tabelas .word com o codigo de maquina
├── demo.c               mesma demonstracao em C (usa o driver)
├── envia_teste.c        envia palavras soltas (teste rapido do handshake, sem driver)
└── teste_pc/            testes no PC, sem placa (emulador + hardware falso)
```

## Camadas

```
   menu.c        demo.c         demo_arm.s + programa_isa.s     <- programas (logica)
      \             |              /
       +------ driver_copro.s ----+                            <- DRIVER (Assembly): copro_abre,
                    |                                              copro_envia, copro_sprite_pos...
          /dev/mem + mmap2 (ponte lightweight 0xFF200000)
                    |
        pio_instr / pio_ctrl / pio_status  ->  coprocessador (FPGA)
```

Os programas **nunca** mexem nos PIOs diretamente: chamam as funções do driver.

### Funções do driver (detalhes em `driver/copro.h`)

| Baixo nível | | Alto nível (montam a instrução da ISA) | |
|---|---|---|---|
| `copro_abre()` | open + mmap2 da ponte | `copro_li(rd, valor)` | `LI` |
| `copro_fecha()` | munmap + close | `copro_espera_quadro()` | `WAITV` |
| `copro_reinicia()` | reset (fundo volta ao inicial) | `copro_tile(lin, col, tile)` | `SET_TILE` |
| `copro_status()` | lê o pio_status | `copro_scroll(x, y)` | `LI`,`LI`,`SET_SCROLL` |
| `copro_envia(palavra)` | handshake de 4 fases | `copro_vertice(slot, v, x, y)` | `LI`,`LI`,`POLY_VTX` |
| `copro_envia_bloco(ini, fim)` | envia uma tabela | `copro_poligono(slot, tipo, cor)` | `POLY_CFG` |
| `copro_espera_fim()` | espera executar tudo | `copro_move_poligono(slot, dx, dy)` | `LI`,`LI`,`POLY_MOVE` |
| | | `copro_sprite_pos(n, x, y)` | `LI`,`LI`,`SPR_POS` |
| | | `copro_sprite_attr(n, tile, flags)` | `SPR_ATTR` |
| | | `copro_move_sprite(n, dx, dy)` | `LI`,`LI`,`SPR_MOVE` |

Funções `int` retornam 0 (ok) ou -1 (o coprocessador não respondeu). As de alto nível usam
r1 e r2 do coprocessador como temporários. O driver guarda as últimas 64 palavras enviadas em
`copro_hist` (o menu usa para mostrar as instruções geradas).

## Rodar na placa

Copie para a mesma pasta da placa os arquivos de `driver/`, `menu/`, `arm/` e o `demo.c`
(por exemplo com `scp`). No terminal da placa:

```
# MENU (para o professor usar)
gcc -o menu menu.c driver_copro.s
sudo ./menu

# demonstracao em C
gcc -o demo demo.c driver_copro.s
sudo ./demo                # 600 quadros (~10 s);  ./demo 0 = ate Ctrl+C;  ./demo reset

# demonstracao 100% Assembly
as -o demo_arm.o demo_arm.s
as -o programa_isa.o programa_isa.s
as -o driver_copro.o driver_copro.s
ld -o demo_arm demo_arm.o programa_isa.o driver_copro.o
sudo ./demo_arm            # mesmos argumentos do demo
```

## O menu

```
1 - Fundo        trocar tile, scroll
2 - Poligonos    desenhar triangulo, desenhar retangulo, mover, desligar   (slots 0 a 3)
3 - Sprites      configurar (posicao, desenho 0-31, espelho, prioridade), mover, animar, desligar
4 - Reiniciar coprocessador (fundo volta ao original)
5 - Enviar instrucao em hexadecimal (ex.: F8000000 = opcode invalido -> err = 1 no status)
6 - Teste da busca assincrona: rajada de 122 instrucoes; mostra a fila enchendo, o ARM
    esperando com a fila cheia e o coprocessador esvaziando a fila sozinho
```

Depois de cada ação aparecem as instruções da ISA enviadas, por exemplo:
```
  Instrucoes enviadas:
     LI r1, 200                   0x084000C8
     LI r2, 100                   0x08800064
     SPR_POS 2, r1, r2            0xC0822000
```
O status aparece no topo do menu. Todas as entradas são conferidas (faixa de x, y, tile, sprite,
slot...), para nenhum valor invadir outro campo da instrução.

## A demonstração (demo.asm + demo_arm.s)

- **`demo.asm`** é o programa *do coprocessador* (cidade com scroll, letreiro "TEC499 PBL2", janelas
  piscando com `SET_TILE`, polígonos e sprites), na sintaxe da nossa ISA, dividido em **blocos**:
  `cena`, `quadro`, `scroll`, `vira_esquerda`...
- O **montador** traduz cada linha para uma palavra de 32 bits e gera `programa_isa.s` (tabelas `.word`).
- **`demo_arm.s`** é o programa *do ARM*: decide **quando** enviar cada bloco (a ISA não tem desvios)
  e entrega os blocos com `copro_envia_bloco` do driver.

Quem **calcula e desenha** é o coprocessador: `ADD r10, r10, r12` (posição do sprite), `ADD r20, r20, r21`
(scroll), `POLY_MOVE`, `SPR_MOVE`.

### Mudar o programa da ISA

1. Edite `isa/demo.asm`.
2. No PC: `python3 isa/montador.py isa/demo.asm -s arm/programa_isa.s`
3. Copie o novo `programa_isa.s` para a placa e repita o `as`/`ld`.

Se mudar `X_INICIAL` ou `PASSO_X`, mude nos **dois** arquivos (`demo.asm` e `demo_arm.s`).

### Sintaxe do Assembly da ISA

| Elemento | Formato |
|---|---|
| comentário | `; até o fim da linha` |
| constante | `.equ VERMELHO, 0xE0` (pode usar `-NOME`) |
| bloco | `.bloco nome` (vira os rótulos `isa_nome` e `isa_nome_fim`) |
| registrador | `r0` a `r31` (r0 vale sempre 0) |
| número | `160`, `-2`, `0xE0`, `0b11100000` |
| instruções | as 16 da planilha: `LI r1, 160` · `ADD r10, r10, r12` · `SET_TILE 0, 3, 4` · `POLY_CFG 0, TRI, VERMELHO` · `SPR_ATTR 1, 8, EN, BACK` · `WAITV` |

## Desenhos de sprite

32 desenhos (0 a 31), numerados em `ferramentas/sprites/catalogo_sprites.png`. Os 0-19 são os da fase 1;
os 20-31 (coração, estrela, moeda, planeta, gema, asteroide, explosão, bomba, foguete, disco voador,
chave, bandeira) foram gerados por `ferramentas/gera_sprites.py`. No `SPR_ATTR`, tile = desenho × 4.

## Tiles disponíveis para SET_TILE

`ferramentas/fundo/tabela_tiles.md` e `ferramentas/fundo/catalogo_tiles.png`: fonte 0-9 (160-169),
A-Z (170-195), espaço (196), materiais (208-223).

## Como foi testado (sem placa) — `teste_pc/testar_no_pc.sh`

| Teste | O que prova |
|---|---|
| driver × macros de `copro.h`, todas as funções, executável PIE e não-PIE | o driver gera a codificação certa e funciona com qualquer configuração do gcc |
| montador × macros, 4.000 instruções aleatórias | o montador gera exatamente a codificação da planilha |
| `demo_arm` (Assembly + driver) × `demo` (C + driver), 2.000 quadros no qemu-arm | mesma tela em todos os quadros; 0 violações do handshake, mesmo com fila cheia simulada |
| `menu` com a sessão roteirizada `entrada_menu.txt` | passa por todas as opções sem erro; entradas inválidas são recusadas |
| `tb/tb_programa_arm.v` (no `rodar_testes.sh`) | as palavras do programa ARM, no **Verilog real**, dão as telas certas (0 pixels diferentes) |

Para o `testar_no_pc.sh` (Linux/WSL): `sudo apt install gcc-arm-linux-gnueabihf qemu-user python3 gcc`.

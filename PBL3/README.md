# Rumo ao Diploma: Jogo no Console Digital com Coprocessador Gráfico em FPGA
TEC499 - MI SISTEMAS DIGITAIS · Problema 3

*Componentes do grupo:*
* Davi Freitas de Sousa Queiroz (https://github.com/daviqueirozzcomp)
* Pedro Haywanon Santos Araujo (https://github.com/phaywanon)
* Pedro Kruschewsky Lordelo (https://github.com/pkruschewsky)

*Tutor:* Angelo Amâncio Duarte

*Universidade Estadual de Feira de Santana (UEFS)*

---

## 1. Introdução

No Problema 1, construímos um núcleo gráfico com três camadas (fundo em *tiles*, sprites e polígonos). No Problema 2, esse núcleo virou um **coprocessador programável**, com ISA própria de 32 bits, unidade de busca com FIFO, unidade de controle multiciclo e um **driver em Assembly ARM** que entrega as instruções pela ponte *lightweight*. O console já sabia desenhar a partir de comandos. Faltava o produto final: **o jogo**.

Neste terceiro problema, desenvolvemos o **Rumo ao Diploma**, um jogo escrito em C que roda no processador ARM da DE1-SoC, sob Linux, e é controlado pelo teclado e pelo mouse USB. No alto de uma torre de vigas, um professor arremessa peças de hardware (CPU, memória RAM, HD e disquete). O aluno começa lá embaixo e sobe pelas escadas, desviando das peças, até pegar o **diploma**. As peças rolam pelas vigas até cair na **caixa de componentes**, onde **3 ou mais peças iguais encostadas são eliminadas**, com pontuação em cadeia. Se a caixa lotar, o aluno é reprovado. Cada diploma conquistado é um semestre concluído, e o jogo fica mais difícil a cada semestre. Pegando o diploma do 10º semestre, o aluno se forma.

Toda a imagem é produzida pelo coprocessador. A aplicação não conhece os registradores do hardware e não desenha nenhum pixel: ela só chama as funções do driver, que montam as instruções da ISA do Problema 2.

O jogo usava muitos polígonos ao mesmo tempo (cursor, estilhaços, confetes, lousa, barra de lotação), e os 4 slots de polígono do Problema 2 não eram suficientes. Por isso, a principal mudança no hardware desta fase foi trocar os 4 rasterizadores em paralelo por **um único rasterizador que desenha 32 polígonos em um *framebuffer* duplo** (seção 5). A ISA continuou exatamente a mesma.

---

## 2. Especificação de Hardware

| Item | Valor |
|---|---|
| Placa de desenvolvimento | Terasic DE1-SoC |
| FPGA | Intel/Altera Cyclone V SoC — `5CSEMA5F31C6` |
| Processador do sistema | HPS: ARM Cortex-A9 (dual-core), executando Linux Ubuntu |
| Compilador na placa | `gcc` do Linux da placa (`-O2 -pthread`) |
| Ferramenta de síntese | Quartus Prime 25.1std.0 Build 1129 (SC Lite Edition) + Platform Designer |
| Clock de entrada | 50 MHz (`CLOCK_50`), dividido internamente para 25 MHz (`clk25`) |
| Comunicação ARM–FPGA | ponte *lightweight* HPS-to-FPGA em `0xFF200000`, com 3 PIOs |
| Periféricos usados | saída VGA, teclado USB, mouse USB, `KEY[0]` (reset), `SW[0]`, `LEDR[9:0]`, `HEX5..HEX0` |
| Monitor | VGA, 640×480 a 60 Hz |

---

## 3. Levantamento de Requisitos

### 3.1. Requisitos funcionais

| ID | Requisito | Onde está atendido |
|---|---|---|
| RF01 | Tela de abertura e menu inicial | `jogo.c`: estados `ABERTURA` e `MENU` |
| RF02 | Partida com pontuação e progressão de dificuldade | `logica.c`: 10 semestres, arremessos mais rápidos, peças descendo mais pelas escadas, disquete a partir do 3º semestre |
| RF03 | Movimentação de objetos | aluno (andar, pular, escadas), professor, peças rolando e caindo |
| RF04 | Eliminação de agrupamentos | caixa de componentes 3×4: grupos de 3 ou mais peças iguais encostadas somem, com reação em cadeia |
| RF05 | Pausa e reinício da partida | estado `PAUSA` (teclas P e R) |
| RF06 | Fim de jogo com a pontuação final | estado `FIM`, com os finais REPROVADO e FORMADO |
| RF07 | Controle pelo teclado e pelo mouse USB | `entrada.c`: uma thread para cada dispositivo |
| RF08 | Cena atualizada com tiles, sprites, polígonos e paletas do coprocessador | tiles, sprites e polígonos ✅; paleta fixa (seção 10) |
| RF09 | Driver com API para recursos, desenho, controle de quadro e status | `driver_copro.s` + `copro.h` (seção 6.2) |
| RF10 | Driver trata a sincronização (*valid*, *busy*, *done*) e os comandos inválidos | handshake de 4 fases, tempo limite e bit `err` (seção 6.2) |

### 3.2. Requisitos não funcionais

| ID | Requisito | Como foi tratado |
|---|---|---|
| RNF01 | Executar no ARM (HPS) da DE1-SoC, sob Linux | aplicação em C compilada na própria placa |
| RNF02 | Acesso ao coprocessador exclusivamente pelo driver (MMIO) | a aplicação só inclui `copro.h`; nenhum endereço de PIO aparece no código do jogo |
| RNF03 | Nenhuma biblioteca gráfica de terceiros e nenhum desenho por pixel no ARM | toda a imagem vem do coprocessador |
| RNF04 | Lógica do jogo a pelo menos 30 atualizações por segundo | laço cadenciado pelo `WAITV`: um passo de lógica por quadro de vídeo (seção 9) |
| RNF05 | Resposta às entradas em no máximo 100 ms | medida pelo próprio jogo: média de 9,2 ms, pior caso de 18,9 ms (seção 9) |
| RNF06 | Imagem estável, sem perda de sincronismo | VGA, compositor e unidade de quadro funcionam independentemente das instruções |
| RNF07 | Ajustes no coprocessador preservam a ISA do Problema 2 | nenhuma instrução nova ou alterada (seção 5) |
| RNF08 | Ambiente completo de execução: compilação e instruções de reprodução | `Makefile` e seção 11 |

---

## 4. Arquitetura de Software

### 4.1. As três camadas

O sistema foi organizado nas três camadas pedidas pelo problema. Cada uma só conversa com a camada imediatamente abaixo:

<p align="center">
  <img src="imagens/camadas_software.png" alt="Camadas de software" width="80%">
</p>
<p align="center"><em>Figura 1 – Camadas do sistema: aplicação em C, driver em Assembly ARM e coprocessador na FPGA.</em></p>

| Camada | Arquivos | Responsabilidade |
|---|---|---|
| Aplicação (C) | `software/jogo/*.c`, `jogo.h` | lógica, máquina de estados, pontuação, entradas e montagem da cena |
| Driver (Assembly ARM) | `software/driver/driver_copro.s`, `copro.h` | MMIO, handshake, montagem das instruções da ISA e leitura do status |
| Coprocessador (FPGA) | `quartus/rtl/` | execução da ISA e geração contínua do VGA |

Separamos a aplicação em módulos por assunto, e não por estado do jogo:

| Arquivo | Conteúdo |
|---|---|
| `jogo.c` | máquina de estados, laço principal, envio da cena e medidas de desempenho |
| `logica.c` | física do aluno, professor, peças, caixa de componentes e pontuação. **Não desenha nada**: só altera a `struct Jogo` |
| `fase.c` | desenho da fase com tiles, textos com a fonte da ROM de tiles e o mapa de colisão |
| `efeitos.c` | tudo o que é desenhado com polígonos |
| `entrada.c` | teclado e mouse por `/dev/input`, cada um em sua thread |
| `jogo.h` | constantes, `structs` e a numeração dos sprites, desenhos e slots |

A separação entre `logica.c` e `jogo.c` foi intencional: a lógica é só aritmética em C sobre o estado do jogo, e o envio para o coprocessador acontece em um único ponto, depois que a lógica do quadro termina. Assim, uma regra do jogo nunca chama o driver no meio do cálculo.

### 4.2. Máquina de estados do jogo

<p align="center">
  <img src="imagens/maquina_estados_jogo.png" alt="Máquina de estados do jogo" width="100%">
</p>
<p align="center"><em>Figura 2 – Máquina de estados da aplicação.</em></p>

| Estado | O que acontece | Saídas |
|---|---|---|
| `ABERTURA` | tela de título com o professor, o aluno e o diploma | ENTER ou clique → `MENU`; Q → sai |
| `MENU` | opções INICIAR e SAIR, escolhidas pelas setas ou pelo mouse | INICIAR → `PARTIDA`; SAIR → encerra o programa |
| `PARTIDA` | a cada quadro: lê as entradas, roda a lógica e envia a cena | P → `PAUSA`; diploma → próximo semestre; vidas acabaram, caixa lotou ou 10º diploma → `FIM` |
| `PAUSA` | mostra a taxa de quadros, a latência de envio e o tempo médio de resposta | P continua; R reinicia; F pula o semestre (demonstração); Q → `FIM` |
| `FIM` | REPROVADO (com o motivo) ou FORMADO (com confetes); pontuação final e semestre alcançado | ENTER ou clique → `MENU` |

A tecla F na pausa existe para a apresentação: ela permite mostrar a tela de formatura sem jogar os 10 semestres.

### 4.3. O laço principal

O laço da thread principal tem sempre a mesma forma:

```
entrada_le()  →  logica_passo()  →  cena_envia()  →  copro_espera_quadro() (WAITV)
```

O ritmo do jogo vem do `WAITV`. Ao fim de cada quadro, o jogo envia o `WAITV` e chama `copro_espera_fim()`, que só retorna quando o coprocessador termina de executar tudo, ou seja, quando começa o próximo vblank. Assim, o ARM nunca fica mais de um quadro à frente do vídeo, e a lógica roda exatamente um passo por quadro (59,5 Hz), sem precisar de nenhum temporizador no Linux.

Essa espera foi acrescentada depois de uma primeira medição. Antes, o ritmo vinha só da fila cheia: nas telas paradas (menu, pausa), cada quadro enviava apenas o `WAITV`, e a fila chegava a acumular 32 deles, com o ARM até 32 quadros (cerca de 0,5 s) à frente do vídeo. A resposta à tecla seguinte, como voltar da pausa, entrava atrás desses `WAITV` e demorava mais de meio segundo para aparecer.

**Envio só do que mudou.** O `cena_envia()` guarda o último `SPR_ATTR` mandado para cada sprite e o conteúdo anterior da caixa de componentes, e só reenvia o que mudou. A posição dos objetos que se movem é enviada a cada quadro. O placar (`hud_atualiza()`) também troca apenas os dígitos alterados. Com isso, o número de instruções por quadro fica pequeno durante a partida, e o redesenho completo da tela (1.200 `SET_TILE`) só acontece nas trocas de tela.

### 4.4. Entradas: teclado e mouse em threads separadas

Os dispositivos são lidos diretamente de `/dev/input/event*`. Ao abrir, o programa examina cada dispositivo com `ioctl(EVIOCGBIT)` e decide o que ele é: **mouse** se tem movimento relativo e botão esquerdo, **teclado** se tem a tecla ESPAÇO. Alguns teclados USB aparecem como mais de um dispositivo (teclas comuns e multimídia), então cada thread vigia todos os dispositivos do seu tipo com `poll()`.

O programa usa três threads:

* **thread do teclado** e **thread do mouse**: dormem em `poll()` até chegar um evento, leem o evento e anotam o resultado em um estado compartilhado (teclas seguradas, teclas apertadas, posição do cursor, clique);
* **thread principal**: a cada quadro, copia esse estado e zera os "apertou" que já entregou ao jogo.

Todo acesso ao estado compartilhado é feito com o mesmo *mutex* fechado. Assim, um clique nunca é apagado no meio da cópia e o jogo nunca lê um x novo com um y antigo. Teclado e mouse usados ao mesmo tempo chegam juntos no mesmo quadro.

**Somente a thread principal chama o driver.** O handshake *valid*/*ack* usa um único par de PIOs e não pode ser disputado por duas threads; se uma thread de entrada enviasse instruções, as palavras de duas threads poderiam se misturar.

Cada evento recebe a hora de chegada. O `jogo.c` usa essa hora para medir o tempo de resposta, do evento até a cena de resposta ser entregue ao coprocessador.

**Justificativa.** A primeira ideia seria ler o teclado e o mouse no próprio laço principal, de forma não bloqueante. Com threads dedicadas, nenhum evento se perde enquanto a thread principal está ocupada enviando a cena ou esperando a fila, e a medida de resposta passa a começar no instante real do evento.

### 4.5. Mecânica e regras

| Elemento | Regra |
|---|---|
| Aluno | anda 1,5 px/quadro, sobe escadas a 1,3 px/quadro e pula por cima das peças (o pulo não alcança a viga de cima). Começa com 3 vidas |
| Peças | rolam pelas vigas em zigue-zague e caem na ponta. Ao passar por uma escada, podem descer por ela (20% no 1º semestre, +5% por semestre, até 65%) |
| Professor | anda na metade esquerda do topo e arremessa uma peça a cada 150 quadros no 1º semestre, 15 a menos por semestre, até o mínimo de 60 |
| Caixa de componentes | grade de 3 colunas × 4 linhas. Grupos de 3 ou mais peças iguais encostadas (nas 4 direções) somem; as de cima caem e podem formar novos grupos (combo ×2, ×3...). Se lotar: fim de jogo |
| Mouse | o clique esquerdo numa peça perto do aluno a desmonta com a "chave de fenda" |

**Pontuação:**

| Ação | Pontos |
|---|---|
| pular por cima de uma peça | 100 |
| desmontar uma peça com o clique | 300 |
| grupo eliminado na caixa | 500 × tamanho do grupo × cadeia |
| pegar o diploma | 1000 × semestre |

Desmontar uma peça é seguro, mas tira a peça do caminho da caixa, onde ela poderia formar um grupo e render mais pontos. Essa escolha entre segurança e pontuação é a decisão central do jogador.

**Controles:**

| Entrada | Ação |
|---|---|
| ← → (ou A/D) | andar |
| ↑ ↓ (ou W/S) | subir e descer escadas |
| ESPAÇO | pular |
| mouse | mira; clique esquerdo numa peça próxima = desmonta a peça |
| P | pausar / continuar |
| R (na pausa) | reiniciar a partida |
| F (na pausa) | pular o semestre (demonstração) |
| Q ou ESC | sair / encerrar a partida |
| ENTER | confirmar nas telas |

---

## 5. Ajustes no Coprocessador: Polígonos em *Framebuffer*

### 5.1. Por que mudar

No Problema 2, cada slot de polígono era um rasterizador completo, todos olhando o mesmo pixel do VGA ao mesmo tempo (renderização *on-the-fly*). Isso funcionava bem para 4 polígonos, mas cada rasterizador usa 3 blocos DSP e uma quantidade grande de lógica. O jogo precisava de **32 polígonos** simultâneos (cursor, estilhaços, raios, setas, barra de lotação, lousa e 16 confetes na formatura), o que exigiria 96 DSPs, mais do que os 87 da FPGA.

### 5.2. A solução

Trocamos os 4 rasterizadores por **um único rasterizador** que desenha os 32 slots, um por vez, em um *framebuffer* de 320×240 pixels (`rtl/renderizador_fb.v`). O *framebuffer* é **duplo**:

* o **buffer exibido** é lido pelo VGA e alimenta a camada de polígonos do compositor;
* o **buffer de desenho** recebe o próximo quadro.

No início do vblank, se o desenho terminou, os dois trocam de papel. A tela nunca mostra um quadro pela metade.

<p align="center">
  <img src="imagens/renderizador_fb.png" alt="Máquina de estados do renderizador" width="100%">
</p>
<p align="center"><em>Figura 3 – Máquina de estados do renderizador de polígonos.</em></p>

| Estado | Função |
|---|---|
| `LIMPA` | zera o buffer de desenho, um endereço por ciclo (76.800 ciclos) |
| `SLOT` | lê o slot `k` da tabela de polígonos e calcula o retângulo envolvente, já recortado nos limites da tela. Slots desligados, com cor 0 ou vazios são pulados |
| `VARRE` | percorre o retângulo envolvente, um pixel por ciclo; o rasterizador do Problema 1 diz se o pixel está dentro do polígono, e só então ele é escrito |
| `PROX` | passa para o slot seguinte, do 31 até o 0 |
| `PRONTO` | espera o início do vblank para trocar os buffers |

O slot 0 é desenhado por último, então continua na frente dos outros, como no Problema 2. A leitura pelo VGA foi ajustada para ter **3 ciclos de latência**, a mesma das outras camadas, mantendo o alinhamento do compositor.

A tabela dos 32 slots (vértices, tipo e cor) fica no *datapath*, e o renderizador a lê por uma porta própria. A memória é uma RAM de duas portas gerada pelo Quartus (`ram_framebuffer`), com 2 × 76.800 posições de 8 bits.

### 5.3. Compatibilidade com a ISA

O campo de slot das instruções de polígono (`POLY_VTX`, `POLY_CFG`, `POLY_MOVE`) já tinha 5 bits no Problema 2, porque reaproveita o campo A da instrução. Por isso, **nenhuma instrução mudou**: os slots 4 a 31, que antes não tinham efeito, agora funcionam. Programas do Problema 2 continuam funcionando sem alteração.

### 5.4. Desenhos do jogo na ROM de sprites

Os desenhos do professor (32×32, formado por 4 sprites), do aluno, das peças, do diploma e da faísca foram criados pelo script `ferramentas/gera_sprites_jogo.py`, que gera o `sprites_rom.mif` usado pela IP da ROM de sprites.

<p align="center">
  <img src="ferramentas/sprites/catalogo_sprites.png" alt="Catálogo de sprites" width="75%">
</p>
<p align="center"><em>Figura 4 – ROM de sprites do jogo: desenhos 0 a 16 criados para o jogo; 17 a 31 mantidos do Problema 2.</em></p>

---

## 6. Uso dos Recursos do Coprocessador e API do Driver

### 6.1. Recursos gráficos usados pelo jogo

| Recurso | Uso |
|---|---|
| tiles do fundo | vigas, escadas, chão, letreiros e placar (fonte da ROM de tiles, a partir do tile 160) |
| sprite 0 | aluno (parado, andando, na escada; espelhado com `FX` ao virar) |
| sprite 1 | diploma |
| sprites 2–5 | professor de 32×32 (parado ou arremessando) |
| sprites 6–11 | peças rolando |
| sprite 12 | faísca |
| sprites 13–24 | peças paradas na caixa |

| Slots de polígono | Forma | Uso |
|---|---|---|
| 0–1 | retângulos | cursor do mouse (cruz) |
| 2–7 | triângulos | estilhaços de uma peça desmontada ou de um grupo eliminado |
| 8–9 | triângulos | raios de fúria do professor (a partir do 3º semestre) |
| 10–11 | triângulos | setas piscando nas escadas (tutorial do 1º semestre) |
| 12 | retângulo | barra de lotação da caixa (verde → amarelo → vermelho) |
| 13 | retângulo | risco de giz na lousa, que encolhe até o próximo arremesso |
| 14–15 | retângulos | lousa verde e moldura de madeira atrás do professor |
| 16–31 | triângulos | confetes na tela de formatura |

Os efeitos que se movem (estilhaços e confetes) usam `POLY_MOVE`: o coprocessador soma o deslocamento aos três vértices, e o ARM envia só 3 palavras por polígono a cada quadro, em vez das 9 necessárias para reenviar os três vértices.

### 6.2. API do driver

O driver é o mesmo do Problema 2: uma biblioteca em Assembly ARM, sem `main`, que fala com o Linux por chamadas de sistema (`svc`), sem depender da biblioteca do C. Todas as funções seguem a convenção de chamadas ARM (AAPCS): argumentos em `r0`–`r3`, retorno em `r0`, registradores `r4`–`r11` preservados.

**Baixo nível:**

| Função | Parâmetros | Retorno | Observações |
|---|---|---|---|
| `copro_abre()` | — | 0 ok; −1 sem acesso a `/dev/mem`; −2 falha no `mmap` | deve ser chamada antes de qualquer outra; exige `sudo` |
| `copro_fecha()` | — | — | desfaz o mapeamento |
| `copro_reinicia()` | — | — | pulso de reset no coprocessador e espera a restauração do fundo terminar |
| `copro_status()` | — | o registrador de status (32 bits) | bits *busy*, *done*, fila cheia/vazia, *ack*, *vblank*, *err*, flags e ocupação da fila |
| `copro_envia(instr)` | palavra de 32 bits | 0 ok; −1 sem resposta | handshake de 4 fases; espera a fila ter espaço |
| `copro_envia_bloco(ini, fim)` | ponteiros para `[ini, fim)` | 0 ok; −1 sem resposta | envia várias palavras seguidas |
| `copro_espera_fim()` | — | 0 ok; −1 sem resposta | espera o bit *done* (fila vazia e unidade de controle parada) |

**Alto nível** (cada função monta de 1 a 3 instruções da ISA):

| Função | Instrução(ões) | Restrições |
|---|---|---|
| `copro_li(rd, valor)` | `LI` | `rd` de 0 a 31 |
| `copro_espera_quadro()` | `WAITV` | — |
| `copro_tile(lin, col, tile)` | `SET_TILE` | `lin` 0–29, `col` 0–39, `tile` 0–255 |
| `copro_scroll(x, y)` | `LI`, `LI`, `SET_SCROLL` | — |
| `copro_vertice(slot, v, x, y)` | `LI`, `LI`, `POLY_VTX` | `slot` 0–31, `v` 0–2; no retângulo, vértice 0 = canto superior esquerdo e 1 = inferior direito |
| `copro_poligono(slot, tipo, cor)` | `POLY_CFG` | `tipo`: `COPRO_OFF`, `COPRO_RECT` ou `COPRO_TRI`; cor 0 = transparente |
| `copro_move_poligono(slot, dx, dy)` | `LI`, `LI`, `POLY_MOVE` | — |
| `copro_sprite_pos(n, x, y)` | `LI`, `LI`, `SPR_POS` | `n` 0–31 |
| `copro_sprite_attr(n, tile, flags)` | `SPR_ATTR` | `flags`: `COPRO_EN`, `COPRO_FX`, `COPRO_FY`, `COPRO_BACK` |
| `copro_move_sprite(n, dx, dy)` | `LI`, `LI`, `SPR_MOVE` | — |

As funções que recebem coordenadas usam `r1` e `r2` do coprocessador como temporários. A aplicação não deve guardar valores nesses registradores.

**Sincronização e erros.** O `copro_envia` implementa o handshake de 4 fases do Problema 2: espera a fila não estar cheia, escreve a palavra, usa `dmb` antes de subir o *valid*, espera o *ack* e baixa o *valid*. Toda espera tem um **tempo limite**: se a FPGA não responder (por exemplo, se não estiver programada), a função devolve −1 em vez de travar.

**Espera sem ocupar a CPU.** Como o ritmo do jogo vem da fila cheia atrás do `WAITV`, o ARM passa boa parte de cada quadro esperando dentro do driver. A função interna `espera` trabalha em duas fases: primeiro lê o status até 256 vezes seguidas, o que já resolve o handshake normal em poucos microssegundos; se o coprocessador ainda não estiver pronto, ela dorme 100 µs (`nanosleep`) entre uma leitura e outra, liberando o processador. O atraso extra é de no máximo 0,1 ms, e o uso de CPU do jogo caiu de 100% para menos de 7% de um núcleo (seção 9). Um opcode inválido é tratado pelo coprocessador como `NOP` e liga o bit `err` do status, que a aplicação pode consultar com `copro_status()`. Para fins de depuração, o driver também guarda as últimas 64 palavras enviadas (`copro_hist`).

---

## 7. Recursos e Timing da FPGA

### 7.1. Utilização de recursos

Números do relatório de compilação (`quartus/output_files/soc_system.fit.summary`), incluindo o sistema HPS do projeto de referência:

| Recurso | Problema 2 | **Problema 3** | Disponível | % |
|---|---|---|---|---|
| ALMs | 4.656 | **6.915** | 32.070 | 22% |
| Registradores | 5.732 | **7.605** | — | — |
| Bits de memória de bloco | 743.168 | **1.971.968** | 4.065.280 | 49% |
| Blocos de RAM (M10K) | 97 | **249** | 397 | 63% |
| Blocos DSP | 12 | **3** | 87 | 3% |
| Pinos | 382 | **382** | 457 | 84% |

As duas mudanças mais visíveis vêm do *framebuffer*:

* **Memória:** o buffer duplo ocupa 2 × 76.800 × 8 = 1.228.800 bits, o que explica quase todo o aumento de memória de bloco.
* **DSPs:** caíram de 12 para 3, porque agora existe um único rasterizador em vez de quatro. Trocamos multiplicadores por memória, que a placa tem de sobra.

O aumento de ALMs e registradores vem da tabela de 32 slots de polígono no *datapath* e da máquina de estados do renderizador.

### 7.2. Análise de timing

Valores do Timing Analyzer (`quartus/output_files/soc_system.sta.rpt`), no modelo **Slow 1100 mV 85 °C** (pior caso):

| Clock | Frequência utilizada | **Fmax** | Setup slack | Hold slack |
|---|---|---|---|---|
| `clk25` (coprocessador e vídeo) | 25 MHz (40 ns) | **47,81 MHz** | +6,788 ns | +0,373 ns |
| `clock_50` | 50 MHz (20 ns) | **60,11 MHz** | +3,364 ns | +0,303 ns |

Todos os domínios fecham timing com *slack* positivo. A Fmax do `clk25` caiu pouco em relação ao Problema 2 (de 49,2 para 47,81 MHz) e continua quase o dobro da frequência usada.

---

## 8. Testes

### 8.1. Roteiro de testes em hardware

Os cenários abaixo seguem o roteiro mínimo do problema e foram executados na placa, com teclado e mouse USB conectados e o monitor na saída VGA.

| # | Cenário | Procedimento | Resultado esperado | Resultado obtido |
|---|---|---|---|---|
| T1 | Inicialização do sistema | ligar a placa, gravar o `.sof`, compilar com `make` e executar `sudo ./diploma` | o programa encontra o teclado e o mouse, mede a latência, reinicia o coprocessador e mostra a tela de abertura | ✅ funcionou |
| T2 | Partida completa | jogar do 1º semestre até o fim (FORMADO, ou usando F na pausa para avançar) | pontuação somando corretamente; dificuldade aumentando a cada semestre; tela de formatura com confetes | ✅ funcionou |
| T3 | Eliminação de agrupamentos | deixar 3 peças iguais chegarem à caixa | o grupo some com faísca e estilhaços; as de cima descem; pontuação com bônus de cadeia | ✅ funcionou |
| T4 | Pausa | apertar P durante a partida e depois P de novo | a cena congela, a tela de pausa mostra as medidas e o jogo continua do mesmo ponto | ✅ funcionou |
| T5 | Reinício | P e depois R | a partida recomeça no 1º semestre, com 3 vidas e 0 pontos | ✅ funcionou |
| T6 | Fim de jogo | perder as 3 vidas, ou deixar a caixa lotar | tela REPROVADO com o motivo, a pontuação final e o semestre alcançado | ✅ funcionou |
| T7 | Entradas simultâneas | andar com o teclado enquanto move o mouse e clica | as duas entradas têm efeito no mesmo quadro; nenhuma é perdida | ✅ funcionou |
| T8 | Comandos inválidos | teclas que o jogo não usa, cliques fora do alcance; envio de uma palavra com opcode inválido (`F8000000`) pelo menu do Problema 2 | o jogo ignora as teclas e cliques sem efeito; o coprocessador trata o opcode como `NOP` e liga o bit `err` (`LEDR6`) | ✅ funcionou |
| T9 | Latência e taxa de atualização | jogar por alguns minutos e sair com Q | o terminal imprime as medidas da seção 9 | ✅ funcionou |

### 8.2. Medidas automáticas no próprio jogo

O desempenho é medido pelo próprio programa, em uma sessão de jogo com teclado e mouse,, sem ferramentas externas (`jogo.c`):

* **Latência de envio de um comando:** ao abrir, o jogo envia 2.000 `NOP`, espera o coprocessador terminar e divide o tempo total por 2.000.
* **Taxa de atualização da lógica:** contagem de quadros processados, recalculada a cada 2 segundos e mostrada na tela de pausa.
* **Tempo de resposta à entrada:** do instante em que a thread de entrada recebe o evento até a cena que reage a ele ser entregue ao coprocessador. São guardados a média e o pior caso.
* **Uso de CPU:** tempo de CPU do processo (`getrusage`, usuário + sistema) dividido pelo tempo de relógio.

Ao sair, o programa imprime um resumo no terminal:

```
--- medidas da sessao (para o relatorio) ---
tempo total:            75.1 s
quadros processados:    4468 (59.5 por segundo)
latencia media de envio: 2.4 us por comando
resposta a entrada:     media 9.2 ms, pior 18.9 ms (121 eventos)
uso de CPU do processo: 6.6% de um nucleo
```

### 8.3. Testbenches do coprocessador (simulação)

Os módulos do coprocessador que não mudaram nesta fase continuam cobertos pelos testbenches auto-verificáveis do Problema 2, agora apontando para o RTL atual (`quartus/rtl/`), o mesmo que vai para a FPGA. O script `simulacao/rodar_testes.sh` compila e executa todos com o Icarus Verilog e mostra um resumo:

```bash
cd simulacao
./rodar_testes.sh
```

| Testbench | Módulo testado | Resultado |
|---|---|---|
| `tb_fifo_instr` | FIFO de instruções | ✅ 10 testes passaram |
| `tb_unidade_busca` | unidade de busca (handshake *valid*/*ack*) | ✅ 8 testes passaram |
| `tb_banco_registradores` | banco de registradores | ✅ 7 testes passaram |
| `tb_ula` | ULA | ✅ 4 testes passaram |
| `tb_unidade_quadro` | unidade de quadro (vblank) | ✅ 4 testes passaram |
| `tb_restaura_tilemap` | restauração do fundo | ✅ 3 testes passaram |

Os testbenches de integração do Problema 2 (`tb_nucleo_coprocessador`, `tb_coprocessador_top` e `tb_programa_arm`) foram retirados desta entrega: eles foram escritos para a versão com 4 rasterizadores e não compilam com o *datapath* de 32 slots. O renderizador com *framebuffer* (`renderizador_fb.v`) também **não tem testbench próprio**. Esses módulos foram validados em hardware, observando os efeitos do jogo no monitor (seção 12).

---

## 9. Análise de Desempenho

### 9.1. Resultados

Medidas de uma sessão de 75,1 segundos, jogada na placa com teclado e mouse, incluindo mudanças de semestre e pausas (saída completa na seção 8.2):

| Medida | Valor obtido | Requisito |
|---|---|---|
| Latência média de envio de um comando | 2,4 µs | — |
| Taxa de atualização da lógica | 59,5 quadros/s | ≥ 30 ✅ |
| Taxa de atualização do vídeo | 59,5 Hz (800 × 525 pontos a 25 MHz) | estável ✅ |
| Tempo de resposta à entrada (média de 121 eventos) | 9,2 ms | ≤ 100 ms ✅ |
| Tempo de resposta à entrada (pior caso) | 18,9 ms | ≤ 100 ms ✅ |
| Uso de CPU do processo | 6,6% de um núcleo | — |

A taxa da lógica é exatamente a do vídeo: um passo de lógica por quadro. A resposta média, de 9,2 ms, corresponde a pouco mais de meio quadro, que é o tempo médio que um evento espera até o próximo passo da lógica. O pior caso, de 18,9 ms, é pouco mais de um quadro (16,8 ms), o máximo que essa arquitetura permite: um evento que chega logo depois da leitura das entradas espera o quadro seguinte. O resultado fica mais de 5 vezes abaixo do limite de 100 ms.

**Evolução das medidas.** O projeto passou por três correções guiadas por essas medições:

| Versão | Taxa | Resposta média | Pior caso | CPU |
|---|---|---|---|---|
| Inicial | 52,9 quadros/s | 69,8 ms | 1.929 ms | 6,8% |
| Mensagem de aprovação corrigida | 59,7 quadros/s | 37,9 ms | 574,7 ms | 6,7% |
| ARM limitado a um quadro à frente (final) | 59,5 quadros/s | 9,2 ms | 18,9 ms | 6,6% |

1. **Mensagem de aprovação.** A mensagem "APROVADO NO X SEMESTRE!" (2 segundos) não lia as entradas nem contava os quadros, e a resposta à tecla que mudava o semestre era medida só depois dela. Agora, durante a mensagem, as entradas são lidas e descartadas, os quadros são contados, e a resposta é medida no instante em que a mensagem é enviada.
2. **ARM à frente do vídeo.** Nas telas paradas (menu, pausa), cada quadro enviava só o `WAITV`, e a fila acumulava até 32 deles, deixando o ARM cerca de 0,5 s à frente do vídeo. A resposta à tecla seguinte entrava atrás desses `WAITV`. Agora o jogo espera o fim de cada quadro (`copro_espera_fim()`) antes de começar o próximo (seção 4.3).
3. **Espera do driver.** Em uma versão anterior do driver, a espera lia o status sem parar e o processo usava 100% de um núcleo. A espera em duas fases (seção 6.2) reduziu esse uso para menos de 7%.

### 9.2. Orçamento de tempo por quadro

Um quadro de vídeo tem 800 × 525 = **420.000 ciclos** de 25 MHz (16,8 ms). Dentro dele:

* **Execução das instruções:** uma instrução comum leva 3 ciclos (120 ns). Mesmo as trocas de tela, com 1.200 `SET_TILE`, levam menos de 0,2 ms para executar. O limite não é o coprocessador.
* **Renderizador de polígonos:** a limpeza do buffer consome 76.800 ciclos (3,1 ms). Sobram cerca de 343.000 ciclos para varrer os retângulos envolventes dos 32 slots, o equivalente a mais de 4 telas inteiras de pixels. Se esse limite fosse ultrapassado, a troca de buffers ficaria para o vblank seguinte e só a camada de polígonos passaria a 30 Hz; o fundo e os sprites continuariam a 60 Hz. No jogo, os polígonos são pequenos (cursor, estilhaços, confetes) e ficam muito abaixo desse limite.
* **Comunicação ARM–FPGA:** cada palavra passa pelo handshake de 4 fases, com várias leituras do status pela ponte. É a parte mais lenta do caminho de uma instrução, e por isso o jogo envia só o que mudou (seção 4.3).

### 9.3. Gargalos e limitações de desempenho

* **Linux sem tempo real.** O jogo roda como um processo comum do Linux, que pode ficar alguns instantes sem executar. Isso não afeta a imagem, gerada pela FPGA, mas em uma placa com mais carga poderia atrasar a resposta a eventos isolados. Na sessão medida, isso não ocorreu.
* **Resposta medida até o envio, não até a tela.** O tempo de resposta é medido até a cena ser entregue ao coprocessador. Como o ARM fica no máximo um quadro à frente do vídeo, a mudança aparece no monitor no máximo um quadro depois (16,8 ms).
* **Leitura da tabela durante o desenho.** O renderizador lê cada slot no momento em que vai desenhá-lo. Se o ARM estiver alterando os vértices de um polígono nesse instante, aquele polígono pode aparecer com a forma intermediária por um quadro.

### 9.4. Melhorias possíveis

* Registrar a distribuição dos tempos de resposta (e não só a média e o máximo), para uma análise mais detalhada.
* Usar uma interrupção do vblank, tratada por um módulo do kernel, no lugar da leitura periódica do status.
* Copiar a tabela de polígonos para uma área de "sombra" no início do vblank, para que o desenho de um quadro use sempre um estado consistente.
* Limpar o buffer apenas na área ocupada pelos polígonos do quadro anterior, em vez da tela inteira.
* Implementar a paleta programável (`SET_PAL`, opcode 10 já reservado).

---

## 10. Status de Atendimento dos Requisitos

Legenda: ✅ Atendido · ⚠️ Parcialmente atendido (justificado) · ❌ Não atendido (justificado)

### 10.1. Ambiente de execução

- [x] ✅ Jogo executa no ARM (HPS) da DE1-SoC, sob Linux
- [x] ✅ Ambiente de execução completo: `Makefile` e instruções de reprodução (seção 11)
- [x] ✅ Acesso ao coprocessador exclusivamente pelo driver (MMIO)
- [x] ✅ Nenhuma biblioteca gráfica de terceiros; toda a imagem é gerada pelo coprocessador
- [x] ✅ A aplicação não acessa registradores diretamente nem desenha pixels no ARM
- [x] ✅ Ajustes no coprocessador preservam a ISA do Problema 2 (seção 5.3)

### 10.2. Driver (Assembly ARM)

- [x] ✅ API estável acessada pelo C, seguindo a convenção de chamadas ARM
- [x] ✅ Comandos de desenho (background, sprites e polígonos), controle de quadro (`WAITV`) e consulta de status
- [ ] ⚠️ **Carregamento de recursos (paleta, tiles e padrões de sprites)** — parcialmente atendido. O mapa do fundo é carregado em tempo de execução pelo `SET_TILE`. Os padrões de tiles e de sprites ficam em ROMs geradas pelos scripts de `ferramentas/` e entram na FPGA na compilação; a ISA do Problema 2 não tem instrução para escrevê-los em tempo de execução, e criar uma alteraria a ISA.
- [x] ✅ Sincronização com o coprocessador (*valid*, *ack*, *busy*, *done*) e tempo limite nas esperas
- [ ] ⚠️ **Tratamento de comandos inválidos** — parcialmente atendido. O coprocessador trata opcodes inválidos como `NOP` e sinaliza no bit `err`, e o driver retorna −1 quando o hardware não responde. O driver, porém, não confere o bit `err` após cada envio: essa verificação fica a cargo da aplicação, por `copro_status()`.
- [x] ✅ API documentada (seção 6.2 e comentários de `copro.h`)

### 10.3. Aplicação do jogo (C)

- [x] ✅ Pontuação, movimentação de objetos e eliminação de agrupamentos
- [x] ✅ Máquina de estados com abertura, menu, partida, pausa e fim de jogo
- [x] ✅ Leitura do teclado e do mouse USB
- [x] ✅ Cena atualizada com tiles, sprites e polígonos
- [ ] ❌ **Paleta programável** — não implementada, como já informado no Problema 2. As cores usam o mapeamento fixo RGB332.
- [x] ✅ Lógica com taxa medida de 59,5 atualizações por segundo (requisito: ≥ 30)
- [x] ✅ Resposta às entradas em até 100 ms: média de 9,2 ms e pior caso de 18,9 ms (seção 9.1)
- [x] ✅ Imagem estável, sem perda de sincronismo

### 10.4. Demonstração e testes

- [x] ✅ Jogo completo na placa, com teclado, mouse e saída VGA
- [x] ✅ Cenários de teste do roteiro (seção 8.1)
- [x] ✅ Medição de latência, taxa de atualização e uso de CPU (seções 8.2 e 9)
- [x] ✅ Testbenches dos módulos não alterados passando com o RTL atual (seção 8.3)
- [ ] ⚠️ **Testbenches do renderizador com *framebuffer* e de integração** — não atualizados para a nova versão; validados em hardware (seção 8.3)

---

## 11. Instruções de Reprodução

### 11.1. Estrutura da entrega

```
PBL3/
├── README.md                 este relatório
├── imagens/                  figuras do relatório e capas dos vídeos
├── videos/                   vídeos da demonstração na placa
├── quartus/                  projeto Quartus completo (soc_system.qpf)
│   ├── rtl/                  RTL do coprocessador (inclui renderizador_fb.v)
│   └── output_files/         soc_system.sof e relatórios de compilação e timing
├── software/
│   ├── driver/               driver em Assembly ARM (driver_copro.s) e copro.h
│   ├── jogo/                 o jogo: jogo.c, logica.c, fase.c, entrada.c, efeitos.c, jogo.h, Makefile
│   └── menu/                 menu interativo do Problema 2 (para testar o coprocessador instrução por instrução)
├── simulacao/
│   ├── rodar_testes.sh       roda todos os testbenches
│   ├── tb/                   testbenches auto-verificáveis
│   └── sim_modelos/          modelos das memórias para a simulação
└── ferramentas/
    ├── gera_sprites_jogo.py  gera a ROM de sprites com os desenhos do jogo
    ├── sprites/              catálogo da ROM de sprites
    └── fundo/                catálogo e tabela dos tiles
```

### 11.2. Hardware

1. Copie a pasta para um caminho sem espaços nem acentos.
2. Abra o **Quartus Prime** (25.1 ou compatível com Cyclone V) e, em **File → Open Project**, selecione `quartus/soc_system.qpf`.
3. (Opcional) Em **Platform Designer**, abra `soc_system.qsys` e clique em **Generate HDL**. O sistema é o mesmo do Problema 2 (3 PIOs).
4. Compile em **Processing → Start Compilation**, ou use diretamente o arquivo `quartus/output_files/soc_system.sof`.
5. Em **Tools → Programmer**, grave o `.sof` no dispositivo `5CSEMA5` e conecte um monitor à saída VGA.

Para alterar algum desenho do jogo, edite `ferramentas/gera_sprites_jogo.py`, rode `python3 ferramentas/gera_sprites_jogo.py` dentro da pasta `PBL3/` e recompile o projeto no Quartus. O script atualiza o `quartus/sprites_rom.mif`, o modelo de simulação e o catálogo de sprites.

### 11.3. Software (no Linux da placa)

Conecte o teclado e o mouse USB à placa. Copie a pasta `software/` para a placa, mantendo `jogo/` ao lado de `driver/`, e compile:

```bash
cd software/jogo
make                 # ou: gcc -O2 -pthread -o diploma jogo.c logica.c fase.c entrada.c efeitos.c -I../driver ../driver/driver_copro.s
sudo ./diploma
```

O `sudo` é necessário porque o driver abre `/dev/mem` (MMIO) e o jogo lê o teclado e o mouse em `/dev/input/event*`. Ao sair (Q ou ESC no menu), o programa imprime as medidas de desempenho da sessão.

---

## 12. Demonstração em Hardware

Vídeos gravados no laboratório, com o jogo rodando na DE1-SoC, controlado pelo teclado e pelo mouse USB e exibido no monitor VGA. A demonstração oficial é feita ao vivo na placa; os vídeos servem como registro.

### 12.1. Início da partida e passagem de semestre

A partida começa no 1º semestre, com as setas de ajuda piscando ao lado das primeiras escadas. O aluno sobe a torre desviando das peças, pega o diploma (1000 pontos) e passa para o 2º semestre, em que as vigas mudam de material (de metal para tijolo). Mais à frente, o aluno é atingido por uma peça e perde uma vida.

<p align="center">
  <a href="videos/video2.mp4">
    <img src="imagens/capa_video2.jpg" alt="Início da partida e passagem para o 2º semestre" width="35%">
  </a>
</p>
<p align="center"><em>Clique na imagem para abrir o vídeo (<code>videos/video2.mp4</code>).</em></p>

### 12.2. Eliminação de agrupamentos na caixa de componentes

As peças que chegam ao chão caem na caixa de componentes. Quando 3 peças iguais se encostam, o grupo some com estilhaços e a pontuação sobe 1.500 pontos (500 × 3 peças).

<p align="center">
  <a href="videos/video3.mp4">
    <img src="imagens/capa_video3.jpg" alt="Eliminação de agrupamentos na caixa" width="60%">
  </a>
</p>
<p align="center"><em>Clique na imagem para abrir o vídeo (<code>videos/video3.mp4</code>).</em></p>

### 12.3. Caixa de componentes enchendo

A caixa está quase cheia, e a barra de lotação, à esquerda dela, fica vermelha. Se a caixa lotar, o aluno é reprovado na hora.

<p align="center">
  <a href="videos/video4.mp4">
    <img src="imagens/capa_video4.jpg" alt="Caixa de componentes quase cheia" width="60%">
  </a>
</p>
<p align="center"><em>Clique na imagem para abrir o vídeo (<code>videos/video4.mp4</code>).</em></p>

### 12.4. Partida no 5º semestre

No 5º semestre, o professor arremessa mais rápido e as peças rolam mais depressa. Ao lado dele aparecem os raios de fúria, desenhados com polígonos (a partir do 3º semestre), e o cursor do mouse aparece na tela em forma de cruz.

<p align="center">
  <a href="videos/video1.mp4">
    <img src="imagens/capa_video1.jpg" alt="Partida no 5º semestre" width="35%">
  </a>
</p>
<p align="center"><em>Clique na imagem para abrir o vídeo (<code>videos/video1.mp4</code>).</em></p>

### 12.5. Fim de jogo

Tela de fim de jogo depois que as vidas acabaram, com o motivo da reprovação, a pontuação final e o semestre alcançado.

<p align="center">
  <img src="imagens/image1.jpeg" alt="Tela de fim de jogo: reprovado" width="60%">
</p>
<p align="center"><em>Tela de fim de jogo na placa: 6.700 pontos, 3º semestre alcançado.</em></p>

---

## 13. Referências

Patterson, D. A., & Hennessy, J. L. (2018). *Computer Organization and Design*. Cambridge, MA: Morgan Kaufmann Publishers.

Terasic. *DE1-SoC User Manual*.

Intel. *Cyclone V Hard Processor System Technical Reference Manual*.

Intel. *Embedded Peripherals IP User Guide* (Avalon PIO Core).

The Linux Kernel Documentation. *Input Subsystem: event interface (evdev)*.

ARM. *Procedure Call Standard for the Arm Architecture (AAPCS)*.

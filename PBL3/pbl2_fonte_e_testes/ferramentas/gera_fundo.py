#!/usr/bin/env python3
# ============================================================================
# gera_fundo.py - GERA o conteudo do background: os TILES (ROM de cenario) e o
#                 MAPA INICIAL (tilemap que aparece ao ligar / apos o reset)
#
# Como funciona:
#   1. "Pinta" a cena inicial inteira (320x240 pixels logicos, cores RGB332):
#      ceu em degrade, nuvens, montanhas, cidade com janelas, rua.
#   2. Corta a cena em blocos de 8x8 (40 x 30 = 1200 blocos) e junta os blocos
#      repetidos: cada bloco DIFERENTE vira um tile da ROM, e o mapa guarda
#      qual tile vai em cada posicao.
#   3. Acrescenta tiles avulsos em posicoes FIXAS, para usar com SET_TILE:
#      fonte (0-9, A-Z, simbolos) e materiais (tijolo, agua, lava...).
#   4. Grava os arquivos.
#
# Saidas (rode na pasta pbl2_fonte_e_testes):  python3 ferramentas/gera_fundo.py
#   rtl/memorias/bg_tiles.mif       ROM de tiles (256 tiles x 64 pixels)
#   rtl/memorias/mapa_inicial.mif   mapa inicial 40x30 (RAM do tilemap + ROM de restauracao)
#   sim_modelos/bg_tiles.hex, sim_modelos/mapa_inicial.hex   (mesmo conteudo, para simulacao)
#   ferramentas/fundo/cena_inicial.png      como a cena fica
#   ferramentas/fundo/catalogo_tiles.png    todos os tiles com o numero de cada um
#   ferramentas/fundo/tabela_tiles.md       lista dos tiles uteis para SET_TILE
#
# Para mudar o fundo: altere as funcoes de desenho (ou os tiles avulsos) e rode
# de novo. A cena repete na horizontal a cada 320 px (o scroll da a volta sem emenda).
#
# Formato de cor RGB332: RRR GGG BB  (ex.: 0xE0 vermelho, 0x1C verde, 0x03 azul)
# ============================================================================
import os
import sys

L, A = 320, 240                 # cena em pixels logicos
COLS, LINS = 40, 30             # mapa em tiles
PRIMEIRO_AVULSO = 160           # tiles 160..255 sao fixos (fonte e materiais)


def rgb332(r, g, b):
    """r, g de 0 a 7; b de 0 a 3."""
    return (r << 5) | (g << 2) | b


def rgb(c):
    """RGB332 -> (R, G, B) 0-255, igual ao conversor do VGA."""
    return ((c >> 5) * 255 // 7, ((c >> 2) & 7) * 255 // 7, (c & 3) * 255 // 3)


# ---------------------------------------------------------------- paleta
CEU_TOPO      = (50, 100, 200)        # degrade do ceu (RGB 0-255, antes de quantizar)
CEU_HORIZONTE = (200, 230, 255)
NUVEM         = rgb332(7, 7, 3)
NUVEM_SOMBRA  = rgb332(5, 6, 3)
MONTANHA      = rgb332(3, 3, 2)
MONTANHA_LUZ  = rgb332(4, 4, 3)
MORRO         = rgb332(1, 4, 1)
MORRO_ESCURO  = rgb332(0, 3, 0)
PAREDES       = [rgb332(4, 4, 2), rgb332(5, 3, 1), rgb332(2, 2, 2), rgb332(3, 4, 3)]
JANELA_ACESA  = rgb332(7, 7, 0)
JANELA_APAG   = rgb332(1, 1, 1)
CALCADA       = rgb332(5, 5, 2)
CALCADA_JUNTA = rgb332(4, 4, 2)
ASFALTO       = rgb332(2, 2, 1)
FAIXA         = rgb332(7, 6, 0)
GRAMA         = rgb332(1, 5, 1)
GRAMA_ESCURA  = rgb332(0, 4, 0)
TERRA         = rgb332(4, 2, 0)
TERRA_ESCURA  = rgb332(3, 1, 0)

BAYER4 = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def quantiza(v, niveis, x, y):
    """Dithering ordenado: canal 0-255 -> 0..niveis-1, alternando niveis vizinhos."""
    pos = v * (niveis - 1) / 255.0
    base = int(pos)
    limiar = (BAYER4[y % 4][x % 4] + 0.5) / 16.0
    return min(niveis - 1, base + (1 if pos - base > limiar else 0))


# ---------------------------------------------------------------- desenho da cena
cena = [[0] * L for _ in range(A)]


def ponto(x, y, c):
    if 0 <= y < A:
        cena[y][x % L] = c          # % L: a cena e circular na horizontal


def desenha_ceu():
    fim = 150                        # y onde o degrade chega no horizonte
    for y in range(A):
        t = min(1.0, y / fim)
        cor = [int(CEU_TOPO[i] + (CEU_HORIZONTE[i] - CEU_TOPO[i]) * t) for i in range(3)]
        for x in range(L):
            cena[y][x] = rgb332(quantiza(cor[0], 8, x, y), quantiza(cor[1], 8, x, y),
                                quantiza(cor[2], 4, x, y))


def desenha_nuvem(cx, cy, bolhas):
    """bolhas: lista de (dx, dy, raio_x, raio_y). Parte de baixo fica sombreada."""
    for dx, dy, rx, ry in bolhas:
        for y in range(cy + dy - ry, cy + dy + ry + 1):
            for x in range(cx + dx - rx, cx + dx + rx + 1):
                if ((x - cx - dx) / rx) ** 2 + ((y - cy - dy) / ry) ** 2 <= 1.0:
                    ponto(x, y, NUVEM_SOMBRA if y > cy + 3 else NUVEM)


NUVEM_A = [(0, 0, 14, 7), (12, -4, 11, 8), (24, 1, 12, 6), (-12, 2, 9, 5)]
NUVEM_B = [(0, 0, 10, 5), (9, -3, 9, 6), (18, 1, 8, 4)]


def desenha_montanhas(picos, base, cor, cor_luz):
    """Montanhas com encostas de 45 graus: altura(x) = max(pico - |x - xp|)."""
    for x in range(L):
        topo = A
        for xp, yp in picos:
            d = min(abs(x - xp), L - abs(x - xp))      # distancia circular
            topo = min(topo, yp + d)
        for y in range(topo, base):
            # lado esquerdo do pico mais claro (luz vindo da esquerda)
            lado_luz = any((xp - x) % L < 40 and yp + ((xp - x) % L) == topo for xp, yp in picos)
            ponto(x, y, cor_luz if lado_luz and y < topo + 3 else cor)


PREDIOS = [  # (x, largura, topo) - tudo multiplo de 8; janelas em grade de 8x8
    (0, 32, 136), (40, 24, 112), (64, 40, 144), (112, 24, 120), (144, 32, 152),
    (176, 24, 128), (200, 40, 104), (248, 24, 144), (280, 32, 120),
]
CHAO_CIDADE = 200


def desenha_cidade():
    semente = 7
    for i, (x0, larg, topo) in enumerate(PREDIOS):
        parede = PAREDES[i % len(PAREDES)]
        for y in range(topo, CHAO_CIDADE):
            for x in range(x0, x0 + larg):
                ponto(x, y, parede)
        # beiral escuro no topo (1 linha)
        for x in range(x0, x0 + larg):
            ponto(x, topo, JANELA_APAG)
        # janelas: uma por bloco 8x8, a partir do 2o bloco
        for ty in range(topo + 8, CHAO_CIDADE - 8, 8):
            for tx in range(x0, x0 + larg, 8):
                semente = (semente * 1103515245 + 12345) & 0x7FFFFFFF
                acesa = (semente >> 16) % 3 != 0
                for y in range(ty + 2, ty + 6):
                    for x in range(tx + 2, tx + 6):
                        ponto(x, y, JANELA_ACESA if acesa else JANELA_APAG)
        # antena no predio mais alto
        if topo == min(p[2] for p in PREDIOS):
            for y in range(topo - 12, topo):
                ponto(x0 + larg // 2, y, JANELA_APAG)
            ponto(x0 + larg // 2, topo - 13, rgb332(7, 0, 0))


def desenha_rua():
    for x in range(L):
        for y in range(200, 208):                      # calcada
            ponto(x, y, CALCADA_JUNTA if (x % 16 == 0 or y == 200) else CALCADA)
        for y in range(208, 224):                      # asfalto + faixa central tracejada
            faixa = (y in (215, 216)) and (x % 32 < 16)
            ponto(x, y, FAIXA if faixa else ASFALTO)
        for y in range(224, 232):                      # grama
            ponto(x, y, GRAMA_ESCURA if (y == 224 or (x * 7 + y) % 11 == 0) else GRAMA)
        for y in range(232, 240):                      # terra
            ponto(x, y, TERRA_ESCURA if (x * 13 + y * 7) % 17 == 0 else TERRA)


desenha_ceu()
desenha_nuvem(48, 36, NUVEM_A)
desenha_nuvem(208, 36, NUVEM_A)           # mesma nuvem, mesma linha, x multiplo de 8: reaproveita tiles
desenha_nuvem(128, 72, NUVEM_B)
desenha_nuvem(288, 72, NUVEM_B)
desenha_montanhas([(40, 104), (120, 96), (200, 112), (272, 96)], 200, MONTANHA, MONTANHA_LUZ)
desenha_montanhas([(16, 160), (96, 152), (176, 168), (256, 152)], 200, MORRO, MORRO_ESCURO)
desenha_cidade()
desenha_rua()

# ---------------------------------------------------------------- corte em tiles
tiles = []                      # lista de tuplas de 64 cores
indice = {}                     # tupla -> numero do tile
mapa = [0] * (COLS * LINS)
for lin in range(LINS):
    for col in range(COLS):
        t = tuple(cena[lin * 8 + y][col * 8 + x] for y in range(8) for x in range(8))
        if t not in indice:
            indice[t] = len(tiles)
            tiles.append(t)
        mapa[lin * COLS + col] = indice[t]
n_cena = len(tiles)
if n_cena > PRIMEIRO_AVULSO:
    sys.exit(f"ERRO: a cena usa {n_cena} tiles diferentes (maximo {PRIMEIRO_AVULSO}). Simplifique o desenho.")
while len(tiles) < PRIMEIRO_AVULSO:
    tiles.append(tuple([0] * 64))

# ---------------------------------------------------------------- tiles avulsos
FONTE_FUNDO, FONTE_COR = rgb332(0, 0, 1), rgb332(7, 7, 3)
FONTE = {  # 5x7, um texto de 5 caracteres por linha ('#' = aceso)
    "0": [".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###."],
    "1": ["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."],
    "2": [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"],
    "3": ["####.", "....#", "....#", ".###.", "....#", "....#", "####."],
    "4": ["...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#."],
    "5": ["#####", "#....", "####.", "....#", "....#", "#...#", ".###."],
    "6": [".###.", "#....", "#....", "####.", "#...#", "#...#", ".###."],
    "7": ["#####", "....#", "...#.", "..#..", ".#...", ".#...", ".#..."],
    "8": [".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###."],
    "9": [".###.", "#...#", "#...#", ".####", "....#", "....#", ".###."],
    "A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    "B": ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
    "C": [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
    "D": ["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."],
    "E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
    "F": ["#####", "#....", "#....", "####.", "#....", "#....", "#...."],
    "G": [".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".####"],
    "H": ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    "I": [".###.", "..#..", "..#..", "..#..", "..#..", "..#..", ".###."],
    "J": ["..###", "...#.", "...#.", "...#.", "...#.", "#..#.", ".##.."],
    "K": ["#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#"],
    "L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
    "M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
    "N": ["#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#", "#...#"],
    "O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    "P": ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
    "Q": [".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#"],
    "R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
    "S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
    "T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
    "U": ["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    "V": ["#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#.."],
    "W": ["#...#", "#...#", "#...#", "#.#.#", "#.#.#", "#.#.#", ".#.#."],
    "X": ["#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#"],
    "Y": ["#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "..#.."],
    "Z": ["#####", "....#", "...#.", "..#..", ".#...", "#....", "#####"],
    " ": ["....."] * 7,
    ":": [".....", "..#..", "..#..", ".....", "..#..", "..#..", "....."],
    "!": ["..#..", "..#..", "..#..", "..#..", "..#..", ".....", "..#.."],
    "-": [".....", ".....", ".....", "#####", ".....", ".....", "....."],
    ".": [".....", ".....", ".....", ".....", ".....", ".##..", ".##.."],
    "?": [".###.", "#...#", "....#", "...#.", "..#..", ".....", "..#.."],
}
ORDEM_FONTE = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ :!-.?"
avulsos = []                    # (numero, nome, pixels)


def tile_fonte(ch):
    px = [FONTE_FUNDO] * 64
    for y, linha in enumerate(FONTE[ch]):
        for x, c in enumerate(linha):
            if c == "#":
                px[y * 8 + x + 1] = FONTE_COR
    return px


num = PRIMEIRO_AVULSO
for ch in ORDEM_FONTE:
    avulsos.append((num, f"letra '{ch}'", tile_fonte(ch)))
    num += 1


def material(func):
    return [func(x, y) for y in range(8) for x in range(8)]


MATERIAIS = [
    ("tijolo", lambda x, y: rgb332(5, 5, 2) if (y % 4 == 3 or (x + (4 if y >= 4 else 0)) % 8 == 0)
        else rgb332(5, 1, 0)),
    ("pedra", lambda x, y: rgb332(2, 2, 1) if (x * 5 + y * 3) % 7 == 0 else
        (rgb332(5, 5, 2) if (x + y) % 9 == 0 else rgb332(4, 4, 2))),
    ("grama", lambda x, y: rgb332(1, 6, 1) if y < 3 or (y < 5 and x % 3 == 0) else
        (rgb332(4, 2, 0) if (x + y) % 5 else rgb332(3, 1, 0))),
    ("terra", lambda x, y: rgb332(3, 1, 0) if (x * 3 + y * 5) % 7 == 0 else rgb332(4, 2, 0)),
    ("agua (quadro A)", lambda x, y: rgb332(6, 7, 3) if (y == 2 and x % 4 < 2) or (y == 6 and x % 4 >= 2)
        else rgb332(1, 3, 3)),
    ("agua (quadro B)", lambda x, y: rgb332(6, 7, 3) if (y == 2 and x % 4 >= 2) or (y == 6 and x % 4 < 2)
        else rgb332(1, 3, 3)),
    ("caixa de madeira", lambda x, y: rgb332(2, 1, 0) if (x in (0, 7) or y in (0, 7) or x == y or x == 7 - y)
        else rgb332(5, 3, 1)),
    ("metal", lambda x, y: rgb332(2, 2, 1) if (x, y) in ((1, 1), (6, 1), (1, 6), (6, 6)) else
        (rgb332(6, 6, 3) if x == 0 or y == 0 else (rgb332(3, 3, 2) if x == 7 or y == 7 else rgb332(5, 5, 2)))),
    ("lava (quadro A)", lambda x, y: rgb332(7, 6, 0) if (x + y) % 6 == 0 else
        (rgb332(7, 3, 0) if (x * 2 + y) % 5 < 2 else rgb332(6, 0, 0))),
    ("lava (quadro B)", lambda x, y: rgb332(7, 6, 0) if (x + y + 3) % 6 == 0 else
        (rgb332(7, 3, 0) if (x * 2 + y + 2) % 5 < 2 else rgb332(6, 0, 0))),
    ("gelo", lambda x, y: rgb332(7, 7, 3) if x == y or x == y + 4 else rgb332(5, 7, 3)),
    ("areia", lambda x, y: rgb332(6, 5, 1) if (x * 7 + y * 3) % 5 else rgb332(5, 4, 1)),
    ("janela acesa (parede cinza)", lambda x, y: JANELA_ACESA if 2 <= x < 6 and 2 <= y < 6 else PAREDES[0]),
    ("janela apagada (parede cinza)", lambda x, y: JANELA_APAG if 2 <= x < 6 and 2 <= y < 6 else PAREDES[0]),
    ("preto", lambda x, y: 0),
    ("branco", lambda x, y: rgb332(7, 7, 3)),
]
num = 208
for nome, f in MATERIAIS:
    avulsos.append((num, nome, material(f)))
    num += 1
while len(tiles) < 256:
    tiles.append(tuple([0] * 64))
for n, nome, px in avulsos:
    tiles[n] = tuple(px)
NUM = {nome: n for n, nome, _ in avulsos}


def onde_na_cena(t):
    return [(i // COLS, i % COLS) for i, v in enumerate(mapa) if v == t]


# ---------------------------------------------------------------- gravacao
def grava_mif(caminho, dados):
    with open(caminho, "w") as f:
        f.write(f"-- gerado por ferramentas/gera_fundo.py\nDEPTH = {len(dados)};\nWIDTH = 8;\n"
                "ADDRESS_RADIX = DEC;\nDATA_RADIX = HEX;\nCONTENT BEGIN\n")
        for i, v in enumerate(dados):
            f.write(f"{i} : {v:02X};\n")
        f.write("END;\n")


def grava_hex(caminho, dados):
    with open(caminho, "w") as f:
        f.write("".join(f"{v:02X}\n" for v in dados))


rom = [p for t in tiles for p in t]
os.makedirs("ferramentas/fundo", exist_ok=True)
grava_mif("rtl/memorias/bg_tiles.mif", rom)
grava_mif("rtl/memorias/mapa_inicial.mif", mapa)
grava_hex("sim_modelos/bg_tiles.hex", rom)
grava_hex("sim_modelos/mapa_inicial.hex", mapa)

# tabela para consulta
janela_on = indice.get(tuple(material(MATERIAIS[12][1])))
janela_off = indice.get(tuple(material(MATERIAIS[13][1])))
with open("ferramentas/fundo/tabela_tiles.md", "w") as f:
    f.write("# Tiles do background (gerado por `ferramentas/gera_fundo.py`)\n\n")
    f.write(f"- **0 a {n_cena - 1}**: pedacos da cena inicial (ceu, nuvens, montanhas, cidade, rua) - "
            "veja os numeros em `catalogo_tiles.png`\n")
    f.write(f"- **{n_cena} a {PRIMEIRO_AVULSO - 1}**: livres (pretos)\n")
    f.write(f"- **{PRIMEIRO_AVULSO} a {avulsos[-1][0]}**: tiles avulsos, sempre nos mesmos numeros "
            f"(**{avulsos[-1][0] + 1} a 255** livres):\n\n")
    f.write("| Tile | Conteudo |\n|---|---|\n")
    for n, nome, _ in avulsos:
        f.write(f"| {n} | {nome} |\n")
    f.write("\nTexto: `tile = 160 + digito` para 0-9 e `tile = 170 + (letra - 'A')` para A-Z; "
            "espaco = 196.\n\n")
    if janela_on is not None and janela_off is not None:
        f.write(f"Na cena, a janela acesa de parede cinza e o tile **{janela_on}** e a apagada o "
                f"**{janela_off}** (iguais aos avulsos 220/221). Algumas posicoes (linha, coluna) com janela "
                f"acesa: {onde_na_cena(janela_on)[:8]}\n")
print(f"cena: {n_cena} tiles diferentes; avulsos: {len(avulsos)} (de {PRIMEIRO_AVULSO} a {num - 1})")
print(f"janela cinza acesa = tile {janela_on}, apagada = tile {janela_off}")
if janela_on is not None:
    print("posicoes com janela cinza acesa:", onde_na_cena(janela_on)[:12])

# imagens (opcional: precisa do Pillow)
try:
    from PIL import Image, ImageDraw
except ImportError:
    print("(Pillow nao instalado: imagens nao geradas)")
    sys.exit(0)
im = Image.new("RGB", (L, A))
for y in range(A):
    for x in range(L):
        im.putpixel((x, y), rgb(cena[y][x]))
im.resize((L * 2, A * 2), Image.NEAREST).save("ferramentas/fundo/cena_inicial.png")

ESC, CEL = 4, 8 * 4 + 14                      # cada tile ampliado 4x, com espaco para o numero
cat = Image.new("RGB", (16 * CEL, 16 * CEL), (40, 40, 40))
d = ImageDraw.Draw(cat)
for n, t in enumerate(tiles):
    cx, cy = (n % 16) * CEL, (n // 16) * CEL
    for y in range(8):
        for x in range(8):
            d.rectangle([cx + 2 + x * ESC, cy + 12 + y * ESC, cx + 2 + x * ESC + ESC - 1,
                         cy + 12 + y * ESC + ESC - 1], fill=rgb(t[y * 8 + x]))
    d.text((cx + 2, cy), str(n), fill=(255, 255, 255))
cat.save("ferramentas/fundo/catalogo_tiles.png")
print("imagens: ferramentas/fundo/cena_inicial.png, ferramentas/fundo/catalogo_tiles.png")

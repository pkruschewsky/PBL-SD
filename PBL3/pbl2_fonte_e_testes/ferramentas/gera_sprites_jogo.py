#!/usr/bin/env python3
# ============================================================================
# gera_sprites_jogo.py - desenhos do jogo do PBL3 na ROM de sprites
#
# A ROM de sprites tem 128 tiles de 8x8 = 32 desenhos de 16x16 (cada desenho
# usa 4 tiles seguidos: sup. esq., sup. dir., inf. esq., inf. dir.).
# Este script grava os desenhos do jogo nas posicoes 0 a 16:
#
#    0..3  professor parado (32x32: SE, SD, IE, ID)
#    4..7  professor arremessando (32x32: SE, SD, IE, ID)
#    8 aluno parado   9 aluno andando   10 aluno na escada
#   11 CPU   12 memoria RAM   13 HD   14 disquete
#   15 diploma   16 faisca
#
# Os desenhos 17 a 31 (coracao, estrela, ..., chave, bandeira) continuam
# como estavam.
#
# Rode na pasta pbl2_fonte_e_testes:   python3 ferramentas/gera_sprites_jogo.py
# Saidas: ../coprocessador_pbl2_quartus/sprites_rom.mif (usado pela IP rom_sprites),
#         sim_modelos/sprites_rom.hex, ferramentas/sprites/catalogo_sprites.png
# Depois recompile o projeto no Quartus para a ROM nova ir para a FPGA.
# Cor 0 = transparente. Cores em RGB332.
# ============================================================================
import os


def rgb332(r, g, b):
    return (r << 5) | (g << 2) | b


# ---------------------------------------------------------------- paleta
COR = {
    '.': 0,
    'k': rgb332(1, 1, 0),      # contorno / preto
    'p': rgb332(7, 5, 2),      # pele
    's': rgb332(6, 4, 1),      # pele sombra
    'h': rgb332(5, 5, 2),      # cabelo/barba grisalhos
    'n': rgb332(3, 1, 0),      # cabelo castanho (aluno)
    'w': rgb332(7, 7, 3),      # branco
    'G': rgb332(6, 6, 3),      # cinza claro
    'g': rgb332(4, 4, 2),      # cinza
    'd': rgb332(2, 2, 1),      # cinza escuro
    'm': rgb332(3, 2, 0),      # marrom (paleto)
    'M': rgb332(2, 1, 0),      # marrom escuro
    'r': rgb332(7, 0, 0),      # vermelho
    'R': rgb332(4, 0, 0),      # vermelho escuro
    'y': rgb332(7, 6, 0),      # dourado
    'o': rgb332(7, 4, 0),      # laranja
    'b': rgb332(1, 2, 3),      # azul
    'B': rgb332(3, 5, 3),      # azul claro
    'j': rgb332(0, 1, 2),      # jeans
    'v': rgb332(0, 5, 0),      # verde placa
    'V': rgb332(0, 3, 0),      # verde escuro
    'c': rgb332(0, 0, 1),      # chip preto
    'e': rgb332(7, 7, 2),      # papel (diploma)
    'E': rgb332(6, 5, 1),      # papel sombra
}
CONTORNO = COR['k']


def grade(linhas, largura=16):
    assert len(linhas) == largura, (len(linhas), linhas)
    for l in linhas:
        assert len(l) == largura, (len(l), l)
    return [[COR[ch] for ch in l] for l in linhas]


def espelha_metade(metade):
    """recebe 32 linhas de 16 colunas (lado esquerdo) e devolve 32x32 simetrico"""
    return [l + l[::-1] for l in metade]


def contorna(img):
    h, w = len(img), len(img[0])
    out = [l[:] for l in img]
    for y in range(h):
        for x in range(w):
            if img[y][x] == 0 and any(0 <= x + dx < w and 0 <= y + dy < h and img[y + dy][x + dx]
                                      for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                out[y][x] = CONTORNO
    return out


# ---------------------------------------------------------------- professor 32x32
PROF_METADE = [
    "................",  # 0
    "................",  # 1
    "..........hhhhhh",  # 2
    "........hhhhhhhh",  # 3
    ".......hhhpppppp",  # 4
    ".......hhppppppp",  # 5
    "......hhpppppppp",  # 6
    "......hpkkkkkkpp",  # 7  oculos
    "......ppkBwBBkkk",  # 8
    "......ppkBBBBkpp",  # 9
    "......ppkkkkkkpp",  # 10
    ".......pppppppss",  # 11 nariz
    ".......phhhhhhhh",  # 12 bigode
    ".......hhhhhhkkk",  # 13 boca
    "........hhhhhhhh",  # 14 barba
    ".........hhhhhhh",  # 15
    ".......mmmmmmwwr",  # 16 gola + gravata
    ".....mmmmmmmmwwr",  # 17
    "....mmmmmmmmmmwr",  # 18
    "...mmmmmmmmmmmwr",  # 19
    "...mmMmmmmmmmmwr",  # 20
    "...mmMmmmmmmmmwr",  # 21
    "...mmMmmmmmmmmwr",  # 22
    "...mmMmmmmmmmmwR",  # 23
    "...ppMmmmmmmmmmm",  # 24 maos
    "...ppmmmmmmmmmmm",  # 25
    "......jjjjjjjjjj",  # 26 calca
    "......jjjjjjjjjj",  # 27
    "......jjjjjj....",  # 28
    "......jjjjjj....",  # 29
    ".....kkkkkkk....",  # 30 sapatos
    ".....kkkkkkk....",  # 31
]


def professor_parado():
    return contorna(grade(espelha_metade(PROF_METADE), 32))


def professor_arremessa():
    """braco direito (do lado de quem olha) levantado segurando um chip"""
    img = grade(espelha_metade(PROF_METADE), 32)
    P = COR
    # apaga o braco/mao de baixo do lado direito (colunas 26..28, linhas 20..25)
    for y in range(20, 26):
        for x in range(26, 29):
            img[y][x] = P['m'] if x < 28 else 0
    for y in range(24, 26):
        for x in range(27, 29):
            img[y][x] = P['m'] if x == 27 else 0
    # braco levantado: colunas 27..29, linhas 6..18
    for y in range(7, 19):
        for x in range(27, 30):
            img[y][x] = P['M'] if x == 27 else P['m']
    # mao (linhas 4..6) e chip na mao (linhas 0..3)
    for y in range(4, 7):
        for x in range(27, 30):
            img[y][x] = P['p']
    for y in range(0, 4):
        for x in range(26, 31):
            img[y][x] = P['d']
    img[1][28] = img[2][28] = P['G']
    for x in (26, 28, 30):
        if 0 <= x < 32:
            img[4][x] = img[4][x] if x in (27, 28, 29) else 0
    # boca aberta (gritando "prova surpresa!")
    for x in (14, 15, 16, 17):
        img[13][x] = P['R']
    return contorna(img)


def quarto(img32, qx, qy):
    return [l[qx * 16:(qx + 1) * 16] for l in img32[qy * 16:(qy + 1) * 16]]


# ---------------------------------------------------------------- aluno
ALUNO_PARADO = [
    "................",
    ".....nnnnnn.....",
    "....nnnnnnnn....",
    "....nnpppppnn...",
    "....npppkppp....",
    "....npppppps....",
    ".....ppppss.....",
    "..ooBBBBBBB.....",
    "..ooBBBBBBBB....",
    "..ooBBBBBBpp....",
    "..ooBBBBBB......",
    "...oBBBBBB......",
    "....jjjjjj......",
    "....jj..jj......",
    "....jj..jj......",
    "...kkk..kkk.....",
]
ALUNO_ANDA = [
    "................",
    ".....nnnnnn.....",
    "....nnnnnnnn....",
    "....nnpppppnn...",
    "....npppkppp....",
    "....npppppps....",
    ".....ppppss.....",
    "..ooBBBBBBB.....",
    "..ooBBBBBBBB....",
    "..ooBBBBBBBpp...",
    "..ooBBBBBB......",
    "...oBBBBBB......",
    "....jjjjjjj.....",
    "...jj....jj.....",
    "..jj......jj....",
    ".kkk......kkk...",
]
ALUNO_ESCADA = [
    "................",
    ".....nnnnnn.....",
    "....nnnnnnnn....",
    "....nnnnnnnn....",
    "....nnnnnnnn....",
    ".pp..nnnnnn..pp.",
    ".BB.BBBBBBBB.BB.",
    ".BBBBooooooBBBB.",
    "..BBBooooooBBB..",
    "....BooooooB....",
    "....BooooooB....",
    "....BBBBBBBB....",
    "....jjjjjjjj....",
    "....jjj..jjj....",
    "....jjj..jjj....",
    "....kkk..kkk....",
]

# ---------------------------------------------------------------- pecas de hardware
CPU = [
    "................",
    "....y.y..y.y....",
    "....y.y..y.y....",
    "..dddddddddddd..",
    "yyddddddddddddyy",
    "..ddGGGGGGGGdd..",
    "yyddGwwGGGGGddyy",
    "..ddGGGGGGGGdd..",
    "..ddGGGGGGGGdd..",
    "yyddGGGGGGGGddyy",
    "..ddGGGGGGGGdd..",
    "yyddddddddddddyy",
    "..dddddddddddd..",
    "....y.y..y.y....",
    "....y.y..y.y....",
    "................",
]
RAM = [
    "................",
    "................",
    "................",
    ".vvvvvvvvvvvvvv.",
    ".vccvccvccvccvv.",
    ".vccvccvccvccvv.",
    ".vccvccvccvccvv.",
    ".vccvccvccvccvv.",
    ".vvvvvvvvvvvvvv.",
    ".vVvVvVvVvVvVvv.",
    ".vvvvvv.vvvvvvv.",
    ".yyyyyy.yyyyyyy.",
    ".yyyyyy.yyyyyyy.",
    "................",
    "................",
    "................",
]
HD = [
    "................",
    ".GGGGGGGGGGGGGG.",
    ".GggggggggggggG.",
    ".GggggdddddgggG.",
    ".GgggddddddddgG.",
    ".GggddddwdddddG.",
    ".GggdddwwwdddgG.",
    ".GggddddwddddgG.",
    ".GggdddddddddgG.",
    ".GgggddddddddgG.",
    ".GggggdddddrrgG.",
    ".GggggggggrrggG.",
    ".GgggggggrrgggG.",
    ".GgggggggggggyG.",
    ".GGGGGGGGGGGGGG.",
    "................",
]
DISQUETE = [
    "................",
    ".bbbbGGGGGGGbb..",
    ".bbbbGGGddGGbbb.",
    ".bbbbGGGddGGbbb.",
    ".bbbbGGGddGGbbb.",
    ".bbbbGGGGGGGbbb.",
    ".bbbbbbbbbbbbbb.",
    ".bbbbbbbbbbbbbb.",
    ".bbwwwwwwwwwwbb.",
    ".bbwBBBBBBBBwbb.",
    ".bbwwwwwwwwwwbb.",
    ".bbwBBBBBBwwwbb.",
    ".bbwwwwwwwwwwbb.",
    ".bbwwwwwwwwwwbb.",
    ".bbbbbbbbbbbbbb.",
    "................",
]

# ---------------------------------------------------------------- objetivo e efeitos
DIPLOMA = [
    "................",
    "................",
    "..EeeeeeeeeeeE..",
    ".EeeeeeeeeeeeeE.",
    ".EekkkkkkkkkkeE.",
    ".EeeeeeeeeeeeeE.",
    ".EekkkkkkkkeeeE.",
    ".EeeeeeeeeeeeeE.",
    ".EekkkkkkkkkkeE.",
    ".EeeeeeeeerreeE.",
    ".EeeeeeeerrrreE.",
    ".EeeeeeeeerreeE.",
    "..EeeeeeeeRRe...",
    "..........R.R...",
    "................",
    "................",
]
FAISCA = [
    "................",
    ".......y........",
    "...y...y...y....",
    "....y..o..y.....",
    ".....yooo.y.....",
    "..y..ooyoo...y..",
    "...yooywyoo.y...",
    ".yyoyywwwyyoyy..",
    "...yooywyoo.y...",
    "..y..ooyoo...y..",
    ".....yooo.y.....",
    "....y..o..y.....",
    "...y...y...y....",
    ".......y........",
    "................",
    "................",
]


def todos():
    pp, pa = professor_parado(), professor_arremessa()
    lista = []
    nomes = []
    for nome, img in (("prof. parado", pp), ("prof. arremessa", pa)):
        for q, (qx, qy) in enumerate(((0, 0), (1, 0), (0, 1), (1, 1))):
            lista.append(quarto(img, qx, qy))
            nomes.append(f"{nome} {('SE', 'SD', 'IE', 'ID')[q]}")
    for nome, g in (("aluno parado", ALUNO_PARADO), ("aluno anda", ALUNO_ANDA),
                    ("aluno escada", ALUNO_ESCADA), ("CPU", CPU), ("memoria RAM", RAM),
                    ("HD", HD), ("disquete", DISQUETE), ("diploma", DIPLOMA),
                    ("faisca", FAISCA)):
        lista.append(contorna(grade(g)))
        nomes.append(nome)
    return pp, pa, lista, nomes

# ---------------------------------------------------------------- monta a ROM
def grava_desenho(rom, n, img):
    base = n * 4                                                # 1o tile do desenho
    for y in range(16):
        for x in range(16):
            tile = base + (y // 8) * 2 + (x // 8)
            rom[tile * 64 + (y % 8) * 8 + (x % 8)] = img[y][x]


if __name__ == "__main__":
    rom = [int(v, 16) for v in open("sim_modelos/sprites_rom.hex").read().split()]
    assert len(rom) == 8192
    _, _, lista, nomes = todos()
    for n, img in enumerate(lista):
        grava_desenho(rom, n, img)

    mif = "../coprocessador_pbl2_quartus/sprites_rom.mif"
    with open(mif, "w") as f:
        f.write("DEPTH = 8192;\nWIDTH = 8;\nADDRESS_RADIX = DEC;\nDATA_RADIX = HEX;\nCONTENT BEGIN\n\n")
        for i, v in enumerate(rom):
            f.write(f"{i} : {v:02X};\n")
        f.write("END;\n")
    with open("sim_modelos/sprites_rom.hex", "w") as f:
        f.write("".join(f"{v:02x}\n" for v in rom))
    print("desenhos gravados:", ", ".join(f"{n} {nome}" for n, nome in enumerate(nomes)))

    # catalogo com os 32 desenhos numerados
    try:
        from PIL import Image, ImageDraw
    except ImportError:
        raise SystemExit("(Pillow nao instalado: catalogo nao gerado)")
    os.makedirs("ferramentas/sprites", exist_ok=True)
    ESC, CEL = 4, 16 * 4 + 18
    cat = Image.new("RGB", (8 * CEL, 4 * CEL), (60, 60, 70))
    d = ImageDraw.Draw(cat)
    for n in range(32):
        cx, cy = (n % 8) * CEL, (n // 8) * CEL
        d.rectangle([cx + 4, cy + 14, cx + 4 + 16 * ESC - 1, cy + 14 + 16 * ESC - 1], fill=(120, 170, 230))
        for y in range(16):
            for x in range(16):
                v = rom[(n * 4 + (y // 8) * 2 + (x // 8)) * 64 + (y % 8) * 8 + (x % 8)]
                if v:
                    c = ((v >> 5) * 255 // 7, ((v >> 2) & 7) * 255 // 7, (v & 3) * 255 // 3)
                    d.rectangle([cx + 4 + x * ESC, cy + 14 + y * ESC,
                                 cx + 3 + (x + 1) * ESC, cy + 13 + (y + 1) * ESC], fill=c)
        d.text((cx + 4, cy + 1), f"desenho {n}", fill=(255, 255, 255))
    cat.save("ferramentas/sprites/catalogo_sprites.png")
    print("catalogo: ferramentas/sprites/catalogo_sprites.png")

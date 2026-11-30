#!/usr/bin/env python3
# ============================================================================
# gera_sprites.py - completa a ROM de sprites com os desenhos 20 a 31
#
# A ROM de sprites tem 128 tiles de 8x8 = 32 desenhos de 16x16 (cada desenho
# usa 4 tiles seguidos: sup. esq., sup. dir., inf. esq., inf. dir.).
# Os desenhos 0 a 19 (tiles 0 a 79) sao os da fase 1 e NAO sao alterados.
# Este script desenha os 12 que faltavam (tiles 80 a 127):
#
#   20 coracao   21 estrela   22 moeda      23 planeta    24 gema       25 asteroide
#   26 explosao  27 bomba     28 foguete    29 disco voador 30 chave    31 bandeira
#
# Rode na pasta pbl2_fonte_e_testes:   python3 ferramentas/gera_sprites.py
# Saidas: rtl/memorias/sprites_rom.mif, sim_modelos/sprites_rom.hex,
#         ferramentas/sprites/catalogo_sprites.png (os 32 desenhos numerados)
# Cor 0 = transparente. Cores em RGB332.
# ============================================================================
import math
import os


def rgb332(r, g, b):
    return (r << 5) | (g << 2) | b


CONTORNO = rgb332(1, 1, 0)
BRANCO, AMARELO, LARANJA = rgb332(7, 7, 3), rgb332(7, 7, 0), rgb332(7, 4, 0)
VERMELHO, VERM_ESC = rgb332(7, 0, 0), rgb332(4, 0, 0)
CINZA, CINZA_ESC, CINZA_CLARO = rgb332(4, 4, 2), rgb332(2, 2, 1), rgb332(6, 6, 3)
AZUL, AZUL_CLARO, CIANO = rgb332(1, 2, 3), rgb332(3, 5, 3), rgb332(2, 7, 3)
MAGENTA, ROSA = rgb332(6, 1, 2), rgb332(7, 4, 3)
MARROM = rgb332(3, 2, 0)


def desenho(cor_de):
    """cor_de(x, y) -> cor ou 0, com x e y no centro do pixel (0.5 .. 15.5).
    Depois pinta um contorno escuro em volta (pixels vazios vizinhos)."""
    img = [[cor_de(x + 0.5, y + 0.5) for x in range(16)] for y in range(16)]
    out = [linha[:] for linha in img]
    for y in range(16):
        for x in range(16):
            if img[y][x] == 0 and any(0 <= x + dx < 16 and 0 <= y + dy < 16 and img[y + dy][x + dx]
                                      for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                out[y][x] = CONTORNO
    return out


def sem_contorno(cor_de):
    return [[cor_de(x + 0.5, y + 0.5) for x in range(16)] for y in range(16)]


def dentro_poligono(px, py, pts):
    c = False
    for i in range(len(pts)):
        (x1, y1), (x2, y2) = pts[i], pts[(i + 1) % len(pts)]
        if (y1 > py) != (y2 > py) and px < (x2 - x1) * (py - y1) / (y2 - y1) + x1:
            c = not c
    return c


# ---------------------------------------------------------------- os 12 desenhos
def coracao(x, y):
    X, Y = (x - 8) / 6.3, (7.2 - y) / 6.3 + 0.15
    if (X * X + Y * Y - 1) ** 3 - X * X * Y ** 3 > 0:
        return 0
    if (x - 5) ** 2 + (y - 5) ** 2 < 2.2:
        return BRANCO
    return VERM_ESC if x + y > 19 else VERMELHO


ESTRELA = [(8 + (7.4 if i % 2 == 0 else 3.0) * math.sin(i * math.pi / 5),
            8.6 - (7.4 if i % 2 == 0 else 3.0) * math.cos(i * math.pi / 5)) for i in range(10)]


def estrela(x, y):
    if not dentro_poligono(x, y, ESTRELA):
        return 0
    return LARANJA if y > 10.5 else AMARELO


def moeda(x, y):
    d = ((x - 8) / 5.6) ** 2 + ((y - 8) / 7.0) ** 2
    if d > 1:
        return 0
    if d > 0.62:
        return LARANJA
    if 7 <= x < 9 and 4 <= y < 12:
        return LARANJA
    return BRANCO if (x - 6.5) ** 2 + (y - 5) ** 2 < 1.5 else AMARELO


def planeta(x, y):
    anel = abs(((x - 8) / 7.6) ** 2 + ((y - 8.5) / 2.4) ** 2 - 1) < 0.28
    corpo = (x - 8) ** 2 + (y - 8) ** 2 < 25
    if anel and (y > 8.5 or not corpo):
        return LARANJA
    if corpo:
        return AZUL_CLARO if int(y) % 4 < 2 else AZUL
    return 0


def gema(x, y):
    if abs(x - 8) / 6.5 + abs(y - 8.5) / 7.0 > 1 or y < 3:
        return 0
    if y < 7:
        return ROSA if x < 8 else MAGENTA
    return MAGENTA if x < 8 else rgb332(4, 0, 1)


def asteroide(x, y):
    a = math.atan2(y - 8, x - 8)
    r = 6.3 + 0.8 * math.sin(5 * a) + 0.4 * math.sin(3 * a + 1)
    if (x - 8) ** 2 + (y - 8) ** 2 > r * r:
        return 0
    if (x - 6) ** 2 + (y - 6) ** 2 < 2.5 or (x - 10) ** 2 + (y - 10.5) ** 2 < 1.8:
        return CINZA_ESC
    return CINZA_CLARO if x + y < 12 else CINZA


def explosao(x, y):
    a = math.atan2(y - 8, x - 8)
    d = math.hypot(x - 8, y - 8)
    r = 4.5 + 3.2 * abs(math.sin(4 * a))
    if d > r:
        return 0
    if d < 2.5:
        return BRANCO
    if d < 4.5:
        return AMARELO
    return LARANJA if d < r - 1.2 else VERMELHO


def bomba(x, y):
    if (x - 7) ** 2 + (y - 9.5) ** 2 < 30:
        return CINZA_CLARO if (x - 5) ** 2 + (y - 7.5) ** 2 < 2 else CINZA_ESC
    if 9.5 <= x < 11 and 2.5 <= y < 5 and abs((x - 9.5) - (5 - y) * 0.6) < 0.9:
        return MARROM
    if (x - 12) ** 2 + (y - 2) ** 2 < 2.3:
        return AMARELO if (x - 12) ** 2 + (y - 2) ** 2 < 0.8 else LARANJA
    return 0


def foguete(x, y):
    if 1 <= y < 6 and abs(x - 8) < (y - 0.5) * 0.65:          # bico
        return VERMELHO
    if 6 <= y < 12 and abs(x - 8) < 3:                         # corpo
        if (x - 8) ** 2 + (y - 7.5) ** 2 < 2:
            return CIANO
        return BRANCO if x < 8 else CINZA_CLARO
    if 9 <= y < 13 and 3 <= abs(x - 8) < 3 + (y - 8.5) * 0.9:  # aletas
        return VERMELHO
    if 12 <= y < 15.5 and abs(x - 8) < 2.2 - (y - 12) * 0.5:   # chama
        return AMARELO if abs(x - 8) < 1 else LARANJA
    return 0


def disco(x, y):
    if ((x - 8) / 3.6) ** 2 + ((y - 7) / 3.2) ** 2 < 1 and y < 8:
        return CIANO if (x - 7) ** 2 + (y - 5.5) ** 2 > 1 else BRANCO
    if ((x - 8) / 7.5) ** 2 + ((y - 9) / 2.4) ** 2 < 1:
        if 8.5 <= y < 10 and int(x) % 3 == 1:
            return AMARELO
        return CINZA_CLARO if y < 9 else CINZA
    return 0


def chave(x, y):
    d = (x - 4.5) ** 2 + (y - 8) ** 2
    if 1.8 < d < 11:                                            # argola
        return AMARELO
    if 7.5 <= x < 15 and 7 <= y < 9:                            # haste
        return AMARELO
    if (11 <= x < 12.5 or 13.5 <= x < 15) and 9 <= y < 11.5:     # dentes
        return LARANJA
    return 0


def bandeira(x, y):
    if 3 <= x < 4.5 and 2 <= y < 15.5:
        return CINZA_CLARO                                      # mastro
    if (x - 3.7) ** 2 + (y - 1.6) ** 2 < 1.6:
        return AMARELO                                          # ponta
    onda = 0.8 * math.sin((x - 4.5) / 2.0)
    if 4.5 <= x < 14.5 and 2.5 + onda <= y < 9.5 + onda:
        return BRANCO if (int(x - 4.5) // 2 + int(y - onda - 2.5) // 2) % 2 == 0 else CINZA_ESC   # quadriculada
    return 0


NOVOS = [("coracao", desenho(coracao)), ("estrela", desenho(estrela)), ("moeda", desenho(moeda)),
         ("planeta", desenho(planeta)), ("gema", desenho(gema)), ("asteroide", desenho(asteroide)),
         ("explosao", sem_contorno(explosao)), ("bomba", desenho(bomba)), ("foguete", desenho(foguete)),
         ("disco voador", desenho(disco)), ("chave", desenho(chave)), ("bandeira", desenho(bandeira))]

# ---------------------------------------------------------------- monta a ROM
rom = [int(v, 16) for v in open("sim_modelos/sprites_rom.hex").read().split()]
assert len(rom) == 8192
for k, (nome, img) in enumerate(NOVOS):
    base = (20 + k) * 4                                         # 1o tile do desenho
    for y in range(16):
        for x in range(16):
            tile = base + (y // 8) * 2 + (x // 8)
            rom[tile * 64 + (y % 8) * 8 + (x % 8)] = img[y][x]

with open("rtl/memorias/sprites_rom.mif", "w") as f:
    f.write("DEPTH = 8192;\nWIDTH = 8;\nADDRESS_RADIX = DEC;\nDATA_RADIX = HEX;\nCONTENT BEGIN\n\n")
    for i, v in enumerate(rom):
        f.write(f"{i} : {v:02X};\n")
    f.write("END;\n")
with open("sim_modelos/sprites_rom.hex", "w") as f:
    f.write("".join(f"{v:02x}\n" for v in rom))
print("desenhos 20 a 31:", ", ".join(f"{20 + k} {n}" for k, (n, _) in enumerate(NOVOS)))

# ---------------------------------------------------------------- catalogo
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
                d.rectangle([cx + 4 + x * ESC, cy + 14 + y * ESC, cx + 3 + (x + 1) * ESC, cy + 13 + (y + 1) * ESC], fill=c)
    d.text((cx + 4, cy + 1), f"desenho {n}", fill=(255, 255, 255))
cat.save("ferramentas/sprites/catalogo_sprites.png")
print("catalogo: ferramentas/sprites/catalogo_sprites.png")

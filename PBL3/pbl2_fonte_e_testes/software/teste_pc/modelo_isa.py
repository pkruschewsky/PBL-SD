#!/usr/bin/env python3
# ============================================================================
# modelo_isa.py - modelo de REFERENCIA da ISA (simulador em nivel de instrucao)
#
# Executa uma sequencia de palavras de 32 bits como o coprocessador faria e
# guarda o "estado visivel" (tilemap, scroll, poligonos, sprites) a cada WAITV,
# ou seja, o que vai aparecer no monitor em cada quadro.
#
# Uso:
#   python3 modelo_isa.py palavras.log                  -> resumo do programa
#   python3 modelo_isa.py ref.log teste.log             -> compara quadro a quadro
#
# O log tem uma palavra hex por linha (e "RESET" quando o ARM reinicia),
# no formato gravado pelo hardware_falso.
# ============================================================================
import sys

NOMES = {0: "NOP", 1: "LI", 2: "ADD", 3: "SUB", 4: "ADDI", 5: "AND", 6: "OR", 7: "WAITV",
         8: "SET_TILE", 9: "SET_SCROLL", 16: "POLY_VTX", 17: "POLY_CFG", 18: "POLY_MOVE",
         24: "SPR_POS", 25: "SPR_ATTR", 26: "SPR_MOVE"}


class Coprocessador:
    def __init__(self):
        self.reinicia()

    def reinicia(self):
        self.r = [0] * 32
        self.tiles = {}                                   # (lin, col) -> tile alterado
        self.scroll = (0, 0)
        self.poly = [{"vx": [0, 0, 0], "vy": [0, 0, 0], "tipo": 0, "cor": 0} for _ in range(4)]
        self.spr = [{"x": 0, "y": 0, "attr": 0} for _ in range(32)]
        self.invalidas = 0

    def estado(self):
        return (tuple(sorted(self.tiles.items())), self.scroll,
                tuple((tuple(p["vx"]), tuple(p["vy"]), p["tipo"], p["cor"]) for p in self.poly),
                tuple((s["x"], s["y"], s["attr"]) for s in self.spr))

    def executa(self, w):
        """Executa uma palavra. Devolve True se for WAITV."""
        op, a, b, c = w >> 27, (w >> 22) & 31, (w >> 17) & 31, (w >> 12) & 31
        R = self.r
        def grava(rd, v):
            if rd:
                R[rd] = v & 0xFFFF
        if op == 0:
            pass
        elif op == 1:
            grava(a, w & 0xFFFF)
        elif op == 2:
            grava(a, R[b] + R[c])
        elif op == 3:
            grava(a, R[b] - R[c])
        elif op == 4:
            grava(a, R[b] + (w & 0x1FFFF))
        elif op == 5:
            grava(a, R[b] & R[c])
        elif op == 6:
            grava(a, R[b] | R[c])
        elif op == 7:
            return True
        elif op == 8:
            self.tiles[(a, (w >> 16) & 63)] = w & 0xFF
        elif op == 9:
            self.scroll = (R[b] & 0x1FF, R[c] & 0xFF)
        elif op == 16:
            p, v = self.poly[a & 3], w & 3
            p["vx"][v], p["vy"][v] = R[b] & 0x1FF, R[c] & 0xFF     # vx 9 bits, vy 8 bits
        elif op == 17:
            p = self.poly[a & 3]
            p["tipo"], p["cor"] = (w >> 8) & 3, w & 0xFF
        elif op == 18:
            p = self.poly[a & 3]
            p["vx"] = [(x + R[b]) & 0x1FF for x in p["vx"]]
            p["vy"] = [(y + R[c]) & 0xFF for y in p["vy"]]
        elif op == 24:
            self.spr[a]["x"], self.spr[a]["y"] = R[b] & 0x1FF, R[c] & 0xFF
        elif op == 25:
            self.spr[a]["attr"] = w & 0xFFF
        elif op == 26:
            s = self.spr[a]
            s["x"], s["y"] = (s["x"] + R[b]) & 0x1FF, (s["y"] + R[c]) & 0xFF
        else:
            self.invalidas += 1
        return False


def roda(arquivo):
    """Devolve (lista de estados a cada WAITV, total de palavras, invalidas, contagem por opcode)."""
    cp = Coprocessador()
    quadros, total, cont = [], 0, {}
    for linha in open(arquivo):
        linha = linha.strip()
        if not linha:
            continue
        if linha == "RESET":
            cp.reinicia()
            continue
        w = int(linha, 16)
        total += 1
        nome = NOMES.get(w >> 27, "INVALIDA")
        cont[nome] = cont.get(nome, 0) + 1
        if cp.executa(w):
            quadros.append(cp.estado())
    quadros.append(cp.estado())        # estado final
    return quadros, total, cp.invalidas, cont


def main():
    if len(sys.argv) == 2:
        q, total, inv, cont = roda(sys.argv[1])
        print(f"{total} palavras, {len(q) - 1} quadros (WAITV), {inv} invalidas")
        print("  " + ", ".join(f"{k}: {v}" for k, v in sorted(cont.items(), key=lambda x: -x[1])))
        return 0
    qa, ta, ia, _ = roda(sys.argv[1])
    qb, tb, ib, _ = roda(sys.argv[2])
    print(f"referencia: {ta} palavras, {len(qa) - 1} quadros | teste: {tb} palavras, {len(qb) - 1} quadros")
    if ia or ib:
        print(f"FALHOU: instrucoes invalidas (ref {ia}, teste {ib})")
        return 1
    if len(qa) != len(qb):
        print("FALHOU: numero de quadros diferente")
        return 1
    for i, (ea, eb) in enumerate(zip(qa, qb)):
        if ea != eb:
            nomes = ["tilemap", "scroll", "poligonos", "sprites"]
            dif = [n for n, x, y in zip(nomes, ea, eb) if x != y]
            print(f"FALHOU: quadro {i} diferente em: {', '.join(dif)}")
            return 1
    print(f"IGUAIS: os {len(qa) - 1} quadros tem exatamente o mesmo estado visivel")
    return 0


if __name__ == "__main__":
    sys.exit(main())

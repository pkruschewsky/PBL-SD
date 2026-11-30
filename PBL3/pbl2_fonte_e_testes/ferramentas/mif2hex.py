#!/usr/bin/env python3
"""Converte um arquivo .mif (Quartus) em .hex para $readmemh (simulacao).
Uso: python3 mif2hex.py entrada.mif saida.hex"""
import re, sys
def le_mif(caminho):
    txt = open(caminho, encoding='latin-1').read()
    txt = re.sub(r'--.*', '', txt)
    prof = int(re.search(r'DEPTH\s*=\s*(\d+)', txt).group(1))
    rad_a = re.search(r'ADDRESS_RADIX\s*=\s*(\w+)', txt).group(1).upper()
    rad_d = re.search(r'DATA_RADIX\s*=\s*(\w+)', txt).group(1).upper()
    base = {'HEX': 16, 'DEC': 10, 'UNS': 10, 'BIN': 2}
    corpo = txt.split('BEGIN', 1)[1].rsplit('END', 1)[0]
    mem = [0] * prof
    for item in corpo.split(';'):
        if ':' not in item: continue
        end, val = [x.strip() for x in item.split(':', 1)]
        v = int(val, base[rad_d])
        m = re.match(r'\[(\w+)\.\.(\w+)\]', end)
        if m:
            for a in range(int(m.group(1), base[rad_a]), int(m.group(2), base[rad_a]) + 1): mem[a] = v
        else:
            mem[int(end, base[rad_a])] = v
    return mem
if __name__ == '__main__':
    mem = le_mif(sys.argv[1])
    open(sys.argv[2], 'w').write('\n'.join('%02x' % v for v in mem) + '\n')
    print(f'{sys.argv[1]} -> {sys.argv[2]} ({len(mem)} posicoes)')

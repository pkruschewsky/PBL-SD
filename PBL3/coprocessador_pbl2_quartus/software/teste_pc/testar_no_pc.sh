#!/bin/bash
# ============================================================================
# testar_no_pc.sh - testa o demo_arm.s NO PC (sem a placa)
#
# 1. monta o demo.asm (montador.py) -> programa_isa.s
# 2. monta o demo_arm.s em modo TESTE_PC (usa o arquivo pio_falso.bin no lugar do /dev/mem)
# 3. roda o programa ARM no emulador qemu-arm, com o hardware_falso respondendo o handshake
# 4. faz o mesmo com o demo.c (programa em C, mesma animacao) como REFERENCIA
# 5. roda o menu.c com uma sessao roteirizada (entrada_menu.txt)
# 6. o modelo_isa.py executa as duas sequencias de palavras e compara, quadro a quadro,
#    o que apareceria no monitor
#
# Precisa (Ubuntu/Debian):  sudo apt install gcc-arm-linux-gnueabihf qemu-user python3 gcc
# Uso:  ./testar_no_pc.sh [quadros]      (padrao 1000: cobre bordas, scroll dando a volta, etc.)
# ============================================================================
set -e
cd "$(dirname "$0")"
QUADROS=${1:-1000}
SW=..
OUT=saida
mkdir -p $OUT

echo "== 1. montando demo.asm"
python3 $SW/isa/montador.py $SW/isa/demo.asm -s $OUT/programa_isa.s -l $OUT/demo.lst

echo "== 2. montando demo_arm.s + driver (modo TESTE_PC)"
arm-linux-gnueabihf-as --defsym TESTE_PC=1 -o $OUT/demo_arm.o $SW/arm/demo_arm.s
arm-linux-gnueabihf-as -o $OUT/programa_isa.o $OUT/programa_isa.s
arm-linux-gnueabihf-as --defsym TESTE_PC=1 -o $OUT/driver_copro.o $SW/driver/driver_copro.s
arm-linux-gnueabihf-ld -o $OUT/demo_arm_teste $OUT/demo_arm.o $OUT/programa_isa.o $OUT/driver_copro.o

echo "== 3. compilando hardware_falso, demo.c (referencia) e menu.c com o driver"
gcc -O2 -o $OUT/hardware_falso hardware_falso.c
arm-linux-gnueabihf-gcc -O2 -I$SW/driver -Wa,--defsym,TESTE_PC=1 -o $OUT/demo_ref $SW/demo.c $SW/driver/driver_copro.s
arm-linux-gnueabihf-gcc -O2 -I$SW/driver -Wa,--defsym,TESTE_PC=1 -o $OUT/menu_teste $SW/menu/menu.c $SW/driver/driver_copro.s
QEMU="qemu-arm -L /usr/arm-linux-gnueabihf"

roda() {   # roda <nome> <comando...>
    local nome=$1; shift
    ./$OUT/hardware_falso $OUT/pio_falso.bin $OUT/$nome.log &
    local hw=$!
    sleep 0.3
    ( cd $OUT && timeout 300 "$@" ) > $OUT/$nome.txt || echo "   (o programa terminou com erro)"
    kill $hw; wait $hw 2>/dev/null || true
    echo "   --- saida do programa ($nome) ---"; sed 's/^/   /' $OUT/$nome.txt
}

echo "== 4. rodando o programa ARM no qemu-arm ($QUADROS quadros)"
roda arm qemu-arm ./demo_arm_teste $QUADROS
echo "== 5. rodando a referencia em C ($QUADROS quadros)"
roda ref $QEMU ./demo_ref $QUADROS

echo "== 6. menu.c com uma sessao roteirizada (entrada_menu.txt: passa por todos os submenus)"
cp entrada_menu.txt $OUT/
roda_menu() { ( cd $OUT && timeout 300 $QEMU ./menu_teste < entrada_menu.txt ); }
./$OUT/hardware_falso $OUT/pio_falso.bin $OUT/menu.log & HW=$!
sleep 0.3
if roda_menu > $OUT/menu.txt 2>&1; then echo "   menu terminou normalmente ($(wc -l < $OUT/menu.txt) linhas de saida em $OUT/menu.txt)"
else echo "   FALHOU: o menu terminou com erro"; fi
kill $HW; wait $HW 2>/dev/null || true
python3 modelo_isa.py $OUT/menu.log
grep -q "ERRO" $OUT/menu.txt && echo "   FALHOU: o menu mostrou ERRO" || echo "   menu: nenhuma mensagem de ERRO"

echo "== 7. comparando a demo em Assembly com a demo em C"
python3 modelo_isa.py $OUT/arm.log
python3 modelo_isa.py $OUT/ref.log $OUT/arm.log

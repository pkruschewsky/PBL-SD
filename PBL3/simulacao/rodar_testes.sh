#!/bin/bash
# rodar_testes.sh - roda todos os testbenches do coprocessador (Icarus Verilog)
# como usar: ./rodar_testes.sh (dentro da pasta simulacao)
# os testbenches usam o RTL de ../quartus/rtl, o mesmo que vai pra FPGA
# cada testbench escreve "RESULTADO: TODOS OS TESTES PASSARAM" quando da tudo certo
cd "$(dirname "$0")"
RTL=../quartus/rtl
mkdir -p sim
cp sim_modelos/*.hex sim/      # conteudo das memorias pra simulacao

declare -A ARQ
ARQ[tb_fifo_instr]="$RTL/fifo_instr.v"
ARQ[tb_unidade_busca]="$RTL/unidade_busca.v $RTL/fifo_instr.v"
ARQ[tb_banco_registradores]="$RTL/banco_registradores.v"
ARQ[tb_ula]="$RTL/ula.v"
ARQ[tb_unidade_quadro]="$RTL/unidade_quadro.v $RTL/vga_driver.v"
ARQ[tb_restaura_tilemap]="$RTL/restaura_tilemap.v sim_modelos/modelos_memorias.v"

ORDEM="tb_fifo_instr tb_unidade_busca tb_banco_registradores tb_ula tb_unidade_quadro tb_restaura_tilemap"

falhas=0
printf "%-28s %s\n" "TESTBENCH" "RESULTADO"
printf "%-28s %s\n" "---------" "---------"
for tb in $ORDEM; do
    log="sim/$tb.log"
    if ! iverilog -o "sim/$tb.vvp" "tb/$tb.v" ${ARQ[$tb]} > "$log" 2>&1; then
        printf "%-28s %s\n" "$tb" "ERRO DE COMPILACAO (ver $log)"; falhas=$((falhas+1)); continue
    fi
    (cd sim && vvp "$tb.vvp" >> "$tb.log" 2>&1)
    if grep -q "TODOS OS TESTES PASSARAM" "$log"; then
        n=$(grep -c "PASSOU" "$log")
        printf "%-28s %s\n" "$tb" "PASSOU ($n testes)"
    else
        printf "%-28s %s\n" "$tb" "FALHOU (ver $log)"; falhas=$((falhas+1))
    fi
done
echo
if [ $falhas -eq 0 ]; then echo "Todos os testbenches passaram."; else echo "$falhas testbench(es) com problema."; fi
exit $falhas

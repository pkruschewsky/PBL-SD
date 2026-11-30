#!/bin/bash
# ============================================================================
# rodar_testes.sh - roda todos os testbenches do coprocessador (Icarus Verilog)
# Uso:  ./rodar_testes.sh          (na pasta pbl2)
# O tb_coprocessador_top leva ~2 min e salva as imagens dos quadros em sim/quadro_N.ppm
# O tb_programa_arm roda as palavras enviadas pelo demo_arm.s e salva sim/arm_quadro_N.ppm
# Cada testbench imprime "RESULTADO: TODOS OS TESTES PASSARAM" quando tudo ok.
# ============================================================================
cd "$(dirname "$0")"
mkdir -p sim
cp sim_modelos/*.hex sim/      # conteudo das ROMs/RAM para a simulacao

declare -A ARQ
ARQ[tb_fifo_instr]="rtl/fifo_instr.v"
ARQ[tb_unidade_busca]="rtl/unidade_busca.v rtl/fifo_instr.v"
ARQ[tb_banco_registradores]="rtl/banco_registradores.v"
ARQ[tb_ula]="rtl/ula.v"
ARQ[tb_unidade_quadro]="rtl/unidade_quadro.v rtl/vga_driver.v"
ARQ[tb_restaura_tilemap]="rtl/restaura_tilemap.v sim_modelos/modelos_memorias.v"
ARQ[tb_nucleo_coprocessador]="rtl/nucleo_coprocessador.v rtl/unidade_controle.v rtl/caminho_dados.v rtl/banco_registradores.v rtl/ula.v rtl/unidade_busca.v rtl/fifo_instr.v"
ARQ[tb_coprocessador_top]="rtl/coprocessador_top.v rtl/restaura_tilemap.v rtl/nucleo_coprocessador.v rtl/unidade_controle.v rtl/caminho_dados.v rtl/banco_registradores.v rtl/ula.v rtl/unidade_busca.v rtl/fifo_instr.v rtl/unidade_quadro.v rtl/vga_driver.v rtl/motor_sprites.v rtl/compositor.v rtl/fase1/motor_background.v rtl/fase1/motor_tilemap.v rtl/fase1/motor_tile.v rtl/fase1/rom_sprites_inst.v rtl/fase1/rasterizador_poligonos.v sim_modelos/modelos_memorias.v"
ARQ[tb_programa_arm]="rtl/coprocessador_top.v rtl/restaura_tilemap.v rtl/nucleo_coprocessador.v rtl/unidade_controle.v rtl/caminho_dados.v rtl/banco_registradores.v rtl/ula.v rtl/unidade_busca.v rtl/fifo_instr.v rtl/unidade_quadro.v rtl/vga_driver.v rtl/motor_sprites.v rtl/compositor.v rtl/fase1/motor_background.v rtl/fase1/motor_tilemap.v rtl/fase1/motor_tile.v rtl/fase1/rom_sprites_inst.v rtl/fase1/rasterizador_poligonos.v sim_modelos/modelos_memorias.v"

ORDEM="tb_fifo_instr tb_unidade_busca tb_banco_registradores tb_ula tb_unidade_quadro tb_restaura_tilemap tb_nucleo_coprocessador tb_coprocessador_top tb_programa_arm"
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

// Testbench rapido do teste de bancada (encurta o debounce dos botoes)
`timescale 1ns/1ps
module tb_placa;
  reg CLOCK_50=0; always #10 CLOCK_50=~CLOCK_50;
  reg [3:0] KEY=4'hF; reg [9:0] SW=10'b1000000000;
  wire [31:0] st; wire [9:0] LEDR; wire [6:0] H0,H1,H2,H3,H4,H5;
  teste_busca_placa dut(.CLOCK_50(CLOCK_50),.KEY(KEY),.SW(SW),.pio_instr(32'd0),.pio_ctrl(2'b00),.pio_status(st),
     .LEDR(LEDR),.HEX0(H0),.HEX1(H1),.HEX2(H2),.HEX3(H3),.HEX4(H4),.HEX5(H5));
  defparam dut.u_b1.ESTAVEL=18'd20; defparam dut.u_b3.ESTAVEL=18'd20;
  task aperta(input integer k); begin KEY[k]=0; repeat(200) @(posedge CLOCK_50); KEY[k]=1; repeat(200) @(posedge CLOCK_50); end endtask
  integer erros=0;
  initial begin
    KEY[0]=0; repeat(20) @(posedge CLOCK_50); KEY[0]=1; repeat(20) @(posedge CLOCK_50);
    if (!(LEDR[2]==1 && LEDR[9:4]==0)) begin erros=erros+1; $display("ERRO reset"); end
    aperta(3); aperta(3); aperta(3);                    // envia 3 palavras
    $display("apos 3 envios: LEDR=%b count=%0d status=%h", LEDR, LEDR[9:4], st);
    if (LEDR[9:4]!=3) begin erros=erros+1; $display("ERRO count"); end
    if (st[21:16]!=3 || st[3]!=0) begin erros=erros+1; $display("ERRO status"); end
    aperta(1);                                          // busca 1
    $display("IR=%h  HEX5..0(SW0=0) = %b %b %b %b %b %b", dut.ir, H5,H4,H3,H2,H1,H0);
    if (dut.ir!==32'h40000003) begin erros=erros+1; $display("ERRO IR 1"); end
    if (H5!==7'b0000000 && 0) ;
    // HEX mostra IR[31:8] = 400000 -> H5='4'
    if (H5!==7'b0011001 || H4!==7'b1000000) begin erros=erros+1; $display("ERRO HEX"); end
    aperta(1); if (dut.ir!==32'h48000000) begin erros=erros+1; $display("ERRO IR 2"); end
    aperta(1); if (dut.ir!==32'h084000A0) begin erros=erros+1; $display("ERRO IR 3"); end
    SW[0]=1; #100; // mostra IR[23:0] = 4000A0 -> H1='A', H0='0'
    if (H1!==7'b0001000 || H0!==7'b1000000) begin erros=erros+1; $display("ERRO HEX baixo"); end
    if (LEDR[2]!==1) begin erros=erros+1; $display("ERRO fila deveria estar vazia"); end
    aperta(1); if (dut.ir!==32'h084000A0) begin erros=erros+1; $display("ERRO busca vazia mudou IR"); end
    if (erros==0) $display("RESULTADO: TESTE DE BANCADA OK"); else $display("RESULTADO: FALHOU");
    $finish;
  end
endmodule

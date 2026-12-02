# Rumo ao Diploma - jogo do PBL3
# na placa: make e depois sudo ./diploma
# o driver em assembly e o mesmo da fase 2 (fica em ../driver)

CC      = gcc
CFLAGS  = -O2 -Wall -Wextra -pthread -I../driver
DRIVER  = ../driver/driver_copro.s
OBJS    = jogo.c logica.c fase.c entrada.c efeitos.c

diploma: $(OBJS) ../driver/copro.h $(DRIVER)
	$(CC) $(CFLAGS) -o $@ $(OBJS) $(DRIVER)

clean:
	rm -f diploma

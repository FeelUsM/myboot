%include "../mbr-next.inc"

BITS 16
ORG 0

main:
	mov ax, cs
	mov ds, ax

	mov al, 'E'
	mov ah, 0x0E
	mov bx, 0x0007
	int 0x10

	mov esi, mes_Hello_FAT32
	call print_esi
	call halt
	

mes_Hello_FAT32:          db 'Hello FAT32', 13,10,0

; ---- печать строки, заданной в ESI (портит AX/BX/ESI) ----
print_esi:
	push esi
  .print_rep:
	a32 lodsb
	test al, al
	jz .print_done
	mov ah, 0x0E
	mov bx, 0x0007
	int 0x10
	jmp .print_rep
  .print_done:
	pop esi
	ret

halt:
	hlt
	jmp halt
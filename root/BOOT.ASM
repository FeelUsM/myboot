%include "../mbr-next.inc"

BITS 16
ORG 0

main:
	mov ax, cs
	mov ds, ax
	mov es, ax          ; не помешает, если когда-нибудь пригодится ES
	;стек старый

	mov esi, mes_Hello_FAT32
	call far MBR_NEXT_SEG:MBR_NEXT_PRINT_ESI_FAR

	call halt

mes_Hello_FAT32:          db 'Hello FAT32', 13,10,0

halt:
	hlt
	jmp halt
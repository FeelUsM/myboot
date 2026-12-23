%include "../mbr-next.inc"

BITS 16
ORG 0

main:
	mov ax, cs
	mov ds, ax
	mov es, ax          ; не помешает, если когда-нибудь пригодится ES
	;стек старый

	mov al, 'E'
	mov ah, 0x0E
	mov bx, 0x0007
	int 0x10

	mov esi, mes_Hello_FAT32
	call print_esi

	mov esi, mes_Hello_FAT32
	call far MBR_NEXT_SEG:MBR_NEXT_PRINT_ESI_FAR

  .loop_0:
	mov al, '0'
	call print_char
	mov al, ':'
	call print_char

	mov ah,0
	int 0x16
	push ax
	call print_hex16

	mov al, 13
	call print_char
	mov al, 10
	call print_char

	pop ax
	cmp al, '0'
	je .loop_0
	cmp al, '1'
	je .loop_1
	cmp al, '2'
	je .loop_2

	jmp .loop_0

  .loop_1:
	mov al, '1'
	call print_char
	mov al, ':'
	call print_char

	mov ah,0x10
	int 0x16
	push ax
	call print_hex16

	mov al, 13
	call print_char
	mov al, 10
	call print_char

	pop ax
	cmp al, '0'
	je .loop_0
	cmp al, '1'
	je .loop_1
	cmp al, '2'
	je .loop_2

	jmp .loop_1

  .loop_2:
	mov al, '2'
	call print_char
	mov al, ':'
	call print_char

	mov ah,0x20
	int 0x16
	push ax
	call print_hex16

	mov al, 13
	call print_char
	mov al, 10
	call print_char

	pop ax
	cmp al, '0'
	je .loop_0
	cmp al, '1'
	je .loop_1
	cmp al, '2'
	je .loop_2

	jmp .loop_2

	call halt
	
mes_Hello_FAT32:          db 'Hello FAT32', 13,10,0


; ---- печать одного символа AL (портит AX/BX, флаги) ----
print_char:
	mov ah, 0x0E
	mov bx, 0x0007
	int 0x10
	ret

; hex-печать AX (4 hex digits)
print_hex16:
	mov bx, ax
	mov cx, 4
  .loop:
	rol bx, 4
	mov al, bl
	and al, 0x0F
	cmp al, 10
	jb .digit
	add al, 'A' - 10
	jmp .do_print
  .digit:
	add al, '0'
  .do_print:
	push bx
	mov ah, 0x0E
	mov bx, 0x0007
	int 0x10
	pop bx
	dec cx
	jnz .loop
	ret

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
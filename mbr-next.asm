; mbr-next.asm
%include "mbr-next.inc"
%define TOTAL_SIZE   (MBR_NEXT_NUM_SECTORS * 512)

BITS 16
ORG 0x7E00
MBR_NEXT_BASE      equ 0x7E00


; нотация:
; сохраняемые регистры: sp,bp
; si,di - вообще сохраняются, но в строковых функциях сдвигаются (это и аргументы и результат)
; портящиеся регистры: ax,bx,cx,dx,flags
; аргументы передаём: ax,bx,cx,dx,si,di,es
; результат получаем: ax,bx,cx,dx,si,di,flags(CF)

%define MBR_pos   (main - 512)
BPB_pos        equ (MBR_NEXT_BASE + TOTAL_SIZE)
FAT_sector_pos equ (MBR_NEXT_BASE + TOTAL_SIZE + 512)
boot_bin_pos   equ (MBR_NEXT_BASE + TOTAL_SIZE + 1024)

main:
	jmp strict near main1
	jmp strict near mbr_next_load_file_far
	jmp strict near mbr_next_find_file_in_folder_far
	jmp strict near mbr_next_print_esi_far

mbr_next_load_file_far:
	push ds
	push cs
	pop ds
	call load_file
	pop ds
	retf

mbr_next_find_file_in_folder_far:
	push ds
	push cs
	pop ds
	call find_file_in_folder
	pop ds
	retf

mbr_next_print_esi_far:
	push ds
	push es
	pop ds
	call print_esi
	pop ds
	retf

%macro print_char 1
	mov al, %1
	mov ah, 0x0E
	mov bx, 0x0007
	int 0x10
%endmacro

%macro print_char_safe 1
	pushad
	mov al, %1
	mov ah, 0x0E
	mov bx, 0x0007
	int 0x10
	popad
%endmacro

halt:
	hlt
	jmp halt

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

; hex-печать AX (4 hex digits)
print_hex4:
	and al, 0xF
	add al, '0'
	cmp al, '9'
	jbe .digit
	add al, 'A'-'9'-1
  .digit:
	mov ah, 0x0E
	mov bx, 0x0007
	int 0x10
	ret

print_hex8:
	push ax
	shr al,4
	call print_hex4
	pop ax
	call print_hex4
	ret

print_hex16:
	push ax
	shr ax,8
	call print_hex8
	pop ax
	call print_hex8
	ret

print_hex32:
	push ax
	shr eax,16
	call print_hex16

	mov al, '_'
	mov ah, 0x0E
	mov bx, 0x0007
	int 0x10

	pop ax
	call print_hex16
	ret

%macro call_print_hex4_safe 0
	pushad
	call print_hex4
	popad
%endmacro

%macro call_print_hex8_safe 0
	pushad
	call print_hex8
	popad
%endmacro

%macro call_print_hex16_safe 0
	pushad
	call print_hex16
	popad
%endmacro

%macro call_print_hex32_safe 0
	pushad
	call print_hex32
	popad
%endmacro

print_hex4_str:
	and al, 0xF
	add al, '0'
	cmp al, '9'
	jbe .digit
	add al, 'A'-'9'-1
  .digit:
	mov [edi], al
	inc edi
	ret

print_hex8_str:
	push ax
	shr al,4
	call print_hex4_str
	pop ax
	call print_hex4_str
	ret

print_hex16_str:
	push ax
	shr ax,8
	call print_hex8_str
	pop ax
	call print_hex8_str
	ret

print_hex32_str:
	push ax
	shr eax,16
	call print_hex16_str

	mov [edi], '_'
	inc edi

	pop ax
	call print_hex16_str
	ret

%macro TF_SET 0
	push ax
	pushf
	pop ax
	or ax, 0x0100
	push ax
	popf
	pop ax
%endmacro

%macro TF_CLEAR 0
	push ax
	pushf
	pop ax
	and ax, ~0x0100
	push ax
	popf
	pop ax
%endmacro

print_bytes: ; сдвигает esi
  .print_bytes1:
	mov al, es:[esi]
	call print_hex8
	print_char ' '
	inc esi
	cmp esi, edi
	jb .print_bytes1
	ret

print_words: ; сдвигает esi
	mov ax, es:[esi]
	call print_hex16
	print_char ' '
	inc esi
	inc esi
	cmp esi, edi
	jb print_words
	ret

disasm_str: db 64 dup (0)

%macro print_str_3_letters 3
	mov [edi],%1
	inc edi
	mov [edi],%2
	inc edi
	mov [edi],%3
	inc edi
%endmacro

%macro print_str_4_letters 4
	mov [edi],%1
	inc edi
	mov [edi],%2
	inc edi
	mov [edi],%3
	inc edi
	mov [edi],%4
	inc edi
%endmacro

; ---- дизассемблиируем 1 команду по адресу es:esi ---
; ответ в буфер (не менее 64 байт) ds:edi с завершающим 0, edi сдвигает на этот 0
; сдвигает esi на следующую команду или оставляет на месте, CF=1 если не удалось распознать команду
; ebx - флаги префикссов. 0 - нет префиксов, 16 бит операнды, 16 бит адрес
; 0 - размер операнда
; 1 - размер адреса
; 2,3,4 - сегмент: 0 - default, 1 - es, 2 - cs, 3 - ss, 4 - ds, 5 - fs, 6 - gs
; 5,6 - строковый повтор: 0 - нет, 1 - repne, 2 - repe
disasm:
	mov al, es:[esi]
	inc esi
	mov ebp, ebx

	cmp al, 0x40
	jae .ae40
	cmp al, 06
	jne .b40_next6
	print_str_4_letters 'p', 'u', 's', 'h'
	print_str_3_letters ' ', 'e', 's'
	mov [edi], 0
	clc
	ret
  .b40_next6:
	cmp al, 07
	jne .b40_next7
	print_str_3_letters 'p', 'o', 'p'
	print_str_3_letters ' ', 'e', 's'
	mov [edi], 0
	clc
	ret
  .b40_next7:
	cmp al, 0xE
	jne .b40_nextE
	print_str_4_letters 'p', 'u', 's', 'h'
	print_str_3_letters ' ', 'c', 's'
	mov [edi], 0
	clc
	ret
  .b40_nextE:
	cmp al, 0xF
	jne .b40_nextF
	jmp disasm_unknown
  .b40_nextF:
	cmp al, 0x16
	jne .b40_next16
	print_str_4_letters 'p', 'u', 's', 'h'
	print_str_3_letters ' ', 's', 's'
	mov [edi], 0
	clc
	ret
  .b40_next16:
	cmp al, 0x17
	jne .b40_next17
	print_str_3_letters 'p', 'o', 'p'
	print_str_3_letters ' ', 's', 's'
	mov [edi], 0
	clc
	ret
  .b40_next17:
	cmp al, 0x1E
	jne .b40_next1e
	print_str_4_letters 'p', 'u', 's', 'h'
	print_str_3_letters ' ', 'd', 's'
	mov [edi], 0
	clc
	ret
  .b40_next1e:
	cmp al, 0x1F
	jne .b40_next1F
	print_str_3_letters 'p', 'o', 'p'
	print_str_3_letters ' ', 'd', 's'
	mov [edi], 0
	clc
	ret
  .b40_next1F:
	cmp al, 0x26
	jne .b40_next26 ; es:
	mov ecx, 1*4
	or ebx, ecx
	jmp disasm
  .b40_next26:
	cmp al, 0x36 ; ss:
	jne .b40_next36
	mov ecx, 3*4
	or ebx, ecx
	jmp disasm
  .b40_next36:
	cmp al, 0x2E ; cs:
	jne .b40_next2E
	mov ecx, 2*4
	or ebx, ecx
	jmp disasm
  .b40_next2E:
	cmp al, 0x3E ; ds:
	jne .b40_next3E
	mov ecx, 4*4
	or ebx, ecx
	jmp disasm
  .b40_next3E:
	cmp al, 0x27
	jne .b40_next27
	print_str_3_letters 'd', 'a', 'a'
	mov [edi], 0
	clc
	ret
  .b40_next27:
	cmp al, 0x37
	jne .b40_next37
	print_str_3_letters 'a', 'a', 'a'
	mov [edi], 0
	clc
	ret
  .b40_next37:
	cmp al, 0x2F
	jne .b40_next2F
	print_str_3_letters 'd', 'a', 's'
	mov [edi], 0
	clc
	ret
  .b40_next2F:
	cmp al, 0x3F
	jne .b40_next3F
	print_str_3_letters 'a', 'a', 's'
	mov [edi], 0
	clc
	ret
  .b40_next3F:
	jmp disasm_arithm_first_40
  .ae40:
	cmp al, 0x64 ; fs:
	jne .next64
	mov ecx, 5*4
	or ebx, ecx
	jmp disasm
  .next64:
	cmp al, 0x65 ; gs:
	jne .next65
	mov ecx, 6*4
	or ebx, ecx
	jmp disasm
  .next65:
	cmp al, 0x66 ; op size:
	jne .next66
	mov ecx, 1
	xor ebx, ecx
	jmp disasm
  .next66:
	cmp al, 0x67 ; addr size
	jne .next67
	mov ecx, 2
	xor ebx, ecx
	jmp disasm
  .next67:
disasm_unknown:
	test ebp,1
	jz .no_op_size
	print_str_4_letters 'o', '3', '2', ':'
  .no_op_size:
	test ebp,2
	jz .no_addr_size
	print_str_4_letters 'a', '3', '2', ':'
  .no_addr_size:
	call print_seg

	print_str_3_letters '?', '?', '?'
	mov [edi],0
	stc
	ret

disasm_arithm_first_40:
	shr al,3
	call print_arithm_name_str
	mov al, es:[esi-1]
	and al, 7

	cmp al, 0
	jne .not0
	jmp disasm_rm8_r8
  .not0:
	cmp al, 1
	jne .not1
	jmp disasm_rm1632_r1632
  .not1:
	cmp al, 2
	jne .not2
	jmp disasm_r8_rm8
  .not2:
	cmp al, 3
	jne .not3
	jmp disasm_r1632_rm1632
  .not3:
	cmp al, 4
	jne .not4
	jmp disasm_al_imm8
  .not4:
	cmp al, 5
	jne .not5
	jmp disasm_eAX_imm1632
  .not5:
	jmp disasm_unknown

print_arithm_name_str:
	cmp al, 0
	jne .next1
	print_str_4_letters 'a', 'd', 'd', ' '
	ret
  .next1:
	cmp al, 1
	jne .next2
	print_str_3_letters 'o', 'r', ' '
	ret
  .next2:
	cmp al, 2
	jne .next3
	print_str_4_letters 'a', 'd', 'c', ' '
	ret
  .next3:
	cmp al, 3
	jne .next4
	print_str_4_letters 's', 'b', 'b', ' '
	ret
  .next4:
	cmp al, 4
	jne .next5
	print_str_4_letters 'a', 'n', 'd', ' '
	ret
  .next5:
	cmp al, 5
	jne .next6
	print_str_4_letters 's', 'u', 'b', ' '
	ret
  .next6:
	cmp al, 6
	jne .next7
	print_str_4_letters 'x', 'o', 'r', ' '
	ret
  .next7:
	cmp al, 7
	jne .default
	print_str_4_letters 'c', 'm', 'p', ' '
	ret
  .default:
	print_str_4_letters '?', 'a', 'r', ' '
	ret

disasm_rm8_r8:
	mov al, es:[esi]
	inc esi
	push ax

	call print_rm8
	mov [edi], ','
	inc edi
	mov [edi], ' '
	inc edi

	pop ax
	shr al, 3
	and al, 7
	call print_r8

	mov [edi], 0
	stc
	ret
disasm_rm1632_r1632:
	mov [edi], 0
	stc
	ret
disasm_r8_rm8:
	mov [edi], 0
	stc
	ret
disasm_r1632_rm1632:
	mov [edi], 0
	stc
	ret
disasm_al_imm8:
	print_str_3_letters 'a', 'l', ','
	print_str_3_letters ' ', '0', 'x'
	mov al, es:[esi]
	inc esi
	call print_hex8_str
	mov [edi], 0
	clc
	ret
disasm_eAX_imm1632:
	test ebp,1
	jz .no_op_size
	mov byte[edi], 'e'
	inc edi
  .no_op_size:
	print_str_3_letters 'a', 'x', ','
	print_str_3_letters ' ', '0', 'x'

	test ebp,1
	jz .no_op_size2
	mov ax, es:[esi]
	inc esi
	inc esi
	call print_hex16_str
	jmp .end
  .no_op_size2:
	mov eax, es:[esi]
	add esi, 4
	call print_hex32_str
  .end:
	mov [edi], 0
	stc
	ret

print_rm8:
	mov cl, al
	shr cl, 6 ; mod
	and al, 7 ; r/m

	cmp cl, 3
	jne .addr
	call print_r8
	ret
  .addr:
	push ax
	push cx
	print_str_4_letters 'b', 'y', 't', 'e'
	mov [edi], ' '
	inc edi
	pop cx
	pop ax
	call print_addr
	ret

print_addr: ; принимает al, cl
	push ax
	push cx
	call print_seg
	mov [edi], '['
	inc edi
	pop cx
	pop ax

	test ebp, 2
	jnz .addr32

	cmp cl, 0
	jne .no_disp_exception16
	cmp al,6
	jne .no_disp_exception16
	mov [edi], '0'
	inc edi
	mov [edi], 'x'
	inc edi
	mov ax, es:[esi]
	inc esi
	inc esi
	call print_hex16_str
	jmp .end
  .no_disp_exception16:
	push cx

	cmp ax, 0
	jne .not0_16
	print_str_4_letters 'b', 'x', '+', 's'
	mov [edi], 'i'
	inc edi
	jmp .disp
   .not0_16:
	cmp ax, 1
	jne .not1_16
	print_str_4_letters 'b', 'x', '+', 'd'
	mov [edi], 'i'
	inc edi
	jmp .disp
   .not1_16:
	cmp ax, 2
	jne .not2_16
	print_str_4_letters 'b', 'p', '+', 's'
	mov [edi], 'i'
	inc edi
	jmp .disp
   .not2_16:
	cmp ax, 3
	jne .not3_16
	print_str_4_letters 'b', 'p', '+', 'd'
	mov [edi], 'i'
	inc edi
	jmp .disp
   .not3_16:
	cmp ax, 4
	jne .not4_16
	mov [edi], 's'
	inc edi
	mov [edi], 'i'
	inc edi
	jmp .disp
   .not4_16:
	cmp ax, 5
	jne .not5_16
	mov [edi], 'd'
	inc edi
	mov [edi], 'i'
	inc edi
	jmp .disp
   .not5_16:
	cmp ax, 6
	jne .not6_16
	mov [edi], 'b'
	inc edi
	mov [edi], 'p'
	inc edi
	jmp .disp
   .not6_16:
	cmp ax, 7
	jne .not7_16
	mov [edi], 'b'
	inc edi
	mov [edi], 'x'
	inc edi
	jmp .disp
   .not7_16:
	mov [edi], '?'
	inc edi
	mov [edi], '?'
	inc edi
	jmp .disp

  .addr32:
	cmp cl, 0
	jne .no_disp_exception32
	cmp al,5
	jne .no_disp_exception32
	mov [edi], '0'
	inc edi
	mov [edi], 'x'
	inc edi
	mov eax, es:[esi]
	add esi, 4
	call print_hex32_str
	jmp .end
  .no_disp_exception32:
	push cx
	cmp al, 4
	je .sib
	call print_r32
	jmp .disp
  .sib:
	mov bl, es:[esi]
	inc esi
	push bx
	mov al, bl
	and al, 7
	call print_r32

	pop cx
	mov al, cl
	shr al,3
	and al,7
	cmp al, 4
	je .disp
	push cx
	call print_r32
	pop cx
	shr cl, 6
	cmp cl,0
	je .disp
	mov [edi], '*'
	inc edi
	mov al, 1
	shl al, cl
	call print_hex4_str
	; jmp .disp

  .disp:
	pop cx
	cmp cl,0
	je .end
	cmp cl,1
	jne .disp2
	; знаковый вывод числа
	mov al, es:[esi]
	inc esi
	cmp al, 0
	jge .positive
	push ax
	print_str_3_letters '-', '0', 'x'
	pop ax
	neg al
	call print_hex8_str
	jmp .end
   .positive:
	push ax
	print_str_3_letters '+', '0', 'x'
	pop ax
	call print_hex8_str
	jmp .end
   .disp2:
	print_str_3_letters '+', '0', 'x'
	test ebx, 2
	jnz .disp32
	mov ax, es:[esi]
	inc esi
	inc esi
	call print_hex16_str
	jmp .end
   .disp32:
	mov eax, es:[esi]
	add esi, 4
	call print_hex32_str
  .end:
	mov [edi], ']'
	inc edi
	ret


print_r8:
	cmp al, 0
	jne .no0
	mov [edi], 'a'
	inc edi
	mov [edi], 'l'
	inc edi
	ret
  .no0:
	cmp al, 1
	jne .no1
	mov [edi], 'c'
	inc edi
	mov [edi], 'l'
	inc edi
	ret
  .no1:
	cmp al, 2
	jne .no2
	mov [edi], 'd'
	inc edi
	mov [edi], 'l'
	inc edi
	ret
  .no2:
	cmp al, 3
	jne .no3
	mov [edi], 'b'
	inc edi
	mov [edi], 'l'
	inc edi
	ret
  .no3:
	cmp al, 4
	jne .no4
	mov [edi], 'a'
	inc edi
	mov [edi], 'h'
	inc edi
	ret
  .no4:
	cmp al, 5
	jne .no5
	mov [edi], 'c'
	inc edi
	mov [edi], 'h'
	inc edi
	ret
  .no5:
	cmp al, 6
	jne .no6
	mov [edi], 'd'
	inc edi
	mov [edi], 'h'
	inc edi
	ret
  .no6:
	cmp al, 7
	jne .no3
	mov [edi], 'b'
	inc edi
	mov [edi], 'h'
	inc edi
	ret
  .no7:
	mov [edi], '?'
	inc edi
	mov [edi], '?'
	inc edi
	ret

print_r32:
	ret

print_seg:
	test ebp,7*4
	jz .no_seg
	mov ecx, ebp
	and ecx, 7*4

	cmp ecx, 1*4
	jne .no_es
	print_str_3_letters 'e', 's', ':'
	jmp .no_seg
  .no_es:
	cmp ecx, 2*4
	jne .no_cs
	print_str_3_letters 'c', 's', ':'
	jmp .no_seg
  .no_cs:
	cmp ecx, 3*4
	jne .no_ss
	print_str_3_letters 's', 's', ':'
	jmp .no_seg
  .no_ss:
	cmp ecx, 4*4
	jne .no_ds
	print_str_3_letters 'd', 's', ':'
	jmp .no_seg
  .no_ds:
	cmp ecx, 5*4
	jne .no_fs
	print_str_3_letters 'f', 's', ':'
	jmp .no_seg
  .no_fs:
	cmp ecx, 6*4
	jne .no_gs
	print_str_3_letters 'g', 's', ':'
	jmp .no_seg
  .no_gs:
  .no_seg:
  	ret


trace_handler:
	pushad
	push ds
	push es    ; es ds edi esi ebp esp ebx edx ecx eax ip cs flags
	mov bp, sp ; 0  2  4   8   12  16  20  24  28  32  36 38 40
	xor ax, ax
	mov ds, ax ; родной

; --- код ---
	mov ax, [bp+38]
	mov es, ax ; cs

	mov ax, [old_ip]
	mov si, ax
	sub ax, [code_base]
	call print_hex16
	print_char ':'
	print_char ' '
	mov di, [bp+36]
	sub di, si
	jbe .default
	cmp di,16
	ja .default
	mov di, [bp+36]
	jmp .use_ip
  .default:
	mov di, si
	add di, 16
	jnc .use_ip
	mov di, -1
  .use_ip:
	movzx esi, si
	movzx edi, di
	call print_bytes
	print_char 13
	print_char 10

	mov esi, mes_hello_trace
	call print_esi

; --- регистры ---
  %macro print_register 4
	print_char %1
	print_char %2
	print_char %3
	print_char '='
	mov eax, [bp+%4]
	call print_hex32
  %endmacro
	print_register 'e', 'a', 'x', 32
	print_char ' '
	print_register 'e', 'c', 'x', 28
	print_char ' '
	print_register 'e', 'd', 'x', 24
	print_char ' '
	print_register 'e', 'b', 'x', 20
	print_char 13
	print_char 10
	print_register 'e', 's', 'p', 16
	print_char ' '
	print_register 'e', 'b', 'p', 12
	print_char ' '
	print_register 'e', 's', 'i', 8
	print_char ' '
	print_register 'e', 'd', 'i', 4
	print_char 13
	print_char 10

; --- flags
  %macro print_flag 3
	print_char %1
	print_char %2
	print_char '='
	mov ax,[bp+40]
	bt ax, %3
	setc al
	call print_hex4
	print_char ' '
  %endmacro
	print_flag 'c', 'f', 0
	print_flag 'z', 'f', 6
	print_flag 'o', 'f', 11
	print_flag 's', 'f', 7
	print_flag 'p', 'f', 2
	print_char ' '
	print_flag 'd', 'f', 10
	print_flag 'i', 'f', 9
	print_flag 't', 'f', 8
	print_char 13
	print_char 10

; --- стек ---
	print_char 'S'
	print_char 'T'
	print_char ' '
	print_char '-'

	push ss
	pop es

	mov si, bp
	add si, 42
	mov bx, si
	mov ax, 0x7C00
	sub ax,bx
	call print_hex8
	print_char ':'
	print_char ' '
	mov di, 0x7C02
	movzx esi, si
	movzx edi, di
	call print_words
	print_char 13
	print_char 10

; --- сегментные регистры ---

; --- код ---
	mov ax, [bp+38]
	mov es, ax ; cs

	mov ax, [bp+36]
	mov si, ax
	sub ax, [code_base]
	call print_hex16
	print_char ':'
	print_char ' '

	mov edi,disasm_str
	mov byte[edi],0
	test byte[disasm_enabled],0xFF
	stc
	jz .disasm_disabled
	mov ebx, 0
	call disasm
  .disasm_disabled:

	mov edi, esi
	mov esi, [bp+36]
	jnc .use_ip2

	mov di, si
	add di, 16
	jnc .use_ip2
	mov di, -1
  .use_ip2:
	movzx esi, si
	movzx edi, di
	push esi
	call print_bytes
	pop esi

	mov esi, disasm_str
	call print_esi

	print_char 13
	print_char 10

; --- final ---
	mov si, [bp+36]
	mov [old_ip], si

	sti ; разрешаем прерывания
	mov ah,0
	int 0x16 ; press any key
	cmp al,'c'
	jne .next
	mov ax, [bp+40]
	and ax, ~0x0100
	mov [bp+40],ax
  .next:

	pop es
	pop ds
	popad
	iret
mes_hello_trace: db 'hello trace', 13,10,0
old_ip: dw 0
disasm_enabled: db 0
code_base: dw 0x7E00 ; будет вычитать из ip при отображении

main1:
	cli
	xor ax, ax
	mov ds, ax
	mov es, ax
	mov ss, ax
	mov sp, 0x7C00
	sti
	mov [drive], dl

	mov word [4], trace_handler
	mov word [6], 0

	;mov di, 0
  ;.count_loop:
	;mov ax, di
	;call print_hex4
	;inc di
	;cmp di,16
	;jb .count_loop

	;print_char ' '

	;mov eax, 0x1357_ACEF
	;call print_hex32

	;print_char ' '

	mov esi, mes_Hello_next_MBR
	call print_esi

	print_char '1'

	call get_active_sector_number ; () -> eax
	mov [active_sector_number], eax

	print_char '2'

	call load_BPB ; ()

	print_char '3'

	;TF_SET

	mov dword [current_sector], 0xFFFFFFFF
	mov ebx, [BPB_pos+0x2C]     ; root directory first cluster
	mov eax, boot_bin_pos
	mov esi,0
	mov edi, -1
	call load_file ; (from=ebx, to=eax) -> end=eax

	print_char '4'

	mov esi, boot_bin_name
	mov ebx, boot_bin_pos
	call find_file_in_folder ; (ebx,esi) -> clus=eax, size=ecx/*ignore*/
	push eax
	jnc .main_1
	mov esi, mes_cant_find_file_boot_bin
	call print_esi
	jmp halt
  .main_1:

	print_char '5'

	pop ebx
	mov eax, boot_bin_pos
	mov esi,0
	mov edi, -1
	call load_file ; (from=ebx, to=eax) -> eax/*ignore*/

	print_char '6'
	print_char 13
	print_char 10

	%define BOOT_SEG (boot_bin_pos >> 4)
	%define BOOT_OFF (boot_bin_pos & 0xF)
	%if BOOT_OFF!=0
		%error "BOOT_OFF!=0"
	%endif
	jmp far BOOT_SEG:BOOT_OFF

  .mes_file_not_found: db 'file not found',13,10,0

; ---- данные ----
mes_Hello_next_MBR:          db 'Hello next MBR', 13,10,0
mes_cant_find_file_boot_bin: db 'cant find file boot.bin',13,10,0
boot_bin_name:               db 'BOOT    BIN',0

drive:                       db 0
align 4
active_sector_number:        dd 0
current_sector:              dd 0
FAT_size:                    dd 0
align 16
dap:
	db 16                    ; 0  размер DAP
	db 0                     ; 1  зарезервировано
	dw 0                     ; 2  количество секторов
	dw 0x8600                ; 4  смещение буфера
	dw 0x0000                ; 6  сегмент буфера
	dq 0                     ; 8  первый сектор

; ---- найти активный раздел, вернуть его LBA в EAX ----
get_active_sector_number:
	push si
	mov si, (MBR_pos + 0x1BE)
  .active_sector_start:
	mov al, [si]
	cmp al, 0x80
	jne .activ_sector_continue
	;mov al, [si+4]
	;cmp al, 0x0C
	;jne .activ_sector_continue
	mov eax, [si+0x08]
	pop si
	ret
  .activ_sector_continue:
	cmp si, (MBR_pos + 0x1EE)      ; последняя запись (1BE+3*16 = 1EE)
	je .not_found
	add si, 16
	jmp .active_sector_start
  .not_found:
	mov esi, .mes_active_sector_not_found
	call print_esi
	call halt
  .mes_active_sector_not_found: db 'active sector not found', 13,10,0

; ---- прочитать BPB в BPB_pos, вычислить FAT_size ----
load_BPB:
	push si
	mov word [dap+2], 1
	mov eax, [active_sector_number]
	mov [dap+8], eax
	mov dword [dap+0xC], 0
	mov word [dap+6], 0
	mov word [dap+4], BPB_pos
	mov si, dap
	mov ah, 0x42
	mov dl, [drive]
	int 0x13
	jc .load_BPB_error

	mov eax, [BPB_pos+0x24]     ; FATSz32
	mov bl, [BPB_pos+0x10]      ; NumFATs
	movzx ebx, bl
	mul ebx                     ; EAX = FATSz32 * NumFATs
	jc .FAT_table_too_big
	mov [FAT_size], eax

	pop si
	ret
  .load_BPB_error:
	mov esi, .mes_cant_load_BPB
	call print_esi
	call halt
  .FAT_table_too_big:
	mov esi, .mes_FAT_table_too_big
	call print_esi
	call halt
  .mes_cant_load_BPB: db 'cant load BPB',13,10,0
  .mes_FAT_table_too_big: db 'FAT table too big',13,10,0

; ---- получить FAT[cluster], в EAX задан кластер ----
get_FAT_value:
	mov ebx, eax                ; ebx = cluster (для последующего маскирования)
	shr eax, 7                  ; eax = cluster / 128 = номер сектора в FAT
	add eax, [active_sector_number]
	movzx edx, word [BPB_pos+0xE] ; RsvdSecCnt (word!)
	add eax, edx
	cmp eax, [current_sector]
	je .load_FAT_2
	mov [current_sector], eax

	push si
	mov word [dap+2], 1
	mov [dap+8], eax
	mov dword [dap+0xC], 0
	mov word [dap+6], 0
	mov word [dap+4], FAT_sector_pos
	mov si, dap
	mov ah, 0x42
	mov dl, [drive]
	int 0x13
	jnc .load_FAT_1
	mov esi, .mes_cant_load_FAT_sector
	call print_esi
	call halt
  .load_FAT_1:
	pop si
  .load_FAT_2:
	and ebx, 0x7F               ; номер записи в секторе (0..127)
	shl ebx, 2                  ; *4 байта на запись
	mov eax, [FAT_sector_pos + ebx]
	ret
  .mes_cant_load_FAT_sector: db 'cant load FAT sector',13,10,0

; ---- загрузить кластер EBX по адресу EAX, вернуть новую позицию в EAX ----
; номер первого сектора в кластере DL, номер  законечного DH
load_cluster:
	push eax                    ; сохраняем позицию (1)

	cmp DH,[BPB_pos+0xD]        ; DH = min(DH,[BPB_pos+0xD])
	jb .cont_0
	mov DH,[BPB_pos+0xD]
  .cont_0:

	movzx ecx, dh
	sub cl, dl
	shl ecx, 9
	add eax, ecx
	cmp eax, 0x9F000
	jb .cont_1
	mov esi, .mes_file_too_big
	call print_esi
	call halt
  .cont_1:
	sub eax, ecx
	mov [dap+4], ax             ; смещение буфера
	and word [dap+4], 0xF
	shr eax, 4
	mov [dap+6], ax             ; сегмент буфера

	;mov al, 'L'
	;call print_char

	; LBA = PART_LBA + RsvdSecCnt + FAT_size + (cluster-2) * SecPerClus + DL
	mov eax, ebx
	sub eax, 2
	movzx ecx, byte [BPB_pos+0xD]   ; SecPerClus (byte!)
	push dx
	mul ecx                          ; EDX:EAX = (cluster-2) * SecPerClus
	jc .exceed
	pop dx
	add eax, [active_sector_number]
	jc .exceed
	movzx ecx, word [BPB_pos+0xE]   ; RsvdSecCnt (word!)
	add eax, ecx
	jc .exceed
	add eax, [FAT_size]
	jc .exceed
	movzx ecx, dl
	jc .exceed
	add eax, ecx
	mov [dap+8], eax
	mov dword [dap+0xC], 0

	sub dh, dl           ; сколько секторов
	movzx cx, dh
	mov word [dap+2], cx

	push si
	mov si, dap
	mov ah, 0x42
	mov dl, [drive]
	int 0x13
	jnc .cont_3                     ; загружаем
	mov esi, .mes_cant_load_file_sector
	call print_esi
	call halt
  .cont_3:
	pop si

  ; сдвигаем eax
	movzx ecx, word [dap+2]         ; достаём размер (2)
	shl ecx, 9
	pop eax                         ; достаём позицию (1)
	add eax, ecx
	ret

  .exceed:
	mov esi, .mes_exceed_32_bit
	call print_esi
	call halt
  .mes_exceed_32_bit:          db 'cluster number exceed 32 bit',13,10,0
  .mes_file_too_big:           db 'file too big',13,10,0
  .mes_cant_load_file_sector:  db 'cant load file sector',13,10,0

; ---- загрузить файл, начинающийся с кластера EBX, по адресу EAX, вернуть EAX - позицию за концом файла в памяти ----
; ESI, EDI - начальный и законечный сектора в файле
load_file:
	xor ecx, ecx ; счётчик секторов
  .next_cluster:
	push eax ; адрес
	push ebx ; номер кластера

	cmp ebx, 0x0FFFFFF8 ; проверяем последний ли кластер
	jae .done

	;push ecx
	;print_char 13
	;print_char 10
	;mov ax,cx
	;call print_hex16
	;pop ecx

	; if(esi>ecx) {
	;   if(esi - ecx  > byte [BPB_pos+0xD]) goto .need_not_load
	;   local_start = esi-ecx
	; } else local_start = 0
	; if(ecx >= edi) goto .done
	; count = edi - max(ecx,esi)
	; if(count> 0xFF) count = 0xFF
	; dl = local_start
	; dh = cout
	mov eax, esi
	xor edx, edx ; local_start = 0
	sub eax,ecx
	jbe .inside_region
	movzx ebx, byte [BPB_pos+0xD]
	cmp eax, ebx
	ja .need_not_load
	mov edx,eax
  .inside_region:
	cmp ecx, edi
	jae .done
	mov ebx, ecx
	cmp ebx, esi
	jae .max_eq_ecx
	mov ebx, esi
  .max_eq_ecx:
	mov eax, edi
	sub eax, ebx
	cmp eax, 0xFF
	jbe .count_not_overflow
	mov eax, 0xFF
  .count_not_overflow:
	mov dh, al
	pop ebx ; номер кластера
	pop eax ; адрес

	push ecx ; счётчик
	push ebx ; номер кластера

	call load_cluster ; (from=ebx,to=eax)->eax
	pop ebx ; номер кластера
	push eax ; адрес

	jmp .need_not_load_2
  .need_not_load:
	pop ebx ; номер кластера
	pop eax ; адрес
	push ecx ; счётчик
	push eax ; адрес
  .need_not_load_2:

	mov eax, ebx
	call get_FAT_value ; (eax)->eax
	mov ebx, eax ; номер кластера

	pop eax ; адрес
	pop ecx ; счётчик
	movzx edx, byte [BPB_pos+0xD]
	add ecx, edx

	jmp .next_cluster
  .done:
	pop ebx ; номер кластера
	pop eax ; адрес
	ret

; ---- найти файл в папке ----
; ebx = адрес папки (уже загружена в память)
; esi = имя файла (11 байт, 8.3)
; возвращает: eax = первый кластер файла, cf=0 при успехе (иначе halt)
; ecx - размер файла
find_file_in_folder:
	push esi
	push edi
  .find_file_loop:
	cmp byte [ebx], 0
	je .not_found
	push esi                     ; сохраняем ESI для повтора (a32 cmpsb его сдвигает!)
	mov edi, ebx
	mov ecx, 11
	cld
	a32 repe cmpsb
	pop esi                      ; восстановили ESI
	jne .next_entry
	; файл найден
	movzx eax, word [ebx+0x14]   ; FstClusHI (zero-extended → CF=0)
	shl eax, 16
	mov ax, [ebx+0x1A]           ; FstClusLO
	pop edi
	pop esi
	mov ecx, [ebx+0x1C]           ; размер файла
	clc                          ; CF=0 = успех
	ret
  .next_entry:
	add ebx, 32
	jmp .find_file_loop
  .not_found:
	pop edi
	pop esi
	stc
	ret

; ---- проверка размеров ----
%if ($ - $$) > TOTAL_SIZE
	%error "mbr-next не помещается в MBR_NEXT_NUM_SECTORS"
%endif
times (TOTAL_SIZE - ($ - $$)) db 0


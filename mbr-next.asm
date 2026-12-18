; mbr-next.asm
%include "mbr-next.inc"
%define TOTAL_SIZE   (MBR_NEXT_NUM_SECTORS * 512)

BITS 16
ORG 0x7E00
MBR_BASE      equ 0x7C00


; нотация:
; сохраняемые регистры: sp,bp,si,di
; портящиеся регистры: ax,bx,cx,dx,flags

%define MBR_pos   (main - 512)
BPB_pos        equ (MBR_BASE + TOTAL_SIZE)
FAT_sector_pos equ (MBR_BASE + TOTAL_SIZE + 512)
boot_bin_pos   equ (MBR_BASE + TOTAL_SIZE + 1024)

main:
	jmp main1
	jmp mbr_next_load_file_far
	jmp mbr_next_find_file_in_folder_far

mbr_next_load_file_far:
	push ds
	xor ax,ax
	mov ds,ax
	call load_file
	pop ds
	retf

mbr_next_find_file_in_folder_far:
	push ds
	xor ax,ax
	mov ds,ax
	call find_file_in_folder
	pop ds
	retf

main1:
	cli
	xor ax, ax
	mov ds, ax
	mov es, ax
	mov ss, ax
	mov sp, 0x7C00
	sti
	mov [drive], dl

	mov esi, mes_Hello_next_MBR
	call print_esi

	mov al, '1'
	call print_char ; (al)

	call get_active_sector_number ; () -> eax
	mov [active_sector_number], eax

	mov al, '2'
	call print_char

	call load_BPB ; ()

	mov al, '3'
	call print_char

	mov dword [current_sector], 0xFFFFFFFF
	mov ebx, [BPB_pos+0x2C]     ; root directory first cluster
	mov eax, boot_bin_pos
	call load_file ; (from=ebx, to=eax) -> end=eax

	mov al, '4'
	call print_char

	mov esi, boot_bin_name
	mov ebx, boot_bin_pos
	call find_file_in_folder ; (ebx,esi) -> clus=eax, size=ecx/*ignore*/
	push eax
	jnc .main_1
	mov esi, mes_cant_find_file_boot_bin
	call print_esi
	jmp halt
  .main_1:

	mov al, '5'
	call print_char

	pop ebx
	mov eax, boot_bin_pos
	call load_file ; (from=ebx, to=eax) -> eax/*ignore*/

	mov al, '6'
	call print_char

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

halt:
	hlt
	jmp halt

; ---- печать одного символа AL (портит AX/BX, флаги) ----
print_char:
	mov ah, 0x0E
	mov bx, 0x0007
	int 0x10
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
; ---- EBX сохраняется (используем CX вместо BX!) ----
load_cluster:
	push eax                    ; сохраняем позицию
	cmp eax, 0x9F000
	jb .cont_1
	mov esi, .mes_file_too_big
	call print_esi
	call halt
  .cont_1:
	mov [dap+4], ax
	and word [dap+4], 0xF
	shr eax, 4
	mov [dap+6], ax

	;mov al, 'L'
	;call print_char

	; LBA = PART_LBA + RsvdSecCnt + FAT_size + (cluster-2) * SecPerClus
	mov eax, ebx
	sub eax, 2
	movzx ecx, byte [BPB_pos+0xD]   ; SecPerClus (byte!)
	mul ecx                          ; EDX:EAX = (cluster-2) * SecPerClus
	jc .exceed
	add eax, [active_sector_number]
	jc .exceed
	movzx ecx, word [BPB_pos+0xE]   ; RsvdSecCnt (word!)
	add eax, ecx
	jc .exceed
	add eax, [FAT_size]
	jc .exceed
	mov [dap+8], eax
	mov dword [dap+0xC], 0

	mov al, [BPB_pos+0xD]           ; SecPerClus
	movzx ax, al
	mov [dap+2], ax
	push ax

	push si
	mov si, dap
	mov ah, 0x42
	mov dl, [drive]
	int 0x13
	jnc .cont_3
	mov esi, .mes_cant_load_file_sector
	call print_esi
	call halt
  .cont_3:
	pop si

	pop cx                          ; ← CX, не BX! (EBX сохраняется)
	movzx ecx, cx
	shl ecx, 9
	pop eax
	add eax, ecx
	ret

  .exceed:
	mov esi, .mes_exceed_32_bit
	call print_esi
	call halt
  .mes_exceed_32_bit:          db 'exceed 32 bit',13,10,0
  .mes_file_too_big:           db 'file too big',13,10,0
  .mes_cant_load_file_sector:  db 'cant load file sector',13,10,0

; ---- загрузить файл, начинающийся с кластера EBX, по адресу EAX, -> EAX - позиция за концом файла в памяти ----
load_file:
	cmp ebx, 0x0FFFFFF8
	jae .done
	;push eax                    ; сохраняем позицию
	;mov al, '.'
	;call print_char
	;pop eax                     ; восстанавливаем позицию

	call load_cluster ; (from=ebx,to=eax)->eax
	push eax
	mov eax, ebx
	call get_FAT_value ; (eax)->eax
	mov ebx, eax
	;mov ax, bx                   ; ax = ebx (следующий кластер)
	;call print_hex16
	;mov al, ' '
	;call print_char
	pop eax
	jmp load_file
  .done:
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


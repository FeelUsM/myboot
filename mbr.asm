%include "mbr-next.inc"

BITS 16
ORG 0x7C00

start:
    mov si, Hello_MBR
.print:
    lodsb
    cmp al, 0
    je  load_next
    mov ah, 0x0E
    int 0x10
    jmp .print

Hello_MBR db 'Hello MBR', 13,10,0

load_next:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    sti
    mov [drive], dl

    ; Читаем 3 сектора с LBA 1 в 0x0000:0x7E00
    mov si, dap
    mov ah, 0x42
    mov dl, [drive]
    int 0x13
    jc  .error

    ; Передаём управление следующему MBR
    jmp 0x0000:0x7E00

.error:
    mov al, 'E'                 ; ← диагностика: int 13h провалился
    mov ah, 0x0E
    int 0x10
.halt:
    hlt
    jmp .halt

drive db 0
align 16
dap:
    db 16, 0          ; размер DAP, зарезервировано
    dw MBR_NEXT_NUM_SECTORS              ;
    dw 0x7E00         ; смещение буфера
    dw 0x0000         ; сегмент буфера
    dq 1              ; LBA начала = 1

times 446 - ($ - $$) db 0


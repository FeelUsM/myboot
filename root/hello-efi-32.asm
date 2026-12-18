; hello-efi-32.asm — минимальное UEFI-приложение для IA32 (32-bit)
format pe efi
entry main

section '.text' code executable readable

main:
    ; При входе по cdecl: [esp+4] = ImageHandle, [esp+8] = SystemTable
    mov ebx, [esp + 8]           ; EBX = SystemTable (callee-saved)

    ; --- Отключаем сторожевой таймер ---
    ; SetWatchdogTimer(This, Timeout=0, Code=0, DataSize=0, Data=NULL)
    mov esi, [ebx + 0x38]        ; ESI = BootServices (callee-saved)

    push 0                       ; Data = NULL
    push 0                       ; DataSize = 0
    push 0                       ; Code = 0
    push 0                       ; Timeout = 0
    push esi                     ; This = BootServices
    call dword [esi + 0x88]      ; SetWatchdogTimer
    add esp, 20                  ; cdecl: чистим стек сами

    ; --- Выводим "Hello EFI\r\n" ---
    ; ConOut->OutputString(ConOut, Message)
    mov ecx, [ebx + 0x28]        ; ECX = ConOut
    push hello_message           ; 2-й аргумент
    push ecx                     ; 1-й аргумент (This)
    call dword [ecx + 0x04]      ; OutputString
    add esp, 8

    ; --- Ждём нажатия любой клавиши ---
    ; ConIn->WaitForKey — это EFI_EVENT
    mov eax, [ebx + 0x20]        ; EAX = ConIn
    mov eax, [eax + 0x08]        ; EAX = WaitForKey (EFI_EVENT)
    mov [wait_event], eax

    ; WaitForEvent(1, &Event, &Index)
    push wait_index              ; 3-й аргумент
    push wait_event              ; 2-й аргумент
    push 1                       ; 1-й аргумент
    call dword [esi + 0x38]      ; WaitForEvent
    add esp, 12

    xor eax, eax                 ; EFI_SUCCESS
    ret                          ; вернуть управление загрузчику UEFI

section '.data' data readable writable

wait_event  dd 0
wait_index  dd 0

; UTF-16LE строка. Каждый символ — ровно 2 байта (dw, не db!).
; Сознательно не используем du: некоторые версии FASM добавляют BOM
; (U+FEFF), и тогда первый символ теряется.
hello_message:
    dw 'H','e','l','l','o',' ','E','F','I',0x0D,0x0A,0

section '.reloc' fixups data discardable
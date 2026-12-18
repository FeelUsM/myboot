format pe64 dll efi
entry main

section '.text' code executable readable

main:
    mov r12, rdx                    ; R12 = SystemTable (callee-saved)
    mov rbx, [rdx + 0x60]           ; RBX = BootServices (callee-saved)

    ; --- Отключаем сторожевой таймер ---
    ; Иначе UEFI может перезагрузить машину через ~5 минут
    ; SetWatchdogTimer(This, Timeout=0, Code=0, DataSize=0, Data=NULL)
    mov rcx, rbx
    xor edx, edx
    xor r8d, r8d
    xor r9d, r9d
    sub rsp, 48                     ; 32 байта shadow + 8 под 5-й аргумент + выравнивание
    mov qword [rsp + 32], 0
    mov rax, [rbx + 0x100]          ; SetWatchdogTimer
    call rax
    add rsp, 48

    ; --- Выводим "Hello EFI\r\n" ---
    ; ConOut->OutputString(ConOut, Message)
    mov rcx, [r12 + 0x40]           ; This = ConOut
    lea rdx, [hello_message]
    mov rax, [rcx + 0x08]           ; OutputString
    sub rsp, 32
    call rax
    add rsp, 32

    ; --- Ждём нажатия любой клавиши ---
    ; WaitForEvent(1, &ConIn->WaitForKey, &Index)
    mov rax, [r12 + 0x30]           ; ConIn
    mov rax, [rax + 0x10]           ; WaitForKey (событие)
    mov [wait_event], rax

    mov rcx, 1
    lea rdx, [wait_event]
    lea r8, [wait_index]
    mov rax, [rbx + 0x60]           ; WaitForEvent
    sub rsp, 32
    call rax
    add rsp, 32

    xor eax, eax                    ; EFI_SUCCESS
    ret

section '.data' data readable writable

wait_event dq 0
wait_index dq 0
hello_message du 'Hello EFI', 0xD, 0xA, 0

section '.reloc' fixups data discardable
led_blink:
    mov ah, 2 ;
    int 1Ah ;
    mov ch,dh ;
    mov cl,0100b ;
main_loop:
    call change_LEDs ;
    shl cl,1 ;
    test cl,1000b ;
    jz continue
    mov cl,0001b ;
continue:
    mov ah,1 ;
    int 16h
    jnz exit_loop ;
    push cx
    mov ah, 2 ;
    int 1Ah ;
    pop cx
    cmp ch,dh ;
    mov ch,dh ;
    je continue ;
    
    jmp short main_loop ;
exit_loop:
    mov ah,0 ;
    int 16h ;
    ret ;
;start endp
    ; Процедура change_LEDs.
    ; Устанавливает состояние светодиодов клавиатуры в соответствии с числом в CL.
change_LEDs:
    call wait_KBin ;
    mov al,0xED
    out 60h,al ;
    call wait_KBin ;
    mov al,cl
    out 60h,al ;
    ret
;change_LEDs endp
    ; Процедура wait_KBin.
    ; Ожидание возможности ввода команды
wait_KBin:; proc near
    in al,64h
    test al,0010b
    jnz wait_KBin
    ret
    ;wait_KBin endp
    ;end start

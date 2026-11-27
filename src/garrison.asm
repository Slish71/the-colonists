;=============================================================================
;  garrison.asm (block 7, through att_call) - how many soldiers each of your
;  guard huts / towers keeps: wk_keep (0 = full, else 1 up to what it holds).
;  Fire on one shows it, < and > (, .) change it, 1 up to full; extra soldiers walk
;  back to the HQ, the weakest first (people.asm gar_tick).
;=============================================================================

; C = building -> E = the most it holds (6 a tower, 3 a guard hut). Changes A, HL.
k7_cap:
        ld a,c
        ld hl,bld_type
        call rv_hl_a
        ld a,(hl)
        cp B_TOWER
        ld e,6
        ret z
        ld e,3
        ret

; C = building -> A = soldiers it should hold, HL = its wk_keep. BC, DE kept.
k7_want:
        push de
        call k7_cap
        ld a,c
        ld hl,wk_keep
        call rv_hl_a
        ld a,(hl)
        or a
        jr z,k7w_full
        cp e
        jr c,k7w_have
k7w_full:
        ld a,e
k7w_have:
        pop de
        ret

; C = building, D = -1 (<), +1 (>) or 0 (fire: just show it): its setting,
; kept between 1 and full -> A = it, E = the most it holds
k7_step:
        call k7_cap
        call k7_want
        add a,d
        jr nz,k7s_lo
        inc a                   ; (no fewer than 1)
k7s_lo:
        cp e
        jr c,k7s_hi
        ld a,e                  ; (no more than it holds)
k7s_hi:
        ld d,a
        cp e
        jr nz,k7s_store
        xor a                   ; (full is kept as 0)
k7s_store:
        ld (hl),a
        ld a,d
        ret

; C = building: more inside than its setting? Its weakest soldier comes out
; -> NC, A = its flag, B = his rank + 1; carry if nobody need leave
k7_excess:
        call k7_want
        ld d,a                  ; D = how many it should hold
        ld a,c
        ld hl,wk_x
        call rv_hl_a
        ld e,0                  ; E = how many are inside
        ld b,GAR_N
        ld a,#FF
        ld (k7_r),a
k7x_loop:
        ld a,(hl)
        or a
        jr z,k7x_next
        inc e
        push bc
        ld b,a
        ld a,(k7_r)
        cp b
        jr c,k7x_keep
        jr z,k7x_keep
        ld a,b                  ; the weakest so far
        ld (k7_r),a
        ld (k7_p),hl
k7x_keep:
        pop bc
k7x_next:
        push de
        ld de,MAX_BLD
        add hl,de
        pop de
        djnz k7x_loop
        ld a,d
        cp e
        ccf
        ret c                   ; (no more than it should hold)
        ld hl,(k7_p)            ; out he comes
        ld (hl),0
        ld a,(k7_r)
        ld b,a
        ld a,c
        ld hl,bld_flag
        call rv_hl_a
        ld a,(hl)
        or a                    ; (clears carry)
        ret
k7_r:           db 0
k7_p:           dw 0

; A new game on EASY (main.asm level_easy): the rival starts with 8 planks,
; 4 stone and 2 footmen (not 12, 6 and 3)
k7_easy:
        ld hl,rv_stock+G_PLANK
        ld (hl),8
        ld hl,rv_stock+G_STONE
        ld (hl),4
        ld hl,cb_dn+1
        ld (hl),2
        ret

; (pages.asm pg_panel) PAUSED, big, top right of the panel (over bytes 63-78, lines 1-14): a
; white pause sign, then the word in yellow at twice the size
k7_badge:
        ld de,63*256 + 1
        ld bc,1*256 + 14
        ld a,#F0                ; (pen 1 in all four pixels)
        call fill_rect
        inc d                   ; (fill_rect keeps DE)
        inc d
        ld bc,1*256 + 14
        ld a,#F0
        call fill_rect
        ld hl,txt_paused
        ld de,67*256 + 1
kb_char:
        ld a,(hl)
        or a
        ret z
        inc hl
        push hl
        push de
        sub 32                  ; its glyph: two lines a byte, bit 3 = left
        add a,a
        add a,a
        ld hl,nfont
        call rv_hl_a
        ld (kb_g),hl
        call pos_at             ; HL = the screen
        ld c,0
kb_line:
        push hl
        ld hl,(kb_g)
        ld a,c
        srl a
        call rv_hl_a
        ld a,(hl)
        bit 0,c
        jr nz,kb_odd
        rrca
        rrca
        rrca
        rrca
kb_odd:
        pop hl
        ld b,a
        ld de,0                 ; each pixel twice as wide, in pen 2
        bit 3,b
        jr z,kb_1
        ld e,#0C
kb_1:
        bit 2,b
        jr z,kb_2
        ld a,e
        or #03
        ld e,a
kb_2:
        bit 1,b
        jr z,kb_3
        ld d,#0C
kb_3:
        ld b,2                  ; and twice as tall
kb_twice:
        ld (hl),e
        inc hl
        ld (hl),d
        dec hl
        call next_line
        djnz kb_twice
        inc c
        ld a,c
        cp 7
        jr nz,kb_line
        pop de
        inc d
        inc d
        pop hl
        jr kb_char
kb_g:           dw 0

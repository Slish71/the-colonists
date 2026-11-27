; =============================================================================
;  end.asm - the end of the game (END.BIN, at #0100 in low memory).
;  disc.asm (sv_end) wakes the firmware, loads this file and jumps here once
;  the game is won or lost. It loads the picture itself: WIN.BIN, or LOSE.BIN
;  and the rival's portrait patch FACEn.BIN (n = the level), shows it in Mode 0
;  with its tune (the game's music player, as snd_mode allows) and, on fire,
;  loads COLONIST.BIN again for a new game. Uses from the game (main memory,
;  still there): att_won (1 won, 2 lost), menu_level, mm_pixl / mm_pixr, the
;  music player (sound_init, sound_update, mus_b, mus_c).
; =============================================================================

EN_BUF      equ #0800           ; the firmware's 2K disc buffer (after this code)
EN_DATA     equ #1000           ; a picture file goes here
EN_FACE     equ #3400           ; the rival's patch here
EN_PATCH_X  equ 12              ; where the patch goes (tools/end_gen.py)
EN_PATCH_Y  equ 26
EN_PATCH_W  equ 106

end_run:
        ld bc,#7F00 + BANK_NONE ; the normal 64K (we came from block 4)
        out (c),c
        call sound_init
        call #BB57              ; TXT VDU DISABLE
        xor a                   ; Mode 0, the map's inks, black border
        call #BC0E              ; SCR SET MODE (clears the screen)
        ld hl,en_palette
        xor a
en_ink:
        push af
        push hl
        ld b,(hl)
        ld c,b
        call #BC32              ; SCR SET INK
        pop hl
        pop af
        inc hl
        inc a
        cp 16
        jr nz,en_ink
        ld bc,0
        call #BC38              ; SCR SET BORDER
        ld a,(att_won)
        cp 1
        jr nz,en_lost
        ld hl,en_n_win          ; you won: the victory picture, the fanfare
        ld b,7
        call en_load
        ld hl,EN_DATA
        ld bc,0
        ld d,160
        call en_pic
        ld hl,end_win_mel
        ld de,end_win_bass
        jr en_music
en_lost:
        ld hl,en_n_lose         ; you lost: the defeat picture ...
        ld b,8
        call en_load
        ld hl,EN_DATA
        ld bc,0
        ld d,160
        call en_pic
        ld a,(menu_level)       ; ... and the rival who beat you
        cp 3
        jr c,en_lv
        ld a,1
en_lv:
        add a,'0'
        ld (en_n_face+4),a
        ld hl,en_n_face
        ld b,9
        ld de,EN_FACE
        call en_load_at
        ld hl,EN_FACE
        ld bc,EN_PATCH_X*256 + EN_PATCH_Y
        ld d,EN_PATCH_W
        call en_pic
        ld hl,end_lose_mel
        ld de,end_lose_bass
en_music:
        di                      ; the tune from its start (the game's player)
        ld (mus_b),hl
        ld (mus_b+4),hl
        ex de,hl
        ld (mus_c),hl
        ld (mus_c+4),hl
        xor a
        ld (mus_b+2),a
        ld (mus_c+2),a
        ei
        ld hl,100               ; at least 2 s, then fire for a new game
en_wait:
        push hl
        call en_frame
        pop hl
        dec hl
        ld a,h
        or l
        jr nz,en_wait
en_fire:
        call en_frame
        call en_fire_down
        jr z,en_fire
        di
        call sound_init         ; quiet
        ei
        ld hl,en_n_game         ; a new game: COLONIST.BIN again, from the top
        ld b,en_n_game_end - en_n_game
        ld de,EN_BUF
        call #BC77              ; CAS IN OPEN
        jr nc,en_reset
        ld hl,#4000
        call #BC83              ; CAS IN DIRECT
        jr nc,en_reset
        call #BC7A
        jp #4000
en_reset:
        rst 0

; HL = a file name, B = its length: into EN_DATA (or DE: en_load_at)
en_load:
        ld de,EN_DATA
en_load_at:
        push de
        ld de,EN_BUF
        call #BC77              ; CAS IN OPEN
        pop hl
        jr nc,en_reset
        call #BC83              ; CAS IN DIRECT
        jr nc,en_reset
        jp #BC7A                ; CAS IN CLOSE

; one frame: the music steps on
en_frame:
        call #BD19              ; MC WAIT FLYBACK
        di
        call sound_update
        ei
enf_end:
        ld b,#F5
        in a,(c)
        rra
        jr c,enf_end
        ret

; -> NZ if fire, space or return is down
en_fire_down:
        ld hl,en_keys
efd_loop:
        ld a,(hl)
        or a
        ret z
        inc hl
        push hl
        call #BB1E              ; KM TEST KEY
        pop hl
        jr z,efd_loop
        ret
en_keys:        db 47, 18, 6, 76, 77, 0     ; space, return, enter, joystick fires

; HL = a packed picture (rows, lines a row, then runs: count << 4 | ink, or
; ink then a count), B, C = its top-left (B even), D = its width (even)
en_pic:
        ld a,(hl)
        ld (enp_rows),a
        inc hl
        ld a,(hl)
        ld (enp_lines),a
        inc hl
        ld (enp_ptr),hl
        xor a
        ld (enp_n),a
        srl d
        ld a,d
        ld (enp_w),a
        srl b
        ld a,b
        ld (enp_x0),a
enp_row:
        ld de,en_rowbuf
        ld a,(enp_w)
        ld b,a
enp_byte:
        push bc
        call enp_next
        ld hl,mm_pixl
        call en_hla
        ld c,(hl)
        call enp_next
        ld hl,mm_pixr
        call en_hla
        ld a,(hl)
        or c
        ld (de),a
        inc de
        pop bc
        djnz enp_byte
        ld a,(enp_lines)
        ld b,a
enp_line:
        push bc
        call en_line
        ld a,(enp_x0)
        call en_hla
        ex de,hl
        ld hl,en_rowbuf
        ld a,(enp_w)
        ld c,a
        ld b,0
        ldir
        pop bc
        inc c
        djnz enp_line
        ld a,(enp_rows)
        dec a
        ld (enp_rows),a
        jr nz,enp_row
        ret

enp_next:                       ; -> A = the next pixel's ink (changes HL)
        ld a,(enp_n)
        or a
        jr nz,enpn_have
        ld hl,(enp_ptr)
        ld a,(hl)
        inc hl
        push af
        and 15
        ld (enp_ink),a
        pop af
        rrca
        rrca
        rrca
        rrca
        and 15
        jr nz,enpn_short
        ld a,(hl)
        inc hl
enpn_short:
        ld (enp_ptr),hl
enpn_have:
        dec a
        ld (enp_n),a
        ld a,(enp_ink)
        ret

en_line:                        ; C = line -> HL = its screen address
        push de
        ld a,c
        and #F8
        ld l,a
        ld h,0
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        ld a,c
        and 7
        add a,a
        add a,a
        add a,a
        add a,#C0
        add a,h
        ld h,a
        pop de
        ret

en_hla:
        add a,l
        ld l,a
        ret nc
        inc h
        ret

enp_rows:       db 0
enp_lines:      db 0
enp_w:          db 0
enp_x0:         db 0
enp_n:          db 0
enp_ink:        db 0
enp_ptr:        dw 0
en_rowbuf:      ds 80
en_n_win:       db "WIN.BIN"
en_n_lose:      db "LOSE.BIN"
en_n_face:      db "FACE0.BIN"
en_n_game:      db "COLONIST.BIN"
en_n_game_end:
        include 'data/end_tunes.asm'    ; the tunes, en_palette (firmware ink numbers)

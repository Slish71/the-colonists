; =============================================================================
;  menu.asm - the title wait and the menu (MENU.BIN, assembled for extra RAM
;  block 6 at #4000; block 6 holds road paths only once the game runs).
;  Called through call_menu while the firmware is still on, so it uses the
;  firmware for the screen mode, inks, keys and the frame flyback. It draws
;  in Mode 0 straight to the screen; nfont, mm_pixl and mm_pixr (main memory
;  above #8000) give the font and the pixel bits. What is chosen goes into
;  menu_level, menu_keys (main.asm) and snd_mode (banksafe.asm).
; =============================================================================

MN_OPTS     equ 6
MN_ROW0     equ 60              ; first option's line, 12 apart
MN_PX       equ 94              ; the picture: top-left inside its box (even x)
MN_PY       equ 55

menu_run:
        ld hl,save_table        ; what a save holds: where disc.asm reads it
        ld de,SV_TABLE          ; (this block, above the firmware's copy)
        ld bc,save_table_end-save_table
        ldir
        call mn_count_maps      ; how many maps are on this disc
        di                      ; quiet: the music starts once the menu is up
        call sound_init
        ei
        ld hl,250               ; the title: ~5 s, or until fire
mnr_title:
        push hl
        call mn_wait            ; (a frame)
        call mn_fire
        pop hl
        jr nz,mnr_go
        dec hl
        ld a,h
        or l
        jr nz,mnr_title
mnr_go:
        call mn_release
        xor a                   ; Mode 0, the map's inks, black border
        call #BC0E              ; SCR SET MODE
        ld hl,mn_palette
        xor a
mnr_ink:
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
        jr nz,mnr_ink
        ld bc,0
        call #BC38              ; SCR SET BORDER
        call mn_static
        xor a
        ld (mn_sel),a
        call mn_all_rows
        call mn_detail
        di                      ; the music from its start, now the menu is up:
        call sound_init         ; the firmware's frame flyback steps it, so it
        ei                      ; keeps time while the menu draws or loads
        ld hl,mn_ffly
        ld b,#81                ; (asynchronous, near address)
        ld c,0
        ld de,sound_update
        call #BCD7              ; KL NEW FRAME FLY
mnr_loop:
        call mn_wait
        call mn_keys            ; -> A = new presses (bit 0 up, 1 down,
        and #1F                 ;    2 left, 3 right, 4 fire; 5 ESC: none here)
        jr z,mnr_loop
        bit 4,a
        jr nz,mnr_fire
        ld b,a
        and 3
        jr nz,mnr_move
        ld a,b                  ; left / right: change the setting
        and 4
        ld a,#FF
        jr nz,mnr_change
        ld a,1
mnr_change:
        call mn_change
        jr mnr_loop
mnr_move:
        ld a,(mn_sel)           ; up / down: the next option
        ld c,a
        bit 0,b
        jr z,mnr_down
        or a
        jr z,mnr_loop
        dec a
        jr mnr_set
mnr_down:
        cp MN_OPTS-1
        jr nc,mnr_loop
        inc a
mnr_set:
        ld (mn_sel),a
        ld a,c                  ; (the old row back to plain)
        call mn_row
        ld a,(mn_sel)
        call mn_row
        call mn_detail
        jr mnr_loop
mnr_fire:
        ld a,(mn_sel)
        cp 1                    ; LOAD: the saves on the disc
        jr nz,mnr_start
        call mn_release
        call mnl_run            ; -> NZ: one picked (load_slot set)
        jr nz,mnr_start
        call mnl_back           ; ESC: the menu as it was
        jp mnr_loop
mnr_start:
        ld hl,mnt_loading
        call mn_desc
        call mn_release
        ld hl,mn_ffly           ; the music stops: quiet while the game loads
        call #BCDD              ; KL DEL FRAME FLY
        di
        call sound_init
        ei
        ret

; ---------------------------------------------------------------------------
; LOAD: the saved games on the disc (SLOT1-4.SAV, disc.asm writes them) in
; the options box, the picked one's level picture and details beside it.
; -> NZ if one was picked (load_slot = 1-4), Z for ESC.
MNL_ROW0    equ 72

mnl_run:
        call #BB57              ; TXT VDU DISABLE: no "not found" over the menu
        ld hl,mnl_c_msg         ; AMSDOS: no messages of its own
        call #BCD4              ; KL FIND COMMAND
        jr nc,mnl_nomsg
        ld (mnl_far),hl
        ld a,c
        ld (mnl_far+2),a
        ld a,#FF
        rst #18
        dw mnl_far
mnl_nomsg:
        xor a                   ; the four headers
mnl_hslot:
        ld (mnl_sel),a
        call mnl_info
        ld (hl),0
        ld a,(mnl_sel)
        add a,'1'
        ld (mnl_name+4),a
        ld hl,mnl_name
        ld b,9
        ld de,TILE_BUF
        call #BC77              ; CAS IN OPEN
        jr nc,mnl_hnext
        xor a
        ld (mnl_n),a
        call mnl_info
        ld b,12
mnl_hbyte:
        push bc
        push hl
        call mnl_up             ; (packed as disc.asm writes it)
        pop hl
        pop bc
        ld (hl),a
        inc hl
        djnz mnl_hbyte
        call #BC7A              ; CAS IN CLOSE
        call mnl_info           ; ours, this layout? (1 yes, 2 old, 3 not ours)
        ld a,(hl)
        cp 'C'
        ld c,3
        jr nz,mnl_hmark
        inc hl
        inc hl
        inc hl
        ld a,(hl)
        cp SAVE_HASH & #FF
        ld c,2
        jr nz,mnl_hmark
        inc hl
        ld a,(hl)
        cp SAVE_HASH / 256
        jr nz,mnl_hmark
        ld c,1
mnl_hmark:
        call mnl_info
        ld (hl),c
mnl_hnext:
        ld a,(mnl_sel)
        inc a
        cp 4
        jr nz,mnl_hslot
        xor a
        ld (mnl_sel),a
        ld bc,4*256+55          ; the options box: the slots
        ld de,84*256+74
        xor a
        call mn_rect
        ld hl,mnt_which
        ld bc,9*256+58
        ld a,12
        call mn_text
        ld bc,0*256+166         ; its keys
        ld de,160*256+20
        xor a
        call mn_rect
        ld hl,mnt_lkeys1
        ld c,169
        ld a,10
        call mn_ctext
        ld hl,mnt_lkeys2
        ld c,179
        ld a,10
        call mn_ctext
mnl_redraw:
        xor a
mnl_rows:
        push af
        call mnl_row
        pop af
        inc a
        cp 4
        jr nz,mnl_rows
        call mnl_detail
mnl_keys:
        call mn_wait
        call mn_keys
        or a
        jr z,mnl_keys
        bit 5,a                 ; ESC
        jr nz,mnl_esc
        bit 4,a
        jr nz,mnl_fire
        ld b,a
        ld a,(mnl_sel)
        bit 0,b
        jr z,mnl_down
        or a
        jr z,mnl_keys
        dec a
        jr mnl_set
mnl_down:
        bit 1,b
        jr z,mnl_keys
        cp 3
        jr nc,mnl_keys
        inc a
mnl_set:
        ld (mnl_sel),a
        jr mnl_redraw
mnl_fire:
        call mnl_info
        ld a,(hl)
        cp 1
        jr nz,mnl_keys          ; (only a good save loads)
        ld bc,6                 ; its map
        add hl,bc
        ld a,(mn_nmaps)
        ld b,a
        ld a,(hl)
        dec a
        cp b
        jr c,mnl_mapok
        xor a
mnl_mapok:
        ld (menu_map),a
        call mn_set_mapname
        ld a,(mnl_sel)
        inc a
        ld (load_slot),a
        call mn_release
        or 1
        ret
mnl_esc:
        call mn_release
        xor a
        ret

; -> A = the save's next byte, unpacked (SV_ESC, count, byte; a count
; with bit 7 is that many #1A, with no byte after it)
mnl_up:
        ld a,(mnl_n)
        or a
        jr z,mnlu_read
        dec a
        ld (mnl_n),a
        ld a,(mnl_v)
        ret
mnlu_read:
        call #BC80              ; CAS IN CHAR
        cp SV_ESC
        ret nz
        call #BC80
        ld b,#1A
        bit 7,a
        jr nz,mnlu_1a
        push af
        call #BC80
        ld b,a
        pop af
mnlu_1a:
        and #7F
        dec a
        ld (mnl_n),a
        ld a,b
        ld (mnl_v),a
        ret

; A = slot: its row in the options box
mnl_row:
        ld (mnl_r),a
        ld b,a                  ; line = MNL_ROW0 + 12 * slot
        add a,a
        add a,b
        add a,a
        add a,a
        add a,MNL_ROW0
        ld (mnl_ry),a
        sub 2
        ld c,a
        ld b,4
        ld de,84*256+11
        ld a,(mnl_sel)
        ld hl,mnl_r
        cp (hl)
        ld a,0
        jr nz,mnlr_bar
        ld a,14
mnlr_bar:
        push af
        call mn_rect
        pop af
        or a
        jr z,mnlr_text
        ld a,(mnl_ry)
        add a,8
        ld c,a
        ld b,4
        ld de,84*256+1
        ld a,9
        call mn_rect
mnlr_text:
        ld de,mnl_buf           ; "1 NORMAL 1:24:10"
        ld a,(mnl_r)
        add a,'1'
        ld (de),a
        inc de
        ld a,' '
        ld (de),a
        inc de
        ld a,(mnl_r)
        call mnl_info_a
        ld a,(hl)
        cp 1
        jr nz,mnlr_none
        push hl
        ld bc,5
        add hl,bc
        ld a,(hl)
        call mnl_level
        ld a,' '
        ld (de),a
        inc de
        pop hl
        ld bc,7
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call mnl_time
        jr mnlr_show
mnlr_none:
        ld hl,mnt_empty
        or a
        jr z,mnlr_say
        ld hl,mnt_old
mnlr_say:
        call mnl_copy
mnlr_show:
        ld a,(mnl_sel)          ; yellow if picked, orange if a save, else grey
        ld hl,mnl_r
        cp (hl)
        ld a,15
        jr z,mnlr_ink
        ld a,(mnl_r)
        call mnl_info_a
        ld a,(hl)
        cp 1
        ld a,10
        jr z,mnlr_ink
        ld a,11
mnlr_ink:
        push af
        ld a,(mnl_ry)
        ld c,a
        ld b,9
        ld hl,mnl_buf
        pop af
        jp mn_text

; the picked slot: its level's picture, caption and two lines of detail
mnl_detail:
        ld bc,MN_PX*256+MN_PY
        ld de,64*256+74
        xor a
        call mn_rect
        call mnl_info
        ld a,(hl)
        cp 1
        jr z,mnld_save
        push af
        ld hl,mn_pic_load       ; no save: the disc
        ld bc,MN_PX*256+MN_PY
        ld d,64
        call mn_pic
        pop af
        ld hl,mnd_lempty
        or a
        jr z,mnld_none
        ld hl,mnd_lold
mnld_none:
        push hl
        ld hl,mnc_lnone
        call mnl_caption
        pop hl
        jp mn_desc
mnld_save:
        push hl
        ld bc,5
        add hl,bc
        ld a,(hl)
        cp 3
        jr c,mnld_lv
        xor a
mnld_lv:
        ld (mnl_lv),a
        add a,a
        ld hl,mnl_pics
        call mn_hla
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld bc,MN_PX*256+MN_PY
        ld d,64
        call mn_pic
        ld de,mnl_buf           ; caption: "NORMAL MAP 1"
        ld a,(mnl_lv)
        call mnl_level
        ld hl,mnt_map
        call mnl_copy
        pop hl
        push hl
        ld bc,6
        add hl,bc
        ld a,(hl)
        call mnl_num
        ld hl,mnl_buf
        call mnl_caption
        ld de,mnl_desc          ; "PLAYED FOR 1:24:10"
        ld hl,mnt_played
        call mnl_copy
        pop hl
        push hl
        ld bc,7
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call mnl_time
        inc de                  ; "34 BUILDINGS, 12 SOLDIERS"
        pop hl
        push hl
        ld bc,9
        add hl,bc
        ld a,(hl)
        call mnl_num
        ld hl,mnt_blds
        call mnl_copy
        pop hl
        ld bc,10
        add hl,bc
        ld a,(hl)
        call mnl_num
        ld hl,mnt_sold
        call mnl_copy
        ld hl,mnl_desc
        jp mn_desc

; HL = text: the caption under the picture
mnl_caption:
        push hl
        ld bc,MN_PX*256+134
        ld de,64*256+8
        xor a
        call mn_rect
        pop hl
        call mn_len
        add a,a
        neg
        add a,126
        ld b,a
        ld c,134
        ld a,12
        jp mn_text

; A = level -> its name at DE
mnl_level:
        cp 3
        jr c,mnlv_ok
        xor a
mnlv_ok:
        add a,a
        ld hl,mnl_lnames
        call mn_hla
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ; fall through
mnl_copy:                       ; HL -> DE, DE left at the copied 0
        ld a,(hl)
        ld (de),a
        or a
        ret z
        inc hl
        inc de
        jr mnl_copy

; HL = seconds -> "h:mm:ss" at DE (0 ended)
mnl_time:
        ld b,0
mnlt_h:
        push hl
        ld a,l
        sub 3600 & #FF
        ld l,a
        ld a,h
        sbc a,3600 / 256
        ld h,a
        jr c,mnlt_hd
        pop af
        inc b
        jr mnlt_h
mnlt_hd:
        pop hl
        ld a,b
        call mnl_num
        ld a,':'
        ld (de),a
        inc de
        ld b,0
mnlt_m:
        push hl
        ld a,l
        sub 60
        ld l,a
        ld a,h
        sbc a,0
        ld h,a
        jr c,mnlt_md
        pop af
        inc b
        jr mnlt_m
mnlt_md:
        pop hl
        ld a,b
        call mnl_num2
        ld a,':'
        ld (de),a
        inc de
        ld a,l
mnl_num2:                       ; A (0-99) -> 2 digits at DE
        ld b,'0'-1
mnln2:
        inc b
        sub 10
        jr nc,mnln2
        add a,10+'0'
        ld c,a
        ld a,b
        ld (de),a
        inc de
        ld a,c
        ld (de),a
        inc de
        xor a
        ld (de),a
        ret
mnl_num:                        ; A (0-255) -> its digits at DE (0 ended)
        push hl
        call mnln_all
        pop hl
        ret
mnln_all:
        ld c,0
        ld b,100
        call mnln_d
        ld b,10
        call mnln_d
        ld c,1
        ld b,1
mnln_d:
        ld h,'0'-1
mnln_sub:
        inc h
        sub b
        jr nc,mnln_sub
        add a,b
        ld l,a
        ld a,h
        cp '0'
        jr nz,mnln_put
        ld a,c
        or a
        jr z,mnln_skip
        ld a,'0'
mnln_put:
        ld (de),a
        inc de
        ld c,1
mnln_skip:
        xor a
        ld (de),a
        ld a,l
        ret

; mnl_sel (or A for mnl_info_a) -> HL = its 12 header bytes
mnl_info:
        ld a,(mnl_sel)
mnl_info_a:
        ld l,a
        add a,a
        add a,l
        add a,a
        add a,a
        ld hl,mnl_hdrs
        jp mn_hla

; ESC: the menu back as it was
mnl_back:
        ld bc,4*256+55
        ld de,84*256+74
        xor a
        call mn_rect
        call mn_all_rows
        call mn_detail
        ld bc,0*256+166
        ld de,160*256+20
        xor a
        call mn_rect
        ld hl,mnt_keys1
        ld c,169
        ld a,10
        call mn_ctext
        ld hl,mnt_keys2
        ld c,179
        ld a,10
        jp mn_ctext

mnl_n:          db 0
mnl_v:          db 0
mnl_far:        dw 0
                db 0
mnl_sel:        db 0
mnl_r:          db 0
mnl_ry:         db 0
mnl_lv:         db 0
mnl_hdrs:       ds 48
mnl_buf:        ds 24
mnl_desc:       ds 48
mnl_name:       db "SLOT1.SAV"
mnl_c_msg:      db #81
mnl_pics:       dw mn_pic_easy, mn_pic_normal, mn_pic_hard
mnl_lnames:     dw mnl_n0, mnl_n1, mnl_n2
mnl_n0:         db "EASY",0
mnl_n1:         db "NORMAL",0
mnl_n2:         db "HARD",0
mnt_map:        db " MAP ",0
mnt_which:      db "LOAD WHICH GAME?",0
mnt_lkeys1:     db "UP/DOWN:PICK  FIRE:LOAD",0
mnt_lkeys2:     db "ESC:BACK TO THE MENU",0
mnt_empty:      db "- EMPTY -",0
mnt_old:        db "- OLD -",0
mnt_played:     db "PLAYED FOR ",0
mnt_blds:       db " BUILDINGS, ",0
mnt_sold:       db " SOLDIERS",0
mnc_lnone:      db "NO SAVE",0
mnd_lempty:     db "NOTHING SAVED IN THIS SLOT",0,0
mnd_lold:       db "SAVED BY ANOTHER VERSION",0
                db "OF THE GAME: IT CANNOT LOAD",0

mn_ffly:        ds 9            ; the frame flyback block (KL NEW FRAME FLY)

; one frame: wait for the flyback (the music steps itself, from mn_ffly),
; then wait
; for the flyback to end so the next call waits a whole frame
mn_wait:
        call #BD19              ; MC WAIT FLYBACK
mnw_end:
        ld b,#F5
        in a,(c)
        rra
        jr c,mnw_end
        ret

; A = -1 / 1: the picked option's setting one way (within its range)
mn_change:
        ld c,a
        ld a,(mn_sel)
        call mn_var             ; -> HL = its setting, B = how many values
        ret z                   ; (none to change)
        ld a,(hl)
        add a,c
        cp b
        ret nc                  ; (off either end)
        ld (hl),a
        ld a,(mn_sel)
        call mn_row
        jp mn_detail

; A = option -> HL = its setting, B = values (Z if it has none)
mn_var:
        push af
        ld a,(mn_nmaps)
        ld b,a
        pop af
        ld hl,menu_map
        cp 3
        jr z,mnv_yes
        ld b,3
        ld hl,menu_level
        cp 2
        jr z,mnv_yes
        ld hl,snd_mode
        cp 4
        jr z,mnv_yes
        ld b,2
        ld hl,menu_keys
        cp 5
        jr z,mnv_yes
        xor a                   ; (Z: START, LOAD, MAP)
        ret
mnv_yes:
        or 1
        ret

; -> A = the picked option's setting (0 if it has none)
mn_value:
        ld a,(mn_sel)
        call mn_var
        ld a,0
        ret z
        ld a,(hl)
        ret

; ---------------------------------------------------------------------------
; Keys (through the firmware): up, down, left, right, fire - newly pressed

mn_keys:
        ld e,0
        ld hl,mn_keytab
mnk_loop:
        ld a,(hl)
        cp #FF
        jr z,mnk_done
        inc hl
        ld d,(hl)               ; its bit
        inc hl
        push de
        push hl
        call #BB1E              ; KM TEST KEY (NZ = down)
        pop hl
        pop de
        jr z,mnk_loop
        ld a,e
        or d
        ld e,a
        jr mnk_loop
mnk_done:
        ld a,(mn_prev)          ; only those not down last time
        cpl
        and e
        ld d,a
        ld a,e
        ld (mn_prev),a
        ld a,d
        ret
mn_keytab:      db 0, 1, 72, 1          ; up: cursor, joystick
                db 2, 2, 73, 2          ; down
                db 8, 4, 74, 4          ; left
                db 1, 8, 75, 8          ; right
                db 47, 16, 18, 16, 6, 16, 76, 16, 77, 16    ; fire: space, return, enter, joystick
                db 66, 32               ; ESC
                db #FF
mn_prev:        db #FF

; -> NZ if fire (or space / return) is down
mn_fire:
        call mn_keys
        ld a,(mn_prev)
        and 16
        ret
mn_release:                     ; wait until fire is let go
        call mn_wait
        call mn_fire
        jr nz,mn_release
        ret

; ---------------------------------------------------------------------------
; Drawing

; the screen that does not change: logo, boxes, keys, version
mn_static:
        ld hl,mn_logo_shade
        ld (mnp_sh),hl
        ld a,MN_LOGO_MARK
        ld (mnp_mk),a
        ld hl,mn_logo
        ld bc,0
        ld d,160
        call mn_pic
        ld hl,0                 ; (other pictures: no swapped ink)
        ld (mnp_sh),hl
        ld a,#FF
        ld (mnp_mk),a
        ld bc,2*256+52          ; the options box (gilded)
        ld de,88*256+80
        call mn_gilt
        ld bc,92*256+52         ; the picture box (gilded)
        ld de,68*256+80
        call mn_gilt
        ld hl,mnt_keys1
        ld c,169
        ld a,10
        call mn_ctext
        ld hl,mnt_keys2
        ld c,179
        ld a,10
        call mn_ctext
        ld hl,mn_version
        call mn_len
        add a,a
        add a,a
        neg
        add a,160
        ld b,a
        ld c,192
        ld a,14
        jp mn_text

; B, C = x, y; D, E = width, height (outside, x and width even): a gilded
; frame, lit from the top left (yellow, orange, dark red), white studs along
; it and a red jewel at each corner. 3 lines top and bottom, 2 pixels a side.
mn_gilt:
        ld a,b
        ld (mg_x),a
        ld a,c
        ld (mg_y),a
        ld a,d
        ld (mg_w),a
        ld a,e
        ld (mg_h),a
        call mg_bands           ; top: lines y .. y+2
        ld a,(mg_y)
        ld hl,mg_h
        add a,(hl)
        sub 3
        ld c,a
        call mg_bands           ; bottom: the last 3 lines
        ld a,(mg_x)             ; the sides, between top and bottom lines
        ld b,a
        ld a,15
        call mg_side
        inc b
        ld a,10
        call mg_side
        call mg_x1              ; (C = the right edge)
        ld b,c
        dec b
        ld a,10
        call mg_side
        inc b
        ld a,9
        call mg_side
        ld a,(mg_x)             ; studs along the top and bottom, 6 apart,
        add a,6                 ; while x < right edge - 4
        ld b,a
mg_stud:
        call mg_x1
        ld a,c
        sub 4
        cp b
        jr c,mg_studs2
        jr z,mg_studs2
        ld a,(mg_y)
        inc a
        ld c,a
        ld a,12
        call mn_pset
        call mg_y1
        dec c
        ld a,12
        call mn_pset
        ld a,b
        add a,6
        ld b,a
        jr mg_stud
mg_studs2:
        ld a,(mg_y)             ; and down the sides, 10 apart, while
        add a,10                ; y < bottom - 8
        ld (mg_t),a
mg_side_stud:
        call mg_y1
        ld a,c
        sub 8
        ld hl,mg_t
        cp (hl)
        jr c,mg_jewels
        jr z,mg_jewels
        ld c,(hl)
        ld a,(mg_x)
        ld b,a
        ld a,12
        call mn_pset
        ld a,(mg_x)             ; (the right side's inner pixel)
        ld hl,mg_w
        add a,(hl)
        sub 2
        ld b,a
        ld a,12
        call mn_pset
        ld a,c
        add a,10
        ld (mg_t),a
        jr mg_side_stud
mg_jewels:
        ld a,(mg_x)             ; the corners
        ld b,a
        ld a,(mg_y)
        ld c,a
        call mg_jewel
        call mg_x1
        ld a,c
        sub 3
        ld b,a
        ld a,(mg_y)
        ld c,a
        call mg_jewel
        call mg_y1
        ld a,c
        sub 4
        ld c,a
        ld a,(mg_x)
        ld b,a
        call mg_jewel
        call mg_x1
        ld a,c
        sub 3
        ld b,a
        call mg_y1
        ld a,c
        sub 4
        ld c,a
        ; fall through
mg_jewel:                       ; B, C = top-left: 4 x 5 (#FF: see through)
        ld hl,mg_gem
        ld e,5
mgj_row:
        push bc
        ld d,4
mgj_px:
        ld a,(hl)
        inc hl
        cp #FF
        call nz,mn_pset
        inc b
        dec d
        jr nz,mgj_px
        pop bc
        inc c
        dec e
        jr nz,mgj_row
        ret

; three 1-line bands from line C, the frame's width: yellow, orange, dark red
mg_bands:
        ld hl,mg_inks
mgb_loop:
        ld a,(mg_x)
        ld b,a
        ld a,(mg_w)
        ld d,a
        ld e,1
        ld a,(hl)
        push hl
        push bc
        call mn_rect
        pop bc
        pop hl
        inc c
        inc hl
        ld a,(hl)
        cp #FF
        jr nz,mgb_loop
        ret

; B = x, A = ink: a 1-pixel column from the frame's 2nd line to its last but 1
mg_side:
        push bc
        ld (mn_ri),a
        ld a,(mg_y)
        inc a
        ld c,a
        ld a,(mg_h)
        sub 2
        ld e,a
        ld d,1
        ld a,(mn_ri)
        call mn_rect
        pop bc
        ret

; -> C = the frame's right edge x (B kept)
mg_x1:
        ld a,(mg_x)
        ld hl,mg_w
        add a,(hl)
        dec a
        ld c,a
        ret
; -> C (and E) = the frame's bottom line
mg_y1:
        ld a,(mg_y)
        ld hl,mg_h
        add a,(hl)
        dec a
        ld c,a
        ld e,a
        ret

mg_x:           db 0
mg_y:           db 0
mg_w:           db 0
mg_h:           db 0
mg_t:           db 0
mg_inks:        db 15, 10, 9, #FF
mg_gem:         db #FF, 15, 15, #FF
                db 15, 14, 14, 15
                db 15, 14, 12, 15
                db 15, 14, 14, 15
                db #FF, 15, 15, #FF

mn_all_rows:
        xor a
mnar_loop:
        push af
        call mn_row
        pop af
        inc a
        cp MN_OPTS
        jr nz,mnar_loop
        ret

; A = option: its row (red bar if it is the picked one), name and < value >
mn_row:
        ld (mn_r),a
        ld b,a                  ; line = MN_ROW0 + 12 * option
        add a,a
        add a,b
        add a,a
        add a,a
        add a,MN_ROW0
        ld (mn_ry),a
        sub 2                   ; its bar: black, or red with a dark edge
        ld c,a
        ld b,4
        ld de,84*256+11         ; (11: its dark edge line too)
        ld a,(mn_sel)
        ld hl,mn_r
        cp (hl)
        ld a,0
        jr nz,mnrw_bar
        ld a,14
mnrw_bar:
        push af
        call mn_rect
        pop af
        or a
        jr z,mnrw_text
        ld a,(mn_ry)
        add a,8
        ld c,a
        ld b,4
        ld de,84*256+1
        ld a,9
        call mn_rect
mnrw_text:
        ld a,(mn_sel)           ; yellow if picked, else orange
        ld hl,mn_r
        cp (hl)
        ld a,15
        jr z,mnrw_ink
        ld a,10
mnrw_ink:
        ld (mn_ink),a
        ld a,(mn_r)             ; its name
        add a,a
        ld hl,mn_names
        call mn_hla
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld b,9
        ld a,(mn_ry)
        ld c,a
        ld a,(mn_ink)
        call mn_text
        ld a,(mn_r)             ; "< X >": its letter
        ld hl,mn_letters
        call mn_hla
        ld a,(hl)
        or a
        ret z                   ; (START, LOAD: none)
        ld e,a
        ld a,(mn_r)
        cp 3                    ; MAP: its number, 0001 ...
        jr nz,mnrw_lookup
        ld de,mnt_val+1
        call mn_mapnum
        jr mnrw_show
mnrw_lookup:
        push de
        ld a,(mn_r)
        call mn_var
        ld a,(hl)
        pop de
mnrw_letter:
        add a,e                 ; (the values follow on, 4 letters each)
        add a,a
        add a,a
        ld l,a
        ld h,mn_lettab/256
        ld de,mnt_val+1
        ld bc,4
        ldir
mnrw_show:
        ld hl,mnt_val
        ld b,61
        ld a,(mn_ry)
        ld c,a
        ld a,(mn_ink)
        jp mn_text

; ---------------------------------------------------------------------------
; MAP: the maps on the disc (MAP0001.BIN ...; tools/maplib.py). The picked
; one is loaded and drawn from its terrain, a pixel a cell, with both HQs.
MN_MAPBUF   equ TILE_STAGE          ; (free while the menu runs)

; mn_nmaps = how many maps (MAP0001.BIN, MAP0002.BIN ...) the disc has: the
; map editor can add them to a disc without a new build. At least 1.
mn_count_maps:
        call #BB57              ; TXT VDU DISABLE (no "not found" on the screen)
        xor a
mncm_next:
        ld (menu_map),a
        call mn_set_mapname
        ld hl,map_name
        ld b,map_name_end-map_name
        ld de,TILE_BUF
        call #BC77              ; CAS IN OPEN
        jr nc,mncm_done
        call #BC7D              ; CAS IN ABANDON
        ld a,(menu_map)
        inc a
        cp 99
        jr c,mncm_next
mncm_done:
        ld a,(menu_map)
        or a
        jr nz,mncm_some
        inc a
mncm_some:
        ld (mn_nmaps),a
        xor a                   ; map 1 to start with
        ld (menu_map),a
        jp mn_set_mapname
mn_nmaps:       db 1

; DE <- menu_map + 1 as 4 digits ("0001")
mn_mapnum:
        ld a,(menu_map)
        inc a
        ld b,'0'-1
mmn_tens:
        inc b
        sub 10
        jr nc,mmn_tens
        add a,'0'+10
        ld c,a
        ld a,'0'
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld a,b
        ld (de),a
        inc de
        ld a,c
        ld (de),a
        ret
; the game's map_name ("MAP0001.BIN") for menu_map
mn_set_mapname:
        ld de,map_name+3
        jr mn_mapnum

mn_map_detail:
        call mn_set_mapname
        ld bc,MN_PX*256+MN_PY   ; the picture area, cleared
        ld de,64*256+74
        xor a
        call mn_rect
        ld de,mnt_mapcap+4      ; "MAP 0001"
        call mn_mapnum
        ld hl,mnt_mapcap
        call mnl_caption
        call #BB57              ; TXT VDU DISABLE (no "not found" on the menu)
        ld hl,map_name
        ld b,map_name_end-map_name
        ld de,TILE_BUF
        call #BC77              ; CAS IN OPEN
        jr nc,mmd_none
        ld hl,MN_MAPBUF
        call #BC83              ; CAS IN DIRECT
        push af
        call #BC7A
        pop af
        jr nc,mmd_none
        ld hl,MN_MAPBUF+4       ; its name: the description's second line
        ld de,mnt_mapname
        ld bc,16
        ldir
        ld hl,MN_MAPBUF+20      ; the terrain's tiles -> the minimap's inks
        ld bc,MAP_W*MAP_H
mmd_tr:
        ld a,(hl)
        ld d,a
        and #F0
        jr z,mmd_long
        ld a,d                  ; a short run: count << 4 | tile
        and 15
        call mmd_ink
        ld e,a
        ld a,d
        and #F0
        or e
        ld (hl),a
        inc hl
        ld a,d
        rrca
        rrca
        rrca
        rrca
        and 15
        jr mmd_count
mmd_long:
        ld a,d                  ; tile, then a count
        call mmd_ink
        ld (hl),a
        inc hl
        ld a,(hl)
        inc hl
mmd_count:
        ld e,a
        ld a,c
        sub e
        ld c,a
        ld a,b
        sbc a,0
        ld b,a
        or c
        jr nz,mmd_tr
        ld hl,MN_MAPBUF+18      ; a picture: 64 rows of 64, a line each
        ld (hl),64
        inc hl
        ld (hl),1
        dec hl
        ld bc,MN_PX*256+MN_PY+5
        ld d,64
        call mn_pic
        ld hl,(MN_MAPBUF)       ; the HQs: yours blue, the rival's red
        ld a,5
        call mmd_hq
        ld hl,(MN_MAPBUF+2)
        ld a,14
        call mmd_hq
        ld hl,mnt_mapdesc
        jp mn_desc
mmd_none:
        ld hl,mnt_nomap
        jp mn_desc
mmd_ink:
        push hl
        ld hl,mn_miniink
        call mn_hla
        ld a,(hl)
        pop hl
        ret
; L, H = an HQ's x, y; A = ink: a 3x3 mark on the picture
mmd_hq:
        push af
        ld a,l
        add a,MN_PX
        ld b,a
        ld a,h
        add a,MN_PY+5
        ld c,a
        ld de,3*256+3
        pop af
        jp mn_rect

mn_miniink:     db 2, 3, 1, 1, 11, 4, 8, 11, 2, 7, 3, 11, 7, 12, 7, 8  ; (tile -> ink)
mnt_mapcap:     db "MAP 0001",0
mnt_mapdesc:    db "WHERE YOU (BLUE) AND THE RIVAL START",0
mnt_mapname:    db "                ",0
mnt_nomap:      db "THIS MAP IS NOT ON THE DISC",0,0

; the picked option: its picture, caption and description
mn_detail:
        ld a,(mn_sel)           ; (MAP: drawn from its file)
        cp 3
        jp z,mn_map_detail
        ld a,(mn_sel)           ; its entry in mn_info
        ld hl,mn_base
        call mn_hla
        ld b,(hl)
        push bc
        call mn_value           ; (mn_var changes B)
        pop bc
        add a,b
        ld b,a                  ; x 6 bytes
        add a,a
        add a,b
        add a,a
        ld hl,mn_info
        call mn_hla
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        push de
        ld bc,MN_PX*256+MN_PY   ; the picture (cleared first)
        ld de,64*256+74
        xor a
        call mn_rect
        pop hl
        ld a,(hl)               ; (64 rows a line: the map, 5 lines down)
        cp 64
        ld bc,MN_PX*256+MN_PY
        jr nz,mnd_pic
        ld c,MN_PY+5
mnd_pic:
        ld d,64
        call mn_pic
        pop hl
        ld e,(hl)               ; its caption, under the box
        inc hl
        ld d,(hl)
        inc hl
        push hl
        push de
        ld bc,MN_PX*256+134
        ld de,64*256+8
        xor a
        call mn_rect
        pop hl
        call mn_len
        add a,a
        neg
        add a,126
        ld b,a
        ld c,134
        ld a,12
        call mn_text
        pop hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ; fall through: its description
mn_desc:                        ; HL = two lines under the boxes (yellow),
        push hl                 ; each 0 ended (the second may be empty)
        ld bc,0*256+146
        ld de,160*256+16
        xor a
        call mn_rect
        pop hl
        ld c,146
        ld a,15
        call mn_ctext           ; (-> HL at its end)
        inc hl
        ld c,155
        ld a,15
        ; fall through
mn_ctext:                       ; HL = text, C = line, A = ink: centred
        push af
        call mn_len
        add a,a
        neg
        add a,80
        ld b,a
        pop af
        ; fall through

; HL = text (0 ended), B = x (Mode 0 pixel), C = line, A = ink
mn_text:
        ld (mn_ink),a
mnt_char:
        ld a,(hl)
        or a
        ret z
        inc hl
        push hl
        push bc
        sub 32
        ld l,a                  ; its glyph: nfont + (char - 32) * 4
        ld h,0
        add hl,hl
        add hl,hl
        ld de,nfont
        add hl,de
        ld e,0                  ; E = the glyph line 0-6
mnt_line:
        ld a,(hl)
        bit 0,e
        jr nz,mnt_low
        rrca                    ; (even lines: the high nibble)
        rrca
        rrca
        rrca
mnt_low:
        ld d,a
        push hl
        push bc
        ld a,c
        add a,e
        ld c,a
        bit 3,d
        call nz,mn_tpix
        inc b
        bit 2,d
        call nz,mn_tpix
        inc b
        bit 1,d
        call nz,mn_tpix
        pop bc
        pop hl
        bit 0,e
        jr z,mnt_next
        inc hl
mnt_next:
        inc e
        ld a,e
        cp 7
        jr c,mnt_line
        pop bc
        pop hl
        ld a,b
        add a,4
        ld b,a
        jr mnt_char
mn_tpix:
        ld a,(mn_ink)
        jp mn_pset

; HL = text -> A = its length
mn_len:
        push hl
        ld b,0
mnl_loop:
        ld a,(hl)
        or a
        jr z,mnl_done
        inc hl
        inc b
        jr mnl_loop
mnl_done:
        ld a,b
        pop hl
        ret

; B, C = x, y; D, E = width, height; A = ink: an outline
mn_frame:
        ld (mn_fi),a
        push bc
        push de
        ld e,1                  ; top
        call mn_rect
        pop de
        pop bc
        push bc
        push de
        ld a,c
        add a,e
        dec a
        ld c,a
        ld e,1                  ; bottom
        ld a,(mn_fi)
        call mn_rect
        pop de
        pop bc
        push bc
        push de
        ld d,1                  ; left
        ld a,(mn_fi)
        call mn_rect
        pop de
        pop bc
        ld a,b
        add a,d
        dec a
        ld b,a
        ld d,1                  ; right
        ld a,(mn_fi)
        jp mn_rect

; B, C = x, y; D, E = width, height; A = ink: a filled box
mn_rect:
        ld (mn_ri),a
        ld a,b                  ; even x and width: whole bytes (fast)
        or d
        rrca
        jr c,mnrc_row
        push hl
        push bc
        push de
        ld a,(mn_ri)            ; the byte: both pixels in the ink
        ld hl,mm_pixl
        call mn_hla
        ld c,(hl)
        ld a,(mn_ri)
        ld hl,mm_pixr
        call mn_hla
        ld a,(hl)
        or c
        ld (mn_rb),a
        pop de
        pop bc
        push bc
        push de
        srl b
        srl d
mnrf_row:
        push bc
        push de
        call mn_line
        ld a,b
        call mn_hla
        ld a,(mn_rb)
mnrf_col:
        ld (hl),a
        inc hl
        dec d
        jr nz,mnrf_col
        pop de
        pop bc
        inc c
        dec e
        jr nz,mnrf_row
        pop de
        pop bc
        pop hl
        ret
mnrc_row:
        push bc
        push de
mnrc_col:
        ld a,(mn_ri)
        call mn_pset
        inc b
        dec d
        jr nz,mnrc_col
        pop de
        pop bc
        inc c
        dec e
        jr nz,mnrc_row
        ret

; HL = a packed picture (rows, lines a row, then count / ink pairs), B, C =
; its top-left (B even), D = its width (even). Each row is unpacked into
; whole screen bytes in mn_rowbuf, then copied to its line(s).
mn_pic:
        ld a,(hl)
        ld (mnp_rows),a
        inc hl
        ld a,(hl)
        ld (mnp_lines),a
        inc hl
        ld (mnp_ptr),hl
        xor a
        ld (mnp_n),a
        srl d                   ; bytes a row
        ld a,d
        ld (mnp_w),a
        srl b                   ; the first byte along the line
        ld a,b
        ld (mnp_x0),a
mnp_row:
        ld hl,(mnp_sh)          ; this line's letter colours (the logo)
        ld a,h
        or l
        jr z,mnp_nosh
        ld a,(hl)
        ld (mnp_cl),a
        inc hl
        ld a,(hl)
        ld (mnp_cr),a
        inc hl
        ld (mnp_sh),hl
mnp_nosh:
        ld de,mn_rowbuf
        ld a,(mnp_w)
        ld b,a
mnp_byte:
        push bc
        call mnp_next           ; left pixel
        ld hl,mnp_mk            ; (the logo's letters: this line's even colour)
        cp (hl)
        jr nz,mnp_l
        ld a,(mnp_cl)
mnp_l:
        ld hl,mm_pixl
        call mn_hla
        ld c,(hl)
        call mnp_next           ; right pixel
        ld hl,mnp_mk
        cp (hl)
        jr nz,mnp_r
        ld a,(mnp_cr)
mnp_r:
        ld hl,mm_pixr
        call mn_hla
        ld a,(hl)
        or c
        ld (de),a
        inc de
        pop bc
        djnz mnp_byte
        ld a,(mnp_lines)
        ld b,a
mnp_line:
        push bc
        call mn_line
        ld a,(mnp_x0)
        call mn_hla
        ex de,hl
        ld hl,mn_rowbuf
        ld a,(mnp_w)
        ld c,a
        ld b,0
        ldir
        pop bc
        inc c
        djnz mnp_line
        ld a,(mnp_rows)
        dec a
        ld (mnp_rows),a
        jr nz,mnp_row
        ret

; -> A = the picture's next pixel's ink (changes HL)
mnp_next:
        ld a,(mnp_n)
        or a
        jr nz,mnpn_have
        ld hl,(mnp_ptr)         ; the next run: count << 4 | ink, or
        ld a,(hl)               ; ink then a count byte (16-255)
        inc hl
        push af
        and 15
        ld (mnp_ink),a
        pop af
        rrca
        rrca
        rrca
        rrca
        and 15
        jr nz,mnpn_short
        ld a,(hl)
        inc hl
mnpn_short:
        ld (mnp_ptr),hl
mnpn_have:
        dec a
        ld (mnp_n),a
        ld a,(mnp_ink)
        ret

; C = line (0-199) -> HL = its screen address at x 0
mn_line:
        push de
        ld a,c                  ; (y / 8) * 80 = (y & #F8) * 10
        and #F8
        ld l,a
        ld h,0
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        ld a,c                  ; + #C000 + (y & 7) * #800
        and 7
        add a,a
        add a,a
        add a,a
        add a,#C0
        add a,h
        ld h,a
        pop de
        ret

; B = x (0-159), C = y (0-199), A = ink: one Mode 0 pixel (all kept)
mn_pset:
        push bc
        push de
        push hl
        ld e,a                  ; E = ink
        ld a,b
        ld (mnps_x),a
        ld a,c                  ; D = #C0 + (y & 7) * 8
        and 7
        add a,a
        add a,a
        add a,a
        add a,#C0
        ld d,a
        ld a,c                  ; HL = (y / 8) * 80 = (y & #F8) * 10
        and #F8
        ld l,a
        ld h,0
        add hl,hl
        ld b,h
        ld c,l
        add hl,hl
        add hl,hl
        add hl,bc
        ld a,h
        add a,d
        ld h,a
        ld a,(mnps_x)           ; + x / 2
        srl a
        call mn_hla
        ld a,(mnps_x)           ; left or right pixel of the byte
        rrca
        push hl
        ld hl,mm_pixl
        ld d,#55                ; (keep the right one)
        jr nc,mnps_side
        ld hl,mm_pixr
        ld d,#AA                ; (keep the left one)
mnps_side:
        ld a,e
        call mn_hla
        ld e,(hl)               ; the ink's bits there
        pop hl
        ld a,(hl)
        and d
        or e
        ld (hl),a
        pop hl
        pop de
        pop bc
        ret
mnps_x:         db 0

; HL += A
mn_hla:
        add a,l
        ld l,a
        ret nc
        inc h
        ret

; ---------------------------------------------------------------------------
; Data

mn_sel:         db 0
mn_r:           db 0
mn_ry:          db 0
mn_ink:         db 0
mn_fi:          db 0
mn_ri:          db 0
mnp_rows:       db 0
mnp_lines:      db 0
mnp_w:          db 0
mnp_x0:         db 0
mnp_n:          db 0
mnp_ink:        db 0
mnp_ptr:        dw 0
mnp_sh:         dw 0
mnp_cl:         db 0
mnp_cr:         db 0
mnp_mk:         db #FF
mn_rb:          db 0
mn_rowbuf:      ds 80

mn_names:       dw mno_start, mno_load, mno_level, mno_map, mno_sound, mno_keys
mno_start:      db "START",0
mno_load:       db "LOAD",0
mno_level:      db "LEVEL",0
mno_map:        db "MAP",0
mno_sound:      db "SOUND",0
mno_keys:       db "KEYS",0
; each option's first letter in mn_lettab (0: no < >)
mn_letters:     db 0, 0, 1, 4, 5, 8
mnt_val:        db "<XXXX>",0
mnt_keys1:      db "UP/DOWN:CHOOSE  LEFT/RIGHT:CHANGE",0
mnt_keys2:      db "FIRE:START THE GAME",0
; (descriptions are two lines, each 0 ended, at most 40 letters)
mnt_later:      db "SAVING AND LOADING COME LATER",0,0
mnt_loading:    db "LOADING ...",0,0

; each option's first entry in mn_info (its setting picks the entry)
mn_base:        db 0, 1, 2, 5, 6, 9
; picture, caption, description
mn_info:        dw mn_pic_start, mnc_ready, mnd_start
                dw mn_pic_load, mnc_saved, mnd_load
                dw mn_pic_easy, mnc_easy, mnd_easy
                dw mn_pic_normal, mnc_normal, mnd_normal
                dw mn_pic_hard, mnc_hard, mnd_hard
                dw mn_pic_load, mnc_map, mnd_map   ; (MAP: mn_map_detail instead)
                dw mn_pic_snd_all, mnc_all, mnd_all
                dw mn_pic_snd_fx, mnc_fx, mnd_fx
                dw mn_pic_snd_off, mnc_off, mnd_off
                dw mn_pic_kbd, mnc_kbd, mnd_kbd
                dw mn_pic_joy, mnc_joy, mnd_joy
mnc_ready:      db "READY",0
mnc_saved:      db "SAVED GAMES",0
mnc_easy:       db "EASY",0
mnc_normal:     db "NORMAL",0
mnc_hard:       db "HARD",0
mnc_map:        db "MAP 1",0
mnc_all:        db "ALL ON",0
mnc_fx:         db "EFFECTS ONLY",0
mnc_off:        db "ALL OFF",0
mnc_kbd:        db "KEYBOARD",0
mnc_joy:        db "JOYSTICK",0
mnd_start:      db "START A GAME WITH THESE SETTINGS",0,0
mnd_load:       db "LOAD A SAVED GAME FROM THE DISC",0,0
mnd_easy:       db "TIM 'NICE BUT DIM'",0
                db "THE POSH GUY FROM THE PUB",0
mnd_normal:     db "KING SUGAR",0
                db "FOUNDER OF THE AMSTRAD EMPIRE",0
mnd_hard:       db "QUEEN CARAMEL",0
                db "SUGAR TEMPERED IN THE FIRES OF HELL",0
mnd_map:        db "WHERE YOU (BLUE) AND THE RIVAL START",0,0
mnd_all:        db "MUSIC AND SOUND EFFECTS",0,0
mnd_fx:         db "SOUND EFFECTS, NO MUSIC",0,0
mnd_off:        db "NO MUSIC, NO SOUND EFFECTS",0,0
mnd_kbd:        db "ARROWS TO MOVE, SPACE TO FIRE",0,0
mnd_joy:        db "THE JOYSTICK TO MOVE AND FIRE",0,0

        include 'data/menu_data.asm'    ; logo, pictures, palette, version
        include 'data/save_table.asm'   ; (copied to SV_TABLE: disc.asm reads it)
save_table_end:

        align 256
; the values inside < >, 4 letters each: LEVEL, MAP, SOUND, KEYS
mn_lettab:      db "????EASYNORMHARD0001ALL -FX-OFF KEYSJOY "

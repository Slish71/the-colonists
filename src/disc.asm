; =============================================================================
;  disc.asm - saving and loading games. DISC.BIN: extra RAM block 4 at #6C00,
;  above the tile graphics; run through call_disc (banksafe.asm), which puts
;  block 4 in at #4000.
;
;  The game switches the firmware off and uses its memory (#A600-#BFFF, and
;  #0038), so to use the disc the firmware is woken for a while: at start-up
;  (sv_stash) its memory is copied into block 6 (#6000, beside the road
;  paths); to save or load (sv_enter) the game's high tables and the
;  firmware's memory change places, and change back after (sv_leave). Our
;  stack and the firmware's 2K disc buffer are here in block 4. Two tiny
;  routines in low memory (far_rd / far_wr) read and write any block.
;
;  A saved game is SLOTn.SAV (n 1-4): our 12-byte header, then the regions of
;  save_table (data/save_table.asm, made by tools/save_ranges.py) packed:
;  SV_ESC, count, byte for a run (or an SV_ESC); any other byte as it is.
; =============================================================================

FW_COPY    equ #6000           ; block 6: the firmware's #A600-#BFFF
FW_COPY0   equ #7A00           ; block 6: the firmware's #0000-#003F
FW_LO       equ #A600           ; (the program may reach past here: people.asm)
FW_LEN      equ #C000-FW_LO
SV_BUF      equ #7800           ; the firmware's 2K disc buffer (to #7FFF)
SV_TABLE    equ #7A40           ; block 6: save_table (the menu puts it there)
sv_slots_txt equ SV_BUF+#700    ; (the slot list's texts, once headers are read)
LO_HELP     equ RVM_END         ; far_rd / far_wr: low memory, after the
far_rd      equ LO_HELP         ;   rival's list (C = RAM config, HL = address
far_wr      equ LO_HELP+11      ;   -> A, or A -> it; changes B and C)
SV_ESC      equ #ED             ; packing: SV_ESC, count, byte
HDR_LEN      equ 12              ; our header's bytes
NUM_SLOTS    equ 4
SV_ORANGE   equ 10
SV_YELLOW   equ 15
SV_WHITE    equ 12
SV_RED      equ 14
SV_DRED     equ 9
SV_GREY     equ 11

; -----------------------------------------------------------------------------
; Start-up (firmware still on): keep a copy of its memory in block 6
sv_stash:
        di
        ld (sv_fwsp),sp         ; (its stack: ours while the disc is used)
        call sv_helpers
        ld hl,FW_LO
        ld de,FW_COPY
        ld bc,FW_LEN
        call sv_put6
        ld hl,0
        ld de,FW_COPY0
        ld bc,#40
        call sv_put6
        ei
        ret

; HL (outside the window) -> DE (block 6), BC bytes (interrupts off)
sv_put6:
        push bc
        ld a,(hl)
        push hl
        ex de,hl
        ld c,BANK_PATHS
        call far_wr
        ex de,hl
        pop hl
        pop bc
        inc hl
        inc de
        dec bc
        ld a,b
        or c
        jr nz,sv_put6
        ret

; far_rd / far_wr into low memory
sv_helpers:
        ld hl,sv_help
        ld de,LO_HELP
        ld bc,22
        ldir
        ret
sv_help:        db #06,#7F,#ED,#49,#7E,#01,BANK_TILES,#7F,#ED,#49,#C9
                db #06,#7F,#ED,#49,#77,#01,BANK_TILES,#7F,#ED,#49,#C9

; -----------------------------------------------------------------------------
; The firmware on (its memory back, the game's into block 6) ...
sv_enter:
        di
        pop hl                  ; (who called us: in this block)
        ld (sv_sp),sp
        ld sp,sv_tstack         ; (a small stack here while memory moves)
        push hl
        ld bc,#7F00 + GA_MODE0  ; Mode 0, ROMs off (as the firmware has it) and
        out (c),c               ; the panel blank first, so its Mode 1 text
        ld bc,0*256+144         ; never shows as Mode 0 while memory moves
        ld de,160*256+56
        xor a
        call sv_rect
        call sv_helpers
        call sound_init         ; quiet
        call sv_swap
        pop hl
        ld sp,(sv_fwsp)         ; then the firmware's stack
        push hl
        im 1
        ei
        call #BB57              ; TXT VDU DISABLE: no firmware text on our screen
        ld hl,sv_c_msg          ; AMSDOS: no messages of its own
        call sv_find
        ret nc
        ld a,#FF
        jp sv_far_call

; ... and off again (the game's memory back), straight back to the game
; (jumped to: whatever is on our stack is dropped)
sv_leave:
        di
        ld sp,sv_tstack
        call sv_swap
        ld sp,(sv_sp)
        call sound_init
        ei
        ret                     ; (to call_disc)

; the firmware's memory and the game's change places
sv_swap:
        ld hl,FW_LO
        ld de,FW_COPY
        ld bc,FW_LEN
        call svs_run
        ld hl,0
        ld de,FW_COPY0
        ld bc,#40
svs_run:
        push bc
        ld a,(hl)
        ld (sv_t),a
        push hl
        ex de,hl
        ld c,BANK_PATHS
        call far_rd
        ld (sv_t2),a
        ld a,(sv_t)
        ld c,BANK_PATHS
        call far_wr
        ex de,hl
        pop hl
        ld a,(sv_t2)
        ld (hl),a
        inc hl
        inc de
        pop bc
        dec bc
        ld a,b
        or c
        jr nz,svs_run
        ret

; C = RAM config, HL = address -> A (with the firmware on: interrupts off
; while another block is in, as our stack is in this one)
sv_rd:
        di
        call far_rd
        ei
        ret
sv_wr:
        di
        call far_wr
        ei
        ret

; HL = an RSX name -> carry if found (sv_far set for sv_far_call)
sv_find:
        call #BCD4              ; KL FIND COMMAND
        ret nc
        ld (sv_far),hl
        ld a,c
        ld (sv_far+2),a
        scf
        ret
sv_far_call:
        rst #18                 ; RST 3: FAR CALL
        dw sv_far
        ret

; -----------------------------------------------------------------------------
; ESC in the game: the pause box
sv_pause:
        call sv_enter
        call sv_release
dp_box:
        ld bc,36*256+40
        ld de,88*256+66
        ld hl,svt_paused
        call sv_box
        ld hl,svt_esc_cont
        ld c,94
        ld d,80
        ld a,SV_WHITE
        call sv_ctx
        ld hl,sv_pause_list
        ld a,2
        ld (sv_nrows),a
        ld bc,40*256+56
        ld d,80
        call sv_choose          ; -> A = the row, or #FF for ESC
        or a
        jp z,sv_leave           ; CONTINUE (or ESC)
        cp #FF
        jp z,sv_leave
        call sv_slots           ; SAVE GAME
        jr dp_box

; SAVE GAME: the slots, then save in the one picked (back on ESC)
sv_slots:
        call sv_headers
        ld bc,6*256+26
        ld de,148*256+100
        ld hl,svt_which
        call sv_box
        ld hl,svt_slot_keys
        ld c,112
        ld d,80
        ld a,SV_ORANGE
        call sv_ctx
        call sv_slot_texts
        ld a,NUM_SLOTS
        ld (sv_nrows),a
        ld hl,sv_slot_list
        ld bc,10*256+46
        ld d,140
        call sv_choose
        cp #FF
        ret z
        ld (sv_slot),a
        call sv_info_of         ; already used? ask first
        ld a,(hl)
        or a
        jr z,svs_new
        ld bc,10*256+40
        ld de,140*256+44
        ld hl,svt_has
        call sv_box
        ld a,(sv_slot)
        call sv_slot_text
        ld hl,sv_line+3         ; (without its number)
        ld c,56
        ld d,80
        ld a,SV_WHITE
        call sv_ctx
        ld hl,svt_over
        ld c,70
        ld d,80
        ld a,SV_ORANGE
        call sv_ctx
        call sv_fire_esc
        jr z,sv_slots           ; ESC: the slots again
        ld a,'S'                ; the old save goes first
        call sv_set_name
        call sv_era
svs_new:
        ld a,'B'                ; (any old .BAK too)
        call sv_set_name
        call sv_era
        ; how big will it be, and is there room?
        xor a
        ld (pk_mode),a
        call sv_pack_all
        ld hl,(pk_count)
        ld de,128+1023          ; (+ AMSDOS's header), in 1K blocks
        add hl,de
        ld a,h
        srl a
        srl a
        ld (sv_need),a
        call sv_free            ; -> A = 1K blocks free (#FF: not known)
        cp #FF
        jr z,svs_write
        ld hl,sv_need
        cp (hl)
        jr nc,svs_write
        ld (sv_have),a
        ld bc,8*256+36          ; not enough room
        ld de,144*256+64
        ld hl,svt_nospace
        call sv_box
        ld hl,svt_needs
        ld de,sv_line
        call sv_copy
        ld a,(sv_need)
        call sv_num
        ld hl,svt_k_disc
        call sv_copy
        ld hl,sv_line
        ld c,52
        ld d,80
        ld a,SV_WHITE
        call sv_ctx
        ld hl,svt_has_
        ld de,sv_line
        call sv_copy
        ld a,(sv_have)
        call sv_num
        ld hl,svt_k_free
        call sv_copy
        ld hl,sv_line
        ld c,61
        ld d,80
        ld a,SV_WHITE
        call sv_ctx
        ld hl,svt_insert
        ld c,76
        ld d,80
        ld a,SV_YELLOW
        call sv_ctx
        ld hl,svt_cancel
        ld c,87
        ld d,80
        ld a,SV_ORANGE
        call sv_ctx
        call sv_fire_esc
        ret z                   ; ESC: back to the pause box
        jp sv_slots             ; FIRE: another disc, the slots again
svs_write:
        ld bc,30*256+50
        ld de,100*256+30
        ld hl,svt_saving
        call sv_box
        ld a,(sv_slot)
        add a,'1'
        ld (svt_slot_n+5),a
        ld hl,svt_slot_n
        ld c,66
        ld d,80
        ld a,SV_WHITE
        call sv_ctx
        ld a,'S'
        call sv_set_name
        ld hl,sv_name
        ld b,9
        ld de,SV_BUF
        call #BC8C              ; CAS OUT OPEN (HL -> its header)
        jr nc,svs_err
        ld a,1
        ld (pk_mode),a
        xor a
        ld (pk_err),a
        call sv_pack_all
        ld a,(pk_err)
        or a
        jr nz,svs_err_open
        call #BC8F              ; CAS OUT CLOSE
        jr nc,svs_err
        ld a,'B'                ; (no .BAK left behind)
        call sv_set_name
        call sv_era
        ld hl,svt_saved
        jp sv_msg
svs_err_open:
        call #BC92              ; CAS OUT ABANDON
svs_err:
        ld hl,svt_err_save
        jp sv_msg

; the whole save: header, then the regions packed (pk_mode 0 only counts)
sv_pack_all:
        ld hl,0
        ld (pk_count),hl
        xor a
        ld (pk_n),a
        ld a,'C'
        call pk_byte
        ld a,'O'
        call pk_byte
        ld a,'L'
        call pk_byte
        ld a,SAVE_HASH & #FF
        call pk_byte
        ld a,SAVE_HASH / 256
        call pk_byte
        ld c,BANK_NONE
        ld hl,menu_level
        call sv_rd
        call pk_byte
        ld c,BANK_NONE          ; the map (1 = MAP0001)
        ld hl,menu_map
        call sv_rd
        inc a
        call pk_byte
        ld c,BANK_RIVAL
        ld hl,play_secs
        call sv_rd
        call pk_byte
        ld c,BANK_RIVAL
        ld hl,play_secs+1
        call sv_rd
        call pk_byte
        ld c,BANK_NONE
        ld hl,num_blds
        call sv_rd
        call pk_byte
        ld c,BANK_NONE
        ld hl,knights
        call sv_rd
        call pk_byte
        xor a
        call pk_byte
        call sv_tstart
sva_region:
        call sv_entry           ; -> HL = address, BC = length (Z: the end)
        jp z,pk_flush
sva_byte:
        push bc
        push hl
        ld a,(sv_cfg)
        ld c,a
        call sv_rd
        call pk_byte
        pop hl
        pop bc
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,sva_byte
        jr sva_region

; save_table's next entry (block 6) -> sv_cfg, HL = address, BC = length;
; Z at its end
sv_tstart:                      ; the table from its start, the bar empty
        ld hl,SV_TABLE
        ld (sv_tp),hl
        ld a,33
        ld (sv_px),a
        ret
sv_entry:
        ld a,(pk_mode)          ; (not while only measuring a save)
        or a
        jr z,sve_nobar
        ld a,(sv_px)            ; the progress bar: a step a region (inside
        inc a                   ; the SAVING / LOADING box)
        ld (sv_px),a
        ld b,a
        ld c,74
        ld de,1*256+3
        ld a,SV_YELLOW
        call sv_rect
sve_nobar:
        call sv_tb
        or a
        ret z
        ld (sv_cfg),a
        call sv_tb
        ld e,a
        call sv_tb
        ld d,a
        call sv_tb
        push af
        call sv_tb
        ld b,a
        pop af
        ld c,a
        ex de,hl
        or 1                    ; (NZ)
        ret
sv_tb:
        ld hl,(sv_tp)
        ld c,BANK_PATHS
        call sv_rd
        inc hl
        ld (sv_tp),hl
        ret

; A = a byte of the save: runs of it are packed
pk_byte:
        ld b,a
        ld a,(pk_n)
        or a
        jr z,pkb_new
        ld a,(pk_v)
        cp b
        jr nz,pkb_flush
        ld a,(pk_n)
        cp 127                  ; (a run's count: 7 bits)
        jr z,pkb_flush
        inc a
        ld (pk_n),a
        ret
pkb_flush:
        push bc
        call pk_flush
        pop bc
pkb_new:
        ld a,b
        ld (pk_v),a
        ld a,1
        ld (pk_n),a
        ret
pk_flush:                       ; the run so far out
        ld a,(pk_n)
        or a
        ret z
        ld b,a
        ld a,(pk_v)
        cp #1A                  ; #1A (AMSDOS's end of file) never goes in
        jr z,pkf_1a             ; the file as it is
        cp SV_ESC
        jr z,pkf_run
        ld a,b
        cp 4
        jr nc,pkf_run
pkf_lit:
        ld a,(pk_v)
        call pk_out
        djnz pkf_lit
        jr pkf_done
pkf_run:
        ld a,b                  ; (a count of #1A: as 13 and 13)
        cp #1A
        jr nz,pkf_run1
        ld b,13
        call pkf_run1
        ld b,13
pkf_run1:
        ld a,SV_ESC             ; SV_ESC, count, byte
        call pk_out
        ld a,b
        call pk_out
        ld a,(pk_v)
        call pk_out
        jr pkf_done
pkf_1a:
        ld a,SV_ESC             ; SV_ESC, count + #80: that many #1A
        call pk_out
        ld a,b
        or #80
        call pk_out
pkf_done:
        xor a
        ld (pk_n),a
        ret
; A = a byte of the file: counted, and written if pk_mode (keeps BC DE HL)
pk_out:
        push hl
        ld hl,(pk_count)
        inc hl
        ld (pk_count),hl
        pop hl
        push af
        ld a,(pk_mode)
        or a
        jr z,pko_count
        pop af
        push bc
        push de
        push hl
        push ix
        call #BC95              ; CAS OUT CHAR
        pop ix
        pop hl
        pop de
        pop bc
        ret c
        ld a,1
        ld (pk_err),a
        ret
pko_count:
        pop af
        ret

; -----------------------------------------------------------------------------
; Start-up with a game to load (load_slot 1-4, set on the menu)
sv_load:
        call sv_enter
        ld bc,30*256+50
        ld de,100*256+30
        ld hl,svt_loading
        call sv_box
        ld c,BANK_NONE
        ld hl,load_slot
        call sv_rd
        dec a
        ld (sv_slot),a
        xor a
        ld c,BANK_NONE
        ld hl,load_slot
        call sv_wr
        ld a,'S'
        call sv_set_name
        ld hl,sv_name
        ld b,9
        ld de,SV_BUF
        call #BC77              ; CAS IN OPEN
        ld hl,svt_err_find
        jr nc,svl_msg
        xor a
        ld (pk_err),a
        ld (pk_n),a
        ld hl,sv_hdr            ; our header
        ld b,HDR_LEN
svl_hdr:
        push bc
        push hl
        call up_byte
        pop hl
        pop bc
        ld (hl),a
        inc hl
        djnz svl_hdr
        ld hl,sv_hdr
        call sv_hdr_ok          ; -> Z if ours and this layout
        ld hl,svt_err_old
        jr nz,svl_close
        call sv_tstart
svl_region:
        call sv_entry
        jr z,svl_done
svl_byte:
        push bc
        push hl
        call up_byte
        pop hl
        push hl
        ld b,a
        ld a,(sv_cfg)
        ld c,a
        ld a,b
        call sv_wr
        pop hl
        pop bc
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,svl_byte
        jr svl_region
svl_done:
        ld a,1                  ; the sprites: all drawn again
        ld c,BANK_NONE
        ld hl,all_lost
        call sv_wr
        call #BC7A              ; CAS IN CLOSE
        ld a,(pk_err)
        or a
        jp z,sv_leave
        ld hl,svt_err_load
        jr svl_msg
svl_close:
        push hl
        call #BC7A
        pop hl
svl_msg:
        jp sv_msg

; -> A = the next byte of the game, unpacked
up_byte:
        ld a,(pk_n)
        or a
        jr z,upb_read
        dec a
        ld (pk_n),a
        ld a,(pk_v)
        ret
upb_read:
        call sv_in
        cp SV_ESC
        ret nz
        call sv_in              ; count (bit 7: of #1A, no byte follows)
        ld b,#1A
        bit 7,a
        jr nz,upb_1a
        push af
        call sv_in
        ld b,a
        pop af
upb_1a:
        and #7F
        dec a
        ld (pk_n),a
        ld a,b
        ld (pk_v),a
        ret
; -> A = the file's next byte (pk_err set at its end or on an error)
sv_in:
        push bc
        push de
        push hl
        push ix
        call #BC80              ; CAS IN CHAR
        pop ix
        pop hl
        pop de
        pop bc
        ret c
        ld a,1
        ld (pk_err),a
        xor a
        ret

; HL = a header -> Z if it is ours and from this layout, else NZ (B = 2:
; ours but another layout)
sv_hdr_ok:
        ld b,0
        ld a,(hl)
        cp 'C'
        ret nz
        inc hl
        ld a,(hl)
        cp 'O'
        ret nz
        inc hl
        ld a,(hl)
        cp 'L'
        ret nz
        ld b,2
        inc hl
        ld a,(hl)
        cp SAVE_HASH & #FF
        ret nz
        inc hl
        ld a,(hl)
        cp SAVE_HASH / 256
        ret

; HL = a message (title): shown, then FIRE (or ESC) and back to the game
sv_msg:
        push hl
        ld bc,10*256+50
        ld de,140*256+34
        pop hl
        call sv_box
        ld hl,svt_fire
        ld c,70
        ld d,80
        ld a,SV_ORANGE
        call sv_ctx
        call sv_fire_esc
        jp sv_leave

; -----------------------------------------------------------------------------
; The disc

; the slots' headers -> sv_info (12 bytes each; its first byte 0 if empty)
sv_headers:
        xor a
svh_slot:
        ld (sv_slot),a
        call sv_info_of
        ld (hl),0
        ld a,'S'
        call sv_set_name
        ld hl,sv_name
        ld b,9
        ld de,SV_BUF
        call #BC77              ; CAS IN OPEN
        jr nc,svh_next
        xor a
        ld (pk_err),a
        ld (pk_n),a
        call sv_info_of
        ld b,HDR_LEN
svh_byte:
        push bc
        push hl
        call up_byte
        pop hl
        pop bc
        ld (hl),a
        inc hl
        djnz svh_byte
        call #BC7A              ; CAS IN CLOSE
        call sv_info_of
        push hl
        call sv_hdr_ok
        pop hl
        jr z,svh_ours
        ld a,b                  ; another game's file, or an old layout
        or a
        jr nz,svh_old
        ld a,'?'
svh_old:
        ld (hl),a               ; (2: an old save; '?': not ours)
        jr svh_next
svh_ours:
        ld (hl),1
svh_next:
        ld a,(sv_slot)
        inc a
        cp NUM_SLOTS
        jr nz,svh_slot
        ret

; sv_slot -> HL = its 12 bytes in sv_info
sv_info_of:
        ld a,(sv_slot)
        ld l,a
        add a,a
        add a,l
        add a,a
        add a,a
        ld hl,sv_info
        jp sv_hla

; A = 'S' (.SAV) or 'B' (.BAK): sv_name for sv_slot
sv_set_name:
        cp 'B'
        ld hl,svt_sav
        jr nz,svx_ext
        ld hl,svt_bak
svx_ext:
        ld de,sv_name+6
        ld bc,3
        ldir
        ld a,(sv_slot)
        add a,'1'
        ld (sv_name+4),a
        ret

; |ERA sv_name (nothing happens if it is not there)
sv_era:
        ld hl,sv_c_era
        call sv_find
        ret nc
        ld ix,sv_par
        ld a,1
        jp sv_far_call

; -> A = 1K blocks free on the disc in drive A (#FF if it cannot be read)
sv_free:
        ld hl,sv_c_read
        call sv_find
        ld a,#FF
        ret nc
        ld a,#C1                ; data format: the directory on track 0
        ld (svf_sec),a
        xor a
        ld (svf_trk),a
        ld a,178
        ld (svf_total),a
        call svf_read
        jr c,svf_count
        ld a,#41                ; system format: track 2
        ld (svf_sec),a
        ld a,2
        ld (svf_trk),a
        ld a,169
        ld (svf_total),a
        call svf_read
        ld a,#FF
        ret nc
svf_count:
        ld hl,SV_BUF            ; 64 entries: count the blocks they use
        ld b,64
        ld c,0
svf_entry:
        ld a,(hl)
        cp #E5
        jr z,svf_skip
        push hl
        ld de,16
        add hl,de
        ld d,16
svf_blk:
        ld a,(hl)
        or a
        jr z,svf_zero
        inc c
svf_zero:
        inc hl
        dec d
        jr nz,svf_blk
        pop hl
svf_skip:
        ld de,32
        add hl,de
        djnz svf_entry
        ld a,(svf_total)
        sub c
        ret nc
        xor a
        ret
; the directory's 4 sectors into SV_BUF -> carry if all read
svf_read:
        ld hl,SV_BUF
        ld b,4
        ld a,(svf_sec)
        ld c,a
svq_loop:
        push bc
        push hl
        ld a,(svf_trk)
        ld d,a
        ld e,0                  ; drive A
        call sv_far_call        ; BIOS READ SECTOR: HL, E, D, C
        pop hl
        pop bc
        ret nc
        inc h                   ; (512 bytes on)
        inc h
        inc c
        djnz svq_loop
        scf
        ret

; -----------------------------------------------------------------------------
; The screen (the whole of it Mode 0 while the firmware is on)

; sv_slot_list's texts for the 4 slots
sv_slot_texts:
        xor a
svy_loop:
        push af
        call sv_slot_text
        pop af
        push af
        ld l,a                  ; -> sv_slots_txt + slot * 32
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,sv_slots_txt
        add hl,de
        ex de,hl
        ld hl,sv_line
        ld bc,32
        ldir
        pop af
        inc a
        cp NUM_SLOTS
        jr nz,svy_loop
        ret

; A = slot -> sv_line: "1  NORMAL  MAP 1  1:24:10" (or EMPTY / OLD SAVE)
sv_slot_text:
        ld (sv_slot),a
        ld de,sv_line
        add a,'1'
        ld (de),a
        inc de
        ld a,' '
        ld (de),a
        inc de
        ld (de),a
        inc de
        call sv_info_of
        ld a,(hl)
        ld bc,svt_empty
        or a
        jr z,svz_say
        ld bc,svt_old
        cp 1
        jr nz,svz_say
        push hl
        ld bc,5                 ; its level
        add hl,bc
        ld a,(hl)
        cp 3
        jr c,svz_lvl
        xor a
svz_lvl:
        ld l,a
        add a,a
        add a,l
        add a,a
        add a,l                 ; x 7
        ld hl,svt_levels
        call sv_hla
        call sv_copy
        ld hl,svt_map
        call sv_copy
        pop hl
        push hl
        ld bc,6
        add hl,bc
        ld a,(hl)
        call sv_num
        ld a,' '
        ld (de),a
        inc de
        ld (de),a
        inc de
        pop hl
        ld bc,7
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call sv_time
        xor a
        ld (de),a
        ret
svz_say:
        ld h,b
        ld l,c
        jp sv_copy

; HL = seconds -> "h:mm:ss" at DE
sv_time:
        ld b,0                  ; hours
svm_h:
        push hl
        ld a,l
        sub 3600 & #FF
        ld l,a
        ld a,h
        sbc a,3600 / 256
        ld h,a
        jr c,svm_h_done
        pop af
        inc b
        jr svm_h
svm_h_done:
        pop hl
        ld a,b
        call sv_num
        ld a,':'
        ld (de),a
        inc de
        ld b,0                  ; minutes
svm_m:
        push hl
        ld a,l
        sub 60
        ld l,a
        ld a,h
        sbc a,0
        ld h,a
        jr c,svm_m_done
        pop af
        inc b
        jr svm_m
svm_m_done:
        pop hl
        ld a,b
        call sv_num2
        ld a,':'
        ld (de),a
        inc de
        ld a,l
sv_num2:                        ; A (0-99) -> 2 digits at DE
        ld b,'0'-1
svd_t:
        inc b
        sub 10
        jr nc,svd_t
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
; A (0-255) -> its digits at DE (no leading zeros)
sv_num:
        ld c,0                  ; C: a digit written yet
        ld b,100
        call svn_digit
        ld b,10
        call svn_digit
        ld c,1
        ld b,1
svn_digit:
        push af
        ld a,'0'-1
        ld (sv_t),a
        pop af
svn_sub:
        push af
        ld a,(sv_t)
        inc a
        ld (sv_t),a
        pop af
        sub b
        jr nc,svn_sub
        add a,b
        push af
        ld a,(sv_t)
        cp '0'
        jr nz,svn_put
        ld a,c
        or a
        jr z,svn_skip
        ld a,'0'
svn_put:
        ld (de),a
        inc de
        ld c,1
svn_skip:
        xor a
        ld (de),a
        pop af
        ret

; HL = text (0 ended) -> copied to DE (DE left at its 0)
sv_copy:
        ld a,(hl)
        ld (de),a
        or a
        ret z
        inc hl
        inc de
        jr sv_copy

; B, C = x, y; D, E = width, height; HL = its title: a box with a title bar
sv_box:
        push hl
        push bc
        push de
        xor a
        call sv_rect
        pop de
        pop bc
        push bc
        push de
        ld e,1                  ; its orange edge
        ld a,SV_ORANGE
        call sv_rect
        pop de
        pop bc
        push bc
        push de
        ld a,c
        add a,e
        dec a
        ld c,a
        ld e,1
        ld a,SV_ORANGE
        call sv_rect
        pop de
        pop bc
        push bc
        push de
        ld d,1
        ld a,SV_ORANGE
        call sv_rect
        pop de
        pop bc
        push bc
        push de
        ld a,b
        add a,d
        dec a
        ld b,a
        ld d,1
        ld a,SV_ORANGE
        call sv_rect
        pop de
        pop bc
        push bc
        push de
        inc b                   ; the title bar
        inc c
        dec d
        dec d
        ld e,10
        ld a,SV_DRED
        call sv_rect
        pop de
        pop bc
        ld a,d                  ; its title, centred
        srl a
        add a,b
        ld d,a
        ld a,c
        add a,3
        ld c,a
        pop hl
        ld a,SV_YELLOW
        ; fall through
; HL = text, C = line, D = its centre x, A = ink
sv_ctx:
        push af
        call sv_len
        add a,a
        neg
        add a,d
        ld b,a
        pop af
        jp sv_text

; HL = list of row texts (dw each), sv_nrows of them, B, C = first row's
; x, y (11 apart), D = width -> A = the row picked, or #FF for ESC
sv_choose:
        ld (svc_list),hl
        ld a,b
        ld (svc_x),a
        ld a,c
        ld (svc_y),a
        ld a,d
        ld (svc_w),a
        xor a
        ld (svc_sel),a
svc_draw:
        xor a
svc_row:
        ld (svc_r),a
        call svc_one
        ld a,(svc_r)
        inc a
        ld hl,sv_nrows
        cp (hl)
        jr nz,svc_row
svc_wait:
        call sv_keywait
        bit 3,a
        ld c,a
        ld a,#FF
        ret nz                  ; ESC
        bit 4,c
        jr nz,svc_fire
        ld a,(svc_sel)
        bit 0,c
        jr z,svc_down
        or a
        jr z,svc_wait
        dec a
        jr svc_set
svc_down:
        bit 1,c
        jr z,svc_wait
        inc a
        ld hl,sv_nrows
        cp (hl)
        jr nc,svc_wait
svc_set:
        ld (svc_sel),a
        jr svc_draw
svc_fire:
        call sv_release
        ld a,(svc_sel)
        ret
svc_one:                        ; row svc_r: its bar and text
        ld a,(svc_r)
        ld b,a
        add a,a
        add a,a
        add a,a
        add a,b
        add a,b
        add a,b                 ; x 11
        ld hl,svc_y
        add a,(hl)
        ld (svc_ry),a
        sub 2
        ld c,a
        ld a,(svc_x)
        ld b,a
        ld a,(svc_w)
        ld d,a
        ld e,10
        ld a,(svc_sel)
        ld hl,svc_r
        cp (hl)
        ld a,0
        jr nz,svo_bar
        ld a,SV_RED
svo_bar:
        call sv_rect
        ld a,(svc_r)
        add a,a
        ld hl,(svc_list)
        call sv_hla
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,(svc_x)
        add a,3
        ld b,a
        ld a,(svc_ry)
        ld c,a
        ld a,(svc_sel)
        ld de,svc_r
        ex de,hl
        cp (hl)
        ex de,hl
        ld a,SV_YELLOW
        jp z,sv_text
        ld a,SV_ORANGE
        jp sv_text

; keys (through the firmware): up 1, down 2, ESC 8, fire 16, newly pressed
sv_keys:
        ld e,0
        ld hl,sv_keytab
svk_loop:
        ld a,(hl)
        cp #FF
        jr z,svk_done
        inc hl
        ld d,(hl)
        inc hl
        push de
        push hl
        call #BB1E              ; KM TEST KEY
        pop hl
        pop de
        jr z,svk_loop
        ld a,e
        or d
        ld e,a
        jr svk_loop
svk_done:
        ld a,(sv_prev)
        cpl
        and e
        ld d,a
        ld a,e
        ld (sv_prev),a
        ld a,d
        ret
sv_keywait:                     ; -> A = keys newly pressed (waits for one)
        call #BD19
        call sv_keys
        or a
        jr z,sv_keywait
        ret
sv_release:                     ; wait until nothing is held
        call #BD19
        call sv_keys
        ld a,(sv_prev)
        or a
        jr nz,sv_release
        ret
sv_fire_esc:                    ; -> NZ for fire, Z for ESC
        call sv_keywait
        ld c,a
        and #18
        jr z,sv_fire_esc
        push bc
        call sv_release
        pop bc
        ld a,c
        and 16
        ret

; HL = text (0 ended), B = x, C = line, A = ink
sv_text:
        ld (sv_ink),a
svt_char:
        ld a,(hl)
        or a
        ret z
        inc hl
        push hl
        push bc
        sub 32
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld de,nfont
        add hl,de
        ld e,0
svt_line:
        ld a,(hl)
        bit 0,e
        jr nz,svt_low
        rrca
        rrca
        rrca
        rrca
svt_low:
        ld d,a
        push hl
        push bc
        ld a,c
        add a,e
        ld c,a
        bit 3,d
        call nz,sv_tpix
        inc b
        bit 2,d
        call nz,sv_tpix
        inc b
        bit 1,d
        call nz,sv_tpix
        pop bc
        pop hl
        bit 0,e
        jr z,svt_next
        inc hl
svt_next:
        inc e
        ld a,e
        cp 7
        jr c,svt_line
        pop bc
        pop hl
        ld a,b
        add a,4
        ld b,a
        jr svt_char

sv_tpix:                        ; (the ink again for each pixel: sv_pset
        ld a,(sv_ink)           ;  changes A)
        jp sv_pset

sv_len:                         ; HL = text -> A = its length
        push hl
        ld b,0
svl_loop:
        ld a,(hl)
        or a
        jr z,svl_end
        inc hl
        inc b
        jr svl_loop
svl_end:
        ld a,b
        pop hl
        ret

; B, C = x, y; D, E = width, height; A = ink: a filled box
sv_rect:
        ld (sv_ri),a
        ld a,b                  ; even x and width: whole bytes (fast)
        or d
        rrca
        jr c,svr_row
        push bc
        push de
        ld a,(sv_ri)            ; the byte: both pixels in the ink
        ld hl,mm_pixr
        call sv_hla
        ld e,(hl)
        ld a,(sv_ri)
        ld hl,mm_pixl
        call sv_hla
        ld a,(hl)
        or e
        ld (sv_rb),a
        pop de
        push de
        srl b
        srl d
svf_row:
        call sv_scr
        ld a,b
        call sv_hla
        push de
        ld a,(sv_rb)
svf_col:
        ld (hl),a
        inc hl
        dec d
        jr nz,svf_col
        pop de
        inc c
        dec e
        jr nz,svf_row
        pop de
        pop bc
        ret
svr_row:
        push bc
        push de
svr_col:
        ld a,(sv_ri)
        call sv_pset
        inc b
        dec d
        jr nz,svr_col
        pop de
        pop bc
        inc c
        dec e
        jr nz,svr_row
        ret

; C = line -> HL = its screen address at x 0 (keeps BC, DE)
sv_scr:
        push de
        ld a,c                  ; #C000 + (y & 7) * #800 + (y / 8) * 80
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

; B = x, C = y, A = ink: one Mode 0 pixel
sv_pset:
        push bc
        push de
        push hl
        ld e,a
        call sv_scr
        ld a,b
        srl a
        call sv_hla
        push hl
        ld hl,mm_pixl
        ld d,#55
        bit 0,b
        jr z,svp_side
        ld hl,mm_pixr
        ld d,#AA
svp_side:
        ld a,e
        call sv_hla
        ld e,(hl)
        pop hl
        ld a,(hl)
        and d
        or e
        ld (hl),a
        pop hl
        pop de
        pop bc
        ret

sv_hla:                         ; HL += A
        add a,l
        ld l,a
        ret nc
        inc h
        ret

; -----------------------------------------------------------------------------
; The game is over (won or lost): wake the firmware, load END.BIN into low
; memory and run it (end.asm). There is no way back.
sv_end:
        call sv_enter
        ld hl,svt_endbin
        ld b,7
        ld de,SV_BUF
        call #BC77              ; CAS IN OPEN
        jr nc,sve_reset
        ld hl,end_run
        call #BC83              ; CAS IN DIRECT
        jr nc,sve_reset
        call #BC7A
        jp end_run
sve_reset:
        rst 0
svt_endbin:     db "END.BIN"

; -----------------------------------------------------------------------------
; Data
sv_sp:          dw 0
sv_fwsp:        dw 0
sv_tp:          dw 0
sv_px:          db 0
                ds 32
sv_tstack:
sv_t:           db 0
sv_t2:          db 0
sv_far:         dw 0
                db 0
sv_cfg:         db 0
sv_slot:        db 0
sv_need:        db 0
sv_have:        db 0
sv_ink:         db 0
sv_ri:          db 0
sv_rb:          db 0
sv_prev:        db #FF
sv_nrows:       db 0
svc_list:       dw 0
svc_x:          db 0
svc_y:          db 0
svc_w:          db 0
svc_sel:        db 0
svc_r:          db 0
svc_ry:         db 0
svf_sec:        db 0
svf_trk:        db 0
svf_total:      db 0
pk_mode:        db 1            ; (1 from the start: loading shows its bar)
pk_err:         db 0
pk_n:           db 0
pk_v:           db 0
pk_count:       dw 0
sv_info:        ds HDR_LEN*NUM_SLOTS
sv_line:        ds 40
sv_hdr          equ sv_line         ; (loading uses no text lines)
sv_slot_list:   dw sv_slots_txt, sv_slots_txt+32, sv_slots_txt+64, sv_slots_txt+96
sv_pause_list:  dw svt_continue, svt_savegame
sv_name:        db "SLOT1.SAV"
sv_par:         dw sv_desc              ; |ERA's one parameter: a string
sv_desc:        db 9
                dw sv_name
sv_c_msg:       db #81                  ; BIOS SET MESSAGE
sv_c_read:      db #84                  ; BIOS READ SECTOR
sv_c_era:       db "ER","A"+#80
sv_keytab:      db 0, 1, 72, 1, 2, 2, 73, 2
                db 47, 16, 18, 16, 6, 16, 76, 16, 66, 8
                db #FF

svt_sav:        db "SAV"
svt_bak:        db "BAK"
svt_paused:     db "PAUSED",0
svt_continue:   db "CONTINUE",0
svt_savegame:   db "SAVE GAME",0
svt_esc_cont:   db "ESC:CONTINUE",0
svt_which:      db "SAVE TO WHICH SLOT?",0
svt_slot_keys:  db "FIRE:SAVE  ESC:BACK",0
svt_has:        db "SLOT IN USE",0
svt_over:       db "FIRE:SAVE OVER IT  ESC:BACK",0
svt_nospace:    db "NOT ENOUGH SPACE",0
svt_needs:      db "THIS SAVE NEEDS ",0
svt_k_disc:     db "K, THE DISC",0
svt_has_:       db "HAS ",0
svt_k_free:     db "K FREE",0
svt_insert:     db "OTHER DISC: FIRE",0
svt_cancel:     db "ESC:CANCEL",0
svt_saving:     db "SAVING",0
svt_loading:    db "LOADING",0
svt_slot_n:     db "SLOT 1 ...",0
svt_saved:      db "SAVED",0
svt_fire:       db "FIRE:CONTINUE",0
svt_err_save:   db "NOT SAVED",0
svt_err_find:   db "NOT ON THIS DISC",0
svt_err_old:    db "OLD SAVE",0
svt_err_load:   db "LOAD FAILED",0
svt_empty:      db "- EMPTY -",0
svt_old:        db "- OLD -",0
svt_levels:     db "EASY  ",0,"NORMAL",0,"HARD  ",0
svt_map:        db "  MAP ",0


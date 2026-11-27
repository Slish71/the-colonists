;=============================================================================
;  banksafe.asm - everything that must keep working while an extra 6128 RAM
;  block is switched into #4000-#7FFF: the interrupt handler (and all it
;  touches), the tile drawing that reads graphics from a bank, and the bank
;  routines themselves. Assembled at the end of the program, above #8000.
;=============================================================================

BANK_NONE   equ #C0         ; RAM config: the normal 64K
BANK_TILES  equ #C4         ; block 4 at #4000: map tile graphics
BANK_DATA   equ #C5         ; block 5 at #4000: messages, pictures, icons
BANK_PATHS  equ #C6         ; block 6 at #4000: road path points
BANK_RIVAL  equ #C7         ; block 7 at #4000: the rival's code and data
PATHS       equ #4000       ; x points: PATHS + seg*PATH_STRIDE + i,
                            ; y points MAX_SEGS*PATH_STRIDE further on

        assert $ >= #8000, "bank-safe code must sit above the #4000-#7FFF window"
banksafe_start:

; A = RAM config (#C4-#C7), HL = source, DE = destination, BC = length.
; Copies with that block switched in at #4000 (interrupts must be off).
bank_copy:
        push bc
        ld b,#7F
        out (c),a
        pop bc
        ldir
        ld bc,#7F00 + BANK_NONE
        out (c),c
        ret

; -> Z if this machine has the 6128's extra 64K. Writes a test byte into
; block 4 and checks that #4000 in the normal block 1 did not change.
check_6128:
        di
        ld hl,#4000
        ld e,(hl)               ; block 1's byte
        ld bc,#7F00 + BANK_TILES
        out (c),c
        ld a,e
        cpl
        ld (hl),a               ; goes to block 4 (or block 1 on a 464)
        ld bc,#7F00 + BANK_NONE
        out (c),c
        ld a,(hl)
        cp e
        ld (hl),e               ; put block 1 back as it was
        ei
        ret

; -----------------------------------------------------------------------------
; Interrupts: 6 per frame, one every 52 scanlines. With the standard CRTC
; setup they land on display lines 242 (in vsync), 294, 34, 86, 138, 190.
int_handler:
        push af
        push bc
        push de
        push hl
        ld b,#F5
        in a,(c)
        rra
        jr nc,int_not_vsync

        ; --- vsync interrupt: bottom border, set up the map for the next frame
        xor a
        ld (int_count),a
        ld bc,#7F00 + GA_MODE0
        out (c),c
        ld hl,map_palette+1
        call set_inks_123
        ld a,1
        ld (frame_flag),a
        call scan_keys
        call sound_update
        jr int_done

int_not_vsync:
        ld a,(int_count)
        inc a
        ld (int_count),a
        cp 4
        jr nz,int_done

        ; --- interrupt 4 (line ~138): wait for the blank gap, then panel mode
        ld hl,SPLIT_DELAY
split_wait:
        dec hl
        ld a,h
        or l
        jr nz,split_wait
        ld bc,#7F00 + GA_MODE1
        out (c),c
        ld hl,panel_palette+1
        call set_inks_123

int_done:
        pop hl
        pop de
        pop bc
        pop af
        ei
        ret

; HL -> 3 hardware colours for inks 1, 2, 3
set_inks_123:
        ld bc,#7F01
si_loop:
        out (c),c
        ld a,(hl)
        out (c),a
        inc hl
        inc c
        ld a,c
        cp 4
        jr nz,si_loop
        ret

set_full_palette:
        ld hl,map_palette
        ld bc,#7F00
sfp_loop:
        out (c),c
        ld a,(hl)
        out (c),a
        inc hl
        inc c
        ld a,c
        cp 16
        jr nz,sfp_loop
        ld c,#10                ; border
        out (c),c
        ld a,#54                ; black
        out (c),a
        ret

; -----------------------------------------------------------------------------
; Keyboard: read all 10 matrix lines into keymap (bit = 0 means pressed).
scan_keys:
        ld bc,#F40E             ; PSG register 14 (port A)
        out (c),c
        ld bc,#F6C0             ; select register
        out (c),c
        ld bc,#F600             ; inactive
        out (c),c
        ld bc,#F792             ; PPI port A = input
        out (c),c
        ld hl,keymap
        ld a,#40                ; PSG read + line 0
sk_loop:
        ld b,#F6
        out (c),a
        ld b,#F4
        in e,(c)
        ld (hl),e
        inc hl
        inc a
        cp #4A
        jr nz,sk_loop
        ld bc,#F782             ; PPI port A = output
        out (c),c
        ld bc,#F600
        out (c),c
        ret

; HL = overlay tile, DE = screen address: pixels in ink OVL_INK let the
; screen show through
draw_over:
        ld bc,#7F00 + BANK_TILES
        out (c),c
        ld a,16
do_line:
        push af
        ld b,4
do_byte:
        ld a,(hl)               ; C = mask of the overlay's own pixels
        and #AA
        cp OVL_L
        ld c,0
        jr z,do_left_clear
        ld c,#AA
do_left_clear:
        ld a,(hl)
        and #55
        cp OVL_R
        jr z,do_right_clear
        ld a,c
        or #55
        ld c,a
do_right_clear:
        ld a,(de)               ; screen ^ ((screen ^ overlay) & mask)
        xor (hl)
        and c
        ex de,hl
        xor (hl)
        ld (hl),a
        ex de,hl
        inc hl
        inc de
        djnz do_byte
        ex de,hl
        ld bc,#0800 - 4         ; back 4 bytes, down one scanline
        add hl,bc
        jr nc,do_same_row
        ld bc,#C050
        add hl,bc
do_same_row:
        ex de,hl
        pop af
        dec a
        jr nz,do_line
        jr bank_off

; HL = tile graphics, DE = screen address
draw_tile:
        ld bc,#7F00 + BANK_TILES
        out (c),c
        ld a,16
dt_line:
        ldi
        ldi
        ldi
        ldi
        ex de,hl
        ld bc,#0800 - 4         ; back 4 bytes, down one scanline
        add hl,bc
        jr nc,dt_same_row
        ld bc,#C050             ; wrapped past #FFFF: next character row
        add hl,bc
dt_same_row:
        ex de,hl
        dec a
        jr nz,dt_line
        ; fall through
bank_off:                       ; back to the normal 64K (keeps A, DE, HL)
        ld bc,#7F00 + BANK_NONE
        out (c),c
        ret


; HL = segment * PATH_STRIDE + point -> B = its x, C = the next point's x,
; D = its y, E = the next point's y (a carrier walks from one to the next)
path_pt:
        ld bc,#7F00 + BANK_PATHS
        out (c),c
        ld de,PATHS
        add hl,de
        ld d,(hl)
        inc hl
        ld e,(hl)
        push de
        ld de,MAX_SEGS*PATH_STRIDE-1
        add hl,de
        ld d,(hl)
        inc hl
        ld e,(hl)
        ld bc,#7F00 + BANK_NONE
        out (c),c
        pop bc
        ret

; A = segment, C = number of points: store the road just laid (rp_x, rp_y)
; as that segment's path
path_store:
        ld b,0
        ld (ps_n),bc
        call seg_off
        ld de,PATHS
        add hl,de
        ld (ps_dst),hl
        ex de,hl
        ld hl,rp_x
        ld a,BANK_PATHS
        call bank_copy
        ld hl,(ps_dst)
        ld de,MAX_SEGS*PATH_STRIDE
        add hl,de
        ex de,hl
        ld hl,rp_y
        ld bc,(ps_n)
        ld a,BANK_PATHS
        jp bank_copy
ps_dst:      dw 0
ps_n:        dw 0
rp_x:        ds MAX_ROAD+1,0    ; path of the road being built (kept up here
rp_y:        ds MAX_ROAD+1,0    ; so it can be copied into block 6)

; -----------------------------------------------------------------------------
; Sound: two voices on the AY chip, stepped once a frame from the vsync
; interrupt (so the player and its data must stay above #8000). Voice 0
; (channel A) plays work sounds, voice 1 (channel B) birds. An effect is a
; list of 4-byte steps, one a frame: tone period (lo, hi), flags (bit 7 tone
; on, bit 6 noise on, bits 0-4 noise period), volume; volume #FF ends it.

; A = AY register, E = value
psg_write:
        ld b,#F4
        out (c),a
        ld bc,#F6C0             ; select the register
        out (c),c
        ld bc,#F600
        out (c),c
        ld b,#F4
        out (c),e
        ld bc,#F680             ; write
        out (c),c
        ld bc,#F600
        out (c),c
        ret

; quiet: all voices off (start-up)
sound_init:
        ld hl,0
        ld (snd_ptr0),hl
        ld (snd_ptr1),hl
        ld hl,mus_mel           ; the music from its start
        ld (mus_b),hl
        ld hl,mus_bass
        ld (mus_c),hl
        xor a
        ld (mus_b+2),a
        ld (mus_c+2),a
        ld e,0
        ld a,8
        call psg_write
        ld e,0
        ld a,9
        call psg_write
        ld e,0
        ld a,10
        call psg_write
        ld e,#3F                ; no tone, no noise (port A stays an input)
        ld a,7
        jp psg_write

; once a frame, from the vsync interrupt. Channel A: sound effects (and
; birds); B and C: the music. snd_mode 0 = all, 1 = effects only, 2 = off.
sound_update:
        ld a,#3F
        ld (snd_mix),a
        ld a,(snd_mode)
        cp 2
        jr z,su_quiet
        xor a
        ld (snd_v),a
        ld hl,snd_ptr0
        call su_voice
        ld a,(snd_mode)
        or a
        jr nz,su_no_music
        ld hl,mus_b
        call mus_tick
        ld hl,mus_c
        call mus_tick
        jr su_mix
su_quiet:
        ld e,0                  ; everything off
        ld a,8
        call psg_write
su_no_music:
        ld e,0
        ld a,9
        call psg_write
        ld e,0
        ld a,10
        call psg_write
su_mix:
        ld a,(snd_mix)
        ld e,a
        ld a,7
        jp psg_write

; -----------------------------------------------------------------------------
; The music. A channel block: +0 pointer (dw), +2 frames left of the note,
; +3 its volume now, +4 the tune's start (dw), +6 full volume, +7 AY channel.
; Notes in mus_mel / mus_bass (data/music.asm): period lo, hi, frames; a
; period of 0 is a rest; frames 0 loops. Each note starts at full volume,
; fades a step every 4 frames (3 steps at most), with a frame's gap at the
; end so repeated notes are heard.
MUS_VOL_MEL equ 9           ; (the effects use up to 15)
MUS_VOL_BASS equ 8

mus_tick:
        ld (mt_blk),hl
        inc hl
        inc hl
        ld a,(hl)
        or a
        jr nz,mt_hold
        ld hl,(mt_blk)          ; the next note
        ld e,(hl)
        inc hl
        ld d,(hl)
mt_read:
        ld a,(de)
        ld c,a
        inc de
        ld a,(de)
        ld b,a
        inc de
        ld a,(de)
        inc de
        or a
        jr nz,mt_got
        ld hl,(mt_blk)          ; the end: back to the start
        ld de,4
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        jr mt_read
mt_got:
        ld hl,(mt_blk)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (hl),a               ; frames left
        inc hl                  ; (volume)
        ld a,b
        or c
        jr z,mt_rest
        push hl
        inc hl
        inc hl
        inc hl
        ld a,(hl)               ; full volume
        pop hl
        ld (hl),a
        push bc
        ld hl,(mt_blk)          ; its pitch
        ld de,7
        add hl,de
        ld a,(hl)
        add a,a
        ld (mt_reg),a
        pop bc
        push bc
        ld e,c
        call psg_write
        pop bc
        ld a,(mt_reg)
        inc a
        ld e,b
        call psg_write
        jr mt_vol
mt_rest:
        ld (hl),0
        jr mt_vol
mt_hold:
        dec (hl)
        ld a,(hl)
        inc hl                  ; (volume)
        or a
        jr nz,mt_fade
        ld (hl),0               ; the note's last frame: a gap
        jr mt_vol
mt_fade:
        and 3
        jr nz,mt_vol
        ld a,(hl)
        or a
        jr z,mt_vol             ; (a rest)
        push hl
        inc hl
        inc hl
        inc hl
        ld a,(hl)               ; full volume - 3 is the quietest it fades to
        pop hl
        sub 3
        cp (hl)
        jr nc,mt_vol
        dec (hl)
mt_vol:
        ld hl,(mt_blk)          ; its volume register (8 + channel)
        inc hl
        inc hl
        inc hl
        ld a,(hl)
        ld (mt_v),a
        ld hl,(mt_blk)
        ld de,7
        add hl,de
        ld a,(hl)
        ld (mt_ch),a
        add a,8
        push af
        ld a,(mt_v)
        ld e,a
        pop af
        call psg_write
        ld a,(mt_v)             ; sounding: its tone on in the mixer
        or a
        ret z
        ld a,(mt_ch)
        cp 1
        ld a,#FD                ; (channel B: bit 1)
        jr z,mt_mix
        ld a,#FB                ; (channel C: bit 2)
mt_mix:
        ld hl,snd_mix
        and (hl)
        ld (hl),a
        ret

mus_b:          dw mus_mel
                db 0, 0
                dw mus_mel
                db MUS_VOL_MEL, 1
mus_c:          dw mus_bass
                db 0, 0
                dw mus_bass
                db MUS_VOL_BASS, 2
mt_blk:         dw 0
mt_reg:         db 0
mt_v:           db 0
mt_ch:          db 0
snd_mode:       db 0            ; 0 all sound, 1 effects only, 2 off
        include 'data/music.asm'


; HL = a voice's pointer: play its next step (or end the effect)
su_voice:
        ld e,(hl)
        inc hl
        ld d,(hl)
        dec hl
        ld a,d
        or e
        ret z                   ; silent
        push hl
        ex de,hl
        ld c,(hl)               ; tone period
        inc hl
        ld b,(hl)
        inc hl
        ld a,(hl)
        ld (snd_nz),a
        inc hl
        ld a,(hl)
        inc hl
        cp #FF
        jr z,su_end
        ld (snd_vol),a
        ex de,hl                ; DE = next step
        pop hl
        ld (hl),e
        inc hl
        ld (hl),d
        push bc
        ld e,c                  ; tone: registers 2v, 2v+1
        ld a,(snd_v)
        add a,a
        call psg_write
        pop bc
        ld e,b
        ld a,(snd_v)
        add a,a
        inc a
        call psg_write
        ld a,(snd_vol)          ; volume: register 8+v
        ld e,a
        ld a,(snd_v)
        add a,8
        call psg_write
        ld a,(snd_v)            ; B = this voice's tone bit in the mixer
        inc a
        ld b,a
        ld a,(snd_nz)
        bit 7,a
        jr z,su_no_tone
        ld a,b
        cpl
        ld c,a
        ld a,(snd_mix)
        and c
        ld (snd_mix),a
su_no_tone:
        ld a,(snd_nz)
        bit 6,a
        ret z
        ld a,b                  ; noise bit = tone bit * 8
        add a,a
        add a,a
        add a,a
        cpl
        ld c,a
        ld a,(snd_mix)
        and c
        ld (snd_mix),a
        ld a,(snd_nz)
        and #1F
        ld e,a
        ld a,6
        jp psg_write
su_end:
        pop hl
        xor a
        ld (hl),a
        inc hl
        ld (hl),a
        ld e,0
        ld a,(snd_v)
        add a,8
        jp psg_write

; HL = effect: start it on voice 0 (work sounds; a new one cuts the old)
play_sfx:
        ld (snd_ptr0),hl
        ret

; HL = effect: start it on voice 1 (birds), unless one is still singing
play_bird:                      ; (on the effects channel, when it is free)
        push hl
        ld hl,(snd_ptr0)
        ld a,h
        or l
        pop hl
        ret nz
        ld (snd_ptr0),hl
        ret

snd_ptr0:       dw 0
snd_ptr1:       dw 0
snd_v:          db 0
snd_nz:         db 0
snd_vol:        db 0
snd_mix:        db #3F

sfx_chop:       ; an axe biting: a thud and a crack
        db #A4, #01, #C6, 15
        db #08, #02, #4A, 12
        db #00, #00, #4E, 9
        db #00, #00, #52, 5
        db #00, #00, #56, 2
        db 0, 0, 0, #FF
sfx_tap:        ; a hammer on rock: a short bright click
        db #26, #00, #C1, 12
        db #2A, #00, #80, 8
        db #2E, #00, #80, 4
        db #32, #00, #80, 1
        db 0, 0, 0, #FF
sfx_saw:        ; the saw rasping back and forth
        db #00, #00, #43, 9
        db #00, #00, #46, 7
        db #00, #00, #43, 9
        db #00, #00, #46, 7
        db #00, #00, #43, 9
        db #00, #00, #46, 7
        db #00, #00, #43, 9
        db #00, #00, #46, 7
        db #00, #00, #43, 9
        db #00, #00, #46, 7
        db #00, #00, #43, 9
        db #00, #00, #46, 7
        db #00, #00, #49, 3
        db 0, 0, 0, #FF
sfx_done:       ; "whoo-hoo": two rising swoops (a building finished, ore found)
        db #C0, #00, #80, 11
        db #B0, #00, #80, 12
        db #A0, #00, #80, 12
        db #90, #00, #80, 12
        db #80, #00, #80, 11
        db #00, #00, #00, 0
        db #00, #00, #00, 0
        db #A0, #00, #80, 12
        db #88, #00, #80, 13
        db #70, #00, #80, 13
        db #60, #00, #80, 13
        db #58, #00, #80, 12
        db #50, #00, #80, 10
        db #50, #00, #80, 7
        db #50, #00, #80, 4
        db 0, 0, 0, #FF
sfx_clang:      ; swords clashing: a bright hit with a little noise, ringing away
        db #1C, #00, #C1, 15
        db #26, #00, #80, 13
        db #1D, #00, #80, 11
        db #27, #00, #80, 9
        db #1D, #00, #80, 7
        db #27, #00, #80, 5
        db #1D, #00, #80, 3
        db 0, 0, 0, #FF
sfx_bird:       ; two quick chirps
        db #1E, #00, #80, 8
        db #1A, #00, #80, 9
        db #16, #00, #80, 7
        db #00, #00, #00, 0
        db #00, #00, #00, 0
        db #20, #00, #80, 7
        db #1B, #00, #80, 8
        db #17, #00, #80, 6
        db #14, #00, #80, 3
        db 0, 0, 0, #FF

; HL = a routine in block 7 (the rival): run it with block 7 switched in
; the menu (block 6, MENU.BIN) while the firmware is still on
call_menu:
        ld bc,#7F00 + BANK_PATHS
        out (c),c
        call menu_run
        ld bc,#7F00 + BANK_NONE
        out (c),c
        ret

; saving and loading (block 4, disc.asm): HL = the routine
call_disc:
        ld bc,#7F00 + BANK_TILES
        out (c),c
        call cr_jump
        ld bc,#7F00 + BANK_NONE
        out (c),c
        ret
; ESC on the map with nothing to cancel: the pause box (save the game)
sv_open:
        ld hl,sv_pause
        call call_disc
        jp page_close
; the game won or lost (from block 7): the end screen (disc.asm, end.asm)
end_go:
        ld hl,sv_end
        jp call_disc

call_rival:
        push bc
        ld bc,#7F00 + BANK_RIVAL
        out (c),c
        pop bc
        call cr_jump
        push af
        push bc
        ld bc,#7F00 + BANK_NONE
        out (c),c
        pop bc
        pop af
        ret
cr_jump:
        jp (hl)

; From block 7: run the game's routine at fm_target with the normal memory
; back in (A, BC, DE, HL passed both ways), then block 7 again
far_main:
        push af
        push bc
        ld bc,#7F00 + BANK_NONE
        out (c),c
        pop bc
        pop af
        call fm_jump
        push af
        push bc
        ld bc,#7F00 + BANK_RIVAL
        out (c),c
        pop bc
        pop af
        ret
fm_jump:
        push hl
        ld hl,(fm_target)
        ex (sp),hl
        ret
fm_target:   dw 0
cf_owner:    db OWN_YOU         ; whose land is_free / road_free accept

frame_flag:  db 0
int_count:   db 0
        include 'data/gen_pal.asm'  ; map_palette, panel_palette
        align 16
keymap:      ds 16,#FF          ; 10 used; aligned so keymap+line never carries
banksafe_end:

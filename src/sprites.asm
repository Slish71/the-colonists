; =============================================================================
;  sprites.asm - flicker-free sprite updates
;
;  Sprite slots: 0-31 the carrier of each road segment, 32-47 the worker of
;  each building. Instead of erasing and redrawing every sprite each frame
;  (which flickers once there are many), only sprites that changed are
;  redrawn, each erased and redrawn back to back:
;
;   1. sprites_compute (only when something may have moved): where each
;      sprite should be and which picture it shows   -> sp_vis/x/y/img/adr
;   2. a sprite is dirty if that differs from what is on screen
;                                                    -> sp_drawn/ox/oy/oimg/oadr
;   3. the map cells under dirty sprites (old and new place) and every cell
;      redrawn this frame are marked in a 20x10 grid; any other sprite
;      touching a marked cell becomes dirty too (so overlaps restore cleanly)
;   4. dirty sprites are erased in reverse order, queued map cells are
;      redrawn, and dirty sprites are drawn again in order.
;
;  All map redraws during input and game logic go through refresh_cell's
;  queue so they happen in step 4 and never paint over a sprite unnoticed.
;  A full view redraw (scrolling) sets all_lost: nothing to erase, all redrawn.
; =============================================================================

WK_SPR      equ MAX_SEGS    ; first worker slot

; HL = table -> HL = &table[spi]
at_spi:
        ld a,(spi)
        jp add_hl_a

; IX = saved background of sprite spi (car_bg + spi * 2*SPRITE_H)
sp_bg_ix:
        ld a,(spi)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de               ; *20
        ld de,car_bg
        add hl,de
        push hl
        pop ix
        ret

; HL = source table, DE = destination table: dest[spi] = source[spi]
sp_copy:
        ld a,(spi)
        call add_hl_a
        ex de,hl
        ld a,(spi)
        call add_hl_a
        ex de,hl
        ld a,(hl)
        ld (de),a
        ret

; -----------------------------------------------------------------------------
; 1. where should every sprite be, and what does it show?
sprites_compute:
        xor a
sc_loop:
        ld (spi),a
        call sprite_target
        jr c,sc_hidden
        ld (sc_img),hl
        ld (sc_adr),de
        ld hl,sp_vis
        call at_spi
        ld (hl),1
        ld hl,sp_img_l
        call at_spi
        ld a,(sc_img)
        ld (hl),a
        ld hl,sp_img_h
        call at_spi
        ld a,(sc_img+1)
        ld (hl),a
        ld hl,sp_adr_l
        call at_spi
        ld a,(sc_adr)
        ld (hl),a
        ld hl,sp_adr_h
        call at_spi
        ld a,(sc_adr+1)
        ld (hl),a
        ld hl,sp_x
        call at_spi
        ld a,(cp_xb)
        ld (hl),a
        ld hl,sp_y
        call at_spi
        ld a,(cp_line)
        ld (hl),a
        jr sc_next
sc_hidden:
        ld hl,sp_vis
        call at_spi
        ld (hl),0
sc_next:
        ld a,(spi)
        inc a
        cp MAX_SPR
        jr nz,sc_loop
        ret

; sprite spi -> HL = picture, DE = screen address; carry if not shown
sprite_target:
        ld a,(spi)
        cp WK_SPR
        jr nc,st_worker
        ld hl,num_segs
        cp (hl)
        ccf
        ret c                   ; no such road
        ld (cur_seg),a
        ld hl,seg_len
        call add_hl_a
        ld a,(hl)
        or a
        scf
        ret z                   ; removed road
        ld a,(cur_seg)          ; no carrier on it yet
        ld hl,car_state
        call add_hl_a
        ld a,(hl)
        cp CS_NONE
        ccf
        ret c
        call car_screen_pos
        ret c
        push de
        call carrier_image
        pop de
        or a
        ret
st_worker:
        sub WK_SPR
        ld hl,num_blds
        cp (hl)
        ccf
        ret c                   ; no such building
        ld (cur_bld),a
        call worker_sprite
        ret c                   ; indoors
        push hl
        call worker_pos
        pop hl
        ret

; -> HL = picture of carrier cur_seg (holding what it carries)
carrier_image:
        ld a,(cur_seg)
        ld hl,car_state
        call add_hl_a
        ld a,(hl)
        ld hl,sprites
        cp CS_DELIVER
        ret nz
        ld a,(cur_seg)
        ld hl,car_item
        call add_hl_a
        ld a,(hl)
        and GT_MASK
        ld hl,carrier_spr
        call add_hl_a
        ld a,(hl)
        jp sprite_addr

; worker cur_bld -> DE = screen address, carry if off screen
worker_pos:
        ld hl,wk_x
        call tab_cb_val
        ld (cp_x),a
        ld hl,wk_dx
        call tab_cb
        ld a,(cp_x)
        add a,(hl)
        ld (cp_x1),a
        ld hl,wk_y
        call tab_cb_val
        ld (cp_y),a
        ld hl,wk_dy
        call tab_cb
        ld a,(cp_y)
        add a,(hl)
        ld (cp_y1),a
        ld hl,wk_sub
        call tab_cb_val
        ld (cp_sub),a
        jp pos_to_screen

; -----------------------------------------------------------------------------
; Once per frame, after input and game logic
sprite_update:
        xor a
        ld (defer_cells),a      ; from here on, cell redraws happen at once
        ld a,(spr_recalc)
        or a
        call nz,sprites_compute
        xor a
        ld (spr_recalc),a
        ld hl,dgrid
        ld de,dgrid+1
        ld bc,VIEW_W*VIEW_H-1
        ld (hl),0
        ldir
        ld hl,sp_dirty
        ld de,sp_dirty+1
        ld bc,MAX_SPR-1
        ld (hl),0
        ldir
        ld a,(all_lost)
        or a
        jr nz,su_all_lost

        xor a                   ; 2. sprites that changed
su_changed:
        ld (spi),a
        call sp_changed
        call c,sp_make_dirty
        ld a,(spi)
        inc a
        cp MAX_SPR
        jr nz,su_changed
        call mark_queue_cells   ; 3. cells redrawn this frame
        call su_spread          ;    and anything touching them (twice, so
        call su_spread          ;    chains of overlaps are caught)

        ld a,MAX_SPR            ; 4. erase dirty sprites, last drawn first
su_erase:
        dec a
        ld (spi),a
        ld hl,sp_dirty
        call at_spi
        ld a,(hl)
        or a
        jr z,su_erase_next
        ld hl,sp_drawn
        call at_spi
        ld a,(hl)
        or a
        jr z,su_erase_next
        ld (hl),0
        call sp_bg_ix
        ld hl,sp_oadr_l
        call at_spi
        ld e,(hl)
        ld hl,sp_oadr_h
        call at_spi
        ld d,(hl)
        call spr_restore
su_erase_next:
        ld a,(spi)
        or a
        jr nz,su_erase
        jr su_draw

su_all_lost:                    ; the view was redrawn: every sprite is gone
        ld hl,sp_drawn
        ld b,MAX_SPR
sal_loop:
        ld (hl),0
        inc hl
        djnz sal_loop
        ld hl,sp_dirty
        ld b,MAX_SPR
sal_dirty:
        ld (hl),1
        inc hl
        djnz sal_dirty
        xor a
        ld (all_lost),a

su_draw:
        call flush_refresh
        xor a
su_draw_loop:
        ld (spi),a
        ld hl,sp_dirty
        call at_spi
        ld a,(hl)
        or a
        jr z,su_draw_next
        ld hl,sp_vis
        call at_spi
        ld a,(hl)
        or a
        jr z,su_draw_next
        call sp_bg_ix
        ld hl,sp_adr_l
        call at_spi
        ld e,(hl)
        ld hl,sp_adr_h
        call at_spi
        ld d,(hl)
        ld hl,sp_img_l
        call at_spi
        ld c,(hl)
        ld hl,sp_img_h
        call at_spi
        ld h,(hl)
        ld l,c
        push de                 ; its image is in block 5: copy it down
        ld de,SPR_BUF
        ld bc,SPRITE_H*4
        call bank_fetch         ; (-> HL = SPR_BUF)
        pop de
        call spr_draw
        ld hl,sp_drawn          ; remember what is on screen now
        call at_spi
        ld (hl),1
        ld hl,sp_adr_l
        ld de,sp_oadr_l
        call sp_copy
        ld hl,sp_adr_h
        ld de,sp_oadr_h
        call sp_copy
        ld hl,sp_img_l
        ld de,sp_oimg_l
        call sp_copy
        ld hl,sp_img_h
        ld de,sp_oimg_h
        call sp_copy
        ld hl,sp_x
        ld de,sp_ox
        call sp_copy
        ld hl,sp_y
        ld de,sp_oy
        call sp_copy
su_draw_next:
        ld a,(spi)
        inc a
        cp MAX_SPR
        jp nz,su_draw_loop
        ret

; carry set if sprite spi should look different from what is on screen
sp_changed:
        ld hl,sp_vis
        call at_spi
        ld b,(hl)
        ld hl,sp_drawn
        call at_spi
        ld a,(hl)
        cp b
        scf
        ret nz                  ; appeared or disappeared
        or a
        ret z                   ; hidden and still hidden
        ld hl,sp_adr_l
        ld de,sp_oadr_l
        call sp_same
        ret c
        ld hl,sp_adr_h
        ld de,sp_oadr_h
        call sp_same
        ret c
        ld hl,sp_img_l
        ld de,sp_oimg_l
        call sp_same
        ret c
        ld hl,sp_img_h
        ld de,sp_oimg_h
        ; fall through

; HL, DE = tables -> carry if table1[spi] differs from table2[spi]
sp_same:
        ld a,(spi)
        call add_hl_a
        ex de,hl
        ld a,(spi)
        call add_hl_a
        ld a,(de)
        cp (hl)
        scf
        ret nz
        or a
        ret

; Mark sprite spi dirty, and the cells under its old and new place
sp_make_dirty:
        ld hl,sp_dirty
        call at_spi
        ld (hl),1
        ld hl,sp_drawn
        call at_spi
        ld a,(hl)
        or a
        jr z,smd_new
        ld hl,sp_ox
        call at_spi
        ld e,(hl)
        ld hl,sp_oy
        call at_spi
        ld d,(hl)
        call grid_mark
smd_new:
        ld hl,sp_vis
        call at_spi
        ld a,(hl)
        or a
        ret z
        ld hl,sp_x
        call at_spi
        ld e,(hl)
        ld hl,sp_y
        call at_spi
        ld d,(hl)
        jp grid_mark

; Any clean sprite touching a marked cell (old or new place) becomes dirty
su_spread:
        xor a
ss_loop:
        ld (spi),a
        ld hl,sp_dirty
        call at_spi
        ld a,(hl)
        or a
        jr nz,ss_next
        ld hl,sp_drawn
        call at_spi
        ld a,(hl)
        or a
        jr z,ss_new
        ld hl,sp_ox
        call at_spi
        ld e,(hl)
        ld hl,sp_oy
        call at_spi
        ld d,(hl)
        call grid_test
        jr nz,ss_hit
ss_new:
        ld hl,sp_vis
        call at_spi
        ld a,(hl)
        or a
        jr z,ss_next
        ld hl,sp_x
        call at_spi
        ld e,(hl)
        ld hl,sp_y
        call at_spi
        ld d,(hl)
        call grid_test
        jr z,ss_next
ss_hit:
        call sp_make_dirty
ss_next:
        ld a,(spi)
        inc a
        cp MAX_SPR
        jr nz,ss_loop
        ret

; Mark the grid cells of the map cells queued for redrawing
mark_queue_cells:
        ld a,1
        ld (gm_set),a
        ld a,(rq_count)
        or a
        ret z
        ld e,0
mq_loop:
        push de
        ld a,e
        ld hl,rq_x
        call add_hl_a
        ld a,(camx)
        ld c,a
        ld a,(hl)
        sub c
        ld c,a                  ; C = view column
        ld a,e
        ld hl,rq_y
        call add_hl_a
        ld a,(camy)
        ld b,a
        ld a,(hl)
        sub b
        ld b,a                  ; B = view row
        call gc_one
        pop de
        inc e
        ld a,(rq_count)
        cp e
        jr nz,mq_loop
        ret

; E = byte column, D = scanline of a sprite: mark / test the (up to 4)
; view cells it covers. grid_test returns NZ if any is marked.
grid_mark:
        ld a,1
        ld (gm_set),a
        jr grid_cells
grid_test:
        xor a
        ld (gm_set),a
        ld (gm_hit),a
        call grid_cells
        ld a,(gm_hit)
        or a
        ret
grid_cells:
        ld a,e
        rrca
        rrca
        and #3F
        ld (gc_c1),a
        ld a,e
        inc a
        rrca
        rrca
        and #3F
        ld (gc_c2),a
        ld a,d
        rrca
        rrca
        rrca
        rrca
        and #0F
        ld (gc_r1),a
        ld a,d
        add a,SPRITE_H-1
        rrca
        rrca
        rrca
        rrca
        and #0F
        ld (gc_r2),a
        ld a,(gc_r1)
        ld b,a
        ld a,(gc_c1)
        ld c,a
        call gc_one
        ld a,(gc_c2)
        ld c,a
        call gc_one
        ld a,(gc_r2)
        ld b,a
        call gc_one
        ld a,(gc_c1)
        ld c,a
        ; fall through

; B = view row, C = view column: mark it, or note whether it is marked
gc_one:
        ld a,b
        cp VIEW_H
        ret nc
        ld a,c
        cp VIEW_W
        ret nc
        ld a,b                  ; row * 20 + column
        add a,a
        add a,a
        ld l,a
        add a,a
        add a,a
        add a,l
        add a,c
        ld hl,dgrid
        call add_hl_a
        ld a,(gm_set)
        or a
        jr z,gc_test
        ld (hl),1
        ret
gc_test:
        ld a,(hl)
        or a
        ret z
        ld (gm_hit),a
        ret

spi:         db 0
sc_img:      dw 0
sc_adr:      dw 0
gm_set:      db 0
gm_hit:      db 0
gc_c1:       db 0
gc_c2:       db 0
gc_r1:       db 0
gc_r2:       db 0
spr_recalc:  db 1
all_lost:    db 0

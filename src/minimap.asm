; =============================================================================
;  minimap.asm - drawing the minimap (block 7, called through call_rival
;  from the main loop; moved out of render.asm to save main memory). It reads
;  the map in low memory and writes the screen directly.
; =============================================================================

; every frame while it is open: the next rows
mm_tick:
        ld b,MM_ROWS
mt_loop:
        push bc
        ld a,(mm_row)
        call mm_draw_row
        ld a,(mm_row)
        inc a
        and MAP_H-1
        ld (mm_row),a
        pop bc
        djnz mt_loop
        ret

; A = world row: draw it (32 bytes, two lines)
mm_draw_row:
        ld (mr_y),a
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,map_data
        add hl,de
        xor a
        ld (mr_x),a
        ld de,mr_buf
        ld b,MAP_W/2
mr_pair:
        push bc
        call mr_cell            ; left pixel
        push hl
        ld hl,mm_pixl
        call rv_hl_a
        ld a,(hl)
        pop hl
        ld (mr_b),a
        call mr_cell            ; right pixel
        push hl
        ld hl,mm_pixr
        call rv_hl_a
        ld a,(hl)
        pop hl
        ld b,a
        ld a,(mr_b)
        or b
        ld (de),a
        inc de
        pop bc
        djnz mr_pair
        ld a,(mr_y)             ; onto the screen, twice
        add a,a
        add a,MM_TOP
        ld e,MM_COL
        call mm_line_addr
        push de
        ld hl,mr_buf
        ld bc,MAP_W/2
        ldir
        pop de
        ld hl,#0800             ; (the next line: same character row)
        add hl,de
        ex de,hl
        ld hl,mr_buf
        ld bc,MAP_W/2
        ldir
        ret

; HL = a cell's terrain byte (mr_x, mr_y) -> A = its ink; HL and mr_x move
; on one. Keeps DE.
mr_cell:
        push de
        call mr_box             ; the view's box: yellow
        ld a,15
        jr c,mc_done
        push hl
        ld de,#1000             ; a building (yours or the rival's): white
        add hl,de
        ld a,(hl)
        pop hl
        ld c,a
        cp T_HQ
        ld a,12
        jr nc,mc_done
        ld a,(hl)               ; the edge of someone's land: blue / red
        and LAND_OWNER
        jr z,mc_inside
        ld b,a
        dec hl
        ld a,(hl)
        inc hl
        and LAND_OWNER
        cp b
        jr nz,mc_edge
        inc hl
        ld a,(hl)
        dec hl
        and LAND_OWNER
        cp b
        jr nz,mc_edge
        push hl
        ld de,-MAP_W
        add hl,de
        ld a,(hl)
        pop hl
        and LAND_OWNER
        cp b
        jr nz,mc_edge
        push hl
        ld de,MAP_W
        add hl,de
        ld a,(hl)
        pop hl
        and LAND_OWNER
        cp b
        jr z,mc_inside
mc_edge:
        ld a,b
        cp OWN_YOU
        ld a,5
        jr z,mc_done
        ld a,14
        jr mc_done
mc_inside:
        ld a,c                  ; roads and flags: brown
        cp T_ROAD
        ld a,7
        jr nc,mc_done
        ld a,(hl)               ; else the ground's colour
        and LAND_TERRAIN
        push hl
        ld hl,mm_ink
        call rv_hl_a
        ld a,(hl)
        pop hl
mc_done:
        inc hl
        push af
        ld a,(mr_x)
        inc a
        ld (mr_x),a
        pop af
        pop de
        ret

; -> carry if cell (mr_x, mr_y) is on the edge of the view's box
mr_box:
        ld a,(camy)
        ld b,a
        ld a,(mr_y)
        sub b
        cp VIEW_H
        jr nc,mb_no
        ld c,a
        ld a,(camx)
        ld b,a
        ld a,(mr_x)
        sub b
        cp VIEW_W
        jr nc,mb_no
        or a
        jr z,mb_yes
        cp VIEW_W-1
        jr z,mb_yes
        ld a,c
        or a
        jr z,mb_yes
        cp VIEW_H-1
        jr z,mb_yes
mb_no:
        or a
        ret
mb_yes:
        scf
        ret

; ground colours: grass, meadow, tree, conifer, stone, water, sand, mountain,
; granite mountain, stump, sapling, rubble, foothills, mountain, field, ripe grain
mm_ink:         db 2, 3, 1, 1, 11, 4, 8, 11, 11, 7, 3, 11, 7, 12, 7, 8
mr_y:           db 0
mr_x:           db 0
mr_b:           db 0
mr_buf:         ds 32,0

; A = scanline, E = byte column -> DE = screen address (render.asm's
; line_addr, which block 7 cannot see)
mm_line_addr:
        ld l,a
        and 7
        add a,a
        add a,a
        add a,a
        add a,#C0
        ld d,a
        ld a,l
        and #F8
        ld l,a
        ld h,0
        add hl,hl
        ld b,h
        ld c,l
        add hl,hl
        add hl,hl
        add hl,bc
        ld a,e
        call rv_hl_a
        ld a,h
        add a,d
        ld h,a
        ex de,hl
        ret

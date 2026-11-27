; =============================================================================
;  render.asm - map tiles, cursor and carrier sprites
; =============================================================================

; Draw the whole view. Each cell shows its object (obj_map) if any, else terrain.
draw_view:
        ld a,(mm_on)
        or a
        ret nz
        ld a,(camy)             ; HL = map + camy*64 + camx
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,(camx)
        ld e,a
        ld d,0
        add hl,de
        ld de,map_data
        add hl,de
        ld (dv_map_row),hl
        ld hl,SCREEN
        ld (dv_scr_row),hl
        ld a,VIEW_H
dv_row:
        ld (dv_rows),a
        ld hl,(dv_map_row)
        ld (dv_map_pos),hl
        ld hl,(dv_scr_row)
        ld (dv_scr_pos),hl
        ld a,VIEW_W
dv_col:
        ld (dv_cols),a
        ld hl,(dv_map_pos)
        ld a,(hl)               ; terrain
        and LAND_TERRAIN
        ld c,a
        ld a,h                  ; object layer is 4K above the terrain
        add a,#10
        ld h,a
        ld a,(hl)
        ld (dv_tile),a
        ld hl,(dv_map_pos)
        ld (cell_map),hl
        ld de,(dv_scr_pos)
        call draw_cell_gfx
        ld hl,(dv_map_pos)
        ld de,(dv_scr_pos)
        call border_post
        ld hl,(dv_map_pos)
        inc hl
        ld (dv_map_pos),hl
        ld a,(dv_tile)          ; flags show their waiting logs
        sub T_FLAG
        cp 16
        jr nc,dv_no_goods
        ld a,(dv_cols)          ; map x = camx + VIEW_W - columns left
        ld b,a
        ld a,(camx)
        add a,VIEW_W
        sub b
        ld b,a
        ld a,(dv_rows)          ; map y = camy + VIEW_H - rows left
        ld c,a
        ld a,(camy)
        add a,VIEW_H
        sub c
        ld c,a
        ld hl,(dv_scr_pos)
        call draw_goods
dv_no_goods:
        ld hl,(dv_scr_pos)
        ld bc,4
        add hl,bc
        ld (dv_scr_pos),hl
        ld a,(dv_cols)
        dec a
        jr nz,dv_col
        ld hl,(dv_map_row)
        ld bc,MAP_W
        add hl,bc
        ld (dv_map_row),hl
        ld hl,(dv_scr_row)
        ld bc,160               ; two character rows = one tile row
        add hl,bc
        ld (dv_scr_row),hl
        ld a,(dv_rows)
        dec a
        jp nz,dv_row
        ret

; A = tile number -> HL = its graphics (changes BC)
tile_addr:
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,tile_gfx
        add hl,bc
        ret

; A = object tile (0 = none), C = terrain tile, DE = screen address.
; Roads, flags and building sites are drawn over the terrain beneath them;
; flags then get their cloth.
draw_cell_gfx:
        push af
        push de
        call dcg_base
        pop de
        pop af
        ; fall through

; A = object tile, DE = top of its cell on screen: if it carries a flag
; (a road flag, the HQ, a guard hut or tower), draw the cloth over its pole
; in the current wind frame.
draw_cloth:
        ld hl,#0800 + 2         ; road flag: line 1, bytes 2-3
        ld c,a
        sub T_FLAG
        cp 16
        jr c,dcl_land
        ld a,c
        ld hl,2                 ; HQ (top left): line 0, bytes 2-3
        cp T_HQ
        jr z,dcl_land
        ld hl,0                 ; tower (top right): line 0, bytes 0-1
        cp T_TOWER+1
        jr z,dcl_mil
        ld hl,80                ; guard hut (top right): line 8, bytes 0-1
        cp T_GUARD+1
        ret nz
dcl_mil:                        ; military: a flag only once a knight is in
        push hl
        push de
        call knight_in          ; (its colour: whose building it is)
        pop de
        pop hl
        ret nz
        jr dcl_go
dcl_land:                       ; road flags, HQs: the colour of the land
        push hl
        ld hl,(cell_map)
        ld a,(hl)
        and LAND_OWNER
        ld (kn_own),a
        pop hl
dcl_go:
        add hl,de
        ld a,e                  ; frame = (cloth_phase + column) mod 3, so
        rrca                    ; neighbours flap out of step
        rrca
        and #3F
        ld b,a
        ld a,(cloth_phase)
        add a,b
dcl_mod:
        sub 3
        jr nc,dcl_mod
        add a,3
        ld c,a                  ; x 12 bytes a frame
        add a,a
        add a,c
        add a,a
        add a,a
        ex de,hl                ; DE = screen
        push af                 ; red cloth for the rival's
        ld a,(kn_own)
        cp OWN_RIVAL
        ld hl,cloth_gfx
        jr nz,dcl_ours
        ld hl,cloth_gfx_red
dcl_ours:
        pop af
        call add_hl_a
        ld b,3
dcl_line:
        ld a,(de)               ; left byte: (screen and mask) or pixels
        and (hl)
        inc hl
        inc hl
        or (hl)
        ld (de),a
        dec hl
        inc de
        ld a,(de)               ; right byte
        and (hl)
        inc hl
        inc hl
        or (hl)
        ld (de),a
        inc hl
        dec de
        ex de,hl                ; down one scanline (stays in the character row)
        ld a,h
        add a,8
        ld h,a
        ex de,hl
        djnz dcl_line
        ret
cloth_phase:    db 0

; -> Z if the guard hut / tower drawn at cell_map has its knight
knight_in:
        ld hl,(cell_map)        ; the cell: offset into the map -> x, y (64 a row)
        ld de,-map_data
        add hl,de
        ld a,l
        and MAP_W-1
        ld b,a
        add hl,hl               ; (offset * 4) / 256 = offset / 64
        add hl,hl
        ld c,h
        push bc
        call find_bld_at
        pop bc
        jr c,mg_no
        ld hl,wk_state
        call add_hl_a
        ld a,OWN_YOU            ; (yours: blue)
        ld (kn_own),a
        ld a,(hl)
        cp MIL_GUARDED
        ret
kn_own:         db OWN_YOU      ; whose flag is being drawn
mg_no:
        ld a,(RVM_N)            ; the rival's: manned (RVM_T bit 7)?
        or a
        jr z,mgn_no
        ld e,a
        ld hl,RVM_X
mgn_loop:
        ld a,(hl)               ; (B, C is its top-right cell)
        inc a
        cp b
        jr nz,mgn_next
        push hl
        ld a,RVM_MAX
        call add_hl_a
        ld a,(hl)
        cp c
        jr nz,mgn_pop
        ld a,RVM_MAX
        call add_hl_a
        ld a,(hl)
        pop hl
        and #80
        xor #80
        ret nz
        ld a,OWN_RIVAL          ; (the rival's: red)
        ld (kn_own),a
        xor a
        ret
mgn_pop:
        pop hl
mgn_next:
        inc hl
        dec e
        jr nz,mgn_loop
mgn_no:
        or 1                    ; (NZ)
        ret

dcg_base:
        push af                 ; water shows the current wave frame
        ld a,c
        cp T_WATER
        jr nz,dcg_rock
        ld a,(wave_tile)
        ld c,a
        jr dcg_land
dcg_rock:
        cp T_GRANITE            ; granite under a mountain: drawn as plain
        jr nz,dcg_rock2         ; mountain (tile 8 is the granite sign)
        ld c,T_MOUNTAIN
        jr dcg_land
dcg_rock2:                      ; rock and rubble on foothills: drawn on
        cp T_ROCK               ; foothill ground (cell_map = its terrain byte)
        jr z,dcg_hill
        cp T_RUBBLE
        jr nz,dcg_land
dcg_hill:
        push hl                 ; (bit 6: it stands on foothill ground)
        ld hl,(cell_map)
        bit 6,(hl)
        pop hl
        jr z,dcg_land
        ld a,c
        cp T_ROCK
        ld c,T_ROCK_H
        jr z,dcg_land
        ld c,T_RUBBLE_H
dcg_land:
        pop af
        or a
        jr z,dcg_terrain
        call is_overlay
        jr nc,dcg_plain
        push af
        push de
        ld a,c
        call tile_addr
        call draw_tile
        pop de
        pop af
        cp T_SIGN+4             ; (the granite sign's picture: tile 8)
        jr nz,dcg_over
        ld a,T_GRANITE
dcg_over:
        call tile_addr
        jp draw_over
dcg_terrain:
        ld a,c
dcg_plain:
        call tile_addr
        jp draw_tile

; -----------------------------------------------------------------------------
; Animation

WAVE_FRAMES equ 10          ; frames between wave steps
WAVE_CELLS  equ 10          ; view cells looked at per frame (180 in 18 frames)

; Every frame: step the waves now and then, and queue the next few water
; cells of the view for redrawing (the view is swept a few cells at a time,
; so the waves roll down the screen rather than all jumping at once).
water_tick:
        ld hl,wv_timer
        dec (hl)
        jr nz,wv_cells
        ld (hl),WAVE_FRAMES
        ld a,(wave_phase)
        inc a
        and 3
        ld (wave_phase),a
        ld b,T_WATER            ; frame 0 is the terrain tile itself
        jr z,wv_have
        add a,T_WAVE-1
        ld b,a
wv_have:
        ld a,b
        ld (wave_tile),a
wv_cells:
        ld a,WAVE_CELLS
        ld (wv_n),a
wv_loop:
        ld a,(wv_col)
        ld hl,camx
        add a,(hl)
        ld b,a
        ld a,(wv_row)
        ld hl,camy
        add a,(hl)
        ld c,a
        call obj_ptr
        ld a,(hl)
        ld e,a
        sub T_FLAG              ; a flag waving?
        cp 16
        jr c,wv_redraw
        ld a,e
        cp T_HQ
        jr z,wv_redraw
        cp T_GUARD+1
        jr z,wv_redraw
        cp T_TOWER+1
        jr z,wv_redraw
        or a
        jr nz,wv_next
        call terrain_ptr        ; open water
        ld a,(hl)
        and LAND_TERRAIN
        cp T_WATER
        jr nz,wv_next
wv_redraw:
        call refresh_cell       ; (queued: drawn at the start of next frame)
wv_next:
        ld hl,wv_col
        inc (hl)
        ld a,(hl)
        cp VIEW_W
        jr c,wv_count
        ld (hl),0
        ld hl,wv_row
        inc (hl)
        ld a,(hl)
        cp VIEW_H
        jr c,wv_count
        ld (hl),0
        ld a,(cloth_phase)      ; a whole sweep: the flags' next frame
        inc a
        cp 3
        jr c,wv_phase
        xor a
wv_phase:
        ld (cloth_phase),a
wv_count:
        ld hl,wv_n
        dec (hl)
        jr nz,wv_loop
        ret

; Every 16 frames: a working mill turns its sails, a working bakery puffs
; smoke; idle ones show their plain tiles.
anim_buildings:
        ld a,(anim_flip)
        xor 1
        ld (anim_flip),a
        ld a,(num_blds)
        or a
        ret z
        ld b,a
        ld c,0
an_loop:
        push bc
        ld a,c
        ld (cur_bld),a
        ld hl,bld_state
        call add_hl_a
        ld a,(hl)
        cp 1
        jp nz,an_next           ; (sites, demolished, geologists)
        ld hl,bld_type
        call tab_c_val
        cp B_MILL
        jp z,an_mill
        cp B_SAWMILL
        jr z,an_saw
        cp B_SMELTER
        jp z,an_smelt
        cp B_GSMELTER
        jp z,an_smelt
        push af
        call mine_kind
        pop bc
        jr nz,an_mine
        ld a,b
        cp B_BAKERY
        jp nz,an_next
        call an_working         ; bakery: its top-right tile
        ld d,T_BAKERY+1
        jr nz,an_bakery
        ld a,(anim_flip)
        add a,T_SMOKE
        ld d,a
an_bakery:
        call an_corner
        inc b
        call obj_ptr
        ld a,(hl)
        cp d
        jp z,an_next
        ld (hl),d
        call refresh_cell
        jr an_next
an_saw:
        call an_working         ; a working sawmill on screen rasps away
        jr nz,an_saw_quiet      ; (every other step: 12 frames on, 20 off)
        ld a,(anim_flip)
        or a
        jr z,an_saw_quiet
        call an_corner
        call in_view
        jr c,an_saw_quiet
        ld hl,sfx_saw
        call play_sfx
an_saw_quiet:
        call an_working         ; sawmill: the blade (bottom-left tile)
        ld d,T_SAWMILL+2
        jr nz,an_saw_set
        ld a,(anim_flip)
        or a
        jr z,an_saw_set
        ld d,T_SAW_B
an_saw_set:
        call an_corner
        inc c
        jr an_one
an_mine:
        ld a,b                  ; mine: the winding wheel (top two tiles)
        ld hl,type_tile
        call add_hl_a
        ld d,(hl)
        call an_working
        jr nz,an_mine_set
        ld a,(anim_flip)
        or a
        jr z,an_mine_set
        ld d,T_MINE_B
an_mine_set:
        call an_corner
        call an_one_keep
        inc b
        inc d
        ; fall through
an_one:                         ; cell B, C shows tile D (if it doesn't yet)
        call obj_ptr
        ld a,(hl)
        cp d
        jr z,an_next
        ld (hl),d
        call refresh_cell
        jr an_next
an_one_keep:                    ; the same, as a subroutine (keeps BC, D)
        call obj_ptr
        ld a,(hl)
        cp d
        ret z
        ld (hl),d
        jp refresh_cell
an_mill:
        call an_working         ; mill: all four tiles
        ld d,T_MILL
        jr nz,an_mill_set
        ld a,(anim_flip)
        or a
        jr z,an_mill_set
        ld d,T_MILL_B
an_mill_set:
        call an_corner
        call obj_ptr
        ld a,(hl)
        cp d
        call nz,set_bld_tiles   ; (redraws the four cells)
an_next:
        pop bc
        inc c
        dec b
        jp nz,an_loop
        ret

an_smelt:                       ; smelters: chimney smoke, the fire flares
        ld e,T_SMELT_HOT
        cp B_SMELTER
        jr z,an_sm_kind
        ld e,T_GSMELT_HOT
an_sm_kind:
        ld hl,type_tile
        call add_hl_a
        ld d,(hl)               ; D = its top-left tile
        ld a,e
        ld (an_hot),a
        call an_working
        jr z,an_sm_on
        call an_corner          ; idle: its plain tiles
        inc b
        inc d
        call an_one_keep        ; top right
        dec b
        inc c
        inc d                   ; bottom left
        jp an_one
an_sm_on:
        call an_corner
        ld a,(anim_flip)        ; top right: the smoke, two frames
        add a,T_SMELT_SMOKE
        push de
        ld d,a
        inc b
        call an_one_keep
        pop de
        dec b
        inc c
        inc d                   ; bottom left: plain / flaring in turn
        inc d
        ld a,(anim_flip)
        or a
        jp z,an_one
        ld a,(an_hot)
        ld d,a
        jp an_one
an_hot:         db 0

; -> Z if building cur_bld is at work (a processor's worker state 1)
an_working:
        ld hl,wk_state
        call tab_cb_val
        cp 1
        ret

; -> B, C = top-left cell of building cur_bld. Keeps D.
an_corner:
        ld hl,bld_x
        call tab_cb
        ld b,(hl)
        ld hl,bld_y
        call tab_cb
        ld c,(hl)
        ret

wave_tile:      db T_WATER
wave_phase:     db 0
wv_timer:       db WAVE_FRAMES
wv_col:         db 0
wv_row:         db 0
wv_n:           db 0
anim_flip:      db 0

; HL = terrain byte of a cell, DE = its screen address: on someone's land
; next to land that is not theirs (and with no building on it), a border
; post - blue for you, red for the rival.
border_post:
        ld a,(hl)
        and LAND_OWNER
        ret z                   ; nobody's
        ld (bp_own),a
        push hl
        ld bc,#1000             ; no post on a building
        add hl,bc
        ld a,(hl)
        pop hl
        cp T_HQ
        ret nc
        dec hl                  ; west
        call bp_other
        jr c,bp_draw
        inc hl                  ; east
        inc hl
        call bp_other
        jr c,bp_draw
        ld bc,-MAP_W-1          ; north
        add hl,bc
        call bp_other
        jr c,bp_draw
        ld bc,MAP_W*2           ; south
        add hl,bc
        call bp_other
        ret nc
bp_draw:
        ld a,(bp_own)
        cp OWN_YOU
        ld a,T_POST
        jr z,bp_tile
        ld a,T_POST_R
bp_tile:
        call tile_addr
        jp draw_over
bp_other:                       ; carry if the byte at HL is someone else's
        ld a,(hl)               ; land (or nobody's)
        and LAND_OWNER
        push hl
        ld hl,bp_own
        cp (hl)
        pop hl
        ret z
        scf
        ret
bp_own:         db 0

dcl_map:        dw 0
cell_map:       dw 0            ; terrain byte of the cell being drawn

; A = tile -> carry if it is drawn over the terrain (road, flag, site).
; Keeps A.
is_overlay:
        cp T_ROAD
        jr c,io_no
        cp T_FLAG+16
        ret c
        cp T_SITE
        jr c,io_no
        cp T_SITE+4
        ret c
        cp T_SIGN
        jr c,io_no
        cp T_SIGN+5             ; (+4: granite)
        ret
io_no:
        or a
        ret

; B = x, C = y -> HL = obj_map cell. Preserves BC, DE.
obj_ptr:
        push de
        ld l,c
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,l
        or b
        ld l,a
        ld de,obj_map
        add hl,de
        pop de
        ret

; B = x, C = y -> A = tile shown there (object, else terrain). Preserves BC, DE.
cell_tile:
        call obj_ptr
        ld a,(hl)
        or a
        ret nz
        push de
        ld de,#F000             ; obj_map - 4096 = map_data
        add hl,de
        pop de
        ld a,(hl)
        and LAND_TERRAIN
        ret

; Redraw map cell B = x, C = y if it is in view. Preserves BC.
draw_cell:
        ld a,(mm_on)            ; (not while the minimap covers the map)
        or a
        ret nz
        push bc
        ld a,(camx)
        ld e,a
        ld a,b
        sub e
        jr c,dc_out
        cp VIEW_W
        jr nc,dc_out
        ld d,a                  ; D = column in view
        ld a,(camy)
        ld e,a
        ld a,c
        sub e
        jr c,dc_out
        cp VIEW_H
        jr nc,dc_out
        ld e,a                  ; E = row in view
        call view_to_scr        ; DE = screen address
        pop bc
        push bc
        push de
        call obj_ptr
        ld a,(hl)               ; object (0 = none)
        ld (dcl_tile),a
        ld de,#F000             ; obj_map - 4096 = map_data
        add hl,de
        ld (dcl_map),hl
        ld (cell_map),hl
        ld a,(hl)               ; terrain
        and LAND_TERRAIN
        ld c,a
        ld a,(dcl_tile)         ; A = the object again
        pop de
        push de
        call draw_cell_gfx
        pop de
        push de
        ld hl,(dcl_map)
        call border_post
        pop hl                  ; HL = top of the tile on screen
        pop bc
        push bc
        ld a,(dcl_tile)
        sub T_FLAG
        cp 16
        call c,draw_goods
dc_out:
        pop bc
        ret

; Redraw cell B, C and put the cursor back if it is there. Preserves BC.
; While defer_cells is set (during the game logic, when the sprites are on
; screen) the cell is queued and redrawn at the start of the next frame.
refresh_cell:
        ld a,(defer_cells)
        or a
        jr z,rc_now
        ld a,(rq_count)
        cp RQ_MAX
        jr nc,rc_now            ; queue full: draw now (may clip a sprite)
        ld hl,rq_x
        call add_hl_a
        ld (hl),b
        ld a,(rq_count)
        ld hl,rq_y
        call add_hl_a
        ld (hl),c
        ld hl,rq_count
        inc (hl)
        ret
rc_now:
        call draw_cell
        ; fall through

; B, C = a cell just drawn: put back the part of the cursor frame on it
; (placing a building: corners round its 2x2, a box on its flag cell).
; Preserves BC.
cursor_cell:
        ld a,(mm_on)
        or a
        ret nz
        ld a,(curx)
        ld d,a
        ld a,b
        sub d
        ld d,a                  ; D = dx from the cursor
        ld a,(cury)
        ld e,a
        ld a,c
        sub e
        ld e,a                  ; E = dy
        ld a,(place_type)
        or a
        jr nz,cc_place
        ld a,d
        or e
        ret nz
        ld a,15                 ; the plain cursor: all four corners
        jr cc_draw
cc_place:
        ld a,d
        cp 2
        ret nc
        ld a,e
        cp 3
        ret nc
        add a,a
        add a,d
        ld hl,cc_parts
        call add_hl_a
        ld a,(hl)
        or a
        ret z
cc_draw:
        ld (cc_bits),a
        push bc
        ld a,(camx)             ; on screen?
        ld e,a
        ld a,b
        sub e
        jr c,cc_out
        cp VIEW_W
        jr nc,cc_out
        ld d,a
        ld a,(camy)
        ld e,a
        ld a,c
        sub e
        jr c,cc_out
        cp VIEW_H
        jr nc,cc_out
        ld e,a
        call view_to_scr
        call draw_cursor_de
cc_out:
        pop bc
        ret
; corners by (dy, dx): 1 top left, 2 top right, 4 bottom left, 8 bottom right
cc_parts:       db 1,2, 4,8, 0,15
cc_bits:        db 0
cc_row:         db 0
place_type:     db 0            ; building being placed (0: none)

; A = flag index: redraw its cell (e.g. after its log count changed)
refresh_flag:
        ld e,a
        ld hl,flag_x
        call add_hl_a
        ld b,(hl)
        ld a,e
        ld hl,flag_y
        call add_hl_a
        ld c,(hl)
        jp refresh_cell

; Flag at cell B, C whose tile top is at HL: draw one line per waiting good
; (brown log or pale plank), stacked up from the bottom-left. Preserves BC.
draw_goods:
        push hl
        call find_flag
        pop hl
        ret c
        ld (dgo_f),a
        push hl
        ld hl,flag_goods
        call add_hl_a
        ld a,(hl)
        pop hl
        or a
        ret z
        push bc
        ld b,a
        ld de,80 + 7*#800       ; line 15 of the tile
        add hl,de
        push hl
        ld a,(dgo_f)
        call pile_ptr
        ex de,hl                ; DE = the pile
        pop hl
dg_loop:
        ld a,(de)
        inc de
        and GT_MASK             ; goods type (drop any site address)
        push de
        push hl
        ld hl,goods_b0          ; its two pile bytes
        call add_hl_a
        ld e,(hl)
        ld a,goods_b1-goods_b0
        call add_hl_a
        ld d,(hl)
        pop hl
        ld (hl),e
        inc hl
        ld (hl),d
        pop de
dg_next:
        dec hl
        ld a,h                  ; up one scanline
        sub 8
        ld h,a
        djnz dg_loop
        pop bc
        ret

; D = view column, E = view row -> DE = screen address (changes BC, HL)
view_to_scr:
        ld l,e
        ld h,0
        add hl,hl               ; *32
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld b,h
        ld c,l
        add hl,hl               ; *128
        add hl,hl
        add hl,bc               ; *160
        ld a,d
        add a,a
        add a,a
        ld c,a
        ld b,0
        add hl,bc
        ld bc,SCREEN
        add hl,bc
        ex de,hl
        ret

; -> DE = screen address of the cursor's tile
cursor_scr:
        ld a,(camx)
        ld b,a
        ld a,(curx)
        sub b
        ld d,a
        ld a,(camy)
        ld b,a
        ld a,(cury)
        sub b
        ld e,a
        jp view_to_scr

; Queue a redraw of the cursor's cell. The flush redraws the tile and, if
; the cursor is still there, the cursor frame on top; if it has moved, the
; plain tile (so this both erases the old cursor and draws the new one).
erase_cursor:
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        ld a,(place_type)
        or a
        jp z,refresh_cell
        call refresh_cell       ; placing: the 2x2 and the flag cell too
        inc b
        call refresh_cell
        inc c
        call refresh_cell
        dec b
        call refresh_cell
        inc b
        inc c
        jp refresh_cell

; OR a bright-yellow (ink 15) bracket frame over the cursor tile
draw_cursor:
        ld a,(mm_on)
        or a
        ret nz
        call cursor_scr
        ld a,15
        ld (cc_bits),a
        ; fall through

; DE = top of a cell on screen: OR on the corners of the cursor frame that
; cc_bits asks for
draw_cursor_de:
        ld hl,cursor_mask
        ld c,16
dcu_line:
        ld a,c                  ; top half (lines 0-7) or bottom half?
        cp 9
        ld a,(cc_bits)
        jr nc,dcu_top
        rrca
        rrca
dcu_top:
        ld (cc_row),a           ; bit 0: left corner, bit 1: right corner
        ld b,4
dcu_byte:
        ld a,b
        cp 3
        ld a,(cc_row)
        jr nc,dcu_left
        rrca
dcu_left:
        and 1
        jr z,dcu_skip
        ld a,(de)
        or (hl)
        ld (de),a
dcu_skip:
        inc hl
        inc de
        djnz dcu_byte
        ex de,hl
        push bc
        ld bc,#0800 - 4
        add hl,bc
        jr nc,dcu_same_row
        ld bc,#C050
        add hl,bc
dcu_same_row:
        pop bc
        ex de,hl
        dec c
        jr nz,dcu_line
        ret

; Mode 0: left pixel bits = #AA, right pixel bits = #55 (ink 15 sets all 4)
cursor_mask:
        db #FF,#AA,#55,#FF
        db #AA,#00,#00,#55
        db #AA,#00,#00,#55
        ds 4*10,0
        db #AA,#00,#00,#55
        db #AA,#00,#00,#55
        db #FF,#AA,#55,#FF

; -----------------------------------------------------------------------------
; Sprites: 2 bytes (4 Mode 0 pixels) wide, SPRITE_H lines, stored as
; (mask, data) byte pairs. The background underneath is saved so it can be
; put back before anything else changes the screen.

; A = scanline (0-199), E = byte column -> DE = screen address
line_addr:
        ld l,a
        and 7
        add a,a
        add a,a
        add a,a
        add a,#C0
        ld d,a                  ; #C0 + (line & 7) * 8
        ld a,l
        and #F8                 ; (line / 8) * 8
        ld l,a
        ld h,0
        add hl,hl               ; *2
        ld b,h
        ld c,l
        add hl,hl               ; *8
        add hl,hl
        add hl,bc               ; *10 -> (line / 8) * 80
        ld a,e
        call add_hl_a
        ld a,h
        add a,d
        ld h,a
        ex de,hl
        ret

; HL = sprite, DE = screen, IX = 2*SPRITE_H byte save buffer
spr_draw:
        ld b,SPRITE_H
sd_line:
        ld a,(de)
        ld (ix+0),a
        and (hl)
        inc hl
        or (hl)
        inc hl
        ld (de),a
        inc de
        ld a,(de)
        ld (ix+1),a
        and (hl)
        inc hl
        or (hl)
        inc hl
        ld (de),a
        dec de
        inc ix
        inc ix
        ld a,d
        add a,8
        ld d,a
        jr nc,sd_next
        ld a,e
        add a,#50
        ld e,a
        ld a,d
        adc a,#C0
        ld d,a
sd_next:
        djnz sd_line
        ret

; DE = screen, IX = save buffer written by spr_draw
spr_restore:
        ld b,SPRITE_H
sr_line:
        ld a,(ix+0)
        ld (de),a
        inc de
        ld a,(ix+1)
        ld (de),a
        dec de
        inc ix
        inc ix
        ld a,d
        add a,8
        ld d,a
        jr nc,sr_next
        ld a,e
        add a,#50
        ld e,a
        ld a,d
        adc a,#C0
        ld d,a
sr_next:
        djnz sr_line
        ret

; Screen address of carrier cur_seg -> DE, carry set if not fully on the map view.
; car_pos counts quarter-tiles along the path: point = pos/4, step = pos%4.
car_screen_pos:
        ld a,(cur_seg)
        ld hl,car_pos
        call add_hl_a
        ld a,(hl)
        ld c,a
        and 3
        ld (cp_sub),a
        ld a,c
        rrca
        rrca
        and #3F
        ld c,a                  ; C = path point index
        ld a,(cur_seg)
        ld l,a
        ld h,0
        add hl,hl               ; *32 (PATH_STRIDE)
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,c
        call add_hl_a
        call path_pt            ; this point and the next, from block 6
        ld a,b
        ld (cp_x),a
        ld a,c
        ld (cp_x1),a
        ld a,d
        ld (cp_y),a
        ld a,e
        ld (cp_y1),a
        ; fall through

; Sprite standing at tile (cp_x, cp_y), cp_sub quarter-steps of the way to
; (cp_x1, cp_y1) -> DE = screen address, carry set if not fully in view.
pos_to_screen:
        ; --- byte column: (x - camx)*4 + 1, nudged towards the next point
        ld a,(camx)
        ld b,a
        ld a,(cp_x)
        sub b
        inc a
        cp VIEW_W+2             ; column must be -1..20
        ccf
        ret c
        dec a
        add a,a
        add a,a
        inc a
        ld e,a
        ld a,(cp_sub)
        or a
        jr z,csp_x_done
        ld b,a
        ld a,(cp_x1)
        ld c,a
        ld a,(cp_x)
        cp c
        jr z,csp_x_done
        jr c,csp_x_plus
        ld a,e
        sub b
        ld e,a
        jr csp_x_done
csp_x_plus:
        ld a,e
        add a,b
        ld e,a
csp_x_done:
        ld a,e
        cp 79                   ; both bytes must be on screen
        ccf
        ret c

        ; --- scanline + 32: (y - camy + 1)*16 + 18, nudged by 4 lines per step
        ld a,(camy)
        ld b,a
        ld a,(cp_y)
        sub b
        inc a
        cp VIEW_H+2             ; row must be -1..VIEW_H
        ccf
        ret c
        add a,a
        add a,a
        add a,a
        add a,a
        add a,18
        ld d,a
        ld a,(cp_sub)
        or a
        jr z,csp_y_done
        add a,a
        add a,a
        ld b,a
        ld a,(cp_y1)
        ld c,a
        ld a,(cp_y)
        cp c
        jr z,csp_y_done
        jr c,csp_y_plus
        ld a,d
        sub b
        ld d,a
        jr csp_y_done
csp_y_plus:
        ld a,d
        add a,b
        ld d,a
csp_y_done:
        ld a,d
        sub 32
        ret c                   ; above the view
        cp VIEW_H*16 - SPRITE_H + 1
        ccf
        ret c                   ; would run into the gap/panel
        ld (cp_line),a          ; (for the sprite manager's overlap checks)
        push af
        ld a,e
        ld (cp_xb),a
        pop af
        call line_addr
        or a                    ; clear carry: visible
        ret

; -> HL = sprite for worker cur_bld, carry set if indoors / not a walker.
; Each kind of worker has 4 sprites: out, work up, work down, back.
worker_sprite:
        ld hl,bld_state         ; building sites: the builder
        call tab_cb_val
        cp ST_WALK              ; a settler (as a carrier) or a knight
        jr nz,wsp_not_walker    ; walking out
        ld hl,bld_input
        call tab_cb_val
        or a
        ld a,SPR_CARRIER
        jr z,wsp_walker
        ld a,(hl)
        cp WALK_KHOME           ; (a soldier walking back from his post)
        ld a,SPR_KNIGHT
        jr z,wsp_walker
        ld a,(hl)
        cp WALK_HOME            ; (settlers walking home or to work)
        ld a,SPR_CARRIER
        jr nc,wsp_walker
        ld a,(hl)
        cp WALK_ATTACK
        ld a,SPR_KNIGHT
        jr c,wsp_walker
        ld hl,c8_sprite         ; attackers, defenders (block 7)
        call call_rival
wsp_walker:
        call sprite_addr
        or a
        ret
wsp_not_walker:
        cp 2                    ; a free record: nobody to draw
        scf
        ret z
        ld c,SPR_BUILD_OUT
        or a
        jr z,wsp_have_base
        ld hl,bld_type
        call tab_cb_val
        ld hl,spr_base
        call add_hl_a
        ld a,(hl)
        cp #FF
        scf
        ret z                   ; HQ, processors: nobody outside
        ld c,a
wsp_have_base:
        ld hl,wk_state
        call tab_cb_val
        or a                    ; WS_HOME: indoors
        scf
        ret z
        cp WS_OUT
        jr z,wsp_have           ; +0
        cp WS_CHOP
        jr z,wsp_work
        ; back or waiting: +3 when holding something (and always for
        ; builders and foresters, whose +3 is their empty-handed sprite)
        ld a,c
        cp SPR_BUILD_OUT
        jr z,wsp_back
        cp SPR_FOR_OUT
        jr z,wsp_back
        ld hl,wk_carry
        call tab_cb_val
        or a
        jr z,wsp_have
wsp_back:
        inc c
        inc c
        inc c
        jr wsp_have
wsp_work:
        inc c
        ld hl,wk_timer          ; swing every 4 ticks: +1 / +2
        call tab_cb_val
        and 4
        jr z,wsp_have
        inc c
wsp_have:
        ld a,c
        call sprite_addr
        or a
        ret

; A = sprite number -> HL = its data (sprites + A * 40)
sprite_addr:
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        ld de,sprites
        add hl,de
        ret

; sprite numbers in sprites.bin (see all_sprites in tools/gen.py)
SPR_CARRIER       equ 0
SPR_WOOD_OUT      equ 3         ; each worker: out, work up, work down, back
SPR_FOR_OUT       equ 7
SPR_BUILD_OUT     equ 11
SPR_QUARRY_OUT    equ 16
SPR_FISH_OUT      equ 20
SPR_FARM_OUT      equ 24
SPR_KNIGHT        equ 35
SPR_GEO_OUT       equ 43
SPR_FIGHT         equ 52        ; blue up, down; red up, down
SPR_DEAD          equ 56        ; fallen: blue, red

; worker sprite set per building type (#FF = no walker)
spr_base:    db #FF, SPR_WOOD_OUT, #FF, SPR_FOR_OUT, SPR_QUARRY_OUT
             db SPR_FISH_OUT, SPR_FARM_OUT, #FF, #FF, #FF
             db #FF, #FF, SPR_GEO_OUT   ; guard hut, tower; the geologist
             db #FF, #FF               ; iron mine, gold mine
             db #FF, #FF, #FF, #FF, #FF ; smelters, smiths, pig farm
             db #FF, #FF               ; butcher, stone mine
             db #FF, #FF               ; storehouse, training ground
; carrier sprite per goods type: none, log, plank, stone, fish, grain,
; flour, bread, coal
carrier_spr: db 0, 1, 2, 15, 28, 29, 30, 31, 32, 33, 34, 36, 37  ; - .. gold bar
             db 39, 41, 40, 42                                    ; sword, shield, meat, pig
             db 38, 38, 38, 38, 38, 38, 38, 38, 38                ; the tools
             db 38, 39                                            ; staff, helm

; Redraw the cells queued by refresh_cell during the last game tick
flush_refresh:
        ld a,(rq_count)
        or a
        ret z
        ld e,0
fr_loop:
        push de
        ld a,e
        ld hl,rq_x
        call add_hl_a
        ld b,(hl)
        ld a,e
        ld hl,rq_y
        call add_hl_a
        ld c,(hl)
        call rc_now
        pop de
        inc e
        ld a,(rq_count)
        cp e
        jr nz,fr_loop
        xor a
        ld (rq_count),a
        ret

RQ_MAX      equ 64
defer_cells: db 0
rq_count:    db 0
rq_x        equ #0040           ; (low memory, free below the panel buffers)
rq_y        equ rq_x + RQ_MAX

; render work variables
dcl_tile:    db 0
dgo_f:       db 0
dv_tile:     db 0
dv_map_row:  dw 0
dv_map_pos:  dw 0
dv_scr_row:  dw 0
dv_scr_pos:  dw 0
dv_rows:     db 0
dv_cols:     db 0
cp_sub:      db 0
cp_x:        db 0
cp_x1:       db 0
cp_y:        db 0
cp_y1:       db 0
cp_xb:       db 0
cp_line:     db 0

; -----------------------------------------------------------------------------
; The minimap (M): the whole 64 x 64 world in the map area, one Mode 0 pixel
; by two lines a cell (square on screen), 64 x 128 pixels, centred. The game
; keeps running; two rows are redrawn every frame (the whole world in about
; 0.6 s), so new buildings and borders show as they happen. The yellow box
; is the part of the world the map shows; arrows move it, fire / ESC / M go
; back there.
MM_TOP      equ 8           ; first screen line
MM_COL      equ 24          ; first byte column
MM_ROWS     equ 2           ; world rows redrawn a frame

; M pressed (just now)? -> carry
mm_key:
        ld a,(keymap+4)         ; line 4, bit 6: M
        and #40
        ld b,a
        ld a,(mm_prev)
        ld c,a
        ld a,b
        ld (mm_prev),a
        or a
        jr nz,mk_no             ; not pressed
        ld a,c
        or a
        jr z,mk_no              ; still held from before
        scf
        ret
mk_no:
        or a
        ret

; S pressed (just now)? -> carry
snd_key:
        ld a,(keymap+7)         ; line 7, bit 4: S
        and #10
        ld b,a
        ld a,(snd_prev)
        ld c,a
        ld a,b
        ld (snd_prev),a
        or a
        jr nz,sk_no
        ld a,c
        or a
        jr z,sk_no
        scf
        ret
sk_no:
        or a
        ret
snd_prev:       db #10

; all sound -> effects only -> off -> all sound
snd_cycle:
        ld a,(snd_mode)
        inc a
        cp 3
        jr c,sc_have
        xor a
sc_have:
        ld (snd_mode),a
        ld hl,msg_snd_all
        or a
        jr z,sc_say
        ld hl,msg_snd_fx
        dec a
        jr z,sc_say
        ld hl,msg_snd_off
sc_say:
        jp set_message

mm_open:
        ld a,1
        ld (mm_on),a
        xor a
        ld (mm_row),a
        ld (rq_count),a
        ld hl,SCREEN            ; clear the map area (lines 0-143)
        ld b,8
mmo_clear:
        push bc
        push hl
        ld d,h
        ld e,l
        inc de
        ld (hl),0
        ld bc,VIEW_H*2*80-1
        ldir
        pop hl
        ld bc,#0800
        add hl,bc
        pop bc
        djnz mmo_clear
        ld hl,msg_minimap
        jp set_message

mm_close:
        xor a
        ld (mm_on),a
        ld (rq_count),a
        ld a,(camx)             ; the cursor to the middle of the view
        add a,VIEW_W/2
        ld (curx),a
        ld a,(camy)
        add a,VIEW_H/2
        ld (cury),a
        call draw_view
        ld a,1
        ld (all_lost),a
        ld (spr_recalc),a
        ld (info_dirty),a
        call tools_msg_clear
        jp erase_cursor

; while it is open: the keys
mm_input:
        call mm_key
        jr c,mm_close
        call read_actions
        and #18                 ; fire or ESC
        jr nz,mm_close
        call get_dir            ; D = dx, E = dy
        ld a,d
        or e
        jr nz,mi_dir
        ld (repeat_cnt),a
        ret
mi_dir:
        ld a,(repeat_cnt)
        or a
        jr z,mi_go
        dec a
        ld (repeat_cnt),a
        ret
mi_go:
        ld a,REPEAT_FRAMES
        ld (repeat_cnt),a
        ld a,(camx)             ; two cells a step
        add a,d
        add a,d
        ld b,MAP_W-VIEW_W
        call mi_clamp
        ld (camx),a
        ld a,(camy)
        add a,e
        add a,e
        ld b,MAP_H-VIEW_H
        call mi_clamp
        ld (camy),a
        ret
mi_clamp:                       ; A = position (may have gone below 0), B = most
        bit 7,a
        jr z,mic_pos
        xor a
        ret
mic_pos:
        cp b
        ret c
        ld a,b
        ret

mm_prev:        db #40

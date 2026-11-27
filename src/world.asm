; =============================================================================
;  world.asm - flags, buildings, road building, routing and carriers
;
;  Objects on the map live in obj_map (one byte per cell, 0 = none). The byte
;  is the tile to show: T_ROAD+mask, T_FLAG+mask (mask: 1 N, 2 E, 4 S, 8 W),
;  or a building quarter.
;
;  Each road segment joins two flags and has exactly one carrier. Goods at a
;  flag follow flag_route (the segment leading towards the HQ, flag 0).
; =============================================================================

G_LOG       equ 1           ; goods types (bits 0-4 of a goods byte;
G_PLANK     equ 2           ; bits 5-7 = 1 + building-site slot for
G_STONE     equ 3           ; materials addressed to a site, or TAG_HQ)
GT_MASK     equ #1F         ; the type bits of a goods byte
TAG_ONE     equ 32          ; a goods byte >= this is addressed somewhere
MAX_SITES   equ 6           ; building sites under construction at once
TAG_HQ      equ 7           ; tag: overflow bound for the HQ store
        assert MAX_SITES < TAG_HQ, "site tags would clash with TAG_HQ"
BUILD_TICKS equ 50          ; 2 s of hammering per plank or stone
SAW_CAP     equ 4           ; logs a sawmill can hold
SAW_TICKS   equ 100         ; 4 s per plank
FOREST_R    equ 4           ; how far a forester walks to plant
MAX_SAPS    equ 48
SAP_GROW    equ 125         ; x 16 frames = 40 s to grow into a tree

G_FISH      equ 4
G_GRAIN     equ 5
G_FLOUR     equ 6
G_BREAD     equ 7
G_COAL      equ 8
G_IRON      equ 9           ; iron ore
G_GOLD      equ 10          ; gold ore
G_IRONBAR   equ 11
G_GOLDBAR   equ 12
G_SWORD     equ 13
G_SHIELD    equ 14
G_MEAT      equ 15
G_PIG       equ 16
G_SHOVEL    equ 17          ; the nine tools, in this order
G_HAMMER    equ 18
G_AXE       equ 19
G_SAW       equ 20
G_PICK      equ 21
G_ROD       equ 22
G_SCYTHE    equ 23
G_CLEAVER   equ 24
G_PLIERS    equ 25
G_STAFF     equ 26          ; made by toolmakers (TOOLS page), used by footmen
G_HELM      equ 27          ; made by weaponsmiths, used by paladins
P_MADE      equ #FF         ; type_out: the product varies (see pv_product)
NUM_NETS    equ 10          ; consumer networks: who uses which goods
NET_SAW     equ 0           ; sawmills take logs
NET_MILL    equ 1           ; mills and pig farms take grain
NET_BAKERY  equ 2           ; bakeries take flour
NET_MINE    equ 3           ; mines take fish, bread and meat
NET_COAL    equ 4           ; smelters and weaponsmiths take coal
NET_IRONORE equ 5           ; smelters take iron ore
NET_GOLDORE equ 6           ; gold smelters take gold ore
NET_IRON    equ 7           ; toolmakers and weaponsmiths take iron bars
NET_PLANKS  equ 8           ; toolmakers take planks
NET_PIGS    equ 9           ; butchers take pigs
PROC_CAP    equ 4           ; inputs a processing building can hold
PROC_REOPEN equ PROC_CAP-2  ; once full, it asks for more only when down to this
TOOL_ENOUGH equ 3           ; toolmakers stop a tool at this many (stored or coming)
BAR_ENOUGH  equ 10          ; smelters stop at this many bars in the HQ store
IDLE_ENOUGH equ 4           ; wk_idle of a processor paused for that
IDLE_FULL   equ 5           ; wk_idle: paused, its good is full in the store
STORE_BASE  equ 20          ; the HQ holds this many of each good,
STORE_EACH  equ 20          ; each finished storehouse this many more
FISH_R      equ 6           ; how far fishers and farmers walk
FARM_R      equ 4           ; around the farm building itself

CS_IDLE     equ 0
CS_FETCH    equ 1           ; walking to an end flag to pick up a log
CS_DELIVER  equ 2           ; carrying a log to the other end
CS_NONE     equ 3           ; a new road waiting for a settler to carry on it
CS_COMING   equ 4           ; ... and one is walking out from the HQ

; Terrain flag bits (terrain_flags in data/gen.asm)
TF_BUILD    equ 1           ; ordinary buildings
TF_ROAD     equ 2           ; roads and flags
TF_MINE     equ 4           ; mines
TF_PLANT    equ 8           ; saplings and fields

; B = x, C = y, A = TF_* mask -> carry clear if the cell has no object and
; its terrain allows that use. Preserves BC.
cell_free:
        ld (cf_mask),a
        ld a,b
        cp MAP_W
        ccf
        ret c
        ld a,c
        cp MAP_H
        ccf
        ret c
        call obj_ptr
        ld a,(hl)
        or a
        jr z,cf_empty
        sub T_SIGN              ; a geologist's sign may be built over
        cp 5
        ccf
        ret c
cf_empty:
        push de
        ld de,#F000             ; obj_map - 4096 = map_data
        add hl,de
        pop de
        ld a,(hl)               ; only on the land of cf_owner (you, unless
        and LAND_OWNER          ; the rival is looking)
        push hl
        ld hl,cf_owner
        cp (hl)
        pop hl
        scf
        ret nz
        ld a,(hl)
        and LAND_TERRAIN
        ld hl,terrain_flags
        call add_hl_a
        ld a,(cf_mask)
        and (hl)
        scf
        ret z
        or a                    ; clear carry: free
        ret

is_free:                        ; room for an ordinary building
        ld a,TF_BUILD
        jr cell_free
road_free:                      ; room for a road or a flag
        ld a,TF_ROAD
        jr cell_free

; The terrain map byte: bits 0-3 terrain (LAND_TERRAIN), bits 4-5 who owns
; the cell (LAND_OWNER: 0 nobody, OWN_YOU, later a rival), bits 6-7 what
; lies under a mountain (LAND_DEPOSIT, see the geologist).
LAND_TERRAIN equ #0F
LAND_OWNER  equ #30
LAND_DEPOSIT equ #C0
OWN_YOU     equ #10
OWN_RIVAL   equ #20
HQ_LAND     equ 9           ; radius of the land the HQ claims

; HL = terrain byte, A = new terrain: keeps its owner and deposit bits.
; Changes A.
put_terrain:
        push de
        ld e,a
        ld a,(hl)
        and #F0
        or e
        ld (hl),a
        pop de
        ret

; -> A = who owns the cursor's cell (0, OWN_YOU, OWN_RIVAL). Keeps DE.
cursor_owner:
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        push hl
        call terrain_ptr
        ld a,(hl)
        pop hl
        and LAND_OWNER
        ret

; B = x, C = y -> carry set if that cell is not your land. Preserves BC, DE.
not_yours:
        push hl
        call terrain_ptr
        ld a,(hl)
        pop hl
        and LAND_OWNER
        cp OWN_YOU
        ret z                   ; (carry clear)
        scf
        ret

; B, C = the centre of a building: the corner its 2x2 cells share, given as
; the cell to its lower right (building x+1, y+1). D = radius, E = owner
; bits: the cells within that circle that belong to nobody become E's.
; Distances run from that corner to the middle of each cell, in half cells
; (so the circle sits evenly round the building).
claim_land:
        ld a,e
        ld (cl_owner),a
        ld a,d
        ld (cl_r),a
        ld l,a                  ; 4 * (r*r + r): r*r + r (a rounder edge than
        call sq_hl              ; r*r), in half cells
        ld a,(cl_r)
        ld e,a
        ld d,0
        add hl,de
        add hl,hl
        add hl,hl
        ld (cl_r2),hl
        ld a,b
        ld (cl_cx),a
        ld a,c
        ld (cl_cy),a
        ld a,(cl_r)             ; dy from -r to +r
        neg
        ld (cl_dy),a
cl_row:
        ld a,(cl_r)
        neg
        ld (cl_dx),a
cl_col:
        ld a,(cl_cx)            ; the cell, if it is on the map
        ld hl,cl_dx
        add a,(hl)
        cp MAP_W
        jr nc,cl_next
        ld b,a
        ld a,(cl_cy)
        ld hl,cl_dy
        add a,(hl)
        cp MAP_H
        jr nc,cl_next
        ld c,a
        ld a,(cl_dx)            ; (2dx+1)^2 + (2dy+1)^2 <= 4 * (r*r + r) ?
        add a,a
        inc a
        call abs_a
        ld l,a
        call sq_hl
        push hl
        ld a,(cl_dy)
        add a,a
        inc a
        call abs_a
        ld l,a
        call sq_hl
        pop de
        add hl,de
        ld de,(cl_r2)
        or a
        sbc hl,de
        jr z,cl_in
        jr nc,cl_next
cl_in:
        call terrain_ptr
        ld a,(hl)
        and LAND_OWNER
        jr nz,cl_next           ; somebody has it already
        ld a,(cl_owner)
        or (hl)
        ld (hl),a
cl_next:
        ld hl,cl_dx
        inc (hl)
        ld a,(cl_r)
        sub (hl)
        jp p,cl_col             ; until dx > r
        ld hl,cl_dy
        inc (hl)
        ld a,(cl_r)
        sub (hl)
        jp p,cl_row
        ret

; -----------------------------------------------------------------------------
; Borders by strength. A cell goes to the claim that is strongest there:
; the smallest (distance / strength), within that claim's radius. Guard hut
; strength 1, tower 3, headquarters 5 (and a headquarters always keeps the
; land within HQ_CORE of it). Distances are from a building's middle (the
; corner its 2x2 cells share) to the middle of the cell, in half cells.
; Claims: your headquarters and manned guard huts / towers, the rival's
; headquarters (its military buildings join in a later step).
HQ_CORE     equ 4
S2_GUARD    equ 1           ; strength squared
S2_TOWER    equ 9
S2_HQ       equ 25

; B, C = middle of a building just manned (its x+1, y+1), D = its radius:
; share out the cells within reach of it again.
share_land:
        ld a,b
        ld (sl_cx),a
        ld a,c
        ld (sl_cy),a
        ld a,d
        ld (sl_r),a
        neg
        ld (sl_dy),a
sl_row:
        ld a,(sl_r)
        neg
        ld (sl_dx),a
sl_col:
        ld a,(sl_cx)
        ld hl,sl_dx
        add a,(hl)
        cp MAP_W
        jr nc,sl_next
        ld (sl_x),a
        ld a,(sl_cy)
        ld hl,sl_dy
        add a,(hl)
        cp MAP_H
        jr nc,sl_next
        ld (sl_y),a
        call sl_cell
sl_next:
        ld hl,sl_dx
        inc (hl)
        ld a,(sl_r)
        sub (hl)
        jp p,sl_col
        ld hl,sl_dy
        inc (hl)
        ld a,(sl_r)
        sub (hl)
        jp p,sl_row
        ret

; cell (sl_x, sl_y): find the strongest claim and give it the cell
sl_cell:
        xor a
        ld (sb_own),a
        ld (sb_force),a
        ld a,(num_blds)         ; your headquarters and manned military
        or a
        jr z,slc_rival
        ld b,a
        ld c,0
slc_loop:
        push bc
        call slc_yours
        pop bc
        ld a,(sb_force)
        or a
        jr nz,slc_set
        inc c
        djnz slc_loop
slc_rival:
        ld hl,(rhq_y)           ; the rival's headquarters (L = y, H = x)
        inc h
        inc l
        ld a,h
        ld h,l
        ld l,a
        ld (ts_x),hl            ; (ts_x, then ts_y)
        ld a,OWN_RIVAL
        ld (ts_own),a
        call ts_hq
        call sl_try
        ld a,(RVM_N)            ; and its guard huts and towers
        or a
        jr z,slc_set
        ld b,a
        ld c,0
slr_loop:
        push bc
        call slr_one
        pop bc
        inc c
        djnz slr_loop
slc_set:
        ld a,(sl_x)             ; the cell's owner bits
        ld b,a
        ld a,(sl_y)
        ld c,a
        call terrain_ptr
        ld a,(hl)
        and #FF-LAND_OWNER
        ld b,a
        ld a,(sb_own)
        or b
        ld (hl),a
        ret

; the rival's guard hut / tower C (RVM): try its claim
slr_one:
        ld hl,RVM_X
        call tab_c_val
        inc a
        ld (ts_x),a
        ld hl,RVM_Y
        call tab_c_val
        inc a
        ld (ts_y),a
        ld a,OWN_RIVAL
        ld (ts_own),a
        ld hl,RVM_T
        call tab_c_val
        and #7F
        ret z                   ; (gone)
        jr sy_kind

; Through far_main from block 7: A = guard hut / tower, B, C = its top-left
; (already in RVM): share out the land round it and redraw
rv_mil_claim:
        ld d,GUARD_LAND
        cp B_TOWER
        jr nz,rmc_r
        ld d,TOWER_LAND
rmc_r:
        inc b
        inc c
        call share_land
        jp mc_draw

; building C: if it is your headquarters or a manned guard hut / tower, try
; its claim
slc_yours:
        ld hl,bld_state
        call tab_c_val
        cp 1
        ret nz
        ld hl,bld_type
        call tab_c_val
        or a
        jr z,sy_hq              ; B_HQ
        call is_military
        ret nz
        ld (ts_type),a
        ld hl,wk_state
        call tab_c_val
        cp MIL_GUARDED
        ret nz                  ; no knight in it yet
        call ts_at
        ld a,(ts_type)
sy_kind:
        cp B_TOWER
        jr z,sy_tower
        ld hl,4*(GUARD_LAND*GUARD_LAND+GUARD_LAND)
        ld a,S2_GUARD
        jr sy_set
sy_tower:
        ld hl,4*(TOWER_LAND*TOWER_LAND+TOWER_LAND)
        ld a,S2_TOWER
sy_set:
        ld (ts_r2),hl
        ld (ts_s2),a
        xor a
        ld (ts_core),a
        jp sl_try
sy_hq:
        call ts_at
        call ts_hq
        jp sl_try
ts_at:                          ; building C's middle, yours
        ld hl,bld_x
        call tab_c_val
        inc a
        ld (ts_x),a
        ld hl,bld_y
        call tab_c_val
        inc a
        ld (ts_y),a
        ld a,OWN_YOU
        ld (ts_own),a
        ret
ts_hq:                          ; a headquarters' reach and strength
        ld hl,4*(HQ_LAND*HQ_LAND+HQ_LAND)
        ld (ts_r2),hl
        ld a,S2_HQ
        ld (ts_s2),a
        ld a,1
        ld (ts_core),a
        ret

; the claim in ts_*: is it the strongest yet for cell (sl_x, sl_y)?
sl_try:
        ld a,(sl_x)             ; DX = 2x+1 - 2*ts_x (half cells)
        add a,a
        inc a
        ld hl,ts_x
        sub (hl)
        sub (hl)
        call abs_a
        cp 2*TOWER_LAND+2       ; (far outside every reach: skip)
        ret nc
        ld l,a
        call sq_hl
        push hl
        ld a,(sl_y)
        add a,a
        inc a
        ld hl,ts_y
        sub (hl)
        sub (hl)
        call abs_a
        cp 2*TOWER_LAND+2
        jr nc,st_far
        ld l,a
        call sq_hl
        pop de
        add hl,de               ; HL = distance squared
        ld (ts_d2),hl
        ex de,hl
        ld hl,(ts_r2)
        or a
        sbc hl,de
        ret c                   ; outside its reach
        ld a,(ts_core)          ; a headquarters' core is always its own
        or a
        jr z,st_compare
        ld hl,4*(HQ_CORE*HQ_CORE+HQ_CORE)
        or a
        sbc hl,de
        jr c,st_compare
        ld a,1
        ld (sb_force),a
        jr st_take
st_compare:
        ld a,(sb_own)
        or a
        jr z,st_take            ; the first claim on it
        ld hl,(ts_d2)           ; d2 * best_s2 < best_d2 * s2 ?
        ld a,(sb_s2)
        call mul_hl_a
        push hl
        ld hl,(sb_d2)
        ld a,(ts_s2)
        call mul_hl_a
        pop de
        or a
        sbc hl,de               ; best_d2*s2 - d2*best_s2
        ret c
        ret z                   ; (a tie keeps the earlier claim)
st_take:
        ld a,(ts_own)
        ld (sb_own),a
        ld hl,(ts_d2)
        ld (sb_d2),hl
        ld a,(ts_s2)
        ld (sb_s2),a
        ret
st_far:
        pop hl
        ret

; HL = HL * A (A small: up to 25). Keeps BC.
mul_hl_a:
        ex de,hl
        ld hl,0
        or a
        ret z
mha_loop:
        add hl,de
        dec a
        jr nz,mha_loop
        ret

sl_cx:          db 0
sl_cy:          db 0
sl_r:           db 0
sl_dx:          db 0
sl_dy:          db 0
sl_x:           db 0
sl_y:           db 0
sb_own:         db 0
sb_force:       db 0
sb_s2:          db 0
sb_d2:          dw 0
ts_x:           db 0
ts_y:           db 0
ts_own:         db 0
ts_type:        db 0
ts_core:        db 0
ts_s2:          db 0
ts_r2:          dw 0
ts_d2:          dw 0

; L = 0-15 -> HL = L*L. Keeps BC.
sq_hl:
        ld a,l
        ld e,l
        ld d,0
        ld hl,0
        or a
        ret z
sq_loop:
        add hl,de
        dec a
        jr nz,sq_loop
        ret

cl_owner:       db 0
cl_r:           db 0
cl_r2:          dw 0
cl_cx:          db 0
cl_cy:          db 0
cl_dx:          db 0
cl_dy:          db 0

; B = x, C = y -> HL = the terrain byte of that cell. Preserves BC, DE.
terrain_ptr:
        call obj_ptr
        push de
        ld de,#F000
        add hl,de
        pop de
        ret

; B = x, C = y -> A = flag index (carry clear), or carry set if none there.
; Preserves BC.
find_flag:
        ld a,(num_flags)
        or a
        scf
        ret z
        ld e,a
        ld d,0
ff_loop:
        ld a,d
        ld hl,flag_x
        call add_hl_a
        ld a,(hl)
        cp b
        jr nz,ff_next
        ld a,d
        ld hl,flag_y
        call add_hl_a
        ld a,(hl)
        cp c
        jr nz,ff_next
        ld a,d
        or a
        ret
ff_next:
        inc d
        dec e
        jr nz,ff_loop
        scf
        ret

; B = x, C = y -> new flag record, A = index (carry set if full). Preserves BC.
add_flag:
        ld a,(num_flags)        ; a removed flag's record first
        or a
        jr z,afl_append
        ld e,a
        ld d,0
afl_find:
        ld a,d
        ld hl,flag_x
        call add_hl_a
        ld a,(hl)
        cp #F0
        jr z,afl_slot
        inc d
        dec e
        jr nz,afl_find
afl_append:
        ld a,(num_flags)
        cp MAX_FLAGS
        ccf
        ret c
        ld d,a
        inc a
        ld (num_flags),a
afl_slot:
        ld a,d
        ld e,a
        ld hl,flag_x
        call add_hl_a
        ld (hl),b
        ld a,e
        ld hl,flag_y
        call add_hl_a
        ld (hl),c
        ld a,e
        ld hl,flag_goods
        call add_hl_a
        ld (hl),0
        ld a,e
        or a
        ret

; Place a 2x2 building at B = x, C = y: D = first tile, E = type,
; ab_flag = index of the flag at (x+1, y+2), which must already exist.
place_building:
        ld a,b
        ld (pb_x),a
        ld a,c
        ld (pb_y),a
        ld a,d
        ld (pb_tile),a
        ld a,e
        ld (pb_type),a
        call obj_ptr
        ld a,(pb_tile)
        ld (hl),a               ; top left
        inc hl
        inc a
        ld (hl),a               ; top right
        inc a
        ld de,MAP_W-1
        add hl,de
        ld (hl),a               ; bottom left
        inc hl
        inc a
        ld (hl),a               ; bottom right
        push bc                 ; the flag gets a north link up to the door
        inc b
        inc c
        inc c
        call obj_ptr
        ld a,(hl)
        or 1
        ld (hl),a
        pop bc
        call refresh_cell
        inc b
        call refresh_cell
        inc c
        call refresh_cell
        dec b
        call refresh_cell
        inc b
        inc c
        call refresh_cell
        ld a,(pb_idx)           ; record to fill in
        ld e,a
        ld hl,bld_type
        call add_hl_a
        ld a,(pb_type)
        ld (hl),a
        ld a,e
        ld hl,bld_flag
        call add_hl_a
        ld a,(ab_flag)
        ld (hl),a
        ld a,e                  ; worker starts indoors, heads out shortly
        ld hl,wk_state
        call add_hl_a
        ld (hl),WS_HOME
        ld a,e
        ld hl,wk_idle
        call add_hl_a
        ld (hl),0
        ld a,e
        ld hl,wk_timer
        call add_hl_a
        ld (hl),25
        ld a,e
        ld hl,wk_drawn
        call add_hl_a
        ld (hl),0
        ld a,e
        ld hl,bld_input
        call add_hl_a
        ld (hl),0
        ld a,e                  ; (a reused record: nothing left in his hands -
        ld hl,wk_carry          ; a soldier's rank there became phantom goods)
        call add_hl_a
        ld (hl),0
        ld a,e
        ld hl,bld_x
        call add_hl_a
        ld a,(pb_x)
        ld (hl),a
        ld a,e
        ld hl,bld_y
        call add_hl_a
        ld a,(pb_y)
        ld (hl),a
        ld a,e
        ld hl,bld_state
        call add_hl_a
        ld (hl),1               ; finished (act_build turns it into a site)
        ld a,(num_blds)         ; a new record on the end?
        cp e
        ret nz
        inc a
        ld (num_blds),a
        ret

; -> A = record for a new building (a demolished one, or a new one on the
; end), carry if there is no room
find_bld_slot:
        ld a,(num_blds)
        or a
        jr z,fbs_append
        ld b,a
        ld c,0
fbs_loop:
        ld hl,bld_state
        call tab_c_val
        cp 2                    ; demolished
        ld a,c
        ret z                   ; (cp equal: carry clear)
        inc c
        djnz fbs_loop
fbs_append:
        ld a,(num_blds)
        cp MAX_BLD
        ccf
        ret

; -----------------------------------------------------------------------------
; Player actions (cursor already erased by the caller)

; Build menu choice: put down a building site with its top-left at the
; cursor and its flag below its right half. The HQ sends it materials and a
; builder; when they are used up it becomes the real building.
; Mines need 2x2 mountain; everything else needs 2x2 open grass.
; B = building type (1-9)
act_build:
        ld a,b
        ld (ab_type),a
        ld a,(road_mode)
        or a
        ret nz
        ld a,TF_BUILD
        ld (ab_mask),a
        ld a,(ab_type)
        call mine_kind
        jr z,ab_mask_ok
        ld a,TF_MINE
        ld (ab_mask),a
ab_mask_ok:
        call find_bld_slot
        jp c,ab_full_bld
        ld (pb_idx),a
        call find_site_slot
        jp c,ab_no_slot
        ld (ab_slot),a
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        ld a,(ab_mask)
        call cell_free
        jp c,ab_bad
        inc b
        ld a,(ab_mask)
        call cell_free
        jp c,ab_bad
        inc c
        ld a,(ab_mask)
        call cell_free
        jp c,ab_bad
        dec b
        ld a,(ab_mask)
        call cell_free
        jp c,ab_bad
        inc b                   ; flag spot (x+1, y+2)
        inc c
        ld a,c
        cp MAP_H
        jp nc,ab_bad_flag
        call obj_ptr
        ld a,(hl)
        sub T_FLAG
        cp 16
        jr nc,ab_new_flag
        call find_flag          ; an existing flag can serve the building
        jp c,ab_bad_flag
        jr ab_have_flag
ab_new_flag:
        call road_free
        jp c,ab_bad_flag
        call add_flag
        jp c,ab_full_flags
        push af                 ; keep the new flag's index
        call obj_ptr
        ld (hl),T_FLAG
        pop af
ab_have_flag:
        ld (ab_flag),a
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        ld d,T_SITE
        ld a,(ab_type)
        ld e,a
        call place_building
        ld a,(pb_idx)           ; it starts life as a building site
        ld (ab_bld),a
        ld hl,bld_state
        call add_hl_a
        ld (hl),0
        ld a,(ab_type)
        ld hl,cost_planks
        call add_hl_a
        ld c,(hl)
        ld a,(ab_bld)
        ld hl,bld_need_p
        call add_hl_a
        ld (hl),c
        ld a,(ab_type)
        ld hl,cost_stone
        call add_hl_a
        ld c,(hl)
        ld a,(ab_bld)
        ld hl,bld_need_s
        call add_hl_a
        ld (hl),c
        ld a,(ab_bld)
        ld hl,bld_sent_p
        call add_hl_a
        ld (hl),0
        ld a,(ab_bld)
        ld hl,bld_sent_s
        call add_hl_a
        ld (hl),0
        ld a,(ab_bld)
        ld hl,bld_have
        call add_hl_a
        ld (hl),0
        ld a,(ab_bld)
        ld hl,bld_done
        call add_hl_a
        ld (hl),0
        ld a,(ab_bld)
        ld hl,bld_slot
        call add_hl_a
        ld a,(ab_slot)
        ld (hl),a
        ld hl,site_used
        call add_hl_a
        ld (hl),1
        ld a,(ab_slot)
        ld hl,site_bld
        call add_hl_a
        ld a,(ab_bld)
        ld (hl),a
        ld a,(ab_slot)
        ld hl,site_flag
        call add_hl_a
        ld a,(ab_flag)
        ld (hl),a
        call compute_routes     ; so materials can find the site
        ld hl,msg_site
        jp set_message
ab_bad:
        call cursor_not_yours
        ret c
        ld a,(ab_type)
        call mine_kind
        ld hl,msg_cant_build
        jp z,set_message
        ld hl,msg_cant_mine
        jp set_message
ab_bad_flag:                    ; the 2x2 is fine, the flag spot is not
        call cursor_not_yours
        ret c
        ld hl,msg_no_flag_spot
        jp set_message
ab_full_bld:                    ; every building record in use
        ld hl,msg_too_many_bld
        jp set_message
ab_full_flags:                  ; every flag in use
        ld hl,msg_too_many
        jp set_message
ab_no_slot:
        ld hl,msg_no_slot
        jp set_message

; -> carry (and a message) if the cursor is outside your border
cursor_not_yours:
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        call not_yours
        ret nc
        ld hl,msg_not_yours
        call set_message
        scf
        ret

; -> A = a free building-site slot, carry if all are in use
find_site_slot:
        ld hl,site_used
        ld b,MAX_SITES
        ld c,0
fss_loop:
        ld a,(hl)
        or a
        ld a,c
        ret z                   ; (or a cleared carry)
        inc hl
        inc c
        djnz fss_loop
        scf
        ret

; Per building type: HQ, woodcutter, sawmill, forester, quarry, fisher,
; farm, mill, bakery, mine.
cost_planks:    db 0, 2, 3, 2, 2, 2, 3, 3, 2, 3, 2, 3, 0, 3, 3, 3, 3, 3, 3, 3, 2, 3, 4, 3
cost_stone:     db 0, 0, 2, 0, 0, 0, 1, 2, 2, 0, 1, 3, 0, 0, 0, 3, 3, 2, 3, 1, 1, 0, 3, 3
; the tool each building's worker needs (0 = none)
type_tool:      db 0, G_AXE, G_SAW, G_SHOVEL, G_PICK, G_ROD, G_SCYTHE, 0, 0, G_PICK
                db 0, 0, 0, G_PICK, G_PICK, G_PLIERS, G_PLIERS, G_HAMMER, G_PLIERS, 0
                db G_CLEAVER, G_PICK, 0, 0
type_tile:      db T_HQ, T_WOODCUTTER, T_SAWMILL, T_FORESTER, T_QUARRY
                db T_FISHER, T_FARM, T_MILL, T_BAKERY, T_MINE, T_GUARD, T_TOWER, 0
                db T_IRONMINE, T_GOLDMINE
                db T_SMELTER, T_GSMELTER, T_TOOLMAKER, T_WEAPONSMITH, T_PIGFARM
                db T_BUTCHER, T_STONEMINE, T_STORE, T_TRAIN
; what each kind of mine digs (0 = not a mine)
type_dig:       db 0, 0, 0, 0, 0, 0, 0, 0, 0, DEP_COAL, 0, 0, 0, DEP_IRON, DEP_GOLD
                db 0, 0, 0, 0, 0, 0, DIG_STONE, 0, 0
; processors: which consumer network they take from (#FF = not a processor),
; what they make, and how long one takes (ticks)
type_net:       db #FF, #FF, NET_SAW, #FF, #FF, #FF, #FF, NET_MILL, NET_BAKERY, NET_MINE, #FF, #FF, #FF
                db NET_MINE, NET_MINE
                db NET_IRONORE, NET_GOLDORE, NET_IRON, NET_IRON, NET_MILL
                db NET_PIGS, NET_MINE, #FF, #FF
; a second input (#FF = none)
type_net2:      db #FF, #FF, #FF, #FF, #FF, #FF, #FF, #FF, #FF, #FF, #FF, #FF, #FF, #FF, #FF
                db NET_COAL, NET_COAL, NET_PLANKS, NET_COAL, #FF, #FF, #FF, #FF, #FF
; what each gatherer brings home (0 = nothing to store: the forester)
gather_good:    db 0, G_LOG, 0, 0, G_STONE, G_FISH, G_GRAIN
type_out:       db 0, 0, G_PLANK, 0, 0, 0, 0, G_FLOUR, G_BREAD, G_COAL, 0, 0, 0, G_IRON, G_GOLD
                db G_IRONBAR, G_GOLDBAR, P_MADE, P_MADE, G_PIG, G_MEAT, G_STONE, 0, 0
type_ticks:     db 0, 0, 100, 0, 0, 0, 0, 100, 100, 125, 0, 0, 0, 125, 150
                db 150, 150, 125, 150, 150, 100, 125, 0, 0
msg_done_tab:   dw msg_done_wood, msg_done_saw, msg_done_forester, msg_done_quarry
                dw msg_done_fisher, msg_done_farm, msg_done_mill, msg_done_bakery, msg_done_mine
                dw msg_done_guard, msg_done_tower, msg_done_guard
                dw msg_done_iron, msg_done_gold
                dw msg_done_smelter, msg_done_smelter, msg_done_tools, msg_done_weapons
                dw msg_done_pigs, msg_done_butcher, msg_done_stone, msg_done_store
                dw msg_done_train

; D: demolish the building under the cursor. A building site is cancelled
; and what it had been given goes back to the HQ store.
act_demolish:
        ld a,(road_mode)
        or a
        ret nz
        call cursor_not_yours   ; (nothing of the rival's can be pulled down)
        ret c
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        call find_bld_at
        jp c,dm_road            ; no building: a road or a flag?
        or a
        jp z,dm_hq              ; record 0 is the HQ
        ld (dm_b),a
        ld hl,msg_demolished
        ld (dm_msg),hl
        ld hl,bld_state
        call add_hl_a
        ld a,(hl)
        or a
        jr nz,dm_finished
        call dm_refund          ; a site: give back its materials
        ld a,(dm_b)
        ld hl,bld_slot
        call add_hl_a
        ld a,(hl)
        ld hl,site_used
        call add_hl_a
        ld (hl),0
        ld hl,msg_cancelled
        ld (dm_msg),hl
        jr dm_remove
dm_finished:
        call dm_salvage         ; a finished building: half comes back
        ld hl,msg_dismantled
        ld (dm_msg),hl
dm_remove:
        call dm_people
        ld a,(dm_b)
        ld hl,bld_x
        call add_hl_a
        ld b,(hl)
        ld (hl),#F0             ; never matches a map cell again
        ld a,(dm_b)
        ld hl,bld_y
        call add_hl_a
        ld c,(hl)
        call obj_ptr            ; clear its 2x2 tiles
        ld (hl),0
        inc hl
        ld (hl),0
        ld de,MAP_W-1
        add hl,de
        ld (hl),0
        inc hl
        ld (hl),0
        call refresh_cell
        inc b
        call refresh_cell
        inc c
        call refresh_cell
        dec b
        call refresh_cell
        inc b                   ; its flag loses the link to the door
        inc c
        call obj_ptr
        ld a,(hl)
        and #FE
        ld (hl),a
        call refresh_cell
        ld a,(dm_b)             ; retire the record (reused by find_bld_slot)
        ld hl,bld_type
        call add_hl_a
        ld (hl),0
        ld a,(dm_b)
        ld hl,bld_state
        call add_hl_a
        ld (hl),2
        ld a,(dm_b)
        ld hl,bld_input
        call add_hl_a
        ld (hl),0
        ld a,(dm_b)
        ld hl,bld_input2
        call add_hl_a
        ld (hl),0
        ld a,(dm_b)
        ld hl,wk_state
        call add_hl_a
        ld (hl),0
        ld a,(dm_b)
        ld hl,wk_carry
        call add_hl_a
        ld (hl),0
        call compute_routes
        ld hl,(dm_msg)
        jp set_message
dm_hq:
        ld hl,msg_cant_hq
        jp set_message
dm_nothing:
        ld hl,msg_no_building
        jp set_message

; D on a road: remove that stretch (its end flags stay). D on a flag: remove
; it and every road joined to it. Not the HQ's flag or one a building uses.
dm_road:
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        call obj_ptr
        ld a,(hl)
        sub T_FLAG
        cp 16
        jr c,dm_flag
        ld a,(hl)
        sub T_ROAD
        cp 16
        jp nc,dm_nothing
        call find_seg_at
        jr c,dm_stub            ; (a piece left over: just cleared)
        call remove_seg
        call compute_routes
        ld hl,msg_road_removed
        jp set_message
dm_flag:
        call find_flag
        jr c,dm_stub
        or a
        jp z,dm_hq              ; flag 0 belongs to the HQ
        ld (rmf_f),a
        call flag_has_bld
        jr nc,dm_flag_used
        call remove_flag
        call compute_routes
        ld hl,msg_flag_removed
        jp set_message
dm_stub:                        ; a road or flag piece no road of yours
        ld a,(curx)             ; uses (left over from the rival): gone
        ld b,a
        ld a,(cury)
        ld c,a
        call obj_ptr
        ld (hl),0
        call refresh_cell
        ld hl,msg_road_removed
        jp set_message
dm_flag_used:
        ld hl,msg_flag_used
        jp set_message

; -> carry set if no building (or site) uses flag rmf_f
flag_has_bld:
        ld a,(num_blds)
        or a
        scf
        ret z
        ld b,a
        ld c,0
fhb_loop:
        ld hl,bld_state
        call tab_c_val
        cp 2
        jr z,fhb_next           ; demolished
        cp ST_WALK
        jr z,fhb_next           ; (a walker's record, not a building)
        ld hl,bld_flag
        call tab_c
        ld a,(rmf_f)
        cp (hl)
        ret z                   ; (carry clear)
fhb_next:
        inc c
        djnz fhb_loop
        scf
        ret

; B, C = cell -> A = live road segment whose path passes through it, carry
; if none. Preserves BC.
find_seg_at:
        ld a,(num_segs)
        or a
        scf
        ret z
        ld (fsa_n),a
        xor a
fsa_seg:
        ld (fsa_s),a
        ld hl,seg_len
        call add_hl_a
        ld a,(hl)
        or a
        jr z,fsa_next           ; removed
        inc a
        ld e,a                  ; len+1 points
        ld a,(fsa_s)
        call seg_off
fsa_pt:
        push hl
        push de
        push bc
        call path_pt            ; B = x, D = y
        ld a,b
        ld (fsa_px),a
        ld a,d
        pop bc
        pop de
        pop hl
        cp c
        jr nz,fsa_pn
        ld a,(fsa_px)
        cp b
        jr z,fsa_found
fsa_pn:
        inc hl
        dec e
        jr nz,fsa_pt
fsa_next:
        ld a,(fsa_s)
        inc a
        ld hl,fsa_n
        cp (hl)
        jr nz,fsa_seg
        scf
        ret
fsa_found:
        ld a,(fsa_s)
        or a
        ret

; A = segment -> HL = segment * PATH_STRIDE (its path in block 6: path_pt)
seg_off:
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ret
        assert PATH_STRIDE == 32, "seg_off assumes 32 points a segment"

; A = point index on segment rm_s -> B, C = that cell (changes DE, HL)
rm_point:
        push af
        ld a,(rm_s)
        call seg_off
        pop af
        call add_hl_a
        call path_pt
        ld c,d
        ret

; Remove road segment A: its carrier puts down what it holds at the nearer
; end, the road tiles go, and the end flags lose their links to it.
remove_seg:
        ld (rm_s),a
        ld (cur_seg),a
        ld hl,car_state         ; it had a carrier: he goes home
        call add_hl_a
        ld a,(hl)
        cp CS_NONE
        jr nc,rms_nobody
        ld hl,settlers
        inc (hl)
rms_nobody:
        ld a,(rm_s)
        call seg_get_ab
        ld a,(rm_s)
        ld hl,car_state
        call add_hl_a
        ld a,(hl)
        cp CS_DELIVER
        jr nz,rms_path
        ld a,(rm_s)
        ld hl,car_item
        call add_hl_a
        ld c,(hl)
        ld a,(cs_len4)
        srl a
        ld b,a                  ; half way
        ld a,(rm_s)
        ld hl,car_pos
        call add_hl_a
        ld a,(hl)
        cp b
        ld a,(cs_a)
        jr c,rms_drop
        ld a,(cs_b)
rms_drop:
        push bc
        call pile_push          ; carry if full
        pop bc
        call c,good_lost
rms_path:
        ld a,(rm_s)
        ld hl,seg_len
        call add_hl_a
        ld a,(hl)
        ld (rm_len),a
        ld a,1                  ; the road tiles between the flags
        ld (rm_k),a
rms_mid:
        ld a,(rm_k)
        ld hl,rm_len
        cp (hl)
        jr nc,rms_ends
        call rm_point
        call obj_ptr
        ld (hl),0
        call refresh_cell
        ld hl,rm_k
        inc (hl)
        jr rms_mid
rms_ends:
        ld de,#0001             ; start flag, linked to point 1
        call rm_unlink
        ld a,(rm_len)           ; end flag, linked to point len-1
        ld d,a
        dec a
        ld e,a
        call rm_unlink
        ld a,(rm_s)             ; retire the record (reused by free_seg)
        ld hl,seg_len
        call add_hl_a
        ld (hl),0
        ld a,(rm_s)
        ld hl,seg_a
        call add_hl_a
        ld (hl),0
        ld a,(rm_s)
        ld hl,seg_b
        call add_hl_a
        ld (hl),0
        ld a,(rm_s)
        ld hl,car_state
        call add_hl_a
        ld (hl),CS_IDLE
        ld a,(rm_s)
        ld hl,car_item
        call add_hl_a
        ld (hl),0
        ret

; Flag at point D of segment rm_s loses its link towards point E
rm_unlink:
        push de
        ld a,e
        call rm_point
        pop de
        push bc                 ; the neighbour
        ld a,d
        call rm_point           ; the flag
        pop de                  ; D, E = neighbour x, y
        ld a,d
        sub b
        ld (move_dx),a
        ld a,e
        sub c
        ld (move_dy),a
        call dir_bit
        ld e,a
        call obj_ptr
        ld a,(hl)
        ld d,a
        and e
        ret z                   ; (not linked after all)
        ld a,d
        sub e
        ld (hl),a
        jp refresh_cell

; Remove flag rmf_f with all its roads; goods waiting on it are lost.
remove_flag:
        ld a,(num_segs)
        or a
        jr z,rmf_pile
        ld b,a
        ld c,0
rmf_seg:
        push bc
        ld hl,seg_len
        call tab_c_val
        or a
        jr z,rmf_next
        ld hl,seg_a
        call tab_c
        ld a,(rmf_f)
        cp (hl)
        jr z,rmf_kill
        ld hl,seg_b
        call tab_c
        ld a,(rmf_f)
        cp (hl)
        jr nz,rmf_next
rmf_kill:
        ld a,c
        call remove_seg
rmf_next:
        pop bc
        inc c
        djnz rmf_seg
rmf_pile:
        ld a,(rmf_f)
        ld hl,flag_goods
        call add_hl_a
        ld a,(hl)
        ld (hl),0
        or a
        jr z,rmf_map
        ld b,a
        ld a,(rmf_f)
        call pile_ptr
rmf_good:
        ld c,(hl)
        push hl
        push bc
        call good_lost
        pop bc
        pop hl
        inc hl
        djnz rmf_good
rmf_map:
        ld a,(rmf_f)
        ld hl,flag_x
        call add_hl_a
        ld b,(hl)
        ld (hl),#F0             ; never matches a map cell; reused by add_flag
        ld a,(rmf_f)
        ld hl,flag_y
        call add_hl_a
        ld c,(hl)
        ld (hl),#F0
        call obj_ptr
        ld (hl),0
        jp refresh_cell

; C = goods byte that has been lost. If it was material sent to a building
; site, the site is owed it again, so the HQ will send another.
good_lost:
        ld a,c
        call live_item
        cp TAG_ONE
        ret c
        ld c,a
        rlca                    ; bits 5-7: where it is going
        rlca
        rlca
        and 7
        cp TAG_HQ
        ret z
        dec a
        ld hl,site_bld
        call add_hl_a
        ld e,(hl)
        ld a,c
        and GT_MASK
        cp G_PLANK
        ld hl,bld_sent_p
        jr z,gl_dec
        cp G_STONE
        ret nz
        ld hl,bld_sent_s
gl_dec:
        ld a,e
        call add_hl_a
        ld a,(hl)
        or a
        ret z
        dec (hl)
        ret

; -> A = a free road segment record (a removed one first), carry if none
free_seg:
        ld a,(num_segs)
        or a
        jr z,fsg_append
        ld b,a
        ld c,0
fsg_loop:
        ld hl,seg_len
        call tab_c_val
        or a
        ld a,c
        ret z                   ; (carry clear)
        inc c
        djnz fsg_loop
fsg_append:
        ld a,(num_segs)
        cp MAX_SEGS
        ccf
        ret

; Finished building dm_b is dismantled: half its planks and half its stone
; (rounded down) go back to the HQ.
dm_salvage:
        ld a,(dm_b)
        ld hl,bld_type
        call add_hl_a
        ld a,(hl)
        ld (dm_t),a
        ld hl,cost_planks
        call add_hl_a
        ld a,(hl)
        srl a
        ld d,a
        ld a,(dm_t)
        ld hl,cost_stone
        call add_hl_a
        ld a,(hl)
        srl a
        ld e,a
        jr dm_give

; Site dm_b is cancelled: materials delivered but not yet used come back in
; full, those already built in at half. The HQ sends planks before stone,
; so the first ones delivered were planks.
dm_refund:
        ld a,(dm_b)
        ld hl,bld_have
        call add_hl_a
        ld e,(hl)
        ld a,(dm_b)
        ld hl,bld_done
        call add_hl_a
        ld a,(hl)
        srl a                   ; built in: half back
        add a,e
        ld e,a                  ; E = how many come back
        ld a,(dm_b)
        ld hl,bld_sent_p
        call add_hl_a
        ld a,(hl)
        cp e
        jr c,dmr_planks
        ld a,e
dmr_planks:
        ld d,a                  ; D = planks back
        ld a,e
        sub d
        ld e,a                  ; E = stone back
; D planks and E stone into the HQ store
dm_give:
        ld hl,stock+G_PLANK
        ld a,(hl)
        add a,d
        ld (hl),a
        ld hl,stock+G_STONE
        ld a,(hl)
        add a,e
        ld (hl),a
        ld a,1
        ld (stock_dirty),a
        ret

; F: lone flag at the cursor
act_flag:
        ld a,(road_mode)
        or a
        ret nz
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        call road_free
        jr c,af_bad
        call add_flag
        jr c,af_bad
        call obj_ptr
        ld (hl),T_FLAG
        call refresh_cell
        ld hl,msg_flag
        jp set_message
af_bad:
        call cursor_not_yours
        ret c
        ld hl,msg_no_flag
        jp set_message

; R / fire: start a road at the flag under the cursor, or finish the one
; being built (dropping a new flag at its end if needed)
act_road:
        ld a,(road_mode)
        or a
        jr nz,ar_finish
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        call find_flag
        jr c,ar_no_flag
        ld (road_start),a
        call free_seg
        jr c,ar_full
        ld a,1
        ld (road_mode),a
        ld (help_dirty),a
        xor a
        ld (road_len),a
        ld a,(curx)
        ld (rp_x),a
        ld a,(cury)
        ld (rp_y),a
        ld hl,msg_road_start
        jp set_message
ar_no_flag:
        ld hl,msg_need_flag
        jp set_message
ar_full:
        ld hl,msg_too_many
        jp set_message
ar_finish:
        ld a,(road_len)
        or a
        jp z,act_cancel
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        call add_flag
        jr c,ar_full
        push af
        call obj_ptr            ; road tile -> flag tile, same links
        ld a,(hl)
        add a,T_FLAG-T_ROAD
        ld (hl),a
        call refresh_cell
        pop af
        jp finish_road

; ESC: abandon the road being built
act_cancel:
        ld a,(road_mode)
        or a
        jp z,sv_open            ; (nothing to cancel: the pause box)
        ld a,(road_len)
        or a
        jr z,ac_done
        ld a,(rp_x)             ; start flag loses its link to the first step
        ld b,a
        ld a,(rp_x+1)
        sub b
        ld (move_dx),a
        ld a,(rp_y)
        ld b,a
        ld a,(rp_y+1)
        sub b
        ld (move_dy),a
        call dir_bit
        ld e,a
        ld a,(rp_x)
        ld b,a
        ld a,(rp_y)
        ld c,a
        call obj_ptr
        ld a,(hl)
        sub e
        ld (hl),a
        call refresh_cell
        ld a,(road_len)
        ld (ac_k),a
ac_loop:
        ld a,(ac_k)
        ld hl,rp_x
        call add_hl_a
        ld b,(hl)
        ld a,(ac_k)
        ld hl,rp_y
        call add_hl_a
        ld c,(hl)
        call obj_ptr
        ld (hl),0
        call refresh_cell
        ld hl,ac_k
        dec (hl)
        jr nz,ac_loop
ac_done:
        xor a
        ld (road_mode),a
        ld (road_len),a
        ld a,1
        ld (help_dirty),a
        ld hl,msg_cancel
        jp set_message

; Road mode: one step from the cursor by (move_dx, move_dy).
; Carry set if blocked (cursor stays put).
road_step:
        ld a,(move_dx)
        ld b,a
        ld a,(curx)
        add a,b
        ld (rs_nx),a
        ld a,(move_dy)
        ld b,a
        ld a,(cury)
        add a,b
        ld (rs_ny),a

        ; stepping back onto the previous point undoes the last step
        ld a,(road_len)
        or a
        jr z,rs_forward
        dec a
        ld hl,rp_x
        call add_hl_a
        ld a,(rs_nx)
        cp (hl)
        jr nz,rs_forward
        ld a,(road_len)
        dec a
        ld hl,rp_y
        call add_hl_a
        ld a,(rs_ny)
        cp (hl)
        jr nz,rs_forward
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        call obj_ptr
        ld (hl),0
        call refresh_cell
        call opp_bit
        ld e,a
        ld a,(rs_nx)
        ld b,a
        ld a,(rs_ny)
        ld c,a
        call obj_ptr
        ld a,(hl)
        sub e
        ld (hl),a
        call refresh_cell
        ld hl,road_len
        dec (hl)
        or a
        ret

rs_forward:
        ld a,(road_len)
        cp MAX_ROAD
        jr nc,rs_blocked
        ld a,(rs_nx)
        ld b,a
        cp MAP_W
        jr nc,rs_stop
        ld a,(rs_ny)
        ld c,a
        cp MAP_H
        jr nc,rs_stop
        call obj_ptr
        ld a,(hl)
        sub T_FLAG
        cp 16
        jr nc,rs_not_flag
        call find_flag          ; reached another flag: the road is done
        jr c,rs_blocked
        ld (rs_end),a
        ld hl,road_start
        cp (hl)
        jr z,rs_blocked
        call rs_link
        ld a,(rs_end)
        call finish_road
        or a
        ret
rs_not_flag:
        call road_free
        jr c,rs_blocked
        call obj_ptr
        ld (hl),T_ROAD
        call rs_link
        or a
        ret
rs_blocked:
        ld hl,msg_blocked
        call set_message
rs_stop:
        scf
        ret

; Link the cursor cell to (rs_nx, rs_ny) and append that point to the path
rs_link:
        call dir_bit
        ld e,a
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        call obj_ptr
        ld a,(hl)
        add a,e
        ld (hl),a
        call refresh_cell
        call opp_bit
        ld e,a
        ld a,(rs_nx)
        ld b,a
        ld a,(rs_ny)
        ld c,a
        call obj_ptr
        ld a,(hl)
        add a,e
        ld (hl),a
        call refresh_cell
        ld hl,road_len
        inc (hl)
        ld a,(hl)
        push af
        ld hl,rp_x
        call add_hl_a
        ld a,(rs_nx)
        ld (hl),a
        pop af
        ld hl,rp_y
        call add_hl_a
        ld a,(rs_ny)
        ld (hl),a
        ret

; Link bit for the step (move_dx, move_dy): 1 N, 2 E, 4 S, 8 W
dir_bit:
        ld a,(move_dx)
        cp 1
        jr nz,db_not_east
        ld a,2
        ret
db_not_east:
        cp #FF
        jr nz,db_vertical
        ld a,8
        ret
db_vertical:
        ld a,(move_dy)
        cp 1
        ld a,4
        ret z
        ld a,1
        ret

; Link bit for the reverse step
opp_bit:
        call dir_bit
        ld b,a
        add a,a
        add a,a
        ld c,a
        ld a,b
        rrca
        rrca
        and #3F
        or c
        and 15
        ret

; A = flag at the far end. Turns the path in rp_x/rp_y into a new segment.
finish_road:
        ld (fr_end),a
        call free_seg
        ld (fr_seg),a
        ld hl,seg_a
        call add_hl_a
        ld a,(road_start)
        ld (hl),a
        ld a,(fr_seg)
        ld hl,seg_b
        call add_hl_a
        ld a,(fr_end)
        ld (hl),a
        ld a,(fr_seg)
        ld hl,seg_len
        call add_hl_a
        ld a,(road_len)
        ld (hl),a

        ld a,(road_len)         ; store road_len+1 path points
        inc a
        ld c,a
        ld a,(fr_seg)
        call path_store

        ld a,(road_len)         ; carrier waits at the middle point
        srl a
        add a,a
        add a,a
        ld c,a
        ld a,(fr_seg)
        ld hl,car_pos
        call add_hl_a
        ld (hl),c
        ld a,(fr_seg)
        ld hl,car_target
        call add_hl_a
        ld (hl),c
        ld a,(fr_seg)
        ld hl,car_state
        call add_hl_a
        ld (hl),CS_NONE         ; (a settler will walk out to it)
        ld a,(fr_seg)
        ld hl,car_drawn
        call add_hl_a
        ld (hl),0
        ld a,(fr_seg)           ; a new record at the end: one more
        ld hl,num_segs
        cp (hl)
        jr nz,fr_reused
        inc (hl)
fr_reused:

        xor a
        ld (road_mode),a
        ld a,1
        ld (help_dirty),a
        call compute_routes
        ld hl,msg_road_built
        jp set_message

; -----------------------------------------------------------------------------
; Routing: shortest road distances from every flag to a destination, and the
; segment to take from each flag:
;   flag_dist / flag_route - towards the HQ (flag 0)
;   net_dist  / net_route  - per consumer network (NET_*): towards the nearest
;                            finished building that uses those goods
;   site_dist / site_route - per building site, towards its flag
compute_routes:
        call calc_store_cap
        ld hl,flag_dist
        ld (rt_dist),hl
        ld hl,flag_route
        ld (rt_route),hl
        call routes_clear
        xor a
        ld (flag_dist),a
        call routes_relax

        ld c,0                  ; consumer networks
cr_nets:
        push bc
        ld a,c
        call compute_net
        pop bc
        inc c
        ld a,c
        cp NUM_NETS
        jr nz,cr_nets

        ld c,0                  ; one table per building site
cr_sites:
        push bc
        ld hl,site_used
        call tab_c_val
        or a
        jr z,cr_site_next
        ld a,c
        ld e,0
        call row_off
        ex de,hl
        ld hl,site_dist
        add hl,de
        ld (rt_dist),hl
        ld hl,site_route
        add hl,de
        ld (rt_route),hl
        call routes_clear
        pop bc
        push bc
        ld hl,site_flag
        call tab_c_val
        ld hl,(rt_dist)
        call add_hl_a
        ld (hl),0
        call routes_relax
cr_site_next:
        pop bc
        inc c
        ld a,c
        cp MAX_SITES
        jr nz,cr_sites
        ret

; store_cap = STORE_BASE + STORE_EACH per finished storehouse (99 at most)
calc_store_cap:
        ld d,0                  ; (and count the storehouses)
        ld e,STORE_BASE
        ld a,(num_blds)
        or a
        jr z,csc_set
        ld b,a
        ld c,0
csc_loop:
        ld hl,bld_state
        call tab_c_val
        cp 1
        jr nz,csc_next
        ld hl,bld_type
        call tab_c_val
        cp B_STOREHOUSE
        jr nz,csc_next
        inc d
        ld a,e
        add a,STORE_EACH
        cp 100
        jr c,csc_ok
        ld a,99
csc_ok:
        ld e,a
csc_next:
        inc c
        djnz csc_loop
csc_set:
        ld a,d
        ld (num_stores),a
        ld a,e
        ld (store_cap),a
        ld a,1
        ld (stock_dirty),a
        ret
store_cap:      db STORE_BASE
num_stores:     db 0

; A = good, wu_flag = the producer's flag -> carry if the store is full of
; it and no building with room is asking for it (so stop making it)
full_unwanted:
        ld (fu_g),a
        ld hl,stock
        call add_hl_a
        ld a,(hl)
        ld hl,store_cap
        cp (hl)
        jr c,fu_no              ; room in the store
        ld a,(fu_g)
        ld hl,good_net
        call add_hl_a
        ld a,(hl)
        cp #FF
        jr z,fu_yes             ; nothing else uses it
        push af
        ld a,(wu_flag)
        ld e,a
        pop af
        call row_off
        ld de,net_dist
        add hl,de
        ld a,(hl)
        cp NET_FULL_D
        jr c,fu_no              ; a building with room wants it
fu_yes:
        scf
        ret
fu_no:
        or a
        ret
fu_g:           db 0

; A = network: work out its route table. Goods head for the nearest
; consumer that is asking for them (distance 0 at its flag); when none is,
; there is no route and they go to the HQ store instead.
compute_net:
        ld (cr_net),a
        ld e,0
        call row_off
        ex de,hl
        ld hl,net_dist
        add hl,de
        ld (rt_dist),hl
        ld hl,net_route
        add hl,de
        ld (rt_route),hl
        call routes_clear
        ld a,1
        call net_scan           ; seed the consumers' flags
        ld a,(cr_net)           ; (remember which had room)
        ld hl,net_sig
        call add_hl_a
        ld a,(ns_sig)
        ld (hl),a
        jp routes_relax

; The finished consumers of network cr_net -> ns_sig, a checksum of which
; have room. A = 1: also seed rt_dist with their flags.
net_scan:
        ld (ns_seed),a
        xor a
        ld (ns_sig),a
        ld a,(num_blds)
        or a
        ret z
        ld b,a
        ld c,0
ns_loop:
        ld hl,bld_state
        call tab_c_val
        cp 1
        jr nz,ns_next           ; a site, demolished, or someone walking
        ld a,(cr_net)           ; does it take this network's goods?
        call net_input
        jr nz,ns_next
        call open_state         ; asking for goods?
        jr z,ns_next            ; no (full, or using up what it has): goods
        ld d,0                  ; go to one that is, or else to the store
        ld a,c                  ; room: it goes into the checksum
        inc a
        ld e,a
        ld a,(ns_sig)
        rlca
        xor e
        ld (ns_sig),a
        ld d,0
ns_seed_it:
        ld a,(ns_seed)
        or a
        jr z,ns_next
        ld hl,bld_flag
        call tab_c_val
        ld hl,(rt_dist)
        call add_hl_a
        ld a,d
        cp (hl)
        jr nc,ns_next
        ld (hl),a
ns_next:
        inc c
        djnz ns_loop
        ret

; Every 8 frames, one network: if a consumer has filled up or found room
; since its routes were worked out, work them out again (so grain goes on to
; the mill when the pig farm is full, coal to the gold smelter, ...).
net_watch:
        ld a,(nw_net)
        inc a
        cp NUM_NETS
        jr c,nw_have
        xor a
nw_have:
        ld (nw_net),a
        ld (cr_net),a
        xor a
        call net_scan
        ld a,(nw_net)
        ld hl,net_sig
        call add_hl_a
        ld a,(ns_sig)
        cp (hl)
        ret z
        ld a,(nw_net)
        jp compute_net

NET_FULL_D      equ 200     ; route distance of a full consumer's flag

; HL = a consumer's input counter -> NZ if it is asking for goods. It stops
; when full and asks again only once down to PROC_REOPEN, so the routes do
; not flip back and forth with every good it takes in or uses up (goods on
; the road would turn round each time). Keeps BC, HL.
open_state:
        ld a,(hl)
        push hl
        ld de,2*MAX_BLD         ; bld_open(2) sits 2*MAX_BLD after bld_input(2)
        add hl,de
        cp PROC_CAP
        jr nc,os_close
        cp PROC_REOPEN+1
        jr nc,os_keep
        ld (hl),1
        jr os_keep
os_close:
        ld (hl),0
os_keep:
        ld a,(hl)
        pop hl
        or a
        ret
ns_seed:        db 0
ns_sig:         db 0
nw_net:         db 0
net_sig:        ds NUM_NETS,0

routes_clear:
        ld hl,(rt_dist)
        ld b,MAX_FLAGS
rc_dist:
        ld (hl),#FF
        inc hl
        djnz rc_dist
        ld hl,(rt_route)
        ld b,MAX_FLAGS
rc_route:
        ld (hl),#FF
        inc hl
        djnz rc_route
        ret

; A = table row (network or site), E = flag -> HL = row * 128 + flag, the
; offset into a route table. Keeps BC, DE.
row_off:
        ld h,a
        ld l,0
        srl h
        rr l
        ld a,l                  ; (the low 7 bits are clear)
        or e
        ld l,a
        ret
        assert MAX_FLAGS == 128, "row_off assumes 128 flags a row"

; Bellman-Ford over the segments: up to num_flags passes, stopping early
; once a pass changes nothing
routes_relax:
        ld a,(num_flags)
        ld (cr_iter),a
cr_pass:
        xor a
        ld (cr_changed),a
        ld a,(num_segs)
        or a
        ret z
        ld b,a
        ld c,0
cr_seg:
        push bc
        ld a,c
        ld (cur_seg),a
        call seg_get_ab
        ld a,(cur_seg)
        ld hl,seg_len
        call add_hl_a
        ld a,(hl)
        ld (cr_len),a
        or a
        jr z,cr_seg_done        ; removed road
        ld a,(cs_a)
        ld d,a
        ld a,(cs_b)
        ld e,a
        call relax
        ld a,(cs_b)
        ld d,a
        ld a,(cs_a)
        ld e,a
        call relax
cr_seg_done:
        pop bc
        inc c
        djnz cr_seg
        ld a,(cr_changed)       ; settled: no need for more passes
        or a
        ret z
        ld hl,cr_iter
        dec (hl)
        jr nz,cr_pass
        ret
cr_changed:     db 0

; dist[E] = min(dist[E], dist[D] + cr_len), recording cur_seg as E's route
relax:
        ld a,d
        ld hl,(rt_dist)
        call add_hl_a
        ld a,(hl)
        cp #FF
        ret z
        ld hl,cr_len
        add a,(hl)
        jr nc,rx_sum_ok
        ld a,#FE
rx_sum_ok:
        ld c,a
        ld a,e
        ld hl,(rt_dist)
        call add_hl_a
        ld a,c
        cp (hl)
        ret nc
        ld (hl),a
        ld a,e
        ld hl,(rt_route)
        call add_hl_a
        ld a,(cur_seg)
        ld (hl),a
        ld a,1
        ld (cr_changed),a
        ret

; cs_a, cs_b = end flags of cur_seg, cs_len4 = its length in quarter-tiles
seg_get_ab:
        ld a,(cur_seg)
        ld hl,seg_a
        call add_hl_a
        ld a,(hl)
        ld (cs_a),a
        ld a,(cur_seg)
        ld hl,seg_b
        call add_hl_a
        ld a,(hl)
        ld (cs_b),a
        ld a,(cur_seg)
        ld hl,seg_len
        call add_hl_a
        ld a,(hl)
        add a,a
        add a,a
        ld (cs_len4),a
        ret

; -----------------------------------------------------------------------------
; Woodcutter workers. Each woodcutter has one worker who lives at its flag:
;   HOME  indoors; when the timer runs out, look for the nearest tree within
;         TREE_R tiles that no other worker is after
;   OUT   walk there (x first, then y), across any terrain
;   CHOP  swing the axe for CHOP_TICKS; the tree becomes a stump
;   BACK  walk home with the log
;   WAIT  put the log on the flag as soon as there is room
WS_HOME     equ 0
WS_OUT      equ 1
WS_CHOP     equ 2
WS_BACK     equ 3
WS_WAIT     equ 4
TREE_R      equ 5
REST_TICKS  equ 50          ; a tick is every other frame: 2 s
CHOP_TICKS  equ 75          ; 3 s

worker_tick:
        ld a,(num_blds)
        or a
        ret z
        ld b,a
        xor a
wt_loop:
        push bc
        ld (cur_bld),a
        call worker_update
        pop bc
        ld a,(cur_bld)
        inc a
        djnz wt_loop
        ret

worker_update:
        ld hl,bld_type
        call tab_cb_val
        or a
        ret z                   ; the HQ has no worker
        ld (wu_type),a
        ld hl,bld_flag          ; home = the building's flag
        call tab_cb_val
        ld (wu_flag),a
        ld e,a
        ld hl,flag_x
        call add_hl_a
        ld a,(hl)
        ld (wu_hx),a
        ld a,e
        ld hl,flag_y
        call add_hl_a
        ld a,(hl)
        ld (wu_hy),a
        ld hl,bld_state
        call tab_cb_val
        cp ST_GEO
        jp z,geo_update         ; a geologist out surveying
        cp ST_WALK
        jp z,walk_update        ; a settler or knight walking out
        cp 2
        ret z                   ; (a free record: nobody there)
        or a
        jp z,builder_update     ; still a site: its worker is the builder
        ld a,(wu_type)          ; military buildings: a knight, not a worker
        call is_military
        ret z
        cp B_STOREHOUSE         ; a storehouse: nobody works there
        ret z
        cp B_TRAINING           ; (nor at a training ground: soldiers train)
        ret z
        ld hl,wk_idle           ; no tool yet: take one from the store
        call tab_cb_val
        cp WAIT_WORKER          ; (no worker here yet: people.asm)
        ret nc
        cp WAIT_TOOL
        jr nz,wu_has_tool
        push hl
        ld a,(wu_type)          ; which tool, if any
        ld hl,type_tool
        call add_hl_a
        ld a,(hl)
        or a
        jr z,wu_tool_ok
        ld hl,stock
        call add_hl_a
        ld a,(hl)
        or a
        jr z,wu_no_tool
        dec (hl)
        ld a,1
        ld (stock_dirty),a
wu_tool_ok:
        pop hl
        ld (hl),0
        jr wu_has_tool
wu_no_tool:
        pop hl
        ret
wu_has_tool:
        ld a,(wu_type)
        ld hl,type_net
        call add_hl_a
        ld a,(hl)
        cp #FF
        jp nz,proc_update       ; sawmill, mill, bakery, mine
        ld hl,wk_state
        call tab_cb_val
        or a
        jp z,wu_home
        cp WS_OUT
        jp z,wu_out
        cp WS_CHOP
        jp z,wu_chop
        cp WS_BACK
        jp z,wu_back
        jp wu_wait

; Gatherers: woodcutter (trees), quarry (rocks), fisher (lake shore),
; forester (plants saplings), farmer (harvests ripe fields, else sows).
wu_home:
        call wk_timer_ptr
        dec (hl)
        ret nz
        ld (hl),REST_TICKS      ; if nothing is found, try again later
        ld a,(wu_type)          ; is the store full of what it brings?
        ld hl,gather_good
        call add_hl_a
        ld a,(hl)
        or a
        jr z,wu_not_full
        call full_unwanted
        jr nc,wu_not_full
        ld hl,wk_idle
        call tab_cb
        ld (hl),IDLE_FULL
        ret
wu_not_full:
        ld a,(wu_hx)
        ld (ft_hx),a
        ld a,(wu_hy)
        ld (ft_hy),a
        ld a,(wu_type)
        cp B_FORESTER
        jr z,wu_forest
        cp B_FARM
        jr z,wu_farm
        ld hl,T_TREE_A + T_TREE_B*256   ; woodcutter: trees
        ld e,TREE_R
        cp B_QUARRY
        jr nz,wu_not_quarry
        ld hl,T_ROCK + T_RUBBLE*256     ; quarry: rocks
wu_not_quarry:
        cp B_FISHER
        jr nz,wu_targets
        ld hl,T_SAND + T_SAND*256       ; fisher: the sandy shore
        ld e,FISH_R
wu_targets:
        ld (ft_t1),hl
        ld a,e
        ld (ft_r),a
        call find_tree
        jp c,wu_none
        jr wu_set_out
wu_farm:
        ld a,(wu_hy)                    ; fields lie around the farm house
        dec a                           ; (the cell above its flag)
        ld (ft_hy),a
        ld a,1                          ; fields may touch buildings
        ld (pc_field),a
        ld hl,T_RIPE + T_RIPE*256       ; harvest first ...
        ld (ft_t1),hl
        ld a,FARM_R
        ld (ft_r),a
        call find_tree
        jr nc,wu_set_out
        ld a,FARM_R                     ; ... else sow a new field
        jr wu_sow
wu_forest:
        xor a                           ; trees: nothing built alongside
        ld (pc_field),a
        ld a,FOREST_R
wu_sow:
        ld (fp_r),a
        ld a,(num_saps)
        cp MAX_SAPS
        jr nc,wu_list_full
        call find_plant_spot
        jr c,wu_none
wu_set_out:
        ld hl,wk_idle           ; found work: no longer idle
        call tab_cb
        ld (hl),0
        ld hl,wk_tx
        call tab_cb
        ld (hl),b
        ld hl,wk_ty
        call tab_cb
        ld (hl),c
        ld hl,wk_x
        call tab_cb
        ld a,(wu_hx)
        ld (hl),a
        ld hl,wk_y
        call tab_cb
        ld a,(wu_hy)
        ld (hl),a
        ld hl,wk_sub
        call tab_cb
        ld (hl),0
        xor a
        call wk_set_carry
        ld a,WS_OUT
        jp wk_set_state

wu_list_full:                   ; everything planted is still growing
        ld a,2
        jr wu_idle_a
wu_none:                        ; nothing to do nearby: idle (shown in the panel)
        ld a,1
wu_idle_a:
        push af
        ld hl,wk_idle
        call tab_cb
        pop af
        ld (hl),a
        ret

wu_out:
        call step_walker
        ret nc
        call wk_timer_ptr
        ld (hl),CHOP_TICKS
        ld a,WS_CHOP
        jp wk_set_state

wu_chop:                        ; the work at the target is done
        call wk_timer_ptr
        dec (hl)
        jr z,wu_chop_done
        ld a,(hl)               ; still at it: a chop (or a tap) now and then
        and 7
        ret nz
        ld a,(wu_type)
        ld hl,sfx_chop
        cp B_WOODCUTTER
        jr z,wu_sound
        ld hl,sfx_tap
        cp B_QUARRY
        ret nz
wu_sound:
        push hl
        call wu_target
        call in_view
        pop hl
        ret c                   ; (only what is on screen is heard)
        jp play_sfx
wu_chop_done:
        call wu_target          ; something built there since he set out?
        call obj_ptr
        ld a,(hl)
        or a
        jp nz,wu_go_home        ; (then he comes back with nothing)
        ld hl,wk_tx
        call tab_cb
        ld b,(hl)
        ld hl,wk_ty
        call tab_cb
        ld c,(hl)
        ld a,(wu_type)
        cp B_FORESTER
        jp z,wu_plant
        cp B_FARM
        jp z,wu_field
        cp B_FISHER
        jr z,wu_fished
        cp B_QUARRY
        jr z,wu_mine
        call terrain_ptr        ; woodcutter: the tree becomes a stump
        ld a,(hl)
        and LAND_TERRAIN
        cp T_TREE_A
        jr z,wu_fell
        cp T_TREE_B
        jp nz,wu_go_home        ; (gone: back with nothing)
wu_fell:
        ld a,T_STUMP
        call put_terrain
        ld a,G_LOG
        jr wu_took
wu_mine:                        ; quarry: rock -> rubble -> gone
        call terrain_ptr
        ld a,(hl)
        and LAND_TERRAIN
        cp T_ROCK
        ld a,T_RUBBLE
        jr z,wu_mined
        ld a,(hl)
        and LAND_TERRAIN
        cp T_RUBBLE
        jp nz,wu_go_home        ; (nothing left there: back with nothing)
        ld a,(hl)               ; rubble cleared: the ground under it
        and #40                 ; (bit 6: foothill, from the map maker)
        ld a,T_GRASS
        jr z,wu_mined
        ld a,T_FOOTHILL
wu_mined:
        call put_terrain
        ld a,G_STONE
wu_took:
        call wk_set_carry
        call refresh_cell
        jr wu_go_home
wu_fished:
        ld a,G_FISH
        call wk_set_carry
        jr wu_go_home
wu_field:
        call terrain_ptr
        ld a,(hl)
        and LAND_TERRAIN
        cp T_RIPE
        jr nz,wu_sow_field
        ld a,T_GRASS            ; harvested
        call put_terrain
        ld a,G_GRAIN
        jr wu_took
wu_sow_field:
        call wu_plantable
        jr z,wu_go_home
        ld a,T_RIPE
        call add_growth
        jr c,wu_go_home         ; growth list full: nothing sown
        call terrain_ptr
        ld a,T_FIELD
        call put_terrain
        call refresh_cell
        jr wu_go_home
wu_plant:
        call wu_plantable
        jr z,wu_go_home
        ld a,b                  ; alternate broadleaf / conifer
        xor c
        and 1
        add a,T_TREE_A
        call add_growth
        jr c,wu_go_home
        call terrain_ptr
        ld a,T_SAPLING
        call put_terrain
        call refresh_cell
wu_go_home:
        ld hl,wk_tx
        call tab_cb
        ld a,(wu_hx)
        ld (hl),a
        ld hl,wk_ty
        call tab_cb
        ld a,(wu_hy)
        ld (hl),a
        ld a,WS_BACK
        jp wk_set_state

; B, C = cell a farmer or forester has reached -> NZ if it can still be
; planted (nothing built there, plantable ground). Keeps BC.
wu_plantable:
        call obj_ptr
        ld a,(hl)
        or a
        jr nz,wup_no
        call terrain_ptr
        ld a,(hl)
        and LAND_TERRAIN
        ld hl,terrain_flags
        call add_hl_a
        ld a,(hl)
        and TF_PLANT
        ret
wup_no:
        xor a
        ret

wu_back:
        call step_walker
        ret nc
        call wk_carry_ptr
        ld a,(hl)
        or a
        jr z,wu_rest            ; came home empty-handed
        ld a,WS_WAIT
        call wk_set_state
        ; fall through
wu_wait:
        call wk_carry_ptr
        ld c,(hl)
        ld a,(wu_flag)
        call deliver_good
        ret c                   ; flag full: stand and wait
        xor a
        call wk_set_carry
wu_rest:
        call wk_timer_ptr
        ld (hl),REST_TICKS
        ld a,WS_HOME
        jp wk_set_state

wk_carry_ptr:
        ld a,(cur_bld)
        ld hl,wk_carry
        jp add_hl_a

; -> B, C = where worker cur_bld is heading (wk_tx, wk_ty)
wu_target:
        ld hl,wk_tx
        call tab_cb
        ld b,(hl)
        ld hl,wk_ty
        call tab_cb
        ld c,(hl)
        ret

; A = goods type the worker is holding (0 = none)
wk_set_carry:
        push af
        call wk_carry_ptr
        pop af
        ld (hl),a
        ret

; Processors (sawmill, mill, bakery, mine): wk_state 0 = idle, 1 = working,
; 2 = product ready to put out. Inputs arrive in bld_input (deliver_good),
; or are taken from the building's own flag.
proc_update:
        ld hl,wk_state
        call tab_cb_val
        or a
        jr z,pv_idle
        cp 1
        jp z,pv_working
        ld a,(wu_type)          ; 2: put the product on the flag
        ld hl,type_out
        call add_hl_a
        ld c,(hl)
        ld a,c
        cp P_MADE
        jr nz,pv_out
        ld hl,wk_carry          ; (chosen when the work began)
        call tab_cb
        ld c,(hl)
pv_out:
        ld a,(wu_flag)
        call deliver_good
        ret c
        ld a,(wu_type)          ; a rest before the next one: half as long
        ld hl,type_ticks        ; as making it took
        call add_hl_a
        ld a,(hl)
        srl a
        push af
        call wk_timer_ptr
        pop af
        ld (hl),a
        xor a
        jp wk_set_state
pv_idle:
        ld a,(wu_type)          ; room inside: take what waits outside
        ld hl,type_net
        call add_hl_a
        ld a,(hl)
        ld hl,bld_input
        call pv_fetch
        call pv_net2
        jr z,pv_start
        ld hl,bld_input2
        call pv_fetch
pv_start:
        call wk_timer_ptr       ; still resting after the last one?
        ld a,(hl)               ; (inputs are still taken in meanwhile)
        or a
        jr z,pv_ready
        dec (hl)
        ret
pv_ready:
        call bld_input_ptr
        ld a,(hl)
        or a
        ret z
        call pv_net2            ; a second input: that too
        jr z,pv_one
        ld hl,bld_input2
        call tab_cb_val
        or a
        ret z
pv_one:
        call pv_enough          ; enough in store already: don't start
        ret c
        ld a,(wu_type)          ; a mine needs something to dig
        call mine_kind
        jr z,pv_go
        ld e,a
        call mine_dig
        ret c
pv_go:
        call bld_input_ptr
        dec (hl)
        call pv_net2
        jr z,pv_used
        ld hl,bld_input2
        call tab_cb
        dec (hl)
pv_used:
        call pv_product
        ld a,(wu_type)
        ld hl,type_ticks
        call add_hl_a
        ld c,(hl)
        call wk_timer_ptr
        ld (hl),c
        ld a,1
        jp wk_set_state
pv_working:
        call wk_timer_ptr
        dec (hl)
        ret nz
        ld a,2
        jp wk_set_state

; Builder for a building site (uses the building's worker slot):
;   HOME  waits a moment at the HQ, then walks from the HQ flag to the site flag
;   WAIT  at the site until a plank or stone has been delivered
;   CHOP  hammers it in for BUILD_TICKS; when all are in, the building is done
builder_update:
        ld hl,wk_state
        call tab_cb_val
        or a
        jr z,bu_home
        cp WS_OUT
        jr z,bu_out
        cp WS_CHOP
        jr z,bu_work
        call bld_have_ptr       ; waiting: anything to build with?
        ld a,(hl)
        or a
        ret z
        dec (hl)
        call wk_timer_ptr
        ld (hl),BUILD_TICKS
        ld a,WS_CHOP
        jp wk_set_state
bu_home:
        call wk_timer_ptr
        dec (hl)
        ret nz
        ld (hl),25              ; (try again in a while if nobody is free)
        ld hl,wk_idle           ; the builder is a settler from the HQ
        call tab_cb_val
        or a
        jr nz,bu_go
        ld a,(settlers)
        or a
        ret z
        dec a
        ld (settlers),a
        ld (hl),1               ; (this site has its settler)
bu_go:
        ld hl,wk_x              ; set off from the HQ flag (flag 0)
        call tab_cb
        ld a,(flag_x)
        ld (hl),a
        ld hl,wk_y
        call tab_cb
        ld a,(flag_y)
        ld (hl),a
        ld hl,wk_tx
        call tab_cb
        ld a,(wu_hx)
        ld (hl),a
        ld hl,wk_ty
        call tab_cb
        ld a,(wu_hy)
        ld (hl),a
        ld hl,wk_sub
        call tab_cb
        ld (hl),0
        ld a,WS_OUT
        jp wk_set_state
bu_out:
        call step_walker
        ret nc
        ld a,WS_WAIT
        jp wk_set_state
bu_work:
        call wk_timer_ptr
        dec (hl)
        ret nz
        ld a,1
        ld (info_dirty),a
        ld hl,bld_done
        call tab_cb
        inc (hl)
        ld b,(hl)
        ld a,(cur_bld)
        call bld_total_need
        cp b
        jr z,complete_building
        ld a,WS_WAIT
        jp wk_set_state

; CHEAT (for testing; remove before release): the building site under the
; cursor is finished at once
cheat_finish:
        call cursor_bc
        call find_bld_at
        ret c
        ld (cur_bld),a
        ld hl,bld_state
        call add_hl_a
        ld a,(hl)
        or a
        ret nz                  ; not a site
        ld hl,bld_type
        call tab_cb_val
        ld (wu_type),a
        ; fall through

; The site cur_bld (type wu_type) has all its materials: make it real
complete_building:
        ld hl,bld_state
        call tab_cb
        ld (hl),1
        ld hl,bld_slot          ; free its site slot
        call tab_cb_val
        ld hl,site_used
        call add_hl_a
        ld (hl),0
        ld a,(wu_type)
        ld hl,type_tile
        call add_hl_a
        ld d,(hl)
        ld hl,bld_x
        call tab_cb
        ld b,(hl)
        ld hl,bld_y
        call tab_cb
        ld c,(hl)
        call set_bld_tiles
        call wk_timer_ptr       ; the worker starts its real job soon
        ld (hl),25
        ld hl,wk_idle           ; the builder walks home; a worker comes out from the HQ with his tool (people.asm)
        call tab_cb
        ld (hl),WAIT_WORKER
        call bld_go_home
        xor a
        call wk_set_state
        call compute_routes     ; it may be a new destination for goods
        ld a,1
        ld (info_dirty),a
        ld a,(wu_type)          ; a guard hut or tower: its builder goes
        call is_military        ; home, and it waits for a knight
        call z,military_done
        ld a,(wu_type)          ; a storehouse or training ground: its
        cp B_STOREHOUSE         ; builder goes home too
        call z,military_done
        ld a,(wu_type)
        cp B_TRAINING
        call z,military_done
        ld a,(wu_type)
        dec a
        add a,a
        push af
        ld hl,sfx_done          ; whoo-hoo
        call play_sfx
        pop af
        ld hl,msg_done_tab
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        jp set_message

; A = type of the finished military building cur_bld: claim the land
; around it, then redraw the view so the border posts move out.
military_claims:
        ld d,GUARD_LAND
        cp B_TOWER
        jr nz,mc_have_r
        ld d,TOWER_LAND
mc_have_r:
        ld hl,bld_x
        call tab_cb
        ld b,(hl)
        inc b
        ld hl,bld_y
        call tab_cb
        ld c,(hl)
        inc c
        push bc                 ; (the rival's roads and flags round it,
        push de                 ; before the land changes hands: block 7)
        ld hl,c7_mark
        call call_rival
        pop de
        pop bc
        call share_land         ; shared with the rival by strength
        ld hl,c7_after          ; (those now on your land go, and its
        call call_rival         ; buildings there burn)
mc_draw:
        call draw_view
        ld a,1
        ld (all_lost),a
        jp erase_cursor         ; (queues the cursor cell again)

; -----------------------------------------------------------------------------
; Deposits, geologists and their signs

ST_GEO      equ 3           ; bld_state of a geologist's record
MAX_GEO     equ 2           ; geologists out at once
GEO_SURVEYS equ 6           ; cells each one surveys
SURVEY_TICKS equ 40         ; hammering at each
GEO_R       equ 3           ; how far from the flag he looks
MAX_SIGNS   equ 32
SIGN_LIFE   equ 240         ; x 32 frames: about 2.5 minutes
DEP_COAL    equ 1           ; deposit kinds (terrain bits 6-7)
DEP_IRON    equ 2
DEP_GOLD    equ 3
DIG_STONE   equ 4           ; granite (type_dig: the stone mine): terrain T_GRANITE

; G on one of your flags: send a geologist out from the HQ to survey the
; mountain cells around it.
act_geologist:
        ld a,(road_mode)
        or a
        ret nz
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        call find_flag
        jr nc,ag_flag
        ld hl,msg_geo_flag
        jp set_message
ag_flag:
        ld (ag_f),a
        ld hl,bld_state         ; how many are out already?
        ld a,(num_blds)
        ld b,a
        ld c,ST_GEO
        call count_eq
        cp MAX_GEO
        jr c,ag_room
ag_busy:
        ld hl,msg_geo_busy
        jp set_message
ag_room:
        ld a,(settlers)
        or a
        ld hl,msg_no_settler
        jp z,set_message
        ld a,(stock+G_HAMMER)
        or a
        ld hl,msg_no_hammer
        jp z,set_message
        call find_bld_slot
        jr c,ag_busy
        ld hl,settlers
        dec (hl)
        ld hl,stock+G_HAMMER
        dec (hl)
        ld hl,stock_dirty
        ld (hl),1
        ld e,a
        ld (cur_bld),a
        ld a,(num_blds)         ; a new record on the end?
        cp e
        jr nz,ag_reuse
        inc a
        ld (num_blds),a
ag_reuse:
        ld a,e
        ld hl,bld_type
        call add_hl_a
        ld (hl),B_GEO
        ld a,e
        ld hl,bld_state
        call add_hl_a
        ld (hl),ST_GEO
        ld a,e
        ld hl,bld_flag
        call add_hl_a
        ld a,(ag_f)
        ld (hl),a
        ld a,e
        ld hl,bld_x             ; no building: never found under the cursor
        call add_hl_a
        ld (hl),#F0
        ld a,e
        ld hl,bld_y
        call add_hl_a
        ld (hl),#F0
        ld a,e
        ld hl,bld_done          ; cells left to survey
        call add_hl_a
        ld (hl),GEO_SURVEYS
        ld a,e
        ld hl,wk_carry
        call add_hl_a
        ld (hl),0
        ld a,e
        ld hl,wk_sub
        call add_hl_a
        ld (hl),0
        ld a,e                  ; he sets off from the HQ flag (flag 0) ...
        ld hl,wk_x
        call add_hl_a
        ld a,(flag_x)
        ld (hl),a
        ld a,e
        ld hl,wk_y
        call add_hl_a
        ld a,(flag_y)
        ld (hl),a
        ld a,(ag_f)             ; ... to the flag
        ld hl,flag_x
        call add_hl_a
        ld b,(hl)
        ld a,(ag_f)
        ld hl,flag_y
        call add_hl_a
        ld c,(hl)
        call geo_go
        ld a,1
        ld (spr_recalc),a
        ld hl,msg_geo_sent
        jp set_message

; Geologist cur_bld: walk to the flag, then survey cells around it, then
; walk back to the HQ and stop being.
geo_update:
        ld hl,wk_state
        call tab_cb_val
        cp WS_OUT
        jr z,geo_out
        cp WS_CHOP
        jr z,geo_survey
        call step_walker        ; WS_BACK: going home
        ret nc
        ld hl,settlers          ; back in the pool
        inc (hl)
        ld hl,bld_state         ; home: his record is free again
        call tab_cb
        ld (hl),2
        ld a,1
        ld (spr_recalc),a
        ret
geo_out:
        call step_walker
        ret nc
        ld hl,wk_x              ; at the flag itself: nothing to survey yet
        call tab_cb
        ld a,(wu_hx)
        cp (hl)
        jr nz,geo_hammer
        ld hl,wk_y
        call tab_cb
        ld a,(wu_hy)
        cp (hl)
        jr z,geo_next
geo_hammer:
        call wk_timer_ptr
        ld (hl),SURVEY_TICKS
        ld a,WS_CHOP
        jp wk_set_state
geo_survey:
        call wk_timer_ptr
        dec (hl)
        jr z,geo_surveyed
        ld a,(hl)               ; tap, tap on the rock
        and 3
        ret nz
        ld hl,wk_x
        call tab_cb
        ld b,(hl)
        ld hl,wk_y
        call tab_cb
        ld c,(hl)
        call in_view
        ret c
        ld hl,sfx_tap
        jp play_sfx
geo_surveyed:
        ld hl,wk_x              ; a sign where he stands
        call tab_cb
        ld b,(hl)
        ld hl,wk_y
        call tab_cb
        ld c,(hl)
        call place_sign
        ld hl,bld_done
        call tab_cb
        dec (hl)
        jr z,geo_home
geo_next:
        call geo_pick
        jr c,geo_home
        ; fall through
; B, C = where geologist cur_bld walks next
geo_go:
        ld hl,wk_tx
        call tab_cb
        ld (hl),b
        ld hl,wk_ty
        call tab_cb
        ld (hl),c
        ld a,WS_OUT
        jp wk_set_state
geo_home:
        ld a,(flag_x)           ; back to the HQ flag
        ld b,a
        ld a,(flag_y)
        ld c,a
        call geo_go
        ld a,WS_BACK
        jp wk_set_state

; -> B, C = a mountain cell of yours near the geologist's flag (wu_hx,
; wu_hy) with nothing on it but maybe an old sign; carry if none found
geo_pick:
        ld a,16
        ld (gp_tries),a
gp_try:
        call rand
        and 7
        sub GEO_R
        ld hl,wu_hx
        add a,(hl)
        cp MAP_W
        jr nc,gp_next
        ld b,a
        call rand
        and 7
        sub GEO_R
        ld hl,wu_hy
        add a,(hl)
        cp MAP_H
        jr nc,gp_next
        ld c,a
        call not_yours
        jr c,gp_next
        call obj_ptr            ; not surveyed yet, nothing built there
        ld a,(hl)
        or a
        jr nz,gp_next
        call terrain_ptr
        ld a,(hl)
        and LAND_TERRAIN
        ld hl,terrain_flags
        call add_hl_a
        ld a,(hl)
        and TF_MINE             ; (clears carry)
        ret nz
gp_next:
        ld hl,gp_tries
        dec (hl)
        jr nz,gp_try
        scf
        ret

; B, C = cell just surveyed: put up a sign saying what lies under it (not
; on a road, flag or building), and say so if something was found.
place_sign:
        call obj_ptr
        ld a,(hl)
        or a
        jr z,ps_free
        sub T_SIGN
        cp 5
        ret nc
ps_free:
        push hl
        call terrain_ptr
        call dep_at
        ld (ps_kind),a
        add a,T_SIGN
        pop hl
        ld (hl),a
        call refresh_cell
        ld a,(num_signs)        ; remember it, to take it down later
        cp MAX_SIGNS
        jr nc,ps_said
        ld e,a
        ld hl,sign_x
        call add_hl_a
        ld (hl),b
        ld a,e
        ld hl,sign_y
        call add_hl_a
        ld (hl),c
        ld a,e
        ld hl,sign_t
        call add_hl_a
        ld (hl),SIGN_LIFE
        inc e
        ld a,e
        ld (num_signs),a
ps_said:
        ld a,(ps_kind)
        or a
        ret z
        dec a
        add a,a
        push af
        ld hl,sfx_done
        call play_sfx
        pop af
        ld hl,msg_found_tab
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        jp set_message

; Every 16 frames: old signs come down (unless something replaced them)
sign_tick:
        ld c,0
sg_check:
        ld a,(num_signs)
        cp c
        ret z
        ld hl,sign_t
        call tab_c
        dec (hl)
        jr nz,sg_next
        push bc
        ld e,c
        ld a,e
        ld hl,sign_x
        call add_hl_a
        ld b,(hl)
        ld a,e
        ld hl,sign_y
        call add_hl_a
        ld c,(hl)
        call obj_ptr
        ld a,(hl)
        sub T_SIGN
        cp 5
        jr nc,sg_gone           ; built over since
        ld (hl),0
        push de
        call refresh_cell
        pop de
sg_gone:
        ld hl,num_signs         ; the last sign moves into this slot
        dec (hl)
        ld d,(hl)
        ld hl,sign_x
        call sg_move
        ld hl,sign_y
        call sg_move
        ld hl,sign_t
        call sg_move
        pop bc
        jr sg_check             ; (look at this slot again)
sg_next:
        inc c
        jr sg_check
sg_move:                        ; HL = table: entry E = entry D
        push hl
        ld a,d
        call add_hl_a
        ld a,(hl)
        pop hl
        push af
        ld a,e
        call add_hl_a
        pop af
        ld (hl),a
        ret

; HL = terrain byte -> A = what lies under the cell: 0 nothing (or not a
; mountain), DEP_COAL / IRON / GOLD (bits 6-7), DIG_STONE (granite: its own
; terrain, T_GRANITE). Keeps HL.
dep_at:
        ld a,(hl)
        and LAND_TERRAIN
        cp T_GRANITE
        ld a,DIG_STONE
        ret z
        ld a,(hl)
        and LAND_TERRAIN
        cp T_MOUNTAIN
        jr z,dat_ore
        cp T_MOUNTAIN2
        ld a,0
        ret nz
dat_ore:
        ld a,(hl)               ; (only mountain cells hold ore: bit 6
        rlca                    ; elsewhere marks rocks on foothills)
        rlca
        and 3
        ret

; A = building type -> A = the deposit it digs (DEP_*), Z if not a mine.
; Changes HL.
mine_kind:
        ld hl,type_dig
        call add_hl_a
        ld a,(hl)
        or a
        ret

; Mine cur_bld, E = deposit kind: is there any under the mine (its 4 cells)?
; Each dig may use one up (1 in 8). -> carry if nothing to dig (wk_idle
; says why: 1 never found any, 2 used up).
mine_dig:
        ld a,e
        ld (md_kind),a
        ld hl,bld_x
        call tab_cb_val
        ld (md_x0),a
        ld hl,bld_y
        call tab_cb
        ld c,(hl)
        ld d,2                  ; the 2 x 2 cells under the mine
mdg_row:
        ld a,(md_x0)
        ld b,a
        ld e,2
mdg_col:
        ld a,b
        cp MAP_W
        jr nc,mdg_next
        ld a,c
        cp MAP_H
        jr nc,mdg_next
        call terrain_ptr
        call dep_at
        ld hl,md_kind
        cp (hl)
        jr z,mdg_found
mdg_next:
        inc b
        dec e
        jr nz,mdg_col
        inc c
        dec d
        jr nz,mdg_row
        ld hl,wk_carry          ; nothing: never had any, or used it up
        call tab_cb_val
        or a
        ld a,1
        jr z,mdg_idle
        inc a
mdg_idle:
        push af
        ld hl,wk_idle
        call tab_cb
        pop af
        ld (hl),a
        scf
        ret
mdg_found:
        call rand               ; 1 in 8: this cell is worked out
        and 7
        jr nz,mdg_ok
        call terrain_ptr
        ld a,(hl)
        and #3F
        ld (hl),a
        ld a,(md_kind)          ; (granite: plain mountain now)
        cp DIG_STONE
        ld a,T_MOUNTAIN
        call z,put_terrain
mdg_ok:
        ld hl,wk_carry          ; (it has dug something)
        call tab_cb
        ld (hl),1
        ld hl,wk_idle
        call tab_cb
        ld (hl),0
        or a
        ret

; A = mine (building), E = deposit kind -> A = cells within its reach that
; still hold some (each dig uses one up 1 time in 8)
mine_cells:
        push af
        ld a,e
        ld (md_kind),a
        xor a
        ld (mc_n),a
        pop af
        push af
        ld hl,bld_x
        call add_hl_a
        ld a,(hl)
        ld (md_x0),a
        pop af
        ld hl,bld_y
        call add_hl_a
        ld c,(hl)
        ld d,2                  ; the 2 x 2 cells mine_dig looks at
mcl_row:
        ld a,(md_x0)
        ld b,a
        ld e,2
mcl_col:
        ld a,b
        cp MAP_W
        jr nc,mcl_next
        ld a,c
        cp MAP_H
        jr nc,mcl_next
        call terrain_ptr
        call dep_at
        ld hl,md_kind
        cp (hl)
        jr nz,mcl_next
        ld hl,mc_n
        inc (hl)
mcl_next:
        inc b
        dec e
        jr nz,mcl_col
        inc c
        dec d
        jr nz,mcl_row
        ld a,(mc_n)
        ret
mc_n:           db 0

ag_f:           db 0
gp_tries:       db 0
ps_kind:        db 0
md_kind:        db 0
md_x0:          db 0
num_signs:      db 0
msg_found_tab:  dw msg_found_coal, msg_found_iron, msg_found_gold, msg_found_granite

; -----------------------------------------------------------------------------
; Settlers and knights
;
; The HQ holds a pool of settlers that slowly grows. Builders, workers,
; carriers and geologists all come from it; knights are kept apart (more
; are trained in Stage 3 from settlers with a sword and shield). A new road
; or a finished guard hut / tower sends someone out from the HQ: a walker
; record (ST_WALK, bld_input = WALK_*, bld_flag = the road or building).

ST_WALK     equ 4           ; bld_state of a walker's record
WAIT_TOOL   equ 3           ; wk_idle of a finished building's worker waiting for a tool
WALK_CARRIER equ 0          ; walker kinds
WALK_KNIGHT equ 1
WALK_ATTACK equ 2           ; a soldier on his way to attack (combat.asm)
WALK_DEFEND equ 3           ; the rival's soldier out fighting him
WALK_RATT   equ 4           ; the rival's soldier attacking you
WALK_YDEF   equ 5           ; your soldier out fighting him
WALK_HOME   equ 6           ; a settler walking back to the HQ (people.asm)
WALK_WORKER equ 7           ; a worker walking out to his building
WAIT_WORKER equ 6           ; wk_idle: finished, no worker yet (people.asm) ...
WORKER_COMING equ 7         ; ... one on his way (these two: >= WAIT_WORKER)
WALK_KHOME  equ 8           ; a soldier walking back from his post (people.asm)
MIL_WAITING equ 0           ; a guard hut / tower's wk_state:
MIL_COMING  equ 1           ;   no knight, one on his way, guarded
MIL_GUARDED equ 2
GROW_BASE   equ 47          ; settler_tick runs every 16 frames (0.32 s): a new
                            ; settler every 47 ticks (15 s) with none at the HQ,
                            ; slowing evenly to 186 (60 s) with 99; storehouses
                            ; speed it up (x 2/3 with one, x 1/3 with four)
KNIGHT_RESERVE equ 2        ; settlers the HQ keeps rather than arm as knights
MAX_SETTLERS equ 99

; A = building type -> Z if it is a guard hut or tower
is_military:
        cp B_GUARD
        ret z
        cp B_TOWER
        ret

; complete_building, for a guard hut or tower: the builder goes home and
; the building waits for a knight (settler_tick sends one)
military_done:
        ld a,(cur_bld)          ; (an empty garrison; its builder has gone
        ld c,a                  ; home already: complete_building)
        call gar_clear
        ld hl,wk_idle           ; (nobody on his way yet)
        call tab_cb
        ld (hl),0
        ld hl,wk_keep           ; (it starts wanting to be full)
        call tab_cb
        ld (hl),0
        ld a,MIL_WAITING
        jp wk_set_state

; Every 16 frames: the pool grows; roads without a carrier and empty guard
; huts / towers get someone sent out (one of each a tick).
settler_tick:
        ld a,(num_stores)       ; grow_acc += 2 + storehouses
        add a,2
        ld hl,(grow_acc)
        call add_hl_a
        ld (grow_acc),hl
        ld a,(settlers)         ; a settler when it reaches
        ld e,a                  ; 2 * (GROW_BASE + n + n*13/32), n = settlers
        ld d,0
        ld l,a
        ld h,0
        add hl,hl               ; n*13 = n*8 + n*4 + n
        add hl,hl
        push hl
        add hl,hl
        pop bc
        add hl,bc
        add hl,de
        srl h                   ; /32
        rr l
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        add hl,de
        ld de,GROW_BASE
        add hl,de
        add hl,hl               ; x 2 (the 2 + storehouses steps)
        ex de,hl
        ld hl,(grow_acc)
        or a
        sbc hl,de
        jr c,st_send            ; not yet
        ld hl,0
        ld (grow_acc),hl
        ld a,(settlers)
        cp MAX_SETTLERS
        jr nc,st_send
        inc a
        ld (settlers),a
        ld a,1
        ld (stock_dirty),a
st_send:
        call militia_make       ; (soldiers: militia_make, train_tick)
        call worker_send        ; (a worker for a finished building: people.asm)
st_roads:
        ld a,(settlers)         ; a road waiting for a carrier?
        or a
        jr z,st_knights
        ld a,(num_segs)
        or a
        jr z,st_knights
        ld b,a
        ld c,0
st_road:
        ld hl,car_state
        call tab_c_val
        cp CS_NONE
        jr nz,st_road_next
        ld hl,seg_len
        call tab_c_val
        or a
        jr z,st_road_next       ; (removed)
        push bc
        ld a,c
        ld (sw_target),a
        ld hl,seg_a             ; he walks to the road's first flag
        call add_hl_a
        ld a,(hl)
        ld e,WALK_CARRIER
        call send_walker
        pop bc
        jr c,st_knights         ; no record free: try later
        ld hl,settlers
        dec (hl)
        ld hl,car_state
        call tab_c
        ld (hl),CS_COMING
        jr st_knights
st_road_next:
        inc c
        djnz st_road
st_knights:
        ld a,(knights)          ; a guard hut or tower waiting for a knight?
        or a
        ret z
        ld a,(num_blds)
        or a
        ret z
        ld b,a
        ld c,0
        ld a,#FF                ; the one with the fewest (inside + coming)
        ld (skn_b),a
        ld (skn_least),a
st_mil:
        ld hl,bld_state
        call tab_c_val
        cp 1
        jr nz,st_mil_next
        ld hl,bld_type
        call tab_c_val
        call is_military
        jr nz,st_mil_next
        push bc                 ; room for one more (inside + coming)?
        call gar_count
        ld b,a
        ld hl,c9_coming         ; (counted: those really on their way)
        call att_call
        add a,b
        ld b,a
        ld hl,k7_want           ; (what it should hold: its setting, garrison.asm)
        call att_call
        cp b
        jr c,skn_full
        jr z,skn_full
        ld a,(skn_least)        ; fewer than the best so far?
        cp b
        jr c,skn_full
        jr nz,skn_take
        call skn_dist           ; as few: nearer the rival?
        ld hl,skn_near
        cp (hl)
        jr nc,skn_full
skn_take:
        ld a,b
        ld (skn_least),a
        call skn_dist
        ld (skn_near),a
        ld a,c
        ld (skn_b),a
skn_full:
        pop bc
st_mil_next:
        inc c
        djnz st_mil
        ld a,(skn_b)            ; send one there
        cp #FF
        ret z
        ld c,a
        push bc
        ld a,c
        ld (sw_target),a
        ld hl,bld_flag          ; he walks to the building's flag
        call add_hl_a
        ld a,(hl)
        ld e,WALK_KNIGHT
        call send_walker
        pop bc
        ret c
        push bc
        call rank_take          ; the best soldier goes (knights > 0)
        inc a
        ld b,a
        ld hl,wk_carry          ; (the walker's record)
        call tab_cb
        ld (hl),b
        pop bc
        ld hl,wk_idle           ; one more on his way
        call tab_c
        inc (hl)
        ld hl,wk_state
        call tab_c_val
        cp MIL_WAITING
        ret nz
        ld (hl),MIL_COMING
        ret
skn_b:          db 0
skn_least:      db 0
skn_near:       db 0

; C = building -> A = its distance from the rival (combat.asm, block 7)
skn_dist:
        ld hl,skn_dist7
        jp call_rival

; A = flag to walk to, E = WALK_* kind, sw_target = road or building:
; a walker record leaves the HQ flag. Carry if no record is free.
send_walker:
        ld (sw_flag),a
        ld a,e
        ld (sw_kind),a
        call find_bld_slot
        ret c
        ld e,a
        ld (cur_bld),a
        ld a,(num_blds)         ; a new record on the end?
        cp e
        jr nz,sw_reuse
        inc a
        ld (num_blds),a
sw_reuse:
        ld a,e
        ld hl,bld_type          ; (the geologist's type: no building tables)
        call add_hl_a
        ld (hl),B_GEO
        ld a,e
        ld hl,bld_state
        call add_hl_a
        ld (hl),ST_WALK
        ld a,e
        ld hl,bld_input
        call add_hl_a
        ld a,(sw_kind)
        ld (hl),a
        ld a,e
        ld hl,bld_flag
        call add_hl_a
        ld a,(sw_target)
        ld (hl),a
        ld a,e
        ld hl,bld_x
        call add_hl_a
        ld (hl),#F0
        ld a,e
        ld hl,bld_y
        call add_hl_a
        ld (hl),#F0
        ld a,e
        ld hl,wk_sub
        call add_hl_a
        ld (hl),0
        ld a,e
        ld hl,wk_carry
        call add_hl_a
        ld (hl),0
        ld a,e
        ld hl,wk_x
        call add_hl_a
        ld a,(flag_x)
        ld (hl),a
        ld a,e
        ld hl,wk_y
        call add_hl_a
        ld a,(flag_y)
        ld (hl),a
        ld a,(sw_flag)
        ld hl,flag_x
        call add_hl_a
        ld b,(hl)
        ld a,(sw_flag)
        ld hl,flag_y
        call add_hl_a
        ld c,(hl)
        call geo_go             ; (sets the target, WS_OUT)
        ld a,1
        ld (spr_recalc),a
        or a
        ret

; Walker cur_bld: on its way; when it gets there it takes up its job.
walk_update:
        ld hl,bld_input         ; attackers and defenders: combat.asm
        call tab_cb_val
        cp WALK_ATTACK
        jr c,wlk_ours
        cp WALK_HOME
        ld hl,c8_walker
        jp c,att_call
wlk_ours:
        call step_walker
        ret nc
        ld hl,bld_flag
        call tab_cb
        ld c,(hl)               ; C = its road or building
        ld hl,bld_input
        call tab_cb_val
        cp WALK_KNIGHT
        jr z,wa_knight
        cp WALK_HOME            ; home: one more free settler
        jr z,wa_back
        cp WALK_WORKER
        jp z,wa_worker
        cp WALK_KHOME           ; a soldier back from his post: his rank
        jp z,wa_no_post
wa_carrier:
        ld hl,car_state         ; a carrier: is his road still there?
        call tab_c_val
        cp CS_COMING
        jr nz,wa_back
        ld hl,seg_len
        call tab_c_val
        or a
        jr z,wa_back
        ld hl,car_pos           ; he starts at the first flag
        call tab_c
        ld (hl),0
        ld hl,car_target
        call tab_c
        ld (hl),0
        ld hl,car_state
        call tab_c
        ld (hl),CS_IDLE
        jr wa_done
wa_back:
        ld hl,settlers          ; no job after all: back to the pool
        inc (hl)
        jr wa_done
wa_knight:
        ld hl,bld_state         ; is his guard hut / tower still there?
        call tab_c_val
        cp 1
        jr nz,wa_no_post
        ld hl,bld_type
        call tab_c_val
        call is_military
        jr nz,wa_no_post
        ld hl,wk_idle           ; one fewer on the way
        call tab_c_val
        or a
        jr z,wa_in
        dec (hl)
wa_in:
        ld hl,wk_carry          ; in he goes, with his rank, rested
        call tab_cb_val
        ld (ga_r),a
        call gar_maxhp
        ld (ga_h),a
        call gar_add
        ld hl,wk_state
        call tab_c_val
        cp MIL_GUARDED
        jr z,wa_done            ; (it was guarded already)
        ld (hl),MIL_GUARDED
        ld hl,bld_state         ; free this record first: military_claims redraws the view
        call tab_cb
        ld (hl),2
        ld a,c                  ; the land is yours
        ld (cur_bld),a
        ld hl,bld_type
        call add_hl_a
        ld a,(hl)
        call military_claims
        ld hl,msg_guarded
        jp set_message
wa_no_post:
        ld hl,wk_carry          ; back to the HQ, with his rank
        call tab_cb_val
        call rank_back
wa_done:
        ld hl,bld_state         ; his record is free again
        call tab_cb
        ld (hl),2
        ld a,1
        ld (spr_recalc),a
        ret

; Demolishing building dm_b: whoever was in it goes back to the HQ
dm_people:
        ld a,(dm_b)
        ld hl,bld_state
        call add_hl_a
        ld a,(hl)
        or a
        jr nz,dmp_built
        ld a,(dm_b)             ; a site: its builder, if he had set off
        ld hl,wk_idle
        call add_hl_a
        ld a,(hl)
        or a
        ret z
        jr dmp_settler
dmp_built:
        ld a,(dm_b)
        ld hl,bld_type
        call add_hl_a
        ld a,(hl)
        cp B_STOREHOUSE         ; (nobody lives in a storehouse
        ret z
        cp B_TRAINING           ; or a training ground)
        ret z
        call is_military
        jr nz,dmp_settler       ; an ordinary building: its worker
        ld a,(dm_b)             ; guard hut / tower: its soldier, if any
        ld hl,wk_state
        call add_hl_a
        ld a,(hl)
        cp MIL_GUARDED
        ret nz
        ld a,(dm_b)             ; all of them go back to the HQ
        ld c,a
        jp gar_home
dmp_settler:
        ld a,(dm_b)             ; he walks home (none yet, or still on his
        ld hl,wk_idle           ; way: nobody to send)
        call add_hl_a
        ld a,(hl)
        cp WAIT_WORKER
        ret nc
        jp dmb_go_home

settlers:       db 12
knights:        db 3            ; soldiers in the HQ (all ranks: rank_n)

; -----------------------------------------------------------------------------
; Soldiers: ranks 0 Militia, 1 Footman, 2 Man-at-Arms, 3 Knight, 4 Paladin
NUM_RANKS   equ 5
rank_n:         db 0, 3, 0, 0, 0        ; in the HQ (you start with 3 footmen)
mil_pri:        db 2, 2, 2, 2, 2        ; MILITARY page: 0 never ... 4 most
mil_make:       db 0, 0, 0, 0, 0        ; how many more to make
; what each rank needs besides a settler: bit 0 staff, 1 sword, 2 shield,
; 3 helm (militia: any spare tool)
rank_need:      db 0, 1, 2, 6, 14
need_goods:     db G_STAFF, G_SWORD, G_SHIELD, G_HELM
; training time in units of 32 frames (0.64 s): 20 s, 50 s, 1:20, 2:00
train_time:     db 0, 31, 78, 125, 188

; -> A = the best rank in the HQ, left there (carry if there is none)
rank_best:
        call rank_take
        ret c
        push af
        call rank_give
        pop af
        ret

; Through far_main from block 7: building C of yours is taken by the rival.
; It goes from your lists (its tiles are put back as the rival's), with its
; flag and roads.
lose_bld:
        ld a,c
        ld (dm_b),a
        ld hl,bld_flag
        call add_hl_a
        ld a,(hl)
        ld (lb_f),a
        call gar_clear
        ld hl,msg_lost_bld
        ld (dm_msg),hl
        call dm_remove
        ld a,(lb_f)
        ld (rmf_f),a
        call remove_flag
        jp compute_routes
lb_f:           db 0

; Through far_main from block 7: your building / site C on land the rival
; has taken burns down (its people go home)
burn_bld:
        ld a,c
        ld (dm_b),a
        ld hl,bld_state
        call add_hl_a
        ld a,(hl)
        or a
        jr nz,bb_built
        ld hl,bld_slot          ; (a site: its slot is free again)
        call tab_c_val
        ld hl,site_used
        call add_hl_a
        ld (hl),0
bb_built:
        ld hl,msg_burnt
        ld (dm_msg),hl
        jp dm_remove
; ... and flag A of yours there, with its roads
burn_flag:
        ld (rmf_f),a
        call remove_flag
        jp compute_routes

; -> A = the best rank in the HQ, taken out (carry if there is none)
rank_take:
        ld hl,rank_n+NUM_RANKS-1
        ld b,NUM_RANKS
rtk_loop:
        ld a,(hl)
        or a
        jr nz,rtk_found
        dec hl
        djnz rtk_loop
        scf
        ret
rtk_found:
        dec (hl)
        ld hl,knights
        dec (hl)
        ld a,b
        dec a
        ret                     ; (carry clear)

; A = rank + 1 (0: not known, a militiaman): one more in the HQ
rank_back:
        or a
        jr z,rank_give
        dec a
; A = rank: one more in the HQ
rank_give:
        ld hl,rank_n
        call add_hl_a
        inc (hl)
        ld hl,knights
        inc (hl)
        ld a,1
        ld (stock_dirty),a
        ret

; A = rank -> carry if its equipment is not all in the store
rank_can:
        ld hl,rank_need
        call add_hl_a
        ld c,(hl)
        ld hl,need_goods
        ld b,4
rkc_loop:
        srl c
        jr nc,rkc_next
        ld a,(hl)
        push hl
        ld hl,stock
        call add_hl_a
        ld a,(hl)
        pop hl
        or a
        scf
        ret z
rkc_next:
        inc hl
        djnz rkc_loop
        or a
        ret

; A = rank: take its equipment out of the store
rank_use:
        ld hl,rank_need
        call add_hl_a
        ld c,(hl)
        ld hl,need_goods
        ld b,4
rus_loop:
        srl c
        jr nc,rus_next
        ld a,(hl)
        push hl
        ld hl,stock
        call add_hl_a
        dec (hl)
        pop hl
rus_next:
        inc hl
        djnz rus_loop
        ld a,1
        ld (stock_dirty),a
        ret

; Every 16 frames (settler_tick): militia ordered, a priority above 0, a
; settler to spare and a spare tool -> a militiaman in the HQ at once
militia_make:
        ld a,(mil_make)
        or a
        ret z
        ld a,(mil_pri)
        or a
        ret z
        ld a,(settlers)
        cp KNIGHT_RESERVE+1
        ret c
        ld b,G_PLIERS-G_SHOVEL+1    ; the tool the store has most of
        ld c,G_SHOVEL
        ld d,0
        ld e,0
mlm_tool:
        ld hl,stock
        call tab_c_val
        cp d
        jr c,mlm_next
        jr z,mlm_next
        ld d,a
        ld e,c
mlm_next:
        inc c
        djnz mlm_tool
        ld a,e
        or a
        ret z                   ; no tools at all
        ld hl,stock
        call add_hl_a
        dec (hl)
        ld hl,settlers
        dec (hl)
        ld hl,mil_make
        dec (hl)
        xor a
        jp rank_give

; Every 32 frames: the training grounds. One that is training counts down
; (its wk_carry = rank + 1, wk_timer = time left); one that is free starts
; the next soldier the orders ask for.
train_tick:
        ld a,(num_blds)
        or a
        ret z
        ld b,a
        ld c,0
trt_loop:
        push bc
        call trt_one
        pop bc
        inc c
        djnz trt_loop
        ret
trt_one:
        ld hl,bld_state
        call tab_c_val
        cp 1
        ret nz
        ld hl,bld_type
        call tab_c_val
        call is_military
        jp z,gar_tick           ; (people.asm: extra soldiers leave)
        cp B_TRAINING
        ret nz
        ld hl,wk_carry
        call tab_c_val
        or a
        jr z,trt_free
        ld hl,wk_timer          ; training: count down
        call tab_c
        dec (hl)
        ret nz
        ld hl,wk_carry          ; finished: a soldier for the HQ
        call tab_c_val
        ld (hl),0
        dec a
        call rank_give
        ld a,1
        ld (info_dirty),a
        ld hl,msg_trained
        jp set_message
trt_free:
        ld a,(settlers)
        cp KNIGHT_RESERVE+1
        ret c
        push bc
        call train_pick
        pop bc
        ret c
        ld (trt_r),a
        push bc
        call rank_use
        pop bc
        ld hl,settlers
        dec (hl)
        ld a,(trt_r)
        ld hl,mil_make
        call add_hl_a
        dec (hl)
        ld a,(trt_r)
        ld hl,train_time
        call add_hl_a
        ld b,(hl)
        ld hl,wk_timer
        call tab_c
        ld (hl),b
        ld a,(trt_r)
        inc a
        ld b,a
        ld hl,wk_carry
        call tab_c
        ld (hl),b
        ld a,1
        ld (info_dirty),a
        ret
trt_r:          db 0

; -> A = the rank (1-4) to train next, carry if none: the highest
; priority with some ordered and its equipment in the store, taking turns
train_pick:
        ld a,#FF
        ld (tpk_best),a
        xor a
        ld (tpk_bpri),a
        ld a,(tpk_turn)
        ld (tpk_r),a
        ld b,NUM_RANKS-1
tpk_loop:
        push bc
        ld a,(tpk_r)            ; the next rank in turn (1-4)
        inc a
        cp NUM_RANKS
        jr c,tpk_in
        ld a,1
tpk_in:
        ld (tpk_r),a
        ld hl,mil_pri
        call add_hl_a
        ld a,(tpk_bpri)
        cp (hl)
        jr nc,tpk_skip          ; not higher than the best so far
        ld a,(tpk_r)
        ld hl,mil_make
        call add_hl_a
        ld a,(hl)
        or a
        jr z,tpk_skip
        ld a,(tpk_r)
        call rank_can
        jr c,tpk_skip
        ld a,(tpk_r)
        ld (tpk_best),a
        ld hl,mil_pri
        call add_hl_a
        ld a,(hl)
        ld (tpk_bpri),a
tpk_skip:
        pop bc
        djnz tpk_loop
        ld a,(tpk_best)
        cp #FF
        scf
        ret z
        ld (tpk_turn),a
        or a
        ret
tpk_best:       db 0

; -----------------------------------------------------------------------------
; Garrisons. Slot k (0-3) of building C: rank + 1 (0 = empty) in
; wk_x + k*MAX_BLD, hit points in wk_sub + k*MAX_BLD. wk_idle = coming.
GAR_N       equ 6           ; soldiers a tower holds (a guard hut 3)
rank_hp:        db 10, 25, 50, 75, 100
ga_r:           db 0            ; rank + 1
ga_h:           db 0            ; hit points
gtk_p:          dw 0


; A = rank + 1 -> A = that rank's most hit points
gar_maxhp:
        dec a
        ld hl,rank_hp
add_hl_a_val:
        call add_hl_a
        ld a,(hl)
        ret

; C = building -> A = soldiers inside (BC kept)
gar_count:
        push bc
        ld hl,wk_x
        call tab_c
        ld de,MAX_BLD
        ld bc,GAR_N*256
gcn_loop:
        ld a,(hl)
        or a
        jr z,gcn_none
        inc c
gcn_none:
        add hl,de
        djnz gcn_loop
        ld a,c
        pop bc
        ret

; C = building: ga_r, ga_h into a free slot (BC kept)
gar_add:
        push bc
        ld hl,wk_x
        call tab_c
        ld de,MAX_BLD
        ld b,GAR_N
gad_loop:
        ld a,(hl)
        or a
        jr z,gad_put
        add hl,de
        djnz gad_loop
        pop bc
        ret
gad_put:
        ld a,(ga_r)
        ld (hl),a
        ld de,GAR_N*MAX_BLD
        add hl,de
        ld a,(ga_h)
        ld (hl),a
        pop bc
        ret

; C = building: take out its best soldier -> ga_r, ga_h; carry if empty
gar_take:
        push bc
        ld hl,wk_x
        call tab_c
        ld de,MAX_BLD
        ld b,GAR_N
        xor a
        ld (ga_r),a
gtk_loop:
        ld a,(ga_r)
        cp (hl)
        jr nc,gtk_next
        ld a,(hl)
        ld (ga_r),a
        ld (gtk_p),hl
gtk_next:
        add hl,de
        djnz gtk_loop
        pop bc
        ld a,(ga_r)
        or a
        scf
        ret z
        ld hl,(gtk_p)
        ld (hl),0
        ld de,GAR_N*MAX_BLD
        add hl,de
        ld a,(hl)
        ld (ga_h),a
        or a
        ret

; for block 7 (far_main): C = building -> B = rank + 1, C = hit points of
; its best soldier, taken out; carry if empty
gar_take_r:
        call gar_take
        ld a,(ga_r)
        ld b,a
        ld a,(ga_h)
        ld c,a
        ret

; C = building: empty it (nobody inside, nobody coming)
gar_clear:
        ld hl,wk_idle
        call tab_c
        ld (hl),0
        ld hl,wk_x
        call tab_c
        ld de,MAX_BLD
        ld b,GAR_N
gcl_loop:
        ld (hl),0
        add hl,de
        djnz gcl_loop
        ret

; C = building: everyone inside goes back to the HQ
gar_home:
        call gar_take
        ret c
        ld a,(ga_r)
        push bc
        call rank_back
        pop bc
        jr gar_home

; C = guard hut / tower: every 64 frames each soldier inside gets 1 hit
; point back (to his rank's most)
gar_heal:
        ld a,(frame_count)
        and 32
        ret z
        ld hl,wk_x
        call tab_c
        ld b,GAR_N
ghl_loop:
        push bc
        push hl
        ld a,(hl)
        or a
        jr z,ghl_next
        call gar_maxhp
        pop hl
        push hl
        ld de,GAR_N*MAX_BLD
        add hl,de
        cp (hl)
        jr z,ghl_next
        jr c,ghl_next
        inc (hl)
ghl_next:
        pop hl
        ld de,MAX_BLD
        add hl,de
        pop bc
        djnz ghl_loop
        ret

; Through far_main from block 7: A = the start flag, B = rank + 1, C = hit
; points, D, E = the target cell: a soldier walks there to attack.
; Carry if no record was free.
att_spawn:
        ld (as_f),a
        ld (as_rc),bc
        ld (as_de),de
        ld a,(att_tg)           ; (his target: RVM index or #FE the HQ)
        ld (sw_target),a
        ld a,(att_kind)         ; (yours, or the rival's)
        ld e,a
        xor a                   ; (from the HQ flag; moved below)
        call send_walker
        ret c
        ld a,(cur_bld)
        ld e,a
        ld a,(as_f)             ; he starts at his building's flag
        ld hl,flag_x
        call add_hl_a
        ld b,(hl)
        ld a,(as_f)
        ld hl,flag_y
        call add_hl_a
        ld c,(hl)
        ld a,e
        ld hl,wk_x
        call add_hl_a
        ld (hl),b
        ld a,e
        ld hl,wk_y
        call add_hl_a
        ld (hl),c
        ld a,e
        ld hl,wk_carry
        call add_hl_a
        ld a,(as_rc+1)
        ld (hl),a
        ld a,e
        ld hl,wk_idle
        call add_hl_a
        ld a,(as_rc)
        ld (hl),a
        ld a,(as_de+1)          ; B, C = the target
        ld b,a
        ld a,(as_de)
        ld c,a
        call geo_go
        or a
        ret
as_f:           db 0
; Through far_main from block 7: -> A = a new walker record for a defender
; (block 7 puts him in place), carry if none is free
def_spawn:
        ld a,(att_kind)
        ld e,a
        xor a
        call send_walker
        ld a,(cur_bld)
        ret
; Through far_main from block 7: a rival guard hut / tower taken. A = type,
; B, C = top-left, D = the winner's rank + 1, E = his hit points: it becomes
; yours, with him inside, and the land is shared out again.
cap_take:
        ld (ct_t),a
        ld a,d
        ld (ga_r),a
        ld a,e
        ld (ga_h),a
        push bc
        call find_bld_slot
        ld (pb_idx),a
        ld (cur_bld),a
        pop bc
        ret c
        push bc
        inc b                   ; its flag becomes one of yours
        inc c
        inc c
        call add_flag
        ld (ab_flag),a
        pop bc
        ld a,(ct_t)
        ld e,a
        ld hl,type_tile
        call add_hl_a
        ld d,(hl)
        call place_building
        ld a,(cur_bld)
        ld c,a
        call gar_clear
        call gar_add
        ld hl,wk_state
        call tab_c
        ld (hl),MIL_GUARDED
        call compute_routes
        ld a,(ct_t)
        jp military_claims
ct_t:           db 0
as_rc:          dw 0
as_de:          dw 0

; From the game's code: HL = a routine in block 7 (combat.asm), with
; num_blds and knights copied where block 7 can see them
att_call:
        ld a,(num_flags)
        ld (cb_nf),a
        ld a,(num_blds)
        ld (cb_nb),a
        ld a,(knights)
        ld (cb_kn),a
        jp call_rival
tpk_bpri:       db 0
tpk_r:          db 0
tpk_turn:       db 0
grow_acc:       dw 0
sw_flag:        db 0
sw_kind:        db 0
sw_target:      db 0

; B, C = top-left, D = first tile: show a 2x2 building. Preserves BC.
set_bld_tiles:
        call obj_ptr
        ld (hl),d
        inc hl
        inc d
        ld (hl),d
        inc d
        push de
        ld de,MAP_W-1
        add hl,de
        pop de
        ld (hl),d
        inc hl
        inc d
        ld (hl),d
        call refresh_cell
        inc b
        call refresh_cell
        inc c
        call refresh_cell
        dec b
        call refresh_cell
        dec c
        ret

; A = building -> A = planks + stone it needs in total
bld_total_need:
        ld e,a
        ld hl,bld_need_p
        call add_hl_a
        ld d,(hl)
        ld a,e
        ld hl,bld_need_s
        call add_hl_a
        ld a,(hl)
        add a,d
        ret

bld_have_ptr:
        ld a,(cur_bld)
        ld hl,bld_have
        jp add_hl_a

; A = building, B, C = cell -> carry clear if the cell is part of it
; (used by the panel). find_bld_at: B, C -> A = building or carry.
find_bld_at:
        ld a,(num_blds)
        or a
        scf
        ret z
        ld d,a
        ld e,0
fba_loop:
        ld a,e
        ld hl,bld_x
        call add_hl_a
        ld a,b
        sub (hl)
        cp 2
        jr nc,fba_next
        ld a,e
        ld hl,bld_y
        call add_hl_a
        ld a,c
        sub (hl)
        cp 2
        jr nc,fba_next
        ld a,e
        or a
        ret
fba_next:
        inc e
        dec d
        jr nz,fba_loop
        scf
        ret

; Every 16 frames the HQ sends one plank or stone towards a site that still
; needs it, if the HQ has it and the site can be reached by road.
hq_dispatch:
        ld a,1                  ; sawmill sites first, so planks keep coming
        call hd_round
        ret nc
        xor a                   ; then any site
        call hd_round
        ret nc
        jp hq_supply            ; nothing needed: hand out stored goods

; A = 1: sawmill sites only. Carry clear if something was sent.
hd_round:
        ld (hd_saw_only),a
        ld c,0
hd_loop:
        push bc
        ld a,c
        ld (hd_k),a
        call hd_try
        pop bc
        ret nc                  ; sent something: that's all for now
        inc c
        ld a,c
        cp MAX_SITES
        jr nz,hd_loop
        scf
        ret

; Every 64 frames: send one stored good that a working building uses (logs
; to a sawmill, grain to a mill, ...) if one can be reached and has room.
hq_supply:
        ld a,(frame_count)
        and 63
        ret nz
        ld b,NUM_GOODS
hs_loop:
        push bc
        ld a,(hs_next)          ; take turns over the goods types
        inc a
        cp NUM_GOODS+1
        jr c,hs_have_type
        ld a,1
hs_have_type:
        ld (hs_next),a
        call hs_try
        pop bc
        ret nc
        djnz hs_loop
        ret

; carry clear if one good of type hs_next was sent
hs_try:
        ld a,(hs_next)
        ld hl,stock
        call add_hl_a
        ld a,(hl)
        or a
        scf
        ret z
        ld a,(hs_next)
        ld hl,good_net
        call add_hl_a
        ld a,(hl)
        cp #FF
        scf
        ret z
        ld (id_net),a
        ld e,0                  ; net_dist[net][HQ flag]
        call row_off
        ld de,net_dist
        add hl,de
        ld a,(hl)
        cp #FF
        scf
        ret z
        call net_short
        ret c
        ld a,(hs_next)
        ld c,a
        xor a
        call pile_push
        ret c
        ld a,(hs_next)
        ld hl,stock
        call add_hl_a
        dec (hl)
        ld a,1
        ld (stock_dirty),a
        or a
        ret

; Carry clear if the consumers of network id_net still need more than the
; goods of that network already on their way (carried, or on a flag).
net_short:
        xor a
        ld (nsh_need),a
        ld a,(num_blds)
        or a
        scf
        ret z
        ld b,a
        ld c,0
nsh_bld:
        ld hl,bld_state
        call tab_c_val
        cp 1
        jr nz,nsh_bnext
        ld a,(id_net)
        call net_input
        jr nz,nsh_bnext
        ld a,PROC_CAP           ; room inside
        sub (hl)
        jr c,nsh_bnext
        ld hl,nsh_need
        add a,(hl)
        ld (hl),a
nsh_bnext:
        inc c
        djnz nsh_bld
        ld a,(num_segs)         ; less what carriers hold
        or a
        jr z,nsh_piles
        ld b,a
        ld c,0
nsh_car:
        ld hl,car_state
        call tab_c_val
        cp CS_DELIVER
        jr nz,nsh_cnext
        ld hl,car_item
        call tab_c_val
        call nsh_count
nsh_cnext:
        inc c
        djnz nsh_car
nsh_piles:
        ld a,(num_flags)        ; and what waits on the flags
        or a
        jr z,nsh_end
        ld b,a
        ld c,0
nsh_flag:
        ld hl,flag_goods
        call tab_c_val
        or a
        jr z,nsh_fnext
        push bc
        ld b,a
        ld a,c
        call pile_ptr
nsh_item:
        ld a,(hl)
        push hl
        call nsh_count
        pop hl
        inc hl
        djnz nsh_item
        pop bc
nsh_fnext:
        inc c
        djnz nsh_flag
nsh_end:
        ld a,(nsh_need)
        cp 1                    ; (carry if nothing is missing)
        ret

; A = goods byte on its way: one less needed if it is for network id_net
nsh_count:
        cp TAG_ONE
        ret nc                  ; (addressed to a site or the HQ)
        and GT_MASK
        ld hl,good_net
        call add_hl_a
        ld a,(id_net)
        cp (hl)
        ret nz
        ld hl,nsh_need
        ld a,(hl)
        or a
        ret z
        dec (hl)
        ret
nsh_need:       db 0

; carry clear if something was sent to site slot hd_k
hd_try:
        ld a,(hd_k)
        ld hl,site_used
        call add_hl_a
        ld a,(hl)
        or a
        scf
        ret z
        ld a,(hd_k)             ; site_dist[slot][HQ flag]
        ld e,0
        call row_off
        ld de,site_dist
        add hl,de
        ld a,(hl)
        cp #FF
        scf
        ret z
        ld a,(hd_k)
        ld hl,site_bld
        call add_hl_a
        ld a,(hl)
        ld (hd_b),a
        ld a,(hd_saw_only)
        or a
        jr z,hd_any_site
        ld a,(hd_b)
        ld hl,bld_type
        call add_hl_a
        ld a,(hl)
        cp B_SAWMILL
        scf
        ret nz
hd_any_site:
        ld a,(hd_b)
        ld hl,bld_sent_p        ; planks still to send?
        call add_hl_a
        ld e,(hl)
        ld a,(hd_b)
        ld hl,bld_need_p
        call add_hl_a
        ld a,e
        cp (hl)
        jr nc,hd_stone
        ld a,(stock+G_PLANK)
        or a
        jr z,hd_stone
        ld c,G_PLANK
        call hd_send
        ret c
        ld hl,stock+G_PLANK
        dec (hl)
        ld a,(hd_b)
        ld hl,bld_sent_p
        call add_hl_a
        inc (hl)
        jr hd_sent
hd_stone:
        ld a,(hd_b)
        ld hl,bld_sent_s
        call add_hl_a
        ld e,(hl)
        ld a,(hd_b)
        ld hl,bld_need_s
        call add_hl_a
        ld a,e
        cp (hl)
        ccf
        ret c                   ; all stone sent
        ld a,(stock+G_STONE)
        or a
        scf
        ret z
        ld c,G_STONE
        call hd_send
        ret c
        ld hl,stock+G_STONE
        dec (hl)
        ld a,(hd_b)
        ld hl,bld_sent_s
        call add_hl_a
        inc (hl)
hd_sent:
        ld a,1
        ld (stock_dirty),a
        or a
        ret

; C = goods type: put it on the HQ flag addressed to site slot hd_k
hd_send:
        ld a,(hd_k)             ; (slot + 1) * TAG_ONE
        inc a
        add a,a
        add a,a
        add a,a
        add a,a
        add a,a
        or c
        ld c,a
        xor a
        jp pile_push

bld_input_ptr:
        ld a,(cur_bld)
        ld hl,bld_input
        jp add_hl_a

; Starting work: a toolmaker picks which tool, a weaponsmith which weapon
; (pv_enough; kept in wk_carry until it is put out)
pv_product:
        ld a,(wu_type)
        cp B_WEAPONSMITH
        jr z,pp_weapon
        cp B_TOOLMAKER
        ret nz
        ld a,(pe_pick)
        sub G_SHOVEL
        ld hl,tool_order
pp_ordered:
        ld b,a
        ld a,(pe_ord)           ; an ordered one: one fewer to make
        or a
        jr z,pp_tool
        ld a,b
        call add_hl_a
        ld a,(hl)
        or a
        jr z,pp_tool
        dec (hl)
        ld a,1
        ld (tools_dirty),a
pp_tool:
        ld a,(pe_pick)          ; (chosen by pv_enough)
        jr pp_keep
pp_weapon:
        ld a,(pe_pick)
        call arm_row
        ld hl,arm_order
        jr pp_ordered
pp_keep:
        push af
        ld hl,wk_carry
        call tab_cb
        pop af
        ld (hl),a
        ret

; Toolmakers and smelters: carry (and wk_idle = IDLE_ENOUGH) if there is
; already enough of what they make. A toolmaker's choice -> pe_pick.
pv_enough:
        ld a,(wu_type)
        cp B_TOOLMAKER
        jr z,pe_tool
        cp B_WEAPONSMITH
        jr z,pe_weapon
        cp B_SMELTER
        jr z,pe_bar
        cp B_GSMELTER
        jr z,pe_bar
        ld hl,type_out          ; others: is the store full of their product?
        call add_hl_a
        ld a,(hl)
        or a
        jr z,pe_go
        cp P_MADE
        jr z,pe_go
        call full_unwanted
        jr nc,pe_go
        ld b,IDLE_FULL
        jr pe_set
pe_bar:
        ld hl,type_out
        call add_hl_a
        ld a,(hl)
        ld hl,stock
        call add_hl_a
        ld a,(hl)
        cp BAR_ENOUGH
        jr nc,pe_stop
        jr pe_go
pe_weapon:
        call choose_weapon
        jr pe_chosen
pe_tool:
        call choose_tool
pe_chosen:
        jr c,pe_stop
        ld (pe_pick),a
        ld a,(cht_ord)
        ld (pe_ord),a
pe_go:
        ld hl,wk_idle
        call tab_cb
        ld (hl),0
        or a
        ret
pe_stop:
        ld b,IDLE_ENOUGH
pe_set:
        ld hl,wk_idle
        call tab_cb
        ld (hl),b
        scf
        ret
pe_pick:        db 0
pe_ord:         db 0            ; 1: pe_pick came from the orders

; -> A = the tool to make next, carry if none is wanted. First a tool that
; finished buildings are waiting for (more of them than are already being
; made or on their way); then, of the tools with fewer than TOOL_ENOUGH
; stored, being made or on their way, the one with the highest priority
; (tool_pri, 0 = never), taking turns between equal ones.
choose_tool:
        xor a
        ld (cht_ord),a
        ld a,(num_blds)
        or a
        jr z,cht_pri
        ld b,a
        ld c,0
cht_loop:
        ld hl,bld_state
        call tab_c_val
        cp 1
        jr nz,cht_next
        ld hl,wk_idle
        call tab_c_val
        cp WAIT_TOOL
        jr nz,cht_next
        ld hl,bld_type
        call tab_c_val
        ld hl,type_tool
        call add_hl_a
        ld a,(hl)
        or a
        jr z,cht_next
        push bc
        ld (cht_t),a
        call tool_waiting
        ld (cht_n),a
        ld a,(cht_t)
        call tool_have
        ld hl,cht_n
        cp (hl)                 ; carry if fewer than are waiting
        pop bc
        jr nc,cht_next
        ld a,(cht_t)            ; make one of those
        or a
        ret
cht_next:
        inc c
        djnz cht_loop
        jr cht_pri
cht_pri:
        ld a,#FF
        ld (cht_best),a
        xor a
        ld (cht_bpri),a
        ld a,(tool_turn)
        ld (cht_t),a
        ld b,NUM_TOOLS
cht_scan:
        push bc
        ld a,(cht_t)            ; the next tool in turn
        inc a
        cp G_STAFF+1
        jr c,cht_in
        ld a,G_SHOVEL
cht_in:
        ld (cht_t),a
        sub G_SHOVEL
        ld hl,tool_pri
        call add_hl_a
        ld a,(cht_bpri)
        cp (hl)
        jr nc,cht_skip          ; not higher than the best so far
        ld a,(cht_t)            ; and only if some are ordered
        sub G_SHOVEL
        ld hl,tool_order
        call add_hl_a
        ld a,(hl)
        or a
        jr z,cht_skip
        ld a,(cht_t)
        ld (cht_best),a
        sub G_SHOVEL
        ld hl,tool_pri
        call add_hl_a
        ld a,(hl)
        ld (cht_bpri),a
cht_skip:
        pop bc
        djnz cht_scan
        ld a,(cht_best)
        cp #FF
        scf
        ret z
        ld (tool_turn),a
        ld a,1
        ld (cht_ord),a
        ld a,(tool_turn)
        or a
        ret
cht_ord:        db 0
cht_t:          db 0
cht_n:          db 0
cht_best:       db 0
cht_bpri:       db 0

; A = tool -> A = finished buildings whose worker is waiting for one; for a
; weapon, the soldiers still to make (MILITARY page) that need one (99 at most)
tool_waiting:
        ld (tc_t),a
        call arm_row
        jr nc,tw_arm
        ld e,0
        ld a,(num_blds)
        or a
        jr z,tw_done
        ld b,a
        ld c,0
tw_loop:
        ld hl,bld_state
        call tab_c_val
        cp 1
        jr nz,tw_next
        ld hl,wk_idle
        call tab_c_val
        cp WAIT_TOOL
        jr nz,tw_next
        ld hl,bld_type
        call tab_c_val
        ld hl,type_tool
        call add_hl_a
        ld a,(tc_t)
        cp (hl)
        jr nz,tw_next
        inc e
tw_next:
        inc c
        djnz tw_loop
tw_done:
        ld a,e
        ret
tw_arm:
        ld hl,arm_bits          ; its bit in rank_need
        call add_hl_a
        ld d,(hl)
        ld e,0
        ld b,NUM_RANKS
        ld c,0
twa_loop:
        ld hl,rank_need
        call tab_c_val
        and d
        jr z,twa_next
        ld hl,mil_make
        call tab_c_val
        add a,e
        jr c,twa_most
        cp 100
        jr c,twa_ok
twa_most:
        ld a,99
twa_ok:
        ld e,a
twa_next:
        inc c
        djnz twa_loop
        ld a,e
        ret

; A = goods type -> A = its row on the ARMOUR page (0-2), carry if not a
; weapon. Changes B, C, HL.
arm_row:
        ld hl,arm_goods
        ld bc,3*256
ar_loop:
        cp (hl)
        jr z,ar_got
        inc hl
        inc c
        djnz ar_loop
        scf
        ret
ar_got:
        ld a,c
        or a
        ret

; -> A = the weapon a weaponsmith makes next, carry if none is wanted: first
; one soldiers still to make need (more than are stored, being made or on
; the roads); then, of the ordered ones (ARMOUR page), the highest priority,
; taking turns between equal ones
choose_weapon:
        xor a
        ld (cht_ord),a
        ld c,a
cw_need:
        ld a,c
        ld hl,arm_goods
        call add_hl_a
        ld a,(hl)
        ld (cht_t),a
        push bc
        call tool_waiting
        ld (cht_n),a
        ld a,(cht_t)
        call tool_have
        ld hl,cht_n
        cp (hl)                 ; carry if fewer than are needed
        pop bc
        jr nc,cw_next
        ld a,(cht_t)
        or a
        ret
cw_next:
        inc c
        ld a,c
        cp 3
        jr nz,cw_need
        ld a,#FF
        ld (cht_best),a
        xor a
        ld (cht_bpri),a
        ld a,(arm_turn)
        ld c,a
        ld b,3
cw_scan:
        inc c                   ; the next row in turn
        ld a,c
        cp 3
        jr c,cw_in
        ld c,0
cw_in:
        ld hl,arm_order         ; only if some are ordered
        call tab_c_val
        or a
        jr z,cw_skip
        ld hl,arm_pri
        call tab_c_val
        ld hl,cht_bpri
        cp (hl)
        jr c,cw_skip
        jr z,cw_skip            ; (not higher than the best so far)
        ld (hl),a
        ld a,c
        ld (cht_best),a
cw_skip:
        djnz cw_scan
        ld a,(cht_best)
        cp #FF
        scf
        ret z
        ld (arm_turn),a
        ld hl,arm_goods
        call add_hl_a
        ld a,1
        ld (cht_ord),a
        ld a,(hl)
        or a
        ret

; A = tool -> A = toolmakers at work on one
tool_making:
        ld (tc_t),a
        ld e,0
        ld a,(num_blds)
        or a
        jr z,tm_done
        ld b,a
        ld c,0
tm_loop:
        ld hl,bld_state
        call tab_c_val
        cp 1
        jr nz,tm_next
        ld hl,bld_type
        call tab_c_val
        cp B_TOOLMAKER
        jr z,tm_maker
        cp B_WEAPONSMITH
        jr nz,tm_next
tm_maker:
        ld hl,wk_state
        call tab_c_val
        cp 1
        jr nz,tm_next
        ld hl,wk_carry
        call tab_c
        ld a,(tc_t)
        cp (hl)
        jr nz,tm_next
        inc e
tm_next:
        inc c
        djnz tm_loop
tm_done:
        ld a,e
        ret

; A = goods type -> A = how many are on the roads: carried, or on a flag
goods_out:
        ld (tc_t),a
        ld e,0
        ld a,(num_segs)
        or a
        jr z,go_piles
        ld b,a
        ld c,0
go_car:
        ld hl,car_state
        call tab_c_val
        cp CS_DELIVER
        jr nz,go_cnext
        ld hl,car_item
        call tab_c_val
        call go_count
go_cnext:
        inc c
        djnz go_car
go_piles:
        ld a,(num_flags)
        or a
        jr z,go_done
        ld b,a
        ld c,0
go_flag:
        ld hl,flag_goods
        call tab_c_val
        or a
        jr z,go_fnext
        push bc
        ld b,a
        ld a,c
        call pile_ptr
go_item:
        ld a,(hl)
        call go_count
        inc hl
        djnz go_item
        pop bc
go_fnext:
        inc c
        djnz go_flag
go_done:
        ld a,e
        ret
go_count:                       ; A = goods byte: E + 1 if it is type tc_t
        and GT_MASK
        push hl
        ld hl,tc_t
        cp (hl)
        pop hl
        ret nz
        inc e
        ret

; A = tool -> A = stored + being made + on the roads (keeps BC)
tool_have:
        push bc
        ld (th_t),a
        call tool_making
        ld (th_n),a
        ld a,(th_t)
        call goods_out
        ld hl,th_n
        add a,(hl)
        ld (hl),a
        ld a,(th_t)
        ld hl,stock
        call add_hl_a
        ld a,(hl)
        ld hl,th_n
        add a,(hl)
        jr nc,th_ok
        ld a,255
th_ok:
        pop bc
        ret
tc_t:           db 0
th_t:           db 0
th_n:           db 0

; toolmakers' priorities, shovel to pliers: 0 never ... 4 most (TOOLS page)
tool_pri:       db 2, 2, 2, 2, 2, 2, 2, 2, 2, 2
; how many more of each to make (TOOLS page: , and .)
tool_order:     db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
tool_turn:      db G_STAFF
; the ARMOUR page: the weaponsmith's swords, shields and helms, their bits
; in rank_need, priorities (0 never ... 4 most), how many more to make
arm_goods:      db G_SWORD, G_SHIELD, G_HELM
arm_bits:       db 2, 4, 8
arm_pri:        db 2, 2, 2
arm_order:      db 0, 0, 0
arm_turn:       db 2

; -> A = cur_bld's second input network, Z if it has none (wu_type)
pv_net2:
        ld a,(wu_type)
        ld hl,type_net2
        call add_hl_a
        ld a,(hl)
        cp #FF
        ret

; A = network, HL = input table: if cur_bld has room, take one of those
; goods waiting at its flag
pv_fetch:
        ld (pt_net),a
        ld a,(cur_bld)
        call add_hl_a
        ld a,(hl)
        cp PROC_CAP
        ret nc
        push hl
        ld a,(wu_flag)
        call pile_take_net
        pop hl
        ret c
        inc (hl)
        ret

; C = building, A = network -> Z if it takes that network's goods, with HL
; = the input counter they go into (bld_input or bld_input2). Keeps BC.
net_input:
        ld (ni_net),a
        ld hl,bld_type
        call tab_c_val
        ld (ni_type),a
        ld hl,type_net
        call add_hl_a
        ld a,(ni_net)
        cp (hl)
        jr nz,ni_second
        ld hl,bld_input
        call tab_c
        cp a
        ret
ni_second:
        ld a,(ni_type)
        ld hl,type_net2
        call add_hl_a
        ld a,(ni_net)
        cp (hl)
        ret nz
        ld hl,bld_input2
        call tab_c
        cp a
        ret
ni_net:         db 0
ni_type:        db 0

wk_timer_ptr:
        ld a,(cur_bld)
        ld hl,wk_timer
        jp add_hl_a

wk_set_state:
        push af
        ld hl,wk_state
        call tab_cb
        pop af
        ld (hl),a
        ret

; Move worker cur_bld a quarter-step towards (wk_tx, wk_ty).
; Carry set when it is standing on the target.
step_walker:
        ld hl,wk_sub
        call tab_cb_val
        or a
        jr nz,sw_step
        ; at a tile centre: arrived, or choose the next direction
        ld hl,wk_x
        call tab_cb
        ld b,(hl)
        ld hl,wk_y
        call tab_cb
        ld c,(hl)
        ld hl,wk_tx
        call tab_cb
        ld d,(hl)
        ld hl,wk_ty
        call tab_cb
        ld e,(hl)
        xor a
        ld (sw_dx),a
        ld (sw_dy),a
        ld a,b
        cp d
        jr z,sw_x_same
        ld a,1
        jr c,sw_set_dx
        ld a,#FF
sw_set_dx:
        ld (sw_dx),a
        jr sw_dir_done
sw_x_same:
        ld a,c
        cp e
        jr z,sw_arrived
        ld a,1
        jr c,sw_set_dy
        ld a,#FF
sw_set_dy:
        ld (sw_dy),a
sw_dir_done:
        ld hl,wk_dx
        call tab_cb
        ld a,(sw_dx)
        ld (hl),a
        ld hl,wk_dy
        call tab_cb
        ld a,(sw_dy)
        ld (hl),a
        ld hl,wk_sub
        call tab_cb
sw_step:                        ; HL -> wk_sub
        inc (hl)
        ld a,(hl)
        cp 4
        jr nz,sw_moving
        ld (hl),0               ; reached the next tile
        ld hl,wk_dx
        call tab_cb
        ld b,(hl)
        ld hl,wk_x
        call tab_cb_val
        add a,b
        ld (hl),a
        ld hl,wk_dy
        call tab_cb
        ld b,(hl)
        ld hl,wk_y
        call tab_cb_val
        add a,b
        ld (hl),a
sw_moving:
        or a
        ret
sw_arrived:
        scf
        ret

; Nearest tree (by |dx|+|dy|) within TREE_R of (ft_hx, ft_hy) that nobody
; else is heading for -> B, C. Carry set if there is none.
find_tree:
        ld a,#FF
        ld (ft_best),a
        ld a,(ft_r)
        neg
        ld (ft_dy),a
ft_row:
        ld a,(ft_hy)
        ld hl,ft_dy
        add a,(hl)
        cp MAP_H
        jr nc,ft_row_next
        ld (ft_y),a
        ld a,(ft_r)
        neg
        ld (ft_dx),a
ft_col:
        ld a,(ft_hx)
        ld hl,ft_dx
        add a,(hl)
        cp MAP_W
        jr nc,ft_col_next
        ld (ft_x),a
        ld b,a
        ld a,(ft_y)
        ld c,a
        call obj_ptr
        ld a,(hl)
        or a
        jr nz,ft_col_next
        ld de,#F000
        add hl,de
        ld a,(hl)
        and LAND_TERRAIN
        ld hl,ft_t1             ; either of the two target tiles
        cp (hl)
        jr z,ft_tree
        inc hl
        cp (hl)
        jr nz,ft_col_next
ft_tree:
        ld a,(ft_dx)
        call abs_a
        ld e,a
        ld a,(ft_dy)
        call abs_a
        add a,e
        ld e,a                  ; E = distance
        ld a,(ft_best)
        cp e
        jr c,ft_col_next
        jr z,ft_col_next
        call tree_reserved
        jr c,ft_col_next
        ld a,e
        ld (ft_best),a
        ld a,b
        ld (ft_bx),a
        ld a,c
        ld (ft_by),a
ft_col_next:
        ld hl,ft_dx
        inc (hl)
        ld a,(ft_r)
        inc a
        cp (hl)
        jr nz,ft_col
ft_row_next:
        ld hl,ft_dy
        inc (hl)
        ld a,(ft_r)
        inc a
        cp (hl)
        jr nz,ft_row
        ld a,(ft_best)
        cp #FF
        scf
        ret z
        ld a,(ft_bx)
        ld b,a
        ld a,(ft_by)
        ld c,a
        or a
        ret

abs_a:
        or a
        ret p
        neg
        ret

; B, C = cell -> carry if a worker is walking to or chopping it. Keeps B, C, E.
tree_reserved:
        ld a,(num_blds)
        or a
        ret z
        ld d,a
        xor a
        ld (tr_i),a
tr_loop:
        ld a,(tr_i)
        ld hl,wk_state
        call add_hl_a
        ld a,(hl)
        cp WS_OUT
        jr z,tr_check
        cp WS_CHOP
        jr nz,tr_next
tr_check:
        ld a,(tr_i)
        ld hl,wk_tx
        call add_hl_a
        ld a,(hl)
        cp b
        jr nz,tr_next
        ld a,(tr_i)
        ld hl,wk_ty
        call add_hl_a
        ld a,(hl)
        cp c
        jr nz,tr_next
        scf
        ret
tr_next:
        ld hl,tr_i
        inc (hl)
        dec d
        jr nz,tr_loop
        or a
        ret

; -----------------------------------------------------------------------------
; Carriers: one per segment. Idle at the middle; fetch a log from an end
; flag whose route is this segment; carry it to the other end.
carrier_tick:
        ld a,(num_segs)
        or a
        ret z
        ld b,a
        xor a
ct_loop:
        push bc
        ld (cur_seg),a
        call carrier_update
        pop bc
        ld a,(cur_seg)
        inc a
        djnz ct_loop
        ret

carrier_update:
        ld a,(cur_seg)
        ld hl,seg_len
        call add_hl_a
        ld a,(hl)
        or a
        ret z                   ; removed road: no carrier
        ld a,(cur_seg)
        ld hl,car_state
        call add_hl_a
        ld a,(hl)
        cp CS_NONE
        ret nc                  ; no carrier on this road yet
        or a
        jr nz,cu_move
        ; idle: look for work at either end
        call seg_get_ab
        ld a,(cs_a)
        call pile_find_for_seg
        jr c,cu_try_b
        xor a
        jr cu_fetch
cu_try_b:
        ld a,(cs_b)
        call pile_find_for_seg
        jr c,cu_go_middle
        ld a,(cs_len4)
cu_fetch:
        call set_target
        ld a,CS_FETCH
        call set_state
        jr cu_move
cu_go_middle:
        ld a,(cs_len4)
        srl a
        srl a
        srl a
        add a,a
        add a,a
        call set_target
cu_move:
        ld a,(cur_seg)
        ld hl,car_target
        call add_hl_a
        ld c,(hl)
        ld a,(cur_seg)
        ld hl,car_pos
        call add_hl_a
        ld a,(hl)
        cp c
        jr z,cu_arrived
        jr c,cu_forward
        dec (hl)
        jr cu_moved
cu_forward:
        inc (hl)
cu_moved:
        ld a,(hl)
        cp c
        ret nz
cu_arrived:
        ld a,(cur_seg)
        ld hl,car_state
        call add_hl_a
        ld a,(hl)
        cp CS_FETCH
        jr z,cu_pick_up
        cp CS_DELIVER
        jr z,cu_drop
        ret
cu_pick_up:
        call seg_get_ab
        call end_flag_here
        ld (cs_f),a
        call pile_take_for_seg  ; A = goods type
        jr c,cu_to_idle         ; nothing for us after all
        ld c,a
        ld a,(cur_seg)
        ld hl,car_item
        call add_hl_a
        ld (hl),c
        ld a,(cs_other)
        call set_target
        ld a,CS_DELIVER
        jp set_state
cu_to_idle:
        xor a
        jp set_state
cu_drop:
        call seg_get_ab
        call end_flag_here
        ld (cs_f),a
        ld a,(cur_seg)
        ld hl,car_item
        call add_hl_a
        ld c,(hl)
        ld a,(cs_f)
        call deliver_good
        jr nc,cu_dropped
        ; The pile is full. If one of its goods is waiting for this road,
        ; swap: take that one back and leave ours in its place. Without this
        ; two-way traffic (logs in, planks out) can jam for good.
        ld a,(cs_f)
        call pile_take_for_seg
        ret c                   ; nothing to swap: wait here
        ld (cs_swap),a
        ld a,(cur_seg)
        ld hl,car_item
        call add_hl_a
        ld c,(hl)
        ld a,(cs_f)
        call deliver_good       ; there is room now
        ld a,(cur_seg)
        ld hl,car_item
        call add_hl_a
        ld a,(cs_swap)
        ld (hl),a
        ld a,(cs_other)
        call set_target
        ld a,CS_DELIVER
        jp set_state
cu_dropped:
        xor a
        jp set_state

; -----------------------------------------------------------------------------
; Goods. Each flag has a pile of up to FLAG_CAP goods (flag_items, 4 per
; flag, in arrival order). A goods byte is the type (bits 0-3, G_*), plus
; bits 4-6 = 1 + building-site slot for materials addressed to a site.
; Where a good goes next:
;   addressed to a site     -> site_route for that site
;   type has a consumer net -> net_route, if a consumer can be reached
;   otherwise               -> flag_route, to the HQ store

; A = flag -> HL = its 4 pile slots (changes A)
pile_ptr:
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        push de
        ld de,flag_items
        add hl,de
        pop de
        ret

; A = flag, C = goods byte -> A = segment to send it along (#FF = none).
; Preserves BC.
route_for:
        ld e,a
        ld (rf_f),a
        ld a,c
        call live_item
        cp TAG_ONE
        jr nc,rf_site
        and GT_MASK
        ld hl,good_net
        call add_hl_a
        ld a,(hl)
        cp #FF
        jr z,rf_hq
        call row_off            ; net * 128 + flag
        push hl
        ld de,net_dist
        add hl,de
        ld a,(hl)
        pop hl
        cp #FF
        jr z,rf_hq              ; no consumer reachable: to the HQ
        ld de,net_route
        add hl,de
        ld a,(hl)
        ret
rf_hq:
        ld a,(rf_f)
        ld hl,flag_route
        call add_hl_a
        ld a,(hl)
        ret
rf_site:                        ; site_route[slot*64 + flag]
        rlca                    ; bits 5-7: where it is going
        rlca
        rlca
        and 7
        cp TAG_HQ
        jr z,rf_hq              ; overflow bound for the HQ store
        dec a
        push af
        ld a,(rf_f)
        ld e,a
        pop af
        call row_off
        ld de,site_route
        add hl,de
        ld a,(hl)
        ret
rf_f:           db 0

; A = flag, C = goods byte -> Z if this flag is where that good is going.
; id_net = its consumer network if that is where it is going, else #FF.
is_dest:
        ld e,a
        ld a,#FF
        ld (id_net),a
        ld a,c
        call live_item
        cp TAG_ONE
        jr nc,id_site
        and GT_MASK
        ld hl,good_net
        call add_hl_a
        ld a,(hl)
        cp #FF
        jr z,id_hq
        ld d,a
        push de
        call row_off            ; net * 128 + flag
        ld de,net_dist
        add hl,de
        pop de
        ld a,(hl)
        cp #FF
        jr z,id_hq              ; no consumer reachable: the HQ takes it
        ld a,d
        ld (id_net),a
        ld a,(hl)
        or a                    ; distance 0: a consumer with room
        ret z
        push de                 ; no route on from here: a full consumer's
        ld de,net_route-net_dist    ; own flag (the good waits there)
        add hl,de
        pop de
        ld a,(hl)
        inc a                   ; (Z if #FF)
        ret
id_hq:
        ld a,e
        or a                    ; flag 0 = HQ
        ret
id_site:
        rlca                    ; bits 5-7: where it is going
        rlca
        rlca
        and 7
        cp TAG_HQ
        jr z,id_hq
        dec a
        ld hl,site_flag
        call add_hl_a
        ld a,e
        cp (hl)
        ret

; A = goods byte -> the same, or just its type if it is addressed to a
; building site that no longer exists. Changes HL.
live_item:
        cp TAG_ONE
        ret c
        push af
        rlca                    ; bits 5-7: where it is going
        rlca
        rlca
        and 7
        cp TAG_HQ
        jr z,li_keep            ; bound for the HQ store: always valid
        dec a
        ld hl,site_used
        call add_hl_a
        ld a,(hl)
        or a
        jr z,li_dead
li_keep:
        pop af
        ret
li_dead:
        pop af
        and GT_MASK
        ret

; A = flag, C = goods byte: put it on the pile. Carry set if full.
pile_push:
        ld (pp_f),a
        ld hl,flag_goods
        call add_hl_a
        ld a,(hl)
        cp FLAG_CAP
        ccf
        ret c
        inc (hl)
        ld b,a                  ; old count = free slot
        ld a,(pp_f)
        call pile_ptr
        ld a,b
        call add_hl_a
        ld (hl),c
        ld a,(pp_f)
        call refresh_flag
        or a
        ret

; A = flag -> first pile slot whose good travels along cur_seg:
; C = slot, A = goods byte, carry clear. Carry set if none.
pile_find_for_seg:
        ld (pp_f),a
        ld hl,flag_goods
        call add_hl_a
        ld a,(hl)
        or a
        scf
        ret z
        ld b,a
        ld c,0
pfs_loop:
        ld a,(pp_f)
        call pile_ptr
        ld a,c
        call add_hl_a
        ld a,(hl)
        ld (pp_type),a
        push bc
        ld c,a
        ld a,(pp_f)
        call route_for
        pop bc
        ld hl,cur_seg
        cp (hl)
        jr z,pfs_found
        inc c
        djnz pfs_loop
        scf
        ret
pfs_found:
        ld a,(pp_type)
        or a
        ret

; A = flag: take the first good bound for cur_seg -> A = goods byte, carry if none
pile_take_for_seg:
        call pile_find_for_seg
        ret c
        call pile_remove
        ld a,(pp_type)
        or a
        ret

; A = flag, pt_net = consumer network: take the first good (not addressed
; to a site) that this network uses. Carry if there is none.
pile_take_net:
        ld (pp_f),a
        ld hl,flag_goods
        call add_hl_a
        ld a,(hl)
        or a
        scf
        ret z
        ld b,a
        ld c,0
ptn_loop:
        ld a,(pp_f)
        call pile_ptr
        ld a,c
        call add_hl_a
        ld a,(hl)
        cp TAG_ONE
        jr nc,ptn_next          ; addressed to a site
        ld hl,good_net
        call add_hl_a
        ld a,(pt_net)
        cp (hl)
        jr z,ptn_found
ptn_next:
        inc c
        djnz ptn_loop
        scf
        ret
ptn_found:
        call pile_remove
        or a
        ret

; Remove slot C from the pile of flag pp_f, closing the gap
pile_remove:
        ld a,(pp_f)
        ld hl,flag_goods
        call add_hl_a
        dec (hl)
        ld b,(hl)               ; new count
        ld a,(pp_f)
        call pile_ptr
        ld a,c
        call add_hl_a
pr_loop:
        ld a,c
        cp b
        jr nc,pr_done
        inc hl
        ld a,(hl)
        dec hl
        ld (hl),a
        inc hl
        inc c
        jr pr_loop
pr_done:
        ld a,(pp_f)
        jp refresh_flag

; A = flag, C = goods byte: a good arrives at a flag. If this is where it is
; going it is used up (site, consumer with room, or HQ store); otherwise it
; joins the pile. Carry set if it could not be put down (pile full).
deliver_good:
        ld (dg_f),a
        ld a,c
        call live_item
        ld (dg_t),a
        ld c,a
        ld a,(dg_f)
        call is_dest
        jr nz,dlv_pile
        ld a,(dg_t)
        cp TAG_ONE
        jr nc,dlv_site
        ld a,(id_net)
        cp #FF
        jr z,dlv_hq
        call consumer_with_room
        jr c,dlv_pile           ; full after all: it waits at the flag
        inc (hl)                ; (HL = its input counter)
        or a
        ret
dlv_site:                       ; material for a building site
        rlca                    ; bits 5-7: where it is going
        rlca
        rlca
        and 7
        cp TAG_HQ
        jr z,dlv_hq
        dec a
        ld hl,site_bld
        call add_hl_a
        ld a,(hl)
        ld hl,bld_have
        call add_hl_a
        inc (hl)
        ld a,1
        ld (info_dirty),a
        or a
        ret
dlv_hq:
        ld a,(dg_t)
        and GT_MASK
        ld hl,stock
        call add_hl_a
        ld a,(hl)
        cp 99
        jr nc,dlv_done
        inc (hl)
        ld a,1
        ld (stock_dirty),a
dlv_done:
        or a
        ret
dlv_pile:
        ld a,(dg_t)
        ld c,a
        ld a,(dg_f)
        jp pile_push

; -> A = finished building of network id_net whose flag is dg_f and that has
; room inside; carry if none
consumer_with_room:
        ld a,(num_blds)
        or a
        scf
        ret z
        ld b,a
        ld c,0
cwr_loop:
        ld hl,bld_state
        call tab_c_val
        or a
        jr z,cwr_next
        ld hl,bld_flag
        call tab_c
        ld a,(dg_f)
        cp (hl)
        jr nz,cwr_next
        ld a,(id_net)
        call net_input
        jr nz,cwr_next
        ld a,(hl)
        cp PROC_CAP
        jr nc,cwr_next
        ld a,c                  ; (HL = its input counter)
        or a
        ret
cwr_next:
        inc c
        djnz cwr_loop
        scf
        ret

; consumer network of each goods type: -, log, plank, stone, fish, grain,
; flour, bread, coal
good_net:       db #FF, NET_SAW, NET_PLANKS, #FF, NET_MINE, NET_MILL, NET_BAKERY, NET_MINE, NET_COAL
                db NET_IRONORE, NET_GOLDORE, NET_IRON, #FF, #FF, #FF, NET_MINE, NET_PIGS
                db #FF, #FF, #FF, #FF, #FF, #FF, #FF, #FF, #FF
                ; (gold bars, swords, shields and the tools stay at the HQ)

; -> A = flag at the end the carrier stands on, cs_other = target for the far end
end_flag_here:
        ld a,(cur_seg)
        ld hl,car_pos
        call add_hl_a
        ld a,(hl)
        or a
        jr nz,efh_at_b
        ld a,(cs_len4)
        ld (cs_other),a
        ld a,(cs_a)
        ret
efh_at_b:
        xor a
        ld (cs_other),a
        ld a,(cs_b)
        ret

set_target:
        push af
        ld a,(cur_seg)
        ld hl,car_target
        call add_hl_a
        pop af
        ld (hl),a
        ret

set_state:
        push af
        ld a,(cur_seg)
        ld hl,car_state
        call add_hl_a
        pop af
        ld (hl),a
        ret

; -----------------------------------------------------------------------------
; Foresters and saplings

; A free spot to plant within FOREST_R of (ft_hx, ft_hy), at least 2 steps
; from home, chosen at random -> B, C. Carry set if there is none.
find_plant_spot:
        xor a
        ld (fp_mode),a          ; pass 1: count the candidates
        ld (fp_count),a
        call fp_scan
        ld a,(fp_count)
        or a
        scf
        ret z
        ld b,a
        call rand               ; pick one: fp_k = rand mod count
fp_mod:
        cp b
        jr c,fp_have_k
        sub b
        jr fp_mod
fp_have_k:
        ld (fp_k),a
        ld a,1
        ld (fp_mode),a          ; pass 2: stop at candidate number fp_k
        call fp_scan
        ld a,(ft_bx)
        ld b,a
        ld a,(ft_by)
        ld c,a
        or a
        ret

fp_scan:
        ld a,(fp_r)
        neg
        ld (ft_dy),a
fps_row:
        ld a,(ft_hy)
        ld hl,ft_dy
        add a,(hl)
        cp MAP_H
        jr nc,fps_row_next
        ld (ft_y),a
        ld a,(fp_r)
        neg
        ld (ft_dx),a
fps_col:
        ld a,(ft_hx)
        ld hl,ft_dx
        add a,(hl)
        cp MAP_W
        jr nc,fps_col_next
        ld b,a
        ld a,(ft_y)
        ld c,a
        ld a,(ft_dx)            ; not right next to home
        call abs_a
        ld e,a
        ld a,(ft_dy)
        call abs_a
        add a,e
        cp 2
        jr c,fps_col_next
        call plantable_cell
        jr c,fps_col_next
        ld a,(fp_mode)
        or a
        jr nz,fps_pick
        ld hl,fp_count
        inc (hl)
        jr fps_col_next
fps_pick:
        ld a,(fp_k)
        or a
        jr z,fps_found
        dec a
        ld (fp_k),a
fps_col_next:
        ld hl,ft_dx
        inc (hl)
        ld a,(fp_r)
        inc a
        cp (hl)
        jr nz,fps_col
fps_row_next:
        ld hl,ft_dy
        inc (hl)
        ld a,(fp_r)
        inc a
        cp (hl)
        jr nz,fps_row
        ret
fps_found:
        ld a,b
        ld (ft_bx),a
        ld a,c
        ld (ft_by),a
        ret

; B, C -> carry clear if a sapling may go here: grass or stump, no object
; on it or on the 4 cells around it (keeps roads and doors clear), and no
; other worker heading there. Fields (pc_field = 1) may touch buildings,
; just not roads or flags. Keeps B, C.
plantable_cell:
        call obj_ptr
        ld a,(hl)
        or a
        jr nz,pc_no
        dec hl                  ; west
        call pc_nb
        jr nz,pc_no
        inc hl
        inc hl                  ; east
        call pc_nb
        jr nz,pc_no
        dec hl
        ld de,-MAP_W            ; north
        add hl,de
        call pc_nb
        jr nz,pc_no
        ld de,MAP_W*2           ; south
        add hl,de
        call pc_nb
        jr nz,pc_no
        ld de,-MAP_W-#1000      ; back to the cell, then down to the terrain
        add hl,de
        ld a,(hl)               ; only on your own land
        and LAND_OWNER
        cp OWN_YOU
        jr nz,pc_no
        ld a,(hl)
        and LAND_TERRAIN
        ld hl,terrain_flags
        call add_hl_a
        ld a,(hl)
        and TF_PLANT
        jr z,pc_no
        ld e,0
        call tree_reserved
        ret
pc_no:
        scf
        ret

; HL = a neighbour's object -> NZ if it rules out planting next to it
pc_nb:
        ld a,(pc_field)
        or a
        ld a,(hl)
        jr z,pcn_any
        sub T_ROAD              ; field: only a road or a flag (16-47) counts
        cp T_HQ-T_ROAD
        sbc a,a
        ret
pcn_any:
        or a
        ret

; B, C = cell, A = tile it becomes when grown (tree or ripe field).
; Carry if the growth list is full. Preserves BC.
add_growth:
        ld d,a
        ld a,(num_saps)
        cp MAX_SAPS
        ccf
        ret c
        ld e,a
        ld hl,sap_x
        call add_hl_a
        ld (hl),b
        ld a,e
        ld hl,sap_y
        call add_hl_a
        ld (hl),c
        ld a,e
        ld hl,sap_timer
        call add_hl_a
        ld (hl),SAP_GROW
        ld a,e
        ld hl,sap_res
        call add_hl_a
        ld (hl),d
        ld a,e
        inc a
        ld (num_saps),a
        or a
        ret

; Every 16 frames: count down each growing sapling or field; when one is
; ready its tile changes and it leaves the list (the last entry moves into
; its place).
sapling_tick:
        ld a,(num_saps)
        or a
        ret z
        ld c,0
st_loop:
        ld hl,sap_timer
        call tab_c
        dec (hl)
        jr nz,st_next
        push bc
        ld hl,sap_res
        call tab_c
        ld d,(hl)
        ld hl,sap_x
        call tab_c
        ld b,(hl)
        ld hl,sap_y
        call tab_c
        ld c,(hl)
        call terrain_ptr        ; (still a sapling or a sown field?)
        ld a,(hl)
        and LAND_TERRAIN
        cp T_SAPLING
        jr z,st_grow
        cp T_FIELD
        jr nz,st_gone
st_grow:
        ld a,d
        call put_terrain
        call refresh_cell
st_gone:
        pop bc
        ld hl,num_saps
        dec (hl)
        ld a,(hl)
        ld e,a                  ; E = last entry
        ld hl,sap_x
        call st_move
        ld hl,sap_y
        call st_move
        ld hl,sap_timer
        call st_move
        ld hl,sap_res
        call st_move
        jr st_check             ; same index now holds the moved entry
st_next:
        inc c
st_check:
        ld a,(num_saps)
        cp c
        jr z,st_done
        jr nc,st_loop
st_done:
        ret

; HL = table: table[C] = table[E]. Keeps C, E.
st_move:
        push hl
        ld a,e
        call add_hl_a
        ld d,(hl)
        pop hl
        ld a,c
        call add_hl_a
        ld (hl),d
        ret

; B, C = cell -> carry if it is not on screen. Keeps BC.
in_view:
        ld a,(camx)
        ld e,a
        ld a,b
        sub e
        cp VIEW_W
        ccf
        ret c
        ld a,(camy)
        ld e,a
        ld a,c
        sub e
        cp VIEW_H
        ccf
        ret

; Every 64 frames: birds sing now and then when there are trees on screen
; (more trees, more often)
bird_tick:
        ld e,0                  ; E = trees in view
        ld a,(camy)
        ld c,a
        ld d,VIEW_H
bt_row:
        ld a,(camx)
        ld b,a
        push de
        ld d,VIEW_W
bt_col:
        push de
        call terrain_ptr
        pop de
        ld a,(hl)
        and LAND_TERRAIN
        cp T_TREE_A
        jr z,bt_tree
        cp T_TREE_B
        jr nz,bt_next
bt_tree:
        pop hl                  ; (the count sits under D on the stack)
        inc l
        push hl
bt_next:
        inc b
        dec d
        jr nz,bt_col
        pop de
        inc c
        dec d
        jr nz,bt_row
        ld a,e
        cp 5
        ret c                   ; too few trees for birds
        call rand               ; (keeps E)
        ld b,a
        ld a,e
        cp 12
        ld a,b
        jr nc,bt_many
        and 3                   ; a few trees: now and then
        ret nz
        jr bt_sing
bt_many:
        and 1                   ; a wood: often
        ret nz
bt_sing:
        ld hl,sfx_bird
        jp play_bird

; A = pseudo-random byte
rand:
        push bc
        ld a,(rnd_seed)
        ld b,a
        add a,a
        add a,a
        add a,b
        inc a
        ld (rnd_seed),a
        ld b,a
        ld a,r
        xor b
        pop bc
        ret

; -----------------------------------------------------------------------------
; World state
num_flags:   db 0
num_segs:    db 0
num_blds:    db 0
cur_seg:     db 0
road_mode:   db 0
road_start:  db 0
road_len:    db 0
rs_nx:       db 0
rs_ny:       db 0
rs_end:      db 0
ac_k:        db 0
ab_flag:     db 0
pb_tile:     db 0
pb_type:     db 0
fr_end:      db 0
fr_seg:      db 0
cr_iter:     db 0
cr_len:      db 0
cs_a:        db 0
cs_b:        db 0
cs_len4:     db 0
cs_f:        db 0
cs_swap:     db 0
fsa_n:       db 0
fsa_s:       db 0
rm_s:        db 0
rm_len:      db 0
rm_k:        db 0
rmf_f:       db 0
cs_other:    db 0



seg_a:       ds MAX_SEGS,0
seg_b:       ds MAX_SEGS,0
seg_len:     ds MAX_SEGS,0
car_pos:     ds MAX_SEGS,0
car_target:  ds MAX_SEGS,0
car_state:   ds MAX_SEGS,0
car_drawn:   ds MAX_SEGS,0


site_used:   ds MAX_SITES,0
site_bld:    ds MAX_SITES,0
site_flag:   ds MAX_SITES,0
; the big tables live above the program (cleared at start-up)
site_dist   equ HI_TABLES                       ; road distance to each site's flag
site_route  equ site_dist + MAX_SITES*MAX_FLAGS  ; and the segment towards it
flag_items  equ site_route + MAX_SITES*MAX_FLAGS ; goods pile per flag (4 each)
net_dist    equ flag_items + MAX_FLAGS*4        ; road distance to the nearest consumer
net_route   equ net_dist + NUM_NETS*MAX_FLAGS   ; and the segment towards it
hi_end      equ net_route + NUM_NETS*MAX_FLAGS

; Tables kept out of the program file: they live in memory that is free
; once the game runs, and are cleared at start-up (main.asm).
flag_x       equ LO_FLAGS
flag_y       equ flag_x + MAX_FLAGS
flag_goods   equ flag_y + MAX_FLAGS
flag_dist    equ flag_goods + MAX_FLAGS
flag_route   equ flag_dist + MAX_FLAGS
LO_FLAGS_END equ flag_route + MAX_FLAGS
bld_type     equ HI_BLD
bld_flag     equ bld_type + MAX_BLD
bld_input    equ bld_flag + MAX_BLD
bld_input2   equ bld_input + MAX_BLD
bld_open     equ bld_input2 + MAX_BLD
bld_open2    equ bld_open + MAX_BLD
bld_x        equ bld_open2 + MAX_BLD
bld_y        equ bld_x + MAX_BLD
bld_state    equ bld_y + MAX_BLD
bld_need_p   equ bld_state + MAX_BLD
bld_need_s   equ bld_need_p + MAX_BLD
bld_sent_p   equ bld_need_s + MAX_BLD
bld_sent_s   equ bld_sent_p + MAX_BLD
bld_have     equ bld_sent_s + MAX_BLD
bld_done     equ bld_have + MAX_BLD
bld_slot     equ bld_done + MAX_BLD
wk_carry     equ bld_slot + MAX_BLD
wk_state     equ wk_carry + MAX_BLD
wk_idle      equ wk_state + MAX_BLD
wk_x         equ wk_idle + MAX_BLD
wk_y         equ wk_x + MAX_BLD
wk_dx        equ wk_y + MAX_BLD
wk_dy        equ wk_dx + MAX_BLD
wk_sub       equ wk_dy + MAX_BLD
wk_tx        equ wk_sub + MAX_BLD
wk_ty        equ wk_tx + MAX_BLD
wk_timer     equ wk_ty + MAX_BLD
wk_drawn     equ wk_timer + MAX_BLD
wk_scr_lo    equ wk_drawn + MAX_BLD
wk_scr_hi    equ wk_scr_lo + MAX_BLD
wk_gar_x     equ wk_scr_hi + MAX_BLD     ; (garrison hit points, slot 5)
wk_keep      equ wk_gar_x + MAX_BLD      ; guard hut / tower: soldiers to keep (0 = full)
HI_BLD_END equ wk_keep + MAX_BLD
; (garrisons: wk_x and the 11 tables after it, wk_gar_x the last, in order)
car_item     equ LO_MISC
sap_x        equ car_item + MAX_SEGS
sap_y        equ sap_x + MAX_SAPS
sap_timer    equ sap_y + MAX_SAPS
sap_res      equ sap_timer + MAX_SAPS
sign_x       equ sap_res + MAX_SAPS
sign_y       equ sign_x + MAX_SIGNS
sign_t       equ sign_y + MAX_SIGNS
LO_MISC_END equ sign_t + MAX_SIGNS
fsa_px:      db 0

ab_slot:     db 0
pb_idx:      db 0
dm_b:        db 0
dm_t:        db 0
dm_msg:      dw 0
hd_saw_only: db 0
hs_next:     db 0
ab_bld:      db 0
pb_x:        db 0
pb_y:        db 0
hd_k:        db 0
hd_b:        db 0
ft_t1:       db 0               ; the two terrain tiles find_tree looks for
ft_t2:       db 0
ab_type:     db 0
wu_type:     db 0
pp_f:        db 0
pp_type:     db 0
dg_f:        db 0
dg_t:        db 0
rt_dist:     dw 0
rt_route:    dw 0
fp_mode:     db 0
fp_count:    db 0
fp_k:        db 0
rnd_seed:    db 77
num_saps:    db 0
cf_mask:     db 0
ab_mask:     db 0
cr_net:      db 0
id_net:      db 0
pt_net:      db 0
ft_r:        db 0               ; search radius for find_tree
fp_r:        db 0               ; and for find_plant_spot
pc_field:    db 0               ; 1: planting a field (see plantable_cell)

; woodcutter workers, indexed like the buildings
cur_bld:     db 0
wu_flag:     db 0
wu_hx:       db 0
wu_hy:       db 0
sw_dx:       db 0
sw_dy:       db 0
ft_hx:       db 0
ft_hy:       db 0
ft_dx:       db 0
ft_dy:       db 0
ft_x:        db 0
ft_y:        db 0
ft_bx:       db 0
ft_by:       db 0
ft_best:     db 0
tr_i:        db 0

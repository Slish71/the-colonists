; =============================================================================
;  panel.asm - Mode 1 panel below the map: 48 scanlines (panel lines 0-47),
;  drawn in a narrow 4-pixel font (one screen byte per character).
;
;  Left (bytes 0-37, 38 characters), one text row per 8 lines:
;    row 0  cursor position, what is under it (and how far a site has got)
;    row 1  build page: what the picked building does
;    rows 2-3 messages
;    rows 4-5 key help
;  Right: folder tabs GOODS / BUILD / JOBS on lines 0-7 (TAB switches; the
;  current one stands taller), and a box from line 8 down holding the page:
;    GOODS: the HQ store, icon + count, 4 a row
;    BUILD: all 9 buildings in two columns (arrows pick), picture and cost
;    JOBS:  carriers, buildings, sites
; =============================================================================

LEFT_X          equ 1           ; left half: text starts a byte in, after the bars
LW          equ 77          ; characters across the panel (bytes 1-77)
BOX_L       equ 56          ; byte holding the box's left edge (x 225)
BOX_R       equ 79          ; and its right edge (x 318)
IN_X        equ 57          ; first byte inside the box
IN_W        equ 22          ; bytes inside it
BL_ROWS     equ 5           ; build list: names shown at a time
IN_Y        equ 9           ; first line inside it
PANEL_H     equ 48          ; panel lines
PG_GOODS    equ 0
PG_BUILD    equ 1
PG_JOBS     equ 2
PG_TOOLS    equ 3          ; (and PG_ARMOUR 4, PG_MIL 5: pages.asm)
NUM_GOODS   equ 27
NUM_TOOLS   equ 10          ; shovel ... pliers, and staffs (TOOLS page)
NUM_BTYPES  equ 22          ; buildings in the build list (see bl_types)
PEN_ORANGE  equ #FF         ; a byte of four pen-3 pixels

update_panel:
        ld hl,info_dirty
        ld a,(hl)
        ld (hl),0
        or a
        call nz,draw_info
        ld a,(frame_count)      ; what the building under the cursor is
        and 15                  ; doing can change by itself
        call z,draw_info
        ld hl,help_dirty
        ld a,(hl)
        ld (hl),0
        or a
        call nz,draw_help
        ret

; the panel's brackets (the pages are full-screen now)
draw_panel_static:
        ; brackets round the left half's areas: yellow (where you are),
        ; white (messages), orange (keys), at byte 0 and byte LEFT_X+LW
        ld hl,bracket_tab
        ld b,BRACKET_N
dbr_loop:
        push bc
        ld d,(hl)               ; column
        inc hl
        ld e,(hl)               ; first line
        inc hl
        ld c,(hl)               ; lines
        inc hl
        ld a,(hl)               ; byte
        inc hl
        push hl
        ld b,1
        call fill_rect
        pop hl
        pop bc
        djnz dbr_loop
        ret
;               column, first line, lines, byte (a 1-pixel upright with
;               3-pixel ends: [ on the left, ] on the right)
bracket_tab:
                db 0, 0, 1, #0E
                db 0, 1, 13, #08
                db 0, 14, 1, #0E
                db 78, 0, 1, #07
                db 78, 1, 13, #01
                db 78, 14, 1, #07
                db 0, 16, 1, #E0
                db 0, 17, 13, #80
                db 0, 30, 1, #E0
                db 78, 16, 1, #70
                db 78, 17, 13, #10
                db 78, 30, 1, #70
                db 0, 32, 1, #EE
                db 0, 33, 13, #88
                db 0, 46, 1, #EE
                db 78, 32, 1, #77
                db 78, 33, 13, #11
                db 78, 46, 1, #77
BRACKET_N       equ ($-bracket_tab)/4
        assert LEFT_X + LW == 78, "the right brackets sit in byte 78"

; --- left half ---------------------------------------------------------------

draw_info:
        ld a,2                  ; (this area is yellow, like its bar)
        call set_pen
        ld de,LEFT_X*256 + 0
        call pos_at
        ld hl,txt_x
        call print_str
        ld a,(curx)
        call print_num2
        ld hl,txt_y
        call print_str
        ld a,(cury)
        call print_num2
        ld hl,txt_empty
        ld b,3
        call print_pad
        ; what is under the cursor
        ld a,2
        call set_pen
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        call cell_tile
        push af
        cp T_FLAG               ; the rival's building or flag: "RIVAL ..."
        jr c,di_name
        cp T_FIRE               ; (but fire and ruins are nobody's)
        jr nc,di_name
        call cursor_owner
        cp OWN_RIVAL
        jr nz,di_name
        ld hl,txt_rival
        call print_str
di_name:
        pop af
        push af
        ld l,a                  ; (tiles go past 127: 16-bit offset)
        ld h,0
        add hl,hl
        ld de,tile_names        ; (its name and the table are in block 5)
        add hl,de
        ld de,PTR_BUF
        ld bc,2
        call bank_fetch
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call print_bstr
        ld a,(curx)             ; outside your border?
        ld b,a
        ld a,(cury)
        ld c,a
        call not_yours
        jr nc,di_owned
        call cursor_owner       ; the rival's land, or nobody's?
        cp OWN_RIVAL
        jr nz,di_nobody
        pop af
        cp T_FLAG               ; (its buildings already say RIVAL)
        jp nc,di_pad
        ld hl,txt_rival_land
        jr di_say
di_nobody:
        pop af
        ld hl,txt_not_yours
di_say:
        call print_str
        jp di_pad
di_owned:
        pop af
        cp T_HQ                 ; a building (or site)?
        jp c,di_pad
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        call find_bld_at
        jp c,di_pad
        ld (di_bld),a
        ld a,' '
        call print_char
        ld a,(di_bld)
        ld hl,bld_state
        call add_hl_a
        ld a,(hl)
        or a
        jr nz,di_status
        ld a,(di_bld)           ; a site: how far along it is
        ld hl,bld_done
        call add_hl_a
        ld a,(hl)
        call print_num2
        ld a,'/'
        call print_char
        ld a,(di_bld)
        call bld_total_need
        call print_num2
        ld hl,txt_open          ; and what it will be: " (IRON MINE)"
        call print_str
        ld a,(di_bld)
        ld hl,bld_type
        call add_hl_a
        ld a,(hl)
        dec a
        add a,a
        ld hl,bld_names
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call print_bstr
        ld a,')'
        call print_char
        ld a,(di_bld)           ; no road to the HQ: nothing can reach it
        ld hl,bld_flag
        call add_hl_a
        ld a,(hl)
        ld hl,flag_dist
        call add_hl_a
        ld a,(hl)
        inc a
        jp nz,di_pad
        ld hl,txt_no_road
        call print_bstr
        jp di_pad
di_status:                      ; a building: what its worker is doing
        ld a,(di_bld)
        ld c,a
        ld hl,bld_type
        call add_hl_a
        ld a,(hl)
        call is_military
        jr nz,di_plain
        ld hl,gar_text          ; guard hut / tower: who is inside (block 7)
        call att_call
        ld hl,tm_buf
        call print_str
        jr di_pad
di_plain:
        ld a,(di_bld)
        call bld_status
        call nc,print_bstr
di_pad:                         ; spaces to the end of the left half
        ld hl,(txt_pos)
        ld de,SCREEN + PANEL_ROW*80 + LEFT_X + LW
        or a
        sbc hl,de
        jr nc,draw_detail
        ld a,' '
        call print_char
        jr di_pad

; The second row: more about what is under the cursor - goods waiting at a
; flag, what a carrier (or worker) there is holding, what a building holds
; and how much a mine has left.
DD_ROW      equ SCREEN + (PANEL_ROW+1)*80
draw_detail:
        ld a,2
        call set_pen
        ld de,LEFT_X*256 + 8
        call pos_at
        call cursor_bc
        call not_yours
        jr c,dd_pad
        call cursor_bc          ; a flag with goods waiting
        call find_flag
        jr c,dd_carrier
        ld (dd_f),a
        ld hl,flag_goods
        call add_hl_a
        ld a,(hl)
        or a
        jr z,dd_carrier
        ld (dd_n),a
        ld hl,txt_at_flag
        call print_str
        ld a,(dd_f)
        call pile_ptr
        ld a,(dd_n)
        call list_goods
dd_carrier:
        call dd_col             ; (room left on the row?)
        cp LW-22
        jr nc,dd_bld
        call carrier_at         ; someone here holding something
        jr nc,dd_holding
        call worker_carry_at
        jr c,dd_bld
dd_holding:
        push af
        call dd_col
        or a
        ld hl,txt_carrying
        jr z,dd_first
        ld hl,txt_carrying2
dd_first:
        call print_str
        pop af
        and GT_MASK
        call print_good
dd_bld:
        call cursor_bc          ; a building: what it holds
        call find_bld_at
        call nc,bld_detail
dd_pad:
        ld hl,(txt_pos)
        ld de,DD_ROW + LEFT_X + LW
        or a
        sbc hl,de
        ret nc
        ld a,' '
        call print_char
        jr dd_pad

; -> B, C = the cursor cell
cursor_bc:
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        ret

; -> A = column reached on the detail row
dd_col:
        ld hl,(txt_pos)
        ld de,DD_ROW + LEFT_X
        or a
        sbc hl,de
        ld a,l
        ret

; HL = goods bytes, A = how many (1-9): print them by kind, "2 COAL, 1 FISH"
list_goods:
        ld (lg_ptr),hl
        ld (lg_n),a
        xor a
        ld (lg_i),a
        ld (lg_done),a
lg_loop:
        ld hl,(lg_ptr)          ; the kind of good number lg_i
        ld a,(lg_i)
        call add_hl_a
        ld a,(hl)
        and GT_MASK
        ld (lg_t),a
        ld d,a
        ld a,(lg_i)             ; already counted with an earlier one?
        or a
        jr z,lg_new
        ld b,a
        ld hl,(lg_ptr)
lg_seen:
        ld a,(hl)
        inc hl
        and GT_MASK
        cp d
        jr z,lg_next
        djnz lg_seen
lg_new:
        ld a,(lg_n)             ; how many of this kind from here on
        ld hl,lg_i
        sub (hl)
        ld b,a
        ld a,(lg_i)
        ld hl,(lg_ptr)
        call add_hl_a
        ld c,0
lg_count:
        ld a,(hl)
        inc hl
        and GT_MASK
        cp d
        jr nz,lg_count_next
        inc c
lg_count_next:
        djnz lg_count
        ld a,(lg_done)          ; a comma between kinds
        or a
        jr z,lg_print
        push bc
        ld a,','
        call print_char
        call dd_col             ; no room for another: just a +
        pop bc
        cp LW-14
        jr c,lg_space
        ld a,'+'
        jp print_char
lg_space:
        push bc
        ld a,' '
        call print_char
        pop bc
lg_print:
        ld a,1
        ld (lg_done),a
        ld a,c
        add a,'0'
        call print_char
        ld a,' '
        call print_char
        ld a,(lg_t)
        call print_good
lg_next:
        ld hl,lg_i
        inc (hl)
        ld a,(lg_n)
        cp (hl)
        jr nz,lg_loop
        ret

; A = goods type (1-25): print its name
print_good:
        dec a
        add a,a
        ld hl,goods_names
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        jp print_bstr

; -> A = goods byte held by the carrier delivering on the cursor cell;
; carry if there is none
carrier_at:
        ld a,(num_segs)
        or a
        scf
        ret z
        ld b,a
        ld c,0
ca_loop:
        ld hl,car_state
        call tab_c_val
        cp CS_DELIVER
        jr nz,ca_next
        ld hl,seg_len
        call tab_c_val
        or a
        jr z,ca_next            ; a removed road
        ld hl,car_pos           ; the path point nearest the carrier
        call tab_c_val
        add a,2
        rrca
        rrca
        and #3F
        ld e,a
        ld l,c                  ; seg * PATH_STRIDE + point
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,e
        call add_hl_a
        push bc
        call path_pt            ; B = x, D = y
        ld a,(curx)
        cp b
        jr nz,ca_off
        ld a,(cury)
        cp d
ca_off:
        pop bc
        jr nz,ca_next
        ld hl,car_item
        call tab_c_val
        or a
        ret nz                  ; (carry clear)
ca_next:
        inc c
        djnz ca_loop
        scf
        ret

; -> A = good a woodcutter, quarryman, fisher or farmer on the cursor cell
; is bringing home; carry if none
worker_carry_at:
        ld a,(num_blds)
        or a
        scf
        ret z
        ld b,a
        ld c,0
wca_loop:
        ld hl,bld_state
        call tab_c_val
        cp 1
        jr nz,wca_next
        ld hl,bld_type
        call tab_c_val
        call is_military
        jr z,wca_next
        ld hl,type_net          ; gatherers only (processors hold, not carry)
        call add_hl_a
        ld a,(hl)
        inc a
        jr nz,wca_next
        ld hl,wk_state
        call tab_c_val
        cp WS_BACK              ; walking home, or waiting at the flag
        jr c,wca_next
        ld hl,wk_x
        call tab_c
        ld a,(curx)
        cp (hl)
        jr nz,wca_next
        ld hl,wk_y
        call tab_c
        ld a,(cury)
        cp (hl)
        jr nz,wca_next
        ld hl,wk_carry
        call tab_c_val
        or a
        ret nz
wca_next:
        inc c
        djnz wca_loop
        scf
        ret

; A = building: what goes in and how much is inside; a mine, how much is
; left to dig
bld_detail:
        ld (dd_b),a
        ld hl,bld_state
        call add_hl_a
        ld a,(hl)
        cp 1
        ret nz                  ; (a site says how far along it is above)
        ld a,(dd_b)
        ld hl,bld_type
        call add_hl_a
        ld a,(hl)
        ld (dd_t),a
        ld hl,type_net
        call add_hl_a
        ld a,(hl)
        cp #FF
        ret z                   ; not a processor
        push af
        ld hl,txt_holds
        call print_str
        ld a,(dd_b)
        ld hl,bld_input
        call add_hl_a
        ld c,(hl)
        pop af
        call print_count_net
        ld a,(dd_t)             ; a second input
        ld hl,type_net2
        call add_hl_a
        ld a,(hl)
        cp #FF
        jr z,bdt_mine
        push af
        ld a,','
        call print_char
        ld a,' '
        call print_char
        ld a,(dd_b)
        ld hl,bld_input2
        call add_hl_a
        ld c,(hl)
        pop af
        call print_count_net
bdt_mine:
        ld a,(dd_t)
        call mine_kind
        ret z
        ld e,a
        ld a,(dd_b)
        call mine_cells
        add a,a                 ; about 8 digs a cell
        add a,a
        add a,a
        cp 100
        jr c,bdt_left
        ld a,99
bdt_left:
        push af
        ld hl,txt_about
        call print_str
        pop af
        call print_num2
        ld hl,txt_left
        jp print_str

; C = how many (0-9), A = network: print "2 COAL" (its goods)
print_count_net:
        push af
        ld a,c
        add a,'0'
        call print_char
        ld a,' '
        call print_char
        pop af
        ld hl,net_good
        call add_hl_a
        ld a,(hl)
        or a
        jp nz,print_good
        ld hl,txt_food          ; the mines' food: fish, bread or meat
        jp print_str

; the goods each consumer network takes (0 = food)
net_good:       db G_LOG, G_GRAIN, G_FLOUR, 0, G_COAL, G_IRON, G_GOLD, G_IRONBAR
                db G_PLANK, G_PIG
txt_at_flag:    db "AT FLAG: ",0
txt_carrying:   db "CARRYING ",0
txt_carrying2:  db "  CARRYING ",0
txt_holds:      db "HOLDS ",0
txt_food:       db "FOOD",0
txt_about:      db "  ABOUT ",0
txt_left:       db " LEFT TO DIG",0
dd_f:           db 0
dd_n:           db 0
dd_b:           db 0
dd_t:           db 0
lg_ptr:         dw 0
lg_n:           db 0
lg_i:           db 0
lg_t:           db 0
lg_done:        db 0

; A = building -> HL = "(...)" saying what it is doing; carry if nothing
; to say (the HQ, a site, a demolished one)
bld_status:
        ld c,a
        ld hl,bld_type
        call add_hl_a
        ld a,(hl)
        or a
        scf
        ret z
        ld b,a                  ; B = type
        cp B_STOREHOUSE
        ld hl,st_storing
        jr z,bs_no_worker
        cp B_TRAINING
        ld hl,st_train
        jr nz,bs_not_store
bs_no_worker:
        or a
        ret
bs_not_store:
        call is_military
        jr nz,bs_not_mil
        ld hl,wk_state          ; guard hut / tower: its knight
        call tab_c_val
        add a,a
        ld hl,st_mil_tab
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        or a
        ret
bs_not_mil:
        ld hl,wk_idle           ; no worker yet: waiting for a tool
        call tab_c_val
        cp WAIT_WORKER
        ld hl,st_no_worker
        ret z
        cp WORKER_COMING
        ld hl,st_worker_coming
        ret z
        cp WAIT_TOOL
        jr nz,bs_has_tool
        ld a,b                  ; the tool this kind of building needs
        ld hl,type_tool
        call add_hl_a
        ld a,(hl)
        sub G_SHOVEL
        add a,a
        ld hl,st_tool_tab
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        or a                    ; (carry clear)
        ret
bs_has_tool:
        ld a,c
        ld hl,bld_state
        call tab_c_val
        cp 1
        scf
        ret nz
        ld hl,wk_state
        call tab_c
        ld d,(hl)               ; D = worker state
        ld a,b
        ld hl,type_net
        call add_hl_a
        ld a,(hl)
        inc a
        jr z,bs_gather
        ld a,d                  ; processors: 0 idle, 1 working, 2 flag full
        or a
        jr nz,bs_proc_busy
        ld hl,wk_timer          ; idle, but just resting after the last one?
        call tab_c_val
        or a                    ; (clears carry)
        ld hl,st_resting
        ret nz
        ld hl,wk_idle           ; idle: a mine may have nothing to dig
        call tab_c_val
        cp IDLE_ENOUGH          ; (or there is enough of what it makes)
        ld hl,st_enough
        ret z
        cp IDLE_FULL            ; (or the store is full of it)
        ld hl,st_store_full
        ret z
        or a                    ; (clears carry: there is something to say)
        ld hl,st_nothing
        dec a
        ret z
        ld hl,st_used_up
        dec a
        ret z
        ld hl,st_wait_tab
        jr bs_by_type
bs_proc_busy:
        ld a,d
        dec a
        ld hl,st_work_tab
        jr z,bs_by_type
        ld hl,st_full
        or a
        ret
bs_gather:                      ; gatherers
        ld a,d
        or a
        jr nz,bs_busy
        ld hl,wk_idle           ; at home: resting, or found nothing to do
        call tab_c_val
        or a
        ld hl,st_resting
        ret z
        cp IDLE_FULL            ; the store is full of what it brings
        ld hl,st_store_full
        ret z
        ld e,a
        ld hl,st_idle
        ld a,b
        cp B_FARM
        jr nz,bs_idle_ret
        ld hl,st_crops_growing  ; a farmer: why there is nothing to do
        ld a,e
        cp 2
        jr z,bs_idle_ret
        ld hl,st_no_fields
bs_idle_ret:
        or a                    ; (carry clear)
        ret
bs_busy:
        cp WS_WAIT
        ld hl,st_full
        ret z
        ld hl,st_work_tab
bs_by_type:                     ; HL = table of texts by building type
        ld a,b
        add a,a
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        or a
        ret

draw_help:
        ld hl,txt_help_road
        ld a,(road_mode)
        or a
        jr nz,dh_print
        ld hl,txt_help
dh_print:
        call bank_text
        ld e,4*8
        ld a,3
        jr print_two

; HL = message (in block 5) for rows 2-3 (a '|' starts the second row)
set_message:
        call bank_text
        ld e,2*8
        ld a,1
        ; fall through

; E = first line, A = pen, HL = text: two rows of the left half, cleared
print_two:
        push hl
        push de
        call set_pen
        pop de
        ld d,LEFT_X
        call pos_at
        pop hl
        ld b,LW
        push de
        call print_pad
        pop de
        ld a,e
        add a,8
        ld e,a
        push hl
        call pos_at
        pop hl
        ld b,LW
        jp print_pad

; leaving the tools page: clear rows 2-3
tools_msg_clear:
        ld hl,txt_empty
        ld e,2*8
        ld a,1
        jp print_two

; HL = string, DE = buffer: copy it (not its 0), DE left after it
str_copy:
        ld a,(hl)
        or a
        ret z
        ld (de),a
        inc hl
        inc de
        jr str_copy

; A = 0-99 -> its digits at DE (no leading 0), DE left after them
str_num:
        ld b,'0'-1
sn_tens:
        inc b
        sub 10
        jr nc,sn_tens
        add a,'0'+10
        ld c,a
        ld a,b
        cp '0'
        jr z,sn_units
        ld (de),a
        inc de
sn_units:
        ld a,c
        ld (de),a
        inc de
        ret

; CHEAT (for testing; remove before release): key 1 adds one to the store
; of the good picked on the GOODS page, or the tool on the TOOLS page
cheat_good:
        ld a,(goods_sel)
        inc a
        call cheat_add
        ld a,1
        ld (stock_dirty),a
        ret
cheat_tool:                     ; (TOOLS or ARMOUR)
        call pdt_good
        call cheat_add
        ld a,1
        ld (tools_dirty),a
        ret
cheat_add:                      ; A = goods type: one more (99 at most)
        ld hl,stock
        call add_hl_a
        ld a,(hl)
        cp 99
        ret nc
        inc (hl)
        ret

; A = build list entry -> A = building type. Changes HL.
bl_type:
        ld hl,bl_types
        call add_hl_a
        ld a,(hl)
        ret
bl_types:       db 1, 2, 3, 4, 5, 6, 7, 8, B_PIGFARM, B_BUTCHER
                db B_MINE, B_IRONMINE, B_GOLDMINE, B_STONEMINE
                db B_SMELTER, B_GSMELTER, B_TOOLMAKER, B_WEAPONSMITH, B_GUARD, B_TOWER
                db B_STOREHOUSE, B_TRAINING

; Data kept in extra RAM block 5 (BANK_DATA): messages, descriptions,
; building pictures, goods icons. These copy a piece into low memory.
TXT_BUF     equ #0100       ; (the old ROM font area: always visible)
TXT_LEN     equ 128         ; (the longest text, with its 0, must fit)
PIC_BUF     equ #0180
ICON_BUF    equ #01D0
PTR_BUF     equ #01F0

; HL = text in block 5: print it (like print_str)
print_bstr:
        call bank_text
        jp print_str

; HL = text in block 5, B = width: print it padded (like print_pad)
print_bpad:
        push bc
        call bank_text
        pop bc
        jp print_pad

; HL = text in block 5 -> HL = TXT_BUF holding a copy
bank_text:
        ld de,TXT_BUF
        ld bc,TXT_LEN
        ; fall through
; HL = data in block 5, DE = buffer, BC = length -> HL = the buffer
bank_fetch:
        push de
        ld a,BANK_DATA
        call bank_copy
        pop hl
        ret

; HL = table, B = entries (may be 0), C = value -> A = how many equal C
count_eq:
        ld e,0
        ld a,b
        or a
        jr z,ce_done
ce_loop:
        ld a,(hl)
        cp c
        jr nz,ce_next
        inc e
ce_next:
        inc hl
        djnz ce_loop
ce_done:
        ld a,e
        ret

; --- drawing primitives ------------------------------------------------------

; D = byte column (0-79), E = panel line (0-47) -> HL = txt_pos = its screen
; address; txt_h = lines a character may use there (8, fewer at the bottom).
; Keeps DE.
pos_at:
        ld a,PANEL_H
        sub e
        cp 8
        jr c,pa_h
        ld a,8
pa_h:
        ld (txt_h),a
        ld a,e
        add a,PANEL_ROW*8       ; screen line
        push af
        rrca                    ; character row * 80
        rrca
        rrca
        and #1F
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld b,h
        ld c,l
        add hl,hl
        add hl,hl
        add hl,bc
        ld c,d                  ; + column
        ld b,0
        add hl,bc
        pop af                  ; + #800 per line within the row
        and 7
        add a,a
        add a,a
        add a,a
        add a,h
        add a,SCREEN/256
        ld h,a
        ld (txt_pos),hl
        ret

; HL = screen address -> the one a scanline below. Changes A only.
next_line:
        ld a,h
        add a,8
        ld h,a
        ret nc
        ld a,l
        add a,#50
        ld l,a
        ld a,h
        adc a,#C0
        ld h,a
        ret

; D = first byte, E = first line, B = width in bytes, C = lines, A = byte.
; Keeps DE.
fill_rect:
        push de
        push af
        push bc
        call pos_at
        pop bc
        pop af
        ld e,a
fr_row:
        push hl
        push bc
fr_byte:
        ld (hl),e
        inc hl
        djnz fr_byte
        pop bc
        pop hl
        call next_line
        dec c
        jr nz,fr_row
        pop de
        ret

; HL = text, B = width (1+): print up to a 0 or '|', then spaces to fill the
; width. HL is left after the '|' (or on the 0), ready for the next row.
print_pad:
        ld a,(hl)
        or a
        jr z,pp_fill
        inc hl
        cp '|'
        jr z,pp_fill
        push hl
        push bc
        call print_char
        pop bc
        pop hl
        djnz print_pad
        ld a,(hl)               ; full: skip a '|' that ends the row
        cp '|'
        ret nz
        inc hl
        ret
pp_fill:
        push hl
pp_space:
        push bc
        ld a,' '
        call print_char
        pop bc
        djnz pp_space
        pop hl
        ret

; HL = zero-terminated string; HL is left on the terminator
print_str:
        ld a,(hl)
        or a
        ret z
        inc hl
        push hl
        call print_char
        pop hl
        jr print_str

; A = 0-99, printed as two digits
print_num2:
        ld b,'0'-1
pn_loop:
        inc b
        sub 10
        jr nc,pn_loop
        add a,'0'+10
        push af
        ld a,b
        call print_char
        pop af
        jp print_char

; A = character (32-95), drawn at txt_pos (txt_h lines), which moves on a byte
print_char:
        sub 32
        ld hl,nfont
        jr pc_glyph

; A = letter A-Z in the small tab font (set txt_h to 5 first)
pc_glyph:
        add a,a
        add a,a
        call add_hl_a
        ex de,hl                ; DE = glyph: two lines a byte
        ld hl,(txt_pos)
        ld a,(txt_h)
        ld b,a
        ld c,0
pc_line:
        ld a,(de)
        bit 0,c
        jr nz,pc_odd
        rrca                    ; even line: high nibble
        rrca
        rrca
        rrca
        jr pc_nib
pc_odd:
        inc de
pc_nib:
        and #0F
        push hl
        ld hl,pentab
        add a,l
        ld l,a
        ld a,(hl)
        pop hl
        ld (hl),a
        call next_line
        inc c
        djnz pc_line
        ld hl,(txt_pos)
        inc hl
        ld (txt_pos),hl
        ret

; A = pen (bits 0-1) and paper (bits 4-5): build the nibble -> Mode 1 byte
; table. Entry n (font bits, left pixel = bit 3) = n * pen mask + (15-n) *
; paper mask, where a mask has bit 0 of the colour in the high nibble.
set_pen:
        push af
        call pen_mask
        ld d,a
        pop af
        rrca
        rrca
        rrca
        rrca
        call pen_mask
        ld e,a
        add a,a                 ; 15 * paper mask (16x, wrapping, less 1x)
        add a,a
        add a,a
        add a,a
        sub e
        ld hl,pentab
        ld b,16
sp_loop:
        ld (hl),a
        inc hl
        add a,d
        sub e
        djnz sp_loop
        ret

; A = colour in bits 0-1 -> A = 16 * bit 0 + bit 1
pen_mask:
        ld c,0
        rra
        jr nc,pm_bit1
        ld c,16
pm_bit1:
        rra
        jr nc,pm_done
        inc c
pm_done:
        ld a,c
        ret

; --- variables and text ------------------------------------------------------

txt_pos:        dw 0
txt_h:          db 8
page:           db PG_GOODS
build_sel:      db 0            ; build list entry (type - 1)
goods_sel:      db 0            ; goods page: the picked good (type - 1)
di_bld:         db 0

txt_empty:      db 0
txt_x:          db "X:",0
txt_y:          db " Y:",0
txt_open:       db " (",0
txt_colon:      db ": ",0
txt_waiting:    db " WAITING FOR ONE   ",0
txt_making:     db " BEING MADE   ",0
txt_ordered:    db " MORE ORDERED",0
tool_use:       dw tu_shovel, tu_hammer, tu_axe, tu_saw, tu_pick
                dw tu_rod, tu_scythe, tu_cleaver, tu_pliers, tu_staff
arm_use:        dw au_sword, au_shield, au_helm
tm_buf      equ #3F60       ; (96 bytes of low memory, up to SPR_BUF)
tools_sel:      db 0
arm_sel:        db 0
mil_sel:        db 0
tools_dirty:    db 0
goods_names:    dw gn_log, gn_plank, gn_stone, gn_fish, gn_grain
                dw gn_flour, gn_bread, gn_coal, gn_iron, gn_gold
                dw gn_ironbar, gn_goldbar, gn_sword, gn_shield, gn_meat, gn_pig
                dw gn_shovel, gn_hammer, gn_axe, gn_saw, gn_pick, gn_rod, gn_scythe
                dw gn_cleaver, gn_pliers, gn_staff, gn_helm

; what a building is doing, by building type (0 = the HQ, never shown)
st_work_tab:    dw st_idle, st_felling, st_sawing, st_planting, st_quarrying
                dw st_fishing, st_farming, st_milling, st_baking, st_mining
                dw st_idle, st_idle, st_idle
                dw st_mining, st_mining
                dw st_smelting, st_smelting, st_smithing, st_smithing, st_breeding
                dw st_butchering, st_mining, st_storing, st_train
st_wait_tab:    dw st_idle, st_idle, st_no_logs, st_idle, st_idle
                dw st_idle, st_idle, st_no_grain, st_no_flour, st_no_food
                dw st_idle, st_idle, st_idle
                dw st_no_food, st_no_food
                dw st_need_ore, st_need_gold, st_need_iron, st_need_iron2, st_no_grain
                dw st_need_pigs, st_no_food, st_storing, st_train
st_tool_tab:    dw st_need_shovel, st_need_hammer, st_need_axe, st_need_saw, st_need_pick
                dw st_need_rod, st_need_scythe, st_need_cleaver, st_need_pliers
st_mil_tab:     dw st_no_knight, st_knight_coming, st_guarded

bld_names:      dw bn_wood, bn_saw, bn_forester, bn_quarry, bn_fisher
                dw bn_farm, bn_mill, bn_bakery, bn_mine, bn_guard, bn_tower
                dw bn_tower, bn_iron, bn_gold
                dw bn_smelter, bn_gsmelter, bn_toolmaker, bn_weaponsmith, bn_pigfarm
                dw bn_butcher, bn_stonemine, bn_store, bn_train

bld_desc:       dw bd_wood, bd_saw, bd_forester, bd_quarry, bd_fisher
                dw bd_farm, bd_mill, bd_bakery, bd_mine, bd_guard, bd_tower
                dw bd_tower, bd_iron, bd_gold
                dw bd_smelter, bd_gsmelter, bd_toolmaker, bd_weaponsmith, bd_pigfarm
                dw bd_butcher, bd_stonemine, bd_store, bd_train

txt_not_yours:  db " (NOT YOUR LAND)",0
txt_rival_land: db " (RIVAL LAND)",0
txt_rival:      db "RIVAL ",0

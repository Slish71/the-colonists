; =============================================================================
;  pages.asm - the full-screen pages (GOODS, BUILD, JOBS, TOOLS, ARMOUR,
;  MILITARY).
;  TAB (or B for BUILD) opens them over the map, in Mode 0 colour; the game
;  is paused while one is open (mm_on = MM_PAGE); ESC goes back to the map.
;  The panel below becomes one plain area describing the highlighted item.
; =============================================================================

MM_PAGE     equ 2           ; mm_on while a page is open (1 = the minimap)
PG_ARMOUR   equ 4
PG_MIL      equ 5
NUM_PAGES   equ 6

; Mode 0 inks (the map palette)
K_BLACK     equ 0
K_BGREEN    equ 2
K_BBLUE     equ 5
K_SKY       equ 6
K_PALE      equ 8
K_DRED      equ 9
K_ORANGE    equ 10
K_GREY      equ 11
K_WHITE     equ 12
K_RED       equ 14
K_YELLOW    equ 15

; -----------------------------------------------------------------------------
; Opening, switching, closing

; A = page: open it (from the map)
page_open:
        ld b,a
        ld a,(mm_on)
        or a
        ret nz                  ; (the minimap is open)
        ld a,(road_mode)
        or a
        ret nz                  ; (not while laying a road)
        ld a,b
        ld (page),a
        xor a
        ld (place_type),a       ; (stop placing a building)
        ld a,MM_PAGE
        ld (mm_on),a
        ; fall through
; draw the whole page and its panel
page_redraw:
        ld de,0                 ; the map area: black
        ld bc,80*256 + VIEW_H*16
        ld a,K_BLACK
        call m0_fill
        call pg_tabs
        call pg_content
        jp pg_panel

page_close:
        xor a
        ld (mm_on),a
        ld (rq_count),a
        call draw_view
        ld a,1
        ld (all_lost),a
        ld (spr_recalc),a
        ld (info_dirty),a
        ld (help_dirty),a
        ld de,0                 ; the panel back as it was
        ld bc,80*256 + PANEL_H
        xor a
        call fill_rect
        call draw_panel_static
        jp erase_cursor

; the keys while a page is open
page_input:
        call read_digit
        ld (digit),a
        call read_actions
        ld (actions),a
        bit 3,a                 ; ESC: back to the map
        jr nz,page_close
        bit 6,a                 ; TAB: the next page
        jr z,pi_no_tab
        ld a,(page)
        inc a
        cp NUM_PAGES
        jr c,pi_page
        xor a
pi_page:
        ld (page),a
        jp page_redraw
pi_no_tab:
        ld a,(page)
        cp PG_BUILD
        jr nz,pi_not_build
        ld a,(actions)          ; build page: fire places the picked one
        bit 4,a
        jr z,pi_keys
        ld a,(build_sel)
        call bl_type
        push af
        call page_close
        pop af
        ld (place_type),a
        call erase_cursor       ; (the placing frame: all its cells)
        ld hl,msg_place
        jp set_message
pi_not_build:
        ld a,(digit)            ; CHEAT (testing): 1 adds the picked good
        cp 1                    ; or tool
        jr nz,pi_keys
        ld a,(page)
        cp PG_GOODS
        jr nz,pi_cheat_tool
        call cheat_good
        jp pi_changed
pi_cheat_tool:
        cp PG_TOOLS
        jr z,pi_cheat_t
        cp PG_ARMOUR
        jr nz,pi_cheat_mil
pi_cheat_t:
        call cheat_tool
        jp pi_changed
pi_cheat_mil:
        cp PG_MIL
        jr nz,pi_keys
        ld a,(mil_sel)
        call rank_give
        jp pi_changed
pi_keys:
        call pi_list            ; TOOLS, MILITARY: , and . fewer / more
        jr c,pi_no_order
        call read_scroll
        or a
        jr z,pi_no_order
        ld b,a
        ld hl,(pl_ord)
        call pl_at
        ld a,(hl)
        add a,b
        cp 100                  ; (0-99; -1 is 255)
        ret nc
        ld (hl),a
        jp pi_changed
pi_no_order:
        call get_dir            ; D = dx, E = dy (repeating while held)
        ld a,d
        or e
        jr nz,pi_dir
        xor a
        ld (repeat_cnt),a
        ret
pi_dir:
        ld a,(repeat_cnt)
        or a
        jr z,pi_go
        dec a
        ld (repeat_cnt),a
        ret
pi_go:
        ld a,REPEAT_FRAMES
        ld (repeat_cnt),a
        ld a,(page)
        cp PG_GOODS
        jr z,pi_goods
        cp PG_BUILD
        jr z,pi_build
        push de
        call pi_list            ; tools, military: up/down pick,
        pop de
        ret c                   ; left/right priority
        ld a,e
        or a
        jr z,pi_pri
        ld hl,(pl_sel)
        add a,(hl)
        ld b,a
        ld a,(pl_n)
        dec a
        cp b
        ret c
        ld (hl),b
        jr pi_changed
pi_pri:
        ld a,d                  ; (left: towards P1, right: towards OFF)
        neg
        ld b,a
        ld hl,(pl_pri)
        call pl_at
        ld a,(hl)
        add a,b
        cp 5
        ret nc
        ld (hl),a
        jr pi_changed
pi_goods:                       ; goods: up/down one, left/right a column
        ld a,d
        ld b,GD_ROWS
        call pi_mul
        add a,e
        ld hl,goods_sel
        add a,(hl)
        cp NUM_GOODS
        ret nc
        ld (hl),a
        jr pi_changed
pi_build:                       ; build: left/right one, up/down a row
        ld a,e
        ld b,BD_COLS
        call pi_mul
        add a,d
        ld hl,build_sel
        add a,(hl)
        cp NUM_BTYPES
        ret nc
        ld (hl),a
pi_changed:
        call pg_content
pg_panel:
        call pg_detail
        ld hl,k7_badge          ; (garrison.asm)
        jp att_call
; the TOOLS, ARMOUR and MILITARY pages are lists with a priority and a number
; each: their tables -> pl_sel, pl_n, pl_pri, pl_ord (carry if not such a page)
pi_list:
        ld a,(page)
        ld hl,pl_tools
        cp PG_TOOLS
        jr z,pil_set
        ld hl,pl_arm
        cp PG_ARMOUR
        jr z,pil_set
        ld hl,pl_mil
        cp PG_MIL
        scf
        ret nz
pil_set:
        ld de,pl_sel
        ld bc,7
        ldir
        ld a,(page)             ; no training ground: militia only
        cp PG_MIL
        jr nz,pil_ok
        ld a,(pml_tg)
        or a
        jr nz,pil_ok
        inc a
        ld (pl_n),a
pil_ok:
        or a
        ret
; HL = a table -> HL = its entry for the picked row
pl_at:
        push de
        ex de,hl
        ld hl,(pl_sel)
        ld a,(hl)
        ex de,hl
        pop de
        jp add_hl_a
pl_tools:       dw tools_sel
                db NUM_TOOLS
                dw tool_pri, tool_order
pl_arm:         dw arm_sel
                db 3
                dw arm_pri, arm_order
pl_mil:         dw mil_sel
                db NUM_RANKS
                dw mil_pri, mil_make
pl_sel:         dw 0
pl_n:           db 0
pl_pri:         dw 0
pl_ord:         dw 0

pi_mul:                         ; A = -1, 0 or 1 -> A * B
        or a
        ret z
        bit 7,a
        ld a,b
        ret z
        neg
        ret

; -----------------------------------------------------------------------------
; The tabs, the frame, and the contents of each page

pg_tabs:
        ld hl,pg_names
        ld d,1                  ; D = byte column
        ld c,0                  ; C = page
pt_loop:
        push bc
        push hl
        call str_len            ; B = letters
        ld a,b
        add a,a
        inc a
        ld (pt_w),a             ; width in bytes
        ld a,(page)
        cp c
        jr nz,pt_behind
        ld e,0                  ; in front: orange, white letters
        ld a,(pt_w)
        ld b,a
        ld c,10
        ld a,K_ORANGE
        push de
        call m0_fill
        pop de
        ld a,K_WHITE
        ld c,K_ORANGE
        ld e,1
        jr pt_text
pt_behind:
        ld e,2                  ; behind: dark red, pale letters
        ld a,(pt_w)
        ld b,a
        ld c,8
        ld a,K_DRED
        push de
        call m0_fill
        pop de
        ld a,K_PALE
        ld c,K_DRED
        ld e,2
pt_text:
        call m0_colour
        pop hl
        push hl
        inc d
        call m0_text
        pop hl
        call str_skip           ; HL = the next name
        pop bc
        inc d                   ; D = the next tab's column (a gap)
        inc c
        ld a,c
        cp NUM_PAGES
        jr nz,pt_loop
        ld de,10                ; the frame (PAUSED: pg_badge): orange round the page
        ld bc,80*256 + 1
        ld a,K_ORANGE
        call m0_fill
        ld de,VIEW_H*16-1
        ld bc,80*256 + 1
        ld a,K_ORANGE
        call m0_fill
        ld de,10
        ld bc,1*256 + VIEW_H*16-10
        ld a,K_ORANGE
        call m0_fill
        ld de,79*256 + 10
        ld bc,1*256 + VIEW_H*16-10
        ld a,K_ORANGE
        jp m0_fill

pg_content:
        xor a                   ; (black unless a row says otherwise)
        ld (pg_bg),a
        ld a,(page)
        cp PG_BUILD
        jp z,page_build
        cp PG_JOBS
        jp z,page_jobs
        cp PG_TOOLS
        jp z,page_tools
        cp PG_ARMOUR
        jp z,page_tools
        cp PG_MIL
        jp z,page_mil
        ; fall through

; GOODS: every good with its icon and how many the store holds / room
GD_ROWS     equ 14
page_goods:
        ld a,K_YELLOW
        ld c,K_BLACK
        call m0_colour
        ld hl,txt_in_store_room
        ld de,2*256 + 13
        call m0_text
        ld a,(store_cap)
        call m0_num2
        ld a,')'
        call m0_char_at
        xor a
pgg_loop:
        ld (pg_i),a
        call pgg_row
        ld a,(pg_i)
        inc a
        cp NUM_GOODS
        jr nz,pgg_loop
        ret
pgg_row:                        ; row pg_i
        ld b,0                  ; column: 1 or 40
        ld c,a
        cp GD_ROWS
        jr c,pgr_col
        sub GD_ROWS
        ld c,a
        ld b,39
pgr_col:
        ld a,b
        inc a
        ld (pg_col),a
        ld a,c                  ; line 23 + row * 8
        add a,a
        add a,a
        add a,a
        add a,23
        ld (pg_line),a
        call pg_paper           ; blue if picked
        ld a,(pg_col)
        ld d,a
        ld a,(pg_line)
        dec a
        ld e,a
        ld bc,38*256 + 8
        ld a,(pg_bg)
        call m0_fill
        ld a,(pg_col)           ; the icon
        inc a
        ld d,a
        ld a,(pg_line)
        ld e,a
        ld a,(pg_i)
        call m0_icon
        ld a,(pg_i)             ; the name
        call pg_good_name
        ld a,K_WHITE
        call pg_ink
        ld a,(pg_col)
        add a,6
        ld d,a
        ld a,(pg_line)
        ld e,a
        ld hl,tm_buf
        call m0_text
        ld a,(pg_i)             ; nn/cc: red if none, orange if full
        inc a
        ld hl,stock
        call add_hl_a
        ld a,(hl)
        ld (pg_n),a
        ld b,K_SKY
        or a
        jr nz,pgr_some
        ld b,K_RED
pgr_some:
        ld hl,store_cap
        cp (hl)
        jr c,pgr_room
        ld b,K_ORANGE
pgr_room:
        ld a,b
        call pg_ink
        ld a,(pg_col)
        add a,26
        ld d,a
        ld a,(pg_line)
        ld e,a
        ld a,(pg_n)
        call m0_num2
        ld a,'/'
        call m0_char_at
        ld a,(store_cap)
        jp m0_num2

; BUILD: every building, three a row, its picture, name and cost
BD_COLS     equ 3
page_build:
        xor a
pgb_loop:
        ld (pg_i),a
        call pgb_card
        ld a,(pg_i)
        inc a
        cp NUM_BTYPES
        jr nz,pgb_loop
        ret
pgb_card:
        ld b,0                  ; column (i mod 3) * 26 + 1, line 12 + row*18
        ld c,a
pgc_div:
        ld a,c
        cp BD_COLS
        jr c,pgc_have
        sub BD_COLS
        ld c,a
        inc b
        jr pgc_div
pgc_have:
        ld a,c                  ; C = column, B = row
        add a,a
        ld e,a
        add a,a
        add a,a
        add a,a
        add a,e
        add a,e
        add a,e
        add a,e
        add a,e
        inc a                   ; (26 = 16 + 8 + 2)
        ld (pg_col),a
        ld a,b                  ; line 12 + row * 16
        add a,a
        add a,a
        add a,a
        add a,a
        add a,12
        ld (pg_line),a
        call pg_paper
        ld a,(pg_col)
        ld d,a
        ld a,(pg_line)
        ld e,a
        ld bc,25*256 + 16
        ld a,(pg_bg)
        call m0_fill
        ld a,(pg_i)             ; its type and picture
        call bl_type
        ld (pg_type),a
        ld a,(pg_col)
        inc a
        ld d,a
        ld a,(pg_line)
        ld e,a
        ld a,(pg_type)
        call pg_pic
        ld a,(pg_type)          ; its name
        dec a
        add a,a
        ld hl,bld_names
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld b,7
        call pg_bank_name
        ld a,K_WHITE
        call pg_ink
        ld a,(pg_col)
        add a,10
        ld d,a
        ld a,(pg_line)
        inc a
        ld e,a
        ld hl,tm_buf
        call m0_text
        ld a,K_ORANGE           ; its cost: nP nS
        call pg_ink
        ld a,(pg_col)
        add a,10
        ld d,a
        ld a,(pg_line)
        add a,9
        ld e,a
        ld a,(pg_type)
        ld hl,cost_planks
        call add_hl_a
        ld a,(hl)
        call m0_digit
        ld a,'P'
        call m0_char_at
        ld a,' '
        call m0_char_at
        ld a,(pg_type)
        ld hl,cost_stone
        call add_hl_a
        ld a,(hl)
        call m0_digit
        ld a,'S'
        jp m0_char_at
; A = building type (1+), D = byte column, E = line: its 16 x 16 picture
; from block 5, the ground (pen 0) showing the paper pg_bg
pg_pic:
        dec a
        ld l,a
        ld h,0
        add hl,hl               ; *128
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,bld_pics
        add hl,bc
        ld (pp_src),hl
        ld a,(pg_bg)            ; the paper's left and right pixel bits
        ld hl,mm_pixl
        call add_hl_a
        ld a,(hl)
        ld (pp_pl),a
        ld a,(pg_bg)
        ld hl,mm_pixr
        call add_hl_a
        ld a,(hl)
        ld (pp_pr),a
        ld c,16
pp_row:
        push bc
        push de
        ld hl,(pp_src)          ; a line of the picture
        ld de,ICON_BUF
        ld bc,8
        call bank_fetch
        ld hl,(pp_src)
        ld bc,8
        add hl,bc
        ld (pp_src),hl
        pop de
        push de
        ld a,e
        ld e,d
        call line_addr
        ld hl,ICON_BUF
        ld b,8
pp_byte:
        ld a,(hl)
        ld c,a
        and #AA                 ; left pixel pen 0: the paper
        jr nz,pp_left
        ld a,(pp_pl)
        or c
        ld c,a
pp_left:
        ld a,c
        and #55                 ; right pixel pen 0: the paper
        jr nz,pp_right
        ld a,(pp_pr)
        or c
        ld c,a
pp_right:
        ld a,c
        ld (de),a
        inc hl
        inc de
        djnz pp_byte
        pop de
        inc e
        pop bc
        dec c
        jr nz,pp_row
        ret
pp_src:         dw 0
pp_pl:          db 0
pp_pr:          db 0

; JOBS: your people and buildings
page_jobs:
        call pj_gather
        ld hl,pj_tab
pj_loop:
        ld e,(hl)               ; label (block 5), 0 = the end
        inc hl
        ld d,(hl)
        inc hl
        ld a,d
        or e
        ret z
        push hl
        ex de,hl
        call bank_text
        ex (sp),hl              ; HL = the entry's column, line, value
        ld d,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld a,(hl)
        inc hl
        ex (sp),hl              ; HL = the label's text
        ld (pj_v),a
        push de
        inc a                   ; #FF: a heading (yellow, no number)
        ld a,K_YELLOW
        jr z,pj_ink
        ld a,K_WHITE
pj_ink:
        ld c,K_BLACK
        push hl
        call m0_colour
        pop hl
        pop de
        push de
        call m0_text
        pop de
        ld a,(pj_v)
        cp #FF
        jr z,pj_next
        ld hl,PJ_VALS
        call add_hl_a
        ld a,(hl)
        push af
        ld a,K_SKY
        call pg_ink
        ld a,d                  ; the number 28 bytes along
        add a,28
        ld d,a
        pop af
        call m0_num2
pj_next:
        pop hl
        jr pj_loop

; the counts, into PJ_VALS: 0 settlers, 1 carriers, 2 workers, 3 geologists,
; 4 knights at the HQ, 5 guarding, 6 working, 7 sites, 8 guard huts,
; 9 towers, 10 storehouses, 11 training grounds
PJ_VALS     equ tm_buf + 64
pj_gather:
        ld hl,PJ_VALS
        ld b,12
pjg_clear:
        ld (hl),0
        inc hl
        djnz pjg_clear
        ld a,(settlers)
        ld (PJ_VALS+0),a
        ld a,(knights)
        ld (PJ_VALS+4),a
        ld a,(num_stores)
        ld (PJ_VALS+10),a
        ld hl,car_state         ; carriers: roads with one idle or busy
        ld a,(num_segs)
        or a
        jr z,pjg_blds
        ld b,a
pjg_car:
        ld a,(hl)
        cp CS_NONE
        jr nc,pjg_car_no
        ld a,(PJ_VALS+1)
        inc a
        ld (PJ_VALS+1),a
pjg_car_no:
        inc hl
        djnz pjg_car
pjg_blds:
        ld a,(num_blds)
        or a
        ret z
        ld b,a
        ld c,0
pjg_bld:
        push bc
        call pjg_one
        pop bc
        inc c
        djnz pjg_bld
        ret
pjg_one:                        ; building C
        ld hl,bld_state
        call tab_c_val
        ld e,3                  ; a geologist
        cp ST_GEO
        jr z,pjg_inc
        ld e,7                  ; a site
        or a
        jr z,pjg_inc
        dec a
        ret nz                  ; (walkers)
        ld hl,bld_type
        call tab_c_val
        or a
        ret z                   ; (the HQ)
        ld b,a
        ld a,(PJ_VALS+6)        ; working
        inc a
        ld (PJ_VALS+6),a
        ld a,b
        ld e,11
        cp B_TRAINING
        jr z,pjg_inc
        cp B_STOREHOUSE
        ret z
        call is_military
        jr nz,pjg_worker
        ld e,8                  ; guard hut or tower; guarded?
        cp B_GUARD
        jr z,pjg_mil
        inc e
pjg_mil:
        call pjg_inc
        call gar_count          ; soldiers inside
        ld hl,PJ_VALS+5
        add a,(hl)
        ld (hl),a
        ret
pjg_worker:                     ; a worker, unless waiting for a tool
        ld hl,wk_idle           ; (or not there yet)
        call tab_c_val
        cp WAIT_TOOL
        ret z
        cp WAIT_WORKER
        ret nc
        ld e,2
pjg_inc:                        ; PJ_VALS[E] += 1
        ld hl,PJ_VALS
        ld a,e
        call add_hl_a
        inc (hl)
        ret

; label, byte column, line, value (#FF = a heading)
pj_tab:         dw tj_people
                db 2, 13, #FF
                dw tj_settlers
                db 2, 23, 0
                dw tj_carriers
                db 2, 32, 1
                dw tj_workers
                db 2, 41, 2
                dw tj_geologists
                db 2, 50, 3
                dw tj_soldiers
                db 42, 13, #FF
                dw tj_knights
                db 42, 23, 4
                dw tj_guarding
                db 42, 32, 5
                dw tj_buildings
                db 2, 68, #FF
                dw tj_working
                db 2, 78, 6
                dw tj_sites
                db 2, 87, 7
                dw tj_guards
                db 2, 96, 8
                dw tj_towers
                db 42, 78, 9
                dw tj_stores
                db 42, 87, 10
                dw tj_training
                db 42, 96, 11
                dw 0

; TOOLS: what the toolmakers make (shared by them all)
; TOOLS and ARMOUR: a list of goods (pi_list's tables; pl_good) with their
; priority, how many are ordered, stored, waited for and being made
page_tools:
        call pi_list
        ld a,K_YELLOW
        ld c,K_BLACK
        call m0_colour
        ld hl,txt_tools_head
        ld a,(page)
        cp PG_ARMOUR
        jr nz,pgt_head
        ld hl,txt_arm_head
pgt_head:
        call bank_text
        ld de,2*256 + 13
        call m0_text
        xor a
pgt_loop:
        ld (pg_i),a
        call pgt_row
        ld a,(pg_i)
        inc a
        ld hl,pl_n
        cp (hl)
        jr nz,pgt_loop
        ret
; A = row -> A = its goods type (TOOLS: shovel on; ARMOUR: arm_goods).
; Changes C, HL.
pl_good:
        ld c,a
        ld a,(page)
        cp PG_ARMOUR
        ld a,c
        jr z,plg_arm
        add a,G_SHOVEL
        ret
plg_arm:
        ld hl,arm_goods
        jp add_hl_a_val
pgt_row:
        ld a,(pg_i)             ; line 25 + i * 12
        ld b,a
        add a,a
        add a,b
        add a,a
        add a,a
        add a,25
        ld (pg_line),a
        ld hl,(pl_sel)          ; blue if picked
        ld a,(pg_i)
        cp (hl)
        ld a,K_BLACK
        jr nz,pgt_bg
        ld a,K_BBLUE
pgt_bg:
        ld (pg_bg),a
        ld a,(pg_line)
        sub 2
        ld e,a
        ld d,1
        ld bc,78*256 + 11
        ld a,(pg_bg)
        call m0_fill
        ld a,(pg_line)          ; icon
        ld e,a
        ld d,2
        ld a,(pg_i)
        call pl_good
        dec a
        call m0_icon
        ld a,(pg_i)             ; name
        call pl_good
        dec a
        call pg_good_name
        ld a,K_WHITE
        call pg_ink
        ld a,(pg_line)
        ld e,a
        ld d,8
        ld hl,tm_buf
        call m0_text
        ld hl,(pl_pri)          ; its priority: P1 (most) - P4, or OFF
        ld a,(pg_i)
        call add_hl_a
        ld a,(hl)
        ld d,28
        call pg_pips
        ld hl,(pl_ord)          ; how many ordered (grey if none)
        ld a,(pg_i)
        call add_hl_a
        ld a,(hl)
        ld (pg_n),a
        or a
        ld a,K_WHITE
        jr nz,pgt_o
        ld a,K_GREY
pgt_o:
        call pg_ink
        ld a,(pg_line)
        ld e,a
        ld d,40
        ld a,(pg_n)
        call m0_num2
        ld a,K_SKY              ; in store, waiting for one, being made
        call pg_ink
        ld a,(pg_line)
        ld e,a
        ld d,54
        ld a,(pg_i)
        call pl_good
        ld hl,stock
        call add_hl_a
        ld a,(hl)
        call m0_num2
        ld a,(pg_i)
        call pl_good
        push de
        call tool_waiting
        pop de
        ld (pg_n),a
        or a
        ld a,K_SKY
        jr z,pgt_w
        ld a,K_RED
pgt_w:
        call pg_ink
        ld d,64
        ld a,(pg_n)
        call m0_num2
        ld a,K_SKY
        call pg_ink
        ld a,(pg_i)
        call pl_good
        push de
        call tool_making
        pop de
        ld d,74
        jp m0_num2

; MILITARY: the ranks with what they need, priority and how many to make;
; the training grounds and what each is doing
page_mil:
        ld hl,has_tg            ; a training ground? (block 7)
        call att_call
        ld (pml_tg),a
        or a
        jr nz,pml_have
        ld (mil_sel),a          ; (no: militia picked)
pml_have:
        ld a,K_YELLOW
        ld c,K_BLACK
        call m0_colour
        ld hl,txt_mil_head
        call bank_text
        ld de,2*256 + 13
        call m0_text
        xor a
pml_loop:
        ld (pg_i),a
        call pml_row
        ld a,(pg_i)
        inc a
        cp NUM_RANKS
        jr nz,pml_loop
        ld de,1*256 + 89        ; a line, then the training grounds
        ld bc,78*256 + 1
        ld a,K_ORANGE
        call m0_fill
        xor a
        ld (pg_bg),a
        ld a,K_YELLOW
        call pg_ink
        ld hl,txt_mil_tg
        call bank_text
        ld de,2*256 + 93
        call m0_text
        call pml_grounds
        ld a,K_GREY
        call pg_ink
        ld hl,txt_mil_foot
        call bank_text
        ld de,2*256 + 134
        jp m0_text

pml_row:                        ; rank pg_i: line 25 + i * 13
        ld b,a
        add a,a
        add a,b
        add a,a
        add a,a
        add a,b
        add a,25
        ld (pg_line),a
        ld a,(pg_i)             ; blue if picked
        ld hl,mil_sel
        cp (hl)
        ld a,K_BLACK
        jr nz,pml_bg
        ld a,K_BBLUE
pml_bg:
        ld (pg_bg),a
        ld a,(pg_line)
        sub 3
        ld e,a
        ld d,1
        ld bc,78*256 + 13
        ld a,(pg_bg)
        call m0_fill
        ld a,(pg_line)          ; the figure
        sub 2
        ld e,a
        ld d,2
        ld a,(pg_i)
        add a,SPR_RANK
        call m0_sprite
        ld a,(pg_i)             ; the name
        add a,a
        ld hl,rank_names
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call bank_text
        push hl
        ld a,(pml_tg)           ; grey: not without a training ground
        or a
        ld a,K_WHITE
        jr nz,pml_ink
        ld a,(pg_i)
        or a
        ld a,K_WHITE
        jr z,pml_ink
        ld a,K_GREY
pml_ink:
        call pg_ink
        pop hl
        ld a,(pg_line)
        ld e,a
        ld d,6
        call m0_text
        ld a,(pg_i)             ; what it needs: up to 3 icons
        ld b,a
        add a,a
        add a,b
        ld hl,rank_icons
        call add_hl_a
        ld d,28
        ld b,3
pml_icon:
        ld a,(hl)
        or a
        jr z,pml_pri
        push bc
        push hl
        push de
        dec a
        ld e,a
        ld a,(pg_line)
        ld c,a
        ld a,e
        ld e,c
        call m0_icon
        pop de
        ld a,d
        add a,5
        ld d,a
        pop hl
        pop bc
        inc hl
        djnz pml_icon
pml_pri:
        ld a,(pg_i)             ; priority: four bars
        ld hl,mil_pri
        call add_hl_a
        ld a,(hl)
        ld d,46
        call pg_pips
        ld a,(pg_i)             ; how many to make (grey if none)
        ld hl,mil_make
        call add_hl_a
        ld a,(hl)
        ld (pg_n),a
        or a
        ld a,K_WHITE
        jr nz,pml_mk
        ld a,K_GREY
pml_mk:
        call pg_ink
        ld a,(pg_line)
        ld e,a
        ld d,64
        ld a,(pg_n)
        jp m0_num2

; the training grounds: "n  RANK  nn S LEFT" or "n  IDLE" (the first 3)
pml_grounds:
        xor a
        ld (pg_n),a             ; (how many shown)
        ld a,(num_blds)
        or a
        jr z,pmg_none
        ld b,a
        ld c,0
pmg_loop:
        push bc
        call pmg_one
        pop bc
        inc c
        djnz pmg_loop
        ld a,(pg_n)
        or a
        ret nz
pmg_none:
        ld a,K_GREY
        call pg_ink
        ld hl,txt_mil_none
        call bank_text
        ld de,2*256 + 104
        jp m0_text
pmg_one:
        ld a,c
        ld (pmg_c),a
        ld a,(pg_n)
        cp 3
        ret nc
        ld hl,bld_state
        call tab_c_val
        cp 1
        ret nz
        ld hl,bld_type
        call tab_c_val
        cp B_TRAINING
        ret nz
        ld hl,pg_n
        inc (hl)
        ld de,tm_buf            ; its number
        ld a,(pg_n)
        call str_num
        ld a,' '
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld a,(pmg_c)
        ld hl,wk_carry
        call add_hl_a
        ld a,(hl)
        or a
        jr nz,pmg_busy
        push de
        ld hl,txt_mil_idle
        call bank_text
        pop de
        call str_copy
        ld a,K_GREY
        jr pmg_print
pmg_busy:
        push bc                 ; the rank's name, then the time left
        dec a
        add a,a
        ld hl,rank_names
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        push de
        call bank_text
        pop de
        call str_copy
        ld a,' '
        ld (de),a
        inc de
        ld (de),a
        inc de
        pop bc
        ld a,(pmg_c)
        ld hl,wk_timer
        call add_hl_a
        ld a,(hl)               ; units of 0.64 s: about * 5/8
        srl a
        ld b,a
        srl a
        srl a
        add a,b
        cp 100
        jr c,pmg_secs
        ld a,99
pmg_secs:
        call str_num
        push de
        ld hl,txt_mil_left
        call bank_text
        pop de
        call str_copy
        ld a,K_WHITE
pmg_print:
        push af
        xor a
        ld (de),a
        pop af
        call pg_ink
        ld a,(pg_n)             ; line 94 + n * 10
        ld b,a
        add a,a
        add a,a
        add a,b
        add a,a
        add a,94
        ld e,a
        ld d,2
        ld hl,tm_buf
        jp m0_text
pmg_c:          db 0

; A = priority 0-4 (4 = most), D = byte column, line pg_line: shown as
; P1 (most) ... P4, or OFF
pg_pips:
        ld hl,pgp_txt
        or a
        jr z,pgp_off
        ld b,a
        ld a,'5'
        sub b
        ld (pgp_txt+1),a
        ld a,K_WHITE
        jr pgp_show
pgp_off:
        ld hl,pgp_off_t
        ld a,K_GREY
pgp_show:
        push hl
        push de
        call pg_ink
        pop de
        pop hl
        ld a,(pg_line)
        ld e,a
        jp m0_text
pgp_txt:        db "P1",0
pml_tg:         db 0
pgp_off_t:      db "OFF",0

; A = sprite number, D = byte column, E = line: drawn over what is there
; (its mask keeps the paper)
SPR_RANK    equ 47
m0_sprite:
        push de
        call sprite_addr
        ld de,SPR_BUF
        ld bc,SPRITE_H*4
        call bank_fetch
        pop de
        ld a,SPRITE_H
        ld (ms_n),a
ms_line:
        push hl
        push de
        ld a,e
        ld e,d
        call line_addr
        pop bc                  ; B = column, C = line
        pop hl
        ld a,(de)
        and (hl)
        inc hl
        or (hl)
        inc hl
        ld (de),a
        inc de
        ld a,(de)
        and (hl)
        inc hl
        or (hl)
        inc hl
        ld (de),a
        ld d,b
        ld e,c
        inc e
        ld a,(ms_n)
        dec a
        ld (ms_n),a
        jr nz,ms_line
        ret
ms_n:           db 0

rank_names:     dw rn_0, rn_1, rn_2, rn_3, rn_4
rank_ndesc:     dw rnd_0, rnd_1, rnd_2, rnd_3, rnd_4
rank_icons:     db G_HAMMER, 0, 0, G_STAFF, 0, 0, G_SWORD, 0, 0
                db G_SWORD, G_SHIELD, 0, G_SWORD, G_SHIELD, G_HELM

; -----------------------------------------------------------------------------
; The panel while a page is open: what the highlighted item is

pg_detail:
        ld de,0                 ; clear it
        ld bc,80*256 + PANEL_H
        xor a
        call fill_rect
        ld a,(page)
        cp PG_BUILD
        jp z,pd_build
        cp PG_TOOLS
        jp z,pd_tools
        cp PG_ARMOUR
        jp z,pd_tools
        cp PG_GOODS
        jr z,pd_goods
        cp PG_MIL
        jp z,pd_mil
        ld hl,txt_keys_page     ; JOBS: just the keys
        jp pd_keys
pd_goods:
        ld a,(goods_sel)        ; NAME - nn IN THE STORE, ROOM FOR cc
        call pg_good_name_full
        ld hl,txt_dash
        call str_copy
        ld a,(goods_sel)
        inc a
        ld hl,stock
        call add_hl_a
        ld a,(hl)
        call str_num
        ld hl,txt_in_store_room2
        call str_copy
        ld a,(store_cap)
        call str_num
        xor a
        ld (de),a
        ld hl,tm_buf
        ld e,0
        ld a,2
        call pd_row
        ld de,tm_buf            ; ON THE ROADS: n
        ld hl,txt_on_roads
        call str_copy
        ld a,(goods_sel)
        inc a
        push de
        call goods_out
        pop de
        call str_num
        xor a
        ld (de),a
        ld hl,tm_buf
        ld e,8
        ld a,1
        call pd_row
        ld hl,txt_keys_goods
        jp pd_keys
pd_build:
        ld a,(build_sel)        ; its name, what it does, cost, tool
        call bl_type
        ld (pg_type),a
        dec a
        add a,a
        push af
        ld hl,bld_names
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call bank_text
        ld e,0
        ld a,2
        call pd_row
        pop af
        ld hl,bld_desc
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call bank_text
        ld e,8
        ld a,1
        call pd_row
        ld de,tm_buf            ; COST: n PLANKS, n STONE
        ld hl,txt_cost
        call str_copy
        ld a,(pg_type)
        ld hl,cost_planks
        call add_hl_a
        ld a,(hl)
        call str_num
        ld hl,txt_planks_comma
        call str_copy
        ld a,(pg_type)
        ld hl,cost_stone
        call add_hl_a
        ld a,(hl)
        call str_num
        ld hl,txt_stone
        call str_copy
        xor a
        ld (de),a
        ld hl,tm_buf
        ld e,16
        ld a,1
        call pd_row
        ld a,(pg_type)          ; ITS WORKER NEEDS: AXES
        ld hl,type_tool
        call add_hl_a
        ld a,(hl)
        or a
        jr z,pdb_keys
        dec a
        push af
        ld de,tm_buf
        ld hl,txt_needs
        call str_copy
        pop af
        call pg_append_name
        xor a
        ld (de),a
        ld hl,tm_buf
        ld e,24
        ld a,1
        call pd_row
pdb_keys:
        ld hl,txt_keys_build
        jp pd_keys
pd_tools:
        ld de,tm_buf            ; NAME: FOR ... (tool_use / arm_use)
        ld hl,(pl_sel)
        ld a,(hl)
        add a,a
        ld b,a
        ld hl,tool_use
        ld a,(page)
        cp PG_ARMOUR
        jr nz,pdt_use
        ld hl,arm_use
pdt_use:
        ld a,b
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        push de                 ; (its use is in block 5)
        call bank_text
        pop de
        call str_copy
        xor a
        ld (de),a
        ld hl,tm_buf
        ld e,0
        ld a,2
        call pd_row
        ld de,tm_buf            ; n WAITING FOR ONE   n BEING MADE
        call pdt_good
        push de
        call tool_waiting
        pop de
        call str_num
        ld hl,txt_waiting
        call str_copy
        call pdt_good
        push de
        call tool_making
        pop de
        call str_num
        ld hl,txt_making
        call str_copy
        ld hl,(pl_ord)
        call pl_at
        ld a,(hl)
        call str_num
        ld hl,txt_ordered
        call str_copy
        xor a
        ld (de),a
        ld hl,tm_buf
        ld e,8
        ld a,1
        call pd_row
        ld hl,txt_keys_tools
        jp pd_keys
pdt_good:                       ; -> A = the picked row's goods type
        ld hl,(pl_sel)
        ld a,(hl)
        jp pl_good

pd_mil:
        ld a,(mil_sel)          ; NAME - PRIORITY n, n TO MAKE
        add a,a
        ld (pg_n),a
        ld hl,rank_names
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call bank_text
        ld de,tm_buf
        call str_copy
        ld hl,txt_mil_pri
        call pdm_bank
        ld a,(mil_sel)
        ld hl,mil_pri
        call add_hl_a
        ld a,(hl)
        or a
        jr nz,pdm_p
        ld hl,pgp_off_t
        call str_copy
        jr pdm_p_done
pdm_p:
        ld b,a
        ld a,'P'
        ld (de),a
        inc de
        ld a,'5'
        sub b
        ld (de),a
        inc de
pdm_p_done:
        ld a,','
        ld (de),a
        inc de
        ld a,' '
        ld (de),a
        inc de
        ld a,(mil_sel)
        ld hl,mil_make
        call add_hl_a
        ld a,(hl)
        call str_num
        ld hl,txt_mil_tomake
        call pdm_bank
        ld b,0
        ld a,2
        call pdm_row
        ld de,tm_buf            ; NEEDS: A SETTLER AND ...
        ld hl,txt_mil_needs
        call pdm_bank
        ld a,(pg_n)
        ld hl,rank_ndesc
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call pdm_bank
        ld b,8
        ld a,1
        call pdm_row
        ld de,tm_buf            ; IN THE HQ: n
        ld hl,txt_mil_have
        call pdm_bank
        ld a,(mil_sel)
        ld hl,rank_n
        call add_hl_a
        ld a,(hl)
        call str_num
        ld b,16
        ld a,1
        call pdm_row
        ld hl,txt_mil_at_hq     ; where they are made
        ld a,(mil_sel)
        or a
        jr z,pdm_where
        ld hl,txt_mil_at_tg
pdm_where:
        call bank_text
        ld e,24
        ld a,1
        call pd_row
        ld hl,txt_keys_mil
        jr pd_keys
pdm_bank:                       ; HL = text in block 5: on the end of DE
        push de
        call bank_text
        pop de
        jp str_copy
pdm_row:                        ; tm_buf (ended at DE) on panel line B, pen A
        ld c,a
        xor a
        ld (de),a
        ld e,b
        ld a,c
        ld hl,tm_buf
        jr pd_row

pd_keys:                        ; HL = the keys line (block 5; orange, at the bottom)
        call bank_text
        ld e,40
        ld a,3
        ; fall through
; E = panel line, A = pen, HL = text (main memory): one row, full width
pd_row:
        push hl
        push de
        call set_pen
        pop de
        ld d,LEFT_X
        call pos_at
        pop hl
        ld b,LW
        jp print_pad

; -----------------------------------------------------------------------------
; Helpers

pg_paper:                       ; pg_bg = blue if pg_i is picked, else black
        ld a,(page)
        ld hl,goods_sel
        cp PG_GOODS
        jr z,pp_have
        ld hl,build_sel
pp_have:
        ld a,(pg_i)
        cp (hl)
        ld a,K_BLACK
        jr nz,pp_set
        ld a,K_BBLUE
pp_set:
        ld (pg_bg),a
        ret
pg_ink:                         ; A = ink, on the row's paper
        push de
        ld c,a
        ld a,(pg_bg)
        ld b,a
        ld a,c
        ld c,b
        call m0_colour
        pop de
        ret

; A = good (0-based) -> its name in tm_buf, at most 9 letters
pg_good_name:
        ld b,9
        jr pgn_any
pg_good_name_full:              ; (all of it; DE left after it)
        ld b,40
pgn_any:
        add a,a
        ld hl,goods_names
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ; fall through
; HL = text in block 5, B = most letters -> tm_buf (0-ended), DE after it
pg_bank_name:
        push bc
        call bank_text
        pop bc
        ld de,tm_buf
pbn_loop:
        ld a,(hl)
        or a
        jr z,pbn_end
        ld (de),a
        inc hl
        inc de
        djnz pbn_loop
pbn_end:
        xor a
        ld (de),a
        ret
; A = good (0-based), DE = where: its name appended
pg_append_name:
        push de
        add a,a
        ld hl,goods_names
        call add_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call bank_text
        pop de
        jp str_copy

; HL = 0-ended text -> B = its length
str_len:
        push hl
        ld b,0
sl_loop:
        ld a,(hl)
        or a
        jr z,sl_done
        inc hl
        inc b
        jr sl_loop
sl_done:
        pop hl
        ret
str_skip:                       ; HL past the next 0
        ld a,(hl)
        inc hl
        or a
        jr nz,str_skip
        ret

; -----------------------------------------------------------------------------
; Mode 0 drawing in the map area (lines 0-143, byte columns 0-79)

; A = ink, C = paper: the colours text is drawn in
m0_colour:
        ld (m0_ink),a
        ld a,c
        ld (m0_paper),a
        ld a,(m0_paper)         ; the 4 bytes a pair of glyph pixels can make
        call m0_l
        ld b,a
        ld a,(m0_paper)
        call m0_r
        or b
        ld (m0_tab),a           ; paper, paper
        ld a,(m0_ink)
        call m0_r
        or b
        ld (m0_tab+1),a         ; paper, ink
        ld a,(m0_ink)
        call m0_l
        ld b,a
        ld a,(m0_paper)
        call m0_r
        or b
        ld (m0_tab+2),a         ; ink, paper
        ld a,(m0_ink)
        call m0_r
        or b
        ld (m0_tab+3),a         ; ink, ink
        ret
m0_l:                           ; A = ink -> its left-pixel bits
        ld hl,mm_pixl
        call add_hl_a
        ld a,(hl)
        ret
m0_r:
        ld hl,mm_pixr
        call add_hl_a
        ld a,(hl)
        ret

; HL = 0-ended text, D = byte column, E = line (2 bytes a letter); D moves on
m0_text:
        ld a,(hl)
        or a
        ret z
        push hl
        call m0_char_at
        pop hl
        inc hl
        jr m0_text
; A = character, at D, E; D moves on 2
m0_char_at:
        push de
        sub 32
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld bc,nfont
        add hl,bc
        push hl
        ld a,e
        ld e,d
        call line_addr          ; DE = the screen
        pop hl
        ld b,8
        ld c,0
mc_line:
        ld a,(hl)
        bit 0,c
        jr nz,mc_lo
        rrca
        rrca
        rrca
        rrca
        jr mc_nib
mc_lo:
        inc hl
mc_nib:
        and #0F
        push bc
        push hl
        ld b,a
        rrca
        rrca
        and 3
        ld hl,m0_tab
        call add_hl_a
        ld a,(hl)
        ld (de),a
        inc de
        ld a,b
        and 3
        ld hl,m0_tab
        call add_hl_a
        ld a,(hl)
        ld (de),a
        dec de
        ex de,hl                ; down a line
        ld bc,#0800
        add hl,bc
        jr nc,mc_same
        ld bc,#C050
        add hl,bc
mc_same:
        ex de,hl
        pop hl
        pop bc
        inc c
        djnz mc_line
        pop de
        inc d
        inc d
        ret
; A = 0-99: two figures at D, E (a space for a leading 0)
m0_num2:
        ld b,'0'-1
mn_tens:
        inc b
        sub 10
        jr nc,mn_tens
        add a,'0'+10
        push af
        ld a,b
        cp '0'
        jr nz,mn_t
        ld a,' '
mn_t:
        call m0_char_at
        pop af
        jp m0_char_at
m0_digit:                       ; A = 0-9
        add a,'0'
        jp m0_char_at

; D = byte column, E = line, B = bytes across, C = lines, A = ink: fill
m0_fill:
        push af
        call m0_l
        ld (mf_b),a
        pop af
        call m0_r
        ld hl,mf_b
        or (hl)
        ld (hl),a
        ld a,b
        ld (mf_w),a
        ld a,c
        ld (mf_h),a
mf_row:
        push de
        ld a,e
        ld e,d
        call line_addr
        ld a,(mf_w)
        ld b,a
        ld a,(mf_b)
mf_byte:
        ld (de),a
        inc de
        djnz mf_byte
        pop de
        inc e
        ld hl,mf_h
        dec (hl)
        jr nz,mf_row
        ret

; A = good (0-based), D = byte column, E = line: its 16x8 panel icon at half
; width (8 x 8 Mode 0 pixels): white, yellow and orange on the row's paper
m0_icon:
        push de
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,stock_icons
        add hl,de
        ld de,ICON_BUF
        ld bc,32
        call bank_fetch
        pop de
        ld a,(pg_bg)            ; pen 0 shows the paper
        ld (icon_ink),a
        ld hl,ICON_BUF
        ld c,8
mi_row:
        push bc
        push hl
        push de
        ld a,e
        ld e,d
        call line_addr
        pop bc                  ; (BC = column, line)
        pop hl
        push bc
        ld b,4
mi_byte:
        ld a,(hl)               ; a Mode 1 byte: 4 pixels -> 2 Mode 0 pixels
        inc hl
        push hl
        push bc
        ld c,a
        and #C0                 ; left pair: pen bit 0 from pixels 0-1,
        ld a,0
        jr z,mi_l0
        inc a
mi_l0:
        ld b,a
        ld a,c
        and #0C                 ; pen bit 1
        jr z,mi_l1
        set 1,b
mi_l1:
        ld a,b
        call mi_ink
        call m0_l
        ld (mi_v),a
        ld a,c                  ; right pair: pixels 2-3
        and #30
        ld a,0
        jr z,mi_r0
        inc a
mi_r0:
        ld b,a
        ld a,c
        and #03
        jr z,mi_r1
        set 1,b
mi_r1:
        ld a,b
        call mi_ink
        call m0_r
        ld hl,mi_v
        or (hl)
        ld (de),a
        inc de
        pop bc
        pop hl
        djnz mi_byte
        pop de                  ; the next line
        inc e
        pop bc
        dec c
        jr nz,mi_row
        ret
mi_ink:                         ; A = pen -> A = ink
        push hl
        ld hl,icon_ink
        call add_hl_a
        ld a,(hl)
        pop hl
        ret

; -----------------------------------------------------------------------------
; Data

pg_names:       db "GOODS",0,"BUILD",0,"JOBS",0,"TOOLS",0,"ARMOUR",0,"MILITARY",0
txt_paused:     db "PAUSED",0
txt_in_store_room: db "IN THE STORE  (ROOM FOR ",0
txt_in_store_room2: db " IN THE STORE, ROOM FOR ",0
txt_on_roads:   db "ON THE ROADS AND FLAGS: ",0
txt_dash:       db " - ",0
txt_cost:       db "COST: ",0
txt_planks_comma: db " PLANKS, ",0
txt_stone:      db " STONE",0
txt_needs:      db "ITS WORKER NEEDS: ",0
icon_ink:       db 0, K_WHITE, K_YELLOW, K_ORANGE
m0_ink:         db 0
m0_paper:       db 0
m0_tab:         ds 4,0
mf_b:           db 0
mf_w:           db 0
mf_h:           db 0
mi_v:           db 0
pg_i:           db 0
pg_col:         db 0
pg_line:        db 0
pg_bg:          db 0
pg_n:           db 0
pg_type:        db 0
pt_w:           db 0
pj_v:           db 0

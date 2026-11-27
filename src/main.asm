; =============================================================================
;  The Colonists - CPC 6128, 25-goods branch (copied 2026-11-20 from ../cpc-colonists-6128 at Stage 3)
;  Amstrad CPC 6128 (uses the extra 64K), pure Z80, assembled with RASM (hex is #, not &).
;
;  Screen: split mode.
;    lines   0-143  Mode 0 map, 20x9 tiles of 8x16 px, 16 inks
;    lines 144-151  blank gap (ink 0 only) - mode/palette switch happens here
;    lines 152-199  Mode 1 panel, 6 rows x 40 columns, inks 0-3 re-coloured
;
;  The firmware is switched off: we own the IM 1 vector at #0038, read the
;  keyboard through the PPI/PSG ourselves, and draw the panel in our own
;  narrow font (tools/narrow_font.py).
;
;  Files: main.asm (start-up, loop, interrupts, input), render.asm (tiles,
;  cursor, sprites), world.asm (flags, roads, buildings, carriers),
;  panel.asm (Mode 1 text).
; =============================================================================

VIEW_W      equ 20          ; visible tiles across
VIEW_H      equ 9           ; visible tiles down
SCREEN      equ #C000
PANEL_ROW   equ 19          ; first character row of the Mode 1 panel
SPLIT_DELAY equ 68          ; loop count from interrupt 4 (line ~138) to line ~147
                            ; (about 7 us a loop; 9 loops = 1 scanline)
MARGIN      equ 2           ; keep the cursor this many tiles from the view edge
REPEAT_FRAMES equ 5         ; frames between moves while a key is held
TICK_MASK   equ 3           ; walkers and work timers tick every 4th frame
                            ; (1 = twice as fast, 7 = half as fast)

; world limits
MAX_FLAGS   equ 128         ; (route tables are 128 flags a row: see row_off)
MAX_SEGS    equ 128         ; road segments (one carrier each)
MAX_BLD     equ 48          ; buildings, sites, and walkers (geologists, settlers, knights)
HI_TABLES   equ #A700       ; route tables, above the program (free once the firmware is off;
                            ; AMSDOS's workspace starts at #A700, so the program
                            ; may load up to here: people.asm lies past #A600)
MAX_ROAD    equ 24          ; steps per road segment
PATH_STRIDE equ 32          ; bytes per segment in seg_px / seg_py
FLAG_CAP    equ 4           ; goods waiting at one flag

; building types
B_HQ         equ 0
B_WOODCUTTER equ 1
B_SAWMILL    equ 2
B_FORESTER   equ 3
B_QUARRY     equ 4
B_FISHER     equ 5
B_FARM       equ 6
B_MILL       equ 7
B_BAKERY     equ 8
B_MINE       equ 9
B_GUARD      equ 10         ; military: claim land when finished
B_TOWER      equ 11
B_GEO        equ 12         ; a geologist (a building record with no building)
B_IRONMINE   equ 13
B_GOLDMINE   equ 14
B_SMELTER    equ 15         ; iron ore + coal -> iron bars
B_GSMELTER   equ 16         ; gold ore + coal -> gold bars
B_TOOLMAKER  equ 17         ; iron bar + plank -> tools
B_WEAPONSMITH equ 18        ; iron bar + coal -> weapons
B_PIGFARM    equ 19         ; grain -> pigs
B_BUTCHER    equ 20         ; pigs -> meat
B_STONEMINE  equ 21         ; stone from any mountain
B_STOREHOUSE equ 22         ; no worker: raises the store limits
B_TRAINING   equ 23         ; turns settlers and equipment into soldiers
GUARD_LAND   equ 6          ; radius each claims
TOWER_LAND   equ 9

; the starting headquarters (2x2, flag below its right half) come with the
; map: hq_x, hq_y, rhq_x, rhq_y (set from MAPnnnn.BIN by map_unpack)

; Gate Array "mode & ROM" bytes (bit 2 = lower ROM off, bit 3 = upper ROM off)
GA_MODE0    equ #8C
GA_MODE1    equ #8D

        org #4000
        run start

; -----------------------------------------------------------------------------
start:
        ; This version needs the 6128's extra 64K: say so and stop if not.
        call check_6128
        jp nz,not_6128
        ; While the firmware is still on, load the tile graphics (the second
        ; file, TILES.BIN) into low memory; once it is off they are copied
        ; into extra RAM block 4 (see banksafe.asm).
        ; RUN"COLONIST" restarts the firmware without the disc ROM, so files
        ; would be read from tape: switch AMSDOS (ROM 7) back on first. Its
        ; workspace goes just below #AC00, above the program. (On a 464
        ; without a disc drive this does nothing and tape is used.)
        ld c,7
        ld de,#0040
        ld hl,#ABFF
        call #BCCE              ; KL INIT BACK
        ; (AMSDOS now starts at #A6FC, so #A600-#A6FB is free: the people
        ; code goes there - PEOPLE.BIN; COLONIST.BIN itself must end below
        ; BASIC's #A67B for RUN" to load it)
        ld hl,people_name
        ld b,people_name_end - people_name
        ld de,people_start
        call load_at

        ; --- title screen: Mode 1, its four inks, loaded straight to the screen
        ld a,1
        call #BC0E              ; SCR SET MODE (clears the screen)
        ld hl,title_inks
        xor a
ti_ink:
        push af
        push hl
        ld b,(hl)
        ld c,b
        call #BC32              ; SCR SET INK
        pop hl
        pop af
        inc hl
        inc a
        cp 4
        jr nz,ti_ink
        ld bc,0
        call #BC38              ; SCR SET BORDER: black
        ld hl,title_name
        ld b,title_name_end - title_name
        ld de,TILE_BUF
        call #BC77              ; CAS IN OPEN
        jp nc,load_failed
        ld hl,SCREEN
        call #BC83              ; CAS IN DIRECT
        jp nc,load_failed
        call #BC7A              ; CAS IN CLOSE
        ; the menu (MENU.BIN) into block 6, then run it: it shows the
        ; title ~5 s, then the menu (firmware still on)
        ld hl,menu_name
        ld b,menu_name_end - menu_name
        call stage_load
        ld a,BANK_PATHS
        ld de,#4000
        ld bc,menu_end-menu_start
        call stage_copy
        call call_menu
ti_go:
        ; block 5's data (BANK5.BIN): load to low memory, copy into the block
        ld hl,bank5_name
        ld b,bank5_name_end - bank5_name
        call stage_load
        ld a,BANK_DATA
        ld de,#4000
        ld bc,bank5_end-bank5_start
        call stage_copy
        ; the rival's code (RIVAL.BIN) into block 7, the same way
        ld hl,rival_name
        ld b,rival_name_end - rival_name
        call stage_load
        ld a,BANK_RIVAL
        ld de,#4000
        ld bc,rival_end-rival_start
        call stage_copy
        ; saving and loading (DISC.BIN) into block 4, after the tiles; then
        ; a copy of the firmware's memory for when the disc is used again
        ld hl,disc_name
        ld b,disc_name_end - disc_name
        call stage_load
        ld a,BANK_TILES
        ld de,disc_start
        ld bc,disc_end-disc_start
        call stage_copy
        ld hl,sv_stash
        call call_disc
        ; the tiles (copied into block 4 once the firmware is off), then
        ; the map picked on the menu (MAPnnnn.BIN) just after them
        ld hl,tiles_name
        ld b,tiles_name_end - tiles_name
        call stage_load
        ld hl,map_name
        ld b,map_name_end - map_name
        ld de,MAP_STAGE
        call load_at

        di
        ld sp,#C000

        ld bc,#7F00 + GA_MODE0  ; mode 0, both ROMs off
        out (c),c

        ; screen start #C000, no hardware scroll offset; standard vsync row
        ld bc,#BC0C
        out (c),c
        ld bc,#BD30
        out (c),c
        ld bc,#BC0D
        out (c),c
        ld bc,#BD00
        out (c),c
        ld bc,#BC07
        out (c),c
        ld bc,#BD00 + 30
        out (c),c

        ; take over the interrupt vector
        ld a,#C3                ; JP int_handler
        ld (#0038),a
        ld hl,int_handler
        ld (#0039),hl
        im 1
        call sound_init

        ; clear the screen
        ld hl,SCREEN
        ld de,SCREEN+1
        ld bc,#3FFF
        ld (hl),0
        ldir

        ; the tiles into extra RAM block 4 (before the map overwrites them)
        ld a,BANK_TILES
        ld hl,TILE_STAGE
        ld de,tile_gfx
        ld bc,NUM_TILES*64
        call bank_copy

        ; the map: terrain, deposits, the HQs, where the view starts (its
        ; unpacking rides in block 7: main.asm, after minimap.asm)
        ld hl,map_unpack
        call call_rival

        ; clear the sprite manager's tables
        ld hl,sp_vis
        ld de,sp_vis+1
        ld bc,spr_tab_end-sp_vis-1
        ld (hl),0
        ldir

        ; clear the object layer and other uninitialised tables
        ld hl,obj_map
        ld de,obj_map+1
        ld bc,bss_end-obj_map-1
        ld (hl),0
        ldir
        ld hl,HI_TABLES         ; route tables, buildings and workers
        ld de,HI_TABLES+1
        ld bc,HI_BLD_END-HI_TABLES-1
        ld (hl),0
        ldir
        ld hl,LO_FLAGS          ; flags
        ld de,LO_FLAGS+1
        ld bc,LO_FLAGS_END-LO_FLAGS-1
        ld (hl),0
        ldir
        ld hl,LO_MISC           ; carriers' goods, saplings, signs
        ld de,LO_MISC+1
        ld bc,LO_MISC_END-LO_MISC-1
        ld (hl),0
        ldir

        ; nothing pressed yet
        ld hl,keymap
        ld b,10
init_keys:
        ld (hl),#FF
        inc hl
        djnz init_keys

        call set_full_palette

        ; the HQ's land (before anything is placed: only your land is free)
        ld bc,(hq_y)
        inc b
        inc c
        ld d,HQ_LAND
        ld e,OWN_YOU
        call claim_land

        ; headquarters and its flag (flag 0 is always the HQ flag)
        ld bc,(hq_y)
        inc b
        inc c
        inc c
        call add_flag
        ld (ab_flag),a
        call obj_ptr
        ld (hl),T_FLAG
        xor a                       ; building record 0
        ld (pb_idx),a
        ld bc,(hq_y)
        ld d,T_HQ
        ld e,B_HQ
        call place_building
        call compute_routes

        ; the rival: its land, its headquarters and their flag (step 1: it
        ; does nothing yet; its buildings are not in your building list)
        ld bc,(rhq_y)
        inc b
        inc c
        ld d,HQ_LAND
        ld e,OWN_RIVAL
        call claim_land
        ld bc,(rhq_y)
        call obj_ptr
        ld (hl),T_HQ
        inc hl
        ld (hl),T_HQ+1
        ld de,MAP_W-1
        add hl,de
        ld (hl),T_HQ+2
        inc hl
        ld (hl),T_HQ+3
        ld de,MAP_W
        add hl,de
        ld (hl),T_FLAG          ; its flag, below the right half

        xor a                       ; the rival has no guard huts yet
        ld (RVM_N),a
        ld a,(menu_level)       ; EASY: a better start for you, a poorer one
        or a                    ; for the rival (a saved game replaces it)
        call z,level_easy
        ld a,(load_slot)        ; a saved game picked on the menu: load it
        or a                    ; (block 4: disc.asm)
        ld hl,sv_load
        call nz,call_disc
        di
        ; draw the opening screen
        call draw_view
        call draw_cursor
        call draw_panel_static
        ld a,1
        ld (info_dirty),a
        ld (stock_dirty),a
        ld (help_dirty),a
        call update_panel

        ; start interrupts in step with the frame
        ld b,#F5
wait_vs:
        in a,(c)
        rra
        jr nc,wait_vs
        ei

; -----------------------------------------------------------------------------
main_loop:
        call wait_frame
        ld a,1                      ; map redraws are queued until the
        ld (defer_cells),a          ; sprite update (see sprites.asm)
        call handle_input
        ld a,(mm_on)                ; a page open: the game is paused
        cp MM_PAGE
        jr z,main_loop
        call world_tick
        ld a,(mm_on)                ; the minimap: its next rows instead
        or a
        jr nz,ml_minimap
        call sprite_update          ; only changed sprites are redrawn
        jr ml_panel
ml_minimap:
        ld hl,mm_tick               ; (block 7: minimap.asm)
        call call_rival
ml_panel:
        call update_panel
        jr main_loop

wait_frame:
        ld hl,frame_flag
wf_loop:
        ld a,(hl)
        or a
        jr z,wf_loop
        ld (hl),0
        ret

world_tick:                         ; everyone moves every TICK_MASK+1 frames
        call water_tick             ; every frame: a few water cells redrawn
        ld hl,frame_count
        inc (hl)
        ld a,(hl)
        and 15
        jr nz,wt_not_16
        call sapling_tick           ; every 16 frames: saplings grow,
        ld a,(frame_count)          ; (every 32: old geologist signs come down)
        and 16
        call z,sign_tick
        ld hl,rival_tick            ; the rival (its code is in block 7)
        call att_call
        call anim_buildings         ; mill sails turn, bakery smoke puffs,
        call settler_tick           ; settlers and knights go out,
        ld a,(frame_count)          ; (every 32: training grounds)
        and 16
        call nz,train_tick
        call hq_dispatch            ; the HQ sends out building materials
wt_not_16:
        ld a,(frame_count)          ; every 64: birds, if there are trees about
        and 63
        cp 40
        call z,bird_tick
        ld a,(frame_count)          ; every 8: a network whose consumers
        and 7                       ; filled up or emptied gets new routes
        cp 4
        call z,net_watch
        ld a,(frame_count)
        and TICK_MASK
        ret nz
        ld a,1                      ; walkers move: work out sprites again
        ld (spr_recalc),a
        call carrier_tick
        jp worker_tick

; -----------------------------------------------------------------------------
; HL = a file name, B = its length: the file into TILE_STAGE (or stop)
stage_load:
        ld de,TILE_STAGE
load_at:                        ; (or into DE)
        push de
        ld de,TILE_BUF          ; (the firmware's 2K work buffer)
        call #BC77              ; CAS IN OPEN
        pop hl
        jp nc,load_failed
        call #BC83              ; CAS IN DIRECT
        jp nc,load_failed
        jp #BC7A                ; CAS IN CLOSE
; A = RAM config, DE = where, BC = length: TILE_STAGE into that block
stage_copy:
        di
        ld hl,TILE_STAGE
        call bank_copy
        ei
        ret

load_failed:                    ; TILES.BIN missing (firmware still on): red border, stop
        ld bc,#0606
        call #BC38              ; SCR SET BORDER
        jr $

; not a 6128: a message from the firmware, then stop
not_6128:
        ld a,1
        call #BC0E              ; SCR SET MODE 1
        ld hl,txt_not_6128
n6_loop:
        ld a,(hl)
        or a
        jr z,n6_stop
        push hl
        call #BB5A              ; TXT OUTPUT
        pop hl
        inc hl
        jr n6_loop
n6_stop:
        jr n6_stop
txt_not_6128:   db "THE COLONISTS NEEDS A CPC 6128",0

tiles_name:     db "TILES.BIN"
tiles_name_end:
bank5_name:     db "BANK5.BIN"
bank5_name_end:
people_name:    db "PEOPLE.BIN"
people_name_end:
menu_name:      db "MENU.BIN"
menu_name_end:
disc_name:      db "DISC.BIN"
disc_name_end:
rival_name:     db "RIVAL.BIN"
rival_name_end:
title_name:     db "TITLE.SCR"
title_name_end:
title_inks:     db 0, 24, 15, 6     ; black, yellow, orange, red (firmware colours)
; -----------------------------------------------------------------------------
; Input
handle_input:
        call snd_key                ; S: all sound / effects only / off
        call c,snd_cycle
        ld a,(mm_on)                ; a page or the minimap has the keys
        cp MM_PAGE
        jp z,page_input
        or a
        jp nz,mm_input
        call mm_key                 ; M: open it (not while laying a road)
        jr nc,hi_no_mm
        ld a,(road_mode)
        or a
        jp z,mm_open
hi_no_mm:
        ld a,(att_mode)             ; choosing an attack: its own keys
        or a
        jr z,hi_no_att
        call read_actions
        ld (actions),a
        call get_dir
        ld hl,att_input
        jp att_call
hi_no_att:
        call read_scroll            ; < >: the soldiers a hut / tower
        or a                        ; under the cursor keeps (people.asm)
        call nz,keep_key
        call a_key                  ; A: attack the rival building here
        ld hl,att_start
        jp nz,att_call
        call read_digit             ; 1-9 for the build menu
        ld (digit),a
        call read_actions
        ld (actions),a
        ld hl,digit
        or (hl)
        jp z,hi_move
        call erase_cursor
        ld a,(actions)
        bit 6,a                     ; TAB: the pages (from GOODS)
        jr z,hi_no_tab
        ld a,PG_GOODS
        call page_open
        jp hi_done
hi_no_tab:
        ld a,(digit)                ; CHEAT (testing): 2 on one of your
        cp 2                        ; building sites finishes it at once
        jr nz,hi_no_cheat2
        call cheat_finish
        jp hi_done
hi_no_cheat2:
        ld a,(digit)                ; CHEAT (testing): 3 wins, 4 loses
        sub 2                       ; (the end screen follows in ~3 s)
        cp 1
        jr c,hi_no_cheat3
        cp 3
        jr nc,hi_no_cheat3
        ld (att_won),a
        jp hi_done
hi_no_cheat3:
        ld a,(place_type)           ; placing a building?
        or a
        jr z,hi_not_placing
        ld a,(actions)
        bit 4,a                     ; fire: build it here
        jr z,hi_place_off
        ld a,(place_type)
        ld b,a
        call act_build
        ld a,(curx)                 ; (built if its site is there now;
        ld b,a                      ; if not, keep placing)
        ld a,(cury)
        ld c,a
        call obj_ptr
        ld a,(hl)
        or a
        jp z,hi_done
hi_place_off:                       ; any other key stops placing first
        call erase_cursor
        xor a
        ld (place_type),a
        ld a,(actions)
        and #18                     ; (fire or ESC: that is all they do)
        jp nz,hi_done
hi_not_placing:
        ld hl,dm_ask            ; D asked "ARE YOU SURE?": fire pulls it
        ld a,(hl)               ; down, any other key leaves it
        or a
        jr z,hi_no_ask
        ld a,(actions)
        bit 4,a
        jr z,hi_ask_no
        ld (hl),0
        call act_demolish
        jp hi_done
hi_ask_no:
        call dm_unask
        jp hi_done
hi_no_ask:
        ld a,(actions)
        bit 3,a
        call nz,act_cancel
        ld a,(actions)
        bit 4,a                     ; fire on a building: its page
        call nz,fire_bld            ; (people.asm; clears actions if so)
        ld a,(actions)
        and #14                     ; R or fire
        call nz,act_road
        ld a,(actions)
        bit 0,a
        call nz,open_build
        ld a,(actions)
        bit 1,a
        call nz,act_flag
        ld a,(actions)
        bit 5,a
        call nz,dm_sure
        ld a,(actions)
        bit 7,a
        call nz,act_geologist
hi_done:
        call erase_cursor           ; (queues a redraw of the cursor cell)
        ld a,1
        ld (info_dirty),a
        ld (spr_recalc),a

hi_move:
        call get_dir                ; D = dx, E = dy
        ld a,d
        or e
        jr nz,hm_has_dir
        xor a
        ld (repeat_cnt),a           ; released: next press moves at once
        ret
hm_has_dir:
        ld hl,dm_ask            ; moving the cursor: no demolishing after all
        ld a,(hl)
        or a
        call nz,dm_unask
        ld a,(repeat_cnt)
        or a
        jr z,hm_go
        dec a
        ld (repeat_cnt),a
        ret
hm_go:
        ld a,REPEAT_FRAMES
        ld (repeat_cnt),a
hm_map:
        ld a,(road_mode)
        or a
        jr z,hm_plain
        ld a,d                      ; roads go in straight steps only
        or a
        jr z,hm_road
        ld e,0
hm_road:
        ld a,d
        ld (move_dx),a
        ld a,e
        ld (move_dy),a
        call erase_cursor
        call road_step              ; carry = blocked
        call nc,apply_move
        jr finish_move
hm_plain:
        ld a,d
        ld (move_dx),a
        ld a,e
        ld (move_dy),a
        call erase_cursor
        call apply_move
finish_move:
        call follow_camera
        ld a,(need_redraw)
        or a
        jr z,fm_no_scroll
        call draw_view              ; the whole view: every sprite is lost
        ld a,1
        ld (all_lost),a
        xor a
        ld (need_redraw),a
fm_no_scroll:
        call erase_cursor           ; queue the new cursor cell
        ld a,1
        ld (info_dirty),a
        ld (spr_recalc),a
        ret

apply_move:
        ld a,(move_dx)              ; curx += dx, if still on the map
        ld b,a
        ld a,(curx)
        add a,b
        cp MAP_W
        jr nc,am_skip_x
        ld (curx),a
am_skip_x:
        ld a,(move_dy)
        ld b,a
        ld a,(cury)
        add a,b
        cp MAP_H
        ret nc
        ld (cury),a
        ret

; Return D = dx, E = dy (-1/0/+1) from cursor keys, QAOP or joystick.
get_dir:
        ld de,0
        ld ix,dir_keys
gd_loop:
        ld a,(ix+0)
        cp #FF
        ret z
        ld hl,keymap
        add a,l
        ld l,a
        ld a,(hl)
        and (ix+1)
        jr nz,gd_next           ; bit set = not pressed
        ld a,(ix+2)
        or a
        jr z,gd_y
        ld d,a
gd_y:
        ld a,(ix+3)
        or a
        jr z,gd_next
        ld e,a
gd_next:
        ld bc,4
        add ix,bc
        jr gd_loop

;               line, bit,  dx, dy
dir_keys:
        db 0, #01,  0, -1       ; cursor up
        db 0, #04,  0,  1       ; cursor down
        db 1, #01, -1,  0       ; cursor left
        db 0, #02,  1,  0       ; cursor right
        db 8, #08,  0, -1       ; Q
        db 8, #20,  0,  1       ; A
        db 4, #04, -1,  0       ; O
        db 3, #08,  1,  0       ; P
        db 9, #01,  0, -1       ; joystick up
        db 9, #02,  0,  1       ; joystick down
        db 9, #04, -1,  0       ; joystick left
        db 9, #08,  1,  0       ; joystick right
        db #FF

; Return A = action bits newly pressed this frame:
;   1 = B build menu, 2 = F flag, 4 = R road, 8 = ESC, 16 = fire, 32 = D demolish,
;   64 = TAB, 128 = G geologist
read_actions:
        ld c,0
        ld ix,act_keys
ra_loop:
        ld a,(ix+0)
        cp #FF
        jr z,ra_done
        ld hl,keymap
        add a,l
        ld l,a
        ld a,(hl)
        and (ix+1)
        jr nz,ra_next
        ld a,c
        or (ix+2)
        ld c,a
ra_next:
        ld de,3
        add ix,de
        jr ra_loop
ra_done:
        ld a,(prev_actions)
        cpl
        and c
        ld b,a
        ld a,c
        ld (prev_actions),a
        ld a,b
        ret

;               line, bit, action
act_keys:
        db 6, #40, 1            ; B
        db 7, #20, 32           ; D
        db 6, #20, 2            ; F
        db 6, #04, 4            ; R
        db 8, #04, 8            ; ESC
        db 8, #10, 64           ; TAB
        db 6, #10, 128          ; G
        db 5, #80, 16           ; space
        db 9, #10, 16           ; joystick fire 1
        db 9, #20, 16           ; joystick fire 2
        db #FF

; -> NZ if A was just pressed
a_key:
        ld a,(keymap+8)             ; A (line 8 bit 5)
        cpl
        and #20
        ld hl,a_prev
        ld c,(hl)
        ld (hl),a
        ld b,a
        ld a,c
        cpl
        and b
        ret

; -> A = -1 if , was just pressed, +1 for . (else 0)
read_scroll:
        ld c,0
        ld a,(keymap+4)             ; , (line 4 bit 7)
        and #80
        jr nz,rs_dot
        dec c
rs_dot:
        ld a,(keymap+3)             ; . (line 3 bit 7)
        and #80
        jr nz,rs_have
        inc c
rs_have:
        ld a,(prev_scroll)          ; only when it changes
        cp c
        ld a,c
        ld (prev_scroll),a
        ret nz
        xor a
        ret
prev_scroll:    db 0

; A new game on EASY: more goods, tools, weapons, settlers and footmen for
; you (le_tab: good, how many more); fewer for the rival (garrison.asm)
level_easy:
        ld de,le_tab
le_loop:
        ld a,(de)
        or a
        jr z,le_tools
        inc de
        ld hl,stock
        call add_hl_a
        ld a,(de)
        add a,(hl)
        ld (hl),a
        inc de
        jr le_loop
le_tools:
        ld hl,stock+G_SHOVEL    ; one more of each of the nine tools
        ld b,9
le_tool:
        inc (hl)
        inc hl
        djnz le_tool
        ld hl,settlers          ; 12 -> 16 settlers; then knights and
        ld a,(hl)               ; rank_n (in that order: asserted below)
        add a,4
        ld (hl),a
        inc hl                  ; knights: 3 -> 5 footmen
        inc (hl)
        inc (hl)
        inc hl
        inc hl                  ; rank_n+1: the footmen
        inc (hl)
        inc (hl)
        ld hl,k7_easy
        jp att_call
le_tab:         db G_PLANK, 8, G_STONE, 4, G_FISH, 4, G_BREAD, 4, G_SWORD, 3, G_SHIELD, 3, 0

; D on the map: ask first (fire then demolishes: handle_input)
dm_sure:
        ld a,(road_mode)
        or a
        ret nz
        inc a
        ld (dm_ask),a
        ld hl,msg_sure
        jp set_message
; HL = dm_ask: not asking any more; the key help comes back
dm_unask:
        ld (hl),0
        ld a,1
        ld (help_dirty),a
        ret
dm_ask:         db 0

; A = digit 1-9 newly pressed this frame, else 0
read_digit:
        ld ix,digit_keys
        ld c,1
rd_loop:
        ld a,(ix+0)
        ld hl,keymap
        add a,l
        ld l,a
        ld a,(hl)
        and (ix+1)
        jr z,rd_found
        inc ix
        inc ix
        inc c
        ld a,c
        cp 10
        jr nz,rd_loop
        xor a                   ; nothing held
        ld (prev_digit),a
        ret
rd_found:
        ld a,(prev_digit)       ; held since last frame: not new
        cp c
        ld a,c
        ld (prev_digit),a
        jr nz,rd_new
        xor a
        ret
rd_new:
        ld a,c
        ret

;               line, bit for keys 1 to 9
digit_keys:
        db 8,#01, 8,#02, 7,#02, 7,#01, 6,#02, 6,#01, 5,#02, 5,#01, 4,#02

; B: the BUILD page (pages.asm: the game pauses while it is open)
open_build:
        ld a,PG_BUILD
        jp page_open

; -----------------------------------------------------------------------------
; Camera: keep the cursor MARGIN tiles inside the view; flag a redraw on change.
follow_camera:
        ; --- x
        ld a,(camx)
        ld b,a
        ld a,(curx)
        sub b                   ; cursor column within the view
        cp MARGIN
        jr nc,fc_x_not_left
        ld a,(curx)
        sub MARGIN
        jr nc,fc_x_set
        xor a
        jr fc_x_set
fc_x_not_left:
        cp VIEW_W - MARGIN
        jr c,fc_y
        ld a,(curx)
        sub VIEW_W - MARGIN - 1
        cp MAP_W - VIEW_W + 1
        jr c,fc_x_set
        ld a,MAP_W - VIEW_W
fc_x_set:
        ld (camx),a
        cp b
        jr z,fc_y
        ld a,1
        ld (need_redraw),a
fc_y:
        ld a,(camy)
        ld b,a
        ld a,(cury)
        sub b
        cp MARGIN
        jr nc,fc_y_not_top
        ld a,(cury)
        sub MARGIN
        jr nc,fc_y_set
        xor a
        jr fc_y_set
fc_y_not_top:
        cp VIEW_H - MARGIN
        ret c
        ld a,(cury)
        sub VIEW_H - MARGIN - 1
        cp MAP_H - VIEW_H + 1
        jr c,fc_y_set
        ld a,MAP_H - VIEW_H
fc_y_set:
        ld (camy),a
        cp b
        ret z
        ld a,1
        ld (need_redraw),a
        ret

; HL += A (A unsigned). Changes A, HL only.
add_hl_a:
        add a,l
        ld l,a
        ret nc
        inc h
        ret
; the same for building C or cur_bld: HL = table -> HL = its entry
; (tab_*_val: A = what is there too)
tab_c_val:
        ld a,c
        jp add_hl_a_val
tab_cb_val:
        ld a,(cur_bld)
        jp add_hl_a_val
tab_cb:
        ld a,(cur_bld)
        jr add_hl_a
tab_c:
        ld a,c
        jr add_hl_a

        include 'render.asm'
        include 'world.asm'
        include 'panel.asm'
        include 'pages.asm'
        include 'sprites.asm'

; -----------------------------------------------------------------------------
; Variables
curx:        db 0            ; the cursor by the HQ, the view round it
cury:        db 0            ; (set by map_unpack)
camx:        db 0
camy:        db 0
move_dx:     db 0
move_dy:     db 0
repeat_cnt:  db 0
need_redraw: db 0
frame_count: db 0
mm_on:       db 0               ; 1 the minimap, MM_PAGE a page (above #8000:
mm_row:      db 0               ; block 7 sees them)
att_mode:    db 0               ; choosing how many to send (combat.asm)
att_won:     db 0               ; you took the rival's HQ
att_tg:      db 0               ; the target of the soldiers being sent
att_kind:    db 2               ; the kind of walker att_spawn / def_spawn make
menu_level:  db 1               ; the menu's choices: 0 easy, 1 normal, 2 hard
menu_keys:   db 0               ; 0 keyboard, 1 joystick
load_slot:   db 0               ; a saved game to load (1-4), 0 none
menu_map:    db 0               ; the map picked on the menu, 0 = MAP0001
hq_y:        db 0               ; your HQ's top-left (ld bc,(hq_y): B = x, C = y)
hq_x:        db 0
rhq_y:       db 0               ; the rival's
rhq_x:       db 0
; the map's file (the menu sets its number: kept above #8000, where the
; menu, running in block 6 at #4000, can see it)
map_name:    db "MAP0001.BIN"
map_name_end:
a_prev:      db 0
cb_nb:       db 0               ; num_blds and knights, for block 7
cb_kn:       db 0
cb_nf:       db 0               ; (num_flags, for block 7)
actions:     db 0
prev_actions: db 0
info_dirty:  db 0
stock_dirty: db 0
help_dirty:  db 0
digit:       db 0
prev_digit:  db 0
; HQ store per goods type: -, logs, planks, stone, fish, grain, flour,
; bread, coal (starts with enough planks and stone to get going)
stock:       db 0, 0, 12, 6, 0, 0, 0, 0, 0, 0, 0     ; -, logs, planks, stone, fish ... gold ore
             db 0, 0, 0, 0, 0, 0                  ; iron bars, gold bars, sword, shield, meat, pig
             db 2, 4, 3, 2, 6, 2, 2, 1, 3         ; the nine tools
             db 0, 0                              ; staffs, helms

        align 16
pentab:      ds 16,0            ; aligned so pentab+nibble never carries

; -----------------------------------------------------------------------------
; Data
        include 'data/gen.asm'  ; MAP_W, tile numbers, palettes, tile names

        include 'banksafe.asm'   ; (it has to sit above #8000, and below #A600:
                                 ;  #A600 up is swapped out while the disc is used)
prog_end:

; -----------------------------------------------------------------------------
; Low memory. With the firmware off and the lower ROM paged out, everything
; from #0040 to #3FFF is ours. These tables live there (not saved in the
; file; set up at start-up). Code and graphics stay at #4000 upwards, and
; the route tables go from HI_TABLES (world.asm). #0100-#01F1 holds the
; panel's text, picture, icon and pointer buffers (panel.asm). Road path
; points live in extra RAM block 6 (banksafe.asm: path_pt, path_store).
map_data    equ #1000                           ; terrain, MAP_W*MAP_H
obj_map     equ map_data + #1000                ; objects; renderer relies on +#1000
bss_end     equ obj_map + MAP_W*MAP_H

; sprite manager tables (sprites.asm), between the panel buffers and the map
MAX_SPR     equ MAX_SEGS + MAX_BLD              ; carriers, then workers
sp_vis      equ #0200                           ; where it should be now ...
sp_x        equ sp_vis + MAX_SPR
sp_y        equ sp_x + MAX_SPR
sp_img_l    equ sp_y + MAX_SPR
sp_img_h    equ sp_img_l + MAX_SPR
sp_adr_l    equ sp_img_h + MAX_SPR
sp_adr_h    equ sp_adr_l + MAX_SPR
sp_drawn    equ sp_adr_h + MAX_SPR              ; ... and what is on screen
sp_ox       equ sp_drawn + MAX_SPR
sp_oy       equ sp_ox + MAX_SPR
sp_oimg_l   equ sp_oy + MAX_SPR
sp_oimg_h   equ sp_oimg_l + MAX_SPR
sp_oadr_l   equ sp_oimg_h + MAX_SPR
sp_oadr_h   equ sp_oadr_l + MAX_SPR
sp_dirty    equ sp_oadr_h + MAX_SPR
dgrid       equ sp_dirty + MAX_SPR              ; VIEW_W x VIEW_H
spr_tab_end equ dgrid + VIEW_W*VIEW_H
car_bg      equ bss_end                         ; saved background per carrier,
wk_bg       equ car_bg + MAX_SEGS*SPRITE_H*2    ; then per worker
bg_end      equ wk_bg + MAX_BLD*SPRITE_H*2
; the rival's finished guard huts and towers (rival.asm adds them; sl_cell
; shares land with them): low memory, so both banks see it
RVM_MAX     equ 16
RVM_N       equ #0FA0
RVM_X       equ RVM_N + 1
RVM_Y       equ RVM_X + RVM_MAX
RVM_T       equ RVM_Y + RVM_MAX
RVM_END     equ RVM_T + RVM_MAX
SPR_BUF     equ #3FC0                           ; the sprite being drawn (from block 5)
LO_FLAGS    equ spr_tab_end                     ; flag tables (world.asm)
LO_MISC     equ bg_end                          ; more world tables
HI_BLD      equ hi_end                          ; buildings and workers, after the route tables

        assert MAP_W*MAP_H == #1000, "map size must stay 4K for the +#1000 layout"
        assert PTR_BUF+2 <= sp_vis, "panel buffers run into the sprite tables"
        assert spr_tab_end <= map_data, "sprite tables run into the map"
        assert car_bg + MAX_SEGS*SPRITE_H*2 == wk_bg, "sprite backgrounds must be one table"
        assert bg_end <= #4000, "sprite backgrounds run into the code"
        assert map_name >= #8000, "the menu must see map_name (above #8000)"
        assert knights == settlers+1 && rank_n == knights+1, "level_easy steps from settlers to knights to rank_n"
        assert txt_pos >= #8000 && txt_h >= #8000 && nfont >= #8000 && fill_rect >= #8000 && txt_paused >= #8000, "k7_badge (block 7) must see them"
        assert prog_end <= #A67B, "COLONIST.BIN must end below BASIC's HIMEM (#A67B) for RUN\" to load it"
        assert HI_BLD_END <= #BF00, "high tables run into the stack (256 bytes from #BF00)"
        assert call_disc < #A600 && sound_update < #A600 && sound_init < #A600 && mus_c + 8 <= #A600 && menu_map < #A600, "what runs while the disc is used must stay below #A600"
        assert LO_FLAGS_END <= RVM_N, "flag tables run into the rival's military list"
        assert RVM_END <= map_data, "the rival's military list runs into the map"
        assert LO_MISC_END <= tm_buf, "low tables run into tm_buf"
        assert tm_buf + 96 <= SPR_BUF, "tm_buf runs into the sprite buffer"
        assert rq_y + RQ_MAX <= TXT_BUF, "the redraw queue runs into the panel buffers"
        assert SPR_BUF + SPRITE_H*4 <= #4000, "sprite buffer runs into the code"
        assert bld_open == bld_input + 2*MAX_BLD && bld_open2 == bld_input2 + 2*MAX_BLD
        assert flag_route == flag_dist + MAX_FLAGS, "flag_route must follow flag_dist"

        save 'COLONIST.BIN',start,prog_end-start,DSK,'build/game.dsk'

; -----------------------------------------------------------------------------
; Second file: the tile graphics. Loaded at start-up to TILE_STAGE (low
; memory, free while the firmware runs), then copied into extra RAM block 4,
; where they are read through the #4000 window (tile_gfx).
tile_gfx    equ #4000                           ; in block 4 (BANK_TILES)
TILE_STAGE  equ #0200                           ; (sprite tables, map: set up later)
TILE_BUF    equ #3800                           ; firmware's 2K load buffer
        assert NUM_TILES*64 <= #4000, "tiles don't fit in one 16K block"
        org #0000                               ; (assembly space only: nothing else is assembled down here)
tiles_image: incbin 'data/tiles.bin'
tiles_end:
        assert tiles_end - tiles_image == NUM_TILES*64, "tiles.bin size"
; the map picked on the menu is loaded just after the tiles and unpacked from
; there (map_unpack); it lies clear of map_data, which it fills
MAP_STAGE   equ TILE_STAGE + NUM_TILES*64
MAP_STAGE_END equ TILE_BUF
        assert MAP_STAGE >= map_data + MAP_W*MAP_H, "map unpacking would overwrite its own source"
        save 'TILES.BIN',tiles_image,tiles_end-tiles_image,DSK,'build/game.dsk'

; Fourth file: extra RAM block 5. Assembled for #4000 (where the block
; appears), stored at #A600 in RASM's memory to be saved; loaded at start-up.
        org #4000,#A800                         ; (assembled for #4000, kept at #A800 here)
bank5_start:
        include 'data/gen_bank5.asm'   ; stock_icons, bld_pics
sprites:        incbin 'data/sprites.bin'       ; (copied to SPR_BUF to be drawn)
; messages and building descriptions (shown through bank_text)
; names, statuses and help lines (print_bstr / print_bpad / bank_text)
txt_help:       db "B:BUILD  F:FLAG  R:ROAD  D:DEMOLISH  G:GEOLOGIST  A:ATTACK  M:MAP  S:SOUND|TAB:PAGES   FIRE ON A BUILDING: ITS PAGE   < > ON A HUT/TOWER: SOLDIERS",0
txt_help_road:  db "MOVE: LAY THE ROAD|R OR FIRE: END   ESC: CANCEL",0
gn_log:         db "LOGS",0
gn_plank:       db "PLANKS",0
gn_stone:       db "STONE",0
gn_fish:        db "FISH",0
gn_grain:       db "GRAIN",0
gn_flour:       db "FLOUR",0
gn_bread:       db "BREAD",0
gn_coal:        db "COAL",0
gn_iron:        db "IRON ORE",0
gn_gold:        db "GOLD ORE",0
gn_ironbar:     db "IRON BARS",0
gn_goldbar:     db "GOLD BARS",0
gn_meat:        db "MEAT",0
st_idle:        db "(IDLE)",0
st_no_fields:   db "(NO ROOM FOR FIELDS)",0
st_crops_growing: db "(WAITING FOR CROPS)",0
st_resting:     db "(RESTING)",0
st_enough:      db "(ENOUGH STORED)",0
st_store_full:  db "(STORE FULL)",0
st_storing:     db "(STORING GOODS)",0
st_no_worker:   db "(NO WORKER YET)",0
st_worker_coming: db "(WORKER ON HIS WAY)",0
bn_store:       db "STOREHOUSE",0
bd_store:       db "STOREHOUSE: ROOM FOR 20 MORE OF EVERY GOOD",0
msg_done_store: db "STOREHOUSE FINISHED - ROOM FOR 20 MORE OF EVERYTHING",0
st_train:       db "(TRAINING SOLDIERS)",0
; JOBS page labels
txt_no_road:    db " - NOT CONNECTED TO THE ROADS",0
tj_people:      db "PEOPLE",0
tj_settlers:    db "SETTLERS",0
tj_carriers:    db "CARRIERS",0
tj_workers:     db "WORKERS",0
tj_geologists:  db "GEOLOGISTS",0
tj_soldiers:    db "SOLDIERS",0
tj_knights:     db "IN THE HQ",0
tj_guarding:    db "IN BUILDINGS",0
tj_buildings:   db "BUILDINGS",0
tj_working:     db "WORKING",0
tj_sites:       db "SITES",0
tj_guards:      db "GUARD HUTS",0
tj_towers:      db "TOWERS",0
tj_stores:      db "STOREHOUSES",0
tj_training:    db "TRAINING",0
bn_train:       db "TRAINING GROUND",0
bd_train:       db "TRAINING GROUND: TRAINS SOLDIERS (MILITARY PAGE)",0
msg_done_train: db "TRAINING GROUND FINISHED - SOLDIERS CAN BE TRAINED",0
st_full:        db "(FLAG FULL)",0
st_felling:     db "(FELLING TREES)",0
st_sawing:      db "(SAWING)",0
st_planting:    db "(PLANTING)",0
st_quarrying:   db "(QUARRYING)",0
st_fishing:     db "(FISHING)",0
st_farming:     db "(FARMING)",0
st_milling:     db "(MILLING)",0
st_baking:      db "(BAKING)",0
st_mining:      db "(MINING)",0
st_no_logs:     db "(NO LOGS)",0
st_no_grain:    db "(NO GRAIN)",0
st_no_flour:    db "(NO FLOUR)",0
st_no_food:     db "(NO FOOD)",0
st_smelting:    db "(SMELTING)",0
st_smithing:    db "(AT THE ANVIL)",0
st_breeding:    db "(BREEDING PIGS)",0
st_butchering:  db "(BUTCHERING)",0
st_need_ore:    db "(NEEDS IRON ORE + COAL)",0
st_need_gold:   db "(NEEDS GOLD ORE + COAL)",0
st_need_iron:   db "(NEEDS IRON + PLANKS)",0
st_need_iron2:  db "(NEEDS IRON + COAL)",0
st_no_knight:   db "(WAITING FOR A KNIGHT)",0
st_knight_coming: db "(A KNIGHT IS ON HIS WAY)",0
st_guarded:     db "(GUARDED BY A KNIGHT)",0
st_nothing:     db "(NOTHING FOUND HERE)",0
st_used_up:     db "(EXHAUSTED)",0
bn_wood:        db "WOODCUTTER",0
bn_saw:         db "SAWMILL",0
bn_forester:    db "FORESTER",0
bn_quarry:      db "QUARRY",0
bn_fisher:      db "FISHER",0
bn_farm:        db "FARM",0
bn_mill:        db "MILL",0
bn_bakery:      db "BAKERY",0
bn_mine:        db "COAL MINE",0
bn_iron:        db "IRON MINE",0
bn_gold:        db "GOLD MINE",0
bn_smelter:     db "SMELTER",0
bn_gsmelter:    db "GOLD SMELT",0
bn_toolmaker:   db "TOOLMAKER",0
bn_weaponsmith: db "WEAPONSMTH",0
bn_pigfarm:     db "PIG FARM",0
bn_guard:       db "GUARD HUT",0
bn_tower:       db "TOWER",0
msg_done_smelter: db "SMELTER FINISHED - SEND IT ORE AND COAL",0
msg_done_tools: db "TOOLMAKER FINISHED - SEND IT IRON AND PLANKS",0
msg_done_weapons: db "WEAPONSMITH FINISHED - SEND IT IRON AND COAL",0
msg_done_pigs:  db "PIG FARM FINISHED - SEND IT GRAIN",0
bd_smelter:     db "SMELTER: IRON ORE + COAL -> IRON BARS",0
bd_gsmelter:    db "GOLD SMELTER: GOLD ORE + COAL -> GOLD BARS",0
bd_toolmaker:   db "TOOLMAKER: IRON BAR + PLANK -> TOOLS",0
bd_weaponsmith: db "WEAPONSMITH: IRON BAR + COAL -> WEAPONS (ARMOUR PAGE)",0
bd_pigfarm:     db "PIG FARM: GRAIN -> MEAT (FOOD FOR MINERS)",0
msg_no_hammer:  db "NO HAMMER FOR A GEOLOGIST - THE TOOLMAKER MAKES THEM",0
msg_done_butcher: db "BUTCHER FINISHED - SEND HIM PIGS",0
msg_done_stone: db "STONE MINE FINISHED - SEND IT FOOD",0
bd_butcher:     db "BUTCHER: PIGS -> MEAT (FOOD FOR MINERS)",0
bd_stonemine:   db "STONE MINE: DIGS GRANITE A GEOLOGIST FOUND (NEEDS FOOD)",0
st_need_shovel: db "(NEEDS A SHOVEL)",0
st_need_hammer: db "(NEEDS A HAMMER)",0
st_need_axe:    db "(NEEDS AN AXE)",0
st_need_saw:    db "(NEEDS A SAW)",0
st_need_pick:   db "(NEEDS A PICK)",0
st_need_rod:    db "(NEEDS A FISHING ROD)",0
st_need_scythe: db "(NEEDS A SCYTHE)",0
st_need_cleaver: db "(NEEDS A CLEAVER)",0
st_need_pliers: db "(NEEDS PLIERS)",0
st_need_pigs:   db "(NO PIGS)",0
gn_sword:       db "SWORDS",0
gn_shield:      db "SHIELDS",0
gn_pig:         db "PIGS",0
gn_shovel:      db "SHOVELS",0
gn_hammer:      db "HAMMERS",0
gn_axe:         db "AXES",0
gn_saw:         db "SAWS",0
gn_pick:        db "PICKS",0
gn_rod:         db "FISH RODS",0
gn_scythe:      db "SCYTHES",0
gn_cleaver:     db "CLEAVERS",0
gn_pliers:      db "PLIERS",0
gn_staff:       db "STAFFS",0
gn_helm:        db "HELMS",0
bn_butcher:     db "BUTCHER",0
bn_stonemine:   db "STONE MINE",0
msg_too_many_bld: db "NO ROOM FOR MORE BUILDINGS (48, COUNTING PEOPLE OUT)",0
msg_no_settler: db "NO SETTLERS FREE AT THE HQ - WAIT A WHILE",0
msg_guarded:    db "A KNIGHT HAS MOVED IN - YOUR LAND GROWS",0
bd_wood:        db "WOODCUTTER: FELLS TREES FOR LOGS",0
bd_saw:         db "SAWMILL: TURNS LOGS INTO PLANKS",0
bd_forester:    db "FORESTER: PLANTS NEW TREES",0
bd_quarry:      db "QUARRY: CUTS ROCK INTO STONE",0
bd_fisher:      db "FISHER: CATCHES FISH NEAR WATER",0
bd_farm:        db "FARM: GROWS GRAIN IN ITS FIELDS",0
bd_mill:        db "MILL: GRINDS GRAIN INTO FLOUR",0
bd_bakery:      db "BAKERY: BAKES FLOUR INTO BREAD",0
bd_mine:        db "COAL MINE: DIGS COAL A GEOLOGIST FOUND (NEEDS FOOD)",0
bd_iron:        db "IRON MINE: DIGS IRON ORE GEOLOGISTS FOUND (NEEDS FOOD)",0
bd_gold:        db "GOLD MINE: DIGS GOLD A GEOLOGIST FOUND (NEEDS FOOD)",0
bd_guard:       db "GUARD HUT: CLAIMS THE LAND AROUND IT",0
bd_tower:       db "TOWER: CLAIMS A WIDE AREA OF LAND",0
msg_road_start: db "ROAD STARTED - MOVE TO LAY IT",0
msg_place:      db "MOVE IT INTO PLACE - FIRE BUILDS, ESC CANCELS",0
msg_minimap:    db "WHOLE WORLD: ARROWS MOVE THE BOX|FIRE, ESC OR M: GO THERE",0
msg_snd_all:    db "SOUND: MUSIC AND EFFECTS",0
msg_snd_fx:     db "SOUND: EFFECTS ONLY (MUSIC OFF)",0
msg_snd_off:    db "SOUND: OFF",0
; the pages (pages.asm, through bank_text)
txt_keys_goods: db "UP/DOWN/LEFT/RIGHT:PICK   TAB:NEXT PAGE   ESC:BACK TO THE MAP",0
txt_keys_build: db "ARROWS:PICK   FIRE:PLACE IT   TAB:NEXT PAGE   ESC:BACK TO THE MAP",0
txt_keys_tools: db "UP/DOWN:PICK  LEFT/RIGHT:PRIORITY (P1 MOST)  < >:QTY  TAB:NEXT  ESC:BACK",0
txt_keys_page:  db "TAB:NEXT PAGE   ESC:BACK TO THE MAP",0
txt_mil_head:   db "RANK         NEEDS   PRIORITY MAKE",0
txt_mil_tg:     db "TRAINING GROUNDS",0
txt_mil_none:   db "NONE BUILT YET",0
txt_mil_foot:   db "MILITIA: MADE AT ONCE FROM A SPARE TOOL",0
txt_mil_idle:   db "IDLE",0
txt_mil_left:   db " S LEFT",0
txt_keys_mil:   db "UP/DOWN:PICK  LEFT/RIGHT:PRIORITY (P1 MOST)  < >:HOW MANY  TAB:NEXT  ESC:BACK",0
txt_mil_pri:    db " - PRIORITY ",0
txt_mil_tomake: db " TO MAKE",0
txt_mil_needs:  db "NEEDS: A SETTLER AND ",0
txt_mil_have:   db "IN THE HQ: ",0
txt_mil_at_hq:  db "MADE AT ONCE AT THE HQ",0
txt_mil_at_tg:  db "TRAINED AT A TRAINING GROUND, ONE AT A TIME",0
msg_trained:    db "A SOLDIER HAS FINISHED TRAINING",0
msg_lost_bld:   db "THE RIVAL HAS TAKEN ONE OF YOUR MILITARY BUILDINGS",0
msg_burnt:      db "YOUR BUILDINGS ON THE LAND YOU LOST HAVE BURNT DOWN",0
rn_0:           db "MILITIA",0
rn_1:           db "FOOTMAN",0
rn_2:           db "MAN-AT-ARMS",0
rn_3:           db "KNIGHT",0
rn_4:           db "PALADIN",0
rnd_0:          db "A SPARE TOOL",0
rnd_1:          db "A STAFF",0
rnd_2:          db "A SWORD",0
rnd_3:          db "A SWORD AND A SHIELD",0
rnd_4:          db "A SWORD, A SHIELD AND A HELM",0
txt_tools_head: db "TOOL         PRI  QTY  STORE WAIT MAKE",0
txt_arm_head:   db "WEAPON       PRI  QTY  STORE WAIT MAKE",0
tu_shovel:      db "SHOVELS: FOR FORESTERS",0
tu_hammer:      db "HAMMERS: FOR TOOLMAKERS AND GEOLOGISTS",0
tu_axe:         db "AXES: FOR WOODCUTTERS",0
tu_saw:         db "SAWS: FOR SAWMILLS",0
tu_pick:        db "PICKS: FOR QUARRIES AND MINES",0
tu_rod:         db "FISHING RODS: FOR FISHERS",0
tu_scythe:      db "SCYTHES: FOR FARMS",0
tu_cleaver:     db "CLEAVERS: FOR BUTCHERS",0
tu_pliers:      db "PLIERS: FOR SMELTERS AND THE WEAPONSMITH",0
tu_staff:       db "STAFFS: FOOTMEN TRAIN WITH THEM",0
au_sword:       db "SWORDS: MEN-AT-ARMS, KNIGHTS AND PALADINS TRAIN WITH THEM",0
au_shield:      db "SHIELDS: KNIGHTS AND PALADINS TRAIN WITH THEM",0
au_helm:        db "HELMS: PALADINS TRAIN WITH THEM",0
msg_need_flag:  db "ROADS MUST START ON A FLAG",0
msg_too_many:   db "NO MORE ROOM FOR ROADS OR FLAGS",0
msg_blocked:    db "CAN'T BUILD A ROAD THERE",0
msg_road_built: db "ROAD BUILT - CARRIER ASSIGNED",0
msg_cancel:     db "ROAD CANCELLED",0
msg_flag:       db "FLAG PLACED",0
msg_no_flag:    db "CAN'T PLACE A FLAG HERE",0
msg_site:       db "SITE PLACED - HQ IS SENDING MATERIALS",0
msg_no_slot:    db "ONLY 6 BUILDING SITES AT A TIME",0
msg_done_wood:  db "WOODCUTTER FINISHED",0
msg_done_saw:   db "SAWMILL FINISHED - LOGS GO HERE NOW",0
msg_done_forester: db "FORESTER FINISHED",0
msg_done_quarry: db "QUARRY FINISHED",0
msg_done_fisher: db "FISHER FINISHED",0
msg_done_farm:  db "FARM FINISHED",0
msg_done_mill:  db "MILL FINISHED - GRAIN GOES HERE NOW",0
msg_done_bakery: db "BAKERY FINISHED - FLOUR GOES HERE NOW",0
msg_done_mine:  db "MINE FINISHED - SEND IT FISH OR BREAD",0
msg_cant_mine:  db "MINES NEED 2X2 MOUNTAIN + A FLAG SPOT",0
msg_demolished: db "DEMOLISHED",0
msg_dismantled: db "DISMANTLED - HALF THE MATERIALS BACK",0
msg_cancelled:  db "SITE CANCELLED - MATERIALS RETURNED",0
msg_cant_hq:    db "THE HQ CAN'T BE DEMOLISHED",0
msg_no_building: db "NOTHING TO DEMOLISH HERE",0
msg_road_removed: db "ROAD REMOVED",0
msg_flag_removed: db "FLAG REMOVED WITH ITS ROADS",0
msg_flag_used:  db "A BUILDING USES THIS FLAG",0
msg_not_yours:  db "YOU CAN ONLY BUILD INSIDE YOUR BORDER",0
msg_done_guard: db "GUARD HUT FINISHED - YOUR LAND GROWS",0
msg_done_tower: db "TOWER FINISHED - YOUR LAND GROWS",0
msg_geo_sent:   db "A GEOLOGIST IS ON HIS WAY",0
msg_geo_flag:   db "PUT THE CURSOR ON A FLAG NEAR THE MOUNTAINS",0
msg_geo_busy:   db "TWO GEOLOGISTS ARE OUT ALREADY",0
msg_found_coal: db "THE GEOLOGIST FOUND COAL",0
msg_found_iron: db "THE GEOLOGIST FOUND IRON ORE",0
msg_found_gold: db "THE GEOLOGIST FOUND GOLD!",0
msg_found_granite: db "THE GEOLOGIST FOUND GRANITE",0
msg_sure:       db "ARE YOU SURE?   Y=FIRE, ESC=CANCEL",0
msg_keep:       db "IT KEEPS 0 OF 0 SOLDIERS|< FEWER   > MORE",0   ; (digits: people.asm)
msg_done_iron:  db "IRON MINE FINISHED - SEND IT FISH OR BREAD",0
msg_done_gold:  db "GOLD MINE FINISHED - SEND IT FISH OR BREAD",0
msg_cant_build: db "NEED 2X2 CLEAR GRASS + ROOM FOR A FLAG",0
msg_no_flag_spot: db "NO ROOM FOR ITS FLAG (BELOW THE RIGHT HALF)",0
bank5_end:
        assert bank5_end - bank5_start <= TILE_BUF - TILE_STAGE, "block 5 data too big for the staging area"
        save 'BANK5.BIN',#A800,bank5_end-bank5_start,DSK,'build/game.dsk'

; Third file: the title screen, a 16K dump of Mode 1 screen memory
; (tools/title.py), loaded straight to the screen at start-up.
FLASH_LINE  equ SCREEN + 23*80                  ; "PRESS FIRE" row, first line
FLASH_BUF   equ #0400                           ; its copy (8 x 80 bytes; sprite tables later)
        bank                                    ; (a memory space of its own in RASM,
        org SCREEN                              ; so block 5 can grow past #C000-#A600)
title_image: incbin 'data/title.scr'
title_end:
        assert title_end - title_image == #4000, "title.scr size"
        save 'TITLE.SCR',title_image,title_end-title_image,DSK,'build/game.dsk'

; Fifth file: the rival, assembled for block 7 at #4000 (a memory space of
; its own in RASM); loaded at start-up like block 5.
        bank
        org #4000
rival_start:
        include 'rival.asm'
        include 'combat.asm'
        include 'minimap.asm'
        include 'garrison.asm'
; The map just loaded (MAP_STAGE, tools/maplib.py): its HQs, where the view
; starts, the terrain into map_data (plain grass gets meadow scattered
; over it; granite comes as its own terrain, T_GRANITE) and the deposits into bits 6-7 of each cell.
mu_grass:       db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1  ; (GRASS, MEADOW)
map_unpack:
        ld hl,(MAP_STAGE)       ; your HQ: x, y
        ld a,l
        ld (hq_x),a
        ld a,h
        ld (hq_y),a
        ld hl,(MAP_STAGE+2)     ; the rival's
        ld a,l
        ld (rhq_x),a
        ld a,h
        ld (rhq_y),a
        ld a,(hq_x)             ; the cursor beside the HQ, the view round it
        add a,3
        ld (curx),a
        ld a,(hq_y)
        add a,2
        ld (cury),a
        ld a,(hq_x)
        add a,1-VIEW_W/2
        ld b,MAP_W-VIEW_W
        call mu_clamp
        ld (camx),a
        ld a,(hq_y)
        add a,1-VIEW_H/2
        ld b,MAP_H-VIEW_H
        call mu_clamp
        ld (camy),a
        ld hl,MAP_STAGE+20      ; the terrain
        ld (mu_ptr),hl
        xor a
        ld (mu_n),a
        ld hl,map_data
        ld bc,MAP_W*MAP_H
        ld e,#5A                ; (the grass scatter: a running value)
mu_cell:
        push bc
        push hl
        call mu_next
        pop hl
        or a                    ; plain grass: scatter
        jr nz,mu_put
        ld a,e
        add a,a
        add a,a
        add a,e
        add a,#3B               ; e = e * 5 + #3B
        ld e,a
        rrca
        rrca
        rrca
        rrca
        and 15
        push hl
        ld hl,mu_grass
        call rv_hl_a
        ld a,(hl)
        pop hl
mu_put:
        ld (hl),a
        inc hl
        pop bc
        dec bc
        ld a,b
        or c
        jr nz,mu_cell
        xor a                   ; the deposits (the stream carries on)
        ld (mu_n),a
        ld hl,map_data
        ld bc,MAP_W*MAP_H
mu_dep:
        push bc
        push hl
        call mu_next
        pop hl
        rrca                    ; bits 6-7
        rrca
        or (hl)
        ld (hl),a
        inc hl
        pop bc
        dec bc
        ld a,b
        or c
        jr nz,mu_dep
        ret
; A = a view start that may be off the map -> 0..B
mu_clamp:
        bit 7,a
        jr z,muc_pos
        xor a
        ret
muc_pos:
        cp b
        ret c
        ld a,b
        ret
; -> A = the next cell from the stream (runs: count << 4 | value, or value
; then a count byte); changes HL
mu_next:
        ld a,(mu_n)
        or a
        jr nz,mun_have
        ld hl,(mu_ptr)
        ld a,(hl)
        inc hl
        push af
        and 15
        ld (mu_v),a
        pop af
        rrca
        rrca
        rrca
        rrca
        and 15
        jr nz,mun_short
        ld a,(hl)
        inc hl
mun_short:
        ld (mu_ptr),hl
mun_have:
        dec a
        ld (mu_n),a
        ld a,(mu_v)
        ret
mu_ptr:         dw 0
mu_n:           db 0
mu_v:           db 0
rival_end:
rv_bss      equ rival_end                       ; block 7 work space (not saved)
        assert rv_bss + RV_BSS_LEN <= #8000, "the rival does not fit in block 7"
        assert rival_end - rival_start <= TILE_BUF - TILE_STAGE, "the rival is too big for the staging area"
        save 'RIVAL.BIN',rival_start,rival_end-rival_start,DSK,'build/game.dsk'

; Sixth file: the menu, assembled for block 6 at #4000 (loaded and run while
; the firmware is still on, before the game puts road paths there)
        bank
        org #4000
menu_start:
        include 'menu.asm'
menu_end:
        assert menu_end <= #8000, "the menu does not fit in block 6"
        assert menu_end - menu_start <= TILE_BUF - TILE_STAGE, "the menu is too big for the staging area"
        save 'MENU.BIN',menu_start,menu_end-menu_start,DSK,'build/game.dsk'

; Seventh file: saving and loading, assembled for block 4 at #6C00 (after the
; tile graphics); its stack and the firmware's disc buffer are above it
        bank
        org #6C00
disc_start:
        include 'disc.asm'
disc_end:
        assert disc_start >= tile_gfx + NUM_TILES*64, "the disc code runs into the tiles"
        assert disc_end <= SV_BUF, "the disc code runs into the disc buffer"
        assert disc_end - disc_start <= TILE_BUF - TILE_STAGE, "the disc code is too big for the staging area"
        assert LO_HELP + 22 <= map_data, "far_rd / far_wr run into the map"
        assert FW_COPY0 + #40 <= #8000 && FW_COPY + FW_LEN <= FW_COPY0, "the firmware's copy does not fit in block 6"
        assert SV_TABLE >= FW_COPY0 + #40 && SV_TABLE + save_table_end - save_table <= #8000, "the save table does not fit in block 6"
        save 'DISC.BIN',disc_start,disc_end-disc_start,DSK,'build/game.dsk'

; The end of the game (loaded only when it is won or lost): END.BIN runs at
; #0100 and loads its picture: WIN.BIN, or LOSE.BIN and FACEn.BIN (end.asm)
        bank
        org #0100
endrun_start:
        include 'end.asm'
endrun_end:
        assert endrun_end <= EN_BUF, "the end code runs into its disc buffer"
        save 'END.BIN',endrun_start,endrun_end-endrun_start,DSK,'build/game.dsk'
        bank
        org EN_DATA
win_start:
        include 'data/end_win.asm'
win_end:
        assert win_end <= #4000, "the victory picture is too big"
        save 'WIN.BIN',win_start,win_end-win_start,DSK,'build/game.dsk'
        bank
        org EN_DATA
lose_start:
        include 'data/end_lose.asm'
lose_end:
        assert lose_end <= EN_FACE, "the defeat picture runs into the portrait"
        save 'LOSE.BIN',lose_start,lose_end-lose_start,DSK,'build/game.dsk'
        bank
        org EN_FACE
face0_start:
        include 'data/end_face0.asm'
face0_end:
        save 'FACE0.BIN',face0_start,face0_end-face0_start,DSK,'build/game.dsk'
        bank
        org EN_FACE
face1_start:
        include 'data/end_face1.asm'
face1_end:
        save 'FACE1.BIN',face1_start,face1_end-face1_start,DSK,'build/game.dsk'
        bank
        org EN_FACE
face2_start:
        include 'data/end_face2.asm'
face2_end:
        assert face0_end <= #4000 && face1_end <= #4000 && face2_end <= #4000, "a portrait is too big"
        save 'FACE2.BIN',face2_start,face2_end-face2_start,DSK,'build/game.dsk'

; The people code (PEOPLE.BIN): main memory from #A600, loaded by the game
; once AMSDOS has moved up (start); swapped out while the disc is in use
        bank
        org prog_end
people_start:
        include 'people.asm'
people_end:
        assert people_end <= #A6FC, "people.asm runs into AMSDOS's workspace (#A6FC)"
        assert people_end <= HI_TABLES, "people.asm runs into the high tables"
        save 'PEOPLE.BIN',people_start,people_end-people_start,DSK,'build/game.dsk'

; The maps (MAP0001.BIN ...: tools/maplib.py build), loaded at MAP_STAGE
        include 'data/maps.asm'

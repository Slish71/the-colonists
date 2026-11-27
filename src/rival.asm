; =============================================================================
;  rival.asm - the computer rival. Assembled for extra RAM block 7, which is
;  switched in at #4000 while it runs (call_rival in banksafe.asm). The game's
;  own code there is hidden meanwhile, so anything of the game's it needs is
;  called through far_main, and its own data lives here in block 7. The map
;  (#1000-#2FFF) and everything above #8000 can be used directly.
;
;  Step 2 (the light rival, see docs/rival_design.md): a store, a list of
;  buildings, a fixed build order, sites that finish over time, and buildings
;  that turn their inputs into goods on a timer. (Roads, the brain, borders
;  and knights come in the next steps.)
; =============================================================================

RV_MAX      equ 32          ; buildings the rival can have
RV_THINK_T    equ 40          ; ticks (of 16 frames, 0.32 s) between plans: ~13 s
RV_BUILD_T  equ 60          ; a site takes this long to build: ~20 s
RV_REACH    equ 8           ; it looks for spots this far from its HQ
RV_MIL_REACH equ 14         ; (guard huts and towers: further, to the border)
RV_SCORE_R  equ 3           ; and counts trees / rock / water this far round

; Once every 16 frames (world_tick, through call_rival)
rival_tick:
        ld a,(play_frac)        ; the time played (every 16 frames: 50 a second)
        add a,16
        cp 50
        jr c,rt_frac
        sub 50
        ld hl,(play_secs)
        inc hl
        ld (play_secs),hl
rt_frac:
        ld (play_frac),a
        ld a,(att_won)          ; an HQ taken: the game is over
        or a
        jp nz,rt_over
        call cb_rest            ; (its HQ's front defender recovers)
        call c5_tick            ; (its soldiers: combat.asm)
        call c9_tick            ; (attacking you)
        call c6b_tick           ; (burning buildings)
        ld hl,rv_think
        dec (hl)
        jr nz,rv_rt_work
        ld (hl),RV_THINK_T
        call rv_plan
rv_rt_work:
        jp rv_work

; -----------------------------------------------------------------------------
; Planning: when nothing is being built, the brain lists what it lacks most
; (rv_choose) and starts the first of those it can pay for and find a spot
; for; the new building's flag gets a road to the rival's nearest flag.
rv_plan:
        ld a,(rv_site)
        cp #FF
        ret nz                  ; one site at a time
        ld a,(rv_n)
        cp RV_MAX
        ret nc
        call rv_choose          ; -> rv_cand (0-ended)
        ld hl,rv_cand
rp_try:
        ld a,(hl)
        or a
        ret z                   ; nothing it can start now
        inc hl
        push hl
        ld (rv_ptype),a
        call rv_start
        pop hl
        ret nc                  ; started
        dec a                   ; can't pay: save up for it (nothing less
        ret z                   ; important meanwhile)
        jr rp_try               ; nowhere to put it: the next thing

; start a building of type rv_ptype: carry if not (A = 1: it can't pay,
; else nowhere to put it or no road to it)
rv_start:
        ld a,(rv_ptype)
        ld hl,rv_costp          ; can it pay?
        call rv_hl_a
        ld a,(rv_stock+G_PLANK)
        cp (hl)
        jp c,rs_poor
        ld a,(rv_ptype)
        ld hl,rv_costs
        call rv_hl_a
        ld a,(rv_stock+G_STONE)
        cp (hl)
        jp c,rs_poor
        call rv_find_spot       ; where?
        ld a,0
        ret c
        ld a,(rv_ptype)         ; pay
        ld hl,rv_costp
        call rv_hl_a
        ld a,(rv_stock+G_PLANK)
        sub (hl)
        ld (rv_stock+G_PLANK),a
        ld a,(rv_ptype)
        ld hl,rv_costs
        call rv_hl_a
        ld a,(rv_stock+G_STONE)
        sub (hl)
        ld (rv_stock+G_STONE),a
        ld a,(rv_n)             ; its record
        ld (rv_site),a
        ld e,a
        ld hl,rv_type
        call rv_hl_e
        ld a,(rv_ptype)
        ld (hl),a
        ld hl,rv_x
        call rv_hl_e
        ld a,(rv_bx)
        ld (hl),a
        ld hl,rv_y
        call rv_hl_e
        ld a,(rv_by)
        ld (hl),a
        ld hl,rv_state
        call rv_hl_e
        ld (hl),0
        ld hl,rv_timer
        call rv_hl_e
        ld (hl),RV_BUILD_T
        ld hl,rv_n
        inc (hl)
        ld a,(rv_bx)            ; on the map: a site and its flag
        ld b,a
        ld a,(rv_by)
        ld c,a
        ld d,T_SITE
        call rv_put_tiles
        inc b                   ; the flag, below the right half
        inc c
        inc c
        call rv_obj
        ld (hl),T_FLAG
        call rv_refresh
        call rv_road            ; and a road from it
        jr c,rs_no_road
        or a                    ; (started: carry clear)
        ret
rs_poor:
        ld a,1
        scf
        ret
rs_no_road:                     ; no way to it: take the site back
        ld a,(rv_bx)
        ld b,a
        ld a,(rv_by)
        ld c,a
        call rv_obj
        xor a
        ld (hl),a               ; the 2x2
        inc hl
        ld (hl),a
        ld de,MAP_W-1
        add hl,de
        ld (hl),a
        inc hl
        ld (hl),a
        ld de,MAP_W
        add hl,de
        ld (hl),a               ; its flag
        ld hl,rv_n
        dec (hl)
        ld a,#FF
        ld (rv_site),a
        ld a,(rv_ptype)         ; its materials back
        ld hl,rv_costp
        call rv_hl_a
        ld a,(rv_stock+G_PLANK)
        add a,(hl)
        ld (rv_stock+G_PLANK),a
        ld a,(rv_ptype)
        ld hl,rv_costs
        call rv_hl_a
        ld a,(rv_stock+G_STONE)
        add a,(hl)
        ld (rv_stock+G_STONE),a
        ld a,(rv_bx)            ; redraw the five cells
        ld b,a
        ld a,(rv_by)
        ld c,a
        call rv_refresh
        inc b
        call rv_refresh
        inc c
        call rv_refresh
        dec b
        call rv_refresh
        inc b
        inc c
        call rv_refresh
        xor a
        scf
        ret


; -----------------------------------------------------------------------------
; The brain: what the rival lacks most, in order -> rv_cand (0-ended). Each
; rule names a building type; rv_plan tries them in turn.
rv_choose:
        ld hl,rv_cand
        ld (rv_cp),hl
        ld a,B_WOODCUTTER       ; wood first
        call rv_count
        or a
        ld a,B_WOODCUTTER
        call z,rv_add
        ld a,B_QUARRY           ; stone
        call rv_count
        or a
        ld a,B_QUARRY
        call z,rv_add
        ld a,B_SAWMILL          ; planks
        call rv_count
        or a
        ld a,B_SAWMILL
        call z,rv_add
        ld a,B_WOODCUTTER       ; a forester for every woodcutter
        call rv_count
        ld b,a
        ld a,B_FORESTER
        call rv_count
        cp b
        ld a,B_FORESTER
        call c,rv_add
        ld a,B_WOODCUTTER       ; up to three woodcutters
        call rv_count
        cp 3
        ld a,B_WOODCUTTER
        call c,rv_add
        ld a,B_FISHER           ; food
        call rv_count
        or a
        ld a,B_FISHER
        call z,rv_add
        ld a,B_FARM
        call rv_count
        or a
        ld a,B_FARM
        call z,rv_add
        ld a,B_FARM             ; a mill once it farms
        call rv_count
        or a
        jr z,rc_no_mill
        ld a,B_MILL
        call rv_count
        or a
        ld a,B_MILL
        call z,rv_add
rc_no_mill:
        ld a,B_MILL             ; a bakery once it mills
        call rv_count
        or a
        jr z,rc_no_bakery
        ld a,B_BAKERY
        call rv_count
        or a
        ld a,B_BAKERY
        call z,rv_add
rc_no_bakery:
        ld a,(rv_stock+G_LOG)   ; logs piling up: another sawmill
        cp 8
        jr c,rc_logs_ok
        ld a,B_SAWMILL
        call rv_count
        cp 2
        ld a,B_SAWMILL
        call c,rv_add
rc_logs_ok:
        ld a,B_GUARD            ; a guard hut or tower for every 4 buildings
        call rv_count
        ld b,a
        ld a,B_TOWER
        call rv_count
        add a,b
        ld b,a
        ld a,(rv_n)
        srl a
        srl a
        inc a
        cp b
        jr c,rc_mil_ok
        jr z,rc_mil_ok
        ld a,(rv_stock+G_STONE) ; a tower if it has the stone
        cp 6
        ld a,B_GUARD
        jr c,rc_mil_add
        ld a,B_TOWER
rc_mil_add:
        call rv_add
rc_mil_ok:
        ld a,(rv_n)             ; a training ground once it has 6 buildings
        cp 6
        jr c,rc_tg_ok
        ld a,B_TRAINING
        call rv_count
        or a
        ld a,B_TRAINING
        call z,rv_add
rc_tg_ok:
        ld a,B_QUARRY           ; then two of each of these
        call rv_count
        cp 2
        ld a,B_QUARRY
        call c,rv_add
        ld a,B_FARM
        call rv_count
        cp 2
        ld a,B_FARM
        call c,rv_add
        ld hl,(rv_cp)
        ld (hl),0
        ret
rv_add:                         ; A = type: add it to the list
        ld hl,(rv_cp)
        ld (hl),a
        inc hl
        ld (rv_cp),hl
        ret
; A = type -> A = how many the rival has (sites too). Keeps BC.
rv_count:
        ld d,a
        ld e,0
        ld a,(rv_n)
        or a
        ret z
        push bc
        ld b,a
        ld hl,rv_type
rcn_loop:
        ld a,(hl)
        cp d
        jr nz,rcn_next
        inc e
rcn_next:
        inc hl
        djnz rcn_loop
        pop bc
        ld a,e
        ret

; -----------------------------------------------------------------------------
; Roads. From the new flag at B, C, a search outwards over the rival's free
; land (a 25 x 25 grid round its HQ) finds the nearest of its flags; the
; road is laid back along the way it came, with a flag every 4 cells on a
; long one.
RV_G        equ 25          ; the grid's size
RV_GR       equ 12          ; (its half)

rv_road:
        ld a,b                  ; the start, in the grid
        call rvh_sub_x
        add a,RV_GR-1
        cp RV_G
        ret nc
        ld (rr_sx),a
        ld a,c
        call rvh_sub_y
        add a,RV_GR-1
        cp RV_G
        ret nc
        ld (rr_sy),a
        ld a,OWN_RIVAL          ; the game's checks: the rival's land
        ld (cf_owner),a
        ld hl,rv_par            ; nothing visited
        ld de,rv_par+1
        ld bc,RV_G*RV_G-1
        ld (hl),0
        ldir
        ld a,(rr_sx)
        ld b,a
        ld a,(rr_sy)
        ld c,a
        call rr_cell
        ld (hl),5               ; (the start)
        ld hl,rv_q
        ld (rr_head),hl
        ld (hl),b
        inc hl
        ld (hl),c
        inc hl
        ld (rr_tail),hl
rr_loop:
        ld hl,(rr_head)         ; the next cell from the queue
        ld de,(rr_tail)
        or a
        sbc hl,de
        jp z,rr_fail            ; nowhere left: no road
        ld hl,(rr_head)
        ld b,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld (rr_head),hl
        xor a                   ; its four neighbours
rr_dir:
        ld (rr_d),a
        push bc
        call rr_step            ; B, C moved one way
        jr c,rr_skip
        call rr_cell
        ld a,(hl)
        or a
        jr nz,rr_skip           ; (been there)
        call rr_map             ; B, C on the map
        jr c,rr_skip
        push hl
        call rv_obj
        ld a,(hl)
        pop hl
        sub T_FLAG              ; one of its flags? (on its land: checked
        cp 16                   ; by rr_map)
        jr c,rr_found
        push hl
        push bc
        ld hl,road_free         ; free land: a way on
        ld (fm_target),hl
        call far_main
        pop bc
        pop hl
        jr c,rr_skip
        ld a,(rr_d)
        inc a
        ld (hl),a
        ld a,b                  ; (back in the grid)
        call rvh_sub_x
        add a,RV_GR-1
        ld b,a
        ld a,c
        call rvh_sub_y
        add a,RV_GR-1
        ld c,a
        ld hl,(rr_tail)
        ld (hl),b
        inc hl
        ld (hl),c
        inc hl
        ld (rr_tail),hl
rr_skip:
        pop bc
        ld a,(rr_d)
        inc a
        cp 4
        jr c,rr_dir
        jp rr_loop
rr_found:                       ; HL = its cell in the grid; B, C on the map
        ld a,(rr_d)
        inc a
        ld (hl),a
        pop de                  ; (the cell it came from)
        ld a,OWN_YOU
        ld (cf_owner),a
        ld a,b                  ; walk back from the flag to the start
        call rvh_sub_x
        add a,RV_GR-1
        ld b,a
        ld a,c
        call rvh_sub_y
        add a,RV_GR-1
        ld c,a
        ld (rr_fx),bc
        xor a                   ; 1st pass: the road's tiles (and its length)
        ld (rr_pass),a
        call rr_walk
        ld a,1                  ; 2nd pass: flags on a long road, redraw
        ld (rr_pass),a
        call rr_walk
        or a                    ; (a road: carry clear)
        ret
rr_fail:
        ld a,OWN_YOU
        ld (cf_owner),a
        scf
        ret

; walk from the flag found (rr_fx) back to the start, joining each cell to
; the one before it
rr_walk:
        ld bc,(rr_fx)
        xor a
        ld (rr_k),a
rw_step:
        call rr_cell
        ld a,(hl)
        cp 5
        jr z,rw_end             ; the start
        dec a
        ld (rr_d),a             ; the way it was reached
        ld a,(rr_pass)
        or a
        jr nz,rw_second
        ld a,(rr_d)             ; this cell joins back the way it came
        add a,2
        and 3
        call rr_join
        call rr_back            ; B, C = the cell before
        ld a,(rr_d)             ; which joins forward to this one
        call rr_join
        ld hl,rr_k
        inc (hl)
        jr rw_step
rw_second:
        ld a,(rr_k)             ; a flag every 4 cells, not next to an end
        inc a
        ld (rr_k),a
        and 3
        jr nz,rw_draw
        ld a,(rr_len)
        ld e,a
        ld a,(rr_k)
        inc a
        cp e
        jr nc,rw_draw
        push bc
        call rr_map
        call rv_obj
        pop bc
        ld a,(hl)
        sub T_ROAD
        cp 16
        jr nc,rw_draw
        add a,T_FLAG
        ld (hl),a
rw_draw:
        push bc
        call rr_map
        call rv_refresh
        pop bc
        call rr_back
        jr rw_step
rw_end:
        ld a,(rr_pass)
        or a
        ret nz
        ld a,(rr_k)
        ld (rr_len),a
        push bc                 ; (the start's own cell, its flag, redrawn)
        call rr_map
        call rv_refresh
        pop bc
        ret

; A = direction (0 up, 1 right, 2 down, 3 left), B, C = grid cell: the map
; cell there joins that way (road or flag: its mask bit). Keeps BC.
rr_join:
        push bc
        ld e,a
        ld a,1
        inc e
rj_bit:
        dec e
        jr z,rj_have
        add a,a
        jr rj_bit
rj_have:
        ld e,a
        call rr_map
        call rv_obj
        ld a,(hl)
        or a
        jr nz,rj_or
        ld a,T_ROAD             ; (a new road cell)
rj_or:
        or e
        ld (hl),a
        pop bc
        ret

; B, C = grid cell -> one step back along rr_d
rr_back:
        ld a,(rr_d)
        add a,2
        and 3
        ld (rr_bd),a
        ld a,(rr_d)
        push af
        ld a,(rr_bd)
        ld (rr_d),a
        call rr_step
        pop af
        ld (rr_d),a
        ret

; B, C = grid cell -> moved one step in direction rr_d; carry if off the grid
rr_step:
        ld a,(rr_d)
        or a
        jr nz,rs_1
        dec c
        jr rs_check
rs_1:
        dec a
        jr nz,rs_2
        inc b
        jr rs_check
rs_2:
        dec a
        jr nz,rs_3
        inc c
        jr rs_check
rs_3:
        dec b
rs_check:
        ld a,b
        cp RV_G
        ccf
        ret c
        ld a,c
        cp RV_G
        ccf
        ret

; B, C = grid cell -> HL = its byte in rv_par (keeps BC)
rr_cell:
        ld l,c
        ld h,0
        add hl,hl               ; y * 25 = y*16 + y*8 + y
        add hl,hl
        add hl,hl
        push de
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        ld e,c
        ld d,0
        add hl,de
        ld e,b
        add hl,de
        ld de,rv_par
        add hl,de
        pop de
        ret

; B, C = grid cell -> B, C = the map cell; carry if off the map or not the
; rival's land
rr_map:
        ld a,b
        add a,1-RV_GR
        call rvh_add_x
        cp MAP_W
        ccf
        ret c
        ld b,a
        ld a,c
        add a,1-RV_GR
        call rvh_add_y
        cp MAP_H
        ccf
        ret c
        ld c,a
        push hl
        call rv_terrain
        ld a,(hl)
        pop hl
        and LAND_OWNER
        cp OWN_RIVAL
        ret z
        scf
        ret
; -----------------------------------------------------------------------------
; Work: sites count down to finished; finished buildings make their goods.
rv_work:
        ld a,(rv_n)
        or a
        ret z
        ld b,a
        ld e,0
rv_rw_loop:
        push bc
        push de
        call rv_one
        pop de
        pop bc
        inc e
        djnz rv_rw_loop
        ret

; E = building
rv_one:
        ld hl,rv_timer
        call rv_hl_e
        ld a,(hl)
        or a
        ret z                   ; (nothing to make)
        dec (hl)
        ret nz
        ld hl,rv_state
        call rv_hl_e
        ld a,(hl)
        or a
        jr nz,rv_ro_made
        ld (hl),1               ; a site finished
        ld a,#FF
        ld (rv_site),a
        call rv_ro_type
        ld hl,rv_tile
        call rv_hl_a
        ld d,(hl)
        call rv_ro_xy
        call rv_put_tiles
        call rv_ro_type         ; a guard hut or tower: its land
        cp B_GUARD
        jr z,rv_ro_mil
        cp B_TOWER
        jr nz,rv_ro_again
rv_ro_mil:
        ld d,a
        call rv_ro_xy           ; (B, C again: rv_put_tiles may have used them)
        ld a,(RVM_N)
        cp RVM_MAX
        jr nc,rv_ro_again
        push de
        ld hl,RVM_X
        call rv_hl_a
        ld (hl),b
        ld a,(RVM_N)
        ld hl,RVM_Y
        call rv_hl_a
        ld (hl),c
        ld a,(RVM_N)
        ld hl,RVM_T
        call rv_hl_a
        ld (hl),d
        ld a,(RVM_N)            ; (which of its buildings it is)
        ld hl,c5_rv
        call rv_hl_a
        ld (hl),e
        ld hl,RVM_N
        inc (hl)
        ld a,d
        ld hl,rv_mil_claim
        ld (fm_target),hl
        call far_main
        call c9_burn_yours      ; (yours on its new land burn)
        pop de
        jr rv_ro_again
rv_ro_made:                        ; a building's timer ran out: make one
        call rv_ro_type
        ld hl,rv_in
        call rv_hl_a
        ld a,(hl)               ; its input (0: none)
        or a
        jr z,rv_ro_make
        ld hl,rv_stock
        call rv_hl_a
        ld a,(hl)
        or a
        jr z,rv_ro_again           ; nothing to work with: try again later
        dec (hl)
rv_ro_make:
        call rv_ro_type
        ld hl,rv_out
        call rv_hl_a
        ld a,(hl)
        or a
        jr z,rv_ro_again
        ld hl,rv_stock
        call rv_hl_a
        ld a,(hl)
        cp 99
        jr nc,rv_ro_again
        inc (hl)
rv_ro_again:
        call rv_ro_type            ; the next one
        ld hl,rv_period
        call rv_hl_a
        ld a,(hl)
        ld hl,rv_timer
        call rv_hl_e
        ld (hl),a
        ret
rv_is_mil:                         ; Z if rv_ptype is a guard hut or tower
        ld a,(rv_ptype)
        cp B_GUARD
        ret z
        cp B_TOWER
        ret
; the game is over: the message shows ~3 s (10 ticks of 16 frames), then the
; end screen (banksafe.asm end_go: no way back)
rt_over:
        ld hl,rv_end_t
        inc (hl)
        ld a,(hl)
        cp 10
        ret c
        ld hl,end_go
        ld (fm_target),hl
        jp far_main
rv_end_t:       db 0

; A -/+ the rival HQ's x or y (the map's: main.asm rhq_x, rhq_y); flags as
; from the sub or add
rvh_sub_x:
        push hl
        ld hl,rhq_x
        sub (hl)
        pop hl
        ret
rvh_sub_y:
        push hl
        ld hl,rhq_y
        sub (hl)
        pop hl
        ret
rvh_add_x:
        push hl
        ld hl,rhq_x
        add a,(hl)
        pop hl
        ret
rvh_add_y:
        push hl
        ld hl,rhq_y
        add a,(hl)
        pop hl
        ret
rv_rch:         db RV_REACH
play_frac:      db 0            ; the time played: frames (0-49) ...
play_secs:      dw 0            ; ... and seconds (shown with saved games)
rv_ro_type:                        ; -> A = type of building E (keeps E)
        ld hl,rv_type
        call rv_hl_e
        ld a,(hl)
        ret
rv_ro_xy:                          ; -> B, C = top-left of building E (keeps E, D)
        ld hl,rv_x
        call rv_hl_e
        ld b,(hl)
        ld hl,rv_y
        call rv_hl_e
        ld c,(hl)
        ret

; -----------------------------------------------------------------------------
; Where to build type rv_ptype: of the free spots within RV_REACH of the HQ
; (2x2 on its land, room for the flag), the one with the most of what it
; needs round it (trees, rock, water), else the nearest. -> rv_bx, rv_by;
; carry if there is none.
rv_find_spot:
        ld a,OWN_RIVAL          ; the game's checks: the rival's land
        ld (cf_owner),a
        ld a,#FF
        ld (rv_best),a
        ld a,(rv_ptype)         ; what to look for round the spot
        ld hl,rv_want
        call rv_hl_a
        ld a,(hl)
        ld (rv_wanted),a
        ld a,RV_REACH           ; how far to look
        ld (rv_rch),a
        call rv_is_mil
        jr nz,rv_fs_r
        ld a,RV_MIL_REACH
        ld (rv_rch),a
rv_fs_r:
        ld a,(rv_rch)
        neg
        ld (rv_dy),a
rv_fs_row:
        ld a,(rv_rch)
        neg
        ld (rv_dx),a
rv_fs_col:
        ld a,(rv_dx)
        call rvh_add_x
        cp MAP_W-1
        jr nc,rv_fs_next
        ld b,a
        ld a,(rv_dy)
        call rvh_add_y
        cp MAP_H-2
        jr nc,rv_fs_next
        ld c,a
        call rv_spot_ok
        jr c,rv_fs_next
        call rv_score           ; A = score (bigger is better)
        ld d,a
        ld a,(rv_best)
        cp #FF
        jr z,rv_fs_take
        ld a,(rv_bscore)
        cp d
        jr nc,rv_fs_next
rv_fs_take:
        ld a,d
        ld (rv_bscore),a
        ld a,b
        ld (rv_bx),a
        ld a,c
        ld (rv_by),a
        xor a
        ld (rv_best),a
rv_fs_next:
        ld hl,rv_dx
        inc (hl)
        ld a,(rv_rch)
        cp (hl)
        jp p,rv_fs_col
        ld hl,rv_dy
        inc (hl)
        ld a,(rv_rch)
        cp (hl)
        jp p,rv_fs_row
        ld a,OWN_YOU
        ld (cf_owner),a
        ld a,(rv_best)
        cp #FF
        scf
        ret z
        ld a,(rv_wanted)        ; it needs trees / rock / water nearby:
        or a                    ; enough of them
        ret z
        ld a,(rv_bscore)
        cp 2
        ret

; B, C = top-left: carry unless the 2x2 and its flag cell are free. Keeps BC.
rv_spot_ok:
        ld hl,is_free
        call rv_far_bc
        ret c
        inc b
        call rv_far_bc
        dec b
        ret c
        inc c
        call rv_far_bc
        dec c
        ret c
        inc b
        inc c
        call rv_far_bc
        dec b
        dec c
        ret c
        inc b                   ; the flag cell
        inc c
        inc c
        ld hl,road_free
        call rv_far_bc
        dec b
        dec c
        dec c
        ret
rv_far_bc:                      ; HL = routine: call it with B, C (keeps HL, BC)
        push hl
        push bc
        ld (fm_target),hl
        call far_main
        pop bc
        pop hl
        ret

; B, C = top-left -> A = closeness to the HQ (if nothing particular is
; wanted) or how many wanted cells are round it. Keeps BC.
rv_score:
        call rv_is_mil          ; a guard hut / tower: the further the better
        jr z,rv_sc_far
        ld a,(rv_wanted)
        or a
        jr nz,rv_sc_count
        ld a,b                  ; nearest: 255 - (|dx| + |dy|)
        call rvh_sub_x
        call rv_abs
        ld d,a
        ld a,c
        call rvh_sub_y
        call rv_abs
        add a,d
        cpl
        ret
rv_sc_far:
        ld a,b
        call rvh_sub_x
        call rv_abs
        ld d,a
        ld a,c
        call rvh_sub_y
        call rv_abs
        add a,d
        ret
rv_sc_count:
        ld d,0
        ld a,-RV_SCORE_R
        ld (rv_sy),a
rv_sc_row:
        ld a,-RV_SCORE_R
        ld (rv_sx),a
rv_sc_col:
        ld a,(rv_sx)
        add a,b
        cp MAP_W
        jr nc,rv_sc_next
        ld l,a
        ld a,(rv_sy)
        add a,c
        cp MAP_H
        jr nc,rv_sc_next
        push bc
        ld b,l
        ld c,a
        call rv_terrain
        pop bc
        ld a,(hl)
        and LAND_TERRAIN
        ld e,a
        ld a,(rv_wanted)
        cp e
        jr z,rv_sc_hit
        cp T_TREE_A             ; (trees: either kind)
        jr nz,rv_sc_next
        ld a,e
        cp T_TREE_B
        jr nz,rv_sc_next
rv_sc_hit:
        inc d
rv_sc_next:
        ld hl,rv_sx
        inc (hl)
        ld a,(hl)
        cp RV_SCORE_R+1
        jr nz,rv_sc_col
        ld hl,rv_sy
        inc (hl)
        ld a,(hl)
        cp RV_SCORE_R+1
        jr nz,rv_sc_row
        ld a,d
        ret

; -----------------------------------------------------------------------------
; Small helpers (the game's own are hidden while block 7 is in)

; B, C top-left, D = first of 4 tiles: put them on the map and redraw
rv_put_tiles:
        call rv_obj
        ld (hl),d
        inc d
        inc hl
        ld (hl),d
        inc d
        push de
        ld de,MAP_W-1
        add hl,de
        pop de
        ld (hl),d
        inc d
        inc hl
        ld (hl),d
        call rv_refresh
        inc b
        call rv_refresh
        inc c
        call rv_refresh
        dec b
        call rv_refresh
        dec c
        ret
; B, C -> HL = its object byte / its terrain byte
rv_obj:
        call rv_terrain
        ld a,h
        add a,#10
        ld h,a
        ret
rv_terrain:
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
        push de
        ld de,map_data
        add hl,de
        pop de
        ret
; redraw cell B, C (keeps BC, DE)
rv_refresh:
        push de
        ld hl,refresh_cell
        call rv_far_bc
        pop de
        ret
rv_hl_a:
        add a,l
        ld l,a
        ret nc
        inc h
        ret
rv_hl_e:                        ; HL += E (A kept: callers store A after)
        push af
        ld a,e
        call rv_hl_a
        pop af
        ret
rv_abs:
        or a
        ret p
        neg
        ret

; -----------------------------------------------------------------------------
; Data (per building type: HQ, woodcutter, sawmill, forester, quarry, fisher,
; farm, mill, bakery, coal mine, guard hut, tower, -, iron, gold, smelter,
; gold smelter, toolmaker, weaponsmith, pig farm, butcher, stone mine,
; storehouse)
rv_costp:       db 0, 2, 3, 2, 2, 2, 3, 3, 2, 3, 2, 3, 0, 3, 3, 3, 3, 3, 3, 3, 2, 3, 4, 3
rv_costs:       db 0, 0, 2, 0, 0, 0, 1, 2, 2, 0, 1, 3, 0, 0, 0, 3, 3, 2, 3, 1, 1, 0, 3, 3
rv_tile:        db T_HQ, T_WOODCUTTER, T_SAWMILL, T_FORESTER, T_QUARRY
                db T_FISHER, T_FARM, T_MILL, T_BAKERY, T_MINE, T_GUARD, T_TOWER, 0
                db T_IRONMINE, T_GOLDMINE, T_SMELTER, T_GSMELTER, T_TOOLMAKER
                db T_WEAPONSMITH, T_PIGFARM, T_BUTCHER, T_STONEMINE, T_STORE, T_TRAIN
; what it uses, makes, and how often (ticks of 0.32 s; 0 = nothing)
rv_in:          db 0, 0, G_LOG, 0, 0, 0, 0, G_GRAIN, G_FLOUR, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
rv_out:         db 0, G_LOG, G_PLANK, 0, G_STONE, G_FISH, G_GRAIN, G_FLOUR, G_BREAD, 0, 0, 0, 0
                db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
rv_period:      db 0, 40, 30, 0, 45, 45, 60, 30, 30, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
; what it likes round a new building of each type (0 = near the HQ)
rv_want:        db 0, T_TREE_A, 0, T_TREE_A, T_ROCK, T_WATER, 0, 0, 0, 0, 0, 0, 0
                db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0

; the rival's store (same start as yours)
rv_stock:       db 0, 0, 12, 6, 0, 0, 0, 0, 0, 0, 0
                db 0, 0, 0, 0, 0, 0
                db 2, 4, 3, 2, 6, 2, 2, 1, 3
                db 0, 0
rv_think:       db 8            ; (its first plan comes soon after the start)
rv_cand:        ds 16,0         ; what the brain wants, in order (0-ended)
rv_cp:          dw 0
rr_sx:          db 0
rr_sy:          db 0
rr_d:           db 0
rr_bd:          db 0
rr_fx:          dw 0
rr_k:           db 0
rr_len:         db 0
rr_pass:        db 0
rr_head:        dw 0
rr_tail:        dw 0
rv_par:         ds RV_G*RV_G,0  ; road search: the way each cell was reached
rv_q:           ds RV_G*RV_G*2,0
rv_site:        db #FF
rv_n:           db 0
rv_ptype:       db 0
rv_wanted:      db 0
rv_best:        db 0
rv_bscore:      db 0
rv_bx:          db 0
rv_by:          db 0
rv_dx:          db 0
rv_dy:          db 0
rv_sx:          db 0
rv_sy:          db 0
rv_type:        ds RV_MAX,0
rv_x:           ds RV_MAX,0
rv_y:           ds RV_MAX,0
rv_state:       ds RV_MAX,0
rv_timer:       ds RV_MAX,0

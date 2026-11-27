;=============================================================================
;  people.asm - people walking between the HQ and the buildings, as in the
;  original: a finished building's builder walks home and a worker walks out
;  from the HQ with his tool; when a building is demolished or burns down,
;  its worker walks back to the HQ. PEOPLE.BIN, loaded by the game just past
;  COLONIST.BIN (main.asm start): it lies above #A600, swapped out while the
;  disc is in use, so nothing here may run then.
;=============================================================================

; A = flag: someone walks from there back to the HQ, and joins the free
; settlers when he gets there (keeps cur_bld). go_home_k: E = the kind
; (WALK_KHOME: a soldier, B = his rank + 1, back to the HQ's soldiers)
go_home:
        ld e,WALK_HOME
go_home_k:
        ld (gh_f),a
        ld a,e
        ld (gh_k),a
        ld a,b
        ld (gh_r),a
        ld a,(cur_bld)
        push af
        xor a                   ; (to the HQ's flag ...)
        ld (sw_target),a
        ld a,(gh_k)
        ld e,a
        xor a
        call send_walker
        jr c,gh_now
        ld a,(gh_f)             ; (... from this flag)
        ld hl,flag_x
        call add_hl_a
        ld b,(hl)
        ld a,(gh_f)
        ld hl,flag_y
        call add_hl_a
        ld c,(hl)
        ld hl,wk_x
        call tab_cb
        ld (hl),b
        ld hl,wk_y
        call tab_cb
        ld (hl),c
        ld hl,wk_carry
        call tab_cb
        ld a,(gh_r)
        ld (hl),a
        jr gh_done
gh_now:
        ld a,(gh_k)             ; (no record free: he is simply home)
        cp WALK_KHOME
        ld a,(gh_r)
        jr z,gh_rank
        ld hl,settlers
        inc (hl)
        jr gh_done
gh_rank:
        call rank_back
gh_done:
        pop af
        ld (cur_bld),a
        ret
gh_f:           db 0
gh_k:           db 0
gh_r:           db 0

; train_tick, every 32 frames, C = your guard hut / tower: one soldier more
; than its setting walks back to the HQ (garrison.asm); then they heal
gar_tick:
        push bc
        ld hl,k7_excess
        call att_call
        jr c,gtk_none
        ld e,WALK_KHOME
        call go_home_k
gtk_none:
        pop bc
        jp gar_heal

; building dm_b's (or cur_bld's: bld_go_home) person walks home from its flag
dmb_go_home:
        ld a,(dm_b)
        jr bgh_flag
bld_go_home:
        ld a,(cur_bld)
bgh_flag:
        ld hl,bld_flag
        call add_hl_a
        ld a,(hl)
        jp go_home

; Every settler tick: one finished building with no worker gets one sent out
; from the HQ - a free settler, with its tool from the store if it needs one
worker_send:
        ld a,(settlers)
        or a
        ret z
        ld a,(num_blds)
        or a
        ret z
        ld b,a
        ld c,0
wsd_loop:
        push bc
        call wsd_try
        pop bc
        ret nc                  ; (one sent)
        inc c
        djnz wsd_loop
        ret
; C = building -> NC if a worker set off for it, carry if not
wsd_try:
        ld hl,bld_state
        call tab_c_val
        cp 1
        scf
        ret nz
        ld hl,wk_idle
        call tab_c_val
        cp WAIT_WORKER
        scf
        ret nz
        ld hl,bld_type          ; its tool (if any) must be in the store
        call tab_c_val
        ld hl,type_tool
        call add_hl_a
        ld a,(hl)
        or a
        jr z,wsd_go
        ld hl,stock
        call add_hl_a
        ld a,(hl)
        or a
        scf
        ret z
wsd_go:
        ld a,c
        ld (sw_target),a
        ld hl,bld_flag
        call add_hl_a
        ld a,(hl)
        ld e,WALK_WORKER
        push bc
        call send_walker
        pop bc
        ret c
        ld hl,settlers
        dec (hl)
        ld hl,wk_idle
        call tab_c
        ld (hl),WORKER_COMING
        or a
        ret

; walk_update: a worker reached his building's flag (C = the building). In
; he goes - he takes his tool from the store there (WAIT_TOOL) - unless the
; building has gone, when he walks back home.
wa_worker:
        ld hl,bld_state
        call tab_c_val
        cp 1
        jr nz,wak_back
        ld hl,wk_idle
        call tab_c_val
        cp WORKER_COMING
        jr nz,wak_back
        ld (hl),WAIT_TOOL
        jp wa_done
wak_back:
        jp wa_back              ; (it has gone: back to the free settlers)

; Fire with the cursor on one of your buildings (not its flag) opens its page:
; GOODS with what it makes picked (HQ, storehouse: the first good), TOOLS for
; the toolmaker, ARMOUR for the weaponsmith, MILITARY for the training ground
fire_bld:
        ld a,(road_mode)
        or a
        ret nz
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        push bc
        call find_flag
        pop bc
        ret nc                  ; (a flag: fire lays a road, as before)
        call find_bld_at
        ret c
        ld (fb_b),a
        ld hl,bld_type
        call add_hl_a
        ld a,(hl)
        cp B_GEO
        ret z
        ld c,a
        cp B_GUARD
        jr z,fb_keep
        cp B_TOWER
        jr z,fb_keep
        ld b,PG_MIL
        cp B_TRAINING
        jr z,fb_open
        ld b,PG_TOOLS
        cp B_TOOLMAKER
        jr z,fb_open
        ld b,PG_ARMOUR
        cp B_WEAPONSMITH
        jr z,fb_open
        ld b,PG_GOODS
        cp B_FORESTER
        ld a,G_LOG              ; (the forester: the trees he plants)
        jr z,fb_good
        ld hl,type_out
        call tab_c_val
        or a
        jr nz,fb_good
        ld a,c
        cp B_FARM+1
        ld a,1
        jr nc,fb_good           ; (HQ, storehouse: the first good)
        ld hl,gather_good
        call tab_c_val
        or a
        jr nz,fb_good
        inc a
fb_good:
        dec a
        ld (goods_sel),a
fb_open:
        xor a
        ld (actions),a
        ld a,b
        jp page_open
; a guard hut / tower: fire shows how many it keeps (still being built: the
; MILITARY page)
fb_keep:
        xor a
        call fk_go
        ret nc
        ld b,PG_MIL
        jr fb_open

; A = -1 (<) or +1 (>) on the map: the guard hut / tower under the cursor
; keeps one soldier fewer / more
keep_key:
        ld d,a
        ld a,(road_mode)
        or a
        ret nz
        ld a,(curx)
        ld b,a
        ld a,(cury)
        ld c,a
        push de
        call find_bld_at
        pop de
        ret c
        ld (fb_b),a
        ld hl,bld_type
        call add_hl_a
        ld a,(hl)
        cp B_GUARD
        jr z,kk_go
        cp B_TOWER
        ret nz
kk_go:
        ld a,d
; A = the change, fb_b = a guard hut / tower -> its setting shown; carry if
; it is not finished
fk_go:
        ld d,a
        ld a,(fb_b)
        ld c,a
        ld hl,bld_state
        call add_hl_a
        ld a,(hl)
        cp 1
        scf
        ret nz
        ld hl,k7_step
        call att_call           ; A = its setting now, E = the most
        add a,'0'
        ld (fk_n),a
        ld a,e
        add a,'0'
        ld (fk_of),a
        xor a
        ld (actions),a
        ld hl,msg_keep          ; "IT KEEPS n OF m ..." (block 5)
        call bank_text
        ld a,(fk_n)
        ld (TXT_BUF+9),a
        ld a,(fk_of)
        ld (TXT_BUF+14),a
        ld e,2*8                ; (as set_message)
        ld a,1
        call print_two
        or a
        ret
fb_b:           db 0
fk_n:           db 0
fk_of:          db 0

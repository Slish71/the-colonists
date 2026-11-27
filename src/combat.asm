; =============================================================================
;  combat.asm - attacking (block 7, with rival.asm). Reached from the game
;  through att_call (world.asm: num_blds and knights copied to cb_nb, cb_kn);
;  the game's routines are called through far_main. Everything above #8000
;  (the building tables, the panel, tm_buf) and the flag tables in low memory
;  can be used directly.
;
;  A on the rival's HQ: up/down how many to send (from your guard huts and
;  towers within ATT_REACH cells, each keeping one at home), fire sends them,
;  ESC cancels. They walk to its flag and fight there one at a time: each
;  blow hits the defender with chance morale / (morale + 110), the attackers'
;  morale being 100 less 5 for each cell beyond 6 from your nearest military
;  building (50 at least). A blow does 20-42, and +10 more often the higher
;  the rank. No defenders left: the HQ is yours and you have won.
; =============================================================================

ATT_REACH   equ 16
TG_HQ       equ #FE                 ; an attacker's target: RVM index, or the HQ
DEF_MORALE  equ 110
cb_tx:          db 0                ; the target's flag: where they fight
cb_ty:          db 0
cb_fr:          ds 17,#FF           ; the attacker fighting now, per target
cb_dr:          ds 17,#FF           ; and the defender out fighting him (record)
yb_fr:          ds MAX_BLD,#FF      ; the same for each of your buildings
yb_dr:          ds MAX_BLD,#FF
yb_hqhp:        db 0                ; your HQ's front defender's HP (0 = rested)
c8_st:          ds 17+MAX_BLD,0     ; per target: blow cycles before the first

cb_dn:          db 0, 3, 0, 0, 0    ; the rival HQ's soldiers, by rank
cb_dhp:         db 0                ; its front defender's hit points (0 = rested)
cb_am:          db 100              ; the attackers' morale
cb_avail:       db 0
cb_n:           db 0                ; how many to send
cb_seed:        db 33
cb_rest_t:      db 0
cb_hp:          db 10, 25, 50, 75, 100

; -----------------------------------------------------------------------------
; A pressed on the map
att_start:
        ld a,(att_won)
        or a
        ret nz
        ld bc,(rhq_y)           ; on the rival's HQ (or its flag)?
        call cs_on
        ld a,TG_HQ
        jr nc,cs_found
        ld a,(RVM_N)            ; or one of its guard huts / towers?
        or a
        jr z,cs_not
        ld e,0
cs_loop:
        ld a,e
        ld hl,RVM_T
        call rv_hl_a
        ld a,(hl)
        or a
        jr z,cs_next
        ld a,e
        ld hl,RVM_X
        call rv_hl_a
        ld b,(hl)
        ld a,e
        ld hl,RVM_Y
        call rv_hl_a
        ld c,(hl)
        call cs_on
        ld a,e
        jr nc,cs_found
cs_next:
        inc e
        ld a,(RVM_N)
        cp e
        jr nz,cs_loop
        jr cs_not
cs_found:
        ld (att_tg),a
        inc b                   ; its flag
        inc c
        inc c
        ld a,b
        ld (cb_tx),a
        ld a,c
        ld (cb_ty),a
        call cb_count
        ld (cb_avail),a
        or a
        ld hl,cbt_none
        jp z,cb_msg
        ld (cb_n),a
        ld a,1
        ld (att_mode),a
        jp cb_show
cs_not:
        ld hl,cbt_where
        jp cb_msg
cs_on:                          ; B, C = a building's top-left: NC if the
        ld a,(curx)             ; cursor is on it or its flag
        sub b
        cp 2
        ccf
        ret c
        ld a,(cury)
        sub c
        cp 3
        ccf
        ret

; while choosing: E = up/down (get_dir), actions = the keys
att_input:
        ld a,(actions)
        bit 3,a                 ; ESC: no attack
        jr nz,ci_cancel
        bit 4,a                 ; fire: send them
        jr nz,ci_send
        ld a,e                  ; up: one more, down: one fewer
        or a
        ret z
        neg
        ld hl,cb_n
        add a,(hl)
        ret z                   ; (at least one)
        ld b,a
        ld a,(cb_avail)
        cp b
        ret c                   ; (no more than are in reach)
        ld (hl),b
        jp cb_show
ci_cancel:
        xor a
        ld (att_mode),a
        ld hl,cbt_blank
        jp cb_msg
ci_send:
        xor a
        ld (att_mode),a
        ld a,WALK_ATTACK
        ld (att_kind),a
        call cb_morale
        ld a,(cb_n)
cis_loop:
        push af
        call cb_send_one
        pop af
        dec a
        jr nz,cis_loop
        ld hl,cbt_sent
        jp cb_msg

; one soldier from the building in reach with the most to spare
cb_send_one:
        call cb_best            ; -> C = building, carry if none
        ret c
        ld a,c
        ld hl,bld_type
        call rv_hl_a
        ld a,(hl)
        or a
        jr nz,cso_gar
        ld hl,rank_take         ; the HQ: its best soldier, rested
        ld (fm_target),hl
        call far_main
        ret c
        ld hl,cb_kn
        dec (hl)
        ld e,a
        ld d,0
        ld hl,cb_hp
        add hl,de
        ld c,(hl)
        inc a
        ld b,a
        jr cso_go
cso_gar:
        push bc
        ld hl,gar_take_r        ; -> B = rank + 1, C = hit points
        ld (fm_target),hl
        call far_main
        pop de                  ; (E = the building)
        ret c
        ld a,e
        ld (cso_b),a
cso_go:
        ld a,(cso_b)
        ld hl,bld_flag
        call rv_hl_a
        ld a,(cb_tx)            ; (to a spot near the fight: the cell left
        dec a                   ; of the flag)
        ld b,a
        ld a,(cb_ty)
        ld c,a
        push hl
        xor a
        ld (c8_side),a
        call c8_spot            ; -> D, E
        pop hl
        ld a,(hl)
        ld hl,att_spawn
        ld (fm_target),hl
        call far_main
        ret c
        ld a,(cb_am)            ; his morale
        jp c9_morale_in
cso_b:          db 0

; -> A = soldiers in reach that can go
cb_count:
        xor a
        ld (cc_sum),a
        ld a,(cb_nb)
        or a
        jr z,cc_done
        ld b,a
        ld c,0
cc_loop:
        push bc
        call cb_spare
        ld hl,cc_sum
        add a,(hl)
        ld (hl),a
        pop bc
        inc c
        djnz cc_loop
cc_done:
        ld a,(cc_sum)
        ret
cc_sum:         db 0

; -> C = the nearest building in reach with a soldier to spare (carry if
; none)
cb_best:
        ld a,#FF
        ld (cbb_most),a         ; (the nearest so far)
        ld a,(cb_nb)
        or a
        scf
        ret z
        ld b,a
        ld c,0
cbb_loop:
        push bc
        call cb_spare
        or a
        jr z,cbb_next
        call cb_reach           ; A = its distance
        ld hl,cbb_most
        cp (hl)
        jr nc,cbb_next
        ld (hl),a
        ld a,c
        ld (cso_b),a
cbb_next:
        pop bc
        inc c
        djnz cbb_loop
        ld a,(cbb_most)
        cp #FF
        scf
        ret z
        ld a,(cso_b)
        ld c,a
        or a
        ret
cbb_most:       db 0

; C = building -> A = soldiers it can send (0 if not yours, not military,
; or out of reach); BC kept
cb_spare:
        ld a,c
        ld hl,bld_state
        call rv_hl_a
        ld a,(hl)
        cp 1
        jr nz,csp_no
        call cb_reach
        jr c,csp_no
        ld a,c
        ld hl,bld_type
        call rv_hl_a
        ld a,(hl)
        or a
        jr z,csp_hq
        cp B_GUARD
        jr z,csp_gar
        cp B_TOWER
        jr nz,csp_no
csp_gar:
        push bc                 ; soldiers inside
        ld a,c
        ld hl,wk_x
        call rv_hl_a
        ld de,MAX_BLD
        ld bc,GAR_N*256
csp_loop:
        ld a,(hl)
        or a
        jr z,csp_empty
        inc c
csp_empty:
        add hl,de
        djnz csp_loop
        ld a,c
        pop bc
        jr csp_keep
csp_hq:
        ld a,(cb_kn)
csp_keep:
        or a                    ; one stays at home
        ret z
        dec a
        ret
csp_no:
        xor a
        ret

; C = building -> A = its distance from the target (cells, the larger of
; across and down); carry if beyond ATT_REACH. BC kept.
cb_reach:
        ld a,c
        ld hl,bld_x
        call rv_hl_a
        ld a,(cb_tx)
        ld e,a
        ld a,(hl)
        sub e
        jr nc,cr_xp
        neg
cr_xp:
        ld d,a
        ld a,c
        ld hl,bld_y
        call rv_hl_a
        ld a,(cb_ty)
        ld e,a
        ld a,(hl)
        sub e
        jr nc,cr_yp
        neg
cr_yp:
        cp d
        jr nc,cr_big
        ld a,d
cr_big:
        cp ATT_REACH+1
        ccf
        ret

; the attackers' morale: 100, less 5 a cell beyond 6 from the nearest of
; your military buildings (and HQ), 50 at least
cb_morale:
        ld a,255
        ld (cm_near),a
        ld a,(cb_nb)
        ld b,a
        ld c,0
cm_loop:
        push bc
        ld a,c
        ld hl,bld_state
        call rv_hl_a
        ld a,(hl)
        cp 1
        jr nz,cm_next
        ld a,c
        ld hl,bld_type
        call rv_hl_a
        ld a,(hl)
        or a
        jr z,cm_mil
        cp B_GUARD
        jr z,cm_mil
        cp B_TOWER
        jr nz,cm_next
cm_mil:
        call cb_reach
        ld hl,cm_near
        cp (hl)
        jr nc,cm_next
        ld (hl),a
cm_next:
        pop bc
        inc c
        djnz cm_loop
        ld a,(cm_near)
        sub 6
        jr nc,cm_far
        xor a
cm_far:
        cp 11
        jr c,cm_ok
        ld a,10
cm_ok:
        ld b,a                  ; 100 - 5 * cells
        add a,a
        add a,a
        add a,b
        ld b,a
        ld a,100
        sub b
        ld (cb_am),a
        ret
cm_near:        db 0

; -----------------------------------------------------------------------------
; Walker cur_bld has reached his target's flag: fight, one blow now and then
att_arrive:
        ld a,(att_won)
        or a
        jp nz,cb_free
        ld a,(frame_count)
        and 15
        ret nz
        ld a,(cur_bld)          ; his target
        ld hl,bld_flag
        call rv_hl_a
        ld a,(hl)
        ld (ca_tg),a
        cp TG_HQ
        jr z,ca_alive
        ld hl,RVM_T             ; a guard hut / tower: still the rival's?
        call rv_hl_a
        ld a,(hl)
        or a
        jp z,ca_home
ca_alive:
        call ca_frp             ; whose turn is it there?
        ld a,(hl)
        cp #FF
        jr z,ca_me
        ld b,a
        ld a,(cur_bld)
        cp b
        jr z,ca_fight
        ld a,b                  ; is the front one still there?
        push hl
        ld hl,bld_state
        call rv_hl_a
        ld a,(hl)
        pop hl
        cp ST_WALK
        ret z                   ; yes: wait
ca_me:
        ld a,(cur_bld)
        ld (hl),a
        ld e,a                  ; he stands on the left of the cell
        ld a,#FF
        call c6_stand
ca_fight:
        call ca_def             ; the front defender: ca_dr, ca_hp -> his HP
        jp c,ca_none            ; (none left)
        call c6_defender        ; (out to fight him, on the right)
        ld hl,sfx_clang         ; swords clash
        call play_sfx
        ld a,(cb_am)            ; who is hit?
        add a,DEF_MORALE
        ld b,a
ca_rand:
        call cb_rand
        cp b
        jr nc,ca_rand
        ld hl,cb_am
        cp (hl)
        jr nc,ca_att_hit
        ld a,(cur_bld)          ; the defender is hit
        ld hl,wk_carry
        call rv_hl_a
        ld a,(hl)
        dec a
        call cb_blow
        ld b,a
        ld hl,(ca_hp)
        ld a,(hl)
        sub b
        jr z,ca_def_dies
        jr c,ca_def_dies
        ld (hl),a
        ret
ca_def_dies:
        ld (hl),0
        call c6_def_in          ; (his figure goes)
        call ca_kill            ; he is gone
        call ca_def
        jr c,ca_none
        ld hl,cbt_won_one
        jp cb_msg
ca_att_hit:
        ld a,(ca_dr)            ; the attacker is hit
        call cb_blow
        ld b,a
        ld a,(cur_bld)
        ld hl,wk_idle
        call rv_hl_a
        ld a,(hl)
        sub b
        jr z,ca_att_dies
        jr c,ca_att_dies
        ld (hl),a
        ret
ca_att_dies:
        call ca_frp
        ld (hl),#FF
        call c6_def_in          ; (the defender goes back in)
        call cb_free
        ld hl,cbt_lost_one
        jp cb_msg
ca_none:                        ; nobody left to defend it
        call c9_yours
        jp nz,c9_lost
        ld a,(ca_tg)
        cp TG_HQ
        jp z,cb_win
        jp ca_take
ca_home:                        ; his target is gone: back to his HQ
        ld a,(cur_bld)
        ld e,a
        call c8_kind
        ld hl,wk_carry
        call rv_hl_e
        ld a,(hl)
        jr nz,cah_rival
        ld hl,rank_back
        ld (fm_target),hl
        call far_main
        jp cb_free
cah_rival:
        dec a
        ld hl,cb_dn
        call rv_hl_a
        inc (hl)
        jp cb_free
ca_dr:          db 0
ca_tg:          db 0
ca_hp:          dw 0
ca_k:           db 0

; -> NZ if target ca_tg is one of yours (A = its record), Z if the rival's
c9_yours:
        ld a,(ca_tg)
        cp TG_HQ
        ret z
        bit 7,a
        ret z
        and #7F
        cp #FF                  ; (NZ)
        ret

; -> HL = the front-attacker byte of target ca_tg
ca_frp:
        call c9_yours
        jr z,cfp_rival
        ld hl,yb_fr
        jp rv_hl_a
cfp_rival:
        ld a,(ca_tg)
        cp TG_HQ
        jr nz,cfp_have
        ld a,16
cfp_have:
        ld hl,cb_fr
        jp rv_hl_a

; the kinds at target ca_tg: -> A = its attackers', its defenders'
c9_akind:
        call c9_yours
        ld a,WALK_ATTACK
        ret z
        ld a,WALK_RATT
        ret
c9_dkind:
        call c9_yours
        ld a,WALK_DEFEND
        ret z
        ld a,WALK_YDEF
        ret

; the target's best defender -> ca_dr = rank, ca_hp = where his hit points
; are (ca_k = his slot); carry if there is none
ca_def:
        call c9_yours
        jp nz,cd_yours
        ld a,(ca_tg)
        cp TG_HQ
        jr nz,cd_mil
        call cb_def_rank        ; the HQ
        ret c
        ld (ca_dr),a
        ld hl,cb_dhp
        ld (ca_hp),hl
        ld a,(hl)               ; rested: his rank's most
        or a
        ret nz
        ld a,(ca_dr)
        ld hl,cb_hp
        call rv_hl_a
        ld a,(hl)
        ld (cb_dhp),a
        or a
        ret
cd_mil:
        call c5_x6              ; its slots
        ld (ca_k),a
        ld e,a
        ld hl,c5_r
        call rv_hl_e
        ld b,GAR_N
        ld c,0                  ; (the best rank + 1 so far)
cdm_loop:
        ld a,(hl)
        cp c
        jr c,cdm_next
        jr z,cdm_next
        ld c,a
        ld a,e
        ld (ca_k),a
cdm_next:
        inc hl
        inc e
        djnz cdm_loop
        ld a,c
        or a
        scf
        ret z
        dec a
        ld (ca_dr),a
        ld a,(ca_k)
        ld hl,c5_h
        call rv_hl_a
        ld (ca_hp),hl
        or a
        ret

; the front defender has fallen
ca_kill:
        call c9_yours
        jp nz,ck_yours
        ld a,(ca_tg)
        cp TG_HQ
        jr nz,ck_mil
        xor a
        ld (cb_dhp),a
        ld a,(ca_dr)
        ld hl,cb_dn
        call rv_hl_a
        dec (hl)
        ret
ck_mil:
        ld a,(ca_k)
        ld hl,c5_r
        call rv_hl_a
        ld (hl),0
        ld a,(ca_tg)            ; nobody left inside: its flag comes down
        call c5_count
        or a
        ret nz
        ld a,(ca_tg)
        ld hl,RVM_T
        call rv_hl_a
        res 7,(hl)
        ld a,(ca_tg)
        jp c5_flag_cell

; ca_tg taken: it becomes yours, with this attacker in it
ca_take:
        call ca_frp
        ld (hl),#FF
        ld a,(cur_bld)          ; the winner
        ld hl,wk_carry
        call rv_hl_a
        ld a,(hl)
        ld (ct_r),a
        ld a,(cur_bld)
        ld hl,wk_idle
        call rv_hl_a
        ld a,(hl)
        ld (ct_h),a
        call cb_free
        ld a,(ca_tg)            ; gone from the rival's lists
        call c5_gone
        ld a,(ca_tg)
        ld hl,RVM_X
        call rv_hl_a
        ld b,(hl)
        ld a,(ca_tg)
        ld hl,RVM_Y
        call rv_hl_a
        ld c,(hl)
        ld (c7_bx),bc           ; (C at c7_bx, B at +1)
        ld a,(ct_r)
        ld d,a
        ld a,(ct_h)
        ld e,a
        ld a,(c5_t)
        ld hl,cap_take
        ld (fm_target),hl
        call far_main           ; (military_claims clears the rival's
        call c11_yours_in       ; (the rest of the attack moves in too)
        ld bc,(c7_bx)           ; roads round it) - its own flag stays:
        inc b                   ; just its link up to the door)
        inc c
        inc c
        call rv_obj
        ld (hl),T_FLAG+1        ; yours now, with just its link to the door
        ld hl,draw_view
        ld (fm_target),hl
        call far_main
        ld hl,cbt_took
        jp cb_msg
ct_r:           db 0
ct_h:           db 0

cb_win:
        ld a,1
        ld (att_won),a
        call cb_free
        ld hl,cbt_win
        jp cb_msg

; walker cur_bld is gone
cb_free:
        ld a,(cur_bld)
        ld hl,bld_state
        call rv_hl_a
        ld (hl),2
        ld a,1
        ld (spr_recalc),a
        ret

; -> A = the rival HQ's best soldier's rank (carry if it has none)
cb_def_rank:
        ld hl,cb_dn+4
        ld b,5
cdr_loop:
        ld a,(hl)
        or a
        jr nz,cdr_found
        dec hl
        djnz cdr_loop
        scf
        ret
cdr_found:
        ld a,b
        dec a
        ret                     ; (carry clear)

; A = rank -> A = how hard his blow is: 20-42, and 10 more with chance
; rank * 40 / 256
cb_blow:
        ld c,a
        call cb_rand
        and 15
        ld b,a
        call cb_rand
        and 7
        add a,b
        add a,20
        ld b,a
        ld a,c                  ; rank * 40
        add a,a
        add a,a
        add a,a
        ld c,a
        add a,a
        add a,a
        add a,c
        ld c,a
        call cb_rand
        cp c
        ld a,b
        ret nc
        add a,10
        ret

cb_rand:
        ld a,(cb_seed)
        ld c,a
        add a,a
        add a,a
        add a,c
        inc a
        ld (cb_seed),a
        ld c,a
        ld a,r
        xor c
        ret

; every 16 frames (rival_tick): the rival HQ's front defender gets 1 hit
; point back every 4th time (1.28 s)
cb_rest:
        ld hl,cb_rest_t
        inc (hl)
        ld a,(hl)
        and 3
        ret nz
        ld a,(cb_dhp)
        or a
        ret z
        call cb_def_rank
        ret c
        ld hl,cb_hp
        call rv_hl_a
        ld a,(cb_dhp)
        cp (hl)
        ret nc
        inc a
        ld (cb_dhp),a
        ret

; -----------------------------------------------------------------------------
; The panel's message rows

; ATTACK THE RIVAL'S HQ: SEND n OF m|keys (how many it has stays hidden)
cb_show:
        ld de,tm_buf
        ld hl,cbt_send
        call cb_copy
        ld a,(cb_n)
        call cb_num
        ld hl,cbt_of
        call cb_copy
        ld a,(cb_avail)
        call cb_num
        ld hl,cbt_keys
        call cb_copy
        xor a
        ld (de),a
        jr cb_print

; HL = a message (block 7)
cb_msg:
        ld de,tm_buf
        call cb_copy
        xor a
        ld (de),a
cb_print:
        ld hl,print_two
        ld (fm_target),hl
        ld hl,tm_buf
        ld e,2*8
        ld a,1
        jp far_main

cb_copy:                        ; HL -> DE up to the 0
        ld a,(hl)
        or a
        ret z
        ld (de),a
        inc hl
        inc de
        jr cb_copy

cb_num:                         ; A = 0-99 at DE
        ld b,'0'-1
cn_tens:
        inc b
        sub 10
        jr nc,cn_tens
        add a,'0'+10
        ld c,a
        ld a,b
        cp '0'
        jr z,cn_units
        ld (de),a
        inc de
cn_units:
        ld a,c
        ld (de),a
        inc de
        ret

cbt_where:      db "TO ATTACK, PUT THE CURSOR ON A RIVAL HQ, GUARD HUT OR TOWER",0
cbt_none:       db "NO SOLDIERS IN REACH: BUILD GUARD HUTS OR TOWERS",0
cbt_send:       db "ATTACK: SEND ",0
cbt_of:         db " OF ",0
cbt_keys:       db " SOLDIERS|UP/DOWN:HOW MANY   FIRE:SEND   ESC:CANCEL",0
cbt_blank:      db " ",0
cbt_sent:       db "YOUR SOLDIERS ARE ON THEIR WAY TO ATTACK",0
cbt_won_one:    db "YOUR SOLDIER BEAT ONE OF THE RIVAL'S DEFENDERS",0
cbt_lost_one:   db "ONE OF YOUR SOLDIERS HAS BEEN KILLED",0
cbt_def_lost:   db "ONE OF YOUR DEFENDERS HAS BEEN KILLED",0
cbt_def_won:    db "YOUR DEFENDER BEAT ONE OF THE ATTACKERS",0
cbt_attack:     db "THE RIVAL IS ATTACKING ONE OF YOUR BUILDINGS!",0
cbt_lose:       db "THE RIVAL HAS TAKEN YOUR HQ - YOU HAVE LOST",0
cbt_win:        db "YOU HAVE TAKEN THE RIVAL'S HQ - YOU WIN!",0
cbt_took:       db "YOU HAVE TAKEN ONE OF THE RIVAL'S MILITARY BUILDINGS",0
cbt_lost_one2:  db 0

; -----------------------------------------------------------------------------
; C = guard hut / tower -> tm_buf = "(2 FOOTMEN, 1 KNIGHT - 1 COMING)" for
; the info line (best rank first)
gar_text:
        ld a,c
        ld (gt_b),a
        ld de,tm_buf
        ld a,'('
        ld (de),a
        inc de
        xor a
        ld (gt_any),a
        ld a,4
gt_rank:
        ld (gt_r),a
        push de                 ; how many of this rank inside
        ld a,(gt_b)
        ld hl,wk_x
        call rv_hl_a
        ld a,(gt_r)
        inc a
        ld c,a
        ld de,MAX_BLD
        ld b,GAR_N
        xor a
gt_slot:
        push af
        ld a,(hl)
        cp c
        jr nz,gt_other
        pop af
        inc a
        jr gt_slot_next
gt_other:
        pop af
gt_slot_next:
        add hl,de
        djnz gt_slot
        pop de
        or a
        jr z,gt_next
        ld (gt_n),a
        ld a,(gt_any)           ; ", " between them
        or a
        jr z,gt_first
        ld a,','
        ld (de),a
        inc de
        ld a,' '
        ld (de),a
        inc de
gt_first:
        ld a,1
        ld (gt_any),a
        ld a,(gt_n)
        call cb_num
        ld a,' '
        ld (de),a
        inc de
        ld a,(gt_r)             ; its name, plural if more than one
        add a,a
        ld b,a
        ld a,(gt_n)
        cp 2
        ld a,b
        jr c,gt_one
        add a,10
gt_one:
        ld hl,gt_names
        call rv_hl_a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        call cb_copy
gt_next:
        ld a,(gt_r)
        dec a
        jp p,gt_rank
        ld a,(gt_any)
        or a
        jr nz,gt_coming
        ld hl,gtt_empty
        call cb_copy
gt_coming:
        ld a,(gt_b)             ; on their way?
        ld c,a
        call c9_coming
        or a
        jr z,gt_end
        push af
        ld hl,gtt_dash
        call cb_copy
        pop af
        call cb_num
        ld hl,gtt_coming
        call cb_copy
gt_end:
        ld a,')'
        ld (de),a
        inc de
        xor a
        ld (de),a
        ret
gt_b:           db 0
gt_r:           db 0
gt_n:           db 0
gt_any:         db 0
gt_names:       dw gtn_0, gtn_1, gtn_2, gtn_3, gtn_4
                dw gtp_0, gtp_1, gtp_2, gtp_3, gtp_4
gtn_0:          db "MILITIAMAN",0
gtn_1:          db "FOOTMAN",0
gtn_2:          db "MAN-AT-ARMS",0
gtn_3:          db "KNIGHT",0
gtn_4:          db "PALADIN",0
gtp_0:          db "MILITIA",0
gtp_1:          db "FOOTMEN",0
gtp_2:          db "MEN-AT-ARMS",0
gtp_3:          db "KNIGHTS",0
gtp_4:          db "PALADINS",0
gtt_empty:      db "EMPTY",0
gtt_dash:       db " - ",0
gtt_coming:     db " COMING",0

; C = building -> A = its distance from the rival (the nearer of its HQ
; and its guard huts and towers; cells, the larger of across and down).
; Keeps BC.
skn_dist7:
        push bc
        ld a,c
        ld hl,bld_x
        call rv_hl_a
        ld d,(hl)
        ld a,c
        ld hl,bld_y
        call rv_hl_a
        ld e,(hl)
        ld bc,(rhq_y)
        call skd_one
        ld (skd_min),a
        ld a,(RVM_N)
        or a
        jr z,skd_done
        ld b,a
        ld hl,RVM_X
skd_loop:
        push bc
        push hl
        ld a,(hl)
        ld b,a
        ld a,RVM_MAX
        call rv_hl_a
        ld c,(hl)
        ld a,RVM_MAX            ; (gone ones don't count)
        call rv_hl_a
        ld a,(hl)
        or a
        jr z,skd_next
        call skd_one
        ld hl,skd_min
        cp (hl)
        jr nc,skd_next
        ld (hl),a
skd_next:
        pop hl
        inc hl
        pop bc
        djnz skd_loop
skd_done:
        ld a,(skd_min)
        pop bc
        ret
skd_one:                        ; D, E to B, C -> A = the larger of |dx|, |dy|
        ld a,d
        sub b
        jr nc,skd_xp
        neg
skd_xp:
        ld b,a
        ld a,e
        sub c
        jr nc,skd_yp
        neg
skd_yp:
        cp b
        ret nc
        ld a,b
        ret
skd_min:        db 0

; -----------------------------------------------------------------------------
; The rival's soldiers in its guard huts and towers (RVM index i: slots
; 4i..4i+3; c5_rv = its record in rv_* lists)
c5_r:           ds RVM_MAX*GAR_N,0  ; rank + 1 (0 = empty)
c5_h:           ds RVM_MAX*GAR_N,0  ; hit points
c5_rv:          ds RVM_MAX,0
c5_t:           db 0                ; (the taken one's type)
; training: one soldier at a time, as long as yours take (units of 0.64 s),
; then a rest before the next. Which rank: c5_w, a chance out of 256 for
; footman / man-at-arms / knight (else paladin) - for the game level later.
C5_PAUSE     equ 31                  ; ~20 s between soldiers
c5_tt:          db 1, 31, 78, 125, 188    ; (militia: at once)
; per game level (0 easy, 1 normal, 2 hard): the chance out of 256 that the
; pick is below man-at-arms / knight / paladin, and the rest between soldiers
c5_w:           db 180, 235, 252    ; easy:   footman 70%, m-a-a 21%, knight 7%, paladin 1%
                db 128, 205, 243    ; normal: 50%, 30%, 15%, 5%
                db 70, 150, 215     ; hard:   27%, 31%, 25%, 16%
c5_lrest:       db 47, 31, 16       ; rest: ~30 s, ~20 s, ~10 s
game_level  equ menu_level          ; (chosen on the menu: main.asm)
c5_tr:          db 0                ; the rank being trained + 1 (0: resting)
c5_timer:       db C5_PAUSE
c5_pre:         db 0
c5_send:        db 8
c5_rest:        db 0

; every 16 frames (rival_tick)
c5_tick:
        ld hl,c5_pre            ; training counts every other tick (0.64 s)
        inc (hl)
        bit 0,(hl)
        jr nz,c5t_send
        ld hl,c5_timer
        dec (hl)
        jr nz,c5t_send
        ld a,(c5_tr)            ; (rank + 1; 0 = resting)
        or a
        jr z,c5t_pick
        dec a
        ld hl,cb_dn             ; trained: into its HQ, then a rest
        call rv_hl_a
        inc (hl)
        xor a
        ld (c5_tr),a
c5t_wait:
        ld a,(game_level)       ; rest, by the game level
        ld hl,c5_lrest
        call rv_hl_a
        ld a,(hl)
        ld (c5_timer),a
        jr c5t_send
c5t_pick:
        call c5_total           ; (20 at most)
        cp 20
        jr nc,c5t_wait
        call c5_has_tg          ; no training ground yet: militia only
        ld b,0
        jr z,c5p_got
        ld a,(game_level)       ; which rank next: random, by the level
        ld b,a
        add a,a
        add a,b
        ld hl,c5_w
        call rv_hl_a
        call cb_rand
        ld b,1
c5p_loop:
        cp (hl)
        jr c,c5p_got
        inc hl
        inc b
        ld c,a
        ld a,b
        cp 4
        ld a,c
        jr c,c5p_loop
c5p_got:
        ld a,b
        inc a
        ld (c5_tr),a
        ld a,b
        ld hl,c5_tt             ; as long as yours take
        call rv_hl_a
        ld a,(hl)
        ld (c5_timer),a
c5t_send:
        call c5_travel          ; those on the road: arrived yet?
        ld hl,c5_send           ; every ~2.5 s: one out to the emptiest
        dec (hl)
        jr nz,c5t_rest
        ld (hl),8
        call c5_out
c5t_rest:
        ld hl,c5_rest           ; every 1.28 s: 1 hit point back inside
        inc (hl)
        ld a,(hl)
        and 3
        ret nz
        ld hl,c5_r
        ld de,c5_h
        ld b,RVM_MAX*GAR_N
c5r_loop:
        ld a,(hl)
        or a
        jr z,c5r_next
        dec a
        push hl
        ld hl,cb_hp
        call rv_hl_a
        ld a,(de)
        cp (hl)
        pop hl
        jr nc,c5r_next
        inc a
        ld (de),a
c5r_next:
        inc hl
        inc de
        djnz c5r_loop
        ret

; -> A = soldiers in the rival's HQ
c5_total:
        ld hl,cb_dn
        xor a
        ld b,5
c5o_sum:
        add a,(hl)
        inc hl
        djnz c5o_sum
        ret

; one soldier from the HQ (if it has more than 2) to the emptiest manned-or-
; not guard hut / tower with room
c5_out:
        call c5_total
        cp 3
        ret c
        ld a,(RVM_N)
        or a
        ret z
        ld b,a
        ld c,0
        ld a,#FF
        ld (c5o_b),a
        ld (c5o_n),a
c5o_loop:
        push bc
        ld a,c
        ld hl,RVM_T
        call rv_hl_a
        ld a,(hl)
        and #7F
        jr z,c5o_next
        cp B_TOWER              ; room?
        ld e,GAR_N
        jr z,c5o_cap
        ld e,GAR_N/2
c5o_cap:
        ld a,c
        ld (c5o_i),a
        call c5_count           ; inside, and on the road to it
        ld (c5o_cnt),a
        ld a,(c5o_i)
        call c5_tcount
        ld hl,c5o_cnt
        add a,(hl)
        cp e
        jr nc,c5o_next
        ld hl,c5o_n
        cp (hl)
        jr nc,c5o_next
        ld (hl),a
        ld a,(c5o_i)
        ld (c5o_b),a
c5o_next:
        pop bc
        inc c
        djnz c5o_loop
        ld a,(c5o_b)
        cp #FF
        ret z
        call cb_def_rank        ; its best soldier goes
        ret c
        ld (c5o_r),a
        ld hl,c5tr_i            ; a place on the road?
        ld b,C5_ROAD
        ld e,0
c5o_free:
        ld a,(hl)
        cp #FF
        jr z,c5o_road
        inc hl
        inc e
        djnz c5o_free
        ret                     ; (too many on the road already)
c5o_road:
        ld a,(c5o_b)            ; on his way: to the building
        ld (hl),a
        ld a,(c5o_r)
        ld hl,c5tr_r
        call rv_hl_e
        ld (hl),a
        ld hl,cb_dn             ; (out of the HQ)
        call rv_hl_a
        dec (hl)
        ld a,(c5o_b)            ; as long as the walk from its HQ takes:
        ld hl,RVM_X             ; ~1.5 ticks a cell
        call rv_hl_a
        ld a,(hl)
        call rvh_sub_x
        jr nc,c5o_dx
        neg
c5o_dx:
        ld d,a
        ld a,RVM_MAX
        call rv_hl_a
        ld a,(hl)
        call rvh_sub_y
        jr nc,c5o_dy
        neg
c5o_dy:
        cp d
        jr nc,c5o_far
        ld a,d
c5o_far:
        ld d,a
        srl a
        add a,d
        inc a
        ld hl,c5tr_t
        call rv_hl_e
        ld (hl),a
        ret

; arrived: rank c5o_r into a free slot of c5o_b (back to the HQ if it is gone
; or full)
c5_put:
        ld a,(c5o_b)
        ld hl,RVM_T
        call rv_hl_a
        ld a,(hl)
        and #7F
        jr z,c5p_home
        ld a,(c5o_b)            ; into a free slot
        call c5_x6
        ld e,a
        ld hl,c5_r
        call rv_hl_e
        ld b,GAR_N
c5o_slot:
        ld a,(hl)
        or a
        jr z,c5o_put
        inc hl
        inc e
        djnz c5o_slot
c5p_home:
        ld a,(c5o_r)            ; no room / gone: back to the HQ
        ld hl,cb_dn
        call rv_hl_a
        inc (hl)
        ret
c5o_put:
        ld a,(c5o_r)
        inc a
        ld (hl),a
        ld a,(c5o_r)
        ld hl,cb_hp
        call rv_hl_a
        ld a,(hl)
        ld hl,c5_h
        call rv_hl_e
        ld (hl),a
        ld a,(c5o_b)            ; manned: its flag goes up
        ld hl,RVM_T
        call rv_hl_a
        bit 7,(hl)
        set 7,(hl)
        ret nz
        ld a,(c5o_b)
        jp c5_flag_cell
c5o_b:          db 0
c5o_i:          db 0
c5o_cnt:        db 0
C5_ROAD       equ 8               ; soldiers on the road to its guard huts / towers
c5tr_i:         ds C5_ROAD,#FF    ; to which (RVM index; #FF = a free place)
c5tr_r:         ds C5_ROAD,0      ; his rank
c5tr_t:         ds C5_ROAD,0      ; ticks to go

; every 16 frames: those on the road come a tick nearer; arrived: in
c5_travel:
        ld e,0
c5v_loop:
        ld hl,c5tr_i
        call rv_hl_e
        ld a,(hl)
        cp #FF
        jr z,c5v_next
        ld (c5o_b),a
        ld hl,c5tr_t
        call rv_hl_e
        dec (hl)
        jr nz,c5v_next
        ld hl,c5tr_i            ; there
        call rv_hl_e
        ld (hl),#FF
        ld hl,c5tr_r
        call rv_hl_e
        ld a,(hl)
        ld (c5o_r),a
        push de
        call c5_put
        pop de
c5v_next:
        inc e
        ld a,e
        cp C5_ROAD
        jr nz,c5v_loop
        ret

; A = RVM index -> A = soldiers on the road to it
c5_tcount:
        ld d,a
        ld hl,c5tr_i
        ld b,C5_ROAD
        ld c,0
c5tc_loop:
        ld a,(hl)
        cp d
        jr nz,c5tc_next
        inc c
c5tc_next:
        inc hl
        djnz c5tc_loop
        ld a,c
        ret
c5o_n:          db 0
c5o_r:          db 0

; A = RVM index -> A = soldiers inside
c5_count:
        call c5_x6
        ld hl,c5_r
        call rv_hl_a
        ld b,GAR_N
        ld c,0
c5c_loop:
        ld a,(hl)
        or a
        jr z,c5c_next
        inc c
c5c_next:
        inc hl
        djnz c5c_loop
        ld a,c
        ret

; A = RVM index: redraw its top-right cell (where the flag flies)
c5_flag_cell:
        ld hl,RVM_X
        call rv_hl_a
        ld b,(hl)
        inc b
        ld a,RVM_MAX
        call rv_hl_a
        ld c,(hl)
        jp rv_refresh

; A = RVM index: gone from the rival (its soldiers too); c5_t = its type
c5_gone:
        ld e,a
        ld hl,RVM_T
        call rv_hl_e
        ld a,(hl)
        and #7F
        ld (c5_t),a
        ld (hl),0
        ld a,e
        call c5_x6
        ld hl,c5_r
        call rv_hl_a
        ld b,GAR_N
c5g_clear:
        ld (hl),0
        inc hl
        djnz c5g_clear
        ld hl,c5_rv             ; and from its own list
        call rv_hl_e
        ld e,(hl)
        ld hl,rv_type
        call rv_hl_e
        ld (hl),#FF
        ld hl,rv_timer
        call rv_hl_e
        ld (hl),0
        ret

; the rival's buildings standing on your land now burn down
c5_burn:
        ld a,(rv_n)
        or a
        ret z
        ld b,a
        ld e,0
c5b_loop:
        push bc
        push de
        call c5b_one
        pop de
        pop bc
        inc e
        djnz c5b_loop
        ld hl,draw_view         ; (and the view again)
        ld (fm_target),hl
        jp far_main
c5b_one:                        ; rival building E
        ld a,e
        ld (c5b_e),a
        ld hl,rv_type
        call rv_hl_e
        ld a,(hl)
        or a
        ret z                   ; (its HQ)
        cp #FF
        ret z                   ; (gone already)
        call rv_ro_xy
        push de
        call rv_terrain
        pop de
        ld a,(hl)
        and LAND_OWNER
        cp OWN_YOU
        ret nz
        ld hl,rv_type           ; gone
        call rv_hl_e
        ld (hl),#FF
        ld hl,rv_timer
        call rv_hl_e
        ld (hl),0
        ld a,(rv_site)          ; (a site of its: it can start another)
        cp e
        jr nz,c5b_tiles
        ld a,#FF
        ld (rv_site),a
c5b_tiles:
        call rv_ro_xy           ; its flag off the map, the building on fire
        push bc
        inc b
        inc c
        inc c
        call rv_obj
        ld (hl),0
        pop bc
        call c6b_add
        ld a,(RVM_N)            ; a guard hut / tower: gone from RVM too
        or a
        ret z
        ld b,a
        ld c,0
c5b_rvm:
        ld a,c
        ld hl,c5_rv
        call rv_hl_a
        ld e,a
        ld a,(c5b_e)            ; this building?
        cp e
        jr nz,c5b_rvm_next
        ld a,c
        ld hl,RVM_T
        call rv_hl_a
        ld (hl),0
c5b_rvm_next:
        inc c
        djnz c5b_rvm
        ret
c5b_e:          db 0

; -> A = 1 if you have a finished training ground, else 0 (MILITARY page)
has_tg:
        ld a,(cb_nb)
        or a
        ret z
        ld b,a
        ld c,0
htg_loop:
        ld a,c
        ld hl,bld_state
        call rv_hl_a
        ld a,(hl)
        cp 1
        jr nz,htg_next
        ld a,c
        ld hl,bld_type
        call rv_hl_a
        ld a,(hl)
        cp B_TRAINING
        ld a,1
        ret z
htg_next:
        inc c
        djnz htg_loop
        xor a
        ret

; -> NZ if the rival has a finished training ground
c5_has_tg:
        ld a,(rv_n)
        or a
        ret z
        ld b,a
        ld e,0
c5h_loop:
        ld hl,rv_type
        call rv_hl_e
        ld a,(hl)
        cp B_TRAINING
        jr nz,c5h_next
        ld hl,rv_state
        call rv_hl_e
        ld a,(hl)
        or a
        ret nz
c5h_next:
        inc e
        djnz c5h_loop
        xor a
        ret

; -----------------------------------------------------------------------------
; The fight on the map: the cell left of the target's flag, yours on the
; left half, the rival's on the right (walkers standing still: WS_CHOP)

; E = walker, A = -1 (left) or 1 (right): stand on that side of his cell
c6_stand:
        ld hl,wk_dx
        call rv_hl_e
        ld (hl),a
        ld hl,wk_dy
        call rv_hl_e
        ld (hl),0
        ld hl,wk_sub            ; (2 bytes off the middle: a gap between them)
        call rv_hl_e
        ld (hl),2
        ld hl,wk_state
        call rv_hl_e
        ld (hl),WS_CHOP
        ld a,1
        ld (spr_recalc),a
        ret

; -> HL = the defender-record byte of target ca_tg
c6_drp:
        call ca_frp             ; (cb_dr follows cb_fr, yb_dr yb_fr)
        push hl
        call c9_yours
        pop hl
        ld a,17
        jp z,rv_hl_a
        ld a,MAX_BLD
        jp rv_hl_a

; the target's defender out on the right of the attacker's cell, if not yet
c6_defender:
        call c6_drp
        ld a,(hl)
        cp #FF
        ret nz
        push hl
        ld a,(cur_bld)
        ld (c6_me),a
        ld hl,def_spawn
        ld (fm_target),hl
        call far_main
        ld e,a
        ld a,(c6_me)
        ld (cur_bld),a
        pop hl
        ret c                   ; (no record free: fight unseen)
        ld (hl),e
        ld hl,wk_x              ; in the attacker's cell
        call rv_hl_a
        ld a,(hl)
        ld hl,wk_x
        call rv_hl_e
        ld (hl),a
        ld hl,wk_tx
        call rv_hl_e
        ld (hl),a
        ld a,(cur_bld)
        ld hl,wk_y
        call rv_hl_a
        ld a,(hl)
        ld hl,wk_y
        call rv_hl_e
        ld (hl),a
        ld hl,wk_ty
        call rv_hl_e
        ld (hl),a
        ld a,1
        jp c6_stand
c6_me:          db 0

; the target's defender figure goes (back in, or he fell)
c6_def_in:
        call c6_drp
        ld a,(hl)
        cp #FF
        ret z
        ld (hl),#FF
        ld hl,bld_state
        call rv_hl_a
        ld (hl),2
        ld a,1
        ld (spr_recalc),a
        ret

; A = RVM index -> A = its first garrison slot (index * 6)
c5_x6:
        add a,a
        ld c,a
        add a,a
        add a,c
        ret

; -----------------------------------------------------------------------------
; The rival's roads and flags round a captured building (c7_bx: C = y,
; B = x of its top-left). A = 0: note which road / flag cells are the
; rival's (on its land) in c7_map; A = 1: clear those now on your land.
C7_R        equ 10
c7_bx:          dw 0
c7_mode:        db 0
c7_dx:          db 0
c7_dy:          db 0
c7_map      equ rv_bss                  ; (not in the file: just after it)
c7_scan:
        ld (c7_mode),a
        ld hl,c7_map
        ld (c7_p),hl
        ld a,-C7_R
        ld (c7_dy),a
c7_row:
        ld a,-C7_R
        ld (c7_dx),a
c7_col:
        ld bc,(c7_bx)           ; the cell: middle + dx, dy
        ld a,(c7_dx)
        add a,b
        inc a
        cp MAP_W
        jr nc,c7_next
        ld b,a
        ld a,(c7_dy)
        add a,c
        inc a
        cp MAP_H
        jr nc,c7_next
        ld c,a
        call c7_cell
c7_next:
        ld hl,(c7_p)
        inc hl
        ld (c7_p),hl
        ld hl,c7_dx
        inc (hl)
        ld a,C7_R
        cp (hl)
        jp p,c7_col
        ld hl,c7_dy
        inc (hl)
        ld a,C7_R
        cp (hl)
        jp p,c7_row
        ret
c7_p:           dw 0
c7_cell:                        ; B, C on the map; c7_p its byte in c7_map
        call rv_terrain
        ld a,(hl)
        and LAND_OWNER
        ld e,a                  ; E = the owner
        call rv_obj
        ld a,(c7_mode)
        or a
        jr nz,c7_clear
        ld a,(hl)               ; note: a road or flag on the rival's land?
        sub T_ROAD
        cp 32
        ld a,0
        jr nc,c7_note
        ld a,e
        cp OWN_RIVAL
        ld a,0
        jr nz,c7_note
        inc a
c7_note:
        ld de,(c7_p)
        ld (de),a
        ret
c7_clear:                       ; noted, and now yours: gone
        ld a,e
        cp OWN_YOU
        ret nz
        push hl
        ld hl,(c7_p)
        ld a,(hl)
        pop hl
        or a
        ret z
        ld (hl),0
        ; (the roads next to it no longer lead into it: no stubs left)
        dec c                   ; above: its link down
        ld d,4
        call c7_unlink
        inc c
        inc b                   ; right: its link left
        ld d,8
        call c7_unlink
        dec b
        inc c                   ; below: its link up
        ld d,1
        call c7_unlink
        dec c
        dec b                   ; left: its link right
        ld d,2
        call c7_unlink
        inc b
        ret
; B, C = a cell, D = a link bit: if it holds a road or flag, that link goes
c7_unlink:
        ld a,b
        cp MAP_W
        ret nc
        ld a,c
        cp MAP_H
        ret nc
        call rv_obj
        ld a,(hl)
        sub T_ROAD
        cp 32
        ret nc
        ld a,d
        cpl
        and (hl)
        ld (hl),a
        ret

; From military_claims (your land grows round B, C, the middle of a guard
; hut / tower): note the rival's roads and flags round it ...
c7_mark:
        dec b
        dec c
        ld (c7_bx),bc
        xor a
        jp c7_scan
; ... and once the land is shared: those now yours go, its buildings burn
c7_after:
        ld a,1
        call c7_scan
        call ct_prune           ; (land cut off from its buildings: nobody's)
        jp c5_burn

; =============================================================================
; The fight, walker by walker (c8_walker: every attacker and defender, each
; worker tick). wk_state: WS_OUT walking, WS_BACK waiting near the target,
; WS_CHOP in a fight position, WS_WAIT fallen, C8_GONE_ST off the map.
C8_GONE_ST     equ 5
C8_LIE      equ 12                  ; ticks a fallen soldier lies there
C8_GIVEUP   equ 80                  ; ticks a defender waits for the next

; B, C = the fight cell -> D, E = a spot near it to wait on
c8_spot:
        push bc
        call cb_rand
        and 7
        add a,a
        ld hl,c8_spots
        call rv_hl_a
        pop bc
        ld a,(c8_side)          ; the rival's wait right of the flag
        or a
        ld a,b
        jr z,c8s_left
        inc a
        sub (hl)
        jr c8s_x
c8s_left:
        add a,(hl)
c8s_x:
        ld d,a
        inc hl
        ld a,c
        add a,(hl)
        ld e,a
        ret
c8_spots:       db -1,0, -2,0, -1,1, -2,1, -1,-1, -2,-1, -3,0, -2,2
c8_side:        db 0                ; whose spot (0 yours: left)

; ca_tg -> B, C = its fight cell (left of its flag)
c8_cell:
        call c9_yours
        jr z,c8c_rival
        ld e,a
        ld hl,bld_x
        call rv_hl_e
        ld b,(hl)
        ld hl,bld_y
        call rv_hl_e
        ld a,(hl)
        add a,2
        ld c,a
        ret
c8c_rival:
        ld a,(ca_tg)
        cp TG_HQ
        jr nz,c8c_mil
        ld bc,(rhq_y)
        inc c
        inc c
        ret
c8c_mil:
        ld hl,RVM_X
        call rv_hl_a
        ld b,(hl)
        ld a,RVM_MAX
        call rv_hl_a
        ld a,(hl)
        add a,2
        ld c,a
        ret

; E = a walker -> A = his side: 0 yours, 1 the rival's (Z yours)
c8_kind:
        ld hl,bld_input
        call rv_hl_e
        ld a,(hl)
        cp WALK_DEFEND
        jr z,c8k_rival
        cp WALK_RATT
        jr z,c8k_rival
        xor a
        ret
c8k_rival:
        ld a,1
        or a
        ret
; E = a walker -> Z if he is attacking (else defending)
c8_role:
        ld hl,bld_input
        call rv_hl_e
        ld a,(hl)
        cp WALK_ATTACK
        ret z
        cp WALK_RATT
        ret
; E = a walker -> A = the way he stands off the middle: -1 yours, 1 theirs
c8_dir:
        call c8_kind
        ld a,#FF
        ret z
        ld a,1
        ret

c8_walker:
        ld a,(cur_bld)
        ld e,a
        ld hl,bld_flag          ; his target
        call rv_hl_e
        ld a,(hl)
        ld (ca_tg),a
        ld hl,wk_state
        call rv_hl_e
        ld a,(hl)
        cp WS_WAIT
        jp z,c8_fallen
        cp C8_GONE_ST
        jp z,c8_zoom
        ld d,a
        ld a,(att_won)          ; all over: everyone goes
        or a
        jp nz,cb_free
        ld a,d
        cp WS_OUT
        jr z,c8_walk
        call c8_role
        jp nz,c8_def_stand
        ld a,d
        cp WS_CHOP
        jp z,c8_fight
        jp c8_wait              ; (WS_BACK)

; walking: on, and what to do once there
c8_walk:
        ld hl,step_walker
        ld (fm_target),hl
        call far_main
        ret nc
        ld a,(cur_bld)
        ld e,a
        call c8_role
        jr z,c8w_att
        call c8_dir             ; a defender: into his place
        call c6_stand
        jp c8_settle
c8w_att:
        call c8_gone            ; the target gone: back home
        jp z,ca_home
        call c8_cell            ; at the fight cell: into the left place
        ld a,(cur_bld)
        ld e,a
        ld hl,wk_x
        call rv_hl_e
        ld a,(hl)
        cp b
        jr nz,c8w_wait
        ld hl,wk_y
        call rv_hl_e
        ld a,(hl)
        cp c
        jr nz,c8w_wait
        call c8_dir
        call c6_stand
        jp c8_settle
c8w_wait:
        ld hl,wk_state          ; else wait about here
        call rv_hl_e
        ld (hl),WS_BACK
        ret

; A = a record (#FF none), D = the kind it should be -> NZ if it is still a
; walker of that kind for target ca_tg (A = his wk_state), Z if not
c8_busy:
        cp #FF
        jr z,c8b_no
        ld e,a
        ld hl,bld_state
        call rv_hl_e
        ld a,(hl)
        cp ST_WALK
        jr nz,c8b_no
        ld hl,bld_input
        call rv_hl_e
        ld a,(hl)
        cp d
        jr nz,c8b_no
        ld hl,bld_flag
        call rv_hl_e
        ld a,(ca_tg)
        cp (hl)
        jr nz,c8b_no
        ld hl,wk_state
        call rv_hl_e
        ld a,(hl)
        cp WS_BACK              ; (only waiting about: not busy there)
        jr z,c8b_no
        or #80                  ; (NZ)
        and #7F
        ret
c8b_no:
        xor a
        ret

; -> Z if target ca_tg is gone (taken / burnt)
c8_gone:
        call c9_yours
        jr z,c8g_rival
        or a
        jr z,c8g_no             ; (your HQ)
        ld e,a
        ld hl,bld_state
        call rv_hl_e
        ld a,(hl)
        cp 1
        jr nz,c8g_yes           ; (not a finished building any more)
        ld hl,bld_type
        call rv_hl_e
        ld a,(hl)
        cp B_GUARD
        jr z,c8g_no
        cp B_TOWER
        jr z,c8g_no
c8g_yes:
        xor a                   ; (Z: gone)
        ret
c8g_rival:
        ld a,(ca_tg)
        cp TG_HQ
        jr z,c8g_no
        ld hl,RVM_T
        call rv_hl_a
        ld a,(hl)
        or a
        ret
c8g_no:
        or a                    ; (NZ: TG_HQ is not 0)
        ret

; waiting near the target: step up if the fight place is free, else now and
; then wander to another spot
c8_wait:
        call c8_gone
        jp z,ca_home
        call ca_def             ; nobody left in it: take it now
        jp c,ca_none
        call c9_akind
        ld d,a
        call ca_frp
        ld a,(cur_bld)          ; (marked as the front one already: go)
        cp (hl)
        jr z,c8wt_me
        push hl                 ; is the place taken (someone walking up,
        ld a,(hl)               ; fighting, or fallen there and not yet
        call c8_busy            ; carried off)?
        pop hl
        jr nz,c8wt_mill
c8wt_me:
        ld a,(cur_bld)          ; my turn: up to the left place
        ld (hl),a
        call c8_cell
        jr c8_go
c8wt_mill:
        call cb_rand
        and 31
        ret nz
        ld a,(cur_bld)
        ld e,a
        call c8_kind
        ld (c8_side),a
        call c8_cell
        call c8_spot
        ld b,d
        ld c,e
c8_go:                          ; walk cur_bld to B, C
        ld a,(cur_bld)
        ld e,a
        ld hl,wk_tx
        call rv_hl_e
        ld (hl),b
        ld hl,wk_ty
        call rv_hl_e
        ld (hl),c
        ld hl,wk_sub
        call rv_hl_e
        ld (hl),0
        ld hl,wk_state
        call rv_hl_e
        ld (hl),WS_OUT
        ret

; in the left place: fight the defender once he is in his place
c8_fight:
        call c8_gone
        jp z,ca_home
        ld a,(frame_count)      ; a blow every 32 frames (0.64 s)
        and 31
        ret nz
        call ca_def             ; anyone left to defend it?
        jp c,ca_none
        call c9_dkind
        ld d,a
        call c6_drp             ; his defender: out of the building first
        push hl
        ld a,(hl)
        call c8_busy
        pop hl
        jp z,c8_def_out         ; (none there: one comes out)
        cp WS_CHOP
        ret nz                  ; (walking out, or the last one still lying)
        call c8_stp             ; (a face-off first, so it can be seen)
        ld a,(hl)
        or a
        jr z,c8f_go
        dec (hl)
        ret
c8f_go:
        ld hl,sfx_clang         ; swords clash
        call play_sfx
        call cb_rand            ; half are parried (the same for both: it
        and 1                   ; only makes a fight last longer to watch)
        ret z
        ld a,(cur_bld)          ; morale: the attacker's (D), the
        ld hl,wk_timer          ; defender's (E), yours + 1 a gold bar
        call rv_hl_a            ; in your store (50 at most)
        ld d,(hl)
        ld e,DEF_MORALE
        ld a,(stock+G_GOLDBAR)
        cp 50
        jr c,c8f_gold
        ld a,50
c8f_gold:
        ld c,a
        ld a,(game_level)       ; the rival: a bonus by the game level
        ld hl,c12_rival
        call rv_hl_a
        ld l,(hl)
        call c9_yours
        jr nz,c8f_ydef
        ld a,d                  ; (yours attacking, the rival defending)
        add a,c
        ld d,a
        ld a,e
        add a,l
        ld e,a
        jr c8f_mor
c8f_ydef:
        ld a,e                  ; (yours defending, the rival attacking)
        add a,c
        ld e,a
        ld a,d
        add a,l
        ld d,a
c8f_mor:
        srl d                   ; (both halved: the sum stays below 256)
        srl e
        ld a,d
        ld (c9_am),a
        add a,e                 ; who is hit?
        ld b,a
c8f_rand:
        call cb_rand
        cp b
        jr nc,c8f_rand
        ld hl,c9_am
        cp (hl)
        jr nc,c8f_att_hit
        ld a,(cur_bld)          ; the defender is hit
        ld hl,wk_carry
        call rv_hl_a
        ld a,(hl)
        dec a
        call cb_blow
        ld b,a
        ld hl,(ca_hp)
        ld a,(hl)
        sub b
        jr z,c8f_def_dies
        jr c,c8f_def_dies
        ld (hl),a
        ret
c8f_def_dies:
        ld (hl),0
        call c6_drp             ; he falls (and keeps the place till gone)
        ld a,(hl)
        ld e,a
        call c8_fall
        call ca_kill
        call c9_yours
        ld hl,cbt_won_one
        jp z,cb_msg
        ld hl,cbt_def_lost
        jp cb_msg
c8f_att_hit:
        ld a,(ca_dr)            ; the attacker is hit
        call cb_blow
        ld b,a
        ld a,(cur_bld)
        ld hl,wk_idle
        call rv_hl_a
        ld a,(hl)
        sub b
        jr z,c8f_att_dies
        jr c,c8f_att_dies
        ld (hl),a
        ret
c8f_att_dies:
        ld a,(cur_bld)          ; he falls (and keeps the place till gone)
        ld e,a
        call c8_fall
        call c9_yours
        ld hl,cbt_lost_one
        jp z,cb_msg
        ld hl,cbt_def_won
        jp cb_msg

; a defender walks out of the building's flag to the right place
c8_def_out:
        push hl
        call c9_dkind
        ld (att_kind),a
        ld a,(cur_bld)
        ld (c6_me),a
        ld hl,def_spawn
        ld (fm_target),hl
        call far_main
        ld e,a
        ld a,(c6_me)
        ld (cur_bld),a
        pop hl
        ret c
        ld (hl),e
        ld hl,bld_flag          ; his target
        call rv_hl_e
        ld a,(ca_tg)
        ld (hl),a
        call c8_cell            ; from the flag (right of the fight cell)
        ld hl,wk_x
        call rv_hl_e
        ld a,b
        inc a
        ld (hl),a
        ld hl,wk_y
        call rv_hl_e
        ld (hl),c
        ld hl,wk_dx
        call rv_hl_e
        ld (hl),0
        ld hl,wk_dy
        call rv_hl_e
        ld (hl),0
        ld hl,wk_timer
        call rv_hl_e
        ld (hl),0
        ld a,(cur_bld)
        push af
        ld a,e
        ld (cur_bld),a
        call c8_go              ; to the fight cell
        pop af
        ld (cur_bld),a
        ld a,1
        ld (spr_recalc),a
        ret

; a defender in his place: if nobody comes to fight him for a while, back in
c8_def_stand:
        call c9_akind
        ld d,a
        call ca_frp             ; an attacker walking up or fighting?
        ld a,(hl)
        call c8_busy
        jr z,c8d_none
        cp WS_WAIT              ; (fallen ones don't count)
        jr c,c8d_busy
c8d_none:
        ld a,(cur_bld)
        ld e,a
        ld hl,wk_timer
        call rv_hl_e
        jr c8d_alone
c8d_busy:
        ld a,(cur_bld)
        ld e,a
        ld hl,wk_timer
        call rv_hl_e
        ld (hl),0
        ret
        ld (hl),0
        ret
c8d_alone:
        inc (hl)
        ld a,(hl)
        cp C8_GIVEUP
        ret c
        call c6_drp
        ld (hl),#FF
        jp cb_free

; E = a walker: he falls (lies there, then is carried off)
c8_fall:
        ld hl,wk_state
        call rv_hl_e
        ld (hl),WS_WAIT
        ld hl,wk_timer
        call rv_hl_e
        ld (hl),C8_LIE
        ld a,1
        ld (spr_recalc),a
        ret

; fallen: lie a while, then off the map
c8_fallen:
        ld hl,wk_timer
        call rv_hl_e
        dec (hl)
        ret nz
        ld (hl),16              ; (off the screen within 16 cells)
        ld hl,wk_state
        call rv_hl_e
        ld (hl),C8_GONE_ST
        ret

; zooming off: a cell a tick, yours to the left, the rival's to the right
c8_zoom:
        ld hl,wk_x
        call rv_hl_e
        push hl
        call c8_kind
        pop hl
        jr nz,c8z_right
        dec (hl)
        jr c8z_moved
c8z_right:
        inc (hl)
c8z_moved:
        ld a,1
        ld (spr_recalc),a
        ld a,(hl)
        or a
        jp z,cb_free
        push af
        ld hl,wk_timer
        call rv_hl_e
        dec (hl)
        pop bc                  ; (B = his x)
        jp z,cb_free
        ld a,b
        cp MAP_W-1
        jp nc,cb_free
        ret

; cur_bld (an attacker or defender) -> A = his picture
c8_sprite:
        ld a,(cur_bld)
        ld e,a
        call c8_kind
        ld c,a                  ; C = 0 yours, 1 the rival's
        ld hl,wk_state
        call rv_hl_e
        ld a,(hl)
        cp WS_WAIT
        jr z,c8s_dead
        cp C8_GONE_ST
        jr z,c8s_dead
        cp WS_CHOP
        jr z,c8s_fight
        ld a,c                  ; walking / waiting
        or a
        ld a,SPR_KNIGHT
        ret z
        ld a,SPR_FIGHT+2
        ret
c8s_dead:
        ld a,SPR_DEAD
        add a,c
        ret
c8s_fight:
        ld a,c
        add a,a
        add a,SPR_FIGHT
        ld c,a
        ld a,(frame_count)
        and 8
        ld a,c
        ret z
        inc a
        ret

; =============================================================================
; Rival step 6: it attacks you

c9_am:          db 0
c9_slot:        dw 0
c9_think:       db 90               ; ticks to its next look
c9_tgt:         db 0
c9_best:        db 0
c9_need:        db 0
c9_n:           db 0
c9_i:           db 0
c9_d:           db 0
c9_rvi:         db 0

; A = morale: into the attacker just made (cur_bld)
c9_morale_in:
        push af
        ld a,(cur_bld)
        ld hl,wk_timer
        call rv_hl_a
        pop af
        ld (hl),a
        or a                    ; (carry clear)
        ret

; your building ca_tg & #7F: its best defender (see ca_def)
cd_yours:
        or a
        jr nz,cdy_bld
        ld hl,rank_best         ; your HQ: its best soldier
        ld (fm_target),hl
        call far_main
        ret c
        ld (ca_dr),a
        ld hl,yb_hqhp
        ld (ca_hp),hl
        ld a,(hl)
        or a
        ret nz
        ld a,(ca_dr)
        ld hl,cb_hp
        call rv_hl_a
        ld a,(hl)
        ld (yb_hqhp),a
        or a
        ret
cdy_bld:
        ld hl,wk_x              ; its slots: the best rank
        call rv_hl_a
        ld de,MAX_BLD
        ld b,GAR_N
        ld c,0
cdy_loop:
        ld a,(hl)
        cp 6                    ; (a real rank + 1 is 1-5: anything else
        jr c,cdy_ok             ; left in the slot is cleared)
        ld (hl),0
        xor a
cdy_ok:
        cp c
        jr c,cdy_next
        jr z,cdy_next
        ld c,a
        ld (c9_slot),hl
cdy_next:
        add hl,de
        djnz cdy_loop
        ld a,c
        or a
        scf
        ret z
        dec a
        ld (ca_dr),a
        ld hl,(c9_slot)
        ld de,GAR_N*MAX_BLD
        add hl,de
        ld (ca_hp),hl
        or a
        ret

; your building's front defender has fallen
ck_yours:
        or a
        jr nz,cky_bld
        xor a                   ; your HQ: one fewer there
        ld (yb_hqhp),a
        ld hl,rank_take
        ld (fm_target),hl
        jp far_main
cky_bld:
        ld hl,(c9_slot)
        ld (hl),0
        ret

; your building ca_tg & #7F has nobody left: the rival takes it (your HQ:
; you have lost)
c9_lost:
        or a
        jr nz,c9l_bld
        ld a,2
        ld (att_won),a
        call cb_free
        ld hl,cbt_lose
        jp cb_msg
c9l_bld:
        ld (c9_i),a
        call ca_frp
        ld (hl),#FF
        ld a,(c9_i)
        ld e,a
        ld hl,bld_type
        call rv_hl_e
        ld a,(hl)
        ld (c5_t),a
        ld hl,bld_x
        call rv_hl_e
        ld a,(hl)
        ld (rv_bx),a
        ld hl,bld_y
        call rv_hl_e
        ld a,(hl)
        ld (rv_by),a
        ld a,(cur_bld)          ; the winner
        ld e,a
        ld hl,wk_carry
        call rv_hl_e
        ld a,(hl)
        ld (ct_r),a
        ld hl,wk_idle
        call rv_hl_e
        ld a,(hl)
        ld (ct_h),a
        call cb_free
        ld a,(c9_i)             ; gone from your lists
        ld c,a
        ld hl,lose_bld
        ld (fm_target),hl
        call far_main
        ld a,(rv_n)             ; into the rival's
        cp RV_MAX
        ret nc
        ld (c9_rvi),a
        ld e,a
        ld hl,rv_type
        call rv_hl_e
        ld a,(c5_t)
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
        ld (hl),1
        ld hl,rv_timer
        call rv_hl_e
        ld (hl),0
        ld hl,rv_n
        inc (hl)
        ld a,(rv_bx)            ; its tiles again, and its flag
        ld b,a
        ld a,(rv_by)
        ld c,a
        ld a,(c5_t)
        ld hl,rv_tile
        call rv_hl_a
        ld d,(hl)
        call rv_put_tiles
        ld a,(rv_bx)
        ld b,a
        inc b
        ld a,(rv_by)
        ld c,a
        inc c
        inc c
        call rv_obj
        ld (hl),T_FLAG+1
        ld a,(RVM_N)            ; its guard huts / towers, with the winner in
        cp RVM_MAX
        ret nc
        ld (c9_i),a
        ld hl,RVM_X
        call rv_hl_a
        ld a,(rv_bx)
        ld (hl),a
        ld a,(c9_i)
        ld hl,RVM_Y
        call rv_hl_a
        ld a,(rv_by)
        ld (hl),a
        ld a,(c9_i)
        ld hl,RVM_T
        call rv_hl_a
        ld a,(c5_t)
        or #80
        ld (hl),a
        ld a,(c9_i)
        ld hl,c5_rv
        call rv_hl_a
        ld a,(c9_rvi)
        ld (hl),a
        ld a,(c9_i)
        call c5_x6
        ld e,a
        ld hl,c5_r
        call rv_hl_e
        ld b,GAR_N
c9l_clr:
        ld (hl),0
        inc hl
        djnz c9l_clr
        ld hl,c5_r
        call rv_hl_e
        ld a,(ct_r)
        ld (hl),a
        ld hl,c5_h
        call rv_hl_e
        ld a,(ct_h)
        ld (hl),a
        ld hl,RVM_N
        inc (hl)
        ld a,(rv_bx)            ; its land
        ld b,a
        ld a,(rv_by)
        ld c,a
        call c11_rival_in       ; (the rest of its attack moves in too)
        ld a,(rv_bx)
        ld b,a
        ld a,(rv_by)
        ld c,a
        ld a,(c5_t)
        ld hl,rv_mil_claim
        ld (fm_target),hl
        call far_main
        jp c9_burn_yours

; your ordinary buildings, sites and flags (with their roads) now on the
; rival's land burn down (your guard huts / towers keep their ground)
c9_burn_yours:
        call ct_prune           ; (land cut off from its buildings: nobody's)
        ld a,(cb_nb)
        cp 2
        jr c,c9by_flags
        dec a
        ld b,a
        ld c,1                  ; (not your HQ, record 0)
c9by_loop:
        push bc
        call c9by_one
        pop bc
        inc c
        djnz c9by_loop
c9by_flags:
        ld a,(cb_nf)
        cp 2
        ret c
        dec a
        ld b,a
        ld c,1                  ; (not the HQ's flag, 0)
c9bf_loop:
        push bc
        call c9bf_one
        pop bc
        inc c
        djnz c9bf_loop
        ret
c9by_one:                       ; building C
        ld a,c
        ld hl,bld_state
        call rv_hl_a
        ld a,(hl)
        cp 2
        ret nc                  ; (gone, a walker or a geologist)
        ld a,c
        ld hl,bld_type
        call rv_hl_a
        ld a,(hl)
        cp B_GUARD
        ret z
        cp B_TOWER
        ret z
        call c9_owner_bld
        cp OWN_RIVAL
        ret nz
        push bc                 ; (where it stands: the fire goes there)
        ld a,c
        ld hl,bld_x
        call rv_hl_a
        ld b,(hl)
        ld a,c
        ld hl,bld_y
        call rv_hl_a
        ld a,(hl)
        pop de
        push bc
        ld c,a
        ld (c6b_xy),bc
        pop bc
        ld c,e
        ld hl,burn_bld
        ld (fm_target),hl
        call far_main
        ld bc,(c6b_xy)
        jp c6b_add
c9_owner_bld:                   ; building C -> A = who owns its ground
        push bc                 ; (BC kept)
        ld a,c
        ld hl,bld_x
        call rv_hl_a
        ld b,(hl)
        ld a,c
        ld hl,bld_y
        call rv_hl_a
        ld c,(hl)
        call c9_owner
        pop bc
        ret
c9bf_one:                       ; flag C
        ld a,c
        ld hl,flag_x
        call rv_hl_a
        ld a,(hl)
        cp #F0
        ret z                   ; (removed)
        ld b,a
        ld a,c
        ld hl,flag_y
        call rv_hl_a
        ld a,(hl)
        push bc
        ld c,a
        call c9_owner
        pop bc
        cp OWN_RIVAL
        ret nz
        ld a,(cb_nb)            ; one of your buildings still uses it?
        or a
        jr z,c9bf_go
        ld b,a
        ld e,0
c9bf_use:
        ld hl,bld_state
        call rv_hl_e
        ld a,(hl)
        cp 2
        jr nc,c9bf_unext
        ld hl,bld_flag
        call rv_hl_e
        ld a,(hl)
        cp c
        ret z
c9bf_unext:
        inc e
        djnz c9bf_use
c9bf_go:
        ld a,c
        ld hl,burn_flag
        ld (fm_target),hl
        jp far_main
c9_owner:                       ; B, C -> A = who owns the cell
        call rv_terrain
        ld a,(hl)
        and LAND_OWNER
        ret

; -----------------------------------------------------------------------------
; every 16 frames (rival_tick): now and then it looks for one of your
; buildings to attack
c9_tick:
        ld hl,c9_think
        dec (hl)
        ret nz
        ld (hl),90              ; (~30 s)
        call c9_target          ; -> c9_tgt, c9_d; carry if none in reach
        ret c
        call c9_avail           ; how many it can spare in reach
        ld hl,c9_need
        cp (hl)
        ret c
        ld a,(c9_need)          ; send one more than it thinks it needs
        inc a
        ld (c9_n),a
        ld a,(c9_tgt)           ; the attack
        or #80
        ld (att_tg),a
        ld (ca_tg),a
        ld a,WALK_RATT
        ld (att_kind),a
        ld a,(c9_d)             ; morale: 100 - 5 a cell beyond 6
        sub 6
        jr nc,c9t_far
        xor a
c9t_far:
        cp 11
        jr c,c9t_ok
        ld a,10
c9t_ok:
        ld b,a
        add a,a
        add a,a
        add a,b
        ld b,a
        ld a,100
        sub b
        ld (c9_am),a
c9t_send:
        call c9_send_one
        jr c,c9t_sent
        ld hl,c9_n
        dec (hl)
        jr nz,c9t_send
c9t_sent:
        ld hl,c9_think          ; (a longer wait after an attack)
        ld (hl),150
        ld hl,cbt_attack
        jp cb_msg

; -> c9_tgt = the nearest of your HQ / manned guard huts and towers within
; ATT_REACH of a manned one of the rival's, c9_d its distance, c9_need how
; many it thinks it needs; carry if none
c9_target:
        ld a,#FF
        ld (c9_best),a
        ld a,(cb_nb)
        or a
        scf
        ret z
        ld b,a
        ld c,0
c9tg_loop:
        push bc
        call c9_cand
        pop bc
        inc c
        djnz c9tg_loop
        ld a,(c9_best)
        cp #FF
        scf
        ret z
        or a
        ret
c9_cand:                        ; your building C: a nearer target?
        ld a,c
        ld hl,bld_state
        call rv_hl_a
        ld a,(hl)
        cp 1
        ret nz
        ld a,c
        ld hl,bld_type
        call rv_hl_a
        ld a,(hl)
        ld d,6                  ; (your HQ: 6)
        or a
        jr z,c9c_ok
        ld d,3
        cp B_GUARD
        jr z,c9c_mil
        ld d,5
        cp B_TOWER
        ret nz
c9c_mil:
        ld a,c                  ; (only once it is manned)
        ld hl,wk_state
        call rv_hl_a
        ld a,(hl)
        cp MIL_GUARDED
        ret nz
c9c_ok:
        push de
        call c9_near            ; -> A = to its nearest manned one
        pop de
        cp ATT_REACH+1
        ret nc
        ld hl,c9_best
        ld e,a
        ld a,(hl)
        cp #FF
        jr z,c9c_take
        ld a,(c9_d)
        cp e
        ret c
        ret z
c9c_take:
        ld a,c
        ld (hl),a
        ld (c9_tgt),a
        ld a,e
        ld (c9_d),a
        ld a,d
        ld (c9_need),a
        ret

; your building C -> A = its distance to the nearest manned rival guard hut
; / tower (255 if none); BC kept
c9_near:
        ld a,c
        ld hl,bld_x
        call rv_hl_a
        ld d,(hl)
        ld a,c
        ld hl,bld_y
        call rv_hl_a
        ld e,(hl)
        ld a,255
        ld (c9n_min),a
        ld a,(RVM_N)
        or a
        jr z,c9n_done
        push bc
        ld b,a
        ld c,0
c9n_loop:
        ld a,c
        ld hl,RVM_T
        call rv_hl_a
        bit 7,(hl)
        jr z,c9n_next
        ld a,c
        ld hl,RVM_X
        call rv_hl_a
        ld a,(hl)
        sub d
        jr nc,c9n_xp
        neg
c9n_xp:
        ld (c9n_dx),a
        ld a,c
        ld hl,RVM_Y
        call rv_hl_a
        ld a,(hl)
        sub e
        jr nc,c9n_yp
        neg
c9n_yp:
        ld hl,c9n_dx
        cp (hl)
        jr nc,c9n_big
        ld a,(hl)
c9n_big:
        ld hl,c9n_min
        cp (hl)
        jr nc,c9n_next
        ld (hl),a
c9n_next:
        inc c
        djnz c9n_loop
        pop bc
c9n_done:
        ld a,(c9n_min)
        ret
c9n_min:        db 0
c9n_dx:         db 0

; -> A = soldiers the rival can spare (one stays in each) from its manned
; guard huts / towers within ATT_REACH of your building c9_tgt
c9_avail:
        xor a
        ld (c9_i),a             ; (the sum)
        ld a,(RVM_N)
        or a
        ret z
        ld b,a
        ld c,0
c9a_loop:
        push bc
        call c9_spare
        ld hl,c9_i
        add a,(hl)
        ld (hl),a
        pop bc
        inc c
        djnz c9a_loop
        ld a,(c9_i)
        ret

; RVM C -> A = soldiers it can spare for c9_tgt (0 if out of reach); BC kept
c9_spare:
        ld a,c
        ld hl,RVM_T
        call rv_hl_a
        bit 7,(hl)
        jr z,c9s_none
        ld a,(c9_tgt)
        ld e,a
        ld hl,bld_x
        call rv_hl_e
        ld d,(hl)
        ld hl,bld_y
        call rv_hl_e
        ld e,(hl)
        ld a,c
        ld hl,RVM_X
        call rv_hl_a
        ld a,(hl)
        sub d
        jr nc,c9s_xp
        neg
c9s_xp:
        cp ATT_REACH+1
        jr nc,c9s_none
        ld a,c
        ld hl,RVM_Y
        call rv_hl_a
        ld a,(hl)
        sub e
        jr nc,c9s_yp
        neg
c9s_yp:
        cp ATT_REACH+1
        jr nc,c9s_none
        push bc
        ld a,c
        call c5_count
        pop bc
        or a
        ret z
        dec a
        ret
c9s_none:
        xor a
        ret

; one soldier from the rival's nearest building with one to spare -> carry
; if none could go
c9_send_one:
        ld a,#FF
        ld (c9_i),a             ; (the one it comes from)
        ld a,(RVM_N)
        or a
        scf
        ret z
        ld b,a
        ld c,0
c9o_loop:
        push bc
        call c9_spare
        pop bc
        or a
        jr z,c9o_next
        ld a,c
        ld (c9_i),a
        jr c9o_have             ; (the first in reach will do)
c9o_next:
        inc c
        djnz c9o_loop
        scf
        ret
c9o_have:
        ld a,(c9_i)             ; its best soldier comes out
        call c5_x6
        ld e,a
        ld hl,c5_r
        call rv_hl_e
        ld b,GAR_N
        ld c,0
        ld d,e
c9o_best:
        ld a,(hl)
        cp c
        jr c,c9o_bn
        jr z,c9o_bn
        ld c,a
        ld d,e
c9o_bn:
        inc hl
        inc e
        djnz c9o_best
        ld e,d
        ld hl,c5_r
        call rv_hl_e
        ld a,(hl)
        ld (ct_r),a
        ld (hl),0
        ld hl,c5_h
        call rv_hl_e
        ld a,(hl)
        ld (ct_h),a
        ld a,(c9_tgt)           ; his wait spot: right of your building's flag
        or #80
        ld (ca_tg),a
        call c8_cell
        ld a,1
        ld (c8_side),a
        call c8_spot
        ld a,(cur_bld)
        push af
        ld a,(ct_r)
        ld b,a
        ld a,(ct_h)
        ld c,a
        xor a
        ld hl,att_spawn
        ld (fm_target),hl
        call far_main
        jr c,c9o_fail
        ld a,(cur_bld)          ; from its building's flag
        ld e,a
        ld a,(c9_i)
        ld hl,RVM_X
        call rv_hl_a
        ld a,(hl)
        inc a
        ld hl,wk_x
        call rv_hl_e
        ld (hl),a
        ld a,(c9_i)
        ld hl,RVM_Y
        call rv_hl_a
        ld a,(hl)
        add a,2
        ld hl,wk_y
        call rv_hl_e
        ld (hl),a
        ld a,(c9_am)
        ld hl,wk_timer
        call rv_hl_e
        ld (hl),a
        pop af
        ld (cur_bld),a
        or a
        ret
c9o_fail:
        pop af
        ld (cur_bld),a
        scf
        ret

; C = a guard hut / tower of yours -> A = soldiers walking out to it (BC kept)
c9_coming:
        push bc
        push de
        ld d,c
        ld e,0
        ld a,(cb_nb)
        or a
        jr z,c9cm_done
        ld b,a
        ld c,0
c9cm_loop:
        ld a,c
        ld hl,bld_state
        call rv_hl_a
        ld a,(hl)
        cp ST_WALK
        jr nz,c9cm_next
        ld a,c
        ld hl,bld_input
        call rv_hl_a
        ld a,(hl)
        cp WALK_KNIGHT
        jr nz,c9cm_next
        ld a,c
        ld hl,bld_flag
        call rv_hl_a
        ld a,(hl)
        cp d
        jr nz,c9cm_next
        inc e
c9cm_next:
        inc c
        djnz c9cm_loop
c9cm_done:
        ld a,e
        pop de
        pop bc
        ret

; -----------------------------------------------------------------------------
; Buildings burning: flames for ~5 s, then smoking ruins for ~20 s, then the
; ground is clear (the cells are taken meanwhile, so nothing is built there)
C6B_N       equ 8
C6B_TIME       equ 80                  ; rival ticks (0.32 s): 20 of flames, 60 of ruins
c6b_x:          ds C6B_N,0
c6b_y:          ds C6B_N,0
c6b_t:          ds C6B_N,0          ; 0 = a free place in the list
c6b_xy:         dw 0
c6b_tiles:      db T_FIRE, T_FIRE+1, T_FIRE+2, T_FIRE+3     ; flames
                db T_FIRE+4, T_FIRE+5, T_FIRE+2, T_FIRE+3   ; (the other frame)
                db 0, 0, T_RUINS, T_RUINS+1                 ; ruins
                db 0, 0, 0, 0                               ; clear ground

; B, C = a building's top-left: it burns
c6b_add:
        ld hl,c6b_t
        ld e,0
c6ba_find:
        ld a,(hl)
        or a
        jr z,c6ba_here
        inc hl
        inc e
        ld a,e
        cp C6B_N
        jr nz,c6ba_find
        ld d,3                  ; (no room in the list: just gone)
        jp c6b_put
c6ba_here:
        ld (hl),C6B_TIME
        ld hl,c6b_x
        call rv_hl_e
        ld (hl),b
        ld hl,c6b_y
        call rv_hl_e
        ld (hl),c
        ld d,0
        jp c6b_put

; every 16 frames (rival_tick): the fires and ruins go on
c6b_tick:
        ld e,0
c6bt_loop:
        ld hl,c6b_t
        call rv_hl_e
        ld a,(hl)
        or a
        jr z,c6bt_next
        dec (hl)
        ld a,(hl)
        ld d,3                  ; burnt out: clear ground
        or a
        jr z,c6bt_put
        ld d,2
        cp C6B_TIME-20
        jr z,c6bt_put           ; (now ruins)
        jr c,c6bt_next          ; (ruins: nothing changes)
        ld d,0                  ; flames: the two frames in turn
        and 1
        jr z,c6bt_put
        inc d
c6bt_put:
        ld hl,c6b_x
        call rv_hl_e
        ld b,(hl)
        ld hl,c6b_y
        call rv_hl_e
        ld c,(hl)
        push de
        call c6b_put
        pop de
c6bt_next:
        inc e
        ld a,e
        cp C6B_N
        jr nz,c6bt_loop
        ret

; B, C = top-left, D = 0 / 1 flames, 2 ruins, 3 clear ground: the 2x2, redrawn
c6b_put:
        ld a,d
        add a,a
        add a,a
        ld hl,c6b_tiles
        call rv_hl_a
        ex de,hl                ; DE = its 4 tiles
        call rv_obj
        ld a,(de)
        ld (hl),a
        inc de
        inc hl
        ld a,(de)
        ld (hl),a
        inc de
        push de
        ld de,MAP_W-1
        add hl,de
        pop de
        ld a,(de)
        ld (hl),a
        inc de
        inc hl
        ld a,(de)
        ld (hl),a
        call rv_refresh
        inc b
        call rv_refresh
        inc c
        call rv_refresh
        dec b
        jp rv_refresh

; -> HL = target ca_tg's face-off count (c8_st: the rival's 0-16, yours after)
c8_stp:
        call c9_yours
        jr z,c8sp_rival
        add a,17
        jr c8sp_have
c8sp_rival:
        ld a,(ca_tg)
        cp TG_HQ
        jr nz,c8sp_have
        ld a,16
c8sp_have:
        ld hl,c8_st
        jp rv_hl_a
; someone has just stepped into his fight place: ~1.3 s before blows
c8_settle:
        call c8_stp
        ld (hl),2
        ret

; =============================================================================
; Connected land only: each side keeps only the land joined (side to side)
; to its HQ or one of its guard huts / towers; the rest is nobody's.
CT_STACK    equ 128
ct_seen     equ c7_map + (2*C7_R+1)*(2*C7_R+1)    ; cells reached (a bit each)
ct_stk      equ ct_seen + MAP_W*MAP_H/8 ; cells still to fill from (x, y)
RV_BSS_LEN  equ (2*C7_R+1)*(2*C7_R+1) + MAP_W*MAP_H/8 + CT_STACK*2
ct_sp:          db 0
ct_own:         db 0
ct_bad:         db 0                ; the fill ran out of room: change nothing
ct_chg:         db 0

ct_prune:
        xor a
        ld (ct_chg),a
        ld a,OWN_YOU
        call ct_side
        ld a,OWN_RIVAL
        call ct_side
        ld a,(ct_chg)
        or a
        ret z
        ld hl,draw_view         ; (something changed: the view again)
        ld (fm_target),hl
        jp far_main

; A = a side: fill its land from its buildings, then drop what was not reached
ct_side:
        ld (ct_own),a
        xor a
        ld (ct_bad),a
        ld hl,ct_seen
        ld de,ct_seen+1
        ld bc,MAP_W*MAP_H/8-1
        ld (hl),a
        ldir
        ld a,(ct_own)
        cp OWN_YOU
        jr nz,cts_rival
        ld bc,(hq_y)            ; yours: the HQ ...
        inc b
        inc c
        call ct_fill
        ld a,(cb_nb)            ; ... and your manned guard huts / towers
        or a
        jr z,cts_drop
        ld b,a
        ld e,0
cts_yours:
        push bc
        push de
        ld hl,bld_state
        call rv_hl_e
        ld a,(hl)
        cp 1
        jr nz,cts_ynext
        ld hl,bld_type
        call rv_hl_e
        ld a,(hl)
        cp B_GUARD
        jr z,cts_ymil
        cp B_TOWER
        jr nz,cts_ynext
cts_ymil:
        ld hl,bld_x
        call rv_hl_e
        ld b,(hl)
        inc b
        ld hl,bld_y
        call rv_hl_e
        ld c,(hl)
        inc c
        call ct_fill
cts_ynext:
        pop de
        pop bc
        inc e
        djnz cts_yours
        jr cts_drop
cts_rival:
        ld bc,(rhq_y)           ; the rival's: its HQ and its guard huts /
        inc b                   ; towers
        inc c
        call ct_fill
        ld a,(RVM_N)
        or a
        jr z,cts_drop
        ld b,a
        ld e,0
cts_rloop:
        push bc
        push de
        ld hl,RVM_T
        call rv_hl_e
        ld a,(hl)
        and #7F
        jr z,cts_rnext
        ld hl,RVM_X
        call rv_hl_e
        ld b,(hl)
        inc b
        ld hl,RVM_Y
        call rv_hl_e
        ld c,(hl)
        inc c
        call ct_fill
cts_rnext:
        pop de
        pop bc
        inc e
        djnz cts_rloop
cts_drop:
        ld a,(ct_bad)           ; (incomplete: leave it all)
        or a
        ret nz
        ld bc,0                 ; every cell of this side's not reached:
cts_cell:                       ; nobody's
        call ct_is
        jr z,cts_next
        call ct_seen_p
        and (hl)
        jr nz,cts_next
        call rv_terrain
        ld a,(hl)
        and #FF-LAND_OWNER
        ld (hl),a
        ld a,1
        ld (ct_chg),a
cts_next:
        inc b
        ld a,b
        cp MAP_W
        jr c,cts_cell
        ld b,0
        inc c
        ld a,c
        cp MAP_H
        jr c,cts_cell
        ret

; B, C -> NZ if the cell is this side's
ct_is:
        call rv_terrain
        ld a,(hl)
        and LAND_OWNER
        ld hl,ct_own
        cp (hl)
        jr nz,cti_no
        or a                    ; (NZ: an owner is never 0)
        ret
cti_no:
        xor a
        ret

; B, C -> HL = its byte in ct_seen, A = its bit
ct_seen_p:
        ld a,c                  ; byte = y * 8 + x / 8
        add a,a
        add a,a
        add a,a
        ld l,a
        ld a,b
        srl a
        srl a
        srl a
        add a,l
        ld hl,ct_seen
        call rv_hl_a
        ld a,c                  ; (C * 8 can carry: y 32-63)
        cp 32
        jr c,ctp_low
        inc h
ctp_low:
        ld a,b
        and 7
        push bc
        ld b,a
        inc b
        ld a,#80
ctp_bit:
        rlca
        djnz ctp_bit
        pop bc
        ret

; B, C -> NZ if it is this side's and not yet reached
ct_open:
        ld a,b
        cp MAP_W
        jr nc,cto_no
        ld a,c
        cp MAP_H
        jr nc,cto_no
        call ct_is
        ret z
        call ct_seen_p
        and (hl)
        jr nz,cto_no
        or 1
        ret
cto_no:
        xor a
        ret

; B, C = a start: fill this side's land joined to it (a span at a time)
ct_fill:
        xor a
        ld (ct_sp),a
        call ct_push
ctf_pop:
        ld a,(ct_sp)
        or a
        ret z
        dec a
        ld (ct_sp),a
        add a,a
        ld hl,ct_stk
        call rv_hl_a
        ld b,(hl)
        inc hl
        ld c,(hl)
        call ct_open
        jr z,ctf_pop
ctf_left:                       ; to the left end of its span
        ld a,b
        or a
        jr z,ctf_span
        dec b
        call ct_open
        jr nz,ctf_left
        inc b
ctf_span:                       ; along it: mark, and the spans above / below
        xor a
        ld (ct_up),a
        ld (ct_dn),a
ctf_run:
        call ct_open
        jr z,ctf_pop
        call ct_seen_p
        or (hl)
        ld (hl),a
        dec c                   ; above
        ld a,(ct_up)
        call ct_side_seed
        ld (ct_up),a
        inc c
        inc c                   ; below
        ld a,(ct_dn)
        call ct_side_seed
        ld (ct_dn),a
        dec c
        inc b
        ld a,b
        cp MAP_W
        jr c,ctf_run
        jr ctf_pop
ct_up:          db 0
ct_dn:          db 0

; B, C = a cell above / below the span, A = 1 if the last one there was
; already open (pushed) -> A = 1 if this one is open (pushed when it starts)
ct_side_seed:
        push af
        call ct_open
        jr z,css_shut
        pop af
        or a
        ld a,1
        ret nz                  ; (the same run: already pushed)
        call ct_push
        ld a,1
        ret
css_shut:
        pop af
        xor a
        ret

; B, C onto the stack (if it is full the fill is incomplete: ct_bad)
ct_push:
        ld a,(ct_sp)
        cp CT_STACK
        jr nc,ctp_full
        add a,a
        ld hl,ct_stk
        call rv_hl_a
        ld (hl),b
        inc hl
        ld (hl),c
        ld hl,ct_sp
        inc (hl)
        ret
ctp_full:
        ld a,1
        ld (ct_bad),a
        ret

; =============================================================================
; After a capture, the rest of that attack moves into the building (up to
; what it holds, the winner already in); any more go back to their HQ.
c11_left:       db 0
c11_nb:         db 0
c11_e:          db 0

; c5_t = its type -> A = room left beside the winner
c11_room:
        ld a,(c5_t)
        cp B_TOWER
        ld a,GAR_N-1
        ret z
        ld a,GAR_N/2-1
        ret

; yours took ca_tg (now your building cur_bld): your attackers still on
; their way to it, or waiting there, walk in as its soldiers
c11_yours_in:
        ld a,(cur_bld)
        ld (c11_nb),a
        call c11_room
        ld (c11_left),a
        ld a,(cb_nb)
        or a
        ret z
        ld b,a
        ld e,0
c11y_loop:
        push bc
        ld a,e
        ld (c11_e),a
        ld d,WALK_ATTACK
        call c11_mine           ; one of this attack's?
        jr nz,c11y_next
        ld hl,c11_left
        ld a,(hl)
        or a
        jr z,c11y_home
        dec (hl)
        ld hl,bld_input         ; a soldier walking to his building
        call rv_hl_e
        ld (hl),WALK_KNIGHT
        ld a,(c11_nb)
        ld hl,bld_flag
        call rv_hl_e
        ld (hl),a
        ld hl,bld_flag          ; to its flag
        call rv_hl_a
        ld a,(hl)
        push af
        ld hl,flag_x
        call rv_hl_a
        ld b,(hl)
        pop af
        ld hl,flag_y
        call rv_hl_a
        ld c,(hl)
        ld a,(c11_e)
        ld e,a
        ld a,(cur_bld)
        push af
        ld a,e
        ld (cur_bld),a
        call c8_go
        pop af
        ld (cur_bld),a
        jr c11y_next
c11y_home:
        ld hl,wk_carry          ; back to your HQ
        call rv_hl_e
        ld a,(hl)
        ld hl,rank_back
        ld (fm_target),hl
        call far_main
        ld a,(c11_e)
        ld e,a
        ld hl,bld_state
        call rv_hl_e
        ld (hl),2
c11y_next:
        ld a,(c11_e)
        ld e,a
        pop bc
        inc e
        djnz c11y_loop
        ld a,1
        ld (spr_recalc),a
        ret

; E = a record, D = the attackers' kind -> Z if it is one of the attack on
; ca_tg still about (walking or waiting, not fallen)
c11_mine:
        ld hl,bld_state
        call rv_hl_e
        ld a,(hl)
        cp ST_WALK
        ret nz
        ld hl,bld_input
        call rv_hl_e
        ld a,(hl)
        cp d
        ret nz
        ld hl,bld_flag
        call rv_hl_e
        ld a,(ca_tg)
        cp (hl)
        ret nz
        ld hl,wk_state
        call rv_hl_e
        ld a,(hl)
        cp WS_WAIT
        jr nc,c11m_no
        cp a                    ; (Z)
        ret
c11m_no:
        or a                    ; (NZ: fallen)
        ret

; the rival took ca_tg (now its guard hut / tower RVM c9_i): its attackers
; still about go into its garrison (or back to its HQ)
c11_rival_in:
        call c11_room
        ld (c11_left),a
        ld a,(cb_nb)
        or a
        ret z
        ld b,a
        ld e,0
c11r_loop:
        push bc
        ld a,e
        ld (c11_e),a
        ld d,WALK_RATT
        call c11_mine
        jr nz,c11r_next
        ld hl,wk_carry
        call rv_hl_e
        ld a,(hl)
        ld (ct_r),a
        ld hl,wk_idle
        call rv_hl_e
        ld a,(hl)
        ld (ct_h),a
        ld hl,bld_state         ; (he is off the map)
        call rv_hl_e
        ld (hl),2
        ld hl,c11_left
        ld a,(hl)
        or a
        jr z,c11r_home
        dec (hl)
        ld a,(c9_i)             ; into a free slot of its building
        call c5_x6
        ld e,a
        ld hl,c5_r
        call rv_hl_e
        ld b,GAR_N
c11r_slot:
        ld a,(hl)
        or a
        jr z,c11r_put
        inc hl
        inc e
        djnz c11r_slot
c11r_home:
        ld a,(ct_r)             ; back to its HQ
        dec a
        ld hl,cb_dn
        call rv_hl_a
        inc (hl)
        jr c11r_next
c11r_put:
        ld a,(ct_r)
        ld (hl),a
        ld hl,c5_h
        call rv_hl_e
        ld a,(ct_h)
        ld (hl),a
c11r_next:
        ld a,(c11_e)
        ld e,a
        pop bc
        inc e
        djnz c11r_loop
        ld a,1
        ld (spr_recalc),a
        ret

; the rival's morale bonus by game level (as if it had that much gold):
; easy, normal, hard
c12_rival:      db 0, 10, 30

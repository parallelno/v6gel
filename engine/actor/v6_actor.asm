@memusage_actor:
.global actor_anim_update, actors_call_if_alive
.include "actor/v6_actor_move.asm"
.include "actor/v6_actor_move_check_tile_collision.asm"

; mark all actors killed to let
; them wipe out from the screen
; in:
; hl - actor.update_ptr + 1 or overlay_update_ptr + 1
; bc - runtime_data_len
; ex.
; KILL_ALL_CHARS()
; KILL_ALL_OVERLAYS()
actor_kill_all:
@loop:
			mov a, m
			cpi ACTOR_RUNTIME_DATA_LAST
			rnc
			cpi ACTOR_RUNTIME_DATA_DESTR
			jnc @next
			; kill it
			mvi m, ACTOR_RUNTIME_DATA_DESTR
@next:
			dad b
			jmp @loop

.macro KILL_ALL_CHARS()
			lxi h, char.update_ptr + 1
			lxi b, char.size
			call actor_kill_all
.endmacro
.macro KILL_ALL_OVERLAYS()
			lxi h, overlay_update_ptr + 1
			lxi b, OVERLAY_RUNTIME_DATA_LEN
			call actor_kill_all
.endmacro

; in:
; hl - ptr to actor_anim_timer
; a - anim speed
; use:
; de, bc, hl
; out:
; hl points to actor.anim_ptr
; C flag = 1 means the animation reached the last frame
actor_anim_update:
			; update actor_anim_timer
			add m
			mov m, a
			; advance hl to actor.anim_ptr
			inx h ; to make hl point to actor.anim_ptr when it returns
			rnc
			; read the ptr to a current frame
			mov e, m
			inx h
			mov d, m
			xchg
			; hl - the ptr to a current frame
			; get the offset to the next frame
			mov c, m
			inx h
			mov b, m
			; advance the current frame ptr to the next frame
			dad b
			xchg
			; de - the next frame ptr
			; hl points to actor.anim_ptr + 1
			; store de into the actor.anim_ptr
			mov m, d
			dcx h
			mov m, e
			ret

; look up an empty spot in the actor (char, overlay, back, fx) runtime data
; in:
; hl - ptr to actor_runtime_data + 1, ex char.update_ptr + 1
; e - RUNTIME_DATA_LEN
; return:
; hl - a ptr to an empty actor runtime_data + 1
; z flag != 1 if no memory for a new entity
; uses:
; hl, de, a
; TODO: optimize. store hl into lastRemovedCharRuntimeDataPtr
actor_get_empty_data_ptr:
			mvi d, 0
@loop:
			mov a, m
			cpi ACTOR_RUNTIME_DATA_EMPTY
			; return if it's empty data
			rz
			jc @next_data
			cpi ACTOR_RUNTIME_DATA_LAST
			rnz ; too many objects
			; hl points to a vacant actor_runtime_data

			; if (hl + actor_rundata_len) points to ACTOR_RUNTIME_DATA_END, just return hl
			; in other case store ACTOR_RUNTIME_DATA_LAST marker to (hl + actor_runtimedata_len)
			; to mark this actor runtime data the last element in monste runtime data array

			xchg
			dad d
			; hl - ptr to a marker after the vacant actor runtme data
			mov a, m
			cpi ACTOR_RUNTIME_DATA_END
			xchg
			rz ; it is ACTOR_RUNTIME_DATA_END, no need to store ACTOR_RUNTIME_DATA_LAST marker
			; it is not, store ACTOR_RUNTIME_DATA_LAST marker
			xchg
			mvi m, ACTOR_RUNTIME_DATA_LAST
			cmp a ; to set z flag
			xchg
			ret

@next_data:
			dad d
			jmp @loop


; calls a provided func for each actor with a status ACTOR_RUNTIME_DATA_ALIVE
; a ptr of a provided func has to be stored in the runtime data
; an invoked func will get DE pointing to a func ptr in the runtime data (char.update_ptr or overlay_draw_ptr, etc)
; ex. ACTORS_INVOKE_IF_ALIVE(overlay_update_ptr, overlay_update_ptr, OVERLAY_RUNTIME_DATA_LEN, true)
; in:
; a - an offset from actor.update_ptr to func_ptr
; de - actor.update_ptr + 1
; hl - runtime data len
; use:
; hl, de, a
; intro: 27*4=108 cc
; loop: 51*4=204 cc
.macro ACTORS_INVOKE_IF_ALIVE(actor_calling_func_ptr, update_func_ptr, runtime_data_len, _jmp = false)
			mvi a, <(actor_calling_func_ptr - update_func_ptr)
			lxi d, update_func_ptr + 1
			lxi h, runtime_data_len
		.if _jmp == false
			call actors_invoke_if_alive
		.endif
		.if _jmp
			jmp actors_invoke_if_alive
		.endif
.endmacro

actors_invoke_if_alive:
			sta @func_ptr_offset + 1
			shld @data_len + 1
			xchg
@loop:
			mov a, m
			cpi ACTOR_RUNTIME_DATA_DESTR
			jc @call_func ; call if it's ACTOR_RUNTIME_DATA_ALIVE
			cpi ACTOR_RUNTIME_DATA_LAST
			jc @next_data ; skip if it's ACTOR_RUNTIME_DATA_DESTR or ACTOR_RUNTIME_DATA_EMPTY
			ret ; no more actors to process
@call_func:
			push h
			lxi d, @return
			push d
@func_ptr_offset:
			lxi d, TEMP_ADDR
			; advance to a func ptr
			dad d
			; read the func addr
			mov d, m
			dcx h
			mov e, m
			xchg
			; call a func
			pchl
@return:
			pop h
@next_data:
@data_len:
			lxi d, TEMP_WORD
			dad d
			jmp @loop

; calls any provided func for each actor with a status ACTOR_RUNTIME_DATA_ALIVE or ACTOR_RUNTIME_DATA_DESTR
; a called func will get HL pointing to a char.update_ptr + 1 in the runtime data, and A holding an actor status
; ex. ACTORS_CALL_IF_ALIVE(char_copy_to_scr, char.update_ptr, char.size, true)
; in:
; hl - a func addr
; de - actor.update_ptr + 1
; a - runtime data len
; use:
; de, a
.macro ACTORS_CALL_IF_ALIVE(calling_func_ptr, update_func_ptr, runtime_data_len, _jmp = false)
			lxi h, calling_func_ptr
			lxi d, update_func_ptr + 1
			mvi a, runtime_data_len
		.if _jmp == false
			call actors_call_if_alive
		.endif
		.if _jmp
			jmp actors_call_if_alive
		.endif
.endmacro
actors_call_if_alive:
			sta @data_len + 1
			shld @func_ptr + 1
			xchg
@loop:
			mov a, m
			cpi ACTOR_RUNTIME_DATA_EMPTY
			jc @call_func
			jz @next_data
			; it is the last or the end, so return
			ret
@call_func:
			push h
@func_ptr:
			call TEMP_ADDR
			pop h
@next_data:
@data_len:
			lxi d, TEMP_WORD
			dad d
			jmp @loop

; erase a sprite or restore the background behind a sprite
; requires (overlay_status - overlay_erase_scr_addr) == (char.status - char.erase_scr_addr)
; requires (overlay_erase_scr_addr + 1 - overlay_erase_wh) == (char.erase_scr_addr + 1 - char.erase_wh)
; in:
; hl - ptr to actor.update_ptr + 1
; de - LXI_D_TO_DIFF(actor.update_ptr + 1, actor.status)
; a - ACTOR_RUNTIME_DATA_* status
actor_erase:
			; if an actor is destroyed mark its data as empty
			cpi ACTOR_RUNTIME_DATA_DESTR
			jz @set_empty

			; hl - ptr to actor.update_ptr + 1
			; de - LXI_D_TO_DIFF(actor.update_ptr + 1, actor.status)
			; advance to actor.status
			dad d

			; if it is invisible, return
			mov a, m
			ani ACTOR_STATUS_BIT_INVIS
			rnz

			; advance to actor.erase_scr_addr
			HL_ADVANCE(actor.status, actor.erase_scr_addr, BY_DE)
			mov e, m
			inx h
			mov d, m

			HL_ADVANCE(actor.erase_scr_addr + 1, actor.erase_wh)
			mov a, m
			inx h
			mov h, m
			mov l, a
			; hl - actor.erase_wh
			; de - actor.erase_scr_addr

.if V6_ROOMS
			; check if it needs to restore the background
			push h
			push d
			call room_check_tiledata_restorable
			pop d
			pop h
			jnz sprite_copy_to_back_buff_v ; restore a background
.endif
			; if the back does not need to be restored, erase the sprite
			CALL_RAM_DISK_FUNC(sprite_erase, RAM_DISK_S_BACKBUFF | RAM_DISK_M_8F)
			ret
@set_empty:
			; hl - ptr to actor.update_ptr + 1
			ACTOR_EMPTY()
			ret


; copy sprites from a backbuffer to a scr
; requires (overlay_status - overlay_erase_scr_addr) == (char.status - char.erase_scr_addr)
; in:
; hl - ptr to actor.status
actor_copy_to_scr:
			; if it is invisible, return
			mov a, m
			ani ACTOR_STATUS_BIT_INVIS
			rnz

			; advance to actor.erase_scr_addr
			HL_ADVANCE(actor.status, actor.erase_scr_addr, BY_BC)
			; read actor.erase_scr_addr
			mov c, m
			inx h
			mov b, m
			inx h
			; read actor.erase_scr_addr_old
			mov e, m
			inx h
			mov d, m
			; store actor.erase_scr_addr temp
			xchg
			shld @old_top_right_corner + 1
			xchg
			; store actor.erase_scr_addr to actor.erase_scr_addr_old
			mov m, b
			dcx h
			mov m, c
			; bc - actor.erase_scr_addr
			; de - actor.erase_scr_addr_old
			; hl - ptr to actor.erase_scr_addr_old
			; get min(b, d), min(c, e)
			mov a, d
			cmp b
			jc @keep_old_x
			mov d, b
@keep_old_x:
			mov a, e
			cmp c
			jc @keep_old_y
			mov e, c
@keep_old_y:
			; tmp store a scr addr to copy
			push d
			; bc - actor.erase_scr_addr
			; calc top-right corner addr (actor.erase_scr_addr + actor.erase_wh)
			INX_H(2)
			mov d, b
			mov e, c
			; bc - actor.erase_wh
			mov c, m
			inx h
			mov b, m
			inx h
			xchg
			dad b
			xchg
			; bc - actor.erase_wh_old
			; store actor.erase_wh to actor.erase_wh_old
			mov a, m
			mov m, c
			mov c, a
			inx h
			mov a, m
			mov m, b
			mov b, a
			; calc old top-right corner addr (actor.erase_scr_addr_old + actor.erase_wh_old)
@old_top_right_corner:
			lxi h, TEMP_WORD
			dad b
			; hl - actor.erase_scr_addr_old + actor.erase_wh_old
			; de - actor.erase_scr_addr + actor.erase_wh
			; get max(h, d), max(l, e)
			mov a, h
			cmp d
			jnc @keep_old_tr_x
			mov h, d
@keep_old_tr_x:
			mov a, l
			cmp e
			jnc @keep_old_tr_y
			mov l, e
@keep_old_tr_y:
			; hl - top-right corner scr addr to copy
			; de - a scr addr to copy
			pop d
			; calc bc (width, height)
			mov a, h
			sub d
			mov b, a
			mov a, l
			sub e
			mov c, a
			jmp sprite_copy_to_scr_v

; check a hero-to-actor distance
; in:
; hl - ptr to actor.pos_x + 1
; c - distance
; out:
; hl - ptr to actor.pos_x + 1
; c flag is 0 if it's too far
actor_to_hero_distance:
			lda hero_runtime_data.pos_x + 1
			sub m
			jnc @check_pos_x_diff
			cma
@check_pos_x_diff:
			cmp c
			rnc ; return if a pos_x diff too big
			; advance hl to actor.pos_y + 1
			INX_H(2)
			lda hero_runtime_data.pos_y + 1
			sub m
			jnc @check_pos_y_diff
			cma
@check_pos_y_diff:
			DCX_H(2)
			cmp c
			rnc ; return if a pos_x diff too big
			; hero is in distance
			ret

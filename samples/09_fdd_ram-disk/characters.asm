; Five fixed slots from the engine's char pool, followed by its stop marker.
; Margins keep all preshifted frames and their restore rectangles on screen.
X_MIN = 8
X_MAX = ROOM_WIDTH * TILE_WIDTH - 24
Y_MIN = 8
Y_MAX = ROOM_HEIGHT * TILE_HEIGHT - 16
GOOSE_SPEED = 2
MOB_SPEED = 2

.include "../../engine/actor/v6_actor_macros.asm"

.macro INIT_CHAR(slot, update, draw, x, y, anim, speed, direction)
            lxi h, update
            shld slot + char.update_ptr
            lxi h, draw
            shld slot + char.draw_ptr
            lxi h, anim
            shld slot + char.anim_ptr
            mvi a, speed
            sta slot + char.anim_speed
            mvi a, direction
            sta slot + char.dir
            mvi a, x
            sta slot + char.pos_x + 1
            mvi a, y
            sta slot + char.pos_y + 1
.endmacro

cast_init:
            INIT_CHAR(chars_runtime_data, goose_update, goose_draw, 120, 100, goose_idle_anim, 12, 1)
            INIT_CHAR(chars_runtime_data + char.size, mob_update, skeleton_draw, 24, 48, skeleton_run_r_anim, 38, MOB_SPEED)
            INIT_CHAR(chars_runtime_data + char.size * 2, mob_update, skeleton_draw, 184, 88, skeleton_run_l_anim, 42, -MOB_SPEED)
            INIT_CHAR(chars_runtime_data + char.size * 3, mob_update, skeleton_draw, 64, 136, skeleton_run_r_anim, 46, MOB_SPEED)
            INIT_CHAR(chars_runtime_data + char.size * 4, mob_update, skeleton_draw, 224, 176, skeleton_run_l_anim, 50, -MOB_SPEED)
            mvi a, ACTOR_RUNTIME_DATA_LAST
            sta chars_runtime_data + char.size * 5 + char.update_ptr + 1
            ret

; Actor callbacks receive DE = slot + char.update_ptr (or char.draw_ptr).
goose_update:
            lda v6_action_code
            ani CONTROL_CODE_LEFT | CONTROL_CODE_RIGHT | CONTROL_CODE_UP | CONTROL_CODE_DOWN
            mov c, a
            lxi h, chars_runtime_data + char.pos_x + 1
            mvi a, CONTROL_CODE_LEFT
            ana c
            jz @right
            mvi a, 0
            sta chars_runtime_data + char.dir
            mov a, m
            sui GOOSE_SPEED
            jmp @clamp_x
@right:
            mvi a, CONTROL_CODE_RIGHT
            ana c
            jz @vertical
            mvi a, 1
            sta chars_runtime_data + char.dir
            mov a, m
            adi GOOSE_SPEED
@clamp_x:
            lxi b, X_MAX<<8 | X_MIN
            call clamp_pos
            lda v6_action_code
            mov c, a
@vertical:
            lxi h, chars_runtime_data + char.pos_y + 1
            mvi a, CONTROL_CODE_UP
            ana c
            jz @down
            mov a, m
            adi GOOSE_SPEED
            jmp @clamp_y
@down:
            mvi a, CONTROL_CODE_DOWN
            ana c
            jz @animate
            mov a, m
            sui GOOSE_SPEED
@clamp_y:
            lxi b, Y_MAX<<8 | Y_MIN
            call clamp_pos
@animate:
            lda v6_action_code
            ani CONTROL_CODE_LEFT | CONTROL_CODE_RIGHT | CONTROL_CODE_UP | CONTROL_CODE_DOWN
            lxi h, v6_action_code_old
            cmp m
            jz @tick
            mov m, a
            lxi b, goose_idle_anim
            mvi d, 12
            ora a
            jz @set_animation
            mvi d, 38
            lxi b, goose_run_l_anim
            lda chars_runtime_data + char.dir
            ora a
            jz @set_animation
            lxi b, goose_run_r_anim
@set_animation:
            mov h, b
            mov l, c
            shld chars_runtime_data + char.anim_ptr
            mov a, d
            sta chars_runtime_data + char.anim_speed
@tick:
            lxi h, chars_runtime_data + char.anim_timer
            jmp advance_animation

; A = proposed pixel position; B/C = max/min; HL = position byte.
clamp_pos:
            cmp c
            jnc @max
            mov a, c
@max:
            cmp b
            jc @store
            mov a, b
@store:
            mov m, a
            ret

mob_update:
            HL_ADVANCE(char.update_ptr, char.dir, BY_HL_FROM_DE)
            mov b, m             ; signed horizontal speed
            push h               ; keep direction field for a bounce
            HL_ADVANCE(char.dir, char.pos_x + 1, BY_DE)
            mov a, m
            add b
            mov m, a
            cpi X_MIN
            jz @face_right
            cpi X_MAX
            jz @face_left
            pop h
            HL_ADVANCE(char.dir, char.anim_timer, BY_DE)
            jmp advance_animation
@face_right:
            lxi b, skeleton_run_r_anim
            mvi a, MOB_SPEED
            jmp @reverse
@face_left:
            lxi b, skeleton_run_l_anim
            mvi a, <-MOB_SPEED
@reverse:
            pop h
            mov m, a
            HL_ADVANCE(char.dir, char.anim_ptr, BY_DE)
            mov m, c
            inx h
            mov m, b
            dcx h
            dcx h
            mvi m, 0             ; restart animation on direction change
            ret

advance_animation:
            HL_ADVANCE(char.anim_timer, char.anim_speed)
            mov a, m
            HL_ADVANCE(char.anim_speed, char.anim_timer)
            jmp actor_anim_update

cast_draw:
            lxi h, draw_actor
for_each_actor:
            lxi d, chars_runtime_data + char.update_ptr + 1
            mvi a, char.size
            jmp actors_call_if_alive

draw_actor:
            inx h
            mov e, m
            inx h
            mov d, m
            dcx h
            xchg
            pchl

goose_draw:
            lhld goose_get_scr_addr
            mvi a, GFX_STACK | RAM_DISK_M_BACKBUFF | RAM_DISK_M_AF
            jmp actor_draw

skeleton_draw:
            lhld skeleton_get_scr_addr
            mvi a, GFX_STACK | RAM_DISK_M_BACKBUFF | RAM_DISK_M_AF
            jmp actor_draw

restore_actor_background:
            HL_ADVANCE(char.update_ptr + 1, char.erase_scr_addr, BY_DE)
            mov e, m
            inx h
            mov d, m
            HL_ADVANCE(char.erase_scr_addr + 1, char.erase_wh)
            mov a, m
            inx h
            mov h, m
            mov l, a
            jmp sprite_copy_to_back_buff_v

; Seed the previous rectangle from the first draw, before any screen blit.
seed_actor_rect:
            HL_ADVANCE(char.update_ptr + 1, char.erase_scr_addr, BY_DE)
            mov c, m
            inx h
            mov b, m
            inx h
            mov m, c
            inx h
            mov m, b
            inx h
            mov c, m
            inx h
            mov b, m
            inx h
            mov m, c
            inx h
            mov m, b
            ret
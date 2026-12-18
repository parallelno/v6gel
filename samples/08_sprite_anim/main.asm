; ------------------------------------------------------------------------------
; This demo shows how to play sprite animations with the v6gel engine:
;    * palette update and fade-in
;    * sprite erase and sprite draw
;    * reading controls (keyboard/joystick)
;    * a small animation player that selects the knight's animation
;      (idle / run / defence) from the input and advances its frames over time
;    * exporting assets into meta-data and data files, and referencing them from
;      assembly
; ------------------------------------------------------------------------------

.global main

; Import engine constants, control codes, and helper macros.
.include "../../engine/common/v6_consts.asm"
.include "../../engine/common/v6_level_consts.asm"
.include "../../engine/controls/v6_controls_consts.asm"
.include "../../engine/actor/v6_actor_consts.asm"
.include "../../engine/char/v6_char_consts.asm"

.include "../../engine/common/v6_macros.asm"
.include "../../engine/actor/v6_actor_macros.asm"
.include "../../engine/char/v6_char_macros.asm"
.include "../../engine/char/v6_char_post_macros.asm"

; Include generated metadata for the palette and sprite assets.
; Each asset is exported into two files:
; 1. *_meta.asm: contains relative labels to the data file and useful constants.
;    It is usually included in the program.
; 2. *_data.asm: contains the actual bytes. It can be included, linked or loaded
;    from FDD at runtime.
.include "build/08_sprite_anim/palettes/asm/pal_lv1_meta.asm"
.include "build/08_sprite_anim/sprites/asm/knight_meta.asm"

.include "consts.asm"


main:
            ; By default the engine uses a black palette.
            ; Request the engine to refresh the hardware palette from
            ; `v6_palette`. The engine watches `v6_palette_update_request` and
            ; applies palette data when it is set to `PALETTE_UPD_REQ_YES`.
            lxi d, v6_palette_update_request
            mvi a, PALETTE_UPD_REQ_YES
            hlt

            ; Fade-in the palette from black to our exported palette.
            ; The meta file defines the fade animation offset label
            ; `_pal_lv1_palette_fade_to_black_relative`.
            lxi d, _pal_lv1 + _pal_lv1_palette_fade_to_black_relative
            call palette_fade_reverse

            call knight_init

main_loop:
            call knight_update
            call knight_draw
            jmp main_loop


knight_init:
            ; init the knight struct
            lxi h, knight_update
            shld knight_data.update_ptr
            lxi h, knight_draw
            shld knight_data.draw_ptr
            mvi a, 0
            sta knight_data.status
            mvi a, 0
            sta knight_data.status_timer
            mvi a, 0
            sta knight_data.anim_timer
            lxi h, knight_run_r_anim
            shld knight_data.anim_ptr
            lxi h, SPRITE_SCR_ADDR
            shld knight_data.erase_scr_addr
            lxi h, SPRITE_SCR_ADDR
            shld knight_data.erase_scr_addr_old
            lxi h, 1<<8 | 16 ; width=16, height=16
            shld knight_data.erase_wh
            lxi h, 1<<8 | 16 ; width=16, height=16
            shld knight_data.erase_wh_old
            lxi h, KNIGHT_INIT_POS_X ; h = pixels, l - pixel fraction
            shld knight_data.pos_x
            lxi h, KNIGHT_INIT_POS_Y ; h = pixels, l - pixel fraction
            shld knight_data.pos_y
            lxi h, 0
            shld knight_data.speed_x
            shld knight_data.speed_y


            lxi h, _knight
            lxi d, knight_preshifted_sprites
			call sprite_update_labels
            ret



knight_update:
            call knight_key_handling
            mov a, d
            ora e
            push d
            cnz knight_pos_update
            pop d
            call knight_anim_update
            ret


; out:
; de - speed
knight_key_handling:
            ; Read current keyboard action code provided by engine.
            ; Codes are defined in `v6_controls_consts.asm` and are bitwise ORed together.
            lda v6_action_code
            mov c, a              ; save action code in C for multi-key checks
            lxi d, 0

@check_key_left:
            ani CONTROL_CODE_LEFT
            jz @check_key_right
            ; set speed_x to negative value for moving left
            mvi d, <(-KNIGHT_SPEED)
            jmp @check_key_up

@check_key_right:
            mvi a, CONTROL_CODE_RIGHT
            ana c
            jz @check_key_up
            ; set speed_x to positive value for moving right
            mvi d, KNIGHT_SPEED

@check_key_up:
            mvi a, CONTROL_CODE_UP
            ana c
            jz @check_key_down
            ; set speed_y to positive value for moving up
            mvi e, KNIGHT_SPEED
            ret
@check_key_down:
            mvi a, CONTROL_CODE_DOWN
            ana c
            rz
            ; set speed_y to negative value for moving down
            mvi e, <(-KNIGHT_SPEED)
            ret

; in:
; de - speed
knight_pos_update:
            ; update pos_x and pos_y
            lxi h, knight_data.pos_x + 1
            mov a, m
            add d
            mov m, a
            HL_ADVANCE(actor.pos_x + 1, actor.pos_y + 1)
            mov a, m
            add e
            mov m, a
            call knight_collision_detection
            ret


knight_collision_detection:
            lxi h, knight_data.pos_x + 1
            call @validate_min_max
            HL_ADVANCE(actor.pos_x + 1, actor.pos_y + 1)
            jmp @validate_min_max

@validate_min_max:
            mov a, m
            cpi TILE_WIDTH
            jnc @check_max
            mvi m, TILE_WIDTH
            ret
@check_max:
            cpi ROOM_WIDTH * TILE_WIDTH - TILE_WIDTH * 2
            rc
            mvi m, ROOM_WIDTH * TILE_WIDTH - TILE_WIDTH * 2
            ret

; in:
; de - speed
knight_anim_update:
            lxi h, knight_data.anim_ptr
            mov d, a
            xra e
            jz @idle
            xra e
            rz

            lda v6_action_code
            mov c, a
            lda v6_action_code_old
            ; check if the action code has changed
            cmp c
            rz

@aupdate_anim:
            lxi b, knight_run_r_anim
            ; de - speed
            A_TO_ZERO(0)
            ora d
            jp @set_anim
            lxi b, knight_run_l_anim
@set_anim:
            mov m, c
            HL_ADVANCE(actor.anim_ptr, actor.anim_ptr + 1)
            mov m, b
            ret
@idle:
            lda v6_action_code
            mov c, a
            lda v6_action_code_old
            ; check if the action code has changed
            cmp c
            rnz
            lxi b, knight_idle_anim
            jmp @set_anim


knight_draw:
            ; Synchronize with the frame start.
            hlt

            ; erase the sprite at the old position (read address, then call erase)
            lxi h, knight_data.erase_wh + 1
            mov d, m
            HL_ADVANCE(actor.erase_wh + 1, actor.erase_wh)
            mov e, m
            push d
            HL_ADVANCE(actor.erase_wh, actor.erase_scr_addr + 1)
            mov d, m
            HL_ADVANCE(actor.erase_scr_addr + 1, actor.erase_scr_addr)
            mov e, m
            pop h
            ; de - scr addr
            ; hl - width, height
            CALL_RAM_DISK_FUNC(sprite_erase, RAM_DISK_OFF_CMD)

            lxi h, knight_data.anim_timer
            mvi a, KNIGHT_ANIM_SPEED_IDLE
            call actor_anim_update

			lhld knight_get_scr_addr
			A_TO_ZERO(0) ; ram disk access cmd (0 = RAM-disk OFF, data in RAM)
            lxi d, knight_data.draw_ptr
            call actor_draw
            ret


knight_data: actor
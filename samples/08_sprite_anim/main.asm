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
            call palette_init
            call knight_init
@main_loop:
            call knight_update
            call knight_draw
            jmp @main_loop


palette_init:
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
            ret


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
            mvi a, KNIGHT_ANIM_SPEED_IDLE
            sta knight_data.anim_speed
            mvi a, 0
            sta knight_data.anim_timer
            lxi h, knight_idle_anim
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
            ;
            lxi h, _knight
            lxi d, knight_preshifted_sprites
			call sprite_update_labels
            ret


knight_update:
            call knight_key_handling

            ; de - speed
            push d
            ; do not update the animation if the action code hasn't changed since the last frame
            ; Z flag is set, and A=0 if the action code hasn't changed
            cnz knight_anim_set
            pop d
            ; if speed is zero, don't update the position
            mov a, d
            ora e
            cnz knight_pos_update
            call knight_anim_update
            ret


; out:
; de - speed
; Z flag is set, and A=0 if the action code hasn't changed since the last update.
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
            jmp @check_old_controls

@check_key_down:
            mvi a, CONTROL_CODE_DOWN
            ana c
            jz @check_old_controls
            ; set speed_y to negative value for moving down
            mvi e, <(-KNIGHT_SPEED)

@check_old_controls:
            ; check if the action code hasn't changed since the last update
            lxi h, v6_action_code_old
            mov a, m
            xra c
            ; update the old action code
            mov m, c
            ret

; in:
; de - speed
knight_pos_update:
            ; scr boundaries
            lxi b, (ROOM_WIDTH * TILE_WIDTH - TILE_WIDTH * 2)<<8 | TILE_WIDTH

            ; update pos_x
            lxi h, knight_data.pos_x + 1
            mov a, m
            add d
            mov m, a
            call clamp_m

            ; update pos_y
            HL_ADVANCE(actor.pos_x + 1, actor.pos_y + 1)
            mov a, m
            add e
            mov m, a
            call clamp_m
            ret


; clamp M register
; in:
; M - value
; c - min
; b - max
clamp_m:
            cmp c
            jnc @check_max
@check_min:
            mov m, c
            ret
@check_max:
            cmp b
            rc
            mov m, b
            ret

; in:
; de - speed
knight_anim_set:
            lxi h, knight_data.anim_ptr
            mov a, d
            ora e
            jz @idle
            A_TO_ZERO(0)
            ora d
            mvi e, KNIGHT_ANIM_SPEED_RUN
            jz @vertical_move

@horizontal_move:
            lxi b, knight_run_l_anim
            ; set direction
            mvi a, 0
            sta knight_dir

            ; S flag is set if speed_x < 0
            jm @set_anim
            lxi b, knight_run_r_anim
            inr a
            sta knight_dir
            jmp @set_anim

@vertical_move:
            lxi b, knight_run_l_anim
            lda knight_dir
            CPI_ZERO(0)
            jz @set_anim
            lxi b, knight_run_r_anim
            jmp @set_anim
@idle:
            mvi e, KNIGHT_ANIM_SPEED_IDLE
            lxi b, knight_idle_anim
@set_anim:
            ; e = anim speed
            ; set the anim
            mov m, c
            HL_ADVANCE(actor.anim_ptr, actor.anim_ptr + 1)
            mov m, b
            ; set the anim speed
            HL_ADVANCE(actor.anim_ptr + 1, actor.anim_speed)
            mov m, e
            ret


knight_anim_update:
            lda knight_data.anim_speed
            lxi h, knight_data.anim_timer
            call actor_anim_update
            ret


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

			lhld knight_get_scr_addr
			A_TO_ZERO(0) ; ram disk access cmd (0 = RAM-disk OFF, data in RAM)
            lxi d, knight_data.draw_ptr
            call actor_draw
            ret


knight_data: actor
; 0 - left, 1 - right
knight_dir: .byte 0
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
            ; Synchronize with the frame start.
            hlt

            lxi h, knight_data.anim_timer
            mvi a, KNIGHT_ANIM_SPEED_IDLE
            call actor_anim_update

			lhld knight_get_scr_addr
			A_TO_ZERO(0) ; ram disk access cmd (0 = RAM-disk OFF, data in RAM)
            lxi d, knight_data.draw_ptr
			call actor_draw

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
            lxi h, knight_idle_anim
            shld knight_data.anim_ptr
            lxi h, SPRITE_SCR_ADDR
            shld knight_data.erase_scr_addr
            lxi h, SPRITE_SCR_ADDR
            shld knight_data.erase_scr_addr_old
            lxi h, 1<<8 | 16 ; width=16, height=16
            shld knight_data.actor_erase_wh
            lxi h, 1<<8 | 16 ; width=16, height=16
            shld knight_data.actor_erase_wh_old
            lxi h, 128<<8 | 0 ; h = pixels, l - pixel fraction
            shld knight_data.actor_pos_x
            shld knight_data.actor_pos_y
            lxi h, 0
            shld knight_data.actor_speed_x
            shld knight_data.actor_speed_y


            lxi h, _knight
            lxi d, knight_preshifted_sprites
			call sprite_update_labels

            ret


; placeholder
knight_update:
            ret
; placeholder
knight_draw:
            ret


.struct actor
    update_ptr:         word ; function pointer for updating actor logic
    draw_ptr:           word ; function pointer for drawing an actor
    status:             byte ; what actor is doing visually/game mechanically
    status_timer:       byte ; duration of the current status. ticks every update
    anim_timer:         byte ; animation frame timer (triggers frame change on overflow)
    anim_ptr:           word ; points to the current anim frame
    erase_scr_addr:     word ; screen addr for erasing
    erase_scr_addr_old:	word ; screen addr for erasing last frame
    actor_erase_wh:     word ; width, height
    actor_erase_wh_old: word ; width, height last frame
    actor_pos_x:        word ; 16-bit pos x
    actor_pos_y:        word ; 16-bit pos y
    actor_speed_x:      word ; 16-bit speed x
    actor_speed_y:      word ; 16-bit speed y
.endstruct

knight_data: actor
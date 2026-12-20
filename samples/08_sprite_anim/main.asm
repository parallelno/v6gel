; ------------------------------------------------------------------------------
; This demo shows how to play sprite animations with the v6gel engine:
;    * palette update and fade-in
;    * sprite erase and sprite draw
;    * reading controls (keyboard/joystick)
;    * a small animation player that selects the knight's animation
;      (idle / run) from the input and advances its frames over time
;    * exporting assets into meta-data and data files, and referencing them from
;      assembly
;
; Key concepts for newcomers:
;
;  1. The engine interruption routine runs 50 times per second. `hlt` parks the
;     CPU until the next interruption; when it returns, execution continues at
;     the instruction after `hlt`. So `hlt` is the frame-sync primitive:
;     one `hlt` in the main loop == one video frame (1/50 s).
;
;  2. An "actor" is a fixed-layout data structure (see `.struct actor` in
;     `engine/actor/v6_actor_consts.asm`). It holds the position, velocity,
;     the animation pointer/timer and the screen rectangle the sprite occupied
;     on the previous frame (needed to erase it). Engine helpers such as
;     `actor_draw` and `actor_anim_update` work with this layout, so any game
;     object that uses the same layout (here `knight_data`) can reuse them.
;
;  3. Sprite animations are linked lists of frame records. Each record starts
;     with a signed 16-bit offset to the next record, followed by one word
;     pointer per preshifted copy of the frame. The exporter emits these
;     pointers as offsets relative to the sprite blob; `sprite_update_labels`
;     converts them to absolute addresses once at startup.
;
;  4. Screen buffers and the linked sprite blob live in regular RAM, while the
;     engine's RAM disk (FDD-backed memory mapped over the same address space)
;     is switched on only around accesses to it. That is why drawing routines
;     run with the RAM disk OFF (`RAM_DISK_OFF_CMD`), otherwise screen writes
;     would land in the RAM disk instead of screen memory.
;
;  5. A label name starting with `@` (e.g. `@main_loop`) is file-local and may
;     be reused anywhere in the program. Details are in the `v6asm`
;     documentation.
; ------------------------------------------------------------------------------

.global main

; Import engine constants, control codes, and helper macros.
;  - v6_consts.asm:         screen/port/RAM-disk constants, `SPRITE_SCR_ADDR`
;  - v6_level_consts.asm:   `ROOM_WIDTH`/`ROOM_HEIGHT` and `TILE_WIDTH`/
;                           `TILE_HEIGHT` - the playfield size used below to
;                           clamp the knight's position
;  - v6_controls_consts.asm: `CONTROL_CODE_*` bit masks found in `v6_action_code`
;  - v6_actor_consts.asm:   the `.struct actor` layout and actor status bits
;  - v6_char_consts.asm:    `.struct char(actor)`; the char subsystem is enabled
;                           in the Makefile (`V6_CHARS=1`), the sample itself
;                           only uses the base `actor` part
.include "../../engine/common/v6_consts.asm"
.include "../../engine/common/v6_level_consts.asm"
.include "../../engine/controls/v6_controls_consts.asm"
.include "../../engine/actor/v6_actor_consts.asm"
.include "../../engine/char/v6_char_consts.asm"

; Helper macros.
;  - v6_macros.asm: used directly below: `HL_ADVANCE` (advance HL by the
;    distance between two struct fields), `A_TO_ZERO` (clear A and flags),
;    `CPI_ZERO` (safe compare A with zero), `CALL_RAM_DISK_FUNC` (call a
;    routine with the RAM disk temporarily enabled/disabled).
;  - v6_actor_macros.asm, v6_char_macros.asm, v6_char_post_macros.asm: the rest
;    of the standard sample include set; they provide actor/char helper macros
;    which this sample does not call itself.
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
;
; The linked object file (`*_obj.asm`) defines the global address of the asset
; data in the format `_<asset_json_file_name>`, here `_pal_lv1` and `_knight`.
;
; `knight_meta.asm` provides, among other things:
;  - `_knight_<frame>_<preshift>_relative`: offsets of each frame copy relative
;    to `_knight`
;  - `knight_idle_anim`, `knight_run_r_anim`, `knight_run_l_anim`,
;    `knight_defence_r_anim`, `knight_defence_l_anim`: animation tables
;    (one per animation declared in `assets/sprites/knight.json`)
;  - `knight_get_scr_addr`: word holding the address of the
;    `sprite_get_scr_addr4` helper (the sprite has 4 preshifted copies)
;  - `knight_preshifted_sprites`: metadata block consumed by
;    `sprite_update_labels` at init
.include "build/08_sprite_anim/palettes/asm/pal_lv1_meta.asm"
.include "build/08_sprite_anim/sprites/asm/knight_meta.asm"

; Sample-specific constants: animation speeds, initial position, move speed.
.include "consts.asm"


; ---------------------------------------------------------------------------
; Entry point
; Steps performed here:
;  1. Set up the palette and fade it in (`palette_init`).
;  2. Initialize the knight actor and patch the exported animation tables
;     (`knight_init`).
;  3. Loop forever: update the knight logic (`knight_update`) and render it
;     (`knight_draw`). `knight_draw` does the frame sync (`hlt`), so the loop
;     runs at 50 iterations per second.
; ---------------------------------------------------------------------------
main:
            call palette_init
            call knight_init
@main_loop:
            ; `knight_update` reads the controls, moves the knight and advances
            ; the current animation frame. It does not touch the screen.
            call knight_update
            ; `knight_draw` waits for the start of the next frame (`hlt`),
            ; erases the knight at its previous screen position and draws the
            ; current animation frame at the new position.
            call knight_draw
            jmp @main_loop


; ---------------------------------------------------------------------------
; Palette setup and fade-in (the same sequence as in samples 02 and 07).
; ---------------------------------------------------------------------------
palette_init:
            ; By default the engine uses a black palette.
            ; Request the engine to refresh the hardware palette from
            ; `v6_palette`. The engine watches `v6_palette_update_request` and
            ; applies palette data when it is set to `PALETTE_UPD_REQ_YES`.
            ; `hlt` yields control to the engine for one frame, so the request
            ; is processed during the following interruption.
            lxi d, v6_palette_update_request   ; DE = palette update request addr
            mvi a, PALETTE_UPD_REQ_YES         ; A = request value
            hlt                                 ; yield; engine will process request

            ; Fade-in the palette from black to our exported palette.
            ; The meta file defines the fade animation offset label
            ; `_pal_lv1_palette_fade_to_black_relative`.
            ; `_pal_lv1` is the address of the linked palette data (defined by
            ; the exported `pal_lv1_obj.asm`), and the relative offset points at
            ; the precomputed fade frames stored right after the palette.
            ; `palette_fade_reverse` plays them from black to the target
            ; colors, so the screen smoothly fades in.
            lxi d, _pal_lv1 + _pal_lv1_palette_fade_to_black_relative
            call palette_fade_reverse
            ret


; ---------------------------------------------------------------------------
; Knight initialization
; Fills the `knight_data` actor struct (see `.struct actor` in
; `engine/actor/v6_actor_consts.asm`):
;
;   update_ptr / draw_ptr - game callbacks. This sample calls them directly,
;                           but keeping them set makes the struct compatible
;                           with the engine's actor dispatch helpers.
;   status, status_timer  - state machine state; status 0 is the first custom
;                           state, status_timer counts down a timed state.
;                           Not used by this sample's logic.
;   anim_speed, anim_timer, anim_ptr - animation playback state (see
;                           `knight_anim_update`).
;   erase_scr_addr, erase_wh (+ *_old) - screen rectangle the sprite occupied
;                           on the previous frame, used to erase it.
;   pos_x / pos_y         - 16-bit position in 8.8 fixed point:
;                           H = whole pixels, L = sub-pixel fraction.
;   speed_x / speed_y     - signed velocity added to the position each update.
; ---------------------------------------------------------------------------
knight_init:
            ; --- callbacks ----------------------------------------------------
            ; init the knight struct
            lxi h, knight_update
            shld knight_data.update_ptr
            lxi h, knight_draw
            shld knight_data.draw_ptr

            ; --- state machine ------------------------------------------------
            ; status = 0 (custom state 0), status_timer = 0 (no timed state)
            mvi a, 0
            sta knight_data.status
            mvi a, 0
            sta knight_data.status_timer

            ; --- animation ----------------------------------------------------
            ; Start in the idle animation. `anim_ptr` points into the exported
            ; `knight_idle_anim` table; `anim_timer` is increased by
            ; `anim_speed` every update and the animation switches to the next
            ; frame when the timer overflows 8 bits (see `knight_anim_update`).
            mvi a, KNIGHT_ANIM_SPEED_IDLE
            sta knight_data.anim_speed
            mvi a, 0
            sta knight_data.anim_timer
            lxi h, knight_idle_anim
            shld knight_data.anim_ptr

            ; --- rectangle to erase ------------------------------------------
            ; `sprite_erase` expects DE = screen address and HL = width,height,
            ; where H is a packed width (0 - 8px, 1 - 16px, 2 - 24px,
            ; 3 - 32px) and L is the height in pixel lines; as a 16-bit word
            ; that is `width_code<<8 | height`. `actor_draw` refreshes both
            ; fields after every draw, so these values only matter for the very
            ; first erase call and document the sprite's bounding box (16x16).
            lxi h, SPRITE_SCR_ADDR
            shld knight_data.erase_scr_addr
            lxi h, SPRITE_SCR_ADDR
            shld knight_data.erase_scr_addr_old
            lxi h, 1<<8 | 16 ; width=16 (packed code 1), height=16
            shld knight_data.erase_wh
            lxi h, 1<<8 | 16 ; width=16 (packed code 1), height=16
            shld knight_data.erase_wh_old

            ; --- position and velocity ----------------------------------------
            ; 16-bit X/Y in 8.8 fixed point: H = pixels, L = pixel fraction.
            lxi h, KNIGHT_INIT_POS_X ; h = pixels, l = pixel fraction
            shld knight_data.pos_x
            lxi h, KNIGHT_INIT_POS_Y ; h = pixels, l = pixel fraction
            shld knight_data.pos_y
            lxi h, 0
            shld knight_data.speed_x
            shld knight_data.speed_y
            mvi a, 0 ; direction 0 - left, 1 - right
            sta knight_data.dir

            ; --- patch the exported animation tables --------------------------
            ; The exporter stores frame pointers as offsets relative to the
            ; sprite blob `_knight`. `sprite_update_labels` walks every
            ; animation table listed after `knight_preshifted_sprites` and adds
            ; the blob address to each frame pointer, turning the relative
            ; offsets into real addresses the CPU can use. Call it exactly once,
            ; after linking, when the sprite data is at its final address.
            ;   hl - sprite gfx blob address (`_knight`)
            ;   de - ptr to the exported sprite metadata
            ;        (`knight_preshifted_sprites`: preshift count byte, followed
            ;        by word pointers to the animation tables, ended by EOD (0))
            lxi h, _knight
            lxi d, knight_preshifted_sprites
            call sprite_update_labels
            ret


; ---------------------------------------------------------------------------
; Per-frame knight logic (called once per frame from `@main_loop`).
;  1. Convert pressed controls into a speed vector.
;  2. Only if the pressed controls changed, pick the matching animation
;     (idle / run left / run right) and its playback speed.
;  3. If the speed is non-zero, move the knight and clamp it to the room.
;  4. Always advance the current animation by one tick.
; ---------------------------------------------------------------------------
knight_update:
            ; Convert pressed keys into a speed vector.
            ; out: de - speed (d = speed_x, e = speed_y, signed)
            ;      Z flag set (and a = 0) if the action code has not changed
            ;      since the previous update
            call knight_key_handling

            ; de - speed
            ; Save the speed because `knight_anim_set` clobbers DE.
            push d
            ; do not update the animation if the action code hasn't changed
            ; since the last frame: Z flag is set and A = 0 in that case, so
            ; `cnz` (call if not zero) skips the call when the player just
            ; keeps holding the same keys.
            cnz knight_anim_set
            pop d
            ; if speed is zero, don't update the position: `ora e` sets Z only
            ; when both speed_x (d) and speed_y (e) are zero.
            mov a, d
            ora e
            cnz knight_pos_update
            ; Advance the animation timer and, on overflow, the frame pointer.
            ; Always runs, even while standing still (idle animation).
            call knight_anim_update
            ret


; ---------------------------------------------------------------------------
; Reads the engine-provided action code and converts it into a speed vector.
; out:
;   de - speed: d = speed_x (signed, + right / - left),
;               e = speed_y (signed, + up    / - down)
;   Z flag set and a = 0 if the action code is the same as on the previous
;   update; the caller uses that to avoid restarting the animation every
;   frame.
; ---------------------------------------------------------------------------
knight_key_handling:
            ; Read current keyboard action code provided by engine.
            ; Codes are defined in `v6_controls_consts.asm` and are bitwise ORed
            ; together, so several keys can be active at once.
            lda v6_action_code
            mov c, a              ; save action code in C for multi-key checks
            lxi d, 0              ; default speed = 0 (no movement)

@check_key_left:
            ani CONTROL_CODE_LEFT
            jz @check_key_right
            ; set speed_x to negative value for moving left
            mvi d, <(-KNIGHT_SPEED)
            jmp @check_key_up

@check_key_right:
            ; note: A was destroyed by `ani` above, so reload it from C.
            mvi a, CONTROL_CODE_RIGHT
            ana c
            jz @check_key_up
            ; set speed_x to positive value for moving right
            mvi d, KNIGHT_SPEED

@check_key_up:
            ; note: screen Y grows upward in this engine, so +speed_y moves the
            ; sprite up and -speed_y moves it down.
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
            ; Compare the current action code (C) with the one saved on the
            ; previous update (`v6_action_code_old`). `xra c` sets Z = 1 and
            ; A = 0 when both are equal - the "nothing changed" result the
            ; caller of this routine tests with `cnz`.
            lxi h, v6_action_code_old
            mov a, m
            xra c
            ; update the old action code (remember C for the next update)
            mov m, c
            ret


; ---------------------------------------------------------------------------
; Adds the speed vector to the knight's 16-bit position and clamps it to the
; playfield so the sprite never leaves the room.
; in:
;   de - speed (d = speed_x, e = speed_y, signed pixels per update)
; Note: the position is 8.8 fixed point, but this sample only updates the
; high (whole-pixel) byte, so the knight moves in whole pixels.
; ---------------------------------------------------------------------------
knight_pos_update:
            ; scr boundaries for `clamp_m`:
            ;   b = max, c = min (both in pixels)
            ; One tile margin on the left and two tiles on the right so the
            ; 16-pixel-wide sprite stays fully visible:
            ;   min = TILE_WIDTH (16)
            ;   max = ROOM_WIDTH * TILE_WIDTH - TILE_WIDTH * 2
            ; The same limits are applied to both axes below.
            lxi b, (ROOM_WIDTH * TILE_WIDTH - TILE_WIDTH * 2)<<8 | TILE_WIDTH

            ; update pos_x -----------------------------------------------------
            ; `pos_x + 1` is the high byte of the 16-bit position = whole pixels.
            lxi h, knight_data.pos_x + 1
            mov a, m
            add d                 ; signed 8-bit add: speed_x in two's complement
            mov m, a
            call clamp_m          ; clamp M to [c, b]

            ; update pos_y -----------------------------------------------------
            ; HL still points to knight_data.pos_x + 1; advance it by the
            ; struct-field distance to knight_data.pos_y + 1 (two bytes).
            HL_ADVANCE(actor.pos_x + 1, actor.pos_y + 1)
            mov a, m
            add e                 ; signed 8-bit add: speed_y in two's complement
            mov m, a
            call clamp_m          ; clamp M to [c, b]
            ret


; ---------------------------------------------------------------------------
; clamp M register (the byte HL points to) into the unsigned range [C, B].
; in:
;   m - value to clamp
;   c - min
;   b - max
; out:
;   m - clamped value
; uses: a, flags
; ---------------------------------------------------------------------------
clamp_m:
            cmp c
            jnc @check_max        ; value >= min -> check the upper bound
@check_min:
            mov m, c              ; value < min -> clamp to min
            ret
@check_max:
            cmp b
            rc                    ; value < max -> already within the range
            mov m, b              ; value >= max -> clamp to max
            ret



; ---------------------------------------------------------------------------
; Chooses the animation matching the current speed vector and restarts it.
; in:
;   de - speed (d = speed_x, e = speed_y)
; The facing direction is remembered in `knight_data.dir` so pure vertical movement
; keeps the last horizontal facing direction (run_l or run_r).
; ---------------------------------------------------------------------------
knight_anim_set:
            lxi h, knight_data.anim_ptr  ; HL is used to store the new anim ptr
            ; If speed_x and speed_y are both zero -> idle animation.
            mov a, d
            ora e
            jz @idle
            ; Some speed is non-zero. Assume the run playback speed first, then
            ; test whether speed_x is zero (pure vertical movement).
            A_TO_ZERO(0)          ; a = 0, clears flags
            ora d                 ; a = speed_x; Z = (speed_x == 0), S = sign bit
            mvi e, KNIGHT_ANIM_SPEED_RUN
            jz @vertical_move

@horizontal_move:
            ; Default to the left-facing run. If speed_x is negative (S flag is
            ; set, `jm`), keep run_l and remember dir = 0 (left).
            lxi b, knight_run_l_anim
            ; set direction = left (0)
            mvi a, 0
            sta knight_data.dir

            ; S flag is set if speed_x < 0
            jm @set_anim
            ; speed_x > 0 -> face right
            lxi b, knight_run_r_anim
            inr a                 ; a = 1
            sta knight_data.dir
            jmp @set_anim

@vertical_move:
            ; Moving only up/down: keep the last horizontal facing direction.
            ; `CPI_ZERO(0)` is the safe way to test A for zero (sets Z if A=0).
            lxi b, knight_run_l_anim
            lda knight_data.dir
            CPI_ZERO(0)
            jz @set_anim
            lxi b, knight_run_r_anim
            jmp @set_anim

@idle:
            mvi e, KNIGHT_ANIM_SPEED_IDLE
            lxi b, knight_idle_anim

@set_anim:
            ; e  = anim speed
            ; bc = pointer to the chosen animation table
            ; Store the new animation pointer (low byte, high byte) into
            ; knight_data.anim_ptr...
            mov m, c
            HL_ADVANCE(actor.anim_ptr, actor.anim_ptr + 1)
            mov m, b
            ; ...and the playback speed into knight_data.anim_speed.
            HL_ADVANCE(actor.anim_ptr + 1, actor.anim_speed)
            mov m, e
            ret


; ---------------------------------------------------------------------------
; Advances the animation by one tick.
; `actor_anim_update` adds A (anim speed) to the 8-bit timer pointed to by HL;
; when the timer overflows, it follows the signed 16-bit "offset to the next
; frame" stored at the beginning of the current animation record and moves
; `anim_ptr` to the next record. Looping needs no special handling: the last
; frame of every exported animation stores a negative offset that points back
; to the first frame (see `knight_meta.asm`).
; in:
;   a  - anim speed
;   hl - ptr to the animation timer (`knight_data.anim_timer`)
; ---------------------------------------------------------------------------
knight_anim_update:
            lda knight_data.anim_speed
            lxi h, knight_data.anim_timer
            call actor_anim_update
            ret


; ---------------------------------------------------------------------------
; Frame sync, erase, draw.
;  1. `hlt` waits for the engine interruption routine (= next frame start).
;  2. Erase the sprite rectangle recorded by the previous `actor_draw` call.
;  3. Draw the current animation frame at the actor's current position.
;     `actor_draw` updates `erase_scr_addr` / `erase_wh` with the rectangle the
;     sprite actually covers, so the next `sprite_erase` cleans exactly what
;     was drawn.
;
; RAM disk note: the screen buffers (SPRITE_SCR_ADDR = SCR_BUFF1_ADDR = 0xA000)
; are in regular RAM and the knight graphics blob is linked into the program
; as `_knight`, so the RAM disk must be OFF while erasing/drawing - otherwise
; the writes would go to the RAM disk instead of the screen.
; ---------------------------------------------------------------------------
knight_draw:
            ; Synchronize with the frame start. The interruption routine
            ; updates the controls and returns execution to the instruction
            ; after `hlt`.
            hlt

            ; --- erase the sprite at its previous position --------------------
            ; Prepare the arguments for `sprite_erase`:
            ;   de - screen address (low byte = Y row, high byte = X column)
            ;   hl - width,height: h = packed width (0-3 -> 8/16/24/32 px),
            ;                       l = height in pixel lines
            ; `erase_wh` is stored in the word layout `width_code<<8 | height`,
            ; so reading it as two bytes gives d = width code, e = height.
            lxi h, knight_data.erase_wh + 1
            mov d, m                        ; d = width code
            HL_ADVANCE(actor.erase_wh + 1, actor.erase_wh)
            mov e, m                        ; e = height
            push d                          ; keep de = width,height for HL

            ; `erase_scr_addr` is the screen address word: low byte = Y row,
            ; high byte = X column. Read the high byte first, then the low byte,
            ; so de = screen address expected by `sprite_erase`.
            HL_ADVANCE(actor.erase_wh, actor.erase_scr_addr + 1)
            mov d, m                        ; d = X column byte
            HL_ADVANCE(actor.erase_scr_addr + 1, actor.erase_scr_addr)
            mov e, m                        ; e = Y row byte
            pop h                           ; hl = width,height
            ; de - scr addr
            ; hl - width, height
            ; `CALL_RAM_DISK_FUNC` switches the RAM disk OFF for the call and
            ; restores the previous RAM-disk mode afterwards. The screen buffers
            ; are in regular RAM, hence the `RAM_DISK_OFF_CMD` access command.
            CALL_RAM_DISK_FUNC(sprite_erase, RAM_DISK_OFF_CMD)

            ; --- draw the current animation frame ------------------------------
            ; `actor_draw` inputs:
            ;   hl - address of the sprite_get_scr_addr* helper matching the
            ;        number of preshifted copies exported for this sprite.
            ;        `knight_get_scr_addr` is a word in the generated metadata
            ;        holding `sprite_get_scr_addr4` (4 preshifted copies, i.e.
            ;        the frames are pre-rendered for every 2nd pixel of
            ;        horizontal position - see `preshifted_sprites` in
            ;        `assets/sprites/knight.json`);
            ;   a  - RAM disk access command (0 = RAM disk OFF, the graphics
            ;        and the screen are in regular RAM);
            ;   de - address of the actor's `draw_ptr` field. `actor_draw` uses
            ;        it as a handle to find the rest of the actor struct
            ;        (status, pos_x/pos_y, anim_ptr, erase_scr_addr, erase_wh).
            ; On return the current frame is drawn and `erase_scr_addr` /
            ; `erase_wh` describe the rectangle that was drawn.
            lhld knight_get_scr_addr        ; hl = sprite_get_scr_addr4
            A_TO_ZERO(0) ; ram disk access cmd (0 = RAM-disk OFF, data in RAM)
            lxi d, knight_data.draw_ptr     ; de = ptr to actor.draw_ptr
            call actor_draw
            ret


; ---------------------------------------------------------------------------
; Knight actor data
; Declared with the engine's `.struct actor` layout
; (`engine/actor/v6_actor_consts.asm`). Keeping this layout lets the engine
; helpers (`actor_draw`, `actor_anim_update`) and this sample's `knight_*`
; routines share a single block of state.
; ---------------------------------------------------------------------------
knight_data: char
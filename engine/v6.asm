; V6 runtime startup
; Built by ./engine/Makefile. Output is in out\v6.o.

; Include this file and all files it includes at most once
.setting force_once, true


; --- CONSTS -------------------------------------------------------------------
.include "common/v6_consts.asm"
.include "common/v6_level_consts.asm"
.include "actor/v6_actor_consts.asm"
.if V6_CHARS
    .include "char/v6_char_consts.asm"
.endif
.if V6_HERO
    .include "char/hero/v6_hero_consts.asm"
.endif

.if V6_ROOMS
    .include "room/v6_room_consts.asm"
.endif


;--- MACROS --------------------------------------------------------------------
.include "common/v6_macros.asm"
.include "actor/v6_actor_macros.asm"
.if V6_CHARS
    .include "char/v6_char_macros.asm"
.endif
.if V6_HERO
    .include "char/hero/v6_hero_macros.asm"
.endif
.if V6_ROOMS
    .include "room/v6_room_macros.asm"
.endif

;--- RUNTIME DATA -------------------------------------------------------------
.include "v6_runtime_data.asm"


;--- SUBSYSTEMS ---------------------------------------------------------------
.if V6_CONTROLS
    .include "controls/v6_controls.asm"
.endif

.if V6_MUSIC
    .include "sound/v6_sound.asm"
.endif

.if V6_INTERRUPTIONS
    .include "misc/v6_interruption.asm"
.endif

.if V6_FDD
    .include "os/v6_fdd.asm"
.endif

.include "gfx/v6_sprite.asm"
.include "gfx/v6_sprite_draw.asm"
.include "gfx/v6_sprite_draw_onscr.asm"
.include "gfx/v6_sprite_erase.asm"
.include "gfx/v6_sprite_copy_to_scr.asm"
.include "gfx/v6_sprite_draw_invis.asm"
.include "gfx/v6_sprite_copy_to_backbuf.asm"
.include "gfx/v6_tiled_img_draw.asm"
.include "gfx/v6_text_ex_draw.asm"
.include "gfx/v6_tile_draw.asm"
.include "gfx/v6_tilemap_draw.asm"

.include "actor/v6_actor.asm"
.include "actor/v6_actor_draw.asm"


.if V6_CHARS
    .include "char/v6_char.asm"
    .include "char/v6_char_post_macros.asm"
.endif
.if V6_ROOMS
    .include "room/v6_room.asm"
.endif

;
; This is a replacement of the standard V6CLANG crt0 startup.
; To make it happen, opt out for crt0 via -nostdlib, and link v6.o
;
; Responsibilities:
;   2. Zero [__bss_start, __bss_end).
;   3. CALL __entry  (defaults to `main`; override with --defsym=__entry=NAME).
;   4. HLT on return (no exit syscall on bare V6CLANG).
;
; Symbols supplied by the linker script:
;   __bss_start  - first byte of .bss (inclusive)
;   __bss_end    - one-past-last byte of .bss (exclusive)
;   __entry      - C entry point alias (default: main).
;                  Override at link time: -Wl,--defsym=__entry=myStart
;                  The PROVIDE in v6clang.ld makes __entry = main unless --defsym
;                  defines it first.
;
; Symbol supplied by user code:
;   main (or the function named by __entry) - C entry point, normal V6CLANG
;                  calling convention
;
; Calling convention reminder (V6C_CConv):
;   main's return value lands in A (i8) or HL (i16); ignored here.

    .section .text._start, "ax"
    .globl _start
_start:
    DI                       			; Disable interrupts during setup
    LXI SP, STACK_MAIN_PROGRAM_ADDR		; defined via `-D` cli flag

    ; Zero [__bss_start, __bss_end). Empty range is handled correctly
    ; (loop exits immediately when HL == DE).
    LXI H, __bss_start
    LXI D, __bss_end
_crt0_bss_loop:
    MOV A, L
    CMP E
    JNZ _crt0_bss_step       ; L != E -> not done
    MOV A, H
    CMP D
    JZ  _crt0_bss_done       ; H == D and L == E -> done
_crt0_bss_step:
    MVI M, 0                 ; [HL] = 0
    INX H                    ; HL++
    JMP _crt0_bss_loop
_crt0_bss_done:

	; Start with both RAM disks unmapped.
	RAM_DISK_OFF_NO_RESTORE(true, RAM_DISK0_PORT)
	RAM_DISK_OFF_NO_RESTORE()

.if V6_INTERRUPTIONS == 1
    ; set the interrupt routine vector
	mvi a, OPCODE_JMP
	sta INT_ADDR
	lxi h, v6_interruption
	shld INT_ADDR + 1
	ei
.endif

    CALL __entry             ; Run user entry (default: main; override: --defsym=__entry=NAME)

    DI                       ; Disable interrupts before halting
    HLT                      ; Stop the CPU on return

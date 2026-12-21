; Booted by the native floppy firmware at $0100. Only metadata lives in the ROM.
.global main
.include "../../engine/common/v6_consts.asm"
.include "../../engine/common/v6_level_consts.asm"
.include "../../engine/common/v6_macros.asm"
.include "../../engine/os/v6_fdd_macros.asm"
.include "../../engine/controls/v6_controls_consts.asm"
.include "../../engine/actor/v6_actor_consts.asm"
.include "../../engine/char/v6_char_consts.asm"
.include "../../engine/sound/v6_gc_consts.asm"

.include "build/09_fdd_ram-disk/asm/lv0_data_meta.asm"
.include "build/09_fdd_ram-disk/asm/lv0_gfx_meta.asm"
.include "build/09_fdd_ram-disk/asm/goose_meta.asm"
.include "build/09_fdd_ram-disk/asm/skeleton_meta.asm"
.include "build/09_fdd_ram-disk/asm/song01_meta.asm"

; Bank 3 holds all level and sprite blobs; bank 2 holds the song and its
; decoder state. Bank 0 holds the clean background, and bank 1 is the
; working back buffer where the sprites are composed before presentation.
GFX_STACK = RAM_DISK_S3
GFX_MEMORY = RAM_DISK_M3
LEVEL_DATA = 0x8000
LEVEL_GFX = LEVEL_DATA + LV0_DATA_FILE_LEN
GOOSE_GFX = LEVEL_GFX + LV0_GFX_FILE_LEN
SKELETON_GFX = GOOSE_GFX + GOOSE_FILE_LEN
.if SKELETON_GFX + SKELETON_FILE_LEN > 0x10000
    .error "level and sprites exceed RAM disk bank 3"
.endif
.if GC_RUNTIME_DATA_RD + GC_TASKS * (GC_BUFFER_SIZE + GC_STACK_SIZE) + SONG01_FILE_LEN > 0x10000
    .error "song exceeds RAM disk bank 2"
.endif

main:
            ; Start the song before loading graphics to demonstrate that
            ; the native floppy API leaves the music interrupt running.
            lxi h, song_load
            call fdd_load
            jc disk_error
            CALL_RAM_DISK_FUNC(v6_gc_init_song, RAM_DISK_MUSIC, true)
            CALL_RAM_DISK_FUNC(v6_gc_start, RAM_DISK_MUSIC)
            hlt
            lda v6_gc_buffer_idx
            sta music_tick_before_load
            lxi h, file_loads
            mvi e, 4
            call fdd_load_files
            jc disk_error
            lda v6_gc_buffer_idx
            sta music_tick_after_load

            ; Clear the screen, including the 16 rows above the room.
            lxi h, SCR_BUFF0_ADDR
            lxi b, 0
            call mem_erase

            lxi b, LEVEL_DATA
            lxi h, GFX_MEMORY<<8 | GFX_STACK
            call lv0_data_init
            lxi b, LEVEL_GFX
            lxi h, GFX_MEMORY<<8 | GFX_STACK
            call lv0_gfx_init
            call room_unpack
            call room_init_tiles_gfx
            ; Stack reads see the tile bank; ordinary writes see the screen.
            call room_draw_tiles

            ; Seed both off-screen buffers with the room's three sprite planes.
            mvi a, RAM_DISK_S_BACKBUFF2
            call save_room_planes
            mvi a, RAM_DISK_S_BACKBUFF
            call save_room_planes

            lxi h, LEVEL_GFX + _lv0_palette_relative
            mvi a, GFX_STACK
            call copy_palette_request_update

            lxi h, GOOSE_GFX
            lxi d, goose_preshifted_sprites
            call sprite_update_labels
            lxi h, SKELETON_GFX
            lxi d, skeleton_preshifted_sprites
            call sprite_update_labels
            call cast_init

            call cast_draw
            ; The first blit has no previous sprite rectangle to include.
            lxi h, seed_actor_rect
            call for_each_actor

game_loop:
            hlt
            call chars_copy_to_scr
            call chars_update
            ; Restore every old rectangle off-screen before drawing new ones.
            lxi h, restore_actor_background
            call for_each_actor
            call cast_draw
            jmp game_loop

save_room_planes:
            lxi d, SCR_BUFF1_ADDR
            lxi h, 0 ; destination end wraps at $10000
            lxi b, SCR_BUFF_LEN * 3
            jmp mem_copy_to_ram_disk

disk_error:
            di
            call v6_gc_pause
            ; Set a red border to make a missing/unreadable resource visible.
            mvi a, PORT0_OUT_OUT
            out 0
            xra a
            out 2
            mvi a, 7
            out 0x0c
            hlt

.global music_tick_before_load, music_tick_after_load
music_tick_before_load: .byte 0
music_tick_after_load:  .byte 0

file_loads:
            FDD_LOAD_PARAMS(LV0_DATA_FILENAME_PTR, GFX_STACK, LEVEL_DATA, LV0_DATA_FILE_LEN)
            FDD_LOAD_PARAMS(LV0_GFX_FILENAME_PTR, GFX_STACK, LEVEL_GFX, LV0_GFX_FILE_LEN)
            FDD_LOAD_PARAMS(GOOSE_FILENAME_PTR, GFX_STACK, GOOSE_GFX, GOOSE_FILE_LEN)
            FDD_LOAD_PARAMS(SKELETON_FILENAME_PTR, GFX_STACK, SKELETON_GFX, SKELETON_FILE_LEN)
song_load:
            FDD_LOAD_PARAMS(SONG01_FILENAME_PTR, RAM_DISK_S2, _gc_song_data, SONG01_FILE_LEN)

.include "characters.asm"
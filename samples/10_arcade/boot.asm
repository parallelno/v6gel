.include "../../engine/common/v6_consts.asm"
.include "../../engine/common/v6_macros.asm"
.include "../../engine/os/v6_fdd_macros.asm"
.include "../../engine/sound/v6_gc_consts.asm"
.include "build/10_arcade/asm/goose_meta.asm"
.include "build/10_arcade/asm/skeleton_meta.asm"
.include "build/10_arcade/asm/fx_meta.asm"
.include "build/10_arcade/asm/signal_shift_meta.asm"
.include "build/10_arcade/scenes.asm"

.global arcade_boot, arcade_scene, arcade_present, arcade_compose
.global pose_data, rect_old, rect_new, scene_ready, scene_buffer

POSE_COUNT = 7
RECT_SIZE = 4
GOOSE_GFX = 0x8000
SKELETON_GFX = GOOSE_GFX + GOOSE_FILE_LEN
FX_GFX = SKELETON_GFX + SKELETON_FILE_LEN
.if FX_GFX + FX_FILE_LEN > 0x10000
    .error "sprite graphics exceed RAM disk bank 3"
.endif
.if GC_RUNTIME_DATA_RD + GC_TASKS * (GC_BUFFER_SIZE + GC_STACK_SIZE) + SIGNAL_S_FILE_LEN > 0x10000
    .error "song exceeds RAM disk bank 2"
.endif

arcade_boot:
            ; C's stack grows below VRAM; IRQs use the engine's separate stack.
            lxi sp, 0x7ffe
            lxi h, song_load
            call fdd_load
            jc disk_error
            CALL_RAM_DISK_FUNC(v6_gc_init_song, RAM_DISK_MUSIC, true)
            CALL_RAM_DISK_FUNC(v6_gc_start, RAM_DISK_MUSIC)
            lxi h, sprite_loads
            mvi e, 3
            call fdd_load_files
            jc disk_error
            lxi h, GOOSE_GFX
            lxi d, goose_preshifted_sprites
            call sprite_update_labels
            lxi h, SKELETON_GFX
            lxi d, skeleton_preshifted_sprites
            call sprite_update_labels
            lxi h, FX_GFX
            lxi d, fx_preshifted_sprites
            call sprite_update_labels
            jmp main

; A = title (0) or stage (1..3), as passed by V6CLANG.
arcade_scene:
            sta @loaded + 1
            push psw
            xra a
            sta scene_ready
            pop psw
            add a
            add a
            lxi h, scene_table
            mov e, a
            mvi d, 0
            dad d
            mov e, m
            inx h
            mov d, m
            inx h
            mov a, m
            inx h
            mov h, m
            mov l, a
            push h
            xchg
            call fdd_load
            jc disk_error
            lxi d, scene_buffer
            lxi b, SCR_ADDR
            call dzx0
            mvi a, RAM_DISK_S_BACKBUFF2
            call save_scene_planes
            mvi a, RAM_DISK_S_BACKBUFF
            call save_scene_planes
            pop h
            lxi d, v6_palette
            lxi b, PALETTE_LEN
            call mem_copy
            mvi a, PALETTE_UPD_REQ_YES
            sta v6_palette_update_request
            lxi h, rect_old
            lxi b, rect_end
            call mem_erase
@loaded:
            mvi a, 0
            inr a
            sta scene_ready
            ret

save_scene_planes:
            lxi d, SCR_BUFF1_ADDR
            lxi h, 0
            lxi b, SCR_BUFF_LEN * 3
            jmp mem_copy_to_ram_disk

; Restore every prior rectangle before drawing ANY new sprite, so overlapping
; actors never erase each other. Keep both lists for the next screen blit.
arcade_compose:
            lxi h, rect_new
            mvi a, POSE_COUNT
@restore:
            push psw
            mov e, m
            inx h
            mov d, m
            inx h
            mov c, m
            inx h
            mov b, m
            inx h
            push h
            mov a, c
            ora a
            jz @skip
            mov h, b
            mov l, c
            call sprite_copy_to_back_buff_v
@skip:
            pop h
            pop psw
            dcr a
            jnz @restore
            lxi h, rect_new
            lxi d, rect_old
            lxi b, RECT_SIZE * POSE_COUNT
            call mem_copy
            lxi h, pose_data
            lxi d, rect_new
            mvi a, POSE_COUNT
@draw:
            push psw
            push d
            push h
            inx h
            inx h
            inx h
            mov a, m
            ora a
            jz @hidden
            add a
            lxi h, frame_table - 2
            mov e, a
            mvi d, 0
            dad d
            mov e, m
            inx h
            mov d, m
            pop h
            push h
            push d
            call sprite_get_scr_addr4
            pop h
            call sprite_get_addr
            CALL_RAM_DISK_FUNC(sprite_draw_vm, RAM_DISK_S3 | RAM_DISK_M_BACKBUFF | RAM_DISK_M_AF)
            jmp @save
@hidden:
            lxi b, 0
            lxi d, 0
@save:
            pop h
            xthl
            mov m, c
            inx h
            mov m, b
            inx h
            mov m, e
            inx h
            mov m, d
            inx h
            xchg
            pop h
            lxi b, 4
            dad b
            pop psw
            dcr a
            jnz @draw
            ret

arcade_present:
            hlt
            lxi h, rect_old
            mvi a, POSE_COUNT * 2
@blit:
            push psw
            mov e, m
            inx h
            mov d, m
            inx h
            mov c, m
            inx h
            mov b, m
            inx h
            push h
            mov a, c
            ora a
            jz @skip
            call sprite_copy_to_scr_v
@skip:
            pop h
            pop psw
            dcr a
            jnz @blit
            ret

disk_error:
            di
            call v6_gc_pause
            mvi a, PORT0_OUT_OUT
            out 0
            xra a
            out 2
            mvi a, 7
            out 0x0c
            hlt

scene_table:
            .word title_load, TITLE_palette, deck1_load, DECK1_palette
            .word deck2_load, DECK2_palette, deck3_load, DECK3_palette
title_load: FDD_LOAD_PARAMS(TITLE_name, RAM_DISK_OFF_CMD, scene_buffer, TITLE_LEN)
deck1_load: FDD_LOAD_PARAMS(DECK1_name, RAM_DISK_OFF_CMD, scene_buffer, DECK1_LEN)
deck2_load: FDD_LOAD_PARAMS(DECK2_name, RAM_DISK_OFF_CMD, scene_buffer, DECK2_LEN)
deck3_load: FDD_LOAD_PARAMS(DECK3_name, RAM_DISK_OFF_CMD, scene_buffer, DECK3_LEN)
song_load:  FDD_LOAD_PARAMS(SIGNAL_S_FILENAME_PTR, RAM_DISK_S2, _gc_song_data, SIGNAL_S_FILE_LEN)
sprite_loads:
            FDD_LOAD_PARAMS(GOOSE_FILENAME_PTR, RAM_DISK_S3, GOOSE_GFX, GOOSE_FILE_LEN)
            FDD_LOAD_PARAMS(SKELETON_FILENAME_PTR, RAM_DISK_S3, SKELETON_GFX, SKELETON_FILE_LEN)
            FDD_LOAD_PARAMS(FX_FILENAME_PTR, RAM_DISK_S3, FX_GFX, FX_FILE_LEN)

; A preshifted animation frame has a two-byte link and four sprite pointers.
FRAME = 10
frame_table:
            .word goose_idle_anim, goose_idle_anim + FRAME
            .word goose_run_r_anim, goose_run_r_anim + FRAME
            .word goose_run_l_anim, goose_run_l_anim + FRAME
            .word skeleton_run_r_anim, skeleton_run_r_anim + FRAME
            .word skeleton_run_r_anim + FRAME * 2, skeleton_run_r_anim + FRAME * 3
            .word skeleton_run_l_anim, skeleton_run_l_anim + FRAME
            .word skeleton_run_l_anim + FRAME * 2, skeleton_run_l_anim + FRAME * 3
            .word fx_spin_anim, fx_spin_anim + FRAME, fx_spin_anim + FRAME * 2

.pack
scene_ready: .storage 1
pose_data:  .storage 4 * POSE_COUNT
rect_old:   .storage RECT_SIZE * POSE_COUNT
rect_new:   .storage RECT_SIZE * POSE_COUNT
rect_end:
scene_buffer: .storage SCENE_BUFFER_LEN
.endpack

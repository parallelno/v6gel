; ------------------------------------------------------------------------------
; Sample-specific constants for 08_sprite_anim
; ------------------------------------------------------------------------------

; Animation playback speed. (the less the slower, 0-255)
; Every game update (once per frame in this sample) `anim_speed` is added to
; the 8-bit `anim_timer`. When the timer overflows 256, the animation advances
; to its next frame. So the number of updates per animation frame is
; 256 / speed:
;   speed = 5  -> a new frame about every 51 updates (slow idle, ~1 fps)
;   speed = 50 -> a new frame about every 5 updates  (running, ~10 fps)
; 0 freezes the animation; 255 changes the frame almost every update.
KNIGHT_ANIM_SPEED_IDLE	= 5
KNIGHT_ANIM_SPEED_RUN	= 50

; Initial knight position, 16-bit 8.8 fixed point:
;   H = whole pixels, L = sub-pixel fraction (kept 0 here)
; 128<<8 | 0 = 0x8000 -> 128 pixels, fraction 0
KNIGHT_INIT_POS_X = 128<<8 | 0 ; h = pixels, l - pixel fraction
KNIGHT_INIT_POS_Y = 128<<8 | 0 ; h = pixels, l - pixel fraction

; Movement speed in whole pixels per update (one update = one frame here).
; Added to the whole-pixel byte of pos_x/pos_y as a signed 8-bit value:
;   +speed_x = right, -speed_x = left
;   +speed_y = up on screen, -speed_y = down
; (screen Y grows upward in this engine)
KNIGHT_SPEED = 2 ; 2 pixels per update
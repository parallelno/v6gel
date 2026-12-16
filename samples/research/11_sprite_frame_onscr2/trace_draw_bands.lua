-- =============================================================================
-- 11_sprite_frame_onscr2 - draw_bands execution tracer
--
-- Prints what the band renderer decides for every band of one frame and stops
-- the emulator (Break()) at the exit of draw_bands.
--
-- Traced points (samples/11_sprite_frame_onscr2/renderer_onscr.asm):
--
-- print() goes to the "v6emul" Output channel. Every traced frame ends with a
-- Break(), so one trace run covers exactly one frame;
-- resume (F5) to trace the next one.
-- =============================================================================

local pc = GetPC()


if pc == draw_bands then
    local frame = GetByteGlobal(frame_counter)
    print(string.format("============ draw_bands (frame_counter=%d) ============", frame))
    return
end


if pc == render_beam_exit then
    local total = GetByteGlobal(total_cost)
                + GetByteGlobal(total_cost + 1) * 256
    local rendered_bands_v = GetByteGlobal(rendered_bands)
    local overlapped_bands_v = GetByteGlobal(overlapped_bands)
    local skipped_bands_v = GetByteGlobal(skipped_bands)

    print(string.format("render_beam_exit: rendered_bands=%d overlapped_bands=%d, skipped_bands_v=%d, total_cost=%d",
        rendered_bands_v, overlapped_bands_v, skipped_bands_v, total_cost))
    Break()
    return
end


if pc == render_band then
    local band_y = GetByteGlobal(render_beam_band_y + 1)
    local band_y_in_timer = GetC()
    local timer  = GetA()
    local cost   = GetB()
    local cy = GetFlagC()

    if cy then
        print(string.format("render_band: band_y=%d, timer (%d) < band_y_in_timer (%d)]",
            band_y, timer, band_y_in_timer))
    else
        timer = timer + cost
        print(string.format("render_band: band_y=%d, timer (%d) - cost (%d) (%d) > band_y_in_timer (%d)]",
            band_y, timer, cost, timer-cost, band_y_in_timer))
    end
    return
end


if pc == beam_overlaps then
    local band_y = GetByteGlobal(render_beam_band_y + 1)
    local band_y_in_timer = GetC()
    local timer  = GetA()
    local cost   = GetB()

    timer = timer + cost
    print(string.format("beam_overlaps: band_y=%d, timer (%d) - cost (%d) (%d) > band_y_in_timer (%d)]",
        band_y, timer, cost, timer-cost, band_y_in_timer))
    return
end

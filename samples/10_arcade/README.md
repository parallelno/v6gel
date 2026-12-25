# Signal Shift (`10_arcade`)

Catch falling signal packets in a relay station while dodging maintenance
drones. Catch ten packets to clear each stage: Garden Relay, Freight Relay,
and Vault Relay. Let a packet fall
through the bottom or touch an active drone and you lose a life. You have three
lives; the packet count for the current stage survives a lost life.

| Key | Action |
|---|---|
| Left / Right | Move along a platform |
| Up / Down | Climb a ladder |
| Space | Start, briefly stun nearby drones on your row, or restart after the game ends |

Build from the repository root with `make -C samples/10_arcade`. The bootable
floppy is `build/10_arcade/10_arcade.fdd`; add `run` to launch it in Devector.
The intermediate ROM contains the program, not the graphics or music.
Use a `v6fdd` build supporting `--boot`, as in
[sample 09](../09_fdd_ram-disk/README.md). For manual boot, mount the image in
drive A with the stock 2 KiB boot ROM. Hold F1+F2 during reset (F11), then
release the keys and restart (F12).

## Graphics and rendering

[`scenes.py`](assets/scenes.py) combines tiles from the shared village and
dungeon sheets with new artwork for the title and three stages. `make assets`
generates PNG previews, planar screen bytes, and ZX0-compressed floppy
resources. The same generator produces the ladder and emitter coordinates
used by the C game logic, so the artwork and collision grid stay aligned.
The standard `v6export` sprite exporter produces masked, preshifted animation
frames for the shared goose and skeleton and the new packet and pulse sprites.

The renderer follows sample 09: RAM disk bank 0 stores the clean background,
bank 1 holds the working back buffer, bank 2 stores the music, and bank 3
holds the sprite graphics. Each render restores the previous sprite
rectangles from the clean background before drawing any new sprites. After
the next video interrupt, the renderer blits the affected rectangles from
the working buffer to the screen. C keeps the 8-pixel collision grid but moves
the visible sprites in 2-pixel steps and selects their animation frames.

## Music

The sample uses one AY-3-8910 chip. The original loop is rendered by
[`compose.py`](assets/music/compose.py), converted to a 50 Hz YM register dump,
and bundled as [`signal_shift.ym`](assets/music/signal_shift.ym). The v6gel
asset pipeline packs the YM file for the engine's looping music player. The
converter is not required for a normal build.

To regenerate the music on Windows, run these commands from the repository
root. The conversion uses the Demucs FT profile from
`convert_one_demucs_tf_one_chip_ay.bat`, with `convert` to write the YM file
and `--chips 1` to target the first chip.

```powershell
python samples\10_arcade\assets\music\compose.py signal_shift.wav
& C:\Work\Programming\audio2ay3\.venv\Scripts\python.exe -m audio2ay3 convert signal_shift.wav `
    -o samples\10_arcade\assets\music\signal_shift.ym --separation demucs-ft `
    --chips 1 --noise-volume 1.0 --vocals lead --vibrato vocals
```

## Smoke test

Use the repository's `test-fdd` Python extra for the MessagePack dependency.
With a v6emul build supporting IPC v2, run:

```powershell
make -C samples/10_arcade test
```

The test boots through the stock firmware, checks the title bytes, verifies
2-pixel motion and background restoration, and exercises all three stages.
It saves emulator captures as `smoke-title.png` and `smoke-deck1.png` through
`smoke-deck3.png` in the build directory.

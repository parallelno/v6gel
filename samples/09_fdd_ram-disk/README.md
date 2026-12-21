# 09 — Floppy to RAM disk

Use the arrow keys to move the goose around the first room from sample 06.
Four skeletons patrol different lanes and turn around at the screen edges.
The sample plays “8-Bit Nostalgia” from sample 03.

## Build

Run `make` in this folder, or run `make -f samples/09_fdd_ram-disk/Makefile`
from the repository root. The Makefile uses the repository's `v6export`
pipeline and `engine/Makefile`, then calls `v6fdd` to package the image.
Tool paths can be set through `V6ASM`, `V6CLANG`, and `V6FDD`.
Use a `V6FDD` build that supports `--boot`. If the installed tool
doesn't list it in `v6fdd --help`, build `cargo build --release -p v6fdd`
in the `v6asm` checkout and pass `V6FDD=<path-to-built-v6fdd>` to `make`.

The output directory, `build/09_fdd_ram-disk`, contains the game ROM and
`09_fdd_ram-disk.fdd`. The stock firmware loads the game directly from the
floppy's boot area; the game starts the music and then reads the graphics
from the disk directory. The directory
contains `LV0_DATA.BIN`, `LV0_GFX.BIN`, `GOOSE.BIN`, `SKELETON.BIN`, and
`SONG01.BIN`. There is no RDS, `APP.COM`, or RAM-disk formatting prompt.

## Run

Use `make run` to build the disk and open it in Devector. The target uses
the stock 2 KiB `boot/boots.bin` firmware from the Devector installation
and keeps its settings separate from your usual Devector settings. Set
`DEVECTOR` if the executable is installed outside the repository's tools.

To boot manually in V6EMUL, select `default1` and mount the image as drive A.
If you need to trigger the boot manually in either emulator, hold F1+F2
during Reset (F11) to load the game, then release the keys and Restart (F12)
to run it from RAM.

## How the sample works

The RAM disk is banked memory. The engine reads floppy sectors using the
WD1793 controller and copies each file into its assigned bank. It starts
music before reading the graphics, with frame interrupts left enabled:

| Bank on RAM disk 1 | Contents |
| --- | --- |
| 0 | Clean copy of the room's three sprite planes |
| 1 | Working back buffer: the room and the current sprites, composed off-screen |
| 2 | Song data and the GigaChad player's decoder buffers |
| 3 | Room data, room tiles and palette, goose frames, and skeleton frames |

The animation tables and other metadata are assembled into the executable.
At startup the sample fixes up their relative offsets to point into bank 3.
The sprite blitter uses **stack mapping** to read graphics from bank 3 and
**memory mapping** to write them into the working back buffer. The goose and
all four skeletons occupy slots in the engine's `chars_runtime_data` pool.
Each frame restores the old sprite rectangles from bank 0, then draws all
sprites into bank 1. At the next video interrupt, the engine copies the
combined old and new rectangles to the screen. The display never shows the
intermediate erase pass.

The goose uses the existing bird sheet. `assets/skeleton.png` is cropped from
the existing skeleton sheet and recolored to work with the room's palette.

## Headless verification

Install the optional test dependency in the project's environment with
`uv pip install -e ".[test-fdd]"` from the repository root. Run `make test`
in this folder. It uses `V6EMUL` to check the floppy's contents, compare the
loaded bytes in the RAM-disk banks, send a Right-arrow input, observe all
four mobs bouncing, and check that the music player advances. It saves
`smoke.png` in the output directory.

The test uses the stock ROM to load the packaged game without injecting the
game or assets, confirms the game is already in RAM, then requests Restart.
`make boot-smoke` runs just the startup, rendering, and music checks and
saves `smoke.bmp`. Both targets use the optional test dependency and default
to `BOOT_ROM=default1`; set `BOOT_ROM` to the path to `boots.bin` if the
emulator cannot resolve the preset.
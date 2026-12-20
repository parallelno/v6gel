# 09 — Floppy to RAM disk

Use the arrow keys to move the goose around the first room from sample 06.
Four skeletons patrol different lanes and turn around at the screen edges.
The sample plays “8-Bit Nostalgia” from sample 03.

## Build

Run `make` in this folder, or run `make -f samples/09_fdd_ram-disk/Makefile`
from the repository root. The Makefile uses the repository's `v6export`
pipeline and `engine/Makefile`, then calls `v6fdd` to package the image.
Tool paths can be set through `V6ASM`, `V6CLANG`, `V6FDD`, and `V6EMUL`.
The boot template defaults to `res/fdd/rds308.fdd` beside `V6EMUL`; set
`FDD_TEMPLATE` to an explicit RDS 3.08 image if your installation doesn't
include it there.

The output directory, `build/09_fdd_ram-disk`, contains the linked `.rom`
and the `.fdd` image. The disk contains `LV0_DATA.BIN`, `LV0_GFX.BIN`,
`GOOSE.BIN`, `SKELETON.BIN`, and `SONG01.BIN`. It also contains the ROM bytes
as `APP.COM`, the executable name RDS expects, and an `AUTOEXEC.BAT` that
launches it from drive A. Mount the image as drive A and initialize the RAM
disk when RDS prompts on first boot. If RDS is already running or does not
execute the batch file, run `A:APP` from its prompt.

## How the sample works

The RAM disk is banked memory. The engine copies each file from the floppy's
OS transfer buffer into its assigned bank:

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

The integration test starts RDS and `APP.COM` through the emulator's IPC
interface, then lets the sample read its own resources from the mounted
floppy. It does not test the hardware boot-ROM handoff. To try that path,
run `make boot-smoke`. A fresh RAM disk may require interactive initialization
before RDS can launch the sample, which the headless boot check does not do.
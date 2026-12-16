# v6gel — samples/08_sprite_anim Makefile
#
#   Demonstrates sprite animation (sprite frames over time).
#
# It exports this sample's assets (via v6export), assembles the v6 engine
# library (with this sample's subsystem flags) and main.asm, links everything
# into a .rom with clang, and can launch it in an emulator.

# Run it from the repository root or from this folder:
#
#   make                 # export assets + assemble + link -> build/08_sprite_anim/08_sprite_anim.rom
#   make assets          # only (re)export this sample's assets
#   make run             # build and launch the ROM in the emulator
#   make engine          # only rebuild the engine library
#   make clean           # remove this sample's build output
#
# Override any tool path or define on the command line or via the environment:
#
#   make V6ASM=/custom/v6asm DEVECTOR=/custom/emulator
#   make V6_CONTROLS=0
#
# ---------------------------------------------------------------------------

.PHONY: all assets engine run rom clean help

# --- platform detection ----------------------------------------------------
ifeq ($(OS),Windows_NT)
    EXE      := .exe
    VENV_BIN := .venv/Scripts
    mkdir = @if not exist "$(subst /,\\,$1)" mkdir "$(subst /,\\,$1)"
    rmdir = @if exist "$(subst /,\\,$1)" rmdir /s /q "$(subst /,\\,$1)"
else
    EXE      :=
    VENV_BIN := .venv/bin
    mkdir = @mkdir -p $1
    rmdir = @rm -rf $1
endif

# --- locate the repository root from this makefile's own path --------------
# Makes the file work whether invoked from the repo root (-f) or from here.
SAMPLE_DIR := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))
ROOT_DIR   := $(abspath $(SAMPLE_DIR)/../..)

# --- tools (overridable) ---------------------------------------------------
V6ASM   ?= $(ROOT_DIR)/tools/v6asm/v6asm$(EXE)
V6CLANG     ?= $(ROOT_DIR)/tools/v6clang/bin/clang$(EXE)
READELF ?= $(ROOT_DIR)/tools/v6clang/bin/llvm-readelf$(EXE)
DEVECTOR     ?= $(ROOT_DIR)/tools/devector/devector$(EXE)
# Prefer the project-local .venv interpreter (created by `make venv` in the repo
# root) when it exists, otherwise fall back to whatever `python` is on PATH.
PYTHON  ?= $(if $(wildcard $(ROOT_DIR)/$(VENV_BIN)/python$(EXE)),$(ROOT_DIR)/$(VENV_BIN)/python$(EXE),python)

# Make the v6gel pipeline package importable for the asset exports (mirrors the
# root Makefile's `export PYTHONPATH := scripts`).
export PYTHONPATH := $(ROOT_DIR)/scripts

# --- sample settings (overridable) --------------------------------------------
STACK_MAIN_PROGRAM_ADDR ?= 0x100
V6_INTERRUPTIONS        ?= 1
V6_CONTROLS             ?= 1
V6_CHARS                ?= 1
# Rooms and hero are engine subsystems this sample does not use. They still have
# to be given a value: main.asm and the engine consts/macros it .includes test
# them with `.if V6_ROOMS` / `.if V6_HERO`, and v6asm errors on an undefined
# symbol inside `.if` (and rejects an empty `-D NAME=`). The engine's own
# Makefile defaults them to 0 as well.
V6_ROOMS                ?= 0
V6_HERO                 ?= 0

TARGET := -target i8080-unknown-v6clang

# --- project paths ------------------------------------------------------------
PROJECT_NAME := $(notdir $(SAMPLE_DIR))
OUT_DIR      := $(ROOT_DIR)/build/$(PROJECT_NAME)
OUT_ROM      := $(OUT_DIR)/$(PROJECT_NAME).rom
MAIN_OBJ     := $(OUT_DIR)/main/main.o

# main.asm includes its generated assets and the engine via paths relative to
# the repository root (e.g. "build/08_sprite_anim/sprites/asm/knight_meta.asm"),
# so the asset export and the main assembly both run from ROOT_DIR. OUT_REL is
# OUT_DIR expressed relative to ROOT_DIR for those recipes.
OUT_REL      := build/$(PROJECT_NAME)

V6_DIR       := $(OUT_DIR)/v6
V6_OBJ       := $(V6_DIR)/v6.o
V6_SYMTAB    := $(V6_OBJ).symtab
ENGINE_DIR   := $(ROOT_DIR)/engine
# Every engine source, nested dirs included (e.g. engine/char/hero/), so the
# engine object is rebuilt when any of them changes.
ENGINE_SRCS  := $(wildcard $(ENGINE_DIR)/*.asm) $(wildcard $(ENGINE_DIR)/*/*.asm) $(wildcard $(ENGINE_DIR)/*/*/*.asm)

# Every assembler source the main file .includes: main.asm itself, this sample's
# game_consts.asm and chars/**.asm, plus the engine consts & macros. All of them
# are prerequisites of MAIN_OBJ (see the MAIN_OBJ rule) because an .include can
# add or drop symbols in the object - e.g. the KNIGHT_VERT_ID reference that is
# guarded by `.if V6_ROOMS`. Without that dependency make keeps linking a stale
# main.o that still references a symbol the current sources no longer define.
SAMPLE_SRCS  := $(wildcard $(SAMPLE_DIR)/*.asm) \
                $(wildcard $(SAMPLE_DIR)/*/*.asm) \
                $(wildcard $(SAMPLE_DIR)/*/*/*.asm)

# Feature flags forwarded to engine/Makefile.
V6_DEFS := \
    V6_CONTROLS=$(V6_CONTROLS) \
    V6_INTERRUPTIONS=$(V6_INTERRUPTIONS) \
    V6_CHARS=$(V6_CHARS) \
    V6_ROOMS=$(V6_ROOMS) \
    V6_HERO=$(V6_HERO) \
    STACK_MAIN_PROGRAM_ADDR=$(STACK_MAIN_PROGRAM_ADDR)

# --- assets -------------------------------------------------------------------
# export_asset <meta.json> <asset-out-dir-relative-to-root> [extra flags]
# Runs from ROOT_DIR (so generated ASM uses root-relative paths) and emits
# <dir>/asm, <dir>/manifests and <dir>/bin, assembling <name>.o into bin.
define export_asset
	@echo === samples/08_sprite_anim: Export $(notdir $(1)) ===
	cd "$(ROOT_DIR)" && $(PYTHON) -m v6gel.cli.v6export "$(1)" \
	    -o "$(2)/asm" \
	    --manifest-dir "$(2)/manifests" \
	    --bin-dir "$(2)/bin" \
	    --asm "$(V6ASM)" \
	    --temp "build/temp/" \
	    --emit-asm \
	    --emit-obj \
	    $(3)
endef

# Palette and knight sprite (image + animation sequences).
pal_lv1_JSON  := $(SAMPLE_DIR)/assets/palettes/pal_lv1.json
pal_lv1_REL   := $(OUT_REL)/palettes
pal_lv1_DIR   := $(ROOT_DIR)/$(pal_lv1_REL)
pal_lv1_OBJ   := $(pal_lv1_DIR)/bin/pal_lv1.o

knight_JSON   := $(SAMPLE_DIR)/assets/sprites/knight.json
knight_REL    := $(OUT_REL)/sprites
knight_DIR    := $(ROOT_DIR)/$(knight_REL)
knight_OBJ    := $(knight_DIR)/bin/knight.o

ASSET_OBJS := $(knight_OBJ) $(pal_lv1_OBJ)

# ------------------------------------------------------------------------------
all: $(OUT_ROM) ## Export assets, assemble + link the sample ROM.

## assets: (re)export this sample's assets via v6export.
assets: $(ASSET_OBJS)

$(pal_lv1_OBJ): $(pal_lv1_JSON)
	$(call export_asset,$(pal_lv1_JSON),$(pal_lv1_REL))

$(knight_OBJ): $(knight_JSON)
	$(call export_asset,$(knight_JSON),$(knight_REL))

## engine: assemble the v6 engine library.
engine: $(V6_OBJ)

$(V6_OBJ): $(ENGINE_SRCS)
	@echo === samples/08_sprite_anim: Build the v6 library ===
	cd "$(ENGINE_DIR)" && $(MAKE) engine symbols \
	    V6ASM=$(V6ASM) READELF=$(READELF) \
	    V6_OBJ=$(V6_OBJ) \
	    $(V6_DEFS)

## rom: assemble main.asm and link it with the engine and assets into the ROM.
rom: $(OUT_ROM)

# main.asm .includes its local sources (game_consts.asm, chars/**.asm), the
# engine consts/macros and the generated *_meta.asm files (exported together with
# the asset objects), so depend on all of them: a changed .include has to
# re-assemble main.o.
# The assembler's -g records source locations for main.asm symbols, including
# constants such as ANIM_DEF_R. If adding -g to an existing build, run
# `make clean` and then `make`: changing flags alone won't rebuild main.o.
$(MAIN_OBJ): $(SAMPLE_SRCS) $(ENGINE_SRCS) $(ASSET_OBJS)
	$(call mkdir,$(dir $(MAIN_OBJ)))
	@echo === samples/08_sprite_anim: Assemble the main file ===
	cd "$(ROOT_DIR)" && "$(V6ASM)" "$(SAMPLE_DIR)/main.asm" \
	    -D STACK_MAIN_PROGRAM_ADDR=$(STACK_MAIN_PROGRAM_ADDR) \
	    -D V6_ROOMS=$(V6_ROOMS) \
	    -D V6_HERO=$(V6_HERO) \
	    -o "$(MAIN_OBJ)" -f obj -g

# With -g, v6clang writes both the runnable .rom and a companion .elf with
# debug information. In the VS Code *.project.json, set run.executable to the
# .rom and run.debugArtifact to the matching .elf. The extension uses the ELF
# for Ctrl-hover and Go to Definition, not the ROM or the .map files.
$(OUT_ROM): $(MAIN_OBJ) $(V6_OBJ) $(ASSET_OBJS)
	$(call mkdir,$(OUT_DIR))
	@echo === samples/08_sprite_anim: Linking ===
	"$(V6CLANG)" $(TARGET) -nostdlib -O2 \
	    "$(MAIN_OBJ)" \
	    "$(V6_OBJ)" \
	    $(foreach o,$(ASSET_OBJS),"$(o)") \
	    -Wl,-Map,"$(OUT_DIR)/$(PROJECT_NAME).map" \
	    -Wl,--v6clang-constants-map,"$(OUT_DIR)/$(PROJECT_NAME).constants.map" \
	    -o "$(OUT_ROM)" -g
	@echo Linking output to: $(OUT_ROM)

## run: build the ROM and launch it in the emulator.
run: $(OUT_ROM)
	@echo === samples/08_sprite_anim: Run the ROM in the emulator ===
	@echo Running: $(DEVECTOR) $(OUT_ROM)
	"$(DEVECTOR)" "$(OUT_ROM)"

## clean: remove this sample's build output (ROM, assets and engine object).
clean:
	$(call rmdir,$(OUT_DIR))

## help: list the available targets.
help:
	@echo samples/08_sprite_anim make targets:
	@echo.
	@echo   all      Export assets, assemble + link the sample ROM (default)
	@echo   assets   (Re)export this sample's assets via v6export
	@echo   engine   Assemble the v6 engine library only
	@echo   rom      Assemble main.asm and link the ROM
	@echo   run      Build the ROM and launch it in the emulator
	@echo   clean    Remove this sample's build output
	@echo   help     Show this message
	@echo.
	@echo Override a tool path, e.g.:  make run V6ASM=/path/to/v6asm
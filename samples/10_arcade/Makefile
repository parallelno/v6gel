.DEFAULT_GOAL := all

ifeq ($(OS),Windows_NT)
    EXE := .exe
    VENV_BIN := .venv/Scripts
    mkdir = @if not exist "$(subst /,\,$1)" mkdir "$(subst /,\,$1)"
else
    VENV_BIN := .venv/bin
    mkdir = @mkdir -p "$1"
endif

SAMPLE_DIR := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))
ROOT_DIR := $(abspath $(SAMPLE_DIR)/../..)
OUT_REL := build/10_arcade
OUT_DIR := $(ROOT_DIR)/$(OUT_REL)
V6ASM ?= $(ROOT_DIR)/tools/v6asm/v6asm$(EXE)
V6FDD ?= $(ROOT_DIR)/tools/v6asm/v6fdd$(EXE)
V6CLANG ?= $(ROOT_DIR)/tools/v6clang/bin/clang$(EXE)
V6EMUL ?= $(ROOT_DIR)/tools/v6emul/v6emul$(EXE)
DEVECTOR ?= $(ROOT_DIR)/tools/devector/devector$(EXE)
BOOT_ROM ?= default1
PYTHON ?= $(if $(wildcard $(ROOT_DIR)/$(VENV_BIN)/python$(EXE)),$(ROOT_DIR)/$(VENV_BIN)/python$(EXE),python)
export PYTHONPATH := $(ROOT_DIR)/scripts

TARGET := -target i8080-unknown-v6clang
ENGINE_STACK := 0x7e00
ENGINE_DIR := $(ROOT_DIR)/engine
ENGINE_SRCS := $(wildcard $(ENGINE_DIR)/*.asm $(ENGINE_DIR)/*/*.asm $(ENGINE_DIR)/*/*/*.asm)
ENGINE_OBJ := $(OUT_DIR)/v6-fdd/v6.o
OBJECTS := $(OUT_DIR)/boot.o $(OUT_DIR)/game.o $(ENGINE_OBJ)
ROM := $(OUT_DIR)/10_arcade.rom
FDD := $(OUT_DIR)/10_arcade.fdd

SOURCE_ART := $(ROOT_DIR)/samples/del_me_all_assets_here/assets
ACTORS := $(ROOT_DIR)/samples/09_fdd_ram-disk/assets
PAL := $(ROOT_DIR)/samples/06_room_draw/assets/palettes
MUSIC := $(SAMPLE_DIR)/assets/music
SCREENS := $(addprefix $(OUT_DIR)/bin/,$(addsuffix .BIN,TITLE DECK1 DECK2 DECK3))
SCENE_RAW := $(addprefix $(OUT_DIR)/,$(addsuffix .raw,TITLE DECK1 DECK2 DECK3))
PREVIEWS := $(addprefix $(OUT_DIR)/,$(addsuffix .png,title deck1 deck2 deck3))
BINS := $(SCREENS) $(addprefix $(OUT_DIR)/bin/,$(addsuffix .BIN,GOOSE SKELETON FX SIGNAL_S))
METADATA := $(addprefix $(OUT_DIR)/asm/,$(addsuffix _meta.asm,goose skeleton fx signal_shift))
PIPELINE := $(wildcard $(ROOT_DIR)/scripts/v6gel/*/*.py)

.PHONY: all assets run test
all: $(FDD)
assets: $(BINS) $(PREVIEWS)
run: $(FDD)
	"$(PYTHON)" -c "import json, sys; from pathlib import Path; Path(sys.argv[1]).write_text(json.dumps(dict(bootPath='boot/boots.bin')), encoding='utf-8')" "$(OUT_DIR)/devector-settings.json"
	"$(DEVECTOR)" -settingsPath "$(OUT_DIR)/devector-settings.json" -path "$<"

test: $(FDD) $(SCENE_RAW)
	"$(PYTHON)" "$(SAMPLE_DIR)/test_arcade.py" "$(V6EMUL)" "$<" --boot-rom "$(BOOT_ROM)"

$(SCREENS) $(SCENE_RAW) $(PREVIEWS) $(OUT_DIR)/layout.h $(OUT_DIR)/scenes.asm $(OUT_DIR)/fx.json $(OUT_DIR)/fx.png &: \
    $(SAMPLE_DIR)/assets/scenes.py $(SOURCE_ART)/levels/tiled/art/lv0.png \
    $(SOURCE_ART)/levels/tiled/art/lv1.png $(SOURCE_ART)/sprites/art/sprites_npc4.png \
    $(PAL)/pal_lv0.json $(PAL)/art/pal_lv0.png
	cd "$(ROOT_DIR)" && "$(PYTHON)" "$(SAMPLE_DIR)/assets/scenes.py" "$(OUT_REL)"

define export_asset
$(OUT_DIR)/bin/$(1).BIN $(OUT_DIR)/asm/$(2)_meta.asm &: $(3) $(4) $(PIPELINE)
	cd "$(ROOT_DIR)" && "$(PYTHON)" -m v6gel.cli.v6export "$(3)" \
	    -o "$(OUT_REL)/asm" --bin-dir "$(OUT_REL)/bin" --temp "$(OUT_REL)/temp/$(2)" \
	    --asm "$(V6ASM)" --emit-filename
endef

$(eval $(call export_asset,GOOSE,goose,$(ACTORS)/goose.json,$(SOURCE_ART)/sprites/art/sprites_npc4.png $(PAL)/pal_lv0.json $(PAL)/art/pal_lv0.png))
$(eval $(call export_asset,SKELETON,skeleton,$(ACTORS)/skeleton.json,$(ACTORS)/skeleton.png $(PAL)/pal_lv0.json $(PAL)/art/pal_lv0.png))
$(eval $(call export_asset,FX,fx,$(OUT_DIR)/fx.json,$(OUT_DIR)/fx.png $(PAL)/pal_lv0.json))
$(eval $(call export_asset,SIGNAL_S,signal_shift,$(MUSIC)/signal_shift.json,$(MUSIC)/signal_shift.ym))

$(ENGINE_OBJ): $(ENGINE_SRCS) $(ENGINE_DIR)/Makefile $(SAMPLE_DIR)/Makefile
	$(MAKE) -C "$(ENGINE_DIR)" engine V6ASM="$(V6ASM)" V6_OBJ="$(ENGINE_OBJ)" \
	    V6_FDD=1 V6_CONTROLS=1 V6_MUSIC=1 V6_INTERRUPTIONS=1 V6_CHARS=1 STACK_MAIN_PROGRAM_ADDR=$(ENGINE_STACK)

$(OUT_DIR)/boot.o: $(wildcard $(SAMPLE_DIR)/*.asm) $(ENGINE_SRCS) $(BINS) $(METADATA) $(OUT_DIR)/scenes.asm
	cd "$(ROOT_DIR)" && "$(V6ASM)" "$(SAMPLE_DIR)/boot.asm" \
	    -D STACK_MAIN_PROGRAM_ADDR=$(ENGINE_STACK) -o "$@" -f obj

$(OUT_DIR)/game.o: $(SAMPLE_DIR)/game.c $(OUT_DIR)/layout.h
	"$(V6CLANG)" $(TARGET) -ffreestanding -Os -fno-inline-functions -Wall -Wextra -Werror \
	    -I "$(OUT_DIR)" -c "$<" -o "$@"

$(ROM): $(OBJECTS)
	"$(V6CLANG)" $(TARGET) -nostdlib $(foreach o,$(OBJECTS),"$(o)") \
	    -Wl,--defsym=__entry=arcade_boot -Wl,-Map,"$(OUT_DIR)/10_arcade.map" -o "$@"

$(FDD): $(ROM) $(BINS)
	"$(V6FDD)" --boot "$(ROM)" $(foreach f,$(BINS),-i "$(f)") -o "$@"

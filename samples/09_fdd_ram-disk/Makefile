# Build from this directory or from the repository root with -f.
.DEFAULT_GOAL := all
.PHONY: all assets engine rom fdd run test boot-smoke clean

ifeq ($(OS),Windows_NT)
    EXE := .exe
    VENV_BIN := .venv/Scripts
    mkdir = @if not exist "$(subst /,\,$1)" mkdir "$(subst /,\,$1)"
    rmdir = @if exist "$(subst /,\,$1)" rmdir /s /q "$(subst /,\,$1)"
else
    VENV_BIN := .venv/bin
    mkdir = @mkdir -p "$1"
    rmdir = @rm -rf "$1"
endif

SAMPLE_DIR := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))
ROOT_DIR   := $(abspath $(SAMPLE_DIR)/../..)
NAME       := $(notdir $(SAMPLE_DIR))
OUT_REL    := build/$(NAME)
OUT_DIR    := $(ROOT_DIR)/$(OUT_REL)

V6ASM   ?= $(ROOT_DIR)/tools/v6asm/v6asm$(EXE)
V6FDD   ?= $(ROOT_DIR)/tools/v6asm/v6fdd$(EXE)
V6CLANG ?= $(ROOT_DIR)/tools/v6clang/bin/clang$(EXE)
V6EMUL  ?= $(ROOT_DIR)/tools/v6emul/v6emul$(EXE)
DEVECTOR ?= $(ROOT_DIR)/tools/devector/devector$(EXE)
BOOT_ROM ?= default1
PYTHON  ?= $(if $(wildcard $(ROOT_DIR)/$(VENV_BIN)/python$(EXE)),$(ROOT_DIR)/$(VENV_BIN)/python$(EXE),python)
export PYTHONPATH := $(ROOT_DIR)/scripts

ENGINE_DIR := $(ROOT_DIR)/engine
ENGINE_SRC := $(wildcard $(ENGINE_DIR)/*.asm $(ENGINE_DIR)/*/*.asm $(ENGINE_DIR)/*/*/*.asm)
V6_OBJ     := $(OUT_DIR)/v6/v6.o
MAIN_OBJ   := $(OUT_DIR)/main.o
OUT_ROM    := $(OUT_DIR)/$(NAME).rom
OUT_FDD    := $(OUT_DIR)/$(NAME).fdd
STACK_ADDR := 0x7FFE

LEVEL_DIR := $(ROOT_DIR)/samples/06_room_draw/assets
MUSIC_DIR := $(ROOT_DIR)/samples/03_music/assets/music
SPRITE_ART := $(ROOT_DIR)/samples/del_me_all_assets_here/assets/sprites/art
LEVEL_SRC := $(wildcard $(LEVEL_DIR)/levels/*.json $(LEVEL_DIR)/levels/tiled/*.tmj \
    $(LEVEL_DIR)/levels/tiled/*.tsx $(LEVEL_DIR)/levels/tiled/art/*.png \
    $(LEVEL_DIR)/palettes/*.json $(LEVEL_DIR)/palettes/art/*.png)
PIPELINE := $(wildcard $(ROOT_DIR)/scripts/v6gel/*/*.py)
ASSETS   := LV0_DATA LV0_GFX GOOSE SKELETON SONG01
ASSET_BINS := $(foreach a,$(ASSETS),$(OUT_DIR)/bin/$(a).BIN)

all: fdd
assets: $(ASSET_BINS)
engine: $(V6_OBJ)
rom: $(OUT_ROM)
fdd: $(OUT_FDD)

# Group the binary and metadata: either missing output triggers a re-export.
# Give each exporter its own temp directory for parallel builds.
define export_asset
$(OUT_DIR)/bin/$(1).BIN $(OUT_DIR)/asm/$(2)_meta.asm &: $(3) $(4) $(PIPELINE)
	cd "$(ROOT_DIR)" && "$(PYTHON)" -m v6gel.cli.v6export "$(3)" \
	    -o "$(OUT_REL)/asm" --bin-dir "$(OUT_REL)/bin" \
	    --temp "$(OUT_REL)/temp/$(2)" --asm "$(V6ASM)" --emit-filename
endef

$(eval $(call export_asset,LV0_DATA,lv0_data,$(LEVEL_DIR)/levels/lv0_data.json,$(LEVEL_SRC)))
$(eval $(call export_asset,LV0_GFX,lv0_gfx,$(LEVEL_DIR)/levels/lv0_gfx.json,$(LEVEL_SRC)))
$(eval $(call export_asset,GOOSE,goose,$(SAMPLE_DIR)/assets/goose.json,$(SPRITE_ART)/sprites_npc4.png $(LEVEL_SRC)))
$(eval $(call export_asset,SKELETON,skeleton,$(SAMPLE_DIR)/assets/skeleton.json,$(SAMPLE_DIR)/assets/skeleton.png $(LEVEL_SRC)))
$(eval $(call export_asset,SONG01,song01,$(MUSIC_DIR)/song01.json,$(wildcard $(MUSIC_DIR)/*.ym)))

$(V6_OBJ): $(ENGINE_SRC) $(ENGINE_DIR)/Makefile $(SAMPLE_DIR)/Makefile
	$(MAKE) -C "$(ENGINE_DIR)" engine V6ASM="$(V6ASM)" V6_OBJ="$(V6_OBJ)" \
	    V6_FDD=1 V6_OS=0 V6_INTERRUPTIONS=1 V6_CONTROLS=1 V6_CHARS=1 V6_MUSIC=1 \
	    V6_ROOMS=0 V6_HERO=0 V6_VFX=0 STACK_MAIN_PROGRAM_ADDR=$(STACK_ADDR)

$(MAIN_OBJ): $(wildcard $(SAMPLE_DIR)/*.asm) $(ENGINE_SRC) $(ASSET_BINS) \
    $(addprefix $(OUT_DIR)/asm/,$(addsuffix _meta.asm,lv0_data lv0_gfx goose skeleton song01)) $(SAMPLE_DIR)/Makefile
	cd "$(ROOT_DIR)" && "$(V6ASM)" "$(SAMPLE_DIR)/main.asm" \
	    -D STACK_MAIN_PROGRAM_ADDR=$(STACK_ADDR) -o "$@" -f obj

$(OUT_ROM): $(MAIN_OBJ) $(V6_OBJ)
	"$(V6CLANG)" -target i8080-unknown-v6clang -nostdlib \
	    "$(MAIN_OBJ)" "$(V6_OBJ)" -Wl,-Map,"$(OUT_DIR)/$(NAME).map" -o "$@"

$(OUT_FDD): $(OUT_ROM) $(ASSET_BINS) $(SAMPLE_DIR)/Makefile
	"$(V6FDD)" --boot "$(OUT_ROM)" \
	    $(foreach f,$(ASSET_BINS),-i "$(f)") -o "$@"

run: $(OUT_FDD)
	"$(PYTHON)" -c "import json, sys; from pathlib import Path; Path(sys.argv[1]).write_text(json.dumps(dict(bootPath='boot/boots.bin')), encoding='utf-8')" "$(OUT_DIR)/devector-settings.json"
	"$(DEVECTOR)" -settingsPath "$(OUT_DIR)/devector-settings.json" -path "$<"

test: $(OUT_FDD)
	"$(PYTHON)" "$(SAMPLE_DIR)/test_fdd.py" "$(V6EMUL)" "$<" --boot-rom "$(BOOT_ROM)"

boot-smoke: $(OUT_FDD)
	"$(PYTHON)" "$(SAMPLE_DIR)/test_fdd.py" "$(V6EMUL)" "$<" --boot-rom "$(BOOT_ROM)" --boot-only

clean:
	$(call rmdir,$(OUT_DIR))
"""Compose the arcade artwork and pack four Vector-06c screen planes per scene."""

import argparse
import json
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont
from v6gel.utils.common_gfx import pack_color
from v6gel.utils.tools import resolve_zx0

ROOT = Path(__file__).resolve().parents[3]
SHARED = ROOT / "samples/del_me_all_assets_here/assets"
PALETTE = ROOT / "samples/06_room_draw/assets/palettes/pal_lv0.json"
GOOSE = SHARED / "sprites/art/sprites_npc4.png"
LADDERS = ((6, 24, 11, 27, 4, 20), (10, 28, 5, 21, 13, 26), (4, 18, 10, 28, 6, 23))
EMITTERS = (7, 18, 26, 12, 3, 22, 15, 29)
DECKS = (8, 14, 20, 26)
SCENES = ("TITLE", "DECK1", "DECK2", "DECK3")
THEMES = (
	("GARDEN RELAY", "lv0", (8, 7), ((9, 4), (7, 4), (5, 3)), (0, 32, 32)),
	("FREIGHT RELAY", "lv0", (9, 7), ((2, 4), (1, 6), (0, 6)), (32, 32, 64)),
	("VAULT RELAY", "lv1", (6, 2), ((2, 8), (4, 8), (3, 10)), (32, 0, 32)),
)


def colors():
	palette = json.loads(PALETTE.read_text())
	image = Image.open(PALETTE.parent / palette["path_png"]).convert("RGB")
	return [image.getpixel((pos["x"], pos["y"])) for pos in palette["colors_pos"]]


def label(image, y, text, ink=6, scale=1):
	font = ImageFont.load_default()
	left, _, right, _ = font.getbbox(text)
	mask = Image.new("L", (right - left, 16))
	ImageDraw.Draw(mask).text((-left, 0), text, fill=255, font=font)
	mask = mask.point(lambda value: 255 if value >= 96 else 0)
	mask = mask.resize((mask.width * scale, mask.height * scale), Image.Resampling.NEAREST)
	image.paste(ink, ((256 - mask.width) // 2, y), mask)


def tile(sheet, col, row, rgb):
	crop = sheet.crop((col * 16, row * 16, col * 16 + 16, row * 16 + 16)).convert("RGB")
	result = Image.new("P", (16, 16))
	result.putdata([
		min(range(1, 8), key=lambda i: sum((a - b) ** 2 for a, b in zip(pixel, rgb[i])))
			for pixel in (crop.getpixel((x, y)) for y in range(16) for x in range(16))
	])
	return result


def title_goose(image, rgb):
		sheet = Image.open(GOOSE).convert("RGB")
		sprite = sheet.crop((1, 34, 17, 48))
		mask = sheet.crop((17, 34, 33, 48))
		draw = ImageDraw.Draw(image)
		for y in range(14):
			for x in range(16):
				if mask.getpixel((x, y)) != rgb[0]:
					pixel = sprite.getpixel((x, y))
					color = min(range(8), key=lambda i: sum(
						(a - b) ** 2 for a, b in zip(pixel, rgb[i])
					))
					draw.rectangle(
						(30 + x * 2, 110 + y * 2, 31 + x * 2, 111 + y * 2), fill=color
					)


def scene(index, rgb, preview):
	image = Image.new("P", (256, 256))
	draw = ImageDraw.Draw(image)
	theme = THEMES[max(0, index - 1)]
	name, sheet_name, floor, props, sky = theme
	source_palette = rgb
	rgb = rgb.copy()
	rgb[0] = sky if index else (0, 0, 32)
	if index == 2:
		rgb[2], rgb[4], rgb[5] = (96, 96, 128), (128, 160, 192), (64, 128, 160)
	elif index == 3:
		rgb[2], rgb[4], rgb[5] = (96, 32, 64), (128, 64, 128), (160, 64, 96)
	source = Image.open(SHARED / f"levels/tiled/art/{sheet_name}.png")
	base = tile(source, *floor, source_palette)
	decorations = [tile(source, *prop, source_palette) for prop in props]
	for y in range(0, 256, 16):
		image.paste(base, (0, y))
		image.paste(base, (240, y))
	draw.rectangle((0, 0, 255, 35), fill=0)
	draw.rectangle((0, 224, 255, 255), fill=0)
	draw.line((0, 35, 255, 35), fill=5, width=2)
	draw.line((0, 224, 255, 224), fill=5, width=2)
	if index == 0:
		for y in (50, 182):
			for x in range(16, 240, 16):
				image.paste(base, (x, y))
		draw.rectangle((21, 73, 234, 174), outline=4)
		draw.rectangle((25, 77, 230, 170), outline=5)
		label(image, 10, "VECTOR-06C  /  ARCADE SYSTEM", 5)
		label(image, 87, "SIGNAL", 7, 3)
		label(image, 130, "SHIFT", 6, 3)
		title_goose(image, source_palette)
		draw.polygon(((208, 112), (221, 125), (208, 139), (195, 125)), outline=5)
		draw.polygon(((208, 116), (217, 125), (208, 135), (199, 125)), fill=7, outline=6)
		label(image, 201, "CATCH THE FALLING PACKETS")
		label(image, 231, "PRESS SPACE TO START", 7)
	else:
		label(image, 0, name, 7)
		for i, deck in enumerate(DECKS):
			y = deck * 8 + 8
			for x in range(8, 248, 16):
				image.paste(base.crop((0, 0, 16, 7)), (x, y))
			draw.line((8, y, 247, y), fill=5)
			if i < 3:
				for j, item in enumerate(decorations):
					x = 32 + j * 64 + ((i + index) & 1) * 16
					draw.rectangle((x, y + 10, x + 23, y + 32), outline=1)
					image.paste(item, (x + 4, y + 13))
					draw.line((x + 2, y + 32, x + 21, y + 32), fill=4)
		for span in range(3):
			for column in LADDERS[index - 1][2 * span:2 * span + 2]:
				x = column * 8 + 4
				y = DECKS[span] * 8 + 8
				draw.line((x - 3, y, x - 3, y + 48), fill=4, width=2)
				draw.line((x + 3, y, x + 3, y + 48), fill=4, width=2)
				for rung in range(y + 2, y + 48, 5):
					draw.line((x - 2, rung, x + 2, rung), fill=5)
		for col in EMITTERS:
			x = col * 8
			draw.rectangle((x, 38, x + 7, 44), fill=4)
			draw.point((x + 4, 41), fill=7)
	# The low three planes are the ones the masked sprite blitter can change.
	image.putpalette([component for color in rgb for component in color])
	image.save(preview)
	return image, rgb


def screen_bytes(image):
	data = bytearray()
	for bit in (8, 4, 2, 1):
		for x in range(0, 256, 8):
			for y in reversed(range(256)):
				byte = 0
				for col in range(x, x + 8):
					byte = (byte << 1) | bool(image.getpixel((col, y)) & bit)
				data.append(byte)
	return data


def make_fx(path, rgb):
	sheet = Image.new("P", (8, 24))
	sheet.putpalette([component for color in rgb for component in color])
	draw = ImageDraw.Draw(sheet)
	draw.polygon(((3, 0), (7, 3), (4, 7), (0, 4)), fill=7, outline=6)
	draw.polygon(((3, 8), (7, 11), (4, 15), (0, 12)), fill=5, outline=6)
	draw.ellipse((0, 16, 7, 23), outline=6)
	draw.line((2, 20, 5, 20), fill=7)
	sheet.save(path)


def generate(out, packer):
	(out / "bin").mkdir(parents=True, exist_ok=True)
	rgb = colors()
	make_fx(out / "fx.png", rgb)
	(out / "fx.json").write_text(json.dumps({
		"asset_type": "sprite", "palette_path": PALETTE.as_posix(),
		"path_png": "fx.png", "preshifted_sprites": 4, "mask": True,
		"anims": {"spin": {"frames": ["signal_a", "signal_b", "pulse"], "loop": True}},
		"sprites": [
			{"name": name, "x": 0, "y": i * 8, "width": 8, "height": 8}
			for i, name in enumerate(("signal_a", "signal_b", "pulse"))
		],
	}), encoding="ascii")
	with (out / "layout.h").open("w", encoding="ascii") as header:
		header.write("static const u8 ladders[3][8] = {\n")
		for row in LADDERS:
			header.write("\t{" + ", ".join(map(str, row)) + "},\n")
		header.write("};\nstatic const u8 emitters[] = {" + ", ".join(map(str, EMITTERS)) + "};\n")
	lines = []
	for index, name in enumerate(SCENES):
		image, palette = scene(index, rgb, out / f"{name.lower()}.png")
		raw = out / f"{name}.raw"
		bin_path = out / "bin" / f"{name}.BIN"
		raw.write_bytes(screen_bytes(image))
		subprocess.run([*packer, "-c", raw, bin_path], check=True)
		if bin_path.stat().st_size & 1:
			with bin_path.open("ab") as file:
				file.write(b"\0")
		lines.extend((
			f'{name}_LEN .filesize "{bin_path.as_posix()}"',
			f'{name}_name: .byte ' + ", ".join(map(str, f"{name:<8}BIN".encode("ascii"))),
			f'{name}_palette: .byte ' + ", ".join(str(pack_color(*c)) for c in palette),
		))
	size = max((out / "bin" / f"{name}.BIN").stat().st_size for name in SCENES)
	lines.append(f"SCENE_BUFFER_LEN = {size}")
	(out / "scenes.asm").write_text("\n".join(lines) + "\n", encoding="ascii")


if __name__ == "__main__":
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("out", type=Path)
	parser.add_argument("--packer")
	args = parser.parse_args()
	generate(args.out, resolve_zx0(args.packer).split())

"""Boot and exercise the arcade floppy via v6emul's headless IPC server."""

import argparse
import re
import socket
import struct
import subprocess
import time
from pathlib import Path

import msgpack
from PIL import Image


def check_game(connection, disk):
	rom = disk.with_suffix(".rom")
	symbols = {
		name: int(address, 16)
		for address, name in re.findall(
			r"^\s*([0-9a-f]+)\s+[0-9a-f]+\s+[0-9a-f]+\s+\d+\s+(\w+)$",
			rom.with_suffix(".map").read_text(),
			re.MULTILINE,
		)
	}
	with connection.makefile("rb") as stream:

		def request(cmd, **data):
			payload = msgpack.packb({"cmd": cmd, "data": data})
			connection.sendall(struct.pack("<I", len(payload)) + payload)
			(size,) = struct.unpack("<I", stream.read(4))
			response = msgpack.unpackb(stream.read(size), raw=False)
			assert response["ok"], response
			return response.get("data")

		def run(frames):
			return request(50, haltExit=False, maxFrames=frames, maxCycles=0)

		def read(symbol, length):
			return memory(symbols[symbol], length)

		def memory(address, length):
			return bytes(request(93, addr=address, len=length)["data"])

		def state():
			return read("arcade", 22)

		def hold(key, frames):
			request(47, scancode=key, action=1)
			run(frames)
			request(47, scancode=key, action=0)

		def until(predicate, description, frames=500):
			for _ in range(frames):
				if predicate(state()):
					return
				run(1)
			raise AssertionError(f"{description}: {list(state())}")

		def walk(key, axis, coordinate):
			request(47, scancode=key, action=1)
			until(lambda s: s[axis] == coordinate, f"reach {coordinate} on axis {axis}", 150)
			request(47, scancode=key, action=0)

		def wait_scene(number):
			for _ in range(90):
				run(10)
				if read("scene_ready", 1) == bytes((number,)):
					return
			name = ("TITLE", "DECK1", "DECK2", "DECK3")[number - 1]
			compressed = (disk.parent / "bin" / f"{name}.BIN").read_bytes()
			matches = read("scene_buffer", len(compressed)) == compressed
			raise AssertionError(f"scene {number} not loaded ({matches=}): {request(11)}")

		def capture(name):
			run(2)
			frame = request(-3)
			image = Image.frombytes("RGBA", (frame["width"], frame["height"]), frame["pixels"])
			assert len(image.getcolors(256)) >= 5, "scene did not render in color"
			image.save(disk.with_name(f"smoke-{name}.png"))

		request(2)
		for key in (0x70, 0x71):
			request(47, scancode=key, action=1)
		request(5)
		run(140)
		assert memory(0x100, rom.stat().st_size) == rom.read_bytes(), "firmware did not load ROM"
		for key in (0x70, 0x71):
			request(47, scancode=key, action=0)
		request(6)
		wait_scene(1)
		assert state()[14:18] == bytes((0, 3, 0, 0)), "title state"
		compressed = (disk.parent / "bin" / "TITLE.BIN").read_bytes()
		loaded = read("scene_buffer", len(compressed))
		assert loaded == compressed, [
			(i, a, b) for i, (a, b) in enumerate(zip(loaded, compressed)) if a != b
		][:16]
		expected = disk.with_name("TITLE.raw").read_bytes()
		actual = memory(0x8000, 0x8000)
		assert actual == expected, [
			(i, a, b) for i, (a, b) in enumerate(zip(actual, expected)) if a != b
		][:16]
		capture("title")
		assert read("setting_music", 1) == b"\xff", "music did not start"
		music_tick = read("v6_gc_buffer_idx", 1)
		run(8)
		assert read("v6_gc_buffer_idx", 1) != music_tick, "music did not advance"

		hold(0x20, 5)  # Space
		wait_scene(2)
		assert state()[17] == 1, "game did not start"
		capture("deck1")
		start_x = read("pose_data", 28)[16]
		assert read("rect_new", 28)[18] >= 5, "goose was not drawn to the back buffer"
		request(47, scancode=0x25, action=1)
		steps = [start_x]
		walk_frames = set()
		for _ in range(16):
			run(1)
			pose = read("pose_data", 28)
			steps.append(pose[16])
			if pose[19] in (5, 6):
				walk_frames.add(pose[19])
		assert any(a - b == 2 for a, b in zip(steps, steps[1:])), steps
		assert max(a - b for a, b in zip(steps, steps[1:])) <= 2, steps
		assert walk_frames == {5, 6}, "goose walk animation did not cycle"
		until(lambda s: s[0] == 4, "walk to ladder")
		request(47, scancode=0x25, action=0)
		raw = disk.with_name("DECK1.raw").read_bytes()
		for plane in (0xA000, 0xC000, 0xE000):
			for column in (15, 16, 17):
				address = plane + 256 * column + 40
				offset = address - 0x8000
				assert memory(address, 20) == raw[offset:offset + 20], "old goose pixels remain"
		walk(0x26, 1, 23)  # Up
		walk(0x28, 1, 26)  # Down
		walk(0x27, 0, 7)  # Right, under the first emitter
		until(lambda s: s[16] == 1, "catch first packet")
		assert state()[15:17] == bytes((3, 1)), "catching did not score"

		hold(0x20, 10)
		until(lambda s: s[21] != 0, "pulse activates", 20)
		until(lambda s: s[15] == 2, "miss costs a life")
		assert state()[15:17] == bytes((2, 1)), "a missed packet should cost a life"
		until(lambda s: s[17] == 2, "game ends", 1600)
		assert state()[15:18] == bytes((0, 1, 2)), "game did not end after three losses"
		hold(0x20, 12)
		until(lambda s: s[17] == 1, "restart starts stage 1")
		assert state()[14:18] == bytes((0, 3, 0, 1)), "restart did not reset the game"

		# Seed only the score; collect the last packet of each stage through normal play.
		for x, scene in ((7, 3), (12, 4), (15, None)):
			request(42, addr=symbols["arcade"] + 16, data=[9])
			walk(0x25, 0, x)
			if scene:
				wait_scene(scene)
				until(lambda s: s[16] == 0, "stage score resets", 30)
				assert state()[14:18] == bytes((scene - 2, 3, 0, 1)), (scene, list(state()))
				capture(f"deck{scene - 1}")
			else:
				until(lambda s: s[17] == 3, "final catch wins")
				assert state()[14:18] == bytes((2, 3, 10, 3)), "final catch did not win"


def main():
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("emulator")
	parser.add_argument("disk", type=Path)
	parser.add_argument("--boot-rom", default="default1")
	args = parser.parse_args()
	with socket.socket() as reservation:
		reservation.bind(("127.0.0.1", 0))
		port = reservation.getsockname()[1]
	with subprocess.Popen(
		[
			args.emulator, "--boot-rom", args.boot_rom, "--fdd", str(args.disk),
			"--serve", "--tcp-port", str(port), "--frame-mode", "borderless",
		],
		stdout=subprocess.DEVNULL,
	) as emulator:
		try:
			for attempt in range(100):
				try:
					connection = socket.create_connection(("127.0.0.1", port), timeout=10)
					break
				except OSError:
					if attempt == 99 or emulator.poll() is not None:
						raise
					time.sleep(0.05)
			with connection:
				check_game(connection, args.disk)
		finally:
			emulator.terminate()
	print("Arcade ROM smoke test passed")


if __name__ == "__main__":
	main()

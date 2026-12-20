"""Check the MicroDOS image and exercise the game using v6emul's IPC API."""

import re
import socket
import struct
import subprocess
import sys
import time
from pathlib import Path

import msgpack
from PIL import Image


def read_files(image):
	directory = 0xA000
	files = {}
	for offset in range(directory, 0xB000, 32):
		entry = image[offset : offset + 32]
		if entry[0] > 15:
			continue
		name = entry[1:9].decode("ascii").rstrip()
		ext = entry[9:12].decode("ascii").rstrip()
		clusters = struct.unpack_from("<8H", entry, 16)
		extent = b"".join(
			image[directory + n * 2048 : directory + (n + 1) * 2048] for n in clusters if n
		)
		files.setdefault(f"{name}.{ext}", {})[entry[12]] = extent[: entry[15] * 128]
	return {name: b"".join(extents[i] for i in sorted(extents)) for name, extents in files.items()}


def check_emulator(executable, fdd, files, symbols, blobs):
	# Pick an unused loopback port. No GUI, fixed frame budgets.
	with socket.socket() as reservation:
		reservation.bind(("127.0.0.1", 0))
		port = reservation.getsockname()[1]
	with subprocess.Popen(
		[
			executable,
			"--serve",
			"--fdd",
			str(fdd),
			"--tcp-port",
			str(port),
			"--frame-mode",
			"borderless",
		],
		stdout=subprocess.DEVNULL,
	) as emulator:
		try:
			for attempt in range(100):
				try:
					connection = socket.create_connection(("127.0.0.1", port), timeout=20)
					break
				except OSError:
					if emulator.poll() is not None or attempt == 99:
						raise
					time.sleep(0.05)
			with connection, connection.makefile("rb") as stream:

				def request(cmd, **data):
					payload = msgpack.packb({"cmd": cmd, "data": data})
					connection.sendall(struct.pack("<I", len(payload)) + payload)
					(length,) = struct.unpack("<I", stream.read(4))
					response = msgpack.unpackb(stream.read(length), raw=False)
					assert response["ok"], response
					return response.get("data")

				def run(frames):
					return request(50, haltExit=False, maxFrames=frames, maxCycles=0)

				def memory(addr, length):
					return bytes(request(93, addr=addr, len=length)["data"])

				def cast():
					# The linker map gives the char pool's address and size.
					start = symbols["chars_runtime_data"]
					stride = (symbols["chars_runtime_data_end_marker"] - start) // 15
					return [memory(start + i * stride, stride) for i in range(5)]

				assert request(-5)["protocolVersion"] == 2
				request(2)
				# Bypass the boot-ROM handoff (which does not work in some
				# v6emul releases). Initialize RDS from the template's ROM,
				# then start APP.COM with RDS resident. The game must still
				# read every resource through BDOS from the mounted drive.
				request(91, addr=0x100, data=list(files["RDS308.ROM"]))
				run(800)
				request(42, addr=0x100, data=list(files["APP.COM"][: len(blobs["APP.COM"])]))
				request(42, addr=0, data=[0xC3, 0, 1])  # JMP $0100 on restart
				request(6)
				run(400)

				before = cast()
				assert all(8 <= char[19] <= 232 for char in before), "cast is not on screen"
				assert memory(symbols["setting_music"], 1) == b"\xff", "music did not start"
				music_tick = memory(symbols["v6_gc_buffer_idx"], 1)
				request(47, scancode=0x27, action=1)  # Right down
				run(20)
				request(47, scancode=0x27, action=0)
				after = cast()
				assert after[0][19] > before[0][19], "Right did not move the goose"
				assert all(a[19] != b[19] for a, b in zip(before[1:], after[1:], strict=True)), (
					"mob did not move"
				)
				assert memory(symbols["v6_gc_buffer_idx"], 1) != music_tick, "music did not advance"

				# The render pipeline can take more than one video frame per update.
				directions = [{char[30]} for char in after[1:]]
				for _ in range(16):
					run(25)
					for seen, char in zip(directions, cast()[1:], strict=True):
						assert 8 <= char[19] <= 232, "mob moved offscreen"
						seen.add(char[30])
					if all(seen == {2, 254} for seen in directions):
						break
				assert all(seen == {2, 254} for seen in directions), "mob did not bounce"

				# RAM disk 1, banks 0 and 1 hold the clean and composited sprite planes.
				# Verify the renderer has actually drawn sprites into the back buffer.
				background = memory(0x5A000, 0x6000)
				composited = memory(0x6A000, 0x6000)
				assert any(background) and composited != background, "back buffer was not composed"

				# Disk 1, bank 3 (global page 8), with CPU addresses from $8000.
				address = 0x88000
				for name in ("LV0_DATA.BIN", "LV0_GFX.BIN", "GOOSE.BIN", "SKELETON.BIN"):
					blob = blobs[name]
					assert memory(address, len(blob)) == blob, f"{name} not in graphics bank"
					address += len(blob)
				song = blobs["SONG01.BIN"]
				assert memory(0x78EE0, len(song)) == song, "song not in music bank"
				assert request(24, driveIdx=0)["reads"] > 0, "no floppy reads"

				frame = request(-3)
				screenshot = Image.frombytes(
					"RGBA", (frame["width"], frame["height"]), frame["pixels"]
				)
				assert len(screenshot.getcolors(256)) >= 8, "room was not rendered"
				screenshot.save(fdd.with_name("smoke.png"))
		finally:
			emulator.terminate()


def main():
	executable, image_path = sys.argv[1:]
	image = Path(image_path)
	files = read_files(image.read_bytes())
	out = image.parent
	paths = [out / "APP.COM", out / "AUTOEXEC.BAT", *(out / "bin").glob("*.BIN")]
	blobs = {path.name: path.read_bytes() for path in paths}
	expected = {
		"APP.COM",
		"AUTOEXEC.BAT",
		"LV0_DATA.BIN",
		"LV0_GFX.BIN",
		"GOOSE.BIN",
		"SKELETON.BIN",
		"SONG01.BIN",
	}
	assert expected <= blobs.keys() and expected <= files.keys(), "missing resource"
	for name in expected:
		assert files[name].startswith(blobs[name]), f"{name} differs from the build output"
	assert blobs["APP.COM"] == image.with_suffix(".rom").read_bytes()
	symbols = {
		name: int(addr, 16)
		for addr, name in re.findall(
			r"^\s*([0-9a-f]+)\s+[0-9a-f]+\s+[0-9a-f]+\s+\d+\s+(\w+)\s*$",
			image.with_suffix(".map").read_text(),
			re.MULTILINE,
		)
	}
	check_emulator(executable, image, files, symbols, blobs)
	print(
		"Verified FDD contents, RAM-disk banks, room rendering, controls, "
		"mob bounces, and music playback."
	)


if __name__ == "__main__":
	main()

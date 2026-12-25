"""Render the original Signal Shift loop as a stereo WAV for audio2ay3."""

import math
import struct
import sys
import wave

RATE = 22050
STEP = RATE // 5
MELODY = (
	(76, 79, 83, 81, 76, 74, 71, 0),
	(72, 76, 79, 84, 83, 79, 76, 74),
	(74, 77, 81, 86, 84, 81, 77, 0),
	(71, 74, 78, 81, 78, 76, 74, 71),
	(76, 79, 83, 88, 86, 83, 79, 76),
	(72, 76, 79, 84, 88, 84, 79, 0),
	(74, 77, 81, 84, 86, 81, 77, 74),
	(71, 78, 81, 83, 81, 78, 74, 0),
)
BASS = (40, 36, 38, 35, 40, 36, 38, 35)


def voice(note, time, duration, brightness):
	if not note or time >= duration:
		return 0
	phase = math.tau * 440 * 2 ** ((note - 69) / 12) * time
	envelope = min(time / 0.008, 1, (duration - time) / 0.035)
	return envelope * (
		math.sin(phase)
		+ brightness * math.sin(phase * 2)
		+ brightness * 0.45 * math.sin(phase * 3)
	)


def render(path):
	with wave.open(path, "wb") as track:
		track.setparams((2, 2, RATE, 0, "NONE", "not compressed"))
		for bar, root in zip(MELODY, BASS, strict=True):
			for beat, note in enumerate(bar):
				bass = root + (7 if beat == 4 else 12 if beat == 6 else 0)
				data = bytearray()
				for sample in range(STEP):
					time = sample / RATE
					lead = 8600 * voice(note, time, 0.183, 0.30)
					low = 6600 * voice(bass, time + (beat % 2) * 0.2, 0.34, 0.18)
					echo = 0
					if note and time >= 0.045:
						echo = 2300 * voice(note - 12, time - 0.045, 0.12, 0.15)
					data.extend(
						struct.pack("<hh", int(lead + low + echo), int(lead * 0.8 + low + echo * 1.5))
					)
				track.writeframes(data)


if __name__ == "__main__":
	render(sys.argv[1])

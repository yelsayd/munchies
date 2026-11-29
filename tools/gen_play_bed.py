#!/usr/bin/env python3
"""Synthesize audio/play_bed.wav — original quiet looping couch play-bed for Munchies.

No third-party samples. Run from repo root:
  python3 tools/gen_play_bed.py
"""
from __future__ import annotations

import math
import struct
import wave
from pathlib import Path

SR = 16000
DURATION = 6.0
ROOT = 65.41
FIFTH = 98.00
OCT = 130.81
SOFT = 196.00
TARGET_PEAK = 0.42
OUT = Path(__file__).resolve().parents[1] / "audio" / "play_bed.wav"


def soft_sin(phase: float) -> float:
	s = math.sin(phase)
	return s - 0.12 * s * s * s


def main() -> None:
	n = int(SR * DURATION)
	samples: list[float] = []
	for i in range(n):
		t = i / SR
		loop = 2.0 * math.pi * (i / n)
		breath = 0.72 + 0.28 * math.sin(loop)
		wobble = 1.0 + 0.04 * math.sin(loop * 2.0 + 0.7)
		p0 = 2.0 * math.pi * ROOT * t * wobble
		p1 = 2.0 * math.pi * FIFTH * t
		p2 = 2.0 * math.pi * OCT * t
		p3 = 2.0 * math.pi * SOFT * t
		pulse_phase = (t % 2.0) / 2.0
		pulse = math.exp(-pulse_phase * 4.5) * (
			0.55 + 0.45 * math.sin(2.0 * math.pi * ROOT * 0.5 * t)
		)
		v = (
			0.38 * soft_sin(p0)
			+ 0.28 * soft_sin(p1)
			+ 0.18 * soft_sin(p2)
			+ 0.07 * soft_sin(p3) * (0.5 + 0.5 * math.sin(loop * 3.0))
			+ 0.10 * soft_sin(p0 * 0.5) * pulse
		) * breath
		samples.append(v)

	fade = int(SR * 0.08)
	for i in range(fade):
		w = i / fade
		samples[i] = samples[i] * w + samples[n - fade + i] * (1.0 - w)
	for i in range(fade):
		samples[n - fade + i] = samples[i]

	peak = max(abs(x) for x in samples) or 1.0
	gain = TARGET_PEAK / peak
	pcm = [max(-1.0, min(1.0, x * gain)) for x in samples]

	OUT.parent.mkdir(parents=True, exist_ok=True)
	with wave.open(str(OUT), "w") as wf:
		wf.setnchannels(1)
		wf.setsampwidth(2)
		wf.setframerate(SR)
		wf.writeframes(b"".join(struct.pack("<h", int(round(s * 32767.0))) for s in pcm))
	print(f"wrote {OUT.relative_to(OUT.parents[1])} ({OUT.stat().st_size} bytes)")


if __name__ == "__main__":
	main()

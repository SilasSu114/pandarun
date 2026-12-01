"""Generate crisp Y2K/retro placeholder SFX (.wav) into assets/audio/sfx."""
import math
import random
import struct
import wave
from pathlib import Path

OUT_DIR = Path(r"e:\游戏\assets\audio\sfx")
SAMPLE_RATE = 44100


def write_wav(name: str, samples: list[float]) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    path = OUT_DIR / f"{name}.wav"
    with wave.open(str(path), "w") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        frames = bytearray()
        for s in samples:
            val = max(-1.0, min(1.0, s))
            frames.extend(struct.pack("<h", int(val * 32767)))
        wf.writeframes(bytes(frames))


def synth_sweep(f0: float, f1: float, dur: float, wave_type: str = "square", vol: float = 0.25) -> list[float]:
    n = int(SAMPLE_RATE * dur)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / n
        freq = f0 + (f1 - f0) * t
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        env = (1.0 - t) ** 1.3
        if wave_type == "square":
            raw = 1.0 if math.sin(phase) >= 0 else -1.0
        elif wave_type == "sine":
            raw = math.sin(phase)
        elif wave_type == "noise":
            raw = random.uniform(-1.0, 1.0)
        else:
            raw = 2.0 * ((phase / (2.0 * math.pi)) % 1.0) - 1.0
        out.append(raw * env * vol)
    return out


def synth_chime(notes: list[float], step: float = 0.09, vol: float = 0.25) -> list[float]:
    out = []
    for f in notes:
        out.extend(synth_sweep(f, f * 1.01, step, "square", vol))
    return out


def main() -> None:
    write_wav("jump", synth_sweep(260, 620, 0.14, "square", 0.2))
    write_wav("rotate", synth_sweep(180, 440, 0.24, "saw", 0.22))
    write_wav("interact", synth_chime([523.25, 783.99], 0.07, 0.22))
    write_wav("pickup", synth_chime([587.33, 880.0, 1174.66], 0.07, 0.24))
    write_wav("death", synth_sweep(340, 75, 0.32, "noise", 0.3))
    write_wav("clear", synth_chime([523.25, 659.25, 783.99, 1046.5], 0.1, 0.25))
    write_wav("ui_click", synth_sweep(900, 600, 0.05, "square", 0.18))
    print(f"Generated 7 retro SFX in {OUT_DIR}")


if __name__ == "__main__":
    main()

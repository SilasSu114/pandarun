"""Generate a 4-second Y2K/classic-OS-style computer startup chime (.wav)."""
import math
import wave
from pathlib import Path
import numpy as np

OUT_PATH = Path(r"e:\游戏\assets\audio\sfx\pc_startup.wav")
SAMPLE_RATE = 44100
DURATION = 4.0
NUM_SAMPLES = int(SAMPLE_RATE * DURATION)


def one_pole_lowpass(x: np.ndarray, cutoff_hz: np.ndarray | float) -> np.ndarray:
    """Simple time-varying or static one-pole low-pass filter."""
    y = np.zeros_like(x)
    if np.ndim(cutoff_hz) == 0:
        alpha = float(1.0 - math.exp(-2.0 * math.pi * float(cutoff_hz) / SAMPLE_RATE))
        prev = 0.0
        for i in range(len(x)):
            prev += alpha * (x[i] - prev)
            y[i] = prev
    else:
        alphas = 1.0 - np.exp(-2.0 * np.pi * cutoff_hz / SAMPLE_RATE)
        prev = 0.0
        for i in range(len(x)):
            prev += alphas[i] * (x[i] - prev)
            y[i] = prev
    return y


def fm_bell_note(
    freq: float,
    start_s: float,
    dur_s: float,
    amp: float = 0.35,
    pan: float = 0.0,
    brightness: float = 2.4,
) -> tuple[np.ndarray, np.ndarray]:
    """Synthesize a glassy DX7-style FM electric piano / bell tone."""
    left = np.zeros(NUM_SAMPLES, dtype=np.float64)
    right = np.zeros(NUM_SAMPLES, dtype=np.float64)

    i0 = int(start_s * SAMPLE_RATE)
    n = min(int(dur_s * SAMPLE_RATE), NUM_SAMPLES - i0)
    if n <= 0:
        return left, right

    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE

    # Crisp attack, warm exponential sustain/release
    attack = np.minimum(1.0, t / 0.008)
    amp_env = attack * np.exp(-t / (dur_s * 0.42))
    # Smooth end fade
    tail_fade = np.clip((dur_s - t) / 0.08, 0.0, 1.0)
    amp_env *= tail_fade

    # FM modulator envelopes (bright ping on attack, mellow sustain)
    mod1_env = brightness * np.exp(-t / 0.14) + 0.18 * np.exp(-t / 0.9)
    mod2_env = (brightness * 0.55) * np.exp(-t / 0.055)

    # Slight chorus detune between left and right
    for ch_idx, detune in enumerate((-0.0008, 0.0008)):
        f = freq * (1.0 + detune)
        # Classic bell-piano ratios: 2.0 (octave) and 3.0 (twelfth) + subtle 14/7 shimmer
        mod1 = mod1_env * np.sin(2.0 * np.pi * (f * 2.0) * t)
        mod2 = mod2_env * np.sin(2.0 * np.pi * (f * 3.0) * t)
        carrier = np.sin(2.0 * np.pi * f * t + mod1 + mod2)

        # Add gentle pure sine body and soft octave harmonic
        body = 0.45 * np.sin(2.0 * np.pi * f * t) + 0.12 * np.sin(2.0 * np.pi * (f * 2.0) * t) * np.exp(-t / 0.25)
        sig = (0.68 * carrier + body) * amp_env * amp

        # Equal-power panning
        angle = (pan + 1.0) * 0.25 * math.pi
        gain = math.cos(angle) if ch_idx == 0 else math.sin(angle)
        if ch_idx == 0:
            left[i0 : i0 + n] += sig * gain
        else:
            right[i0 : i0 + n] += sig * gain

    return left, right


def warm_pad_voice(
    freq: float,
    start_s: float,
    peak_s: float,
    end_s: float,
    amp: float = 0.12,
    spread: float = 0.0035,
) -> tuple[np.ndarray, np.ndarray]:
    """Synthesize a lush stereo detuned synth pad voice."""
    left = np.zeros(NUM_SAMPLES, dtype=np.float64)
    right = np.zeros(NUM_SAMPLES, dtype=np.float64)

    i0 = int(start_s * SAMPLE_RATE)
    i1 = min(int(end_s * SAMPLE_RATE), NUM_SAMPLES)
    n = i1 - i0
    if n <= 0:
        return left, right

    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    total = end_s - start_s
    rise = max(0.05, peak_s - start_s)

    # Smooth S-curve swell and warm exponential decay
    decay_t = np.maximum(0.0, t - rise)
    env = np.where(
        t < rise,
        0.5 * (1.0 - np.cos(np.pi * t / rise)),
        np.exp(-((decay_t / max(0.2, (total - rise) * 0.48)) ** 1.25)),
    )
    # Guarantee clean zero at end
    end_fade = np.clip((total - t) / 0.25, 0.0, 1.0)
    env *= 0.5 * (1.0 - np.cos(np.pi * end_fade))

    # Rich warm waveform (band-limited harmonics: 1, 2, 3, 4, 5)
    harmonics = [(1, 1.0), (2, 0.42), (3, 0.20), (4, 0.10), (5, 0.05)]
    detunes_l = (-spread, -spread * 0.35, spread * 0.65)
    detunes_r = (spread, spread * 0.35, -spread * 0.65)

    sig_l = np.zeros(n, dtype=np.float64)
    sig_r = np.zeros(n, dtype=np.float64)

    # Gentle LFO vibrato for analog warmth
    lfo = 0.0012 * np.sin(2.0 * np.pi * 4.2 * t)

    for d_l, d_r in zip(detunes_l, detunes_r):
        phase_l = 2.0 * np.pi * freq * (1.0 + d_l) * (t + lfo * 0.05)
        phase_r = 2.0 * np.pi * freq * (1.0 + d_r) * (t - lfo * 0.05)
        for h, w in harmonics:
            sig_l += (w / len(detunes_l)) * np.sin(h * phase_l + h * 0.3)
            sig_r += (w / len(detunes_r)) * np.sin(h * phase_r + h * 0.7)

    # Dynamic filter sweep: opens on swell, gently closes on tail
    cutoff = 380.0 + 1700.0 * env
    sig_l = one_pole_lowpass(sig_l, cutoff) * env * amp
    sig_r = one_pole_lowpass(sig_r, cutoff) * env * amp

    left[i0:i1] += sig_l
    right[i0:i1] += sig_r
    return left, right


def stereo_reverb(left: np.ndarray, right: np.ndarray, wet: float = 0.36) -> tuple[np.ndarray, np.ndarray]:
    """Add a smooth stereo multi-tap algorithmic reverb via FFT convolution."""
    rng = np.random.default_rng(2001)
    ir_len = int(1.65 * SAMPLE_RATE)
    t_ir = np.arange(ir_len, dtype=np.float64) / SAMPLE_RATE

    # Smooth decaying stereo diffuse tail
    decay = np.exp(-t_ir / 0.42)
    attack = np.minimum(1.0, t_ir / 0.025)
    ir_l = rng.standard_normal(ir_len) * decay * attack
    ir_r = rng.standard_normal(ir_len) * decay * attack

    # Low-pass the reverb tail for silky warmth (no harsh hiss)
    ir_l = one_pole_lowpass(ir_l, 3200.0)
    ir_r = one_pole_lowpass(ir_r, 3000.0)

    # Normalize IR energy
    norm_l = np.sqrt(np.sum(ir_l ** 2)) + 1e-12
    norm_r = np.sqrt(np.sum(ir_r ** 2)) + 1e-12
    ir_l /= norm_l
    ir_r /= norm_r

    # FFT convolution
    n_fft = 1 << (NUM_SAMPLES + ir_len - 1).bit_length()
    wet_l = np.fft.irfft(np.fft.rfft(left, n_fft) * np.fft.rfft(ir_l, n_fft), n_fft)[:NUM_SAMPLES]
    wet_r = np.fft.irfft(np.fft.rfft(right, n_fft) * np.fft.rfft(ir_r, n_fft), n_fft)[:NUM_SAMPLES]

    # Slight cross-bleed for natural spaciousness
    out_l = (1.0 - wet * 0.35) * left + wet * (0.8 * wet_l + 0.2 * wet_r)
    out_r = (1.0 - wet * 0.35) * right + wet * (0.8 * wet_r + 0.2 * wet_l)
    return out_l, out_r


def generate_startup_chime() -> tuple[np.ndarray, np.ndarray]:
    left = np.zeros(NUM_SAMPLES, dtype=np.float64)
    right = np.zeros(NUM_SAMPLES, dtype=np.float64)

    # 1. Subtle power-on crystalline air swell (0.00s - 0.55s)
    rng = np.random.default_rng(98)
    n_swell = int(0.55 * SAMPLE_RATE)
    t_sw = np.arange(n_swell, dtype=np.float64) / SAMPLE_RATE
    sw_env = np.sin(np.pi * t_sw / 0.55) ** 2 * 0.035
    air_l = one_pole_lowpass(rng.standard_normal(n_swell), 2400.0) * sw_env
    air_r = one_pole_lowpass(rng.standard_normal(n_swell), 2400.0) * sw_env
    left[:n_swell] += air_l
    right[:n_swell] += air_r

    # 2. Lush warm Ebmaj9 stereo pad underneath (0.04s - 3.90s)
    pad_notes = [
        # (freq Hz, start, peak, end, amp)
        (77.78,  0.04, 0.90, 3.88, 0.16),  # Eb2 bass foundation
        (155.56, 0.06, 0.95, 3.88, 0.13),  # Eb3
        (233.08, 0.12, 1.05, 3.85, 0.11),  # Bb3
        (311.13, 0.28, 1.25, 3.85, 0.09),  # Eb4
        (349.23, 0.72, 1.45, 3.82, 0.085), # F4 (adds lush 9th)
        (392.00, 1.15, 1.65, 3.88, 0.105), # G4 (warm major 3rd bloom)
        (587.33, 1.22, 1.80, 3.78, 0.055), # D5 (major 7th shimmer)
    ]
    for freq, s, p, e, a in pad_notes:
        pl, pr = warm_pad_voice(freq, s, p, e, amp=a)
        left += pl
        right += pr

    # 3. Iconic 4-note FM bell-piano startup motif + high sparkle
    # Key of Eb Major: Eb5 -> Bb4 -> F5 -> G5 (+ soft Bb5 halo)
    melody = [
        # (freq Hz, start_s, dur_s, amp, pan, brightness)
        (622.25, 0.10, 1.65, 0.34, -0.22, 2.3),  # Eb5
        (466.16, 0.44, 1.60, 0.28,  0.18, 1.9),  # Bb4
        (698.46, 0.80, 1.75, 0.33, -0.15, 2.4),  # F5
        (783.99, 1.26, 2.35, 0.38,  0.12, 2.6),  # G5 (resolving hero chime)
        (932.33, 1.62, 1.95, 0.15,  0.30, 3.0),  # Bb5 (soft crystalline sparkle)
        (1244.51, 1.76, 1.70, 0.075, -0.32, 2.2), # Eb6 (airy top halo)
    ]
    for freq, start_s, dur_s, amp, pan, bright in melody:
        nl, nr = fm_bell_note(freq, start_s, dur_s, amp=amp, pan=pan, brightness=bright)
        left += nl
        right += nr

    # 4. Silky stereo reverb
    left, right = stereo_reverb(left, right, wet=0.38)

    # 5. Gentle mastering: soft-limit warmth + clean fade-in/fade-out
    left = np.tanh(left * 1.05)
    right = np.tanh(right * 1.05)

    # 10ms fade-in, 350ms smooth cosine fade-out to ensure exact 4.0s silence at end
    fade_in_n = int(0.010 * SAMPLE_RATE)
    fade_out_n = int(0.350 * SAMPLE_RATE)
    fade_in = 0.5 * (1.0 - np.cos(np.pi * np.linspace(0.0, 1.0, fade_in_n)))
    fade_out = 0.5 * (1.0 + np.cos(np.pi * np.linspace(0.0, 1.0, fade_out_n)))

    left[:fade_in_n] *= fade_in
    right[:fade_in_n] *= fade_in
    left[-fade_out_n:] *= fade_out
    right[-fade_out_n:] *= fade_out

    # Peak normalize to -1.0 dBFS (~0.891)
    peak = max(float(np.max(np.abs(left))), float(np.max(np.abs(right))), 1e-12)
    scale = 0.891 / peak
    return left * scale, right * scale


def write_stereo_wav(path: Path, left: np.ndarray, right: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    interleaved = np.empty(len(left) * 2, dtype=np.int16)
    interleaved[0::2] = np.clip(left * 32767.0, -32768, 32767).astype(np.int16)
    interleaved[1::2] = np.clip(right * 32767.0, -32768, 32767).astype(np.int16)

    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(interleaved.tobytes())


def main() -> None:
    left, right = generate_startup_chime()
    write_stereo_wav(OUT_PATH, left, right)
    print(f"Generated 4.00s stereo startup chime: {OUT_PATH}")


if __name__ == "__main__":
    main()

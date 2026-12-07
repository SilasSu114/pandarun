#!/usr/bin/env python3
"""
《熊猫卫士：逆转协议》 (Panda Guard: Reversal Protocol) 宣传片生成脚本 (v3 · 40s 强转场特效 Teaser 版)
- 分辨率: 1920x1080 @ 30fps (Y2K 复古系统风格 + CRT/Glitch + 动效大字排版)
- 时长: 40.0 秒 (少实机画面、零穿模、强视觉转场与高悬念收束)
- 音频: 开机段使用自定义上传的 tools/promo_boot_bgm.wav (5.31s)，主段使用程序合成 Y2K 电子 BGM + 真实 SFX 卡点
- 输出: build/promo_trailer.mp4

用法:
    python tools/generate_promo_video.py
"""

from __future__ import annotations

import math
import os
import subprocess
import sys
import tempfile
import time
import wave
from pathlib import Path
from typing import Dict, List, Tuple

import imageio_ffmpeg
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFont

# ==============================================================================
# 全局常量与路径配置
# ==============================================================================
ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "assets"
BOOT_BGM_WAV = ROOT / "tools" / "promo_boot_bgm.wav"
OUTPUT_MP4 = ROOT / "build" / "promo_trailer.mp4"

W, H = 1920, 1080
FPS = 30
DURATION = 40.0
TOTAL_FRAMES = int(DURATION * FPS)
SR = 44100

STAGE_SIZE = 860
STAGE_X = (W - STAGE_SIZE) // 2  # 530
STAGE_Y = 124
PSD_SIZE = 1024.0
S = STAGE_SIZE / PSD_SIZE

# 配色方案 (Y2K Win98 / CRT / 终端)
C_WIN_BG = (192, 192, 192)
C_WIN_LIGHT = (240, 240, 240)
C_TITLE_BLUE = (10, 36, 106)
C_CYAN = (0, 240, 255)
C_GREEN = (57, 255, 136)
C_RED = (255, 56, 76)
C_ORANGE = (255, 138, 42)
C_YELLOW = (255, 224, 72)
C_WHITE = (244, 248, 255)
C_MUTED = (152, 170, 196)


# ==============================================================================
# 缓动与工具函数
# ==============================================================================
def clamp(x: float, lo: float = 0.0, hi: float = 1.0) -> float:
    return lo if x < lo else (hi if x > hi else x)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def ease_out_cubic(t: float) -> float:
    t = clamp(t)
    return 1.0 - (1.0 - t) ** 3


def ease_in_out_cubic(t: float) -> float:
    t = clamp(t)
    return 4 * t * t * t if t < 0.5 else 1.0 - ((-2 * t + 2) ** 3) / 2.0


def ease_out_back(t: float) -> float:
    t = clamp(t)
    c1 = 1.70158
    c3 = c1 + 1.0
    return 1.0 + c3 * ((t - 1.0) ** 3) + c1 * ((t - 1.0) ** 2)


def paste_centered(dst: Image.Image, sprite: Image.Image, cx: float, cy: float) -> None:
    dst.paste(sprite, (int(round(cx - sprite.width * 0.5)), int(round(cy - sprite.height * 0.5))), sprite)


def draw_9slice(dst: Image.Image, tex: Image.Image, rect_psd: Tuple[float, float, float, float], m: int = 8) -> None:
    x1, y1, x2, y2 = [int(round(v * S)) for v in rect_psd]
    rw, rh = max(1, x2 - x1), max(1, y2 - y1)
    tw, th = tex.size
    m = min(m, tw // 3, th // 3, rw // 2, rh // 2)
    out = Image.new("RGBA", (rw, rh), (0, 0, 0, 0))
    xs_s, ys_s = [0, m, tw - m, tw], [0, m, th - m, th]
    xs_d, ys_d = [0, m, rw - m, rw], [0, m, rh - m, rh]
    for iy in range(3):
        for ix in range(3):
            sw, sh = xs_s[ix + 1] - xs_s[ix], ys_s[iy + 1] - ys_s[iy]
            dw, dh = xs_d[ix + 1] - xs_d[ix], ys_d[iy + 1] - ys_d[iy]
            if sw > 0 and sh > 0 and dw > 0 and dh > 0:
                crop = tex.crop((xs_s[ix], ys_s[iy], xs_s[ix + 1], ys_s[iy + 1]))
                if (dw, dh) != (sw, sh):
                    crop = crop.resize((dw, dh), Image.NEAREST)
                out.paste(crop, (xs_d[ix], ys_d[iy]), crop)
    dst.paste(out, (x1, y1), out)


# ==============================================================================
# 字体加载
# ==============================================================================
class FontBank:
    def __init__(self) -> None:
        self.cn_bold_path = self._find_font([r"C:\Windows\Fonts\msyhbd.ttc", r"C:\Windows\Fonts\simhei.ttf", r"C:\Windows\Fonts\msyh.ttc"])
        self.cn_reg_path = self._find_font([r"C:\Windows\Fonts\msyh.ttc", r"C:\Windows\Fonts\simhei.ttf"])
        self.mono_bold_path = self._find_font([r"C:\Windows\Fonts\consolab.ttf", r"C:\Windows\Fonts\courbd.ttf", r"C:\Windows\Fonts\consola.ttf"])
        self.mono_reg_path = self._find_font([r"C:\Windows\Fonts\consola.ttf", r"C:\Windows\Fonts\cour.ttf"])
        self._cache: Dict[Tuple[str, int], ImageFont.FreeTypeFont] = {}

    @staticmethod
    def _find_font(candidates: List[str]) -> str:
        for p in candidates:
            if os.path.exists(p):
                return p
        raise FileNotFoundError(f"未找到可用系统字体: {candidates}")

    def get(self, kind: str, size: int) -> ImageFont.FreeTypeFont:
        key = (kind, size)
        if key not in self._cache:
            path = {"cn_b": self.cn_bold_path, "cn": self.cn_reg_path, "mono_b": self.mono_bold_path, "mono": self.mono_reg_path}[kind]
            self._cache[key] = ImageFont.truetype(path, size)
        return self._cache[key]


# ==============================================================================
# 音频合成 (自定义开机音频 + 40s Y2K 电子 BGM + 真实 SFX 卡点)
# ==============================================================================
def load_wav_stereo(path: Path) -> np.ndarray:
    with wave.open(str(path), "rb") as wf:
        ch, sw, rate, n = wf.getnchannels(), wf.getsampwidth(), wf.getframerate(), wf.getnframes()
        raw = wf.readframes(n)
    if sw == 2:
        data = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
    elif sw == 1:
        data = (np.frombuffer(raw, dtype=np.uint8).astype(np.float32) - 128.0) / 128.0
    else:
        raise ValueError(f"Unsupported sample width {sw}")
    stereo = np.stack([data, data], axis=1) if ch == 1 else data.reshape(-1, ch)[:, :2]
    if rate != SR:
        old_len = len(stereo)
        new_len = int(old_len * SR / rate)
        x_old, x_new = np.linspace(0.0, 1.0, old_len), np.linspace(0.0, 1.0, new_len)
        stereo = np.stack([np.interp(x_new, x_old, stereo[:, 0]), np.interp(x_new, x_old, stereo[:, 1])], axis=1).astype(np.float32)
    return stereo


def midi_to_hz(note: float) -> float:
    return 440.0 * (2.0 ** ((note - 69.0) / 12.0))


def synth_kick(dur: float = 0.18) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float32) / SR
    phase = 2.0 * np.pi * np.cumsum(145.0 * np.exp(-t * 26.0) + 42.0) / SR
    sig = (np.sin(phase) * np.exp(-t * 16.0) + np.exp(-t * 180.0) * 0.35) * 0.85
    return np.stack([sig, sig], axis=1)


def synth_snare(dur: float = 0.15) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float32) / SR
    noise = np.random.default_rng(42).uniform(-1.0, 1.0, n).astype(np.float32)
    sig = (noise * np.exp(-t * 22.0) * 0.55 + np.sin(2.0 * np.pi * 190.0 * t) * np.exp(-t * 28.0) * 0.45) * 0.65
    return np.stack([sig, sig], axis=1)


def synth_hihat(dur: float = 0.055, amp: float = 0.22) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float32) / SR
    noise = np.random.default_rng(108).uniform(-1.0, 1.0, n).astype(np.float32)
    sig = np.diff(noise, prepend=0.0) * np.exp(-t * 65.0) * amp
    return np.stack([sig, sig], axis=1)


def synth_note(freq: float, dur: float, wave_type: str = "square", amp: float = 0.25, attack: float = 0.006, release: float = 0.04, detune: float = 0.004) -> np.ndarray:
    n = max(1, int(dur * SR))
    t = np.arange(n, dtype=np.float32) / SR

    def osc(f: float) -> np.ndarray:
        ph = (f * t) % 1.0
        if wave_type == "square":
            return np.where(ph < 0.5, 1.0, -1.0).astype(np.float32)
        if wave_type == "pulse25":
            return np.where(ph < 0.25, 1.0, -1.0).astype(np.float32)
        if wave_type == "saw":
            return (2.0 * ph - 1.0).astype(np.float32)
        if wave_type == "tri":
            return (4.0 * np.abs(ph - 0.5) - 1.0).astype(np.float32)
        return np.sin(2.0 * np.pi * f * t).astype(np.float32)

    env = np.ones(n, dtype=np.float32)
    a_n, r_n = min(n, int(attack * SR)), min(n, int(release * SR))
    if a_n > 0:
        env[:a_n] = np.linspace(0.0, 1.0, a_n, dtype=np.float32)
    if r_n > 0:
        env[-r_n:] *= np.linspace(1.0, 0.0, r_n, dtype=np.float32)
    env *= (0.35 + 0.65 * np.exp(-t * 2.2))
    return np.stack([osc(freq * (1.0 - detune)) * env * amp, osc(freq * (1.0 + detune)) * env * amp], axis=1)


def mix_into(buf: np.ndarray, clip: np.ndarray, start_sec: float, gain: float = 1.0) -> None:
    idx = int(start_sec * SR)
    if idx >= len(buf) or idx + len(clip) <= 0:
        return
    src_start, dst_start = max(0, -idx), max(0, idx)
    length = min(len(clip) - src_start, len(buf) - dst_start)
    if length > 0:
        buf[dst_start : dst_start + length] += clip[src_start : src_start + length] * gain


def build_audio_track(wav_out: Path) -> None:
    print("[Audio] 正在合成 40s Teaser 音轨（使用自定义开机 BGM）...")
    mix = np.zeros((int(DURATION * SR), 2), dtype=np.float32)

    # 1. 开机段 (0.0s - 5.31s): 直接使用用户上传的开机动画 BGM！
    boot_clip = load_wav_stereo(BOOT_BGM_WAV)
    mix_into(mix, boot_clip, 0.15, 0.95)

    # 2. 加载游戏真实 SFX
    sfx_dir = ASSETS / "audio" / "sfx"
    sfx = {name: load_wav_stereo(sfx_dir / f"{name}.wav") for name in ["rotate", "jump", "interact", "pickup", "clear", "death", "ui_click"]}

    kick, snare = synth_kick(), synth_snare()
    hh_soft, hh_loud = synth_hihat(0.045, 0.14), synth_hihat(0.070, 0.24)
    sixteenth = (60.0 / 130.0) / 4.0

    chords_main = [
        (45, [57, 60, 64, 69]),
        (41, [53, 57, 60, 65]),
        (48, [60, 64, 67, 72]),
        (43, [55, 59, 62, 67]),
    ]
    chords_virus = [
        (45, [57, 60, 64, 69]),
        (46, [58, 62, 65, 70]),
        (43, [55, 58, 62, 67]),
        (40, [52, 56, 59, 64]),
    ]
    mel_main = [69, 0, 72, 76, 74, 0, 72, 69, 67, 0, 69, 72, 71, 0, 67, 64]
    mel_virus = [76, 77, 76, 72, 70, 0, 72, 74, 76, 79, 77, 76, 74, 72, 71, 69]

    # 8.2s - 11.0s USB 扫描蓄力上扬
    rn = int(2.8 * SR)
    riser = np.sin(2.0 * np.pi * np.cumsum(np.linspace(55.0, 240.0, rn, dtype=np.float32)) / SR) * np.linspace(0.02, 0.28, rn, dtype=np.float32)
    mix_into(mix, np.stack([riser, riser], axis=1), 8.2, 0.75)

    # 主段高能 BGM: 11.0s ~ 30.5s
    t_cur, step = 11.0, 0
    while t_cur < 30.5:
        bar_idx = (step // 16) % 4
        sub_step = step % 16
        in_virus = t_cur >= 25.5
        root_n, arp_notes = (chords_virus if in_virus else chords_main)[bar_idx]
        mel = mel_virus if in_virus else mel_main
        energy = 1.20 if in_virus else 0.95

        if sub_step % 4 == 0:
            mix_into(mix, kick, t_cur, 0.60 * min(1.1, energy))
        if sub_step in (4, 12):
            mix_into(mix, snare, t_cur, 0.46 * min(1.1, energy))
        if in_virus or sub_step % 2 == 0:
            mix_into(mix, hh_loud if sub_step % 4 == 2 else hh_soft, t_cur, 0.56 * energy)
        if sub_step % 2 == 0:
            b_note = root_n if (sub_step % 4 == 0) else root_n + 12
            mix_into(mix, synth_note(midi_to_hz(b_note), sixteenth * 1.7, "saw" if in_virus else "square", 0.16 * energy), t_cur)
        mix_into(mix, synth_note(midi_to_hz(arp_notes[sub_step % len(arp_notes)]), sixteenth * 0.9, "pulse25", 0.08 * energy), t_cur)
        if t_cur >= 14.5 and sub_step % 2 == 0:
            m_note = mel[(step // 2) % len(mel)]
            if m_note > 0:
                mix_into(mix, synth_note(midi_to_hz(m_note), sixteenth * 2.1, "saw" if in_virus else "square", 0.13 * energy, detune=0.005), t_cur)

        t_cur += sixteenth
        step += 1

    # 30.5s 悬念骤停低频重击
    bn = int(1.5 * SR)
    tb = np.arange(bn, dtype=np.float32) / SR
    boom = np.sin(2.0 * np.pi * np.cumsum(120.0 * np.exp(-tb * 4.0) + 28.0) / SR) * np.exp(-tb * 2.6) * 0.72
    mix_into(mix, np.stack([boom, boom], axis=1), 30.5)

    # Act 5 (34.0s - 40.0s) 温暖 Y2K 终章和弦 Pad
    for note in [48, 55, 60, 64, 67, 71]:
        mix_into(mix, synth_note(midi_to_hz(note), 5.6, "tri", 0.09, attack=0.35, release=2.2, detune=0.006), 34.1)

    # SFX 卡点
    sfx_events = [
        # Act 1: 弹窗雨 & USB 扫描
        (5.55, "death", 0.95),
        (6.20, "ui_click", 0.90),
        (6.65, "ui_click", 0.90),
        (7.10, "ui_click", 0.90),
        (7.55, "ui_click", 0.90),
        (8.25, "interact", 0.85),
        # Act 2: 90° 旋转动效 + Lv.1 意象旋转
        (11.60, "rotate", 1.05),
        (13.10, "rotate", 1.05),
        (16.00, "rotate", 1.10),
        # Act 3: 扫描红光染色 + 文件夹穿梭
        (19.50, "clear", 0.95),
        (22.10, "interact", 0.90),
        (23.60, "pickup", 0.95),
        # Act 4: 病毒强制旋转快剪 + 悬念警报
        (25.55, "death", 0.80),
        (26.80, "rotate", 1.05),
        (28.10, "rotate", 1.05),
        (29.40, "rotate", 1.05),
        (30.55, "death", 0.92),
        # Act 5: 片尾定版
        (34.15, "clear", 0.95),
        (36.80, "ui_click", 0.60),
    ]
    for ts, name, gain in sfx_events:
        mix_into(mix, sfx[name], ts, gain)

    fade_n = int(1.5 * SR)
    mix[-fade_n:] *= np.linspace(1.0, 0.0, fade_n, dtype=np.float32)[:, None]
    mix = np.tanh(mix * 1.15) * 0.92
    pcm = (np.clip(mix, -1.0, 1.0) * 32767.0).astype(np.int16)

    with wave.open(str(wav_out), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


# ==============================================================================
# 资产预加载
# ==============================================================================
class AssetBank:
    def __init__(self) -> None:
        self.menu_16x9 = Image.open(ASSETS / "ui" / "menu_16x9.png").convert("RGB").resize((W, H), Image.LANCZOS)
        self.blue_code = Image.open(ASSETS / "ui" / "blue_code_bg.png").convert("RGB").resize((W, H), Image.LANCZOS)
        self.xp_logo = Image.open(ASSETS / "ui" / "xp_boot_logo.png").convert("RGBA")
        self.virus_popup = Image.open(ASSETS / "ui" / "virus_confirmed.png").convert("RGBA")
        self.main_popup = Image.open(ASSETS / "ui" / "main_menu_popup.png").convert("RGBA")
        self.player_idle = Image.open(ASSETS / "player" / "idle" / "frame_00.png").convert("RGBA")
        self.player_walk = [Image.open(ASSETS / "player" / "walk" / f"frame_{i:02d}.png").convert("RGBA") for i in range(5)]
        self.usb_frames = [Image.open(ASSETS / "cutscenes" / "usb_scan" / f"frame_{i:02d}.png").convert("RGBA") for i in range(13)]

        # 干净的关卡静态展示素材 (不编排穿模移动路径，只做意象/转场展示)
        self.lv1 = self._load_stage(ASSETS / "levels" / "lv1_circuit" / "composite.png")
        self.lv2_bw = self._load_stage(ASSETS / "levels" / "lv2_desktop_bw" / "composite.png")
        self.lv2_col = self._load_stage(ASSETS / "levels" / "lv2_desktop_color" / "composite.png")
        self.lv3_out = self._load_stage(ASSETS / "levels" / "lv3_out" / "composite.png")

        # Lv.3 IN1 真实 9宫格静态底图 + 滑落预览栏元素
        in1_dir = ASSETS / "levels" / "lv3_in1"
        in1 = Image.open(in1_dir / "layer_01.png").convert("RGBA").resize((STAGE_SIZE, STAGE_SIZE), Image.LANCZOS)
        p9 = Image.open(in1_dir / "platform_9slice.png").convert("RGBA")
        for r in [(492, 680, 624, 738), (660, 595, 792, 653), (828, 510, 960, 568), (600, 326, 732, 384),
                  (318, 418, 588, 474), (318, 474, 378, 598), (64, 418, 122, 550), (154, 578, 212, 710), (260, 696, 318, 828)]:
            draw_9slice(in1, p9, r, m=8)
        self.lv3_in1_base = in1
        self.lv3_preview_box = self._fit_psd_sprite(in1_dir / "preview_box.png", (408, 114, 600, 296))
        self.lv3_log_icon = self._fit_psd_sprite(in1_dir / "log_icon.png", (428, 328, 504, 416))

        self.lv4_c1 = self._load_stage(ASSETS / "levels" / "lv4_c1" / "composite.png")
        self.lv4_c2 = self._load_stage(ASSETS / "levels" / "lv4_c2" / "composite.png")
        self.lv4_c3 = self._load_stage(ASSETS / "levels" / "lv4_c3" / "composite.png")

        self.shell_bg = ImageEnhance.Brightness(self.blue_code).enhance(0.20)
        self.shell_bg_red = Image.blend(self.shell_bg, Image.new("RGB", (W, H), (46, 8, 16)), 0.58)
        self.menu_dim = ImageEnhance.Brightness(self.menu_16x9).enhance(0.45)

        yy = np.linspace(-1.0, 1.0, H, dtype=np.float32)[:, None]
        xx = np.linspace(-1.0, 1.0, W, dtype=np.float32)[None, :]
        vig = 1.0 - 0.24 * (xx * xx * 0.65 + yy * yy * 0.85)
        scan = np.ones((H, 1), dtype=np.float32)
        scan[1::3, 0] = 0.90
        self.crt_mask = np.clip(vig * scan, 0.62, 1.0)[:, :, None]

    @staticmethod
    def _load_stage(path: Path) -> Image.Image:
        return Image.open(path).convert("RGB").resize((STAGE_SIZE, STAGE_SIZE), Image.LANCZOS)

    @staticmethod
    def _fit_psd_sprite(path: Path, rect_psd: Tuple[float, float, float, float]) -> Image.Image:
        im = Image.open(path).convert("RGBA")
        rw, rh = (rect_psd[2] - rect_psd[0]) * S, (rect_psd[3] - rect_psd[1]) * S
        sc = min(rw / max(im.width, 1), rh / max(im.height, 1))
        return im.resize((max(1, int(im.width * sc)), max(1, int(im.height * sc))), Image.NEAREST)

    def get_player(self, t: float, mode: str = "idle", size: int = 86) -> Image.Image:
        sp = self.player_idle if mode == "idle" else self.player_walk[int(t * 10) % len(self.player_walk)]
        return sp.resize((size, size), Image.LANCZOS)


# ==============================================================================
# UI 与特效组件
# ==============================================================================
def draw_win98_panel(draw: ImageDraw.ImageDraw, box: Tuple[int, int, int, int], title: str, fonts: FontBank, title_color: Tuple[int, int, int] = C_TITLE_BLUE, body_color: Tuple[int, int, int] = (18, 24, 38), border_accent: Tuple[int, int, int] = (140, 160, 190)) -> None:
    x0, y0, x1, y1 = box
    draw.rectangle([x0, y0, x1, y1], fill=body_color, outline=border_accent, width=2)
    draw.line([(x0 + 2, y0 + 2), (x1 - 2, y0 + 2)], fill=C_WIN_LIGHT, width=1)
    draw.line([(x0 + 2, y0 + 2), (x0 + 2, y1 - 2)], fill=C_WIN_LIGHT, width=1)
    draw.rectangle([x0 + 3, y0 + 3, x1 - 3, y0 + 37], fill=title_color)
    draw.text((x0 + 14, y0 + 7), title, font=fonts.get("cn_b", 18), fill=C_WHITE)
    bx = x1 - 28
    for sym in ["x", "□", "_"]:
        draw.rectangle([bx, y0 + 8, bx + 20, y0 + 28], fill=C_WIN_BG, outline=(40, 40, 40), width=1)
        draw.text((bx + 5, y0 + 7), sym, font=fonts.get("mono_b", 15), fill=(20, 20, 20))
        bx -= 24


def draw_retro_topbar(draw: ImageDraw.ImageDraw, fonts: FontBank, t: float, status_text: str, accent: Tuple[int, int, int]) -> None:
    draw.rectangle([0, 0, W, 56], fill=(12, 18, 32))
    draw.line([(0, 56), (W, 56)], fill=accent, width=2)
    draw.rectangle([20, 14, 36, 42], fill=accent)
    draw.text((48, 14), "C:\\SYSTEM32\\PANDA_GUARD.EXE  //  REVERSAL PROTOCOL v1.6.1", font=fonts.get("mono_b", 22), fill=C_WHITE)
    tc = f"{int(t // 60):02d}:{t % 60:05.2f}  |  {status_text}"
    bb = draw.textbbox((0, 0), tc, font=fonts.get("mono_b", 20))
    draw.text((W - (bb[2] - bb[0]) - 28, 16), tc, font=fonts.get("mono_b", 20), fill=accent)


def draw_centered_text(draw: ImageDraw.ImageDraw, y: int, text: str, font: ImageFont.FreeTypeFont, fill: Tuple[int, int, int], cx: int = W // 2, shadow: bool = True) -> None:
    bb = draw.textbbox((0, 0), text, font=font)
    x = cx - (bb[2] - bb[0]) // 2
    if shadow:
        draw.text((x + 3, y + 3), text, font=font, fill=(0, 0, 0))
    draw.text((x, y), text, font=font, fill=fill)


def draw_kinetic_side_tag(draw: ImageDraw.ImageDraw, fonts: FontBank, left_code: str, left_sub: str, right_title: str, right_en: str, accent: Tuple[int, int, int]) -> None:
    """简洁高质感左右侧栏（配合居中 1:1 视觉转场舞台，不显得杂乱）。"""
    # 左侧垂直大标
    draw.rectangle([48, 124, 468, 330], fill=(12, 18, 32), outline=accent, width=2)
    draw.text((74, 146), left_code, font=fonts.get("mono_b", 58), fill=accent)
    draw.text((74, 224), left_sub, font=fonts.get("cn_b", 32), fill=C_WHITE)
    draw.line([(74, 286), (438, 286)], fill=accent, width=2)

    # 右侧核心卖点大字卡
    draw.rectangle([1452, 124, 1872, 430], fill=(12, 18, 32), outline=accent, width=2)
    draw.text((1478, 152), right_en, font=fonts.get("mono_b", 20), fill=accent)
    hy = 196
    for line in right_title.split("\n"):
        draw.text((1478, hy), line, font=fonts.get("cn_b", 40), fill=C_WHITE)
        hy += 56


def apply_crt_and_glitch(img: Image.Image, crt_mask: np.ndarray, glitch_strength: float = 0.0, frame_idx: int = 0, flash_alpha: float = 0.0, flash_color: Tuple[int, int, int] = (255, 255, 255)) -> bytes:
    arr = np.asarray(img, dtype=np.float32) * crt_mask
    if glitch_strength > 0.01:
        rng = np.random.default_rng(frame_idx * 7919 + 13)
        shift_px = max(2, int(15 * glitch_strength))
        arr[:, shift_px:, 0] = arr[:, :-shift_px, 0]
        arr[:, :-shift_px, 2] = arr[:, shift_px:, 2]
        for _ in range(int(3 + 9 * glitch_strength)):
            y0 = int(rng.integers(0, H - 30))
            sh = int(rng.integers(6, 28))
            dx = int(rng.integers(-int(50 * glitch_strength), int(50 * glitch_strength) + 1))
            if dx != 0:
                arr[y0 : y0 + sh] = np.roll(arr[y0 : y0 + sh], dx, axis=1)
    if flash_alpha > 0.005:
        fc = np.array(flash_color, dtype=np.float32)[None, None, :]
        arr = arr * (1.0 - flash_alpha) + fc * flash_alpha
    return np.clip(arr, 0, 255).astype(np.uint8).tobytes()


# ==============================================================================
# 40 秒强转场特效 Teaser 渲染器
# ==============================================================================
def render_frame(frame_idx: int, assets: AssetBank, fonts: FontBank) -> bytes:
    t = frame_idx / FPS
    glitch, flash_a, flash_c = 0.0, 0.0, (255, 255, 255)

    # --------------------------------------------------------------------------
    # ACT 0 (0.0s - 5.5s): 复古 CRT + XP 开机动画 (完整同步用户上传的 5.31s 开机 BGM!)
    # --------------------------------------------------------------------------
    if t < 5.5:
        img = Image.new("RGB", (W, H), (0, 0, 0))
        draw = ImageDraw.Draw(img)
        if t < 0.75:
            p = ease_out_cubic(t / 0.75)
            bw = int(W * ease_out_cubic(min(1.0, t / 0.3)))
            bh = max(4, int(H * p * 0.14)) if t < 0.38 else int(H * ease_out_cubic((t - 0.38) / 0.37))
            cv = int(210 * (1.0 - p * 0.75))
            draw.rectangle([(W - bw) // 2, (H - bh) // 2, (W + bw) // 2, (H + bh) // 2], fill=(cv // 4, cv // 2, cv))
        else:
            lt = t - 0.75
            logo = assets.xp_logo.resize((360, 320), Image.LANCZOS)
            img.paste(logo, ((W - 360) // 2, 210), logo)
            draw_centered_text(draw, 558, "PANDA GUARD OS", fonts.get("mono_b", 50), C_WHITE)
            draw_centered_text(draw, 620, "SYSTEM ANTIVIRUS EDITION  ·  v1.6.1", fonts.get("mono", 22), C_MUTED)
            bx0, by0, bx1, by1 = W // 2 - 220, 692, W // 2 + 220, 724
            draw.rectangle([bx0, by0, bx1, by1], outline=(160, 180, 210), width=2)
            pos = int(((lt * 240) % 460) - 60)
            for k in range(3):
                sx = bx0 + 6 + pos + k * 24
                if bx0 + 4 <= sx <= bx1 - 24:
                    draw.rectangle([sx, by0 + 5, sx + 18, by1 - 5], fill=(42, 130, 255))
        return apply_crt_and_glitch(img, assets.crt_mask, glitch, frame_idx, flash_a, flash_c)

    # --------------------------------------------------------------------------
    # ACT 1 (5.5s - 11.0s): 红色弹窗瀑布流 + USB 扫描过场
    # --------------------------------------------------------------------------
    if t < 11.0:
        lt = t - 5.5
        if lt < 2.7:
            # 5.5 - 8.2s: 病毒误判主弹窗 + Win98 警报弹窗瀑布雨特效！
            glitch = 0.55 if lt < 0.4 else 0.16
            if lt < 0.25:
                flash_a, flash_c = (1.0 - lt / 0.25) * 0.65, C_RED
            img = assets.shell_bg_red.copy()
            draw = ImageDraw.Draw(img)
            draw.rectangle([0, 0, W, 72], fill=(160, 16, 32))
            draw.rectangle([0, H - 72, W, H], fill=(160, 16, 32))
            draw_centered_text(draw, 18, "[!]  FIREWALL ALERT: SIGNATURE EXPIRED  //  QUARANTINE INITIATED  [!]", fonts.get("mono_b", 28), C_WHITE)
            draw_centered_text(draw, H - 54, "STATUS: PANDA_GUARD.EXE CLASSIFIED AS MALICIOUS CODE", fonts.get("mono_b", 24), C_YELLOW)

            # 错落弹出的复古警报弹窗雨
            cascades = [
                (0.65, (140, 140, 660, 310), "FIREWALL.EXE", "ERROR 0x04: 签名库已过期"),
                (1.10, (1240, 150, 1780, 320), "QUARANTINE", "正在强制隔离 PANDA_GUARD"),
                (1.55, (180, 720, 720, 890), "SYSTEM_LOG", "WARNING: 检测到未知篡改"),
                (2.00, (1180, 710, 1740, 880), "ACCESS_DENIED", "管理员权限已被劫持"),
            ]
            for ts_c, box, ttl, msg in cascades:
                if lt >= ts_c:
                    draw_win98_panel(draw, box, ttl, fonts, title_color=(170, 20, 38), body_color=(24, 12, 18), border_accent=C_RED)
                    draw.text((box[0] + 28, box[1] + 76), msg, font=fonts.get("cn_b", 26), fill=C_YELLOW)

            pop = assets.virus_popup.resize((920, 284), Image.LANCZOS)
            sx = int(math.sin(lt * 65.0) * 9 * max(0.0, 1.0 - lt * 0.6))
            img.paste(pop, ((W - 920) // 2 + sx, 340), pop)
        else:
            # 8.2 - 11.0s: USB 扫描序列帧过场 + 大字世界观引入
            st = lt - 2.7  # 0..2.8s
            img = assets.shell_bg.copy()
            draw = ImageDraw.Draw(img)
            uf = assets.usb_frames[min(len(assets.usb_frames) - 1, int(st / 2.8 * len(assets.usb_frames)))]
            sc = 1.04 + 0.10 * (st / 2.8)
            uf_r = uf.resize((int(uf.width * sc), int(uf.height * sc)), Image.LANCZOS)
            img.paste(uf_r, ((W - uf_r.width) // 2, (H - uf_r.height) // 2 - 50), uf_r)
            draw.rectangle([0, H - 220, W, H], fill=(8, 12, 22))
            draw.line([(0, H - 220), (W, H - 220)], fill=C_CYAN, width=3)
            draw_centered_text(draw, H - 178, "签名库过期，最老牌的杀毒程序被误判隔离", fonts.get("cn_b", 44), C_WHITE)
            draw_centered_text(draw, H - 112, "INITIATING REVERSAL PROTOCOL  //  突破封锁，净化系统", fonts.get("cn_b", 26), C_CYAN)
            if st > 2.5:
                flash_a, flash_c = (st - 2.5) / 0.3, C_CYAN

        return apply_crt_and_glitch(img, assets.crt_mask, glitch, frame_idx, flash_a, flash_c)

    # --------------------------------------------------------------------------
    # ACT 2 (11.0s - 18.5s): 核心卖点动效「顺时针旋转 90°」+ 4s 干净 Lv.1 意象旋转
    # --------------------------------------------------------------------------
    if t < 18.5:
        lt = t - 11.0  # 0..7.5s
        img = assets.shell_bg.copy()
        draw = ImageDraw.Draw(img)

        if lt < 3.5:
            # 11.0 - 14.5s: 纯动效概念转场 (巨型旋转机械罗盘 + SPACE 键发光 + 大字排版)
            rot1 = 90.0 * ease_in_out_cubic(clamp((lt - 0.6) / 0.55))
            rot2 = 90.0 * ease_in_out_cubic(clamp((lt - 2.1) / 0.55))
            ang = rot1 + rot2

            # 旋转的 1:1 几何线框与罗盘
            cx, cy = W // 2, H // 2
            for rad_r, col, w_line in [(390, (24, 64, 96), 2), (320, C_CYAN, 4), (240, (40, 120, 150), 2)]:
                draw.ellipse([cx - rad_r, cy - rad_r, cx + rad_r, cy + rad_r], outline=col, width=w_line)
            # 旋转正方形外框
            rad_a = math.radians(ang)
            ca, sa = math.cos(rad_a), math.sin(rad_a)
            hs = 260
            corners = [(-hs, -hs), (hs, -hs), (hs, hs), (-hs, hs)]
            r_pts = [(cx + x * ca - y * sa, cy + x * sa + y * ca) for x, y in corners]
            draw.polygon(r_pts, outline=C_CYAN, width=5)

            # 中心发光 SPACE 按键 + 卖点大字
            pressed = (0.55 <= lt <= 0.95) or (2.05 <= lt <= 2.45)
            key_fill = C_CYAN if pressed else (14, 28, 52)
            key_txt = (8, 16, 28) if pressed else C_CYAN
            draw.rectangle([cx - 170, cy - 165, cx + 170, cy - 95], fill=key_fill, outline=C_CYAN, width=4)
            draw_centered_text(draw, cy - 148, "[  SPACE  ]", fonts.get("mono_b", 36), key_txt, shadow=False)

            draw_centered_text(draw, cy - 46, "顺时针旋转 90°", fonts.get("cn_b", 76), C_WHITE)
            draw_centered_text(draw, cy + 54, "旋转整个世界，重构重力法则", fonts.get("cn_b", 36), C_CYAN)
            draw_centered_text(draw, cy + 116, f"STAGE ANGLE: {int(round(ang)):03d}°  //  PHYSICS PAUSED ON ROTATE", fonts.get("mono_b", 22), C_YELLOW)

            if lt > 3.2:
                flash_a, flash_c = (lt - 3.2) / 0.3 * 0.7, C_CYAN
        else:
            # 14.5 - 18.5s: 4秒干净 Lv.1 意象展示 (无穿模移动！纯展示 1:1 旋转舞台 0° -> 90° 旋转奇观)
            st = lt - 3.5  # 0..4.0s
            angle = 90.0 * ease_in_out_cubic(clamp((st - 1.5) / 0.65))
            rot_stage = assets.lv1.rotate(-angle, resample=Image.BICUBIC, fillcolor=(12, 18, 32))
            img.paste(rot_stage, (STAGE_X, STAGE_Y))
            draw.rectangle([STAGE_X - 4, STAGE_Y - 4, STAGE_X + STAGE_SIZE + 4, STAGE_Y + STAGE_SIZE + 4], outline=C_CYAN, width=4)

            if 1.4 <= st <= 2.25:
                draw.rectangle([STAGE_X + 145, STAGE_Y + 34, STAGE_X + 715, STAGE_Y + 96], fill=(10, 24, 48), outline=C_CYAN, width=3)
                draw_centered_text(draw, STAGE_Y + 48, ">>  顺时针旋转 90°  [ROTATION STAGE]", fonts.get("cn_b", 24), C_CYAN, cx=W // 2)

            draw_retro_topbar(draw, fonts, t, "CORE MECHANIC // CLOCKWISE ROTATION", C_CYAN)
            draw_kinetic_side_tag(draw, fonts, f"{int(round(angle)):03d}°", "旋转舞台", "顺时针旋转\n重构空间重力", "CLOCKWISE 90°", C_CYAN)

        return apply_crt_and_glitch(img, assets.crt_mask, glitch, frame_idx, flash_a, flash_c)

    # --------------------------------------------------------------------------
    # ACT 3 (18.5s - 25.5s): 视觉奇观转场 (红光扫描染色转场 + 文件夹隧道叠化转场)
    # --------------------------------------------------------------------------
    if t < 25.5:
        lt = t - 18.5  # 0..7.0s
        img = assets.shell_bg.copy()
        draw = ImageDraw.Draw(img)

        if lt < 3.5:
            # 18.5 - 22.0s: 扫描红光横扫黑白桌面 -> 扫过之处瞬间恢复绚丽原色！
            wipe_p = ease_in_out_cubic(clamp((lt - 0.5) / 1.8))
            wipe_x = int(STAGE_SIZE * wipe_p)
            stage = assets.lv2_bw.copy()
            if wipe_x > 0:
                stage.paste(assets.lv2_col.crop((0, 0, wipe_x, STAGE_SIZE)), (0, 0))
            sd = ImageDraw.Draw(stage)
            if 0.45 <= lt <= 2.45:
                sd.line([(wipe_x, 0), (wipe_x, STAGE_SIZE)], fill=(255, 42, 68), width=8)
                sd.line([(wipe_x, 0), (wipe_x, STAGE_SIZE)], fill=(255, 225, 230), width=3)

            img.paste(stage, (STAGE_X, STAGE_Y))
            draw.rectangle([STAGE_X - 4, STAGE_Y - 4, STAGE_X + STAGE_SIZE + 4, STAGE_Y + STAGE_SIZE + 4], outline=C_GREEN, width=4)
            draw_retro_topbar(draw, fonts, t, "VISUAL SHIFT // DESKTOP RESTORE", C_GREEN)
            draw_kinetic_side_tag(draw, fonts, "LV.02", "混乱桌面", "躲避扫描光线\n唤醒桌面原色", "SCANNING LASER", C_GREEN)
        else:
            # 22.0 - 25.5s: 文件夹 3D 缩放隧道转场 -> 滑落真实 PREVIEW 预览栏定格
            st = lt - 3.5  # 0..3.5s
            if st < 1.1:
                # 缩放钻入表世界文件夹转场
                zp = ease_in_out_cubic(st / 1.1)
                zoom = 1.0 + 1.1 * zp
                nw = int(STAGE_SIZE * zoom)
                zoomed = assets.lv3_out.resize((nw, nw), Image.BILINEAR)
                crop_x = (nw - STAGE_SIZE) // 2
                stage = zoomed.crop((crop_x, crop_x, crop_x + STAGE_SIZE, crop_x + STAGE_SIZE))
                if st > 0.85:
                    flash_a, flash_c = (st - 0.85) / 0.25 * 0.75, C_CYAN
            else:
                # 里世界真实 9宫格 + 滑落真实 PREVIEW 栏定格
                st2 = st - 1.1
                stage_rgba = assets.lv3_in1_base.copy()
                slide_p = ease_out_cubic(clamp((st2 - 0.45) / 0.65))
                dy_off = lerp(-340.0, 0.0, slide_p) * S
                paste_centered(stage_rgba, assets.lv3_preview_box, 504 * S, 205 * S + dy_off)
                paste_centered(stage_rgba, assets.lv3_log_icon, 466 * S, 372 * S + dy_off)
                sd = ImageDraw.Draw(stage_rgba)
                sy1, sy2 = int(311 * S + dy_off), int(326 * S + dy_off)
                sd.rectangle([int(64 * S), sy1, int(960 * S), sy2], fill=(20, 168, 235, 255), outline=(15, 20, 30, 255), width=3)
                stage = stage_rgba.convert("RGB")

            img.paste(stage, (STAGE_X, STAGE_Y))
            draw.rectangle([STAGE_X - 4, STAGE_Y - 4, STAGE_X + STAGE_SIZE + 4, STAGE_Y + STAGE_SIZE + 4], outline=C_YELLOW, width=4)
            draw_retro_topbar(draw, fonts, t, "PORTAL TRANSITION // FOLDER WORLDS", C_YELLOW)
            draw_kinetic_side_tag(draw, fonts, "LV.03", "表里世界", "穿梭子房间\n修复篡改日志", "OUT / IN PORTALS", C_YELLOW)

        return apply_crt_and_glitch(img, assets.crt_mask, glitch, frame_idx, flash_a, flash_c)

    # --------------------------------------------------------------------------
    # ACT 4 (25.5s - 34.0s): 病毒高压旋转快剪特效 + 终章悬念转场 (隐藏核心战与 Lv.5)
    # --------------------------------------------------------------------------
    if t < 34.0:
        lt = t - 25.5  # 0..8.5s

        if lt < 5.0:
            # 25.5 - 30.5s: 病毒劫持高压快剪 (静态舞台 + 凌厉 90° 旋转卡点 + 巨型 2.5s 红色倒计时 HUD)
            img = assets.shell_bg_red.copy()
            draw = ImageDraw.Draw(img)
            glitch = 0.34 + 0.24 * abs(math.sin(lt * 6.5))

            if lt < 1.65:
                base_st = assets.lv4_c1
                ang = 90.0 * ease_in_out_cubic(clamp((lt - 1.25) / 0.38))
            elif lt < 3.30:
                base_st = assets.lv4_c2
                ang = 90.0 + 90.0 * ease_in_out_cubic(clamp((lt - 2.60) / 0.38))
            else:
                base_st = assets.lv4_c3
                ang = 180.0 + 90.0 * ease_in_out_cubic(clamp((lt - 3.90) / 0.38))

            rot_st = base_st.rotate(-ang, resample=Image.BICUBIC, fillcolor=(22, 8, 12))
            # 暗化一点让前景大字与倒计时视觉更震撼
            rot_st = ImageEnhance.Brightness(rot_st).enhance(0.78)
            img.paste(rot_st, (STAGE_X, STAGE_Y))
            draw.rectangle([STAGE_X - 5, STAGE_Y - 5, STAGE_X + STAGE_SIZE + 5, STAGE_Y + STAGE_SIZE + 5], outline=C_RED, width=6 if int(lt * 12) % 2 == 0 else 3)

            # 居中醒目 2.5s 病毒强制旋转倒计时警示条
            cd = max(0.0, 2.5 - ((lt * 1.45) % 2.5))
            draw.rectangle([STAGE_X + 110, STAGE_Y + 380, STAGE_X + STAGE_SIZE - 110, STAGE_Y + 510], fill=(24, 6, 12), outline=C_RED, width=4)
            draw_centered_text(draw, STAGE_Y + 398, f"[!] 病毒强制旋转: {cd:.1f}s [!]", fonts.get("cn_b", 36), C_RED, cx=W // 2)
            draw_centered_text(draw, STAGE_Y + 454, "抢夺空间控制权  //  VIRUS-FORCED ROTATION", fonts.get("cn_b", 22), C_WHITE, cx=W // 2)

            draw_retro_topbar(draw, fonts, t, "CRITICAL // VIRUS HIJACKED", C_RED)
            draw_kinetic_side_tag(draw, fonts, "2.5s", "病毒劫持", "强制旋转降临\n抢夺空间节奏", "SYSTEM HIJACK", C_RED)
        else:
            # 30.5 - 34.0s: 3.5 秒终端代码流 + 终章悬念定格 (完全不剧透核心战与 Lv.5!)
            st = lt - 5.0  # 0..3.5s
            img = Image.new("RGB", (W, H), (6, 9, 16))
            draw = ImageDraw.Draw(img)
            glitch = 0.45 if st < 0.45 else 0.12
            if st < 0.25:
                flash_a, flash_c = (1.0 - st / 0.25) * 0.85, C_RED

            # 背景滚动终端故障代码流特效
            code_lines = [
                "0x00F4A1  SYSTEM_LOG::CORRUPTED  [CHECKSUM FAIL]",
                "0x00F4B8  ROTATION_FIELD::OVERLOAD  >>  WARNING",
                "0x00F4C2  FIREWALL::CONTAINMENT_BREACH_DETECTED",
                "0x00F4D9  ENCRYPTED_SECTOR::LV_05  [ACCESS DENIED]",
                "0x00F4E0  UNKNOWN_PROTOCOL::STANDBY...",
            ]
            scroll = int(st * 180)
            for i in range(18):
                y_pos = ((i * 64 - scroll) % (H + 64)) - 32
                draw.text((80, y_pos), code_lines[i % len(code_lines)], font=fonts.get("mono", 20), fill=(26, 48, 66))

            draw_centered_text(draw, 330, "[!]  VIRUS CORE DETECTED  //  ROTATION FIELD UNSTABLE  [!]", fonts.get("mono_b", 28), C_RED)
            line_w = int(460 * ease_out_cubic(clamp(st / 0.6)))
            draw.line([(W // 2 - line_w, 398), (W // 2 + line_w, 398)], fill=C_CYAN, width=3)
            draw_centered_text(draw, 440, "深入系统禁区，揭开逆转协议的终极真相", fonts.get("cn_b", 58), C_WHITE)
            draw_centered_text(draw, 540, "FINAL PROTOCOL: [ CLASSIFIED // 等待玩家亲自解锁 ]", fonts.get("cn_b", 28), C_CYAN)
            if st > 3.15:
                flash_a, flash_c = clamp((st - 3.15) / 0.35) * 0.85, C_WHITE

        return apply_crt_and_glitch(img, assets.crt_mask, glitch, frame_idx, flash_a, flash_c)

    # --------------------------------------------------------------------------
    # ACT 5 (34.0s - 40.0s): 片尾定版 (6秒复古 Win98 弹窗定版页)
    # --------------------------------------------------------------------------
    lt = t - 34.0
    img = assets.menu_dim.copy()
    draw = ImageDraw.Draw(img)
    if lt < 0.35:
        flash_a, flash_c = (1.0 - lt / 0.35) * 0.75, C_WHITE

    draw_retro_topbar(draw, fonts, t, "VERIFICATION READY // v1.6.1", C_CYAN)
    pop_p = ease_out_back(min(1.0, lt / 0.65))
    cw, ch = int(1260 * (0.88 + 0.12 * pop_p)), int(700 * (0.88 + 0.12 * pop_p))
    cx0, cy0 = (W - cw) // 2, (H - ch) // 2 + 12
    cx1, cy1 = cx0 + cw, cy0 + ch

    draw.rectangle([cx0 + 14, cy0 + 14, cx1 + 14, cy1 + 14], fill=(4, 8, 16))
    draw_win98_panel(draw, (cx0, cy0, cx1, cy1), "SETUP.EXE  —  熊猫卫士：逆转协议  (v1.6.1)", fonts, title_color=C_TITLE_BLUE, body_color=(14, 20, 34), border_accent=C_CYAN)

    mini_pop = assets.main_popup.resize((380, 263), Image.LANCZOS)
    img.paste(mini_pop, (cx0 + 48, cy0 + 86), mini_pop)
    sp = assets.get_player(t, "idle" if lt < 1.2 else "walk", 118)
    img.paste(sp, (cx0 + 178, cy0 + 382 - int(abs(math.sin(lt * 4.2)) * 18)), sp)

    rx = cx0 + 478
    draw.text((rx, cy0 + 96), "PANDA GUARD: REVERSAL PROTOCOL", font=fonts.get("mono_b", 26), fill=C_CYAN)
    draw.text((rx, cy0 + 138), "熊猫卫士：逆转协议", font=fonts.get("cn_b", 64), fill=C_WHITE)
    draw.text((rx, cy0 + 224), "Y2K 复古系统风格 · 90° 旋转解谜 2D 平台跳跃", font=fonts.get("cn", 28), fill=(210, 224, 242))
    draw.line([(rx, cy0 + 278), (cx1 - 54, cy0 + 278)], fill=C_CYAN, width=2)

    draw.rectangle([rx, cy0 + 306, cx1 - 54, cy0 + 386], fill=(20, 44, 82), outline=C_GREEN, width=3)
    draw.text((rx + 24, cy0 + 318), "Windows PC 免费游玩  ·  v1.6.1 单文件直开", font=fonts.get("cn_b", 28), fill=C_GREEN)
    draw.text((rx + 24, cy0 + 354), "GitHub Releases: github.com/SilasSu114/pandarun", font=fonts.get("mono_b", 20), fill=C_WHITE)

    draw.text((rx, cy0 + 422), "DEVELOPMENT TEAM  //  制作团队", font=fonts.get("cn_b", 19), fill=C_MUTED)
    draw.text((rx, cy0 + 454), "策划：hao    ·    美术：木桃", font=fonts.get("cn_b", 26), fill=C_WHITE)
    draw.text((rx, cy0 + 494), "主程：Silas Su    ·    副程：祁连", font=fonts.get("cn_b", 26), fill=C_WHITE)

    draw.rectangle([cx0 + 4, cy1 - 54, cx1 - 4, cy1 - 4], fill=(10, 14, 24))
    draw_centered_text(draw, cy1 - 42, "BUILT WITH GODOT 4.7  //  PRESS ANY KEY TO INITIATE VERIFY", fonts.get("mono", 19), C_CYAN)

    if lt > 5.2:
        fade = clamp((lt - 5.2) / 0.8)
        img = Image.fromarray((np.asarray(img, dtype=np.float32) * (1.0 - fade)).astype(np.uint8))

    return apply_crt_and_glitch(img, assets.crt_mask, 0.0, frame_idx, flash_a, flash_c)


# ==============================================================================
# 主渲染管线
# ==============================================================================
def main() -> None:
    t0 = time.time()
    OUTPUT_MP4.parent.mkdir(parents=True, exist_ok=True)
    ffmpeg_exe = imageio_ffmpeg.get_ffmpeg_exe()

    fonts = FontBank()
    print("[Assets] 正在加载 Y2K 宣传片素材...")
    assets = AssetBank()

    with tempfile.TemporaryDirectory() as tmpdir:
        wav_path = Path(tmpdir) / "promo_audio.wav"
        build_audio_track(wav_path)

        cmd = [
            ffmpeg_exe, "-y",
            "-f", "rawvideo", "-vcodec", "rawvideo", "-pix_fmt", "rgb24",
            "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-",
            "-i", str(wav_path),
            "-c:v", "libx264", "-preset", "medium", "-crf", "18", "-pix_fmt", "yuv420p",
            "-c:a", "aac", "-b:a", "192k", "-shortest", "-movflags", "+faststart",
            str(OUTPUT_MP4),
        ]

        print(f"[Video] 开始渲染 {TOTAL_FRAMES} 帧 ({W}x{H} @ {FPS}fps, {DURATION:.1f}s)...")
        proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stderr=subprocess.PIPE)
        assert proc.stdin is not None
        try:
            for f in range(TOTAL_FRAMES):
                proc.stdin.write(render_frame(f, assets, fonts))
                if (f + 1) % 200 == 0 or f == TOTAL_FRAMES - 1:
                    print(f"  进度: {f + 1}/{TOTAL_FRAMES} ({(f + 1) / TOTAL_FRAMES * 100:5.1f}%)  已耗时 {time.time() - t0:.1f}s", flush=True)
            proc.stdin.close()
        except Exception:
            proc.kill()
            raise

        stderr_out = proc.stderr.read().decode("utf-8", errors="ignore") if proc.stderr else ""
        if proc.wait() != 0:
            print(stderr_out, file=sys.stderr)
            raise RuntimeError("ffmpeg 编码失败")

    size_mb = OUTPUT_MP4.stat().st_size / (1024 * 1024)
    print(f"\n[Done] v3 40s Teaser 宣传片生成成功！输出文件: {OUTPUT_MP4} ({size_mb:.2f} MB, 总耗时 {time.time() - t0:.1f}s)")


if __name__ == "__main__":
    main()

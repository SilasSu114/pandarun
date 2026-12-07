#!/usr/bin/env python3
"""
将《熊猫卫士：逆转协议》40s 宣传片打包为剪映专业版 (JianyingPro) 可二次编辑的多轨工程包：
- 6 段按分镜切分的无声 1080p 30fps 视频素材 (方便在剪映里自由替换实机画面/加转场)
- 3 条独立音轨 (开机自定义 BGM / Y2K 电子配乐轨 / 真实游戏 SFX 音效轨) + 原始单条 SFX 素材
- 剪映草稿工程文件 (draft_content.json + draft_meta_info.json，适配剪映专业版 5.x 免加密草稿)
- 完整导入指南 (使用说明.txt，同时覆盖剪映 5.x 直接导入草稿与 6.x+ 一键拖拽多轨导入)
- 最终打包输出: build/PandaGuard_Jianying_Project.zip

用法:
    python tools/export_jianying_project.py
"""

from __future__ import annotations

import json
import shutil
import subprocess
import time
import uuid
import wave
import zipfile
from pathlib import Path
from typing import Dict, List, Tuple

import imageio_ffmpeg
import numpy as np

# 复用主脚本的音频合成函数
import sys
ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import generate_promo_video as gpv  # noqa: E402

ASSETS = ROOT / "assets"
TRAILER_MP4 = ROOT / "build" / "promo_trailer.mp4"
PROJECT_NAME = "熊猫卫士逆转协议_宣传片工程"
OUT_DIR = ROOT / "build" / "jianying_project" / PROJECT_NAME
OUT_ZIP = ROOT / "build" / "PandaGuard_Jianying_Project.zip"

US = 1_000_000  # 剪映时间单位: 微秒

# 6 段分镜切分定义: (文件名, 开始秒, 时长秒, 描述)
CLIPS: List[Tuple[str, float, float, str]] = [
    ("01_act0_boot.mp4", 0.0, 5.5, "Act0 开机动画"),
    ("02_act1_alert_usb.mp4", 5.5, 5.5, "Act1 警报弹窗瀑布流与USB扫描"),
    ("03_act2_rotate_mechanic.mp4", 11.0, 7.5, "Act2 顺时针旋转90度动效与Lv1"),
    ("04_act3_desktop_folder.mp4", 18.5, 7.0, "Act3 扫描红光染色与表里世界"),
    ("05_act4_virus_suspense.mp4", 25.5, 8.5, "Act4 病毒强制旋转快剪与悬念"),
    ("06_act5_endcard.mp4", 34.0, 6.0, "Act5 片尾定版"),
]


def save_wav(path: Path, data: np.ndarray) -> None:
    data = np.tanh(data * 1.12) * 0.92
    pcm = (np.clip(data, -1.0, 1.0) * 32767.0).astype(np.int16)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(gpv.SR)
        wf.writeframes(pcm.tobytes())


def export_audio_stems(audio_dir: Path) -> Dict[str, Path]:
    """导出 3 条相互独立的分轨 WAV 音频，方便在剪映里分别调节音量或替换 BGM。"""
    audio_dir.mkdir(parents=True, exist_ok=True)
    sr = gpv.SR
    dur = gpv.DURATION
    total_n = int(dur * sr)

    # 1. 开机自定义 BGM 轨 (0.15s ~ 5.46s)
    boot_buf = np.zeros((total_n, 2), dtype=np.float32)
    boot_clip = gpv.load_wav_stereo(gpv.BOOT_BGM_WAV)
    gpv.mix_into(boot_buf, boot_clip, 0.15, 0.95)
    p_boot = audio_dir / "01_boot_bgm.wav"
    save_wav(p_boot, boot_buf)

    # 2. Y2K 电子合成 BGM 轨 (8.2s 上扬 + 11.0~30.5s 主段 + 30.5s 重击 + 34.1~40.0s 终章 Pad)
    bgm_buf = np.zeros((total_n, 2), dtype=np.float32)
    kick, snare = gpv.synth_kick(), gpv.synth_snare()
    hh_soft, hh_loud = gpv.synth_hihat(0.045, 0.14), gpv.synth_hihat(0.070, 0.24)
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

    rn = int(2.8 * sr)
    riser = np.sin(2.0 * np.pi * np.cumsum(np.linspace(55.0, 240.0, rn, dtype=np.float32)) / sr) * np.linspace(0.02, 0.28, rn, dtype=np.float32)
    gpv.mix_into(bgm_buf, np.stack([riser, riser], axis=1), 8.2, 0.75)

    t_cur, step = 11.0, 0
    while t_cur < 30.5:
        bar_idx = (step // 16) % 4
        sub_step = step % 16
        in_virus = t_cur >= 25.5
        root_n, arp_notes = (chords_virus if in_virus else chords_main)[bar_idx]
        mel = mel_virus if in_virus else mel_main
        energy = 1.20 if in_virus else 0.95

        if sub_step % 4 == 0:
            gpv.mix_into(bgm_buf, kick, t_cur, 0.60 * min(1.1, energy))
        if sub_step in (4, 12):
            gpv.mix_into(bgm_buf, snare, t_cur, 0.46 * min(1.1, energy))
        if in_virus or sub_step % 2 == 0:
            gpv.mix_into(bgm_buf, hh_loud if sub_step % 4 == 2 else hh_soft, t_cur, 0.56 * energy)
        if sub_step % 2 == 0:
            b_note = root_n if (sub_step % 4 == 0) else root_n + 12
            gpv.mix_into(bgm_buf, gpv.synth_note(gpv.midi_to_hz(b_note), sixteenth * 1.7, "saw" if in_virus else "square", 0.16 * energy), t_cur)
        gpv.mix_into(bgm_buf, gpv.synth_note(gpv.midi_to_hz(arp_notes[sub_step % len(arp_notes)]), sixteenth * 0.9, "pulse25", 0.08 * energy), t_cur)
        if t_cur >= 14.5 and sub_step % 2 == 0:
            m_note = mel[(step // 2) % len(mel)]
            if m_note > 0:
                gpv.mix_into(bgm_buf, gpv.synth_note(gpv.midi_to_hz(m_note), sixteenth * 2.1, "saw" if in_virus else "square", 0.13 * energy, detune=0.005), t_cur)
        t_cur += sixteenth
        step += 1

    bn = int(1.5 * sr)
    tb = np.arange(bn, dtype=np.float32) / sr
    boom = np.sin(2.0 * np.pi * np.cumsum(120.0 * np.exp(-tb * 4.0) + 28.0) / sr) * np.exp(-tb * 2.6) * 0.72
    gpv.mix_into(bgm_buf, np.stack([boom, boom], axis=1), 30.5)
    for note in [48, 55, 60, 64, 67, 71]:
        gpv.mix_into(bgm_buf, gpv.synth_note(gpv.midi_to_hz(note), 5.6, "tri", 0.09, attack=0.35, release=2.2, detune=0.006), 34.1)

    fade_n = int(1.5 * sr)
    bgm_buf[-fade_n:] *= np.linspace(1.0, 0.0, fade_n, dtype=np.float32)[:, None]
    p_bgm = audio_dir / "02_y2k_synth_bgm.wav"
    save_wav(p_bgm, bgm_buf)

    # 3. 真实游戏 SFX 卡点音轨
    sfx_buf = np.zeros((total_n, 2), dtype=np.float32)
    sfx_dir = ASSETS / "audio" / "sfx"
    sfx = {name: gpv.load_wav_stereo(sfx_dir / f"{name}.wav") for name in ["rotate", "jump", "interact", "pickup", "clear", "death", "ui_click"]}
    sfx_events = [
        (5.55, "death", 0.95), (6.20, "ui_click", 0.90), (6.65, "ui_click", 0.90),
        (7.10, "ui_click", 0.90), (7.55, "ui_click", 0.90), (8.25, "interact", 0.85),
        (11.60, "rotate", 1.05), (13.10, "rotate", 1.05), (16.00, "rotate", 1.10),
        (19.50, "clear", 0.95), (22.10, "interact", 0.90), (23.60, "pickup", 0.95),
        (25.55, "death", 0.80), (26.80, "rotate", 1.05), (28.10, "rotate", 1.05),
        (29.40, "rotate", 1.05), (30.55, "death", 0.92), (34.15, "clear", 0.95), (36.80, "ui_click", 0.60),
    ]
    for ts, name, gain in sfx_events:
        gpv.mix_into(sfx_buf, sfx[name], ts, gain)
    p_sfx = audio_dir / "03_game_sfx_stem.wav"
    save_wav(p_sfx, sfx_buf)

    return {"boot": p_boot, "bgm": p_bgm, "sfx": p_sfx}


def slice_video_clips(clips_dir: Path) -> List[Tuple[Path, float, float, str]]:
    """从 40s 成片精确切分 6 段无声 1080p 30fps 分镜视频素材。"""
    clips_dir.mkdir(parents=True, exist_ok=True)
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    results = []
    for fname, start_s, dur_s, label in CLIPS:
        dst = clips_dir / fname
        cmd = [
            ff, "-y",
            "-ss", f"{start_s:.3f}",
            "-t", f"{dur_s:.3f}",
            "-i", str(TRAILER_MP4),
            "-an",
            "-c:v", "libx264", "-preset", "fast", "-crf", "16", "-pix_fmt", "yuv420p",
            "-r", "30",
            str(dst),
        ]
        subprocess.run(cmd, capture_output=True, check=True)
        results.append((dst, start_s, dur_s, label))
    return results


def build_jianying_draft_json(
    draft_dir: Path,
    clips: List[Tuple[Path, float, float, str]],
    audio_stems: Dict[str, Path],
) -> None:
    """生成标准剪映专业版草稿文件 (draft_content.json + draft_meta_info.json)。"""
    draft_id = str(uuid.uuid4()).upper()
    now_us = int(time.time() * 1_000_000)
    total_us = int(gpv.DURATION * US)

    video_materials = []
    video_segments = []
    meta_video_items = []

    for path, start_s, dur_s, label in clips:
        mat_id = str(uuid.uuid4()).upper()
        seg_id = str(uuid.uuid4()).upper()
        dur_us = int(round(dur_s * US))
        start_us = int(round(start_s * US))
        rel_placeholder = f"##_draftpath_placeholder_0E685133-18CE-45ED-8CB8-2904A212EC80_##/Resources/clips/{path.name}"

        video_materials.append({
            "id": mat_id,
            "type": "video",
            "path": rel_placeholder,
            "material_name": path.name,
            "duration": dur_us,
            "width": 1920,
            "height": 1080,
            "has_audio": False,
            "category_name": "local",
            "local_material_id": mat_id,
            "crop": {
                "lower_left_x": 0.0, "lower_left_y": 1.0,
                "lower_right_x": 1.0, "lower_right_y": 1.0,
                "upper_left_x": 0.0, "upper_left_y": 0.0,
                "upper_right_x": 1.0, "upper_right_y": 0.0,
            },
            "crop_ratio": "free",
            "crop_scale": 1.0,
        })
        video_segments.append({
            "id": seg_id,
            "material_id": mat_id,
            "source_timerange": {"start": 0, "duration": dur_us},
            "target_timerange": {"start": start_us, "duration": dur_us},
            "speed": 1.0,
            "volume": 1.0,
            "visible": True,
            "clip": {
                "alpha": 1.0,
                "flip": {"horizontal": False, "vertical": False},
                "rotation": 0.0,
                "scale": {"x": 1.0, "y": 1.0},
                "transform": {"x": 0.0, "y": 0.0},
            },
            "extra_material_refs": [],
            "render_index": 0,
            "track_attribute": 0,
            "track_render_index": 0,
        })
        meta_video_items.append({
            "create_time": int(time.time()),
            "duration": dur_us,
            "extra_info": label,
            "file_Path": str(path),
            "height": 1080,
            "id": mat_id,
            "import_time": int(time.time()),
            "metetype": "video",
            "type": 0,
            "width": 1920,
        })

    audio_materials = []
    audio_tracks = []
    meta_audio_items = []

    for key, label in [("boot", "开机动画BGM"), ("bgm", "Y2K电子配乐"), ("sfx", "游戏真实音效轨")]:
        apath = audio_stems[key]
        mat_id = str(uuid.uuid4()).upper()
        seg_id = str(uuid.uuid4()).upper()
        rel_placeholder = f"##_draftpath_placeholder_0E685133-18CE-45ED-8CB8-2904A212EC80_##/Resources/audio/{apath.name}"

        audio_materials.append({
            "id": mat_id,
            "type": "extract_music",
            "path": rel_placeholder,
            "name": apath.name,
            "duration": total_us,
            "category_name": "local",
            "local_material_id": mat_id,
        })
        audio_tracks.append({
            "attribute": 0,
            "flag": 0,
            "id": str(uuid.uuid4()).upper(),
            "is_default_name": False,
            "name": label,
            "segments": [{
                "id": seg_id,
                "material_id": mat_id,
                "source_timerange": {"start": 0, "duration": total_us},
                "target_timerange": {"start": 0, "duration": total_us},
                "speed": 1.0,
                "volume": 1.0,
                "visible": True,
                "extra_material_refs": [],
                "render_index": 0,
            }],
            "type": "audio",
        })
        meta_audio_items.append({
            "create_time": int(time.time()),
            "duration": total_us,
            "extra_info": label,
            "file_Path": str(apath),
            "height": 0,
            "id": mat_id,
            "import_time": int(time.time()),
            "metetype": "music",
            "type": 0,
            "width": 0,
        })

    draft_content = {
        "canvas_config": {"width": 1920, "height": 1080, "ratio": "16:9"},
        "color_space": 0,
        "config": {
            "adjust_max_index": 1,
            "attachment_info": [],
            "combination_max_index": 1,
            "export_range": None,
            "extract_audio_last_index": 1,
            "lyrics_recognition_id": "",
            "lyrics_sync": True,
            "maintrack_adsorb": True,
            "material_save_mode": 0,
            "original_sound_last_index": 1,
            "record_audio_last_index": 1,
            "sticker_max_index": 1,
            "subtitle_recognition_id": "",
            "subtitle_sync": True,
            "system_font_list": [],
            "video_mute": False,
            "zoom_info_params": None,
        },
        "create_time": now_us,
        "duration": total_us,
        "extra_info": None,
        "fps": 30.0,
        "free_render_index_mode_on": False,
        "id": draft_id,
        "materials": {
            "audios": audio_materials,
            "videos": video_materials,
            "texts": [],
            "stickers": [],
            "effects": [],
            "transitions": [],
            "speeds": [],
            "sound_channel_mappings": [],
            "canvases": [],
            "audio_fades": [],
            "video_effects": [],
        },
        "name": PROJECT_NAME,
        "new_version": "110.0.0",
        "platform": {"app_id": 3704, "app_source": "lv", "app_version": "5.9.0", "os": "windows"},
        "tracks": [
            {
                "attribute": 0,
                "flag": 0,
                "id": str(uuid.uuid4()).upper(),
                "is_default_name": True,
                "name": "主视频轨",
                "segments": video_segments,
                "type": "video",
            },
            *audio_tracks,
        ],
        "update_time": now_us,
        "version": 360000,
    }

    draft_meta_info = {
        "cloud_package_completed_time": "",
        "draft_cloud_capcut_purchase_info": "",
        "draft_cloud_last_action_download": False,
        "draft_cloud_materials": [],
        "draft_cloud_purchase_info": "",
        "draft_cloud_template_id": "",
        "draft_cloud_tutorial_info": "",
        "draft_cloud_videocut_purchase_info": "",
        "draft_cover": "draft_cover.jpg",
        "draft_deeplink_url": "",
        "draft_enterprise_info": {"draft_enterprise_extra": "", "draft_enterprise_id": "", "draft_enterprise_name": ""},
        "draft_fold_path": "",
        "draft_id": draft_id,
        "draft_is_ai_packaging_used": False,
        "draft_is_ai_shorts": False,
        "draft_is_article_video_draft": False,
        "draft_is_from_deeplink": "false",
        "draft_is_invisible": False,
        "draft_materials": [
            {"type": 0, "value": meta_video_items},
            {"type": 1, "value": []},
            {"type": 2, "value": meta_audio_items},
            {"type": 3, "value": []},
            {"type": 6, "value": []},
            {"type": 7, "value": []},
            {"type": 8, "value": []},
        ],
        "draft_materials_copied_info": [],
        "draft_name": PROJECT_NAME,
        "draft_need_rename_folder": False,
        "draft_new_version": "",
        "draft_removable_storage_device": "",
        "draft_root_path": "",
        "draft_segment_extra_info": [],
        "draft_timeline_materials_size_": 0,
        "draft_type": "",
        "tm_draft_cloud_completed": "",
        "tm_draft_cloud_modified": 0,
        "tm_draft_create": now_us,
        "tm_draft_modified": now_us,
        "tm_draft_removed": 0,
        "tm_duration": total_us,
    }

    (draft_dir / "draft_content.json").write_text(json.dumps(draft_content, ensure_ascii=False, indent=2), encoding="utf-8")
    (draft_dir / "draft_meta_info.json").write_text(json.dumps(draft_meta_info, ensure_ascii=False, indent=2), encoding="utf-8")


def build_fcpxml(
    draft_dir: Path,
    clips: List[Tuple[Path, float, float, str]],
    audio_stems: Dict[str, Path],
) -> Path:
    """生成标准 Final Cut Pro XML (FCPXML 1.9)，支持最新版剪映专业版「导入工程」一键直导多轨时间线。"""
    import urllib.parse
    import xml.etree.ElementTree as ET

    def to_file_uri(p: Path) -> str:
        # Windows 标准 file:///E:/... URI（保留斜杠与盘符，对中文和空格做 percent-encode）
        posix = p.resolve().as_posix()
        return "file:///" + urllib.parse.quote(posix, safe="/:")

    def sec_to_fcpx(sec: float) -> str:
        frames = int(round(sec * 30))
        return f"{frames * 100}/3000s"

    total_fcpx = sec_to_fcpx(gpv.DURATION)

    fcpxml = ET.Element("fcpxml", version="1.9")
    resources = ET.SubElement(fcpxml, "resources")
    ET.SubElement(
        resources, "format",
        id="r1",
        name="FFVideoFormat1080p30",
        frameDuration="100/3000s",
        width="1920",
        height="1080",
        colorSpace="1-1-1 (Rec. 709)",
    )

    rid = 2
    clip_assets = []
    for path, start_s, dur_s, label in clips:
        aid = f"r{rid}"
        rid += 1
        asset = ET.SubElement(
            resources, "asset",
            id=aid,
            name=path.stem,
            uid=str(uuid.uuid4()).upper(),
            start="0s",
            duration=sec_to_fcpx(dur_s),
            hasVideo="1",
            format="r1",
        )
        ET.SubElement(asset, "media-rep", kind="original-media", src=to_file_uri(path))
        clip_assets.append((aid, path.stem, start_s, dur_s, label))

    audio_assets = []
    for lane_idx, (key, label) in enumerate([("boot", "01_开机动画BGM"), ("bgm", "02_Y2K电子配乐"), ("sfx", "03_游戏真实音效轨")], start=1):
        apath = audio_stems[key]
        aid = f"r{rid}"
        rid += 1
        asset = ET.SubElement(
            resources, "asset",
            id=aid,
            name=label,
            uid=str(uuid.uuid4()).upper(),
            start="0s",
            duration=total_fcpx,
            hasAudio="1",
            audioSources="1",
            audioChannels="2",
            audioRate="44100",
        )
        ET.SubElement(asset, "media-rep", kind="original-media", src=to_file_uri(apath))
        audio_assets.append((aid, label, -lane_idx))

    library = ET.SubElement(fcpxml, "library")
    event = ET.SubElement(library, "event", name=PROJECT_NAME)
    project = ET.SubElement(event, "project", name=PROJECT_NAME)
    sequence = ET.SubElement(
        project, "sequence",
        format="r1",
        duration=total_fcpx,
        tcStart="0s",
        tcFormat="NDF",
        audioLayout="stereo",
        audioRate="44.1k",
    )
    spine = ET.SubElement(sequence, "spine")

    for idx, (aid, name, start_s, dur_s, _label) in enumerate(clip_assets):
        ac = ET.SubElement(
            spine, "asset-clip",
            name=name,
            ref=aid,
            offset=sec_to_fcpx(start_s),
            duration=sec_to_fcpx(dur_s),
            start="0s",
            tcFormat="NDF",
        )
        # 将 3 条独立音轨挂载在主轨第 1 段的负编号轨道上，从 00:00 同步对齐
        if idx == 0:
            for a_aid, a_label, lane in audio_assets:
                ET.SubElement(
                    ac, "asset-clip",
                    name=a_label,
                    lane=str(lane),
                    ref=a_aid,
                    offset="0s",
                    duration=total_fcpx,
                    start="0s",
                    role="music" if lane != -3 else "effects",
                )

    ET.indent(fcpxml, space="  ")
    out_xml = draft_dir / "PandaGuard_Promo.fcpxml"
    xml_bytes = b'<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE fcpxml>\n' + ET.tostring(fcpxml, encoding="utf-8")
    out_xml.write_bytes(xml_bytes)
    return out_xml


def main() -> None:
    if not TRAILER_MP4.exists():
        raise FileNotFoundError(f"请先运行 generate_promo_video.py 生成 {TRAILER_MP4}")

    if OUT_DIR.exists():
        shutil.rmtree(OUT_DIR)
    res_dir = OUT_DIR / "Resources"
    clips_dir = res_dir / "clips"
    audio_dir = res_dir / "audio"
    raw_sfx_dir = res_dir / "raw_sfx"
    raw_sfx_dir.mkdir(parents=True, exist_ok=True)

    print("[1/5] 正在按 6 段分镜精确切分无声视频素材...")
    clips = slice_video_clips(clips_dir)

    print("[2/5] 正在导出 3 条独立音轨 (开机 BGM / 主段 BGM / 音效轨)...")
    audio_stems = export_audio_stems(audio_dir)

    print("[3/5] 正在复制原始单条游戏 SFX 与封面图...")
    for wav in (ASSETS / "audio" / "sfx").glob("*.wav"):
        shutil.copy2(wav, raw_sfx_dir / wav.name)
    shutil.copy2(gpv.BOOT_BGM_WAV, raw_sfx_dir / "custom_boot_bgm.wav")
    # 提取片尾定版帧作为草稿封面 draft_cover.jpg
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    subprocess.run([ff, "-y", "-ss", "36.5", "-i", str(TRAILER_MP4), "-frames:v", "1", str(OUT_DIR / "draft_cover.jpg")], capture_output=True, check=True)

    print("[4/5] 正在生成最新版剪映可直导的 FCPXML 工程 + 5.x 草稿 JSON 与使用说明...")
    build_jianying_draft_json(OUT_DIR, clips, audio_stems)
    fcpxml_path = build_fcpxml(OUT_DIR, clips, audio_stems)

    readme_txt = f"""《熊猫卫士：逆转协议》剪映专业版多轨工程包使用说明
====================================================

【推荐：剪映专业版最新版（6.0+）一键导入工程】
1. 打开剪映专业版 -> 点击右上角「全局设置」-> 勾选开启「导入工程」开关并保存。
2. 回到剪映首页，点击「导入工程」按钮。
3. 直接选择本文件夹中的：
   {fcpxml_path.name}
4. 导入完成！时间轴会自动生成：
   - 1 条主视频轨（6 段独立分镜视频，可随意替换实机录屏或加剪映转场）
   - 3 条独立音轨（01 开机动画 BGM / 02 Y2K 电子配乐 / 03 游戏真实音效轨）
   * 注：如把本文件夹移动到其他路径或电脑，剪映提示素材丢失时，点击「重新链接」指向 Resources 文件夹即可。

【备选：剪映专业版 5.9 及以下版本（直接放草稿箱）】
- 将整个「{PROJECT_NAME}」文件夹复制到剪映草稿目录（com.lveditor.draft），重启剪映即可打开。

【万能保底：手动 10 秒拖拽】
- 新建 16:9（1080p 30fps）项目，将 Resources/clips/ 下 01~06 依次拖入主轨，
  将 Resources/audio/ 下 01~03 对齐 00:00 拖入音轨即可 100% 还原。
"""
    (OUT_DIR / "使用说明.txt").write_text(readme_txt, encoding="utf-8")

    print(f"[5/5] 正在打包压缩至 {OUT_ZIP} ...")
    if OUT_ZIP.exists():
        OUT_ZIP.unlink()
    with zipfile.ZipFile(OUT_ZIP, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        for file_path in sorted(OUT_DIR.rglob("*")):
            if file_path.is_file():
                arcname = Path(PROJECT_NAME) / file_path.relative_to(OUT_DIR)
                zf.write(file_path, arcname)

    size_mb = OUT_ZIP.stat().st_size / (1024 * 1024)
    print(f"\n[Done] 剪映工程打包完成！输出文件: {OUT_ZIP} ({size_mb:.2f} MB)")


if __name__ == "__main__":
    main()

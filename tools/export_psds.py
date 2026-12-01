"""Batch export PSD assets and animation frames for Panda Guard: Reversal Protocol."""
import json
import os
from pathlib import Path
from PIL import Image
from psd_tools import PSDImage

SRC_DIR = Path(r"d:\飞书文件保存")
OUT_DIR = Path(r"e:\游戏\assets")

ANIM_PSDS = {
    "主角-正面 3.psd": ("player/idle", 256),
    "主角-走路 3.psd": ("player/walk", 256),
    "主角-跳跃 3.psd": ("player/jump", 256),
    "u盘查杀动画.psd": ("cutscenes/usb_scan", 960),
    "开始游戏安装弹窗.psd": ("cutscenes/install_popup", 1280),
}

UI_PSDS = {
    "16比9主菜单 (1).psd": ("ui/menu_16x9.png", 1920),
    "1比1主菜单.psd": ("ui/menu_1x1.png", 1024),
    "1比1主菜单（反色.psd": ("ui/menu_1x1_inverted.png", 1024),
    "1比1主菜单（无软件.psd": ("ui/menu_1x1_clean.png", 1024),
    "主菜单软件素材.psd": ("ui/menu_icons.png", 1024),
    "UI-像素鼠标箭头.psd": ("ui/cursor_pixel.png", 48),
    "UI-剧情对话框 2.psd": ("ui/dialogue_box.png", 1280),
    "UI-系统对话框.psd": ("ui/system_dialog.png", 1280),
    "文件读取中.psd": ("ui/file_reading.png", 1280),
    "确认病毒感染.psd": ("ui/virus_confirmed.png", 1280),
    "背景-蓝色消杀代码.psd": ("ui/blue_code_bg.png", 1024),
}

LEVEL_PSDS = {
    "背景-电路板+障碍物素材 (1).psd": "lv1_circuit",
    "背景-混乱电脑桌面（原色）+障碍物素材 (1).psd": "lv2_desktop_color",
    "背景-混乱电脑桌面（黑白）+障碍物素材 (1).psd": "lv2_desktop_bw",
    "背景-文件内部out+障碍物素材 (1).psd": "lv3_out",
    "背景-文件内部in1+障碍物素材.psd": "lv3_in1",
    "背景-文件内部in2+障碍物素材.psd": "lv3_in2",
    "背景-熊猫窗口c1+障碍物.psd": "lv4_c1",
    "背景-熊猫窗口c2+障碍物.psd": "lv4_c2",
    "背景-熊猫窗口c3+障碍物.psd": "lv4_c3",
    "背景-熊猫窗口c4+障碍物.psd": "lv4_c4",
    "背景-系统隔离区.psd": "lv5_quarantine",
}


def resize_fit(img: Image.Image, max_dim: int) -> Image.Image:
    w, h = img.size
    if max(w, h) <= max_dim:
        return img
    scale = max_dim / float(max(w, h))
    return img.resize((max(1, int(w * scale)), max(1, int(h * scale))), Image.Resampling.LANCZOS)


def export_anim(filename: str, rel_dir: str, max_dim: int) -> None:
    path = SRC_DIR / filename
    if not path.exists():
        print(f"[SKIP] Missing {path}")
        return
    psd = PSDImage.open(path)
    out = OUT_DIR / rel_dir
    out.mkdir(parents=True, exist_ok=True)
    frame_idx = 0
    for layer in psd:
        if layer.name == "背景":
            continue
        img = layer.composite()
        if img is None or img.getbbox() is None:
            continue
        # Place layer on full canvas so frame alignment is preserved
        canvas = Image.new("RGBA", (psd.width, psd.height), (0, 0, 0, 0))
        canvas.paste(img, (layer.left, layer.top), img)
        if rel_dir.startswith("player/"):
            # Keep consistent square framing for player sprites
            canvas = resize_fit(canvas, max_dim)
        else:
            canvas = resize_fit(canvas, max_dim)
        canvas.save(out / f"frame_{frame_idx:02d}.png")
        frame_idx += 1
    print(f"[ANIM] {filename} -> {rel_dir} ({frame_idx} frames)")


def export_ui(filename: str, rel_path: str, max_dim: int) -> None:
    path = SRC_DIR / filename
    if not path.exists():
        print(f"[SKIP] Missing {path}")
        return
    psd = PSDImage.open(path)
    img = psd.composite()
    if filename == "UI-像素鼠标箭头.psd":
        bbox = img.getbbox()
        if bbox:
            img = img.crop(bbox)
    img = resize_fit(img, max_dim)
    out_file = OUT_DIR / rel_path
    out_file.parent.mkdir(parents=True, exist_ok=True)
    img.save(out_file)
    print(f"[UI]   {filename} -> {rel_path} ({img.size[0]}x{img.size[1]})")


def export_level(filename: str, level_key: str) -> None:
    path = SRC_DIR / filename
    if not path.exists():
        print(f"[SKIP] Missing {path}")
        return
    psd = PSDImage.open(path)
    out = OUT_DIR / "levels" / level_key
    out.mkdir(parents=True, exist_ok=True)

    # Full composite reference (1024x1024)
    comp = resize_fit(psd.composite(), 1024)
    comp.save(out / "composite.png")

    # Export individual layers + normalized bounding boxes
    manifest = {
        "source": filename,
        "canvas_size": [psd.width, psd.height],
        "layers": [],
    }
    for idx, layer in enumerate(psd):
        if not layer.visible:
            continue
        img = layer.composite()
        if img is None or img.getbbox() is None:
            continue
        bbox = layer.bbox  # (left, top, right, bottom)
        lw = max(1, bbox[2] - bbox[0])
        lh = max(1, bbox[3] - bbox[1])
        scale = 1024.0 / float(max(psd.width, psd.height))
        scaled_w = max(1, int(round(lw * scale)))
        scaled_h = max(1, int(round(lh * scale)))
        resized = img.resize((scaled_w, scaled_h), Image.Resampling.LANCZOS)
        layer_file = f"layer_{idx:02d}.png"
        resized.save(out / layer_file)
        manifest["layers"].append({
            "index": idx,
            "name": layer.name,
            "file": layer_file,
            "norm_rect": [
                round(bbox[0] / psd.width, 4),
                round(bbox[1] / psd.height, 4),
                round(lw / psd.width, 4),
                round(lh / psd.height, 4),
            ],
        })

    (out / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    print(f"[LVL]  {filename} -> levels/{level_key} ({len(manifest['layers'])} layers)")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for fn, (rel_dir, max_dim) in ANIM_PSDS.items():
        export_anim(fn, rel_dir, max_dim)
    for fn, (rel_path, max_dim) in UI_PSDS.items():
        export_ui(fn, rel_path, max_dim)
    for fn, key in LEVEL_PSDS.items():
        export_level(fn, key)
    print("Done exporting all PSD assets!")


if __name__ == "__main__":
    main()

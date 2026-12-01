"""Inspect Level 3 (OUT, IN1, IN2) layers, print tight bboxes, and export clean backgrounds + movable sprites."""
import json
from pathlib import Path
from PIL import Image
from psd_tools import PSDImage

ASSETS = Path(r"e:\游戏\assets")
SRC = Path(r"d:\飞书文件保存")

for key in ["lv3_out", "lv3_in1", "lv3_in2"]:
    d = ASSETS / "levels" / key
    manifest = json.loads((d / "manifest.json").read_text(encoding="utf-8"))
    print(f"=== {key} ===")
    for l in manifest["layers"]:
        im = Image.open(d / l["file"]).convert("RGBA")
        bbox = im.split()[-1].point(lambda a: 255 if a > 20 else 0).getbbox()
        print(f"  [{l['index']:02d}] {l['file']} ({l['name']}) -> {bbox}")

# Export clean bg_only.png for OUT (layer_00 + layer_07 foreground border?), IN1 (layer_00), IN2 (layer_00)
for key, bg_files in [
    ("lv3_out", ["layer_00.png", "layer_07.png"]),
    ("lv3_in1", ["layer_00.png"]),
    ("lv3_in2", ["layer_00.png"]),
]:
    d = ASSETS / "levels" / key
    base = Image.open(d / bg_files[0]).convert("RGBA")
    for fn in bg_files[1:]:
        p = d / fn
        if p.exists():
            base = Image.alpha_composite(base, Image.open(p).convert("RGBA"))
    base.save(d / "bg_only.png")
    print(f"[BG] {key}/bg_only.png saved")

# Tightly crop file_reading.png and virus_confirmed.png without background layer
for psd_name, out_rel in [
    ("文件读取中.psd", "ui/file_reading.png"),
    ("确认病毒感染.psd", "ui/virus_confirmed.png"),
]:
    psd = PSDImage.open(SRC / psd_name)
    canvas = Image.new("RGBA", (psd.width, psd.height), (0, 0, 0, 0))
    for l in psd:
        if l.name == "背景" or not l.visible:
            continue
        im = l.composite()
        if im:
            canvas.alpha_composite(im.convert("RGBA"), (l.left, l.top))
    bbox = canvas.split()[-1].point(lambda a: 255 if a > 20 else 0).getbbox()
    if bbox:
        canvas = canvas.crop(bbox)
    w, h = canvas.size
    if max(w, h) > 960:
        s = 960.0 / max(w, h)
        canvas = canvas.resize((int(w * s), int(h * s)), Image.Resampling.LANCZOS)
    canvas.save(ASSETS / out_rel)
    print(f"[UI] {out_rel} -> {canvas.size}")

"""Inspect Level 4 (C1-C4) PSD layers, print tight bboxes, and export clean backgrounds."""
import json
from pathlib import Path
from PIL import Image

ASSETS = Path(r"e:\游戏\assets\levels")

for key in ["lv4_c1", "lv4_c2", "lv4_c3", "lv4_c4"]:
    d = ASSETS / key
    manifest = json.loads((d / "manifest.json").read_text(encoding="utf-8"))
    print(f"=== {key} ===")
    for l in manifest["layers"]:
        im = Image.open(d / l["file"]).convert("RGBA")
        bbox = im.split()[-1].point(lambda a: 255 if a > 20 else 0).getbbox()
        print(f"  [{l['index']:02d}] {l['file']} ({l['name']}) -> {bbox}")

    # Compose clean background from layers 0, 1, 2 (bg + window + panda blur)
    base = Image.open(d / "layer_00.png").convert("RGBA")
    for idx in [1, 2]:
        p = d / f"layer_{idx:02d}.png"
        if p.exists():
            base = Image.alpha_composite(base, Image.open(p).convert("RGBA"))
    base.save(d / "bg_only.png")
    print(f"  [BG] {key}/bg_only.png saved")

"""Generate crisp 9-Slice Windows 98 pixel-bevel UI textures (zero blurry shadows)."""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(r"e:\游戏\assets\ui\win98")
OUT.mkdir(parents=True, exist_ok=True)

WHITE = (255, 255, 255, 255)
LIGHT = (223, 223, 223, 255)
GRAY = (192, 192, 192, 255)
GRAY_HOVER = (206, 206, 206, 255)
GRAY_PRESS = (182, 182, 182, 255)
DARK = (128, 128, 128, 255)
BLACK = (0, 0, 0, 255)


def draw_bevel(d: ImageDraw.ImageDraw, s: int, tl_out, tl_in, br_out, br_in, fill) -> None:
    d.rectangle([0, 0, s - 1, s - 1], fill=fill)
    # Outer 2px border
    d.rectangle([0, 0, s - 1, 1], fill=tl_out)
    d.rectangle([0, 0, 1, s - 1], fill=tl_out)
    d.rectangle([0, s - 2, s - 1, s - 1], fill=br_out)
    d.rectangle([s - 2, 0, s - 1, s - 1], fill=br_out)
    # Inner 2px bevel
    d.rectangle([2, 2, s - 3, 3], fill=tl_in)
    d.rectangle([2, 2, 3, s - 3], fill=tl_in)
    d.rectangle([2, s - 4, s - 3, s - 3], fill=br_in)
    d.rectangle([s - 4, 2, s - 3, s - 3], fill=br_in)


def make_all() -> None:
    s = 32

    # 1. Classic Win98 raised button (Normal)
    im = Image.new("RGBA", (s, s))
    draw_bevel(ImageDraw.Draw(im), s, WHITE, LIGHT, BLACK, DARK, GRAY)
    im.save(OUT / "btn_normal.png")

    # 2. Classic Win98 Hover/Focus button (stays classic silver + crisp 1px black dotted inner focus rect!)
    im = Image.new("RGBA", (s, s))
    d = ImageDraw.Draw(im)
    draw_bevel(d, s, WHITE, LIGHT, BLACK, DARK, GRAY_HOVER)
    # Dotted black focus box at inset 6px
    for i in range(6, s - 6, 2):
        d.point((i, 6), fill=BLACK)
        d.point((i, s - 7), fill=BLACK)
        d.point((6, i), fill=BLACK)
        d.point((s - 7, i), fill=BLACK)
    im.save(OUT / "btn_hover.png")

    # 3. Classic Win98 Pressed button (inverted sunken bevel!)
    im = Image.new("RGBA", (s, s))
    draw_bevel(ImageDraw.Draw(im), s, BLACK, DARK, WHITE, LIGHT, GRAY_PRESS)
    im.save(OUT / "btn_pressed.png")

    # 4. Classic Win98 Window Frame
    im = Image.new("RGBA", (s, s))
    draw_bevel(ImageDraw.Draw(im), s, LIGHT, WHITE, BLACK, DARK, GRAY)
    im.save(OUT / "win_frame.png")

    print(f"[WIN98] Generated 4 crisp 9-Slice textures in {OUT}")


if __name__ == "__main__":
    make_all()

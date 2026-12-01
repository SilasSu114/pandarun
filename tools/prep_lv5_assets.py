"""Generate crisp Y2K WinXP User Accounts background and pixel-art icons for Level 5."""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(r"e:\游戏\assets\levels\lv5_c2")
OUT.mkdir(parents=True, exist_ok=True)


def make_user_accounts_bg() -> None:
    w, h = 1024, 1024
    im = Image.new("RGBA", (w, h), (236, 233, 216, 255))
    d = ImageDraw.Draw(im)

    # Outer XP metallic border
    d.rectangle([0, 0, w - 1, h - 1], fill=(0, 62, 168, 255))
    d.rectangle([16, 16, w - 17, h - 17], fill=(240, 244, 252, 255))

    # Top XP royal-blue title bar (gradient)
    for y in range(16, 84):
        t = (y - 16) / 68.0
        r = int(12 + 32 * (1 - abs(t - 0.35)))
        g = int(78 + 75 * (1 - abs(t - 0.35)))
        b = int(205 + 45 * (1 - abs(t - 0.35)))
        d.line([(16, y), (w - 17, y)], fill=(r, g, b, 255))

    # Classic XP close / max / min buttons on top-right
    d.rectangle([w - 68, 28, w - 32, 66], fill=(224, 68, 42, 255), outline=(255, 255, 255, 255), width=2)
    d.rectangle([w - 110, 28, w - 74, 66], fill=(48, 120, 232, 255), outline=(255, 255, 255, 255), width=2)
    d.rectangle([w - 152, 28, w - 116, 66], fill=(48, 120, 232, 255), outline=(255, 255, 255, 255), width=2)

    # Toolbar strip
    d.rectangle([16, 84, w - 17, 134], fill=(236, 233, 216, 255))
    d.line([(16, 134), (w - 17, 134)], fill=(172, 168, 153, 255), width=2)

    # Left XP blue sidebar ("Learn About User Accounts")
    for y in range(136, h - 56):
        t = (y - 136) / float(h - 192)
        r = int(112 - 28 * t)
        g = int(148 - 32 * t)
        b = int(224 - 24 * t)
        d.line([(16, y), (268, y)], fill=(r, g, b, 255))

    # Left sidebar info card
    d.rounded_rectangle([34, 168, 250, 390], radius=8, fill=(214, 223, 247, 255), outline=(255, 255, 255, 255), width=2)
    d.rectangle([34, 168, 250, 206], fill=(33, 87, 214, 255))

    # Right white main panel ("Pick a task / Accounts on this computer")
    d.rectangle([268, 136, w - 17, h - 56], fill=(250, 252, 255, 255))
    # Subtle XP divider lines
    d.line([(310, 260), (w - 60, 260)], fill=(180, 204, 238, 255), width=3)
    d.line([(310, 560), (w - 60, 560)], fill=(180, 204, 238, 255), width=3)

    # Bottom XP taskbar strip
    for y in range(h - 56, h - 16):
        d.line([(16, y), (w - 17, y)], fill=(36, 94, 218, 255))
    # Green Start button on bottom-left
    d.rounded_rectangle([16, h - 56, 150, h - 16], radius=6, fill=(56, 168, 62, 255), outline=(255, 255, 255, 220), width=2)

    im.save(OUT / "user_accounts_bg.png")
    print("[LV5] Saved user_accounts_bg.png")


def make_icons() -> None:
    # 1. Red Virus FILE icon (72x84)
    im = Image.new("RGBA", (72, 84), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.polygon([(8, 6), (48, 6), (64, 22), (64, 78), (8, 78)], fill=(250, 248, 250, 255), outline=(225, 36, 48, 255), width=4)
    d.polygon([(48, 6), (48, 22), (64, 22)], fill=(235, 190, 195, 255), outline=(225, 36, 48, 255), width=3)
    d.rectangle([16, 42, 56, 64], fill=(225, 36, 48, 255))
    d.line([(20, 26), (42, 26)], fill=(225, 36, 48, 255), width=4)
    im.save(OUT / "virus_file.png")

    # 2. Golden Admin Key (76x44)
    im = Image.new("RGBA", (76, 44), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse([4, 6, 36, 38], fill=(255, 214, 48, 255), outline=(110, 68, 8, 255), width=4)
    d.ellipse([14, 16, 26, 28], fill=(0, 0, 0, 0), outline=(110, 68, 8, 255), width=3)
    d.rectangle([34, 17, 72, 27], fill=(255, 214, 48, 255), outline=(110, 68, 8, 255), width=3)
    d.rectangle([54, 26, 62, 37], fill=(255, 214, 48, 255), outline=(110, 68, 8, 255), width=2)
    d.rectangle([64, 26, 72, 35], fill=(255, 214, 48, 255), outline=(110, 68, 8, 255), width=2)
    im.save(OUT / "key_gold.png")

    # 3. User Locked & Unlocked icons (76x76)
    for locked, fname in [(True, "user_locked.png"), (False, "user_unlocked.png")]:
        im = Image.new("RGBA", (76, 76), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        col = (130, 145, 170, 255) if locked else (48, 198, 92, 255)
        border = (210, 42, 52, 255) if locked else (18, 118, 48, 255)
        d.rounded_rectangle([4, 4, 72, 72], radius=10, fill=(235, 240, 250, 255), outline=border, width=4)
        # Head + shoulders silhouette
        d.ellipse([24, 14, 52, 42], fill=col, outline=(30, 35, 50, 255), width=3)
        d.pieslice([14, 40, 62, 76], 180, 360, fill=col, outline=(30, 35, 50, 255), width=3)
        if locked:
            # Red padlock badge bottom-right
            d.rectangle([46, 48, 70, 70], fill=(220, 38, 48, 255), outline=(255, 255, 255, 255), width=2)
        else:
            # Green checkmark badge bottom-right
            d.ellipse([46, 46, 70, 70], fill=(32, 200, 88, 255), outline=(255, 255, 255, 255), width=2)
        im.save(OUT / fname)
    print("[LV5] Saved virus_file.png, key_gold.png, user_locked.png, user_unlocked.png")


if __name__ == "__main__":
    make_user_accounts_bg()
    make_icons()

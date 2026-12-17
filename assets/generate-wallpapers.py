#!/usr/bin/env python3
"""Generate calm, soft layered-gradient default wallpapers for GFOS (1920x1080)."""

from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter


def make_wallpaper(size: tuple[int, int], base: tuple[int, int, int], blobs: list[tuple], out_path: Path) -> None:
    # Render at half resolution for ultra-smooth Gaussian blending, then upscale cleanly.
    w, h = size
    sw, sh = w // 2, h // 2
    img = Image.new("RGBA", (sw, sh), base + (255,))
    draw = ImageDraw.Draw(img, "RGBA")

    # Subtle vertical ambient gradient
    top, bot = blobs[0], blobs[1]
    for y in range(sh):
        t = y / max(sh - 1, 1)
        r = int(top[0] + (bot[0] - top[0]) * t)
        g = int(top[1] + (bot[1] - top[1]) * t)
        b = int(top[2] + (bot[2] - top[2]) * t)
        draw.line([(0, y), (sw, y)], fill=(r, g, b, 255))

    # Soft translucent bloom ellipses (blur alpha mask only to avoid dark RGB fringe)
    for cx, cy, rx, ry, color in blobs[2:]:
        mask = Image.new("L", (sw, sh), 0)
        md = ImageDraw.Draw(mask)
        md.ellipse(
            [
                int((cx - rx) * sw),
                int((cy - ry) * sh),
                int((cx + rx) * sw),
                int((cy + ry) * sh),
            ],
            fill=color[3],
        )
        mask = mask.filter(ImageFilter.GaussianBlur(radius=sw * 0.14))
        solid = Image.new("RGBA", (sw, sh), color[:3] + (255,))
        solid.putalpha(mask)
        img = Image.alpha_composite(img, solid)

    out = img.convert("RGB").resize((w, h), Image.Resampling.BICUBIC)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out.save(out_path, format="PNG", optimize=True)


def main() -> None:
    out_dir = Path(__file__).resolve().parent / "wallpapers"

    # Light ("Cloud") — airy pastel periwinkle, blush mist, and warm ivory
    make_wallpaper(
        (1920, 1080),
        (236, 240, 250),
        [
            (238, 242, 252),  # top
            (226, 229, 245),  # bottom
            (0.28, 0.35, 0.38, 0.44, (162, 182, 255, 165)),
            (0.72, 0.32, 0.36, 0.42, (246, 198, 224, 155)),
            (0.54, 0.68, 0.42, 0.44, (176, 194, 252, 150)),
            (0.48, 0.46, 0.24, 0.28, (255, 250, 248, 175)),
            (0.84, 0.78, 0.30, 0.34, (206, 214, 255, 145)),
        ],
        out_dir / "gfos-light.png",
    )

    # Dark ("Twilight") — deep warm slate with soft indigo & muted rose glow
    make_wallpaper(
        (1920, 1080),
        (20, 23, 34),
        [
            (21, 25, 38),  # top
            (15, 17, 26),  # bottom
            (0.32, 0.42, 0.36, 0.44, (86, 104, 214, 155)),
            (0.68, 0.36, 0.34, 0.40, (168, 102, 164, 115)),
            (0.54, 0.72, 0.40, 0.42, (62, 86, 178, 130)),
            (0.50, 0.48, 0.20, 0.24, (138, 154, 255, 85)),
        ],
        out_dir / "gfos-dark.png",
    )
    print(f"Generated wallpapers in {out_dir}")


if __name__ == "__main__":
    main()

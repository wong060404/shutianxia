#!/usr/bin/env python3
"""Generates cohesive iOS & Android brand artwork for ShuTianXia (書天下).

Aesthetic: Contemporary Eastern Literary Studio (宣紙墨韻 · 現代東方書房)
- Warm Xuan rice paper backdrop (#F6F2EA) / Pine Ink dark mode (#141311)
- Circular Chinese moon-window medallion framing layered misty ink-wash mountains
- Symmetrical curved open hardcover book with bronze binding & vermilion ribbon
- Signature carved vermilion seal accent (#A63D2F / #D46F5E)

Outputs:
- All 15 iOS AppIcon.appiconset opaque RGB PNGs (App Store Connect compliant)
- All 5 Android mipmap ic_launcher.png icons
- Adaptive Light & Dark iOS LaunchImage.imageset emblems (@1x/@2x/@3x)
- Adaptive Light & Dark iOS LaunchBackground.colorset (#F6F2EA / #141311)
"""

from __future__ import annotations

import json
import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
IOS_ASSETS_DIR = ROOT / "ios/Runner/Assets.xcassets"
IOS_ICON_DIR = IOS_ASSETS_DIR / "AppIcon.appiconset"
IOS_LAUNCH_IMG_DIR = IOS_ASSETS_DIR / "LaunchImage.imageset"
IOS_LAUNCH_COLOR_DIR = IOS_ASSETS_DIR / "LaunchBackground.colorset"
ANDROID_RES_DIR = ROOT / "android/app/src/main/res"


def _cubic_bezier(p0, p1, p2, p3, steps: int = 80):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1.0 - t
        x = (
            mt**3 * p0[0]
            + 3 * mt**2 * t * p1[0]
            + 3 * mt * t**2 * p2[0]
            + t**3 * p3[0]
        )
        y = (
            mt**3 * p0[1]
            + 3 * mt**2 * t * p1[1]
            + 3 * mt * t**2 * p2[1]
            + t**3 * p3[1]
        )
        pts.append((x, y))
    return pts


def _render_emblem_overlay(size: int, *, dark: bool = False) -> Image.Image:
    """Renders the shared circular medallion + open book + vermilion seal on RGBA."""
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))

    med_sky = (35, 32, 28, 255) if dark else (241, 233, 218, 255)
    far_mtn_col = (124, 168, 156, 110) if dark else (74, 107, 98, 130)
    near_mtn_col = (62, 58, 52, 220) if dark else (36, 33, 30, 215)
    mist_col = (20, 19, 17, 100) if dark else (246, 242, 234, 95)
    bronze = (196, 160, 118, 255) if dark else (140, 107, 72, 255)
    bronze_ring = (196, 160, 118, 135) if dark else (140, 107, 72, 120)
    vermilion = (212, 111, 94, 255) if dark else (166, 61, 47, 255)
    board_col = (67, 61, 54, 255) if dark else (29, 27, 24, 255)
    left_page_col = (231, 224, 211, 255) if dark else (253, 252, 248, 255)
    right_page_col = (217, 208, 192, 255) if dark else (245, 239, 228, 255)
    stroke_col = (43, 39, 35, 255) if dark else (29, 27, 24, 255)
    text_line_col = (158, 150, 138, 255) if dark else (184, 178, 168, 255)
    seal_ivory = (252, 249, 243, 240)
    shadow_col = (0, 0, 0, 95) if dark else (29, 27, 24, 58)

    # 1. Circular Eastern Moon-Window Medallion (cleanly circular-clipped).
    med_cx, med_cy = size * 0.50, size * 0.445
    med_r = size * 0.315

    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).ellipse(
        [med_cx - med_r, med_cy - med_r, med_cx + med_r, med_cy + med_r],
        fill=255,
    )

    med_content = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mc = ImageDraw.Draw(med_content)
    mc.rectangle([0, 0, size, size], fill=med_sky)

    far_mtn = (
        [(size * 0.14, size * 0.80)]
        + _cubic_bezier(
            (size * 0.14, size * 0.52),
            (size * 0.28, size * 0.34),
            (size * 0.41, size * 0.37),
            (size * 0.53, size * 0.48),
        )
        + _cubic_bezier(
            (size * 0.53, size * 0.48),
            (size * 0.64, size * 0.30),
            (size * 0.76, size * 0.31),
            (size * 0.86, size * 0.54),
        )
        + [(size * 0.86, size * 0.80)]
    )
    mc.polygon(far_mtn, fill=far_mtn_col)

    near_mtn = (
        [(size * 0.14, size * 0.80)]
        + _cubic_bezier(
            (size * 0.16, size * 0.60),
            (size * 0.31, size * 0.44),
            (size * 0.42, size * 0.33),
            (size * 0.52, size * 0.48),
        )
        + _cubic_bezier(
            (size * 0.52, size * 0.48),
            (size * 0.61, size * 0.59),
            (size * 0.72, size * 0.43),
            (size * 0.85, size * 0.59),
        )
        + [(size * 0.86, size * 0.80)]
    )
    mc.polygon(near_mtn, fill=near_mtn_col)

    mist = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(mist).ellipse(
        [size * 0.22, size * 0.48, size * 0.78, size * 0.64],
        fill=mist_col,
    )
    mist = mist.filter(ImageFilter.GaussianBlur(radius=size * 0.032))
    med_content = Image.alpha_composite(med_content, mist)

    med_clipped = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    med_clipped.paste(med_content, (0, 0), mask)
    canvas = Image.alpha_composite(canvas, med_clipped)

    ring_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(ring_layer).ellipse(
        [med_cx - med_r, med_cy - med_r, med_cx + med_r, med_cy + med_r],
        outline=bronze_ring,
        width=max(2, int(size * 0.0045)),
    )
    canvas = Image.alpha_composite(canvas, ring_layer)

    # 2. Soft drop shadow under open book
    shadow_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(shadow_layer).ellipse(
        [size * 0.16, size * 0.725, size * 0.84, size * 0.835],
        fill=shadow_col,
    )
    shadow_layer = shadow_layer.filter(ImageFilter.GaussianBlur(radius=size * 0.026))
    canvas = Image.alpha_composite(canvas, shadow_layer)

    # 3. Sculpted Open Classic Book + Vermilion Ribbon + Seal
    book_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    bd = ImageDraw.Draw(book_layer)

    ribbon = [
        (size * 0.478, size * 0.765),
        (size * 0.522, size * 0.765),
        (size * 0.522, size * 0.855),
        (size * 0.500, size * 0.830),
        (size * 0.478, size * 0.855),
    ]
    bd.polygon(ribbon, fill=vermilion)

    board_top_l = _cubic_bezier(
        (size * 0.145, size * 0.730),
        (size * 0.270, size * 0.695),
        (size * 0.405, size * 0.700),
        (size * 0.500, size * 0.752),
    )
    board_top_r = _cubic_bezier(
        (size * 0.500, size * 0.752),
        (size * 0.595, size * 0.700),
        (size * 0.730, size * 0.695),
        (size * 0.855, size * 0.730),
    )
    board_bot_r = _cubic_bezier(
        (size * 0.855, size * 0.768),
        (size * 0.730, size * 0.736),
        (size * 0.595, size * 0.742),
        (size * 0.500, size * 0.790),
    )
    board_bot_l = _cubic_bezier(
        (size * 0.500, size * 0.790),
        (size * 0.405, size * 0.742),
        (size * 0.270, size * 0.736),
        (size * 0.145, size * 0.768),
    )
    bd.polygon(board_top_l + board_top_r + board_bot_r + board_bot_l, fill=board_col)

    gilt_top_l = _cubic_bezier(
        (size * 0.168, size * 0.706),
        (size * 0.285, size * 0.672),
        (size * 0.410, size * 0.676),
        (size * 0.500, size * 0.730),
    )
    gilt_top_r = _cubic_bezier(
        (size * 0.500, size * 0.730),
        (size * 0.590, size * 0.676),
        (size * 0.715, size * 0.672),
        (size * 0.832, size * 0.706),
    )
    gilt_bot_r = _cubic_bezier(
        (size * 0.832, size * 0.734),
        (size * 0.715, size * 0.700),
        (size * 0.590, size * 0.705),
        (size * 0.500, size * 0.758),
    )
    gilt_bot_l = _cubic_bezier(
        (size * 0.500, size * 0.758),
        (size * 0.410, size * 0.705),
        (size * 0.285, size * 0.700),
        (size * 0.168, size * 0.734),
    )
    bd.polygon(gilt_top_l + gilt_top_r + gilt_bot_r + gilt_bot_l, fill=bronze)

    lp_top = _cubic_bezier(
        (size * 0.178, size * 0.542),
        (size * 0.288, size * 0.500),
        (size * 0.412, size * 0.504),
        (size * 0.500, size * 0.562),
    )
    lp_bot = _cubic_bezier(
        (size * 0.500, size * 0.732),
        (size * 0.412, size * 0.678),
        (size * 0.288, size * 0.674),
        (size * 0.178, size * 0.710),
    )
    bd.polygon(lp_top + lp_bot, fill=left_page_col)

    rp_top = _cubic_bezier(
        (size * 0.500, size * 0.562),
        (size * 0.588, size * 0.504),
        (size * 0.712, size * 0.500),
        (size * 0.822, size * 0.542),
    )
    rp_bot = _cubic_bezier(
        (size * 0.822, size * 0.710),
        (size * 0.712, size * 0.674),
        (size * 0.588, size * 0.678),
        (size * 0.500, size * 0.732),
    )
    bd.polygon(rp_top + rp_bot, fill=right_page_col)

    stroke_w = max(4, int(size * 0.0085))
    bd.line(lp_top, fill=stroke_col, width=stroke_w, joint="curve")
    bd.line(rp_top, fill=stroke_col, width=stroke_w, joint="curve")
    bd.line(
        [(size * 0.178, size * 0.540), (size * 0.178, size * 0.712)],
        fill=stroke_col,
        width=stroke_w,
    )
    bd.line(
        [(size * 0.822, size * 0.540), (size * 0.822, size * 0.712)],
        fill=stroke_col,
        width=stroke_w,
    )
    bd.line(
        [(size * 0.500, size * 0.562), (size * 0.500, size * 0.734)],
        fill=bronze,
        width=max(3, int(size * 0.007)),
    )

    line_w = max(2, int(size * 0.0055))
    for i in range(3):
        dy = size * (0.044 + i * 0.041)
        l_curve = _cubic_bezier(
            (size * 0.235, size * 0.535 + dy),
            (size * 0.305, size * 0.514 + dy),
            (size * 0.385, size * 0.518 + dy),
            (size * 0.445, size * 0.548 + dy),
            steps=32,
        )
        r_curve = _cubic_bezier(
            (size * 0.555, size * 0.548 + dy),
            (size * 0.615, size * 0.518 + dy),
            (size * 0.695, size * 0.514 + dy),
            (size * 0.765, size * 0.535 + dy),
            steps=32,
        )
        bd.line(l_curve, fill=text_line_col, width=line_w, joint="curve")
        bd.line(r_curve, fill=text_line_col, width=line_w, joint="curve")

    # Signature Vermilion Seal Stamp (minimalist carved 「書」 abstraction)
    seal_s = size * 0.118
    sx0 = size * 0.715
    sy0 = size * 0.185
    sx1 = sx0 + seal_s
    sy1 = sy0 + seal_s
    bd.rounded_rectangle(
        [sx0, sy0, sx1, sy1],
        radius=size * 0.020,
        fill=vermilion,
    )
    in1 = size * 0.014
    bd.rounded_rectangle(
        [sx0 + in1, sy0 + in1, sx1 - in1, sy1 - in1],
        radius=size * 0.009,
        outline=(252, 249, 243, 235),
        width=max(2, int(size * 0.0055)),
    )
    scx = (sx0 + sx1) * 0.5
    scy = (sy0 + sy1) * 0.5
    sw = max(3, int(size * 0.0065))
    bd.line(
        [(scx, sy0 + seal_s * 0.25), (scx, sy1 - seal_s * 0.25)],
        fill=seal_ivory,
        width=sw,
    )
    bd.line(
        [
            (sx0 + seal_s * 0.30, sy0 + seal_s * 0.36),
            (sx1 - seal_s * 0.30, sy0 + seal_s * 0.36),
        ],
        fill=seal_ivory,
        width=sw,
    )
    bd.line(
        [(sx0 + seal_s * 0.27, scy), (sx1 - seal_s * 0.27, scy)],
        fill=seal_ivory,
        width=sw,
    )
    bd.rounded_rectangle(
        [
            sx0 + seal_s * 0.31,
            sy0 + seal_s * 0.60,
            sx1 - seal_s * 0.31,
            sy1 - seal_s * 0.24,
        ],
        radius=size * 0.004,
        outline=seal_ivory,
        width=sw,
    )

    return Image.alpha_composite(canvas, book_layer)


def _render_master_icon(size: int = 2048) -> Image.Image:
    # Warm Xuan rice paper radial gradient backdrop (#FCF9F3 -> #E9DFCE)
    grad_small = Image.new("RGBA", (256, 256))
    px = grad_small.load()
    for y in range(256):
        for x in range(256):
            dx = (x / 255.0) - 0.5
            dy = (y / 255.0) - 0.42
            dist = min(1.0, math.hypot(dx, dy) / 0.85)
            r = int(252 + (233 - 252) * (dist**1.35))
            g = int(249 + (223 - 249) * (dist**1.35))
            b = int(243 + (206 - 243) * (dist**1.35))
            px[x, y] = (r, g, b, 255)
    bg = grad_small.resize((size, size), Image.Resampling.BICUBIC)
    emblem = _render_emblem_overlay(size, dark=False)
    return Image.alpha_composite(bg, emblem).convert("RGB")


def _generate_ios_launch_assets() -> None:
    light_emblem = _render_emblem_overlay(1024, dark=False)
    dark_emblem = _render_emblem_overlay(1024, dark=True)

    IOS_LAUNCH_IMG_DIR.mkdir(parents=True, exist_ok=True)
    scales = [(1, 140, ""), (2, 280, "@2x"), (3, 420, "@3x")]
    images_meta = []
    for scale, px, suffix in scales:
        light_name = f"LaunchImage{suffix}.png"
        dark_name = f"LaunchImageDark{suffix}.png"
        light_emblem.resize((px, px), Image.Resampling.LANCZOS).save(
            IOS_LAUNCH_IMG_DIR / light_name, format="PNG", optimize=True
        )
        dark_emblem.resize((px, px), Image.Resampling.LANCZOS).save(
            IOS_LAUNCH_IMG_DIR / dark_name, format="PNG", optimize=True
        )
        images_meta.append(
            {"idiom": "universal", "filename": light_name, "scale": f"{scale}x"}
        )
        images_meta.append(
            {
                "appearances": [{"appearance": "luminosity", "value": "dark"}],
                "idiom": "universal",
                "filename": dark_name,
                "scale": f"{scale}x",
            }
        )

    (IOS_LAUNCH_IMG_DIR / "Contents.json").write_text(
        json.dumps(
            {"images": images_meta, "info": {"author": "xcode", "version": 1}},
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )

    # Adaptive LaunchBackground.colorset: Light #F6F2EA / Dark #141311
    IOS_LAUNCH_COLOR_DIR.mkdir(parents=True, exist_ok=True)
    color_contents = {
        "colors": [
            {
                "color": {
                    "color-space": "srgb",
                    "components": {
                        "alpha": "1.000",
                        "blue": "0xEA",
                        "green": "0xF2",
                        "red": "0xF6",
                    },
                },
                "idiom": "universal",
            },
            {
                "appearances": [{"appearance": "luminosity", "value": "dark"}],
                "color": {
                    "color-space": "srgb",
                    "components": {
                        "alpha": "1.000",
                        "blue": "0x11",
                        "green": "0x13",
                        "red": "0x14",
                    },
                },
                "idiom": "universal",
            },
        ],
        "info": {"author": "xcode", "version": 1},
    }
    (IOS_LAUNCH_COLOR_DIR / "Contents.json").write_text(
        json.dumps(color_contents, indent=2) + "\n",
        encoding="utf-8",
    )


def main() -> None:
    master = _render_master_icon(2048)

    contents = json.loads((IOS_ICON_DIR / "Contents.json").read_text(encoding="utf-8"))
    generated_ios: set[str] = set()
    for entry in contents["images"]:
        filename = entry["filename"]
        if filename in generated_ios:
            continue
        base = float(entry["size"].split("x")[0])
        scale = int(entry["scale"].replace("x", ""))
        px = int(round(base * scale))
        master.resize((px, px), Image.Resampling.LANCZOS).save(
            IOS_ICON_DIR / filename, format="PNG", optimize=True
        )
        generated_ios.add(filename)

    android_sizes = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, px in android_sizes.items():
        target = ANDROID_RES_DIR / folder / "ic_launcher.png"
        if target.parent.exists():
            master.resize((px, px), Image.Resampling.LANCZOS).save(
                target, format="PNG", optimize=True
            )

    _generate_ios_launch_assets()

    print(
        f"Generated {len(generated_ios)} iOS icons, {len(android_sizes)} Android icons, "
        "and Light/Dark iOS LaunchScreen assets."
    )


if __name__ == "__main__":
    main()

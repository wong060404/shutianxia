#!/usr/bin/env python3
"""Generates cohesive iOS AppIcon.appiconset and Android mipmap icons for ShuTianXia.

Aesthetic: Contemporary Eastern Literary Studio (宣紙墨韻 · 現代東方書房)
- Warm Xuan rice paper gradient backdrop (#FBF8F1 -> #ECE3D3)
- Circular Chinese medallion window framing layered misty ink-wash mountains
- Clean symmetrical curved open hardcover book with bronze binding & subtle vermilion ribbon
- Signature carved vermilion seal accent (#A63D2F)
- Strictly opaque RGB PNG output for App Store Connect compliance.
"""

from __future__ import annotations

import json
import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
IOS_ICON_DIR = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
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


def _render_master_icon(size: int = 2048) -> Image.Image:
    # 1. Warm Xuan rice paper radial gradient background.
    grad_small = Image.new("RGBA", (256, 256))
    px = grad_small.load()
    for y in range(256):
        for x in range(256):
            dx = (x / 255.0) - 0.5
            dy = (y / 255.0) - 0.42
            dist = min(1.0, math.hypot(dx, dy) / 0.85)
            # Center #FCF9F3 -> Edge #E9DFCE
            r = int(252 + (233 - 252) * (dist**1.35))
            g = int(249 + (223 - 249) * (dist**1.35))
            b = int(243 + (206 - 243) * (dist**1.35))
            px[x, y] = (r, g, b, 255)
    bg = grad_small.resize((size, size), Image.Resampling.BICUBIC)

    # 2. Circular Eastern Moon-Window Medallion (clipped cleanly, zero jagged overflow).
    med_cx, med_cy = size * 0.50, size * 0.445
    med_r = size * 0.315

    mask = Image.new("L", (size, size), 0)
    mask_draw = ImageDraw.Draw(mask)
    mask_draw.ellipse(
        [med_cx - med_r, med_cy - med_r, med_cx + med_r, med_cy + med_r],
        fill=255,
    )

    med_content = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mc = ImageDraw.Draw(med_content)

    # Warm parchment medallion sky fill
    mc.rectangle([0, 0, size, size], fill=(241, 233, 218, 255))

    # Distant soft celadon mountain layer inside medallion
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
    mc.polygon(far_mtn, fill=(74, 107, 98, 130))

    # Closer deep charcoal ink mountain peak inside medallion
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
    mc.polygon(near_mtn, fill=(36, 33, 30, 215))

    # Subtle mist fade near base of mountains
    mist = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mist_draw = ImageDraw.Draw(mist)
    mist_draw.ellipse(
        [size * 0.22, size * 0.48, size * 0.78, size * 0.64],
        fill=(246, 242, 234, 95),
    )
    mist = mist.filter(ImageFilter.GaussianBlur(radius=size * 0.032))
    med_content = Image.alpha_composite(med_content, mist)

    # Composite medallion through clean circular mask
    med_clipped = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    med_clipped.paste(med_content, (0, 0), mask)
    bg = Image.alpha_composite(bg, med_clipped)

    # Delicate antique bronze hairline circle border around medallion
    ring_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    rd = ImageDraw.Draw(ring_layer)
    rd.ellipse(
        [med_cx - med_r, med_cy - med_r, med_cx + med_r, med_cy + med_r],
        outline=(140, 107, 72, 120),
        width=max(2, int(size * 0.0045)),
    )
    bg = Image.alpha_composite(bg, ring_layer)

    # 3. Soft warm drop shadow under open book
    shadow_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow_layer)
    sd.ellipse(
        [size * 0.16, size * 0.725, size * 0.84, size * 0.835],
        fill=(29, 27, 24, 58),
    )
    shadow_layer = shadow_layer.filter(ImageFilter.GaussianBlur(radius=size * 0.026))
    bg = Image.alpha_composite(bg, shadow_layer)

    # 4. Sculpted Open Classic Book (symmetrical, crisp curves, zero corner notches)
    book_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    bd = ImageDraw.Draw(book_layer)

    # Subtle vermilion silk ribbon bookmark peeking below spine
    ribbon = [
        (size * 0.478, size * 0.765),
        (size * 0.522, size * 0.765),
        (size * 0.522, size * 0.855),
        (size * 0.500, size * 0.830),
        (size * 0.478, size * 0.855),
    ]
    bd.polygon(ribbon, fill=(166, 61, 47, 255))

    # Deep ink hardcover board cradling the pages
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
    bd.polygon(
        board_top_l + board_top_r + board_bot_r + board_bot_l,
        fill=(29, 27, 24, 255),
    )

    # Warm antique bronze gilded page edge block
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
    bd.polygon(
        gilt_top_l + gilt_top_r + gilt_bot_r + gilt_bot_l,
        fill=(140, 107, 72, 255),
    )

    # Left open ivory page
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
    bd.polygon(lp_top + lp_bot, fill=(253, 252, 248, 255))

    # Right open ivory page (soft sculptural shade)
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
    bd.polygon(rp_top + rp_bot, fill=(245, 239, 228, 255))

    # Refined hairline strokes framing open book pages
    stroke_w = max(4, int(size * 0.0085))
    bd.line(lp_top, fill=(29, 27, 24, 245), width=stroke_w, joint="curve")
    bd.line(rp_top, fill=(29, 27, 24, 245), width=stroke_w, joint="curve")
    bd.line(
        [(size * 0.178, size * 0.540), (size * 0.178, size * 0.712)],
        fill=(29, 27, 24, 225),
        width=stroke_w,
    )
    bd.line(
        [(size * 0.822, size * 0.540), (size * 0.822, size * 0.712)],
        fill=(29, 27, 24, 225),
        width=stroke_w,
    )
    # Center book crease in warm bronze
    bd.line(
        [(size * 0.500, size * 0.562), (size * 0.500, size * 0.734)],
        fill=(140, 107, 72, 235),
        width=max(3, int(size * 0.007)),
    )

    # Minimalist curved literary line suggestions echoing page curvature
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
        bd.line(l_curve, fill=(106, 98, 88, 110), width=line_w, joint="curve")
        bd.line(r_curve, fill=(106, 98, 88, 110), width=line_w, joint="curve")

    # 5. Signature Vermilion Seal Stamp (minimalist carved red square with subtle inner ring)
    seal_s = size * 0.118
    sx0 = size * 0.715
    sy0 = size * 0.185
    sx1 = sx0 + seal_s
    sy1 = sy0 + seal_s
    bd.rounded_rectangle(
        [sx0, sy0, sx1, sy1],
        radius=size * 0.020,
        fill=(166, 61, 47, 255),
    )
    in1 = size * 0.014
    bd.rounded_rectangle(
        [sx0 + in1, sy0 + in1, sx1 - in1, sy1 - in1],
        radius=size * 0.009,
        outline=(252, 249, 243, 235),
        width=max(2, int(size * 0.0055)),
    )
    # Minimalist carved seal-script emblem (balanced asymmetric literary seal strokes)
    scx = (sx0 + sx1) * 0.5
    scy = (sy0 + sy1) * 0.5
    sw = max(3, int(size * 0.0065))
    ivory = (252, 249, 243, 240)
    # Stylized minimalist 「書」 seal abstraction: clean vertical spine + balanced stepped horizontals
    bd.line(
        [(scx, sy0 + seal_s * 0.25), (scx, sy1 - seal_s * 0.25)],
        fill=ivory,
        width=sw,
    )
    bd.line(
        [(sx0 + seal_s * 0.30, sy0 + seal_s * 0.36), (sx1 - seal_s * 0.30, sy0 + seal_s * 0.36)],
        fill=ivory,
        width=sw,
    )
    bd.line(
        [(sx0 + seal_s * 0.27, scy), (sx1 - seal_s * 0.27, scy)],
        fill=ivory,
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
        outline=ivory,
        width=sw,
    )

    bg = Image.alpha_composite(bg, book_layer)
    return bg.convert("RGB")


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

    print(
        f"Generated {len(generated_ios)} iOS icons + {len(android_sizes)} Android icons."
    )


if __name__ == "__main__":
    main()

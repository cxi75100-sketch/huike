"""Generate the ice-blue glass timetable matrix icons and Android/iOS assets."""

from __future__ import annotations

import json
import math
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "assets/icon"
RES = ROOT / "android/app/src/main/res"
IOS = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"

# Shared 6-tile staggered timetable matrix in normalized [0, 1] x [0, 1] space.
# Matches Dart HuikeBrandMark geometry pixel-for-pixel.
GRID_GAP_X = 0.085
GRID_GAP_Y = 0.085
COL_WIDTH = (1.0 - 2.0 * GRID_GAP_X) / 3.0
TILE_RADIUS = 0.105

# Background adaptive color (also used by pubspec adaptive_icon_background).
ADAPTIVE_BG_HEX = "#C8E3FF"


@dataclass(frozen=True)
class TileSpec:
    x: float
    y: float
    w: float
    h: float
    # Gradient top->bottom (RGBA hex or RGB hex) for adaptive / PNG icon
    icon_top: str
    icon_bottom: str
    icon_stroke: str
    # Light splash (#F5F6F9)
    light_top: str
    light_bottom: str
    light_stroke: str
    # Dark splash (#0B0D12)
    dark_top: str
    dark_bottom: str
    dark_stroke: str
    is_hero: bool = False


TILES: tuple[TileSpec, ...] = (
    # Tile 0: Top-left Today highlight block (vivid iOS blue)
    TileSpec(
        x=0.0,
        y=0.0,
        w=COL_WIDTH,
        h=0.565,
        icon_top="#2596FF",
        icon_bottom="#0066EC",
        icon_stroke="#7AFFFFFF",
        light_top="#2596FF",
        light_bottom="#0066EC",
        light_stroke="#66FFFFFF",
        dark_top="#38A1FF",
        dark_bottom="#0A74F0",
        dark_stroke="#7A9ED3FF",
        is_hero=True,
    ),
    # Tile 1: Bottom-left ice-white frosted glass
    TileSpec(
        x=0.0,
        y=0.650,
        w=COL_WIDTH,
        h=0.350,
        icon_top="#F9FCFF",
        icon_bottom="#E5F1FF",
        icon_stroke="#E6FFFFFF",
        light_top="#D6E9FF",
        light_bottom="#C3DFFF",
        light_stroke="#B3E8F3FF",
        dark_top="#1E3454",
        dark_bottom="#172A45",
        dark_stroke="#595B8ED9",
    ),
    # Tile 2: Top-center ice-white frosted glass
    TileSpec(
        x=COL_WIDTH + GRID_GAP_X,
        y=0.0,
        w=COL_WIDTH,
        h=0.315,
        icon_top="#FAFCFF",
        icon_bottom="#E9F4FF",
        icon_stroke="#EBFFFFFF",
        light_top="#E2F0FF",
        light_bottom="#CEE5FF",
        light_stroke="#B8EDF6FF",
        dark_top="#223A5C",
        dark_bottom="#1A2E4B",
        dark_stroke="#5E6396DE",
    ),
    # Tile 3: Bottom-center clear sky-blue glass
    TileSpec(
        x=COL_WIDTH + GRID_GAP_X,
        y=0.400,
        w=COL_WIDTH,
        h=0.600,
        icon_top="#EFF7FF",
        icon_bottom="#D6EBFF",
        icon_stroke="#D9FFFFFF",
        light_top="#BDDDFF",
        light_bottom="#A1CEFF",
        light_stroke="#99DCEEFF",
        dark_top="#183B61",
        dark_bottom="#122E4D",
        dark_stroke="#664DA2FF",
    ),
    # Tile 4: Top-right soft lavender glass
    TileSpec(
        x=2.0 * (COL_WIDTH + GRID_GAP_X),
        y=0.0,
        w=COL_WIDTH,
        h=0.440,
        icon_top="#F6F4FF",
        icon_bottom="#E5E1FF",
        icon_stroke="#E0FFFFFF",
        light_top="#DFE0FF",
        light_bottom="#CECEFF",
        light_stroke="#A8EBEAFF",
        dark_top="#292652",
        dark_bottom="#1E1C40",
        dark_stroke="#5C7B76D9",
    ),
    # Tile 5: Bottom-right ice-mint glass
    TileSpec(
        x=2.0 * (COL_WIDTH + GRID_GAP_X),
        y=0.525,
        w=COL_WIDTH,
        h=0.475,
        icon_top="#EFFBF9",
        icon_bottom="#D6F3EE",
        icon_stroke="#DEFFFFFF",
        light_top="#CBEFE9",
        light_bottom="#B3E6DE",
        light_stroke="#A8E6FAF7",
        dark_top="#173B40",
        dark_bottom="#112D32",
        dark_stroke="#5950A8A3",
    ),
)


def parse_hex_rgba(value: str) -> tuple[int, int, int, int]:
    """Parse #RRGGBB or #AARRGGBB hex string into (r, g, b, a)."""
    h = value.lstrip("#")
    if len(h) == 6:
        return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255
    if len(h) == 8:
        return (
            int(h[2:4], 16),
            int(h[4:6], 16),
            int(h[6:8], 16),
            int(h[0:2], 16),
        )
    raise ValueError(f"Unsupported color: {value}")


def lerp_rgba(
    c0: tuple[int, int, int, int], c1: tuple[int, int, int, int], t: float
) -> tuple[int, int, int, int]:
    t = max(0.0, min(1.0, t))
    return tuple(round(a + (b - a) * t) for a, b in zip(c0, c1))  # type: ignore[return-value]


def rounded_rect_path_data(
    x: float, y: float, w: float, h: float, r: float
) -> str:
    """Build an Android Vector pathData for a rounded rectangle using L and Q."""
    r = min(r, w / 2.0, h / 2.0)
    x0, y0, x1, y1 = x, y, x + w, y + h

    def f(v: float) -> str:
        return f"{v:.3f}".rstrip("0").rstrip(".")

    return (
        f"M{f(x0 + r)},{f(y0)} "
        f"L{f(x1 - r)},{f(y0)} "
        f"Q{f(x1)},{f(y0)} {f(x1)},{f(y0 + r)} "
        f"L{f(x1)},{f(y1 - r)} "
        f"Q{f(x1)},{f(y1)} {f(x1 - r)},{f(y1)} "
        f"L{f(x0 + r)},{f(y1)} "
        f"Q{f(x0)},{f(y1)} {f(x0)},{f(y1 - r)} "
        f"L{f(x0)},{f(y0 + r)} "
        f"Q{f(x0)},{f(y0)} {f(x0 + r)},{f(y0)} Z"
    )


def build_launcher_bg_xml() -> str:
    return (
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
        '    xmlns:aapt="http://schemas.android.com/aapt"\n'
        '    android:width="108dp"\n'
        '    android:height="108dp"\n'
        '    android:viewportWidth="108"\n'
        '    android:viewportHeight="108">\n'
        '    <path android:pathData="M0,0 L108,0 L108,108 L0,108 Z">\n'
        '        <aapt:attr name="android:fillColor">\n'
        '            <gradient\n'
        '                android:type="linear"\n'
        '                android:startX="0"\n'
        '                android:startY="0"\n'
        '                android:endX="108"\n'
        '                android:endY="108"\n'
        '                android:startColor="#DCEEFF"\n'
        '                android:centerColor="#BBDDFD"\n'
        '                android:endColor="#94C5FF" />\n'
        '        </aapt:attr>\n'
        '    </path>\n'
        '    <path android:pathData="M0,0 L108,0 L108,108 L0,108 Z">\n'
        '        <aapt:attr name="android:fillColor">\n'
        '            <gradient\n'
        '                android:type="radial"\n'
        '                android:centerX="22"\n'
        '                android:centerY="18"\n'
        '                android:gradientRadius="68"\n'
        '                android:startColor="#66FFFFFF"\n'
        '                android:endColor="#00FFFFFF" />\n'
        '        </aapt:attr>\n'
        '    </path>\n'
        '    <path android:pathData="M0,0 L108,0 L108,108 L0,108 Z">\n'
        '        <aapt:attr name="android:fillColor">\n'
        '            <gradient\n'
        '                android:type="radial"\n'
        '                android:centerX="90"\n'
        '                android:centerY="92"\n'
        '                android:gradientRadius="64"\n'
        '                android:startColor="#4DD4CEFF"\n'
        '                android:endColor="#00D4CEFF" />\n'
        '        </aapt:attr>\n'
        '    </path>\n'
        '</vector>\n'
    )


def build_matrix_vector_xml(
    *,
    viewport: int,
    origin: float,
    matrix_size: float,
    mode: str,
) -> str:
    """Build launcher_mark / launcher_mark_mono / splash_mark XMLs."""
    assert mode in ("icon", "mono", "splash_light", "splash_dark")
    lines = [
        '<?xml version="1.0" encoding="utf-8"?>',
        '<vector xmlns:android="http://schemas.android.com/apk/res/android"',
    ]
    if mode != "mono":
        lines.append('    xmlns:aapt="http://schemas.android.com/aapt"')
    lines.extend(
        [
            f'    android:width="{viewport}dp"',
            f'    android:height="{viewport}dp"',
            f'    android:viewportWidth="{viewport}"',
            f'    android:viewportHeight="{viewport}">',
        ]
    )

    radius = TILE_RADIUS * matrix_size
    shadow_dy = matrix_size * 0.015
    shadow_expand = matrix_size * 0.004
    stroke_w = max(0.48, matrix_size * 0.012)

    for tile in TILES:
        tx = origin + tile.x * matrix_size
        ty = origin + tile.y * matrix_size
        tw = tile.w * matrix_size
        th = tile.h * matrix_size
        path_d = rounded_rect_path_data(tx, ty, tw, th, radius)

        if mode == "mono":
            lines.append(
                f'    <path android:fillColor="#000000" android:pathData="{path_d}"/>'
            )
            continue

        # Soft ambient drop shadow (vertices strictly remain inside safe circle).
        shadow_d = rounded_rect_path_data(
            tx - shadow_expand,
            ty + shadow_dy - shadow_expand,
            tw + shadow_expand * 2.0,
            th + shadow_expand * 2.0,
            radius + shadow_expand,
        )
        if mode == "icon":
            shadow_color = "#2C003E99" if tile.is_hero else "#1E0F3A70"
            top_c, bot_c, stroke_c = tile.icon_top, tile.icon_bottom, tile.icon_stroke
        elif mode == "splash_light":
            shadow_color = "#24004CA8" if tile.is_hero else "#12103568"
            top_c, bot_c, stroke_c = tile.light_top, tile.light_bottom, tile.light_stroke
        else:
            shadow_color = "#380054C8" if tile.is_hero else "#2E000000"
            top_c, bot_c, stroke_c = tile.dark_top, tile.dark_bottom, tile.dark_stroke

        lines.append(
            f'    <path android:fillColor="{shadow_color}" android:pathData="{shadow_d}"/>'
        )
        lines.extend(
            [
                f'    <path android:pathData="{path_d}" '
                f'android:strokeWidth="{stroke_w:.2f}" '
                f'android:strokeColor="{stroke_c}">',
                '        <aapt:attr name="android:fillColor">',
                "            <gradient",
                '                android:type="linear"',
                f'                android:startX="{tx:.3f}"',
                f'                android:startY="{ty:.3f}"',
                f'                android:endX="{tx + tw * 0.45:.3f}"',
                f'                android:endY="{ty + th:.3f}"',
                f'                android:startColor="{top_c}"',
                f'                android:endColor="{bot_c}" />',
                "        </aapt:attr>",
                "    </path>",
            ]
        )

    lines.append("</vector>")
    return "\n".join(lines) + "\n"


def _make_diagonal_ice_bg(size: int) -> Image.Image:
    """Create the 4x supersampled ice-blue mesh backdrop at `size x size`."""
    small = 256
    base = Image.new("RGBA", (small, small))
    px = base.load()
    c_start = parse_hex_rgba("#DCEEFF")
    c_mid = parse_hex_rgba("#BBDDFD")
    c_end = parse_hex_rgba("#94C5FF")
    for py in range(small):
        for px_i in range(small):
            t = (px_i + py) / (2.0 * (small - 1))
            if t < 0.5:
                c = lerp_rgba(c_start, c_mid, t * 2.0)
            else:
                c = lerp_rgba(c_mid, c_end, (t - 0.5) * 2.0)
            px[px_i, py] = c
    img = base.resize((size, size), Image.Resampling.BILINEAR)

    # Top-left white glow orb (base RGB must match fill RGB so blur never turns gray)
    glow_w = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    r1 = int(size * 0.48)
    cx1, cy1 = int(size * 0.20), int(size * 0.16)
    ImageDraw.Draw(glow_w).ellipse(
        (cx1 - r1, cy1 - r1, cx1 + r1, cy1 + r1), fill=(255, 255, 255, 118)
    )
    glow_w = glow_w.filter(ImageFilter.GaussianBlur(radius=size * 0.18))
    img = Image.alpha_composite(img, glow_w)

    # Bottom-right soft lavender orb
    glow_l = Image.new("RGBA", (size, size), (212, 206, 255, 0))
    r2 = int(size * 0.45)
    cx2, cy2 = int(size * 0.84), int(size * 0.86)
    ImageDraw.Draw(glow_l).ellipse(
        (cx2 - r2, cy2 - r2, cx2 + r2, cy2 + r2), fill=(212, 206, 255, 100)
    )
    glow_l = glow_l.filter(ImageFilter.GaussianBlur(radius=size * 0.18))
    return Image.alpha_composite(img, glow_l)


def _linear_tile_fill(
    w: int, h: int, top_hex: str, bottom_hex: str
) -> Image.Image:
    c0 = parse_hex_rgba(top_hex)
    c1 = parse_hex_rgba(bottom_hex)
    strip = Image.new("RGBA", (1, max(2, h)))
    spx = strip.load()
    for y in range(strip.height):
        t = y / max(1, strip.height - 1)
        spx[0, y] = lerp_rgba(c0, c1, t)
    return strip.resize((max(1, w), max(1, h)), Image.Resampling.BILINEAR)


def _render_tiles_layer(
    canvas_size: int,
    origin: float,
    matrix_size: float,
    *,
    mode: str,
) -> Image.Image:
    """Render the 6-tile matrix on a transparent `canvas_size x canvas_size` layer."""
    layer = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    radius = TILE_RADIUS * matrix_size
    shadow_dy = matrix_size * 0.020
    stroke_w = max(1, round(matrix_size * 0.0055))

    if mode != "mono":
        hero_rgb = (0, 62, 153) if mode != "splash_dark" else (0, 84, 200)
        glass_rgb = (15, 58, 112) if mode != "splash_dark" else (0, 0, 0)

        glass_shadow = Image.new("RGBA", (canvas_size, canvas_size), (*glass_rgb, 0))
        hero_shadow = Image.new("RGBA", (canvas_size, canvas_size), (*hero_rgb, 0))
        gsd = ImageDraw.Draw(glass_shadow)
        hsd = ImageDraw.Draw(hero_shadow)
        for tile in TILES:
            tx = origin + tile.x * matrix_size
            ty = origin + tile.y * matrix_size + shadow_dy
            tw = tile.w * matrix_size
            th = tile.h * matrix_size
            if tile.is_hero:
                alpha = 72 if mode == "splash_dark" else 56
                hsd.rounded_rectangle(
                    (tx, ty, tx + tw, ty + th), radius=radius, fill=(*hero_rgb, alpha)
                )
            else:
                alpha = 85 if mode == "splash_dark" else (24 if mode == "splash_light" else 34)
                gsd.rounded_rectangle(
                    (tx, ty, tx + tw, ty + th), radius=radius, fill=(*glass_rgb, alpha)
                )
        blur_r = matrix_size * 0.022
        layer = Image.alpha_composite(
            layer, glass_shadow.filter(ImageFilter.GaussianBlur(radius=blur_r))
        )
        layer = Image.alpha_composite(
            layer, hero_shadow.filter(ImageFilter.GaussianBlur(radius=blur_r))
        )

    for tile in TILES:
        tx = round(origin + tile.x * matrix_size)
        ty = round(origin + tile.y * matrix_size)
        tw = max(4, round(tile.w * matrix_size))
        th = max(4, round(tile.h * matrix_size))
        r_px = max(2, round(radius))

        if mode == "mono":
            d = ImageDraw.Draw(layer)
            d.rounded_rectangle(
                (tx, ty, tx + tw, ty + th),
                radius=r_px,
                fill=(0, 0, 0, 255),
            )
            continue

        if mode == "icon":
            top_c, bot_c, stroke_c = tile.icon_top, tile.icon_bottom, tile.icon_stroke
        elif mode == "splash_light":
            top_c, bot_c, stroke_c = tile.light_top, tile.light_bottom, tile.light_stroke
        else:
            top_c, bot_c, stroke_c = tile.dark_top, tile.dark_bottom, tile.dark_stroke

        tile_img = _linear_tile_fill(tw, th, top_c, bot_c)

        # Pure white top specular sheen (base RGB=255 so blur never produces gray halo).
        sheen = Image.new("RGBA", (tw, th), (255, 255, 255, 0))
        shd = ImageDraw.Draw(sheen)
        shd.ellipse(
            (-tw * 0.25, -th * 0.42, tw * 1.15, th * 0.42),
            fill=(255, 255, 255, 48 if tile.is_hero else 90),
        )
        sheen = sheen.filter(ImageFilter.GaussianBlur(radius=max(1, tw * 0.14)))
        tile_img = Image.alpha_composite(tile_img, sheen)

        mask = Image.new("L", (tw, th), 0)
        ImageDraw.Draw(mask).rounded_rectangle(
            (0, 0, tw - 1, th - 1), radius=r_px, fill=255
        )
        masked = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
        masked.paste(tile_img, (0, 0), mask)

        # Crisp specular hairline border
        rim_rgba = parse_hex_rgba(stroke_c)
        if tile.is_hero and mode == "icon":
            rim_rgba = (155, 210, 255, 165)
        rim = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
        ImageDraw.Draw(rim).rounded_rectangle(
            (0, 0, tw - 1, th - 1),
            radius=r_px,
            outline=rim_rgba,
            width=stroke_w,
        )
        masked = Image.alpha_composite(masked, rim)
        layer.alpha_composite(masked, (tx, ty))

    return layer


def _squircle_mask(size: int, margin: int, radius: int) -> Image.Image:
    """Create a smooth rounded-square mask with optional corner softening."""
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (margin, margin, size - 1 - margin, size - 1 - margin),
        radius=radius,
        fill=255,
    )
    return mask


def _draw_legacy_android(master_size: int = 2048) -> Image.Image:
    """Render 2048px RGBA rounded-square Android legacy launcher icon."""
    canvas = Image.new("RGBA", (master_size, master_size), (0, 0, 0, 0))
    margin = round(master_size * 0.08)
    plate_size = master_size - 2 * margin
    radius = round(plate_size * 0.24)

    shadow = Image.new("RGBA", (master_size, master_size), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        (
            margin,
            margin + round(master_size * 0.018),
            master_size - margin,
            master_size - margin + round(master_size * 0.018),
        ),
        radius=radius,
        fill=(14, 48, 108, 56),
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=master_size * 0.022))
    canvas = Image.alpha_composite(canvas, shadow)

    bg = _make_diagonal_ice_bg(plate_size)
    # 62.5% matrix inside the icon plate (matches 45/72 adaptive ratio)
    mat_size = plate_size * 0.625
    mat_origin = (plate_size - mat_size) / 2.0
    tiles = _render_tiles_layer(plate_size, mat_origin, mat_size, mode="icon")
    plate = Image.alpha_composite(bg, tiles)

    # Subtle outer glass border around the icon plate
    rim = Image.new("RGBA", (plate_size, plate_size), (0, 0, 0, 0))
    ImageDraw.Draw(rim).rounded_rectangle(
        (0, 0, plate_size - 1, plate_size - 1),
        radius=radius,
        outline=(255, 255, 255, 170),
        width=max(2, round(plate_size * 0.008)),
    )
    plate = Image.alpha_composite(plate, rim)

    mask = _squircle_mask(plate_size, 0, radius)
    canvas.paste(plate, (margin, margin), mask)
    return canvas


def _draw_ios_master(master_size: int = 2048) -> Image.Image:
    """Render 2048px full-bleed opaque RGB iOS icon (62.5% matrix ratio)."""
    bg = _make_diagonal_ice_bg(master_size)
    mat_size = master_size * 0.625
    mat_origin = (master_size - mat_size) / 2.0
    tiles = _render_tiles_layer(master_size, mat_origin, mat_size, mode="icon")
    return Image.alpha_composite(bg, tiles).convert("RGB")


def _draw_adaptive_foreground(
    master_size: int = 2048, *, mono: bool = False
) -> Image.Image:
    """Render 2048px 108-unit adaptive foreground/monochrome (45/108 ratio)."""
    mat_size = master_size * (45.0 / 108.0)
    mat_origin = (master_size - mat_size) / 2.0
    img = _render_tiles_layer(
        master_size,
        mat_origin,
        mat_size,
        mode="mono" if mono else "icon",
    )
    if mono:
        # Guarantee strictly pure black (0, 0, 0) in RGB channels with alpha mask.
        alpha = img.getchannel("A")
        black = Image.new("RGBA", img.size, (0, 0, 0, 0))
        black.putalpha(alpha)
        return black
    return img


def _build_qa_sheet(
    ios_master: Image.Image,
    fg_master: Image.Image,
    mono_master: Image.Image,
) -> Image.Image:
    """Create assets/icon/icon_qa.png showing 256px, 48/64px masks, mono & splash."""
    bg_master = _make_diagonal_ice_bg(2048)
    adaptive_full = Image.alpha_composite(bg_master, fg_master)
    # Adaptive visible 72/108 crop
    crop_pad = round(2048 * 18.0 / 108.0)
    visible_master = adaptive_full.crop(
        (crop_pad, crop_pad, 2048 - crop_pad, 2048 - crop_pad)
    )

    sheet = Image.new("RGB", (1120, 740), (242, 244, 248))
    draw = ImageDraw.Draw(sheet)

    # 1. Left column: 256px squircle icon + monochrome 128px preview
    ios_256 = ios_master.resize((256, 256), Image.Resampling.LANCZOS).convert("RGBA")
    sq_mask_256 = _squircle_mask(256, 0, 56)
    sheet.paste(ios_256, (36, 42), sq_mask_256)
    draw.text((36, 310), "256px iOS / Adaptive Preview", fill=(30, 35, 45))

    # Monochrome on white tile
    mono_128 = mono_master.resize((128, 128), Image.Resampling.LANCZOS)
    mono_card = Image.new("RGBA", (128, 128), (235, 241, 250, 255))
    mono_card = Image.alpha_composite(mono_card, mono_128)
    sheet.paste(mono_card.convert("RGB"), (36, 348))
    draw.text((36, 486), "Monochrome (Android 13+)", fill=(30, 35, 45))

    # 2. Adaptive masks at 48px and 64px over light and dark wallpapers
    def apply_mask(size: int, kind: str) -> Image.Image:
        m = Image.new("L", (size * 4, size * 4), 0)
        md = ImageDraw.Draw(m)
        s = size * 4
        if kind == "circle":
            md.ellipse((0, 0, s - 1, s - 1), fill=255)
        elif kind == "rounded":
            md.rounded_rectangle((0, 0, s - 1, s - 1), radius=round(s * 0.22), fill=255)
        else:
            md.rounded_rectangle((0, 0, s - 1, s - 1), radius=round(s * 0.30), fill=255)
        m = m.resize((size, size), Image.Resampling.LANCZOS)
        icon = visible_master.resize((size, size), Image.Resampling.LANCZOS)
        out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        out.paste(icon, (0, 0), m)
        return out

    masks = ("circle", "rounded", "squircle")
    for col, kind in enumerate(masks):
        x = 340 + col * 250
        draw.text((x, 20), f"Adaptive: {kind}", fill=(30, 35, 45))
        for row, (wp_name, wp_color) in enumerate(
            (("Light", (245, 246, 249)), ("Dark", (16, 20, 28)))
        ):
            y = 46 + row * 124
            draw.rounded_rectangle((x, y, x + 220, y + 108), radius=16, fill=wp_color)
            ic64 = apply_mask(64, kind)
            ic48 = apply_mask(48, kind)
            sheet.paste(ic64, (x + 22, y + 22), ic64)
            sheet.paste(ic48, (x + 124, y + 30), ic48)
            draw.text(
                (x + 22, y + 90),
                f"{wp_name}: 64px / 48px",
                fill=(90, 96, 110) if row == 0 else (180, 188, 204),
            )

    # 3. Light & Dark Splash simulation cards
    for i, (label, bg_hex, mode) in enumerate(
        (
            ("Light Splash (#F5F6F9)", "#F5F6F9", "splash_light"),
            ("Dark Splash (#0B0D12)", "#0B0D12", "splash_dark"),
        )
    ):
        sx = 340 + i * 380
        sy = 330
        card_w, card_h = 350, 360
        bg_rgb = parse_hex_rgba(bg_hex)[:3]
        draw.rounded_rectangle(
            (sx, sy, sx + card_w, sy + card_h),
            radius=28,
            fill=bg_rgb,
            outline=(210, 216, 228) if i == 0 else (42, 48, 62),
            width=2,
        )
        mark_116 = _render_tiles_layer(560, 48, 464, mode=mode).resize(
            (140, 140), Image.Resampling.LANCZOS
        )
        mx = sx + (card_w - 140) // 2
        my = sy + (card_h - 140) // 2
        sheet.paste(mark_116, (mx, my), mark_116)
        draw.text(
            (sx + 20, sy + 18),
            label,
            fill=(17, 19, 24) if i == 0 else (245, 247, 250),
        )

    return sheet


def _update_pubspec_adaptive_bg() -> None:
    pubspec = ROOT / "pubspec.yaml"
    text = pubspec.read_text(encoding="utf-8")
    updated = text.replace(
        'adaptive_icon_background: "#FFFFFF"',
        f'adaptive_icon_background: "{ADAPTIVE_BG_HEX}"',
    )
    if updated == text and f'adaptive_icon_background: "{ADAPTIVE_BG_HEX}"' not in text:
        raise RuntimeError("Could not find adaptive_icon_background in pubspec.yaml")
    pubspec.write_text(updated, encoding="utf-8")


def main() -> None:
    ASSETS.mkdir(parents=True, exist_ok=True)
    drawable = RES / "drawable"
    drawable_night = RES / "drawable-night"
    drawable.mkdir(parents=True, exist_ok=True)
    drawable_night.mkdir(parents=True, exist_ok=True)

    # 1. Android vector adaptive layers & light/dark splash marks.
    (drawable / "launcher_bg.xml").write_text(
        build_launcher_bg_xml(), encoding="utf-8"
    )
    (drawable / "launcher_mark.xml").write_text(
        build_matrix_vector_xml(viewport=108, origin=31.5, matrix_size=45.0, mode="icon"),
        encoding="utf-8",
    )
    (drawable / "launcher_mark_mono.xml").write_text(
        build_matrix_vector_xml(viewport=108, origin=31.5, matrix_size=45.0, mode="mono"),
        encoding="utf-8",
    )
    (drawable / "splash_mark.xml").write_text(
        build_matrix_vector_xml(
            viewport=288, origin=86.0, matrix_size=116.0, mode="splash_light"
        ),
        encoding="utf-8",
    )
    (drawable_night / "splash_mark.xml").write_text(
        build_matrix_vector_xml(
            viewport=288, origin=86.0, matrix_size=116.0, mode="splash_dark"
        ),
        encoding="utf-8",
    )

    (RES / "mipmap-anydpi-v26/ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@drawable/launcher_bg"/>\n'
        '    <foreground android:drawable="@drawable/launcher_mark"/>\n'
        '    <monochrome android:drawable="@drawable/launcher_mark_mono"/>\n'
        "</adaptive-icon>\n",
        encoding="utf-8",
    )
    (RES / "values/colors.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        "<resources>\n"
        f'    <color name="ic_launcher_background">{ADAPTIVE_BG_HEX}</color>\n'
        "</resources>\n",
        encoding="utf-8",
    )
    _update_pubspec_adaptive_bg()

    # 2. High-res supersampled master artwork (2048px)
    legacy_master = _draw_legacy_android(2048)
    ios_master = _draw_ios_master(2048)
    fg_master = _draw_adaptive_foreground(2048, mono=False)
    mono_master = _draw_adaptive_foreground(2048, mono=True)

    # Save master source assets under assets/icon/
    legacy_master.resize((1024, 1024), Image.Resampling.LANCZOS).save(
        ASSETS / "app_icon_android.png", format="PNG", optimize=True
    )
    ios_master.resize((1024, 1024), Image.Resampling.LANCZOS).save(
        ASSETS / "app_icon_ios.png", format="PNG", optimize=True
    )
    fg_master.resize((1024, 1024), Image.Resampling.LANCZOS).save(
        ASSETS / "foreground.png", format="PNG", optimize=True
    )

    # 3. Android mipmap & drawable density PNG fallbacks
    densities = (
        ("mdpi", 48, 108),
        ("hdpi", 72, 162),
        ("xhdpi", 96, 216),
        ("xxhdpi", 144, 324),
        ("xxxhdpi", 192, 432),
    )
    for density, icon_px, adaptive_px in densities:
        mipmap_dir = RES / f"mipmap-{density}"
        drawable_dir = RES / f"drawable-{density}"
        mipmap_dir.mkdir(parents=True, exist_ok=True)
        drawable_dir.mkdir(parents=True, exist_ok=True)
        legacy_master.resize((icon_px, icon_px), Image.Resampling.LANCZOS).save(
            mipmap_dir / "ic_launcher.png", format="PNG", optimize=True
        )
        fg_master.resize((adaptive_px, adaptive_px), Image.Resampling.LANCZOS).save(
            drawable_dir / "ic_launcher_foreground.png", format="PNG", optimize=True
        )
        mono_resized = mono_master.resize(
            (adaptive_px, adaptive_px), Image.Resampling.LANCZOS
        )
        alpha = mono_resized.getchannel("A")
        pure_mono = Image.new("RGBA", (adaptive_px, adaptive_px), (0, 0, 0, 0))
        pure_mono.putalpha(alpha)
        pure_mono.save(
            drawable_dir / "ic_launcher_monochrome.png", format="PNG", optimize=True
        )

    # 4. iOS AppIcon.appiconset PNGs matching Contents.json slots (opaque RGB)
    contents = json.loads((IOS / "Contents.json").read_text(encoding="utf-8"))
    ios_targets: dict[str, int] = {}
    for slot in contents["images"]:
        filename = slot.get("filename")
        if not filename:
            continue
        pt = float(slot["size"].split("x")[0])
        scale = float(slot["scale"].removesuffix("x"))
        px = round(pt * scale)
        ios_targets[filename] = px

    for filename, px in sorted(ios_targets.items()):
        ios_master.resize((px, px), Image.Resampling.LANCZOS).save(
            IOS / filename, format="PNG", optimize=True
        )
    for existing in IOS.glob("*.png"):
        if existing.name not in ios_targets:
            existing.unlink()

    # 5. QA sheet
    qa = _build_qa_sheet(ios_master, fg_master, mono_master)
    qa.save(ASSETS / "icon_qa.png", format="PNG", optimize=True)

    # Quick sanity check that generated XMLs parse cleanly.
    for xml_path in (
        drawable / "launcher_bg.xml",
        drawable / "launcher_mark.xml",
        drawable / "launcher_mark_mono.xml",
        drawable / "splash_mark.xml",
        drawable_night / "splash_mark.xml",
        RES / "mipmap-anydpi-v26/ic_launcher.xml",
        RES / "values/colors.xml",
    ):
        ET.parse(xml_path)

    print(
        f"Generated ice-blue timetable matrix icons: "
        f"5 mipmap PNGs, 10 adaptive PNGs, {len(ios_targets)} iOS PNGs, "
        f"5 Android vector XMLs, and icon_qa.png."
    )


if __name__ == "__main__":
    main()

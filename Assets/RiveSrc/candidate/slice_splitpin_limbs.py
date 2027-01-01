#!/usr/bin/env python3
"""Slices Surrealpolitik's 14 monolithic arm & leg sprites into 42 authentic 1920s rigid
split-pin paper-cutout segments (`Assets/RiveSrc/candidate/assets/limbs/*.webp` +
`limbs_manifest.json`), finished with smooth zero-notch rounded cardstock overlap tongues,
crisp dip-pen ink cut edges, 2px Option A archival cream rims, and physical cast drop-shadows!
"""

from __future__ import annotations

import json
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter

from apply_broadsheet_finish import (
    build_archival_paper_tile,
    save_optimized_webp,
    tile_image,
)

RIG_DIR = Path(__file__).resolve().parent
ASSETS_DIR = RIG_DIR / "assets"
OUT_DIR = ASSETS_DIR / "limbs"

# Exact rig-space calibration measured directly from base scene.rml limb meshes:
#   (slot_id, side_tag, src_rel, x_min, x_max, y_min, y_max, cuff_cut_y, cuff_tint_max_y)
# `cuff_cut_y` sits cleanly at the painted bottom lip of the shirt/jacket cuff so Forearm carries
# the entire cuff cleanly in front of Hand (no claw/glove slivers on forearm, no coat sleeve on hand!).
ARM_SPECS = [
    ("claws",           "R", "boar_arm_near.webp",               -40.6, 40.6, -31.9, 258.5, 294, 272),
    ("claws",           "L", "boar_arm_far.webp",                -41.6, 41.6, -31.9, 258.5, 294, 272),
    ("feathered_claws", "R", "vulture_arm_near.webp",            -32.8, 32.8, -27.3, 276.3, 296, 276),
    ("feathered_claws", "L", "vulture_arm_far.webp",             -28.6, 28.6, -27.3, 276.3, 296, 276),
    ("tentacles",       "R", "octopus_arm_near.webp",            -40.2, 40.2, -24.6, 283.4, 252, 240),
    ("tentacles",       "L", "octopus_arm_far.webp",             -29.4, 29.4, -24.6, 283.4, 252, 240),
    ("mechanical",      "R", "elephant_arm_near.webp",           -46.9, 46.9, -30.4, 273.2, 304, 280),
    ("mechanical",      "L", "elephant_arm_far.webp",            -45.9, 45.9, -30.4, 273.2, 304, 280),
    ("white_gloves",    "R", "tier2/white_gloves_arm_near.webp", -40.6, 40.6, -31.9, 258.5, 294, 270),
    ("white_gloves",    "L", "tier2/white_gloves_arm_far.webp",  -41.6, 41.6, -31.9, 258.5, 294, 270),
]

# Legs reuse the exact same 4 unflipped sprites (native LeftLeg orientation, shoes pointing left/outward;
# RightLeg mirrors via `scaleX="-1.0"` in `compile_v13_splitpin_limbs.py`) -> only 12 leg segment WebPs!
#   (slot_id, src_rel, x_min, x_max, y_min, y_max, ankle_cut_y, trouser_tint_max_y)
LEG_SPECS = [
    ("spats",   "boar_leg_full.webp",     -66.12, 42.27, -29.38, 264.41, 264, 260),
    ("talons",  "vulture_leg_full.webp",  -63.33, 37.20, -29.38, 264.41, 274, 268),
    ("coils",   "octopus_leg_full.webp",  -47.66, 34.52, -26.14, 264.35, 268, 264),
    ("pistons", "elephant_leg_full.webp", -68.58, 42.04, -29.38, 264.41, 256, 232),
]

# Exact bone joint Y coordinates in rig space (bind pose = straight down):
ARM_JOINTS = {"sh": 0.0, "el": 70.0, "wr": 166.0}
LEG_JOINTS = {"hip": 0.0, "kn": 65.0, "ank": 212.0}


def row_span_at(alpha: Image.Image, y: int, band: int = 8) -> tuple[float, float]:
    """Returns (center_x, half_width) of opaque pixels near horizontal scanline `y`."""
    w, h = alpha.size
    y0, y1 = max(0, y - band), min(h, y + band + 1)
    xs: list[int] = []
    px = alpha.load()
    for yy in range(y0, y1):
        for xx in range(w):
            if px[xx, yy] > 60:
                xs.append(xx)
    if not xs:
        return w * 0.5, w * 0.35
    mn, mx = min(xs), max(xs)
    return (mn + mx) * 0.5, max(12.0, (mx - mn) * 0.5)


def make_smooth_capsule_cut_mask(
    w: int,
    h: int,
    *,
    top_cap: tuple[float, float, float, float] | None = None,
    bot_cap: tuple[float, float, float, float] | None = None,
) -> Image.Image:
    """Builds a smooth zero-dog-ear rounded paper-doll cut mask.

    `top_cap = (cx, y_tangent, rx, ry)`: keeps full width BELOW `y_tangent`, and ABOVE `y_tangent`
    clips smoothly to the upper ellipse `(cx, y_tangent, rx, ry)`. Setting `rx >= hw + 2` guarantees
    the curve meets the silhouette sides cleanly with ZERO sharp step/notch!
    `bot_cap = (cx, y_tangent, rx, ry)`: keeps full width ABOVE `y_tangent`, and BELOW `y_tangent`
    clips smoothly to the lower ellipse `(cx, y_tangent, rx, ry)`.
    """
    mask = Image.new("L", (w, h), 0)
    dr = ImageDraw.Draw(mask)
    y_start = int(round(top_cap[1])) if top_cap else 0
    y_end = int(round(bot_cap[1])) if bot_cap else h
    if y_end > y_start:
        dr.rectangle([0, y_start, w, y_end], fill=255)
    if top_cap:
        cx, cy, rx, ry = top_cap
        dr.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=255)
    if bot_cap:
        cx, cy, rx, ry = bot_cap
        dr.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=255)
    return mask


def finish_cut_segment(
    src_rgba: Image.Image,
    cut_mask: Image.Image,
    tile: Image.Image,
    *,
    ink_top: bool,
    ink_bot: bool,
    top_y: float | None,
    bot_y: float | None,
    seed: int,
) -> tuple[Image.Image, int, int]:
    """Applies the rounded cut mask, inks ONLY the newly snipped cut edge with dark dip-pen ink
    + 2px Option A archival cream paper rim + soft sepia drop shadow, and crops tightly!"""
    w, h = src_rgba.size
    src_a = src_rgba.getchannel("A")
    seg_a = ImageChops.darker(src_a, cut_mask)

    # Drop any tiny detached islands (e.g. a curled tentacle tip or cuff corner grazed by the cut line)
    # so every rigid cardstock piece is one clean, unbroken silhouette!
    from collections import deque
    px_a = seg_a.load()
    visited = [[False] * w for _ in range(h)]
    comps: list[list[tuple[int, int]]] = []
    for yy in range(h):
        for xx in range(w):
            if px_a[xx, yy] > 24 and not visited[yy][xx]:
                comp: list[tuple[int, int]] = []
                q = deque([(xx, yy)])
                visited[yy][xx] = True
                while q:
                    cx0, cy0 = q.popleft()
                    comp.append((cx0, cy0))
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = cx0 + dx, cy0 + dy
                        if 0 <= nx < w and 0 <= ny < h and not visited[ny][nx] and px_a[nx, ny] > 24:
                            visited[ny][nx] = True
                            q.append((nx, ny))
                comps.append(comp)
    if len(comps) > 1:
        main_sz = max(len(c) for c in comps)
        for comp in comps:
            if len(comp) < main_sz * 0.20:
                for cx0, cy0 in comp:
                    px_a[cx0, cy0] = 0

    seg = src_rgba.copy()
    seg.putalpha(seg_a)

    # Detect ONLY the newly cut seam edge inside the opaque sprite interior
    cut_inner = cut_mask.filter(ImageFilter.MinFilter(5))
    cut_seam = ImageChops.subtract(cut_mask, cut_inner)
    src_interior = src_a.filter(ImageFilter.MinFilter(5))
    ink_band = ImageChops.darker(cut_seam, src_interior)

    zone = Image.new("L", (w, h), 0)
    zdr = ImageDraw.Draw(zone)
    if ink_top and top_y is not None:
        zdr.rectangle([0, max(0, int(top_y) - 68), w, min(h, int(top_y) + 10)], fill=255)
    if ink_bot and bot_y is not None:
        zdr.rectangle([0, max(0, int(bot_y) - 10), w, min(h, int(bot_y) + 68)], fill=255)
    ink_band = ImageChops.darker(ink_band, zone)

    ink_layer = Image.new("RGBA", (w, h), (30, 25, 21, 255))
    ink_layer.putalpha(ink_band.point(lambda v: int(v * 0.88)))
    seg = Image.alpha_composite(seg, ink_layer)

    pad = 8
    cw, ch = w + pad * 2, h + pad * 2
    padded = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    padded.paste(seg, (pad, pad))

    p_a = padded.getchannel("A")
    p_zone = Image.new("L", (cw, ch), 0)
    p_zone.paste(zone, (pad, pad))
    p_zone_wide = p_zone.filter(ImageFilter.MaxFilter(11))

    rim_dilated = p_a.filter(ImageFilter.MaxFilter(5))
    rim_only = ImageChops.darker(ImageChops.subtract(rim_dilated, p_a), p_zone_wide)

    paper_rgb = tile_image(tile, cw, ch, offset_x=(seed * 19) % 128, offset_y=(seed * 37) % 128)
    paper_rim = Image.blend(paper_rgb, Image.new("RGB", (cw, ch), (247, 240, 224)), 0.42).convert("RGBA")
    paper_rim.putalpha(rim_only.point(lambda v: 255 if v > 80 else 0))

    edge_outer = rim_dilated.filter(ImageFilter.MaxFilter(3))
    edge_ring = ImageChops.darker(ImageChops.subtract(edge_outer, rim_dilated), p_zone_wide)
    edge_tint = Image.new("RGBA", (cw, ch), (46, 38, 30, 255))
    edge_tint.putalpha(edge_ring.point(lambda v: int(v * 0.58)))

    sh_mask = ImageChops.darker(rim_dilated, p_zone_wide).filter(ImageFilter.GaussianBlur(1.5))
    sh_layer = Image.new("RGBA", (cw, ch), (24, 19, 15, 255))
    sh_layer.putalpha(sh_mask.point(lambda v: int(v * 0.34)))

    out = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    out.alpha_composite(sh_layer, dest=(2, 3))
    out.alpha_composite(edge_tint)
    out.alpha_composite(paper_rim)
    out.alpha_composite(padded)

    bb = out.getchannel("A").point(lambda v: 255 if v > 6 else 0).getbbox()
    assert bb is not None, "Empty cut segment!"
    x0 = max(0, bb[0] - 2)
    y0 = max(0, bb[1] - 2)
    x1 = min(cw, bb[2] + 2)
    y1 = min(ch, bb[3] + 2)
    cropped = out.crop((x0, y0, x1, y1))
    return cropped, x0 - pad, y0 - pad


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    tile = build_archival_paper_tile(128, seed=1926)
    manifest: dict = {"arms": {}, "legs": {}}

    total_vram = 0
    total_disk = 0
    count = 0

    # -------------------------------------------------------------------------
    # 1. Slice all 10 ARM sprites (5 items × R/L) into Upper + Forearm + Hand
    # -------------------------------------------------------------------------
    for idx, (slot_id, side, src_rel, x_min, x_max, y_min, y_max, cuff_cut_y, cuff_tint_y) in enumerate(ARM_SPECS):
        src_path = ASSETS_DIR / src_rel
        im = Image.open(src_path).convert("RGBA")
        w, h = im.size
        alpha = im.getchannel("A")

        sx = (x_max - x_min) / w
        sy = (y_max - y_min) / h
        bone_px_x = (0.0 - x_min) / sx
        py_sh = (ARM_JOINTS["sh"] - y_min) / sy
        py_el = (ARM_JOINTS["el"] - y_min) / sy
        py_wr = (ARM_JOINTS["wr"] - y_min) / sy

        el_cx, el_hw = row_span_at(alpha, int(round(py_el)), band=8)
        cf_cx, cf_hw = row_span_at(alpha, int(round(cuff_cut_y)), band=6)
        # Smooth full-width capsule caps at elbow (rx = hw + 3 -> ZERO dog-ear notches!)
        el_rx = el_hw + 3.0
        el_ry = max(18.0, min(30.0, el_hw * 0.80))

        # Forearm bottom finishes cleanly along the painted cuff lip (gentle curved cuff edge)
        fore_bot_y = float(cuff_cut_y) - 4.0
        fore_bot_rx = cf_hw + 3.0
        fore_bot_ry = 8.0

        # Hand top extends 14px cleanly up BEHIND the forearm cuff with a narrower rounded wrist tab
        # (so coat cuff never peeks out when the wrist rotates ±22°!)
        hand_top_y = float(cuff_cut_y) + 2.0
        hand_top_rx = max(14.0, cf_hw * 0.72)
        hand_top_ry = 16.0

        seg_defs = [
            (
                "upper",
                make_smooth_capsule_cut_mask(w, h, top_cap=None, bot_cap=(el_cx, py_el - 3.0, el_rx, el_ry)),
                False, True, None, py_el - 3.0,
                bone_px_x, py_sh,
                None,
            ),
            (
                "forearm",
                make_smooth_capsule_cut_mask(
                    w, h,
                    top_cap=(el_cx, py_el + 3.0, el_rx, el_ry),
                    bot_cap=(cf_cx, fore_bot_y, fore_bot_rx, fore_bot_ry),
                ),
                True, True, py_el + 3.0, fore_bot_y,
                bone_px_x, py_el,
                cuff_tint_y,
            ),
            (
                "hand",
                make_smooth_capsule_cut_mask(w, h, top_cap=(cf_cx, hand_top_y, hand_top_rx, hand_top_ry), bot_cap=None),
                True, False, hand_top_y, None,
                bone_px_x, py_wr,
                None,
            ),
        ]

        entry = manifest["arms"].setdefault(slot_id, {})
        side_entry = entry.setdefault(side, {})
        for seg_name, mask, ink_t, ink_b, ty, by, piv_orig_x, piv_orig_y, tint_max_orig_y in seg_defs:
            seg_im, ox, oy = finish_cut_segment(
                im, mask, tile,
                ink_top=ink_t, ink_bot=ink_b, top_y=ty, bot_y=by,
                seed=idx * 17 + len(seg_name),
            )
            out_name = f"arm_{slot_id}_{side.lower()}_{seg_name}.webp"
            out_path = OUT_DIR / out_name
            sz = save_optimized_webp(seg_im, out_path, hero_quality=80, body_quality=76, alpha_step=8)
            sw, sh_px = seg_im.size
            total_vram += sw * sh_px * 4
            total_disk += sz
            count += 1

            piv_x = piv_orig_x - ox
            piv_y = piv_orig_y - oy
            img_x = (sw * 0.5 - piv_x) * sx
            img_y = (sh_px * 0.5 - piv_y) * sy

            side_entry[seg_name] = {
                "file": f"assets/limbs/{out_name}",
                "assetName": f"v13_{out_name[:-5]}",
                "w": sw,
                "h": sh_px,
                "sx": round(sx, 4),
                "sy": round(sy, 4),
                "imgX": round(img_x, 2),
                "imgY": round(img_y, 2),
                "tintMaxY": round((tint_max_orig_y - oy), 1) if tint_max_orig_y is not None else None,
            }

    # -------------------------------------------------------------------------
    # 2. Slice all 4 LEG sprites into Thigh + Shin + Foot (mirrored on LeftLeg!)
    # -------------------------------------------------------------------------
    for idx, (slot_id, src_rel, x_min, x_max, y_min, y_max, ankle_cut_y, trouser_max_y) in enumerate(LEG_SPECS):
        src_path = ASSETS_DIR / src_rel
        im = Image.open(src_path).convert("RGBA")
        w, h = im.size
        alpha = im.getchannel("A")

        sx = (x_max - x_min) / w
        sy = (y_max - y_min) / h
        bone_px_x = (0.0 - x_min) / sx
        py_hip = (LEG_JOINTS["hip"] - y_min) / sy
        py_kn = (LEG_JOINTS["kn"] - y_min) / sy
        py_ank = (LEG_JOINTS["ank"] - y_min) / sy

        kn_cx, kn_hw = row_span_at(alpha, int(round(py_kn)), band=8)
        an_cx, an_hw = row_span_at(alpha, int(round(ankle_cut_y)), band=6)
        kn_rx = kn_hw + 3.0
        kn_ry = max(16.0, min(26.0, kn_hw * 0.80))

        shin_bot_y = float(ankle_cut_y) - 4.0
        shin_bot_rx = an_hw + 3.0
        shin_bot_ry = 7.0

        foot_top_y = float(ankle_cut_y) + 2.0
        foot_top_rx = max(13.0, an_hw * 0.72)
        foot_top_ry = 15.0

        seg_defs = [
            (
                "thigh",
                make_smooth_capsule_cut_mask(w, h, top_cap=None, bot_cap=(kn_cx, py_kn - 3.0, kn_rx, kn_ry)),
                False, True, None, py_kn - 3.0,
                bone_px_x, py_hip,
                None,
            ),
            (
                "shin",
                make_smooth_capsule_cut_mask(
                    w, h,
                    top_cap=(kn_cx, py_kn + 3.0, kn_rx, kn_ry),
                    bot_cap=(an_cx, shin_bot_y, shin_bot_rx, shin_bot_ry),
                ),
                True, True, py_kn + 3.0, shin_bot_y,
                bone_px_x, py_kn,
                trouser_max_y,
            ),
            (
                "foot",
                make_smooth_capsule_cut_mask(w, h, top_cap=(an_cx, foot_top_y, foot_top_rx, foot_top_ry), bot_cap=None),
                True, False, foot_top_y, None,
                bone_px_x, py_ank,
                None,
            ),
        ]

        leg_entry = manifest["legs"].setdefault(slot_id, {})
        for seg_name, mask, ink_t, ink_b, ty, by, piv_orig_x, piv_orig_y, tint_max_orig_y in seg_defs:
            seg_im, ox, oy = finish_cut_segment(
                im, mask, tile,
                ink_top=ink_t, ink_bot=ink_b, top_y=ty, bot_y=by,
                seed=500 + idx * 19 + len(seg_name),
            )
            out_name = f"leg_{slot_id}_{seg_name}.webp"
            out_path = OUT_DIR / out_name
            sz = save_optimized_webp(seg_im, out_path, hero_quality=80, body_quality=76, alpha_step=8)
            sw, sh_px = seg_im.size
            total_vram += sw * sh_px * 4
            total_disk += sz
            count += 1

            piv_x = piv_orig_x - ox
            piv_y = piv_orig_y - oy
            img_x = (sw * 0.5 - piv_x) * sx
            img_y = (sh_px * 0.5 - piv_y) * sy

            leg_entry[seg_name] = {
                "file": f"assets/limbs/{out_name}",
                "assetName": f"v13_{out_name[:-5]}",
                "w": sw,
                "h": sh_px,
                "sx": round(sx, 4),
                "sy": round(sy, 4),
                "imgX": round(img_x, 2),
                "imgY": round(img_y, 2),
                "tintMaxY": round((tint_max_orig_y - oy), 1) if tint_max_orig_y is not None else None,
            }

    man_path = OUT_DIR / "limbs_manifest.json"
    man_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Sliced {count} smooth rigid split-pin limb segments into {OUT_DIR}")
    print(f"  Total disk: {total_disk/1024:.1f} KB | Total VRAM: {total_vram/(1024*1024):.2f} MB")


if __name__ == "__main__":
    main()

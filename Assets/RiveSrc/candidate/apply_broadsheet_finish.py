#!/usr/bin/env python3
"""Non-destructive Broadsheet Newsprint Print & Scissor-Cut Pipeline for Surrealpolitik (`candidate.riv` v9).

Reads pristine un-rimmed source masters and writes unified archival-newsprint WebPs into
`Assets/RiveSrc/candidate/assets/` (plus a tiny tileable `v9_paper_grain.webp` for vector faces).

Supports two parametric collage profiles for Look-First A/B comparison:
  - `--profile subtle`  (Option 1: Subtle Hand-Cut Broadsheet — unified newsprint grain +
                         ~2.5px faceted scissor-cut edge + soft layered cast paper shadows)
  - `--profile ransom`  (Option 2: Bold Ransom-Note Cutout — unified newsprint grain +
                         prominent 5–6px jagged angular scissor-cut newsprint margins + punchy shadows)

Guarantees exact canvas dimensions (`width × height`) are preserved on ALL skinned body meshes
(`*_arm_*`, `*_leg_*`, `*_torso_*`, `*_pelvis*`, `*_ruff*`) so Rive MeshVertex UVs stay 100% aligned!
"""

from __future__ import annotations

import argparse
from collections import deque
import math
import os
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter

RIG_DIR = Path(__file__).resolve().parent
ASSETS_DIR = RIG_DIR / "assets"
DEFAULT_MASTERS_DIR = Path(os.environ.get("SURREALPOLITIK_MASTERS_DIR", str(RIG_DIR / "masters")))


def _hash2(x: int, y: int, seed: int = 1924) -> float:
    n = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def build_archival_paper_tile(size: int = 128, seed: int = 1926) -> Image.Image:
    """Synthesizes a seamless 1920s cotton-rag broadsheet newsprint fiber + micro-halftone tile."""
    im = Image.new("RGB", (size, size), (242, 234, 216))
    px = im.load()
    # Warm fibrous paper tooth + subtle 45-deg halftone broadsheet screen + fine horizontal laid lines
    for y in range(size):
        laid = -5.0 if (y % 6 == 0) else (2.0 if (y % 6 == 3) else 0.0)
        for x in range(size):
            n1 = (_hash2(x, y, seed) - 0.5) * 18.0
            n2 = (_hash2(x // 2, y // 2, seed + 7) - 0.5) * 14.0
            # Subtle warm cellulose flecks
            fleck = -22.0 if _hash2(x, y, seed + 99) > 0.992 else (0.0)
            # Micro broadsheet halftone weave (very delicate 3px diagonal screen)
            ht = math.sin((x + y) * 1.15) * math.sin((x - y) * 1.15) * 5.5
            d = laid + n1 + n2 + fleck + ht
            r = max(185, min(255, int(round(244 + d))))
            g = max(178, min(250, int(round(237 + d * 0.98))))
            b = max(162, min(236, int(round(220 + d * 0.92))))
            px[x, y] = (r, g, b)
    return im


def tile_image(tile: Image.Image, w: int, h: int, offset_x: int = 0, offset_y: int = 0) -> Image.Image:
    tw, th = tile.size
    out = Image.new("RGB", (w, h))
    for y in range(-(offset_y % th), h, th):
        for x in range(-(offset_x % tw), w, tw):
            out.paste(tile, (x, y))
    return out


def apply_paper_grain_to_rgba(im: Image.Image, tile: Image.Image, strength: float, seed: int) -> Image.Image:
    """Applies tactile archival newsprint fiber + subtle halftone print grain across the surface."""
    w, h = im.size
    rgb = im.convert("RGB")
    alpha = im.getchannel("A")
    paper = tile_image(tile, w, h, offset_x=(seed * 17) % 128, offset_y=(seed * 31) % 128)
    # Multiply paper tooth gently (preserves deep ink lines and adds authentic broadsheet fiber!)
    mult = ImageChops.multiply(rgb, paper)
    # Also blend subtle paper warmth into mid-tones so dark digital fills feel printed on matte rag paper
    blended = Image.blend(rgb, mult, strength)
    # Slight warm newsprint matte lift on pitch-black flat digital fills (authentic ink-on-newsprint richness)
    out = blended.convert("RGBA")
    out.putalpha(alpha)
    return out


def trace_outer_contour(mask: Image.Image, step_px: int = 16) -> list[tuple[float, float]]:
    """Extracts a clean faceted scissor-cut polygon around the outer silhouette of `mask`."""
    w, h = mask.size
    px = mask.load()
    # Find starting boundary pixel
    start = None
    for y in range(h):
        for x in range(w):
            if px[x, y] > 100:
                start = (x, y)
                break
        if start:
            break
    if not start:
        return []

    # Moore-neighbor contour tracing (clockwise)
    dirs = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]
    contour: list[tuple[int, int]] = []
    cur = start
    back_dir = 6  # came from above
    max_iters = w * h * 2
    for _ in range(max_iters):
        contour.append(cur)
        found = False
        for k in range(8):
            d = (back_dir + 1 + k) % 8
            nx, ny = cur[0] + dirs[d][0], cur[1] + dirs[d][1]
            if 0 <= nx < w and 0 <= ny < h and px[nx, ny] > 100:
                cur = (nx, ny)
                back_dir = (d + 4) % 8
                found = True
                break
        if not found or (cur == start and len(contour) > 12):
            break
    if len(contour) < 8:
        return []

    # Subsample into organic straight hand-snipped scissor facets!
    facets: list[tuple[float, float]] = []
    acc = 0.0
    facets.append((float(contour[0][0]), float(contour[0][1])))
    for i in range(1, len(contour)):
        dx = contour[i][0] - contour[i - 1][0]
        dy = contour[i][1] - contour[i - 1][1]
        acc += math.hypot(dx, dy)
        if acc >= step_px:
            facets.append((float(contour[i][0]), float(contour[i][1])))
            acc = 0.0
    return facets


def add_faceted_scissor_cutout(
    im: Image.Image,
    tile: Image.Image,
    rim_px: int,
    facet_step: int,
    shadow_offset: tuple[int, int],
    shadow_alpha: float,
    preserve_size: bool,
    seed: int,
) -> Image.Image:
    """Adds a genuine faceted hand-snipped broadsheet paper margin + physical cast drop-shadow."""
    if rim_px <= 0:
        return im

    w, h = im.size
    pad = 0 if preserve_size else (rim_px + 6)
    cw, ch = w + pad * 2, h + pad * 2
    base = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    base.paste(im, (pad, pad))

    alpha = base.getchannel("A")
    # Dilate alpha to rim thickness
    ksize = max(3, rim_px * 2 + 1)
    dilated = alpha.filter(ImageFilter.MaxFilter(ksize))

    # Build faceted scissor-cut paper mask from outer contour + union with dilated interior
    # (Preserves interior cutouts like clockwork gears while giving outer edges crisp straight scissor facets!)
    facets = trace_outer_contour(dilated, step_px=facet_step)
    paper_mask = dilated.copy()
    if len(facets) >= 6:
        # Draw faceted straight-cut scissor silhouette slightly expanding corners like hand-cut snips
        facet_layer = Image.new("L", (cw, ch), 0)
        fdraw = ImageDraw.Draw(facet_layer)
        fdraw.polygon(facets, fill=255)
        # Keep interior hollow holes (like clockwork antlers) cleanly open by intersecting with slightly looser dilation
        outer_guard = alpha.filter(ImageFilter.MaxFilter(max(5, rim_px * 2 + 5)))
        paper_mask = ImageChops.darker(ImageChops.lighter(dilated, facet_layer), outer_guard)

    # Fill the scissor-cut margin with warm textured archival broadsheet paper (NOT flat white!)
    paper_rgb = tile_image(tile, cw, ch, offset_x=(seed * 23) % 128, offset_y=(seed * 41) % 128)
    # Slightly brighten paper margin so the cut-paper cream rim pops authentically
    paper_rim = Image.blend(paper_rgb, Image.new("RGB", (cw, ch), (247, 240, 224)), 0.42).convert("RGBA")
    paper_rim.putalpha(paper_mask.point(lambda v: 255 if v > 96 else 0))

    # Crisp hairline scissor-cut edge outline (0.9px warm sepia edge so cream paper reads EVEN on cream Gazette stage!)
    edge_outer = paper_mask.filter(ImageFilter.MaxFilter(3))
    edge_ring = ImageChops.subtract(edge_outer, paper_mask)
    edge_tint = Image.new("RGBA", (cw, ch), (46, 38, 30, 255))
    edge_tint.putalpha(edge_ring.point(lambda v: int(v * 0.62)))

    # Physical layered paper cast drop-shadow underneath!
    result = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    if shadow_alpha > 0.0:
        sh_mask = paper_mask.filter(ImageFilter.GaussianBlur(1.4))
        sh_layer = Image.new("RGBA", (cw, ch), (24, 19, 15, 255))
        sh_layer.putalpha(sh_mask.point(lambda v: int(v * shadow_alpha)))
        result.alpha_composite(sh_layer, dest=shadow_offset)

    result.alpha_composite(edge_tint)
    result.alpha_composite(paper_rim)
    result.alpha_composite(base)
    return result


def add_interior_shadow_only(
    im: Image.Image,
    shadow_offset: tuple[int, int] = (2, 3),
    shadow_alpha: float = 0.34,
) -> Image.Image:
    """Interior face-part finish (`--edge interior`): 0px white sticker border, soft warm sepia cast shadow.

    Used on noses/snouts that sit inside a head dome so cross-species faces blend like Dadaist
    broadsheet print collage instead of pasted white stickers, while preserving crisp etched ink
    contours and subtle physical paper depth against both light and dark stages.
    """
    w, h = im.size
    alpha = im.getchannel("A")
    result = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    if shadow_alpha > 0.0:
        sh_mask = alpha.filter(ImageFilter.GaussianBlur(1.5))
        sh_layer = Image.new("RGBA", (w, h), (24, 19, 15, 255))
        sh_layer.putalpha(sh_mask.point(lambda v: int(v * shadow_alpha)))
        result.alpha_composite(sh_layer, dest=shadow_offset)
    result.alpha_composite(im)
    return result


def classify_asset(name: str) -> str:
    if name == "collar_shadow_neck.webp":
        return "shadow_only"
    # Internal seam-bridging patches overlap the torso/waist — give them paper grain ONLY
    # so they blend invisibly into the suit with zero white box edge on the chest!
    if name.endswith(("_torso_lapel_flap.webp", "_trouser_pelvis.webp")):
        return "internal_seam"
    if name.startswith("v8_dome_"):
        return "dome"
    if name.startswith("v8_ear"):
        return "ear"
    if name.startswith("v8_nose_"):
        return "nose"
    if any(k in name for k in ("_arm_", "_leg_", "_torso_", "_neck_ruff")):
        return "skinned_body"
    if name.startswith(("acc_", "pass1_")):
        return "accessory"
    return "other"


PROFILES = {
    "subtle": {
        "grain_strength": 0.48,
        "dome":       (3, 18, (2, 3), 0.34, True),
        "ear":        (2, 14, (1, 2), 0.30, True),
        "nose":       (0, 14, (2, 3), 0.36, True),
        "accessory":  (2, 16, (2, 3), 0.36, True),
        "skinned_body": (2, 18, (1, 2), 0.28, True),
    },
    "ransom": {
        "grain_strength": 0.60,
        "dome":       (6, 22, (3, 4), 0.48, True),
        "ear":        (5, 16, (2, 3), 0.44, True),
        "nose":       (0, 16, (3, 4), 0.44, True),
        "accessory":  (5, 18, (3, 4), 0.46, True),
        "skinned_body": (4, 20, (2, 3), 0.38, True),
    },
}


def tier_webp_quality(name: str, hero_quality: int = 84, body_quality: int = 80) -> int:
    """Returns lossless-look tiered WebP quality (higher on hero close-up faces/accessories,
    slightly tighter on limbs/ears/back-layers) while preserving 100% exact canvas dimensions."""
    if any(
        k in name
        for k in (
            "_arm_",
            "_leg_",
            "_tails_back",
            "_lapel_flap",
            "_pelvis",
            "v8_ear",
            "collar_shadow",
            "v9_paper_grain",
        )
    ):
        return body_quality
    return hero_quality


def save_optimized_webp(
    im: Image.Image,
    out_path: Path,
    *,
    hero_quality: int = 84,
    body_quality: int = 80,
    alpha_step: int = 8,
) -> int:
    """Saves an Option A broadsheet sprite with lossless-look VP8 + softly quantized alpha
    (preserving crisp anti-aliased edges and exact canvas `(width, height)` for all skinned meshes)."""
    q = tier_webp_quality(out_path.name, hero_quality=hero_quality, body_quality=body_quality)
    if im.mode == "RGBA" and alpha_step > 1:
        a = im.getchannel("A").point(
            lambda v: 0
            if v < 5
            else (255 if v > 250 else min(255, ((v + alpha_step // 2) // alpha_step) * alpha_step))
        )
        src = im.copy()
        src.putalpha(a)
        src.save(out_path, "WEBP", quality=q, method=6, exact=False)
    else:
        im.save(out_path, "WEBP", quality=q, method=6)
    return out_path.stat().st_size


def optimize_existing_assets(
    assets_dir: Path = ASSETS_DIR,
    *,
    hero_quality: int = 80,
    body_quality: int = 76,
    alpha_step: int = 8,
) -> tuple[int, int, int]:
    """Re-encodes all shipping, tier2, and wave2b WebP sprites in-place at exact current `(width, height)`."""
    before_bytes = 0
    after_bytes = 0
    count = 0
    for sp in sorted(assets_dir.rglob("*.webp")):
        before_sz = sp.stat().st_size
        before_bytes += before_sz
        with Image.open(sp) as loaded:
            orig_size = loaded.size
            orig_mode = loaded.mode
            im = loaded.convert("RGB" if orig_mode == "RGB" else "RGBA")
        save_optimized_webp(
            im,
            sp,
            hero_quality=hero_quality,
            body_quality=body_quality,
            alpha_step=alpha_step,
        )
        with Image.open(sp) as check:
            assert check.size == orig_size, f"Canvas size drift on {sp.name}: {orig_size} -> {check.size}"
        after_bytes += sp.stat().st_size
        count += 1
    return count, before_bytes, after_bytes


def process_all(profile_name: str, masters_dir: Path, edge_mode: str = "auto") -> None:
    cfg = PROFILES[profile_name]
    tile = build_archival_paper_tile(128, seed=1926)
    # Save tiny seamless paper grain texture for Rive vector eyes, teeth, and beak!
    save_optimized_webp(tile, ASSETS_DIR / "v9_paper_grain.webp")

    if not masters_dir.is_dir():
        raise FileNotFoundError(
            f"Pristine masters directory not found: {masters_dir}. "
            "Pass --masters-dir <path> or set SURREALPOLITIK_MASTERS_DIR."
        )

    count = 0
    total_bytes = 0
    for master in sorted(masters_dir.glob("*.webp")):
        name = master.name
        if name.startswith(("boar_head_", "vulture_head_", "octopus_head_", "elephant_head_")):
            continue
        kind = classify_asset(name)
        im = Image.open(master).convert("RGBA")
        seed = sum(ord(c) * (i + 1) for i, c in enumerate(name)) % 997

        if kind == "shadow_only":
            out_im = im
        else:
            # 1. Unified archival broadsheet newsprint fiber + micro-halftone tooth
            out_im = apply_paper_grain_to_rgba(im, tile, strength=cfg["grain_strength"], seed=seed)
            # 2. Faceted scissor-cut paper border (`outer`) vs shadow-only collage (`interior`)
            if kind in cfg:
                rim_px, facet_step, sh_off, sh_a, keep_sz = cfg[kind]
                use_interior = (edge_mode == "interior") or (edge_mode == "auto" and kind == "nose")
                if use_interior or rim_px <= 0:
                    out_im = add_interior_shadow_only(out_im, shadow_offset=sh_off, shadow_alpha=sh_a)
                else:
                    eff_rim = rim_px if rim_px > 0 else 2
                    out_im = add_faceted_scissor_cutout(
                        out_im, tile, rim_px=eff_rim, facet_step=facet_step,
                        shadow_offset=sh_off, shadow_alpha=sh_a, preserve_size=keep_sz, seed=seed,
                    )

        out_path = ASSETS_DIR / name
        total_bytes += save_optimized_webp(out_im, out_path)
        count += 1

    print(f"Applied Broadsheet Finish profile={profile_name!r} edge={edge_mode!r} to {count} assets ({total_bytes / 1024:.1f} KB total)")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--profile", choices=list(PROFILES.keys()), default="subtle")
    ap.add_argument("--edge", choices=["auto", "outer", "interior"], default="auto")
    ap.add_argument("--masters-dir", type=Path, default=DEFAULT_MASTERS_DIR)
    ap.add_argument(
        "--optimize-existing",
        action="store_true",
        help="Re-encode existing assets/*.webp at lossless-look tiered quality (preserving exact canvas sizes)",
    )
    args = ap.parse_args()
    if args.optimize_existing:
        count, before_b, after_b = optimize_existing_assets()
        saved = before_b - after_b
        print(
            f"Optimized {count} shipping WebPs (exact canvas sizes preserved): "
            f"{before_b:,} B -> {after_b:,} B (saved {saved:,} B / {saved / 1024:.1f} KB)"
        )
        return
    process_all(args.profile, args.masters_dir, edge_mode=args.edge)


if __name__ == "__main__":
    main()

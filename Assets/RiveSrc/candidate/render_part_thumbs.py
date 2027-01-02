#!/usr/bin/env python3
"""Deterministic live-Metal Wardrobe PartThumbs generator for hybrid/composite Rive wearables.

Renders each hybrid sub-rig artboard directly through the Rive CLI (Metal GPU) so vector gag
overlays (hypno spirals, YES/NO pinwheel blades, brass monocle chains, cuckoo clockwork, etc.)
stay 100% faithful to the live avatar rig and never drift from static WebP exports.

Usage:
  python3 Assets/RiveSrc/candidate/render_part_thumbs.py --items flip_flop_pinwheel,hypno_specs
  python3 Assets/RiveSrc/candidate/render_part_thumbs.py --all
  python3 Assets/RiveSrc/candidate/render_part_thumbs.py --all --out-dir /tmp/thumb_preview
"""
from __future__ import annotations

import argparse
from collections import deque
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
import sys
import tempfile
from PIL import Image, ImageFilter, ImageOps

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[2]
DEFAULT_OUT_DIR = REPO_ROOT / "Packages/GameUI/Sources/GameUI/Resources/PartThumbs"
CREAM_RIM = (245, 238, 223)

# Live sub-rig items: id -> (output_filename, artboard_name, advance, interior_bg_seeds_norm, mirror_h)
SUBRIG_THUMBS: dict[str, tuple[str, str, str, list[tuple[float, float]], bool]] = {
    "flip_flop_pinwheel": ("thumb_lapel_flip_flop_pinwheel.png", "FlipFlopPinwheelProto", "0.1s", [], False),
    "hypno_specs": ("thumb_glasses_hypno_specs.png", "HypnoSpecsProto", "0.1s", [(0.48, 0.52), (0.46, 0.36)], False),
    "chain_monocle": ("thumb_glasses_chain_monocle.png", "ChainMonocleProto", "0.1s", [(0.62, 0.68)], False),
    "ransom_bowler": ("thumb_hat_ransom_bowler.png", "RansomBowlerProto", "0.1s", [], False),
    "cuckoo_stovepipe": ("thumb_hat_cuckoo_stovepipe.png", "CuckooStovepipeProto", "0.1s", [], False),
    "marionette_crossbar": ("thumb_hat_marionette_crossbar.png", "MarionetteCrossbarProto", "0.1s", [], False),
    "pork_barrel": ("thumb_outfit_pork_barrel.png", "PorkBarrelProto", "0.1s", [(0.48, 0.22)], False),
    "sandwich_board": ("thumb_outfit_sandwich_board.png", "SandwichBoardProto", "0.1s", [], False),
    "bank_vault_chest": ("thumb_outfit_bank_vault_chest.png", "BankVaultChestProto", "0.1s", [], False),
    "accordion_boxing_arm": ("thumb_arms_accordion_boxing_arm.png", "AccordionBoxingArmProto", "0.1s", [], False),
    "penny_farthing_legs": ("thumb_legs_penny_farthing_legs.png", "PennyFarthingProto", "0.1s", [(0.50, 0.62)], False),
    "pogo_spring_legs": ("thumb_legs_pogo_spring_legs.png", "PogoSpringProto", "0.1s", [], False),
    "circus_stilts": ("thumb_legs_circus_stilts.png", "CircusStiltsProto", "0.1s", [], False),
}


def _key_dark_bg(im: Image.Image, norm_seeds: list[tuple[float, float]]) -> Image.Image:
    rgba = im.convert("RGBA")
    bg_rgb = rgba.getpixel((2, 2))[:3]
    w, h = rgba.size
    px = rgba.load()
    vis = [[False] * w for _ in range(h)]
    q: deque[tuple[int, int]] = deque()

    def is_bg(x: int, y: int) -> bool:
        r, g, b, _ = px[x, y]
        return abs(r - bg_rgb[0]) <= 12 and abs(g - bg_rgb[1]) <= 12 and abs(b - bg_rgb[2]) <= 12

    for x in range(w):
        for y in (0, h - 1):
            if not vis[y][x] and is_bg(x, y):
                vis[y][x] = True
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            if not vis[y][x] and is_bg(x, y):
                vis[y][x] = True
                q.append((x, y))
    for nx_f, ny_f in norm_seeds:
        sx, sy = int(w * nx_f), int(h * ny_f)
        if 0 <= sx < w and 0 <= sy < h and not vis[sy][sx] and is_bg(sx, sy):
            vis[sy][sx] = True
            q.append((sx, sy))
    while q:
        cx, cy = q.popleft()
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h and not vis[ny][nx] and is_bg(nx, ny):
                vis[ny][nx] = True
                q.append((nx, ny))
    out = rgba.copy()
    opx = out.load()
    for y in range(h):
        for x in range(w):
            if vis[y][x]:
                opx[x, y] = (0, 0, 0, 0)
    return out


def _compose_thumb(im: Image.Image, target_px: int = 120, margin: int = 5) -> Image.Image:
    bb = im.getbbox()
    if bb:
        im = im.crop(bb)
    im = im.copy()
    im.thumbnail((target_px - 2 * margin, target_px - 2 * margin), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (target_px, target_px), (0, 0, 0, 0))
    ox = (target_px - im.width) // 2
    oy = (target_px - im.height) // 2
    sh_a = im.getchannel("A").filter(ImageFilter.GaussianBlur(2.0)).point(lambda v: int(v * 0.28))
    sh = Image.new("RGBA", im.size, (26, 20, 14, 0))
    sh.putalpha(sh_a)
    canvas.alpha_composite(sh, (ox + 1, oy + 2))
    canvas.alpha_composite(im, (ox, oy))
    return canvas


def _save_png_budget(im: Image.Image, dst: Path, max_bytes: int) -> int:
    dst.parent.mkdir(parents=True, exist_ok=True)
    im.save(dst, "PNG", optimize=True)
    sz = dst.stat().st_size
    if sz > max_bytes:
        q = im.quantize(colors=256, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.FLOYDSTEINBERG)
        q.save(dst, "PNG", optimize=True)
        sz = dst.stat().st_size
    return sz


def _render_powdered_wig(out_dir: Path, max_bytes: int) -> tuple[str, int]:
    assets = SCRIPT_DIR / "assets"
    wig_f = Image.open(assets / "pass1_powdered_wig_front.webp").convert("RGBA")
    wig_b = Image.open(assets / "pass1_powdered_wig_back.webp").convert("RGBA")
    comp = Image.new("RGBA", (240, 240), (0, 0, 0, 0))
    wb_s = wig_b.resize((int(wig_b.width * 0.84), int(wig_b.height * 0.84)), Image.Resampling.LANCZOS)
    comp.alpha_composite(wb_s, (112, 92))
    comp.alpha_composite(wig_f, (20, 28))
    comp = ImageOps.mirror(comp)
    thumb = _compose_thumb(comp, 120, margin=6)
    dst = out_dir / "thumb_hair_powdered_wig.png"
    return dst.name, _save_png_budget(thumb, dst, max_bytes)


def main() -> int:
    all_keys = sorted([*SUBRIG_THUMBS.keys(), "powdered_wig"])
    ap = argparse.ArgumentParser(description="Render live-Metal Wardrobe PartThumbs from candidate rig.")
    ap.add_argument("--items", type=str, default="", help=f"Comma-separated subset from: {', '.join(all_keys)}")
    ap.add_argument("--all", action="store_true", help="Render every supported hybrid/composite PartThumb")
    ap.add_argument("--out-dir", type=Path, default=DEFAULT_OUT_DIR)
    ap.add_argument("--workers", type=int, default=6)
    ap.add_argument("--max-bytes", type=int, default=25_000)
    args = ap.parse_args()

    if args.all:
        selected = all_keys
    elif args.items.strip():
        selected = [s.strip() for s in args.items.split(",") if s.strip()]
        unknown = [s for s in selected if s not in all_keys]
        if unknown:
            print(f"Unknown item(s): {unknown}. Valid: {all_keys}", file=sys.stderr)
            return 2
    else:
        ap.error("Specify --items <id,...> or --all")

    results: list[tuple[str, int]] = []
    with tempfile.TemporaryDirectory(prefix="sp_part_thumbs_") as td:
        tmp = Path(td)

        def run_one(key: str) -> tuple[str, int]:
            if key == "powdered_wig":
                return _render_powdered_wig(args.out_dir, args.max_bytes)
            fname, artboard, adv, seeds, mirror_h = SUBRIG_THUMBS[key]
            raw_p = tmp / f"{key}.png"
            cmd = [
                "rive", str(SCRIPT_DIR), f"--screenshot={raw_p}",
                f"--artboard={artboard}", f"--advance={adv}",
                "--data=pose=idle", "--data=reduceMotion=true",
            ]
            res = subprocess.run(cmd, capture_output=True, text=True)
            if res.returncode != 0:
                raise RuntimeError(f"rive failed for {artboard}: {res.stderr.strip() or res.stdout.strip()}")
            cut = _key_dark_bg(Image.open(raw_p), seeds)
            if mirror_h:
                cut = ImageOps.mirror(cut)
            thumb = _compose_thumb(cut, 120, margin=5)
            dst = args.out_dir / fname
            return dst.name, _save_png_budget(thumb, dst, args.max_bytes)

        with ThreadPoolExecutor(max_workers=max(1, args.workers)) as ex:
            results = list(ex.map(run_one, selected))

    over = []
    for fname, sz in results:
        status = "OK" if sz <= args.max_bytes else "OVER"
        print(f"  [{status}] {fname}: {sz:,} B (cap {args.max_bytes:,} B)")
        if sz > args.max_bytes:
            over.append((fname, sz))
    return 1 if over else 0


if __name__ == "__main__":
    sys.exit(main())

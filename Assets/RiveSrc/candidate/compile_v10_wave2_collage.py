#!/usr/bin/env python3
"""v10 Wave 2 — Broadsheet Collage, Ransom-Note FX, Full Material Masks & Wave 2 Sub-Rig Prototypes.

Runs deterministically at the end of `build_modular_rig.py` (100% idempotent, strictly §5,
zero GameCore / GameWire / Server changes):
  1. Dynamic Cutout Paper-Flex Shadow (`V10PaperFlexShadowLayer`):
     Subtle diagonal cardstock cast-shadow planes behind `HeadBreath` & `TorsoPivot` that shift
     and soften when limbs/heads swing wide on `shocked`, `victorious`, `deadlock`, and `dancing`
     (with crisp settled state at `0.0000%` drift under `reduceMotion == true`).
  2. 1920s Newspaper & "Riddler"-Style Ransom-Note Collage FX (upgrades `CartoonFXComponent`):
     Mismatched letterpress/woodblock cutout glyphs (`?`, `!`, `‽`, `$`, `%`, `"FLIP!"`, `"SCOOP!"`,
     `"EXTRA!"`, torn ballot slips) clipped from yellowed newsprint with jagged scissor borders
     and drop shadows — spiraling on `pose_speaking`, swirling `? ! ‽` riddle-collage burst on
     `deadlock` / `convictionClash`, peeling torn ballots + `"FLIP!"`/`"SCOOP!"` on `flipFlopWince`,
     and bold `"EXTRA!"` broadsheet bursts on `pollSweepWin`.
  3. Full Material-Protected `SlotTint` Rollout across ALL remaining Hats (12), Glasses (4 —
     frame-only hollow strokes leaving glossy/ivory lenses & tassels 100% untouched!), Lapels (7) +
     Ascot stickpin, Hair (`slicked_part` protecting its tucked pocket comb!), and Legs (`spats`,
     `talons`, `pistons` bone-skinned vertex clamps protecting ivory spats, talons & brass pistons).
  4. 7 Wave 2 Collage / Riddler Nested Sub-Rig Prototypes (`isComponent="true"`, bound directly to
     `LooneyFaceVM`, ready for 1-line mounting in the coordinated Wave 2 Catalog PR, all proven at
     `0.0000%` Reduce Motion drift):
       - `RansomBowlerProto`      (Hat: Ransom-Note `?` Collage Bowler/Topper)
       - `SandwichBoardProto`     (Outfit: "VOTE FOR ME!" Broadsheet Sandwich-Board)
       - `PorkBarrelProto`        (Outfit: Tammany Barrel-of-Pork Outfit)
       - `FlipFlopPinwheelProto`  (Lapel: Spinning `YES` / `NO` Flip-Flop Lapel Pinwheel)
       - `PinocchioNoseProto`     (Nose: Pinocchio Lie-Meter Telescoping Nose)
       - `ChainMonocleProto`      (Glasses: Pop-Off Chain Monocle)
       - `HypnoSpecsProto`        (Glasses: Hypno-Swirl Campaign Spectacles)
"""

from __future__ import annotations

import math
import xml.etree.ElementTree as ET

from compile_v10_living_marionette import _make_component_artboard, _wire_fx_sm
from compile_vector_face_v9 import (
    make_brass_brad,
    make_clipped_paper_grain,
    make_ellipse_shape,
    make_poly_shape,
    make_rect_shape,
)


def _reverse_visual_children(node: ET.Element) -> None:
    """Reverses BACK->FRONT authored visual children into Rive's FRONT->BACK draw order,
    while preserving `make_brass_brad` nodes (already authored FRONT->BACK)."""
    if any(ch.get("name", "").endswith("_SpecPin") for ch in node):
        return
    children = list(node)
    visual = [c for c in children if c.tag in ("Node", "Shape", "NestedArtboard", "Image")]
    other = [c for c in children if c.tag not in ("Node", "Shape", "NestedArtboard", "Image")]
    for c in visual:
        if c.tag == "Node":
            _reverse_visual_children(c)
    for c in children:
        node.remove(c)
    for c in reversed(visual):
        node.append(c)
    for c in other:
        node.append(c)

# Archival 1920s Front-Page Broadsheet & Ransom-Note Palette
INK = "FF1C1612"
INK_SOFT = "FF40362E"
PAPER_RIM = "FFFAF4E4"
PAPER_CREAM = "FFF4EBD2"
NEWSPRINT_A = "FFF5E8C6"
NEWSPRINT_B = "FFEBD6AC"
NEWSPRINT_C = "FFE4CBA0"
NEWSPRINT_D = "FFF2E4C4"
SCRAP_EDGE = "FF2B221B"
SHADOW_CAST = "8C1A140F"
SHADOW_FLEX = "641B140E"
VERMILION = "FFC2362A"
PRUSSIAN = "FF2B4D7A"
EMERALD = "FF2E6B58"
BRASS = "FFC8983E"
BRASS_HI = "FFF2D586"
BRASS_DARK = "FF7A5319"
WOOD_MID = "FF9C693B"
WOOD_DARK = "FF6E4724"
WOOD_HI = "FFC28E58"
IRON = "FF383430"
GLASS_TINT = "66D4EBF2"
TORT_FRAME = "FF54341C"


V10_W2_PROTO_ARTBOARDS = {
    "RansomBowlerProto",
    "RansomBowlerProtoComponent",
    "SandwichBoardProto",
    "SandwichBoardProtoComponent",
    "PorkBarrelProto",
    "PorkBarrelProtoComponent",
    "FlipFlopPinwheelProto",
    "FlipFlopPinwheelProtoComponent",
    "PinocchioNoseProto",
    "PinocchioNoseProtoComponent",
    "ChainMonocleProto",
    "ChainMonocleProtoComponent",
    "HypnoSpecsProto",
    "HypnoSpecsProtoComponent",
}

V10_W2_MOUNT_NODES = {
    "V10PaperFlexShadow_Head",
    "V10PaperFlexShadow_Torso",
    "V10RansomFXOverlay",
    "PressCardMirroredPatch",
    "GazetteExtraTextFace",
}

# Restored on strip_v10_wave2_blocks so double-compile is 100% byte-identical!
LEGACY_ACCENT_OPACITY_OVERRIDES: dict[str, str] = {
    "HatTint_top_hat": "0.86",
    "HatTint_bowler": "0.86",
    "HatTint_homburg": "0.86",
    "HatTint_straw_boater": "0.00",
    "HatTint_opera_plume": "0.00",
    "HatTint_gilded_fez": "0.00",
    "HatTint_giant_head_bow": "0.00",
    "HatTint_feather_fascinator": "0.00",
    "HairTint_slicked_part": "0.00",
    "GlassesTint_cat_eye": "0.00",
    "LapelTint_carnation": "0.00",
    "LapelTint_crescent_moon": "0.00",
    "LapelTint_gilded_gavel": "0.00",
    "LapelTint_campaign_rosette": "0.00",
    "NeckTint_pleated_ascot": "0.00",
    "NeckTint_velvet_bow": "0.00",
    "NeckTint_satin_scarf": "0.00",
}


def strip_v10_wave2_blocks(root: ET.Element, candidate_ab: ET.Element, find_parent) -> None:
    """Cleanly strips all v10 Wave 2 generated elements for 100% byte-identical double-compile."""
    for child in list(root):
        if child.tag in ("Artboard", "ComponentAsset") and child.get("name", "") in V10_W2_PROTO_ARTBOARDS:
            root.remove(child)
    for nd in [el for el in candidate_ab.iter("Node") if el.get("name", "") in V10_W2_MOUNT_NODES]:
        find_parent(candidate_ab, nd).remove(nd)
    for sh in [el for el in candidate_ab.iter("Shape") if el.get("name", "").startswith("V10W2_MatMask_")]:
        find_parent(candidate_ab, sh).remove(sh)
    # Restore legacy accent shape opacity attribute if present
    for sh in candidate_ab.iter("Shape"):
        if sh.get("name", "") in LEGACY_ACCENT_OPACITY_OVERRIDES and "opacity" in sh.attrib:
            del sh.attrib["opacity"]


# =============================================================================
# SHARED VECTOR LETTERPRESS & RANSOM-NOTE CUTOUT GLYPH BUILDERS
# =============================================================================

def _jagged_rect_pts(hw: float, hh: float, seed: int = 0) -> list[tuple[float, float]]:
    """Deterministic 8-vertex hand-snipped jagged newspaper scrap rectangle (crisp & lightweight)."""
    d1 = 1.8 if (seed % 2 == 0) else -1.5
    d2 = -1.6 if (seed % 3 == 0) else 1.8
    return [
        (-hw - d1 * 0.5, -hh + d2 * 0.4),
        (hw * 0.05, -hh - d1 * 0.7),
        (hw + d2 * 0.5, -hh - d1 * 0.4),
        (hw + d1 * 0.6, hh * 0.12),
        (hw - d2 * 0.4, hh + d1 * 0.5),
        (-hw * 0.08, hh + d2 * 0.6),
        (-hw - d1 * 0.4, hh - d2 * 0.4),
        (-hw - d2 * 0.5, -hh * 0.12),
    ]


def _draw_woodblock_glyph(parent: ET.Element, prefix: str, glyph: str, col: str, ids, scale: float = 1.0) -> None:
    """Draws crisp 1920s letterpress woodblock symbols (`?`, `!`, `‽`, `$`, `%`) centered at (0, 0).
    Authoring order: BACK -> FRONT (caller runs `_reverse_visual_children` on container node)."""
    s = scale

    def sp(pts: list[tuple[float, float]]) -> list[tuple[float, float]]:
        return [(px * s, py * s) for (px, py) in pts]

    if glyph == "?":
        # Bold serif question mark hook + diamond dot
        make_poly_shape(
            parent, f"{prefix}_QHook",
            sp([
                (-7.5, -8.0), (-5.5, -13.0), (1.0, -14.5), (7.5, -12.0), (9.0, -6.5),
                (6.5, -1.5), (2.2, 1.5), (2.0, 5.2), (-2.2, 5.2), (-2.2, 0.2),
                (2.8, -3.5), (3.8, -7.2), (1.0, -9.8), (-2.5, -9.2), (-3.6, -6.2),
            ]),
            ids, corner_radius=0.8 * s, fill=col, stroke=INK, stroke_w=1.0 * s,
        )
        make_poly_shape(
            parent, f"{prefix}_QDot",
            sp([(-2.8, 8.2), (2.6, 8.2), (2.8, 13.6), (-2.6, 13.6)]),
            ids, fill=col, stroke=INK, stroke_w=1.0 * s,
        )
    elif glyph == "!":
        make_poly_shape(
            parent, f"{prefix}_EBar",
            sp([(-3.8, -14.2), (3.8, -14.2), (2.2, 5.0), (-2.2, 5.0)]),
            ids, fill=col, stroke=INK, stroke_w=1.0 * s,
        )
        make_poly_shape(
            parent, f"{prefix}_EDot",
            sp([(-2.8, 8.2), (2.8, 8.2), (2.8, 13.8), (-2.8, 13.8)]),
            ids, fill=col, stroke=INK, stroke_w=1.0 * s,
        )
    elif glyph == "‽":
        # Authentic Riddler-satire woodblock interrobang: question hook intertwined around `!` spine!
        make_poly_shape(
            parent, f"{prefix}_IQHook",
            sp([
                (-8.0, -7.5), (-6.0, -13.2), (1.2, -14.6), (8.2, -11.8), (9.5, -6.0),
                (6.8, -0.8), (2.2, 2.2), (2.0, 5.4), (-2.0, 5.4), (-1.8, 0.4),
                (3.4, -3.2), (4.4, -7.0), (1.2, -10.0), (-2.8, -9.2), (-3.8, -6.0),
            ]),
            ids, corner_radius=0.8 * s, fill=col, stroke=INK, stroke_w=1.0 * s,
        )
        make_poly_shape(
            parent, f"{prefix}_IEBar",
            sp([(-2.4, -14.2), (2.4, -14.2), (1.5, 5.2), (-1.5, 5.2)]),
            ids, fill=VERMILION if col != VERMILION else INK, stroke=INK, stroke_w=0.9 * s,
        )
        make_poly_shape(
            parent, f"{prefix}_IDot",
            sp([(-2.9, 8.4), (2.9, 8.4), (2.9, 14.0), (-2.9, 14.0)]),
            ids, fill=col, stroke=INK, stroke_w=1.0 * s,
        )
    elif glyph == "$":
        make_poly_shape(
            parent, f"{prefix}_SBar",
            sp([(-1.6, -15.2), (1.6, -15.2), (1.6, 15.2), (-1.6, 15.2)]),
            ids, fill=col, stroke=INK, stroke_w=0.8 * s,
        )
        make_poly_shape(
            parent, f"{prefix}_SCurve",
            sp([(6.8, -8.5), (1.2, -11.5), (-5.8, -9.8), (-6.8, -4.5), (-2.0, -0.5), (4.8, 1.5), (7.2, 6.2), (4.0, 10.8), (-3.0, 11.4), (-7.2, 8.2)]),
            ids, closed=False, stroke=col, stroke_w=3.6 * s,
        )
    elif glyph == "%":
        make_poly_shape(
            parent, f"{prefix}_PSlash",
            sp([(6.5, -13.5), (9.5, -11.5), (-6.5, 13.5), (-9.5, 11.5)]),
            ids, fill=col, stroke=INK, stroke_w=0.9 * s,
        )
        make_ellipse_shape(parent, f"{prefix}_PTop", 9.0 * s, 9.0 * s, ids, x=-5.8 * s, y=-8.2 * s, fill=PAPER_CREAM, stroke=col, stroke_w=2.8 * s)
        make_ellipse_shape(parent, f"{prefix}_PBot", 9.0 * s, 9.0 * s, ids, x=5.8 * s, y=8.2 * s, fill=PAPER_CREAM, stroke=col, stroke_w=2.8 * s)


def _draw_mini_word(parent: ET.Element, prefix: str, word: str, x0: float, y0: float, letter_w: float, letter_h: float, col: str, ids, stroke_w: float = 2.0) -> None:
    """Draws bold geometric 1920s woodblock uppercase headlines (`FLIP!`, `SCOOP!`, `EXTRA!`, `VOTE`, `PORK`, `YES`, `NO`)."""
    glyphs: dict[str, list[list[tuple[float, float]]]] = {
        "F": [[(0, 1), (0, 0), (1, 0)], [(0, 0.48), (0.78, 0.48)]],
        "L": [[(0, 0), (0, 1), (0.95, 1)]],
        "I": [[(0.5, 0), (0.5, 1)], [(0.15, 0), (0.85, 0)], [(0.15, 1), (0.85, 1)]],
        "P": [[(0, 1), (0, 0), (0.85, 0), (0.95, 0.25), (0.82, 0.52), (0, 0.52)]],
        "S": [[(0.95, 0.14), (0.65, 0), (0.15, 0.08), (0.08, 0.34), (0.88, 0.58), (0.92, 0.88), (0.50, 1), (0.05, 0.86)]],
        "C": [[(0.92, 0.16), (0.62, 0), (0.16, 0.14), (0.05, 0.50), (0.16, 0.86), (0.62, 1), (0.92, 0.84)]],
        "O": [[(0.50, 0), (0.92, 0.20), (0.95, 0.50), (0.92, 0.80), (0.50, 1), (0.08, 0.80), (0.05, 0.50), (0.08, 0.20), (0.50, 0)]],
        "E": [[(0.92, 0), (0, 0), (0, 1), (0.95, 1)], [(0, 0.48), (0.75, 0.48)]],
        "X": [[(0.05, 0), (0.95, 1)], [(0.95, 0), (0.05, 1)]],
        "T": [[(0, 0), (1, 0)], [(0.50, 0), (0.50, 1)]],
        "R": [[(0, 1), (0, 0), (0.82, 0), (0.92, 0.26), (0.76, 0.50), (0, 0.50)], [(0.46, 0.50), (0.95, 1)]],
        "A": [[(0.05, 1), (0.50, 0), (0.95, 1)], [(0.22, 0.64), (0.78, 0.64)]],
        "V": [[(0.05, 0), (0.50, 1), (0.95, 0)]],
        "M": [[(0.05, 1), (0.05, 0), (0.50, 0.56), (0.95, 0), (0.95, 1)]],
        "K": [[(0.05, 0), (0.05, 1)], [(0.92, 0), (0.08, 0.52), (0.95, 1)]],
        "Y": [[(0.05, 0), (0.50, 0.48), (0.95, 0)], [(0.50, 0.48), (0.50, 1)]],
        "N": [[(0.08, 1), (0.08, 0), (0.92, 1), (0.92, 0)]],
        "1": [[(0.25, 0.20), (0.54, 0), (0.54, 1)], [(0.20, 1), (0.86, 1)]],
        "0": [[(0.50, 0), (0.88, 0.20), (0.88, 0.80), (0.50, 1), (0.12, 0.80), (0.12, 0.20), (0.50, 0)]],
        "%": [[(0.90, 0.04), (0.10, 0.96)], [(0.16, 0.14), (0.36, 0.14), (0.36, 0.34), (0.16, 0.34), (0.16, 0.14)], [(0.64, 0.66), (0.84, 0.66), (0.84, 0.86), (0.64, 0.86), (0.64, 0.66)]],
        "!": [[(0.50, 0), (0.50, 0.66)], [(0.50, 0.88), (0.50, 0.98)]],
        " ": [],
    }
    step = letter_w * 1.24
    total_w = len(word) * step - letter_w * 0.24
    start_x = x0 - total_w * 0.5
    top_y = y0 - letter_h * 0.5
    for idx_ch, ch in enumerate(word):
        strokes = glyphs.get(ch, [])
        lx = start_x + idx_ch * step
        for idx_st, st_pts in enumerate(strokes):
            pts = [(lx + px * letter_w, top_y + py * letter_h) for (px, py) in st_pts]
            make_poly_shape(parent, f"{prefix}_{idx_ch}_{idx_st}", pts, ids, closed=False, stroke=col, stroke_w=stroke_w)


def _make_ransom_scrap_node(
    parent: ET.Element,
    name: str,
    glyph: str,
    *,
    x: float,
    y: float,
    rotation: float,
    scale: float,
    paper_col: str,
    glyph_col: str,
    ids,
    seed: int = 0,
    hw: float = 19.0,
    hh: float = 22.0,
    ribbon_word: str | None = None,
    ballot: bool = False,
    reverse_ink: bool = False,
) -> tuple[ET.Element, str]:
    """Creates a tactile 1920s ransom-note cutout tile scaled for 220pt mobile readability on bright
    Fine Cotton Broadsheet AND dark stages, with an inner `TextFace` child node so
    `V10RansomUnmirrorLayer` counter-flips `scaleX = -1` when `mirrored == true`!"""
    nd = ET.SubElement(
        parent,
        "Node",
        {"x": f"{x:.1f}", "y": f"{y:.1f}", "rotation": f"{rotation:.3f}", "scaleX": f"{scale:.3f}", "scaleY": f"{scale:.3f}", "name": name, "id": ids.next()},
    )
    face_nd = ET.SubElement(nd, "Node", {"scaleX": "1.0", "scaleY": "1.0", "name": f"{name}_Face", "id": ids.next()})
    face_id = face_nd.get("id")
    assert face_id
    outer = _jagged_rect_pts(hw, hh, seed=seed)
    # Author BACK -> FRONT then reverse! Bold dark-ink scissor border + crisp cast shadow for bright paper stages!
    make_poly_shape(face_nd, f"{name}_Shd", outer, ids, x=3.8, y=4.6, fill=SHADOW_CAST, stroke=None)
    rim = [(px * 1.14, py * 1.14) for (px, py) in outer]
    make_poly_shape(face_nd, f"{name}_Rim", rim, ids, fill=PAPER_RIM, stroke=INK, stroke_w=2.4)
    tile_fill = INK if reverse_ink else paper_col
    make_poly_shape(face_nd, f"{name}_Paper", outer, ids, fill=tile_fill, stroke=INK, stroke_w=2.2)
    # Mismatched broadsheet woodblock border rules
    if not reverse_ink:
        for row_i, ry in enumerate((-hh * 0.44, hh * 0.44)):
            make_poly_shape(face_nd, f"{name}_Rule{row_i}", [(-hw * 0.72, ry), (hw * 0.72, ry)], ids, closed=False, stroke=INK_SOFT, stroke_w=1.0, opacity=0.38)
    else:
        make_rect_shape(face_nd, f"{name}_RevFrame", hw * 1.70, hh * 1.68, ids, x=0.0, y=0.0, fill=None, stroke=BRASS_HI, stroke_w=1.15)
    if ballot:
        make_rect_shape(face_nd, f"{name}_Box", 13.0, 13.0, ids, x=-hw * 0.34, y=-1.0, fill=PAPER_CREAM, stroke=INK, stroke_w=2.0)
        if seed % 2 == 0:
            make_poly_shape(face_nd, f"{name}_X1", [(-hw * 0.34 - 4.6, -5.8), (-hw * 0.34 + 4.8, 3.2)], ids, closed=False, stroke=VERMILION, stroke_w=2.8)
            make_poly_shape(face_nd, f"{name}_X2", [(-hw * 0.34 + 4.8, -5.8), (-hw * 0.34 - 4.6, 3.2)], ids, closed=False, stroke=VERMILION, stroke_w=2.8)
        for bi, by in enumerate((-6.8, -0.5, 5.8)):
            make_rect_shape(face_nd, f"{name}_BLine{bi}", hw * 0.74, 2.5, ids, x=hw * 0.28, y=by, fill=INK)
        make_rect_shape(face_nd, f"{name}_BHead", hw * 1.54, 4.8, ids, x=0.0, y=-hh * 0.62, fill=PRUSSIAN if seed % 2 == 0 else VERMILION)
    elif ribbon_word:
        make_rect_shape(face_nd, f"{name}_BannerBar", hw * 1.88, hh * 1.48, ids, x=0.0, y=0.0, fill=glyph_col, stroke=INK, stroke_w=2.0)
        _draw_mini_word(face_nd, f"{name}_Txt", ribbon_word, 0.0, 0.0, letter_w=8.4, letter_h=13.2, col=PAPER_RIM, ids=ids, stroke_w=2.8)
    else:
        _draw_woodblock_glyph(face_nd, f"{name}_Glyph", glyph, glyph_col, ids, scale=1.12)
    _reverse_visual_children(face_nd)
    return nd, face_id


# =============================================================================
# 1. DYNAMIC CUTOUT PAPER-FLEX SHADOW LAYER (`V10PaperFlexShadowLayer`)
# =============================================================================

def _build_paper_flex_shadow_layer(
    candidate_ab: ET.Element,
    cand_vm_id: str,
    cand_pose_prop: str,
    cand_rm_prop: str,
    pose_value_ids: dict[str, str],
    ids,
    find_by_name,
    make_transition,
    make_vm_cond,
    add_double_track,
) -> None:
    """Adds subtle cardstock paper-flex drop-shadow planes behind `HeadBreath` & `TorsoPivot`
    that offset diagonally on wide `shocked` / `victorious` / `deadlock` / `dancing` swings!"""
    head_breath = find_by_name(candidate_ab, "Node", "HeadBreath")
    torso_pivot = find_by_name(candidate_ab, "Node", "TorsoPivot")

    head_shd = ET.Element(
        "Node",
        {"x": "5.0", "y": "7.0", "scaleX": "1.0", "scaleY": "1.0", "opacity": "0.18", "name": "V10PaperFlexShadow_Head", "id": ids.next()},
    )
    make_ellipse_shape(head_shd, "HeadFlexShdBlob", 132.0, 146.0, ids, x=-4.0, y=-18.0, fill=SHADOW_FLEX, stroke=None)
    # Append at END of HeadBreath so it renders cleanly BEHIND dome, ears & hair!
    head_breath.append(head_shd)

    torso_shd = ET.Element(
        "Node",
        {"x": "6.0", "y": "8.0", "scaleX": "1.0", "scaleY": "1.0", "opacity": "0.16", "name": "V10PaperFlexShadow_Torso", "id": ids.next()},
    )
    make_ellipse_shape(torso_shd, "TorsoFlexShdBlob", 162.0, 206.0, ids, x=0.0, y=-34.0, fill=SHADOW_FLEX, stroke=None)
    torso_pivot.append(torso_shd)

    hs_id, ts_id = head_shd.get("id"), torso_shd.get("id")
    assert hs_id and ts_id

    sm = candidate_ab.find("StateMachine")
    assert sm is not None
    pflex_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "V10PaperFlexShadowLayer", "id": ids.next()})
    pf_entry = ET.SubElement(pflex_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    pf_any = ET.SubElement(pflex_layer, "AnyState", {"x": "0", "y": "-160", "id": ids.next()})
    ET.SubElement(pflex_layer, "ExitState", {"x": "780", "y": "-160", "id": ids.next()})

    def make_pf(name: str, dur: int, loop: str, hx: list, hy: list, hop: list, tx: list, ty: list, top: list) -> ET.Element:
        a = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": str(dur), "loopValue": loop, "name": name, "id": ids.next()})
        add_double_track(a, hs_id, 13, hx, ids)
        add_double_track(a, hs_id, 14, hy, ids)
        add_double_track(a, hs_id, 18, hop, ids)
        add_double_track(a, ts_id, 13, tx, ids)
        add_double_track(a, ts_id, 14, ty, ids)
        add_double_track(a, ts_id, 18, top, ids)
        return a

    pf_rest = make_pf(
        "v10_pflex_rest", 6, "oneShot",
        [(0, 5.5, "hold", None)], [(0, 7.0, "hold", None)], [(0, 0.24, "hold", None)],
        [(0, 6.5, "hold", None)], [(0, 8.0, "hold", None)], [(0, 0.22, "hold", None)],
    )
    # Shocked recoil: sharp 12-15 fps stepped diagonal paper-flex cast shadow pull-off (crisp on bright paper!)
    pf_shock = make_pf(
        "v10_pflex_shocked", 48, "loop",
        [(0, 17.5, "hold", None), (6, 17.5, "cubic", (0.05, 0, 0.15, 1)), (24, 12.0, "cubic", (0.2, 0, 0.4, 1)), (48, 17.5, "linear", None)],
        [(0, 19.0, "hold", None), (6, 19.0, "cubic", (0.05, 0, 0.15, 1)), (24, 13.5, "cubic", (0.2, 0, 0.4, 1)), (48, 19.0, "linear", None)],
        [(0, 0.44, "hold", None)],
        [(0, 15.5, "hold", None), (6, 15.5, "cubic", (0.05, 0, 0.15, 1)), (24, 11.0, "cubic", (0.2, 0, 0.4, 1)), (48, 15.5, "linear", None)],
        [(0, 17.0, "hold", None)], [(0, 0.40, "hold", None)],
    )
    # Victorious / dancing swing: lively diagonal shadow lift off the toy-theater flat!
    pf_swing = make_pf(
        "v10_pflex_swing", 48, "loop",
        [(0, 14.0, "cubic", (0.08, 0, 0.20, 1)), (24, 7.0, "cubic", (0.08, 0, 0.20, 1)), (48, 14.0, "linear", None)],
        [(0, 16.5, "cubic", (0.08, 0, 0.20, 1)), (24, 9.5, "cubic", (0.08, 0, 0.20, 1)), (48, 16.5, "linear", None)],
        [(0, 0.38, "hold", None)],
        [(0, 13.0, "cubic", (0.08, 0, 0.20, 1)), (24, 7.5, "cubic", (0.08, 0, 0.20, 1)), (48, 13.0, "linear", None)],
        [(0, 15.0, "cubic", (0.08, 0, 0.20, 1)), (24, 10.0, "cubic", (0.08, 0, 0.20, 1)), (48, 15.0, "linear", None)],
        [(0, 0.34, "hold", None)],
    )

    st_pf_r = ET.SubElement(pflex_layer, "AnimationState", {"x": "180", "y": "0", "animationId": pf_rest.get("id"), "id": ids.next()})
    st_pf_sh = ET.SubElement(pflex_layer, "AnimationState", {"x": "420", "y": "0", "animationId": pf_shock.get("id"), "id": ids.next()})
    st_pf_sw = ET.SubElement(pflex_layer, "AnimationState", {"x": "660", "y": "0", "animationId": pf_swing.get("id"), "id": ids.next()})
    make_transition(pf_entry, st_pf_r.get("id"), ids, duration=0)

    tr_pf_rm = make_transition(pf_any, st_pf_r.get("id"), ids, duration=0)
    make_vm_cond(tr_pf_rm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)

    for p in ("idle", "speaking", "smug", "defeated"):
        tr = make_transition(pf_any, st_pf_r.get("id"), ids, duration=60)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[p])
    for p in ("shocked", "deadlock"):
        tr = make_transition(pf_any, st_pf_sh.get("id"), ids, duration=30)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[p])
    for p in ("victorious", "dancing"):
        tr = make_transition(pf_any, st_pf_sw.get("id"), ids, duration=50)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[p])


# =============================================================================
# 2. 1920s NEWSPAPER & "RIDDLER"-STYLE RANSOM-NOTE COLLAGE FX (MIRROR-SAFE!)
# =============================================================================

def _build_mirror_safe_ransom_fx(
    candidate_ab: ET.Element,
    cand_vm: ET.Element,
    cand_vm_id: str,
    cand_pose_prop: str,
    cand_rm_prop: str,
    pose_value_ids: dict[str, str],
    ids,
    find_by_name,
    make_transition,
    make_vm_cond,
    add_double_track,
) -> None:
    """Mounts mirror-safe 1920s letterpress ransom-note cutout FX inside `FXHatClearance` on
    `Candidate`, paired with `V10RansomUnmirrorLayer` (driven directly by `CandidateVM.mirrored`)
    so `?`, `!`, `‽`, `$`, `%`, `"FLIP!"`, `"SCOOP!"`, `"EXTRA!"`, and torn ballot slips ALWAYS
    read 100% left-to-right legible whether facing left or right, and float cleanly ABOVE hats!"""
    fx_hat_clr = find_by_name(candidate_ab, "Node", "FXHatClearance")
    overlay = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": "V10RansomFXOverlay", "id": ids.next()})
    # Insert at index 0 inside FXHatClearance so ransom clippings draw crisply IN FRONT of hats & FX!
    fx_hat_clr.insert(0, overlay)

    face_ids_to_unmirror: list[str] = []

    # Group 1: Speaking spiraling rhetoric clippings (`?`, `!`, `$`, `%`) ~1.4x mobile-scale punch!
    g_speak = ET.SubElement(overlay, "Node", {"x": "-112.0", "y": "42.0", "opacity": "0.0", "name": "RansomGrp_Speak", "id": ids.next()})
    g_speak_id = g_speak.get("id")
    speak_nodes: list[tuple[str, float, float, float]] = []
    for idx_s, (nm, gl, bx, by, rot, sc, pcol, gcol, sd, rev) in enumerate((
        ("RansomSpk_Q", "?", -42.0, -48.0, -0.24, 1.12, NEWSPRINT_A, PAPER_RIM, 1, True),
        ("RansomSpk_E", "!", -64.0, 6.0, 0.19, 1.10, NEWSPRINT_B, VERMILION, 2, False),
        ("RansomSpk_D", "$", -42.0, 56.0, -0.17, 1.06, NEWSPRINT_C, EMERALD, 3, False),
        ("RansomSpk_P", "%", -96.0, -20.0, 0.26, 0.98, NEWSPRINT_D, BRASS_HI, 4, True),
    )):
        nd, fid = _make_ransom_scrap_node(g_speak, nm, gl, x=bx, y=by, rotation=rot, scale=sc, paper_col=pcol, glyph_col=gcol, ids=ids, seed=sd, reverse_ink=rev)
        face_ids_to_unmirror.append(fid)
        speak_nodes.append((nd.get("id"), bx, by, rot))  # type: ignore[arg-type]

    # Group 2: Deadlock swirling `? ! ‽` riddle-collage burst (~1.4x scale, lifted cleanly ABOVE hat crown!)
    g_dlk = ET.SubElement(overlay, "Node", {"x": "0.0", "y": "0.0", "opacity": "0.0", "name": "RansomGrp_Deadlock", "id": ids.next()})
    g_dlk_id = g_dlk.get("id")
    dlk_nodes: list[tuple[str, float, float, float]] = []
    for nm, gl, bx, by, rot, sc, pcol, gcol, sd, rev in (
        ("RansomDlk_I", "‽", -92.0, -148.0, -0.22, 1.24, NEWSPRINT_A, PAPER_RIM, 5, True),
        ("RansomDlk_Q", "?", 0.0, -172.0, 0.14, 1.22, NEWSPRINT_C, PRUSSIAN, 6, False),
        ("RansomDlk_E", "!", 92.0, -146.0, 0.24, 1.20, NEWSPRINT_B, VERMILION, 7, False),
    ):
        nd, fid = _make_ransom_scrap_node(g_dlk, nm, gl, x=bx, y=by, rotation=rot, scale=sc, paper_col=pcol, glyph_col=gcol, ids=ids, seed=sd, reverse_ink=rev)
        face_ids_to_unmirror.append(fid)
        dlk_nodes.append((nd.get("id"), bx, by, rot))  # type: ignore[arg-type]

    # Group 3: Conviction Clash exploding `? ! ‽ %` riddle-collage burst (~1.4x scale cleanly inside 680px frame!)
    g_clash = ET.SubElement(overlay, "Node", {"x": "0.0", "y": "-134.0", "opacity": "0.0", "name": "RansomGrp_Clash", "id": ids.next()})
    g_clash_id = g_clash.get("id")
    clash_nodes: list[tuple[str, float, float, float]] = []
    for nm, gl, bx, by, rot, sc, pcol, gcol, sd, rev in (
        ("RansomClash_I", "‽", -92.0, -54.0, -0.26, 1.24, NEWSPRINT_A, PAPER_RIM, 8, True),
        ("RansomClash_Q", "?", 92.0, -52.0, 0.24, 1.22, NEWSPRINT_B, VERMILION, 9, False),
        ("RansomClash_E", "!", -48.0, -100.0, 0.16, 1.14, NEWSPRINT_D, PRUSSIAN, 10, False),
        ("RansomClash_P", "%", 48.0, -98.0, -0.18, 1.12, NEWSPRINT_C, BRASS_HI, 11, True),
    ):
        nd, fid = _make_ransom_scrap_node(g_clash, nm, gl, x=bx, y=by, rotation=rot, scale=sc, paper_col=pcol, glyph_col=gcol, ids=ids, seed=sd, reverse_ink=rev)
        face_ids_to_unmirror.append(fid)
        clash_nodes.append((nd.get("id"), bx, by, rot))  # type: ignore[arg-type]

    # Group 4: Flip-Flop torn ballot slips + bold ~1.4x `"FLIP!"` & `"SCOOP!"` broadsheet clippings!
    g_ff = ET.SubElement(overlay, "Node", {"x": "0.0", "y": "-154.0", "opacity": "0.0", "name": "RansomGrp_FlipFlop", "id": ids.next()})
    g_ff_id = g_ff.get("id")
    ff_items: list[tuple[str, float, float, float, float, float, float]] = []
    for nm, x0, x1, y0, y1, r0, r1, pcol, gcol, sd, hw, hh, rword, is_bal in (
        ("FFBallotL", -84.0, -138.0, -8.0, 26.0, -0.12, -0.46, NEWSPRINT_A, INK, 12, 24.0, 18.0, None, True),
        ("FFBallotR", 84.0, 138.0, -6.0, 28.0, 0.12, 0.44, NEWSPRINT_B, INK, 13, 24.0, 18.0, None, True),
        ("FFFlipScrap", -54.0, -96.0, -38.0, -66.0, -0.08, -0.22, NEWSPRINT_D, VERMILION, 14, 34.0, 15.5, "FLIP!", False),
        ("FFScoopScrap", 58.0, 102.0, -36.0, -64.0, 0.08, 0.20, NEWSPRINT_C, PRUSSIAN, 15, 40.0, 15.5, "SCOOP!", False),
    ):
        nd, fid = _make_ransom_scrap_node(g_ff, nm, "", x=x1, y=y1, rotation=r1, scale=1.18, paper_col=pcol, glyph_col=gcol, ids=ids, seed=sd, hw=hw, hh=hh, ribbon_word=rword, ballot=is_bal)
        face_ids_to_unmirror.append(fid)
        ff_items.append((nd.get("id"), x0, x1, y0, y1, r0, r1))  # type: ignore[arg-type]

    # Group 5: Poll Sweep bold ~1.4x `"EXTRA!"` headline banner + `%` & `!` scraps!
    g_sw = ET.SubElement(overlay, "Node", {"x": "0.0", "y": "-34.0", "opacity": "0.0", "name": "RansomGrp_Sweep", "id": ids.next()})
    g_sw_id = g_sw.get("id")
    sw_items: list[tuple[str, float, float, float, float, float, float]] = []
    for nm, gl, x0, x1, y0, y1, r0, r1, pcol, gcol, sd, hw, hh, rword, rev in (
        ("SweepExtraBanner", "", -76.0, -124.0, -66.0, -108.0, -0.07, -0.16, NEWSPRINT_A, VERMILION, 16, 42.0, 16.5, "EXTRA!", False),
        ("SweepRansomPct", "%", -114.0, -172.0, -10.0, -24.0, -0.08, -0.28, NEWSPRINT_B, BRASS_HI, 17, 19.0, 22.0, None, True),
        ("SweepRansomBang", "!", 4.0, 24.0, -78.0, -126.0, 0.04, 0.22, NEWSPRINT_D, VERMILION, 18, 19.0, 22.0, None, False),
    ):
        nd, fid = _make_ransom_scrap_node(g_sw, nm, gl, x=x1, y=y1, rotation=r1, scale=1.24 if rword else 1.14, paper_col=pcol, glyph_col=gcol, ids=ids, seed=sd, hw=hw, hh=hh, ribbon_word=rword, reverse_ink=rev)
        face_ids_to_unmirror.append(fid)
        sw_items.append((nd.get("id"), x0, x1, y0, y1, r0, r1))  # type: ignore[arg-type]

    # --- Upgrade Boar's hoisted ExtraGazetteProp (2E) from a plain yellow bar into a crisp mirror-safe `"EXTRA!"` front-page broadsheet! ---
    gazette_prop = find_by_name(candidate_ab, "Node", "ExtraGazetteProp")
    for ch in list(gazette_prop):
        if ch.tag == "Shape" and ch.get("name") == "GazetteExtraStripe":
            gazette_prop.remove(ch)
    gz_face = ET.Element("Node", {"x": "-1.0", "y": "-111.0", "rotation": "-0.05", "scaleX": "1.0", "scaleY": "1.0", "name": "GazetteExtraTextFace", "id": ids.next()})
    gz_face_id = gz_face.get("id")
    assert gz_face_id
    # Bold ivory woodblock "EXTRA!" inside the crimson masthead banner + miniature top-hat caricature silhouette in the photo box!
    _draw_mini_word(gz_face, "GzExtraWord", "EXTRA!", 0.0, 0.0, letter_w=7.8, letter_h=14.6, col=PAPER_RIM, ids=ids, stroke_w=2.8)
    # Miniature broadsheet front-page caricature bust & hat inside GazettePhotoBox (relative to (-1, -111) -> photo center (-17, +54))
    make_poly_shape(gz_face, "GzCaricBrim", [(-29.0, 44.0), (-5.0, 44.0), (-6.5, 47.0), (-27.5, 47.0)], ids, fill=INK)
    make_poly_shape(gz_face, "GzCaricCrown", [(-24.0, 35.0), (-10.0, 35.0), (-11.0, 44.5), (-23.0, 44.5)], ids, fill=INK)
    make_ellipse_shape(gz_face, "GzCaricHead", 13.0, 14.0, ids, x=-17.0, y=54.5, fill=NEWSPRINT_A, stroke=INK, stroke_w=1.8)
    make_poly_shape(gz_face, "GzCaricBust", [(-27.0, 68.0), (-23.0, 60.5), (-11.0, 60.5), (-7.0, 68.0)], ids, fill=PRUSSIAN, stroke=INK, stroke_w=1.6)
    _reverse_visual_children(gz_face)
    # Insert right in front of GazetteBanner (index 2 after GazetteStarL/R)
    gazette_prop.insert(2, gz_face)
    face_ids_to_unmirror.append(gz_face_id)

    # --- Unmirror `Hat_press_fedora`'s tucked `"PRESS"` card when `mirrored == true` (zero backwards `"SSERP"`!) ---
    press_hat = find_by_name(candidate_ab, "Node", "Hat_press_fedora")
    press_patch = ET.Element("Node", {"x": "0.0", "y": "0.0", "opacity": "0.0", "name": "PressCardMirroredPatch", "id": ids.next()})
    press_patch_id = press_patch.get("id")
    assert press_patch_id
    # Exact quadrilateral covering the tucked cream card in `pass1_press_fedora.webp` (behind crimson band!)
    card_quad = [(-79.5, -28.0), (-38.0, -40.5), (-20.0, 12.0), (-67.0, 8.0)]
    make_poly_shape(press_patch, "PressPatchBg", card_quad, ids, fill="FFEDE0C0", stroke="FF261E18", stroke_w=1.9)
    # Subtle warm gouache crease along bottom-left matching `pass1_press_fedora.webp` shading
    make_poly_shape(press_patch, "PressPatchShade", [(-68.0, 7.0), (-21.5, 11.0), (-26.0, -2.0), (-71.5, -5.0)], ids, fill="38B89E72", stroke=None)
    # Crisp 1920s woodblock `"PRESS"` counter-flipped (`scaleX = -1.0`, `rotation = -0.289`) so mirrored screen reads L->R!
    press_txt = ET.SubElement(press_patch, "Node", {"x": "-54.5", "y": "-20.5", "rotation": "-0.289", "scaleX": "-1.0", "scaleY": "1.0", "name": "PressPatchText", "id": ids.next()})
    _draw_mini_word(press_txt, "PressCardWord", "PRESS", 0.0, 0.0, letter_w=5.1, letter_h=10.4, col="FF221812", ids=ids, stroke_w=2.15)
    _reverse_visual_children(press_patch)
    # Insert right BEFORE `HatImg_press_fedora` (and AFTER `PressCardFXMount` / `SlotTint_hat_MatMask_*`) so it stays archival cream!
    img_indices = [i for i, ch in enumerate(list(press_hat)) if ch.tag == "Image"]
    press_hat.insert(img_indices[0] if img_indices else len(list(press_hat)), press_patch)

    sm = candidate_ab.find("StateMachine")
    assert sm is not None
    assert g_speak_id and g_dlk_id and g_clash_id and g_ff_id and g_sw_id

    # --- Layer 1: V10RansomFXPoseLayer (speaking + deadlock + static RM deadlock) ---
    p_off = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "v10_rfx_pose_off", "id": ids.next()})
    add_double_track(p_off, g_speak_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(p_off, g_dlk_id, 18, [(0, 0.0, "hold", None)], ids)

    p_spk = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "36", "loopValue": "loop", "name": "v10_rfx_speaking", "id": ids.next()})
    add_double_track(p_spk, g_speak_id, 18, [(0, 0.96, "hold", None), (28, 0.96, "cubic", (0.2, 0, 0.4, 1)), (35, 0.0, "hold", None), (36, 0.96, "hold", None)], ids)
    add_double_track(p_spk, g_dlk_id, 18, [(0, 0.0, "hold", None)], ids)
    for idx_s, (nid, bx, by, rot) in enumerate(speak_nodes):
        dx = -28.0 - idx_s * 6.0
        dy = -16.0 if idx_s % 2 == 0 else 14.0
        add_double_track(p_spk, nid, 13, [(0, bx, "hold", None), (4, bx, "cubic", (0.04, 0, 0.14, 1)), (18, bx + dx, "hold", None), (24, bx + dx, "cubic", (0.04, 0, 0.14, 1)), (36, bx, "linear", None)], ids)
        add_double_track(p_spk, nid, 14, [(0, by, "hold", None), (4, by, "cubic", (0.04, 0, 0.14, 1)), (18, by + dy, "hold", None), (24, by + dy, "cubic", (0.04, 0, 0.14, 1)), (36, by, "linear", None)], ids)
        add_double_track(p_spk, nid, 15, [(0, rot, "cubic", (0.05, 0, 0.15, 1)), (18, rot + (0.36 if idx_s % 2 == 0 else -0.38), "hold", None), (24, rot + (0.36 if idx_s % 2 == 0 else -0.38), "cubic", (0.05, 0, 0.15, 1)), (36, rot, "linear", None)], ids)

    p_dlk = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "36", "loopValue": "loop", "name": "v10_rfx_deadlock", "id": ids.next()})
    add_double_track(p_dlk, g_speak_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(p_dlk, g_dlk_id, 18, [(0, 1.0, "hold", None)], ids)
    for nid, bx, by, rot in dlk_nodes:
        add_double_track(p_dlk, nid, 14, [(0, by, "hold", None), (5, by, "cubic", (0.04, 0, 0.14, 1)), (14, by - 16.0, "hold", None), (20, by - 16.0, "cubic", (0.04, 0, 0.14, 1)), (36, by, "linear", None)], ids)
        add_double_track(p_dlk, nid, 15, [(0, rot - 0.12, "hold", None), (6, rot - 0.12, "cubic", (0.05, 0, 0.15, 1)), (18, rot + 0.18, "hold", None), (24, rot + 0.18, "cubic", (0.05, 0, 0.15, 1)), (36, rot - 0.12, "linear", None)], ids)

    p_rm_dlk = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "v10_rfx_rm_deadlock", "id": ids.next()})
    add_double_track(p_rm_dlk, g_speak_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(p_rm_dlk, g_dlk_id, 18, [(0, 1.0, "hold", None)], ids)
    for nid, bx, by, rot in dlk_nodes:
        add_double_track(p_rm_dlk, nid, 14, [(0, by - 6.0, "hold", None)], ids)
        add_double_track(p_rm_dlk, nid, 15, [(0, rot, "hold", None)], ids)

    rfx_pl = ET.SubElement(sm, "StateMachineLayer", {"name": "V10RansomFXPoseLayer", "id": ids.next()})
    rp_entry = ET.SubElement(rfx_pl, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    rp_any = ET.SubElement(rfx_pl, "AnyState", {"x": "0", "y": "-160", "id": ids.next()})
    ET.SubElement(rfx_pl, "ExitState", {"x": "820", "y": "-160", "id": ids.next()})
    st_rp_off = ET.SubElement(rfx_pl, "AnimationState", {"x": "180", "y": "0", "animationId": p_off.get("id"), "id": ids.next()})
    st_rp_spk = ET.SubElement(rfx_pl, "AnimationState", {"x": "390", "y": "0", "animationId": p_spk.get("id"), "id": ids.next()})
    st_rp_dlk = ET.SubElement(rfx_pl, "AnimationState", {"x": "600", "y": "0", "animationId": p_dlk.get("id"), "id": ids.next()})
    st_rp_rmd = ET.SubElement(rfx_pl, "AnimationState", {"x": "600", "y": "160", "animationId": p_rm_dlk.get("id"), "id": ids.next()})
    make_transition(rp_entry, st_rp_off.get("id"), ids, duration=0)

    for p, target in (("speaking", st_rp_spk), ("deadlock", st_rp_dlk)):
        tr = make_transition(rp_any, target.get("id"), ids, duration=0)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[p])
    for p in ("idle", "smug", "shocked", "victorious", "defeated", "dancing"):
        tr = make_transition(rp_any, st_rp_off.get("id"), ids, duration=0)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[p])
    tr_rm_spk = make_transition(rp_any, st_rp_off.get("id"), ids, duration=0)
    make_vm_cond(tr_rm_spk, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)
    make_vm_cond(tr_rm_spk, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["speaking"])
    tr_rm_dlk = make_transition(rp_any, st_rp_rmd.get("id"), ids, duration=0)
    make_vm_cond(tr_rm_dlk, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)
    make_vm_cond(tr_rm_dlk, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["deadlock"])

    # --- Layer 2: V10RansomFXReactLayer (convictionClash, flipFlopWince, pollSweepWin one-shots!) ---
    r_off = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "v10_rfx_react_off", "id": ids.next()})
    for gid in (g_clash_id, g_ff_id, g_sw_id):
        add_double_track(r_off, gid, 18, [(0, 0.0, "hold", None)], ids)

    r_clash = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "54", "loopValue": "oneShot", "name": "v10_rfx_clash", "id": ids.next()})
    add_double_track(r_clash, g_clash_id, 18, [(0, 1.0, "hold", None), (44, 1.0, "cubic", (0.4, 0, 0.6, 1)), (54, 0.0, "hold", None)], ids)
    add_double_track(r_clash, g_ff_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(r_clash, g_sw_id, 18, [(0, 0.0, "hold", None)], ids)
    for nid, bx, by, rot in clash_nodes:
        add_double_track(r_clash, nid, 13, [(0, bx * 0.45, "cubic", (0.04, 0, 0.14, 1)), (8, bx * 1.18, "hold", None), (30, bx * 1.18, "cubic", (0.2, 0, 0.4, 1)), (54, bx * 1.05, "linear", None)], ids)
        add_double_track(r_clash, nid, 14, [(0, by * 0.55, "cubic", (0.04, 0, 0.14, 1)), (8, by - 16.0, "hold", None), (30, by - 16.0, "cubic", (0.2, 0, 0.4, 1)), (54, by - 6.0, "linear", None)], ids)
        add_double_track(r_clash, nid, 15, [(0, rot * 0.5, "cubic", (0.05, 0, 0.15, 1)), (10, rot * 1.45, "hold", None), (54, rot, "linear", None)], ids)

    r_ff = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "54", "loopValue": "oneShot", "name": "v10_rfx_flipflop", "id": ids.next()})
    add_double_track(r_ff, g_clash_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(r_ff, g_ff_id, 18, [(0, 1.0, "hold", None), (44, 1.0, "cubic", (0.4, 0, 0.6, 1)), (54, 0.0, "hold", None)], ids)
    add_double_track(r_ff, g_sw_id, 18, [(0, 0.0, "hold", None)], ids)
    for nid, x0, x1, y0, y1, r0, r1 in ff_items:
        add_double_track(r_ff, nid, 13, [(0, x0, "cubic", (0.04, 0, 0.14, 1)), (10, x1, "hold", None), (32, x1, "cubic", (0.2, 0, 0.4, 1)), (54, x1 * 1.06, "linear", None)], ids)
        add_double_track(r_ff, nid, 14, [(0, y0, "cubic", (0.04, 0, 0.14, 1)), (10, y1, "hold", None), (32, y1, "cubic", (0.2, 0, 0.4, 1)), (54, y1 + 10.0, "linear", None)], ids)
        add_double_track(r_ff, nid, 15, [(0, r0, "cubic", (0.05, 0, 0.15, 1)), (12, r1, "hold", None), (54, r1 * 1.12, "linear", None)], ids)

    r_sw = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "66", "loopValue": "oneShot", "name": "v10_rfx_sweep", "id": ids.next()})
    add_double_track(r_sw, g_clash_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(r_sw, g_ff_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(r_sw, g_sw_id, 18, [(0, 1.0, "hold", None), (54, 1.0, "cubic", (0.4, 0, 0.6, 1)), (66, 0.0, "hold", None)], ids)
    for nid, x0, x1, y0, y1, r0, r1 in sw_items:
        add_double_track(r_sw, nid, 13, [(0, x0, "cubic", (0.04, 0, 0.14, 1)), (10, x1, "hold", None), (38, x1, "cubic", (0.2, 0, 0.4, 1)), (66, x1, "linear", None)], ids)
        add_double_track(r_sw, nid, 14, [(0, y0, "cubic", (0.04, 0, 0.14, 1)), (10, y1, "hold", None), (38, y1 - 8.0, "cubic", (0.2, 0, 0.4, 1)), (66, y1, "linear", None)], ids)
        add_double_track(r_sw, nid, 15, [(0, r0, "cubic", (0.05, 0, 0.15, 1)), (12, r1, "hold", None), (66, r1 * 0.9, "linear", None)], ids)

    rfx_rl = ET.SubElement(sm, "StateMachineLayer", {"name": "V10RansomFXReactLayer", "id": ids.next()})
    rr_entry = ET.SubElement(rfx_rl, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    rr_any = ET.SubElement(rfx_rl, "AnyState", {"x": "0", "y": "-160", "id": ids.next()})
    ET.SubElement(rfx_rl, "ExitState", {"x": "820", "y": "-160", "id": ids.next()})
    st_rr_off = ET.SubElement(rfx_rl, "AnimationState", {"x": "180", "y": "0", "animationId": r_off.get("id"), "id": ids.next()})
    st_rr_cl = ET.SubElement(rfx_rl, "AnimationState", {"x": "390", "y": "0", "animationId": r_clash.get("id"), "id": ids.next()})
    st_rr_ff = ET.SubElement(rfx_rl, "AnimationState", {"x": "600", "y": "0", "animationId": r_ff.get("id"), "id": ids.next()})
    st_rr_sw = ET.SubElement(rfx_rl, "AnimationState", {"x": "390", "y": "160", "animationId": r_sw.get("id"), "id": ids.next()})
    make_transition(rr_entry, st_rr_off.get("id"), ids, duration=0)

    for trig_name, st_t in (("convictionClash", st_rr_cl), ("flipFlopWince", st_rr_ff), ("pollSweepWin", st_rr_sw)):
        tprop = find_by_name(cand_vm, "ViewModelPropertyTrigger", trig_name).get("id")
        tr = make_transition(rr_any, st_t.get("id"), ids, duration=0)
        make_vm_cond(tr, f"{cand_vm_id}-{tprop}", ids, is_trigger=True)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
        make_transition(st_t, st_rr_off.get("id"), ids, duration=0, exit_time=100)

    # --- Layer 3: V10RansomUnmirrorLayer (counter-flips every tile's `TextFace` scaleX & swaps `PressCardMirroredPatch` when mirrored == true!) ---
    cand_mir_prop = find_by_name(cand_vm, "ViewModelPropertyBoolean", "mirrored").get("id")
    assert cand_mir_prop
    u_norm = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "v10_rfx_unmirror_off", "id": ids.next()})
    u_flip = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "v10_rfx_unmirror_on", "id": ids.next()})
    for fid in face_ids_to_unmirror:
        add_double_track(u_norm, fid, 16, [(0, 1.0, "hold", None)], ids)
        add_double_track(u_flip, fid, 16, [(0, -1.0, "hold", None)], ids)
    add_double_track(u_norm, press_patch_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(u_flip, press_patch_id, 18, [(0, 1.0, "hold", None)], ids)

    ul = ET.SubElement(sm, "StateMachineLayer", {"name": "V10RansomUnmirrorLayer", "id": ids.next()})
    u_entry = ET.SubElement(ul, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    u_any = ET.SubElement(ul, "AnyState", {"x": "0", "y": "-140", "id": ids.next()})
    ET.SubElement(ul, "ExitState", {"x": "520", "y": "-140", "id": ids.next()})
    st_un = ET.SubElement(ul, "AnimationState", {"x": "180", "y": "0", "animationId": u_norm.get("id"), "id": ids.next()})
    st_uf = ET.SubElement(ul, "AnimationState", {"x": "420", "y": "0", "animationId": u_flip.get("id"), "id": ids.next()})
    make_transition(u_entry, st_un.get("id"), ids, duration=0)
    tr_un = make_transition(u_any, st_un.get("id"), ids, duration=0)
    make_vm_cond(tr_un, f"{cand_vm_id}-{cand_mir_prop}", ids, bool_val=False)
    tr_uf = make_transition(u_any, st_uf.get("id"), ids, duration=0)
    make_vm_cond(tr_uf, f"{cand_vm_id}-{cand_mir_prop}", ids, bool_val=True)


# =============================================================================
# 3. FULL MATERIAL-PROTECTED `SlotTint` ROLLOUT (HATS, GLASSES, LAPELS, HAIR, LEGS)
# =============================================================================
# Every polygon measured directly against `v10_wave2_coords_sheet.png` (centered 40px grids)!

HAT_MATERIAL_MASKS: dict[str, list[list[tuple[float, float]]]] = {
    # Protects crisp archival white satin hatband (y: 8..30)!
    "Hat_top_hat": [
        [(-56, -74), (6, -78), (64, -64), (74, -40), (58, 12), (-56, 8), (-66, -34)],
        [(-90, 26), (-56, 32), (56, 36), (86, 42), (90, 62), (62, 74), (-38, 62), (-86, 46)],
    ],
    # Protects crisp white silk ribbon band (y: 8..26)!
    "Hat_bowler": [
        [(-56, 10), (-58, -22), (-36, -46), (0, -52), (38, -44), (58, -20), (58, 10)],
        [(-84, 18), (-56, 26), (56, 28), (84, 24), (84, 42), (48, 52), (-48, 50), (-84, 38)],
    ],
    # Protects crisp white silk ribbon band (y: 4..22)!
    "Hat_homburg": [
        [(-58, 6), (-54, -36), (-18, -48), (18, -48), (56, -34), (60, 6)],
        [(-86, 16), (-56, 22), (56, 24), (86, 18), (86, 40), (48, 48), (-48, 48), (-86, 38)],
    ],
    # Protects gleaming antique brass opera glasses (x: -70..-12, y: -14..+34) while wrapping the full turban & plume!
    "Hat_opera_plume": [
        [(-40, -40), (-12, -88), (44, -96), (82, -72), (76, -30), (34, -24)],
        [(-64, -36), (-12, -34), (34, -26), (68, 4), (74, 54), (48, 94), (-16, 88), (-74, 64), (-84, 34), (-12, 34), (-12, -14), (-70, -14)],
        [(-84, 32), (-84, 0), (-70, -14), (-70, 32)],
    ],
    # Protects golden chevron trim (y > 20) AND hanging gold bullion tassel (x > 42)!
    "Hat_gilded_fez": [
        [(-54, -56), (-26, -66), (22, -62), (38, -44), (44, 24), (-64, 16)],
    ],
    # Protects crimson-navy silk ribbon band & bow while keeping straw crown & brim strictly inside silhouette!
    "Hat_straw_boater": [
        [(-58, -12), (-54, -44), (-22, -56), (34, -54), (50, -34), (48, -18)],
        [(-84, 20), (-58, 18), (52, 8), (56, -12), (86, -6), (82, 16), (36, 48), (-26, 62), (-74, 52), (-86, 36)],
    ],
    # Protects gold-beaded center bow knot (-14..+12, -24..+6) with zero air bleed!
    "Hat_giant_head_bow": [
        [(-62, -40), (-14, -22), (-14, 6), (-26, 62), (-54, 46), (-42, 22), (-62, 16)],
        [(12, -24), (42, -56), (62, -26), (54, 24), (46, 46), (22, 26), (12, 4)],
    ],
    # Protects antique brass oval cameo brooch (x: +2..+30, y: -10..+40) while covering full velvet cap & plume!
    "Hat_feather_fascinator": [
        [(-84, 4), (-52, -32), (4, -36), (4, 38), (-28, 66), (-74, 66), (-90, 34)],
        [(28, -4), (48, 4), (42, 32), (24, 38)],
        [(-6, -32), (16, -64), (72, -70), (96, -42), (78, -14), (30, -8)],
    ],
    # Tints ONLY the crimson velvet crown cushions — 100% protects gilded gold band, arches, pearls & jewels!
    "Hat_opera_crown": [
        [(-54, -14), (-44, -44), (-16, -42), (-14, -4), (-46, 4)],
        [(10, -46), (44, -42), (56, -16), (42, -2), (12, -8)],
    ],
    # Tints ONLY the velvet ribbon bow at base — 100% protects brass wire cage, finial & yellow songbird!
    "Hat_surreal_birdcage": [
        [(-64, 42), (-28, 32), (16, 42), (8, 72), (-22, 92), (-58, 86), (-64, 62)],
    ],
    # Protects gilded chevron band, brass sunburst brooch (x: 24..64, y: -12..34) & peacock feather!
    "Hat_jazz_cloche": [
        [(-52, 4), (-40, -44), (6, -56), (44, -36), (42, -12), (12, 6)],
        [(-94, 24), (-52, 16), (16, 30), (66, 48), (66, 78), (22, 82), (-54, 62), (-94, 44)],
    ],
    # Protects central ivory/crimson tie bow (x: -18..18, y: 12..54)!
    "Hat_filibuster_laurel": [
        [(-102, -4), (-84, -48), (-20, -50), (-18, -18), (-62, -8), (-68, 16), (-22, 26), (-22, 48), (-78, 38), (-102, 16)],
        [(20, -50), (84, -48), (102, -4), (102, 16), (78, 38), (22, 48), (22, 26), (68, 16), (62, -8), (18, -18)],
    ],
}

LAPEL_MATERIAL_MASKS: dict[str, list[list[tuple[float, float]]]] = {
    # Protects emerald calyx/leaves (y > 14) & outer paper rim!
    "Lapel_carnation": [
        [(-26, -6), (-18, -26), (4, -30), (26, -20), (30, -2), (22, 14), (-16, 14), (-26, 4)],
    ],
    # Protects bright ivory/gold 4-point star emblem (x > 12)!
    "Lapel_crescent_moon": [
        [(10, -36), (-18, -32), (-36, -10), (-36, 14), (-18, 34), (12, 36), (14, 24), (-10, 20), (-20, 4), (-10, -18), (12, -24)],
    ],
    # Splits scalloped rosette cleanly around the diagonal gilded brass gavel!
    "Lapel_gilded_gavel": [
        [(-34, -8), (-26, -30), (2, -32), (10, -22), (-22, 14), (-34, 8)],
        [(22, -10), (34, 2), (26, 28), (-2, 34), (-14, 24), (16, -8)],
    ],
    # Carves cleanly around embossed gold center medallion (r=13 @ 0,-12) + tight pleated ribbon tails!
    "Lapel_campaign_rosette": [
        [(-26, -12), (-22, -32), (0, -40), (24, -32), (26, -12), (14, -12), (10, -24), (-10, -24), (-14, -12)],
        [(-26, -12), (-14, -12), (-10, 0), (10, 0), (14, -12), (26, -12), (22, 10), (0, 14), (-22, 10)],
        [(-20, 12), (-4, 12), (-6, 42), (-24, 38)],
        [(4, 12), (20, 12), (24, 38), (6, 42)],
    ],
    # Tints ONLY the ornate key bow & cabochon enamel — protects gilded brass shaft & wards!
    "Lapel_brass_key": [
        [(-36, -20), (-22, -40), (2, -36), (4, -12), (-12, 0), (-34, -4)],
    ],
    # Tints ONLY the crimson silk ribbon — 100% protects gold eagle crest (y < -36) & brass watch/dial (y > 12)!
    "Lapel_brass_monocle_fob": [
        [(-15, -34), (15, -34), (14, 8), (-14, 8)],
    ],
    # Exact 45-deg diagonal crimson sash band — protects gleaming gold starburst medallion & fringe tassels!
    "Lapel_presidential_sash": [
        [(26, -108), (74, -90), (58, -32), (22, 14), (-12, 34), (-54, 12), (-26, -38), (4, -84)],
    ],
    # Protects starched white wing collar (y < -42) AND gleaming pearl-and-brass stickpin (-8..+6)!
    "NeckFront_pleated_ascot": [
        [(-36, -40), (-8, -42), (-8, 56), (-22, 64), (-36, 34)],
        [(6, -42), (30, -38), (22, 8), (6, 40)],
    ],
    # Snug velvet bow wings + hanging tails protecting central knot highlight with zero air bleed!
    "NeckFront_velvet_bow": [
        [(-52, -38), (-12, -20), (-12, 4), (-18, 42), (-42, 36), (-36, 14), (-52, 8)],
        [(12, -20), (50, -38), (52, 8), (36, 14), (42, 36), (18, 42), (12, 4)],
    ],
    # Silk scarf collar + tails carving cleanly around the central antique gold oval cameo brooch!
    "NeckFront_satin_scarf": [
        [(-42, -36), (-34, -58), (34, -58), (42, -36), (34, -16), (-34, -16)],
        [(-14, 14), (-2, 16), (-14, 62), (-36, 52)],
        [(2, 16), (14, 14), (36, 52), (14, 62)],
    ],
    # All 4 foreground species collars tightly inset inside their repainted gouache silhouettes!
    "NeckFront_boar_ruff": [
        [(-64, -22), (-52, -52), (-28, -64), (28, -64), (54, -48), (66, -16), (62, 22), (44, 52), (18, 66), (-14, 50), (-42, 26), (-60, 4)],
    ],
    # Carves cleanly around central antique brass wing-clasp brooch (-18..+18, -8..+14)!
    "NeckFront_vulture_ruff": [
        [(-74, -20), (-56, -54), (-24, -70), (24, -70), (58, -52), (76, -16), (72, 22), (48, 52), (18, 62), (18, -8), (38, -22), (22, -38), (-22, -38), (-38, -22), (-18, -8), (-18, 62), (-50, 48), (-70, 18)],
        [(-16, 16), (16, 16), (12, 66), (-12, 62)],
    ],
    # Snug pleated lace jabot protecting top gold neck rim (y < -52) with zero corner bleed!
    "NeckFront_octopus_ruff": [
        [(-70, -24), (-52, -52), (52, -52), (70, -22), (58, 4), (34, 24), (20, 48), (-8, 68), (-32, 46), (-42, 22), (-62, 4)],
    ],
    # Tints ONLY the embroidered velvet capelet — 100% protects gold neckline trim AND hanging gold bullion tassels!
    "NeckFront_elephant_ruff": [
        [(-78, -22), (-46, -42), (-24, -30), (0, -22), (26, -32), (48, -42), (78, -20), (80, 4), (62, 22), (22, 34), (-22, 24), (-64, 6)],
    ],
}

HAIR_MATERIAL_MASKS: dict[str, list[list[tuple[float, float]]]] = {
    # Sweeping glossy pomade wave — notches cleanly around the tucked ivory/crimson pocket comb (x: 34..84, y: -26..24)!
    "HairFront_slicked_part": [
        [(-82, 26), (-86, -12), (-62, -48), (-12, -58), (44, -52), (76, -32), (34, -24), (32, 18), (64, 24), (62, 54), (44, 40), (30, -8), (-20, -14), (-62, 6), (-68, 36)],
    ],
    # Snug arched powdered brow & temple curl rolls (zero air bleed!)
    "HairFront_powdered_wig": [
        [(-72, 38), (-72, 0), (-54, -30), (-16, -44), (16, -44), (50, -30), (68, 2), (66, 38), (30, 44), (6, 22), (-14, 22), (-38, 44)],
    ],
    # Snug upper crown & lower ponytail curl — carves 100% clear of the dark navy satin ribbon bow!
    "HairBack_powdered_wig": [
        [(-72, 10), (-68, -46), (-42, -78), (2, -84), (44, -72), (68, -32), (66, 38), (4, 38), (-2, 14), (-52, 18)],
        [(14, 68), (52, 68), (48, 88), (20, 88)],
    ],
}


def _replace_with_filled_polygons(
    parent_node: ET.Element,
    old_prefixes: tuple[str, ...],
    polygons: list[list[tuple[float, float]]],
    bind_path: str,
    opacity: str,
    tag_name: str,
    ids,
    mul_opacity: str | None = None,
) -> None:
    old_shapes = [
        ch for ch in list(parent_node)
        if ch.tag == "Shape" and any(ch.get("name", "").startswith(p) for p in old_prefixes)
    ]
    if old_shapes:
        insert_idx = list(parent_node).index(old_shapes[0])
        for s in old_shapes:
            parent_node.remove(s)
    else:
        imgs = [i for i, ch in enumerate(list(parent_node)) if ch.tag == "Image"]
        insert_idx = imgs[0] if imgs else len(list(parent_node))

    offset = 0
    passes: list[tuple[str, str, str]] = [("color", opacity, "C")]
    if mul_opacity is not None:
        passes.append(("multiply", mul_opacity, "M"))

    for blend, op, suffix in passes:
        for idx_p, pts in enumerate(polygons):
            sh = ET.Element(
                "Shape",
                {"blendModeValue": blend, "opacity": op, "name": f"V10W2_MatMask_{tag_name}_{idx_p}_{suffix}", "id": ids.next()},
            )
            pp = ET.SubElement(sh, "PointsPath", {"isClosed": "true", "isClockwise": "true", "name": f"P{idx_p}", "id": ids.next()})
            for px, py in pts:
                ET.SubElement(pp, "StraightVertex", {"x": f"{px:.1f}", "y": f"{py:.1f}", "id": ids.next()})
            fill = ET.SubElement(sh, "Fill", {"name": "Fill", "id": ids.next()})
            sc = ET.SubElement(fill, "SolidColor", {"colorValue": "00FFFFFF", "name": "C", "id": ids.next()})
            ET.SubElement(sc, "DataBindContext", {"sourcePathIds": bind_path, "propertyKey": "37", "id": ids.next()})
            parent_node.insert(insert_idx + offset, sh)
            offset += 1


def _replace_glasses_with_frame_strokes(
    parent_node: ET.Element,
    glasses_id: str,
    bind_path: str,
    ids,
) -> None:
    """Replaces flat glasses tint blobs with hollow frame-only strokes so glossy dark lenses,
    specular highlights, clear pince-nez glass & hanging gold tassels stay 100% unstained!"""
    old_shapes = [
        ch for ch in list(parent_node)
        if ch.tag == "Shape" and ch.get("name", "").startswith(("SlotTint_glasses_", "V10W2_MatMask_"))
    ]
    if old_shapes:
        insert_idx = list(parent_node).index(old_shapes[0])
        for s in old_shapes:
            parent_node.remove(s)
    else:
        imgs = [i for i, ch in enumerate(list(parent_node)) if ch.tag == "Image"]
        insert_idx = imgs[0] if imgs else len(list(parent_node))

    def add_stroked_ellipse(idx: int, x: float, y: float, w: float, h: float, thick: float) -> None:
        sh = ET.Element("Shape", {"x": f"{x:.1f}", "y": f"{y:.1f}", "blendModeValue": "color", "opacity": "0.78", "name": f"V10W2_MatMask_{glasses_id}_{idx}", "id": ids.next()})
        ET.SubElement(sh, "Ellipse", {"width": f"{w:.1f}", "height": f"{h:.1f}", "originX": "0.5", "originY": "0.5", "name": "P", "id": ids.next()})
        st = ET.SubElement(sh, "Stroke", {"thickness": f"{thick:.1f}", "cap": "round", "join": "round", "name": "Stroke", "id": ids.next()})
        sc = ET.SubElement(st, "SolidColor", {"colorValue": "00FFFFFF", "name": "C", "id": ids.next()})
        ET.SubElement(sc, "DataBindContext", {"sourcePathIds": bind_path, "propertyKey": "37", "id": ids.next()})
        parent_node.insert(insert_idx + idx, sh)

    def add_stroked_poly(idx: int, pts: list[tuple[float, float]], thick: float, closed: bool = True) -> None:
        sh = ET.Element("Shape", {"blendModeValue": "color", "opacity": "0.78", "name": f"V10W2_MatMask_{glasses_id}_{idx}", "id": ids.next()})
        pp = ET.SubElement(sh, "PointsPath", {"isClosed": "true" if closed else "false", "isClockwise": "true", "name": "P", "id": ids.next()})
        for px, py in pts:
            ET.SubElement(pp, "StraightVertex", {"x": f"{px:.1f}", "y": f"{py:.1f}", "id": ids.next()})
        st = ET.SubElement(sh, "Stroke", {"thickness": f"{thick:.1f}", "cap": "round", "join": "round", "name": "Stroke", "id": ids.next()})
        sc = ET.SubElement(st, "SolidColor", {"colorValue": "00FFFFFF", "name": "C", "id": ids.next()})
        ET.SubElement(sc, "DataBindContext", {"sourcePathIds": bind_path, "propertyKey": "37", "id": ids.next()})
        parent_node.insert(insert_idx + idx, sh)

    if glasses_id == "cat_eye":
        # 3/4 tortoise-shell cat-eye rims & temple arms (amber lenses & gold nose-pads 100% hollow!)
        add_stroked_poly(0, [(-76, -18), (-56, -16), (-38, -2), (-36, 16), (-48, 22), (-62, 16), (-72, 0)], 7.5, closed=True)
        add_stroked_poly(1, [(-22, 2), (-10, -8), (12, -8), (32, -4), (24, 18), (6, 30), (-12, 24)], 8.0, closed=True)
        add_stroked_poly(2, [(32, -4), (72, -18), (76, -4)], 7.0, closed=False)
        add_stroked_poly(3, [(-66, -20), (-18, -30), (2, -20)], 5.5, closed=False)
        add_stroked_poly(4, [(-36, -2), (-22, 0)], 4.5, closed=False)
    elif glasses_id == "round_shades":
        add_stroked_ellipse(0, -44.0, 2.0, 62.0, 62.0, 10.5)
        add_stroked_ellipse(1, 44.0, 2.0, 62.0, 62.0, 10.5)
        add_stroked_poly(2, [(-14, -4), (14, -4)], 8.5, closed=False)
    elif glasses_id == "aviator_goggles":
        # Thick padded leather goggle rings — leaves amber brass lenses & glints 100% protected!
        add_stroked_ellipse(0, -44.0, 2.0, 66.0, 66.0, 14.0)
        add_stroked_ellipse(1, 44.0, 2.0, 66.0, 66.0, 14.0)
        add_stroked_poly(2, [(-12, 0), (12, 0)], 10.0, closed=False)
    elif glasses_id == "brass_pince_nez":
        # Tilted oval brass wire rims & spring bridge ONLY — protects clear glass lenses, pearl pads & gold chain!
        add_stroked_poly(0, [(-68, -66), (-44, -58), (-36, -40), (-44, -24), (-58, -22), (-76, -30), (-84, -48), (-78, -62)], 5.5, closed=True)
        add_stroked_poly(1, [(10, -48), (34, -44), (48, -26), (48, -8), (32, 0), (8, -4), (-6, -22), (-4, -40)], 5.5, closed=True)
        add_stroked_poly(2, [(-38, -56), (-20, -60), (-4, -50)], 5.0, closed=False)


def _roll_out_material_protected_tints(
    candidate_ab: ET.Element,
    cand_vm: ET.Element,
    cand_vm_id: str,
    ids,
    find_by_name,
) -> None:
    """Extends Wave 1's material-protected SlotTint cutouts across remaining hats, glasses,
    lapels, ascot, hair, and bone-skinned leg trousers!"""
    hat_tint = f"{cand_vm_id}-{find_by_name(cand_vm, 'ViewModelPropertyColor', 'hatTint').get('id')}"
    glasses_tint = f"{cand_vm_id}-{find_by_name(cand_vm, 'ViewModelPropertyColor', 'glassesTint').get('id')}"
    lapel_tint = f"{cand_vm_id}-{find_by_name(cand_vm, 'ViewModelPropertyColor', 'lapelTint').get('id')}"
    body_tint = f"{cand_vm_id}-{find_by_name(cand_vm, 'ViewModelPropertyColor', 'bodyTint').get('id')}"
    hair_tint = f"{cand_vm_id}-{find_by_name(cand_vm, 'ViewModelPropertyColor', 'hairTint').get('id')}"

    # 1. Tune/suppress muddy legacy `multiply` accent overlays on hardware-protected parts
    for sh in candidate_ab.iter("Shape"):
        nm = sh.get("name", "")
        if nm in LEGACY_ACCENT_OPACITY_OVERRIDES:
            sh.set("opacity", LEGACY_ACCENT_OPACITY_OVERRIDES[nm])

    # Light/cream fabric parts need a dual `color` + `multiply` stack inside the SAME
    # material-protected polygon so deep custom inks stay saturated while brass/ivory stay untouched!
    light_part_mul: dict[str, str] = {
        "Hat_gilded_fez": "0.34",
        "Hat_straw_boater": "0.34",
        "Hat_giant_head_bow": "0.32",
        "Hat_feather_fascinator": "0.34",
        "Hat_opera_plume": "0.28",
        "Hat_filibuster_laurel": "0.36",
        "NeckFront_pleated_ascot": "0.48",
        "NeckFront_velvet_bow": "0.28",
        "NeckFront_satin_scarf": "0.44",
        "NeckFront_octopus_ruff": "0.40",
        "NeckFront_elephant_ruff": "0.28",
        "Lapel_campaign_rosette": "0.48",
        "Lapel_gilded_gavel": "0.64",
        "Lapel_carnation": "0.34",
        "Lapel_crescent_moon": "0.38",
        "Lapel_brass_key": "0.40",
        "Lapel_presidential_sash": "0.34",
        "HairFront_powdered_wig": "0.44",
        "HairBack_powdered_wig": "0.44",
    }

    # 2. Remaining 12 Hats
    for node_nm, polys in HAT_MATERIAL_MASKS.items():
        nd = find_by_name(candidate_ab, "Node", node_nm)
        mul_op = light_part_mul.get(node_nm)
        _replace_with_filled_polygons(nd, ("SlotTint_hat_", "V10W2_MatMask_"), polys, hat_tint, "0.72" if mul_op else "0.68", node_nm, ids, mul_opacity=mul_op)

    # 3. All 4 Glasses (hollow frame-only rim strokes!)
    for gid in ("cat_eye", "round_shades", "aviator_goggles", "brass_pince_nez"):
        nd = find_by_name(candidate_ab, "Node", f"Glasses_{gid}")
        _replace_glasses_with_frame_strokes(nd, gid, glasses_tint, ids)

    # 4. All 7 Lapels + Pleated Ascot stickpin
    for node_nm, polys in LAPEL_MATERIAL_MASKS.items():
        nd = find_by_name(candidate_ab, "Node", node_nm)
        bind_p = body_tint if node_nm.startswith("NeckFront_") else lapel_tint
        pref = ("SlotTint_body_", "V10W2_MatMask_") if node_nm.startswith("NeckFront_") else ("SlotTint_lapel_", "V10W2_MatMask_")
        mul_op = light_part_mul.get(node_nm)
        _replace_with_filled_polygons(nd, pref, polys, bind_p, "0.74" if mul_op else "0.68", node_nm, ids, mul_opacity=mul_op)

    # 5. Hair (protecting tucked pocket comb on `slicked_part` & inset curls on `powdered_wig`!)
    for node_nm, polys in HAIR_MATERIAL_MASKS.items():
        nd = find_by_name(candidate_ab, "Node", node_nm)
        mul_op = light_part_mul.get(node_nm)
        _replace_with_filled_polygons(nd, ("SlotTint_hair_", "V10W2_MatMask_"), polys, hair_tint, "0.70" if mul_op else "0.68", node_nm, ids, mul_opacity=mul_op)

    # 6. Legs (clamp bone-skinned `*_LegTint` vertices strictly to trousers above footwear/hardware!)
    leg_y_caps = {
        "spats": 154.0,    # Protects starched ivory spats, brass spat buttons & patent dress shoes!
        "talons": 166.0,   # Protects engraved golden-ochre vulture talons!
        "pistons": 154.0,  # Protects riveted antique brass steampunk pistons & boots!
    }
    for side in ("RightLegImg", "LeftLegImg"):
        for leg_id, max_y in leg_y_caps.items():
            try:
                sh = find_by_name(candidate_ab, "Shape", f"{side}_{leg_id}_LegTint")
            except KeyError:
                continue
            for sv in sh.iter("StraightVertex"):
                if sv.get("y") and float(sv.get("y")) > max_y:  # type: ignore[arg-type]
                    sv.set("y", f"{max_y:.2f}")


# =============================================================================
# 4. SEVEN WAVE 2 COLLAGE / RIDDLER NESTED SUB-RIG PROTOTYPES (`isComponent="true"`)
# =============================================================================
# All 7 bind cleanly to `LooneyFaceVM`, use 100% Option A broadsheet vector art + clipped
# archival paper grain + brass split-pins, and guarantee `0.0000%` Reduce Motion pixel drift!

def _build_ransom_bowler_proto(root, fvm_id, finst_id, vm_props, pose_vals, paper_asset_id, ids, make_transition, make_vm_cond, add_double_track) -> None:
    """1. Ransom-Note `?` Collage Bowler/Topper (Hat slot)."""
    ab, _, sm_id, ctr = _make_component_artboard(root, "RansomBowlerProto", 260, 260, 1850, 320, fvm_id, finst_id, ids)

    # Flying mini ransom slips bursting cleanly clear of the spring `?` badge on speaking/shocked/deadlock
    slip_ids: list[str] = []
    for idx, (sx, sy, gl, col) in enumerate(((-82.0, -46.0, "?", PRUSSIAN), (84.0, -52.0, "!", VERMILION), (-58.0, -88.0, "‽", INK))):
        sn = ET.SubElement(ctr, "Node", {"x": f"{sx:.1f}", "y": f"{sy:.1f}", "rotation": f"{(-0.28 + idx * 0.25):.2f}", "scaleX": "0.60", "scaleY": "0.60", "opacity": "0.0", "name": f"BowlerSlip_{idx}", "id": ids.next()})
        outer = _jagged_rect_pts(15.0, 17.5, seed=20 + idx)
        make_poly_shape(sn, f"BS_Shd_{idx}", outer, ids, x=2.0, y=2.5, fill=SHADOW_CAST)
        make_poly_shape(sn, f"BS_Paper_{idx}", outer, ids, fill=NEWSPRINT_A if idx % 2 == 0 else NEWSPRINT_B, stroke=INK, stroke_w=1.4)
        _draw_woodblock_glyph(sn, f"BS_G_{idx}", gl, col, ids, scale=0.85)
        slip_ids.append(sn.get("id"))  # type: ignore[arg-type]

    # Spring-mounted wobbling ransom-note `?` topper medallion!
    spring_nd = ET.SubElement(ctr, "Node", {"x": "4.0", "y": "-40.0", "rotation": "0.0", "scaleY": "1.0", "name": "RansomSpringTopper", "id": ids.next()})
    # Coiled brass wire spring
    make_poly_shape(spring_nd, "SpringWire", [(0, 4), (-10, -4), (10, -12), (-10, -20), (10, -28), (0, -36)], ids, closed=False, stroke=BRASS_DARK, stroke_w=3.2)
    make_poly_shape(spring_nd, "SpringWireHi", [(0, 4), (-10, -4), (10, -12), (-10, -20), (10, -28), (0, -36)], ids, closed=False, stroke=BRASS_HI, stroke_w=1.4)
    # Tilted jagged ransom-note `?` badge pinned to spring top
    badge_pts = _jagged_rect_pts(22.0, 26.0, seed=31)
    make_poly_shape(spring_nd, "QBadgeShd", badge_pts, ids, x=2.5, y=-58.0 + 3.0, rotation=-0.12, fill=SHADOW_CAST)
    make_poly_shape(spring_nd, "QBadgeRim", [(px * 1.10, py * 1.10) for (px, py) in badge_pts], ids, y=-58.0, rotation=-0.12, fill=PAPER_RIM, stroke=SCRAP_EDGE, stroke_w=1.0)
    make_poly_shape(spring_nd, "QBadgeCard", badge_pts, ids, y=-58.0, rotation=-0.12, fill=NEWSPRINT_A, stroke=INK, stroke_w=1.8)
    q_inner = ET.SubElement(spring_nd, "Node", {"x": "0.0", "y": "-58.0", "rotation": "-0.12", "name": "QBadgeGlyph", "id": ids.next()})
    _draw_woodblock_glyph(q_inner, "TopQ", "?", VERMILION, ids, scale=1.32)
    make_brass_brad(spring_nd, "TopQBrad", ids, diameter=8.5, x=0.0, y=-36.0, rotation=0.2)
    spring_id = spring_nd.get("id")

    # Main 1920s collage newsprint bowler crown & rolled brim (author BACK -> FRONT!)
    bowler = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "24.0", "rotation": "0.0", "name": "BowlerBody", "id": ids.next()})
    brim_pts = [(-96, 16), (-64, 4), (64, 4), (96, 16), (92, 34), (52, 42), (-52, 42), (-92, 34)]
    crown_pts = [(-64, 14), (-62, -32), (-36, -62), (0, -68), (36, -62), (62, -32), (64, 14)]
    # Option A paper rim + shadow
    make_poly_shape(bowler, "BrimShd", brim_pts, ids, x=3.0, y=4.0, fill=SHADOW_CAST)
    make_poly_shape(bowler, "BrimRim", [(px * 1.05, py * 1.12) for (px, py) in brim_pts], ids, fill=PAPER_RIM, stroke=SCRAP_EDGE, stroke_w=1.0)
    make_poly_shape(bowler, "CrownRim", [(px * 1.06, py * 1.06) for (px, py) in crown_pts], ids, fill=PAPER_RIM, stroke=SCRAP_EDGE, stroke_w=1.0)
    # Dark charcoal bowler crown with curved engraved crosshatching + pasted yellowed newspaper clipping!
    crown_mask = ids.next()
    make_poly_shape(bowler, "CrownFill", crown_pts, ids, corner_radius=6.0, fill="FF34302C", stroke=INK, stroke_w=2.2)
    # Engraved curved crown sheen + fine crosshatching
    make_poly_shape(bowler, "CrownHighlight", [(16, -54), (40, -40), (48, -12)], ids, closed=False, stroke="FF5E564E", stroke_w=3.2)
    for hi, hy in enumerate((-44.0, -34.0, -24.0, -14.0)):
        make_poly_shape(bowler, f"CrownHatch_{hi}", [(20.0, hy), (52.0, hy + 8.0)], ids, closed=False, stroke=INK, stroke_w=1.2)
    # Pasted newspaper ransom patch across left crown!
    patch_pts = [(-56, -4), (-52, -36), (-12, -56), (4, -36), (-6, -2)]
    make_poly_shape(bowler, "CrownNewsPatch", patch_pts, ids, fill=NEWSPRINT_B, stroke=INK, stroke_w=1.5)
    for pi, py in enumerate((-42.0, -30.0, -18.0)):
        make_poly_shape(bowler, f"PatchCol_{pi}", [(-46.0, py), (-10.0, py - 2.0)], ids, closed=False, stroke=INK_SOFT, stroke_w=1.0, opacity=0.55)
    # Crimson broadsheet hatband with gilded top piping + brass split-pin studs!
    make_poly_shape(bowler, "HatBand", [(-64, 0), (64, 0), (64, 18), (-64, 18)], ids, fill=VERMILION, stroke=INK, stroke_w=1.8)
    make_poly_shape(bowler, "HatBandPipe", [(-62, 3), (62, 3)], ids, closed=False, stroke=BRASS_HI, stroke_w=1.5)
    make_poly_shape(bowler, "BrimFill", brim_pts, ids, corner_radius=4.0, fill="FF2C2824", stroke=INK, stroke_w=2.2)
    make_clipped_paper_grain(bowler, "BowlerGrain", paper_asset_id, crown_mask, ids, scale=0.65, opacity=0.35, y=-24.0)
    make_brass_brad(bowler, "BowlerBradL", ids, diameter=8.8, x=-42.0, y=9.0, rotation=-0.3)
    make_brass_brad(bowler, "BowlerBradR", ids, diameter=8.8, x=42.0, y=9.0, rotation=0.4)
    # Unpainted clip mask
    cm = ET.SubElement(bowler, "Shape", {"name": "CrownMask", "id": crown_mask})
    cpp = ET.SubElement(cm, "PointsPath", {"isClosed": "true", "isClockwise": "true", "name": "P", "id": ids.next()})
    for px, py in crown_pts:
        ET.SubElement(cpp, "StraightVertex", {"x": f"{px:.1f}", "y": f"{py:.1f}", "id": ids.next()})

    _reverse_visual_children(ctr)
    # Re-ensure spring topper renders cleanly IN FRONT of crown edge
    ctr.remove(spring_nd)
    ctr.insert(0, spring_nd)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "90", "loopValue": "loop", "name": "rbowler_idle", "id": ids.next()})
    add_double_track(a_idle, spring_id, 15, [(0, -0.06, "cubic", (0.3, 0, 0.5, 1)), (45, 0.08, "cubic", (0.3, 0, 0.5, 1)), (90, -0.06, "linear", None)], ids)
    add_double_track(a_idle, spring_id, 17, [(0, 1.0, "hold", None)], ids)
    for sid in slip_ids:
        add_double_track(a_idle, sid, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "36", "loopValue": "loop", "name": "rbowler_boing", "id": ids.next()})
    add_double_track(a_act, spring_id, 15, [(0, -0.34, "hold", None), (4, -0.34, "cubic", (0.04, 0, 0.14, 1)), (14, 0.36, "hold", None), (18, 0.36, "cubic", (0.04, 0, 0.14, 1)), (28, -0.26, "cubic", (0.06, 0, 0.18, 1)), (36, -0.34, "linear", None)], ids)
    add_double_track(a_act, spring_id, 17, [(0, 0.84, "cubic", (0.04, 0, 0.14, 1)), (10, 1.24, "hold", None), (16, 1.24, "cubic", (0.04, 0, 0.14, 1)), (26, 0.90, "cubic", (0.08, 0, 0.2, 1)), (36, 0.84, "linear", None)], ids)
    for idx, sid in enumerate(slip_ids):
        y0 = -56.0 if idx < 2 else -90.0
        add_double_track(a_act, sid, 14, [(0, y0, "cubic", (0.06, 0, 0.18, 1)), (24, y0 - 26.0, "hold", None), (36, y0 - 30.0, "linear", None)], ids)
        add_double_track(a_act, sid, 18, [(0, 0.0, "linear", None), (5, 0.98, "hold", None), (28, 0.92, "linear", None), (36, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "rbowler_rm_static", "id": ids.next()})
    add_double_track(a_rm, spring_id, 15, [(0, -0.06, "hold", None)], ids)
    add_double_track(a_rm, spring_id, 17, [(0, 1.0, "hold", None)], ids)
    for sid in slip_ids:
        add_double_track(a_rm, sid, 18, [(0, 0.0, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "RansomBowlerProtoSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "shocked", "deadlock", "victorious"),
        active_triggers=("shout", "convictionClash", "flipFlopWince"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )


def _build_sandwich_board_proto(root, fvm_id, finst_id, vm_props, pose_vals, paper_asset_id, ids, make_transition, make_vm_cond, add_double_track) -> None:
    """2. "VOTE FOR ME!" Broadsheet Sandwich-Board Outfit (Outfit slot)."""
    ab, _, sm_id, ctr = _make_component_artboard(root, "SandwichBoardProto", 260, 300, 2140, 320, fvm_id, finst_id, ids)

    board = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "12.0", "rotation": "0.0", "name": "SandwichBoardRoot", "id": ids.next()})
    board_id = board.get("id")
    # Leather shoulder straps + starched wing collar & bow tie at top
    make_poly_shape(board, "StrapL", [(-54, -124), (-34, -124), (-38, -68), (-58, -68)], ids, fill=WOOD_DARK, stroke=INK, stroke_w=2.0)
    make_poly_shape(board, "StrapR", [(34, -124), (54, -124), (58, -68), (38, -68)], ids, fill=WOOD_DARK, stroke=INK, stroke_w=2.0)
    make_poly_shape(board, "Collar", [(-28, -112), (28, -112), (22, -88), (-22, -88)], ids, fill=PAPER_RIM, stroke=INK, stroke_w=1.9)
    make_poly_shape(board, "BowTie", [(-18, -104), (0, -96), (18, -104), (18, -88), (0, -94), (-18, -88)], ids, fill=INK, stroke=INK, stroke_w=1.4)

    # Outer wooden board frame + Option A 2px paper rim + shadow
    frame_pts = [(-86, -86), (86, -86), (92, 106), (-92, 106)]
    make_poly_shape(board, "BoardShd", frame_pts, ids, x=4.0, y=5.0, fill=SHADOW_CAST)
    make_poly_shape(board, "BoardRim", [(-91, -91), (91, -91), (97, 111), (-97, 111)], ids, fill=PAPER_RIM, stroke=SCRAP_EDGE, stroke_w=1.1)
    make_poly_shape(board, "BoardWood", frame_pts, ids, fill=WOOD_MID, stroke=INK, stroke_w=2.4)
    # Pasted newsprint broadsheet poster inset
    poster_mask = ids.next()
    poster_pts = [(-74, -74), (74, -74), (78, 94), (-78, 94)]
    make_poly_shape(board, "PosterPaper", poster_pts, ids, fill=PAPER_CREAM, stroke=INK, stroke_w=1.8)
    # Bold vermilion masthead + woodblock "VOTE" + "FOR ME!" + ballot box!
    make_rect_shape(board, "MastheadRed", 136, 36, ids, x=0.0, y=-48.0, fill=VERMILION, stroke=INK, stroke_w=1.8)
    _draw_mini_word(board, "WordVote", "VOTE", 0.0, -48.0, letter_w=14.0, letter_h=20.0, col=PAPER_RIM, ids=ids, stroke_w=3.2)
    make_rect_shape(board, "RuleTop", 132, 3.0, ids, x=0.0, y=-22.0, fill=INK)
    _draw_mini_word(board, "WordForMe", "FOR ME!", 0.0, -2.0, letter_w=11.0, letter_h=17.5, col=INK, ids=ids, stroke_w=2.8)
    make_rect_shape(board, "RuleBot", 132, 2.5, ids, x=0.0, y=18.0, fill=INK)
    # Ballot checkbox stamp beneath headline
    make_rect_shape(board, "VoteBox", 28, 28, ids, x=-42.0, y=46.0, fill=PAPER_RIM, stroke=INK, stroke_w=2.0)
    make_poly_shape(board, "VoteX1", [(-52, 36), (-32, 56)], ids, closed=False, stroke=VERMILION, stroke_w=3.6)
    make_poly_shape(board, "VoteX2", [(-32, 36), (-52, 56)], ids, closed=False, stroke=VERMILION, stroke_w=3.6)
    for bi, by in enumerate((36.0, 46.0, 56.0)):
        make_rect_shape(board, f"BCol_{bi}", 74, 3.4, ids, x=18.0, y=by, fill=INK_SOFT)
    make_clipped_paper_grain(board, "BoardGrain", paper_asset_id, poster_mask, ids, scale=0.85, opacity=0.38, y=10.0)
    # 4 corner tarnished brass split-pin fasteners!
    for idx_b, (bx, by) in enumerate(((-68, -68), (68, -68), (-70, 86), (70, 86))):
        make_brass_brad(board, f"SBBrad_{idx_b}", ids, diameter=8.8, x=bx, y=by, rotation=0.3 * (idx_b - 1.5))

    # Hinged brass-pinned bottom surprise flap popping open on speaking/victorious ("100%!")
    flap = ET.SubElement(board, "Node", {"x": "-56.0", "y": "76.0", "rotation": "0.0", "scaleY": "0.15", "opacity": "0.0", "name": "SurpriseFlap", "id": ids.next()})
    flap_pts = [(0, -14), (118, -18), (122, 24), (-4, 22)]
    make_poly_shape(flap, "FlapShd", flap_pts, ids, x=3.0, y=4.0, fill=SHADOW_CAST)
    make_poly_shape(flap, "FlapRim", [(-4, -18), (122, -22), (126, 28), (-8, 26)], ids, fill=PAPER_RIM, stroke=SCRAP_EDGE, stroke_w=1.0)
    make_poly_shape(flap, "FlapCard", flap_pts, ids, fill=BRASS_HI, stroke=INK, stroke_w=1.9)
    _draw_mini_word(flap, "FlapTxt", "100%!", 58.0, 4.0, letter_w=12.5, letter_h=17.0, col=VERMILION, ids=ids, stroke_w=3.0)
    make_brass_brad(flap, "FlapPin", ids, diameter=8.5, x=4.0, y=2.0, rotation=-0.2)
    flap_id = flap.get("id")

    pm = ET.SubElement(board, "Shape", {"name": "PosterMask", "id": poster_mask})
    pp = ET.SubElement(pm, "PointsPath", {"isClosed": "true", "isClockwise": "true", "name": "P", "id": ids.next()})
    for px, py in poster_pts:
        ET.SubElement(pp, "StraightVertex", {"x": f"{px:.1f}", "y": f"{py:.1f}", "id": ids.next()})

    _reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "96", "loopValue": "loop", "name": "sboard_idle", "id": ids.next()})
    add_double_track(a_idle, board_id, 15, [(0, -0.025, "cubic", (0.3, 0, 0.5, 1)), (48, 0.025, "cubic", (0.3, 0, 0.5, 1)), (96, -0.025, "linear", None)], ids)
    add_double_track(a_idle, flap_id, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "sboard_campaign", "id": ids.next()})
    add_double_track(a_act, board_id, 15, [(0, -0.06, "cubic", (0.05, 0, 0.15, 1)), (12, 0.06, "hold", None), (16, 0.06, "cubic", (0.05, 0, 0.15, 1)), (36, -0.06, "cubic", (0.05, 0, 0.15, 1)), (48, -0.06, "linear", None)], ids)
    add_double_track(a_act, flap_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_act, flap_id, 17, [(0, 0.25, "cubic", (0.04, 0, 0.14, 1)), (8, 1.08, "hold", None), (30, 1.04, "cubic", (0.05, 0, 0.15, 1)), (42, 0.96, "cubic", (0.1, 0, 0.2, 1)), (48, 1.0, "linear", None)], ids)
    add_double_track(a_act, flap_id, 15, [(0, -0.18, "cubic", (0.04, 0, 0.14, 1)), (10, 0.08, "hold", None), (28, -0.04, "cubic", (0.06, 0, 0.18, 1)), (48, -0.18, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "sboard_rm_static", "id": ids.next()})
    add_double_track(a_rm, board_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, flap_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_rm, flap_id, 17, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_rm, flap_id, 15, [(0, -0.05, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "SandwichBoardProtoSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "victorious", "dancing"),
        active_triggers=("winFlourish", "pollSweepWin", "shout"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )


def _build_pork_barrel_proto(root, fvm_id, finst_id, vm_props, pose_vals, paper_asset_id, ids, make_transition, make_vm_cond, add_double_track) -> None:
    """3. Tammany Barrel-of-Pork Outfit (Outfit slot)."""
    ab, _, sm_id, ctr = _make_component_artboard(root, "PorkBarrelProto", 260, 300, 2430, 320, fvm_id, finst_id, ids)

    barrel = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "14.0", "scaleX": "1.0", "scaleY": "1.0", "name": "PorkBarrelRoot", "id": ids.next()})
    barrel_id = barrel.get("id")
    # Starched wing-collar & bow tie peeking out the top of the barrel!
    make_poly_shape(barrel, "PBCollar", [(-28, -118), (28, -118), (24, -90), (-24, -90)], ids, fill=PAPER_RIM, stroke=INK, stroke_w=1.9)
    make_poly_shape(barrel, "PBBowTie", [(-20, -106), (0, -98), (20, -106), (20, -90), (0, -96), (-20, -90)], ids, fill=INK, stroke=INK, stroke_w=1.5)

    # Bulging curved wooden barrel silhouette + Option A paper rim + shadow
    b_pts = [(-68, -88), (68, -88), (94, -22), (96, 32), (72, 102), (-72, 102), (-96, 32), (-94, -22)]
    b_mask = ids.next()
    make_poly_shape(barrel, "PBShd", b_pts, ids, x=4.0, y=5.0, fill=SHADOW_CAST)
    make_poly_shape(barrel, "PBRim", [(px * 1.05, py * 1.04) for (px, py) in b_pts], ids, fill=PAPER_RIM, stroke=SCRAP_EDGE, stroke_w=1.1)
    make_poly_shape(barrel, "PBOak", b_pts, ids, corner_radius=5.0, fill=WOOD_MID, stroke=INK, stroke_w=2.4)
    # Engraved oak stave vertical seams + wood grain hatch strokes
    for sx_top, sx_mid in ((-46, -62), (-22, -30), (0, 0), (22, 30), (46, 62)):
        make_poly_shape(barrel, f"Stave_{sx_top}", [(sx_top, -86), (sx_mid, 6), (sx_top, 100)], ids, closed=False, stroke=WOOD_DARK, stroke_w=1.8)
    # Two riveted dark-iron barrel hoops
    make_poly_shape(barrel, "HoopTop", [(-84, -58), (84, -58), (88, -40), (-88, -40)], ids, fill=IRON, stroke=INK, stroke_w=2.0)
    make_poly_shape(barrel, "HoopBot", [(-86, 52), (86, 52), (80, 70), (-80, 70)], ids, fill=IRON, stroke=INK, stroke_w=2.0)
    # Crimson suspenders with gleaming antique brass buckles!
    make_poly_shape(barrel, "SuspL", [(-52, -124), (-34, -124), (-44, 62), (-62, 62)], ids, fill=VERMILION, stroke=INK, stroke_w=1.9)
    make_poly_shape(barrel, "SuspR", [(34, -124), (52, -124), (62, 62), (44, 62)], ids, fill=VERMILION, stroke=INK, stroke_w=1.9)
    make_rect_shape(barrel, "BuckleL", 22, 16, ids, x=-52.0, y=54.0, fill=BRASS, stroke=INK, stroke_w=1.6)
    make_rect_shape(barrel, "BuckleR", 22, 16, ids, x=52.0, y=54.0, fill=BRASS, stroke=INK, stroke_w=1.6)
    # Stenciled woodblock "PORK" headline + paper grain
    _draw_mini_word(barrel, "WordPork", "PORK", 0.0, 4.0, letter_w=14.0, letter_h=22.0, col=INK, ids=ids, stroke_w=3.2)
    make_clipped_paper_grain(barrel, "PBGrain", paper_asset_id, b_mask, ids, scale=0.90, opacity=0.38, y=8.0)
    for idx_r, (rx, ry) in enumerate(((-72, -49), (0, -49), (72, -49), (-68, 61), (0, 61), (68, 61))):
        make_brass_brad(barrel, f"PBRivet_{idx_r}", ids, diameter=7.6, x=rx, y=ry, rotation=0.25 * idx_r)

    # Secret brass-pinned slush-fund plank door popping open with greenbacks & gold coins on smug/victorious!
    loot = ET.SubElement(barrel, "Node", {"x": "0.0", "y": "-84.0", "scaleY": "0.2", "opacity": "0.0", "name": "PorkLootBills", "id": ids.next()})
    for idx_b, (bx, brot, bcol) in enumerate(((-28, -0.35, EMERALD), (0, 0.04, EMERALD), (28, 0.32, EMERALD))):
        make_rect_shape(loot, f"Bill_{idx_b}", 24, 34, ids, x=bx, y=-18.0, rotation=brot, fill=bcol, stroke=INK, stroke_w=1.6)
        make_ellipse_shape(loot, f"BillSeal_{idx_b}", 10, 10, ids, x=bx, y=-18.0, fill=PAPER_CREAM, stroke=INK, stroke_w=1.0)
    make_ellipse_shape(loot, "CoinL", 16, 16, ids, x=-42, y=-8, fill=BRASS_HI, stroke=INK, stroke_w=1.6)
    make_ellipse_shape(loot, "CoinR", 16, 16, ids, x=42, y=-10, fill=BRASS_HI, stroke=INK, stroke_w=1.6)
    loot_id = loot.get("id")

    bm = ET.SubElement(barrel, "Shape", {"name": "PBMask", "id": b_mask})
    bpp = ET.SubElement(bm, "PointsPath", {"isClosed": "true", "isClockwise": "true", "name": "P", "id": ids.next()})
    for px, py in b_pts:
        ET.SubElement(bpp, "StraightVertex", {"x": f"{px:.1f}", "y": f"{py:.1f}", "id": ids.next()})

    _reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "96", "loopValue": "loop", "name": "pbarrel_idle", "id": ids.next()})
    add_double_track(a_idle, barrel_id, 16, [(0, 1.0, "cubic", (0.3, 0, 0.5, 1)), (48, 1.022, "cubic", (0.3, 0, 0.5, 1)), (96, 1.0, "linear", None)], ids)
    add_double_track(a_idle, loot_id, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "pbarrel_slush", "id": ids.next()})
    add_double_track(a_act, barrel_id, 16, [(0, 1.05, "cubic", (0.05, 0, 0.15, 1)), (12, 0.96, "hold", None), (16, 0.96, "cubic", (0.05, 0, 0.15, 1)), (32, 1.06, "cubic", (0.08, 0, 0.2, 1)), (48, 1.05, "linear", None)], ids)
    add_double_track(a_act, loot_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_act, loot_id, 14, [(0, -78.0, "cubic", (0.04, 0, 0.14, 1)), (10, -104.0, "hold", None), (28, -98.0, "cubic", (0.08, 0, 0.2, 1)), (48, -78.0, "linear", None)], ids)
    add_double_track(a_act, loot_id, 17, [(0, 0.4, "cubic", (0.04, 0, 0.14, 1)), (10, 1.12, "hold", None), (30, 1.0, "linear", None), (48, 0.4, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "pbarrel_rm_static", "id": ids.next()})
    add_double_track(a_rm, barrel_id, 16, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_rm, loot_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_rm, loot_id, 14, [(0, -96.0, "hold", None)], ids)
    add_double_track(a_rm, loot_id, 17, [(0, 1.0, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "PorkBarrelProtoSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("smug", "victorious", "dancing"),
        active_triggers=("winFlourish", "authenticMirror", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )


def _build_flipflop_pinwheel_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track) -> None:
    """4. Spinning `YES` / `NO` Flip-Flop Lapel Pinwheel (Lapel slot)."""
    ab, _, sm_id, ctr = _make_component_artboard(root, "FlipFlopPinwheelProto", 200, 240, 2720, 320, fvm_id, finst_id, ids)

    # Dual hanging campaign rosette ribbon tails behind the wheel
    make_poly_shape(ctr, "RibShd", [(-42, 46), (-8, 32), (-18, 102), (-46, 92)], ids, x=3.0, y=4.0, fill=SHADOW_CAST)
    make_poly_shape(ctr, "RibRimL", [(-45, 42), (-6, 30), (-15, 106), (-50, 95)], ids, fill=PAPER_RIM, stroke=SCRAP_EDGE, stroke_w=0.9)
    make_poly_shape(ctr, "RibL", [(-40, 44), (-10, 34), (-18, 98), (-32, 86), (-44, 92)], ids, fill=VERMILION, stroke=INK, stroke_w=1.8)
    make_poly_shape(ctr, "RibRimR", [(6, 30), (45, 42), (50, 95), (15, 106)], ids, fill=PAPER_RIM, stroke=SCRAP_EDGE, stroke_w=0.9)
    make_poly_shape(ctr, "RibR", [(10, 34), (40, 44), (44, 92), (32, 86), (18, 98)], ids, fill=PRUSSIAN, stroke=INK, stroke_w=1.8)

    # Brass rosette backing bezel
    make_ellipse_shape(ctr, "WheelRingShd", 118, 118, ids, x=3.0, y=-12.0, fill=SHADOW_CAST)
    make_ellipse_shape(ctr, "WheelRingRim", 122, 122, ids, y=-16.0, fill=PAPER_RIM, stroke=SCRAP_EDGE, stroke_w=1.0)
    make_ellipse_shape(ctr, "WheelRingBrass", 114, 114, ids, y=-16.0, fill=BRASS, stroke=INK, stroke_w=2.0)
    make_ellipse_shape(ctr, "WheelRingInner", 94, 94, ids, y=-16.0, fill=PAPER_CREAM, stroke=INK, stroke_w=1.5)

    # 4 spinning broadsheet cutout blades (`YES` vermilion / `NO` Prussian blue!)
    rotor = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "-16.0", "rotation": "0.0", "name": "FlipFlopRotor", "id": ids.next()})
    rotor_id = rotor.get("id")
    blade_base = [(0, 0), (-14, -18), (-28, -56), (4, -66), (16, -24)]
    for idx_b, (ang_deg, bcol, txt) in enumerate(((0, VERMILION, "YES"), (90, PRUSSIAN, "NO"), (180, VERMILION, "YES"), (270, PRUSSIAN, "NO"))):
        bn = ET.SubElement(rotor, "Node", {"rotation": f"{math.radians(ang_deg):.4f}", "name": f"Blade_{idx_b}", "id": ids.next()})
        make_poly_shape(bn, f"BladeRim_{idx_b}", [(px * 1.08, py * 1.06) for (px, py) in blade_base], ids, fill=PAPER_RIM, stroke=SCRAP_EDGE, stroke_w=0.9)
        make_poly_shape(bn, f"BladeFill_{idx_b}", blade_base, ids, fill=bcol, stroke=INK, stroke_w=1.9)
        _draw_mini_word(bn, f"BladeTxt_{idx_b}", txt, -5.0, -39.0, letter_w=5.5, letter_h=8.5, col=PAPER_RIM, ids=ids, stroke_w=1.7)
    # Center tarnished antique brass split-pin axle
    make_brass_brad(ctr, "PinwheelAxleBrad", ids, diameter=14.0, x=0.0, y=-16.0, rotation=0.35)

    # Motion spin lines outside bezel with Option A cream paper rims so they pop on dark & light stages!
    spin_fx = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "-16.0", "opacity": "0.0", "name": "PinwheelSpinArcs", "id": ids.next()})
    make_poly_shape(spin_fx, "ArcTLRim", [(-74, -22), (-68, -52), (-46, -70)], ids, closed=False, stroke=PAPER_RIM, stroke_w=5.6)
    make_poly_shape(spin_fx, "ArcTL", [(-74, -22), (-68, -52), (-46, -70)], ids, closed=False, stroke=INK, stroke_w=2.4)
    make_poly_shape(spin_fx, "ArcBRRim", [(74, 22), (68, 52), (46, 70)], ids, closed=False, stroke=PAPER_RIM, stroke_w=5.6)
    make_poly_shape(spin_fx, "ArcBR", [(74, 22), (68, 52), (46, 70)], ids, closed=False, stroke=INK, stroke_w=2.4)
    spin_fx_id = spin_fx.get("id")

    _reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "96", "loopValue": "loop", "name": "ffpin_idle", "id": ids.next()})
    add_double_track(a_idle, rotor_id, 15, [(0, -0.18, "cubic", (0.3, 0, 0.5, 1)), (48, 0.22, "cubic", (0.3, 0, 0.5, 1)), (96, -0.18, "linear", None)], ids)
    add_double_track(a_idle, spin_fx_id, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "32", "loopValue": "loop", "name": "ffpin_whirl", "id": ids.next()})
    add_double_track(a_act, rotor_id, 15, [(0, 0.0, "cubic", (0.08, 0, 0.20, 1)), (16, 3.1416, "cubic", (0.08, 0, 0.20, 1)), (32, 6.2832, "linear", None)], ids)
    add_double_track(a_act, spin_fx_id, 18, [(0, 0.95, "hold", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "ffpin_rm_static", "id": ids.next()})
    add_double_track(a_rm, rotor_id, 15, [(0, 0.35, "hold", None)], ids)
    add_double_track(a_rm, spin_fx_id, 18, [(0, 0.0, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "FlipFlopPinwheelProtoSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "deadlock", "shocked"),
        active_triggers=("flipFlopWince", "convictionClash", "shout"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )


def _build_pinocchio_nose_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track) -> None:
    """5. Pinocchio Lie-Meter Telescoping Nose (Nose slot)."""
    ab, _, sm_id, ctr = _make_component_artboard(root, "PinocchioNoseProto", 280, 160, 2980, 320, fvm_id, finst_id, ids)

    # Mounted at right base (pointing forward -x in Rive -> forward right in mirrored Wardrobe!)
    anchor = ET.SubElement(ctr, "Node", {"x": "96.0", "y": "14.0", "name": "LieMeterBase", "id": ids.next()})

    # Segment 3 (outermost telescoping ruler tip + spring-mounted brass knocker ball!)
    seg3 = ET.SubElement(anchor, "Node", {"x": "-40.0", "y": "0.0", "name": "LieSeg3", "id": ids.next()})
    s3_id = seg3.get("id")
    make_rect_shape(seg3, "S3Rim", 72, 22, ids, x=-34, y=0, radius=3, fill=PAPER_RIM, stroke=SCRAP_EDGE, stroke_w=0.9)
    make_rect_shape(seg3, "S3Wood", 66, 15, ids, x=-34, y=0, radius=2, fill=WOOD_HI, stroke=INK, stroke_w=1.8)
    for tx in (-12, -24, -36, -48, -58):
        make_poly_shape(seg3, f"Tick3_{abs(tx)}", [(tx, -7), (tx, -1)], ids, closed=False, stroke=INK, stroke_w=1.4)
    # Spring-boinging brass bell-knocker atop nose tip!
    tip_bell = ET.SubElement(seg3, "Node", {"x": "-58.0", "y": "-8.0", "rotation": "0.0", "name": "LieTipSpring", "id": ids.next()})
    make_poly_shape(tip_bell, "BellCoil", [(0, 0), (-7, -8), (7, -16), (-7, -24), (5, -32), (0, -38)], ids, closed=False, stroke=BRASS_DARK, stroke_w=2.8)
    make_ellipse_shape(tip_bell, "BellBallRim", 22, 22, ids, y=-44, fill=PAPER_RIM)
    make_ellipse_shape(tip_bell, "BellBall", 17, 17, ids, y=-44, fill=BRASS, stroke=INK, stroke_w=1.8)
    make_ellipse_shape(tip_bell, "BellHi", 5, 5, ids, x=-3, y=-47, fill=BRASS_HI)
    bell_id = tip_bell.get("id")

    # Segment 2 (middle telescoping ruler barrel + brass ferrule)
    seg2 = ET.SubElement(anchor, "Node", {"x": "-24.0", "y": "0.0", "name": "LieSeg2", "id": ids.next()})
    s2_id = seg2.get("id")
    make_rect_shape(seg2, "S2Rim", 76, 27, ids, x=-36, y=0, radius=3, fill=PAPER_RIM, stroke=SCRAP_EDGE, stroke_w=0.9)
    make_rect_shape(seg2, "S2Wood", 70, 20, ids, x=-36, y=0, radius=2, fill=WOOD_MID, stroke=INK, stroke_w=1.9)
    make_rect_shape(seg2, "S2Ferrule", 10, 22, ids, x=-67, y=0, fill=BRASS, stroke=INK, stroke_w=1.6)
    for tx in (-16, -28, -40, -52):
        make_poly_shape(seg2, f"Tick2_{abs(tx)}", [(tx, -9), (tx, -2)], ids, closed=False, stroke=INK, stroke_w=1.5)

    # Segment 1 (root wooden nose socket + brass mounting flange + brass split-pin)
    make_rect_shape(anchor, "S1Rim", 74, 32, ids, x=-32, y=0, radius=4, fill=PAPER_RIM, stroke=SCRAP_EDGE, stroke_w=1.0)
    make_rect_shape(anchor, "S1Wood", 68, 25, ids, x=-32, y=0, radius=3, fill=WOOD_DARK, stroke=INK, stroke_w=2.0)
    make_rect_shape(anchor, "S1Ferrule", 11, 27, ids, x=-63, y=0, fill=BRASS, stroke=INK, stroke_w=1.7)
    make_brass_brad(anchor, "LieRootBrad", ids, diameter=9.5, x=-6.0, y=0.0, rotation=0.25)

    _reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "90", "loopValue": "loop", "name": "pino_idle", "id": ids.next()})
    add_double_track(a_idle, s2_id, 13, [(0, -14.0, "hold", None)], ids)
    add_double_track(a_idle, s3_id, 13, [(0, -24.0, "hold", None)], ids)
    add_double_track(a_idle, bell_id, 15, [(0, -0.05, "cubic", (0.3, 0, 0.5, 1)), (45, 0.06, "cubic", (0.3, 0, 0.5, 1)), (90, -0.05, "linear", None)], ids)

    # Stepped 3-stage telescoping LIE-METER extension!
    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "pino_extend", "id": ids.next()})
    add_double_track(a_act, s2_id, 13, [(0, -16.0, "cubic", (0.04, 0, 0.14, 1)), (8, -56.0, "hold", None), (34, -56.0, "cubic", (0.06, 0, 0.18, 1)), (48, -16.0, "linear", None)], ids)
    add_double_track(a_act, s3_id, 13, [(0, -26.0, "hold", None), (8, -26.0, "cubic", (0.04, 0, 0.14, 1)), (16, -114.0, "hold", None), (34, -114.0, "cubic", (0.06, 0, 0.18, 1)), (48, -26.0, "linear", None)], ids)
    add_double_track(a_act, bell_id, 15, [(0, 0.0, "hold", None), (16, 0.48, "cubic", (0.04, 0, 0.14, 1)), (22, -0.42, "cubic", (0.05, 0, 0.15, 1)), (28, 0.30, "cubic", (0.06, 0, 0.18, 1)), (36, -0.18, "cubic", (0.1, 0, 0.25, 1)), (48, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "pino_rm_static", "id": ids.next()})
    add_double_track(a_rm, s2_id, 13, [(0, -54.0, "hold", None)], ids)
    add_double_track(a_rm, s3_id, 13, [(0, -108.0, "hold", None)], ids)
    add_double_track(a_rm, bell_id, 15, [(0, 0.14, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "PinocchioNoseProtoSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "deadlock", "shocked"),
        active_triggers=("flipFlopWince", "shout", "convictionClash"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )


def _build_chain_monocle_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track) -> None:
    """6. Pop-Off Chain Monocle (Glasses slot)."""
    ab, _, sm_id, ctr = _make_component_artboard(root, "ChainMonocleProto", 240, 240, 3300, 320, fvm_id, finst_id, ids)

    # Cheek brass eyelet anchor on lower-left + draped brass chain
    make_brass_brad(ctr, "MonocleCheekStud", ids, diameter=9.5, x=-56.0, y=54.0, rotation=0.2)
    chain_nd = ET.SubElement(ctr, "Node", {"x": "-56.0", "y": "54.0", "rotation": "0.0", "name": "MonocleChain", "id": ids.next()})
    chain_id = chain_nd.get("id")
    # 7 articulated brass links curving from cheek eyelet up toward the monocle lug
    link_pts = [(0, 0), (14, 16), (34, 24), (56, 22), (76, 12), (92, -6), (102, -26)]
    make_poly_shape(chain_nd, "ChainLinkShd", link_pts, ids, x=2.0, y=3.0, closed=False, stroke=SHADOW_CAST, stroke_w=5.0)
    make_poly_shape(chain_nd, "ChainLinkInk", link_pts, ids, closed=False, stroke=INK, stroke_w=5.0)
    make_poly_shape(chain_nd, "ChainLinkGold", link_pts, ids, closed=False, stroke=BRASS, stroke_w=2.4)
    for idx_l, (lx, ly) in enumerate(link_pts[1:-1]):
        make_ellipse_shape(chain_nd, f"LinkRing_{idx_l}", 7.0, 5.0, ids, x=lx, y=ly, rotation=0.4, fill=BRASS_HI, stroke=INK, stroke_w=1.2)

    # Pop-off monocle lens node
    lens = ET.SubElement(ctr, "Node", {"x": "22.0", "y": "-18.0", "rotation": "0.0", "name": "MonocleLens", "id": ids.next()})
    lens_id = lens.get("id")
    make_ellipse_shape(lens, "LensShd", 78, 78, ids, x=3.0, y=4.0, fill=SHADOW_CAST)
    make_ellipse_shape(lens, "LensRimPaper", 82, 82, ids, fill=PAPER_RIM, stroke=SCRAP_EDGE, stroke_w=1.0)
    make_ellipse_shape(lens, "LensGlass", 66, 66, ids, fill=GLASS_TINT, stroke=None)
    make_poly_shape(lens, "LensSheen1", [(-20, -18), (-4, -26), (18, 12), (4, 20)], ids, fill=PAPER_RIM, opacity=0.72)
    make_poly_shape(lens, "LensSheen2", [(-24, -4), (-16, -9), (-2, 16), (-10, 20)], ids, fill=PAPER_RIM, opacity=0.58)
    make_ellipse_shape(lens, "LensBrassRing", 72, 72, ids, fill=None, stroke=BRASS, stroke_w=7.2)
    make_ellipse_shape(lens, "LensInkOut", 76, 76, ids, fill=None, stroke=INK, stroke_w=2.0)
    make_ellipse_shape(lens, "LensInkIn", 64, 64, ids, fill=None, stroke=INK, stroke_w=1.6)
    make_ellipse_shape(lens, "LensLug", 12, 12, ids, x=24, y=30, fill=BRASS_HI, stroke=INK, stroke_w=1.6)

    # Comic pop-burst lines with Option A cream rims when monocle leaps off the eye!
    pop_fx = ET.SubElement(ctr, "Node", {"x": "18.0", "y": "-24.0", "opacity": "0.0", "name": "MonoclePopSparks", "id": ids.next()})
    pop_id = pop_fx.get("id")
    for idx_p, (p0, p1) in enumerate((((-48, -28), (-68, -42)), ((-44, 6), (-68, 12)), ((26, -54), (42, -72)))):
        make_poly_shape(pop_fx, f"PopRayRim_{idx_p}", [p0, p1], ids, closed=False, stroke=PAPER_RIM, stroke_w=5.8)
        make_poly_shape(pop_fx, f"PopRay_{idx_p}", [p0, p1], ids, closed=False, stroke=INK, stroke_w=2.6)

    _reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "90", "loopValue": "loop", "name": "monocle_idle", "id": ids.next()})
    add_double_track(a_idle, lens_id, 13, [(0, 22.0, "hold", None)], ids)
    add_double_track(a_idle, lens_id, 14, [(0, -18.0, "cubic", (0.3, 0, 0.5, 1)), (45, -16.0, "cubic", (0.3, 0, 0.5, 1)), (90, -18.0, "linear", None)], ids)
    add_double_track(a_idle, lens_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_idle, chain_id, 15, [(0, 0.0, "cubic", (0.3, 0, 0.5, 1)), (45, 0.03, "cubic", (0.3, 0, 0.5, 1)), (90, 0.0, "linear", None)], ids)
    add_double_track(a_idle, chain_id, 16, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_idle, pop_id, 18, [(0, 0.0, "hold", None)], ids)

    # Dramatic pop-off & tautly connected dangling brass chain swing (chain endpoint tracks monocle lug!)
    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "monocle_pop_swing", "id": ids.next()})
    add_double_track(a_act, lens_id, 13, [(0, 22.0, "cubic", (0.04, 0, 0.14, 1)), (7, 48.0, "hold", None), (18, 44.0, "cubic", (0.12, 0, 0.28, 1)), (32, 16.0, "cubic", (0.15, 0, 0.35, 1)), (48, 22.0, "linear", None)], ids)
    add_double_track(a_act, lens_id, 14, [(0, -18.0, "cubic", (0.04, 0, 0.14, 1)), (7, -42.0, "hold", None), (18, 24.0, "cubic", (0.12, 0, 0.28, 1)), (32, 34.0, "cubic", (0.15, 0, 0.35, 1)), (48, -18.0, "linear", None)], ids)
    add_double_track(a_act, lens_id, 15, [(0, 0.0, "cubic", (0.05, 0, 0.15, 1)), (8, 0.38, "cubic", (0.12, 0, 0.28, 1)), (24, -0.32, "cubic", (0.15, 0, 0.35, 1)), (48, 0.0, "linear", None)], ids)
    # Chain rotates UP (-0.28) & stretches (1.18) cleanly to reach the popped lug at f7..12, then swings down (+0.42) to catch the dangling lug!
    add_double_track(a_act, chain_id, 15, [(0, 0.0, "cubic", (0.04, 0, 0.14, 1)), (7, -0.26, "hold", None), (18, 0.36, "cubic", (0.12, 0, 0.28, 1)), (32, 0.56, "cubic", (0.15, 0, 0.35, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, chain_id, 16, [(0, 1.0, "cubic", (0.04, 0, 0.14, 1)), (7, 1.18, "hold", None), (18, 1.08, "cubic", (0.12, 0, 0.28, 1)), (32, 0.88, "cubic", (0.15, 0, 0.35, 1)), (48, 1.0, "linear", None)], ids)
    add_double_track(a_act, pop_id, 18, [(0, 0.0, "linear", None), (3, 1.0, "hold", None), (16, 0.0, "hold", None), (48, 0.0, "hold", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "monocle_rm_static", "id": ids.next()})
    add_double_track(a_rm, lens_id, 13, [(0, 44.0, "hold", None)], ids)
    add_double_track(a_rm, lens_id, 14, [(0, -34.0, "hold", None)], ids)
    add_double_track(a_rm, lens_id, 15, [(0, 0.22, "hold", None)], ids)
    add_double_track(a_rm, chain_id, 15, [(0, -0.22, "hold", None)], ids)
    add_double_track(a_rm, chain_id, 16, [(0, 1.14, "hold", None)], ids)
    add_double_track(a_rm, pop_id, 18, [(0, 0.95, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "ChainMonocleProtoSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("shocked", "defeated"),
        active_triggers=("loseWince", "flipFlopWince"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )


def _spiral_points(turns: float = 3.2, max_r: float = 28.0, steps: int = 44) -> list[tuple[float, float]]:
    pts: list[tuple[float, float]] = []
    for i in range(steps + 1):
        t = i / float(steps)
        ang = t * turns * 2.0 * math.pi
        rad = t * max_r
        pts.append((math.cos(ang) * rad, math.sin(ang) * rad))
    return pts


def _build_hypno_specs_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track) -> None:
    """7. Hypno-Swirl Campaign Spectacles (Glasses slot)."""
    ab, _, sm_id, ctr = _make_component_artboard(root, "HypnoSpecsProto", 240, 160, 3580, 320, fvm_id, finst_id, ids)

    # Top antique brass brow bar + tortoise-shell spectacle frame rim
    make_poly_shape(ctr, "SpecsShd", [(-88, -8), (-46, -40), (46, -40), (88, -8), (82, 34), (-82, 34)], ids, x=3.0, y=4.0, fill=SHADOW_CAST)
    make_poly_shape(ctr, "BrowBar", [(-48, -32), (-36, -44), (36, -44), (48, -32), (38, -26), (-38, -26)], ids, fill=PAPER_CREAM, stroke=INK, stroke_w=2.0)
    make_poly_shape(ctr, "Bridge", [(-16, -2), (16, -2), (14, 8), (-14, 8)], ids, fill=TORT_FRAME, stroke=INK, stroke_w=1.8)

    spiral_ids: list[str] = []
    spts = _spiral_points(turns=3.2, max_r=28.0, steps=32)
    for side_tag, sx in (("L", -46.0), ("R", 46.0)):
        eye_nd = ET.SubElement(ctr, "Node", {"x": f"{sx:.1f}", "y": "4.0", "name": f"HypnoEye_{side_tag}", "id": ids.next()})
        mask_id = ids.next()
        # Option A paper rim + parchment backing inside lens
        make_ellipse_shape(eye_nd, f"RimPaper_{side_tag}", 84, 84, ids, fill=PAPER_RIM, stroke=SCRAP_EDGE, stroke_w=1.0)
        make_ellipse_shape(eye_nd, f"LensBase_{side_tag}", 68, 68, ids, fill=PAPER_CREAM, stroke=None)
        # Counter-rotating Archimedean woodcut hypno-spiral clipped strictly inside the lens!
        sp_nd = ET.SubElement(eye_nd, "Node", {"rotation": "0.0", "name": f"HypnoSpiral_{side_tag}", "id": ids.next()})
        make_poly_shape(sp_nd, f"SpiralInk_{side_tag}", spts, ids, closed=False, stroke=INK, stroke_w=3.2, clip_source_id=mask_id)
        spiral_ids.append(sp_nd.get("id"))  # type: ignore[arg-type]
        # Tortoiseshell & brass outer spectacle ring
        make_ellipse_shape(eye_nd, f"FrameTort_{side_tag}", 74, 74, ids, fill=None, stroke=TORT_FRAME, stroke_w=8.5)
        make_ellipse_shape(eye_nd, f"FrameBrass_{side_tag}", 74, 74, ids, fill=None, stroke=BRASS, stroke_w=2.4)
        make_ellipse_shape(eye_nd, f"FrameOut_{side_tag}", 82, 82, ids, fill=None, stroke=INK, stroke_w=2.0)
        make_ellipse_shape(eye_nd, f"FrameIn_{side_tag}", 66, 66, ids, fill=None, stroke=INK, stroke_w=1.8)
        # Unpainted lens clip mask
        msh = ET.SubElement(eye_nd, "Shape", {"name": f"LensClip_{side_tag}", "id": mask_id})
        ET.SubElement(msh, "Ellipse", {"width": "64.0", "height": "64.0", "originX": "0.5", "originY": "0.5", "name": "P", "id": ids.next()})

    make_brass_brad(ctr, "SpecsRivL", ids, diameter=6.8, x=-34.0, y=-34.0)
    make_brass_brad(ctr, "SpecsRivR", ids, diameter=6.8, x=34.0, y=-34.0)

    _reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "120", "loopValue": "loop", "name": "hypno_idle", "id": ids.next()})
    add_double_track(a_idle, spiral_ids[0], 15, [(0, 0.0, "linear", None), (120, 6.2832, "linear", None)], ids)
    add_double_track(a_idle, spiral_ids[1], 15, [(0, 0.0, "linear", None), (120, -6.2832, "linear", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "30", "loopValue": "loop", "name": "hypno_overdrive", "id": ids.next()})
    add_double_track(a_act, spiral_ids[0], 15, [(0, 0.0, "linear", None), (30, 6.2832, "linear", None)], ids)
    add_double_track(a_act, spiral_ids[1], 15, [(0, 0.0, "linear", None), (30, -6.2832, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "hypno_rm_static", "id": ids.next()})
    add_double_track(a_rm, spiral_ids[0], 15, [(0, 0.4, "hold", None)], ids)
    add_double_track(a_rm, spiral_ids[1], 15, [(0, -0.4, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "HypnoSpecsProtoSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "smug", "victorious", "dancing"),
        active_triggers=("authenticMirror", "winFlourish", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )


# =============================================================================
# MAIN ENTRY POINT (Step 15 of `build_modular_rig.py`)
# =============================================================================

def apply_v10_wave2_collage(
    *,
    root: ET.Element,
    candidate_ab: ET.Element,
    face_vm: ET.Element,
    face_inst: ET.Element,
    cand_vm: ET.Element,
    pose_value_ids: dict[str, str],
    cand_pose_prop: str,
    cand_rm_prop: str,
    ids,
    find_by_name,
    find_parent,
    make_transition,
    make_vm_cond,
    add_double_track,
    include_wave2_protos: bool = False,
) -> None:
    del find_parent
    cand_vm_id = cand_vm.get("id")
    fvm_id = face_vm.get("id")
    finst_id = face_inst.get("id")
    assert cand_vm_id and fvm_id and finst_id

    vm_props = {ch.get("name"): ch.get("id") for ch in face_vm if ch.tag.startswith("ViewModelProperty") and ch.get("name") and ch.get("id")}
    paper_asset_id = find_by_name(root, "ImageAsset", "v9_paper_grain").get("id")
    assert paper_asset_id

    # 1. Dynamic Cutout Paper-Flex Shadow Layer
    _build_paper_flex_shadow_layer(
        candidate_ab, cand_vm_id, cand_pose_prop, cand_rm_prop, pose_value_ids,
        ids, find_by_name, make_transition, make_vm_cond, add_double_track,
    )

    # 2. Mirror-Safe 1920s Newspaper & "Riddler"-Style Ransom-Note Collage FX (+ Press Fedora & Extra Gazette unmirroring)
    _build_mirror_safe_ransom_fx(
        candidate_ab, cand_vm, cand_vm_id, cand_pose_prop, cand_rm_prop, pose_value_ids,
        ids, find_by_name, make_transition, make_vm_cond, add_double_track,
    )

    # 3. Full Material-Protected `SlotTint` Rollout across ALL remaining Hats, Glasses, Lapels, Hair & Legs
    _roll_out_material_protected_tints(candidate_ab, cand_vm, cand_vm_id, ids, find_by_name)

    # 4. Optional preview-only Wave 2 prototype artboards (stripped from shipping candidate.riv by default so
    #    shipping candidate.riv stays < 1.80 MB with zero dead artboards until the Hybrid Gouache Catalog PR!)
    if include_wave2_protos:
        _build_ransom_bowler_proto(root, fvm_id, finst_id, vm_props, pose_value_ids, paper_asset_id, ids, make_transition, make_vm_cond, add_double_track)
        _build_sandwich_board_proto(root, fvm_id, finst_id, vm_props, pose_value_ids, paper_asset_id, ids, make_transition, make_vm_cond, add_double_track)
        _build_pork_barrel_proto(root, fvm_id, finst_id, vm_props, pose_value_ids, paper_asset_id, ids, make_transition, make_vm_cond, add_double_track)
        _build_flipflop_pinwheel_proto(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
        _build_pinocchio_nose_proto(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
        _build_chain_monocle_proto(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
        _build_hypno_specs_proto(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)

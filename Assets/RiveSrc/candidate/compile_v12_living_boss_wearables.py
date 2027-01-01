#!/usr/bin/env python3
"""Living Shipping Boss & Season 1 Wearables (`V12BossWearablesLayer` — 0 Extra Artboards!).

Brings 12 iconic shipping & Party Boss wearables to life directly inside their existing `Candidate`
slot nodes with ZERO extra artboards, ~16 KB RML, seamless loops (`f0 == fN`), and 0.0000% Reduce
Motion pixel drift:

  1.  `clockwork_antlers` (Sabrinta Carpetbags / Duke Beauregard): Outer-branch counter-rotating
      8-tooth riveted brass cogwheels, ticking antler clock hands, and escapement spark ticks.
  2.  `opera_crown` (Boss Gilt): Four twinkling 4-point faceted ruby/gold jewel glints.
  3.  `brass_monocle_fob` (Yeffery Bozos): Pendulum sway + ticking pocket-watch hand + rim glint.
  4.  `aviator_goggles` (Yeffery Bozos): Clipped sweeping diagonal glass sheen + brass rim spark.
  5.  `gilded_gavel` (Buster Slutes): Emphatic miniature gavel tap bob + brass strike starlight.
  6.  `filibuster_laurel`: Imperial breeze rustle + 4 cascading golden olive-leaf shimmer glints.
  7.  `powdered_wig`: Pompous curl bob + rising translucent cut-paper ivory talcum-powder motes.
  8.  `satin_scarf`: Collar-anchored silk drape sway + shimmering embossed gold cameo glints.
  9.  `velvet_bow` (Sabrinta Carpetbags): Jaunty plush bow flutter + ruby-gold knot highlight glints.
  10. `gilded_fez` (Tuckerson Cuckerson): Swinging braided golden silk tassel + gold chevron glints.
  11. `brass_key` (Tuckerson Cuckerson): Hinged lapel pendulum sway + emerald bow & brass ward glints.
  12. `straw_boater` (Ingalls Milderer): Fluttering prairie-breeze hatband tail ribbons + straw glint.
"""

from __future__ import annotations

import math
import xml.etree.ElementTree as ET

INK = "FF1A1715"
PAPER_RIM = "FFF5EEDF"
POWDER_IVORY = "DDF6EFE0"
BRASS_HI = "FFE6C56B"
BRASS_MID = "FFC99B3B"
BRASS_DK = "FF7A5A1E"
RUBY_HI = "FFFFB6A8"
CRIMSON = "FF9C2925"
NAVY = "FF1F2B42"
EMERALD_HI = "FF6BE09E"
GOLD_GLINT = "FFFFF2C2"
GLASS_SHEEN = "88FFF8E6"

BOSS_WEARABLE_LAYER_NAME = "V12BossWearablesLayer"
BOSS_WEARABLE_ANIM_NAMES = {
    "v12_boss_w_idle",
    "v12_boss_w_active",
    "v12_boss_w_rm",
}
BOSS_WEARABLE_OVERLAY_NAMES = {
    "V12Living_AntlerL",
    "V12Living_AntlerR",
    "V12Living_OperaCrown",
    "V12Living_Goggles",
    "V12Living_FobOverlay",
    "V12Living_GavelOverlay",
    "V12Living_LaurelOverlay",
    "V12Living_WigPowder",
    "V12Living_ScarfOverlay",
    "V12Living_BowOverlay",
    "V12Living_FezOverlay",
    "V12Living_KeyOverlay",
    "V12Living_BoaterOverlay",
}
BOSS_WEARABLE_WRAP_NAMES = (
    "V12Living_FobSwayWrap",
    "V12Living_GavelSwayWrap",
    "V12Living_LaurelWrap",
    "V12Living_WigBackWrap",
    "V12Living_ScarfWrap",
    "V12Living_BowWrap",
    "V12Living_KeyWrap",
)


def _poly(
    parent: ET.Element,
    name: str,
    pts: list[tuple[float, float]],
    ids,
    *,
    x: float = 0.0,
    y: float = 0.0,
    closed: bool = True,
    fill: str | None = None,
    stroke: str | None = None,
    stroke_w: float = 1.6,
    clip_source_id: str | None = None,
) -> ET.Element:
    sh = ET.SubElement(parent, "Shape", {"x": f"{x:.2f}", "y": f"{y:.2f}", "name": name, "id": ids.next()})
    pp = ET.SubElement(
        sh,
        "PointsPath",
        {"isClosed": "true" if closed else "false", "name": f"{name}P", "id": ids.next()},
    )
    for idx, (px, py) in enumerate(pts):
        ET.SubElement(pp, "StraightVertex", {"x": f"{px:.2f}", "y": f"{py:.2f}", "name": f"v{idx}", "id": ids.next()})
    if fill:
        fl = ET.SubElement(sh, "Fill", {"name": "Fill", "id": ids.next()})
        ET.SubElement(fl, "SolidColor", {"colorValue": fill, "name": "Color", "id": ids.next()})
    if stroke:
        st = ET.SubElement(
            sh,
            "Stroke",
            {"thickness": f"{stroke_w:.2f}", "cap": "round", "join": "round", "name": "Stroke", "id": ids.next()},
        )
        ET.SubElement(st, "SolidColor", {"colorValue": stroke, "name": "Color", "id": ids.next()})
    if clip_source_id:
        ET.SubElement(sh, "ClippingShape", {"sourceId": clip_source_id, "name": "Clip", "id": ids.next()})
    return sh


def _ellipse(
    parent: ET.Element,
    name: str,
    w: float,
    h: float,
    ids,
    *,
    x: float = 0.0,
    y: float = 0.0,
    fill: str | None = None,
    stroke: str | None = None,
    stroke_w: float = 1.5,
    shape_id: str | None = None,
) -> ET.Element:
    sh = ET.SubElement(parent, "Shape", {"x": f"{x:.2f}", "y": f"{y:.2f}", "name": name, "id": shape_id or ids.next()})
    ET.SubElement(
        sh,
        "Ellipse",
        {"width": f"{w:.2f}", "height": f"{h:.2f}", "originX": "0.5", "originY": "0.5", "name": f"{name}E", "id": ids.next()},
    )
    if fill:
        fl = ET.SubElement(sh, "Fill", {"name": "Fill", "id": ids.next()})
        ET.SubElement(fl, "SolidColor", {"colorValue": fill, "name": "Color", "id": ids.next()})
    if stroke:
        st = ET.SubElement(
            sh,
            "Stroke",
            {"thickness": f"{stroke_w:.2f}", "cap": "round", "join": "round", "name": "Stroke", "id": ids.next()},
        )
        ET.SubElement(st, "SolidColor", {"colorValue": stroke, "name": "Color", "id": ids.next()})
    return sh


def _make_gear_node(parent: ET.Element, name: str, x: float, y: float, outer_r: float, teeth: int, ids) -> str:
    """Creates a crisp 1920s hand-inked brass cogwheel node centered at (x, y) (front-to-back child order)."""
    nd = ET.SubElement(parent, "Node", {"x": f"{x:.2f}", "y": f"{y:.2f}", "rotation": "0.0", "name": name, "id": ids.next()})
    _ellipse(nd, f"{name}Pin", outer_r * 0.42, outer_r * 0.42, ids, fill=PAPER_RIM, stroke=INK, stroke_w=1.2)
    _ellipse(nd, f"{name}Hub", outer_r * 0.86, outer_r * 0.86, ids, fill=BRASS_DK, stroke=INK, stroke_w=1.3)
    pts: list[tuple[float, float]] = []
    inner_r = outer_r * 0.72
    step = (2.0 * math.pi) / teeth
    for t in range(teeth):
        a0 = t * step
        for frac, rad in ((0.08, inner_r), (0.24, outer_r), (0.52, outer_r), (0.68, inner_r)):
            ang = a0 + frac * step
            pts.append((math.cos(ang) * rad, math.sin(ang) * rad))
    _poly(nd, f"{name}Teeth", pts, ids, fill=BRASS_HI, stroke=INK, stroke_w=1.5)
    return nd.get("id")  # type: ignore[return-value]


def _make_glint_star(parent: ET.Element, name: str, x: float, y: float, radius: float, ids, fill: str = GOLD_GLINT) -> str:
    """Creates a 4-point editorial cut-paper sparkle glint star."""
    nd = ET.SubElement(
        parent,
        "Node",
        {"x": f"{x:.2f}", "y": f"{y:.2f}", "rotation": "0.0", "scaleX": "0.7", "scaleY": "0.7", "opacity": "0.0", "name": name, "id": ids.next()},
    )
    pts: list[tuple[float, float]] = []
    for k in range(8):
        ang = k * (math.pi / 4.0)
        rad = radius if k % 2 == 0 else radius * 0.28
        pts.append((math.cos(ang) * rad, math.sin(ang) * rad))
    _poly(nd, f"{name}Fill", pts, ids, fill=fill, stroke=INK, stroke_w=1.2)
    return nd.get("id")  # type: ignore[return-value]


def _wrap_node_for_sway(target_nd: ET.Element, wrap_name: str, px: float, py: float, ids) -> ET.Element:
    """Wraps all existing children of `target_nd` inside a sway pivot at `(px, py)` preserving visual positions."""
    kids = list(target_nd)
    wrap = ET.Element("Node", {"x": f"{px:.1f}", "y": f"{py:.1f}", "rotation": "0.0", "scaleX": "1.0", "scaleY": "1.0", "name": wrap_name, "id": ids.next()})
    for ch in kids:
        target_nd.remove(ch)
        cx = float(ch.get("x", "0.0")) - px
        cy = float(ch.get("y", "0.0")) - py
        ch.set("x", f"{cx:.1f}")
        ch.set("y", f"{cy:.1f}")
        wrap.append(ch)
    target_nd.append(wrap)
    return wrap


def strip_v12_living_boss_wearables(
    candidate_ab: ET.Element,
    find_parent,
) -> None:
    """Idempotently removes all V12Living_* overlays, sway wrappers, animations, and V12BossWearablesLayer."""
    for nd in [el for el in candidate_ab.iter("Node") if el.get("name", "") in BOSS_WEARABLE_OVERLAY_NAMES]:
        find_parent(candidate_ab, nd).remove(nd)

    for wname in BOSS_WEARABLE_WRAP_NAMES:
        for wrap in [el for el in candidate_ab.iter("Node") if el.get("name", "") == wname]:
            parent = find_parent(candidate_ab, wrap)
            idx = list(parent).index(wrap)
            wx = float(wrap.get("x", "0.0"))
            wy = float(wrap.get("y", "0.0"))
            kids = list(wrap)
            for ch in kids:
                wrap.remove(ch)
                cx = float(ch.get("x", "0.0")) + wx
                cy = float(ch.get("y", "0.0")) + wy
                if abs(cx) > 1e-4 or ch.get("x") is not None:
                    ch.set("x", f"{cx:.1f}")
                if abs(cy) > 1e-4 or ch.get("y") is not None:
                    ch.set("y", f"{cy:.1f}")
            parent.remove(wrap)
            for off, ch in enumerate(kids):
                parent.insert(idx + off, ch)

    sm = candidate_ab.find("StateMachine")
    if sm is not None:
        for layer in list(sm.findall("StateMachineLayer")):
            if layer.get("name") == BOSS_WEARABLE_LAYER_NAME:
                sm.remove(layer)

    for an in list(candidate_ab.findall("LinearAnimation")):
        if an.get("name") in BOSS_WEARABLE_ANIM_NAMES:
            candidate_ab.remove(an)


def apply_v12_living_boss_wearables(
    *,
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
    """Adds live native Rive vector motion to 12 shipping wearables (0 extra artboards, 0.0000% RM)."""
    sm = candidate_ab.find("StateMachine")
    assert sm is not None

    # -------------------------------------------------------------------------
    # 1. `clockwork_antlers` (Sabrinta Carpetbags / Duke Beauregard — outer-branch spinning cogs!)
    # -------------------------------------------------------------------------
    ear_l = find_by_name(candidate_ab, "Node", "V8EarL_clockwork_antlers")
    ant_l = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": "V12Living_AntlerL", "id": ids.next()})
    clk_l = ET.SubElement(ant_l, "Node", {"x": "-26.0", "y": "-30.0", "rotation": "0.0", "name": "V12AntLClockHand", "id": ids.next()})
    _poly(clk_l, "ClkLH", [(0, 1.5), (0, -7.2)], ids, closed=False, stroke=INK, stroke_w=1.8)
    _ellipse(clk_l, "ClkLPin", 3.6, 3.6, ids, fill=BRASS_HI, stroke=INK, stroke_w=1.0)
    # Positioned on OUTER visible antler branches so cogs spin clearly outside human skull & giant_head_bow!
    gear_l1 = _make_gear_node(ant_l, "V12AntLGearMain", -24.0, -10.0, 11.8, 8, ids)
    gear_l2 = _make_gear_node(ant_l, "V12AntLGearPinion", -8.0, -24.0, 8.0, 6, ids)
    spark_l = _make_glint_star(ant_l, "V12AntLSpark", -32.0, -48.0, 9.5, ids)
    ear_l.insert(0, ant_l)

    ear_r = find_by_name(candidate_ab, "Node", "V8EarR_clockwork_antlers")
    ant_r = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": "V12Living_AntlerR", "id": ids.next()})
    clk_r = ET.SubElement(ant_r, "Node", {"x": "30.0", "y": "-28.0", "rotation": "0.0", "name": "V12AntRClockHand", "id": ids.next()})
    _poly(clk_r, "ClkRH", [(0, 1.5), (0, -7.2)], ids, closed=False, stroke=INK, stroke_w=1.8)
    _ellipse(clk_r, "ClkRPin", 3.6, 3.6, ids, fill=BRASS_HI, stroke=INK, stroke_w=1.0)
    gear_r1 = _make_gear_node(ant_r, "V12AntRGearMain", 22.0, -4.0, 11.8, 8, ids)
    gear_r2 = _make_gear_node(ant_r, "V12AntRGearPinion", 8.0, -20.0, 8.0, 6, ids)
    spark_r = _make_glint_star(ant_r, "V12AntRSpark", 36.0, -46.0, 9.5, ids)
    ear_r.insert(0, ant_r)

    # -------------------------------------------------------------------------
    # 2. `opera_crown` (4 twinkling ruby/gold jewel glints)
    # -------------------------------------------------------------------------
    crown_nd = find_by_name(candidate_ab, "Node", "Hat_opera_crown")
    crown_ov = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": "V12Living_OperaCrown", "id": ids.next()})
    crown_glints = [
        _make_glint_star(crown_ov, "V12CrownG0", -16.0, 46.0, 12.0, ids, fill=RUBY_HI),
        _make_glint_star(crown_ov, "V12CrownG1", 10.0, 42.0, 11.0, ids, fill=GOLD_GLINT),
        _make_glint_star(crown_ov, "V12CrownG2", 36.0, 34.0, 12.0, ids, fill=RUBY_HI),
        _make_glint_star(crown_ov, "V12CrownG3", 20.0, -68.0, 13.5, ids, fill=GOLD_GLINT),
    ]
    crown_nd.insert(0, crown_ov)

    # -------------------------------------------------------------------------
    # 3. `aviator_goggles` (Yeffery Bozos — clipped sweeping glass sheen + rim spark)
    # -------------------------------------------------------------------------
    gog_nd = find_by_name(candidate_ab, "Node", "Glasses_aviator_goggles")
    gog_ov = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": "V12Living_Goggles", "id": ids.next()})
    gog_sheen_ids: list[str] = []
    for side, lx in (("L", -44.0), ("R", 44.0)):
        clip_id = ids.next()
        _ellipse(gog_ov, f"V12GogClip_{side}", 48.0, 48.0, ids, x=lx, y=2.0, shape_id=clip_id)
        sh_nd = ET.SubElement(
            gog_ov,
            "Node",
            {"x": f"{lx - 34.0:.1f}", "y": "2.0", "rotation": "0.48", "opacity": "0.0", "name": f"V12GogSheen_{side}", "id": ids.next()},
        )
        _poly(
            sh_nd,
            f"V12GogBar_{side}",
            [(-7.0, -30.0), (7.0, -30.0), (7.0, 30.0), (-7.0, 30.0)],
            ids,
            fill=GLASS_SHEEN,
            clip_source_id=clip_id,
        )
        gog_sheen_ids.append(sh_nd.get("id"))  # type: ignore[arg-type]
    gog_spark = _make_glint_star(gog_ov, "V12GogRimSpark", -56.0, -26.0, 10.5, ids, fill=GOLD_GLINT)
    gog_nd.insert(0, gog_ov)

    # -------------------------------------------------------------------------
    # 4. `brass_monocle_fob` (Yeffery Bozos — pendulum sway + ticking watch hand + gleam)
    # -------------------------------------------------------------------------
    fob_nd = find_by_name(candidate_ab, "Node", "Lapel_brass_monocle_fob")
    fob_wrap = _wrap_node_for_sway(fob_nd, "V12Living_FobSwayWrap", 0.0, -44.0, ids)
    fob_ov = ET.Element("Node", {"x": "0.0", "y": "44.0", "name": "V12Living_FobOverlay", "id": ids.next()})
    fob_hand = ET.SubElement(fob_ov, "Node", {"x": "0.0", "y": "36.0", "rotation": "0.0", "name": "V12FobWatchHand", "id": ids.next()})
    _poly(fob_hand, "V12FobMinute", [(0, 2.0), (0, -11.5)], ids, closed=False, stroke=INK, stroke_w=2.0)
    _ellipse(fob_hand, "V12FobCenter", 4.2, 4.2, ids, fill=BRASS_HI, stroke=INK, stroke_w=1.1)
    fob_glint = _make_glint_star(fob_ov, "V12FobGlint", 11.0, 25.0, 10.0, ids, fill=GOLD_GLINT)
    fob_wrap.insert(0, fob_ov)

    # -------------------------------------------------------------------------
    # 5. `gilded_gavel` (Buster Slutes — emphatic tap bob + brass strike star)
    # -------------------------------------------------------------------------
    gav_nd = find_by_name(candidate_ab, "Node", "Lapel_gilded_gavel")
    gav_wrap = _wrap_node_for_sway(gav_nd, "V12Living_GavelSwayWrap", -12.0, 14.0, ids)
    gav_ov = ET.Element("Node", {"x": "12.0", "y": "-14.0", "name": "V12Living_GavelOverlay", "id": ids.next()})
    gav_spark = _make_glint_star(gav_ov, "V12GavelSpark", 22.0, -24.0, 13.0, ids, fill=GOLD_GLINT)
    gav_wrap.insert(0, gav_ov)

    # -------------------------------------------------------------------------
    # 6. `filibuster_laurel` — Imperial breeze rustle + 4 golden olive-leaf shimmer glints!
    # -------------------------------------------------------------------------
    laurel_nd = find_by_name(candidate_ab, "Node", "Hat_filibuster_laurel")
    laurel_wrap = _wrap_node_for_sway(laurel_nd, "V12Living_LaurelWrap", 0.0, 36.0, ids)
    laurel_ov = ET.Element("Node", {"x": "0.0", "y": "-36.0", "name": "V12Living_LaurelOverlay", "id": ids.next()})
    laurel_glints = [
        _make_glint_star(laurel_ov, "V12LaurelG0", -78.0, -14.0, 11.0, ids, fill=GOLD_GLINT),
        _make_glint_star(laurel_ov, "V12LaurelG1", -34.0, -34.0, 10.5, ids, fill=BRASS_HI),
        _make_glint_star(laurel_ov, "V12LaurelG2", 38.0, -32.0, 11.0, ids, fill=GOLD_GLINT),
        _make_glint_star(laurel_ov, "V12LaurelG3", 80.0, -10.0, 10.5, ids, fill=BRASS_HI),
    ]
    laurel_wrap.insert(0, laurel_ov)

    # -------------------------------------------------------------------------
    # 7. `powdered_wig` — Pompous curl bob + drifting cut-paper ivory talcum-powder puffs!
    # -------------------------------------------------------------------------
    wig_back_nd = find_by_name(candidate_ab, "Node", "HairBack_powdered_wig")
    wig_back_wrap = _wrap_node_for_sway(wig_back_nd, "V12Living_WigBackWrap", 0.0, -44.0, ids)

    wig_front_nd = find_by_name(candidate_ab, "Node", "HairFront_powdered_wig")
    wig_ov = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": "V12Living_WigPowder", "id": ids.next()})
    wig_puffs: list[tuple[str, float, float]] = []
    for idx_p, (px, py, rad) in enumerate((
        (-56.0, -24.0, 10.0),
        (-22.0, -46.0, 12.0),
        (22.0, -48.0, 11.0),
        (58.0, -20.0, 9.5),
    )):
        pnd = ET.SubElement(
            wig_ov,
            "Node",
            {"x": f"{px:.1f}", "y": f"{py:.1f}", "scaleX": "0.6", "scaleY": "0.6", "opacity": "0.0", "name": f"V12WigPuff_{idx_p}", "id": ids.next()},
        )
        _ellipse(pnd, f"V12WPMain_{idx_p}", rad * 1.6, rad * 1.25, ids, fill=POWDER_IVORY, stroke=INK, stroke_w=1.0)
        _ellipse(pnd, f"V12WPLobe_{idx_p}", rad * 1.0, rad * 0.9, ids, x=rad * 0.55, y=-rad * 0.25, fill=POWDER_IVORY, stroke=INK, stroke_w=0.9)
        wig_puffs.append((pnd.get("id"), px, py))  # type: ignore[arg-type]
    wig_front_nd.insert(0, wig_ov)

    # -------------------------------------------------------------------------
    # 8. `satin_scarf` — Collar-anchored silk drape sway + shimmering gold cameo brooch glints!
    # -------------------------------------------------------------------------
    scarf_nd = find_by_name(candidate_ab, "Node", "NeckFront_satin_scarf")
    scarf_wrap = _wrap_node_for_sway(scarf_nd, "V12Living_ScarfWrap", 0.0, -56.0, ids)
    scarf_ov = ET.Element("Node", {"x": "0.0", "y": "56.0", "name": "V12Living_ScarfOverlay", "id": ids.next()})
    scarf_g0 = _make_glint_star(scarf_ov, "V12ScarfCameoG0", -4.0, -12.0, 11.5, ids, fill=GOLD_GLINT)
    scarf_g1 = _make_glint_star(scarf_ov, "V12ScarfCameoG1", 9.0, -2.0, 8.5, ids, fill=PAPER_RIM)
    scarf_wrap.insert(0, scarf_ov)

    # -------------------------------------------------------------------------
    # 9. `velvet_bow` (Sabrinta Carpetbags — jaunty plush flutter + ruby-gold knot glints!)
    # -------------------------------------------------------------------------
    bow_nd = find_by_name(candidate_ab, "Node", "NeckFront_velvet_bow")
    bow_wrap = _wrap_node_for_sway(bow_nd, "V12Living_BowWrap", 0.0, -16.0, ids)
    bow_ov = ET.Element("Node", {"x": "0.0", "y": "16.0", "name": "V12Living_BowOverlay", "id": ids.next()})
    bow_g0 = _make_glint_star(bow_ov, "V12BowG0", -34.0, -22.0, 9.5, ids, fill=RUBY_HI)
    bow_g1 = _make_glint_star(bow_ov, "V12BowG1", 34.0, -20.0, 9.5, ids, fill=GOLD_GLINT)
    bow_wrap.insert(0, bow_ov)

    # -------------------------------------------------------------------------
    # 10. `gilded_fez` (Tuckerson Cuckerson — swinging braided gold tassel + gold chevron glints!)
    # -------------------------------------------------------------------------
    fez_nd = find_by_name(candidate_ab, "Node", "Hat_gilded_fez")
    fez_ov = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": "V12Living_FezOverlay", "id": ids.next()})
    fez_tassel = ET.SubElement(fez_ov, "Node", {"x": "44.0", "y": "-14.0", "rotation": "0.0", "name": "V12FezTasselSwing", "id": ids.next()})
    # Braided gold silk tassel accent swinging dynamically right over/beside the fez tassel!
    _poly(fez_tassel, "V12FezBellRim", [(-6, 12), (6, 12), (16, 76), (4, 80), (-10, 76)], ids, fill=PAPER_RIM)
    _poly(fez_tassel, "V12FezBellFringe", [(-4, 14), (4, 14), (13, 73), (3, 77), (-8, 73)], ids, fill=BRASS_MID, stroke=INK, stroke_w=1.5)
    for sx in (-4.0, 1.0, 6.0):
        _poly(fez_tassel, f"V12FezStrand_{int(sx + 10)}", [(sx * 0.4, 22), (sx * 1.4, 72)], ids, closed=False, stroke=BRASS_HI, stroke_w=1.5)
    _ellipse(fez_tassel, "V12FezKnot", 12.0, 12.0, ids, x=0.0, y=10.0, fill=BRASS_HI, stroke=INK, stroke_w=1.4)
    _poly(fez_tassel, "V12FezCord", [(-4, -2), (0, 10)], ids, closed=False, stroke=BRASS_HI, stroke_w=2.4)
    fez_glint = _make_glint_star(fez_ov, "V12FezChevronGlint", -26.0, 32.0, 10.0, ids, fill=GOLD_GLINT)
    fez_nd.insert(0, fez_ov)

    # -------------------------------------------------------------------------
    # 11. `brass_key` (Tuckerson Cuckerson — hinged lapel pendulum + emerald jewel glint!)
    # -------------------------------------------------------------------------
    key_nd = find_by_name(candidate_ab, "Node", "Lapel_brass_key")
    key_wrap = _wrap_node_for_sway(key_nd, "V12Living_KeyWrap", -16.0, -22.0, ids)
    key_ov = ET.Element("Node", {"x": "16.0", "y": "22.0", "name": "V12Living_KeyOverlay", "id": ids.next()})
    key_g0 = _make_glint_star(key_ov, "V12KeyJewelG", -16.0, -20.0, 11.0, ids, fill=EMERALD_HI)
    key_g1 = _make_glint_star(key_ov, "V12KeyWardG", 28.0, 34.0, 9.5, ids, fill=GOLD_GLINT)
    key_wrap.insert(0, key_ov)

    # -------------------------------------------------------------------------
    # 12. `straw_boater` (Ingalls Milderer — fluttering prairie-breeze ribbon tails + straw glint!)
    # -------------------------------------------------------------------------
    boater_nd = find_by_name(candidate_ab, "Node", "Hat_straw_boater")
    boater_ov = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": "V12Living_BoaterOverlay", "id": ids.next()})
    boater_rib = ET.SubElement(boater_ov, "Node", {"x": "42.0", "y": "14.0", "rotation": "0.0", "name": "V12BoaterRibbons", "id": ids.next()})
    _poly(boater_rib, "V12BoatRibRim", [(0, -4), (36, 12), (28, 19), (34, 28), (12, 22), (0, 8)], ids, fill=PAPER_RIM)
    _poly(boater_rib, "V12BoatRibA", [(0, -2), (32, 11), (24, 17), (0, 6)], ids, fill=NAVY, stroke=INK, stroke_w=1.3)
    _poly(boater_rib, "V12BoatRibB", [(2, 4), (30, 24), (16, 20), (0, 7)], ids, fill=CRIMSON, stroke=INK, stroke_w=1.3)
    boater_glint = _make_glint_star(boater_ov, "V12BoaterGlint", -20.0, -40.0, 10.5, ids, fill=GOLD_GLINT)
    boater_nd.insert(0, boater_ov)

    # -------------------------------------------------------------------------
    # Build 3 animations: gentle idle (72f loop), energetic active (48f loop), static RM (6f hold)
    # -------------------------------------------------------------------------
    TWO_PI = 6.2831853
    clk_l_id = clk_l.get("id")
    clk_r_id = clk_r.get("id")
    fob_wrap_id = fob_wrap.get("id")
    fob_hand_id = fob_hand.get("id")
    gav_wrap_id = gav_wrap.get("id")
    laurel_wrap_id = laurel_wrap.get("id")
    wig_back_id = wig_back_wrap.get("id")
    scarf_wrap_id = scarf_wrap.get("id")
    bow_wrap_id = bow_wrap.get("id")
    fez_tassel_id = fez_tassel.get("id")
    key_wrap_id = key_wrap.get("id")
    boater_rib_id = boater_rib.get("id")

    # A. Gentle Idle (72f seamless loop, exact f0 == f72)
    a_idle = ET.SubElement(
        candidate_ab, "LinearAnimation", {"fps": "60", "duration": "72", "loopValue": "loop", "name": "v12_boss_w_idle", "id": ids.next()}
    )
    add_double_track(a_idle, gear_l1, 15, [(0, 0.0, "linear", None), (72, TWO_PI / 4.0, "linear", None)], ids)
    add_double_track(a_idle, gear_l2, 15, [(0, 0.0, "linear", None), (72, -TWO_PI / 3.0, "linear", None)], ids)
    add_double_track(a_idle, gear_r1, 15, [(0, 0.0, "linear", None), (72, -TWO_PI / 4.0, "linear", None)], ids)
    add_double_track(a_idle, gear_r2, 15, [(0, 0.0, "linear", None), (72, TWO_PI / 3.0, "linear", None)], ids)
    add_double_track(a_idle, clk_l_id, 15, [(0, 0.0, "linear", None), (72, TWO_PI, "linear", None)], ids)
    add_double_track(a_idle, clk_r_id, 15, [(0, 0.0, "linear", None), (72, TWO_PI, "linear", None)], ids)
    add_double_track(a_idle, spark_l, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_idle, spark_r, 18, [(0, 0.0, "hold", None)], ids)

    for i, gid in enumerate(crown_glints):
        t0 = i * 16
        t1 = min(68, t0 + 10)
        t2 = min(71, t0 + 22)
        add_double_track(a_idle, gid, 18, [(0, 0.0, "linear", None), (t0, 0.0, "linear", None), (t1, 0.85, "linear", None), (t2, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)
        add_double_track(a_idle, gid, 15, [(0, 0.0, "linear", None), (72, 0.7854, "linear", None)], ids)

    for sid, lx in zip(gog_sheen_ids, (-44.0, 44.0)):
        add_double_track(a_idle, sid, 13, [(0, lx - 34.0, "linear", None), (36, lx + 34.0, "linear", None), (72, lx - 34.0, "linear", None)], ids)
        add_double_track(a_idle, sid, 18, [(0, 0.0, "linear", None), (10, 0.45, "linear", None), (28, 0.45, "linear", None), (36, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, gog_spark, 18, [(0, 0.0, "hold", None)], ids)

    add_double_track(a_idle, fob_wrap_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (18, 0.09, "cubic", (0.4, 0, 0.6, 1)), (54, -0.09, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, fob_hand_id, 15, [(0, 0.0, "linear", None), (72, TWO_PI, "linear", None)], ids)
    add_double_track(a_idle, fob_glint, 18, [(0, 0.0, "linear", None), (24, 0.85, "linear", None), (42, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)

    add_double_track(a_idle, gav_wrap_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (36, -0.04, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, gav_spark, 18, [(0, 0.0, "hold", None)], ids)

    # 6. Laurel gentle breeze rustle + alternating gold leaf sparkle
    add_double_track(a_idle, laurel_wrap_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (18, 0.032, "cubic", (0.4, 0, 0.6, 1)), (54, -0.032, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    for i, gid in enumerate(laurel_glints):
        t0 = i * 16
        t1 = min(66, t0 + 10)
        t2 = min(71, t0 + 22)
        add_double_track(a_idle, gid, 18, [(0, 0.0, "linear", None), (t0, 0.0, "linear", None), (t1, 0.85, "linear", None), (t2, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)
        add_double_track(a_idle, gid, 15, [(0, 0.0, "linear", None), (72, 0.7854, "linear", None)], ids)

    # 7. Powdered wig curl bob + gentle rising ivory talcum motes
    add_double_track(a_idle, wig_back_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (36, 0.028, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    for i, (pid, px, py) in enumerate(wig_puffs):
        t0 = i * 15
        t1 = min(64, t0 + 14)
        t2 = min(71, t0 + 28)
        add_double_track(a_idle, pid, 14, [(0, py, "linear", None), (t0, py, "cubic", (0.2, 0, 0.4, 1)), (t2, py - 18.0, "linear", None), (72, py, "linear", None)], ids)
        add_double_track(a_idle, pid, 18, [(0, 0.0, "linear", None), (t0, 0.0, "linear", None), (t1, 0.68, "linear", None), (t2, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)

    # 8. Satin scarf silk sway + gold cameo twinkle
    add_double_track(a_idle, scarf_wrap_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (18, 0.04, "cubic", (0.4, 0, 0.6, 1)), (54, -0.04, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, scarf_g0, 18, [(0, 0.0, "linear", None), (18, 0.90, "linear", None), (36, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, scarf_g1, 18, [(0, 0.0, "linear", None), (42, 0.78, "linear", None), (60, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)

    # 9. Velvet bow jaunty flutter + ruby-gold highlights
    add_double_track(a_idle, bow_wrap_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (18, 0.045, "cubic", (0.4, 0, 0.6, 1)), (54, -0.045, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, bow_wrap_id, 16, [(0, 1.0, "cubic", (0.4, 0, 0.6, 1)), (36, 1.03, "cubic", (0.4, 0, 0.6, 1)), (72, 1.0, "linear", None)], ids)
    add_double_track(a_idle, bow_g0, 18, [(0, 0.0, "linear", None), (20, 0.85, "linear", None), (38, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, bow_g1, 18, [(0, 0.0, "linear", None), (44, 0.85, "linear", None), (62, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)

    # 10. Gilded fez swinging tassel + chevron glint
    add_double_track(a_idle, fez_tassel_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (18, 0.09, "cubic", (0.4, 0, 0.6, 1)), (54, -0.09, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, fez_glint, 18, [(0, 0.0, "linear", None), (28, 0.85, "linear", None), (48, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)

    # 11. Brass key gentle lapel sway + emerald sparkle
    add_double_track(a_idle, key_wrap_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (18, 0.055, "cubic", (0.4, 0, 0.6, 1)), (54, -0.055, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, key_g0, 18, [(0, 0.0, "linear", None), (22, 0.90, "linear", None), (40, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, key_g1, 18, [(0, 0.0, "linear", None), (46, 0.80, "linear", None), (64, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)

    # 12. Straw boater fluttering ribbon tails + warm sun glint
    add_double_track(a_idle, boater_rib_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (18, -0.10, "cubic", (0.4, 0, 0.6, 1)), (54, 0.08, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, boater_glint, 18, [(0, 0.0, "linear", None), (30, 0.82, "linear", None), (50, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)

    # B. Energetic Active (48f seamless loop — speaking, smug, deadlock, shocked, victorious, dancing!)
    a_act = ET.SubElement(
        candidate_ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "v12_boss_w_active", "id": ids.next()}
    )
    add_double_track(a_act, gear_l1, 15, [(0, 0.0, "linear", None), (48, TWO_PI / 2.0, "linear", None)], ids)
    add_double_track(a_act, gear_l2, 15, [(0, 0.0, "linear", None), (48, -TWO_PI, "linear", None)], ids)
    add_double_track(a_act, gear_r1, 15, [(0, 0.0, "linear", None), (48, -TWO_PI / 2.0, "linear", None)], ids)
    add_double_track(a_act, gear_r2, 15, [(0, 0.0, "linear", None), (48, TWO_PI, "linear", None)], ids)
    add_double_track(a_act, clk_l_id, 15, [(0, 0.0, "linear", None), (48, TWO_PI, "linear", None)], ids)
    add_double_track(a_act, clk_r_id, 15, [(0, 0.0, "linear", None), (48, TWO_PI, "linear", None)], ids)
    for sp_id, phase_f in ((spark_l, 8), (spark_r, 26)):
        add_double_track(a_act, sp_id, 18, [(0, 0.0, "linear", None), (phase_f, 1.0, "linear", None), (phase_f + 14, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
        add_double_track(a_act, sp_id, 16, [(0, 0.5, "linear", None), (phase_f, 1.15, "linear", None), (phase_f + 14, 0.5, "linear", None), (48, 0.5, "linear", None)], ids)
        add_double_track(a_act, sp_id, 17, [(0, 0.5, "linear", None), (phase_f, 1.15, "linear", None), (phase_f + 14, 0.5, "linear", None), (48, 0.5, "linear", None)], ids)

    for i, gid in enumerate(crown_glints):
        t0 = i * 10
        t1 = min(42, t0 + 8)
        t2 = min(46, t0 + 18)
        add_double_track(a_act, gid, 18, [(0, 0.15, "linear", None), (t0, 0.15, "linear", None), (t1, 1.0, "linear", None), (t2, 0.15, "linear", None), (48, 0.15, "linear", None)], ids)
        add_double_track(a_act, gid, 16, [(0, 0.55, "linear", None), (t1, 1.25, "linear", None), (t2, 0.55, "linear", None), (48, 0.55, "linear", None)], ids)
        add_double_track(a_act, gid, 17, [(0, 0.55, "linear", None), (t1, 1.25, "linear", None), (t2, 0.55, "linear", None), (48, 0.55, "linear", None)], ids)
        add_double_track(a_act, gid, 15, [(0, 0.0, "linear", None), (48, 1.5708, "linear", None)], ids)

    for sid, lx in zip(gog_sheen_ids, (-44.0, 44.0)):
        add_double_track(a_act, sid, 13, [(0, lx - 34.0, "cubic", (0.2, 0, 0.4, 1)), (24, lx + 34.0, "linear", None), (48, lx - 34.0, "linear", None)], ids)
        add_double_track(a_act, sid, 18, [(0, 0.0, "linear", None), (6, 0.90, "linear", None), (18, 0.90, "linear", None), (26, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, gog_spark, 18, [(0, 0.0, "linear", None), (14, 1.0, "linear", None), (28, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, gog_spark, 16, [(0, 0.5, "linear", None), (14, 1.2, "linear", None), (28, 0.5, "linear", None), (48, 0.5, "linear", None)], ids)
    add_double_track(a_act, gog_spark, 17, [(0, 0.5, "linear", None), (14, 1.2, "linear", None), (28, 0.5, "linear", None), (48, 0.5, "linear", None)], ids)

    add_double_track(a_act, fob_wrap_id, 15, [(0, 0.0, "cubic", (0.3, 0, 0.5, 1)), (12, 0.22, "cubic", (0.3, 0, 0.5, 1)), (36, -0.22, "cubic", (0.3, 0, 0.5, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, fob_hand_id, 15, [(0, 0.0, "linear", None), (48, TWO_PI, "linear", None)], ids)
    add_double_track(a_act, fob_glint, 18, [(0, 0.0, "linear", None), (14, 1.0, "linear", None), (28, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, fob_glint, 16, [(0, 0.6, "linear", None), (14, 1.2, "linear", None), (28, 0.6, "linear", None), (48, 0.6, "linear", None)], ids)
    add_double_track(a_act, fob_glint, 17, [(0, 0.6, "linear", None), (14, 1.2, "linear", None), (28, 0.6, "linear", None), (48, 0.6, "linear", None)], ids)

    add_double_track(a_act, gav_wrap_id, 15, [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (10, -0.24, "cubic", (0.1, 0, 0.2, 1)), (18, 0.14, "cubic", (0.2, 0, 0.4, 1)), (34, -0.06, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, gav_spark, 18, [(0, 0.0, "hold", None), (16, 0.0, "linear", None), (20, 1.0, "linear", None), (34, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, gav_spark, 16, [(0, 0.5, "hold", None), (20, 1.25, "linear", None), (34, 0.5, "linear", None), (48, 0.5, "linear", None)], ids)
    add_double_track(a_act, gav_spark, 17, [(0, 0.5, "hold", None), (20, 1.25, "linear", None), (34, 0.5, "linear", None), (48, 0.5, "linear", None)], ids)

    # 6. Laurel lively orator rustle + shimmering gold cascade
    add_double_track(a_act, laurel_wrap_id, 15, [(0, 0.0, "cubic", (0.3, 0, 0.5, 1)), (12, 0.075, "cubic", (0.3, 0, 0.5, 1)), (36, -0.075, "cubic", (0.3, 0, 0.5, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, laurel_wrap_id, 16, [(0, 1.0, "cubic", (0.3, 0, 0.5, 1)), (24, 1.04, "cubic", (0.3, 0, 0.5, 1)), (48, 1.0, "linear", None)], ids)
    for i, gid in enumerate(laurel_glints):
        t0 = i * 10
        t1 = min(42, t0 + 8)
        t2 = min(46, t0 + 18)
        add_double_track(a_act, gid, 18, [(0, 0.15, "linear", None), (t0, 0.15, "linear", None), (t1, 1.0, "linear", None), (t2, 0.15, "linear", None), (48, 0.15, "linear", None)], ids)
        add_double_track(a_act, gid, 16, [(0, 0.55, "linear", None), (t1, 1.25, "linear", None), (t2, 0.55, "linear", None), (48, 0.55, "linear", None)], ids)
        add_double_track(a_act, gid, 17, [(0, 0.55, "linear", None), (t1, 1.25, "linear", None), (t2, 0.55, "linear", None), (48, 0.55, "linear", None)], ids)
        add_double_track(a_act, gid, 15, [(0, 0.0, "linear", None), (48, 1.5708, "linear", None)], ids)

    # 7. Powdered wig dramatic puff clouds rising off curls!
    add_double_track(a_act, wig_back_id, 15, [(0, 0.0, "cubic", (0.3, 0, 0.5, 1)), (12, 0.068, "cubic", (0.3, 0, 0.5, 1)), (36, -0.068, "cubic", (0.3, 0, 0.5, 1)), (48, 0.0, "linear", None)], ids)
    for i, (pid, px, py) in enumerate(wig_puffs):
        t0 = i * 9
        t1 = min(40, t0 + 10)
        t2 = min(46, t0 + 22)
        add_double_track(a_act, pid, 14, [(0, py, "linear", None), (t0, py, "cubic", (0.2, 0, 0.4, 1)), (t2, py - 28.0, "linear", None), (48, py, "linear", None)], ids)
        add_double_track(a_act, pid, 18, [(0, 0.0, "linear", None), (t0, 0.0, "linear", None), (t1, 0.96, "linear", None), (t2, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
        add_double_track(a_act, pid, 16, [(0, 0.55, "linear", None), (t1, 1.20, "linear", None), (t2, 0.70, "linear", None), (48, 0.55, "linear", None)], ids)
        add_double_track(a_act, pid, 17, [(0, 0.55, "linear", None), (t1, 1.20, "linear", None), (t2, 0.70, "linear", None), (48, 0.55, "linear", None)], ids)

    # 8. Satin scarf lively silk sway + twin cameo gleams!
    add_double_track(a_act, scarf_wrap_id, 15, [(0, 0.0, "cubic", (0.3, 0, 0.5, 1)), (12, 0.10, "cubic", (0.3, 0, 0.5, 1)), (36, -0.10, "cubic", (0.3, 0, 0.5, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, scarf_g0, 18, [(0, 0.0, "linear", None), (12, 1.0, "linear", None), (26, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, scarf_g0, 16, [(0, 0.55, "linear", None), (12, 1.25, "linear", None), (26, 0.55, "linear", None), (48, 0.55, "linear", None)], ids)
    add_double_track(a_act, scarf_g1, 18, [(0, 0.0, "linear", None), (28, 1.0, "linear", None), (42, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, scarf_g1, 16, [(0, 0.55, "linear", None), (28, 1.20, "linear", None), (42, 0.55, "linear", None), (48, 0.55, "linear", None)], ids)

    # 9. Velvet bow exuberant flutter + plush bounce + glints!
    add_double_track(a_act, bow_wrap_id, 15, [(0, 0.0, "cubic", (0.25, 0, 0.45, 1)), (12, 0.11, "cubic", (0.25, 0, 0.45, 1)), (36, -0.11, "cubic", (0.25, 0, 0.45, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, bow_wrap_id, 16, [(0, 1.0, "cubic", (0.25, 0, 0.45, 1)), (12, 1.07, "cubic", (0.25, 0, 0.45, 1)), (24, 0.96, "cubic", (0.25, 0, 0.45, 1)), (36, 1.07, "cubic", (0.25, 0, 0.45, 1)), (48, 1.0, "linear", None)], ids)
    add_double_track(a_act, bow_g0, 18, [(0, 0.0, "linear", None), (10, 1.0, "linear", None), (24, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, bow_g1, 18, [(0, 0.0, "linear", None), (28, 1.0, "linear", None), (42, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)

    # 10. Gilded fez swinging braided tassel + chevron glint!
    add_double_track(a_act, fez_tassel_id, 15, [(0, 0.0, "cubic", (0.25, 0, 0.45, 1)), (12, 0.24, "cubic", (0.25, 0, 0.45, 1)), (36, -0.24, "cubic", (0.25, 0, 0.45, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, fez_glint, 18, [(0, 0.0, "linear", None), (16, 1.0, "linear", None), (32, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, fez_glint, 16, [(0, 0.55, "linear", None), (16, 1.22, "linear", None), (32, 0.55, "linear", None), (48, 0.55, "linear", None)], ids)

    # 11. Brass key lively pendulum + emerald & ward glints!
    add_double_track(a_act, key_wrap_id, 15, [(0, 0.0, "cubic", (0.25, 0, 0.45, 1)), (12, 0.15, "cubic", (0.25, 0, 0.45, 1)), (36, -0.15, "cubic", (0.25, 0, 0.45, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, key_g0, 18, [(0, 0.0, "linear", None), (12, 1.0, "linear", None), (26, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, key_g1, 18, [(0, 0.0, "linear", None), (28, 1.0, "linear", None), (42, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)

    # 12. Straw boater lively ribbon flutter + sun glint!
    add_double_track(a_act, boater_rib_id, 15, [(0, 0.0, "cubic", (0.25, 0, 0.45, 1)), (12, -0.24, "cubic", (0.25, 0, 0.45, 1)), (24, 0.12, "cubic", (0.25, 0, 0.45, 1)), (36, -0.20, "cubic", (0.25, 0, 0.45, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, boater_glint, 18, [(0, 0.0, "linear", None), (16, 1.0, "linear", None), (32, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)

    # C. Reduce Motion Static Key-Pose (0.0000% drift, crisp readable state!)
    a_rm = ET.SubElement(
        candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "v12_boss_w_rm", "id": ids.next()}
    )
    for rot_id in (
        gear_l1, gear_l2, gear_r1, gear_r2, clk_l_id, clk_r_id,
        fob_wrap_id, fob_hand_id, gav_wrap_id,
        laurel_wrap_id, wig_back_id, scarf_wrap_id, bow_wrap_id,
        fez_tassel_id, key_wrap_id, boater_rib_id,
    ):
        add_double_track(a_rm, rot_id, 15, [(0, 0.0, "hold", None)], ids)
    for sc_id in (laurel_wrap_id, bow_wrap_id):
        add_double_track(a_rm, sc_id, 16, [(0, 1.0, "hold", None)], ids)
    for op_id in (
        spark_l, spark_r, gog_spark, fob_glint, gav_spark, *gog_sheen_ids,
        scarf_g0, scarf_g1, bow_g0, bow_g1, fez_glint, key_g0, key_g1, boater_glint,
        *[pid for pid, _, _ in wig_puffs],
    ):
        add_double_track(a_rm, op_id, 18, [(0, 0.0, "hold", None)], ids)
    for pid, _, py in wig_puffs:
        add_double_track(a_rm, pid, 14, [(0, py, "hold", None)], ids)
    for i, gid in enumerate(crown_glints):
        add_double_track(a_rm, gid, 18, [(0, 0.75 if i == 3 else 0.0, "hold", None)], ids)
        add_double_track(a_rm, gid, 15, [(0, 0.0, "hold", None)], ids)
        add_double_track(a_rm, gid, 16, [(0, 0.85, "hold", None)], ids)
        add_double_track(a_rm, gid, 17, [(0, 0.85, "hold", None)], ids)
    for i, gid in enumerate(laurel_glints):
        add_double_track(a_rm, gid, 18, [(0, 0.70 if i == 2 else 0.0, "hold", None)], ids)
        add_double_track(a_rm, gid, 15, [(0, 0.0, "hold", None)], ids)
        add_double_track(a_rm, gid, 16, [(0, 0.85, "hold", None)], ids)
        add_double_track(a_rm, gid, 17, [(0, 0.85, "hold", None)], ids)

    # Wire disjoint StateMachineLayer `V12BossWearablesLayer`
    layer = ET.SubElement(sm, "StateMachineLayer", {"name": BOSS_WEARABLE_LAYER_NAME, "id": ids.next()})
    st_en = ET.SubElement(layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    st_any = ET.SubElement(layer, "AnyState", {"x": "0", "y": "-160", "id": ids.next()})
    ET.SubElement(layer, "ExitState", {"x": "660", "y": "-160", "id": ids.next()})

    s_idle = ET.SubElement(layer, "AnimationState", {"x": "180", "y": "0", "animationId": a_idle.get("id"), "id": ids.next()})
    s_act = ET.SubElement(layer, "AnimationState", {"x": "380", "y": "0", "animationId": a_act.get("id"), "id": ids.next()})
    s_rm = ET.SubElement(layer, "AnimationState", {"x": "580", "y": "0", "animationId": a_rm.get("id"), "id": ids.next()})
    make_transition(st_en, s_idle.get("id"), ids, duration=0)

    pose_path = f"{cand_vm_id}-{cand_pose_prop}"
    rm_path = f"{cand_vm_id}-{cand_rm_prop}"

    # RM true -> instant 0ms static snap from AnyState (always highest priority!)
    tr_rm = make_transition(st_any, s_rm.get("id"), ids, duration=0)
    make_vm_cond(tr_rm, rm_path, ids, bool_val=True)

    active_poses = {"speaking", "smug", "shocked", "victorious", "deadlock", "dancing"}
    for pkey, pvid in pose_value_ids.items():
        dst = s_act if pkey in active_poses else s_idle
        tr = make_transition(st_any, dst.get("id"), ids, duration=120)
        make_vm_cond(tr, pose_path, ids, enum_val_id=pvid)
        make_vm_cond(tr, rm_path, ids, bool_val=False)

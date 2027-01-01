#!/usr/bin/env python3
"""Living Shipping Boss & Season 1 Wearables (`V12BossWearablesLayer` — 0 Extra Artboards!).

Brings 5 iconic shipping wearables to life directly inside their existing `Candidate` slot nodes
with ZERO extra artboards (strictly 8 shipping artboards preserved), ~8–10 KB RML, seamless loops,
and 0.0000% Reduce Motion pixel drift:

  1. `clockwork_antlers` (Duke Beauregard): Twin counter-rotating 8-tooth riveted brass cogwheels,
     ticking miniature antler clock hands, and escapement spark ticks on left & right antler racks.
  2. `opera_crown` (Boss Cornelius Gilt): Four twinkling 4-point faceted gold/ivory jewel glints
     dancing across the ruby/sapphire band and pearl crest.
  3. `brass_monocle_fob` (Senator Barnaby Pomade): Gentle pendulum sway around the top ribbon pin
     plus ticking pocket-watch hands and crystal rim sparkle.
  4. `aviator_goggles` (Archivist Otto Specie): Clipped sweeping diagonal glass reflection sheen
     across both amber lenses plus subtle deadlock brass-rim spark ticks.
  5. `gilded_gavel` (Lapel pin): Emphatic miniature gavel bob and brass strike starlight bursts.
"""

from __future__ import annotations

import math
import xml.etree.ElementTree as ET

INK = "FF1A1715"
PAPER_RIM = "FFF5EEDF"
BRASS_HI = "FFE6C56B"
BRASS_MID = "FFC99B3B"
BRASS_DK = "FF7A5A1E"
RUBY_HI = "FFFFB6A8"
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
}
BOSS_WEARABLE_WRAP_NAMES = (
    "V12Living_FobSwayWrap",
    "V12Living_GavelSwayWrap",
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
    # Front-to-back in Rive XML: center pin -> axle ring -> gear body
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


def strip_v12_living_boss_wearables(
    candidate_ab: ET.Element,
    find_parent,
) -> None:
    """Idempotently removes all V12Living_* overlays, sway wrappers, animations, and V12BossWearablesLayer."""
    # 1. Remove overlay nodes
    for nd in [el for el in candidate_ab.iter("Node") if el.get("name", "") in BOSS_WEARABLE_OVERLAY_NAMES]:
        find_parent(candidate_ab, nd).remove(nd)

    # 2. Unwrap sway wrappers (restoring inner visual children back to original coordinates)
    for wname in BOSS_WEARABLE_WRAP_NAMES:
        for wrap in [el for el in candidate_ab.iter("Node") if el.get("name", "") == wname]:
            parent = find_parent(candidate_ab, wrap)
            idx = list(parent).index(wrap)
            wx = float(wrap.get("x", "0.0"))
            wy = float(wrap.get("y", "0.0"))
            kids = list(wrap)
            for ch in kids:
                wrap.remove(ch)
                # Undo counter-offset applied when wrapping
                cx = float(ch.get("x", "0.0")) + wx
                cy = float(ch.get("y", "0.0")) + wy
                if abs(cx) > 1e-4 or ch.get("x") is not None:
                    ch.set("x", f"{cx:.1f}")
                if abs(cy) > 1e-4 or ch.get("y") is not None:
                    ch.set("y", f"{cy:.1f}")
            parent.remove(wrap)
            for off, ch in enumerate(kids):
                parent.insert(idx + off, ch)

    # 3. Remove V12BossWearablesLayer
    sm = candidate_ab.find("StateMachine")
    if sm is not None:
        for layer in list(sm.findall("StateMachineLayer")):
            if layer.get("name") == BOSS_WEARABLE_LAYER_NAME:
                sm.remove(layer)

    # 4. Remove LinearAnimations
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
    """Adds live native Rive vector motion to 5 shipping wearables (0 extra artboards, 0.0000% RM)."""
    sm = candidate_ab.find("StateMachine")
    assert sm is not None

    # -------------------------------------------------------------------------
    # 1. `clockwork_antlers` (Left & Right antler racks — spinning cogs + clock hands + sparks!)
    # -------------------------------------------------------------------------
    ear_l = find_by_name(candidate_ab, "Node", "V8EarL_clockwork_antlers")
    ant_l = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": "V12Living_AntlerL", "id": ids.next()})
    # Ticking clock hand inside antler dial (-26, -31) + main cog (-2, -4) + meshing pinion (+14, -18) + spark
    clk_l = ET.SubElement(ant_l, "Node", {"x": "-26.0", "y": "-31.0", "rotation": "0.0", "name": "V12AntLClockHand", "id": ids.next()})
    _poly(clk_l, "ClkLH", [(0, 1.5), (0, -7.2)], ids, closed=False, stroke=INK, stroke_w=1.8)
    _ellipse(clk_l, "ClkLPin", 3.6, 3.6, ids, fill=BRASS_HI, stroke=INK, stroke_w=1.0)
    gear_l1 = _make_gear_node(ant_l, "V12AntLGearMain", -2.0, -4.0, 12.2, 8, ids)
    gear_l2 = _make_gear_node(ant_l, "V12AntLGearPinion", 13.5, -17.5, 8.2, 6, ids)
    spark_l = _make_glint_star(ant_l, "V12AntLSpark", -24.0, -48.0, 9.5, ids)
    ear_l.insert(0, ant_l)

    ear_r = find_by_name(candidate_ab, "Node", "V8EarR_clockwork_antlers")
    ant_r = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": "V12Living_AntlerR", "id": ids.next()})
    clk_r = ET.SubElement(ant_r, "Node", {"x": "31.0", "y": "-24.5", "rotation": "0.0", "name": "V12AntRClockHand", "id": ids.next()})
    _poly(clk_r, "ClkRH", [(0, 1.5), (0, -7.2)], ids, closed=False, stroke=INK, stroke_w=1.8)
    _ellipse(clk_r, "ClkRPin", 3.6, 3.6, ids, fill=BRASS_HI, stroke=INK, stroke_w=1.0)
    gear_r1 = _make_gear_node(ant_r, "V12AntRGearMain", 8.0, 4.0, 12.2, 8, ids)
    gear_r2 = _make_gear_node(ant_r, "V12AntRGearPinion", -7.0, 29.0, 8.2, 6, ids)
    spark_r = _make_glint_star(ant_r, "V12AntRSpark", 36.0, -42.0, 9.5, ids)
    ear_r.insert(0, ant_r)

    # -------------------------------------------------------------------------
    # 2. `opera_crown` (Boss Gilt — 4 twinkling ruby/sapphire/pearl jewel glints!)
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
    # 3. `aviator_goggles` (Archivist Otto — clipped sweeping glass sheen + brow tick sparks!)
    # -------------------------------------------------------------------------
    gog_nd = find_by_name(candidate_ab, "Node", "Glasses_aviator_goggles")
    gog_ov = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": "V12Living_Goggles", "id": ids.next()})
    gog_sheen_ids: list[str] = []
    for side, lx in (("L", -44.0), ("R", 44.0)):
        clip_id = ids.next()
        # Invisible clip disc matching exact amber lens circle (r=24 -> 48x48)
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
    # 4. `brass_monocle_fob` (Senator Pomade — pendulum chain sway + ticking watch hand + gleam!)
    # -------------------------------------------------------------------------
    fob_nd = find_by_name(candidate_ab, "Node", "Lapel_brass_monocle_fob")
    fob_kids = list(fob_nd)
    fob_wrap = ET.Element("Node", {"x": "0.0", "y": "-44.0", "rotation": "0.0", "name": "V12Living_FobSwayWrap", "id": ids.next()})
    for ch in fob_kids:
        fob_nd.remove(ch)
        cx = float(ch.get("x", "0.0"))
        cy = float(ch.get("y", "0.0")) + 44.0
        ch.set("x", f"{cx:.1f}")
        ch.set("y", f"{cy:.1f}")
        fob_wrap.append(ch)
    # Ticking pocket-watch hand centered at watch face (0, 36 + 44 = 80) + gold rim gleam
    fob_ov = ET.Element("Node", {"x": "0.0", "y": "44.0", "name": "V12Living_FobOverlay", "id": ids.next()})
    fob_hand = ET.SubElement(fob_ov, "Node", {"x": "0.0", "y": "36.0", "rotation": "0.0", "name": "V12FobWatchHand", "id": ids.next()})
    _poly(fob_hand, "V12FobMinute", [(0, 2.0), (0, -11.5)], ids, closed=False, stroke=INK, stroke_w=2.0)
    _ellipse(fob_hand, "V12FobCenter", 4.2, 4.2, ids, fill=BRASS_HI, stroke=INK, stroke_w=1.1)
    fob_glint = _make_glint_star(fob_ov, "V12FobGlint", 11.0, 25.0, 10.0, ids, fill=GOLD_GLINT)
    fob_wrap.insert(0, fob_ov)
    fob_nd.append(fob_wrap)

    # -------------------------------------------------------------------------
    # 5. `gilded_gavel` (Lapel pin — emphatic miniature tap bob + brass strike star!)
    # -------------------------------------------------------------------------
    gav_nd = find_by_name(candidate_ab, "Node", "Lapel_gilded_gavel")
    gav_kids = list(gav_nd)
    gav_wrap = ET.Element("Node", {"x": "-12.0", "y": "14.0", "rotation": "0.0", "name": "V12Living_GavelSwayWrap", "id": ids.next()})
    for ch in gav_kids:
        gav_nd.remove(ch)
        cx = float(ch.get("x", "0.0")) + 12.0
        cy = float(ch.get("y", "0.0")) - 14.0
        ch.set("x", f"{cx:.1f}")
        ch.set("y", f"{cy:.1f}")
        gav_wrap.append(ch)
    gav_ov = ET.Element("Node", {"x": "12.0", "y": "-14.0", "name": "V12Living_GavelOverlay", "id": ids.next()})
    gav_spark = _make_glint_star(gav_ov, "V12GavelSpark", 22.0, -24.0, 13.0, ids, fill=GOLD_GLINT)
    gav_wrap.insert(0, gav_ov)
    gav_nd.append(gav_wrap)

    # -------------------------------------------------------------------------
    # Build 3 animations: gentle idle (72f loop), energetic active (48f loop), static RM (6f hold)
    # -------------------------------------------------------------------------
    TWO_PI = 6.2831853
    clk_l_id = clk_l.get("id")
    clk_r_id = clk_r.get("id")
    fob_wrap_id = fob_wrap.get("id")
    fob_hand_id = fob_hand.get("id")
    gav_wrap_id = gav_wrap.get("id")

    # A. Gentle Idle (72f seamless loop)
    a_idle = ET.SubElement(
        candidate_ab, "LinearAnimation", {"fps": "60", "duration": "72", "loopValue": "loop", "name": "v12_boss_w_idle", "id": ids.next()}
    )
    # Antler cogs tick steadily & smoothly in opposing mesh directions!
    add_double_track(a_idle, gear_l1, 15, [(0, 0.0, "linear", None), (72, TWO_PI / 4.0, "linear", None)], ids)
    add_double_track(a_idle, gear_l2, 15, [(0, 0.0, "linear", None), (72, -TWO_PI / 3.0, "linear", None)], ids)
    add_double_track(a_idle, gear_r1, 15, [(0, 0.0, "linear", None), (72, -TWO_PI / 4.0, "linear", None)], ids)
    add_double_track(a_idle, gear_r2, 15, [(0, 0.0, "linear", None), (72, TWO_PI / 3.0, "linear", None)], ids)
    add_double_track(a_idle, clk_l_id, 15, [(0, 0.0, "linear", None), (72, TWO_PI, "linear", None)], ids)
    add_double_track(a_idle, clk_r_id, 15, [(0, 0.0, "linear", None), (72, TWO_PI, "linear", None)], ids)
    add_double_track(a_idle, spark_l, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_idle, spark_r, 18, [(0, 0.0, "hold", None)], ids)

    # Crown gentle alternating glint twinkle
    for i, gid in enumerate(crown_glints):
        t0 = i * 16
        t1 = min(68, t0 + 10)
        t2 = min(71, t0 + 22)
        add_double_track(a_idle, gid, 18, [(0, 0.0, "linear", None), (t0, 0.0, "linear", None), (t1, 0.85, "linear", None), (t2, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)
        add_double_track(a_idle, gid, 15, [(0, 0.0, "linear", None), (72, 0.7854, "linear", None)], ids)

    # Goggles subtle quiet sheen
    for sid, lx in zip(gog_sheen_ids, (-44.0, 44.0)):
        add_double_track(a_idle, sid, 13, [(0, lx - 34.0, "linear", None), (36, lx + 34.0, "linear", None), (72, lx - 34.0, "linear", None)], ids)
        add_double_track(a_idle, sid, 18, [(0, 0.0, "linear", None), (10, 0.45, "linear", None), (28, 0.45, "linear", None), (36, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, gog_spark, 18, [(0, 0.0, "hold", None)], ids)

    # Pocket-watch fob gentle pendulum sway + ticking watch hand
    add_double_track(a_idle, fob_wrap_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (18, 0.09, "cubic", (0.4, 0, 0.6, 1)), (54, -0.09, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, fob_hand_id, 15, [(0, 0.0, "linear", None), (72, TWO_PI, "linear", None)], ids)
    add_double_track(a_idle, fob_glint, 18, [(0, 0.0, "linear", None), (24, 0.85, "linear", None), (42, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)

    # Gilded gavel subtle resting poise
    add_double_track(a_idle, gav_wrap_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (36, -0.04, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, gav_spark, 18, [(0, 0.0, "hold", None)], ids)

    # B. Energetic Active (48f seamless loop — speaking, smug, deadlock, shocked, victorious, dancing!)
    a_act = ET.SubElement(
        candidate_ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "v12_boss_w_active", "id": ids.next()}
    )
    # Antler cogs whirring briskly + escapement sparks popping!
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

    # Crown vibrant faceted jewel sparkle cascade!
    for i, gid in enumerate(crown_glints):
        t0 = i * 10
        t1 = min(42, t0 + 8)
        t2 = min(46, t0 + 18)
        add_double_track(a_act, gid, 18, [(0, 0.15, "linear", None), (t0, 0.15, "linear", None), (t1, 1.0, "linear", None), (t2, 0.15, "linear", None), (48, 0.15, "linear", None)], ids)
        add_double_track(a_act, gid, 16, [(0, 0.55, "linear", None), (t1, 1.25, "linear", None), (t2, 0.55, "linear", None), (48, 0.55, "linear", None)], ids)
        add_double_track(a_act, gid, 17, [(0, 0.55, "linear", None), (t1, 1.25, "linear", None), (t2, 0.55, "linear", None), (48, 0.55, "linear", None)], ids)
        add_double_track(a_act, gid, 15, [(0, 0.0, "linear", None), (48, 1.5708, "linear", None)], ids)

    # Goggles bright double-lens glass sweep + rim glint spark!
    for sid, lx in zip(gog_sheen_ids, (-44.0, 44.0)):
        add_double_track(a_act, sid, 13, [(0, lx - 34.0, "cubic", (0.2, 0, 0.4, 1)), (24, lx + 34.0, "linear", None), (48, lx - 34.0, "linear", None)], ids)
        add_double_track(a_act, sid, 18, [(0, 0.0, "linear", None), (6, 0.90, "linear", None), (18, 0.90, "linear", None), (26, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, gog_spark, 18, [(0, 0.0, "linear", None), (14, 1.0, "linear", None), (28, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, gog_spark, 16, [(0, 0.5, "linear", None), (14, 1.2, "linear", None), (28, 0.5, "linear", None), (48, 0.5, "linear", None)], ids)
    add_double_track(a_act, gog_spark, 17, [(0, 0.5, "linear", None), (14, 1.2, "linear", None), (28, 0.5, "linear", None), (48, 0.5, "linear", None)], ids)

    # Pocket-watch fob lively aristocratic swing + brisk watch hand + crystal flash!
    add_double_track(a_act, fob_wrap_id, 15, [(0, 0.0, "cubic", (0.3, 0, 0.5, 1)), (12, 0.22, "cubic", (0.3, 0, 0.5, 1)), (36, -0.22, "cubic", (0.3, 0, 0.5, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, fob_hand_id, 15, [(0, 0.0, "linear", None), (48, TWO_PI, "linear", None)], ids)
    add_double_track(a_act, fob_glint, 18, [(0, 0.0, "linear", None), (14, 1.0, "linear", None), (28, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, fob_glint, 16, [(0, 0.6, "linear", None), (14, 1.2, "linear", None), (28, 0.6, "linear", None), (48, 0.6, "linear", None)], ids)
    add_double_track(a_act, fob_glint, 17, [(0, 0.6, "linear", None), (14, 1.2, "linear", None), (28, 0.6, "linear", None), (48, 0.6, "linear", None)], ids)

    # Gilded gavel emphatic rhythmic tap + gold strike star!
    add_double_track(a_act, gav_wrap_id, 15, [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (10, -0.24, "cubic", (0.1, 0, 0.2, 1)), (18, 0.14, "cubic", (0.2, 0, 0.4, 1)), (34, -0.06, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, gav_spark, 18, [(0, 0.0, "hold", None), (16, 0.0, "linear", None), (20, 1.0, "linear", None), (34, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, gav_spark, 16, [(0, 0.5, "hold", None), (20, 1.25, "linear", None), (34, 0.5, "linear", None), (48, 0.5, "linear", None)], ids)
    add_double_track(a_act, gav_spark, 17, [(0, 0.5, "hold", None), (20, 1.25, "linear", None), (34, 0.5, "linear", None), (48, 0.5, "linear", None)], ids)

    # C. Reduce Motion Static Key-Pose (0.0000% drift, crisp readable state!)
    a_rm = ET.SubElement(
        candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "v12_boss_w_rm", "id": ids.next()}
    )
    for gid in (gear_l1, gear_l2, gear_r1, gear_r2, clk_l_id, clk_r_id, fob_wrap_id, fob_hand_id, gav_wrap_id):
        add_double_track(a_rm, gid, 15, [(0, 0.0, "hold", None)], ids)
    for op_id in (spark_l, spark_r, gog_spark, fob_glint, gav_spark, *gog_sheen_ids):
        add_double_track(a_rm, op_id, 18, [(0, 0.0, "hold", None)], ids)
    for i, gid in enumerate(crown_glints):
        add_double_track(a_rm, gid, 18, [(0, 0.75 if i == 3 else 0.0, "hold", None)], ids)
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

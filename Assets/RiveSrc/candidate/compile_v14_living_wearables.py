#!/usr/bin/env python3
"""v14 — Living Shipping Wearables (`compile_v14_living_wearables.py`, zero wire/catalog changes).

Brings all remaining high-visibility shipping favorites to life with compact ViewModel-bound
bidirectional sub-rigs (`LooneyFaceVM`, `wire_bidirectional_fx_sm`, `0` extra sprites, `0.0000%`
Reduce Motion drift) and disjoint `V14LivingWearablesLayer` sprite-articulation wrappers:

  Hats & Hair:
    1. `bowler`             — Smug brim pop (`V14BowlerWrap` lift/tip + `BowlerPopFX` comic rays)
    2. `straw_boater`       — Prairie-breeze jaunty tilt (`V14BoaterWrap` + `V12BoaterRibbons`)
    3. `jazz_cloche`        — Cascading 1920s Art Deco gold/ivory beaded brim fringe + peacock tip (`ClocheFringeFX`)
    4. `feather_fascinator` — Articulated brass-pinned curling ostrich plume pendulum sway (`FascinatorPlumeFX`)
    5. `opera_plume`        — Twin curling ivory opera plumes pendulum sway + brass lens glints (`OperaPlumeFX`)
    6. `giant_head_bow`     — Perky elastic squash-stretch bounce (`V14GiantBowWrap`) + fluttering ribbon tails (`GiantBowFX`)
    7. `filibuster_laurel`  — Victory gold-leaf shimmer & radiant laurel burst on `victorious`/`winFlourish`/`pollSweepWin` (`LaurelVictoryFX`)
    8. `powdered_wig`       — Explosive crosshatched chalk-dust puff clouds on `shocked`/`deadlock`/`loseWince`/`convictionClash` (`WigChalkPuffFX`)

  Eyewear & Lapels:
    9.  `round_shades`      — Dramatic clipped twin-lens glint on `smug`/`victorious`/`winFlourish` (`RoundShadesGlintFX`) + cheeky drop-down nose-bridge peek on `shocked` (`V14DropPeek_round_shades`)
    10. `cat_eye`           — Dramatic clipped swept-lens glint on `smug`/`victorious`/`winFlourish` (`CatEyeGlintFX`) + cheeky drop-down nose-bridge peek on `shocked` (`V14DropPeek_cat_eye`)
    11. `presidential_sash` — Swinging braided gold-bullion hip tassel + sash sheen (`SashTasselFX`)
    12. `campaign_rosette`  — Independently fluttering twin crimson/gold swallowtail ribbons + seal glint (`RosetteRibbonsFX`)
    13. `crescent_moon`     — Top-pinned brass pendulum swing (`V14CrescentWrap`) + celestial star twinkle
    14. `brass_key`         — Enhanced pendulum swing (coordinated with `V12BossWearablesLayer`)
"""

from __future__ import annotations

import math
import xml.etree.ElementTree as ET

from subrigs.contract import (
    BRASS,
    BRASS_DK,
    BRASS_LT,
    CRIMSON,
    EMERALD,
    GOLD,
    INK,
    INK_SOFT,
    PAPER_CREAM,
    PAPER_RIM,
    make_component_artboard,
    make_ellipse_shape,
    make_poly_shape,
    make_rect_shape,
    mount_nested_front,
    reverse_visual_children,
    wire_bidirectional_fx_sm,
)

GOLD_GLINT = "FFFFF2C2"
GLASS_FLASH = "CCFFFBF0"
CHALK_CLOUD = "EEF7F2E8"
IVORY_PLUME = "FFF5ECD8"
IVORY_SHADE = "FFDCC9A8"
PEACOCK_TEAL = "FF2A7A6E"
DAMASK_CRIMSON = "FF8C2022"
NAVY_RIBBON = "FF1E2D47"

V14_WEARABLE_ARTBOARD_NAMES: set[str] = {
    "BowlerPopFX", "BowlerPopFXComponent",
    "ClocheFringeFX", "ClocheFringeFXComponent",
    "FascinatorPlumeFX", "FascinatorPlumeFXComponent",
    "OperaPlumeFX", "OperaPlumeFXComponent",
    "GiantBowFX", "GiantBowFXComponent",
    "LaurelVictoryFX", "LaurelVictoryFXComponent",
    "WigChalkPuffFX", "WigChalkPuffFXComponent",
    "RoundShadesGlintFX", "RoundShadesGlintFXComponent",
    "CatEyeGlintFX", "CatEyeGlintFXComponent",
    "SashTasselFX", "SashTasselFXComponent",
    "RosetteRibbonsFX", "RosetteRibbonsFXComponent",
}

V14_WEARABLE_MOUNT_NAMES: set[str] = {
    "BowlerPopFXMount",
    "ClocheFringeFXMount",
    "FascinatorPlumeFXMount",
    "OperaPlumeFXMount",
    "GiantBowFXMount",
    "LaurelVictoryFXMount",
    "WigChalkPuffFXMount",
    "RoundShadesGlintFXMount",
    "CatEyeGlintFXMount",
    "SashTasselFXMount",
    "RosetteRibbonsFXMount",
    "V14CrescentOverlay",
}

V14_WEARABLE_WRAP_NAMES: tuple[str, ...] = (
    "V14BowlerWrap",
    "V14BoaterWrap",
    "V14GiantBowWrap",
    "V14DropPeek_round_shades",
    "V14DropPeek_cat_eye",
    "V14CrescentWrap",
)

V14_WEARABLE_LAYER_NAME = "V14LivingWearablesLayer"
V14_WEARABLE_ANIM_NAMES: set[str] = {
    "v14_wear_idle",
    "v14_wear_smug",
    "v14_wear_shocked",
    "v14_wear_active",
    "v14_wear_rm",
}


def _make_glint_star(
    parent: ET.Element,
    name: str,
    x: float,
    y: float,
    radius: float,
    ids,
    fill: str = GOLD_GLINT,
) -> str:
    nd = ET.SubElement(
        parent,
        "Node",
        {
            "x": f"{x:.1f}",
            "y": f"{y:.1f}",
            "rotation": "0.0",
            "scaleX": "0.6",
            "scaleY": "0.6",
            "opacity": "0.0",
            "name": name,
            "id": ids.next(),
        },
    )
    pts: list[tuple[float, float]] = []
    for k in range(8):
        ang = k * (math.pi / 4.0)
        rad = radius if k % 2 == 0 else radius * 0.28
        pts.append((math.cos(ang) * rad, math.sin(ang) * rad))
    make_poly_shape(nd, f"{name}Rim", [(px * 1.22, py * 1.22) for px, py in pts], ids, fill=PAPER_RIM)
    make_poly_shape(nd, f"{name}Fill", pts, ids, fill=fill, stroke=INK, stroke_w=1.2)
    reverse_visual_children(nd)
    return nd.get("id")  # type: ignore[return-value]


def _wrap_children_pivot(target: ET.Element, wrap_name: str, px: float, py: float, ids) -> ET.Element:
    """Wraps all existing visual children of `target` under a pivot node at `(px, py)` preserving geometry."""
    kids = list(target)
    wrap = ET.Element(
        "Node",
        {
            "x": f"{px:.1f}",
            "y": f"{py:.1f}",
            "rotation": "0.0",
            "scaleX": "1.0",
            "scaleY": "1.0",
            "name": wrap_name,
            "id": ids.next(),
        },
    )
    for ch in kids:
        target.remove(ch)
        cx = float(ch.get("x", "0.0")) - px
        cy = float(ch.get("y", "0.0")) - py
        ch.set("x", f"{cx:.1f}")
        ch.set("y", f"{cy:.1f}")
        wrap.append(ch)
    target.append(wrap)
    return wrap


def strip_v14_living_wearables(
    root: ET.Element,
    candidate_ab: ET.Element,
    find_parent,
) -> None:
    """Idempotently removes all v14 wearable sub-rigs, mounts, wrappers, animations & layer."""
    for ch in list(root):
        if ch.tag in ("Artboard", "ComponentAsset") and ch.get("name", "") in V14_WEARABLE_ARTBOARD_NAMES:
            root.remove(ch)

    for nd in [el for el in candidate_ab.iter("Node") if el.get("name", "") in V14_WEARABLE_MOUNT_NAMES]:
        find_parent(candidate_ab, nd).remove(nd)

    for wname in V14_WEARABLE_WRAP_NAMES:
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
                if abs(cx) > 1e-4:
                    ch.set("x", f"{cx:.1f}")
                elif ch.tag == "Shape":
                    ch.attrib.pop("x", None)
                elif ch.get("x") is not None:
                    ch.set("x", "0.0")
                if abs(cy) > 1e-4:
                    ch.set("y", f"{cy:.1f}")
                elif ch.tag == "Shape":
                    ch.attrib.pop("y", None)
                elif ch.get("y") is not None:
                    ch.set("y", "0.0")
            parent.remove(wrap)
            for off, ch in enumerate(kids):
                parent.insert(idx + off, ch)

    sm = candidate_ab.find("StateMachine")
    if sm is not None:
        for layer in list(sm.findall("StateMachineLayer")):
            if layer.get("name") == V14_WEARABLE_LAYER_NAME:
                sm.remove(layer)

    for an in list(candidate_ab.findall("LinearAnimation")):
        if an.get("name") in V14_WEARABLE_ANIM_NAMES:
            candidate_ab.remove(an)


# ---------------------------------------------------------------------------
# 1. BowlerPopFX (smug brim pop comic pop-rays + brass tip twinkle!)
# ---------------------------------------------------------------------------
def _build_bowler_pop_fx(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "BowlerPopFX", 240, 180, 3200, 0, fvm_id, finst_id, ids)

    ray_ids: list[str] = []
    ray_specs = [
        (-78.0, -34.0, -0.62),
        (-52.0, -56.0, -0.24),
        (68.0, -40.0, 0.56),
    ]
    for i, (rx, ry, rrot) in enumerate(ray_specs):
        rn = ET.SubElement(
            ctr,
            "Node",
            {"x": f"{rx:.1f}", "y": f"{ry:.1f}", "rotation": f"{rrot:.2f}", "scaleX": "0.5", "scaleY": "0.5", "opacity": "0.0", "name": f"BowlerRay_{i}", "id": ids.next()},
        )
        make_poly_shape(rn, f"BRRim_{i}", [(-3.5, 10), (0, -14), (3.5, 10)], ids, fill=PAPER_RIM)
        make_poly_shape(rn, f"BRFill_{i}", [(-2.0, 8), (0, -11), (2.0, 8)], ids, fill=GOLD_GLINT, stroke=INK, stroke_w=1.3)
        reverse_visual_children(rn)
        ray_ids.append(rn.get("id"))  # type: ignore[arg-type]

    star_id = _make_glint_star(ctr, "BowlerBrimStar", -64.0, 22.0, 11.5, ids)
    reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "60", "loopValue": "loop", "name": "bowler_idle", "id": ids.next()})
    for rid in ray_ids:
        add_double_track(a_idle, rid, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_idle, star_id, 18, [(0, 0.0, "linear", None), (26, 0.72, "linear", None), (46, 0.0, "linear", None), (60, 0.0, "linear", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "bowler_smug_pop", "id": ids.next()})
    for i, rid in enumerate(ray_ids):
        rx0, ry0, _ = ray_specs[i]
        t0 = i * 4
        add_double_track(a_act, rid, 14, [(0, ry0 + 10.0, "cubic", (0.15, 0, 0.35, 1)), (16, ry0 - 12.0, "cubic", (0.3, 0, 0.6, 1)), (48, ry0 + 10.0, "linear", None)], ids)
        add_double_track(a_act, rid, 16, [(0, 0.45, "cubic", (0.15, 0, 0.35, 1)), (14, 1.25, "linear", None), (34, 0.6, "linear", None), (48, 0.45, "linear", None)], ids)
        add_double_track(a_act, rid, 17, [(0, 0.45, "cubic", (0.15, 0, 0.35, 1)), (14, 1.25, "linear", None), (34, 0.6, "linear", None), (48, 0.45, "linear", None)], ids)
        add_double_track(a_act, rid, 18, [(0, 0.0, "linear", None), (max(2, t0), 0.0, "linear", None), (t0 + 10, 0.98, "linear", None), (t0 + 28, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, star_id, 18, [(0, 0.0, "linear", None), (12, 1.0, "linear", None), (32, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, star_id, 16, [(0, 0.5, "linear", None), (12, 1.25, "linear", None), (32, 0.5, "linear", None), (48, 0.5, "linear", None)], ids)
    add_double_track(a_act, star_id, 17, [(0, 0.5, "linear", None), (12, 1.25, "linear", None), (32, 0.5, "linear", None), (48, 0.5, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "bowler_rm_static", "id": ids.next()})
    for rid in ray_ids + [star_id]:
        add_double_track(a_rm, rid, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "BowlerPopFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("smug", "victorious"),
        active_triggers=("winFlourish", "authenticMirror", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 2. ClocheFringeFX (1920s Art Deco swaying beaded fringe + peacock plume tip!)
# ---------------------------------------------------------------------------
def _build_cloche_fringe_fx(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "ClocheFringeFX", 240, 220, 3480, 0, fvm_id, finst_id, ids)

    # 6 cascading gold & ivory beaded fringe tassels anchored flush along the curved cloche brim
    strand_specs = [
        (-66.0, 16.0, 22.0),
        (-42.0, 28.0, 25.0),
        (-16.0, 42.0, 27.0),
        (10.0, 52.0, 26.0),
        (34.0, 62.0, 23.0),
        (54.0, 68.0, 19.0),
    ]
    strand_ids: list[str] = []
    for i, (sx, sy, slen) in enumerate(strand_specs):
        sn = ET.SubElement(ctr, "Node", {"x": f"{sx:.1f}", "y": f"{sy:.1f}", "rotation": "0.0", "name": f"ClocheBead_{i}", "id": ids.next()})
        make_poly_shape(sn, f"CBStr_{i}", [(0, 0), (0, slen)], ids, closed=False, stroke=PAPER_RIM, stroke_w=3.6)
        make_poly_shape(sn, f"CBInk_{i}", [(0, 0), (0, slen)], ids, closed=False, stroke=BRASS_DK, stroke_w=1.8)
        make_ellipse_shape(sn, f"CBMid_{i}", 5.4, 5.4, ids, y=slen * 0.48, fill=PAPER_CREAM, stroke=INK, stroke_w=1.0)
        make_ellipse_shape(sn, f"CBTipRim_{i}", 9.6, 11.4, ids, y=slen, fill=PAPER_RIM)
        make_ellipse_shape(sn, f"CBTip_{i}", 6.8, 8.6, ids, y=slen, fill=BRASS_LT if i % 2 == 0 else GOLD, stroke=INK, stroke_w=1.3)
        reverse_visual_children(sn)
        strand_ids.append(sn.get("id"))  # type: ignore[arg-type]

    # Articulated peacock feather eye swaying at upper-right crown (+34, -22)
    feather = ET.SubElement(ctr, "Node", {"x": "34.0", "y": "-22.0", "rotation": "0.0", "name": "ClochePeacockTip", "id": ids.next()})
    make_poly_shape(feather, "CPFStem", [(0, 0), (14, -28), (18, -56)], ids, closed=False, stroke=BRASS_LT, stroke_w=2.0)
    make_ellipse_shape(feather, "CPFEyeRim", 20.0, 26.0, ids, x=17, y=-54, fill=PAPER_RIM)
    make_ellipse_shape(feather, "CPFEyeTeal", 15.0, 21.0, ids, x=17, y=-54, fill=PEACOCK_TEAL, stroke=INK, stroke_w=1.4)
    make_ellipse_shape(feather, "CPFEyeGold", 9.0, 12.0, ids, x=17, y=-55, fill=GOLD, stroke=INK, stroke_w=1.0)
    make_ellipse_shape(feather, "CPFEyeCore", 4.5, 6.0, ids, x=17, y=-56, fill=NAVY_RIBBON)
    reverse_visual_children(feather)
    feather_id = feather.get("id")

    glint_id = _make_glint_star(ctr, "ClocheBeadGlint", 20.0, 24.0, 10.5, ids)
    reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "72", "loopValue": "loop", "name": "cloche_idle", "id": ids.next()})
    for i, sid in enumerate(strand_ids):
        amp = 0.085 + (i % 3) * 0.015
        p1 = 14 + i * 3
        p2 = min(66, p1 + 36)
        add_double_track(a_idle, sid, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (p1, amp, "cubic", (0.4, 0, 0.6, 1)), (p2, -amp, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, feather_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (24, 0.07, "cubic", (0.4, 0, 0.6, 1)), (54, -0.07, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, glint_id, 18, [(0, 0.0, "linear", None), (28, 0.80, "linear", None), (48, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "cloche_shimmy", "id": ids.next()})
    for i, sid in enumerate(strand_ids):
        amp = 0.24 + (i % 2) * 0.05
        p1 = 8 + i * 2
        p2 = min(44, p1 + 24)
        add_double_track(a_act, sid, 15, [(0, 0.0, "cubic", (0.25, 0, 0.45, 1)), (p1, amp, "cubic", (0.25, 0, 0.45, 1)), (p2, -amp, "cubic", (0.25, 0, 0.45, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, feather_id, 15, [(0, 0.0, "cubic", (0.25, 0, 0.45, 1)), (12, 0.19, "cubic", (0.25, 0, 0.45, 1)), (36, -0.19, "cubic", (0.25, 0, 0.45, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, glint_id, 18, [(0, 0.0, "linear", None), (16, 1.0, "linear", None), (32, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "cloche_rm_static", "id": ids.next()})
    for sid in strand_ids + [feather_id]:
        add_double_track(a_rm, sid, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, glint_id, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "ClocheFringeFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "smug", "victorious", "dancing", "shocked", "deadlock"),
        active_triggers=("shout", "winFlourish", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 3 & 4. FascinatorPlumeFX & OperaPlumeFX (articulated pendulum plume sway!)
# ---------------------------------------------------------------------------
def _build_plume_sway_fx(
    root, name, stage_x, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track,
    *,
    pivot_x: float,
    pivot_y: float,
    tip_scale: float,
    opera_glints: bool,
):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, name, 240, 240, stage_x, 0, fvm_id, finst_id, ids)

    plume = ET.SubElement(
        ctr,
        "Node",
        {"x": f"{pivot_x:.1f}", "y": f"{pivot_y:.1f}", "rotation": "0.0", "scaleX": f"{tip_scale:.2f}", "scaleY": f"{tip_scale:.2f}", "name": f"{name}Plume", "id": ids.next()},
    )
    # Lush arching 1920s gouache-style ostrich plume tip hinged at brooch/clasp
    outer = [(0, 0), (10, -28), (30, -56), (56, -70), (76, -60), (80, -34), (66, -18), (58, -32), (42, -38), (22, -22), (8, -2)]
    inner = [(2, -2), (12, -26), (31, -52), (55, -65), (71, -56), (74, -36), (65, -24), (58, -36), (42, -41), (22, -25), (7, -4)]
    make_poly_shape(plume, f"{name}Rim", [(x * 1.05, y * 1.05) for x, y in outer], ids, fill=PAPER_RIM)
    make_poly_shape(plume, f"{name}Body", inner, ids, fill=IVORY_PLUME, stroke=INK, stroke_w=1.6)
    make_poly_shape(plume, f"{name}Quill", [(3, -4), (24, -34), (48, -51), (66, -48)], ids, closed=False, stroke=IVORY_SHADE, stroke_w=2.0)
    make_poly_shape(plume, f"{name}Barb1", [(22, -30), (38, -26)], ids, closed=False, stroke=INK_SOFT, stroke_w=1.1)
    make_poly_shape(plume, f"{name}Barb2", [(38, -46), (56, -42)], ids, closed=False, stroke=INK_SOFT, stroke_w=1.1)
    # Small brass feather pinhead anchoring the hinge cleanly
    make_ellipse_shape(plume, f"{name}Pin", 9.0, 9.0, ids, fill=BRASS_LT, stroke=INK, stroke_w=1.3)
    reverse_visual_children(plume)
    plume_id = plume.get("id")

    glint_ids: list[str] = []
    if opera_glints:
        glint_ids.append(_make_glint_star(ctr, f"{name}LensG0", -36.0, 18.0, 10.0, ids))
        glint_ids.append(_make_glint_star(ctr, f"{name}LensG1", -8.0, 14.0, 9.0, ids))
    else:
        glint_ids.append(_make_glint_star(ctr, f"{name}BroochG", pivot_x - 2.0, pivot_y + 6.0, 10.0, ids))
    reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "72", "loopValue": "loop", "name": f"{name.lower()}_idle", "id": ids.next()})
    add_double_track(a_idle, plume_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (18, 0.095, "cubic", (0.4, 0, 0.6, 1)), (54, -0.085, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    for i, gid in enumerate(glint_ids):
        t0 = 16 + i * 24
        add_double_track(a_idle, gid, 18, [(0, 0.0, "linear", None), (t0, 0.80, "linear", None), (min(70, t0 + 18), 0.0, "linear", None), (72, 0.0, "linear", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": f"{name.lower()}_sway", "id": ids.next()})
    add_double_track(a_act, plume_id, 15, [(0, 0.0, "cubic", (0.25, 0, 0.45, 1)), (12, 0.23, "cubic", (0.25, 0, 0.45, 1)), (36, -0.21, "cubic", (0.25, 0, 0.45, 1)), (48, 0.0, "linear", None)], ids)
    for i, gid in enumerate(glint_ids):
        t0 = 10 + i * 18
        add_double_track(a_act, gid, 18, [(0, 0.0, "linear", None), (t0, 1.0, "linear", None), (min(46, t0 + 16), 0.0, "linear", None), (48, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": f"{name.lower()}_rm_static", "id": ids.next()})
    add_double_track(a_rm, plume_id, 15, [(0, 0.0, "hold", None)], ids)
    for gid in glint_ids:
        add_double_track(a_rm, gid, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, f"{name}SM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "smug", "victorious", "dancing", "shocked", "deadlock"),
        active_triggers=("shout", "winFlourish", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 5. GiantBowFX (fluttering twin silk bow tails + ribbon glint!)
# ---------------------------------------------------------------------------
def _build_giant_bow_fx(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "GiantBowFX", 240, 180, 4320, 0, fvm_id, finst_id, ids)

    tail_l = ET.SubElement(ctr, "Node", {"x": "-12.0", "y": "8.0", "rotation": "0.0", "name": "GBowTailL", "id": ids.next()})
    make_poly_shape(tail_l, "GBTLRim", [(2, -2), (-24, 42), (-10, 48), (0, 38), (8, 52), (14, 6)], ids, fill=PAPER_RIM)
    make_poly_shape(tail_l, "GBTLFill", [(2, 0), (-20, 40), (-10, 44), (-1, 34), (6, 47), (11, 6)], ids, fill=DAMASK_CRIMSON, stroke=INK, stroke_w=1.5)
    make_poly_shape(tail_l, "GBTLTrim", [(-4, 12), (-11, 36)], ids, closed=False, stroke=GOLD, stroke_w=1.4)
    reverse_visual_children(tail_l)

    tail_r = ET.SubElement(ctr, "Node", {"x": "14.0", "y": "6.0", "rotation": "0.0", "name": "GBowTailR", "id": ids.next()})
    make_poly_shape(tail_r, "GBTRRim", [(-2, -2), (28, 38), (16, 46), (5, 36), (-2, 48), (-12, 6)], ids, fill=PAPER_RIM)
    make_poly_shape(tail_r, "GBTRFill", [(-2, 0), (24, 36), (14, 42), (4, 32), (-2, 44), (-9, 6)], ids, fill=DAMASK_CRIMSON, stroke=INK, stroke_w=1.5)
    make_poly_shape(tail_r, "GBTRTrim", [(4, 10), (14, 32)], ids, closed=False, stroke=GOLD, stroke_w=1.4)
    reverse_visual_children(tail_r)

    glint_id = _make_glint_star(ctr, "GBowKnotGlint", 0.0, -4.0, 10.5, ids)
    reverse_visual_children(ctr)
    tl_id, tr_id = tail_l.get("id"), tail_r.get("id")

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "72", "loopValue": "loop", "name": "gbow_idle", "id": ids.next()})
    add_double_track(a_idle, tl_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (18, 0.09, "cubic", (0.4, 0, 0.6, 1)), (54, -0.07, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, tr_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (24, -0.09, "cubic", (0.4, 0, 0.6, 1)), (58, 0.07, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, glint_id, 18, [(0, 0.0, "linear", None), (26, 0.78, "linear", None), (46, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "gbow_perky", "id": ids.next()})
    add_double_track(a_act, tl_id, 15, [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (12, 0.24, "cubic", (0.2, 0, 0.4, 1)), (36, -0.20, "cubic", (0.2, 0, 0.4, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, tr_id, 15, [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (12, -0.24, "cubic", (0.2, 0, 0.4, 1)), (36, 0.20, "cubic", (0.2, 0, 0.4, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, glint_id, 18, [(0, 0.0, "linear", None), (16, 1.0, "linear", None), (32, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "gbow_rm_static", "id": ids.next()})
    add_double_track(a_rm, tl_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, tr_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, glint_id, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "GiantBowFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "smug", "victorious", "dancing", "shocked"),
        active_triggers=("shout", "winFlourish", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 6. LaurelVictoryFX (cascading gold-leaf shimmer & victory rays on win!)
# ---------------------------------------------------------------------------
def _build_laurel_victory_fx(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "LaurelVictoryFX", 260, 180, 4600, 0, fvm_id, finst_id, ids)

    # 5 shimmering gold-leaf burst stars + 4 floating victory gold-leaf cutouts around crown
    star_specs = [(-94.0, -6.0, 13.5), (-56.0, -34.0, 12.5), (0.0, -44.0, 15.0), (56.0, -32.0, 12.5), (94.0, -4.0, 13.5)]
    stars = [_make_glint_star(ctr, f"LVStar_{i}", sx, sy, sr, ids, fill=GOLD_GLINT if i % 2 == 0 else BRASS_LT) for i, (sx, sy, sr) in enumerate(star_specs)]

    leaf_ids: list[tuple[str, float]] = []
    for i, (lx, ly, lrot) in enumerate(((-74.0, -28.0, -0.4), (-22.0, -42.0, -0.15), (26.0, -40.0, 0.2), (74.0, -24.0, 0.45))):
        ln = ET.SubElement(
            ctr,
            "Node",
            {"x": f"{lx:.1f}", "y": f"{ly:.1f}", "rotation": f"{lrot:.2f}", "scaleX": "0.7", "scaleY": "0.7", "opacity": "0.0", "name": f"LVLeaf_{i}", "id": ids.next()},
        )
        make_poly_shape(ln, f"LVLRim_{i}", [(-10, 0), (0, -6), (11, 0), (0, 6)], ids, fill=PAPER_RIM)
        make_poly_shape(ln, f"LVLFill_{i}", [(-8, 0), (0, -4), (9, 0), (0, 4)], ids, fill=GOLD, stroke=INK, stroke_w=1.2)
        reverse_visual_children(ln)
        leaf_ids.append((ln.get("id"), ly))  # type: ignore[arg-type]

    reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "60", "loopValue": "loop", "name": "laurel_v_idle", "id": ids.next()})
    for sid in stars:
        add_double_track(a_idle, sid, 18, [(0, 0.0, "hold", None)], ids)
    for lid, _ in leaf_ids:
        add_double_track(a_idle, lid, 18, [(0, 0.0, "hold", None)], ids)

    a_win = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "laurel_v_shimmer", "id": ids.next()})
    for i, sid in enumerate(stars):
        t0 = i * 7
        t1 = min(40, t0 + 10)
        t2 = min(46, t0 + 22)
        add_double_track(a_win, sid, 18, [(0, 0.15, "linear", None), (t0, 0.15, "linear", None), (t1, 1.0, "linear", None), (t2, 0.15, "linear", None), (48, 0.15, "linear", None)], ids)
        add_double_track(a_win, sid, 16, [(0, 0.6, "linear", None), (t1, 1.35, "linear", None), (t2, 0.6, "linear", None), (48, 0.6, "linear", None)], ids)
        add_double_track(a_win, sid, 17, [(0, 0.6, "linear", None), (t1, 1.35, "linear", None), (t2, 0.6, "linear", None), (48, 0.6, "linear", None)], ids)
        add_double_track(a_win, sid, 15, [(0, 0.0, "linear", None), (48, 1.5708, "linear", None)], ids)
    for i, (lid, ly0) in enumerate(leaf_ids):
        t0 = i * 8
        add_double_track(a_win, lid, 14, [(0, ly0, "cubic", (0.2, 0, 0.5, 1)), (48, ly0 - 28.0, "linear", None)], ids)
        add_double_track(a_win, lid, 15, [(0, -0.35 + i * 0.2, "linear", None), (24, 0.45 - i * 0.15, "linear", None), (48, -0.35 + i * 0.2, "linear", None)], ids)
        add_double_track(a_win, lid, 18, [(0, 0.0, "linear", None), (max(4, t0), 0.96, "linear", None), (36, 0.80, "linear", None), (48, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "laurel_v_rm_static", "id": ids.next()})
    for i, sid in enumerate(stars):
        add_double_track(a_rm, sid, 18, [(0, 0.0, "hold", None)], ids)
    for lid, ly0 in leaf_ids:
        add_double_track(a_rm, lid, 18, [(0, 0.0, "hold", None)], ids)
        add_double_track(a_rm, lid, 14, [(0, ly0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "LaurelVictoryFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_win.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("victorious", "smug"),
        active_triggers=("winFlourish", "pollSweepWin", "authenticMirror"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 7. WigChalkPuffFX (explosive chalk-dust puff on shocked/deadlock!)
# ---------------------------------------------------------------------------
def _build_wig_chalk_puff_fx(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "WigChalkPuffFX", 280, 200, 4900, 0, fvm_id, finst_id, ids)

    puffs: list[tuple[str, float, float, float, float]] = []
    puff_specs = [
        (-86.0, -8.0, -124.0, -34.0, 24.0),
        (-54.0, -36.0, -78.0, -76.0, 28.0),
        (54.0, -38.0, 80.0, -78.0, 26.0),
        (88.0, -6.0, 126.0, -30.0, 24.0),
        (0.0, -48.0, 2.0, -88.0, 22.0),
    ]
    for i, (x0, y0, x1, y1, rad) in enumerate(puff_specs):
        pn = ET.SubElement(
            ctr,
            "Node",
            {"x": f"{x0:.1f}", "y": f"{y0:.1f}", "scaleX": "0.35", "scaleY": "0.35", "opacity": "0.0", "name": f"ChalkCloud_{i}", "id": ids.next()},
        )
        make_ellipse_shape(pn, f"CCRim_{i}", rad * 1.9, rad * 1.45, ids, fill=PAPER_RIM)
        make_ellipse_shape(pn, f"CCMain_{i}", rad * 1.55, rad * 1.15, ids, fill=CHALK_CLOUD, stroke=INK, stroke_w=1.5)
        make_ellipse_shape(pn, f"CCLobeA_{i}", rad * 0.95, rad * 0.85, ids, x=rad * 0.55, y=-rad * 0.20, fill=CHALK_CLOUD, stroke=INK, stroke_w=1.3)
        make_ellipse_shape(pn, f"CCLobeB_{i}", rad * 0.80, rad * 0.72, ids, x=-rad * 0.50, y=rad * 0.16, fill=CHALK_CLOUD, stroke=INK, stroke_w=1.2)
        make_poly_shape(pn, f"CCHatch_{i}", [(-rad * 0.25, rad * 0.12), (rad * 0.18, -rad * 0.10)], ids, closed=False, stroke=INK_SOFT, stroke_w=1.0)
        reverse_visual_children(pn)
        puffs.append((pn.get("id"), x0, y0, x1, y1))  # type: ignore[arg-type]

    reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "30", "loopValue": "loop", "name": "wig_chalk_idle", "id": ids.next()})
    for pid, _, _, _, _ in puffs:
        add_double_track(a_idle, pid, 18, [(0, 0.0, "hold", None)], ids)

    a_puff = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "42", "loopValue": "loop", "name": "wig_chalk_puff", "id": ids.next()})
    for i, (pid, x0, y0, x1, y1) in enumerate(puffs):
        add_double_track(a_puff, pid, 13, [(0, x0, "cubic", (0.12, 0, 0.35, 1)), (42, x1, "linear", None)], ids)
        add_double_track(a_puff, pid, 14, [(0, y0, "cubic", (0.12, 0, 0.35, 1)), (42, y1, "linear", None)], ids)
        add_double_track(a_puff, pid, 16, [(0, 0.35, "cubic", (0.15, 0, 0.35, 1)), (16, 1.18, "cubic", (0.3, 0, 0.6, 1)), (42, 0.72, "linear", None)], ids)
        add_double_track(a_puff, pid, 17, [(0, 0.35, "cubic", (0.15, 0, 0.35, 1)), (16, 1.18, "cubic", (0.3, 0, 0.6, 1)), (42, 0.72, "linear", None)], ids)
        add_double_track(a_puff, pid, 18, [(0, 0.0, "linear", None), (6, 0.96, "linear", None), (28, 0.85, "linear", None), (42, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "wig_chalk_rm_static", "id": ids.next()})
    for pid, x0, y0, _, _ in puffs:
        add_double_track(a_rm, pid, 13, [(0, x0, "hold", None)], ids)
        add_double_track(a_rm, pid, 14, [(0, y0, "hold", None)], ids)
        add_double_track(a_rm, pid, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "WigChalkPuffFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_puff.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("shocked", "deadlock"),
        active_triggers=("loseWince", "convictionClash", "flipFlopWince"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 8 & 9. RoundShadesGlintFX & CatEyeGlintFX (dramatic smug/win lens glint!)
# ---------------------------------------------------------------------------
def _build_shades_glint_fx(
    root, name, stage_x, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track,
    *,
    lenses: list[tuple[float, float, float, float]],  # (cx, cy, w, h)
    spark_pos: tuple[float, float],
):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, name, 220, 120, stage_x, 0, fvm_id, finst_id, ids)

    sheen_specs: list[tuple[str, float]] = []
    for idx, (lx, ly, lw, lh) in enumerate(lenses):
        clip_id = ids.next()
        make_ellipse_shape(ctr, f"{name}Clip_{idx}", lw, lh, ids, x=lx, y=ly, shape_id=clip_id)
        sh_nd = ET.SubElement(
            ctr,
            "Node",
            {"x": f"{lx - lw * 0.85:.1f}", "y": f"{ly:.1f}", "rotation": "0.46", "opacity": "0.0", "name": f"{name}Bar_{idx}", "id": ids.next()},
        )
        make_poly_shape(
            sh_nd,
            f"{name}BeamA_{idx}",
            [(-7.5, -lh), (7.5, -lh), (7.5, lh), (-7.5, lh)],
            ids,
            fill=GLASS_FLASH,
            clip_source_id=clip_id,
        )
        make_poly_shape(
            sh_nd,
            f"{name}BeamB_{idx}",
            [(11.5, -lh), (16.5, -lh), (16.5, lh), (11.5, lh)],
            ids,
            fill=GOLD_GLINT,
            clip_source_id=clip_id,
        )
        reverse_visual_children(sh_nd)
        sheen_specs.append((sh_nd.get("id"), lx))  # type: ignore[arg-type]

    spark_id = _make_glint_star(ctr, f"{name}Star", spark_pos[0], spark_pos[1], 12.5, ids)
    reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "72", "loopValue": "loop", "name": f"{name.lower()}_idle", "id": ids.next()})
    for sid, lx in sheen_specs:
        add_double_track(a_idle, sid, 13, [(0, lx - 36.0, "linear", None), (34, lx + 36.0, "linear", None), (72, lx - 36.0, "linear", None)], ids)
        add_double_track(a_idle, sid, 18, [(0, 0.0, "linear", None), (8, 0.32, "linear", None), (26, 0.32, "linear", None), (34, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, spark_id, 18, [(0, 0.0, "hold", None)], ids)

    a_glint = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "42", "loopValue": "loop", "name": f"{name.lower()}_glint", "id": ids.next()})
    for sid, lx in sheen_specs:
        add_double_track(a_glint, sid, 13, [(0, lx - 38.0, "cubic", (0.15, 0, 0.35, 1)), (22, lx + 38.0, "linear", None), (42, lx - 38.0, "linear", None)], ids)
        add_double_track(a_glint, sid, 18, [(0, 0.0, "linear", None), (4, 0.96, "linear", None), (18, 0.96, "linear", None), (24, 0.0, "linear", None), (42, 0.0, "linear", None)], ids)
    add_double_track(a_glint, spark_id, 18, [(0, 0.0, "linear", None), (12, 1.0, "linear", None), (28, 0.0, "linear", None), (42, 0.0, "linear", None)], ids)
    add_double_track(a_glint, spark_id, 16, [(0, 0.5, "linear", None), (12, 1.35, "linear", None), (28, 0.5, "linear", None), (42, 0.5, "linear", None)], ids)
    add_double_track(a_glint, spark_id, 17, [(0, 0.5, "linear", None), (12, 1.35, "linear", None), (28, 0.5, "linear", None), (42, 0.5, "linear", None)], ids)
    add_double_track(a_glint, spark_id, 15, [(0, 0.0, "linear", None), (42, 1.5708, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": f"{name.lower()}_rm_static", "id": ids.next()})
    for sid, lx in sheen_specs:
        add_double_track(a_rm, sid, 13, [(0, lx - 36.0, "hold", None)], ids)
        add_double_track(a_rm, sid, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, spark_id, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, f"{name}SM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_glint.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("smug", "victorious"),
        active_triggers=("winFlourish", "authenticMirror", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 10. SashTasselFX (presidential_sash braided gold bullion tassel swing!)
# ---------------------------------------------------------------------------
def _build_sash_tassel_fx(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "SashTasselFX", 160, 180, 5740, 0, fvm_id, finst_id, ids)

    tassel = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "0.0", "rotation": "0.0", "name": "SashBullionTassel", "id": ids.next()})
    make_poly_shape(tassel, "STasRim", [(-8, 4), (8, 4), (17, 56), (2, 60), (-15, 56)], ids, fill=PAPER_RIM)
    make_poly_shape(tassel, "STasFill", [(-6, 6), (6, 6), (14, 52), (1, 56), (-12, 52)], ids, fill=BRASS, stroke=INK, stroke_w=1.5)
    for sx in (-6.0, -1.0, 4.0, 8.5):
        make_poly_shape(tassel, f"STasStrand_{int(sx + 10)}", [(sx * 0.45, 14), (sx * 1.15, 51)], ids, closed=False, stroke=BRASS_LT, stroke_w=1.4)
    make_ellipse_shape(tassel, "STasCap", 14.0, 11.0, ids, y=5.0, fill=BRASS_LT, stroke=INK, stroke_w=1.4)
    reverse_visual_children(tassel)
    tas_id = tassel.get("id")

    glint_id = _make_glint_star(ctr, "SashMedallionGlint", 2.0, -10.0, 11.0, ids)
    reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "72", "loopValue": "loop", "name": "sash_t_idle", "id": ids.next()})
    add_double_track(a_idle, tas_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (18, 0.11, "cubic", (0.4, 0, 0.6, 1)), (54, -0.10, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, glint_id, 18, [(0, 0.0, "linear", None), (26, 0.85, "linear", None), (46, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "sash_t_flutter", "id": ids.next()})
    add_double_track(a_act, tas_id, 15, [(0, 0.0, "cubic", (0.25, 0, 0.45, 1)), (12, 0.28, "cubic", (0.25, 0, 0.45, 1)), (36, -0.26, "cubic", (0.25, 0, 0.45, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, glint_id, 18, [(0, 0.0, "linear", None), (16, 1.0, "linear", None), (32, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "sash_t_rm_static", "id": ids.next()})
    add_double_track(a_rm, tas_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, glint_id, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "SashTasselFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "smug", "victorious", "dancing", "shocked", "deadlock"),
        active_triggers=("shout", "winFlourish", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 11. RosetteRibbonsFX (campaign_rosette twin fluttering swallowtail ribbons!)
# ---------------------------------------------------------------------------
def _build_rosette_ribbons_fx(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "RosetteRibbonsFX", 140, 160, 5940, 0, fvm_id, finst_id, ids)

    rib_l = ET.SubElement(ctr, "Node", {"x": "-6.0", "y": "0.0", "rotation": "0.0", "name": "RosRibL", "id": ids.next()})
    make_poly_shape(rib_l, "RRLRim", [(3, -2), (-14, 34), (-6, 28), (1, 38), (9, 2)], ids, fill=PAPER_RIM)
    make_poly_shape(rib_l, "RRLFill", [(2, 0), (-11, 31), (-5, 25), (1, 34), (7, 2)], ids, fill=CRIMSON, stroke=INK, stroke_w=1.3)
    make_poly_shape(rib_l, "RRLStripe", [(1, 3), (-5, 24)], ids, closed=False, stroke=PAPER_CREAM, stroke_w=1.5)
    reverse_visual_children(rib_l)

    rib_r = ET.SubElement(ctr, "Node", {"x": "6.0", "y": "0.0", "rotation": "0.0", "name": "RosRibR", "id": ids.next()})
    make_poly_shape(rib_r, "RRRRim", [(-3, -2), (14, 34), (6, 28), (-1, 38), (-9, 2)], ids, fill=PAPER_RIM)
    make_poly_shape(rib_r, "RRRFill", [(-2, 0), (11, 31), (5, 25), (-1, 34), (-7, 2)], ids, fill=CRIMSON, stroke=INK, stroke_w=1.3)
    make_poly_shape(rib_r, "RRRStripe", [(-1, 3), (5, 24)], ids, closed=False, stroke=GOLD, stroke_w=1.5)
    reverse_visual_children(rib_r)

    glint_id = _make_glint_star(ctr, "RosetteSealGlint", 0.0, -24.0, 10.5, ids)
    reverse_visual_children(ctr)
    rl_id, rr_id = rib_l.get("id"), rib_r.get("id")

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "72", "loopValue": "loop", "name": "rosette_idle", "id": ids.next()})
    add_double_track(a_idle, rl_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (18, 0.11, "cubic", (0.4, 0, 0.6, 1)), (54, -0.09, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, rr_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (24, -0.11, "cubic", (0.4, 0, 0.6, 1)), (60, 0.09, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, glint_id, 18, [(0, 0.0, "linear", None), (28, 0.85, "linear", None), (48, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "rosette_flutter", "id": ids.next()})
    add_double_track(a_act, rl_id, 15, [(0, 0.0, "cubic", (0.25, 0, 0.45, 1)), (12, 0.28, "cubic", (0.25, 0, 0.45, 1)), (36, -0.24, "cubic", (0.25, 0, 0.45, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, rr_id, 15, [(0, 0.0, "cubic", (0.25, 0, 0.45, 1)), (12, -0.28, "cubic", (0.25, 0, 0.45, 1)), (36, 0.24, "cubic", (0.25, 0, 0.45, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, glint_id, 18, [(0, 0.0, "linear", None), (16, 1.0, "linear", None), (32, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "rosette_rm_static", "id": ids.next()})
    add_double_track(a_rm, rl_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, rr_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, glint_id, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "RosetteRibbonsFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "smug", "victorious", "dancing", "shocked"),
        active_triggers=("shout", "winFlourish", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# Main Entry Point
# ---------------------------------------------------------------------------
def apply_v14_living_wearables(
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
    make_transition,
    make_vm_cond,
    add_double_track,
) -> None:
    cand_vm_id = cand_vm.get("id")
    fvm_id = face_vm.get("id")
    finst_id = face_inst.get("id")
    assert cand_vm_id and fvm_id and finst_id

    cand_face_prop = find_by_name(cand_vm, "ViewModelPropertyViewModel", "face").get("id")
    assert cand_face_prop
    face_bind_path = f"{cand_vm_id}-{cand_face_prop}"

    vm_props = {
        ch.get("name"): ch.get("id")
        for ch in face_vm
        if ch.tag.startswith("ViewModelProperty") and ch.get("name") and ch.get("id")
    }

    # --- A. Build & Mount 11 Tiny Bidirectional Sub-Rigs (0 extra sprites, 0.0000% RM!) ---
    bowler_ab, bowler_sm = _build_bowler_pop_fx(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    cloche_ab, cloche_sm = _build_cloche_fringe_fx(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    fasc_ab, fasc_sm = _build_plume_sway_fx(
        root, "FascinatorPlumeFX", 3760, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track,
        pivot_x=6.0, pivot_y=8.0, tip_scale=0.98, opera_glints=False,
    )
    opera_ab, opera_sm = _build_plume_sway_fx(
        root, "OperaPlumeFX", 4040, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track,
        pivot_x=2.0, pivot_y=-14.0, tip_scale=1.08, opera_glints=True,
    )
    gbow_ab, gbow_sm = _build_giant_bow_fx(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    laurel_ab, laurel_sm = _build_laurel_victory_fx(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    wig_ab, wig_sm = _build_wig_chalk_puff_fx(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    rsh_ab, rsh_sm = _build_shades_glint_fx(
        root, "RoundShadesGlintFX", 5220, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track,
        lenses=[(-36.0, 0.0, 52.0, 52.0), (36.0, 0.0, 52.0, 52.0)],
        spark_pos=(-58.0, -24.0),
    )
    cat_ab, cat_sm = _build_shades_glint_fx(
        root, "CatEyeGlintFX", 5480, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track,
        lenses=[(-38.0, 2.0, 46.0, 32.0), (34.0, 6.0, 46.0, 32.0)],
        spark_pos=(-66.0, -18.0),
    )
    sash_ab, sash_sm = _build_sash_tassel_fx(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    ros_ab, ros_sm = _build_rosette_ribbons_fx(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)

    # Mount each sub-rig cleanly inside its parent wearable node
    bowler_nd = find_by_name(candidate_ab, "Node", "Hat_bowler")
    mount_nested_front(bowler_nd, "BowlerPopFX", bowler_ab, bowler_sm, face_bind_path, ids, x=0.0, y=0.0, w=240.0, h=180.0, scale=1.0)
    bowler_wrap = _wrap_children_pivot(bowler_nd, "V14BowlerWrap", 0.0, 30.0, ids)

    boater_nd = find_by_name(candidate_ab, "Node", "Hat_straw_boater")
    boater_wrap = _wrap_children_pivot(boater_nd, "V14BoaterWrap", 0.0, 22.0, ids)

    cloche_nd = find_by_name(candidate_ab, "Node", "Hat_jazz_cloche")
    mount_nested_front(cloche_nd, "ClocheFringeFX", cloche_ab, cloche_sm, face_bind_path, ids, x=0.0, y=0.0, w=240.0, h=220.0, scale=1.0)

    fasc_nd = find_by_name(candidate_ab, "Node", "Hat_feather_fascinator")
    mount_nested_front(fasc_nd, "FascinatorPlumeFX", fasc_ab, fasc_sm, face_bind_path, ids, x=0.0, y=0.0, w=240.0, h=240.0, scale=1.0)

    opera_nd = find_by_name(candidate_ab, "Node", "Hat_opera_plume")
    mount_nested_front(opera_nd, "OperaPlumeFX", opera_ab, opera_sm, face_bind_path, ids, x=0.0, y=0.0, w=240.0, h=240.0, scale=1.0)

    gbow_nd = find_by_name(candidate_ab, "Node", "Hat_giant_head_bow")
    mount_nested_front(gbow_nd, "GiantBowFX", gbow_ab, gbow_sm, face_bind_path, ids, x=0.0, y=0.0, w=240.0, h=180.0, scale=1.0, behind=True)
    gbow_wrap = _wrap_children_pivot(gbow_nd, "V14GiantBowWrap", 0.0, 12.0, ids)

    laurel_nd = find_by_name(candidate_ab, "Node", "Hat_filibuster_laurel")
    mount_nested_front(laurel_nd, "LaurelVictoryFX", laurel_ab, laurel_sm, face_bind_path, ids, x=0.0, y=0.0, w=260.0, h=180.0, scale=1.0)

    wig_nd = find_by_name(candidate_ab, "Node", "HairFront_powdered_wig")
    mount_nested_front(wig_nd, "WigChalkPuffFX", wig_ab, wig_sm, face_bind_path, ids, x=0.0, y=0.0, w=280.0, h=200.0, scale=1.0)

    rsh_nd = find_by_name(candidate_ab, "Node", "Glasses_round_shades")
    mount_nested_front(rsh_nd, "RoundShadesGlintFX", rsh_ab, rsh_sm, face_bind_path, ids, x=0.0, y=0.0, w=220.0, h=120.0, scale=1.0)
    rsh_wrap = _wrap_children_pivot(rsh_nd, "V14DropPeek_round_shades", 0.0, 0.0, ids)

    cat_nd = find_by_name(candidate_ab, "Node", "Glasses_cat_eye")
    mount_nested_front(cat_nd, "CatEyeGlintFX", cat_ab, cat_sm, face_bind_path, ids, x=0.0, y=0.0, w=220.0, h=120.0, scale=1.0)
    cat_wrap = _wrap_children_pivot(cat_nd, "V14DropPeek_cat_eye", 0.0, 0.0, ids)

    sash_nd = find_by_name(candidate_ab, "Node", "Lapel_presidential_sash")
    mount_nested_front(sash_nd, "SashTasselFX", sash_ab, sash_sm, face_bind_path, ids, x=-24.0, y=56.0, w=160.0, h=180.0, scale=1.0)

    ros_nd = find_by_name(candidate_ab, "Node", "Lapel_campaign_rosette")
    mount_nested_front(ros_nd, "RosetteRibbonsFX", ros_ab, ros_sm, face_bind_path, ids, x=0.0, y=14.0, w=140.0, h=160.0, scale=1.0, behind=True)

    # Crescent moon lapel pendulum swing + celestial star sparkle
    cresc_nd = find_by_name(candidate_ab, "Node", "Lapel_crescent_moon")
    cresc_wrap = _wrap_children_pivot(cresc_nd, "V14CrescentWrap", 0.0, -30.0, ids)
    cresc_ov = ET.Element("Node", {"x": "0.0", "y": "30.0", "name": "V14CrescentOverlay", "id": ids.next()})
    cresc_star_id = _make_glint_star(cresc_ov, "V14CrescStar", 14.0, 0.0, 12.0, ids)
    cresc_wrap.insert(0, cresc_ov)

    # --- B. Disjoint StateMachineLayer `V14LivingWearablesLayer` for sprite-level articulation ---
    bw_id = bowler_wrap.get("id")
    bo_id = boater_wrap.get("id")
    gb_id = gbow_wrap.get("id")
    rs_id = rsh_wrap.get("id")
    ct_id = cat_wrap.get("id")
    cr_id = cresc_wrap.get("id")
    assert bw_id and bo_id and gb_id and rs_id and ct_id and cr_id

    # 1. Idle (72f seamless loop)
    a_idle = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "72", "loopValue": "loop", "name": "v14_wear_idle", "id": ids.next()})
    add_double_track(a_idle, bw_id, 14, [(0, 30.0, "hold", None)], ids)
    add_double_track(a_idle, bw_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (36, -0.025, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, bo_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (18, 0.028, "cubic", (0.4, 0, 0.6, 1)), (54, -0.028, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, gb_id, 14, [(0, 12.0, "cubic", (0.4, 0, 0.6, 1)), (36, 9.0, "cubic", (0.4, 0, 0.6, 1)), (72, 12.0, "linear", None)], ids)
    add_double_track(a_idle, gb_id, 16, [(0, 1.0, "cubic", (0.4, 0, 0.6, 1)), (36, 1.045, "cubic", (0.4, 0, 0.6, 1)), (72, 1.0, "linear", None)], ids)
    add_double_track(a_idle, gb_id, 17, [(0, 1.0, "cubic", (0.4, 0, 0.6, 1)), (36, 0.96, "cubic", (0.4, 0, 0.6, 1)), (72, 1.0, "linear", None)], ids)
    add_double_track(a_idle, rs_id, 14, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_idle, rs_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_idle, ct_id, 14, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_idle, ct_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_idle, cr_id, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (18, 0.085, "cubic", (0.4, 0, 0.6, 1)), (54, -0.085, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "linear", None)], ids)
    add_double_track(a_idle, cresc_star_id, 18, [(0, 0.0, "linear", None), (28, 0.85, "linear", None), (48, 0.0, "linear", None), (72, 0.0, "linear", None)], ids)

    # 2. Smug (48f loop — Bowler smug brim pop + perky bow bounce + crescent glint!)
    a_smug = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "v14_wear_smug", "id": ids.next()})
    add_double_track(a_smug, bw_id, 14, [(0, 30.0, "cubic", (0.15, 0, 0.3, 1)), (12, 8.0, "cubic", (0.2, 0, 0.4, 1)), (24, 24.0, "cubic", (0.15, 0, 0.3, 1)), (34, 14.0, "cubic", (0.25, 0, 0.5, 1)), (48, 30.0, "linear", None)], ids)
    add_double_track(a_smug, bw_id, 15, [(0, 0.0, "cubic", (0.15, 0, 0.3, 1)), (12, -0.18, "cubic", (0.2, 0, 0.4, 1)), (24, -0.04, "cubic", (0.15, 0, 0.3, 1)), (34, -0.14, "cubic", (0.25, 0, 0.5, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_smug, bo_id, 15, [(0, 0.0, "cubic", (0.25, 0, 0.45, 1)), (16, -0.08, "cubic", (0.25, 0, 0.45, 1)), (36, 0.05, "cubic", (0.25, 0, 0.45, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_smug, gb_id, 14, [(0, 12.0, "cubic", (0.2, 0, 0.4, 1)), (12, 2.0, "cubic", (0.2, 0, 0.4, 1)), (24, 13.0, "cubic", (0.2, 0, 0.4, 1)), (36, 4.0, "cubic", (0.2, 0, 0.4, 1)), (48, 12.0, "linear", None)], ids)
    add_double_track(a_smug, gb_id, 16, [(0, 1.0, "cubic", (0.2, 0, 0.4, 1)), (12, 0.92, "cubic", (0.2, 0, 0.4, 1)), (24, 1.10, "cubic", (0.2, 0, 0.4, 1)), (36, 0.94, "cubic", (0.2, 0, 0.4, 1)), (48, 1.0, "linear", None)], ids)
    add_double_track(a_smug, gb_id, 17, [(0, 1.0, "cubic", (0.2, 0, 0.4, 1)), (12, 1.10, "cubic", (0.2, 0, 0.4, 1)), (24, 0.91, "cubic", (0.2, 0, 0.4, 1)), (36, 1.08, "cubic", (0.2, 0, 0.4, 1)), (48, 1.0, "linear", None)], ids)
    add_double_track(a_smug, rs_id, 14, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_smug, rs_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_smug, ct_id, 14, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_smug, ct_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_smug, cr_id, 15, [(0, 0.0, "cubic", (0.25, 0, 0.45, 1)), (12, 0.22, "cubic", (0.25, 0, 0.45, 1)), (36, -0.22, "cubic", (0.25, 0, 0.45, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_smug, cresc_star_id, 18, [(0, 0.0, "linear", None), (16, 1.0, "linear", None), (34, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)

    # 3. Shocked (48f loop — round_shades & cat_eye DROP-DOWN NOSE-BRIDGE PEEK over the rims!)
    # GlassesPopOffset lifts -64px in looney_acc_shocked; local scale on Glasses_round_shades is 0.84,
    # so +96px local = +80.6px parent -> net +16.6px BELOW eyes (cheeky low nose-bridge drop peek!).
    a_shk = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "v14_wear_shocked", "id": ids.next()})
    add_double_track(a_shk, bw_id, 14, [(0, 22.0, "cubic", (0.2, 0, 0.4, 1)), (24, 14.0, "cubic", (0.2, 0, 0.4, 1)), (48, 22.0, "linear", None)], ids)
    add_double_track(a_shk, bw_id, 15, [(0, 0.08, "cubic", (0.2, 0, 0.4, 1)), (24, -0.06, "cubic", (0.2, 0, 0.4, 1)), (48, 0.08, "linear", None)], ids)
    add_double_track(a_shk, bo_id, 15, [(0, 0.06, "cubic", (0.2, 0, 0.4, 1)), (24, -0.08, "cubic", (0.2, 0, 0.4, 1)), (48, 0.06, "linear", None)], ids)
    add_double_track(a_shk, gb_id, 14, [(0, 8.0, "cubic", (0.2, 0, 0.4, 1)), (12, 0.0, "cubic", (0.2, 0, 0.4, 1)), (24, 10.0, "cubic", (0.2, 0, 0.4, 1)), (36, 2.0, "cubic", (0.2, 0, 0.4, 1)), (48, 8.0, "linear", None)], ids)
    add_double_track(a_shk, gb_id, 16, [(0, 0.94, "cubic", (0.2, 0, 0.4, 1)), (24, 1.09, "cubic", (0.2, 0, 0.4, 1)), (48, 0.94, "linear", None)], ids)
    add_double_track(a_shk, gb_id, 17, [(0, 1.08, "cubic", (0.2, 0, 0.4, 1)), (24, 0.92, "cubic", (0.2, 0, 0.4, 1)), (48, 1.08, "linear", None)], ids)
    add_double_track(a_shk, rs_id, 14, [(0, 96.0, "cubic", (0.2, 0, 0.4, 1)), (24, 102.0, "cubic", (0.2, 0, 0.4, 1)), (48, 96.0, "linear", None)], ids)
    add_double_track(a_shk, rs_id, 15, [(0, 0.07, "cubic", (0.2, 0, 0.4, 1)), (24, 0.11, "cubic", (0.2, 0, 0.4, 1)), (48, 0.07, "linear", None)], ids)
    add_double_track(a_shk, ct_id, 14, [(0, 94.0, "cubic", (0.2, 0, 0.4, 1)), (24, 100.0, "cubic", (0.2, 0, 0.4, 1)), (48, 94.0, "linear", None)], ids)
    add_double_track(a_shk, ct_id, 15, [(0, 0.06, "cubic", (0.2, 0, 0.4, 1)), (24, 0.10, "cubic", (0.2, 0, 0.4, 1)), (48, 0.06, "linear", None)], ids)
    add_double_track(a_shk, cr_id, 15, [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (12, 0.28, "cubic", (0.2, 0, 0.4, 1)), (36, -0.28, "cubic", (0.2, 0, 0.4, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_shk, cresc_star_id, 18, [(0, 0.0, "linear", None), (16, 0.95, "linear", None), (34, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)

    # 4. Active (48f loop — speaking, victorious, deadlock, dancing)
    a_act = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "v14_wear_active", "id": ids.next()})
    add_double_track(a_act, bw_id, 14, [(0, 30.0, "cubic", (0.2, 0, 0.4, 1)), (16, 20.0, "cubic", (0.2, 0, 0.4, 1)), (48, 30.0, "linear", None)], ids)
    add_double_track(a_act, bw_id, 15, [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (16, -0.10, "cubic", (0.2, 0, 0.4, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, bo_id, 15, [(0, 0.0, "cubic", (0.25, 0, 0.45, 1)), (12, 0.07, "cubic", (0.25, 0, 0.45, 1)), (36, -0.07, "cubic", (0.25, 0, 0.45, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, gb_id, 14, [(0, 12.0, "cubic", (0.2, 0, 0.4, 1)), (12, 3.0, "cubic", (0.2, 0, 0.4, 1)), (24, 13.0, "cubic", (0.2, 0, 0.4, 1)), (36, 3.0, "cubic", (0.2, 0, 0.4, 1)), (48, 12.0, "linear", None)], ids)
    add_double_track(a_act, gb_id, 16, [(0, 1.0, "cubic", (0.2, 0, 0.4, 1)), (12, 0.93, "cubic", (0.2, 0, 0.4, 1)), (24, 1.08, "cubic", (0.2, 0, 0.4, 1)), (36, 0.93, "cubic", (0.2, 0, 0.4, 1)), (48, 1.0, "linear", None)], ids)
    add_double_track(a_act, gb_id, 17, [(0, 1.0, "cubic", (0.2, 0, 0.4, 1)), (12, 1.08, "cubic", (0.2, 0, 0.4, 1)), (24, 0.93, "cubic", (0.2, 0, 0.4, 1)), (36, 1.08, "cubic", (0.2, 0, 0.4, 1)), (48, 1.0, "linear", None)], ids)
    add_double_track(a_act, rs_id, 14, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_act, rs_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_act, ct_id, 14, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_act, ct_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_act, cr_id, 15, [(0, 0.0, "cubic", (0.25, 0, 0.45, 1)), (12, 0.24, "cubic", (0.25, 0, 0.45, 1)), (36, -0.24, "cubic", (0.25, 0, 0.45, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, cresc_star_id, 18, [(0, 0.0, "linear", None), (16, 1.0, "linear", None), (34, 0.0, "linear", None), (48, 0.0, "linear", None)], ids)

    # 5. Reduce Motion Static (6f oneShot, 0.0000% drift!)
    a_rm = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "v14_wear_rm", "id": ids.next()})
    add_double_track(a_rm, bw_id, 14, [(0, 30.0, "hold", None)], ids)
    add_double_track(a_rm, bw_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, bo_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, gb_id, 14, [(0, 12.0, "hold", None)], ids)
    add_double_track(a_rm, gb_id, 16, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_rm, gb_id, 17, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_rm, rs_id, 14, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, rs_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, ct_id, 14, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, ct_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, cr_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, cresc_star_id, 18, [(0, 0.0, "hold", None)], ids)

    sm = candidate_ab.find("StateMachine")
    assert sm is not None
    layer = ET.SubElement(sm, "StateMachineLayer", {"name": V14_WEARABLE_LAYER_NAME, "id": ids.next()})
    st_en = ET.SubElement(layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    st_any = ET.SubElement(layer, "AnyState", {"x": "0", "y": "-160", "id": ids.next()})
    ET.SubElement(layer, "ExitState", {"x": "900", "y": "-160", "id": ids.next()})

    s_idle = ET.SubElement(layer, "AnimationState", {"x": "160", "y": "0", "animationId": a_idle.get("id"), "id": ids.next()})
    s_smug = ET.SubElement(layer, "AnimationState", {"x": "340", "y": "0", "animationId": a_smug.get("id"), "id": ids.next()})
    s_shk = ET.SubElement(layer, "AnimationState", {"x": "520", "y": "0", "animationId": a_shk.get("id"), "id": ids.next()})
    s_act = ET.SubElement(layer, "AnimationState", {"x": "700", "y": "0", "animationId": a_act.get("id"), "id": ids.next()})
    s_rm = ET.SubElement(layer, "AnimationState", {"x": "440", "y": "160", "animationId": a_rm.get("id"), "id": ids.next()})
    make_transition(st_en, s_idle.get("id"), ids, duration=0)

    pose_path = f"{cand_vm_id}-{cand_pose_prop}"
    rm_path = f"{cand_vm_id}-{cand_rm_prop}"
    tr_rm = make_transition(st_any, s_rm.get("id"), ids, duration=0)
    make_vm_cond(tr_rm, rm_path, ids, bool_val=True)

    for pkey, pvid in pose_value_ids.items():
        if pkey == "smug":
            dst = s_smug
        elif pkey == "shocked":
            dst = s_shk
        elif pkey in ("speaking", "victorious", "deadlock", "dancing"):
            dst = s_act
        else:
            dst = s_idle
        tr = make_transition(st_any, dst.get("id"), ids, duration=95)
        make_vm_cond(tr, pose_path, ids, enum_val_id=pvid)
        make_vm_cond(tr, rm_path, ids, bool_val=False)

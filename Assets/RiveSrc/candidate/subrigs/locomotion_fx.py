#!/usr/bin/env python3
"""Locomotion Sub-Rigs (`LocomotionRig` slot family — Wave 2C Preview-Gated Prototypes).

100% hybrid 1920s hand-inked gouache cutouts (`assets/wave2b/w2c_*.webp`) paired with
native Rive vector bidirectional (`pingPong` + `speed="-1"`) animation overlays:
  1. `PennyFarthingProto` — Penny-Farthing Unicycle Legs (brass spokes roll forward & reverse on pingPong!)
  2. `PogoSpringProto`    — Vaudeville Coiled Pogo-Spring Legs (telescoping helical coil compresses & launches!)
  3. `CircusStiltsProto`  — Striped Circus Stilts (alternating high-step tilt & jaunty balance wobble!)
"""

from __future__ import annotations

import math
import xml.etree.ElementTree as ET

from .contract import (
    BRASS,
    BRASS_DK,
    BRASS_LT,
    CRIMSON,
    INK,
    PAPER_CREAM,
    PAPER_RIM,
    make_component_artboard,
    make_ellipse_shape,
    make_poly_shape,
    register_image_asset,
    reverse_visual_children,
    wire_bidirectional_fx_sm,
)


def _add_gouache_image(parent: ET.Element, name: str, asset_id: str, w: float, h: float, ids, *, x: float = 0.0, y: float = 0.0, sx: float = 1.0, sy: float = 1.0) -> ET.Element:
    nd = ET.SubElement(parent, "Node", {"x": f"{x:.1f}", "y": f"{y:.1f}", "scaleX": f"{sx:.3f}", "scaleY": f"{sy:.3f}", "name": f"{name}Node", "id": ids.next()})
    ET.SubElement(nd, "Image", {"assetId": asset_id, "originX": "0.5", "originY": "0.5", "name": name, "id": ids.next()})
    return nd


def _build_penny_farthing_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    """1. Penny-Farthing Unicycle Legs: gouache unicycle frame + bidirectional rolling brass spokes & pedals!"""
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "PennyFarthingProto", 280, 360, 2900, 680, fvm_id, finst_id, ids)
    asset_id = register_image_asset(root, "w2c_penny_farthing", "wave2b/w2c_penny_farthing.webp", ids)

    # Frame carrier (gentle balance sway forward/back)
    frame_nd = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "8.0", "rotation": "0.0", "name": "PennyFrame", "id": ids.next()})
    _add_gouache_image(frame_nd, "PennySprite", asset_id, 158, 264, ids, x=0.0, y=0.0, sx=1.18, sy=1.18)

    # Live spinning brass hub + radial spokes + twin pedal cranks centered cleanly on wheel hub (y=+30)
    wheel_nd = ET.SubElement(frame_nd, "Node", {"x": "-2.0", "y": "30.0", "rotation": "0.0", "scaleX": "0.66", "scaleY": "0.86", "name": "PennyWheelSpin", "id": ids.next()})
    # Crisp gleaming brass motion-spoke overlay (8 spokes spinning forward AND reverse on pingPong!)
    for idx in range(8):
        ang = idx * (math.pi / 4.0)
        ex, ey = math.cos(ang) * 92.0, math.sin(ang) * 92.0
        make_poly_shape(wheel_nd, f"Spoke_{idx}", [(0.0, 0.0), (ex, ey)], ids, closed=False, stroke=BRASS_LT, stroke_w=1.8, opacity=0.72)
    # Revolving crank arm + brass pedal pads
    make_poly_shape(wheel_nd, "CrankBar", [(-36.0, 14.0), (36.0, -14.0)], ids, closed=False, stroke=BRASS, stroke_w=4.4)
    make_poly_shape(wheel_nd, "CrankInk", [(-36.0, 14.0), (36.0, -14.0)], ids, closed=False, stroke=INK, stroke_w=1.6)
    make_ellipse_shape(wheel_nd, "HubBrass", 22, 22, ids, fill=BRASS_LT, stroke=INK, stroke_w=1.8)
    make_ellipse_shape(wheel_nd, "HubPin", 8, 8, ids, fill=INK)
    # Comic motion dust puff behind rear rim on active roll
    puff = ET.SubElement(frame_nd, "Node", {"x": "-74.0", "y": "126.0", "scaleX": "0.5", "scaleY": "0.5", "opacity": "0.0", "name": "PennyDust", "id": ids.next()})
    make_ellipse_shape(puff, "DustRim", 34, 22, ids, fill=PAPER_RIM)
    make_ellipse_shape(puff, "DustFill", 28, 16, ids, fill=PAPER_CREAM, stroke=INK, stroke_w=1.5)

    reverse_visual_children(frame_nd)
    reverse_visual_children(wheel_nd)

    frame_id = frame_nd.get("id")
    wheel_id = wheel_nd.get("id")
    puff_id = puff.get("id")

    # Idle: poised circus balance rocking slightly back & forth (native pingPong — zero seam!)
    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "pingPong", "name": "penny_idle", "id": ids.next()})
    add_double_track(a_idle, frame_id, 15, [(0, -0.05, "cubic", (0.35, 0, 0.55, 1)), (48, 0.05, "linear", None)], ids)
    add_double_track(a_idle, wheel_id, 15, [(0, -0.22, "cubic", (0.35, 0, 0.55, 1)), (48, 0.22, "linear", None)], ids)
    add_double_track(a_idle, puff_id, 18, [(0, 0.0, "hold", None)], ids)

    # Active (dancing / victorious / speaking): FULL bidirectional pingPong roll forward & reverse!
    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "44", "loopValue": "pingPong", "name": "penny_roll_pingpong", "id": ids.next()})
    add_double_track(a_act, frame_id, 13, [(0, -18.0, "cubic", (0.25, 0, 0.45, 1)), (44, 20.0, "linear", None)], ids)
    add_double_track(a_act, frame_id, 15, [(0, -0.10, "cubic", (0.25, 0, 0.45, 1)), (22, 0.04, "cubic", (0.25, 0, 0.45, 1)), (44, 0.12, "linear", None)], ids)
    add_double_track(a_act, wheel_id, 15, [(0, -2.40, "cubic", (0.28, 0, 0.46, 1)), (44, 2.40, "linear", None)], ids)
    add_double_track(a_act, puff_id, 18, [(0, 0.0, "linear", None), (10, 0.90, "linear", None), (34, 0.85, "linear", None), (44, 0.0, "linear", None)], ids)
    add_double_track(a_act, puff_id, 16, [(0, 0.55, "cubic", (0.2, 0, 0.4, 1)), (22, 1.15, "cubic", (0.2, 0, 0.4, 1)), (44, 0.60, "linear", None)], ids)
    add_double_track(a_act, puff_id, 17, [(0, 0.55, "cubic", (0.2, 0, 0.4, 1)), (22, 1.15, "cubic", (0.2, 0, 0.4, 1)), (44, 0.60, "linear", None)], ids)

    # Reduce Motion: crisp static 1-frame poised unicycle (0.0000% drift)
    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "penny_rm_static", "id": ids.next()})
    add_double_track(a_rm, frame_id, 13, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, frame_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, wheel_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, puff_id, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "PennyFarthingSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),
        active_poses=("dancing", "victorious", "speaking"),
        active_triggers=("winFlourish", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


def _build_pogo_spring_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    """2. Vaudeville Coiled Pogo-Spring Legs: gouache pogo staff + compressing/launching brass helical coil!"""
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "PogoSpringProto", 220, 360, 3220, 680, fvm_id, finst_id, ids)
    asset_id = register_image_asset(root, "w2c_pogo_spring", "wave2b/w2c_pogo_spring.webp", ids)

    pogo_nd = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "6.0", "scaleX": "1.0", "scaleY": "1.0", "name": "PogoBody", "id": ids.next()})
    _add_gouache_image(pogo_nd, "PogoSprite", asset_id, 123, 332, ids, x=0.0, y=0.0, sx=0.98, sy=0.98)

    # Extra-springy animated brass helical coil + impact boing rings at foot shoe
    coil_nd = ET.SubElement(pogo_nd, "Node", {"x": "0.0", "y": "32.0", "scaleX": "1.0", "scaleY": "1.0", "name": "PogoCoilOverlay", "id": ids.next()})
    coil_pts = []
    for k in range(11):
        cy = -36.0 + k * 7.2
        cx = -16.0 if k % 2 == 0 else 16.0
        coil_pts.append((cx, cy))
    make_poly_shape(coil_nd, "CoilShadow", coil_pts, ids, x=2.0, y=2.0, closed=False, stroke=INK, stroke_w=5.2)
    make_poly_shape(coil_nd, "CoilBrass", coil_pts, ids, closed=False, stroke=BRASS_LT, stroke_w=3.2)

    boing_nd = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "148.0", "scaleX": "0.5", "scaleY": "0.5", "opacity": "0.0", "name": "PogoBoingRing", "id": ids.next()})
    make_ellipse_shape(boing_nd, "BoingRim", 110, 26, ids, fill=None, stroke=PAPER_RIM, stroke_w=4.4)
    make_ellipse_shape(boing_nd, "BoingGold", 104, 22, ids, fill=None, stroke=BRASS_LT, stroke_w=2.4)

    reverse_visual_children(pogo_nd)
    reverse_visual_children(ctr)

    pogo_id = pogo_nd.get("id")
    coil_id = coil_nd.get("id")
    boing_id = boing_nd.get("id")

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "42", "loopValue": "pingPong", "name": "pogo_idle", "id": ids.next()})
    add_double_track(a_idle, pogo_id, 14, [(0, 4.0, "cubic", (0.35, 0, 0.55, 1)), (42, 12.0, "linear", None)], ids)
    add_double_track(a_idle, coil_id, 17, [(0, 1.04, "cubic", (0.35, 0, 0.55, 1)), (42, 0.88, "linear", None)], ids)
    add_double_track(a_idle, boing_id, 18, [(0, 0.0, "hold", None)], ids)

    # Active: big squash-compress -> skyward spring launch (`pingPong` seamless!)
    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "24", "loopValue": "pingPong", "name": "pogo_boing_pingpong", "id": ids.next()})
    add_double_track(a_act, pogo_id, 14, [(0, 24.0, "cubic", (0.16, 0, 0.30, 1)), (24, -34.0, "linear", None)], ids)
    add_double_track(a_act, pogo_id, 16, [(0, 1.12, "cubic", (0.16, 0, 0.30, 1)), (24, 0.90, "linear", None)], ids)
    add_double_track(a_act, pogo_id, 17, [(0, 0.84, "cubic", (0.16, 0, 0.30, 1)), (24, 1.16, "linear", None)], ids)
    add_double_track(a_act, coil_id, 17, [(0, 0.54, "cubic", (0.16, 0, 0.30, 1)), (24, 1.38, "linear", None)], ids)
    add_double_track(a_act, boing_id, 18, [(0, 0.95, "cubic", (0.2, 0, 0.4, 1)), (14, 0.35, "linear", None), (24, 0.0, "linear", None)], ids)
    add_double_track(a_act, boing_id, 16, [(0, 0.60, "cubic", (0.2, 0, 0.4, 1)), (24, 1.35, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "pogo_rm_static", "id": ids.next()})
    add_double_track(a_rm, pogo_id, 14, [(0, 6.0, "hold", None)], ids)
    add_double_track(a_rm, pogo_id, 16, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_rm, pogo_id, 17, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_rm, coil_id, 17, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_rm, boing_id, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "PogoSpringSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),
        active_poses=("dancing", "victorious", "shocked"),
        active_triggers=("winFlourish", "pollSweepWin", "convictionClash"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


def _build_circus_stilts_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    """3. Striped Circus Stilts: gouache crimson-and-cream stilts + alternating vaudeville balance stride!"""
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "CircusStiltsProto", 240, 360, 3480, 680, fvm_id, finst_id, ids)
    asset_id = register_image_asset(root, "w2c_circus_stilts", "wave2b/w2c_circus_stilts.webp", ids)

    stilts_nd = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "8.0", "rotation": "0.0", "name": "StiltsCarrier", "id": ids.next()})
    _add_gouache_image(stilts_nd, "StiltsSprite", asset_id, 128, 332, ids, x=0.0, y=0.0, sx=1.06, sy=1.06)

    # Jaunty 1920s pennant ribbons tied at the brass ankle stirrups fluttering with each high step!
    rib_l = ET.SubElement(stilts_nd, "Node", {"x": "-36.0", "y": "24.0", "rotation": "0.15", "name": "StiltRibbonL", "id": ids.next()})
    make_poly_shape(rib_l, "RibLRim", [(0, -4), (-34, -10), (-26, 2), (-36, 12), (0, 6)], ids, fill=PAPER_RIM)
    make_poly_shape(rib_l, "RibLFill", [(0, -2), (-30, -7), (-23, 2), (-31, 9), (0, 4)], ids, fill=CRIMSON, stroke=INK, stroke_w=1.4)

    rib_r = ET.SubElement(stilts_nd, "Node", {"x": "34.0", "y": "18.0", "rotation": "-0.15", "name": "StiltRibbonR", "id": ids.next()})
    make_poly_shape(rib_r, "RibRRim", [(0, -4), (34, -10), (26, 2), (36, 12), (0, 6)], ids, fill=PAPER_RIM)
    make_poly_shape(rib_r, "RibRFill", [(0, -2), (30, -7), (23, 2), (31, 9), (0, 4)], ids, fill=BRASS_LT, stroke=INK, stroke_w=1.4)

    reverse_visual_children(stilts_nd)
    st_id = stilts_nd.get("id")
    rl_id = rib_l.get("id")
    rr_id = rib_r.get("id")

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "pingPong", "name": "stilts_idle", "id": ids.next()})
    add_double_track(a_idle, st_id, 15, [(0, -0.05, "cubic", (0.35, 0, 0.55, 1)), (48, 0.05, "linear", None)], ids)
    add_double_track(a_idle, rl_id, 15, [(0, 0.06, "cubic", (0.35, 0, 0.55, 1)), (48, 0.24, "linear", None)], ids)
    add_double_track(a_idle, rr_id, 15, [(0, -0.24, "cubic", (0.35, 0, 0.55, 1)), (48, -0.06, "linear", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "32", "loopValue": "pingPong", "name": "stilts_teeter_pingpong", "id": ids.next()})
    add_double_track(a_act, st_id, 13, [(0, -14.0, "cubic", (0.24, 0, 0.44, 1)), (32, 14.0, "linear", None)], ids)
    add_double_track(a_act, st_id, 14, [(0, 12.0, "cubic", (0.24, 0, 0.44, 1)), (16, -6.0, "cubic", (0.24, 0, 0.44, 1)), (32, 12.0, "linear", None)], ids)
    add_double_track(a_act, st_id, 15, [(0, -0.18, "cubic", (0.24, 0, 0.44, 1)), (32, 0.18, "linear", None)], ids)
    add_double_track(a_act, rl_id, 15, [(0, -0.25, "cubic", (0.24, 0, 0.44, 1)), (32, 0.55, "linear", None)], ids)
    add_double_track(a_act, rr_id, 15, [(0, -0.55, "cubic", (0.24, 0, 0.44, 1)), (32, 0.25, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "stilts_rm_static", "id": ids.next()})
    add_double_track(a_rm, st_id, 13, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, st_id, 14, [(0, 8.0, "hold", None)], ids)
    add_double_track(a_rm, st_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, rl_id, 15, [(0, 0.14, "hold", None)], ids)
    add_double_track(a_rm, rr_id, 15, [(0, -0.14, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "CircusStiltsSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),
        active_poses=("dancing", "victorious", "shocked"),
        active_triggers=("winFlourish", "flipFlopWince"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


def build_wave2c_locomotion_protos(
    root: ET.Element,
    fvm_id: str,
    finst_id: str,
    vm_props: dict[str, str],
    pose_vals: dict[str, str],
    ids,
    make_transition,
    make_vm_cond,
    add_double_track,
) -> dict[str, tuple[str, str]]:
    """Builds all 3 Wave 2C Locomotion silhouette-breaking prototypes (preview-gated)."""
    return {
        "PennyFarthingProto": _build_penny_farthing_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track),
        "PogoSpringProto": _build_pogo_spring_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track),
        "CircusStiltsProto": _build_circus_stilts_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track),
    }

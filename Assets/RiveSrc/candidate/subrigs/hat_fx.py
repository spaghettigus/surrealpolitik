#!/usr/bin/env python3
"""Hat & Overhead Sub-Rigs (`hat_fx` slot family).

Houses both:
  - Shipping Wave 1 sub-rigs (delegated cleanly via `compile_v10_living_marionette`):
    `BirdcageFX`, `TopHatSteamFX`, `PressCardFX`
  - Preview-gated Wave 2C silhouette-breakers (`--include-wave2-protos`):
    1. `CuckooStovepipeProto`    — Clockwork Cuckoo Stovepipe (hinged door pops, cuckoo lunges & retracts on pingPong!)
    2. `MarionetteCrossbarProto` — Puppet-String Marionette Crossbar (overhead mahogany crossbar + 4 bobbing gold strings!)
"""

from __future__ import annotations

import xml.etree.ElementTree as ET

from .contract import (
    BRASS,
    BRASS_DK,
    BRASS_LT,
    CRIMSON,
    GOLD,
    INK,
    PAPER_CREAM,
    PAPER_RIM,
    WOOD_DK,
    WOOD_LT,
    make_component_artboard,
    make_ellipse_shape,
    make_poly_shape,
    make_rect_shape,
    register_image_asset,
    reverse_visual_children,
    wire_bidirectional_fx_sm,
)


def build_hat_subrigs() -> tuple[str, ...]:
    """Registry of active shipping Hat sub-rig artboards."""
    return ("BirdcageFX", "TopHatSteamFX", "PressCardFX")


def _build_cuckoo_stovepipe_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    """1. Clockwork Cuckoo Stovepipe: gouache stovepipe + hinged gable door + lunging brass-and-crimson cuckoo!"""
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "CuckooStovepipeProto", 260, 260, 4480, 680, fvm_id, finst_id, ids)
    asset_id = register_image_asset(root, "w2c_cuckoo_stovepipe", "wave2b/w2c_cuckoo_stovepipe.webp", ids)

    hat_nd = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "8.0", "name": "CuckooHatBase", "id": ids.next()})
    sp = ET.SubElement(hat_nd, "Node", {"x": "0.0", "y": "0.0", "scaleX": "1.103", "scaleY": "1.103", "name": "CuckooSpriteNode", "id": ids.next()})
    ET.SubElement(sp, "Image", {"assetId": asset_id, "originX": "0.5", "originY": "0.5", "name": "CuckooSprite", "id": ids.next()})

    # Hinged miniature Bavarian wooden door sitting over the crown arch (+30, -18)
    door_nd = ET.SubElement(hat_nd, "Node", {"x": "18.0", "y": "-18.0", "scaleX": "1.0", "name": "CuckooDoorHinge", "id": ids.next()})
    make_rect_shape(door_nd, "DoorPlank", 24, 34, ids, x=12.0, y=0.0, radius=3.0, fill=WOOD_LT, stroke=INK, stroke_w=1.8)
    make_ellipse_shape(door_nd, "DoorKnob", 5.5, 5.5, ids, x=19.0, y=2.0, fill=BRASS_LT, stroke=INK, stroke_w=1.1)

    # Spring-mounted clockwork brass-and-crimson cuckoo bird lunging forward out of the doorway & retracting!
    bird_nd = ET.SubElement(hat_nd, "Node", {"x": "30.0", "y": "-16.0", "scaleX": "0.25", "scaleY": "0.25", "opacity": "0.0", "name": "CuckooBirdLunge", "id": ids.next()})
    # Accordion brass wire spring behind cuckoo
    make_poly_shape(bird_nd, "BirdSpring", [(-28, 4), (-20, -4), (-14, 6), (-8, -4), (-2, 4)], ids, closed=False, stroke=BRASS_LT, stroke_w=2.4)
    # Paper rim + crimson/brass cuckoo body + fluttering wing + wide shouting beak!
    make_ellipse_shape(bird_nd, "BirdRim", 36, 28, ids, x=10.0, y=0.0, fill=PAPER_RIM)
    make_ellipse_shape(bird_nd, "BirdBody", 28, 20, ids, x=10.0, y=0.0, fill=CRIMSON, stroke=INK, stroke_w=1.6)
    make_poly_shape(bird_nd, "BirdWing", [(2, -4), (14, -18), (20, -2)], ids, fill=BRASS_LT, stroke=INK, stroke_w=1.5)
    make_poly_shape(bird_nd, "BirdBeakTop", [(22, -4), (36, -10), (24, 1)], ids, fill=GOLD, stroke=INK, stroke_w=1.4)
    make_poly_shape(bird_nd, "BirdBeakBot", [(22, 1), (34, 8), (22, 5)], ids, fill=BRASS, stroke=INK, stroke_w=1.4)
    make_ellipse_shape(bird_nd, "BirdEye", 6.0, 6.0, ids, x=18.0, y=-4.0, fill=PAPER_CREAM, stroke=INK, stroke_w=1.1)
    make_ellipse_shape(bird_nd, "BirdPupil", 2.6, 2.6, ids, x=19.0, y=-4.0, fill=INK)

    # Tiny brass music chime puffs beside cuckoo beak!
    chime = ET.SubElement(hat_nd, "Node", {"x": "94.0", "y": "-44.0", "scaleX": "0.5", "scaleY": "0.5", "opacity": "0.0", "name": "CuckooChime", "id": ids.next()})
    make_poly_shape(chime, "ChimeBurst", [(-10, 0), (10, -8), (4, 2), (12, 10), (-8, 6)], ids, fill=GOLD, stroke=INK, stroke_w=1.5)

    reverse_visual_children(hat_nd)
    reverse_visual_children(bird_nd)

    door_id = door_nd.get("id")
    bird_id = bird_nd.get("id")
    chime_id = chime.get("id")

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "60", "loopValue": "pingPong", "name": "cuckoo_idle", "id": ids.next()})
    add_double_track(a_idle, door_id, 16, [(0, 1.0, "cubic", (0.35, 0, 0.55, 1)), (48, 1.0, "cubic", (0.2, 0, 0.4, 1)), (60, 0.72, "linear", None)], ids)
    add_double_track(a_idle, bird_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_idle, chime_id, 18, [(0, 0.0, "hold", None)], ids)

    # Active: door swings wide open (-0.85 scaleX) -> cuckoo lunges forward & retracts smoothly (`pingPong`)!
    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "26", "loopValue": "pingPong", "name": "cuckoo_lunge_pingpong", "id": ids.next()})
    add_double_track(a_act, door_id, 16, [(0, 1.0, "cubic", (0.14, 0, 0.28, 1)), (10, -0.82, "hold", None), (26, -0.82, "linear", None)], ids)
    add_double_track(a_act, bird_id, 18, [(0, 0.0, "hold", None), (5, 1.0, "hold", None), (26, 1.0, "linear", None)], ids)
    add_double_track(a_act, bird_id, 13, [(0, 26.0, "cubic", (0.12, 0, 0.26, 1)), (26, 86.0, "linear", None)], ids)
    add_double_track(a_act, bird_id, 14, [(0, -16.0, "cubic", (0.14, 0, 0.28, 1)), (26, -26.0, "linear", None)], ids)
    add_double_track(a_act, bird_id, 16, [(0, 0.36, "cubic", (0.12, 0, 0.26, 1)), (26, 1.48, "linear", None)], ids)
    add_double_track(a_act, bird_id, 17, [(0, 0.36, "cubic", (0.12, 0, 0.26, 1)), (26, 1.48, "linear", None)], ids)
    add_double_track(a_act, chime_id, 18, [(0, 0.0, "hold", None), (16, 0.0, "linear", None), (24, 1.0, "linear", None), (26, 1.0, "linear", None)], ids)
    add_double_track(a_act, chime_id, 16, [(0, 0.45, "hold", None), (16, 0.55, "cubic", (0.2, 0, 0.4, 1)), (26, 1.10, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "cuckoo_rm_static", "id": ids.next()})
    add_double_track(a_rm, door_id, 16, [(0, -0.75, "hold", None)], ids)
    add_double_track(a_rm, bird_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_rm, bird_id, 13, [(0, 56.0, "hold", None)], ids)
    add_double_track(a_rm, bird_id, 14, [(0, -20.0, "hold", None)], ids)
    add_double_track(a_rm, bird_id, 16, [(0, 0.96, "hold", None)], ids)
    add_double_track(a_rm, bird_id, 17, [(0, 0.96, "hold", None)], ids)
    add_double_track(a_rm, chime_id, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "CuckooStovepipeSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),
        active_poses=("speaking", "shocked", "deadlock", "victorious"),
        active_triggers=("shout", "flipFlopWince", "convictionClash"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


def _build_marionette_crossbar_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    """2. Puppet-String Marionette Crossbar: overhead painted wooden X-bar + 4 bobbing golden strings!"""
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "MarionetteCrossbarProto", 340, 420, 4780, 680, fvm_id, finst_id, ids)
    asset_id = register_image_asset(root, "w2c_marionette_crossbar", "wave2b/w2c_marionette_crossbar.webp", ids)

    # 4 taut golden marionette strings descending from the 4 brass screw-eyes toward head & wrists!
    strings_nd = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "-110.0", "name": "PuppetStrings", "id": ids.next()})
    string_coords = [
        ("StrArmL", (-112.0, 8.0), (-118.0, 265.0)),
        ("StrHead", (-22.0, -20.0), (-6.0, 128.0)),
        ("StrTorso", (28.0, 32.0), (14.0, 196.0)),
        ("StrArmR", (114.0, -6.0), (118.0, 265.0)),
    ]
    for sname, p0, p1 in string_coords:
        make_poly_shape(strings_nd, f"{sname}Ink", [p0, p1], ids, closed=False, stroke=INK, stroke_w=3.2, opacity=0.45)
        make_poly_shape(strings_nd, f"{sname}Gold", [p0, p1], ids, closed=False, stroke=BRASS_LT, stroke_w=1.6, opacity=0.92)

    bar_nd = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "-112.0", "rotation": "0.0", "name": "CrossbarPaddle", "id": ids.next()})
    sp = ET.SubElement(bar_nd, "Node", {"x": "0.0", "y": "0.0", "scaleX": "1.200", "scaleY": "1.200", "name": "CrossbarSpriteNode", "id": ids.next()})
    ET.SubElement(sp, "Image", {"assetId": asset_id, "originX": "0.5", "originY": "0.5", "name": "CrossbarSprite", "id": ids.next()})

    reverse_visual_children(ctr)
    bar_id = bar_nd.get("id")
    str_id = strings_nd.get("id")

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "54", "loopValue": "pingPong", "name": "crossbar_idle", "id": ids.next()})
    add_double_track(a_idle, bar_id, 14, [(0, -116.0, "cubic", (0.35, 0, 0.55, 1)), (54, -106.0, "linear", None)], ids)
    add_double_track(a_idle, bar_id, 15, [(0, -0.05, "cubic", (0.35, 0, 0.55, 1)), (54, 0.05, "linear", None)], ids)
    add_double_track(a_idle, str_id, 15, [(0, -0.02, "cubic", (0.35, 0, 0.55, 1)), (54, 0.02, "linear", None)], ids)

    # Active: animated puppeteer tilting left/right yanking the candidate's strings (`pingPong`)!
    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "30", "loopValue": "pingPong", "name": "crossbar_yank_pingpong", "id": ids.next()})
    add_double_track(a_act, bar_id, 14, [(0, -124.0, "cubic", (0.20, 0, 0.40, 1)), (15, -102.0, "cubic", (0.20, 0, 0.40, 1)), (30, -124.0, "linear", None)], ids)
    add_double_track(a_act, bar_id, 15, [(0, -0.22, "cubic", (0.20, 0, 0.40, 1)), (30, 0.22, "linear", None)], ids)
    add_double_track(a_act, str_id, 15, [(0, -0.08, "cubic", (0.20, 0, 0.40, 1)), (30, 0.08, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "crossbar_rm_static", "id": ids.next()})
    add_double_track(a_rm, bar_id, 14, [(0, -112.0, "hold", None)], ids)
    add_double_track(a_rm, bar_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, str_id, 15, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "MarionetteCrossbarSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),
        active_poses=("dancing", "speaking", "victorious", "shocked"),
        active_triggers=("winFlourish", "flipFlopWince"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


def build_wave2c_hat_protos(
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
    """Builds the 2 Wave 2C Hat/Overhead silhouette-breaking prototypes (preview-gated)."""
    return {
        "CuckooStovepipeProto": _build_cuckoo_stovepipe_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track),
        "MarionetteCrossbarProto": _build_marionette_crossbar_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track),
    }

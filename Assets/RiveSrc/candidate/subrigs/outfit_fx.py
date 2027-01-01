#!/usr/bin/env python3
"""Outfit & Arm-Prop Sub-Rigs (`outfit_fx` slot family — Wave 2C Preview-Gated Prototypes).

100% hybrid 1920s hand-inked gouache cutouts (`assets/wave2b/w2c_*.webp`) paired with
native Rive vector bidirectional (`pingPong` + `speed="-1"`) animation overlays:
  1. `AccordionBoxingArmProto` — Accordion Scissor-Arm Boxing Glove (brass pantograph shoots out & snaps back!)
  2. `BankVaultChestProto`     — 1920s Brass Bank-Vault Chest (spinning safe dial + bursting gold bullion on win!)
"""

from __future__ import annotations

import math
import xml.etree.ElementTree as ET

from .contract import (
    BRASS,
    BRASS_DK,
    BRASS_LT,
    CRIMSON,
    EMERALD,
    GOLD,
    INK,
    PAPER_CREAM,
    PAPER_RIM,
    make_component_artboard,
    make_ellipse_shape,
    make_poly_shape,
    make_rect_shape,
    register_image_asset,
    reverse_visual_children,
    wire_bidirectional_fx_sm,
)


def _build_accordion_boxing_arm_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    """1. Accordion Scissor-Arm Boxing Glove: brass scissor-pantograph shooting out & snapping cleanly back!"""
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "AccordionBoxingArmProto", 380, 220, 3760, 680, fvm_id, finst_id, ids)
    asset_id = register_image_asset(root, "w2c_boxing_glove", "wave2b/w2c_boxing_glove.webp", ids)

    # Anchor cuff on left (-120, 0); scissor pantograph stretches horizontally in scaleX!
    anchor = ET.SubElement(ctr, "Node", {"x": "-118.0", "y": "0.0", "name": "ScissorAnchor", "id": ids.next()})
    lattice = ET.SubElement(anchor, "Node", {"x": "0.0", "y": "0.0", "scaleX": "0.42", "scaleY": "1.0", "name": "ScissorLattice", "id": ids.next()})
    # 4 criss-crossing riveted brass scissor X-bays
    for bay in range(4):
        x0 = bay * 48.0
        x1 = (bay + 1) * 48.0
        make_poly_shape(lattice, f"StrutAInk_{bay}", [(x0, -26), (x1, 26)], ids, closed=False, stroke=INK, stroke_w=8.4)
        make_poly_shape(lattice, f"StrutABrass_{bay}", [(x0, -26), (x1, 26)], ids, closed=False, stroke=BRASS_LT, stroke_w=4.8)
        make_poly_shape(lattice, f"StrutBInk_{bay}", [(x0, 26), (x1, -26)], ids, closed=False, stroke=INK, stroke_w=8.4)
        make_poly_shape(lattice, f"StrutBBrass_{bay}", [(x0, 26), (x1, -26)], ids, closed=False, stroke=BRASS, stroke_w=4.8)
        make_ellipse_shape(lattice, f"Pin_{bay}", 9.5, 9.5, ids, x=(x0 + x1) * 0.5, y=0.0, fill=PAPER_CREAM, stroke=INK, stroke_w=1.6)
    reverse_visual_children(lattice)

    # Painted 1920s crimson leather boxing glove riding the extending front tip (trimmed 0.65x -> Image scale 1.538!)
    glove_nd = ET.SubElement(anchor, "Node", {"x": "96.0", "y": "0.0", "scaleX": "0.52", "scaleY": "0.52", "name": "BoxingGloveTip", "id": ids.next()})
    ET.SubElement(glove_nd, "Image", {"scaleX": "1.538", "scaleY": "1.538", "assetId": asset_id, "originX": "0.5", "originY": "0.5", "name": "BoxingGloveSprite", "id": ids.next()})

    # Impact POW comic starburst flashing at full punch extension!
    pow_nd = ET.SubElement(anchor, "Node", {"x": "256.0", "y": "-8.0", "scaleX": "0.4", "scaleY": "0.4", "opacity": "0.0", "name": "PunchImpactStar", "id": ids.next()})
    spts = []
    for k in range(16):
        ang = k * (math.pi / 8.0)
        rad = 42.0 if k % 2 == 0 else 19.0
        spts.append((math.cos(ang) * rad, math.sin(ang) * rad))
    make_poly_shape(pow_nd, "PowRim", spts, ids, fill=PAPER_RIM, stroke=INK, stroke_w=2.2)
    make_poly_shape(pow_nd, "PowFill", [(px * 0.78, py * 0.78) for px, py in spts], ids, fill=GOLD, stroke=CRIMSON, stroke_w=1.6)

    reverse_visual_children(anchor)

    lat_id = lattice.get("id")
    glv_id = glove_nd.get("id")
    pow_id = pow_nd.get("id")

    # Idle: coiled ready at side with subtle spring tension bob (pingPong!)
    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "44", "loopValue": "pingPong", "name": "boxing_idle", "id": ids.next()})
    add_double_track(a_idle, lat_id, 16, [(0, 0.36, "cubic", (0.35, 0, 0.55, 1)), (44, 0.48, "linear", None)], ids)
    add_double_track(a_idle, glv_id, 13, [(0, 82.0, "cubic", (0.35, 0, 0.55, 1)), (44, 106.0, "linear", None)], ids)
    add_double_track(a_idle, pow_id, 18, [(0, 0.0, "hold", None)], ids)

    # Active (speaking / deadlock / convictionClash): SHOOTS OUT fast & snaps cleanly back in reverse (`pingPong`)!
    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "24", "loopValue": "pingPong", "name": "boxing_punch_pingpong", "id": ids.next()})
    add_double_track(a_act, lat_id, 16, [(0, 0.30, "cubic", (0.10, 0, 0.22, 1)), (24, 1.08, "linear", None)], ids)
    add_double_track(a_act, lat_id, 17, [(0, 1.24, "cubic", (0.10, 0, 0.22, 1)), (24, 0.62, "linear", None)], ids)
    add_double_track(a_act, glv_id, 13, [(0, 74.0, "cubic", (0.10, 0, 0.22, 1)), (24, 224.0, "linear", None)], ids)
    add_double_track(a_act, glv_id, 16, [(0, 0.48, "cubic", (0.10, 0, 0.22, 1)), (24, 0.62, "linear", None)], ids)
    add_double_track(a_act, glv_id, 17, [(0, 0.54, "cubic", (0.10, 0, 0.22, 1)), (24, 0.48, "linear", None)], ids)
    add_double_track(a_act, pow_id, 18, [(0, 0.0, "hold", None), (16, 0.0, "linear", None), (21, 1.0, "linear", None), (24, 1.0, "linear", None)], ids)
    add_double_track(a_act, pow_id, 16, [(0, 0.40, "hold", None), (16, 0.55, "cubic", (0.15, 0, 0.3, 1)), (24, 1.15, "linear", None)], ids)
    add_double_track(a_act, pow_id, 17, [(0, 0.40, "hold", None), (16, 0.55, "cubic", (0.15, 0, 0.3, 1)), (24, 1.15, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "boxing_rm_static", "id": ids.next()})
    add_double_track(a_rm, lat_id, 16, [(0, 0.68, "hold", None)], ids)
    add_double_track(a_rm, lat_id, 17, [(0, 0.90, "hold", None)], ids)
    add_double_track(a_rm, glv_id, 13, [(0, 146.0, "hold", None)], ids)
    add_double_track(a_rm, glv_id, 16, [(0, 0.54, "hold", None)], ids)
    add_double_track(a_rm, glv_id, 17, [(0, 0.54, "hold", None)], ids)
    add_double_track(a_rm, pow_id, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "AccordionBoxingArmSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),
        active_poses=("speaking", "deadlock", "victorious"),
        active_triggers=("shout", "convictionClash", "winFlourish"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


def _build_bank_vault_chest_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    """2. 1920s Brass Bank-Vault Chest: gouache riveted iron waistcoat + spinning safe dial + bullion burst!"""
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "BankVaultChestProto", 260, 320, 4180, 680, fvm_id, finst_id, ids)
    asset_id = register_image_asset(root, "w2c_bank_vault_chest", "wave2b/w2c_bank_vault_chest.webp", ids)

    chest_nd = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "0.0", "name": "VaultChestBody", "id": ids.next()})
    sp = ET.SubElement(chest_nd, "Node", {"x": "0.0", "y": "0.0", "scaleX": "1.146", "scaleY": "1.146", "name": "VaultSpriteNode", "id": ids.next()})
    ET.SubElement(sp, "Image", {"assetId": asset_id, "originX": "0.5", "originY": "0.5", "name": "VaultSprite", "id": ids.next()})

    # Spinning 3-spoke antique brass vault combination wheel mounted over the recessed right-chest ring (+24, +14)
    dial_nd = ET.SubElement(chest_nd, "Node", {"x": "24.0", "y": "14.0", "rotation": "0.0", "name": "VaultSafeDial", "id": ids.next()})
    make_ellipse_shape(dial_nd, "DialRing", 50, 50, ids, fill=None, stroke=BRASS_LT, stroke_w=4.4)
    make_ellipse_shape(dial_nd, "DialInk", 52, 52, ids, fill=None, stroke=INK, stroke_w=1.5)
    for k in range(3):
        ang = k * (2.0 * math.pi / 3.0) - math.pi / 2.0
        tx, ty = math.cos(ang) * 26.0, math.sin(ang) * 26.0
        make_poly_shape(dial_nd, f"DialSpoke_{k}", [(0, 0), (tx, ty)], ids, closed=False, stroke=INK, stroke_w=6.2)
        make_poly_shape(dial_nd, f"DialSpokeB_{k}", [(0, 0), (tx, ty)], ids, closed=False, stroke=BRASS_LT, stroke_w=3.4)
        make_ellipse_shape(dial_nd, f"DialKnob_{k}", 10, 10, ids, x=tx, y=ty, fill=GOLD, stroke=INK, stroke_w=1.4)
    make_ellipse_shape(dial_nd, "DialHub", 16, 16, ids, fill=BRASS, stroke=INK, stroke_w=1.6)
    make_ellipse_shape(dial_nd, "DialCenter", 6, 6, ids, fill=PAPER_CREAM)

    # Bursting gold bullion bars & crisp greenbacks popping out of the safe on victorious/win!
    bullion_ids: list[str] = []
    for idx, (bx, by, rot, fill_col) in enumerate((
        (-28.0, -54.0, -0.35, GOLD),
        (24.0, -64.0, 0.28, BRASS_LT),
        (56.0, -24.0, 0.52, EMERALD),
        (-54.0, -18.0, -0.48, EMERALD),
    )):
        bn = ET.SubElement(chest_nd, "Node", {"x": "24.0", "y": "14.0", "rotation": f"{rot:.2f}", "scaleX": "0.35", "scaleY": "0.35", "opacity": "0.0", "name": f"VaultLoot_{idx}", "id": ids.next()})
        if fill_col == EMERALD:
            make_rect_shape(bn, f"BillRim_{idx}", 40, 22, ids, radius=2.0, fill=PAPER_RIM)
            make_rect_shape(bn, f"BillFill_{idx}", 34, 16, ids, radius=1.5, fill=EMERALD, stroke=INK, stroke_w=1.6)
            make_ellipse_shape(bn, f"BillSeal_{idx}", 10, 10, ids, fill=PAPER_CREAM, stroke=INK, stroke_w=1.0)
        else:
            make_poly_shape(bn, f"BarRim_{idx}", [(-22, 10), (-16, -10), (16, -10), (22, 10)], ids, fill=PAPER_RIM)
            make_poly_shape(bn, f"BarFill_{idx}", [(-18, 7), (-13, -7), (13, -7), (18, 7)], ids, fill=fill_col, stroke=INK, stroke_w=1.6)
            make_poly_shape(bn, f"BarGlint_{idx}", [(-10, -3), (10, -3)], ids, closed=False, stroke=PAPER_CREAM, stroke_w=1.5)
        bullion_ids.append(bn.get("id"))

    reverse_visual_children(chest_nd)
    reverse_visual_children(dial_nd)
    dial_id = dial_nd.get("id")

    # Idle: subtle ticking combination tumbler back-and-forth (`pingPong`)
    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "60", "loopValue": "pingPong", "name": "vault_idle", "id": ids.next()})
    add_double_track(a_idle, dial_id, 15, [(0, -0.45, "cubic", (0.30, 0, 0.50, 1)), (30, 0.65, "cubic", (0.30, 0, 0.50, 1)), (60, -0.20, "linear", None)], ids)
    for bid in bullion_ids:
        add_double_track(a_idle, bid, 18, [(0, 0.0, "hold", None)], ids)

    # Active (victorious / dancing / winFlourish / pollSweepWin): rapid combination crack -> gold bullion burst!
    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "vault_jackpot", "id": ids.next()})
    add_double_track(a_act, dial_id, 15, [(0, 0.0, "cubic", (0.18, 0, 0.32, 1)), (18, 6.283, "cubic", (0.20, 0, 0.40, 1)), (34, 4.712, "cubic", (0.25, 0, 0.45, 1)), (48, 6.283, "linear", None)], ids)
    targets = [(-38.0, -78.0), (42.0, -88.0), (88.0, -34.0), (-72.0, -32.0)]
    for idx, bid in enumerate(bullion_ids):
        tx, ty = targets[idx]
        add_double_track(a_act, bid, 13, [(0, 24.0, "cubic", (0.14, 0, 0.30, 1)), (24, tx, "cubic", (0.3, 0, 0.6, 1)), (48, 24.0, "linear", None)], ids)
        add_double_track(a_act, bid, 14, [(0, 14.0, "cubic", (0.14, 0, 0.30, 1)), (24, ty, "cubic", (0.3, 0, 0.6, 1)), (48, 14.0, "linear", None)], ids)
        add_double_track(a_act, bid, 16, [(0, 0.35, "cubic", (0.16, 0, 0.34, 1)), (22, 1.08, "linear", None), (48, 0.35, "linear", None)], ids)
        add_double_track(a_act, bid, 17, [(0, 0.35, "cubic", (0.16, 0, 0.34, 1)), (22, 1.08, "linear", None), (48, 0.35, "linear", None)], ids)
        add_double_track(a_act, bid, 18, [(0, 0.0, "linear", None), (6, 1.0, "hold", None), (34, 1.0, "linear", None), (48, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "vault_rm_static", "id": ids.next()})
    add_double_track(a_rm, dial_id, 15, [(0, 0.25, "hold", None)], ids)
    for bid in bullion_ids:
        add_double_track(a_rm, bid, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "BankVaultChestSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),
        active_poses=("victorious", "dancing", "smug"),
        active_triggers=("winFlourish", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


def build_wave2c_outfit_protos(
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
    """Builds the 2 Wave 2C Arm/Outfit silhouette-breaking prototypes (preview-gated)."""
    return {
        "AccordionBoxingArmProto": _build_accordion_boxing_arm_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track),
        "BankVaultChestProto": _build_bank_vault_chest_proto(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track),
    }

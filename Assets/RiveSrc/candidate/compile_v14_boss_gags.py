#!/usr/bin/env python3
"""v14 — 8 Ballyhoo Party Boss Signature Combustion Gags (`compile_v14_boss_gags.py`).

Zero wire/catalog changes! Each of the 8 Ballyhoo Party Bosses receives their own disjoint,
canon-accurate 1920s broadsheet cutout combustion gag mounted directly on their exclusive
signature wearable/feature slot and bound via `LooneyFaceVM` (`wire_bidirectional_fx_sm`,
`0` extra raster sprites, `0.0000%` Reduce Motion drift, visible in `.fullBody`, `.bossBust`
behind `podium_caucus_desk`, AND `.bossPortrait`):

  1. Chappelle Groans   (`NeckFront_octopus_ruff`)   — Steaming porcelain teacup & rattling "LOCAL" souvenir spoon (`BossGagTeacupFX`)
  2. Buster Slutes      (`Lapel_gilded_gavel`)       — Sparks-flying gavel + popping "1ST PRIZE?" blue turkey ribbon & hen feather (`BossGagGavelSparksFX`)
  3. Mantis Topbottom   (`Hat_homburg`)              — Blinding waxed-dome sunburst glare + circling molasses fly (`BossGagWaxGlareFX`)
  4. Wolfus Dickus      (`V8EarL_boar_ears`)         — Twitching / ungluing left sideburn sliding down the cheek (`BossGagSideburnFX`)
  5. Tuckerson Cuckerson(`NeckFront_vulture_ruff`)   — Clicking crooked clip-on bow tie popping off its metal spring-clip (`BossGagClipBowTieFX`)
  6. Ingalls Milderer   (`Hat_straw_boater`)         — Contraband stoneware salted-butter crock popping out of crown (`BossGagButterCrockFX`)
  7. Yeffery Bozos      (`Lapel_brass_monocle_fob`)  — Rattling fob arcs + leaking "#14" speakeasy gin bubbles & tag (`BossGagGinFobFX`)
  8. Sabrinta Carpetbags(`NeckFront_velvet_bow`)     — Swinging store-bought "35P" cardstock price tag on crimson string (`BossGagPriceTagFX`)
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
    STEAM_FILL,
    make_component_artboard,
    make_ellipse_shape,
    make_poly_shape,
    make_rect_shape,
    mount_nested_front,
    reverse_visual_children,
    wire_bidirectional_fx_sm,
)

GOLD_GLINT = "FFFFF2C2"
PORCELAIN = "FFFAF6EE"
TEACUP_BLUE = "FF3A6A8C"
PRIZE_BLUE = "FF2B5994"
WAX_GLARE = "F0FFF6D2"
BOAR_FUR = "FF6B4126"
BOAR_FUR_HI = "FF8F5C38"
TUX_BLACK = "FF1F2229"
CLIP_SILVER = "FFD8DDE4"
BUTTER_GOLD = "FFF3CE5A"
CROCK_STONE = "FFDCD1BC"
GIN_BUBBLE = "CCE0F5EC"
TAG_IVORY = "FFF6EBD4"

V14_BOSS_GAG_ARTBOARDS: set[str] = {
    "BossGagTeacupFX", "BossGagTeacupFXComponent",
    "BossGagGavelSparksFX", "BossGagGavelSparksFXComponent",
    "BossGagWaxGlareFX", "BossGagWaxGlareFXComponent",
    "BossGagSideburnFX", "BossGagSideburnFXComponent",
    "BossGagClipBowTieFX", "BossGagClipBowTieFXComponent",
    "BossGagButterCrockFX", "BossGagButterCrockFXComponent",
    "BossGagGinFobFX", "BossGagGinFobFXComponent",
    "BossGagPriceTagFX", "BossGagPriceTagFXComponent",
}

V14_BOSS_GAG_MOUNTS: set[str] = {
    "BossGagTeacupFXMount",
    "BossGagGavelSparksFXMount",
    "BossGagWaxGlareFXMount",
    "BossGagSideburnFXMount",
    "BossGagClipBowTieFXMount",
    "BossGagButterCrockFXMount",
    "BossGagGinFobFXMount",
    "BossGagPriceTagFXMount",
}


def strip_v14_boss_gags(
    root: ET.Element,
    candidate_ab: ET.Element,
    find_parent,
) -> None:
    """Idempotently removes all 8 Boss combustion gag sub-rigs and mounts."""
    for ch in list(root):
        if ch.tag in ("Artboard", "ComponentAsset") and ch.get("name", "") in V14_BOSS_GAG_ARTBOARDS:
            root.remove(ch)
    for nd in [el for el in candidate_ab.iter("Node") if el.get("name", "") in V14_BOSS_GAG_MOUNTS]:
        find_parent(candidate_ab, nd).remove(nd)


# ---------------------------------------------------------------------------
# 1. Chappelle Groans: Steaming Porcelain Teacup & Rattling "LOCAL" Teaspoon
# ---------------------------------------------------------------------------
def _build_teacup_gag(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "BossGagTeacupFX", 180, 180, 6160, 0, fvm_id, finst_id, ids)

    grp = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "0.0", "scaleX": "0.4", "scaleY": "0.4", "opacity": "0.0", "name": "TeacupRoot", "id": ids.next()})
    # Steam curls rising above cup
    steam_ids: list[str] = []
    for i, (sx, sy) in enumerate(((-10.0, -24.0), (8.0, -32.0))):
        sn = ET.SubElement(grp, "Node", {"x": f"{sx:.1f}", "y": f"{sy:.1f}", "opacity": "0.0", "name": f"TeaSteam_{i}", "id": ids.next()})
        make_ellipse_shape(sn, f"TSRim_{i}", 24, 18, ids, fill=PAPER_RIM)
        make_ellipse_shape(sn, f"TSFill_{i}", 18, 13, ids, fill=STEAM_FILL, stroke=INK, stroke_w=1.4)
        reverse_visual_children(sn)
        steam_ids.append(sn.get("id"))  # type: ignore[arg-type]

    # Rattling silver souvenir teaspoon with tiny crimson "LOCAL" sticker tab
    spoon = ET.SubElement(grp, "Node", {"x": "8.0", "y": "-8.0", "rotation": "0.35", "name": "TeaSpoon", "id": ids.next()})
    make_poly_shape(spoon, "SpRim", [(-4, 10), (14, -34), (21, -30), (3, 12)], ids, fill=PAPER_RIM)
    make_poly_shape(spoon, "SpStem", [(-2, 8), (15, -31), (19, -29), (2, 10)], ids, fill=CLIP_SILVER, stroke=INK, stroke_w=1.4)
    make_rect_shape(spoon, "SpTag", 14, 9, ids, x=24, y=-24, radius=1.5, fill=CRIMSON, stroke=INK, stroke_w=1.2)
    make_rect_shape(spoon, "SpTagBar", 8, 2.2, ids, x=24, y=-24, fill=PAPER_CREAM)
    reverse_visual_children(spoon)

    # Porcelain teacup & saucer with floral blue band
    cup = ET.SubElement(grp, "Node", {"x": "0.0", "y": "8.0", "rotation": "0.0", "name": "TeaCupBody", "id": ids.next()})
    make_ellipse_shape(cup, "SaucerRim", 58, 18, ids, y=14, fill=PAPER_RIM)
    make_ellipse_shape(cup, "Saucer", 52, 13, ids, y=14, fill=PORCELAIN, stroke=INK, stroke_w=1.6)
    make_poly_shape(cup, "CupRim", [(-22, -14), (22, -14), (16, 14), (-16, 14)], ids, fill=PAPER_RIM)
    make_poly_shape(cup, "CupFill", [(-18, -11), (18, -11), (13, 12), (-13, 12)], ids, fill=PORCELAIN, stroke=INK, stroke_w=1.7)
    make_rect_shape(cup, "CupBand", 29, 4.5, ids, y=-2, fill=TEACUP_BLUE)
    make_ellipse_shape(cup, "CupHandle", 13, 15, ids, x=19, y=-1, stroke=INK, stroke_w=2.4)
    reverse_visual_children(cup)

    reverse_visual_children(grp)
    reverse_visual_children(ctr)
    grp_id, spoon_id, cup_id = grp.get("id"), spoon.get("id"), cup.get("id")

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "30", "loopValue": "loop", "name": "gag_teacup_idle", "id": ids.next()})
    add_double_track(a_idle, grp_id, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "42", "loopValue": "loop", "name": "gag_teacup_steam", "id": ids.next()})
    add_double_track(a_act, grp_id, 18, [(0, 0.98, "hold", None)], ids)
    add_double_track(a_act, grp_id, 16, [(0, 0.95, "cubic", (0.2, 0, 0.4, 1)), (12, 1.08, "cubic", (0.2, 0, 0.4, 1)), (42, 0.95, "linear", None)], ids)
    add_double_track(a_act, grp_id, 17, [(0, 0.95, "cubic", (0.2, 0, 0.4, 1)), (12, 1.08, "cubic", (0.2, 0, 0.4, 1)), (42, 0.95, "linear", None)], ids)
    add_double_track(a_act, cup_id, 15, [(0, -0.10, "linear", None), (7, 0.12, "linear", None), (14, -0.11, "linear", None), (21, 0.10, "linear", None), (28, -0.10, "linear", None), (35, 0.11, "linear", None), (42, -0.10, "linear", None)], ids)
    add_double_track(a_act, spoon_id, 15, [(0, 0.22, "linear", None), (10, 0.56, "linear", None), (21, 0.18, "linear", None), (32, 0.54, "linear", None), (42, 0.22, "linear", None)], ids)
    for i, sid in enumerate(steam_ids):
        y0 = -24.0 - i * 8.0
        add_double_track(a_act, sid, 14, [(0, y0, "cubic", (0.2, 0, 0.5, 1)), (42, y0 - 38.0, "linear", None)], ids)
        add_double_track(a_act, sid, 18, [(0, 0.0, "linear", None), (8, 0.94, "linear", None), (30, 0.78, "linear", None), (42, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "gag_teacup_rm_static", "id": ids.next()})
    add_double_track(a_rm, grp_id, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "BossGagTeacupFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("shocked", "deadlock"),
        active_triggers=("loseWince", "convictionClash"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 2. Buster Slutes: Sparks-Flying Gavel + "1ST PRIZE" Blue Ribbon & Hen Feather
# ---------------------------------------------------------------------------
def _build_gavel_sparks_gag(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "BossGagGavelSparksFX", 180, 180, 6380, 0, fvm_id, finst_id, ids)

    # 3 jagged brass/crimson impact sparks
    sparks: list[tuple[str, float, float]] = []
    for i, (sx, sy, rot) in enumerate(((-28.0, -34.0, -0.55), (26.0, -38.0, 0.45), (38.0, -6.0, 1.05))):
        sn = ET.SubElement(ctr, "Node", {"x": f"{sx:.1f}", "y": f"{sy:.1f}", "rotation": f"{rot:.2f}", "opacity": "0.0", "name": f"GavSpk_{i}", "id": ids.next()})
        make_poly_shape(sn, f"GSRim_{i}", [(-4, 10), (0, -16), (4, 10)], ids, fill=PAPER_RIM)
        make_poly_shape(sn, f"GSFill_{i}", [(-2.2, 8), (0, -13), (2.2, 8)], ids, fill=GOLD_GLINT if i != 1 else CRIMSON, stroke=INK, stroke_w=1.3)
        reverse_visual_children(sn)
        sparks.append((sn.get("id"), sx, sy))  # type: ignore[arg-type]

    # Blue Prize Ribbon ("1ST PRIZE TURKEY?") + fluttering white hen feather!
    ribbon = ET.SubElement(ctr, "Node", {"x": "22.0", "y": "-18.0", "rotation": "0.18", "opacity": "0.0", "name": "PrizeBlueRibbon", "id": ids.next()})
    make_poly_shape(ribbon, "PBRTailL", [(-6, 6), (-14, 34), (-6, 28), (0, 36), (2, 8)], ids, fill=PRIZE_BLUE, stroke=INK, stroke_w=1.4)
    make_poly_shape(ribbon, "PBRTailR", [(2, 6), (14, 34), (7, 28), (1, 36), (-2, 8)], ids, fill=PRIZE_BLUE, stroke=INK, stroke_w=1.4)
    make_ellipse_shape(ribbon, "PBRRim", 30, 30, ids, fill=PAPER_RIM)
    make_ellipse_shape(ribbon, "PBRDisc", 24, 24, ids, fill=PRIZE_BLUE, stroke=INK, stroke_w=1.5)
    make_ellipse_shape(ribbon, "PBRSeal", 12, 12, ids, fill=GOLD, stroke=INK, stroke_w=1.2)
    reverse_visual_children(ribbon)

    feather = ET.SubElement(ctr, "Node", {"x": "-26.0", "y": "-16.0", "rotation": "-0.3", "opacity": "0.0", "name": "HenFeather", "id": ids.next()})
    make_poly_shape(feather, "HFRim", [(-16, 0), (0, -9), (18, 0), (0, 9)], ids, fill=PAPER_RIM)
    make_poly_shape(feather, "HFFill", [(-13, 0), (0, -6), (15, 0), (0, 6)], ids, fill=PAPER_CREAM, stroke=INK, stroke_w=1.4)
    make_poly_shape(feather, "HFQuill", [(-10, 0), (12, 0)], ids, closed=False, stroke=INK_SOFT, stroke_w=1.1)
    reverse_visual_children(feather)

    reverse_visual_children(ctr)
    rib_id, fth_id = ribbon.get("id"), feather.get("id")

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "30", "loopValue": "loop", "name": "gag_gavel_idle", "id": ids.next()})
    for sid, _, _ in sparks:
        add_double_track(a_idle, sid, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_idle, rib_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_idle, fth_id, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "42", "loopValue": "loop", "name": "gag_gavel_sparks", "id": ids.next()})
    for i, (sid, sx, sy) in enumerate(sparks):
        add_double_track(a_act, sid, 13, [(0, sx * 0.4, "cubic", (0.12, 0, 0.35, 1)), (22, sx * 1.35, "linear", None), (42, sx * 0.4, "linear", None)], ids)
        add_double_track(a_act, sid, 14, [(0, sy * 0.4, "cubic", (0.12, 0, 0.35, 1)), (22, sy * 1.35, "linear", None), (42, sy * 0.4, "linear", None)], ids)
        add_double_track(a_act, sid, 18, [(0, 0.0, "linear", None), (4, 1.0, "linear", None), (22, 0.0, "linear", None), (42, 0.0, "linear", None)], ids)
    add_double_track(a_act, rib_id, 18, [(0, 0.98, "hold", None)], ids)
    add_double_track(a_act, rib_id, 15, [(0, 0.06, "cubic", (0.2, 0, 0.4, 1)), (12, 0.28, "cubic", (0.2, 0, 0.4, 1)), (30, -0.14, "cubic", (0.2, 0, 0.4, 1)), (42, 0.06, "linear", None)], ids)
    add_double_track(a_act, fth_id, 14, [(0, -10.0, "cubic", (0.2, 0, 0.5, 1)), (42, -52.0, "linear", None)], ids)
    add_double_track(a_act, fth_id, 15, [(0, -0.4, "linear", None), (21, 0.5, "linear", None), (42, -0.4, "linear", None)], ids)
    add_double_track(a_act, fth_id, 18, [(0, 0.0, "linear", None), (6, 0.96, "linear", None), (32, 0.85, "linear", None), (42, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "gag_gavel_rm_static", "id": ids.next()})
    for sid, _, _ in sparks:
        add_double_track(a_rm, sid, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, rib_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, fth_id, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "BossGagGavelSparksFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("shocked", "deadlock"),
        active_triggers=("loseWince", "convictionClash"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 3. Mantis Topbottom: Blinding Waxed-Dome Glare + Trapped Molasses Fly
# ---------------------------------------------------------------------------
def _build_wax_glare_gag(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "BossGagWaxGlareFX", 240, 180, 6600, 0, fvm_id, finst_id, ids)

    # Blinding 8-point ballroom floor-wax starburst shining beneath homburg brim!
    glare = ET.SubElement(ctr, "Node", {"x": "-20.0", "y": "24.0", "rotation": "0.0", "scaleX": "0.4", "scaleY": "0.4", "opacity": "0.0", "name": "WaxDomeGlare", "id": ids.next()})
    pts: list[tuple[float, float]] = []
    for k in range(16):
        ang = k * (math.pi / 8.0)
        rad = 44.0 if k % 2 == 0 else 11.0
        pts.append((math.cos(ang) * rad, math.sin(ang) * rad))
    make_poly_shape(glare, "WGRim", [(x * 1.12, y * 1.12) for x, y in pts], ids, fill=PAPER_RIM)
    make_poly_shape(glare, "WGBurst", pts, ids, fill=WAX_GLARE, stroke=BRASS, stroke_w=1.4)
    make_ellipse_shape(glare, "WGCore", 18, 18, ids, fill=PAPER_RIM)
    reverse_visual_children(glare)

    # Tiny buzzing black molasses fly with crisp Option A cream rim + dotted orbit trail!
    fly = ET.SubElement(ctr, "Node", {"x": "46.0", "y": "-42.0", "opacity": "0.0", "name": "MolassesFly", "id": ids.next()})
    make_ellipse_shape(fly, "FlyRim", 24, 18, ids, y=-1, fill=PAPER_RIM)
    make_ellipse_shape(fly, "FlyWL", 12, 7.5, ids, x=-5, y=-4, fill=PAPER_CREAM, stroke=INK, stroke_w=1.2)
    make_ellipse_shape(fly, "FlyWR", 12, 7.5, ids, x=5, y=-4, fill=PAPER_CREAM, stroke=INK, stroke_w=1.2)
    make_ellipse_shape(fly, "FlyBody", 10, 7.5, ids, fill=INK)
    make_ellipse_shape(fly, "FlyDot1", 3.5, 3.5, ids, x=-18, y=10, fill=PAPER_RIM, stroke=INK, stroke_w=0.9)
    make_ellipse_shape(fly, "FlyDot2", 3.0, 3.0, ids, x=-26, y=18, fill=PAPER_RIM, stroke=INK, stroke_w=0.9)
    reverse_visual_children(fly)

    reverse_visual_children(ctr)
    glare_id, fly_id = glare.get("id"), fly.get("id")

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "30", "loopValue": "loop", "name": "gag_wax_idle", "id": ids.next()})
    add_double_track(a_idle, glare_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_idle, fly_id, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "gag_wax_glare", "id": ids.next()})
    add_double_track(a_act, glare_id, 18, [(0, 0.35, "linear", None), (12, 1.0, "linear", None), (24, 0.55, "linear", None), (36, 1.0, "linear", None), (48, 0.35, "linear", None)], ids)
    add_double_track(a_act, glare_id, 16, [(0, 0.65, "cubic", (0.2, 0, 0.4, 1)), (12, 1.25, "cubic", (0.2, 0, 0.4, 1)), (24, 0.80, "cubic", (0.2, 0, 0.4, 1)), (36, 1.20, "cubic", (0.2, 0, 0.4, 1)), (48, 0.65, "linear", None)], ids)
    add_double_track(a_act, glare_id, 17, [(0, 0.65, "cubic", (0.2, 0, 0.4, 1)), (12, 1.25, "cubic", (0.2, 0, 0.4, 1)), (24, 0.80, "cubic", (0.2, 0, 0.4, 1)), (36, 1.20, "cubic", (0.2, 0, 0.4, 1)), (48, 0.65, "linear", None)], ids)
    add_double_track(a_act, glare_id, 15, [(0, 0.0, "linear", None), (48, 0.7854, "linear", None)], ids)
    add_double_track(a_act, fly_id, 18, [(0, 0.96, "hold", None)], ids)
    add_double_track(a_act, fly_id, 13, [(0, 32.0, "cubic", (0.3, 0, 0.6, 1)), (12, 68.0, "cubic", (0.3, 0, 0.6, 1)), (24, 24.0, "cubic", (0.3, 0, 0.6, 1)), (36, -18.0, "cubic", (0.3, 0, 0.6, 1)), (48, 32.0, "linear", None)], ids)
    add_double_track(a_act, fly_id, 14, [(0, -48.0, "cubic", (0.3, 0, 0.6, 1)), (12, -26.0, "cubic", (0.3, 0, 0.6, 1)), (24, -58.0, "cubic", (0.3, 0, 0.6, 1)), (36, -34.0, "cubic", (0.3, 0, 0.6, 1)), (48, -48.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "gag_wax_rm_static", "id": ids.next()})
    add_double_track(a_rm, glare_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, fly_id, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "BossGagWaxGlareFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("shocked", "deadlock", "smug"),
        active_triggers=("loseWince", "convictionClash", "authenticMirror"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 4. Wolfus Dickus: Twitching / Sliding Migrating Left Sideburn!
# ---------------------------------------------------------------------------
def _build_sideburn_gag(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "BossGagSideburnFX", 140, 180, 6880, 0, fvm_id, finst_id, ids)

    # Bushy 1920s hand-inked mutton-chop sideburn with bold cream cutout rim + slip motion ticks!
    sb = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "0.0", "rotation": "0.0", "opacity": "0.0", "name": "MigratingSideburn", "id": ids.next()})
    pts = [(-12, -26), (12, -24), (19, 5), (23, 30), (9, 38), (-9, 32), (-18, 15), (-14, -7)]
    make_poly_shape(sb, "SBRim", [(x * 1.24, y * 1.14) for x, y in pts], ids, fill=PAPER_RIM)
    make_poly_shape(sb, "SBFill", pts, ids, fill="FF4A2814", stroke=INK, stroke_w=2.0)
    make_poly_shape(sb, "SBHi1", [(-5, -16), (4, 18)], ids, closed=False, stroke=BOAR_FUR_HI, stroke_w=2.4)
    make_poly_shape(sb, "SBHi2", [(5, -12), (12, 22)], ids, closed=False, stroke=BRASS_LT, stroke_w=1.5)
    reverse_visual_children(sb)

    # Two shiny amber spirit-gum glue drops + downward slip lines left behind at the temple!
    glue = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "-22.0", "opacity": "0.0", "name": "SideburnGlue", "id": ids.next()})
    make_poly_shape(glue, "SlipLineL", [(-10, -8), (-10, 12)], ids, closed=False, stroke=PAPER_RIM, stroke_w=4.0)
    make_poly_shape(glue, "SlipLineL2", [(-10, -8), (-10, 12)], ids, closed=False, stroke=CRIMSON, stroke_w=1.8)
    make_poly_shape(glue, "SlipLineR", [(10, -8), (10, 12)], ids, closed=False, stroke=PAPER_RIM, stroke_w=4.0)
    make_poly_shape(glue, "SlipLineR2", [(10, -8), (10, 12)], ids, closed=False, stroke=CRIMSON, stroke_w=1.8)
    make_ellipse_shape(glue, "GlueA", 9.0, 12.0, ids, x=-4, y=0, fill=GOLD_GLINT, stroke=INK, stroke_w=1.3)
    make_ellipse_shape(glue, "GlueB", 7.5, 10.0, ids, x=7, y=6, fill=BRASS_LT, stroke=INK, stroke_w=1.2)
    reverse_visual_children(glue)

    reverse_visual_children(ctr)
    sb_id, glue_id = sb.get("id"), glue.get("id")

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "30", "loopValue": "loop", "name": "gag_sb_idle", "id": ids.next()})
    add_double_track(a_idle, sb_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_idle, glue_id, 18, [(0, 0.0, "hold", None)], ids)

    # Active (shocked / deadlock / loseWince): unsticks & slides a full inch down the cheek!
    a_slip = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "54", "loopValue": "loop", "name": "gag_sb_slide", "id": ids.next()})
    add_double_track(a_slip, sb_id, 18, [(0, 0.98, "hold", None)], ids)
    add_double_track(a_slip, sb_id, 14, [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (8, 4.0, "cubic", (0.15, 0, 0.35, 1)), (24, 36.0, "cubic", (0.25, 0, 0.5, 1)), (42, 34.0, "cubic", (0.15, 0, 0.3, 1)), (54, 0.0, "linear", None)], ids)
    add_double_track(a_slip, sb_id, 15, [(0, 0.0, "linear", None), (8, -0.14, "linear", None), (16, 0.22, "cubic", (0.2, 0, 0.4, 1)), (30, 0.32, "cubic", (0.2, 0, 0.4, 1)), (44, -0.16, "linear", None), (54, 0.0, "linear", None)], ids)
    add_double_track(a_slip, glue_id, 18, [(0, 0.0, "linear", None), (12, 0.95, "linear", None), (42, 0.90, "linear", None), (54, 0.0, "linear", None)], ids)

    # Alt (speaking / smug): subtle nervous sideburn twitch!
    a_tw = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "gag_sb_twitch", "id": ids.next()})
    add_double_track(a_tw, sb_id, 18, [(0, 0.92, "hold", None)], ids)
    add_double_track(a_tw, sb_id, 14, [(0, 0.0, "linear", None), (18, 9.0, "cubic", (0.2, 0, 0.4, 1)), (30, 2.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_tw, sb_id, 15, [(0, 0.0, "linear", None), (18, 0.14, "linear", None), (30, -0.06, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_tw, glue_id, 18, [(0, 0.0, "hold", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "gag_sb_rm_static", "id": ids.next()})
    add_double_track(a_rm, sb_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, glue_id, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "BossGagSideburnFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_slip.get("id"), anim_alt_id=a_tw.get("id"), anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("shocked", "deadlock"),
        alt_poses=("speaking", "smug"),
        active_triggers=("loseWince", "convictionClash"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 5. Tuckerson Cuckerson: Clicking Crooked Clip-On Bow Tie!
# ---------------------------------------------------------------------------
def _build_clip_bowtie_gag(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "BossGagClipBowTieFX", 180, 140, 7060, 0, fvm_id, finst_id, ids)

    # Metal factory spring-clip revealed behind knot when tie pops crooked!
    clip = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "-10.0", "opacity": "0.0", "name": "TieMetalClip", "id": ids.next()})
    make_rect_shape(clip, "ClipRim", 24, 15, ids, radius=2.5, fill=PAPER_RIM)
    make_rect_shape(clip, "ClipMetal", 18, 10, ids, radius=2.0, fill=CLIP_SILVER, stroke=INK, stroke_w=1.4)
    make_rect_shape(clip, "ClipTeeth", 14, 3, ids, y=4, fill=INK)
    reverse_visual_children(clip)

    # Sleek formal black-tie clip-on bow tie snapping crooked to 34 deg!
    tie = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "0.0", "rotation": "0.0", "opacity": "0.0", "name": "ClipBowTie", "id": ids.next()})
    pts = [(-38, -15), (-8, -5), (0, -7), (8, -5), (38, -15), (34, 15), (8, 5), (0, 7), (-8, 5), (-34, 15)]
    make_poly_shape(tie, "CBTRim", [(x * 1.09, y * 1.18) for x, y in pts], ids, fill=PAPER_RIM)
    make_poly_shape(tie, "CBTFill", pts, ids, fill=TUX_BLACK, stroke=INK, stroke_w=1.8)
    make_rect_shape(tie, "CBTKnot", 12, 13, ids, radius=2.5, fill=TUX_BLACK, stroke=BRASS_LT, stroke_w=1.2)
    make_poly_shape(tie, "CBTPleatL", [(-12, -2), (-28, -6)], ids, closed=False, stroke=PAPER_RIM, stroke_w=1.2)
    make_poly_shape(tie, "CBTPleatR", [(12, -2), (28, -6)], ids, closed=False, stroke=PAPER_RIM, stroke_w=1.2)
    reverse_visual_children(tie)

    # Sharp comic "CLICK!" impact lines above the crooked bow tie
    ticks = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "-24.0", "opacity": "0.0", "name": "TieClickTicks", "id": ids.next()})
    for idx_t, (x0, y0, x1, y1) in enumerate(((-22, 4, -32, -8), (0, 0, 0, -14), (22, 4, 32, -8))):
        make_poly_shape(ticks, f"TCTRim_{idx_t}", [(x0, y0), (x1, y1)], ids, closed=False, stroke=PAPER_RIM, stroke_w=4.4)
        make_poly_shape(ticks, f"TCTInk_{idx_t}", [(x0, y0), (x1, y1)], ids, closed=False, stroke=GOLD_GLINT, stroke_w=2.0)
    reverse_visual_children(ticks)

    reverse_visual_children(ctr)
    clip_id, tie_id, ticks_id = clip.get("id"), tie.get("id"), ticks.get("id")

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "30", "loopValue": "loop", "name": "gag_tie_idle", "id": ids.next()})
    for obj in (clip_id, tie_id, ticks_id):
        add_double_track(a_idle, obj, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "42", "loopValue": "loop", "name": "gag_tie_click", "id": ids.next()})
    add_double_track(a_act, tie_id, 18, [(0, 0.98, "hold", None)], ids)
    add_double_track(a_act, tie_id, 15, [(0, 0.08, "cubic", (0.12, 0, 0.28, 1)), (8, 0.62, "cubic", (0.15, 0, 0.3, 1)), (16, 0.42, "linear", None), (24, 0.66, "cubic", (0.2, 0, 0.4, 1)), (34, -0.18, "linear", None), (42, 0.08, "linear", None)], ids)
    add_double_track(a_act, tie_id, 14, [(0, 0.0, "linear", None), (8, 9.0, "linear", None), (24, 12.0, "linear", None), (42, 0.0, "linear", None)], ids)
    add_double_track(a_act, clip_id, 18, [(0, 0.0, "linear", None), (6, 0.98, "hold", None), (30, 0.95, "linear", None), (42, 0.0, "linear", None)], ids)
    add_double_track(a_act, ticks_id, 18, [(0, 0.0, "linear", None), (6, 1.0, "linear", None), (16, 0.0, "linear", None), (22, 1.0, "linear", None), (32, 0.0, "linear", None), (42, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "gag_tie_rm_static", "id": ids.next()})
    for obj in (clip_id, tie_id, ticks_id):
        add_double_track(a_rm, obj, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "BossGagClipBowTieFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("shocked", "deadlock"),
        active_triggers=("loseWince", "convictionClash"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 6. Ingalls Milderer: Contraband Salted-Butter Crock Pop!
# ---------------------------------------------------------------------------
def _build_butter_crock_gag(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "BossGagButterCrockFX", 180, 160, 7280, 0, fvm_id, finst_id, ids)

    crock = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "14.0", "rotation": "0.0", "opacity": "0.0", "name": "ButterCrock", "id": ids.next()})
    # Glossy golden salted butter mound peeking out top of stoneware crock
    make_ellipse_shape(crock, "ButRim", 42, 22, ids, y=-16, fill=PAPER_RIM)
    make_ellipse_shape(crock, "ButFill", 36, 17, ids, y=-16, fill=BUTTER_GOLD, stroke=INK, stroke_w=1.5)
    # Stoneware butter crock with classic blue prairie stripe
    make_poly_shape(crock, "CrkRim", [(-24, -14), (24, -14), (20, 22), (-20, 22)], ids, fill=PAPER_RIM)
    make_poly_shape(crock, "CrkFill", [(-20, -11), (20, -11), (17, 19), (-17, 19)], ids, fill=CROCK_STONE, stroke=INK, stroke_w=1.7)
    make_rect_shape(crock, "CrkStripe", 35, 5.5, ids, y=4, fill=TEACUP_BLUE, stroke=INK, stroke_w=1.0)
    reverse_visual_children(crock)

    # 3 sparkling white salt crystals bursting scandalously off the butter!
    salts: list[tuple[str, float, float]] = []
    for i, (sx, sy) in enumerate(((-22.0, -34.0), (2.0, -44.0), (24.0, -32.0))):
        sn = ET.SubElement(ctr, "Node", {"x": f"{sx:.1f}", "y": f"{sy:.1f}", "rotation": "0.4", "opacity": "0.0", "name": f"SaltSpark_{i}", "id": ids.next()})
        make_rect_shape(sn, f"SSRim_{i}", 11, 11, ids, radius=1, fill=PAPER_RIM)
        make_rect_shape(sn, f"SSFill_{i}", 7.5, 7.5, ids, fill=PORCELAIN, stroke=INK, stroke_w=1.3)
        reverse_visual_children(sn)
        salts.append((sn.get("id"), sx, sy))  # type: ignore[arg-type]

    reverse_visual_children(ctr)
    crock_id = crock.get("id")

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "30", "loopValue": "loop", "name": "gag_butter_idle", "id": ids.next()})
    add_double_track(a_idle, crock_id, 18, [(0, 0.0, "hold", None)], ids)
    for sid, _, _ in salts:
        add_double_track(a_idle, sid, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "gag_butter_pop", "id": ids.next()})
    add_double_track(a_act, crock_id, 18, [(0, 0.98, "hold", None)], ids)
    add_double_track(a_act, crock_id, 14, [(0, 12.0, "cubic", (0.15, 0, 0.3, 1)), (12, -20.0, "cubic", (0.2, 0, 0.4, 1)), (30, -14.0, "cubic", (0.2, 0, 0.4, 1)), (48, 12.0, "linear", None)], ids)
    add_double_track(a_act, crock_id, 15, [(0, -0.06, "linear", None), (14, 0.14, "linear", None), (30, -0.12, "linear", None), (48, -0.06, "linear", None)], ids)
    for i, (sid, sx, sy) in enumerate(salts):
        add_double_track(a_act, sid, 14, [(0, sy + 12.0, "cubic", (0.15, 0, 0.4, 1)), (48, sy - 24.0, "linear", None)], ids)
        add_double_track(a_act, sid, 18, [(0, 0.0, "linear", None), (8, 1.0, "linear", None), (34, 0.85, "linear", None), (48, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "gag_butter_rm_static", "id": ids.next()})
    add_double_track(a_rm, crock_id, 18, [(0, 0.0, "hold", None)], ids)
    for sid, _, _ in salts:
        add_double_track(a_rm, sid, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "BossGagButterCrockFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("shocked", "deadlock"),
        active_triggers=("loseWince", "convictionClash"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 7. Yeffery Bozos: Rattling Watch-Fob Arcs + Leaking "#14" Gin Bubbles & Tag
# ---------------------------------------------------------------------------
def _build_gin_fob_gag(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "BossGagGinFobFX", 180, 180, 7500, 0, fvm_id, finst_id, ids)

    # Rattling brass vibration arcs bracketing the pocket-watch fob
    rattle = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "24.0", "opacity": "0.0", "name": "FobRattleArcs", "id": ids.next()})
    for sgn, nm in ((-1, "L"), (1, "R")):
        pts = [(sgn * 28, -14), (sgn * 34, 0), (sgn * 28, 14)]
        make_poly_shape(rattle, f"FRRim_{nm}", pts, ids, closed=False, stroke=PAPER_RIM, stroke_w=5.0)
        make_poly_shape(rattle, f"FRInk_{nm}", pts, ids, closed=False, stroke=GOLD_GLINT, stroke_w=2.2)
    reverse_visual_children(rattle)

    # 3 iridescent speakeasy gin bubbles floating up from Suitcase #14!
    bubbles: list[tuple[str, float, float]] = []
    for i, (bx, by, br) in enumerate(((-14.0, -10.0, 11.0), (14.0, -18.0, 14.0), (-4.0, -28.0, 9.5))):
        bn = ET.SubElement(ctr, "Node", {"x": f"{bx:.1f}", "y": f"{by:.1f}", "opacity": "0.0", "name": f"GinBub_{i}", "id": ids.next()})
        make_ellipse_shape(bn, f"GBRim_{i}", br * 2.2, br * 2.2, ids, fill=PAPER_RIM)
        make_ellipse_shape(bn, f"GBFill_{i}", br * 1.75, br * 1.75, ids, fill=GIN_BUBBLE, stroke=INK, stroke_w=1.4)
        make_ellipse_shape(bn, f"GBSpec_{i}", br * 0.55, br * 0.42, ids, x=-br * 0.3, y=-br * 0.3, fill=PAPER_RIM)
        reverse_visual_children(bn)
        bubbles.append((bn.get("id"), bx, by))  # type: ignore[arg-type]

    # Tiny crimson "#14" parcel luggage tag fluttering from fob chain
    tag = ET.SubElement(ctr, "Node", {"x": "22.0", "y": "-8.0", "rotation": "0.22", "opacity": "0.0", "name": "Suitcase14Tag", "id": ids.next()})
    make_poly_shape(tag, "S14Rim", [(-16, -9), (14, -9), (22, 0), (14, 9), (-16, 9)], ids, fill=PAPER_RIM)
    make_poly_shape(tag, "S14Fill", [(-13, -7), (12, -7), (19, 0), (12, 7), (-13, 7)], ids, fill=CRIMSON, stroke=INK, stroke_w=1.4)
    make_ellipse_shape(tag, "S14Hole", 4.5, 4.5, ids, x=13, y=0, fill=GOLD)
    make_rect_shape(tag, "S14Bar", 16, 3.0, ids, x=-2, y=-1.5, fill=PAPER_CREAM)
    make_rect_shape(tag, "S14Sub", 11, 2.0, ids, x=-4, y=3.0, fill=GOLD_GLINT)
    reverse_visual_children(tag)

    reverse_visual_children(ctr)
    rat_id, tag_id = rattle.get("id"), tag.get("id")

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "30", "loopValue": "loop", "name": "gag_gin_idle", "id": ids.next()})
    for obj in (rat_id, tag_id):
        add_double_track(a_idle, obj, 18, [(0, 0.0, "hold", None)], ids)
    for bid, _, _ in bubbles:
        add_double_track(a_idle, bid, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "gag_gin_rattle", "id": ids.next()})
    add_double_track(a_act, rat_id, 18, [(0, 0.0, "linear", None), (6, 1.0, "linear", None), (14, 0.1, "linear", None), (24, 1.0, "linear", None), (34, 0.1, "linear", None), (42, 1.0, "linear", None), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, tag_id, 18, [(0, 0.98, "hold", None)], ids)
    add_double_track(a_act, tag_id, 15, [(0, 0.10, "cubic", (0.2, 0, 0.4, 1)), (12, 0.46, "cubic", (0.2, 0, 0.4, 1)), (36, -0.22, "cubic", (0.2, 0, 0.4, 1)), (48, 0.10, "linear", None)], ids)
    for i, (bid, bx, by) in enumerate(bubbles):
        add_double_track(a_act, bid, 14, [(0, by, "cubic", (0.2, 0, 0.5, 1)), (48, by - 46.0, "linear", None)], ids)
        add_double_track(a_act, bid, 18, [(0, 0.0, "linear", None), (8, 0.95, "linear", None), (36, 0.80, "linear", None), (48, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "gag_gin_rm_static", "id": ids.next()})
    for obj in (rat_id, tag_id):
        add_double_track(a_rm, obj, 18, [(0, 0.0, "hold", None)], ids)
    for bid, _, _ in bubbles:
        add_double_track(a_rm, bid, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "BossGagGinFobFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("shocked", "deadlock"),
        active_triggers=("loseWince", "convictionClash"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 8. Sabrinta Carpetbags: Dangling Store-Bought "35P" Price Tag on Red String!
# ---------------------------------------------------------------------------
def _build_price_tag_gag(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track):
    ab, ab_id, sm_id, ctr = make_component_artboard(root, "BossGagPriceTagFX", 160, 180, 7720, 0, fvm_id, finst_id, ids)

    # Pivoted at top string knot (0, -24) draping cleanly over velvet shoulder/sleeve!
    tag = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "-24.0", "rotation": "0.0", "opacity": "0.0", "name": "StorePriceTag", "id": ids.next()})
    make_poly_shape(tag, "PTStringRim", [(0, 0), (0, 26)], ids, closed=False, stroke=PAPER_RIM, stroke_w=4.0)
    make_poly_shape(tag, "PTString", [(0, 0), (0, 26)], ids, closed=False, stroke=CRIMSON, stroke_w=2.0)
    # Notched 1920s cardstock retail tag hanging below string
    t_pts = [(-11, 24), (11, 24), (18, 34), (18, 68), (-18, 68), (-18, 34)]
    make_poly_shape(tag, "PTRim", [(x * 1.16, y * 1.05) for x, y in t_pts], ids, fill=PAPER_RIM)
    make_poly_shape(tag, "PTCard", t_pts, ids, fill=TAG_IVORY, stroke=INK, stroke_w=1.8)
    make_rect_shape(tag, "PTBorder", 28, 34, ids, y=50, stroke=CRIMSON, stroke_w=1.2)
    make_ellipse_shape(tag, "PTEyelet", 8.0, 8.0, ids, y=30, fill=BRASS_LT, stroke=INK, stroke_w=1.3)
    # Bold ink price stripes + crimson stamp dot representing "35P"
    make_rect_shape(tag, "PTPriceHi", 19, 5.0, ids, y=45, fill=CRIMSON)
    make_rect_shape(tag, "PTPriceLo", 15, 3.0, ids, y=55, fill=INK)
    make_rect_shape(tag, "PTPriceRule", 18, 1.8, ids, y=61, fill=INK_SOFT)
    reverse_visual_children(tag)

    reverse_visual_children(ctr)
    tag_id = tag.get("id")

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "30", "loopValue": "loop", "name": "gag_tag_idle", "id": ids.next()})
    add_double_track(a_idle, tag_id, 18, [(0, 0.0, "hold", None)], ids)

    # Active (shocked / deadlock / loseWince): flips out swinging wildly on crimson string!
    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "gag_tag_swing", "id": ids.next()})
    add_double_track(a_act, tag_id, 18, [(0, 0.98, "hold", None)], ids)
    add_double_track(a_act, tag_id, 15, [(0, -0.15, "cubic", (0.2, 0, 0.4, 1)), (12, 0.48, "cubic", (0.2, 0, 0.4, 1)), (24, -0.44, "cubic", (0.2, 0, 0.4, 1)), (36, 0.36, "cubic", (0.2, 0, 0.4, 1)), (48, -0.15, "linear", None)], ids)

    # Alt (smug): cheeky subtle peek swing!
    a_alt = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "60", "loopValue": "loop", "name": "gag_tag_peek", "id": ids.next()})
    add_double_track(a_alt, tag_id, 18, [(0, 0.94, "hold", None)], ids)
    add_double_track(a_alt, tag_id, 15, [(0, 0.0, "cubic", (0.3, 0, 0.5, 1)), (15, 0.22, "cubic", (0.3, 0, 0.5, 1)), (45, -0.18, "cubic", (0.3, 0, 0.5, 1)), (60, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "gag_tag_rm_static", "id": ids.next()})
    add_double_track(a_rm, tag_id, 18, [(0, 0.0, "hold", None)], ids)

    wire_bidirectional_fx_sm(
        ab, sm_id, "BossGagPriceTagFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=a_alt.get("id"), anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("shocked", "deadlock"),
        alt_poses=("smug",),
        active_triggers=("loseWince", "convictionClash"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


def apply_v14_boss_gags(
    *,
    root: ET.Element,
    candidate_ab: ET.Element,
    face_vm: ET.Element,
    face_inst: ET.Element,
    cand_vm: ET.Element,
    pose_value_ids: dict[str, str],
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

    # Build all 8 disjoint Boss signature combustion sub-rigs
    t_ab, t_sm = _build_teacup_gag(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    g_ab, g_sm = _build_gavel_sparks_gag(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    w_ab, w_sm = _build_wax_glare_gag(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    s_ab, s_sm = _build_sideburn_gag(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    c_ab, c_sm = _build_clip_bowtie_gag(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    b_ab, b_sm = _build_butter_crock_gag(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    f_ab, f_sm = _build_gin_fob_gag(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    p_ab, p_sm = _build_price_tag_gag(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)

    # Mount each gag on its exclusive Party Boss slot (100% disjoint across all 8 Bosses,
    # calibrated cleanly ABOVE podium_caucus_desk.webp and INSIDE .bossBust & .bossPortrait!)
    mount_nested_front(find_by_name(candidate_ab, "Node", "NeckFront_octopus_ruff"), "BossGagTeacupFX", t_ab, t_sm, face_bind_path, ids, x=-102.0, y=-62.0, w=180.0, h=180.0, scale=1.24)
    mount_nested_front(find_by_name(candidate_ab, "Node", "Lapel_gilded_gavel"), "BossGagGavelSparksFX", g_ab, g_sm, face_bind_path, ids, x=-255.0, y=-145.0, w=180.0, h=180.0, scale=1.72)
    mount_nested_front(find_by_name(candidate_ab, "Node", "Hat_homburg"), "BossGagWaxGlareFX", w_ab, w_sm, face_bind_path, ids, x=0.0, y=12.0, w=240.0, h=180.0, scale=1.08)
    mount_nested_front(find_by_name(candidate_ab, "Node", "V8EarL_boar_ears"), "BossGagSideburnFX", s_ab, s_sm, face_bind_path, ids, x=-14.0, y=28.0, w=140.0, h=180.0, scale=1.18)
    mount_nested_front(find_by_name(candidate_ab, "Node", "NeckFront_vulture_ruff"), "BossGagClipBowTieFX", c_ab, c_sm, face_bind_path, ids, x=-12.0, y=14.0, w=180.0, h=140.0, scale=1.22)
    mount_nested_front(find_by_name(candidate_ab, "Node", "Hat_straw_boater"), "BossGagButterCrockFX", b_ab, b_sm, face_bind_path, ids, x=-62.0, y=42.0, w=180.0, h=160.0, scale=1.15)
    mount_nested_front(find_by_name(candidate_ab, "Node", "Lapel_brass_monocle_fob"), "BossGagGinFobFX", f_ab, f_sm, face_bind_path, ids, x=-330.0, y=-195.0, w=180.0, h=180.0, scale=2.15)
    mount_nested_front(find_by_name(candidate_ab, "Node", "NeckFront_velvet_bow"), "BossGagPriceTagFX", p_ab, p_sm, face_bind_path, ids, x=-108.0, y=-54.0, w=160.0, h=180.0, scale=1.24)

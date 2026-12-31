#!/usr/bin/env python3
"""v10 Wave 1 — Living Marionette Compiler Module.

Adds zero-wire-change production upgrades to `candidate.riv` (strictly §5, zero new item IDs):
  1. 5 ViewModel-bound Nested Animated Sub-Rigs (`isComponent="true"`, bound to `LooneyFaceVM`):
       - `BirdcageFXComponent`   (animates `Hat_surreal_birdcage` canary wings + cut-paper musical notes)
       - `TopHatSteamFXComponent`(animates `Hat_top_hat` brass pressure gauge + deadlock/clash steam & whistle)
       - `PressCardFXComponent`  (animates `Hat_press_fedora` tucked PRESS card flutter & editorial glint)
       - `CarnationSquirtFXComponent` (animates `Lapel_carnation` cheeky smug/win water squirt + droplets)
       - `BullhornFXComponent`   (animates `V8Nose_gramophone_horn` acoustic shock-rings + propaganda scraps)
     plus upgraded hollow smoke-ring puffs on `Mouth_cigar_smirk`.
  2. Circular paper-marionette shoulder-socket overlap tabs (`R_Shoulder` / `L_Shoulder`, harmonized
     with `OutfitHarmonizeLayer` + `outfitTint`), subtle `TorsoPivot` breath swell, and lagged
     `SecondaryFollowThroughLayer` for coat-tails, hat plumes & presidential sash.
  3. Authored polygon Material-Protected `SlotTint` cutouts for all 4 outfits (`morning_coat`,
     `opera_tux`, `velvet_cape`, `brass_vest`) and `press_fedora` so cream waistcoats, starched
     shirtfronts, cravats, gold buttons & the PRESS card stay crisp archival paper under any custom dye!
  4. Strict `0.0000%` Reduce Motion compliance across every nested sub-rig and secondary layer.
"""

from __future__ import annotations

import xml.etree.ElementTree as ET

from compile_vector_face_v9 import (
    make_brass_brad,
    make_ellipse_shape,
    make_poly_shape,
    make_rect_shape,
)

# Archival 1920s Front-Page Broadsheet palette
PAPER_RIM = "FFFAF5E8"
PAPER_CREAM = "FFF4ECE0"
INK = "FF1E1813"
INK_SOFT = "FF3A312A"
BRASS = "FFCFA042"
BRASS_DARK = "FF8E6622"
BRASS_HI = "FFEBD084"
CRIMSON = "FFB8332A"
WATER_LIGHT = "FFD9EEF4"
WATER_MID = "FF82B8CC"
CANARY = "FFE6BC46"
CANARY_WING = "FFD49E2A"
STEAM_FILL = "FFF3ECE0"
CHARCOAL = "FF35312D"
CHARCOAL_HI = "FF4D4742"


def _reverse_visual_children(node: ET.Element) -> None:
    """Rive RML renders child index 0 in front and last child behind; reverse back->front authoring order."""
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


def _make_component_artboard(
    root: ET.Element,
    name: str,
    width: int,
    height: int,
    stage_x: int,
    stage_y: int,
    face_vm_id: str,
    face_inst_id: str,
    ids,
) -> tuple[ET.Element, str, str, ET.Element]:
    ab_id = ids.next()
    sm_id = ids.next()
    style_id = ids.next()
    ab = ET.SubElement(
        root,
        "Artboard",
        {
            "defaultStateMachineId": sm_id,
            "viewModelId": face_vm_id,
            "viewModelInstanceId": face_inst_id,
            "styleId": style_id,
            "isComponent": "true",
            "x": str(stage_x),
            "y": str(stage_y),
            "clip": "false",
            "width": str(width),
            "height": str(height),
            "name": name,
            "id": ab_id,
        },
    )
    ET.SubElement(ab, "LayoutComponentStyle", {"name": f"{name}Style", "id": style_id})
    ctr = ET.SubElement(
        ab,
        "Node",
        {"x": f"{width / 2.0:.1f}", "y": f"{height / 2.0:.1f}", "name": "Center", "id": ids.next()},
    )
    ET.SubElement(root, "ComponentAsset", {"artboardId": ab_id, "name": f"{name}Component", "id": ids.next()})
    return ab, ab_id, sm_id, ctr


def _wire_fx_sm(
    ab: ET.Element,
    sm_id: str,
    sm_name: str,
    fvm_id: str,
    vm_props: dict[str, str],
    pose_vals: dict[str, str],
    *,
    anim_idle_id: str,
    anim_active_id: str,
    anim_alt_id: str | None,
    anim_rm_id: str,
    active_poses: tuple[str, ...],
    alt_poses: tuple[str, ...] = (),
    active_triggers: tuple[str, ...] = (),
    ids,
    make_transition,
    make_vm_cond,
) -> None:
    """Wires a clean 3-or-4-state SM driven directly by `LooneyFaceVM` (`pose`, `reduceMotion`, triggers)."""
    pose_p = vm_props["pose"]
    rm_p = vm_props["reduceMotion"]
    sm = ET.SubElement(ab, "StateMachine", {"name": sm_name, "id": sm_id})
    layer = ET.SubElement(sm, "StateMachineLayer", {"name": "FXLayer", "id": ids.next()})
    entry = ET.SubElement(layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    any_st = ET.SubElement(layer, "AnyState", {"x": "0", "y": "-160", "id": ids.next()})
    ET.SubElement(layer, "ExitState", {"x": "680", "y": "-160", "id": ids.next()})

    st_idle = ET.SubElement(layer, "AnimationState", {"x": "180", "y": "0", "animationId": anim_idle_id, "id": ids.next()})
    st_act = ET.SubElement(layer, "AnimationState", {"x": "380", "y": "0", "animationId": anim_active_id, "id": ids.next()})
    st_rm = ET.SubElement(layer, "AnimationState", {"x": "280", "y": "160", "animationId": anim_rm_id, "id": ids.next()})
    st_alt = None
    if anim_alt_id is not None:
        st_alt = ET.SubElement(layer, "AnimationState", {"x": "560", "y": "0", "animationId": anim_alt_id, "id": ids.next()})

    make_transition(entry, st_idle.get("id"), ids, duration=0)

    # Reduce Motion always wins with instant 0ms transition to static 1-frame pose!
    t_rm = make_transition(any_st, st_rm.get("id"), ids, duration=0)
    make_vm_cond(t_rm, f"{fvm_id}-{rm_p}", ids, bool_val=True)

    all_poses = ("idle", "speaking", "smug", "shocked", "victorious", "defeated", "deadlock", "dancing")
    for p in all_poses:
        if p in active_poses:
            target = st_act.get("id")
        elif st_alt is not None and p in alt_poses:
            target = st_alt.get("id")
        else:
            target = st_idle.get("id")
        tr = make_transition(any_st, target, ids, duration=0)
        make_vm_cond(tr, f"{fvm_id}-{rm_p}", ids, bool_val=False)
        make_vm_cond(tr, f"{fvm_id}-{pose_p}", ids, enum_val_id=pose_vals[p])

    for trig in active_triggers:
        if trig in vm_props:
            tr_t = make_transition(any_st, st_act.get("id"), ids, duration=0)
            make_vm_cond(tr_t, f"{fvm_id}-{rm_p}", ids, bool_val=False)
            make_vm_cond(tr_t, f"{fvm_id}-{vm_props[trig]}", ids, is_trigger=True)


# ---------------------------------------------------------------------------
# 1. BirdcageFXComponent (animates existing Hat_surreal_birdcage)
# ---------------------------------------------------------------------------
def _build_birdcage_fx(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    ab, ab_id, sm_id, ctr = _make_component_artboard(root, "BirdcageFX", 200, 200, 1850, 0, fvm_id, finst_id, ids)

    # Flapping canary body & wings centered at (0, 0) matching canary inside pass1_surreal_birdcage.webp
    bird = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "0.0", "rotation": "0.0", "name": "CanaryRoot", "id": ids.next()})
    # Back wing
    wing_b = ET.SubElement(bird, "Node", {"x": "4.0", "y": "-4.0", "rotation": "-0.15", "name": "WingBack", "id": ids.next()})
    make_poly_shape(wing_b, "WingBRim", [(0, 0), (14, -18), (26, -12), (20, 4), (4, 6)], ids, fill=PAPER_RIM)
    make_poly_shape(wing_b, "WingBFill", [(2, 0), (14, -15), (23, -10), (18, 2), (4, 4)], ids, fill=CANARY_WING, stroke=INK, stroke_w=1.7)
    # Canary body silhouette (subtle overlay seamlessly enhancing painted canary with animated bob!)
    make_ellipse_shape(bird, "BodyRim", 30, 24, ids, x=0, y=4, fill=PAPER_RIM)
    make_ellipse_shape(bird, "Body", 25, 19, ids, x=0, y=4, fill=CANARY, stroke=INK, stroke_w=1.8)
    # Head + beak
    head = ET.SubElement(bird, "Node", {"x": "-8.0", "y": "-7.0", "rotation": "0.0", "name": "CanaryHead", "id": ids.next()})
    make_ellipse_shape(head, "HeadRim", 21, 20, ids, fill=PAPER_RIM)
    make_ellipse_shape(head, "HeadFill", 16, 15, ids, fill=CANARY, stroke=INK, stroke_w=1.7)
    make_poly_shape(head, "Beak", [(-8, -2), (-17, 1), (-8, 4)], ids, fill=BRASS_DARK, stroke=INK, stroke_w=1.4)
    make_ellipse_shape(head, "Eye", 3.6, 3.6, ids, x=-3.5, y=-2.0, fill=INK)
    # Front flapping wing
    wing_f = ET.SubElement(bird, "Node", {"x": "2.0", "y": "0.0", "rotation": "0.10", "name": "WingFront", "id": ids.next()})
    make_poly_shape(wing_f, "WingFRim", [(-2, 0), (12, -20), (26, -12), (20, 6), (2, 7)], ids, fill=PAPER_RIM)
    make_poly_shape(wing_f, "WingFFill", [(0, 0), (12, -16), (22, -10), (17, 4), (2, 5)], ids, fill=CANARY, stroke=INK, stroke_w=1.8)
    make_poly_shape(wing_f, "WingFeather", [(6, -6), (17, -7)], ids, closed=False, stroke=INK_SOFT, stroke_w=1.1)

    # 3 thin vertical foreground brass cage wires so bird reads authentically INSIDE the cage!
    for idx_w, wx in enumerate((-18.0, 2.0, 22.0)):
        make_poly_shape(ctr, f"CageBar_{idx_w}", [(wx, -36), (wx + (wx * 0.08), 32)], ids, closed=False, stroke=BRASS_DARK, stroke_w=1.9)

    # 3 floating cut-paper musical notes outside the brass dome!
    note_ids: list[str] = []
    for idx_n, (nx, ny) in enumerate(((-58.0, -24.0), (54.0, -34.0), (-44.0, -56.0))):
        nd = ET.SubElement(ctr, "Node", {"x": f"{nx:.1f}", "y": f"{ny:.1f}", "scaleX": "0.6", "scaleY": "0.6", "opacity": "0.0", "name": f"MusicNote_{idx_n}", "id": ids.next()})
        make_ellipse_shape(nd, f"NoteRim_{idx_n}", 24, 24, ids, x=2, y=-4, fill=PAPER_RIM, opacity=0.92)
        make_ellipse_shape(nd, f"NoteHead_{idx_n}", 11, 8, ids, x=-2, y=4, rotation=-0.35, fill=INK)
        make_poly_shape(nd, f"NoteStem_{idx_n}", [(3, 3), (3, -15), (12, -12)], ids, closed=False, stroke=INK, stroke_w=2.4)
        note_ids.append(nd.get("id"))  # type: ignore[arg-type]

    # 2 fluttering startled paper feathers (for shocked/deadlock)
    fth_ids: list[str] = []
    for idx_f, (fx, fy) in enumerate(((-44.0, -18.0), (42.0, -26.0))):
        fn = ET.SubElement(ctr, "Node", {"x": f"{fx:.1f}", "y": f"{fy:.1f}", "rotation": "0.0", "opacity": "0.0", "name": f"Feather_{idx_f}", "id": ids.next()})
        make_poly_shape(fn, f"FthRim_{idx_f}", [(-10, 0), (0, -6), (11, 0), (0, 6)], ids, fill=PAPER_RIM)
        make_poly_shape(fn, f"FthFill_{idx_f}", [(-8, 0), (0, -4), (9, 0), (0, 4)], ids, fill=CANARY, stroke=INK, stroke_w=1.3)
        fth_ids.append(fn.get("id"))  # type: ignore[arg-type]

    _reverse_visual_children(ctr)

    bird_id, head_id, wf_id, wb_id = bird.get("id"), head.get("id"), wing_f.get("id"), wing_b.get("id")
    # Idle: gentle breathing perch bob + occasional cheeky head tilt
    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "90", "loopValue": "loop", "name": "bird_idle", "id": ids.next()})
    add_double_track(a_idle, bird_id, 14, [(0, 0.0, "cubic", (0.3, 0, 0.5, 1)), (45, -2.5, "cubic", (0.3, 0, 0.5, 1)), (90, 0.0, "linear", None)], ids)
    add_double_track(a_idle, head_id, 15, [(0, 0.0, "hold", None), (28, 0.0, "cubic", (0.2, 0, 0.4, 1)), (42, -0.22, "cubic", (0.2, 0, 0.4, 1)), (62, 0.16, "cubic", (0.2, 0, 0.4, 1)), (76, 0.0, "hold", None)], ids)
    add_double_track(a_idle, wf_id, 15, [(0, 0.28, "cubic", (0.3, 0, 0.5, 1)), (45, 0.16, "cubic", (0.3, 0, 0.5, 1)), (90, 0.28, "linear", None)], ids)
    add_double_track(a_idle, wb_id, 15, [(0, -0.10, "hold", None)], ids)
    for nid in note_ids + fth_ids:
        add_double_track(a_idle, nid, 18, [(0, 0.0, "hold", None)], ids)

    # Active (speaking / victorious / dancing / pollSweep): joyful rapid wing flap + floating musical notes!
    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "36", "loopValue": "loop", "name": "bird_singing", "id": ids.next()})
    add_double_track(a_act, bird_id, 14, [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (9, -8.5, "cubic", (0.2, 0, 0.4, 1)), (18, 1.0, "cubic", (0.2, 0, 0.4, 1)), (27, -7.5, "cubic", (0.2, 0, 0.4, 1)), (36, 0.0, "linear", None)], ids)
    add_double_track(a_act, wf_id, 15, [(0, 0.55, "linear", None), (6, -0.78, "linear", None), (12, 0.55, "linear", None), (18, -0.78, "linear", None), (24, 0.55, "linear", None), (30, -0.78, "linear", None), (36, 0.55, "linear", None)], ids)
    add_double_track(a_act, wb_id, 15, [(0, -0.45, "linear", None), (6, 0.65, "linear", None), (12, -0.45, "linear", None), (18, 0.65, "linear", None), (24, -0.45, "linear", None), (30, 0.65, "linear", None), (36, -0.45, "linear", None)], ids)
    add_double_track(a_act, head_id, 15, [(0, -0.20, "linear", None), (18, 0.14, "linear", None), (36, -0.20, "linear", None)], ids)
    for idx_n, nid in enumerate(note_ids):
        y0 = -16.0 - idx_n * 10.0
        add_double_track(a_act, nid, 14, [(0, y0, "cubic", (0.2, 0, 0.5, 1)), (36, y0 - 38.0, "linear", None)], ids)
        add_double_track(a_act, nid, 16, [(0, 0.65, "cubic", (0.2, 0, 0.4, 1)), (18, 1.05, "cubic", (0.3, 0, 0.6, 1)), (36, 0.72, "linear", None)], ids)
        add_double_track(a_act, nid, 17, [(0, 0.65, "cubic", (0.2, 0, 0.4, 1)), (18, 1.05, "cubic", (0.3, 0, 0.6, 1)), (36, 0.72, "linear", None)], ids)
        add_double_track(a_act, nid, 18, [(0, 0.0, "linear", None), (8, 0.96, "linear", None), (28, 0.85, "linear", None), (36, 0.0, "linear", None)], ids)
    for fid in fth_ids:
        add_double_track(a_act, fid, 18, [(0, 0.0, "hold", None)], ids)

    # Alt (shocked / deadlock): frantic startled hover + flying paper feathers!
    a_alt = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "24", "loopValue": "loop", "name": "bird_startled", "id": ids.next()})
    add_double_track(a_alt, bird_id, 14, [(0, -10.0, "linear", None), (6, -16.0, "linear", None), (12, -9.0, "linear", None), (18, -15.0, "linear", None), (24, -10.0, "linear", None)], ids)
    add_double_track(a_alt, wf_id, 15, [(0, -0.95, "linear", None), (6, 0.65, "linear", None), (12, -0.95, "linear", None), (18, 0.65, "linear", None), (24, -0.95, "linear", None)], ids)
    add_double_track(a_alt, wb_id, 15, [(0, 0.75, "linear", None), (6, -0.75, "linear", None), (12, 0.75, "linear", None), (18, -0.75, "linear", None), (24, 0.75, "linear", None)], ids)
    for nid in note_ids:
        add_double_track(a_alt, nid, 18, [(0, 0.0, "hold", None)], ids)
    for idx_f, fid in enumerate(fth_ids):
        y0 = -18.0 - idx_f * 8.0
        add_double_track(a_alt, fid, 14, [(0, y0, "linear", None), (24, y0 - 26.0, "linear", None)], ids)
        add_double_track(a_alt, fid, 15, [(0, -0.45, "linear", None), (12, 0.55, "linear", None), (24, -0.45, "linear", None)], ids)
        add_double_track(a_alt, fid, 18, [(0, 0.95, "linear", None), (20, 0.85, "linear", None), (24, 0.0, "linear", None)], ids)

    # Reduce Motion: crisp static spread-wing pose, 0.0000% drift!
    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "bird_rm_static", "id": ids.next()})
    add_double_track(a_rm, bird_id, 14, [(0, -2.0, "hold", None)], ids)
    add_double_track(a_rm, wf_id, 15, [(0, 0.12, "hold", None)], ids)
    add_double_track(a_rm, wb_id, 15, [(0, -0.12, "hold", None)], ids)
    add_double_track(a_rm, head_id, 15, [(0, -0.06, "hold", None)], ids)
    for nid in note_ids + fth_ids:
        add_double_track(a_rm, nid, 18, [(0, 0.0, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "BirdcageFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=a_alt.get("id"), anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "victorious", "dancing"),
        alt_poses=("shocked", "deadlock"),
        active_triggers=("winFlourish", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 2. TopHatSteamFXComponent (animates existing Hat_top_hat on deadlock/clash/shout)
# ---------------------------------------------------------------------------
def _build_tophat_steam_fx(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    ab, ab_id, sm_id, ctr = _make_component_artboard(root, "TopHatSteamFX", 240, 240, 2120, 0, fvm_id, finst_id, ids)

    # 3 staggered crosshatched Option A paper steam puffs above crown (y around -76..-135)
    steam_ids: list[str] = []
    for idx, (sx, sy, sw, sh) in enumerate(((-14.0, -76.0, 38.0, 30.0), (14.0, -82.0, 46.0, 34.0), (-26.0, -84.0, 32.0, 26.0))):
        sn = ET.SubElement(ctr, "Node", {"x": f"{sx:.1f}", "y": f"{sy:.1f}", "scaleX": "0.3", "scaleY": "0.3", "opacity": "0.0", "name": f"TopSteam_{idx}", "id": ids.next()})
        make_ellipse_shape(sn, f"SRim_{idx}", sw + 7, sh + 7, ids, fill=PAPER_RIM)
        make_ellipse_shape(sn, f"SFill_{idx}", sw, sh, ids, fill=STEAM_FILL, stroke=INK, stroke_w=1.9)
        make_ellipse_shape(sn, f"SLobe_{idx}", sw * 0.62, sh * 0.60, ids, x=sw * 0.24, y=-sh * 0.14, fill=STEAM_FILL, stroke=INK, stroke_w=1.6)
        make_poly_shape(sn, f"SHatch_{idx}", [(-sw * 0.22, sh * 0.10), (sw * 0.12, -sh * 0.12)], ids, closed=False, stroke=INK_SOFT, stroke_w=1.1)
        steam_ids.append(sn.get("id"))  # type: ignore[arg-type]

    # Miniature brass train whistle popping out of right crown during steam blast
    whistle = ET.SubElement(ctr, "Node", {"x": "28.0", "y": "-64.0", "rotation": "0.14", "opacity": "0.0", "name": "TopWhistle", "id": ids.next()})
    make_rect_shape(whistle, "WRim", 18, 44, ids, y=-14, radius=2, fill=PAPER_RIM)
    make_rect_shape(whistle, "WTube", 12, 38, ids, y=-14, radius=2, fill=BRASS, stroke=INK, stroke_w=1.8)
    make_poly_shape(whistle, "WCap", [(-8, -33), (0, -44), (8, -33)], ids, fill=BRASS_HI, stroke=INK, stroke_w=1.8)
    make_rect_shape(whistle, "WSlot", 5, 8, ids, x=2, y=-24, fill=INK)
    whistle_id = whistle.get("id")

    # Subtle hinged top silk cap lifting on left brass split-pin during deadlock/clash
    lid = ET.SubElement(ctr, "Node", {"x": "-48.0", "y": "-72.0", "rotation": "0.0", "opacity": "0.0", "name": "TopLid", "id": ids.next()})
    make_ellipse_shape(lid, "LidRim", 106, 20, ids, x=52, y=0, fill=PAPER_RIM)
    make_ellipse_shape(lid, "LidFill", 98, 14, ids, x=52, y=0, fill=CHARCOAL_HI, stroke=INK, stroke_w=2.0)
    make_brass_brad(lid, "TopLidBrad", ids, diameter=8.5, x=0.0, y=0.0)
    lid_id = lid.get("id")

    # Riveted miniature brass pressure gauge on lower-right crown wall (visible always, subtle!)
    gauge = ET.SubElement(ctr, "Node", {"x": "34.0", "y": "-12.0", "name": "TopGauge", "id": ids.next()})
    make_ellipse_shape(gauge, "GRim", 25, 25, ids, fill=PAPER_RIM)
    make_ellipse_shape(gauge, "GBrass", 21, 21, ids, fill=BRASS, stroke=INK, stroke_w=1.6)
    make_ellipse_shape(gauge, "GFace", 14, 14, ids, fill=PAPER_CREAM, stroke=INK, stroke_w=1.1)
    needle = ET.SubElement(gauge, "Node", {"x": "0.0", "y": "0.0", "rotation": "-0.85", "name": "TopNeedle", "id": ids.next()})
    make_poly_shape(needle, "NPtr", [(-1.4, 2), (0, -6.5), (1.4, 2)], ids, fill=CRIMSON)
    make_ellipse_shape(gauge, "NPin", 3.6, 3.6, ids, fill=INK)
    needle_id = needle.get("id")

    _reverse_visual_children(ctr)

    # Idle: sleek classic top hat with tiny ticking pressure needle (lid & steam hidden)
    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "90", "loopValue": "loop", "name": "tophat_idle", "id": ids.next()})
    add_double_track(a_idle, needle_id, 15, [(0, -0.95, "cubic", (0.3, 0, 0.5, 1)), (45, -0.55, "cubic", (0.3, 0, 0.5, 1)), (90, -0.95, "linear", None)], ids)
    add_double_track(a_idle, lid_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_idle, whistle_id, 18, [(0, 0.0, "hold", None)], ids)
    for sid in steam_ids:
        add_double_track(a_idle, sid, 18, [(0, 0.0, "hold", None)], ids)

    # Active (deadlock / convictionClash / shout): lid snaps open, brass whistle pops, steam billows!
    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "42", "loopValue": "loop", "name": "tophat_steam", "id": ids.next()})
    add_double_track(a_act, needle_id, 15, [(0, 0.85, "linear", None), (10, 1.55, "linear", None), (21, 1.05, "linear", None), (32, 1.58, "linear", None), (42, 0.85, "linear", None)], ids)
    add_double_track(a_act, lid_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_act, lid_id, 15, [(0, -0.18, "cubic", (0.15, 0, 0.25, 1)), (10, -0.92, "cubic", (0.2, 0, 0.4, 1)), (22, -0.70, "cubic", (0.2, 0, 0.4, 1)), (32, -0.96, "cubic", (0.2, 0, 0.4, 1)), (42, -0.18, "linear", None)], ids)
    add_double_track(a_act, whistle_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_act, whistle_id, 14, [(0, -56.0, "cubic", (0.15, 0, 0.25, 1)), (10, -78.0, "cubic", (0.2, 0, 0.4, 1)), (32, -74.0, "cubic", (0.2, 0, 0.4, 1)), (42, -56.0, "linear", None)], ids)
    for idx, sid in enumerate(steam_ids):
        x0 = -16.0 + idx * 14.0
        x1 = -44.0 + idx * 20.0
        add_double_track(a_act, sid, 13, [(0, x0, "linear", None), (42, x1, "linear", None)], ids)
        add_double_track(a_act, sid, 14, [(0, -76.0, "cubic", (0.2, 0, 0.5, 1)), (42, -138.0 - idx * 8.0, "linear", None)], ids)
        add_double_track(a_act, sid, 16, [(0, 0.35, "cubic", (0.2, 0, 0.4, 1)), (22, 1.12, "cubic", (0.3, 0, 0.6, 1)), (42, 0.62, "linear", None)], ids)
        add_double_track(a_act, sid, 17, [(0, 0.35, "cubic", (0.2, 0, 0.4, 1)), (22, 1.12, "cubic", (0.3, 0, 0.6, 1)), (42, 0.62, "linear", None)], ids)
        add_double_track(a_act, sid, 18, [(0, 0.0, "linear", None), (8, 0.95, "linear", None), (32, 0.80, "linear", None), (42, 0.0, "linear", None)], ids)

    # Reduce Motion: calm static needle, zero steam motion (0.0000% drift!)
    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "tophat_rm_static", "id": ids.next()})
    add_double_track(a_rm, needle_id, 15, [(0, -0.80, "hold", None)], ids)
    add_double_track(a_rm, lid_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, whistle_id, 18, [(0, 0.0, "hold", None)], ids)
    for sid in steam_ids:
        add_double_track(a_rm, sid, 18, [(0, 0.0, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "TopHatSteamFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("deadlock",),
        active_triggers=("convictionClash", "shout"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 3. PressCardFXComponent (animates tucked PRESS card flutter & sparkle on Hat_press_fedora)
# ---------------------------------------------------------------------------
def _build_press_card_fx(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    ab, ab_id, sm_id, ctr = _make_component_artboard(root, "PressCardFX", 160, 160, 2400, 0, fvm_id, finst_id, ids)

    # Pivoted parchment corner flutter + 2 vintage broadsheet 4-point glint stars!
    card = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "14.0", "rotation": "-0.16", "opacity": "0.0", "name": "PressFlutterCard", "id": ids.next()})
    make_poly_shape(card, "PCRim", [(-25, 2), (-27, -42), (19, -45), (21, 2)], ids, fill=PAPER_RIM)
    make_poly_shape(card, "PCBody", [(-22, 0), (-24, -38), (16, -41), (18, 0)], ids, fill="FFEDE3CE", stroke=INK, stroke_w=1.7)
    # Minimal engraved headline rule bars representing "PRESS" newsprint print
    make_rect_shape(card, "PCLine1", 28, 3.0, ids, x=-3, y=-28, fill=INK)
    make_rect_shape(card, "PCLine2", 22, 2.0, ids, x=-3, y=-20, fill=INK_SOFT)
    make_rect_shape(card, "PCLine3", 16, 1.8, ids, x=-5, y=-12, fill=CRIMSON)
    card_id = card.get("id")

    star_pts = [(0, -13), (3.2, -3.2), (13, 0), (3.2, 3.2), (0, 13), (-3.2, 3.2), (-13, 0), (-3.2, -3.2)]
    glint_ids: list[str] = []
    for idx_g, (gx, gy) in enumerate(((-28.0, -48.0), (16.0, -56.0))):
        gn = ET.SubElement(ctr, "Node", {"x": f"{gx:.1f}", "y": f"{gy:.1f}", "scaleX": "0.5", "scaleY": "0.5", "opacity": "0.0", "name": f"PressGlint_{idx_g}", "id": ids.next()})
        make_poly_shape(gn, f"GRim_{idx_g}", [(px * 1.25, py * 1.25) for px, py in star_pts], ids, fill=PAPER_RIM)
        make_poly_shape(gn, f"GFill_{idx_g}", star_pts, ids, fill=BRASS_HI, stroke=INK, stroke_w=1.4)
        glint_ids.append(gn.get("id"))  # type: ignore[arg-type]

    _reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "90", "loopValue": "loop", "name": "press_idle", "id": ids.next()})
    add_double_track(a_idle, card_id, 18, [(0, 0.0, "hold", None)], ids)
    for gid in glint_ids:
        add_double_track(a_idle, gid, 18, [(0, 0.0, "hold", None)], ids)

    # Active (speaking / smug / victorious / shocked): jaunty flapping press ticket + flashing scoop stars!
    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "press_flutter", "id": ids.next()})
    add_double_track(a_act, card_id, 18, [(0, 0.96, "hold", None)], ids)
    add_double_track(a_act, card_id, 15, [(0, -0.22, "cubic", (0.2, 0, 0.4, 1)), (12, -0.04, "cubic", (0.2, 0, 0.4, 1)), (24, -0.28, "cubic", (0.2, 0, 0.4, 1)), (36, -0.08, "cubic", (0.2, 0, 0.4, 1)), (48, -0.22, "linear", None)], ids)
    add_double_track(a_act, card_id, 14, [(0, 14.0, "cubic", (0.2, 0, 0.4, 1)), (12, 6.0, "cubic", (0.2, 0, 0.4, 1)), (24, 14.0, "cubic", (0.2, 0, 0.4, 1)), (36, 8.0, "cubic", (0.2, 0, 0.4, 1)), (48, 14.0, "linear", None)], ids)
    for idx_g, gid in enumerate(glint_ids):
        off = idx_g * 12
        add_double_track(a_act, gid, 16, [(0, 0.4, "cubic", (0.2, 0, 0.4, 1)), (16 + off // 2, 1.15, "cubic", (0.2, 0, 0.4, 1)), (48, 0.4, "linear", None)], ids)
        add_double_track(a_act, gid, 17, [(0, 0.4, "cubic", (0.2, 0, 0.4, 1)), (16 + off // 2, 1.15, "cubic", (0.2, 0, 0.4, 1)), (48, 0.4, "linear", None)], ids)
        add_double_track(a_act, gid, 18, [(0, 0.0, "linear", None), (10, 0.96, "linear", None), (34, 0.85, "linear", None), (48, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "press_rm_static", "id": ids.next()})
    add_double_track(a_rm, card_id, 18, [(0, 0.0, "hold", None)], ids)
    for gid in glint_ids:
        add_double_track(a_rm, gid, 18, [(0, 0.0, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "PressCardFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "smug", "victorious", "shocked"),
        active_triggers=("flipFlopWince", "authenticMirror", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 4. CarnationSquirtFXComponent (animates existing Lapel_carnation on smug/win!)
# ---------------------------------------------------------------------------
def _build_carnation_squirt_fx(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    ab, ab_id, sm_id, ctr = _make_component_artboard(root, "CarnationSquirtFX", 260, 220, 2600, 0, fvm_id, finst_id, ids)

    # Curved graceful parabolic cutout water jet shooting forward (-x in unmirrored Rive -> forward right in mirrored Wardrobe!)
    jet = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "0.0", "scaleX": "0.15", "scaleY": "0.35", "opacity": "0.0", "name": "WaterJet", "id": ids.next()})
    make_poly_shape(
        jet, "JetRim",
        [
            (0, -4), (-18, -18), (-42, -29), (-68, -32), (-94, -24), (-116, -6),
            (-104, 5), (-86, -11), (-64, -18), (-40, -16), (-18, -8), (0, 4),
        ],
        ids, fill=PAPER_RIM,
    )
    make_poly_shape(
        jet, "JetFill",
        [
            (-2, -2), (-18, -15), (-42, -25), (-68, -28), (-92, -21), (-111, -5),
            (-102, 2), (-86, -13), (-64, -20), (-40, -18), (-18, -10), (-2, 2),
        ],
        ids, fill=WATER_LIGHT, stroke=INK, stroke_w=1.7,
    )
    make_poly_shape(jet, "JetStreak", [(-14, -11), (-44, -22), (-74, -22), (-98, -10)], ids, closed=False, stroke=WATER_MID, stroke_w=2.1)
    jet_id = jet.get("id")

    # 4 staggered comic water droplets spraying outward
    drop_ids: list[str] = []
    for idx_d, (dx, dy, dr) in enumerate(((-96.0, -28.0, 7.5), (-118.0, -8.0, 8.5), (-110.0, 14.0, 7.0), (-82.0, -38.0, 6.2))):
        dn = ET.SubElement(ctr, "Node", {"x": f"{dx:.1f}", "y": f"{dy:.1f}", "scaleX": "0.4", "scaleY": "0.4", "opacity": "0.0", "name": f"WaterDrop_{idx_d}", "id": ids.next()})
        make_ellipse_shape(dn, f"DRim_{idx_d}", dr * 2.5, dr * 1.9, ids, fill=PAPER_RIM)
        make_ellipse_shape(dn, f"DFill_{idx_d}", dr * 1.9, dr * 1.3, ids, fill=WATER_LIGHT, stroke=INK, stroke_w=1.5)
        drop_ids.append(dn.get("id"))  # type: ignore[arg-type]

    # Tiny antique brass center squirt eyelet pinned onto carnation center
    make_ellipse_shape(ctr, "NozzleBrass", 11.0, 11.0, ids, fill=BRASS, stroke=INK, stroke_w=1.5)
    make_ellipse_shape(ctr, "NozzleHole", 4.5, 4.5, ids, fill=INK)

    _reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "30", "loopValue": "loop", "name": "carnation_idle", "id": ids.next()})
    add_double_track(a_idle, jet_id, 18, [(0, 0.0, "hold", None)], ids)
    for did in drop_ids:
        add_double_track(a_idle, did, 18, [(0, 0.0, "hold", None)], ids)

    # Active (smug / victorious / winFlourish / authenticMirror): cheeky water squirt burst!
    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "54", "loopValue": "loop", "name": "carnation_squirt", "id": ids.next()})
    add_double_track(a_act, jet_id, 16, [(0, 0.12, "cubic", (0.12, 0, 0.25, 1)), (12, 1.04, "cubic", (0.2, 0, 0.4, 1)), (30, 0.96, "cubic", (0.3, 0, 0.6, 1)), (42, 0.18, "hold", None), (54, 0.12, "hold", None)], ids)
    add_double_track(a_act, jet_id, 17, [(0, 0.30, "cubic", (0.12, 0, 0.25, 1)), (12, 1.04, "cubic", (0.2, 0, 0.4, 1)), (30, 0.92, "cubic", (0.3, 0, 0.6, 1)), (42, 0.25, "hold", None), (54, 0.30, "hold", None)], ids)
    add_double_track(a_act, jet_id, 18, [(0, 0.0, "linear", None), (4, 0.96, "hold", None), (28, 0.92, "linear", None), (40, 0.0, "hold", None), (54, 0.0, "hold", None)], ids)
    for idx_d, did in enumerate(drop_ids):
        x0 = -76.0 - idx_d * 8.0
        y0 = -22.0 + idx_d * 6.0
        add_double_track(a_act, did, 13, [(0, x0, "linear", None), (10, x0, "cubic", (0.2, 0, 0.5, 1)), (40, x0 - 44.0, "linear", None), (54, x0, "hold", None)], ids)
        add_double_track(a_act, did, 14, [(0, y0, "linear", None), (10, y0, "cubic", (0.2, 0, 0.5, 1)), (40, y0 + 26.0, "linear", None), (54, y0, "hold", None)], ids)
        add_double_track(a_act, did, 16, [(0, 0.4, "linear", None), (16, 1.08, "linear", None), (40, 0.55, "linear", None)], ids)
        add_double_track(a_act, did, 17, [(0, 0.4, "linear", None), (16, 1.08, "linear", None), (40, 0.55, "linear", None)], ids)
        add_double_track(a_act, did, 18, [(0, 0.0, "hold", None), (10, 0.96, "linear", None), (34, 0.80, "linear", None), (44, 0.0, "hold", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "carnation_rm_static", "id": ids.next()})
    add_double_track(a_rm, jet_id, 18, [(0, 0.0, "hold", None)], ids)
    for did in drop_ids:
        add_double_track(a_rm, did, 18, [(0, 0.0, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "CarnationSquirtFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("smug", "victorious"),
        active_triggers=("winFlourish", "authenticMirror", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 5. BullhornFXComponent (animates existing V8Nose_gramophone_horn on speaking/deadlock/shout!)
# ---------------------------------------------------------------------------
def _build_bullhorn_fx(root, fvm_id, finst_id, vm_props, pose_vals, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    ab, ab_id, sm_id, ctr = _make_component_artboard(root, "BullhornFX", 240, 220, 2900, 0, fvm_id, finst_id, ids)

    # 2 expanding comic acoustic sound-wave arcs blasting out forward (-x)
    wave_ids: list[str] = []
    for idx_w, r in enumerate((26.0, 42.0)):
        wn = ET.SubElement(ctr, "Node", {"x": f"{-12.0 - idx_w * 14.0:.1f}", "y": "0.0", "scaleX": "0.5", "scaleY": "0.5", "opacity": "0.0", "name": f"SoundArc_{idx_w}", "id": ids.next()})
        make_poly_shape(wn, f"WArcRim_{idx_w}", [(8, -r), (-8, -r * 0.52), (-12, 0), (-8, r * 0.52), (8, r)], ids, closed=False, stroke=PAPER_RIM, stroke_w=5.2)
        make_poly_shape(wn, f"WArc_{idx_w}", [(8, -r), (-8, -r * 0.52), (-12, 0), (-8, r * 0.52), (8, r)], ids, closed=False, stroke=INK, stroke_w=2.4)
        wave_ids.append(wn.get("id"))  # type: ignore[arg-type]

    # Cutout crimson exclamation bang (!) + mini flying broadsheet propaganda leaflet!
    bang = ET.SubElement(ctr, "Node", {"x": "-48.0", "y": "-26.0", "rotation": "-0.26", "opacity": "0.0", "name": "HornBang", "id": ids.next()})
    make_poly_shape(bang, "BangRim", [(-6, -22), (7, -22), (4, 2), (-4, 2)], ids, fill=PAPER_RIM)
    make_poly_shape(bang, "BangBar", [(-4, -19), (5, -19), (2.5, 0), (-2.5, 0)], ids, fill=CRIMSON, stroke=INK, stroke_w=1.6)
    make_ellipse_shape(bang, "BangDotRim", 12, 12, ids, y=10, fill=PAPER_RIM)
    make_ellipse_shape(bang, "BangDot", 8, 8, ids, y=10, fill=CRIMSON, stroke=INK, stroke_w=1.5)
    bang_id = bang.get("id")

    flyer = ET.SubElement(ctr, "Node", {"x": "-46.0", "y": "20.0", "rotation": "0.22", "opacity": "0.0", "name": "HornLeaflet", "id": ids.next()})
    make_rect_shape(flyer, "FlyRim", 28, 22, ids, radius=1, fill=PAPER_RIM)
    make_rect_shape(flyer, "FlyBody", 22, 16, ids, fill=PAPER_CREAM, stroke=INK, stroke_w=1.5)
    make_rect_shape(flyer, "FlyH", 15, 2.5, ids, y=-3.5, fill=INK)
    make_rect_shape(flyer, "FlyB", 13, 1.8, ids, y=2.5, fill=INK_SOFT)
    flyer_id = flyer.get("id")

    _reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "30", "loopValue": "loop", "name": "bullhorn_idle", "id": ids.next()})
    for obj in wave_ids + [bang_id, flyer_id]:
        add_double_track(a_idle, obj, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "36", "loopValue": "loop", "name": "bullhorn_blast", "id": ids.next()})
    for idx_w, wid in enumerate(wave_ids):
        x0 = -10.0 - idx_w * 10.0
        add_double_track(a_act, wid, 13, [(0, x0, "linear", None), (36, x0 - 42.0, "linear", None)], ids)
        add_double_track(a_act, wid, 16, [(0, 0.45, "cubic", (0.2, 0, 0.4, 1)), (24, 1.18, "linear", None), (36, 1.32, "linear", None)], ids)
        add_double_track(a_act, wid, 17, [(0, 0.45, "cubic", (0.2, 0, 0.4, 1)), (24, 1.18, "linear", None), (36, 1.32, "linear", None)], ids)
        add_double_track(a_act, wid, 18, [(0, 0.0, "linear", None), (6, 0.96, "linear", None), (28, 0.72, "linear", None), (36, 0.0, "linear", None)], ids)
    add_double_track(a_act, bang_id, 13, [(0, -28.0, "cubic", (0.2, 0, 0.4, 1)), (36, -78.0, "linear", None)], ids)
    add_double_track(a_act, bang_id, 14, [(0, -14.0, "cubic", (0.2, 0, 0.4, 1)), (36, -42.0, "linear", None)], ids)
    add_double_track(a_act, bang_id, 18, [(0, 0.0, "linear", None), (6, 0.98, "linear", None), (28, 0.88, "linear", None), (36, 0.0, "linear", None)], ids)
    add_double_track(a_act, flyer_id, 13, [(0, -24.0, "cubic", (0.2, 0, 0.4, 1)), (36, -82.0, "linear", None)], ids)
    add_double_track(a_act, flyer_id, 14, [(0, 8.0, "cubic", (0.2, 0, 0.4, 1)), (36, 34.0, "linear", None)], ids)
    add_double_track(a_act, flyer_id, 15, [(0, -0.25, "linear", None), (36, 0.85, "linear", None)], ids)
    add_double_track(a_act, flyer_id, 18, [(0, 0.0, "linear", None), (8, 0.96, "linear", None), (30, 0.82, "linear", None), (36, 0.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "bullhorn_rm_static", "id": ids.next()})
    for obj in wave_ids + [bang_id, flyer_id]:
        add_double_track(a_rm, obj, 18, [(0, 0.0, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "BullhornFXSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "deadlock"),
        active_triggers=("shout", "convictionClash"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


# ---------------------------------------------------------------------------
# 6. Authored Polygon Material-Protected SlotTint Masks (4 Outfits + Press Fedora)
# ---------------------------------------------------------------------------
# Verified pixel-accurate against `v10_wave1_coords.png` (25px grid on centered sprites).
# Each outfit splits into crisp LEFT + RIGHT jacket-fabric polygons carving cleanly around
# the cream waistcoat, starched shirtfront, bow tie, gold buttons, cravat & cummerbund!
OUTFIT_MATERIAL_MASKS: dict[str, list[list[tuple[float, float]]]] = {
    "OutfitFront_morning_coat": [
        # Left green jacket lapel & shoulder panel (protects central waistcoat & bow tie!)
        [(-34, -124), (-66, -108), (-84, 34), (-68, 42), (-54, -44), (-44, -98)],
        # Right green jacket panel (protects waistcoat, gold watch chain & white pocket square!)
        [(38, -124), (82, -102), (82, -52), (62, 16), (10, 48), (0, 14), (6, -54), (28, -106)],
    ],
    "OutfitFront_opera_tux": [
        # Left navy tuxedo lapel & panel (protects white pleated shirt, waistcoat & cummerbund!)
        [(-32, -128), (-70, -108), (-66, 26), (-60, 56), (-48, 42), (-48, -32), (-40, -98)],
        # Right navy tuxedo panel
        [(16, -128), (66, -104), (68, -68), (44, 0), (48, 40), (16, 56), (18, 22), (-2, -16), (2, -56), (22, -100)],
    ],
    "OutfitFront_velvet_cape": [
        # Left velvet cape & coat panel (protects crisp white cravat & silver pin!)
        [(-38, -128), (-74, -106), (-84, 24), (-52, 58), (-42, 36), (-44, -52), (-34, -102)],
        # Right velvet coat & cape front
        [(18, -130), (70, -100), (82, 22), (36, 52), (0, 62), (-12, 46), (-24, -44), (14, -102)],
    ],
    "OutfitFront_brass_vest": [
        # Left brown cutaway coat panel (protects cream waistcoat, gold buttons & bow tie!)
        [(-40, -128), (-82, -106), (-86, 46), (-72, 52), (-58, 20), (-58, -56), (-46, -100)],
        # Right brown cutaway coat panel
        [(24, -128), (84, -100), (82, -48), (62, 34), (8, 60), (-4, 48), (-4, -36), (22, -98)],
    ],
}

# Notched felt crown + brim carving cleanly around the tucked parchment "PRESS" card!
PRESS_FEDORA_MATERIAL_MASK: list[tuple[float, float]] = [
    (-86, 12), (-108, 34), (-96, 68), (-30, 74), (44, 58),
    (106, 20), (106, -12), (74, -26), (62, -68), (14, -76),
    (-42, -74), (-68, -46), (-32, -44), (-20, 12),
]


V10_ARTBOARD_NAMES = {
    "BirdcageFX",
    "BirdcageFXComponent",
    "TopHatSteamFX",
    "TopHatSteamFXComponent",
    "PressCardFX",
    "PressCardFXComponent",
    "CarnationSquirtFX",
    "CarnationSquirtFXComponent",
    "BullhornFX",
    "BullhornFXComponent",
}

V10_MOUNT_NAMES = {
    "BirdcageFXMount",
    "TopHatSteamFXMount",
    "PressCardFXMount",
    "CarnationSquirtFXMount",
    "BullhornFXMount",
    "V10ShoulderSocketCap_Right",
    "V10ShoulderSocketCap_Left",
}


def strip_v10_blocks(root: ET.Element, candidate_ab: ET.Element, find_parent) -> None:
    """Cleanly removes all v10 Wave 1 generated elements before `find_max_id` for 100% idempotent double-compile."""
    for child in list(root):
        if child.tag in ("Artboard", "ComponentAsset") and child.get("name", "") in V10_ARTBOARD_NAMES:
            root.remove(child)
    for nd in [el for el in candidate_ab.iter("Node") if el.get("name", "") in V10_MOUNT_NAMES]:
        find_parent(candidate_ab, nd).remove(nd)
    for sh in [
        el
        for el in candidate_ab.iter("Shape")
        if el.get("name", "").startswith(("V10SmokeRingHole_", "SlotTint_outfit_MatMask_", "SlotTint_hat_MatMask_"))
    ]:
        find_parent(candidate_ab, sh).remove(sh)


def _replace_with_material_polygons(
    parent_node: ET.Element,
    old_shape_prefix: str,
    polygons: list[list[tuple[float, float]]],
    bind_path: str,
    opacity: str,
    ids,
) -> None:
    """Replaces a single flat silhouette SlotTint shape with authored material-protected cutout polygons."""
    old_shapes = [ch for ch in list(parent_node) if ch.tag == "Shape" and ch.get("name", "").startswith(old_shape_prefix)]
    if old_shapes:
        insert_idx = list(parent_node).index(old_shapes[0])
        for s in old_shapes:
            parent_node.remove(s)
    else:
        # On idempotent re-compile after strip_v10_blocks, insert directly before the <Image> sprite!
        imgs = [i for i, ch in enumerate(list(parent_node)) if ch.tag == "Image"]
        insert_idx = imgs[0] if imgs else len(list(parent_node))

    for idx_p, pts in enumerate(polygons):
        sh = ET.Element(
            "Shape",
            {
                "blendModeValue": "color",
                "opacity": opacity,
                "name": f"{old_shape_prefix}MatMask_{idx_p}",
                "id": ids.next(),
            },
        )
        pp = ET.SubElement(sh, "PointsPath", {"isClosed": "true", "isClockwise": "true", "name": f"P{idx_p}", "id": ids.next()})
        for px, py in pts:
            ET.SubElement(pp, "StraightVertex", {"x": f"{px:.1f}", "y": f"{py:.1f}", "id": ids.next()})
        fill = ET.SubElement(sh, "Fill", {"name": "Fill", "id": ids.next()})
        sc = ET.SubElement(fill, "SolidColor", {"colorValue": "00FFFFFF", "name": "C", "id": ids.next()})
        ET.SubElement(sc, "DataBindContext", {"sourcePathIds": bind_path, "propertyKey": "37", "id": ids.next()})
        parent_node.insert(insert_idx + idx_p, sh)


# ---------------------------------------------------------------------------
# Main Entry Point called at the end of `build_modular_rig.py`
# ---------------------------------------------------------------------------
def apply_v10_living_marionette(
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
    cand_outfit_tint_prop = find_by_name(cand_vm, "ViewModelPropertyColor", "outfitTint").get("id")
    cand_hat_tint_prop = find_by_name(cand_vm, "ViewModelPropertyColor", "hatTint").get("id")
    assert cand_face_prop and cand_outfit_tint_prop and cand_hat_tint_prop

    face_bind_path = f"{cand_vm_id}-{cand_face_prop}"
    outfit_tint_path = f"{cand_vm_id}-{cand_outfit_tint_prop}"
    hat_tint_path = f"{cand_vm_id}-{cand_hat_tint_prop}"

    vm_props = {ch.get("name"): ch.get("id") for ch in face_vm if ch.tag.startswith("ViewModelProperty") and ch.get("name") and ch.get("id")}

    # --- A. Build & Mount the 5 Nested Animated Wearable Sub-Rigs (Zero Wire Changes!) ---
    bird_ab, bird_sm = _build_birdcage_fx(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    steam_ab, steam_sm = _build_tophat_steam_fx(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    press_ab, press_sm = _build_press_card_fx(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    carn_ab, carn_sm = _build_carnation_squirt_fx(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    horn_ab, horn_sm = _build_bullhorn_fx(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)

    def mount_nested_front(parent_node: ET.Element, name: str, ab_id: str, sm_id: str, x: float, y: float, w: float, h: float, scale: float = 1.0) -> None:
        wrap = ET.Element("Node", {"x": f"{x:.1f}", "y": f"{y:.1f}", "scaleX": f"{scale:.3f}", "scaleY": f"{scale:.3f}", "name": f"{name}Mount", "id": ids.next()})
        na = ET.SubElement(
            wrap,
            "NestedArtboard",
            {"artboardId": ab_id, "dataBindPathIds": face_bind_path, "x": f"{-w / 2.0:.1f}", "y": f"{-h / 2.0:.1f}", "name": name, "id": ids.next()},
        )
        ET.SubElement(na, "NestedStateMachine", {"animationId": sm_id, "name": f"{name}Runner", "id": ids.next()})
        # Insert at index 0 so the animated gag draws cleanly IN FRONT of the wearable sprite!
        parent_node.insert(0, wrap)

    mount_nested_front(find_by_name(candidate_ab, "Node", "Hat_surreal_birdcage"), "BirdcageFX", bird_ab, bird_sm, x=14.0, y=-6.0, w=200.0, h=200.0, scale=0.80)
    mount_nested_front(find_by_name(candidate_ab, "Node", "Hat_top_hat"), "TopHatSteamFX", steam_ab, steam_sm, x=2.0, y=-2.0, w=240.0, h=240.0, scale=1.04)
    mount_nested_front(find_by_name(candidate_ab, "Node", "Hat_press_fedora"), "PressCardFX", press_ab, press_sm, x=-46.0, y=-2.0, w=160.0, h=160.0, scale=0.86)
    mount_nested_front(find_by_name(candidate_ab, "Node", "Lapel_carnation"), "CarnationSquirtFX", carn_ab, carn_sm, x=0.0, y=-4.0, w=260.0, h=220.0, scale=1.22)
    mount_nested_front(find_by_name(candidate_ab, "Node", "V8Nose_gramophone_horn"), "BullhornFX", horn_ab, horn_sm, x=-70.0, y=2.0, w=240.0, h=220.0, scale=1.08)

    # Upgrade existing `Mouth_cigar_smirk` puffs with crisp hollow archival O-smoke-ring cores!
    for idx_s in range(3):
        smk_nd = find_by_name(candidate_ab, "Node", f"V9Smoke_{idx_s}")
        r_inner = 5.4 + idx_s * 1.4
        hole = ET.Element("Shape", {"x": "0.0", "y": "0.0", "name": f"V10SmokeRingHole_{idx_s}", "id": ids.next()})
        ET.SubElement(hole, "Ellipse", {"width": f"{r_inner * 1.9:.1f}", "height": f"{r_inner * 1.15:.1f}", "originX": "0.5", "originY": "0.5", "name": "P", "id": ids.next()})
        st = ET.SubElement(hole, "Stroke", {"thickness": "1.2", "cap": "round", "join": "round", "name": "Stroke", "id": ids.next()})
        ET.SubElement(st, "SolidColor", {"colorValue": INK_SOFT, "name": "C", "id": ids.next()})
        smk_nd.insert(0, hole)

    # --- B. Circular Paper-Marionette Shoulder-Socket Overlap Tabs (Harmonized + Custom Outfit Tint!) ---
    outfit_cap_colors = {
        "morning_coat": "FF2B4E38",
        "opera_tux": "FF1B253A",
        "velvet_cape": "FF3D2442",
        "brass_vest": "FF5E4734",
    }
    cap_color_ids: list[str] = []
    for side_nm, offset_nm in (("Right", "RightArmOutfitOffset"), ("Left", "LeftArmOutfitOffset")):
        arm_off = find_by_name(candidate_ab, "Node", offset_nm)
        # Seamlessly rounded sleeve-head cap tucked behind the shoulder brad (no white ring slicing the lapel!)
        cap_nd = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": f"V10ShoulderSocketCap_{side_nm}", "id": ids.next()})
        tint_sh = ET.SubElement(cap_nd, "Shape", {"blendModeValue": "color", "opacity": "0.68", "name": f"V10CapTint_{side_nm}", "id": ids.next()})
        ET.SubElement(tint_sh, "Ellipse", {"width": "38.0", "height": "38.0", "originX": "0.5", "originY": "0.5", "name": "P", "id": ids.next()})
        t_fill = ET.SubElement(tint_sh, "Fill", {"name": "Fill", "id": ids.next()})
        t_sc = ET.SubElement(t_fill, "SolidColor", {"colorValue": "00FFFFFF", "name": "C", "id": ids.next()})
        ET.SubElement(t_sc, "DataBindContext", {"sourcePathIds": outfit_tint_path, "propertyKey": "37", "id": ids.next()})

        base_sh = ET.SubElement(cap_nd, "Shape", {"name": f"V10CapFabric_{side_nm}", "id": ids.next()})
        ET.SubElement(base_sh, "Ellipse", {"width": "38.0", "height": "38.0", "originX": "0.5", "originY": "0.5", "name": "P", "id": ids.next()})
        b_fill = ET.SubElement(base_sh, "Fill", {"name": "Fill", "id": ids.next()})
        b_sc = ET.SubElement(b_fill, "SolidColor", {"colorValue": outfit_cap_colors["morning_coat"], "name": "C", "id": ids.next()})
        cap_color_ids.append(b_sc.get("id"))  # type: ignore[arg-type]
        b_st = ET.SubElement(base_sh, "Stroke", {"thickness": "1.6", "cap": "round", "join": "round", "name": "Stroke", "id": ids.next()})
        ET.SubElement(b_st, "SolidColor", {"colorValue": INK, "name": "C", "id": ids.next()})

        # Insert directly AFTER V9BrassPinOverlay_* (index 1) so the brass shoulder brad sits IN FRONT of the cap,
        # and the cap bridges cleanly over the upper sleeve pivot with zero inner white halo cutting the lapel!
        arm_off.insert(1, cap_nd)

    # Wire the circular shoulder caps into the existing `outfit_harm_*` animations!
    for outfit_id, col_val in outfit_cap_colors.items():
        hanim = find_by_name(candidate_ab, "LinearAnimation", f"outfit_harm_{outfit_id}")
        for sc_id in cap_color_ids:
            ko = ET.SubElement(hanim, "KeyedObject", {"objectId": sc_id, "id": ids.next()})
            kp = ET.SubElement(ko, "KeyedProperty", {"propertyKey": "37", "id": ids.next()})
            ET.SubElement(kp, "KeyFrameColor", {"value": col_val, "frame": "0", "interpolationType": "hold", "id": ids.next()})

    # --- C. Torso Breath Swell + Secondary Coat-Tail / Plume / Sash Follow-Through Layer ---
    torso_pivot = find_by_name(candidate_ab, "Node", "TorsoPivot")
    torso_id = torso_pivot.get("id")
    tails_pivot = find_by_name(candidate_ab, "Node", "TorsoTailsBackPivot")
    tails_id = tails_pivot.get("id")
    plume_hat = find_by_name(candidate_ab, "Node", "Hat_opera_plume")
    fasc_hat = find_by_name(candidate_ab, "Node", "Hat_feather_fascinator")
    sash_lapel = find_by_name(candidate_ab, "Node", "Lapel_presidential_sash")
    assert torso_id and tails_id

    sm = candidate_ab.find("StateMachine")
    assert sm is not None
    sec_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "V10SecondaryPhysicsLayer", "id": ids.next()})
    sec_entry = ET.SubElement(sec_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    sec_any = ET.SubElement(sec_layer, "AnyState", {"x": "0", "y": "-160", "id": ids.next()})
    ET.SubElement(sec_layer, "ExitState", {"x": "760", "y": "-160", "id": ids.next()})

    def make_sec_anim(name: str, dur: int, loop: str, *, swell_x: float, swell_y: float, plume_amp: float, sash_amp: float, tail_amp: float, static: bool = False) -> ET.Element:
        a = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": str(dur), "loopValue": loop, "name": name, "id": ids.next()})
        if static:
            add_double_track(a, torso_id, 16, [(0, 1.0, "hold", None)], ids)
            add_double_track(a, torso_id, 17, [(0, 1.0, "hold", None)], ids)
            add_double_track(a, plume_hat.get("id"), 15, [(0, 0.0, "hold", None)], ids)
            add_double_track(a, fasc_hat.get("id"), 15, [(0, 0.02, "hold", None)], ids)
            add_double_track(a, sash_lapel.get("id"), 15, [(0, -0.06, "hold", None)], ids)
            return a
        half = dur // 2
        lag = min(dur - 4, max(6, dur // 7))
        lag2 = min(dur - 2, half + lag)
        # Organic breathing chest swell on TorsoPivot
        add_double_track(a, torso_id, 16, [(0, 1.0, "cubic", (0.3, 0, 0.5, 1)), (half, swell_x, "cubic", (0.3, 0, 0.5, 1)), (dur, 1.0, "linear", None)], ids)
        add_double_track(a, torso_id, 17, [(0, 1.0, "cubic", (0.3, 0, 0.5, 1)), (half, swell_y, "cubic", (0.3, 0, 0.5, 1)), (dur, 1.0, "linear", None)], ids)
        # Lagged secondary feather-plume & fascinator sway (offset by `lag` frames behind torso!)
        add_double_track(a, plume_hat.get("id"), 15, [(0, -plume_amp * 0.4, "cubic", (0.3, 0, 0.5, 1)), (lag, -plume_amp, "cubic", (0.3, 0, 0.5, 1)), (lag2, plume_amp, "cubic", (0.3, 0, 0.5, 1)), (dur, -plume_amp * 0.4, "linear", None)], ids)
        add_double_track(a, fasc_hat.get("id"), 15, [(0, 0.02 - plume_amp * 0.35, "cubic", (0.3, 0, 0.5, 1)), (lag, 0.02 - plume_amp * 0.85, "cubic", (0.3, 0, 0.5, 1)), (lag2, 0.02 + plume_amp * 0.85, "cubic", (0.3, 0, 0.5, 1)), (dur, 0.02 - plume_amp * 0.35, "linear", None)], ids)
        # Subtle sash pendulum follow-through
        add_double_track(a, sash_lapel.get("id"), 15, [(0, -0.06, "cubic", (0.3, 0, 0.5, 1)), (lag, -0.06 + sash_amp, "cubic", (0.3, 0, 0.5, 1)), (lag2, -0.06 - sash_amp, "cubic", (0.3, 0, 0.5, 1)), (dur, -0.06, "linear", None)], ids)
        # Subtle lagged coat-tail / cape scale-X billow (never conflicts with PoseLayer's TorsoTailsBackPivot rotation!)
        add_double_track(a, tails_id, 16, [(0, 1.0, "cubic", (0.3, 0, 0.5, 1)), (lag, 1.0 + tail_amp, "cubic", (0.3, 0, 0.5, 1)), (lag2, 1.0 - tail_amp * 0.55, "cubic", (0.3, 0, 0.5, 1)), (dur, 1.0, "linear", None)], ids)
        return a

    sec_idle = make_sec_anim("v10_sec_idle", 96, "loop", swell_x=1.015, swell_y=1.012, plume_amp=0.055, sash_amp=0.025, tail_amp=0.030)
    sec_energetic = make_sec_anim("v10_sec_energetic", 48, "loop", swell_x=1.024, swell_y=1.018, plume_amp=0.115, sash_amp=0.048, tail_amp=0.065)
    sec_rm = make_sec_anim("v10_sec_rm_static", 6, "oneShot", swell_x=1.0, swell_y=1.0, plume_amp=0.0, sash_amp=0.0, tail_amp=0.0, static=True)
    # Also reset TorsoTailsBackPivot scaleX=1.0 in RM static
    add_double_track(sec_rm, tails_id, 16, [(0, 1.0, "hold", None)], ids)

    st_s_idle = ET.SubElement(sec_layer, "AnimationState", {"x": "180", "y": "0", "animationId": sec_idle.get("id"), "id": ids.next()})
    st_s_ener = ET.SubElement(sec_layer, "AnimationState", {"x": "390", "y": "0", "animationId": sec_energetic.get("id"), "id": ids.next()})
    st_s_rm = ET.SubElement(sec_layer, "AnimationState", {"x": "280", "y": "160", "animationId": sec_rm.get("id"), "id": ids.next()})

    make_transition(sec_entry, st_s_idle.get("id"), ids, duration=0)
    tr_s_rm = make_transition(sec_any, st_s_rm.get("id"), ids, duration=0)
    make_vm_cond(tr_s_rm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)

    for p in ("idle", "smug", "defeated"):
        tr = make_transition(sec_any, st_s_idle.get("id"), ids, duration=80)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[p])
    for p in ("speaking", "shocked", "victorious", "deadlock", "dancing"):
        tr = make_transition(sec_any, st_s_ener.get("id"), ids, duration=60)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[p])

    # --- D. Authored Polygon Material-Protected SlotTint Cutout Masks ---
    for outfit_node_name, polygons in OUTFIT_MATERIAL_MASKS.items():
        outfit_nd = find_by_name(candidate_ab, "Node", outfit_node_name)
        _replace_with_material_polygons(outfit_nd, "SlotTint_outfit_", polygons, outfit_tint_path, "0.68", ids)

    press_hat_nd = find_by_name(candidate_ab, "Node", "Hat_press_fedora")
    _replace_with_material_polygons(press_hat_nd, "SlotTint_hat_", [PRESS_FEDORA_MATERIAL_MASK], hat_tint_path, "0.68", ids)

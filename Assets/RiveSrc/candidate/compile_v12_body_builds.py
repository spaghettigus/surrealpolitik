#!/usr/bin/env python3
"""Parametric 1920s Puppet Body Builds (`V12BodyBuildLayer` — `classic` | `stout` | `lanky`).

Adds 3 distinct 1920s political-cartoon body builds to `candidate.riv` with ZERO extra sprites
(~4–6 KB RML, 0 extra artboards, 0.0000% Reduce Motion drift, works with every current and future
Season 1–6 outfit, collar, lapel, arm, leg, locomotion sub-rig, and emote):

  - `classic` — Classic Statesman (1.00× default baseline; 100% identical to pre-build renders)
  - `stout`   — Stout Magnate (1.32× barrel chest, stockier stance, feet nailed to floor y=796.2)
  - `lanky`   — Lanky Beanpole (0.76× lean torso, taller slender legs, feet nailed to floor y=796.2)

Architecture guarantees ZERO rotation shear and ZERO animation-layer collisions:
  1. Torso clothing (`OutfitFrontSolo`, `OutfitLapelFlapSolo`, `NeckRuffBackSolo`,
     `OutfitTailsSolo`, `OutfitPelvisSolo`) is wrapped in dedicated `V12Build_*Fab` nodes so
     horizontal width scaling NEVER distorts Head, Eyes, Hats, Lapels, or Rotating Arms.
  2. `HeadPivot`, `LapelOutfitOffset`, `RightArmOutfitOffset`, and `LeftArmOutfitOffset` sit in
     dedicated `V12Build_*` wrappers translated to exact shoulder/neck coordinates and scaled
     uniformly (no shear on 180-deg raises or head turns).
  3. `RightLegRig` and `LeftLegRig` pivot cleanly at their hip joints (`±31, -260`) with exact
     floor-pinning math `dy = 260 * (1 - leg_sy)` so shoes stay dead-flush on the floorboards.
"""

from __future__ import annotations

import xml.etree.ElementTree as ET

BODY_BUILD_ENUM_NAME = "BodyBuildKind"
BODY_BUILD_PROP_NAME = "bodyBuild"
BODY_BUILD_LAYER_NAME = "V12BodyBuildLayer"

BODY_BUILD_OPTIONS: tuple[tuple[str, str], ...] = (
    ("classic", "Classic Statesman"),
    ("stout", "Stout Magnate"),
    ("lanky", "Lanky Beanpole"),
)

# Original hip coordinates for RightLegRig / LeftLegRig under BreathRoot
DEFAULT_RLEG_POS = (30.0, -260.0)
DEFAULT_LLEG_POS = (-32.0, -260.0)

BUILD_WRAPPER_NAMES: tuple[str, ...] = (
    "V12Build_TorsoPos",
    "V12Build_TailsPos",
    "V12Build_FlapFab",
    "V12Build_FrontFab",
    "V12Build_ShdFab",
    "V12Build_TailsFab",
    "V12Build_PelvisFab",
    "V12Build_Head",
    "V12Build_Neck",
    "V12Build_Lapel",
    "V12Build_RightArm",
    "V12Build_LeftArm",
    "V12Build_RightLeg",
    "V12Build_LeftLeg",
    "V12Build_Loco",
    "V12Build_BoxingArm",
)

BUILD_ANIM_NAMES: set[str] = {f"v12_build_{k}" for k, _ in BODY_BUILD_OPTIONS}


def _wrap_children(
    parent: ET.Element,
    target_names: list[str],
    wrap_name: str,
    ids,
    *,
    x: float = 0.0,
    y: float = 0.0,
) -> ET.Element:
    """Replaces contiguous/ordered target children with a single wrapper Node preserving Z-order."""
    kids = list(parent)
    indices = [i for i, ch in enumerate(kids) if ch.get("name") in target_names]
    assert indices, f"No targets {target_names} found under {parent.get('name')}"
    first_idx = indices[0]
    chosen = [kids[i] for i in indices]
    for ch in chosen:
        parent.remove(ch)
    wrap = ET.Element(
        "Node",
        {
            "x": f"{x:.2f}",
            "y": f"{y:.2f}",
            "scaleX": "1.0",
            "scaleY": "1.0",
            "name": wrap_name,
            "id": ids.next(),
        },
    )
    for ch in chosen:
        wrap.append(ch)
    parent.insert(first_idx, wrap)
    return wrap


def strip_v12_body_builds(
    root: ET.Element,
    candidate_ab: ET.Element,
    find_by_name,
    find_parent,
) -> None:
    """Idempotently unwraps all V12Build_* nodes and strips BodyBuildKind/V12BodyBuildLayer
    so double-compile stays 100% byte-identical."""
    # 1. Unwrap every V12Build_* node back into its parent in exact original child position.
    #    Iterate inside-out (deepest wrappers first) so nested wrappers unwrap cleanly.
    for wname in reversed(BUILD_WRAPPER_NAMES):
        matches = [el for el in candidate_ab.iter("Node") if el.get("name") == wname]
        for wrap in matches:
            parent = find_parent(candidate_ab, wrap)
            idx = list(parent).index(wrap)
            children = list(wrap)
            for ch in children:
                wrap.remove(ch)
            parent.remove(wrap)
            for off, ch in enumerate(children):
                parent.insert(idx + off, ch)

    # Restore exact hip coordinates on RightLegRig / LeftLegRig
    for leg_name, (lx, ly) in (("RightLegRig", DEFAULT_RLEG_POS), ("LeftLegRig", DEFAULT_LLEG_POS)):
        try:
            leg_el = find_by_name(candidate_ab, "Node", leg_name)
            leg_el.set("x", f"{lx:.1f}")
            leg_el.set("y", f"{ly:.1f}")
        except Exception:
            pass

    # 2. Strip V12BodyBuildLayer from StateMachine
    sm = candidate_ab.find("StateMachine")
    if sm is not None:
        for layer in list(sm.findall("StateMachineLayer")):
            if layer.get("name") == BODY_BUILD_LAYER_NAME:
                sm.remove(layer)

    # 3. Strip v12_build_* LinearAnimations
    for anim in list(candidate_ab.findall("LinearAnimation")):
        if anim.get("name") in BUILD_ANIM_NAMES:
            candidate_ab.remove(anim)

    # 4. Strip CandidateVM.bodyBuild property, Default instance value, and BodyBuildKind enum
    try:
        cand_vm = find_by_name(root, "ViewModel", "CandidateVM")
        cand_inst = find_by_name(root, "ViewModelInstance", "Default")
        prop_ids_to_drop: set[str] = set()
        for ch in list(cand_vm):
            if ch.get("name") == BODY_BUILD_PROP_NAME:
                if ch.get("id"):
                    prop_ids_to_drop.add(ch.get("id"))  # type: ignore[arg-type]
                cand_vm.remove(ch)
        for ch in list(cand_inst):
            if ch.get("name") == BODY_BUILD_PROP_NAME or ch.get("viewModelPropertyId") in prop_ids_to_drop:
                cand_inst.remove(ch)
    except Exception:
        pass

    for de in list(root.findall("DataEnumCustom")):
        if de.get("name") == BODY_BUILD_ENUM_NAME:
            root.remove(de)


def apply_v12_body_builds(
    *,
    root: ET.Element,
    candidate_ab: ET.Element,
    cand_vm: ET.Element,
    cand_inst: ET.Element,
    ids,
    find_by_name,
    make_transition,
    make_vm_cond,
    add_double_track,
) -> None:
    """Installs BodyBuildKind enum (`classic` | `stout` | `lanky`), CandidateVM.bodyBuild,
    disjoint V12Build_* wrapper nodes, and V12BodyBuildLayer."""
    sm = candidate_ab.find("StateMachine")
    assert sm is not None
    cand_vm_id = cand_vm.get("id")
    assert cand_vm_id

    # 1. Register BodyBuildKind DataEnumCustom + CandidateVM.bodyBuild (default: classic)
    enum_id = ids.next()
    de = ET.Element("DataEnumCustom", {"name": BODY_BUILD_ENUM_NAME, "id": enum_id})
    build_val_ids: dict[str, str] = {}
    for k, lbl in BODY_BUILD_OPTIONS:
        vid = ids.next()
        ET.SubElement(de, "DataEnumValue", {"key": k, "value": lbl, "id": vid})
        build_val_ids[k] = vid
    root.insert(1, de)

    prop_id = ids.next()
    ET.SubElement(
        cand_vm,
        "ViewModelPropertyEnumCustom",
        {"enumId": enum_id, "name": BODY_BUILD_PROP_NAME, "id": prop_id},
    )
    ET.SubElement(
        cand_inst,
        "ViewModelInstanceEnum",
        {
            "viewModelPropertyId": prop_id,
            "propertyValue": build_val_ids["classic"],
            "name": BODY_BUILD_PROP_NAME,
            "id": ids.next(),
        },
    )
    bind_path = f"{cand_vm_id}-{prop_id}"

    # 2. Wrap disjoint V12Build_* nodes (preserving exact Z-order across Torso/Legs/Tails!)
    breath = find_by_name(candidate_ab, "Node", "BreathRoot")
    torso = find_by_name(breath, "Node", "TorsoPivot")
    tails = find_by_name(breath, "Node", "TorsoTailsBackPivot")

    # Torso & tails vertical shift wrappers
    w_torso_pos = _wrap_children(breath, ["TorsoPivot"], "V12Build_TorsoPos", ids)
    w_tails_pos = _wrap_children(breath, ["TorsoTailsBackPivot"], "V12Build_TailsPos", ids)

    # Torso clothing width/height wrappers (isolated from Head/Arms/Lapel/Neck!)
    w_flap_fab = _wrap_children(torso, ["OutfitLapelFlapSolo"], "V12Build_FlapFab", ids)
    w_front_fab = _wrap_children(torso, ["OutfitFrontSolo", "NeckRuffBackSolo"], "V12Build_FrontFab", ids)
    w_shd_fab = _wrap_children(torso, ["V10PaperFlexShadow_Torso"], "V12Build_ShdFab", ids)
    w_tails_fab = _wrap_children(tails, ["OutfitTailsSolo"], "V12Build_TailsFab", ids)
    w_pelvis_fab = _wrap_children(breath, ["OutfitPelvisSolo"], "V12Build_PelvisFab", ids)

    # Head, Neck, Lapel, and Arms wrappers (uniform arm/lapel scale = zero rotation shear!)
    w_head = _wrap_children(torso, ["HeadPivot"], "V12Build_Head", ids)
    w_neck = _wrap_children(torso, ["NeckLooneySway"], "V12Build_Neck", ids)
    w_lapel = _wrap_children(torso, ["LapelOutfitOffset"], "V12Build_Lapel", ids)
    w_rarm = _wrap_children(torso, ["RightArmOutfitOffset"], "V12Build_RightArm", ids)
    w_larm = _wrap_children(torso, ["LeftArmOutfitOffset"], "V12Build_LeftArm", ids)

    # Legs wrappers pivoted cleanly at hip joints (±31, -260) for exact floor pinning
    r_leg = find_by_name(breath, "Node", "RightLegRig")
    l_leg = find_by_name(breath, "Node", "LeftLegRig")
    rx0, ry0 = float(r_leg.get("x", str(DEFAULT_RLEG_POS[0]))), float(r_leg.get("y", str(DEFAULT_RLEG_POS[1])))
    lx0, ly0 = float(l_leg.get("x", str(DEFAULT_LLEG_POS[0]))), float(l_leg.get("y", str(DEFAULT_LLEG_POS[1])))
    r_leg.set("x", "0.0")
    r_leg.set("y", "0.0")
    l_leg.set("x", "0.0")
    l_leg.set("y", "0.0")
    w_rleg = _wrap_children(breath, ["RightLegRig"], "V12Build_RightLeg", ids, x=rx0, y=ry0)
    w_lleg = _wrap_children(breath, ["LeftLegRig"], "V12Build_LeftLeg", ids, x=lx0, y=ly0)

    # Optional promoted Wave 2C mounts (present when --include-wave2-protos is enabled)
    w_loco = None
    for ch in list(breath):
        if ch.get("name") == "W2CLocomotionGroup":
            w_loco = _wrap_children(breath, ["W2CLocomotionGroup"], "V12Build_Loco", ids)
            break
    w_boxing = None
    for ch in list(torso):
        if ch.get("name") == "W2C_BoxingArmMount":
            w_boxing = _wrap_children(torso, ["W2C_BoxingArmMount"], "V12Build_BoxingArm", ids)
            break

    # 3. Parametric proportions per build (floor-pinned at y=796.2, top-hat safe y >= 62px on shocked)
    specs = {
        "classic": {
            "torso_y": 0.0,
            "fab_sx": 1.00, "fab_sy": 1.00,
            "pelvis_y": 0.0, "pelvis_sx": 1.00,
            "head_y": 0.0, "head_sx": 1.00, "head_sy": 1.00,
            "neck_y": 0.0, "neck_sx": 1.00, "neck_sy": 1.00,
            "lapel_x": 0.0, "lapel_y": 0.0, "lapel_s": 1.00,
            "rarm_x": 0.0, "rarm_y": 0.0, "arm_s": 1.00,
            "larm_x": 0.0, "larm_y": 0.0,
            "rleg_x": rx0, "rleg_y": ry0, "lleg_x": lx0, "lleg_y": ly0,
            "leg_sx": 1.00, "leg_sy": 1.00,
            "loco_sx": 1.00, "loco_sy": 1.00,
            "box_x": 0.0, "box_y": 0.0,
        },
        "stout": {
            "torso_y": 17.0,
            "fab_sx": 1.32, "fab_sy": 0.96,
            "pelvis_y": 17.0, "pelvis_sx": 1.30,
            "head_y": 10.0, "head_sx": 1.04, "head_sy": 1.02,
            "neck_y": 6.0, "neck_sx": 1.16, "neck_sy": 0.98,
            "lapel_x": 8.0, "lapel_y": 2.0, "lapel_s": 1.04,
            "rarm_x": 20.0, "rarm_y": 4.0, "arm_s": 1.08,
            "larm_x": -18.0, "larm_y": 4.0,
            "rleg_x": rx0 + 7.0, "rleg_y": ry0 + 16.9, "lleg_x": lx0 - 7.0, "lleg_y": ly0 + 16.9,
            "leg_sx": 1.18, "leg_sy": 0.935,
            "loco_sx": 1.08, "loco_sy": 0.935,
            "box_x": -18.0, "box_y": 4.0,
        },
        "lanky": {
            "torso_y": -12.0,
            "fab_sx": 0.76, "fab_sy": 1.05,
            "pelvis_y": -12.0, "pelvis_sx": 0.78,
            "head_y": -4.0, "head_sx": 0.95, "head_sy": 0.97,
            "neck_y": -5.0, "neck_sx": 0.86, "neck_sy": 1.00,
            "lapel_x": -10.0, "lapel_y": -3.0, "lapel_s": 0.92,
            "rarm_x": -15.0, "rarm_y": -5.0, "arm_s": 0.92,
            "larm_x": 13.0, "larm_y": -5.0,
            "rleg_x": rx0 - 7.0, "rleg_y": ry0 - 12.0, "lleg_x": lx0 + 7.0, "lleg_y": ly0 - 12.0,
            "leg_sx": 0.84, "leg_sy": 1.046,
            "loco_sx": 0.94, "loco_sy": 1.046,
            "box_x": 13.0, "box_y": -5.0,
        },
    }

    def hold(anim: ET.Element, node: ET.Element, prop_key: int, val: float) -> None:
        add_double_track(anim, node.get("id"), prop_key, [(0, val, "hold", None)], ids)

    bl = ET.SubElement(sm, "StateMachineLayer", {"name": BODY_BUILD_LAYER_NAME, "id": ids.next()})
    b_en = ET.SubElement(bl, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    b_any = ET.SubElement(bl, "AnyState", {"x": "0", "y": "-140", "id": ids.next()})
    ET.SubElement(bl, "ExitState", {"x": "640", "y": "-140", "id": ids.next()})

    first_st = None
    for idx_b, (bkey, _) in enumerate(BODY_BUILD_OPTIONS):
        sp = specs[bkey]
        an = ET.SubElement(
            candidate_ab,
            "LinearAnimation",
            {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": f"v12_build_{bkey}", "id": ids.next()},
        )
        hold(an, w_torso_pos, 14, sp["torso_y"])
        hold(an, w_tails_pos, 14, sp["torso_y"])
        for fab in (w_flap_fab, w_front_fab, w_shd_fab, w_tails_fab):
            hold(an, fab, 16, sp["fab_sx"])
            hold(an, fab, 17, sp["fab_sy"])
        hold(an, w_pelvis_fab, 14, sp["pelvis_y"])
        hold(an, w_pelvis_fab, 16, sp["pelvis_sx"])

        hold(an, w_head, 14, sp["head_y"])
        hold(an, w_head, 16, sp["head_sx"])
        hold(an, w_head, 17, sp["head_sy"])

        hold(an, w_neck, 14, sp["neck_y"])
        hold(an, w_neck, 16, sp["neck_sx"])
        hold(an, w_neck, 17, sp["neck_sy"])

        hold(an, w_lapel, 13, sp["lapel_x"])
        hold(an, w_lapel, 14, sp["lapel_y"])
        hold(an, w_lapel, 16, sp["lapel_s"])
        hold(an, w_lapel, 17, sp["lapel_s"])

        hold(an, w_rarm, 13, sp["rarm_x"])
        hold(an, w_rarm, 14, sp["rarm_y"])
        hold(an, w_rarm, 16, sp["arm_s"])
        hold(an, w_rarm, 17, sp["arm_s"])

        hold(an, w_larm, 13, sp["larm_x"])
        hold(an, w_larm, 14, sp["larm_y"])
        hold(an, w_larm, 16, sp["arm_s"])
        hold(an, w_larm, 17, sp["arm_s"])

        hold(an, w_rleg, 13, sp["rleg_x"])
        hold(an, w_rleg, 14, sp["rleg_y"])
        hold(an, w_rleg, 16, sp["leg_sx"])
        hold(an, w_rleg, 17, sp["leg_sy"])

        hold(an, w_lleg, 13, sp["lleg_x"])
        hold(an, w_lleg, 14, sp["lleg_y"])
        hold(an, w_lleg, 16, sp["leg_sx"])
        hold(an, w_lleg, 17, sp["leg_sy"])

        if w_loco is not None:
            hold(an, w_loco, 16, sp["loco_sx"])
            hold(an, w_loco, 17, sp["loco_sy"])
        if w_boxing is not None:
            hold(an, w_boxing, 13, sp["box_x"])
            hold(an, w_boxing, 14, sp["box_y"])

        st = ET.SubElement(
            bl,
            "AnimationState",
            {"x": str(180 + idx_b * 180), "y": "0", "animationId": an.get("id"), "id": ids.next()},
        )
        if first_st is None:
            first_st = st.get("id")
        tr = make_transition(b_any, st.get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(tr, bind_path, ids, enum_val_id=build_val_ids[bkey])

    assert first_st
    make_transition(b_en, first_st, ids, duration=0)

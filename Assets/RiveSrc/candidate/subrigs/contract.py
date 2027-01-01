#!/usr/bin/env python3
"""Standard Part-FX ViewModel Contract & Bidirectional Sub-Rig Primitives.

Every shipping and Season 2-6 nested part sub-rig shares ONE ViewModel contract
(`LooneyFaceVM`, bound via `CandidateVM.face`) and ONE state-machine wiring helper
(`wire_bidirectional_fx_sm`) that guarantees:
  1. Instant entry from any pose (`AnyState`, 0ms or crisp blend).
  2. Seamless looping (`loopValue="loop"` with matching frame-0/frame-N or native `loopValue="pingPong"`).
  3. True bidirectional / reversible playback via `playTrigger` (forward `speed="1"`) and
     `reverseTrigger` (native Rive `AnimationState speed="-1"` rewind!) plus automatic
     wind-up/recoil transitions.
  4. Strict `0.0000%` Reduce Motion compliance (`0ms` snap from `AnyState` to static 1-frame `*_rm_*`).
"""

from __future__ import annotations

import xml.etree.ElementTree as ET
from pathlib import Path

# Archival 1920s Broadsheet Paper-Theater Palette (Option A)
INK = "FF1A1715"
INK_SOFT = "FF3A332C"
PAPER_RIM = "FFF5EEDF"
PAPER_CREAM = "FFF4EBD8"
BRASS = "FFC99B3B"
BRASS_LT = "FFE6C56B"
BRASS_DK = "FF7A5A1E"
CRIMSON = "FF9E2626"
EMERALD = "FF2B6E52"
GOLD = "FFD9A83E"
STEAM_FILL = "FFEAE2D1"
WATER_LT = "FFAED4DC"
WATER_DK = "FF4A8698"
SHADOW_CAST = "401A1715"
WOOD_DK = "FF54321C"
WOOD_LT = "FF8C5A34"
IRON_DK = "FF2E3238"

# Canonical Standard Part-FX ViewModel Contract (strictly additive on LooneyFaceVM)
PART_FX_CONTRACT_SPEC: tuple[tuple[str, str, str], ...] = (
    ("pose", "ViewModelPropertyEnumCustom", "Current CandidatePose enum (idle..dancing)"),
    ("reduceMotion", "ViewModelPropertyBoolean", "System accessibilityReduceMotion (0ms static snap)"),
    ("mirrored", "ViewModelPropertyBoolean", "Left/right seat facing flag for asymmetric props/text"),
    ("playTrigger", "ViewModelPropertyTrigger", "Explicit forward play/wind-up trigger (speed=1)"),
    ("reverseTrigger", "ViewModelPropertyTrigger", "Explicit reverse/recoil rewind trigger (speed=-1)"),
    ("primaryTint", "ViewModelPropertyColor", "Active slot primary custom ink tint (0xAARRGGBB)"),
    ("shadeTint", "ViewModelPropertyColor", "Active slot secondary/shading custom ink tint (0xAARRGGBB)"),
    ("shout", "ViewModelPropertyTrigger", "Debate emphasis reaction"),
    ("winFlourish", "ViewModelPropertyTrigger", "Turn win celebration reaction"),
    ("loseWince", "ViewModelPropertyTrigger", "Turn loss wince reaction"),
    ("flipFlopWince", "ViewModelPropertyTrigger", "RuleSet v6 Flip-Flop penalty double-take"),
    ("convictionClash", "ViewModelPropertyTrigger", "RuleSet v6 Conviction Clash gavel slam"),
    ("authenticMirror", "ViewModelPropertyTrigger", "RuleSet v6 +1% Authentic Mirror gleam"),
    ("pollSweepWin", "ViewModelPropertyTrigger", "RuleSet v6 100% Poll Sweep celebration"),
)


def ensure_part_fx_contract_on_vm(
    face_vm: ET.Element,
    face_inst: ET.Element,
    ids,
) -> dict[str, str]:
    """Idempotently adds the additive Standard Part-FX properties to `LooneyFaceVM`."""
    existing = {
        ch.get("name"): ch.get("id")
        for ch in face_vm
        if ch.tag.startswith("ViewModelProperty") and ch.get("name") and ch.get("id")
    }
    additions: list[tuple[str, str, str, str]] = [
        ("mirrored", "ViewModelPropertyBoolean", "ViewModelInstanceBoolean", "false"),
        ("playTrigger", "ViewModelPropertyTrigger", "ViewModelInstanceTrigger", "0"),
        ("reverseTrigger", "ViewModelPropertyTrigger", "ViewModelInstanceTrigger", "0"),
        ("primaryTint", "ViewModelPropertyColor", "ViewModelInstanceColor", "00FFFFFF"),
        ("shadeTint", "ViewModelPropertyColor", "ViewModelInstanceColor", "00FFFFFF"),
    ]
    for pname, ptag, itag, default_val in additions:
        if pname in existing:
            continue
        pid = ids.next()
        ET.SubElement(face_vm, ptag, {"componentProps": "1", "name": pname, "id": pid})
        ET.SubElement(
            face_inst,
            itag,
            {"propertyValue": default_val, "viewModelPropertyId": pid, "id": ids.next()},
        )
        existing[pname] = pid
    return existing


def reverse_visual_children(node: ET.Element) -> None:
    """Reverses visual child order so author-order (back-to-front) matches Rive XML (first=front)."""
    vis_tags = {"Shape", "Node", "Image", "NestedArtboard"}
    vis_indices = [i for i, ch in enumerate(list(node)) if ch.tag in vis_tags]
    vis_els = [node[i] for i in vis_indices]
    for idx, el in zip(vis_indices, reversed(vis_els)):
        node[idx] = el


def make_poly_shape(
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
    stroke_w: float = 1.8,
    opacity: float | None = None,
    clip_source_id: str | None = None,
) -> ET.Element:
    attrs = {"x": f"{x:.1f}", "y": f"{y:.1f}", "name": name, "id": ids.next()}
    if opacity is not None:
        attrs["opacity"] = f"{opacity:.3f}"
    sh = ET.SubElement(parent, "Shape", attrs)
    pp = ET.SubElement(
        sh,
        "PointsPath",
        {"isClosed": "true" if closed else "false", "name": f"{name}Path", "id": ids.next()},
    )
    for idx, (px, py) in enumerate(pts):
        ET.SubElement(pp, "StraightVertex", {"x": f"{px:.1f}", "y": f"{py:.1f}", "name": f"v{idx}", "id": ids.next()})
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


def make_ellipse_shape(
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
    stroke_w: float = 1.8,
    opacity: float | None = None,
    shape_id: str | None = None,
) -> ET.Element:
    attrs = {"x": f"{x:.1f}", "y": f"{y:.1f}", "name": name, "id": shape_id or ids.next()}
    if opacity is not None:
        attrs["opacity"] = f"{opacity:.3f}"
    sh = ET.SubElement(parent, "Shape", attrs)
    ET.SubElement(
        sh,
        "Ellipse",
        {"width": f"{w:.1f}", "height": f"{h:.1f}", "originX": "0.5", "originY": "0.5", "name": f"{name}E", "id": ids.next()},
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


def make_rect_shape(
    parent: ET.Element,
    name: str,
    w: float,
    h: float,
    ids,
    *,
    x: float = 0.0,
    y: float = 0.0,
    radius: float = 0.0,
    fill: str | None = None,
    stroke: str | None = None,
    stroke_w: float = 1.8,
) -> ET.Element:
    sh = ET.SubElement(parent, "Shape", {"x": f"{x:.1f}", "y": f"{y:.1f}", "name": name, "id": ids.next()})
    ET.SubElement(
        sh,
        "Rectangle",
        {
            "width": f"{w:.1f}",
            "height": f"{h:.1f}",
            "cornerRadiusTL": f"{radius:.1f}",
            "originX": "0.5",
            "originY": "0.5",
            "name": f"{name}R",
            "id": ids.next(),
        },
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


def register_image_asset(root: ET.Element, name: str, rel_file: str, ids) -> str:
    """Registers a WebP ImageAsset idempotently and returns its ID."""
    for existing in root.findall("ImageAsset"):
        if existing.get("name") == name:
            return existing.get("id") or ""
    asset_id = ids.next()
    file_attr = rel_file if rel_file.startswith("assets/") else f"assets/{rel_file}"
    ET.SubElement(root, "ImageAsset", {"name": name, "file": file_attr, "id": asset_id})
    return asset_id


def make_component_artboard(
    root: ET.Element,
    name: str,
    width: int,
    height: int,
    x_pos: int,
    y_pos: int,
    fvm_id: str,
    finst_id: str,
    ids,
) -> tuple[ET.Element, str, str, ET.Element]:
    """Creates a ViewModel-bound component artboard (`isComponent='true'`) with centered root node."""
    ab_id = ids.next()
    sm_id = ids.next()
    style_id = ids.next()
    ab = ET.SubElement(
        root,
        "Artboard",
        {
            "isComponent": "true",
            "viewModelId": fvm_id,
            "viewModelInstanceId": finst_id,
            "defaultStateMachineId": sm_id,
            "styleId": style_id,
            "width": str(width),
            "height": str(height),
            "x": str(x_pos),
            "y": str(y_pos),
            "clip": "false",
            "name": name,
            "id": ab_id,
        },
    )
    ET.SubElement(ab, "LayoutComponentStyle", {"name": f"{name}Layout", "id": style_id})
    ctr = ET.SubElement(
        ab,
        "Node",
        {"x": f"{width / 2.0:.1f}", "y": f"{height / 2.0:.1f}", "name": f"{name}Center", "id": ids.next()},
    )
    ET.SubElement(root, "ComponentAsset", {"artboardId": ab_id, "name": f"{name}Component", "id": ids.next()})
    return ab, ab_id, sm_id, ctr


def mount_nested_front(
    parent_node: ET.Element,
    name: str,
    ab_id: str,
    sm_id: str,
    face_bind_path: str,
    ids,
    *,
    x: float,
    y: float,
    w: float,
    h: float,
    scale: float = 1.0,
    behind: bool = False,
) -> ET.Element:
    """Mounts a ViewModel-bound NestedArtboard either in front (idx 0) or behind (append)."""
    wrap = ET.Element(
        "Node",
        {
            "x": f"{x:.1f}",
            "y": f"{y:.1f}",
            "scaleX": f"{scale:.3f}",
            "scaleY": f"{scale:.3f}",
            "name": f"{name}Mount",
            "id": ids.next(),
        },
    )
    na = ET.SubElement(
        wrap,
        "NestedArtboard",
        {
            "artboardId": ab_id,
            "dataBindPathIds": face_bind_path,
            "x": f"{-w / 2.0:.1f}",
            "y": f"{-h / 2.0:.1f}",
            "name": name,
            "id": ids.next(),
        },
    )
    ET.SubElement(na, "NestedStateMachine", {"animationId": sm_id, "name": f"{name}Runner", "id": ids.next()})
    if behind:
        parent_node.append(wrap)
    else:
        parent_node.insert(0, wrap)
    return wrap


def wire_bidirectional_fx_sm(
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
    enable_reverse_state: bool = True,
    ids,
    make_transition,
    make_vm_cond,
) -> None:
    """Wires a Standard Part-FX StateMachine with instant 0ms RM snap & bidirectional playback.

    Supports:
      - `st_idle`: calm seamless loop (`speed=1`)
      - `st_act`: forward/pingPong gag cycle (`speed=1`), entered on `active_poses`, `active_triggers`,
        or explicit `playTrigger`
      - `st_rev` (when `enable_reverse_state=True` & `reverseTrigger` exists): native Rive reverse
        playback (`speed="-1"`) of `anim_active_id`, triggered by `reverseTrigger` and cleanly
        returning to `st_idle` on exit/RM!
      - `st_alt` (optional): secondary distinct reaction state (e.g. panicked/shocked)
      - `st_rm`: instant `0ms` snap from `AnyState` whenever `reduceMotion == true` (`0.0000%` drift).
    """
    pose_p = vm_props["pose"]
    rm_p = vm_props["reduceMotion"]
    sm = ET.SubElement(ab, "StateMachine", {"name": sm_name, "id": sm_id})
    layer = ET.SubElement(sm, "StateMachineLayer", {"name": "FXLayer", "id": ids.next()})
    entry = ET.SubElement(layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    any_st = ET.SubElement(layer, "AnyState", {"x": "0", "y": "-160", "id": ids.next()})
    ET.SubElement(layer, "ExitState", {"x": "760", "y": "-160", "id": ids.next()})

    st_idle = ET.SubElement(layer, "AnimationState", {"x": "180", "y": "0", "animationId": anim_idle_id, "id": ids.next()})
    st_act = ET.SubElement(layer, "AnimationState", {"x": "380", "y": "0", "animationId": anim_active_id, "id": ids.next()})
    st_rm = ET.SubElement(layer, "AnimationState", {"x": "280", "y": "160", "animationId": anim_rm_id, "id": ids.next()})
    st_alt = None
    if anim_alt_id is not None:
        st_alt = ET.SubElement(layer, "AnimationState", {"x": "580", "y": "0", "animationId": anim_alt_id, "id": ids.next()})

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

    for trig in (*active_triggers, "playTrigger"):
        if trig in vm_props:
            tr_t = make_transition(any_st, st_act.get("id"), ids, duration=0)
            make_vm_cond(tr_t, f"{fvm_id}-{rm_p}", ids, bool_val=False)
            make_vm_cond(tr_t, f"{fvm_id}-{vm_props[trig]}", ids, is_trigger=True)

    if enable_reverse_state and "reverseTrigger" in vm_props:
        st_rev = ET.SubElement(
            layer,
            "AnimationState",
            {"x": "580", "y": "160", "animationId": anim_active_id, "speed": "-1", "id": ids.next()},
        )
        tr_rev = make_transition(any_st, st_rev.get("id"), ids, duration=0)
        make_vm_cond(tr_rev, f"{fvm_id}-{rm_p}", ids, bool_val=False)
        make_vm_cond(tr_rev, f"{fvm_id}-{vm_props['reverseTrigger']}", ids, is_trigger=True)

#!/usr/bin/env python3
"""Modular Rive Rig Compiler for Surrealpolitik (`Assets/RiveSrc/candidate/`).

Reads `rig_manifest.json` (schema v3) and deterministically compiles the Looney Tunes
modular architecture, hand-inked extra wearables, and extra 15-bone emotes into `scene.rml`
(100% idempotent — safe to re-run after any manifest edit):

1. Reusable Rive Component Artboards (`isComponent="true"`, `originX=0.5`, `originY=0.5`,
   `clip="false"`) bound to a nested `LooneyFaceVM` (`CandidateVM.face`) with `componentProps="1"`:
   - `LooneyEyesComponent` (mounted inside `FaceSpeciesOffset`, over head & under glasses/hats):
     autonomous irregular double-blinks (species-tinted + custom `headTint`), live `gazeX`/`gazeY`
     pupil tracking via `DataConverterRangeMapper`, explosive Tex Avery bug-out eye-pop (`shocked`
     & `loseWince`) with `ElasticInterpolator` overshoot & quivering pinprick pupils, hypnotic
     spinning dizzy spirals (`defeated`), crisp framed golden 1920s starbursts (`victorious` &
     `winFlourish` one-shot flash), and cocky arched-brow half-lids (`smug`).
   - `CartoonFXComponent` (mounted inside `FXSpeciesOffset` at the FRONT of `HeadBreath`, IN FRONT
     of hats & glasses so FX are never buried!):
     7 distinct hand-inked Looney Tunes effects — `fx_speaking` comic rhetoric ticks, `fx_shout`
     5-ray exclamation burst + megaphone sound-wave arcs, `fx_smug` cheeky diamond sparkle,
     `fx_shock` twin lightning bolts + arcing sweat droplets + 3 vertical hat-pop motion lines,
     `fx_anger` crimson anger vein + twin billowing teakettle steam clouds from both ears,
     `fx_dizzy` 3-star orbiting golden dizzy halo above the slumped hat, and `fx_spark` celebratory
     starburst & confetti arc above the crown.
2. Disjoint Looney Tunes Physics Layers on `Candidate` (zero property overlap with `PoseLayer`,
   `MotionLayer`, or `ReactionLayer`):
   - `LooneyHeadLayer` -> `HeadLooneySquash`: volume-preserving cartoon squash & stretch.
   - `LooneyAccessoryLayer` -> `HatPopOffset` + `GlassesPopOffset`: 46px Wile E. Coyote hat-pop,
     glasses nose-slip, jaunty victory hat-tip, smug cocked tilt, boiling teakettle hat-rattle on
     `deadlock`, and defeated droop.
   - Real looping cartoon lip-flap chatter on `pose_speaking` (90f loop) and triumphant cackle on
     `pose_victorious` (96f loop) across all species.
   - Declarative upgraded sprite placements, extra hand-inked wearables (`surreal_birdcage`,
     `jazz_cloche`, `brass_monocle_fob`), and extra 15-bone emotes (`victorious_cakewalk`,
     `steam_kettle`) wired cleanly from `rig_manifest.json`.
"""
from __future__ import annotations

import copy
import json
import math
import xml.etree.ElementTree as ET
from pathlib import Path

RIG_DIR = Path(__file__).resolve().parent
MANIFEST_PATH = RIG_DIR / "rig_manifest.json"
SCENE_PATH = RIG_DIR / "scene.rml"

GEN_ARTBOARD_NAMES = {"LooneyEyesComponent", "CartoonFXComponent"}
GEN_VM_NAMES = {"LooneyFaceVM"}
GEN_CONVERTER_NAMES = {"GazeXToPixels", "GazeYToPixels"}
GEN_LAYER_NAMES = {"LooneyHeadLayer", "LooneyAccessoryLayer"}
GEN_ANIM_PREFIXES = ("looney_head_", "looney_acc_")


class IdGen:
    def __init__(self, start: int):
        self.cur = start

    def next(self) -> str:
        self.cur += 1
        return f"0:{self.cur}"


def find_max_id(root: ET.Element) -> int:
    mx = 0
    for el in root.iter():
        eid = el.get("id")
        if eid and ":" in eid:
            try:
                mx = max(mx, int(eid.split(":")[1]))
            except ValueError:
                pass
    return mx


def find_by_name(parent: ET.Element, tag: str, name: str) -> ET.Element:
    for el in parent.iter(tag):
        if el.get("name") == name:
            return el
    raise KeyError(f"Could not find <{tag} name='{name}'>")


def find_parent(root: ET.Element, target: ET.Element) -> ET.Element:
    for el in root.iter():
        if target in list(el):
            return el
    raise KeyError(f"Could not find parent of {target.tag} {target.get('name')}")


def strip_previous_modular_blocks(root: ET.Element, candidate_ab: ET.Element, manifest: dict) -> None:
    """Makes this compiler 100% idempotent by cleanly unwrapping & removing prior outputs."""
    extra_wearables = manifest.get("extraWearables", [])
    extra_emotes = manifest.get("extraEmotes", [])
    extra_asset_names = {w["assetName"] for w in extra_wearables}

    # Remove generated root artboards, component assets, view models, converters, and extra ImageAssets
    for child in list(root):
        nm = child.get("name", "")
        if child.tag in ("Artboard", "ComponentAsset") and nm in GEN_ARTBOARD_NAMES:
            root.remove(child)
        elif child.tag == "ViewModel" and nm in GEN_VM_NAMES:
            root.remove(child)
        elif child.tag == "DataConverterRangeMapper" and nm in GEN_CONVERTER_NAMES:
            root.remove(child)
        elif child.tag == "ImageAsset" and nm in extra_asset_names:
            root.remove(child)

    # Remove extra enum values from HatKind / LapelKind / CelebrationKind / ReactionKind
    slot_to_enum = {
        "hat": "HatKind",
        "lapel": "LapelKind",
        "glasses": "GlassesKind",
        "celebration": "CelebrationKind",
        "reaction": "ReactionKind",
        "dance": "DanceKind",
    }
    for entry in extra_wearables + extra_emotes:
        en_name = slot_to_enum[entry["slot"]]
        en = find_by_name(root, "DataEnumCustom", en_name)
        for v in list(en.findall("DataEnumValue")):
            if v.get("key") == entry["id"]:
                en.remove(v)

    # Remove `face` property & instance entry from CandidateVM
    cand_vm = find_by_name(root, "ViewModel", "CandidateVM")
    face_prop_ids: set[str] = set()
    for ch in list(cand_vm):
        if ch.tag == "ViewModelPropertyViewModel" and ch.get("name") == "face":
            if ch.get("id"):
                face_prop_ids.add(ch.get("id"))  # type: ignore[arg-type]
            cand_vm.remove(ch)
    for inst in cand_vm.findall("ViewModelInstance"):
        for ch in list(inst):
            if ch.get("viewModelPropertyId") in face_prop_ids:
                inst.remove(ch)

    # Unwrap wrapper nodes if present
    for wrapper_name in ("HeadLooneySquash", "HatPopOffset", "GlassesPopOffset"):
        found = [el for el in candidate_ab.iter("Node") if el.get("name") == wrapper_name]
        for wrapper in found:
            parent = find_parent(candidate_ab, wrapper)
            idx = list(parent).index(wrapper)
            children = list(wrapper)
            parent.remove(wrapper)
            for offset, ch in enumerate(children):
                parent.insert(idx + offset, ch)

    # Collect existing FaceSpeciesOffset & FXSpeciesOffset IDs so we strip their head_* tracks cleanly
    offset_ids = {
        el.get("id")
        for el in candidate_ab.iter("Node")
        if el.get("name") in ("FaceSpeciesOffset", "FXSpeciesOffset") and el.get("id")
    }
    for node in [
        el
        for el in candidate_ab.iter("Node")
        if el.get("name") in ("FaceSpeciesOffset", "FXSpeciesOffset")
    ]:
        parent = find_parent(candidate_ab, node)
        parent.remove(node)

    # Strip extra wearable nodes from Solos, animations, and StateMachineLayer states/transitions
    sm = find_by_name(candidate_ab, "StateMachine", "CandidateSM")
    extra_wearable_anim_names = {f"{w['slot']}_{w['id']}" for w in extra_wearables}
    extra_emote_anim_names = {e["animName"] for e in extra_emotes}
    strip_anim_names = extra_wearable_anim_names | extra_emote_anim_names
    strip_anim_ids = {
        a.get("id")
        for a in candidate_ab.findall("LinearAnimation")
        if a.get("name") in strip_anim_names and a.get("id")
    }

    # Remove extra wearable child nodes inside HatSolo / LapelSolo / GlassesSolo
    slot_to_solo = {"hat": ("HatSolo", "Hat_"), "lapel": ("LapelSolo", "Lapel_"), "glasses": ("GlassesSolo", "Glasses_")}
    for w in extra_wearables:
        solo_name, prefix = slot_to_solo[w["slot"]]
        solo = find_by_name(candidate_ab, "Solo", solo_name)
        target_node_name = f"{prefix}{w['id']}"
        for ch in list(solo):
            if ch.get("name") == target_node_name:
                solo.remove(ch)

    # Remove generated layers + strip extra wearable/emote states & transitions from existing layers
    for layer in list(sm):
        if layer.tag != "StateMachineLayer":
            continue
        if layer.get("name") in GEN_LAYER_NAMES:
            sm.remove(layer)
            continue
        removed_state_ids: set[str] = set()
        for st in list(layer.findall("AnimationState")):
            if st.get("animationId") in strip_anim_ids:
                if st.get("id"):
                    removed_state_ids.add(st.get("id"))  # type: ignore[arg-type]
                layer.remove(st)
        if removed_state_ids:
            for st in list(layer):
                for tr in list(st.findall("StateTransition")):
                    if tr.get("stateToId") in removed_state_ids:
                        st.remove(tr)

    # Remove generated & extra animations from Candidate artboard
    for anim in list(candidate_ab):
        if anim.tag == "LinearAnimation":
            nm = anim.get("name", "")
            if nm.startswith(GEN_ANIM_PREFIXES) or nm in strip_anim_names:
                candidate_ab.remove(anim)

    # Remove FaceSpeciesOffset / FXSpeciesOffset keys from head_* animations
    if offset_ids:
        for anim in candidate_ab.findall("LinearAnimation"):
            if anim.get("name", "").startswith("head_"):
                for ko in list(anim.findall("KeyedObject")):
                    if ko.get("objectId") in offset_ids:
                        anim.remove(ko)


def add_keyframe_double(
    kp: ET.Element,
    frame: int,
    value: float,
    interp: str = "cubic",
    cubic: tuple[float, float, float, float] | None = None,
    elastic: tuple[int, float, float] | None = None,
    ids: IdGen | None = None,
) -> ET.Element:
    attrs = {
        "frame": str(frame),
        "value": f"{value:.4f}",
        "interpolationType": interp,
    }
    if ids is not None:
        attrs["id"] = ids.next()
    kf = ET.SubElement(kp, "KeyFrameDouble", attrs)
    if interp == "cubic":
        x1, y1, x2, y2 = cubic or (0.42, 0.0, 0.58, 1.0)
        ia = {"x1": f"{x1}", "y1": f"{y1}", "x2": f"{x2}", "y2": f"{y2}"}
        if ids is not None:
            ia["id"] = ids.next()
        ET.SubElement(kf, "CubicEaseInterpolator", ia)
    elif interp == "elastic":
        easing_val, amp, per = elastic or (1, 1.15, 0.34)
        ea = {
            "easingValue": str(easing_val),
            "amplitude": f"{amp:.3f}",
            "period": f"{per:.3f}",
        }
        if ids is not None:
            ea["id"] = ids.next()
        ET.SubElement(kf, "ElasticInterpolator", ea)
    return kf


def add_double_track(
    anim: ET.Element,
    object_id: str,
    prop_key: int,
    keys: list[tuple[int, float, str, tuple | None]],
    ids: IdGen,
) -> None:
    ko = None
    for existing in anim.findall("KeyedObject"):
        if existing.get("objectId") == object_id:
            ko = existing
            break
    if ko is None:
        ko = ET.SubElement(anim, "KeyedObject", {"objectId": object_id, "id": ids.next()})
    kp = ET.SubElement(ko, "KeyedProperty", {"propertyKey": str(prop_key), "id": ids.next()})
    for frame, val, interp, params in keys:
        if interp == "elastic":
            add_keyframe_double(kp, frame, val, interp="elastic", elastic=params, ids=ids)
        elif interp == "cubic":
            add_keyframe_double(kp, frame, val, interp="cubic", cubic=params, ids=ids)
        else:
            add_keyframe_double(kp, frame, val, interp=interp, ids=ids)


def make_vm_cond(
    transition: ET.Element,
    left_path: str,
    ids: IdGen,
    op: str = "equal",
    enum_val_id: str | None = None,
    bool_val: bool | None = None,
    is_trigger: bool = False,
) -> None:
    cond = ET.SubElement(
        transition, "TransitionViewModelCondition", {"opValue": op, "id": ids.next()}
    )
    left = ET.SubElement(cond, "TransitionPropertyViewModelComparator", {"id": ids.next()})
    if is_trigger:
        bp = ET.SubElement(left, "BindablePropertyTrigger", {"id": ids.next()})
        ET.SubElement(
            bp,
            "DataBindContext",
            {"sourcePathIds": left_path, "propertyKey": "686", "id": ids.next()},
        )
        ET.SubElement(cond, "TransitionValueTriggerComparator", {"id": ids.next()})
    elif enum_val_id is not None:
        bp = ET.SubElement(left, "BindablePropertyEnum", {"id": ids.next()})
        ET.SubElement(
            bp,
            "DataBindContext",
            {"sourcePathIds": left_path, "propertyKey": "637", "id": ids.next()},
        )
        ET.SubElement(
            cond,
            "TransitionValueEnumComparator",
            {"value": enum_val_id, "id": ids.next()},
        )
    elif bool_val is not None:
        bp = ET.SubElement(left, "BindablePropertyBoolean", {"id": ids.next()})
        ET.SubElement(
            bp,
            "DataBindContext",
            {"sourcePathIds": left_path, "propertyKey": "634", "id": ids.next()},
        )
        ET.SubElement(
            cond,
            "TransitionValueBooleanComparator",
            {"value": "true" if bool_val else "false", "id": ids.next()},
        )


def make_transition(
    parent_state: ET.Element,
    target_id: str,
    ids: IdGen,
    duration: int = 90,
    exit_time: int | None = None,
) -> ET.Element:
    attrs = {
        "stateToId": target_id,
        "duration": str(duration),
        "id": ids.next(),
    }
    if exit_time is not None:
        attrs["flags"] = "2"  # enableExitTime
        attrs["exitTime"] = str(exit_time)
    return ET.SubElement(parent_state, "StateTransition", attrs)


def add_polygon_shape(
    parent: ET.Element,
    name: str,
    points: list[tuple[float, float]],
    ids: IdGen,
    fill_color: str | None = None,
    stroke_color: str | None = None,
    stroke_width: float = 3.0,
    closed: bool = True,
    x: float = 0.0,
    y: float = 0.0,
    opacity: float = 1.0,
    blend_mode: str | None = None,
    fill_bind_path: str | None = None,
) -> tuple[ET.Element, str | None]:
    shape_attrs = {"x": f"{x:.2f}", "y": f"{y:.2f}", "name": name, "id": ids.next()}
    if opacity < 0.999:
        shape_attrs["opacity"] = f"{opacity:.3f}"
    if blend_mode:
        shape_attrs["blendModeValue"] = blend_mode
    shape = ET.SubElement(parent, "Shape", shape_attrs)
    path = ET.SubElement(
        shape,
        "PointsPath",
        {"isClosed": "true" if closed else "false", "name": f"{name}Path", "id": ids.next()},
    )
    for px, py in points:
        ET.SubElement(path, "StraightVertex", {"x": f"{px:.2f}", "y": f"{py:.2f}", "id": ids.next()})
    fill_color_id = None
    if fill_color:
        fill = ET.SubElement(shape, "Fill", {"name": "Fill", "id": ids.next()})
        sc = ET.SubElement(
            fill, "SolidColor", {"colorValue": fill_color, "name": "Color", "id": ids.next()}
        )
        fill_color_id = sc.get("id")
        if fill_bind_path:
            ET.SubElement(
                sc,
                "DataBindContext",
                {"sourcePathIds": fill_bind_path, "propertyKey": "37", "id": ids.next()},
            )
    if stroke_color:
        stroke = ET.SubElement(
            shape,
            "Stroke",
            {
                "thickness": f"{stroke_width:.2f}",
                "cap": "1",
                "join": "1",
                "name": "Stroke",
                "id": ids.next(),
            },
        )
        ET.SubElement(
            stroke, "SolidColor", {"colorValue": stroke_color, "name": "Color", "id": ids.next()}
        )
    return shape, fill_color_id


def add_ellipse_shape(
    parent: ET.Element,
    name: str,
    width: float,
    height: float,
    ids: IdGen,
    x: float = 0.0,
    y: float = 0.0,
    fill_color: str | None = None,
    stroke_color: str | None = None,
    stroke_width: float = 3.2,
    opacity: float = 1.0,
    blend_mode: str | None = None,
    fill_bind_path: str | None = None,
) -> ET.Element:
    attrs = {"x": f"{x:.2f}", "y": f"{y:.2f}", "name": name, "id": ids.next()}
    if opacity < 0.999:
        attrs["opacity"] = f"{opacity:.3f}"
    if blend_mode:
        attrs["blendModeValue"] = blend_mode
    shape = ET.SubElement(parent, "Shape", attrs)
    ET.SubElement(
        shape,
        "Ellipse",
        {"width": f"{width:.2f}", "height": f"{height:.2f}", "name": f"{name}Ell", "id": ids.next()},
    )
    if fill_color:
        fill = ET.SubElement(shape, "Fill", {"name": "Fill", "id": ids.next()})
        sc = ET.SubElement(
            fill, "SolidColor", {"colorValue": fill_color, "name": "Color", "id": ids.next()}
        )
        if fill_bind_path:
            ET.SubElement(
                sc,
                "DataBindContext",
                {"sourcePathIds": fill_bind_path, "propertyKey": "37", "id": ids.next()},
            )
    if stroke_color:
        stroke = ET.SubElement(
            shape,
            "Stroke",
            {
                "thickness": f"{stroke_width:.2f}",
                "cap": "1",
                "join": "1",
                "name": "Stroke",
                "id": ids.next(),
            },
        )
        ET.SubElement(
            stroke, "SolidColor", {"colorValue": stroke_color, "name": "Color", "id": ids.next()}
        )
    return shape


def spiral_points(max_r: float = 12.0, turns: float = 2.2, steps: int = 26) -> list[tuple[float, float]]:
    pts = []
    for i in range(steps + 1):
        t = i / steps
        angle = t * turns * 2.0 * math.pi
        r = 1.5 + t * (max_r - 1.5)
        pts.append((math.cos(angle) * r, math.sin(angle) * r))
    return pts


def star4_points(outer_r: float = 15.0, inner_r: float = 4.2) -> list[tuple[float, float]]:
    pts = []
    for i in range(8):
        angle = i * (math.pi / 4.0) - math.pi / 2.0
        r = outer_r if i % 2 == 0 else inner_r
        pts.append((math.cos(angle) * r, math.sin(angle) * r))
    return pts


def star5_points(outer_r: float = 13.0, inner_r: float = 5.4) -> list[tuple[float, float]]:
    pts = []
    for i in range(10):
        angle = i * (math.pi / 5.0) - math.pi / 2.0
        r = outer_r if i % 2 == 0 else inner_r
        pts.append((math.cos(angle) * r, math.sin(angle) * r))
    return pts


def cloud_puff_points(rx: float = 20.0, ry: float = 14.0) -> list[tuple[float, float]]:
    """Stylized hand-inked 1920s cartoon steam puff silhouette."""
    pts = []
    lobes = 8
    steps = 32
    for i in range(steps):
        ang = (i / steps) * 2.0 * math.pi
        bump = 1.0 + 0.16 * abs(math.sin(ang * lobes / 2.0))
        pts.append((math.cos(ang) * rx * bump, math.sin(ang) * ry * bump))
    return pts


def build_slot_tint_shape(
    name: str,
    polygons: list[list[list[float]]],
    tint_bind_path: str,
    opacity: float,
    ids: IdGen,
) -> ET.Element:
    shape = ET.Element(
        "Shape",
        {"blendModeValue": "color", "opacity": f"{opacity:.2f}", "name": name, "id": ids.next()},
    )
    for idx, poly in enumerate(polygons):
        pp = ET.SubElement(
            shape,
            "PointsPath",
            {"isClosed": "true", "isClockwise": "true", "name": f"P{idx}", "id": ids.next()},
        )
        for px, py in poly:
            ET.SubElement(pp, "StraightVertex", {"x": f"{px:.2f}", "y": f"{py:.2f}", "id": ids.next()})
    fill = ET.SubElement(shape, "Fill", {"name": "Fill", "id": ids.next()})
    sc = ET.SubElement(fill, "SolidColor", {"colorValue": "00FFFFFF", "name": "C", "id": ids.next()})
    ET.SubElement(
        sc, "DataBindContext", {"sourcePathIds": tint_bind_path, "propertyKey": "37", "id": ids.next()}
    )
    return shape


def build_looney_eyes_component(
    root: ET.Element,
    manifest: dict,
    face_vm_ids: dict[str, str],
    pose_value_ids: dict[str, str],
    gaze_x_conv_id: str,
    gaze_y_conv_id: str,
    ids: IdGen,
) -> tuple[str, str]:
    """Builds the reusable `LooneyEyesComponent` (`isComponent="true"`) artboard."""
    cfg = manifest["components"]["eyesComponent"]
    w, h = float(cfg["width"]), float(cfg["height"])
    cx, cy = w / 2.0, h / 2.0
    half_dx = float(cfg["halfEyeSpacing"])

    ab_id = ids.next()
    sm_id = ids.next()
    style_id = ids.next()
    ab = ET.SubElement(
        root,
        "Artboard",
        {
            "isComponent": "true",
            "clip": "false",
            "x": "820",
            "y": "0",
            "originX": "0.5",
            "originY": "0.5",
            "width": f"{w:.0f}",
            "height": f"{h:.0f}",
            "styleId": style_id,
            "viewModelId": face_vm_ids["vm"],
            "viewModelInstanceId": face_vm_ids["defaultInst"],
            "defaultStateMachineId": sm_id,
            "name": cfg["name"],
            "id": ab_id,
        },
    )
    ET.SubElement(ab, "LayoutComponentStyle", {"id": style_id})
    ET.SubElement(root, "ComponentAsset", {"artboardId": ab_id, "name": cfg["name"], "id": ids.next()})

    fvm = face_vm_ids["vm"]
    eyelid_bind = f"{fvm}-{face_vm_ids['eyelidColor']}"
    head_tint_bind = f"{fvm}-{face_vm_ids['headTint']}"
    gaze_x_bind = f"{fvm}-{face_vm_ids['gazeX']}"
    gaze_y_bind = f"{fvm}-{face_vm_ids['gazeY']}"

    # 1. Autonomous Cartoon Eyelid Blink Node (scaleY animates 0 -> 1.12 -> 0 over both sockets!)
    blink_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx:.1f}", "y": f"{cy:.1f}", "opacity": "0.0", "scaleY": "0.05", "name": "BlinkRoot", "id": ids.next()},
    )
    blink_root_id = blink_root.get("id")
    assert blink_root_id
    for side, sx in (("L", -half_dx), ("R", half_dx)):
        lash_pts = [(-13.0, 2.0), (-5.0, 5.5), (5.0, 5.5), (13.0, 1.5), (16.5, -1.5)]
        add_polygon_shape(
            blink_root,
            f"LidLash_{side}",
            lash_pts,
            ids,
            stroke_color="FF1C1411",
            stroke_width=3.2,
            closed=False,
            x=sx,
            y=1.0,
        )
        add_ellipse_shape(
            blink_root,
            f"LidTint_{side}",
            26.0,
            21.0,
            ids,
            x=sx,
            y=0.0,
            fill_color="00FFFFFF",
            opacity=0.82,
            blend_mode="color",
            fill_bind_path=head_tint_bind,
        )
        add_ellipse_shape(
            blink_root,
            f"LidFill_{side}",
            28.0,
            23.0,
            ids,
            x=sx,
            y=0.0,
            fill_color="FFB27B5A",
            stroke_color="FF201815",
            stroke_width=2.6,
            fill_bind_path=eyelid_bind,
        )

    # 2. Smug Heavy Half-Lids + Arched Bugs Bunny Cocky Eyebrow!
    smug_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx:.1f}", "y": f"{cy - 8.5:.1f}", "opacity": "0.0", "name": "SmugLidsRoot", "id": ids.next()},
    )
    smug_root_id = smug_root.get("id")
    assert smug_root_id
    # Cocked sly raised right brow above the heavy half-lid
    smug_brow_node = ET.SubElement(
        smug_root, "Node", {"x": f"{half_dx + 2.0:.1f}", "y": "-14.0", "name": "SmugArchBrow", "id": ids.next()}
    )
    smug_brow_id = smug_brow_node.get("id")
    assert smug_brow_id
    add_polygon_shape(
        smug_brow_node,
        "SmugBrowStroke",
        [(-14.0, 2.0), (-2.0, -6.5), (12.0, -2.5), (16.5, 2.0)],
        ids,
        stroke_color="FF1C1411",
        stroke_width=4.0,
        closed=False,
    )
    for side, sx, tilt in (("L", -half_dx, 0.14), ("R", half_dx, -0.14)):
        lid_n = ET.SubElement(
            smug_root,
            "Node",
            {"x": f"{sx:.1f}", "y": "0", "rotation": f"{tilt:.3f}", "name": f"SmugLid_{side}", "id": ids.next()},
        )
        lid_poly = [(-15.0, -3.5), (-8.0, -7.5), (0.0, -8.5), (8.0, -7.5), (15.0, -3.5), (14.5, 4.0), (-14.5, 4.0)]
        add_polygon_shape(
            lid_n,
            f"SmugRim_{side}",
            [(-15.5, 4.0), (0.0, 5.2), (15.5, 4.0)],
            ids,
            stroke_color="FF1C1411",
            stroke_width=3.2,
            closed=False,
        )
        add_polygon_shape(
            lid_n,
            f"SmugTint_{side}",
            lid_poly,
            ids,
            fill_color="00FFFFFF",
            opacity=0.82,
            blend_mode="color",
            fill_bind_path=head_tint_bind,
        )
        add_polygon_shape(
            lid_n,
            f"SmugFill_{side}",
            lid_poly,
            ids,
            fill_color="FFB27B5A",
            stroke_color="FF1E1714",
            stroke_width=2.2,
            fill_bind_path=eyelid_bind,
        )

    # 3. Tex Avery "Bug-Out Eye-Pop" Node (`shocked` & `loseWince` trigger!)
    pop_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx:.1f}", "y": f"{cy:.1f}", "opacity": "0.0", "scaleX": "0.1", "scaleY": "0.1", "name": "EyePopRoot", "id": ids.next()},
    )
    pop_root_id = pop_root.get("id")
    assert pop_root_id
    pop_pupil_scale_ids: list[str] = []

    for side, sx, eye_w, eye_h in (("L", -half_dx - 2.0, 32.0, 36.0), ("R", half_dx + 2.0, 34.0, 38.0)):
        eye_node = ET.SubElement(
            pop_root, "Node", {"x": f"{sx:.1f}", "y": "0", "name": f"PopEye_{side}", "id": ids.next()}
        )
        brow_pts = [(-14.0, -23.0), (-2.0, -29.0), (13.0, -22.0)]
        add_polygon_shape(
            eye_node,
            f"PopBrow_{side}",
            brow_pts,
            ids,
            stroke_color="FF1C1411",
            stroke_width=4.2,
            closed=False,
        )
        # Gaze-bound outer pupil carrier + decoupled quivering inner scale node!
        pupil_node = ET.SubElement(
            eye_node, "Node", {"x": "0", "y": "0", "name": f"PopPupil_{side}", "id": ids.next()}
        )
        ET.SubElement(
            pupil_node,
            "DataBindContext",
            {"sourcePathIds": gaze_x_bind, "propertyKey": "13", "converterId": gaze_x_conv_id, "id": ids.next()},
        )
        ET.SubElement(
            pupil_node,
            "DataBindContext",
            {"sourcePathIds": gaze_y_bind, "propertyKey": "14", "converterId": gaze_y_conv_id, "id": ids.next()},
        )
        pupil_quiver = ET.SubElement(
            pupil_node, "Node", {"x": "0", "y": "0", "scaleX": "1", "scaleY": "1", "name": f"PopPupilQuiver_{side}", "id": ids.next()}
        )
        pop_pupil_scale_ids.append(pupil_quiver.get("id"))  # type: ignore[arg-type]
        add_ellipse_shape(pupil_quiver, f"PupilGlint_{side}", 3.2, 3.2, ids, x=-1.8, y=-2.0, fill_color="FFFFFFFF")
        add_ellipse_shape(pupil_quiver, f"PupilDot_{side}", 8.2, 9.2, ids, fill_color="FF191311")
        add_polygon_shape(
            eye_node,
            f"PopVein_{side}",
            [(-12.5, -5.0), (-7.5, -2.5), (-9.5, 1.0), (-5.5, 2.5)],
            ids,
            stroke_color="FFC83B32",
            stroke_width=1.6,
            closed=False,
            x=-1.0 if side == "L" else 13.0,
            y=1.0,
        )
        add_ellipse_shape(
            eye_node,
            f"PopSclera_{side}",
            eye_w,
            eye_h,
            ids,
            fill_color="FFFFFCF4",
            stroke_color="FF1C1411",
            stroke_width=3.6,
        )

    # 4. Dizzy Spinning Spiral Eyes (`defeated`)
    dizzy_root = ET.SubElement(
        ab, "Node", {"x": f"{cx:.1f}", "y": f"{cy:.1f}", "opacity": "0.0", "name": "DizzyRoot", "id": ids.next()}
    )
    dizzy_root_id = dizzy_root.get("id")
    assert dizzy_root_id
    dizzy_spin_ids: list[str] = []
    for side, sx in (("L", -half_dx), ("R", half_dx)):
        sp_node = ET.SubElement(
            dizzy_root, "Node", {"x": f"{sx:.1f}", "y": "0", "name": f"DizzySpin_{side}", "id": ids.next()}
        )
        dizzy_spin_ids.append(sp_node.get("id"))  # type: ignore[arg-type]
        add_polygon_shape(
            sp_node,
            f"DizzySpiral_{side}",
            spiral_points(max_r=10.0, turns=2.3, steps=24),
            ids,
            stroke_color="FF211815",
            stroke_width=2.3,
            closed=False,
        )
        add_ellipse_shape(
            sp_node,
            f"DizzyBg_{side}",
            24.0,
            24.0,
            ids,
            fill_color="FFFBF6EC",
            stroke_color="FF1F1815",
            stroke_width=2.6,
        )

    # 5. Victorious Gleaming Cartoon Star Glints tightly framing the squinting eye sockets!
    star_root = ET.SubElement(
        ab, "Node", {"x": f"{cx:.1f}", "y": f"{cy:.1f}", "opacity": "0.0", "scaleX": "0.2", "scaleY": "0.2", "name": "StarEyesRoot", "id": ids.next()}
    )
    star_root_id = star_root.get("id")
    assert star_root_id
    star_spin_ids: list[str] = []
    for side, sx, sy in (("L", -half_dx - 3.0, -3.5), ("R", half_dx + 4.0, -3.5)):
        st_node = ET.SubElement(
            star_root, "Node", {"x": f"{sx:.1f}", "y": f"{sy:.1f}", "name": f"StarEye_{side}", "id": ids.next()}
        )
        star_spin_ids.append(st_node.get("id"))  # type: ignore[arg-type]
        add_ellipse_shape(st_node, f"StarCore_{side}", 4.5, 4.5, ids, fill_color="FFFFFBF0")
        add_polygon_shape(
            st_node,
            f"StarShape_{side}",
            star4_points(outer_r=12.5, inner_r=3.8),
            ids,
            fill_color="FFF4BE3B",
            stroke_color="FF1E1714",
            stroke_width=2.0,
        )

    # --- Animations inside LooneyEyesComponent ---
    anim_blink_loop = ET.SubElement(
        ab, "LinearAnimation", {"fps": "60", "duration": "288", "loopValue": "loop", "name": "eyes_blink_loop", "id": ids.next()}
    )
    add_double_track(
        anim_blink_loop,
        blink_root_id,
        18,
        [
            (0, 0.0, "hold", None),
            (53, 1.0, "hold", None),
            (63, 0.0, "hold", None),
            (209, 1.0, "hold", None),
            (219, 0.0, "hold", None),
            (225, 1.0, "hold", None),
            (235, 0.0, "hold", None),
            (288, 0.0, "hold", None),
        ],
        ids,
    )
    add_double_track(
        anim_blink_loop,
        blink_root_id,
        17,
        [
            (0, 0.05, "hold", None),
            (53, 0.12, "cubic", (0.2, 0.0, 0.3, 1.0)),
            (56, 1.12, "cubic", (0.4, 0.0, 0.6, 1.0)),
            (59, 1.04, "cubic", (0.2, 0.0, 0.2, 1.0)),
            (63, 0.05, "hold", None),
            (209, 0.12, "cubic", (0.2, 0.0, 0.3, 1.0)),
            (212, 1.10, "cubic", (0.4, 0.0, 0.6, 1.0)),
            (215, 1.02, "cubic", (0.2, 0.0, 0.2, 1.0)),
            (219, 0.05, "hold", None),
            (225, 0.12, "cubic", (0.2, 0.0, 0.3, 1.0)),
            (228, 1.14, "cubic", (0.4, 0.0, 0.6, 1.0)),
            (231, 1.04, "cubic", (0.2, 0.0, 0.2, 1.0)),
            (235, 0.05, "hold", None),
            (288, 0.05, "hold", None),
        ],
        ids,
    )

    anim_blink_now = ET.SubElement(
        ab, "LinearAnimation", {"fps": "60", "duration": "14", "loopValue": "oneShot", "name": "eyes_blink_now", "id": ids.next()}
    )
    add_double_track(anim_blink_now, blink_root_id, 18, [(0, 1.0, "hold", None), (13, 0.0, "hold", None)], ids)
    add_double_track(
        anim_blink_now,
        blink_root_id,
        17,
        [(0, 0.1, "cubic", (0.2, 0, 0.3, 1)), (4, 1.15, "cubic", (0.3, 0, 0.5, 1)), (12, 0.05, "hold", None)],
        ids,
    )

    anim_blink_off = ET.SubElement(
        ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "eyes_blink_off", "id": ids.next()}
    )
    add_double_track(anim_blink_off, blink_root_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(anim_blink_off, blink_root_id, 17, [(0, 0.05, "hold", None)], ids)

    def make_mode_anim(name: str, duration: int, loop: str) -> ET.Element:
        return ET.SubElement(
            ab, "LinearAnimation", {"fps": "60", "duration": str(duration), "loopValue": loop, "name": name, "id": ids.next()}
        )

    def clear_others(anim: ET.Element, active: str) -> None:
        if active != "smug":
            add_double_track(anim, smug_root_id, 18, [(0, 0.0, "hold", None)], ids)
        if active != "pop":
            add_double_track(anim, pop_root_id, 18, [(0, 0.0, "hold", None)], ids)
            add_double_track(anim, pop_root_id, 16, [(0, 0.1, "hold", None)], ids)
            add_double_track(anim, pop_root_id, 17, [(0, 0.1, "hold", None)], ids)
        if active != "dizzy":
            add_double_track(anim, dizzy_root_id, 18, [(0, 0.0, "hold", None)], ids)
        if active != "star":
            add_double_track(anim, star_root_id, 18, [(0, 0.0, "hold", None)], ids)
            add_double_track(anim, star_root_id, 16, [(0, 0.2, "hold", None)], ids)
            add_double_track(anim, star_root_id, 17, [(0, 0.2, "hold", None)], ids)

    anim_mode_normal = make_mode_anim("eyes_mode_normal", 6, "oneShot")
    clear_others(anim_mode_normal, "none")

    anim_mode_smug = make_mode_anim("eyes_mode_smug", 60, "loop")
    clear_others(anim_mode_smug, "smug")
    add_double_track(anim_mode_smug, smug_root_id, 18, [(0, 0.96, "hold", None), (60, 0.96, "hold", None)], ids)
    add_double_track(
        anim_mode_smug,
        smug_root_id,
        14,
        [(0, cy - 9.0, "cubic", (0.42, 0, 0.58, 1)), (30, cy - 11.5, "cubic", (0.42, 0, 0.58, 1)), (60, cy - 9.0, "linear", None)],
        ids,
    )
    add_double_track(
        anim_mode_smug,
        smug_brow_id,
        14,
        [(0, -13.0, "cubic", (0.3, 0, 0.5, 1)), (24, -18.5, "cubic", (0.3, 0, 0.5, 1)), (60, -13.0, "linear", None)],
        ids,
    )

    anim_mode_pop = make_mode_anim("eyes_mode_pop", 48, "loop")
    clear_others(anim_mode_pop, "pop")
    add_double_track(anim_mode_pop, pop_root_id, 18, [(0, 1.0, "hold", None), (48, 1.0, "hold", None)], ids)
    add_double_track(
        anim_mode_pop,
        pop_root_id,
        16,
        [
            (0, 0.72, "cubic", (0.15, 0.0, 0.2, 1.0)),
            (4, 1.48, "elastic", (1, 1.25, 0.26)),
            (16, 1.28, "cubic", (0.4, 0, 0.6, 1)),
            (24, 1.38, "cubic", (0.4, 0, 0.6, 1)),
            (32, 1.26, "cubic", (0.4, 0, 0.6, 1)),
            (40, 1.36, "cubic", (0.4, 0, 0.6, 1)),
            (48, 1.28, "linear", None),
        ],
        ids,
    )
    add_double_track(
        anim_mode_pop,
        pop_root_id,
        17,
        [
            (0, 1.30, "cubic", (0.15, 0.0, 0.2, 1.0)),
            (4, 1.56, "elastic", (1, 1.25, 0.26)),
            (16, 1.32, "cubic", (0.4, 0, 0.6, 1)),
            (24, 1.44, "cubic", (0.4, 0, 0.6, 1)),
            (32, 1.30, "cubic", (0.4, 0, 0.6, 1)),
            (40, 1.40, "cubic", (0.4, 0, 0.6, 1)),
            (48, 1.32, "linear", None),
        ],
        ids,
    )
    # Frantic comic pinprick pupil shrink & tremble!
    for pid in pop_pupil_scale_ids:
        add_double_track(
            anim_mode_pop,
            pid,
            16,
            [(0, 0.80, "cubic", (0.3, 0, 0.5, 1)), (8, 1.12, "cubic", (0.3, 0, 0.5, 1)), (16, 0.76, "cubic", (0.3, 0, 0.5, 1)), (24, 1.08, "cubic", (0.3, 0, 0.5, 1)), (36, 0.78, "cubic", (0.3, 0, 0.5, 1)), (48, 0.80, "linear", None)],
            ids,
        )
        add_double_track(
            anim_mode_pop,
            pid,
            17,
            [(0, 0.80, "cubic", (0.3, 0, 0.5, 1)), (8, 1.12, "cubic", (0.3, 0, 0.5, 1)), (16, 0.76, "cubic", (0.3, 0, 0.5, 1)), (24, 1.08, "cubic", (0.3, 0, 0.5, 1)), (36, 0.78, "cubic", (0.3, 0, 0.5, 1)), (48, 0.80, "linear", None)],
            ids,
        )

    anim_pop_oneshot = make_mode_anim("eyes_pop_oneshot", 36, "oneShot")
    clear_others(anim_pop_oneshot, "pop")
    add_double_track(anim_pop_oneshot, pop_root_id, 18, [(0, 1.0, "hold", None), (31, 1.0, "cubic", (0.4, 0, 0.6, 1)), (36, 0.0, "hold", None)], ids)
    add_double_track(
        anim_pop_oneshot,
        pop_root_id,
        16,
        [(0, 0.55, "cubic", (0.1, 0, 0.2, 1)), (4, 1.68, "elastic", (1, 1.35, 0.25)), (28, 1.30, "cubic", (0.4, 0, 0.8, 1)), (36, 0.1, "hold", None)],
        ids,
    )
    add_double_track(
        anim_pop_oneshot,
        pop_root_id,
        17,
        [(0, 1.35, "cubic", (0.1, 0, 0.2, 1)), (4, 1.72, "elastic", (1, 1.35, 0.25)), (28, 1.34, "cubic", (0.4, 0, 0.8, 1)), (36, 0.1, "hold", None)],
        ids,
    )

    anim_mode_dizzy = make_mode_anim("eyes_mode_dizzy", 60, "loop")
    clear_others(anim_mode_dizzy, "dizzy")
    add_double_track(anim_mode_dizzy, dizzy_root_id, 18, [(0, 0.96, "hold", None), (60, 0.96, "hold", None)], ids)
    add_double_track(anim_mode_dizzy, dizzy_spin_ids[0], 15, [(0, 0.0, "linear", None), (60, 6.2832, "linear", None)], ids)
    add_double_track(anim_mode_dizzy, dizzy_spin_ids[1], 15, [(0, 0.0, "linear", None), (60, -6.2832, "linear", None)], ids)

    anim_mode_star = make_mode_anim("eyes_mode_star", 48, "loop")
    clear_others(anim_mode_star, "star")
    add_double_track(anim_mode_star, star_root_id, 18, [(0, 1.0, "hold", None), (48, 1.0, "hold", None)], ids)
    add_double_track(
        anim_mode_star,
        star_root_id,
        16,
        [(0, 0.92, "cubic", (0.3, 0, 0.5, 1)), (12, 1.24, "elastic", (1, 0.85, 0.35)), (24, 0.95, "cubic", (0.3, 0, 0.5, 1)), (36, 1.20, "cubic", (0.3, 0, 0.5, 1)), (48, 0.92, "linear", None)],
        ids,
    )
    add_double_track(
        anim_mode_star,
        star_root_id,
        17,
        [(0, 0.92, "cubic", (0.3, 0, 0.5, 1)), (12, 1.24, "elastic", (1, 0.85, 0.35)), (24, 0.95, "cubic", (0.3, 0, 0.5, 1)), (36, 1.20, "cubic", (0.3, 0, 0.5, 1)), (48, 0.92, "linear", None)],
        ids,
    )
    add_double_track(anim_mode_star, star_spin_ids[0], 15, [(0, -0.22, "cubic", (0.4, 0, 0.6, 1)), (24, 0.22, "cubic", (0.4, 0, 0.6, 1)), (48, -0.22, "linear", None)], ids)
    add_double_track(anim_mode_star, star_spin_ids[1], 15, [(0, 0.22, "cubic", (0.4, 0, 0.6, 1)), (24, -0.22, "cubic", (0.4, 0, 0.6, 1)), (48, 0.22, "linear", None)], ids)

    # One-shot Victory Star Flash on `winFlourish` trigger!
    anim_star_oneshot = make_mode_anim("eyes_star_oneshot", 34, "oneShot")
    clear_others(anim_star_oneshot, "star")
    add_double_track(anim_star_oneshot, star_root_id, 18, [(0, 1.0, "hold", None), (28, 1.0, "cubic", (0.4, 0, 0.6, 1)), (34, 0.0, "hold", None)], ids)
    add_double_track(
        anim_star_oneshot,
        star_root_id,
        16,
        [(0, 0.35, "cubic", (0.1, 0, 0.2, 1)), (6, 1.38, "elastic", (1, 1.0, 0.30)), (28, 1.05, "cubic", (0.4, 0, 0.7, 1)), (34, 0.2, "hold", None)],
        ids,
    )
    add_double_track(
        anim_star_oneshot,
        star_root_id,
        17,
        [(0, 0.35, "cubic", (0.1, 0, 0.2, 1)), (6, 1.38, "elastic", (1, 1.0, 0.30)), (28, 1.05, "cubic", (0.4, 0, 0.7, 1)), (34, 0.2, "hold", None)],
        ids,
    )

    sm = ET.SubElement(ab, "StateMachine", {"name": cfg["stateMachine"], "id": sm_id})

    # BlinkLayer
    bl = ET.SubElement(sm, "StateMachineLayer", {"name": "BlinkLayer", "id": ids.next()})
    bl_entry = ET.SubElement(bl, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    bl_any = ET.SubElement(bl, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(bl, "ExitState", {"x": "680", "y": "-180", "id": ids.next()})
    st_bl_loop = ET.SubElement(bl, "AnimationState", {"x": "220", "y": "0", "animationId": anim_blink_loop.get("id"), "id": ids.next()})
    st_bl_now = ET.SubElement(bl, "AnimationState", {"x": "460", "y": "0", "animationId": anim_blink_now.get("id"), "id": ids.next()})
    st_bl_off = ET.SubElement(bl, "AnimationState", {"x": "220", "y": "160", "animationId": anim_blink_off.get("id"), "id": ids.next()})

    make_transition(bl_entry, st_bl_loop.get("id"), ids, duration=0)  # type: ignore[arg-type]
    t_off = make_transition(bl_any, st_bl_off.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(t_off, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=True)
    for skip_pose in ("shocked", "defeated", "victorious"):
        t_skip = make_transition(bl_any, st_bl_off.get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(t_skip, f"{fvm}-{face_vm_ids['pose']}", ids, enum_val_id=pose_value_ids[skip_pose])
    for normal_pose in ("idle", "speaking", "smug", "deadlock", "dancing"):
        t_res = make_transition(st_bl_off, st_bl_loop.get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(t_res, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=False)
        make_vm_cond(t_res, f"{fvm}-{face_vm_ids['pose']}", ids, enum_val_id=pose_value_ids[normal_pose])
    t_trig_blink = make_transition(st_bl_loop, st_bl_now.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(t_trig_blink, f"{fvm}-{face_vm_ids['blinkNow']}", ids, is_trigger=True)
    make_transition(st_bl_now, st_bl_loop.get("id"), ids, duration=0, exit_time=100)  # type: ignore[arg-type]

    # EyeModeLayer
    ml = ET.SubElement(sm, "StateMachineLayer", {"name": "EyeModeLayer", "id": ids.next()})
    ml_entry = ET.SubElement(ml, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    ml_any = ET.SubElement(ml, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(ml, "ExitState", {"x": "940", "y": "-180", "id": ids.next()})

    st_norm = ET.SubElement(ml, "AnimationState", {"x": "220", "y": "0", "animationId": anim_mode_normal.get("id"), "id": ids.next()})
    st_smug = ET.SubElement(ml, "AnimationState", {"x": "460", "y": "0", "animationId": anim_mode_smug.get("id"), "id": ids.next()})
    st_pop = ET.SubElement(ml, "AnimationState", {"x": "700", "y": "0", "animationId": anim_mode_pop.get("id"), "id": ids.next()})
    st_pop1 = ET.SubElement(ml, "AnimationState", {"x": "220", "y": "160", "animationId": anim_pop_oneshot.get("id"), "id": ids.next()})
    st_dizzy = ET.SubElement(ml, "AnimationState", {"x": "460", "y": "160", "animationId": anim_mode_dizzy.get("id"), "id": ids.next()})
    st_star = ET.SubElement(ml, "AnimationState", {"x": "700", "y": "160", "animationId": anim_mode_star.get("id"), "id": ids.next()})
    st_star1 = ET.SubElement(ml, "AnimationState", {"x": "940", "y": "160", "animationId": anim_star_oneshot.get("id"), "id": ids.next()})

    make_transition(ml_entry, st_norm.get("id"), ids, duration=0)  # type: ignore[arg-type]
    for pname, st in (
        ("idle", st_norm),
        ("speaking", st_norm),
        ("deadlock", st_norm),
        ("dancing", st_norm),
        ("smug", st_smug),
        ("shocked", st_pop),
        ("defeated", st_dizzy),
        ("victorious", st_star),
    ):
        tr = make_transition(ml_any, st.get("id"), ids, duration=50)  # type: ignore[arg-type]
        make_vm_cond(tr, f"{fvm}-{face_vm_ids['pose']}", ids, enum_val_id=pose_value_ids[pname])
        make_vm_cond(tr, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=False)

    tr_rm = make_transition(ml_any, st_norm.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_rm, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=True)

    tr_lose = make_transition(ml_any, st_pop1.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_lose, f"{fvm}-{face_vm_ids['loseWince']}", ids, is_trigger=True)
    make_vm_cond(tr_lose, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=False)
    make_transition(st_pop1, st_norm.get("id"), ids, duration=60, exit_time=100)  # type: ignore[arg-type]

    tr_win = make_transition(ml_any, st_star1.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_win, f"{fvm}-{face_vm_ids['winFlourish']}", ids, is_trigger=True)
    make_vm_cond(tr_win, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=False)
    make_transition(st_star1, st_norm.get("id"), ids, duration=60, exit_time=100)  # type: ignore[arg-type]

    return ab_id, sm_id


def build_cartoon_fx_component(
    root: ET.Element,
    manifest: dict,
    face_vm_ids: dict[str, str],
    pose_value_ids: dict[str, str],
    ids: IdGen,
) -> tuple[str, str]:
    """Builds the reusable `CartoonFXComponent` (`isComponent="true"`) mounted IN FRONT OF HATS."""
    cfg = manifest["components"]["fxComponent"]
    w, h = float(cfg["width"]), float(cfg["height"])
    cx, cy = w / 2.0, h / 2.0
    fvm = face_vm_ids["vm"]

    ab_id = ids.next()
    sm_id = ids.next()
    style_id = ids.next()
    ab = ET.SubElement(
        root,
        "Artboard",
        {
            "isComponent": "true",
            "clip": "false",
            "x": "820",
            "y": "260",
            "originX": "0.5",
            "originY": "0.5",
            "width": f"{w:.0f}",
            "height": f"{h:.0f}",
            "styleId": style_id,
            "viewModelId": fvm,
            "viewModelInstanceId": face_vm_ids["defaultInst"],
            "defaultStateMachineId": sm_id,
            "name": cfg["name"],
            "id": ab_id,
        },
    )
    ET.SubElement(ab, "LayoutComponentStyle", {"id": style_id})
    ET.SubElement(root, "ComponentAsset", {"artboardId": ab_id, "name": cfg["name"], "id": ids.next()})

    # 1. Speaking Rhetoric Ticks (double-stroked ivory-over-ink so they pop on BOTH light & dark stages!)
    speak_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx - 102.0:.1f}", "y": f"{cy + 46.0:.1f}", "opacity": "0.0", "scaleX": "0.5", "scaleY": "0.5", "name": "SpeakTicksRoot", "id": ids.next()},
    )
    speak_id = speak_root.get("id")
    assert speak_id
    for idx, pts in enumerate([
        [(0.0, -10.0), (-20.0, -20.0)],
        [(-4.0, 2.0), (-26.0, 3.0)],
        [(0.0, 14.0), (-19.0, 24.0)],
    ]):
        add_polygon_shape(
            speak_root, f"SpeakRayCore_{idx}", pts, ids, stroke_color="FFFFF0C4", stroke_width=2.6, closed=False
        )
        add_polygon_shape(
            speak_root, f"SpeakRay_{idx}", pts, ids, stroke_color="FF1E1714", stroke_width=5.6, closed=False
        )

    # 2. Explosive Comic Shout Burst + Megaphone Sound-Wave Arcs (double-stroked for light & dark stages!)
    shout_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx - 104.0:.1f}", "y": f"{cy + 42.0:.1f}", "opacity": "0.0", "scaleX": "0.2", "scaleY": "0.2", "name": "ShoutBurstRoot", "id": ids.next()},
    )
    shout_id = shout_root.get("id")
    assert shout_id
    for idx, pts in enumerate([
        [(-4.0, -22.0), (-36.0, -44.0)],
        [(-10.0, -10.0), (-46.0, -18.0)],
        [(-12.0, 4.0), (-52.0, 6.0)],
        [(-10.0, 18.0), (-44.0, 28.0)],
        [(-4.0, 30.0), (-34.0, 50.0)],
    ]):
        add_polygon_shape(
            shout_root, f"ShoutRayCore_{idx}", pts, ids, stroke_color="FFFFF3CC", stroke_width=2.8, closed=False
        )
        add_polygon_shape(
            shout_root, f"ShoutRay_{idx}", pts, ids, stroke_color="FF1E1714", stroke_width=6.2, closed=False
        )
    # Curved megaphone sound-wave arcs
    add_polygon_shape(
        shout_root,
        "ShoutWaveInner",
        [(-26.0, -24.0), (-36.0, -8.0), (-38.0, 6.0), (-34.0, 20.0), (-24.0, 30.0)],
        ids,
        stroke_color="FFD4532A",
        stroke_width=3.4,
        closed=False,
    )
    add_polygon_shape(
        shout_root,
        "ShoutWaveOuter",
        [(-42.0, -34.0), (-56.0, -12.0), (-58.0, 6.0), (-52.0, 26.0), (-40.0, 42.0)],
        ids,
        stroke_color="FFF2BA3A",
        stroke_width=3.0,
        closed=False,
    )

    # 3. Smug Playful Diamond Sparkle Gleam (outer cheek/brow twinkle!)
    smug_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx + 68.0:.1f}", "y": f"{cy - 22.0:.1f}", "opacity": "0.0", "scaleX": "0.2", "scaleY": "0.2", "name": "SmugGleamRoot", "id": ids.next()},
    )
    smug_id = smug_root.get("id")
    assert smug_id
    add_polygon_shape(
        smug_root,
        "SmugStarBig",
        star4_points(outer_r=17.0, inner_r=4.2),
        ids,
        fill_color="FFFFF3C4",
        stroke_color="FF1E1714",
        stroke_width=2.2,
    )
    add_polygon_shape(
        smug_root,
        "SmugStarSmall",
        star4_points(outer_r=8.5, inner_r=2.4),
        ids,
        fill_color="FFF4C23F",
        stroke_color="FF1E1714",
        stroke_width=1.6,
        x=20.0,
        y=-18.0,
    )

    # 4. Tex Avery Shock FX: Twin Crackling Lightning Bolts + Arcing Sweat Droplets + Hat-Pop Speed Lines!
    shock_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx:.1f}", "y": f"{cy:.1f}", "opacity": "0.0", "scaleX": "0.2", "scaleY": "0.2", "name": "ShockFXRoot", "id": ids.next()},
    )
    shock_id = shock_root.get("id")
    assert shock_id
    # Flying cartoon sweat teardrop + 2 mini droplets (right cheek/temple)
    sweat_node = ET.SubElement(
        shock_root, "Node", {"x": "78.0", "y": "-8.0", "name": "SweatArcNode", "id": ids.next()}
    )
    sweat_id = sweat_node.get("id")
    assert sweat_id
    drop_pts = [(0.0, -16.0), (9.0, 2.0), (7.0, 12.0), (0.0, 15.0), (-7.0, 12.0), (-9.0, 2.0)]
    add_polygon_shape(
        sweat_node, "SweatDropMain", drop_pts, ids, fill_color="FF94D8F8", stroke_color="FF1E1714", stroke_width=2.6
    )
    add_ellipse_shape(sweat_node, "SweatShine", 3.5, 6.5, ids, x=-2.5, y=2.5, fill_color="FFFFFFFF")
    mini_drop = [(0.0, -7.0), (4.5, 1.0), (3.2, 6.0), (0.0, 7.5), (-3.2, 6.0), (-4.5, 1.0)]
    add_polygon_shape(
        sweat_node, "SweatMini1", mini_drop, ids, fill_color="FF94D8F8", stroke_color="FF1E1714", stroke_width=2.0, x=22.0, y=-18.0
    )
    add_polygon_shape(
        sweat_node, "SweatMini2", mini_drop, ids, fill_color="FF94D8F8", stroke_color="FF1E1714", stroke_width=1.8, x=28.0, y=12.0
    )
    # Twin crackling golden lightning bolts cleanly fanning outside the upper-right temple!
    bolt_main = [(76.0, -52.0), (102.0, -86.0), (90.0, -80.0), (118.0, -118.0), (88.0, -90.0), (100.0, -90.0)]
    add_polygon_shape(
        shock_root, "ShockBoltMain", bolt_main, ids, fill_color="FFF6CC44", stroke_color="FF1E1714", stroke_width=2.6
    )
    bolt_side = [(-78.0, -48.0), (-102.0, -78.0), (-90.0, -74.0), (-112.0, -104.0), (-86.0, -80.0), (-96.0, -80.0)]
    add_polygon_shape(
        shock_root, "ShockBoltLeft", bolt_side, ids, fill_color="FFF6CC44", stroke_color="FF1E1714", stroke_width=2.4
    )
    # Classic Looney Tunes vertical motion speed lines shooting under the airborne popped hat!
    for idx, (lx, ly0, ly1) in enumerate([(-28.0, -54.0, -86.0), (6.0, -60.0, -96.0), (36.0, -52.0, -84.0)]):
        add_polygon_shape(
            shock_root,
            f"HatPopSpeedCore_{idx}",
            [(lx, ly0), (lx + 2.0, ly1)],
            ids,
            stroke_color="FFFFF0C2",
            stroke_width=2.4,
            closed=False,
        )
        add_polygon_shape(
            shock_root,
            f"HatPopSpeedLine_{idx}",
            [(lx, ly0), (lx + 2.0, ly1)],
            ids,
            stroke_color="FF1E1714",
            stroke_width=5.4,
            closed=False,
        )

    # 5. Deadlock Teakettle Fury: Crimson Anger Vein + Twin Billowing Steam Clouds from BOTH ears!
    anger_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx:.1f}", "y": f"{cy:.1f}", "opacity": "0.0", "name": "AngerVeinRoot", "id": ids.next()},
    )
    anger_id = anger_root.get("id")
    assert anger_id
    # Crimson 4-corner comic anger vein cleanly placed outside the upper-right temple!
    vein_node = ET.SubElement(
        anger_root, "Node", {"x": "78.0", "y": "-46.0", "scaleX": "1.0", "scaleY": "1.0", "name": "VeinPulseNode", "id": ids.next()}
    )
    vein_id = vein_node.get("id")
    assert vein_id
    for idx, pts in enumerate([
        [(-14.0, -4.5), (-4.5, -4.5), (-4.5, -14.0)],
        [(14.0, -4.5), (4.5, -4.5), (4.5, -14.0)],
        [(-14.0, 4.5), (-4.5, 4.5), (-4.5, 14.0)],
        [(14.0, 4.5), (4.5, 4.5), (4.5, 14.0)],
    ]):
        add_polygon_shape(
            vein_node, f"VeinArm_{idx}", pts, ids, stroke_color="FFD13026", stroke_width=4.0, closed=False
        )
    # Left & Right billowing cartoon steam jets (layered puffs + motion lines!)
    steam_l = ET.SubElement(
        anger_root, "Node", {"x": "-92.0", "y": "-18.0", "scaleX": "0.7", "scaleY": "0.7", "name": "SteamLeftNode", "id": ids.next()}
    )
    steam_l_id = steam_l.get("id")
    assert steam_l_id
    add_polygon_shape(
        steam_l, "SteamPuffL1", cloud_puff_points(24.0, 17.0), ids, fill_color="FFFFFCF5", stroke_color="FF1E1714", stroke_width=2.8, x=-18.0, y=-12.0
    )
    add_polygon_shape(
        steam_l, "SteamPuffL2", cloud_puff_points(15.0, 11.0), ids, fill_color="FFFFF8EA", stroke_color="FF1E1714", stroke_width=2.4, x=8.0, y=4.0
    )
    add_polygon_shape(
        steam_l, "SteamJetL", [(20.0, 10.0), (4.0, 2.0)], ids, stroke_color="FF1E1714", stroke_width=2.4, closed=False
    )

    steam_r = ET.SubElement(
        anger_root, "Node", {"x": "94.0", "y": "-12.0", "scaleX": "0.7", "scaleY": "0.7", "name": "SteamRightNode", "id": ids.next()}
    )
    steam_r_id = steam_r.get("id")
    assert steam_r_id
    add_polygon_shape(
        steam_r, "SteamPuffR1", cloud_puff_points(24.0, 17.0), ids, fill_color="FFFFFCF5", stroke_color="FF1E1714", stroke_width=2.8, x=20.0, y=-14.0
    )
    add_polygon_shape(
        steam_r, "SteamPuffR2", cloud_puff_points(15.0, 11.0), ids, fill_color="FFFFF8EA", stroke_color="FF1E1714", stroke_width=2.4, x=-6.0, y=4.0
    )
    add_polygon_shape(
        steam_r, "SteamJetR", [(-18.0, 10.0), (-2.0, 2.0)], ids, stroke_color="FF1E1714", stroke_width=2.4, closed=False
    )

    # 6. Defeated Looney Tunes Orbiting 3-Star Dizzy Halo (orbiting cleanly around tall hat crowns!)
    dizzy_fx_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx:.1f}", "y": f"{cy - 114.0:.1f}", "opacity": "0.0", "name": "DizzyHaloRoot", "id": ids.next()},
    )
    dizzy_fx_id = dizzy_fx_root.get("id")
    assert dizzy_fx_id
    # Subtle comic elliptical motion ring (warm gold over dark ink for universal contrast)
    add_ellipse_shape(
        dizzy_fx_root,
        "DizzyOrbitRingCore",
        142.0,
        34.0,
        ids,
        stroke_color="FFF6D26A",
        stroke_width=1.8,
        opacity=0.68,
    )
    add_ellipse_shape(
        dizzy_fx_root,
        "DizzyOrbitRing",
        142.0,
        34.0,
        ids,
        stroke_color="FF231A15",
        stroke_width=3.8,
        opacity=0.55,
    )
    halo_star_ids: list[str] = []
    for idx, (r_out, r_in, col) in enumerate([
        (14.5, 6.2, "FFF6C942"),
        (12.0, 5.0, "FFFFE899"),
        (11.0, 4.6, "FFE89B35"),
    ]):
        sn = ET.SubElement(
            dizzy_fx_root, "Node", {"x": "0", "y": "0", "name": f"HaloStar_{idx}", "id": ids.next()}
        )
        halo_star_ids.append(sn.get("id"))  # type: ignore[arg-type]
        add_polygon_shape(
            sn,
            f"HaloStarShape_{idx}",
            star5_points(outer_r=r_out, inner_r=r_in),
            ids,
            fill_color=col,
            stroke_color="FF1E1714",
            stroke_width=2.1,
        )

    # 7. Victorious Crown Sparkles + Celebratory Confetti Arc (cleanly ABOVE crown/hat!)
    spark_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx:.1f}", "y": f"{cy - 98.0:.1f}", "opacity": "0.0", "scaleX": "0.2", "scaleY": "0.2", "name": "VictorySparklesRoot", "id": ids.next()},
    )
    spark_id = spark_root.get("id")
    assert spark_id
    for idx, (sx, sy, rad) in enumerate([
        (-88.0, 26.0, 14.0),
        (-36.0, -14.0, 17.5),
        (36.0, -18.0, 15.5),
        (92.0, 22.0, 13.5),
    ]):
        add_polygon_shape(
            spark_root,
            f"CrownStar_{idx}",
            star4_points(outer_r=rad, inner_r=rad * 0.30),
            ids,
            fill_color="FFF4C23F",
            stroke_color="FF1E1714",
            stroke_width=2.1,
            x=sx,
            y=sy,
        )
    # Two celebratory ruby & turquoise paper confetti diamonds
    diamond = [(0.0, -8.0), (6.0, 0.0), (0.0, 8.0), (-6.0, 0.0)]
    add_polygon_shape(
        spark_root, "ConfettiRuby", diamond, ids, fill_color="FFD43832", stroke_color="FF1E1714", stroke_width=1.8, x=-64.0, y=-6.0
    )
    add_polygon_shape(
        spark_root, "ConfettiTeal", diamond, ids, fill_color="FF2F947E", stroke_color="FF1E1714", stroke_width=1.8, x=68.0, y=-8.0
    )

    all_fx = (
        ("speak", speak_id),
        ("shout", shout_id),
        ("smug", smug_id),
        ("shock", shock_id),
        ("anger", anger_id),
        ("dizzy", dizzy_fx_id),
        ("spark", spark_id),
    )

    def clear_fx(anim: ET.Element, active: str) -> None:
        for nm, oid in all_fx:
            if nm != active:
                add_double_track(anim, oid, 18, [(0, 0.0, "hold", None)], ids)

    # --- Animations inside CartoonFXComponent ---
    anim_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "fx_idle", "id": ids.next()})
    clear_fx(anim_idle, "none")

    anim_speaking = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "36", "loopValue": "loop", "name": "fx_speaking", "id": ids.next()})
    clear_fx(anim_speaking, "speak")
    add_double_track(anim_speaking, speak_id, 18, [(0, 0.90, "cubic", (0.3, 0, 0.5, 1)), (9, 0.15, "cubic", (0.3, 0, 0.5, 1)), (18, 0.92, "cubic", (0.3, 0, 0.5, 1)), (27, 0.15, "cubic", (0.3, 0, 0.5, 1)), (36, 0.90, "linear", None)], ids)
    add_double_track(anim_speaking, speak_id, 16, [(0, 0.72, "cubic", (0.2, 0, 0.3, 1)), (6, 1.08, "cubic", (0.3, 0, 0.5, 1)), (18, 0.74, "cubic", (0.2, 0, 0.3, 1)), (24, 1.06, "cubic", (0.3, 0, 0.5, 1)), (36, 0.72, "linear", None)], ids)
    add_double_track(anim_speaking, speak_id, 17, [(0, 0.72, "cubic", (0.2, 0, 0.3, 1)), (6, 1.08, "cubic", (0.3, 0, 0.5, 1)), (18, 0.74, "cubic", (0.2, 0, 0.3, 1)), (24, 1.06, "cubic", (0.3, 0, 0.5, 1)), (36, 0.72, "linear", None)], ids)

    anim_shout = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "28", "loopValue": "oneShot", "name": "fx_shout", "id": ids.next()})
    clear_fx(anim_shout, "shout")
    add_double_track(anim_shout, shout_id, 18, [(0, 1.0, "hold", None), (20, 1.0, "cubic", (0.4, 0, 0.6, 1)), (28, 0.0, "hold", None)], ids)
    add_double_track(anim_shout, shout_id, 16, [(0, 0.25, "cubic", (0.1, 0, 0.2, 1)), (5, 1.32, "elastic", (1, 1.0, 0.28)), (28, 1.02, "linear", None)], ids)
    add_double_track(anim_shout, shout_id, 17, [(0, 0.25, "cubic", (0.1, 0, 0.2, 1)), (5, 1.32, "elastic", (1, 1.0, 0.28)), (28, 1.02, "linear", None)], ids)

    anim_smug = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "72", "loopValue": "loop", "name": "fx_smug", "id": ids.next()})
    clear_fx(anim_smug, "smug")
    add_double_track(anim_smug, smug_id, 18, [(0, 0.0, "hold", None), (8, 1.0, "cubic", (0.2, 0, 0.4, 1)), (36, 0.95, "cubic", (0.4, 0, 0.6, 1)), (54, 0.0, "hold", None), (72, 0.0, "hold", None)], ids)
    add_double_track(anim_smug, smug_id, 16, [(0, 0.2, "hold", None), (8, 0.3, "cubic", (0.1, 0, 0.2, 1)), (16, 1.18, "elastic", (1, 0.9, 0.32)), (40, 0.92, "cubic", (0.4, 0, 0.6, 1)), (54, 0.2, "hold", None), (72, 0.2, "hold", None)], ids)
    add_double_track(anim_smug, smug_id, 17, [(0, 0.2, "hold", None), (8, 0.3, "cubic", (0.1, 0, 0.2, 1)), (16, 1.18, "elastic", (1, 0.9, 0.32)), (40, 0.92, "cubic", (0.4, 0, 0.6, 1)), (54, 0.2, "hold", None), (72, 0.2, "hold", None)], ids)
    add_double_track(anim_smug, smug_id, 15, [(0, -0.20, "cubic", (0.3, 0, 0.5, 1)), (36, 0.28, "cubic", (0.3, 0, 0.5, 1)), (72, -0.20, "linear", None)], ids)

    anim_shock = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "fx_shock", "id": ids.next()})
    clear_fx(anim_shock, "shock")
    add_double_track(anim_shock, shock_id, 18, [(0, 1.0, "hold", None), (48, 1.0, "hold", None)], ids)
    add_double_track(anim_shock, shock_id, 16, [(0, 0.45, "cubic", (0.1, 0, 0.2, 1)), (6, 1.16, "elastic", (1, 1.1, 0.28)), (28, 1.02, "cubic", (0.4, 0, 0.6, 1)), (48, 1.08, "linear", None)], ids)
    add_double_track(anim_shock, shock_id, 17, [(0, 0.45, "cubic", (0.1, 0, 0.2, 1)), (6, 1.16, "elastic", (1, 1.1, 0.28)), (28, 1.02, "cubic", (0.4, 0, 0.6, 1)), (48, 1.08, "linear", None)], ids)
    add_double_track(anim_shock, sweat_id, 13, [(0, 74.0, "cubic", (0.2, 0, 0.4, 1)), (24, 92.0, "cubic", (0.3, 0, 0.5, 1)), (48, 74.0, "linear", None)], ids)
    add_double_track(anim_shock, sweat_id, 14, [(0, -14.0, "cubic", (0.2, 0, 0.4, 1)), (24, 10.0, "cubic", (0.3, 0, 0.5, 1)), (48, -14.0, "linear", None)], ids)

    anim_anger = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "36", "loopValue": "loop", "name": "fx_anger", "id": ids.next()})
    clear_fx(anim_anger, "anger")
    add_double_track(anim_anger, anger_id, 18, [(0, 1.0, "hold", None), (36, 1.0, "hold", None)], ids)
    # Pulsing crimson anger vein
    add_double_track(anim_anger, vein_id, 16, [(0, 0.84, "cubic", (0.2, 0, 0.4, 1)), (12, 1.28, "cubic", (0.4, 0, 0.6, 1)), (36, 0.84, "linear", None)], ids)
    add_double_track(anim_anger, vein_id, 17, [(0, 0.84, "cubic", (0.2, 0, 0.4, 1)), (12, 1.28, "cubic", (0.4, 0, 0.6, 1)), (36, 0.84, "linear", None)], ids)
    # Twin billowing Looney Tunes cartoon steam clouds shooting out BOTH ears!
    add_double_track(anim_anger, steam_l_id, 13, [(0, -82.0, "cubic", (0.15, 0, 0.35, 1)), (28, -124.0, "cubic", (0.3, 0, 0.6, 1)), (36, -82.0, "hold", None)], ids)
    add_double_track(anim_anger, steam_l_id, 14, [(0, -10.0, "cubic", (0.2, 0, 0.4, 1)), (28, -32.0, "cubic", (0.3, 0, 0.6, 1)), (36, -10.0, "hold", None)], ids)
    add_double_track(anim_anger, steam_l_id, 16, [(0, 0.55, "cubic", (0.15, 0, 0.3, 1)), (18, 1.18, "cubic", (0.3, 0, 0.6, 1)), (32, 0.85, "linear", None), (36, 0.55, "hold", None)], ids)
    add_double_track(anim_anger, steam_l_id, 17, [(0, 0.55, "cubic", (0.15, 0, 0.3, 1)), (18, 1.18, "cubic", (0.3, 0, 0.6, 1)), (32, 0.85, "linear", None), (36, 0.55, "hold", None)], ids)
    add_double_track(anim_anger, steam_l_id, 18, [(0, 0.95, "hold", None), (22, 0.95, "cubic", (0.4, 0, 0.6, 1)), (34, 0.0, "hold", None), (36, 0.95, "hold", None)], ids)

    add_double_track(anim_anger, steam_r_id, 13, [(0, 84.0, "cubic", (0.15, 0, 0.35, 1)), (28, 126.0, "cubic", (0.3, 0, 0.6, 1)), (36, 84.0, "hold", None)], ids)
    add_double_track(anim_anger, steam_r_id, 14, [(0, -8.0, "cubic", (0.2, 0, 0.4, 1)), (28, -30.0, "cubic", (0.3, 0, 0.6, 1)), (36, -8.0, "hold", None)], ids)
    add_double_track(anim_anger, steam_r_id, 16, [(0, 0.55, "cubic", (0.15, 0, 0.3, 1)), (18, 1.18, "cubic", (0.3, 0, 0.6, 1)), (32, 0.85, "linear", None), (36, 0.55, "hold", None)], ids)
    add_double_track(anim_anger, steam_r_id, 17, [(0, 0.55, "cubic", (0.15, 0, 0.3, 1)), (18, 1.18, "cubic", (0.3, 0, 0.6, 1)), (32, 0.85, "linear", None), (36, 0.55, "hold", None)], ids)
    add_double_track(anim_anger, steam_r_id, 18, [(0, 0.95, "hold", None), (22, 0.95, "cubic", (0.4, 0, 0.6, 1)), (34, 0.0, "hold", None), (36, 0.95, "hold", None)], ids)

    # Orbiting 3-star golden dizzy halo (`defeated`) — smooth 2.5D elliptical orbit!
    anim_dizzy = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "72", "loopValue": "loop", "name": "fx_dizzy", "id": ids.next()})
    clear_fx(anim_dizzy, "dizzy")
    add_double_track(anim_dizzy, dizzy_fx_id, 18, [(0, 1.0, "hold", None), (72, 1.0, "hold", None)], ids)
    add_double_track(anim_dizzy, dizzy_fx_id, 14, [(0, cy - 112.0, "cubic", (0.4, 0, 0.6, 1)), (36, cy - 120.0, "cubic", (0.4, 0, 0.6, 1)), (72, cy - 112.0, "linear", None)], ids)
    for idx, sid in enumerate(halo_star_ids):
        phase = idx * (2.0 * math.pi / 3.0)
        xs, ys, scales, rots = [], [], [], []
        for step in range(9):
            f = step * 9
            ang = phase + (step / 8.0) * 2.0 * math.pi
            ox = math.cos(ang) * 68.0
            oy = math.sin(ang) * 17.0
            sc = 0.82 + 0.34 * ((math.sin(ang) + 1.0) * 0.5)
            interp = "linear"
            xs.append((f, ox, interp, None))
            ys.append((f, oy, interp, None))
            scales.append((f, sc, interp, None))
            rots.append((f, (step / 8.0) * 6.2832 * (1.0 if idx % 2 == 0 else -1.0), interp, None))
        add_double_track(anim_dizzy, sid, 13, xs, ids)
        add_double_track(anim_dizzy, sid, 14, ys, ids)
        add_double_track(anim_dizzy, sid, 16, scales, ids)
        add_double_track(anim_dizzy, sid, 17, scales, ids)
        add_double_track(anim_dizzy, sid, 15, rots, ids)

    anim_spark = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "fx_spark", "id": ids.next()})
    clear_fx(anim_spark, "spark")
    add_double_track(anim_spark, spark_id, 18, [(0, 1.0, "hold", None), (48, 1.0, "hold", None)], ids)
    add_double_track(anim_spark, spark_id, 16, [(0, 0.88, "cubic", (0.2, 0, 0.4, 1)), (16, 1.18, "elastic", (1, 0.8, 0.35)), (48, 0.88, "linear", None)], ids)
    add_double_track(anim_spark, spark_id, 17, [(0, 0.88, "cubic", (0.2, 0, 0.4, 1)), (16, 1.18, "elastic", (1, 0.8, 0.35)), (48, 0.88, "linear", None)], ids)
    add_double_track(anim_spark, spark_id, 14, [(0, cy - 96.0, "cubic", (0.4, 0, 0.6, 1)), (24, cy - 108.0, "cubic", (0.4, 0, 0.6, 1)), (48, cy - 96.0, "linear", None)], ids)

    sm = ET.SubElement(ab, "StateMachine", {"name": cfg["stateMachine"], "id": sm_id})
    layer = ET.SubElement(sm, "StateMachineLayer", {"name": "FXLayer", "id": ids.next()})
    entry = ET.SubElement(layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    any_s = ET.SubElement(layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(layer, "ExitState", {"x": "940", "y": "-180", "id": ids.next()})

    st_idle = ET.SubElement(layer, "AnimationState", {"x": "220", "y": "0", "animationId": anim_idle.get("id"), "id": ids.next()})
    st_spk = ET.SubElement(layer, "AnimationState", {"x": "460", "y": "0", "animationId": anim_speaking.get("id"), "id": ids.next()})
    st_shout = ET.SubElement(layer, "AnimationState", {"x": "700", "y": "0", "animationId": anim_shout.get("id"), "id": ids.next()})
    st_smug = ET.SubElement(layer, "AnimationState", {"x": "940", "y": "0", "animationId": anim_smug.get("id"), "id": ids.next()})
    st_shock = ET.SubElement(layer, "AnimationState", {"x": "220", "y": "160", "animationId": anim_shock.get("id"), "id": ids.next()})
    st_anger = ET.SubElement(layer, "AnimationState", {"x": "460", "y": "160", "animationId": anim_anger.get("id"), "id": ids.next()})
    st_dizzy = ET.SubElement(layer, "AnimationState", {"x": "700", "y": "160", "animationId": anim_dizzy.get("id"), "id": ids.next()})
    st_spark = ET.SubElement(layer, "AnimationState", {"x": "940", "y": "160", "animationId": anim_spark.get("id"), "id": ids.next()})

    make_transition(entry, st_idle.get("id"), ids, duration=0)  # type: ignore[arg-type]

    for pname, st in (
        ("idle", st_idle),
        ("dancing", st_idle),
        ("speaking", st_spk),
        ("smug", st_smug),
        ("shocked", st_shock),
        ("deadlock", st_anger),
        ("defeated", st_dizzy),
        ("victorious", st_spark),
    ):
        tr = make_transition(any_s, st.get("id"), ids, duration=40)  # type: ignore[arg-type]
        make_vm_cond(tr, f"{fvm}-{face_vm_ids['pose']}", ids, enum_val_id=pose_value_ids[pname])
        make_vm_cond(tr, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=False)

    tr_rm = make_transition(any_s, st_idle.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_rm, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=True)

    tr_shout = make_transition(any_s, st_shout.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_shout, f"{fvm}-{face_vm_ids['shout']}", ids, is_trigger=True)
    make_vm_cond(tr_shout, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=False)
    make_transition(st_shout, st_idle.get("id"), ids, duration=40, exit_time=100)  # type: ignore[arg-type]

    tr_win = make_transition(any_s, st_spark.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_win, f"{fvm}-{face_vm_ids['winFlourish']}", ids, is_trigger=True)
    make_vm_cond(tr_win, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=False)

    tr_lose = make_transition(any_s, st_shock.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_lose, f"{fvm}-{face_vm_ids['loseWince']}", ids, is_trigger=True)
    make_vm_cond(tr_lose, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=False)

    return ab_id, sm_id


def upgrade_mouth_chatter(candidate_ab: ET.Element, ids: IdGen) -> None:
    """Enables genuine looping Looney Tunes cartoon lip-flap chatter on `pose_speaking` (90f loop)
    and laughing cackle chatter on `pose_victorious` (96f loop) across all species."""
    species_list = ["boar", "vulture", "octopus", "elephant"]
    expr_node_ids: dict[tuple[str, str], str] = {}
    solo_ids: dict[str, str] = {}
    for sp in species_list:
        solo = find_by_name(candidate_ab, "Solo", f"HeadExprSolo_{sp}")
        solo_ids[sp] = solo.get("id")  # type: ignore[assignment]
        for expr in ("idle", "speaking", "victorious", "shocked", "deadlock"):
            node = find_by_name(solo, "Node", f"Head_{sp}_{expr}")
            expr_node_ids[(sp, expr)] = node.get("id")  # type: ignore[assignment]

    def rewrite_solo_chatter(anim_name: str, duration: int, frame_exprs: list[tuple[int, str]]) -> None:
        anim = find_by_name(candidate_ab, "LinearAnimation", anim_name)
        anim.set("fps", "60")
        anim.set("duration", str(duration))
        anim.set("loopValue", "loop")
        for sp in species_list:
            sid = solo_ids[sp]
            for ko in anim.findall("KeyedObject"):
                if ko.get("objectId") == sid:
                    for kp in ko.findall("KeyedProperty"):
                        if kp.get("propertyKey") == "296":
                            for child in list(kp):
                                kp.remove(child)
                            for frame, expr in frame_exprs:
                                ET.SubElement(
                                    kp,
                                    "KeyFrameId",
                                    {
                                        "frame": str(frame),
                                        "value": expr_node_ids[(sp, expr)],
                                        "interpolationType": "hold",
                                        "id": ids.next(),
                                    },
                                )

    # Crisp 5 Hz cartoon speaking jaw flap inside pose_speaking (90 frames @ 60fps = 1.5s loop!)
    rewrite_solo_chatter(
        "pose_speaking",
        90,
        [
            (0, "speaking"),
            (8, "idle"),
            (15, "speaking"),
            (25, "idle"),
            (32, "speaking"),
            (41, "idle"),
            (48, "speaking"),
            (58, "idle"),
            (65, "speaking"),
            (74, "idle"),
            (81, "speaking"),
        ],
    )
    # Triumphant laughing cackle inside pose_victorious (96 frames @ 60fps = 1.6s loop!)
    rewrite_solo_chatter(
        "pose_victorious",
        96,
        [
            (0, "victorious"),
            (14, "speaking"),
            (22, "victorious"),
            (36, "speaking"),
            (44, "victorious"),
            (62, "speaking"),
            (70, "victorious"),
        ],
    )


def apply_upgraded_sprite_placements(
    root: ET.Element, candidate_ab: ET.Element, manifest: dict, cand_vm_id: str, ids: IdGen
) -> None:
    """Updates transforms and tight alpha-hugging SlotTint shapes on upgraded Pass #1 sprites."""
    cand_vm = find_by_name(root, "ViewModel", "CandidateVM")
    slot_tint_prop = {
        "Hat_": find_by_name(cand_vm, "ViewModelPropertyColor", "hatTint").get("id"),
        "Glasses_": find_by_name(cand_vm, "ViewModelPropertyColor", "glassesTint").get("id"),
        "Lapel_": find_by_name(cand_vm, "ViewModelPropertyColor", "lapelTint").get("id"),
    }
    for node_name, cfg in manifest.get("upgradedSpritePlacements", {}).items():
        node = find_by_name(candidate_ab, "Node", node_name)
        node.set("x", f"{float(cfg['x']):.1f}")
        node.set("y", f"{float(cfg['y']):.1f}")
        node.set("rotation", f"{float(cfg['rotation']):.3f}")
        node.set("scaleX", f"{float(cfg['scaleX']):.3f}")
        node.set("scaleY", f"{float(cfg['scaleY']):.3f}")

        # Replace rough octagon SlotTint with crisp multi-polygon silhouette tint!
        for ch in list(node):
            if ch.tag == "Shape" and ch.get("name", "").startswith("SlotTint_"):
                node.remove(ch)
        prefix = next(p for p in slot_tint_prop if node_name.startswith(p))
        tint_bind = f"{cand_vm_id}-{slot_tint_prop[prefix]}"
        tint_shape = build_slot_tint_shape(
            f"SlotTint_{prefix.rstrip('_').lower()}_{node_name}_0",
            cfg["tintPolygons"],
            tint_bind,
            float(cfg.get("tintOpacity", 0.82)),
            ids,
        )
        node.insert(0, tint_shape)


def wire_extra_wearables(
    root: ET.Element, candidate_ab: ET.Element, manifest: dict, cand_vm_id: str, ids: IdGen
) -> None:
    """Idempotently wires manifest-declared extra wearables into Enum, ImageAsset, Solo, Animation & Layer."""
    cand_vm = find_by_name(root, "ViewModel", "CandidateVM")
    sm = find_by_name(candidate_ab, "StateMachine", "CandidateSM")

    slot_meta = {
        "hat": {
            "enum": "HatKind",
            "vmProp": "hat",
            "tintProp": "hatTint",
            "solo": "HatSolo",
            "layer": "HatLayer",
            "nodePrefix": "Hat_",
            "imgPrefix": "HatImg_",
        },
        "lapel": {
            "enum": "LapelKind",
            "vmProp": "lapel",
            "tintProp": "lapelTint",
            "solo": "LapelSolo",
            "layer": "LapelLayer",
            "nodePrefix": "Lapel_",
            "imgPrefix": "LapelImg_",
        },
        "glasses": {
            "enum": "GlassesKind",
            "vmProp": "glasses",
            "tintProp": "glassesTint",
            "solo": "GlassesSolo",
            "layer": "GlassesLayer",
            "nodePrefix": "Glasses_",
            "imgPrefix": "GlassesImg_",
        },
    }

    for w in manifest.get("extraWearables", []):
        m = slot_meta[w["slot"]]
        wid = w["id"]

        # 1. ImageAsset
        img_asset_id = ids.next()
        ET.SubElement(
            root,
            "ImageAsset",
            {"file": w["assetFile"], "name": w["assetName"], "id": img_asset_id},
        )

        # 2. DataEnumValue
        enum_el = find_by_name(root, "DataEnumCustom", m["enum"])
        enum_val_id = ids.next()
        ET.SubElement(enum_el, "DataEnumValue", {"key": wid, "value": w["label"], "id": enum_val_id})

        # 3. Node inside Solo with tight SlotTint + Image
        solo = find_by_name(candidate_ab, "Solo", m["solo"])
        solo_id = solo.get("id")
        assert solo_id
        node_name = f"{m['nodePrefix']}{wid}"
        node_id = ids.next()
        node = ET.SubElement(
            solo,
            "Node",
            {
                "x": f"{float(w['x']):.1f}",
                "y": f"{float(w['y']):.1f}",
                "rotation": f"{float(w['rotation']):.3f}",
                "scaleX": f"{float(w['scaleX']):.3f}",
                "scaleY": f"{float(w['scaleY']):.3f}",
                "name": node_name,
                "id": node_id,
            },
        )
        tint_prop_id = find_by_name(cand_vm, "ViewModelPropertyColor", m["tintProp"]).get("id")
        assert tint_prop_id
        node.append(
            build_slot_tint_shape(
                f"SlotTint_{w['slot']}_{node_name}_0",
                w["tintPolygons"],
                f"{cand_vm_id}-{tint_prop_id}",
                float(w.get("tintOpacity", 0.80)),
                ids,
            )
        )
        ET.SubElement(node, "Image", {"assetId": img_asset_id, "name": f"{m['imgPrefix']}{wid}", "id": ids.next()})

        # 4. 1-frame Solo selection LinearAnimation
        anim_id = ids.next()
        anim = ET.SubElement(
            candidate_ab, "LinearAnimation", {"duration": "1", "name": f"{w['slot']}_{wid}", "id": anim_id}
        )
        ko = ET.SubElement(anim, "KeyedObject", {"objectId": solo_id, "id": ids.next()})
        kp = ET.SubElement(ko, "KeyedProperty", {"propertyKey": "296", "id": ids.next()})
        ET.SubElement(kp, "KeyFrameId", {"frame": "0", "value": node_id, "interpolationType": "hold", "id": ids.next()})

        # 5. Add AnimationState to Slot Layer + pairwise transitions with all sibling states
        layer = find_by_name(sm, "StateMachineLayer", m["layer"])
        existing_states = list(layer.findall("AnimationState"))
        vm_prop_id = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", m["vmProp"]).get("id")
        assert vm_prop_id
        enum_path = f"{cand_vm_id}-{vm_prop_id}"

        # Map each existing AnimationState -> its DataEnumValue id (from the animation name)
        anim_id_to_name = {a.get("id"): a.get("name", "") for a in candidate_ab.findall("LinearAnimation")}
        enum_key_to_id = {v.get("key"): v.get("id") for v in enum_el.findall("DataEnumValue")}

        # Place new state on a distinct non-overlapping grid coordinate
        idx = len(existing_states)
        sx = 200 + (idx % 6) * 220
        sy = (idx // 6) * 180
        new_st_id = ids.next()
        new_st = ET.SubElement(
            layer, "AnimationState", {"x": str(sx), "y": str(sy), "animationId": anim_id, "id": new_st_id}
        )

        prefix_strip = f"{w['slot']}_"
        for sib in existing_states:
            sib_id = sib.get("id")
            assert sib_id
            sib_anim = anim_id_to_name.get(sib.get("animationId"), "")
            sib_key = sib_anim[len(prefix_strip):] if sib_anim.startswith(prefix_strip) else ""
            sib_enum_val = enum_key_to_id.get(sib_key)
            if not sib_enum_val:
                continue
            # sib -> new_st
            t_to = make_transition(sib, new_st_id, ids, duration=0)
            make_vm_cond(t_to, enum_path, ids, enum_val_id=enum_val_id)
            # new_st -> sib
            t_back = make_transition(new_st, sib_id, ids, duration=0)
            make_vm_cond(t_back, enum_path, ids, enum_val_id=sib_enum_val)


def clone_with_fresh_ids(el: ET.Element, ids: IdGen) -> ET.Element:
    cloned = copy.deepcopy(el)
    for node in cloned.iter():
        if "id" in node.attrib:
            node.set("id", ids.next())
    return cloned


def rewrite_emote_tracks(
    anim: ET.Element,
    candidate_ab: ET.Element,
    duration: int,
    overrides: dict[tuple[str, str], list[tuple[int, float]]],
    ids: IdGen,
    mouth_chatter: list[tuple[int, str]] | None = None,
) -> None:
    """Rewrites named node/bone tracks inside a cloned emote LinearAnimation with smooth cubic curves."""
    anim.set("fps", "60")
    anim.set("duration", str(duration))
    anim.set("loopValue", "loop")
    id_to_name = {el.get("id"): el.get("name", "") for el in candidate_ab.iter() if el.get("id")}

    for ko in anim.findall("KeyedObject"):
        nm = id_to_name.get(ko.get("objectId"), "")
        for kp in ko.findall("KeyedProperty"):
            prop = kp.get("property")
            if prop and (nm, prop) in overrides:
                for ch in list(kp):
                    kp.remove(ch)
                pts = overrides[(nm, prop)]
                for i, (frame, val) in enumerate(pts):
                    interp = "linear" if i == len(pts) - 1 else "cubic"
                    add_keyframe_double(kp, frame, val, interp=interp, cubic=(0.35, 0.0, 0.65, 1.0), ids=ids)
            elif prop:
                # Re-time untouched tracks smoothly to the new duration while keeping their frame-0 base value
                kfs = list(kp.findall("KeyFrameDouble"))
                if kfs:
                    v0 = float(kfs[0].get("value", "0"))
                    for ch in list(kp):
                        kp.remove(ch)
                    add_keyframe_double(kp, 0, v0, interp="linear", ids=ids)
                    add_keyframe_double(kp, duration, v0, interp="linear", ids=ids)

    if mouth_chatter:
        for sp in ("boar", "vulture", "octopus", "elephant"):
            solo = find_by_name(candidate_ab, "Solo", f"HeadExprSolo_{sp}")
            sid = solo.get("id")
            expr_ids = {
                e: find_by_name(solo, "Node", f"Head_{sp}_{e}").get("id")
                for e in ("idle", "speaking", "victorious", "shocked", "deadlock")
            }
            for ko in anim.findall("KeyedObject"):
                if ko.get("objectId") == sid:
                    for kp in ko.findall("KeyedProperty"):
                        if kp.get("propertyKey") == "296":
                            for ch in list(kp):
                                kp.remove(ch)
                            for frame, expr in mouth_chatter:
                                ET.SubElement(
                                    kp,
                                    "KeyFrameId",
                                    {
                                        "frame": str(frame),
                                        "value": expr_ids[expr],  # type: ignore[arg-type]
                                        "interpolationType": "hold",
                                        "id": ids.next(),
                                    },
                                )


def wire_extra_emotes(
    root: ET.Element,
    candidate_ab: ET.Element,
    manifest: dict,
    cand_vm_id: str,
    pose_value_ids: dict[str, str],
    ids: IdGen,
) -> None:
    """Idempotently wires manifest-declared extra 15-bone emotes (`victorious_cakewalk`, `steam_kettle`)."""
    cand_vm = find_by_name(root, "ViewModel", "CandidateVM")
    sm = find_by_name(candidate_ab, "StateMachine", "CandidateSM")
    pose_layer = find_by_name(sm, "StateMachineLayer", "PoseLayer")
    pose_prop_id = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", "pose").get("id")
    assert pose_prop_id
    pose_path = f"{cand_vm_id}-{pose_prop_id}"

    slot_info = {
        "celebration": ("CelebrationKind", "celebration", "celeb_hat_flourish"),
        "reaction": ("ReactionKind", "reaction", "react_monocle_pop"),
        "dance": ("DanceKind", "dance", "dance_speakeasy_shimmy"),
    }

    # Choreography curves for each bespoke 15-bone Looney emote
    choreo: dict[str, tuple[dict[tuple[str, str], list[tuple[int, float]]], list[tuple[int, str]]]] = {
        # Gilded Cakewalk (72f loop): exuberant high-stepping 1920s Broadway cakewalk strut!
        "celeb_victorious_cakewalk": (
            {
                ("BodyRoot", "y"): [(0, 796.0), (9, 782.0), (18, 796.0), (27, 780.0), (36, 796.0), (45, 782.0), (54, 796.0), (63, 780.0), (72, 796.0)],
                ("TorsoPivot", "rotation"): [(0, -0.16), (18, -0.06), (36, -0.18), (54, -0.05), (72, -0.16)],
                ("TorsoTailsBackPivot", "rotation"): [(0, 0.24), (18, -0.12), (36, 0.26), (54, -0.10), (72, 0.24)],
                ("HeadPivot", "rotation"): [(0, -0.12), (18, 0.14), (36, -0.14), (54, 0.12), (72, -0.12)],
                ("HatPivot", "y"): [(0, -94.0), (9, -112.0), (18, -92.0), (27, -114.0), (36, -94.0), (45, -112.0), (54, -92.0), (63, -114.0), (72, -94.0)],
                ("HatPivot", "rotation"): [(0, -0.18), (18, 0.22), (36, -0.20), (54, 0.24), (72, -0.18)],
                ("L_Shoulder", "rotation"): [(0, 2.95), (18, 1.95), (36, 3.05), (54, 1.90), (72, 2.95)],
                ("R_Shoulder", "rotation"): [(0, -0.45), (18, 1.05), (36, -0.55), (54, 1.10), (72, -0.45)],
                ("L_Hip", "rotation"): [(0, 2.22), (18, 1.38), (36, 1.48), (54, 2.28), (72, 2.22)],
                ("R_Hip", "rotation"): [(0, 1.38), (18, 2.22), (36, 2.26), (54, 1.34), (72, 1.38)],
            },
            [(0, "victorious"), (12, "speaking"), (20, "victorious"), (36, "speaking"), (46, "victorious"), (60, "speaking"), (68, "victorious")],
        ),
        # Teakettle Blowoff (60f loop): deep crouch boil -> violent quiver -> explosive vertical rocket pop!
        "react_steam_kettle": (
            {
                ("BodyRoot", "y"): [(0, 816.0), (16, 822.0), (24, 774.0), (34, 782.0), (46, 806.0), (60, 816.0)],
                ("BodyRoot", "scaleX"): [(0, 1.12), (16, 1.16), (24, 0.87), (34, 0.94), (48, 1.06), (60, 1.12)],
                ("BodyRoot", "scaleY"): [(0, 0.88), (16, 0.84), (24, 1.15), (34, 1.07), (48, 0.94), (60, 0.88)],
                ("TorsoPivot", "rotation"): [(0, -0.06), (6, 0.07), (12, -0.08), (18, 0.08), (24, -0.14), (36, 0.10), (48, -0.06), (60, -0.06)],
                ("HeadPivot", "rotation"): [(0, 0.08), (6, -0.10), (12, 0.12), (18, -0.12), (24, -0.20), (36, 0.15), (48, 0.06), (60, 0.08)],
                ("HatPivot", "y"): [(0, -90.0), (16, -96.0), (24, -128.0), (34, -122.0), (46, -90.0), (60, -90.0)],
                ("HatPivot", "rotation"): [(0, -0.08), (16, 0.10), (24, 0.30), (34, -0.24), (46, 0.06), (60, -0.08)],
                ("L_Shoulder", "rotation"): [(0, 2.05), (16, 1.95), (24, 3.35), (34, 3.15), (48, 2.25), (60, 2.05)],
                ("R_Shoulder", "rotation"): [(0, 1.15), (16, 1.25), (24, -0.75), (34, -0.55), (48, 0.95), (60, 1.15)],
                ("L_Hip", "rotation"): [(0, 1.88), (16, 1.94), (24, 1.48), (36, 1.56), (48, 1.82), (60, 1.88)],
                ("R_Hip", "rotation"): [(0, 1.26), (16, 1.20), (24, 1.66), (36, 1.58), (48, 1.32), (60, 1.26)],
            },
            [(0, "deadlock"), (18, "deadlock"), (22, "shocked"), (46, "shocked"), (54, "deadlock")],
        ),
    }

    for e in manifest.get("extraEmotes", []):
        enum_name, vm_prop_name, template_anim_name = slot_info[e["slot"]]
        eid = e["id"]
        anim_name = e["animName"]

        # 1. Add DataEnumValue
        enum_el = find_by_name(root, "DataEnumCustom", enum_name)
        enum_val_id = ids.next()
        ET.SubElement(enum_el, "DataEnumValue", {"key": eid, "value": e["label"], "id": enum_val_id})

        # 2. Clone template animation with fresh IDs and write bespoke choreography
        template = find_by_name(candidate_ab, "LinearAnimation", template_anim_name)
        new_anim = clone_with_fresh_ids(template, ids)
        new_anim.set("name", anim_name)
        new_anim_id = new_anim.get("id")
        assert new_anim_id
        tracks, mouth = choreo[anim_name]
        rewrite_emote_tracks(new_anim, candidate_ab, int(e["duration"]), tracks, ids, mouth_chatter=mouth)
        candidate_ab.append(new_anim)

        # 3. Add AnimationState to PoseLayer + pairwise transitions with every existing PoseLayer state
        existing_states = list(pose_layer.findall("AnimationState"))
        emote_prop_id = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", vm_prop_name).get("id")
        assert emote_prop_id
        emote_path = f"{cand_vm_id}-{emote_prop_id}"
        target_pose_val_id = pose_value_ids[e["pose"]]

        # Inspect an existing state's outgoing transitions so we know the exact condition list for every sibling state!
        ref_state = existing_states[0]
        state_entry_conds: dict[str, list[tuple[str, str]]] = {}
        for sib in existing_states:
            for tr in sib.findall("StateTransition"):
                tid = tr.get("stateToId")
                if tid and tid not in state_entry_conds:
                    conds = []
                    for c in tr.findall("TransitionViewModelCondition"):
                        bp = c.find("TransitionPropertyViewModelComparator")[0]  # type: ignore[index]
                        src = bp.find("DataBindContext").get("sourcePathIds")  # type: ignore[union-attr]
                        val = c[1].get("value")
                        if src and val:
                            conds.append((src, val))
                    state_entry_conds[tid] = conds

        new_st_id = ids.next()
        new_st = ET.SubElement(
            pose_layer,
            "AnimationState",
            {"x": str(e["stateX"]), "y": str(e["stateY"]), "animationId": new_anim_id, "id": new_st_id},
        )

        for sib in existing_states:
            sib_id = sib.get("id")
            assert sib_id
            # sib -> new_st (pose == e.pose AND emoteSlot == eid)
            t_to = make_transition(sib, new_st_id, ids, duration=120)
            make_vm_cond(t_to, pose_path, ids, enum_val_id=target_pose_val_id)
            make_vm_cond(t_to, emote_path, ids, enum_val_id=enum_val_id)

            # new_st -> sib (same conditions every other state uses to enter sib)
            sib_conds = state_entry_conds.get(sib_id, [])
            if sib_conds:
                t_back = make_transition(new_st, sib_id, ids, duration=120)
                for c_path, c_val in sib_conds:
                    make_vm_cond(t_back, c_path, ids, enum_val_id=c_val)


def main() -> None:
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    tree = ET.parse(SCENE_PATH)
    root = tree.getroot()

    candidate_ab = find_by_name(root, "Artboard", manifest["artboard"]["name"])
    strip_previous_modular_blocks(root, candidate_ab, manifest)
    ids = IdGen(find_max_id(root) + 10)

    pose_enum = find_by_name(root, "DataEnumCustom", "PoseState")
    pose_enum_id = pose_enum.get("id")
    assert pose_enum_id
    pose_value_ids = {
        v.get("key"): v.get("id")
        for v in pose_enum.findall("DataEnumValue")
        if v.get("key") and v.get("id")
    }

    cand_vm = find_by_name(root, "ViewModel", "CandidateVM")
    cand_vm_id = cand_vm.get("id")
    assert cand_vm_id
    cand_default_inst = cand_vm.find("ViewModelInstance")
    assert cand_default_inst is not None

    cand_pose_prop = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", "pose").get("id")
    cand_rm_prop = find_by_name(cand_vm, "ViewModelPropertyBoolean", "reduceMotion").get("id")
    cand_shout_prop = find_by_name(cand_vm, "ViewModelPropertyTrigger", "shout").get("id")
    cand_win_prop = find_by_name(cand_vm, "ViewModelPropertyTrigger", "winFlourish").get("id")
    cand_lose_prop = find_by_name(cand_vm, "ViewModelPropertyTrigger", "loseWince").get("id")
    assert cand_pose_prop and cand_rm_prop and cand_shout_prop and cand_win_prop and cand_lose_prop

    # 1. Gaze DataConverterRangeMappers (-1..1 -> +/- pixels)
    eyes_cfg = manifest["components"]["eyesComponent"]
    gx_max = float(eyes_cfg["gazeRangeX"])
    gy_max = float(eyes_cfg["gazeRangeY"])
    gaze_x_conv = ET.SubElement(
        root,
        "DataConverterRangeMapper",
        {
            "minInput": "-1",
            "maxInput": "1",
            "minOutput": f"{-gx_max:.2f}",
            "maxOutput": f"{gx_max:.2f}",
            "clampLower": "true",
            "clampUpper": "true",
            "name": "GazeXToPixels",
            "id": ids.next(),
        },
    )
    gaze_y_conv = ET.SubElement(
        root,
        "DataConverterRangeMapper",
        {
            "minInput": "-1",
            "maxInput": "1",
            "minOutput": f"{-gy_max:.2f}",
            "maxOutput": f"{gy_max:.2f}",
            "clampLower": "true",
            "clampUpper": "true",
            "name": "GazeYToPixels",
            "id": ids.next(),
        },
    )

    # 2. Reusable nested `LooneyFaceVM` with `componentProps="1"`
    face_vm_id = ids.next()
    face_default_inst_id = ids.next()
    face_vm = ET.SubElement(
        root,
        "ViewModel",
        {"defaultInstanceId": face_default_inst_id, "name": "LooneyFaceVM", "id": face_vm_id},
    )
    face_vm_ids: dict[str, str] = {"vm": face_vm_id, "defaultInst": face_default_inst_id}
    p_pose = ET.SubElement(face_vm, "ViewModelPropertyEnumCustom", {"componentProps": "1", "enumId": pose_enum_id, "name": "pose", "id": ids.next()})
    p_rm = ET.SubElement(face_vm, "ViewModelPropertyBoolean", {"componentProps": "1", "name": "reduceMotion", "id": ids.next()})
    p_gx = ET.SubElement(face_vm, "ViewModelPropertyNumber", {"componentProps": "1", "name": "gazeX", "id": ids.next()})
    p_gy = ET.SubElement(face_vm, "ViewModelPropertyNumber", {"componentProps": "1", "name": "gazeY", "id": ids.next()})
    p_lid = ET.SubElement(face_vm, "ViewModelPropertyColor", {"componentProps": "1", "name": "eyelidColor", "id": ids.next()})
    p_ht = ET.SubElement(face_vm, "ViewModelPropertyColor", {"componentProps": "1", "name": "headTint", "id": ids.next()})
    p_shout = ET.SubElement(face_vm, "ViewModelPropertyTrigger", {"componentProps": "1", "name": "shout", "id": ids.next()})
    p_win = ET.SubElement(face_vm, "ViewModelPropertyTrigger", {"componentProps": "1", "name": "winFlourish", "id": ids.next()})
    p_lose = ET.SubElement(face_vm, "ViewModelPropertyTrigger", {"componentProps": "1", "name": "loseWince", "id": ids.next()})
    p_blink = ET.SubElement(face_vm, "ViewModelPropertyTrigger", {"componentProps": "1", "name": "blinkNow", "id": ids.next()})

    face_vm_ids.update({
        "pose": p_pose.get("id"),  # type: ignore[dict-item]
        "reduceMotion": p_rm.get("id"),  # type: ignore[dict-item]
        "gazeX": p_gx.get("id"),  # type: ignore[dict-item]
        "gazeY": p_gy.get("id"),  # type: ignore[dict-item]
        "eyelidColor": p_lid.get("id"),  # type: ignore[dict-item]
        "headTint": p_ht.get("id"),  # type: ignore[dict-item]
        "shout": p_shout.get("id"),  # type: ignore[dict-item]
        "winFlourish": p_win.get("id"),  # type: ignore[dict-item]
        "loseWince": p_lose.get("id"),  # type: ignore[dict-item]
        "blinkNow": p_blink.get("id"),  # type: ignore[dict-item]
    })

    face_inst = ET.SubElement(
        face_vm, "ViewModelInstance", {"exports": "true", "name": "DefaultFace", "id": face_default_inst_id}
    )
    ET.SubElement(face_inst, "ViewModelInstanceEnum", {"propertyValue": pose_value_ids["idle"], "viewModelPropertyId": face_vm_ids["pose"], "id": ids.next()})
    ET.SubElement(face_inst, "ViewModelInstanceBoolean", {"propertyValue": "false", "viewModelPropertyId": face_vm_ids["reduceMotion"], "id": ids.next()})
    ET.SubElement(face_inst, "ViewModelInstanceNumber", {"propertyValue": "0", "viewModelPropertyId": face_vm_ids["gazeX"], "id": ids.next()})
    ET.SubElement(face_inst, "ViewModelInstanceNumber", {"propertyValue": "0", "viewModelPropertyId": face_vm_ids["gazeY"], "id": ids.next()})
    ET.SubElement(face_inst, "ViewModelInstanceColor", {"propertyValue": "FFB27B5A", "viewModelPropertyId": face_vm_ids["eyelidColor"], "id": ids.next()})
    ET.SubElement(face_inst, "ViewModelInstanceColor", {"propertyValue": "00FFFFFF", "viewModelPropertyId": face_vm_ids["headTint"], "id": ids.next()})
    ET.SubElement(face_inst, "ViewModelInstanceTrigger", {"propertyValue": "0", "viewModelPropertyId": face_vm_ids["shout"], "id": ids.next()})
    ET.SubElement(face_inst, "ViewModelInstanceTrigger", {"propertyValue": "0", "viewModelPropertyId": face_vm_ids["winFlourish"], "id": ids.next()})
    ET.SubElement(face_inst, "ViewModelInstanceTrigger", {"propertyValue": "0", "viewModelPropertyId": face_vm_ids["loseWince"], "id": ids.next()})
    ET.SubElement(face_inst, "ViewModelInstanceTrigger", {"propertyValue": "0", "viewModelPropertyId": face_vm_ids["blinkNow"], "id": ids.next()})

    cand_face_prop_id = ids.next()
    cand_vm.insert(
        0,
        ET.Element(
            "ViewModelPropertyViewModel",
            {"viewModelReferenceId": face_vm_id, "name": "face", "id": cand_face_prop_id},
        ),
    )
    ET.SubElement(
        cand_default_inst,
        "ViewModelInstanceViewModel",
        {"propertyValue": face_default_inst_id, "viewModelPropertyId": cand_face_prop_id, "id": ids.next()},
    )

    # 3. Build Reusable Modular Component Artboards (`LooneyEyesComponent` & `CartoonFXComponent`)
    eyes_ab_id, eyes_sm_id = build_looney_eyes_component(
        root,
        manifest,
        face_vm_ids,
        pose_value_ids,
        gaze_x_conv.get("id"),  # type: ignore[arg-type]
        gaze_y_conv.get("id"),  # type: ignore[arg-type]
        ids,
    )
    fx_ab_id, fx_sm_id = build_cartoon_fx_component(
        root, manifest, face_vm_ids, pose_value_ids, ids
    )

    # 4. Wrap disjoint Looney motion sockets on `Candidate`
    head_pivot = find_by_name(candidate_ab, "Node", "HeadPivot")
    head_breath = find_by_name(head_pivot, "Node", "HeadBreath")
    hb_idx = list(head_pivot).index(head_breath)
    head_pivot.remove(head_breath)
    head_squash = ET.Element(
        "Node", {"x": "0", "y": "0", "scaleX": "1", "scaleY": "1", "rotation": "0", "name": "HeadLooneySquash", "id": ids.next()}
    )
    head_squash.append(head_breath)
    head_pivot.insert(hb_idx, head_squash)
    head_squash_id = head_squash.get("id")
    assert head_squash_id

    hat_breath = find_by_name(head_breath, "Node", "HatBreath")
    hat_species = find_by_name(hat_breath, "Node", "HatSpeciesOffset")
    hs_idx = list(hat_breath).index(hat_species)
    hat_breath.remove(hat_species)
    hat_pop = ET.Element(
        "Node", {"x": "0", "y": "0", "scaleX": "1", "scaleY": "1", "rotation": "0", "name": "HatPopOffset", "id": ids.next()}
    )
    hat_pop.append(hat_species)
    hat_breath.insert(hs_idx, hat_pop)
    hat_pop_id = hat_pop.get("id")
    assert hat_pop_id

    glasses_species = find_by_name(head_breath, "Node", "GlassesSpeciesOffset")
    gs_idx = list(head_breath).index(glasses_species)
    head_breath.remove(glasses_species)
    glasses_pop = ET.Element(
        "Node", {"x": "0", "y": "0", "scaleX": "1", "scaleY": "1", "rotation": "0", "name": "GlassesPopOffset", "id": ids.next()}
    )
    glasses_pop.append(glasses_species)
    head_breath.insert(gs_idx, glasses_pop)
    glasses_pop_id = glasses_pop.get("id")
    assert glasses_pop_id

    face_bind_path = f"{cand_vm_id}-{cand_face_prop_id}"
    eyes_w = float(manifest["components"]["eyesComponent"]["width"])
    eyes_h = float(manifest["components"]["eyesComponent"]["height"])
    fx_w = float(manifest["components"]["fxComponent"]["width"])
    fx_h = float(manifest["components"]["fxComponent"]["height"])

    # 4d. Mount `LooneyEyes` inside `FaceSpeciesOffset` right BEFORE `HeadSpeciesSolo`
    # (draws cleanly OVER the head and UNDER glasses & hats!).
    head_species_solo = find_by_name(head_breath, "Solo", "HeadSpeciesSolo")
    hss_idx = list(head_breath).index(head_species_solo)
    boar_face = manifest["species"]["boar"]["faceOffset"]
    face_offset_node = ET.Element(
        "Node",
        {
            "x": f"{boar_face['x']:.2f}",
            "y": f"{boar_face['y']:.2f}",
            "scaleX": f"{boar_face['scaleX']:.3f}",
            "scaleY": f"{boar_face['scaleY']:.3f}",
            "name": "FaceSpeciesOffset",
            "id": ids.next(),
        },
    )
    face_offset_id = face_offset_node.get("id")
    assert face_offset_id
    na_eyes = ET.SubElement(
        face_offset_node,
        "NestedArtboard",
        {
            "artboardId": eyes_ab_id,
            "dataBindPathIds": face_bind_path,
            "x": f"{-eyes_w / 2.0:.1f}",
            "y": f"{-eyes_h / 2.0:.1f}",
            "name": "LooneyEyes",
            "id": ids.next(),
        },
    )
    ET.SubElement(na_eyes, "NestedStateMachine", {"animationId": eyes_sm_id, "name": "LooneyEyesSMRunner", "id": ids.next()})
    head_breath.insert(hss_idx, face_offset_node)

    # 4e. Mount `CartoonFX` inside `FXSpeciesOffset` as the VERY FIRST child of `HeadBreath`
    # (draws cleanly IN FRONT OF hats, crowns, birdcages & glasses so FX are never buried!).
    boar_fx = manifest["species"]["boar"]["fxOffset"]
    fx_offset_node = ET.Element(
        "Node",
        {
            "x": f"{boar_fx['x']:.2f}",
            "y": f"{boar_fx['y']:.2f}",
            "scaleX": f"{boar_fx['scaleX']:.3f}",
            "scaleY": f"{boar_fx['scaleY']:.3f}",
            "name": "FXSpeciesOffset",
            "id": ids.next(),
        },
    )
    fx_offset_id = fx_offset_node.get("id")
    assert fx_offset_id
    na_fx = ET.SubElement(
        fx_offset_node,
        "NestedArtboard",
        {
            "artboardId": fx_ab_id,
            "dataBindPathIds": face_bind_path,
            "x": f"{-fx_w / 2.0:.1f}",
            "y": f"{-fx_h / 2.0:.1f}",
            "name": "CartoonFX",
            "id": ids.next(),
        },
    )
    ET.SubElement(na_fx, "NestedStateMachine", {"animationId": fx_sm_id, "name": "CartoonFXSMRunner", "id": ids.next()})
    head_breath.insert(0, fx_offset_node)

    # 5. Drive FaceSpeciesOffset & FXSpeciesOffset automatically from `head_*` animations!
    for sp, sp_cfg in manifest["species"].items():
        head_anim = find_by_name(candidate_ab, "LinearAnimation", f"head_{sp}")
        fo = sp_cfg["faceOffset"]
        add_double_track(head_anim, face_offset_id, 13, [(0, float(fo["x"]), "hold", None)], ids)
        add_double_track(head_anim, face_offset_id, 14, [(0, float(fo["y"]), "hold", None)], ids)
        add_double_track(head_anim, face_offset_id, 16, [(0, float(fo["scaleX"]), "hold", None)], ids)
        add_double_track(head_anim, face_offset_id, 17, [(0, float(fo["scaleY"]), "hold", None)], ids)

        fxo = sp_cfg["fxOffset"]
        add_double_track(head_anim, fx_offset_id, 13, [(0, float(fxo["x"]), "hold", None)], ids)
        add_double_track(head_anim, fx_offset_id, 14, [(0, float(fxo["y"]), "hold", None)], ids)
        add_double_track(head_anim, fx_offset_id, 16, [(0, float(fxo["scaleX"]), "hold", None)], ids)
        add_double_track(head_anim, fx_offset_id, 17, [(0, float(fxo["scaleY"]), "hold", None)], ids)

    # 6. Enable genuine looping mouth chatter on `pose_speaking` & `pose_victorious`
    upgrade_mouth_chatter(candidate_ab, ids)

    # 7. Apply upgraded sprite placements & wire extra wearables + extra emotes from manifest
    apply_upgraded_sprite_placements(root, candidate_ab, manifest, cand_vm_id, ids)
    wire_extra_wearables(root, candidate_ab, manifest, cand_vm_id, ids)
    wire_extra_emotes(root, candidate_ab, manifest, cand_vm_id, pose_value_ids, ids)

    # 8. Add Disjoint `LooneyHeadLayer` (volume-preserving cartoon squash & stretch!)
    sm = find_by_name(candidate_ab, "StateMachine", "CandidateSM")

    def make_head_anim(name: str, dur: int, loop: str, sx: list, sy: list, y: list, rot: list) -> ET.Element:
        a = ET.SubElement(
            candidate_ab,
            "LinearAnimation",
            {"fps": "60", "duration": str(dur), "loopValue": loop, "name": name, "id": ids.next()},
        )
        add_double_track(a, head_squash_id, 16, sx, ids)
        add_double_track(a, head_squash_id, 17, sy, ids)
        add_double_track(a, head_squash_id, 14, y, ids)
        add_double_track(a, head_squash_id, 15, rot, ids)
        return a

    lh_reduced = make_head_anim(
        "looney_head_reduced", 6, "oneShot",
        [(0, 1.0, "hold", None)], [(0, 1.0, "hold", None)], [(0, 0.0, "hold", None)], [(0, 0.0, "hold", None)]
    )
    lh_idle = make_head_anim(
        "looney_head_idle", 120, "loop",
        [(0, 1.00, "cubic", (0.4, 0, 0.6, 1)), (30, 1.025, "cubic", (0.4, 0, 0.6, 1)), (60, 0.985, "cubic", (0.4, 0, 0.6, 1)), (90, 1.018, "cubic", (0.4, 0, 0.6, 1)), (120, 1.00, "linear", None)],
        [(0, 1.00, "cubic", (0.4, 0, 0.6, 1)), (30, 0.978, "cubic", (0.4, 0, 0.6, 1)), (60, 1.020, "cubic", (0.4, 0, 0.6, 1)), (90, 0.984, "cubic", (0.4, 0, 0.6, 1)), (120, 1.00, "linear", None)],
        [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (30, 2.2, "cubic", (0.4, 0, 0.6, 1)), (60, -2.0, "cubic", (0.4, 0, 0.6, 1)), (120, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (45, 0.032, "cubic", (0.4, 0, 0.6, 1)), (90, -0.025, "cubic", (0.4, 0, 0.6, 1)), (120, 0.0, "linear", None)],
    )
    lh_speaking = make_head_anim(
        "looney_head_speaking", 36, "loop",
        [(0, 1.09, "cubic", (0.2, 0, 0.3, 1)), (6, 0.92, "cubic", (0.2, 0, 0.3, 1)), (12, 1.08, "cubic", (0.2, 0, 0.3, 1)), (18, 0.93, "cubic", (0.2, 0, 0.3, 1)), (24, 1.10, "cubic", (0.2, 0, 0.3, 1)), (30, 0.94, "cubic", (0.2, 0, 0.3, 1)), (36, 1.09, "linear", None)],
        [(0, 0.92, "cubic", (0.2, 0, 0.3, 1)), (6, 1.10, "cubic", (0.2, 0, 0.3, 1)), (12, 0.93, "cubic", (0.2, 0, 0.3, 1)), (18, 1.09, "cubic", (0.2, 0, 0.3, 1)), (24, 0.91, "cubic", (0.2, 0, 0.3, 1)), (30, 1.08, "cubic", (0.2, 0, 0.3, 1)), (36, 0.92, "linear", None)],
        [(0, 4.0, "cubic", (0.2, 0, 0.3, 1)), (6, -5.0, "cubic", (0.2, 0, 0.3, 1)), (12, 3.5, "cubic", (0.2, 0, 0.3, 1)), (18, -4.5, "cubic", (0.2, 0, 0.3, 1)), (24, 4.5, "cubic", (0.2, 0, 0.3, 1)), (30, -4.0, "cubic", (0.2, 0, 0.3, 1)), (36, 4.0, "linear", None)],
        [(0, -0.04, "cubic", (0.3, 0, 0.5, 1)), (12, 0.05, "cubic", (0.3, 0, 0.5, 1)), (24, -0.05, "cubic", (0.3, 0, 0.5, 1)), (36, -0.04, "linear", None)],
    )
    lh_shocked = make_head_anim(
        "looney_head_shocked", 48, "loop",
        [(0, 1.24, "cubic", (0.1, 0, 0.2, 1)), (4, 0.80, "elastic", (1, 1.25, 0.28)), (18, 0.96, "cubic", (0.3, 0, 0.5, 1)), (26, 1.06, "cubic", (0.3, 0, 0.5, 1)), (34, 0.94, "cubic", (0.3, 0, 0.5, 1)), (42, 1.04, "cubic", (0.3, 0, 0.5, 1)), (48, 0.98, "linear", None)],
        [(0, 0.78, "cubic", (0.1, 0, 0.2, 1)), (4, 1.26, "elastic", (1, 1.25, 0.28)), (18, 1.04, "cubic", (0.3, 0, 0.5, 1)), (26, 0.95, "cubic", (0.3, 0, 0.5, 1)), (34, 1.06, "cubic", (0.3, 0, 0.5, 1)), (42, 0.97, "cubic", (0.3, 0, 0.5, 1)), (48, 1.02, "linear", None)],
        [(0, 12.0, "cubic", (0.1, 0, 0.2, 1)), (4, -18.0, "elastic", (1, 1.15, 0.30)), (20, -4.0, "cubic", (0.3, 0, 0.5, 1)), (34, -8.0, "cubic", (0.3, 0, 0.5, 1)), (48, -4.0, "linear", None)],
        [(0, 0.06, "cubic", (0.1, 0, 0.2, 1)), (4, -0.14, "elastic", (1, 1.15, 0.28)), (22, -0.05, "cubic", (0.3, 0, 0.5, 1)), (36, 0.04, "cubic", (0.3, 0, 0.5, 1)), (48, -0.05, "linear", None)],
    )
    lh_victorious = make_head_anim(
        "looney_head_victorious", 48, "loop",
        [(0, 1.10, "cubic", (0.2, 0, 0.3, 1)), (8, 0.88, "elastic", (1, 0.95, 0.32)), (24, 1.08, "cubic", (0.2, 0, 0.3, 1)), (32, 0.90, "elastic", (1, 0.95, 0.32)), (48, 1.10, "linear", None)],
        [(0, 0.90, "cubic", (0.2, 0, 0.3, 1)), (8, 1.16, "elastic", (1, 0.95, 0.32)), (24, 0.92, "cubic", (0.2, 0, 0.3, 1)), (32, 1.14, "elastic", (1, 0.95, 0.32)), (48, 0.90, "linear", None)],
        [(0, 4.0, "cubic", (0.2, 0, 0.3, 1)), (8, -11.0, "elastic", (1, 0.9, 0.32)), (24, 3.0, "cubic", (0.2, 0, 0.3, 1)), (32, -9.0, "elastic", (1, 0.9, 0.32)), (48, 4.0, "linear", None)],
        [(0, 0.03, "cubic", (0.3, 0, 0.5, 1)), (12, -0.08, "cubic", (0.3, 0, 0.5, 1)), (24, 0.04, "cubic", (0.3, 0, 0.5, 1)), (36, -0.06, "cubic", (0.3, 0, 0.5, 1)), (48, 0.03, "linear", None)],
    )
    lh_smug = make_head_anim(
        "looney_head_smug", 72, "loop",
        [(0, 0.96, "cubic", (0.4, 0, 0.6, 1)), (36, 1.03, "cubic", (0.4, 0, 0.6, 1)), (72, 0.96, "linear", None)],
        [(0, 1.05, "cubic", (0.4, 0, 0.6, 1)), (36, 0.97, "cubic", (0.4, 0, 0.6, 1)), (72, 1.05, "linear", None)],
        [(0, -4.0, "cubic", (0.4, 0, 0.6, 1)), (36, 2.0, "cubic", (0.4, 0, 0.6, 1)), (72, -4.0, "linear", None)],
        [(0, -0.06, "cubic", (0.4, 0, 0.6, 1)), (36, 0.04, "cubic", (0.4, 0, 0.6, 1)), (72, -0.06, "linear", None)],
    )
    lh_defeated = make_head_anim(
        "looney_head_defeated", 96, "loop",
        [(0, 1.11, "cubic", (0.4, 0, 0.6, 1)), (48, 1.15, "cubic", (0.4, 0, 0.6, 1)), (96, 1.11, "linear", None)],
        [(0, 0.89, "cubic", (0.4, 0, 0.6, 1)), (48, 0.85, "cubic", (0.4, 0, 0.6, 1)), (96, 0.89, "linear", None)],
        [(0, 9.0, "cubic", (0.4, 0, 0.6, 1)), (48, 14.0, "cubic", (0.4, 0, 0.6, 1)), (96, 9.0, "linear", None)],
        [(0, -0.08, "cubic", (0.4, 0, 0.6, 1)), (48, 0.09, "cubic", (0.4, 0, 0.6, 1)), (96, -0.08, "linear", None)],
    )
    lh_deadlock = make_head_anim(
        "looney_head_deadlock", 24, "loop",
        [(0, 1.07, "cubic", (0.3, 0, 0.5, 1)), (6, 0.96, "cubic", (0.3, 0, 0.5, 1)), (12, 1.08, "cubic", (0.3, 0, 0.5, 1)), (18, 0.97, "cubic", (0.3, 0, 0.5, 1)), (24, 1.07, "linear", None)],
        [(0, 0.94, "cubic", (0.3, 0, 0.5, 1)), (6, 1.04, "cubic", (0.3, 0, 0.5, 1)), (12, 0.93, "cubic", (0.3, 0, 0.5, 1)), (18, 1.03, "cubic", (0.3, 0, 0.5, 1)), (24, 0.94, "linear", None)],
        [(0, 3.0, "cubic", (0.3, 0, 0.5, 1)), (12, -3.0, "cubic", (0.3, 0, 0.5, 1)), (24, 3.0, "linear", None)],
        [(0, -0.03, "cubic", (0.3, 0, 0.5, 1)), (12, 0.03, "cubic", (0.3, 0, 0.5, 1)), (24, -0.03, "linear", None)],
    )
    lh_shout = make_head_anim(
        "looney_head_shout", 24, "oneShot",
        [(0, 1.20, "cubic", (0.1, 0, 0.2, 1)), (4, 0.84, "elastic", (1, 1.15, 0.30)), (24, 1.0, "linear", None)],
        [(0, 0.82, "cubic", (0.1, 0, 0.2, 1)), (4, 1.22, "elastic", (1, 1.15, 0.30)), (24, 1.0, "linear", None)],
        [(0, 9.0, "cubic", (0.1, 0, 0.2, 1)), (4, -12.0, "elastic", (1, 1.0, 0.30)), (24, 0.0, "linear", None)],
        [(0, 0.05, "cubic", (0.1, 0, 0.2, 1)), (4, -0.10, "elastic", (1, 1.0, 0.30)), (24, 0.0, "linear", None)],
    )

    lh_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "LooneyHeadLayer", "id": ids.next()})
    lh_entry = ET.SubElement(lh_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    lh_any = ET.SubElement(lh_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(lh_layer, "ExitState", {"x": "960", "y": "-180", "id": ids.next()})

    st_lh_red = ET.SubElement(lh_layer, "AnimationState", {"x": "220", "y": "-180", "animationId": lh_reduced.get("id"), "id": ids.next()})
    st_lh_idle = ET.SubElement(lh_layer, "AnimationState", {"x": "220", "y": "0", "animationId": lh_idle.get("id"), "id": ids.next()})
    st_lh_spk = ET.SubElement(lh_layer, "AnimationState", {"x": "460", "y": "0", "animationId": lh_speaking.get("id"), "id": ids.next()})
    st_lh_shk = ET.SubElement(lh_layer, "AnimationState", {"x": "700", "y": "0", "animationId": lh_shocked.get("id"), "id": ids.next()})
    st_lh_vic = ET.SubElement(lh_layer, "AnimationState", {"x": "940", "y": "0", "animationId": lh_victorious.get("id"), "id": ids.next()})
    st_lh_smg = ET.SubElement(lh_layer, "AnimationState", {"x": "220", "y": "160", "animationId": lh_smug.get("id"), "id": ids.next()})
    st_lh_def = ET.SubElement(lh_layer, "AnimationState", {"x": "460", "y": "160", "animationId": lh_defeated.get("id"), "id": ids.next()})
    st_lh_dlk = ET.SubElement(lh_layer, "AnimationState", {"x": "700", "y": "160", "animationId": lh_deadlock.get("id"), "id": ids.next()})
    st_lh_sht = ET.SubElement(lh_layer, "AnimationState", {"x": "940", "y": "160", "animationId": lh_shout.get("id"), "id": ids.next()})

    make_transition(lh_entry, st_lh_idle.get("id"), ids, duration=0)  # type: ignore[arg-type]
    for pname, st in (
        ("idle", st_lh_idle),
        ("dancing", st_lh_idle),
        ("speaking", st_lh_spk),
        ("shocked", st_lh_shk),
        ("victorious", st_lh_vic),
        ("smug", st_lh_smg),
        ("defeated", st_lh_def),
        ("deadlock", st_lh_dlk),
    ):
        tr = make_transition(lh_any, st.get("id"), ids, duration=70)  # type: ignore[arg-type]
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[pname])
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    tr_lh_rm = make_transition(lh_any, st_lh_red.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_lh_rm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)

    tr_lh_shout = make_transition(lh_any, st_lh_sht.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_lh_shout, f"{cand_vm_id}-{cand_shout_prop}", ids, is_trigger=True)
    make_vm_cond(tr_lh_shout, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
    make_transition(st_lh_sht, st_lh_idle.get("id"), ids, duration=60, exit_time=100)  # type: ignore[arg-type]

    # 9. Add Disjoint `LooneyAccessoryLayer` (46px Hat Pop, Teakettle Hat-Rattle, Smug Tilt, Glasses Slip!)
    def make_acc_anim(name: str, dur: int, loop: str, hy: list, hrot: list, hsy: list, gy: list, grot: list) -> ET.Element:
        a = ET.SubElement(
            candidate_ab,
            "LinearAnimation",
            {"fps": "60", "duration": str(dur), "loopValue": loop, "name": name, "id": ids.next()},
        )
        add_double_track(a, hat_pop_id, 14, hy, ids)
        add_double_track(a, hat_pop_id, 15, hrot, ids)
        add_double_track(a, hat_pop_id, 17, hsy, ids)
        add_double_track(a, glasses_pop_id, 14, gy, ids)
        add_double_track(a, glasses_pop_id, 15, grot, ids)
        return a

    acc_neutral = make_acc_anim(
        "looney_acc_neutral", 6, "oneShot",
        [(0, 0.0, "hold", None)], [(0, 0.0, "hold", None)], [(0, 1.0, "hold", None)],
        [(0, 0.0, "hold", None)], [(0, 0.0, "hold", None)]
    )
    acc_pop = make_acc_anim(
        "looney_acc_pop", 42, "oneShot",
        [(0, 4.0, "cubic", (0.1, 0, 0.2, 1)), (3, 4.0, "cubic", (0.05, 0.85, 0.2, 1.0)), (10, -46.0, "cubic", (0.4, 0, 0.6, 1)), (16, -44.0, "cubic", (0.7, 0, 0.9, 1)), (23, 5.0, "elastic", (1, 1.15, 0.30)), (42, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (10, 0.26, "cubic", (0.4, 0, 0.6, 1)), (16, 0.22, "cubic", (0.6, 0, 0.8, 1)), (23, -0.08, "elastic", (1, 1.0, 0.32)), (42, 0.0, "linear", None)],
        [(0, 0.86, "cubic", (0.1, 0, 0.2, 1)), (10, 1.16, "cubic", (0.4, 0, 0.6, 1)), (23, 0.82, "elastic", (1, 1.1, 0.32)), (42, 1.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (6, 12.0, "elastic", (1, 1.1, 0.32)), (30, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (6, -0.15, "elastic", (1, 1.0, 0.32)), (30, 0.0, "linear", None)],
    )
    acc_tip = make_acc_anim(
        "looney_acc_tip", 42, "oneShot",
        [(0, 0.0, "cubic", (0.15, 0, 0.3, 1)), (10, -28.0, "cubic", (0.4, 0, 0.6, 1)), (22, -26.0, "cubic", (0.5, 0, 0.7, 1)), (30, 3.0, "elastic", (1, 0.9, 0.34)), (42, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.15, 0, 0.3, 1)), (10, -0.32, "cubic", (0.4, 0, 0.6, 1)), (22, -0.28, "cubic", (0.5, 0, 0.7, 1)), (30, 0.06, "elastic", (1, 0.85, 0.34)), (42, 0.0, "linear", None)],
        [(0, 1.0, "cubic", (0.2, 0, 0.4, 1)), (10, 1.08, "cubic", (0.4, 0, 0.6, 1)), (30, 0.92, "elastic", (1, 0.85, 0.34)), (42, 1.0, "linear", None)],
        [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (10, -4.0, "cubic", (0.4, 0, 0.6, 1)), (30, 0.0, "linear", None)],
        [(0, 0.0, "hold", None)],
    )
    acc_jolt = make_acc_anim(
        "looney_acc_jolt", 20, "oneShot",
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (5, -14.0, "elastic", (1, 0.95, 0.34)), (20, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (5, 0.11, "elastic", (1, 0.9, 0.34)), (20, 0.0, "linear", None)],
        [(0, 1.0, "cubic", (0.1, 0, 0.2, 1)), (5, 1.08, "elastic", (1, 0.9, 0.34)), (20, 1.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (5, -5.0, "elastic", (1, 0.9, 0.34)), (20, 0.0, "linear", None)],
        [(0, 0.0, "hold", None)],
    )
    acc_droop = make_acc_anim(
        "looney_acc_droop", 60, "loop",
        [(0, 6.0, "cubic", (0.4, 0, 0.6, 1)), (30, 8.5, "cubic", (0.4, 0, 0.6, 1)), (60, 6.0, "linear", None)],
        [(0, 0.09, "cubic", (0.4, 0, 0.6, 1)), (30, 0.12, "cubic", (0.4, 0, 0.6, 1)), (60, 0.09, "linear", None)],
        [(0, 0.96, "hold", None), (60, 0.96, "hold", None)],
        [(0, 6.0, "cubic", (0.4, 0, 0.6, 1)), (30, 7.5, "cubic", (0.4, 0, 0.6, 1)), (60, 6.0, "linear", None)],
        [(0, 0.11, "cubic", (0.4, 0, 0.6, 1)), (30, 0.14, "cubic", (0.4, 0, 0.6, 1)), (60, 0.11, "linear", None)],
    )
    # Jaunty cocked tilt for smug swagger
    acc_smug = make_acc_anim(
        "looney_acc_smug", 72, "loop",
        [(0, -3.0, "cubic", (0.4, 0, 0.6, 1)), (36, -6.0, "cubic", (0.4, 0, 0.6, 1)), (72, -3.0, "linear", None)],
        [(0, -0.09, "cubic", (0.4, 0, 0.6, 1)), (36, -0.04, "cubic", (0.4, 0, 0.6, 1)), (72, -0.09, "linear", None)],
        [(0, 1.02, "hold", None), (72, 1.02, "hold", None)],
        [(0, -2.5, "cubic", (0.4, 0, 0.6, 1)), (36, -0.5, "cubic", (0.4, 0, 0.6, 1)), (72, -2.5, "linear", None)],
        [(0, -0.03, "hold", None), (72, -0.03, "hold", None)],
    )
    # Boiling teakettle hat-rattle on deadlock!
    acc_deadlock = make_acc_anim(
        "looney_acc_deadlock", 18, "loop",
        [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (4, -14.0, "cubic", (0.3, 0, 0.5, 1)), (9, -2.0, "cubic", (0.2, 0, 0.4, 1)), (13, -11.0, "cubic", (0.3, 0, 0.5, 1)), (18, 0.0, "linear", None)],
        [(0, -0.05, "cubic", (0.2, 0, 0.4, 1)), (5, 0.08, "cubic", (0.2, 0, 0.4, 1)), (11, -0.07, "cubic", (0.2, 0, 0.4, 1)), (18, -0.05, "linear", None)],
        [(0, 0.96, "cubic", (0.2, 0, 0.4, 1)), (4, 1.08, "cubic", (0.3, 0, 0.5, 1)), (9, 0.97, "cubic", (0.2, 0, 0.4, 1)), (18, 0.96, "linear", None)],
        [(0, -1.0, "cubic", (0.2, 0, 0.4, 1)), (9, 2.5, "cubic", (0.2, 0, 0.4, 1)), (18, -1.0, "linear", None)],
        [(0, 0.03, "cubic", (0.2, 0, 0.4, 1)), (9, -0.03, "cubic", (0.2, 0, 0.4, 1)), (18, 0.03, "linear", None)],
    )

    acc_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "LooneyAccessoryLayer", "id": ids.next()})
    acc_entry = ET.SubElement(acc_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    acc_any = ET.SubElement(acc_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(acc_layer, "ExitState", {"x": "940", "y": "-180", "id": ids.next()})

    st_acc_neu = ET.SubElement(acc_layer, "AnimationState", {"x": "220", "y": "0", "animationId": acc_neutral.get("id"), "id": ids.next()})
    st_acc_pop = ET.SubElement(acc_layer, "AnimationState", {"x": "460", "y": "0", "animationId": acc_pop.get("id"), "id": ids.next()})
    st_acc_tip = ET.SubElement(acc_layer, "AnimationState", {"x": "700", "y": "0", "animationId": acc_tip.get("id"), "id": ids.next()})
    st_acc_jlt = ET.SubElement(acc_layer, "AnimationState", {"x": "940", "y": "0", "animationId": acc_jolt.get("id"), "id": ids.next()})
    st_acc_drp = ET.SubElement(acc_layer, "AnimationState", {"x": "220", "y": "160", "animationId": acc_droop.get("id"), "id": ids.next()})
    st_acc_smg = ET.SubElement(acc_layer, "AnimationState", {"x": "460", "y": "160", "animationId": acc_smug.get("id"), "id": ids.next()})
    st_acc_dlk = ET.SubElement(acc_layer, "AnimationState", {"x": "700", "y": "160", "animationId": acc_deadlock.get("id"), "id": ids.next()})

    make_transition(acc_entry, st_acc_neu.get("id"), ids, duration=0)  # type: ignore[arg-type]

    for pname, st in (
        ("idle", st_acc_neu),
        ("speaking", st_acc_neu),
        ("dancing", st_acc_neu),
        ("smug", st_acc_smg),
        ("deadlock", st_acc_dlk),
        ("shocked", st_acc_pop),
        ("victorious", st_acc_tip),
        ("defeated", st_acc_drp),
    ):
        tr = make_transition(acc_any, st.get("id"), ids, duration=40)  # type: ignore[arg-type]
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[pname])
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    tr_acc_rm = make_transition(acc_any, st_acc_neu.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_acc_rm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)

    for prop_id, target_st in (
        (cand_lose_prop, st_acc_pop),
        (cand_win_prop, st_acc_tip),
        (cand_shout_prop, st_acc_jlt),
    ):
        tr = make_transition(acc_any, target_st.get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(tr, f"{cand_vm_id}-{prop_id}", ids, is_trigger=True)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
        make_transition(target_st, st_acc_neu.get("id"), ids, duration=60, exit_time=100)  # type: ignore[arg-type]

    ET.indent(tree, space="    ")
    tree.write(SCENE_PATH, encoding="utf-8", xml_declaration=False)
    print(f"Compiled modular Looney Tunes rig v3 into {SCENE_PATH} ({SCENE_PATH.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Modular Rive Rig Compiler for Surrealpolitik (`Assets/RiveSrc/candidate/`).

Reads `rig_manifest.json` and deterministically compiles the Looney Tunes modular
architecture into `scene.rml` (idempotent — safe to re-run after any manifest edit):

1. Reusable Rive Component Artboards (`isComponent="true"`, `originX=0.5`, `originY=0.5`,
   `clip="false"`) bound to a nested `LooneyFaceVM` (`CandidateVM.face`) with `componentProps="1"`:
   - `LooneyEyesComponent`: autonomous irregular double-blinks (species-tinted + custom `headTint`),
     live `gazeX`/`gazeY` pupil tracking via `DataConverterRangeMapper`, explosive Tex Avery
     bug-out eye-pop (`shocked` / `loseWince`) with `ElasticInterpolator` overshoot & quiver,
     hypnotic spinning dizzy spirals (`defeated`), gleaming 1920s starbursts (`victorious` /
     `winFlourish`), and cocky angled half-lids (`smug`).
   - `CartoonFXComponent`: hand-inked comic shout-burst strokes (`shout` / `speaking`),
     flying sweat droplets + crackling shock lightning (`shocked` / `loseWince`), pulsing
     crimson anger vein & rising steam (`deadlock`), and twinkling crown sparkles (`victorious`).
2. Disjoint Looney Tunes Physics Layers on `Candidate` (zero property overlap with `PoseLayer`,
   `MotionLayer`, or `ReactionLayer`):
   - `LooneyHeadLayer` -> `HeadLooneySquash`: volume-preserving cartoon squash & stretch
     with anticipation crunch, explosive recoil stretch, and `ElasticInterpolator` settle.
   - `LooneyAccessoryLayer` -> `HatPopOffset` + `GlassesPopOffset`: overlapping 46px
     Wile E. Coyote hat-pop, glasses nose-slip, jaunty victory hat-tip, and defeated droop.
   - Animated cartoon lip-flap chatter on `pose_speaking` (`speaking` <-> `idle`) and
     cackle bounce on `pose_victorious` (`victorious` <-> `speaking`).
   - Per-species `FaceSpeciesOffset` positioning driven automatically by `HeadLayer` from
     `rig_manifest.json` (adding a future Season 2+ species requires only one manifest block).
"""
from __future__ import annotations

import json
import math
import xml.etree.ElementTree as ET
from pathlib import Path

RIG_DIR = Path(__file__).resolve().parent
MANIFEST_PATH = RIG_DIR / "rig_manifest.json"
SCENE_PATH = RIG_DIR / "scene.rml"

# Deterministic tag markers so re-running the compiler strips prior generated blocks cleanly.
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


def strip_previous_modular_blocks(root: ET.Element, candidate_ab: ET.Element) -> None:
    """Makes this compiler 100% idempotent by cleanly unwrapping & removing prior outputs."""
    # Remove generated root artboards, component assets, view models, and converters
    for child in list(root):
        nm = child.get("name", "")
        if child.tag in ("Artboard", "ComponentAsset") and nm in GEN_ARTBOARD_NAMES:
            root.remove(child)
        elif child.tag == "ViewModel" and nm in GEN_VM_NAMES:
            root.remove(child)
        elif child.tag == "DataConverterRangeMapper" and nm in GEN_CONVERTER_NAMES:
            root.remove(child)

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

    # Collect existing FaceSpeciesOffset IDs so we strip their head_* tracks cleanly
    face_offset_ids = {
        el.get("id") for el in candidate_ab.iter("Node") if el.get("name") == "FaceSpeciesOffset" and el.get("id")
    }

    # Remove FaceSpeciesOffset (and its nested artboards)
    for node in [el for el in candidate_ab.iter("Node") if el.get("name") == "FaceSpeciesOffset"]:
        parent = find_parent(candidate_ab, node)
        parent.remove(node)

    # Remove generated animations and layers from Candidate artboard & state machine
    sm = find_by_name(candidate_ab, "StateMachine", "CandidateSM")
    for layer in list(sm):
        if layer.tag == "StateMachineLayer" and layer.get("name") in GEN_LAYER_NAMES:
            sm.remove(layer)
    for anim in list(candidate_ab):
        if anim.tag == "LinearAnimation" and anim.get("name", "").startswith(GEN_ANIM_PREFIXES):
            candidate_ab.remove(anim)

    # Remove FaceSpeciesOffset keys from head_* animations
    if face_offset_ids:
        for anim in candidate_ab.findall("LinearAnimation"):
            if anim.get("name", "").startswith("head_"):
                for ko in list(anim.findall("KeyedObject")):
                    if ko.get("objectId") in face_offset_ids:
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

    # 1. Autonomous Cartoon Eyelid Blink Node (scaleY animates 0 -> 1.08 -> 0 over both sockets!)
    # Note Rive RML draw order: FIRST child renders ON TOP (front), LAST child renders UNDER (back).
    blink_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx:.1f}", "y": f"{cy:.1f}", "opacity": "0.0", "scaleY": "0.05", "name": "BlinkRoot", "id": ids.next()},
    )
    blink_root_id = blink_root.get("id")
    assert blink_root_id
    for side, sx in (("L", -half_dx), ("R", half_dx)):
        # Front: crisp curved closed-eyelid ink line with snappy outer cartoon lash flick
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
        # Middle: custom headTint color overlay (blends over LidFill below!)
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
        # Back: species-matched cartoon eyelid dome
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

    # 2. Smug Heavy Half-Lids Overlay (Bugs Bunny / Daffy Duck sly half-lidded side-eye!)
    smug_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx:.1f}", "y": f"{cy - 8.5:.1f}", "opacity": "0.0", "name": "SmugLidsRoot", "id": ids.next()},
    )
    smug_root_id = smug_root.get("id")
    assert smug_root_id
    for side, sx, tilt in (("L", -half_dx, 0.14), ("R", half_dx, -0.14)):
        lid_n = ET.SubElement(
            smug_root, "Node", {"x": f"{sx:.1f}", "y": "0", "rotation": f"{tilt:.3f}", "name": f"SmugLid_{side}", "id": ids.next()}
        )
        lid_poly = [(-15.0, -3.5), (-8.0, -7.5), (0.0, -8.5), (8.0, -7.5), (15.0, -3.5), (14.5, 4.0), (-14.5, 4.0)]
        # Front: heavy bottom lid rim ink stroke
        add_polygon_shape(
            lid_n,
            f"SmugRim_{side}",
            [(-15.5, 4.0), (0.0, 5.2), (15.5, 4.0)],
            ids,
            stroke_color="FF1C1411",
            stroke_width=3.2,
            closed=False,
        )
        # Middle: custom headTint overlay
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
        # Back: species-matched skin fill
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

    for side, sx, eye_w, eye_h in (("L", -half_dx - 2.0, 32.0, 36.0), ("R", half_dx + 2.0, 34.0, 38.0)):
        eye_node = ET.SubElement(
            pop_root, "Node", {"x": f"{sx:.1f}", "y": "0", "name": f"PopEye_{side}", "id": ids.next()}
        )
        # Front 1: Floating startled comic eyebrow shooting off the top of the popped eye!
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
        # Front 2: Gaze-bound pinprick pupil + crisp comic specular highlight!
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
        # Glint first (front), pupil dot second (under glint)
        add_ellipse_shape(pupil_node, f"PupilGlint_{side}", 3.0, 3.0, ids, x=-1.8, y=-2.0, fill_color="FFFFFFFF")
        add_ellipse_shape(pupil_node, f"PupilDot_{side}", 8.0, 9.0, ids, fill_color="FF191311")
        # Front 3: Red comic shock veins near outer rim
        add_polygon_shape(
            eye_node,
            f"PopVein_{side}",
            [(-12.5, -5.0), (-7.5, -2.5), (-9.5, 1.0), (-5.5, 2.5)],
            ids,
            stroke_color="FFC83B32",
            stroke_width=1.5,
            closed=False,
            x=-1.0 if side == "L" else 13.0,
            y=1.0,
        )
        # Back: Massive ivory cartoon sclera with heavy lithograph ink outline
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
        # Front: spinning ink spiral
        add_polygon_shape(
            sp_node,
            f"DizzySpiral_{side}",
            spiral_points(max_r=10.0, turns=2.3, steps=24),
            ids,
            stroke_color="FF211815",
            stroke_width=2.3,
            closed=False,
        )
        # Back: cream sclera disc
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

    # 5. Victorious Gleaming Cartoon Star Glints at outer eye corners (keeps happy squint eyes readable!)
    star_root = ET.SubElement(
        ab, "Node", {"x": f"{cx:.1f}", "y": f"{cy:.1f}", "opacity": "0.0", "scaleX": "0.2", "scaleY": "0.2", "name": "StarEyesRoot", "id": ids.next()}
    )
    star_root_id = star_root.get("id")
    assert star_root_id
    star_spin_ids: list[str] = []
    for side, sx, sy in (("L", -half_dx - 16.0, -8.0), ("R", half_dx + 16.0, -8.0)):
        st_node = ET.SubElement(
            star_root, "Node", {"x": f"{sx:.1f}", "y": f"{sy:.1f}", "name": f"StarEye_{side}", "id": ids.next()}
        )
        star_spin_ids.append(st_node.get("id"))  # type: ignore[arg-type]
        # Front: white sparkle core; Back: golden 4-point star
        add_ellipse_shape(st_node, f"StarCore_{side}", 4.5, 4.5, ids, fill_color="FFFFFBF0")
        add_polygon_shape(
            st_node,
            f"StarShape_{side}",
            star4_points(outer_r=13.0, inner_r=4.0),
            ids,
            fill_color="FFF4BE3B",
            stroke_color="FF1E1714",
            stroke_width=2.0,
        )

    # --- Animations inside LooneyEyesComponent ---
    # Layer 1 (BlinkLayer): autonomous irregular double-blink loop vs reduced/off
    anim_blink_loop = ET.SubElement(
        ab, "LinearAnimation", {"fps": "60", "duration": "288", "loopValue": "loop", "name": "eyes_blink_loop", "id": ids.next()}
    )
    # Single blink around f=54..62, cheeky double-blink at f=210..218 & f=226..234
    add_double_track(
        anim_blink_loop,
        blink_root_id,
        18,  # opacity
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
        17,  # scaleY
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

    # Layer 2 (EyeModeLayer): normal / smug / bug-out eye-pop (shocked & loseWince) / dizzy (defeated) / stars (victorious & winFlourish)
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
        14,  # y subtle sly brow drift
        [(0, cy - 9.0, "cubic", (0.42, 0, 0.58, 1)), (30, cy - 11.5, "cubic", (0.42, 0, 0.58, 1)), (60, cy - 9.0, "linear", None)],
        ids,
    )

    # Tex Avery Bug-Out Eye-Pop (sustained shocked loop: rapid rubbery pop + comic tremor!)
    anim_mode_pop = make_mode_anim("eyes_mode_pop", 48, "loop")
    clear_others(anim_mode_pop, "pop")
    add_double_track(anim_mode_pop, pop_root_id, 18, [(0, 1.0, "hold", None), (48, 1.0, "hold", None)], ids)
    add_double_track(
        anim_mode_pop,
        pop_root_id,
        16,  # scaleX explosive pop + vibrating quiver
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
        17,  # scaleY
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

    # One-shot Wild Take Eye-Pop (for `loseWince` trigger!)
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

    # Dizzy Spinning Spirals (`defeated`)
    anim_mode_dizzy = make_mode_anim("eyes_mode_dizzy", 60, "loop")
    clear_others(anim_mode_dizzy, "dizzy")
    add_double_track(anim_mode_dizzy, dizzy_root_id, 18, [(0, 0.96, "hold", None), (60, 0.96, "hold", None)], ids)
    add_double_track(anim_mode_dizzy, dizzy_spin_ids[0], 15, [(0, 0.0, "linear", None), (60, 6.2832, "linear", None)], ids)
    add_double_track(anim_mode_dizzy, dizzy_spin_ids[1], 15, [(0, 0.0, "linear", None), (60, -6.2832, "linear", None)], ids)

    # Victorious Twinkling Stars (`victorious` / `winFlourish`)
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

    # StateMachine inside LooneyEyesComponent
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
    # Pause blink during shocked / defeated / victorious so special eyes never get clipped by lids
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
    ET.SubElement(ml, "ExitState", {"x": "820", "y": "-180", "id": ids.next()})

    st_norm = ET.SubElement(ml, "AnimationState", {"x": "220", "y": "0", "animationId": anim_mode_normal.get("id"), "id": ids.next()})
    st_smug = ET.SubElement(ml, "AnimationState", {"x": "460", "y": "0", "animationId": anim_mode_smug.get("id"), "id": ids.next()})
    st_pop = ET.SubElement(ml, "AnimationState", {"x": "700", "y": "0", "animationId": anim_mode_pop.get("id"), "id": ids.next()})
    st_pop1 = ET.SubElement(ml, "AnimationState", {"x": "220", "y": "160", "animationId": anim_pop_oneshot.get("id"), "id": ids.next()})
    st_dizzy = ET.SubElement(ml, "AnimationState", {"x": "460", "y": "160", "animationId": anim_mode_dizzy.get("id"), "id": ids.next()})
    st_star = ET.SubElement(ml, "AnimationState", {"x": "700", "y": "160", "animationId": anim_mode_star.get("id"), "id": ids.next()})

    make_transition(ml_entry, st_norm.get("id"), ids, duration=0)  # type: ignore[arg-type]

    pose_to_state = {
        "idle": st_norm,
        "speaking": st_norm,
        "deadlock": st_norm,
        "dancing": st_norm,
        "smug": st_smug,
        "shocked": st_pop,
        "defeated": st_dizzy,
        "victorious": st_star,
    }
    for pname, st in pose_to_state.items():
        tr = make_transition(ml_any, st.get("id"), ids, duration=50)  # type: ignore[arg-type]
        make_vm_cond(tr, f"{fvm}-{face_vm_ids['pose']}", ids, enum_val_id=pose_value_ids[pname])
        make_vm_cond(tr, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=False)

    tr_rm = make_transition(ml_any, st_norm.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_rm, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=True)

    # Triggered Wild Take Eye-Pop on loseWince!
    tr_lose = make_transition(ml_any, st_pop1.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_lose, f"{fvm}-{face_vm_ids['loseWince']}", ids, is_trigger=True)
    make_vm_cond(tr_lose, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=False)
    make_transition(st_pop1, st_norm.get("id"), ids, duration=60, exit_time=100)  # type: ignore[arg-type]

    return ab_id, sm_id


def build_cartoon_fx_component(
    root: ET.Element,
    manifest: dict,
    face_vm_ids: dict[str, str],
    pose_value_ids: dict[str, str],
    ids: IdGen,
) -> tuple[str, str]:
    """Builds the reusable `CartoonFXComponent` (`isComponent="true"`) artboard."""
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

    # 1. Comic Shout Burst Lines (left/front of mouth)
    shout_root = ET.SubElement(
        ab, "Node", {"x": f"{cx - 72.0:.1f}", "y": f"{cy + 26.0:.1f}", "opacity": "0.0", "scaleX": "0.2", "scaleY": "0.2", "name": "ShoutBurstRoot", "id": ids.next()}
    )
    shout_id = shout_root.get("id")
    assert shout_id
    for idx, pts in enumerate([
        [(-8.0, -14.0), (-34.0, -28.0)],
        [(-12.0, 2.0), (-42.0, 4.0)],
        [(-8.0, 18.0), (-32.0, 32.0)],
    ]):
        add_polygon_shape(
            shout_root, f"ShoutRay_{idx}", pts, ids, stroke_color="FF1E1714", stroke_width=3.8, closed=False
        )

    # 2. Shocked Sweat Drops + Crackling Lightning Bolt (right temple)
    shock_root = ET.SubElement(
        ab, "Node", {"x": f"{cx + 56.0:.1f}", "y": f"{cy - 34.0:.1f}", "opacity": "0.0", "scaleX": "0.2", "scaleY": "0.2", "name": "ShockFXRoot", "id": ids.next()}
    )
    shock_id = shock_root.get("id")
    assert shock_id
    # Flying cartoon sweat teardrop
    drop_pts = [(0.0, -14.0), (8.0, 2.0), (6.5, 11.0), (0.0, 14.0), (-6.5, 11.0), (-8.0, 2.0)]
    add_polygon_shape(
        shock_root, "SweatDrop", drop_pts, ids, fill_color="FF9ED6F2", stroke_color="FF1E1714", stroke_width=2.6, x=8.0, y=14.0
    )
    # Crackling golden-yellow comic lightning bolt above temple
    bolt_pts = [(2.0, -34.0), (18.0, -56.0), (10.0, -52.0), (26.0, -76.0), (6.0, -58.0), (14.0, -58.0)]
    add_polygon_shape(
        shock_root, "ShockBolt", bolt_pts, ids, fill_color="FFF4C842", stroke_color="FF1E1714", stroke_width=2.4
    )

    # 3. Deadlock Cartoon Anger Vein + Steam Puff (top-right brow)
    anger_root = ET.SubElement(
        ab, "Node", {"x": f"{cx + 42.0:.1f}", "y": f"{cy - 44.0:.1f}", "opacity": "0.0", "scaleX": "0.85", "scaleY": "0.85", "name": "AngerVeinRoot", "id": ids.next()}
    )
    anger_id = anger_root.get("id")
    assert anger_id
    for idx, pts in enumerate([
        [(-12.0, -4.0), (-4.0, -4.0), (-4.0, -12.0)],
        [(12.0, -4.0), (4.0, -4.0), (4.0, -12.0)],
        [(-12.0, 4.0), (-4.0, 4.0), (-4.0, 12.0)],
        [(12.0, 4.0), (4.0, 4.0), (4.0, 12.0)],
    ]):
        add_polygon_shape(
            anger_root, f"VeinArm_{idx}", pts, ids, stroke_color="FFC8342A", stroke_width=3.2, closed=False
        )

    # 4. Victorious Twinkling Crown Sparkles (orbiting above crown)
    spark_root = ET.SubElement(
        ab, "Node", {"x": f"{cx:.1f}", "y": f"{cy - 70.0:.1f}", "opacity": "0.0", "scaleX": "0.2", "scaleY": "0.2", "name": "VictorySparklesRoot", "id": ids.next()}
    )
    spark_id = spark_root.get("id")
    assert spark_id
    for idx, (sx, sy, rad) in enumerate([(-62.0, 12.0, 13.0), (0.0, -20.0, 16.0), (64.0, 10.0, 12.0)]):
        add_polygon_shape(
            spark_root,
            f"CrownStar_{idx}",
            star4_points(outer_r=rad, inner_r=rad * 0.30),
            ids,
            fill_color="FFF4C23F",
            stroke_color="FF1E1714",
            stroke_width=2.0,
            x=sx,
            y=sy,
        )

    def clear_fx(anim: ET.Element, active: str) -> None:
        for nm, oid in (("shout", shout_id), ("shock", shock_id), ("anger", anger_id), ("spark", spark_id)):
            if nm != active:
                add_double_track(anim, oid, 18, [(0, 0.0, "hold", None)], ids)

    anim_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "fx_idle", "id": ids.next()})
    clear_fx(anim_idle, "none")

    anim_shout = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "24", "loopValue": "oneShot", "name": "fx_shout", "id": ids.next()})
    clear_fx(anim_shout, "shout")
    add_double_track(anim_shout, shout_id, 18, [(0, 1.0, "hold", None), (16, 1.0, "cubic", (0.4, 0, 0.6, 1)), (24, 0.0, "hold", None)], ids)
    add_double_track(anim_shout, shout_id, 16, [(0, 0.25, "cubic", (0.1, 0, 0.2, 1)), (5, 1.25, "elastic", (1, 0.9, 0.3)), (24, 0.95, "linear", None)], ids)
    add_double_track(anim_shout, shout_id, 17, [(0, 0.25, "cubic", (0.1, 0, 0.2, 1)), (5, 1.25, "elastic", (1, 0.9, 0.3)), (24, 0.95, "linear", None)], ids)

    anim_shock = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "fx_shock", "id": ids.next()})
    clear_fx(anim_shock, "shock")
    add_double_track(anim_shock, shock_id, 18, [(0, 1.0, "hold", None), (48, 1.0, "hold", None)], ids)
    add_double_track(anim_shock, shock_id, 16, [(0, 0.4, "cubic", (0.1, 0, 0.2, 1)), (6, 1.18, "elastic", (1, 1.1, 0.28)), (28, 1.02, "cubic", (0.4, 0, 0.6, 1)), (48, 1.10, "linear", None)], ids)
    add_double_track(anim_shock, shock_id, 17, [(0, 0.4, "cubic", (0.1, 0, 0.2, 1)), (6, 1.18, "elastic", (1, 1.1, 0.28)), (28, 1.02, "cubic", (0.4, 0, 0.6, 1)), (48, 1.10, "linear", None)], ids)
    add_double_track(anim_shock, shock_id, 14, [(0, cy - 32.0, "cubic", (0.3, 0, 0.5, 1)), (24, cy - 22.0, "cubic", (0.3, 0, 0.5, 1)), (48, cy - 32.0, "linear", None)], ids)

    anim_anger = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "32", "loopValue": "loop", "name": "fx_anger", "id": ids.next()})
    clear_fx(anim_anger, "anger")
    add_double_track(anim_anger, anger_id, 18, [(0, 0.95, "hold", None), (32, 0.95, "hold", None)], ids)
    add_double_track(anim_anger, anger_id, 16, [(0, 0.84, "cubic", (0.2, 0, 0.4, 1)), (10, 1.24, "cubic", (0.4, 0, 0.6, 1)), (32, 0.84, "linear", None)], ids)
    add_double_track(anim_anger, anger_id, 17, [(0, 0.84, "cubic", (0.2, 0, 0.4, 1)), (10, 1.24, "cubic", (0.4, 0, 0.6, 1)), (32, 0.84, "linear", None)], ids)

    anim_spark = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "fx_spark", "id": ids.next()})
    clear_fx(anim_spark, "spark")
    add_double_track(anim_spark, spark_id, 18, [(0, 1.0, "hold", None), (48, 1.0, "hold", None)], ids)
    add_double_track(anim_spark, spark_id, 16, [(0, 0.85, "cubic", (0.2, 0, 0.4, 1)), (16, 1.16, "elastic", (1, 0.8, 0.35)), (48, 0.85, "linear", None)], ids)
    add_double_track(anim_spark, spark_id, 17, [(0, 0.85, "cubic", (0.2, 0, 0.4, 1)), (16, 1.16, "elastic", (1, 0.8, 0.35)), (48, 0.85, "linear", None)], ids)
    add_double_track(anim_spark, spark_id, 14, [(0, cy - 70.0, "cubic", (0.4, 0, 0.6, 1)), (24, cy - 78.0, "cubic", (0.4, 0, 0.6, 1)), (48, cy - 70.0, "linear", None)], ids)

    sm = ET.SubElement(ab, "StateMachine", {"name": cfg["stateMachine"], "id": sm_id})
    layer = ET.SubElement(sm, "StateMachineLayer", {"name": "FXLayer", "id": ids.next()})
    entry = ET.SubElement(layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    any_s = ET.SubElement(layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(layer, "ExitState", {"x": "820", "y": "-180", "id": ids.next()})

    st_idle = ET.SubElement(layer, "AnimationState", {"x": "220", "y": "0", "animationId": anim_idle.get("id"), "id": ids.next()})
    st_shout = ET.SubElement(layer, "AnimationState", {"x": "460", "y": "0", "animationId": anim_shout.get("id"), "id": ids.next()})
    st_shock = ET.SubElement(layer, "AnimationState", {"x": "700", "y": "0", "animationId": anim_shock.get("id"), "id": ids.next()})
    st_anger = ET.SubElement(layer, "AnimationState", {"x": "220", "y": "160", "animationId": anim_anger.get("id"), "id": ids.next()})
    st_spark = ET.SubElement(layer, "AnimationState", {"x": "460", "y": "160", "animationId": anim_spark.get("id"), "id": ids.next()})

    make_transition(entry, st_idle.get("id"), ids, duration=0)  # type: ignore[arg-type]

    for pname, st in (
        ("idle", st_idle),
        ("speaking", st_idle),
        ("smug", st_idle),
        ("defeated", st_idle),
        ("dancing", st_idle),
        ("shocked", st_shock),
        ("deadlock", st_anger),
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
    """Adds genuine Looney Tunes cartoon lip-flap chatter on `pose_speaking` (`speaking` <-> `idle`)
    and laughing cackle chatter on `pose_victorious` (`victorious` <-> `speaking`) across all species."""
    species_list = ["boar", "vulture", "octopus", "elephant"]
    expr_node_ids: dict[tuple[str, str], str] = {}
    solo_ids: dict[str, str] = {}
    for sp in species_list:
        solo = find_by_name(candidate_ab, "Solo", f"HeadExprSolo_{sp}")
        solo_ids[sp] = solo.get("id")  # type: ignore[assignment]
        for expr in ("idle", "speaking", "victorious"):
            node = find_by_name(solo, "Node", f"Head_{sp}_{expr}")
            expr_node_ids[(sp, expr)] = node.get("id")  # type: ignore[assignment]

    def rewrite_solo_chatter(anim_name: str, frame_exprs: list[tuple[int, str]]) -> None:
        anim = find_by_name(candidate_ab, "LinearAnimation", anim_name)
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

    # Crisp 5 Hz cartoon speaking jaw flap inside pose_speaking (90 frames @ 60fps = 1.5s loop)
    rewrite_solo_chatter(
        "pose_speaking",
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
    # Triumphant laughing cackle inside pose_victorious (96 frames @ 60fps)
    rewrite_solo_chatter(
        "pose_victorious",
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


def main() -> None:
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    tree = ET.parse(SCENE_PATH)
    root = tree.getroot()

    candidate_ab = find_by_name(root, "Artboard", manifest["artboard"]["name"])
    strip_previous_modular_blocks(root, candidate_ab)
    ids = IdGen(find_max_id(root) + 10)

    # Locate existing PoseState enum + CandidateVM properties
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

    # 1. Create gaze DataConverterRangeMappers (-1..1 -> +/- pixels)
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

    # 2. Create reusable nested `LooneyFaceVM` with `componentProps="1"`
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

    # Attach `face` ViewModelPropertyViewModel onto CandidateVM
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
    # 4a. HeadLooneySquash wraps HeadBreath inside HeadPivot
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

    # 4b. HatPopOffset wraps HatSpeciesOffset inside HatBreath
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

    # 4c. GlassesPopOffset wraps GlassesSpeciesOffset inside HeadBreath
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

    # 4d. Insert FaceSpeciesOffset inside HeadBreath right BELOW GlassesPopOffset and ABOVE HeadSpeciesSolo!
    # In Rive draw order, earlier siblings draw ON TOP of later siblings; placing FaceSpeciesOffset
    # right after GlassesPopOffset (and before HeadSpeciesSolo) draws eyes/FX cleanly OVER the head
    # and UNDER glasses/hats!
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

    face_bind_path = f"{cand_vm_id}-{cand_face_prop_id}"
    eyes_w = float(manifest["components"]["eyesComponent"]["width"])
    eyes_h = float(manifest["components"]["eyesComponent"]["height"])
    fx_w = float(manifest["components"]["fxComponent"]["width"])
    fx_h = float(manifest["components"]["fxComponent"]["height"])
    # Mount CartoonFX on top of LooneyEyes inside FaceSpeciesOffset, offset by (-w/2, -h/2)
    # so each nested artboard's visual center aligns dead-on with FaceSpeciesOffset (0,0)!
    na_fx = ET.SubElement(
        face_offset_node,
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

    # 5. Drive FaceSpeciesOffset automatically from `head_*` animations in HeadLayer!
    for sp, sp_cfg in manifest["species"].items():
        head_anim = find_by_name(candidate_ab, "LinearAnimation", f"head_{sp}")
        fo = sp_cfg["faceOffset"]
        add_double_track(head_anim, face_offset_id, 13, [(0, float(fo["x"]), "hold", None)], ids)
        add_double_track(head_anim, face_offset_id, 14, [(0, float(fo["y"]), "hold", None)], ids)
        add_double_track(head_anim, face_offset_id, 16, [(0, float(fo["scaleX"]), "hold", None)], ids)
        add_double_track(head_anim, face_offset_id, 17, [(0, float(fo["scaleY"]), "hold", None)], ids)

    # 6. Upgrade mouth chatter on `pose_speaking` & `pose_victorious`
    upgrade_mouth_chatter(candidate_ab, ids)

    # 7. Add Disjoint `LooneyHeadLayer` (volume-preserving cartoon squash & stretch!)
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
    # Snappy cartoon jaw-chatter squash & stretch
    lh_speaking = make_head_anim(
        "looney_head_speaking", 36, "loop",
        [(0, 1.09, "cubic", (0.2, 0, 0.3, 1)), (6, 0.92, "cubic", (0.2, 0, 0.3, 1)), (12, 1.08, "cubic", (0.2, 0, 0.3, 1)), (18, 0.93, "cubic", (0.2, 0, 0.3, 1)), (24, 1.10, "cubic", (0.2, 0, 0.3, 1)), (30, 0.94, "cubic", (0.2, 0, 0.3, 1)), (36, 1.09, "linear", None)],
        [(0, 0.92, "cubic", (0.2, 0, 0.3, 1)), (6, 1.10, "cubic", (0.2, 0, 0.3, 1)), (12, 0.93, "cubic", (0.2, 0, 0.3, 1)), (18, 1.09, "cubic", (0.2, 0, 0.3, 1)), (24, 0.91, "cubic", (0.2, 0, 0.3, 1)), (30, 1.08, "cubic", (0.2, 0, 0.3, 1)), (36, 0.92, "linear", None)],
        [(0, 4.0, "cubic", (0.2, 0, 0.3, 1)), (6, -5.0, "cubic", (0.2, 0, 0.3, 1)), (12, 3.5, "cubic", (0.2, 0, 0.3, 1)), (18, -4.5, "cubic", (0.2, 0, 0.3, 1)), (24, 4.5, "cubic", (0.2, 0, 0.3, 1)), (30, -4.0, "cubic", (0.2, 0, 0.3, 1)), (36, 4.0, "linear", None)],
        [(0, -0.04, "cubic", (0.3, 0, 0.5, 1)), (12, 0.05, "cubic", (0.3, 0, 0.5, 1)), (24, -0.05, "cubic", (0.3, 0, 0.5, 1)), (36, -0.04, "linear", None)],
    )
    # Tex Avery Wild Take! Crunch anticipation -> explosive stretch -> elastic jitter
    lh_shocked = make_head_anim(
        "looney_head_shocked", 48, "loop",
        [(0, 1.24, "cubic", (0.1, 0, 0.2, 1)), (4, 0.80, "elastic", (1, 1.25, 0.28)), (18, 0.96, "cubic", (0.3, 0, 0.5, 1)), (26, 1.06, "cubic", (0.3, 0, 0.5, 1)), (34, 0.94, "cubic", (0.3, 0, 0.5, 1)), (42, 1.04, "cubic", (0.3, 0, 0.5, 1)), (48, 0.98, "linear", None)],
        [(0, 0.78, "cubic", (0.1, 0, 0.2, 1)), (4, 1.26, "elastic", (1, 1.25, 0.28)), (18, 1.04, "cubic", (0.3, 0, 0.5, 1)), (26, 0.95, "cubic", (0.3, 0, 0.5, 1)), (34, 1.06, "cubic", (0.3, 0, 0.5, 1)), (42, 0.97, "cubic", (0.3, 0, 0.5, 1)), (48, 1.02, "linear", None)],
        [(0, 12.0, "cubic", (0.1, 0, 0.2, 1)), (4, -18.0, "elastic", (1, 1.15, 0.30)), (20, -4.0, "cubic", (0.3, 0, 0.5, 1)), (34, -8.0, "cubic", (0.3, 0, 0.5, 1)), (48, -4.0, "linear", None)],
        [(0, 0.06, "cubic", (0.1, 0, 0.2, 1)), (4, -0.14, "elastic", (1, 1.15, 0.28)), (22, -0.05, "cubic", (0.3, 0, 0.5, 1)), (36, 0.04, "cubic", (0.3, 0, 0.5, 1)), (48, -0.05, "linear", None)],
    )
    # Victorious cackle bounce!
    lh_victorious = make_head_anim(
        "looney_head_victorious", 48, "loop",
        [(0, 1.10, "cubic", (0.2, 0, 0.3, 1)), (8, 0.88, "elastic", (1, 0.95, 0.32)), (24, 1.08, "cubic", (0.2, 0, 0.3, 1)), (32, 0.90, "elastic", (1, 0.95, 0.32)), (48, 1.10, "linear", None)],
        [(0, 0.90, "cubic", (0.2, 0, 0.3, 1)), (8, 1.16, "elastic", (1, 0.95, 0.32)), (24, 0.92, "cubic", (0.2, 0, 0.3, 1)), (32, 1.14, "elastic", (1, 0.95, 0.32)), (48, 0.90, "linear", None)],
        [(0, 4.0, "cubic", (0.2, 0, 0.3, 1)), (8, -11.0, "elastic", (1, 0.9, 0.32)), (24, 3.0, "cubic", (0.2, 0, 0.3, 1)), (32, -9.0, "elastic", (1, 0.9, 0.32)), (48, 4.0, "linear", None)],
        [(0, 0.03, "cubic", (0.3, 0, 0.5, 1)), (12, -0.08, "cubic", (0.3, 0, 0.5, 1)), (24, 0.04, "cubic", (0.3, 0, 0.5, 1)), (36, -0.06, "cubic", (0.3, 0, 0.5, 1)), (48, 0.03, "linear", None)],
    )
    # Smug swagger
    lh_smug = make_head_anim(
        "looney_head_smug", 72, "loop",
        [(0, 0.96, "cubic", (0.4, 0, 0.6, 1)), (36, 1.03, "cubic", (0.4, 0, 0.6, 1)), (72, 0.96, "linear", None)],
        [(0, 1.05, "cubic", (0.4, 0, 0.6, 1)), (36, 0.97, "cubic", (0.4, 0, 0.6, 1)), (72, 1.05, "linear", None)],
        [(0, -4.0, "cubic", (0.4, 0, 0.6, 1)), (36, 2.0, "cubic", (0.4, 0, 0.6, 1)), (72, -4.0, "linear", None)],
        [(0, -0.06, "cubic", (0.4, 0, 0.6, 1)), (36, 0.04, "cubic", (0.4, 0, 0.6, 1)), (72, -0.06, "linear", None)],
    )
    # Defeated melt-squash + woozy sway
    lh_defeated = make_head_anim(
        "looney_head_defeated", 96, "loop",
        [(0, 1.11, "cubic", (0.4, 0, 0.6, 1)), (48, 1.15, "cubic", (0.4, 0, 0.6, 1)), (96, 1.11, "linear", None)],
        [(0, 0.89, "cubic", (0.4, 0, 0.6, 1)), (48, 0.85, "cubic", (0.4, 0, 0.6, 1)), (96, 0.89, "linear", None)],
        [(0, 9.0, "cubic", (0.4, 0, 0.6, 1)), (48, 14.0, "cubic", (0.4, 0, 0.6, 1)), (96, 9.0, "linear", None)],
        [(0, -0.08, "cubic", (0.4, 0, 0.6, 1)), (48, 0.09, "cubic", (0.4, 0, 0.6, 1)), (96, -0.08, "linear", None)],
    )
    # Deadlock tight quiver
    lh_deadlock = make_head_anim(
        "looney_head_deadlock", 24, "loop",
        [(0, 1.05, "cubic", (0.3, 0, 0.5, 1)), (6, 0.97, "cubic", (0.3, 0, 0.5, 1)), (12, 1.06, "cubic", (0.3, 0, 0.5, 1)), (18, 0.98, "cubic", (0.3, 0, 0.5, 1)), (24, 1.05, "linear", None)],
        [(0, 0.95, "cubic", (0.3, 0, 0.5, 1)), (6, 1.03, "cubic", (0.3, 0, 0.5, 1)), (12, 0.94, "cubic", (0.3, 0, 0.5, 1)), (18, 1.02, "cubic", (0.3, 0, 0.5, 1)), (24, 0.95, "linear", None)],
        [(0, 2.0, "cubic", (0.3, 0, 0.5, 1)), (12, -2.0, "cubic", (0.3, 0, 0.5, 1)), (24, 2.0, "linear", None)],
        [(0, -0.02, "cubic", (0.3, 0, 0.5, 1)), (12, 0.02, "cubic", (0.3, 0, 0.5, 1)), (24, -0.02, "linear", None)],
    )
    # One-shot Wild Take on shout / loseWince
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

    # 8. Add Disjoint `LooneyAccessoryLayer` (overlapping 46px Hat Pop + Glasses Slip!)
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
    # Wile E. Coyote 46px Hat Pop + Mid-Air Hang + Rubber Slam + Glasses Nose-Slip!
    acc_pop = make_acc_anim(
        "looney_acc_pop", 42, "oneShot",
        [(0, 4.0, "cubic", (0.1, 0, 0.2, 1)), (3, 4.0, "cubic", (0.05, 0.85, 0.2, 1.0)), (10, -46.0, "cubic", (0.4, 0, 0.6, 1)), (16, -44.0, "cubic", (0.7, 0, 0.9, 1)), (23, 5.0, "elastic", (1, 1.15, 0.30)), (42, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (10, 0.26, "cubic", (0.4, 0, 0.6, 1)), (16, 0.22, "cubic", (0.6, 0, 0.8, 1)), (23, -0.08, "elastic", (1, 1.0, 0.32)), (42, 0.0, "linear", None)],
        [(0, 0.86, "cubic", (0.1, 0, 0.2, 1)), (10, 1.16, "cubic", (0.4, 0, 0.6, 1)), (23, 0.82, "elastic", (1, 1.1, 0.32)), (42, 1.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (6, 12.0, "elastic", (1, 1.1, 0.32)), (30, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (6, -0.15, "elastic", (1, 1.0, 0.32)), (30, 0.0, "linear", None)],
    )
    # Jaunty Victory Hat Tip!
    acc_tip = make_acc_anim(
        "looney_acc_tip", 42, "oneShot",
        [(0, 0.0, "cubic", (0.15, 0, 0.3, 1)), (10, -28.0, "cubic", (0.4, 0, 0.6, 1)), (22, -26.0, "cubic", (0.5, 0, 0.7, 1)), (30, 3.0, "elastic", (1, 0.9, 0.34)), (42, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.15, 0, 0.3, 1)), (10, -0.32, "cubic", (0.4, 0, 0.6, 1)), (22, -0.28, "cubic", (0.5, 0, 0.7, 1)), (30, 0.06, "elastic", (1, 0.85, 0.34)), (42, 0.0, "linear", None)],
        [(0, 1.0, "cubic", (0.2, 0, 0.4, 1)), (10, 1.08, "cubic", (0.4, 0, 0.6, 1)), (30, 0.92, "elastic", (1, 0.85, 0.34)), (42, 1.0, "linear", None)],
        [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (10, -4.0, "cubic", (0.4, 0, 0.6, 1)), (30, 0.0, "linear", None)],
        [(0, 0.0, "hold", None)],
    )
    # Shout jolt
    acc_jolt = make_acc_anim(
        "looney_acc_jolt", 20, "oneShot",
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (5, -14.0, "elastic", (1, 0.95, 0.34)), (20, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (5, 0.11, "elastic", (1, 0.9, 0.34)), (20, 0.0, "linear", None)],
        [(0, 1.0, "cubic", (0.1, 0, 0.2, 1)), (5, 1.08, "elastic", (1, 0.9, 0.34)), (20, 1.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (5, -5.0, "elastic", (1, 0.9, 0.34)), (20, 0.0, "linear", None)],
        [(0, 0.0, "hold", None)],
    )
    # Defeated droop (hat slumped over brow, crooked glasses)
    acc_droop = make_acc_anim(
        "looney_acc_droop", 60, "loop",
        [(0, 6.0, "cubic", (0.4, 0, 0.6, 1)), (30, 8.5, "cubic", (0.4, 0, 0.6, 1)), (60, 6.0, "linear", None)],
        [(0, 0.09, "cubic", (0.4, 0, 0.6, 1)), (30, 0.12, "cubic", (0.4, 0, 0.6, 1)), (60, 0.09, "linear", None)],
        [(0, 0.96, "hold", None), (60, 0.96, "hold", None)],
        [(0, 6.0, "cubic", (0.4, 0, 0.6, 1)), (30, 7.5, "cubic", (0.4, 0, 0.6, 1)), (60, 6.0, "linear", None)],
        [(0, 0.11, "cubic", (0.4, 0, 0.6, 1)), (30, 0.14, "cubic", (0.4, 0, 0.6, 1)), (60, 0.11, "linear", None)],
    )

    acc_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "LooneyAccessoryLayer", "id": ids.next()})
    acc_entry = ET.SubElement(acc_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    acc_any = ET.SubElement(acc_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(acc_layer, "ExitState", {"x": "820", "y": "-180", "id": ids.next()})

    st_acc_neu = ET.SubElement(acc_layer, "AnimationState", {"x": "220", "y": "0", "animationId": acc_neutral.get("id"), "id": ids.next()})
    st_acc_pop = ET.SubElement(acc_layer, "AnimationState", {"x": "460", "y": "0", "animationId": acc_pop.get("id"), "id": ids.next()})
    st_acc_tip = ET.SubElement(acc_layer, "AnimationState", {"x": "700", "y": "0", "animationId": acc_tip.get("id"), "id": ids.next()})
    st_acc_jlt = ET.SubElement(acc_layer, "AnimationState", {"x": "220", "y": "160", "animationId": acc_jolt.get("id"), "id": ids.next()})
    st_acc_drp = ET.SubElement(acc_layer, "AnimationState", {"x": "460", "y": "160", "animationId": acc_droop.get("id"), "id": ids.next()})

    make_transition(acc_entry, st_acc_neu.get("id"), ids, duration=0)  # type: ignore[arg-type]

    # Pose-driven accessory states
    for pname, st in (
        ("idle", st_acc_neu),
        ("speaking", st_acc_neu),
        ("smug", st_acc_neu),
        ("deadlock", st_acc_neu),
        ("dancing", st_acc_neu),
        ("shocked", st_acc_pop),
        ("victorious", st_acc_tip),
        ("defeated", st_acc_drp),
    ):
        tr = make_transition(acc_any, st.get("id"), ids, duration=40)  # type: ignore[arg-type]
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[pname])
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    tr_acc_rm = make_transition(acc_any, st_acc_neu.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_acc_rm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)

    # Triggered accessory pops!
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
    print(f"Compiled modular Looney Tunes rig into {SCENE_PATH} ({SCENE_PATH.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()

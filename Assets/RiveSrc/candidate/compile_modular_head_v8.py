#!/usr/bin/env python3
"""Modular Head Rig v8 Extension for Surrealpolitik (`Assets/RiveSrc/candidate/`).

Replaces the 28 legacy static painted expression heads with the true 5-socket
modular surrealist head architecture:
  1. 6 Shared Base Head Domes (`boar`, `vulture`, `octopus`, `elephant`, `human`, `equine`)
  2. 8 Animated Ear Pairs split into separate `EarLeftPivot` / `EarRightPivot` behind skull
  3. 5 Revamped Hand-Inked 1920s Editorial Eye Styles inside `LooneyEyesComponent`
     (always visible on idle/speaking/all poses, with live gaze parallax, blink squash,
     shocked eye-pop, deadlock glare, victorious spinning stars, defeated teardrop!)
  4. 8 Independent Noses / Trunks + Hinged Open/Closed Full Vulture Beak (`noseProfile`)
  5. 6 Standalone Mouths + Wide-Open Speaking Mouth (`MouthSpeechLayer` + `MouthClearanceLayer`)
  6. Per-part Base Ink (`color` blend) + Shading/Trim (`multiply` blend) using exact
     alpha-traced inset contour polygons so black dip-pen outlines never bleed or wash out!
"""
from __future__ import annotations

import math
import xml.etree.ElementTree as ET
from pathlib import Path
from PIL import Image

V8_RIG_DIR = Path(__file__).resolve().parent
V8_ASSETS_DIR = V8_RIG_DIR / "assets"

V8_ENUM_NAMES = {
    "EarsKind",
    "EyesKind",
    "NoseKind",
    "MouthKind",
    "NoseProfileKind",
}

V8_EXTRA_HEADS = ("human", "equine")

# (id, label, scaleL, scaleR, localY, rotL, rotR) — every ear sits at its natural temple height on ALL 6 domes!
V8_EARS = [
    ("boar_ears", "Boar Ears", 0.46, 0.46, -34.0, -0.06, 0.06),
    ("vulture_tufts", "Vulture Tufts", 0.48, 0.48, 4.0, 0.0, 0.0),
    ("octopus_frills", "Octopus Frills", 0.48, 0.48, 6.0, 0.0, 0.0),
    ("elephant_fans", "Elephant Fans", 0.56, 0.56, 6.0, 0.0, 0.0),
    ("human_ears", "Human Ears", 0.36, 0.36, 8.0, 0.0, 0.0),
    ("bear_ears", "Bear Ears", 0.42, 0.42, -38.0, -0.08, 0.08),
    ("donkey_ears", "Donkey Ears", 0.64, 0.64, -58.0, -0.24, 0.24),
    ("clockwork_antlers", "Clockwork Antlers", 0.54, 0.54, -22.0, -0.08, 0.08),
]

V8_EYES = [
    ("fleischer_pie", "1928 Pie-Cut", 0.44, 0.40),
    ("vanity_heavy", "Vanity Heavy-Lids", 0.46, 0.46),
    ("tammany_schemer", "Tammany Schemer", 0.46, 0.46),
    ("vaudeville_starlet", "Vaudeville Starlet", 0.45, 0.45),
    ("unhinged_dada", "Unhinged Dada", 0.45, 0.45),
]

V8_NOSES = [
    ("boar_snout", "Boar Snout", 0.42, 0.0, 4.0),
    ("vulture_beak", "Vulture Beak", 0.64, -14.0, 14.0),
    ("octopus_snub", "Octopus Snub", 0.25, 2.0, -2.0),
    ("elephant_trunk", "Elephant Trunk", 0.54, -18.0, 2.0),
    ("human_bulbous", "Human Bulbous", 0.26, 2.0, -2.0),
    ("bear_snout", "Bear Snout", 0.34, 0.0, 2.0),
    ("equine_nostrils", "Equine Nostrils", 0.36, -2.0, 4.0),
    ("gramophone_horn", "Gramophone Horn", 0.56, -24.0, 4.0),
]

V8_MOUTHS = [
    ("magnate_grin", "Magnate Grin", 0.36, 0.0, 0.0),
    ("gold_smirk", "Gold Smirk", 0.38, 0.0, 0.0),
    ("donkey_buck", "Donkey Buck-Teeth", 0.40, 0.0, 2.0),
    ("octopus_tentacles", "Octopus Tentacles", 0.54, 0.0, -2.0),
    ("cigar_smirk", "Cigar Smirk", 0.46, -6.0, 0.0),
    ("boar_tusks", "Boar Tusked Jaw", 0.40, 0.0, 2.0),
]

V8_DOMES = {
    "boar": {
        "file": "v8_dome_boar.webp",
        "imgX": -8.0, "imgY": -10.0, "imgScale": 0.64,
        "face": (-20.0, -28.0, 0.96, 0.96),
        "nose": (-30.0, 6.0, 0.96, 0.96),
        "mouth": (-20.0, 44.0, 0.96, 0.96),
        "earL": (-74.0, -16.0, 0.90, 0.90),
        "earR": (58.0, -16.0, 1.00, 1.00),
        "hat": (-4.0, -10.0, 0.90, 0.90),
        "glasses": (-20.0, -18.0, 0.96, 0.96),
        "hairFront": (-6.0, -10.0, 0.94, 0.94),
        "hairBack": (-6.0, -6.0, 0.96, 0.96),
        "fx": (-10.0, -48.0, 1.00, 1.00),
    },
    "vulture": {
        "file": "v8_dome_vulture.webp",
        "imgX": -10.0, "imgY": -14.0, "imgScale": 0.65,
        "face": (-24.0, -34.0, 0.90, 0.90),
        "nose": (-34.0, 0.0, 0.94, 0.94),
        "mouth": (-22.0, 36.0, 0.88, 0.88),
        "earL": (-60.0, -18.0, 0.88, 0.88),
        "earR": (46.0, -18.0, 0.98, 0.98),
        "hat": (-10.0, -22.0, 0.86, 0.86),
        "glasses": (-24.0, -20.0, 0.94, 0.94),
        "hairFront": (-12.0, -20.0, 0.88, 0.88),
        "hairBack": (-12.0, -14.0, 0.90, 0.90),
        "fx": (-14.0, -56.0, 0.98, 0.98),
    },
    "octopus": {
        "file": "v8_dome_octopus.webp",
        "imgX": -8.0, "imgY": -16.0, "imgScale": 0.64,
        "face": (-22.0, -18.0, 0.92, 0.92),
        "nose": (-28.0, 14.0, 0.92, 0.92),
        "mouth": (-20.0, 48.0, 0.94, 0.94),
        "earL": (-66.0, -4.0, 0.90, 0.90),
        "earR": (54.0, -4.0, 1.00, 1.00),
        "hat": (-4.0, -24.0, 0.88, 0.88),
        "glasses": (-22.0, -4.0, 1.00, 1.00),
        "hairFront": (-4.0, -20.0, 0.92, 0.92),
        "hairBack": (-4.0, -12.0, 0.96, 0.96),
        "fx": (-12.0, -54.0, 0.96, 0.96),
    },
    "elephant": {
        "file": "v8_dome_elephant.webp",
        "imgX": -8.0, "imgY": -10.0, "imgScale": 0.64,
        "face": (-22.0, -28.0, 0.94, 0.94),
        "nose": (-34.0, 10.0, 0.98, 0.98),
        "mouth": (-20.0, 48.0, 0.92, 0.92),
        "earL": (-74.0, -12.0, 0.92, 0.92),
        "earR": (64.0, -12.0, 1.02, 1.02),
        "hat": (-8.0, -14.0, 0.88, 0.88),
        "glasses": (-22.0, -14.0, 0.96, 0.96),
        "hairFront": (-10.0, -12.0, 0.88, 0.88),
        "hairBack": (-10.0, -6.0, 0.92, 0.92),
        "fx": (-12.0, -52.0, 0.98, 0.98),
    },
    "human": {
        "file": "v8_dome_human.webp",
        "imgX": -10.0, "imgY": -14.0, "imgScale": 0.66,
        "face": (-26.0, -32.0, 0.92, 0.92),
        "nose": (-34.0, 0.0, 0.92, 0.92),
        "mouth": (-24.0, 38.0, 0.90, 0.90),
        "earL": (-62.0, -12.0, 0.88, 0.88),
        "earR": (46.0, -12.0, 0.98, 0.98),
        "hat": (-8.0, -20.0, 0.88, 0.88),
        "glasses": (-24.0, -20.0, 0.96, 0.96),
        "hairFront": (-10.0, -18.0, 0.92, 0.92),
        "hairBack": (-10.0, -12.0, 0.94, 0.94),
        "fx": (-12.0, -56.0, 0.98, 0.98),
    },
    "equine": {
        "file": "v8_dome_equine.webp",
        "imgX": -10.0, "imgY": -12.0, "imgScale": 0.68,
        "face": (-16.0, -36.0, 0.86, 0.86),
        "nose": (-48.0, 12.0, 0.96, 0.96),
        "mouth": (-34.0, 52.0, 0.94, 0.94),
        "earL": (-64.0, -26.0, 0.92, 0.92),
        "earR": (56.0, -26.0, 1.00, 1.00),
        "hat": (-2.0, -16.0, 0.88, 0.88),
        "glasses": (-16.0, -22.0, 0.94, 0.94),
        "hairFront": (-4.0, -18.0, 0.88, 0.88),
        "hairBack": (-4.0, -12.0, 0.92, 0.92),
        "fx": (-8.0, -56.0, 0.98, 0.98),
    },
}

V8_PROP_NAMES = {
    "ears",
    "eyes",
    "nose",
    "mouth",
    "noseProfile",
    "headShadeTint",
    "earsTint",
    "earsShadeTint",
    "noseTint",
    "noseShadeTint",
    "mouthTint",
    "mouthShadeTint",
}

V8_LAYER_NAMES = {
    "EarsLayer",
    "NoseLayer",
    "MouthLayer",
    "MouthClearanceLayer",
    "MouthSpeechLayer",
    "BeakSpeechLayer",
    "EarLifeLayer",
}

V8_ANIM_PREFIXES = (
    "v8_ears_",
    "v8_nose_",
    "v8_mouth_",
    "v8_mouthclr_",
    "v8_mouthspeech_",
    "v8_beakspeech_",
    "v8_earlife_",
)

V8_NODE_NAMES = {
    "EarLeftSpeciesOffset",
    "EarRightSpeciesOffset",
    "NoseSpeciesOffset",
    "MouthSpeciesOffset",
}

LEGACY_HEAD_PREFIXES = (
    "boar_head_",
    "vulture_head_",
    "octopus_head_",
    "elephant_head_",
)


def insert_vm_prop(vm: ET.Element, prop_el: ET.Element) -> None:
    """Inserts a ViewModelProperty element immediately before the first ViewModelInstance."""
    inst = vm.find("ViewModelInstance")
    if inst is not None:
        vm.insert(list(vm).index(inst), prop_el)
    else:
        vm.append(prop_el)


def trace_inset_alpha_polygon(
    webp_path: Path,
    scale: float,
    offset_x: float = 0.0,
    offset_y: float = 0.0,
    num_rays: int = 28,
    inset_px: float = 3.0,
) -> list[list[float]]:
    im = Image.open(webp_path).convert("RGBA")
    w, h = im.size
    alpha = im.getchannel("A")
    px = alpha.load()

    sx = sy = cnt = 0.0
    for y in range(0, h, 2):
        for x in range(0, w, 2):
            if px[x, y] >= 120:
                sx += x
                sy += y
                cnt += 1.0
    if cnt < 1:
        return [[-40.0, -40.0], [40.0, -40.0], [40.0, 40.0], [-40.0, 40.0]]
    cx, cy = sx / cnt, sy / cnt
    max_r = math.hypot(w, h) * 0.55

    pts: list[list[float]] = []
    for i in range(num_rays):
        ang = (2.0 * math.pi * i) / num_rays
        dx, dy = math.cos(ang), math.sin(ang)
        farthest = 6.0
        r = max_r
        while r >= 4.0:
            ix = int(round(cx + dx * r))
            iy = int(round(cy + dy * r))
            if 0 <= ix < w and 0 <= iy < h and px[ix, iy] >= 120:
                farthest = max(4.0, r - inset_px)
                break
            r -= 2.0
        lx = (cx + dx * farthest - w / 2.0) * scale + offset_x
        ly = (cy + dy * farthest - h / 2.0) * scale + offset_y
        pts.append([round(lx, 2), round(ly, 2)])
    return pts


def build_dual_tint_shapes(
    base_name: str,
    poly: list[list[float]],
    base_bind_path: str,
    shade_bind_path: str,
    ids,
    base_opacity: float = 0.80,
    shade_opacity: float = 0.44,
) -> tuple[ET.Element, ET.Element]:
    def make_shape(suffix: str, blend: str, opacity: float, bind_path: str) -> ET.Element:
        shape = ET.Element(
            "Shape",
            {"blendModeValue": blend, "opacity": f"{opacity:.2f}", "name": f"{base_name}_{suffix}", "id": ids.next()},
        )
        pp = ET.SubElement(shape, "PointsPath", {"isClosed": "true", "isClockwise": "true", "name": "P0", "id": ids.next()})
        for px, py in poly:
            ET.SubElement(pp, "StraightVertex", {"x": f"{px:.2f}", "y": f"{py:.2f}", "id": ids.next()})
        fill = ET.SubElement(shape, "Fill", {"name": "Fill", "id": ids.next()})
        sc = ET.SubElement(fill, "SolidColor", {"colorValue": "00FFFFFF", "name": "C", "id": ids.next()})
        ET.SubElement(sc, "DataBindContext", {"sourcePathIds": bind_path, "propertyKey": "37", "id": ids.next()})
        return shape

    return (
        make_shape("BaseTint", "color", base_opacity, base_bind_path),
        make_shape("ShadeTint", "multiply", shade_opacity, shade_bind_path),
    )


def strip_v8_blocks(root: ET.Element, candidate_ab: ET.Element, find_by_name, find_parent) -> None:
    for child in list(root):
        nm = child.get("name", "")
        if child.tag == "DataEnumCustom" and nm in V8_ENUM_NAMES:
            root.remove(child)
        elif child.tag == "ImageAsset" and (nm.startswith("v8_") or nm.startswith(LEGACY_HEAD_PREFIXES)):
            root.remove(child)

    hk = find_by_name(root, "DataEnumCustom", "HeadKind")
    for v in list(hk.findall("DataEnumValue")):
        if v.get("key") in V8_EXTRA_HEADS:
            hk.remove(v)

    cand_vm = find_by_name(root, "ViewModel", "CandidateVM")
    stripped_ids: set[str] = set()
    for ch in list(cand_vm):
        if ch.get("name") in V8_PROP_NAMES and ch.tag.startswith("ViewModelProperty"):
            if ch.get("id"):
                stripped_ids.add(ch.get("id"))  # type: ignore[arg-type]
            cand_vm.remove(ch)
    for inst in cand_vm.findall("ViewModelInstance"):
        for ch in list(inst):
            if ch.get("viewModelPropertyId") in stripped_ids:
                inst.remove(ch)

    v8_removed_node_ids: set[str] = set()
    for node in [el for el in candidate_ab.iter("Node") if el.get("name") in V8_NODE_NAMES]:
        for sub in node.iter():
            if sub.get("id"):
                v8_removed_node_ids.add(sub.get("id"))  # type: ignore[arg-type]
        find_parent(candidate_ab, node).remove(node)

    hss = find_by_name(candidate_ab, "Solo", "HeadSpeciesSolo")
    for ch in list(hss):
        if ch.get("name") in ("HeadSpecies_human", "HeadSpecies_equine"):
            hss.remove(ch)

    legacy_expr_ids = {
        el.get("id")
        for el in hss.iter("Solo")
        if el.get("name", "").startswith("HeadExprSolo_") and el.get("id")
    }
    purge_obj_ids = legacy_expr_ids | v8_removed_node_ids

    sm = find_by_name(candidate_ab, "StateMachine", "CandidateSM")
    extra_head_anim_ids = {
        a.get("id")
        for a in candidate_ab.findall("LinearAnimation")
        if a.get("name") in ("head_human", "head_equine") and a.get("id")
    }
    for layer in list(sm):
        if layer.tag != "StateMachineLayer":
            continue
        if layer.get("name") in V8_LAYER_NAMES:
            sm.remove(layer)
            continue
        if layer.get("name") == "HeadLayer":
            rem_st_ids: set[str] = set()
            for st in list(layer.findall("AnimationState")):
                if st.get("animationId") in extra_head_anim_ids:
                    if st.get("id"):
                        rem_st_ids.add(st.get("id"))  # type: ignore[arg-type]
                    layer.remove(st)
            if rem_st_ids:
                for st in list(layer):
                    for tr in list(st.findall("StateTransition")):
                        if tr.get("stateToId") in rem_st_ids:
                            st.remove(tr)

    for anim in list(candidate_ab):
        if anim.tag != "LinearAnimation":
            continue
        nm = anim.get("name", "")
        if nm.startswith(V8_ANIM_PREFIXES) or nm in ("head_human", "head_equine"):
            candidate_ab.remove(anim)
            continue
        if purge_obj_ids:
            for ko in list(anim.findall("KeyedObject")):
                if ko.get("objectId") in purge_obj_ids:
                    anim.remove(ko)


def upgrade_looney_eyes_for_v8(
    root: ET.Element,
    eyes_ab: ET.Element,
    face_vm: ET.Element,
    face_inst: ET.Element,
    eyes_enum_id: str,
    eyes_enum_val_ids: dict[str, str],
    eye_asset_ids: dict[str, str],
    ids,
    make_transition,
    make_vm_cond,
    add_double_track,
) -> str:
    fvm_id = face_vm.get("id")
    assert fvm_id
    p_eye_style = ET.Element(
        "ViewModelPropertyEnumCustom",
        {"componentProps": "1", "enumId": eyes_enum_id, "name": "eyeStyle", "id": ids.next()},
    )
    insert_vm_prop(face_vm, p_eye_style)
    eye_style_prop_id = p_eye_style.get("id")
    assert eye_style_prop_id
    ET.SubElement(
        face_inst,
        "ViewModelInstanceEnum",
        {"propertyValue": eyes_enum_val_ids["fleischer_pie"], "viewModelPropertyId": eye_style_prop_id, "id": ids.next()},
    )

    gx_conv = [el for el in root.findall("DataConverterRangeMapper") if el.get("name") == "GazeXToPixels"][0].get("id")
    gy_conv = [el for el in root.findall("DataConverterRangeMapper") if el.get("name") == "GazeYToPixels"][0].get("id")
    gx_prop = [el for el in face_vm.findall("ViewModelPropertyNumber") if el.get("name") == "gazeX"][0].get("id")
    gy_prop = [el for el in face_vm.findall("ViewModelPropertyNumber") if el.get("name") == "gazeY"][0].get("id")
    assert gx_conv and gy_conv and gx_prop and gy_prop

    w = float(eyes_ab.get("width", "240"))
    h = float(eyes_ab.get("height", "140"))
    cx, cy = w / 2.0, h / 2.0

    style_root = ET.Element(
        "Node",
        {"x": f"{cx:.1f}", "y": f"{cy:.1f}", "scaleX": "1.0", "scaleY": "1.0", "rotation": "0.0", "name": "V8EyesPoseRoot", "id": ids.next()},
    )
    style_root_id = style_root.get("id")
    assert style_root_id

    gaze_node = ET.SubElement(style_root, "Node", {"x": "0.0", "y": "0.0", "name": "V8EyesGazeShift", "id": ids.next()})
    ET.SubElement(gaze_node, "DataBindContext", {"sourcePathIds": f"{fvm_id}-{gx_prop}", "propertyKey": "13", "converterId": gx_conv, "id": ids.next()})
    ET.SubElement(gaze_node, "DataBindContext", {"sourcePathIds": f"{fvm_id}-{gy_prop}", "propertyKey": "14", "converterId": gy_conv, "id": ids.next()})

    eyes_solo_id = ids.next()
    eyes_solo = ET.SubElement(gaze_node, "Solo", {"activeComponentId": "", "name": "V8EyesStyleSolo", "id": eyes_solo_id})

    style_node_ids: dict[str, str] = {}
    for ey_id, _, sx, sy in V8_EYES:
        enode = ET.SubElement(eyes_solo, "Node", {"name": f"V8EyeStyle_{ey_id}", "id": ids.next()})
        style_node_ids[ey_id] = enode.get("id")  # type: ignore[assignment]
        ET.SubElement(
            enode,
            "Image",
            {"x": "0.0", "y": "0.0", "scaleX": f"{sx:.3f}", "scaleY": f"{sy:.3f}", "assetId": eye_asset_ids[ey_id], "name": f"V8EyeImg_{ey_id}", "id": ids.next()},
        )
    eyes_solo.set("activeComponentId", style_node_ids["fleischer_pie"])

    # Place style_root AFTER BlinkRoot and vector star/tear FX so blink lids & golden stars draw cleanly ON TOP!
    insert_idx = len(list(eyes_ab))
    for i, ch in enumerate(list(eyes_ab)):
        if ch.tag in ("LinearAnimation", "StateMachine"):
            insert_idx = i
            break
    eyes_ab.insert(insert_idx, style_root)

    # Collapse legacy flat-vector white sclera overlays so authentic 1920s hand-inked eyes lead every pose!
    for legacy_node_name in ("EyesSmug", "EyesShocked", "EyesDeadlock"):
        for nd in eyes_ab.iter("Node"):
            if nd.get("name") == legacy_node_name:
                nd.set("scaleX", "0.001")
                nd.set("scaleY", "0.001")

    for anim in eyes_ab.findall("LinearAnimation"):
        anm = anim.get("name", "")
        if anm == "eyes_idle":
            add_double_track(anim, style_root_id, 16, [(0, 1.0, "hold", None)], ids)
            add_double_track(anim, style_root_id, 17, [(0, 1.0, "hold", None)], ids)
            add_double_track(anim, style_root_id, 15, [(0, 0.0, "hold", None)], ids)
        elif anm == "eyes_smug":
            add_double_track(anim, style_root_id, 16, [(0, 1.03, "cubic", (0.4, 0, 0.6, 1)), (36, 1.00, "linear", None)], ids)
            add_double_track(anim, style_root_id, 17, [(0, 0.86, "cubic", (0.4, 0, 0.6, 1)), (36, 0.89, "linear", None)], ids)
            add_double_track(anim, style_root_id, 15, [(0, -0.055, "cubic", (0.4, 0, 0.6, 1)), (36, -0.035, "linear", None)], ids)
        elif anm == "eyes_shocked":
            add_double_track(
                anim, style_root_id, 16,
                [(0, 1.24, "cubic", (0.2, 0.9, 0.3, 1)), (10, 1.16, "cubic", (0.4, 0, 0.6, 1)), (24, 1.24, "linear", None)],
                ids,
            )
            add_double_track(
                anim, style_root_id, 17,
                [(0, 1.32, "cubic", (0.2, 0.9, 0.3, 1)), (10, 1.20, "cubic", (0.4, 0, 0.6, 1)), (24, 1.32, "linear", None)],
                ids,
            )
            add_double_track(anim, style_root_id, 15, [(0, -0.04, "linear", None), (12, 0.04, "linear", None), (24, -0.04, "linear", None)], ids)
        elif anm == "eyes_deadlock":
            add_double_track(anim, style_root_id, 16, [(0, 1.06, "linear", None), (12, 1.09, "linear", None), (24, 1.06, "linear", None)], ids)
            add_double_track(anim, style_root_id, 17, [(0, 0.82, "linear", None), (12, 0.78, "linear", None), (24, 0.82, "linear", None)], ids)
            add_double_track(anim, style_root_id, 15, [(0, 0.045, "linear", None), (12, 0.025, "linear", None), (24, 0.045, "linear", None)], ids)
        elif anm == "eyes_victorious":
            add_double_track(anim, style_root_id, 16, [(0, 1.08, "cubic", (0.4, 0, 0.6, 1)), (18, 1.02, "cubic", (0.4, 0, 0.6, 1)), (36, 1.08, "linear", None)], ids)
            add_double_track(anim, style_root_id, 17, [(0, 1.10, "cubic", (0.4, 0, 0.6, 1)), (18, 1.00, "cubic", (0.4, 0, 0.6, 1)), (36, 1.10, "linear", None)], ids)
            add_double_track(anim, style_root_id, 15, [(0, -0.03, "cubic", (0.4, 0, 0.6, 1)), (18, 0.03, "cubic", (0.4, 0, 0.6, 1)), (36, -0.03, "linear", None)], ids)
        elif anm == "eyes_defeated":
            add_double_track(anim, style_root_id, 16, [(0, 0.96, "hold", None)], ids)
            add_double_track(anim, style_root_id, 17, [(0, 0.82, "cubic", (0.4, 0, 0.6, 1)), (30, 0.78, "cubic", (0.4, 0, 0.6, 1)), (60, 0.82, "linear", None)], ids)
            add_double_track(anim, style_root_id, 15, [(0, 0.055, "hold", None)], ids)

    eyes_sm = eyes_ab.find("StateMachine")
    assert eyes_sm is not None
    layer = ET.SubElement(eyes_sm, "StateMachineLayer", {"name": "V8EyesStyleLayer", "id": ids.next()})
    entry = ET.SubElement(layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    any_st = ET.SubElement(layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(layer, "ExitState", {"x": "960", "y": "-180", "id": ids.next()})

    first_st_id = None
    for idx, (ey_id, _, _, _) in enumerate(V8_EYES):
        anim = ET.SubElement(
            eyes_ab,
            "LinearAnimation",
            {"fps": "60", "duration": "6", "speed": "1", "loopValue": "oneShot", "name": f"v8_eye_style_{ey_id}", "id": ids.next()},
        )
        ko = ET.SubElement(anim, "KeyedObject", {"objectId": eyes_solo_id, "id": ids.next()})
        kp = ET.SubElement(ko, "KeyedProperty", {"propertyKey": "296", "id": ids.next()})
        ET.SubElement(kp, "KeyFrameId", {"value": style_node_ids[ey_id], "frame": "0", "interpolationType": "hold", "id": ids.next()})
        st = ET.SubElement(layer, "AnimationState", {"x": str(200 + idx * 180), "y": "0", "animationId": anim.get("id"), "id": ids.next()})
        if first_st_id is None:
            first_st_id = st.get("id")
        tr = make_transition(any_st, st.get("id"), ids, duration=0)
        make_vm_cond(tr, f"{fvm_id}-{eye_style_prop_id}", ids, enum_val_id=eyes_enum_val_ids[ey_id])
    assert first_st_id
    make_transition(entry, first_st_id, ids, duration=0)
    return eye_style_prop_id


def apply_v8_modular_head(
    root: ET.Element,
    candidate_ab: ET.Element,
    eyes_ab: ET.Element,
    face_vm: ET.Element,
    face_inst: ET.Element,
    cand_vm: ET.Element,
    cand_default_inst: ET.Element,
    pose_value_ids: dict[str, str],
    cand_pose_prop: str,
    cand_rm_prop: str,
    ids,
    find_by_name,
    find_parent,
    make_transition,
    make_vm_cond,
    add_double_track,
) -> None:
    cand_vm_id = cand_vm.get("id")
    assert cand_vm_id

    # 1. Register all v8 modular ImageAssets
    asset_ids: dict[str, str] = {}

    def register_asset(name: str, rel_file: str) -> str:
        aid = ids.next()
        el = ET.Element("ImageAsset", {"file": rel_file, "name": name, "id": aid})
        insert_pos = 0
        for i, ch in enumerate(list(root)):
            if ch.tag == "ImageAsset":
                insert_pos = i + 1
        root.insert(insert_pos, el)
        asset_ids[name] = aid
        return aid

    for did, dcfg in V8_DOMES.items():
        register_asset(f"v8_dome_{did}", f"assets/{dcfg['file']}")
    for eid, _, _, _, _, _, _ in V8_EARS:
        register_asset(f"v8_earL_{eid}", f"assets/v8_earL_{eid}.webp")
        register_asset(f"v8_earR_{eid}", f"assets/v8_earR_{eid}.webp")
    eye_asset_ids: dict[str, str] = {}
    for ey_id, _, _, _ in V8_EYES:
        eye_asset_ids[ey_id] = register_asset(f"v8_eyes_{ey_id}", f"assets/v8_eyes_{ey_id}.webp")
    for nid, _, _, _, _ in V8_NOSES:
        register_asset(f"v8_nose_{nid}", f"assets/v8_nose_{nid}.webp")
    register_asset("v8_nose_vulture_beak_open", "assets/v8_nose_vulture_beak_open.webp")
    for mid, _, _, _, _ in V8_MOUTHS:
        register_asset(f"v8_mouth_{mid}", f"assets/v8_mouth_{mid}.webp")
    register_asset("v8_mouth_open_shout", "assets/v8_mouth_open_shout.webp")

    # 2. Extend HeadKind and create v8 Enums
    head_enum = find_by_name(root, "DataEnumCustom", "HeadKind")
    head_enum_val_ids: dict[str, str] = {
        v.get("key"): v.get("id")
        for v in head_enum.findall("DataEnumValue")
        if v.get("key") and v.get("id")
    }
    for extra_head in V8_EXTRA_HEADS:
        ev = ET.SubElement(head_enum, "DataEnumValue", {"key": extra_head, "value": extra_head, "id": ids.next()})
        head_enum_val_ids[extra_head] = ev.get("id")  # type: ignore[assignment]

    def create_enum(name: str, keys: list[str]) -> tuple[str, dict[str, str]]:
        en = ET.SubElement(root, "DataEnumCustom", {"name": name, "id": ids.next()})
        vals: dict[str, str] = {}
        for k in keys:
            v = ET.SubElement(en, "DataEnumValue", {"key": k, "value": k, "id": ids.next()})
            vals[k] = v.get("id")  # type: ignore[assignment]
        return en.get("id"), vals  # type: ignore[return-value]

    ears_enum_id, ears_vals = create_enum("EarsKind", [e[0] for e in V8_EARS])
    eyes_enum_id, eyes_vals = create_enum("EyesKind", [e[0] for e in V8_EYES])
    nose_enum_id, nose_vals = create_enum("NoseKind", [n[0] for n in V8_NOSES])
    mouth_enum_id, mouth_vals = create_enum("MouthKind", [m[0] for m in V8_MOUTHS])
    nose_prof_enum_id, nose_prof_vals = create_enum("NoseProfileKind", ["independent", "full_beak"])

    # 3. Add CandidateVM properties strictly before ViewModelInstance
    def add_enum_prop(name: str, enum_id: str, default_val_id: str) -> str:
        p = ET.Element("ViewModelPropertyEnumCustom", {"enumId": enum_id, "name": name, "id": ids.next()})
        insert_vm_prop(cand_vm, p)
        pid = p.get("id")
        assert pid
        ET.SubElement(cand_default_inst, "ViewModelInstanceEnum", {"propertyValue": default_val_id, "viewModelPropertyId": pid, "id": ids.next()})
        return pid

    def add_color_prop(name: str) -> str:
        p = ET.Element("ViewModelPropertyColor", {"name": name, "id": ids.next()})
        insert_vm_prop(cand_vm, p)
        pid = p.get("id")
        assert pid
        ET.SubElement(cand_default_inst, "ViewModelInstanceColor", {"propertyValue": "00FFFFFF", "viewModelPropertyId": pid, "id": ids.next()})
        return pid

    ears_prop_id = add_enum_prop("ears", ears_enum_id, ears_vals["boar_ears"])
    _eyes_prop_id = add_enum_prop("eyes", eyes_enum_id, eyes_vals["tammany_schemer"])
    nose_prop_id = add_enum_prop("nose", nose_enum_id, nose_vals["boar_snout"])
    mouth_prop_id = add_enum_prop("mouth", mouth_enum_id, mouth_vals["boar_tusks"])
    nose_prof_prop_id = add_enum_prop("noseProfile", nose_prof_enum_id, nose_prof_vals["independent"])

    head_tint_prop_id = find_by_name(cand_vm, "ViewModelPropertyColor", "headTint").get("id")
    assert head_tint_prop_id
    head_shade_prop_id = add_color_prop("headShadeTint")
    ears_tint_prop_id = add_color_prop("earsTint")
    ears_shade_prop_id = add_color_prop("earsShadeTint")
    nose_tint_prop_id = add_color_prop("noseTint")
    nose_shade_prop_id = add_color_prop("noseShadeTint")
    mouth_tint_prop_id = add_color_prop("mouthTint")
    mouth_shade_prop_id = add_color_prop("mouthShadeTint")

    # 4. Upgrade LooneyEyesComponent
    upgrade_looney_eyes_for_v8(
        root, eyes_ab, face_vm, face_inst, eyes_enum_id, eyes_vals, eye_asset_ids,
        ids, make_transition, make_vm_cond, add_double_track,
    )

    # 5. Replace HeadSpeciesSolo children with 6 clean faceless Head Domes
    head_breath = find_by_name(candidate_ab, "Node", "HeadBreath")
    hss = find_by_name(head_breath, "Solo", "HeadSpeciesSolo")
    hss_id = hss.get("id")
    assert hss_id
    existing_dome_ids = {
        ch.get("name").replace("HeadSpecies_", ""): ch.get("id")
        for ch in list(hss)
        if ch.get("name", "").startswith("HeadSpecies_") and ch.get("id")
    }
    for ch in list(hss):
        hss.remove(ch)

    dome_node_ids: dict[str, str] = {}
    for did, dcfg in V8_DOMES.items():
        nid = existing_dome_ids.get(did) or ids.next()
        dome_node_ids[did] = nid
        dn = ET.SubElement(hss, "Node", {"name": f"HeadSpecies_{did}", "id": nid})
        poly = trace_inset_alpha_polygon(
            V8_ASSETS_DIR / dcfg["file"], dcfg["imgScale"], dcfg["imgX"], dcfg["imgY"], num_rays=30, inset_px=4.0
        )
        base_s, shade_s = build_dual_tint_shapes(
            f"V8DomeTint_{did}",
            poly,
            f"{cand_vm_id}-{head_tint_prop_id}",
            f"{cand_vm_id}-{head_shade_prop_id}",
            ids,
            base_opacity=0.80,
            shade_opacity=0.42,
        )
        dn.append(shade_s)
        dn.append(base_s)
        ET.SubElement(
            dn,
            "Image",
            {
                "x": f"{dcfg['imgX']:.1f}",
                "y": f"{dcfg['imgY']:.1f}",
                "scaleX": f"{dcfg['imgScale']:.3f}",
                "scaleY": f"{dcfg['imgScale']:.3f}",
                "assetId": asset_ids[f"v8_dome_{did}"],
                "name": f"V8DomeImg_{did}",
                "id": ids.next(),
            },
        )
    hss.set("activeComponentId", dome_node_ids["boar"])

    # 6. Mount Nose, Mouth, and L/R Ears inside HeadBreath
    boar_cfg = V8_DOMES["boar"]

    nose_off = ET.Element(
        "Node",
        {
            "x": f"{boar_cfg['nose'][0]:.2f}",
            "y": f"{boar_cfg['nose'][1]:.2f}",
            "scaleX": f"{boar_cfg['nose'][2]:.3f}",
            "scaleY": f"{boar_cfg['nose'][3]:.3f}",
            "name": "NoseSpeciesOffset",
            "id": ids.next(),
        },
    )
    nose_off_id = nose_off.get("id")
    assert nose_off_id
    nose_solo_id = ids.next()
    nose_solo = ET.SubElement(nose_off, "Solo", {"activeComponentId": "", "name": "V8NoseSolo", "id": nose_solo_id})
    nose_node_ids: dict[str, str] = {}
    beak_closed_node_id = ""
    beak_open_node_id = ""
    for nid, _, nsc, nx, ny in V8_NOSES:
        nn = ET.SubElement(nose_solo, "Node", {"name": f"V8Nose_{nid}", "id": ids.next()})
        nose_node_ids[nid] = nn.get("id")  # type: ignore[assignment]
        if nid == "vulture_beak":
            b_closed = ET.SubElement(nn, "Node", {"opacity": "1.0", "name": "V8BeakClosed", "id": ids.next()})
            beak_closed_node_id = b_closed.get("id")  # type: ignore[assignment]
            poly_c = trace_inset_alpha_polygon(V8_ASSETS_DIR / "v8_nose_vulture_beak.webp", nsc, nx, ny, num_rays=26, inset_px=3.0)
            bc_b, bc_s = build_dual_tint_shapes("V8NoseTint_beak_c", poly_c, f"{cand_vm_id}-{nose_tint_prop_id}", f"{cand_vm_id}-{nose_shade_prop_id}", ids)
            b_closed.append(bc_s)
            b_closed.append(bc_b)
            ET.SubElement(b_closed, "Image", {"x": f"{nx:.1f}", "y": f"{ny:.1f}", "scaleX": f"{nsc:.3f}", "scaleY": f"{nsc:.3f}", "assetId": asset_ids["v8_nose_vulture_beak"], "name": "V8BeakClosedImg", "id": ids.next()})

            b_open = ET.SubElement(nn, "Node", {"opacity": "0.0", "name": "V8BeakOpen", "id": ids.next()})
            beak_open_node_id = b_open.get("id")  # type: ignore[assignment]
            osc = nsc * 1.04
            poly_o = trace_inset_alpha_polygon(V8_ASSETS_DIR / "v8_nose_vulture_beak_open.webp", osc, nx - 2.0, ny + 4.0, num_rays=28, inset_px=3.0)
            bo_b, bo_s = build_dual_tint_shapes("V8NoseTint_beak_o", poly_o, f"{cand_vm_id}-{nose_tint_prop_id}", f"{cand_vm_id}-{nose_shade_prop_id}", ids)
            b_open.append(bo_s)
            b_open.append(bo_b)
            ET.SubElement(b_open, "Image", {"x": f"{nx - 2.0:.1f}", "y": f"{ny + 4.0:.1f}", "scaleX": f"{osc:.3f}", "scaleY": f"{osc:.3f}", "assetId": asset_ids["v8_nose_vulture_beak_open"], "name": "V8BeakOpenImg", "id": ids.next()})
        else:
            poly = trace_inset_alpha_polygon(V8_ASSETS_DIR / f"v8_nose_{nid}.webp", nsc, nx, ny, num_rays=26, inset_px=3.0)
            nb, ns = build_dual_tint_shapes(f"V8NoseTint_{nid}", poly, f"{cand_vm_id}-{nose_tint_prop_id}", f"{cand_vm_id}-{nose_shade_prop_id}", ids)
            nn.append(ns)
            nn.append(nb)
            ET.SubElement(nn, "Image", {"x": f"{nx:.1f}", "y": f"{ny:.1f}", "scaleX": f"{nsc:.3f}", "scaleY": f"{nsc:.3f}", "assetId": asset_ids[f"v8_nose_{nid}"], "name": f"V8NoseImg_{nid}", "id": ids.next()})
    nose_solo.set("activeComponentId", nose_node_ids["boar_snout"])

    face_off_node = find_by_name(head_breath, "Node", "FaceSpeciesOffset")
    head_breath.insert(list(head_breath).index(face_off_node), nose_off)

    mouth_off = ET.Element(
        "Node",
        {
            "x": f"{boar_cfg['mouth'][0]:.2f}",
            "y": f"{boar_cfg['mouth'][1]:.2f}",
            "scaleX": f"{boar_cfg['mouth'][2]:.3f}",
            "scaleY": f"{boar_cfg['mouth'][3]:.3f}",
            "name": "MouthSpeciesOffset",
            "id": ids.next(),
        },
    )
    mouth_off_id = mouth_off.get("id")
    assert mouth_off_id
    mouth_clr = ET.SubElement(mouth_off, "Node", {"opacity": "1.0", "name": "V8MouthClearance", "id": ids.next()})
    mouth_clr_id = mouth_clr.get("id")
    assert mouth_clr_id
    mouth_jaw = ET.SubElement(mouth_clr, "Node", {"scaleX": "1.0", "scaleY": "1.0", "name": "V8MouthJawPivot", "id": ids.next()})
    mouth_jaw_id = mouth_jaw.get("id")
    assert mouth_jaw_id

    mouth_shout_node = ET.SubElement(mouth_jaw, "Node", {"opacity": "0.0", "name": "V8MouthOpenShout", "id": ids.next()})
    mouth_shout_id = mouth_shout_node.get("id")
    assert mouth_shout_id
    shout_sc = 0.39
    poly_sh = trace_inset_alpha_polygon(V8_ASSETS_DIR / "v8_mouth_open_shout.webp", shout_sc, 0.0, 4.0, num_rays=24, inset_px=3.0)
    sh_b, sh_s = build_dual_tint_shapes("V8MouthTint_shout", poly_sh, f"{cand_vm_id}-{mouth_tint_prop_id}", f"{cand_vm_id}-{mouth_shade_prop_id}", ids, base_opacity=0.68, shade_opacity=0.35)
    mouth_shout_node.append(sh_s)
    mouth_shout_node.append(sh_b)
    ET.SubElement(mouth_shout_node, "Image", {"x": "0.0", "y": "4.0", "scaleX": f"{shout_sc:.3f}", "scaleY": f"{shout_sc:.3f}", "assetId": asset_ids["v8_mouth_open_shout"], "name": "V8MouthShoutImg", "id": ids.next()})

    mouth_rest_wrap = ET.SubElement(mouth_jaw, "Node", {"opacity": "1.0", "name": "V8MouthRestWrap", "id": ids.next()})
    mouth_rest_wrap_id = mouth_rest_wrap.get("id")
    assert mouth_rest_wrap_id
    mouth_solo_id = ids.next()
    mouth_solo = ET.SubElement(mouth_rest_wrap, "Solo", {"activeComponentId": "", "name": "V8MouthSolo", "id": mouth_solo_id})
    mouth_node_ids: dict[str, str] = {}
    for mid, _, msc, mx, my in V8_MOUTHS:
        mn = ET.SubElement(mouth_solo, "Node", {"name": f"V8Mouth_{mid}", "id": ids.next()})
        mouth_node_ids[mid] = mn.get("id")  # type: ignore[assignment]
        poly = trace_inset_alpha_polygon(V8_ASSETS_DIR / f"v8_mouth_{mid}.webp", msc, mx, my, num_rays=24, inset_px=3.0)
        mb, ms = build_dual_tint_shapes(f"V8MouthTint_{mid}", poly, f"{cand_vm_id}-{mouth_tint_prop_id}", f"{cand_vm_id}-{mouth_shade_prop_id}", ids, base_opacity=0.70, shade_opacity=0.36)
        mn.append(ms)
        mn.append(mb)
        ET.SubElement(mn, "Image", {"x": f"{mx:.1f}", "y": f"{my:.1f}", "scaleX": f"{msc:.3f}", "scaleY": f"{msc:.3f}", "assetId": asset_ids[f"v8_mouth_{mid}"], "name": f"V8MouthImg_{mid}", "id": ids.next()})
    mouth_solo.set("activeComponentId", mouth_node_ids["boar_tusks"])

    head_breath.insert(list(head_breath).index(hss), mouth_off)

    def build_ear_socket(side: str, key: str) -> tuple[str, str, str, dict[str, str]]:
        ex, ey, esx, esy = boar_cfg[key]
        off = ET.Element(
            "Node",
            {"x": f"{ex:.2f}", "y": f"{ey:.2f}", "scaleX": f"{esx:.3f}", "scaleY": f"{esy:.3f}", "name": f"Ear{side}SpeciesOffset", "id": ids.next()},
        )
        off_id = off.get("id")
        assert off_id
        piv = ET.SubElement(off, "Node", {"rotation": "0.0", "name": f"V8Ear{side}Pivot", "id": ids.next()})
        piv_id = piv.get("id")
        assert piv_id
        solo_id = ids.next()
        solo = ET.SubElement(piv, "Solo", {"activeComponentId": "", "name": f"V8Ear{side}Solo", "id": solo_id})
        node_ids: dict[str, str] = {}
        side_ch = "L" if side == "Left" else "R"
        for eid, _, scL, scR, local_y, rot_l, rot_r in V8_EARS:
            sc = scL if side_ch == "L" else scR
            rot = rot_l if side_ch == "L" else rot_r
            en = ET.SubElement(
                solo,
                "Node",
                {"y": f"{local_y:.1f}", "rotation": f"{rot:.3f}", "name": f"V8Ear{side_ch}_{eid}", "id": ids.next()},
            )
            node_ids[eid] = en.get("id")  # type: ignore[assignment]
            poly = trace_inset_alpha_polygon(V8_ASSETS_DIR / f"v8_ear{side_ch}_{eid}.webp", sc, 0.0, 0.0, num_rays=24, inset_px=3.0)
            eb, es = build_dual_tint_shapes(f"V8EarTint{side_ch}_{eid}", poly, f"{cand_vm_id}-{ears_tint_prop_id}", f"{cand_vm_id}-{ears_shade_prop_id}", ids)
            en.append(es)
            en.append(eb)
            ET.SubElement(en, "Image", {"x": "0.0", "y": "0.0", "scaleX": f"{sc:.3f}", "scaleY": f"{sc:.3f}", "assetId": asset_ids[f"v8_ear{side_ch}_{eid}"], "name": f"V8EarImg{side_ch}_{eid}", "id": ids.next()})
        solo.set("activeComponentId", node_ids["boar_ears"])
        head_breath.insert(list(head_breath).index(hss) + 1, off)
        return off_id, piv_id, solo_id, node_ids

    ear_l_off_id, ear_l_piv_id, ear_l_solo_id, ear_l_nodes = build_ear_socket("Left", "earL")
    ear_r_off_id, ear_r_piv_id, ear_r_solo_id, ear_r_nodes = build_ear_socket("Right", "earR")

    # 7. Write per-head-dome offsets for all 6 head animations + wire Human & Equine into HeadLayer & SpeciesIdleLayer
    hat_species_id = find_by_name(head_breath, "Node", "HatSpeciesOffset").get("id")
    glasses_species_id = find_by_name(head_breath, "Node", "GlassesSpeciesOffset").get("id")
    hair_front_id = find_by_name(head_breath, "Node", "HairFrontSpeciesOffset").get("id")
    hair_back_id = find_by_name(head_breath, "Node", "HairBackSpeciesOffset").get("id")
    face_off_id = face_off_node.get("id")
    fx_off_id = find_by_name(head_breath, "Node", "FXSpeciesOffset").get("id")
    assert hat_species_id and glasses_species_id and hair_front_id and hair_back_id and face_off_id and fx_off_id

    all_offset_ids = {
        hat_species_id, glasses_species_id, hair_front_id, hair_back_id,
        face_off_id, fx_off_id, nose_off_id, mouth_off_id, ear_l_off_id, ear_r_off_id,
    }

    def write_head_anim_offsets(anim: ET.Element, did: str) -> None:
        cfg = V8_DOMES[did]
        for ko in list(anim.findall("KeyedObject")):
            if ko.get("objectId") in all_offset_ids or ko.get("objectId") == hss_id:
                anim.remove(ko)
        ko_solo = ET.SubElement(anim, "KeyedObject", {"objectId": hss_id, "id": ids.next()})
        kp_solo = ET.SubElement(ko_solo, "KeyedProperty", {"propertyKey": "296", "id": ids.next()})
        ET.SubElement(kp_solo, "KeyFrameId", {"value": dome_node_ids[did], "frame": "0", "interpolationType": "hold", "id": ids.next()})

        socket_map = [
            (face_off_id, cfg["face"]),
            (nose_off_id, cfg["nose"]),
            (mouth_off_id, cfg["mouth"]),
            (ear_l_off_id, cfg["earL"]),
            (ear_r_off_id, cfg["earR"]),
            (hat_species_id, cfg["hat"]),
            (glasses_species_id, cfg["glasses"]),
            (hair_front_id, cfg["hairFront"]),
            (hair_back_id, cfg["hairBack"]),
            (fx_off_id, cfg["fx"]),
        ]
        for obj_id, (ox, oy, osx, osy) in socket_map:
            add_double_track(anim, obj_id, 13, [(0, ox, "hold", None)], ids)
            add_double_track(anim, obj_id, 14, [(0, oy, "hold", None)], ids)
            add_double_track(anim, obj_id, 16, [(0, osx, "hold", None)], ids)
            add_double_track(anim, obj_id, 17, [(0, osy, "hold", None)], ids)

    for did in ("boar", "vulture", "octopus", "elephant"):
        ha = find_by_name(candidate_ab, "LinearAnimation", f"head_{did}")
        write_head_anim_offsets(ha, did)

    sm = find_by_name(candidate_ab, "StateMachine", "CandidateSM")
    head_layer = find_by_name(sm, "StateMachineLayer", "HeadLayer")
    head_any = head_layer.find("AnyState")
    assert head_any is not None
    head_prop_id = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", "head").get("id")
    assert head_prop_id

    for idx, did in enumerate(V8_EXTRA_HEADS):
        ha = ET.SubElement(
            candidate_ab,
            "LinearAnimation",
            {"fps": "60", "duration": "6", "speed": "1", "loopValue": "oneShot", "name": f"head_{did}", "id": ids.next()},
        )
        write_head_anim_offsets(ha, did)
        st = ET.SubElement(head_layer, "AnimationState", {"x": str(1080 + idx * 220), "y": "0", "animationId": ha.get("id"), "id": ids.next()})
        tr = make_transition(head_any, st.get("id"), ids, duration=0)
        make_vm_cond(tr, f"{cand_vm_id}-{head_prop_id}", ids, enum_val_id=head_enum_val_ids[did])

    # Wire Human & Equine into SpeciesIdleLayer too (borrowing boar/vulture stately idle micro-life!)
    sp_layer = find_by_name(sm, "StateMachineLayer", "SpeciesIdleLayer")
    sp_any = sp_layer.find("AnyState")
    sp_boar_anim_id = find_by_name(candidate_ab, "LinearAnimation", "species_idle_boar").get("id")
    sp_vult_anim_id = find_by_name(candidate_ab, "LinearAnimation", "species_idle_vulture").get("id")
    if sp_any is not None and sp_boar_anim_id and sp_vult_anim_id:
        for st in sp_layer.findall("AnimationState"):
            if st.get("animationId") == sp_boar_anim_id:
                tr_h = make_transition(sp_any, st.get("id"), ids, duration=160)
                make_vm_cond(tr_h, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["idle"])
                make_vm_cond(tr_h, f"{cand_vm_id}-{head_prop_id}", ids, enum_val_id=head_enum_val_ids["human"])
                make_vm_cond(tr_h, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
            elif st.get("animationId") == sp_vult_anim_id:
                tr_e = make_transition(sp_any, st.get("id"), ids, duration=160)
                make_vm_cond(tr_e, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["idle"])
                make_vm_cond(tr_e, f"{cand_vm_id}-{head_prop_id}", ids, enum_val_id=head_enum_val_ids["equine"])
                make_vm_cond(tr_e, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    # 8. Build Disjoint State Machine Layers
    def build_solo_layer(
        layer_name: str,
        anim_prefix: str,
        prop_id: str,
        enum_vals: dict[str, str],
        solo_pairs: list[tuple[str, dict[str, str]]],
        keys: list[str],
    ) -> None:
        layer = ET.SubElement(sm, "StateMachineLayer", {"name": layer_name, "id": ids.next()})
        entry = ET.SubElement(layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
        any_st = ET.SubElement(layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
        ET.SubElement(layer, "ExitState", {"x": "1400", "y": "-180", "id": ids.next()})
        first_st = None
        for idx, k in enumerate(keys):
            anim = ET.SubElement(
                candidate_ab,
                "LinearAnimation",
                {"fps": "60", "duration": "6", "speed": "1", "loopValue": "oneShot", "name": f"{anim_prefix}{k}", "id": ids.next()},
            )
            for solo_id, node_map in solo_pairs:
                ko = ET.SubElement(anim, "KeyedObject", {"objectId": solo_id, "id": ids.next()})
                kp = ET.SubElement(ko, "KeyedProperty", {"propertyKey": "296", "id": ids.next()})
                ET.SubElement(kp, "KeyFrameId", {"value": node_map[k], "frame": "0", "interpolationType": "hold", "id": ids.next()})
            st = ET.SubElement(layer, "AnimationState", {"x": str(200 + idx * 170), "y": "0", "animationId": anim.get("id"), "id": ids.next()})
            if first_st is None:
                first_st = st.get("id")
            tr = make_transition(any_st, st.get("id"), ids, duration=0)
            make_vm_cond(tr, f"{cand_vm_id}-{prop_id}", ids, enum_val_id=enum_vals[k])
        assert first_st
        make_transition(entry, first_st, ids, duration=0)

    build_solo_layer("EarsLayer", "v8_ears_", ears_prop_id, ears_vals, [(ear_l_solo_id, ear_l_nodes), (ear_r_solo_id, ear_r_nodes)], [e[0] for e in V8_EARS])
    build_solo_layer("NoseLayer", "v8_nose_", nose_prop_id, nose_vals, [(nose_solo_id, nose_node_ids)], [n[0] for n in V8_NOSES])
    build_solo_layer("MouthLayer", "v8_mouth_", mouth_prop_id, mouth_vals, [(mouth_solo_id, mouth_node_ids)], [m[0] for m in V8_MOUTHS])

    # 8b. MouthClearanceLayer
    mclr_show = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "speed": "1", "loopValue": "oneShot", "name": "v8_mouthclr_show", "id": ids.next()})
    add_double_track(mclr_show, mouth_clr_id, 18, [(0, 1.0, "hold", None)], ids)
    mclr_hide = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "speed": "1", "loopValue": "oneShot", "name": "v8_mouthclr_hide", "id": ids.next()})
    add_double_track(mclr_hide, mouth_clr_id, 18, [(0, 0.0, "hold", None)], ids)

    mc_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "MouthClearanceLayer", "id": ids.next()})
    mc_entry = ET.SubElement(mc_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    mc_any = ET.SubElement(mc_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(mc_layer, "ExitState", {"x": "600", "y": "-180", "id": ids.next()})
    st_mc_show = ET.SubElement(mc_layer, "AnimationState", {"x": "220", "y": "0", "animationId": mclr_show.get("id"), "id": ids.next()})
    st_mc_hide = ET.SubElement(mc_layer, "AnimationState", {"x": "440", "y": "0", "animationId": mclr_hide.get("id"), "id": ids.next()})
    make_transition(mc_entry, st_mc_show.get("id"), ids, duration=0)
    tr_mc_h = make_transition(mc_any, st_mc_hide.get("id"), ids, duration=0)
    make_vm_cond(tr_mc_h, f"{cand_vm_id}-{nose_prof_prop_id}", ids, enum_val_id=nose_prof_vals["full_beak"])
    tr_mc_s = make_transition(mc_any, st_mc_show.get("id"), ids, duration=0)
    make_vm_cond(tr_mc_s, f"{cand_vm_id}-{nose_prof_prop_id}", ids, enum_val_id=nose_prof_vals["independent"])

    # 8c. MouthSpeechLayer
    ms_rest = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "speed": "1", "loopValue": "oneShot", "name": "v8_mouthspeech_rest", "id": ids.next()})
    add_double_track(ms_rest, mouth_rest_wrap_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(ms_rest, mouth_shout_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(ms_rest, mouth_jaw_id, 16, [(0, 1.0, "hold", None)], ids)
    add_double_track(ms_rest, mouth_jaw_id, 17, [(0, 1.0, "hold", None)], ids)

    ms_talk = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "48", "speed": "1", "loopValue": "loop", "name": "v8_mouthspeech_talk", "id": ids.next()})
    add_double_track(ms_talk, mouth_rest_wrap_id, 18, [(0, 0.0, "hold", None), (10, 1.0, "hold", None), (18, 0.0, "hold", None), (32, 1.0, "hold", None), (48, 0.0, "hold", None)], ids)
    add_double_track(ms_talk, mouth_shout_id, 18, [(0, 1.0, "hold", None), (10, 0.0, "hold", None), (18, 1.0, "hold", None), (32, 0.0, "hold", None), (48, 1.0, "hold", None)], ids)
    add_double_track(ms_talk, mouth_jaw_id, 16, [(0, 0.94, "cubic", (0.4, 0, 0.6, 1)), (10, 1.06, "cubic", (0.4, 0, 0.6, 1)), (24, 0.92, "cubic", (0.4, 0, 0.6, 1)), (36, 1.05, "cubic", (0.4, 0, 0.6, 1)), (48, 0.94, "linear", None)], ids)
    add_double_track(ms_talk, mouth_jaw_id, 17, [(0, 1.14, "cubic", (0.4, 0, 0.6, 1)), (10, 0.92, "cubic", (0.4, 0, 0.6, 1)), (24, 1.20, "cubic", (0.4, 0, 0.6, 1)), (36, 0.94, "cubic", (0.4, 0, 0.6, 1)), (48, 1.14, "linear", None)], ids)

    ms_gasp = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "24", "speed": "1", "loopValue": "loop", "name": "v8_mouthspeech_gasp", "id": ids.next()})
    add_double_track(ms_gasp, mouth_rest_wrap_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(ms_gasp, mouth_shout_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(ms_gasp, mouth_jaw_id, 16, [(0, 0.92, "cubic", (0.4, 0, 0.6, 1)), (12, 1.04, "cubic", (0.4, 0, 0.6, 1)), (24, 0.92, "linear", None)], ids)
    add_double_track(ms_gasp, mouth_jaw_id, 17, [(0, 1.22, "cubic", (0.4, 0, 0.6, 1)), (12, 1.12, "cubic", (0.4, 0, 0.6, 1)), (24, 1.22, "linear", None)], ids)

    ms_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "MouthSpeechLayer", "id": ids.next()})
    ms_entry = ET.SubElement(ms_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    ms_any = ET.SubElement(ms_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(ms_layer, "ExitState", {"x": "820", "y": "-180", "id": ids.next()})
    st_ms_rest = ET.SubElement(ms_layer, "AnimationState", {"x": "200", "y": "0", "animationId": ms_rest.get("id"), "id": ids.next()})
    st_ms_talk = ET.SubElement(ms_layer, "AnimationState", {"x": "420", "y": "0", "animationId": ms_talk.get("id"), "id": ids.next()})
    st_ms_gasp = ET.SubElement(ms_layer, "AnimationState", {"x": "640", "y": "0", "animationId": ms_gasp.get("id"), "id": ids.next()})
    make_transition(ms_entry, st_ms_rest.get("id"), ids, duration=0)

    for talk_p in ("speaking", "victorious"):
        tr = make_transition(ms_any, st_ms_talk.get("id"), ids, duration=0)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[talk_p])
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
    tr_gasp = make_transition(ms_any, st_ms_gasp.get("id"), ids, duration=0)
    make_vm_cond(tr_gasp, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["shocked"])
    make_vm_cond(tr_gasp, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
    tr_rm = make_transition(ms_any, st_ms_rest.get("id"), ids, duration=0)
    make_vm_cond(tr_rm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)
    for rest_p in ("idle", "smug", "deadlock", "defeated", "dancing"):
        tr = make_transition(ms_any, st_ms_rest.get("id"), ids, duration=0)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[rest_p])

    # 8d. BeakSpeechLayer
    bs_closed = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "speed": "1", "loopValue": "oneShot", "name": "v8_beakspeech_closed", "id": ids.next()})
    add_double_track(bs_closed, beak_closed_node_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(bs_closed, beak_open_node_id, 18, [(0, 0.0, "hold", None)], ids)

    bs_talk = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "48", "speed": "1", "loopValue": "loop", "name": "v8_beakspeech_talk", "id": ids.next()})
    add_double_track(bs_talk, beak_closed_node_id, 18, [(0, 0.0, "hold", None), (10, 1.0, "hold", None), (18, 0.0, "hold", None), (32, 1.0, "hold", None), (48, 0.0, "hold", None)], ids)
    add_double_track(bs_talk, beak_open_node_id, 18, [(0, 1.0, "hold", None), (10, 0.0, "hold", None), (18, 1.0, "hold", None), (32, 0.0, "hold", None), (48, 1.0, "hold", None)], ids)

    bs_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "BeakSpeechLayer", "id": ids.next()})
    bs_entry = ET.SubElement(bs_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    bs_any = ET.SubElement(bs_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(bs_layer, "ExitState", {"x": "600", "y": "-180", "id": ids.next()})
    st_bs_c = ET.SubElement(bs_layer, "AnimationState", {"x": "200", "y": "0", "animationId": bs_closed.get("id"), "id": ids.next()})
    st_bs_t = ET.SubElement(bs_layer, "AnimationState", {"x": "420", "y": "0", "animationId": bs_talk.get("id"), "id": ids.next()})
    make_transition(bs_entry, st_bs_c.get("id"), ids, duration=0)
    for talk_p in ("speaking", "victorious", "shocked"):
        tr = make_transition(bs_any, st_bs_t.get("id"), ids, duration=0)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[talk_p])
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
    tr_brm = make_transition(bs_any, st_bs_c.get("id"), ids, duration=0)
    make_vm_cond(tr_brm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)
    for rest_p in ("idle", "smug", "deadlock", "defeated", "dancing"):
        tr = make_transition(bs_any, st_bs_c.get("id"), ids, duration=0)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[rest_p])

    # 8e. EarLifeLayer
    def make_ear_anim(name: str, dur: int, loop: str, k_l: list, k_r: list) -> ET.Element:
        an = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": str(dur), "speed": "1", "loopValue": loop, "name": name, "id": ids.next()})
        add_double_track(an, ear_l_piv_id, 15, k_l, ids)
        add_double_track(an, ear_r_piv_id, 15, k_r, ids)
        return an

    el_still = make_ear_anim("v8_earlife_still", 6, "oneShot", [(0, 0.0, "hold", None)], [(0, 0.0, "hold", None)])
    el_idle = make_ear_anim(
        "v8_earlife_idle", 180, "loop",
        [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "cubic", (0.4, 0, 0.6, 1)), (84, -0.07, "cubic", (0.4, 0, 0.6, 1)), (98, 0.03, "cubic", (0.4, 0, 0.6, 1)), (112, 0.0, "linear", None), (180, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (72, 0.0, "cubic", (0.4, 0, 0.6, 1)), (86, 0.08, "cubic", (0.4, 0, 0.6, 1)), (100, -0.03, "cubic", (0.4, 0, 0.6, 1)), (114, 0.0, "linear", None), (180, 0.0, "linear", None)],
    )
    el_perk = make_ear_anim(
        "v8_earlife_perk", 48, "loop",
        [(0, 0.10, "cubic", (0.4, 0, 0.6, 1)), (24, 0.18, "cubic", (0.4, 0, 0.6, 1)), (48, 0.10, "linear", None)],
        [(0, -0.10, "cubic", (0.4, 0, 0.6, 1)), (24, -0.18, "cubic", (0.4, 0, 0.6, 1)), (48, -0.10, "linear", None)],
    )
    el_droop = make_ear_anim(
        "v8_earlife_droop", 60, "loop",
        [(0, -0.24, "cubic", (0.4, 0, 0.6, 1)), (30, -0.28, "cubic", (0.4, 0, 0.6, 1)), (60, -0.24, "linear", None)],
        [(0, 0.24, "cubic", (0.4, 0, 0.6, 1)), (30, 0.28, "cubic", (0.4, 0, 0.6, 1)), (60, 0.24, "linear", None)],
    )

    el_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "EarLifeLayer", "id": ids.next()})
    el_entry = ET.SubElement(el_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    el_any = ET.SubElement(el_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(el_layer, "ExitState", {"x": "960", "y": "-180", "id": ids.next()})
    st_el_still = ET.SubElement(el_layer, "AnimationState", {"x": "180", "y": "0", "animationId": el_still.get("id"), "id": ids.next()})
    st_el_idle = ET.SubElement(el_layer, "AnimationState", {"x": "380", "y": "0", "animationId": el_idle.get("id"), "id": ids.next()})
    st_el_perk = ET.SubElement(el_layer, "AnimationState", {"x": "580", "y": "0", "animationId": el_perk.get("id"), "id": ids.next()})
    st_el_droop = ET.SubElement(el_layer, "AnimationState", {"x": "780", "y": "0", "animationId": el_droop.get("id"), "id": ids.next()})
    make_transition(el_entry, st_el_idle.get("id"), ids, duration=0)

    tr_erm = make_transition(el_any, st_el_still.get("id"), ids, duration=0)
    make_vm_cond(tr_erm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)
    for p in ("idle", "speaking", "smug", "deadlock", "dancing"):
        tr = make_transition(el_any, st_el_idle.get("id"), ids, duration=120)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[p])
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
    for p in ("victorious", "shocked"):
        tr = make_transition(el_any, st_el_perk.get("id"), ids, duration=90)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[p])
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
    tr_ed = make_transition(el_any, st_el_droop.get("id"), ids, duration=160)
    make_vm_cond(tr_ed, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["defeated"])
    make_vm_cond(tr_ed, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

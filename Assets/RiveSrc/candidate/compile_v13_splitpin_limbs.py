#!/usr/bin/env python3
"""v13 — Rigid Split-Pin Paper-Cutout Limbs (`compile_v13_splitpin_limbs.py`).

Replaces all 14 monolithic bone-skinned arm & leg meshes with 42 authentic 1920s Terry-Gilliam /
Monty-Python rigid paper-cutout limb segments (`assets/limbs/*.webp`, indexed by
`assets/limbs/limbs_manifest.json`) pinned to the existing 15-bone skeleton via
`<TransformConstraint>` with explicit paper-doll Z-order and tarnished antique brass split-pins:

  - Arms (5 items × R/L × 3 rigid pieces = 30 sprites):
      1. `Forearm` (on `R/L_ElbowA`) draws IN FRONT OF both `Upper` and `Hand`, casting genuine
         Option A paper shadows onto upper arm and hand while keeping crisp white cuffs on top.
      2. `Hand`    (on `R/L_Wrist`) emerges cleanly from behind the forearm cuff with ±22° flick
         and grips `R_Wrist` props (`VaudevilleCaneProp`, `CampaignGavelProp`,
         `AuthenticMirrorProp`, `ExtraGazetteProp`) cleanly in the palm.
      3. `Upper`   (on `R/L_Shoulder`) sits behind the forearm overlap cap & shoulder brad.
      4. `accordion_boxing_arm` hides `LeftArm` segments + `L_ElbowA`/`L_Wrist` pins cleanly.
  - Legs (4 items × 3 rigid pieces = 12 sprites, reused via `scaleX="-1"` on `LeftLeg`):
      1. `Thigh`   (on `R/L_Hip`) draws IN FRONT OF `Shin` at the knee split-pin.
      2. `Shin`    (on `R/L_KneeA`) draws IN FRONT OF `Foot` at the trouser hem.
      3. `Foot`    (on `R/L_Ankle`) sits dead-flush on stage floorboards across all 3 body builds.
  - Joint consolidation: folds `ElbowB -> ElbowA` (`0.65×`) and `KneeB -> KneeA` (`0.65×`) across
    every `LinearAnimation` and zeroes `ElbowB`/`KneeB` so `Wrist` & `Ankle` stay 100% rigidly
    locked to `Forearm` & `Shin` (100% idempotent on double-compile!).
  - Hardware: adds gleaming antique brass `BrassPin_R/L_KneeA` & `BrassPin_R/L_Wrist` split-pins
    matching `BrassPin_R/L_Shoulder`, `BrassPin_R/L_ElbowA`, and `BrassPin_R/L_Hip`.
  - Tinting & Harmonization: rigid Moore-neighbor inset contour polygons (`V13SleeveTint`,
    `V13HandTint`, `V13LegTint`, `V13OutfitHarm`) wire cleanly to `outfitTint`, `armsTint`,
    `legsTint`, and all 7 `OutfitHarmonizeLayer` outfits with ZERO mesh/skin/weight bloat!
"""

from __future__ import annotations

import json
import math
import xml.etree.ElementTree as ET
from pathlib import Path
from PIL import Image, ImageFilter

from collections import deque
from compile_modular_head_v8 import _moore_trace_component, _simplify_closed_polygon
from compile_vector_face_v9 import make_brass_brad

RIG_DIR = Path(__file__).resolve().parent
LIMBS_DIR = RIG_DIR / "assets" / "limbs"
LIMBS_MANIFEST_PATH = LIMBS_DIR / "limbs_manifest.json"

LEGACY_LIMB_ASSET_NAMES = {
    "boar_arm_near",
    "boar_arm_far",
    "vulture_arm_near",
    "vulture_arm_far",
    "octopus_arm_near",
    "octopus_arm_far",
    "elephant_arm_near",
    "elephant_arm_far",
    "white_gloves_arm_near",
    "white_gloves_arm_far",
    "boar_leg_full",
    "vulture_leg_full",
    "octopus_leg_full",
    "elephant_leg_full",
}

LEGACY_LIMB_SOLO_NAMES = {
    "RightArmSolo",
    "LeftArmSolo",
    "RightLegSolo",
    "LeftLegSolo",
}

V13_NODE_NAMES = {
    "V13Limb_R_Forearm",
    "V13Limb_R_Hand",
    "V13Limb_R_Upper",
    "V13Limb_L_Forearm",
    "V13Limb_L_Hand",
    "V13Limb_L_Upper",
    "V13Limb_R_Thigh",
    "V13Limb_R_Shin",
    "V13Limb_R_Foot",
    "V13Limb_L_Thigh",
    "V13Limb_L_Shin",
    "V13Limb_L_Foot",
    "BrassPin_R_Wrist",
    "BrassPin_L_Wrist",
    "BrassPin_R_KneeA",
    "BrassPin_L_KneeA",
}

ARM_NATIVE_OUTFIT = {
    "claws": "morning_coat",
    "feathered_claws": "opera_tux",
    "tentacles": "opera_tux",
    "mechanical": "brass_vest",
    "white_gloves": "morning_coat",
}

OUTFIT_SLEEVE_COLORS = {
    "morning_coat": "FF2B4E38",
    "opera_tux": "FF1B253A",
    "velvet_cape": "FF3D2442",
    "brass_vest": "FF644B36",
    "sandwich_board": "FF24262A",
    "pork_barrel": "FF4A3324",
    "bank_vault_chest": "FF2B323B",
}

OUTFIT_PISTON_TROUSER_COLORS = {
    "morning_coat": "FF26292B",
    "opera_tux": "FF1D222E",
    "velvet_cape": "FF28242C",
    "brass_vest": "00FFFFFF",
    "sandwich_board": "FF24262A",
    "pork_barrel": "FF4A3324",
    "bank_vault_chest": "FF2B323B",
}


def _trace_segment_tint_poly(
    img_path: Path,
    sx: float,
    sy: float,
    img_x: float,
    img_y: float,
    *,
    max_y_px: float | None = None,
    erode_px: int = 5,
) -> list[list[float]]:
    """Traces a clean Moore-neighbor inset contour polygon strictly inside the ink silhouette."""
    im = Image.open(img_path).convert("RGBA")
    w, h = im.size
    alpha = im.getchannel("A")
    if max_y_px is not None:
        cutoff = max(1, min(h, int(round(max_y_px))))
        crop_a = Image.new("L", (w, h), 0)
        crop_a.paste(alpha.crop((0, 0, w, cutoff)), (0, 0))
        alpha = crop_a

    # Threshold >= 200 drops soft cast shadow (alpha <= 140), keeping paper rim + art interior
    solid = alpha.point(lambda v: 255 if v >= 200 else 0)
    best_comp: set[tuple[int, int]] = set()
    for try_r in (erode_px, max(2, erode_px - 2), 1):
        cand = solid.filter(ImageFilter.MinFilter(size=try_r * 2 + 1))
        px_data = cand.load()
        visited: set[tuple[int, int]] = set()
        largest: set[tuple[int, int]] = set()
        for y in range(h):
            for x in range(w):
                if px_data[x, y] > 0 and (x, y) not in visited:
                    comp: set[tuple[int, int]] = set()
                    q = deque([(x, y)])
                    visited.add((x, y))
                    while q:
                        cx, cy = q.popleft()
                        comp.add((cx, cy))
                        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                            nx, ny = cx + dx, cy + dy
                            if 0 <= nx < w and 0 <= ny < h and px_data[nx, ny] > 0 and (nx, ny) not in visited:
                                visited.add((nx, ny))
                                q.append((nx, ny))
                    if len(comp) > len(largest):
                        largest = comp
        if len(largest) >= 36:
            best_comp = largest
            break

    if len(best_comp) < 12:
        return []
    raw = _moore_trace_component(best_comp, w, h)
    if len(raw) < 4:
        return []
    raw = _simplify_closed_polygon(raw, eps=2.4, max_verts=32)

    poly: list[list[float]] = []
    for px, py in raw:
        lx = (px - w * 0.5) * sx + img_x
        ly = (py - h * 0.5) * sy + img_y
        poly.append([round(lx, 2), round(ly, 2)])
    return poly


def _add_tint_shape(
    parent: ET.Element,
    name: str,
    poly: list[list[float]],
    ids,
    *,
    opacity: float,
    bind_path: str | None = None,
) -> str | None:
    """Adds a rigid color-blend tint shape and returns its SolidColor ID."""
    if len(poly) < 3:
        return None
    sh = ET.SubElement(
        parent,
        "Shape",
        {"blendModeValue": "color", "opacity": f"{opacity:.2f}", "name": name, "id": ids.next()},
    )
    pp = ET.SubElement(sh, "PointsPath", {"isClosed": "true", "isClockwise": "true", "name": "P0", "id": ids.next()})
    for px, py in poly:
        ET.SubElement(pp, "StraightVertex", {"x": f"{px:.2f}", "y": f"{py:.2f}", "id": ids.next()})
    fl = ET.SubElement(sh, "Fill", {"name": "Fill", "id": ids.next()})
    sc = ET.SubElement(fl, "SolidColor", {"colorValue": "00FFFFFF", "name": "C", "id": ids.next()})
    if bind_path:
        ET.SubElement(sc, "DataBindContext", {"sourcePathIds": bind_path, "propertyKey": "37", "id": ids.next()})
    return sc.get("id")


def _mount_brass_pin_on_overlay(
    overlay: ET.Element,
    pin_name: str,
    bone_id: str,
    diameter: float,
    rot: float,
    ids,
    *,
    head_x: float = 0.0,
    head_y: float = 0.0,
    muted: bool = False,
) -> ET.Element:
    """Mounts a TransformConstraint-driven tarnished brass split-pin inside an existing overlay."""
    return make_brass_brad(
        overlay,
        pin_name,
        ids,
        diameter=diameter,
        x=head_x,
        y=head_y,
        rotation=rot,
        target_bone_id=bone_id,
        muted=muted,
    )


def _eval_track(kfs: list[tuple[int, float]], frame: int) -> float:
    """Linearly evaluates a sorted keyframe list at `frame`."""
    if not kfs:
        return 0.0
    if frame <= kfs[0][0]:
        return kfs[0][1]
    if frame >= kfs[-1][0]:
        return kfs[-1][1]
    for i in range(len(kfs) - 1):
        f0, v0 = kfs[i]
        f1, v1 = kfs[i + 1]
        if f0 <= frame <= f1:
            if f1 == f0:
                return v0
            t = (frame - f0) / (f1 - f0)
            return v0 + (v1 - v0) * t
    return kfs[-1][1]


def _consolidate_secondary_joint(
    candidate_ab: ET.Element,
    primary_id: str,
    secondary_id: str,
    weight: float,
    clamp_min: float,
    clamp_max: float,
    ids,
) -> None:
    """Folds `secondary_id` rotation cleanly into `primary_id` (`primary + weight * secondary`)
    and zeroes `secondary_id` rotation across EVERY `LinearAnimation` in `Candidate`.
    100% idempotent: once `secondary_id` is 0.0, re-running leaves `primary_id` byte-identical!"""
    for anim in candidate_ab.findall("LinearAnimation"):
        ko_pri = None
        kp_pri = None
        ko_sec = None
        kp_sec = None
        for ko in anim.findall("KeyedObject"):
            oid = ko.get("objectId")
            if oid == primary_id:
                ko_pri = ko
                for kp in ko.findall("KeyedProperty"):
                    if kp.get("propertyKey") == "15":
                        kp_pri = kp
            elif oid == secondary_id:
                ko_sec = ko
                for kp in ko.findall("KeyedProperty"):
                    if kp.get("propertyKey") == "15":
                        kp_sec = kp
        if kp_sec is None:
            continue

        sec_kfs = sorted(
            (int(k.get("frame", "0")), float(k.get("value", "0")))
            for k in kp_sec
            if k.tag == "KeyFrameDouble"
        )
        if not sec_kfs:
            continue
        # If secondary is already zeroed everywhere, leave primary completely untouched (idempotency!)
        if max(abs(v) for _, v in sec_kfs) < 1e-5:
            continue

        if kp_pri is None:
            if ko_pri is None:
                ko_pri = ET.SubElement(anim, "KeyedObject", {"objectId": primary_id, "id": ids.next()})
            kp_pri = ET.SubElement(ko_pri, "KeyedProperty", {"propertyKey": "15", "id": ids.next()})
            pri_kfs = [(sec_kfs[0][0], 0.0), (sec_kfs[-1][0], 0.0)]
            for f, v in sec_kfs:
                nv = max(clamp_min, min(clamp_max, weight * v))
                ET.SubElement(
                    kp_pri,
                    "KeyFrameDouble",
                    {"frame": str(f), "value": f"{nv:.4f}", "interpolationType": "linear", "id": ids.next()},
                )
        else:
            # Update every existing primary keyframe in-place, preserving its cubic/elastic interpolator!
            for kf in kp_pri.findall("KeyFrameDouble"):
                f = int(kf.get("frame", "0"))
                pv = float(kf.get("value", "0"))
                sv = _eval_track(sec_kfs, f)
                nv = max(clamp_min, min(clamp_max, pv + weight * sv))
                kf.set("value", f"{nv:.4f}")

        # Zero secondary rotation cleanly (keeping 1 hold keyframe at frame 0 so Rive resets to 0!)
        for ch in list(kp_sec):
            kp_sec.remove(ch)
        ET.SubElement(
            kp_sec,
            "KeyFrameDouble",
            {"frame": "0", "value": "0.0000", "interpolationType": "hold", "id": ids.next()},
        )


def strip_v13_splitpin_limbs(
    root: ET.Element,
    candidate_ab: ET.Element,
    find_parent,
) -> None:
    """Idempotently removes all v13 rigid split-pin assets, cutout nodes, pins, and animation tracks."""
    # 1. Remove v13 ImageAssets
    for ch in list(root):
        if ch.tag == "ImageAsset" and ch.get("name", "").startswith(("v13_arm_", "v13_leg_")):
            root.remove(ch)

    # 2. Unwrap V13LeftArmElbowWristPins back into V9BrassPinOverlay_LeftArm (recording its ID for track cleanup!)
    removed_ids: set[str] = set()
    for wrap in [el for el in candidate_ab.iter("Node") if el.get("name") == "V13LeftArmElbowWristPins"]:
        if wrap.get("id"):
            removed_ids.add(wrap.get("id"))  # type: ignore[arg-type]
        parent = find_parent(candidate_ab, wrap)
        idx = list(parent).index(wrap)
        kids = list(wrap)
        for ch in kids:
            wrap.remove(ch)
        parent.remove(wrap)
        for off, ch in enumerate(kids):
            parent.insert(idx + off, ch)

    # 3. Collect IDs of all V13 cutout nodes & added pins so we also strip their KeyedObjects
    for nd in [el for el in candidate_ab.iter("Node") if el.get("name", "") in V13_NODE_NAMES]:
        for sub in nd.iter():
            if sub.get("id"):
                removed_ids.add(sub.get("id"))  # type: ignore[arg-type]
        find_parent(candidate_ab, nd).remove(nd)

    # Also prune any stale KeyedObjects on arms_* / legs_* / outfit_harm_* pointing to non-scene IDs
    scene_ids: set[str] = set()
    for ch in candidate_ab:
        if ch.tag not in ("LinearAnimation", "StateMachine"):
            for sub in ch.iter():
                if sub.get("id"):
                    scene_ids.add(sub.get("id"))  # type: ignore[arg-type]
    for anim in candidate_ab.findall("LinearAnimation"):
        aname = anim.get("name", "")
        for ko in list(anim.findall("KeyedObject")):
            oid = ko.get("objectId")
            if oid in removed_ids or (aname.startswith(("arms_", "legs_", "outfit_harm_")) and oid not in scene_ids):
                anim.remove(ko)


def apply_v13_splitpin_limbs(
    *,
    root: ET.Element,
    candidate_ab: ET.Element,
    cand_vm: ET.Element,
    ids,
    find_by_name,
    find_parent,
    add_double_track,
) -> None:
    """Builds all 42 rigid split-pin paper-cutout limb segments, purges legacy skinned limb meshes,
    consolidates ElbowB/KneeB rotations, and wires ArmsLayer, LegsLayer, and OutfitHarmonizeLayer."""
    manifest = json.loads(LIMBS_MANIFEST_PATH.read_text(encoding="utf-8"))
    cand_vm_id = cand_vm.get("id")
    assert cand_vm_id

    outfit_tint_id = find_by_name(cand_vm, "ViewModelPropertyColor", "outfitTint").get("id")
    arms_tint_id = find_by_name(cand_vm, "ViewModelPropertyColor", "armsTint").get("id")
    legs_tint_id = find_by_name(cand_vm, "ViewModelPropertyColor", "legsTint").get("id")
    assert outfit_tint_id and arms_tint_id and legs_tint_id
    outfit_tint_path = f"{cand_vm_id}-{outfit_tint_id}"
    arms_tint_path = f"{cand_vm_id}-{arms_tint_id}"
    legs_tint_path = f"{cand_vm_id}-{legs_tint_id}"

    # -------------------------------------------------------------------------
    # 1. Purge legacy monolithic skinned arm & leg ImageAssets + Solos + dead KeyedObjects
    # -------------------------------------------------------------------------
    for ch in list(root):
        if ch.tag == "ImageAsset" and ch.get("name", "") in LEGACY_LIMB_ASSET_NAMES:
            root.remove(ch)

    legacy_removed_ids: set[str] = set()
    for solo in [el for el in candidate_ab.iter("Solo") if el.get("name", "") in LEGACY_LIMB_SOLO_NAMES]:
        for sub in solo.iter():
            if sub.get("id"):
                legacy_removed_ids.add(sub.get("id"))  # type: ignore[arg-type]
        find_parent(candidate_ab, solo).remove(solo)

    if legacy_removed_ids:
        for anim in candidate_ab.findall("LinearAnimation"):
            for ko in list(anim.findall("KeyedObject")):
                if ko.get("objectId") in legacy_removed_ids:
                    anim.remove(ko)

    # -------------------------------------------------------------------------
    # 2. Register all 42 rigid split-pin limb ImageAssets
    # -------------------------------------------------------------------------
    asset_ids: dict[str, str] = {}
    img_insert_idx = max((i for i, c in enumerate(list(root)) if c.tag == "ImageAsset"), default=0) + 1

    def register_asset(asset_name: str, rel_file: str) -> str:
        nonlocal img_insert_idx
        if asset_name in asset_ids:
            return asset_ids[asset_name]
        aid = ids.next()
        el = ET.Element("ImageAsset", {"file": rel_file, "name": asset_name, "id": aid})
        root.insert(img_insert_idx, el)
        img_insert_idx += 1
        asset_ids[asset_name] = aid
        return aid

    for slot_id, sides in manifest["arms"].items():
        for side in ("R", "L"):
            for seg in ("upper", "forearm", "hand"):
                info = sides[side][seg]
                register_asset(info["assetName"], info["file"])
    for slot_id, segs in manifest["legs"].items():
        for seg in ("thigh", "shin", "foot"):
            info = segs[seg]
            register_asset(info["assetName"], info["file"])

    # -------------------------------------------------------------------------
    # 3. Resolve bone IDs & consolidate ElbowB->ElbowA and KneeB->KneeA
    # -------------------------------------------------------------------------
    r_sh_id = find_by_name(candidate_ab, "RootBone", "R_Shoulder").get("id")
    r_el_a_id = find_by_name(candidate_ab, "Bone", "R_ElbowA").get("id")
    r_el_b_id = find_by_name(candidate_ab, "Bone", "R_ElbowB").get("id")
    r_wr_id = find_by_name(candidate_ab, "Bone", "R_Wrist").get("id")

    l_sh_id = find_by_name(candidate_ab, "RootBone", "L_Shoulder").get("id")
    l_el_a_id = find_by_name(candidate_ab, "Bone", "L_ElbowA").get("id")
    l_el_b_id = find_by_name(candidate_ab, "Bone", "L_ElbowB").get("id")
    l_wr_id = find_by_name(candidate_ab, "Bone", "L_Wrist").get("id")

    r_hip_id = find_by_name(candidate_ab, "RootBone", "R_Hip").get("id")
    r_kn_a_id = find_by_name(candidate_ab, "Bone", "R_KneeA").get("id")
    r_kn_b_id = find_by_name(candidate_ab, "Bone", "R_KneeB").get("id")
    r_ank_id = find_by_name(candidate_ab, "Bone", "R_Ankle").get("id")

    l_hip_id = find_by_name(candidate_ab, "RootBone", "L_Hip").get("id")
    l_kn_a_id = find_by_name(candidate_ab, "Bone", "L_KneeA").get("id")
    l_kn_b_id = find_by_name(candidate_ab, "Bone", "L_KneeB").get("id")
    l_ank_id = find_by_name(candidate_ab, "Bone", "L_Ankle").get("id")
    assert all((r_sh_id, r_el_a_id, r_el_b_id, r_wr_id, l_sh_id, l_el_a_id, l_el_b_id, l_wr_id,
                r_hip_id, r_kn_a_id, r_kn_b_id, r_ank_id, l_hip_id, l_kn_a_id, l_kn_b_id, l_ank_id))

    _consolidate_secondary_joint(candidate_ab, r_el_a_id, r_el_b_id, 0.65, -1.60, 1.60, ids)  # type: ignore[arg-type]
    _consolidate_secondary_joint(candidate_ab, l_el_a_id, l_el_b_id, 0.65, -1.60, 1.60, ids)  # type: ignore[arg-type]
    _consolidate_secondary_joint(candidate_ab, r_kn_a_id, r_kn_b_id, 0.65, -1.25, 1.25, ids)  # type: ignore[arg-type]
    _consolidate_secondary_joint(candidate_ab, l_kn_a_id, l_kn_b_id, 0.65, -1.25, 1.25, ids)  # type: ignore[arg-type]

    # -------------------------------------------------------------------------
    # 4. Build Rigid Arm Cutouts (R & L) + Wrist Cufflink Brads
    # -------------------------------------------------------------------------
    arm_harm_targets: list[tuple[str, str]] = []  # (solid_color_id, arm_id)
    arm_solo_ids: dict[tuple[str, str], str] = {}  # (side, seg) -> solo_id
    arm_item_node_ids: dict[tuple[str, str, str], str] = {}  # (side, seg, arm_id) -> node_id

    for side, off_name, overlay_name, bone_map in (
        ("R", "RightArmOutfitOffset", "V9BrassPinOverlay_RightArm", {"forearm": r_el_a_id, "hand": r_wr_id, "upper": r_sh_id}),
        ("L", "LeftArmOutfitOffset", "V9BrassPinOverlay_LeftArm", {"forearm": l_el_a_id, "hand": l_wr_id, "upper": l_sh_id}),
    ):
        arm_off = find_by_name(candidate_ab, "Node", off_name)
        overlay = find_by_name(arm_off, "Node", overlay_name)
        # Add subtle brass cufflink split-pin brad centered squarely on Wrist cuff!
        wrist_pin = _mount_brass_pin_on_overlay(
            overlay, f"BrassPin_{side}_Wrist", bone_map["hand"], 8.2, 0.32 if side == "R" else -0.32, ids,  # type: ignore[arg-type]
            head_y=-2.5 if side == "R" else -3.0,
        )

        # On LeftArm, wrap BrassPin_L_ElbowA + BrassPin_L_Wrist so accordion_boxing_arm hides them cleanly!
        if side == "L":
            l_el_pin = find_by_name(overlay, "Node", "BrassPin_L_ElbowA")
            overlay.remove(l_el_pin)
            overlay.remove(wrist_pin)
            l_pin_grp = ET.SubElement(overlay, "Node", {"opacity": "1.0", "name": "V13LeftArmElbowWristPins", "id": ids.next()})
            l_pin_grp.append(l_el_pin)
            l_pin_grp.append(wrist_pin)
            left_ew_pins_id = l_pin_grp.get("id")
        else:
            left_ew_pins_id = None  # set on L iteration

        # Insert 3 rigid segments in explicit paper-doll Z-order around V10ShoulderSocketCap_*:
        #   V9BrassPinOverlay_* (front!) -> Forearm -> Hand -> V10ShoulderSocketCap_* -> Upper -> Bone/Props!
        # That keeps shoulder cap bridging cleanly over the top of Upper right under the shoulder brad,
        # while Forearm & Hand draw cleanly in front of the shoulder cap on extreme upward bends!
        cap_name = "V10ShoulderSocketCap_Right" if side == "R" else "V10ShoulderSocketCap_Left"
        cap_el = find_by_name(arm_off, "Node", cap_name)
        front_idx = list(arm_off).index(overlay) + 1
        built_segs: dict[str, ET.Element] = {}
        for seg_name in ("forearm", "hand", "upper"):
            con_nd = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": f"V13Limb_{side}_{seg_name.title()}", "id": ids.next()})
            ET.SubElement(
                con_nd,
                "TransformConstraint",
                {"targetId": bone_map[seg_name], "strength": "1.0", "name": f"V13Con_{side}_{seg_name}", "id": ids.next()},  # type: ignore[arg-type]
            )
            upright = ET.SubElement(con_nd, "Node", {"x": "0.0", "y": "0.0", "rotation": "-1.5707963", "name": f"V13Up_{side}_{seg_name}", "id": ids.next()})
            solo = ET.SubElement(upright, "Solo", {"activeComponentId": "", "name": f"V13Solo_{side}_{seg_name}", "id": ids.next()})
            solo_id = solo.get("id")
            assert solo_id
            arm_solo_ids[(side, seg_name)] = solo_id

            for arm_id in ("claws", "feathered_claws", "tentacles", "mechanical", "white_gloves"):
                info = manifest["arms"][arm_id][side][seg_name]
                item_nd = ET.SubElement(solo, "Node", {"name": f"V13Arm_{side}_{seg_name}_{arm_id}", "id": ids.next()})
                arm_item_node_ids[(side, seg_name, arm_id)] = item_nd.get("id")  # type: ignore[assignment]

                # Add rigid inset tint polygons BEFORE <Image> so tint draws cleanly IN FRONT OF sprite!
                poly = _trace_segment_tint_poly(
                    RIG_DIR / info["file"], info["sx"], info["sy"], info["imgX"], info["imgY"],
                    max_y_px=info.get("tintMaxY"), erode_px=4,
                )
                if seg_name in ("upper", "forearm"):
                    _add_tint_shape(item_nd, f"V13SleeveTint_{side}_{seg_name}_{arm_id}", poly, ids, opacity=0.58, bind_path=outfit_tint_path)
                    harm_sc = _add_tint_shape(item_nd, f"V13OutfitHarm_{side}_{seg_name}_{arm_id}", poly, ids, opacity=0.68)
                    if harm_sc:
                        arm_harm_targets.append((harm_sc, arm_id))
                else:
                    _add_tint_shape(item_nd, f"V13HandTint_{side}_{arm_id}", poly, ids, opacity=0.62, bind_path=arms_tint_path)

                ET.SubElement(
                    item_nd,
                    "Image",
                    {
                        "x": f"{info['imgX']:.2f}",
                        "y": f"{info['imgY']:.2f}",
                        "scaleX": f"{info['sx']:.4f}",
                        "scaleY": f"{info['sy']:.4f}",
                        "assetId": asset_ids[info["assetName"]],
                        "name": f"V13Img_{side}_{seg_name}_{arm_id}",
                        "id": ids.next(),
                    },
                )

            if side == "L":
                acc_none = ET.SubElement(solo, "Node", {"name": f"V13Arm_L_{seg_name}_accordion_none", "id": ids.next()})
                arm_item_node_ids[("L", seg_name, "accordion_boxing_arm")] = acc_none.get("id")  # type: ignore[assignment]
            else:
                # Trailing right arm wears crisp white_gloves during accordion_boxing_arm!
                arm_item_node_ids[("R", seg_name, "accordion_boxing_arm")] = arm_item_node_ids[("R", seg_name, "white_gloves")]

            solo.set("activeComponentId", arm_item_node_ids[(side, seg_name, "claws")])
            built_segs[seg_name] = con_nd

        arm_off.insert(front_idx, built_segs["forearm"])
        arm_off.insert(front_idx + 1, built_segs["hand"])
        arm_off.insert(list(arm_off).index(cap_el) + 1, built_segs["upper"])

    # Retrieve left_ew_pins_id cleanly
    left_ew_pins_id = find_by_name(candidate_ab, "Node", "V13LeftArmElbowWristPins").get("id")
    assert left_ew_pins_id

    # -------------------------------------------------------------------------
    # 5. Build Rigid Leg Cutouts (R & L, reusing 12 WebPs mirrored on L!) + Knee Brass Split-Pins
    # -------------------------------------------------------------------------
    leg_harm_targets: list[str] = []  # solid_color_ids on pistons thigh/shin
    leg_solo_ids: dict[tuple[str, str], str] = {}  # (side, seg) -> solo_id
    leg_item_node_ids: dict[tuple[str, str, str], str] = {}  # (side, seg, leg_id) -> node_id

    for side, rig_name, overlay_name, bone_map in (
        ("R", "RightLegRig", "V9BrassPinOverlay_R_Hip", {"thigh": r_hip_id, "shin": r_kn_a_id, "foot": r_ank_id}),
        ("L", "LeftLegRig", "V9BrassPinOverlay_L_Hip", {"thigh": l_hip_id, "shin": l_kn_a_id, "foot": l_ank_id}),
    ):
        leg_rig = find_by_name(candidate_ab, "Node", rig_name)
        overlay = find_by_name(leg_rig, "Node", overlay_name)
        # Add gleaming antique brass knee split-pin brad constrained directly to R/L_KneeA!
        _mount_brass_pin_on_overlay(
            overlay, f"BrassPin_{side}_KneeA", bone_map["shin"], 10.6, -0.35 if side == "R" else 0.35, ids  # type: ignore[arg-type]
        )

        # Front-to-back order: Thigh (in front of knee!) -> Shin (in front of ankle!) -> Foot!
        ins_idx = list(leg_rig).index(overlay) + 1
        for seg_idx, seg_name in enumerate(("thigh", "shin", "foot")):
            con_nd = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": f"V13Limb_{side}_{seg_name.title()}", "id": ids.next()})
            ET.SubElement(
                con_nd,
                "TransformConstraint",
                {"targetId": bone_map[seg_name], "strength": "1.0", "name": f"V13Con_{side}_{seg_name}", "id": ids.next()},  # type: ignore[arg-type]
            )
            upright = ET.SubElement(con_nd, "Node", {"x": "0.0", "y": "0.0", "rotation": "-1.5707963", "name": f"V13Up_{side}_{seg_name}", "id": ids.next()})
            if side == "R":
                # Native leg sprites face outward-left (LeftLeg); mirror RightLeg cleanly outward-right!
                mirror_nd = ET.SubElement(upright, "Node", {"x": "0.0", "y": "0.0", "scaleX": "-1.0", "scaleY": "1.0", "name": f"V13Mir_R_{seg_name}", "id": ids.next()})
                solo_parent = mirror_nd
            else:
                solo_parent = upright

            solo = ET.SubElement(solo_parent, "Solo", {"activeComponentId": "", "name": f"V13Solo_{side}_{seg_name}", "id": ids.next()})
            solo_id = solo.get("id")
            assert solo_id
            leg_solo_ids[(side, seg_name)] = solo_id

            for leg_id in ("spats", "talons", "coils", "pistons"):
                info = manifest["legs"][leg_id][seg_name]
                item_nd = ET.SubElement(solo, "Node", {"name": f"V13Leg_{side}_{seg_name}_{leg_id}", "id": ids.next()})
                leg_item_node_ids[(side, seg_name, leg_id)] = item_nd.get("id")  # type: ignore[assignment]

                # Material-protected tinting: tint trousers & organic talons/coils; keep spats shoes & brass pistons metallic!
                if seg_name in ("thigh", "shin") or leg_id in ("talons", "coils"):
                    poly = _trace_segment_tint_poly(
                        RIG_DIR / info["file"], info["sx"], info["sy"], info["imgX"], info["imgY"],
                        max_y_px=info.get("tintMaxY"), erode_px=4,
                    )
                    _add_tint_shape(item_nd, f"V13LegTint_{side}_{seg_name}_{leg_id}", poly, ids, opacity=0.60, bind_path=legs_tint_path)
                    if leg_id == "pistons" and seg_name in ("thigh", "shin"):
                        harm_sc = _add_tint_shape(item_nd, f"V13OutfitHarm_{side}_{seg_name}_pistons", poly, ids, opacity=0.68)
                        if harm_sc:
                            leg_harm_targets.append(harm_sc)

                ET.SubElement(
                    item_nd,
                    "Image",
                    {
                        "x": f"{info['imgX']:.2f}",
                        "y": f"{info['imgY']:.2f}",
                        "scaleX": f"{info['sx']:.4f}",
                        "scaleY": f"{info['sy']:.4f}",
                        "assetId": asset_ids[info["assetName"]],
                        "name": f"V13Img_{side}_{seg_name}_{leg_id}",
                        "id": ids.next(),
                    },
                )

            solo.set("activeComponentId", leg_item_node_ids[(side, seg_name, "spats")])
            leg_rig.insert(ins_idx + seg_idx, con_nd)

    # -------------------------------------------------------------------------
    # 6. Wire ALL `arms_*` and `legs_*` animations to key our 12 rigid Solos!
    # -------------------------------------------------------------------------
    def add_solo_id_key(anim: ET.Element, solo_id: str, active_node_id: str) -> None:
        ko = ET.SubElement(anim, "KeyedObject", {"objectId": solo_id, "id": ids.next()})
        kp = ET.SubElement(ko, "KeyedProperty", {"propertyKey": "296", "id": ids.next()})
        ET.SubElement(kp, "KeyFrameId", {"value": active_node_id, "frame": "0", "interpolationType": "hold", "id": ids.next()})

    for arm_id in ("claws", "feathered_claws", "tentacles", "mechanical", "white_gloves", "accordion_boxing_arm"):
        try:
            an = find_by_name(candidate_ab, "LinearAnimation", f"arms_{arm_id}")
        except KeyError:
            continue
        for side in ("R", "L"):
            for seg_name in ("upper", "forearm", "hand"):
                add_solo_id_key(an, arm_solo_ids[(side, seg_name)], arm_item_node_ids[(side, seg_name, arm_id)])
        # Hide LeftArm elbow & wrist brass pins cleanly when accordion_boxing_arm replaces LeftArm!
        add_double_track(an, left_ew_pins_id, 18, [(0, 0.0 if arm_id == "accordion_boxing_arm" else 1.0, "hold", None)], ids)

    for leg_id in ("spats", "talons", "coils", "pistons", "penny_farthing_legs", "pogo_spring_legs", "circus_stilts"):
        try:
            an = find_by_name(candidate_ab, "LinearAnimation", f"legs_{leg_id}")
        except KeyError:
            continue
        resolved_leg = leg_id if leg_id in ("spats", "talons", "coils", "pistons") else "spats"
        for side in ("R", "L"):
            for seg_name in ("thigh", "shin", "foot"):
                add_solo_id_key(an, leg_solo_ids[(side, seg_name)], leg_item_node_ids[(side, seg_name, resolved_leg)])

    # -------------------------------------------------------------------------
    # 7. Wire ALL 7 `outfit_harm_*` animations to harmonize rigid sleeves & piston trousers!
    # -------------------------------------------------------------------------
    for outfit_id, slv_col in OUTFIT_SLEEVE_COLORS.items():
        try:
            hanim = find_by_name(candidate_ab, "LinearAnimation", f"outfit_harm_{outfit_id}")
        except KeyError:
            continue
        for sc_id, arm_id in arm_harm_targets:
            cval = "00FFFFFF" if ARM_NATIVE_OUTFIT[arm_id] == outfit_id else slv_col
            ko = ET.SubElement(hanim, "KeyedObject", {"objectId": sc_id, "id": ids.next()})
            kp = ET.SubElement(ko, "KeyedProperty", {"propertyKey": "37", "id": ids.next()})
            ET.SubElement(kp, "KeyFrameColor", {"value": cval, "frame": "0", "interpolationType": "hold", "id": ids.next()})
        pcol = OUTFIT_PISTON_TROUSER_COLORS[outfit_id]
        for sc_id in leg_harm_targets:
            ko = ET.SubElement(hanim, "KeyedObject", {"objectId": sc_id, "id": ids.next()})
            kp = ET.SubElement(ko, "KeyedProperty", {"propertyKey": "37", "id": ids.next()})
            ET.SubElement(kp, "KeyFrameColor", {"value": pcol, "frame": "0", "interpolationType": "hold", "id": ids.next()})

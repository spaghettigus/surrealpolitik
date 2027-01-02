#!/usr/bin/env python3
"""Modular Rive Rig Compiler for Surrealpolitik (`Assets/RiveSrc/candidate/`).

Reads `rig_manifest.json` (schema v4) and deterministically compiles the Looney Tunes
rubber-hose facial/FX architecture, expressive 4-shape syllable cycles, bouncy 15-bone
dances/emotes with secondary follow-through, and hand-inked wearables into `scene.rml`
(100% idempotent — consecutive runs produce identical output):

1. Reusable Rive Component Artboards (`isComponent="true"`, `originX=0.5`, `originY=0.5`,
   `clip="false"`) bound to nested `LooneyFaceVM` (`CandidateVM.face`, `componentProps="1"`):
   - `LooneyEyesComponent` (`FaceSpeciesOffset`, over head & under glasses/hats):
     * Squash-and-stretch blink anticipation (`scaleX` + `scaleY`, species-tinted + `headTint`).
     * Asymmetric cocky raised brow + heavy angled half-lids + live gaze-tracked side-eye pupils (`smug`).
     * Two-beat Tex Avery bulging double-take eye-pop + quivering gaze-tracked pupils (`shocked` & `loseWince`).
     * Furrowed V-brow boiling glare + intense crimson-rimmed gaze-tracked pupils (`deadlock`).
     * Continuous 360-degree counter-spinning twinkling golden star pupils + happy cheek crescents (`victorious` & `winFlourish`).
     * Droopy sad arched eyebrows & tear-lids framing spinning dizzy spirals + glistening teardrop (`defeated`).
   - `CartoonFXComponent` (`FXSpeciesOffset`, front of `HeadBreath`, IN FRONT of hats & glasses):
     * 7 hand-inked double-stroked comic FX (`fx_speaking`, `fx_shout`, `fx_smug`, `fx_shock`,
       `fx_anger` twin teakettle steam clouds, `fx_dizzy` orbiting 3-star halo, `fx_spark` confetti arc).
2. Expressive Mouth & Lip-Flap Variety (all 4 species — Boar, Vulture, Octopus, Elephant):
   - `pose_speaking` (108f loop): 4-shape expressive syllable cycle (`speaking` wide O-shout,
     `smug` clipped consonant pinch, `idle` smug toothy grin, `victorious` dramatic cackle,
     `shocked` exclamation) paired with living persuasive arm/torso gestures.
   - `pose_victorious` (96f loop): triumphant 3-shape laughing cackle + proud chest bounce.
   - `pose_deadlock` (48f loop): furrowed clenched-teeth grimace + furious trembling chest puff.
   - `pose_defeated` (96f loop): trembling frown + heavy sighing defeated podium slump.
3. Bouncy 15-Bone Dances, Emotes & Smoother Pose Cross-Fades:
   - Cubic/elastic squash-and-stretch arcs + delayed secondary follow-through on hats (`HatPopOffset`),
     neckwear (`NeckLooneySway`), and coattails/capes (`TorsoTailsBackPivot`).
   - Upgraded Charleston knee-kicks, Ragtime high-strut, Speakeasy shimmy, Monocle-pop double-take,
     Teakettle blowoff, Gilded Cakewalk, plus new `vaudeville_cane_bow` and `cape_flourish_waltz`.
   - Silky 165ms `PoseLayer` cross-fade easing between sustained poses (95ms punchy snap into shocks).
"""
from __future__ import annotations

import argparse
import copy
import json
import math
import xml.etree.ElementTree as ET
from pathlib import Path

import compile_modular_head_v8 as v8head
import compile_v10_living_marionette as v10living
import compile_v10_wave2_collage as v10wave2
import compile_v10_wave2b_hybrid as v10wave2b
import compile_v12_wave2_promotion as v12promo
import compile_v12_body_builds as v12builds
import compile_v12_living_boss_wearables as v12bossw
import compile_v13_splitpin_limbs as v13limbs
import compile_v14_living_wearables as v14wear
import compile_v14_torso_pins as v14torso
import compile_v14_boss_gags as v14bossgags
import compile_v14_season2_preview as v14s2prev

RIG_DIR = Path(__file__).resolve().parent
MANIFEST_PATH = RIG_DIR / "rig_manifest.json"
SCENE_PATH = RIG_DIR / "scene.rml"

GEN_ARTBOARD_NAMES = {"LooneyEyesComponent", "CartoonFXComponent"}
GEN_VM_NAMES = {"LooneyFaceVM"}
GEN_ENUM_NAMES = {"EyewearProfileKind", "HatProfileKind", "HairProfileKind"}
GEN_PROFILE_PROP_NAMES = {"eyewearProfile", "hatProfile", "hairProfile"}
GEN_TRIGGER_PROP_NAMES = {"flipFlopWince", "convictionClash", "authenticMirror", "pollSweepWin"}
GEN_CONVERTER_NAMES = {"GazeXToPixels", "GazeYToPixels"}
GEN_LAYER_NAMES = {
    "LooneyHeadLayer",
    "LooneyAccessoryLayer",
    "VaudevilleCaneLayer",
    "CampaignGavelLayer",
    "AuthenticMirrorLayer",
    "ExtraGazetteLayer",
    "SpeciesIdleLayer",
    "EyewearClearanceLayer",
    "HatBrimClearanceLayer",
    "HairHatFitLayer",
    "FXHatClearanceLayer",
    "ElephantEarSyncLayer",
    "ReduceMotionPoseLayer",
    "V6SignatureReactionLayer",
    "V6HeadAccReactionLayer",
    "OutfitHarmonizeLayer",
    "V10SecondaryPhysicsLayer",
    "V10PaperFlexShadowLayer",
    "V10RansomFXPoseLayer",
    "V10RansomFXReactLayer",
    "V10RansomUnmirrorLayer",
    "V10MuzzleDepthLayer",
    "V10W2BPreviewLayer",
}
GEN_ANIM_PREFIXES = (
    "looney_head_",
    "looney_acc_",
    "cane_",
    "gavel_",
    "hand_mirror_",
    "gazette_",
    "species_idle_",
    "eyewear_clr_",
    "hat_brim_",
    "hat_hair_",
    "fx_hat_",
    "ear_sync_",
    "rm_pose_",
    "v6_react_",
    "outfit_harm_",
    "v10_sec_",
    "v10_pflex_",
    "v10_rfx_",
    "v10_muzzle_",
    "v10_w2b_",
)
GEN_ID_FLOOR = 60000
SMOOTHED_EMOTE_ANIMS = (
    "dance_ragtime_strut",
    "dance_speakeasy_shimmy",
    "dance_gentle_sway",
    "celeb_hat_flourish",
    "celeb_grand_encore",
    "react_dramatic_faint",
)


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
    cand_vm_strip = find_by_name(root, "ViewModel", "CandidateVM")
    cand_inst_strip = cand_vm_strip.find("ViewModelInstance")
    assert cand_inst_strip is not None
    v14s2prev.strip_v14_season2_preview(root, candidate_ab, find_by_name, find_parent)
    v14bossgags.strip_v14_boss_gags(root, candidate_ab, find_parent)
    v14torso.strip_v14_torso_pins(candidate_ab, find_parent)
    v14wear.strip_v14_living_wearables(root, candidate_ab, find_parent)
    v12builds.strip_v12_body_builds(root, candidate_ab, find_by_name, find_parent)
    v13limbs.strip_v13_splitpin_limbs(root, candidate_ab, find_parent)
    v12bossw.strip_v12_living_boss_wearables(candidate_ab, find_parent)
    v12promo.strip_v12_wave2_promotion_blocks(root, candidate_ab, find_by_name, find_parent)
    v10wave2b.strip_v10_wave2b_blocks(root, candidate_ab, cand_vm_strip, cand_inst_strip, find_parent)
    v8head.strip_v8_blocks(root, candidate_ab, find_by_name, find_parent)
    v10living.strip_v10_blocks(root, candidate_ab, find_parent)
    v10wave2.strip_v10_wave2_blocks(root, candidate_ab, find_parent)
    extra_wearables = manifest.get("extraWearables", [])
    extra_emotes = manifest.get("extraEmotes", [])
    extra_asset_names = {w["assetName"] for w in extra_wearables} | {"boar_ears_front", "elephant_ears_front"}

    for child in list(root):
        nm = child.get("name", "")
        if child.tag in ("Artboard", "ComponentAsset") and nm in GEN_ARTBOARD_NAMES:
            root.remove(child)
        elif child.tag == "ViewModel" and nm in GEN_VM_NAMES:
            root.remove(child)
        elif child.tag == "DataEnumCustom" and nm in GEN_ENUM_NAMES:
            root.remove(child)
        elif child.tag == "DataConverterRangeMapper" and nm in GEN_CONVERTER_NAMES:
            root.remove(child)
        elif child.tag == "ImageAsset" and nm in extra_asset_names:
            root.remove(child)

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

    # Cleanly strip optional `--include-neck-none` (`body == none`) artifacts for 100% idempotence
    body_en = find_by_name(root, "DataEnumCustom", "BodyKind")
    for v in list(body_en.findall("DataEnumValue")):
        if v.get("key") == "none":
            body_en.remove(v)
    for solo_nm, node_nm in (("NeckwearFrontSolo", "NeckFront_none"), ("NeckRuffBackSolo", "NeckBack_none")):
        s_el = find_by_name(candidate_ab, "Solo", solo_nm)
        for ch in list(s_el):
            if ch.get("name") == node_nm:
                s_el.remove(ch)

    cand_vm = find_by_name(root, "ViewModel", "CandidateVM")
    stripped_prop_ids: set[str] = set()
    for ch in list(cand_vm):
        if (
            (ch.tag == "ViewModelPropertyViewModel" and ch.get("name") == "face")
            or (ch.tag == "ViewModelPropertyEnumCustom" and ch.get("name") in GEN_PROFILE_PROP_NAMES)
            or (ch.tag == "ViewModelPropertyTrigger" and ch.get("name") in GEN_TRIGGER_PROP_NAMES)
        ):
            if ch.get("id"):
                stripped_prop_ids.add(ch.get("id"))  # type: ignore[arg-type]
            cand_vm.remove(ch)
    for inst in cand_vm.findall("ViewModelInstance"):
        for ch in list(inst):
            if ch.get("viewModelPropertyId") in stripped_prop_ids:
                inst.remove(ch)

    for wrapper_name in (
        "HeadLooneySquash",
        "HatPopOffset",
        "HatHairFitOffset",
        "HatBrimOffset",
        "HairFrontHatTuckOffset",
        "GlassesPopOffset",
        "GlassesClearanceOffset",
        "FXHatClearance",
        "NeckLooneySway",
    ):
        found = [el for el in candidate_ab.iter("Node") if el.get("name") == wrapper_name]
        for wrapper in found:
            parent = find_parent(candidate_ab, wrapper)
            idx = list(parent).index(wrapper)
            children = list(wrapper)
            parent.remove(wrapper)
            for offset, ch in enumerate(children):
                parent.insert(idx + offset, ch)

    offset_ids = {
        el.get("id")
        for el in candidate_ab.iter()
        if el.get("name") in ("FaceSpeciesOffset", "FXSpeciesOffset", "HeadEarsFrontSolo", "HeadEarsFrontOffset", "ElephantEarsPoseOffset")
        and el.get("id")
    }
    for node in [
        el
        for el in candidate_ab.iter("Node")
        if el.get("name") in (
            "FaceSpeciesOffset",
            "FXSpeciesOffset",
            "HeadEarsFrontOffset",
            "VaudevilleCaneProp",
            "CampaignGavelProp",
            "AuthenticMirrorProp",
            "ExtraGazetteProp",
        )
    ]:
        parent = find_parent(candidate_ab, node)
        parent.remove(node)

    for sh in [el for el in candidate_ab.iter("Shape") if el.get("name", "").endswith("_OutfitHarm")]:
        find_parent(candidate_ab, sh).remove(sh)

    sm = find_by_name(candidate_ab, "StateMachine", "CandidateSM")
    extra_wearable_anim_names = {f"{w['slot']}_{w['id']}" for w in extra_wearables}
    extra_emote_anim_names = {e["animName"] for e in extra_emotes}
    strip_anim_names = extra_wearable_anim_names | extra_emote_anim_names | {"body_none"}
    strip_anim_ids = {
        a.get("id")
        for a in candidate_ab.findall("LinearAnimation")
        if a.get("name") in strip_anim_names and a.get("id")
    }

    slot_to_solo = {"hat": ("HatSolo", "Hat_"), "lapel": ("LapelSolo", "Lapel_"), "glasses": ("GlassesSolo", "Glasses_")}
    for w in extra_wearables:
        solo_name, prefix = slot_to_solo[w["slot"]]
        solo = find_by_name(candidate_ab, "Solo", solo_name)
        target_node_name = f"{prefix}{w['id']}"
        for ch in list(solo):
            if ch.get("name") == target_node_name:
                solo.remove(ch)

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
        if layer.get("name") in (
            "PoseLayer",
            "ArmsLayer",
            "LegsLayer",
            "BodyLayer",
            "OutfitLayer",
            "HairLayer",
            "HatLayer",
            "GlassesLayer",
            "LapelLayer",
        ):
            for st in list(layer.findall("AnimationState")):
                for tr in list(st.findall("StateTransition")):
                    st.remove(tr)
            any_st = layer.find("AnyState")
            if any_st is not None:
                for tr in list(any_st.findall("StateTransition")):
                    any_st.remove(tr)

    for anim in list(candidate_ab):
        if anim.tag == "LinearAnimation":
            nm = anim.get("name", "")
            if nm.startswith(GEN_ANIM_PREFIXES) or nm in strip_anim_names:
                candidate_ab.remove(anim)

    if offset_ids:
        for anim in candidate_ab.findall("LinearAnimation"):
            if anim.get("name", "").startswith("head_"):
                for ko in list(anim.findall("KeyedObject")):
                    if ko.get("objectId") in offset_ids:
                        anim.remove(ko)

    for node_name in manifest.get("upgradedSpritePlacements", {}):
        node = find_by_name(candidate_ab, "Node", node_name)
        for ch in list(node):
            if ch.tag == "Shape" and ch.get("name", "").startswith("SlotTint_"):
                node.remove(ch)

    for aname in SMOOTHED_EMOTE_ANIMS:
        anim = find_by_name(candidate_ab, "LinearAnimation", aname)
        for ko in anim.findall("KeyedObject"):
            for kp in ko.findall("KeyedProperty"):
                for kf in kp.findall("KeyFrameDouble"):
                    for ci in list(kf.findall("CubicEaseInterpolator")):
                        if (
                            (ci.get("x1") == "0.34" and ci.get("x2") == "0.66")
                            or (ci.get("x1") == "0.14" and ci.get("x2") == "0.24")
                            or (ci.get("x1") == "0.10" and ci.get("x2") == "0.20")
                            or (ci.get("x1") == "0.05" and ci.get("x2") == "0.15")
                        ):
                            kf.remove(ci)
                            kf.set("interpolationType", "linear")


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
    number_val: float | None = None,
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
    elif number_val is not None:
        bp = ET.SubElement(left, "BindablePropertyNumber", {"id": ids.next()})
        ET.SubElement(
            bp,
            "DataBindContext",
            {"sourcePathIds": left_path, "propertyKey": "636", "id": ids.next()},
        )
        ET.SubElement(
            cond,
            "TransitionValueNumberComparator",
            {"value": f"{number_val:.3f}", "id": ids.next()},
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
        attrs["enableExitTime"] = "true"
        attrs["exitTimeIsPercetange"] = "true"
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


def bind_gaze_xy(
    node: ET.Element, gaze_x_bind: str, gaze_y_bind: str, gaze_x_conv_id: str, gaze_y_conv_id: str, ids: IdGen
) -> None:
    ET.SubElement(
        node,
        "DataBindContext",
        {"sourcePathIds": gaze_x_bind, "propertyKey": "13", "converterId": gaze_x_conv_id, "id": ids.next()},
    )
    ET.SubElement(
        node,
        "DataBindContext",
        {"sourcePathIds": gaze_y_bind, "propertyKey": "14", "converterId": gaze_y_conv_id, "id": ids.next()},
    )


def build_looney_eyes_component(
    root: ET.Element,
    manifest: dict,
    face_vm_ids: dict[str, str],
    pose_value_ids: dict[str, str],
    gaze_x_conv_id: str,
    gaze_y_conv_id: str,
    ids: IdGen,
) -> tuple[str, str]:
    """Creates the minimal `LooneyEyesComponent` artboard + StateMachine shell, populated cleanly
    in a single pass by `compile_vector_face_v9.rebuild_vector_looney_eyes_component`."""
    del pose_value_ids, gaze_x_conv_id, gaze_y_conv_id
    cfg = manifest["components"]["eyesComponent"]
    w, h = float(cfg["width"]), float(cfg["height"])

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
    ET.SubElement(ab, "StateMachine", {"name": cfg["stateMachine"], "id": sm_id})
    ET.SubElement(root, "ComponentAsset", {"artboardId": ab_id, "name": cfg["name"], "id": ids.next()})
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

    # 1920s Broadsheet Cutout CartoonFX palette & paper-scrap helper (Option A 2px rims + crosshatching + cast shadows!)
    FX_INK = "FF1C1713"
    FX_PAPER = "FFF5EDDA"
    FX_PAPER_RIM = "FFFAF2DE"
    FX_SCRAP_EDGE = "FF4E4235"
    FX_SHADOW = "561C1713"
    FX_GOLD = "FFE0AE3E"
    FX_GOLD_HI = "FFF7DF8A"
    FX_VERMILION = "FFC63A2B"
    FX_SLATE_BLUE = "FF7BAAC2"
    FX_TEAL = "FF367767"
    FX_CLOUD = "FFF2E8D0"

    def expand_poly_fx(pts: list[tuple[float, float]], pad: float = 2.6) -> list[tuple[float, float]]:
        cx_p = sum(p[0] for p in pts) / len(pts)
        cy_p = sum(p[1] for p in pts) / len(pts)
        out: list[tuple[float, float]] = []
        for px, py in pts:
            vx, vy = px - cx_p, py - cy_p
            ln = math.hypot(vx, vy) or 1.0
            out.append((px + (vx / ln) * pad, py + (vy / ln) * pad))
        return out

    def add_cutout_fx_poly(
        parent: ET.Element,
        name: str,
        pts: list[tuple[float, float]],
        fill_color: str,
        x: float = 0.0,
        y: float = 0.0,
        stroke_w: float = 1.9,
        rim_pad: float = 2.6,
        hatches: list[tuple[float, float, float, float]] | None = None,
    ) -> None:
        """Draws one tactile 1920s broadsheet cutout FX scrap (front-to-back):
        copperplate crosshatch ticks -> fine-inked engraved shape -> 2px Option A paper rim -> cast shadow."""
        if hatches:
            for hi, (hx0, hy0, hx1, hy1) in enumerate(hatches):
                add_polygon_shape(parent, f"{name}_H{hi}", [(hx0, hy0), (hx1, hy1)], ids, stroke_color=FX_INK, stroke_width=1.05, closed=False, x=x, y=y)
        add_polygon_shape(parent, name, pts, ids, fill_color=fill_color, stroke_color=FX_INK, stroke_width=stroke_w, x=x, y=y)
        rim = expand_poly_fx(pts, rim_pad)
        add_polygon_shape(parent, f"{name}_Rim", rim, ids, fill_color=FX_PAPER_RIM, stroke_color=FX_SCRAP_EDGE, stroke_width=0.95, x=x, y=y)
        add_polygon_shape(parent, f"{name}_Shd", rim, ids, fill_color=FX_SHADOW, stroke_color=None, x=x + 2.2, y=y + 2.8)

    # 1. Speaking Rhetoric Shards (hand-cut broadsheet speech-wedge scraps with Option A 2px rims & cast shadows!)
    speak_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx - 102.0:.1f}", "y": f"{cy + 46.0:.1f}", "opacity": "0.0", "scaleX": "0.5", "scaleY": "0.5", "name": "SpeakTicksRoot", "id": ids.next()},
    )
    speak_id = speak_root.get("id")
    assert speak_id
    for idx, wedge in enumerate([
        [(1.0, -9.0), (-21.0, -23.0), (-24.0, -17.0), (-2.0, -5.0)],
        [(-3.0, 0.0), (-28.0, 0.5), (-27.0, 6.5), (-3.0, 4.5)],
        [(1.0, 12.0), (-21.0, 22.0), (-18.0, 27.5), (3.0, 16.0)],
    ]):
        add_cutout_fx_poly(speak_root, f"SpeakShard_{idx}", wedge, FX_GOLD_HI, stroke_w=1.7, rim_pad=2.2)

    # 2. Explosive Broadsheet Shout Burst + Crosshatched Megaphone Sound-Wave Cutouts
    shout_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx - 104.0:.1f}", "y": f"{cy + 42.0:.1f}", "opacity": "0.0", "scaleX": "0.2", "scaleY": "0.2", "name": "ShoutBurstRoot", "id": ids.next()},
    )
    shout_id = shout_root.get("id")
    assert shout_id
    for idx, shard in enumerate([
        [(-3.0, -20.0), (-36.0, -47.0), (-41.0, -41.0), (-7.0, -16.0)],
        [(-9.0, -9.0), (-47.0, -21.0), (-49.0, -14.0), (-11.0, -4.0)],
        [(-11.0, 2.0), (-54.0, 3.0), (-53.0, 10.0), (-11.0, 7.5)],
        [(-9.0, 16.0), (-46.0, 25.0), (-42.0, 32.0), (-6.0, 21.0)],
        [(-3.0, 28.0), (-35.0, 48.0), (-30.0, 53.0), (0.0, 32.0)],
    ]):
        add_cutout_fx_poly(shout_root, f"ShoutShard_{idx}", shard, FX_GOLD_HI if idx % 2 == 0 else FX_VERMILION, stroke_w=1.8, rim_pad=2.3)
    add_cutout_fx_poly(
        shout_root,
        "ShoutWaveInner",
        [(-24.0, -24.0), (-36.0, -8.0), (-38.0, 6.0), (-33.0, 20.0), (-22.0, 30.0), (-27.0, 24.0), (-32.0, 6.0), (-30.0, -8.0)],
        FX_VERMILION,
        stroke_w=1.6,
        rim_pad=2.0,
    )

    # 3. Smug Crosshatched Brass-Foil Engraving Star Cutout (floats cleanly in open air clear of ears & hats!)
    smug_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx + 114.0:.1f}", "y": f"{cy - 58.0:.1f}", "opacity": "0.0", "scaleX": "0.2", "scaleY": "0.2", "name": "SmugGleamRoot", "id": ids.next()},
    )
    smug_id = smug_root.get("id")
    assert smug_id
    add_cutout_fx_poly(
        smug_root, "SmugStarBig", star4_points(outer_r=17.5, inner_r=4.6), FX_GOLD_HI, stroke_w=1.8, rim_pad=2.4,
        hatches=[(-4.0, -2.0, 4.0, -2.0), (-3.0, 2.0, 3.0, 2.0)],
    )
    add_cutout_fx_poly(
        smug_root, "SmugStarSmall", star4_points(outer_r=9.0, inner_r=2.6), FX_GOLD, x=21.0, y=-19.0, stroke_w=1.5, rim_pad=2.0
    )

    # 4. Tex Avery Broadsheet Shock FX: Crosshatched Lightning Cutouts + Engraved Sweat Drops + Paper Speed Strips
    shock_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx:.1f}", "y": f"{cy:.1f}", "opacity": "0.0", "scaleX": "0.2", "scaleY": "0.2", "name": "ShockFXRoot", "id": ids.next()},
    )
    shock_id = shock_root.get("id")
    assert shock_id
    sweat_node = ET.SubElement(
        shock_root, "Node", {"x": "78.0", "y": "-8.0", "name": "SweatArcNode", "id": ids.next()}
    )
    sweat_id = sweat_node.get("id")
    assert sweat_id
    drop_pts = [(0.0, -16.0), (9.0, 2.0), (7.0, 12.0), (0.0, 15.0), (-7.0, 12.0), (-9.0, 2.0)]
    add_ellipse_shape(sweat_node, "SweatShine", 3.2, 6.2, ids, x=-2.8, y=2.0, fill_color=FX_PAPER)
    add_cutout_fx_poly(
        sweat_node, "SweatDropMain", drop_pts, FX_SLATE_BLUE, stroke_w=1.9, rim_pad=2.4,
        hatches=[(2.0, 3.0, 6.5, 6.5), (0.5, 7.5, 5.5, 10.5)],
    )
    mini_drop = [(0.0, -7.5), (4.8, 1.0), (3.4, 6.2), (0.0, 7.8), (-3.4, 6.2), (-4.8, 1.0)]
    add_cutout_fx_poly(sweat_node, "SweatMini1", mini_drop, FX_SLATE_BLUE, x=22.0, y=-18.0, stroke_w=1.6, rim_pad=2.0)
    add_cutout_fx_poly(sweat_node, "SweatMini2", mini_drop, FX_SLATE_BLUE, x=28.0, y=12.0, stroke_w=1.5, rim_pad=2.0)

    bolt_main = [(76.0, -52.0), (104.0, -86.0), (91.0, -80.0), (120.0, -120.0), (88.0, -90.0), (101.0, -90.0)]
    add_cutout_fx_poly(
        shock_root, "ShockBoltMain", bolt_main, FX_GOLD, stroke_w=1.9, rim_pad=2.6,
        hatches=[(88.0, -72.0, 96.0, -76.0), (94.0, -86.0, 104.0, -92.0)],
    )
    bolt_side = [(-78.0, -48.0), (-104.0, -78.0), (-91.0, -74.0), (-114.0, -106.0), (-86.0, -80.0), (-97.0, -80.0)]
    add_cutout_fx_poly(
        shock_root, "ShockBoltLeft", bolt_side, FX_GOLD, stroke_w=1.8, rim_pad=2.5,
        hatches=[(-92.0, -68.0, -84.0, -72.0), (-100.0, -84.0, -92.0, -88.0)],
    )
    for idx, (lx, ly0, ly1) in enumerate([(-28.0, -54.0, -88.0), (6.0, -60.0, -98.0), (36.0, -52.0, -86.0)]):
        strip = [(lx - 2.2, ly0), (lx + 0.2, ly1), (lx + 4.0, ly1), (lx + 2.2, ly0)]
        add_cutout_fx_poly(shock_root, f"HatPopStrip_{idx}", strip, FX_PAPER, stroke_w=1.5, rim_pad=1.8)

    # 5. Deadlock Broadsheet Fury: Vermilion Woodcut Vein Stamp + Twin Crosshatched Newsprint Steam-Cloud Cutouts!
    anger_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx:.1f}", "y": f"{cy:.1f}", "opacity": "0.0", "name": "AngerVeinRoot", "id": ids.next()},
    )
    anger_id = anger_root.get("id")
    assert anger_id
    vein_node = ET.SubElement(
        anger_root, "Node", {"x": "78.0", "y": "-46.0", "scaleX": "1.0", "scaleY": "1.0", "name": "VeinPulseNode", "id": ids.next()}
    )
    vein_id = vein_node.get("id")
    assert vein_id
    for idx, pts in enumerate([
        [(-13.5, -4.2), (-4.2, -4.2), (-4.2, -13.5)],
        [(13.5, -4.2), (4.2, -4.2), (4.2, -13.5)],
        [(-13.5, 4.2), (-4.2, 4.2), (-4.2, 13.5)],
        [(13.5, 4.2), (4.2, 4.2), (4.2, 13.5)],
    ]):
        add_polygon_shape(vein_node, f"VeinArm_{idx}", pts, ids, stroke_color=FX_VERMILION, stroke_width=3.6, closed=False)
    # Faceted Option A paper scrap & cast shadow backing the vermilion woodcut anger stamp!
    vein_scrap = [(-17.5, -16.0), (1.0, -18.5), (17.5, -15.0), (18.5, 2.0), (16.5, 17.5), (-2.0, 18.5), (-18.0, 15.5), (-19.0, -1.0)]
    add_polygon_shape(vein_node, "VeinScrapPaper", vein_scrap, ids, fill_color=FX_PAPER_RIM, stroke_color=FX_SCRAP_EDGE, stroke_width=1.0)
    add_polygon_shape(vein_node, "VeinScrapShadow", vein_scrap, ids, fill_color=FX_SHADOW, stroke_color=None, x=2.2, y=2.8)

    cloud_big = cloud_puff_points(25.0, 18.0)
    cloud_small = cloud_puff_points(15.5, 11.5)
    cloud_hatches_l = [(-14.0, 6.0, -6.0, 12.0), (-6.0, 8.0, 2.0, 14.0), (2.0, 8.0, 10.0, 13.0), (10.0, 6.0, 17.0, 10.5)]
    cloud_hatches_r = [(-17.0, 6.0, -10.0, 10.5), (-10.0, 8.0, -2.0, 13.0), (-2.0, 8.0, 6.0, 14.0), (6.0, 6.0, 14.0, 12.0)]

    steam_l = ET.SubElement(
        anger_root, "Node", {"x": "-92.0", "y": "-18.0", "scaleX": "0.7", "scaleY": "0.7", "name": "SteamLeftNode", "id": ids.next()}
    )
    steam_l_id = steam_l.get("id")
    assert steam_l_id
    add_cutout_fx_poly(steam_l, "SteamPuffL1", cloud_big, FX_CLOUD, x=-18.0, y=-12.0, stroke_w=2.0, rim_pad=2.6, hatches=cloud_hatches_l)
    add_cutout_fx_poly(steam_l, "SteamPuffL2", cloud_small, FX_PAPER, x=8.0, y=4.0, stroke_w=1.8, rim_pad=2.2, hatches=[(-6.0, 4.0, 0.0, 8.0), (1.0, 4.0, 7.0, 7.5)])
    add_polygon_shape(steam_l, "SteamJetL", [(20.0, 10.0), (4.0, 2.0)], ids, stroke_color=FX_INK, stroke_width=2.0, closed=False)

    steam_r = ET.SubElement(
        anger_root, "Node", {"x": "94.0", "y": "-12.0", "scaleX": "0.7", "scaleY": "0.7", "name": "SteamRightNode", "id": ids.next()}
    )
    steam_r_id = steam_r.get("id")
    assert steam_r_id
    add_cutout_fx_poly(steam_r, "SteamPuffR1", cloud_big, FX_CLOUD, x=20.0, y=-14.0, stroke_w=2.0, rim_pad=2.6, hatches=cloud_hatches_r)
    add_cutout_fx_poly(steam_r, "SteamPuffR2", cloud_small, FX_PAPER, x=-6.0, y=4.0, stroke_w=1.8, rim_pad=2.2, hatches=[(-7.0, 4.0, -1.0, 7.5), (0.0, 4.0, 6.0, 8.0)])
    add_polygon_shape(steam_r, "SteamJetR", [(-18.0, 10.0), (-2.0, 2.0)], ids, stroke_color=FX_INK, stroke_width=2.0, closed=False)

    # 6. Defeated Broadsheet Cutout Orbiting 3-Star Dizzy Halo
    dizzy_fx_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx:.1f}", "y": f"{cy - 114.0:.1f}", "opacity": "0.0", "name": "DizzyHaloRoot", "id": ids.next()},
    )
    dizzy_fx_id = dizzy_fx_root.get("id")
    assert dizzy_fx_id
    halo_star_ids: list[str] = []
    for idx, (r_out, r_in, col) in enumerate([
        (15.0, 6.4, FX_GOLD),
        (12.5, 5.2, FX_GOLD_HI),
        (11.5, 4.8, FX_PAPER),
    ]):
        sn = ET.SubElement(
            dizzy_fx_root, "Node", {"x": "0", "y": "0", "name": f"HaloStar_{idx}", "id": ids.next()}
        )
        halo_star_ids.append(sn.get("id"))  # type: ignore[arg-type]
        add_cutout_fx_poly(
            sn, f"HaloStarShape_{idx}", star5_points(outer_r=r_out, inner_r=r_in), col, stroke_w=1.8, rim_pad=2.4,
            hatches=[(-4.0, -1.5, 4.0, 2.5), (-3.0, 3.0, 3.5, -1.5)],
        )
    # Fine etched double-rule engraving orbit behind the orbiting paper star cutouts
    add_ellipse_shape(dizzy_fx_root, "DizzyOrbitRingCore", 142.0, 34.0, ids, stroke_color=FX_PAPER, stroke_width=1.4, opacity=0.72)
    add_ellipse_shape(dizzy_fx_root, "DizzyOrbitRing", 142.0, 34.0, ids, stroke_color=FX_INK, stroke_width=2.6, opacity=0.65)

    # 7. Victorious Broadsheet Cutout Crown Stars + Snipped Confetti Scraps
    spark_root = ET.SubElement(
        ab,
        "Node",
        {"x": f"{cx:.1f}", "y": f"{cy - 98.0:.1f}", "opacity": "0.0", "scaleX": "0.2", "scaleY": "0.2", "name": "VictorySparklesRoot", "id": ids.next()},
    )
    spark_id = spark_root.get("id")
    assert spark_id
    for idx, (sx, sy, rad) in enumerate([
        (-88.0, 26.0, 14.5),
        (-36.0, -14.0, 18.0),
        (36.0, -18.0, 16.0),
        (92.0, 22.0, 14.0),
    ]):
        add_cutout_fx_poly(
            spark_root, f"CrownStar_{idx}", star4_points(outer_r=rad, inner_r=rad * 0.32), FX_GOLD if idx % 2 == 0 else FX_GOLD_HI,
            x=sx, y=sy, stroke_w=1.8, rim_pad=2.4, hatches=[(-3.5, -1.0, 3.5, 1.5)],
        )
    diamond = [(0.0, -9.0), (7.0, 0.0), (0.0, 9.0), (-7.0, 0.0)]
    add_cutout_fx_poly(spark_root, "ConfettiRuby", diamond, FX_VERMILION, x=-64.0, y=-6.0, stroke_w=1.6, rim_pad=2.2)
    add_cutout_fx_poly(spark_root, "ConfettiTeal", diamond, FX_TEAL, x=68.0, y=-8.0, stroke_w=1.6, rim_pad=2.2)

    # 8. RuleSet v6 Flip-Flop Scandal Cutout (`!?` Newspaper Headline Scrap + Twin Scandal Bolts!)
    flipflop_root = ET.SubElement(
        ab, "Node", {"x": f"{cx:.1f}", "y": f"{cy - 142.0:.1f}", "opacity": "0.0", "name": "FX_FlipFlop", "id": ids.next()}
    )
    flipflop_id = flipflop_root.get("id")
    assert flipflop_id
    # Bold vermilion `!` exclamation cutout bar + dot (left of headline scrap)
    add_cutout_fx_poly(
        flipflop_root, "FlipExclBar",
        [(-28.0, -34.0), (-14.0, -36.0), (-17.0, -2.0), (-25.0, -2.0)],
        FX_VERMILION, stroke_w=1.8, rim_pad=2.4,
    )
    add_cutout_fx_poly(
        flipflop_root, "FlipExclDot",
        [(-25.0, 4.0), (-16.0, 4.0), (-15.0, 14.0), (-26.0, 14.0)],
        FX_VERMILION, stroke_w=1.7, rim_pad=2.2,
    )
    # Bold gold `?` scandal hook + dot (right of headline scrap)
    add_cutout_fx_poly(
        flipflop_root, "FlipQHook",
        [(4.0, -26.0), (14.0, -36.0), (30.0, -34.0), (34.0, -20.0), (22.0, -10.0), (20.0, -2.0), (12.0, -2.0), (13.0, -14.0), (22.0, -20.0), (20.0, -26.0), (12.0, -26.0), (10.0, -20.0)],
        FX_GOLD_HI, stroke_w=1.8, rim_pad=2.4,
    )
    add_cutout_fx_poly(
        flipflop_root, "FlipQDot",
        [(11.0, 4.0), (20.0, 4.0), (21.0, 14.0), (10.0, 14.0)],
        FX_GOLD_HI, stroke_w=1.7, rim_pad=2.2,
    )
    # Scandal zigzag bolts flanking the interrobang
    add_cutout_fx_poly(
        flipflop_root, "FlipBoltL",
        [(-76.0, -18.0), (-58.0, -6.0), (-64.0, 2.0), (-46.0, 16.0), (-62.0, 8.0), (-56.0, 0.0)],
        FX_GOLD_HI, stroke_w=1.6, rim_pad=2.2,
    )
    add_cutout_fx_poly(
        flipflop_root, "FlipBoltR",
        [(76.0, -18.0), (58.0, -6.0), (64.0, 2.0), (46.0, 16.0), (62.0, 8.0), (56.0, 0.0)],
        FX_VERMILION, stroke_w=1.6, rim_pad=2.2,
    )

    # 9. RuleSet v6 Conviction Clash Starburst (Crossed Broadsheet Impact Wedges + Gavel Sparks!)
    clash_root = ET.SubElement(
        ab, "Node", {"x": f"{cx:.1f}", "y": f"{cy - 122.0:.1f}", "opacity": "0.0", "name": "FX_ConvictionClash", "id": ids.next()}
    )
    clash_id = clash_root.get("id")
    assert clash_id
    # Crossed broadsheet collision starburst (bold gold & vermilion woodcut shards!)
    clash_rays = [
        [(-14.0, -8.0), (-86.0, -34.0), (-74.0, -10.0), (-14.0, 2.0)],
        [(14.0, -8.0), (86.0, -34.0), (74.0, -10.0), (14.0, 2.0)],
        [(-8.0, -14.0), (-26.0, -56.0), (-4.0, -44.0), (0.0, -14.0)],
        [(8.0, -14.0), (26.0, -56.0), (4.0, -44.0), (0.0, -14.0)],
        [(-14.0, 4.0), (-74.0, 18.0), (-64.0, 32.0), (-10.0, 12.0)],
        [(14.0, 4.0), (74.0, 18.0), (64.0, 32.0), (10.0, 12.0)],
    ]
    for idx_c, ray in enumerate(clash_rays):
        add_cutout_fx_poly(
            clash_root,
            f"ClashRay_{idx_c}",
            ray,
            FX_VERMILION if idx_c % 2 == 0 else FX_GOLD_HI,
            stroke_w=1.8,
            rim_pad=2.4,
        )
    add_cutout_fx_poly(
        clash_root,
        "ClashCenterStar",
        [
            (
                math.cos(i * math.pi / 8.0 - math.pi / 2.0) * (28.0 if i % 2 == 0 else 13.0),
                math.sin(i * math.pi / 8.0 - math.pi / 2.0) * (28.0 if i % 2 == 0 else 13.0),
            )
            for i in range(16)
        ],
        FX_GOLD_HI,
        stroke_w=2.0,
        rim_pad=2.6,
        hatches=[(-10.0, -8.0, 10.0, 8.0), (-10.0, 8.0, 10.0, -8.0)],
    )

    # 10. RuleSet v6 Authentic Mirror (+1%) Broadsheet Rosette & Woodcut `+1%` Cutout Scrap!
    # Positioned left-flanking the candidate's head (`cx - 116, cy - 22`) so it balances the Antique Brass
    # Hand-Mirror held on the right and NEVER collides with tall crowns (`top_hat`, `opera_crown`, `surreal_birdcage`)!
    mirror_fx_root = ET.SubElement(
        ab, "Node", {"x": f"{cx - 116.0:.1f}", "y": f"{cy - 22.0:.1f}", "opacity": "0.0", "name": "FX_AuthenticMirror", "id": ids.next()}
    )
    mirror_fx_id = mirror_fx_root.get("id")
    assert mirror_fx_id
    # Woodcut `+` glyph (crisp gleaming gold cutout)
    add_cutout_fx_poly(
        mirror_fx_root, "MirrorPlusV",
        [(-34.0, -11.0), (-27.0, -11.0), (-27.0, 11.0), (-34.0, 11.0)],
        FX_GOLD_HI, stroke_w=1.5, rim_pad=1.5,
    )
    add_cutout_fx_poly(
        mirror_fx_root, "MirrorPlusH",
        [(-42.0, -3.5), (-19.0, -3.5), (-19.0, 3.5), (-42.0, 3.5)],
        FX_GOLD_HI, stroke_w=1.5, rim_pad=1.5,
    )
    # Woodcut serif `1` glyph
    add_cutout_fx_poly(
        mirror_fx_root, "MirrorOne",
        [(-12.0, -11.0), (-3.0, -18.0), (3.5, -18.0), (3.5, 12.0), (9.5, 12.0), (9.5, 18.0), (-10.0, 18.0), (-10.0, 12.0), (-4.0, 12.0), (-4.0, -8.0), (-10.5, -5.5)],
        FX_GOLD_HI, stroke_w=1.6, rim_pad=1.6,
    )
    # Woodcut `%` slash + twin dots
    add_cutout_fx_poly(
        mirror_fx_root, "MirrorPctSlash",
        [(32.0, -17.0), (38.0, -13.5), (22.0, 17.0), (16.0, 13.5)],
        FX_GOLD_HI, stroke_w=1.5, rim_pad=1.5,
    )
    add_cutout_fx_poly(
        mirror_fx_root, "MirrorPctDotTop",
        [(15.0, -15.0), (22.0, -15.0), (23.5, -8.0), (16.5, -6.5)],
        FX_GOLD_HI, stroke_w=1.4, rim_pad=1.3,
    )
    add_cutout_fx_poly(
        mirror_fx_root, "MirrorPctDotBot",
        [(31.0, 6.5), (38.0, 6.5), (39.5, 13.5), (32.5, 15.0)],
        FX_GOLD_HI, stroke_w=1.4, rim_pad=1.3,
    )
    # Flanking mirror-glint 4-point brass sparkles
    glint_star = [
        (0.0, -15.0), (3.8, -3.8), (15.0, 0.0), (3.8, 3.8),
        (0.0, 15.0), (-3.8, 3.8), (-15.0, 0.0), (-3.8, -3.8),
    ]
    add_cutout_fx_poly(mirror_fx_root, "MirrorGlintL", glint_star, FX_GOLD_HI, x=-62.0, y=-24.0, stroke_w=1.4, rim_pad=1.8)
    add_cutout_fx_poly(mirror_fx_root, "MirrorGlintR", glint_star, FX_GOLD_HI, x=56.0, y=22.0, stroke_w=1.4, rim_pad=1.8)
    # Emerald notched vaudeville ribbon backing (placed LAST so glyphs sit crisply in front!)
    add_cutout_fx_poly(
        mirror_fx_root, "MirrorRibbonBack",
        [(-54.0, -24.0), (48.0, -24.0), (57.0, -14.0), (57.0, 14.0), (48.0, 24.0), (-54.0, 24.0), (-63.0, 14.0), (-63.0, -14.0)],
        FX_TEAL, stroke_w=2.0, rim_pad=2.6,
        hatches=[(-52.0, -18.5, 46.0, -18.5), (-52.0, 18.5, 46.0, 18.5)],
    )

    # 11. RuleSet v6 100% Poll Sweep Ticker-Tape Confetti & Sunburst!
    # Asymmetric composition: lush vermilion/gold/emerald sunburst & ticker-tape wings on the open LEFT flank
    # (`x = -84..-176`), and crisp crowning stars/confetti arching ABOVE-LEFT so the hoisted "EXTRA!"
    # broadsheet newspaper on the right stays 100% crisp and unobstructed!
    sweep_fx_root = ET.SubElement(
        ab, "Node", {"x": f"{cx:.1f}", "y": f"{cy - 28.0:.1f}", "opacity": "0.0", "name": "FX_PollSweep", "id": ids.next()}
    )
    sweep_fx_id = sweep_fx_root.get("id")
    assert sweep_fx_id
    # Fluttering broadsheet ticker-tape ribbons & pennant scraps (left flank + high crown arc clear of newspaper)
    add_cutout_fx_poly(
        sweep_fx_root, "SweepTapeL",
        [(-168.0, -34.0), (-132.0, -48.0), (-124.0, -30.0), (-160.0, -16.0)],
        FX_VERMILION, stroke_w=1.6, rim_pad=2.2,
    )
    add_cutout_fx_poly(
        sweep_fx_root, "SweepTapeLowL",
        [(-156.0, 20.0), (-122.0, 12.0), (-118.0, 28.0), (-152.0, 36.0)],
        FX_TEAL, stroke_w=1.6, rim_pad=2.2,
    )
    add_cutout_fx_poly(sweep_fx_root, "SweepDiaL", diamond, FX_GOLD_HI, x=-136.0, y=-4.0, stroke_w=1.6, rim_pad=2.2)
    add_cutout_fx_poly(sweep_fx_root, "SweepDiaCrown", diamond, FX_VERMILION, x=68.0, y=-62.0, stroke_w=1.6, rim_pad=2.2)
    add_cutout_fx_poly(sweep_fx_root, "SweepStarL", glint_star, FX_GOLD_HI, x=-112.0, y=-58.0, stroke_w=1.6, rim_pad=2.0)
    add_cutout_fx_poly(sweep_fx_root, "SweepStarLowL", glint_star, FX_TEAL, x=-174.0, y=4.0, stroke_w=1.5, rim_pad=1.9)
    add_cutout_fx_poly(sweep_fx_root, "SweepStarCrownR", glint_star, FX_GOLD_HI, x=98.0, y=-68.0, stroke_w=1.6, rim_pad=2.0)
    # Bold 1920s broadsheet election sunburst wedges on left flank + modest upper-right accent clear of paper!
    sweep_rays = [
        [(-84.0, -24.0), (-156.0, -64.0), (-144.0, -40.0), (-82.0, -12.0)],
        [(-92.0, -4.0), (-170.0, -12.0), (-164.0, 8.0), (-90.0, 8.0)],
        [(-86.0, 14.0), (-152.0, 44.0), (-140.0, 56.0), (-80.0, 24.0)],
        [(56.0, -48.0), (112.0, -82.0), (104.0, -62.0), (54.0, -36.0)],
    ]
    for idx_sw, sray in enumerate(sweep_rays):
        col_sw = FX_GOLD_HI if idx_sw % 3 == 0 else (FX_VERMILION if idx_sw % 3 == 1 else FX_TEAL)
        add_cutout_fx_poly(sweep_fx_root, f"SweepRay_{idx_sw}", sray, col_sw, stroke_w=1.7, rim_pad=2.3)

    all_fx = (
        ("speak", speak_id),
        ("shout", shout_id),
        ("smug", smug_id),
        ("shock", shock_id),
        ("anger", anger_id),
        ("dizzy", dizzy_fx_id),
        ("spark", spark_id),
        ("flipflop", flipflop_id),
        ("clash", clash_id),
        ("mirror", mirror_fx_id),
        ("sweep", sweep_fx_id),
    )

    def clear_fx(anim: ET.Element, active: str) -> None:
        for nm, oid in all_fx:
            if nm != active:
                add_double_track(anim, oid, 18, [(0, 0.0, "hold", None)], ids)

    anim_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "fx_idle", "id": ids.next()})
    clear_fx(anim_idle, "none")

    anim_speaking = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "36", "loopValue": "loop", "name": "fx_speaking", "id": ids.next()})
    clear_fx(anim_speaking, "speak")
    add_double_track(anim_speaking, speak_id, 18, [(0, 0.92, "cubic", (0.3, 0, 0.5, 1)), (9, 0.15, "cubic", (0.3, 0, 0.5, 1)), (18, 0.94, "cubic", (0.3, 0, 0.5, 1)), (27, 0.15, "cubic", (0.3, 0, 0.5, 1)), (36, 0.92, "linear", None)], ids)
    add_double_track(anim_speaking, speak_id, 16, [(0, 0.72, "cubic", (0.2, 0, 0.3, 1)), (6, 1.10, "cubic", (0.3, 0, 0.5, 1)), (18, 0.74, "cubic", (0.2, 0, 0.3, 1)), (24, 1.08, "cubic", (0.3, 0, 0.5, 1)), (36, 0.72, "linear", None)], ids)
    add_double_track(anim_speaking, speak_id, 17, [(0, 0.72, "cubic", (0.2, 0, 0.3, 1)), (6, 1.10, "cubic", (0.3, 0, 0.5, 1)), (18, 0.74, "cubic", (0.2, 0, 0.3, 1)), (24, 1.08, "cubic", (0.3, 0, 0.5, 1)), (36, 0.72, "linear", None)], ids)

    anim_shout = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "28", "loopValue": "oneShot", "name": "fx_shout", "id": ids.next()})
    clear_fx(anim_shout, "shout")
    add_double_track(anim_shout, shout_id, 18, [(0, 1.0, "hold", None), (20, 1.0, "cubic", (0.4, 0, 0.6, 1)), (28, 0.0, "hold", None)], ids)
    add_double_track(anim_shout, shout_id, 16, [(0, 0.25, "cubic", (0.1, 0, 0.2, 1)), (5, 1.34, "elastic", (1, 1.0, 0.28)), (28, 1.02, "linear", None)], ids)
    add_double_track(anim_shout, shout_id, 17, [(0, 0.25, "cubic", (0.1, 0, 0.2, 1)), (5, 1.34, "elastic", (1, 1.0, 0.28)), (28, 1.02, "linear", None)], ids)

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
    add_double_track(anim_anger, vein_id, 16, [(0, 0.84, "cubic", (0.2, 0, 0.4, 1)), (12, 1.28, "cubic", (0.4, 0, 0.6, 1)), (36, 0.84, "linear", None)], ids)
    add_double_track(anim_anger, vein_id, 17, [(0, 0.84, "cubic", (0.2, 0, 0.4, 1)), (12, 1.28, "cubic", (0.4, 0, 0.6, 1)), (36, 0.84, "linear", None)], ids)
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
            xs.append((f, ox, "linear", None))
            ys.append((f, oy, "linear", None))
            scales.append((f, sc, "linear", None))
            rots.append((f, (step / 8.0) * 6.2832 * (1.0 if idx % 2 == 0 else -1.0), "linear", None))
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

    # RuleSet v6 Signature One-Shot Cutout FX (`fx_flip_flop` & `fx_conviction_clash`)
    anim_flipflop = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "54", "loopValue": "oneShot", "name": "fx_flip_flop", "id": ids.next()})
    clear_fx(anim_flipflop, "flipflop")
    add_double_track(anim_flipflop, flipflop_id, 18, [(0, 1.0, "hold", None), (44, 1.0, "cubic", (0.4, 0, 0.6, 1)), (54, 0.0, "hold", None)], ids)
    add_double_track(anim_flipflop, flipflop_id, 16, [(0, 0.25, "cubic", (0.1, 0, 0.2, 1)), (7, 1.32, "elastic", (1, 1.0, 0.28)), (26, 1.16, "cubic", (0.14, 0, 0.24, 1)), (54, 1.0, "linear", None)], ids)
    add_double_track(anim_flipflop, flipflop_id, 17, [(0, 0.25, "cubic", (0.1, 0, 0.2, 1)), (7, 1.32, "elastic", (1, 1.0, 0.28)), (26, 1.16, "cubic", (0.14, 0, 0.24, 1)), (54, 1.0, "linear", None)], ids)
    add_double_track(anim_flipflop, flipflop_id, 15, [(0, -0.18, "cubic", (0.1, 0, 0.2, 1)), (12, 0.16, "cubic", (0.1, 0, 0.2, 1)), (24, -0.12, "cubic", (0.1, 0, 0.2, 1)), (42, 0.04, "linear", None)], ids)

    anim_clash = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "54", "loopValue": "oneShot", "name": "fx_conviction_clash", "id": ids.next()})
    clear_fx(anim_clash, "clash")
    add_double_track(anim_clash, clash_id, 18, [(0, 1.0, "hold", None), (44, 1.0, "cubic", (0.4, 0, 0.6, 1)), (54, 0.0, "hold", None)], ids)
    add_double_track(anim_clash, clash_id, 16, [(0, 0.20, "cubic", (0.1, 0, 0.2, 1)), (6, 1.38, "elastic", (1, 1.1, 0.26)), (26, 1.08, "cubic", (0.2, 0, 0.4, 1)), (54, 0.96, "linear", None)], ids)
    add_double_track(anim_clash, clash_id, 17, [(0, 0.20, "cubic", (0.1, 0, 0.2, 1)), (6, 1.38, "elastic", (1, 1.1, 0.26)), (26, 1.08, "cubic", (0.2, 0, 0.4, 1)), (54, 0.96, "linear", None)], ids)
    add_double_track(anim_clash, clash_id, 15, [(0, -0.10, "cubic", (0.1, 0, 0.2, 1)), (8, 0.12, "cubic", (0.1, 0, 0.2, 1)), (18, -0.06, "cubic", (0.2, 0, 0.4, 1)), (54, 0.0, "linear", None)], ids)

    # RuleSet v6 Authentic Mirror (+1%) & 100% Poll Sweep One-Shot Cutout FX!
    anim_mirror_fx = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "60", "loopValue": "oneShot", "name": "fx_authentic_mirror", "id": ids.next()})
    clear_fx(anim_mirror_fx, "mirror")
    add_double_track(anim_mirror_fx, mirror_fx_id, 18, [(0, 1.0, "hold", None), (48, 1.0, "cubic", (0.4, 0, 0.6, 1)), (60, 0.0, "hold", None)], ids)
    add_double_track(anim_mirror_fx, mirror_fx_id, 16, [(0, 0.24, "cubic", (0.1, 0, 0.2, 1)), (8, 1.24, "elastic", (1, 0.95, 0.30)), (32, 1.08, "cubic", (0.2, 0, 0.4, 1)), (60, 0.96, "linear", None)], ids)
    add_double_track(anim_mirror_fx, mirror_fx_id, 17, [(0, 0.24, "cubic", (0.1, 0, 0.2, 1)), (8, 1.24, "elastic", (1, 0.95, 0.30)), (32, 1.08, "cubic", (0.2, 0, 0.4, 1)), (60, 0.96, "linear", None)], ids)
    add_double_track(anim_mirror_fx, mirror_fx_id, 15, [(0, -0.10, "cubic", (0.2, 0, 0.4, 1)), (22, 0.07, "cubic", (0.2, 0, 0.4, 1)), (44, -0.05, "cubic", (0.3, 0, 0.5, 1)), (60, 0.0, "linear", None)], ids)

    anim_sweep_fx = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "66", "loopValue": "oneShot", "name": "fx_poll_sweep", "id": ids.next()})
    clear_fx(anim_sweep_fx, "sweep")
    add_double_track(anim_sweep_fx, sweep_fx_id, 18, [(0, 1.0, "hold", None), (54, 1.0, "cubic", (0.4, 0, 0.6, 1)), (66, 0.0, "hold", None)], ids)
    add_double_track(anim_sweep_fx, sweep_fx_id, 16, [(0, 0.22, "cubic", (0.1, 0, 0.2, 1)), (8, 1.32, "elastic", (1, 1.05, 0.28)), (36, 1.16, "cubic", (0.2, 0, 0.4, 1)), (66, 1.0, "linear", None)], ids)
    add_double_track(anim_sweep_fx, sweep_fx_id, 17, [(0, 0.22, "cubic", (0.1, 0, 0.2, 1)), (8, 1.32, "elastic", (1, 1.05, 0.28)), (36, 1.16, "cubic", (0.2, 0, 0.4, 1)), (66, 1.0, "linear", None)], ids)
    add_double_track(anim_sweep_fx, sweep_fx_id, 15, [(0, -0.08, "cubic", (0.2, 0, 0.4, 1)), (18, 0.09, "cubic", (0.2, 0, 0.4, 1)), (38, -0.07, "cubic", (0.2, 0, 0.4, 1)), (66, 0.0, "linear", None)], ids)

    # Static 1-frame Reduce-Motion cutout FX icons (zero motion/shake, crisp storytelling!)
    anim_rm_shock = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "fx_rm_shock", "id": ids.next()})
    clear_fx(anim_rm_shock, "shock")
    add_double_track(anim_rm_shock, shock_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(anim_rm_shock, shock_id, 16, [(0, 1.05, "hold", None)], ids)
    add_double_track(anim_rm_shock, shock_id, 17, [(0, 1.05, "hold", None)], ids)
    add_double_track(anim_rm_shock, sweat_id, 13, [(0, 82.0, "hold", None)], ids)
    add_double_track(anim_rm_shock, sweat_id, 14, [(0, -4.0, "hold", None)], ids)

    anim_rm_anger = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "fx_rm_anger", "id": ids.next()})
    clear_fx(anim_rm_anger, "anger")
    add_double_track(anim_rm_anger, anger_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(anim_rm_anger, vein_id, 16, [(0, 1.08, "hold", None)], ids)
    add_double_track(anim_rm_anger, vein_id, 17, [(0, 1.08, "hold", None)], ids)
    add_double_track(anim_rm_anger, steam_l_id, 13, [(0, -104.0, "hold", None)], ids)
    add_double_track(anim_rm_anger, steam_l_id, 14, [(0, -20.0, "hold", None)], ids)
    add_double_track(anim_rm_anger, steam_l_id, 16, [(0, 1.05, "hold", None)], ids)
    add_double_track(anim_rm_anger, steam_l_id, 17, [(0, 1.05, "hold", None)], ids)
    add_double_track(anim_rm_anger, steam_l_id, 18, [(0, 0.95, "hold", None)], ids)
    add_double_track(anim_rm_anger, steam_r_id, 13, [(0, 106.0, "hold", None)], ids)
    add_double_track(anim_rm_anger, steam_r_id, 14, [(0, -18.0, "hold", None)], ids)
    add_double_track(anim_rm_anger, steam_r_id, 16, [(0, 1.05, "hold", None)], ids)
    add_double_track(anim_rm_anger, steam_r_id, 17, [(0, 1.05, "hold", None)], ids)
    add_double_track(anim_rm_anger, steam_r_id, 18, [(0, 0.95, "hold", None)], ids)

    anim_rm_dizzy = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "fx_rm_dizzy", "id": ids.next()})
    clear_fx(anim_rm_dizzy, "dizzy")
    add_double_track(anim_rm_dizzy, dizzy_fx_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(anim_rm_dizzy, dizzy_fx_id, 14, [(0, cy - 116.0, "hold", None)], ids)
    for idx, sid in enumerate(halo_star_ids):
        ang = idx * (2.0 * math.pi / 3.0) + 0.4
        add_double_track(anim_rm_dizzy, sid, 13, [(0, math.cos(ang) * 68.0, "hold", None)], ids)
        add_double_track(anim_rm_dizzy, sid, 14, [(0, math.sin(ang) * 17.0, "hold", None)], ids)
        add_double_track(anim_rm_dizzy, sid, 16, [(0, 1.0, "hold", None)], ids)
        add_double_track(anim_rm_dizzy, sid, 17, [(0, 1.0, "hold", None)], ids)
        add_double_track(anim_rm_dizzy, sid, 15, [(0, 0.0, "hold", None)], ids)

    anim_rm_spark = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "fx_rm_spark", "id": ids.next()})
    clear_fx(anim_rm_spark, "spark")
    add_double_track(anim_rm_spark, spark_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(anim_rm_spark, spark_id, 16, [(0, 1.05, "hold", None)], ids)
    add_double_track(anim_rm_spark, spark_id, 17, [(0, 1.05, "hold", None)], ids)
    add_double_track(anim_rm_spark, spark_id, 14, [(0, cy - 102.0, "hold", None)], ids)

    sm = ET.SubElement(ab, "StateMachine", {"name": cfg["stateMachine"], "id": sm_id})
    layer = ET.SubElement(sm, "StateMachineLayer", {"name": "FXLayer", "id": ids.next()})
    entry = ET.SubElement(layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    any_s = ET.SubElement(layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(layer, "ExitState", {"x": "1160", "y": "-180", "id": ids.next()})

    st_idle = ET.SubElement(layer, "AnimationState", {"x": "220", "y": "0", "animationId": anim_idle.get("id"), "id": ids.next()})
    st_spk = ET.SubElement(layer, "AnimationState", {"x": "460", "y": "0", "animationId": anim_speaking.get("id"), "id": ids.next()})
    st_shout = ET.SubElement(layer, "AnimationState", {"x": "700", "y": "0", "animationId": anim_shout.get("id"), "id": ids.next()})
    st_smug = ET.SubElement(layer, "AnimationState", {"x": "940", "y": "0", "animationId": anim_smug.get("id"), "id": ids.next()})
    st_shock = ET.SubElement(layer, "AnimationState", {"x": "220", "y": "160", "animationId": anim_shock.get("id"), "id": ids.next()})
    st_anger = ET.SubElement(layer, "AnimationState", {"x": "460", "y": "160", "animationId": anim_anger.get("id"), "id": ids.next()})
    st_dizzy = ET.SubElement(layer, "AnimationState", {"x": "700", "y": "160", "animationId": anim_dizzy.get("id"), "id": ids.next()})
    st_spark = ET.SubElement(layer, "AnimationState", {"x": "940", "y": "160", "animationId": anim_spark.get("id"), "id": ids.next()})
    st_rm_shock = ET.SubElement(layer, "AnimationState", {"x": "220", "y": "300", "animationId": anim_rm_shock.get("id"), "id": ids.next()})
    st_rm_anger = ET.SubElement(layer, "AnimationState", {"x": "460", "y": "300", "animationId": anim_rm_anger.get("id"), "id": ids.next()})
    st_rm_dizzy = ET.SubElement(layer, "AnimationState", {"x": "700", "y": "300", "animationId": anim_rm_dizzy.get("id"), "id": ids.next()})
    st_rm_spark = ET.SubElement(layer, "AnimationState", {"x": "940", "y": "300", "animationId": anim_rm_spark.get("id"), "id": ids.next()})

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

    # Static 0ms Reduce-Motion FX icons (expressive cutouts on shock/deadlock/defeated/victorious; calm elsewhere)
    for pname, st in (
        ("idle", st_idle),
        ("speaking", st_idle),
        ("smug", st_idle),
        ("dancing", st_idle),
        ("shocked", st_rm_shock),
        ("deadlock", st_rm_anger),
        ("defeated", st_rm_dizzy),
        ("victorious", st_rm_spark),
    ):
        tr_rm = make_transition(any_s, st.get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(tr_rm, f"{fvm}-{face_vm_ids['pose']}", ids, enum_val_id=pose_value_ids[pname])
        make_vm_cond(tr_rm, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=True)

    tr_shout = make_transition(any_s, st_shout.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_shout, f"{fvm}-{face_vm_ids['shout']}", ids, is_trigger=True)
    make_vm_cond(tr_shout, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=False)
    make_transition(st_shout, st_idle.get("id"), ids, duration=40, exit_time=100)  # type: ignore[arg-type]

    # Disjoint V6FXOverlayLayer placed AFTER FXLayer: empty `fx_v6_off` contributes ZERO override,
    # and one-shot `flipFlopWince` / `convictionClash` play uninterrupted to 100% exitTime during ANY pose!
    anim_v6_fx_off = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "fx_v6_off", "id": ids.next()})
    v6_fx_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "V6FXOverlayLayer", "id": ids.next()})
    v6_fx_entry = ET.SubElement(v6_fx_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    v6_fx_any = ET.SubElement(v6_fx_layer, "AnyState", {"x": "0", "y": "-160", "id": ids.next()})
    ET.SubElement(v6_fx_layer, "ExitState", {"x": "760", "y": "-160", "id": ids.next()})
    st_v6_fx_off = ET.SubElement(v6_fx_layer, "AnimationState", {"x": "200", "y": "0", "animationId": anim_v6_fx_off.get("id"), "id": ids.next()})
    st_flipflop = ET.SubElement(v6_fx_layer, "AnimationState", {"x": "460", "y": "0", "animationId": anim_flipflop.get("id"), "id": ids.next()})
    st_clash = ET.SubElement(v6_fx_layer, "AnimationState", {"x": "700", "y": "0", "animationId": anim_clash.get("id"), "id": ids.next()})
    st_mirror_fx = ET.SubElement(v6_fx_layer, "AnimationState", {"x": "460", "y": "160", "animationId": anim_mirror_fx.get("id"), "id": ids.next()})
    st_sweep_fx = ET.SubElement(v6_fx_layer, "AnimationState", {"x": "700", "y": "160", "animationId": anim_sweep_fx.get("id"), "id": ids.next()})
    make_transition(v6_fx_entry, st_v6_fx_off.get("id"), ids, duration=0)  # type: ignore[arg-type]
    for tname, tst in (
        ("flipFlopWince", st_flipflop),
        ("convictionClash", st_clash),
        ("authenticMirror", st_mirror_fx),
        ("pollSweepWin", st_sweep_fx),
    ):
        tr_o = make_transition(v6_fx_any, tst.get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(tr_o, f"{fvm}-{face_vm_ids[tname]}", ids, is_trigger=True)
        make_vm_cond(tr_o, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=False)
        make_transition(tst, st_v6_fx_off.get("id"), ids, duration=0, exit_time=100)  # type: ignore[arg-type]

    tr_win = make_transition(any_s, st_spark.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_win, f"{fvm}-{face_vm_ids['winFlourish']}", ids, is_trigger=True)
    make_vm_cond(tr_win, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=False)

    tr_lose = make_transition(any_s, st_shock.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_lose, f"{fvm}-{face_vm_ids['loseWince']}", ids, is_trigger=True)
    make_vm_cond(tr_lose, f"{fvm}-{face_vm_ids['reduceMotion']}", ids, bool_val=False)

    return ab_id, sm_id


def rewrite_solo_mouth_track(
    anim: ET.Element,
    candidate_ab: ET.Element,
    frame_exprs: list[tuple[int, str]],
    ids: IdGen,
) -> None:
    # v8 drives live open-mouth & open-beak speech via MouthSpeechLayer and BeakSpeechLayer.
    return
    for sp in species_list:
        solo = find_by_name(candidate_ab, "Solo", f"HeadExprSolo_{sp}")
        sid = solo.get("id")
        expr_ids = {
            e: find_by_name(solo, "Node", f"Head_{sp}_{e}").get("id")
            for e in ("idle", "speaking", "smug", "shocked", "victorious", "defeated", "deadlock")
        }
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
                                    "value": expr_ids[expr],  # type: ignore[arg-type]
                                    "interpolationType": "hold",
                                    "id": ids.next(),
                                },
                            )


def rewrite_anim_tracks(
    anim: ET.Element,
    candidate_ab: ET.Element,
    duration: int,
    overrides: dict[tuple[str, str], list[tuple[int, float]]],
    ids: IdGen,
    mouth_chatter: list[tuple[int, str]] | None = None,
    cubic: tuple[float, float, float, float] = (0.32, 0.0, 0.68, 1.0),
) -> None:
    """Rewrites named node/bone tracks inside any Pose/Emote LinearAnimation deterministically
    with smooth cubic curves (never robotic linear triangles!)."""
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
                    add_keyframe_double(kp, frame, val, interp=interp, cubic=cubic, ids=ids)
            elif prop:
                kfs = list(kp.findall("KeyFrameDouble"))
                if kfs:
                    v0 = float(kfs[0].get("value", "0"))
                    for ch in list(kp):
                        kp.remove(ch)
                    add_keyframe_double(kp, 0, v0, interp="linear", ids=ids)
                    add_keyframe_double(kp, duration, v0, interp="linear", ids=ids)

    if mouth_chatter is not None:
        rewrite_solo_mouth_track(anim, candidate_ab, mouth_chatter, ids)


def apply_upgraded_sprite_placements(
    root: ET.Element, candidate_ab: ET.Element, manifest: dict, cand_vm_id: str, ids: IdGen
) -> None:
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

        img_asset_id = ids.next()
        ET.SubElement(
            root,
            "ImageAsset",
            {"file": w["assetFile"], "name": w["assetName"], "id": img_asset_id},
        )

        enum_el = find_by_name(root, "DataEnumCustom", m["enum"])
        enum_val_id = ids.next()
        ET.SubElement(enum_el, "DataEnumValue", {"key": wid, "value": w["label"], "id": enum_val_id})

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

        anim_id = ids.next()
        anim = ET.SubElement(
            candidate_ab, "LinearAnimation", {"duration": "1", "name": f"{w['slot']}_{wid}", "id": anim_id}
        )
        ko = ET.SubElement(anim, "KeyedObject", {"objectId": solo_id, "id": ids.next()})
        kp = ET.SubElement(ko, "KeyedProperty", {"propertyKey": "296", "id": ids.next()})
        ET.SubElement(kp, "KeyFrameId", {"frame": "0", "value": node_id, "interpolationType": "hold", "id": ids.next()})

        layer = find_by_name(sm, "StateMachineLayer", m["layer"])
        existing_states = list(layer.findall("AnimationState"))
        vm_prop_id = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", m["vmProp"]).get("id")
        assert vm_prop_id
        enum_path = f"{cand_vm_id}-{vm_prop_id}"

        idx = len(existing_states)
        sx = 200 + (idx % 6) * 220
        sy = (idx // 6) * 180
        new_st_id = ids.next()
        ET.SubElement(
            layer, "AnimationState", {"x": str(sx), "y": str(sy), "animationId": anim_id, "id": new_st_id}
        )

        any_st = layer.find("AnyState")
        assert any_st is not None, f"Missing AnyState in {m['layer']}"
        t_to = make_transition(any_st, new_st_id, ids, duration=0)
        make_vm_cond(t_to, enum_path, ids, enum_val_id=enum_val_id)


def migrate_selector_layers_to_anystate(
    root: ET.Element,
    candidate_ab: ET.Element,
    cand_vm_id: str,
    pose_value_ids: dict[str, str],
    ids: IdGen,
) -> None:
    """Replaces quadratic O(N^2) pairwise edges on PoseLayer + all 8 wearable slot layers with
    clean O(N) AnyState routing (matching HeadLayer, EarsLayer, NoseLayer, MouthLayer, BodyBuild)."""
    cand_vm = find_by_name(root, "ViewModel", "CandidateVM")
    sm = find_by_name(candidate_ab, "StateMachine", "CandidateSM")
    anim_id_to_name = {a.get("id"): a.get("name", "") for a in candidate_ab.findall("LinearAnimation")}

    def prop_path(prop_name: str) -> str:
        pid = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", prop_name).get("id")
        assert pid
        return f"{cand_vm_id}-{pid}"

    def enum_map(enum_name: str) -> dict[str, str]:
        en = find_by_name(root, "DataEnumCustom", enum_name)
        return {v.get("key", ""): v.get("id", "") for v in en.findall("DataEnumValue") if v.get("key") and v.get("id")}

    # 1. All 8 wearable slot selector layers -> clean O(N) AnyState (duration=0)
    for layer_name, prop_name, enum_name, prefix in (
        ("ArmsLayer", "arms", "ArmsKind", "arms_"),
        ("LegsLayer", "legs", "LegsKind", "legs_"),
        ("BodyLayer", "body", "BodyKind", "body_"),
        ("OutfitLayer", "outfit", "OutfitKind", "outfit_"),
        ("HairLayer", "hair", "HairKind", "hair_"),
        ("HatLayer", "hat", "HatKind", "hat_"),
        ("GlassesLayer", "glasses", "GlassesKind", "glasses_"),
        ("LapelLayer", "lapel", "LapelKind", "lapel_"),
    ):
        layer = find_by_name(sm, "StateMachineLayer", layer_name)
        any_st = layer.find("AnyState")
        assert any_st is not None, f"Missing AnyState in {layer_name}"
        for tr in list(any_st.findall("StateTransition")):
            any_st.remove(tr)
        epath = prop_path(prop_name)
        vals = enum_map(enum_name)
        for st in layer.findall("AnimationState"):
            for tr in list(st.findall("StateTransition")):
                st.remove(tr)
            aname = anim_id_to_name.get(st.get("animationId"), "")
            assert aname.startswith(prefix), f"Unexpected anim '{aname}' in {layer_name}"
            key = aname[len(prefix):]
            vid = vals.get(key)
            assert vid, f"Missing enum value '{key}' in {enum_name} for {layer_name}"
            tr = make_transition(any_st, st.get("id"), ids, duration=0)  # type: ignore[arg-type]
            make_vm_cond(tr, epath, ids, enum_val_id=vid)

    # 2. PoseLayer -> clean O(N) AnyState (165ms sustained glide; 95ms crisp reaction snap)
    pose_layer = find_by_name(sm, "StateMachineLayer", "PoseLayer")
    pose_any = pose_layer.find("AnyState")
    assert pose_any is not None, "Missing AnyState in PoseLayer"
    for tr in list(pose_any.findall("StateTransition")):
        pose_any.remove(tr)
    p_path = prop_path("pose")
    celeb_path, celeb_vals = prop_path("celebration"), enum_map("CelebrationKind")
    react_path, react_vals = prop_path("reaction"), enum_map("ReactionKind")
    dance_path, dance_vals = prop_path("dance"), enum_map("DanceKind")

    base_pose_rules: dict[str, tuple[str, str | None, str | None, int]] = {
        "pose_idle": ("idle", None, None, 165),
        "pose_speaking": ("speaking", None, None, 165),
        "pose_smug": ("smug", None, None, 165),
        "pose_defeated": ("defeated", None, None, 165),
        "pose_deadlock": ("deadlock", None, None, 165),
        "pose_victorious": ("victorious", celeb_path, celeb_vals["classic_bow"], 165),
        "celeb_hat_flourish": ("victorious", celeb_path, celeb_vals["hat_flourish"], 165),
        "celeb_grand_encore": ("victorious", celeb_path, celeb_vals["grand_encore"], 165),
        "pose_shocked": ("shocked", react_path, react_vals["classic_gasp"], 95),
        "react_dramatic_faint": ("shocked", react_path, react_vals["dramatic_faint"], 95),
        "react_monocle_pop": ("shocked", react_path, react_vals["monocle_pop"], 95),
        "dance_gentle_sway": ("dancing", dance_path, dance_vals["gentle_sway"], 165),
        "dance_ragtime_strut": ("dancing", dance_path, dance_vals["ragtime_strut"], 165),
        "dance_charleston": ("dancing", dance_path, dance_vals["charleston"], 165),
        "dance_speakeasy_shimmy": ("dancing", dance_path, dance_vals["speakeasy_shimmy"], 165),
    }
    for st in pose_layer.findall("AnimationState"):
        for tr in list(st.findall("StateTransition")):
            st.remove(tr)
        aname = anim_id_to_name.get(st.get("animationId"), "")
        assert aname in base_pose_rules, f"Unmapped base PoseLayer anim '{aname}'"
        pkey, extra_path, extra_val, dur = base_pose_rules[aname]
        tr = make_transition(pose_any, st.get("id"), ids, duration=dur)  # type: ignore[arg-type]
        make_vm_cond(tr, p_path, ids, enum_val_id=pose_value_ids[pkey])
        if extra_path and extra_val:
            make_vm_cond(tr, extra_path, ids, enum_val_id=extra_val)


def clone_with_fresh_ids(el: ET.Element, ids: IdGen) -> ET.Element:
    cloned = copy.deepcopy(el)
    for node in cloned.iter():
        if "id" in node.attrib:
            node.set("id", ids.next())
    return cloned


def wire_extra_emotes(
    root: ET.Element,
    candidate_ab: ET.Element,
    manifest: dict,
    cand_vm_id: str,
    pose_value_ids: dict[str, str],
    ids: IdGen,
) -> None:
    """Idempotently wires manifest-declared extra 15-bone emotes (`victorious_cakewalk`,
    `vaudeville_cane_bow`, `steam_kettle`, `cape_flourish_waltz`) with squash-and-stretch
    arcs and delayed secondary follow-through on coattails & hats."""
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

    choreo: dict[str, tuple[dict[tuple[str, str], list[tuple[int, float]]], list[tuple[int, str]]]] = {
        # 1. Gilded Cakewalk (72f loop): exuberant high-stepping Broadway cakewalk + squash-stretch + trailing tails!
        "celeb_victorious_cakewalk": (
            {
                ("BodyRoot", "y"): [(0, 796.0), (9, 780.0), (18, 798.0), (27, 778.0), (36, 796.0), (45, 780.0), (54, 798.0), (63, 778.0), (72, 796.0)],
                ("BodyRoot", "scaleX"): [(0, 1.05), (9, 0.94), (18, 1.06), (27, 0.94), (36, 1.05), (45, 0.94), (54, 1.06), (63, 0.94), (72, 1.05)],
                ("BodyRoot", "scaleY"): [(0, 0.95), (9, 1.07), (18, 0.94), (27, 1.07), (36, 0.95), (45, 1.07), (54, 0.94), (63, 1.07), (72, 0.95)],
                ("TorsoPivot", "rotation"): [(0, -0.16), (18, -0.05), (36, -0.18), (54, -0.04), (72, -0.16)],
                # Delayed coat-tail follow-through (5 frames trailing TorsoPivot!)
                ("TorsoTailsBackPivot", "rotation"): [(0, 0.28), (5, 0.34), (23, -0.16), (41, 0.36), (59, -0.14), (72, 0.28)],
                ("HeadPivot", "rotation"): [(0, -0.12), (18, 0.14), (36, -0.14), (54, 0.12), (72, -0.12)],
                ("HatPivot", "y"): [(0, -94.0), (12, -114.0), (21, -92.0), (30, -116.0), (39, -94.0), (48, -114.0), (57, -92.0), (66, -116.0), (72, -94.0)],
                ("HatPivot", "rotation"): [(0, -0.18), (22, 0.24), (40, -0.22), (58, 0.26), (72, -0.18)],
                ("L_Shoulder", "rotation"): [(0, 2.86), (18, 1.92), (36, 2.96), (54, 1.94), (72, 2.86)],
                ("L_ElbowA", "rotation"): [(0, -0.54), (18, -0.22), (36, -0.58), (54, -0.24), (72, -0.54)],
                ("R_Shoulder", "rotation"): [(0, -0.44), (18, 1.06), (36, -0.48), (54, 1.10), (72, -0.44)],
                ("R_ElbowA", "rotation"): [(0, 0.54), (18, 0.22), (36, 0.58), (54, 0.24), (72, 0.54)],
                ("L_Hip", "rotation"): [(0, 2.04), (18, 1.36), (36, 1.44), (54, 2.04), (72, 2.04)],
                ("L_KneeA", "rotation"): [(0, -0.58), (18, 0.08), (36, 0.06), (54, -0.60), (72, -0.58)],
                ("R_Hip", "rotation"): [(0, 1.14), (18, 1.78), (36, 1.78), (54, 1.10), (72, 1.14)],
                ("R_KneeA", "rotation"): [(0, 0.08), (18, -0.58), (36, -0.60), (54, 0.08), (72, 0.08)],
            },
            [(0, "victorious"), (12, "speaking"), (20, "victorious"), (34, "idle"), (42, "victorious"), (56, "speaking"), (66, "victorious")],
        ),
        # 2. Vaudeville Cane-Twirl Bow (84f loop): swirling cane arm twirl -> deep theatrical bow -> proud flourish!
        "celeb_vaudeville_cane_bow": (
            {
                ("BodyRoot", "x"): [(0, 0.0), (22, 10.0), (46, -16.0), (68, 6.0), (84, 0.0)],
                ("BodyRoot", "y"): [(0, 796.0), (14, 784.0), (44, 814.0), (64, 782.0), (84, 796.0)],
                ("BodyRoot", "scaleX"): [(0, 1.00), (14, 0.94), (44, 1.08), (64, 0.93), (84, 1.00)],
                ("BodyRoot", "scaleY"): [(0, 1.00), (14, 1.07), (44, 0.92), (64, 1.08), (84, 1.00)],
                ("TorsoPivot", "y"): [(0, -328.0), (44, -310.0), (66, -334.0), (84, -328.0)],
                ("TorsoPivot", "rotation"): [(0, -0.06), (20, 0.12), (44, -0.34), (66, 0.14), (84, -0.06)],
                # Dramatic upward cape/coattail flare during the deep theatrical bow!
                ("TorsoTailsBackPivot", "y"): [(0, -328.0), (48, -308.0), (70, -334.0), (84, -328.0)],
                ("TorsoTailsBackPivot", "rotation"): [(0, 0.04), (24, -0.22), (48, 0.42), (70, -0.26), (84, 0.04)],
                ("HeadPivot", "rotation"): [(0, -0.06), (20, 0.14), (44, -0.22), (66, 0.16), (84, -0.06)],
                # Hat sweeps high off the head during the bow in a grand Broadway tip!
                ("HatPivot", "x"): [(0, 10.0), (24, 42.0), (48, -30.0), (68, 28.0), (84, 10.0)],
                ("HatPivot", "y"): [(0, -92.0), (24, -140.0), (48, -124.0), (68, -114.0), (84, -92.0)],
                ("HatPivot", "rotation"): [(0, 0.04), (24, 0.44), (48, -0.44), (68, 0.28), (84, 0.04)],
                # Cane-twirl front arm circle + sweeping courtly bow arm (tightened shoulder/elbow arcs — zero pinch or torso overlap!)
                ("L_Shoulder", "rotation"): [(0, 2.48), (14, 2.92), (28, 2.25), (44, 2.08), (66, 2.86), (84, 2.48)],
                ("L_ElbowA", "rotation"): [(0, -0.32), (14, -0.52), (28, 0.24), (44, -0.44), (66, -0.38), (84, -0.32)],
                ("R_Shoulder", "rotation"): [(0, 0.68), (20, -0.48), (44, 0.98), (66, -0.38), (84, 0.68)],
                ("R_ElbowA", "rotation"): [(0, 0.22), (20, 0.42), (44, 0.34), (66, 0.36), (84, 0.22)],
                ("L_Hip", "rotation"): [(0, 1.62), (44, 2.02), (66, 1.52), (84, 1.62)],
                ("R_Hip", "rotation"): [(0, 1.52), (44, 1.24), (66, 1.64), (84, 1.52)],
            },
            [(0, "victorious"), (16, "smug"), (26, "victorious"), (44, "speaking"), (58, "victorious"), (74, "smug")],
        ),
        # 2b. Inaugural Salute (84f loop): crisp presidential brow salute + double gavel-pounding triumph bow!
        "celeb_inaugural_salute": (
            {
                ("BodyRoot", "x"): [(0, 0.0), (18, 6.0), (36, -12.0), (54, 8.0), (70, -6.0), (84, 0.0)],
                ("BodyRoot", "y"): [(0, 796.0), (14, 782.0), (28, 804.0), (42, 784.0), (56, 806.0), (70, 786.0), (84, 796.0)],
                ("BodyRoot", "scaleX"): [(0, 1.00), (14, 0.94), (28, 1.07), (42, 0.94), (56, 1.08), (70, 0.95), (84, 1.00)],
                ("BodyRoot", "scaleY"): [(0, 1.00), (14, 1.07), (28, 0.93), (42, 1.07), (56, 0.92), (70, 1.06), (84, 1.00)],
                ("TorsoPivot", "y"): [(0, -328.0), (14, -336.0), (28, -318.0), (42, -335.0), (56, -314.0), (84, -328.0)],
                ("TorsoPivot", "rotation"): [(0, 0.06), (16, 0.14), (28, -0.20), (44, 0.16), (56, -0.24), (72, 0.10), (84, 0.06)],
                # Trailing coat-tail flourish on each gavel pound & inaugural bow!
                ("TorsoTailsBackPivot", "y"): [(0, -328.0), (20, -335.0), (34, -320.0), (48, -335.0), (62, -316.0), (84, -328.0)],
                ("TorsoTailsBackPivot", "rotation"): [(0, -0.06), (20, -0.22), (34, 0.32), (48, -0.24), (62, 0.38), (84, -0.06)],
                ("HeadPivot", "rotation"): [(0, 0.05), (16, 0.14), (28, -0.14), (44, 0.15), (56, -0.16), (72, 0.08), (84, 0.05)],
                ("HatPivot", "y"): [(0, -90.0), (16, -118.0), (30, -92.0), (46, -122.0), (60, -90.0), (84, -90.0)],
                ("HatPivot", "rotation"): [(0, 0.04), (16, 0.22), (30, -0.16), (46, 0.26), (60, -0.18), (84, 0.04)],
                # Left arm snaps up into a crisp presidential campaign salute / wave (zero upper-shoulder pinch)!
                ("L_Shoulder", "rotation"): [(0, 2.65), (14, 2.98), (28, 2.48), (44, 3.02), (60, 2.38), (84, 2.65)],
                ("L_ElbowA", "rotation"): [(0, -0.42), (14, -0.68), (28, -0.32), (44, -0.72), (60, -0.36), (84, -0.42)],
                # Right arm raises the campaign gavel high and pounds down TWICE cleanly inside the stage frame (even on stout!)
                ("R_Shoulder", "rotation"): [(0, -0.42), (14, -0.88), (28, 0.56), (44, -0.88), (56, 0.58), (72, -0.36), (84, -0.42)],
                ("R_ElbowA", "rotation"): [(0, -0.28), (14, -0.68), (28, 0.68), (44, -0.72), (56, 0.70), (72, -0.24), (84, -0.28)],
                ("L_Hip", "rotation"): [(0, 1.62), (28, 1.84), (56, 1.90), (84, 1.62)],
                ("R_Hip", "rotation"): [(0, 1.52), (28, 1.34), (56, 1.28), (84, 1.52)],
            },
            [(0, "victorious"), (14, "speaking"), (28, "victorious"), (44, "smug"), (56, "victorious"), (72, "speaking")],
        ),
        # 3. Teakettle Blowoff (60f loop): boiling crouch -> furious quiver -> explosive vertical rocket launch!
        "react_steam_kettle": (
            {
                ("BodyRoot", "y"): [(0, 816.0), (16, 824.0), (24, 774.0), (34, 782.0), (46, 806.0), (60, 816.0)],
                ("BodyRoot", "scaleX"): [(0, 1.12), (16, 1.18), (24, 0.85), (34, 0.94), (48, 1.07), (60, 1.12)],
                ("BodyRoot", "scaleY"): [(0, 0.88), (16, 0.82), (24, 1.18), (34, 1.08), (48, 0.93), (60, 0.88)],
                ("TorsoPivot", "rotation"): [(0, -0.06), (6, 0.08), (12, -0.09), (18, 0.09), (24, -0.15), (36, 0.11), (48, -0.06), (60, -0.06)],
                ("TorsoTailsBackPivot", "rotation"): [(0, 0.08), (16, 0.18), (28, -0.34), (40, 0.24), (60, 0.08)],
                ("HeadPivot", "rotation"): [(0, 0.08), (6, -0.10), (12, 0.12), (18, -0.12), (24, -0.20), (36, 0.15), (48, 0.06), (60, 0.08)],
                ("HatPivot", "y"): [(0, -90.0), (16, -96.0), (25, -130.0), (36, -120.0), (48, -90.0), (60, -90.0)],
                ("HatPivot", "rotation"): [(0, -0.08), (16, 0.10), (26, 0.32), (38, -0.26), (50, 0.06), (60, -0.08)],
                ("L_Shoulder", "rotation"): [(0, 2.08), (16, 1.96), (24, 2.98), (34, 2.84), (48, 2.25), (60, 2.08)],
                ("L_ElbowA", "rotation"): [(0, -0.32), (16, -0.28), (24, -0.62), (34, -0.54), (48, -0.36), (60, -0.32)],
                ("R_Shoulder", "rotation"): [(0, 1.06), (16, 1.16), (24, -0.68), (34, -0.48), (48, 0.90), (60, 1.06)],
                ("R_ElbowA", "rotation"): [(0, 0.32), (16, 0.28), (24, 0.62), (34, 0.54), (48, 0.36), (60, 0.32)],
                ("L_Hip", "rotation"): [(0, 1.88), (16, 1.94), (24, 1.46), (36, 1.56), (48, 1.82), (60, 1.88)],
                ("R_Hip", "rotation"): [(0, 1.26), (16, 1.20), (24, 1.68), (36, 1.58), (48, 1.32), (60, 1.26)],
            },
            [(0, "deadlock"), (18, "deadlock"), (22, "shocked"), (46, "shocked"), (54, "deadlock")],
        ),
        # 4. Opera Cape Flourish (72f loop): dramatic coat-tail/cape whip swirl + Broadway high chest & smug grin!
        "dance_cape_flourish_waltz": (
            {
                ("BodyRoot", "x"): [(0, -18.0), (18, 0.0), (36, 18.0), (54, 0.0), (72, -18.0)],
                ("BodyRoot", "y"): [(0, 798.0), (12, 782.0), (24, 802.0), (36, 798.0), (48, 782.0), (60, 802.0), (72, 798.0)],
                ("BodyRoot", "scaleX"): [(0, 1.04), (12, 0.94), (24, 1.06), (36, 1.04), (48, 0.94), (60, 1.06), (72, 1.04)],
                ("BodyRoot", "scaleY"): [(0, 0.96), (12, 1.07), (24, 0.94), (36, 0.96), (48, 1.07), (60, 0.94), (72, 0.96)],
                ("TorsoPivot", "y"): [(0, -326.0), (18, -338.0), (36, -326.0), (54, -338.0), (72, -326.0)],
                ("TorsoPivot", "rotation"): [(0, -0.18), (18, 0.16), (36, 0.22), (54, -0.14), (72, -0.18)],
                # Big sweeping dramatic cape / coat-tail whip lagging 6 frames behind the torso twist!
                ("TorsoTailsBackPivot", "y"): [(0, -326.0), (24, -338.0), (42, -326.0), (60, -338.0), (72, -326.0)],
                ("TorsoTailsBackPivot", "rotation"): [(0, 0.32), (24, -0.44), (42, -0.36), (60, 0.44), (72, 0.32)],
                ("HeadPivot", "rotation"): [(0, 0.14), (18, -0.16), (36, -0.12), (54, 0.18), (72, 0.14)],
                ("HatPivot", "y"): [(0, -90.0), (18, -112.0), (36, -90.0), (54, -112.0), (72, -90.0)],
                ("HatPivot", "rotation"): [(0, -0.20), (22, 0.28), (40, 0.24), (58, -0.26), (72, -0.20)],
                ("L_Shoulder", "rotation"): [(0, 2.92), (18, 1.82), (36, 2.74), (54, 2.98), (72, 2.92)],
                ("L_ElbowA", "rotation"): [(0, -0.52), (18, -0.20), (36, -0.44), (54, -0.58), (72, -0.52)],
                ("R_Shoulder", "rotation"): [(0, -0.42), (18, 1.18), (36, -0.52), (54, 0.90), (72, -0.42)],
                ("R_ElbowA", "rotation"): [(0, 0.52), (18, 0.20), (36, 0.58), (54, 0.28), (72, 0.52)],
                ("L_Hip", "rotation"): [(0, 1.92), (18, 1.38), (36, 1.48), (54, 1.96), (72, 1.92)],
                ("L_KneeA", "rotation"): [(0, -0.44), (18, 0.12), (36, 0.08), (54, -0.48), (72, -0.44)],
                ("R_Hip", "rotation"): [(0, 1.22), (18, 1.76), (36, 1.76), (54, 1.22), (72, 1.22)],
                ("R_KneeA", "rotation"): [(0, 0.12), (18, -0.44), (36, -0.48), (54, 0.10), (72, 0.12)],
            },
            [(0, "victorious"), (18, "smug"), (36, "victorious"), (54, "speaking"), (66, "victorious")],
        ),
    }

    for e in manifest.get("extraEmotes", []):
        enum_name, vm_prop_name, template_anim_name = slot_info[e["slot"]]
        eid = e["id"]
        anim_name = e["animName"]

        enum_el = find_by_name(root, "DataEnumCustom", enum_name)
        enum_val_id = ids.next()
        ET.SubElement(enum_el, "DataEnumValue", {"key": eid, "value": e["label"], "id": enum_val_id})

        template = find_by_name(candidate_ab, "LinearAnimation", template_anim_name)
        new_anim = clone_with_fresh_ids(template, ids)
        new_anim.set("name", anim_name)
        new_anim_id = new_anim.get("id")
        assert new_anim_id
        tracks, mouth = choreo[anim_name]
        rewrite_anim_tracks(new_anim, candidate_ab, int(e["duration"]), tracks, ids, mouth_chatter=mouth)
        candidate_ab.append(new_anim)

        emote_prop_id = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", vm_prop_name).get("id")
        assert emote_prop_id
        emote_path = f"{cand_vm_id}-{emote_prop_id}"
        target_pose_val_id = pose_value_ids[e["pose"]]

        new_st_id = ids.next()
        ET.SubElement(
            pose_layer,
            "AnimationState",
            {"x": str(e["stateX"]), "y": str(e["stateY"]), "animationId": new_anim_id, "id": new_st_id},
        )
        pose_any = pose_layer.find("AnyState")
        assert pose_any is not None
        dur = 95 if e["slot"] == "reaction" else 165
        t_to = make_transition(pose_any, new_st_id, ids, duration=dur)
        make_vm_cond(t_to, pose_path, ids, enum_val_id=target_pose_val_id)
        make_vm_cond(t_to, emote_path, ids, enum_val_id=enum_val_id)


def polish_poses_dances_and_transitions(candidate_ab: ET.Element, ids: IdGen) -> None:
    """Upgrades core poses (`pose_speaking`, `pose_victorious`, `pose_deadlock`, `pose_defeated`)
    with 4-shape syllable cycles, living gestures & podium slumps; upgrades existing dances/emotes
    from robotic linear triangles to bouncy cubic squash-and-stretch with delayed coat-tail & hat
    follow-through; and tunes PoseLayer cross-fade easing."""

    # 1. pose_speaking (108f loop): Big waist-up rhetorical podium gestures clearing the lectern rail!
    pose_spk = find_by_name(candidate_ab, "LinearAnimation", "pose_speaking")
    rewrite_anim_tracks(
        pose_spk,
        candidate_ab,
        108,
        {
            ("BodyRoot", "y"): [(0, 796.0), (18, 788.0), (36, 799.0), (54, 787.0), (72, 799.0), (90, 789.0), (108, 796.0)],
            ("BodyRoot", "scaleX"): [(0, 1.03), (18, 0.96), (36, 1.04), (54, 0.96), (72, 1.04), (90, 0.97), (108, 1.03)],
            ("BodyRoot", "scaleY"): [(0, 0.97), (18, 1.04), (36, 0.96), (54, 1.05), (72, 0.96), (90, 1.04), (108, 0.97)],
            ("TorsoPivot", "rotation"): [(0, -0.10), (27, 0.09), (54, -0.12), (81, 0.10), (108, -0.10)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.14), (33, -0.14), (60, 0.18), (87, -0.15), (108, 0.14)],
            ("HeadPivot", "rotation"): [(0, -0.09), (24, 0.12), (48, -0.13), (76, 0.11), (108, -0.09)],
            ("HatPivot", "x"): [(0, 0.0), (108, 0.0)],
            ("HatPivot", "y"): [(0, -94.0), (108, -94.0)],
            ("HatPivot", "rotation"): [(0, 0.10), (30, -0.13), (54, 0.14), (82, -0.12), (108, 0.10)],
            # Emphatic waist-up orator arms chopping & gesturing UPWARD clearly above the debate podium!
            ("L_Shoulder", "rotation"): [(0, 3.12), (24, 2.52), (48, 3.28), (78, 2.58), (108, 3.12)],
            ("L_ElbowA", "rotation"): [(0, 0.54), (24, 0.16), (48, 0.68), (78, 0.22), (108, 0.54)],
            ("L_ElbowB", "rotation"): [(0, 0.44), (24, 0.14), (48, 0.54), (78, 0.18), (108, 0.44)],
            ("R_Shoulder", "rotation"): [(0, 0.14), (28, 0.72), (56, -0.08), (84, 0.66), (108, 0.14)],
            ("R_ElbowA", "rotation"): [(0, -0.48), (28, -0.16), (56, -0.64), (84, -0.20), (108, -0.48)],
            ("R_ElbowB", "rotation"): [(0, -0.40), (28, -0.12), (56, -0.52), (84, -0.16), (108, -0.40)],
        },
        ids,
        mouth_chatter=[
            (0, "speaking"),
            (9, "smug"),
            (18, "shocked"),
            (27, "smug"),
            (36, "victorious"),
            (45, "idle"),
            (54, "speaking"),
            (63, "smug"),
            (72, "shocked"),
            (81, "idle"),
            (90, "victorious"),
            (99, "smug"),
        ],
    )

    # 1b. pose_smug (72f loop): aristocratic waist-up swagger — smooth outer-waist akimbo hip rest (zero tentacle-across-pants!)
    #     + graceful sweeping flourish arm (zero harsh cuff kink!) + dapper contrapposto stance (zero bow-leg/ankle kink)!
    pose_smg = find_by_name(candidate_ab, "LinearAnimation", "pose_smug")
    rewrite_anim_tracks(
        pose_smg,
        candidate_ab,
        72,
        {
            ("BodyRoot", "x"): [(0, 2.0), (36, 7.0), (72, 2.0)],
            ("BodyRoot", "y"): [(0, 796.0), (36, 793.0), (72, 796.0)],
            ("BodyRoot", "scaleX"): [(0, 1.02), (36, 1.04), (72, 1.02)],
            ("BodyRoot", "scaleY"): [(0, 0.99), (36, 0.97), (72, 0.99)],
            ("TorsoPivot", "rotation"): [(0, 0.08), (36, 0.13), (72, 0.08)],
            ("TorsoTailsBackPivot", "rotation"): [(0, -0.10), (42, -0.16), (72, -0.10)],
            ("HeadPivot", "rotation"): [(0, -0.07), (36, -0.12), (72, -0.07)],
            ("HatPivot", "y"): [(0, -95.0), (36, -96.5), (72, -95.0)],
            ("HatPivot", "rotation"): [(0, 0.04), (40, 0.10), (72, 0.04)],
            # Raised flourish arm (screen-right in mirrored Wardrobe): graceful 45-deg sweeping arc, smooth cuff line!
            ("L_Shoulder", "rotation"): [(0, 2.52), (36, 2.66), (72, 2.52)],
            ("L_ElbowA", "rotation"): [(0, 0.32), (36, 0.42), (72, 0.32)],
            ("L_ElbowB", "rotation"): [(0, 0.22), (36, 0.30), (72, 0.22)],
            ("L_Wrist", "rotation"): [(0, -0.08), (36, -0.02), (72, -0.08)],
            # Hip-rested arm (screen-left in mirrored Wardrobe): cleanly akimbo at outer waist, hand/tentacle angled away from groin!
            ("R_Shoulder", "rotation"): [(0, 0.96), (36, 0.90), (72, 0.96)],
            ("R_ElbowA", "rotation"): [(0, 0.42), (36, 0.46), (72, 0.42)],
            ("R_ElbowB", "rotation"): [(0, 0.28), (36, 0.32), (72, 0.28)],
            ("R_Wrist", "rotation"): [(0, -0.34), (36, -0.38), (72, -0.34)],
            # Refined 1920s contrapposto stance: grounded trousers + clean spat/talon/piston ankle line (zero bow-legged bend!)
            ("L_Hip", "rotation"): [(0, 1.64), (72, 1.64)],
            ("L_KneeA", "rotation"): [(0, -0.02), (72, -0.02)],
            ("L_KneeB", "rotation"): [(0, -0.02), (72, -0.02)],
            ("L_Ankle", "rotation"): [(0, -0.06), (72, -0.06)],
            ("R_Hip", "rotation"): [(0, 1.48), (72, 1.48)],
            ("R_KneeA", "rotation"): [(0, 0.05), (72, 0.05)],
            ("R_KneeB", "rotation"): [(0, 0.05), (72, 0.05)],
            ("R_Ankle", "rotation"): [(0, -0.08), (72, -0.08)],
        },
        ids,
        cubic=(0.28, 0.0, 0.62, 1.0),
    )

    # 1c. pose_shocked (48f loop — upgraded from 1f static!): classic silent-film hands-up recoil, keeping hat & claws cleanly inside artboard!
    pose_shk = find_by_name(candidate_ab, "LinearAnimation", "pose_shocked")
    rewrite_anim_tracks(
        pose_shk,
        candidate_ab,
        48,
        {
            ("BodyRoot", "x"): [(0, -14.0), (12, -20.0), (24, -10.0), (36, -18.0), (48, -14.0)],
            ("BodyRoot", "y"): [(0, 806.0), (12, 796.0), (24, 808.0), (36, 798.0), (48, 806.0)],
            ("BodyRoot", "scaleX"): [(0, 0.96), (12, 0.93), (24, 0.98), (36, 0.94), (48, 0.96)],
            ("BodyRoot", "scaleY"): [(0, 1.04), (12, 1.07), (24, 1.02), (36, 1.06), (48, 1.04)],
            ("TorsoPivot", "rotation"): [(0, 0.10), (12, 0.15), (24, 0.08), (36, 0.13), (48, 0.10)],
            ("TorsoTailsBackPivot", "rotation"): [(0, -0.18), (16, -0.26), (30, -0.14), (48, -0.18)],
            ("HeadPivot", "rotation"): [(0, 0.08), (12, 0.13), (24, 0.05), (36, 0.11), (48, 0.08)],
            ("HatPivot", "y"): [(0, -110.0), (12, -116.0), (24, -108.0), (36, -114.0), (48, -110.0)],
            ("HatPivot", "rotation"): [(0, 0.14), (12, 0.22), (24, 0.12), (36, 0.20), (48, 0.14)],
            # BOTH arms bent UP beside the cheeks ("MY WORD!") — huge waist-up readability & zero edge clip!
            ("L_Shoulder", "rotation"): [(0, 3.04), (12, 3.20), (24, 2.96), (36, 3.16), (48, 3.04)],
            ("L_ElbowA", "rotation"): [(0, 0.72), (12, 0.84), (24, 0.64), (36, 0.80), (48, 0.72)],
            ("L_ElbowB", "rotation"): [(0, 0.62), (12, 0.72), (24, 0.54), (36, 0.68), (48, 0.62)],
            ("R_Shoulder", "rotation"): [(0, 0.10), (12, -0.06), (24, 0.18), (36, -0.02), (48, 0.10)],
            ("R_ElbowA", "rotation"): [(0, -0.72), (12, -0.84), (24, -0.64), (36, -0.80), (48, -0.72)],
            ("R_ElbowB", "rotation"): [(0, -0.62), (12, -0.72), (24, -0.54), (36, -0.68), (48, -0.62)],
        },
        ids,
        cubic=(0.14, 0.0, 0.26, 1.0),
    )

    # 2. pose_victorious (96f loop): triumphant waist-up sky-high arm pumps & proud chest bounce!
    pose_vic = find_by_name(candidate_ab, "LinearAnimation", "pose_victorious")
    rewrite_anim_tracks(
        pose_vic,
        candidate_ab,
        96,
        {
            ("BodyRoot", "y"): [(0, 796.0), (16, 782.0), (32, 799.0), (48, 780.0), (64, 799.0), (80, 783.0), (96, 796.0)],
            ("BodyRoot", "scaleX"): [(0, 1.04), (16, 0.94), (32, 1.05), (48, 0.93), (64, 1.05), (80, 0.94), (96, 1.04)],
            ("BodyRoot", "scaleY"): [(0, 0.96), (16, 1.06), (32, 0.95), (48, 1.07), (64, 0.95), (80, 1.06), (96, 0.96)],
            ("TorsoPivot", "rotation"): [(0, -0.09), (24, 0.09), (48, -0.12), (72, 0.10), (96, -0.09)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.16), (30, -0.16), (54, 0.20), (78, -0.18), (96, 0.16)],
            ("L_Shoulder", "rotation"): [(0, 2.92), (24, 2.58), (48, 2.98), (72, 2.62), (96, 2.92)],
            ("L_ElbowA", "rotation"): [(0, -0.42), (24, -0.22), (48, -0.46), (72, -0.24), (96, -0.42)],
            ("L_ElbowB", "rotation"): [(0, -0.28), (24, -0.14), (48, -0.32), (72, -0.16), (96, -0.28)],
            ("R_Shoulder", "rotation"): [(0, -0.42), (24, 0.24), (48, -0.56), (72, 0.20), (96, -0.42)],
            ("R_ElbowA", "rotation"): [(0, 0.42), (24, 0.22), (48, 0.50), (72, 0.24), (96, 0.42)],
            ("R_ElbowB", "rotation"): [(0, 0.28), (24, 0.14), (48, 0.34), (72, 0.16), (96, 0.28)],
        },
        ids,
        mouth_chatter=[
            (0, "victorious"),
            (14, "speaking"),
            (24, "victorious"),
            (40, "idle"),
            (48, "victorious"),
            (64, "speaking"),
            (74, "victorious"),
        ],
    )

    # 3. pose_deadlock (48f loop): boiling waist-up teakettle fury — clenched akimbo shoulders shaking!
    pose_dlk = find_by_name(candidate_ab, "LinearAnimation", "pose_deadlock")
    rewrite_anim_tracks(
        pose_dlk,
        candidate_ab,
        48,
        {
            ("BodyRoot", "y"): [(0, 808.0), (12, 814.0), (24, 805.0), (36, 813.0), (48, 808.0)],
            ("BodyRoot", "scaleX"): [(0, 1.07), (12, 1.12), (24, 1.04), (36, 1.11), (48, 1.07)],
            ("BodyRoot", "scaleY"): [(0, 0.94), (12, 0.90), (24, 0.98), (36, 0.91), (48, 0.94)],
            ("TorsoPivot", "rotation"): [(0, -0.09), (8, 0.07), (16, -0.10), (24, 0.08), (32, -0.10), (40, 0.07), (48, -0.09)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.12), (12, -0.10), (24, 0.14), (36, -0.11), (48, 0.12)],
            ("HeadPivot", "rotation"): [(0, 0.08), (12, -0.07), (24, 0.09), (36, -0.08), (48, 0.08)],
            # Iconic boiling fists-on-hips shaking furiously at outer waist (never crossing front!)
            ("L_Shoulder", "rotation"): [(0, 2.58), (12, 2.46), (24, 2.68), (36, 2.48), (48, 2.58)],
            ("L_ElbowA", "rotation"): [(0, -0.58), (12, -0.66), (24, -0.54), (36, -0.64), (48, -0.58)],
            ("L_ElbowB", "rotation"): [(0, -0.44), (12, -0.52), (24, -0.40), (36, -0.50), (48, -0.44)],
            ("L_Wrist", "rotation"): [(0, 0.26), (48, 0.26)],
            ("R_Shoulder", "rotation"): [(0, 0.56), (12, 0.68), (24, 0.46), (36, 0.66), (48, 0.56)],
            ("R_ElbowA", "rotation"): [(0, 0.58), (12, 0.66), (24, 0.54), (36, 0.64), (48, 0.58)],
            ("R_ElbowB", "rotation"): [(0, 0.44), (12, 0.52), (24, 0.40), (36, 0.50), (48, 0.44)],
            ("R_Wrist", "rotation"): [(0, -0.26), (48, -0.26)],
        },
        ids,
        mouth_chatter=[(0, "deadlock"), (20, "deadlock"), (24, "deadlock"), (48, "deadlock")],
    )

    # 4. pose_defeated (96f loop): expressive tragicomic vaudeville podium slump (continuous MatchResultView loop!)
    pose_def = find_by_name(candidate_ab, "LinearAnimation", "pose_defeated")
    rewrite_anim_tracks(
        pose_def,
        candidate_ab,
        96,
        {
            ("BodyRoot", "x"): [(0, -10.0), (32, -16.0), (64, -18.0), (96, -10.0)],
            ("BodyRoot", "y"): [(0, 816.0), (24, 822.0), (54, 830.0), (76, 824.0), (96, 816.0)],
            ("BodyRoot", "rotation"): [(0, -0.04), (48, -0.10), (96, -0.04)],
            ("BodyRoot", "scaleX"): [(0, 1.02), (54, 1.08), (96, 1.02)],
            ("BodyRoot", "scaleY"): [(0, 0.96), (54, 0.89), (96, 0.96)],
            ("TorsoPivot", "y"): [(0, -302.0), (24, -298.0), (54, -286.0), (78, -294.0), (96, -302.0)],
            ("TorsoPivot", "rotation"): [(0, -0.18), (24, -0.24), (54, -0.34), (78, -0.26), (96, -0.18)],
            ("TorsoTailsBackPivot", "y"): [(0, -302.0), (58, -288.0), (96, -302.0)],
            ("TorsoTailsBackPivot", "rotation"): [(0, -0.14), (58, -0.28), (96, -0.14)],
            ("HeadPivot", "rotation"): [(0, -0.06), (24, -0.16), (48, -0.22), (72, -0.12), (96, -0.06)],
            ("HatPivot", "y"): [(0, -86.0), (54, -78.0), (96, -86.0)],
            ("HatPivot", "rotation"): [(0, -0.14), (54, -0.28), (96, -0.14)],
            ("L_Shoulder", "rotation"): [(0, 1.92), (24, 1.76), (54, 1.72), (76, 1.84), (96, 1.92)],
            ("L_ElbowA", "rotation"): [(0, -0.26), (54, -0.10), (96, -0.26)],
            ("R_Shoulder", "rotation"): [(0, 1.24), (24, 1.38), (54, 1.44), (76, 1.32), (96, 1.24)],
            ("R_ElbowA", "rotation"): [(0, 0.26), (54, 0.10), (96, 0.26)],
            ("L_Hip", "rotation"): [(0, 1.62), (54, 1.72), (96, 1.62)],
            ("L_KneeA", "rotation"): [(0, -0.12), (54, -0.24), (96, -0.12)],
            ("R_Hip", "rotation"): [(0, 1.52), (54, 1.42), (96, 1.52)],
            ("R_KneeA", "rotation"): [(0, 0.12), (54, 0.24), (96, 0.12)],
        },
        ids,
        mouth_chatter=[(0, "defeated")],
    )

    # 5. Upgrade dance_charleston (64f loop): snappy 1920s knee-kicks + squash-stretch + trailing tails!
    d_char = find_by_name(candidate_ab, "LinearAnimation", "dance_charleston")
    rewrite_anim_tracks(
        d_char,
        candidate_ab,
        64,
        {
            ("BodyRoot", "x"): [(0, 0.0), (16, -24.0), (32, 0.0), (48, 24.0), (64, 0.0)],
            ("BodyRoot", "y"): [(0, 822.0), (8, 816.0), (16, 812.0), (24, 817.0), (32, 822.0), (40, 816.0), (48, 812.0), (56, 817.0), (64, 822.0)],
            ("BodyRoot", "scaleX"): [(0, 1.07), (16, 0.94), (32, 1.07), (48, 0.94), (64, 1.07)],
            ("BodyRoot", "scaleY"): [(0, 0.93), (16, 1.06), (32, 0.93), (48, 1.06), (64, 0.93)],
            ("TorsoPivot", "y"): [(0, -314.0), (16, -326.0), (32, -314.0), (48, -326.0), (64, -314.0)],
            ("TorsoPivot", "rotation"): [(0, 0.0), (16, -0.22), (32, 0.0), (48, 0.22), (64, 0.0)],
            ("TorsoTailsBackPivot", "y"): [(0, -316.0), (21, -326.0), (37, -316.0), (53, -326.0), (64, -316.0)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.14), (21, 0.34), (37, -0.14), (53, -0.34), (64, 0.14)],
            ("HeadPivot", "rotation"): [(0, 0.04), (16, 0.20), (32, 0.04), (48, -0.20), (64, 0.04)],
            ("HatPivot", "y"): [(0, -84.0), (20, -96.0), (36, -84.0), (52, -96.0), (64, -84.0)],
            ("HatPivot", "rotation"): [(0, 0.12), (20, -0.28), (36, 0.12), (52, 0.30), (64, 0.12)],
            ("L_Shoulder", "rotation"): [(0, 2.02), (16, 2.86), (32, 2.02), (48, 2.52), (64, 2.02)],
            ("L_ElbowA", "rotation"): [(0, -0.34), (16, -0.68), (32, -0.34), (48, -0.26), (64, -0.34)],
            ("R_Shoulder", "rotation"): [(0, 1.12), (16, 0.44), (32, 1.12), (48, 0.12), (64, 1.12)],
            ("R_ElbowA", "rotation"): [(0, 0.34), (16, 0.28), (32, 0.34), (48, 0.66), (64, 0.34)],
            ("L_Hip", "rotation"): [(0, 1.38), (16, 2.08), (32, 1.38), (48, 1.62), (64, 1.38)],
            ("L_KneeA", "rotation"): [(0, 0.24), (16, -0.64), (32, 0.24), (48, -0.06), (64, 0.24)],
            ("R_Hip", "rotation"): [(0, 1.76), (16, 1.52), (32, 1.76), (48, 1.06), (64, 1.76)],
            ("R_KneeA", "rotation"): [(0, -0.24), (16, 0.06), (32, -0.24), (48, 0.64), (64, -0.24)],
        },
        ids,
        mouth_chatter=[(0, "victorious"), (16, "speaking"), (32, "victorious"), (48, "smug")],
        cubic=(0.24, 0.0, 0.36, 1.0),
    )

    # 6. Upgrade react_monocle_pop (54f loop): crisp 2-beat double-take recoil + seated shoulders + coat-tail flare!
    r_pop = find_by_name(candidate_ab, "LinearAnimation", "react_monocle_pop")
    rewrite_anim_tracks(
        r_pop,
        candidate_ab,
        54,
        {
            ("BodyRoot", "y"): [(0, 804.0), (8, 784.0), (18, 806.0), (26, 776.0), (42, 802.0), (54, 804.0)],
            ("BodyRoot", "scaleX"): [(0, 1.08), (8, 0.90), (18, 1.10), (26, 0.86), (42, 1.04), (54, 1.08)],
            ("BodyRoot", "scaleY"): [(0, 0.92), (8, 1.11), (18, 0.90), (26, 1.16), (42, 0.96), (54, 0.92)],
            ("TorsoPivot", "rotation"): [(0, -0.08), (8, 0.14), (18, -0.10), (26, 0.22), (42, -0.06), (54, -0.08)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.12), (12, -0.24), (22, 0.18), (30, -0.36), (46, 0.12), (54, 0.12)],
            ("HeadPivot", "rotation"): [(0, -0.14), (8, 0.16), (18, -0.18), (26, 0.24), (42, -0.10), (54, -0.14)],
            ("HatPivot", "y"): [(0, -104.0), (10, -130.0), (20, -108.0), (28, -140.0), (44, -100.0), (54, -104.0)],
            ("HatPivot", "rotation"): [(0, -0.14), (10, 0.24), (20, -0.18), (28, 0.34), (44, -0.10), (54, -0.14)],
            ("L_Shoulder", "rotation"): [(0, 2.28), (8, 2.86), (18, 2.38), (26, 2.98), (42, 2.38), (54, 2.28)],
            ("L_ElbowA", "rotation"): [(0, -0.28), (8, -0.58), (18, -0.34), (26, -0.64), (42, -0.30), (54, -0.28)],
            ("R_Shoulder", "rotation"): [(0, 0.94), (8, -0.32), (18, 0.86), (26, -0.58), (42, 0.84), (54, 0.94)],
            ("R_ElbowA", "rotation"): [(0, 0.28), (8, 0.56), (18, 0.34), (26, 0.64), (42, 0.30), (54, 0.28)],
        },
        ids,
        mouth_chatter=[(0, "shocked"), (14, "speaking"), (20, "shocked"), (46, "shocked")],
        cubic=(0.18, 0.0, 0.32, 1.0),
    )

    # 7. FULL REBUILD of broken Build 2 `dance_speakeasy_shimmy` (60f loop): eliminates 365-deg shoulder/hip pretzel wrap!
    d_shim = find_by_name(candidate_ab, "LinearAnimation", "dance_speakeasy_shimmy")
    rewrite_anim_tracks(
        d_shim,
        candidate_ab,
        60,
        {
            ("BodyRoot", "x"): [(0, -10.0), (15, 10.0), (30, -10.0), (45, 10.0), (60, -10.0)],
            ("BodyRoot", "y"): [(0, 804.0), (7, 794.0), (15, 804.0), (22, 794.0), (30, 804.0), (37, 794.0), (45, 804.0), (52, 794.0), (60, 804.0)],
            ("BodyRoot", "scaleX"): [(0, 1.05), (7, 0.96), (15, 1.05), (22, 0.96), (30, 1.05), (37, 0.96), (45, 1.05), (52, 0.96), (60, 1.05)],
            ("BodyRoot", "scaleY"): [(0, 0.95), (7, 1.05), (15, 0.95), (22, 1.05), (30, 0.95), (37, 1.05), (45, 0.95), (52, 1.05), (60, 0.95)],
            ("TorsoPivot", "y"): [(0, -322.0), (15, -332.0), (30, -322.0), (45, -332.0), (60, -322.0)],
            ("TorsoPivot", "rotation"): [(0, -0.14), (8, 0.14), (15, -0.14), (23, 0.14), (30, -0.14), (38, 0.14), (45, -0.14), (53, 0.14), (60, -0.14)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.22), (11, -0.22), (26, 0.22), (41, -0.22), (60, 0.22)],
            ("HeadPivot", "rotation"): [(0, 0.10), (15, -0.12), (30, 0.12), (45, -0.10), (60, 0.10)],
            ("HatPivot", "y"): [(0, -88.0), (15, -100.0), (30, -88.0), (45, -100.0), (60, -88.0)],
            ("HatPivot", "rotation"): [(0, -0.14), (15, 0.18), (30, -0.16), (45, 0.16), (60, -0.14)],
            # Rapid Jazz Age alternating shoulder-pop shimmy + jazz hands (100% inside safe kinematic bounds!)
            ("L_Shoulder", "rotation"): [(0, 2.72), (8, 1.98), (15, 2.68), (23, 1.96), (30, 2.72), (38, 1.98), (45, 2.68), (53, 1.96), (60, 2.72)],
            ("L_ElbowA", "rotation"): [(0, -0.62), (8, -0.26), (15, -0.58), (23, -0.24), (30, -0.62), (38, -0.26), (45, -0.58), (53, -0.24), (60, -0.62)],
            ("R_Shoulder", "rotation"): [(0, 1.16), (8, 0.42), (15, 1.18), (23, 0.44), (30, 1.16), (38, 0.42), (45, 1.18), (53, 0.44), (60, 1.16)],
            ("R_ElbowA", "rotation"): [(0, 0.24), (8, 0.62), (15, 0.26), (23, 0.58), (30, 0.24), (38, 0.62), (45, 0.26), (53, 0.58), (60, 0.24)],
            ("L_Hip", "rotation"): [(0, 1.46), (15, 1.84), (30, 1.46), (45, 1.84), (60, 1.46)],
            ("L_KneeA", "rotation"): [(0, 0.06), (15, -0.34), (30, 0.06), (45, -0.34), (60, 0.06)],
            ("R_Hip", "rotation"): [(0, 1.68), (15, 1.30), (30, 1.68), (45, 1.30), (60, 1.68)],
            ("R_KneeA", "rotation"): [(0, -0.06), (15, 0.34), (30, -0.06), (45, 0.34), (60, -0.06)],
        },
        ids,
        mouth_chatter=[(0, "smug"), (15, "victorious"), (30, "smug"), (45, "speaking")],
        cubic=(0.28, 0.0, 0.42, 1.0),
    )

    # 8. Punch up default free `dance_gentle_sway` (84f loop — continuously looped on MatchResultView!)
    d_sway = find_by_name(candidate_ab, "LinearAnimation", "dance_gentle_sway")
    rewrite_anim_tracks(
        d_sway,
        candidate_ab,
        84,
        {
            ("BodyRoot", "x"): [(0, -18.0), (21, 0.0), (42, 18.0), (63, 0.0), (84, -18.0)],
            ("BodyRoot", "y"): [(0, 800.0), (21, 786.0), (42, 800.0), (63, 786.0), (84, 800.0)],
            ("BodyRoot", "scaleX"): [(0, 1.05), (21, 0.95), (42, 1.05), (63, 0.95), (84, 1.05)],
            ("BodyRoot", "scaleY"): [(0, 0.95), (21, 1.05), (42, 0.95), (63, 1.05), (84, 0.95)],
            ("TorsoPivot", "y"): [(0, -324.0), (21, -334.0), (42, -324.0), (63, -334.0), (84, -324.0)],
            ("TorsoPivot", "rotation"): [(0, -0.14), (21, 0.04), (42, 0.14), (63, -0.04), (84, -0.14)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.22), (26, -0.08), (47, -0.22), (68, 0.08), (84, 0.22)],
            ("HeadPivot", "rotation"): [(0, 0.10), (21, -0.06), (42, -0.12), (63, 0.06), (84, 0.10)],
            ("HatPivot", "y"): [(0, -88.0), (24, -104.0), (45, -88.0), (66, -104.0), (84, -88.0)],
            ("HatPivot", "rotation"): [(0, -0.14), (24, 0.18), (45, 0.14), (66, -0.18), (84, -0.14)],
            ("L_Shoulder", "rotation"): [(0, 2.74), (21, 2.18), (42, 1.94), (63, 2.48), (84, 2.74)],
            ("L_ElbowA", "rotation"): [(0, -0.54), (21, -0.32), (42, -0.22), (63, -0.44), (84, -0.54)],
            ("R_Shoulder", "rotation"): [(0, 1.18), (21, 0.68), (42, 0.38), (63, 0.92), (84, 1.18)],
            ("R_ElbowA", "rotation"): [(0, 0.22), (21, 0.44), (42, 0.54), (63, 0.32), (84, 0.22)],
            ("L_Hip", "rotation"): [(0, 1.46), (21, 1.66), (42, 1.84), (63, 1.60), (84, 1.46)],
            ("L_KneeA", "rotation"): [(0, 0.04), (21, -0.22), (42, -0.32), (63, -0.14), (84, 0.04)],
            ("R_Hip", "rotation"): [(0, 1.68), (21, 1.48), (42, 1.30), (63, 1.54), (84, 1.68)],
            ("R_KneeA", "rotation"): [(0, -0.32), (21, -0.14), (42, 0.04), (63, -0.22), (84, -0.32)],
        },
        ids,
        mouth_chatter=[(0, "victorious"), (21, "smug"), (42, "victorious"), (63, "speaking")],
        cubic=(0.30, 0.0, 0.50, 1.0),
    )

    # 9. Tighten `dance_ragtime_strut` (72f loop): crisp safe high-step strut (zero hip/knee over-split!)
    d_rag = find_by_name(candidate_ab, "LinearAnimation", "dance_ragtime_strut")
    rewrite_anim_tracks(
        d_rag,
        candidate_ab,
        72,
        {
            ("BodyRoot", "x"): [(0, -14.0), (18, 0.0), (36, 14.0), (54, 0.0), (72, -14.0)],
            ("BodyRoot", "y"): [(0, 800.0), (9, 786.0), (18, 802.0), (27, 786.0), (36, 800.0), (45, 786.0), (54, 802.0), (63, 786.0), (72, 800.0)],
            ("BodyRoot", "scaleX"): [(0, 1.05), (18, 0.95), (36, 1.05), (54, 0.95), (72, 1.05)],
            ("BodyRoot", "scaleY"): [(0, 0.95), (18, 1.06), (36, 0.95), (54, 1.06), (72, 0.95)],
            ("TorsoPivot", "y"): [(0, -324.0), (18, -334.0), (36, -324.0), (54, -334.0), (72, -324.0)],
            ("TorsoPivot", "rotation"): [(0, -0.14), (18, 0.10), (36, 0.14), (54, -0.10), (72, -0.14)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.24), (22, -0.20), (40, -0.24), (58, 0.20), (72, 0.24)],
            ("HeadPivot", "rotation"): [(0, 0.12), (18, -0.10), (36, -0.12), (54, 0.10), (72, 0.12)],
            ("HatPivot", "y"): [(0, -88.0), (18, -104.0), (36, -88.0), (54, -104.0), (72, -88.0)],
            ("HatPivot", "rotation"): [(0, -0.12), (18, 0.18), (36, 0.14), (54, -0.16), (72, -0.12)],
            ("L_Shoulder", "rotation"): [(0, 2.84), (18, 1.84), (36, 2.80), (54, 1.86), (72, 2.84)],
            ("L_ElbowA", "rotation"): [(0, -0.56), (18, -0.18), (36, -0.52), (54, -0.20), (72, -0.56)],
            ("R_Shoulder", "rotation"): [(0, 0.28), (18, 1.32), (36, 0.30), (54, 1.30), (72, 0.28)],
            ("R_ElbowA", "rotation"): [(0, 0.54), (18, 0.18), (36, 0.52), (54, 0.20), (72, 0.54)],
            ("L_Hip", "rotation"): [(0, 2.04), (18, 1.46), (36, 1.54), (54, 2.04), (72, 2.04)],
            ("L_KneeA", "rotation"): [(0, -0.60), (18, 0.02), (36, -0.04), (54, -0.58), (72, -0.60)],
            ("R_Hip", "rotation"): [(0, 1.66), (18, 1.10), (36, 1.12), (54, 1.64), (72, 1.66)],
            ("R_KneeA", "rotation"): [(0, 0.02), (18, 0.60), (36, 0.58), (54, 0.04), (72, 0.02)],
        },
        ids,
        mouth_chatter=[(0, "victorious"), (18, "smug"), (36, "speaking"), (54, "victorious")],
        cubic=(0.28, 0.0, 0.44, 1.0),
    )

    # 10. Tighten `celeb_hat_flourish` (72f loop) & `celeb_grand_encore` (90f loop) inside safe shoulder envelope!
    c_hat = find_by_name(candidate_ab, "LinearAnimation", "celeb_hat_flourish")
    rewrite_anim_tracks(
        c_hat,
        candidate_ab,
        72,
        {
            ("BodyRoot", "y"): [(0, 796.0), (24, 786.0), (48, 804.0), (72, 796.0)],
            ("BodyRoot", "scaleX"): [(0, 1.00), (24, 0.95), (48, 1.05), (72, 1.00)],
            ("BodyRoot", "scaleY"): [(0, 1.00), (24, 1.06), (48, 0.95), (72, 1.00)],
            ("TorsoPivot", "y"): [(0, -328.0), (24, -334.0), (48, -318.0), (72, -328.0)],
            ("TorsoPivot", "rotation"): [(0, -0.04), (24, 0.14), (48, -0.18), (72, -0.04)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.06), (28, -0.22), (52, 0.28), (72, 0.06)],
            ("HeadPivot", "rotation"): [(0, -0.04), (24, 0.12), (48, -0.14), (72, -0.04)],
            ("HatPivot", "x"): [(0, 8.0), (24, 40.0), (48, 22.0), (72, 8.0)],
            ("HatPivot", "y"): [(0, -92.0), (24, -142.0), (48, -118.0), (72, -92.0)],
            ("HatPivot", "rotation"): [(0, 0.06), (24, 0.40), (48, 0.18), (72, 0.06)],
            ("L_Shoulder", "rotation"): [(0, 2.34), (24, 2.82), (48, 2.22), (72, 2.34)],
            ("L_ElbowA", "rotation"): [(0, -0.34), (24, -0.48), (48, -0.26), (72, -0.34)],
            ("R_Shoulder", "rotation"): [(0, 0.88), (24, -0.58), (48, 0.62), (72, 0.88)],
            ("R_ElbowA", "rotation"): [(0, 0.26), (24, 0.56), (48, 0.34), (72, 0.26)],
            ("L_Hip", "rotation"): [(0, 1.62), (48, 1.78), (72, 1.62)],
            ("R_Hip", "rotation"): [(0, 1.52), (48, 1.38), (72, 1.52)],
        },
        ids,
        mouth_chatter=[(0, "victorious"), (24, "smug"), (48, "victorious")],
        cubic=(0.28, 0.0, 0.46, 1.0),
    )

    c_enc = find_by_name(candidate_ab, "LinearAnimation", "celeb_grand_encore")
    rewrite_anim_tracks(
        c_enc,
        candidate_ab,
        90,
        {
            ("BodyRoot", "y"): [(0, 796.0), (22, 766.0), (45, 798.0), (68, 770.0), (90, 796.0)],
            ("BodyRoot", "scaleX"): [(0, 1.04), (22, 0.92), (45, 1.06), (68, 0.93), (90, 1.04)],
            ("BodyRoot", "scaleY"): [(0, 0.96), (22, 1.08), (45, 0.94), (68, 1.07), (90, 0.96)],
            ("TorsoPivot", "y"): [(0, -326.0), (22, -336.0), (45, -318.0), (68, -334.0), (90, -326.0)],
            ("TorsoPivot", "rotation"): [(0, -0.06), (22, 0.18), (45, -0.14), (68, 0.20), (90, -0.06)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.10), (26, -0.28), (50, 0.26), (72, -0.26), (90, 0.10)],
            ("HeadPivot", "rotation"): [(0, -0.08), (22, 0.16), (45, -0.12), (68, 0.18), (90, -0.08)],
            ("HatPivot", "x"): [(0, 8.0), (22, 18.0), (45, 6.0), (68, 16.0), (90, 8.0)],
            ("HatPivot", "y"): [(0, -88.0), (22, -148.0), (45, -90.0), (68, -144.0), (90, -88.0)],
            ("HatPivot", "rotation"): [(0, 0.10), (22, -0.28), (45, 0.14), (68, -0.24), (90, 0.10)],
            ("L_Shoulder", "rotation"): [(0, 2.48), (22, 2.98), (45, 2.42), (68, 2.96), (90, 2.48)],
            ("L_ElbowA", "rotation"): [(0, -0.28), (22, -0.44), (45, -0.22), (68, -0.42), (90, -0.28)],
            ("R_Shoulder", "rotation"): [(0, 0.62), (22, -0.58), (45, 0.66), (68, -0.54), (90, 0.62)],
            ("R_ElbowA", "rotation"): [(0, 0.24), (22, 0.50), (45, 0.22), (68, 0.48), (90, 0.24)],
            ("L_Hip", "rotation"): [(0, 1.72), (22, 1.92), (45, 1.70), (68, 1.90), (90, 1.72)],
            ("L_KneeA", "rotation"): [(0, -0.20), (22, -0.38), (45, -0.18), (68, -0.36), (90, -0.20)],
            ("R_Hip", "rotation"): [(0, 1.42), (22, 1.22), (45, 1.44), (68, 1.24), (90, 1.42)],
            ("R_KneeA", "rotation"): [(0, 0.20), (22, 0.38), (45, 0.18), (68, 0.36), (90, 0.20)],
        },
        ids,
        mouth_chatter=[(0, "victorious"), (22, "speaking"), (45, "victorious"), (68, "speaking")],
        cubic=(0.24, 0.0, 0.42, 1.0),
    )

    # 11. Tighten `pose_shocked` (48f loop) & REBUILD near-frozen `react_dramatic_faint` (66f loop)!
    p_shk = find_by_name(candidate_ab, "LinearAnimation", "pose_shocked")
    rewrite_anim_tracks(
        p_shk,
        candidate_ab,
        48,
        {
            ("BodyRoot", "x"): [(0, -14.0), (12, -20.0), (24, -10.0), (36, -18.0), (48, -14.0)],
            ("BodyRoot", "y"): [(0, 800.0), (12, 792.0), (24, 806.0), (36, 794.0), (48, 800.0)],
            ("BodyRoot", "scaleX"): [(0, 0.96), (12, 0.92), (24, 1.03), (36, 0.94), (48, 0.96)],
            ("BodyRoot", "scaleY"): [(0, 1.04), (12, 1.08), (24, 0.97), (36, 1.06), (48, 1.04)],
            ("TorsoPivot", "rotation"): [(0, 0.12), (12, 0.18), (24, 0.08), (36, 0.16), (48, 0.12)],
            ("HeadPivot", "rotation"): [(0, 0.10), (12, 0.16), (24, 0.06), (36, 0.14), (48, 0.10)],
            ("HatPivot", "y"): [(0, -110.0), (12, -122.0), (24, -108.0), (36, -120.0), (48, -110.0)],
            ("HatPivot", "rotation"): [(0, 0.14), (12, 0.24), (24, 0.10), (36, 0.22), (48, 0.14)],
            ("L_Shoulder", "rotation"): [(0, 2.74), (12, 2.98), (24, 2.68), (36, 2.96), (48, 2.74)],
            ("L_ElbowA", "rotation"): [(0, -0.50), (12, -0.68), (24, -0.44), (36, -0.66), (48, -0.50)],
            ("R_Shoulder", "rotation"): [(0, 0.12), (12, -0.14), (24, 0.18), (36, -0.12), (48, 0.12)],
            ("R_ElbowA", "rotation"): [(0, 0.50), (12, 0.68), (24, 0.44), (36, 0.66), (48, 0.50)],
        },
        ids,
        mouth_chatter=[(0, "shocked")],
        cubic=(0.20, 0.0, 0.36, 1.0),
    )

    r_faint = find_by_name(candidate_ab, "LinearAnimation", "react_dramatic_faint")
    rewrite_anim_tracks(
        r_faint,
        candidate_ab,
        66,
        {
            ("BodyRoot", "x"): [(0, -6.0), (22, -20.0), (46, -14.0), (66, -6.0)],
            ("BodyRoot", "y"): [(0, 796.0), (22, 814.0), (44, 822.0), (66, 796.0)],
            ("BodyRoot", "scaleX"): [(0, 0.98), (22, 1.06), (44, 1.08), (66, 0.98)],
            ("BodyRoot", "scaleY"): [(0, 1.02), (22, 0.94), (44, 0.92), (66, 1.02)],
            ("TorsoPivot", "y"): [(0, -326.0), (22, -314.0), (44, -308.0), (66, -326.0)],
            ("TorsoPivot", "rotation"): [(0, 0.10), (22, -0.16), (44, -0.26), (66, 0.10)],
            ("TorsoTailsBackPivot", "rotation"): [(0, -0.12), (28, 0.22), (50, 0.32), (66, -0.12)],
            ("HeadPivot", "rotation"): [(0, 0.12), (22, -0.24), (44, -0.34), (66, 0.12)],
            ("HatPivot", "x"): [(0, -2.0), (26, -14.0), (48, -18.0), (66, -2.0)],
            ("HatPivot", "y"): [(0, -96.0), (26, -118.0), (48, -112.0), (66, -96.0)],
            ("HatPivot", "rotation"): [(0, 0.08), (26, -0.28), (48, -0.36), (66, 0.08)],
            # Theatrical melodramatic swoon: back-of-hand to forehead + outstretched fainting arm!
            ("L_Shoulder", "rotation"): [(0, 2.38), (22, 2.94), (44, 2.82), (66, 2.38)],
            ("L_ElbowA", "rotation"): [(0, -0.48), (22, -0.74), (44, -0.68), (66, -0.48)],
            ("R_Shoulder", "rotation"): [(0, 0.48), (22, -0.34), (44, -0.18), (66, 0.48)],
            ("R_ElbowA", "rotation"): [(0, 0.18), (22, 0.46), (44, 0.38), (66, 0.18)],
            ("L_Hip", "rotation"): [(0, 1.56), (33, 1.78), (66, 1.56)],
            ("L_KneeA", "rotation"): [(0, -0.06), (33, -0.38), (66, -0.06)],
            ("R_Hip", "rotation"): [(0, 1.56), (33, 1.34), (66, 1.56)],
            ("R_KneeA", "rotation"): [(0, 0.06), (33, 0.38), (66, 0.06)],
        },
        ids,
        mouth_chatter=[(0, "shocked"), (24, "defeated"), (52, "shocked")],
        cubic=(0.26, 0.0, 0.46, 1.0),
    )

def tune_pose_layer_transitions(candidate_ab: ET.Element) -> None:
    """Sets silky PoseLayer cross-fade easing (165ms sustained glide; 95ms punchy snap into shocks)."""
    sm = find_by_name(candidate_ab, "StateMachine", "CandidateSM")
    pose_layer = find_by_name(sm, "StateMachineLayer", "PoseLayer")
    anim_id_to_name = {a.get("id"): a.get("name", "") for a in candidate_ab.findall("LinearAnimation")}
    st_id_to_anim = {st.get("id"): anim_id_to_name.get(st.get("animationId"), "") for st in pose_layer.findall("AnimationState")}
    for src in list(pose_layer.findall("AnimationState")) + list(pose_layer.findall("AnyState")):
        for tr in src.findall("StateTransition"):
            tgt_anim = st_id_to_anim.get(tr.get("stateToId", ""), "")
            if tgt_anim == "pose_shocked" or tgt_anim.startswith("react_"):
                tr.set("duration", "95")
            else:
                tr.set("duration", "165")


def main(
    paper_mode: str = "subtle",
    include_wave2_protos: bool = True,
    include_season2_concepts: bool = False,
    include_neck_none: bool = False,
    include_build5_none: bool = True,
) -> None:
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    tree = ET.parse(SCENE_PATH)
    root = tree.getroot()

    candidate_ab = find_by_name(root, "Artboard", manifest["artboard"]["name"])
    strip_previous_modular_blocks(root, candidate_ab, manifest)
    ids = IdGen(GEN_ID_FLOOR)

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
    p_flipflop = ET.SubElement(face_vm, "ViewModelPropertyTrigger", {"componentProps": "1", "name": "flipFlopWince", "id": ids.next()})
    p_clash = ET.SubElement(face_vm, "ViewModelPropertyTrigger", {"componentProps": "1", "name": "convictionClash", "id": ids.next()})
    p_mirror = ET.SubElement(face_vm, "ViewModelPropertyTrigger", {"componentProps": "1", "name": "authenticMirror", "id": ids.next()})
    p_sweep = ET.SubElement(face_vm, "ViewModelPropertyTrigger", {"componentProps": "1", "name": "pollSweepWin", "id": ids.next()})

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
        "flipFlopWince": p_flipflop.get("id"),  # type: ignore[dict-item]
        "convictionClash": p_clash.get("id"),  # type: ignore[dict-item]
        "authenticMirror": p_mirror.get("id"),  # type: ignore[dict-item]
        "pollSweepWin": p_sweep.get("id"),  # type: ignore[dict-item]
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
    ET.SubElement(face_inst, "ViewModelInstanceTrigger", {"propertyValue": "0", "viewModelPropertyId": face_vm_ids["flipFlopWince"], "id": ids.next()})
    ET.SubElement(face_inst, "ViewModelInstanceTrigger", {"propertyValue": "0", "viewModelPropertyId": face_vm_ids["convictionClash"], "id": ids.next()})
    ET.SubElement(face_inst, "ViewModelInstanceTrigger", {"propertyValue": "0", "viewModelPropertyId": face_vm_ids["authenticMirror"], "id": ids.next()})
    ET.SubElement(face_inst, "ViewModelInstanceTrigger", {"propertyValue": "0", "viewModelPropertyId": face_vm_ids["pollSweepWin"], "id": ids.next()})

    # Mirror RuleSet v6 signature reaction triggers onto host CandidateVM!
    cand_flipflop_prop = ids.next()
    cand_clash_prop = ids.next()
    cand_mirror_prop = ids.next()
    cand_sweep_prop = ids.next()
    cand_vm.insert(0, ET.Element("ViewModelPropertyTrigger", {"name": "pollSweepWin", "id": cand_sweep_prop}))
    cand_vm.insert(0, ET.Element("ViewModelPropertyTrigger", {"name": "authenticMirror", "id": cand_mirror_prop}))
    cand_vm.insert(0, ET.Element("ViewModelPropertyTrigger", {"name": "convictionClash", "id": cand_clash_prop}))
    cand_vm.insert(0, ET.Element("ViewModelPropertyTrigger", {"name": "flipFlopWince", "id": cand_flipflop_prop}))
    ET.SubElement(cand_default_inst, "ViewModelInstanceTrigger", {"propertyValue": "0", "viewModelPropertyId": cand_flipflop_prop, "id": ids.next()})
    ET.SubElement(cand_default_inst, "ViewModelInstanceTrigger", {"propertyValue": "0", "viewModelPropertyId": cand_clash_prop, "id": ids.next()})
    ET.SubElement(cand_default_inst, "ViewModelInstanceTrigger", {"propertyValue": "0", "viewModelPropertyId": cand_mirror_prop, "id": ids.next()})
    ET.SubElement(cand_default_inst, "ViewModelInstanceTrigger", {"propertyValue": "0", "viewModelPropertyId": cand_sweep_prop, "id": ids.next()})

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

    # 3. Build Reusable Component Artboards (`LooneyEyesComponent` & `CartoonFXComponent`)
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

    # 4. Wrap disjoint Looney motion & secondary follow-through sockets on `Candidate`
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

    # Wrap NeckwearFrontSolo inside `NeckLooneySway` for secondary overlapping neckwear flutter!
    torso_pivot = find_by_name(candidate_ab, "Node", "TorsoPivot")
    neck_front_solo = find_by_name(torso_pivot, "Solo", "NeckwearFrontSolo")
    nf_idx = list(torso_pivot).index(neck_front_solo)
    torso_pivot.remove(neck_front_solo)
    neck_sway = ET.Element(
        "Node", {"x": "0", "y": "0", "scaleX": "1", "scaleY": "1", "rotation": "0", "name": "NeckLooneySway", "id": ids.next()}
    )
    neck_sway.append(neck_front_solo)
    torso_pivot.insert(nf_idx, neck_sway)
    neck_sway_id = neck_sway.get("id")
    assert neck_sway_id

    face_bind_path = f"{cand_vm_id}-{cand_face_prop_id}"
    eyes_w = float(manifest["components"]["eyesComponent"]["width"])
    eyes_h = float(manifest["components"]["eyesComponent"]["height"])
    fx_w = float(manifest["components"]["fxComponent"]["width"])
    fx_h = float(manifest["components"]["fxComponent"]["height"])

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

    # 5. Drive FaceSpeciesOffset, FXSpeciesOffset & normalized per-species Hat/Glasses/Hair sockets
    hat_species_id = hat_species.get("id")
    glasses_species_id = glasses_species.get("id")
    hair_front_species = find_by_name(head_breath, "Node", "HairFrontSpeciesOffset")
    hair_back_species = find_by_name(head_breath, "Node", "HairBackSpeciesOffset")
    hair_front_id = hair_front_species.get("id")
    hair_back_id = hair_back_species.get("id")
    assert hat_species_id and glasses_species_id and hair_front_id and hair_back_id

    def set_static_socket_tracks(anim: ET.Element, obj_id: str, cfg: dict) -> None:
        val_map = {
            "x": float(cfg["x"]),
            "y": float(cfg["y"]),
            "scaleX": float(cfg["scaleX"]),
            "scaleY": float(cfg["scaleY"]),
        }
        for ko in anim.findall("KeyedObject"):
            if ko.get("objectId") == obj_id:
                for kp in ko.findall("KeyedProperty"):
                    pname = kp.get("property")
                    if pname in val_map:
                        for ch in list(kp):
                            kp.remove(ch)
                        add_keyframe_double(kp, 0, val_map[pname], interp="hold", ids=ids)

    # Set default boar socket transforms directly on nodes too so frame 0 matches head_boar
    boar_sp = manifest["species"]["boar"]
    for node_el, key in (
        (hat_species, "hatOffset"),
        (glasses_species, "glassesOffset"),
        (hair_front_species, "hairFrontOffset"),
        (hair_back_species, "hairBackOffset"),
    ):
        c = boar_sp[key]
        node_el.set("x", f"{float(c['x']):.1f}")
        node_el.set("y", f"{float(c['y']):.1f}")
        node_el.set("scaleX", f"{float(c['scaleX']):.3f}")
        node_el.set("scaleY", f"{float(c['scaleY']):.3f}")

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

        set_static_socket_tracks(head_anim, hat_species_id, sp_cfg["hatOffset"])
        set_static_socket_tracks(head_anim, glasses_species_id, sp_cfg["glassesOffset"])
        set_static_socket_tracks(head_anim, hair_front_id, sp_cfg["hairFrontOffset"])
        set_static_socket_tracks(head_anim, hair_back_id, sp_cfg["hairBackOffset"])

    # Normalize HatPivot base & pose anchors (eliminates rightward +10..+14px drift & crooked +0.14 tilt!)
    hat_pivot = find_by_name(head_breath, "Node", "HatPivot")
    hat_pivot_id = hat_pivot.get("id")
    assert hat_pivot_id
    hat_pivot.set("x", "0.0")
    hat_pivot.set("y", "-94.0")
    hat_pivot.set("rotation", "0.020")

    hat_pivot_pose_targets: dict[str, dict[str, list[tuple[int, float]]]] = {
        "pose_idle": {"x": [(0, 0.0)], "y": [(0, -94.0)], "rotation": [(0, 0.020)]},
        "pose_victorious": {"x": [(0, 0.0), (96, 0.0)], "y": [(0, -98.0), (96, -98.0)], "rotation": [(0, 0.050), (96, 0.050)]},
        "pose_deadlock": {"x": [(0, 0.0), (48, 0.0)], "y": [(0, -96.0), (48, -96.0)], "rotation": [(0, 0.020), (48, 0.020)]},
        "pose_defeated": {"x": [(0, -4.0), (96, -4.0)], "y": [(0, -92.0), (52, -88.0), (96, -92.0)], "rotation": [(0, -0.090), (52, -0.140), (96, -0.090)]},
        "pose_shocked": {"x": [(0, 4.0), (48, 4.0)], "y": [(0, -110.0), (12, -116.0), (24, -108.0), (36, -114.0), (48, -110.0)], "rotation": [(0, 0.140), (12, 0.220), (24, 0.120), (36, 0.200), (48, 0.140)]},
    }
    for pname, prop_tracks in hat_pivot_pose_targets.items():
        pa = find_by_name(candidate_ab, "LinearAnimation", pname)
        for ko in pa.findall("KeyedObject"):
            if ko.get("objectId") == hat_pivot_id:
                for kp in ko.findall("KeyedProperty"):
                    prop = kp.get("property")
                    if prop in prop_tracks:
                        pts = prop_tracks[prop]
                        for ch in list(kp):
                            kp.remove(ch)
                        for idx_pt, (fr, val) in enumerate(pts):
                            interp = "hold" if len(pts) == 1 else ("linear" if idx_pt == len(pts) - 1 else "cubic")
                            add_keyframe_double(kp, fr, val, interp=interp, cubic=(0.35, 0.0, 0.65, 1.0), ids=ids)

    # Apply base node placement normalizations (all 8 base hats, 2 hairs, velvet bow) & outfit lapel offset
    for node_name, cfg in manifest.get("baseNodePlacements", {}).items():
        node = find_by_name(candidate_ab, "Node", node_name)
        node.set("x", f"{float(cfg['x']):.1f}")
        node.set("y", f"{float(cfg['y']):.1f}")
        node.set("rotation", f"{float(cfg['rotation']):.3f}")
        node.set("scaleX", f"{float(cfg['scaleX']):.3f}")
        node.set("scaleY", f"{float(cfg['scaleY']):.3f}")

    lapel_outfit_offset = find_by_name(candidate_ab, "Node", "LapelOutfitOffset")
    lapel_outfit_id = lapel_outfit_offset.get("id")
    assert lapel_outfit_id
    if "morning_coat" in manifest.get("outfitLapelOffsets", {}):
        mc_lcfg = manifest["outfitLapelOffsets"]["morning_coat"]
        lapel_outfit_offset.set("x", f"{float(mc_lcfg['x']):.1f}")
        lapel_outfit_offset.set("y", f"{float(mc_lcfg['y']):.1f}")
    for outfit_id, lcfg in manifest.get("outfitLapelOffsets", {}).items():
        oa = find_by_name(candidate_ab, "LinearAnimation", f"outfit_{outfit_id}")
        for ko in oa.findall("KeyedObject"):
            if ko.get("objectId") == lapel_outfit_id:
                for kp in ko.findall("KeyedProperty"):
                    prop = kp.get("property")
                    if prop in ("x", "y"):
                        for ch in list(kp):
                            kp.remove(ch)
                        add_keyframe_double(kp, 0, float(lcfg[prop]), interp="hold", ids=ids)

    # (Foreground ear overlays removed per owner critique: crisp unbroken hat brims above natural head ears)

    # 6. Apply tight-cropped torso flap/tail image offsets, migrate 9 quadratic layers to O(N) AnyState,
    #    apply upgraded sprite placements, wire extra wearables/emotes & polish poses/dances
    for img_name, (dx, dy) in manifest.get("torsoCropImageOffsets", {}).items():
        img_el = find_by_name(candidate_ab, "Image", img_name)
        img_el.set("x", f"{float(dx):.2f}")
        img_el.set("y", f"{float(dy):.2f}")
    migrate_selector_layers_to_anystate(root, candidate_ab, cand_vm_id, pose_value_ids, ids)
    apply_upgraded_sprite_placements(root, candidate_ab, manifest, cand_vm_id, ids)
    wire_extra_wearables(root, candidate_ab, manifest, cand_vm_id, ids)
    polish_poses_dances_and_transitions(candidate_ab, ids)
    wire_extra_emotes(root, candidate_ab, manifest, cand_vm_id, pose_value_ids, ids)
    tune_pose_layer_transitions(candidate_ab)

    # 7. Disjoint `LooneyHeadLayer` (volume-preserving cartoon squash & stretch!)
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
    # Phase-locked 18f loop matching pose_speaking's exact 9f open <-> closed mouth rhythm!
    lh_speaking = make_head_anim(
        "looney_head_speaking", 18, "loop",
        [(0, 0.90, "cubic", (0.2, 0, 0.3, 1)), (9, 1.11, "cubic", (0.2, 0, 0.3, 1)), (18, 0.90, "linear", None)],
        [(0, 1.13, "cubic", (0.2, 0, 0.3, 1)), (9, 0.90, "cubic", (0.2, 0, 0.3, 1)), (18, 1.13, "linear", None)],
        [(0, -7.5, "cubic", (0.2, 0, 0.3, 1)), (9, 5.5, "cubic", (0.2, 0, 0.3, 1)), (18, -7.5, "linear", None)],
        [(0, -0.055, "cubic", (0.3, 0, 0.5, 1)), (9, 0.055, "cubic", (0.3, 0, 0.5, 1)), (18, -0.055, "linear", None)],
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
        [(0, 1.11, "cubic", (0.4, 0, 0.6, 1)), (48, 1.16, "cubic", (0.4, 0, 0.6, 1)), (96, 1.11, "linear", None)],
        [(0, 0.89, "cubic", (0.4, 0, 0.6, 1)), (48, 0.84, "cubic", (0.4, 0, 0.6, 1)), (96, 0.89, "linear", None)],
        [(0, 9.0, "cubic", (0.4, 0, 0.6, 1)), (48, 15.0, "cubic", (0.4, 0, 0.6, 1)), (96, 9.0, "linear", None)],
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
    # RuleSet v6 Flip-Flop Scandal Double-Take: two-beat elastic whiplash stretch!
    lh_flipflop = make_head_anim(
        "looney_head_flip_flop", 54, "oneShot",
        [(0, 1.22, "cubic", (0.1, 0, 0.2, 1)), (6, 0.78, "elastic", (1, 1.2, 0.26)), (22, 1.16, "cubic", (0.1, 0, 0.2, 1)), (30, 0.84, "elastic", (1, 1.1, 0.28)), (54, 1.0, "linear", None)],
        [(0, 0.80, "cubic", (0.1, 0, 0.2, 1)), (6, 1.28, "elastic", (1, 1.2, 0.26)), (22, 0.86, "cubic", (0.1, 0, 0.2, 1)), (30, 1.20, "elastic", (1, 1.1, 0.28)), (54, 1.0, "linear", None)],
        [(0, 10.0, "cubic", (0.1, 0, 0.2, 1)), (6, -20.0, "elastic", (1, 1.1, 0.28)), (22, 6.0, "cubic", (0.1, 0, 0.2, 1)), (30, -14.0, "elastic", (1, 1.0, 0.30)), (54, 0.0, "linear", None)],
        [(0, 0.14, "cubic", (0.1, 0, 0.2, 1)), (8, -0.22, "cubic", (0.1, 0, 0.2, 1)), (24, 0.20, "cubic", (0.1, 0, 0.2, 1)), (40, -0.06, "cubic", (0.2, 0, 0.4, 1)), (54, 0.0, "linear", None)],
    )
    # RuleSet v6 Conviction Clash Power-Glare Crunch!
    lh_clash = make_head_anim(
        "looney_head_clash", 54, "oneShot",
        [(0, 1.18, "cubic", (0.1, 0, 0.2, 1)), (10, 1.14, "cubic", (0.1, 0, 0.2, 1)), (22, 1.24, "elastic", (1, 1.0, 0.28)), (54, 1.0, "linear", None)],
        [(0, 0.84, "cubic", (0.1, 0, 0.2, 1)), (10, 0.88, "cubic", (0.1, 0, 0.2, 1)), (22, 0.80, "elastic", (1, 1.0, 0.28)), (54, 1.0, "linear", None)],
        [(0, 10.0, "cubic", (0.1, 0, 0.2, 1)), (22, 14.0, "cubic", (0.2, 0, 0.4, 1)), (54, 0.0, "linear", None)],
        [(0, -0.10, "cubic", (0.1, 0, 0.2, 1)), (12, 0.08, "cubic", (0.1, 0, 0.2, 1)), (24, -0.08, "cubic", (0.2, 0, 0.4, 1)), (54, 0.0, "linear", None)],
    )
    # RuleSet v6 Authentic Mirror (+1%) Aristocratic Chin-Lift & Smug Nod!
    lh_mirror = make_head_anim(
        "looney_head_mirror", 60, "oneShot",
        [(0, 1.04, "cubic", (0.15, 0, 0.3, 1)), (14, 0.94, "cubic", (0.2, 0, 0.4, 1)), (32, 1.05, "cubic", (0.2, 0, 0.4, 1)), (60, 1.0, "linear", None)],
        [(0, 0.96, "cubic", (0.15, 0, 0.3, 1)), (14, 1.08, "cubic", (0.2, 0, 0.4, 1)), (32, 0.96, "cubic", (0.2, 0, 0.4, 1)), (60, 1.0, "linear", None)],
        [(0, 2.0, "cubic", (0.15, 0, 0.3, 1)), (14, -9.0, "cubic", (0.2, 0, 0.4, 1)), (36, -6.0, "cubic", (0.3, 0, 0.5, 1)), (60, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.15, 0, 0.3, 1)), (14, -0.12, "cubic", (0.2, 0, 0.4, 1)), (34, 0.08, "cubic", (0.2, 0, 0.4, 1)), (60, 0.0, "linear", None)],
    )
    # RuleSet v6 100% Poll Sweep Jubilant Elastic Stretch!
    lh_sweep = make_head_anim(
        "looney_head_sweep", 66, "oneShot",
        [(0, 1.14, "cubic", (0.1, 0, 0.2, 1)), (10, 0.88, "elastic", (1, 1.05, 0.28)), (32, 1.08, "cubic", (0.15, 0, 0.3, 1)), (42, 0.90, "elastic", (1, 1.0, 0.30)), (66, 1.0, "linear", None)],
        [(0, 0.88, "cubic", (0.1, 0, 0.2, 1)), (10, 1.16, "elastic", (1, 1.05, 0.28)), (32, 0.92, "cubic", (0.15, 0, 0.3, 1)), (42, 1.12, "elastic", (1, 1.0, 0.30)), (66, 1.0, "linear", None)],
        [(0, 6.0, "cubic", (0.1, 0, 0.2, 1)), (10, -14.0, "elastic", (1, 1.0, 0.30)), (38, -10.0, "cubic", (0.2, 0, 0.4, 1)), (66, 0.0, "linear", None)],
        [(0, -0.06, "cubic", (0.15, 0, 0.3, 1)), (14, 0.12, "cubic", (0.2, 0, 0.4, 1)), (38, -0.10, "cubic", (0.2, 0, 0.4, 1)), (66, 0.0, "linear", None)],
    )

    lh_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "LooneyHeadLayer", "id": ids.next()})
    lh_entry = ET.SubElement(lh_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    lh_any = ET.SubElement(lh_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(lh_layer, "ExitState", {"x": "1160", "y": "-180", "id": ids.next()})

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
        tr = make_transition(lh_any, st.get("id"), ids, duration=90)  # type: ignore[arg-type]
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[pname])
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    tr_lh_rm = make_transition(lh_any, st_lh_red.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_lh_rm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)

    tr_lh_t = make_transition(lh_any, st_lh_sht.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_lh_t, f"{cand_vm_id}-{cand_shout_prop}", ids, is_trigger=True)
    make_vm_cond(tr_lh_t, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
    make_transition(st_lh_sht, st_lh_idle.get("id"), ids, duration=60, exit_time=100)  # type: ignore[arg-type]

    # 8. Disjoint `LooneyAccessoryLayer` (Hat Pop/Tip/Rattle + Glasses Slip + Neckwear Secondary Follow-Through!)
    def make_acc_anim(
        name: str,
        dur: int,
        loop: str,
        hy: list,
        hrot: list,
        hsy: list,
        gy: list,
        grot: list,
        ny: list,
        nrot: list,
    ) -> ET.Element:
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
        add_double_track(a, neck_sway_id, 14, ny, ids)
        add_double_track(a, neck_sway_id, 15, nrot, ids)
        return a

    acc_neutral = make_acc_anim(
        "looney_acc_neutral", 6, "oneShot",
        [(0, 0.0, "hold", None)], [(0, 0.0, "hold", None)], [(0, 1.0, "hold", None)],
        [(0, 0.0, "hold", None)], [(0, 0.0, "hold", None)],
        [(0, 0.0, "hold", None)], [(0, 0.0, "hold", None)],
    )
    # Sustained shocked pose: pose_shocked ALREADY lifts HatPivot by -16..-28px; keep HatPopOffset at -14/-10
    # so combined pop stays a crisp -26..-42px with >=6px top artboard margin even on lanky+vulture+wig+birdcage!
    acc_shocked_hold = make_acc_anim(
        "looney_acc_shocked", 42, "oneShot",
        [(0, 4.0, "cubic", (0.1, 0, 0.2, 1)), (3, 4.0, "cubic", (0.05, 0.85, 0.2, 1.0)), (10, -14.0, "cubic", (0.4, 0, 0.6, 1)), (16, -11.0, "cubic", (0.7, 0, 0.9, 1)), (26, -10.0, "elastic", (1, 1.05, 0.34)), (42, -10.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (10, 0.14, "cubic", (0.4, 0, 0.6, 1)), (16, 0.11, "cubic", (0.6, 0, 0.8, 1)), (26, 0.09, "elastic", (1, 0.95, 0.34)), (42, 0.09, "linear", None)],
        [(0, 0.88, "cubic", (0.1, 0, 0.2, 1)), (10, 1.08, "cubic", (0.4, 0, 0.6, 1)), (26, 1.02, "elastic", (1, 1.0, 0.34)), (42, 1.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (5, -42.0, "cubic", (0.1, 0, 0.2, 1)), (16, -38.0, "cubic", (0.4, 0, 0.6, 1)), (28, -36.0, "elastic", (1, 1.05, 0.34)), (42, -36.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (8, -0.18, "cubic", (0.4, 0, 0.6, 1)), (16, -0.15, "cubic", (0.6, 0, 0.8, 1)), (28, -0.14, "elastic", (1, 0.95, 0.34)), (42, -0.14, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (8, -9.0, "elastic", (1, 1.1, 0.30)), (32, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (8, 0.16, "elastic", (1, 1.0, 0.30)), (32, 0.0, "linear", None)],
    )
    # One-shot loseWince trigger: pops hat & glasses cleanly onto brow and snaps back to neutral!
    acc_pop = make_acc_anim(
        "looney_acc_pop", 42, "oneShot",
        [(0, 4.0, "cubic", (0.1, 0, 0.2, 1)), (3, 4.0, "cubic", (0.05, 0.85, 0.2, 1.0)), (10, -22.0, "cubic", (0.4, 0, 0.6, 1)), (16, -16.0, "cubic", (0.7, 0, 0.9, 1)), (24, 4.0, "elastic", (1, 1.15, 0.30)), (42, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (10, 0.15, "cubic", (0.4, 0, 0.6, 1)), (16, 0.11, "cubic", (0.6, 0, 0.8, 1)), (24, -0.07, "elastic", (1, 1.0, 0.32)), (42, 0.0, "linear", None)],
        [(0, 0.88, "cubic", (0.1, 0, 0.2, 1)), (10, 1.08, "cubic", (0.4, 0, 0.6, 1)), (24, 0.86, "elastic", (1, 1.1, 0.32)), (42, 1.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (5, -42.0, "cubic", (0.1, 0, 0.2, 1)), (16, -38.0, "cubic", (0.4, 0, 0.6, 1)), (26, 3.0, "elastic", (1, 1.05, 0.34)), (42, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (8, -0.18, "cubic", (0.4, 0, 0.6, 1)), (16, -0.15, "cubic", (0.6, 0, 0.8, 1)), (26, 0.06, "elastic", (1, 0.95, 0.34)), (42, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (8, -9.0, "elastic", (1, 1.1, 0.30)), (32, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (8, 0.16, "elastic", (1, 1.0, 0.30)), (32, 0.0, "linear", None)],
    )
    # RuleSet v6 Flip-Flop Scandal Double-Take: two-beat hat wobble & glasses brow-pop!
    acc_flipflop = make_acc_anim(
        "looney_acc_flip_flop", 54, "oneShot",
        [(0, 4.0, "cubic", (0.1, 0, 0.2, 1)), (8, -26.0, "cubic", (0.3, 0, 0.5, 1)), (22, -12.0, "cubic", (0.1, 0, 0.2, 1)), (30, -22.0, "cubic", (0.4, 0, 0.6, 1)), (44, 4.0, "elastic", (1, 1.05, 0.32)), (54, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (8, -0.20, "cubic", (0.1, 0, 0.2, 1)), (24, 0.20, "cubic", (0.1, 0, 0.2, 1)), (38, -0.09, "elastic", (1, 1.0, 0.32)), (54, 0.0, "linear", None)],
        [(0, 0.88, "cubic", (0.1, 0, 0.2, 1)), (8, 1.10, "cubic", (0.3, 0, 0.5, 1)), (30, 1.08, "cubic", (0.3, 0, 0.5, 1)), (54, 1.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (6, -42.0, "cubic", (0.2, 0, 0.4, 1)), (28, -38.0, "cubic", (0.4, 0, 0.6, 1)), (44, 4.0, "elastic", (1, 1.0, 0.32)), (54, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (8, -0.20, "cubic", (0.2, 0, 0.4, 1)), (24, -0.12, "cubic", (0.2, 0, 0.4, 1)), (54, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (8, -11.0, "elastic", (1, 1.1, 0.28)), (28, -7.0, "cubic", (0.2, 0, 0.4, 1)), (54, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (8, 0.22, "cubic", (0.1, 0, 0.2, 1)), (24, -0.20, "cubic", (0.2, 0, 0.4, 1)), (54, 0.0, "linear", None)],
    )
    # RuleSet v6 Conviction Clash intense hat rattle & forward glare!
    acc_clash = make_acc_anim(
        "looney_acc_clash", 54, "oneShot",
        [(0, 2.0, "cubic", (0.1, 0, 0.2, 1)), (8, -18.0, "cubic", (0.2, 0, 0.4, 1)), (20, 4.0, "cubic", (0.1, 0, 0.2, 1)), (28, -16.0, "elastic", (1, 1.0, 0.30)), (54, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (10, -0.10, "cubic", (0.1, 0, 0.2, 1)), (24, 0.12, "cubic", (0.2, 0, 0.4, 1)), (54, 0.0, "linear", None)],
        [(0, 0.94, "cubic", (0.1, 0, 0.2, 1)), (10, 1.08, "cubic", (0.2, 0, 0.4, 1)), (54, 1.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (8, -14.0, "cubic", (0.2, 0, 0.4, 1)), (42, -10.0, "cubic", (0.4, 0, 0.6, 1)), (54, 0.0, "linear", None)],
        [(0, 0.0, "hold", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (12, -5.0, "elastic", (1, 0.9, 0.30)), (54, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (12, 0.14, "elastic", (1, 0.9, 0.30)), (54, 0.0, "linear", None)],
    )
    # RuleSet v6 Authentic Mirror (+1%) jaunty hat-tip & clean brow eyewear push!
    acc_mirror = make_acc_anim(
        "looney_acc_mirror", 60, "oneShot",
        [(0, 0.0, "cubic", (0.15, 0, 0.3, 1)), (12, -12.0, "cubic", (0.3, 0, 0.5, 1)), (40, -10.0, "cubic", (0.4, 0, 0.6, 1)), (52, 2.0, "elastic", (1, 0.9, 0.34)), (60, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.15, 0, 0.3, 1)), (12, -0.18, "cubic", (0.3, 0, 0.5, 1)), (40, -0.14, "cubic", (0.4, 0, 0.6, 1)), (60, 0.0, "linear", None)],
        [(0, 0.98, "cubic", (0.2, 0, 0.4, 1)), (14, 1.05, "cubic", (0.3, 0, 0.5, 1)), (60, 1.0, "linear", None)],
        [(0, 0.0, "cubic", (0.15, 0, 0.3, 1)), (10, -36.0, "cubic", (0.3, 0, 0.5, 1)), (46, -34.0, "cubic", (0.4, 0, 0.6, 1)), (60, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (14, -0.06, "cubic", (0.3, 0, 0.5, 1)), (60, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (14, -4.5, "elastic", (1, 0.9, 0.32)), (60, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (14, -0.10, "elastic", (1, 0.9, 0.32)), (60, 0.0, "linear", None)],
    )
    # RuleSet v6 100% Poll Sweep jubilant hat-tilt (capped at -10px so birdcage+wig stays 100% inside 680x880 during jump!) & forehead shades push!
    acc_sweep = make_acc_anim(
        "looney_acc_sweep", 66, "oneShot",
        [(0, 3.0, "cubic", (0.1, 0, 0.2, 1)), (10, -10.0, "cubic", (0.25, 0, 0.45, 1)), (30, -6.0, "cubic", (0.2, 0, 0.4, 1)), (42, -10.0, "cubic", (0.35, 0, 0.55, 1)), (56, 3.0, "elastic", (1, 1.0, 0.32)), (66, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (12, -0.16, "cubic", (0.25, 0, 0.45, 1)), (36, 0.14, "cubic", (0.25, 0, 0.45, 1)), (66, 0.0, "linear", None)],
        [(0, 0.94, "cubic", (0.1, 0, 0.2, 1)), (12, 1.06, "cubic", (0.3, 0, 0.5, 1)), (42, 1.04, "cubic", (0.3, 0, 0.5, 1)), (66, 1.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (8, -36.0, "cubic", (0.2, 0, 0.4, 1)), (50, -34.0, "cubic", (0.4, 0, 0.6, 1)), (66, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.15, 0, 0.3, 1)), (12, -0.10, "cubic", (0.3, 0, 0.5, 1)), (66, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (12, -8.0, "elastic", (1, 1.05, 0.30)), (38, -6.0, "cubic", (0.2, 0, 0.4, 1)), (66, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (12, 0.16, "cubic", (0.2, 0, 0.4, 1)), (38, -0.14, "cubic", (0.2, 0, 0.4, 1)), (66, 0.0, "linear", None)],
    )
    # Static 1-frame Reduce-Motion accessory key-poses (rm_pose_shocked holds HatPivot at -106 = -12px!)
    acc_rm_shocked = make_acc_anim(
        "looney_acc_rm_shocked", 6, "oneShot",
        [(0, -8.0, "hold", None)], [(0, 0.09, "hold", None)], [(0, 1.0, "hold", None)],
        [(0, -36.0, "hold", None)], [(0, -0.14, "hold", None)],
        [(0, 0.0, "hold", None)], [(0, 0.0, "hold", None)],
    )
    acc_rm_droop = make_acc_anim(
        "looney_acc_rm_droop", 6, "oneShot",
        [(0, 7.0, "hold", None)], [(0, 0.11, "hold", None)], [(0, 0.96, "hold", None)],
        [(0, 6.5, "hold", None)], [(0, 0.12, "hold", None)],
        [(0, 5.0, "hold", None)], [(0, -0.10, "hold", None)],
    )
    acc_rm_smug = make_acc_anim(
        "looney_acc_rm_smug", 6, "oneShot",
        [(0, -4.5, "hold", None)], [(0, -0.07, "hold", None)], [(0, 1.02, "hold", None)],
        [(0, -1.5, "hold", None)], [(0, -0.03, "hold", None)],
        [(0, 0.0, "hold", None)], [(0, 0.0, "hold", None)],
    )
    acc_tip = make_acc_anim(
        "looney_acc_tip", 42, "oneShot",
        [(0, 0.0, "cubic", (0.15, 0, 0.3, 1)), (10, -28.0, "cubic", (0.4, 0, 0.6, 1)), (22, -26.0, "cubic", (0.5, 0, 0.7, 1)), (30, 3.0, "elastic", (1, 0.9, 0.34)), (42, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.15, 0, 0.3, 1)), (10, -0.32, "cubic", (0.4, 0, 0.6, 1)), (22, -0.28, "cubic", (0.5, 0, 0.7, 1)), (30, 0.06, "elastic", (1, 0.85, 0.34)), (42, 0.0, "linear", None)],
        [(0, 1.0, "cubic", (0.2, 0, 0.4, 1)), (10, 1.08, "cubic", (0.4, 0, 0.6, 1)), (30, 0.92, "elastic", (1, 0.85, 0.34)), (42, 1.0, "linear", None)],
        [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (10, -4.0, "cubic", (0.4, 0, 0.6, 1)), (30, 0.0, "linear", None)],
        [(0, 0.0, "hold", None)],
        [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (14, -5.0, "cubic", (0.4, 0, 0.6, 1)), (34, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (14, -0.10, "cubic", (0.4, 0, 0.6, 1)), (34, 0.0, "linear", None)],
    )
    acc_jolt = make_acc_anim(
        "looney_acc_jolt", 20, "oneShot",
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (5, -14.0, "elastic", (1, 0.95, 0.34)), (20, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (5, 0.11, "elastic", (1, 0.9, 0.34)), (20, 0.0, "linear", None)],
        [(0, 1.0, "cubic", (0.1, 0, 0.2, 1)), (5, 1.08, "elastic", (1, 0.9, 0.34)), (20, 1.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (5, -5.0, "elastic", (1, 0.9, 0.34)), (20, 0.0, "linear", None)],
        [(0, 0.0, "hold", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (6, -4.5, "elastic", (1, 0.9, 0.34)), (20, 0.0, "linear", None)],
        [(0, 0.0, "cubic", (0.1, 0, 0.2, 1)), (6, 0.09, "elastic", (1, 0.9, 0.34)), (20, 0.0, "linear", None)],
    )
    acc_droop = make_acc_anim(
        "looney_acc_droop", 60, "loop",
        [(0, 6.0, "cubic", (0.4, 0, 0.6, 1)), (30, 8.5, "cubic", (0.4, 0, 0.6, 1)), (60, 6.0, "linear", None)],
        [(0, 0.09, "cubic", (0.4, 0, 0.6, 1)), (30, 0.13, "cubic", (0.4, 0, 0.6, 1)), (60, 0.09, "linear", None)],
        [(0, 0.96, "hold", None), (60, 0.96, "hold", None)],
        [(0, 6.0, "cubic", (0.4, 0, 0.6, 1)), (30, 7.5, "cubic", (0.4, 0, 0.6, 1)), (60, 6.0, "linear", None)],
        [(0, 0.11, "cubic", (0.4, 0, 0.6, 1)), (30, 0.14, "cubic", (0.4, 0, 0.6, 1)), (60, 0.11, "linear", None)],
        [(0, 4.0, "cubic", (0.4, 0, 0.6, 1)), (30, 7.0, "cubic", (0.4, 0, 0.6, 1)), (60, 4.0, "linear", None)],
        [(0, -0.08, "cubic", (0.4, 0, 0.6, 1)), (30, -0.12, "cubic", (0.4, 0, 0.6, 1)), (60, -0.08, "linear", None)],
    )
    acc_smug = make_acc_anim(
        "looney_acc_smug", 72, "loop",
        [(0, -3.0, "cubic", (0.4, 0, 0.6, 1)), (36, -6.0, "cubic", (0.4, 0, 0.6, 1)), (72, -3.0, "linear", None)],
        [(0, -0.09, "cubic", (0.4, 0, 0.6, 1)), (36, -0.04, "cubic", (0.4, 0, 0.6, 1)), (72, -0.09, "linear", None)],
        [(0, 1.02, "hold", None), (72, 1.02, "hold", None)],
        [(0, -2.5, "cubic", (0.4, 0, 0.6, 1)), (36, -0.5, "cubic", (0.4, 0, 0.6, 1)), (72, -2.5, "linear", None)],
        [(0, -0.03, "hold", None), (72, -0.03, "hold", None)],
        [(0, -1.5, "cubic", (0.4, 0, 0.6, 1)), (36, 1.0, "cubic", (0.4, 0, 0.6, 1)), (72, -1.5, "linear", None)],
        [(0, 0.04, "cubic", (0.4, 0, 0.6, 1)), (36, -0.04, "cubic", (0.4, 0, 0.6, 1)), (72, 0.04, "linear", None)],
    )
    acc_deadlock = make_acc_anim(
        "looney_acc_deadlock", 18, "loop",
        [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (4, -14.0, "cubic", (0.3, 0, 0.5, 1)), (9, -2.0, "cubic", (0.2, 0, 0.4, 1)), (13, -11.0, "cubic", (0.3, 0, 0.5, 1)), (18, 0.0, "linear", None)],
        [(0, -0.05, "cubic", (0.2, 0, 0.4, 1)), (5, 0.08, "cubic", (0.2, 0, 0.4, 1)), (11, -0.07, "cubic", (0.2, 0, 0.4, 1)), (18, -0.05, "linear", None)],
        [(0, 0.96, "cubic", (0.2, 0, 0.4, 1)), (4, 1.08, "cubic", (0.3, 0, 0.5, 1)), (9, 0.97, "cubic", (0.2, 0, 0.4, 1)), (18, 0.96, "linear", None)],
        [(0, -1.0, "cubic", (0.2, 0, 0.4, 1)), (9, 2.5, "cubic", (0.2, 0, 0.4, 1)), (18, -1.0, "linear", None)],
        [(0, 0.03, "cubic", (0.2, 0, 0.4, 1)), (9, -0.03, "cubic", (0.2, 0, 0.4, 1)), (18, 0.03, "linear", None)],
        [(0, -2.0, "cubic", (0.2, 0, 0.4, 1)), (9, 2.0, "cubic", (0.2, 0, 0.4, 1)), (18, -2.0, "linear", None)],
        [(0, 0.06, "cubic", (0.2, 0, 0.4, 1)), (9, -0.06, "cubic", (0.2, 0, 0.4, 1)), (18, 0.06, "linear", None)],
    )
    # Bouncy secondary neckwear & hat flutter during speaking and dancing!
    acc_flutter = make_acc_anim(
        "looney_acc_flutter", 36, "loop",
        [(0, 1.5, "cubic", (0.3, 0, 0.5, 1)), (18, -5.5, "cubic", (0.3, 0, 0.5, 1)), (36, 1.5, "linear", None)],
        [(0, -0.05, "cubic", (0.3, 0, 0.5, 1)), (18, 0.06, "cubic", (0.3, 0, 0.5, 1)), (36, -0.05, "linear", None)],
        [(0, 0.98, "cubic", (0.3, 0, 0.5, 1)), (18, 1.03, "cubic", (0.3, 0, 0.5, 1)), (36, 0.98, "linear", None)],
        [(0, 0.0, "hold", None), (36, 0.0, "hold", None)],
        [(0, 0.0, "hold", None), (36, 0.0, "hold", None)],
        [(0, 2.0, "cubic", (0.3, 0, 0.5, 1)), (18, -4.5, "cubic", (0.3, 0, 0.5, 1)), (36, 2.0, "linear", None)],
        [(0, -0.09, "cubic", (0.3, 0, 0.5, 1)), (18, 0.10, "cubic", (0.3, 0, 0.5, 1)), (36, -0.09, "linear", None)],
    )

    acc_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "LooneyAccessoryLayer", "id": ids.next()})
    acc_entry = ET.SubElement(acc_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    acc_any = ET.SubElement(acc_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(acc_layer, "ExitState", {"x": "940", "y": "-180", "id": ids.next()})

    st_acc_neu = ET.SubElement(acc_layer, "AnimationState", {"x": "220", "y": "0", "animationId": acc_neutral.get("id"), "id": ids.next()})
    st_acc_pop = ET.SubElement(acc_layer, "AnimationState", {"x": "460", "y": "0", "animationId": acc_pop.get("id"), "id": ids.next()})
    st_acc_shk = ET.SubElement(acc_layer, "AnimationState", {"x": "460", "y": "300", "animationId": acc_shocked_hold.get("id"), "id": ids.next()})
    st_acc_tip = ET.SubElement(acc_layer, "AnimationState", {"x": "700", "y": "0", "animationId": acc_tip.get("id"), "id": ids.next()})
    st_acc_jlt = ET.SubElement(acc_layer, "AnimationState", {"x": "940", "y": "0", "animationId": acc_jolt.get("id"), "id": ids.next()})
    st_acc_drp = ET.SubElement(acc_layer, "AnimationState", {"x": "220", "y": "160", "animationId": acc_droop.get("id"), "id": ids.next()})
    st_acc_smg = ET.SubElement(acc_layer, "AnimationState", {"x": "460", "y": "160", "animationId": acc_smug.get("id"), "id": ids.next()})
    st_acc_dlk = ET.SubElement(acc_layer, "AnimationState", {"x": "700", "y": "160", "animationId": acc_deadlock.get("id"), "id": ids.next()})
    st_acc_flt = ET.SubElement(acc_layer, "AnimationState", {"x": "940", "y": "160", "animationId": acc_flutter.get("id"), "id": ids.next()})
    st_acc_rm_shk = ET.SubElement(acc_layer, "AnimationState", {"x": "220", "y": "300", "animationId": acc_rm_shocked.get("id"), "id": ids.next()})
    st_acc_rm_drp = ET.SubElement(acc_layer, "AnimationState", {"x": "700", "y": "300", "animationId": acc_rm_droop.get("id"), "id": ids.next()})
    st_acc_rm_smg = ET.SubElement(acc_layer, "AnimationState", {"x": "940", "y": "300", "animationId": acc_rm_smug.get("id"), "id": ids.next()})

    make_transition(acc_entry, st_acc_neu.get("id"), ids, duration=0)  # type: ignore[arg-type]

    for pname, st in (
        ("idle", st_acc_neu),
        ("speaking", st_acc_flt),
        ("dancing", st_acc_flt),
        ("victorious", st_acc_flt),
        ("smug", st_acc_smg),
        ("deadlock", st_acc_dlk),
        ("shocked", st_acc_shk),
        ("defeated", st_acc_drp),
    ):
        tr = make_transition(acc_any, st.get("id"), ids, duration=50)  # type: ignore[arg-type]
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[pname])
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    # Static 0ms Reduce-Motion accessory states (keeps shocked glasses/hat popped cleanly above eyes!)
    for pname, st in (
        ("idle", st_acc_neu),
        ("speaking", st_acc_neu),
        ("dancing", st_acc_neu),
        ("victorious", st_acc_neu),
        ("deadlock", st_acc_neu),
        ("smug", st_acc_rm_smg),
        ("shocked", st_acc_rm_shk),
        ("defeated", st_acc_rm_drp),
    ):
        tr_acc_rm = make_transition(acc_any, st.get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(tr_acc_rm, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[pname])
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

    # Disjoint V6HeadAccReactionLayer (placed AFTER LooneyHeadLayer & LooneyAccessoryLayer!):
    # Merges head squash + hat/glasses pop tracks so flipFlopWince & convictionClash play uninterrupted
    # during ANY sustained pose and exit cleanly to empty `v6_react_ha_off`!
    v6_ha_off = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "v6_react_ha_off", "id": ids.next()})
    for ko in list(lh_flipflop.findall("KeyedObject")):
        acc_flipflop.append(ko)
    candidate_ab.remove(lh_flipflop)
    for ko in list(lh_clash.findall("KeyedObject")):
        acc_clash.append(ko)
    candidate_ab.remove(lh_clash)
    for ko in list(lh_mirror.findall("KeyedObject")):
        acc_mirror.append(ko)
    candidate_ab.remove(lh_mirror)
    for ko in list(lh_sweep.findall("KeyedObject")):
        acc_sweep.append(ko)
    candidate_ab.remove(lh_sweep)

    v6_ha_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "V6HeadAccReactionLayer", "id": ids.next()})
    v6_ha_entry = ET.SubElement(v6_ha_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    v6_ha_any = ET.SubElement(v6_ha_layer, "AnyState", {"x": "0", "y": "-160", "id": ids.next()})
    ET.SubElement(v6_ha_layer, "ExitState", {"x": "740", "y": "-160", "id": ids.next()})
    st_v6_ha_off = ET.SubElement(v6_ha_layer, "AnimationState", {"x": "200", "y": "0", "animationId": v6_ha_off.get("id"), "id": ids.next()})
    st_v6_ha_ff = ET.SubElement(v6_ha_layer, "AnimationState", {"x": "460", "y": "0", "animationId": acc_flipflop.get("id"), "id": ids.next()})
    st_v6_ha_cl = ET.SubElement(v6_ha_layer, "AnimationState", {"x": "700", "y": "0", "animationId": acc_clash.get("id"), "id": ids.next()})
    st_v6_ha_mr = ET.SubElement(v6_ha_layer, "AnimationState", {"x": "460", "y": "160", "animationId": acc_mirror.get("id"), "id": ids.next()})
    st_v6_ha_sw = ET.SubElement(v6_ha_layer, "AnimationState", {"x": "700", "y": "160", "animationId": acc_sweep.get("id"), "id": ids.next()})
    make_transition(v6_ha_entry, st_v6_ha_off.get("id"), ids, duration=0)  # type: ignore[arg-type]
    for prop_id, tst in (
        (cand_flipflop_prop, st_v6_ha_ff),
        (cand_clash_prop, st_v6_ha_cl),
        (cand_mirror_prop, st_v6_ha_mr),
        (cand_sweep_prop, st_v6_ha_sw),
    ):
        tr_ha = make_transition(v6_ha_any, tst.get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(tr_ha, f"{cand_vm_id}-{prop_id}", ids, is_trigger=True)
        make_vm_cond(tr_ha, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
        make_transition(tst, st_v6_ha_off.get("id"), ids, duration=0, exit_time=100)  # type: ignore[arg-type]

    # 9. Hand-inked 1920s Vaudeville Walking Cane prop on `R_Wrist` + disjoint `VaudevilleCaneLayer`
    r_wrist = find_by_name(candidate_ab, "Bone", "R_Wrist")
    cane_node_id = ids.next()
    cane_node = ET.SubElement(
        r_wrist,
        "Node",
        {
            "x": "24.0",
            "y": "4.0",
            "rotation": "-1.25",
            "opacity": "0.0",
            "name": "VaudevilleCaneProp",
            "id": cane_node_id,
        },
    )
    # Polished ebony shaft (wide enough to read unmistakably on mobile + bold 1920s ink stroke)
    add_polygon_shape(
        cane_node,
        "CaneShaft",
        [(-6.5, -14.0), (6.5, -14.0), (4.5, 162.0), (-4.5, 162.0)],
        ids,
        fill_color="FF281B14",
        stroke_color="FF120B07",
        stroke_width=3.6,
    )
    # Warm specular mahogany sheen strip along shaft
    add_polygon_shape(
        cane_node,
        "CaneSheen",
        [(-2.4, -4.0), (0.8, -4.0), (0.4, 146.0), (-1.8, 146.0)],
        ids,
        fill_color="FF6E503B",
        stroke_color=None,
    )
    # Burnished brass collar band right below crook
    add_polygon_shape(
        cane_node,
        "CaneCollar",
        [(-8.0, -16.0), (8.0, -16.0), (7.5, -4.0), (-7.5, -4.0)],
        ids,
        fill_color="FFEAB848",
        stroke_color="FF120B07",
        stroke_width=3.0,
    )
    # Ornate curved brass vaudeville J-crook handle
    add_polygon_shape(
        cane_node,
        "CaneBrassCrook",
        [
            (-7.0, -14.0), (-7.0, -40.0), (-4.0, -54.0), (8.0, -60.0),
            (22.0, -57.0), (31.0, -46.0), (32.0, -30.0), (24.0, -24.0),
            (18.0, -29.0), (19.0, -41.0), (13.0, -46.0), (6.0, -44.0),
            (6.0, -14.0),
        ],
        ids,
        fill_color="FFF2C556",
        stroke_color="FF120B07",
        stroke_width=3.6,
    )
    # Bright cream-gold highlight on crook crest
    add_polygon_shape(
        cane_node,
        "CaneCrookGlint",
        [(-1.0, -48.0), (8.0, -54.0), (19.0, -51.0), (23.0, -44.0)],
        ids,
        fill_color=None,
        stroke_color="FFFFF4C2",
        stroke_width=3.0,
        closed=False,
    )
    # Gleaming brass ferrule tip
    add_polygon_shape(
        cane_node,
        "CaneFerrule",
        [(-5.0, 146.0), (5.0, 146.0), (4.0, 174.0), (-4.0, 174.0)],
        ids,
        fill_color="FFEAB848",
        stroke_color="FF120B07",
        stroke_width=3.2,
    )
    # Crisp 4-point brass sparkle star beside the crook handle
    add_polygon_shape(
        cane_node,
        "CaneStarGlint",
        [
            (32.0, -66.0), (35.5, -56.5), (45.0, -53.0), (35.5, -49.5),
            (32.0, -40.0), (28.5, -49.5), (19.0, -53.0), (28.5, -56.5),
        ],
        ids,
        fill_color="FFFFEE9E",
        stroke_color="FF120B07",
        stroke_width=2.2,
    )

    cane_hidden_id = ids.next()
    cane_hidden = ET.SubElement(
        candidate_ab,
        "LinearAnimation",
        {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "cane_hidden", "id": cane_hidden_id},
    )
    add_double_track(cane_hidden, cane_node_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(cane_hidden, cane_node_id, 15, [(0, -1.25, "hold", None)], ids)

    cane_shown_id = ids.next()
    cane_shown = ET.SubElement(
        candidate_ab,
        "LinearAnimation",
        {"fps": "60", "duration": "84", "loopValue": "loop", "name": "cane_shown", "id": cane_shown_id},
    )
    add_double_track(cane_shown, cane_node_id, 18, [(0, 1.0, "hold", None), (84, 1.0, "hold", None)], ids)
    add_double_track(
        cane_shown,
        cane_node_id,
        15,
        [
            (0, -1.25, "cubic", (0.25, 0, 0.45, 1)),
            (18, -0.32, "cubic", (0.25, 0, 0.45, 1)),
            (44, -2.18, "cubic", (0.25, 0, 0.45, 1)),
            (66, -0.58, "cubic", (0.25, 0, 0.45, 1)),
            (84, -1.25, "linear", None),
        ],
        ids,
    )

    cane_rm_id = ids.next()
    cane_rm = ET.SubElement(
        candidate_ab,
        "LinearAnimation",
        {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "cane_rm_static", "id": cane_rm_id},
    )
    add_double_track(cane_rm, cane_node_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(cane_rm, cane_node_id, 15, [(0, -1.25, "hold", None)], ids)

    celeb_enum = find_by_name(root, "DataEnumCustom", "CelebrationKind")
    celeb_val_ids = {
        v.get("key"): v.get("id")
        for v in celeb_enum.findall("DataEnumValue")
        if v.get("key") and v.get("id")
    }
    cand_celeb_prop = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", "celebration").get("id")
    assert cand_celeb_prop and "vaudeville_cane_bow" in celeb_val_ids

    cane_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "VaudevilleCaneLayer", "id": ids.next()})
    cane_entry = ET.SubElement(cane_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    ET.SubElement(cane_layer, "AnyState", {"x": "0", "y": "-140", "id": ids.next()})
    ET.SubElement(cane_layer, "ExitState", {"x": "720", "y": "-140", "id": ids.next()})

    st_cane_hide = ET.SubElement(
        cane_layer, "AnimationState", {"x": "220", "y": "0", "animationId": cane_hidden_id, "id": ids.next()}
    )
    st_cane_show = ET.SubElement(
        cane_layer, "AnimationState", {"x": "480", "y": "0", "animationId": cane_shown_id, "id": ids.next()}
    )
    st_cane_rm = ET.SubElement(
        cane_layer, "AnimationState", {"x": "480", "y": "140", "animationId": cane_rm_id, "id": ids.next()}
    )
    make_transition(cane_entry, st_cane_hide.get("id"), ids, duration=0)  # type: ignore[arg-type]

    tr_show = make_transition(st_cane_hide, st_cane_show.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_show, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["victorious"])
    make_vm_cond(
        tr_show,
        f"{cand_vm_id}-{cand_celeb_prop}",
        ids,
        enum_val_id=celeb_val_ids["vaudeville_cane_bow"],
    )
    make_vm_cond(tr_show, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    tr_cane_rm = make_transition(st_cane_hide, st_cane_rm.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_cane_rm, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["victorious"])
    make_vm_cond(tr_cane_rm, f"{cand_vm_id}-{cand_celeb_prop}", ids, enum_val_id=celeb_val_ids["vaudeville_cane_bow"])
    make_vm_cond(tr_cane_rm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)

    tr_cane_show_to_rm = make_transition(st_cane_show, st_cane_rm.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_cane_show_to_rm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)
    tr_cane_rm_to_show = make_transition(st_cane_rm, st_cane_show.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_cane_rm_to_show, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    for src_st in (st_cane_show, st_cane_rm):
        for other_pose, other_pid in pose_value_ids.items():
            if other_pose != "victorious":
                tr_hide_p = make_transition(src_st, st_cane_hide.get("id"), ids, duration=0)  # type: ignore[arg-type]
                make_vm_cond(tr_hide_p, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=other_pid)
        for other_celeb, other_cid in celeb_val_ids.items():
            if other_celeb != "vaudeville_cane_bow":
                tr_hide_c = make_transition(src_st, st_cane_hide.get("id"), ids, duration=0)  # type: ignore[arg-type]
                make_vm_cond(tr_hide_c, f"{cand_vm_id}-{cand_celeb_prop}", ids, enum_val_id=other_cid)

    # 10. Hand-inked 1920s Campaign Gavel prop on `R_Wrist` + disjoint `CampaignGavelLayer`
    gavel_node_id = ids.next()
    gavel_node = ET.SubElement(
        r_wrist,
        "Node",
        {
            "x": "24.0",
            "y": "0.0",
            "rotation": "1.95",
            "opacity": "0.0",
            "name": "CampaignGavelProp",
            "id": gavel_node_id,
        },
    )
    # Crisp 4-point brass sparkle star above gavel head (earlier XML sibling = drawn IN FRONT in Rive!)
    add_polygon_shape(
        gavel_node,
        "GavelSparkStar",
        [
            (40.0, -120.0), (43.5, -110.5), (53.0, -107.0), (43.5, -103.5),
            (40.0, -94.0), (36.5, -103.5), (27.0, -107.0), (36.5, -110.5),
        ],
        ids,
        fill_color="FFFFF0A4",
        stroke_color="FF140D09",
        stroke_width=2.2,
    )
    # Warm specular shine strip across mallet top (drawn IN FRONT of mallet barrel)
    add_polygon_shape(
        gavel_node,
        "GavelHeadGlint",
        [(-18.0, -89.0), (18.0, -89.0), (18.0, -82.0), (-18.0, -82.0)],
        ids,
        fill_color="FFA6653E",
        stroke_color=None,
    )
    # Twin gleaming burnished brass strike bands on mallet ends (drawn IN FRONT of mallet barrel)
    add_polygon_shape(
        gavel_node,
        "GavelBandL",
        [(-38.0, -97.0), (-23.0, -97.0), (-23.0, -63.0), (-38.0, -63.0)],
        ids,
        fill_color="FFF4C858",
        stroke_color="FF140D09",
        stroke_width=3.0,
    )
    add_polygon_shape(
        gavel_node,
        "GavelBandR",
        [(23.0, -97.0), (38.0, -97.0), (38.0, -63.0), (23.0, -63.0)],
        ids,
        fill_color="FFF4C858",
        stroke_color="FF140D09",
        stroke_width=3.0,
    )
    # Heavy walnut gavel mallet barrel projecting boldly above the raised hand
    add_polygon_shape(
        gavel_node,
        "GavelHead",
        [(-44.0, -96.0), (44.0, -96.0), (48.0, -80.0), (44.0, -64.0), (-44.0, -64.0), (-48.0, -80.0)],
        ids,
        fill_color="FF663218",
        stroke_color="FF140D09",
        stroke_width=3.8,
    )
    # Brass pommel cap & wood highlight (drawn IN FRONT of handle)
    add_polygon_shape(
        gavel_node,
        "GavelPommel",
        [(-7.5, 30.0), (7.5, 30.0), (6.5, 42.0), (-6.5, 42.0)],
        ids,
        fill_color="FFF0C04E",
        stroke_color="FF140D09",
        stroke_width=3.0,
    )
    add_polygon_shape(
        gavel_node,
        "GavelHandleHighlight",
        [(-2.0, 28.0), (1.0, 28.0), (0.6, -60.0), (-1.6, -60.0)],
        ids,
        fill_color="FF8F5230",
        stroke_color=None,
    )
    # Turned mahogany gavel handle (gripped near y=0, mallet head projecting OUTWARD along -y -> upward in world!)
    add_polygon_shape(
        gavel_node,
        "GavelHandle",
        [(-5.5, 36.0), (5.5, 36.0), (4.8, -68.0), (-4.8, -68.0)],
        ids,
        fill_color="FF522814",
        stroke_color="FF140D09",
        stroke_width=3.5,
    )

    gavel_hidden_id = ids.next()
    gavel_hidden = ET.SubElement(
        candidate_ab,
        "LinearAnimation",
        {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "gavel_hidden", "id": gavel_hidden_id},
    )
    add_double_track(gavel_hidden, gavel_node_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(gavel_hidden, gavel_node_id, 15, [(0, 1.95, "hold", None)], ids)

    gavel_shown_id = ids.next()
    gavel_shown = ET.SubElement(
        candidate_ab,
        "LinearAnimation",
        {"fps": "60", "duration": "84", "loopValue": "loop", "name": "gavel_shown", "id": gavel_shown_id},
    )
    add_double_track(gavel_shown, gavel_node_id, 18, [(0, 1.0, "hold", None), (84, 1.0, "hold", None)], ids)
    add_double_track(
        gavel_shown,
        gavel_node_id,
        15,
        [
            (0, 1.95, "cubic", (0.2, 0, 0.4, 1)),
            (14, 1.35, "cubic", (0.2, 0, 0.35, 1)),
            (28, 2.55, "cubic", (0.2, 0, 0.4, 1)),
            (44, 1.30, "cubic", (0.2, 0, 0.35, 1)),
            (56, 2.65, "cubic", (0.2, 0, 0.4, 1)),
            (72, 1.75, "cubic", (0.3, 0, 0.5, 1)),
            (84, 1.95, "linear", None),
        ],
        ids,
    )

    gavel_clash_id = ids.next()
    gavel_clash = ET.SubElement(
        candidate_ab,
        "LinearAnimation",
        {"fps": "60", "duration": "54", "loopValue": "oneShot", "name": "gavel_clash_slam", "id": gavel_clash_id},
    )
    add_double_track(gavel_clash, gavel_node_id, 18, [(0, 1.0, "hold", None), (46, 1.0, "cubic", (0.4, 0, 0.6, 1)), (54, 0.0, "hold", None)], ids)
    add_double_track(
        gavel_clash,
        gavel_node_id,
        15,
        [
            (0, 1.25, "cubic", (0.10, 0, 0.20, 1)),
            (10, 0.90, "cubic", (0.10, 0, 0.20, 1)),
            (20, 2.75, "cubic", (0.10, 0, 0.20, 1)),
            (30, 1.15, "cubic", (0.10, 0, 0.20, 1)),
            (38, 2.65, "cubic", (0.10, 0, 0.20, 1)),
            (54, 1.95, "linear", None),
        ],
        ids,
    )

    gavel_rm_id = ids.next()
    gavel_rm = ET.SubElement(
        candidate_ab,
        "LinearAnimation",
        {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "gavel_rm_static", "id": gavel_rm_id},
    )
    add_double_track(gavel_rm, gavel_node_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(gavel_rm, gavel_node_id, 15, [(0, 1.65, "hold", None)], ids)

    assert "inaugural_salute" in celeb_val_ids
    gavel_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "CampaignGavelLayer", "id": ids.next()})
    gavel_entry = ET.SubElement(gavel_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    gavel_any = ET.SubElement(gavel_layer, "AnyState", {"x": "0", "y": "-140", "id": ids.next()})
    ET.SubElement(gavel_layer, "ExitState", {"x": "740", "y": "-140", "id": ids.next()})

    st_gavel_hide = ET.SubElement(
        gavel_layer, "AnimationState", {"x": "220", "y": "0", "animationId": gavel_hidden_id, "id": ids.next()}
    )
    st_gavel_show = ET.SubElement(
        gavel_layer, "AnimationState", {"x": "480", "y": "0", "animationId": gavel_shown_id, "id": ids.next()}
    )
    st_gavel_rm = ET.SubElement(
        gavel_layer, "AnimationState", {"x": "480", "y": "140", "animationId": gavel_rm_id, "id": ids.next()}
    )
    st_gavel_clash = ET.SubElement(
        gavel_layer, "AnimationState", {"x": "720", "y": "0", "animationId": gavel_clash_id, "id": ids.next()}
    )
    make_transition(gavel_entry, st_gavel_hide.get("id"), ids, duration=0)  # type: ignore[arg-type]

    # RuleSet v6 Conviction Clash flashes the antique brass gavel in the slamming hand!
    tr_g_clash = make_transition(gavel_any, st_gavel_clash.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_g_clash, f"{cand_vm_id}-{cand_clash_prop}", ids, is_trigger=True)
    make_vm_cond(tr_g_clash, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
    make_transition(st_gavel_clash, st_gavel_hide.get("id"), ids, duration=0, exit_time=100)  # type: ignore[arg-type]

    tr_g_show = make_transition(st_gavel_hide, st_gavel_show.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_g_show, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["victorious"])
    make_vm_cond(
        tr_g_show,
        f"{cand_vm_id}-{cand_celeb_prop}",
        ids,
        enum_val_id=celeb_val_ids["inaugural_salute"],
    )
    make_vm_cond(tr_g_show, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    tr_g_rm = make_transition(st_gavel_hide, st_gavel_rm.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_g_rm, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["victorious"])
    make_vm_cond(tr_g_rm, f"{cand_vm_id}-{cand_celeb_prop}", ids, enum_val_id=celeb_val_ids["inaugural_salute"])
    make_vm_cond(tr_g_rm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)

    tr_g_show_to_rm = make_transition(st_gavel_show, st_gavel_rm.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_g_show_to_rm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)
    tr_g_rm_to_show = make_transition(st_gavel_rm, st_gavel_show.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_g_rm_to_show, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    for src_st in (st_gavel_show, st_gavel_rm):
        for other_pose, other_pid in pose_value_ids.items():
            if other_pose != "victorious":
                tr_gh_p = make_transition(src_st, st_gavel_hide.get("id"), ids, duration=0)  # type: ignore[arg-type]
                make_vm_cond(tr_gh_p, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=other_pid)
        for other_celeb, other_cid in celeb_val_ids.items():
            if other_celeb != "inaugural_salute":
                tr_gh_c = make_transition(src_st, st_gavel_hide.get("id"), ids, duration=0)  # type: ignore[arg-type]
                make_vm_cond(tr_gh_c, f"{cand_vm_id}-{cand_celeb_prop}", ids, enum_val_id=other_cid)

    # 10b. Hand-inked 1920s Antique Brass Hand-Mirror prop (`AuthenticMirrorProp` on `R_Wrist` + `AuthenticMirrorLayer`)
    mirror_node_id = ids.next()
    mirror_node = ET.SubElement(
        r_wrist,
        "Node",
        {
            "x": "20.0",
            "y": "-4.0",
            "rotation": "1.65",
            "opacity": "0.0",
            "name": "AuthenticMirrorProp",
            "id": mirror_node_id,
        },
    )
    # Earlier XML siblings render IN FRONT in Rive: sparkles -> glass sheen -> oval glass -> brass bezel & handle -> Option A paper rim -> cast shadow!
    add_polygon_shape(
        mirror_node,
        "MirrorSparkTop",
        [
            (26.0, -142.0), (29.5, -133.5), (38.0, -130.0), (29.5, -126.5),
            (26.0, -118.0), (22.5, -126.5), (14.0, -130.0), (22.5, -133.5),
        ],
        ids,
        fill_color="FFFFF6C2",
        stroke_color="FF140D09",
        stroke_width=1.8,
    )
    add_polygon_shape(
        mirror_node,
        "MirrorSparkSide",
        [
            (-36.0, -96.0), (-33.5, -89.5), (-27.0, -87.0), (-33.5, -84.5),
            (-36.0, -78.0), (-38.5, -84.5), (-45.0, -87.0), (-38.5, -89.5),
        ],
        ids,
        fill_color="FFFFF0A4",
        stroke_color="FF140D09",
        stroke_width=1.6,
    )
    # Diagonal specular sheen bands across the silvered looking glass
    add_polygon_shape(
        mirror_node,
        "MirrorSheenWide",
        [(-19.0, -112.0), (-6.0, -120.0), (19.0, -76.0), (6.0, -68.0)],
        ids,
        fill_color="FFFAFDFF",
        stroke_color=None,
    )
    add_polygon_shape(
        mirror_node,
        "MirrorSheenThin",
        [(-25.0, -96.0), (-19.0, -101.0), (1.0, -68.0), (-5.0, -64.0)],
        ids,
        fill_color="FFEBF6FA",
        stroke_color=None,
    )
    # Silvered oval looking-glass face (16-gon smooth oval)
    mirror_glass_pts = [
        (math.cos(i * 2.0 * math.pi / 16.0) * 30.0, -94.0 + math.sin(i * 2.0 * math.pi / 16.0) * 40.0)
        for i in range(16)
    ]
    add_polygon_shape(
        mirror_node,
        "MirrorGlass",
        mirror_glass_pts,
        ids,
        fill_color="FFC6DFE8",
        stroke_color="FF1B2B33",
        stroke_width=2.2,
    )
    # Engraved antique brass crown crest + oval scalloped bezel
    add_polygon_shape(
        mirror_node,
        "MirrorCrownFinial",
        [(-14.0, -138.0), (-7.0, -150.0), (0.0, -156.0), (7.0, -150.0), (14.0, -138.0)],
        ids,
        fill_color="FFF0C252",
        stroke_color="FF140D09",
        stroke_width=2.6,
    )
    mirror_bezel_pts = [
        (math.cos(i * 2.0 * math.pi / 16.0) * 38.0, -94.0 + math.sin(i * 2.0 * math.pi / 16.0) * 48.0)
        for i in range(16)
    ]
    add_polygon_shape(
        mirror_node,
        "MirrorBezel",
        mirror_bezel_pts,
        ids,
        fill_color="FFE4B242",
        stroke_color="FF140D09",
        stroke_width=3.2,
    )
    # Brass collar ring + turned ebony/brass handle
    add_polygon_shape(
        mirror_node,
        "MirrorCollar",
        [(-10.0, -52.0), (10.0, -52.0), (8.5, -40.0), (-8.5, -40.0)],
        ids,
        fill_color="FFF4C858",
        stroke_color="FF140D09",
        stroke_width=2.6,
    )
    add_polygon_shape(
        mirror_node,
        "MirrorHandle",
        [(-7.0, -42.0), (7.0, -42.0), (9.5, 22.0), (5.5, 36.0), (-5.5, 36.0), (-9.5, 22.0)],
        ids,
        fill_color="FF522A16",
        stroke_color="FF140D09",
        stroke_width=3.0,
    )
    # Option A 2px warm cotton paper cutout rim + soft cast shadow behind mirror silhouette
    mirror_rim_pts = [
        (math.cos(i * 2.0 * math.pi / 16.0) * 42.0, -94.0 + math.sin(i * 2.0 * math.pi / 16.0) * 52.0)
        for i in range(16)
    ]
    add_polygon_shape(
        mirror_node,
        "MirrorHandleRim",
        [(-10.5, -46.0), (10.5, -46.0), (13.0, 23.0), (8.0, 40.0), (-8.0, 40.0), (-13.0, 23.0)],
        ids,
        fill_color="FFF6F1E1",
        stroke_color=None,
    )
    add_polygon_shape(
        mirror_node,
        "MirrorPaperRim",
        mirror_rim_pts,
        ids,
        fill_color="FFF6F1E1",
        stroke_color=None,
    )
    add_polygon_shape(
        mirror_node,
        "MirrorPaperShadow",
        [(x + 4.0, y + 5.0) for (x, y) in mirror_rim_pts],
        ids,
        fill_color="381F150E",
        stroke_color=None,
    )

    mirror_hidden_id = ids.next()
    mirror_hidden = ET.SubElement(
        candidate_ab,
        "LinearAnimation",
        {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "hand_mirror_hidden", "id": mirror_hidden_id},
    )
    add_double_track(mirror_hidden, mirror_node_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(mirror_hidden, mirror_node_id, 15, [(0, 1.65, "hold", None)], ids)

    mirror_shown_id = ids.next()
    mirror_shown = ET.SubElement(
        candidate_ab,
        "LinearAnimation",
        {"fps": "60", "duration": "60", "loopValue": "oneShot", "name": "hand_mirror_glint", "id": mirror_shown_id},
    )
    add_double_track(mirror_shown, mirror_node_id, 18, [(0, 1.0, "hold", None), (50, 1.0, "cubic", (0.4, 0, 0.6, 1)), (60, 0.0, "hold", None)], ids)
    add_double_track(
        mirror_shown,
        mirror_node_id,
        15,
        [
            (0, 1.85, "cubic", (0.14, 0, 0.24, 1)),
            (14, 1.44, "cubic", (0.2, 0, 0.4, 1)),
            (30, 1.68, "cubic", (0.2, 0, 0.4, 1)),
            (46, 1.48, "cubic", (0.3, 0, 0.5, 1)),
            (60, 1.75, "linear", None),
        ],
        ids,
    )

    mirror_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "AuthenticMirrorLayer", "id": ids.next()})
    mirror_entry = ET.SubElement(mirror_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    mirror_any = ET.SubElement(mirror_layer, "AnyState", {"x": "0", "y": "-140", "id": ids.next()})
    ET.SubElement(mirror_layer, "ExitState", {"x": "540", "y": "-140", "id": ids.next()})
    st_mirror_hide = ET.SubElement(mirror_layer, "AnimationState", {"x": "220", "y": "0", "animationId": mirror_hidden_id, "id": ids.next()})
    st_mirror_show = ET.SubElement(mirror_layer, "AnimationState", {"x": "480", "y": "0", "animationId": mirror_shown_id, "id": ids.next()})
    make_transition(mirror_entry, st_mirror_hide.get("id"), ids, duration=0)  # type: ignore[arg-type]
    tr_m_show = make_transition(mirror_any, st_mirror_show.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_m_show, f"{cand_vm_id}-{cand_mirror_prop}", ids, is_trigger=True)
    make_vm_cond(tr_m_show, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
    make_transition(st_mirror_show, st_mirror_hide.get("id"), ids, duration=0, exit_time=100)  # type: ignore[arg-type]

    # 10c. Hand-inked 1920s Broadsheet "EXTRA!" Front-Page Newspaper prop (`ExtraGazetteProp` on `R_Wrist` + `ExtraGazetteLayer`)
    gazette_node_id = ids.next()
    gazette_node = ET.SubElement(
        r_wrist,
        "Node",
        {
            "x": "20.0",
            "y": "12.0",
            "rotation": "1.65",
            "opacity": "0.0",
            "name": "ExtraGazetteProp",
            "id": gazette_node_id,
        },
    )
    # Front-to-back draw order: victory stars -> vermilion "EXTRA!" banner & bold headline ink bars -> portrait box -> cream folded broadsheet -> Option A paper rim -> cast shadow!
    add_polygon_shape(
        gazette_node,
        "GazetteStarL",
        [
            (-48.0, -138.0), (-44.5, -129.5), (-36.0, -126.0), (-44.5, -122.5),
            (-48.0, -114.0), (-51.5, -122.5), (-60.0, -126.0), (-51.5, -129.5),
        ],
        ids,
        fill_color="FFFFEE94",
        stroke_color="FF140D09",
        stroke_width=1.8,
    )
    add_polygon_shape(
        gazette_node,
        "GazetteStarR",
        [
            (46.0, -142.0), (49.5, -133.5), (58.0, -130.0), (49.5, -126.5),
            (46.0, -118.0), (42.5, -126.5), (34.0, -130.0), (42.5, -133.5),
        ],
        ids,
        fill_color="FFFFEE94",
        stroke_color="FF140D09",
        stroke_width=1.8,
    )
    # Bold gold stripe & vermilion "EXTRA!" headline banner across top of broadsheet
    add_polygon_shape(
        gazette_node,
        "GazetteExtraStripe",
        [(-30.0, -114.0), (28.0, -117.0), (28.0, -108.0), (-30.0, -105.0)],
        ids,
        fill_color="FFF8D258",
        stroke_color=None,
    )
    add_polygon_shape(
        gazette_node,
        "GazetteBanner",
        [(-40.0, -122.0), (38.0, -126.0), (39.0, -100.0), (-39.0, -96.0)],
        ids,
        fill_color="FFC2352B",
        stroke_color="FF140D09",
        stroke_width=2.4,
    )
    # Editorial headline ink bars + miniature woodcut photo inset + column rules
    add_polygon_shape(
        gazette_node,
        "GazetteSubhead",
        [(-36.0, -88.0), (36.0, -91.0), (36.0, -83.0), (-36.0, -80.0)],
        ids,
        fill_color="FF261C15",
        stroke_color=None,
    )
    add_polygon_shape(
        gazette_node,
        "GazettePhotoBox",
        [(-34.0, -73.0), (-4.0, -74.0), (-3.0, -40.0), (-33.0, -39.0)],
        ids,
        fill_color="FFD8C39C",
        stroke_color="FF261C15",
        stroke_width=2.0,
    )
    for row_i, ry in enumerate((-72.0, -61.0, -50.0, -39.0)):
        add_polygon_shape(
            gazette_node,
            f"GazetteColLine_{row_i}",
            [(4.0, ry), (34.0, ry - 1.5), (34.0, ry + 3.5), (4.0, ry + 5.0)],
            ids,
            fill_color="FF3E3024",
            stroke_color=None,
        )
    # Subtle vertical center fold crease down broadsheet
    add_polygon_shape(
        gazette_node,
        "GazetteFoldCrease",
        [(-2.0, -128.0), (3.0, -128.0), (4.0, -18.0), (-1.0, -18.0)],
        ids,
        fill_color="55A89474",
        stroke_color=None,
    )
    # Folded archival cream broadsheet front page
    gazette_sheet_pts = [(-48.0, -130.0), (46.0, -135.0), (44.0, -18.0), (-42.0, -14.0)]
    add_polygon_shape(
        gazette_node,
        "GazetteSheet",
        gazette_sheet_pts,
        ids,
        fill_color="FFF4EBD3",
        stroke_color="FF140D09",
        stroke_width=3.0,
    )
    # Option A 2px warm cotton paper cutout rim + soft cast shadow
    gazette_rim_pts = [(-52.0, -134.0), (50.0, -139.0), (48.0, -14.0), (-46.0, -10.0)]
    add_polygon_shape(
        gazette_node,
        "GazettePaperRim",
        gazette_rim_pts,
        ids,
        fill_color="FFFAF6EA",
        stroke_color=None,
    )
    add_polygon_shape(
        gazette_node,
        "GazettePaperShadow",
        [(x + 4.0, y + 5.0) for (x, y) in gazette_rim_pts],
        ids,
        fill_color="381F150E",
        stroke_color=None,
    )

    gazette_hidden_id = ids.next()
    gazette_hidden = ET.SubElement(
        candidate_ab,
        "LinearAnimation",
        {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "gazette_hidden", "id": gazette_hidden_id},
    )
    add_double_track(gazette_hidden, gazette_node_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(gazette_hidden, gazette_node_id, 15, [(0, 1.55, "hold", None)], ids)

    gazette_shown_id = ids.next()
    gazette_shown = ET.SubElement(
        candidate_ab,
        "LinearAnimation",
        {"fps": "60", "duration": "66", "loopValue": "oneShot", "name": "gazette_poll_sweep_hoist", "id": gazette_shown_id},
    )
    add_double_track(gazette_shown, gazette_node_id, 18, [(0, 1.0, "hold", None), (56, 1.0, "cubic", (0.4, 0, 0.6, 1)), (66, 0.0, "hold", None)], ids)
    add_double_track(
        gazette_shown,
        gazette_node_id,
        15,
        [
            (0, 1.78, "cubic", (0.12, 0, 0.22, 1)),
            (12, 1.28, "cubic", (0.18, 0, 0.35, 1)),
            (28, 1.66, "cubic", (0.18, 0, 0.35, 1)),
            (44, 1.24, "cubic", (0.2, 0, 0.4, 1)),
            (66, 1.55, "linear", None),
        ],
        ids,
    )

    gazette_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "ExtraGazetteLayer", "id": ids.next()})
    gazette_entry = ET.SubElement(gazette_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    gazette_any = ET.SubElement(gazette_layer, "AnyState", {"x": "0", "y": "-140", "id": ids.next()})
    ET.SubElement(gazette_layer, "ExitState", {"x": "540", "y": "-140", "id": ids.next()})
    st_gazette_hide = ET.SubElement(gazette_layer, "AnimationState", {"x": "220", "y": "0", "animationId": gazette_hidden_id, "id": ids.next()})
    st_gazette_show = ET.SubElement(gazette_layer, "AnimationState", {"x": "480", "y": "0", "animationId": gazette_shown_id, "id": ids.next()})
    make_transition(gazette_entry, st_gazette_hide.get("id"), ids, duration=0)  # type: ignore[arg-type]
    tr_gz_show = make_transition(gazette_any, st_gazette_show.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_gz_show, f"{cand_vm_id}-{cand_sweep_prop}", ids, is_trigger=True)
    make_vm_cond(tr_gz_show, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
    make_transition(st_gazette_show, st_gazette_hide.get("id"), ids, duration=0, exit_time=100)  # type: ignore[arg-type]

    # 11. Alive-on-Stage Species-Specific Idle Micro-Life (`SpeciesIdleLayer` — active ONLY when
    #     `pose == idle && reduceMotion == false`; zero override on speaking/dancing/shocked/reduced!)
    node_ids = {
        nm: find_by_name(candidate_ab, tag, nm).get("id")
        for tag, nm in (
            ("Node", "BodyRoot"),
            ("Node", "TorsoPivot"),
            ("Node", "TorsoTailsBackPivot"),
            ("Node", "HeadPivot"),
            ("Node", "HatPivot"),
            ("RootBone", "L_Shoulder"),
            ("Bone", "L_ElbowA"),
            ("Bone", "L_ElbowB"),
            ("Bone", "L_Wrist"),
            ("RootBone", "R_Shoulder"),
            ("Bone", "R_ElbowA"),
            ("Bone", "R_ElbowB"),
            ("Bone", "R_Wrist"),
            ("RootBone", "L_Hip"),
            ("Bone", "L_KneeA"),
            ("RootBone", "R_Hip"),
            ("Bone", "R_KneeA"),
        )
    }
    prop_key_map = {"x": 13, "y": 14, "rotation": 15, "scaleX": 16, "scaleY": 17}

    def make_species_idle_anim(
        name: str,
        dur: int,
        tracks: dict[tuple[str, str], list[tuple[int, float]]],
    ) -> ET.Element:
        a = ET.SubElement(
            candidate_ab,
            "LinearAnimation",
            {"fps": "60", "duration": str(dur), "loopValue": "loop", "name": name, "id": ids.next()},
        )
        for (nm, prop), pts in tracks.items():
            oid = node_ids[nm]
            assert oid
            pk = prop_key_map[prop]
            formatted = [
                (f, v, "linear" if i == len(pts) - 1 else "cubic", None if i == len(pts) - 1 else (0.36, 0.0, 0.64, 1.0))
                for i, (f, v) in enumerate(pts)
            ]
            add_double_track(a, oid, pk, formatted, ids)
        return a

    # Empty neutral animation: contributes ZERO override when pose != idle or reduceMotion == true!
    sp_idle_off = ET.SubElement(
        candidate_ab,
        "LinearAnimation",
        {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "species_idle_off", "id": ids.next()},
    )

    # Boar Magnate (216f / 3.6s): sturdy weight shift, skeptical chin-scoff nod, collar-tug & 3-beat lectern finger-tap!
    sp_idle_boar = make_species_idle_anim(
        "species_idle_boar",
        216,
        {
            ("BodyRoot", "x"): [(0, 0.0), (54, -4.5), (108, 0.0), (162, 4.0), (216, 0.0)],
            ("BodyRoot", "y"): [(0, 796.2), (54, 799.5), (108, 794.5), (162, 798.5), (216, 796.2)],
            ("TorsoPivot", "rotation"): [(0, 0.0), (54, -0.028), (108, 0.022), (162, 0.032), (216, 0.0)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.0), (62, 0.042), (116, -0.028), (170, -0.042), (216, 0.0)],
            # Skeptical rebuttal scoff tilt around frame 62 + attentive peer toward rival
            ("HeadPivot", "rotation"): [(0, 0.0), (42, 0.052), (58, -0.048), (74, 0.036), (144, -0.050), (216, 0.0)],
            ("HatPivot", "rotation"): [(0, 0.02), (48, -0.012), (150, 0.048), (216, 0.02)],
            # Off-hand subtle lapel/collar-tug anticipation beat (frames 42-84)
            ("L_Shoulder", "rotation"): [(0, 1.88), (44, 2.08), (64, 2.02), (88, 1.86), (162, 1.94), (216, 1.88)],
            ("L_ElbowA", "rotation"): [(0, 0.0), (48, -0.26), (60, -0.14), (72, -0.24), (92, 0.0), (216, 0.0)],
            ("L_Wrist", "rotation"): [(0, 0.0), (52, 0.24), (66, -0.08), (78, 0.18), (96, 0.0), (216, 0.0)],
            # Front-hand impatient 3-beat lectern finger-tap (frames 112-162)!
            ("R_Shoulder", "rotation"): [(0, 1.26), (108, 1.12), (166, 1.16), (186, 1.26), (216, 1.26)],
            ("R_ElbowA", "rotation"): [(0, 0.0), (112, 0.22), (122, 0.14), (132, 0.24), (142, 0.14), (152, 0.22), (174, 0.0), (216, 0.0)],
            ("R_Wrist", "rotation"): [(0, 0.0), (116, -0.26), (124, 0.14), (134, -0.28), (144, 0.14), (154, -0.26), (172, 0.0), (216, 0.0)],
            ("L_Hip", "rotation"): [(0, 1.57), (54, 1.61), (108, 1.55), (162, 1.54), (216, 1.57)],
            ("R_Hip", "rotation"): [(0, 1.57), (54, 1.54), (108, 1.59), (162, 1.60), (216, 1.57)],
        },
    )

    # Vulture Senator (228f / 3.8s): alert predatory head-cock, quick note-scribble wrist flutter & wing-feather ruffle!
    sp_idle_vulture = make_species_idle_anim(
        "species_idle_vulture",
        228,
        {
            ("BodyRoot", "x"): [(0, 0.0), (57, 3.5), (114, -4.0), (171, 2.5), (228, 0.0)],
            ("BodyRoot", "y"): [(0, 796.2), (48, 793.5), (114, 799.0), (176, 794.5), (228, 796.2)],
            ("TorsoPivot", "rotation"): [(0, 0.0), (57, 0.036), (114, -0.032), (171, 0.024), (228, 0.0)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.0), (65, -0.050), (122, 0.048), (179, -0.035), (228, 0.0)],
            # Signature alert predatory head-cock left -> inquisitive snap right -> settle!
            ("HeadPivot", "rotation"): [(0, 0.0), (36, -0.090), (56, -0.075), (96, 0.100), (118, 0.085), (168, -0.042), (228, 0.0)],
            ("HatPivot", "rotation"): [(0, 0.02), (42, 0.058), (102, -0.018), (174, 0.040), (228, 0.02)],
            # Quick subtle wing-feather ruffle beat around frames 120-156!
            ("L_Shoulder", "rotation"): [(0, 1.88), (118, 1.92), (130, 2.16), (140, 1.96), (150, 2.10), (168, 1.88), (228, 1.88)],
            ("L_ElbowA", "rotation"): [(0, 0.0), (130, -0.18), (144, 0.08), (164, 0.0), (228, 0.0)],
            ("L_Wrist", "rotation"): [(0, 0.0), (134, 0.22), (148, -0.10), (168, 0.0), (228, 0.0)],
            # Right hand quick debate-note scribble flutter (frames 44-92) + wing ruffle!
            ("R_Shoulder", "rotation"): [(0, 1.26), (44, 1.08), (92, 1.16), (118, 1.22), (130, 0.98), (140, 1.18), (150, 1.04), (168, 1.26), (228, 1.26)],
            ("R_ElbowA", "rotation"): [(0, 0.0), (52, 0.24), (62, 0.14), (72, 0.26), (84, 0.12), (130, 0.18), (144, -0.08), (164, 0.0), (228, 0.0)],
            ("R_Wrist", "rotation"): [(0, 0.0), (54, -0.26), (62, 0.18), (70, -0.28), (78, 0.18), (86, -0.20), (134, -0.22), (148, 0.10), (168, 0.0), (228, 0.0)],
            ("L_Hip", "rotation"): [(0, 1.57), (57, 1.54), (114, 1.60), (228, 1.57)],
            ("R_Hip", "rotation"): [(0, 1.57), (57, 1.60), (114, 1.54), (228, 1.57)],
        },
    )

    # Octopus Diva (240f / 4.0s): hypnotic phase-lagged 4-bone tentacle ripple + lectern drum-tap & scoff chin-tilt!
    sp_idle_octopus = make_species_idle_anim(
        "species_idle_octopus",
        240,
        {
            ("BodyRoot", "x"): [(0, 0.0), (60, -5.5), (120, 0.0), (180, 5.5), (240, 0.0)],
            ("BodyRoot", "y"): [(0, 796.2), (60, 792.8), (120, 798.5), (180, 792.8), (240, 796.2)],
            ("TorsoPivot", "rotation"): [(0, 0.0), (60, -0.042), (120, 0.0), (180, 0.042), (240, 0.0)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.0), (70, 0.068), (130, 0.0), (190, -0.068), (240, 0.0)],
            ("HeadPivot", "rotation"): [(0, 0.0), (52, 0.056), (92, -0.032), (120, 0.0), (180, -0.054), (240, 0.0)],
            ("HatPivot", "rotation"): [(0, 0.02), (68, -0.012), (128, 0.02), (188, 0.052), (240, 0.02)],
            # Smooth progressive phase-lagged tentacle undulation (Shoulder -> ElbowA -> ElbowB -> Wrist)!
            ("L_Shoulder", "rotation"): [(0, 1.88), (60, 2.04), (120, 1.88), (180, 1.74), (240, 1.88)],
            ("L_ElbowA", "rotation"): [(0, -0.06), (40, 0.14), (100, -0.16), (160, 0.14), (220, -0.12), (240, -0.06)],
            ("L_ElbowB", "rotation"): [(0, 0.10), (70, -0.18), (130, 0.20), (190, -0.18), (240, 0.10)],
            ("L_Wrist", "rotation"): [(0, -0.14), (30, 0.22), (90, -0.24), (150, 0.22), (210, -0.20), (240, -0.14)],
            ("R_Shoulder", "rotation"): [(0, 1.26), (60, 1.10), (120, 1.24), (180, 1.40), (240, 1.26)],
            ("R_ElbowA", "rotation"): [(0, 0.06), (40, -0.14), (100, 0.18), (160, -0.14), (220, 0.12), (240, 0.06)],
            ("R_ElbowB", "rotation"): [(0, -0.10), (70, 0.20), (130, -0.22), (190, 0.18), (240, -0.10)],
            ("R_Wrist", "rotation"): [(0, 0.14), (28, -0.28), (40, 0.20), (54, -0.28), (90, 0.24), (150, -0.22), (210, 0.20), (240, 0.14)],
            ("L_Hip", "rotation"): [(0, 1.57), (60, 1.61), (180, 1.53), (240, 1.57)],
            ("R_Hip", "rotation"): [(0, 1.57), (60, 1.53), (180, 1.61), (240, 1.57)],
        },
    )

    # Elephant Pomp (252f / 4.2s): regal heavy breathing weight transfer, stately collar-tug & lectern finger-tap!
    sp_idle_elephant = make_species_idle_anim(
        "species_idle_elephant",
        252,
        {
            ("BodyRoot", "x"): [(0, 0.0), (63, -5.0), (126, 0.0), (189, 5.0), (252, 0.0)],
            ("BodyRoot", "y"): [(0, 796.2), (63, 801.0), (126, 794.0), (189, 800.5), (252, 796.2)],
            ("BodyRoot", "scaleX"): [(0, 1.00), (63, 1.018), (126, 0.988), (189, 1.016), (252, 1.00)],
            ("BodyRoot", "scaleY"): [(0, 1.00), (63, 0.984), (126, 1.014), (189, 0.986), (252, 1.00)],
            ("TorsoPivot", "rotation"): [(0, 0.0), (63, -0.032), (126, 0.0), (189, 0.032), (252, 0.0)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.0), (72, 0.045), (135, 0.0), (198, -0.045), (252, 0.0)],
            ("HeadPivot", "y"): [(0, -198.0), (63, -193.5), (126, -201.5), (189, -194.5), (252, -198.0)],
            ("HeadPivot", "rotation"): [(0, 0.0), (58, 0.058), (126, -0.042), (192, -0.055), (252, 0.0)],
            ("HatPivot", "rotation"): [(0, 0.02), (66, -0.008), (198, 0.048), (252, 0.02)],
            # Stately collar/lapel-straighten tug on left hand (frames 56-102)
            ("L_Shoulder", "rotation"): [(0, 1.88), (63, 2.04), (84, 1.98), (126, 1.84), (189, 1.94), (252, 1.88)],
            ("L_ElbowA", "rotation"): [(0, 0.0), (63, -0.22), (82, -0.10), (98, -0.20), (126, 0.0), (189, 0.06), (252, 0.0)],
            ("L_Wrist", "rotation"): [(0, 0.0), (68, 0.20), (88, -0.08), (112, 0.0), (252, 0.0)],
            # Impatient lectern knuckle-tap on right hand (frames 150-204)
            ("R_Shoulder", "rotation"): [(0, 1.26), (63, 1.18), (146, 1.14), (198, 1.18), (252, 1.26)],
            ("R_ElbowA", "rotation"): [(0, 0.0), (63, 0.10), (154, 0.20), (168, 0.12), (182, 0.20), (206, 0.0), (252, 0.0)],
            ("R_Wrist", "rotation"): [(0, 0.0), (158, -0.24), (168, 0.12), (178, -0.24), (188, 0.12), (206, 0.0), (252, 0.0)],
            ("L_Hip", "rotation"): [(0, 1.57), (63, 1.62), (189, 1.53), (252, 1.57)],
            ("L_KneeA", "rotation"): [(0, 0.0), (63, -0.08), (189, 0.04), (252, 0.0)],
            ("R_Hip", "rotation"): [(0, 1.57), (63, 1.53), (189, 1.62), (252, 1.57)],
            ("R_KneeA", "rotation"): [(0, 0.0), (63, 0.04), (189, -0.08), (252, 0.0)],
        },
    )

    head_enum = find_by_name(root, "DataEnumCustom", "HeadKind")
    head_val_ids = {
        v.get("key"): v.get("id")
        for v in head_enum.findall("DataEnumValue")
        if v.get("key") and v.get("id")
    }
    cand_head_prop = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", "head").get("id")
    assert cand_head_prop

    sp_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "SpeciesIdleLayer", "id": ids.next()})
    sp_entry = ET.SubElement(sp_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    sp_any = ET.SubElement(sp_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(sp_layer, "ExitState", {"x": "960", "y": "-180", "id": ids.next()})

    st_sp_off = ET.SubElement(sp_layer, "AnimationState", {"x": "200", "y": "0", "animationId": sp_idle_off.get("id"), "id": ids.next()})
    st_sp_map = {
        "boar": ET.SubElement(sp_layer, "AnimationState", {"x": "420", "y": "0", "animationId": sp_idle_boar.get("id"), "id": ids.next()}),
        "vulture": ET.SubElement(sp_layer, "AnimationState", {"x": "640", "y": "0", "animationId": sp_idle_vulture.get("id"), "id": ids.next()}),
        "octopus": ET.SubElement(sp_layer, "AnimationState", {"x": "420", "y": "160", "animationId": sp_idle_octopus.get("id"), "id": ids.next()}),
        "elephant": ET.SubElement(sp_layer, "AnimationState", {"x": "640", "y": "160", "animationId": sp_idle_elephant.get("id"), "id": ids.next()}),
    }
    make_transition(sp_entry, st_sp_off.get("id"), ids, duration=0)  # type: ignore[arg-type]

    for sp_key, st_sp in st_sp_map.items():
        tr_in = make_transition(sp_any, st_sp.get("id"), ids, duration=160)  # type: ignore[arg-type]
        make_vm_cond(tr_in, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["idle"])
        make_vm_cond(tr_in, f"{cand_vm_id}-{cand_head_prop}", ids, enum_val_id=head_val_ids[sp_key])
        make_vm_cond(tr_in, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    tr_sp_rm = make_transition(sp_any, st_sp_off.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_sp_rm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)
    for non_idle_pose, pid in pose_value_ids.items():
        if non_idle_pose != "idle":
            tr_sp_out = make_transition(sp_any, st_sp_off.get("id"), ids, duration=0)  # type: ignore[arg-type]
            make_vm_cond(tr_sp_out, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pid)

    # 11b. Disjoint `ReduceMotionPoseLayer` (placed after PoseLayer: 0ms crisp static cutout key-poses
    #      when `reduceMotion == true`; empty `rm_pose_off` contributes ZERO override when false!)
    rm_nodes = {
        nm: find_by_name(candidate_ab, tag, nm).get("id")
        for tag, nm in (
            ("Node", "BodyRoot"), ("Node", "ContactShadowNode"),
            ("Node", "TorsoPivot"), ("Node", "TorsoTailsBackPivot"),
            ("Node", "HeadPivot"), ("Node", "HatPivot"),
            ("RootBone", "L_Shoulder"), ("Bone", "L_ElbowA"), ("Bone", "L_ElbowB"), ("Bone", "L_Wrist"), ("Bone", "L_Tip"),
            ("RootBone", "R_Shoulder"), ("Bone", "R_ElbowA"), ("Bone", "R_ElbowB"), ("Bone", "R_Wrist"), ("Bone", "R_Tip"),
            ("RootBone", "L_Hip"), ("Bone", "L_KneeA"), ("Bone", "L_KneeB"), ("Bone", "L_Ankle"), ("Bone", "L_CoilTip"),
            ("RootBone", "R_Hip"), ("Bone", "R_KneeA"), ("Bone", "R_KneeB"), ("Bone", "R_Ankle"), ("Bone", "R_CoilTip"),
        )
    }
    rm_prop_map = {"x": 13, "y": 14, "rotation": 15, "scaleX": 16, "scaleY": 17, "opacity": 18}

    def make_rm_pose(name: str, vals: dict[tuple[str, str], float]) -> ET.Element:
        an = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": name, "id": ids.next()})
        for (nm, prop), v in vals.items():
            oid = rm_nodes[nm]
            assert oid
            add_double_track(an, oid, rm_prop_map[prop], [(0, v, "hold", None)], ids)
        return an

    rm_base = {
        ("BodyRoot", "x"): 0.0, ("BodyRoot", "y"): 796.2, ("BodyRoot", "rotation"): 0.0,
        ("BodyRoot", "scaleX"): 1.0, ("BodyRoot", "scaleY"): 1.0,
        ("ContactShadowNode", "x"): 0.0, ("ContactShadowNode", "scaleX"): 1.0, ("ContactShadowNode", "scaleY"): 1.0, ("ContactShadowNode", "opacity"): 0.28,
        ("TorsoPivot", "x"): 0.0, ("TorsoPivot", "y"): -328.0, ("TorsoPivot", "rotation"): 0.0,
        ("TorsoTailsBackPivot", "x"): 0.0, ("TorsoTailsBackPivot", "y"): -328.0, ("TorsoTailsBackPivot", "rotation"): 0.0,
        ("HeadPivot", "x"): -6.0, ("HeadPivot", "y"): -198.0, ("HeadPivot", "rotation"): 0.0,
        ("HatPivot", "x"): 0.0, ("HatPivot", "y"): -94.0, ("HatPivot", "rotation"): 0.02,
        ("L_Shoulder", "rotation"): 1.88, ("L_ElbowA", "rotation"): 0.0, ("L_ElbowB", "rotation"): 0.0, ("L_Wrist", "rotation"): 0.0, ("L_Tip", "rotation"): 0.0,
        ("R_Shoulder", "rotation"): 1.26, ("R_ElbowA", "rotation"): 0.0, ("R_ElbowB", "rotation"): 0.0, ("R_Wrist", "rotation"): 0.0, ("R_Tip", "rotation"): 0.0,
        ("L_Hip", "rotation"): 1.57, ("L_KneeA", "rotation"): 0.0, ("L_KneeB", "rotation"): 0.0, ("L_Ankle", "rotation"): 0.0, ("L_CoilTip", "rotation"): 0.0,
        ("R_Hip", "rotation"): 1.57, ("R_KneeA", "rotation"): 0.0, ("R_KneeB", "rotation"): 0.0, ("R_Ankle", "rotation"): 0.0, ("R_CoilTip", "rotation"): 0.0,
    }

    def rm_with(overrides: dict[tuple[str, str], float]) -> dict[tuple[str, str], float]:
        merged = dict(rm_base)
        merged.update(overrides)
        return merged

    rm_pose_off = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "rm_pose_off", "id": ids.next()})
    rm_poses = {
        "idle": make_rm_pose("rm_pose_idle", rm_base),
        "speaking": make_rm_pose("rm_pose_speaking", rm_with({
            ("TorsoPivot", "rotation"): -0.06, ("HeadPivot", "rotation"): -0.06,
            ("L_Shoulder", "rotation"): 2.86, ("L_ElbowA", "rotation"): -0.44, ("L_ElbowB", "rotation"): -0.28,
            ("R_Shoulder", "rotation"): 0.62, ("R_ElbowA", "rotation"): 0.24, ("R_ElbowB", "rotation"): 0.16,
        })),
        "smug": make_rm_pose("rm_pose_smug", rm_with({
            ("BodyRoot", "x"): 4.0, ("TorsoPivot", "rotation"): 0.10, ("HeadPivot", "rotation"): -0.09,
            ("HatPivot", "y"): -95.0, ("HatPivot", "rotation"): 0.06,
            ("L_Shoulder", "rotation"): 2.58, ("L_ElbowA", "rotation"): 0.36, ("L_ElbowB", "rotation"): 0.26, ("L_Wrist", "rotation"): -0.06,
            ("R_Shoulder", "rotation"): 0.94, ("R_ElbowA", "rotation"): 0.44, ("R_ElbowB", "rotation"): 0.30, ("R_Wrist", "rotation"): -0.36,
            ("L_Hip", "rotation"): 1.64, ("L_KneeA", "rotation"): -0.02, ("L_KneeB", "rotation"): -0.02, ("L_Ankle", "rotation"): -0.06,
            ("R_Hip", "rotation"): 1.48, ("R_KneeA", "rotation"): 0.05, ("R_KneeB", "rotation"): 0.05, ("R_Ankle", "rotation"): -0.08,
        })),
        "shocked": make_rm_pose("rm_pose_shocked", rm_with({
            ("BodyRoot", "x"): -14.0, ("BodyRoot", "y"): 802.0, ("BodyRoot", "scaleX"): 0.95, ("BodyRoot", "scaleY"): 1.05,
            ("TorsoPivot", "rotation"): 0.12, ("HeadPivot", "rotation"): 0.10,
            ("HatPivot", "y"): -106.0, ("HatPivot", "rotation"): 0.16,
            ("L_Shoulder", "rotation"): 2.94, ("L_ElbowA", "rotation"): -0.58, ("L_ElbowB", "rotation"): -0.36,
            ("R_Shoulder", "rotation"): -0.08, ("R_ElbowA", "rotation"): 0.58, ("R_ElbowB", "rotation"): 0.36,
        })),
        "victorious": make_rm_pose("rm_pose_victorious", rm_with({
            ("BodyRoot", "y"): 786.0, ("BodyRoot", "scaleX"): 0.96, ("BodyRoot", "scaleY"): 1.04,
            ("TorsoPivot", "rotation"): -0.06, ("HatPivot", "y"): -98.0, ("HatPivot", "rotation"): 0.05,
            ("L_Shoulder", "rotation"): 2.96, ("L_ElbowA", "rotation"): -0.44, ("L_ElbowB", "rotation"): -0.28,
            ("R_Shoulder", "rotation"): -0.42, ("R_ElbowA", "rotation"): 0.44, ("R_ElbowB", "rotation"): 0.28,
        })),
        "defeated": make_rm_pose("rm_pose_defeated", rm_with({
            ("BodyRoot", "x"): -16.0, ("BodyRoot", "y"): 824.0, ("BodyRoot", "rotation"): -0.07,
            ("TorsoPivot", "y"): -292.0, ("TorsoPivot", "rotation"): -0.28,
            ("TorsoTailsBackPivot", "y"): -292.0, ("TorsoTailsBackPivot", "rotation"): -0.22,
            ("HeadPivot", "rotation"): -0.16, ("HatPivot", "y"): -82.0, ("HatPivot", "rotation"): -0.22,
            ("L_Shoulder", "rotation"): 1.76, ("L_ElbowA", "rotation"): -0.16,
            ("R_Shoulder", "rotation"): 1.38, ("R_ElbowA", "rotation"): 0.16,
        })),
        "deadlock": make_rm_pose("rm_pose_deadlock", rm_with({
            ("BodyRoot", "y"): 810.0, ("BodyRoot", "scaleX"): 1.08, ("BodyRoot", "scaleY"): 0.93,
            ("TorsoPivot", "rotation"): -0.06, ("HeadPivot", "rotation"): 0.06,
            ("L_Shoulder", "rotation"): 2.58, ("L_ElbowA", "rotation"): -0.60, ("L_ElbowB", "rotation"): -0.46, ("L_Wrist", "rotation"): 0.26,
            ("R_Shoulder", "rotation"): 0.56, ("R_ElbowA", "rotation"): 0.60, ("R_ElbowB", "rotation"): 0.46, ("R_Wrist", "rotation"): -0.26,
        })),
        "dancing": make_rm_pose("rm_pose_dancing", rm_with({
            ("BodyRoot", "y"): 788.0, ("TorsoPivot", "rotation"): -0.10, ("HeadPivot", "rotation"): 0.08,
            ("L_Shoulder", "rotation"): 2.78, ("L_ElbowA", "rotation"): -0.52, ("L_ElbowB", "rotation"): -0.30,
            ("R_Shoulder", "rotation"): 0.36, ("R_ElbowA", "rotation"): 0.52, ("R_ElbowB", "rotation"): 0.30,
            ("L_Hip", "rotation"): 1.84, ("L_KneeA", "rotation"): -0.42,
        })),
    }

    rm_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "ReduceMotionPoseLayer", "id": ids.next()})
    rm_entry = ET.SubElement(rm_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    rm_any = ET.SubElement(rm_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(rm_layer, "ExitState", {"x": "1160", "y": "-180", "id": ids.next()})
    st_rm_off = ET.SubElement(rm_layer, "AnimationState", {"x": "180", "y": "0", "animationId": rm_pose_off.get("id"), "id": ids.next()})
    make_transition(rm_entry, st_rm_off.get("id"), ids, duration=0)  # type: ignore[arg-type]
    tr_rm_off = make_transition(rm_any, st_rm_off.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_rm_off, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
    for idx_rm, (pname, panim) in enumerate(rm_poses.items()):
        st_p = ET.SubElement(rm_layer, "AnimationState", {"x": str(360 + (idx_rm % 4) * 200), "y": str((idx_rm // 4) * 150), "animationId": panim.get("id"), "id": ids.next()})
        tr_p = make_transition(rm_any, st_p.get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(tr_p, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)
        make_vm_cond(tr_p, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[pname])

    # Ensure MotionLayer snaps to motion_reduced in 0ms (zero transition drift under Reduce Motion!)
    motion_layer = find_by_name(sm, "StateMachineLayer", "MotionLayer")
    for st in motion_layer.findall("AnimationState"):
        for tr in st.findall("StateTransition"):
            tr.set("duration", "0")

    # 11c. Disjoint `V6SignatureReactionLayer` (RuleSet v6 Flip-Flop double-take & Conviction Clash gavel slam!)
    v6_off = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "v6_react_off", "id": ids.next()})

    def make_v6_react(name: str, dur: int, tracks: dict[tuple[str, str], list[tuple[int, float]]]) -> ET.Element:
        an = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": str(dur), "loopValue": "oneShot", "name": name, "id": ids.next()})
        for (nm, prop), pts in tracks.items():
            oid = rm_nodes[nm]
            assert oid
            fmt = [(f, v, "linear" if i == len(pts) - 1 else "cubic", None if i == len(pts) - 1 else (0.10, 0.0, 0.20, 1.0)) for i, (f, v) in enumerate(pts)]
            add_double_track(an, oid, rm_prop_map[prop], fmt, ids)
        return an

    # Extra-scandalized Flip-Flop double-take: two-beat whiplash head snap + hands flung high!
    v6_ff = make_v6_react("v6_react_flip_flop", 54, {
        ("BodyRoot", "x"): [(0, 0.0), (8, -22.0), (24, 14.0), (36, -14.0), (54, 0.0)],
        ("BodyRoot", "y"): [(0, 796.2), (8, 788.0), (24, 804.0), (34, 790.0), (54, 796.2)],
        ("TorsoPivot", "rotation"): [(0, 0.0), (8, 0.18), (24, -0.14), (36, 0.10), (54, 0.0)],
        ("HeadPivot", "rotation"): [(0, 0.0), (8, -0.24), (24, 0.26), (38, -0.10), (54, 0.0)],
        ("L_Shoulder", "rotation"): [(0, 2.2), (8, 3.32), (24, 3.06), (34, 3.28), (54, 1.88)],
        ("L_ElbowA", "rotation"): [(0, 0.1), (8, 0.82), (24, 0.56), (34, 0.78), (54, 0.0)],
        ("L_ElbowB", "rotation"): [(0, 0.1), (8, 0.68), (24, 0.44), (34, 0.64), (54, 0.0)],
        ("R_Shoulder", "rotation"): [(0, 1.0), (8, -0.16), (24, 0.12), (34, -0.12), (54, 1.26)],
        ("R_ElbowA", "rotation"): [(0, -0.1), (8, -0.82), (24, -0.56), (34, -0.78), (54, 0.0)],
        ("R_ElbowB", "rotation"): [(0, -0.1), (8, -0.68), (24, -0.44), (34, -0.64), (54, 0.0)],
    })
    # High-drama Conviction Clash gavel windup & SLAM + fierce forward brow-glare lean!
    v6_cl = make_v6_react("v6_react_conviction_clash", 54, {
        ("BodyRoot", "y"): [(0, 796.2), (10, 784.0), (20, 814.0), (30, 786.0), (38, 812.0), (54, 796.2)],
        ("BodyRoot", "scaleX"): [(0, 1.0), (10, 0.94), (20, 1.12), (30, 0.95), (38, 1.10), (54, 1.0)],
        ("BodyRoot", "scaleY"): [(0, 1.0), (10, 1.07), (20, 0.90), (30, 1.06), (38, 0.92), (54, 1.0)],
        ("TorsoPivot", "rotation"): [(0, 0.0), (10, 0.14), (20, -0.16), (30, 0.12), (38, -0.14), (54, 0.0)],
        ("HeadPivot", "rotation"): [(0, 0.0), (10, -0.06), (20, 0.12), (38, 0.10), (54, 0.0)],
        # Left fist clenched shaking high; Right hand raises brass gavel overhead & SLAMS down cleanly inside frame!
        ("L_Shoulder", "rotation"): [(0, 2.74), (12, 3.16), (22, 2.86), (38, 3.10), (54, 1.88)],
        ("L_ElbowA", "rotation"): [(0, 0.36), (12, 0.76), (22, 0.54), (38, 0.70), (54, 0.0)],
        ("L_ElbowB", "rotation"): [(0, 0.28), (12, 0.62), (22, 0.44), (38, 0.56), (54, 0.0)],
        ("R_Shoulder", "rotation"): [(0, 0.20), (10, -0.34), (20, 0.46), (30, -0.28), (38, 0.44), (54, 1.26)],
        ("R_ElbowA", "rotation"): [(0, -0.58), (10, -0.82), (20, -0.46), (30, -0.78), (38, -0.42), (54, 0.0)],
        ("R_ElbowB", "rotation"): [(0, -0.48), (10, -0.68), (20, -0.36), (30, -0.64), (38, -0.34), (54, 0.0)],
    })

    # RuleSet v6 Authentic Mirror (+1%): proud chest puff + antique brass hand-mirror held up admiringly!
    v6_mr = make_v6_react("v6_react_authentic_mirror", 60, {
        ("BodyRoot", "y"): [(0, 796.2), (14, 788.0), (36, 791.0), (60, 796.2)],
        ("BodyRoot", "scaleX"): [(0, 1.0), (14, 1.05), (36, 1.03), (60, 1.0)],
        ("BodyRoot", "scaleY"): [(0, 1.0), (14, 1.04), (36, 1.02), (60, 1.0)],
        ("TorsoPivot", "rotation"): [(0, 0.0), (14, -0.09), (38, -0.05), (60, 0.0)],
        ("HeadPivot", "rotation"): [(0, 0.0), (14, -0.10), (34, 0.06), (60, 0.0)],
        # Left hand posed proudly at hip/lapel; Right hand raises antique brass hand-mirror cleanly inside frame!
        ("L_Shoulder", "rotation"): [(0, 2.05), (14, 2.48), (44, 2.42), (60, 1.88)],
        ("L_ElbowA", "rotation"): [(0, -0.35), (14, -0.74), (44, -0.68), (60, 0.0)],
        ("L_ElbowB", "rotation"): [(0, -0.24), (14, -0.52), (44, -0.46), (60, 0.0)],
        ("R_Shoulder", "rotation"): [(0, 0.52), (14, 0.22), (34, 0.30), (48, 0.24), (60, 1.26)],
        ("R_ElbowA", "rotation"): [(0, -0.74), (14, -0.96), (34, -0.88), (48, -0.94), (60, 0.0)],
        ("R_ElbowB", "rotation"): [(0, -0.58), (14, -0.76), (34, -0.70), (48, -0.74), (60, 0.0)],
    })
    # RuleSet v6 100% Poll Sweep Win: jubilant vaudeville star-kick leap + "EXTRA!" broadsheet hoisted cleanly inside 680x880!
    v6_sw = make_v6_react("v6_react_poll_sweep", 66, {
        ("BodyRoot", "y"): [(0, 796.2), (8, 804.0), (18, 774.0), (32, 796.0), (44, 776.0), (56, 800.0), (66, 796.2)],
        ("BodyRoot", "scaleX"): [(0, 1.0), (8, 1.07), (18, 0.94), (32, 1.05), (44, 0.95), (66, 1.0)],
        ("BodyRoot", "scaleY"): [(0, 1.0), (8, 0.93), (18, 1.07), (32, 0.96), (44, 1.06), (66, 1.0)],
        ("TorsoPivot", "rotation"): [(0, 0.0), (18, -0.09), (44, 0.08), (66, 0.0)],
        ("HeadPivot", "rotation"): [(0, 0.0), (18, 0.09), (44, -0.08), (66, 0.0)],
        # Left arm raised in joyful landslide victory salute; Right arm hoists "EXTRA!" broadsheet cleanly inside 680x880!
        ("L_Shoulder", "rotation"): [(0, 2.65), (16, 3.24), (34, 3.04), (46, 3.26), (66, 1.88)],
        ("L_ElbowA", "rotation"): [(0, 0.30), (16, 0.56), (34, 0.42), (46, 0.58), (66, 0.0)],
        ("L_ElbowB", "rotation"): [(0, 0.22), (16, 0.44), (34, 0.32), (46, 0.44), (66, 0.0)],
        ("R_Shoulder", "rotation"): [(0, 0.44), (16, 0.08), (34, 0.24), (46, 0.04), (66, 1.26)],
        ("R_ElbowA", "rotation"): [(0, -0.64), (16, -0.82), (34, -0.72), (46, -0.84), (66, 0.0)],
        ("R_ElbowB", "rotation"): [(0, -0.48), (16, -0.62), (34, -0.54), (46, -0.64), (66, 0.0)],
        # Joyful vaudeville mid-air star-kick / heel-click on leap apexes!
        ("L_Hip", "rotation"): [(0, 1.65), (18, 2.30), (32, 1.65), (44, 2.24), (66, 1.65)],
        ("L_KneeA", "rotation"): [(0, 0.0), (18, -0.72), (32, 0.0), (44, -0.66), (66, 0.0)],
        ("R_Hip", "rotation"): [(0, 1.50), (18, 0.86), (32, 1.50), (44, 0.92), (66, 1.50)],
        ("R_KneeA", "rotation"): [(0, 0.0), (18, 0.72), (32, 0.0), (44, 0.66), (66, 0.0)],
    })

    v6_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "V6SignatureReactionLayer", "id": ids.next()})
    v6_entry = ET.SubElement(v6_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    v6_any = ET.SubElement(v6_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(v6_layer, "ExitState", {"x": "780", "y": "-180", "id": ids.next()})
    st_v6_off = ET.SubElement(v6_layer, "AnimationState", {"x": "200", "y": "0", "animationId": v6_off.get("id"), "id": ids.next()})
    st_v6_ff = ET.SubElement(v6_layer, "AnimationState", {"x": "460", "y": "0", "animationId": v6_ff.get("id"), "id": ids.next()})
    st_v6_cl = ET.SubElement(v6_layer, "AnimationState", {"x": "720", "y": "0", "animationId": v6_cl.get("id"), "id": ids.next()})
    st_v6_mr = ET.SubElement(v6_layer, "AnimationState", {"x": "460", "y": "160", "animationId": v6_mr.get("id"), "id": ids.next()})
    st_v6_sw = ET.SubElement(v6_layer, "AnimationState", {"x": "720", "y": "160", "animationId": v6_sw.get("id"), "id": ids.next()})
    make_transition(v6_entry, st_v6_off.get("id"), ids, duration=0)  # type: ignore[arg-type]
    for tprop, tst in (
        (cand_flipflop_prop, st_v6_ff),
        (cand_clash_prop, st_v6_cl),
        (cand_mirror_prop, st_v6_mr),
        (cand_sweep_prop, st_v6_sw),
    ):
        tr_v6 = make_transition(v6_any, tst.get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(tr_v6, f"{cand_vm_id}-{tprop}", ids, is_trigger=True)
        make_vm_cond(tr_v6, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
        make_transition(tst, st_v6_off.get("id"), ids, duration=60, exit_time=100)  # type: ignore[arg-type]

    # 12. Profile-Driven Composable Conditional Accessory Clearance (`EyewearClearanceLayer`,
    #     `HatBrimClearanceLayer`, `HairHatFitLayer`, `FXHatClearanceLayer`)
    profiles_cfg = manifest.get("clearanceProfiles", {})
    profile_prop_ids: dict[str, str] = {}
    profile_val_ids: dict[str, dict[str, str]] = {}
    cand_inst = cand_vm.find("ViewModelInstance")
    assert cand_inst is not None
    inst_idx = list(cand_vm).index(cand_inst)
    insert_offset = 0
    for prop_name in ("eyewearProfile", "hatProfile", "hairProfile"):
        pcfg = profiles_cfg[prop_name]
        en_id = ids.next()
        en_el = ET.SubElement(root, "DataEnumCustom", {"name": pcfg["enumName"], "id": en_id})
        val_map: dict[str, str] = {}
        for val_key in pcfg["values"]:
            vid = ids.next()
            ET.SubElement(en_el, "DataEnumValue", {"key": val_key, "value": val_key, "id": vid})
            val_map[val_key] = vid
        prop_id = ids.next()
        prop_el = ET.Element(
            "ViewModelPropertyEnumCustom",
            {"enumId": en_id, "name": prop_name, "id": prop_id},
        )
        cand_vm.insert(inst_idx + insert_offset, prop_el)
        insert_offset += 1
        ET.SubElement(
            cand_inst,
            "ViewModelInstanceEnum",
            {
                "propertyValue": val_map[pcfg["default"]],
                "viewModelPropertyId": prop_id,
                "id": ids.next(),
            },
        )
        profile_prop_ids[prop_name] = prop_id
        profile_val_ids[prop_name] = val_map

    # Wrap composable clearance nodes inside the existing disjoint socket stacks:
    # GlassesPopOffset -> GlassesClearanceOffset -> GlassesSpeciesOffset
    # Ensure GlassesPopOffset sits cleanly IN FRONT OF HairFrontSpeciesOffset (under HatPivot)
    # so temple frames sit naturally over hair fringes and forehead-pushed / shocked glasses
    # never vanish behind `powdered_wig` or `slicked_part`!
    if glasses_pop in list(head_breath) and hair_front_species in list(head_breath):
        if list(head_breath).index(glasses_pop) > list(head_breath).index(hair_front_species):
            head_breath.remove(glasses_pop)
            head_breath.insert(list(head_breath).index(hair_front_species), glasses_pop)
    gc_idx = list(glasses_pop).index(glasses_species)
    glasses_pop.remove(glasses_species)
    glasses_clr = ET.Element(
        "Node",
        {"x": "0", "y": "0", "scaleX": "1", "scaleY": "1", "rotation": "0", "name": "GlassesClearanceOffset", "id": ids.next()},
    )
    glasses_clr.append(glasses_species)
    glasses_pop.insert(gc_idx, glasses_clr)
    glasses_clr_id = glasses_clr.get("id")
    assert glasses_clr_id

    # HatPopOffset -> HatHairFitOffset -> HatBrimOffset -> HatSpeciesOffset
    hc_idx = list(hat_pop).index(hat_species)
    hat_pop.remove(hat_species)
    hat_hair_fit = ET.Element(
        "Node",
        {"x": "0", "y": "0", "scaleX": "1", "scaleY": "1", "rotation": "0", "name": "HatHairFitOffset", "id": ids.next()},
    )
    hat_brim = ET.Element(
        "Node",
        {"x": "0", "y": "0", "scaleX": "1", "scaleY": "1", "rotation": "0", "name": "HatBrimOffset", "id": ids.next()},
    )
    hat_brim.append(hat_species)
    hat_hair_fit.append(hat_brim)
    hat_pop.insert(hc_idx, hat_hair_fit)
    hat_hair_fit_id = hat_hair_fit.get("id")
    hat_brim_id = hat_brim.get("id")
    assert hat_hair_fit_id and hat_brim_id

    # HairFrontSpeciesOffset -> HairFrontHatTuckOffset -> HairFrontSolo
    hair_front_solo = find_by_name(hair_front_species, "Solo", "HairFrontSolo")
    hft_idx = list(hair_front_species).index(hair_front_solo)
    hair_front_species.remove(hair_front_solo)
    hair_hat_tuck = ET.Element(
        "Node",
        {"x": "0", "y": "0", "scaleX": "1", "scaleY": "1", "rotation": "0", "name": "HairFrontHatTuckOffset", "id": ids.next()},
    )
    hair_hat_tuck.append(hair_front_solo)
    hair_front_species.insert(hft_idx, hair_hat_tuck)
    hair_hat_tuck_id = hair_hat_tuck.get("id")
    assert hair_hat_tuck_id

    # FXSpeciesOffset -> FXHatClearance -> CartoonFX
    fx_na_idx = list(fx_offset_node).index(na_fx)
    fx_offset_node.remove(na_fx)
    fx_hat_clr = ET.Element(
        "Node",
        {"x": "0", "y": "0", "scaleX": "1", "scaleY": "1", "rotation": "0", "name": "FXHatClearance", "id": ids.next()},
    )
    fx_hat_clr.append(na_fx)
    fx_offset_node.insert(fx_na_idx, fx_hat_clr)
    fx_hat_clr_id = fx_hat_clr.get("id")
    assert fx_hat_clr_id

    # 12a. EyewearClearanceLayer: opaque shades peek-over on smug, push-up onto forehead on
    #      victorious/deadlock, hang crooked on defeated; open rims stay natural & tilt on defeated.
    def make_node_yr_anim(name: str, node_id: str, dur: int, loop: str, y_keys: list, rot_keys: list | None = None) -> ET.Element:
        a = ET.SubElement(
            candidate_ab,
            "LinearAnimation",
            {"fps": "60", "duration": str(dur), "loopValue": loop, "name": name, "id": ids.next()},
        )
        add_double_track(a, node_id, 14, y_keys, ids)
        if rot_keys is not None:
            add_double_track(a, node_id, 15, rot_keys, ids)
        return a

    ew_neutral = make_node_yr_anim(
        "eyewear_clr_neutral", glasses_clr_id, 6, "oneShot",
        [(0, 0.0, "hold", None)], [(0, 0.0, "hold", None)],
    )
    ew_shades_peek = make_node_yr_anim(
        "eyewear_clr_shades_peek", glasses_clr_id, 60, "loop",
        [(0, 10.5, "cubic", (0.4, 0, 0.6, 1)), (30, 12.5, "cubic", (0.4, 0, 0.6, 1)), (60, 10.5, "linear", None)],
        [(0, 0.04, "cubic", (0.4, 0, 0.6, 1)), (30, 0.06, "cubic", (0.4, 0, 0.6, 1)), (60, 0.04, "linear", None)],
    )
    ew_shades_forehead = make_node_yr_anim(
        "eyewear_clr_shades_forehead", glasses_clr_id, 48, "loop",
        [(0, -34.0, "cubic", (0.4, 0, 0.6, 1)), (24, -37.0, "cubic", (0.4, 0, 0.6, 1)), (48, -34.0, "linear", None)],
        [(0, -0.10, "cubic", (0.4, 0, 0.6, 1)), (24, -0.07, "cubic", (0.4, 0, 0.6, 1)), (48, -0.10, "linear", None)],
    )
    ew_rm_forehead = make_node_yr_anim(
        "eyewear_clr_rm_forehead", glasses_clr_id, 6, "oneShot",
        [(0, -35.0, "hold", None)], [(0, -0.09, "hold", None)],
    )
    ew_rm_peek = make_node_yr_anim(
        "eyewear_clr_rm_peek", glasses_clr_id, 6, "oneShot",
        [(0, 11.5, "hold", None)], [(0, 0.05, "hold", None)],
    )
    ew_shades_crooked = make_node_yr_anim(
        "eyewear_clr_shades_crooked", glasses_clr_id, 60, "loop",
        [(0, 9.0, "cubic", (0.4, 0, 0.6, 1)), (30, 11.0, "cubic", (0.4, 0, 0.6, 1)), (60, 9.0, "linear", None)],
        [(0, 0.22, "cubic", (0.4, 0, 0.6, 1)), (30, 0.26, "cubic", (0.4, 0, 0.6, 1)), (60, 0.22, "linear", None)],
    )
    ew_open_crooked = make_node_yr_anim(
        "eyewear_clr_open_crooked", glasses_clr_id, 60, "loop",
        [(0, 7.0, "cubic", (0.4, 0, 0.6, 1)), (30, 9.0, "cubic", (0.4, 0, 0.6, 1)), (60, 7.0, "linear", None)],
        [(0, 0.16, "cubic", (0.4, 0, 0.6, 1)), (30, 0.19, "cubic", (0.4, 0, 0.6, 1)), (60, 0.16, "linear", None)],
    )

    ew_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "EyewearClearanceLayer", "id": ids.next()})
    ew_entry = ET.SubElement(ew_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    ew_any = ET.SubElement(ew_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(ew_layer, "ExitState", {"x": "960", "y": "-180", "id": ids.next()})
    st_ew_neut = ET.SubElement(ew_layer, "AnimationState", {"x": "200", "y": "0", "animationId": ew_neutral.get("id"), "id": ids.next()})
    st_ew_peek = ET.SubElement(ew_layer, "AnimationState", {"x": "440", "y": "0", "animationId": ew_shades_peek.get("id"), "id": ids.next()})
    st_ew_fore = ET.SubElement(ew_layer, "AnimationState", {"x": "680", "y": "0", "animationId": ew_shades_forehead.get("id"), "id": ids.next()})
    st_ew_crook = ET.SubElement(ew_layer, "AnimationState", {"x": "440", "y": "160", "animationId": ew_shades_crooked.get("id"), "id": ids.next()})
    st_ew_open = ET.SubElement(ew_layer, "AnimationState", {"x": "680", "y": "160", "animationId": ew_open_crooked.get("id"), "id": ids.next()})
    st_ew_rm_fore = ET.SubElement(ew_layer, "AnimationState", {"x": "900", "y": "0", "animationId": ew_rm_forehead.get("id"), "id": ids.next()})
    st_ew_rm_peek = ET.SubElement(ew_layer, "AnimationState", {"x": "900", "y": "160", "animationId": ew_rm_peek.get("id"), "id": ids.next()})
    make_transition(ew_entry, st_ew_neut.get("id"), ids, duration=0)  # type: ignore[arg-type]

    ew_prop_path = f"{cand_vm_id}-{profile_prop_ids['eyewearProfile']}"
    ew_vals = profile_val_ids["eyewearProfile"]

    tr_ew_peek = make_transition(ew_any, st_ew_peek.get("id"), ids, duration=110)  # type: ignore[arg-type]
    make_vm_cond(tr_ew_peek, ew_prop_path, ids, enum_val_id=ew_vals["opaque_shades"])
    make_vm_cond(tr_ew_peek, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["smug"])
    make_vm_cond(tr_ew_peek, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    for fore_pose in ("victorious", "deadlock"):
        tr_ew_f = make_transition(ew_any, st_ew_fore.get("id"), ids, duration=110)  # type: ignore[arg-type]
        make_vm_cond(tr_ew_f, ew_prop_path, ids, enum_val_id=ew_vals["opaque_shades"])
        make_vm_cond(tr_ew_f, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[fore_pose])
        make_vm_cond(tr_ew_f, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
        # Keep opaque shades pushed cleanly onto forehead under Reduce Motion too (0ms snap!)
        tr_ew_rf = make_transition(ew_any, st_ew_rm_fore.get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(tr_ew_rf, ew_prop_path, ids, enum_val_id=ew_vals["opaque_shades"])
        make_vm_cond(tr_ew_rf, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[fore_pose])
        make_vm_cond(tr_ew_rf, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)

    tr_ew_rp = make_transition(ew_any, st_ew_rm_peek.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_ew_rp, ew_prop_path, ids, enum_val_id=ew_vals["opaque_shades"])
    make_vm_cond(tr_ew_rp, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["smug"])
    make_vm_cond(tr_ew_rp, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)

    tr_ew_cr = make_transition(ew_any, st_ew_crook.get("id"), ids, duration=120)  # type: ignore[arg-type]
    make_vm_cond(tr_ew_cr, ew_prop_path, ids, enum_val_id=ew_vals["opaque_shades"])
    make_vm_cond(tr_ew_cr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["defeated"])
    make_vm_cond(tr_ew_cr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    tr_ew_op = make_transition(ew_any, st_ew_open.get("id"), ids, duration=120)  # type: ignore[arg-type]
    make_vm_cond(tr_ew_op, ew_prop_path, ids, enum_val_id=ew_vals["open_rim"])
    make_vm_cond(tr_ew_op, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["defeated"])
    make_vm_cond(tr_ew_op, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    # Return cleanly to neutral on Reduce Motion (non-clearing poses), none eyewear, or non-clearing poses
    for rm_neut_pose in ("idle", "speaking", "shocked", "defeated", "dancing"):
        tr_ew_rm = make_transition(ew_any, st_ew_neut.get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(tr_ew_rm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)
        make_vm_cond(tr_ew_rm, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[rm_neut_pose])
    tr_ew_rm_open = make_transition(ew_any, st_ew_neut.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_ew_rm_open, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)
    make_vm_cond(tr_ew_rm_open, ew_prop_path, ids, enum_val_id=ew_vals["open_rim"])
    tr_ew_none = make_transition(ew_any, st_ew_neut.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_ew_none, ew_prop_path, ids, enum_val_id=ew_vals["none"])
    for neut_pose in ("idle", "speaking", "shocked", "dancing"):
        tr_ew_np = make_transition(ew_any, st_ew_neut.get("id"), ids, duration=100)  # type: ignore[arg-type]
        make_vm_cond(tr_ew_np, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[neut_pose])
    for open_neut_pose in ("smug", "victorious", "deadlock"):
        tr_ew_onp = make_transition(ew_any, st_ew_neut.get("id"), ids, duration=100)  # type: ignore[arg-type]
        make_vm_cond(tr_ew_onp, ew_prop_path, ids, enum_val_id=ew_vals["open_rim"])
        make_vm_cond(tr_ew_onp, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[open_neut_pose])

    # 12b. HatBrimClearanceLayer: low-brim hats tilt back & lift on smug/deadlock/speaking
    #      so raised rubber-hose brows and eye pops breathe cleanly!
    hb_neutral = make_node_yr_anim(
        "hat_brim_neutral", hat_brim_id, 6, "oneShot",
        [(0, 0.0, "hold", None)], [(0, 0.0, "hold", None)],
    )
    hb_lift = make_node_yr_anim(
        "hat_brim_lift", hat_brim_id, 48, "loop",
        [(0, -3.5, "cubic", (0.4, 0, 0.6, 1)), (24, -5.0, "cubic", (0.4, 0, 0.6, 1)), (48, -3.5, "linear", None)],
        [(0, -0.035, "cubic", (0.4, 0, 0.6, 1)), (24, -0.050, "cubic", (0.4, 0, 0.6, 1)), (48, -0.035, "linear", None)],
    )

    hb_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "HatBrimClearanceLayer", "id": ids.next()})
    hb_entry = ET.SubElement(hb_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    hb_any = ET.SubElement(hb_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(hb_layer, "ExitState", {"x": "680", "y": "-180", "id": ids.next()})
    st_hb_neut = ET.SubElement(hb_layer, "AnimationState", {"x": "220", "y": "0", "animationId": hb_neutral.get("id"), "id": ids.next()})
    st_hb_lift = ET.SubElement(hb_layer, "AnimationState", {"x": "480", "y": "0", "animationId": hb_lift.get("id"), "id": ids.next()})
    make_transition(hb_entry, st_hb_neut.get("id"), ids, duration=0)  # type: ignore[arg-type]

    hat_prop_path = f"{cand_vm_id}-{profile_prop_ids['hatProfile']}"
    hat_vals = profile_val_ids["hatProfile"]
    for lift_pose in ("smug", "deadlock", "speaking"):
        tr_hb = make_transition(hb_any, st_hb_lift.get("id"), ids, duration=110)  # type: ignore[arg-type]
        make_vm_cond(tr_hb, hat_prop_path, ids, enum_val_id=hat_vals["low_brim"])
        make_vm_cond(tr_hb, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[lift_pose])
        make_vm_cond(tr_hb, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    tr_hb_rm = make_transition(hb_any, st_hb_neut.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_hb_rm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)
    for other_hp in ("none", "standard", "tall_crown"):
        tr_hb_oh = make_transition(hb_any, st_hb_neut.get("id"), ids, duration=80)  # type: ignore[arg-type]
        make_vm_cond(tr_hb_oh, hat_prop_path, ids, enum_val_id=hat_vals[other_hp])
    for other_p in ("idle", "shocked", "victorious", "defeated", "dancing"):
        tr_hb_op = make_transition(hb_any, st_hb_neut.get("id"), ids, duration=100)  # type: ignore[arg-type]
        make_vm_cond(tr_hb_op, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[other_p])

    # 12c. HairHatFitLayer: coordinates hat crown lift (`HatHairFitOffset`) + subtle crown tuck
    #      (`HairFrontHatTuckOffset`) across bare-headed, `slicked_part` + hat, and `powdered_wig` + hat
    #      so EVERY hat seats cleanly atop the skull/hair crown with generous brow & glasses clearance!
    def make_hair_hat_fit_anim(name: str, hat_y: float, hair_y: float, hair_sx: float, hair_sy: float) -> ET.Element:
        a = ET.SubElement(
            candidate_ab,
            "LinearAnimation",
            {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": name, "id": ids.next()},
        )
        add_double_track(a, hat_hair_fit_id, 14, [(0, hat_y, "hold", None)], ids)
        add_double_track(a, hair_hat_tuck_id, 14, [(0, hair_y, "hold", None)], ids)
        add_double_track(a, hair_hat_tuck_id, 16, [(0, hair_sx, "hold", None)], ids)
        add_double_track(a, hair_hat_tuck_id, 17, [(0, hair_sy, "hold", None)], ids)
        return a

    hh_neutral = make_hair_hat_fit_anim("hat_hair_neutral", 0.0, 0.0, 1.0, 1.0)
    hh_pomade = make_hair_hat_fit_anim("hat_hair_pomade", -4.0, 4.0, 0.98, 0.89)
    hh_wig_std = make_hair_hat_fit_anim("hat_hair_wig_std", -8.0, 2.0, 1.02, 0.88)
    hh_wig_tall = make_hair_hat_fit_anim("hat_hair_wig_tall", -6.0, 3.0, 1.02, 0.86)

    hh_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "HairHatFitLayer", "id": ids.next()})
    hh_entry = ET.SubElement(hh_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    hh_any = ET.SubElement(hh_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(hh_layer, "ExitState", {"x": "980", "y": "-180", "id": ids.next()})
    st_hh_neut = ET.SubElement(hh_layer, "AnimationState", {"x": "180", "y": "0", "animationId": hh_neutral.get("id"), "id": ids.next()})
    st_hh_pom = ET.SubElement(hh_layer, "AnimationState", {"x": "380", "y": "0", "animationId": hh_pomade.get("id"), "id": ids.next()})
    st_hh_wstd = ET.SubElement(hh_layer, "AnimationState", {"x": "580", "y": "0", "animationId": hh_wig_std.get("id"), "id": ids.next()})
    st_hh_wtall = ET.SubElement(hh_layer, "AnimationState", {"x": "780", "y": "0", "animationId": hh_wig_tall.get("id"), "id": ids.next()})
    make_transition(hh_entry, st_hh_neut.get("id"), ids, duration=0)  # type: ignore[arg-type]

    cand_hair_prop = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", "hair").get("id")
    hair_enum_el = find_by_name(root, "DataEnumCustom", "HairKind")
    hair_kind_vals = {v.get("key"): v.get("id") for v in hair_enum_el.findall("DataEnumValue") if v.get("key") and v.get("id")}
    assert cand_hair_prop
    hair_kind_path = f"{cand_vm_id}-{cand_hair_prop}"

    for equipped_hp in ("low_brim", "standard", "tall_crown"):
        tr_hp = make_transition(hh_any, st_hh_pom.get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(tr_hp, hair_kind_path, ids, enum_val_id=hair_kind_vals["slicked_part"])
        make_vm_cond(tr_hp, hat_prop_path, ids, enum_val_id=hat_vals[equipped_hp])
    for std_hp in ("low_brim", "standard"):
        tr_hw = make_transition(hh_any, st_hh_wstd.get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(tr_hw, hair_kind_path, ids, enum_val_id=hair_kind_vals["powdered_wig"])
        make_vm_cond(tr_hw, hat_prop_path, ids, enum_val_id=hat_vals[std_hp])
    tr_hwt = make_transition(hh_any, st_hh_wtall.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_hwt, hair_kind_path, ids, enum_val_id=hair_kind_vals["powdered_wig"])
    make_vm_cond(tr_hwt, hat_prop_path, ids, enum_val_id=hat_vals["tall_crown"])

    tr_hh_nohair = make_transition(hh_any, st_hh_neut.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_hh_nohair, hair_kind_path, ids, enum_val_id=hair_kind_vals["none"])
    tr_hh_nohat = make_transition(hh_any, st_hh_neut.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_hh_nohat, hat_prop_path, ids, enum_val_id=hat_vals["none"])

    # 12d. FXHatClearanceLayer: lifts CartoonFXComponent -36px above tall_crown hats
    #      so dizzy stars, teakettle steam & confetti orbit cleanly ABOVE tall hats!
    fxh_neutral = make_node_yr_anim("fx_hat_neutral", fx_hat_clr_id, 6, "oneShot", [(0, 0.0, "hold", None)])
    fxh_tall = make_node_yr_anim("fx_hat_tall", fx_hat_clr_id, 6, "oneShot", [(0, -36.0, "hold", None)])

    fxh_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "FXHatClearanceLayer", "id": ids.next()})
    fxh_entry = ET.SubElement(fxh_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    fxh_any = ET.SubElement(fxh_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(fxh_layer, "ExitState", {"x": "680", "y": "-180", "id": ids.next()})
    st_fxh_neut = ET.SubElement(fxh_layer, "AnimationState", {"x": "220", "y": "0", "animationId": fxh_neutral.get("id"), "id": ids.next()})
    st_fxh_tall = ET.SubElement(fxh_layer, "AnimationState", {"x": "480", "y": "0", "animationId": fxh_tall.get("id"), "id": ids.next()})
    make_transition(fxh_entry, st_fxh_neut.get("id"), ids, duration=0)  # type: ignore[arg-type]

    tr_fxh_t = make_transition(fxh_any, st_fxh_tall.get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_fxh_t, hat_prop_path, ids, enum_val_id=hat_vals["tall_crown"])
    for non_tall_hp in ("none", "low_brim", "standard"):
        tr_fxh_n = make_transition(fxh_any, st_fxh_neut.get("id"), ids, duration=80)  # type: ignore[arg-type]
        make_vm_cond(tr_fxh_n, hat_prop_path, ids, enum_val_id=hat_vals[non_tall_hp])

    # 12e. OutfitHarmonizeLayer + Collar Tuck + Softened Dark-Tint Opacity:
    #      1. Harmonizes mismatched arm sleeves (`claws`, `feathered_claws`, `tentacles`, `mechanical`)
    #         and `pistons` brown tweed trousers cleanly to the active outfit's fabric palette so
    #         cross-species outfits read like one tailored 1920s suit (custom user `outfitTint`/`legsTint`
    #         still draws ON TOP!).
    #      2. Tucks `NeckRuffBackSolo` ruffs cleanly inside the shirt collar opening so zero throat gap shows.
    #      3. Softens base `SlotTint` / `SleeveTint` / `LegTint` opacity so dark tints preserve crisp dip-pen ink!
    for sh in candidate_ab.iter("Shape"):
        nm = sh.get("name", "")
        if sh.get("blendModeValue") == "color" and (
            nm.endswith(("_SleeveTint", "_HandTint", "_LegTint")) or nm.startswith("SlotTint_")
        ):
            sh.set("opacity", "0.68")

    # Mount all 4 hand-inked 1920s gouache species collars cleanly IN FRONT OF the stripped V-neck shirtfronts
    # inside `NeckwearFrontSolo`, and swap `NeckRuffBackSolo` to the clean collar shadow bridge!
    neck_front_solo = find_by_name(candidate_ab, "Solo", "NeckwearFrontSolo")
    neck_back_solo = find_by_name(candidate_ab, "Solo", "NeckRuffBackSolo")
    collar_shadow_aid = None
    for ia in root.iter("ImageAsset"):
        if ia.get("file") == "assets/collar_shadow_neck.webp":
            collar_shadow_aid = ia.get("id")
            break
    body_tint_prop = find_by_name(cand_vm, "ViewModelPropertyColor", "bodyTint").get("id")
    body_tint_path = f"{cand_vm_id}-{body_tint_prop}"

    species_ruff_front_specs = {
        "boar_ruff":     ("assets/boar_neck_ruff.webp",     "-10.0", "-96.0", "0.780", "0.780", [(-64, -22), (-52, -52), (-28, -64), (28, -64), (54, -48), (66, -16), (62, 22), (44, 52), (18, 66), (-14, 50), (-42, 26), (-60, 4)]),
        "vulture_ruff":  ("assets/vulture_neck_ruff.webp",  "-12.0", "-98.0", "0.780", "0.780", [(-74, -20), (-56, -54), (-24, -70), (24, -70), (58, -52), (76, -16), (72, 22), (48, 52), (18, 62), (-18, 62), (-50, 48), (-70, 18)]),
        "octopus_ruff":  ("assets/octopus_neck_ruff.webp",  "-12.0", "-92.0", "0.760", "0.760", [(-70, -24), (-52, -52), (52, -52), (70, -22), (58, 4), (34, 24), (20, 48), (-8, 68), (-32, 46), (-42, 22), (-62, 4)]),
        "elephant_ruff": ("assets/elephant_neck_ruff.webp", "-10.0", "-96.0", "0.780", "0.780", [(-78, -22), (-46, -42), (-24, -30), (0, -22), (26, -32), (48, -42), (78, -20), (80, 4), (62, 22), (22, 34), (-22, 24), (-64, 6)]),
    }
    asset_file_to_id = {ia.get("file"): ia.get("id") for ia in root.iter("ImageAsset") if ia.get("file") and ia.get("id")}

    for rid, (afile, rx, ry, rsx, rsy, rpoly) in species_ruff_front_specs.items():
        nf_node = find_by_name(neck_front_solo, "Node", f"NeckFront_{rid}")
        # Clear previous children for 100% idempotent double-compile
        for old_ch in list(nf_node):
            nf_node.remove(old_ch)
        nf_node.set("x", rx)
        nf_node.set("y", ry)
        nf_node.set("scaleX", rsx)
        nf_node.set("scaleY", rsy)
        aid = asset_file_to_id.get(afile)
        if aid:
            # Tint shape ON TOP (index 0) -> Image underneath (index 1) in Rive draw order
            tsh = ET.SubElement(nf_node, "Shape", {"blendModeValue": "color", "opacity": "0.68", "name": f"SlotTint_body_NeckFront_{rid}_0", "id": ids.next()})
            tpp = ET.SubElement(tsh, "PointsPath", {"isClosed": "true", "isClockwise": "true", "name": "P", "id": ids.next()})
            for px, py in rpoly:
                ET.SubElement(tpp, "StraightVertex", {"x": f"{px:.1f}", "y": f"{py:.1f}", "id": ids.next()})
            tfill = ET.SubElement(tsh, "Fill", {"name": "Fill", "id": ids.next()})
            tsc = ET.SubElement(tfill, "SolidColor", {"colorValue": "00FFFFFF", "name": "C", "id": ids.next()})
            ET.SubElement(tsc, "DataBindContext", {"sourcePathIds": body_tint_path, "propertyKey": "37", "id": ids.next()})
            ET.SubElement(nf_node, "Image", {"assetId": aid, "name": f"NeckFrontImg_{rid}", "id": ids.next()})

        nb_node = find_by_name(neck_back_solo, "Node", f"NeckBack_{rid}")
        for old_ch in list(nb_node):
            nb_node.remove(old_ch)
        nb_node.set("x", "-6.0")
        nb_node.set("y", "-136.0")
        nb_node.set("scaleX", "0.920")
        nb_node.set("scaleY", "0.920")
        if collar_shadow_aid:
            ET.SubElement(nb_node, "Image", {"assetId": collar_shadow_aid, "name": f"NeckBridgeImg_{rid}", "id": ids.next()})

    # Build 5 coordinated neckwear "none" toggle (`--include-build5-none` or `--include-neck-none`, default=False for Build 4 wire parity).
    # Renders an unobstructed hand-inked 1920s starched ivory wing-collar & pintucked dress-shirt placket with brass studs,
    # cleanly covering the stripped torso V-neck cutout across all tailored & novelty outfits with 0 extra raster sprites.
    if include_build5_none or include_neck_none:
        body_enum = find_by_name(root, "DataEnumCustom", "BodyKind")
        body_none_vid = ids.next()
        ET.SubElement(body_enum, "DataEnumValue", {"key": "none", "value": "Open Collar", "id": body_none_vid})

        nf_none_id = ids.next()
        nf_none = ET.SubElement(
            neck_front_solo,
            "Node",
            {"x": "-10.0", "y": "-96.0", "scaleX": "1.0", "scaleY": "1.0", "rotation": "0.0", "name": "NeckFront_none", "id": nf_none_id},
        )
        # Rive XML draw order: index 0 is frontmost!
        # 1. Three tiny antique brass dress-shirt studs along center placket
        for s_idx, (sx, sy) in enumerate(((1.0, -14.0), (0.5, 4.0), (0.0, 22.0))):
            add_ellipse_shape(
                nf_none, f"NeckNoneStud_{s_idx}", 5.8, 5.8, ids,
                x=sx, y=sy, fill_color="FFD8A84E", stroke_color="FF241B14", stroke_width=1.6,
            )
        # 2. Left & right crisp folded starched wing-collar points
        add_polygon_shape(
            nf_none, "NeckNoneWingL",
            [(-27.0, -34.0), (-36.0, -20.0), (-11.0, -9.0), (-5.0, -24.0)],
            ids, fill_color="FFF7EEDB", stroke_color="FF241B14", stroke_width=2.3,
        )
        add_polygon_shape(
            nf_none, "NeckNoneWingR",
            [(27.0, -33.0), (35.0, -19.0), (11.0, -9.0), (7.0, -24.0)],
            ids, fill_color="FFF7EEDB", stroke_color="FF241B14", stroke_width=2.3,
        )
        # 3. Wing-collar subtle drop shadows onto the shirt bib
        add_polygon_shape(
            nf_none, "NeckNoneWingShadowL",
            [(-33.0, -19.0), (-11.0, -8.0), (-13.0, -4.0), (-31.0, -14.0)],
            ids, fill_color="FFD6C19A",
        )
        add_polygon_shape(
            nf_none, "NeckNoneWingShadowR",
            [(32.0, -18.0), (11.0, -8.0), (13.0, -4.0), (30.0, -13.0)],
            ids, fill_color="FFD6C19A",
        )
        # 4. Crisp collar stand curve hugging the throat
        add_polygon_shape(
            nf_none, "NeckNoneBand",
            [(-31.0, -37.0), (-10.0, -41.0), (12.0, -41.0), (31.0, -36.0), (27.0, -23.0), (8.0, -20.0), (-8.0, -20.0), (-27.0, -24.0)],
            ids, fill_color="FFF3E7CE", stroke_color="FF241B14", stroke_width=2.3,
        )
        # 5. Center placket seam & fine 1920s pintuck pleats
        add_polygon_shape(
            nf_none, "NeckNonePlacketCenter",
            [(1.0, -21.0), (0.0, 42.0)],
            ids, stroke_color="FF241B14", stroke_width=1.6, closed=False,
        )
        for p_idx, pts in enumerate((
            [(-8.0, -16.0), (-7.5, 31.0)],
            [(-16.5, -12.0), (-15.0, 19.0)],
            [(10.0, -16.0), (9.0, 31.0)],
            [(18.5, -12.0), (17.0, 18.0)],
        )):
            add_polygon_shape(
                nf_none, f"NeckNonePleat_{p_idx}", pts,
                ids, stroke_color="FF7A664E", stroke_width=1.3, closed=False,
            )
        # 6. Warm under-collar bib shadow + tapered starched ivory dress-shirt bib (backmost, cleanly covering V-neck cutout)
        add_polygon_shape(
            nf_none, "NeckNoneBibShade",
            [(-28.0, -24.0), (28.0, -23.0), (23.0, -10.0), (0.0, -5.0), (-23.0, -11.0)],
            ids, fill_color="FFE0CCA6",
        )
        add_polygon_shape(
            nf_none, "NeckNoneBib",
            [(-32.0, -34.0), (32.0, -33.0), (28.0, -2.0), (14.0, 28.0), (0.0, 46.0), (-15.0, 28.0), (-28.0, -2.0)],
            ids, fill_color="FFF1E5CC", stroke_color="FF241B14", stroke_width=2.2,
        )

        nb_none_id = ids.next()
        nb_none = ET.SubElement(
            neck_back_solo,
            "Node",
            {"x": "-6.0", "y": "-136.0", "scaleX": "0.920", "scaleY": "0.920", "name": "NeckBack_none", "id": nb_none_id},
        )
        if collar_shadow_aid:
            ET.SubElement(nb_none, "Image", {"assetId": collar_shadow_aid, "name": "NeckBridgeImg_none", "id": ids.next()})

        body_none_anim_id = ids.next()
        body_none_anim = ET.SubElement(
            candidate_ab, "LinearAnimation", {"duration": "1", "name": "body_none", "id": body_none_anim_id}
        )
        for solo_el, target_nid in ((neck_front_solo, nf_none_id), (neck_back_solo, nb_none_id)):
            ko = ET.SubElement(body_none_anim, "KeyedObject", {"objectId": solo_el.get("id"), "id": ids.next()})  # type: ignore[arg-type]
            kp = ET.SubElement(ko, "KeyedProperty", {"propertyKey": "296", "id": ids.next()})
            ET.SubElement(kp, "KeyFrameId", {"frame": "0", "value": target_nid, "interpolationType": "hold", "id": ids.next()})

        body_layer = find_by_name(sm, "StateMachineLayer", "BodyLayer")
        body_prop_id = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", "body").get("id")
        assert body_prop_id
        b_idx = len(list(body_layer.findall("AnimationState")))
        b_st_id = ids.next()
        ET.SubElement(
            body_layer,
            "AnimationState",
            {"x": str(200 + (b_idx % 6) * 220), "y": str((b_idx // 6) * 180), "animationId": body_none_anim_id, "id": b_st_id},
        )
        b_any = body_layer.find("AnyState")
        assert b_any is not None
        b_tr = make_transition(b_any, b_st_id, ids, duration=0)
        make_vm_cond(b_tr, f"{cand_vm_id}-{body_prop_id}", ids, enum_val_id=body_none_vid)

    outfit_enum = find_by_name(root, "DataEnumCustom", "OutfitKind")
    outfit_val_ids = {
        v.get("key"): v.get("id")
        for v in outfit_enum.findall("DataEnumValue")
        if v.get("key") and v.get("id")
    }
    cand_outfit_prop = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", "outfit").get("id")
    assert cand_outfit_prop and len(outfit_val_ids) >= 4

    def clone_skinned_tint_for_harm(src_shape: ET.Element, new_name: str, max_y: float | None = None) -> str:
        cloned = copy.deepcopy(src_shape)
        cloned.set("name", new_name)
        cloned.set("blendModeValue", "color")
        cloned.set("opacity", "0.86")
        # Assign fresh unique IDs to every cloned element (preserving Tendon `boneId` references!)
        for el in cloned.iter():
            if el.get("id"):
                el.set("id", ids.next())
        if max_y is not None:
            for sv in cloned.iter("StraightVertex"):
                if sv.get("y") and float(sv.get("y")) > max_y:  # type: ignore[arg-type]
                    sv.set("y", f"{max_y:.2f}")
                if sv.get("x"):
                    # Slightly inset horizontally so OutfitHarm stays strictly inside trouser ink contours!
                    sv.set("x", f"{float(sv.get('x')) * 0.94:.2f}")  # type: ignore[arg-type]
        sc = cloned.find(".//SolidColor")
        assert sc is not None
        for db in list(sc.findall("DataBindContext")):
            sc.remove(db)
        sc.set("colorValue", "00FFFFFF")
        sc_id = sc.get("id")
        assert sc_id
        parent = find_parent(candidate_ab, src_shape)
        # Insert immediately AFTER src_shape so user's custom `outfitTint`/`legsTint` draws ON TOP!
        parent.insert(list(parent).index(src_shape) + 1, cloned)
        return sc_id

    arm_native_outfit = {
        "claws": "morning_coat",
        "feathered_claws": "velvet_cape",
        "tentacles": "opera_tux",
        "mechanical": "brass_vest",
    }
    outfit_sleeve_colors = {
        "morning_coat": "FF2B4E38",
        "opera_tux": "FF1B253A",
        "velvet_cape": "FF3D2442",
        "brass_vest": "FF644B36",
    }
    outfit_piston_trouser_colors = {
        "morning_coat": "FF26292B",
        "opera_tux": "FF1D222E",
        "velvet_cape": "FF28242C",
        "brass_vest": "00FFFFFF",
    }

    harm_targets: list[tuple[str, str]] = []  # (solid_color_id, kind)
    for side in ("RightArmImg", "LeftArmImg"):
        for arm_id in ("claws", "feathered_claws", "tentacles", "mechanical"):
            try:
                src = find_by_name(candidate_ab, "Shape", f"{side}_{arm_id}_SleeveTint")
            except KeyError:
                continue
            sc_id = clone_skinned_tint_for_harm(src, f"{side}_{arm_id}_OutfitHarm")
            harm_targets.append((sc_id, arm_id))
    for side in ("RightLegImg", "LeftLegImg"):
        try:
            src = find_by_name(candidate_ab, "Shape", f"{side}_pistons_LegTint")
        except KeyError:
            continue
        # Clamp strictly to trouser fabric above the brass piston collar (y <= 156)!
        sc_id = clone_skinned_tint_for_harm(src, f"{side}_pistons_OutfitHarm", max_y=156.0)
        harm_targets.append((sc_id, "pistons_trouser"))

    harm_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "OutfitHarmonizeLayer", "id": ids.next()})
    harm_entry = ET.SubElement(harm_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    harm_any = ET.SubElement(harm_layer, "AnyState", {"x": "0", "y": "-160", "id": ids.next()})
    ET.SubElement(harm_layer, "ExitState", {"x": "880", "y": "-160", "id": ids.next()})
    first_harm_st_id = None
    for idx_o, outfit_id in enumerate(("morning_coat", "opera_tux", "velvet_cape", "brass_vest")):
        hanim = ET.SubElement(
            candidate_ab,
            "LinearAnimation",
            {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": f"outfit_harm_{outfit_id}", "id": ids.next()},
        )
        for sc_id, kind in harm_targets:
            if kind == "pistons_trouser":
                cval = outfit_piston_trouser_colors[outfit_id]
            else:
                cval = "00FFFFFF" if arm_native_outfit[kind] == outfit_id else outfit_sleeve_colors[outfit_id]
            ko = ET.SubElement(hanim, "KeyedObject", {"objectId": sc_id, "id": ids.next()})
            kp = ET.SubElement(ko, "KeyedProperty", {"propertyKey": "37", "id": ids.next()})
            ET.SubElement(kp, "KeyFrameColor", {"value": cval, "frame": "0", "interpolationType": "hold", "id": ids.next()})
        hst = ET.SubElement(
            harm_layer,
            "AnimationState",
            {"x": str(200 + idx_o * 190), "y": "0", "animationId": hanim.get("id"), "id": ids.next()},
        )
        if first_harm_st_id is None:
            first_harm_st_id = hst.get("id")
        tr_oh = make_transition(harm_any, hst.get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(tr_oh, f"{cand_vm_id}-{cand_outfit_prop}", ids, enum_val_id=outfit_val_ids[outfit_id])
    assert first_harm_st_id
    make_transition(harm_entry, first_harm_st_id, ids, duration=0)

    # 13. Broadsheet Paper-Marionette Modular Head Rig v9 (fine-etched vector EyeRig & clipped
    #     split-jaw MouthRig, paper grain, concave inset tint contours, antique brass pin-joint hardware)
    eyes_ab = find_by_name(root, "Artboard", manifest["components"]["eyesComponent"]["name"])
    v8head.apply_v8_modular_head(
        root=root,
        candidate_ab=candidate_ab,
        eyes_ab=eyes_ab,
        face_vm=face_vm,
        face_inst=face_inst,
        cand_vm=cand_vm,
        cand_default_inst=cand_default_inst,
        pose_value_ids=pose_value_ids,
        cand_pose_prop=cand_pose_prop,
        cand_rm_prop=cand_rm_prop,
        ids=ids,
        find_by_name=find_by_name,
        find_parent=find_parent,
        make_transition=make_transition,
        make_vm_cond=make_vm_cond,
        add_double_track=add_double_track,
        paper_mode=paper_mode,
    )

    # 14. v10 Wave 1 Living Marionette Upgrades (5 nested animated wearable sub-rigs,
    #     circular shoulder-socket tabs, torso breath & secondary physics, authored polygon material masks)
    v10living.apply_v10_living_marionette(
        root=root,
        candidate_ab=candidate_ab,
        face_vm=face_vm,
        face_inst=face_inst,
        cand_vm=cand_vm,
        pose_value_ids=pose_value_ids,
        cand_pose_prop=cand_pose_prop,
        cand_rm_prop=cand_rm_prop,
        ids=ids,
        find_by_name=find_by_name,
        make_transition=make_transition,
        make_vm_cond=make_vm_cond,
        add_double_track=add_double_track,
    )

    # 15. v10 Wave 2A Broadsheet Collage, Mirror-Safe Ransom-Note FX, Paper-Flex Shadow,
    #     & Full Material-Protected SlotTint Rollout
    v10wave2.apply_v10_wave2_collage(
        root=root,
        candidate_ab=candidate_ab,
        face_vm=face_vm,
        face_inst=face_inst,
        cand_vm=cand_vm,
        pose_value_ids=pose_value_ids,
        cand_pose_prop=cand_pose_prop,
        cand_rm_prop=cand_rm_prop,
        ids=ids,
        find_by_name=find_by_name,
        find_parent=find_parent,
        make_transition=make_transition,
        make_vm_cond=make_vm_cond,
        add_double_track=add_double_track,
        include_wave2_protos=False,
    )

    # 16. v10 Wave 2B Cross-Species Muzzle-Depth Calibration (shipping) +
    #     Optional Preview-Gated Hybrid 1920s Gouache + Vector Wave 2B Cosmetics (`--include-wave2-protos`)
    v10wave2b.apply_v10_muzzle_depth_calibration(
        root=root,
        candidate_ab=candidate_ab,
        cand_vm=cand_vm,
        cand_vm_id=cand_vm_id,
        cand_rm_prop=cand_rm_prop,
        ids=ids,
        find_by_name=find_by_name,
        make_transition=make_transition,
        make_vm_cond=make_vm_cond,
        add_double_track=add_double_track,
    )
    if include_wave2_protos:
        v12promo.apply_v12_wave2_promotion(
            root=root,
            candidate_ab=candidate_ab,
            face_vm=face_vm,
            face_inst=face_inst,
            cand_vm=cand_vm,
            pose_value_ids=pose_value_ids,
            ids=ids,
            find_by_name=find_by_name,
            find_parent=find_parent,
            make_transition=make_transition,
            make_vm_cond=make_vm_cond,
            add_double_track=add_double_track,
            clone_with_fresh_ids=clone_with_fresh_ids,
            rewrite_anim_tracks=rewrite_anim_tracks,
        )

    # 16.5. Build 5 Coordinated `ears="none"` & `nose="none"` Toggle (`--include-build5-none`, default=False)
    #       Cleanly hides V8EarLeftSolo/V8EarRightSolo & V8NoseSolo and routes EarLifeLayer/NoseLifeLayer/
    #       V10MuzzleDepthLayer to neutral/still with 0.0000% Reduce Motion drift and 100% SM completeness!
    if include_build5_none:
        def _find_state_for_anim(layer: ET.Element, anim_name: str) -> ET.Element:
            aid = find_by_name(candidate_ab, "LinearAnimation", anim_name).get("id")
            st = next((s for s in layer.findall("AnimationState") if s.get("animationId") == aid), None)
            assert st is not None, f"Missing AnimationState for '{anim_name}' in {layer.get('name')}"
            return st

        # A. `ears = "none"` (No Ears)
        ears_enum = find_by_name(root, "DataEnumCustom", "EarsKind")
        ears_none_vid = ids.next()
        ET.SubElement(ears_enum, "DataEnumValue", {"key": "none", "value": "No Ears", "id": ears_none_vid})
        ear_l_solo = find_by_name(candidate_ab, "Solo", "V8EarLeftSolo")
        ear_r_solo = find_by_name(candidate_ab, "Solo", "V8EarRightSolo")
        ear_l_none_id = ids.next()
        ear_r_none_id = ids.next()
        ET.SubElement(ear_l_solo, "Node", {"name": "V8EarL_none", "id": ear_l_none_id})
        ET.SubElement(ear_r_solo, "Node", {"name": "V8EarR_none", "id": ear_r_none_id})

        ears_none_anim_id = ids.next()
        ears_none_anim = ET.SubElement(
            candidate_ab, "LinearAnimation", {"duration": "1", "name": "v8_ears_none", "id": ears_none_anim_id}
        )
        for s_el, t_nid in ((ear_l_solo, ear_l_none_id), (ear_r_solo, ear_r_none_id)):
            ko = ET.SubElement(ears_none_anim, "KeyedObject", {"objectId": s_el.get("id"), "id": ids.next()})  # type: ignore[arg-type]
            kp = ET.SubElement(ko, "KeyedProperty", {"propertyKey": "296", "id": ids.next()})
            ET.SubElement(kp, "KeyFrameId", {"frame": "0", "value": t_nid, "interpolationType": "hold", "id": ids.next()})

        ears_layer = find_by_name(sm, "StateMachineLayer", "EarsLayer")
        ears_prop_id = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", "ears").get("id")
        assert ears_prop_id
        ears_path = f"{cand_vm_id}-{ears_prop_id}"
        e_idx = len(list(ears_layer.findall("AnimationState")))
        e_st_id = ids.next()
        ET.SubElement(
            ears_layer,
            "AnimationState",
            {"x": str(200 + (e_idx % 6) * 220), "y": str((e_idx // 6) * 180), "animationId": ears_none_anim_id, "id": e_st_id},
        )
        e_any = ears_layer.find("AnyState")
        assert e_any is not None
        e_tr = make_transition(e_any, e_st_id, ids, duration=0)
        make_vm_cond(e_tr, ears_path, ids, enum_val_id=ears_none_vid)

        # Guard EarLifeLayer so `ears == none` locks cleanly onto `v8_earlife_still` with zero pose competition
        el_layer = find_by_name(sm, "StateMachineLayer", "EarLifeLayer")
        el_any = el_layer.find("AnyState")
        assert el_any is not None
        for existing_tr in list(el_any.findall("StateTransition")):
            make_vm_cond(existing_tr, ears_path, ids, op="notEqual", enum_val_id=ears_none_vid)
        st_el_still_id = _find_state_for_anim(el_layer, "v8_earlife_still").get("id")
        assert st_el_still_id
        tr_el_none = make_transition(el_any, st_el_still_id, ids, duration=0)
        make_vm_cond(tr_el_none, ears_path, ids, enum_val_id=ears_none_vid)
        el_any.remove(tr_el_none)
        el_any.insert(0, tr_el_none)

        # B. `nose = "none"` (No Nose)
        nose_enum = find_by_name(root, "DataEnumCustom", "NoseKind")
        nose_none_vid = ids.next()
        ET.SubElement(nose_enum, "DataEnumValue", {"key": "none", "value": "No Nose", "id": nose_none_vid})
        nose_solo = find_by_name(candidate_ab, "Solo", "V8NoseSolo")
        nose_none_id = ids.next()
        ET.SubElement(nose_solo, "Node", {"name": "V8Nose_none", "id": nose_none_id})

        nose_none_anim_id = ids.next()
        nose_none_anim = ET.SubElement(
            candidate_ab, "LinearAnimation", {"duration": "1", "name": "v8_nose_none", "id": nose_none_anim_id}
        )
        ko = ET.SubElement(nose_none_anim, "KeyedObject", {"objectId": nose_solo.get("id"), "id": ids.next()})  # type: ignore[arg-type]
        kp = ET.SubElement(ko, "KeyedProperty", {"propertyKey": "296", "id": ids.next()})
        ET.SubElement(kp, "KeyFrameId", {"frame": "0", "value": nose_none_id, "interpolationType": "hold", "id": ids.next()})

        nose_layer = find_by_name(sm, "StateMachineLayer", "NoseLayer")
        nose_prop_id = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", "nose").get("id")
        assert nose_prop_id
        nose_path = f"{cand_vm_id}-{nose_prop_id}"
        n_idx = len(list(nose_layer.findall("AnimationState")))
        n_st_id = ids.next()
        ET.SubElement(
            nose_layer,
            "AnimationState",
            {"x": str(200 + (n_idx % 6) * 220), "y": str((n_idx // 6) * 180), "animationId": nose_none_anim_id, "id": n_st_id},
        )
        n_any = nose_layer.find("AnyState")
        assert n_any is not None
        n_tr = make_transition(n_any, n_st_id, ids, duration=0)
        make_vm_cond(n_tr, nose_path, ids, enum_val_id=nose_none_vid)

        # Route NoseLifeLayer & V10MuzzleDepthLayer cleanly to still/neutral when `nose == none`
        nl_layer = find_by_name(sm, "StateMachineLayer", "NoseLifeLayer")
        nl_any = nl_layer.find("AnyState")
        assert nl_any is not None
        tr_nl_none = make_transition(nl_any, _find_state_for_anim(nl_layer, "v8_noselife_still").get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(tr_nl_none, nose_path, ids, enum_val_id=nose_none_vid)

        mz_layer = find_by_name(sm, "StateMachineLayer", "V10MuzzleDepthLayer")
        mz_any = mz_layer.find("AnyState")
        assert mz_any is not None
        tr_mz_none = make_transition(mz_any, _find_state_for_anim(mz_layer, "v10_muzzle_neutral").get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(tr_mz_none, nose_path, ids, enum_val_id=nose_none_vid)

    # 17. Living Shipping Boss & Season 1 Wearables (clockwork_antlers cogs, opera_crown jewel glints,
    #     aviator_goggles lens sheen, brass_monocle_fob pendulum + ticking watch, gilded_gavel spark;
    #     0 extra artboards, 0.0000% Reduce Motion!)
    v12bossw.apply_v12_living_boss_wearables(
        candidate_ab=candidate_ab,
        cand_vm_id=cand_vm_id,
        cand_pose_prop=cand_pose_prop,
        cand_rm_prop=cand_rm_prop,
        pose_value_ids=pose_value_ids,
        ids=ids,
        find_by_name=find_by_name,
        make_transition=make_transition,
        make_vm_cond=make_vm_cond,
        add_double_track=add_double_track,
    )

    # 17.5. v13 Rigid Split-Pin Paper-Cutout Limbs (42 rigid cardstock segments + antique brass
    #       knee & wrist split-pins, zero mesh shear, ElbowB/KneeB consolidation, full OutfitHarm!)
    v13limbs.apply_v13_splitpin_limbs(
        root=root,
        candidate_ab=candidate_ab,
        cand_vm=cand_vm,
        ids=ids,
        find_by_name=find_by_name,
        find_parent=find_parent,
        add_double_track=add_double_track,
    )

    # 18. Parametric 1920s Puppet Body Builds (`classic` | `stout` | `lanky`, 0 extra sprites,
    #     always available in shipping & promoted builds, defaulting cleanly to `classic`).
    v12builds.apply_v12_body_builds(
        root=root,
        candidate_ab=candidate_ab,
        cand_vm=cand_vm,
        cand_inst=cand_inst,
        ids=ids,
        find_by_name=find_by_name,
        make_transition=make_transition,
        make_vm_cond=make_vm_cond,
        add_double_track=add_double_track,
    )

    # 19. v14 Living Shipping Wearables (11 bidirectional vector sub-rigs + V14LivingWearablesLayer:
    #     bowler smug pop, cloche beaded fringe, fascinator/opera pendulum plumes, giant bow bounce,
    #     laurel victory gold shimmer, wig chalk puff, round_shades/cat_eye lens glint & shocked peek,
    #     sash tassel, campaign rosette ribbons, crescent moon pendulum; 0 extra sprites, 0.0000% RM!)
    v14wear.apply_v14_living_wearables(
        root=root,
        candidate_ab=candidate_ab,
        face_vm=face_vm,
        face_inst=face_inst,
        cand_vm=cand_vm,
        pose_value_ids=pose_value_ids,
        cand_pose_prop=cand_pose_prop,
        cand_rm_prop=cand_rm_prop,
        ids=ids,
        find_by_name=find_by_name,
        make_transition=make_transition,
        make_vm_cond=make_vm_cond,
        add_double_track=add_double_track,
    )

    # 20. v13.1 Torso Split-Pin Articulation & Extreme-Emote Seam Cohesion (brass collar/waist pins,
    #     waist-pelvis seam bridge, hinged coat-tail/cape flare wings & lapel flap articulation)
    v14torso.apply_v14_torso_pins(
        candidate_ab=candidate_ab,
        cand_vm=cand_vm,
        pose_value_ids=pose_value_ids,
        cand_pose_prop=cand_pose_prop,
        cand_rm_prop=cand_rm_prop,
        ids=ids,
        find_by_name=find_by_name,
        find_parent=find_parent,
        make_transition=make_transition,
        make_vm_cond=make_vm_cond,
        add_double_track=add_double_track,
    )

    # 21. v14 8 Ballyhoo Party Boss Signature Combustion Gags (zero wire changes, 100% disjoint slots,
    #     0 extra sprites, 0.0000% RM drift, visible in .fullBody, .bossBust, and .bossPortrait!)
    v14bossgags.apply_v14_boss_gags(
        root=root,
        candidate_ab=candidate_ab,
        face_vm=face_vm,
        face_inst=face_inst,
        cand_vm=cand_vm,
        pose_value_ids=pose_value_ids,
        ids=ids,
        find_by_name=find_by_name,
        make_transition=make_transition,
        make_vm_cond=make_vm_cond,
        add_double_track=add_double_track,
    )

    # 22. OPTIONAL PREVIEW-GATED Season 2 Concepts (STRICTLY default=False — NEVER ships in candidate.riv!)
    if include_season2_concepts:
        v14s2prev.apply_v14_season2_preview(
            root=root,
            candidate_ab=candidate_ab,
            cand_vm=cand_vm,
            cand_inst=cand_inst,
            cand_rm_prop=cand_rm_prop,
            ids=ids,
            find_by_name=find_by_name,
            make_transition=make_transition,
            make_vm_cond=make_vm_cond,
            add_double_track=add_double_track,
            rewrite_anim_tracks=rewrite_anim_tracks,
        )

    ET.indent(tree, space="    ")
    tree.write(SCENE_PATH, encoding="utf-8", xml_declaration=False)
    print(f"Compiled Broadsheet Paper-Marionette rig v14 ({paper_mode}, protos={include_wave2_protos}, s2_preview={include_season2_concepts}, neck_none={include_neck_none}, build5_none={include_build5_none}) into {SCENE_PATH} ({SCENE_PATH.stat().st_size:,} bytes)")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--paper-mode", choices=("subtle", "ransom"), default="subtle")
    ap.add_argument("--no-wave2-protos", dest="include_wave2_protos", action="store_false", default=True, help="Exclude promoted Wave 2B/2C items")
    ap.add_argument("--include-wave2-protos", dest="include_wave2_protos", action="store_true", help="Include promoted Wave 2B/2C items (default)")
    ap.add_argument("--include-season2-concepts", action="store_true", default=False, help="Preview-only Season 2 heads & emotes (NEVER ship in candidate.riv!)")
    ap.add_argument("--include-neck-none", action="store_true", default=False, help="Legacy alias enabling BodyKind=none only; prefer --include-build5-none")
    ap.add_argument("--no-build5-none", dest="include_build5_none", action="store_false", default=True, help="Exclude Build 5 none branches (body, ears, nose)")
    ap.add_argument("--include-build5-none", dest="include_build5_none", action="store_true", help="Include Build 5 none branches for body (Open Collar), ears (No Ears), and nose (No Nose) (default)")
    cli_args = ap.parse_args()
    main(
        paper_mode=cli_args.paper_mode,
        include_wave2_protos=cli_args.include_wave2_protos,
        include_season2_concepts=cli_args.include_season2_concepts,
        include_neck_none=cli_args.include_neck_none,
        include_build5_none=cli_args.include_build5_none,
    )

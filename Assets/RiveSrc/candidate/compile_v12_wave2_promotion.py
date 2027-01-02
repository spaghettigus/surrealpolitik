#!/usr/bin/env python3
"""v12 — Clean Phase B Slot-Promotion Build (`--include-wave2-protos`) for:
  1. Tier 2 Free Base `arms: white_gloves` (15-bone-skinned, exact `boar_arm_near/far` UVs,
     full `OutfitHarmonizeLayer` coverage across all base + promoted outfits).
  2. All 14 Wave 2B + Wave 2C Hybrid Gouache + Vector Sub-Rigs promoted directly into REAL
     wearable slots (`hat`, `outfit`, `nose`, `glasses`, `lapel`, `arms`, `legs`) with full
     bidirectional `speed="-1"` playback and `0.0000%` Reduce Motion static key-poses:
       - Hats (3):     `ransom_bowler`, `cuckoo_stovepipe`, `marionette_crossbar`
       - Outfits (3):  `sandwich_board`, `pork_barrel`, `bank_vault_chest`
       - Nose (1):     `pinocchio_nose`
       - Glasses (2):  `chain_monocle`, `hypno_specs`
       - Lapel (1):    `flip_flop_pinwheel`
       - Arms (1+1):   `white_gloves` (Free Base), `accordion_boxing_arm` (Wave 2C)
       - Legs (3):     `penny_farthing_legs`, `pogo_spring_legs`, `circus_stilts`
  3. 4 New Unhinged 15-Bone Emotes (pure bone curves, zero sprite bloat, L/R mirror-safe,
     `0` loop-seam pops, safe shoulder/hip envelopes, `0.0000%` RM drift):
       - `filibuster_rant`       (`dance`, 72f loop: wild finger-wagging speech tirade)
       - `ballot_stuff_shuffle`  (`dance`, 84f loop: shifty coat-flashing Broadway dance)
       - `monocle_shatter`       (`reaction`, 60f loop: theatrical shock recoil)
       - `champagne_pop`         (`celebration`, 72f loop: jubilant cork-pop victory celebration)

Strictly gated behind `--include-wave2-protos` until Phase B registers the IDs in `GameCore`
so shipping `candidate.riv` stays 100% 1:1 with `GameCore` today (strictly 8 active artboards,
`SHIPPING_BYTE_IDENTICAL_OK`).
"""

from __future__ import annotations

import copy
import xml.etree.ElementTree as ET
from pathlib import Path

from compile_v10_wave2b_hybrid import W2B_IMAGE_SPECS, build_wave2b_hybrid_artboards
from subrigs import (
    build_wave2c_hat_protos,
    build_wave2c_locomotion_protos,
    build_wave2c_outfit_protos,
)

TIER2_ARM_ASSETS = [
    ("white_gloves_arm_near", "tier2/white_gloves_arm_near.webp"),
    ("white_gloves_arm_far", "tier2/white_gloves_arm_far.webp"),
]

PROMOTED_ENUM_ADDITIONS: dict[str, list[tuple[str, str]]] = {
    "ArmsKind": [
        ("white_gloves", "Formal White Opera Gloves"),
        ("accordion_boxing_arm", "Scissor Boxing Glove"),
    ],
    "HatKind": [
        ("ransom_bowler", "Ransom-Note Bowler"),
        ("cuckoo_stovepipe", "Clockwork Cuckoo Topper"),
        ("marionette_crossbar", "Marionette Crossbar"),
    ],
    "OutfitKind": [
        ("sandwich_board", "VOTE FOR ME! Sandwich Board"),
        ("pork_barrel", "Tammany Barrel of Pork"),
        ("bank_vault_chest", "Bank Vault Chest"),
    ],
    "NoseKind": [
        ("pinocchio_nose", "Pinocchio Lie-Meter"),
    ],
    "GlassesKind": [
        ("chain_monocle", "Pop-Off Chain Monocle"),
        ("hypno_specs", "Hypno-Swirl Campaign Specs"),
    ],
    "LapelKind": [
        ("flip_flop_pinwheel", "Spinning YES/NO Pinwheel"),
    ],
    "LegsKind": [
        ("penny_farthing_legs", "Penny-Farthing Unicycle"),
        ("pogo_spring_legs", "Vaudeville Pogo-Spring"),
        ("circus_stilts", "Circus Stilts"),
    ],
    "DanceKind": [
        ("filibuster_rant", "Filibuster Finger-Wag Rant"),
        ("ballot_stuff_shuffle", "Ballot-Stuff Coat Shuffle"),
    ],
    "ReactionKind": [
        ("monocle_shatter", "Monocle Shatter Recoil"),
    ],
    "CelebrationKind": [
        ("champagne_pop", "Champagne Cork Pop"),
    ],
}

PROMOTED_NODE_NAMES = {
    "RightArmImg_white_gloves_Wrap",
    "LeftArmImg_white_gloves_Wrap",
    "RightArmImg_accordion_none",
    "LeftArmImg_accordion_none",
    "Hat_ransom_bowler",
    "Hat_cuckoo_stovepipe",
    "Hat_marionette_crossbar",
    "OutfitFront_sandwich_board",
    "OutfitFront_pork_barrel",
    "OutfitFront_bank_vault_chest",
    "OutfitFlap_w2_none",
    "OutfitTails_w2_none",
    "V8Nose_pinocchio_nose",
    "Glasses_chain_monocle",
    "Glasses_hypno_specs",
    "Lapel_flip_flop_pinwheel",
    "W2C_CrossbarSolo",
    "W2C_CrossbarMount",
    "W2C_BoxingArmSolo",
    "W2C_BoxingArmMount",
    "W2CLocomotionGroup",
}

PROMOTED_LAYER_NAMES = {
    "V12LocomotionLayer",
    "V12CrossbarLayer",
    "V12BoxingArmLayer",
}

PROMOTED_ANIM_NAMES = {
    "arms_white_gloves",
    "arms_accordion_boxing_arm",
    "hat_ransom_bowler",
    "hat_cuckoo_stovepipe",
    "hat_marionette_crossbar",
    "outfit_sandwich_board",
    "outfit_pork_barrel",
    "outfit_bank_vault_chest",
    "outfit_harm_sandwich_board",
    "outfit_harm_pork_barrel",
    "outfit_harm_bank_vault_chest",
    "v8_nose_pinocchio_nose",
    "glasses_chain_monocle",
    "glasses_hypno_specs",
    "lapel_flip_flop_pinwheel",
    "legs_penny_farthing_legs",
    "legs_pogo_spring_legs",
    "legs_circus_stilts",
    "v12_loco_standard",
    "v12_loco_penny_farthing_legs",
    "v12_loco_pogo_spring_legs",
    "v12_loco_circus_stilts",
    "v12_crossbar_off",
    "v12_crossbar_on",
    "v12_boxing_off",
    "v12_boxing_on",
    "dance_filibuster_rant",
    "dance_ballot_stuff_shuffle",
    "react_monocle_shatter",
    "celeb_champagne_pop",
}

# 4 New Unhinged 15-Bone Emotes (pure bone curves, zero sprite bloat, 0 loop-seam pops,
# strictly inside safe cross-species envelope: L_Shoulder [1.50..3.12], R_Shoulder [-0.90..1.65],
# L_Hip/R_Hip [0.85..2.25] with span <= 1.60!)
NEW_UNHINGED_EMOTES: list[dict] = [
    {
        "slot": "dance",
        "id": "filibuster_rant",
        "label": "Filibuster Finger-Wag Rant",
        "animName": "dance_filibuster_rant",
        "pose": "dancing",
        "duration": 72,
        "stateX": 1320,
        "stateY": 240,
        "tracks": {
            ("BodyRoot", "x"): [(0, 0.0), (12, -10.0), (24, 6.0), (36, -12.0), (48, 8.0), (60, -8.0), (72, 0.0)],
            ("BodyRoot", "y"): [(0, 796.0), (9, 788.0), (18, 800.0), (27, 786.0), (36, 802.0), (45, 788.0), (54, 800.0), (63, 787.0), (72, 796.0)],
            ("BodyRoot", "scaleX"): [(0, 1.00), (9, 0.96), (18, 1.05), (27, 0.95), (36, 1.06), (45, 0.96), (54, 1.05), (63, 0.96), (72, 1.00)],
            ("BodyRoot", "scaleY"): [(0, 1.00), (9, 1.05), (18, 0.95), (27, 1.06), (36, 0.94), (45, 1.05), (54, 0.95), (63, 1.05), (72, 1.00)],
            ("TorsoPivot", "rotation"): [(0, -0.14), (18, 0.04), (36, -0.22), (54, 0.06), (72, -0.14)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.20), (23, -0.14), (41, 0.30), (59, -0.16), (72, 0.20)],
            ("HeadPivot", "rotation"): [(0, -0.12), (12, 0.14), (24, -0.16), (36, 0.16), (48, -0.15), (60, 0.12), (72, -0.12)],
            ("HatPivot", "y"): [(0, -92.0), (12, -108.0), (24, -90.0), (36, -112.0), (48, -90.0), (60, -106.0), (72, -92.0)],
            ("HatPivot", "rotation"): [(0, -0.14), (18, 0.18), (36, -0.22), (54, 0.18), (72, -0.14)],
            # Furious wagging orator right arm + emphatic pacing left arm (strictly inside safe bounds!)
            ("L_Shoulder", "rotation"): [(0, 2.74), (12, 3.04), (24, 2.52), (36, 3.06), (48, 2.48), (60, 2.98), (72, 2.74)],
            ("L_ElbowA", "rotation"): [(0, -0.46), (12, -0.78), (24, -0.22), (36, -0.82), (48, -0.20), (60, -0.72), (72, -0.46)],
            ("R_Shoulder", "rotation"): [(0, -0.34), (12, 0.42), (24, -0.74), (36, 0.46), (48, -0.78), (60, 0.38), (72, -0.34)],
            ("R_ElbowA", "rotation"): [(0, 0.42), (12, -0.24), (24, 0.72), (36, -0.26), (48, 0.74), (60, -0.20), (72, 0.42)],
            ("L_Hip", "rotation"): [(0, 1.66), (18, 1.82), (36, 1.54), (54, 1.84), (72, 1.66)],
            ("L_KneeA", "rotation"): [(0, -0.16), (18, -0.34), (36, 0.04), (54, -0.32), (72, -0.16)],
            ("R_Hip", "rotation"): [(0, 1.48), (18, 1.34), (36, 1.64), (54, 1.32), (72, 1.48)],
            ("R_KneeA", "rotation"): [(0, 0.04), (18, 0.06), (36, -0.32), (54, 0.06), (72, 0.04)],
        },
        "mouth": [(0, "speaking"), (8, "shocked"), (16, "speaking"), (24, "smug"), (32, "speaking"), (40, "shocked"), (48, "speaking"), (56, "smug"), (64, "speaking")],
    },
    {
        "slot": "dance",
        "id": "ballot_stuff_shuffle",
        "label": "Ballot-Stuff Coat Shuffle",
        "animName": "dance_ballot_stuff_shuffle",
        "pose": "dancing",
        "duration": 84,
        "stateX": 1320,
        "stateY": 420,
        "tracks": {
            ("BodyRoot", "x"): [(0, -14.0), (21, 14.0), (42, -16.0), (63, 16.0), (84, -14.0)],
            ("BodyRoot", "y"): [(0, 804.0), (14, 790.0), (28, 808.0), (42, 802.0), (56, 788.0), (70, 808.0), (84, 804.0)],
            ("BodyRoot", "scaleX"): [(0, 1.05), (14, 0.96), (28, 1.07), (42, 1.04), (56, 0.95), (70, 1.07), (84, 1.05)],
            ("BodyRoot", "scaleY"): [(0, 0.95), (14, 1.05), (28, 0.93), (42, 0.96), (56, 1.06), (70, 0.93), (84, 0.95)],
            ("TorsoPivot", "rotation"): [(0, -0.16), (21, 0.16), (42, -0.18), (63, 0.18), (84, -0.16)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.24), (27, -0.26), (48, 0.28), (69, -0.26), (84, 0.24)],
            # Shifty conspiratorial side-to-side head glances!
            ("HeadPivot", "rotation"): [(0, 0.18), (14, -0.20), (28, 0.20), (42, -0.18), (56, 0.22), (70, -0.20), (84, 0.18)],
            ("HatPivot", "y"): [(0, -90.0), (21, -100.0), (42, -88.0), (63, -102.0), (84, -90.0)],
            ("HatPivot", "rotation"): [(0, -0.12), (21, 0.14), (42, -0.14), (63, 0.14), (84, -0.12)],
            # Wide alternating coat-flashing elbow flares (keeping sleeves neatly clear of torso!)
            ("L_Shoulder", "rotation"): [(0, 1.88), (21, 2.78), (42, 1.84), (63, 2.86), (84, 1.88)],
            ("L_ElbowA", "rotation"): [(0, -0.18), (21, -0.66), (42, -0.16), (63, -0.70), (84, -0.18)],
            ("R_Shoulder", "rotation"): [(0, 1.24), (21, -0.32), (42, 1.28), (63, -0.38), (84, 1.24)],
            ("R_ElbowA", "rotation"): [(0, 0.18), (21, 0.66), (42, 0.16), (63, 0.70), (84, 0.18)],
            ("L_Hip", "rotation"): [(0, 1.92), (21, 1.38), (42, 1.96), (63, 1.36), (84, 1.92)],
            ("L_KneeA", "rotation"): [(0, -0.44), (21, 0.08), (42, -0.48), (63, 0.08), (84, -0.44)],
            ("R_Hip", "rotation"): [(0, 1.24), (21, 1.80), (42, 1.22), (63, 1.82), (84, 1.24)],
            ("R_KneeA", "rotation"): [(0, 0.08), (21, -0.44), (42, 0.08), (63, -0.48), (84, 0.08)],
        },
        "mouth": [(0, "smug"), (21, "idle"), (42, "smug"), (63, "victorious"), (76, "smug")],
    },
    {
        "slot": "reaction",
        "id": "monocle_shatter",
        "label": "Monocle Shatter Recoil",
        "animName": "react_monocle_shatter",
        "pose": "shocked",
        "duration": 60,
        "stateX": 1320,
        "stateY": 600,
        "tracks": {
            ("BodyRoot", "x"): [(0, 0.0), (10, 18.0), (24, 12.0), (40, -6.0), (60, 0.0)],
            ("BodyRoot", "y"): [(0, 796.0), (10, 804.0), (26, 818.0), (42, 800.0), (60, 796.0)],
            ("BodyRoot", "scaleX"): [(0, 1.00), (10, 0.94), (26, 1.12), (42, 0.98), (60, 1.00)],
            ("BodyRoot", "scaleY"): [(0, 1.00), (10, 1.04), (26, 0.88), (42, 1.02), (60, 1.00)],
            # Theatrical stunned backward chest whiplash + trembling recovery!
            ("TorsoPivot", "rotation"): [(0, 0.00), (10, 0.28), (20, 0.22), (32, 0.26), (46, -0.06), (60, 0.00)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.00), (14, -0.38), (30, 0.26), (48, -0.10), (60, 0.00)],
            ("HeadPivot", "rotation"): [(0, 0.00), (10, 0.24), (18, 0.14), (28, 0.22), (44, -0.08), (60, 0.00)],
            ("HatPivot", "y"): [(0, -90.0), (11, -92.0), (26, -90.0), (44, -90.0), (60, -90.0)],
            ("HatPivot", "rotation"): [(0, 0.00), (12, 0.30), (28, -0.20), (46, 0.08), (60, 0.00)],
            # Both hands fly upward in theatrical aristocratic shock recoil!
            ("L_Shoulder", "rotation"): [(0, 2.04), (10, 3.04), (24, 2.86), (42, 2.26), (60, 2.04)],
            ("L_ElbowA", "rotation"): [(0, -0.24), (10, -0.74), (24, -0.62), (42, -0.32), (60, -0.24)],
            ("R_Shoulder", "rotation"): [(0, 1.10), (10, -0.76), (24, -0.52), (42, 0.88), (60, 1.10)],
            ("R_ElbowA", "rotation"): [(0, 0.24), (10, 0.74), (24, 0.62), (42, 0.32), (60, 0.24)],
            ("L_Hip", "rotation"): [(0, 1.58), (10, 1.38), (26, 1.92), (44, 1.54), (60, 1.58)],
            ("L_KneeA", "rotation"): [(0, -0.06), (10, 0.08), (26, -0.46), (44, -0.04), (60, -0.06)],
            ("R_Hip", "rotation"): [(0, 1.54), (10, 1.76), (26, 1.24), (44, 1.58), (60, 1.54)],
            ("R_KneeA", "rotation"): [(0, 0.06), (10, -0.08), (26, 0.40), (44, 0.04), (60, 0.06)],
        },
        "mouth": [(0, "shocked"), (32, "shocked"), (46, "deadlock"), (56, "shocked")],
    },
    {
        "slot": "celebration",
        "id": "champagne_pop",
        "label": "Champagne Cork Pop",
        "animName": "celeb_champagne_pop",
        "pose": "victorious",
        "duration": 72,
        "stateX": 1320,
        "stateY": 780,
        "tracks": {
            ("BodyRoot", "x"): [(0, 0.0), (16, -6.0), (26, 8.0), (46, -8.0), (60, 4.0), (72, 0.0)],
            ("BodyRoot", "y"): [(0, 796.0), (16, 814.0), (26, 796.0), (40, 804.0), (54, 796.0), (72, 796.0)],
            ("BodyRoot", "scaleX"): [(0, 1.00), (16, 1.10), (26, 0.92), (40, 1.05), (54, 0.95), (72, 1.00)],
            ("BodyRoot", "scaleY"): [(0, 1.00), (16, 0.90), (26, 1.06), (40, 0.95), (54, 1.04), (72, 1.00)],
            # Anticipation dip -> explosive cork-pop lean back -> exuberant victory bob!
            ("TorsoPivot", "rotation"): [(0, -0.04), (16, -0.18), (26, 0.16), (44, -0.08), (58, 0.12), (72, -0.04)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.04), (20, 0.28), (32, -0.34), (50, 0.22), (64, -0.24), (72, 0.04)],
            ("HeadPivot", "rotation"): [(0, -0.04), (16, -0.14), (26, 0.18), (44, -0.08), (58, 0.12), (72, -0.04)],
            ("HatPivot", "y"): [(0, -90.0), (16, -88.0), (27, -98.0), (42, -92.0), (56, -96.0), (72, -90.0)],
            ("HatPivot", "rotation"): [(0, 0.02), (16, -0.14), (28, 0.30), (46, -0.18), (60, 0.20), (72, 0.02)],
            # Cork-popping skyward right-arm thrust + jubilant toast left arm!
            ("L_Shoulder", "rotation"): [(0, 2.24), (16, 1.98), (26, 3.04), (44, 2.66), (58, 2.98), (72, 2.24)],
            ("L_ElbowA", "rotation"): [(0, -0.34), (16, -0.24), (26, -0.68), (44, -0.44), (58, -0.62), (72, -0.34)],
            ("R_Shoulder", "rotation"): [(0, 0.84), (16, 1.12), (26, -0.82), (44, -0.42), (58, -0.76), (72, 0.84)],
            ("R_ElbowA", "rotation"): [(0, 0.36), (16, 0.44), (26, 0.22), (44, 0.48), (58, 0.26), (72, 0.36)],
            ("L_Hip", "rotation"): [(0, 1.60), (16, 1.88), (26, 1.38), (44, 1.72), (58, 1.44), (72, 1.60)],
            ("L_KneeA", "rotation"): [(0, -0.10), (16, -0.44), (26, 0.08), (44, -0.24), (58, 0.04), (72, -0.10)],
            ("R_Hip", "rotation"): [(0, 1.54), (16, 1.28), (26, 1.78), (44, 1.44), (58, 1.72), (72, 1.54)],
            ("R_KneeA", "rotation"): [(0, 0.08), (16, 0.04), (26, -0.42), (44, 0.06), (58, -0.30), (72, 0.08)],
        },
        "mouth": [(0, "smug"), (16, "speaking"), (24, "victorious"), (46, "smug"), (56, "victorious")],
    },
]


def strip_v12_wave2_promotion_blocks(
    root: ET.Element,
    candidate_ab: ET.Element,
    find_by_name,
    find_parent,
) -> None:
    """Cleanly strips all promoted Phase B slot items, assets, layers, states, and 4 new emotes
    so shipping `build_modular_rig.py --paper-mode subtle` stays 100.00% byte-identical."""
    # 1. Strip promoted ImageAssets
    tier2_names = {nm for nm, _ in TIER2_ARM_ASSETS}
    for ch in list(root):
        if ch.tag == "ImageAsset" and ch.get("name", "") in tier2_names:
            root.remove(ch)

    # 2. Strip promoted DataEnumValue entries (recording IDs so transitions referencing them strip cleanly)
    stripped_enum_val_ids: set[str] = set()
    for enum_name, entries in PROMOTED_ENUM_ADDITIONS.items():
        keys = {k for k, _ in entries}
        for de in root.findall("DataEnumCustom"):
            if de.get("name") == enum_name:
                for v in list(de.findall("DataEnumValue")):
                    if v.get("key") in keys:
                        if v.get("id"):
                            stripped_enum_val_ids.add(v.get("id"))  # type: ignore[arg-type]
                        de.remove(v)

    # 3. Strip promoted Nodes & Solos inside Candidate (skip children already removed with their wrapper)
    for nd in [el for el in candidate_ab.iter() if el.tag in ("Node", "Solo") and el.get("name", "") in PROMOTED_NODE_NAMES]:
        try:
            find_parent(candidate_ab, nd).remove(nd)
        except KeyError:
            pass

    # 4. Strip promoted StateMachineLayers + states/transitions referencing promoted animations
    sm = candidate_ab.find("StateMachine")
    strip_anim_ids = {
        a.get("id")
        for a in candidate_ab.findall("LinearAnimation")
        if a.get("name") in PROMOTED_ANIM_NAMES and a.get("id")
    }
    if sm is not None:
        for layer in list(sm.findall("StateMachineLayer")):
            if layer.get("name") in PROMOTED_LAYER_NAMES:
                sm.remove(layer)
                continue
            dead_state_ids = {
                st.get("id")
                for st in layer.findall("AnimationState")
                if st.get("animationId") in strip_anim_ids and st.get("id")
            }
            if dead_state_ids:
                for st in list(layer.findall("AnimationState")):
                    if st.get("id") in dead_state_ids:
                        layer.remove(st)
                for src in list(layer):
                    for tr in list(src.findall("StateTransition")):
                        if tr.get("stateToId") in dead_state_ids:
                            src.remove(tr)
            if stripped_enum_val_ids:
                for src in list(layer):
                    for tr in list(src.findall("StateTransition")):
                        if any(
                            vc.get("value") in stripped_enum_val_ids
                            for vc in tr.iter("TransitionValueEnumComparator")
                        ):
                            src.remove(tr)

    # 5. Strip promoted LinearAnimations
    for a in list(candidate_ab.findall("LinearAnimation")):
        if a.get("name") in PROMOTED_ANIM_NAMES:
            candidate_ab.remove(a)


def _add_enum_value(root: ET.Element, enum_name: str, key: str, label: str, ids, find_by_name) -> str:
    de = find_by_name(root, "DataEnumCustom", enum_name)
    for existing in de.findall("DataEnumValue"):
        if existing.get("key") == key and existing.get("id"):
            return existing.get("id")  # type: ignore[return-value]
    vid = ids.next()
    ET.SubElement(de, "DataEnumValue", {"key": key, "value": label, "id": vid})
    return vid


def _wire_slot_state(
    layer: ET.Element,
    anim_id: str,
    prop_path: str,
    new_enum_val_id: str,
    ids,
    make_transition,
    make_vm_cond,
    *,
    x: int = 860,
    y: int = 240,
) -> ET.Element:
    """Adds `new_st` to a wearable slot StateMachineLayer, matching either its AnyState pattern
    (e.g. `NoseLayer`) or full-mesh sibling-transition pattern (`HatLayer`, `OutfitLayer`, `ArmsLayer`, etc.)."""
    any_states = layer.findall("AnyState")
    existing_states = list(layer.findall("AnimationState"))
    uses_any = any(len(a.findall("StateTransition")) > 0 for a in any_states)

    new_st_id = ids.next()
    new_st = ET.SubElement(
        layer,
        "AnimationState",
        {"x": str(x), "y": str(y), "animationId": anim_id, "id": new_st_id},
    )

    if uses_any and any_states:
        tr = make_transition(any_states[0], new_st_id, ids, duration=0)
        make_vm_cond(tr, prop_path, ids, enum_val_id=new_enum_val_id)
        return new_st

    # Learn each existing sibling's entry condition from incoming transitions
    sib_val_ids: dict[str, str] = {}
    for sib in existing_states:
        for tr in sib.findall("StateTransition"):
            tid = tr.get("stateToId")
            if tid and tid not in sib_val_ids:
                cond = tr.find("TransitionViewModelCondition")
                if cond is not None and len(cond) >= 2:
                    v = cond[1].get("value")
                    if v:
                        sib_val_ids[tid] = v

    for sib in existing_states:
        sid = sib.get("id")
        assert sid
        t_to = make_transition(sib, new_st_id, ids, duration=0)
        make_vm_cond(t_to, prop_path, ids, enum_val_id=new_enum_val_id)
        if sid in sib_val_ids:
            t_back = make_transition(new_st, sid, ids, duration=0)
            make_vm_cond(t_back, prop_path, ids, enum_val_id=sib_val_ids[sid])
    return new_st


def _make_solo_anim(candidate_ab: ET.Element, name: str, pairs: list[tuple[str, str]], ids) -> ET.Element:
    anim = ET.SubElement(
        candidate_ab,
        "LinearAnimation",
        {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": name, "id": ids.next()},
    )
    for solo_id, target_id in pairs:
        ko = ET.SubElement(anim, "KeyedObject", {"objectId": solo_id, "id": ids.next()})
        kp = ET.SubElement(ko, "KeyedProperty", {"propertyKey": "296", "id": ids.next()})
        ET.SubElement(kp, "KeyFrameId", {"value": target_id, "frame": "0", "interpolationType": "hold", "id": ids.next()})
    return anim


def _mount_subrig_node(
    parent: ET.Element,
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
    scale: float,
    flip_x: float = 1.0,
    opacity: str | None = None,
    insert_idx: int | None = None,
) -> ET.Element:
    attrs = {
        "x": f"{x:.1f}",
        "y": f"{y:.1f}",
        "scaleX": f"{scale * flip_x:.3f}",
        "scaleY": f"{scale:.3f}",
        "name": name,
        "id": ids.next(),
    }
    if opacity is not None:
        attrs["opacity"] = opacity
    nd = ET.Element("Node", attrs)
    na = ET.SubElement(
        nd,
        "NestedArtboard",
        {
            "x": f"{-w * 0.5:.1f}",
            "y": f"{-h * 0.5:.1f}",
            "artboardId": ab_id,
            "dataBindPathIds": face_bind_path,
            "name": f"{name}Nest",
            "id": ids.next(),
        },
    )
    ET.SubElement(na, "NestedStateMachine", {"animationId": sm_id, "name": f"{name}SM", "id": ids.next()})
    if insert_idx is None:
        parent.append(nd)
    else:
        parent.insert(insert_idx, nd)
    return nd


def _add_image_asset(root: ET.Element, name: str, rel_under_assets: str, ids) -> str:
    aid = ids.next()
    ET.SubElement(root, "ImageAsset", {"file": f"assets/{rel_under_assets}", "name": name, "id": aid})
    return aid


def apply_v12_wave2_promotion(
    *,
    root: ET.Element,
    candidate_ab: ET.Element,
    face_vm: ET.Element,
    face_inst: ET.Element,
    cand_vm: ET.Element,
    pose_value_ids: dict[str, str],
    ids,
    find_by_name,
    find_parent,
    make_transition,
    make_vm_cond,
    add_double_track,
    clone_with_fresh_ids,
    rewrite_anim_tracks,
) -> None:
    """Promotes `white_gloves` + all 14 Wave 2B/2C hybrid cutouts + 4 new 15-bone emotes directly
    into Candidate's real wearable & emote slots (ONLY when `--include-wave2-protos`)."""
    cand_vm_id = cand_vm.get("id")
    fvm_id = face_vm.get("id")
    finst_id = face_inst.get("id")
    assert cand_vm_id and fvm_id and finst_id

    vm_props = {ch.get("name"): ch.get("id") for ch in face_vm if ch.tag.startswith("ViewModelProperty") and ch.get("name") and ch.get("id")}
    face_prop_id = find_by_name(cand_vm, "ViewModelPropertyViewModel", "face").get("id")
    assert face_prop_id
    face_bind_path = f"{cand_vm_id}-{face_prop_id}"
    sm = find_by_name(candidate_ab, "StateMachine", "CandidateSM")

    def prop_path(prop_name: str) -> str:
        pid = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", prop_name).get("id")
        assert pid
        return f"{cand_vm_id}-{pid}"

    # -------------------------------------------------------------------------
    # 1. Build all 7 Wave 2B + 7 Wave 2C bidirectional RM-safe nested sub-rigs
    # -------------------------------------------------------------------------
    w2b = build_wave2b_hybrid_artboards(
        root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track
    )
    w2c_loco = build_wave2c_locomotion_protos(
        root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track
    )
    w2c_out = build_wave2c_outfit_protos(
        root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track
    )
    w2c_hat = build_wave2c_hat_protos(
        root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track
    )

    # -------------------------------------------------------------------------
    # 2. Tier 2 Free Base `arms: white_gloves` + Wave 2C `arms: accordion_boxing_arm`
    #    (v13 `compile_v13_splitpin_limbs.py` populates the 6 rigid arm Solos,
    #     OutfitHarmonizeLayer keys, and LeftArm elbow/wrist pin visibility on both!)
    # -------------------------------------------------------------------------
    arms_layer = find_by_name(sm, "StateMachineLayer", "ArmsLayer")

    wg_val_id = _add_enum_value(root, "ArmsKind", "white_gloves", "Formal White Opera Gloves", ids, find_by_name)
    wg_anim = _make_solo_anim(candidate_ab, "arms_white_gloves", [], ids)
    _wire_slot_state(arms_layer, wg_anim.get("id"), prop_path("arms"), wg_val_id, ids, make_transition, make_vm_cond, x=720, y=140)  # type: ignore[arg-type]

    # Wave 2C `arms: accordion_boxing_arm` wrapped inside a Solo so AccordionBoxingArmProto NEVER
    # ticks when unequipped (hides front/gesturing LeftArm rigid cutouts + pins when active!).
    torso = find_by_name(candidate_ab, "Node", "TorsoPivot")
    outfit_solo = find_by_name(torso, "Solo", "OutfitFrontSolo")
    out_idx = list(torso).index(outfit_solo)
    box_none_id = ids.next()
    box_solo_id = ids.next()
    box_solo = ET.Element("Solo", {"activeComponentId": box_none_id, "name": "W2C_BoxingArmSolo", "id": box_solo_id})
    ET.SubElement(box_solo, "Node", {"name": "W2C_BoxingArmNone", "id": box_none_id})
    box_nd = _mount_subrig_node(
        box_solo, "W2C_BoxingArmMount", *w2c_out["AccordionBoxingArmProto"], face_bind_path, ids,
        x=-156.0, y=-76.0, w=380, h=220, scale=0.96, flip_x=-1.0, opacity="1.0",
    )
    torso.insert(out_idx, box_solo)
    box_val_id = _add_enum_value(root, "ArmsKind", "accordion_boxing_arm", "Scissor Boxing Glove", ids, find_by_name)
    box_anim = _make_solo_anim(candidate_ab, "arms_accordion_boxing_arm", [], ids)
    _wire_slot_state(arms_layer, box_anim.get("id"), prop_path("arms"), box_val_id, ids, make_transition, make_vm_cond, x=900, y=140)  # type: ignore[arg-type]

    # Disjoint V12BoxingArmLayer toggling W2C_BoxingArmSolo (active only when equipped!)
    b_off = _make_solo_anim(candidate_ab, "v12_boxing_off", [(box_solo_id, box_none_id)], ids)
    b_on = _make_solo_anim(candidate_ab, "v12_boxing_on", [(box_solo_id, box_nd.get("id"))], ids)  # type: ignore[list-item]
    bl = ET.SubElement(sm, "StateMachineLayer", {"name": "V12BoxingArmLayer", "id": ids.next()})
    b_en = ET.SubElement(bl, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    b_any = ET.SubElement(bl, "AnyState", {"x": "0", "y": "-140", "id": ids.next()})
    ET.SubElement(bl, "ExitState", {"x": "520", "y": "-140", "id": ids.next()})
    st_boff = ET.SubElement(bl, "AnimationState", {"x": "180", "y": "0", "animationId": b_off.get("id"), "id": ids.next()})
    st_bon = ET.SubElement(bl, "AnimationState", {"x": "380", "y": "0", "animationId": b_on.get("id"), "id": ids.next()})
    make_transition(b_en, st_boff.get("id"), ids, duration=0)
    arms_enum = find_by_name(root, "DataEnumCustom", "ArmsKind")
    for av in arms_enum.findall("DataEnumValue"):
        tr = make_transition(b_any, st_bon.get("id") if av.get("key") == "accordion_boxing_arm" else st_boff.get("id"), ids, duration=0)
        make_vm_cond(tr, prop_path("arms"), ids, enum_val_id=av.get("id"))

    # -------------------------------------------------------------------------
    # 3. Promote 3 Hats (`ransom_bowler`, `cuckoo_stovepipe`, `marionette_crossbar`)
    # -------------------------------------------------------------------------
    hat_solo = find_by_name(candidate_ab, "Solo", "HatSolo")
    hat_layer = find_by_name(sm, "StateMachineLayer", "HatLayer")
    breath_root = find_by_name(candidate_ab, "Node", "BreathRoot")

    hat_rb = _mount_subrig_node(hat_solo, "Hat_ransom_bowler", *w2b["RansomBowlerProto"], face_bind_path, ids, x=-2.0, y=-30.0, w=300, h=300, scale=0.84, flip_x=-1.0)
    hat_ck = _mount_subrig_node(hat_solo, "Hat_cuckoo_stovepipe", *w2c_hat["CuckooStovepipeProto"], face_bind_path, ids, x=-2.0, y=-36.0, w=260, h=260, scale=0.78, flip_x=-1.0)
    hat_mc = ET.SubElement(hat_solo, "Node", {"name": "Hat_marionette_crossbar", "id": ids.next()})
    cross_none_id = ids.next()
    cross_solo_id = ids.next()
    cross_solo = ET.Element("Solo", {"activeComponentId": cross_none_id, "name": "W2C_CrossbarSolo", "id": cross_solo_id})
    ET.SubElement(cross_solo, "Node", {"name": "W2C_CrossbarNone", "id": cross_none_id})
    cross_nd = _mount_subrig_node(
        cross_solo, "W2C_CrossbarMount", *w2c_hat["MarionetteCrossbarProto"], face_bind_path, ids,
        x=0.0, y=-602.0, w=340, h=420, scale=0.88, flip_x=-1.0, opacity="1.0",
    )
    breath_root.insert(0, cross_solo)

    for idx_h, (hid, hlbl, hnd) in enumerate((
        ("ransom_bowler", "Ransom-Note Bowler", hat_rb),
        ("cuckoo_stovepipe", "Clockwork Cuckoo Topper", hat_ck),
        ("marionette_crossbar", "Marionette Crossbar", hat_mc),
    )):
        hvid = _add_enum_value(root, "HatKind", hid, hlbl, ids, find_by_name)
        han = _make_solo_anim(candidate_ab, f"hat_{hid}", [(hat_solo.get("id"), hnd.get("id"))], ids)  # type: ignore[list-item]
        _wire_slot_state(hat_layer, han.get("id"), prop_path("hat"), hvid, ids, make_transition, make_vm_cond, x=1120 + idx_h * 150, y=280)  # type: ignore[arg-type]

    # Disjoint V12CrossbarLayer toggling W2C_CrossbarSolo (active only when equipped!)
    c_off = _make_solo_anim(candidate_ab, "v12_crossbar_off", [(cross_solo_id, cross_none_id)], ids)
    c_on = _make_solo_anim(candidate_ab, "v12_crossbar_on", [(cross_solo_id, cross_nd.get("id"))], ids)  # type: ignore[list-item]
    cl = ET.SubElement(sm, "StateMachineLayer", {"name": "V12CrossbarLayer", "id": ids.next()})
    c_en = ET.SubElement(cl, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    c_any = ET.SubElement(cl, "AnyState", {"x": "0", "y": "-140", "id": ids.next()})
    ET.SubElement(cl, "ExitState", {"x": "520", "y": "-140", "id": ids.next()})
    st_coff = ET.SubElement(cl, "AnimationState", {"x": "180", "y": "0", "animationId": c_off.get("id"), "id": ids.next()})
    st_con = ET.SubElement(cl, "AnimationState", {"x": "380", "y": "0", "animationId": c_on.get("id"), "id": ids.next()})
    make_transition(c_en, st_coff.get("id"), ids, duration=0)
    hat_enum = find_by_name(root, "DataEnumCustom", "HatKind")
    for hv in hat_enum.findall("DataEnumValue"):
        tr = make_transition(c_any, st_con.get("id") if hv.get("key") == "marionette_crossbar" else st_coff.get("id"), ids, duration=0)
        make_vm_cond(tr, prop_path("hat"), ids, enum_val_id=hv.get("id"))

    # -------------------------------------------------------------------------
    # 4. Promote 3 Outfits (`sandwich_board`, `pork_barrel`, `bank_vault_chest`)
    # -------------------------------------------------------------------------
    flap_solo = find_by_name(candidate_ab, "Solo", "OutfitLapelFlapSolo")
    tails_solo = find_by_name(candidate_ab, "Solo", "OutfitTailsSolo")
    outfit_layer = find_by_name(sm, "StateMachineLayer", "OutfitLayer")
    harm_layer = find_by_name(sm, "StateMachineLayer", "OutfitHarmonizeLayer")
    harm_any = harm_layer.find("AnyState")
    assert harm_any is not None

    flap_none = ET.SubElement(flap_solo, "Node", {"name": "OutfitFlap_w2_none", "id": ids.next()})
    tails_none = ET.SubElement(tails_solo, "Node", {"name": "OutfitTails_w2_none", "id": ids.next()})
    r_arm_off = find_by_name(candidate_ab, "Node", "RightArmOutfitOffset")
    l_arm_off = find_by_name(candidate_ab, "Node", "LeftArmOutfitOffset")
    lap_off = find_by_name(candidate_ab, "Node", "LapelOutfitOffset")

    # Gather all arm/leg/shoulder-cap harm color IDs so promoted outfits harmonize sleeves cleanly too!
    all_arm_harm_sc_ids: list[str] = []
    for sh in candidate_ab.iter("Shape"):
        nm = sh.get("name", "")
        if nm.endswith("_OutfitHarm") and "LegImg" not in nm:
            sc = sh.find(".//SolidColor")
            if sc is not None and sc.get("id"):
                all_arm_harm_sc_ids.append(sc.get("id"))  # type: ignore[arg-type]
        elif nm in ("V10CapFabric_Right", "V10CapFabric_Left"):
            sc = sh.find(".//SolidColor")
            if sc is not None and sc.get("id"):
                all_arm_harm_sc_ids.append(sc.get("id"))  # type: ignore[arg-type]

    outfit_specs = [
        ("sandwich_board", "VOTE FOR ME! Sandwich Board", w2b["SandwichBoardProto"], (-4.0, -14.0, 300, 320, 0.92), "FF24262A"),
        ("pork_barrel", "Tammany Barrel of Pork", w2b["PorkBarrelProto"], (-2.0, -10.0, 300, 320, 0.92), "FF4A3324"),
        ("bank_vault_chest", "Bank Vault Chest", w2c_out["BankVaultChestProto"], (-2.0, -12.0, 260, 320, 0.90), "FF2B323B"),
    ]
    for idx_o, (oid, olbl, (ab_id, sm_id), (ox, oy, ow, oh, osc), slv_col) in enumerate(outfit_specs):
        ond = _mount_subrig_node(outfit_solo, f"OutfitFront_{oid}", ab_id, sm_id, face_bind_path, ids, x=ox, y=oy, w=ow, h=oh, scale=osc, flip_x=-1.0)
        ovid = _add_enum_value(root, "OutfitKind", oid, olbl, ids, find_by_name)
        oanim = _make_solo_anim(
            candidate_ab,
            f"outfit_{oid}",
            [
                (outfit_solo.get("id"), ond.get("id")),  # type: ignore[list-item]
                (flap_solo.get("id"), flap_none.get("id")),  # type: ignore[list-item]
                (tails_solo.get("id"), tails_none.get("id")),  # type: ignore[list-item]
            ],
            ids,
        )
        # Keep arms & lapel offset at clean tailored baseline (tuck pork_barrel lapel onto front barrel stave)
        add_double_track(oanim, r_arm_off.get("id"), 13, [(0, 66.0, "hold", None)], ids)
        add_double_track(oanim, r_arm_off.get("id"), 14, [(0, -92.0, "hold", None)], ids)
        add_double_track(oanim, l_arm_off.get("id"), 13, [(0, -60.0, "hold", None)], ids)
        add_double_track(oanim, l_arm_off.get("id"), 14, [(0, -96.0, "hold", None)], ids)
        lap_x, lap_y = (26.0, -24.0) if oid == "pork_barrel" else (38.0, -32.0)
        add_double_track(oanim, lap_off.get("id"), 13, [(0, lap_x, "hold", None)], ids)
        add_double_track(oanim, lap_off.get("id"), 14, [(0, lap_y, "hold", None)], ids)
        _wire_slot_state(outfit_layer, oanim.get("id"), prop_path("outfit"), ovid, ids, make_transition, make_vm_cond, x=760 + idx_o * 170, y=140)  # type: ignore[arg-type]

        # Add matching OutfitHarmonizeLayer state for the promoted outfit!
        hanim = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": f"outfit_harm_{oid}", "id": ids.next()})
        for sc_id in all_arm_harm_sc_ids:
            ko = ET.SubElement(hanim, "KeyedObject", {"objectId": sc_id, "id": ids.next()})
            kp = ET.SubElement(ko, "KeyedProperty", {"propertyKey": "37", "id": ids.next()})
            ET.SubElement(kp, "KeyFrameColor", {"value": slv_col, "frame": "0", "interpolationType": "hold", "id": ids.next()})
        hst = ET.SubElement(harm_layer, "AnimationState", {"x": str(200 + idx_o * 190), "y": "140", "animationId": hanim.get("id"), "id": ids.next()})
        tr_h = make_transition(harm_any, hst.get("id"), ids, duration=0)  # type: ignore[arg-type]
        make_vm_cond(tr_h, prop_path("outfit"), ids, enum_val_id=ovid)

    # -------------------------------------------------------------------------
    # 5. Promote Nose (`pinocchio_nose`), 2 Glasses (`chain_monocle`, `hypno_specs`),
    #    & Lapel (`flip_flop_pinwheel`)
    # -------------------------------------------------------------------------
    nose_solo = find_by_name(candidate_ab, "Solo", "V8NoseSolo")
    nose_layer = find_by_name(sm, "StateMachineLayer", "NoseLayer")
    n_pin = _mount_subrig_node(nose_solo, "V8Nose_pinocchio_nose", *w2b["PinocchioNoseProto"], face_bind_path, ids, x=-34.0, y=6.0, w=300, h=180, scale=0.82, flip_x=1.0)
    nvid = _add_enum_value(root, "NoseKind", "pinocchio_nose", "Pinocchio Lie-Meter", ids, find_by_name)
    nanim = _make_solo_anim(candidate_ab, "v8_nose_pinocchio_nose", [(nose_solo.get("id"), n_pin.get("id"))], ids)  # type: ignore[list-item]
    _wire_slot_state(nose_layer, nanim.get("id"), prop_path("nose"), nvid, ids, make_transition, make_vm_cond, x=1120, y=140)  # type: ignore[arg-type]

    # Route `pinocchio_nose` cleanly to neutral/still in NoseLifeLayer & V10MuzzleDepthLayer
    # (PinocchioNoseProto drives its own telescoping sub-rig without base offset interference).
    def _find_state_for_anim(layer: ET.Element, anim_name: str) -> ET.Element:
        anim_id = find_by_name(candidate_ab, "LinearAnimation", anim_name).get("id")
        st = next((s for s in layer.findall("AnimationState") if s.get("animationId") == anim_id), None)
        assert st is not None, f"Missing AnimationState for '{anim_name}' in {layer.get('name')}"
        return st

    nl_layer = find_by_name(sm, "StateMachineLayer", "NoseLifeLayer")
    nl_any = nl_layer.find("AnyState")
    assert nl_any is not None
    tr_nl_pin = make_transition(nl_any, _find_state_for_anim(nl_layer, "v8_noselife_still").get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_nl_pin, prop_path("nose"), ids, enum_val_id=nvid)

    mz_layer = find_by_name(sm, "StateMachineLayer", "V10MuzzleDepthLayer")
    mz_any = mz_layer.find("AnyState")
    assert mz_any is not None
    tr_mz_pin = make_transition(mz_any, _find_state_for_anim(mz_layer, "v10_muzzle_neutral").get("id"), ids, duration=0)  # type: ignore[arg-type]
    make_vm_cond(tr_mz_pin, prop_path("nose"), ids, enum_val_id=nvid)

    gl_solo = find_by_name(candidate_ab, "Solo", "GlassesSolo")
    gl_layer = find_by_name(sm, "StateMachineLayer", "GlassesLayer")
    for idx_g, (gid, glbl, (ab_id, sm_id), (gx, gy, grot, gw, gh, gsc)) in enumerate((
        ("chain_monocle", "Pop-Off Chain Monocle", w2b["ChainMonocleProto"], (23.0, 8.0, 0.0, 240, 240, 0.62)),
        ("hypno_specs", "Hypno-Swirl Campaign Specs", w2b["HypnoSpecsProto"], (4.5, -8.0, -0.15, 260, 180, 0.68)),
    )):
        gnd = _mount_subrig_node(gl_solo, f"Glasses_{gid}", ab_id, sm_id, face_bind_path, ids, x=gx, y=gy, w=gw, h=gh, scale=gsc, flip_x=1.0)
        if abs(grot) > 1e-4:
            gnd.set("rotation", f"{grot:.3f}")
        gvid = _add_enum_value(root, "GlassesKind", gid, glbl, ids, find_by_name)
        ganim = _make_solo_anim(candidate_ab, f"glasses_{gid}", [(gl_solo.get("id"), gnd.get("id"))], ids)  # type: ignore[list-item]
        _wire_slot_state(gl_layer, ganim.get("id"), prop_path("glasses"), gvid, ids, make_transition, make_vm_cond, x=900 + idx_g * 170, y=140)  # type: ignore[arg-type]

    lap_solo = find_by_name(candidate_ab, "Solo", "LapelSolo")
    lap_layer = find_by_name(sm, "StateMachineLayer", "LapelLayer")
    lnd = _mount_subrig_node(lap_solo, "Lapel_flip_flop_pinwheel", *w2b["FlipFlopPinwheelProto"], face_bind_path, ids, x=2.0, y=2.0, w=220, h=240, scale=0.52, flip_x=-1.0)
    lvid = _add_enum_value(root, "LapelKind", "flip_flop_pinwheel", "Spinning YES/NO Pinwheel", ids, find_by_name)
    lanim = _make_solo_anim(candidate_ab, "lapel_flip_flop_pinwheel", [(lap_solo.get("id"), lnd.get("id"))], ids)  # type: ignore[list-item]
    _wire_slot_state(lap_layer, lanim.get("id"), prop_path("lapel"), lvid, ids, make_transition, make_vm_cond, x=1060, y=140)  # type: ignore[arg-type]

    # 5b. Counter-flip readable Wave 2B typography (`PORK`, `VOTE FOR ME!`, `YES/NO`, `?`) across BOTH debate seats
    #     by wiring into `V10RansomUnmirrorLayer` (`v10_rfx_unmirror_off` when mirrored=false -> +scale;
    #     `v10_rfx_unmirror_on` when mirrored=true -> -scale, canceling MirrorRoot's scaleX=-1)!
    unmir_off = find_by_name(candidate_ab, "LinearAnimation", "v10_rfx_unmirror_off")
    unmir_on = find_by_name(candidate_ab, "LinearAnimation", "v10_rfx_unmirror_on")
    for text_node_name, base_scale in (
        ("OutfitFront_pork_barrel", 0.92),
        ("OutfitFront_sandwich_board", 0.92),
        ("Lapel_flip_flop_pinwheel", 0.52),
        ("Hat_ransom_bowler", 0.84),
    ):
        t_nd = find_by_name(candidate_ab, "Node", text_node_name)
        t_nid = t_nd.get("id")
        assert t_nid
        add_double_track(unmir_off, t_nid, 16, [(0, base_scale, "hold", None)], ids)
        add_double_track(unmir_on, t_nid, 16, [(0, -base_scale, "hold", None)], ids)

    # -------------------------------------------------------------------------
    # 6. Promote 3 Locomotion Legs (`penny_farthing_legs`, `pogo_spring_legs`, `circus_stilts`)
    # -------------------------------------------------------------------------
    r_leg_rig = find_by_name(breath_root, "Node", "RightLegRig")
    l_leg_rig = find_by_name(breath_root, "Node", "LeftLegRig")
    pelvis_solo = find_by_name(candidate_ab, "Solo", "OutfitPelvisSolo")
    legs_layer = find_by_name(sm, "StateMachineLayer", "LegsLayer")
    pelvis_mc = find_by_name(pelvis_solo, "Node", "OutfitPelvis_morning_coat")

    # Mount all 3 Wave 2C locomotion sub-rigs inside a Solo so inactive sub-rigs NEVER tick!
    loco_none_id = ids.next()
    loco_solo_id = ids.next()
    loco_grp = ET.Element("Solo", {"activeComponentId": loco_none_id, "name": "W2CLocomotionGroup", "id": loco_solo_id})
    ET.SubElement(loco_grp, "Node", {"name": "W2C_LocoNone", "id": loco_none_id})
    breath_root.insert(1, loco_grp)
    loco_nodes = {
        "penny_farthing_legs": _mount_subrig_node(loco_grp, "W2C_PennyFarthing", *w2c_loco["PennyFarthingProto"], face_bind_path, ids, x=2.0, y=-140.0, w=280, h=360, scale=1.18, flip_x=-1.0, opacity="1.0"),
        "pogo_spring_legs": _mount_subrig_node(loco_grp, "W2C_PogoSpring", *w2c_loco["PogoSpringProto"], face_bind_path, ids, x=0.0, y=-144.0, w=220, h=360, scale=0.96, flip_x=-1.0, opacity="1.0"),
        "circus_stilts": _mount_subrig_node(loco_grp, "W2C_CircusStilts", *w2c_loco["CircusStiltsProto"], face_bind_path, ids, x=0.0, y=-148.0, w=240, h=360, scale=0.94, flip_x=-1.0, opacity="1.0"),
    }
    loco_val_ids: dict[str, str] = {}
    for idx_l, (lid, llbl) in enumerate((
        ("penny_farthing_legs", "Penny-Farthing Unicycle"),
        ("pogo_spring_legs", "Vaudeville Pogo-Spring"),
        ("circus_stilts", "Circus Stilts"),
    )):
        lvid_i = _add_enum_value(root, "LegsKind", lid, llbl, ids, find_by_name)
        loco_val_ids[lid] = lvid_i
        lan_i = _make_solo_anim(
            candidate_ab,
            f"legs_{lid}",
            [
                (pelvis_solo.get("id"), pelvis_mc.get("id")),  # type: ignore[list-item]
            ],
            ids,
        )
        _wire_slot_state(legs_layer, lan_i.get("id"), prop_path("legs"), lvid_i, ids, make_transition, make_vm_cond, x=760 + idx_l * 170, y=140)  # type: ignore[arg-type]

    # Disjoint V12LocomotionLayer switching W2CLocomotionGroup Solo & hiding RightLegRig/LeftLegRig!
    ll = ET.SubElement(sm, "StateMachineLayer", {"name": "V12LocomotionLayer", "id": ids.next()})
    l_en = ET.SubElement(ll, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    l_any = ET.SubElement(ll, "AnyState", {"x": "0", "y": "-140", "id": ids.next()})
    ET.SubElement(ll, "ExitState", {"x": "820", "y": "-140", "id": ids.next()})

    def make_loco_anim(name: str, active_key: str | None) -> ET.Element:
        a = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": name, "id": ids.next()})
        leg_op = 0.0 if active_key is not None else 1.0
        add_double_track(a, r_leg_rig.get("id"), 18, [(0, leg_op, "hold", None)], ids)
        add_double_track(a, l_leg_rig.get("id"), 18, [(0, leg_op, "hold", None)], ids)
        active_id = loco_nodes[active_key].get("id") if active_key is not None else loco_none_id
        ko_s = ET.SubElement(a, "KeyedObject", {"objectId": loco_solo_id, "id": ids.next()})
        kp_s = ET.SubElement(ko_s, "KeyedProperty", {"propertyKey": "296", "id": ids.next()})
        ET.SubElement(kp_s, "KeyFrameId", {"frame": "0", "value": active_id, "interpolationType": "hold", "id": ids.next()})  # type: ignore[arg-type]
        return a

    a_loco_std = make_loco_anim("v12_loco_standard", None)
    st_std = ET.SubElement(ll, "AnimationState", {"x": "180", "y": "0", "animationId": a_loco_std.get("id"), "id": ids.next()})
    make_transition(l_en, st_std.get("id"), ids, duration=0)

    loco_state_ids: dict[str, str] = {}
    for idx_l, k in enumerate(("penny_farthing_legs", "pogo_spring_legs", "circus_stilts")):
        al = make_loco_anim(f"v12_loco_{k}", k)
        stl = ET.SubElement(ll, "AnimationState", {"x": str(380 + idx_l * 170), "y": "0", "animationId": al.get("id"), "id": ids.next()})
        loco_state_ids[k] = stl.get("id")  # type: ignore[assignment]

    legs_enum = find_by_name(root, "DataEnumCustom", "LegsKind")
    for lv in legs_enum.findall("DataEnumValue"):
        key = lv.get("key", "")
        tgt = loco_state_ids.get(key, st_std.get("id"))
        tr = make_transition(l_any, tgt, ids, duration=0)
        make_vm_cond(tr, prop_path("legs"), ids, enum_val_id=lv.get("id"))

    # -------------------------------------------------------------------------
    # 7. Author & Wire 4 New Unhinged 15-Bone Emotes Into PoseLayer
    # -------------------------------------------------------------------------
    pose_layer = find_by_name(sm, "StateMachineLayer", "PoseLayer")
    pose_path = prop_path("pose")
    slot_meta = {
        "celebration": ("CelebrationKind", "celebration", "celeb_hat_flourish"),
        "reaction": ("ReactionKind", "reaction", "react_monocle_pop"),
        "dance": ("DanceKind", "dance", "dance_speakeasy_shimmy"),
    }

    for em in NEW_UNHINGED_EMOTES:
        enum_nm, vm_prop_nm, tmpl_anim_nm = slot_meta[em["slot"]]
        ev_id = _add_enum_value(root, enum_nm, em["id"], em["label"], ids, find_by_name)
        tmpl = find_by_name(candidate_ab, "LinearAnimation", tmpl_anim_nm)
        new_anim = clone_with_fresh_ids(tmpl, ids)
        new_anim.set("name", em["animName"])
        new_anim_id = new_anim.get("id")
        assert new_anim_id
        rewrite_anim_tracks(new_anim, candidate_ab, int(em["duration"]), em["tracks"], ids, mouth_chatter=em["mouth"])
        candidate_ab.append(new_anim)

        emote_path = prop_path(vm_prop_nm)
        target_pose_val = pose_value_ids[em["pose"]]

        new_st_id = ids.next()
        ET.SubElement(
            pose_layer,
            "AnimationState",
            {"x": str(em["stateX"]), "y": str(em["stateY"]), "animationId": new_anim_id, "id": new_st_id},
        )
        pose_any = pose_layer.find("AnyState")
        assert pose_any is not None
        dur = 95 if em["slot"] == "reaction" else 165
        t_to = make_transition(pose_any, new_st_id, ids, duration=dur)
        make_vm_cond(t_to, pose_path, ids, enum_val_id=target_pose_val)
        make_vm_cond(t_to, emote_path, ids, enum_val_id=ev_id)

        # Hide celebration props (cane & gavel) cleanly when switching to `champagne_pop`!
        if em["id"] == "champagne_pop":
            for layer_nm, hide_anim, show_anims in (
                ("VaudevilleCaneLayer", "cane_hidden", ("cane_shown", "cane_rm_static")),
                ("CampaignGavelLayer", "gavel_hidden", ("gavel_shown", "gavel_rm_static")),
            ):
                prop_layer = find_by_name(sm, "StateMachineLayer", layer_nm)
                hide_st_id = _find_state_for_anim(prop_layer, hide_anim).get("id")
                assert hide_st_id
                for show_anim in show_anims:
                    tr_hide = make_transition(_find_state_for_anim(prop_layer, show_anim), hide_st_id, ids, duration=0)
                    make_vm_cond(tr_hide, emote_path, ids, enum_val_id=ev_id)

#!/usr/bin/env python3
"""v10 Wave 2B — Cross-Species Muzzle-Depth Calibration (Shipping) & Hybrid 1920s Gouache + Vector
Wave 2B Cosmetics (Preview-Gated Behind `--include-wave2-protos`).

1. Shipping (`apply_v10_muzzle_depth_calibration`, always active, < 4 KB, zero extra artboards):
   - Adds `V10MuzzleDepthLayer` calibrating tricky cross-species nose + mouth mixes:
       * `elephant_trunk` + `cigar_smirk` (shifts cigar & O-smoke rings cleanly below/front of trunk)
       * `gramophone_horn` + `cigar_smirk` (shifts cigar cleanly under brass horn neck)
       * `bear_snout` / `boar_snout` / `equine_nostrils` + `donkey_buck` (lowers buck teeth below snout)
       * `human_bulbous` / `octopus_snub` + `boar_tusks` (calibrates nose-to-tusk vertical separation)
       * `vulture_beak` + `cigar_smirk` (tucks a dedicated smoking cigar + rising O-rings cleanly into
         the corner of the hinged vulture beak while keeping standalone teeth hidden — zero double mouth!)
2. Preview-only (`apply_v10_wave2b_hybrid_protos`, strictly gated behind `--include-wave2-protos`):
   - Embeds the 7 Option A hand-inked 1920s gouache WebP cutouts (`assets/wave2b/w2b_*.webp`, <= 18 KB each)
     angled to the 3/4 skull/torso plane, paired with Rive vector animated gag overlays inside 7
     `isComponent="true"` nested sub-rigs (`LooneyFaceVM` bound, `0.0000%` Reduce Motion), AND mounts
     them on Candidate's real anatomical sockets via preview-only `w2bPreview` enum for live on-character
     Broadsheet stage evaluation.
"""

from __future__ import annotations

import math
import xml.etree.ElementTree as ET
from pathlib import Path

from compile_v10_living_marionette import _make_component_artboard, _wire_fx_sm
from subrigs import (
    build_wave2c_hat_protos,
    build_wave2c_locomotion_protos,
    build_wave2c_outfit_protos,
)
from compile_vector_face_v9 import (
    make_brass_brad,
    make_ellipse_shape,
    make_poly_shape,
    make_rect_shape,
)
from compile_v10_wave2_collage import (
    BRASS,
    BRASS_DARK,
    BRASS_HI,
    EMERALD,
    INK,
    INK_SOFT,
    NEWSPRINT_A,
    NEWSPRINT_B,
    NEWSPRINT_C,
    NEWSPRINT_D,
    PAPER_CREAM,
    PAPER_RIM,
    PRUSSIAN,
    SCRAP_EDGE,
    SHADOW_CAST,
    VERMILION,
    WOOD_DARK,
    WOOD_HI,
    WOOD_MID,
    _draw_mini_word,
    _draw_woodblock_glyph,
    _jagged_rect_pts,
    _reverse_visual_children,
    _spiral_points,
)

ASSETS_W2B_DIR = Path(__file__).resolve().parent / "assets" / "wave2b"

W2B_IMAGE_SPECS: list[tuple[str, str]] = [
    ("w2b_ransom_bowler", "wave2b/w2b_ransom_bowler.webp"),
    ("w2b_sandwich_board", "wave2b/w2b_sandwich_board.webp"),
    ("w2b_pork_barrel", "wave2b/w2b_pork_barrel.webp"),
    ("w2b_pinocchio_nose", "wave2b/w2b_pinocchio_nose.webp"),
    ("w2b_chain_monocle", "wave2b/w2b_chain_monocle.webp"),
    ("w2b_hypno_specs", "wave2b/w2b_hypno_specs.webp"),
    ("w2b_flipflop_rosette", "wave2b/w2b_flipflop_rosette.webp"),
]

W2B_PREVIEW_NAMES = (
    "none",
    "ransom_bowler",
    "sandwich_board",
    "pork_barrel",
    "pinocchio_nose",
    "chain_monocle",
    "hypno_specs",
    "flipflop_pinwheel",
    "penny_farthing",
    "pogo_spring",
    "circus_stilts",
    "boxing_arm",
    "cuckoo_stovepipe",
    "marionette_crossbar",
    "bank_vault",
)

W2C_ASSET_NAMES = {
    "w2c_penny_farthing",
    "w2c_pogo_spring",
    "w2c_circus_stilts",
    "w2c_boxing_glove",
    "w2c_cuckoo_stovepipe",
    "w2c_marionette_crossbar",
    "w2c_bank_vault_chest",
}

W2C_ARTBOARD_NAMES = {
    "PennyFarthingProto",
    "PennyFarthingProtoComponent",
    "PogoSpringProto",
    "PogoSpringProtoComponent",
    "CircusStiltsProto",
    "CircusStiltsProtoComponent",
    "AccordionBoxingArmProto",
    "AccordionBoxingArmProtoComponent",
    "BankVaultChestProto",
    "BankVaultChestProtoComponent",
    "CuckooStovepipeProto",
    "CuckooStovepipeProtoComponent",
    "MarionetteCrossbarProto",
    "MarionetteCrossbarProtoComponent",
}

W2B_MOUNT_NODES = {
    "V10BeakCigar",
    "W2BPreview_Hat",
    "W2BPreview_Outfit",
    "W2BPreview_Nose",
    "W2BPreview_Glasses",
    "W2BPreview_Lapel",
    "W2CPreview_Cuckoo",
    "W2CPreview_Crossbar",
    "W2CPreview_BoxingArm",
    "W2CPreview_Locomotion",
}


def strip_v10_wave2b_blocks(root: ET.Element, candidate_ab: ET.Element, cand_vm: ET.Element, cand_inst: ET.Element, find_parent) -> None:
    """Cleanly strips all Wave 2B shipping & preview blocks for 100% byte-identical double-compile."""
    # Unwrap V10MuzzleMouthOffset / V10CigarMuzzleOffset if present
    for wrapper_nm in ("V10MuzzleMouthOffset", "V10CigarMuzzleOffset"):
        wrappers = [el for el in candidate_ab.iter("Node") if el.get("name") == wrapper_nm]
        for wr in wrappers:
            parent = find_parent(candidate_ab, wr)
            idx = list(parent).index(wr)
            children = list(wr)
            parent.remove(wr)
            for off, ch in enumerate(children):
                parent.insert(idx + off, ch)

    for nd in [el for el in candidate_ab.iter("Node") if el.get("name", "") in W2B_MOUNT_NODES]:
        find_parent(candidate_ab, nd).remove(nd)

    w2b_asset_names = {nm for nm, _ in W2B_IMAGE_SPECS} | W2C_ASSET_NAMES
    for ch in list(root):
        if ch.tag == "ImageAsset" and ch.get("name", "") in w2b_asset_names:
            root.remove(ch)
        elif ch.tag in ("Artboard", "ComponentAsset") and ch.get("name", "") in W2C_ARTBOARD_NAMES:
            root.remove(ch)
        elif ch.tag == "DataEnumCustom" and ch.get("name") == "W2BPreviewKind":
            root.remove(ch)
    for ch in list(cand_vm):
        if ch.get("name") == "w2bPreview":
            cand_vm.remove(ch)
    for ch in list(cand_inst):
        if ch.get("name") == "w2bPreview":
            cand_inst.remove(ch)


# =============================================================================
# 1. SHIPPING CROSS-SPECIES MUZZLE-DEPTH CALIBRATION (`V10MuzzleDepthLayer`)
# =============================================================================

def apply_v10_muzzle_depth_calibration(
    *,
    root: ET.Element,
    candidate_ab: ET.Element,
    cand_vm: ET.Element,
    cand_vm_id: str,
    cand_rm_prop: str,
    ids,
    find_by_name,
    make_transition,
    make_vm_cond,
    add_double_track,
) -> None:
    """Calibrates cross-species nose + mouth Z-order and offsets cleanly on shipping `candidate.riv`."""
    sm = candidate_ab.find("StateMachine")
    assert sm is not None

    nose_prop = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", "nose")
    mouth_prop = find_by_name(cand_vm, "ViewModelPropertyEnumCustom", "mouth")
    nose_prop_id = nose_prop.get("id")
    mouth_prop_id = mouth_prop.get("id")
    nose_enum_id = nose_prop.get("enumId")
    mouth_enum_id = mouth_prop.get("enumId")
    assert nose_prop_id and mouth_prop_id and nose_enum_id and mouth_enum_id

    def enum_map(enum_id: str) -> dict[str, str]:
        de = next(el for el in root if el.tag == "DataEnumCustom" and el.get("id") == enum_id)
        return {v.get("key"): v.get("id") for v in de.findall("DataEnumValue") if v.get("key") and v.get("id")}  # type: ignore[misc]

    nose_val_ids = enum_map(nose_enum_id)
    mouth_val_ids = enum_map(mouth_enum_id)

    # 1a. Wrap V8MouthClearance inside V10MuzzleMouthOffset
    mouth_off = find_by_name(candidate_ab, "Node", "MouthSpeciesOffset")
    mouth_clr = find_by_name(mouth_off, "Node", "V8MouthClearance")
    m_idx = list(mouth_off).index(mouth_clr)
    mouth_off.remove(mouth_clr)
    muzzle_mouth = ET.Element("Node", {"x": "0.0", "y": "0.0", "scaleX": "1.0", "scaleY": "1.0", "name": "V10MuzzleMouthOffset", "id": ids.next()})
    muzzle_mouth.append(mouth_clr)
    mouth_off.insert(m_idx, muzzle_mouth)
    mm_id = muzzle_mouth.get("id")
    assert mm_id

    # 1b. Wrap V9CigarPivot + V9Smoke_0/1/2 inside V10CigarMuzzleOffset (in V9MouthBody_cigar_smirk)
    cigar_body = find_by_name(candidate_ab, "Node", "V9MouthBody_cigar_smirk")
    cigar_wrap = ET.Element("Node", {"x": "0.0", "y": "0.0", "rotation": "0.0", "name": "V10CigarMuzzleOffset", "id": ids.next()})
    cigar_kids = [ch for ch in list(cigar_body) if ch.get("name", "") in ("V9Smoke_0", "V9Smoke_1", "V9Smoke_2", "V9CigarPivot")]
    ins_c = list(cigar_body).index(cigar_kids[0])
    for ck in cigar_kids:
        cigar_body.remove(ck)
        cigar_wrap.append(ck)
    cigar_body.insert(ins_c, cigar_wrap)
    cm_id = cigar_wrap.get("id")
    assert cm_id

    # 1c. Mount dedicated beak-tucked smoking cigar (`V10BeakCigar`) onto `V8Nose_vulture_beak`
    #     (front of beak corner) so `vulture_beak + cigar_smirk` puffs boldly out the side of the beak!
    beak_root = find_by_name(candidate_ab, "Node", "V8Nose_vulture_beak")
    beak_cigar = ET.Element("Node", {"x": "-34.0", "y": "20.0", "rotation": "0.22", "opacity": "0.0", "name": "V10BeakCigar", "id": ids.next()})
    bc_id = beak_cigar.get("id")
    assert bc_id
    bc_smoke_ids: list[str] = []
    for idx_s, (sx, sy, sr) in enumerate(((-44.0, -14.0, 6.2), (-52.0, -32.0, 8.8), (-44.0, -52.0, 10.6))):
        smk = ET.SubElement(beak_cigar, "Node", {"x": f"{sx:.1f}", "y": f"{sy:.1f}", "scaleX": "0.86", "scaleY": "0.86", "opacity": "0.85", "name": f"V10BeakSmoke_{idx_s}", "id": ids.next()})
        bc_smoke_ids.append(smk.get("id"))  # type: ignore[arg-type]
        make_ellipse_shape(smk, f"BSMRingRim_{idx_s}", sr * 2.1, sr * 1.45, ids, fill=None, stroke=PAPER_RIM, stroke_w=4.2)
        make_ellipse_shape(smk, f"BSMRingInk_{idx_s}", sr * 2.1, sr * 1.45, ids, fill=None, stroke=INK_SOFT, stroke_w=1.8)
    # Lit 1920s cigar body tucked cleanly into the beak corner (FRONT -> BACK order)
    make_ellipse_shape(beak_cigar, "BCigEmber", 5.8, 9.2, ids, x=-36.0, y=0.0, fill="FFE35A2D", stroke=INK, stroke_w=1.5)
    make_rect_shape(beak_cigar, "BCigAsh", 6.8, 10.0, ids, x=-31.5, y=0.0, radius=1.8, fill="FFDCD2C0", stroke=INK, stroke_w=1.5)
    make_rect_shape(beak_cigar, "BCigBandGold", 5.0, 11.2, ids, x=-13.0, y=0.0, fill=BRASS_HI, stroke=INK, stroke_w=1.2)
    make_rect_shape(beak_cigar, "BCigBandRed", 8.0, 10.8, ids, x=-13.0, y=0.0, fill=VERMILION, stroke=INK, stroke_w=1.4)
    make_poly_shape(beak_cigar, "BCigLeaf", [(6.0, -4.4), (-29.0, -5.6), (-29.0, 5.6), (6.0, 4.4)], ids, corner_radius=2.0, fill="FF6C4228", stroke=INK, stroke_w=1.9)
    make_poly_shape(beak_cigar, "BCigRim", [(8.0, -6.2), (-38.5, -7.4), (-38.5, 7.4), (8.0, 6.2)], ids, corner_radius=2.2, fill=PAPER_RIM, stroke=None)
    # Insert right after BeakHingePin (index 1) so cigar draws cleanly IN FRONT of the upper & lower beak!
    beak_root.insert(1, beak_cigar)

    # 1d. Build V10MuzzleDepthLayer animations & conditions
    def make_m_anim(name: str, mx: float, my: float, cx: float, cy: float, crot: float, bc_op: float, anim_smoke: bool = False) -> ET.Element:
        dur = 96 if anim_smoke else 6
        loop = "loop" if anim_smoke else "oneShot"
        a = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": str(dur), "loopValue": loop, "name": name, "id": ids.next()})
        add_double_track(a, mm_id, 13, [(0, mx, "hold", None)], ids)
        add_double_track(a, mm_id, 14, [(0, my, "hold", None)], ids)
        add_double_track(a, cm_id, 13, [(0, cx, "hold", None)], ids)
        add_double_track(a, cm_id, 14, [(0, cy, "hold", None)], ids)
        add_double_track(a, cm_id, 15, [(0, crot, "hold", None)], ids)
        add_double_track(a, bc_id, 18, [(0, bc_op, "hold", None)], ids)
        if anim_smoke:
            for idx_s, sid in enumerate(bc_smoke_ids):
                by = -14.0 - idx_s * 18.0
                add_double_track(a, sid, 14, [(0, by, "cubic", (0.2, 0, 0.4, 1)), (48, by - 14.0, "cubic", (0.2, 0, 0.4, 1)), (96, by, "linear", None)], ids)
                add_double_track(a, sid, 18, [(0, 0.72, "linear", None), (48, 0.96, "linear", None), (96, 0.72, "linear", None)], ids)
        else:
            for idx_s, sid in enumerate(bc_smoke_ids):
                by = -14.0 - idx_s * 18.0
                add_double_track(a, sid, 14, [(0, by, "hold", None)], ids)
                add_double_track(a, sid, 18, [(0, 0.85, "hold", None)], ids)
        return a

    a_neut = make_m_anim("v10_muzzle_neutral", 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
    a_trunk = make_m_anim("v10_muzzle_trunk", 4.0, 5.5, -20.0, 14.0, 0.20, 0.0)
    a_horn = make_m_anim("v10_muzzle_horn", 5.0, 6.0, -18.0, 16.0, 0.24, 0.0)
    a_snbk = make_m_anim("v10_muzzle_snout_buck", -1.5, 7.0, 0.0, 0.0, 0.0, 0.0)
    a_blbt = make_m_anim("v10_muzzle_bulbous_tusks", 0.0, 2.5, 0.0, 0.0, 0.0, 0.0)
    a_snbt = make_m_anim("v10_muzzle_snub_tusks", -2.5, -3.5, 0.0, 0.0, 0.0, 0.0)
    a_bkcg = make_m_anim("v10_muzzle_beak_cigar", 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, anim_smoke=True)
    a_bkrm = make_m_anim("v10_muzzle_beak_cigar_rm", 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, anim_smoke=False)

    ml = ET.SubElement(sm, "StateMachineLayer", {"name": "V10MuzzleDepthLayer", "id": ids.next()})
    m_entry = ET.SubElement(ml, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    m_any = ET.SubElement(ml, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(ml, "ExitState", {"x": "1000", "y": "-180", "id": ids.next()})

    st_neut = ET.SubElement(ml, "AnimationState", {"x": "160", "y": "0", "animationId": a_neut.get("id"), "id": ids.next()})
    st_trunk = ET.SubElement(ml, "AnimationState", {"x": "340", "y": "0", "animationId": a_trunk.get("id"), "id": ids.next()})
    st_horn = ET.SubElement(ml, "AnimationState", {"x": "520", "y": "0", "animationId": a_horn.get("id"), "id": ids.next()})
    st_snbk = ET.SubElement(ml, "AnimationState", {"x": "700", "y": "0", "animationId": a_snbk.get("id"), "id": ids.next()})
    st_blbt = ET.SubElement(ml, "AnimationState", {"x": "160", "y": "160", "animationId": a_blbt.get("id"), "id": ids.next()})
    st_snbt = ET.SubElement(ml, "AnimationState", {"x": "340", "y": "160", "animationId": a_snbt.get("id"), "id": ids.next()})
    st_bkcg = ET.SubElement(ml, "AnimationState", {"x": "520", "y": "160", "animationId": a_bkcg.get("id"), "id": ids.next()})
    st_bkrm = ET.SubElement(ml, "AnimationState", {"x": "700", "y": "160", "animationId": a_bkrm.get("id"), "id": ids.next()})
    make_transition(m_entry, st_neut.get("id"), ids, duration=0)

    # Specific calibrated transitions FIRST, neutral fallback transitions covering all remaining nose/mouth pairs!
    def add_pair_tr(target_st, n_key: str, m_key: str | None = None, rm_val: bool | None = None) -> None:
        tr = make_transition(m_any, target_st.get("id"), ids, duration=0)
        make_vm_cond(tr, f"{cand_vm_id}-{nose_prop_id}", ids, enum_val_id=nose_val_ids[n_key])
        if m_key is not None:
            make_vm_cond(tr, f"{cand_vm_id}-{mouth_prop_id}", ids, enum_val_id=mouth_val_ids[m_key])
        if rm_val is not None:
            make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=rm_val)

    add_pair_tr(st_trunk, "elephant_trunk")
    add_pair_tr(st_horn, "gramophone_horn")
    for sn in ("bear_snout", "boar_snout", "equine_nostrils"):
        add_pair_tr(st_snbk, sn, "donkey_buck")
    add_pair_tr(st_blbt, "human_bulbous", "boar_tusks")
    add_pair_tr(st_snbt, "octopus_snub", "boar_tusks")
    add_pair_tr(st_bkcg, "vulture_beak", "cigar_smirk", rm_val=False)
    add_pair_tr(st_bkrm, "vulture_beak", "cigar_smirk", rm_val=True)

    # Clean neutral transitions for every non-special pair so swapping back ALWAYS resets cleanly to (0, 0)!
    special_pairs = {
        ("bear_snout", "donkey_buck"),
        ("boar_snout", "donkey_buck"),
        ("equine_nostrils", "donkey_buck"),
        ("human_bulbous", "boar_tusks"),
        ("octopus_snub", "boar_tusks"),
        ("vulture_beak", "cigar_smirk"),
    }
    for n_key in ("boar_snout", "bear_snout", "equine_nostrils", "human_bulbous", "octopus_snub", "vulture_beak"):
        for m_key in mouth_val_ids:
            if (n_key, m_key) not in special_pairs:
                add_pair_tr(st_neut, n_key, m_key)


# =============================================================================
# 2. HYBRID 1920s GOUACHE + VECTOR WAVE 2B COSMETICS (PREVIEW-GATED!)
# =============================================================================

def _make_image_asset(root: ET.Element, name: str, rel_path: str, ids) -> str:
    aid = ids.next()
    el = ET.Element("ImageAsset", {"file": f"assets/{rel_path}", "name": name, "id": aid})
    # Insert alongside existing ImageAssets near top of Backboard
    imgs = [i for i, c in enumerate(list(root)) if c.tag == "ImageAsset"]
    root.insert((imgs[-1] + 1) if imgs else 1, el)
    return aid


def _build_hybrid_ransom_bowler(root, fvm_id, finst_id, vm_props, pose_vals, img_id, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    """1. Hybrid Gouache Bowler + Bouncing Spring-Wire `?` Placard & Flying Ransom Slips."""
    ab, ab_id, sm_id, ctr = _make_component_artboard(root, "RansomBowlerProto", 300, 300, 1850, 320, fvm_id, finst_id, ids)

    # Animated flying ransom clippings (BACK -> FRONT order, reversed at end)
    slip_ids: list[str] = []
    for idx, (sx, sy, gl, col, rev) in enumerate((
        (-88.0, -56.0, "?", PAPER_RIM, True),
        (90.0, -62.0, "!", VERMILION, False),
        (-56.0, -86.0, "‽", BRASS_HI, True),
    )):
        sn = ET.SubElement(ctr, "Node", {"x": f"{sx:.1f}", "y": f"{sy:.1f}", "rotation": f"{(-0.28 + idx * 0.25):.2f}", "scaleX": "0.86", "scaleY": "0.86", "opacity": "0.0", "name": f"HBowlSlip_{idx}", "id": ids.next()})
        outer = _jagged_rect_pts(17.0, 20.0, seed=20 + idx)
        make_poly_shape(sn, f"HBS_Shd_{idx}", outer, ids, x=3.0, y=3.5, fill=SHADOW_CAST)
        make_poly_shape(sn, f"HBS_Rim_{idx}", [(px * 1.13, py * 1.13) for px, py in outer], ids, fill=PAPER_RIM, stroke=INK, stroke_w=2.0)
        make_poly_shape(sn, f"HBS_Pap_{idx}", outer, ids, fill=INK if rev else NEWSPRINT_A, stroke=INK, stroke_w=1.8)
        _draw_woodblock_glyph(sn, f"HBS_G_{idx}", gl, col, ids, scale=0.95)
        slip_ids.append(sn.get("id"))  # type: ignore[arg-type]

    # Hand-inked 1920s Gouache Cutout Bowler Hat (angled 3/4 left!)
    ET.SubElement(ctr, "Image", {"x": "0.0", "y": "24.0", "scaleX": "0.84", "scaleY": "0.84", "assetId": img_id, "name": "GouacheBowlerImg", "id": ids.next()})

    # Vector Animated Gag Overlay: Bouncing Brass Coil-Spring + Bold `?` Ransom Placard perched on top crown!
    spr_piv = ET.SubElement(ctr, "Node", {"x": "-2.0", "y": "-44.0", "rotation": "0.0", "scaleX": "1.0", "scaleY": "1.0", "name": "HBowlSpring", "id": ids.next()})
    spr_id = spr_piv.get("id")
    make_poly_shape(spr_piv, "HCoilShd", [(0, 2), (-10, -8), (11, -18), (-10, -28), (8, -38), (0, -46)], ids, closed=False, x=2.0, y=2.5, stroke=SHADOW_CAST, stroke_w=4.2)
    make_poly_shape(spr_piv, "HCoilInk", [(0, 2), (-10, -8), (11, -18), (-10, -28), (8, -38), (0, -46)], ids, closed=False, stroke=INK, stroke_w=5.0)
    make_poly_shape(spr_piv, "HCoilBrass", [(0, 2), (-10, -8), (11, -18), (-10, -28), (8, -38), (0, -46)], ids, closed=False, stroke=BRASS_HI, stroke_w=2.4)
    make_brass_brad(spr_piv, "HCoilBasePin", ids, diameter=8.4, x=0.0, y=2.0)

    qcard = ET.SubElement(spr_piv, "Node", {"x": "0.0", "y": "-68.0", "rotation": "-0.08", "name": "HBowlQCard", "id": ids.next()})
    q_outer = _jagged_rect_pts(22.0, 25.0, seed=4)
    make_poly_shape(qcard, "HQShd", q_outer, ids, x=3.5, y=4.0, fill=SHADOW_CAST)
    make_poly_shape(qcard, "HQRim", [(px * 1.13, py * 1.13) for px, py in q_outer], ids, fill=PAPER_RIM, stroke=INK, stroke_w=2.2)
    make_poly_shape(qcard, "HQPap", q_outer, ids, fill=NEWSPRINT_A, stroke=INK, stroke_w=2.0)
    _draw_woodblock_glyph(qcard, "HQGlyph", "?", VERMILION, ids, scale=1.24)
    make_brass_brad(qcard, "HQPin", ids, diameter=7.2, x=0.0, y=18.0)

    _reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "96", "loopValue": "loop", "name": "hbowl_idle", "id": ids.next()})
    add_double_track(a_idle, spr_id, 15, [(0, -0.05, "cubic", (0.2, 0, 0.4, 1)), (48, 0.06, "cubic", (0.2, 0, 0.4, 1)), (96, -0.05, "linear", None)], ids)
    add_double_track(a_idle, spr_id, 17, [(0, 1.0, "hold", None)], ids)
    for sid in slip_ids:
        add_double_track(a_idle, sid, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "36", "loopValue": "loop", "name": "hbowl_pop", "id": ids.next()})
    add_double_track(a_act, spr_id, 15, [(0, -0.26, "cubic", (0.05, 0, 0.15, 1)), (12, 0.28, "cubic", (0.05, 0, 0.15, 1)), (24, -0.18, "cubic", (0.05, 0, 0.15, 1)), (36, -0.26, "linear", None)], ids)
    add_double_track(a_act, spr_id, 17, [(0, 0.84, "cubic", (0.05, 0, 0.15, 1)), (10, 1.24, "hold", None), (22, 0.94, "cubic", (0.1, 0, 0.2, 1)), (36, 0.84, "linear", None)], ids)
    for idx, sid in enumerate(slip_ids):
        add_double_track(a_act, sid, 18, [(0, 0.0, "linear", None), (6, 1.0, "hold", None), (26, 0.94, "linear", None), (36, 0.0, "linear", None)], ids)
        base_y = -56.0 if idx == 0 else (-62.0 if idx == 1 else -86.0)
        add_double_track(a_act, sid, 14, [(0, base_y + 18.0, "cubic", (0.05, 0, 0.15, 1)), (14, base_y - 12.0, "hold", None), (36, base_y + 18.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "hbowl_rm", "id": ids.next()})
    add_double_track(a_rm, spr_id, 15, [(0, 0.08, "hold", None)], ids)
    add_double_track(a_rm, spr_id, 17, [(0, 1.0, "hold", None)], ids)
    for sid in slip_ids:
        add_double_track(a_rm, sid, 18, [(0, 0.0, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "RansomBowlerProtoSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "shocked", "deadlock", "victorious"),
        active_triggers=("convictionClash", "flipFlopWince", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


def _build_hybrid_sandwich_board(root, fvm_id, finst_id, vm_props, pose_vals, img_id, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    """2. Hybrid Gouache 'VOTE FOR ME!' Sandwich-Board + Hinged Popping '100%!' Broadsheet Flap."""
    ab, ab_id, sm_id, ctr = _make_component_artboard(root, "SandwichBoardProto", 300, 320, 2180, 320, fvm_id, finst_id, ids)

    board = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "0.0", "rotation": "0.0", "name": "HSandBoard", "id": ids.next()})
    bd_id = board.get("id")
    # Hand-inked weathered pine sandwich board ("VOTE FOR ME!")
    ET.SubElement(board, "Image", {"x": "0.0", "y": "0.0", "scaleX": "0.84", "scaleY": "0.84", "assetId": img_id, "name": "GouacheSandwichImg", "id": ids.next()})

    # Vector Animated Gag Overlay: Hinged brass-pinned `"100%!"` coupon flap swinging cleanly out bottom-right!
    flap = ET.SubElement(board, "Node", {"x": "14.0", "y": "70.0", "rotation": "0.14", "scaleX": "0.01", "scaleY": "0.01", "opacity": "0.0", "name": "HSandFlap", "id": ids.next()})
    fl_id = flap.get("id")
    f_pts = _jagged_rect_pts(44.0, 17.5, seed=11)
    make_poly_shape(flap, "HFlShd", f_pts, ids, x=3.0, y=4.0, fill=SHADOW_CAST)
    make_poly_shape(flap, "HFlRim", [(px * 1.09, py * 1.15) for px, py in f_pts], ids, fill=PAPER_RIM, stroke=INK, stroke_w=2.0)
    make_poly_shape(flap, "HFlPap", f_pts, ids, fill=BRASS_HI, stroke=INK, stroke_w=2.0)
    _draw_mini_word(flap, "HFlWord", "100%!", 0.0, 0.0, letter_w=9.2, letter_h=14.8, col=VERMILION, ids=ids, stroke_w=2.8)
    make_brass_brad(flap, "HFlPinL", ids, diameter=7.2, x=-34.0, y=0.0)
    make_brass_brad(flap, "HFlPinR", ids, diameter=7.2, x=34.0, y=0.0)

    _reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "96", "loopValue": "loop", "name": "hsand_idle", "id": ids.next()})
    add_double_track(a_idle, bd_id, 15, [(0, -0.025, "cubic", (0.2, 0, 0.4, 1)), (48, 0.025, "cubic", (0.2, 0, 0.4, 1)), (96, -0.025, "linear", None)], ids)
    add_double_track(a_idle, fl_id, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "42", "loopValue": "loop", "name": "hsand_clatter", "id": ids.next()})
    add_double_track(a_act, bd_id, 15, [(0, -0.07, "cubic", (0.06, 0, 0.16, 1)), (14, 0.07, "cubic", (0.06, 0, 0.16, 1)), (28, -0.05, "cubic", (0.06, 0, 0.16, 1)), (42, -0.07, "linear", None)], ids)
    add_double_track(a_act, fl_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_act, fl_id, 16, [(0, 0.4, "cubic", (0.05, 0, 0.15, 1)), (10, 1.08, "hold", None), (30, 1.0, "cubic", (0.1, 0, 0.2, 1)), (42, 0.4, "linear", None)], ids)
    add_double_track(a_act, fl_id, 17, [(0, 0.4, "cubic", (0.05, 0, 0.15, 1)), (10, 1.08, "hold", None), (30, 1.0, "cubic", (0.1, 0, 0.2, 1)), (42, 0.4, "linear", None)], ids)
    add_double_track(a_act, fl_id, 15, [(0, -0.10, "cubic", (0.06, 0, 0.16, 1)), (14, 0.09, "hold", None), (42, -0.10, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "hsand_rm", "id": ids.next()})
    add_double_track(a_rm, bd_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_rm, fl_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_rm, fl_id, 16, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_rm, fl_id, 17, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_rm, fl_id, 15, [(0, 0.06, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "SandwichBoardProtoSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "victorious", "smug", "dancing"),
        active_triggers=("pollSweepWin", "authenticMirror", "convictionClash"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


def _build_hybrid_pork_barrel(root, fvm_id, finst_id, vm_props, pose_vals, img_id, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    """3. Hybrid Gouache Tammany 'Barrel of Pork' + Bursting Cut-Paper Banknotes & Brass Coins."""
    ab, ab_id, sm_id, ctr = _make_component_artboard(root, "PorkBarrelProto", 300, 320, 2510, 320, fvm_id, finst_id, ids)

    barrel = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "4.0", "rotation": "0.0", "name": "HPorkBarrel", "id": ids.next()})
    br_id = barrel.get("id")

    # Vector Animated Gag Overlay: Bursting cut-paper greenback banknotes leaping cleanly clear of collar & suspenders!
    bill_ids: list[str] = []
    for idx, (bx, by, brot) in enumerate(((-58.0, -96.0, -0.38), (0.0, -110.0, 0.06), (58.0, -94.0, 0.40))):
        bn = ET.SubElement(barrel, "Node", {"x": f"{bx:.1f}", "y": f"{by:.1f}", "rotation": f"{brot:.2f}", "opacity": "0.0", "name": f"HBill_{idx}", "id": ids.next()})
        make_rect_shape(bn, f"HBShd_{idx}", 34, 21, ids, x=2.5, y=3.0, fill=SHADOW_CAST)
        make_rect_shape(bn, f"HBRim_{idx}", 36, 23, ids, fill=PAPER_RIM, stroke=INK, stroke_w=1.8)
        make_rect_shape(bn, f"HBBod_{idx}", 31, 18, ids, fill=EMERALD, stroke=INK, stroke_w=1.7)
        make_ellipse_shape(bn, f"HBOv_{idx}", 13, 12, ids, fill=PAPER_CREAM, stroke=INK, stroke_w=1.2)
        _draw_woodblock_glyph(bn, f"HBDol_{idx}", "$", INK, ids, scale=0.38)
        bill_ids.append(bn.get("id"))  # type: ignore[arg-type]

    # Hand-inked 1920s Gouache Oak Barrel ("PORK" + iron hoops + crimson suspenders)
    ET.SubElement(barrel, "Image", {"x": "0.0", "y": "6.0", "scaleX": "0.86", "scaleY": "0.86", "assetId": img_id, "name": "GouachePorkBarrelImg", "id": ids.next()})

    _reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "96", "loopValue": "loop", "name": "hpork_idle", "id": ids.next()})
    add_double_track(a_idle, br_id, 14, [(0, 4.0, "cubic", (0.2, 0, 0.4, 1)), (48, 0.5, "cubic", (0.2, 0, 0.4, 1)), (96, 4.0, "linear", None)], ids)
    for bid in bill_ids:
        add_double_track(a_idle, bid, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "36", "loopValue": "loop", "name": "hpork_burst", "id": ids.next()})
    add_double_track(a_act, br_id, 14, [(0, 8.0, "cubic", (0.06, 0, 0.16, 1)), (12, -2.0, "cubic", (0.06, 0, 0.16, 1)), (36, 8.0, "linear", None)], ids)
    for idx, bid in enumerate(bill_ids):
        ty = -96.0 if idx != 1 else -110.0
        add_double_track(a_act, bid, 18, [(0, 1.0, "hold", None)], ids)
        add_double_track(a_act, bid, 14, [(0, ty + 34.0, "cubic", (0.05, 0, 0.15, 1)), (14, ty - 14.0, "hold", None), (36, ty + 34.0, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "hpork_rm", "id": ids.next()})
    add_double_track(a_rm, br_id, 14, [(0, 4.0, "hold", None)], ids)
    for idx, bid in enumerate(bill_ids):
        ty = -96.0 if idx != 1 else -110.0
        add_double_track(a_rm, bid, 18, [(0, 1.0, "hold", None)], ids)
        add_double_track(a_rm, bid, 14, [(0, ty - 6.0, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "PorkBarrelProtoSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("victorious", "speaking", "smug", "dancing"),
        active_triggers=("pollSweepWin", "winFlourish", "authenticMirror"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


def _build_hybrid_pinocchio_nose(root, fvm_id, finst_id, vm_props, pose_vals, img_id, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    """4. Hybrid 3/4 Carved Walnut Pinocchio Lie-Meter + Telescoping Brass-Ferrule Ruler & Ding Bell."""
    ab, ab_id, sm_id, ctr = _make_component_artboard(root, "PinocchioNoseProto", 300, 180, 2840, 320, fvm_id, finst_id, ids)

    # Telescoping 3/4 woodgrain + brass-ferrule ruler extension sliding out LEFT (along -0.18 rad 3/4 slope!)
    ext_root = ET.SubElement(ctr, "Node", {"x": "22.0", "y": "0.0", "rotation": "-0.14", "name": "HPinAxis", "id": ids.next()})
    seg_mid = ET.SubElement(ext_root, "Node", {"x": "-22.0", "y": "0.0", "name": "HPinSegMid", "id": ids.next()})
    seg_tip = ET.SubElement(ext_root, "Node", {"x": "-28.0", "y": "0.0", "name": "HPinSegTip", "id": ids.next()})
    sm_node_id, st_node_id = seg_mid.get("id"), seg_tip.get("id")

    # Tip segment (narrow tapered wood dowel + brass tip ferrule + spring brass ding bell + acoustic ding arcs!)
    make_poly_shape(seg_tip, "HPTipRim", [(-68, -11), (8, -13), (8, 13), (-68, 11)], ids, fill=PAPER_RIM, stroke=INK, stroke_w=1.8)
    make_poly_shape(seg_tip, "HPTipWood", [(-64, -8), (6, -10), (6, 10), (-64, 8)], ids, fill=WOOD_HI, stroke=INK, stroke_w=1.8)
    for tx in (-52, -40, -28, -16, -4):
        th = 7.0 if tx % 24 == 0 else 4.5
        make_poly_shape(seg_tip, f"HPTickT_{abs(tx)}", [(tx, -8.5), (tx, -8.5 + th)], ids, closed=False, stroke=INK, stroke_w=1.4)
    make_rect_shape(seg_tip, "HPTipFerrule", 11, 20, ids, x=-62, y=0, radius=2.5, fill=BRASS, stroke=INK, stroke_w=1.8)
    make_rect_shape(seg_tip, "HPTipFerHi", 4, 15, ids, x=-64, y=0, fill=BRASS_HI)

    bell_piv = ET.SubElement(seg_tip, "Node", {"x": "-56.0", "y": "-10.0", "rotation": "0.0", "name": "HPinBell", "id": ids.next()})
    bl_id = bell_piv.get("id")
    make_poly_shape(bell_piv, "HPBellWire", [(0, 0), (-7, -10), (6, -19), (-2, -28)], ids, closed=False, stroke=INK, stroke_w=3.2)
    make_poly_shape(bell_piv, "HPBellWireB", [(0, 0), (-7, -10), (6, -19), (-2, -28)], ids, closed=False, stroke=BRASS_HI, stroke_w=1.5)
    make_ellipse_shape(bell_piv, "HPBellRim", 20, 20, ids, x=-2, y=-31, fill=PAPER_RIM, stroke=INK, stroke_w=1.8)
    make_ellipse_shape(bell_piv, "HPBellBody", 16, 16, ids, x=-2, y=-31, fill=BRASS, stroke=INK, stroke_w=1.8)
    make_ellipse_shape(bell_piv, "HPBellSpec", 5.5, 5.5, ids, x=-5, y=-34, fill=BRASS_HI)
    # Acoustic "DING!" arcs flashing around the bell
    ding_nd = ET.SubElement(bell_piv, "Node", {"opacity": "0.0", "name": "HPinDingArcs", "id": ids.next()})
    dg_id = ding_nd.get("id")
    make_poly_shape(ding_nd, "HDingA1", [(-18, -38), (-24, -31), (-18, -24)], ids, closed=False, stroke=PAPER_RIM, stroke_w=4.6)
    make_poly_shape(ding_nd, "HDingA2", [(-18, -38), (-24, -31), (-18, -24)], ids, closed=False, stroke=VERMILION, stroke_w=2.2)
    make_poly_shape(ding_nd, "HDingB1", [(14, -38), (20, -31), (14, -24)], ids, closed=False, stroke=PAPER_RIM, stroke_w=4.6)
    make_poly_shape(ding_nd, "HDingB2", [(14, -38), (20, -31), (14, -24)], ids, closed=False, stroke=VERMILION, stroke_w=2.2)

    # Mid segment (wooden ruler sleeve + antique brass collar)
    make_poly_shape(seg_mid, "HPMidRim", [(-48, -14), (10, -16), (10, 16), (-48, 14)], ids, fill=PAPER_RIM, stroke=INK, stroke_w=1.8)
    make_poly_shape(seg_mid, "HPMidWood", [(-44, -11), (8, -13), (8, 13), (-44, 11)], ids, fill=WOOD_MID, stroke=INK, stroke_w=1.9)
    for tx in (-34, -22, -10, 2):
        make_poly_shape(seg_mid, f"HPTickM_{abs(tx)}", [(tx, -11.5), (tx, -5.0)], ids, closed=False, stroke=INK, stroke_w=1.5)
    make_rect_shape(seg_mid, "HPMidFerrule", 12, 26, ids, x=-42, y=0, radius=2.5, fill=BRASS, stroke=INK, stroke_w=1.8)

    # Hand-inked 3/4 Carved Walnut Base Nose drawn IN FRONT of telescoping sleeves!
    ET.SubElement(ctr, "Image", {"x": "24.0", "y": "2.0", "scaleX": "0.52", "scaleY": "0.52", "assetId": img_id, "name": "GouachePinocchioImg", "id": ids.next()})

    _reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "90", "loopValue": "loop", "name": "hpin_idle", "id": ids.next()})
    add_double_track(a_idle, sm_node_id, 13, [(0, -10.0, "hold", None)], ids)
    add_double_track(a_idle, st_node_id, 13, [(0, -16.0, "hold", None)], ids)
    add_double_track(a_idle, bl_id, 15, [(0, -0.08, "cubic", (0.2, 0, 0.4, 1)), (45, 0.08, "cubic", (0.2, 0, 0.4, 1)), (90, -0.08, "linear", None)], ids)
    add_double_track(a_idle, dg_id, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "hpin_grow", "id": ids.next()})
    add_double_track(a_act, sm_node_id, 13, [(0, -12.0, "cubic", (0.05, 0, 0.15, 1)), (16, -44.0, "hold", None), (34, -44.0, "cubic", (0.1, 0, 0.2, 1)), (48, -12.0, "linear", None)], ids)
    add_double_track(a_act, st_node_id, 13, [(0, -18.0, "cubic", (0.05, 0, 0.15, 1)), (18, -86.0, "hold", None), (34, -86.0, "cubic", (0.1, 0, 0.2, 1)), (48, -18.0, "linear", None)], ids)
    add_double_track(a_act, bl_id, 15, [(0, 0.0, "cubic", (0.05, 0, 0.15, 1)), (16, 0.48, "cubic", (0.05, 0, 0.15, 1)), (24, -0.42, "cubic", (0.05, 0, 0.15, 1)), (34, 0.22, "cubic", (0.1, 0, 0.2, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, dg_id, 18, [(0, 0.0, "hold", None), (16, 1.0, "hold", None), (34, 0.0, "hold", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "hpin_rm", "id": ids.next()})
    add_double_track(a_rm, sm_node_id, 13, [(0, -34.0, "hold", None)], ids)
    add_double_track(a_rm, st_node_id, 13, [(0, -64.0, "hold", None)], ids)
    add_double_track(a_rm, bl_id, 15, [(0, 0.12, "hold", None)], ids)
    add_double_track(a_rm, dg_id, 18, [(0, 1.0, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "PinocchioNoseProtoSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "shocked", "deadlock"),
        active_triggers=("flipFlopWince", "convictionClash"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


def _build_hybrid_chain_monocle(root, fvm_id, finst_id, vm_props, pose_vals, img_id, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    """5. Hybrid 3/4 Gouache Antique Brass Monocle + Taut Articulated Vector Brass Chain & Pop Sparks."""
    ab, ab_id, sm_id, ctr = _make_component_artboard(root, "ChainMonocleProto", 240, 240, 3170, 320, fvm_id, finst_id, ids)

    # Vector Animated Brass Link Chain anchored cleanly from lapel pin (-48, +52) up to monocle lug!
    chain_piv = ET.SubElement(ctr, "Node", {"x": "-48.0", "y": "52.0", "rotation": "-0.10", "scaleX": "1.0", "scaleY": "1.0", "name": "HMonoChain", "id": ids.next()})
    ch_id = chain_piv.get("id")
    chain_pts = [(0, 0), (14, 14), (34, 16), (54, 6), (68, -14), (76, -34)]
    make_poly_shape(chain_piv, "HChRim", chain_pts, ids, closed=False, stroke=PAPER_RIM, stroke_w=6.2)
    make_poly_shape(chain_piv, "HChInk", chain_pts, ids, closed=False, stroke=INK, stroke_w=4.4)
    make_poly_shape(chain_piv, "HChBrass", chain_pts, ids, closed=False, stroke=BRASS, stroke_w=2.4)
    for idx_l, (lx, ly) in enumerate(chain_pts[1:-1]):
        make_ellipse_shape(chain_piv, f"HChLink_{idx_l}", 7.0, 5.2, ids, x=lx, y=ly, fill=BRASS_HI, stroke=INK, stroke_w=1.2)
    make_brass_brad(chain_piv, "HChEyelet", ids, diameter=8.8, x=0.0, y=0.0)

    # Hand-inked 3/4 Gouache Brass Monocle (leaps off eye on shocked/deadlock/flipFlop!)
    lens_nd = ET.SubElement(ctr, "Node", {"x": "4.0", "y": "-8.0", "rotation": "0.0", "name": "HMonoLens", "id": ids.next()})
    ln_id = lens_nd.get("id")
    ET.SubElement(lens_nd, "Image", {"x": "0.0", "y": "0.0", "scaleX": "0.44", "scaleY": "0.44", "assetId": img_id, "name": "GouacheMonocleImg", "id": ids.next()})

    # Crisp Option A cream-rimmed comic pop rays flashing right beside the leaping monocle on light & dark stages!
    sparks = ET.SubElement(ctr, "Node", {"x": "-12.0", "y": "-44.0", "opacity": "0.0", "name": "HMonoSparks", "id": ids.next()})
    sp_id = sparks.get("id")
    for idx_s, pts in enumerate(([(-22, -2), (-4, -14)], [(-16, 16), (4, 12)], [(32, -28), (46, -42)])):
        make_poly_shape(sparks, f"HMSpkRim_{idx_s}", pts, ids, closed=False, stroke=PAPER_RIM, stroke_w=6.2)
        make_poly_shape(sparks, f"HMSpkInk_{idx_s}", pts, ids, closed=False, stroke=INK, stroke_w=3.2)

    _reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "90", "loopValue": "loop", "name": "hmono_idle", "id": ids.next()})
    add_double_track(a_idle, ln_id, 13, [(0, 4.0, "hold", None)], ids)
    add_double_track(a_idle, ln_id, 14, [(0, -8.0, "hold", None)], ids)
    add_double_track(a_idle, ln_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(a_idle, ch_id, 15, [(0, -0.06, "cubic", (0.2, 0, 0.4, 1)), (45, 0.05, "cubic", (0.2, 0, 0.4, 1)), (90, -0.06, "linear", None)], ids)
    add_double_track(a_idle, ch_id, 16, [(0, 1.0, "hold", None)], ids)
    add_double_track(a_idle, sp_id, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "48", "loopValue": "loop", "name": "hmono_pop", "id": ids.next()})
    add_double_track(a_act, ln_id, 13, [(0, 4.0, "cubic", (0.05, 0, 0.15, 1)), (10, 26.0, "hold", None), (28, 30.0, "cubic", (0.2, 0, 0.4, 1)), (48, 4.0, "linear", None)], ids)
    add_double_track(a_act, ln_id, 14, [(0, -8.0, "cubic", (0.05, 0, 0.15, 1)), (10, -40.0, "hold", None), (28, 18.0, "cubic", (0.2, 0, 0.4, 1)), (48, -8.0, "linear", None)], ids)
    add_double_track(a_act, ln_id, 15, [(0, 0.0, "cubic", (0.05, 0, 0.15, 1)), (10, 0.42, "hold", None), (28, -0.24, "cubic", (0.2, 0, 0.4, 1)), (48, 0.0, "linear", None)], ids)
    add_double_track(a_act, ch_id, 15, [(0, -0.06, "cubic", (0.05, 0, 0.15, 1)), (10, -0.40, "hold", None), (28, 0.24, "cubic", (0.2, 0, 0.4, 1)), (48, -0.06, "linear", None)], ids)
    add_double_track(a_act, ch_id, 16, [(0, 1.0, "cubic", (0.05, 0, 0.15, 1)), (10, 1.24, "hold", None), (28, 1.02, "cubic", (0.2, 0, 0.4, 1)), (48, 1.0, "linear", None)], ids)
    add_double_track(a_act, sp_id, 18, [(0, 0.0, "hold", None), (6, 1.0, "hold", None), (24, 0.0, "hold", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "hmono_rm", "id": ids.next()})
    add_double_track(a_rm, ln_id, 13, [(0, 26.0, "hold", None)], ids)
    add_double_track(a_rm, ln_id, 14, [(0, -34.0, "hold", None)], ids)
    add_double_track(a_rm, ln_id, 15, [(0, 0.34, "hold", None)], ids)
    add_double_track(a_rm, ch_id, 15, [(0, -0.34, "hold", None)], ids)
    add_double_track(a_rm, ch_id, 16, [(0, 1.20, "hold", None)], ids)
    add_double_track(a_rm, sp_id, 18, [(0, 1.0, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "ChainMonocleProtoSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("shocked", "deadlock", "defeated"),
        active_triggers=("flipFlopWince", "convictionClash"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


def _build_hybrid_hypno_specs(root, fvm_id, finst_id, vm_props, pose_vals, img_id, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    """6. Hybrid 3/4 Gouache Tortoiseshell Spectacles + Dual Clipped Perspective Counter-Rotating Spirals."""
    ab, ab_id, sm_id, ctr = _make_component_artboard(root, "HypnoSpecsProto", 260, 180, 3440, 320, fvm_id, finst_id, ids)

    # Hand-inked 3/4 Gouache Tortoiseshell Frame (`w2b_hypno_specs.webp`, size 232x141!)
    ET.SubElement(ctr, "Image", {"x": "0.0", "y": "0.0", "scaleX": "0.94", "scaleY": "0.94", "assetId": img_id, "name": "GouacheHypnoSpecsImg", "id": ids.next()})

    # Vector Animated Gag Overlay: Two perspective-foreshortened clipped woodcut spirals spinning inside the blank parchment lenses!
    # Measured directly on `w2b_hypno_specs.webp` (232x141 @ 0.94x):
    #   Far-left lens center: (-54, +6), width=56, height=62 (3/4 foreshortened oval!)
    #   Near-right lens center: (+32, +24), width=64, height=66 (fuller 3/4 oval!)
    spiral_ids: list[str] = []
    spts = _spiral_points(turns=3.2, max_r=29.0, steps=34)
    for side_tag, sx, sy, lw, lh, rot_tilt in (("L", -53.0, 5.0, 52.0, 58.0, -0.14), ("R", 32.0, 24.0, 62.0, 64.0, -0.06)):
        eye_nd = ET.SubElement(ctr, "Node", {"x": f"{sx:.1f}", "y": f"{sy:.1f}", "rotation": f"{rot_tilt:.2f}", "name": f"HHypnoEye_{side_tag}", "id": ids.next()})
        mask_id = ids.next()
        sp_nd = ET.SubElement(eye_nd, "Node", {"rotation": "0.0", "scaleX": f"{lw / 62.0:.3f}", "scaleY": f"{lh / 62.0:.3f}", "name": f"HHypnoSpiral_{side_tag}", "id": ids.next()})
        make_poly_shape(sp_nd, f"HSpInk_{side_tag}", spts, ids, closed=False, stroke=INK, stroke_w=3.2, clip_source_id=mask_id)
        spiral_ids.append(sp_nd.get("id"))  # type: ignore[arg-type]
        msh = ET.SubElement(eye_nd, "Shape", {"name": f"HSpClip_{side_tag}", "id": mask_id})
        ET.SubElement(msh, "Ellipse", {"width": f"{lw:.1f}", "height": f"{lh:.1f}", "originX": "0.5", "originY": "0.5", "name": "P", "id": ids.next()})

    _reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "120", "loopValue": "loop", "name": "hhypno_idle", "id": ids.next()})
    add_double_track(a_idle, spiral_ids[0], 15, [(0, 0.0, "linear", None), (120, 6.2832, "linear", None)], ids)
    add_double_track(a_idle, spiral_ids[1], 15, [(0, 0.0, "linear", None), (120, -6.2832, "linear", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "28", "loopValue": "loop", "name": "hhypno_overdrive", "id": ids.next()})
    add_double_track(a_act, spiral_ids[0], 15, [(0, 0.0, "linear", None), (28, 6.2832, "linear", None)], ids)
    add_double_track(a_act, spiral_ids[1], 15, [(0, 0.0, "linear", None), (28, -6.2832, "linear", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "hhypno_rm", "id": ids.next()})
    add_double_track(a_rm, spiral_ids[0], 15, [(0, 0.45, "hold", None)], ids)
    add_double_track(a_rm, spiral_ids[1], 15, [(0, -0.45, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "HypnoSpecsProtoSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "smug", "victorious", "dancing"),
        active_triggers=("authenticMirror", "winFlourish", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


def _build_hybrid_flipflop_pinwheel(root, fvm_id, finst_id, vm_props, pose_vals, img_id, ids, make_transition, make_vm_cond, add_double_track) -> tuple[str, str]:
    """7. Hybrid Gouache Pleated Rosette Base + Spinning Crisp YES / NO Campaign Lapel Pinwheel."""
    ab, ab_id, sm_id, ctr = _make_component_artboard(root, "FlipFlopPinwheelProto", 220, 240, 3720, 320, fvm_id, finst_id, ids)

    # Hand-inked 1920s Gouache Pleated Rosette & Satin Swallowtail Ribbons
    ET.SubElement(ctr, "Image", {"x": "0.0", "y": "14.0", "scaleX": "0.86", "scaleY": "0.86", "assetId": img_id, "name": "GouacheRosetteImg", "id": ids.next()})

    # Vector Animated Gag Overlay: Spinning 4-blade bold crimson YES / Prussian NO pinwheel centered on hub (0, -18)!
    wheel = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "-18.0", "rotation": "0.0", "name": "HPinwheelRotor", "id": ids.next()})
    wh_id = wheel.get("id")
    blade_specs = [
        (0.0, VERMILION, "YES"),
        (math.pi * 0.5, PRUSSIAN, "NO"),
        (math.pi, VERMILION, "YES"),
        (math.pi * 1.5, PRUSSIAN, "NO"),
    ]
    for bi, (ang, bcol, word) in enumerate(blade_specs):
        bn = ET.SubElement(wheel, "Node", {"rotation": f"{ang:.4f}", "name": f"HBlade_{bi}", "id": ids.next()})
        b_pts = [(0, -4), (-16, -24), (-22, -52), (4, -60), (22, -38), (9, -8)]
        make_poly_shape(bn, f"HBlRim_{bi}", [(px * 1.07, py * 1.05) for px, py in b_pts], ids, fill=PAPER_RIM, stroke=INK, stroke_w=1.5)
        make_poly_shape(bn, f"HBlFill_{bi}", b_pts, ids, fill=bcol, stroke=INK, stroke_w=2.0)
        # Bold high-contrast YES / NO lettering scaled for mobile readability!
        _draw_mini_word(bn, f"HBlTxt_{bi}", word, -1.0, -37.0, letter_w=6.2, letter_h=10.4, col=PAPER_RIM, ids=ids, stroke_w=2.2)

    make_brass_brad(ctr, "HPinwheelHub", ids, diameter=17.0, x=0.0, y=-18.0)

    # Cream-rimmed motion spin arcs flashing on active spin!
    spin_arcs = ET.SubElement(ctr, "Node", {"x": "0.0", "y": "-18.0", "opacity": "0.0", "name": "HSpinArcs", "id": ids.next()})
    sa_id = spin_arcs.get("id")
    for idx_a, pts in enumerate(([(-74, -22), (-64, -56), (-38, -74)], [(74, 18), (64, 52), (38, 70)])):
        make_poly_shape(spin_arcs, f"HSArcRim_{idx_a}", pts, ids, closed=False, stroke=PAPER_RIM, stroke_w=6.4)
        make_poly_shape(spin_arcs, f"HSArcInk_{idx_a}", pts, ids, closed=False, stroke=INK, stroke_w=2.8)

    _reverse_visual_children(ctr)

    a_idle = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "120", "loopValue": "loop", "name": "hpinw_idle", "id": ids.next()})
    add_double_track(a_idle, wh_id, 15, [(0, 0.0, "linear", None), (120, 6.2832, "linear", None)], ids)
    add_double_track(a_idle, sa_id, 18, [(0, 0.0, "hold", None)], ids)

    a_act = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "22", "loopValue": "loop", "name": "hpinw_whirl", "id": ids.next()})
    add_double_track(a_act, wh_id, 15, [(0, 0.0, "linear", None), (22, 6.2832, "linear", None)], ids)
    add_double_track(a_act, sa_id, 18, [(0, 0.96, "hold", None)], ids)

    a_rm = ET.SubElement(ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "hpinw_rm", "id": ids.next()})
    add_double_track(a_rm, wh_id, 15, [(0, 0.28, "hold", None)], ids)
    add_double_track(a_rm, sa_id, 18, [(0, 0.0, "hold", None)], ids)

    _wire_fx_sm(
        ab, sm_id, "FlipFlopPinwheelProtoSM", fvm_id, vm_props, pose_vals,
        anim_idle_id=a_idle.get("id"), anim_active_id=a_act.get("id"), anim_alt_id=None, anim_rm_id=a_rm.get("id"),  # type: ignore[arg-type]
        active_poses=("speaking", "shocked", "deadlock", "victorious"),
        active_triggers=("flipFlopWince", "convictionClash", "pollSweepWin"),
        ids=ids, make_transition=make_transition, make_vm_cond=make_vm_cond,
    )
    return ab_id, sm_id


def build_wave2b_hybrid_artboards(
    root: ET.Element,
    fvm_id: str,
    finst_id: str,
    vm_props: dict[str, str],
    pose_value_ids: dict[str, str],
    ids,
    make_transition,
    make_vm_cond,
    add_double_track,
) -> dict[str, tuple[str, str]]:
    """Builds all 7 Hybrid 1920s Gouache + Vector Wave 2B component artboards and returns
    `{ArtboardName: (ab_id, sm_id)}` for clean slot promotion in `compile_v12_wave2_promotion.py`."""
    img_ids = {nm: _make_image_asset(root, nm, rel, ids) for nm, rel in W2B_IMAGE_SPECS}
    return {
        "RansomBowlerProto": _build_hybrid_ransom_bowler(root, fvm_id, finst_id, vm_props, pose_value_ids, img_ids["w2b_ransom_bowler"], ids, make_transition, make_vm_cond, add_double_track),
        "SandwichBoardProto": _build_hybrid_sandwich_board(root, fvm_id, finst_id, vm_props, pose_value_ids, img_ids["w2b_sandwich_board"], ids, make_transition, make_vm_cond, add_double_track),
        "PorkBarrelProto": _build_hybrid_pork_barrel(root, fvm_id, finst_id, vm_props, pose_value_ids, img_ids["w2b_pork_barrel"], ids, make_transition, make_vm_cond, add_double_track),
        "PinocchioNoseProto": _build_hybrid_pinocchio_nose(root, fvm_id, finst_id, vm_props, pose_value_ids, img_ids["w2b_pinocchio_nose"], ids, make_transition, make_vm_cond, add_double_track),
        "ChainMonocleProto": _build_hybrid_chain_monocle(root, fvm_id, finst_id, vm_props, pose_value_ids, img_ids["w2b_chain_monocle"], ids, make_transition, make_vm_cond, add_double_track),
        "HypnoSpecsProto": _build_hybrid_hypno_specs(root, fvm_id, finst_id, vm_props, pose_value_ids, img_ids["w2b_hypno_specs"], ids, make_transition, make_vm_cond, add_double_track),
        "FlipFlopPinwheelProto": _build_hybrid_flipflop_pinwheel(root, fvm_id, finst_id, vm_props, pose_value_ids, img_ids["w2b_flipflop_rosette"], ids, make_transition, make_vm_cond, add_double_track),
    }


def apply_v10_wave2b_hybrid_protos(
    *,
    root: ET.Element,
    candidate_ab: ET.Element,
    face_vm: ET.Element,
    face_inst: ET.Element,
    cand_vm: ET.Element,
    cand_inst: ET.Element,
    pose_value_ids: dict[str, str],
    ids,
    find_by_name,
    find_parent,
    make_transition,
    make_vm_cond,
    add_double_track,
) -> None:
    """Builds all 7 Hybrid Gouache + Vector sub-rigs AND mounts them live onto Candidate's real
    anatomical sockets via preview-only `CandidateVM.w2bPreview` (ONLY when `--include-wave2-protos`)."""
    cand_vm_id = cand_vm.get("id")
    fvm_id = face_vm.get("id")
    finst_id = face_inst.get("id")
    assert cand_vm_id and fvm_id and finst_id

    vm_props = {ch.get("name"): ch.get("id") for ch in face_vm if ch.tag.startswith("ViewModelProperty") and ch.get("name") and ch.get("id")}
    face_prop_id = find_by_name(cand_vm, "ViewModelPropertyViewModel", "face").get("id")
    assert face_prop_id

    img_ids = {nm: _make_image_asset(root, nm, rel, ids) for nm, rel in W2B_IMAGE_SPECS}

    bowler_ab, bowler_sm = _build_hybrid_ransom_bowler(root, fvm_id, finst_id, vm_props, pose_value_ids, img_ids["w2b_ransom_bowler"], ids, make_transition, make_vm_cond, add_double_track)
    sand_ab, sand_sm = _build_hybrid_sandwich_board(root, fvm_id, finst_id, vm_props, pose_value_ids, img_ids["w2b_sandwich_board"], ids, make_transition, make_vm_cond, add_double_track)
    pork_ab, pork_sm = _build_hybrid_pork_barrel(root, fvm_id, finst_id, vm_props, pose_value_ids, img_ids["w2b_pork_barrel"], ids, make_transition, make_vm_cond, add_double_track)
    pin_ab, pin_sm = _build_hybrid_pinocchio_nose(root, fvm_id, finst_id, vm_props, pose_value_ids, img_ids["w2b_pinocchio_nose"], ids, make_transition, make_vm_cond, add_double_track)
    mono_ab, mono_sm = _build_hybrid_chain_monocle(root, fvm_id, finst_id, vm_props, pose_value_ids, img_ids["w2b_chain_monocle"], ids, make_transition, make_vm_cond, add_double_track)
    hypno_ab, hypno_sm = _build_hybrid_hypno_specs(root, fvm_id, finst_id, vm_props, pose_value_ids, img_ids["w2b_hypno_specs"], ids, make_transition, make_vm_cond, add_double_track)
    pinw_ab, pinw_sm = _build_hybrid_flipflop_pinwheel(root, fvm_id, finst_id, vm_props, pose_value_ids, img_ids["w2b_flipflop_rosette"], ids, make_transition, make_vm_cond, add_double_track)

    # Wave 2C Next-Wave Unhinged Silhouette-Breaking Prototypes (modular `subrigs/` package!)
    w2c_loco = build_wave2c_locomotion_protos(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    w2c_out = build_wave2c_outfit_protos(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)
    w2c_hat = build_wave2c_hat_protos(root, fvm_id, finst_id, vm_props, pose_value_ids, ids, make_transition, make_vm_cond, add_double_track)

    # Preview-only ViewModel enum `w2bPreview` on CandidateVM so CLI renders can toggle each worn live on Candidate!
    enum_id = ids.next()
    de = ET.Element("DataEnumCustom", {"name": "W2BPreviewKind", "id": enum_id})
    prev_val_ids: dict[str, str] = {}
    for nm in W2B_PREVIEW_NAMES:
        vid = ids.next()
        ET.SubElement(de, "DataEnumValue", {"key": nm, "value": nm, "id": vid})
        prev_val_ids[nm] = vid
    root.insert(1, de)
    prop_id = ids.next()
    ET.SubElement(cand_vm, "ViewModelPropertyEnumCustom", {"enumId": enum_id, "name": "w2bPreview", "id": prop_id})
    ET.SubElement(cand_inst, "ViewModelInstanceEnum", {"viewModelPropertyId": prop_id, "propertyValue": prev_val_ids["none"], "name": "w2bPreview", "id": ids.next()})

    def mount_subrig(parent: ET.Element, insert_idx: int, wrap_name: str, ab_id: str, sm_id: str, x: float, y: float, w: float, h: float, sc: float, flip_x: float = 1.0) -> str:
        nd = ET.Element("Node", {"x": f"{x:.1f}", "y": f"{y:.1f}", "scaleX": f"{sc * flip_x:.3f}", "scaleY": f"{sc:.3f}", "opacity": "0.0", "name": wrap_name, "id": ids.next()})
        na = ET.SubElement(nd, "NestedArtboard", {"x": f"{-w * 0.5:.1f}", "y": f"{-h * 0.5:.1f}", "artboardId": ab_id, "dataBindPathIds": f"{cand_vm_id}-{face_prop_id}", "name": f"{wrap_name}Nest", "id": ids.next()})
        ET.SubElement(na, "NestedStateMachine", {"animationId": sm_id, "name": f"{wrap_name}SM", "id": ids.next()})
        parent.insert(insert_idx, nd)
        return nd.get("id")  # type: ignore[return-value]

    # Mount each Hybrid Wave 2B item onto Candidate's real anatomical sockets!
    # Note: flip_x = -1.0 on text-bearing outfits/pinwheel/bowler so on mirrored=true (Wardrobe / Left Player),
    # "VOTE FOR ME!", "100%!", "PORK", "YES", "NO", and "?" read 100% crisp left-to-right!
    hat_solo = find_by_name(candidate_ab, "Solo", "HatSolo")
    hat_parent = find_parent(candidate_ab, hat_solo)
    w_hat = mount_subrig(hat_parent, list(hat_parent).index(hat_solo), "W2BPreview_Hat", bowler_ab, bowler_sm, x=-2.0, y=-18.0, w=300, h=300, sc=0.92, flip_x=-1.0)

    torso = find_by_name(candidate_ab, "Node", "TorsoPivot")
    outfit_solo = find_by_name(torso, "Solo", "OutfitFrontSolo")
    out_idx = list(torso).index(outfit_solo)
    # Wrapper container for SandwichBoard + PorkBarrel right in front of OutfitFrontSolo, behind RightArmOutfitOffset!
    out_grp = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": "W2BPreview_Outfit", "id": ids.next()})
    torso.insert(out_idx, out_grp)
    w_sand = mount_subrig(out_grp, 0, "W2BPreview_Sand", sand_ab, sand_sm, x=-4.0, y=-14.0, w=300, h=320, sc=0.92, flip_x=-1.0)
    w_pork = mount_subrig(out_grp, 1, "W2BPreview_Pork", pork_ab, pork_sm, x=-2.0, y=-10.0, w=300, h=320, sc=0.92, flip_x=-1.0)

    nose_off = find_by_name(candidate_ab, "Node", "NoseSpeciesOffset")
    w_nose = mount_subrig(nose_off, 0, "W2BPreview_Nose", pin_ab, pin_sm, x=-34.0, y=6.0, w=300, h=180, sc=0.82, flip_x=1.0)

    gl_solo = find_by_name(candidate_ab, "Solo", "GlassesSolo")
    gl_parent = find_parent(candidate_ab, gl_solo)
    gl_grp = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": "W2BPreview_Glasses", "id": ids.next()})
    gl_parent.insert(list(gl_parent).index(gl_solo), gl_grp)
    w_mono = mount_subrig(gl_grp, 0, "W2BPreview_Mono", mono_ab, mono_sm, x=8.0, y=-6.0, w=240, h=240, sc=0.66, flip_x=1.0)
    w_hypno = mount_subrig(gl_grp, 1, "W2BPreview_Hypno", hypno_ab, hypno_sm, x=-4.0, y=-12.0, w=260, h=180, sc=0.72, flip_x=1.0)

    lap_solo = find_by_name(candidate_ab, "Solo", "LapelSolo")
    lap_parent = find_parent(candidate_ab, lap_solo)
    w_pinw = mount_subrig(lap_parent, list(lap_parent).index(lap_solo), "W2BPreview_Lapel", pinw_ab, pinw_sm, x=2.0, y=2.0, w=220, h=240, sc=0.52, flip_x=-1.0)

    # Mount Wave 2C Silhouette-Breaking Prototypes onto real anatomical sockets!
    w_cuckoo = mount_subrig(hat_parent, list(hat_parent).index(hat_solo), "W2CPreview_Cuckoo", *w2c_hat["CuckooStovepipeProto"], x=-2.0, y=-24.0, w=260, h=260, sc=0.96, flip_x=-1.0)
    w_vault = mount_subrig(out_grp, 2, "W2CPreview_BankVault", *w2c_out["BankVaultChestProto"], x=-2.0, y=-12.0, w=260, h=320, sc=0.90, flip_x=-1.0)
    w_boxing = mount_subrig(torso, out_idx, "W2CPreview_BoxingArm", *w2c_out["AccordionBoxingArmProto"], x=-158.0, y=-40.0, w=380, h=220, sc=0.96, flip_x=-1.0)

    breath_root = find_by_name(candidate_ab, "Node", "BreathRoot")
    r_leg_rig = find_by_name(breath_root, "Node", "RightLegRig")
    l_leg_rig = find_by_name(breath_root, "Node", "LeftLegRig")
    r_leg_id = r_leg_rig.get("id")
    l_leg_id = l_leg_rig.get("id")

    loco_grp = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": "W2CPreview_Locomotion", "id": ids.next()})
    breath_root.insert(1, loco_grp)
    w_penny = mount_subrig(loco_grp, 0, "W2CPreview_Penny", *w2c_loco["PennyFarthingProto"], x=2.0, y=-140.0, w=280, h=360, sc=1.18, flip_x=-1.0)
    w_pogo = mount_subrig(loco_grp, 1, "W2CPreview_Pogo", *w2c_loco["PogoSpringProto"], x=0.0, y=-144.0, w=220, h=360, sc=0.96, flip_x=-1.0)
    w_stilts = mount_subrig(loco_grp, 2, "W2CPreview_Stilts", *w2c_loco["CircusStiltsProto"], x=0.0, y=-148.0, w=240, h=360, sc=0.94, flip_x=-1.0)

    w_cross = mount_subrig(breath_root, 0, "W2CPreview_Crossbar", *w2c_hat["MarionetteCrossbarProto"], x=0.0, y=-628.0, w=340, h=420, sc=0.88, flip_x=-1.0)

    slot_map = {
        "ransom_bowler": w_hat,
        "sandwich_board": w_sand,
        "pork_barrel": w_pork,
        "pinocchio_nose": w_nose,
        "chain_monocle": w_mono,
        "hypno_specs": w_hypno,
        "flipflop_pinwheel": w_pinw,
        "penny_farthing": w_penny,
        "pogo_spring": w_pogo,
        "circus_stilts": w_stilts,
        "boxing_arm": w_boxing,
        "cuckoo_stovepipe": w_cuckoo,
        "marionette_crossbar": w_cross,
        "bank_vault": w_vault,
    }
    loco_keys = {"penny_farthing", "pogo_spring", "circus_stilts"}
    all_w_ids = list(slot_map.values())

    sm = candidate_ab.find("StateMachine")
    assert sm is not None
    pl = ET.SubElement(sm, "StateMachineLayer", {"name": "V10W2BPreviewLayer", "id": ids.next()})
    pe = ET.SubElement(pl, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    pa = ET.SubElement(pl, "AnyState", {"x": "0", "y": "-160", "id": ids.next()})
    ET.SubElement(pl, "ExitState", {"x": "900", "y": "-160", "id": ids.next()})
    first_st = None
    for idx_p, key in enumerate(W2B_PREVIEW_NAMES):
        anim = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": f"v10_w2b_prev_{key}", "id": ids.next()})
        active_id = slot_map.get(key)
        for wid in all_w_ids:
            add_double_track(anim, wid, 18, [(0, 1.0 if wid == active_id else 0.0, "hold", None)], ids)
        leg_op = 0.0 if key in loco_keys else 1.0
        if r_leg_id and l_leg_id:
            add_double_track(anim, r_leg_id, 18, [(0, leg_op, "hold", None)], ids)
            add_double_track(anim, l_leg_id, 18, [(0, leg_op, "hold", None)], ids)
        st = ET.SubElement(pl, "AnimationState", {"x": str(140 + (idx_p % 8) * 110), "y": str((idx_p // 8) * 120), "animationId": anim.get("id"), "id": ids.next()})
        if first_st is None:
            first_st = st.get("id")
        tr = make_transition(pa, st.get("id"), ids, duration=0)
        make_vm_cond(tr, f"{cand_vm_id}-{prop_id}", ids, enum_val_id=prev_val_ids[key])
    assert first_st
    make_transition(pe, first_st, ids, duration=0)

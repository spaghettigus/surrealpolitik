#!/usr/bin/env python3
"""Season 2 Concept Preview Compiler (`compile_v14_season2_preview.py`, PREVIEW-GATED ONLY!).

STRICTLY gated behind `--include-season2-concepts` (default `False` — NEVER ships in `candidate.riv`!):
  1. 3 Unhinged Season 2 Head Silhouettes (loaded from `../season2_previews/heads/`, strictly outside
     `Assets/RiveSrc/candidate/assets/` so shipping VRAM and `verify_rive_assets.py` stay untouched):
       - `pelican_monocle`     (Monocled Pelican from the Alignment Quiz — bulging ballot pouch + bobbing monocle)
       - `walrus_oil_baron`    (Walrus Oil Baron — gleaming ivory tusks + bristling waxed handlebar mustache)
       - `clockwork_automaton` (Clockwork Automaton — porcelain faceplate + spinning brass temple cogs)
  2. 3 New Bidirectional Season 2 15-Bone Emotes (pure rigid split-pin bone curves + native Rive
     `speed="-1"` bidirectional reverse states, `0` loop-seam pops, safe joint envelope, `0.0000%` RM):
       - `s2_gavel_juggle`        (Celebration, 72f — vaudeville gavel-juggle triumph flourish)
       - `s2_filibuster_meltdown` (Reaction, 60f — knees-knocking double-take & flailing recoil)
       - `s2_molasses_tango`      (Dance, 84f — dramatic Pier Nine tango dip-and-rise flaunting split-pin legs)
"""

from __future__ import annotations

import math
import xml.etree.ElementTree as ET
from pathlib import Path

from subrigs.contract import (
    BRASS,
    BRASS_DK,
    BRASS_LT,
    GOLD,
    INK,
    PAPER_CREAM,
    PAPER_RIM,
    make_ellipse_shape,
    make_poly_shape,
    reverse_visual_children,
)

S2_PREVIEW_ASSET_NAMES = {
    "s2_head_pelican_monocle",
    "s2_head_walrus_oil_baron",
    "s2_head_clockwork_automaton",
}

S2_PREVIEW_ENUM_NAMES = {"Season2HeadPreviewKind", "Season2EmotePreviewKind"}
S2_PREVIEW_PROP_NAMES = {"s2HeadPreview", "s2EmotePreview", "s2EmoteReverse"}
S2_PREVIEW_LAYER_NAMES = {"V14Season2HeadPreviewLayer", "V14Season2EmotePreviewLayer"}
S2_PREVIEW_NODE_NAMES = {"V14Season2HeadPreviewRoot", "V14Season2HeadHideBaseWrap"}
S2_PREVIEW_ANIM_PREFIX = "v14_s2_"

S2_EMOTES: dict[str, dict] = {
    "s2_gavel_juggle": {
        "label": "Gavel Juggle Triumph",
        "duration": 72,
        "tracks": {
            ("BodyRoot", "x"): [(0, 0.0), (18, -14.0), (36, 12.0), (54, -8.0), (72, 0.0)],
            ("BodyRoot", "y"): [(0, 796.0), (12, 780.0), (24, 804.0), (36, 782.0), (54, 806.0), (72, 796.0)],
            ("BodyRoot", "scaleX"): [(0, 1.00), (12, 0.94), (24, 1.06), (36, 0.94), (54, 1.07), (72, 1.00)],
            ("BodyRoot", "scaleY"): [(0, 1.00), (12, 1.07), (24, 0.94), (36, 1.06), (54, 0.93), (72, 1.00)],
            ("TorsoPivot", "y"): [(0, -328.0), (18, -334.0), (36, -320.0), (54, -334.0), (72, -328.0)],
            ("TorsoPivot", "rotation"): [(0, -0.06), (18, 0.16), (36, -0.22), (54, 0.14), (72, -0.06)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.08), (22, -0.28), (42, 0.34), (60, -0.24), (72, 0.08)],
            ("HeadPivot", "rotation"): [(0, -0.06), (18, 0.14), (36, -0.18), (54, 0.14), (72, -0.06)],
            ("HatPivot", "y"): [(0, -90.0), (18, -124.0), (36, -92.0), (54, -118.0), (72, -90.0)],
            ("HatPivot", "rotation"): [(0, 0.04), (18, 0.24), (36, -0.22), (54, 0.20), (72, 0.04)],
            ("L_Shoulder", "rotation"): [(0, 2.24), (18, 3.02), (36, 2.12), (54, 2.94), (72, 2.24)],
            ("L_ElbowA", "rotation"): [(0, -0.32), (18, -0.74), (36, -0.26), (54, -0.68), (72, -0.32)],
            ("R_Shoulder", "rotation"): [(0, 0.88), (18, -0.78), (36, 0.96), (54, -0.68), (72, 0.88)],
            ("R_ElbowA", "rotation"): [(0, 0.32), (18, 0.72), (36, 0.24), (54, 0.64), (72, 0.32)],
            ("L_Hip", "rotation"): [(0, 1.56), (18, 1.92), (36, 1.48), (54, 1.84), (72, 1.56)],
            ("L_KneeA", "rotation"): [(0, -0.08), (18, -0.46), (36, 0.04), (54, -0.36), (72, -0.08)],
            ("R_Hip", "rotation"): [(0, 1.58), (18, 1.24), (36, 1.66), (54, 1.32), (72, 1.58)],
            ("R_KneeA", "rotation"): [(0, 0.06), (18, 0.04), (36, -0.38), (54, 0.08), (72, 0.06)],
        },
    },
    "s2_filibuster_meltdown": {
        "label": "Filibuster Meltdown",
        "duration": 60,
        "tracks": {
            ("BodyRoot", "x"): [(0, 0.0), (10, -16.0), (20, 16.0), (32, -18.0), (46, 12.0), (60, 0.0)],
            ("BodyRoot", "y"): [(0, 796.0), (10, 816.0), (22, 784.0), (34, 818.0), (48, 790.0), (60, 796.0)],
            ("BodyRoot", "scaleX"): [(0, 1.00), (10, 1.11), (22, 0.91), (34, 1.12), (48, 0.94), (60, 1.00)],
            ("BodyRoot", "scaleY"): [(0, 1.00), (10, 0.89), (22, 1.10), (34, 0.88), (48, 1.07), (60, 1.00)],
            ("TorsoPivot", "y"): [(0, -328.0), (10, -314.0), (24, -334.0), (36, -312.0), (60, -328.0)],
            ("TorsoPivot", "rotation"): [(0, 0.04), (10, 0.24), (22, -0.22), (34, 0.26), (48, -0.14), (60, 0.04)],
            ("TorsoTailsBackPivot", "rotation"): [(0, -0.04), (14, -0.34), (28, 0.34), (42, -0.32), (60, -0.04)],
            ("HeadPivot", "rotation"): [(0, 0.06), (10, -0.22), (22, 0.24), (34, -0.24), (48, 0.16), (60, 0.06)],
            ("HatPivot", "y"): [(0, -92.0), (12, -134.0), (24, -104.0), (36, -138.0), (60, -92.0)],
            ("HatPivot", "rotation"): [(0, 0.04), (12, -0.32), (24, 0.30), (36, -0.34), (60, 0.04)],
            ("L_Shoulder", "rotation"): [(0, 2.34), (10, 3.06), (22, 1.94), (34, 3.08), (48, 2.02), (60, 2.34)],
            ("L_ElbowA", "rotation"): [(0, -0.36), (10, -0.78), (22, -0.22), (34, -0.82), (48, -0.24), (60, -0.36)],
            ("R_Shoulder", "rotation"): [(0, 0.78), (10, -0.78), (22, 1.18), (34, -0.82), (48, 1.10), (60, 0.78)],
            ("R_ElbowA", "rotation"): [(0, 0.34), (10, 0.78), (22, 0.20), (34, 0.80), (48, 0.22), (60, 0.34)],
            ("L_Hip", "rotation"): [(0, 1.58), (10, 1.94), (22, 1.36), (34, 1.96), (48, 1.40), (60, 1.58)],
            ("L_KneeA", "rotation"): [(0, -0.06), (10, -0.52), (22, 0.08), (34, -0.54), (48, 0.06), (60, -0.06)],
            ("R_Hip", "rotation"): [(0, 1.54), (10, 1.20), (22, 1.78), (34, 1.18), (48, 1.74), (60, 1.54)],
            ("R_KneeA", "rotation"): [(0, 0.06), (10, 0.50), (22, -0.08), (34, 0.52), (48, -0.06), (60, 0.06)],
        },
    },
    "s2_molasses_tango": {
        "label": "Pier Nine Molasses Tango",
        "duration": 84,
        "tracks": {
            ("BodyRoot", "x"): [(0, -18.0), (21, 14.0), (42, 24.0), (63, -8.0), (84, -18.0)],
            ("BodyRoot", "y"): [(0, 800.0), (21, 786.0), (42, 816.0), (63, 788.0), (84, 800.0)],
            ("BodyRoot", "scaleX"): [(0, 1.04), (21, 0.94), (42, 1.09), (63, 0.95), (84, 1.04)],
            ("BodyRoot", "scaleY"): [(0, 0.96), (21, 1.07), (42, 0.91), (63, 1.06), (84, 0.96)],
            ("TorsoPivot", "y"): [(0, -326.0), (21, -334.0), (42, -312.0), (63, -332.0), (84, -326.0)],
            ("TorsoPivot", "rotation"): [(0, -0.14), (21, 0.12), (42, -0.34), (63, 0.18), (84, -0.14)],
            ("TorsoTailsBackPivot", "rotation"): [(0, 0.22), (26, -0.24), (48, 0.44), (68, -0.28), (84, 0.22)],
            ("HeadPivot", "rotation"): [(0, 0.12), (21, -0.14), (42, 0.24), (63, -0.18), (84, 0.12)],
            ("HatPivot", "y"): [(0, -90.0), (21, -104.0), (42, -96.0), (63, -108.0), (84, -90.0)],
            ("HatPivot", "rotation"): [(0, -0.12), (21, 0.18), (42, -0.28), (63, 0.20), (84, -0.12)],
            ("L_Shoulder", "rotation"): [(0, 2.86), (21, 2.18), (42, 2.98), (63, 1.98), (84, 2.86)],
            ("L_ElbowA", "rotation"): [(0, -0.58), (21, -0.28), (42, -0.74), (63, -0.22), (84, -0.58)],
            ("R_Shoulder", "rotation"): [(0, -0.46), (21, 1.06), (42, -0.72), (63, 0.92), (84, -0.46)],
            ("R_ElbowA", "rotation"): [(0, 0.48), (21, 0.22), (42, 0.68), (63, 0.28), (84, 0.48)],
            ("L_Hip", "rotation"): [(0, 1.96), (21, 1.44), (42, 2.08), (63, 1.38), (84, 1.96)],
            ("L_KneeA", "rotation"): [(0, -0.48), (21, 0.04), (42, -0.62), (63, 0.06), (84, -0.48)],
            ("R_Hip", "rotation"): [(0, 1.24), (21, 1.78), (42, 1.12), (63, 1.84), (84, 1.24)],
            ("R_KneeA", "rotation"): [(0, 0.04), (21, -0.44), (42, 0.08), (63, -0.46), (84, 0.04)],
        },
    },
}


def strip_v14_season2_preview(
    root: ET.Element,
    candidate_ab: ET.Element,
    find_by_name,
    find_parent,
) -> None:
    """Cleanly strips all preview-gated Season 2 concept elements so shipping builds stay 100% pure."""
    for ch in list(root):
        if ch.tag == "ImageAsset" and ch.get("name", "") in S2_PREVIEW_ASSET_NAMES:
            root.remove(ch)
        elif ch.tag == "DataEnumCustom" and ch.get("name", "") in S2_PREVIEW_ENUM_NAMES:
            root.remove(ch)

    try:
        cand_vm = find_by_name(root, "ViewModel", "CandidateVM")
        cand_inst = cand_vm.find("ViewModelInstance")
        drop_ids: set[str] = set()
        for ch in list(cand_vm):
            if ch.get("name", "") in S2_PREVIEW_PROP_NAMES:
                if ch.get("id"):
                    drop_ids.add(ch.get("id"))  # type: ignore[arg-type]
                cand_vm.remove(ch)
        if cand_inst is not None:
            for ch in list(cand_inst):
                if ch.get("name", "") in S2_PREVIEW_PROP_NAMES or ch.get("viewModelPropertyId") in drop_ids:
                    cand_inst.remove(ch)
    except Exception:
        pass

    for wrap in [el for el in candidate_ab.iter("Node") if el.get("name") == "V14Season2HeadHideBaseWrap"]:
        parent = find_parent(candidate_ab, wrap)
        idx = list(parent).index(wrap)
        kids = list(wrap)
        for ch in kids:
            wrap.remove(ch)
        parent.remove(wrap)
        for off, ch in enumerate(kids):
            parent.insert(idx + off, ch)

    for nd in [el for el in candidate_ab.iter("Node") if el.get("name") == "V14Season2HeadPreviewRoot"]:
        find_parent(candidate_ab, nd).remove(nd)

    sm = candidate_ab.find("StateMachine")
    if sm is not None:
        for layer in list(sm.findall("StateMachineLayer")):
            if layer.get("name", "") in S2_PREVIEW_LAYER_NAMES:
                sm.remove(layer)

    for an in list(candidate_ab.findall("LinearAnimation")):
        if an.get("name", "").startswith(S2_PREVIEW_ANIM_PREFIX):
            candidate_ab.remove(an)


def _make_gear(parent: ET.Element, name: str, x: float, y: float, r: float, teeth: int, ids) -> str:
    nd = ET.SubElement(parent, "Node", {"x": f"{x:.1f}", "y": f"{y:.1f}", "rotation": "0.0", "name": name, "id": ids.next()})
    pts: list[tuple[float, float]] = []
    ir = r * 0.72
    step = (2.0 * math.pi) / teeth
    for t in range(teeth):
        a0 = t * step
        for frac, rad in ((0.08, ir), (0.24, r), (0.52, r), (0.68, ir)):
            ang = a0 + frac * step
            pts.append((math.cos(ang) * rad, math.sin(ang) * rad))
    make_poly_shape(nd, f"{name}T", pts, ids, fill=BRASS_LT, stroke=INK, stroke_w=1.4)
    make_ellipse_shape(nd, f"{name}H", r * 0.7, r * 0.7, ids, fill=BRASS_DK, stroke=INK, stroke_w=1.1)
    make_ellipse_shape(nd, f"{name}P", r * 0.34, r * 0.34, ids, fill=PAPER_RIM, stroke=INK, stroke_w=0.9)
    reverse_visual_children(nd)
    return nd.get("id")  # type: ignore[return-value]


def apply_v14_season2_preview(
    *,
    root: ET.Element,
    candidate_ab: ET.Element,
    cand_vm: ET.Element,
    cand_inst: ET.Element,
    cand_rm_prop: str,
    ids,
    find_by_name,
    make_transition,
    make_vm_cond,
    add_double_track,
    rewrite_anim_tracks,
) -> None:
    """Preview-only hook (--include-season2-concepts) mounting 3 Season 2 heads + 3 bidirectional emotes."""
    sm = candidate_ab.find("StateMachine")
    assert sm is not None
    cand_vm_id = cand_vm.get("id")
    assert cand_vm_id

    # 1. Register preview head ImageAssets from ../season2_previews/heads/
    img_insert_idx = max((i for i, c in enumerate(list(root)) if c.tag == "ImageAsset"), default=0) + 1
    head_assets: dict[str, str] = {}
    for key, fname in (
        ("pelican_monocle", "../season2_previews/heads/s2_head_pelican_monocle.webp"),
        ("walrus_oil_baron", "../season2_previews/heads/s2_head_walrus_oil_baron.webp"),
        ("clockwork_automaton", "../season2_previews/heads/s2_head_clockwork_automaton.webp"),
    ):
        aid = ids.next()
        root.insert(img_insert_idx, ET.Element("ImageAsset", {"file": fname, "name": f"s2_head_{key}", "id": aid}))
        img_insert_idx += 1
        head_assets[key] = aid

    # 2. Add preview enums & properties on CandidateVM
    h_en_id = ids.next()
    h_en = ET.Element("DataEnumCustom", {"name": "Season2HeadPreviewKind", "id": h_en_id})
    h_vals: dict[str, str] = {}
    for k in ("none", "pelican_monocle", "walrus_oil_baron", "clockwork_automaton"):
        vid = ids.next()
        ET.SubElement(h_en, "DataEnumValue", {"key": k, "value": k, "id": vid})
        h_vals[k] = vid
    root.insert(1, h_en)

    h_prop_id = ids.next()
    ET.SubElement(cand_vm, "ViewModelPropertyEnumCustom", {"enumId": h_en_id, "name": "s2HeadPreview", "id": h_prop_id})
    ET.SubElement(cand_inst, "ViewModelInstanceEnum", {"viewModelPropertyId": h_prop_id, "propertyValue": h_vals["none"], "name": "s2HeadPreview", "id": ids.next()})

    e_en_id = ids.next()
    e_en = ET.Element("DataEnumCustom", {"name": "Season2EmotePreviewKind", "id": e_en_id})
    e_vals: dict[str, str] = {}
    for k in ("none", *S2_EMOTES.keys()):
        vid = ids.next()
        ET.SubElement(e_en, "DataEnumValue", {"key": k, "value": k, "id": vid})
        e_vals[k] = vid
    root.insert(1, e_en)

    e_prop_id = ids.next()
    ET.SubElement(cand_vm, "ViewModelPropertyEnumCustom", {"enumId": e_en_id, "name": "s2EmotePreview", "id": e_prop_id})
    ET.SubElement(cand_inst, "ViewModelInstanceEnum", {"viewModelPropertyId": e_prop_id, "propertyValue": e_vals["none"], "name": "s2EmotePreview", "id": ids.next()})

    rev_prop_id = ids.next()
    ET.SubElement(cand_vm, "ViewModelPropertyBoolean", {"name": "s2EmoteReverse", "id": rev_prop_id})
    ET.SubElement(cand_inst, "ViewModelInstanceBoolean", {"viewModelPropertyId": rev_prop_id, "propertyValue": "false", "name": "s2EmoteReverse", "id": ids.next()})

    # 3. Wrap existing HeadBreath contents to hide base head cleanly when a Season 2 preview head is active
    head_breath = find_by_name(candidate_ab, "Node", "HeadBreath")
    orig_kids = list(head_breath)
    hide_wrap = ET.Element("Node", {"opacity": "1.0", "name": "V14Season2HeadHideBaseWrap", "id": ids.next()})
    for ch in orig_kids:
        if ch.get("name") in ("HatPivot", "HatPopOffset", "FXSpeciesOffset"):
            continue
        head_breath.remove(ch)
        hide_wrap.append(ch)
    head_breath.append(hide_wrap)
    hide_wrap_id = hide_wrap.get("id")

    s2_root = ET.Element("Node", {"x": "-8.0", "y": "-24.0", "name": "V14Season2HeadPreviewRoot", "id": ids.next()})
    s2_nodes: dict[str, str] = {}
    placements = {
        "pelican_monocle": (-14.0, 2.0, 0.84),
        "walrus_oil_baron": (-6.0, 18.0, 0.84),
        "clockwork_automaton": (-2.0, 0.0, 0.82),
    }
    gear_ids: list[str] = []
    for k, (px, py, sc) in placements.items():
        nd = ET.SubElement(s2_root, "Node", {"x": f"{px:.1f}", "y": f"{py:.1f}", "scaleX": f"{sc:.2f}", "scaleY": f"{sc:.2f}", "opacity": "0.0", "name": f"V14S2Head_{k}", "id": ids.next()})
        ET.SubElement(nd, "Image", {"x": "0", "y": "0", "assetId": head_assets[k], "name": f"V14S2Img_{k}", "id": ids.next()})
        if k == "clockwork_automaton":
            g1 = _make_gear(nd, "S2AutoGear1", 56.0, -48.0, 18.0, 8, ids)
            g2 = _make_gear(nd, "S2AutoGear2", 78.0, -24.0, 12.5, 6, ids)
            gear_ids.extend([g1, g2])
        s2_nodes[k] = nd.get("id")  # type: ignore[assignment]
    # Insert preview heads right before hide_wrap so HatPivot & FXSpeciesOffset still layer ON TOP!
    head_breath.insert(list(head_breath).index(hide_wrap), s2_root)

    # Wire V14Season2HeadPreviewLayer
    hl = ET.SubElement(sm, "StateMachineLayer", {"name": "V14Season2HeadPreviewLayer", "id": ids.next()})
    h_en_st = ET.SubElement(hl, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    h_any = ET.SubElement(hl, "AnyState", {"x": "0", "y": "-140", "id": ids.next()})
    ET.SubElement(hl, "ExitState", {"x": "700", "y": "-140", "id": ids.next()})
    h_bind = f"{cand_vm_id}-{h_prop_id}"
    rm_bind = f"{cand_vm_id}-{cand_rm_prop}"
    first_hst = None
    for idx_k, k in enumerate(("none", "pelican_monocle", "walrus_oil_baron", "clockwork_automaton")):
        an = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "60", "loopValue": "loop", "name": f"v14_s2_head_{k}", "id": ids.next()})
        add_double_track(an, hide_wrap_id, 18, [(0, 1.0 if k == "none" else 0.0, "hold", None)], ids)
        for sk, sid in s2_nodes.items():
            add_double_track(an, sid, 18, [(0, 1.0 if sk == k else 0.0, "hold", None)], ids)
        if k == "clockwork_automaton" and len(gear_ids) == 2:
            add_double_track(an, gear_ids[0], 15, [(0, 0.0, "linear", None), (60, 1.5708, "linear", None)], ids)
            add_double_track(an, gear_ids[1], 15, [(0, 0.0, "linear", None), (60, -2.0944, "linear", None)], ids)
        st = ET.SubElement(hl, "AnimationState", {"x": str(140 + idx_k * 160), "y": "0", "animationId": an.get("id"), "id": ids.next()})
        if first_hst is None:
            first_hst = st.get("id")
        tr = make_transition(h_any, st.get("id"), ids, duration=0)
        make_vm_cond(tr, h_bind, ids, enum_val_id=h_vals[k])
    make_transition(h_en_st, first_hst, ids, duration=0)

    # 4. Wire 3 Bidirectional Season 2 Emotes (forward speed=1 + reverse speed=-1 + RM static!)
    el = ET.SubElement(sm, "StateMachineLayer", {"name": "V14Season2EmotePreviewLayer", "id": ids.next()})
    e_en_st = ET.SubElement(el, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    e_any = ET.SubElement(el, "AnyState", {"x": "0", "y": "-160", "id": ids.next()})
    ET.SubElement(el, "ExitState", {"x": "840", "y": "-160", "id": ids.next()})

    an_none = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "v14_s2_emote_none", "id": ids.next()})
    st_none = ET.SubElement(el, "AnimationState", {"x": "140", "y": "0", "animationId": an_none.get("id"), "id": ids.next()})
    make_transition(e_en_st, st_none.get("id"), ids, duration=0)

    e_bind = f"{cand_vm_id}-{e_prop_id}"
    rev_bind = f"{cand_vm_id}-{rev_prop_id}"
    tr_none = make_transition(e_any, st_none.get("id"), ids, duration=0)
    make_vm_cond(tr_none, e_bind, ids, enum_val_id=e_vals["none"])
    tr_rm = make_transition(e_any, st_none.get("id"), ids, duration=0)
    make_vm_cond(tr_rm, rm_bind, ids, bool_val=True)

    prop_keys = {"x": 13, "y": 14, "rotation": 15, "scaleX": 16, "scaleY": 17}
    name_to_id = {
        el.get("name"): el.get("id")
        for el in candidate_ab.iter()
        if el.tag in ("Node", "RootBone", "Bone") and el.get("name") and el.get("id")
    }
    for idx_e, (ekey, cfg) in enumerate(S2_EMOTES.items()):
        an = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": str(cfg["duration"]), "loopValue": "loop", "name": f"v14_s2_{ekey}", "id": ids.next()})
        for (nm, prop), pts in cfg["tracks"].items():
            oid = name_to_id.get(nm)
            pkey = prop_keys.get(prop)
            assert oid and pkey, f"Missing target {nm}.{prop}"
            seq = [
                (f, v, "cubic" if i < len(pts) - 1 else "linear", (0.25, 0.0, 0.45, 1.0) if i < len(pts) - 1 else None)
                for i, (f, v) in enumerate(pts)
            ]
            add_double_track(an, oid, pkey, seq, ids)
        st_fwd = ET.SubElement(el, "AnimationState", {"x": str(320 + idx_e * 170), "y": "0", "animationId": an.get("id"), "id": ids.next()})
        st_rev = ET.SubElement(el, "AnimationState", {"x": str(320 + idx_e * 170), "y": "140", "animationId": an.get("id"), "speed": "-1", "id": ids.next()})

        tr_f = make_transition(e_any, st_fwd.get("id"), ids, duration=0)
        make_vm_cond(tr_f, e_bind, ids, enum_val_id=e_vals[ekey])
        make_vm_cond(tr_f, rev_bind, ids, bool_val=False)
        make_vm_cond(tr_f, rm_bind, ids, bool_val=False)

        tr_r = make_transition(e_any, st_rev.get("id"), ids, duration=0)
        make_vm_cond(tr_r, e_bind, ids, enum_val_id=e_vals[ekey])
        make_vm_cond(tr_r, rev_bind, ids, bool_val=True)
        make_vm_cond(tr_r, rm_bind, ids, bool_val=False)

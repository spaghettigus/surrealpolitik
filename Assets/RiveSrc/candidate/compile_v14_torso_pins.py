#!/usr/bin/env python3
"""v13.1 — Torso Split-Pin Articulation & Extreme-Emote Seam Cohesion (`compile_v14_torso_pins.py`).

Upgrades all 4 tailored base outfits (`morning_coat`, `velvet_cape`, `opera_tux`, `brass_vest`)
so the torso matches the v13 rigid split-pin paper-cutout limbs as authentic brass-pinned
1920s broadsheet plates with ZERO waist/hip/shoulder seam gaps across `lanky`/`classic`/`stout`
and all 19 emotes (`speakeasy_shimmy`, `champagne_pop`, `vaudeville_cane_bow`, `inaugural_salute`,
`dramatic_faint`, etc.):

  1. Articulated Brass Split-Pin Torso Plates (`V14TorsoPlates_*`):
       - Tarnished antique brass collar/lapel plate brads (`BrassPin_Torso_CollarL/R`) and waist
         coat-tail hinge brads (`BrassPin_Torso_WaistL/R`) mounted per base outfit (never floating
         over novelty Wave 2B/2C outfits `sandwich_board`/`pork_barrel`/`bank_vault_chest`).
       - Rounded broadsheet Waist-Pelvis Overlap Bridge Tongue (`V14WaistBridge_*`) tucked behind
         each base torso front, sealing the waist-to-pelvis seam across deep bends
         (`vaudeville_cane_bow`, `dramatic_faint`) on all 3 body builds (`lanky`/`classic`/`stout`)
         and binding cleanly to `outfitTint`.
  2. Articulated Hinged Coat-Tail / Cape / Skirt Flare Wings (`V14TailWingL_*`, `V14TailWingR_*`):
       - Hinged left & right broadsheet coat-tail / velvet-cape flare plates inside `OutfitTails_*`
         (with 2px `#F5EEDF` Option A cream rims, dip-pen pleat ink lines, brass waist hinge pins,
         and `outfitTint` binding) that splay dramatically outward on pinned hinges during dances,
         celebrations, bows, and faints via disjoint `V14TorsoPlatesLayer` (0.0000% RM drift!).
  3. Hinged Front Lapel-Flap Breathing & Raise Lift (`V14LapelFlapHinge` wrapping
     `OutfitLapelFlapSolo`): subtle secondary cutout flap articulation over raised shoulders.
"""

from __future__ import annotations

import xml.etree.ElementTree as ET

from compile_vector_face_v9 import make_brass_brad
from subrigs.contract import (
    INK,
    INK_SOFT,
    PAPER_RIM,
    make_poly_shape,
    reverse_visual_children,
)

V14_TORSO_LAYER_NAME = "V14TorsoPlatesLayer"
V14_TORSO_ANIM_NAMES: set[str] = {
    "v14_torso_idle",
    "v14_torso_active",
    "v14_torso_flare",
    "v14_torso_shock",
    "v14_torso_rm",
}
V14_TORSO_WRAP_NAME = "V14LapelFlapHinge"
V14_TORSO_PREFIXES = (
    "V14TorsoPins_",
    "V14WaistBridge_",
    "V14TailWingL_",
    "V14TailWingR_",
)

# Per-outfit authentic archival broadsheet fabric colors & tailored coat-tail / cape flare silhouettes
OUTFIT_TAIL_SPECS: dict[str, dict] = {
    "morning_coat": {
        "fill": "FF2B4E38",
        "shade": "FF1F3828",
        "bridge_fill": "FF262A2C",
        "collar_pins": [(-36.0, -86.0), (34.0, -84.0)],
        "waist_pins": [(-46.0, 44.0), (34.0, 46.0)],
        "tail_l_pivot": (-40.0, 38.0),
        "tail_r_pivot": (36.0, 38.0),
        "tail_l_pts": [(4, -6), (-26, 2), (-36, 56), (-10, 68), (8, 40)],
        "tail_r_pts": [(-4, -6), (26, 2), (38, 56), (12, 68), (-8, 40)],
    },
    "velvet_cape": {
        "fill": "FF3D2442",
        "shade": "FF29162D",
        "bridge_fill": "FF28222C",
        "collar_pins": [(-40.0, -88.0), (38.0, -86.0)],
        "waist_pins": [(-52.0, 42.0), (46.0, 44.0)],
        "tail_l_pivot": (-46.0, 28.0),
        "tail_r_pivot": (44.0, 28.0),
        "tail_l_pts": [(6, -12), (-36, 4), (-52, 96), (-14, 108), (10, 64)],
        "tail_r_pts": [(-6, -12), (38, 4), (54, 96), (16, 108), (-10, 64)],
    },
    "opera_tux": {
        "fill": "FF1B253A",
        "shade": "FF111828",
        "bridge_fill": "FF1B202C",
        "collar_pins": [(-34.0, -88.0), (30.0, -86.0)],
        "waist_pins": [(-38.0, 46.0), (30.0, 46.0)],
        "tail_l_pivot": (-34.0, 40.0),
        "tail_r_pivot": (32.0, 40.0),
        "tail_l_pts": [(4, -6), (-22, 4), (-30, 74), (-8, 84), (6, 44)],
        "tail_r_pts": [(-4, -6), (22, 4), (32, 74), (10, 84), (-6, 44)],
    },
    "brass_vest": {
        "fill": "FF644B36",
        "shade": "FF493524",
        "bridge_fill": "FF3D2E22",
        "collar_pins": [(-38.0, -88.0), (36.0, -86.0)],
        "waist_pins": [(-48.0, 44.0), (38.0, 46.0)],
        "tail_l_pivot": (-42.0, 38.0),
        "tail_r_pivot": (38.0, 38.0),
        "tail_l_pts": [(4, -6), (-28, 4), (-38, 66), (-12, 78), (8, 44)],
        "tail_r_pts": [(-4, -6), (28, 4), (40, 66), (14, 78), (-8, 44)],
    },
}


def _add_bound_tint_poly(
    parent: ET.Element,
    name: str,
    pts: list[tuple[float, float]],
    bind_path: str,
    opacity: float,
    ids,
) -> None:
    sh = ET.SubElement(
        parent,
        "Shape",
        {"blendModeValue": "color", "opacity": f"{opacity:.2f}", "name": name, "id": ids.next()},
    )
    pp = ET.SubElement(sh, "PointsPath", {"isClosed": "true", "isClockwise": "true", "name": f"{name}P", "id": ids.next()})
    for px, py in pts:
        ET.SubElement(pp, "StraightVertex", {"x": f"{px:.1f}", "y": f"{py:.1f}", "id": ids.next()})
    fl = ET.SubElement(sh, "Fill", {"name": "Fill", "id": ids.next()})
    sc = ET.SubElement(fl, "SolidColor", {"colorValue": "00FFFFFF", "name": "C", "id": ids.next()})
    ET.SubElement(sc, "DataBindContext", {"sourcePathIds": bind_path, "propertyKey": "37", "id": ids.next()})


def strip_v14_torso_pins(
    candidate_ab: ET.Element,
    find_parent,
) -> None:
    """Idempotently removes all v13.1 torso split-pin plates, tail flare wings, hinge wrapper & layer."""
    for wrap in [el for el in candidate_ab.iter("Node") if el.get("name") == V14_TORSO_WRAP_NAME]:
        parent = find_parent(candidate_ab, wrap)
        idx = list(parent).index(wrap)
        kids = list(wrap)
        for ch in kids:
            wrap.remove(ch)
        parent.remove(wrap)
        for off, ch in enumerate(kids):
            parent.insert(idx + off, ch)

    for nd in [el for el in candidate_ab.iter("Node") if el.get("name", "").startswith(V14_TORSO_PREFIXES)]:
        find_parent(candidate_ab, nd).remove(nd)

    sm = candidate_ab.find("StateMachine")
    if sm is not None:
        for layer in list(sm.findall("StateMachineLayer")):
            if layer.get("name") == V14_TORSO_LAYER_NAME:
                sm.remove(layer)

    for an in list(candidate_ab.findall("LinearAnimation")):
        if an.get("name") in V14_TORSO_ANIM_NAMES:
            candidate_ab.remove(an)


def apply_v14_torso_pins(
    *,
    candidate_ab: ET.Element,
    cand_vm: ET.Element,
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
    outfit_tint_id = find_by_name(cand_vm, "ViewModelPropertyColor", "outfitTint").get("id")
    assert outfit_tint_id
    outfit_tint_path = f"{cand_vm_id}-{outfit_tint_id}"

    # 1. Wrap OutfitLapelFlapSolo in hinged flap node for subtle secondary broadsheet plate lift
    flap_solo = find_by_name(candidate_ab, "Solo", "OutfitLapelFlapSolo")
    flap_parent = find_parent(candidate_ab, flap_solo)
    flap_idx = list(flap_parent).index(flap_solo)
    flap_parent.remove(flap_solo)
    flap_hinge = ET.Element(
        "Node",
        {"x": "0.0", "y": "0.0", "rotation": "0.0", "scaleX": "1.0", "scaleY": "1.0", "name": V14_TORSO_WRAP_NAME, "id": ids.next()},
    )
    flap_hinge.append(flap_solo)
    flap_parent.insert(flap_idx, flap_hinge)
    flap_hinge_id = flap_hinge.get("id")
    assert flap_hinge_id

    tail_l_ids: list[str] = []
    tail_r_ids: list[str] = []

    for outfit_id, sp in OUTFIT_TAIL_SPECS.items():
        # 2a. Front torso plate brass brads (collar-plate + waist-hinge pins) + Waist-Pelvis seam bridge
        front_nd = find_by_name(candidate_ab, "Node", f"OutfitFront_{outfit_id}")

        pins_nd = ET.Element("Node", {"x": "0.0", "y": "0.0", "name": f"V14TorsoPins_{outfit_id}", "id": ids.next()})
        for idx_c, (cx, cy) in enumerate(sp["collar_pins"]):
            make_brass_brad(pins_nd, f"BrassPin_Collar_{outfit_id}_{idx_c}", ids, diameter=7.6, x=cx, y=cy, rotation=0.35 if idx_c == 0 else -0.35)
        for idx_w, (wx, wy) in enumerate(sp["waist_pins"]):
            make_brass_brad(pins_nd, f"BrassPin_Waist_{outfit_id}_{idx_w}", ids, diameter=9.0, x=wx, y=wy, rotation=-0.25 if idx_w == 0 else 0.25)
        # Insert pins at index 0 so gleaming brass split-pins sit cleanly ON TOP of the front jacket plate!
        front_nd.insert(0, pins_nd)

        # Rounded archival waist-pelvis bridge tongue mounted inside OutfitPelvis_* (strictly BEHIND
        # TorsoPivot AND BEHIND RightLegRig/LeftLegRig!) — seals waist-to-pelvis daylight slivers
        # on deep bends (`vaudeville_cane_bow`, `dramatic_faint`) with ZERO apron over the trousers!
        pelvis_nd = find_by_name(candidate_ab, "Node", f"OutfitPelvis_{outfit_id}")
        bridge_nd = ET.Element("Node", {"x": "0.0", "y": "-64.0", "name": f"V14WaistBridge_{outfit_id}", "id": ids.next()})
        bridge_pts = [(-44.0, -24.0), (44.0, -24.0), (46.0, 12.0), (26.0, 18.0), (-26.0, 18.0), (-46.0, 12.0)]
        make_poly_shape(bridge_nd, f"V14BridgeFill_{outfit_id}", bridge_pts, ids, fill=sp["bridge_fill"], stroke=INK, stroke_w=1.6)
        _add_bound_tint_poly(bridge_nd, f"V14BridgeTint_{outfit_id}", bridge_pts, outfit_tint_path, 0.56, ids)
        reverse_visual_children(bridge_nd)
        pelvis_nd.append(bridge_nd)

        # 2b. Articulated Left & Right Hinged Coat-Tail / Cape Flare Plates inside OutfitTails_*!
        tails_nd = find_by_name(candidate_ab, "Node", f"OutfitTails_{outfit_id}")
        for side, piv_key, pts_key, dest_list in (
            ("L", "tail_l_pivot", "tail_l_pts", tail_l_ids),
            ("R", "tail_r_pivot", "tail_r_pts", tail_r_ids),
        ):
            px, py = sp[piv_key]
            pts = sp[pts_key]
            rim_pts = [(x * 1.09, y * 1.06) for x, y in pts]
            wn = ET.Element(
                "Node",
                {"x": f"{px:.1f}", "y": f"{py:.1f}", "rotation": "0.0", "scaleX": "1.0", "scaleY": "1.0", "name": f"V14TailWing{side}_{outfit_id}", "id": ids.next()},
            )
            make_poly_shape(wn, f"V14TWRim_{side}_{outfit_id}", rim_pts, ids, fill=PAPER_RIM)
            make_poly_shape(wn, f"V14TWFill_{side}_{outfit_id}", pts, ids, fill=sp["fill"], stroke=INK, stroke_w=1.9)
            # Inner engraved pleat shade fold line for authentic 1920s paper-cutout depth
            mid_x = sum(x for x, _ in pts) / len(pts)
            max_y = max(y for _, y in pts)
            make_poly_shape(wn, f"V14TWFold_{side}_{outfit_id}", [(mid_x * 0.45, 8.0), (mid_x * 0.92, max_y * 0.84)], ids, closed=False, stroke=sp["shade"], stroke_w=2.4)
            make_poly_shape(wn, f"V14TWHatch_{side}_{outfit_id}", [(mid_x * 0.30, 12.0), (mid_x * 0.82, max_y * 0.78)], ids, closed=False, stroke=INK_SOFT, stroke_w=1.1)
            _add_bound_tint_poly(wn, f"V14TWTint_{side}_{outfit_id}", pts, outfit_tint_path, 0.66, ids)
            make_brass_brad(wn, f"V14TWPin_{side}_{outfit_id}", ids, diameter=8.0, x=0.0, y=0.0, rotation=0.22 if side == "L" else -0.22)
            reverse_visual_children(wn)
            # Place hinged flare wings BEHIND static center tails image (append) so they flare smoothly out the sides!
            tails_nd.append(wn)
            dest_list.append(wn.get("id"))  # type: ignore[arg-type]

    # 3. Build Disjoint StateMachineLayer `V14TorsoPlatesLayer` (0.0000% RM drift!)
    def make_torso_anim(
        name: str,
        dur: int,
        loop: str,
        *,
        l_keys: list[tuple[int, float]],
        r_keys: list[tuple[int, float]],
        flap_keys: list[tuple[int, float]],
        cubic: tuple[float, float, float, float] | None = (0.3, 0, 0.5, 1),
    ) -> ET.Element:
        a = ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": str(dur), "loopValue": loop, "name": name, "id": ids.next()})
        interp = "hold" if cubic is None else "cubic"
        l_seq = [(f, v, interp if i < len(l_keys) - 1 else "linear", cubic if i < len(l_keys) - 1 else None) for i, (f, v) in enumerate(l_keys)]
        r_seq = [(f, v, interp if i < len(r_keys) - 1 else "linear", cubic if i < len(r_keys) - 1 else None) for i, (f, v) in enumerate(r_keys)]
        f_seq = [(f, v, interp if i < len(flap_keys) - 1 else "linear", cubic if i < len(flap_keys) - 1 else None) for i, (f, v) in enumerate(flap_keys)]
        if cubic is None:
            l_seq = [(f, v, "hold", None) for f, v in l_keys]
            r_seq = [(f, v, "hold", None) for f, v in r_keys]
            f_seq = [(f, v, "hold", None) for f, v in flap_keys]
        for lid in tail_l_ids:
            add_double_track(a, lid, 15, l_seq, ids)
        for rid in tail_r_ids:
            add_double_track(a, rid, 15, r_seq, ids)
        add_double_track(a, flap_hinge_id, 15, f_seq, ids)
        return a

    # Idle: gentle stately coat-tail breath settle
    a_idle = make_torso_anim(
        "v14_torso_idle", 96, "loop",
        l_keys=[(0, 0.04), (48, 0.09), (96, 0.04)],
        r_keys=[(0, -0.04), (48, -0.09), (96, -0.04)],
        flap_keys=[(0, 0.0), (48, -0.015), (96, 0.0)],
    )
    # Speaking / Smug: snappy orator skirt swing
    a_act = make_torso_anim(
        "v14_torso_active", 48, "loop",
        l_keys=[(0, 0.08), (16, 0.22), (32, 0.05), (48, 0.08)],
        r_keys=[(0, -0.08), (16, -0.05), (32, -0.22), (48, -0.08)],
        flap_keys=[(0, 0.0), (16, -0.032), (32, 0.022), (48, 0.0)],
        cubic=(0.22, 0, 0.42, 1),
    )
    # Victorious / Dancing: wide dramatic theatrical coat-tail / cape flare on pinned hinges!
    a_flare = make_torso_anim(
        "v14_torso_flare", 48, "loop",
        l_keys=[(0, 0.14), (12, 0.38), (24, 0.12), (36, 0.34), (48, 0.14)],
        r_keys=[(0, -0.14), (12, -0.12), (24, -0.38), (36, -0.32), (48, -0.14)],
        flap_keys=[(0, -0.01), (12, -0.055), (24, 0.035), (36, -0.045), (48, -0.01)],
        cubic=(0.20, 0, 0.38, 1),
    )
    # Shocked / Deadlock: alarmed outward recoil flare (dramatic_faint / kettle / shatter!)
    a_shk = make_torso_anim(
        "v14_torso_shock", 42, "loop",
        l_keys=[(0, 0.28), (14, 0.42), (28, 0.22), (42, 0.28)],
        r_keys=[(0, -0.28), (14, -0.42), (28, -0.22), (42, -0.28)],
        flap_keys=[(0, 0.03), (14, 0.06), (28, -0.02), (42, 0.03)],
        cubic=(0.18, 0, 0.35, 1),
    )
    # Reduce Motion Static: 0.0000% drift!
    a_rm = make_torso_anim(
        "v14_torso_rm", 6, "oneShot",
        l_keys=[(0, 0.05)],
        r_keys=[(0, -0.05)],
        flap_keys=[(0, 0.0)],
        cubic=None,
    )

    sm = candidate_ab.find("StateMachine")
    assert sm is not None
    layer = ET.SubElement(sm, "StateMachineLayer", {"name": V14_TORSO_LAYER_NAME, "id": ids.next()})
    st_en = ET.SubElement(layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    st_any = ET.SubElement(layer, "AnyState", {"x": "0", "y": "-160", "id": ids.next()})
    ET.SubElement(layer, "ExitState", {"x": "900", "y": "-160", "id": ids.next()})

    s_idle = ET.SubElement(layer, "AnimationState", {"x": "160", "y": "0", "animationId": a_idle.get("id"), "id": ids.next()})
    s_act = ET.SubElement(layer, "AnimationState", {"x": "340", "y": "0", "animationId": a_act.get("id"), "id": ids.next()})
    s_flare = ET.SubElement(layer, "AnimationState", {"x": "520", "y": "0", "animationId": a_flare.get("id"), "id": ids.next()})
    s_shk = ET.SubElement(layer, "AnimationState", {"x": "700", "y": "0", "animationId": a_shk.get("id"), "id": ids.next()})
    s_rm = ET.SubElement(layer, "AnimationState", {"x": "440", "y": "160", "animationId": a_rm.get("id"), "id": ids.next()})
    make_transition(st_en, s_idle.get("id"), ids, duration=0)

    pose_path = f"{cand_vm_id}-{cand_pose_prop}"
    rm_path = f"{cand_vm_id}-{cand_rm_prop}"
    tr_rm = make_transition(st_any, s_rm.get("id"), ids, duration=0)
    make_vm_cond(tr_rm, rm_path, ids, bool_val=True)

    for pkey, pvid in pose_value_ids.items():
        if pkey in ("victorious", "dancing"):
            dst = s_flare
        elif pkey in ("shocked", "deadlock"):
            dst = s_shk
        elif pkey in ("speaking", "smug"):
            dst = s_act
        else:
            dst = s_idle
        tr = make_transition(st_any, dst.get("id"), ids, duration=95)
        make_vm_cond(tr, pose_path, ids, enum_val_id=pvid)
        make_vm_cond(tr, rm_path, ids, bool_val=False)

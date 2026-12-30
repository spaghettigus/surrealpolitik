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

from collections import deque
import math
import xml.etree.ElementTree as ET
from pathlib import Path
from PIL import Image, ImageFilter

import compile_vector_face_v9 as v9face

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

# (id, label, scaleL, scaleR, localY, rotL, rotR) — tuned for crisp 200x220 Broadsheet Collage ears
V8_EARS = [
    ("boar_ears", "Boar Ears", 0.44, 0.44, -36.0, -0.04, 0.04),
    ("vulture_tufts", "Vulture Tufts", 0.50, 0.50, 6.0, 0.0, 0.0),
    ("octopus_frills", "Octopus Frills", 0.48, 0.48, 6.0, 0.0, 0.0),
    ("elephant_fans", "Elephant Fans", 0.58, 0.58, 6.0, 0.0, 0.0),
    ("human_ears", "Human Ears", 0.34, 0.34, 8.0, 0.0, 0.0),
    ("bear_ears", "Bear Ears", 0.40, 0.40, -40.0, -0.06, 0.06),
    ("donkey_ears", "Donkey Ears", 0.66, 0.66, -68.0, -0.26, 0.26),
    ("clockwork_antlers", "Clockwork Antlers", 0.56, 0.56, -28.0, -0.04, 0.04),
]

V8_EYES = [
    ("fleischer_pie", "1928 Pie-Cut", 1.0, 1.0),
    ("vanity_heavy", "Noir Half-Lid", 1.0, 1.0),
    ("tammany_schemer", "Ransom Cutout", 1.0, 1.0),
    ("vaudeville_starlet", "Vaudeville Starlet", 1.0, 1.0),
    ("unhinged_dada", "Dada Hypno-Manic", 1.0, 1.0),
]

V8_NOSES = [
    ("boar_snout", "Boar Snout", 0.40, -4.0, 2.0),
    ("vulture_beak", "Vulture Beak", 0.56, -22.0, 8.0),
    ("octopus_snub", "Octopus Snub", 0.25, 0.0, -2.0),
    ("elephant_trunk", "Elephant Trunk", 0.54, -26.0, 6.0),
    ("human_bulbous", "Human Bulbous", 0.26, 0.0, -2.0),
    ("bear_snout", "Bear Snout", 0.36, -2.0, 2.0),
    ("equine_nostrils", "Equine Nostrils", 0.42, -4.0, 2.0),
    ("gramophone_horn", "Gramophone Horn", 0.54, -28.0, 2.0),
]

V8_MOUTHS = [
    ("magnate_grin", "Ransom Grin", 1.0, 0.0, 0.0),
    ("gold_smirk", "Gold-Tooth Smirk", 1.0, 0.0, 0.0),
    ("donkey_buck", "Donkey Buck-Teeth", 1.0, 0.0, 0.0),
    ("octopus_tentacles", "Octopus Tentacles", 1.0, 0.0, 0.0),
    ("cigar_smirk", "Cigar Smirk", 1.0, 0.0, 0.0),
    ("boar_tusks", "Boar Tusked Jaw", 1.0, 0.0, 0.0),
]

V8_DOMES = {
    "boar": {
        "file": "v8_dome_boar.webp",
        "imgX": -4.0, "imgY": -8.0, "imgScale": 0.58,
        "face": (-16.0, -26.0, 0.96, 0.96),
        "nose": (-24.0, 10.0, 0.96, 0.96),
        "mouth": (-16.0, 46.0, 0.96, 0.96),
        "earL": (-74.0, -22.0, 0.88, 0.88),
        "earR": (62.0, -22.0, 0.96, 0.96),
        "hat": (-4.0, -14.0, 0.88, 0.88),
        "glasses": (-16.0, -10.0, 0.96, 0.96),
        "hairFront": (-6.0, -12.0, 0.92, 0.92),
        "hairBack": (-6.0, -6.0, 0.96, 0.96),
        "fx": (-10.0, -52.0, 1.00, 1.00),
    },
    "vulture": {
        "file": "v8_dome_vulture.webp",
        "imgX": -6.0, "imgY": -12.0, "imgScale": 0.62,
        "face": (-18.0, -52.0, 0.88, 0.88),
        "nose": (-30.0, -10.0, 0.96, 0.96),
        "mouth": (-20.0, 10.0, 0.88, 0.88),
        "earL": (-56.0, -34.0, 0.86, 0.86),
        "earR": (46.0, -34.0, 0.94, 0.94),
        "hat": (-6.0, -26.0, 0.84, 0.84),
        "glasses": (-20.0, -32.0, 0.92, 0.92),
        "hairFront": (-8.0, -24.0, 0.86, 0.86),
        "hairBack": (-8.0, -18.0, 0.90, 0.90),
        "fx": (-12.0, -66.0, 0.98, 0.98),
    },
    "octopus": {
        "file": "v8_dome_octopus.webp",
        "imgX": -6.0, "imgY": -14.0, "imgScale": 0.60,
        "face": (-20.0, -24.0, 0.94, 0.94),
        "nose": (-26.0, 10.0, 0.92, 0.92),
        "mouth": (-18.0, 42.0, 0.92, 0.92),
        "earL": (-66.0, -12.0, 0.88, 0.88),
        "earR": (54.0, -12.0, 0.96, 0.96),
        "hat": (-6.0, -22.0, 0.86, 0.86),
        "glasses": (-20.0, -8.0, 0.96, 0.96),
        "hairFront": (-6.0, -20.0, 0.90, 0.90),
        "hairBack": (-6.0, -12.0, 0.94, 0.94),
        "fx": (-12.0, -56.0, 0.96, 0.96),
    },
    "elephant": {
        "file": "v8_dome_elephant.webp",
        "imgX": -6.0, "imgY": -12.0, "imgScale": 0.60,
        "face": (-20.0, -34.0, 0.94, 0.94),
        "nose": (-36.0, 10.0, 0.98, 0.98),
        "mouth": (-16.0, 48.0, 0.92, 0.92),
        "earL": (-68.0, -14.0, 0.92, 0.92),
        "earR": (60.0, -14.0, 1.00, 1.00),
        "hat": (-6.0, -18.0, 0.88, 0.88),
        "glasses": (-20.0, -18.0, 0.96, 0.96),
        "hairFront": (-8.0, -16.0, 0.88, 0.88),
        "hairBack": (-8.0, -10.0, 0.92, 0.92),
        "fx": (-12.0, -56.0, 0.98, 0.98),
    },
    "human": {
        "file": "v8_dome_human.webp",
        "imgX": -6.0, "imgY": -14.0, "imgScale": 0.60,
        "face": (-20.0, -28.0, 0.92, 0.92),
        "nose": (-26.0, 4.0, 0.90, 0.90),
        "mouth": (-18.0, 38.0, 0.90, 0.90),
        "earL": (-60.0, -14.0, 0.86, 0.86),
        "earR": (46.0, -14.0, 0.94, 0.94),
        "hat": (-6.0, -24.0, 0.86, 0.86),
        "glasses": (-20.0, -12.0, 0.94, 0.94),
        "hairFront": (-8.0, -20.0, 0.90, 0.90),
        "hairBack": (-8.0, -14.0, 0.92, 0.92),
        "fx": (-12.0, -58.0, 0.98, 0.98),
    },
    "equine": {
        "file": "v8_dome_equine.webp",
        "imgX": -4.0, "imgY": -12.0, "imgScale": 0.60,
        "face": (-16.0, -34.0, 0.88, 0.88),
        "nose": (-48.0, 16.0, 0.94, 0.94),
        "mouth": (-36.0, 48.0, 0.88, 0.88),
        "earL": (-58.0, -36.0, 0.90, 0.90),
        "earR": (50.0, -36.0, 0.98, 0.98),
        "hat": (-2.0, -22.0, 0.86, 0.86),
        "glasses": (-16.0, -18.0, 0.90, 0.90),
        "hairFront": (-4.0, -22.0, 0.86, 0.86),
        "hairBack": (-4.0, -14.0, 0.90, 0.90),
        "fx": (-8.0, -58.0, 0.98, 0.98),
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


def _rdp_simplify(pts: list[tuple[float, float]], eps: float) -> list[tuple[float, float]]:
    """Ramer-Douglas-Peucker polyline simplification."""
    if len(pts) <= 2:
        return pts
    ax, ay = pts[0]
    bx, by = pts[-1]
    abx, aby = bx - ax, by - ay
    ab_len = math.hypot(abx, aby)
    max_d = -1.0
    max_i = 0
    for i in range(1, len(pts) - 1):
        px, py = pts[i]
        if ab_len < 1e-6:
            d = math.hypot(px - ax, py - ay)
        else:
            d = abs(abx * (ay - py) - (ax - px) * aby) / ab_len
        if d > max_d:
            max_d = d
            max_i = i
    if max_d > eps:
        left = _rdp_simplify(pts[: max_i + 1], eps)
        right = _rdp_simplify(pts[max_i:], eps)
        return left[:-1] + right
    return [pts[0], pts[-1]]


def _simplify_closed_polygon(pts: list[tuple[float, float]], eps: float, max_verts: int = 40) -> list[tuple[float, float]]:
    if len(pts) <= 4:
        return pts
    # Split at farthest pair of vertices for symmetric closed-loop RDP
    p0 = pts[0]
    far_i = max(range(1, len(pts)), key=lambda i: (pts[i][0] - p0[0]) ** 2 + (pts[i][1] - p0[1]) ** 2)
    cur_eps = eps
    for _ in range(8):
        a = _rdp_simplify(pts[: far_i + 1], cur_eps)
        b = _rdp_simplify(pts[far_i:] + [pts[0]], cur_eps)
        merged = a[:-1] + b[:-1]
        if len(merged) <= max_verts:
            return merged
        cur_eps *= 1.35
    return merged


def _moore_trace_component(comp_pixels: set[tuple[int, int]], w: int, h: int) -> list[tuple[float, float]]:
    """Clockwise Moore-neighbor contour tracing on a single connected pixel component."""
    start = min(comp_pixels, key=lambda p: (p[1], p[0]))
    dirs = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]
    contour: list[tuple[float, float]] = []
    cur = start
    back_dir = 6  # entered from above (empty)
    max_iters = max(256, len(comp_pixels) * 4)
    for _ in range(max_iters):
        contour.append((float(cur[0]), float(cur[1])))
        found = False
        for k in range(8):
            d = (back_dir + 1 + k) % 8
            nx, ny = cur[0] + dirs[d][0], cur[1] + dirs[d][1]
            if 0 <= nx < w and 0 <= ny < h and (nx, ny) in comp_pixels:
                cur = (nx, ny)
                back_dir = (d + 4) % 8
                found = True
                break
        if not found or (cur == start and len(contour) > 8):
            break
    return contour


def trace_concave_inset_polygons(
    webp_path: Path,
    scale: float,
    offset_x: float = 0.0,
    offset_y: float = 0.0,
    erode_px: int = 5,
    max_components: int = 3,
    simplify_eps: float = 3.2,
) -> list[list[list[float]]]:
    """Traces true concave inset polygons strictly INSIDE the ink silhouette.

    Uses morphological erosion on the high-alpha interior (stripping both the soft drop-shadow
    and the white scissor-cut paper border!) followed by connected-component BFS, clockwise
    Moore-neighbor contour tracing, and Ramer-Douglas-Peucker simplification. Never chords
    across concave curves (`elephant_trunk`, `gramophone_horn`, `clockwork_antlers`, `vulture_beak`)
    and never bleeds custom ink tints onto the broadsheet paper margin!
    """
    im = Image.open(webp_path).convert("RGBA")
    w, h = im.size
    # Work at 2x downscale for fast, ultra-clean erosion & contour tracing on 200-512px sprites
    ds = 2 if max(w, h) >= 240 else 1
    sw, sh = max(16, w // ds), max(16, h // ds)
    alpha = im.getchannel("A").resize((sw, sh), Image.Resampling.BILINEAR)
    # Threshold >= 200 drops soft cast shadow (alpha <= 140), keeping paper rim + art interior
    solid = alpha.point(lambda v: 255 if v >= 200 else 0)

    # Erode inward past the scissor-cut paper margin (backing off gracefully on very thin silhouettes)
    eroded = solid
    for try_r in (erode_px, max(2, erode_px - 2), 1):
        r_ds = max(1, int(round(try_r / float(ds))))
        cand = solid.filter(ImageFilter.MinFilter(size=r_ds * 2 + 1))
        # Ensure we didn't erode away a delicate silhouette
        if cand.getbbox() is not None:
            hist = cand.histogram()
            if hist[255] >= 60:
                eroded = cand
                break

    epx = eroded.load()
    visited: set[tuple[int, int]] = set()
    components: list[set[tuple[int, int]]] = []
    for y in range(sh):
        for x in range(sw):
            if epx[x, y] >= 128 and (x, y) not in visited:
                comp: set[tuple[int, int]] = set()
                q = deque([(x, y)])
                visited.add((x, y))
                while q:
                    cx, cy = q.popleft()
                    comp.add((cx, cy))
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = cx + dx, cy + dy
                        if 0 <= nx < sw and 0 <= ny < sh and epx[nx, ny] >= 128 and (nx, ny) not in visited:
                            visited.add((nx, ny))
                            q.append((nx, ny))
                components.append(comp)

    if not components:
        return [[[-36.0, -36.0], [36.0, -36.0], [36.0, 36.0], [-36.0, 36.0]]]

    components.sort(key=len, reverse=True)
    main_sz = len(components[0])
    kept = [c for c in components[:max_components] if len(c) >= max(24, int(main_sz * 0.12))]

    polys: list[list[list[float]]] = []
    for comp in kept:
        raw_contour = _moore_trace_component(comp, sw, sh)
        if len(raw_contour) < 6:
            continue
        simp = _simplify_closed_polygon(raw_contour, eps=simplify_eps / float(ds), max_verts=38)
        if len(simp) < 3:
            continue
        riv_poly: list[list[float]] = []
        for sx, sy in simp:
            lx = (sx * ds - w / 2.0) * scale + offset_x
            ly = (sy * ds - h / 2.0) * scale + offset_y
            riv_poly.append([round(lx, 2), round(ly, 2)])
        polys.append(riv_poly)

    if not polys:
        return [[[-36.0, -36.0], [36.0, -36.0], [36.0, 36.0], [-36.0, 36.0]]]
    return polys


def build_dual_tint_shapes(
    base_name: str,
    polys: list[list[list[float]]] | list[list[float]],
    base_bind_path: str,
    shade_bind_path: str,
    ids,
    base_opacity: float = 0.80,
    shade_opacity: float = 0.44,
) -> tuple[ET.Element, ET.Element]:
    if polys and isinstance(polys[0][0], (int, float)):
        poly_list: list[list[list[float]]] = [polys]  # type: ignore[list-item]
    else:
        poly_list = polys  # type: ignore[assignment]

    def make_shape(suffix: str, blend: str, opacity: float, bind_path: str) -> ET.Element:
        shape = ET.Element(
            "Shape",
            {"blendModeValue": blend, "opacity": f"{opacity:.2f}", "name": f"{base_name}_{suffix}", "id": ids.next()},
        )
        for idx, poly in enumerate(poly_list):
            pp = ET.SubElement(shape, "PointsPath", {"isClosed": "true", "isClockwise": "true", "name": f"P{idx}", "id": ids.next()})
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
        elif child.tag == "ImageAsset" and (nm.startswith("v8_") or nm == "v9_paper_grain" or nm.startswith(LEGACY_HEAD_PREFIXES)):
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
    for node in [
        el for el in candidate_ab.iter("Node")
        if el.get("name") in V8_NODE_NAMES or el.get("name", "").startswith("V9BrassPinOverlay_")
    ]:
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
    paper_mode: str = "subtle",
) -> None:
    cand_vm_id = cand_vm.get("id")
    assert cand_vm_id

    # Rim erosion depth keeps custom tints cleanly INSIDE the ink outline & off the white scissor border!
    dome_erode = 9 if paper_mode == "ransom" else 6
    part_erode = 8 if paper_mode == "ransom" else 5

    # 1. Register all v8/v9 modular ImageAssets (including shared archival broadsheet paper grain!)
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

    paper_asset_id = register_asset("v9_paper_grain", "assets/v9_paper_grain.webp")
    for did, dcfg in V8_DOMES.items():
        register_asset(f"v8_dome_{did}", f"assets/{dcfg['file']}")
    for eid, _, _, _, _, _, _ in V8_EARS:
        register_asset(f"v8_earL_{eid}", f"assets/v8_earL_{eid}.webp")
        register_asset(f"v8_earR_{eid}", f"assets/v8_earR_{eid}.webp")
    for nid, _, _, _, _ in V8_NOSES:
        register_asset(f"v8_nose_{nid}", f"assets/v8_nose_{nid}.webp")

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

    # 4. Populate LooneyEyesComponent as 100% Native Rive Vector EyeRig with fine etched ink + paper grain
    v9face.rebuild_vector_looney_eyes_component(
        root, eyes_ab, face_vm, face_inst, eyes_enum_id, eyes_vals, pose_value_ids,
        paper_asset_id, paper_mode,
        ids, insert_vm_prop, make_transition, make_vm_cond, add_double_track,
    )

    # 5. Replace HeadSpeciesSolo children with 6 clean faceless Head Domes + true concave inset tints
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
        polys = trace_concave_inset_polygons(
            V8_ASSETS_DIR / dcfg["file"], dcfg["imgScale"], dcfg["imgX"], dcfg["imgY"], erode_px=dome_erode
        )
        base_s, shade_s = build_dual_tint_shapes(
            f"V8DomeTint_{did}",
            polys,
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
    sm = find_by_name(candidate_ab, "StateMachine", "CandidateSM")
    nose_solo_id = ids.next()
    nose_solo = ET.SubElement(nose_off, "Solo", {"activeComponentId": "", "name": "V8NoseSolo", "id": nose_solo_id})
    nose_node_ids: dict[str, str] = {}
    for nid, _, nsc, nx, ny in V8_NOSES:
        nn = ET.SubElement(nose_solo, "Node", {"name": f"V8Nose_{nid}", "id": ids.next()})
        nose_node_ids[nid] = nn.get("id")  # type: ignore[assignment]
        if nid == "vulture_beak":
            polys_u = trace_concave_inset_polygons(V8_ASSETS_DIR / "v8_nose_vulture_beak.webp", nsc, nx, ny, erode_px=part_erode)
            v9face.build_hinged_vulture_beak_node(
                nn, candidate_ab, sm, asset_ids["v8_nose_vulture_beak"], paper_asset_id, polys_u[0],
                nsc, nx, ny, cand_vm_id, nose_tint_prop_id, nose_shade_prop_id,
                cand_pose_prop, pose_value_ids, cand_rm_prop, ids,
                build_dual_tint_shapes, make_transition, make_vm_cond, add_double_track,
            )
        else:
            polys = trace_concave_inset_polygons(V8_ASSETS_DIR / f"v8_nose_{nid}.webp", nsc, nx, ny, erode_px=part_erode)
            nb, ns = build_dual_tint_shapes(f"V8NoseTint_{nid}", polys, f"{cand_vm_id}-{nose_tint_prop_id}", f"{cand_vm_id}-{nose_shade_prop_id}", ids)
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
    mouth_solo_id, mouth_node_ids = v9face.build_vector_mouth_rig(
        candidate_ab, sm, mouth_off, cand_vm_id, mouth_prop_id, mouth_vals,
        mouth_tint_prop_id, mouth_shade_prop_id, nose_prof_prop_id, nose_prof_vals,
        cand_pose_prop, pose_value_ids, cand_rm_prop, paper_asset_id, paper_mode, ids,
        make_transition, make_vm_cond, add_double_track,
    )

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
            polys = trace_concave_inset_polygons(V8_ASSETS_DIR / f"v8_ear{side_ch}_{eid}.webp", sc, 0.0, 0.0, erode_px=part_erode)
            eb, es = build_dual_tint_shapes(f"V8EarTint{side_ch}_{eid}", polys, f"{cand_vm_id}-{ears_tint_prop_id}", f"{cand_vm_id}-{ears_shade_prop_id}", ids)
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

    # 8e. EarLifeLayer (perks & bounces joyfully on victorious, shocked, AND dancing!)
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
    for p in ("idle", "speaking", "smug", "deadlock"):
        tr = make_transition(el_any, st_el_idle.get("id"), ids, duration=120)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[p])
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
    for p in ("victorious", "shocked", "dancing"):
        tr = make_transition(el_any, st_el_perk.get("id"), ids, duration=90)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[p])
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)
    tr_ed = make_transition(el_any, st_el_droop.get("id"), ids, duration=160)
    make_vm_cond(tr_ed, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["defeated"])
    make_vm_cond(tr_ed, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    # 9. Antique Brass Split-Pin Marionette Hardware + Snappy Rigid Pin-Pivot Motion Pass
    v9face.mount_brass_pin_marionette_joints(candidate_ab, ids, find_by_name, find_parent)
    v9face.apply_pin_pivot_marionette_motion(candidate_ab)

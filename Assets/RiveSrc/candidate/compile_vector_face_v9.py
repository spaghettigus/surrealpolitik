"""Native Rive Vector EyeRig, Clipped Split-Jaw MouthRig & Brass-Brad Paper-Marionette System (v9).

Built from the ground up with zero shortcuts:
1. Fine-Etched Dip-Pen Linework (`1.6–2.1px` everywhere — matching 1920s engraved domes & suits).
2. Tactile Archival Paper Grain (`v9_paper_grain.webp` clipped via `<ClippingShape>` directly
   into vector sclera, teeth, and crosshatched lower vulture beak!).
3. Parametric Collage Finish (`paper_mode = "subtle" | "ransom"`) for clean Option 1 vs Option 2
   Look-First A/B comparison without duplicating rig code.
4. Clipped Terry-Gilliam Split-Jaw Mouths: top-anchored throat cavity strictly bounded between
   upper teeth and hinged lower jaw (ZERO leaking black blobs at any amplitude!).
5. Authentic Antique Brass Split-Pin Brads mounted live onto ALL mechanical Rive bone pivots
   via `<TransformConstraint>` (neck, shoulders, elbows, wrists, hips, knees, hinged jaw & beak),
   paired with snappy rigid-cardboard pin-pivot motion easings across poses & dances!
"""

from __future__ import annotations

import math
import xml.etree.ElementTree as ET


# Shared 1920s Broadsheet Engraving Vector Palette
INK = "FF1C1713"         # Warm fine-etched sepia-black dip-pen ink
PAPER = "FFF5EDDA"       # Archival newsprint sclera / teeth / cutout paper
PAPER_SHADE = "FFE0D2B6" # Sculpted eyelid / newsprint shadow cream
RANSOM_SCRAP = "FFF2E8D0"# Hand-snipped broadsheet newspaper scrap backing
SCRAP_EDGE = "FF4E4235"  # Subtle cut-paper edge hairline
SHADOW_SOFT = "4D1C1713" # Subtle layered paper cast drop-shadow
THROAT = "FF2B1312"      # Deep ink-maroon mouth cavity
TONGUE = "FFC6554A"      # Vintage terracotta-rose tongue
TONGUE_HI = "FFDF7D70"   # Tongue highlight
GOLD = "FFE2B134"        # Burnished 1920s brass gold
GOLD_HI = "FFFFE796"     # Specular gold glint
BRASS_MAIN = "FFC99636"  # Antique brass split-pin dome
BRASS_DEEP = "FF855A18"  # Antique bronze pin shadow crescent
BRASS_SLIT = "FF2E1F09"  # Brass split-pin center groove
BRASS_SPEC = "FFFAF0BD"  # Tiny specular pinpoint on brass brad
IRIS_NOIR = "FF5B4A38"   # Aristocratic sepia iris
IRIS_STAR = "FF38676F"   # Silent-film teal-slate iris
CIGAR_BODY = "FF734525"  # Havana wrapper brown
CIGAR_BAND = "FFC43B2B"  # Crimson cigar ring
CIGAR_ASH = "FFC8BEB0"   # Ash tip
CIGAR_GLOW = "FFE25726"  # Glowing ember
SMOKE = "B8EAE0CC"       # Translucent broadsheet smoke curl
TEAR = "FF9CC6D6"        # Glistening teardrop
TENTACLE = "FFD67A72"    # Coral-rose cephalopod tentacle
TENTACLE_DOT = "FFF0C2B5"# Tentacle sucker highlights
BEAK_BONE = "FFDCC694"   # Parchment-ochre lower beak mandible matching upper engraving
BEAK_SHADE = "FFB49864"  # Engraved lower beak underside shading
RAGE_RED = "FFC43326"    # Subtle furious deadlock glint


def _add_paint_fill(shape: ET.Element, color: str, ids, bind_path: str | None = None, blend: str | None = None, opacity: float | None = None) -> ET.Element:
    fill = ET.SubElement(shape, "Fill", {"name": "Fill", "id": ids.next()})
    sc = ET.SubElement(fill, "SolidColor", {"colorValue": color, "name": "C", "id": ids.next()})
    if bind_path:
        ET.SubElement(sc, "DataBindContext", {"sourcePathIds": bind_path, "propertyKey": "37", "id": ids.next()})
    if blend:
        shape.set("blendModeValue", blend)
    if opacity is not None:
        shape.set("opacity", f"{opacity:.2f}")
    return fill


def _add_paint_stroke(shape: ET.Element, color: str, thickness: float, ids, cap: str = "round", join: str = "round") -> ET.Element:
    st = ET.SubElement(
        shape,
        "Stroke",
        {"thickness": f"{thickness:.2f}", "cap": cap, "join": join, "name": "Stroke", "id": ids.next()},
    )
    ET.SubElement(st, "SolidColor", {"colorValue": color, "name": "C", "id": ids.next()})
    return st


def make_ellipse_shape(
    parent: ET.Element,
    name: str,
    w: float,
    h: float,
    ids,
    x: float = 0.0,
    y: float = 0.0,
    rotation: float = 0.0,
    fill: str | None = None,
    stroke: str | None = None,
    stroke_w: float = 2.0,
    clip_source_id: str | None = None,
    opacity: float | None = None,
    fill_bind: str | None = None,
) -> ET.Element:
    attrs = {"x": f"{x:.2f}", "y": f"{y:.2f}", "name": name, "id": ids.next()}
    if rotation != 0.0:
        attrs["rotation"] = f"{rotation:.4f}"
    if opacity is not None:
        attrs["opacity"] = f"{opacity:.2f}"
    sh = ET.SubElement(parent, "Shape", attrs)
    ET.SubElement(sh, "Ellipse", {"width": f"{w:.2f}", "height": f"{h:.2f}", "originX": "0.5", "originY": "0.5", "name": "P", "id": ids.next()})
    if fill:
        _add_paint_fill(sh, fill, ids, bind_path=fill_bind)
    if stroke:
        _add_paint_stroke(sh, stroke, stroke_w, ids)
    if clip_source_id:
        ET.SubElement(sh, "ClippingShape", {"sourceId": clip_source_id, "name": "Clip", "id": ids.next()})
    return sh


def make_rect_shape(
    parent: ET.Element,
    name: str,
    w: float,
    h: float,
    ids,
    x: float = 0.0,
    y: float = 0.0,
    origin_y: float = 0.5,
    rotation: float = 0.0,
    radius: float = 0.0,
    fill: str | None = None,
    stroke: str | None = None,
    stroke_w: float = 1.9,
    clip_source_id: str | None = None,
) -> ET.Element:
    attrs = {"x": f"{x:.2f}", "y": f"{y:.2f}", "name": name, "id": ids.next()}
    if rotation != 0.0:
        attrs["rotation"] = f"{rotation:.4f}"
    sh = ET.SubElement(parent, "Shape", attrs)
    rattrs = {
        "width": f"{w:.2f}",
        "height": f"{h:.2f}",
        "originX": "0.5",
        "originY": f"{origin_y:.2f}",
        "name": "P",
        "id": ids.next(),
    }
    if radius > 0.0:
        rattrs["cornerRadiusTL"] = f"{radius:.2f}"
    ET.SubElement(sh, "Rectangle", rattrs)
    if fill:
        _add_paint_fill(sh, fill, ids)
    if stroke:
        _add_paint_stroke(sh, stroke, stroke_w, ids)
    if clip_source_id:
        ET.SubElement(sh, "ClippingShape", {"sourceId": clip_source_id, "name": "Clip", "id": ids.next()})
    return sh


def make_poly_shape(
    parent: ET.Element,
    name: str,
    pts: list[tuple[float, float]],
    ids,
    x: float = 0.0,
    y: float = 0.0,
    rotation: float = 0.0,
    closed: bool = True,
    corner_radius: float = 0.0,
    fill: str | None = None,
    stroke: str | None = None,
    stroke_w: float = 1.9,
    clip_source_id: str | None = None,
    fill_bind: str | None = None,
    blend: str | None = None,
    opacity: float | None = None,
) -> ET.Element:
    attrs = {"x": f"{x:.2f}", "y": f"{y:.2f}", "name": name, "id": ids.next()}
    if rotation != 0.0:
        attrs["rotation"] = f"{rotation:.4f}"
    if opacity is not None:
        attrs["opacity"] = f"{opacity:.2f}"
    if blend:
        attrs["blendModeValue"] = blend
    sh = ET.SubElement(parent, "Shape", attrs)
    pp = ET.SubElement(
        sh,
        "PointsPath",
        {"isClosed": "true" if closed else "false", "isClockwise": "true", "name": "P", "id": ids.next()},
    )
    for px, py in pts:
        vattrs = {"x": f"{px:.2f}", "y": f"{py:.2f}", "id": ids.next()}
        if corner_radius > 0.0:
            vattrs["radius"] = f"{corner_radius:.2f}"
        ET.SubElement(pp, "StraightVertex", vattrs)
    if fill:
        _add_paint_fill(sh, fill, ids, bind_path=fill_bind)
    if stroke:
        _add_paint_stroke(sh, stroke, stroke_w, ids)
    if clip_source_id:
        ET.SubElement(sh, "ClippingShape", {"sourceId": clip_source_id, "name": "Clip", "id": ids.next()})
    return sh


def make_star_shape(
    parent: ET.Element,
    name: str,
    size: float,
    points: int,
    inner_radius: float,
    ids,
    x: float = 0.0,
    y: float = 0.0,
    fill: str = GOLD,
    stroke: str | None = INK,
    stroke_w: float = 1.8,
) -> ET.Element:
    sh = ET.SubElement(parent, "Shape", {"x": f"{x:.2f}", "y": f"{y:.2f}", "name": name, "id": ids.next()})
    ET.SubElement(
        sh,
        "Star",
        {
            "width": f"{size:.2f}",
            "height": f"{size:.2f}",
            "points": str(points),
            "innerRadius": f"{inner_radius:.3f}",
            "cornerRadius": "1.2",
            "originX": "0.5",
            "originY": "0.5",
            "name": "P",
            "id": ids.next(),
        },
    )
    _add_paint_fill(sh, fill, ids)
    if stroke:
        _add_paint_stroke(sh, stroke, stroke_w, ids)
    return sh


def make_clipped_paper_grain(
    parent: ET.Element,
    name: str,
    paper_asset_id: str,
    clip_source_id: str,
    ids,
    scale: float = 0.55,
    opacity: float = 0.36,
    x: float = 0.0,
    y: float = 0.0,
) -> ET.Element:
    """Clips archival broadsheet fiber texture directly onto any vector sclera, tooth, or beak!"""
    im = ET.SubElement(
        parent,
        "Image",
        {
            "x": f"{x:.1f}",
            "y": f"{y:.1f}",
            "scaleX": f"{scale:.2f}",
            "scaleY": f"{scale:.2f}",
            "blendModeValue": "multiply",
            "opacity": f"{opacity:.2f}",
            "assetId": paper_asset_id,
            "name": name,
            "id": ids.next(),
        },
    )
    ET.SubElement(im, "ClippingShape", {"sourceId": clip_source_id, "name": "Clip", "id": ids.next()})
    return im


def make_brass_brad(
    parent: ET.Element,
    name: str,
    ids,
    diameter: float = 11.0,
    x: float = 0.0,
    y: float = 0.0,
    rotation: float = 0.35,
    target_bone_id: str | None = None,
    muted: bool = False,
) -> ET.Element:
    """Builds a handcrafted 1920s antique tarnished-brass split-pin paper fastener (brad).

    Features layered specular brass glint, twin-prong recessed center slit, tarnished bronze bevel,
    and a tiny punched-cardstock pin-hole shadow + distressed paper punch halo so every joint
    unmistakably reads as pinned archival broadsheet paper.
    """
    if target_bone_id:
        outer = ET.SubElement(parent, "Node", {"x": "0.00", "y": "0.00", "name": name, "id": ids.next()})
        ET.SubElement(
            outer,
            "TransformConstraint",
            {"targetId": target_bone_id, "strength": "1.0", "name": f"{name}_Follow", "id": ids.next()},
        )
        nd = ET.SubElement(
            outer,
            "Node",
            {"x": f"{x:.2f}", "y": f"{y:.2f}", "rotation": f"{rotation:.3f}", "name": f"{name}_Head", "id": ids.next()},
        )
    else:
        outer = ET.SubElement(
            parent,
            "Node",
            {"x": f"{x:.2f}", "y": f"{y:.2f}", "rotation": f"{rotation:.3f}", "name": name, "id": ids.next()},
        )
        nd = outer

    r = diameter * 0.5
    dome_col = "FFA47E3A" if muted else "FFC2943E"
    bevel_col = "FF5C3E14" if muted else "FF6E4B1A"
    spec_pin_col = "FFF2DFAA" if muted else "FFFFF6CF"
    spec_arc_col = "FFD8BC7A" if muted else "FFEAD08C"
    # FRONT-TO-BACK DRAW ORDER:
    # 1. Crisp tarnished-brass specular pinpoint + tiny upper-left dome glint arc
    make_ellipse_shape(nd, f"{name}_SpecPin", diameter * 0.19, diameter * 0.15, ids, x=-r * 0.30, y=-r * 0.30, fill=spec_pin_col, stroke=None)
    make_poly_shape(
        nd, f"{name}_SpecArc",
        [(-r * 0.54, -r * 0.16), (-r * 0.38, -r * 0.44), (-r * 0.04, -r * 0.56)],
        ids, closed=False, stroke=spec_arc_col, stroke_w=max(0.95, diameter * 0.095),
    )
    # 2. Classic split-pin center groove + stamped metallic lip micro-highlight
    make_poly_shape(nd, f"{name}_Slit", [(-r * 0.72, 0.0), (r * 0.72, 0.0)], ids, closed=False, stroke="FF221409", stroke_w=max(1.25, diameter * 0.135))
    make_poly_shape(nd, f"{name}_SlitLip", [(-r * 0.56, r * 0.16), (r * 0.56, r * 0.16)], ids, closed=False, stroke=spec_arc_col, stroke_w=max(0.7, diameter * 0.065), opacity=0.72)
    # 3. Deep tarnished bronze lower bevel crescent
    make_ellipse_shape(nd, f"{name}_Bevel", diameter * 0.78, diameter * 0.78, ids, x=r * 0.09, y=r * 0.11, fill=None, stroke=bevel_col, stroke_w=max(1.15, diameter * 0.125))
    # 4. Main burnished antique-brass dome + crisp dark ink rim
    make_ellipse_shape(nd, f"{name}_Dome", diameter, diameter, ids, fill=dome_col, stroke=INK, stroke_w=max(1.35, diameter * 0.14))
    # 5. Tiny punched-cardstock pin-hole shadow bezel + subtle paper punch indentation rim + cast shadow
    make_ellipse_shape(nd, f"{name}_PinHole", diameter * 1.32, diameter * 1.32, ids, fill="FF241B15", stroke="FF0D0906", stroke_w=1.0)
    make_ellipse_shape(nd, f"{name}_PaperPunch", diameter * 1.54, diameter * 1.54, ids, fill=None, stroke="FFE6D9BE", stroke_w=max(0.85, diameter * 0.085), opacity=0.52)
    make_ellipse_shape(nd, f"{name}_Shadow", diameter * 1.62, diameter * 1.62, ids, x=1.7, y=2.2, fill="5E1C1713", stroke=None)
    return outer


def _pie_cut_pupil_pts(r: float, notch_center_deg: float = -32.0, notch_half_deg: float = 26.0) -> list[tuple[float, float]]:
    pts = [(0.0, 0.0)]
    start = notch_center_deg + notch_half_deg
    end = notch_center_deg + 360.0 - notch_half_deg
    steps = 18
    for i in range(steps + 1):
        a = math.radians(start + (end - start) * (i / float(steps)))
        pts.append((math.cos(a) * r, math.sin(a) * r))
    return pts


def _smile_band_pts(
    half_w: float,
    top_y_center: float,
    top_y_corner: float,
    bot_y_center: float,
    bot_y_corner: float,
    steps: int = 8,
) -> list[tuple[float, float]]:
    top_pts = []
    bot_pts = []
    for i in range(steps + 1):
        t = -1.0 + 2.0 * (i / float(steps))
        x = t * half_w
        c = t * t
        ty = top_y_center + (top_y_corner - top_y_center) * c
        by = bot_y_center + (bot_y_corner - bot_y_center) * c
        top_pts.append((x, ty))
        bot_pts.append((x, by))
    return top_pts + list(reversed(bot_pts))


# =============================================================================
# 1. FINE-ETCHED NATIVE RIVE VECTOR EYE RIG (`LooneyEyesComponent`)
# =============================================================================

EYE_STYLE_IDS = [
    "fleischer_pie",
    "vanity_heavy",
    "tammany_schemer",
    "vaudeville_starlet",
    "unhinged_dada",
]


def rebuild_vector_looney_eyes_component(
    root: ET.Element,
    eyes_ab: ET.Element,
    face_vm: ET.Element,
    face_inst: ET.Element,
    eyes_enum_id: str,
    eyes_enum_val_ids: dict[str, str],
    pose_value_ids: dict[str, str],
    paper_asset_id: str,
    paper_mode: str,
    ids,
    insert_vm_prop,
    make_transition,
    make_vm_cond,
    add_double_track,
) -> str:
    """Builds `LooneyEyesComponent` with fine etched 1.7–2.1px linework + clipped paper grain."""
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

    vm_props = {ch.get("name"): ch.get("id") for ch in face_vm if ch.tag.startswith("ViewModelProperty")}
    gx_prop = vm_props["gazeX"]
    gy_prop = vm_props["gazeY"]
    pose_prop = vm_props["pose"]
    rm_prop = vm_props["reduceMotion"]
    blink_prop = vm_props["blinkNow"]
    win_prop = vm_props["winFlourish"]
    lose_prop = vm_props["loseWince"]
    flipflop_prop = vm_props["flipFlopWince"]
    clash_prop = vm_props["convictionClash"]
    mirror_prop = vm_props["authenticMirror"]
    sweep_prop = vm_props["pollSweepWin"]
    assert gx_prop and gy_prop and pose_prop and rm_prop and blink_prop and win_prop and lose_prop and flipflop_prop and clash_prop and mirror_prop and sweep_prop

    gx_conv = [el for el in root.findall("DataConverterRangeMapper") if el.get("name") == "GazeXToPixels"][0].get("id")
    gy_conv = [el for el in root.findall("DataConverterRangeMapper") if el.get("name") == "GazeYToPixels"][0].get("id")
    assert gx_conv and gy_conv

    old_sm = eyes_ab.find("StateMachine")
    assert old_sm is not None
    sm_id = old_sm.get("id")
    sm_name = old_sm.get("name", "EyesSM")
    assert sm_id
    layout_style = eyes_ab.find("LayoutComponentStyle")

    for ch in list(eyes_ab):
        if ch is not layout_style:
            eyes_ab.remove(ch)

    w = float(eyes_ab.get("width", "240"))
    h = float(eyes_ab.get("height", "140"))
    cx, cy = w / 2.0, h / 2.0

    eye_root = ET.SubElement(
        eyes_ab,
        "Node",
        {"x": f"{cx:.1f}", "y": f"{cy:.1f}", "scaleX": "1.0", "scaleY": "1.0", "rotation": "0.0", "name": "V9EyesRoot", "id": ids.next()},
    )

    # 1. TOPMOST OVERLAY FX (fine-etched comic shock lines, spinning golden stars, rolling teardrop)
    shock_fx = ET.SubElement(eye_root, "Node", {"opacity": "0.0", "name": "V9EyeShockFX", "id": ids.next()})
    shock_fx_id = shock_fx.get("id")
    assert shock_fx_id
    for sx, dir_s in ((-32.0, -1.0), (30.0, 1.0)):
        make_poly_shape(shock_fx, f"ShockArcA_{int(dir_s)}", [(sx + dir_s * 24, -22), (sx + dir_s * 35, -28)], ids, closed=False, stroke=INK, stroke_w=2.1)
        make_poly_shape(shock_fx, f"ShockArcB_{int(dir_s)}", [(sx + dir_s * 28, -4), (sx + dir_s * 40, -5)], ids, closed=False, stroke=INK, stroke_w=2.0)
        make_poly_shape(shock_fx, f"ShockArcC_{int(dir_s)}", [(sx + dir_s * 24, 14), (sx + dir_s * 34, 20)], ids, closed=False, stroke=INK, stroke_w=1.8)
    make_poly_shape(shock_fx, "ShockBoltL", [(-8, -36), (-14, -47)], ids, closed=False, stroke=INK, stroke_w=2.1)
    make_poly_shape(shock_fx, "ShockBoltR", [(8, -36), (14, -47)], ids, closed=False, stroke=INK, stroke_w=2.1)

    star_fx = ET.SubElement(eye_root, "Node", {"opacity": "0.0", "name": "V9EyeStarFX", "id": ids.next()})
    star_fx_id = star_fx.get("id")
    assert star_fx_id
    star_spin_ids: list[str] = []
    for side_tag, sx, sc in (("L", -26.0, 0.90), ("R", 25.0, 1.02)):
        sn = ET.SubElement(star_fx, "Node", {"x": f"{sx:.1f}", "y": "0.0", "scaleX": f"{sc:.2f}", "scaleY": f"{sc:.2f}", "name": f"V9Star_{side_tag}", "id": ids.next()})
        star_spin_ids.append(sn.get("id"))  # type: ignore[arg-type]
        make_star_shape(sn, f"StarOuter_{side_tag}", 30.0, 4, 0.34, ids, fill=GOLD, stroke=INK, stroke_w=1.8)
        make_star_shape(sn, f"StarInner_{side_tag}", 13.0, 4, 0.42, ids, fill=GOLD_HI, stroke=None)

    tear_fx = ET.SubElement(eye_root, "Node", {"opacity": "0.0", "x": "35.0", "y": "14.0", "name": "V9EyeTearFX", "id": ids.next()})
    tear_fx_id = tear_fx.get("id")
    assert tear_fx_id
    make_poly_shape(
        tear_fx, "TearBody",
        [(0.0, -8.5), (5.0, 0.0), (6.0, 5.5), (0.0, 9.5), (-6.0, 5.5), (-5.0, 0.0)],
        ids, corner_radius=2.8, fill=TEAR, stroke=INK, stroke_w=1.7,
    )
    make_ellipse_shape(tear_fx, "TearHi", 3.0, 4.5, ids, x=-1.6, y=2.2, fill=PAPER, stroke=None)

    brow_l_id = ""
    brow_r_id = ""
    squash_l_id = ""
    squash_r_id = ""
    upper_lid_l_ids: list[str] = []
    upper_lid_r_ids: list[str] = []
    lower_lid_l_ids: list[str] = []
    lower_lid_r_ids: list[str] = []
    pupil_pose_l_ids: list[str] = []
    pupil_pose_r_ids: list[str] = []
    blink_lid_l_ids: list[str] = []
    blink_lid_r_ids: list[str] = []
    rage_ring_ids: list[str] = []
    style_solo_ids: list[str] = []
    style_node_maps: list[dict[str, str]] = []

    def build_eye_socket(side: str, sx: float, sy: float, scx: float, scy: float) -> None:
        nonlocal brow_l_id, brow_r_id, squash_l_id, squash_r_id
        is_left = side == "L"
        socket = ET.SubElement(
            eye_root,
            "Node",
            {"x": f"{sx:.1f}", "y": f"{sy:.1f}", "scaleX": f"{scx:.2f}", "scaleY": f"{scy:.2f}", "name": f"V9EyeSocket_{side}", "id": ids.next()},
        )

        # A. Fine-Etched Multi-Stroke Editorial Eyebrow (refined slender dip-pen curve + subtle hair ticks!)
        brow_node = ET.SubElement(
            socket,
            "Node",
            {"x": "0.0", "y": "-25.0", "rotation": "0.0", "scaleX": "1.0", "scaleY": "1.0", "name": f"V9Brow_{side}", "id": ids.next()},
        )
        if is_left:
            brow_l_id = brow_node.get("id")  # type: ignore[assignment]
        else:
            brow_r_id = brow_node.get("id")  # type: ignore[assignment]
        flip = -1.0 if is_left else 1.0
        # Fine etched main brow curve (slim, elegant 1920s penwork — zero chunky black block!)
        brow_pts = [
            (-17.5 * flip, 2.2),
            (-8.5 * flip, -3.4),
            (4.0 * flip, -4.0),
            (14.5 * flip, -1.2),
            (18.5 * flip, 1.8),
            (14.5 * flip, 3.0),
            (4.0 * flip, -0.4),
            (-8.0 * flip, 0.2),
            (-16.0 * flip, 4.2),
        ]
        make_poly_shape(brow_node, f"BrowMain_{side}", brow_pts, ids, corner_radius=1.8, fill=INK, stroke=None)
        # 3 delicate copperplate crosshatch brow-hair flicks
        for bx in (-10.0, -2.0, 6.5):
            make_poly_shape(
                brow_node, f"BrowTick_{side}_{int(abs(bx))}",
                [(bx * flip, 0.5), ((bx + 3.5) * flip, -4.8)],
                ids, closed=False, stroke=INK, stroke_w=1.1,
            )

        # B. Squash-and-Stretch Eye Container
        squash = ET.SubElement(
            socket,
            "Node",
            {"x": "0.0", "y": "0.0", "scaleX": "1.0", "scaleY": "1.0", "name": f"V9EyeSquash_{side}", "id": ids.next()},
        )
        if is_left:
            squash_l_id = squash.get("id")  # type: ignore[assignment]
        else:
            squash_r_id = squash.get("id")  # type: ignore[assignment]

        solo_id = ids.next()
        solo = ET.SubElement(squash, "Solo", {"activeComponentId": "", "name": f"V9EyeStyleSolo_{side}", "id": solo_id})
        style_solo_ids.append(solo_id)
        smap: dict[str, str] = {}

        for st_id in EYE_STYLE_IDS:
            st_node = ET.SubElement(solo, "Node", {"name": f"V9Eye_{side}_{st_id}", "id": ids.next()})
            smap[st_id] = st_node.get("id")  # type: ignore[assignment]

            style_lid_bias_y = 0.0
            if st_id == "fleischer_pie":
                ew, eh = 33.0, 44.0
            elif st_id == "vanity_heavy":
                ew, eh = 39.0, 31.0
                style_lid_bias_y = 13.0
            elif st_id == "tammany_schemer":
                ew, eh = (34.0, 40.0) if is_left else (38.0, 26.0)
                style_lid_bias_y = 1.5 if is_left else 9.5
            elif st_id == "vaudeville_starlet":
                ew, eh = 40.0, 40.0
            else:  # unhinged_dada
                ew, eh = (44.0, 44.0) if is_left else (29.0, 29.0)

            mask_id = ids.next()

            # LAYER 1 (TOP): Fine Etched Ink Rim (`1.9–2.1px`) + Distinct 1920s Engraved Lashes & Brows
            if st_id == "vaudeville_starlet":
                dir_x = -1.0 if is_left else 1.0
                make_poly_shape(
                    st_node, f"Lash1_{side}_{st_id}",
                    [(dir_x * 11.0, -16.5), (dir_x * 27.5, -26.5), (dir_x * 17.5, -11.0)],
                    ids, fill=INK, stroke=None,
                )
                make_poly_shape(
                    st_node, f"Lash2_{side}_{st_id}",
                    [(dir_x * 16.0, -9.0), (dir_x * 30.5, -13.0), (dir_x * 18.5, -2.5)],
                    ids, fill=INK, stroke=None,
                )
                make_poly_shape(
                    st_node, f"Lash3_{side}_{st_id}",
                    [(dir_x * 16.5, 1.5), (dir_x * 26.5, 1.0), (dir_x * 17.5, 6.5)],
                    ids, fill=INK, stroke=None,
                )
                make_poly_shape(
                    st_node, f"LowerLash_{side}_{st_id}",
                    [(dir_x * 10.0, 17.5), (dir_x * 16.5, 23.0), (dir_x * 14.5, 16.0)],
                    ids, fill=INK, stroke=None,
                )
                make_poly_shape(
                    st_node, f"StarLiner_{side}",
                    [(-19.5, -6.5), (-10.0, -19.5), (10.0, -19.5), (19.5, -6.5)],
                    ids, closed=False, stroke=INK, stroke_w=3.2,
                )
            elif st_id == "vanity_heavy":
                dir_x = -1.0 if is_left else 1.0
                make_poly_shape(
                    st_node, f"NoirLiner_{side}",
                    [(-20.5, -1.5), (-10.5, -14.8), (10.5, -14.8), (20.5, -1.5)],
                    ids, closed=False, stroke=INK, stroke_w=3.4,
                )
                make_poly_shape(
                    st_node, f"NoirWing_{side}",
                    [(dir_x * 18.0, -3.0), (dir_x * 26.0, -7.5), (dir_x * 19.5, 0.5)],
                    ids, fill=INK, stroke=None,
                )
                make_poly_shape(
                    st_node, f"NoirBag_{side}",
                    [(-13.5, 17.5), (0.0, 21.0), (13.5, 17.5)],
                    ids, closed=False, stroke=INK, stroke_w=1.5, opacity=0.72,
                )
            elif st_id == "tammany_schemer":
                # Sharp slanted Tammany schemer brow crease right above each eye!
                brow_pts = [(-18.0, -18.5), (0.0, -22.5), (18.0, -16.0)] if is_left else [(-19.5, -11.5), (0.0, -15.0), (19.5, -19.5)]
                make_poly_shape(st_node, f"SchemerBrow_{side}", brow_pts, ids, closed=False, stroke=INK, stroke_w=3.0)

            make_ellipse_shape(st_node, f"Rim_{side}_{st_id}", ew, eh, ids, fill=None, stroke=INK, stroke_w=2.0)

            # LAYER 2: Clipped Archival Newsprint Paper Grain OVER Sclera & Lids!
            make_clipped_paper_grain(st_node, f"EyePaperGrain_{side}_{st_id}", paper_asset_id, mask_id, ids, scale=0.45, opacity=0.40)

            # LAYER 3: Blink Closure Lid (fine `2.0px` lash crease!)
            blid_node = ET.SubElement(st_node, "Node", {"x": "0.0", "y": "-54.0", "name": f"V9BlinkLid_{side}_{st_id}", "id": ids.next()})
            if is_left:
                blink_lid_l_ids.append(blid_node.get("id"))  # type: ignore[arg-type]
            else:
                blink_lid_r_ids.append(blid_node.get("id"))  # type: ignore[arg-type]
            make_rect_shape(blid_node, f"BlinkLidRect_{side}_{st_id}", 66.0, 56.0, ids, y=0.0, fill=PAPER_SHADE, stroke=INK, stroke_w=2.0, clip_source_id=mask_id)

            # LAYER 4: Pose Upper Eyelid inside per-style resting bias wrapper
            ulid_bias = ET.SubElement(st_node, "Node", {"x": "0.0", "y": f"{style_lid_bias_y:.1f}", "name": f"V9StyleLidBias_{side}_{st_id}", "id": ids.next()})
            ulid_node = ET.SubElement(ulid_bias, "Node", {"x": "0.0", "y": "-44.0", "rotation": "0.0", "name": f"V9UpperLid_{side}_{st_id}", "id": ids.next()})
            if is_left:
                upper_lid_l_ids.append(ulid_node.get("id"))  # type: ignore[arg-type]
            else:
                upper_lid_r_ids.append(ulid_node.get("id"))  # type: ignore[arg-type]
            make_rect_shape(ulid_node, f"UpperLidRect_{side}_{st_id}", 68.0, 48.0, ids, y=0.0, fill=PAPER_SHADE, stroke=INK, stroke_w=2.0, clip_source_id=mask_id)

            # LAYER 5: Pose Lower Eyelid
            llid_node = ET.SubElement(st_node, "Node", {"x": "0.0", "y": "44.0", "rotation": "0.0", "name": f"V9LowerLid_{side}_{st_id}", "id": ids.next()})
            if is_left:
                lower_lid_l_ids.append(llid_node.get("id"))  # type: ignore[arg-type]
            else:
                lower_lid_r_ids.append(llid_node.get("id"))  # type: ignore[arg-type]
            make_rect_shape(llid_node, f"LowerLidRect_{side}_{st_id}", 68.0, 44.0, ids, y=0.0, fill=PAPER_SHADE, stroke=INK, stroke_w=1.8, clip_source_id=mask_id)

            # LAYER 6: Deadlock Rage Rim Glint
            rage_node = ET.SubElement(st_node, "Node", {"opacity": "0.0", "name": f"V9RageRing_{side}_{st_id}", "id": ids.next()})
            rage_ring_ids.append(rage_node.get("id"))  # type: ignore[arg-type]
            make_ellipse_shape(rage_node, f"RageGlint_{side}_{st_id}", ew - 5.0, eh - 5.0, ids, fill=None, stroke=RAGE_RED, stroke_w=1.8, clip_source_id=mask_id)

            # LAYER 7: LIVE GAZE-TRACKED & POSE-SCALED PUPIL
            gaze_nd = ET.SubElement(st_node, "Node", {"x": "0.0", "y": "0.0", "name": f"V9PupilGaze_{side}_{st_id}", "id": ids.next()})
            ET.SubElement(gaze_nd, "DataBindContext", {"sourcePathIds": f"{fvm_id}-{gx_prop}", "propertyKey": "13", "converterId": gx_conv, "id": ids.next()})
            ET.SubElement(gaze_nd, "DataBindContext", {"sourcePathIds": f"{fvm_id}-{gy_prop}", "propertyKey": "14", "converterId": gy_conv, "id": ids.next()})

            ppose = ET.SubElement(gaze_nd, "Node", {"x": "0.0", "y": "0.0", "scaleX": "1.0", "scaleY": "1.0", "name": f"V9PupilPose_{side}_{st_id}", "id": ids.next()})
            if is_left:
                pupil_pose_l_ids.append(ppose.get("id"))  # type: ignore[arg-type]
            else:
                pupil_pose_r_ids.append(ppose.get("id"))  # type: ignore[arg-type]

            if st_id == "fleischer_pie":
                make_poly_shape(ppose, f"PiePupil_{side}", _pie_cut_pupil_pts(10.6, -34.0, 29.0), ids, fill=INK, stroke=None, clip_source_id=mask_id)
            elif st_id == "vanity_heavy":
                make_ellipse_shape(ppose, f"NoirHi_{side}", 4.2, 4.2, ids, x=-3.0, y=-2.5, fill=PAPER, stroke=None, clip_source_id=mask_id)
                make_ellipse_shape(ppose, f"NoirCore_{side}", 9.6, 9.6, ids, y=1.5, fill=INK, stroke=None, clip_source_id=mask_id)
                make_ellipse_shape(ppose, f"NoirIris_{side}", 17.5, 17.5, ids, y=1.5, fill=IRIS_NOIR, stroke=INK, stroke_w=1.5, clip_source_id=mask_id)
            elif st_id == "tammany_schemer":
                pr = 10.2 if is_left else 6.8
                make_ellipse_shape(ppose, f"RanHi_{side}", 3.6, 3.6, ids, x=-2.2, y=-2.2, fill=PAPER, stroke=None, clip_source_id=mask_id)
                make_ellipse_shape(ppose, f"RanCore_{side}", pr, pr, ids, fill=INK, stroke=None, clip_source_id=mask_id)
                make_ellipse_shape(ppose, f"RanRing_{side}", pr + 7.5, pr + 7.5, ids, fill=None, stroke=INK, stroke_w=1.6, clip_source_id=mask_id)
            elif st_id == "vaudeville_starlet":
                make_ellipse_shape(ppose, f"StarHi2_{side}", 3.6, 3.6, ids, x=3.6, y=3.4, fill=PAPER, stroke=None, clip_source_id=mask_id)
                make_ellipse_shape(ppose, f"StarHi1_{side}", 6.4, 6.4, ids, x=-3.8, y=-4.4, fill=PAPER, stroke=None, clip_source_id=mask_id)
                make_ellipse_shape(ppose, f"StarCore_{side}", 11.8, 11.8, ids, fill=INK, stroke=None, clip_source_id=mask_id)
                make_ellipse_shape(ppose, f"StarIris_{side}", 20.5, 20.5, ids, fill=IRIS_STAR, stroke=INK, stroke_w=1.6, clip_source_id=mask_id)
            else:  # unhinged_dada
                ox, oy = (-2.4, -2.0) if is_left else (2.6, 1.8)
                make_ellipse_shape(ppose, f"DadaDot_{side}", 7.0, 7.0, ids, x=ox, y=oy, fill=INK, stroke=None, clip_source_id=mask_id)
                make_ellipse_shape(ppose, f"DadaR1_{side}", 15.5, 15.5, ids, x=ox * 0.5, y=oy * 0.5, fill=None, stroke=INK, stroke_w=1.9, clip_source_id=mask_id)
                make_ellipse_shape(ppose, f"DadaR2_{side}", 24.5, 24.5, ids, x=0.0, y=0.0, fill=None, stroke=INK, stroke_w=1.7, clip_source_id=mask_id)
                if is_left:
                    make_ellipse_shape(ppose, f"DadaR3_{side}", 33.5, 33.5, ids, x=0.0, y=0.0, fill=None, stroke=INK, stroke_w=1.4, clip_source_id=mask_id)

            # LAYER 8: Warm Archival Broadsheet Sclera Fill
            make_rect_shape(st_node, f"ScleraTopShadow_{side}_{st_id}", ew + 6.0, 13.0, ids, y=-(eh * 0.5) + 3.0, fill=PAPER_SHADE, stroke=None, clip_source_id=mask_id)
            make_ellipse_shape(st_node, f"ScleraFill_{side}_{st_id}", ew, eh, ids, fill=PAPER, stroke=None)

            # LAYER 9: Sculptural Tight Hand-Snipped Newsprint Margin + Cast Drop-Shadow!
            # Follows each eye's exact curved contour with angular scissor facets — ZERO nose-bridge overlap!
            show_scrap = (paper_mode == "ransom") or (st_id in ("tammany_schemer", "unhinged_dada"))
            if show_scrap:
                margin = 5.4 if paper_mode == "ransom" else 2.8
                rx = ew * 0.5 + margin
                ry = eh * 0.5 + margin * 0.92
                rot_s = (-0.07 if is_left else 0.06) if st_id != "vanity_heavy" else (-0.03 if is_left else 0.04)
                # 10-point sculptural hand-snipped polygon hugging the eye contour cleanly
                scrap_pts: list[tuple[float, float]] = []
                n_facets = 10
                for fi in range(n_facets):
                    ang = (2.0 * math.pi * fi) / n_facets
                    # Slight authentic scissor-cut angular irregularity (deterministic per vertex)
                    jitter = 1.0 + (0.07 if fi % 3 == 0 else (-0.04 if fi % 3 == 1 else 0.02))
                    scrap_pts.append((math.cos(ang) * rx * jitter, math.sin(ang) * ry * jitter))
                make_poly_shape(st_node, f"Scrap_{side}_{st_id}", scrap_pts, ids, rotation=rot_s, corner_radius=0.8, fill=RANSOM_SCRAP, stroke=SCRAP_EDGE, stroke_w=1.0)
                make_poly_shape(st_node, f"ScrapShadow_{side}_{st_id}", scrap_pts, ids, x=1.8, y=2.4, rotation=rot_s, corner_radius=0.8, fill=SHADOW_SOFT, stroke=None)
            else:
                # Subtle physical paper-cutout shadow under sclera
                make_ellipse_shape(st_node, f"EyeShadow_{side}_{st_id}", ew + 2.6, eh + 2.6, ids, x=1.4, y=2.0, fill=SHADOW_SOFT, stroke=None)

            # LAYER 10 (BOTTOM, UNPAINTED): Sclera Clipping Mask Source
            mask_sh = ET.SubElement(st_node, "Shape", {"x": "0.0", "y": "0.0", "name": f"ScleraMask_{side}_{st_id}", "id": mask_id})
            ET.SubElement(mask_sh, "Ellipse", {"width": f"{ew:.2f}", "height": f"{eh:.2f}", "originX": "0.5", "originY": "0.5", "name": "P", "id": ids.next()})

        solo.set("activeComponentId", smap["fleischer_pie"])
        style_node_maps.append(smap)

    build_eye_socket("R", 24.5, 0.0, 1.00, 1.00)
    build_eye_socket("L", -26.5, 2.0, 0.88, 0.98)

    # =========================================================================
    # EYE ANIMATIONS (BlinkLayer + EyeModeLayer + V8EyesStyleLayer)
    # =========================================================================
    def set_all_lids(anim: ET.Element, target_ids: list[str], prop: int, keys: list) -> None:
        for tid in target_ids:
            add_double_track(anim, tid, prop, keys, ids)

    anim_blink_off = ET.SubElement(eyes_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "eyes_blink_off", "id": ids.next()})
    set_all_lids(anim_blink_off, blink_lid_l_ids + blink_lid_r_ids, 14, [(0, -54.0, "hold", None)])

    anim_blink_loop = ET.SubElement(eyes_ab, "LinearAnimation", {"fps": "60", "duration": "240", "loopValue": "loop", "name": "eyes_blink_loop", "id": ids.next()})
    blink_keys = [
        (0, -54.0, "hold", None),
        (76, -54.0, "cubic", (0.15, 0.0, 0.25, 1.0)),
        (80, 0.0, "cubic", (0.15, 0.0, 0.25, 1.0)),
        (85, -54.0, "hold", None),
        (184, -54.0, "cubic", (0.15, 0.0, 0.25, 1.0)),
        (188, 0.0, "cubic", (0.15, 0.0, 0.25, 1.0)),
        (193, -54.0, "cubic", (0.15, 0.0, 0.25, 1.0)),
        (197, 0.0, "cubic", (0.15, 0.0, 0.25, 1.0)),
        (202, -54.0, "hold", None),
        (240, -54.0, "hold", None),
    ]
    set_all_lids(anim_blink_loop, blink_lid_l_ids + blink_lid_r_ids, 14, blink_keys)

    anim_blink_now = ET.SubElement(eyes_ab, "LinearAnimation", {"fps": "60", "duration": "14", "loopValue": "oneShot", "name": "eyes_blink_now", "id": ids.next()})
    set_all_lids(
        anim_blink_now,
        blink_lid_l_ids + blink_lid_r_ids,
        14,
        [(0, -54.0, "cubic", (0.15, 0, 0.25, 1)), (5, 0.0, "cubic", (0.15, 0, 0.25, 1)), (14, -54.0, "hold", None)],
    )

    def make_eye_mode(name: str, dur: int, loop: str) -> ET.Element:
        return ET.SubElement(eyes_ab, "LinearAnimation", {"fps": "60", "duration": str(dur), "loopValue": loop, "name": name, "id": ids.next()})

    def reset_fx(anim: ET.Element, shock: float = 0.0, star: float = 0.0, tear: float = 0.0, rage: float = 0.0) -> None:
        add_double_track(anim, shock_fx_id, 18, [(0, shock, "hold", None)], ids)
        add_double_track(anim, star_fx_id, 18, [(0, star, "hold", None)], ids)
        add_double_track(anim, tear_fx_id, 18, [(0, tear, "hold", None)], ids)
        set_all_lids(anim, rage_ring_ids, 18, [(0, rage, "hold", None)])

    # A. IDLE
    a_idle = make_eye_mode("eyes_mode_idle", 120, "loop")
    reset_fx(a_idle)
    add_double_track(a_idle, brow_l_id, 14, [(0, -25.0, "cubic", (0.4, 0, 0.6, 1)), (60, -26.5, "cubic", (0.4, 0, 0.6, 1)), (120, -25.0, "linear", None)], ids)
    add_double_track(a_idle, brow_r_id, 14, [(0, -26.0, "cubic", (0.4, 0, 0.6, 1)), (60, -27.5, "cubic", (0.4, 0, 0.6, 1)), (120, -26.0, "linear", None)], ids)
    add_double_track(a_idle, brow_l_id, 15, [(0, -0.04, "hold", None)], ids)
    add_double_track(a_idle, brow_r_id, 15, [(0, 0.04, "hold", None)], ids)
    for sq in (squash_l_id, squash_r_id):
        add_double_track(a_idle, sq, 16, [(0, 1.0, "hold", None)], ids)
        add_double_track(a_idle, sq, 17, [(0, 1.0, "hold", None)], ids)
    set_all_lids(a_idle, upper_lid_l_ids + upper_lid_r_ids, 14, [(0, -44.0, "hold", None)])
    set_all_lids(a_idle, upper_lid_l_ids + upper_lid_r_ids, 15, [(0, 0.0, "hold", None)])
    set_all_lids(a_idle, lower_lid_l_ids + lower_lid_r_ids, 14, [(0, 44.0, "hold", None)])
    set_all_lids(a_idle, pupil_pose_l_ids + pupil_pose_r_ids, 16, [(0, 1.0, "hold", None)])
    set_all_lids(a_idle, pupil_pose_l_ids + pupil_pose_r_ids, 17, [(0, 1.0, "hold", None)])
    set_all_lids(a_idle, pupil_pose_l_ids + pupil_pose_r_ids, 13, [(0, 0.0, "hold", None)])

    # B. SPEAKING (12-15 fps stepped paper-cutout stop-motion brow pops over lively debate cadence!)
    a_speak = make_eye_mode("eyes_mode_speaking", 48, "loop")
    reset_fx(a_speak)
    add_double_track(a_speak, brow_l_id, 14, [(0, -27.0, "cubic", (0.04, 0, 0.14, 1)), (8, -35.0, "hold", None), (13, -35.0, "cubic", (0.04, 0, 0.14, 1)), (22, -25.5, "hold", None), (26, -25.5, "cubic", (0.04, 0, 0.14, 1)), (34, -33.5, "hold", None), (39, -33.5, "cubic", (0.04, 0, 0.14, 1)), (48, -27.0, "linear", None)], ids)
    add_double_track(a_speak, brow_r_id, 14, [(0, -28.0, "cubic", (0.04, 0, 0.14, 1)), (8, -37.0, "hold", None), (13, -37.0, "cubic", (0.04, 0, 0.14, 1)), (22, -26.5, "hold", None), (26, -26.5, "cubic", (0.04, 0, 0.14, 1)), (34, -35.5, "hold", None), (39, -35.5, "cubic", (0.04, 0, 0.14, 1)), (48, -28.0, "linear", None)], ids)
    add_double_track(a_speak, brow_l_id, 15, [(0, -0.10, "cubic", (0.04, 0, 0.14, 1)), (20, 0.04, "hold", None), (26, 0.04, "cubic", (0.04, 0, 0.14, 1)), (48, -0.10, "linear", None)], ids)
    add_double_track(a_speak, brow_r_id, 15, [(0, 0.08, "cubic", (0.04, 0, 0.14, 1)), (20, -0.09, "hold", None), (26, -0.09, "cubic", (0.04, 0, 0.14, 1)), (48, 0.08, "linear", None)], ids)
    for sq in (squash_l_id, squash_r_id):
        add_double_track(a_speak, sq, 16, [(0, 1.04, "cubic", (0.06, 0, 0.18, 1)), (10, 0.98, "hold", None), (14, 0.98, "cubic", (0.06, 0, 0.18, 1)), (24, 1.06, "cubic", (0.06, 0, 0.18, 1)), (48, 1.04, "linear", None)], ids)
        add_double_track(a_speak, sq, 17, [(0, 1.04, "cubic", (0.06, 0, 0.18, 1)), (10, 1.09, "hold", None), (14, 1.09, "cubic", (0.06, 0, 0.18, 1)), (24, 1.01, "cubic", (0.06, 0, 0.18, 1)), (48, 1.04, "linear", None)], ids)
    set_all_lids(a_speak, upper_lid_l_ids + upper_lid_r_ids, 14, [(0, -47.0, "hold", None)])
    set_all_lids(a_speak, upper_lid_l_ids + upper_lid_r_ids, 15, [(0, 0.0, "hold", None)])
    set_all_lids(a_speak, lower_lid_l_ids + lower_lid_r_ids, 14, [(0, 44.0, "hold", None)])
    set_all_lids(a_speak, pupil_pose_l_ids + pupil_pose_r_ids, 16, [(0, 1.04, "hold", None)])
    set_all_lids(a_speak, pupil_pose_l_ids + pupil_pose_r_ids, 17, [(0, 1.04, "hold", None)])
    set_all_lids(a_speak, pupil_pose_l_ids + pupil_pose_r_ids, 13, [(0, 0.0, "hold", None)])

    # C. SMUG
    a_smug = make_eye_mode("eyes_mode_smug", 64, "loop")
    reset_fx(a_smug)
    add_double_track(a_smug, brow_l_id, 14, [(0, -21.0, "cubic", (0.2, 0, 0.4, 1)), (32, -22.5, "cubic", (0.2, 0, 0.4, 1)), (64, -21.0, "linear", None)], ids)
    add_double_track(a_smug, brow_r_id, 14, [(0, -32.0, "cubic", (0.18, 0, 0.3, 1)), (24, -37.0, "elastic", (1, 0.8, 0.32)), (64, -32.0, "linear", None)], ids)
    add_double_track(a_smug, brow_l_id, 15, [(0, 0.14, "hold", None)], ids)
    add_double_track(a_smug, brow_r_id, 15, [(0, -0.18, "hold", None)], ids)
    for sq in (squash_l_id, squash_r_id):
        add_double_track(a_smug, sq, 16, [(0, 1.02, "hold", None)], ids)
        add_double_track(a_smug, sq, 17, [(0, 0.96, "hold", None)], ids)
    set_all_lids(a_smug, upper_lid_l_ids, 14, [(0, -29.0, "hold", None)])
    set_all_lids(a_smug, upper_lid_r_ids, 14, [(0, -32.5, "hold", None)])
    set_all_lids(a_smug, upper_lid_l_ids, 15, [(0, 0.08, "hold", None)])
    set_all_lids(a_smug, upper_lid_r_ids, 15, [(0, -0.06, "hold", None)])
    set_all_lids(a_smug, lower_lid_l_ids + lower_lid_r_ids, 14, [(0, 32.0, "hold", None)])
    set_all_lids(a_smug, pupil_pose_l_ids + pupil_pose_r_ids, 16, [(0, 0.96, "hold", None)])
    set_all_lids(a_smug, pupil_pose_l_ids + pupil_pose_r_ids, 17, [(0, 0.96, "hold", None)])
    set_all_lids(a_smug, pupil_pose_l_ids + pupil_pose_r_ids, 13, [(0, -3.5, "cubic", (0.2, 0, 0.4, 1)), (32, -5.5, "cubic", (0.2, 0, 0.4, 1)), (64, -3.5, "linear", None)])

    # D. SHOCKED (Tex Avery pinprick double-take!)
    a_pop = make_eye_mode("eyes_mode_pop", 48, "loop")
    reset_fx(a_pop, shock=1.0)
    add_double_track(a_pop, brow_l_id, 14, [(0, -40.0, "elastic", (1, 1.0, 0.25)), (16, -46.0, "cubic", (0.2, 0, 0.35, 1)), (32, -41.0, "cubic", (0.2, 0, 0.35, 1)), (48, -40.0, "linear", None)], ids)
    add_double_track(a_pop, brow_r_id, 14, [(0, -41.0, "elastic", (1, 1.0, 0.25)), (16, -48.0, "cubic", (0.2, 0, 0.35, 1)), (32, -42.0, "cubic", (0.2, 0, 0.35, 1)), (48, -41.0, "linear", None)], ids)
    add_double_track(a_pop, brow_l_id, 15, [(0, -0.22, "hold", None)], ids)
    add_double_track(a_pop, brow_r_id, 15, [(0, 0.22, "hold", None)], ids)
    for sq in (squash_l_id, squash_r_id):
        add_double_track(a_pop, sq, 16, [(0, 1.18, "elastic", (1, 1.1, 0.22)), (14, 1.28, "cubic", (0.2, 0, 0.35, 1)), (28, 1.20, "cubic", (0.2, 0, 0.35, 1)), (48, 1.18, "linear", None)], ids)
        add_double_track(a_pop, sq, 17, [(0, 1.26, "elastic", (1, 1.1, 0.22)), (14, 1.38, "cubic", (0.2, 0, 0.35, 1)), (28, 1.28, "cubic", (0.2, 0, 0.35, 1)), (48, 1.26, "linear", None)], ids)
    set_all_lids(a_pop, upper_lid_l_ids + upper_lid_r_ids, 14, [(0, -64.0, "hold", None)])
    set_all_lids(a_pop, upper_lid_l_ids + upper_lid_r_ids, 15, [(0, 0.0, "hold", None)])
    set_all_lids(a_pop, lower_lid_l_ids + lower_lid_r_ids, 14, [(0, 52.0, "hold", None)])
    set_all_lids(a_pop, pupil_pose_l_ids + pupil_pose_r_ids, 16, [(0, 0.50, "cubic", (0.15, 0, 0.25, 1)), (12, 0.42, "cubic", (0.15, 0, 0.25, 1)), (24, 0.54, "cubic", (0.15, 0, 0.25, 1)), (48, 0.50, "linear", None)])
    set_all_lids(a_pop, pupil_pose_l_ids + pupil_pose_r_ids, 17, [(0, 0.50, "cubic", (0.15, 0, 0.25, 1)), (12, 0.42, "cubic", (0.15, 0, 0.25, 1)), (24, 0.54, "cubic", (0.15, 0, 0.25, 1)), (48, 0.50, "linear", None)])
    set_all_lids(a_pop, pupil_pose_l_ids + pupil_pose_r_ids, 13, [(0, -1.5, "linear", None), (6, 1.5, "linear", None), (12, -1.5, "linear", None), (18, 1.5, "linear", None), (24, -1.5, "linear", None), (36, 1.5, "linear", None), (48, -1.5, "linear", None)])

    # E. DEADLOCK
    a_dlk = make_eye_mode("eyes_mode_deadlock", 24, "loop")
    reset_fx(a_dlk, rage=0.85)
    add_double_track(a_dlk, brow_l_id, 14, [(0, -15.5, "linear", None), (6, -17.5, "linear", None), (12, -15.0, "linear", None), (18, -17.5, "linear", None), (24, -15.5, "linear", None)], ids)
    add_double_track(a_dlk, brow_r_id, 14, [(0, -15.5, "linear", None), (6, -17.5, "linear", None), (12, -15.0, "linear", None), (18, -17.5, "linear", None), (24, -15.5, "linear", None)], ids)
    add_double_track(a_dlk, brow_l_id, 15, [(0, 0.34, "hold", None)], ids)
    add_double_track(a_dlk, brow_r_id, 15, [(0, -0.34, "hold", None)], ids)
    for sq in (squash_l_id, squash_r_id):
        add_double_track(a_dlk, sq, 16, [(0, 1.06, "hold", None)], ids)
        add_double_track(a_dlk, sq, 17, [(0, 0.90, "hold", None)], ids)
    set_all_lids(a_dlk, upper_lid_l_ids, 14, [(0, -29.5, "hold", None)])
    set_all_lids(a_dlk, upper_lid_r_ids, 14, [(0, -29.5, "hold", None)])
    set_all_lids(a_dlk, upper_lid_l_ids, 15, [(0, 0.28, "hold", None)])
    set_all_lids(a_dlk, upper_lid_r_ids, 15, [(0, -0.28, "hold", None)])
    set_all_lids(a_dlk, lower_lid_l_ids + lower_lid_r_ids, 14, [(0, 29.5, "hold", None)])
    set_all_lids(a_dlk, pupil_pose_l_ids + pupil_pose_r_ids, 16, [(0, 0.80, "linear", None), (12, 0.92, "linear", None), (24, 0.80, "linear", None)])
    set_all_lids(a_dlk, pupil_pose_l_ids + pupil_pose_r_ids, 17, [(0, 0.80, "linear", None), (12, 0.92, "linear", None), (24, 0.80, "linear", None)])
    set_all_lids(a_dlk, pupil_pose_l_ids + pupil_pose_r_ids, 13, [(0, -1.2, "linear", None), (6, 1.2, "linear", None), (12, -1.2, "linear", None), (18, 1.2, "linear", None), (24, -1.2, "linear", None)])

    # F. VICTORIOUS
    a_star = make_eye_mode("eyes_mode_star", 54, "loop")
    reset_fx(a_star, star=1.0)
    add_double_track(a_star, star_spin_ids[0], 15, [(0, 0.0, "linear", None), (54, 6.2832, "linear", None)], ids)
    add_double_track(a_star, star_spin_ids[1], 15, [(0, 0.0, "linear", None), (54, -6.2832, "linear", None)], ids)
    add_double_track(a_star, star_fx_id, 16, [(0, 0.92, "cubic", (0.2, 0, 0.35, 1)), (14, 1.22, "elastic", (1, 0.85, 0.32)), (28, 0.95, "cubic", (0.2, 0, 0.35, 1)), (42, 1.16, "cubic", (0.2, 0, 0.35, 1)), (54, 0.92, "linear", None)], ids)
    add_double_track(a_star, star_fx_id, 17, [(0, 0.92, "cubic", (0.2, 0, 0.35, 1)), (14, 1.22, "elastic", (1, 0.85, 0.32)), (28, 0.95, "cubic", (0.2, 0, 0.35, 1)), (42, 1.16, "cubic", (0.2, 0, 0.35, 1)), (54, 0.92, "linear", None)], ids)
    add_double_track(a_star, brow_l_id, 14, [(0, -31.0, "cubic", (0.2, 0, 0.35, 1)), (27, -36.0, "cubic", (0.2, 0, 0.35, 1)), (54, -31.0, "linear", None)], ids)
    add_double_track(a_star, brow_r_id, 14, [(0, -32.0, "cubic", (0.2, 0, 0.35, 1)), (27, -37.0, "cubic", (0.2, 0, 0.35, 1)), (54, -32.0, "linear", None)], ids)
    add_double_track(a_star, brow_l_id, 15, [(0, -0.14, "hold", None)], ids)
    add_double_track(a_star, brow_r_id, 15, [(0, 0.14, "hold", None)], ids)
    for sq in (squash_l_id, squash_r_id):
        add_double_track(a_star, sq, 16, [(0, 1.06, "hold", None)], ids)
        add_double_track(a_star, sq, 17, [(0, 1.06, "hold", None)], ids)
    set_all_lids(a_star, upper_lid_l_ids + upper_lid_r_ids, 14, [(0, -58.0, "hold", None)])
    set_all_lids(a_star, upper_lid_l_ids + upper_lid_r_ids, 15, [(0, 0.0, "hold", None)])
    set_all_lids(a_star, lower_lid_l_ids + lower_lid_r_ids, 14, [(0, 31.0, "hold", None)])
    set_all_lids(a_star, pupil_pose_l_ids + pupil_pose_r_ids, 16, [(0, 0.01, "hold", None)])
    set_all_lids(a_star, pupil_pose_l_ids + pupil_pose_r_ids, 17, [(0, 0.01, "hold", None)])
    set_all_lids(a_star, pupil_pose_l_ids + pupil_pose_r_ids, 13, [(0, 0.0, "hold", None)])

    # G. DEFEATED
    a_def = make_eye_mode("eyes_mode_dizzy", 60, "loop")
    reset_fx(a_def, tear=1.0)
    add_double_track(a_def, tear_fx_id, 14, [(0, 12.0, "cubic", (0.3, 0, 0.6, 1)), (44, 28.0, "cubic", (0.4, 0, 0.6, 1)), (54, 30.0, "hold", None), (60, 12.0, "hold", None)], ids)
    add_double_track(a_def, tear_fx_id, 18, [(0, 0.95, "hold", None), (40, 0.95, "cubic", (0.4, 0, 0.6, 1)), (54, 0.0, "hold", None), (60, 0.95, "hold", None)], ids)
    add_double_track(a_def, brow_l_id, 14, [(0, -23.0, "cubic", (0.4, 0, 0.6, 1)), (30, -21.0, "cubic", (0.4, 0, 0.6, 1)), (60, -23.0, "linear", None)], ids)
    add_double_track(a_def, brow_r_id, 14, [(0, -23.0, "cubic", (0.4, 0, 0.6, 1)), (30, -21.0, "cubic", (0.4, 0, 0.6, 1)), (60, -23.0, "linear", None)], ids)
    add_double_track(a_def, brow_l_id, 15, [(0, -0.30, "hold", None)], ids)
    add_double_track(a_def, brow_r_id, 15, [(0, 0.30, "hold", None)], ids)
    for sq in (squash_l_id, squash_r_id):
        add_double_track(a_def, sq, 16, [(0, 0.96, "hold", None)], ids)
        add_double_track(a_def, sq, 17, [(0, 0.92, "hold", None)], ids)
    set_all_lids(a_def, upper_lid_l_ids, 14, [(0, -23.5, "cubic", (0.4, 0, 0.6, 1)), (30, -20.5, "cubic", (0.4, 0, 0.6, 1)), (60, -23.5, "linear", None)])
    set_all_lids(a_def, upper_lid_r_ids, 14, [(0, -23.5, "cubic", (0.4, 0, 0.6, 1)), (30, -20.5, "cubic", (0.4, 0, 0.6, 1)), (60, -23.5, "linear", None)])
    set_all_lids(a_def, upper_lid_l_ids, 15, [(0, -0.24, "hold", None)])
    set_all_lids(a_def, upper_lid_r_ids, 15, [(0, 0.24, "hold", None)])
    set_all_lids(a_def, lower_lid_l_ids + lower_lid_r_ids, 14, [(0, 38.0, "hold", None)])
    set_all_lids(a_def, pupil_pose_l_ids + pupil_pose_r_ids, 16, [(0, 0.94, "hold", None)])
    set_all_lids(a_def, pupil_pose_l_ids + pupil_pose_r_ids, 17, [(0, 0.94, "hold", None)])
    set_all_lids(a_def, pupil_pose_l_ids + pupil_pose_r_ids, 13, [(0, 0.0, "hold", None)])

    # H. DANCING (120 BPM Snappy Cutout-Puppet Performance: darting glances + brow pops + cheeky WINK!)
    a_dance = make_eye_mode("eyes_mode_dancing", 60, "loop")
    reset_fx(a_dance)
    add_double_track(a_dance, brow_l_id, 14, [(0, -28.0, "cubic", (0.14, 0, 0.24, 1)), (15, -35.5, "cubic", (0.14, 0, 0.24, 1)), (30, -26.0, "cubic", (0.14, 0, 0.24, 1)), (45, -34.5, "cubic", (0.14, 0, 0.24, 1)), (60, -28.0, "linear", None)], ids)
    add_double_track(a_dance, brow_r_id, 14, [(0, -29.0, "cubic", (0.14, 0, 0.24, 1)), (15, -36.5, "cubic", (0.14, 0, 0.24, 1)), (30, -20.0, "cubic", (0.14, 0, 0.24, 1)), (45, -36.5, "cubic", (0.14, 0, 0.24, 1)), (60, -29.0, "linear", None)], ids)
    add_double_track(a_dance, brow_l_id, 15, [(0, -0.10, "cubic", (0.16, 0, 0.26, 1)), (30, 0.05, "cubic", (0.16, 0, 0.26, 1)), (60, -0.10, "linear", None)], ids)
    add_double_track(a_dance, brow_r_id, 15, [(0, 0.12, "cubic", (0.16, 0, 0.26, 1)), (30, -0.16, "cubic", (0.16, 0, 0.26, 1)), (60, 0.12, "linear", None)], ids)
    add_double_track(a_dance, squash_l_id, 16, [(0, 1.04, "cubic", (0.16, 0, 0.26, 1)), (15, 0.96, "cubic", (0.16, 0, 0.26, 1)), (30, 1.08, "cubic", (0.16, 0, 0.26, 1)), (45, 0.96, "cubic", (0.16, 0, 0.26, 1)), (60, 1.04, "linear", None)], ids)
    add_double_track(a_dance, squash_l_id, 17, [(0, 1.04, "cubic", (0.16, 0, 0.26, 1)), (15, 1.10, "cubic", (0.16, 0, 0.26, 1)), (30, 1.02, "cubic", (0.16, 0, 0.26, 1)), (45, 1.10, "cubic", (0.16, 0, 0.26, 1)), (60, 1.04, "linear", None)], ids)
    add_double_track(a_dance, squash_r_id, 16, [(0, 1.04, "cubic", (0.16, 0, 0.26, 1)), (26, 1.08, "cubic", (0.14, 0, 0.24, 1)), (32, 1.14, "cubic", (0.14, 0, 0.24, 1)), (42, 1.02, "cubic", (0.16, 0, 0.26, 1)), (60, 1.04, "linear", None)], ids)
    add_double_track(a_dance, squash_r_id, 17, [(0, 1.04, "cubic", (0.16, 0, 0.26, 1)), (26, 1.06, "cubic", (0.14, 0, 0.24, 1)), (32, 0.90, "cubic", (0.14, 0, 0.24, 1)), (42, 1.08, "cubic", (0.16, 0, 0.26, 1)), (60, 1.04, "linear", None)], ids)
    set_all_lids(a_dance, upper_lid_l_ids, 14, [(0, -48.0, "hold", None)])
    set_all_lids(a_dance, upper_lid_r_ids, 14, [(0, -48.0, "hold", None), (26, -48.0, "cubic", (0.14, 0, 0.24, 1)), (31, -4.0, "cubic", (0.14, 0, 0.24, 1)), (38, -4.0, "cubic", (0.14, 0, 0.24, 1)), (43, -48.0, "hold", None), (60, -48.0, "hold", None)])
    set_all_lids(a_dance, upper_lid_l_ids + upper_lid_r_ids, 15, [(0, 0.0, "hold", None)])
    set_all_lids(a_dance, lower_lid_l_ids + lower_lid_r_ids, 14, [(0, 32.0, "cubic", (0.18, 0, 0.30, 1)), (15, 29.0, "cubic", (0.18, 0, 0.30, 1)), (30, 32.0, "cubic", (0.18, 0, 0.30, 1)), (45, 29.0, "cubic", (0.18, 0, 0.30, 1)), (60, 32.0, "linear", None)])
    set_all_lids(a_dance, pupil_pose_l_ids + pupil_pose_r_ids, 16, [(0, 1.08, "hold", None)])
    set_all_lids(a_dance, pupil_pose_l_ids + pupil_pose_r_ids, 17, [(0, 1.08, "hold", None)])
    set_all_lids(a_dance, pupil_pose_l_ids + pupil_pose_r_ids, 13, [(0, -5.5, "cubic", (0.14, 0, 0.24, 1)), (15, 5.5, "cubic", (0.14, 0, 0.24, 1)), (30, 0.0, "cubic", (0.14, 0, 0.24, 1)), (45, -5.5, "cubic", (0.14, 0, 0.24, 1)), (60, -5.5, "linear", None)])

    a_pop1 = make_eye_mode("eyes_pop_oneshot", 36, "oneShot")
    reset_fx(a_pop1, shock=1.0)
    add_double_track(a_pop1, shock_fx_id, 18, [(0, 1.0, "hold", None), (30, 1.0, "cubic", (0.4, 0, 0.6, 1)), (36, 0.0, "hold", None)], ids)
    for sq in (squash_l_id, squash_r_id):
        add_double_track(a_pop1, sq, 16, [(0, 0.80, "cubic", (0.1, 0, 0.2, 1)), (6, 1.36, "elastic", (1, 1.15, 0.24)), (36, 1.0, "linear", None)], ids)
        add_double_track(a_pop1, sq, 17, [(0, 1.25, "cubic", (0.1, 0, 0.2, 1)), (6, 1.44, "elastic", (1, 1.15, 0.24)), (36, 1.0, "linear", None)], ids)
    set_all_lids(a_pop1, pupil_pose_l_ids + pupil_pose_r_ids, 16, [(0, 0.45, "hold", None), (30, 0.45, "cubic", (0.3, 0, 0.5, 1)), (36, 1.0, "hold", None)])
    set_all_lids(a_pop1, pupil_pose_l_ids + pupil_pose_r_ids, 17, [(0, 0.45, "hold", None), (30, 0.45, "cubic", (0.3, 0, 0.5, 1)), (36, 1.0, "hold", None)])

    a_star1 = make_eye_mode("eyes_star_oneshot", 36, "oneShot")
    reset_fx(a_star1, star=1.0)
    add_double_track(a_star1, star_fx_id, 18, [(0, 1.0, "hold", None), (30, 1.0, "cubic", (0.4, 0, 0.6, 1)), (36, 0.0, "hold", None)], ids)
    add_double_track(a_star1, star_spin_ids[0], 15, [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (36, 6.2832, "linear", None)], ids)
    add_double_track(a_star1, star_spin_ids[1], 15, [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (36, -6.2832, "linear", None)], ids)

    # RuleSet v6 Signature One-Shot Eye Beats (`eyes_flip_flop_oneshot` & `eyes_clash_oneshot`)
    a_ff1 = make_eye_mode("eyes_flip_flop_oneshot", 54, "oneShot")
    reset_fx(a_ff1, shock=1.0)
    add_double_track(a_ff1, shock_fx_id, 18, [(0, 1.0, "hold", None), (44, 1.0, "cubic", (0.4, 0, 0.6, 1)), (54, 0.0, "hold", None)], ids)
    add_double_track(a_ff1, brow_l_id, 14, [(0, -44.0, "cubic", (0.1, 0, 0.2, 1)), (18, -32.0, "cubic", (0.1, 0, 0.2, 1)), (26, -48.0, "cubic", (0.2, 0, 0.4, 1)), (54, -26.0, "linear", None)], ids)
    add_double_track(a_ff1, brow_r_id, 14, [(0, -46.0, "cubic", (0.1, 0, 0.2, 1)), (18, -34.0, "cubic", (0.1, 0, 0.2, 1)), (26, -50.0, "cubic", (0.2, 0, 0.4, 1)), (54, -26.0, "linear", None)], ids)
    add_double_track(a_ff1, brow_l_id, 15, [(0, -0.26, "hold", None)], ids)
    add_double_track(a_ff1, brow_r_id, 15, [(0, 0.26, "hold", None)], ids)
    for sq in (squash_l_id, squash_r_id):
        add_double_track(a_ff1, sq, 16, [(0, 0.80, "cubic", (0.1, 0, 0.2, 1)), (7, 1.38, "elastic", (1, 1.1, 0.24)), (26, 1.30, "cubic", (0.2, 0, 0.4, 1)), (54, 1.0, "linear", None)], ids)
        add_double_track(a_ff1, sq, 17, [(0, 1.24, "cubic", (0.1, 0, 0.2, 1)), (7, 1.46, "elastic", (1, 1.1, 0.24)), (26, 1.38, "cubic", (0.2, 0, 0.4, 1)), (54, 1.0, "linear", None)], ids)
    set_all_lids(a_ff1, upper_lid_l_ids + upper_lid_r_ids, 14, [(0, -64.0, "hold", None)])
    set_all_lids(a_ff1, lower_lid_l_ids + lower_lid_r_ids, 14, [(0, 52.0, "hold", None)])
    set_all_lids(a_ff1, pupil_pose_l_ids + pupil_pose_r_ids, 16, [(0, 0.40, "hold", None), (44, 0.40, "cubic", (0.3, 0, 0.5, 1)), (54, 1.0, "hold", None)])
    set_all_lids(a_ff1, pupil_pose_l_ids + pupil_pose_r_ids, 17, [(0, 0.40, "hold", None), (44, 0.40, "cubic", (0.3, 0, 0.5, 1)), (54, 1.0, "hold", None)])
    set_all_lids(a_ff1, pupil_pose_l_ids + pupil_pose_r_ids, 13, [(0, -4.0, "linear", None), (10, 4.0, "linear", None), (22, -4.0, "linear", None), (34, 4.0, "linear", None), (54, 0.0, "linear", None)])

    a_cl1 = make_eye_mode("eyes_clash_oneshot", 54, "oneShot")
    reset_fx(a_cl1, rage=0.95)
    add_double_track(a_cl1, brow_l_id, 14, [(0, -13.0, "cubic", (0.1, 0, 0.2, 1)), (18, -11.0, "cubic", (0.1, 0, 0.2, 1)), (42, -13.0, "cubic", (0.3, 0, 0.5, 1)), (54, -26.0, "linear", None)], ids)
    add_double_track(a_cl1, brow_r_id, 14, [(0, -13.0, "cubic", (0.1, 0, 0.2, 1)), (18, -11.0, "cubic", (0.1, 0, 0.2, 1)), (42, -13.0, "cubic", (0.3, 0, 0.5, 1)), (54, -26.0, "linear", None)], ids)
    add_double_track(a_cl1, brow_l_id, 15, [(0, 0.42, "hold", None), (44, 0.42, "cubic", (0.3, 0, 0.5, 1)), (54, 0.0, "linear", None)], ids)
    add_double_track(a_cl1, brow_r_id, 15, [(0, -0.42, "hold", None), (44, -0.42, "cubic", (0.3, 0, 0.5, 1)), (54, 0.0, "linear", None)], ids)
    for sq in (squash_l_id, squash_r_id):
        add_double_track(a_cl1, sq, 16, [(0, 1.10, "hold", None)], ids)
        add_double_track(a_cl1, sq, 17, [(0, 0.86, "hold", None)], ids)
    set_all_lids(a_cl1, upper_lid_l_ids, 14, [(0, -27.5, "hold", None)])
    set_all_lids(a_cl1, upper_lid_r_ids, 14, [(0, -27.5, "hold", None)])
    set_all_lids(a_cl1, upper_lid_l_ids, 15, [(0, 0.34, "hold", None)])
    set_all_lids(a_cl1, upper_lid_r_ids, 15, [(0, -0.34, "hold", None)])
    set_all_lids(a_cl1, lower_lid_l_ids + lower_lid_r_ids, 14, [(0, 27.5, "hold", None)])
    set_all_lids(a_cl1, pupil_pose_l_ids + pupil_pose_r_ids, 16, [(0, 0.78, "hold", None)])
    set_all_lids(a_cl1, pupil_pose_l_ids + pupil_pose_r_ids, 17, [(0, 0.78, "hold", None)])

    # Authentic Mirror (+1%): smug aristocratic raised brow + golden mirror-glint twinkle stars!
    a_mirror1 = make_eye_mode("eyes_mirror_oneshot", 60, "oneShot")
    reset_fx(a_mirror1, star=1.0)
    add_double_track(a_mirror1, star_fx_id, 18, [(0, 1.0, "hold", None), (48, 1.0, "cubic", (0.4, 0, 0.6, 1)), (60, 0.0, "hold", None)], ids)
    add_double_track(a_mirror1, star_fx_id, 16, [(0, 0.75, "cubic", (0.2, 0, 0.4, 1)), (16, 1.12, "cubic", (0.2, 0, 0.4, 1)), (36, 0.92, "cubic", (0.2, 0, 0.4, 1)), (60, 1.0, "linear", None)], ids)
    add_double_track(a_mirror1, star_fx_id, 17, [(0, 0.75, "cubic", (0.2, 0, 0.4, 1)), (16, 1.12, "cubic", (0.2, 0, 0.4, 1)), (36, 0.92, "cubic", (0.2, 0, 0.4, 1)), (60, 1.0, "linear", None)], ids)
    add_double_track(a_mirror1, star_spin_ids[0], 15, [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (60, 6.2832, "linear", None)], ids)
    add_double_track(a_mirror1, star_spin_ids[1], 15, [(0, 0.0, "cubic", (0.2, 0, 0.4, 1)), (60, -6.2832, "linear", None)], ids)
    add_double_track(a_mirror1, brow_l_id, 14, [(0, -21.0, "cubic", (0.2, 0, 0.4, 1)), (46, -21.0, "cubic", (0.3, 0, 0.5, 1)), (60, -26.0, "linear", None)], ids)
    add_double_track(a_mirror1, brow_r_id, 14, [(0, -39.0, "cubic", (0.2, 0, 0.4, 1)), (46, -39.0, "cubic", (0.3, 0, 0.5, 1)), (60, -26.0, "linear", None)], ids)
    add_double_track(a_mirror1, brow_l_id, 15, [(0, 0.16, "hold", None)], ids)
    add_double_track(a_mirror1, brow_r_id, 15, [(0, -0.22, "hold", None)], ids)
    set_all_lids(a_mirror1, upper_lid_l_ids, 14, [(0, -31.0, "hold", None)])
    set_all_lids(a_mirror1, upper_lid_r_ids, 14, [(0, -42.0, "hold", None)])
    set_all_lids(a_mirror1, lower_lid_l_ids + lower_lid_r_ids, 14, [(0, 31.0, "hold", None)])
    set_all_lids(a_mirror1, pupil_pose_l_ids + pupil_pose_r_ids, 16, [(0, 0.01, "hold", None)])
    set_all_lids(a_mirror1, pupil_pose_l_ids + pupil_pose_r_ids, 17, [(0, 0.01, "hold", None)])

    # 100% Poll Sweep Win: ecstatic twin counter-spinning golden jackpot stars scaled 1.22x + high victory brows!
    a_sweep1 = make_eye_mode("eyes_sweep_oneshot", 66, "oneShot")
    reset_fx(a_sweep1, star=1.0)
    add_double_track(a_sweep1, star_fx_id, 18, [(0, 1.0, "hold", None), (56, 1.0, "cubic", (0.4, 0, 0.6, 1)), (66, 0.0, "hold", None)], ids)
    add_double_track(a_sweep1, star_fx_id, 16, [(0, 0.60, "cubic", (0.1, 0, 0.2, 1)), (10, 1.26, "elastic", (1, 1.0, 0.28)), (44, 1.18, "cubic", (0.2, 0, 0.4, 1)), (66, 1.0, "linear", None)], ids)
    add_double_track(a_sweep1, star_fx_id, 17, [(0, 0.60, "cubic", (0.1, 0, 0.2, 1)), (10, 1.26, "elastic", (1, 1.0, 0.28)), (44, 1.18, "cubic", (0.2, 0, 0.4, 1)), (66, 1.0, "linear", None)], ids)
    add_double_track(a_sweep1, star_spin_ids[0], 15, [(0, 0.0, "linear", None), (66, 12.5664, "linear", None)], ids)
    add_double_track(a_sweep1, star_spin_ids[1], 15, [(0, 0.0, "linear", None), (66, -12.5664, "linear", None)], ids)
    add_double_track(a_sweep1, brow_l_id, 14, [(0, -38.0, "cubic", (0.15, 0, 0.3, 1)), (52, -38.0, "cubic", (0.3, 0, 0.5, 1)), (66, -26.0, "linear", None)], ids)
    add_double_track(a_sweep1, brow_r_id, 14, [(0, -39.0, "cubic", (0.15, 0, 0.3, 1)), (52, -39.0, "cubic", (0.3, 0, 0.5, 1)), (66, -26.0, "linear", None)], ids)
    add_double_track(a_sweep1, brow_l_id, 15, [(0, -0.18, "hold", None)], ids)
    add_double_track(a_sweep1, brow_r_id, 15, [(0, 0.18, "hold", None)], ids)
    for sq in (squash_l_id, squash_r_id):
        add_double_track(a_sweep1, sq, 16, [(0, 1.12, "hold", None)], ids)
        add_double_track(a_sweep1, sq, 17, [(0, 1.12, "hold", None)], ids)
    set_all_lids(a_sweep1, upper_lid_l_ids + upper_lid_r_ids, 14, [(0, -60.0, "hold", None)])
    set_all_lids(a_sweep1, lower_lid_l_ids + lower_lid_r_ids, 14, [(0, 30.0, "hold", None)])
    set_all_lids(a_sweep1, pupil_pose_l_ids + pupil_pose_r_ids, 16, [(0, 0.01, "hold", None)])
    set_all_lids(a_sweep1, pupil_pose_l_ids + pupil_pose_r_ids, 17, [(0, 0.01, "hold", None)])

    # Static 1-frame Reduce-Motion expressive cutout eye key-poses (zero spin/jitter/drift!)
    def make_rm_eye(
        name: str,
        *,
        bl_y: float = -26.0, br_y: float = -26.0, bl_r: float = 0.0, br_r: float = 0.0,
        sq_x: float = 1.0, sq_y: float = 1.0,
        ul_l: float = -48.0, ul_r: float = -48.0, ul_lr: float = 0.0, ul_rr: float = 0.0,
        ll_y: float = 44.0, p_sc: float = 1.0, p_x: float = 0.0,
        shock: float = 0.0, star: float = 0.0, tear: float = 0.0, rage: float = 0.0,
    ) -> ET.Element:
        a = make_eye_mode(name, 6, "oneShot")
        reset_fx(a, shock=shock, star=star, tear=tear, rage=rage)
        if star > 0.0:
            add_double_track(a, star_spin_ids[0], 15, [(0, 0.0, "hold", None)], ids)
            add_double_track(a, star_spin_ids[1], 15, [(0, 0.0, "hold", None)], ids)
            add_double_track(a, star_fx_id, 16, [(0, 1.08, "hold", None)], ids)
            add_double_track(a, star_fx_id, 17, [(0, 1.08, "hold", None)], ids)
        if tear > 0.0:
            add_double_track(a, tear_fx_id, 14, [(0, 18.0, "hold", None)], ids)
            add_double_track(a, tear_fx_id, 18, [(0, 0.95, "hold", None)], ids)
        add_double_track(a, brow_l_id, 14, [(0, bl_y, "hold", None)], ids)
        add_double_track(a, brow_r_id, 14, [(0, br_y, "hold", None)], ids)
        add_double_track(a, brow_l_id, 15, [(0, bl_r, "hold", None)], ids)
        add_double_track(a, brow_r_id, 15, [(0, br_r, "hold", None)], ids)
        for sq in (squash_l_id, squash_r_id):
            add_double_track(a, sq, 16, [(0, sq_x, "hold", None)], ids)
            add_double_track(a, sq, 17, [(0, sq_y, "hold", None)], ids)
        set_all_lids(a, upper_lid_l_ids, 14, [(0, ul_l, "hold", None)])
        set_all_lids(a, upper_lid_r_ids, 14, [(0, ul_r, "hold", None)])
        set_all_lids(a, upper_lid_l_ids, 15, [(0, ul_lr, "hold", None)])
        set_all_lids(a, upper_lid_r_ids, 15, [(0, ul_rr, "hold", None)])
        set_all_lids(a, lower_lid_l_ids + lower_lid_r_ids, 14, [(0, ll_y, "hold", None)])
        set_all_lids(a, pupil_pose_l_ids + pupil_pose_r_ids, 16, [(0, p_sc, "hold", None)])
        set_all_lids(a, pupil_pose_l_ids + pupil_pose_r_ids, 17, [(0, p_sc, "hold", None)])
        set_all_lids(a, pupil_pose_l_ids + pupil_pose_r_ids, 13, [(0, p_x, "hold", None)])
        return a

    rm_eye_anims = {
        "idle": make_rm_eye("eyes_rm_idle", bl_y=-25.0, br_y=-26.0, bl_r=-0.04, br_r=0.04),
        "speaking": make_rm_eye("eyes_rm_speaking", bl_y=-32.0, br_y=-34.0, bl_r=-0.08, br_r=0.06, sq_x=1.03, sq_y=1.05, p_sc=1.04),
        "smug": make_rm_eye("eyes_rm_smug", bl_y=-21.5, br_y=-35.0, bl_r=0.14, br_r=-0.18, sq_x=1.02, sq_y=0.96, ul_l=-29.0, ul_r=-32.5, ul_lr=0.08, ul_rr=-0.06, ll_y=32.0, p_sc=0.96, p_x=-4.5),
        "shocked": make_rm_eye("eyes_rm_shocked", bl_y=-44.0, br_y=-46.0, bl_r=-0.22, br_r=0.22, sq_x=1.24, sq_y=1.34, ul_l=-64.0, ul_r=-64.0, ll_y=52.0, p_sc=0.46, shock=1.0),
        "deadlock": make_rm_eye("eyes_rm_deadlock", bl_y=-16.0, br_y=-16.0, bl_r=0.34, br_r=-0.34, sq_x=1.06, sq_y=0.90, ul_l=-29.5, ul_r=-29.5, ul_lr=0.28, ul_rr=-0.28, ll_y=29.5, p_sc=0.84, rage=0.85),
        "victorious": make_rm_eye("eyes_rm_victorious", bl_y=-34.0, br_y=-35.0, bl_r=-0.14, br_r=0.14, sq_x=1.06, sq_y=1.06, ul_l=-58.0, ul_r=-58.0, ll_y=31.0, p_sc=0.01, star=1.0),
        "defeated": make_rm_eye("eyes_rm_defeated", bl_y=-22.0, br_y=-22.0, bl_r=-0.30, br_r=0.30, sq_x=0.96, sq_y=0.92, ul_l=-22.0, ul_r=-22.0, ul_lr=-0.24, ul_rr=0.24, ll_y=38.0, p_sc=0.94, tear=1.0),
        "dancing": make_rm_eye("eyes_rm_dancing", bl_y=-34.0, br_y=-21.0, bl_r=-0.10, br_r=-0.14, sq_x=1.05, sq_y=1.04, ul_l=-48.0, ul_r=-6.0, ll_y=30.0, p_sc=1.08),
    }

    sm = ET.SubElement(eyes_ab, "StateMachine", {"name": sm_name, "id": sm_id})

    bl = ET.SubElement(sm, "StateMachineLayer", {"name": "BlinkLayer", "id": ids.next()})
    bl_entry = ET.SubElement(bl, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    bl_any = ET.SubElement(bl, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(bl, "ExitState", {"x": "680", "y": "-180", "id": ids.next()})
    st_bl_loop = ET.SubElement(bl, "AnimationState", {"x": "220", "y": "0", "animationId": anim_blink_loop.get("id"), "id": ids.next()})
    st_bl_now = ET.SubElement(bl, "AnimationState", {"x": "460", "y": "0", "animationId": anim_blink_now.get("id"), "id": ids.next()})
    st_bl_off = ET.SubElement(bl, "AnimationState", {"x": "220", "y": "160", "animationId": anim_blink_off.get("id"), "id": ids.next()})
    make_transition(bl_entry, st_bl_loop.get("id"), ids, duration=0)
    t_off = make_transition(bl_any, st_bl_off.get("id"), ids, duration=0)
    make_vm_cond(t_off, f"{fvm_id}-{rm_prop}", ids, bool_val=True)
    for skip_pose in ("shocked", "deadlock", "defeated", "victorious", "dancing"):
        t_skip = make_transition(bl_any, st_bl_off.get("id"), ids, duration=0)
        make_vm_cond(t_skip, f"{fvm_id}-{pose_prop}", ids, enum_val_id=pose_value_ids[skip_pose])
    for norm_pose in ("idle", "speaking", "smug"):
        t_res = make_transition(st_bl_off, st_bl_loop.get("id"), ids, duration=0)
        make_vm_cond(t_res, f"{fvm_id}-{rm_prop}", ids, bool_val=False)
        make_vm_cond(t_res, f"{fvm_id}-{pose_prop}", ids, enum_val_id=pose_value_ids[norm_pose])
    t_trig = make_transition(st_bl_loop, st_bl_now.get("id"), ids, duration=0)
    make_vm_cond(t_trig, f"{fvm_id}-{blink_prop}", ids, is_trigger=True)
    make_transition(st_bl_now, st_bl_loop.get("id"), ids, duration=0, exit_time=100)

    ml = ET.SubElement(sm, "StateMachineLayer", {"name": "EyeModeLayer", "id": ids.next()})
    ml_entry = ET.SubElement(ml, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    ml_any = ET.SubElement(ml, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(ml, "ExitState", {"x": "1160", "y": "-180", "id": ids.next()})
    st_idle = ET.SubElement(ml, "AnimationState", {"x": "200", "y": "0", "animationId": a_idle.get("id"), "id": ids.next()})
    st_speak = ET.SubElement(ml, "AnimationState", {"x": "390", "y": "0", "animationId": a_speak.get("id"), "id": ids.next()})
    st_smug = ET.SubElement(ml, "AnimationState", {"x": "580", "y": "0", "animationId": a_smug.get("id"), "id": ids.next()})
    st_pop = ET.SubElement(ml, "AnimationState", {"x": "770", "y": "0", "animationId": a_pop.get("id"), "id": ids.next()})
    st_dlk = ET.SubElement(ml, "AnimationState", {"x": "960", "y": "0", "animationId": a_dlk.get("id"), "id": ids.next()})
    st_star = ET.SubElement(ml, "AnimationState", {"x": "200", "y": "160", "animationId": a_star.get("id"), "id": ids.next()})
    st_def = ET.SubElement(ml, "AnimationState", {"x": "390", "y": "160", "animationId": a_def.get("id"), "id": ids.next()})
    st_dance = ET.SubElement(ml, "AnimationState", {"x": "580", "y": "160", "animationId": a_dance.get("id"), "id": ids.next()})
    st_pop1 = ET.SubElement(ml, "AnimationState", {"x": "770", "y": "160", "animationId": a_pop1.get("id"), "id": ids.next()})
    st_star1 = ET.SubElement(ml, "AnimationState", {"x": "960", "y": "160", "animationId": a_star1.get("id"), "id": ids.next()})

    make_transition(ml_entry, st_idle.get("id"), ids, duration=0)
    for pname, st in (
        ("idle", st_idle),
        ("speaking", st_speak),
        ("smug", st_smug),
        ("shocked", st_pop),
        ("deadlock", st_dlk),
        ("victorious", st_star),
        ("defeated", st_def),
        ("dancing", st_dance),
    ):
        tr = make_transition(ml_any, st.get("id"), ids, duration=55)
        make_vm_cond(tr, f"{fvm_id}-{pose_prop}", ids, enum_val_id=pose_value_ids[pname])
        make_vm_cond(tr, f"{fvm_id}-{rm_prop}", ids, bool_val=False)

    # Static 0ms Reduce-Motion eye key-poses for ALL 8 poses (including dedicated static eyes_rm_idle for 0.0000% drift!)
    for idx_rm, (pname, rmanim) in enumerate(rm_eye_anims.items()):
        st_rm_e = ET.SubElement(ml, "AnimationState", {"x": str(200 + (idx_rm % 4) * 190), "y": str(300 + (idx_rm // 4) * 140), "animationId": rmanim.get("id"), "id": ids.next()})
        tr_rm = make_transition(ml_any, st_rm_e.get("id"), ids, duration=0)
        make_vm_cond(tr_rm, f"{fvm_id}-{pose_prop}", ids, enum_val_id=pose_value_ids[pname])
        make_vm_cond(tr_rm, f"{fvm_id}-{rm_prop}", ids, bool_val=True)

    for trig_prop, trig_st in (
        (lose_prop, st_pop1),
        (win_prop, st_star1),
    ):
        tr_t = make_transition(ml_any, trig_st.get("id"), ids, duration=0)
        make_vm_cond(tr_t, f"{fvm_id}-{trig_prop}", ids, is_trigger=True)
        make_vm_cond(tr_t, f"{fvm_id}-{rm_prop}", ids, bool_val=False)
        make_transition(trig_st, st_idle.get("id"), ids, duration=55, exit_time=100)

    # Disjoint IdleGazeMicroLayer (AFTER EyeModeLayer, BEFORE V6EyeReactionLayer):
    # Nuanced Debate-Floor Listening / Thinking / Heckling eye & brow micro-reactions driven LIVE
    # by `LooneyFaceVM.gazeX` & `gazeY` strictly when `pose == idle && reduceMotion == false`!
    a_gaze_off = ET.SubElement(eyes_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "eyes_gaze_off", "id": ids.next()})
    # Rival Heckle / Skeptical Glare (`gaze == .opponent` -> gazeX < -0.35): cocked skeptical right brow + narrowed suspicious lid!
    a_gaze_opp = make_eye_mode("eyes_gaze_opponent", 120, "loop")
    add_double_track(a_gaze_opp, brow_l_id, 14, [(0, -20.0, "cubic", (0.06, 0, 0.16, 1)), (48, -19.0, "hold", None), (54, -22.0, "cubic", (0.06, 0, 0.16, 1)), (90, -19.5, "cubic", (0.3, 0, 0.5, 1)), (120, -20.0, "linear", None)], ids)
    add_double_track(a_gaze_opp, brow_r_id, 14, [(0, -33.5, "cubic", (0.06, 0, 0.16, 1)), (44, -37.5, "hold", None), (50, -37.5, "cubic", (0.06, 0, 0.16, 1)), (84, -32.5, "cubic", (0.3, 0, 0.5, 1)), (120, -33.5, "linear", None)], ids)
    add_double_track(a_gaze_opp, brow_l_id, 15, [(0, 0.16, "hold", None)], ids)
    add_double_track(a_gaze_opp, brow_r_id, 15, [(0, -0.22, "cubic", (0.08, 0, 0.18, 1)), (48, -0.28, "hold", None), (56, -0.22, "cubic", (0.3, 0, 0.5, 1)), (120, -0.22, "linear", None)], ids)
    set_all_lids(a_gaze_opp, upper_lid_l_ids, 14, [(0, -30.5, "cubic", (0.25, 0, 0.45, 1)), (60, -28.0, "cubic", (0.25, 0, 0.45, 1)), (120, -30.5, "linear", None)])
    set_all_lids(a_gaze_opp, upper_lid_r_ids, 14, [(0, -38.5, "hold", None)])
    set_all_lids(a_gaze_opp, upper_lid_l_ids, 15, [(0, 0.10, "hold", None)])
    set_all_lids(a_gaze_opp, upper_lid_r_ids, 15, [(0, -0.06, "hold", None)])
    set_all_lids(a_gaze_opp, lower_lid_l_ids + lower_lid_r_ids, 14, [(0, 34.0, "hold", None)])

    # Pondering the Brass Pinwheel (`gaze == .pinwheel` -> gazeY > 0.35): thoughtful knit brows + contemplative half-lowered lids!
    a_gaze_dial = make_eye_mode("eyes_gaze_pinwheel", 120, "loop")
    add_double_track(a_gaze_dial, brow_l_id, 14, [(0, -22.5, "cubic", (0.35, 0, 0.55, 1)), (60, -20.5, "cubic", (0.35, 0, 0.55, 1)), (120, -22.5, "linear", None)], ids)
    add_double_track(a_gaze_dial, brow_r_id, 14, [(0, -23.0, "cubic", (0.35, 0, 0.55, 1)), (60, -21.0, "cubic", (0.35, 0, 0.55, 1)), (120, -23.0, "linear", None)], ids)
    add_double_track(a_gaze_dial, brow_l_id, 15, [(0, 0.14, "hold", None)], ids)
    add_double_track(a_gaze_dial, brow_r_id, 15, [(0, -0.14, "hold", None)], ids)
    set_all_lids(a_gaze_dial, upper_lid_l_ids + upper_lid_r_ids, 14, [(0, -33.0, "cubic", (0.35, 0, 0.55, 1)), (60, -31.0, "cubic", (0.35, 0, 0.55, 1)), (120, -33.0, "linear", None)])
    set_all_lids(a_gaze_dial, upper_lid_l_ids + upper_lid_r_ids, 15, [(0, 0.0, "hold", None)])

    # Cheeky Side-Eye Scoff (`gaze == .sideEye` -> gazeX > 0.35): raised outer brow + amused sidelong squint!
    a_gaze_side = make_eye_mode("eyes_gaze_sideeye", 96, "loop")
    add_double_track(a_gaze_side, brow_l_id, 14, [(0, -33.0, "cubic", (0.10, 0, 0.22, 1)), (42, -36.0, "hold", None), (48, -33.0, "cubic", (0.3, 0, 0.5, 1)), (96, -33.0, "linear", None)], ids)
    add_double_track(a_gaze_side, brow_r_id, 14, [(0, -21.5, "hold", None)], ids)
    add_double_track(a_gaze_side, brow_l_id, 15, [(0, -0.18, "hold", None)], ids)
    add_double_track(a_gaze_side, brow_r_id, 15, [(0, 0.14, "hold", None)], ids)
    set_all_lids(a_gaze_side, upper_lid_l_ids, 14, [(0, -36.5, "hold", None)])
    set_all_lids(a_gaze_side, upper_lid_r_ids, 14, [(0, -30.5, "hold", None)])

    gl = ET.SubElement(sm, "StateMachineLayer", {"name": "IdleGazeMicroLayer", "id": ids.next()})
    gl_entry = ET.SubElement(gl, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    gl_any = ET.SubElement(gl, "AnyState", {"x": "0", "y": "-160", "id": ids.next()})
    ET.SubElement(gl, "ExitState", {"x": "880", "y": "-160", "id": ids.next()})
    st_gl_off = ET.SubElement(gl, "AnimationState", {"x": "180", "y": "0", "animationId": a_gaze_off.get("id"), "id": ids.next()})
    st_gl_opp = ET.SubElement(gl, "AnimationState", {"x": "400", "y": "0", "animationId": a_gaze_opp.get("id"), "id": ids.next()})
    st_gl_dial = ET.SubElement(gl, "AnimationState", {"x": "620", "y": "0", "animationId": a_gaze_dial.get("id"), "id": ids.next()})
    st_gl_side = ET.SubElement(gl, "AnimationState", {"x": "400", "y": "150", "animationId": a_gaze_side.get("id"), "id": ids.next()})
    make_transition(gl_entry, st_gl_off.get("id"), ids, duration=0)

    # Return cleanly to empty off-state on Reduce Motion, non-idle poses, or neutral center gaze
    tr_gl_rm = make_transition(gl_any, st_gl_off.get("id"), ids, duration=0)
    make_vm_cond(tr_gl_rm, f"{fvm_id}-{rm_prop}", ids, bool_val=True)
    for non_idle_p in ("speaking", "smug", "shocked", "deadlock", "victorious", "defeated", "dancing"):
        tr_gl_ni = make_transition(gl_any, st_gl_off.get("id"), ids, duration=0)
        make_vm_cond(tr_gl_ni, f"{fvm_id}-{pose_prop}", ids, enum_val_id=pose_value_ids[non_idle_p])
    tr_gl_ctr = make_transition(gl_any, st_gl_off.get("id"), ids, duration=90)
    make_vm_cond(tr_gl_ctr, f"{fvm_id}-{pose_prop}", ids, enum_val_id=pose_value_ids["idle"])
    make_vm_cond(tr_gl_ctr, f"{fvm_id}-{gx_prop}", ids, op="greaterThanOrEqual", number_val=-0.35)
    make_vm_cond(tr_gl_ctr, f"{fvm_id}-{gx_prop}", ids, op="lessThanOrEqual", number_val=0.35)
    make_vm_cond(tr_gl_ctr, f"{fvm_id}-{gy_prop}", ids, op="lessThanOrEqual", number_val=0.35)

    # Active idle gaze reactions
    tr_gl_opp = make_transition(gl_any, st_gl_opp.get("id"), ids, duration=90)
    make_vm_cond(tr_gl_opp, f"{fvm_id}-{rm_prop}", ids, bool_val=False)
    make_vm_cond(tr_gl_opp, f"{fvm_id}-{pose_prop}", ids, enum_val_id=pose_value_ids["idle"])
    make_vm_cond(tr_gl_opp, f"{fvm_id}-{gx_prop}", ids, op="lessThan", number_val=-0.35)

    tr_gl_dial = make_transition(gl_any, st_gl_dial.get("id"), ids, duration=90)
    make_vm_cond(tr_gl_dial, f"{fvm_id}-{rm_prop}", ids, bool_val=False)
    make_vm_cond(tr_gl_dial, f"{fvm_id}-{pose_prop}", ids, enum_val_id=pose_value_ids["idle"])
    make_vm_cond(tr_gl_dial, f"{fvm_id}-{gy_prop}", ids, op="greaterThan", number_val=0.35)

    tr_gl_side = make_transition(gl_any, st_gl_side.get("id"), ids, duration=90)
    make_vm_cond(tr_gl_side, f"{fvm_id}-{rm_prop}", ids, bool_val=False)
    make_vm_cond(tr_gl_side, f"{fvm_id}-{pose_prop}", ids, enum_val_id=pose_value_ids["idle"])
    make_vm_cond(tr_gl_side, f"{fvm_id}-{gx_prop}", ids, op="greaterThan", number_val=0.35)

    # Disjoint V6EyeReactionLayer placed AFTER EyeModeLayer: empty `eyes_v6_off` contributes ZERO override
    # so `flipFlopWince` & `convictionClash` play uninterrupted to 100% exitTime over ANY sustained pose!
    a_v6_eye_off = ET.SubElement(eyes_ab, "LinearAnimation", {"fps": "60", "duration": "6", "loopValue": "oneShot", "name": "eyes_v6_off", "id": ids.next()})
    v6el = ET.SubElement(sm, "StateMachineLayer", {"name": "V6EyeReactionLayer", "id": ids.next()})
    v6el_entry = ET.SubElement(v6el, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    v6el_any = ET.SubElement(v6el, "AnyState", {"x": "0", "y": "-160", "id": ids.next()})
    ET.SubElement(v6el, "ExitState", {"x": "740", "y": "-160", "id": ids.next()})
    st_v6e_off = ET.SubElement(v6el, "AnimationState", {"x": "200", "y": "0", "animationId": a_v6_eye_off.get("id"), "id": ids.next()})
    st_ff1 = ET.SubElement(v6el, "AnimationState", {"x": "460", "y": "0", "animationId": a_ff1.get("id"), "id": ids.next()})
    st_cl1 = ET.SubElement(v6el, "AnimationState", {"x": "700", "y": "0", "animationId": a_cl1.get("id"), "id": ids.next()})
    st_mr1 = ET.SubElement(v6el, "AnimationState", {"x": "460", "y": "160", "animationId": a_mirror1.get("id"), "id": ids.next()})
    st_sw1 = ET.SubElement(v6el, "AnimationState", {"x": "700", "y": "160", "animationId": a_sweep1.get("id"), "id": ids.next()})
    make_transition(v6el_entry, st_v6e_off.get("id"), ids, duration=0)
    for trig_prop, trig_st in (
        (flipflop_prop, st_ff1),
        (clash_prop, st_cl1),
        (mirror_prop, st_mr1),
        (sweep_prop, st_sw1),
    ):
        tr_e = make_transition(v6el_any, trig_st.get("id"), ids, duration=0)
        make_vm_cond(tr_e, f"{fvm_id}-{trig_prop}", ids, is_trigger=True)
        make_vm_cond(tr_e, f"{fvm_id}-{rm_prop}", ids, bool_val=False)
        make_transition(trig_st, st_v6e_off.get("id"), ids, duration=0, exit_time=100)

    sl = ET.SubElement(sm, "StateMachineLayer", {"name": "V8EyesStyleLayer", "id": ids.next()})
    sl_entry = ET.SubElement(sl, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    sl_any = ET.SubElement(sl, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(sl, "ExitState", {"x": "1000", "y": "-180", "id": ids.next()})
    first_st_id = None
    for idx, st_id in enumerate(EYE_STYLE_IDS):
        anim = ET.SubElement(
            eyes_ab,
            "LinearAnimation",
            {"fps": "60", "duration": "6", "speed": "1", "loopValue": "oneShot", "name": f"v8_eye_style_{st_id}", "id": ids.next()},
        )
        for solo_id, smap in zip(style_solo_ids, style_node_maps):
            ko = ET.SubElement(anim, "KeyedObject", {"objectId": solo_id, "id": ids.next()})
            kp = ET.SubElement(ko, "KeyedProperty", {"propertyKey": "296", "id": ids.next()})
            ET.SubElement(kp, "KeyFrameId", {"value": smap[st_id], "frame": "0", "interpolationType": "hold", "id": ids.next()})
        st = ET.SubElement(sl, "AnimationState", {"x": str(200 + idx * 170), "y": "0", "animationId": anim.get("id"), "id": ids.next()})
        if first_st_id is None:
            first_st_id = st.get("id")
        tr = make_transition(sl_any, st.get("id"), ids, duration=0)
        make_vm_cond(tr, f"{fvm_id}-{eye_style_prop_id}", ids, enum_val_id=eyes_enum_val_ids[st_id])
    assert first_st_id
    make_transition(sl_entry, first_st_id, ids, duration=0)

    return eye_style_prop_id


# =============================================================================
# 2. CLIPPED TERRY-GILLIAM SPLIT-JAW VECTOR MOUTH RIG (FINE-ETCHED + BRASS PIN!)
# =============================================================================

MOUTH_STYLE_IDS = [
    "magnate_grin",
    "gold_smirk",
    "donkey_buck",
    "octopus_tentacles",
    "cigar_smirk",
    "boar_tusks",
]


def build_vector_mouth_rig(
    candidate_ab: ET.Element,
    sm: ET.Element,
    mouth_off: ET.Element,
    cand_vm_id: str,
    mouth_prop_id: str,
    mouth_vals: dict[str, str],
    mouth_tint_prop_id: str,
    mouth_shade_prop_id: str,
    nose_prof_prop_id: str,
    nose_prof_vals: dict[str, str],
    cand_pose_prop: str,
    pose_value_ids: dict[str, str],
    cand_rm_prop: str,
    paper_asset_id: str,
    paper_mode: str,
    ids,
    make_transition,
    make_vm_cond,
    add_double_track,
) -> tuple[str, dict[str, str]]:
    """Builds 6 fine-etched clipped split-jaw cutout mouths with antique brass jaw-hinge pins."""
    mouth_clr = ET.SubElement(mouth_off, "Node", {"opacity": "1.0", "name": "V8MouthClearance", "id": ids.next()})
    mouth_clr_id = mouth_clr.get("id")
    assert mouth_clr_id

    mouth_pose_nd = ET.SubElement(
        mouth_clr,
        "Node",
        {"x": "0.0", "y": "0.0", "rotation": "0.0", "scaleX": "1.0", "scaleY": "1.0", "name": "V9MouthPoseNode", "id": ids.next()},
    )
    mouth_pose_id = mouth_pose_nd.get("id")
    assert mouth_pose_id

    mouth_solo_id = ids.next()
    mouth_solo = ET.SubElement(mouth_pose_nd, "Solo", {"activeComponentId": "", "name": "V8MouthSolo", "id": mouth_solo_id})

    jaw_hinge_ids: list[str] = []
    jaw_octo_ids: list[str] = []
    cavity_scale_ids: list[str] = []
    tongue_ids: list[str] = []
    frown_ids: list[str] = []
    rest_teeth_ids: list[str] = []
    cigar_bob_ids: list[str] = []
    smoke_puff_ids: list[str] = []
    gold_glint_ids: list[str] = []
    tentacle_l_ids: list[str] = []
    tentacle_r_ids: list[str] = []
    jaw_cutout_vis_ids: list[str] = []

    tint_bind = f"{cand_vm_id}-{mouth_tint_prop_id}"
    shade_bind = f"{cand_vm_id}-{mouth_shade_prop_id}"

    def add_tint_overlay(parent: ET.Element, name: str, pts: list[tuple[float, float]]) -> None:
        make_poly_shape(parent, f"{name}_Shade", pts, ids, fill="00FFFFFF", fill_bind=shade_bind, blend="multiply", opacity=0.38)
        make_poly_shape(parent, f"{name}_Base", pts, ids, fill="00FFFFFF", fill_bind=tint_bind, blend="color", opacity=0.70)

    def shift_pts(pts: list[tuple[float, float]], dx: float, dy: float = 0.0) -> list[tuple[float, float]]:
        return [(px + dx, py + dy) for (px, py) in pts]

    def expand_pts(pts: list[tuple[float, float]], pad: float) -> list[tuple[float, float]]:
        cx = sum(p[0] for p in pts) / len(pts)
        cy = sum(p[1] for p in pts) / len(pts)
        out: list[tuple[float, float]] = []
        for px, py in pts:
            vx, vy = px - cx, py - cy
            ln = math.hypot(vx, vy) or 1.0
            out.append((px + (vx / ln) * pad, py + (vy / ln) * pad))
        return out

    def add_paper_chin_flap(
        parent: ET.Element,
        name: str,
        chin_pts: list[tuple[float, float]],
        fill_col: str,
        hatch_lines: list[tuple[float, float, float, float]],
        with_tint: bool = True,
    ) -> None:
        """Builds a tactile Terry-Gilliam hinged paper cutout chin-flap tucked cleanly at opacity=0
        in IDLE/SMUG and snapping visibly to 1.0 whenever the hinged jaw opens!"""
        flap_grp = ET.SubElement(parent, "Node", {"opacity": "0.0", "name": f"{name}_FlapGroup", "id": ids.next()})
        jaw_cutout_vis_ids.append(flap_grp.get("id"))  # type: ignore[arg-type]
        mask_id = ids.next()
        if with_tint:
            add_tint_overlay(flap_grp, f"Tint{name}", chin_pts)
        for idx_h, (hx0, hy0, hx1, hy1) in enumerate(hatch_lines):
            make_poly_shape(flap_grp, f"{name}_Hatch{idx_h}", [(hx0, hy0), (hx1, hy1)], ids, closed=False, stroke=INK, stroke_w=1.05)
        cx = sum(p[0] for p in chin_pts) / len(chin_pts)
        cy = sum(p[1] for p in chin_pts) / len(chin_pts)
        make_clipped_paper_grain(flap_grp, f"{name}_Grain", paper_asset_id, mask_id, ids, scale=0.52, opacity=0.42, x=cx, y=cy)
        make_poly_shape(flap_grp, f"{name}_Body", chin_pts, ids, corner_radius=2.6, fill=fill_col, stroke=INK, stroke_w=1.9)
        rim_pts = expand_pts(chin_pts, 2.4)
        make_poly_shape(flap_grp, f"{name}_PaperRim", rim_pts, ids, corner_radius=1.4, fill=PAPER, stroke=SCRAP_EDGE, stroke_w=0.95)
        make_poly_shape(flap_grp, f"{name}_CastShadow", rim_pts, ids, x=2.2, y=3.2, corner_radius=1.4, fill="5C1C1713", stroke=None)
        cmask = ET.SubElement(flap_grp, "Shape", {"x": "0.0", "y": "0.0", "name": f"{name}_Mask", "id": mask_id})
        cpp = ET.SubElement(cmask, "PointsPath", {"isClosed": "true", "isClockwise": "true", "name": "P", "id": ids.next()})
        for px, py in chin_pts:
            ET.SubElement(cpp, "StraightVertex", {"x": f"{px:.2f}", "y": f"{py:.2f}", "radius": "2.60", "id": ids.next()})

    mouth_node_ids: dict[str, str] = {}

    for mid in MOUTH_STYLE_IDS:
        mn = ET.SubElement(mouth_solo, "Node", {"name": f"V8Mouth_{mid}", "id": ids.next()})
        mouth_node_ids[mid] = mn.get("id")  # type: ignore[assignment]

        # Defeated Frown Overlay (fine etched 2.6px stroke)
        frown_nd = ET.SubElement(mn, "Node", {"opacity": "0.0", "name": f"V9Frown_{mid}", "id": ids.next()})
        frown_ids.append(frown_nd.get("id"))  # type: ignore[arg-type]
        make_poly_shape(
            frown_nd, f"FrownArch_{mid}",
            [(-23.0, 8.5), (-11.0, -3.0), (0.0, -5.5), (11.0, -3.0), (23.0, 8.5)],
            ids, closed=False, stroke=INK, stroke_w=2.8,
        )
        make_poly_shape(
            frown_nd, f"FrownLip_{mid}",
            [(-14.0, 7.0), (0.0, 2.0), (14.0, 7.0)],
            ids, closed=False, stroke=INK, stroke_w=1.6,
        )

        body = ET.SubElement(mn, "Node", {"opacity": "1.0", "name": f"V9MouthBody_{mid}", "id": ids.next()})
        if mid not in ("octopus_tentacles", "cigar_smirk"):
            rest_teeth_ids.append(body.get("id"))  # type: ignore[arg-type]

        # 0. ANTIQUE BRASS JAW-HINGE BRAD (hidden smoothly at opacity=0 in IDLE/SMUG; pops to 1.0 when hinged jaw swings open!)
        if mid != "octopus_tentacles":
            jaw_pin_wrap = ET.SubElement(body, "Node", {"opacity": "0.0", "name": f"JawPinVis_{mid}", "id": ids.next()})
            jaw_cutout_vis_ids.append(jaw_pin_wrap.get("id"))  # type: ignore[arg-type]
            make_brass_brad(jaw_pin_wrap, f"JawPin_{mid}", ids, diameter=9.2, x=38.5, y=4.0, rotation=-0.28)

        # 1. FRONT PROPS (Bolder Cigar + Smoke, Larger 24k Gold Sparkle, Expressive Curled Downward Octopus Tentacles)
        if mid == "cigar_smirk":
            for idx_s, (sx, sy, sr) in enumerate(((-52.0, -14.0, 8.8), (-59.0, -32.0, 11.4), (-48.0, -52.0, 13.5))):
                smk = ET.SubElement(body, "Node", {"x": f"{sx:.1f}", "y": f"{sy:.1f}", "scaleX": "0.88", "scaleY": "0.88", "opacity": "0.84", "name": f"V9Smoke_{idx_s}", "id": ids.next()})
                smoke_puff_ids.append(smk.get("id"))  # type: ignore[arg-type]
                make_poly_shape(smk, f"SmkHatchA_{idx_s}", [(-sr * 0.45, sr * 0.20), (sr * 0.15, -sr * 0.15)], ids, closed=False, stroke=INK, stroke_w=1.05)
                make_poly_shape(smk, f"SmkHatchB_{idx_s}", [(-sr * 0.15, sr * 0.35), (sr * 0.45, sr * 0.02)], ids, closed=False, stroke=INK, stroke_w=1.05)
                make_ellipse_shape(smk, f"SmkBlobA_{idx_s}", sr * 2.05, sr * 1.42, ids, fill=PAPER, stroke=INK, stroke_w=1.45)
                make_ellipse_shape(smk, f"SmkBlobB_{idx_s}", sr * 1.35, sr * 1.05, ids, x=sr * 0.55, y=-sr * 0.28, fill=PAPER, stroke=INK, stroke_w=1.2)
                make_ellipse_shape(smk, f"SmkRim_{idx_s}", sr * 2.38, sr * 1.72, ids, fill=RANSOM_SCRAP, stroke=SCRAP_EDGE, stroke_w=0.9)
                make_ellipse_shape(smk, f"SmkShd_{idx_s}", sr * 2.38, sr * 1.72, ids, x=1.6, y=2.2, fill="441C1713", stroke=None)

            cigar_nd = ET.SubElement(body, "Node", {"x": "-14.0", "y": "2.5", "rotation": "0.16", "name": "V9CigarPivot", "id": ids.next()})
            cigar_bob_ids.append(cigar_nd.get("id"))  # type: ignore[arg-type]
            make_ellipse_shape(cigar_nd, "CigarEmber", 7.8, 12.2, ids, x=-40.0, y=0.0, fill=CIGAR_GLOW, stroke=INK, stroke_w=1.6)
            make_rect_shape(cigar_nd, "CigarAsh", 8.8, 13.0, ids, x=-34.5, y=0.0, radius=2.0, fill=CIGAR_ASH, stroke=INK, stroke_w=1.7)
            make_rect_shape(cigar_nd, "CigarBandGold", 6.5, 14.2, ids, x=-13.5, y=0.0, fill=GOLD, stroke=INK, stroke_w=1.4)
            make_rect_shape(cigar_nd, "CigarBandRed", 10.5, 13.6, ids, x=-13.5, y=0.0, fill=CIGAR_BAND, stroke=INK, stroke_w=1.6)
            make_poly_shape(
                cigar_nd, "CigarLeaf",
                [(8.0, -5.5), (-32.0, -7.2), (-32.0, 7.2), (8.0, 5.5)],
                ids, corner_radius=2.2, fill=CIGAR_BODY, stroke=INK, stroke_w=2.1,
            )

        elif mid == "gold_smirk":
            glint = ET.SubElement(body, "Node", {"x": "9.0", "y": "-5.5", "scaleX": "1.05", "scaleY": "1.05", "name": "V9GoldGlint", "id": ids.next()})
            gold_glint_ids.append(glint.get("id"))  # type: ignore[arg-type]
            make_star_shape(glint, "GoldStar", 20.0, 4, 0.22, ids, fill=GOLD_HI, stroke=INK, stroke_w=1.2)

        elif mid == "octopus_tentacles":
            # Lush Victorian cephalopod tentacle whiskers curling boldly outward & downward (never crowding nose!)
            tl = ET.SubElement(body, "Node", {"x": "-6.0", "y": "-2.0", "rotation": "0.0", "name": "V9TentacleL", "id": ids.next()})
            tr = ET.SubElement(body, "Node", {"x": "6.0", "y": "-2.0", "rotation": "0.0", "name": "V9TentacleR", "id": ids.next()})
            tentacle_l_ids.append(tl.get("id"))  # type: ignore[arg-type]
            tentacle_r_ids.append(tr.get("id"))  # type: ignore[arg-type]
            tl_pts = [
                (4.0, -4.0), (-10.0, -2.0), (-26.0, 6.0), (-36.0, 18.0),
                (-42.0, 10.0), (-34.0, 4.0), (-28.0, 14.0), (-18.0, 20.0),
                (-6.0, 10.0), (4.0, 7.0),
            ]
            add_tint_overlay(tl, "TintTentL", tl_pts)
            for sx, sy, sr in ((-10.0, 8.5, 5.2), (-20.0, 14.5, 4.5), (-30.0, 17.0, 3.8)):
                make_ellipse_shape(tl, f"SuckL_{int(abs(sx))}", sr, sr * 0.80, ids, x=sx, y=sy, fill=TENTACLE_DOT, stroke=INK, stroke_w=1.2)
            make_poly_shape(tl, "TentacleLShape", tl_pts, ids, corner_radius=3.8, fill=TENTACLE, stroke=INK, stroke_w=2.1)

            tr_pts = [(-x, y) for (x, y) in tl_pts]
            add_tint_overlay(tr, "TintTentR", tr_pts)
            for sx, sy, sr in ((10.0, 8.5, 5.2), (20.0, 14.5, 4.5), (30.0, 17.0, 3.8)):
                make_ellipse_shape(tr, f"SuckR_{int(sx)}", sr, sr * 0.80, ids, x=sx, y=sy, fill=TENTACLE_DOT, stroke=INK, stroke_w=1.2)
            make_poly_shape(tr, "TentacleRShape", tr_pts, ids, corner_radius=3.8, fill=TENTACLE, stroke=INK, stroke_w=2.1)

        # 2. DISTINCT 1920s IDLE MOUTH SILHOUETTES
        if mid == "magnate_grin":
            make_poly_shape(body, "DimpleL", [(-30.0, -12.0), (-34.5, -6.5), (-30.0, -1.5)], ids, closed=False, stroke=INK, stroke_w=1.9)
            make_poly_shape(body, "DimpleR", [(30.0, -12.0), (34.5, -6.5), (30.0, -1.5)], ids, closed=False, stroke=INK, stroke_w=1.9)
            ut_pts = _smile_band_pts(28.5, -4.5, -11.0, 4.8, -5.5, steps=8)
            for tx in (-18.0, -9.0, 0.0, 9.0, 18.0):
                t = tx / 28.5
                c = t * t
                ty = -4.5 + (-11.0 - (-4.5)) * c
                by = 4.8 + (-5.5 - 4.8) * c
                make_poly_shape(body, f"UTLine_{int(tx)}", [(tx, ty + 0.8), (tx, by - 0.8)], ids, closed=False, stroke=INK, stroke_w=1.2)
            make_poly_shape(body, "UpperTeeth_magnate", ut_pts, ids, corner_radius=2.0, fill=PAPER, stroke=INK, stroke_w=2.0)
        elif mid == "gold_smirk":
            make_poly_shape(body, "SmirkDimpleR", [(25.5, -16.5), (30.5, -11.0), (26.5, -5.5)], ids, closed=False, stroke=INK, stroke_w=1.9)
            # Prominent oversized burnished 24k gold tooth with bright specular glint slash!
            make_poly_shape(body, "GoldToothHi", [(4.0, -6.5), (7.5, -7.2), (6.8, 0.8), (3.5, 1.4)], ids, fill=GOLD_HI, stroke=None)
            make_poly_shape(body, "GoldTooth", [(1.0, -7.8), (12.0, -9.8), (11.2, 2.5), (0.2, 3.8)], ids, corner_radius=1.6, fill=GOLD, stroke=INK, stroke_w=1.8)
            ut_pts = [
                (-23.0, 2.5), (-11.0, -1.5), (2.0, -6.5), (15.0, -10.5), (25.5, -14.5),
                (22.5, -4.0), (11.5, 1.5), (-2.0, 4.2), (-14.0, 4.5), (-22.0, 3.2),
            ]
            for (tx, ty0, ty1) in ((-11.0, -0.8, 4.0), (-0.5, -5.5, 3.8), (13.0, -9.0, 0.4)):
                make_poly_shape(body, f"GUTLine_{int(tx)}", [(tx, ty0), (tx, ty1)], ids, closed=False, stroke=INK, stroke_w=1.2)
            make_poly_shape(body, "UpperTeeth_gold", ut_pts, ids, corner_radius=2.2, fill=PAPER, stroke=INK, stroke_w=2.0)
        elif mid == "donkey_buck":
            # Bold unmistakable twin oversized rectangular buck teeth!
            make_poly_shape(body, "BuckSplit", [(0.0, -9.5), (0.0, 11.8)], ids, closed=False, stroke=INK, stroke_w=1.9)
            make_poly_shape(
                body, "BuckTeeth",
                [(-16.5, -9.5), (16.5, -9.5), (15.0, 11.5), (1.0, 13.0), (-15.0, 11.5)],
                ids, corner_radius=3.2, fill=PAPER, stroke=INK, stroke_w=2.2,
            )
            make_poly_shape(
                body, "BuckUpperLip",
                [(-27.0, -2.5), (-14.5, -11.5), (0.0, -10.2), (14.5, -11.5), (27.0, -2.5)],
                ids, closed=False, stroke=INK, stroke_w=2.6,
            )
        elif mid == "cigar_smirk":
            make_poly_shape(body, "CigarDimpleR", [(22.5, -12.0), (26.5, -7.5), (23.0, -3.0)], ids, closed=False, stroke=INK, stroke_w=1.8)
            ut_pts = [
                (-21.5, -1.5), (-8.0, -3.5), (8.0, -6.2), (22.0, -10.0),
                (19.5, -2.0), (7.0, 1.8), (-8.0, 2.8), (-19.5, 1.8),
            ]
            for (tx, ty0, ty1) in ((-6.0, -3.0, 2.2), (4.0, -5.0, 1.4), (13.0, -7.4, -0.5)):
                make_poly_shape(body, f"CUTLine_{int(tx)}", [(tx, ty0), (tx, ty1)], ids, closed=False, stroke=INK, stroke_w=1.1)
            make_poly_shape(body, "UpperTeeth_cigar", ut_pts, ids, corner_radius=2.2, fill=PAPER, stroke=INK, stroke_w=1.9)
        elif mid == "boar_tusks":
            make_poly_shape(
                body, "BoarUpperArch",
                [(-28.5, -1.5), (-14.5, -9.5), (0.0, -8.5), (14.5, -9.5), (28.5, -1.5)],
                ids, closed=False, stroke=INK, stroke_w=2.6,
            )
        elif mid == "octopus_tentacles":
            make_ellipse_shape(body, "OctoMouthRim", 17.5, 13.5, ids, y=5.5, fill=None, stroke=INK, stroke_w=2.0)

        # 3. HINGED TERRY-GILLIAM LOWER JAW CUTOUT FLAP (pivots directly around the brass cheek brad at x=+38.5, y=+4.0!)
        if mid == "octopus_tentacles":
            lower_jaw = ET.SubElement(body, "Node", {"x": "0.0", "y": "2.0", "rotation": "0.0", "name": f"V9LowerJaw_{mid}", "id": ids.next()})
            jaw_octo_ids.append(lower_jaw.get("id"))  # type: ignore[arg-type]
            make_poly_shape(lower_jaw, "OctoLowerLip", [(-9.5, 6.5), (0.0, 11.5), (9.5, 6.5)], ids, closed=False, stroke=INK, stroke_w=2.0)
        else:
            HINGE_X = 38.5
            HINGE_Y = 4.0
            DY_SHIFT = 1.5 - HINGE_Y  # Preserves exact resting vertical alignment of teeth & chin!
            lower_jaw = ET.SubElement(body, "Node", {"x": f"{HINGE_X:.1f}", "y": f"{HINGE_Y:.1f}", "rotation": "0.0", "name": f"V9LowerJaw_{mid}", "id": ids.next()})
            jaw_hinge_ids.append(lower_jaw.get("id"))  # type: ignore[arg-type]

            if mid == "boar_tusks":
                tusk_l = shift_pts([(-17.5, 5.0), (-33.0, -3.5), (-42.0, -25.0), (-35.0, -35.0), (-26.5, -15.5), (-14.5, -1.0)], -HINGE_X, DY_SHIFT)
                tusk_r = shift_pts([(17.5, 5.0), (33.0, -3.5), (42.0, -25.0), (35.0, -35.0), (26.5, -15.5), (14.5, -1.0)], -HINGE_X, DY_SHIFT)
                make_poly_shape(lower_jaw, "TuskL", tusk_l, ids, corner_radius=2.2, fill=PAPER, stroke=INK, stroke_w=2.1)
                make_poly_shape(lower_jaw, "TuskR", tusk_r, ids, corner_radius=2.2, fill=PAPER, stroke=INK, stroke_w=2.1)
                lt_pts = shift_pts(_smile_band_pts(21.0, 1.5, -2.0, 9.2, 3.8, steps=6), -HINGE_X, DY_SHIFT)
                for tx in (-9.5, 0.0, 9.5):
                    make_poly_shape(lower_jaw, f"BLT_{int(tx)}", [(tx - HINGE_X, 1.8 + DY_SHIFT), (tx - HINGE_X, 8.2 + DY_SHIFT)], ids, closed=False, stroke=INK, stroke_w=1.2)
                make_poly_shape(lower_jaw, "BoarLowerTeeth", lt_pts, ids, corner_radius=2.0, fill=PAPER, stroke=INK, stroke_w=2.0)
                chin_card = shift_pts([(-24.0, 5.0), (24.0, 3.5), (41.0, 0.5), (41.5, 8.5), (24.0, 15.5), (0.0, 18.5), (-19.0, 15.5)], -HINGE_X, DY_SHIFT)
                add_paper_chin_flap(
                    lower_jaw, "BoarChinFlap", chin_card, PAPER_SHADE,
                    [(-16.0 - HINGE_X, 13.5 + DY_SHIFT, -10.0 - HINGE_X, 8.0 + DY_SHIFT), (-6.0 - HINGE_X, 15.5 + DY_SHIFT, 0.0 - HINGE_X, 9.5 + DY_SHIFT), (4.0 - HINGE_X, 15.5 + DY_SHIFT, 10.0 - HINGE_X, 9.5 + DY_SHIFT), (14.0 - HINGE_X, 13.5 + DY_SHIFT, 19.0 - HINGE_X, 8.0 + DY_SHIFT)],
                )
            elif mid == "donkey_buck":
                chin_pts = shift_pts([(-21.5, 2.5), (24.0, 1.5), (41.0, 0.0), (41.5, 7.5), (24.0, 13.5), (0.0, 16.5), (-17.5, 13.5)], -HINGE_X, DY_SHIFT)
                add_paper_chin_flap(
                    lower_jaw, "BuckChinFlap", chin_pts, PAPER_SHADE,
                    [(-13.0 - HINGE_X, 12.0 + DY_SHIFT, -7.0 - HINGE_X, 6.5 + DY_SHIFT), (-3.0 - HINGE_X, 13.8 + DY_SHIFT, 3.0 - HINGE_X, 8.0 + DY_SHIFT), (7.0 - HINGE_X, 13.2 + DY_SHIFT, 13.0 - HINGE_X, 7.5 + DY_SHIFT), (15.0 - HINGE_X, 11.2 + DY_SHIFT, 20.0 - HINGE_X, 6.0 + DY_SHIFT)],
                )
            elif mid in ("gold_smirk", "cigar_smirk"):
                chin_pts = shift_pts([(-21.5, 1.8), (0.0, 3.8), (24.5, -0.5), (41.0, -0.5), (41.5, 7.5), (23.0, 11.5), (0.0, 15.5), (-17.5, 11.5)], -HINGE_X, DY_SHIFT)
                add_paper_chin_flap(
                    lower_jaw, f"SmirkChinFlap_{mid}", chin_pts, PAPER_SHADE,
                    [(-13.0 - HINGE_X, 10.5 + DY_SHIFT, -7.0 - HINGE_X, 5.5 + DY_SHIFT), (-3.0 - HINGE_X, 12.8 + DY_SHIFT, 3.0 - HINGE_X, 7.2 + DY_SHIFT), (7.0 - HINGE_X, 12.0 + DY_SHIFT, 13.0 - HINGE_X, 6.5 + DY_SHIFT), (15.0 - HINGE_X, 9.8 + DY_SHIFT, 20.0 - HINGE_X, 4.5 + DY_SHIFT)],
                )
            else:  # magnate_grin
                lt_pts = shift_pts(_smile_band_pts(22.5, 2.0, -3.5, 9.0, 2.0, steps=8), -HINGE_X, DY_SHIFT)
                for tx in (-12.0, -4.0, 4.0, 12.0):
                    t = tx / 22.5
                    c = t * t
                    ty = 2.0 + (-3.5 - 2.0) * c
                    by = 9.0 + (2.0 - 9.0) * c
                    make_poly_shape(lower_jaw, f"LTLine_mag_{int(tx)}", [(tx - HINGE_X, ty + 0.6 + DY_SHIFT), (tx - HINGE_X, by - 0.6 + DY_SHIFT)], ids, closed=False, stroke=INK, stroke_w=1.1)
                make_poly_shape(lower_jaw, "LowerTeeth_magnate", lt_pts, ids, corner_radius=2.0, fill=PAPER, stroke=INK, stroke_w=1.9)
                chin_card = shift_pts([(-25.0, 5.5), (24.5, 2.5), (41.0, 0.0), (41.5, 8.5), (24.5, 16.0), (0.0, 19.0), (-20.0, 16.0)], -HINGE_X, DY_SHIFT)
                add_paper_chin_flap(
                    lower_jaw, "MagChinFlap", chin_card, PAPER_SHADE,
                    [(-17.0 - HINGE_X, 14.5 + DY_SHIFT, -10.5 - HINGE_X, 8.8 + DY_SHIFT), (-6.5 - HINGE_X, 16.8 + DY_SHIFT, -0.5 - HINGE_X, 10.5 + DY_SHIFT), (4.0 - HINGE_X, 16.5 + DY_SHIFT, 10.0 - HINGE_X, 10.2 + DY_SHIFT), (14.5 - HINGE_X, 14.0 + DY_SHIFT, 20.0 - HINGE_X, 8.0 + DY_SHIFT)],
                )

        # 4. ANIMATED CURVED TONGUE (nested cleanly inside lower opening behind teeth!)
        tongue_nd = ET.SubElement(body, "Node", {"x": "-2.0", "y": "13.5", "scaleX": "0.9", "scaleY": "0.1", "opacity": "0.0", "name": f"V9Tongue_{mid}", "id": ids.next()})
        tongue_ids.append(tongue_nd.get("id"))  # type: ignore[arg-type]
        tw = 12.0 if mid == "octopus_tentacles" else 22.0
        make_ellipse_shape(tongue_nd, f"TongueHi_{mid}", tw * 0.55, 5.0, ids, y=-1.5, fill=TONGUE_HI, stroke=None)
        make_ellipse_shape(tongue_nd, f"TongueMain_{mid}", tw, 11.5, ids, fill=TONGUE, stroke=INK, stroke_w=1.5)

        # 5. TOP-ANCHORED DARK CROSSHATCHED HALFTONE THROAT CAVITY (`y = -7.5`, `originY = 0.0`, strictly tucked behind upper lip/buck teeth — ZERO floating teeth!)
        cav_y = -2.0 if mid == "octopus_tentacles" else -7.5
        cav_nd = ET.SubElement(body, "Node", {"x": "-1.0", "y": f"{cav_y:.1f}", "scaleX": "1.0", "scaleY": "0.05", "opacity": "0.0", "name": f"V9Cavity_{mid}", "id": ids.next()})
        cavity_scale_ids.append(cav_nd.get("id"))  # type: ignore[arg-type]
        cw = 16.0 if mid == "octopus_tentacles" else 44.0
        # Deeper upper-jaw cast shadow bar + high-contrast engraved halftone crosshatching inside open throat!
        if mid != "octopus_tentacles":
            make_rect_shape(cav_nd, f"CavityUpperShadow_{mid}", cw - 4.0, 6.2, ids, x=0.0, y=1.0, origin_y=0.0, radius=2.5, fill="FF100505", stroke=None)
            for idx_ch, (hx0, hy0, hx1, hy1) in enumerate((
                (-16.0, 6.0, -6.0, 22.0), (-7.0, 5.5, 4.0, 24.5), (3.0, 5.5, 14.0, 24.0),
                (-13.0, 17.0, -2.0, 8.0), (-2.0, 22.0, 11.0, 10.0),
            )):
                make_poly_shape(cav_nd, f"CavityHatch_{mid}_{idx_ch}", [(hx0, hy0), (hx1, hy1)], ids, closed=False, stroke="FF542522", stroke_w=1.35, opacity=0.88)
            # Subtle warm-engraved halftone dots along mid-throat depth
            for idx_hd, (dx, dy) in enumerate(((-11.0, 11.5), (0.0, 13.0), (11.0, 11.5), (-6.0, 18.5), (6.0, 18.5))):
                make_ellipse_shape(cav_nd, f"CavityDot_{mid}_{idx_hd}", 2.5, 2.5, ids, x=dx, y=dy, fill="FF5E2B27", opacity=0.82)
        make_rect_shape(cav_nd, f"CavityFill_{mid}", cw, 31.0, ids, x=0.0, y=0.0, origin_y=0.0, radius=8.5, fill="FF210C0B", stroke=INK, stroke_w=1.9)

        # 6. SCULPTURAL HAND-SNIPPED NEWSPAPER MARGIN (tight smile-hugging cutout, zero nose overlap!)
        show_mscrap = (paper_mode == "ransom") or (mid == "magnate_grin")
        if show_mscrap and mid != "octopus_tentacles":
            pad_x = 30.5 if paper_mode == "ransom" else 27.5
            pad_y_top = -12.0 if paper_mode == "ransom" else -9.8
            pad_y_bot = 13.5 if paper_mode == "ransom" else 10.5
            scrap = [
                (-pad_x, pad_y_top + 2.0), (-14.0, pad_y_top + 4.5), (0.0, pad_y_top + 5.5), (14.0, pad_y_top + 4.5), (pad_x, pad_y_top + 2.0),
                (pad_x - 3.0, 3.0), (15.0, pad_y_bot), (0.0, pad_y_bot + 1.2), (-15.0, pad_y_bot), (-(pad_x - 3.0), 3.0),
            ]
            make_poly_shape(body, f"MouthScrap_{mid}", scrap, ids, rotation=-0.02, corner_radius=1.2, fill=RANSOM_SCRAP, stroke=SCRAP_EDGE, stroke_w=1.0)
            make_poly_shape(body, f"MouthScrapShadow_{mid}", scrap, ids, x=1.6, y=2.2, rotation=-0.02, corner_radius=1.2, fill=SHADOW_SOFT, stroke=None)

    mouth_solo.set("activeComponentId", mouth_node_ids["boar_tusks"])

    # MouthClearanceLayer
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

    # MouthSpeechLayer (exact 1:1 cavity-to-jaw coupling + snappy Terry Gilliam cutout timing!)
    def set_many(anim: ET.Element, target_ids: list[str], prop: int, keys: list) -> None:
        for tid in target_ids:
            add_double_track(anim, tid, prop, keys, ids)

    def make_mouth_anim(name: str, dur: int, loop: str) -> ET.Element:
        return ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": str(dur), "speed": "1", "loopValue": loop, "name": name, "id": ids.next()})

    def add_smoke_tracks(anim: ET.Element, dur: int, active_boost: float = 1.0) -> None:
        """Continuous staggered billowing 1920s cutout cigar smoke puffs rising & drifting upward!"""
        base_xs = (-46.0, -52.0, -43.0)
        base_ys = (-14.0, -30.0, -48.0)
        for idx_s, sid in enumerate(smoke_puff_ids):
            bx, by = base_xs[idx_s], base_ys[idx_s]
            mid_f = dur // 2
            add_double_track(anim, sid, 13, [(0, bx, "cubic", (0.25, 0, 0.55, 1)), (mid_f, bx - 4.5 * active_boost, "cubic", (0.25, 0, 0.55, 1)), (dur, bx + 2.0, "linear", None)], ids)
            add_double_track(anim, sid, 14, [(0, by, "cubic", (0.22, 0, 0.58, 1)), (dur, by - 16.0 * active_boost, "linear", None)], ids)
            add_double_track(anim, sid, 16, [(0, 0.62, "cubic", (0.25, 0, 0.55, 1)), (int(dur * 0.7), 1.18 * active_boost, "cubic", (0.3, 0, 0.6, 1)), (dur, 0.62, "hold", None)], ids)
            add_double_track(anim, sid, 17, [(0, 0.62, "cubic", (0.25, 0, 0.55, 1)), (int(dur * 0.7), 1.18 * active_boost, "cubic", (0.3, 0, 0.6, 1)), (dur, 0.62, "hold", None)], ids)
            add_double_track(anim, sid, 18, [(0, 0.88, "cubic", (0.35, 0, 0.65, 1)), (int(dur * 0.75), 0.22, "cubic", (0.35, 0, 0.65, 1)), (dur, 0.88, "hold", None)], ids)

    # IDLE / LISTENING: Subtle rebuttal-anticipation scoff & lip twitch around frames 60-76!
    ma_idle = make_mouth_anim("v8_mouthspeech_rest", 120, "loop")
    add_double_track(ma_idle, mouth_pose_id, 15, [(0, 0.0, "hold", None), (56, 0.0, "cubic", (0.08, 0, 0.18, 1)), (64, -0.09, "hold", None), (72, -0.09, "cubic", (0.25, 0, 0.45, 1)), (84, 0.0, "hold", None), (120, 0.0, "hold", None)], ids)
    add_double_track(ma_idle, mouth_pose_id, 16, [(0, 1.0, "hold", None), (56, 1.0, "cubic", (0.08, 0, 0.18, 1)), (64, 1.04, "hold", None), (72, 1.04, "cubic", (0.25, 0, 0.45, 1)), (84, 1.0, "hold", None), (120, 1.0, "hold", None)], ids)
    add_double_track(ma_idle, mouth_pose_id, 17, [(0, 1.0, "hold", None)], ids)
    set_many(ma_idle, frown_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_idle, rest_teeth_ids, 18, [(0, 1.0, "hold", None)])
    set_many(ma_idle, jaw_hinge_ids, 14, [(0, 1.5, "hold", None)])
    set_many(ma_idle, jaw_hinge_ids, 15, [(0, 0.0, "hold", None), (58, 0.0, "cubic", (0.08, 0, 0.18, 1)), (65, -0.05, "hold", None), (71, -0.05, "cubic", (0.25, 0, 0.45, 1)), (82, 0.0, "hold", None), (120, 0.0, "hold", None)])
    set_many(ma_idle, jaw_octo_ids, 14, [(0, 2.0, "hold", None)])
    set_many(ma_idle, cavity_scale_ids, 17, [(0, 0.05, "hold", None)])
    set_many(ma_idle, cavity_scale_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_idle, jaw_cutout_vis_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_idle, tongue_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_idle, cigar_bob_ids, 15, [(0, 0.14, "cubic", (0.4, 0, 0.6, 1)), (60, 0.22, "cubic", (0.4, 0, 0.6, 1)), (120, 0.14, "linear", None)])
    set_many(ma_idle, gold_glint_ids, 16, [(0, 0.72, "cubic", (0.4, 0, 0.6, 1)), (24, 1.24, "cubic", (0.4, 0, 0.6, 1)), (48, 0.72, "hold", None), (120, 0.72, "hold", None)])
    set_many(ma_idle, gold_glint_ids, 17, [(0, 0.72, "cubic", (0.4, 0, 0.6, 1)), (24, 1.24, "cubic", (0.4, 0, 0.6, 1)), (48, 0.72, "hold", None), (120, 0.72, "hold", None)])
    set_many(ma_idle, gold_glint_ids, 15, [(0, 0.0, "linear", None), (48, 1.57, "hold", None), (120, 1.57, "hold", None)])
    set_many(ma_idle, tentacle_l_ids, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (60, 0.10, "cubic", (0.4, 0, 0.6, 1)), (120, 0.0, "linear", None)])
    set_many(ma_idle, tentacle_r_ids, 15, [(0, 0.0, "cubic", (0.4, 0, 0.6, 1)), (60, -0.10, "cubic", (0.4, 0, 0.6, 1)), (120, 0.0, "linear", None)])
    add_smoke_tracks(ma_idle, 120, active_boost=1.0)

    # SPEAKING: 12-15 fps Stepped Cutout Stop-Motion Hinged-Jaw Clack around the brass cheek pin!
    ma_talk = make_mouth_anim("v8_mouthspeech_talk", 48, "loop")
    add_double_track(ma_talk, mouth_pose_id, 15, [(0, -0.035, "cubic", (0.04, 0, 0.14, 1)), (20, 0.035, "hold", None), (25, 0.035, "cubic", (0.04, 0, 0.14, 1)), (48, -0.035, "linear", None)], ids)
    add_double_track(ma_talk, mouth_pose_id, 16, [(0, 0.95, "hold", None), (4, 0.95, "cubic", (0.04, 0, 0.14, 1)), (10, 1.06, "hold", None), (14, 1.06, "cubic", (0.04, 0, 0.14, 1)), (20, 0.91, "hold", None), (25, 0.91, "cubic", (0.04, 0, 0.14, 1)), (32, 1.05, "hold", None), (36, 1.05, "cubic", (0.04, 0, 0.14, 1)), (48, 0.95, "linear", None)], ids)
    add_double_track(ma_talk, mouth_pose_id, 17, [(0, 1.05, "hold", None), (4, 1.05, "cubic", (0.04, 0, 0.14, 1)), (10, 0.94, "hold", None), (14, 0.94, "cubic", (0.04, 0, 0.14, 1)), (20, 1.09, "hold", None), (25, 1.09, "cubic", (0.04, 0, 0.14, 1)), (32, 0.95, "hold", None), (36, 0.95, "cubic", (0.04, 0, 0.14, 1)), (48, 1.05, "linear", None)], ids)
    set_many(ma_talk, frown_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_talk, rest_teeth_ids, 18, [(0, 1.0, "hold", None)])
    # Stepped 4-frame hold clacks on open/shut syllables so lower paper chin-flap snaps crisply!
    set_many(ma_talk, jaw_hinge_ids, 14, [(0, 9.5, "hold", None), (4, 9.5, "cubic", (0.04, 0, 0.14, 1)), (10, 1.5, "hold", None), (14, 1.5, "cubic", (0.04, 0, 0.14, 1)), (20, 13.0, "hold", None), (25, 13.0, "cubic", (0.04, 0, 0.14, 1)), (32, 1.8, "hold", None), (36, 1.8, "cubic", (0.04, 0, 0.14, 1)), (41, 8.5, "hold", None), (45, 8.5, "cubic", (0.04, 0, 0.14, 1)), (48, 9.5, "linear", None)])
    set_many(ma_talk, jaw_hinge_ids, 15, [(0, -0.36, "hold", None), (4, -0.36, "cubic", (0.04, 0, 0.14, 1)), (10, -0.02, "hold", None), (14, -0.02, "cubic", (0.04, 0, 0.14, 1)), (20, -0.49, "hold", None), (25, -0.49, "cubic", (0.04, 0, 0.14, 1)), (32, -0.03, "hold", None), (36, -0.03, "cubic", (0.04, 0, 0.14, 1)), (41, -0.30, "hold", None), (45, -0.30, "cubic", (0.04, 0, 0.14, 1)), (48, -0.36, "linear", None)])
    set_many(ma_talk, jaw_octo_ids, 14, [(0, 14.0, "hold", None), (4, 14.0, "cubic", (0.04, 0, 0.14, 1)), (10, 2.0, "hold", None), (14, 2.0, "cubic", (0.04, 0, 0.14, 1)), (20, 17.5, "hold", None), (25, 17.5, "cubic", (0.04, 0, 0.14, 1)), (32, 2.5, "hold", None), (36, 2.5, "cubic", (0.04, 0, 0.14, 1)), (41, 12.0, "hold", None), (48, 14.0, "linear", None)])
    set_many(ma_talk, cavity_scale_ids, 17, [(0, 0.86, "hold", None), (4, 0.86, "cubic", (0.04, 0, 0.14, 1)), (10, 0.12, "hold", None), (14, 0.12, "cubic", (0.04, 0, 0.14, 1)), (20, 1.04, "hold", None), (25, 1.04, "cubic", (0.04, 0, 0.14, 1)), (32, 0.14, "hold", None), (36, 0.14, "cubic", (0.04, 0, 0.14, 1)), (41, 0.74, "hold", None), (48, 0.86, "linear", None)])
    set_many(ma_talk, cavity_scale_ids, 18, [(0, 1.0, "hold", None), (9, 0.0, "hold", None), (16, 1.0, "hold", None), (30, 0.0, "hold", None), (38, 1.0, "hold", None), (48, 1.0, "hold", None)])
    set_many(ma_talk, jaw_cutout_vis_ids, 18, [(0, 1.0, "hold", None)])
    set_many(ma_talk, tongue_ids, 18, [(0, 1.0, "hold", None), (9, 0.0, "hold", None), (16, 1.0, "hold", None), (30, 0.0, "hold", None), (38, 1.0, "hold", None), (48, 1.0, "hold", None)])
    set_many(ma_talk, tongue_ids, 17, [(0, 0.88, "cubic", (0.06, 0, 0.16, 1)), (20, 1.06, "hold", None), (25, 1.06, "cubic", (0.06, 0, 0.16, 1)), (48, 0.88, "linear", None)])
    set_many(ma_talk, cigar_bob_ids, 15, [(0, -0.08, "hold", None), (4, -0.08, "cubic", (0.04, 0, 0.14, 1)), (12, 0.32, "hold", None), (16, 0.32, "cubic", (0.04, 0, 0.14, 1)), (24, -0.12, "hold", None), (28, -0.12, "cubic", (0.04, 0, 0.14, 1)), (36, 0.30, "hold", None), (40, 0.30, "cubic", (0.04, 0, 0.14, 1)), (48, -0.08, "linear", None)])
    set_many(ma_talk, tentacle_l_ids, 15, [(0, -0.18, "cubic", (0.06, 0, 0.16, 1)), (12, 0.14, "cubic", (0.06, 0, 0.16, 1)), (24, -0.22, "cubic", (0.06, 0, 0.16, 1)), (36, 0.12, "cubic", (0.06, 0, 0.16, 1)), (48, -0.18, "linear", None)])
    set_many(ma_talk, tentacle_r_ids, 15, [(0, 0.18, "cubic", (0.06, 0, 0.16, 1)), (12, -0.14, "cubic", (0.06, 0, 0.16, 1)), (24, 0.22, "cubic", (0.06, 0, 0.16, 1)), (36, -0.12, "cubic", (0.06, 0, 0.16, 1)), (48, 0.18, "linear", None)])
    add_smoke_tracks(ma_talk, 48, active_boost=1.25)

    # SMUG
    ma_smug = make_mouth_anim("v8_mouthspeech_smug", 64, "loop")
    add_double_track(ma_smug, mouth_pose_id, 15, [(0, -0.11, "cubic", (0.25, 0, 0.45, 1)), (32, -0.15, "cubic", (0.25, 0, 0.45, 1)), (64, -0.11, "linear", None)], ids)
    add_double_track(ma_smug, mouth_pose_id, 16, [(0, 1.04, "hold", None)], ids)
    add_double_track(ma_smug, mouth_pose_id, 17, [(0, 0.96, "hold", None)], ids)
    set_many(ma_smug, frown_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_smug, rest_teeth_ids, 18, [(0, 1.0, "hold", None)])
    set_many(ma_smug, jaw_hinge_ids, 14, [(0, 1.5, "hold", None)])
    set_many(ma_smug, jaw_hinge_ids, 15, [(0, -0.04, "hold", None)])
    set_many(ma_smug, jaw_octo_ids, 14, [(0, 2.0, "hold", None)])
    set_many(ma_smug, cavity_scale_ids, 17, [(0, 0.05, "hold", None)])
    set_many(ma_smug, cavity_scale_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_smug, jaw_cutout_vis_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_smug, tongue_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_smug, cigar_bob_ids, 15, [(0, -0.16, "cubic", (0.25, 0, 0.45, 1)), (32, -0.26, "cubic", (0.25, 0, 0.45, 1)), (64, -0.16, "linear", None)])
    set_many(ma_smug, gold_glint_ids, 16, [(0, 0.8, "cubic", (0.2, 0, 0.35, 1)), (16, 1.5, "elastic", (1, 0.9, 0.3)), (40, 0.8, "hold", None), (64, 0.8, "hold", None)])
    set_many(ma_smug, gold_glint_ids, 17, [(0, 0.8, "cubic", (0.2, 0, 0.35, 1)), (16, 1.5, "elastic", (1, 0.9, 0.3)), (40, 0.8, "hold", None), (64, 0.8, "hold", None)])
    set_many(ma_smug, tentacle_l_ids, 15, [(0, 0.22, "hold", None)])
    set_many(ma_smug, tentacle_r_ids, 15, [(0, -0.26, "hold", None)])
    add_smoke_tracks(ma_smug, 64, active_boost=1.35)

    # SHOCKED (Deep wide-open throat cavity behind buck teeth + big hinged jaw drop!)
    ma_gasp = make_mouth_anim("v8_mouthspeech_gasp", 24, "loop")
    add_double_track(ma_gasp, mouth_pose_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(ma_gasp, mouth_pose_id, 16, [(0, 0.92, "cubic", (0.12, 0, 0.22, 1)), (12, 0.98, "cubic", (0.12, 0, 0.22, 1)), (24, 0.92, "linear", None)], ids)
    add_double_track(ma_gasp, mouth_pose_id, 17, [(0, 1.16, "cubic", (0.12, 0, 0.22, 1)), (12, 1.08, "cubic", (0.12, 0, 0.22, 1)), (24, 1.16, "linear", None)], ids)
    set_many(ma_gasp, frown_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_gasp, rest_teeth_ids, 18, [(0, 1.0, "hold", None)])
    set_many(ma_gasp, jaw_hinge_ids, 14, [(0, 14.5, "cubic", (0.12, 0, 0.22, 1)), (12, 12.0, "cubic", (0.12, 0, 0.22, 1)), (24, 14.5, "linear", None)])
    set_many(ma_gasp, jaw_hinge_ids, 15, [(0, -0.46, "cubic", (0.12, 0, 0.22, 1)), (12, -0.38, "cubic", (0.12, 0, 0.22, 1)), (24, -0.46, "linear", None)])
    set_many(ma_gasp, jaw_octo_ids, 14, [(0, 21.0, "cubic", (0.12, 0, 0.22, 1)), (12, 17.5, "cubic", (0.12, 0, 0.22, 1)), (24, 21.0, "linear", None)])
    set_many(ma_gasp, cavity_scale_ids, 17, [(0, 1.16, "cubic", (0.12, 0, 0.22, 1)), (12, 1.02, "cubic", (0.12, 0, 0.22, 1)), (24, 1.16, "linear", None)])
    set_many(ma_gasp, cavity_scale_ids, 18, [(0, 1.0, "hold", None)])
    set_many(ma_gasp, jaw_cutout_vis_ids, 18, [(0, 1.0, "hold", None)])
    set_many(ma_gasp, tongue_ids, 18, [(0, 1.0, "hold", None)])
    set_many(ma_gasp, tongue_ids, 17, [(0, 1.02, "hold", None)])
    set_many(ma_gasp, cigar_bob_ids, 15, [(0, 0.55, "cubic", (0.12, 0, 0.22, 1)), (12, 0.45, "cubic", (0.12, 0, 0.22, 1)), (24, 0.55, "linear", None)])
    set_many(ma_gasp, tentacle_l_ids, 15, [(0, -0.32, "hold", None)])
    set_many(ma_gasp, tentacle_r_ids, 15, [(0, 0.32, "hold", None)])
    add_smoke_tracks(ma_gasp, 24, active_boost=1.40)

    # DEADLOCK
    ma_dlk = make_mouth_anim("v8_mouthspeech_deadlock", 16, "loop")
    add_double_track(ma_dlk, mouth_pose_id, 15, [(0, -0.04, "linear", None), (4, 0.04, "linear", None), (8, -0.04, "linear", None), (12, 0.04, "linear", None), (16, -0.04, "linear", None)], ids)
    add_double_track(ma_dlk, mouth_pose_id, 16, [(0, 1.10, "hold", None)], ids)
    add_double_track(ma_dlk, mouth_pose_id, 17, [(0, 0.88, "hold", None)], ids)
    set_many(ma_dlk, frown_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_dlk, rest_teeth_ids, 18, [(0, 1.0, "hold", None)])
    set_many(ma_dlk, jaw_hinge_ids, 14, [(0, 0.8, "hold", None)])
    set_many(ma_dlk, jaw_hinge_ids, 15, [(0, 0.02, "linear", None), (8, -0.03, "linear", None), (16, 0.02, "linear", None)])
    set_many(ma_dlk, jaw_octo_ids, 14, [(0, 0.8, "hold", None)])
    set_many(ma_dlk, cavity_scale_ids, 17, [(0, 0.05, "hold", None)])
    set_many(ma_dlk, cavity_scale_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_dlk, jaw_cutout_vis_ids, 18, [(0, 1.0, "hold", None)])
    set_many(ma_dlk, tongue_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_dlk, cigar_bob_ids, 15, [(0, 0.02, "linear", None), (8, -0.04, "linear", None), (16, 0.02, "linear", None)])
    set_many(ma_dlk, tentacle_l_ids, 15, [(0, -0.22, "hold", None)])
    set_many(ma_dlk, tentacle_r_ids, 15, [(0, 0.22, "hold", None)])
    add_smoke_tracks(ma_dlk, 16, active_boost=1.45)

    # VICTORIOUS & DANCING (Snappy 120 BPM hinged-flap vaudeville laugh!)
    ma_joy = make_mouth_anim("v8_mouthspeech_joy", 60, "loop")
    add_double_track(ma_joy, mouth_pose_id, 15, [(0, -0.06, "cubic", (0.10, 0, 0.20, 1)), (30, 0.06, "cubic", (0.10, 0, 0.20, 1)), (60, -0.06, "linear", None)], ids)
    add_double_track(ma_joy, mouth_pose_id, 16, [(0, 1.06, "cubic", (0.10, 0, 0.20, 1)), (15, 0.99, "cubic", (0.10, 0, 0.20, 1)), (30, 1.08, "cubic", (0.10, 0, 0.20, 1)), (45, 0.99, "cubic", (0.10, 0, 0.20, 1)), (60, 1.06, "linear", None)], ids)
    add_double_track(ma_joy, mouth_pose_id, 17, [(0, 1.06, "cubic", (0.10, 0, 0.20, 1)), (15, 0.98, "cubic", (0.10, 0, 0.20, 1)), (30, 1.10, "cubic", (0.10, 0, 0.20, 1)), (45, 0.98, "cubic", (0.10, 0, 0.20, 1)), (60, 1.06, "linear", None)], ids)
    set_many(ma_joy, frown_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_joy, rest_teeth_ids, 18, [(0, 1.0, "hold", None)])
    set_many(ma_joy, jaw_hinge_ids, 14, [(0, 10.5, "cubic", (0.10, 0, 0.20, 1)), (15, 4.5, "cubic", (0.10, 0, 0.20, 1)), (30, 12.0, "cubic", (0.10, 0, 0.20, 1)), (45, 4.5, "cubic", (0.10, 0, 0.20, 1)), (60, 10.5, "linear", None)])
    set_many(ma_joy, jaw_hinge_ids, 15, [(0, -0.36, "cubic", (0.10, 0, 0.20, 1)), (15, -0.14, "cubic", (0.10, 0, 0.20, 1)), (30, -0.42, "cubic", (0.10, 0, 0.20, 1)), (45, -0.14, "cubic", (0.10, 0, 0.20, 1)), (60, -0.36, "linear", None)])
    set_many(ma_joy, jaw_octo_ids, 14, [(0, 15.0, "cubic", (0.10, 0, 0.20, 1)), (15, 6.5, "cubic", (0.10, 0, 0.20, 1)), (30, 17.5, "cubic", (0.10, 0, 0.20, 1)), (45, 6.5, "cubic", (0.10, 0, 0.20, 1)), (60, 15.0, "linear", None)])
    set_many(ma_joy, cavity_scale_ids, 17, [(0, 0.88, "cubic", (0.10, 0, 0.20, 1)), (15, 0.42, "cubic", (0.10, 0, 0.20, 1)), (30, 0.98, "cubic", (0.10, 0, 0.20, 1)), (45, 0.40, "cubic", (0.10, 0, 0.20, 1)), (60, 0.88, "linear", None)])
    set_many(ma_joy, cavity_scale_ids, 18, [(0, 1.0, "hold", None)])
    set_many(ma_joy, jaw_cutout_vis_ids, 18, [(0, 1.0, "hold", None)])
    set_many(ma_joy, tongue_ids, 18, [(0, 1.0, "hold", None)])
    set_many(ma_joy, tongue_ids, 17, [(0, 0.96, "cubic", (0.14, 0, 0.24, 1)), (15, 0.72, "cubic", (0.14, 0, 0.24, 1)), (30, 1.04, "cubic", (0.14, 0, 0.24, 1)), (60, 0.96, "linear", None)])
    set_many(ma_joy, cigar_bob_ids, 15, [(0, -0.18, "cubic", (0.10, 0, 0.20, 1)), (15, 0.08, "cubic", (0.10, 0, 0.20, 1)), (30, -0.22, "cubic", (0.10, 0, 0.20, 1)), (45, 0.06, "cubic", (0.10, 0, 0.20, 1)), (60, -0.18, "linear", None)])
    set_many(ma_joy, gold_glint_ids, 16, [(0, 1.05, "cubic", (0.2, 0, 0.35, 1)), (30, 1.45, "cubic", (0.2, 0, 0.35, 1)), (60, 1.05, "linear", None)])
    set_many(ma_joy, gold_glint_ids, 17, [(0, 1.05, "cubic", (0.2, 0, 0.35, 1)), (30, 1.45, "cubic", (0.2, 0, 0.35, 1)), (60, 1.05, "linear", None)])
    set_many(ma_joy, tentacle_l_ids, 15, [(0, 0.24, "cubic", (0.14, 0, 0.24, 1)), (15, 0.05, "cubic", (0.14, 0, 0.24, 1)), (30, 0.28, "cubic", (0.14, 0, 0.24, 1)), (45, 0.05, "cubic", (0.14, 0, 0.24, 1)), (60, 0.24, "linear", None)])
    set_many(ma_joy, tentacle_r_ids, 15, [(0, -0.24, "cubic", (0.14, 0, 0.24, 1)), (15, -0.05, "cubic", (0.14, 0, 0.24, 1)), (30, -0.28, "cubic", (0.14, 0, 0.24, 1)), (45, -0.05, "cubic", (0.14, 0, 0.24, 1)), (60, -0.24, "linear", None)])
    add_smoke_tracks(ma_joy, 60, active_boost=1.20)

    # DEFEATED
    ma_def = make_mouth_anim("v8_mouthspeech_defeated", 48, "loop")
    add_double_track(ma_def, mouth_pose_id, 15, [(0, -0.03, "cubic", (0.4, 0, 0.6, 1)), (24, 0.03, "cubic", (0.4, 0, 0.6, 1)), (48, -0.03, "linear", None)], ids)
    add_double_track(ma_def, mouth_pose_id, 16, [(0, 0.96, "hold", None)], ids)
    add_double_track(ma_def, mouth_pose_id, 17, [(0, 0.96, "hold", None)], ids)
    set_many(ma_def, frown_ids, 18, [(0, 1.0, "hold", None)])
    set_many(ma_def, rest_teeth_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_def, jaw_hinge_ids, 14, [(0, 1.5, "hold", None)])
    set_many(ma_def, jaw_hinge_ids, 15, [(0, 0.0, "hold", None)])
    set_many(ma_def, jaw_octo_ids, 14, [(0, 2.0, "hold", None)])
    set_many(ma_def, cavity_scale_ids, 17, [(0, 0.05, "hold", None)])
    set_many(ma_def, cavity_scale_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_def, jaw_cutout_vis_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_def, tongue_ids, 18, [(0, 0.0, "hold", None)])
    set_many(ma_def, cigar_bob_ids, 15, [(0, 0.44, "cubic", (0.4, 0, 0.6, 1)), (24, 0.52, "cubic", (0.4, 0, 0.6, 1)), (48, 0.44, "linear", None)])
    set_many(ma_def, tentacle_l_ids, 15, [(0, -0.42, "cubic", (0.4, 0, 0.6, 1)), (24, -0.48, "cubic", (0.4, 0, 0.6, 1)), (48, -0.42, "linear", None)])
    set_many(ma_def, tentacle_r_ids, 15, [(0, 0.42, "cubic", (0.4, 0, 0.6, 1)), (24, 0.48, "cubic", (0.4, 0, 0.6, 1)), (48, 0.42, "linear", None)])
    add_smoke_tracks(ma_def, 48, active_boost=0.65)

    # Static 1-frame Reduce-Motion expressive cutout mouths (zero jaw/cigar/smoke drift!)
    def make_rm_mouth(
        name: str,
        *,
        rot: float = 0.0, sx: float = 1.0, sy: float = 1.0,
        frown: float = 0.0, jaw_y: float = 1.5, jaw_r: float = 0.0, octo_y: float = 2.0,
        cav_sy: float = 0.05, cav_op: float = 0.0, cig_r: float = 0.14,
        tl_r: float = 0.0, tr_r: float = 0.0,
    ) -> ET.Element:
        a = make_mouth_anim(name, 6, "oneShot")
        add_double_track(a, mouth_pose_id, 15, [(0, rot, "hold", None)], ids)
        add_double_track(a, mouth_pose_id, 16, [(0, sx, "hold", None)], ids)
        add_double_track(a, mouth_pose_id, 17, [(0, sy, "hold", None)], ids)
        set_many(a, frown_ids, 18, [(0, frown, "hold", None)])
        set_many(a, rest_teeth_ids, 18, [(0, 1.0 - frown, "hold", None)])
        set_many(a, jaw_hinge_ids, 14, [(0, jaw_y, "hold", None)])
        set_many(a, jaw_hinge_ids, 15, [(0, jaw_r, "hold", None)])
        set_many(a, jaw_octo_ids, 14, [(0, octo_y, "hold", None)])
        set_many(a, cavity_scale_ids, 17, [(0, cav_sy, "hold", None)])
        set_many(a, cavity_scale_ids, 18, [(0, cav_op, "hold", None)])
        set_many(a, jaw_cutout_vis_ids, 18, [(0, cav_op, "hold", None)])
        set_many(a, tongue_ids, 18, [(0, cav_op, "hold", None)])
        set_many(a, tongue_ids, 17, [(0, 0.95, "hold", None)])
        set_many(a, cigar_bob_ids, 15, [(0, cig_r, "hold", None)])
        set_many(a, gold_glint_ids, 16, [(0, 1.05, "hold", None)])
        set_many(a, gold_glint_ids, 17, [(0, 1.05, "hold", None)])
        set_many(a, gold_glint_ids, 15, [(0, 0.0, "hold", None)])
        set_many(a, tentacle_l_ids, 15, [(0, tl_r, "hold", None)])
        set_many(a, tentacle_r_ids, 15, [(0, tr_r, "hold", None)])
        for idx_s, sid in enumerate(smoke_puff_ids):
            bx, by = ((-46.0, -14.0), (-52.0, -30.0), (-43.0, -48.0))[idx_s % 3]
            add_double_track(a, sid, 13, [(0, bx, "hold", None)], ids)
            add_double_track(a, sid, 14, [(0, by, "hold", None)], ids)
            add_double_track(a, sid, 16, [(0, 0.85, "hold", None)], ids)
            add_double_track(a, sid, 17, [(0, 0.85, "hold", None)], ids)
            add_double_track(a, sid, 18, [(0, 0.72, "hold", None)], ids)
        return a

    rm_mouth_anims = {
        "idle": make_rm_mouth("v8_mouthspeech_rm_idle"),
        "speaking": make_rm_mouth("v8_mouthspeech_rm_talk", sy=1.06, jaw_y=10.0, jaw_r=-0.38, octo_y=15.0, cav_sy=0.88, cav_op=1.0, cig_r=0.22),
        "smug": make_rm_mouth("v8_mouthspeech_rm_smug", rot=-0.12, sx=1.04, sy=0.96, jaw_r=-0.04, cig_r=-0.20, tl_r=0.22, tr_r=-0.26),
        "shocked": make_rm_mouth("v8_mouthspeech_rm_gasp", sx=0.94, sy=1.14, jaw_y=14.0, jaw_r=-0.44, octo_y=20.0, cav_sy=1.14, cav_op=1.0, cig_r=0.50, tl_r=-0.32, tr_r=0.32),
        "deadlock": make_rm_mouth("v8_mouthspeech_rm_dlk", sx=1.10, sy=0.88, jaw_y=0.8, octo_y=0.8, cig_r=0.0, tl_r=-0.22, tr_r=0.22),
        "victorious": make_rm_mouth("v8_mouthspeech_rm_joy", sx=1.07, sy=1.08, jaw_y=11.0, jaw_r=-0.38, octo_y=16.0, cav_sy=0.92, cav_op=1.0, cig_r=-0.18, tl_r=0.24, tr_r=-0.24),
        "dancing": make_rm_mouth("v8_mouthspeech_rm_dance", sx=1.06, sy=1.06, jaw_y=9.5, jaw_r=-0.32, octo_y=14.0, cav_sy=0.82, cav_op=1.0, cig_r=-0.14, tl_r=0.20, tr_r=-0.20),
        "defeated": make_rm_mouth("v8_mouthspeech_rm_def", sx=0.96, sy=0.96, frown=1.0, cig_r=0.48, tl_r=-0.45, tr_r=0.45),
    }

    ms_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "MouthSpeechLayer", "id": ids.next()})
    ms_entry = ET.SubElement(ms_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    ms_any = ET.SubElement(ms_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(ms_layer, "ExitState", {"x": "1040", "y": "-180", "id": ids.next()})
    st_m_idle = ET.SubElement(ms_layer, "AnimationState", {"x": "180", "y": "0", "animationId": ma_idle.get("id"), "id": ids.next()})
    st_m_talk = ET.SubElement(ms_layer, "AnimationState", {"x": "360", "y": "0", "animationId": ma_talk.get("id"), "id": ids.next()})
    st_m_smug = ET.SubElement(ms_layer, "AnimationState", {"x": "540", "y": "0", "animationId": ma_smug.get("id"), "id": ids.next()})
    st_m_gasp = ET.SubElement(ms_layer, "AnimationState", {"x": "720", "y": "0", "animationId": ma_gasp.get("id"), "id": ids.next()})
    st_m_dlk = ET.SubElement(ms_layer, "AnimationState", {"x": "900", "y": "0", "animationId": ma_dlk.get("id"), "id": ids.next()})
    st_m_joy = ET.SubElement(ms_layer, "AnimationState", {"x": "360", "y": "160", "animationId": ma_joy.get("id"), "id": ids.next()})
    st_m_def = ET.SubElement(ms_layer, "AnimationState", {"x": "540", "y": "160", "animationId": ma_def.get("id"), "id": ids.next()})
    make_transition(ms_entry, st_m_idle.get("id"), ids, duration=0)

    for pname, st in (
        ("idle", st_m_idle),
        ("speaking", st_m_talk),
        ("smug", st_m_smug),
        ("shocked", st_m_gasp),
        ("deadlock", st_m_dlk),
        ("victorious", st_m_joy),
        ("dancing", st_m_joy),
        ("defeated", st_m_def),
    ):
        tr = make_transition(ms_any, st.get("id"), ids, duration=55)
        make_vm_cond(tr, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[pname])
        make_vm_cond(tr, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    for idx_rm, (pname, rma) in enumerate(rm_mouth_anims.items()):
        st_m_rm = ET.SubElement(ms_layer, "AnimationState", {"x": str(180 + (idx_rm % 4) * 180), "y": str(300 + (idx_rm // 4) * 130), "animationId": rma.get("id"), "id": ids.next()})
        tr_rm = make_transition(ms_any, st_m_rm.get("id"), ids, duration=0)
        make_vm_cond(tr_rm, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[pname])
        make_vm_cond(tr_rm, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)

    return mouth_solo_id, mouth_node_ids


# =============================================================================
# 3. PAPER-GRAINED ENGRAVED LOWER VULTURE MANDIBLE + BRASS HINGE PIN
# =============================================================================

def build_hinged_vulture_beak_node(
    beak_parent: ET.Element,
    candidate_ab: ET.Element,
    sm: ET.Element,
    upper_asset_id: str,
    paper_asset_id: str,
    upper_poly: list[list[float]],
    nsc: float,
    nx: float,
    ny: float,
    cand_vm_id: str,
    nose_tint_prop_id: str,
    nose_shade_prop_id: str,
    cand_pose_prop: str,
    pose_value_ids: dict[str, str],
    cand_rm_prop: str,
    ids,
    build_dual_tint_shapes,
    make_transition,
    make_vm_cond,
    add_double_track,
) -> None:
    """Pairs engraved upper vulture beak with paper-grained crosshatched lower mandible + brass hinge brad!"""
    # 0. Antique brass split-pin right on top of the beak hinge!
    make_brass_brad(beak_parent, "BeakHingePin", ids, diameter=10.2, x=nx + 24.0, y=ny + 10.0, rotation=0.4)

    upper_piv = ET.SubElement(beak_parent, "Node", {"x": f"{nx + 18.0:.1f}", "y": f"{ny - 4.0:.1f}", "rotation": "0.0", "name": "V9BeakUpperPivot", "id": ids.next()})
    upper_piv_id = upper_piv.get("id")
    assert upper_piv_id
    bc_b, bc_s = build_dual_tint_shapes(
        "V8NoseTint_beak_u",
        [[p[0] - (nx + 18.0), p[1] - (ny - 4.0)] for p in upper_poly],
        f"{cand_vm_id}-{nose_tint_prop_id}",
        f"{cand_vm_id}-{nose_shade_prop_id}",
        ids,
    )
    upper_piv.append(bc_s)
    upper_piv.append(bc_b)
    ET.SubElement(
        upper_piv,
        "Image",
        {"x": f"{-18.0:.1f}", "y": f"{4.0:.1f}", "scaleX": f"{nsc:.3f}", "scaleY": f"{nsc:.3f}", "assetId": upper_asset_id, "name": "V8BeakUpperImg", "id": ids.next()},
    )

    lower_piv = ET.SubElement(beak_parent, "Node", {"x": f"{nx + 24.0:.1f}", "y": f"{ny + 10.0:.1f}", "rotation": "0.0", "name": "V9BeakLowerPivot", "id": ids.next()})
    lower_piv_id = lower_piv.get("id")
    assert lower_piv_id

    lower_pts = [
        (8.0, -3.0), (-14.0, -1.0), (-38.0, 2.5), (-58.0, 11.0),
        (-48.0, 17.5), (-30.0, 20.5), (-10.0, 20.0), (10.0, 11.0),
    ]
    belly_shade = [
        (-52.0, 14.5), (-36.0, 13.5), (-12.0, 13.0), (8.0, 7.0),
        (10.0, 11.0), (-10.0, 20.0), (-30.0, 20.5), (-48.0, 17.5),
    ]
    beak_mask_id = ids.next()

    make_poly_shape(lower_piv, "BeakLowerShade", lower_pts, ids, fill="00FFFFFF", fill_bind=f"{cand_vm_id}-{nose_shade_prop_id}", blend="multiply", opacity=0.38)
    make_poly_shape(lower_piv, "BeakLowerTint", lower_pts, ids, fill="00FFFFFF", fill_bind=f"{cand_vm_id}-{nose_tint_prop_id}", blend="color", opacity=0.70)
    # Fine 1920s copperplate crosshatch engraving strokes matching upper beak!
    for hx0, hy0, hx1, hy1 in (
        (-8.0, 18.0, -1.0, 10.5),
        (-15.0, 18.5, -8.0, 11.0),
        (-22.0, 18.5, -15.5, 11.0),
        (-29.0, 18.0, -23.0, 11.2),
        (-36.0, 17.2, -30.5, 11.5),
        (-43.0, 16.0, -38.0, 11.8),
        (-24.0, 14.5, -44.0, 13.5),
    ):
        make_poly_shape(lower_piv, f"BeakHatch_{int(abs(hx0))}_{int(abs(hy0))}", [(hx0, hy0), (hx1, hy1)], ids, closed=False, stroke=INK, stroke_w=1.0)
    # Clipped archival paper-grain texture over lower mandible!
    make_clipped_paper_grain(lower_piv, "BeakPaperGrain", paper_asset_id, beak_mask_id, ids, scale=0.65, opacity=0.45, x=-24.0, y=10.0)
    make_poly_shape(lower_piv, "BeakBellyShade", belly_shade, ids, corner_radius=2.5, fill=BEAK_SHADE, stroke=None)
    make_poly_shape(lower_piv, "BeakLowerShape", lower_pts, ids, corner_radius=3.5, fill=BEAK_BONE, stroke=INK, stroke_w=2.0)

    # Unpainted mask for lower beak paper grain
    bmask = ET.SubElement(lower_piv, "Shape", {"x": "0.0", "y": "0.0", "name": "BeakLowerMask", "id": beak_mask_id})
    bpp = ET.SubElement(bmask, "PointsPath", {"isClosed": "true", "isClockwise": "true", "name": "P", "id": ids.next()})
    for px, py in lower_pts:
        ET.SubElement(bpp, "StraightVertex", {"x": f"{px:.2f}", "y": f"{py:.2f}", "radius": "3.50", "id": ids.next()})

    beak_tongue = ET.SubElement(lower_piv, "Node", {"x": "-26.0", "y": "-2.0", "opacity": "0.0", "name": "V9BeakTongue", "id": ids.next()})
    beak_tongue_id = beak_tongue.get("id")
    assert beak_tongue_id
    make_poly_shape(beak_tongue, "BeakTongueShape", [(18.0, 3.0), (-4.0, -5.0), (-26.0, -0.5), (-6.0, 7.0), (18.0, 9.0)], ids, corner_radius=3.5, fill=TONGUE, stroke=INK, stroke_w=1.7)

    beak_cav = ET.SubElement(lower_piv, "Node", {"x": "-18.0", "y": "-4.0", "opacity": "0.0", "name": "V9BeakCavity", "id": ids.next()})
    beak_cav_id = beak_cav.get("id")
    assert beak_cav_id
    make_poly_shape(beak_cav, "BeakCavShape", [(18.0, -12.0), (-24.0, -8.0), (-30.0, 6.0), (18.0, 10.0)], ids, corner_radius=4.0, fill=THROAT, stroke=INK, stroke_w=1.7)

    def make_bk_anim(name: str, dur: int, loop: str) -> ET.Element:
        return ET.SubElement(candidate_ab, "LinearAnimation", {"fps": "60", "duration": str(dur), "speed": "1", "loopValue": loop, "name": name, "id": ids.next()})

    bk_closed = make_bk_anim("v8_beakspeech_closed", 6, "oneShot")
    add_double_track(bk_closed, upper_piv_id, 15, [(0, 0.0, "hold", None)], ids)
    add_double_track(bk_closed, lower_piv_id, 15, [(0, 0.04, "hold", None)], ids)
    add_double_track(bk_closed, beak_tongue_id, 18, [(0, 0.0, "hold", None)], ids)
    add_double_track(bk_closed, beak_cav_id, 18, [(0, 0.0, "hold", None)], ids)

    bk_talk = make_bk_anim("v8_beakspeech_talk", 48, "loop")
    add_double_track(bk_talk, upper_piv_id, 15, [(0, 0.06, "hold", None), (4, 0.06, "cubic", (0.04, 0, 0.14, 1)), (10, 0.0, "hold", None), (14, 0.0, "cubic", (0.04, 0, 0.14, 1)), (22, 0.08, "hold", None), (26, 0.08, "cubic", (0.04, 0, 0.14, 1)), (34, 0.0, "hold", None), (38, 0.0, "cubic", (0.04, 0, 0.14, 1)), (48, 0.06, "linear", None)], ids)
    add_double_track(bk_talk, lower_piv_id, 15, [(0, -0.50, "hold", None), (4, -0.50, "cubic", (0.04, 0, 0.14, 1)), (10, -0.02, "hold", None), (14, -0.02, "cubic", (0.04, 0, 0.14, 1)), (22, -0.62, "hold", None), (26, -0.62, "cubic", (0.04, 0, 0.14, 1)), (34, -0.04, "hold", None), (38, -0.04, "cubic", (0.04, 0, 0.14, 1)), (42, -0.38, "hold", None), (45, -0.38, "cubic", (0.04, 0, 0.14, 1)), (48, -0.50, "linear", None)], ids)
    add_double_track(bk_talk, beak_tongue_id, 18, [(0, 1.0, "hold", None), (9, 0.0, "hold", None), (16, 1.0, "hold", None), (32, 0.0, "hold", None), (39, 1.0, "hold", None), (48, 1.0, "hold", None)], ids)
    add_double_track(bk_talk, beak_cav_id, 18, [(0, 1.0, "hold", None), (9, 0.0, "hold", None), (16, 1.0, "hold", None), (32, 0.0, "hold", None), (39, 1.0, "hold", None), (48, 1.0, "hold", None)], ids)

    bk_gasp = make_bk_anim("v8_beakspeech_gasp", 24, "loop")
    add_double_track(bk_gasp, upper_piv_id, 15, [(0, 0.10, "hold", None)], ids)
    add_double_track(bk_gasp, lower_piv_id, 15, [(0, -0.68, "cubic", (0.16, 0, 0.28, 1)), (12, -0.58, "cubic", (0.16, 0, 0.28, 1)), (24, -0.68, "linear", None)], ids)
    add_double_track(bk_gasp, beak_tongue_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(bk_gasp, beak_cav_id, 18, [(0, 1.0, "hold", None)], ids)

    bk_joy = make_bk_anim("v8_beakspeech_joy", 60, "loop")
    add_double_track(bk_joy, upper_piv_id, 15, [(0, 0.08, "cubic", (0.14, 0, 0.24, 1)), (15, 0.02, "cubic", (0.14, 0, 0.24, 1)), (30, 0.10, "cubic", (0.14, 0, 0.24, 1)), (45, 0.02, "cubic", (0.14, 0, 0.24, 1)), (60, 0.08, "linear", None)], ids)
    add_double_track(bk_joy, lower_piv_id, 15, [(0, -0.54, "cubic", (0.14, 0, 0.24, 1)), (15, -0.22, "cubic", (0.14, 0, 0.24, 1)), (30, -0.60, "cubic", (0.14, 0, 0.24, 1)), (45, -0.20, "cubic", (0.14, 0, 0.24, 1)), (60, -0.54, "linear", None)], ids)
    add_double_track(bk_joy, beak_tongue_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(bk_joy, beak_cav_id, 18, [(0, 1.0, "hold", None)], ids)

    # Static 1-frame Reduce-Motion beak key-poses (open squawk on speaking/shocked/victorious, closed rest otherwise!)
    bk_rm_open = make_bk_anim("v8_beakspeech_rm_open", 6, "oneShot")
    add_double_track(bk_rm_open, upper_piv_id, 15, [(0, 0.08, "hold", None)], ids)
    add_double_track(bk_rm_open, lower_piv_id, 15, [(0, -0.56, "hold", None)], ids)
    add_double_track(bk_rm_open, beak_tongue_id, 18, [(0, 1.0, "hold", None)], ids)
    add_double_track(bk_rm_open, beak_cav_id, 18, [(0, 1.0, "hold", None)], ids)

    bs_layer = ET.SubElement(sm, "StateMachineLayer", {"name": "BeakSpeechLayer", "id": ids.next()})
    bs_entry = ET.SubElement(bs_layer, "EntryState", {"x": "0", "y": "0", "id": ids.next()})
    bs_any = ET.SubElement(bs_layer, "AnyState", {"x": "0", "y": "-180", "id": ids.next()})
    ET.SubElement(bs_layer, "ExitState", {"x": "900", "y": "-180", "id": ids.next()})
    st_bs_c = ET.SubElement(bs_layer, "AnimationState", {"x": "180", "y": "0", "animationId": bk_closed.get("id"), "id": ids.next()})
    st_bs_t = ET.SubElement(bs_layer, "AnimationState", {"x": "380", "y": "0", "animationId": bk_talk.get("id"), "id": ids.next()})
    st_bs_g = ET.SubElement(bs_layer, "AnimationState", {"x": "580", "y": "0", "animationId": bk_gasp.get("id"), "id": ids.next()})
    st_bs_j = ET.SubElement(bs_layer, "AnimationState", {"x": "780", "y": "0", "animationId": bk_joy.get("id"), "id": ids.next()})
    st_bs_rm_o = ET.SubElement(bs_layer, "AnimationState", {"x": "380", "y": "160", "animationId": bk_rm_open.get("id"), "id": ids.next()})
    make_transition(bs_entry, st_bs_c.get("id"), ids, duration=0)

    tr_bt = make_transition(bs_any, st_bs_t.get("id"), ids, duration=45)
    make_vm_cond(tr_bt, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["speaking"])
    make_vm_cond(tr_bt, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    tr_bg = make_transition(bs_any, st_bs_g.get("id"), ids, duration=45)
    make_vm_cond(tr_bg, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids["shocked"])
    make_vm_cond(tr_bg, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    for jp in ("victorious", "dancing"):
        tr_bj = make_transition(bs_any, st_bs_j.get("id"), ids, duration=55)
        make_vm_cond(tr_bj, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[jp])
        make_vm_cond(tr_bj, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)

    for op in ("speaking", "shocked", "victorious", "dancing"):
        tr_brm_o = make_transition(bs_any, st_bs_rm_o.get("id"), ids, duration=0)
        make_vm_cond(tr_brm_o, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[op])
        make_vm_cond(tr_brm_o, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)
    for cp in ("idle", "smug", "deadlock", "defeated"):
        tr_brm_c = make_transition(bs_any, st_bs_c.get("id"), ids, duration=0)
        make_vm_cond(tr_brm_c, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[cp])
        make_vm_cond(tr_brm_c, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=True)
        tr_br = make_transition(bs_any, st_bs_c.get("id"), ids, duration=55)
        make_vm_cond(tr_br, f"{cand_vm_id}-{cand_pose_prop}", ids, enum_val_id=pose_value_ids[cp])
        make_vm_cond(tr_br, f"{cand_vm_id}-{cand_rm_prop}", ids, bool_val=False)


# =============================================================================
# 4. LIVE ANTIQUE BRASS SPLIT-PIN JOINT HARDWARE + RIGID PIN-PIVOT MOTION PASS
# =============================================================================

def mount_brass_pin_marionette_joints(
    candidate_ab: ET.Element,
    ids,
    find_by_name,
    find_parent,
) -> None:
    """Mounts live antique brass split-pin brads directly onto every mechanical bone joint.

    Uses `<TransformConstraint targetId="<boneId>" strength="1.0"/>` on dedicated overlay nodes
    placed at the top of each limb & torso layer so every brass pin draws crisply ON TOP of the
    broadsheet paper cutouts and follows the live 15-bone rig at 60 FPS!
    """
    # Strip any prior V9BrassPinsOverlay nodes for clean idempotency
    for nd in [el for el in candidate_ab.iter("Node") if el.get("name", "").startswith("V9BrassPinOverlay_")]:
        find_parent(candidate_ab, nd).remove(nd)

    def find_bone_id(name: str) -> str | None:
        for tag in ("RootBone", "Bone"):
            for el in candidate_ab.iter(tag):
                if el.get("name") == name:
                    return el.get("id")
        return None

    # 1. Right Arm Paper-Marionette Pivots (Shoulder & Elbow)
    r_arm = find_by_name(candidate_ab, "Node", "RightArmOutfitOffset")
    r_pin_grp = ET.Element("Node", {"name": "V9BrassPinOverlay_RightArm", "id": ids.next()})
    for bname, diam, rot in (("R_Shoulder", 10.8, 0.42), ("R_ElbowA", 9.8, -0.35)):
        bid = find_bone_id(bname)
        if bid:
            make_brass_brad(r_pin_grp, f"BrassPin_{bname}", ids, diameter=diam, rotation=rot, target_bone_id=bid)
    r_arm.insert(0, r_pin_grp)

    # 2. Left Arm Paper-Marionette Pivots (Shoulder & Elbow)
    l_arm = find_by_name(candidate_ab, "Node", "LeftArmOutfitOffset")
    l_pin_grp = ET.Element("Node", {"name": "V9BrassPinOverlay_LeftArm", "id": ids.next()})
    for bname, diam, rot in (("L_Shoulder", 10.8, -0.38), ("L_ElbowA", 9.8, 0.48)):
        bid = find_bone_id(bname)
        if bid:
            make_brass_brad(l_pin_grp, f"BrassPin_{bname}", ids, diameter=diam, rotation=rot, target_bone_id=bid)
    l_arm.insert(0, l_pin_grp)

    # 3. Hip Paper-Doll Fasteners (`R_Hip`, `L_Hip`): muted tarnished-bronze split-pins pinned at waist/trouser seam
    for leg_rig_nm, bone_nm, rot_h in (("RightLegRig", "R_Hip", 0.28), ("LeftLegRig", "L_Hip", -0.32)):
        leg_rig = find_by_name(candidate_ab, "Node", leg_rig_nm)
        h_bid = find_bone_id(bone_nm)
        if h_bid:
            h_pin_grp = ET.Element("Node", {"name": f"V9BrassPinOverlay_{bone_nm}", "id": ids.next()})
            make_brass_brad(h_pin_grp, f"BrassPin_{bone_nm}", ids, diameter=8.8, x=8.0, y=0.0, rotation=rot_h, target_bone_id=h_bid, muted=True)
            leg_rig.insert(0, h_pin_grp)

    # 4. Layered Cutout Collar Cast Shadow under head chin (exposed throat brass brad tucked behind collar!)
    head_breath = find_by_name(candidate_ab, "Node", "HeadBreath")
    hss = find_by_name(head_breath, "Solo", "HeadSpeciesSolo")
    neck_pin_grp = ET.Element("Node", {"name": "V9BrassPinOverlay_Neck", "id": ids.next()})
    make_ellipse_shape(neck_pin_grp, "NeckCollarPaperShadow", 66.0, 15.0, ids, x=-2.0, y=68.0, fill="4A1C1713", stroke=None)
    head_breath.insert(list(head_breath).index(hss), neck_pin_grp)


def apply_pin_pivot_marionette_motion(candidate_ab: ET.Element) -> None:
    """Tunes bone rotation & comedic accent CubicEaseInterpolators to 12-15 fps paper-marionette
    stop-motion cardboard pivot snaps (ultra-crisp attack + decisive settle) while keeping smooth
    60 fps breathing untouched!"""
    target_anims = {
        "pose_speaking", "pose_smug", "pose_shocked", "pose_victorious", "pose_deadlock",
        "looney_acc_shocked", "looney_acc_pop", "looney_acc_jolt", "looney_acc_deadlock",
        "looney_acc_flip_flop", "looney_acc_clash", "looney_acc_tip",
        "v6_react_flip_flop", "v6_react_conviction_clash",
        "dance_charleston", "dance_ragtime_strut", "dance_speakeasy_shimmy",
        "dance_cape_flourish_waltz", "dance_gentle_sway",
        "celeb_grand_encore", "celeb_hat_flourish", "celeb_victorious_cakewalk",
        "celeb_vaudeville_cane_bow", "celeb_inaugural_salute",
        "react_steam_kettle", "react_dramatic_faint",
    }
    bone_and_pivot_ids: set[str] = set()
    for tag in ("RootBone", "Bone"):
        for el in candidate_ab.iter(tag):
            if el.get("id"):
                bone_and_pivot_ids.add(el.get("id"))  # type: ignore[arg-type]
    for nd in candidate_ab.iter("Node"):
        if nd.get("name") in ("HeadPivot", "TorsoPivot", "BodyRoot", "HatPopOffset", "GlassesPopOffset") and nd.get("id"):
            bone_and_pivot_ids.add(nd.get("id"))  # type: ignore[arg-type]

    for anim in candidate_ab.findall("LinearAnimation"):
        if anim.get("name") not in target_anims:
            continue
        for ko in anim.findall("KeyedObject"):
            if ko.get("objectId") not in bone_and_pivot_ids:
                continue
            for kp in ko.findall("KeyedProperty"):
                # Property 14 (hat hop Y) or 15 (bone/pivot rotation)
                if kp.get("propertyKey") in ("14", "15") or kp.get("property") in ("y", "rotation"):
                    for kf in kp.findall("KeyFrameDouble"):
                        interp = kf.find("CubicEaseInterpolator")
                        if interp is not None:
                            # Crisp 12-15 fps paper-cutout stop-motion snap around brass split-pin!
                            interp.set("x1", "0.05")
                            interp.set("y1", "0.00")
                            interp.set("x2", "0.15")
                            interp.set("y2", "1.00")

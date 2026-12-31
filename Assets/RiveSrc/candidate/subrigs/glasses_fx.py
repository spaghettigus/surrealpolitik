#!/usr/bin/env python3
"""Eyewear Sub-Rigs (`glasses_fx` slot family).

Slot registry for eyewear nested sub-rigs bound to the Standard Part-FX Contract:
  - Preview-gated Wave 2B (`--include-wave2-protos`): `ChainMonocleProto`, `HypnoSpecsProto`.
  - Socket: `GlassesPivot` (`x=-8, y=-24` relative to `HeadPivot`, lifted by `EyewearClearanceLayer`).
"""

from __future__ import annotations


def build_glasses_subrigs() -> tuple[str, ...]:
    """Registry of Eyewear sub-rig artboards (preview-gated until Wave 2 Catalog PR)."""
    return ("ChainMonocleProto", "HypnoSpecsProto")

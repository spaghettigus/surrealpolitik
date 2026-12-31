#!/usr/bin/env python3
"""Nose & Mouth Sub-Rigs (`nose_mouth_fx` slot family).

Slot registry for nose & mouth nested sub-rigs bound to the Standard Part-FX Contract:
  - Shipping Wave 1: `BullhornFX` (mounted on `V8Nose_gramophone_horn`).
  - Preview-gated Wave 2B (`--include-wave2-protos`): `PinocchioNoseProto`.
  - Socket: `V8NoseAnchor` / `MouthPivot` relative to `HeadPivot` (depth-calibrated by `V10MuzzleDepthLayer`).
"""

from __future__ import annotations


def build_nose_mouth_subrigs() -> tuple[str, ...]:
    """Registry of shipping Nose & Mouth sub-rig artboards."""
    return ("BullhornFX",)

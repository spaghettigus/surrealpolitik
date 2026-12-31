#!/usr/bin/env python3
"""Lapel Sub-Rigs (`lapel_fx` slot family).

Slot registry for lapel nested sub-rigs bound to the Standard Part-FX Contract:
  - Shipping Wave 1: `CarnationSquirtFX` (mounted on `Lapel_carnation`).
  - Preview-gated Wave 2B (`--include-wave2-protos`): `FlipFlopPinwheelProto`.
  - Socket: `LapelPivot` (`x=-24, y=-44` relative to `TorsoPivot`).
"""

from __future__ import annotations


def build_lapel_subrigs() -> tuple[str, ...]:
    """Registry of shipping Lapel sub-rig artboards."""
    return ("CarnationSquirtFX",)

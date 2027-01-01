"""Modular Sub-Rig Component Architecture for Surrealpolitik: The Debate.

Organizes active animated nested Rive sub-rigs (`isComponent="true"`) cleanly by slot family:
  - `contract`       — Standard Part-FX ViewModel Contract, bidirectional/pingPong SM wiring & Option A primitives
  - `hat_fx`         — Hat & overhead sub-rigs (`CuckooStovepipeProto`, `MarionetteCrossbarProto`)
  - `outfit_fx`      — Outfit & arm-prop sub-rigs (`AccordionBoxingArmProto`, `BankVaultChestProto`)
  - `locomotion_fx`  — Leg/locomotion silhouette-breakers (`PennyFarthingProto`, `PogoSpringProto`, `CircusStiltsProto`)
"""

from .contract import (
    PART_FX_CONTRACT_SPEC,
    ensure_part_fx_contract_on_vm,
    make_component_artboard,
    mount_nested_front,
    wire_bidirectional_fx_sm,
)
from .hat_fx import build_wave2c_hat_protos
from .locomotion_fx import build_wave2c_locomotion_protos
from .outfit_fx import build_wave2c_outfit_protos

__all__ = [
    "PART_FX_CONTRACT_SPEC",
    "ensure_part_fx_contract_on_vm",
    "make_component_artboard",
    "mount_nested_front",
    "wire_bidirectional_fx_sm",
    "build_wave2c_hat_protos",
    "build_wave2c_outfit_protos",
    "build_wave2c_locomotion_protos",
]

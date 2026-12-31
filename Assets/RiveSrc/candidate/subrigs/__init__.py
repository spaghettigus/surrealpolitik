"""Modular Sub-Rig Component Architecture for Surrealpolitik: The Debate.

Organizes animated nested Rive sub-rigs (`isComponent="true"`) cleanly by slot family:
  - `contract`       — Standard Part-FX ViewModel Contract, bidirectional/pingPong SM wiring & Option A primitives
  - `hat_fx`         — Hat slot sub-rigs (BirdcageFX, TopHatSteamFX, PressCardFX + Wave 2B/2C previews)
  - `glasses_fx`     — Eyewear slot sub-rigs (Wave 2B ChainMonocle, HypnoSpecs previews)
  - `nose_mouth_fx`  — Nose & mouth slot sub-rigs (BullhornFX + Wave 2B PinocchioNose preview)
  - `lapel_fx`       — Lapel slot sub-rigs (CarnationSquirtFX + Wave 2B FlipFlopPinwheel preview)
  - `outfit_fx`      — Outfit & arm-prop sub-rigs (Wave 2B SandwichBoard/PorkBarrel + Wave 2C AccordionBoxingArm/BankVaultChest)
  - `locomotion_fx`  — Leg/locomotion silhouette-breakers (Wave 2C PennyFarthing, PogoSpring, CircusStilts)
"""

from .contract import (
    PART_FX_CONTRACT_SPEC,
    ensure_part_fx_contract_on_vm,
    make_component_artboard,
    mount_nested_front,
    wire_bidirectional_fx_sm,
)
from .glasses_fx import build_glasses_subrigs
from .hat_fx import build_hat_subrigs, build_wave2c_hat_protos
from .lapel_fx import build_lapel_subrigs
from .locomotion_fx import build_wave2c_locomotion_protos
from .nose_mouth_fx import build_nose_mouth_subrigs
from .outfit_fx import build_wave2c_outfit_protos

__all__ = [
    "PART_FX_CONTRACT_SPEC",
    "ensure_part_fx_contract_on_vm",
    "make_component_artboard",
    "mount_nested_front",
    "wire_bidirectional_fx_sm",
    "build_hat_subrigs",
    "build_glasses_subrigs",
    "build_nose_mouth_subrigs",
    "build_lapel_subrigs",
    "build_wave2c_hat_protos",
    "build_wave2c_outfit_protos",
    "build_wave2c_locomotion_protos",
]

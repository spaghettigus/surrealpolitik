# Rive Rig Source & Season 2–6 Modular Sub-Rig Authoring Guide

The app loads **one unified Broadsheet Paper-Marionette composite rig**, `candidate/` (schema v9,
v10 Wave 2 Broadsheet Collage & Modular Sub-Rig Architecture), inside a single unwatermarked
`< 1.80 MB` soft-target (`< 5.0 MB` hard-cap) binary (`candidate.riv`, ~1.44 MiB, strictly 8 active
shipping artboards).

---

## 1. Modular Directory Layout (`Assets/RiveSrc/candidate/`)

```
Assets/RiveSrc/candidate/
├── rig_manifest.json                  # Canonical schema v9 data contract (parts, sockets, emotes, clearance profiles)
├── build_modular_rig.py               # Deterministic top-level compiler (--paper-mode subtle|ransom, --include-wave2-protos)
├── apply_broadsheet_finish.py         # Option A tactile archival broadsheet 2px paper rim & grain processor
├── compile_modular_head_v8.py         # 6 head domes, 8 L/R ears, 8 noses/beak, Moore-neighbor SlotTint masks
├── compile_vector_face_v9.py          # Native Rive vector LooneyEyesComponent (5 eye styles) & Terry-Gilliam split-jaw mouths
├── compile_v10_living_marionette.py   # Shipping Wave 1 living wearables, 38x38 shoulder tabs, secondary physics & base masks
├── compile_v10_wave2_collage.py       # Brass split-pin joinery, 12-15fps stepped snap, mirror-safe ransom FX & full masks
├── compile_v10_wave2b_hybrid.py       # Shipping muzzle-depth calibration + Wave 2B hybrid sub-rig artboard builders
├── compile_v12_wave2_promotion.py     # Preview-gated (--include-wave2-protos) Phase B real-slot promotion (white_gloves + 14 Wave 2B/2C slots + 4 new 15-bone emotes)
├── compile_v12_living_boss_wearables.py # Shipping living vector motion on 5 wearables (clockwork_antlers, opera_crown, aviator_goggles, brass_monocle_fob, gilded_gavel; 0 extra artboards)
├── compile_v12_body_builds.py         # Shipping parametric puppet body builds (`bodyBuild`: classic | stout | lanky; 0 extra sprites, floor-pinned)
├── subrigs/                           # Plug-and-play Modular Sub-Rig Component Architecture (by slot family)
│   ├── __init__.py
│   ├── contract.py                    # Standard Part-FX ViewModel Contract, Option A primitives & bidirectional SM builder
│   ├── hat_fx.py                      # Hat & overhead sub-rigs (BirdcageFX, TopHatSteamFX, PressCardFX, Cuckoo, Crossbar)
│   ├── glasses_fx.py                  # Eyewear sub-rigs (ChainMonocle, HypnoSpecs)
│   ├── nose_mouth_fx.py               # Nose & mouth sub-rigs (BullhornFX, PinocchioNose)
│   ├── lapel_fx.py                    # Lapel sub-rigs (CarnationSquirtFX, FlipFlopPinwheel)
│   ├── outfit_fx.py                   # Outfit & arm-prop sub-rigs (SandwichBoard, PorkBarrel, BoxingArm, BankVault)
│   └── locomotion_fx.py               # Leg/locomotion silhouette-breakers (PennyFarthing, PogoSpring, CircusStilts)
├── assets/                            # 94 deduplicated shipping Option A WebP sprites (tiered q=84/80) + wave2b/ & tier2/ staged cutouts
├── preview_thumbs/                    # 15 standardized 1:1 Wardrobe PartThumbs (<= 25 KB) for Phase B white_gloves + 14 Wave 2B/2C items
├── scene.rml                          # Compiled deterministic shipping RML (strictly 8 active artboards)
└── rive.yaml                          # Artboard & Studio workspace metadata

Assets/RiveSrc/stage_previews/         # Preview-staged Season 2 modular paper-theater flats (<= 850 KB/stage), podiums (<= 60 KB) & WCAG AAA manifest
```

---

## 2. Standard Part-FX ViewModel Contract (`LooneyFaceVM`)

Every shipping and Season 2–6 nested component sub-rig (`isComponent="true"`, mounted via
`<NestedArtboard dataBindPathIds="{cand_vm_id}-{face_prop_id}">`) binds to ONE unified contract on
`LooneyFaceVM` (enforced by `subrigs/contract.py` and verified by `.claude/scripts/verify_rive_assets.py`):

| Property | Type | Purpose |
|---|---|---|
| `pose` | `Enum (PoseState)` | Current `CandidatePose` (`idle`, `speaking`, `smug`, `shocked`, `victorious`, `defeated`, `deadlock`, `dancing`) |
| `reduceMotion` | `Boolean` | Instant `0ms` snap from `AnyState` to static 1-frame `*_rm_*` cutout key-pose (`0.0000%` drift) |
| `mirrored` | `Boolean` | Left/right debate seat facing flag for asymmetric props & typography unmirroring |
| `playTrigger` | `Trigger` | Explicit forward play / wind-up trigger (`speed="1"`, `loop` or `pingPong`) |
| `reverseTrigger` | `Trigger` | Explicit bidirectional rewind / recoil trigger (native Rive `AnimationState speed="-1"`) |
| `primaryTint` | `Color` | Active slot primary custom ink tint (`0xAARRGGBB`) |
| `shadeTint` | `Color` | Active slot secondary/shading custom ink tint (`0xAARRGGBB`) |
| `shout`, `winFlourish`, `loseWince`, `flipFlopWince`, `convictionClash`, `authenticMirror`, `pollSweepWin` | `Trigger` | Debate & RuleSet v6 one-shot reaction bursts |

Use `subrigs.contract.wire_bidirectional_fx_sm(...)` for every new sub-rig so `Entry -> idle`,
`AnyState -> rm_static (0ms)`, `playTrigger -> active (speed=1)`, and `reverseTrigger -> reverse (speed=-1)`
are wired identically with zero ad-hoc state-machine hacks.

---

## 3. Anatomical Socket Coordinates & 3/4 Plane Angle Rules

All sprites on `Candidate` (`680×880`, origin `BodyRoot=(340, 796.2)`) share a consistent **3/4 stage
plane** (characters natively authored facing left; `mirrored=true` flips `BodyRoot.scaleX = -1` for
Wardrobe & Left-seat debate player):

| Slot Family | Host Parent Node | Local Anchor `(x, y)` | Z-Order / Clearance Rules |
|---|---|---|---|
| **Hat / Overhead** | `HatSolo` parent (`HatPivot` + `HatPopOffset`) | `(-2, -18..-24)` | Drawn in front of `HeadPivot`; lifts via `HatBrimClearanceLayer` & `HairHatFitLayer`; overhead rigs (e.g. `MarionetteCrossbar`) mount on `BreathRoot` `(0, -548)` |
| **Eyewear** | `GlassesSolo` parent (`GlassesPopOffset`) | `(-4..+8, -6..-12)` | Drawn over `LooneyEyesComponent`; shifted by `EyewearClearanceLayer` (`smug` peek-over, `shocked` forehead pop) |
| **Nose / Beak** | `NoseSpeciesOffset` (under `HeadPivot`) | `(-34, +6)` | Depth-calibrated against `MouthPivot` via `V10MuzzleDepthLayer`; `full_beak` hides standalone `MouthSolo` |
| **Lapel** | `LapelSolo` parent (under `TorsoPivot`) | `(+2, +2)` | Drawn in front of `OutfitFrontSolo`; stays clear of `NeckFrontSolo` |
| **Outfit / Torso** | `TorsoPivot` (before `OutfitFrontSolo`) | `(-2..-4, -10..-14)` | Sits behind `RightArmOutfitOffset` and in front of `TorsoTailsBackPivot` |
| **Arm Props** | `R_Wrist` or `TorsoPivot` shoulder socket | `R_Wrist (20..24, 0)` / `TorsoPivot (-128, -44)` | Keep `L_Shoulder ∈ [1.55..3.02]`, `R_Shoulder ∈ [-0.85..1.48]`, always key both `L_ElbowA` & `R_ElbowA`; circular `38×38` `V10ShoulderSocketCap` covers pivots |
| **Locomotion / Legs** | `BreathRoot` (index `1`, behind `TorsoPivot`) | `(0, -146..-150)` | Hides `RightLegRig` & `LeftLegRig` when full-silhouette locomotion replaces default legs; standard legs keep `L_Hip/R_Hip ∈ [1.06..2.08]` |

**Hybrid Gouache + Vector Craft Rule (Season 2+):**
- Paint structural 3/4 bodies (hats, boards, barrels, stilts, gloves, safes) as **1920s hand-inked
  gouache WebP cutouts** (`<= 18 KB` each, `<= 340px` max dim, subtle 2px `#F5EEDF` Option A paper rim,
  archival newsprint grain) plus matching `160×160` Wardrobe PartThumbs (`<= 25 KB`).
- Use **native Rive vectors** exclusively for animated gag layers (springs, spinning spokes/dials,
  scissor lattices, flapping birds, flying bills/clippings, water droplets, smoke rings).
- Any prop carrying readable text (`PRESS`, `VOTE FOR ME!`, `PORK`, `YES`/`NO`, `EXTRA!`, `?`) MUST
  either counter-flip under `V10RansomUnmirrorLayer` (bound to `CandidateVM.mirrored`) or mount with
  `mirrored`-aware dual patches so text reads left-to-right on BOTH debate seats.

---

## 4. Material-Protected `SlotTint` Pipeline

1. **Automated Contour Cutouts (`compile_modular_head_v8.py`):** Head domes, ears, and noses use
   Moore-neighbor eroded (`9px`/`7px`) polygon masks with a dual `color (0.66)` + `multiply (0.16)`
   stack so dark custom dyes (Slate, Navy) never erase engraved ink crosshatching or 2px paper rims.
2. **Authored Material-Protected Polygons (`compile_v10_living_marionette.py`, `compile_v10_wave2_collage.py`):**
   Every outfit, hat, hollow-frame glasses, lapel, ascot, hair, and trouser leg defines explicit
   hand-measured polygon islands protecting brass hardware, ivory teeth/lenses, cream shirtfronts,
   satin hatbands, gold bullion, and `PRESS` cards from custom dyes.

---

## 5. Emote, Bidirectional & Reduce-Motion Checklist (Enforced by `verify_rive_assets.py`)

Before publishing `candidate.riv`, every emote and sub-rig must pass ALL checks:
- [ ] **Reachability:** Every `CosmeticCatalog` emote (`dance_*`, `celeb_*`, `react_*`) + `pose_defeated`
  has full-mesh `PoseLayer` transitions (`incoming >= 10`) with smooth `165ms`/`95ms` cross-fades.
- [ ] **Non-Static & Safe Joints:** `duration >= 24f`, bone rotation span `>= 0.08 rad`, `L_Shoulder ∈ [1.50..3.12]`,
  `R_Shoulder ∈ [-0.90..1.65]`, `L_Hip/R_Hip ∈ [0.85..2.25]` with span `<= 1.60` (zero 360° wraps!).
- [ ] **Seamless Loop / Bidirectional:** `loopValue="loop"` has `frame_0 == frame_duration` on every track
  (`0` loop-seam pops), OR uses native `loopValue="pingPong"`. Every sub-rig exposes a `speed="-1"`
  reverse state wired to `reverseTrigger`.
- [ ] **Zero-Drift Reduce Motion:** `0/598,400 px (0.0000%)` pixel diff between `t=0.60s` and `t=2.40s`
  when `reduceMotion=true` & `face/reduceMotion=true` across every pose, emote, prop layer, and sub-rig.
- [ ] **Shipping Bundle Hygiene:** Strictly 8 active shipping artboards (`Candidate`, `LooneyEyesComponent`,
  `CartoonFXComponent`, `BirdcageFX`, `TopHatSteamFX`, `PressCardFX`, `CarnationSquirtFX`, `BullhornFX`),
  zero `*Proto` preview artboards in shipping `candidate.riv`, strictly `< 1.80 MB` soft target
  (`< 5.0 MB` hard cap), `SHIPPING_BYTE_IDENTICAL_OK`, `rive --verify` 0 errors / 0 warnings.

---

## 6. Build, Verify & Publish Commands

```bash
# Shipping compile (strictly 8 artboards, < 1.80 MB)
python3 Assets/RiveSrc/candidate/build_modular_rig.py --paper-mode subtle
rive Assets/RiveSrc/candidate --verify --format=json
rive inspect Assets/RiveSrc/candidate --summary
rive Assets/RiveSrc/candidate --publish=local --format=json
cp Assets/RiveSrc/candidate/build/candidate.riv Packages/GameUI/Sources/GameUI/Resources/candidate.riv

# Full automated production gate (RIV size, 1:1 GameCore parity, emote playback contract, VRAM & WebP budgets)
python3 .claude/scripts/verify_rive_assets.py

# Preview-only compile (includes Wave 2B + Wave 2C *Proto artboards for visual review; NEVER ship!)
python3 Assets/RiveSrc/candidate/build_modular_rig.py --paper-mode subtle --include-wave2-protos
```

# Rive Rig Source & Season 2–6 Modular Sub-Rig Authoring Guide

The app loads **one unified Broadsheet Paper-Marionette composite rig**, `candidate/` (schema v9,
v13.1 Rigid Split-Pin Paper-Cutout Limbs & Torso Plates + v14 Living Shipping Wearables & 8 Party
Boss Combustion Gags + Promoted Wave 2B/2C Modular Sub-Rig Architecture), inside a single
unwatermarked `< 2.50 MiB` soft-target (`< 5.0 MB` hard-cap) binary (`candidate.riv`, ~1.48 MiB,
41 active mounted artboards, `14.94 MB` decoded RGBA VRAM, `0` skinned meshes).

---

## 1. Modular Directory Layout (`Assets/RiveSrc/candidate/`)

```
Assets/RiveSrc/candidate/
├── rig_manifest.json                  # Canonical schema v9 data contract (parts, sockets, emotes, clearance profiles)
├── build_modular_rig.py               # Deterministic top-level compiler (--paper-mode subtle|ransom, --include-wave2-protos, --include-build5-none)
├── apply_broadsheet_finish.py         # Option A tactile archival broadsheet 2px paper rim & grain processor
├── compile_modular_head_v8.py         # 6 head domes, 8 L/R ears, 8 noses/beak, Moore-neighbor SlotTint masks
├── compile_vector_face_v9.py          # Native Rive vector LooneyEyesComponent (5 eye styles) & Terry-Gilliam split-jaw mouths
├── compile_v10_living_marionette.py   # Shipping Wave 1 living wearables, 38x38 shoulder tabs, secondary physics & base masks
├── compile_v10_wave2_collage.py       # Brass split-pin joinery, 12-15fps stepped snap, mirror-safe ransom FX & full masks
├── compile_v10_wave2b_hybrid.py       # Shipping muzzle-depth calibration + Wave 2B hybrid sub-rig artboard builders
├── compile_v12_wave2_promotion.py     # Real-slot promotion (white_gloves + 14 Wave 2B/2C slots + 4 new 15-bone emotes; default on)
├── compile_v12_living_boss_wearables.py # Living vector motion on 12 wearables (clockwork_antlers, opera_crown, aviator_goggles, brass_monocle_fob, gilded_gavel, filibuster_laurel, powdered_wig, satin_scarf, velvet_bow, gilded_fez, brass_key, straw_boater; 0 extra artboards)
├── compile_v12_body_builds.py         # Shipping parametric puppet body builds (`bodyBuild`: classic | stout | lanky; 0 extra sprites, floor-pinned)
├── compile_v13_splitpin_limbs.py      # Rigid split-pin paper-cutout limbs (42 segments + brass Shoulder/Elbow/Wrist/Hip/Knee brads, ElbowB/KneeB consolidation, 0 meshes/skins/weights)
├── compile_v14_living_wearables.py    # 11 bidirectional vector sub-rigs + V14LivingWearablesLayer (bowler pop, cloche fringe, fascinator/opera plumes, giant bow, laurel win shimmer, wig chalk puff, round_shades/cat_eye lens glint & shocked peek, sash tassel, rosette ribbons, crescent moon pendulum)
├── compile_v14_torso_pins.py          # v13.1 articulated brass-pinned torso plates, waist-pelvis seam bridge, hinged coat-tail/cape flare wings & lapel flap articulation
├── compile_v14_boss_gags.py           # 8 disjoint Ballyhoo Party Boss signature combustion gag sub-rigs (zero wire changes, 0 extra sprites, 0.0000% RM)
├── compile_v14_season2_preview.py     # Preview-only Season 2 heads & 3 bidirectional emotes (strictly gated behind `--include-season2-concepts`, default False — NEVER ships in candidate.riv)
├── slice_splitpin_limbs.py            # Offline slicer generating `assets/limbs/*.webp` + `limbs_manifest.json` from monolithic arm/leg plates
├── render_part_thumbs.py              # Live-Metal Wardrobe PartThumbs generator for hybrid/composite wearables (<= 25 KB PNG)
├── subrigs/                           # Plug-and-play Modular Sub-Rig Component Architecture (by slot family)
│   ├── __init__.py
│   ├── contract.py                    # Standard Part-FX ViewModel Contract, Option A primitives & bidirectional SM builder
│   ├── hat_fx.py                      # Hat & overhead sub-rigs (CuckooStovepipeProto, MarionetteCrossbarProto)
│   ├── outfit_fx.py                   # Outfit & arm-prop sub-rigs (AccordionBoxingArmProto, BankVaultChestProto)
│   └── locomotion_fx.py               # Leg/locomotion silhouette-breakers (PennyFarthingProto, PogoSpringProto, CircusStiltsProto)
├── assets/                            # 138 deduplicated Option A WebP sprites (14.94 MB VRAM) including `wave2b/` & `limbs/` (42 rigid limb segments)
├── scene.rml                          # Compiled deterministic shipping RML (41 active mounted artboards, 0 skinned meshes)
└── rive.yaml                          # Artboard & Studio workspace metadata

Assets/RiveSrc/season2_previews/       # Preview-gated Season 2 unhinged head cutouts (OUTSIDE candidate/assets — never bundled in candidate.riv)
Assets/RiveSrc/stage_previews/         # Preview-staged Season 2 modular paper-theater flats (Stages 4–7 <= 850 KB/stage), podiums (<= 60 KB) & WCAG AAA manifest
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
| **Hat / Overhead** | `HatSolo` parent (`HatPivot` + `HatPopOffset` + `HatHairFitOffset` + `HatBrimOffset`) | `(-2, -18..-24)` | Drawn in front of `HeadPivot`; lifts via `HatBrimClearanceLayer` & 4-state `HairHatFitLayer` (`HatHairFitOffset` + `HairFrontHatTuckOffset`); overhead rigs (e.g. `MarionetteCrossbar`) mount on `BreathRoot` `(0, -602)` |
| **Eyewear** | `GlassesSolo` parent (`GlassesPopOffset` + `GlassesSpeciesOffset`, in front of `HairFrontSpeciesOffset`) | `glasses == face` per dome | Drawn in front of `LooneyEyesComponent` & bangs; canonical pupil/eye-bridge origin across all 6 domes; shifted by `EyewearClearanceLayer` (`smug` peek-over, `shocked`/`deadlock` forehead perch) |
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
  counter-flip cleanly under `V10RansomUnmirrorLayer` (bound to `CandidateVM.mirrored`) so text reads
  left-to-right on BOTH debate seats (enforced automatically by `verify_rive_assets.py`'s geometry gate).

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
- [ ] **Shipping Bundle Hygiene:** Strictly 41 active mounted shipping artboards (`Candidate`,
  `LooneyEyesComponent`, `CartoonFXComponent`, 5 Wave 1 FX, 14 promoted Wave 2B/2C sub-rigs,
  11 v14 living wearable sub-rigs, and 8 Ballyhoo Boss combustion gag sub-rigs), zero orphaned
  sprites (`assets/` 1:1 with `ImageAsset`s), `0` legacy skinned limb meshes, strictly `< 2.50 MiB`
  soft target (`< 5.0 MB` hard cap), `< 16 MB` decoded RGBA VRAM, `SHIPPING_BYTE_IDENTICAL_OK`,
  `rive --verify` 0 errors / 0 warnings.

---

## 6. Build, Verify & Publish Commands

```bash
# Shipping compile (41 mounted artboards, 42 rigid split-pin limb segments + v13.1 torso plates + Build 5 body/ears/nose="none", ~1.44 MiB)
python3 Assets/RiveSrc/candidate/build_modular_rig.py --paper-mode subtle
# (Pass --no-build5-none only when bisecting against legacy Build 4 GameCore parity.)
rive Assets/RiveSrc/candidate --verify --format=json
rive inspect Assets/RiveSrc/candidate --summary
rive Assets/RiveSrc/candidate --publish=local --format=json
cp Assets/RiveSrc/candidate/build/candidate.riv Packages/GameUI/Sources/GameUI/Resources/candidate.riv

# Full automated production gate (RIV size, 1:1 GameCore parity, emote playback, SM, 5 Metal round-trips, geometry/headroom & VRAM/WebP budgets)
python3 .claude/scripts/verify_rive_assets.py

# Live-Metal Wardrobe PartThumbs regeneration (for hybrid sub-rigs & composite powdered_wig)
python3 Assets/RiveSrc/candidate/render_part_thumbs.py --items flip_flop_pinwheel,hypno_specs,powdered_wig

# Quick cross-slot & dual-seat visual contact-sheet audit (~31 frames, ~12s)
python3 .claude/scripts/render_rig_audit.py --mode quick --out-dir /tmp/rig_audit_quick
```

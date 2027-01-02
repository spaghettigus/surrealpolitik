# Rive Rig Source (`Assets/RiveSrc/`)

The app loads **one unified Broadsheet Paper-Marionette composite rig**, `candidate/` (schema v9), inside a single unwatermarked binary (`Packages/GameUI/Sources/GameUI/Resources/candidate.riv`, `1.44 MiB` / `1,514,247 bytes` against a `< 5.0 MB` hard cap, `41` active mounted artboards, `13.63 MiB` / `14.29 MB` decoded RGBA VRAM, `42` rigid split-pin limb segments, and `0` skinned meshes).

## 1. Directory Layout (`Assets/RiveSrc/candidate/`)

```
Assets/RiveSrc/candidate/
├── rig_manifest.json                  # Canonical schema v9 data contract (parts, sockets, emotes, clearance profiles)
├── build_modular_rig.py               # Deterministic top-level compiler (--paper-mode subtle|ransom, --no-build5-none)
├── apply_broadsheet_finish.py         # Archival broadsheet 2px paper rim and grain processor
├── compile_modular_head_v8.py         # 6 head domes, 9 ears (incl. none), 10 noses/beak (incl. none), Moore-neighbor SlotTint masks
├── compile_vector_face_v9.py          # Native Rive vector LooneyEyesComponent (5 eye styles) and split-jaw mouths
├── compile_v10_living_marionette.py   # Animated base wearables, shoulder caps, secondary physics, and base tint masks
├── compile_v10_wave2_collage.py       # Brass split-pin joinery, stepped snap curves, mirror-safe FX, and full tint masks
├── compile_v10_wave2b_hybrid.py       # Muzzle-depth calibration and hybrid gouache+vector sub-rig artboard builders
├── compile_v12_wave2_promotion.py     # Real-slot wearable promotion, dual-seat typography unmirroring, and 15-bone emotes
├── compile_v12_living_boss_wearables.py # Vector motion across 12 wearables (0 extra artboards)
├── compile_v12_body_builds.py         # Parametric puppet body builds (`bodyBuild`: classic | stout | lanky; floor-pinned)
├── compile_v13_splitpin_limbs.py      # 42 rigid split-pin paper-cutout limb segments and brass joint brads (0 skinned meshes)
├── compile_v14_living_wearables.py    # 11 bidirectional vector wearable sub-rigs (glints, puffs, tassels, plumes)
├── compile_v14_torso_pins.py          # Articulated brass-pinned torso plates, waist seam bridge, and coat-tail flare
├── compile_v14_boss_gags.py           # 8 Party Boss signature combustion gag sub-rigs (0 extra sprites, 0.0000% RM)
├── compile_v14_season2_preview.py     # Preview-only future concepts (strictly gated behind `--include-season2-concepts`, default False)
├── slice_splitpin_limbs.py            # Offline slicer generating `assets/limbs/*.webp` and `limbs_manifest.json`
├── render_part_thumbs.py              # Live-Metal Wardrobe PartThumbs generator for hybrid/composite wearables (<= 25 KB PNG)
├── subrigs/                           # Modular sub-rig component builders by slot family
│   ├── __init__.py
│   ├── contract.py                    # Shared Part-FX ViewModel contract and bidirectional state-machine helper
│   ├── hat_fx.py                      # Hat and overhead sub-rigs
│   ├── outfit_fx.py                   # Outfit and arm-prop sub-rigs
│   └── locomotion_fx.py               # Novelty leg/locomotion sub-rigs
├── assets/                            # 138 deduplicated WebP sprites (`13.63 MiB` decoded RGBA VRAM)
├── scene.rml                          # Compiled deterministic shipping RML (41 active mounted artboards)
└── rive.yaml                          # Artboard and workspace metadata

Assets/RiveSrc/season2_previews/       # Preview-only head cutouts (outside candidate/assets; never bundled in candidate.riv)
Assets/RiveSrc/stage_previews/         # Preview-staged future theater flats and WCAG AAA manifest
```

## 2. Shared Part-FX ViewModel Contract (`LooneyFaceVM`)

Every nested component sub-rig (`isComponent="true"`, mounted via `<NestedArtboard dataBindPathIds="{cand_vm_id}-{face_prop_id}">`) binds to one unified contract on `LooneyFaceVM` enforced by `subrigs/contract.py`:

| Property | Type | Purpose |
|---|---|---|
| `pose` | `Enum (PoseState)` | Current `CandidatePose` (`idle`, `speaking`, `smug`, `shocked`, `victorious`, `defeated`, `deadlock`, `dancing`) |
| `reduceMotion` | `Boolean` | Instant `0ms` snap from `AnyState` to static 1-frame `*_rm_*` key-pose (`0.0000%` drift) |
| `mirrored` | `Boolean` | Left/right debate seat facing flag for asymmetric props and typography unmirroring |
| `playTrigger` | `Trigger` | Forward play / wind-up trigger (`speed="1"`, `loop` or `pingPong`) |
| `reverseTrigger` | `Trigger` | Bidirectional rewind / recoil trigger (native Rive `AnimationState speed="-1"`) |
| `primaryTint` | `Color` | Active slot primary custom ink tint (`0xAARRGGBB`) |
| `shadeTint` | `Color` | Active slot secondary/shading custom ink tint (`0xAARRGGBB`) |
| `shout`, `winFlourish`, `loseWince`, `flipFlopWince`, `convictionClash`, `authenticMirror`, `pollSweepWin` | `Trigger` | Debate and RuleSet v6 one-shot reaction bursts |

Use `subrigs.contract.wire_bidirectional_fx_sm(...)` for every new sub-rig so `Entry -> idle`, `AnyState -> rm_static (0ms)`, `playTrigger -> active (speed=1)`, and `reverseTrigger -> reverse (speed=-1)` stay uniform.

## 3. Anatomical Sockets and 3/4 Plane Rules

All sprites on `Candidate` (`680x880`, origin `BodyRoot=(340, 796.2)`) share a 3/4 stage plane (authored facing left; `mirrored=true` flips `BodyRoot.scaleX = -1` for Wardrobe and the left debate seat):

| Slot Family | Host Parent Node | Local Anchor `(x, y)` | Z-Order and Clearance Rules |
|---|---|---|---|
| **Hat / Overhead** | `HatSolo` (`HatPivot` + `HatPopOffset` + `HatHairFitOffset` + `HatBrimOffset`) | `(-2, -18..-24)` | In front of `HeadPivot`; lifts via `HatBrimClearanceLayer` and 4-state `HairHatFitLayer`; overhead rigs mount on `BreathRoot` `(0, -602)` |
| **Eyewear** | `GlassesSolo` (`GlassesPopOffset` + `GlassesSpeciesOffset`, in front of `HairFrontSpeciesOffset`) | `glasses == face` per dome | In front of `LooneyEyesComponent` and bangs; canonical eye-bridge origin across all 6 domes; shifted by `EyewearClearanceLayer` |
| **Nose / Beak** | `NoseSpeciesOffset` (under `HeadPivot`) | `(-34, +6)` | Depth-calibrated against `MouthPivot` via `V10MuzzleDepthLayer`; `full_beak` hides standalone `MouthSolo` |
| **Lapel** | `LapelSolo` (under `TorsoPivot`) | `(+2, +2)` | In front of `OutfitFrontSolo`; clear of `NeckFrontSolo` |
| **Outfit / Torso** | `TorsoPivot` (before `OutfitFrontSolo`) | `(-2..-4, -10..-14)` | Behind `RightArmOutfitOffset`, in front of `TorsoTailsBackPivot` |
| **Arm Props** | `R_Wrist` or `TorsoPivot` shoulder socket | `R_Wrist (20..24, 0)` / `TorsoPivot (-128, -44)` | Keep `L_Shoulder in [1.55..3.02]`, `R_Shoulder in [-0.85..1.48]`, key both `L_ElbowA` and `R_ElbowA`; circular `38x38` socket caps cover pivots |
| **Locomotion / Legs** | `BreathRoot` (behind `TorsoPivot`) | `(0, -146..-150)` | Hides `RightLegRig` and `LeftLegRig` when novelty locomotion replaces default legs; standard legs keep `L_Hip/R_Hip in [1.06..2.08]` |

**Hybrid Gouache + Vector Rule:**
- Paint structural 3/4 bodies as hand-inked gouache WebP cutouts (`<= 18 KB` each, `<= 340px` max dim, 2px `#F5EEDF` paper rim) plus matching `120x120` Wardrobe PartThumbs (`<= 25 KB`).
- Reserve native Rive vectors for animated gag overlays (springs, spinning spokes/dials, scissor lattices, birds, flying bills, water droplets, smoke rings).
- Any prop carrying readable text (`PRESS`, `VOTE FOR ME!`, `PORK`, `YES`/`NO`, `EXTRA!`, `?`) must counter-flip under `V10RansomUnmirrorLayer` (bound to `CandidateVM.mirrored`) so text reads left-to-right on both seats.

## 4. Material-Protected `SlotTint` Pipeline

1. **Contour Cutouts (`compile_modular_head_v8.py`):** Head domes, ears, and noses use Moore-neighbor eroded (`9px`/`7px`) polygon masks with a dual `color (0.66)` + `multiply (0.16)` stack so dark custom inks preserve engraved crosshatching and 2px paper rims.
2. **Authored Material Masks (`compile_v10_living_marionette.py`, `compile_v10_wave2_collage.py`):** Outfits, hats, hollow-frame glasses, lapels, neckwear, hair, and trousers define polygon islands protecting brass hardware, ivory lenses/shirtfronts, satin hatbands, and `PRESS` cards from custom dyes.

## 5. Build, Verify, and Publish Commands

```bash
# Deterministic shipping compile (41 mounted artboards, 13 slots / 100 items, 0 skinned meshes, ~1.44 MiB)
python3 Assets/RiveSrc/candidate/build_modular_rig.py --paper-mode subtle
rive Assets/RiveSrc/candidate --verify --format=json
rive inspect Assets/RiveSrc/candidate --summary
rive Assets/RiveSrc/candidate --publish=local --format=json
cp Assets/RiveSrc/candidate/build/candidate.riv Packages/GameUI/Sources/GameUI/Resources/candidate.riv

# Live-Metal Wardrobe PartThumbs regeneration (for hybrid sub-rigs and composite powdered_wig)
python3 Assets/RiveSrc/candidate/render_part_thumbs.py --items flip_flop_pinwheel,hypno_specs,powdered_wig
```

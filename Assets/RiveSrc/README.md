# Rive rig source

The app loads **one unified modular composite rig**, `candidate/`, which combines all four base
species (`boar`, `vulture`, `octopus`, `elephant`) split into nine independent mix-and-match slots,
Pass #1 hand-inked specialty items, and a reusable Looney Tunes cartoon face & FX engine inside a
single `< 5 MB` file (`candidate.riv`, ~1.42 MB):

- `candidate/rig_manifest.json` (schema v4) is the declarative single source of truth declaring
  artboard metrics, reusable component schemas (`LooneyFaceVM`, `LooneyEyesComponent`,
  `CartoonFXComponent`), all 9 wearable slot contracts, all 3 emote slots, per-species facial &
  front-of-hat FX socket offsets + eyelid colors, upgraded sprite placements, extra wearables
  (`surreal_birdcage`, `jazz_cloche`, `brass_monocle_fob`), and extra 15-bone emotes
  (`victorious_cakewalk`, `vaudeville_cane_bow`, `steam_kettle`, `cape_flourish_waltz`). Adding a
  Season 2+ species requires only one manifest block.
- `candidate/build_modular_rig.py` is an idempotent compiler that reads `rig_manifest.json` and
  assembles the modular Rive Component Artboards (`isComponent="true"`, `NestedArtboard` bound to
  nested `CandidateVM.face`):
  - `LooneyEyesComponent`: squash-and-stretch blink anticipation (`scaleX` + `scaleY`), asymmetric
    raised brow + smug half-lids with live gaze tracking (`smug`), 2-beat double-take bulging eye
    pop (`shocked`/`loseWince`), furrowed V-brow boiling glare (`deadlock`), 360-degree spinning
    star pupils + cheek crescents (`victorious`/`winFlourish`), and droopy sad eyebrows + tear over
    dizzy spirals (`defeated`).
  - `CartoonFXComponent`: front-of-hat `FXSpeciesOffset` comic FX (`fx_speaking`, `fx_shout`,
    `fx_smug`, `fx_shock`, `fx_anger` twin teakettle steam clouds, `fx_dizzy` orbiting 3-star halo,
    `fx_spark` crown confetti).
  - Expressive 4-shape syllable lip-flap cycle (`pose_speaking`) phase-locked with jaw-stretch
    (`looney_head_speaking`), laughing cackle (`pose_victorious`), clenched grimace
    (`pose_deadlock`), podium slump (`pose_defeated`), volume-preserving squash-and-stretch
    (`LooneyHeadLayer`), secondary follow-through on hats (`HatPopOffset`), shocked pop-up glasses
    (`GlassesPopOffset`), neckwear (`NeckLooneySway`), and coattails/capes (`TorsoTailsBackPivot`),
    hand-inked vector vaudeville cane prop (`VaudevilleCaneProp` / `VaudevilleCaneLayer`), plus
    smooth 165ms/95ms `PoseLayer` cross-fade transitions across all 14 customizable emotes.
- `candidate/scene.rml` holds the full compiled RML (3 artboards: `Candidate` host + reusable
  `LooneyEyesComponent` + reusable `CartoonFXComponent`, 17 disjoint state machine layers, shared
  5-bone limb chains, per-slot custom color tinting, and 14 customizable emotes).
- `candidate/assets/` holds the 88 deduplicated hand-inked WebP sprites.
- `candidate/rive.yaml` names the artboard and Studio workspace file binding.

The app does not read `Assets/RiveSrc/` directly. It loads `candidate.riv` checked into
`Packages/GameUI/Sources/GameUI/Resources/candidate.riv`. After editing `rig_manifest.json` or
`build_modular_rig.py`, compile, verify, and publish locally:

```bash
python3 Assets/RiveSrc/candidate/build_modular_rig.py
rive Assets/RiveSrc/candidate --verify --format=json
rive inspect Assets/RiveSrc/candidate --summary
rive Assets/RiveSrc/candidate --publish=local --format=json
```

Copy `candidate/build/candidate.riv` (gitignored) to
`Packages/GameUI/Sources/GameUI/Resources/candidate.riv` and keep `rig_manifest.json` in lockstep
with `GameCore.CandidateLook` and `Packages/GameUI/Sources/GameUI/Avatar/RiveRigSchema.swift`.

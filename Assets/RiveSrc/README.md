# Rive rig source

The app loads **one unified modular composite rig**, `candidate/` (schema v8), which combines
**6 shared base head domes** (`boar` [Boar & Bear], `vulture`, `octopus`, `elephant`, `human`,
`equine` [Donkey & Horse]), **8 animated L/R ear pairs**, **5 revamped hand-inked 1920s editorial
eye styles**, **8 independent noses / trunks + hinged open/closed Full Vulture Beak**, **6
standalone mouths + open shouting speech cycle**, 9 body/wearable slots, dual Base + Shading ink
tinting, Pass #1 hand-inked items, alive-on-stage idle micro-life, and a reusable Looney Tunes
cartoon face & FX engine inside a single `< 5 MB` file (`candidate.riv`, ~1.63 MB):

- `candidate/rig_manifest.json` (schema v8) + `candidate/compile_modular_head_v8.py` declare the
  artboard metrics, reusable component schemas (`LooneyFaceVM` with `eyeStyle`, `LooneyEyesComponent`,
  `CartoonFXComponent`), all 13 wearable slot contracts, all 3 emote slots, per-dome facial/ear/
  nose/mouth/hat/glasses/hair/FX socket offsets + eyelid colors, upgraded sprite placements, extra
  wearables (`surreal_birdcage`, `jazz_cloche`, `brass_monocle_fob`, `press_fedora`,
  `filibuster_laurel`, `presidential_sash`, `clockwork_antlers`, `gramophone_horn`), extra 15-bone
  emotes (`victorious_cakewalk`, `vaudeville_cane_bow`, `inaugural_salute`, `steam_kettle`,
  `cape_flourish_waltz`), and semantic conditional clearance profiles (`eyewearProfile`, `hatProfile`,
  `hairProfile`, `noseProfile`). Adding a Season 2+ dome, ear, nose, mouth, or wearable requires
  only manifest/module data — zero combinatorial state explosion.
- `candidate/build_modular_rig.py` is an idempotent compiler (calling `compile_modular_head_v8.py`)
  that assembles the modular Rive Component Artboards (`isComponent="true"`, `NestedArtboard` bound
  to nested `CandidateVM.face`):
  - `LooneyEyesComponent`: houses all 5 hand-inked 1920s editorial eye styles (`fleischer_pie`,
    `vanity_heavy`, `tammany_schemer`, `vaudeville_starlet`, `unhinged_dada`) driven by
    `LooneyFaceVM.eyeStyle` with live gaze tracking, squash-and-stretch blink anticipation, smug
    tilt, shocked double-take pop, deadlock glare, victorious spinning golden stars, and defeated
    teardrop.
  - `MouthSpeechLayer`, `MouthClearanceLayer`, `BeakSpeechLayer`, and `EarLifeLayer`: animate
    standalone mouths (4-beat open shouting speech cycle & jaw bounce beneath locked independent
    noses), automatically hide standalone mouths when a `full_beak` (`vulture_beak`) is equipped
    while hinging its open/closed lower beak, and give all 8 L/R ear pairs behind-skull idle
    twitches, victorious perk-ups, and defeated droops without ever breaking hat brims.
  - `CartoonFXComponent`: front-of-hat `FXSpeciesOffset` comic FX (`fx_speaking`, `fx_shout`,
    `fx_smug`, `fx_shock`, `fx_anger` twin teakettle steam clouds, `fx_dizzy` orbiting 3-star halo,
    `fx_spark` crown confetti).
  - `SpeciesIdleLayer`: disjoint alive-on-stage idle micro-life active strictly when
    `pose == idle && reduceMotion == false` (Boar breathing weight shift & claw fidget, Vulture
    inquisitive head-cock & wing-feather ruffle, Octopus 4-bone progressive S-curve tentacle
    undulation, Elephant regal sway & trunk bob), cleanly halted via an empty neutral state on
    non-idle poses or Reduce Motion.
  - Profile-driven composable conditional clearance layers (`EyewearClearanceLayer`,
    `HatBrimClearanceLayer`, `HairHatFitLayer`, `FXHatClearanceLayer`): opaque shades slide down
    on `smug` for peek-over side-eye, push up onto the forehead on `victorious`/`deadlock` to
    reveal star pupils and V-brows, and hang crooked on `defeated`; low-brim hats tilt back on
    expressive brow poses; hats lift cleanly atop voluminous hair (`powdered_wig`); and comic FX
    lift above tall crowns (`surreal_birdcage`, `top_hat`, `opera_crown`).
  - Expressive 4-shape syllable lip-flap cycle (`pose_speaking`) phase-locked with jaw-stretch
    (`looney_head_speaking`), laughing cackle (`pose_victorious`), clenched grimace
    (`pose_deadlock`), podium slump (`pose_defeated`), volume-preserving squash-and-stretch
    (`LooneyHeadLayer`), secondary follow-through on hats (`HatPopOffset`), shocked pop-up glasses
    (`GlassesPopOffset`), neckwear (`NeckLooneySway`), and coattails/capes (`TorsoTailsBackPivot`),
    hand-inked vector props (`VaudevilleCaneProp` / `VaudevilleCaneLayer`, `CampaignGavelProp` /
    `CampaignGavelLayer`), plus smooth 165ms/95ms `PoseLayer` cross-fade transitions across all 15
    customizable emotes.
- `candidate/scene.rml` holds the full compiled RML (3 artboards: `Candidate` host + reusable
  `LooneyEyesComponent` + reusable `CartoonFXComponent`, 23 disjoint state machine layers, shared
  5-bone limb chains, per-slot custom color tinting, and 15 customizable emotes).
- `candidate/assets/` holds the 91 deduplicated hand-inked WebP sprites.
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

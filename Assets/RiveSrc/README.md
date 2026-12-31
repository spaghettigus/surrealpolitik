# Rive rig source

The app loads **one unified Broadsheet Paper-Marionette composite rig**, `candidate/` (schema v9),
combining **6 engraved 1920s base head domes** (`boar` [Boar & Bear], `vulture`, `octopus`,
`elephant`, `human`, `equine` [Donkey & Horse]), **8 animated L/R ear pairs**, **5 100% native Rive
vector fine-etched eye styles** with clipped sclera & archival paper grain, **8 independent noses /
trunks + hinged crosshatched Full Vulture Beak**, **6 clipped Terry-Gilliam split-jaw vector
mouths**, 9 body/wearable slots, eroded Moore-neighbor concave dual Base + Shading ink tinting,
unified tactile broadsheet newsprint finish (`Option A / subtle`), live `<TransformConstraint>`
antique brass split-pin joint hardware, Pass #1 items, alive-on-stage idle micro-life, and a
reusable Looney Tunes cartoon face & FX engine inside a single `< 5 MB` file (`candidate.riv`,
~1.58 MB):

- `candidate/rig_manifest.json` (schema v9), `candidate/apply_broadsheet_finish.py`,
  `candidate/compile_modular_head_v8.py`, and `candidate/compile_vector_face_v9.py` declare and
  compile the artboard metrics, tactile archival paper-cutout pipeline (`--profile subtle|ransom`),
  reusable component schemas (`LooneyFaceVM` with `eyeStyle`, `LooneyEyesComponent`,
  `CartoonFXComponent`), all 13 wearable slot contracts, all 3 emote slots, per-dome facial/ear/
  nose/mouth/hat/glasses/hair/FX socket offsets + eyelid colors, upgraded sprite placements, extra
  wearables (`surreal_birdcage`, `jazz_cloche`, `brass_monocle_fob`, `press_fedora`,
  `filibuster_laurel`, `presidential_sash`, `clockwork_antlers`, `gramophone_horn`), extra 15-bone
  emotes (`victorious_cakewalk`, `vaudeville_cane_bow`, `inaugural_salute`, `steam_kettle`,
  `cape_flourish_waltz`), and semantic conditional clearance profiles (`eyewearProfile`, `hatProfile`,
  `hairProfile`, `noseProfile`). Adding a Season 2+ dome, ear, nose, mouth, or wearable requires
  only manifest/module data — zero combinatorial state explosion.
- `candidate/build_modular_rig.py` is an idempotent compiler (supporting `--paper-mode subtle|ransom`,
  calling `compile_modular_head_v8.py` and `compile_vector_face_v9.py`) that assembles the modular
  Rive Component Artboards (`isComponent="true"`, `NestedArtboard` bound to nested `CandidateVM.face`):
  - `LooneyEyesComponent`: 100% native Rive vector EyeRig housing all 5 fine-etched (`1.6–2.1px`)
    1920s eye styles (`fleischer_pie`, `vanity_heavy`, `tammany_schemer`, `vaudeville_starlet`,
    `unhinged_dada`) with clipped `v9_paper_grain.webp` newsprint texture, true `<ClippingShape>`
    sclera masks, live `gazeX`/`gazeY` pupils, squash-and-stretch blink lids, multi-stroke editorial
    brows, smug half-lids, shocked pinprick double-take, deadlock rage glare, victorious spinning
    golden stars, defeated rolling teardrop, and 120 BPM dancing cheeky wink.
  - `MouthSpeechLayer`, `MouthClearanceLayer`, `BeakSpeechLayer`, `EarLifeLayer`, and
    `NoseLifeLayer`: drive clipped Terry-Gilliam split-jaw vector mouths (top-anchored bounded
    throat cavities with zero leak + hinged crosshatched paper chin-flaps pivoting around antique
    brass cheek brads + rising 1920s cutout cigar smoke puffs), automatically hide standalone mouths
    when a `full_beak` (`vulture_beak`) is equipped while pivoting its paper-grained crosshatched
    lower mandible around a brass beak-hinge brad, drive 7-state reaction ears across all 8 L/R ear
    pairs (`still`, `idle`, `shock` perk, `pinback` deadlock fury, `perk` victorious, `droop`
    defeated, `dance` 120 BPM flip-flop bounce), and animate independent nose flourishes
    (`elephant_trunk` curl/lift, `gramophone_horn` rattle, snout sniff twitch).
  - Live Antique Brass Split-Pin Hardware & Rigid Pin-Pivot Motion: 4 antique burnished-bronze
    split-pin brads with recessed dark-ink washer rings mounted cleanly onto arm pivots
    (`R/L_Shoulder`, `R/L_ElbowA`) via `<TransformConstraint targetId="..." strength="1.0"/>`
    (keeping dark pinstripe trousers, wrists, and throat crisp with zero stray dots) plus layered
    paper-joint cast shadows and snappy cardboard stop-motion rotational easings (`0.10, 0, 0.20, 1`).
  - `OutfitHarmonizeLayer`: cloned bone-skinned sleeve & piston-trouser tint shapes driven by
    `KeyFrameColor` across all 4 outfits (`morning_coat`, `opera_tux`, `velvet_cape`, `brass_vest`)
    so cross-species arms and trouser legs automatically match jacket fabric while custom user
    `outfitTint` / `legsTint` overrides sit cleanly on top.
  - Dark-Tint Crosshatch Preservation: softer `color` (`0.66`) + `multiply` (`0.16`) blend stack
    with deeper `9px`/`7px` contour erosion so Slate/Navy dark hues preserve engraved crosshatching
    and 2px archival cream paper rims separating skull, ears, and nose.
  - `CartoonFXComponent`: front-of-hat `FXSpeciesOffset` 1920s broadsheet cutout comic FX
    (`fx_speaking`, `fx_shout`, `fx_smug`, `fx_shock`, `fx_anger` crosshatched newsprint steam
    clouds & woodcut vein scrap, `fx_dizzy` crosshatched orbiting 3-star halo, `fx_spark` broadsheet
    confetti crown), plus disjoint `V6FXOverlayLayer` signature reactions (`fx_flip_flop` `"!?"`
    scandal headline scrap, `fx_conviction_clash` crossed collision starburst, `fx_authentic_mirror`
    flanking emerald-and-gold woodcut `+1%` vaudeville ribbon, and `fx_poll_sweep` election
    ticker-tape sunburst wings) and static Reduce-Motion cutout FX icons (`fx_rm_*`) with 2px
    Option A paper rims and cast shadows.
  - RuleSet v6 Signature Reactions (`V6SignatureReactionLayer`, `V6HeadAccReactionLayer`,
    `V6EyeReactionLayer`, `V6FXOverlayLayer`, `CampaignGavelLayer.gavel_clash_slam`,
    `AuthenticMirrorLayer`, `ExtraGazetteLayer`): backward-compatible `flipFlopWince` (two-beat
    whiplash double-take + `"!?"` scrap), `convictionClash` (antique brass gavel slam + furrowed
    crimson V-brow glare + crossed collision starburst), `authenticMirror` (1920s antique brass
    hand-mirror prop + proud chin-lift + twinkling star gleam + woodcut `+1%` cutout ribbon), and
    `pollSweepWin` (folded 1920s `"EXTRA!"` front-page broadsheet hoist + vaudeville mid-air
    star-kick leap + spinning jackpot stars + ticker-tape confetti) mounted on disjoint after-layers
    so one-shot reactions play uninterrupted over any sustained pose.
  - Zero-Drift `accessibilityReduceMotion` (`ReduceMotionPoseLayer` + static 1-frame `*_rm_*`
    states across `EyeModeLayer`, `MouthSpeechLayer`, `BeakSpeechLayer`, `EarLifeLayer`,
    `LooneyAccessoryLayer`, `EyewearClearanceLayer`, `FXLayer`): 0ms instant transitions snap onto
    crisp expressive static cutout key-poses with 0.00% pixel drift and zero mid-transition freezes.
  - `SpeciesIdleLayer`: disjoint alive-on-stage idle micro-life active strictly when
    `pose == idle && reduceMotion == false` across all 6 head domes (Boar breathing weight shift &
    claw fidget, Vulture inquisitive head-cock & wing-feather ruffle, Octopus 4-bone progressive
    S-curve tentacle undulation, Elephant regal sway & trunk bob, Human pompous chin-lift & lapel
    pat, Equine spirited head-toss snort), cleanly halted via an empty neutral state on non-idle
    poses or Reduce Motion.
  - Profile-driven composable conditional clearance layers (`EyewearClearanceLayer`,
    `HatBrimClearanceLayer`, `HairHatFitLayer`, `FXHatClearanceLayer`): opaque shades slide down
    on `smug` for peek-over side-eye, push up onto the forehead on `victorious`/`deadlock` to
    reveal star pupils and V-brows, and hang crooked on `defeated`; shocked eyewear & hats leap
    cleanly above bulging eyes and eyebrows; low-brim hats tilt back on expressive brow poses; hats
    lift cleanly atop voluminous hair (`powdered_wig`); and comic FX lift above tall crowns
    (`surreal_birdcage`, `top_hat`, `opera_crown`).
  - Volume-preserving squash-and-stretch (`LooneyHeadLayer`), secondary follow-through on hats
    (`HatPopOffset`), shocked pop-up glasses (`GlassesPopOffset`), neckwear (`NeckLooneySway`), and
    coattails/capes (`TorsoTailsBackPivot`), hand-inked vector props (`VaudevilleCaneProp` /
    `VaudevilleCaneLayer`, `CampaignGavelProp` / `CampaignGavelLayer`), plus smooth 165ms/95ms
    `PoseLayer` cross-fade transitions across all 15 customizable emotes.
- `candidate/scene.rml` holds the full compiled RML (8 artboards: `Candidate` host + reusable
  `LooneyEyesComponent` + `CartoonFXComponent` + 5 v10 Wave 1 ViewModel-bound nested wearable
  sub-rigs: `BirdcageFX`, `TopHatSteamFX`, `PressCardFX`, `CarnationSquirtFX`, and `BullhornFX`,
  plus upgraded hollow O-smoke rings on `cigar_smirk`, circular harmonized shoulder-socket overlap
  tabs, subtle `TorsoPivot` breathing & `V10SecondaryPhysicsLayer` lagged coat-tail/plume/sash
  follow-through, authored polygon material-protected `SlotTint` cutouts on all 4 outfits and
  `press_fedora`, 38 disjoint state machine layers, shared 5-bone limb chains, waist-up theatrical
  debate poses, zero-drift Reduce Motion key-poses, 4 RuleSet v6 signature reactions, and 15
  customizable emotes; `candidate.riv` ~1.62 MB).
- `candidate/compile_v10_living_marionette.py` builds the v10 Wave 1 nested wearable sub-rigs,
  circular shoulder-socket tabs, secondary physics layer, and authored polygon material-protected
  tint masks (all 100% idempotent and `0.0000%` Reduce Motion verified).
- `candidate/assets/` holds the 94 deduplicated Option A broadsheet-finished WebP sprites (including
  `v9_paper_grain.webp`).
- `candidate/rive.yaml` names the artboard and Studio workspace file binding.

The app does not read `Assets/RiveSrc/` directly. It loads `candidate.riv` checked into
`Packages/GameUI/Sources/GameUI/Resources/candidate.riv`. After editing `rig_manifest.json` or
the v9 rig compilers, compile, verify, and publish locally:

```bash
python3 Assets/RiveSrc/candidate/build_modular_rig.py --paper-mode subtle
rive Assets/RiveSrc/candidate --verify --format=json
rive inspect Assets/RiveSrc/candidate --summary
rive Assets/RiveSrc/candidate --publish=local --format=json
```

Copy `candidate/build/candidate.riv` (gitignored) to
`Packages/GameUI/Sources/GameUI/Resources/candidate.riv` and keep `rig_manifest.json` in lockstep
with `GameCore.CandidateLook` and `Packages/GameUI/Sources/GameUI/Avatar/RiveRigSchema.swift`.

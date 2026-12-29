# Rive rig source

The app loads **one unified composite rig**, `candidate/`, which combines all four base species
(`boar`, `vulture`, `octopus`, `elephant`) split into nine independent mix-and-match slots plus
Pass #1 specialty items inside a single `< 5 MB` artboard (`Candidate`, `680×880`, `FLOOR_Y = 796`):

- `candidate/scene.rml` is the unified rig: shared 5-bone limb chains, 8 poses (7 debate poses +
  `dancing`), 14 disjoint state machine layers, per-element custom color tinting (`headTint`,
  `armsTint`, `legsTint`, `bodyTint`, `outfitTint`, `hairTint`, `hatTint`, `glassesTint`,
  `lapelTint` + 6 per-slot silk accent tints + `accessoryTint`, with arm sleeves automatically
  tracking `outfitTint` and white cuffs preserved crisp), and customizable performance animations
  (`celebration`, `reaction`, `dance`) inside `CandidateVM`.
- `candidate/assets/` holds the 82 deduplicated hand-inked WebP sprites.
- `candidate/rive.yaml` names the artboard and (once bound via `rive push`) its Studio workspace file.

The app does not read `Assets/RiveSrc/` directly. It loads `candidate.riv` checked into
`Packages/GameUI/Sources/GameUI/Resources/candidate.riv`. After updating `candidate/`, verify and
publish it locally:

```bash
rive Assets/RiveSrc/candidate --verify --format=json
rive inspect Assets/RiveSrc/candidate --summary
rive Assets/RiveSrc/candidate --publish=local --format=json
```

The build lands in `candidate/build/candidate.riv` (gitignored). Copy it to
`Packages/GameUI/Sources/GameUI/Resources/candidate.riv` and keep `CandidateVM` property names in
lockstep with `GameCore.CandidateLook` and
`Packages/GameUI/Sources/GameUI/Avatar/RiveAvatarEngine.swift`.

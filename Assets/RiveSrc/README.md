# Rive rig sources

Sources for the four candidate rigs: `boar`, `octopus`, `vulture` and `elephant`. Each folder is
one Rive CLI project:

- `scene.rml` is the rig: bones, poses, reactions and the `CandidateVM` view model.
- `assets/` holds the hand-inked part images it draws.
- `rive.yaml` names the artboard and the Rive file it syncs with.

The app does not read these. It loads the built `.riv` files checked in under
`Packages/GameUI/Sources/GameUI/Resources/`. After changing a rig, build it and copy the result
there:

```bash
rive Assets/RiveSrc/boar --publish=local --format=json
```

The build lands in the rig's `build/` folder, which git ignores.

All four rigs expose the same `CandidateVM` properties, so Swift drives every species the same
way. A property renamed in one rig must be renamed in all four and in
`Packages/GameUI/Sources/GameUI/Avatar/RiveAvatarEngine.swift`.

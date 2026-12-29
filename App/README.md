# App

The iOS app target. It is a shell: `SurrealpolitikApp` shows `GameUI`'s `SurrealpolitikRootView`
and nothing else. Screens, state and rules belong in the packages.

- `Config/Base.xcconfig` holds every build setting: bundle id, the iOS 26 minimum, Swift 6 with
  main-actor default isolation, and warnings as errors. Signing overrides go in an ignored
  `Config/Local.xcconfig`, described in the [root README](../README.md).
- Release builds connect to `https://api.surrealpolitik.surrealdente.com` (`wss://api.surrealpolitik.surrealdente.com/v1/ws`).
  Debug builds also accept `--surrealpolitik-server-url <url>` as a launch argument to point at a
  local or staging server.
- `UITests/` plays one full match end to end. It launches with `--surrealpolitik-seed` and
  `--surrealpolitik-stage` so every run plays the same match; both are described in the
  [GameUI README](../Packages/GameUI/README.md).
- The `Surrealpolitik` scheme also runs `GameUI`'s unit tests, because that package builds for
  iOS only.

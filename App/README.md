# App

The iOS app target. It is a shell: `SurrealpolitikApp` shows `GameUI`'s `SurrealpolitikRootView`
and nothing else. Screens, state and rules belong in the packages.

- `Config/Base.xcconfig` holds every build setting: bundle id, the iOS 26 minimum, Swift 6 with
  main-actor default isolation, warnings as errors, and the default `SURREALPOLITIK_SERVER_URL`
  (`https://api.surrealpolitik.surrealdente.com`), injected through `Config/Info.plist`. Signing
  overrides (`DEVELOPMENT_TEAM`) and optional server URL overrides (`*.run.app` for Internal
  TestFlight or staging) go in an ignored `Config/Local.xcconfig`, described in the
  [root README](../README.md) and [infra/README.md](../infra/README.md).
- Release builds reject cleartext `http://` overrides and derive `wss://<host>/v1/ws`
  automatically from `SURREALPOLITIK_SERVER_URL`. Debug builds also accept
  `--surrealpolitik-server-url <url>` as a launch argument to point at a local or staging server.
- `UITests/` runs six end-to-end UI tests covering full debates, the Alignment Quiz, Wardrobe
  species/accessories/poses, Party HQ, and League tabs. Tests launch with `--surrealpolitik-seed`
  and `--surrealpolitik-stage` for repeatability; both are described in the
  [GameUI README](../Packages/GameUI/README.md).
- The `Surrealpolitik` scheme also runs `GameUI`'s unit tests, because that package builds for
  iOS only.

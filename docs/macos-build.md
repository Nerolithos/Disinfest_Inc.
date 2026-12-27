# Build the desktop release

From macOS with the Godot version in `project.godot` and its matching export templates installed, commit your changes locally and run:

```sh
./tools/build-macos.sh "$HOME/Documents/Disinfest-Inc-Releases/0.8.3" HEAD
```

Use a new output directory. The builder exports committed resources into an isolated copy. It emits a ZIP containing the arm64 + x86_64 app, plus its SHA-256 checksum. Extract the app to a non-synced directory (such as `~/Applications`): cloud-synced folders can attach Finder metadata to loose app bundles and invalidate signature checks. It deliberately leaves saves, the checkout, and the Web branch alone. The official export template may also be supplied by setting `GODOT_MACOS_TEMPLATE` to its `macos.zip`. Local builds use the ignored assets/audio/music/bgm1.mp3 or an explicit DISINFEST_LOCAL_BGM path. A missing track stops the build. Keep the local package private. For distribution use DISINFEST_TRACKED_MUSIC_ONLY=1 to explicitly select the tracked soundtrack.

The ZIP is ad-hoc signed for local testing. It is not notarized and has no Developer ID signature. For general distribution on other Macs, sign with a Developer ID and notarize. Do not modify your system's Gatekeeper settings.

The packaged game starts with the illustrated render mode for fresh settings. Press `F6` or use the title/pause control to switch to the original render. Existing preferences remain in effect.

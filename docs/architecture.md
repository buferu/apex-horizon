# Architecture and reproduction

```mermaid
flowchart LR
    OSM[OSM + Skadi] --> Bake[Python world builder]
    Bake --> Geo[Rust road grid and mesh builder]
    Geo --> Core[DriveCore GDExtension]
    Physics[120 Hz vehicle dynamics] --> Core
    UI[RK4 motion] --> Core
    Prefs[Settings + Fluent] --> Core
    Core <--> Saves[SQLite WAL + rkyv]
    Core --> Client[Godot scene and presentation]
    GLB[Blender GLB] --> Client
    Bots[Local test clients] <-->|QUIC| Server[Local telemetry server]
```

## Source checkout

The workspace targets Rust 2024. The tested host used Rust 1.88.0 MSVC, Godot 4.8 stable and gdext 0.3.5 with API 4.4. Use a matching Godot executable and export templates. Extract the standard Windows console and GUI executables into .local. Place windows_release_x86_64.exe, android_debug.apk and android_release.apk in .local/templates. Extract WiX 3.14 binaries into .local/wix. Install NumPy into .local/py or override the Python parameter of tools/check.ps1. Run the scripts from the project root.

- `./tools/check.ps1` checks the workspace, copies the native library to bin, performs a headless import and runs the integration route. The QA scene uses a separate user data directory. Omit --qa for regular play.
- `./tools/package.ps1 -Platform Windows` creates a preview ZIP and an MSI for the current user. This is a local development build with a release Godot host and a development Rust library. The MSI uses desktop and Start Menu shortcuts.
- `./tools/package.ps1 -Platform Android` builds native code using cargo-ndk and packages directly through Godot's stock export template. Set ANDROID_NDK_HOME, install the three rustup targets, and configure the Godot editor with the JDK, SDK and Android debug keystore. Tested with NDK r27c. The separate signing step reads the standard Android development keystore from the current user's .android directory. The script accepts -Sdk for Build Tools 36.1.0 (zipalign, aapt2 and apksigner). Never publish this debug build.
- The package scripts derive names from the workspace version. The versionCode formula reserves three digits each for minor and patch.

## Publishing a preview

Prepare the matching English and Russian notes in docs/releases and bump the workspace version, export metadata and changelog. Merge only after CI passes. With JDK 21 in JAVA_HOME, the local tool layout described above, and the repository owner's GitHub CLI login, run from PowerShell 7.

```powershell
pwsh -File tools/preview.ps1 -Revision main -Publish
```

Omit `-Publish` for local verification. The command uses a new Git archive, a shared Rust release target and a separate staging folder under .local/publish. It builds platforms serially, removes local path prefixes at compile time, compares the extracted MSI with the ZIP, checks APK alignment, signing and ABIs, and executes the packaged game. The publishing step verifies the tag target, creates a draft and checks all four asset digests against GitHub before making the preview public. Existing files are never replaced. To resume an interrupted draft, rerun tools/publish-preview.ps1 with the same Version, Commit, Folder, Notes and Publish switch. Historical 1.0 and 1.1 packages were rebuilt from their respective source snapshots. A preview is not a stable tag.

## Data

`python tools/world_builder/build.py` reproduces the extracts with NumPy. First run requires network access. The .local cache keeps original XML and compressed elevation data, including OSM metadata, out of the repository. New downloads reflect current upstream edits. Exported JSON contains no account data. Road segments are indexed into 256 m cells. Mesh generation currently loads the whole small region on entry. The in-memory grid and nearest-segment lookup serve street names and recovery.

The vehicle source is pinned in [credits](../assets/CREDITS_AND_LICENSES.md). In a local checkout at .local/coach run Blender with upstream tools/run.py -- MODEL --export for each of muscle68, saloon68 and roadster66. With Blender 4.4, guard the Thin Wall shader socket and use EXACT in place of MANIFOLD in the generator. Run `blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/asset_pipeline/normalize_car.py -- .local/staged`, repeat with `tools/asset_pipeline/powertrain.py`, then run `python tools/mesh_qa/check.py .local/staged` before copying the four GLBs to assets/vehicles. Disable Godot name suffix processing in the import settings. The normalizer is specific to the source topology. Physics values are simulated design parameters for fictional vehicles. The build script embeds the catalog and RON files. Per-car engine and paint choices are stored in settings.toml. The simulation indexes facade segments and the terrain perimeter in 32 m cells. It projects five overlapping discs away from nearby segments and cancels incoming normal velocity at 120 Hz. This approximation excludes deformation, other vehicles and vertical separation.

## Persistence and network boundaries

Settings edits validate before an atomic file replacement. A failed parse prevents silent replacement of damaged preferences. Each map has one snapshot. A newer snapshot schema cannot be overwritten by this build. Autosave runs after 60 simulated seconds, on pause and on returning home. There is no remote synchronization.

Run `cargo run -p apex-server` and then `cargo run -p load_bot` from the same directory in another terminal for the loopback test. A new process creates an ephemeral certificate and writes only the public certificate to target/localhost.der. The transport assigns IDs on a bidirectional stream, then relays 48-byte datagrams to up to 32 neighboring clients in the same room. The local-only server has no production authentication or cluster support.

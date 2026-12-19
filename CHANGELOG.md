# Changelog

## [Unreleased]

## [1.2.0] - 2026-12-19 (preview)

### Added

- Plate workshop with six finishes and formats, four Japanese registration areas, embossed shading and per-car storage.
- Adjustable FPS, 3D resolution, VSync, desktop screen-space reflections, frame counter, camera field of view, volume and touch feedback.
- First-connected gamepad control with analog dead zones and brake lamps that respond to deceleration input.
- Switchable anti-lock braking and stability assistance, a distance counter and a separate reverse control on touch screens.
- Source archive release builds, path privacy checks and verified GitHub pre-release publication for each preview.

### Fixed

- Headless mobile and desktop layout tests now use explicit landscape viewport sizes instead of the dummy display's 64-pixel square.
- A cancelled vehicle change now releases its background loading request.
- Camera and sound settings apply during the drive. The rendering governor now controls the 3D viewport scale.

## [1.1.0] - 2026-12-19 (local preview)

### Added

- Searchable three-car catalog with body and region filters on desktop and a landscape mobile filmstrip.
- Independent door, hood and trunk hinges, inspection hotspots, cockpit and three interchangeable engines with dyno curves.
- Persistent per-car paint and powertrain choices. The simulation accounts for engine mass, weight distribution and torque.
- Spatially indexed facade and map boundary contacts. Godot integration checks now exercise garage swaps and world restoration.

### Fixed

- Clearing the model query restores all matching vehicles.
- Split panel edges follow the cut planes, including triangles that cross a panel boundary.
- Saved vehicle, rain and time of day are restored on resume. Invalid positions fall back to the original spawn.

## [1.0.0] - 2026-12-19 (local preview)

### Added

- Godot 4 and Rust offline preview, garage controls and keyboard and touch driving.
- CC0 fastback pipeline, model validation and road extracts for Nizhnekamsk and Tokyo.
- Russian and English Fluent strings, atomic settings and versioned SQLite world snapshots.
- Local QUIC telemetry relay with spatial filtering and isolated-room integration tests.
- Windows preview packages and Android export tooling.

### Fixed

- A held brake no longer moves a stopped car backwards.
- Road labels can be read during the GDExtension presentation callback.
- The vehicle normalizer generates missing UV channels.

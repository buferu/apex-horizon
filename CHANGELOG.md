# Changelog

## [Unreleased]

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

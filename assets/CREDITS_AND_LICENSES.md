# Third-party notices

- [Manrope](https://github.com/google/fonts/tree/main/ofl/manrope), Manrope Project Authors, [SIL OFL 1.1](fonts/Manrope-OFL.txt). [Font](https://raw.githubusercontent.com/google/fonts/main/ofl/manrope/Manrope%5Bwght%5D.ttf).
- [JetBrains Mono](https://github.com/google/fonts/tree/main/ofl/jetbrainsmono), JetBrains Mono Project Authors, [SIL OFL 1.1](fonts/JetBrainsMono-OFL.txt). [Font](https://raw.githubusercontent.com/google/fonts/main/ofl/jetbrainsmono/JetBrainsMono%5Bwght%5D.ttf).

- [Noto Sans JP](https://github.com/google/fonts/tree/main/ofl/notosansjp), Adobe, [SIL OFL 1.1](fonts/PlateJP-OFL.txt). PlateJP.ttf is a local subset of [the variable font](https://raw.githubusercontent.com/google/fonts/main/ofl/notosansjp/NotoSansJP%5Bwght%5D.ttf) at weight 650, used for the Japanese registration stamp.

## 3D models

- Apex GT is adapted from [muscle68 by mcfletch](https://github.com/mcfletch/blender-vehicles/tree/729850699941bc641c798d1437df8554d34609e1/cars/muscle68), Volna S from [saloon68](https://github.com/mcfletch/blender-vehicles/tree/729850699941bc641c798d1437df8554d34609e1/cars/saloon68) and Riva 4 from [roadster66](https://github.com/mcfletch/blender-vehicles/tree/729850699941bc641c798d1437df8554d34609e1/cars/roadster66) by the same author. The upstream [export policy](https://github.com/mcfletch/blender-vehicles/blob/729850699941bc641c798d1437df8554d34609e1/README.md#licences) dedicates GLB output and included textures to [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The upstream generator is GPL-3.0-or-later and is not distributed here. The original GLBs were generated locally. Adaptations include panel separation, calipers, UV repair, paint maps and node renaming.

- The three engine meshes and common bay in engines.glb are original artwork produced by tools/asset_pipeline/powertrain.py, covered by [LICENSE-ASSETS](../LICENSE-ASSETS).

## Environment

The following Poly Haven materials use [CC0 1.0](https://polyhaven.com/license).

- [Industrial Sunset 02](https://polyhaven.com/a/industrial_sunset_02) by Sergej Majboroda, [HDR](https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/2k/industrial_sunset_02_2k.hdr).
- [Modern Buildings Night](https://polyhaven.com/a/modern_buildings_night) by Greg Zaal, [HDR](https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/2k/modern_buildings_night_2k.hdr).
- [Asphalt 02](https://polyhaven.com/a/asphalt_02) by Rob Tuytel, [albedo](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_02/asphalt_02_diff_1k.jpg), [normal](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_02/asphalt_02_nor_gl_1k.jpg), [roughness](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_02/asphalt_02_rough_1k.jpg).

## Map data

© [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). The extracted and transformed road and building databases under assets/worlds remain available under [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). Source extracts for [Nizhnekamsk](https://api.openstreetmap.org/api/0.6/map?bbox=51.800,55.615,51.840,55.646) and [Tokyo](https://api.openstreetmap.org/api/0.6/map?bbox=139.75,35.65,139.77,35.67) were projected to local metres. The builder removes account metadata, filters ways and estimates missing heights.

Elevation samples from [Mapzen Terrain Tiles](https://registry.opendata.aws/terrain-tiles/) using the Skadi distribution, [N55E051](https://s3.amazonaws.com/elevation-tiles-prod/skadi/N55/N55E051.hgt.gz) and [N35E139](https://s3.amazonaws.com/elevation-tiles-prod/skadi/N35/N35E139.hgt.gz). See [full provider attributions](elevation-attribution.md) from [Tilezen](https://github.com/tilezen/joerd/blob/master/docs/attribution.md).

## Runtime

[Godot Engine](https://godotengine.org/license/) is distributed under the MIT license. See [third-party notices](https://github.com/godotengine/godot/blob/4.8-stable/COPYRIGHT.txt). [godot-rust](https://github.com/godot-rust/gdext) uses MPL-2.0. All upstream licenses are preserved separately from the licenses for original project code and artwork.

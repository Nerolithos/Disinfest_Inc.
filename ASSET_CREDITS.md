# Third-party assets

## Supplied player avatar

`assets/characters/standard-avatar.glb` is the game adaptation of **Lithos — standard**, converted from the locally supplied `standard.vrm`. The original source and license metadata are not replaced by an open-source grant. Source VRM metadata allows redistribution and modified redistribution, but restricts avatar use to the author and personal noncommercial use. See the [VRM license](https://vrm.dev/licenses/1.0/). Recheck the player and front-desk avatar rights with the author before making a public build, enabling mod reuse, or planning commercial distribution.

## Office and lobby upgrade

Packaged from [Poly Haven](https://polyhaven.com/models) under [CC0 1.0 Universal](https://polyhaven.com/license). These files retain the source mesh geometry and original 1K PBR image data in a single GLB, with floor-level, horizontally centered pivots. The conference table omits the removable checkered cloth to fit the office. No account, credentials, or runtime download is needed.

| Local GLB | Source / artist | Rendered triangles |
| --- | --- | ---: |
| `chair.glb` | [School Chair 01](https://polyhaven.com/a/SchoolChair_01) — Ethan Place | 5,072 |
| `coffee_table.glb` | [Modern Coffee Table 01](https://polyhaven.com/a/modern_coffee_table_01) — Amin | 4,504 |
| `conference_table.glb` | [Dining Table](https://polyhaven.com/a/dining_table) — Aron Łyczek | 160 |
| `filing_cabinet.glb` | [Drawer Cabinet](https://polyhaven.com/a/drawer_cabinet) — Ulan Cabanilla | 26,406 |
| `lounge_chair.glb` | [Mid Century Lounge Chair](https://polyhaven.com/a/mid_century_lounge_chair) — Kuutti Siitonen | 6,148 |
| `monitor.glb` | [Television 02](https://polyhaven.com/a/television_02) — Benny Weimer | 2,310 |

The new files and their source IDs, meter-scale bounds and SHA-256 hashes are listed in `assets/models/third_party/asset_manifest.json`. This table does not alter the license of existing game content or the supplied avatar.

## Existing Poly Haven imports

The following existing 1K asset sets also use the same CC0 license:

- [Metal Office Desk](https://polyhaven.com/a/metal_office_desk) — Ulan Cabanilla.
- [Modern Arm Chair 01](https://polyhaven.com/a/modern_arm_chair_01) — Vibrant Nordic.
- [Desk Lamp Arm 01](https://polyhaven.com/a/desk_lamp_arm_01) — Kuutti Siitonen and Yann Kervran.
- [Classic Laptop](https://polyhaven.com/a/classic_laptop) — Arrangemonk.
- [Potted Plant 01](https://polyhaven.com/a/potted_plant_01) — Rico Cilliers.
- [Worn Metal Rack](https://polyhaven.com/a/worn_metal_rack) — Luca B.

## Expanded public-domain furnishing palette

Sources: [Poly Haven CC0](https://polyhaven.com/license), [Innerscene original CC0 model library](https://www.innerscene.com/tools/library/3d-parts), and [Free Game 3D Assets CC0](https://3d.freegameui.net/en/terms). Source names, credits, exact dimensions and SHA-256 are also embedded or recorded in the manifest. Models were centered at floor level; selected kits were separated into their individual props; large textures on some small or repeating props were reduced to 512 pixels while retaining the original maps. No Sketchfab models are redistributed by this change: the official download endpoint required login. For the office chair, desk, printer and reception counter, static pieces sharing a material are merged into one mesh without altering source triangles, normals, UVs or textures.

| Local GLB | Source / artist | Rendered triangles |
| --- | --- | ---: |
| `archive_cabinet.glb` | [Modern Wooden Cabinet](https://polyhaven.com/a/modern_wooden_cabinet) — Patrik Pangerl | 24,976 |
| `archive_crate.glb` | [Plastic Crate 02](https://polyhaven.com/a/plastic_crate_02) — Fabi_G | 5,840 |
| `archive_shelf.glb` | [Wooden Bookshelf Worn](https://polyhaven.com/a/wooden_bookshelf_worn) — Ulan Cabanilla | 10,106 |
| `circuit_board.glb` | [Circuit Board](https://polyhaven.com/a/circuit_board) — Benny Weimer | 14,430 |
| `equipment_cart.glb` | [Tool Cart](https://polyhaven.com/a/tool_cart) — Savva Zakharov | 29,394 |
| `fire_extinguisher.glb` | [Korean Fire Extinguisher 01](https://polyhaven.com/a/korean_fire_extinguisher_01) — UM JOORIN | 9,913 |
| `hotel_bed.glb` | [Vintage Day Bed](https://polyhaven.com/a/vintage_day_bed) — Aron Łyczek | 2,715 |
| `industrial_sconce.glb` | [Industrial Wall Sconce](https://polyhaven.com/a/industrial_wall_sconce) — Ulan Cabanilla | 9,826 |
| `office_book.glb` | [Binder Notebook](https://polyhaven.com/a/binder_notebook) — DaDrood | 9,056 |
| `office_notepads.glb` | [Office Notepads](https://polyhaven.com/a/office_notepads) — Ulan Cabanilla | 36 |
| `plant_broadleaf.glb` | [Calathea Orbifolia 01](https://polyhaven.com/a/calathea_orbifolia_01) — Rob Tuytel, Rico Cilliers | 3,446 |
| `plant_fern.glb` | [Fern 02](https://polyhaven.com/a/fern_02) — Rob Tuytel, Rico Cilliers | 2,384 |
| `plant_leafy.glb` | [Potted Plant 04](https://polyhaven.com/a/potted_plant_04) — James Ray Cock | 7,549 |
| `plant_pachira.glb` | [Pachira Aquatica 01](https://polyhaven.com/a/pachira_aquatica_01) — Rob Tuytel, Rico Cilliers | 5,091 |
| `plant_tall.glb` | [Potted Plant 02](https://polyhaven.com/a/potted_plant_02) — Rico Cilliers | 69,806 |
| `planter_box.glb` | [Planter Box 01](https://polyhaven.com/a/planter_box_01) — James Ray Cock | 8,094 |
| `pool_bench.glb` | [Painted Wooden Bench](https://polyhaven.com/a/painted_wooden_bench) — Kirill Sannikov | 630 |
| `pool_chair.glb` | [Plastic Monobloc Chair 01](https://polyhaven.com/a/plastic_monobloc_chair_01) — Kuutti Siitonen | 3,356 |
| `security_camera.glb` | [Security Camera 02](https://polyhaven.com/a/security_camera_02) — Garrison Gager, Yann Kervran | 12,477 |
| `side_table.glb` | [Side Table 01](https://polyhaven.com/a/side_table_01) — James Ray Cock | 2,756 |
| `trash_can.glb` | [Metal Trash Can](https://polyhaven.com/a/metal_trash_can) — GurJas Studios | 6,428 |
| `wall_clock.glb` | [Wall Clock](https://polyhaven.com/a/wall_clock) — PierreB3D | 3,658 |
| `wall_intercom.glb` | [Korean Public Payphone 01](https://polyhaven.com/a/korean_public_payphone_01) — UM JOORIN | 48,132 |
| `wet_floor_sign.glb` | [Wet Floor Sign 01](https://polyhaven.com/a/WetFloorSign_01) — Fran Calvente | 228 |
| `elevator_controls.glb` | [Elevator Car Operating Panel](https://www.innerscene.com/tools/library/3d-parts/elevator-car-operating-panel-close-up-7f2b82c1) — Innerscene | 5,108 |
| `elevator.glb` | [Elevator Landing Entrance 1100 mm](https://www.innerscene.com/tools/library/3d-parts/elevator-landing-entrance-1100-mm-doors-call-station-and-lan-5635f19f) — Innerscene | 1,088 |
| `server_rack.glb` | [Server Rack 42U 600 × 1200 mm](https://www.innerscene.com/tools/library/3d-parts/server-rack-42u-600-x-1200-mm-e7dc881a) — Innerscene | 720 |
| `computer_monitor.glb` | [Room Monitor Kit — Desktop Monitor](https://3d.freegameui.net/en/models/room-monitor-kit) — Free Game 3D Assets | 2,432 |
| `restroom_sink.glb` | [Restaurant Restroom Fixtures — Wash Counter](https://3d.freegameui.net/en/models/restaurant-restroom-fixtures) — Free Game 3D Assets | 652 |
| `restroom_toilet.glb` | [Restaurant Restroom Fixtures — Closed Toilet](https://3d.freegameui.net/en/models/restaurant-restroom-fixtures) — Free Game 3D Assets | 952 |
| `hand_dryer.glb` | [Restaurant Restroom Fixtures — Hand Dryer](https://3d.freegameui.net/en/models/restaurant-restroom-fixtures) — Free Game 3D Assets | 380 |
| `restroom_paper.glb` | [Restaurant Restroom Fixtures — Paper Holder](https://3d.freegameui.net/en/models/restaurant-restroom-fixtures) — Free Game 3D Assets | 140 |
| `task_chair.glb` | [Office OA Chair Kit — mid-backed caster chair](https://3d.freegameui.net/en/models/office-oa-chair-kit) — Free Game 3D Assets | 4,756 |
| `locker_bank.glb` | [Office Locker Kit — steel 3-compartment locker](https://3d.freegameui.net/en/models/office-locker-kit) — Free Game 3D Assets | 2,724 |
| `office_desk_alt.glb` | [Office Steel Desk Kit — double pedestal](https://3d.freegameui.net/en/models/office-steel-desk-kit) — Free Game 3D Assets | 5,316 |
| `printer.glb` | [Room Printer Kit — multifunction printer](https://3d.freegameui.net/en/models/room-printer-kit) — Free Game 3D Assets | 3,378 |
| `reception_counter.glb` | [Office Reception Counter Kit](https://3d.freegameui.net/en/models/office-reception-counter-kit) — Free Game 3D Assets | 900 |
| `control_switches.glb` | [Pushbutton and Pilot Light Set, 22 mm](https://www.innerscene.com/tools/library/3d-parts/pushbutton-and-pilot-light-set-22-mm-f71f0cca) — Innerscene | 6,868 |

## Occasional avatar idles

The stretch/yawn uses Carnegie Mellon University Graphics Lab Motion Capture Database trial `141_13` (NSF EIA-0196217; [usage terms](https://mocap.cs.cmu.edu/)). The head scratch uses [StayStill](https://zenodo.org/records/18741736), Atxa Landa et al., MIT; see `assets/animations/STAYSTILL_LICENSE.txt`. Animation conversion details and frame ranges: [AVATAR_MOTION.md](AVATAR_MOTION.md#occasional-standing-idles).

## Ground actions and recovery

Quaternius (Paul Laulhé), [Universal Animation Library, Standard](https://quaternius.com/packs/universalanimationlibrary.html) for the idle and swim pose accents, and [Universal Animation Library 2](https://quaternius.com/packs/universalanimationlibrary2.html) for `Slide_Start`, `Slide_Loop`, and `Slide_Exit`, [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The slide's original source is the root-motion Standard pack, available in the [start](https://kinemiq.app/animations/move-slide-start/), [loop](https://kinemiq.app/animations/move-slide/), and [exit](https://kinemiq.app/animations/move-slide-end/) catalogue previews. The repository contains only resampled local pose curves (with source hashes), not GLB assets, mannequin, or source travel. See [AVATAR_MOTION.md](AVATAR_MOTION.md#sprint-recovery-and-ground-action-chain).


## Avatar greeting

The first-sighting wave uses transformed upper-arm and forearm directions from the Carnegie Mellon University Graphics Lab Motion Capture Database, **141_16 Wave Hello**, NSF EIA-0196217. [Database terms](https://mocap.cs.cmu.edu/) and [BVH conversion by Bruce Hahne](https://github.com/una-dinosauria/cmu-mocap/blob/09a07f54f3bbb58797325f009282d0b2048a2871/data/141/141_16.bvh). The raw dataset is not bundled. See [AVATAR_MOTION.md](AVATAR_MOTION.md#first-sighting-greeting).


## Supplied front desk avatar

`frontdesk-avatar.glb` is the Godot glTF adaptation of **Lithos — frontdesk**, supplied as `../frontdesk.vrm`. Conversion retains two skinned meshes, all 57 facial morphs and the original texture buffers. Source attribution is required. The source VRM metadata restricts avatar use to its author and personal noncommercial use; it permits redistribution and modification with attribution. It is **not** a CC0 asset. The project uses the local platform's Mandarin voice where available; no voice recording or voice model ships with the game.

### Two-hand prop carriage animation
- [Godot TPS demo](https://github.com/godotengine/tps-demo/tree/a82f15448e9b015440d3bbdf5e10801b260c4e9f), character animation assets © 2018 Juan Linietsky and Fernando Miguel Calabró; [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). Modifications: reduced upper-body and elbow motion retargeted as numerical curves in `assets/animations/godot_tps_carriage.gd`. No source art or raw GLB redistributed. [Source, clips, modifications and reproducibility](AVATAR_MOTION.md#two-hand-long-prop-carriage).

## Original mechanical services

The data-center cable trays, attached cables, hanger rods, wall-mounted water pipes, reservoir and pump are original Godot geometry implemented in `MechanicalInstallations.gd`. Reference searches included [AlfazalEng’s Ladder Cable Tray (CC BY)](https://sketchfab.com/3d-models/ladder-cable-tray-0093ed9fcdbf4a9daa29394870ec1b60) and [Poly-Arms’ Centrifugal Water Pump (CC BY)](https://sketchfab.com/3d-models/centrifugal-water-pump-c2a1d16920db45a7a6d74c53f841af77). Neither Sketchfab model was imported: [Sketchfab's official download API requires authentication](https://sketchfab.com/developers/download-api), and both candidate endpoints returned HTTP 401 anonymously.

The larger pump skid also uses the [Motor-driven diaphragm metering pump on baseplate](https://www.innerscene.com/tools/library/3d-parts/motor-driven-diaphragm-metering-pump-on-baseplate-e83b41d5) (original Innerscene model, CC0), downloaded directly from the source and included as `plant-metering-pump.glb`. It preserves the source mesh/materials, with its position adjusted in Godot to fit the skid. No asset is downloaded at runtime.

- **Double Barrel Shotgun visual**: Jean PFP, [OpenGameArt](https://opengameart.org/content/double-barrel-shotgun), [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Converted the author's low-detail gameplay OBJ and original color/roughness textures to `assets/models/props/shotgun-textured.glb`. Normalized axes and character-prop scale; no source rig, weapon internals, or game mechanics imported. The prop has an original lightweight visual fallback and an independent fictional game damage model.

### Side-kick game animation
[Open Motion Project by ACCAD / The Ohio State University](https://accad.osu.edu/research/motion-lab/mocap-system-and-data), left-leading side kick (mirrored to the visible right leg), [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). The [KinemIQ source clip](https://kinemiq.app/animations/kick-side-kick-left/) was already retargeted and resampled to 30 fps. The game keeps only remapped numerical ankle/torso poses, selects the extension and recovery from the take, removes all original travel, and retimes it for the short game action. No source GLB, mannequin, or textures are bundled. Reproduce with `src/player/bake_side_kick.py`; its output carries the original GLB SHA-256.

### Revolver exterior and field-charge effects

- **Warden revolver appearance:** loafbrr_1, [Revolver Game Asset](https://opengameart.org/content/revolver-game-asset), [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The static closed visual exterior was scaled and aligned to the existing animation grip. Original material textures are retained. No source animations, rig, ammunition, or gameplay are imported.
- **Field charge burst and lingering smoke:** original Godot visual effects (no model downloads or third-party textures at runtime). Sketchfab candidates reviewed but not imported: [Animated Low Poly Explosion by yanix](https://sketchfab.com/3d-models/animated-low-poly-explosion-15f9fa01e7ae4e5b8f188300ed89c8ea) and [Fluffy Cloud by Loïc Norgeot](https://sketchfab.com/3d-models/fluffy-cloud-2c887a28840f47cfae6b5dee0d11b842). The [official Sketchfab download workflow](https://sketchfab.com/developers/download-api) requires account authentication.

### Original soundtrack

`assets/audio/music/night_service.ogg` and `occupied_floors.ogg` are original
procedural recordings, not imported songs or recordings. No third-party samples.
See [the score notes and reproducible source](docs/DREAMCORE_SCORE.md).

Current soundtrack: `assets/audio/music/bgm1.mp3` is a local game conversion of the user-supplied Suno recording in `../bgm1.mov`. Its redistribution terms have not been verified. The input and conversion are kept local and are not committed. A clean clone plays the original `night_service.ogg` instead; the local override takes priority when present.

### Creature lenses and foley

- **Recessed porcelain and spider lenses:** Mint, [Realistic Human Eyeball](https://mint.gg/free-3d-models/realistic-human-eyeball), [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Blender aligns the model to the Godot facing axis, reduces it from 18,888 to 2,172 triangles, and replaces its glossy white look with a low-saturation matte albedo. The lightweight derivative is `assets/characters/dream_entities/sealed_iris.glb`; source GLB SHA-256 `3481a54979917fea0ccb785d2330f720cacc435075d2261af11294c6173551de`. Joints, jaw parts, masks and sockets are original procedural geometry. [3DHaupt's Sketchfab eye](https://sketchfab.com/3d-models/eyeball-52c5538bdb8d4db08b871fb92cb179bd) was evaluated but not imported: the official download endpoint requires authentication.
- **Monster spatial foley:** original synthesized sound; see [ENEMY_AUDIO_CREDITS.md](docs/ENEMY_AUDIO_CREDITS.md).
- **Player voice, footsteps and melee foley:** 63 recorded and edited cues; recording-specific CC0/CC BY attribution and adaptations in [PLAYER_AUDIO_CREDITS.md](docs/PLAYER_AUDIO_CREDITS.md).
- **Door foley:** individually credited CC0 recordings and clip map in [DOOR_AUDIO_CREDITS.md](docs/DOOR_AUDIO_CREDITS.md).

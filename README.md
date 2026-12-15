# Disinfest Inc.

**English** · [简体中文](README.zh-CN.md)　/　[Gameplay · 29 s, silent MP4](docs/media/night-shift.mp4)

The receptionist hands you a badge. Upstairs, someone has planted a meadow under fluorescent lights. Every few seconds, the sky loses signal.

![A night-shift tour through the archives, offices and indoor greenhouse](docs/media/night-tour.gif)

*Gameplay clips and in-engine stills. [Greenhouse still](docs/media/greenhouse.png).*

**Disinfest Inc.** is a single-player survival horror game set in a procedurally generated office tower. Find the access card, open the fire doors and climb the stairs. Try to remember which filing cabinets were breathing.

## On the night shift

- **Look twice.** One creature freezes when you watch it. Another listens for footsteps above the ceiling tiles. Running solves one problem and creates another.
- **Follow the signs.** In a flooded office, the shortest route to the exit might be too long for a single breath. Look for the illuminated *AIR POCKET* signs.
- **Take the detour.** Sort an archive, reconnect a ventilation network or align a set of coupled mirrors. The [gameplay clip](docs/media/night-shift.mp4) shows the three puzzle interfaces in an earlier development build, including some hints.
- **Count the landings.** There's time to restock on floor five. On floor ten, the Auditor is waiting.

| Reception | Server room |
|:---:|:---:|
| ![The front desk under a warm light](docs/media/lobby.png) | ![Server racks under overhead cable trays](docs/media/datacenter.png) |
| **Service kitchen** | **Submerged offices** |
| ![Bread on the kitchen prep counter, first-person view](docs/media/kitchen.png) | ![Swimming towards an air pocket](docs/media/submerged.png) |

*Stills from the macOS 0.8.1 preview, with the illustrated rendering pass enabled. The checkout starts at the development menu. The macOS export includes its own title screen and the illustrated render mode. See [macOS builds](docs/macos-build.md).*

## Play from source

This is a **development prototype** with Chinese in-game text. Use the standard [Godot 4.7](https://godotengine.org/download/archive/) editor (tested with 4.7.2 on macOS). Import [project.godot](project.godot), wait for the assets to import and press **F5**. Choose a new run to start outside the building.

From the repository root, with the editor on your PATH:

```sh
godot --headless --path . --import
godot --path .
```

| Input | Action |
|---|---|
| WASD · Mouse · Shift | Move, look, sprint |
| E · F · I | Interact, toggle flashlight, open inventory |
| Space | Wave at rest, slide in motion, vault near low furniture |
| Space / C underwater | Surface / dive |
| F6 | Switch illustrated rendering on or off |
| V | Cycle first-person, chase and overhead views |
| H · Z · R · Enter at a puzzle | Hint, undo, reset, check |

## Inside the building

| System | Implementation |
|---|---|
| Runtime | Godot 4.7 · GDScript · [Main.tscn](scenes/Main.tscn) |
| [Floor generation](src/pcg/) | Seed, floor number and generator version determine the layout. Room furnishing and encounters use separate random streams. |
| [Rendering](shaders/) | Forward+ · Godot shaders · glTF/GLB models |
| [Character](AVATAR_MOTION.md) | Skeletal animation and procedural pose adjustments |
| [Audio](docs/ENEMY_AUDIO_CREDITS.md) | Spatial creature cues, surface-dependent footsteps and recorded voice clips |

Run the [puzzle logic checks](tests/night_shift_logic_test.gd) after importing:

```sh
godot --headless --path . --script res://tests/night_shift_logic_test.gd
```

### Credits and permissions

[Assets](ASSET_CREDITS.md) · [Motion](AVATAR_MOTION.md) · [Player audio](docs/PLAYER_AUDIO_CREDITS.md) · [Doors](docs/DOOR_AUDIO_CREDITS.md) · [Creatures](docs/ENEMY_AUDIO_CREDITS.md)

Private preview. No project-wide open-source license is granted. Third-party materials retain their individual terms. Please do not redistribute the build or media.

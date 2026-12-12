# Door foley

- **giddster**, [Door, metal, opening and closing](https://freesound.org/people/giddster/sounds/336660/), [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Zoom H1 recording of a metal door. We cut the public high-quality source preview `336660_1738686-hq.mp3`: soft release/swing 2.36–3.94 s and audible shut 8.38–9.57 s.
- **qubodup**, [Door Open, Door Close Set](https://opengameart.org/content/door-open-door-close-set), CC0 1.0. Independent short takes, two heavier swing/shut variations from tracks Open/Close 07–08, three lighter variants from Open/Close 01–03. The mixed-source collection does not label the material of each door. “Wood” and “metal” are in-game playback profiles, not provenance claims for all takes.

Adaptations: mono, light EQ, edge fades, peak-level matching, Ogg Vorbis at 32 kHz. When a door moves in the game, its position is the source. Open and close use separate banks and adjacent repeats within a bank are prevented.

To rebuild this and the current Cici Fyre voice clips, pass the source directory with `metal-open-close.mp3`, extracted `qubodup-DoorSet/`, `Free Voice Clips Pack - Bright Female/`, and `RPG Voice Starter Pack/` to `src/audio/prepare_dialogue_door_audio.py`. No sources are downloaded at gameplay time.

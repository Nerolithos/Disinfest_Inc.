# Player voice and foley credits

The 63 mono Ogg files in `assets/audio/player/` are trimmed and level-matched from the following independently licensed recordings. Changes: cut or channel mixdown, light high/low-pass EQ, edge fades, level normalization, mono Ogg encoding. Original packs are not included.

| Shipped cues | Original recording and author | License |
| --- | --- | --- |
| `hurt_0–2`, `hurt_heavy_0–1` | **Cici Fyre**, [Female RPG Voice Starter Pack](https://opengameart.org/content/female-rpg-voice-starter-pack), bright/Type 1 `damaged1.wav`–`damaged3.wav`; heavy events reuse takes 2–3 with a slightly fuller treatment. | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| `hurt_3–4`, `greeting_0–2` | **Cici Fyre**, [Voice Clip Packs for Visual Novels and RPGs](https://opengameart.org/content/voice-clip-packs-for-visual-novels-and-rpgs), Bright Female `01/03-anime gasp.wav` and `01–03-hello.wav`. | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| `breath_run_0–3`, `breath_recovery_0–4` | **Alba MacKenna**, [Voice Pack: Universal Spurts](https://opengameart.org/content/voice-pack%E2%94%82universal-spurts). Edited from the performer's original recorded audible breaths; see the exact take and trim list in `src/audio/prepare_breath_audio.py`. | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| `step_concrete`, `step_asphalt`, `step_carpet` | **swuing**, [footstep-concrete.wav](https://freesound.org/people/swuing/sounds/38873/), edited and distributed by **congusbongus** in [Footsteps on different surfaces](https://opengameart.org/content/footsteps-on-different-surfaces), `boots/`. Asphalt and carpet are differently filtered and selected hard-step recordings, not separate original sessions. | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| `step_tile` | **swuing** [footstep-concrete.wav](https://freesound.org/people/swuing/sounds/38873/) + **ceberation** [Squeaky footstep.wav](https://freesound.org/people/ceberation/sounds/235524/) as combined by **congusbongus** in the same pack, `tile/`. | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| `step_grass`, `step_wood` | **swuing** [footstep-grass.wav](https://freesound.org/people/swuing/sounds/38874/) and [footstep-wood.wav](https://freesound.org/people/swuing/sounds/38876/), edits by **congusbongus** in the same pack, `grass/`, `wood/`. | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| `step_metal` | **Eelke**, [fboots on aluminum ladder 01](https://freesound.org/people/Eelke/sounds/462598/), edited by **congusbongus**, `metal/`. | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| `step_water` | **EminYILDIRIM**, [Water Footsteps](https://freesound.org/people/EminYILDIRIM/sounds/608663/) and **swuing** [footstep-concrete.wav](https://freesound.org/people/swuing/sounds/38873/), combined by **congusbongus**, `water/`. | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| `step_dirt` | **Little Robot Sound Factory**, [Fantasy Sound Effects Library](https://opengameart.org/content/fantasy-sound-effects-library), original `Footstep_Dirt_00.wav`–`03.wav`. | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| `swing_light`, `swing_heavy` | **artisticdude**, [Swishes Sound Pack](https://opengameart.org/content/swishes-sound-pack), recorded foley for the FOSS game Summoning Wars. | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

The turf and dirt floor textures are original generated tiles; the board texture adds seams to the game's already-credited Poly Haven walnut source. See [ASSET_CREDITS.md](../ASSET_CREDITS.md). Floor plan/collision meshes did not change. The downward shoe ray prefers the actual walk contact, then a semantic cell fallback. Only small conservatory beds are grass/soil; the panoramic wall projection does not claim the audible floor.

Run the F5 scene and hold Shift while moving, then release movement and Shift together to get the hands-on-hip breaths. The 3 recovery beats follow normalized animation times 0.070, 0.386, 0.703 and keep the last running-breath level. Both banks are pre-matched to −26.55 dBFS whole-cue RMS before encoding, with no playback gain jitter on breaths. Only the recorded take and tiny pitch variation change; no artificial voices or sustained loops. Manual stationary Space can play one recorded “hello”; passive sighting waves stay quiet. The character voices use the normal audio effects bus (Master in the current build); own spatial foley compensates for farther tactical framing without changing the world listener. Original AI noise distances/timing are unchanged.

```sh
# Historical non-dialogue foley rebuild (intermediate raw-source paths below):
python3 src/audio/prepare_player_audio.py HISTORICAL_SOURCE_DIRECTORY
# Reapply current human voices and door recordings after that historical rebuild:
python3 src/audio/prepare_dialogue_door_audio.py CURRENT_SOURCE_DIRECTORY .
# Reapply the current breath cues from the extracted Universal Spurts archive:
python3 src/audio/prepare_breath_audio.py UNIVERSAL_SPURTS_DIRECTORY .
godot --headless --path . --fixed-fps 60 --script tests/player_audio_test.gd
```

For a rebuild, place the unpacked C-Dogs footsteps in `footsteps/`, artisticdude takes in `swishes/`, Fantasy Sound Library in `dirt/`, and individual clips as `hurt.ogg`, `breath_odington.wav`, and `breath_audione.wav` in HISTORICAL_SOURCE_DIRECTORY. AuraVoice’s historical injury recordings and the older ESC-50 breaths are not used by the current runtime. See [DOOR_AUDIO_CREDITS.md](DOOR_AUDIO_CREDITS.md) for CURRENT_SOURCE_DIRECTORY. The tool skips AppleDouble metadata. No source pack or network fetch is needed to play the game.

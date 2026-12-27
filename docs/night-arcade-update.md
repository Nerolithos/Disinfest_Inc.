# Night arcade and facility update

## Try it locally

Run `scenes/Main.tscn` from the desktop project. The 5F supply floor introduces the “夜班兑换” cabinet; additional supply floors and cafeterias may get one if the room has a clear wall and approach. It never spawns in a restroom.

Pick up a milled night token, stand in front of the cabinet, and press **E**. The first press spends one token and pulls the lever; two more pulls are included. Press again after the reels stop. Controls, the three moving reels and the prize outlet are all on the cabinet, not in a modal panel. Only collectible in-game tokens are used.

The cabinet uses a formed enamel shell, inset vented side plates and a hinged prize gate. A paid pull shows the token feeding in, then the lever takes up slack and trips the reels. Each reel accelerates, coasts, brakes and settles onto its preselected face. The outlet gate opens ahead of a physical prize; spare pulls do not show another token.

- **Three bells:** the next compatible combat floor gets three times its baseline encounters. Safe and Boss floors are not modified. If there is no safe placement for the full wave, it is deferred rather than stacked on narrow routes.
- **Three cartridges:** one pickup per existing ammunition type falls out of the tray.
- **Three arcs:** unlock the fictional infinite-charge 星弧 emitter, equipped with **9**. A repeat arc prize pays out the ammunition bundle instead.
- Existing food remains usable with **0** when health or composure needs replenishing. A token can replace a ration spawn. The remaining pulls, interrupted reels, unclaimed ammunition, and swarm state are part of the existing save record.

## Floors and animation

Research and interrogation enter the existing procedural floor rotation, with individual room programs for laboratory, sample isolation, instrumentation, observation, interrogation, and cooling/drawer storage. Aligned square columns use per-theme finishes and reserve walkable approaches in large offices, restaurants, flooded rooms and water-treatment rooms. Existing art credits remain applicable; new custom cabinet, equipment and fixture parts are authored in-repo.

Long-prop transitions stage the hand reach, contact, movement and release; the primary hand and animation do not use a single fixed blend for the entire transition. Broadcasts rotate through utility notices and floor-specific unsettling messages, with a cap and priority for scripted dialogue.

## QA

From the project directory, run `godot --headless --path . --script res://tests/<script>` for:
- `night_slot_machine_test.gd`, `night_arcade_integration_test.gd`
- `facility_floor_test.gd`, `awareness_broadcast_test.gd`
- `check_long_prop_carry.gd`

The arcade integration test builds desktop game scenes, validates spawn logic and actual prize pickups, and round-trips the save object in memory; it does not write to a player save slot.


For native visual verification, run the integration test without `--headless` and append `-- --capture-arcade-floor`; it renders the actual 5F cabinet to `/tmp/disinfest-night-cabinet-5f.png` without writing a save.

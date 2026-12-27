# Night shift creature sheets

These two original concept sheets were made before building the 0.8.2 models. They guide the silhouettes, folds, and material palettes; the images are **not** projected onto the 3D models or shipped in the game.

| Enemy | Design hook | What the game retains |
| --- | --- | --- |
| Auditor | Bisque receipt mask, ledger fan, stained jacket and folding brass hands | Human-sized pursuer with the same combat timing |
| Ceiling stalker | Layered cicada shell, clawed limbs and five recessed eyes | Overhead pose, hearing and lunge telegraph |
| Mimic | Walnut file cabinet, brass handles; drawers tear open over an articulated mouth and legs | Hidden furniture silhouette until it wakes |
| Observer | Salt-stained hood, restrained eye sockets and reaching hands | Stops when watched |
| Hedge guest | Closed camellia; opens around a slit eye and uncoils serrated leaves | Disguised rosette, then ambush pose |
| Backwash echo | Eroded porcelain bell inside a shell, ragged fan fins | Water visibility and ripple cues unchanged |
| Chief Auditor | Order-stamp eye, worn gold crown, repeated hands and ledger scrolls | Boss barrier, phases and loss of shield |

[Audit department](audit-department.png) · [Night ecology](night-ecology.png)

The in-engine mesh helpers live in `src/enemies/AuditArt.gd` and `src/enemies/CreatureArt.gd`. They build curved surfaces and a material palette per species. Meshes are shared between instances; movement pivots, hit flashes and reveal state stay separate. Godot's native review runner checks mesh/section budgets and can render an isolated two-angle set without touching a game save:

```sh
mkdir -p /tmp/disinfest-enemy-review
godot --path . -s res://tests/enemy_art_review.gd -- /tmp/disinfest-enemy-review
```

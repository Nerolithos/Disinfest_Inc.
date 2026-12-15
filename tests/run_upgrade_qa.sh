#!/usr/bin/env bash
# Run tests in an isolated copy so traversing stairs never touches a real save.
set -euo pipefail
game="$(cd "$(dirname "$0")/.." && pwd)"
godot="${GODOT_BIN:-/Applications/Godot.app/Contents/MacOS/Godot}"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/disinfest-qa.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/game"
rsync -a --exclude=.godot --exclude=.DS_Store "$game/" "$tmp/game/"
sed "s|^config/name=.*|config/name=\"DISINFEST QA $(basename "$tmp")\"|" "$game/project.godot" > "$tmp/game/project.godot"
grep -q '^config/name="DISINFEST QA ' "$tmp/game/project.godot" || { echo "QA app isolation failed" >&2; exit 1; }
"$godot" --headless --path "$tmp/game" --editor --import --quit > "$tmp/import.log" 2>&1 || { cat "$tmp/import.log"; exit 1; }
# A narrow entry point for reviewing the night-shift changes. The default
# path still runs every original check, including the layout contract.
night_tests=(night_shift_logic_test night_shift_ecologies_test field_notebook_test check_interaction_reach night_shift_input_test dream_floor_setpiece_test presentation_controls_test)
tests=(
  run_automated_tests runtime_playability_test verify_3d_upgrade verify_dream_layout
  functional_furnishing_test greenhouse_broadcast_test verify_scale_profile
  lighting_rig_test check_avatar_inertia check_avatar_gear check_avatar_locomotion check_avatar_expression check_avatar_idle_flourish
  check_sprint_gear check_ground_actions rifle_scope_camera_test rifle_pickup_combat_test shotgun_presentation_test check_lantern_orbit
  awareness_broadcast_test dream_encounters_test player_audio_test enemy_audio_test enemy_impact_test door_foley_test creature_detail_test enemy_art_review furniture_action_test seat_fit_test cup_grip_test seated_skirt_fit_test stair_visibility_test physical_stairway_test submerged_floor_test check_swim_form
  reception_handoff_test check_avatar_greeting
  street_perimeter_test office_atmosphere_test
  check_tool_handedness check_prop_carriage check_long_prop_carry water_render_test field_charge_test timed_grenade_test crowbar_variety_test check_katana_and_space placement_surfaces_test armoury_loadout_test
  surreal_blackout_test mechanical_installations_test archive_armoury_test arcade_bloom_vfx_test long_ammo_cache_test revolver_appearance_test
  third_person_camera_zoom_test hotbar_scroll_test field_actor_defeat_test early_water_schedule_test office_score_test
)
case "${1:-}" in
  --night-shift) tests=("${night_tests[@]}") ;;
  "") tests=("${night_tests[@]}" "${tests[@]}") ;;
  *) echo "usage: $0 [--night-shift]" >&2; exit 2 ;;
esac
for test in "${tests[@]}"; do
  case "$test" in
    physical_stairway_test|submerged_floor_test|street_perimeter_test) limit=10000 ;;
    *) limit=3500 ;;
  esac
  fixed=()
  case "$test" in
    night_shift_logic_test|night_shift_ecologies_test|field_notebook_test|check_interaction_reach|night_shift_input_test|check_avatar_inertia|lighting_rig_test|check_avatar_locomotion|check_avatar_expression|check_avatar_idle_flourish|check_sprint_gear|check_ground_actions|rifle_pickup_combat_test|shotgun_presentation_test|check_lantern_orbit|physical_stairway_test|submerged_floor_test|check_swim_form|reception_handoff_test|check_avatar_greeting|street_perimeter_test|presentation_controls_test|check_tool_handedness|check_prop_carriage|check_long_prop_carry|water_render_test|field_charge_test|timed_grenade_test|crowbar_variety_test|check_katana_and_space|dream_floor_setpiece_test|placement_surfaces_test|armoury_loadout_test|surreal_blackout_test|mechanical_installations_test|archive_armoury_test|arcade_bloom_vfx_test|long_ammo_cache_test|revolver_appearance_test|third_person_camera_zoom_test|hotbar_scroll_test|field_actor_defeat_test|early_water_schedule_test|office_score_test|enemy_audio_test|player_audio_test|enemy_impact_test|furniture_action_test|seat_fit_test|cup_grip_test|seated_skirt_fit_test|stair_visibility_test)
      fixed=(--fixed-fps 60) ;;
  esac
  "$godot" --headless --path "$tmp/game" ${fixed[@]+"${fixed[@]}"} --quit-after "$limit" -s "res://tests/$test.gd" 2>&1 | tee "$tmp/$test.log"
  if grep -Eq '^(SCRIPT ERROR:|ERROR: Failed to load script|\[FAIL\]|FAIL[: ])' "$tmp/$test.log"; then
    echo "Reported failure in $test" >&2; exit 1
  fi
  case "$test" in
    night_shift_logic_test) sentinel='^NIGHT SHIFT LOGIC [0-9]+/[0-9]+;' ;;
    night_shift_ecologies_test) sentinel='^NIGHT SHIFT ECOLOGIES [0-9]+/[0-9]+$' ;;
    field_notebook_test) sentinel='^FIELD NOTEBOOK [0-9]+/[0-9]+$' ;;
    check_interaction_reach) sentinel='^INTERACTION REACH [0-9]+/[0-9]+$' ;;
    night_shift_input_test) sentinel='^NIGHT SHIFT INPUT [0-9]+/[0-9]+$' ;;
    check_avatar_inertia) sentinel='^AVATAR INERTIA [0-9]+/[0-9]+$' ;;
    lighting_rig_test) sentinel='^LIGHTING_RIG [0-9]+/[0-9]+$' ;;
    physical_stairway_test) sentinel='^STAIRWAY RUNTIME [0-9]+/[0-9]+$' ;;
    rifle_scope_camera_test) sentinel='^RIFLE_SCOPE_CAMERA .* 0 failures$' ;;
    rifle_pickup_combat_test) sentinel='^RIFLE INTEGRATION [0-9]+/[0-9]+$' ;;
    submerged_floor_test) sentinel='^FLOOD RUNTIME [0-9]+/[0-9]+$' ;;
    check_swim_form) sentinel='^SWIM_FORM: [0-9]+/[0-9]+' ;;
    reception_handoff_test) sentinel='^FRONT DESK: [0-9]+/[0-9]+' ;;
    check_avatar_greeting) sentinel='^AVATAR GREETING: [0-9]+/[0-9]+$' ;;
    street_perimeter_test) sentinel='^STREET PERIMETER: [0-9]+/[0-9]+' ;;
    office_atmosphere_test) sentinel='^OFFICE ATMOSPHERE [0-9]+/[0-9]+' ;;
    presentation_controls_test) sentinel='^PRESENTATION CONTROLS: [0-9]+/[0-9]+$' ;;
    check_tool_handedness) sentinel='^TOOL HANDEDNESS: [0-9]+/[0-9]+' ;;
    shotgun_presentation_test) sentinel='^SHOTGUN PRESENTATION [0-9]+/[0-9]+$' ;;
    check_lantern_orbit) sentinel='^LANTERN_ORBIT: [0-9]+/[0-9]+$' ;;
    arcade_bloom_vfx_test) sentinel='^ARCADE BLOOM VFX [0-9]+/[0-9]+ ' ;;
    long_ammo_cache_test) sentinel='^LONG AMMO CACHES [0-9]+/[0-9]+$' ;;
    third_person_camera_zoom_test) sentinel='^THIRD_PERSON_CAMERA_ZOOM .* 0 failures$' ;;
    hotbar_scroll_test) sentinel='^HOTBAR SCROLL [0-9]+/[0-9]+$' ;;
    player_audio_test) sentinel='^PLAYER_AUDIO [0-9]+/[0-9]+;' ;;
    door_foley_test) sentinel='^DOOR_FOLEY [0-9]+/[0-9]+$' ;;
    enemy_impact_test) sentinel='^ENEMY_IMPACT [0-9]+/[0-9]+ headless$' ;;
    seat_fit_test) sentinel='^SEAT[ _]FITS? ' ;;
    seated_skirt_fit_test) sentinel='^SEATED_SKIRT [0-9]+/[0-9]+' ;;
    cup_grip_test) sentinel='^CUP_GRIP ' ;;
    furniture_action_test) sentinel='^FURNITURE_ACTION [0-9]+/[0-9]+;' ;;
    stair_visibility_test) sentinel='^STAIR VISIBILITY [0-9]+/[0-9]+;' ;;
    enemy_audio_test) sentinel='^ENEMY_AUDIO [0-9]+/[0-9]+  headless$' ;;
    enemy_art_review) sentinel='^ENEMY ART REVIEW [0-9]+/[0-9]+ / [0-9]+ triangles$' ;;
    creature_detail_test) sentinel='^CREATURE_DETAIL [0-9]+/[0-9]+$' ;;
    office_score_test) sentinel='^OFFICE SCORE [0-9]+/[0-9]+$' ;;
    early_water_schedule_test) sentinel='^EARLY WATER SCHEDULE [0-9]+/[0-9]+$' ;;
    field_actor_defeat_test) sentinel='^FIELD ACTOR DEFEAT [0-9]+/[0-9]+$' ;;
    revolver_appearance_test) sentinel='^REVOLVER APPEARANCE [0-9]+/[0-9]+ ' ;;
    check_katana_and_space) sentinel='^KATANA_SPACE: [0-9]+/[0-9]+$' ;;
    check_long_prop_carry) sentinel='^LONG PROP CARRY .* 0 failures$' ;;
    check_prop_carriage) sentinel='^PROP CARRIAGE .* 0 failures$' ;;
    water_render_test) sentinel='^WATER_FX [0-9]+/[0-9]+$' ;;
    crowbar_variety_test) sentinel='^CROWBAR_VARIETY: [0-9]+ passed; 0 failed$' ;;
    dream_floor_setpiece_test) sentinel='^DREAM FLOOR SETPIECES [0-9]+/[0-9]+' ;;
    placement_surfaces_test) sentinel='^PLACEMENT SURFACES: [0-9]+/[0-9]+;' ;;
    surreal_blackout_test) sentinel='^SURREAL BLACKOUT [0-9]+/[0-9]+' ;;
    mechanical_installations_test) sentinel='^MECHANICAL: [0-9]+/[0-9]+' ;;
    archive_armoury_test) sentinel='^ARCHIVE_ARMOURY [0-9]+/[0-9]+$' ;;
    armoury_loadout_test) sentinel='^ARMOURY_LOADOUT [0-9]+/[0-9]+$' ;;
    timed_grenade_test) sentinel='^TIMED GRENADE [0-9]+/[0-9]+$' ;;
    field_charge_test) sentinel='^FIELD_CHARGE [0-9]+/[0-9]+$' ;;
    check_ground_actions) sentinel='^SLIDE_ACTION: .* 0 failures;' ;;
    *) sentinel='' ;;
  esac
  if [[ -n "$sentinel" ]] && ! grep -Eq "$sentinel" "$tmp/$test.log"; then
    echo "$test stopped before its summary" >&2; exit 1
  fi
done

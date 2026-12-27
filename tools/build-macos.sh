#!/bin/bash
# Build only committed game resources. Existing builds, saves and source stay untouched.
set -euo pipefail
if [[ ${1:-} == "" || $# -gt 2 ]]; then
    echo "Usage: $0 /absolute/new-release-directory [git-ref]" >&2
    exit 2
fi
output="$1"
ref="${2:-HEAD}"
repo="$(cd "$(dirname "$0")/.." && pwd -P)"
godot="${GODOT_BIN:-/Applications/Godot.app/Contents/MacOS/Godot}"
[[ "$(uname -s)" == Darwin && -x "$godot" ]] || { echo "Install the matching Godot editor on macOS." >&2; exit 2; }
[[ "$output" == /* && ! -e "$output" && ! -L "$output" ]] || { echo "Choose an unused absolute output directory." >&2; exit 2; }
sha="$(git -C "$repo" rev-parse --verify "$ref^{commit}")"
engine="$("$godot" --version)"
template="${GODOT_MACOS_TEMPLATE:-$HOME/Library/Application Support/Godot/export_templates/${engine%%.official.*}/macos.zip}"
[[ -f "$template" ]] || { echo "Install the matching export templates, or set GODOT_MACOS_TEMPLATE." >&2; exit 2; }
template="$(cd "$(dirname "$template")" && pwd -P)/$(basename "$template")"
temp_root="${TMPDIR:-/tmp}"
scratch="$(mktemp -d "${temp_root%/}/disinfest-native.XXXXXX")"
scratch="$(cd "$scratch" && pwd -P)"
trap 'code=$?; if [[ $code == 0 ]]; then rm -rf "$scratch"; else echo "Build logs: $scratch" >&2; fi' EXIT
src="$scratch/source"
isolated_home="$scratch/home"
mkdir -p "$src" "$isolated_home/Library/Application Support/Godot/export_templates/${engine%%.official.*}" "$scratch/ship"
ln -s "$template" "$isolated_home/Library/Application Support/Godot/export_templates/${engine%%.official.*}/macos.zip"
git -C "$repo" archive "$sha" assets scenes shaders src release project.godot export_presets.cfg | tar -x -C "$src"
# Private desktop installs must never silently fall back to the older score.
music="${DISINFEST_LOCAL_BGM:-$repo/assets/audio/music/bgm1.mp3}"
if [[ ${DISINFEST_TRACKED_MUSIC_ONLY:-0} != 1 ]]; then
    [[ -s "$music" ]] || { echo "Missing bgm1.mp3. Set DISINFEST_LOCAL_BGM for local builds, or explicitly choose DISINFEST_TRACKED_MUSIC_ONLY=1 for distribution." >&2; exit 2; }
    cp "$music" "$src/assets/audio/music/bgm1.mp3"
    echo "Private soundtrack included. Keep this archive local."
fi
app="$scratch/ship/Disinfest Inc.app"
HOME="$isolated_home" "$godot" --headless --path "$src" --editor --import --quit > "$scratch/import.log" 2>&1
HOME="$isolated_home" "$godot" --headless --path "$src" --export-release macOS "$app" > "$scratch/export.log" 2>&1
if grep -E 'SCRIPT ERROR|^ERROR:|Parse Error|Compile Error' "$scratch/import.log" "$scratch/export.log"; then exit 3; fi
execname="$(plutil -extract CFBundleExecutable raw "$app/Contents/Info.plist")"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
executable="$app/Contents/MacOS/$execname"
test -x "$executable"
if [[ ${DISINFEST_TRACKED_MUSIC_ONLY:-0} != 1 ]]; then
    grep -Fq "bgm1.mp3-" "$scratch/export.log" || { echo "Missing imported bgm1 in export" >&2; exit 3; }
fi
lipo "$executable" -verify_arch arm64 x86_64
credits="$app/Contents/Resources/Credits"
mkdir -p "$credits"
for pair in ASSET_CREDITS.md AVATAR_MOTION.md docs/DOOR_AUDIO_CREDITS.md docs/ENEMY_AUDIO_CREDITS.md docs/PLAYER_AUDIO_CREDITS.md docs/build-licenses/Godot-LICENSE.txt docs/build-licenses/Godot-COPYRIGHT.txt; do
    git -C "$repo" show "$sha:$pair" > "$credits/${pair##*/}"
done
printf 'Disinfest Inc. %s\nSource commit: %s\nEngine: %s\n' "$version" "$sha" "$engine" > "$credits/Release.txt"
codesign --force --timestamp=none --sign - "$app"
codesign --verify --deep --strict "$app"
zip="Disinfest-Inc-$version-macOS-Universal.zip"
ditto -c -k --norsrc --keepParent "$app" "$scratch/ship/$zip"
mkdir "$scratch/unzip"
ditto -x -k "$scratch/ship/$zip" "$scratch/unzip"
codesign --verify --deep --strict "$scratch/unzip/Disinfest Inc.app"
cmp "$executable" "$scratch/unzip/Disinfest Inc.app/Contents/MacOS/$execname"
(cd "$scratch/ship"; shasum -a 256 "$zip" > SHA256SUMS)
mkdir -p "$(dirname "$output")"
mkdir "$output"
# Keep the signed app in the archive until it is unpacked outside cloud-synced folders.
cp "$scratch/ship/$zip" "$scratch/ship/SHA256SUMS" "$output/"
(cd "$output"; shasum -a 256 -c SHA256SUMS)
printf '%s\n' "$output/$zip"

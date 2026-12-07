#!/usr/bin/env bash
# A fix to a game build's own tools made after it shipped (hotfix/<build>/, which mirrors the game's checkout),
# laid over the checkout its base keeps (~/store/source) before its mods build. Only tools that plan a mod's build
# go here, never the game's crates: a mod still has to link against the libraries the APK ships.
#
#   hotfix/7a34d592d5da.../tools/android_native_sdk.py: Preview 8 gave the patch tool the APK's features without the
#   ones they turn on (client, friends), so every client mixin failed (Starling 3686f8853b3, 2026-12-07).
set -euo pipefail

fix="$(dirname "$0")/../hotfix/${BUILD:?}"
[ -d "$fix" ] || exit 0
cp -rv "$fix/." "$HOME/store/source/"

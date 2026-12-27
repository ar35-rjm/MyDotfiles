#!/usr/bin/env bash
# Static launcher: the active layout/style are selected through symlinks by
# ~/.config/themes/theme.sh, so this file never needs to be edited.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
"$HOME/.config/themes/theme.sh" init >/dev/null
"$HOME/.config/themes/theme.sh" first-login >/dev/null 2>&1 &

killall -9 waybar 2>/dev/null || true
# Resolve the symlinks first so @import paths inside the stylesheet remain relative
# to the stylesheet's real directory rather than the pointer location.
STYLE="$(readlink -f "$DIR/current.css")"
LAYOUT="$(readlink -f "$DIR/current.jsonc")"
waybar -s "$STYLE" -c "$LAYOUT" &

# Reload swaync when it runs: a restart would lose the notifications in the panel.
# If it does not answer, replace it.
if ! pidof -q swaync || ! timeout 5 swaync-client -R -rs -sw; then
    killall -9 swaync 2>/dev/null || true
    swaync &
fi

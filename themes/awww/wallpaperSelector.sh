#!/usr/bin/env bash
# Backwards-compatible wrapper: wallpapers come from the active color scheme.
exec "$HOME/.config/themes/theme.sh" wallpaper "$@"

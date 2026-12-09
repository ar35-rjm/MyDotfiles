#!/usr/bin/env bash
# Single entry point for switching color schemes, wallpapers and waybar layouts.
# Nothing here edits a config file: switching only repoints three symlinks.
set -euo pipefail

CFG="$HOME/.config"
THEMES="$CFG/themes/colorSchemes"
LAYOUTS="$CFG/waybar/layouts"
STYLES="$CFG/waybar/styles"
LINKS=("$CFG/theme/current" "$CFG/waybar/current.jsonc" "$CFG/waybar/current.css")
DEFAULTS="$CFG/themes/defaults"
ROFI_LIST="$CFG/rofi/launchers/type-1/style-1.rasi"
ROFI_WALL="$CFG/rofi/launchers/type-3/style-6.rasi"

default_value() {
    local line
    [[ -f "$DEFAULTS" ]] || return 1
    line="$(grep -m1 "^$1=" "$DEFAULTS" || true)"
    [[ -n "$line" ]] && printf '%s' "${line#*=}"
}

# Recreate missing or broken pointers. Safe to call from any script or at install time.
ensure_pointers() {
    local theme layout first_theme first_layout last_theme last_layout
    last_theme="$(cat "$CFG/theme/lastColorScheme" 2>/dev/null || true)"
    last_layout="$(cat "$CFG/theme/lastLayout" 2>/dev/null || true)"
    theme="${last_theme:-$(default_value colorScheme || true)}"
    theme="${theme:-gruvbox}"
    layout="${last_layout:-$(default_value waybarLayout || true)}"
    layout="${layout:-gaming}"

    [[ -d "$THEMES/$theme" ]] || {
        first_theme="$(find "$THEMES" -mindepth 1 -maxdepth 1 -type d ! -name '.*' -printf '%f\n' 2>/dev/null | sort | head -n1)"
        theme="${first_theme:-gruvbox}"
    }
    [[ -f "$LAYOUTS/$layout.jsonc" ]] || {
        first_layout="$(find "$LAYOUTS" -maxdepth 1 -name '*.jsonc' -printf '%f\n' 2>/dev/null | sed 's/\.jsonc$//' | sort | head -n1)"
        layout="${first_layout:-gaming}"
    }

    mkdir -p "$CFG/theme"
    if [[ ! -e "${LINKS[0]}" ]]; then
        ln -sfn "../themes/colorSchemes/$theme" "${LINKS[0]}"
    fi
    if [[ ! -e "${LINKS[1]}" ]]; then
        ln -sfn "layouts/$layout.jsonc" "${LINKS[1]}"
    fi
    if [[ ! -e "${LINKS[2]}" ]]; then
        ln -sfn "styles/$layout.jsonc.css" "${LINKS[2]}"
    fi

    # Bat's Custom theme follows the active palette through the same pointer.
    local bat_link="$CFG/bat/themes/Custom.tmTheme"
    if [[ ! -e "$bat_link" ]]; then
        mkdir -p "$(dirname "$bat_link")"
        ln -sfn ../../theme/current/bat/Custom.tmTheme "$bat_link"
    fi
}

pick() {
    local config="$1" prompt="$2" choice
    shift 2
    choice="$(printf '%s\n' "$@" | rofi -dmenu -i -p "$prompt" -config "$config")" || return 0
    printf '%s' "$choice"
}

reload_all() {
    command -v hyprctl >/dev/null 2>&1 && hyprctl reload >/dev/null 2>&1 || true
    local pids
    pids="$(pgrep -x kitty || true)"
    [[ -n "$pids" ]] && kill -USR1 $pids 2>/dev/null || true
    [[ -x "$CFG/waybar/launch.sh" ]] && "$CFG/waybar/launch.sh" >/dev/null 2>&1 || true
}

current_theme() { basename "$(readlink -f "${LINKS[0]}")"; }
current_layout() { basename "$(readlink -f "${LINKS[1]}")" .jsonc; }

warn() {
    printf 'theme.sh: %s\n' "$1" >&2
    notify-send "Theme" "$1" >/dev/null 2>&1 || true
}

WALL_DIR=""
WALL_FILES=()
collect_wallpapers() {
    local dir="$1" f
    WALL_DIR="$dir"
    WALL_FILES=()
    [[ -d "$dir" ]] || return 0
    for f in "$dir"/*; do
        [[ -f "$f" ]] || continue
        case "$f" in
            *.jpg|*.jpeg|*.png|*.webp) WALL_FILES+=("$(basename "$f")") ;;
        esac
    done
}

# Apply a random wallpaper from a theme's own wallpapers only.
# Themes without wallpapers keep whatever is currently displayed.
random_wallpaper_for() {
    local theme="$1" file
    collect_wallpapers "$THEMES/$theme/wallpapers"
    ((${#WALL_FILES[@]})) || return 0
    file="${WALL_FILES[RANDOM % ${#WALL_FILES[@]}]}"

    if ! command -v awww >/dev/null 2>&1; then
        warn "awww not found; wallpaper not changed"
        return 1
    fi
    if ! pgrep -x awww-daemon >/dev/null 2>&1; then
        if ! command -v awww-daemon >/dev/null 2>&1; then
            warn "awww-daemon not found; wallpaper not changed"
            return 1
        fi
        awww-daemon >/dev/null 2>&1 &
        sleep 0.5
    fi
    if ! awww img "$WALL_DIR/$file" --transition-type random --transition-fps 100; then
        warn "Could not set wallpaper to $file"
        return 1
    fi
}

cmd_init() {
    ensure_pointers
    printf 'color scheme: %s\nwaybar layout: %s\n' "$(current_theme)" "$(current_layout)"
}

cmd_colors() {
    ensure_pointers
    local choice="${1:-}"
    if [[ -z "$choice" ]]; then
        local -a names=()
        local d
        for d in "$THEMES"/*/; do
            [[ -d "$d" ]] && names+=("$(basename "$d")")
        done
        choice="$(pick "$ROFI_LIST" "Color Scheme" "${names[@]}")"
    fi
    [[ -n "$choice" ]] || return 0
    if [[ ! -d "$THEMES/$choice" ]]; then
        notify-send "Theme" "Color scheme '$choice' not found" >/dev/null 2>&1 || true
        return 1
    fi
    ln -sfn "../themes/colorSchemes/$choice" "${LINKS[0]}"
    printf '%s\n' "$choice" > "$CFG/theme/lastColorScheme"
    if ! random_wallpaper_for "$choice"; then
        printf 'theme.sh: continuing without wallpaper change\n' >&2
    fi
    # bat caches its themes, so refresh the cache after the pointer changes.
    if command -v bat >/dev/null 2>&1; then
        bat cache --build >/dev/null 2>&1 || warn "bat cache rebuild failed"
    fi
    reload_all
    if [[ "$XDG_CURRENT_DESKTOP" == *"sway"* ]]; then
	    swaymsg reload
    fi
    notify-send "Theme" "Color scheme: $choice" >/dev/null 2>&1 || true
    printf 'color scheme: %s\n' "$choice"
}

cmd_wallpaper() {
    ensure_pointers
    local theme choice
    theme="$(current_theme)"
    collect_wallpapers "$THEMES/$theme/wallpapers"
    if ((${#WALL_FILES[@]} == 0)) && [[ -d "$THEMES/.wallpapers" ]]; then
        collect_wallpapers "$THEMES/.wallpapers"
    fi
    if ((${#WALL_FILES[@]} == 0)); then
        warn "No wallpapers found for '$theme'"
        return 0
    fi
    choice="$(pick "$ROFI_WALL" "Wallpaper" "${WALL_FILES[@]}")"
    [[ -n "$choice" ]] || return 0
    awww img "$WALL_DIR/$choice" --transition-type random --transition-fps 100
}

cmd_layout() {
    ensure_pointers
    local choice="${1:-}"
    if [[ -z "$choice" ]]; then
        local -a names=()
        local f
        for f in "$LAYOUTS"/*.jsonc; do
            [[ -f "$f" ]] && names+=("$(basename "$f" .jsonc)")
        done
        choice="$(pick "$ROFI_LIST" "Waybar Layout" "${names[@]}")"
    fi
    [[ -n "$choice" ]] || return 0
    if [[ ! -f "$LAYOUTS/$choice.jsonc" ]]; then
        notify-send "Waybar" "Layout '$choice' not found" >/dev/null 2>&1 || true
        return 1
    fi
    if [[ ! -f "$STYLES/$choice.jsonc.css" ]]; then
        notify-send "Waybar" "No stylesheet for layout '$choice'" >/dev/null 2>&1 || true
        return 1
    fi
    ln -sfn "layouts/$choice.jsonc" "${LINKS[1]}"
    ln -sfn "styles/$choice.jsonc.css" "${LINKS[2]}"
    printf '%s\n' "$choice" > "$CFG/theme/lastLayout"
    reload_all
    notify-send "Waybar" "Layout: $choice" >/dev/null 2>&1 || true
    printf 'waybar layout: %s\n' "$choice"
}

cmd_status() {
    ensure_pointers
    printf 'color scheme: %s\nwaybar layout: %s\n' "$(current_theme)" "$(current_layout)"
}

cmd_menu() {
    local choice
    choice="$(pick "$ROFI_LIST" "Customize" "Wallpaper" "Color Scheme" "Waybar Layout")"
    case "$choice" in
        Wallpaper) cmd_wallpaper ;;
        "Color Scheme") cmd_colors ;;
        "Waybar Layout") cmd_layout ;;
    esac
}

case "${1:-menu}" in
    init) shift; cmd_init "$@" ;;
    colors|color) shift; cmd_colors "$@" ;;
    wallpaper|wall) shift; cmd_wallpaper "$@" ;;
    layout) shift; cmd_layout "$@" ;;
    status) shift; cmd_status "$@" ;;
    menu|*) cmd_menu ;;
esac

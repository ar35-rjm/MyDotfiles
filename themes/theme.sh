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
PALETTES="$CFG/themes/palettes"
THUMBNAILER="$CFG/themes/thumbnail.sh"
ROFI_LIST="$CFG/rofi/menus/list.rasi"
ROFI_TILES="$CFG/rofi/menus/tiles.rasi"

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

    # installation.sh makes this a link into the clone; create the folder it points to, too.
    mkdir -p "$(readlink -m "$CFG/theme")"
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

# -theme, not -config: -config layers the file over rofi's built-in light theme, which shows
# through wherever the file leaves something unset.
pick() {
    local theme="$1" prompt="$2" choice
    shift 2
    choice="$(printf '%s\n' "$@" | rofi -dmenu -i -p "$prompt" -theme "$theme")" || return 0
    printf '%s' "$choice"
}

# Print one row for pick_tiles: the value to return, its caption, and what to draw (a palette
# file, a wallpaper, or both; see thumbnail.sh). rofi caches tiles by this string, so it carries
# the modification times: an edited palette or a replaced wallpaper gets a fresh tile.
tile_row() {
    local value="$1" caption="$2" palette="$3" wallpaper="$4" stamp
    stamp="$(stat -Lc %Y "$THUMBNAILER" ${palette:+"$palette"} ${wallpaper:+"$wallpaper"})"
    printf '%s\0display\x1f%s\x1ficon\x1fthumbnail://%s:%s:%s\n' \
        "$value" "$caption" "${stamp//$'\n'/-}" "$palette" "$wallpaper"
}

# Like pick, but shows the tile_row rows on stdin as an image grid. The window shrinks to fit
# when there are few tiles. Tile widths must be multiples of 32 to divide evenly into 16:9.
# Usage: ... | pick_tiles <prompt> <tile width> <max columns> <max lines> <number of tiles>
pick_tiles() {
    local prompt="$1" tile="$2" columns="$3" lines="$4" count="$5" width scrollbar=false choice
    ((count >= columns)) || columns=$count
    # 32px per column is the tile's padding, border and gap; the other 32px frame the grid.
    width=$((columns * (tile + 32) + 32))
    if ((count > columns * lines)); then
        scrollbar=true
        width=$((width + 16))
    else
        lines=$(((count + columns - 1) / columns))
    fi
    command -v magick >/dev/null 2>&1 || warn "ImageMagick not found; tiles have no images"
    choice="$(rofi -dmenu -i -no-custom -p "$prompt" -theme "$ROFI_TILES" \
        -theme-str "window { width: ${width}px; }" \
        -theme-str "listview { columns: $columns; lines: $lines; scrollbar: $scrollbar; }" \
        -theme-str "element-icon { size: ${tile}px; } thumb { margin: -$((tile * 7 / 32))px 0px; }" \
        -preview-cmd "\"$THUMBNAILER\" \"{input}\" \"{output}\"")" || return 0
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

# Apply a theme's first wallpaper, the one shown on its tile in the color scheme picker.
# Themes without wallpapers keep whatever is currently displayed.
first_wallpaper_for() {
    local theme="$1" file
    collect_wallpapers "$THEMES/$theme/wallpapers"
    ((${#WALL_FILES[@]})) || return 0
    file="${WALL_FILES[0]}"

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

# At the first login awww has no last wallpaper to restore, so show the theme's first one.
# launch.sh runs this on every start; after that first time it does nothing.
cmd_first_login() {
    local cache="${XDG_CACHE_HOME:-$HOME/.cache}" shown=""
    command -v awww >/dev/null 2>&1 || return 0
    ! compgen -G "$cache/awww/*/*" >/dev/null || return 0
    mkdir -p "$cache" # awww does not create it, and then forgets the wallpaper

    # The session is starting awww-daemon at this very moment, and a second one would crash.
    for _ in {1..20}; do
        shown="$(awww query 2>/dev/null || true)"
        [[ -z "$shown" ]] || break
        sleep 0.25
    done
    [[ "$shown" == *image:* ]] || first_wallpaper_for "$(current_theme)"
}

# One pick_tiles row per color scheme, showing its first wallpaper. catppuccinMocha is captioned
# "Catppuccin Mocha", and the current scheme gets a check mark.
color_rows() {
    local current name caption palette wallpaper
    current="$(current_theme)"
    for name in "$@"; do
        caption="${name^}"
        while [[ "$caption" =~ ^(.*[[:lower:]])([[:upper:][:digit:]].*)$ ]]; do
            caption="${BASH_REMATCH[1]} ${BASH_REMATCH[2]}"
        done
        [[ "$name" != "$current" ]] || caption="✓ $caption"
        palette="$PALETTES/$name.pal"
        [[ -f "$palette" ]] || palette=""
        collect_wallpapers "$THEMES/$name/wallpapers"
        wallpaper="${WALL_FILES[0]:-}"
        tile_row "$name" "$caption" "$palette" "${wallpaper:+$WALL_DIR/$wallpaper}"
    done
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
        choice="$(color_rows "${names[@]}" | pick_tiles "Color Scheme" 224 4 3 "${#names[@]}")"
    fi
    [[ -n "$choice" ]] || return 0
    if [[ ! -d "$THEMES/$choice" ]]; then
        notify-send "Theme" "Color scheme '$choice' not found" >/dev/null 2>&1 || true
        return 1
    fi
    ln -sfn "../themes/colorSchemes/$choice" "${LINKS[0]}"
    printf '%s\n' "$choice" > "$CFG/theme/lastColorScheme"
    if ! first_wallpaper_for "$choice"; then
        printf 'theme.sh: continuing without wallpaper change\n' >&2
    fi
    # bat caches its themes, so refresh the cache after the pointer changes.
    if command -v bat >/dev/null 2>&1; then
        bat cache --build >/dev/null 2>&1 || warn "bat cache rebuild failed"
    fi
    reload_all
    # Started from a console, Sway leaves XDG_CURRENT_DESKTOP empty.
    if [[ "${XDG_CURRENT_DESKTOP:-${SWAYSOCK:+sway}}" == *"sway"* ]]; then
	    swaymsg reload
    fi
    notify-send --transient "Theme" "Color scheme: $choice" >/dev/null 2>&1 || true
    printf 'color scheme: %s\n' "$choice"
}

cmd_wallpaper() {
    ensure_pointers
    local theme choice f
    theme="$(current_theme)"
    collect_wallpapers "$THEMES/$theme/wallpapers"
    if ((${#WALL_FILES[@]} == 0)) && [[ -d "$THEMES/.wallpapers" ]]; then
        collect_wallpapers "$THEMES/.wallpapers"
    fi
    if ((${#WALL_FILES[@]} == 0)); then
        warn "No wallpapers found for '$theme'"
        return 0
    fi
    choice="$(for f in "${WALL_FILES[@]}"; do tile_row "$f" "${f%.*}" "" "$WALL_DIR/$f"; done |
        pick_tiles "Wallpaper" 320 3 2 "${#WALL_FILES[@]}")"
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
    notify-send --transient "Waybar" "Layout: $choice" >/dev/null 2>&1 || true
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
    first-login) cmd_first_login ;;
    menu|*) cmd_menu ;;
esac

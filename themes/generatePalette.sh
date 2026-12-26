#!/usr/bin/env bash
# Generate the app-specific color files for every theme from themes/palettes/<name>.pal.
# This is the only place palette values are authored; the generated files are disposable.
set -euo pipefail

BASE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SPEC_DIR="$BASE/palettes"
OUT_DIR="$BASE/colorSchemes"
BAT_TEMPLATE="$BASE/templates/Custom.tmTheme"
KEYS=(bg0 bg1 bg2 bg3 bg4 blue orange yellow green aqua red purple grey0 grey1 grey2 fg)

shopt -s nullglob
specs=("$SPEC_DIR"/*.pal)
if ((${#specs[@]} == 0)); then
    echo "No palette specs found in $SPEC_DIR" >&2
    exit 1
fi

for spec in "${specs[@]}"; do
    name="$(basename "$spec" .pal)"
    declare -A C=()
    while IFS='=' read -r key value; do
        key="${key//[[:space:]]/}"
        value="${value//[[:space:]]/}"
        [[ -z "$key" || "$key" == \#* ]] && continue
        if [[ ! "$value" =~ ^[0-9a-fA-F]{6}$ ]]; then
            echo "Invalid color '$value' for $key in $spec (expected 6 hex digits)" >&2
            exit 1
        fi
        C["$key"]="${value,,}"
    done < "$spec"

    for key in "${KEYS[@]}"; do
        if [[ -z "${C[$key]:-}" ]]; then
            echo "Missing '$key' in $spec" >&2
            exit 1
        fi
    done

    dir="$OUT_DIR/$name"
    mkdir -p "$dir/hypr" "$dir/kitty" "$dir/waybar" "$dir/rofi" "$dir/sway" "$dir/bat"

    # hyprlock variables. Greys get an alpha channel, like the original palettes.
    {
        echo "## $name — generated from themes/palettes/$name.pal; do not edit by hand"
        for key in "${KEYS[@]}"; do
            if [[ "$key" == grey* ]]; then
                printf '$%s = rgba(%see)\n' "$key" "${C[$key]}"
            else
                printf '$%s = rgb(%s)\n' "$key" "${C[$key]}"
            fi
        done
    } > "$dir/hypr/colors.conf"

    # Hyprland: a Lua table of plain hex values, so style.lua can add its own opacity.
    {
        echo "-- $name — generated from themes/palettes/$name.pal; do not edit by hand"
        echo 'return {'
        for key in "${KEYS[@]}"; do
            printf '    %s = "%s",\n' "$key" "${C[$key]}"
        done
        echo '}'
    } > "$dir/hypr/colors.lua"

    # Kitty: 16 ANSI slots derived from the same palette.
    {
        echo "## $name — generated from themes/palettes/$name.pal; do not edit by hand"
        printf 'background %s\n' "#${C[bg0]}"
        printf 'foreground %s\n' "#${C[fg]}"
        printf 'cursor %s\n' "#${C[fg]}"
        printf 'selection_foreground %s\n' "#${C[fg]}"
        printf 'selection_background %s\n' "#${C[bg4]}"
        echo
        echo '# black / bright black'
        printf 'color0  #%s\ncolor8  #%s\n' "${C[bg2]}" "${C[bg4]}"
        echo '# red'
        printf 'color1  #%s\ncolor9  #%s\n' "${C[red]}" "${C[red]}"
        echo '# green'
        printf 'color2  #%s\ncolor10 #%s\n' "${C[green]}" "${C[green]}"
        echo '# yellow'
        printf 'color3  #%s\ncolor11 #%s\n' "${C[yellow]}" "${C[yellow]}"
        echo '# blue'
        printf 'color4  #%s\ncolor12 #%s\n' "${C[blue]}" "${C[blue]}"
        echo '# magenta'
        printf 'color5  #%s\ncolor13 #%s\n' "${C[purple]}" "${C[purple]}"
        echo '# cyan'
        printf 'color6  #%s\ncolor14 #%s\n' "${C[aqua]}" "${C[aqua]}"
        echo '# white'
        printf 'color7  #%s\ncolor15 #%s\n' "${C[fg]}" "ffffff"
    } > "$dir/kitty/colors.conf"

    # Waybar CSS variables.
    {
        echo "/* $name — generated from themes/palettes/$name.pal; do not edit by hand */"
        for key in "${KEYS[@]}"; do
            printf '@define-color %s #%s;\n' "$key" "${C[$key]}"
        done
    } > "$dir/waybar/colors.css"

    # Rofi: six named roles mapped onto the palette.
    {
        echo "/* $name — generated from themes/palettes/$name.pal; do not edit by hand */"
        echo '* {'
        printf '    background:     #%sFF;\n' "${C[bg0]}"
        printf '    background-alt: #%sFF;\n' "${C[bg2]}"
        printf '    foreground:     #%sFF;\n' "${C[fg]}"
        printf '    selected:       #%sFF;\n' "${C[blue]}"
        printf '    active:         #%sFF;\n' "${C[green]}"
        printf '    urgent:         #%sFF;\n' "${C[red]}"
        echo '}'
    } > "$dir/rofi/colors.rasi"

    # Sway variables (set syntax), for the sway module that sources them.
    {
        echo "## $name — generated from themes/palettes/$name.pal; do not edit by hand"
        for key in "${KEYS[@]}"; do
            printf 'set $%s #%s\n' "$key" "${C[$key]}"
        done
    } > "$dir/sway/colors.conf"

    # Bat: recolor the tracked Custom.tmTheme template with this palette.
    # The mapping keeps the template's syntax scopes and font styles intact.
    sed \
        -e "s/#282A36/#${C[bg0]^^}/g" \
        -e "s/#97979B/#${C[grey1]^^}/g" \
        -e "s/#F8F8F2/#${C[fg]^^}/g" \
        -e "s/#686868/#${C[grey0]^^}/g" \
        -e "s/#000000/#${C[bg1]^^}/g" \
        -e "s/#57C7FF/#${C[blue]^^}/g" \
        -e "s/#F3F99D/#${C[yellow]^^}/g" \
        -e "s/#F1F1F0/#${C[fg]^^}/g" \
        -e "s/#5AF78E/#${C[green]^^}/g" \
        -e "s/#FF5C57/#${C[red]^^}/g" \
        -e "s/#9AEDFE/#${C[aqua]^^}/g" \
        -e "s/#FF6AC1/#${C[purple]^^}/g" \
        "$BAT_TEMPLATE" > "$dir/bat/Custom.tmTheme"

    unset C
done

echo "Generated $((${#specs[@]})) themes in $OUT_DIR"

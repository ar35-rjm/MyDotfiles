# My dotfiles

Arch Linux rice for **Hyprland** and **Sway**, with a single theme manager shared by Hyprland, hyprlock, Sway, kitty, Waybar and Rofi.

## Screenshots

<!-- SCREENSHOTS: put your images in screenshots/ using the filenames below, then delete the HTML comment markers around the image lines to display them here. -->

<!--
![Desktop](screenshots/desktop.png)
![Rofi launcher](screenshots/rofi.png)
![Waybar](screenshots/waybar.png)
![Hyprlock](screenshots/hyprlock.png)
-->

<!-- SCREENSHOTS END -->

<!--Suggested filenames: `desktop.png`, `rofi.png`, `waybar.png`, `hyprlock.png`.-->

<!--### Hyprland-->
### Sway
![Desktop](screenshots/sway/desktop.png)
![Rofi launcher](screenshots/sway/rofi.png)


## Installation

```bash
git clone https://github.com/ar35-rjm/MyDotfiles
cd MyDotfiles
./installation.sh
```

The installation script backs up any existing config files before replacing them with the ones from this repo, then creates the local theme pointers (see below).

## Window managers

- **Hyprland** — `hypr/` (Lua config modules in `hypr/hyprland/`, lock and idle in `hyprlock.conf` / `hypridle.conf`)
- **Sway** — `sway/` (modules in `sway/modules/`)

## Theme management

One command switches everything:

```bash
~/.config/themes/theme.sh colors [theme-name]     # rofi picker if no name
~/.config/themes/theme.sh wallpaper               # from the active theme (or shared fallback)
~/.config/themes/theme.sh layout [layout-name]    # waybar layout + matching stylesheet
~/.config/themes/theme.sh status
~/.config/themes/theme.sh init                    # (re)create missing pointers
```

Nothing in the config files is rewritten when you switch. Only three **untracked symlinks** change:

```
~/.config/theme/current        -> ../themes/colorSchemes/<theme>
~/.config/waybar/current.jsonc -> layouts/<layout>.jsonc
~/.config/waybar/current.css   -> styles/<layout>.jsonc.css
```

All apps import through those pointers (`hyprlock.conf`, `kitty.conf`, Waybar's `styles/colors/colors.css`, Rofi's `shared/colors.rasi`, and `sway/modules/style`). The pointers are gitignored and self-healing: `theme.sh init` recreates them from your last choice, falling back to `themes/defaults`.

The old selector scripts (`whatToDo.sh`, `colorSelector.sh`, `wallpaperSelector.sh`, `themeSelector.sh`, `waybarLayoutSelector.sh`) still work as thin wrappers, so existing keybinds keep working.

## Palettes

Each theme has **one source file**: `themes/palettes/<name>.pal`. To add or fix a palette, edit that file and regenerate:

```bash
~/.config/themes/generatePalette.sh
```

This writes the Hyprland, kitty, Waybar, Rofi and Sway color files into `themes/colorSchemes/<name>/`. There are 32 themes, including `gruvbox`, `nord`, `catppuccinMocha`, `catppuccinLatte`, `catppuccinFrappe`, `tokyoNight`, `tokyoNightStorm`, `rosePine`, `rosePineDawn`, `dracula`, `githubDark`, `ayuDark`, `nightfox`, `zenburn` and `synthwave84`.

Wallpapers live in `themes/colorSchemes/<theme>/wallpapers/`; themes without their own wallpapers fall back to the shared `themes/colorSchemes/.wallpapers/` set.

## Notes

- `hypr/hyprland/style.lua` still hardcodes its border-gradient colors; they are not theme-driven.

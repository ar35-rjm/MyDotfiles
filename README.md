# My dotfiles

Arch Linux rice for **Hyprland** and **Sway**, with a single theme manager shared by Hyprland, hyprlock, Sway, kitty, Waybar, Rofi and swaync.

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

It works on a fresh Arch install and on top of an existing setup:

- It lists the programs that are missing and, if you agree, installs them with `pacman`.
- Each config becomes a symlink into this folder, so keep the folder. After a `git pull`, run the script again: it only changes what is new.
- Whatever was in the way is moved to `~/.config/dotfiles_backup/backup_<date>/`. In `bat`, `lazygit`, `slumber`, `xfce4` and `xsettingsd` only the files from this repo are replaced, and the rest of the folder stays yours.
- If something fails halfway, everything goes back to how it was.

To undo the last installation and get your files back:

```bash
./installation.sh --restore
```

Some settings match my laptop, so change them to match yours: the Portuguese keyboard (`sway/modules/input`, `hypr/hyprland/input.lua`), the monitors (`sway/modules/output`, `hypr/hyprland/monitors.lua`) and the backlight device (`swaync/config.json`).

## Window managers

- **Hyprland** — `hypr/` (Lua config modules in `hypr/hyprland/`, lock and idle in `hyprlock.conf` / `hypridle.conf`)
- **Sway** — `sway/` (modules in `sway/modules/`)

## Theme management

One command switches everything:

```bash
~/.config/themes/theme.sh colors [theme-name]     # picker with previews if no name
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

All apps import through those pointers (`hypr/hyprland/style.lua`, `hyprlock.conf`, `kitty.conf`, Waybar's `styles/colors/colors.css`, Rofi's `menus/shared.rasi` and `shared/colors.rasi`, `sway/modules/style` and `swaync/style.css`). The pointers are gitignored and self-healing: `theme.sh init` recreates them from your last choice, falling back to `themes/defaults`.

The old selector scripts (`whatToDo.sh`, `colorSelector.sh`, `wallpaperSelector.sh`, `themeSelector.sh`, `waybarLayoutSelector.sh`) still work as thin wrappers, so existing keybinds keep working.

The app launcher, the pickers above and the power menu share one look, defined in `rofi/menus/`: `shared.rasi`, plus a small file per menu. Preview images are drawn by `themes/thumbnail.sh` (needs ImageMagick) the first time they are shown, then cached by Rofi in `~/.cache/thumbnails/`.

## Waybar layouts

All five work on both Sway and Hyprland, and take their colors from the active theme.

| Layout | Look |
|---|---|
| `full` | Docked to the top edge with everything visible. The line under volume, CPU, memory and battery is a gauge |
| `simple` | A slim rail on the left edge with only the essentials, as icons |
| `smooth` | One floating bar. The current workspace stretches into a pill, and pointing at the volume slides out a slider |
| `gaming` | Separate floating islands with CPU and memory next to the clock |
| `ultraminimal` | A small centered strip that windows can go under |

`full`, `simple` and `smooth` share their module settings (`waybar/modules.jsonc`) and base styles (`waybar/styles/shared.css`), so their own files only hold what makes them different.

`full`, `gaming` and `ultraminimal` show audio bars while something plays. They are drawn by `waybar/cava.sh`, which needs the `cava` package.

## Notifications

`swaync/` holds the notification popups and the panel behind the bell in Waybar. Besides the notifications, the panel has the media player, volume and brightness, and these buttons:

| Button | What it does |
|---|---|
| Mute mic | Mutes the default microphone |
| Stay awake | Stops swayidle and hypridle from dimming, locking or turning off the screen |
| Colors | Opens the color scheme picker |
| Resources | Opens btop |
| Appearance | Opens nwg-look |
| Power | Opens the power menu |

Buttons that open something go through `swaync/scripts/open`, which has the compositor start the program. Programs started by swaync itself would be killed whenever swaync restarts.

## Palettes

Each theme has **one source file**: `themes/palettes/<name>.pal`. To add or fix a palette, edit that file and regenerate:

```bash
~/.config/themes/generatePalette.sh
```

This writes the Hyprland, kitty, Waybar, Rofi and Sway color files into `themes/colorSchemes/<name>/`. There are 32 themes, including `gruvbox`, `nord`, `catppuccinMocha`, `catppuccinLatte`, `catppuccinFrappe`, `tokyoNight`, `tokyoNightStorm`, `rosePine`, `rosePineDawn`, `dracula`, `githubDark`, `ayuDark`, `nightfox`, `zenburn` and `synthwave84`.

Wallpapers live in `themes/colorSchemes/<theme>/wallpapers/`; themes without their own wallpapers fall back to the shared `themes/colorSchemes/.wallpapers/` set. In the color scheme picker, each theme is previewed with its first wallpaper (alphabetically), which is also the one applied when you pick it. Themes without wallpapers show a mock-up in their own colors and leave the current wallpaper alone.

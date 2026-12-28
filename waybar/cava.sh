#!/usr/bin/env bash
# Audio bars for Waybar: prints one line of blocks per frame while something plays, and an empty
# line, which hides the module, after two seconds of silence.
#
# Waybar has a cava module of its own, but the Arch package is built without it.
set -euo pipefail

bars="${1:-12}"
framerate=30
blocks=(▁ ▂ ▃ ▄ ▅ ▆ ▇ █)

command -v cava >/dev/null || exit 0

config="
[general]
bars = $bars
framerate = $framerate
sleep_timer = 5
[input]
method = pulse
[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = $((${#blocks[@]} - 1))
bar_delimiter = 32
"

last="" quiet=$((framerate * 2))
# Waybar stops only this script, so setpriv makes cava stop with it.
while read -ra levels; do
    line=""
    for level in "${levels[@]}"; do line+="${blocks[level]}"; done

    if [[ "${levels[*]}" == *[1-9]* ]]; then
        quiet=0
    elif ((++quiet > framerate * 2)); then
        line=""
    fi
    [[ "$line" == "$last" ]] || echo "$line"
    last="$line"
done < <(exec setpriv --pdeathsig TERM cava -p <(echo "$config") 2>/dev/null)

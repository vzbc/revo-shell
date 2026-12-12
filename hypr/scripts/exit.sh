#!/usr/bin/env bash
set -euo pipefail

signature=${HYPRLAND_INSTANCE_SIGNATURE:-}
display=${WAYLAND_DISPLAY:-}
if [[ -z $signature || -z $display ]]; then
    printf 'No current Hyprland session found.\n' >&2
    exit 1
fi

if ! hyprctl -j instances | jq -e --arg signature "$signature" --arg display "$display" \
    'any(.[]; .instance == $signature and .wl_socket == $display)' >/dev/null; then
    printf 'Hyprland instance does not match the current Wayland display.\n' >&2
    exit 1
fi

response=$(hyprctl -i "$signature" dispatch 'hl.dsp.exit()')
if [[ $response == 'invalid dispatcher' ]]; then
    response=$(hyprctl -i "$signature" dispatch exit)
fi
if [[ $response != ok ]]; then
    printf 'Hyprland exit failed: %s\n' "$response" >&2
    exit 1
fi

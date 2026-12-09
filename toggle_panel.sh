#!/bin/bash

# This script moves a Cinnamon panel between monitors.
#
# Usage:
#   toggle_panel.sh            Toggle between monitor 0 and monitor 1 (original behaviour)
#   toggle_panel.sh right      Cycle to the next monitor, wrapping at the last one
#   toggle_panel.sh left       Cycle to the previous monitor, wrapping at the first one
#   toggle_panel.sh toggle     Same as no argument
#
# "next"/"prev" (and "--right"/"--left"/"--next"/"--prev") are accepted as aliases.

set -euo pipefail

# --- Configuration ---
PANEL_ID="1"
PANEL_POSITION="bottom"
# Number of monitors to cycle through. Override with PANEL_MONITOR_COUNT.
MONITOR_COUNT="${PANEL_MONITOR_COUNT:-2}"
# --- End Configuration ---

usage() {
    echo "Usage: $0 [right|left|toggle]"
    echo "  (no argument)  Toggle between monitor 0 and monitor 1"
    echo "  right          Move to the next monitor, wrapping around"
    echo "  left           Move to the previous monitor, wrapping around"
}

if [ $# -gt 1 ]; then
    echo "Too many arguments: $*" >&2
    usage >&2
    exit 1
fi

ACTION="toggle"
case "${1:-toggle}" in
    toggle)
        ACTION="toggle"
        ;;
    right|next|--right|--next)
        ACTION="next"
        ;;
    left|prev|--left|--prev)
        ACTION="prev"
        ;;
    -h|--help)
        usage
        exit 0
        ;;
    *)
        echo "Unknown argument: $1" >&2
        usage >&2
        exit 1
        ;;
esac

case "$MONITOR_COUNT" in
    ''|*[!0-9]*)
        echo "PANEL_MONITOR_COUNT must be a positive integer, got: $MONITOR_COUNT" >&2
        exit 1
        ;;
esac
if [ "$MONITOR_COUNT" -lt 1 ]; then
    echo "PANEL_MONITOR_COUNT must be at least 1, got: $MONITOR_COUNT" >&2
    exit 1
fi
# Force base 10 so a value such as 08 is not read as octal by arithmetic below.
MONITOR_COUNT=$((10#$MONITOR_COUNT))

# Get the current panel configuration using the CORRECT syntax
# e.g. ['1:0:bottom']
CURRENT_SETTING=$(gsettings get org.cinnamon panels-enabled)

# Find the monitor index of our panel in the setting, e.g. the 0 in ['1:0:bottom'].
# The leading non-digit guard keeps panel 1 from matching panel 11.
CURRENT_MONITOR=""
_PANEL_RE="(^|[^0-9])${PANEL_ID}:([0-9]+):"
if [[ "$CURRENT_SETTING" =~ $_PANEL_RE ]]; then
    CURRENT_MONITOR="${BASH_REMATCH[2]}"
fi

case "$CURRENT_MONITOR" in
    ''|*[!0-9]*)
        echo "Could not find panel $PANEL_ID in: $CURRENT_SETTING" >&2
        exit 1
        ;;
esac

# Normalise in case the stored monitor no longer exists (e.g. a screen was unplugged).
CURRENT_MONITOR=$(( 10#$CURRENT_MONITOR % MONITOR_COUNT ))

case "$ACTION" in
    toggle)
        if [ "$MONITOR_COUNT" -eq 1 ] || [ "$CURRENT_MONITOR" != "0" ]; then
            TARGET_MONITOR=0
        else
            TARGET_MONITOR=1
        fi
        ;;
    next)
        TARGET_MONITOR=$(( (CURRENT_MONITOR + 1) % MONITOR_COUNT ))
        ;;
    prev)
        TARGET_MONITOR=$(( (CURRENT_MONITOR - 1 + MONITOR_COUNT) % MONITOR_COUNT ))
        ;;
esac

PANEL_ON_TARGET="['$PANEL_ID:$TARGET_MONITOR:$PANEL_POSITION']"
gsettings set org.cinnamon panels-enabled "$PANEL_ON_TARGET"

case "$TARGET_MONITOR" in
    0)
        notify-send "Panel Moved" "Panel is now on the primary monitor" -i display
        ;;
    1)
        notify-send "Panel Moved" "Panel is now on the secondary monitor" -i display
        ;;
    *)
        notify-send "Panel Moved" "Panel is now on monitor $TARGET_MONITOR" -i display
        ;;
esac

#!/bin/bash

# Move a Cinnamon panel between monitors, and turn this script's desktop
# notifications on or off.
#
# Usage:
#   toggle_panel.sh            Toggle between monitor 0 and monitor 1
#   toggle_panel.sh right      Cycle to the next monitor, wrapping around
#   toggle_panel.sh left       Cycle to the previous monitor, wrapping around
#   toggle_panel.sh toggle     Same as no argument
#   toggle_panel.sh --notifications on       Persistently enable notifications
#   toggle_panel.sh --notifications off      Persistently disable notifications
#   toggle_panel.sh --notifications toggle   Flip the current setting
#   toggle_panel.sh --notifications status   Print "enabled" or "disabled"
#   toggle_panel.sh --help                   Show this help
#
# "right" always means the next monitor index and "left" the previous one;
# there is no actual left/right geometry involved.
#
# The notification setting is stored in
#   ${XDG_STATE_HOME:-$HOME/.local/state}/panel-toggler/notifications
# The file is only created once the setting changes; when it is absent,
# notifications are enabled. Changing the setting always shows a
# confirmation toast, including when disabling.

set -euo pipefail

# --- Configuration ---
PANEL_ID="${PANEL_ID:-1}"
PANEL_POSITION="${PANEL_POSITION:-bottom}"
# Number of monitors to cycle through. Override with PANEL_MONITOR_COUNT.
MONITOR_COUNT="${PANEL_MONITOR_COUNT:-2}"
NOTIFY_ICON="${NOTIFY_ICON:-display}"

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/panel-toggler"
NOTIFICATIONS_FILE="$STATE_DIR/notifications"
# --- End Configuration ---

usage() {
    echo "Usage: $0 [right|left|toggle] [--notifications on|off|toggle|status]"
    echo "  (no argument)                        Toggle between monitor 0 and monitor 1"
    echo "  right                                Move to the next monitor, wrapping around"
    echo "  left                                 Move to the previous monitor, wrapping around"
    echo "  --notifications on|off|toggle|status Persistently set the notification setting"
    echo "  -h, --help                           Show this help"
}

die() {
    echo "toggle_panel.sh: $*" >&2
    exit 1
}

usage_error() {
    echo "toggle_panel.sh: $*" >&2
    echo >&2
    usage >&2
    exit 2
}

# Send a toast even if notifications are currently disabled. Used for the
# confirmation shown when the setting itself changes.
send_toast() {
    command -v notify-send >/dev/null 2>&1 || return 0
    notify-send "$@" >/dev/null 2>&1 || true
}

notifications_enabled() {
    local value=""
    if [ -r "$NOTIFICATIONS_FILE" ]; then
        value=$(<"$NOTIFICATIONS_FILE")
        value="${value//[[:space:]]/}"
    fi
    [ "$value" != "off" ]
}

# Send a toast only when notifications have not been turned off.
notify_if_enabled() {
    notifications_enabled || return 0
    send_toast "$@"
}

write_notifications_state() {
    local value="$1"
    mkdir -p "$STATE_DIR" || die "cannot create $STATE_DIR"
    printf '%s\n' "$value" > "$NOTIFICATIONS_FILE" || die "cannot write $NOTIFICATIONS_FILE"
}

set_notifications() {
    local target="$1"

    write_notifications_state "$target"
    if [ "$target" = "on" ]; then
        send_toast "Notifications Enabled" \
            "Panel toggler will show desktop notifications" -i "$NOTIFY_ICON"
    else
        send_toast "Notifications Disabled" \
            "Panel toggler will move the panel silently" -i "$NOTIFY_ICON"
    fi
}

toggle_notifications() {
    if notifications_enabled; then
        set_notifications off
    else
        set_notifications on
    fi
}

print_notifications_status() {
    if notifications_enabled; then
        echo "enabled"
    else
        echo "disabled"
    fi
}

handle_notifications_action() {
    case "$1" in
        on|off)
            set_notifications "$1"
            ;;
        toggle)
            toggle_notifications
            ;;
        status)
            print_notifications_status
            ;;
        *)
            usage_error "invalid --notifications value: $1 (expected on, off, toggle or status)"
            ;;
    esac
}

move_panel() {
    local action="$1"

    command -v gsettings >/dev/null 2>&1 || die "gsettings not found (is Cinnamon installed?)"

    local current_setting
    current_setting=$(gsettings get org.cinnamon panels-enabled 2>/dev/null) \
        || die "could not read org.cinnamon panels-enabled"

    # Find the monitor index of our panel in the setting, e.g. the 0 in
    # ['1:0:bottom']. The leading non-digit guard keeps panel 1 from
    # matching panel 11.
    local current_monitor=""
    local panel_re="(^|[^0-9])${PANEL_ID}:([0-9]+):"
    if [[ "$current_setting" =~ $panel_re ]]; then
        current_monitor="${BASH_REMATCH[2]}"
    fi

    case "$current_monitor" in
        ''|*[!0-9]*)
            die "could not find panel $PANEL_ID in: $current_setting"
            ;;
    esac

    case "$MONITOR_COUNT" in
        ''|*[!0-9]*)
            die "PANEL_MONITOR_COUNT must be a positive integer, got: $MONITOR_COUNT"
            ;;
    esac
    if [ "$MONITOR_COUNT" -lt 1 ]; then
        die "PANEL_MONITOR_COUNT must be at least 1, got: $MONITOR_COUNT"
    fi

    # Force base 10 so a value such as 08 is not read as octal, and normalise
    # in case the stored monitor no longer exists (e.g. a screen was unplugged).
    current_monitor=$((10#$current_monitor % MONITOR_COUNT))

    local target_monitor
    case "$action" in
        toggle)
            if [ "$MONITOR_COUNT" -eq 1 ] || [ "$current_monitor" != "0" ]; then
                target_monitor=0
            else
                target_monitor=1
            fi
            ;;
        next)
            target_monitor=$(( (current_monitor + 1) % MONITOR_COUNT ))
            ;;
        prev)
            target_monitor=$(( (current_monitor - 1 + MONITOR_COUNT) % MONITOR_COUNT ))
            ;;
    esac

    gsettings set org.cinnamon panels-enabled "['$PANEL_ID:$target_monitor:$PANEL_POSITION']" \
        || die "could not move the panel to monitor $target_monitor"

    case "$target_monitor" in
        0)
            notify_if_enabled "Panel Moved" "Panel is now on the primary monitor" -i "$NOTIFY_ICON"
            ;;
        1)
            notify_if_enabled "Panel Moved" "Panel is now on the secondary monitor" -i "$NOTIFY_ICON"
            ;;
        *)
            notify_if_enabled "Panel Moved" "Panel is now on monitor $target_monitor" -i "$NOTIFY_ICON"
            ;;
    esac
}

main() {
    local action="toggle"
    local move_arg_given=0
    local notifications_action=""

    while [ $# -gt 0 ]; do
        case "$1" in
            toggle)
                action="toggle"
                move_arg_given=1
                shift
                ;;
            right|next|--right|--next)
                action="next"
                move_arg_given=1
                shift
                ;;
            left|prev|--left|--prev)
                action="prev"
                move_arg_given=1
                shift
                ;;
            --notifications)
                [ $# -ge 2 ] || usage_error "--notifications needs a value (on, off, toggle or status)"
                notifications_action="$2"
                shift 2
                ;;
            --notifications=*)
                notifications_action="${1#*=}"
                shift
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                usage_error "Unknown argument: $1"
                ;;
        esac
    done

    if [ -n "$notifications_action" ] && [ "$move_arg_given" -eq 1 ]; then
        usage_error "--notifications cannot be combined with a move argument"
    fi

    if [ -n "$notifications_action" ]; then
        handle_notifications_action "$notifications_action"
    else
        move_panel "$action"
    fi
}

main "$@"

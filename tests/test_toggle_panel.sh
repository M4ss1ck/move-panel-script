#!/bin/bash

# Tests for toggle_panel.sh and its wrappers, using mocked gsettings/notify-send.
# The mocks keep state in a temp file, so the real panel configuration is untouched.

set -u

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

mkdir -p "$TMP_DIR/bin" "$TMP_DIR/state"
export MOCK_STATE_FILE="$TMP_DIR/state/panels-enabled"
export MOCK_CALL_LOG="$TMP_DIR/state/calls.log"
export MOCK_NOTIFY_LOG="$TMP_DIR/state/notify.log"
# Keep the notification setting inside the temp dir, never the real state home.
export XDG_STATE_HOME="$TMP_DIR/state-home"
touch "$MOCK_CALL_LOG" "$MOCK_NOTIFY_LOG"

cat > "$TMP_DIR/bin/gsettings" <<'EOF'
#!/bin/bash
if [ "$1" = "get" ]; then
    # Builtin-only read, so the mock works in the restricted-PATH cases below.
    while IFS= read -r line || [ -n "$line" ]; do
        printf '%s' "$line"
    done < "$MOCK_STATE_FILE"
elif [ "$1" = "set" ]; then
    printf '%s\n' "$4" > "$MOCK_STATE_FILE"
    printf 'set %s %s %s\n' "$2" "$3" "$4" >> "$MOCK_CALL_LOG"
else
    echo "mock gsettings: unexpected args: $*" >&2
    exit 1
fi
EOF

cat > "$TMP_DIR/bin/notify-send" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >> "$MOCK_NOTIFY_LOG"
EOF

chmod +x "$TMP_DIR/bin/gsettings" "$TMP_DIR/bin/notify-send"
export PATH="$TMP_DIR/bin:$PATH"

PASS=0
FAIL=0

# run_case <description> <start monitor> <monitor count> <expected monitor> <command...>
run_case() {
    local description="$1" start_monitor="$2" monitor_count="$3" expected_monitor="$4"
    shift 4
    printf "['1:%s:bottom']\n" "$start_monitor" > "$MOCK_STATE_FILE"
    : > "$MOCK_CALL_LOG"
    PANEL_MONITOR_COUNT="$monitor_count" "$@" >/dev/null 2>&1
    local status=$?
    local actual
    actual=$(cat "$MOCK_STATE_FILE")
    local expected_setting="['1:$expected_monitor:bottom']"
    if [ "$status" -eq 0 ] && [ "$actual" = "$expected_setting" ]; then
        PASS=$((PASS + 1))
        echo "ok   - $description"
    else
        FAIL=$((FAIL + 1))
        echo "FAIL - $description (exit=$status, expected $expected_setting, got $actual)"
    fi
}

# check_eq <description> <expected> <actual>
check_eq() {
    if [ "$2" = "$3" ]; then
        PASS=$((PASS + 1))
        echo "ok   - $1"
    else
        FAIL=$((FAIL + 1))
        echo "FAIL - $1 (expected [$2], got [$3])"
    fi
}

reset_notifications() {
    rm -rf "$XDG_STATE_HOME"
    : > "$MOCK_NOTIFY_LOG"
}

toast_lines() {
    wc -l < "$MOCK_NOTIFY_LOG" | tr -d ' '
}

notifications_value() {
    cat "$XDG_STATE_HOME/panel-toggler/notifications" 2>/dev/null || echo "<missing>"
}

MAIN="$REPO_ROOT/toggle_panel.sh"
RIGHT="$REPO_ROOT/move_panel_right.sh"
LEFT="$REPO_ROOT/move_panel_left.sh"

# No-argument toggle: original behaviour, monitor 0 <-> monitor 1.
run_case "no-arg toggles 0 -> 1"            0 2 1 "$MAIN"
run_case "no-arg toggles 1 -> 0"            1 2 0 "$MAIN"
run_case "toggle toggles 0 -> 1"            0 2 1 "$MAIN" toggle

# right: next index, wrapping at the end.
run_case "right moves 0 -> 1"               0 2 1 "$MAIN" right
run_case "right wraps 1 -> 0 (2 monitors)"   1 2 0 "$MAIN" right
run_case "right wraps 2 -> 0 (3 monitors)"   2 3 0 "$MAIN" right
run_case "right moves 1 -> 2 (3 monitors)"   1 3 2 "$MAIN" right

# left: previous index, wrapping at the start.
run_case "left moves 1 -> 0"                 1 2 0 "$MAIN" left
run_case "left wraps 0 -> 1 (2 monitors)"    0 2 1 "$MAIN" left
run_case "left wraps 0 -> 2 (3 monitors)"    0 3 2 "$MAIN" left
run_case "left moves 2 -> 1 (3 monitors)"    2 3 1 "$MAIN" left

# Aliases.
run_case "next alias moves 0 -> 1"           0 2 1 "$MAIN" next
run_case "prev alias moves 1 -> 0"           1 2 0 "$MAIN" prev
run_case "--right alias moves 0 -> 1"        0 2 1 "$MAIN" --right
run_case "--left alias moves 1 -> 0"         1 2 0 "$MAIN" --left

# Wrappers used for keyboard shortcuts.
run_case "move_panel_right.sh moves 0 -> 1"  0 2 1 "$RIGHT"
run_case "move_panel_right.sh wraps 1 -> 0"  1 2 0 "$RIGHT"
run_case "move_panel_left.sh moves 1 -> 0"   1 2 0 "$LEFT"
run_case "move_panel_left.sh wraps 0 -> 1"   0 2 1 "$LEFT"

# gsettings output variants still parse: "@as [...]" prefix and double quotes.
printf "@as ['1:0:bottom']\n" > "$MOCK_STATE_FILE"
"$MAIN" right >/dev/null 2>&1
if [ "$(cat "$MOCK_STATE_FILE")" = "['1:1:bottom']" ]; then
    PASS=$((PASS + 1))
    echo "ok   - parses @as-prefixed setting"
else
    FAIL=$((FAIL + 1))
    echo "FAIL - @as-prefixed setting: got $(cat "$MOCK_STATE_FILE")"
fi

printf '["1:1:bottom"]\n' > "$MOCK_STATE_FILE"
"$MAIN" left >/dev/null 2>&1
if [ "$(cat "$MOCK_STATE_FILE")" = "['1:0:bottom']" ]; then
    PASS=$((PASS + 1))
    echo "ok   - parses double-quoted setting"
else
    FAIL=$((FAIL + 1))
    echo "FAIL - double-quoted setting: got $(cat "$MOCK_STATE_FILE")"
fi

# --- Notification setting ---------------------------------------------------

reset_notifications
check_eq "notifications enabled by default" "enabled" "$("$MAIN" --notifications status)"
check_eq "no state file before setting changes" "<missing>" "$(notifications_value)"

reset_notifications
printf "['1:0:bottom']\n" > "$MOCK_STATE_FILE"
"$MAIN" --notifications off >/dev/null 2>&1
check_eq "off is persisted" "off" "$(notifications_value)"
check_eq "disabling still shows a confirmation toast" "1" "$(toast_lines)"
if grep -q "Notifications Disabled" "$MOCK_NOTIFY_LOG"; then
    check_eq "confirmation toast title" "yes" "yes"
else
    check_eq "confirmation toast title" "yes" "no"
fi

"$MAIN" right >/dev/null 2>&1
check_eq "panel still moves while notifications are off" "['1:1:bottom']" "$(cat "$MOCK_STATE_FILE")"
check_eq "no toast while notifications are off" "1" "$(toast_lines)"

"$MAIN" --notifications on >/dev/null 2>&1
check_eq "on is persisted" "on" "$(notifications_value)"
check_eq "enabling shows a confirmation toast" "2" "$(toast_lines)"

"$MAIN" left >/dev/null 2>&1
check_eq "panel moves again after enabling" "['1:0:bottom']" "$(cat "$MOCK_STATE_FILE")"
check_eq "toast returns after enabling" "3" "$(toast_lines)"

reset_notifications
"$MAIN" --notifications toggle >/dev/null 2>&1
check_eq "toggle turns notifications off" "off" "$(notifications_value)"
check_eq "status reports disabled" "disabled" "$("$MAIN" --notifications status)"
"$MAIN" --notifications toggle >/dev/null 2>&1
check_eq "toggle turns notifications back on" "on" "$(notifications_value)"
check_eq "status reports enabled" "enabled" "$("$MAIN" --notifications status)"

reset_notifications
mkdir -p "$XDG_STATE_HOME/panel-toggler"
printf ' off \n' > "$XDG_STATE_HOME/panel-toggler/notifications"
check_eq "whitespace in state file is ignored" "disabled" "$("$MAIN" --notifications status)"

reset_notifications
"$MAIN" --notifications=off >/dev/null 2>&1
check_eq "--notifications=off form is accepted" "off" "$(notifications_value)"

# Nested state directories are created on demand.
export XDG_STATE_HOME="$TMP_DIR/deeply/nested/state"
"$MAIN" --notifications=off >/dev/null 2>&1
if [ -d "$XDG_STATE_HOME/panel-toggler" ]; then
    check_eq "nested state directory is created" "yes" "yes"
else
    check_eq "nested state directory is created" "yes" "no"
fi
export XDG_STATE_HOME="$TMP_DIR/state-home"

# A move argument combined with --notifications is a usage error.
reset_notifications
printf "['1:0:bottom']\n" > "$MOCK_STATE_FILE"
"$MAIN" right --notifications off >/dev/null 2>&1
check_eq "combined move and --notifications exits 2" "2" "$?"
check_eq "combined args do not move the panel" "['1:0:bottom']" "$(cat "$MOCK_STATE_FILE")"
check_eq "combined args do not change the setting" "<missing>" "$(notifications_value)"

"$MAIN" --notifications >/dev/null 2>&1
check_eq "missing --notifications value exits 2" "2" "$?"
"$MAIN" --notifications maybe >/dev/null 2>&1
check_eq "invalid --notifications value exits 2" "2" "$?"

reset_notifications
"$MAIN" --notifications off --help >/dev/null 2>&1
check_eq "--notifications off --help exits 0" "0" "$?"
check_eq "--help wins over --notifications" "<missing>" "$(notifications_value)"

# Moving works when notify-send is missing.
BASH_BIN=$(command -v bash)
NO_NOTIFY_BIN="$TMP_DIR/no-notify-bin"
mkdir -p "$NO_NOTIFY_BIN"
ln -s "$BASH_BIN" "$NO_NOTIFY_BIN/bash"
cp "$TMP_DIR/bin/gsettings" "$NO_NOTIFY_BIN/gsettings"
chmod +x "$NO_NOTIFY_BIN/gsettings"
printf "['1:0:bottom']\n" > "$MOCK_STATE_FILE"
PATH="$NO_NOTIFY_BIN" "$BASH_BIN" "$MAIN" right >/dev/null 2>&1
check_eq "moving works when notify-send is missing" "0" "$?"
check_eq "panel still moves when notify-send is missing" "['1:1:bottom']" "$(cat "$MOCK_STATE_FILE")"

# Missing gsettings is a clean failure.
mkdir -p "$TMP_DIR/empty-path"
printf "['1:0:bottom']\n" > "$MOCK_STATE_FILE"
PATH="$TMP_DIR/empty-path" "$BASH_BIN" "$MAIN" >/dev/null 2>&1
check_eq "missing gsettings exits 1" "1" "$?"
check_eq "missing gsettings does not move the panel" "['1:0:bottom']" "$(cat "$MOCK_STATE_FILE")"

# Unknown argument: exit 2, setting untouched.
printf "['1:0:bottom']\n" > "$MOCK_STATE_FILE"
"$MAIN" bogus >/dev/null 2>&1
check_eq "unknown argument exits 2" "2" "$?"
check_eq "unknown argument leaves setting untouched" "['1:0:bottom']" "$(cat "$MOCK_STATE_FILE")"

# --help: exit 0, prints usage, setting untouched.
printf "['1:1:bottom']\n" > "$MOCK_STATE_FILE"
help_out=$("$MAIN" --help 2>&1)
check_eq "--help exits 0" "0" "$?"
case "$help_out" in
    *"Usage:"*) check_eq "help prints usage" "yes" "yes" ;;
    *) check_eq "help prints usage" "yes" "no" ;;
esac
check_eq "--help leaves setting untouched" "['1:1:bottom']" "$(cat "$MOCK_STATE_FILE")"

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]

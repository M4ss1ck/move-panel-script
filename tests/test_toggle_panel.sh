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
touch "$MOCK_CALL_LOG" "$MOCK_NOTIFY_LOG"

cat > "$TMP_DIR/bin/gsettings" <<'EOF'
#!/bin/bash
if [ "$1" = "get" ]; then
    cat "$MOCK_STATE_FILE"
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

# Unknown argument: non-zero exit, setting untouched.
printf "['1:0:bottom']\n" > "$MOCK_STATE_FILE"
if "$MAIN" bogus >/dev/null 2>&1; then
    FAIL=$((FAIL + 1))
    echo "FAIL - unknown argument should exit non-zero"
else
    PASS=$((PASS + 1))
    echo "ok   - unknown argument exits non-zero"
fi
if [ "$(cat "$MOCK_STATE_FILE")" = "['1:0:bottom']" ]; then
    PASS=$((PASS + 1))
    echo "ok   - unknown argument leaves setting untouched"
else
    FAIL=$((FAIL + 1))
    echo "FAIL - unknown argument changed the setting to $(cat "$MOCK_STATE_FILE")"
fi

# --help: exit 0, setting untouched.
printf "['1:1:bottom']\n" > "$MOCK_STATE_FILE"
if "$MAIN" --help >/dev/null 2>&1 && [ "$(cat "$MOCK_STATE_FILE")" = "['1:1:bottom']" ]; then
    PASS=$((PASS + 1))
    echo "ok   - --help exits 0 and leaves setting untouched"
else
    FAIL=$((FAIL + 1))
    echo "FAIL - --help should exit 0 and leave setting untouched"
fi

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]

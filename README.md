# Panel Toggler

A script that moves the Cinnamon panel between monitors, with desktop notifications you can turn on or off.

# What it does

- Reads the current location of your panel.
- With no argument, toggles between the primary monitor (index 0) and the secondary monitor (index 1).
- With `right`, cycles to the next monitor, wrapping from the last monitor back to the first.
- With `left`, cycles to the previous monitor, wrapping from the first monitor back to the last.
- There is no actual left/right geometry involved: `right` always means "next index", `left` always means "previous index". With two monitors both land on the other monitor.
- Sends a desktop notification describing where the panel went, unless you have turned notifications off.

`move_panel_right.sh` and `move_panel_left.sh` are thin wrappers that call `toggle_panel.sh right` and `toggle_panel.sh left` respectively, so each can be assigned directly to a keyboard shortcut.

# Configuration

In `toggle_panel.sh`:

- `PANEL_ID`: The ID of the panel (default `1`, can be overridden by the environment).
- `PANEL_POSITION`: The position of the panel (default `bottom`, can be overridden by the environment).
- `MONITOR_COUNT`: How many monitors to cycle through (default 2). Can also be set with the `PANEL_MONITOR_COUNT` environment variable.
- `NOTIFY_ICON`: The icon used by notifications (default `display`).

# Notifications

The notification setting persists between runs. It is stored in:

```
${XDG_STATE_HOME:-$HOME/.local/state}/panel-toggler/notifications
```

The file is not created until the setting changes; when it is absent, notifications are enabled.

```bash
./toggle_panel.sh --notifications off      # move the panel silently
./toggle_panel.sh --notifications on       # move and notify again
./toggle_panel.sh --notifications toggle   # flip the setting
./toggle_panel.sh --notifications status   # prints "enabled" or "disabled"
```

Each change shows a confirmation toast, including when notifications are turned off. Turning the setting off only silences the panel-move toast; the panel still moves. A move argument and `--notifications` cannot be combined in one run.

To flip notifications from the keyboard, bind a second shortcut to `toggle_panel.sh --notifications toggle`.

# Usage

- Make sure the scripts are executable.

  `chmod +x toggle_panel.sh move_panel_right.sh move_panel_left.sh`

- Call the main script directly:

  `toggle_panel.sh` (toggle), `toggle_panel.sh right`, `toggle_panel.sh left`

- Or create a global keyboard shortcut for `move_panel_right.sh` and another for `move_panel_left.sh`.

# Tests

`tests/test_toggle_panel.sh` runs the scripts against mocked `gsettings` and `notify-send`, so it never touches your real panel configuration:

`bash tests/test_toggle_panel.sh`

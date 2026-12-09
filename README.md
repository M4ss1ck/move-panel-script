# Panel Toggler

A script that moves the Cinnamon panel between monitors.

# What it does

- Reads the current location of your panel.
- With no argument, toggles between the primary monitor (index 0) and the secondary monitor (index 1).
- With `right`, cycles to the next monitor, wrapping from the last monitor back to the first.
- With `left`, cycles to the previous monitor, wrapping from the first monitor back to the last.
- There is no actual left/right geometry involved: `right` always means "next index", `left` always means "previous index". With two monitors both land on the other monitor.

`move_panel_right.sh` and `move_panel_left.sh` are thin wrappers that call `toggle_panel.sh right` and `toggle_panel.sh left` respectively, so each can be assigned directly to a keyboard shortcut.

# Configuration

In `toggle_panel.sh`:

- `PANEL_ID`: The ID of the panel.
- `PANEL_POSITION`: The position of the panel.
- `MONITOR_COUNT`: How many monitors to cycle through (default 2). Can also be set with the `PANEL_MONITOR_COUNT` environment variable.

# Usage

- Make sure the scripts are executable.

  `chmod +x toggle_panel.sh move_panel_right.sh move_panel_left.sh`

- Call the main script directly:

  `toggle_panel.sh` (toggle), `toggle_panel.sh right`, `toggle_panel.sh left`

- Or create a global keyboard shortcut for `move_panel_right.sh` and another for `move_panel_left.sh`.

# Tests

`tests/test_toggle_panel.sh` runs the scripts against mocked `gsettings` and `notify-send`, so it never touches your real panel configuration:

`bash tests/test_toggle_panel.sh`

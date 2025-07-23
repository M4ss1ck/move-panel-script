# Panel Toggler

A script that toggles the panel between the primary and secondary monitors.

# What it does

- Reads the current location of your panel.
- If it's on the primary monitor (index 0), it moves it to the secondary monitor (index 1).
- If it's on the secondary monitor, it moves it back to the primary.
- We will then assign this script to a keyboard shortcut.

# Configuration

- `PANEL_ID`: The ID of the panel.
- `PANEL_POSITION`: The position of the panel.

# Usage

- Make sure the script is executable.

  `chmod +x toggle_panel.sh`

- Create a global keyboard shortcut.

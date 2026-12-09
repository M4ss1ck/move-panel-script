#!/bin/bash

# Move the panel to the next monitor (wrapping around).
# Thin wrapper around toggle_panel.sh, for assigning to a keyboard shortcut.
exec "$(dirname "${BASH_SOURCE[0]}")/toggle_panel.sh" right "$@"

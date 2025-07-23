#!/bin/bash

# This script toggles a Cinnamon panel between monitor 0 and monitor 1.

# --- Configuration ---
PANEL_ID="1"
PANEL_POSITION="bottom"
# --- End Configuration ---

# Define the settings strings for each monitor
# The format is ['panel_id:monitor_index:position']
PANEL_ON_MONITOR_0="['$PANEL_ID:0:$PANEL_POSITION']"
PANEL_ON_MONITOR_1="['$PANEL_ID:1:$PANEL_POSITION']"

# Get the current panel configuration using the CORRECT syntax
CURRENT_SETTING=$(gsettings get org.cinnamon panels-enabled)

# Check the current state and toggle to the other
if [ "$CURRENT_SETTING" == "$PANEL_ON_MONITOR_0" ]; then
    # It's on monitor 0, move it to monitor 1
    gsettings set org.cinnamon panels-enabled "$PANEL_ON_MONITOR_1"
    notify-send "Panel Moved" "Panel is now on the secondary monitor" -i display
else
    # It's on monitor 1 (or another state), move it back to monitor 0
    gsettings set org.cinnamon panels-enabled "$PANEL_ON_MONITOR_0"
    notify-send "Panel Moved" "Panel is now on the primary monitor" -i display
fi

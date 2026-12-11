#!/bin/bash
# Step 4: install the kiosk launcher, its settings, and the desktop autostart entry.
. ./lib.sh

echo "== Installing kiosk launcher"
# Replace (not overwrite) the launcher, in case it is running right now
install -m 755 ftc-display.sh "$HOME/ftc-display.sh.new"
mv -f "$HOME/ftc-display.sh.new" "$HOME/ftc-display.sh"
echo "   wrote $HOME/ftc-display.sh"

mkdir -p "$HOME/.config/autostart"
render ftc-display.conf    "$HOME/ftc-display.conf"
render ftc-display.desktop "$HOME/.config/autostart/ftc-display.desktop"

#!/bin/bash
# Step 5: give the Pi a new hostname, if one was asked for (NEWHOST).
. ./lib.sh

if [ -z "$NEWHOST" ] || [ "$NEWHOST" = "$(hostname)" ]; then
    exit 0
fi
echo "== Renaming $(hostname) to $NEWHOST (takes effect after the reboot)"
as_root raspi-config nonint do_hostname "$NEWHOST"

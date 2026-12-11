#!/bin/bash
# Step 6: reboot, so autologin, the new hostname and the kiosk take effect (unless REBOOT=0).
. ./lib.sh

if [ "$REBOOT" != 1 ]; then
    echo "== Not rebooting"
    exit 0
fi
echo "== Rebooting in 10 seconds"
# Delayed, so setup.sh can finish and the Windows side can read the result first
as_root systemd-run --on-active=10 systemctl reboot >/dev/null 2>&1

#!/bin/bash
# Step 3: log in to the desktop automatically at boot, and never blank the screen.
. ./lib.sh

echo "== Desktop autologin, no screen blanking"
as_root raspi-config nonint do_boot_behaviour B4   # B4 = desktop, logged in automatically
as_root raspi-config nonint do_blanking 1          # 1 = screen blanking off

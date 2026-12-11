#!/bin/bash
# Sets up this Pi as an FTC field display by running the numbered steps in this
# folder in order. setup_display_pi.ps1 copies this folder to ~/ftc-pi-setup on
# the Pi and runs it; you can also run it on the Pi yourself:
#
#   PW='<password>' bash ~/ftc-pi-setup/setup.sh <display URL> <scoring host> [<new hostname>] [<reboot: 1|0>]
#   e.g. PW='...' bash setup.sh http://192.168.6.198/event/ustxcensm2/display 192.168.6.198 display4 1
#
# PW is this user's password (the steps use it for sudo).
# When done it writes its exit code to the file "status" in this folder.
set -e
cd "$(dirname "$0")"
STATUS="$PWD/status"
trap 'echo $? > "$STATUS"' EXIT

export URL="$1" SCORING="$2" NEWHOST="${3:-}" REBOOT="${4:-1}" PW
if [ -z "$URL" ] || [ -z "$SCORING" ]; then
    echo "Usage: PW='<password>' bash setup.sh <display URL> <scoring host> [<new hostname>] [<reboot: 1|0>]"
    exit 2
fi

for step in [0-9]-*.sh; do
    bash "$step"
done
echo "== Done: $URL"

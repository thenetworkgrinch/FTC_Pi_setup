#!/bin/bash
# Sets up this Pi as an FTC field display. setup_display_pi.ps1 copies this folder
# to ~/ftc-pi-setup on the Pi and runs this script; you can also run it on the Pi:
#
#   PW='<password>' bash ~/ftc-pi-setup/setup.sh <display URL> <scoring host> [<new hostname>] [<reboot: 1|0>]
#   e.g. PW='...' bash setup.sh http://192.168.6.198/event/ustxcensm2/display 192.168.6.198 display4 1
#
# PW is this user's password (used for sudo).
# When done it writes its exit code to the file "status" in this folder.
set -e
cd "$(dirname "$0")"
STATUS="$PWD/status"
trap 'echo $? > "$STATUS"' EXIT

URL="$1"          # the display page, e.g. http://192.168.6.198/event/ustxcensm2/display
SCORING="$2"      # the scoring system's host, e.g. 192.168.6.198
NEWHOST="${3:-}"  # new hostname for this Pi, or empty to keep it
REBOOT="${4:-1}"  # 1 to reboot at the end, 0 not to
if [ -z "$URL" ] || [ -z "$SCORING" ]; then
    echo "Usage: PW='<password>' bash setup.sh <display URL> <scoring host> [<new hostname>] [<reboot: 1|0>]"
    exit 2
fi

# Run a command as root, giving sudo the password
as_root() { printf '%s\n' "$PW" | sudo -S -p '' "$@"; }

# Fill in a file from templates/, replacing @URL@, @SCORING@ and @HOME@: render <template> <destination>
render() {
    sed -e "s|@URL@|$URL|g" -e "s|@SCORING@|$SCORING|g" -e "s|@HOME@|$HOME|g" "templates/$1" > "$2.new"
    mv -f "$2.new" "$2"
    echo "   wrote $2"
}

# --- 1. Check the password works for sudo -------------------------------------
as_root true || { echo "sudo failed: wrong password?"; exit 1; }
echo "== Pi: $(hostname), $(. /etc/os-release; echo "$PRETTY_NAME")"

# --- 2. Install Chromium if it's missing ---------------------------------------
if command -v chromium >/dev/null || command -v chromium-browser >/dev/null; then
    echo "== Chromium is installed"
else
    echo "== Installing Chromium (a few minutes)"
    as_root apt-get update -q
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -q -o Dpkg::Progress-Fancy=0 chromium
fi

# --- 3. Log in to the desktop automatically, never blank the screen ------------
echo "== Desktop autologin, no screen blanking"
as_root raspi-config nonint do_boot_behaviour B4   # B4 = desktop, logged in automatically
as_root raspi-config nonint do_blanking 1          # 1 = screen blanking off

# --- 4. Install the kiosk launcher, its settings and the autostart entry -------
echo "== Installing kiosk launcher"
# Replace (not overwrite) the launcher, in case it is running right now
install -m 755 ftc-display.sh "$HOME/ftc-display.sh.new"
mv -f "$HOME/ftc-display.sh.new" "$HOME/ftc-display.sh"
echo "   wrote $HOME/ftc-display.sh"
mkdir -p "$HOME/.config/autostart"
render ftc-display.conf    "$HOME/ftc-display.conf"
render ftc-display.desktop "$HOME/.config/autostart/ftc-display.desktop"

# --- 5. Rename the Pi, if asked -------------------------------------------------
if [ -n "$NEWHOST" ] && [ "$NEWHOST" != "$(hostname)" ]; then
    echo "== Renaming $(hostname) to $NEWHOST (takes effect after the reboot)"
    as_root raspi-config nonint do_hostname "$NEWHOST"
fi

echo "== Done: $URL"

# --- 6. Reboot, so autologin, the new hostname and the kiosk take effect --------
if [ "$REBOOT" = 1 ]; then
    echo "== Rebooting in 10 seconds"
    # Delayed, so this script can finish and the Windows side can read the result first
    as_root systemd-run --on-active=10 systemctl reboot >/dev/null 2>&1
fi

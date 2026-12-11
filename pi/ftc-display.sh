#!/bin/bash
# FTC display kiosk, started by desktop autostart (~/.config/autostart/ftc-display.desktop).
# Waits for the scoring system, then opens the display full screen in Chromium and
# reopens it whenever Chromium closes or crashes. Settings are in ~/ftc-display.conf;
# what it does is logged to ~/ftc-display.log.
. "$HOME/ftc-display.conf"
exec >>"$HOME/ftc-display.log" 2>&1

# Only one copy at a time
exec 9>"/tmp/ftc-display-$USER.lock"
flock -n 9 || { echo "$(date) already running"; exit 0; }

BROWSER=$(command -v chromium || command -v chromium-browser)
PROFILE="$HOME/.config/ftc-display-profile"
OZONE=; [ -n "$WAYLAND_DISPLAY" ] && OZONE=--ozone-platform=wayland

echo "$(date) waiting for $SCORING"
until curl -s -o /dev/null --max-time 3 "http://$SCORING/"; do sleep 3; done

while true; do
    echo "$(date) opening $URL"
    # Stop Chromium offering to "restore pages" after a power cut
    sed -i 's/"exited_cleanly":false/"exited_cleanly":true/; s/"exit_type":"[^"]*"/"exit_type":"Normal"/' \
        "$PROFILE/Default/Preferences" 2>/dev/null || true
    "$BROWSER" $OZONE --kiosk --user-data-dir="$PROFILE" \
        --noerrdialogs --disable-infobars --no-first-run --disable-session-crashed-bubble \
        --disable-features=Translate --password-store=basic \
        --autoplay-policy=no-user-gesture-required \
        --check-for-update-interval=31536000 "$URL"
    sleep 2
done

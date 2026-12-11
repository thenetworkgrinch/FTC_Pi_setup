# Shared by the numbered steps (they "source" it). Settings come from setup.sh:
#   URL      the display page, e.g. http://192.168.6.198/event/ustxcensm2/display
#   SCORING  the scoring system's host, e.g. 192.168.6.198
#   NEWHOST  new hostname for this Pi, or empty to keep it
#   REBOOT   1 to reboot at the end, 0 not to
#   PW       this user's password, for sudo
set -e

# Run a command as root, giving sudo the password
as_root() { printf '%s\n' "$PW" | sudo -S -p '' "$@"; }

# Fill in a file from templates/: render <template name> <destination>
# Replaces @URL@, @SCORING@ and @HOME@ with their values.
render() {
    sed -e "s|@URL@|$URL|g" -e "s|@SCORING@|$SCORING|g" -e "s|@HOME@|$HOME|g" \
        "templates/$1" > "$2.new"
    mv -f "$2.new" "$2"
    echo "   wrote $2"
}

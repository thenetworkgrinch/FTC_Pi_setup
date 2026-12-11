#!/bin/bash
# Step 2: install Chromium if it isn't there (Raspberry Pi OS Lite and some images lack it).
. ./lib.sh

if command -v chromium >/dev/null || command -v chromium-browser >/dev/null; then
    echo "== Chromium is installed"
    exit 0
fi
echo "== Installing Chromium (a few minutes)"
as_root apt-get update -q
as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -q -o Dpkg::Progress-Fancy=0 chromium

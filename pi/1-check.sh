#!/bin/bash
# Step 1: check the password works for sudo, and show what OS this Pi runs.
. ./lib.sh

as_root true || { echo "sudo failed: wrong password?"; exit 1; }
echo "== Pi: $(hostname), $(. /etc/os-release; echo "$PRETTY_NAME")"

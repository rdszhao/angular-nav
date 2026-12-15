#!/bin/bash
# Build the signed store package bin/AngularNav.iq for every watch in manifest.xml.
# The upload itself is done on the Connect IQ developer website (see "Store releases" in
# CLAUDE.md): Garmin has no upload API.
set -euo pipefail
cd "$(dirname "$0")"

if [ ! -f developer_key.der ]; then
    echo "developer_key.der is missing. Every store update must be signed with the same key." >&2
    exit 1
fi
if [ -n "$(git status --porcelain)" ]; then
    echo "Uncommitted changes: commit first, so the package matches a commit." >&2
    exit 1
fi

SDK="$(cat "$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg")"
"$SDK/bin/monkeyc" -f monkey.jungle -o bin/AngularNav.iq -y developer_key.der -e -r -w -O 3z 2>&1 \
    | grep -v "launcher icon" | tail -1
echo "bin/AngularNav.iq $(stat -f %z bin/AngularNav.iq) bytes, commit $(git rev-parse --short HEAD)"

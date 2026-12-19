#!/bin/sh
# Stops a Release build that would ship without a real CycleStreets API key.
# Runs as the app target's first build phase. Never print the key: build logs get shared.
#
# User Script Sandboxing is on, so every file read here must also be listed in the
# phase's input files in the Xcode project.

set -eu

# Debug uses APIKey_dev.txt. Any other configuration is checked, including ones added later.
if [ "${CONFIGURATION}" = "Debug" ]; then
    exit 0
fi

key_file="${SRCROOT}/Wheel Routes/Resources/APIKey_live.txt"

fail() {
    echo "error: ${CONFIGURATION} build stopped: APIKey_live.txt $1. Put the real CycleStreets API key in 'Wheel Routes/Resources/APIKey_live.txt'. See docs/RELEASING.md."
    exit 1
}

[ -f "$key_file" ] || fail "is missing"
grep -q '[^[:space:]]' "$key_file" || fail "is blank"
if grep -q 'YOUR_API_KEY_HERE' "$key_file"; then
    fail "still holds the placeholder"
fi

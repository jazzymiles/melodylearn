#!/bin/sh
set -eu

archive=$SCRIPT_INPUT_FILE_0
destination=$SCRIPT_OUTPUT_FILE_0
mkdir -p "$(dirname "$destination")"
temporary=$(mktemp "${destination}.XXXXXX")
trap 'rm -f "$temporary"' EXIT

/usr/bin/tar -xOf "$archive" FluidR3_GM.sf2 > "$temporary"
expected=74594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0
actual=$(/usr/bin/shasum -a 256 < "$temporary")
if [ "${actual%% *}" != "$expected" ]; then
    echo "FluidR3_GM.sf2 does not match the upstream SoundFont" >&2
    exit 1
fi
chmod 644 "$temporary"
mv -f "$temporary" "$destination"

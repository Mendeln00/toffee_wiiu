#!/usr/bin/env bash
# Prints the release notes of a build. Run it in the assembled Toffee repository.
#
#   BASE=<tag> KEY=<key> PREVIOUS=<last build> BODY=<its notes> notes.sh <output of stack.sh assemble>
#
# The notes name pull requests without "#" or a link. Otherwise every build would show up in them.
set -euo pipefail

# Everything the firmware is built from. Same key, same firmware.
firmware=$({
    git rev-parse HEAD:third_party/esp-idf
    git ls-files --stage firmware src/common 'patches/esp-idf-*.patch' tools/build-firmware.sh cmake/ApplyPatch.cmake toolchain.json
} | sha256sum | cut -c1-16)
protocol=$(sed -n 's/^#define BRIDGE_PROTOCOL_VERSION \([0-9]*\).*/\1/p' src/common/bridge_record.h)

if [[ -z ${PREVIOUS:-} ]]; then
    flash='flash the board with the app of this build.'
elif grep -qF "Firmware key: $firmware" <<< "${BODY:-}"; then
    flash="same as in $PREVIOUS. No need to flash."
else
    flash="changed since ${PREVIOUS}. Flash the board with the app of this build."
fi

cat <<END
Toffee $BASE with changes that are not in it yet. Built automatically, not an official Toffee release and not tested on a GamePad.

| Change | In this build |
| --- | --- |
END
while read -r change outcome; do
    [[ $change =~ ^[0-9]+$ ]] && change="Toffee PR $change"
    case $outcome in
        merged) text='yes' ;;
        contained) text="no, $BASE contains it" ;;
        not-needed) text="no, $BASE solves it in another way" ;;
    esac
    echo "| $change | $text |"
done < "$1"
cat <<END

**Firmware:** $flash It uses bridge protocol ${protocol:-unknown}.

Build key: $KEY
Firmware key: $firmware
END

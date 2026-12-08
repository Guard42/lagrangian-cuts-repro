#!/usr/bin/env bash
# Fetch benchmark instances from the authors' repository.
#
# Clones https://github.com/rchen234/SIP_LAG (shallow) into
# external/SIP_LAG/, which is the default --instances-dir of the cpp
# binaries.
#
# Usage: bash scripts/fetch_instances.sh   (run from the repository root)

set -euo pipefail

DEST="$(cd "$(dirname "$0")/.." && pwd)/external/SIP_LAG"

if [ -d "$DEST/Instances" ]; then
    echo "Instances already present at $DEST/Instances - nothing to do."
    exit 0
fi

echo "Cloning rchen234/SIP_LAG (shallow)..."
git clone --depth 1 https://github.com/rchen234/SIP_LAG.git "$DEST"

if [ ! -d "$DEST/Instances" ]; then
    echo "ERROR: clone succeeded but Instances/ not found." >&2
    exit 1
fi

echo "Instances ready at $DEST/Instances"

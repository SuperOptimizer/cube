#!/usr/bin/env bash
# Check out the pinned rgslide-linux port that the Cube delta applies to.
set -euo pipefail
. "$(dirname "$0")/env.sh"
mkdir -p "$UPSTREAM"
cd "$UPSTREAM"
[ -d .git ] || { git init -q; git remote add origin "$UPSTREAM_URL"; }
if [ "$(git rev-parse -q --verify HEAD || true)" != "$UPSTREAM_SHA" ]; then
    git fetch -q --depth=1 origin "$UPSTREAM_SHA"
    git checkout -q --detach "$UPSTREAM_SHA"
fi
bash mainline/scripts/fetch-sources.sh

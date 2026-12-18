#!/usr/bin/env bash
# Decides the next linux-v* release, in the GITHUB_OUTPUT format (release=, previous=, next=, base=, reason=).
# Usage: next_version.sh [force]
#
# The version follows upstream: it is the newest UE4SS-RE/RE-UE4SS release (`vX.Y.Z`) merged into HEAD.
# The first Linux release on that base is `linux-vX.Y.Z`; later ones on the same base add a revision,
# `linux-vX.Y.Z-1`, `-2`, ... (the Linux port's own fixes and upstream commits after the release).
# A release happens only when a commit touched what users install (PATHS below; docs, CI and tests
# never do), unless forced. Upstream tags are read from UPSTREAM_URL into refs/tags/upstream/*.
set -euo pipefail

force=${1:-false}
UPSTREAM_URL=${UPSTREAM_URL:-https://github.com/UE4SS-RE/RE-UE4SS.git}
PATHS=(UE4SS deps cmake CMakeLists.txt cppmods assets/UE4SS-settings.ini assets/Mods/shared assets/VTableLayoutTemplates)

previous=$(git tag -l 'linux-v*' | grep -E '^linux-v[0-9]+(\.[0-9]+){0,2}(-[0-9]+)?$' | sort -V | tail -1 || true)
echo "previous=$previous"

# Newest upstream release whose commit is in HEAD.
git fetch -q --no-tags "$UPSTREAM_URL" '+refs/tags/v*:refs/tags/upstream/v*'
base=""
for tag in $(git tag -l 'upstream/v*' | grep -E '^upstream/v[0-9]+\.[0-9]+\.[0-9]+$' | sort -rV); do
    if git merge-base --is-ancestor "$tag^{commit}" HEAD; then base=${tag#upstream/v}; break; fi
done
if [ -z "$base" ]; then echo "no upstream vX.Y.Z release is merged into HEAD" >&2; exit 1; fi
echo "base=v$base"

reason=""
if [ -z "$previous" ]; then
    reason="first release"
elif [ -n "$(git log --no-merges -1 --format=%H "$previous..HEAD" -- "${PATHS[@]}")" ] \
    || [ -n "$(git diff --name-only "$previous" HEAD -- "${PATHS[@]}")" ]; then
    # The diff also catches a UEPseudo pin moved only by a merge commit.
    reason="files users install changed since $previous"
elif [ "$force" = true ]; then
    reason="forced release without changes users install"
else
    echo "release=false"; echo "next="; echo "reason=nothing users install changed since $previous"
    exit 0
fi

# Revision: 0 is the bare linux-vX.Y.Z, then -1, -2, ...
last=-1
for t in $(git tag -l "linux-v$base" "linux-v$base-*"); do
    case $t in
        "linux-v$base") rev=0 ;;
        *) rev=${t#"linux-v$base-"}; [[ $rev =~ ^[0-9]+$ ]] || continue ;;
    esac
    [ "$rev" -gt "$last" ] && last=$rev
done
if [ "$last" -lt 0 ]; then next="linux-v$base"; else next="linux-v$base-$((last + 1))"; fi

echo "release=true"
echo "next=$next"
echo "reason=${reason//$'\n'/ }"

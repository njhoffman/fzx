#!/usr/bin/env bash
# changelog-links.sh: CHANGELOG.md with its link references written from its version headings: [Unreleased]
# compares the newest version with HEAD, each version the one before it, the first its release (`just
# changelog-links`; test/usage.bats fails when they are out of date)
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
repo="https://github.com/njhoffman/fzx"
awk -v repo="$repo" '
  # the file up to its link block (the lines of [x]: url at the end, and the blank lines before them)
  /^\[[^]]+\]: https?:\/\// { next }
  { lines[++n] = $0 }
  /^## \[[0-9]+\.[0-9]+\.[0-9]+\]/ { v = $0; sub(/^## \[/, "", v); sub(/\].*/, "", v); vers[++nv] = v }
  END {
    while (n > 0 && lines[n] == "") n--
    for (i = 1; i <= n; i++) print lines[i]
    print ""
    print "[Unreleased]: " repo "/compare/v" vers[1] "...HEAD"
    for (i = 1; i < nv; i++) print "[" vers[i] "]: " repo "/compare/v" vers[i + 1] "...v" vers[i]
    print "[" vers[nv] "]: " repo "/releases/tag/v" vers[nv]
  }' CHANGELOG.md

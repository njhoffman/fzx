#!/usr/bin/env bats
# docs/settings.md, generated from the config files, and what they leave out

load test_helper

@test "docs/settings.md is what the config files say (just settings)" {
  diff <("$FZX_REPO/docs/settings-gen.sh") "$FZX_REPO/docs/settings.md"
}

@test "every setting a module reads with a default is in the docs" {
  cd "$FZX_REPO"
  # not settings: the time and the terminal in tests, other programs' files, what a screen is given
  local skip='_(NOW|TTY|SOCKET|APT_LISTS|DPKG_STATUS|EXTENDED_STATES|FLATPAK_SYSTEM|FLATPAK_USER|SNAP_NAMES|HONORS_TZ)$'
  skip+='|^FZX_(TMUX_PANE|GIT_VIEW)$|^FZX_(GITHUB|TODOS|TMUX|KDECONNECT|REPOS|NETWORK)_.*_(FILE|VIEW)$'
  local module name missing=""
  for module in modules/*/; do
    name="$(basename "$module")"
    missing+="$(grep -rhoE "\\$\\{FZX_${name^^}_[A-Z0-9_]+:?-[^}]" "$module" | grep -oE 'FZX_[A-Z0-9_]+' | LC_ALL=C sort -u |
      grep -vE "$skip" | while read -r v; do grep -qw "$v" docs/*.md README.md || echo "$v"; done)"
  done
  [ -z "$missing" ] || { echo "undocumented: $missing"; return 1; }
}

@test "README's module table has every module" {
  cd "$FZX_REPO"
  local module
  for module in modules/*/; do
    grep -q "^| $(basename "$module") |" README.md || { echo "missing: $module"; return 1; }
  done
}

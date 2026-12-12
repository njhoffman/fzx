#!/usr/bin/env bash
# fzx preview. history: the entry's screen (module, mode, arguments, directory), when it was left, how it was shown
# (placement, layout, preview), its toggles, sort, scope and query, the item under the cursor and the selection

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# fzx::preview <entry>
fzx::preview() {
  local e="${1:-}" dir v now at=0 ago f n=0 line item i=0 max=40
  local b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && b="" d="" r=""
  [[ -n "$e" && "$e" != */* ]] || return 0
  fzx::require snapshot
  dir="$FZX_SNAPSHOT_DIR/$e"
  [[ -f "$dir/module" ]] || { printf 'history entry %s is gone\n' "$e"; return 0; }
  row() { [[ -n "$2" ]] && printf '%s%-10s%s %s\n' "$d" "$1" "$r" "$2"; }
  v=""; fzx::snap_target "$e" v
  printf '%s%s%s\n' "$b" "$v" "$r"
  printf '%senter opens it again here, cursor and selection put back%s\n\n' "$d" "$r"
  if [[ -s "$dir/args" ]]; then
    local a=()
    mapfile -d '' -t a < "$dir/args"
    row args "${a[*]}"
  fi
  v=""; fzx::_kv_get "$dir/cwd" v || :; row directory "${v/#$HOME/\~}"
  [[ -n "$v" && ! -d "$v" ]] && printf '%s           (gone)%s\n' "$d" "$r"
  fzx::_kv_get "$dir/at" at || :
  fzx::now_ms now
  fzx::_fm_ago "$at" "$now" ago
  row left "$ago ago ($(date -d "@$((at / 1000))" '+%F %R' 2> /dev/null))"
  v=""; fzx::_kv_get "$dir/q" v || :; row query "$v"
  for f in toggles sort scope layout placement preview_hidden; do
    v=""; fzx::_kv_get "$dir/state/$f" v || :
    [[ "$f" == placement && -z "$v" ]] && v=inline
    [[ "$f" == preview_hidden && -n "$v" ]] && { [[ "$v" == 1 ]] && v=hidden || v=shown; f=preview; }
    row "$f" "$v"
  done
  # a module's own view state (git_view, man_view, files_grep_term, ...)
  for f in "$dir"/state/*; do
    [[ -f "$f" ]] || continue
    case "${f##*/}" in mode | toggles | sort | scope | layout | placement | preview_hidden | query | popup_geometry) continue ;; esac
    v=""; fzx::_kv_get "$f" v || :
    row "${f##*/}" "$v"
  done
  if [[ -s "$dir/cur" ]]; then
    IFS= read -r line < "$dir/cur" || :
    fzx::_fm_item "$line" item
    printf '\n%scursor%s\n  %s\n' "$d" "$r" "$item"
  fi
  fzx::_kv_get "$dir/n" n || n=0
  if [[ "$n" =~ ^[1-9][0-9]*$ && -s "$dir/sel" ]]; then
    printf '\n%sselected (%s)%s\n' "$d" "$n" "$r"
    while IFS= read -r line && ((i < max)); do
      fzx::_fm_item "$line" item
      printf '  %s\n' "$item"
      i=$((i + 1))
    done < "$dir/sel"
    ((n > max)) && printf '  %s... %s more%s\n' "$d" "$((n - max))" "$r"
  fi
  printf '\n%sentry %s (fzx --resume %s)%s\n' "$d" "$e" "$e" "$r"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" fzx
  fzx::preview "$@"
}

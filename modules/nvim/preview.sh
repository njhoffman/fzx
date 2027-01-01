#!/usr/bin/env bash
# nvim preview: a buffer's file at its cursor line; one with unsaved changes (or no file) as nvim has it. An instance:
# its directory, its socket and its buffers.
# shellcheck source=../files/preview.sh
source "$(dirname "${BASH_SOURCE[0]}")/../files/preview.sh"
# shellcheck source=./actions.sh
source "$(dirname "${BASH_SOURCE[0]}")/actions.sh"

# nvim::_preview_text <path> <line> <unsaved>: the buffer's text (nvim::_find's) from nvim, drawn as a file of its name,
# and said to have unsaved changes when unsaved is 1 (a terminal, or a new file nothing was typed in, has none)
nvim::_preview_text() {
  local tmp name="${1##*/}" from=1 line="${2:-1}" rc=0 label=""
  # what there is to see of a long one
  ((line > 2000)) && from=$((line - 1000))
  fzx::mktemp tmp -d || return
  name="${name:-buffer}"
  [[ "${3:-0}" != 1 ]] || label=$'  \e['"${FZX_COLORS[nvim_unsaved]:-38;5;215}munsaved changes"$'\e[0m'
  if nvim::_expr "join(getbufline($buf, $from, $((from + 4000))), \"\\n\")" > "$tmp/$name"; then
    printf '\e[%sm%s\e[0m%s\n' "${FZX_COLORS[dim]:-38;5;244}" "$([[ -n "$1" ]] && fzx::tilde "$1" || printf '[No Name]')" "$label"
    declare -F fzx::preview_body > /dev/null || fzx::require preview
    FZF_PREVIEW_LINES="$((${FZF_PREVIEW_LINES:-40} - 1))" fzx::preview_body "$tmp/$name" "$((line - from + 1))" || rc=$?
  else
    rc=1
  fi
  rm -f -- "$tmp/$name"
  rmdir -- "$tmp" 2> /dev/null
  return "$rc"
}

# nvim::preview <id> [path] [line] [unsaved]
nvim::preview() {
  local id="${1:-}" path="${2:-}" line="${3:-}" changed="${4:-0}" D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m'
  local pid buf socket stopped pane where
  [[ -n "$id" ]] || return 0
  if [[ "${FZX_MODE:-buffers}" == oldfiles ]]; then
    files::preview "$id"
  elif [[ "$id" == *:* ]]; then
    if [[ "$changed" != 1 && -e "$path" ]]; then
      files::preview "$path" "$line"
      return
    fi
    nvim::_find "$id" 2>&1 || return
    nvim::_preview_text "$path" "$line" "$changed" 2>&1
  else
    nvim::_find "$id" 2>&1 || return
    printf '%sdirectory%s  %s\n%swhere%s      %s\n%sprocess%s    %s\n%ssocket%s     %s\n' "$D" "$R" "${path:--}" "$D" "$R" "${where:-no tmux pane}" \
      "$D" "$R" "$pid" "$D" "$R" "$socket"
    [[ "$stopped" != 1 ]] || { printf '\nsuspended (ctrl-z)\n'; return; }
    printf '\n'
    nvim::_expr "join(map(getbufinfo({'buflisted':1}),{_,b->(b.changed?'* ':'  ').(b.name==''?'[No Name]':fnamemodify(b.name,':~')).':'.b.lnum}), \"\\n\")" 2>&1
    printf '\n'
  fi
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "${FZX_ROOT:-$(dirname "${BASH_SOURCE[0]}")/../..}/lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" nvim
  nvim::preview "$@"
}

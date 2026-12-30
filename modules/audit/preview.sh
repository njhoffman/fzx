#!/usr/bin/env bash
# audit preview: the item as audit describes it: a task (audit todo show), a finding with its hint and
# details, a repository or script (audit repos|scripts info), a binary and where it comes from, what a run
# changed (audit history runs diff), an orphaned config's contents. audit writes no colors into a pipe, so
# labels are dimmed here. A runtime or a fix has no more to it than its row.

[[ -n "${_FZX_CORE_LOADED:-}" ]] || source "${FZX_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}/lib/core.sh"
# shellcheck source=../../lib/pv.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/pv.sh"

# audit::_labels <rows>: stdin with its first line bold (rows 0: none) and each line's label dim: the text up
# to the first run of two spaces; wrapped to the window
audit::_labels() {
  local w b=$'\e['"${FZX_COLORS[pv_title]:-1}m" d=$'\e['"${FZX_COLORS[pv_label]:-${FZX_COLORS[dim]:-38;5;244}}m"
  fzx::pv_width w
  fold -s -w "$w" | LC_ALL=C awk -v title="$1" -v b="$b" -v d="$d" '
    NR <= title { print b $0 "\033[0m"; next }
    match($0, /^ *[a-z][a-z ]*[a-z]  +/) { print d substr($0, 1, RLENGTH) "\033[0m" substr($0, RLENGTH + 1); next }
    { print }'
}

# audit::_finding <key>: the finding with that key, from its command's saved run
audit::_finding() {
  local key="$1" cmd="${1%%:*}" json
  json="$(command audit "$cmd" --json --quiet | command jq -c --arg k "$key" \
    'first(.run.findings[] | select((.command + ":" + .check + ":" + .subject) == $k))')" || return
  [[ -n "$json" ]] || { printf 'not in the last %s scan any more\n' "$cmd"; return 0; }
  fzx::pv_title "$(command jq -r '.subject | if . == "" then "(no subject)" else . end' <<< "$json")" "$cmd"
  local -a kv
  mapfile -d '' -t kv < <(command jq -j '"severity", .severity, "check", .check, "message", .message, "hint", (.hint // "") | . + "\u0000"' <<< "$json")
  fzx::pv_kv "${kv[@]}"
  command jq -r '(.details // [])[] | "- " + .' <<< "$json" | { printf '\n'; fold -s -w "${FZF_PREVIEW_COLUMNS:-80}"; }
}

# audit::_bin <name>: a loose binary: its kind, the repository it is tracked from, versions, path
audit::_bin() {
  local -a kv
  mapfile -d '' -t kv < <(command audit packages bins --json --quiet | command jq -j --arg n "$1" 'first(.[] | select(.name == $n))
    | "kind", (.kind // ""), "from", (.ident // "" | if . == "" then "untracked (audit packages bins track)" else . end),
      "version", (.version // ""), "latest", (.meta.latest // ""), "path", (.location // "") | . + "\u0000"')
  fzx::pv_title "$1"
  fzx::pv_kv "${kv[@]}"
}

# audit::preview <id> [row]
audit::preview() {
  local kind="${1%%:*}" ref="${1#*:}" row="${2:-}"
  [[ "${1:-}" == *:* ]] || return 0
  case "$kind" in
    tasks) command audit todo show --quiet -- "$ref" | audit::_labels 1 ;;
    findings) audit::_finding "$ref" ;;
    repos | scripts)
      fzx::pv_title "${ref##*/}"
      command audit "$kind" info --quiet -- "$ref" | tail -n +2 | audit::_labels 0
      ;;
    bins) audit::_bin "$ref" ;;
    configs) "${FZX_ROOT:-$(dirname "${BASH_SOURCE[0]}")/../..}/bin/fzx" preview "$ref" ;;
    runs) command audit history runs diff --quiet -- "$ref" | audit::_labels 1 ;;
    *)
      fzx::pv_title "$ref"
      fzx::sgr_strip <<< "$row" | tr -s ' ' | fold -s -w "${FZF_PREVIEW_COLUMNS:-80}"
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" audit
  audit::preview "$@"
}

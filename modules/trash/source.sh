#!/usr/bin/env bash
# trash source: rows "info<TAB>display<TAB>path" from `trash-list -a --json` (~/.shell): every volume's items, the ones on
# another volume than home with its name.

# trash::has: the trash-list that lists as JSON, and jq
trash::has() {
  command -v jq > /dev/null && command -v trash-list > /dev/null && grep -q -- --json "$(readlink -f -- "$(command -v trash-list)")" 2> /dev/null
}

trash::json() {
  trash::has || { printf "trash: needs jq and a trash-list with --json (~/.shell's)\n" >&2; return 2; }
  command trash-list -a --json
}

# trash::item <info> [command...]: the item's JSON, from trash-list, or from the JSON the command prints
trash::item() {
  local from=("${@:2}")
  ((${#from[@]})) || from=(trash::json)
  # shellcheck disable=SC2016
  "${from[@]}" | command jq -c --arg i "$1" '.items[] | select(.info == $i)'
}

trash::source() {
  local here="" now col=AGE
  [[ "${FZX_MODE:-all}" == all ]] || { printf 'trash: unknown mode: %s\n' "$FZX_MODE" >&2; return 2; }
  [[ " ${FZX_TOGGLES:-} " != *" here "* ]] || here="$PWD"
  case "${FZX_SORT:-recent}" in size) col=SIZE ;; path) col=PATH ;; esac
  printf -v now '%(%s)T' -1
  fzx::require header
  fzx::header_print 1 "$col" AGE 4 1 SIZE 6 1 "" 1 0 PATH 0 0
  # shellcheck disable=SC2016
  fzx::store_keep trash trash::json | command jq -r --arg here "$here" --arg sort "${FZX_SORT:-recent}" --arg home "$HOME" '
      def flat: gsub("[\u0000-\u001f\u007f-\u009f]+"; " ");
      ([.volumes[] | {key: .name, value: .kind}] | from_entries) as $kind
      | [.items[] | select($here == "" or (.path | startswith($here + "/")))
          | select(.info | test("[\\t\\n]") | not)]
      | (if $sort == "size" then sort_by(-.size) elif $sort == "path" then sort_by(.path) else sort_by(.deleted) | reverse end)[]
      | [.info, (.deleted | (try (strptime("%Y-%m-%dT%H:%M:%S") | mktime) catch 0)), .size, .type,
         (if $kind[.volume] == "home" then "" else .volume end),
         (.path | flat | if startswith($home + "/") then "~" + .[($home | length):] else . end)]
      | map(tostring) | join("\u001f")' |
    LC_ALL=C.UTF-8 awk -F'\037' -v now="$now" -v off="$(date +%z)" -v plain="${NO_COLOR:+x}" -v s="${FZX_COLORS[trash_size]:-}" \
      -v d="${FZX_COLORS[trash_dim]:-38;5;244}" "$FZX_AWK_AGE"'
      function c(code, t) { return code == "" || plain != "" || t == "" ? t : "\033[" code "m" t "\033[0m" }
      function human(b,  u) { u = 1; while (b >= 1024 && u < 5) { b /= 1024; u++ } return sprintf(u == 1 || b >= 10 ? "%d%s" : "%.1f%s", b, substr("BKMGT", u, 1)) }
      # the times are local ones, read above as UTC
      BEGIN { o = substr(off, 2, 2) * 3600 + substr(off, 4, 2) * 60; if (off ~ /^-/) o = -o }
      { p = $6; name = p; sub(/.*\//, "", name); dir = substr(p, 1, length(p) - length(name))
        printf "%s\t%s %s %s %s%s%s\t%s\n", $1, c(d, sprintf("%4s", $2 > 0 ? age_short(now - ($2 - o)) : "")), c(s, sprintf("%6s", human($3))),
          c(d, $4 == "dir" ? "/" : " "), c(d, dir), name, ($5 == "" ? "" : c(d, "  on " $5)), p }' |
    fzx::or_note 1 "$([[ -n "$here" ]] && echo "nothing deleted under this directory" || echo "the trash is empty")"
  return "${PIPESTATUS[0]}"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" trash
  trash::source "$@"
}

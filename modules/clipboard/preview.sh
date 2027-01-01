#!/usr/bin/env bash
# clipboard preview: where and when the copy was made, then its text, highlighted when clipd knows the file's type

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# clipboard::preview <id>
clipboard::preview() {
  local id="${1:-}" json type="" title note kv=()
  [[ -n "$id" ]] || return 0
  fzx::require pv render
  if [[ "$id" == [0-9]*.* ]]; then
    json="$(clipboard::pastes_json "$id" | command jq -c '.[] | .paste = true')"
  elif [[ "$id" == *[!0-9]* ]]; then
    json="$(clipboard::now_json | command jq -c --arg id "$id" 'select(.id == $id)')"
  else
    # read again each time: what the list read is private, and is not kept (config.sh)
    json="$(clipboard::clipd history --json | command jq -c --argjson id "$id" '.[] | select(.id == $id)')"
  fi
  [[ -n "$json" ]] || return 0
  # shellcheck disable=SC2119  # the whole text
  mapfile -t kv < <(clipboard::jq -r '
    if .paste then
      .source, (.ts | strflocaltime("%F %T")), "",
      "size", "\(.lines) line\(if .lines == 1 then "" else "s" end), \(.size) bytes"
    elif .ctx then
      .source, (.ts | strflocaltime("%F %T")), (.ctx.filetype // ""),
      "copied", (if .count > 1 then "\(.count) times, first \(.first_ts | strflocaltime("%F %T"))" else "" end),
      "size", "\(.lines) line\(if .lines == 1 then "" else "s" end), \(.size) bytes",
      "sent to", (.routes | gsub(","; ", ")),
      (.ctx | "program", (.app // ""), "title", (.title // ""), "file", ((.file // "") | tilde) + (if .lines then ":\(.lines)" else "" end),
        "in", ((.cwd // "") | tilde), "branch", (.branch // ""), "command", (.command // ""), "tmux", (.tmux // ""))
    else
      .id, (if (.ts // 0) > 0 then .ts | strflocaltime("%F %T") else "" end), "",
      "owner", (.owner // ""), "from", ([.source, .where] | map(select(. != null and . != "")) | join(" ")),
      "holds", (if .concealed then "hidden: its program marked it as secret" elif .text == "" then
        (if (.targets | length) > 0 then "not text: " + (.targets | join(", ")) else "nothing" end) else "" end),
      "same as", (if .same then "another of the three (= in the list)" else "" end)
    end | tostring | gsub("[\u0000-\u001f\u007f-\u009f]+"; " ")' <<< "$json" | fzx::glyphs_plain)
  title="${kv[0]}" note="${kv[1]}" type="${kv[2]}"
  fzx::pv_title "$title" "$note"
  fzx::pv_kv "${kv[@]:3}"
  printf '\n'
  # text from anywhere: no escape in it reaches the terminal
  command jq -j '.content // .text' <<< "$json" | LC_ALL=C tr -d '\000-\010\013-\037\177' | LC_ALL=C sed 's/\xc2[\x80-\x9f]//g' |
    if [[ -n "$type" ]]; then fzx::render_text --language "$type" --style plain --wrap; else command cat; fi
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" clipboard
  clipboard::preview "$@"
}

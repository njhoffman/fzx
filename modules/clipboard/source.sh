#!/usr/bin/env bash
# clipboard source: rows "id<TAB>display<TAB>short text".
#   history: clipd's entries (id: its number): age, source, how often copied, lines, where from, the text on one line
#   pastes:  what fzx pasted into a pane (lib/snippets.sh; id: the file's name, TIME.SOURCE): age, source, lines, the text
#   now:     clipboard, primary and tmux (its newest buffer): what each holds, "=" on those that hold the same
# The copies are read through `clipd` (~/.shell/scripts/clipd: --json), never from its database. A text its program marked as
# secret is not shown (clipd leaves it out). Toggles: here, multiline, links. Sorts: recent, used, lines, source.

# clipboard::clipd <args...>: clipd, or why there is none
clipboard::clipd() {
  command -v clipd > /dev/null || { printf 'clipboard: clipd is not installed (it keeps the history)\n' >&2; return 2; }
  command clipd "$@"
}

# jq: one line of a text, at most n characters (a few more are read, so blanks at its start do not empty it); where a copy
# was made; the age's seconds
# shellcheck disable=SC2016  # jq's, not the shell's
CLIPBOARD_JQ='
  def flat(n): .[0:(n * 3)] | gsub("^\\s+|\\s+$"; "") | gsub("\\s*\\n\\s*"; " ↵ ") | gsub("[\u0000-\u001f\u007f-\u009f]+"; " ") | .[0:n];
  def tilde: if . == $home then "~" elif startswith($home + "/") then "~" + .[($home | length):] else . end;
  # a path keeps its end, which names it (32 columns, the FROM column)
  def tail(n): if length > n then "…" + .[-(n - 1):] else . end;
  def place: .ctx as $c |
    if ($c.app // "") != "" then $c.app + (if ($c.title // "") != "" then ": " + $c.title else "" end)
    elif ($c.file // "") != "" then ($c.file | tilde) + (if ($c.lines // "") != "" then ":" + ($c.lines | tostring) else "" end) | tail(32)
    elif ($c.cwd // "") != "" then ($c.cwd | tilde) + (if ($c.branch // "") != "" then " (" + $c.branch + ")" else "" end) | tail(32)
    else "" end;
  # a closing bracket ends an address, unless it opened in it (/Foo_(bar))
  def link: "https?://(?:\\([^\\s<>\"\\x27`()]*\\)|\\[[^\\s<>\"\\x27`\\[\\]]*\\]|\\{[^\\s<>\"\\x27`{}]*\\}|[^\\s<>\"\\x27`)\\]}])+";
'

# clipboard::jq <jq args...>: jq with the definitions above
clipboard::jq() {
  local prog="${*: -1}"
  command jq --arg home "$HOME" "${@:1:$#-1}" "$CLIPBOARD_JQ$prog"
}

# clipboard::now_json: the clipboards as {id, text, concealed, targets, owner, source, where, ts} a line, the same group for
# those that hold the same text
clipboard::now_json() {
  # shellcheck disable=SC2016  # jq's
  clipboard::clipd watch --json --buffers 1 --recent 0 | clipboard::jq -c '
    . as $s
    | [(.slots | to_entries[] | {id: .key} + (.value | {text, concealed, targets, owner, source, where, ts: .age})),
       (.tmux[0] // empty | {id: "tmux", text, concealed: false, targets: [], owner: .name, source: "", where: "", ts: .created})]
    | .[] | .same = (.id as $i | [$s.in_sync[] | select(index($i))] | length > 0)'
}

# clipboard::paste_file <id> <var>: a paste's file; fails for an id that is none, or is gone
clipboard::paste_file() {
  local _pf_dir
  [[ "$1" =~ ^[1-9][0-9]{9,}\.[a-z0-9-]*$ ]] || return 1
  fzx::require snippets
  fzx::snippets_dir _pf_dir
  [[ -f "$_pf_dir/history/$1" ]] && printf -v "$2" '%s' "$_pf_dir/history/$1"
}

# clipboard::pastes_json [id]: the pastes, or the one, newest first, with the fields of clipd's history
# shellcheck disable=SC2120  # the preview names one
clipboard::pastes_json() {
  local dir f body files=()
  fzx::require snippets
  fzx::snippets_dir dir
  if (($#)); then files=("$1"); else mapfile -t files < <(command ls -1 -- "$dir/history" 2> /dev/null | LC_ALL=C sort -r); fi
  for f in "${files[@]}"; do
    # a file that is not one of fzx's is no paste
    clipboard::paste_file "$f" f || continue
    body=""
    IFS= read -r -d '' body < "$f" || : # no NUL ends it
    printf '%s\0%s\0' "${f##*/}" "$body"
  done | command jq -Rs '
    split("\u0000") as $p | [range(0; ($p | length) - 1; 2) | $p[.] as $id | $p[. + 1] as $text
      | {$id, ts: ($id[0:10] | tonumber), count: 1, source: ($id | sub("^[0-9]+\\."; "")), size: ($text | utf8bytelength),
         lines: ($text | sub("^\\n+"; "") | sub("\\n+$"; "") | split("\n") | length), content: $text, ctx: {}}]'
}

# clipboard::text <id>: the text itself, as clipd has it (no line break added)
clipboard::text() {
  case "$1" in
    clipboard | primary | tmux) clipboard::now_json | command jq -ej --arg id "$1" 'select(.id == $id) | .text' ;;
    [0-9]*.*)
      local file
      clipboard::paste_file "$1" file || { printf 'clipboard: no such paste: %s\n' "$1" >&2; return 1; }
      command cat -- "$file"
      ;;
    *[!0-9]* | "") printf 'clipboard: no such copy: %s\n' "$1" >&2; return 1 ;;
    *) clipboard::clipd history --show "$1" ;;
  esac
}

# clipboard::_list <history|pastes>: the rows; a paste has no count and no place
clipboard::_list() {
  local what="$1" root="" color="" k sort="${FZX_SORT:-recent}" now toggles=" ${FZX_TOGGLES:-} "
  if [[ "$what" == history && "$toggles" == *" here "* ]]; then
    root="$(command git rev-parse --show-toplevel 2> /dev/null)" || root="$PWD"
  fi
  for k in "${!FZX_COLORS[@]}"; do [[ "$k" == clipboard_source_* ]] && color+="${k#clipboard_source_}=${FZX_COLORS[$k]} "; done
  printf -v now '%(%s)T' -1
  fzx::require header
  local -A col=([recent]=AGE [used]=USED [lines]=LINES [source]=SOURCE)
  if [[ "$what" == pastes ]]; then
    [[ "$sort" == used ]] && sort=recent
    fzx::header_print 1 "${col[$sort]:-AGE}" AGE 4 1 SOURCE 9 0 LINES 6 1 TEXT 0 0
  else
    fzx::header_print 1 "${col[$sort]:-AGE}" AGE 4 1 SOURCE 9 0 USED 5 1 LINES 6 1 FROM 32 0 TEXT 0 0
  fi
  # shellcheck disable=SC2016,SC2119  # jq's; whole lines: the ids have no glyphs
  if [[ "$what" == pastes ]]; then clipboard::pastes_json; else clipboard::clipd history --json; fi | clipboard::jq -r --arg root "$root" --arg sort "$sort" \
    --argjson multi "$([[ "$toggles" == *" multiline "* ]] && echo true || echo false)" \
    --argjson links "$([[ "$toggles" == *" links "* ]] && echo true || echo false)" '
      map(select(($root == "" or ([.ctx.cwd, .ctx.file] | any(. != null and (. == $root or startswith($root + "/")))))
          and (($multi | not) or .lines > 1) and (($links | not) or (.content | test(link)))))
      # newest first within equals: clipd lists them so, and sort_by keeps the order
      | (if $sort == "used" then sort_by(-.count) elif $sort == "lines" then sort_by(-.lines)
         elif $sort == "source" then sort_by(.source) else . end)[]
      | [.id, (.ts | floor), .source, .count, .lines, (place | flat(60)), (.content | flat(300))] | map(tostring) | join("\u001f")' |
    fzx::glyphs_plain |
    LC_ALL=C.UTF-8 awk -F'\037' -v now="$now" -v plain="${NO_COLOR:+x}" -v colors="$color" -v any="${FZX_COLORS[clipboard_source]:-}" -v pastes="${what#history}" \
      -v d="${FZX_COLORS[clipboard_dim]:-38;5;244}" "$FZX_AWK_AGE$FZX_AWK_CELLS"'
      function c(code, s) { return code == "" || plain != "" ? s : "\033[" code "m" s "\033[0m" }
      BEGIN { n = split(colors, l, " "); for (i = 1; i <= n; i++) { split(l[i], p, "="); C[p[1]] = p[2] } }
      { src = $3; base = src; sub(/-.*/, "", base)
        printf "%s\t%s %s %s%s %s%s\t%s\n", $1, c(d, sprintf("%4s", age_short(now - $2))),
          c(base in C ? C[base] : any, cell_pad(src, 9)), (pastes ? "" : c(d, sprintf("%5s", $4 > 1 ? $4 "x" : "")) " "),
          c(d, sprintf("%6s", $5 > 1 ? $5 : "")), (pastes ? "" : c(d, cell_pad($6, 32)) " "), $7, substr($7, 1, 50) }'
  return "${PIPESTATUS[0]}"
}

clipboard::_now() {
  local now rc
  printf -v now '%(%s)T' -1
  fzx::require header
  fzx::header_print 1 "" CLIPBOARD 11 0 "" 1 0 AGE 4 1 FROM 32 0 TEXT 0 0
  # shellcheck disable=SC2016,SC2119
  clipboard::now_json | clipboard::jq -r '
      [.id, (if .same then "=" else " " end), (.ts // 0 | floor),
       ([.source, (.where | if . == "" then null else . end)] | map(select(. != null and . != "")) | join(" ")) as $w
         | (if $w == "" then .owner // "" else $w end | flat(60)),
       (if .concealed then "0" elif .text == "" then (if (.targets | length) > 0 then "1" else "2" end) else "3" end),
       (if .concealed then "hidden: its program marked it as secret"
        elif .text != "" then .text | flat(300)
        elif (.targets | length) > 0 then "not text: " + (.targets | join(", ")) else "empty" end)]
      | map(tostring) | join("\u001f")' |
    fzx::glyphs_plain |
    LC_ALL=C.UTF-8 awk -F'\037' -v now="$now" -v plain="${NO_COLOR:+x}" -v d="${FZX_COLORS[clipboard_dim]:-38;5;244}" "$FZX_AWK_AGE$FZX_AWK_CELLS"'
      function c(code, s) { return plain != "" ? s : "\033[" code "m" s "\033[0m" }
      { printf "%s\t%s %s %s %s %s\t%s\n", $1, cell_pad($1, 11), $2, c(d, sprintf("%4s", $3 > 0 ? age_short(now - $3) : "")),
          c(d, cell_pad($4, 32)), ($5 == 3 ? $6 : c(d, $6)), substr($6, 1, 50) }'
  rc="${PIPESTATUS[0]}"
  return "$rc"
}

clipboard::source() {
  command -v jq > /dev/null || { printf 'clipboard: jq is not installed\n' >&2; return 2; }
  case "${FZX_MODE:-history}" in
    history)
      clipboard::_list history | fzx::or_note -h "${FZX_SORT_HEADER:-0}" 1 "$(if [[ -n "${FZX_TOGGLES:-}" ]]; then echo "no copies match the toggles"
        else echo "nothing copied yet: clipd records what you copy from now on"; fi)"
      return "${PIPESTATUS[0]}"
      ;;
    pastes)
      clipboard::_list pastes | fzx::or_note -h "${FZX_SORT_HEADER:-0}" 1 "$(if [[ " ${FZX_TOGGLES:-} " == *" multiline "* || " ${FZX_TOGGLES:-} " == *" links "* ]]; then
        echo "no pastes match the toggles"; else echo "nothing pasted yet: what fzx pastes into a pane is kept here"; fi)"
      return "${PIPESTATUS[0]}"
      ;;
    now) fzx::noted -h "${FZX_SORT_HEADER:-0}" 1 "clipd names no clipboard" clipboard::_now ;;
    *)
      printf 'clipboard: unknown mode: %s\n' "$FZX_MODE" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" clipboard
  clipboard::source "$@"
}

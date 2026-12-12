#!/usr/bin/env bash
# pass source: rows "id<TAB>display<TAB>entry". entries: every NAME.gpg under the store (FZX_PASS_DIR; .git and
# .extensions left out), the folder dimmed and how long ago it changed; $FZX_SORT name (default) or recent.
# fields (--entry NAME): the entry decrypted once (pass show) into its fields' names only, id NAME\x1fLINE: line
# 1 is the password, an otpauth:// line the otp, a "key: value" line its key, any other line "line N". No
# value is printed, kept or logged; the actions decrypt again for the one they need (pass::value).

# pass::args [--entry NAME] [--]: PASS_ENTRY
pass::args() {
  declare -g PASS_ENTRY=""
  while (($#)); do
    case "$1" in
      --entry) PASS_ENTRY="${2:-}" && shift 2 ;;
      --) shift; break ;;
      *) printf 'pass: unknown argument: %s\n' "$1" >&2; return 2 ;;
    esac
  done
}

pass::dir() { printf '%s' "${FZX_PASS_DIR:-${PASSWORD_STORE_DIR:-$HOME/.password-store}}"; }

pass::cmd() {
  local c="${FZX_PASS_CMD:-pass}"
  command -v "$c" > /dev/null || { printf 'pass: %s is not installed (FZX_PASS_CMD)\n' "$c" >&2; return 2; }
  printf '%s' "$c"
}

# the awk functions that name a line of a decrypted entry and take its value: fkey(line, n), fval(line, n)
# (a "key: value" line: a key of letters, digits, spaces, _ . - up to its first colon, not a URL's "://")
PASS_AWK_FIELD='
  function keylen(line,   k) {
    if (!match(line, /^[A-Za-z][A-Za-z0-9 _.-]*:/) || RLENGTH > 41) return 0
    if (substr(line, RLENGTH + 1, 2) == "//") return 0
    return RLENGTH }
  function fkey(line, n) {
    if (n == 1) return "password"
    if (line ~ /^otpauth:\/\//) return "otp"
    if (keylen(line)) return substr(line, 1, keylen(line) - 1)
    return "line " n }
  function fval(line, n,   v) {
    if (n == 1 || !keylen(line)) return line
    v = substr(line, keylen(line) + 1); sub(/^[ \t]+/, "", v); return v }'

# pass::entries: every entry's "mtime<TAB>name"
pass::entries() {
  local dir
  dir="$(pass::dir)"
  [[ -d "$dir" ]] || { printf 'pass: no password-store at %s (FZX_PASS_DIR, PASSWORD_STORE_DIR)\n' "$dir" >&2; return 2; }
  command find -H "$dir" \( -name .git -o -name .extensions \) -prune -o -name '*.gpg' -type f -printf '%T@\t%P\n' 2> /dev/null |
    sed 's/\.gpg$//'
}

# pass::value <entry> <line>: that line's value (a "key: value" line: the value), no newline; fails when the
# entry does not decrypt or has no such line
pass::value() {
  local cmd
  cmd="$(pass::cmd)" || return
  "$cmd" show -- "$1" 2> /dev/null | LC_ALL=C awk -v n="$2" "$PASS_AWK_FIELD"'
    NR == n { printf "%s", fval($0, NR); found = 1 } END { exit !found }'
}

# pass::field_key <entry> <line>: what the line holds (password, otp, its key, line N)
pass::field_key() {
  local cmd
  cmd="$(pass::cmd)" || return
  "$cmd" show -- "$1" 2> /dev/null | LC_ALL=C awk -v n="$2" "$PASS_AWK_FIELD"'
    NR == n { print fkey($0, NR); found = 1 } END { exit !found }'
}

pass::source() {
  local cmd r=$'\e[0m' d=$'\e['"${FZX_COLORS[pass_folder]:-38;5;244}m" n=$'\e['"${FZX_COLORS[pass_name]:-38;5;223}m"
  local k=$'\e['"${FZX_COLORS[pass_key]:-38;5;110}m"
  [[ -n "${NO_COLOR:+x}" ]] && r="" d="" n="" k=""
  pass::args "$@" || return
  if [[ "${FZX_MODE:-entries}" == fields ]]; then
    [[ -n "$PASS_ENTRY" ]] || { printf 'pass: fields needs --entry NAME (ctrl-o on an entry)\n' >&2; return 2; }
    cmd="$(pass::cmd)" || return
    # only the line numbers and keys leave awk; the values stay masked
    "$cmd" show -- "$PASS_ENTRY" | LC_ALL=C awk -v e="$PASS_ENTRY" -v k="$k" -v r="$r" -v d="$d" "$PASS_AWK_FIELD"'
      /^[ \t]*$/ { next }
      { printf "%s\037%d\t%s%-24s%s %s••••••••%s\t%s\n", e, NR, k, fkey($0, NR), r, d, r, e }'
    return "${PIPESTATUS[0]}"
  fi
  [[ -d "$(pass::dir)" ]] || { pass::entries; return; }
  local rows w
  rows="$(pass::entries | if [[ "${FZX_SORT:-name}" == recent ]]; then LC_ALL=C sort -t $'\t' -k1,1nr; else LC_ALL=C sort -t $'\t' -k2,2; fi)"
  # the header row the sort orders turn on (lib/components.sh): NAME over the padded names, AGE after them
  w="$(printf '%s\n' "$rows" | LC_ALL=C awk -F'\t' '{ if (length($2) > w) w = length($2) } END { print (w > 60 ? 60 : w + 0) }')"
  fzx::require header
  fzx::header_print 1 "$([[ "${FZX_SORT:-name}" == recent ]] && echo AGE || echo NAME)" NAME "$((w + 1))" 0 AGE 0 0
  [[ -n "$rows" ]] || { fzx::note_row 1 "no passwords in $(pass::dir)"; return 0; }
  printf '%s\n' "$rows" |
    LC_ALL=C awk -F'\t' -v now="${PASS_NOW:-$(date +%s)}" -v d="$d" -v n="$n" -v r="$r" '
      function ago(t,  s) { s = now - t; if (s < 3600) return int(s / 60) "m"; if (s < 86400) return int(s / 3600) "h"
        if (s < 86400 * 365) return int(s / 86400) "d"; return int(s / 86400 / 365) "y" }
      { name[NR] = $2; t[NR] = int($1); if (length($2) > w) w = length($2) }
      END {
        if (w > 60) w = 60
        for (i = 1; i <= NR; i++) {
          folder = name[i]; leaf = name[i]
          if (sub(/\/[^\/]*$/, "/", folder)) sub(/.*\//, "", leaf); else folder = ""
          pad = w - length(name[i]); if (pad < 0) pad = 0
          printf "%s\t%s%s%s%s%s%s%*s  %s%s%s\t%s\n", name[i], d, folder, r, n, leaf, r, pad, "", d, ago(t[i]), r, name[i]
        } }'
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" pass
  pass::source "$@"
}

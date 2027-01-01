#!/usr/bin/env bash
# pass preview, without decrypting anything: an entry's name, file, when it changed, who it is encrypted for
# (the nearest .gpg-id up to the store, each key's user id) and, in a git store, its last commit; a field's
# entry, line and what enter and alt-t do with it

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# pass::recipients <entry>: the .gpg-id that applies to the entry (its folder's, else the nearest above)
pass::recipients() {
  local dir sub="$1"
  dir="$(pass::dir)"
  while :; do
    [[ "$sub" == */* ]] && sub="${sub%/*}" || sub=""
    [[ -f "$dir/${sub:+$sub/}.gpg-id" ]] && { printf '%s\n' "$dir/${sub:+$sub/}.gpg-id"; return 0; }
    [[ -n "$sub" ]] || return 1
  done
}

pass::preview() {
  local id="${1:-}" entry line dir file b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m' ids uid key t
  [[ -n "${NO_COLOR:+x}" ]] && b="" d="" r=""
  [[ -n "$id" ]] || return 0
  entry="${id%%$'\x1f'*}"
  dir="$(pass::dir)"
  file="$dir/$entry.gpg"
  if [[ "$id" == *$'\x1f'* ]]; then
    line="${id#*$'\x1f'}"
    printf '%s%s%s  %sline %s%s\n\n' "$b" "$entry" "$r" "$d" "$line" "$r"
    printf 'enter copies the value (an otpauth line: the current code); the clipboard is given back after %ss\n' \
      "${FZX_PASS_CLIP_TIME:-45}"
    local tk
    fzx::require keys
    fzx::action_hint action type tk alt-t
    printf '%s types it into the window the focus goes back to\n' "$tk"
    printf '%sthe values are never shown here%s\n' "$d" "$r"
    return 0
  fi
  printf '%s%s%s\n\n' "$b" "$entry" "$r"
  [[ -f "$file" ]] || { printf '%sno such entry%s\n' "$d" "$r"; return 0; }
  t="$(stat -c %Y -- "$file" 2> /dev/null)"
  printf '%sfile%s     %s\n' "$d" "$r" "$(fzx::tilde "$file")"
  [[ -n "$t" ]] && printf '%schanged%s  %s\n' "$d" "$r" "$(date -d "@$t" '+%Y-%m-%d %H:%M')"
  if ids="$(pass::recipients "$entry")"; then
    printf '%sfor%s      %s(%s)%s\n' "$d" "$r" "$d" "$(fzx::tilde "$ids")" "$r"
    while IFS= read -r key; do
      [[ -n "$key" && "$key" != \#* ]] || continue
      uid="$(command gpg --list-keys --with-colons -- "$key" 2> /dev/null | awk -F: '$1 == "uid" { print $10; exit }')"
      printf '         %s %s%s%s\n' "$key" "$d" "${uid:-not in the keyring}" "$r"
    done < "$ids"
  fi
  if command git -C "$dir" rev-parse --git-dir > /dev/null 2>&1; then
    printf '%scommit%s   %s\n' "$d" "$r" "$(command git -C "$dir" log -1 --no-show-signature --format='%cr  %s' -- "$entry.gpg" 2> /dev/null)"
  fi
  printf '\n%senter copies the password, %s lists its fields; nothing is decrypted to draw this%s\n' "$d" "${FZX_KEYS[pass.fields]:-ctrl-o}" "$r"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" pass
  pass::preview "$@"
}

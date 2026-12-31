#!/usr/bin/env bash
# sandbox preview: an option's text from fzf's man page with whether fzf changes it while running and the
# value set; an action's table row and the paragraphs that name it; an event's text and the target's state
# now. Each ends with the options set, as the command line alt-e copies.

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# sandbox::_man_block <header regex>: the man text from the first line matching it to the next one at its
# indent (an option's or an event's paragraph)
sandbox::_man_block() {
  awk -v re="$1" '
    on && match($0, /^ */) && RLENGTH <= ind && $0 ~ /[^ ]/ { exit }
    !on && $0 ~ re { on = 1; match($0, /^ */); ind = RLENGTH }
    on { print }' "$(sandbox::cache man.txt)" | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}'
}

sandbox::preview() {
  local id="${1:-}" b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m' live cur args=() q line kind first last
  [[ -n "${NO_COLOR:+x}" ]] && b="" d="" r=""
  [[ -n "$id" ]] || return 0
  case "${FZX_MODE:-options}" in
    changes)
      sandbox::change "$id" line || return 0
      IFS=$'\t' read -r _ kind cur first last _ <<< "$line"
      printf '%sfzf %s%s\n\n' "$b" "$cur" "$r"
      fzx::require render
      if [[ "$kind" == entry ]]; then
        sandbox::changes_cache q || return 0
        sed -n "${first},${last}p" "$q/changelog.md" | fzx::render_markdown
      else
        sandbox::example "$id" q || return 0
        printf '%s\n' "$q" | fzx::render_text --language "$([[ "$kind" == sh ]] && echo bash || echo txt)" --style plain --wrap
        [[ "$kind" == sh ]] && printf '\n%senter shows it again, then runs it in the split%s\n' "$d" "$r"
      fi
      return 0
      ;;
    options)
      if sandbox::opt_get "$id" cur; then
        printf '%s--%s%s  set%s\n' "$b" "$id" "$r" "${cur:+: $cur}"
      else
        printf '%s--%s%s  %snot set%s\n' "$b" "$id" "$r" "$d" "$r"
      fi
      if sandbox::live "$id" live; then
        printf '%slive: %s%s\n\n' "$d" "${live%%$'\t'*}" "$r"
      else
        printf '%sthe target relaunches to apply it%s\n\n' "$d" "$r"
      fi
      sandbox::_man_block "^       (-., )?--$id([=[ ,]|\$)" | sed 's/^       //'
      ;;
    actions)
      printf '%s%s%s\n\n' "$b" "$id" "$r"
      awk -F'\t' -v a="$id" '$1 == a { print $2 }' "$(sandbox::cache actions.tsv)"
      line="${id%%(*}"
      printf '\n'
      # where the page names it, the action table's own rows (indented 11) left out
      grep -n -w -- "$line" "$(sandbox::cache man.txt)" | grep -vE '^[0-9]+: {11}[a-z]' | head -6 |
        sed 's/^[0-9]*: *//' | cut -c1-160
      ;;
    events)
      line="$(sed -n "${id}p" "$(sandbox::dir)/events" 2> /dev/null)"
      printf '%s%s%s  %s%s%s\n%s\n\n' "$b" "$(cut -f2 <<< "$line")" "$r" "$d" "$(cut -f1 <<< "$line")" "$r" "$(cut -f3 <<< "$line")"
      sandbox::_man_block "^       $(cut -f2 <<< "$line")\$" | sed 's/^       //'
      if q="$(sandbox::state '"query \(.query)  matches \(.matchCount)/\(.totalCount)  position \(.position)  current \(.current.text // "")"')" && [[ -n "$q" ]]; then
        printf '\n%sthe target now:%s %s\n' "$d" "$r" "$q"
      fi
      ;;
  esac
  sandbox::opt_args args
  printf -v q ' %q' "${args[@]}"
  printf '\n%s%s%s\n' "$d" "fzf${args[*]:+$q}" "$r"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$SANDBOX_MODULE_DIR" sandbox
  sandbox::preview "$@"
}

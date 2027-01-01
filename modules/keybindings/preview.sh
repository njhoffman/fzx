#!/usr/bin/env bash
# keybindings preview. zsh: the widget, what it is (zle's description, or the user function and its
# file), every key bound to it and what the same key does in the other keymaps. tmux: the tmux module's
# preview. fzf: the action in full and the default it replaces.

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

keybindings::preview_zsh() {
  local id="$1" widget="$2" cols="${FZF_PREVIEW_COLUMNS:-80}" dump rows raw="" fn file desc
  local B=$'\e[1m' D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m'
  [[ "$id" =~ ^bindkey\ -M\ [^\ ]+\ (\"([^\"\\]|\\.)*\") ]] && raw="${BASH_REMATCH[1]}"
  dump="$(keybindings::zsh_dump 2> /dev/null)" || return 0
  printf '%s%s%s\n' "$B" "$widget" "$R"
  # (the widget through the environment, here and below: -v would read a macro's backslashes as escapes)
  IFS=$'\t' read -r _ _ fn file < <(W="$widget" awk -F'\t' '$1 == "user" && $2 == ENVIRON["W"]' <<< "$dump")
  # zle's description; a highlighter's wrapper around a zle widget is that widget, the wrapper a note
  [[ "$widget" == \"* || (-n "$fn" && "$fn" != _zsh_highlight_widget_*) ]] ||
    desc="$(keybindings::zle_docs | W="$widget" awk -F'\t' '$1 == ENVIRON["W"] { print $3; exit }')"
  if [[ "$fn" == _zsh_highlight_widget_* && -z "$desc" ]]; then
    printf '%suser widget%s, wrapped by %s\n' "$D" "$R" "${file##*/}"
  elif [[ -n "$fn" && -z "$desc" ]]; then
    printf '%suser widget%s  %s%s\n' "$D" "$R" "$fn" "${file:+  ${D}in${R} $(fzx::tilde "$file")}"
  elif [[ "$widget" == \"* ]]; then
    printf '%stypes%s %s\n' "$D" "$R" "$widget"
  else
    [[ -n "$fn" ]] && printf '%swrapped by%s %s\n' "$D" "$R" "${file##*/}"
    [[ -n "$desc" ]] && printf '\n%s\n' "$desc" | fold -s -w "$cols"
  fi
  rows="$(keybindings::zsh_rows_kept)"
  printf '\n%sbound to%s\n' "$B" "$R"
  # the keymap and key columns of the display (the keymap column is as wide as the widest keymap)
  W="$widget" awk -F'\t' '$3 == ENVIRON["W"] { d = $2; gsub(/\033\[[0-9;:]*m/, "", d); match(d, /^[^ ]+ +/); print "  " substr(d, 1, RLENGTH + 18) }' <<< "$rows"
  if [[ -n "$raw" ]]; then
    printf '\n%sthe same key in each keymap%s\n' "$B" "$R"
    # (the environment: -v would read the key's backslashes as escapes)
    RAW="$raw" awk -F'\t' 'BEGIN { k = ENVIRON["RAW"] } { s = $1; sub(/^bindkey -M [^ ]+ /, "", s) } index(s, k " ") == 1 { print "  " $2 }' <<< "$rows"
  fi
}

keybindings::preview_fzf() {
  local key="$1" from="$2" action def
  local B=$'\e[1m' D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m'
  fzx::require keys
  def="$(KEY="$key" awk -F'\t' '$1 == ENVIRON["KEY"] { print $2; exit }' <<< "$FZX_FZF_DEFAULT_BINDS")"
  if [[ "$from" == yours ]]; then
    action="$(fzx::user_binds 2> /dev/null | KEY="$key" awk -F'\t' '$1 == ENVIRON["KEY"] { print $2; exit }')"
  else
    action="$def"
  fi
  printf '%s%s%s  %s%s%s\n\n' "$B" "$key" "$R" "$D" "$from" "$R"
  printf '%s\n' "$action" | sed 's/+/\n  +/g' | fold -s -w "${FZF_PREVIEW_COLUMNS:-80}"
  [[ "$from" == yours && -n "$def" ]] && printf '\n%sover fzf%s  %s\n' "$D" "$R" "$def"
  return 0
}

# keybindings::outside: fzx::outside_keys (tmux, i3 and the terminal asked in turn), kept for a minute: the preview runs on
# every cursor move
keybindings::outside() {
  local cache="$FZX_CACHE_DIR/keybindings/outside.tsv" tmp
  if [[ ! -f "$cache" ]] || (($(date +%s) - $(stat -c %Y -- "$cache") > 60)); then
    mkdir -p -- "${cache%/*}" && fzx::mktemp tmp || return 0
    fzx::outside_keys > "$tmp" 2> /dev/null
    mv -f -- "$tmp" "$cache"
  fi
  command cat -- "$cache"
}

# keybindings::preview_key <key> <binds>: a key fzf knows: its other names, who binds it to what (the first wins on an fzx
# screen), what takes it before fzf sees it, and the modules whose own table or settings name it
keybindings::preview_key() {
  local key="$1" from="$2" also="" k s w file rows
  local B=$'\e[1m' D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m'
  fzx::require keys keys_outside
  also="$(keybindings::fzf_keys | K="$key" awk -F'\t' '$1 == ENVIRON["K"] { print $2 }')"
  printf '%s%s%s%s\n\n' "$B" "$key" "$R" "${also:+  ${D}also $also$R}"
  [[ "$from" == free ]] && printf 'free: neither fzx, your fzf options nor fzf bind it\n'
  # every name the key goes by, as the tables may use any
  local names=" $key $also "
  {
    keybindings::fzx_binds | sed 's/^/fzx\t/'
    fzx::user_binds 2> /dev/null | sed 's/^/yours\t/'
    printf '%s\n' "$FZX_FZF_DEFAULT_BINDS" | sed 's/^/fzf\t/'
  } | N="$names" awk -F'\t' -v D="$D" -v R="$R" 'index(ENVIRON["N"], " " $2 " ") && !seen[$1]++ { printf "%s%-6s%s %s\n", D, $1, R, $3 }'
  while IFS=$'\t' read -r k s w _; do
    [[ "$names" == *" $k "* ]] && printf '\n%staken first%s  %s\n' "$D" "$R" "$s: $w"
  done < <(keybindings::outside | awk -F'\t' -v OFS='\t' '{ print $1, $2, $4 }')
  # the modules' defaults, read from their files in one go: loading every config takes seconds
  local files=()
  for file in "$FZX_ROOT"/modules/*/{components.tsv,config.sh}; do
    # (an executable table is a program)
    [[ -f "$file" && ! ("$file" == *.tsv && -x "$file") ]] && files+=("$file")
  done
  rows="$(N="$names" awk -v D="$D" -v R="$R" '
    function named(list,   i, n, a) { n = split(ENVIRON["N"], a, " "); for (i = 1; i <= n; i++) if (index("," list ",", "," a[i] ",")) return 1; return 0 }
    FNR == 1 { m = FILENAME; sub(/\/[^\/]*$/, "", m); sub(/.*\//, "", m) }
    FILENAME ~ /\.tsv$/ {
      if ($1 !~ /^(mode|toggle|sort|action)$/ || !named($3)) next
      d = $0; sub(/^[^ \t]+[ \t]+[^ \t]+[ \t]+[^ \t]+[ \t]+/, "", d); sub(/(  +|\t)[^ ]*$/, "", d)
      printf "  %-14s %s%s%s  %s\n", m, D, $2, R, d; next
    }
    index($0, "FZX_KEYS[" m ".") == 1 {
      k = $0; sub(/^[^=]*=/, "", k); gsub(/["\047]/, "", k); d = k; sub(/[ \t].*/, "", k); if (!sub(/^[^#]*# */, "", d)) d = ""
      if (!named(k)) next
      n = $0; sub(/^[^.]*\./, "", n); sub(/\].*/, "", n); printf "  %-14s %s%s%s  %s\n", m, D, n, R, d
    }' "${files[@]}")"
  [[ -z "$rows" ]] || printf '\n%sin modules (their defaults)%s\n%s\n' "$B" "$R" "$rows"
  return 0
}

# keybindings::preview <id> <display> <data>
keybindings::preview() {
  [[ -n "${1:-}" ]] || return 0
  case "${FZX_MODE:-zsh}" in
    zsh) keybindings::preview_zsh "$1" "${3:-}" ;;
    tmux) FZX_MODE=keys "$FZX_ROOT/modules/tmux-env/preview.sh" -- "$1" "${3:-}" ;;
    fzf) keybindings::preview_fzf "$1" "${3:-}" ;;
    keys) keybindings::preview_key "$1" "${3:-}" ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$KEYS_DIR" keybindings
  keybindings::preview "$@"
}

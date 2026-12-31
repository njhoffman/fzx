#!/usr/bin/env bash
# colors:term: the terminal's own color settings. Their values come from the terminal, asked before fzf opens
# (colors::term_ask), else from its config files, which also say where each is set (alacritty with its imports,
# kitty with its includes); a new value is written there, over the old one. Sourced by source.sh.

COLORS_TERM_16=(black red green yellow blue magenta cyan white)

# colors::term_label <name> <var>: a setting as the list shows it ("4" -> "4 blue", "cursor_text" -> "cursor text")
colors::term_label() {
  local _n="$1"
  if [[ "$_n" =~ ^[0-9]+$ ]]; then
    if ((_n < 8)); then _n="$_n ${COLORS_TERM_16[_n]}"; elif ((_n < 16)); then _n="$_n bright ${COLORS_TERM_16[_n - 8]}"; fi
  fi
  printf -v "$2" '%s' "${_n//_/ }"
}

# colors::term_find <name var> <pid var> <config var>: the terminal on screen (alacritty, kitty, another one's name,
# or empty), its process and its main config file (empty when there is none, or it is not one read here). In tmux the
# client's terminal, else the one this runs in. FZX_COLORS_TERM_CONFIG=NAME:FILE says it instead
colors::term_find() {
  local _pid="$PPID" _comm="" _name="" _file="" _args=() _i _f _stat
  if [[ -n "${FZX_COLORS_TERM_CONFIG:-}" ]]; then
    printf -v "$1" '%s' "${FZX_COLORS_TERM_CONFIG%%:*}"
    printf -v "$2" '%s' ""
    printf -v "$3" '%s' "${FZX_COLORS_TERM_CONFIG#*:}"
    return 0
  fi
  [[ -n "${TMUX:-}" ]] && _pid="$(command tmux display-message -p '#{client_pid}' 2> /dev/null)"
  while [[ "$_pid" =~ ^[0-9]+$ ]] && ((_pid > 1)); do
    read -r _comm < "/proc/$_pid/comm" 2> /dev/null || break
    case "$_comm" in
      alacritty | kitty | foot | ghostty | konsole | xterm) _name="$_comm" ;;
      wezterm*) _name=wezterm ;;
      gnome-terminal*) _name=gnome-terminal ;;
    esac
    [[ -n "$_name" ]] && break
    # the name in the stat line may hold spaces: the parent is the second word after its ")"
    _stat="$(< "/proc/$_pid/stat")" 2> /dev/null || break
    read -r _ _pid _ <<< "${_stat##*) }"
  done
  case "$_name" in
    alacritty)
      mapfile -d '' -t _args < "/proc/$_pid/cmdline" 2> /dev/null
      for ((_i = 1; _i < ${#_args[@]}; _i++)); do
        [[ "${_args[_i]}" == -e || "${_args[_i]}" == --command ]] && break
        [[ "${_args[_i]}" == --config-file ]] && _file="${_args[_i + 1]:-}"
        [[ "${_args[_i]}" == --config-file=* ]] && _file="${_args[_i]#*=}"
      done
      for _f in "${XDG_CONFIG_HOME:-$HOME/.config}/alacritty/alacritty.toml" "$HOME/.alacritty.toml"; do
        [[ -z "$_file" && -r "$_f" ]] && _file="$_f"
      done
      ;;
    kitty) _file="${KITTY_CONFIG_DIRECTORY:-${XDG_CONFIG_HOME:-$HOME/.config}/kitty}/kitty.conf" ;;
  esac
  [[ -r "$_file" ]] || _file=""
  [[ -n "$_name" ]] || _pid=""
  printf -v "$1" '%s' "$_name"
  printf -v "$2" '%s' "$_pid"
  printf -v "$3" '%s' "$_file"
}

# colors::_term_path <path> <from file> <var>: a path in a config file: ~ and paths relative to that file
colors::_term_path() {
  local _p="$1"
  # shellcheck disable=SC2088  # a tilde as written in the config file, not one for the shell
  if [[ "$_p" == "~/"* ]]; then _p="$HOME/${_p:2}"; elif [[ "$_p" != /* ]]; then _p="${2%/*}/$_p"; fi
  printf -v "$3" '%s' "$_p"
}

# colors::_term_read <alacritty|kitty> <file> [depth]: every color the file and the files it brings in set, in the
# order they apply (the last one of a name wins): "name<TAB>#rrggbb<TAB>file<TAB>line"
colors::_term_read() {
  local kind="$1" file="$2" depth="${3:-0}" f sub
  ((depth < 6)) && [[ -r "$file" ]] || return 0
  if [[ "$kind" == alacritty ]]; then
    # what it imports comes first: its own settings win
    while IFS= read -r f; do
      colors::_term_path "$f" "$file" sub
      colors::_term_read alacritty "$sub" $((depth + 1))
    done < <(awk '
      /^[ \t]*\[/ && !on { sec = $0; gsub(/[][ \t]|#.*/, "", sec) }
      !on && (sec == "" || sec == "general") && /^[ \t]*import[ \t]*=/ { on = 1; sub(/^[^=]*=/, "") }
      on {
        while (match($0, /"[^"]*"|\047[^\047]*\047|#|\]/)) {
          t = substr($0, RSTART, RLENGTH); $0 = substr($0, RSTART + RLENGTH)
          if (t == "#") break
          if (t == "]") exit
          print substr(t, 2, length(t) - 2)
        }
      }' "$file")
    awk -v file="$file" '
      BEGIN {
        h = "[0-9a-fA-F]"; hex = "(#|0x)" h h h h h h
        n = split("black red green yellow blue magenta cyan white", c, " ")
        for (i = 1; i <= n; i++) { name["colors.normal", c[i]] = i - 1; name["colors.bright", c[i]] = i + 7; name["colors.dim", c[i]] = "dim_" c[i] }
        n = split("foreground background dim_foreground bright_foreground", c, " ")
        for (i = 1; i <= n; i++) name["colors.primary", c[i]] = c[i]
        name["colors.cursor", "cursor"] = "cursor"; name["colors.cursor", "text"] = "cursor_text"
        name["colors.selection", "background"] = "selection_background"; name["colors.selection", "text"] = "selection_text"
      }
      function row(id, v) { v = tolower(v); sub(/^0x/, "#", v); print id "\t" v "\t" file "\t" at }
      function indexed() { if (idx != "" && val != "") row(idx, val); idx = val = "" }
      /^[ \t]*\[/ { indexed(); sec = $0; sub(/#.*/, "", sec); gsub(/[][ \t]/, "", sec); next }
      sec !~ /^colors\./ { next }
      match($0, /^[ \t]*[a-z_]+[ \t]*=[ \t]*/) {
        key = $1; sub(/=.*/, "", key); v = substr($0, RLENGTH + 1)
        if (sec == "colors.indexed_colors") {
          if (key == "index") idx = v + 0
          else if (key == "color" && v ~ ("^[\"\047]" hex "[\"\047]")) { val = substr(v, 2); sub(/["\047].*/, "", val); at = NR }
          next
        }
        if (!((sec, key) in name) || v !~ ("^[\"\047]" hex "[\"\047]")) next
        v = substr(v, 2); sub(/["\047].*/, "", v); at = NR
        row(name[sec, key], v)
      }
      END { indexed() }' "$file"
    return 0
  fi
  # kitty: an include applies where it stands
  local n=0 key value _ h='[0-9a-fA-F]'
  # shellcheck disable=SC2094  # the files are only read
  while IFS= read -r f || [[ -n "$f" ]]; do
    n=$((n + 1))
    read -r key value _ <<< "$f"
    if [[ "$key" == include && -n "$value" ]]; then
      colors::_term_path "${f#*include }" "$file" sub
      colors::_term_read kitty "$sub" $((depth + 1))
      continue
    fi
    case "$key" in
      foreground | background | cursor | selection_background) ;;
      cursor_text_color) key=cursor_text ;;
      selection_foreground) key=selection_text ;;
      color[0-9] | color[0-9][0-9] | color[0-9][0-9][0-9]) key="${key#color}" ;;
      *) continue ;;
    esac
    [[ "$value" =~ ^#$h$h$h$ ]] && value="#${value:1:1}${value:1:1}${value:2:1}${value:2:1}${value:3:1}${value:3:1}"
    [[ "$value" =~ ^#$h$h$h$h$h$h$ ]] && printf '%s\t%s\t%s\t%s\n' "$key" "${value,,}" "$file" "$n"
  done < "$file"
}

# colors::term_config <name> <file>: the config's colors, one row per name, the one that applies
colors::term_config() {
  [[ -n "$2" && ( "$1" == alacritty || "$1" == kitty ) ]] || return 0
  colors::_term_read "$1" "$2" | awk -F'\t' '!($1 in v) { o[++n] = $1 } { v[$1] = $0 } END { for (i = 1; i <= n; i++) print v[o[i]] }'
}

# colors::term_ask: ask the terminal for its colors (OSC 10-12 and 4) and print what it answers, "name<TAB>#rrggbb".
# Before fzf starts: the answers come as typed characters. The question that every terminal answers (DA1) goes
# last, so its answer ends the wait. tmux passes the questions on (3.6 and later the palette too), not from a popup
colors::term_ask() {
  local fd old q="" ch buf="" i body name rgb end r g b tty="${FZX_TTY:-/dev/tty}"
  { exec {fd}<> "$tty"; } 2> /dev/null || return 1
  old="$(stty -g <&"$fd" 2> /dev/null)" || { exec {fd}>&-; return 1; }
  for i in 10 11 12; do q+=$'\e]'"$i;?"$'\e\\'; done
  for ((i = 0; i < 16; i++)); do q+=$'\e]4;'"$i;?"$'\e\\'; done
  # shellcheck disable=SC2064  # the settings as they are now
  trap "stty '$old' < '$tty' 2> /dev/null" INT TERM EXIT
  stty raw -echo <&"$fd" 2> /dev/null
  printf '%s\e[c' "$q" >&"$fd"
  end=$((SECONDS + 2))
  while ((SECONDS < end)) && IFS= read -r -d '' -n 1 -t 0.8 -u "$fd" ch; do
    buf+="$ch"
    [[ "$ch" == c && "$buf" =~ $'\e['\?[0-9\;]*c$ ]] && break
  done
  stty "$old" <&"$fd" 2> /dev/null
  trap - INT TERM EXIT
  exec {fd}>&-
  while [[ "$buf" == *$'\e]'* ]]; do
    buf="${buf#*$'\e]'}"
    body="${buf%%[$'\a\e']*}"
    [[ "$body" =~ ^(10|11|12|4\;([0-9]+))\;rgba?:([0-9a-fA-F]+)/([0-9a-fA-F]+)/([0-9a-fA-F]+) ]] || continue
    case "${BASH_REMATCH[1]}" in 10) name=foreground ;; 11) name=background ;; 12) name=cursor ;; *) name="${BASH_REMATCH[2]}" ;; esac
    # one to four digits a channel: the first two say it
    r="${BASH_REMATCH[3]}" g="${BASH_REMATCH[4]}" b="${BASH_REMATCH[5]}"
    ((${#r} == 1)) && r+="$r" g+="$g" b+="$b"
    rgb="#${r:0:2}${g:0:2}${b:0:2}"
    printf '%s\t%s\n' "$name" "${rgb,,}"
  done
}

# colors::term_live: the terminal's answers into the session (state/term_live), for the list. After an edit
# (state/term_wait: "name<TAB>#rrggbb") asked again until it has the new value, at most three times
colors::term_live() {
  local dir="${FZX_SESSION_DIR:-}" want="" out="" i
  [[ -n "$dir" && -d "$dir/state" && "${FZX_COLORS_TERM_ASK:-1}" != 0 ]] || return 0
  fzx::_kv_get "$dir/state/term_wait" want 2> /dev/null || :
  rm -f -- "$dir/state/term_wait"
  for ((i = 0; i < 3; i++)); do
    out="$(colors::term_ask)" || out=""
    [[ -n "$want" && $'\n'"$out"$'\n' == *$'\n'"${want%%$'\t'*}"$'\t'* && $'\n'"$out"$'\n' != *$'\n'"$want"$'\n'* ]] || break
    sleep 0.1
  done
  fzx::_kv_set "$dir/state/term_live" "$out"
}

# colors::term: one row per setting, "term:NAME<TAB>display<TAB>#rrggbb<TAB>sgr<TAB>file<TAB>line<TAB>config's value":
# a mark on one edited in this session, a swatch, the name, the value on screen (the terminal's answer, else the
# config's), where it is set, and the config's value when the terminal has another
colors::term() {
  local kind _ file dir="" live="" orig="" D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" M=$'\e['"${FZX_COLORS[title_loop]:-1;38;5;214}m" R=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && D="" M=""
  colors::term_find kind _ file
  fzx::require session
  if colors::theme_dir dir; then
    fzx::_kv_get "$dir/state/term_live" live || :
    [[ -r "$dir/state/term_orig" ]] && orig="$(< "$dir/state/term_orig")"
  fi
  local rows
  rows="$(
    {
      [[ -n "$live" ]] && printf 'L\t%s\n' "${live//$'\n'/$'\nL\t'}"
      [[ -n "$orig" ]] && printf 'O\t%s\n' "${orig//$'\n'/$'\nO\t'}"
      colors::term_config "$kind" "$file" | sed 's/^/C\t/'
    } | awk -F'\t' -v D="$D" -v M="$M" -v R="$R" -v home="$HOME/" '
      function hx(s,   i, v) { v = 0; for (i = 1; i <= length(s); i++) v = v * 16 + index("0123456789abcdef", substr(s, i, 1)) - 1; return v }
      $1 == "L" { live[$2] = $3; next }
      $1 == "O" { orig[$2] = 1; next }
      { conf[$2] = $3; path[$2] = $4; line[$2] = $5; if ($2 ~ /^[0-9]+$/ && $2 > 15) extra[++x] = $2 }
      END {
        n = split("foreground background bright_foreground dim_foreground cursor cursor_text selection_background selection_text", o, " ")
        for (i = 0; i < 16; i++) o[++n] = i
        split("black red green yellow blue magenta cyan white", c, " ")
        for (i = 1; i <= 8; i++) o[++n] = "dim_" c[i]
        for (i = 1; i <= x; i++) o[++n] = extra[i]
        for (i = 1; i <= n; i++) {
          k = o[i]; v = k in live ? live[k] : conf[k]
          if (v == "") continue
          l = k
          if (k ~ /^[0-9]+$/) l = sprintf("%2d%s", k, k < 8 ? " " c[k + 1] : k < 16 ? " bright " c[k - 7] : "")
          gsub(/_/, " ", l)
          rgb = hx(substr(v, 2, 2)) ";" hx(substr(v, 4, 2)) ";" hx(substr(v, 6, 2))
          p = path[k]; if (index(p, home) == 1) p = "~/" substr(p, length(home) + 1)
          p = p == "" ? "" : p ":" line[k]
          if (conf[k] != "" && conf[k] != v) p = p "  (" conf[k] " there)"
          printf "term:%s\t%s \033[48;2;%sm      \033[0m %-21s %s  %s%s%s\t%s\t38;2;%s\t%s\t%s\t%s\n",
            k, (k in orig ? M "●" R : " "), rgb, l, v, D, p, R, v, rgb, path[k], line[k], conf[k]
        }
      }'
  )"
  if [[ -z "$rows" ]]; then
    fzx::note_row 1 "no colors to show: ${kind:-the terminal} did not answer, and only alacritty's and kitty's config files are read"
    return 0
  fi
  fzx::require header
  fzx::header_print 1 "$(colors::sort_column term "${FZX_SORT:-}")" "" 8 0 NAME 21 0 VALUE 8 0 FROM 0 0
  printf '%s\n' "$rows"
}

# colors::_term_swap <file> <awk program> [awk args...]: the file rewritten by the program (in place, so a link and
# the mode stay); unchanged when that fails
colors::_term_swap() {
  local file="$1" prog="$2" tmp rc
  shift 2
  fzx::mktemp tmp || return
  awk "$@" "$prog" "$file" > "$tmp" && [[ -s "$tmp" ]] && command cat -- "$tmp" > "$file"
  rc=$?
  rm -f -- "$tmp"
  return "$rc"
}

# colors::term_set <name> <#rrggbb|-> <error var>: the value into the config file that sets it, over the old one (its
# quotes and comments stay); one set nowhere is added beside its like; "-" takes its line out. The terminal reads the
# file again by itself (alacritty) or is told to (kitty). The value it had goes to state/term_orig, once
colors::term_set() {
  local _name="$1" _new="$2" _kind _pid _main _all _row _old="-" _file="" _line="" _dir="" _sec="" _key="" _hex='[0-9a-fA-F]'
  printf -v "$3" '%s' ""
  colors::term_find _kind _pid _main
  if [[ -z "$_main" ]]; then
    printf -v "$3" '%s' "no config file to write: only alacritty's and kitty's are"
    return 1
  fi
  _all="$(colors::term_config "$_kind" "$_main")"
  _row="$(awk -F'\t' -v n="$_name" '$1 == n' <<< "$_all")"
  [[ -n "$_row" ]] && IFS=$'\t' read -r _ _old _file _line <<< "$_row"
  case "$_name" in
    foreground | background | bright_foreground | dim_foreground) _sec=primary _key="$_name" ;;
    cursor) _sec=cursor _key=cursor ;;
    cursor_text) _sec=cursor _key=text ;;
    selection_*) _sec=selection _key="${_name#selection_}" ;;
    dim_*) _sec=dim _key="${_name#dim_}" ;;
    [0-7]) _sec=normal _key="${COLORS_TERM_16[_name]}" ;;
    [89] | 1[0-5]) _sec=bright _key="${COLORS_TERM_16[_name - 8]}" ;;
  esac
  if [[ -z "$_file" ]]; then
    [[ "$_new" == - ]] && return 0
    # beside its like: a file that has its section, else the last one that sets a color
    _file="$(awk -F'\t' '{ print $3 }' <<< "$_all" | awk '!s[$0]++' | while IFS= read -r f; do
      grep -qE "^[[:space:]]*\[colors\.$_sec\]" "$f" 2> /dev/null && printf '%s\n' "$f"
    done | tail -n 1)"
    [[ -n "$_file" ]] || _file="$(awk -F'\t' 'NF { f = $3 } END { print f }' <<< "$_all")"
    if [[ -z "$_file" || -z "$_sec" ]]; then
      printf -v "$3" '%s' "not set in any config file, and no file sets colors to add it to"
      return 1
    fi
    # inline tables and dotted keys are not read here: a section added beside them could be a second one
    if [[ "$_kind" == alacritty ]] && grep -qE "^[[:space:]]*(colors\.)?${_sec}[[:space:]]*[.=]" "$_file"; then
      printf -v "$3" '%s' "${_file##*/} sets colors in a form fzx does not edit (inline or dotted)"
      return 1
    fi
  fi
  [[ -w "$_file" ]] || { printf -v "$3" '%s' "cannot write $_file"; return 1; }
  if [[ -n "$_line" && "$_new" == - ]]; then
    colors::_term_swap "$_file" 'NR != n' -v n="$_line" || _row=fail
  elif [[ -n "$_line" ]]; then
    # shellcheck disable=SC2016  # awk's $0
    colors::_term_swap "$_file" 'NR == n { if (match($0, /0x'"$_hex"'+/)) v = "0x" substr(v, 2); sub(/(#|0x)'"$_hex"'+/, v) } { print }' \
      -v n="$_line" -v v="$_new" || _row=fail
  elif [[ "$_kind" == kitty ]]; then
    case "$_name" in
      cursor_text) _key=cursor_text_color ;;
      selection_text) _key=selection_foreground ;;
      [0-9]*) _key="color$_name" ;;
      *) _key="$_name" ;;
    esac
    colors::_term_swap "$_file" '{ print } END { print add }' -v add="$_key $_new" || _row=fail
  else
    # shellcheck disable=SC2016  # awk's $0
    colors::_term_swap "$_file" '
      { print }
      !d && $0 ~ ("^[ \t]*\\[colors\\." sec "\\]") { printf "%s = \"%s\"\n", key, v; d = 1 }
      END { if (!d) printf "\n[colors.%s]\n%s = \"%s\"\n", sec, key, v }' -v sec="$_sec" -v key="$_key" -v v="$_new" || _row=fail
  fi
  [[ "$_row" == fail ]] && { printf -v "$3" '%s' "could not write $_file"; return 1; }
  if [[ -n "${FZX_SESSION_DIR:-}" ]] && colors::theme_dir _dir; then
    awk -F'\t' -v n="$_name" '$1 == n { f = 1 } END { exit !f }' "$_dir/state/term_orig" 2> /dev/null ||
      printf '%s\t%s\n' "$_name" "$_old" >> "$_dir/state/term_orig"
    [[ "$_new" == - ]] || fzx::_kv_set "$_dir/state/term_wait" "$_name"$'\t'"$_new"
  fi
  # a tmux with a palette of its own (pane-colours) draws from that: it gets the color too
  if [[ -n "${TMUX:-}" && "$_name" =~ ^[0-9]+$ && -n "$(command tmux show-options -gwv "pane-colours[$_name]" 2> /dev/null)" ]]; then
    if [[ "$_new" == - ]]; then
      command tmux set-option -gwu "pane-colours[$_name]"
    else
      command tmux set-option -gw "pane-colours[$_name]" "$_new"
    fi
  fi
  # kitty reads its config again on SIGUSR1
  [[ "$_kind" == kitty && -n "$_pid" ]] && kill -USR1 "$_pid" 2> /dev/null
  return 0
}

# colors::term_reset <term:NAME...>: the values they had before this session's edits
colors::term_reset() {
  local dir id name old err n=0 tmp f
  colors::theme_dir dir || return 1
  f="$dir/state/term_orig"
  for id; do
    name="${id#term:}"
    old="$(awk -F'\t' -v n="$name" '$1 == n { print $2 }' "$f" 2> /dev/null)"
    [[ -n "$old" ]] || continue
    colors::term_set "$name" "$old" err || { printf 'colors: %s\n' "$err" >&2; return 1; }
    fzx::mktemp tmp || return
    awk -F'\t' -v n="$name" '$1 != n' "$f" > "$tmp"
    command cat -- "$tmp" > "$f"
    rm -f -- "$tmp"
    # what the terminal said is older than this
    if [[ -r "$dir/state/term_live" ]]; then
      fzx::_kv_set "$dir/state/term_live" "$(awk -F'\t' -v n="$name" '$1 != n' "$dir/state/term_live")"
    fi
    n=$((n + 1))
  done
  ((n)) || { printf 'colors: not changed in this session\n' >&2; return 1; }
}

# colors::term_edit <term:NAME>: the config file in the editor, at the line that sets the color
colors::term_edit() {
  local kind main file="" line="" editor=() _
  colors::term_find kind _ main
  IFS=$'\t' read -r _ _ file line < <(colors::term_config "$kind" "$main" | awk -F'\t' -v n="${1#term:}" '$1 == n')
  [[ -n "$file" ]] || file="$main"
  [[ -n "$file" ]] || { printf "colors: no config file: only alacritty's and kitty's are read\n" >&2; return 1; }
  fzx::require go
  fzx::go_editor editor
  command "${editor[@]}" ${line:+"+$line"} -- "$file"
}

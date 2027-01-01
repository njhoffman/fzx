#!/usr/bin/env bash
# keys: which keys are taken (fzx, the user's fzf options, fzf's defaults) and which are free.
# `fzx keys [KEY...]` prints the page; the help key (f1) runs it with the keys the screen binds.

# fzf's default bindings (fzf 0.77 man page, AVAILABLE ACTIONS; alt-z since 0.76), "key<TAB>action"
FZX_FZF_DEFAULT_BINDS='alt-b	backward-word
alt-bs	backward-kill-word
alt-d	kill-word
alt-down	down-match
alt-f	forward-word
alt-left	backward-word
alt-right	forward-word
alt-/	toggle-wrap-word
alt-up	up-match
alt-z	toggle-zoom
bspace	backward-delete-char
btab	toggle+up
ctrl-a	beginning-of-line
ctrl-b	backward-char
ctrl-bspace	backward-delete-char
ctrl-c	abort
ctrl-d	delete-char/eof
ctrl-e	end-of-line
ctrl-f	forward-char
ctrl-g	abort
ctrl-h	backward-delete-char
ctrl-j	down
ctrl-k	up
ctrl-l	clear-screen
ctrl-n	down-match
ctrl-p	up-match
ctrl-q	abort
ctrl-/	toggle-wrap-word
ctrl-u	unix-line-discard
ctrl-w	unix-word-rubout
ctrl-y	yank
del	delete-char
double-click	accept
down	down
end	end-of-line
enter	accept
esc	abort
home	beginning-of-line
left	backward-char
pgdn	page-down
pgup	page-up
right	forward-char
shift-down	preview-down
shift-left	backward-word
shift-right	forward-word
shift-up	preview-up
tab	toggle+down
up	up'

# fzx::key_name <key> <var>: fzf's synonyms folded into one name
fzx::key_name() {
  local _k="$1"
  case "$_k" in
    return | ctrl-m) _k=enter ;;
    ctrl-i) _k=tab ;;
    shift-tab) _k=btab ;;
    bs) _k=bspace ;;
    page-up) _k=pgup ;;
    page-down) _k=pgdn ;;
    delete) _k=del ;;
    backspace) _k=bspace ;;
    alt-bspace | alt-backspace) _k=alt-bs ;;
    ctrl-bs | ctrl-backspace) _k=ctrl-bspace ;;
    ctrl-alt-bs | ctrl-alt-backspace) _k=ctrl-alt-bspace ;;
    ctrl-_) _k=ctrl-/ ;;
    ctrl-6) _k=ctrl-^ ;;
  esac
  printf -v "$2" '%s' "$_k"
}

# fzx::key_hint <FZX_KEYS name> <var> [default]: the key a hint names, as key_label shows it: the first of the
# entry's keys (the default when the entry is unset, as in a module run on its own). Hints name keys through this,
# never a key written into the text
fzx::key_hint() {
  local _k="${FZX_KEYS[$1]:-${3:-}}"
  fzx::key_label "${_k%%,*}" "$2"
}

# fzx::action_hint <kind> <name> <var> [default]: the key of one of the module's rows (an action's, a toggle's), as
# key_label shows it: its first key, from the session's rows (else the module's own); the default when no row of
# that name has a key (a module run on its own, a row a user turned off). Hints name a row's key through this
fzx::action_hint() {
  local _ah=""
  if ! ((${#FZX_COMP[@]})) && [[ -n "${FZX_MODULE_DIR:-}${FZX_SESSION_DIR:-}" ]]; then
    fzx::require components && fzx::comp_load_session 2> /dev/null
  fi
  declare -F fzx::comp_field > /dev/null && fzx::comp_field "$1" "$2" key _ah 2> /dev/null || :
  [[ -n "$_ah" && "$_ah" != - ]] || _ah="${4:-}"
  fzx::key_label "${_ah%%,*}" "$3"
}

# fzx::keys_label <key,key...> <var>: each key of a list as key_label shows it, joined with ", "
fzx::keys_label() {
  local _ks _k _l _out=""
  IFS=, read -ra _ks <<< "$1"
  for _k in "${_ks[@]}"; do
    fzx::key_label "$_k" _l
    _out+="${_out:+, }$_l"
  done
  printf -v "$2" '%s' "$_out"
}

# fzx::key_label <key> <var> [style]: how a key is shown (FZX_KEY_STYLE, or the style given): full (fzf's
# name, ctrl-x alt-left), short (^X M-x C-M-left S-up) or glyph (⌃X ⌥x ⌃⌥← ⇧↑). Only for display: config
# and binds keep fzf's names.
fzx::key_label() {
  local _k="$1" _style="${3:-${FZX_KEY_STYLE:-full}}" _mods="" _base _out=""
  if [[ "$_style" != short && "$_style" != glyph ]]; then
    printf -v "$2" '%s' "$_k"
    return
  fi
  _base="$_k"
  # the modifiers in front; a trailing "-" (alt--) is the key itself
  while [[ "$_base" =~ ^(ctrl|alt|shift)-(.+)$ ]]; do
    _mods+="${BASH_REMATCH[1]:0:1}"
    _base="${BASH_REMATCH[2]}"
  done
  # alt-X (alt and a capital) is alt-shift-x
  [[ "$_base" =~ ^[A-Z]$ ]] && _mods+=s
  [[ "$_base" == btab || "$_base" == shift-tab ]] && _mods+=s _base=tab
  if [[ "$_style" == short ]]; then
    if [[ "$_mods" == c && ${#_base} -eq 1 ]]; then
      _out="^${_base^^}"
    else
      [[ "$_mods" == *c* ]] && _out+="C-"
      [[ "$_mods" == *a* ]] && _out+="M-"
      [[ "$_mods" == *s* && ! "$_base" =~ ^[A-Z]$ ]] && _out+="S-"
      _out+="$_base"
    fi
  else
    [[ "$_mods" == *c* ]] && _out+="⌃"
    [[ "$_mods" == *a* ]] && _out+="⌥"
    [[ "$_mods" == *s* ]] && _out+="⇧"
    case "$_base" in
      left) _base="←" ;; right) _base="→" ;; up) _base="↑" ;; down) _base="↓" ;;
      enter | return) _base="↵" ;; tab) _base="⇥" ;; bspace | bs) _base="⌫" ;; del | delete) _base="⌦" ;;
      esc) _base="⎋" ;; space) _base="␣" ;; home) _base="↖" ;; end) _base="↘" ;;
      pgup | page-up) _base="⇞" ;; pgdn | page-down) _base="⇟" ;;
      f[0-9]*) _base="F${_base#f}" ;;
      [a-z]) [[ "$_mods" == *c* ]] && _base="${_base^^}" ;;
    esac
    _out+="$_base"
  fi
  printf -v "$2" '%s' "$_out"
}

# fzx::pad <text> <width>: the text padded with spaces to width characters (printf pads by bytes)
fzx::pad() {
  local _n=$(($2 - ${#1}))
  ((_n > 0)) || _n=0
  printf '%s%*s' "$1" "$_n" ""
}

# fzx::user_binds: "key<TAB>action" for every --bind in FZF_DEFAULT_OPTS_FILE, then FZF_DEFAULT_OPTS
# (later wins, as in fzf). The options are split into shell words without evaluating anything (single and
# double quotes, backslash escapes and continuations, # comments at the start of a word). A --bind value
# may hold several bindings: a comma starts a new one when what follows up to the next ":" looks like a
# key name. Newlines inside an action become spaces.
fzx::user_binds() {
  {
    [[ -n "${FZF_DEFAULT_OPTS_FILE:-}" && -r "$FZF_DEFAULT_OPTS_FILE" ]] && cat -- "$FZF_DEFAULT_OPTS_FILE"
    printf '\n%s\n' "${FZF_DEFAULT_OPTS:-}"
  } | awk '
    function word(w) { if (next_bind) { binds(w); next_bind = 0 }
      else if (w == "--bind") next_bind = 1
      else if (substr(w, 1, 7) == "--bind=") binds(substr(w, 8)) }
    function binds(s,   c, key, rest, act, i, tail, k) {
      gsub(/\n/, " ", s)
      while (length(s)) {
        c = index(s, ":"); if (c < 2) return
        key = substr(s, 1, c - 1); rest = substr(s, c + 1); act = rest; s = ""
        for (i = 1; i <= length(rest); i++) {
          if (substr(rest, i, 1) != ",") continue
          tail = substr(rest, i + 1); k = index(tail, ":")
          if (k > 1 && k <= 16 && substr(tail, 1, k - 1) ~ /^[A-Za-z0-9_\/?-]+$/) {
            act = substr(rest, 1, i - 1); s = tail; break }
        }
        printf "%s\t%s\n", key, act
      } }
    { text = text $0 "\n" }
    END {
      n = length(text); w = ""; have = 0; q = ""
      for (i = 1; i <= n; i++) {
        c = substr(text, i, 1)
        if (q == "\047") { if (c == "\047") q = ""; else w = w c }
        else if (q == "\"") {
          if (c == "\"") q = ""
          else if (c == "\\" && index("\"\\$`\n", substr(text, i + 1, 1))) { i++; if (substr(text, i, 1) != "\n") w = w substr(text, i, 1) }
          else w = w c }
        else if (c == "\047" || c == "\"") { q = c; have = 1 }
        else if (c == "\\") { i++; if (substr(text, i, 1) != "\n") { w = w substr(text, i, 1); have = 1 } }
        else if (c ~ /[ \t\n]/) { if (have) word(w); w = ""; have = 0 }
        else if (c == "#" && !have) { while (i <= n && substr(text, i, 1) != "\n") i++ }
        else { w = w c; have = 1 }
      }
      if (have) word(w)
    }'
}

# fzx::keys_conflicts: the keys fzx and its modules bind that something takes before fzf sees them (tmux's root
# table, i3, the terminal: lib/keys_outside.sh), a row each: the key, who takes it and when, what it does in fzx.
# tmux's do reach a screen in a tmux popup. Exits 1 when there are any
fzx::keys_conflicts() {
  local -A st=() src=() what=() seen=()
  local k a s w name dir key desc note n=0 ks=()
  fzx::require keys_outside components config
  while IFS=$'\t' read -r k a s w; do
    [[ "$s" == remap ]] && continue
    st[$k]="$s" src[$k]="$a" what[$k]="$w"
  done < <(fzx::outside_keys)
  fzx::require complete
  while IFS=$'\t' read -r name key desc; do
    ks=()
    fzx::split_keys "$key" ks
    for k in "${ks[@]}"; do
      fzx::key_name "$k" k
      [[ -n "${st[$k]:-}" && -z "${seen[$name $k $desc]:-}" ]] || continue
      seen[$name $k $desc]=1
      note="${what[$k]:-?}"
      [[ "${st[$k]}" == passes ]] && note+=", not always"
      printf '%-12s %-13s %s  (%s: %s)\n' "$k" "$name" "$desc" "${src[$k]}" "$note"
      n=$((n + 1))
    done
  done < <(
    fzx::config_load
    for k in "${!FZX_KEYS[@]}"; do
      [[ "$k" == *.* ]] || printf 'fzx\t%s\t%s\n' "${FZX_KEYS[$k]}" "${k//_/ }"
    done | sort
    # its own actions (copy, view), the same on every screen
    fzx::_comp_read "$FZX_ROOT/config/components.tsv" | while IFS=$'\t' read -r a s key _ _; do
      [[ "$key" == - ]] || printf 'fzx\t%s\t%s %s\n' "$key" "$a" "$s"
    done
    while IFS=$'\t' read -r name dir; do
      (
        # shellcheck disable=SC2034  # read by the config and the table
        FZX_MODULE="$name" FZX_MODULE_DIR="$dir"
        fzx::config_load "$dir" "$name"
        for k in "${!FZX_KEYS[@]}"; do
          [[ "$k" == "$name".* ]] && printf '%s\t%s\t%s\n' "$name" "${FZX_KEYS[$k]}" "${k#*.}"
        done | sort
        fzx::comp_load "$dir" "$name"
        for k in "${FZX_COMP[@]}"; do
          IFS=$'\t' read -r a s key _ w <<< "$k"
          [[ "$key" == - || "$key" == reload || ",$w," == *,builtin,* ]] || printf '%s\t%s\t%s %s\n' "$name" "$key" "$a" "$s"
        done
      ) 2> /dev/null
    done < <(fzx::_complete_dirs)
  )
  ((n == 0))
}

# fzx::keys_own: "key<TAB>what it does" for the keys fzx takes on every screen (FZX_KEYS without a module's own)
fzx::keys_own() {
  local name key keys=()
  for name in "${!FZX_KEYS[@]}"; do
    [[ "$name" == *.* || -z "${FZX_KEYS[$name]}" ]] && continue
    fzx::split_keys "${FZX_KEYS[$name]}" keys
    for key in "${keys[@]}"; do printf '%s\t%s\n' "$key" "${name//_/ }"; done
  done
  # the toggles' digits, and those digits shifted (lib/opts.sh)
  ((${FZX_TOGGLE_DIGIT_KEYS:-1})) || return 0
  for key in 1 2 3 4 5 6 7 8; do printf 'alt-%s\ttoggle %s\n' "$key" "$key"; done
  name='!@#$%&*' keys=(1 2 3 4 5 7 8)
  for key in 0 1 2 3 4 5 6; do printf 'alt-%s\ttoggle %s\n' "${name:key:1}" "${keys[key]}"; done
}

# fzx::_key_known <key>: fzf has a key of this name
fzx::_key_known() {
  local k="$1" named=' enter tab btab esc space bspace bs del delete insert up down left right home end page-up page-down pgup pgdn '
  while [[ "$k" =~ ^(ctrl|alt|shift)-(.+)$ ]]; do k="${BASH_REMATCH[2]}"; done
  [[ "$k" == ? || "$named" == *" $k "* || "$k" =~ ^f([1-9]|1[0-2])$ || "$k" =~ ^(double|left|right|shift-left|shift-right)-click$ || "$k" == backspace || "$k" == return ]]
}

# fzx::keys_page [ENTRY...]: the shortcuts page (the help key, f1). Each ENTRY is one of
#   m:MODULE                              the screen's module (its section title)
#   k:SCOPE<TAB>KEY<TAB>DESCRIPTION       a key the screen binds; SCOPE is the module's name or "fzx"
#   c:KIND<TAB>NAME<TAB>KEY<TAB>DESC      a component row (mode, toggle, sort, action)
#   KEY                                   by hand (`fzx keys ctrl-r`): only what these keys do
#   s:STYLE                               how keys are shown (FZX_KEY_STYLE: full, short, glyph)
#   l:grid                                the grid layout: every key by modifier, colored by who binds it
# With --toggle first, it prints the fzf actions for the help key instead: the list, the grid when the list is
# what the key showed last (FZF_ACTION is still its show-preview), then the regular preview again.
# Sections: the components, this screen's keys, fzx's keys, the global keys (the user's FZF_DEFAULT_OPTS(_FILE)
# binds, then fzf's defaults; the first that binds a key wins), then the free keys. A key fzx takes
# over from a global binding says what it shadows.
fzx::keys_page() {
  if [[ "${1:-}" == --toggle ]]; then
    shift
    local cmd
    if [[ "${FZF_ACTION:-}" == show-preview ]]; then
      printf -v cmd '%q ' "$FZX_BIN" keys "$@" l:grid
      # ignore: what FZF_ACTION shows next, so a third press turns the page off
      printf 'ignore+preview:%s' "$cmd"
    elif [[ "${FZF_ACTION:-}" == ignore ]]; then
      # the regular preview back; put() (nothing typed) so FZF_ACTION moves on, and a fourth press is the list
      printf 'refresh-preview+put()'
    else
      printf -v cmd '%q ' "$FZX_BIN" keys "$@"
      printf 'show-preview+preview:%s' "$cmd"
    fi
    return 0
  fi
  fzx::require config
  fzx::config_colors
  local -A user=() def=() all=() mine=()
  local module="" entry k a name scope desc width rows_mod=() rows_fzx=() comps=() layout=list label
  local FZX_KEY_STYLE="${FZX_KEY_STYLE:-full}"
  local r=$'\e[0m' b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m"
  local cap=$'\e['"${FZX_COLORS[help_key]:-1;38;5;255;48;5;236}m"
  width="${FZF_PREVIEW_COLUMNS:-${COLUMNS:-80}}"
  # the screen's mode (its session's, which follows in-place switches) and the module's modes: a key
  # whose description is scoped by mode ("status: stage; log: cherry-pick") shows this mode's part, and
  # is left out where no part names the mode
  local cur_mode="${FZX_MODE:-}" modes=() prefix scoped
  [[ -n "${FZX_SESSION_DIR:-}" && -f "$FZX_SESSION_DIR/state/mode" ]] && cur_mode="$(< "$FZX_SESSION_DIR/state/mode")"
  for entry in "$@"; do
    [[ "$entry" == c:mode$'\t'* ]] || continue
    IFS=$'\t' read -r _ name _ <<< "${entry#c:}"
    modes+=("$name")
  done
  fzx::require components
  # by hand, no screen gives its keys: fzx's own are read from the settings, and the keys named are what is shown
  local only=() hand=1
  for entry in "$@"; do [[ "$entry" == [a-z]:?* ]] && hand=0; done
  if ((hand)); then
    for entry in "$@"; do
      [[ "$entry" != -* || "$entry" == - ]] || { printf 'fzx: keys: unknown switch: %s\n' "$entry" >&2; return 2; }
      fzx::key_name "$entry" name
      fzx::_key_known "$name" || { printf 'fzx: keys: no such key: %s\n' "$entry" >&2; return 2; }
      only+=("$name")
    done
    fzx::config_load
    set --
    while IFS= read -r entry; do set -- "$@" "k:fzx"$'\t'"$entry"; done < <(fzx::keys_own | LC_ALL=C sort)
  fi
  for entry in "$@"; do
    case "$entry" in
      m:*) module="${entry#m:}" ;;
      s:*) FZX_KEY_STYLE="${entry#s:}" ;;
      l:*) layout="${entry#l:}" ;;
      c:*) comps+=("${entry#c:}") ;;
      k:*)
        IFS=$'\t' read -r scope k desc <<< "${entry#k:}"
        fzx::key_name "$k" name
        [[ -n "${mine[$name]:-}" ]] && continue
        if [[ "$scope" != fzx ]] && ((${#modes[@]})); then
          prefix=""
          [[ "$desc" =~ ^((default )?action: ) ]] && prefix="${BASH_REMATCH[1]}"
          # bound but idle in this mode: taken (not free), not listed
          if ! fzx::mode_desc "${desc#"$prefix"}" "$cur_mode" scoped "${modes[@]}"; then
            mine[$name]="$scope" all[$name]=1
            continue
          fi
          desc="$prefix$scoped"
        fi
        mine[$name]="$scope" all[$name]=1
        if [[ "$scope" == fzx ]]; then rows_fzx+=("$name"$'\t'"$desc"); else rows_mod+=("$name"$'\t'"$desc"); fi
        ;;
      *)
        fzx::key_name "$entry" name
        [[ -n "${mine[$name]:-}" ]] && continue
        mine[$name]=fzx all[$name]=1
        rows_fzx+=("$name"$'\t')
        ;;
    esac
  done
  while IFS=$'\t' read -r k a; do
    [[ -n "$k" ]] || continue
    fzx::key_name "$k" name
    user[$name]="$a" all[$name]=1
  done < <(fzx::user_binds)
  while IFS=$'\t' read -r k a; do
    def[$k]="$a" all[$k]=1
  done <<< "$FZX_FZF_DEFAULT_BINDS"
  # keys taken before fzf sees them (lib/keys_outside.sh): by tmux, i3 or the terminal
  local -A out_st=() out_src=() out_what=()
  local out_keys=() st w
  if [[ -n "${FZX_KEYS_OUTSIDE-tmux i3 alacritty}" ]]; then
    fzx::require keys_outside
    while IFS=$'\t' read -r k a st w; do
      out_st[$k]="$st" out_src[$k]="$a" out_what[$k]="$w"
      out_keys+=("$k")
    done < <(fzx::outside_keys)
  fi

  # _keys_title <color key> <title> <subtitle>
  _keys_title() {
    local c=$'\e['"${FZX_COLORS[$1]:-1}m"
    printf '\n%s▌ %s%s  %s%s%s\n' "$c" "$2" "$r" "$d" "$3" "$r"
  }
  # _keys_row <key> <description> [note] [tag]: a keycap, an optional source tag ("yours", "fzf"), the
  # description and the dim note (what it shadows), cut to the preview's width
  _keys_row() {
    local key="$1" text="$2" note="${3:-}" tag="${4:-}" room kw="${keyw:-12}"
    room=$((width - kw - 7 - (${#tag} ? 7 : 0)))
    ((room < 20)) && room=20
    # the note gives way first (down to 12 columns), then the description
    if [[ -n "$note" ]]; then
      local fit=$((room - ${#text} - 2))
      ((fit < 12)) && fit=12
      ((${#note} > fit)) && note="${note:0:fit-1}…"
      ((${#text} + ${#note} + 2 > room)) && text="${text:0:room-${#note}-3}…"
      note="  $d$note$r"
    fi
    ((${#text} > room)) && text="${text:0:room-1}…"
    case "$tag" in
      yours) tag=$'\e['"${FZX_COLORS[help_global]:-1}m"'yours '"$r " ;;
      fzf) tag="${d}fzf   $r " ;;
      tmux) tag=$'\e['"${FZX_COLORS[help_outside]:-1}m"'tmux  '"$r " ;;
      i3) tag=$'\e['"${FZX_COLORS[help_outside]:-1}m"'i3    '"$r " ;;
      alacritty) tag=$'\e['"${FZX_COLORS[help_outside]:-1}m"'term  '"$r " ;;
    esac
    fzx::key_label "$key" label
    # padded by characters here (fzx::pad's subshell per row added up on a long page)
    local padn=$((kw - ${#label}))
    ((padn < 0)) && padn=0
    printf '  %s %s%*s %s %s%s%s\n' "$cap" "$label" "$padn" "" "$r" "$tag" "$text" "$note"
  }
  # _keys_outside_note <key> <var>: what keeps a key from reaching fzf (taken, or typed as another key, by
  # tmux, i3 or the terminal), "" for none; into <var>, no subshell per key
  _keys_outside_note() {
    case "${out_st[$1]:-}" in
      taken) printf -v "$2" 'taken by %s: %s' "${out_src[$1]}" "${out_what[$1]:-?}" ;;
      remap) printf -v "$2" '%s sends %s' "${out_src[$1]}" "${out_what[$1]}" ;;
      passes) printf -v "$2" '%s takes it in some cases' "${out_src[$1]}" ;;
      *) printf -v "$2" '' ;;
    esac
  }
  # what a fzx key takes over from the global bindings
  _keys_shadow() {
    local key="$1"
    if [[ -n "${out_st[$key]:-}" ]]; then
      local _n
      _keys_outside_note "$key" _n
      printf '%s' "$_n"
    elif [[ -n "${user[$key]+set}" ]]; then
      printf 'over yours: %.30s' "${user[$key]}"
    elif [[ -n "${def[$key]:-}" ]]; then
      printf 'over fzf: %s' "${def[$key]}"
    fi
  }

  local row version
  if ((${#only[@]})); then
    for name in "${only[@]}"; do
      desc="" a=""
      for row in "${rows_fzx[@]}"; do [[ "${row%%$'\t'*}" == "$name" ]] && desc="${row#*$'\t'}"; done
      if [[ -n "${mine[$name]:-}" ]]; then _keys_row "$name" "fzx: ${desc:--}" "$(_keys_shadow "$name")"
      elif [[ -n "${user[$name]+set}" ]]; then _keys_row "$name" "${user[$name]}" "${def[$name]:+over fzf: ${def[$name]}}" yours
      elif [[ -n "${def[$name]:-}" ]]; then _keys_outside_note "$name" a; _keys_row "$name" "${def[$name]}" "$a" fzf
      else _keys_outside_note "$name" a; _keys_row "$name" "${a:-free: nothing binds it}"; fi
    done
    return 0
  fi
  # the f1 page (a screen's module given) opens with the version
  if [[ -n "$module" ]]; then
    local age=""
    fzx::version version
    fzx::version_age "$version" age
    printf '%sfzx %s%s' "$d" "$version" "$r"
    [[ -n "$age" ]] && printf ' %s(%s)%s' $'\e['"${FZX_COLORS[help_age]:-38;5;114}m" "$age" "$r"
    printf '\n'
  fi
  if [[ "$layout" == grid ]]; then
    fzx::_keys_grid
    return
  fi
  # the components: names, their keys in brackets; the action menu reaches actions without keys
  if ((${#comps[@]})); then
    _keys_title help_module components "modes, toggles, search scopes, sort orders, actions"
    local kind line=""
    for kind in mode toggle scope sort action; do
      line=""
      for row in "${comps[@]}"; do
        IFS=$'\t' read -r k name a desc <<< "$row"
        [[ "$k" == "$kind" ]] || continue
        # a sort order, scope or action of other modes only: not this screen's
        [[ "$k" == sort || "$k" == scope || "$k" == action ]] && ((${#modes[@]})) && ! fzx::mode_desc "$desc" "$cur_mode" scoped "${modes[@]}" && continue
        line+="${line:+  }$name"
        if [[ -n "$a" && "$a" != - ]]; then
          local ks=() kl=() kk
          fzx::split_keys "$a" ks
          for kk in "${ks[@]}"; do fzx::key_label "$kk" label; kl+=("$label"); done
          line+=" ${d}[$(IFS=,; printf '%s' "${kl[*]}")]$r"
        fi
      done
      [[ -n "$line" ]] && printf '  %s%-8s%s %s\n' "$b" "${kind}s" "$r" "$line"
    done
  fi

  if ((${#rows_mod[@]})); then
    _keys_title help_module "${module:-this screen}" "this screen's keys"
    for row in "${rows_mod[@]}"; do
      IFS=$'\t' read -r k desc <<< "$row"
      _keys_row "$k" "${desc:--}" "$(_keys_shadow "$k")"
    done
  fi
  if ((${#rows_fzx[@]})); then
    _keys_title help_fzx fzx "every fzx screen"
    for row in "${rows_fzx[@]}"; do
      IFS=$'\t' read -r k desc <<< "$row"
      _keys_row "$k" "${desc:--}" "$(_keys_shadow "$k")"
    done
  fi

  _keys_title help_global global "your fzf options, then fzf's defaults"
  local what src
  while IFS= read -r k; do
    [[ -n "${mine[$k]:-}" ]] && continue
    if [[ -n "${user[$k]+set}" ]]; then
      what="${user[$k]}" src=""
      [[ -n "${def[$k]:-}" && "${def[$k]}" != "$what" ]] && src="over fzf: ${def[$k]}"
      [[ -n "${out_st[$k]:-}" ]] && _keys_outside_note "$k" src
      _keys_row "$k" "$what" "$src" yours
    else
      _keys_outside_note "$k" src
      _keys_row "$k" "${def[$k]}" "$src" fzf
    fi
  done < <(printf '%s\n' "${!all[@]}" | LC_ALL=C sort)

  # outside: tmux's root table, i3, the terminal's bindings, in their order. A remap shows the key pressed and
  # what fzf gets (FZX_KEYS_REMAP_SHOW=target: the key fzf gets and the key that types it)
  if ((${#out_keys[@]})); then
    local srcs="" s
    for s in ${FZX_KEYS_OUTSIDE-tmux i3 alacritty}; do
      [[ " ${out_src[*]} " == *" $s "* ]] && srcs+="${srcs:+, }$s"
    done
    _keys_title help_outside "$srcs" "keys taken before fzf sees them"
    # the key column as wide as the longest key (ctrl-shift-enter), up to 18
    local keyw=12
    for k in "${out_keys[@]}"; do
      if [[ "${out_st[$k]}" == remap && "${FZX_KEYS_REMAP_SHOW:-original}" == target ]]; then
        fzx::key_label "${out_what[$k]}" label
      else
        fzx::key_label "$k" label
      fi
      ((${#label} > keyw)) && keyw=${#label}
    done
    ((keyw > 18)) && keyw=18
    for k in "${out_keys[@]}"; do
      case "${out_st[$k]}" in
        taken) _keys_row "$k" "${out_what[$k]:--}" "" "${out_src[$k]}" ;;
        passes) _keys_row "$k" "${out_what[$k]:--}" "passed on in some cases" "${out_src[$k]}" ;;
        remap)
          if [[ "${FZX_KEYS_REMAP_SHOW:-original}" == target ]]; then
            _keys_row "${out_what[$k]}" "typed with $k" "" "${out_src[$k]}"
          else
            _keys_row "$k" "sends ${out_what[$k]}" "" "${out_src[$k]}"
          fi
          ;;
      esac
    done
  fi

  # ctrl-h/i/m/[ are bspace/tab/enter/esc to the terminal (ctrl-alt-h/i/m likewise alt-bs/tab/enter), so
  # they are not offered; alt- with punctuation is a set easy to type (alt-[ starts the terminal's escapes)
  local group keys c head room navkeys=(up down left right home end page-up page-down delete)
  _keys_title help_free free "not bound by fzx, your options or fzf, nor taken before fzf"
  for group in ctrl ctrl-alt alt alt-shift nav fn; do
    case "$group" in
      ctrl) keys=(ctrl-{a..z} ctrl-space "ctrl-\\" 'ctrl-]' 'ctrl-^' ctrl-/) ;;
      ctrl-alt) keys=(ctrl-alt-{a..z}) ;;
      alt) keys=(alt-{a..z} alt-{0..9} alt-- alt-_ alt-= alt-. 'alt-,' alt-/ 'alt-;' "alt-'" 'alt-]') ;;
      alt-shift) keys=(alt-{A..Z}) ;;
      nav) keys=("${navkeys[@]/#/ctrl-}" "${navkeys[@]/#/alt-}" "${navkeys[@]/#/shift-}") ;;
      fn) keys=(f{1..12}) ;;
    esac
    # wrapped by characters (fold counts bytes: glyph labels wrapped early), continuations under the first
    line="" head="$(fzx::pad "$group" 10)" room=$((width > 30 ? width - 14 : 16))
    for c in "${keys[@]}"; do
      [[ "$c" == ctrl-[him] || "$c" == ctrl-alt-[him] ]] && continue
      fzx::key_name "$c" name
      [[ -n "${all[$name]:-}" ]] && continue
      [[ "${out_st[$name]:-}" == taken || "${out_st[$name]:-}" == remap ]] && continue
      fzx::key_label "$c" label
      if [[ -n "$line" ]] && ((${#line} + 1 + ${#label} > room)); then
        printf '  %s%s%s %s\n' "$b" "$head" "$r" "$line"
        head="          " line=""
      fi
      line+="${line:+ }$label"
    done
    printf '  %s%s%s %s\n' "$b" "$head" "$r" "${line:-none}"
  done
  printf '\n  %sany cursor movement returns to the normal preview%s\n' "$d" "$r"
}

# fzx::_keys_grid: the keys page as a grid (keys_page's l:grid; reads its user, def, mine, all and out_*): a row
# fzx::_keys_grid_rows: per modifier, "prefix|group|group...", the keys fzf takes with it (test/keys.bats binds
# each one in the installed fzf)
fzx::_keys_grid_rows() {
  local nav="up down left right home end" letters lower upper
  lower="$(printf '%s ' {a..z})" upper="$(printf '%s ' {A..Z})"
  letters="$(printf '%s ' a b c d e f g j k l n o p q r s t u v w x y z)"
  printf '%s\n' \
    "|$(printf 'f%s ' {1..12})|$nav pgup pgdn|tab enter space bspace delete esc insert" \
    "ctrl-|$letters|$nav|space bspace delete \\ ] ^ /" \
    "alt-|$lower|$(printf '%s ' {0..9})|$nav|enter space bspace delete|- _ = . , / ; ' ]" \
    "alt-shift-|$upper|$nav|delete" \
    "shift-|$nav|tab delete" \
    "ctrl-alt-|$lower|$nav|bspace delete" \
    "ctrl-shift-|$nav|delete"
}

# per modifier, the keys fzf knows with it in groups (letters, digits, function keys, movement, editing),
# each in the color of who binds it (this screen, fzx, your options, fzf's defaults) or dim when free
fzx::_keys_grid() {
  local c_mod=$'\e['"${FZX_COLORS[help_module]:-1;38;5;45}m" c_fzx=$'\e['"${FZX_COLORS[help_fzx]:-1;38;5;213}m"
  local c_user=$'\e['"${FZX_COLORS[help_global]:-1;38;5;110}m" c_fzf=$'\e['"${FZX_COLORS[text]:-38;5;252}m" c_free=$'\e['"${FZX_COLORS[faint]:-38;5;238}m"
  local c_out=$'\e['"${FZX_COLORS[help_outside]:-1;38;5;209}m"
  local row prefix groups group key norm cell label head color line len rows
  local legend_out=""
  ((${#out_keys[@]})) && legend_out=" ${c_out}taken before fzf$r"
  printf '\n%s▌ keys%s  %sby modifier:%s %sthis screen%s %sfzx%s %syours%s %sfzf%s%s %sfree%s\n' "$c_mod" "$r" "$d" "$r" \
    "$c_mod" "$r" "$c_fzx" "$r" "$c_user" "$r" "$c_fzf" "$r" "$legend_out" "$c_free" "$r"
  mapfile -t rows < <(fzx::_keys_grid_rows)
  for row in "${rows[@]}"; do
    IFS='|' read -ra groups <<< "$row"
    prefix="${groups[0]}"
    case "${FZX_KEY_STYLE:-full}:$prefix" in
      *:) head="keys" ;;
      short:*) head="$prefix"; head="${head//ctrl-/C-}"; head="${head//alt-/M-}"; head="${head//shift-/S-}" ;;
      glyph:*) head="$prefix"; head="${head//ctrl-/⌃}"; head="${head//alt-/⌥}"; head="${head//shift-/⇧}" ;;
      *) head="$prefix" ;;
    esac
    for group in "${groups[@]:1}"; do
      line="" len=0
      for key in $group; do
        # alt-shift and a letter is fzf's alt-A
        norm="$prefix$key"
        [[ "$prefix" == alt-shift- && "$key" =~ ^[A-Z]$ ]] && norm="alt-$key"
        fzx::key_name "$norm" norm
        # taken before fzf sees it: whoever binds it in fzf, it never fires
        if [[ "${out_st[$norm]:-}" == taken || "${out_st[$norm]:-}" == remap ]]; then
          color="$c_out"
        elif [[ -n "${mine[$norm]:-}" ]]; then
          [[ "${mine[$norm]}" == fzx ]] && color="$c_fzx" || color="$c_mod"
        elif [[ -n "${user[$norm]+set}" ]]; then
          color="$c_user"
        elif [[ -n "${def[$norm]:-}" ]]; then
          color="$c_fzf"
        else
          color="$c_free"
        fi
        cell="$key"
        ((${#key} > 1)) && fzx::key_label "$key" cell
        # wrap under the row's head when the preview is too narrow
        if ((len && 14 + len + 1 + ${#cell} > width)); then
          printf '  %s%s%s%s\n' "$b" "$(fzx::pad "$head" 12)" "$r" "$line"
          head="" line="" len=0
        fi
        ((len)) && line+=" " len=$((len + 1))
        line+="$color$cell$r"
        len=$((len + ${#cell}))
      done
      printf '  %s%s%s%s\n' "$b" "$(fzx::pad "$head" 12)" "$r" "$line"
      head=""
    done
  done
  printf '\n  %sthe help key again: back to the list%s\n' "$d" "$r"
}

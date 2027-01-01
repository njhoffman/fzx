#!/usr/bin/env bash
# components: a module's modes, toggles, search scopes, sort keys and actions, declared in one table.
#
# <module dir>/components.tsv, one row per component (columns split on tabs or on runs of 2+ spaces):
#   kind    name    key     description              flags
#   mode    user    f3      your processes           default
#   toggle  threads alt-t   include threads          on
#   action  term    ctrl-x  send SIGTERM             silent,reload
# kind: mode | toggle | scope | sort | action; key and flags may be "-". A toggle's flag values=A+B+C gives it several
# states: its key goes off, A, B, C, off; on=B starts it there, and bare has the footer name the value alone. If the file is executable it is run
# and its output read as the table (rows can then depend on what is installed or configured).
# ~/.config/fzx/modules/<module>/components.tsv replaces rows by kind+name: a field of "=" keeps the
# module's value, the flag "off" removes the row, rows with new names are added.
# The resolved table is stored in the session (meta/components), so callbacks read it without config.

# fzx::_comp_parse < table: normalized "kind<TAB>name<TAB>key<TAB>description<TAB>flags" rows
fzx::_comp_parse() {
  awk -v src="$1" 'BEGIN { OFS = "\t" }
    /^[ \t]*(#|$)/ { next }
    { line = $0; sub(/^[ \t]+/, "", line); sub(/[ \t]+$/, "", line); gsub(/\t+/, "  ", line)
      n = split(line, f, /  +/)
      if (n < 2 || f[1] !~ /^(mode|toggle|scope|sort|action)$/ || f[2] !~ /^[A-Za-z0-9_-]+$/) {
        printf "fzx: %s:%d: bad component row: %s\n", src, NR, $0 > "/dev/stderr"; next }
      for (i = n + 1; i <= 5; i++) f[i] = "-"
      # a description with a run of spaces of its own: the last field is the flags, all between key and flags
      # the description, its spaces kept (todos copy-line: "TODO.md:LINE ☐  (Pn) ...")
      if (n > 5) { for (i = 5; i < n; i++) f[4] = f[4] "  " f[i]; f[5] = f[n] }
      print f[1], f[2], f[3], f[4], f[5] }'
}

# fzx::_comp_read <file>: a table file's rows (run when executable)
fzx::_comp_read() {
  local file="$1"
  [[ -f "$file" ]] || return 0
  if [[ -x "$file" ]]; then
    # a computed table gets the module's arguments too, shell-quoted (FZX_ARGS_Q: eval "set -- $FZX_ARGS_Q")
    local args_q=""
    ((${#FZX_ARGS[@]})) && printf -v args_q '%q ' "${FZX_ARGS[@]}"
    FZX_MODULE_DIR="$FZX_MODULE_DIR" FZX_MODULE="$FZX_MODULE" FZX_FREEZE_LEFT="${FZX_FREEZE_LEFT:-1}" FZX_ARGS_Q="$args_q" "$file" |
      fzx::_comp_parse "$file"
  else
    # shellcheck disable=SC2094  # the name is only used in error messages
    fzx::_comp_parse "$file" < "$file"
  fi
}

# fzx::comp_load <module_dir> <module>: resolve the table into FZX_COMP (rows) and FZX_MODES
fzx::comp_load() {
  local dir="$1" module="$2"
  FZX_COMP=()
  mapfile -t FZX_COMP < <(
    # 0 = the module's rows, 2 = built-ins (config/components.tsv, only where the module has no row of that
    # kind and name; listed last), 1 = the user's overrides
    { fzx::_comp_read "$dir/components.tsv" | sed 's/^/0\t/'
      fzx::_comp_read "$FZX_ROOT/config/components.tsv" | sed 's/^/2\t/'
      fzx::_comp_read "$FZX_CONFIG_DIR/modules/$module/components.tsv" | sed 's/^/1\t/'; } |
      awk -F'\t' 'BEGIN { OFS = "\t" }
        { key = $2 SUBSEP $3
          if ($1 == 2 && (key in row)) next
          if ($1 != 1 || !(key in row)) { if (!(key in row)) order[++n] = key; if ($1 == 2) builtin[key] = 1; row[key] = $2 OFS $3 OFS $4 OFS $5 OFS $6; next }
          split(row[key], old, "\t")
          for (i = 3; i <= 5; i++) if ($(i + 1) == "=") $(i + 1) = old[i]
          row[key] = $2 OFS $3 OFS $4 OFS $5 OFS $6 }
        END { for (b = 0; b <= 1; b++) for (i = 1; i <= n; i++) {
                if ((order[i] in builtin) != b) continue
                split(row[order[i]], f, "\t"); if (("," f[5] ",") !~ /,off,/) print row[order[i]] } }'
  )
  fzx::_comp_reload_key
  fzx::_comp_modes
}

# fzx::_comp_reload_key: an action row whose key is "reload" takes fzx's reload key (FZX_KEYS[reload_hard],
# ctrl-r): the key is resolved and the row flagged reload-key, so lib/actions.sh binds it in place of
# fzx's plain reload (a module whose source reads a cache: repos' rescan)
fzx::_comp_reload_key() {
  local _i _k _n _key _d _f
  for _i in "${!FZX_COMP[@]}"; do
    IFS=$'\t' read -r _k _n _key _d _f <<< "${FZX_COMP[_i]}"
    [[ "$_k" == action && "$_key" == reload ]] || continue
    _key="${FZX_KEYS[reload_hard]:-ctrl-r}"
    [[ "$_f" == - ]] && _f=reload-key || _f+=",reload-key"
    FZX_COMP[_i]="$_k"$'\t'"$_n"$'\t'"$_key"$'\t'"$_d"$'\t'"$_f"
  done
}

# fzx::comp_load_session: the table stored at launch (callbacks); resolved from the module when a
# session has none (created without a launch, or by an older fzx)
fzx::comp_load_session() {
  FZX_COMP=()
  if [[ -f "$FZX_SESSION_DIR/meta/components" ]]; then
    mapfile -t FZX_COMP < "$FZX_SESSION_DIR/meta/components"
    fzx::_comp_modes
  else
    fzx::comp_load "$FZX_MODULE_DIR" "$FZX_MODULE"
  fi
}

fzx::comp_save() {
  printf '%s\n' "${FZX_COMP[@]}" > "$FZX_SESSION_DIR/meta/components"
}

# FZX_MODES from the mode rows, the "default" one first ("main" when there are none). Rows flagged
# "hidden" go into FZX_MODES_HIDDEN instead: never cycled to, only opened by name (a drill-down such as
# git:commit), and a session opened in one has that mode alone
fzx::_comp_modes() {
  local row name flags def=""
  FZX_MODES=() FZX_MODES_HIDDEN=()
  for row in "${FZX_COMP[@]}"; do
    [[ "$row" == mode$'\t'* ]] || continue
    IFS=$'\t' read -r _ name _ _ flags <<< "$row"
    if [[ ",$flags," == *,hidden,* ]]; then
      FZX_MODES_HIDDEN+=("$name")
      continue
    fi
    FZX_MODES+=("$name")
    [[ -z "$def" && ",$flags," == *,default,* ]] && def="$name"
  done
  ((${#FZX_MODES[@]})) || FZX_MODES=(main)
  # shellcheck disable=SC2034  # read by lib/run.sh
  FZX_MODE_DEFAULT="${def:-${FZX_MODES[0]}}"
}

# fzx::comp_rows <kind>: rows of one kind, in table order
fzx::comp_rows() {
  local row
  for row in "${FZX_COMP[@]}"; do
    [[ "$row" == "$1"$'\t'* ]] && printf '%s\n' "$row"
  done
}

# fzx::comp_has <kind>: the table has at least one row of that kind (no pipe: under pipefail a
# "comp_rows | grep -q" fails when grep exits first and the writer gets SIGPIPE)
fzx::comp_has() {
  local _row
  for _row in "${FZX_COMP[@]}"; do
    [[ "$_row" == "$1"$'\t'* ]] && return 0
  done
  return 1
}

# fzx::comp_field <kind> <name> <key|description|flags> <var>; fails when there is no such row
fzx::comp_field() {
  local _row _k _n _key _desc _flags
  for _row in "${FZX_COMP[@]}"; do
    [[ "$_row" == "$1"$'\t'"$2"$'\t'* ]] || continue
    IFS=$'\t' read -r _k _n _key _desc _flags <<< "$_row"
    case "$3" in
      key) printf -v "$4" '%s' "$_key" ;;
      description) printf -v "$4" '%s' "$_desc" ;;
      flags) printf -v "$4" '%s' "$_flags" ;;
    esac
    return 0
  done
  return 1
}

# fzx::comp_flag <kind> <name> <flag>: the row carries the flag
fzx::comp_flag() {
  # not _flags: comp_field has a local of that name, which would swallow the result
  local __cf_flags
  fzx::comp_field "$1" "$2" flags __cf_flags && [[ ",$__cf_flags," == *",$3,"* ]]
}

# fzx::comp_current: resolve and export FZX_TOGGLES (names that are on, space-separated, table order;
# NAME=VALUE for one with several values)
# and FZX_SORT. Session state wins (state/toggles, state/sort); otherwise the environment (a standalone
# run), otherwise the table's defaults (toggles flagged "on", the sort flagged "default", else the first).
fzx::comp_current() {
  local _row _k _n _f _have_state=0 _t="" _s="" _first_sort="" _def_sort="" _sorts=()
  fzx::comp_sort_names _sorts
  if [[ -n "${FZX_SESSION_DIR:-}" && -f "$FZX_SESSION_DIR/state/toggles" ]]; then
    fzx::_kv_get "$FZX_SESSION_DIR/state/toggles" _t || :
    _have_state=1
  elif [[ -n "${FZX_TOGGLES+set}" ]]; then
    _t="$FZX_TOGGLES"
    _have_state=1
  fi
  for _row in "${FZX_COMP[@]}"; do
    [[ "$_row" == toggle$'\t'* || "$_row" == sort$'\t'* ]] || continue
    IFS=$'\t' read -r _k _n _ _ _f <<< "$_row"
    if [[ "$_k" == toggle ]] && ((!_have_state)) && [[ ",$_f," == *,on,* || ",$_f," == *,on=* ]]; then
      _t+="${_t:+ }$_n"
      # one of several values: the one named, else the first
      if [[ ",$_f," =~ ,on=([^,]+), || ",$_f," =~ ,values=([^,+]+) ]]; then _t+="=${BASH_REMATCH[1]}"; fi
    elif [[ "$_k" == sort && " ${_sorts[*]} " == *" $_n "* ]]; then
      [[ -n "$_first_sort" ]] || _first_sort="$_n"
      [[ -z "$_def_sort" && ",$_f," == *,default,* ]] && _def_sort="$_n"
    fi
  done
  if [[ -n "${FZX_SESSION_DIR:-}" ]] && fzx::_kv_get "$FZX_SESSION_DIR/state/sort" _s 2> /dev/null; then
    :
  else
    _s="${FZX_SORT:-}"
  fi
  # a sort name that is not (or no longer) in the table, or not for this mode, falls back to the default
  [[ -n "$_s" && " ${_sorts[*]} " != *" $_s "* ]] && _s=""
  [[ -n "$_s" ]] || _s="${_def_sort:-$_first_sort}"
  fzx::_comp_current_scope
  FZX_TOGGLES="$_t" FZX_SORT="$_s" FZX_SORT_DESC=0 FZX_SORT_HEADER=0
  [[ -n "$_s" ]] && fzx::comp_flag sort "$_s" desc && FZX_SORT_DESC=1
  fzx::sort_header_on "$_s" && FZX_SORT_HEADER=1
  export FZX_TOGGLES FZX_SORT FZX_SORT_DESC FZX_SORT_HEADER
}

# fzx::_comp_current_scope: FZX_SCOPE, the search scope in this mode: the session's (state/scope) where the mode has
# it, else the mode's one flagged "default", else its first; empty for a mode without scopes. Not exported: the
# sources list the same rows whatever the query matches.
# shellcheck disable=SC2034  # FZX_SCOPE: read by lib/opts.sh and lib/nav.sh
fzx::_comp_current_scope() {
  local _scopes=() _n _f _saved=""
  FZX_SCOPE=""
  fzx::comp_has scope || return 0
  fzx::comp_scope_names _scopes
  ((${#_scopes[@]})) || return 0
  if [[ -n "${FZX_SESSION_DIR:-}" ]]; then
    fzx::_kv_get "$FZX_SESSION_DIR/state/scope" _saved 2> /dev/null || _saved=""
  fi
  FZX_SCOPE="${_scopes[0]}"
  for _n in "${_scopes[@]}"; do
    [[ "$_n" == "$_saved" ]] && { FZX_SCOPE="$_n"; return 0; }
    fzx::comp_field scope "$_n" flags _f && [[ ",$_f," == *,default,* ]] && FZX_SCOPE="$_n"
  done
  return 0
}

# fzx::sort_header_on <sort>: a view sorted so (empty: none) has a header row (lib/header.sh): FZX_SORTED_SHOW
# is header or both and the module marks a column (FZX_SORTED_COLUMNS, 0 for modules that sort without one)
fzx::sort_header_on() {
  [[ -n "$1" && "${FZX_SORTED_SHOW:-header}" =~ ^(header|both)$ && "${FZX_SORTED_COLUMNS:-1}" != 0 ]]
}

# fzx::mode_has_header <mode>: the mode's views have a header row (it has a sort and headers are on)
fzx::mode_has_header() {
  local _sorts=() FZX_MODE="$1"
  fzx::comp_sort_names _sorts
  fzx::sort_header_on "${_sorts[0]:-}"
}

# fzx::_comp_mode_names <kind> <array var>: the rows of a kind that apply in FZX_MODE, table order. A row whose
# description is scoped by mode ("mine, starred: most stars first", as actions are) applies only in the modes it
# names.
fzx::_comp_mode_names() {
  local _row _k _n _d _modes=() _names=()
  # the rows are taken apart by expansions: a read of each from a here-string is most of a callback's time
  for _row in "${FZX_COMP[@]}"; do
    [[ "$_row" == mode$'\t'* ]] || continue
    _n="${_row#*$'\t'}"
    _modes+=("${_n%%$'\t'*}")
  done
  for _row in "${FZX_COMP[@]}"; do
    [[ "$_row" == "$1"$'\t'* ]] || continue
    IFS=$'\t' read -r _k _n _ _d _ <<< "$_row"
    ((${#_modes[@]})) && ! fzx::mode_desc "$_d" "${FZX_MODE:-}" _d "${_modes[@]}" && continue
    _names+=("$_n")
  done
  eval "$2=(\"\${_names[@]}\")"
}

# fzx::comp_sort_names, comp_toggle_names, comp_scope_names <array var>: the sort orders (ps's tree, whose order is
# the content, has none), the toggles and the search scopes that apply in FZX_MODE
fzx::comp_sort_names() { fzx::_comp_mode_names sort "$1"; }
fzx::comp_toggle_names() { fzx::_comp_mode_names toggle "$1"; }
fzx::comp_scope_names() { fzx::_comp_mode_names scope "$1"; }

# fzx::comp_scope_nth <scope> <var>: what the query matches under a search scope, as fzf's --nth: the row's flag
# nth=N (the fields of the row as --with-nth shows it; several as nth=1+3); every field without one, or with no
# scope ("")
fzx::comp_scope_nth() {
  local __sn_flags="" __sn_out=..
  [[ -n "$1" ]] && fzx::comp_field scope "$1" flags __sn_flags
  if [[ ",$__sn_flags," =~ ,nth=([0-9.+-]+), ]]; then
    __sn_out="${BASH_REMATCH[1]//+/,}"
  fi
  printf -v "$2" '%s' "$__sn_out"
}

# fzx::comp_on <toggle>: the toggle is on, at any of its values (expects comp_current)
fzx::comp_on() {
  [[ " $FZX_TOGGLES " == *" $1 "* || " $FZX_TOGGLES " == *" $1="* ]]
}

# fzx::comp_value <toggle> <var>: the value a toggle with several (flag values=A+B+C) is at; empty when it is off or
# has none
fzx::comp_value() {
  local _cv_t
  printf -v "$2" '%s' ""
  for _cv_t in $FZX_TOGGLES; do
    [[ "$_cv_t" == "$1="* ]] && printf -v "$2" '%s' "${_cv_t#*=}"
  done
  return 0
}

# fzx::comp_toggle_label <toggle> <var>: the toggle as the footer names it: NAME, NAME:VALUE for one at a value, VALUE
# alone with the flag bare
fzx::comp_toggle_label() {
  local _tl_v
  fzx::comp_value "$1" _tl_v
  if [[ -z "$_tl_v" ]]; then _tl_v="$1"; elif ! fzx::comp_flag toggle "$1" bare; then _tl_v="$1:$_tl_v"; fi
  printf -v "$2" '%s' "$_tl_v"
}

# fzx::comp_next_value <toggle> <var>: the state its key brings: off, then each of its values in turn, off again. As
# FZX_TOGGLES has it: "NAME", "NAME=VALUE", or empty for off
fzx::comp_next_value() {
  local _nv_flags="" _nv_now _nv_all=() _nv_i _nv_next=""
  fzx::comp_field toggle "$1" flags _nv_flags || :
  if [[ ",$_nv_flags," =~ ,values=([^,]+), ]]; then
    IFS=+ read -ra _nv_all <<< "${BASH_REMATCH[1]}"
    fzx::comp_value "$1" _nv_now
    [[ -n "$_nv_now" ]] || _nv_next="$1=${_nv_all[0]}"
    for ((_nv_i = 0; _nv_i < ${#_nv_all[@]} - 1; _nv_i++)); do
      [[ "${_nv_all[_nv_i]}" == "$_nv_now" ]] && _nv_next="$1=${_nv_all[_nv_i + 1]}"
    done
  else
    fzx::comp_on "$1" || _nv_next="$1"
  fi
  printf -v "$2" '%s' "$_nv_next"
}

# fzx::data_key <var>: cache key for the current view: the mode, plus "+toggles" and "@sort" when the
# table has toggles / sort keys, and "#header" with a header row, so each combination is cached on its own
fzx::data_key() {
  local _key="$FZX_MODE"
  # only what matters to this mode: a toggle it ignores must not make it read its list again
  if fzx::comp_has toggle; then
    local _here=() _n _on="" _val
    fzx::comp_toggle_names _here
    for _n in "${_here[@]}"; do
      fzx::comp_on "$_n" || continue
      fzx::comp_value "$_n" _val
      _on+="${_on:+,}$_n${_val:+=$_val}"
    done
    _key+="+$_on"
  fi
  [[ -n "$FZX_SORT" ]] && _key+="@$FZX_SORT"
  [[ "${FZX_SORT_HEADER:-0}" == 1 ]] && _key+="#header"
  # rows split for --freeze-left differ from ones cached before it
  local _f="" _v=""
  [[ -n "${FZX_SESSION_DIR:-}" ]] && fzx::_kv_get "$FZX_SESSION_DIR/meta/freeze" _f 2> /dev/null
  [[ -n "$_f" ]] && _key+="~$_f"
  # the module's own part, when its opts set one (meta/view, path-safe: files keeps a hash of its alt-a flags)
  [[ -n "${FZX_SESSION_DIR:-}" ]] && fzx::_kv_get "$FZX_SESSION_DIR/meta/view" _v 2> /dev/null
  [[ -n "$_v" ]] && _key+="%$_v"
  printf -v "$1" '%s' "$_key"
}

# fzx::mode_desc <description> <mode> <var> <modes...>: the part of a mode-scoped description that names
# the mode. A scoped description is "; "-separated parts, each "MODE[, MODE...]: text" with known modes
# (the ones given): "status: stage the files; log, reflog: cherry-pick" in log gives "cherry-pick". Only a
# "; " followed by a scope (mode-shaped names, then ": ") starts a part: any other stays in the text
# ("log: reset (asks soft or mixed; hard with ...)"). Fails when no part names the mode; a description
# that does not start with a scope, or whose scopes name a mode not given, comes back whole (as does any
# description without a mode).
fzx::mode_desc() {
  local __md_d="$1" __md_mode="$2" __md_var="$3" __md_rest __md_chunk __md_seg __md_n __md_hit="" __md_found=0
  local -a __md_segs=() __md_names=()
  local __md_scope='^[A-Za-z0-9_-]+(, ?[A-Za-z0-9_-]+)*: '
  shift 3
  if [[ -z "$__md_mode" || ! "$__md_d" =~ $__md_scope ]]; then
    printf -v "$__md_var" '%s' "$__md_d"
    return 0
  fi
  __md_rest="$__md_d"
  while [[ -n "$__md_rest" ]]; do
    if [[ "$__md_rest" == *"; "* ]]; then
      __md_chunk="${__md_rest%%; *}" __md_rest="${__md_rest#*; }"
    else
      __md_chunk="$__md_rest" __md_rest=""
    fi
    # text that is not a scope belongs to the part before it, its "; " kept
    if ((${#__md_segs[@]})) && [[ ! "$__md_chunk" =~ $__md_scope ]]; then
      __md_segs[-1]+="; $__md_chunk"
    else
      __md_segs+=("$__md_chunk")
    fi
  done
  for __md_seg in "${__md_segs[@]}"; do
    IFS=, read -ra __md_names <<< "${__md_seg%%: *}"
    for __md_n in "${__md_names[@]}"; do
      __md_n="${__md_n# }"
      if [[ " $* " != *" $__md_n "* ]]; then
        printf -v "$__md_var" '%s' "$__md_d"
        return 0
      fi
      [[ "$__md_n" == "$__md_mode" ]] && __md_found=1
    done
    if ((__md_found)) && [[ -z "$__md_hit" ]]; then
      __md_hit="${__md_seg#*: }"
    fi
    __md_found=0
  done
  [[ -n "$__md_hit" ]] || return 1
  printf -v "$__md_var" '%s' "$__md_hit"
}

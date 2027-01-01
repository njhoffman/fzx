#!/usr/bin/env bash
# fzftab source: fzf-tab's group colors and settings (~/.shell's fzf-tab-colors.tsv: map rows PATTERN STYLE
# [STYLE2], cycle rows STYLE [STYLE2], color rows ROLE STYLE, set rows NAME VALUE; STYLE2 colors the words after
# the first of a multi-word name), edited in a working copy in the session (state/fzftab_work) until save (alt-s) saves
# it. Rows of other kinds are kept as they are. The value picker is colors:pick, a child session: it writes
# "id<TAB>SGR" into this session's state/theme_pending, which the next load folds into the working copy; the
# values list (fzftab:values, a child too) writes "set:NAME<TAB>VALUE" there. Lines are
# "id<TAB>display<TAB>style<TAB>sgr<TAB>style2<TAB>sgr2".
# Modes from $FZX_MODE: colors (the map rows, id map:PATTERN, shown as group:PATTERN; the cycle's, cycle:N, shown as
# group:N; then the global color roles, color:ROLE), settings (set:NAME, the catalog: fzf-tab's zstyle spec, fzftab::spec), seen (the names of fzf-tab's group-log,
# seen:NAME, with the color each gets and a * on names something else uses), sources (the command lines an fzx
# module draws, src:N; read only) and values (a setting's allowed values, value:VALUE; the child of settings).

FZFTAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# fzftab::saved: the file's rows in its order, comments and blank lines left out, trailing tabs dropped:
# "map<TAB>PATTERN<TAB>STYLE[<TAB>STYLE2]", "cycle<TAB>STYLE[<TAB>STYLE2]", "color<TAB>ROLE<TAB>STYLE",
# "set<TAB>NAME<TAB>VALUE"; a map, cycle, color or set row missing a field is left out, other kinds kept as written
fzftab::saved() {
  [[ -r "${FZX_FZFTAB_COLORS_FILE:-}" ]] || return 0
  awk -F'\t' '/^#/ || /^[ \t]*$/ { next }
    { sub(/\t+$/, "") }
    ($1 == "map" || $1 == "color" || $1 == "set") && ($2 == "" || $3 == "") { next }
    $1 == "cycle" && $2 == "" { next }
    { print }' "$FZX_FZFTAB_COLORS_FILE"
}

# fzftab::roles: "ROLE<TAB>WHAT" for the global color roles: the preview command's --roles, else the roles it
# started with
fzftab::roles() {
  local cmd=() out=""
  if [[ -n "${FZX_FZFTAB_PREVIEW_CMD:-}" ]]; then
    read -r -a cmd <<< "$FZX_FZFTAB_PREVIEW_CMD"
    command -v "${cmd[0]}" > /dev/null 2>&1 && out="$(timeout 2 "${cmd[@]}" --roles 2> /dev/null | awk -F'\t' 'NF >= 2 && $1 != ""')"
  fi
  if [[ -n "$out" ]]; then
    printf '%s\n' "$out"
    return 0
  fi
  printf '%s\n' $'description\tthe text after a row\'s separator' $'description_prefix\tthe separator before it' \
    $'program_name\thelp previews: the tool\'s name' $'arguments\thelp previews: UPPERCASE placeholders' \
    $'quoted_string\thelp previews: \'...\' and "..."' $'example_description\thelp previews: the line under an example'
}

# fzftab::spec <var>: fzf-tab's zstyle spec (zstyles.tsv: NAME KIND VALUES DEFAULT SUMMARY ORIGIN, "-" for none):
# FZX_FZFTAB_SPEC, else the first found in $FZF_TAB_HOME, zinit's plugin and the ghq checkout, in data/ or (older ones) lib/; fails with none
fzftab::spec() {
  local _h _s
  [[ -n "${FZX_FZFTAB_SPEC:-}" && -r "$FZX_FZFTAB_SPEC" ]] && { printf -v "$1" '%s' "$FZX_FZFTAB_SPEC"; return 0; }
  for _h in "${FZF_TAB_HOME:-}" "${ZINIT[PLUGINS_DIR]:-${ZINIT_HOME:-$HOME/.zinit}/plugins}/njhoffman---fzf-tab" \
    "$HOME/ghq/github.com/njhoffman/fzf-tab"; do
    [[ -n "$_h" ]] || continue
    for _s in "$_h/data/zstyles.tsv" "$_h/lib/zstyles.tsv"; do
      [[ -r "$_s" ]] && { printf -v "$1" '%s' "$_s"; return 0; }
    done
  done
  return 1
}

# fzftab::catalog: the settings fzx edits, from the spec: "NAME<TAB>KIND<TAB>VALUES<TAB>DEFAULT<TAB>DESCRIPTION<TAB>
# ORIGIN", the kinds the editor knows (one, any, text, number, numbers, key, keys, list; a bool is one of "yes no"),
# styles, maps, commands and paths left out, and the lists whose words hold spaces (fzf's options and binds: a set
# row is split at every space); "-" for an empty field (tab is whitespace to read)
fzftab::catalog() {
  local spec
  fzftab::spec spec || return 0
  awk -F'\t' -v OFS='\t' '/^#/ || NF < 5 { next }
    $2 == "bool" { $2 = "one"; $3 = "yes no" }
    $2 !~ /^(one|any|text|number|numbers|key|keys|list)$/ { next }
    $1 ~ /^fzf-(flags|bindings|bindings-default)$/ { next }
    { for (i = 1; i <= 6; i++) if ($i == "") $i = "-"; print $1, $2, $3, $4, $5, $6 }' "$spec"
}

# fzftab::setting <name>: the catalog's row for the setting
fzftab::setting() { fzftab::catalog | awk -F'\t' -v n="$1" '$1 == n { print; exit }'; }

# fzftab::live: the settings a shell's zstyles hold under ':fzf-tab:*' that no set row gives, "NAME<TAB>VALUE", the
# value as a set row has it: what fzf-tab.zsh, or anything else in the shell, sets. From the dump shell/fzx.zsh keeps
# (the shell module's, state/shell/zstyles.tsv), never asked of a zsh here; "(evaluated)" for a zstyle -e, "(masked)"
# where the dump left the value out. A name with a set row in the file is left out (removed but not saved, its value
# there is the row's), and one whose row was saved away since the dump was written (state/fzftab/unset)
fzftab::live() {
  local dump="${FZX_STATE_DIR:-}/shell/zstyles.tsv" unset="${FZX_STATE_DIR:-}/fzftab/unset"
  [[ -r "$dump" ]] || return 0
  {
    fzftab::saved | awk -F'\t' '$1 == "set" { print $2 }'
    [[ -r "$unset" && ! "$dump" -nt "$unset" ]] && cat -- "$unset"
    printf '\n'
  } | awk -F'\t' -v OFS='\t' -v q="'" '
    NR == FNR { skip[$1]; next }
    $1 != "zstyle" || $3 != q ":fzf-tab:*" q || ($2 in skip) { next }
    $4 == 1 { print $2, "(evaluated)"; next }
    $5 == 1 { print $2, "(masked)"; next }
    # a word quoted for zsh alone (alt-^): its quotes off; one with spaces, or empty, keeps them
    { n = split($6, w, " "); v = ""
      for (i = 1; i <= n; i++) {
        if (w[i] ~ ("^" q "[^" q "]+" q "$")) w[i] = substr(w[i], 2, length(w[i]) - 2)
        v = v (i > 1 ? " " : "") w[i]
      }
      print $2, v }' - "$dump"
}

# fzftab::unquote <value> <var>: a set row's value as fzf-tab gets it ('like this ' quoted for its edge spaces)
fzftab::unquote() {
  local _v="$1"
  [[ "$_v" == \'*\' && ${#_v} -ge 2 ]] && _v="${_v:1:${#_v}-2}"
  printf -v "$2" '%s' "$_v"
}

# fzftab::work_file <var>: the session's working copy; fails standalone (no session: the file is read as is)
fzftab::work_file() {
  printf -v "$1" '%s' "${FZX_SESSION_DIR:+$FZX_SESSION_DIR/state/fzftab_work}"
  [[ -n "${FZX_SESSION_DIR:-}" ]]
}

# fzftab::style_of <sgr> <var>: SGR parameters as a style fzf-tab reads: the color (#rrggbb, a 256-color
# index, a name), then the attributes; a background is dropped
fzftab::style_of() {
  local _p=() _i _t _color="" _words=() _cnames=(black red green yellow blue magenta cyan white)
  IFS=';:' read -r -a _p <<< "$1"
  for ((_i = 0; _i < ${#_p[@]}; _i++)); do
    _t="${_p[_i]}"
    case "$_t" in
      1) _words+=(bold) ;;
      2) _words+=(dim) ;;
      3) _words+=(italic) ;;
      4) _words+=(underline) ;;
      7) _words+=(reverse) ;;
      38 | 48)
        if [[ "${_p[_i + 1]:-}" == 5 ]]; then
          [[ "$_t" == 38 ]] && _color="${_p[_i + 2]:-}"
          ((_i += 2))
        elif [[ "${_p[_i + 1]:-}" == 2 ]]; then
          [[ "$_t" == 38 ]] && printf -v _color '#%02x%02x%02x' "${_p[_i + 2]:-0}" "${_p[_i + 3]:-0}" "${_p[_i + 4]:-0}"
          ((_i += 4))
        fi
        ;;
      3[0-7]) _color="${_cnames[_t - 30]}" ;;
      39) _color=default ;;
      9[0-7]) _color="bright-${_cnames[_t - 90]}" ;;
    esac
  done
  local IFS=' '
  printf -v "$2" '%s' "${_color}${_color:+${_words[*]:+ }}${_words[*]}"
}

# fzftab::sgr_of <style> <var>: a style as SGR parameters, as fzf-tab's -ftb-color reads it (words or
# comma-separated: #rrggbb, 0-255, names, bright-NAME, raw parameters like 38;5;80, attributes)
fzftab::sgr_of() {
  local _w _out=() _h
  local -A _names=([black]=30 [red]=31 [green]=32 [yellow]=33 [blue]=34 [magenta]=35 [cyan]=36 [white]=37
    [gray]=90 [grey]=90 [default]=39)
  local -A _attrs=([bold]=1 [dim]=2 [italic]=3 [underline]=4 [reverse]=7)
  for _w in ${1//,/ }; do
    _w="${_w,,}"
    if [[ "$_w" =~ ^#[0-9a-f]{6}$ ]]; then
      _h="${_w:1}"
      _out+=("38;2;$((16#${_h:0:2}));$((16#${_h:2:2}));$((16#${_h:4:2}))")
    elif [[ "$_w" =~ ^[0-9]{1,3}$ ]] && ((10#$_w < 256)); then
      _out+=("38;5;$((10#$_w))")
    elif [[ "$_w" == bright-* && -n "${_names[${_w#bright-}]:-}" ]]; then
      _out+=("$((${_names[${_w#bright-}]} % 30 + 90))")
    elif [[ -n "${_names[$_w]:-}" ]]; then
      _out+=("${_names[$_w]}")
    elif [[ -n "${_attrs[$_w]:-}" ]]; then
      _out+=("${_attrs[$_w]}")
    elif [[ "$_w" =~ ^[0-9]+(\;[0-9]+)+$ ]]; then
      _out+=("$_w")
    fi
  done
  local IFS=';'
  printf -v "$2" '%s' "${_out[*]}"
}

# fzftab::_read <file>: the rows into FZFTAB_K (kind), FZFTAB_A, FZFTAB_B, FZFTAB_C (the fields after it; C holds
# the rest of a longer row)
fzftab::_read() {
  local k a b c
  FZFTAB_K=() FZFTAB_A=() FZFTAB_B=() FZFTAB_C=()
  [[ -r "$1" ]] || return 0
  # IFS of tab alone: no field is empty in the middle (fzftab::saved), so none collapses
  while IFS=$'\t' read -r k a b c; do
    [[ -n "$k" ]] || continue
    FZFTAB_K+=("$k") FZFTAB_A+=("$a") FZFTAB_B+=("$b") FZFTAB_C+=("$c")
  done < "$1"
}

# fzftab::_write <file>: FZFTAB_K/A/B/C back, as fzftab::saved prints them: the fields up to the first empty one
# (the loader reads tabs as whitespace: an empty column between two filled ones would shift the next into it)
fzftab::_write() {
  local i f line out=""
  for ((i = 0; i < ${#FZFTAB_K[@]}; i++)); do
    line="${FZFTAB_K[i]}"
    for f in "${FZFTAB_A[i]}" "${FZFTAB_B[i]}" "${FZFTAB_C[i]}"; do
      [[ -n "$f" ]] || break
      line+=$'\t'"$f"
    done
    out+="$line"$'\n'
  done
  [[ "$1" == - ]] && { printf '%s' "$out"; return 0; }
  # a name of this process's own: two callbacks writing at once never share one
  local tmp
  fzx::mktemp tmp || return 1
  printf '%s' "$out" > "$tmp" && mv -f -- "$tmp" "$1"
}

# fzftab::glob_quote <name> <var>: the name as a zsh pattern that matches only itself (extended_glob's
# metacharacters escaped)
fzftab::glob_quote() {
  local _s="$1" _o="" _c _i
  for ((_i = 0; _i < ${#_s}; _i++)); do
    _c="${_s:_i:1}"
    case "$_c" in
      [][\*?\(\)\|\<\>\#~^\\]) _o+="\\$_c" ;;
      *) _o+="$_c" ;;
    esac
  done
  printf -v "$2" '%s' "$_o"
}

# fzftab::_upsert <kind> <name> <value>: a color or set row's value, a new one after the last of its kind (else at
# the end)
fzftab::_upsert() {
  local i last=-1
  for ((i = 0; i < ${#FZFTAB_K[@]}; i++)); do
    [[ "${FZFTAB_K[i]}" == "$1" ]] || continue
    last=$i
    [[ "${FZFTAB_A[i]}" == "$2" ]] && { FZFTAB_B[i]="$3"; return 0; }
  done
  ((last < 0)) && last=$((${#FZFTAB_K[@]} - 1))
  ((last++))
  FZFTAB_K=("${FZFTAB_K[@]:0:last}" "$1" "${FZFTAB_K[@]:last}")
  FZFTAB_A=("${FZFTAB_A[@]:0:last}" "$2" "${FZFTAB_A[@]:last}")
  FZFTAB_B=("${FZFTAB_B[@]:0:last}" "$3" "${FZFTAB_B[@]:last}")
  FZFTAB_C=("${FZFTAB_C[@]:0:last}" "" "${FZFTAB_C[@]:last}")
}

# fzftab::_set <id> <style>: one edit on FZFTAB_K/A/B/C. map:PATTERN and seen:NAME set that pattern's style,
# a new one going before the other patterns (an exact name before the globs that would match it);
# cycle:N sets the Nth cycle color, cycle:new adds one at the end; map2:PATTERN and cycle2:N their second color
# ("" clears it); color:ROLE a role's style; set:NAME a setting's value (quoted when it has spaces at its edges)
fzftab::_set() {
  local id="$1" style="$2" i n=0 first=-1 pat
  case "$id" in
    map2:*)
      for ((i = 0; i < ${#FZFTAB_K[@]}; i++)); do
        [[ "${FZFTAB_K[i]}" == map && "${FZFTAB_A[i]}" == "${id#map2:}" ]] && { FZFTAB_C[i]="$style"; return 0; }
      done
      return 1
      ;;
    cycle2:*)
      for ((i = 0; i < ${#FZFTAB_K[@]}; i++)); do
        [[ "${FZFTAB_K[i]}" == cycle ]] || continue
        ((++n == ${id#cycle2:})) && { FZFTAB_B[i]="$style"; return 0; }
      done
      return 1
      ;;
    color:*) [[ -n "$style" ]] && fzftab::_upsert color "${id#color:}" "$style" ;;
    set:*)
      [[ -n "$style" ]] || return 1
      [[ "$style" == [[:space:]]* || "$style" == *[[:space:]] ]] && style="'$style'"
      fzftab::_upsert set "${id#set:}" "$style"
      ;;
    map:* | seen:*)
      pat="${id#*:}"
      # a seen name is a name, not a pattern: "a (b)" must match only itself
      [[ "$id" == seen:* ]] && fzftab::glob_quote "$pat" pat
      for ((i = 0; i < ${#FZFTAB_K[@]}; i++)); do
        [[ "${FZFTAB_K[i]}" == map ]] || continue
        ((first < 0)) && first=$i
        if [[ "${FZFTAB_A[i]}" == "$pat" ]]; then
          FZFTAB_B[i]="$style"
          return 0
        fi
      done
      ((first < 0)) && first=0
      FZFTAB_K=("${FZFTAB_K[@]:0:first}" map "${FZFTAB_K[@]:first}")
      FZFTAB_A=("${FZFTAB_A[@]:0:first}" "$pat" "${FZFTAB_A[@]:first}")
      FZFTAB_B=("${FZFTAB_B[@]:0:first}" "$style" "${FZFTAB_B[@]:first}")
      FZFTAB_C=("${FZFTAB_C[@]:0:first}" "" "${FZFTAB_C[@]:first}")
      ;;
    cycle:new)
      FZFTAB_K+=(cycle) FZFTAB_A+=("$style") FZFTAB_B+=("") FZFTAB_C+=("")
      ;;
    cycle:*)
      for ((i = 0; i < ${#FZFTAB_K[@]}; i++)); do
        [[ "${FZFTAB_K[i]}" == cycle ]] || continue
        ((++n == ${id#cycle:})) && { FZFTAB_A[i]="$style"; return 0; }
      done
      return 1
      ;;
    *) return 1 ;;
  esac
}

# fzftab::work: the working copy's rows (fzftab::saved's format), the picker's values folded in first.
# Standalone: the file's rows. FZFTAB_READONLY=1 (the preview): the same rows, with nothing written; FZFTAB_ROWS
# set: those rows (the preview reads them once)
fzftab::work() {
  local f pending id sgr style
  if [[ -n "${FZFTAB_ROWS+x}" ]]; then
    [[ -n "$FZFTAB_ROWS" ]] && printf '%s\n' "$FZFTAB_ROWS"
    return 0
  fi
  if ! fzftab::work_file f; then
    fzftab::saved
    return 0
  fi
  pending="$FZX_SESSION_DIR/state/theme_pending"
  if [[ "${FZFTAB_READONLY:-0}" == 1 ]]; then
    if [[ -s "$pending" ]]; then
      local -a FZFTAB_K=() FZFTAB_A=() FZFTAB_B=() FZFTAB_C=()
      if [[ -f "$f" ]]; then fzftab::_read "$f"; else fzftab::_read <(fzftab::saved); fi
      while IFS=$'\t' read -r id sgr; do
        [[ -n "$id" && -n "$sgr" && "$sgr" != - ]] || continue
        if [[ "$id" == set:* ]]; then style="$sgr"; else fzftab::style_of "$sgr" style; fi
        [[ -n "$style" ]] && fzftab::_set "$id" "$style"
      done < "$pending"
      fzftab::_write -
    elif [[ -f "$f" ]]; then
      cat "$f"
    else
      fzftab::saved
    fi
    return 0
  fi
  [[ -f "$f" ]] || fzftab::saved > "$f"
  if [[ -s "$pending" ]]; then
    fzftab::_read "$f"
    while IFS=$'\t' read -r id sgr; do
      # "-": the picker's reset row, the value as it was
      [[ -n "$id" && -n "$sgr" && "$sgr" != - ]] || continue
      # a setting's value comes from the values list as it is, the rest from the picker as SGR
      if [[ "$id" == set:* ]]; then
        style="$sgr"
      else
        fzftab::style_of "$sgr" style
      fi
      [[ -n "$style" ]] && fzftab::_set "$id" "$style"
    done < "$pending"
    fzftab::_write "$f"
    : > "$pending"
  fi
  cat "$f"
}

# fzftab::specials: "PATTERN<TAB>WHY" for the group names something besides the colors uses: the
# preview command's own groups (--groups), the sources' groups, fzf-tab's group-order
fzftab::specials() {
  local cmd=() pat i=0 n where
  if [[ -n "${FZX_FZFTAB_PREVIEW_CMD:-}" ]]; then
    read -r -a cmd <<< "$FZX_FZFTAB_PREVIEW_CMD"
    command -v "${cmd[0]}" > /dev/null 2>&1 && timeout 2 "${cmd[@]}" --groups 2> /dev/null
  fi
  if [[ -r "${FZX_FZFTAB_SOURCES_FILE:-}" ]]; then
    awk -F'\t' '/^#/ || NF < 3 { next } { print $2 "\tfzx -m " $3 " draws its list after `" $1 "`" }' "$FZX_FZFTAB_SOURCES_FILE"
  fi
  local -a order=()
  IFS='|' read -r -a order <<< "${FZX_FZFTAB_ORDER:-}"
  # the patterns hold | themselves inside ( ): join the pieces back while a ( is open
  local -a pats=()
  local cur=""
  for pat in "${order[@]}"; do
    cur="${cur:+$cur|}$pat"
    n="${cur//[^(]/}" where="${cur//[^)]/}"
    ((${#n} > ${#where})) && continue
    pats+=("$cur") cur=""
  done
  n=${#pats[@]}
  for pat in "${pats[@]}"; do
    ((i++))
    [[ "$pat" == "*" ]] && continue
    if ((i == 1)); then where=first; elif ((i == n)); then where=last; else where="at $i"; fi
    printf '%s\tgroup-order: listed %s\n' "$pat" "$where"
  done
}

# fzftab::seen_names: the group-log's names, "NAME<TAB>COMMANDS" (comma-separated, in the order met)
fzftab::seen_names() {
  [[ -r "${FZX_FZFTAB_GROUP_LOG:-}" ]] || return 0
  awk -F'\t' 'NF >= 2 && $1 != "" {
      if (!($1 in c)) { o[++n] = $1; c[$1] = "" }
      if (!(($1, $2) in s)) { s[$1, $2] = 1; c[$1] = c[$1] (c[$1] == "" ? "" : ", ") $2 }
    }
    END { for (i = 1; i <= n; i++) print o[i] "\t" c[o[i]] }' "$FZX_FZFTAB_GROUP_LOG" | LC_ALL=C sort -t $'\t' -k1,1
}

# fzftab::classify <npatterns> <patterns...> <nnames> <names...> <specials...>: one zsh (the patterns are
# zsh globs), "NAME<TAB>N<TAB>WHY; WHY": N the first map pattern matching (1-based, 0 none), the WHYs of
# the specials matching
fzftab::classify() { zsh -f "$FZFTAB_DIR/classify.zsh" "$@"; }

# fzftab::_marks <var>: an assoc of the working copy's rows that differ from the file: "map<TAB>PATTERN" for a
# pattern that is new, has other colors or another rank among the file's patterns (a move marks the rows it
# swapped; an insert marks only itself), "cycle<TAB>N" for a cycle place whose colors changed, "color<TAB>ROLE"
# and "set<TAB>NAME" for a role or setting that is new or changed
fzftab::_marks() {
  local -n _m="$1"
  local _k _a _rest _cn=0 _r=0
  local -A _row=() _rank=()
  _m=()
  while IFS=$'\t' read -r _k _a _rest; do
    case "$_k" in
      map) _row["map"$'\t'"$_a"]="$_rest" _rank[$_a]=$((++_r)) ;;
      cycle) _row["cycle"$'\t'"$((++_cn))"]="$_a"$'\t'"$_rest" ;;
      color | set) _row["$_k"$'\t'"$_a"]="$_rest" ;;
    esac
  done < <(fzftab::saved)
  _cn=0 _r=0
  while IFS=$'\t' read -r _k _a _rest; do
    case "$_k" in
      map)
        if [[ -z "${_row["map"$'\t'"$_a"]+x}" ]]; then
          _m["map"$'\t'"$_a"]=1
          continue
        fi
        ((++_r))
        [[ "${_row["map"$'\t'"$_a"]}" == "$_rest" && "${_rank[$_a]}" == "$_r" ]] || _m["map"$'\t'"$_a"]=1
        ;;
      cycle)
        ((++_cn))
        [[ "${_row["cycle"$'\t'"$_cn"]-}" == "$_a"$'\t'"$_rest" ]] || _m["cycle"$'\t'"$_cn"]=1
        ;;
      color | set) [[ "${_row["$_k"$'\t'"$_a"]-x}" == "$_rest" ]] || _m["$_k"$'\t'"$_a"]=1 ;;
    esac
  done < <(fzftab::work)
  return 0
}

fzftab::_swatch() {
  # <sgr> <var>: a sample of the style; blank for none
  if [[ -n "$1" ]]; then printf -v "$2" '\e[%sm Abc \e[0m' "$1"; else printf -v "$2" '     '; fi
}

# fzftab::_shown2 <style> <style2> <var>: a style as the list shows it, with " / STYLE2" when there is a second
fzftab::_shown2() { printf -v "$3" '%s' "$1${2:+ / $2}"; }

# fzftab::label <id> <var>: the name a row is shown by: group:PATTERN (map), group:N (cycle), a role's or setting's own
fzftab::label() {
  case "$1" in
    map:* | cycle:*) printf -v "$2" 'group:%s' "${1#*:}" ;;
    *) printf -v "$2" '%s' "${1#*:}" ;;
  esac
}

# fzftab::rows_groups: the map rows: mark, swatches (the second color's when set), group:PATTERN, style, the seen names
# it colors
fzftab::rows_groups() {
  local k a b c sgr sgr2 sw sw2 mark shown i=0 D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m' M=$'\e[1;38;5;214m●\e[0m'
  local -a pats=() names=()
  local -A marks=() colors=()
  fzftab::_marks marks
  while IFS=$'\t' read -r k a b; do [[ "$k" == map ]] && pats+=("$a"); done < <(fzftab::work)
  mapfile -t names < <(fzftab::seen_names | cut -f1)
  while IFS=$'\t' read -r a k _; do
    ((k > 0)) && colors[$k]+="${colors[$k]:+, }$a"
  done < <(fzftab::classify "${#pats[@]}" "${pats[@]}" "${#names[@]}" "${names[@]}")
  while IFS=$'\t' read -r k a b c; do
    [[ "$k" == map ]] || continue
    ((++i))
    fzftab::sgr_of "$b" sgr
    fzftab::_swatch "$sgr" sw
    sgr2=""
    [[ -n "$c" ]] && fzftab::sgr_of "$c" sgr2
    fzftab::_swatch "$sgr2" sw2
    mark=" "
    [[ -n "${marks["map"$'\t'"$a"]:-}" ]] && mark="$M"
    fzftab::_shown2 "$b" "$c" shown
    printf 'map:%s\t%s %s%s %-34s %-24s %s%s%s\t%s\t%s\t%s\t%s\n' "$a" "$mark" "$sw" "$sw2" "group:$a" "$shown" "$D" "${colors[$i]:-}" "$R" \
      "$b" "$sgr" "$c" "$sgr2"
  done < <(fzftab::work)
}

# fzftab::rows_cycle: the cycle colors in order, as group:N, the second color's swatch when set
fzftab::rows_cycle() {
  local k a b sgr sgr2 sw sw2 mark shown i=0 D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m' M=$'\e[1;38;5;214m●\e[0m'
  local -A marks=()
  fzftab::_marks marks
  while IFS=$'\t' read -r k a b _; do
    [[ "$k" == cycle ]] || continue
    ((++i))
    fzftab::sgr_of "$a" sgr
    fzftab::_swatch "$sgr" sw
    sgr2=""
    [[ -n "$b" ]] && fzftab::sgr_of "$b" sgr2
    fzftab::_swatch "$sgr2" sw2
    mark=" "
    [[ -n "${marks["cycle"$'\t'"$i"]:-}" ]] && mark="$M"
    fzftab::_shown2 "$a" "$b" shown
    printf 'cycle:%s\t%s %s%s %-34s %-24s %s%s%s\t%s\t%s\t%s\t%s\n' "$i" "$mark" "$sw" "$sw2" "group:$i" "$shown" \
      "$D" "cycle: groups no pattern colors" "$R" "$a" "$sgr" "$b" "$sgr2"
  done < <(fzftab::work)
}

# fzftab::rows_colors: the global color roles: mark, swatch, role, its style (or "(fzf-tab's default)"), what it
# colors
fzftab::rows_colors() {
  local k a b role what sgr sw mark shown D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m' M=$'\e[1;38;5;214m●\e[0m'
  local unset="(fzf-tab's default)"
  local -A style=() marks=()
  fzftab::_marks marks
  while IFS=$'\t' read -r k a b _; do [[ "$k" == color ]] && style[$a]="$b"; done < <(fzftab::work)
  while IFS=$'\t' read -r role what; do
    sgr=""
    [[ -n "${style[$role]:-}" ]] && fzftab::sgr_of "${style[$role]}" sgr
    fzftab::_swatch "$sgr" sw
    mark=" "
    [[ -n "${marks["color"$'\t'"$role"]:-}" ]] && mark="$M"
    # padded before it is dimmed: printf would count the escapes
    printf -v shown '%-24s' "${style[$role]:-$unset}"
    [[ -n "${style[$role]:-}" ]] || shown="$D$shown$R"
    printf 'color:%s\t%s %s      %-34s %s %s%s%s\t%s\t%s\t\t\n' "$role" "$mark" "$sw" "$role" "$shown" "$D" "$what" "$R" \
      "${style[$role]:-}" "$sgr"
  done < <(fzftab::roles)
}

# fzftab::rows_settings: the catalog's settings: mark, name, the value (or, dim, the one the shell sets, tagged "set in
# zsh", else fzf-tab's default), what it does
fzftab::rows_settings() {
  local k a b name kind values def desc shown mark D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m' M=$'\e[1;38;5;214m●\e[0m'
  local -A value=() marks=() live=()
  fzftab::_marks marks
  while IFS=$'\t' read -r k a b _; do [[ "$k" == set ]] && value[$a]="$b"; done < <(fzftab::work)
  while IFS=$'\t' read -r a b; do live[$a]="$b"; done < <(fzftab::live)
  local origin fork spec
  fzftab::spec spec || {
    fzx::note_row 1 "no fzf-tab zstyle spec (zstyles.tsv): set FZX_FZFTAB_SPEC, or FZF_TAB_HOME"
    return 0
  }
  while IFS=$'\t' read -r name kind values def desc origin; do
    # a fork's own setting: tagged (upstream fzf-tab does not read it)
    fork=""
    [[ "$origin" == fork ]] && fork=" ${D}fork$R"
    # padded before it is dimmed: printf would count the escapes
    if [[ -n "${value[$name]+x}" ]]; then
      printf -v shown '%-26s' "${value[$name]}"
    elif [[ -n "${live[$name]+x}" ]]; then
      printf -v shown '%-26s' "${live[$name]}"
      shown="$D$shown$R"
      desc="set in zsh: $desc"
    else
      [[ "$def" == - ]] && def="(none)"
      printf -v shown '%-26s' "$def"
      shown="$D$shown$R"
    fi
    mark=" "
    [[ -n "${marks["set"$'\t'"$name"]:-}" ]] && mark="$M"
    printf 'set:%s\t%s %-24s %s %s%s%s%s\t%s\t%s\t\t\n' "$name" "$mark" "$name" "$shown" "$D" "$desc" "$R" "$fork" "${value[$name]:-}" "$kind"
  done < <(fzftab::catalog)
}

# fzftab::rows_values [--key set:NAME] [--value VALUE]: the setting's allowed values (or suggestions), the ones the
# value has marked; numbers and free text show the value as it is and how to type another
fzftab::rows_values() {
  local key="" value="" name kind values def desc v how D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m' on
  while (($#)); do
    case "$1" in
      --key) key="${2:-}" && shift ;;
      --value) value="${2:-}" && shift ;;
    esac
    shift
  done
  IFS=$'\t' read -r name kind values def desc _ < <(fzftab::setting "${key#set:}")
  [[ -n "${name:-}" ]] || { printf 'fzftab: no such setting: %s\n' "${key#set:}" >&2; return 1; }
  [[ "$values" == - ]] && values=""
  [[ "$def" == - ]] && def=""
  # no set row: the value the shell sets, where it can be read
  if [[ -z "$value" ]]; then
    value="$(fzftab::live | awk -F'\t' -v n="$name" '$1 == n { print $2; exit }')"
    [[ "$value" == "(evaluated)" || "$value" == "(masked)" ]] && value=""
  fi
  fzftab::unquote "$value" value
  case "$kind" in
    one | any)
      for v in $values; do
        on=" "
        [[ " $value " == *" $v "* ]] && on="●"
        printf 'value:%s\t%s %s\t\t\t\t\n' "$v" "$on" "$v"
      done
      ;;
    text)
      v="${value:-$def}"
      printf 'value:%s\t  %s %s(as it is)%s\t\t\t\t\n' "$value" "${v:-(none)}" "$D" "$R"
      for v in $values; do [[ "$v" == "${value:-$def}" ]] || printf 'value:%s\t  %s\t\t\t\t\n' "$v" "$v"; done
      ;;
    *)
      case "$kind" in
        numbers) how="$values numbers" ;;
        key) how="a key, as fzf names it (alt-x, f1)" ;;
        keys) how="keys, as fzf names them, a space between two" ;;
        list) how="words, a space between two" ;;
        *) how="a number" ;;
      esac
      v="${value:-$def}"
      printf 'value:%s\t  %s %s(as it is: type %s and enter)%s\t\t\t\t\n' "$v" "${v:-(none)}" "$D" "$how" "$R"
      ;;
  esac
}

# fzftab::rows_seen: each name met: * when something else uses it, a swatch of the color it gets, the
# pattern giving it (or "cycle": the place it takes in a list decides), the commands it came from
fzftab::rows_seen() {
  local k a b n m why cmds sgr sw style star w=28 D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m' S=$'\e[1;38;5;214m*\e[0m'
  local -a pats=() styles=() names=() specials=()
  local -A cmd=()
  while IFS=$'\t' read -r k a b _; do [[ "$k" == map ]] && { pats+=("$a"); styles+=("$b"); }; done < <(fzftab::work)
  while IFS=$'\t' read -r n cmds; do names+=("$n") cmd[$n]="$cmds"; ((${#n} > w)) && w=${#n}; done < <(fzftab::seen_names)
  fzx::require header
  fzx::header_print 1 GROUP "" 1 0 "" 5 0 GROUP "$w" 0 "COLORED BY" 30 0 COMMANDS 0 0
  ((${#names[@]})) || {
    fzx::note_row 1 "no group names yet: fzf-tab writes them to ${FZX_FZFTAB_GROUP_LOG:-its group-log} as lists open"
    return 0
  }
  mapfile -t specials < <(fzftab::specials)
  while IFS=$'\t' read -r n m why; do
    style="" sgr=""
    ((m > 0)) && style="${styles[m - 1]}"
    [[ -n "$style" ]] && fzftab::sgr_of "$style" sgr
    fzftab::_swatch "$sgr" sw
    star=" "
    [[ -n "$why" ]] && star="$S"
    printf 'seen:%s\t%s %s %-*s %-30s %s%s%s\t%s\t%s\n' "$n" "$star" "$sw" "$w" "$n" \
      "$( ((m > 0)) && printf '%s' "${pats[m - 1]}" || printf 'cycle')" "$D" "${cmd[$n]}" "$R" "$style" "$sgr"
  done < <(fzftab::classify "${#pats[@]}" "${pats[@]}" "${#names[@]}" "${names[@]}" "${specials[@]}")
}

# fzftab::rows_sources: the sources file's rows: command, group, module, what it is for (the 5th column KIND:
# preview, a preview only, is marked)
fzftab::rows_sources() {
  [[ -r "${FZX_FZFTAB_SOURCES_FILE:-}" ]] || {
    fzx::require header
    fzx::header_print 1 "" "" 1 0 COMMAND 22 0 GROUP 16 0 MODULE 6 0 "" 0 0 DESCRIPTION 0 0
    fzx::note_row 1 "no sources file at ${FZX_FZFTAB_SOURCES_FILE:-(FZX_FZFTAB_SOURCES_FILE is not set)}"
    return 0
  }
  local -a FZX_HEADER_VARS=()
  local FZX_HEADER_AWK=""
  fzx::require header
  fzx::header_vars
  # the columns as wide as their longest value, so the header sits over them
  awk -F'\t' "${FZX_HEADER_VARS[@]}" -v A=$'\e[38;2;0;215;175m' -v D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" -v R=$'\e[0m' "$FZX_HEADER_AWK"'
    function fit(i, s) { if (length(s) > w[i]) w[i] = length(s) }
    BEGIN { w[1] = 22; w[2] = 16; w[3] = length("MODULE") }
    /^#/ || NF < 3 { next }
    { c[++n] = $1; g[n] = $2; m[n] = "fzx -m " $3; d[n] = $4 (($5 == "preview") ? " (preview only)" : "")
      fit(1, c[n]); fit(2, g[n]); fit(3, m[n]) }
    END {
      if (hon) printf "\t  %s %s %s  %s\n", hcell("COMMAND", w[1], 0, 0), hcell("GROUP", w[2], 0, 0), hcell("MODULE", w[3], 0, 0), hcell("DESCRIPTION", 0, 0, 0)
      for (i = 1; i <= n; i++)
        printf "src:%d\t  %-*s %-*s %s%-*s%s  %s%s%s\t\t\n", i, w[1], c[i], w[2], g[i], A, w[3], m[i], R, D, d[i], R
    }' "$FZX_FZFTAB_SOURCES_FILE" | fzx::or_note -h "${FZX_SORT_HEADER:-0}" 1 "$FZX_FZFTAB_SOURCES_FILE lists nothing"
}

fzftab::source() {
  case "${FZX_MODE:-colors}" in
    # the first load folds the picker's values into the working copy, which the other two then read
    colors) fzftab::rows_groups; fzftab::rows_cycle; fzftab::rows_colors ;;
    settings) fzftab::rows_settings ;;
    values) fzftab::rows_values "$@" ;;
    seen) fzftab::rows_seen ;;
    sources) fzftab::rows_sources ;;
    *)
      printf 'fzftab: unknown mode: %s\n' "$FZX_MODE" >&2
      return 2
      ;;
  esac
}

# fzftab::key <name> <var>: the key of a bind as it is set: new and edit2 from FZX_KEYS (fzftab.new, .edit2), the
# table's actions (save, remove, clear2, up, down) from the components the session keeps, their table's own key
# outside one; enter as it is
fzftab::key() {
  local _fk=""
  fzx::require keys
  case "$1" in
    new | edit2) fzx::key_hint "fzftab.$1" "$2" "$([[ "$1" == new ]] && echo alt-N || echo alt-e)"; return ;;
    enter) printf -v "$2" enter; return ;;
  esac
  if ((${#FZX_COMP[@]} == 0)) && [[ -n "${FZX_SESSION_DIR:-}" && -f "$FZX_SESSION_DIR/meta/components" ]]; then
    fzx::require components
    fzx::comp_load_session
  fi
  fzx::require components
  fzx::comp_field action "$1" key _fk 2> /dev/null || _fk=""
  if [[ -z "$_fk" || "$_fk" == - ]]; then
    case "$1" in
      save) _fk=alt-s ;; remove) _fk=alt-x ;; clear2) _fk=alt-E ;; up) _fk=alt-up ;; down) _fk=alt-down ;;
    esac
  fi
  fzx::key_label "${_fk%%,*}" "$2"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$FZFTAB_DIR" fzftab
  fzftab::source "$@"
}

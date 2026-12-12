#!/usr/bin/env bash
# fzftab source: fzf-tab's group colors (~/.shell's fzf-tab-colors.tsv: map rows PATTERN STYLE, cycle rows
# STYLE), edited in a working copy in the session (state/fzftab_work) until alt-k saves it. The value picker
# is colors:pick, a child session: it writes "id<TAB>SGR" into this session's state/theme_pending, which
# the next load folds into the working copy. Lines are "id<TAB>display<TAB>style<TAB>sgr".
# Modes from $FZX_MODE: groups (map rows, id map:PATTERN), cycle (cycle:N), seen (the names of fzf-tab's
# group-log, seen:NAME, with the color each gets and a * on names something else uses) and sources (the
# command lines an fzx module draws, src:N; read only).

FZFTAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# fzftab::saved: the file's map and cycle rows, "map<TAB>PATTERN<TAB>STYLE" and "cycle<TAB>STYLE"
fzftab::saved() {
  [[ -r "${FZX_FZFTAB_COLORS_FILE:-}" ]] || return 0
  awk -F'\t' '$1 == "map" && $2 != "" && $3 != "" { print "map\t" $2 "\t" $3 } $1 == "cycle" && $2 != "" { print "cycle\t" $2 }' \
    "$FZX_FZFTAB_COLORS_FILE"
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

# fzftab::_read <file>: map and cycle rows into FZFTAB_K (kind), FZFTAB_A, FZFTAB_B
fzftab::_read() {
  local k a b
  FZFTAB_K=() FZFTAB_A=() FZFTAB_B=()
  [[ -r "$1" ]] || return 0
  while IFS=$'\t' read -r k a b; do
    [[ "$k" == map || "$k" == cycle ]] || continue
    FZFTAB_K+=("$k") FZFTAB_A+=("$a") FZFTAB_B+=("$b")
  done < "$1"
}

# fzftab::_write <file>: FZFTAB_K/A/B back, as fzftab::saved prints them
fzftab::_write() {
  local i out=""
  for ((i = 0; i < ${#FZFTAB_K[@]}; i++)); do
    if [[ "${FZFTAB_K[i]}" == map ]]; then
      out+="map"$'\t'"${FZFTAB_A[i]}"$'\t'"${FZFTAB_B[i]}"$'\n'
    else
      out+="cycle"$'\t'"${FZFTAB_A[i]}"$'\n'
    fi
  done
  printf '%s' "$out" > "$1.tmp" && mv -f -- "$1.tmp" "$1"
}

# fzftab::_set <id> <style>: one edit on FZFTAB_K/A/B. map:PATTERN and seen:NAME set that pattern's style,
# a new one going before the other patterns (an exact name before the globs that would match it);
# cycle:N sets the Nth cycle color, cycle:new adds one at the end
fzftab::_set() {
  local id="$1" style="$2" i n=0 first=-1 pat
  case "$id" in
    map:* | seen:*)
      pat="${id#*:}"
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
      ;;
    cycle:new)
      FZFTAB_K+=(cycle) FZFTAB_A+=("$style") FZFTAB_B+=("")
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
# Standalone: the file's rows
fzftab::work() {
  local f pending id sgr style
  if ! fzftab::work_file f; then
    fzftab::saved
    return 0
  fi
  [[ -f "$f" ]] || fzftab::saved > "$f"
  pending="$FZX_SESSION_DIR/state/theme_pending"
  if [[ -s "$pending" ]]; then
    fzftab::_read "$f"
    while IFS=$'\t' read -r id sgr; do
      # "-": the picker's reset row, the value as it was
      [[ -n "$id" && -n "$sgr" && "$sgr" != - ]] || continue
      fzftab::style_of "$sgr" style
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
# pattern that is new, has another style or another rank among the file's patterns (a move marks the rows it
# swapped; an insert marks only itself), "cycle<TAB>N" for a cycle place whose color changed
fzftab::_marks() {
  local -n _m="$1"
  local _k _a _b _cn=0 _r=0
  local -A _style=() _rank=() _cycle=()
  _m=()
  while IFS=$'\t' read -r _k _a _b; do
    if [[ "$_k" == map ]]; then
      _style[$_a]="$_b" _rank[$_a]=$((++_r))
    else
      _cycle[$((++_cn))]="$_a"
    fi
  done < <(fzftab::saved)
  _cn=0 _r=0
  while IFS=$'\t' read -r _k _a _b; do
    if [[ "$_k" == map ]]; then
      if [[ -z "${_style[$_a]+x}" ]]; then
        _m["map"$'\t'"$_a"]=1
        continue
      fi
      ((++_r))
      [[ "${_style[$_a]}" == "$_b" && "${_rank[$_a]}" == "$_r" ]] || _m["map"$'\t'"$_a"]=1
    else
      ((++_cn))
      [[ "${_cycle[$_cn]:-}" == "$_a" ]] || _m["cycle"$'\t'"$_cn"]=1
    fi
  done < <(fzftab::work)
  return 0
}

fzftab::_swatch() {
  # <sgr> <var>: a sample of the style; blank for none
  if [[ -n "$1" ]]; then printf -v "$2" '\e[%sm Abc \e[0m' "$1"; else printf -v "$2" '     '; fi
}

# fzftab::rows_groups: the map rows: mark, swatch, pattern, style, the seen names it colors
fzftab::rows_groups() {
  local k a b sgr sw mark i=0 D=$'\e[38;5;244m' R=$'\e[0m' M=$'\e[1;38;5;214m●\e[0m'
  local -a pats=() names=()
  local -A marks=() colors=()
  fzftab::_marks marks
  while IFS=$'\t' read -r k a b; do [[ "$k" == map ]] && pats+=("$a"); done < <(fzftab::work)
  mapfile -t names < <(fzftab::seen_names | cut -f1)
  while IFS=$'\t' read -r a k _; do
    ((k > 0)) && colors[$k]+="${colors[$k]:+, }$a"
  done < <(fzftab::classify "${#pats[@]}" "${pats[@]}" "${#names[@]}" "${names[@]}")
  while IFS=$'\t' read -r k a b; do
    [[ "$k" == map ]] || continue
    ((++i))
    fzftab::sgr_of "$b" sgr
    fzftab::_swatch "$sgr" sw
    mark=" "
    [[ -n "${marks["map"$'\t'"$a"]:-}" ]] && mark="$M"
    printf 'map:%s\t%s %s %-30s %-18s %s%s%s\t%s\t%s\n' "$a" "$mark" "$sw" "$a" "$b" "$D" "${colors[$i]:-}" "$R" "$b" "$sgr"
  done < <(fzftab::work)
}

# fzftab::rows_cycle: the cycle colors in order
fzftab::rows_cycle() {
  local k a sgr sw mark i=0 M=$'\e[1;38;5;214m●\e[0m'
  local -A marks=()
  fzftab::_marks marks
  while IFS=$'\t' read -r k a _; do
    [[ "$k" == cycle ]] || continue
    ((++i))
    fzftab::sgr_of "$a" sgr
    fzftab::_swatch "$sgr" sw
    mark=" "
    [[ -n "${marks["cycle"$'\t'"$i"]:-}" ]] && mark="$M"
    printf 'cycle:%s\t%s %s %3d  %s\t%s\t%s\n' "$i" "$mark" "$sw" "$i" "$a" "$a" "$sgr"
  done < <(fzftab::work)
}

# fzftab::rows_seen: each name met: * when something else uses it, a swatch of the color it gets, the
# pattern giving it (or "cycle": the place it takes in a list decides), the commands it came from
fzftab::rows_seen() {
  local k a b n m why cmds sgr sw style star D=$'\e[38;5;244m' R=$'\e[0m' S=$'\e[1;38;5;214m*\e[0m'
  local -a pats=() styles=() names=() specials=()
  local -A cmd=()
  while IFS=$'\t' read -r k a b; do [[ "$k" == map ]] && { pats+=("$a"); styles+=("$b"); }; done < <(fzftab::work)
  while IFS=$'\t' read -r n cmds; do names+=("$n") cmd[$n]="$cmds"; done < <(fzftab::seen_names)
  ((${#names[@]})) || {
    printf 'fzftab: no group names yet: fzf-tab writes them to %s (its group-log zstyle) as lists open\n' \
      "${FZX_FZFTAB_GROUP_LOG:-}" >&2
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
    printf 'seen:%s\t%s %s %-28s %-30s %s%s%s\t%s\t%s\n' "$n" "$star" "$sw" "$n" \
      "$( ((m > 0)) && printf '%s' "${pats[m - 1]}" || printf 'cycle')" "$D" "${cmd[$n]}" "$R" "$style" "$sgr"
  done < <(fzftab::classify "${#pats[@]}" "${pats[@]}" "${#names[@]}" "${names[@]}" "${specials[@]}")
}

# fzftab::rows_sources: the sources file's rows: command, group, module
fzftab::rows_sources() {
  [[ -r "${FZX_FZFTAB_SOURCES_FILE:-}" ]] || {
    printf 'fzftab: no sources file at %s (FZX_FZFTAB_SOURCES_FILE)\n' "${FZX_FZFTAB_SOURCES_FILE:-}" >&2
    return 0
  }
  awk -F'\t' -v A=$'\e[38;2;0;215;175m' -v D=$'\e[38;5;244m' -v R=$'\e[0m' '
    /^#/ || NF < 3 { next }
    { printf "src:%d\t  %-22s %-16s %sfzx -m %s%s  %s%s%s\t\t\n", ++n, $1, $2, A, $3, R, D, $4, R }' "$FZX_FZFTAB_SOURCES_FILE"
}

fzftab::source() {
  case "${FZX_MODE:-groups}" in
    groups) fzftab::rows_groups ;;
    cycle) fzftab::rows_cycle ;;
    seen) fzftab::rows_seen ;;
    sources) fzftab::rows_sources ;;
    *)
      printf 'fzftab: unknown mode: %s\n' "$FZX_MODE" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$FZFTAB_DIR" fzftab
  fzftab::source "$@"
}

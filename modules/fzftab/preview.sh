#!/usr/bin/env bash
# fzftab preview: the row's color in a sample fzf-tab list (the group line with this group bracketed, rows
# with a " -- description"), what it colors or why a name is marked, and a help preview's line in the
# role colors when the row is one of them. Sources: the command line, the group, the module and its mode.

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

FZFTAB_D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" FZFTAB_R=$'\e[0m'

# fzftab::_palette: the working copy's map patterns with their SGRs (FZFTAB_PP, FZFTAB_PS), the cycle's SGRs
# (FZFTAB_CS), as header.zsh takes them, and FZFTAB_ALL: 0 when the group-all setting takes the name all away
fzftab::_palette() {
  local k a b v
  FZFTAB_PP=() FZFTAB_PS=() FZFTAB_CS=() FZFTAB_ALL=1
  while IFS=$'\t' read -r k a b _; do
    if [[ "$k" == map ]]; then
      fzftab::sgr_of "$b" v
      FZFTAB_PP+=("$a") FZFTAB_PS+=("${v:-39}")
    elif [[ "$k" == cycle ]]; then
      fzftab::sgr_of "$a" v
      FZFTAB_CS+=("${v:-39}")
    elif [[ "$k" == set && "$a" == group-all && "$b" == no ]]; then
      FZFTAB_ALL=0
    fi
  done < <(fzftab::work)
}

# fzftab::_lists_of <name>: the commands (completion contexts) the group log met NAME in, in the log's order
fzftab::_lists_of() {
  [[ -r "${FZX_FZFTAB_GROUP_LOG:-}" ]] || return 0
  awk -F'\t' -v n="$1" '$1 == n && !s[$2]++ { print $2 }' "$FZX_FZFTAB_GROUP_LOG"
}

# fzftab::_list <command>: the group names the log met in that command's lists, in the log's order (the order
# fzf-tab first met them, near enough to a list's own)
fzftab::_list() {
  [[ -r "${FZX_FZFTAB_GROUP_LOG:-}" ]] || return 0
  awk -F'\t' -v c="$1" '$2 == c && !s[$1]++ { print $1 }' "$FZX_FZFTAB_GROUP_LOG"
}

# fzftab::_list_rows <command>: header.zsh's "NAME<TAB>SGR<TAB>BY" for that command's list (_palette first)
fzftab::_list_rows() {
  local -a names=()
  mapfile -t names < <(fzftab::_list "$1")
  ((${#names[@]})) || return 0
  FZFTAB_ALL="${FZFTAB_ALL:-1}" zsh -f "$FZFTAB_DIR/header.zsh" "${FZX_FZFTAB_ORDER:-*}" "${#FZFTAB_PP[@]}" "${FZFTAB_PP[@]}" "${FZFTAB_PS[@]}" \
    "${#FZFTAB_CS[@]}" "${FZFTAB_CS[@]}" "${names[@]}"
}

# fzftab::_context <command>: how a completion context reads (-command- is the command word, git-checkout git checkout)
fzftab::_context() {
  case "$1" in
    -command-) printf 'a command word' ;;
    -*-) printf '%s' "$1" ;;
    *) printf '%s <Tab>' "${1//-/ }" ;;
  esac
}

# fzftab::_header <command> <focus> [<sgr>]: that command's list header as fzf-tab draws it (the focus-brackets
# preset: every name spaced, the focus bracketed and bold), the focus in SGR when given (the color being edited)
fzftab::_header() {
  local n g by line="  " found=1
  while IFS=$'\t' read -r n g by; do
    if [[ "$n" == "$1" || "$n" == "$2" ]]; then
      [[ -n "${3:-}" ]] && g="$3"
      FZFTAB_FOCUS_SGR="$g"
      line+=$'\e['"${g};1m[$n]"$'\e[0m'
      found=0
    else
      line+=$'\e['"${g}m $n "$'\e[0m'
    fi
  done < <(fzftab::_list_rows "$1")
  printf '%s%s%s\n%s\n' "$FZFTAB_D" "$(fzftab::_context "$1")" "$FZFTAB_R" "$line"
  return "$found"
}

# fzftab::_sample <name> <sgr>: two rows of NAME's group in the color, with a " -- description"
fzftab::_sample() {
  local name="$1" sgr="${2:-${FZFTAB_FOCUS_SGR:-39}}" desc=""
  fzftab::sgr_of "${FZX_FZFTAB_DESCRIPTION_STYLE:-}" desc
  printf '%srows%s\n' "$FZFTAB_D" "$FZFTAB_R"
  printf '  \e[%sm%-12s\e[0m \e[%sm-- a row of the %s group\e[0m\n' "$sgr" first "${desc:-0}" "$name"
  printf '  \e[%sm%-12s\e[0m \e[%sm-- and another\e[0m\n\n' "$sgr" second "${desc:-0}"
}

# fzftab::_lists_for <name> <sgr> [<max>]: the headers of the lists NAME was met in (at most MAX, 3), NAME in focus
fzftab::_lists_for() {
  local c i=0 max="${3:-3}" total
  local -a ctxs=()
  mapfile -t ctxs < <(fzftab::_lists_of "$1")
  total=${#ctxs[@]}
  ((total)) || return 0
  printf '%sin lists%s\n' "$FZFTAB_D" "$FZFTAB_R"
  for c in "${ctxs[@]}"; do
    ((i++ < max)) || break
    fzftab::_header "$c" "$1" "$2"
  done
  ((total > max)) && printf '%s  and %s more%s\n' "$FZFTAB_D" "$((total - max))" "$FZFTAB_R"
  printf '\n'
}

# fzftab::_roles_line: a help preview's usage line in the role colors (command, option, placeholder)
fzftab::_roles_line() {
  local k a b line="" r
  local -a pats=() styles=()
  local -A sgr=()
  while IFS=$'\t' read -r k a b _; do [[ "$k" == map ]] && { pats+=("$a"); styles+=("$b"); }; done < <(fzftab::work)
  while IFS=$'\t' read -r r k _; do
    ((k > 0)) && fzftab::sgr_of "${styles[k - 1]}" "sgr[$r]"
  done < <(fzftab::classify "${#pats[@]}" "${pats[@]}" 4 command argument option placeholder)
  printf -v line '  \e[%smmusicman shuffle\e[0m \e[%sm[SOURCE]\e[0m \e[%sm--dry-run\e[0m \e[%smliked\e[0m' \
    "${sgr[command]:-39}" "${sgr[placeholder]:-39}" "${sgr[option]:-39}" "${sgr[argument]:-39}"
  printf '%shelp previews%s\n%s\n\n' "$FZFTAB_D" "$FZFTAB_R" "$line"
}

# fzftab::_saved_style <id> <var>: the file's style for a map or cycle row ("" when the file lacks it)
fzftab::_saved_style() {
  local _k _a _b _n=0
  printf -v "$2" '%s' ""
  while IFS=$'\t' read -r _k _a _b _; do
    case "$1" in
      map:*) [[ "$_k" == map && "$_a" == "${1#map:}" ]] && { printf -v "$2" '%s' "$_b"; return 0; } ;;
      cycle:*) [[ "$_k" == cycle ]] && ((++_n == ${1#cycle:})) && { printf -v "$2" '%s' "$_a"; return 0; } ;;
      color:* | set:*) [[ "$_k" == "${1%%:*}" && "$_a" == "${1#*:}" ]] && { printf -v "$2" '%s' "$_b"; return 0; } ;;
    esac
  done < <(fzftab::saved)
  return 0
}

fzftab::_value() {
  # <id> <style> [<shown when empty>]: the value, and the saved one when the working copy differs
  local saved
  fzftab::_saved_style "$1" saved
  printf '%svalue%s   %s\n' "$FZFTAB_D" "$FZFTAB_R" "${2:-${3:-(the cycle: the color its place in a list gives)}}"
  [[ "$1" == seen:* || "$saved" == "$2" ]] || printf '%ssaved%s   %s\n' "$FZFTAB_D" "$FZFTAB_R" "${saved:-(not in the file)}"
  printf '\n'
}

fzftab::_names_of() {
  # <pattern>: the seen names this map pattern colors (the first pattern that matches them); succeeds
  # when the pattern is one of the help previews' roles
  local k a i=0 n m want=0
  local -a pats=() names=() out=()
  while IFS=$'\t' read -r k a _; do
    [[ "$k" == map ]] || continue
    pats+=("$a")
    ((++i))
    [[ "$a" == "$1" ]] && want=$i
  done < <(fzftab::work)
  mapfile -t names < <(fzftab::seen_names | cut -f1)
  while IFS=$'\t' read -r n m _; do ((m == want && want > 0)) && out+=("$n"); done \
    < <(fzftab::classify "${#pats[@]}" "${pats[@]}" "${#names[@]}" "${names[@]}")
  FZFTAB_NAMES=("${out[@]}")
  local IFS=,
  if [[ "$1" == all ]]; then
    printf "%scolors%s  the header's name all (every group's rows)\n" "$FZFTAB_D" "$FZFTAB_R"
  else
    printf '%scolors%s  %s\n' "$FZFTAB_D" "$FZFTAB_R" "${out[*]:-(no group name met so far)}"
  fi
  # a help preview role's pattern: the caller shows the usage line in the role colors
  zsh -f -o extendedglob -c 'for r in command argument option placeholder title; do [[ $r == ${~1} ]] && exit 0; done; exit 1' \
    zsh "$1" 2> /dev/null
}

fzftab::_seen() {
  # <name>: the commands it came from, the pattern coloring it, and why it is marked
  local name="$1" k a n m why cmds="" w
  local -a pats=() specials=()
  while IFS=$'\t' read -r k a _; do [[ "$k" == map ]] && pats+=("$a"); done < <(fzftab::work)
  while IFS=$'\t' read -r n a; do [[ "$n" == "$name" ]] && cmds="$a"; done < <(fzftab::seen_names)
  mapfile -t specials < <(fzftab::specials)
  IFS=$'\t' read -r n m why < <(fzftab::classify "${#pats[@]}" "${pats[@]}" 1 "$name" "${specials[@]}")
  printf '%sfrom%s    %s\n' "$FZFTAB_D" "$FZFTAB_R" "${cmds:-?}"
  [[ -r "${FZX_FZFTAB_GROUP_LOG:-}" ]] &&
    printf '%sfirst%s   %s\n' "$FZFTAB_D" "$FZFTAB_R" "$(awk -F'\t' -v n="$name" '$1 == n { print $3; exit }' "$FZX_FZFTAB_GROUP_LOG")"
  if ((m > 0)); then
    printf '%sby%s      %s\n' "$FZFTAB_D" "$FZFTAB_R" "${pats[m - 1]}"
  else
    printf '%sby%s      the cycle (enter gives it a pattern of its own)\n' "$FZFTAB_D" "$FZFTAB_R"
  fi
  if [[ -n "$why" ]]; then
    printf '\n%s* used elsewhere%s\n' $'\e['"${FZX_COLORS[title_loop]:-1;38;5;214}m" "$FZFTAB_R"
    while IFS= read -r w; do printf '  %s\n' "$w"; done <<< "${why//; /$'\n'}"
  fi
  printf '\n'
}

fzftab::_source_preview() {
  # <src:N>: the sources file's Nth row and the module's mode; a 5th column KIND says what fzf-tab takes from
  # it: preview (fzx previews the group's items and draws no list), else the list and its previews
  local n="${1#src:}" cmd group target note kind desc
  IFS=$'\t' read -r cmd group target note kind < <(awk -F'\t' -v n="$n" '/^#/ || NF < 3 { next } ++i == n' "${FZX_FZFTAB_SOURCES_FILE:-/dev/null}")
  [[ -n "${target:-}" ]] || return 0
  # the resolved tables of every module (executable ones, the user's own), as the completion lists them
  desc="$("$FZX_ROOT/bin/fzx" _complete targets 2> /dev/null | awk -F'\t' -v t="$target" '$1 == t { print $2; exit }')"
  printf '%scommand%s %s\n%sgroup%s   %s\n%smodule%s  fzx -m %s\n' "$FZFTAB_D" "$FZFTAB_R" "$cmd" "$FZFTAB_D" "$FZFTAB_R" "$group" \
    "$FZFTAB_D" "$FZFTAB_R" "$target"
  [[ -n "$desc" ]] && printf '         %s\n' "$desc"
  if [[ "${kind:-}" == preview ]]; then
    printf '%skind%s    preview: fzx previews the items (fzx preview-item %s WORD); the list stays as zsh makes it\n' \
      "$FZFTAB_D" "$FZFTAB_R" "$target"
  else
    printf '%skind%s    %s: fzx draws the list and previews its items\n' "$FZFTAB_D" "$FZFTAB_R" "${kind:-list}"
  fi
  printf '\n%s\n' "$note"
  [[ "${kind:-}" == preview ]] && return 0
  # what fzf-tab shows for the group: the first rows fzx rows prints (its header line, then DISPLAY),
  # cut off after 2 seconds as ~/.shell's fzf-tab-rows cuts it off (FZF_TAB_ROWS_TIMEOUT)
  local rows rc=0
  rows="$(timeout -k 1 "${FZF_TAB_ROWS_TIMEOUT:-2}" "$FZX_ROOT/bin/fzx" rows "$target" 2> /dev/null | head -n 12 | cut -f2-)" ||
    rc=$?
  if [[ -n "$rows" ]]; then
    printf '\n%sthe rows fzf-tab shows (fzx rows %s)%s\n%s\n' "$FZFTAB_D" "$target" "$FZFTAB_R" "$rows"
  elif ((rc == 124)); then
    printf '\n%sfzx rows %s takes over %ss: fzf-tab cuts it off, and the list stays as zsh makes it%s\n' "$FZFTAB_D" \
      "$target" "${FZF_TAB_ROWS_TIMEOUT:-2}" "$FZFTAB_R"
  else
    printf '\n%sfzx rows %s prints nothing here: the list stays as zsh makes it%s\n' "$FZFTAB_D" "$target" "$FZFTAB_R"
  fi
}

# fzftab::_cycle_takers <n>: "COMMAND<TAB>NAME" for each list the log met whose group at place N takes cycle color N
# (no pattern colors it), _palette first
fzftab::_cycle_takers() {
  local c n g by
  [[ -r "${FZX_FZFTAB_GROUP_LOG:-}" ]] || return 0
  while IFS= read -r c; do
    while IFS=$'\t' read -r n g by; do
      [[ "$by" == "cycle $1" ]] && printf '%s\t%s\n' "$c" "$n"
    done < <(fzftab::_list_rows "$c")
  done < <(awk -F'\t' 'NF >= 2 && !s[$2]++ { print $2 }' "$FZX_FZFTAB_GROUP_LOG")
}

# fzftab::_second <style2> <sgr> <sgr2>: the second color, and a multi-word name in both colors as fzf-tab draws it
fzftab::_second() {
  printf '%ssecond%s  %s\n' "$FZFTAB_D" "$FZFTAB_R" "${1:-(none: the whole name in the first color; ${FZX_KEYS[fzftab.edit2]:-alt-e} sets one)}"
  [[ -n "$1" ]] && printf '  \e[%sm%s\e[0m \e[%sm%s\e[0m %s-- a name of several words%s\n' "${2:-39}" recommend "${3:-39}" add \
    "$FZFTAB_D" "$FZFTAB_R"
  printf '\n'
}

# fzftab::_role <role> <style> <sgr>: a global color role: what it colors, its value and the saved one, a sample
fzftab::_role() {
  local what
  what="$(fzftab::roles | awk -F'\t' -v r="$1" '$1 == r { print $2; exit }')"
  printf '%srole%s    %s\n%s        %s%s\n' "$FZFTAB_D" "$FZFTAB_R" "$1" "$FZFTAB_D" "$what" "$FZFTAB_R"
  fzftab::_value "color:$1" "$2" "(fzf-tab's default)"
  [[ -n "$3" ]] && printf '  \e[%sm%s\e[0m\n\n' "$3" "a sample in the role's style"
}

# fzftab::_setting <name> <value>: a setting's catalog entry: what it does, the values it takes, fzf-tab's default,
# its value (without a set row, the one the shell sets) and the saved one
fzftab::_setting() {
  local name kind values def desc origin took live
  IFS=$'\t' read -r name kind values def desc origin < <(fzftab::setting "$1")
  [[ -n "${name:-}" ]] || return 0
  [[ "$values" == - ]] && values=""
  case "$kind" in
    one) took="one of: $values" ;;
    any) took="any of: $values" ;;
    numbers) took="$values numbers" ;;
    number) took="a number" ;;
    key) took="a key, as fzf names it (alt-x, f1)" ;;
    keys) took="keys, as fzf names them, a space between two" ;;
    list) took="words, a space between two (a word with a space in it goes in fzf-tab.zsh)" ;;
    *) took="free text${values:+ (as: $values)}" ;;
  esac
  [[ "$def" == - ]] && def="(none)"
  printf '%ssetting%s %s  %s(zstyle %s:fzf-tab:*%s %s)%s\n%s\n\n' "$FZFTAB_D" "$FZFTAB_R" "$name" "$FZFTAB_D" "'" "'" "$name" \
    "$FZFTAB_R" "$desc"
  printf '%stakes%s   %s\n%sdefault%s %s\n' "$FZFTAB_D" "$FZFTAB_R" "$took" "$FZFTAB_D" "$FZFTAB_R" "$def"
  [[ "$origin" == fork ]] && printf '%sorigin%s  the fork (njhoffman/fzf-tab): upstream fzf-tab does not read it\n' "$FZFTAB_D" "$FZFTAB_R"
  live="$(fzftab::live | awk -F'\t' -v n="$name" '$1 == n { print $2; exit }')"
  if [[ -n "$live" ]]; then
    live+="  $FZFTAB_D(set in zsh, not in ${FZX_FZFTAB_COLORS_FILE##*/})$FZFTAB_R"
  else
    live="(fzf-tab's default)"
  fi
  fzftab::_value "set:$name" "$2" "$live"
}

# fzftab::_keys <words...>: the key line, a bind's name (fzftab::key) and what it does alternately; up names
# the up and down keys together
fzftab::_keys() {
  local line="" k k2
  while (($# > 1)); do
    fzftab::key "$1" k
    if [[ "$1" == up ]]; then
      fzftab::key down k2
      k+="/$k2"
    fi
    line+="$FZFTAB_D$k$FZFTAB_R $2  "
    shift 2
  done
  printf '%s\n' "${line%  }"
}

# fzftab::preview <id> <style> <sgr> [<style2> <sgr2>]
fzftab::preview() {
  local id="${1:-}" style="${2:-}" esc="${3:-}" style2="${4:-}" esc2="${5:-}" gname roles=1 i=0 c n shown=0
  local -a FZFTAB_PP=() FZFTAB_PS=() FZFTAB_CS=() FZFTAB_NAMES=()
  local FZFTAB_FOCUS_SGR=""
  # the working copy, read once and never written: the preview runs on every focus, beside reloads
  local FZFTAB_ROWS
  FZFTAB_ROWS="$(FZFTAB_READONLY=1 fzftab::work)"
  fzftab::_palette
  case "$id" in
    map:*)
      gname="${id#map:}"
      printf '%spattern%s group:%s\n' "$FZFTAB_D" "$FZFTAB_R" "$gname"
      fzftab::_value "$id" "$style"
      fzftab::_second "$style2" "$esc" "$esc2"
      fzftab::_names_of "$gname" && roles=0
      printf '\n'
      # a list each for the first names it colors, that name in focus
      if ((${#FZFTAB_NAMES[@]})); then
        printf '%sin lists%s\n' "$FZFTAB_D" "$FZFTAB_R"
        for n in "${FZFTAB_NAMES[@]}"; do
          ((i++ < 3)) || break
          c="$(fzftab::_lists_of "$n" | head -1)"
          [[ -n "$c" ]] && fzftab::_header "$c" "$n" "$esc"
        done
        printf '\n'
      fi
      fzftab::_sample "${FZFTAB_NAMES[0]:-${gname//[*()]/}}" "$esc"
      ((roles == 0)) && fzftab::_roles_line
      fzftab::_keys enter color edit2 'second color' clear2 'clear it' new 'new pattern (the query)' remove remove \
        up order save save
      ;;
    cycle:*)
      local total
      n="${id#cycle:}" total="${#FZFTAB_CS[@]}"
      printf '%scycle%s   group:%s of %s: the group at place %s of a list takes it when no pattern colors that group,\n' \
        "$FZFTAB_D" "$FZFTAB_R" "$n" "$total" "$n"
      printf 'and so do places %s, %s, ... (a list leaves out the cycle colors that patterns give its groups)\n' "$((n + total))" "$((n + 2 * total))"
      fzftab::_value "$id" "$style"
      fzftab::_second "$style2" "$esc" "$esc2"
      printf '%staken in%s\n' "$FZFTAB_D" "$FZFTAB_R"
      while IFS=$'\t' read -r c gname; do
        ((shown++ < 3)) || continue
        fzftab::_header "$c" "$gname" "$esc"
      done < <(fzftab::_cycle_takers "$n")
      ((shown)) || printf '  (no list met so far has an uncolored group there)\n'
      ((shown > 3)) && printf '%s  and %s more%s\n' "$FZFTAB_D" "$((shown - 3))" "$FZFTAB_R"
      printf '\n'
      fzftab::_sample group "$esc"
      fzftab::_keys enter color edit2 'second color' clear2 'clear it' new 'add one (no query)' remove remove up order \
        save save
      ;;
    color:*)
      fzftab::_role "${id#color:}" "$style" "$esc"
      fzftab::_keys enter color remove "fzf-tab's default" save save
      ;;
    set:*)
      fzftab::_setting "${id#set:}" "$style"
      fzftab::_keys enter 'choose the value' remove "fzf-tab's default" save save
      ;;
    value:*) printf '%s\n' "${id#value:}" ;;
    seen:*)
      gname="${id#seen:}"
      printf '%sgroup%s   %s\n' "$FZFTAB_D" "$FZFTAB_R" "$gname"
      fzftab::_seen "$gname"
      fzftab::_lists_for "$gname" "$esc"
      fzftab::_sample "$gname" "$esc"
      fzftab::_keys enter 'give it a color of its own (a pattern of its name, before the others)'
      ;;
    src:*) fzftab::_source_preview "$id" ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$FZFTAB_DIR" fzftab
  fzftab::preview "$@"
}

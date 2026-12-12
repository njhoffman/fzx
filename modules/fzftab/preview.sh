#!/usr/bin/env bash
# fzftab preview: the row's color in a sample fzf-tab list (the group line with this group bracketed, rows
# with a " -- description"), what it colors or why a name is marked, and a help preview's line in the
# role colors when the row is one of them. Sources: the command line, the group, the module and its mode.

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

FZFTAB_D=$'\e[38;5;244m' FZFTAB_R=$'\e[0m'

# fzftab::_sample <name> <sgr>: the sample list: the group line, then two rows in the color
fzftab::_sample() {
  local name="$1" sgr="$2" desc="" c1="" c2="" k a
  local -a cyc=()
  fzftab::sgr_of "${FZX_FZFTAB_DESCRIPTION_STYLE:-}" desc
  while IFS=$'\t' read -r k a _; do [[ "$k" == cycle ]] && cyc+=("$a"); done < <(fzftab::work)
  ((${#cyc[@]})) && fzftab::sgr_of "${cyc[0]}" c1
  ((${#cyc[@]} > 1)) && fzftab::sgr_of "${cyc[1]}" c2
  [[ -n "$sgr" ]] || sgr=39
  printf '  \e[2;%sm  other  \e[0m\e[1;%sm[%s]\e[0m\e[2;%sm  more  \e[0m\n' "${c1:-39}" "$sgr" "$name" "${c2:-39}"
  printf '  \e[%sm%-10s\e[0m \e[%sm-- what the first one does\e[0m\n' "$sgr" first "${desc:-0}"
  printf '  \e[%sm%-10s\e[0m \e[%sm-- and the second\e[0m\n\n' "$sgr" second "${desc:-0}"
}

# fzftab::_roles_line: a help preview's usage line in the role colors (command, option, placeholder)
fzftab::_roles_line() {
  local k a b line="" r
  local -a pats=() styles=()
  local -A sgr=()
  while IFS=$'\t' read -r k a b; do [[ "$k" == map ]] && { pats+=("$a"); styles+=("$b"); }; done < <(fzftab::work)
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
  while IFS=$'\t' read -r _k _a _b; do
    case "$1" in
      map:*) [[ "$_k" == map && "$_a" == "${1#map:}" ]] && { printf -v "$2" '%s' "$_b"; return 0; } ;;
      cycle:*) [[ "$_k" == cycle ]] && ((++_n == ${1#cycle:})) && { printf -v "$2" '%s' "$_a"; return 0; } ;;
    esac
  done < <(fzftab::saved)
  return 0
}

fzftab::_value() {
  # <id> <style>: the value, and the saved one when the working copy differs
  local saved
  fzftab::_saved_style "$1" saved
  printf '%svalue%s   %s\n' "$FZFTAB_D" "$FZFTAB_R" "${2:-(the cycle: the color its place in a list gives)}"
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
  local IFS=,
  printf '%scolors%s  %s\n' "$FZFTAB_D" "$FZFTAB_R" "${out[*]:-(no group name met so far)}"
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
  if ((m > 0)); then
    printf '%sby%s      %s\n' "$FZFTAB_D" "$FZFTAB_R" "${pats[m - 1]}"
  else
    printf '%sby%s      the cycle (enter gives it a pattern of its own)\n' "$FZFTAB_D" "$FZFTAB_R"
  fi
  if [[ -n "$why" ]]; then
    printf '\n%s* used elsewhere%s\n' $'\e[1;38;5;214m' "$FZFTAB_R"
    while IFS= read -r w; do printf '  %s\n' "$w"; done <<< "${why//; /$'\n'}"
  fi
  printf '\n'
}

fzftab::_source_preview() {
  # <src:N>: the sources file's Nth row and the module's mode
  local n="${1#src:}" cmd group target note mod mode desc
  IFS=$'\t' read -r cmd group target note < <(awk -F'\t' -v n="$n" '/^#/ || NF < 3 { next } ++i == n' "${FZX_FZFTAB_SOURCES_FILE:-/dev/null}")
  [[ -n "${target:-}" ]] || return 0
  mod="${target%%:*}" mode="${target#*:}"
  [[ "$mode" == "$target" ]] && mode=""
  desc="$(awk -F'\t| {2,}' -v m="$mode" '$1 == "mode" && (m == "" ? $5 ~ /default/ : $2 == m) { print $4; exit }' \
    "$FZX_ROOT/modules/$mod/components.tsv" 2> /dev/null)"
  printf '%scommand%s %s\n%sgroup%s   %s\n%smodule%s  fzx -m %s\n' "$FZFTAB_D" "$FZFTAB_R" "$cmd" "$FZFTAB_D" "$FZFTAB_R" "$group" \
    "$FZFTAB_D" "$FZFTAB_R" "$target"
  [[ -n "$desc" ]] && printf '         %s\n' "$desc"
  printf '\n%s\n' "$note"
  if ! grep -q '^ *rows)' "$FZX_ROOT/bin/fzx" 2> /dev/null; then
    printf '\n%sfzf-tab draws these rows once fzx has `fzx rows` and `fzx preview-item`; until then the list is\nzsh'"'"'s own%s\n' \
      "$FZFTAB_D" "$FZFTAB_R"
  fi
}

# fzftab::preview <id> <style> <sgr>
fzftab::preview() {
  local id="${1:-}" style="${2:-}" esc="${3:-}" gname roles=1
  case "$id" in
    map:*)
      gname="${id#map:}"
      printf '%spattern%s %s\n' "$FZFTAB_D" "$FZFTAB_R" "$gname"
      fzftab::_value "$id" "$style"
      fzftab::_names_of "$gname" && roles=0
      printf '\n'
      fzftab::_sample "${gname//[*()]/}" "$esc"
      ((roles == 0)) && fzftab::_roles_line
      printf '%senter%s color  %salt-n%s new pattern (the query)  %salt-x%s remove  %salt-up/down%s order  %salt-k%s save\n' \
        "$FZFTAB_D" "$FZFTAB_R" "$FZFTAB_D" "$FZFTAB_R" "$FZFTAB_D" "$FZFTAB_R" "$FZFTAB_D" "$FZFTAB_R" "$FZFTAB_D" "$FZFTAB_R"
      ;;
    cycle:*)
      local n total
      n="${id#cycle:}" total="$(fzftab::work | grep -c '^cycle')"
      printf '%scycle color%s %s of %s: a list'"'"'s group number %s takes it when no pattern colors that\ngroup, and so do groups %s, %s, ...\n' \
        "$FZFTAB_D" "$FZFTAB_R" "$n" "$total" "$n" "$((n + total))" "$((n + 2 * total))"
      fzftab::_value "$id" "$style"
      fzftab::_sample group "$esc"
      printf '%senter%s color  %salt-n%s add one  %salt-x%s remove  %salt-up/down%s order  %salt-k%s save\n' \
        "$FZFTAB_D" "$FZFTAB_R" "$FZFTAB_D" "$FZFTAB_R" "$FZFTAB_D" "$FZFTAB_R" "$FZFTAB_D" "$FZFTAB_R" "$FZFTAB_D" "$FZFTAB_R"
      ;;
    seen:*)
      gname="${id#seen:}"
      printf '%sgroup%s   %s\n' "$FZFTAB_D" "$FZFTAB_R" "$gname"
      fzftab::_seen "$gname"
      fzftab::_sample "$gname" "$esc"
      printf '%senter%s give it a color of its own (a pattern of its gname, before the others)\n' "$FZFTAB_D" "$FZFTAB_R"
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

#!/usr/bin/env bash
# i3 preview: a window's properties from the tree (class, instance, title, workspace, size, floating, marks);
# a workspace's windows

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# i3::preview <id>
i3::preview() {
  local id="${1:-}" d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
  [[ -n "$id" ]] || return 0
  [[ -n "${NO_COLOR:-}" ]] && d="" r=""
  fzx::require pv
  if [[ "${FZX_MODE:-windows}" == workspaces ]]; then
    fzx::pv_title "workspace $id"
    # its windows: the class dim, then the title
    # shellcheck disable=SC2119  # no fields: the whole text
    i3::tree_windows | awk -F'\037' -v w="$id" -v d="$d" -v r="$r" '$2 == w { printf "%s%-16s%s %s\n", d, $4, r, $5 }' | fzx::glyphs_plain
    return 0
  fi
  [[ "$id" =~ ^[0-9]+$ ]] || return 0
  local f=()
  # one value a line, in the order below (a newline in a title would split it: made a space)
  # shellcheck disable=SC2119  # no fields: the whole text
  mapfile -t f < <(command i3-msg -t get_tree 2> /dev/null | command jq -r --argjson id "$id" '
    first(.. | objects | select(.id == $id)) |
    (.name // ""), (.window_properties.class // ""), (.window_properties.instance // ""),
    (.window_properties.window_role // ""), (.window // "" | tostring),
    "\(.rect.width)x\(.rect.height)+\(.rect.x)+\(.rect.y)", (.floating // ""),
    (if .fullscreen_mode == 1 then "yes" else "no" end), ((.marks // []) | join(" ")),
    (if .urgent then "yes" else "no" end) | gsub("[\n\t]"; " ")' | fzx::glyphs_plain)
  ((${#f[@]})) || return 0
  fzx::pv_title "${f[0]:-(no title)}" "${f[1]}"
  fzx::pv_kv class "${f[1]}" instance "${f[2]}" role "${f[3]}" window "${f[4]}" size "${f[5]}" \
    floating "${f[6]}" fullscreen "${f[7]}" marks "${f[8]}" urgent "${f[9]}"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" i3
  i3::preview "$@"
}

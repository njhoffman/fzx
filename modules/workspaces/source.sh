#!/usr/bin/env bash
# workspaces source: `workspace list` (FZX_WORKSPACE_CMD), KEY NAME TYPE ROOT STATE tab-separated, as
# "key<TAB>state<TAB>type<TAB>root<TAB>display": the family's open sessions first, then the predefined ones that are
# not open, then the recent directories, newest first. KEY is a session name, or the root of a closed recent directory; TYPE
# is claude, git, generic (a layouts/NN-TYPE.sh), a predefined session's name (its layouts/NAME.sh) or
# session (made by hand). Modes: all, open, recent (closed directories), predefined. In mode all the toggles
# add directories that are not workspaces yet, with the state new: claude (those with Claude Code sessions, from
# the claude module's scan) and repos (the repos module's list).

# workspaces::cmd: the workspace command, or fails when it is not there
workspaces::cmd() {
  local cmd="${FZX_WORKSPACE_CMD:-$HOME/.config/tmux/scripts/workspace}"
  [[ -x "$cmd" ]] || return 1
  printf '%s' "$cmd"
}

# workspaces::family: the session family's prefix (tmux's @send_session_family, default main)
workspaces::family() {
  local f=""
  [[ -n "${TMUX:-}" ]] && f="$(command tmux show-options -gqv @send_session_family 2> /dev/null)"
  printf '%s' "${f:-main}"
}

# workspaces::type_color <type> <var>: the escape for a type's icon and name
workspaces::type_color() {
  local -n _tc_out="$2"
  local _tc_c="${FZX_COLORS[workspaces_$1]:-${FZX_COLORS[workspaces_predefined]:-38;5;176}}"
  _tc_out=$'\e['"${_tc_c}m"
  [[ -n "${NO_COLOR:+x}" ]] && _tc_out=""
}

# workspaces::_claude_rows: "own|sessions<TAB>dir" for the directories with Claude Code sessions, last session first, out
# of the claude module's cache. Without one the scan is waited for; an old one is renewed behind the list.
workspaces::_claude_rows() (
  local dir cache
  dir="$(dirname "${BASH_SOURCE[0]}")/../claude"
  fzx::config_load "$dir" claude
  # not followed: its own source=./source.sh would resolve to this file, and shellcheck never ends
  # shellcheck source=/dev/null
  source "$dir/actions.sh"
  command -v claude-projects > /dev/null || return 0
  cache="$(claude::cache_file)"
  if [[ ! -f "$cache" ]]; then
    claude::refresh force || :
  elif (($(date +%s) - $(stat -c %Y "$cache") >= ${FZX_CLAUDE_TTL:-120})); then
    setsid -f "$dir/actions.sh" rescan < /dev/null > /dev/null 2>&1
  fi
  [[ -f "$cache" ]] || return 0
  # NF >= 14: claude-projects' columns (modules/claude/source.sh)
  LC_ALL=C command awk -F'\t' -v OFS='\t' 'NF >= 14 && $13 > 0 { print $12, ($14 == "own" ? "own" : "sessions"), $1 }' "$cache" |
    LC_ALL=C sort -t $'\t' -k1,1nr | cut -f2- |
    while IFS=$'\t' read -r kind dir; do
      dir="$(realpath -e -- "$dir" 2> /dev/null)" && printf '%s\t%s\n' "$kind" "$dir"
    done
)

# workspaces::_repo_rows: "repo<TAB>dir" for the repos module's repositories, by name
workspaces::_repo_rows() (
  local dir
  dir="$(dirname "${BASH_SOURCE[0]}")/../repos"
  fzx::config_load "$dir" repos
  # shellcheck source=../repos/source.sh
  source "$dir/source.sh"
  repos::list | command awk -F/ -v OFS='\t' '{ print tolower($NF), "repo", $0 }' | LC_ALL=C sort -t $'\t' -k1,1 -k3,3 | cut -f2-
)

# workspaces::list <cmd>: `workspace list`, and in mode all the toggles' directories after it (KEY and ROOT the
# directory, STATE new). One whose root the list has is left out; so is a directory known only from its Claude
# sessions below a claude or git workspace's root: it opens as that workspace.
workspaces::list() {
  local cmd="$1" on=" ${FZX_TOGGLES:-} "
  if [[ "${FZX_MODE:-all}" != all || "$on" != *" claude "* && "$on" != *" repos "* ]]; then
    "$cmd" list
    return
  fi
  {
    "$cmd" list
    printf '\x1e\n'
    [[ "$on" != *" claude "* ]] || workspaces::_claude_rows
    [[ "$on" != *" repos "* ]] || workspaces::_repo_rows
  } | LC_ALL=C command awk -F'\t' -v OFS='\t' -v home="$HOME" '
    $0 == "\x1e" { added = 1; next }
    !added {
      print
      seen[$4] = 1
      if (($3 == "claude" || $3 == "git") && $4 != home) roots[++n] = $4 "/"
      next
    }
    {
      dir = $2
      if (dir == "" || (dir in seen)) next
      if ($1 == "sessions") for (i = 1; i <= n; i++) if (index(dir, roots[i]) == 1) next
      seen[dir] = 1
      if (dir == home) name = "home"; else { name = dir; sub(/.*\//, "", name) }
      print dir, name, ($1 == "repo" ? "git" : "claude"), dir, "new"
    }'
}

workspaces::source() {
  local new cmd family on off r d types="" t ic c
  cmd="$(workspaces::cmd)" || { printf 'workspaces: no workspace command (FZX_WORKSPACE_CMD)\n' >&2; return 2; }
  family="$(workspaces::family)"
  fzx::require icons
  fzx::icon running on
  fzx::icon stopped off
  fzx::icon added new
  r=$'\e[0m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m"
  local con=$'\e['"${FZX_COLORS[workspaces_open]:-38;5;114}m"
  # shellcheck disable=SC2031  # a key, not the variable of that name
  local nm=$'\e['"${FZX_COLORS[name]:-1;38;5;111}m"
  local cnew=$'\e['"${FZX_COLORS[workspaces_new]:-38;5;81}m"
  [[ -n "${NO_COLOR:+x}" ]] && r="" d="" con="" cnew="" nm=""
  # type<US>icon<US>escape per known type, for awk
  for t in claude git generic session predefined; do
    ic="${FZX_WORKSPACES_ICONS[$t]:-}"
    [[ "${FZX_ICONS:-nerd}" == nerd ]] || ic=""
    workspaces::type_color "$t" c
    types+="$t"$'\x1f'"$ic"$'\x1f'"$c"$'\n'
  done
  # widths in screen cells (a UTF-8 locale: names and glyphs counted as they show)
  # shellcheck disable=SC2031  # set once, when core loads
  workspaces::list "$cmd" | LC_ALL=C.UTF-8 command awk -F'\t' -v mode="${FZX_MODE:-all}" -v fam="$family-" -v home="$HOME" \
    -v on="${on:-*}" -v off="${off:-.}" -v new="${new:-+}" -v con="$con" -v cnew="$cnew" -v nm="$nm" -v d="$d" -v r="$r" -v types="$types" \
    "$FZX_AWK_CELLS"'
    BEGIN {
      n = split(types, tl, "\n")
      for (i = 1; i <= n; i++) if (tl[i] != "") { split(tl[i], f, "\x1f"); icon[f[1]] = f[2]; col[f[1]] = f[3] }
    }
    NF < 5 { next }
    {
      key = $1; state = $5; pre = (key !~ /^\// && $3 == key)
      if (mode == "open" && state != "open") next
      if (mode == "recent" && !(state == "closed" && key ~ /^\//)) next
      if (mode == "predefined" && !pre) next
      name = $2; if (state != "new" && index(name, fam) == 1 && length(name) > length(fam)) name = substr(name, length(fam) + 1)
      # a long repository name does not push every path out of view (the path has it whole)
      if (state == "new" && cells(name) > 24) name = substr(name, 1, 22) ".."
      root = $4; if (root == home) root = "~"; else if (index(root, home "/") == 1) root = "~" substr(root, length(home) + 1)
      k = pre ? "predefined" : (($3 in icon) ? $3 : "predefined")
      c = ++rows; K[c] = key; S[c] = state; T[c] = $3; R[c] = $4; N[c] = name; P[c] = root; Y[c] = k; L[c] = pre
      if (cells(name) > wn) wn = cells(name)
      if (cells($3) > wt) wt = cells($3)
    }
    END {
      # the open sessions, then the predefined ones that are not, then the rest: each as the list has them
      for (g = 1; g <= 3; g++) for (i = 1; i <= rows; i++) {
        if (g != (S[i] == "open" ? 1 : L[i] ? 2 : 3)) continue
        mark = (S[i] == "open") ? con on r : (S[i] == "new") ? cnew new r : d off r
        ic = icon[Y[i]]; ty = (ic == "" ? "" : ic " ") T[i]
        printf "%s\t%s\t%s\t%s\t%s %s%*s  %s%s%s%*s  %s%s%s\n", K[i], S[i], T[i], R[i], mark, nm N[i] r, wn - cells(N[i]), "",
          col[Y[i]], ty, r, wt - cells(T[i]), "", d, P[i], r
      }
    }'
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" workspaces
  workspaces::source "$@"
}

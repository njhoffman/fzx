#!/usr/bin/env bash
# the problems mode: what zsh-complete's lint knows to be wrong with the completions (sourced by source.sh). Its rows, its
# preview and its actions; the completions and matches modes show some of it too

# shell::problems_file <var>: where the last list is kept, `zsh-complete lint --report --tsv`
shell::problems_file() { printf -v "$1" '%s/shell/problems.tsv' "${FZX_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/fzx}"; }

# shell::lint_db <var>: zsh-complete's results; fails without one
shell::lint_db() {
  printf -v "$1" '%s/zsh-complete/lint.db' "${XDG_STATE_HOME:-$HOME/.local/state}"
  [[ -s "${!1}" ]]
}

# shell::problems_refresh: ask zsh-complete again (from its results: nothing is completed); fails when it cannot say
shell::problems_refresh() {
  local z file tmp
  shell::zsh_complete z || { printf 'shell: zsh-complete not found (FZX_SHELL_ZSH_COMPLETE)\n' >&2; return 1; }
  shell::problems_file file
  mkdir -p -- "${file%/*}" && fzx::mktemp tmp || return 1
  # it exits 1 when there are errors among them
  (cd ~ && NO_COLOR=1 "$z" lint --report --tsv) > "$tmp" 2> /dev/null
  if [[ "$(head -n 1 "$tmp")" == $'severity\trule\tcommand\t'* ]]; then
    mv -f -- "$tmp" "$file"
  else
    rm -f -- "$tmp" "$file"
    return 1
  fi
}

# shell::problems: a row each: the command, the rule in its severity's color, which line (or the subcommand), the source
# and an example. FZX_SORT: rule (lint's own order, the worst first; the default), name or source. The kind field tells a
# command's rows apart: problem:RULE:LINE:WORD, the word only where a line can have several
shell::problems() {
  local file opts=() sort="${FZX_SORT:-rule}" by=(cat) bad="${FZX_COLORS[shell_problem_error]:-38;5;203}" odd="${FZX_COLORS[shell_problem_format]:-38;5;180}"
  local mine="${FZX_COLORS[shell_problem_flagged]:-38;5;117}"
  fzx::require header
  fzx::header_print 2 "${sort^^}" NAME 25 0 RULE 13 0 WHERE 13 0 SOURCE 21 0 EXAMPLE 0 0
  if ! shell::problems_refresh; then
    fzx::or_note 2 "nothing is known yet: run zsh-complete lint" < /dev/null
    return
  fi
  shell::problems_file file
  [[ -n "${NO_COLOR:+x}" ]] && bad="" odd="" mine=""
  mapfile -t opts < <(shell::colors)
  case "$sort" in
    name) by=(sort -s -t $'\t' "-k1,1") ;;
    source) by=(sort -s -t $'\t' "-k2,2" "-k1,1") ;;
  esac
  # the sort keys go first, and are cut off after
  awk -F'\t' "${opts[@]}" -v bad="$bad" -v odd="$odd" -v mine="$mine" -v sort="$sort" -v hl="${FZX_COLORS[sorted]:-}" "$SHELL_AWK_LIB"'
    function esc(c) { return c == "" ? "" : "\033[" c "m" }
    BEGIN { on = hl != "" && r != "" ? "\033[" hl "m" : "" }
    FNR == 1 { next }
    {
      many = $4 == "typed" || $4 == "noted"
      where = many ? ($9 == "-" ? "-" : $9) : $4
      text = many ? $10 : ($9 == "-" ? $10 : $10 == "-" ? $9 : $9 ": " $10)
      if (text == "-") text = ""
      if ($8 > 1) text = $8 " x  " text
      if ($7 > 0) text = ":" $7 "  " text
      printf "%s\t%s\t%s\tproblem:%s:%s:%s\t%s %s %s %s %s\n", $3, $5, $3, $2, $4, (many ? $9 : ""),
        cell(c_name (sort == "name" ? on : ""), $3, 24),
        cell(esc($1 == "error" ? bad : $1 == "flagged" ? mine : odd) (sort == "rule" ? on : ""), $2, 12), cell(c_context, where, 12),
        cell(c_dim (sort == "source" ? on : ""), $5, 20), cut(text) ($12 == 1 ? c_kind "  new" r : "")
    }' "$file" | LC_ALL=C "${by[@]}" | cut -f3- | fzx::or_note 2 "no problems"
}

# shell::problem_row <name> <kind> <var...>: the fields of the row in the last list (severity rule command line source file at
# count word detail since new); fails when it is gone
shell::problem_row() {
  local _file _row _rule _line _word _kind="${2#problem:}"
  _rule="${_kind%%:*}" _kind="${_kind#*:}"
  _line="${_kind%%:*}" _word="${_kind#*:}"
  shell::problems_file _file
  _row="$(ZWORD="$_word" awk -F'\t' -v c="$1" -v u="$_rule" -v l="$_line" \
    'FNR > 1 && $3 == c && $2 == u && $4 == l && (ENVIRON["ZWORD"] == "" || $9 == ENVIRON["ZWORD"]) { print; exit }' "$_file" 2> /dev/null)"
  [[ -n "$_row" ]] || return 1
  shift 2
  shell::split "$_row" "$@"
}

# shell::known_problems <command> [rule to leave out] [line of it]: what else is wrong with it, a line each
shell::known_problems() {
  local file
  shell::problems_file file
  [[ -s "$file" ]] || return 0
  awk -F'\t' -v c="$1" -v u="${2:-}" -v l="${3:-}" -v d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" -v r=$'\e[0m' -v k=$'\e['"${FZX_COLORS[shell_problem_format]:-38;5;180}m" -v plain="${NO_COLOR:+x}" '
    BEGIN { if (plain != "") d = r = k = "" }
    FNR > 1 && $3 == c && !($2 == u && $4 == l) {
      text = $9 == "-" ? $10 : $10 == "-" ? $9 : $9 ": " $10
      printf "%s%-12s%s %s%-10s%s %s\n", k, $2, r, d, $4, r, (text == "-" ? "" : text) }' "$file"
}

# shell::preview_problem <name> <kind>: what is wrong and since when, what else is, the lines of the file where it is, and the
# completion's rows as lint saw them with the faulty ones marked
shell::preview_problem() {
  # shellcheck disable=SC2034  # the row's fields, not all of them shown
  local severity rule command line source file at count word detail since new db rows more from to
  local b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m' l=$'\e['"${FZX_COLORS[shell_context]:-38;5;110}m" x=$'\e['"${FZX_COLORS[shell_problem_error]:-38;5;203}m"
  [[ -n "${NO_COLOR:+x}" ]] && b="" d="" r="" l="" x=""
  shell::problem_row "$1" "$2" severity rule command line source file at count word detail since new || return 0
  printf '%s%s%s\n\n' "$b" "$command" "$r"
  printf '%sproblem%s   %s%s%s%s\n' "$l" "$r" "$x" "$rule" "$r" "$( ((count > 1)) && printf ', %s times' "$count")"
  case "$line" in
    arguments) printf '%sline%s      %s \n' "$l" "$r" "$command" ;;
    switches) printf '%sline%s      %s -\n' "$l" "$r" "$command" ;;
    typed | noted) [[ "$word" == - ]] || printf '%ssub%s       %s\n' "$l" "$r" "$word" ;;
  esac
  [[ "$line" == @(typed|noted) || "$word" == - ]] || printf '%sword%s      %s\n' "$l" "$r" "$word"
  [[ "$detail" == - ]] || printf '%sdetail%s    %s\n' "$l" "$r" "$detail"
  printf '%ssince%s     %s\n%ssource%s    %s\n' "$l" "$r" "$since" "$l" "$r" "$source"
  [[ "$file" == - ]] || printf '%sfile%s      %s%s\n' "$l" "$r" "$(fzx::tilde "$file")" "$( ((at)) && printf ':%s' "$at")"
  more="$(shell::known_problems "$command" "$rule" "$line")"
  [[ -n "$more" ]] && printf '\n%salso%s\n%s\n' "$b" "$r" "$more"
  if ((at)) && [[ -r "$file" ]]; then
    from=$((at > 4 ? at - 4 : 1)) to=$((at + 6))
    printf '\n'
    awk -v a="$from" -v z="$to" -v at="$at" -v d="$d" -v r="$r" -v x="$x" \
      'NR > z { exit } NR >= a { printf "%s%5d%s %s\n", (NR == at ? x ">" : d " "), NR, r, $0 }' "$file"
  fi
  command -v sqlite3 > /dev/null && shell::lint_db db || return 0
  [[ "$line" == @(arguments|switches) ]] || line=arguments
  rows="$(command sqlite3 -readonly "$db" "select rows from samples where command = '${command//\'/\'\'}' and line = '$line'" 2> /dev/null)"
  [[ -n "$rows" ]] || return 0
  printf '\n%swhat it offers%s\n' "$b" "$r"
  awk -F'\t' -v d="$d" -v r="$r" -v x="$x" '
    $0 == "" { next }
    $2 != group { group = $2; if (group != "-") printf "%s%s%s\n", d, group, r }
    { if ($1 == "-") print "  " $3; else printf "%s! %s%s  %s%s%s\n", x, $3, r, d, $1, r }' <<< "$rows"
}

# shell::edit_completion <file> <name> [line]: a downloaded one as an override (zsh-complete keeps the change as a patch),
# any other in $EDITOR
shell::edit_completion() {
  local data="${FZX_SHELL_COMPLETION_SOURCES:-${XDG_DATA_HOME:-$HOME/.local/share}/zsh/completions/sources}" z real editor=()
  real="$(readlink -f -- "$1")"
  # empty when its parent is missing too (nothing was ever downloaded): then it would match every path
  data="$(readlink -f -- "$data")"
  if [[ -n "$data" && ("$real" == "$data"/*/* || "$real" == "${data%/sources}"/overrides/*/*) ]] && shell::zsh_complete z; then
    real="${real#"${data%/sources}"/}"
    "$z" overrides --edit "${real#*/}"
    fzx::pause $?
    return
  fi
  fzx::go_editor editor
  if ((${3:-0})) && [[ "${editor[0]##*/}" == @(vi|vim|nvim) ]]; then
    command "${editor[@]}" "+$3" -- "$1"
  else
    shell::edit_at "$1" "$2"
  fi
}

# shell::choose_source <command>: another source for it, picked from what zsh-complete compare says of each
shell::choose_source() {
  local z table words name
  shell::zsh_complete z || { shell::_say "shell: zsh-complete not found"; return 0; }
  fzx::mktemp table && fzx::mktemp words || return 1
  printf '\e[2mcompleting %s with each source...\e[0m\n' "$1"
  (cd ~ && NO_COLOR=1 "$z" compare "$1" --tsv) > "$table" 2> "$words" || { shell::_say "$(< "$words")"; return 0; }
  awk -F'\t' '$1 != "source" && $4 == 1 && $1 != "kind" { printf "%-8s %s  %s\n", $1, $14, ($15 == "-" ? "" : $15) }' "$table" > "$words"
  name="$(awk -F'\t' '
      function n(x) { return x == "-" ? "?" : x }
      $1 == "source" && ($4 == 1 || $13 != "-") {
        printf "%s\t%-24s %5s %8s %5s %7s %9s %6s ms  %s\n", ($4 == 1 ? "" : $3), $3 ($4 == 1 ? " *" : ""), $5, n($6), n($7), $8, ($9 == "-" ? "-" : $9 "%"), $10, $11 }' "$table" |
    { printf '\t%-24s %5s %8s %5s %7s %9s %9s  %s\n' SOURCE HAS MISSING GONE OTHERS DESCRIBED TIME PROBLEMS; command cat; } |
    command fzf --delimiter=$'\t' --with-nth=2.. --accept-nth=1 --header-lines=1 --no-multi --prompt="source for $1> " \
      --header="* is in use; below, what it lacks and what its program does not name" --preview="command cat -- ${words@Q}" --preview-window=down,50%,border-top,nohidden)" || return 0
  [[ -n "$name" ]] || return 0
  (cd ~ && "$z" compare "$1" --use="${name%%,*}")
  fzx::pause
}

# shell::problem_action <recheck|compare|choose|allow|issues> <command> [kind]
shell::problem_action() {
  local z file url="" rule why command="$2"
  shell::zsh_complete z || { shell::_say "shell: zsh-complete not found"; return 0; }
  case "$1" in
    # (it exits 1 for errors it finds)
    recheck) (cd ~ && "$z" lint "$command"); fzx::pause ;;
    compare) (cd ~ && CLICOLOR_FORCE=1 "$z" compare "$command") 2>&1 | ${PAGER:-less -R} ;;
    choose) shell::choose_source "$command" ;;
    allow)
      rule="${3#problem:}" rule="${rule%%:*}"
      if [[ "$rule" == flagged ]]; then
        "$z" flag "$command" --remove
        return
      fi
      printf 'Accept %s of %s from now on. Why is it right as it is? (nothing: leave it) ' "$rule" "$command"
      IFS= read -r why || return 0
      [[ -n "$why" ]] || return 0
      "$z" lint --allow="$rule" --why="$why" "$command"
      ;;
    issues)
      shell::completions_file file
      url="$(awk -F'\t' -v c="$command" '$1 == "active" && $2 == c && $6 ~ /^https?:/ { print $6; exit }' "$file" 2> /dev/null)"
      [[ -n "$url" ]] || { printf 'no upstream known for %s\n' "$command" >&2; return 1; }
      [[ "$url" =~ ^https?://(github\.com|raw\.githubusercontent\.com)/([^/]+/[^/]+) ]] && url="https://github.com/${BASH_REMATCH[2]%.git}/issues"
      fzx::require builtin
      fzx::open_url "$url"
      ;;
  esac
}

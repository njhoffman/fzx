#!/usr/bin/env bash
# repl source: what the list shows of the input (jq and yq: the document's paths; the other modes: its lines,
# numbered), and the helpers the preview and actions share: the input, the filter run, the command line.
# The input is a FILE argument (fzx repl:jq FILE) or what was piped into fzx (the session's spool).

# repl::input <var> [args...]: the input file: the first argument naming a readable file, else the piped input
repl::input() {
  local _ri_var="$1" _ri_a _ri_f=""
  shift
  for _ri_a; do
    [[ "$_ri_a" != -* && -f "$_ri_a" && -r "$_ri_a" ]] && { _ri_f="$_ri_a"; break; }
  done
  if [[ -z "$_ri_f" ]] && declare -F fzx::in_session > /dev/null && fzx::in_session; then
    fzx::require stdin
    fzx::stdin_on && fzx::meta_get stdin _ri_f 2> /dev/null
  fi
  printf -v "$_ri_var" '%s' "$_ri_f"
  [[ -n "$_ri_f" ]]
}

# repl::tool <mode>: the program the mode runs, installed (sed must take --sandbox: GNU sed)
repl::tool() {
  case "$1" in
    jq) command -v jq ;;
    yq) command -v yq && command -v jq ;;
    awk) command -v gawk ;;
    sed) command -v sed && command sed --sandbox -n '' < /dev/null ;;
    grep) command -v grep ;;
    sh) command -v bash ;;
    *) return 1 ;;
  esac > /dev/null 2>&1
}

# repl::run <mode> <query> <input> [color 0|1]: the filter over the input, its output on stdout, its errors on
# stderr. An empty sed script or grep pattern passes the input through. REPL_LIMIT: words before the program (the
# preview's timeout). The query follows a --, so one that starts with a dash is no switch (yq's -i edits the file)
repl::run() {
  local mode="$1" q="$2" in="$3" color="${4:-0}" c=() rc=0
  case "$mode" in
    jq)
      ((color)) && c=(-C) || c=(-M)
      command "${REPL_LIMIT[@]}" jq "${c[@]}" -- "$q" "$in"
      ;;
    yq)
      ((color)) && c=(-C) || c=(-M)
      command "${REPL_LIMIT[@]}" yq "${c[@]}" eval -- "$q" "$in"
      ;;
    awk) command "${REPL_LIMIT[@]}" gawk --sandbox -- "$q" "$in" ;;
    sed) command "${REPL_LIMIT[@]}" sed --sandbox -E -- "$q" "$in" ;;
    grep)
      if [[ -z "$q" ]]; then
        command cat -- "$in"
      else
        ((color)) && c=(--color=always) || c=(--color=never)
        command "${REPL_LIMIT[@]}" grep -E "${c[@]}" -- "$q" "$in" || rc=$?
        # no match is not an error
        ((rc == 1)) && rc=0
        return "$rc"
      fi
      ;;
    sh) command "${REPL_LIMIT[@]}" bash -c "$q" < "$in" ;;
    *)
      printf 'repl: unknown mode: %s\n' "$mode" >&2
      return 2
      ;;
  esac
}

# repl::capped: stdin up to FZX_REPL_MAX_KB, the rest not read (what writes it ends), and a line that says so
repl::capped() {
  local max=$((${FZX_REPL_MAX_KB:-2048} * 1024))
  LC_ALL=C head -c "$max" | LC_ALL=C awk -v max="$max" -v dim="${FZX_COLORS[dim]:-38;5;244}" -v plain="${NO_COLOR:+x}" '
    { n += length($0) + 1; print }
    END { if (n >= max) { s = "... cut at " max / 1024 " KB (FZX_REPL_MAX_KB)"; print plain != "" ? s : "\033[0;" dim "m" s "\033[0m" } }'
}

# repl::command <mode> <query> [file]: the command line that runs the filter, the query single-quoted (after a -- when it
# starts with a dash); without a file (piped input) the command reads stdin
repl::command() {
  local q="'${2//\'/\'\\\'\'}'" f=""
  [[ -n "${3:-}" ]] && printf -v f ' %q' "$3"
  [[ "$1" != sh && "$2" == -* ]] && q="-- $q"
  case "$1" in
    jq) printf 'jq %s%s\n' "$q" "$f" ;;
    yq) printf 'yq eval %s%s\n' "$q" "$f" ;;
    awk) printf 'awk %s%s\n' "$q" "$f" ;;
    sed) printf 'sed -E %s%s\n' "$q" "$f" ;;
    grep) printf 'grep -E %s%s\n' "$q" "$f" ;;
    sh)
      # the input goes to the first command, as it ran: a redirection after a pipeline is its last command's
      if [[ -z "$f" ]]; then printf '%s\n' "$2"
      elif [[ "$2" != *[$'|;&#()<>\n']* ]]; then printf '%s <%s\n' "$2" "$f"
      elif [[ "$2" == *[$'#\n']* || "$2" =~ [\;\&][[:space:]]*$ ]]; then printf 'bash -c %s <%s\n' "$q" "$f"
      else printf '{ %s; } <%s\n' "$2" "$f"; fi
      ;;
  esac
}

# repl::_paths: a JSON document on stdin -> its paths as jq filters, one a line, each once, in document order:
# an array index is [] (.a.b[].c), a key that is not an identifier is quoted (.a["my-key"], .["0x"])
repl::_paths() {
  command jq -r 'paths | map(if type == "number" then "[]"
      elif test("^[A-Za-z_][A-Za-z0-9_]*$") then "." + . else "[" + tojson + "]" end)
    | join("") | if startswith("[") then "." + . else . end' | LC_ALL=C awk '!seen[$0]++'
}

# repl::rows <mode>: the input on stdin -> rows "ID<TAB>SHOWN": jq and yq a path each (the id is the path),
# the line modes each line with its number (the id)
repl::rows() {
  case "$1" in
    jq) repl::_paths | LC_ALL=C awk '{ print $0 "\t" $0 }' ;;
    yq) command yq -o=json eval . - | repl::_paths | LC_ALL=C awk '{ print $0 "\t" $0 }' ;;
    *) LC_ALL=C awk '{ print NR "\t" $0 }' ;;
  esac
}

# repl::stdin_rows: piped input (lib/stdin.sh) -> rows "ID<TAB>LINE<TAB>SHOWN"
repl::stdin_rows() {
  repl::rows "${FZX_MODE:-jq}" | LC_ALL=C awk '{ i = index($0, "\t"); l = substr($0, i + 1); print substr($0, 1, i) l "\t" l }'
}

# repl::source [FILE]: the rows of the input; a note when there is none, or the mode's tool is missing
repl::source() {
  local mode="${FZX_MODE:-jq}" in err
  if ! repl::tool "$mode"; then
    printf 'repl: %s is not installed\n' "$([[ "$mode" == awk ]] && echo gawk || echo "$mode")" >&2
    return 1
  fi
  if ! repl::input in "$@"; then
    fzx::note_row 1 "no input: fzx repl:$mode FILE, or cmd | fzx -m repl:$mode"
    return 0
  fi
  if [[ "$mode" == jq || "$mode" == yq ]]; then
    fzx::mktemp err || return 1
    fzx::noted 1 "no paths: the input is a single value, or empty" repl::_paths_of "$mode" "$in" "$err"
    # the paths filter's own error (the pipe's status is the last command's)
    if [[ -s "$err" ]]; then
      fzx::note_row 1 "not $([[ "$mode" == jq ]] && echo JSON || echo YAML): $(head -1 "$err")"
    fi
    rm -f -- "$err"
    return 0
  fi
  fzx::noted 1 "the input is empty" repl::rows "$mode" < "$in"
}

# repl::_paths_of <jq|yq> <input> <error file>: the document's rows; fails when it is not one
repl::_paths_of() {
  repl::rows "$1" < "$2" 2> "$3"
  [[ ! -s "$3" ]]
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" repl
  repl::source "$@"
}

#!/usr/bin/env bash
# stdin: piping into fzx (`cmd | fzx`). The input is spooled into a file (fzf relaunches through become(), so it is
# read more than once), its first lines are offered to each module's <module>::detect (FZX_STDIN_DETECT order) and
# the first that recognises them runs, in the mode it names and that mode alone, with its source replaced by
# the piped lines: <module>::stdin_rows puts the module's id fields before each line ("ID<TAB>line"), so its
# preview and actions work, while fzf shows the line as it came (--with-nth=-1). Nothing recognised: the stdin
# module, the lines alone. See docs/design.md, "Piping".

# fzx::stdin_piped: stdin is a pipe or a file (not a terminal, and not /dev/null as a launcher gives it)
fzx::stdin_piped() {
  [[ ! -t 0 ]] && { [[ -p /dev/stdin ]] || { [[ -f /dev/stdin ]] && [[ -s /dev/stdin ]]; }; }
}

# fzx::stdin_spool <var>: stdin copied into a new file under FZX_RUNTIME_DIR by a background cat (so a stream
# that never ends, tail -f, still shows its lines as they come); the file's path into var, the writer's pid
# into _FZX_STDIN_PID. The first lines are waited for (FZX_STDIN_DETECT_LINES of them, the end of the input,
# or FZX_STDIN_WAIT_MS), so detection has something to read. The name carries fzx's pid (stdin.PID.XXXXXX), so gc
# removes a spool whose fzx is gone; until a session takes it, an EXIT trap stops the writer and removes it
# (run_new's own trap takes over from there).
fzx::stdin_spool() {
  local _ss_file _ss_want="${FZX_STDIN_DETECT_LINES:-20}" _ss_ms="${FZX_STDIN_WAIT_MS:-1000}" _ss_i _ss_n
  mkdir -p -- "$FZX_RUNTIME_DIR" || return 1
  _ss_file="$(mktemp "$FZX_RUNTIME_DIR/stdin.$$.XXXXXX")" || return 1
  _FZX_STDIN_FILE="$_ss_file"
  trap 'fzx::stdin_drop' EXIT
  # an explicit redirection: without job control bash gives a background command /dev/null for stdin
  command cat < /dev/stdin > "$_ss_file" &
  _FZX_STDIN_PID=$!
  # fzx itself no longer reads it
  exec 0< /dev/null
  for ((_ss_i = 0; _ss_i < _ss_ms / 20; _ss_i++)); do
    kill -0 "$_FZX_STDIN_PID" 2> /dev/null || break
    _ss_n="$(fzx::stdin_lines "$_ss_file" | head -n "$_ss_want" | wc -l)"
    ((_ss_n >= _ss_want)) && break
    sleep 0.02
  done
  printf -v "$1" '%s' "$_ss_file"
}

# fzx::stdin_nul <spool>: its items end with NUL (find -print0, git ls-files -z): there is one in its first 64 KB
fzx::stdin_nul() { [[ -n "$(head -c 65536 -- "$1" 2> /dev/null | LC_ALL=C tr -dc '\0' | LC_ALL=C tr '\0' x | head -c 1)" ]]; }

# fzx::stdin_plain: items that end with NUL as lines, each as it comes; a line break inside one is a "?", as ls shows it
# (rows are lines everywhere: such an item is listed, but names no file)
fzx::stdin_plain() {
  local _sp=()
  command -v stdbuf > /dev/null && _sp=(stdbuf -o0)
  LC_ALL=C "${_sp[@]}" tr '\n\0' '?\n'
}

# fzx::stdin_lines <spool>: what it holds so far, as lines
fzx::stdin_lines() {
  if fzx::stdin_nul "$1"; then fzx::stdin_plain < "$1"; else command cat -- "$1"; fi
}

# fzx::stdin_drop: the spool's writer stopped and the spool removed, unless a session has taken it (its stdin)
fzx::stdin_drop() {
  [[ -n "${_FZX_STDIN_PID:-}" ]] && kill "$_FZX_STDIN_PID" 2> /dev/null
  [[ -n "${_FZX_STDIN_FILE:-}" && "$_FZX_STDIN_FILE" != */stdin ]] && rm -f -- "$_FZX_STDIN_FILE"
  return 0
}

# fzx::stdin_detect <spool> <var>: the first module of FZX_STDIN_DETECT (then every other module with a detect
# hook, by name) whose <module>::detect recognises the spool's first lines, as "module:mode"; "stdin" when none
# does. A detect hook reads the lines on its stdin and prints the mode to run in (nothing: the default mode).
fzx::stdin_detect() {
  local _sd_file="$1" _sd_var="$2" _sd_head _sd_m _sd_dir _sd_mode _sd_seen=" " _sd_order=()
  _sd_head="$(fzx::stdin_lines "$_sd_file" | head -n "${FZX_STDIN_DETECT_LINES:-20}")"
  if [[ -z "$_sd_head" ]]; then
    printf -v "$_sd_var" stdin
    return 0
  fi
  _sd_order=("${FZX_STDIN_DETECT[@]}")
  local _sd_all=() _sd_d _sd_p
  IFS=: read -ra _sd_all <<< "$FZX_MODULE_PATH"
  for _sd_d in "${_sd_all[@]}"; do
    for _sd_p in "$_sd_d"/*/manifest.sh; do
      [[ -f "$_sd_p" ]] && grep -q '::detect()' "$_sd_p" && _sd_order+=("$(basename "${_sd_p%/manifest.sh}")")
    done
  done
  for _sd_m in "${_sd_order[@]}"; do
    [[ "$_sd_seen" == *" $_sd_m "* ]] && continue
    _sd_seen+="$_sd_m "
    _sd_dir="$(fzx::module_find "$_sd_m")" || continue
    [[ -f "$_sd_dir/manifest.sh" ]] || continue
    _sd_mode="$(
      # shellcheck source=/dev/null
      source "$_sd_dir/manifest.sh" > /dev/null 2>&1 || exit 1
      declare -F "$_sd_m::detect" > /dev/null || exit 1
      "$_sd_m::detect" <<< "$_sd_head"
    )" || continue
    fzx::log info "stdin: $_sd_m recognises the input${_sd_mode:+ (mode $_sd_mode)}"
    printf -v "$_sd_var" '%s%s' "$_sd_m" "${_sd_mode:+:$_sd_mode}"
    return 0
  done
  fzx::log info "stdin: no module recognises the input"
  printf -v "$_sd_var" stdin
}

# fzx::stdin_on: this session's rows are piped lines (meta/stdin, the spool's path)
fzx::stdin_on() {
  local _so=""
  fzx::meta_get stdin _so 2> /dev/null && [[ -n "$_so" ]]
}

# fzx::stdin_cat: the spool, all of it; while its writer is still reading the pipe, followed as it grows until
# the writer is done
fzx::stdin_cat() {
  local file="" pid="" as=(command cat)
  fzx::meta_get stdin file || return 1
  fzx::meta_get stdin_pid pid 2> /dev/null || :
  fzx::stdin_nul "$file" && as=(fzx::stdin_plain)
  if [[ -n "$pid" ]] && kill -0 "$pid" 2> /dev/null; then
    tail -n +1 --pid="$pid" -f -- "$file" | "${as[@]}"
  else
    "${as[@]}" < "$file"
  fi
}

# fzx::stdin_source: the source of a piped session: the spool's lines through the module's
# <module>::stdin_rows ("IDS<TAB>LINE<TAB>SHOWN": the ids its actions read, the line as it came, then as fzf shows
# it, tabs made spaces), the stdin module's when it has none
fzx::stdin_source() {
  if declare -F "$FZX_MODULE::stdin_rows" > /dev/null; then
    fzx::stdin_cat | "$FZX_MODULE::stdin_rows"
  else
    fzx::stdin_cat | fzx::stdin_rows_plain
  fi
}

# fzx::stdin_rows_plain: lines into rows without an id ("<TAB>LINE<TAB>SHOWN"): fzf shows only the last field
# (--with-nth=-1), where a tab would cut the line, so tabs become spaces there; a picker prints LINE, tabs and all
fzx::stdin_rows_plain() {
  LC_ALL=C fzx::sed_lines 'h; s/\t/    /g; H; x; s/\n/\t/; s/^/\t/'
}

# fzx::stdin_opts: after the module's options, for a piped session: fzf shows each row's last field (the line as
# it came), a first line without an id is the header (the module's own header lines dropped), a picker prints the
# lines, and the module's mode is its only one
fzx::stdin_opts() {
  local _o _out=() _first="" _file="" _rows _k
  for _o in "${FZX_OPTS[@]}"; do
    case "$_o" in
      --with-nth=* | --header-lines=* | --delimiter=* | --nth=* | --freeze-left=* | --keep-right) ;;
      *) _out+=("$_o") ;;
    esac
  done
  FZX_OPTS=("${_out[@]}" --delimiter=$'\t' --with-nth=-1 --freeze-left=0)
  fzx::meta_get stdin _file
  _rows=fzx::stdin_rows_plain
  declare -F "$FZX_MODULE::stdin_rows" > /dev/null && _rows="$FZX_MODULE::stdin_rows"
  _first="$(fzx::stdin_lines "$_file" | head -n 1 | "$_rows")"
  [[ -n "$_first" && "${_first%%$'\t'*}" == "" && "$FZX_MODULE" != stdin ]] && FZX_OPTS+=(--header-lines=1)
  # a picker prints the line as it came: the fields from LINE's to the last but one (LINE's tabs make more of
  # them); where LINE starts, a line without a tab tells
  if [[ "${FZX_PRINT:-0}" == 1 ]]; then
    _k="$(printf 'x\n' | "$_rows" | LC_ALL=C awk -F'\t' '{ print NF - 1; exit }')"
    [[ "$_k" =~ ^[0-9]+$ ]] && ((_k >= 1)) || _k=1
    FZX_OPTS+=("--accept-nth=$_k..-2")
  fi
  return 0
}

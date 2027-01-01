#!/usr/bin/env bash

# shellcheck disable=SC2034  # FZX, LOG and the helpers below are used by the .bats files
FZX_REPO="$(readlink -f "$BATS_TEST_DIRNAME/..")"
# run's flags (--separate-stderr, -N, !) need bats 1.5; said once here, every file loads this
bats_require_minimum_version 1.5.0
FZX="$FZX_REPO/bin/fzx"

# Shells the tests start and type into (capture.bats' `bash --norc` panes, the zsh tests) must not record into
# the user's history. Their runner's environment can still export HISTFILE=~/.zsh_history (a shell from before
# ~/.shell 0.174.3, and anything started from it). Empty, bash and zsh save nothing; SHELL_HISTORY=off keeps a
# zsh that loads ~/.shell's history setup, which sets HISTFILE itself, out of HISTFILE and histdb.
export HISTFILE='' SHELL_HISTORY=off

# time_limit <var> <n> <max>: a test's time limit, <n> on a quiet machine and longer by its load per CPU (over 1), never
# past <max>, which stays under what the fault it guards against would take. Any unit; $FZX_TEST_LOAD: the load
# (test/helper.bats)
time_limit() {
  local _load="${FZX_TEST_LOAD:-}" _cpus _n
  [[ -n "$_load" ]] || read -r _load _ < /proc/loadavg 2> /dev/null || _load=0
  _cpus="$(nproc 2> /dev/null || echo 1)"
  _n=$(($2 * ${_load%.*} / _cpus))
  ((_n >= $2)) || _n="$2"
  ((_n <= $3)) || _n="$3"
  printf -v "$1" '%s' "$_n"
}

# isolate every test from the user's runtime, state and config directories
setup_fzx() {
  unset FZX_ROOT FZX_SESSION FZX_SESSION_DIR FZX_LOG_FILE FZX_KEEP FZX_STATS FZX_STATS_FILE FZX_HISTORY TMUX ZELLIJ FZF_TMUX FZF_TMUX_OPTS
  # the user's fzf defaults (a --border in fzfrc makes views borderless, the prompt a column in): a test that
  # wants some sets them itself
  unset FZF_DEFAULT_OPTS FZF_DEFAULT_OPTS_FILE FZX_BORDERLESS
  export FZX_RUNTIME_DIR="$BATS_TEST_TMPDIR/run"
  export FZX_STATE_DIR="$BATS_TEST_TMPDIR/state"
  export FZX_CONFIG_DIR="$BATS_TEST_TMPDIR/config"
  export FZX_CACHE_DIR="$BATS_TEST_TMPDIR/cache"
  export FZX_MODULE_PATH="$BATS_TEST_DIRNAME/fixtures/modules:$FZX_REPO/modules"
  export FZX_LOG_LEVEL=debug
  # prettypath may or may not be installed; test/pretty.bats turns it on with a stub
  export FZX_PRETTY=0
  # the sorted column as a plain underline (\e[4m), which the module tests match; test/lib.bats covers the
  # decorations
  export FZX_SORTED_STYLE=underline FZX_SORTED_UNDERLINE_COLOR=""
  # sort marking in the rows only, header cells in fzf's header color, bold without an underline (the header
  # row's tests turn it on; test/lib.bats covers the defaults), whatever the environment has
  export FZX_SORTED_SHOW=rows FZX_HEADER_COLUMN_COLOR="" FZX_SORTED_HEADER_STYLE=bold
  # no history copy in front of the leaving keys, so bindings read as the module made them (test/snapshot.bats
  # turns it on)
  export FZX_SNAPSHOTS=0
  # the border title in fzf's label color, so tests read it as text (test/lib.bats covers the colors)
  export FZX_TITLE_COLOR="" FZX_TITLE_CURRENT_COLOR=""
  # rows as the sources write them (test/freeze.bats turns the split on)
  export FZX_FREEZE_LEFT=0
  unset FZX_SORT_HEADER FZX_SORT_DESC FZX_SORTED_HEADER_COLOR FZX_SORTED_ARROWS
  # the menu's applicability checks and summaries get room on a loaded machine (the parallel suite): at the defaults
  # (2s, 3s) a fixture module's check could miss them and drop out of the list; the tests of the timeouts set theirs
  export FZX_APPLICABLE_TIMEOUT=20 FZX_SUMMARY_TIMEOUT=20
  export COUNTER_FILE="$BATS_TEST_TMPDIR/counter"
  # the keys page reads no tmux, i3 or terminal config of the host (test/keys_outside.bats sets its own)
  export FZX_KEYS_OUTSIDE=""
  # colors:term neither asks the terminal the tests run in nor reads its config (test/colors_term.bats has its own)
  export FZX_COLORS_TERM_ASK=0 FZX_COLORS_TERM_CONFIG=none:
  # go opens files in a running nvim; a test asks for it (test/go.bats), never the nvim it runs beside
  export FZX_GO_NVIM=off
  # a test that sets EDITOR means it
  unset NVIM VISUAL
  LOG="$FZX_STATE_DIR/fzx.log"
  # renderers that start Neovim or draw by the user's own config (lib/render.sh) fail, so previews go to
  # bat or cat whatever is installed; a test's own stubs, put on PATH later, come first
  local t
  mkdir -p "$BATS_TEST_TMPDIR/norender"
  for t in nvcat nvcat-dispatch; do
    printf '#!/bin/sh\nexit 1\n' > "$BATS_TEST_TMPDIR/norender/$t"
    chmod +x "$BATS_TEST_TMPDIR/norender/$t"
  done
  # the clipboard tools write to $BATS_TEST_TMPDIR/clipboard: a copy in a test never reaches the desktop's
  # clipboard, and no xclip stays behind serving it (it held bats' output open until something else took the
  # clipboard)
  for t in wl-copy xclip xsel pbcopy; do
    printf '#!/bin/sh\ncat > "%s/clipboard"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/norender/$t"
    chmod +x "$BATS_TEST_TMPDIR/norender/$t"
  done
  export PATH="$BATS_TEST_TMPDIR/norender:$PATH"
}

# source the libraries into the test shell
load_libs() {
  # shellcheck source=../lib/core.sh
  source "$FZX_REPO/lib/core.sh"
  fzx::require "$@"
}

# path_without NAME...: $PATH as a machine without the NAMEd commands would have it: each directory holding one of
# them is replaced by a copy of its entries (symlinks, under $BATS_TEST_TMPDIR/path-without) less those names, the
# rest of PATH kept as is. For a test of what happens without a tool the host has installed.
path_without() {
  local dir name copy out="" n=0 hit
  local IFS=:
  for dir in $PATH; do
    hit=0
    for name; do [[ -e "$dir/$name" ]] && hit=1; done
    if ((hit)); then
      copy="$BATS_TEST_TMPDIR/path-without/$((n++))"
      mkdir -p "$copy"
      ln -s "$dir"/* "$copy"/ 2> /dev/null || :
      for name; do rm -f -- "$copy/$name"; done
      dir="$copy"
    fi
    out+="${out:+:}$dir"
  done
  printf '%s' "$out"
}

# stub fzf: records its args (NUL-separated), the session and mode it ran in and a listing of the
# session dir. Evaluates $STUB_FZF_RUN (to act like a callback), prints $STUB_FZF_OUT, exits $STUB_FZF_RC.
stub_fzf() {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/fzf" << 'STUB'
#!/usr/bin/env bash
printf '%s\0' "$@" > "$BATS_TEST_TMPDIR/fzf.args"
printf '%s' "${FZX_SESSION:-}" > "$BATS_TEST_TMPDIR/fzf.session"
printf '%s' "${FZX_MODE:-}" > "$BATS_TEST_TMPDIR/fzf.mode"
[[ -n "${FZX_SESSION_DIR:-}" ]] && ls "$FZX_SESSION_DIR" > "$BATS_TEST_TMPDIR/fzf.sessiondir"
[[ -n "${STUB_FZF_RUN:-}" ]] && eval "$STUB_FZF_RUN"
[[ -n "${STUB_FZF_OUT:-}" ]] && printf '%s\n' "$STUB_FZF_OUT"
exit "${STUB_FZF_RC:-0}"
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/fzf"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

# args the stub fzf received, into the FZF_ARGS array
read_fzf_args() {
  mapfile -d '' -t FZF_ARGS < "$BATS_TEST_TMPDIR/fzf.args"
}

# value following the first `--bind` whose value starts with "<key>:"
fzf_bind() {
  local i
  read_fzf_args
  for ((i = 0; i < ${#FZF_ARGS[@]} - 1; i++)); do
    if [[ "${FZF_ARGS[i]}" == --bind && "${FZF_ARGS[i + 1]}" == "$1:"* ]]; then
      printf '%s\n' "${FZF_ARGS[i + 1]}"
      return 0
    fi
  done
  return 1
}

# every value following a `--bind` that starts with "<key>:", one per line, in order
fzf_binds() {
  local i
  read_fzf_args
  for ((i = 0; i < ${#FZF_ARGS[@]} - 1; i++)); do
    [[ "${FZF_ARGS[i]}" == --bind && "${FZF_ARGS[i + 1]}" == "$1:"* ]] && printf '%s\n' "${FZF_ARGS[i + 1]}"
  done
  return 0
}

# value following a flag given as a separate arg (e.g. --preview)
fzf_flag() {
  local i
  read_fzf_args
  for ((i = 0; i < ${#FZF_ARGS[@]} - 1; i++)); do
    if [[ "${FZF_ARGS[i]}" == "$1" ]]; then
      printf '%s\n' "${FZF_ARGS[i + 1]}"
      return 0
    fi
  done
  return 1
}

session_dirs() {
  find "$FZX_RUNTIME_DIR/sessions" -mindepth 1 -maxdepth 1 -type d 2> /dev/null
}

# header_aligned <fields> <header row> <label> <row> <text>: past the first <fields> tab-separated fields,
# <text> starts in the row at the column <label> starts at in the header (colors stripped); says where not
header_aligned() {
  local n="$1" h r i
  # shellcheck disable=SC2001  # the same expression the tests strip colors with
  h="$(sed 's/\x1b\[[0-9;:]*m//g' <<< "$2")" r="$(sed 's/\x1b\[[0-9;:]*m//g' <<< "$4")"
  for ((i = 0; i < n; i++)); do h="${h#*$'\t'}" r="${r#*$'\t'}"; done
  [[ "$h" == *"$3"* && "$r" == *"$5"* ]] || { printf 'no %s in %s, or no %s in %s\n' "$3" "$h" "$5" "$r"; return 1; }
  h="${h%%"$3"*}" r="${r%%"$5"*}"
  ((${#h} == ${#r})) || { printf 'header %s at %s, row %s at %s\n' "$3" "${#h}" "$5" "${#r}"; return 1; }
}

# wait_pane <pane> <text>: until the tmux pane shows the text (a glob's literal part), at most 5s; then the
# assertion that follows sees it, or fails on what is there
wait_pane() {
  local i
  for ((i = 0; i < 100; i++)); do
    [[ "$(tmux capture-pane -p -t "$1")" == *"$2"* ]] && return 0
    sleep 0.05
  done
  return 0
}

# kill_left_behind: end what a test started and left running, known by the test's FZX_CACHE_DIR in its environment.
# SIGKILL: a child stuck before its exec blocks every other signal, so a `timeout` around it does not reach it
kill_left_behind() {
  local f pid
  while IFS= read -r f; do
    pid="${f#/proc/}" pid="${pid%/environ}"
    [[ "$pid" == "$$" || "$pid" == "$BASHPID" ]] || kill -KILL "$pid" 2> /dev/null || :
  done < <(grep -lzxF -- "FZX_CACHE_DIR=$FZX_CACHE_DIR" /proc/[0-9]*/environ 2> /dev/null)
}

# cell_of <row> <text>: the screen column the text starts at in a row's display (after its last tab; without colors),
# wide characters counted two, by awk's cells() (lib/core.sh)
cell_of() {
  (source "$FZX_REPO/lib/core.sh"
    printf '%s\n' "$1" | sed 's/\x1b\[[0-9;:]*m//g' |
      _T="$2" LC_ALL=C.UTF-8 awk "$FZX_AWK_CELLS"'{ i = index($0, ENVIRON["_T"]); s = substr($0, 1, i - 1); sub(/.*\t/, "", s); print (i ? cells(s) : -1) }')
}

# untraced: in a subshell ($(untraced; ...)), no bats trace of each command (a DEBUG trap functions inherit): code called in
# the test itself, not through a script, takes many times as long with it. A failure is still one, without its inner line
untraced() {
  set +T
  trap - DEBUG
}

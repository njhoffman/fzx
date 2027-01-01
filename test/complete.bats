#!/usr/bin/env bats
# shell completion: `fzx completion zsh` and the lists `fzx _complete` gives it

load test_helper

setup() {
  setup_fzx
}

@test "_complete targets: every module with its description, then its modes; hidden modes left out" {
  run "$FZX" _complete targets
  [ "$status" -eq 0 ]
  [[ "$output" == *$'\n'"files"$'\t'"find files and directories, or grep their contents"$'\n'* ]]
  [[ "$output" == *$'\n'"files:grep"$'\t'"search file contents as you type"$'\n'* ]]
  [[ "$output" == *$'\n'"github:mine"$'\t'* ]]
  # hidden: reached from another screen only
  [[ "$output" != *"git:commit"* && "$output" != *"github:tree"* ]]
  # fixture modules on FZX_MODULE_PATH count too; the first on the path wins
  [[ "$output" == *$'\n'"counter"$'\t'* ]]
  [ "$(printf '%s\n' "$output" | grep -c "^ps"$'\t')" -eq 1 ]
}

@test "_complete modules and sessions; an unknown list fails" {
  run "$FZX" _complete modules
  [[ " ${lines[*]} " == *" github "* && " ${lines[*]} " == *" ps "* ]]
  load_libs log session
  fzx::session_create ps "$FZX_REPO/modules/ps"
  run "$FZX" _complete sessions
  [ "$output" = "$FZX_SESSION"$'\t'ps ]
  run "$FZX" _complete bogus
  [ "$status" -eq 2 ]
}

@test "completion zsh: a #compdef function zsh parses; other shells are refused" {
  run "$FZX" completion zsh
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "#compdef fzx" ]
  command -v zsh > /dev/null || skip "zsh not installed"
  "$FZX" completion zsh > "$BATS_TEST_TMPDIR/_fzx"
  zsh -n "$BATS_TEST_TMPDIR/_fzx"
  run "$FZX" completion fish
  [ "$status" -eq 2 ]
  [[ "$output" == *"zsh or bash"* ]]
}

@test "completion zsh: in a real shell, tab lists commands, module:mode targets, options and --to panes" {
  command -v zsh > /dev/null || skip "zsh not installed"
  mkdir -p "$BATS_TEST_TMPDIR/fpath"
  "$FZX" completion zsh > "$BATS_TEST_TMPDIR/fpath/_fzx"
  # an interactive zsh in a pseudo-terminal: type the line and a tab, read what it lists (six lines, each
  # up to 20s on a loaded machine: the whole run gets 150s)
  cat > "$BATS_TEST_TMPDIR/drive.zsh" << 'EOF'
zmodload zsh/zpty
# complete_line <line> <text>: type the line and a tab, read until the listing shows the text (at most 20s:
# a loaded machine starts zsh and runs compinit slowly)
complete_line() {
  local out="" chunk i
  zpty -b z zsh -f -i
  zpty -w z "PS1='> '; fpath=($FPATH_DIR \$fpath); autoload -Uz compinit; compinit -u -D; path=($BIN_DIR \$path); unsetopt beep; LISTMAX=10000; print READY"
  # the prompt after compinit before typing (a loaded machine takes its time: at most 60s)
  for i in {1..300}; do
    while zpty -r -t z chunk 2> /dev/null; do out+="$chunk"; done
    # (READY twice: the command line's echo, then its output; the prompt after it)
    [[ "$out" == *READY*READY* && "${out##*READY}" == *'> '* ]] && break
    sleep 0.2
  done
  out=""
  zpty -w -n z "$1"$'\t'
  for i in {1..100}; do
    while zpty -r -t z chunk 2> /dev/null; do out+="$chunk"; done
    [[ "$out" == *"$2"* ]] && break
    sleep 0.2
  done
  # the rest of the listing: the shell reads the next command once it has drawn all of it, so all that comes before that
  # command's output (at most 20s)
  zpty -w -n z $'\C-u'"print DO''NE"$'\n'
  for i in {1..100}; do
    while zpty -r -t z chunk 2> /dev/null; do out+="$chunk"; done
    [[ "$out" == *DONE* ]] && break
    sleep 0.2
  done
  zpty -d z
  print -r -- "$out" | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[a-zA-Z]//g'
}
print "== commands"; complete_line 'fzx ' 'completion'
print "== targets"; complete_line 'fzx -m files:' 'files:grep'
print "== options"; complete_line 'fzx stats --' '--since'
print "== flags"; complete_line 'fzx --' '--submit'
print "== panes"; complete_line 'fzx --to ' 'right'
print "== resume"; complete_line 'fzx --resume -' '--mode'
print "== debug"; complete_line 'fzx debug ' 'attach'
print "== split"; complete_line 'fzx --split=' 'right'
EOF
  FPATH_DIR="$BATS_TEST_TMPDIR/fpath" BIN_DIR="$FZX_REPO/bin" run timeout 400 zsh -f "$BATS_TEST_TMPDIR/drive.zsh"
  local commands targets options
  commands="${output#*== commands}" commands="${commands%%== targets*}"
  targets="${output#*== targets}" targets="${targets%%== options*}"
  options="${output#*== options}" options="${options%%== flags*}"
  local flags panes
  flags="${output#*== flags}" flags="${flags%%== panes*}" panes="${output#*== panes}" panes="${panes%%== resume*}"
  local resume="${output#*== resume}" debug split
  resume="${resume%%== debug*}" debug="${output#*== debug}" debug="${debug%%== split*}" split="${output#*== split}"
  # (the commands' descriptions are their help's line 1)
  [[ "$commands" == *"completion "*"-- Print a shell completion script"* && "$commands" == *"preview-item "*"-- Show the module's preview of a completion"* && "$commands" == *"stats "*"-- Show how each module is used"* ]]
  [[ "$targets" == *"files:grep"*"-- search file contents as you type"* && "$targets" == *"files:dirs"* ]]
  [[ "$options" == *"--since"*"-- Only what ran since"* && "$options" == *"--module"* ]]
  # fzx's own flags; --to offers the directions (and, inside tmux, the window's panes)
  [[ "$flags" == *"--loop"*"-- A picker that stays open"* && "$flags" == *"--to"* && "$flags" == *"--submit"* ]]
  [[ "$panes" == *"left"*"-- the pane to the left"* && "$panes" == *"right"* ]]
  # --resume -m :MODE: -m stays on offer after --resume
  [[ "$resume" == *"--mode"* ]]
  # a command's own commands; a switch's literal values with their topic's summary
  [[ "$debug" == *"tail"*"-- Follow the log"* && "$debug" == *"send"* ]]
  [[ "$split" == *"left"*"-- The pane to the left of this one"* ]]
}

@test "completion zsh: a command's operands complete (module[:mode], modules, sessions), without _arguments errors" {
  command -v zsh > /dev/null || skip "zsh not installed"
  mkdir -p "$BATS_TEST_TMPDIR/fpath"
  "$FZX" completion zsh > "$BATS_TEST_TMPDIR/fpath/_fzx"
  load_libs log session
  fzx::session_create ps "$FZX_REPO/modules/ps"
  cat > "$BATS_TEST_TMPDIR/drive.zsh" << 'EOF'
zmodload zsh/zpty
complete_line() {
  local out="" chunk i
  zpty -b z zsh -f -i
  zpty -w z "PS1='> '; fpath=($FPATH_DIR \$fpath); autoload -Uz compinit; compinit -u -D; path=($BIN_DIR \$path); unsetopt beep; LISTMAX=10000; print READY"
  # the prompt after compinit before typing (a loaded machine takes its time: at most 60s)
  for i in {1..300}; do
    while zpty -r -t z chunk 2> /dev/null; do out+="$chunk"; done
    # (READY twice: the command line's echo, then its output; the prompt after it)
    [[ "$out" == *READY*READY* && "${out##*READY}" == *'> '* ]] && break
    sleep 0.2
  done
  out=""
  zpty -w -n z "$1"$'\t'
  for i in {1..100}; do
    while zpty -r -t z chunk 2> /dev/null; do out+="$chunk"; done
    [[ "$out" == *"$2"* || "$out" == *"command not found"* ]] && break
    sleep 0.2
  done
  # the rest of the listing: the shell reads the next command once it has drawn all of it, so all that comes before that
  # command's output (at most 20s)
  zpty -w -n z $'\C-u'"print DO''NE"$'\n'
  for i in {1..100}; do
    while zpty -r -t z chunk 2> /dev/null; do out+="$chunk"; done
    [[ "$out" == *DONE* ]] && break
    sleep 0.2
  done
  zpty -d z
  print -r -- "$out" | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[a-zA-Z]//g'
}
print "== rows"; complete_line 'fzx rows files:' 'files:grep'
print "== config"; complete_line 'fzx config -m ' 'github'
print "== tail"; complete_line 'fzx debug tail ' "$SID"
print "== helpdebug"; complete_line 'fzx help debug ' 'attach'
EOF
  SID="$FZX_SESSION" FPATH_DIR="$BATS_TEST_TMPDIR/fpath" BIN_DIR="$FZX_REPO/bin" run timeout 240 zsh -f "$BATS_TEST_TMPDIR/drive.zsh"
  local rows config tail
  rows="${output#*== rows}" rows="${rows%%== config*}"
  config="${output#*== config}" config="${config%%== tail*}"
  tail="${output#*== tail}" tail="${tail%%== helpdebug*}"
  [[ "${output#*== helpdebug}" == *attach* && "${output#*== helpdebug}" != *"github"* ]]
  [[ "$output" != *"command not found"* && "$output" != *"_arguments:"* ]]
  [[ "$rows" == *"files:grep"*"-- search file contents as you type"* ]]
  [[ "$config" == *"github"* && "$config" == *"ps"* ]]
  [[ "$tail" == *"$FZX_SESSION"* ]]
}

@test "completion zsh: every switch and command the help lists is completed, commands apart from switches" {
  local help comp opt cmd missing=()
  help="$(NO_COLOR=1 "$FZX" --help)"
  comp="$("$FZX" completion zsh)"
  while read -r opt; do
    [[ "$comp" == *"$opt["* || "$comp" == *"$opt=["* || "$comp" == *"$opt=-["* ]] || missing+=("$opt")
  done < <(sed -n '/^Switches:/,/^$/p' <<< "$help" | grep -oE -- '(^|  |, )-[-a-zA-Z]+' | grep -oE -- '-[-a-zA-Z]+' | sort -u)
  while read -r cmd; do
    [[ "$comp" == *"'$cmd:"* ]] || missing+=("$cmd")
  done < <(sed -n '/^Commands:/,/^$/p' <<< "$help" | awk 'NR > 1 && NF { print $1 }')
  [ "${#missing[@]}" -eq 0 ] || { printf 'not completed: %s\n' "${missing[@]}"; return 1; }
  # commands are described under their own tag, switches by _arguments
  [[ "$comp" == *"_describe -t commands 'fzx command' commands"* ]]
}

@test "_complete targets: kept, until a module changes" {
  export FZX_MODULE_PATH="$FZX_CONFIG_DIR/modules:$FZX_MODULE_PATH"
  "$FZX" _complete targets > "$BATS_TEST_TMPDIR/one"
  [ -s "$FZX_CACHE_DIR/complete-targets" ]
  printf 'marker\tkept\n' >> "$FZX_CACHE_DIR/complete-targets"
  run "$FZX" _complete targets
  [[ "$output" == *$'marker\tkept' ]]
  [[ "${lines[0]}" == "$(head -1 "$BATS_TEST_TMPDIR/one")" ]]
  mkdir -p "$FZX_CONFIG_DIR/modules/added"
  printf '#!/usr/bin/env bash\n# added: a new one.\n' > "$FZX_CONFIG_DIR/modules/added/module.sh"
  touch -d '+1 second' "$FZX_CONFIG_DIR/modules"
  run "$FZX" _complete targets
  [[ "$output" != *marker* ]]
  # another path, another list
  FZX_MODULE_PATH="$FZX_REPO/modules" run "$FZX" _complete targets
  [[ "$output" != *$'\n'counter$'\t'* ]]
}

@test "_complete targets: the user's components.tsv overrides apply (a mode added, one turned off), not in the man page's list" {
  mkdir -p "$FZX_CONFIG_DIR/modules/ps"
  printf 'mode  mine  -  my own mode  -\nmode  tree  =  =  off\n' > "$FZX_CONFIG_DIR/modules/ps/components.tsv"
  run "$FZX" _complete targets
  [[ "$output" == *$'\nps:mine\tmy own mode\n'* ]]
  [[ "$output" != *$'\nps:tree\t'* ]]
  # the cache goes stale when an override changes
  printf 'mode  other  -  another  -\n' > "$FZX_CONFIG_DIR/modules/ps/components.tsv"
  touch -d '+2 seconds' "$FZX_CONFIG_DIR/modules/ps/components.tsv"
  run "$FZX" _complete targets
  [[ "$output" == *$'\nps:other\t'* && "$output" == *$'\nps:tree\t'* && "$output" != *ps:mine* ]] || false
  FZX_COMPONENTS_ALL=1 run "$FZX" _complete targets
  [[ "$output" != *ps:other* ]]
}

@test "every module's description fits where it is listed: no longer than 70 characters, never cut" {
  local f d long=()
  for f in "$FZX_REPO"/modules/*/module.sh; do
    d="$(sed -n '2{s/^# *[A-Za-z0-9_-]*: *//; s/[.(`].*//; s/[ ,;:]*$//; p; q}' "$f")"
    [ -n "$d" ]
    ((${#d} <= 70)) || long+=("$f: ${#d}")
  done
  [ "${#long[@]}" -eq 0 ] || { printf '%s\n' "${long[@]}"; return 1; }
}

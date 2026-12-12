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
  run "$FZX" completion bash
  [ "$status" -eq 2 ]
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
  zpty -w z "PS1='> '; fpath=($FPATH_DIR \$fpath); autoload -Uz compinit; compinit -u -D; path=($BIN_DIR \$path); unsetopt beep; LISTMAX=0"
  zpty -w -n z "$1"$'\t'
  for i in {1..100}; do
    while zpty -r -t z chunk 2> /dev/null; do out+="$chunk"; done
    [[ "$out" == *"$2"* ]] && break
    sleep 0.2
  done
  # the rest of the listing
  sleep 0.5
  while zpty -r -t z chunk 2> /dev/null; do out+="$chunk"; done
  zpty -d z
  print -r -- "$out" | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[a-zA-Z]//g'
}
print "== commands"; complete_line 'fzx ' 'completion'
print "== targets"; complete_line 'fzx -m files:' 'files:grep'
print "== options"; complete_line 'fzx stats --' '--since'
print "== flags"; complete_line 'fzx --' '--submit'
print "== panes"; complete_line 'fzx --to ' 'right'
print "== resume"; complete_line 'fzx --resume -' '--mode'
EOF
  FPATH_DIR="$BATS_TEST_TMPDIR/fpath" BIN_DIR="$FZX_REPO/bin" run timeout 150 zsh -f "$BATS_TEST_TMPDIR/drive.zsh"
  local commands targets options
  commands="${output#*== commands}" commands="${commands%%== targets*}"
  targets="${output#*== targets}" targets="${targets%%== options*}"
  options="${output#*== options}" options="${options%%== flags*}"
  local flags panes
  flags="${output#*== flags}" flags="${flags%%== panes*}" panes="${output#*== panes}" panes="${panes%%== resume*}"
  local resume="${output#*== resume}"
  [[ "$commands" == *"completion "*"-- print a shell completion script"* && "$commands" == *"preview-item "*"-- the preview of a completion"* && "$commands" == *"stats "*"-- runs, callbacks"* ]]
  [[ "$targets" == *"files:grep"*"-- search file contents as you type"* && "$targets" == *"files:dirs"* ]]
  [[ "$options" == *"--since"*"-- only what ran since"* && "$options" == *"--module"* ]]
  # fzx's own flags; --to offers the directions (and, inside tmux, the window's panes)
  [[ "$flags" == *"--loop"*"-- keep the list open"* && "$flags" == *"--to"* && "$flags" == *"--submit"* ]]
  [[ "$panes" == *"left"*"-- the pane to the left"* && "$panes" == *"right"* ]]
  # --resume -m :MODE: -m stays on offer after --resume
  [[ "$resume" == *"--mode"* ]]
}

@test "completion zsh: every option and command the help lists is completed" {
  local help comp opt cmd missing=()
  help="$(COLUMNS=0 "$FZX" --help)"
  comp="$("$FZX" completion zsh)"
  # options: the long names in the help's Options section
  while read -r opt; do
    [[ "$comp" == *"$opt"* ]] || missing+=("$opt")
  done < <(sed -n '/^Options/,$p' <<< "$help" | grep -oE -- '--[a-z][a-z-]*' | sort -u)
  # commands: the word after "fzx " in the help's Commands section
  while read -r cmd; do
    [[ "$comp" == *"'$cmd:"* ]] || missing+=("$cmd")
  done < <(sed -n '/^Commands/,/^Options/p' <<< "$help" | awk '$1 == "fzx" { print $2 }' | sort -u)
  [ "${#missing[@]}" -eq 0 ] || { printf 'not completed: %s\n' "${missing[@]}"; return 1; }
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

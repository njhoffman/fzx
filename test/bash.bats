#!/usr/bin/env bats
# shell/fzx.bash: widgets, cd macros, **<TAB> and g in a real interactive bash (a private tmux server, a stub
# fzx), and the completion mapping (shell/complete-target.sh) the same in bash, zsh and `fzx _complete target`

load test_helper

BASH_INT="$(readlink -f "$BATS_TEST_DIRNAME/../shell/fzx.bash")"
TARGET="$(readlink -f "$BATS_TEST_DIRNAME/../shell/complete-target.sh")"

setup() {
  setup_fzx
}

teardown() {
  [[ -n "${TEST_TMUX_SOCKET:-}" ]] && tmux kill-server 2> /dev/null || :
}

# the mapping's cases: "command words...|target"
MAPPING=(
  "kill|ps:user"
  "ssh|ssh:hosts"
  "systemctl status|systemd:system"
  "systemctl --user status|systemd:user"
  "docker logs|docker:containers"
  "docker image rm|docker:images"
  "docker image ls|"
  "docker volume rm|docker:volumes"
  "git add|git:status"
  "git checkout|git:branches"
  "git push|git:remotes"
  "git push -u origin|git:branches"
  "git commit|"
  "git commit --fixup|git:log"
  "git commit -a -C|git:log"
  "git stash pop|git:stash"
  "git worktree remove|git:worktrees"
  "git clone|"
  "ls|"
)

@test "complete-target: the same targets in bash, in zsh (hostile options set) and from fzx _complete target" {
  local c line words want got_b got_z got_f
  for c in "${MAPPING[@]}"; do
    line="${c%|*}" want="${c#*|}"
    read -ra words <<< "$line"
    got_b="$(bash --norc -c 'source "$1"; shift; fzx-complete-target "$@"' _ "$TARGET" "${words[@]}")" || :
    got_f="$("$FZX" _complete target "${words[@]}")" || :
    if command -v zsh > /dev/null; then
      got_z="$(zsh -f -c 'setopt ksh_arrays sh_word_split no_glob; source "$1"; shift; fzx-complete-target "$@"' _ "$TARGET" "${words[@]}")" || :
    else
      got_z="$want"
    fi
    [[ "$got_b|$got_z|$got_f" == "$want|$want|$want" ]] || {
      echo "$line: bash [$got_b] zsh [$got_z] fzx [$got_f], want [$want]"
      return 1
    }
  done
}

@test "complete-target: no target exits 1; fzx _complete target without a command is a usage error" {
  run bash --norc -c 'source "$1"; fzx-complete-target ls' _ "$TARGET"
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  run --separate-stderr "$FZX" _complete target
  [ "$status" -eq 2 ]
  [[ "$stderr" == usage:* ]]
}

@test "fzx.bash: sourcing it runs no process and binds the widgets; a non-interactive shell skips it" {
  command -v fzf > /dev/null && fzf --bash > /dev/null 2>&1 || skip "fzf without --bash"
  run bash --norc -c 'source "$1"; echo "loaded:$(declare -F fzx-bash-insert)"' _ "$BASH_INT"
  [ "$output" = "loaded:" ]
  # with no PATH (fzf loaded before) nothing could be run, and sourcing still succeeds and binds
  run env -i HOME="$HOME" PATH="$PATH" TERM=dumb INPUTRC=/dev/null bash --norc -i -c \
    'eval "$(fzf --bash)"; PATH=/nonexistent; source "$1" && bind -X && complete -p git' _ "$BASH_INT"
  # bash before 5.3 prints a colon after the key ("\ef": "fzx-files-widget")
  output="${output//'": "'/'" "'}"
  [[ "$output" == *'"\ef" "fzx-files-widget"'* ]]
  [[ "$output" == *'"\C-r" "fzx-history-widget"'* ]]
  [[ "$output" == *"complete -o bashdefault -o default -F _fzf_complete_fzx git"* ]]
  [[ "$output" != *"command not found"* ]]
}

@test "fzx.bash: FZX_BASH_NO_BIND, an emptied key, FZX_BASH_NO_COMPLETE and FZX_BASH_NO_JUMP" {
  command -v fzf > /dev/null && fzf --bash > /dev/null 2>&1 || skip "fzf without --bash"
  run env -i HOME="$HOME" PATH="$PATH" TERM=dumb INPUTRC=/dev/null bash --norc -i -c \
    'eval "$(fzf --bash)"; declare -A FZX_BASH_KEYS=([git]=); source "$1"; bind -X; complete -p git; type -t g' _ "$BASH_INT"
  [[ "$output" == *fzx-files-widget* && "$output" != *fzx-git-widget* && "$output" == *_fzf_complete_fzx* ]]
  [[ "$output" == *$'\nfunction'* ]]
  run env -i HOME="$HOME" PATH="$PATH" TERM=dumb INPUTRC=/dev/null bash --norc -i -c \
    'eval "$(fzf --bash)"; FZX_BASH_NO_BIND=1 FZX_BASH_NO_COMPLETE=1 FZX_BASH_NO_JUMP=1; source "$1"; bind -X; complete -p git; type -t g' _ "$BASH_INT"
  [[ "$output" != *fzx-* && "$output" != *_fzf_complete_fzx* ]]
}

@test "fzx.bash: fzf's completion loaded after it is picked up at the next prompt" {
  command -v fzf > /dev/null && fzf --bash > /dev/null 2>&1 || skip "fzf without --bash"
  run env -i HOME="$HOME" PATH="$PATH" TERM=dumb INPUTRC=/dev/null bash --norc -i -c \
    'source "$1"; echo "pc:$PROMPT_COMMAND"; eval "$(fzf --bash)"; _fzx_bash_complete_retry; echo "pc:$PROMPT_COMMAND"; complete -p kill' _ "$BASH_INT"
  [[ "$output" == *"pc:_fzx_bash_complete_retry;"* ]]
  [[ "$output" == *$'\npc:\n'* ]]
  [[ "$output" == *"-F _fzf_complete_fzx kill"* ]]
}

@test "fzx.bash live: alt-f inserts quoted relative paths, alt-d cds and puts the line back, **<TAB> opens the mapped module, g jumps" {
  command -v tmux > /dev/null || skip "tmux not installed"
  command -v fzf > /dev/null && fzf --bash > /dev/null 2>&1 || skip "fzf without --bash"
  local D="$BATS_TEST_TMPDIR"
  mkdir -p "$D/work" "$D/target dir" "$D/bin"
  # the stub fzx: what each call asked, and an answer
  cat > "$D/fzx-stub" << STUB
#!/usr/bin/env bash
printf '%s|%s\n' "\$FZX_PRINT" "\$*" >> "$D/calls"
case "\$*" in
  "-m files") printf '%s\n' "\$PWD/a b.txt" ;;
  "-m files:dirs") printf '%s\n' "$D/target dir" ;;
  "-m ps:user --query=") echo 4321 ;;
  "-m git:branches --query=ma") echo main ;;
  "jump -- far") printf '%s\n' "$D/target dir" ;;
esac
STUB
  chmod +x "$D/fzx-stub"
  cat > "$D/rc" << RC
PS1='\$ '
set -o emacs
eval "\$(fzf --bash)"
FZX_BASH_BIN='$D/fzx-stub'
source '$BASH_INT'
cd '$D/work'
RC
  export TEST_TMUX_BIN="$(command -v tmux)" TEST_TMUX_SOCKET="$D/tmux.sock"
  cat > "$D/bin/tmux" << 'STUB'
#!/usr/bin/env bash
exec "$TEST_TMUX_BIN" -S "$TEST_TMUX_SOCKET" "$@"
STUB
  chmod +x "$D/bin/tmux"
  export PATH="$D/bin:$PATH"
  tmux -f /dev/null new-session -d -s bash -x 150 -y 20 \
    "env SHELL_HISTORY=off HISTFILE= INPUTRC=/dev/null bash --noprofile --rcfile '$D/rc' -i"
  wait_pane bash.0 '$ '
  # alt-f: at the cursor, after a space, shell-quoted and relative
  tmux send-keys -t bash.0 -l 'echo x'
  tmux send-keys -t bash.0 M-f
  wait_pane bash.0 'echo x a\ b.txt'
  [[ "$(tmux capture-pane -p -t bash.0)" == *'echo x a\ b.txt'* ]]
  tmux send-keys -t bash.0 C-a C-k
  # alt-d: the line typed comes back after the cd, which ran as a command
  tmux send-keys -t bash.0 -l 'echo kept'
  tmux send-keys -t bash.0 M-d
  wait_pane bash.0 "builtin cd -- $(printf '%q' "$D/target dir")"
  tmux send-keys -t bash.0 Enter
  tmux send-keys -t bash.0 -l 'echo "at:$PWD"'
  tmux send-keys -t bash.0 Enter
  wait_pane bash.0 "at:$D/target dir"
  [[ "$(tmux capture-pane -p -J -S - -t bash.0)" == *$'\nkept\n'*"at:$D/target dir"* ]]
  # **<TAB>: kill's ps, git push's branches after the remote, with the typed prefix as the query
  tmux send-keys -t bash.0 -l 'kill **'
  tmux send-keys -t bash.0 Tab
  wait_pane bash.0 'kill 4321'
  [[ "$(tmux capture-pane -p -t bash.0)" == *'kill 4321'* ]]
  tmux send-keys -t bash.0 C-a C-k
  tmux send-keys -t bash.0 -l 'git push origin ma**'
  tmux send-keys -t bash.0 Tab
  wait_pane bash.0 'git push origin main'
  [[ "$(tmux capture-pane -p -t bash.0)" == *'git push origin main'* ]]
  tmux send-keys -t bash.0 C-a C-k
  # g: cd to the jump's answer
  tmux send-keys -t bash.0 -l "cd '$D/work'; g far; echo \"g:\$PWD\""
  tmux send-keys -t bash.0 Enter
  wait_pane bash.0 "g:$D/target dir"
  [[ "$(tmux capture-pane -p -J -S - -t bash.0)" == *"g:$D/target dir"* ]]
  # every widget and completion call a picker (FZX_PRINT=1)
  [ "$(grep -v '|jump ' "$D/calls" | cut -d'|' -f1 | sort -u)" = 1 ]
}

@test "every FZX_BASH_ setting shell/fzx.bash reads is in design.md's bash settings table" {
  local v bad=""
  for v in $(grep -oP '(?<![A-Za-z_])FZX_BASH_[A-Z_]*' "$BASH_INT" | sort -u); do
    grep -q "^| \`$v" "$FZX_REPO/docs/design.md" || bad+="$v "
  done
  [ -z "$bad" ] || { echo "not in the table: $bad"; return 1; }
}

@test "fzx-bash-format: a name under the working directory that starts with a dash gets ./" {
  cd "$BATS_TEST_TMPDIR"
  run bash --norc -c "$(sed -n '/^fzx-bash-format() {/,/^}/p' "$BASH_INT"); printf '%s\n' '$PWD/-n' '$PWD/a' | fzx-bash-format"
  [ "$output" = "./-n a" ]
}

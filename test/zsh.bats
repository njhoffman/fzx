#!/usr/bin/env bats
# shell/fzx.zsh: formatting of selections and key bindings, in a clean zsh (no user config)

load test_helper

ZSH_INT="$(readlink -f "$BATS_TEST_DIRNAME/../shell/fzx.zsh")"

setup() {
  command -v zsh > /dev/null || skip "zsh not installed"
  setup_fzx
}

# zsh -f with the integration loaded inside an interactive-like zle-less shell; widgets are defined
# with zle -N, which needs zle, so load it in an interactive shell
zsh_run() {
  zsh -f -i -c "source '$ZSH_INT'; $1" 2> /dev/null
}

@test "fzx-format: paths under PWD become relative, others stay, all shell-quoted" {
  mkdir -p "$BATS_TEST_TMPDIR/w"
  cd "$BATS_TEST_TMPDIR/w"
  run zsh_run "printf '%s\n' '$PWD/a.txt' '$PWD/my notes.md' '/etc/passwd' '$PWD' '' \"it's\" | fzx-format"
  [ "$output" = "a.txt 'my notes.md' /etc/passwd . it\\'s" ]
  # a name that starts with a dash is no switch
  run zsh_run "printf '%s\n' '$PWD/-n' '/x/-n' | fzx-format"
  [ "$output" = "./-n /x/-n" ]
}

@test "fzx-format: a symlinked working directory still gives relative paths" {
  mkdir -p "$BATS_TEST_TMPDIR/real/sub"
  ln -s "$BATS_TEST_TMPDIR/real" "$BATS_TEST_TMPDIR/link"
  cd "$BATS_TEST_TMPDIR/link"
  local real
  real="$(readlink -f "$BATS_TEST_TMPDIR/real")"
  run zsh_run "cd '$BATS_TEST_TMPDIR/link'; printf '%s\n' '$real/sub/x' '$BATS_TEST_TMPDIR/link/y' '$real' | fzx-format"
  [ "$output" = "sub/x y ." ]
}

@test "fzx-format: zstyle commands go in as they are, joined by ;, unless a word is no plain literal" {
  printf '%s\n' "zstyle ':x:*' multi 'a b' 'it'\\''s'" 'zstyle -e :x ev 1' > "$BATS_TEST_TMPDIR/l"
  run zsh_run "fzx-format < '$BATS_TEST_TMPDIR/l'"
  [ "$output" = "zstyle ':x:*' multi 'a b' 'it'\\''s'; zstyle -e :x ev 1" ]
  printf '%s\n' 'zstyle x; rm y' 'zstyle $(id) a' > "$BATS_TEST_TMPDIR/l"
  run zsh_run "fzx-format < '$BATS_TEST_TMPDIR/l'"
  [ "$output" = "'zstyle x; rm y' 'zstyle \$(id) a'" ]
}

@test "fzx-format: pids and hashes pass through" {
  run zsh_run "printf '%s\n' 123 456 | fzx-format"
  [ "$output" = "123 456" ]
}

@test "widgets are bound in vi insert, vi command and emacs maps" {
  run zsh_run 'for m in viins vicmd emacs; do bindkey -M $m "^[f"; done; for k in "^[d" "^[g" "^[p" "^[m"; do bindkey -M viins $k; done'
  [ "${lines[0]}" = '"^[f" fzx-files-widget' ]
  [ "${lines[1]}" = '"^[f" fzx-files-widget' ]
  [ "${lines[2]}" = '"^[f" fzx-files-widget' ]
  [[ "$output" == *'"^[d" fzx-dirs-widget'* && "$output" == *'"^[g" fzx-git-widget'* ]]
  [[ "$output" == *'"^[p" fzx-ps-widget'* && "$output" == *'"^[m" fzx-menu-widget'* ]]
  run zsh_run 'bindkey -M viins "^[s"'
  [ "$output" = '"^[s" fzx-shell-widget' ]
}

@test "keys can be changed or unbound before sourcing; FZX_ZSH_NO_BIND binds nothing" {
  run zsh -f -i -c "typeset -A FZX_ZSH_KEYS; FZX_ZSH_KEYS[files]='^Xf'; FZX_ZSH_KEYS[ps]=''; source '$ZSH_INT'; bindkey -M viins '^Xf'; bindkey -M viins '^[p'; bindkey -M viins '^[d'" 2> /dev/null
  [ "${lines[0]}" = '"^Xf" fzx-files-widget' ]
  [[ "${lines[1]}" != *fzx-ps-widget* ]]
  [ "${lines[2]}" = '"^[d" fzx-dirs-widget' ]
  run zsh -f -i -c "FZX_ZSH_NO_BIND=1 source '$ZSH_INT'; bindkey -M viins '^[f'; zle -l | grep -c '^fzx-'" 2> /dev/null
  [[ "${lines[0]}" != *fzx-files-widget* ]]
  # fzx-go-widget too (its key is fzx's own, for the M-o popup's go)
  [ "${lines[1]}" = 13 ]
}

@test "go: FZX_ZSH_GO_KEY runs fzx-go-widget in every map, and in tmux the pane's @fzx_zsh holds it in hex" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\necho "tmux $*" >> "%s/tmux.log"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/tmux"
  chmod +x "$BATS_TEST_TMPDIR/bin/tmux"
  run zsh_run "PATH='$BATS_TEST_TMPDIR/bin':\$PATH; for m in viins vicmd emacs; do bindkey -M \$m \$'\\e[9271~'; done"
  [ "${lines[0]}" = '"^[[9271~" fzx-go-widget' ]
  [ "${lines[2]}" = '"^[[9271~" fzx-go-widget' ]
  run zsh -f -i -c "PATH='$BATS_TEST_TMPDIR/bin':\$PATH; TMUX=x TMUX_PANE=%9; source '$ZSH_INT'; sleep 0.3" 2> /dev/null
  [ "$(cat "$BATS_TEST_TMPDIR/tmux.log")" = "tmux set-option -p -t %9 @fzx_zsh 1b 5b 39 32 37 31 7e" ]
  run zsh -f -i -c "FZX_ZSH_NO_GO=1; source '$ZSH_INT'; bindkey -M viins \$'\\e[9271~'; whence -w fzx" 2> /dev/null
  [[ "${lines[0]}" != *fzx-go-widget* ]]
  [[ "${lines[1]}" != *function* ]]
}

@test "go: fzx-go-widget sets the typed line aside and runs the pane's @fzx_go" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  {
    printf '#!/bin/sh\necho "tmux $*" >> "%s/tmux.log"\n' "$BATS_TEST_TMPDIR"
    printf '[ "$1" = show-options ] && echo "builtin cd -- /tmp && nvim +3 -- /tmp/x"\nexit 0\n'
  } > "$BATS_TEST_TMPDIR/bin/tmux"
  chmod +x "$BATS_TEST_TMPDIR/bin/tmux"
  run zsh_run "PATH='$BATS_TEST_TMPDIR/bin':\$PATH; TMUX_PANE=%9; zle() { print -r -- \"zle \$*\"; }; fzx-go-widget; print -r -- \"BUFFER=\$BUFFER\""
  [ "${lines[0]}" = "zle push-line" ]
  [ "${lines[1]}" = "zle accept-line" ]
  [ "${lines[2]}" = "BUFFER=builtin cd -- /tmp && nvim +3 -- /tmp/x" ]
  grep -q "set-option -pu -t %9 @fzx_go" "$BATS_TEST_TMPDIR/tmux.log"
}

@test "go: the fzx function cds where fzx's go leaves (FZX_GO_FILE), at a terminal only" {
  mkdir -p "$BATS_TEST_TMPDIR/bin" "$BATS_TEST_TMPDIR/there"
  printf '#!/usr/bin/env bash\n[ -n "$FZX_GO_FILE" ] && echo "%s/there" > "$FZX_GO_FILE"\necho "ran $*"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/fakefzx"
  chmod +x "$BATS_TEST_TMPDIR/bin/fakefzx"
  local pre="FZX_ZSH_BIN='$BATS_TEST_TMPDIR/bin/fakefzx'; source '$ZSH_INT'"
  run script -qec "zsh -f -i -c \"$pre; fzx -m dirs; print -r -- pwd=\\\$PWD\"" /dev/null
  [[ "$output" == *"ran -m dirs"* ]]
  [[ "$output" == *"pwd=$BATS_TEST_TMPDIR/there"* ]]
  # in a command substitution nothing is written for it: fzx prints as before
  run zsh -f -i -c "$pre; x=\$(fzx -m dirs); print -r -- \"\$x pwd=\$PWD\"" 2> /dev/null
  [ "$output" = "ran -m dirs pwd=$PWD" ]
}

@test "claude widget: unbound by default, cds into the project the claude module prints" {
  run zsh_run 'zle -l | grep -c "^fzx-claude-widget"'
  [ "$output" = 1 ]
  run zsh_run 'fzx-cd-widget-run() { print -r -- "args: $*"; }; fzx-claude-widget'
  [ "$output" = "args: -m claude" ]
}

@test "snippets widget: unbound by default, inserts the text fzx prints as it is" {
  run zsh_run 'zle -l | grep -c "^fzx-snippets-widget"'
  [ "$output" = 1 ]
  # a terminal for the widget's /dev/tty (script gives the command a pty)
  printf '%s\n' "source '$ZSH_INT'" 'zle() { :; }' 'fzx-run() { print -rn -- "ls -la | grep x"; }' \
    'LBUFFER="x "; fzx-snippets-widget; print -r -- "[$LBUFFER]"' > "$BATS_TEST_TMPDIR/w.zsh"
  run script -qec "zsh -f -i '$BATS_TEST_TMPDIR/w.zsh'" /dev/null
  [[ "$output" == *"[x ls -la | grep x]"* ]]
}

@test "menu-popup: unbound by default, bound when given a key; runs fzx --popup" {
  run zsh_run 'bindkey -M viins "^G"; zle -l | grep -c "^fzx-menu-popup-widget"'
  [[ "${lines[0]}" != *fzx-menu-popup-widget* ]]
  [ "${lines[1]}" = 1 ]
  run zsh -f -i -c "typeset -A FZX_ZSH_KEYS; FZX_ZSH_KEYS[menu-popup]='^G'; source '$ZSH_INT'; for m in viins vicmd emacs; do bindkey -M \$m '^G'; done" 2> /dev/null
  [ "${lines[0]}" = '"^G" fzx-menu-popup-widget' ]
  [ "${lines[2]}" = '"^G" fzx-menu-popup-widget' ]
  run zsh_run 'fzx-insert() { print -r -- "args: $*"; }; fzx-menu-popup-widget'
  [ "$output" = "args: --popup" ]
}

@test "fzf with no options at a terminal opens the files module; anything else is the real fzf" {
  stub_fzf
  printf '#!/usr/bin/env bash\necho "fzx $* print=${FZX_PRINT:-}"\n' > "$BATS_TEST_TMPDIR/bin/fakefzx"
  chmod +x "$BATS_TEST_TMPDIR/bin/fakefzx"
  local pre="FZX_ZSH_BIN='$BATS_TEST_TMPDIR/bin/fakefzx'; source '$ZSH_INT'"
  # a terminal on stdin (script gives the command a pty)
  run script -qec "zsh -f -i -c \"$pre; fzf\"" /dev/null
  # a picker: enter prints the paths (vim $(fzf))
  [[ "$output" == *"fzx -m files print=1"* ]]
  STUB_FZF_OUT=real run zsh -f -i -c "$pre; fzf --height 3 < /dev/null" 2> /dev/null
  [ "$output" = real ]
  STUB_FZF_OUT=real run zsh -f -i -c "$pre; echo a | fzf" 2> /dev/null
  [ "$output" = real ]
  run script -qec "zsh -f -i -c \"FZX_ZSH_NO_FZF=1; $pre; whence -w fzf\"" /dev/null
  [[ "$output" == *"fzf: command"* ]]
}

@test "** completion: each command and subcommand opens its module's mode; others have none" {
  run zsh_run 'for l in "kill -9" "ssh -v" "systemctl --user restart" "systemctl status" "docker exec -it" \
    "docker rmi" "docker image rm" "docker volume rm" "docker network connect" "docker compose up" \
    "git add" "git checkout" "git cherry-pick" "git tag -d" "git stash pop" "git worktree remove" "git clone" \
    "git push" "git push -u origin" "git commit" "git commit --fixup"; do
    print -r -- "$l: $(fzx-complete-target ${(z)l})"; done'
  [ "$output" = "kill -9: ps:user
ssh -v: ssh:hosts
systemctl --user restart: systemd:user
systemctl status: systemd:system
docker exec -it: docker:containers
docker rmi: docker:images
docker image rm: docker:images
docker volume rm: docker:volumes
docker network connect: docker:networks
docker compose up: 
git add: git:status
git checkout: git:branches
git cherry-pick: git:log
git tag -d: git:tags
git stash pop: git:stash
git worktree remove: git:worktrees
git clone: 
git push: git:remotes
git push -u origin: git:branches
git commit: 
git commit --fixup: git:log" ]
}

@test "** completion: the picks replace the trigger, shell-quoted, the prefix as the query; no mode: fzf's paths" {
  printf '%s\n' "source '$ZSH_INT'" 'zle() { :; }' \
    'fzx-run() { print -r -- "args: $*" >> '"'$BATS_TEST_TMPDIR/args'"'; print -r -- "1234"; print -r -- "my file"; }' \
    '_fzf_path_completion() { print -r -- "paths: $1 [$2]"; }' \
    'prefix=12 _fzf_complete_kill "kill -9 "; print -r -- "[$LBUFFER]"' \
    'prefix=x _fzf_complete_git "git clone "' 'prefix= _fzf_complete_git "sudo git add "' > "$BATS_TEST_TMPDIR/w.zsh"
  run script -qec "zsh -f -i '$BATS_TEST_TMPDIR/w.zsh'" /dev/null
  [[ "$output" == *"[kill -9 1234 'my file' ]"* ]]
  [[ "$output" == *'paths: x [git clone ]'* ]]
  [ "$(cat "$BATS_TEST_TMPDIR/args")" = $'args: -m ps:user --query=12\nargs: -m git:status --query=' ]
}

@test "** completion: fzx's functions replace fzf's, loaded before or after; the hook leaves once fzf is there" {
  # fzf loaded after fzx: its kill and kill_post come back until the next prompt's hook
  run zsh_run '_fzf_complete_kill() { print fzf; }; _fzf_complete_kill_post() { :; }; fzf-completion() { :; }
    fzx-complete-install; print -r -- "${functions[_fzf_complete_kill]}" ${+functions[_fzf_complete_kill_post]}
    print -r -- "${precmd_functions[(r)fzx-complete-install]:-gone}"'
  [[ "${lines[0]}" == *"fzx-complete kill"* ]]
  [ "${lines[1]}" = "0" ] || [[ "${lines[0]}" == *" 0" ]]
  [ "${lines[-1]}" = gone ]
  # without fzf yet the hook stays; FZX_ZSH_NO_COMPLETE=1 defines nothing
  run zsh_run 'print -r -- "${precmd_functions[(r)fzx-complete-install]:-gone}"'
  [ "$output" = fzx-complete-install ]
  run zsh -f -i -c "FZX_ZSH_NO_COMPLETE=1; source '$ZSH_INT'; print \${+functions[_fzf_complete_kill]}" 2> /dev/null
  [ "$output" = 0 ]
}

@test "** completion: through fzf's own widget, after sudo, env and their switches too; another command keeps fzf's paths" {
  command -v fzf > /dev/null && fzf --zsh > /dev/null 2>&1 || skip "fzf without --zsh"
  local d="$BATS_TEST_TMPDIR"
  cat > "$d/init.zsh" << INIT
source <(fzf --zsh)
source '$ZSH_INT'
fzx-run() { print -r -- "args: \$*" >> '$d/args'; print -r -- 4321; }
fzx-keys-refresh() { :; }
_fzf_path_completion() { LBUFFER="\$2PATHS"; }
dump() { print -r -- "[\$BUFFER]" >> '$d/buf'; BUFFER=; }
zle -N dump
bindkey '^X^P' dump
print READY
INIT
  cat > "$d/drive.zsh" << 'DRIVE'
zmodload zsh/zpty
d=$1 n=0
zpty -b z "HISTFILE= SHELL_HISTORY=off zsh -f -i"
zpty -w z "source $d/init.zsh"
zpty -r -m z out '*READY*' || exit 1
for l in 'sudo kill -9 **' 'sudo -u root env A=1 kill **' 'sudo cat **' 'kill **'; do
  zpty -w -n z "$l"$'\t'$'\C-x\C-p'
  (( n++ ))
  for i in {1..100}; do (( $(wc -l < $d/buf) >= n )) && break; sleep 0.05; done
done
zpty -d z
DRIVE
  : > "$d/buf"
  : > "$d/args"
  timeout 60 zsh -f "$d/drive.zsh" "$d"
  [ "$(cat "$d/buf")" = "[sudo kill -9 4321 ]
[sudo -u root env A=1 kill 4321 ]
[sudo cat PATHS]
[kill 4321 ]" ]
  [ "$(grep -c -- '-m ps:user' "$d/args")" -eq 3 ]
}

@test "** completion: a wrapper's command found past its switches and assignments" {
  run zsh_run 'for l in "sudo kill -9" "sudo -u root systemctl" "sudo -E env A=1 B=2 docker stop" "env -C /tmp ssh" \
    "nice -n 5 git add" "sudo" "sudo -i"; do print -r -- "$l: $(fzx-complete-inner "$l ")"; done'
  [ "$output" = "sudo kill -9: kill
sudo -u root systemctl: systemctl
sudo -E env A=1 B=2 docker stop: docker
env -C /tmp ssh: ssh
nice -n 5 git add: git
sudo: 
sudo -i: " ]
}

@test "** completion: fzf loaded while the first line is typed (a deferred load) still gets fzx's, on that line" {
  command -v fzf > /dev/null && fzf --zsh > /dev/null 2>&1 || skip "fzf without --zsh"
  local d="$BATS_TEST_TMPDIR"
  mkdir -p "$d/bin"
  fzf --zsh > "$d/fzf.zsh"
  # fzf's own kill completion would run fzf: a stub that picks nothing
  printf '#!/bin/sh\ncat > /dev/null\n' > "$d/bin/fzf"
  chmod +x "$d/bin/fzf"
  cat > "$d/init.zsh" << INIT
PATH='$d/bin':\$PATH
source '$ZSH_INT'
fzx-run() { print -r -- 4321; }
fzx-keys-refresh() { :; }
late() { source '$d/fzf.zsh'; }
zle -N late
bindkey '^X^L' late
dump() { print -r -- "[\$BUFFER]" >> '$d/buf'; BUFFER=; }
zle -N dump
bindkey '^X^P' dump
print READY
INIT
  cat > "$d/drive.zsh" << 'DRIVE'
zmodload zsh/zpty
d=$1
zpty -b z "HISTFILE= SHELL_HISTORY=off zsh -f -i"
zpty -w z "source $d/init.zsh"
zpty -r -m z out '*READY*' || exit 1
zpty -w -n z $'\C-x\C-l'
zpty -w -n z $'kill **\t\C-x\C-p'
for i in {1..100}; do [[ -s $d/buf ]] && break; sleep 0.05; done
zpty -d z
DRIVE
  : > "$d/buf"
  timeout 60 zsh -f "$d/drive.zsh" "$d"
  [ "$(cat "$d/buf")" = "[kill 4321 ]" ]
}

@test "every FZX_ZSH_ setting shell/fzx.zsh reads is in design.md's settings table" {
  local v bad=""
  for v in $(grep -o 'FZX_ZSH_[A-Z_]*' "$ZSH_INT" | sort -u); do
    grep -q "^| \`$v" "$FZX_REPO/docs/design.md" || bad+="$v "
  done
  [ -z "$bad" ] || { echo "not in the table: $bad"; return 1; }
}

#!/usr/bin/env bats
# lib/go.sh: the go built-in (enter on a screen of paths): what each target is, and where it goes

load test_helper

setup() {
  setup_fzx
  W="$BATS_TEST_TMPDIR/w"
  mkdir -p "$W/dir" "$BATS_TEST_TMPDIR/bin"
  printf 'one\ntwo\nthree\n' > "$W/notes.txt"
  printf 'x\n' > "$W/b.txt"
  printf '\0\1\2' > "$W/image.bin"
  : > "$W/empty"
  printf 'x\n' > "$W/a:1"
  GO_LOG="$BATS_TEST_TMPDIR/go.log"
  export GO_LOG
  # the editor, xdg-open and tmux record what they were asked
  printf '#!/bin/sh\necho "edit $*" >> "$GO_LOG"\n' > "$BATS_TEST_TMPDIR/bin/fake-editor"
  printf '#!/bin/sh\necho "open $*" >> "$GO_LOG"\n' > "$BATS_TEST_TMPDIR/bin/xdg-open"
  cat > "$BATS_TEST_TMPDIR/bin/tmux" << 'EOF'
#!/bin/sh
echo "tmux $*" >> "$GO_LOG"
[ "$1" = display-message ] && printf '%s\n' "$TMUX_INFO"
exit 0
EOF
  chmod +x "$BATS_TEST_TMPDIR/bin/"*
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH" VISUAL=fake-editor EDITOR=fake-editor
  export FZX_TTY="$BATS_TEST_TMPDIR/tty"
  : > "$FZX_TTY"
  unset FZX_ORIGIN_PANE FZX_GO_FILE
  cd "$W"
}

# go_log: what was recorded, once the detached xdg-open (setsid -f) has written
go_log() {
  local i
  for ((i = 0; i < 50; i++)); do
    [[ -z "${1:-}" ]] || grep -q "$1" "$GO_LOG" 2> /dev/null && break
    sleep 0.05
  done
  cat "$GO_LOG" 2> /dev/null
}

@test "targets: text files edit (path:line gives the line), directories cd, anything else opens" {
  load_libs log go
  local _kinds=() _paths=() _lines=()
  fzx::go_targets notes.txt:2 dir image.bin empty "a:1" b.txt:3:7 https://example.org/x
  [ "${_kinds[*]}" = "edit cd open edit edit edit open" ]
  [ "${_paths[0]}" = "$W/notes.txt" ]
  [ "${_lines[0]}" = 2 ]
  [ "${_paths[1]}" = "$W/dir" ]
  # a colon in a file name: the whole name is the path
  [ "${_paths[4]}" = "$W/a:1" ]
  [ -z "${_lines[4]}" ]
  [ "${_lines[5]}" = 3 ]
  [ "${_paths[6]}" = https://example.org/x ]
}

@test "targets: a missing path is skipped with a message; ~ is the home directory" {
  load_libs log go
  local _kinds=() _paths=() _lines=()
  run fzx::go_targets nope.txt
  [[ "$output" == *"no such file or directory: nope.txt"* ]]
  HOME="$W" fzx::go_targets "~/dir"
  [ "${_kinds[*]}" = cd ]
  [ "${_paths[0]}" = "$W/dir" ]
}

@test "targets: the module's go_targets hook maps the selection (todos items)" {
  load_libs log go
  printf -- '- [ ] (p1) [x] first\n- [ ] (p2) [x] second\n' > "$W/TODO.md"
  local _kinds=() _paths=() _lines=()
  FZX_MODULE=todos FZX_MODULE_DIR="$FZX_REPO/modules/todos" fzx::go_targets "$W/TODO.md"$'\x1f'2$'\x1f'second
  [ "${_kinds[*]}" = edit ]
  [ "${_paths[0]}" = "$W/TODO.md" ]
  [ "${_lines[0]}" = 2 ]
}

@test "standalone: the editor runs on the terminal with every file, at the first one's line" {
  run "$FZX" builtin go notes.txt:2 b.txt
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$(go_log)" = "edit +2 -- $W/notes.txt $W/b.txt" ]
}

@test "standalone: anything else is xdg-open'd at once" {
  run "$FZX" builtin go image.bin
  [ "$status" -eq 0 ]
  [ "$(go_log open)" = "open $W/image.bin" ]
}

@test "standalone: a directory is printed, or written to FZX_GO_FILE (the zsh fzx function cds there)" {
  run "$FZX" builtin go dir
  [ "$output" = "$W/dir" ]
  FZX_GO_FILE="$BATS_TEST_TMPDIR/gofile" run "$FZX" builtin go dir other-missing
  [[ "$output" != "$W/dir" ]]
  [ "$(cat "$BATS_TEST_TMPDIR/gofile")" = "$W/dir" ]
}

@test "origin pane at a zsh with the widget: the command line goes to the pane and the key is sent" {
  TMUX=x FZX_ORIGIN_PANE=%7 TMUX_INFO=$'zsh\t1b 5b 7e' run "$FZX" builtin go dir notes.txt:3
  [ "$status" -eq 0 ]
  run go_log
  [ "${lines[0]}" = "tmux display-message -p -t %7 #{pane_current_command}	#{@fzx_zsh}" ]
  [ "${lines[1]}" = "tmux set-option -p -t %7 @fzx_go builtin cd -- $W/dir && fake-editor +3 -- $W/notes.txt" ]
  [ "${lines[2]}" = "tmux send-keys -t %7 -H 1b 5b 7e" ]
  [ "${#lines[@]}" -eq 3 ]
}

@test "origin pane running something else, or a zsh without the widget: a new window after it" {
  TMUX=x FZX_ORIGIN_PANE=%7 TMUX_INFO=$'claude\t1b 5b 7e' run "$FZX" builtin go notes.txt:3
  [ "$(go_log | tail -1)" = "tmux new-window -a -t %7 -c $W fake-editor +3 -- $W/notes.txt" ]
  : > "$GO_LOG"
  TMUX=x FZX_ORIGIN_PANE=%7 TMUX_INFO=$'zsh\t' run "$FZX" builtin go dir
  [ "$(go_log | tail -1)" = "tmux new-window -a -t %7 -c $W/dir" ]
  # tmux expands -c as a format: a directory named for one stays a name
  mkdir -p "$W/x#(id)"
  TMUX=x FZX_ORIGIN_PANE=%7 TMUX_INFO=$'zsh\t' run "$FZX" builtin go 'x#(id)'
  [ "$(go_log | tail -1)" = "tmux new-window -a -t %7 -c $W/x##(id)" ]
}

@test "session: the owner carries out go once fzf is gone; fzx prints nothing" {
  stub_fzf
  STUB_FZF_RUN="'$FZX' _cb action go notes.txt:2" run "$FZX" -m files "$W"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$(go_log)" = "edit +2 -- $W/notes.txt" ]
  [ -z "$(session_dirs)" ]
}

@test "session: a directory goes to FZX_GO_FILE, else it is fzx's output" {
  stub_fzf
  STUB_FZF_RUN="'$FZX' _cb action go dir" run "$FZX" -m files "$W"
  [ "$output" = "$W/dir" ]
  FZX_GO_FILE="$BATS_TEST_TMPDIR/gofile" STUB_FZF_RUN="'$FZX' _cb action go dir" run "$FZX" -m files "$W"
  [ -z "$output" ]
  [ "$(cat "$BATS_TEST_TMPDIR/gofile")" = "$W/dir" ]
}

@test "session: an aborted fzf leaves go alone" {
  stub_fzf
  STUB_FZF_RC=130 STUB_FZF_RUN="'$FZX' _cb action go notes.txt" run "$FZX" -m files "$W"
  [ "$status" -eq 130 ]
  [ ! -s "$GO_LOG" ]
}

@test "enter is go in files, recent, dirs, repos and todos; a picker (FZX_PRINT=1) keeps it printing" {
  stub_fzf
  local m
  for m in files files:grep files:dirs recent dirs repos todos; do
    run "$FZX" -m "$m" --dry-run
    [[ "$output" == *"'enter:become($FZX _cb action go "* ]] || { echo "$m: no go on enter"; false; }
  done
  run "$FZX" -m files:grep --dry-run
  [[ "$output" == *"'enter:become($FZX _cb action go {1}:{2})'"* ]]
  FZX_PRINT=1 run "$FZX" -m files --dry-run
  [[ "$output" != *"'enter:"* ]]
}

# nvim_setup: tmux knows the window's panes ($TMUX_PANES, with -s $TMUX_PANES_SESSION), ps the processes
# ($PS_TABLE, "PID PPID"), and nvim (fake) records what it was sent; mksock makes nvim's socket for a pid
nvim_setup() {
  export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/run" FZX_GO_NVIM=window TMUX=x FZX_ORIGIN_PANE=%7 TMUX_INFO=$'zsh\t'
  mkdir -p "$XDG_RUNTIME_DIR"
  cat > "$BATS_TEST_TMPDIR/bin/tmux" << 'EOF'
#!/bin/sh
echo "tmux $*" >> "$GO_LOG"
case "$1" in
  display-message) printf '%s\n' "$TMUX_INFO" ;;
  list-panes) if [ "$2" = -s ]; then printf '%s\n' "$TMUX_PANES_SESSION"; else printf '%s\n' "$TMUX_PANES"; fi ;;
esac
exit 0
EOF
  printf '#!/bin/sh\nprintf "%%s\\n" "$PS_TABLE"\n' > "$BATS_TEST_TMPDIR/bin/ps"
  printf '#!/bin/sh\necho "nvim $*" >> "$GO_LOG"\n[ -z "$NVIM_FAIL" ]\n' > "$BATS_TEST_TMPDIR/bin/nvim"
  # what listens ($SS_TABLE): never the machine's own nvims
  printf '#!/bin/sh\nprintf "%%s\\n" "$SS_TABLE"\n' > "$BATS_TEST_TMPDIR/bin/ss"
  export SS_TABLE=""
  chmod +x "$BATS_TEST_TMPDIR/bin/"*
  # %7 (the origin, a zsh), %8 (the window's last pane) and %9 (its active one) in @1
  export TMUX_PANES=$'%7 4001 @1 0 0\n%8 4002 @1 0 1\n%9 4003 @1 1 0'
  export TMUX_PANES_SESSION=$'%7 4001 @1 0 0\n%8 4002 @1 0 1\n%9 4003 @1 1 0\n%10 4004 @2 1 0'
  # %8's nvim is a child of its shell
  export PS_TABLE=$'4001 1\n4002 1\n4003 1\n4004 1\n5002 4002'
  unset NVIM NVIM_FAIL
}

mksock() {
  python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$XDG_RUNTIME_DIR/nvim.$1.0"
}

@test "nvim: the window's running nvim gets the file at its line and the focus; the active pane's before the last one's" {
  nvim_setup
  mksock 5002
  mksock 4003
  run "$FZX" builtin go notes.txt:3
  [ "$status" -eq 0 ]
  run go_log
  [ "${lines[0]}" = "tmux list-panes -t %7 -F #{pane_id} #{pane_pid} #{window_id} #{pane_active} #{pane_last}" ]
  [ "${lines[1]}" = "nvim --server $XDG_RUNTIME_DIR/nvim.4003.0 --remote-send <C-\\><C-n>:exe 'edit +3 '.fnameescape('$W/notes.txt')<CR>" ]
  [ "${lines[2]}" = "tmux select-window -t %9 ; select-pane -t %9" ]
  [ "${#lines[@]}" -eq 3 ]
  # without it, the last pane's: found through its shell
  rm "$XDG_RUNTIME_DIR/nvim.4003.0"
  : > "$GO_LOG"
  run "$FZX" builtin go notes.txt
  [[ "$(go_log)" == *"nvim --server $XDG_RUNTIME_DIR/nvim.5002.0 --remote-send <C-\\><C-n>:exe 'edit '.fnameescape('$W/notes.txt')<CR>"* ]]
  [[ "$(go_log)" == *"select-pane -t %8" ]]
  # the origin pane's own comes first
  mksock 4001
  : > "$GO_LOG"
  run "$FZX" builtin go notes.txt
  [[ "$(go_log)" == *"nvim.4001.0"*"select-pane -t %7" ]]
}

@test "nvim: several files: the rest added as buffers, the first shown; quotes and < survive the keys" {
  nvim_setup
  mksock 4003
  printf 'x\n' > "$W/it's <b>.txt"
  run "$FZX" builtin go notes.txt:2 "it's <b>.txt"
  [ "$status" -eq 0 ]
  [[ "$(go_log)" == *"--remote-send <C-\\><C-n>:exe 'badd '.fnameescape('$W/it''s <lt>b>.txt') | exe 'edit +2 '.fnameescape('$W/notes.txt')<CR>"* ]]
  ! go_log | grep -q '^edit ' || false
}

@test "nvim: window scope stops at the window, session goes on to the others; none or off: the editor as before" {
  nvim_setup
  mksock 4004
  run "$FZX" builtin go notes.txt:3
  [ "$status" -eq 0 ]
  run go_log
  [[ "$output" != *"nvim --server"* ]]
  [ "${lines[-1]}" = "tmux new-window -a -t %7 -c $W fake-editor +3 -- $W/notes.txt" ]
  : > "$GO_LOG"
  FZX_GO_NVIM=session run "$FZX" builtin go notes.txt:3
  [[ "$(go_log)" == *"tmux list-panes -s -t %7 "*"nvim --server $XDG_RUNTIME_DIR/nvim.4004.0 "*"select-window -t %10 ; select-pane -t %10" ]]
  : > "$GO_LOG"
  mksock 4003
  FZX_GO_NVIM=off run "$FZX" builtin go notes.txt:3
  [[ "$(go_log)" != *"list-panes"* && "$(go_log)" != *"nvim --server"* ]]
  [ "$(go_log | tail -1)" = "tmux new-window -a -t %7 -c $W fake-editor +3 -- $W/notes.txt" ]
}

@test "nvim: one that does not take the keys leaves it to the editor; a directory still goes to the shell" {
  nvim_setup
  mksock 4003
  NVIM_FAIL=1 run "$FZX" builtin go notes.txt:3
  [ "$status" -eq 0 ]
  [[ "$(go_log)" == *"nvim --server"* ]]
  [ "$(go_log | tail -1)" = "tmux new-window -a -t %7 -c $W fake-editor +3 -- $W/notes.txt" ]
  grep -q 'did not take the keys' "$LOG"
  # the file to nvim, the directory to the pane's shell
  : > "$GO_LOG"
  TMUX_INFO=$'zsh\t1b 5b 7e' run "$FZX" builtin go dir notes.txt
  run go_log
  [[ "$output" == *"nvim --server"* ]]
  [[ "$output" == *"tmux set-option -p -t %7 @fzx_go builtin cd -- $W/dir"$'\n'* ]]
}

@test "nvim: in nvim's own :terminal (\$NVIM) the file opens there, in the window before the terminal's" {
  nvim_setup
  mksock 7777
  unset TMUX FZX_ORIGIN_PANE
  NVIM="$XDG_RUNTIME_DIR/nvim.7777.0" run "$FZX" builtin go notes.txt:3
  [ "$status" -eq 0 ]
  run go_log
  [ "$output" = "nvim --server $XDG_RUNTIME_DIR/nvim.7777.0 --remote-send <C-\\><C-n>:wincmd p | exe 'edit +3 '.fnameescape('$W/notes.txt')<CR>" ]
  # not a socket: the editor on the terminal
  : > "$GO_LOG"
  NVIM="$W/notes.txt" run "$FZX" builtin go notes.txt:3
  [ "$(go_log)" = "edit +3 -- $W/notes.txt" ]
}

@test "nvim: a suspended one is passed over" {
  nvim_setup
  mksock 5002
  export PS_TABLE=$'4001 1 Ss\n4002 1 Ss\n4003 1 Ss\n4004 1 Ss\n5002 4002 T+'
  run "$FZX" builtin go notes.txt
  [[ "$(go_log)" != *"nvim --server"* && "$(go_log)" == *"fake-editor "* ]]
}

@test "nvim: one listening on a socket of another name (--listen) is found, not a plugin's socket nor a dead one's" {
  nvim_setup
  # left over by a process that is gone, and older than the pane's
  mksock 6001
  SS_TABLE="u_str LISTEN 0      32     /run/user/1000/fzf-lua.1.5002.0 11  * 0 users:((\"nvim\",pid=5002,fd=17))
u_str LISTEN 0      32     /tmp/nvim_5_@5 my host 12  * 0 users:((\"nvim\",pid=5002,fd=14))
u_str LISTEN 0      128    @abstract 13  * 0 users:((\"nvim\",pid=5002,fd=3))
u_str LISTEN 0      128    /run/other 14  * 0 users:((\"python3\",pid=4003,fd=3))" run "$FZX" builtin go notes.txt:3
  [ "$status" -eq 0 ]
  [[ "$(go_log)" == *"nvim --server /tmp/nvim_5_@5 my host --remote-send <C-\\><C-n>:exe 'edit +3 '.fnameescape('$W/notes.txt')<CR>"*"select-pane -t %8" ]]
  [[ "$(go_log)" != *"fzf-lua"* && "$(go_log)" != *"fake-editor"* ]]
}

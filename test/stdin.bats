#!/usr/bin/env bats
# piping into fzx (lib/stdin.sh): the spool, which module recognises the lines, their rows, the options, the picker

load test_helper

bats_require_minimum_version 1.5.0

setup() {
  setup_fzx
  stub_fzf
  mkdir -p "$FZX_CONFIG_DIR"
  # what the stub fzf saw as its rows (the load callback, while the session is alive)
  export STUB_FZF_RUN='"$FZX" _cb load > "$BATS_TEST_TMPDIR/rows" 2> /dev/null'
  export FZX
}

# fed TEXT [fzx args...]: TEXT piped into fzx
fed() {
  local text="$1"
  shift
  printf '%s' "$text" | "$FZX" "$@"
}

# detects TEXT: what fzx::stdin_detect makes of TEXT
detects() {
  local f="$BATS_TEST_TMPDIR/spool" t
  printf '%s' "$1" > "$f"
  fzx::stdin_detect "$f" t
  printf '%s' "$t"
}

fzf_has() {
  local a
  read_fzf_args
  for a in "${FZF_ARGS[@]}"; do [[ "$a" == "$1" ]] && return 0; done
  return 1
}

@test "piped: a pipe or a file with something in it; not a terminal's absence (/dev/null) nor an empty file" {
  load_libs log stdin
  run fzx::stdin_piped <<< "x"
  [ "$status" -eq 0 ]
  echo x | fzx::stdin_piped
  run fzx::stdin_piped < /dev/null
  [ "$status" -eq 1 ]
  : > "$BATS_TEST_TMPDIR/empty"
  run fzx::stdin_piped < "$BATS_TEST_TMPDIR/empty"
  [ "$status" -eq 1 ]
}

@test "detect: ps output and pids, git log in a repository, docker tables, paths and grep hits; else stdin" {
  load_libs log config stdin
  fzx::config_load
  [ "$(detects $'USER  PID %CPU COMMAND\nroot  1  0.0 init\n')" = ps:all ]
  local pids
  pids="$$ $(< /proc/$$/comm) -x"$'\n'"$PPID $(< /proc/$PPID/comm)"$'\n'
  [ "$(detects "$pids")" = ps:all ]
  # in a repository too: a pid is no commit
  (cd "$FZX_REPO" && [ "$(detects "$pids")" = ps:all ])
  # bare numbers are no pids, nor a pid with another process's name
  [ "$(detects "$(seq 30)"$'\n')" = stdin ]
  [ "$(detects "$$ not-its-name"$'\n')" = stdin ]
  [ "$(detects $'CONTAINER ID   IMAGE   COMMAND\nabc123def456   alpine  sh\n')" = docker:containers ]
  [ "$(detects $'REPOSITORY   TAG   IMAGE ID   CREATED\nalpine  3  e365c00d8d70  1d\n')" = docker:images ]
  [ "$(detects $'IMAGE                ID             DISK USAGE\nalpine:3  e365c00d8d70  8M\n')" = docker:images ]
  cd "$FZX_REPO"
  [ "$(detects $'lib/core.sh\nlib/run.sh\nREADME.md\n')" = files:files ]
  [ "$(detects $'lib/core.sh:12:x\nlib/run.sh:3:  y\n')" = files:files ]
  # most lines: a heading still counts; mostly not: no
  [ "$(detects $'lib/core.sh\nlib/run.sh\nREADME.md\nfound 3\n')" = files:files ]
  [ "$(detects $'nope/a\nnope/b\nREADME.md\n')" = stdin ]
  local repo="$BATS_TEST_TMPDIR/repo"
  git init -q "$repo"
  git -C "$repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m one
  git -C "$repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m two
  cd "$repo"
  [ "$(detects "$(git log --oneline)"$'\n')" = git:log ]
  [ "$(detects "$(git log --oneline --graph --color=always)"$'\n')" = git:log ]
  # hashes outside a repository are not commits
  local log
  log="$(git log --oneline)"
  cd "$BATS_TEST_TMPDIR"
  [ "$(detects "$log"$'\n')" = stdin ]
  [ "$(detects $'alpha\nbeta\n')" = stdin ]
  [ "$(detects '')" = stdin ]
}

@test "detect: FZX_STDIN_DETECT orders the modules asked first; a module that fails to load is skipped" {
  load_libs log config stdin
  fzx::config_load
  mkdir -p "$BATS_TEST_TMPDIR/mods/aaa" "$BATS_TEST_TMPDIR/mods/zzz"
  touch "$BATS_TEST_TMPDIR/mods/aaa/module.sh" "$BATS_TEST_TMPDIR/mods/zzz/module.sh"
  printf 'aaa::detect() { printf one; }\n' > "$BATS_TEST_TMPDIR/mods/aaa/manifest.sh"
  printf 'zzz::detect() { printf two; }\n' > "$BATS_TEST_TMPDIR/mods/zzz/manifest.sh"
  FZX_MODULE_PATH="$BATS_TEST_TMPDIR/mods"
  FZX_STDIN_DETECT=()
  [ "$(detects $'x\n')" = aaa:one ]
  FZX_STDIN_DETECT=(zzz)
  [ "$(detects $'x\n')" = zzz:two ]
  printf 'zzz::detect() { return 1; }\n' > "$BATS_TEST_TMPDIR/mods/zzz/manifest.sh"
  [ "$(detects $'x\n')" = aaa:one ]
  printf 'exit 3\nzzz::detect() { :; }\n' > "$BATS_TEST_TMPDIR/mods/zzz/manifest.sh"
  [ "$(detects $'x\n')" = aaa:one ]
}

@test "rows: each module puts its id before the line as it came; a line without one has an empty id" {
  local d="$FZX_REPO/modules"
  run bash -c "source '$d/ps/source.sh'; ps::stdin_rows" <<< $'USER  PID  COMMAND\nroot  1  init\nme  42  vi\ttab'
  [ "$output" = $'\tUSER  PID  COMMAND\n1\troot  1  init\n42\tme  42  vi    tab' ]
  run bash -c "source '$d/ps/source.sh'; ps::stdin_rows" <<< $'7 bash\nnot a pid'
  [ "$output" = $'7\t7 bash\n\tnot a pid' ]
  run bash -c "source '$d/git/source.sh'; git::stdin_rows" <<< $'* \e[33mab12cd3\e[m one\n|\n* commit 0123456789abcdef0123456789abcdef01234567'
  [ "${lines[0]}" = $'ab12cd3\t* \e[33mab12cd3\e[m one' ]
  [ "${lines[1]}" = $'\t|' ]
  [ "${lines[2]%%$'\t'*}" = 0123456789abcdef0123456789abcdef01234567 ]
  run bash -c "source '$d/docker/source.sh'; docker::stdin_rows" <<< $'CONTAINER ID   IMAGE\nabc123def456   alpine'
  [ "$output" = $'\tCONTAINER ID   IMAGE\nabc123def456\tabc123def456   alpine' ]
  run bash -c "source '$d/docker/source.sh'; docker::stdin_rows" <<< $'REPOSITORY  TAG  IMAGE ID      SIZE\nalpine      3    e365c00d8d70  8M'
  [ "${lines[1]%%$'\t'*}" = e365c00d8d70 ]
  run bash -c "cd /tmp && HOME=/home/u; source '$d/files/source.sh'; files::stdin_rows" <<< $'a/b.txt\n/abs/c:12:hit: x\n~/d\n\e[35ma.sh\e[0m:3:y'
  [ "${lines[0]}" = $'/tmp/a/b.txt\t\ta/b.txt' ]
  [ "${lines[1]}" = $'/abs/c\t12\t/abs/c:12:hit: x' ]
  [ "${lines[2]}" = $'/home/u/d\t\t~/d' ]
  [ "${lines[3]}" = $'/tmp/a.sh\t3\t\e[35ma.sh\e[0m:3:y' ]
}

@test "fzx: the recognised module runs on the lines in that mode alone, shown as they came" {
  cd "$FZX_REPO"
  fed $'USER  PID  COMMAND\nroot  1  init\n'
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = all ]
  [ "$(< "$BATS_TEST_TMPDIR/rows")" = $'\tUSER  PID  COMMAND\n1\troot  1  init' ]
  fzf_has --with-nth=-1
  fzf_has --delimiter=$'\t'
  # the first line had no pid: the header
  fzf_has --header-lines=1
  # the output is no terminal: a picker that prints the lines
  fzf_has --accept-nth=-1
  # the mode is the session's only one
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " != *"--with-nth=2"* && " ${FZF_ARGS[*]} " != *"--keep-right"* ]]
  fed $'lib/core.sh\nlib/run.sh\n'
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = files ]
  [ "$(< "$BATS_TEST_TMPDIR/rows")" = "$FZX_REPO/lib/core.sh"$'\t\tlib/core.sh\n'"$FZX_REPO/lib/run.sh"$'\t\tlib/run.sh' ]
  ! fzf_has --header-lines=1
  # nothing recognised: the stdin module
  fed $'alpha\nbeta\n'
  [ "$(< "$BATS_TEST_TMPDIR/rows")" = $'\talpha\n\tbeta' ]
  fzf_has "--preview-window=down,30%,wrap,hidden"
}

@test "fzx: a module given takes the lines; the spool and the reader are gone when it ends" {
  cd "$FZX_REPO"
  fed $'lib/core.sh\n' -m stdin
  [ "$(< "$BATS_TEST_TMPDIR/rows")" = $'\tlib/core.sh' ]
  [ -z "$(find "$FZX_RUNTIME_DIR" -name 'stdin*')" ]
  # a stream that has not ended: its reader is stopped with fzx
  local fifo="$BATS_TEST_TMPDIR/fifo"
  mkfifo "$fifo"
  sleep 30 > "$fifo" &
  local writer=$!
  STUB_FZF_RUN='cat "$FZX_SESSION_DIR/meta/stdin_pid" > "$BATS_TEST_TMPDIR/reader"' FZX_STDIN_WAIT_MS=100 "$FZX" < "$fifo"
  ! kill -0 "$(< "$BATS_TEST_TMPDIR/reader")" 2> /dev/null
  kill "$writer"
  # FZX_STDIN_OFF leaves stdin alone: the menu
  printf 'x\n' | FZX_STDIN_OFF=1 "$FZX"
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" != main ] || [ ! -f "$BATS_TEST_TMPDIR/rows" ] || [ "$(< "$BATS_TEST_TMPDIR/rows")" != $'\tx' ]
}

@test "fzx: in tmux the lines open in a popup sized to them; FZX_STDIN_PLACEMENT, a placement flag, outside tmux" {
  export TMUX=fake
  cat > "$BATS_TEST_TMPDIR/bin/tmux" << 'STUB'
#!/usr/bin/env bash
[[ "$1" == display-message ]] && echo "200 50"
exit 0
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/tmux"
  fed $'alpha\n'
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --popup="* ]]
  fed $'alpha\n' --popup=top,30%
  fzf_has --popup=top,30%
  echo 'FZX_STDIN_PLACEMENT=inline' > "$FZX_CONFIG_DIR/config.sh"
  fed $'alpha\n'
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " != *" --popup="* ]]
  rm "$FZX_CONFIG_DIR/config.sh"
  TMUX="" fed $'alpha\n'
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " != *" --popup="* ]]
}

@test "files: ctrl-e on piped lines opens a grep hit at its line, several paths whole" {
  cd "$FZX_REPO"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" > "%s/editor.args"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/ed-stub"
  chmod +x "$BATS_TEST_TMPDIR/bin/ed-stub"
  run env EDITOR=ed-stub VISUAL=ed-stub FZX_MODE=files bash -c "source modules/files/actions.sh; files::action edit /a/b -- 12"
  [ "$(< "$BATS_TEST_TMPDIR/editor.args")" = $'+12\n--\n/a/b' ]
  run env EDITOR=ed-stub VISUAL=ed-stub FZX_MODE=files bash -c "source modules/files/actions.sh; files::action edit /a/b /c -- 12 ''"
  [ "$(< "$BATS_TEST_TMPDIR/editor.args")" = $'--\n/a/b\n/c' ]
  run env EDITOR=ed-stub VISUAL=ed-stub FZX_MODE=files bash -c "source modules/files/actions.sh; files::action edit /a/b -- ''"
  [ "$(< "$BATS_TEST_TMPDIR/editor.args")" = $'--\n/a/b' ]
  fed $'lib/core.sh:3:x\n'
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *"_cb preview {1} {2}"* ]]
}

@test "stdin: the module on its own reads stdin; its preview is the line" {
  run "$FZX_REPO/modules/stdin/source.sh" <<< $'a\tb\nc'
  [ "$output" = $'\ta    b\n\tc' ]
  run "$FZX_REPO/modules/stdin/preview.sh" 'the line'
  [ "$output" = 'the line' ]
}

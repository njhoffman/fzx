#!/usr/bin/env bats
# piping into fzx (lib/stdin.sh): the spool, which module recognises the lines, their rows, the options, the picker

load test_helper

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

@test "a spool fzx stops before a session takes is removed; gc removes one whose fzx died" {
  # an unknown module, --submit without --to: fzx dies after spooling
  run bash -c "seq 5 | '$FZX' -m nosuchmodule"
  [ "$status" -ne 0 ]
  run bash -c "seq 5 | '$FZX' --submit"
  [ "$status" -ne 0 ]
  [ -z "$(compgen -G "$FZX_RUNTIME_DIR/stdin.*")" ]
  # a spool from an fzx killed outright: its pid is in the name
  mkdir -p "$FZX_RUNTIME_DIR"
  local dead=999999
  while [[ -d /proc/$dead ]]; do dead=$((dead - 1)); done
  : > "$FZX_RUNTIME_DIR/stdin.$dead.abcdef"
  : > "$FZX_RUNTIME_DIR/stdin.$$.ghijkl"
  "$FZX" gc > /dev/null
  [ ! -e "$FZX_RUNTIME_DIR/stdin.$dead.abcdef" ]
  [ -e "$FZX_RUNTIME_DIR/stdin.$$.ghijkl" ]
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
  [ "$(detects $'NAME         IMAGE   COMMAND   SERVICE\nproj-web-1   nginx   x   web\n')" = docker:containers ]
  [ "$(detects $'NAME   STATUS       CONFIG FILES\nproj   running(1)   /a.yml\n')" = docker:compose ]
  [ "$(detects $'me@charon\nroot@10.0.0.5:2222 backup\n')" = ssh:hosts ]
  [ "$(detects $'Dec 11 20:10:06 host systemd[1]: Started x.\n-- Boot 1 --\nDec 11 20:10:07 host cron[9]: y\n')" = logs:units ]
  [ "$(detects $'  UNIT           LOAD   ACTIVE\n  cron.service   loaded active\n  ssh.socket     loaded active\n')" = systemd:system ]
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
  [ "$(detects "$(git log)"$'\n')" = git:log ]
  git -C "$repo" branch dev
  [ "$(detects "$(git branch -v)"$'\n')" = git:branches ]
  touch new.txt
  [ "$(detects "$(git status --short)"$'\n')" = git:status ]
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
  [ "$output" = $'\tUSER  PID  COMMAND\tUSER  PID  COMMAND\n1\troot  1  init\troot  1  init\n42\tme  42  vi\ttab\tme  42  vi    tab' ]
  run bash -c "source '$d/ps/source.sh'; ps::stdin_rows" <<< $'7 bash\nnot a pid'
  [ "$output" = $'7\t7 bash\t7 bash\n\tnot a pid\tnot a pid' ]
  run bash -c "source '$d/git/source.sh'; git::stdin_rows" <<< $'* \e[33mab12cd3\e[m one\n|\n* commit 0123456789abcdef0123456789abcdef01234567'
  [ "${lines[0]}" = $'ab12cd3\t* \e[33mab12cd3\e[m one\t* \e[33mab12cd3\e[m one' ]
  [ "${lines[1]}" = $'\t|\t|' ]
  [ "${lines[2]%%$'\t'*}" = 0123456789abcdef0123456789abcdef01234567 ]
  run bash -c "source '$d/docker/source.sh'; docker::stdin_rows" <<< $'CONTAINER ID   IMAGE\nabc123def456   alpine'
  [ "$output" = $'\t\t\tCONTAINER ID   IMAGE\tCONTAINER ID   IMAGE\nabc123def456\t\tabc123def456\tabc123def456   alpine\tabc123def456   alpine' ]
  run bash -c "source '$d/docker/source.sh'; docker::stdin_rows" <<< $'CONTAINER ID   IMAGE    NAMES\nabc123def456   alpine   web-1'
  [ "${lines[1]}" = $'abc123def456\t\tweb-1\tabc123def456   alpine   web-1\tabc123def456   alpine   web-1' ]
  run bash -c "source '$d/docker/source.sh'; docker::stdin_rows" <<< $'NAME         IMAGE   SERVICE\nproj-web-1   nginx   web'
  [ "${lines[1]}" = $'proj-web-1\t\tproj-web-1\tproj-web-1   nginx   web\tproj-web-1   nginx   web' ]
  run bash -c "source '$d/docker/source.sh'; docker::stdin_rows" <<< $'REPOSITORY  TAG  IMAGE ID      SIZE\nalpine      3    e365c00d8d70  8M'
  [ "${lines[1]%%$'\t'*}" = e365c00d8d70 ]
  [ "$(cut -f3 <<< "${lines[1]}")" = alpine:3 ]
  # git: the long log's lines are their commit's; status paths absolute, a rename's old one third; branches
  run bash -c "source '$d/git/source.sh'; git::stdin_rows" <<< $'commit 0123456789abcdef0123456789abcdef01234567\nAuthor: a\n\n    msg'
  [ "$(cut -f1 <<< "$output" | sort -u)" = 0123456789abcdef0123456789abcdef01234567 ]
  run bash -c "cd '$FZX_REPO/lib' && FZX_MODE=status; source '$d/git/source.sh'; git::stdin_rows" <<< $' M core.sh\nR  old.sh -> lib/run.sh\n## main'
  [ "${lines[0]}" = "$FZX_REPO/lib/core.sh"$'\t\t\t M core.sh\t M core.sh' ]
  [ "${lines[1]}" = "$FZX_REPO/lib/run.sh"$'\t\t'"$FZX_REPO/lib/old.sh"$'\tR  old.sh -> lib/run.sh\tR  old.sh -> lib/run.sh' ]
  [ "${lines[2]}" = $'\t\t\t## main\t## main' ]
  run bash -c "FZX_MODE=branches; source '$d/git/source.sh'; git::stdin_rows" <<< $'* main\n  remotes/origin/dev  1a2b3c4 x\n* (HEAD detached at v1)'
  [ "$output" = $'main\t* main\t* main\norigin/dev\t  remotes/origin/dev  1a2b3c4 x\t  remotes/origin/dev  1a2b3c4 x\nHEAD\t* (HEAD detached at v1)\t* (HEAD detached at v1)' ]
  # systemd: the manager that knows the unit
  run bash -c "source '$d/systemd/source.sh'; systemd::_user_units() { echo mine.service; }; systemd::stdin_rows" <<< $'  UNIT  LOAD\n● mine.service loaded\n  cron.service loaded\n\n2 loaded units listed.'
  [ "${lines[0]}" = $'\t\t  UNIT  LOAD\t  UNIT  LOAD' ]
  [ "${lines[1]}" = $'user:mine.service\tmine.service\t● mine.service loaded\t● mine.service loaded' ]
  [ "${lines[2]}" = $'system:cron.service\tcron.service\t  cron.service loaded\t  cron.service loaded' ]
  # ssh: a port makes an ssh:// target
  run bash -c "source '$d/ssh/source.sh'; ssh::stdin_rows" <<< $'me@charon\nroot@10.0.0.5:2222 backup\nnot a host'
  [ "$output" = $'me@charon\tcharon\tme@charon\tme@charon\nssh://root@10.0.0.5:2222\t10.0.0.5\troot@10.0.0.5:2222 backup\troot@10.0.0.5:2222 backup\n\t\tnot a host\tnot a host' ]
  # logs: the journal line's identifier
  run bash -c "source '$d/logs/source.sh'; logs::stdin_rows" <<< $'Dec 11 20:10:06 host systemd[1]: Started x.\n2026-12-11T20:11:39-06:00 host sshd-session[89]: bye\n-- Boot 1 --'
  [ "$output" = $'ident\tsystemd\tDec 11 20:10:06 host systemd[1]: Started x.\tDec 11 20:10:06 host systemd[1]: Started x.\nident\tsshd-session\t2026-12-11T20:11:39-06:00 host sshd-session[89]: bye\t2026-12-11T20:11:39-06:00 host sshd-session[89]: bye\n\t\t-- Boot 1 --\t-- Boot 1 --' ]
  run bash -c "cd /tmp && HOME=/home/u; source '$d/files/source.sh'; files::stdin_rows" <<< $'a/b.txt\n/abs/c:12:hit: x\n~/d\n\e[35ma.sh\e[0m:3:y'
  [ "${lines[0]}" = $'/tmp/a/b.txt\t\ta/b.txt\ta/b.txt' ]
  [ "${lines[1]}" = $'/abs/c\t12\t/abs/c:12:hit: x\t/abs/c:12:hit: x' ]
  [ "${lines[2]}" = $'/home/u/d\t\t~/d\t~/d' ]
  [ "${lines[3]}" = $'/tmp/a.sh\t3\t\e[35ma.sh\e[0m:3:y\t\e[35ma.sh\e[0m:3:y' ]
}

@test "fzx: the recognised module runs on the lines in that mode alone, shown as they came" {
  cd "$FZX_REPO"
  fed $'USER  PID  COMMAND\nroot  1  init\n'
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = all ]
  [ "$(< "$BATS_TEST_TMPDIR/rows")" = $'\tUSER  PID  COMMAND\tUSER  PID  COMMAND\n1\troot  1  init\troot  1  init' ]
  fzf_has --with-nth=-1
  fzf_has --delimiter=$'\t'
  # the first line had no pid: the header
  fzf_has --header-lines=1
  # the output is no terminal: a picker that prints the lines as they came (ps: the second field to the last but one)
  fzf_has --accept-nth=2..-2
  # the mode is the session's only one
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " != *"--with-nth=2"* && " ${FZF_ARGS[*]} " != *"--keep-right"* ]]
  fed $'lib/core.sh\nlib/run.sh\n'
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = files ]
  [ "$(< "$BATS_TEST_TMPDIR/rows")" = "$FZX_REPO/lib/core.sh"$'\t\tlib/core.sh\tlib/core.sh\n'"$FZX_REPO/lib/run.sh"$'\t\tlib/run.sh\tlib/run.sh' ]
  ! fzf_has --header-lines=1
  # nothing recognised: the stdin module
  fed $'alpha\nbeta\n'
  [ "$(< "$BATS_TEST_TMPDIR/rows")" = $'\talpha\talpha\n\tbeta\tbeta' ]
  fzf_has "--preview-window=down,30%,wrap,hidden"
}

@test "fzx: a module given takes the lines; the spool and the reader are gone when it ends" {
  cd "$FZX_REPO"
  fed $'lib/core.sh\n' -m stdin
  [ "$(< "$BATS_TEST_TMPDIR/rows")" = $'\tlib/core.sh\tlib/core.sh' ]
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

@test "fzx: in tmux the lines open in a popup sized to them; FZX_STDIN_PLACEMENT (config or environment), a placement flag, outside tmux" {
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
  # the environment, for one run
  FZX_STDIN_PLACEMENT=inline fed $'alpha\n'
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " != *" --popup="* ]]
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
  [[ " ${FZF_ARGS[*]} " == *"_cb preview {s1} {2}"* ]]
}

@test "stdin: the module on its own reads stdin; its preview is the line" {
  run "$FZX_REPO/modules/stdin/source.sh" <<< $'a\tb\nc'
  [ "$output" = $'\ta\tb\ta    b\n\tc\tc' ]
  run "$FZX_REPO/modules/stdin/preview.sh" 'the line'
  [ "$output" = 'the line' ]
}

@test "a picker prints a piped line as it came, tabs and all (real fzf: the accepted fields LINE spans)" {
  local fzf="" f
  # the real one, not a test's stub
  for f in $(type -ap fzf); do [[ "$f" == "$BATS_TEST_TMPDIR"/* ]] || { fzf="$f"; break; }; done
  [[ -n "$fzf" ]] || skip "fzf not installed"
  run bash -c 'source "$1/lib/core.sh"; source "$1/lib/stdin.sh"
    printf "a\tb\tc\nplain\n" | fzx::stdin_rows_plain |
      "$2" --filter "" --delimiter="$(printf "\t")" --with-nth=-1 --accept-nth=2..-2' _ "$FZX_REPO" "$fzf"
  [ "$output" = $'a\tb\tc\nplain' ]
}

@test "rows: git status paths with ../ are made plain without a process per line" {
  local d="$FZX_REPO/modules" stubs="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$stubs"
  for c in realpath dirname; do printf '#!/bin/sh\necho %s >> "%s/forks"\nexit 1\n' "$c" "$BATS_TEST_TMPDIR" > "$stubs/$c"; done
  chmod +x "$stubs"/*
  run bash -c "cd '$FZX_REPO/lib' && PATH='$stubs':\$PATH FZX_MODE=status; source '$d/git/source.sh'; git::stdin_rows" <<< $' M ../README.md\n?? ../test/./fixtures//x\n D gone/dir/f'
  [ "${lines[0]%%$'\t'*}" = "$FZX_REPO/README.md" ]
  [ "${lines[1]%%$'\t'*}" = "$FZX_REPO/test/fixtures/x" ]
  [ "${lines[2]%%$'\t'*}" = "$FZX_REPO/gone/dir/f" ]
  [ ! -e "$BATS_TEST_TMPDIR/forks" ]
}

@test "items that end with NUL: detected and listed as lines, a line break in one a ?; lines stay as they are" {
  load_libs log stdin
  mkdir -p "$BATS_TEST_TMPDIR/d"
  cd "$BATS_TEST_TMPDIR/d"
  touch 'a b' $'two\nlines' c d e
  find "$PWD" -type f -print0 | sort -z > ../spool
  fzx::stdin_nul ../spool
  [ "$(fzx::stdin_lines ../spool)" = "$PWD/a b"$'\n'"$PWD/c"$'\n'"$PWD/d"$'\n'"$PWD/e"$'\n'"$PWD/two?lines" ]
  fzx::stdin_detect ../spool t
  [ "${t%%:*}" = files ]
  printf 'x\ny\n' > ../lines
  ! fzx::stdin_nul ../lines || false
  [ "$(fzx::stdin_lines ../lines)" = $'x\ny' ]
  run bash -c 'find "$PWD" -type f -print0 | "$FZX" 2>&1'
  [[ "$output" != *"null byte"* ]]
  grep -q "$PWD/a b" "$BATS_TEST_TMPDIR/rows"
  [ "$(wc -l < "$BATS_TEST_TMPDIR/rows")" -eq 5 ]
}

@test "items that end with NUL show as they come" {
  load_libs log session stdin
  fzx::session_create stdin "$FZX_REPO/modules/stdin"
  local f="$BATS_TEST_TMPDIR/spool"
  { printf 'one\0'; sleep 3; printf 'two\0'; } > "$f" &
  fzx::meta_set stdin_pid "$!"
  fzx::meta_set stdin "$f"
  sleep 0.3
  fzx::stdin_cat > "$BATS_TEST_TMPDIR/out" &
  local i
  for ((i = 0; i < 20; i++)); do [[ -s "$BATS_TEST_TMPDIR/out" ]] && break; sleep 0.1; done
  [ "$(cat "$BATS_TEST_TMPDIR/out")" = one ]
  wait
  [ "$(cat "$BATS_TEST_TMPDIR/out")" = $'one\ntwo' ]
}

@test "stdin with nothing piped in says what to do" {
  run bash -c "'$FZX_REPO/modules/stdin/source.sh' < /dev/null"
  [ "$status" -eq 0 ]
  [[ "$output" == $'\t'*"nothing piped in"* ]]
}

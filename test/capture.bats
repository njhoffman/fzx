#!/usr/bin/env bats
# the capture module on a private tmux server with an empty config; never the user's tmux server

load test_helper

setup() {
  setup_fzx
  load_libs # manifests run under the menu, with core (fzx::plural) loaded
  export FZF_DEFAULT_OPTS='' FZF_DEFAULT_OPTS_FILE=/dev/null NO_COLOR=1
  unset TMUX_PANE FZX_TMUX_PANE FZX_TOGGLES FZX_ORIGIN_PANE FZX_CAPTURE_SPLIT FZX_CAPTURE_FINGERS_CMD
  CAP="$FZX_REPO/modules/capture"
  export TEST_TMUX_BIN="$(command -v tmux)" TEST_TMUX_SOCKET="$BATS_TEST_TMPDIR/tmux.sock"
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/tmux" << 'STUB'
#!/usr/bin/env bash
exec "$TEST_TMUX_BIN" -S "$TEST_TMUX_SOCKET" "$@"
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/tmux"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  tmux -f /dev/null new-session -d -s cap -x 120 -y 10 'bash --noprofile --norc'
  tmux set-option -g history-limit 5000
  PANE="$(tmux display-message -p -t cap '#{pane_id}')"
  export TMUX_PANE="$PANE"
}

teardown() {
  tmux kill-server 2> /dev/null || :
}

# type a command into the pane and wait for its last line
fill() {
  local n
  tmux send-keys -t "${2:-$PANE}" "clear; $1; echo cap-done" Enter
  for n in {1..100}; do
    [[ "$(tmux capture-pane -p -J -S - -t "${2:-$PANE}")" == *$'\ncap-done'* ]] && return 0
    sleep 0.02
  done
  return 1
}
src() { FZX_MODE="$1" "$CAP/source.sh" "${@:2}"; }

@test "panes keep out of the user's history: an empty HISTFILE and SHELL_HISTORY=off" {
  local n out="$BATS_TEST_TMPDIR/hist"
  tmux send-keys -t "$PANE" "printf '%s|%s' \"[\$HISTFILE]\" \"\$SHELL_HISTORY\" > '$out'" Enter
  for n in {1..250}; do [ -s "$out" ] && break; sleep 0.02; done
  [ "$(cat "$out")" = "[]|off" ]
}

@test "menu: a summary per entry from the active pane, keyed by the pane and its output" {
  source "$CAP/manifest.sh"
  fill 'echo see https://example.com/a and /tmp/x.txt'
  run capture::summary capture:urls
  [ "$output" = "1 URL" ]
  run capture::summary capture:paths
  [[ "$output" =~ ^(1\ path|[1-9][0-9]+\ paths|[2-9]\ paths)$ ]]
  local k1 k2
  k1="$(capture::summary_key)"
  [[ "$k1" == "$PANE:"* ]]
  fill 'seq 30'
  k2="$(capture::summary_key)"
  [ "$k1" != "$k2" ]
  # under the menu's session the source still reads the pane (no session state of its own)
  fill 'echo https://example.com/b'
  FZX_SESSION=nope FZX_SESSION_DIR="$BATS_TEST_TMPDIR/nope" run capture::summary capture:urls
  [ "$output" = "$(capture::summary capture:urls)" ] && [ "$output" != "0 URLs" ] || false
}

@test "lines: the screen first, newest first, then the scrollback nearest first, each with its place" {
  fill "for i in \$(seq 1 30); do echo row-\$i; done"
  run src lines
  [ "$status" -eq 0 ]
  # the 10-line screen holds row-23..row-30, cap-done and the prompt; scrollback above it
  [[ "${lines[0]}" == *$'\t'"   vis  "* ]]
  local first_off
  first_off="$(printf '%s\n' "${lines[@]}" | grep -m1 -v $'\t   vis  ')"
  [[ "$first_off" == row-22$'\t'"    ↑1  row-22"$'\t'* ]]
  [[ "$output" == *row-1$'\t'"   ↑22  row-1"$'\t'* ]]
  # the screen lines come newest first
  local i30 i23
  i30="$(printf '%s\n' "${lines[@]}" | grep -n '^row-30' | cut -d: -f1)"
  i23="$(printf '%s\n' "${lines[@]}" | grep -n '^row-23' | cut -d: -f1)"
  ((i30 < i23))
  # the y field: 0 is the screen's top, the scrollback negative
  [[ "$output" == *row-22$'\t'*$'\t'-1* ]]
}

@test "visible toggle: the screen only; FZX_CAPTURE_LINES bounds the scrollback" {
  fill "for i in \$(seq 1 30); do echo row-\$i; done"
  FZX_TOGGLES=visible run src lines
  [[ "$output" == *row-30* && "$output" != *row-22* ]]
  FZX_CAPTURE_LINES=5 run src lines
  [[ "$output" == *row-18* && "$output" != *row-17$'\t'* ]]
}

@test "copy mode: the scrolled view is the screen, lines below it are marked down" {
  fill "for i in \$(seq 1 30); do echo row-\$i; done"
  tmux copy-mode -t "$PANE"
  tmux send-keys -t "$PANE" -X scroll-up
  tmux send-keys -t "$PANE" -X scroll-up
  tmux send-keys -t "$PANE" -X scroll-up
  run src lines
  [[ "$output" == *row-21$'\t'"   vis  "* ]]
  [[ "$output" == *cap-done$'\t'"    ↓"* ]]
  FZX_TOGGLES=visible run src lines
  [[ "$output" != *cap-done* ]]
}

@test "extraction: IPv6 with zones, prefixes, brackets and mapped IPv4; code, MACs, times and bad forms are not" {
  local out
  out="$(printf '0\tvis\t%s\n' \
    'inet6 fe80::1c2b:3cff:fe4d:5e6f/64 scope link' \
    'inet6 ::1/128 scope host' \
    'listen [2001:db8::42]:443 ok' \
    'full 2001:0db8:85a3:0000:0000:8a2e:0370:7334.' \
    'mapped ::ffff:192.168.1.10 and zone fe80::1%eth0' \
    'code fzx::cb std::vector a::b Foo::Bar ::' \
    'mac aa:bb:cc:dd:ee:ff time 12:30:45 fp 1:2:3:4:5:6:7:8:9' \
    'bad 2001:db8::1::2 12345::1 1:2:3:4:5:6:7::8:9 fe80::1/129' \
    'url http://[2001:db8::7]/x' |
    bash -c "source '$CAP/source.sh'; capture::extract ips" | cut -f1)"
  [ "$out" = "$(printf '%s\n' 'fe80::1c2b:3cff:fe4d:5e6f/64' '::1/128' '2001:db8::42' \
    '2001:0db8:85a3:0000:0000:8a2e:0370:7334' '192.168.1.10' '::ffff:192.168.1.10' 'fe80::1%eth0' \
    'fe80::1' '2001:db8::7')" ]
}

@test "extraction: urls with queries, paths with line numbers, hashes, valid ips, words; the nearest copy wins" {
  fill "printf '%s\n' 'https://example.test/a?q=1&b=2' '/tmp/with-file.txt:42' 'README.md' 'abcdef123456 192.168.1.3 999.2.3.4'; for i in \$(seq 1 15); do echo pad; done; echo https://example.test/a?q=1\&b=2"
  run src urls
  [ "$(printf '%s\n' "${lines[@]}" | grep -c '^https://example.test/a?q=1&b=2')" -eq 1 ]
  [[ "$output" == 'https://example.test/a?q=1&b=2'$'\t'"   vis  "* ]]
  run src paths
  [[ "$output" == *'/tmp/with-file.txt:42'$'\t'* && "$output" == *'README.md'$'\t'* ]]
  run src hashes
  [[ "$output" == *'abcdef123456'$'\t'* ]]
  run src ips
  [[ "$output" == *'192.168.1.3'$'\t'* && "$output" != *'999.2.3.4'* ]]
  run src words
  [[ "$output" == *'cap-done'$'\t'* ]]
}

@test "other panes: alt-. moves to the window's next pane, remembered for the session; the header follows" {
  local other
  other="$(tmux split-window -d -t cap -P -F '#{pane_id}' 'bash --noprofile --norc')"
  fill "echo only-in-other" "$other"
  load_libs log session
  fzx::session_create capture "$CAP"
  run "$FZX" _cb transform pane next --
  [[ "$output" == 'transform-header('*'_cb transform header --)+'*'reload('* ]]
  [ "$(cat "$FZX_SESSION_DIR/state/capture_pane")" = "$other" ]
  run src lines
  [[ "$output" == *only-in-other* ]]
  run "$FZX" _cb transform header --
  [[ "$output" == "pane 2/2  $other  bash  "*" lines, "*" on screen  ·  alt-. alt-, other panes" ]]
  # and back, wrapping
  run "$FZX" _cb transform pane next --
  [ "$(cat "$FZX_SESSION_DIR/state/capture_pane")" = "$PANE" ]
}

@test "paste: literal, bracketed, into the origin pane, no Enter; the private buffer is gone" {
  run "$CAP/actions.sh" paste --pane "$PANE" -- 'one $(touch SHOULD_NOT_EXIST)' 'two'
  [ "$status" -eq 0 ]
  wait_pane "$PANE" 'one $(touch SHOULD_NOT_EXIST)'
  [[ "$(tmux capture-pane -p -t "$PANE")" == *'one $(touch SHOULD_NOT_EXIST)'* ]]
  [ ! -e SHOULD_NOT_EXIST ]
  [ -z "$(tmux list-buffers -F '#{buffer_name}' | grep fzx-capture)" ]
}

@test "open: urls mode hands each URL to xdg-open; other modes refuse" {
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" >> "$BATS_TEST_TMPDIR/open.calls"\n' > "$BATS_TEST_TMPDIR/bin/xdg-open"
  chmod +x "$BATS_TEST_TMPDIR/bin/xdg-open"
  FZX_MODE=urls run "$CAP/actions.sh" open --pane "$PANE" -- 'https://a.test/x?q=1&b=2' 'file:///tmp/y'
  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/open.calls")" = $'https://a.test/x?q=1&b=2\nfile:///tmp/y' ]
  FZX_MODE=paths run "$CAP/actions.sh" open --pane "$PANE" -- /tmp/z
  [ "$status" -eq 2 ] && [[ "$output" == *'open applies to urls'* ]] || false
  [ "$(wc -l < "$BATS_TEST_TMPDIR/open.calls")" -eq 2 ]
}

@test "edit: the values edited in \$EDITOR, then pasted; emptied pastes nothing" {
  printf '#!/usr/bin/env bash\n[ -n "$ED_EMPTY" ] && : > "${@: -1}" || sed -i s/one/EDITED/ "${@: -1}"\n' > "$BATS_TEST_TMPDIR/ed"
  chmod +x "$BATS_TEST_TMPDIR/ed"
  export VISUAL="$BATS_TEST_TMPDIR/ed" FZX_TTY=/dev/null
  run "$CAP/actions.sh" edit --pane "$PANE" -- 'one' 'two'
  [ "$status" -eq 0 ]
  wait_pane "$PANE" EDITED
  [[ "$(tmux capture-pane -p -t "$PANE")" == *'EDITED'* ]]
  tmux send-keys -t "$PANE" C-u
  ED_EMPTY=1 run "$CAP/actions.sh" edit --pane "$PANE" -- 'gone'
  [ "$status" -eq 0 ]
  # a marker typed after it: tmux takes input in order, so a paste would show before the marker does
  tmux send-keys -t "$PANE" -l MARKER
  wait_pane "$PANE" MARKER
  [[ "$(tmux capture-pane -p -t "$PANE")" != *'gone'* ]]
  tmux send-keys -t "$PANE" C-u
  [ -z "$(tmux list-buffers -F '#{buffer_name}' | grep fzx-)" ]
}

@test "preview: where the value is and the lines around it, the hit's line marked" {
  fill "for i in \$(seq 1 30); do echo row-\$i; done"
  local y
  y="$(src lines | grep '^row-5'$'\t' | cut -f3)"
  run "$CAP/preview.sh" --pane "$PANE" -- row-5 "$y"
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "$PANE in bash, 18 lines above the screen" ]]
  [[ "$output" == *$'\n'"▶ row-5"$'\n'* && "$output" == *"  row-4"* ]]
}

@test "preview: a value with backslashes is found on its line" {
  fill "printf '%s\\n' one 'C:\\new\\temp' two"
  local y
  y="$(src lines | grep -F '\new' | tail -1 | cut -f3)"
  run "$CAP/preview.sh" --pane "$PANE" -- 'C:\new\temp' "$((y + 1))"
  [[ "$output" == *$'\n▶ '*'C:\new\temp'* ]]
}

@test "menu: an empty list counts none, not its note" {
  source "$CAP/manifest.sh"
  fill 'echo x'
  run capture::summary capture:emails
  [ "$output" = "0 addresses" ]
}

@test "under fzx: header, pane keys, paste and copy bound; the tmux module no longer captures" {
  stub_fzf
  run "$FZX" -m capture:urls --pane "$PANE"
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --header=pane 1/1  $PANE  bash  "*"10 on screen "* ]]
  [[ "$(fzf_bind alt-.)" == *'_cb transform pane next --pane '* ]]
  # paste reports in the footer (notify): the pane it went to is hidden behind fzx
  [[ "$(fzf_bind alt-V)" == *'_cb notify paste --pane '* ]]
  [[ "$(fzf_bind alt-O)" == *'_cb notify open --pane '* ]]
  [[ "$(fzf_bind ctrl-e)" == *'execute('*'_cb action edit --pane '* ]]
  [[ "$(fzf_bind ctrl-y)" == *'builtin copy {+s1}'* || "$(fzf_bind ctrl-y)" == *'copy'*'{+s1}'* ]]
  run "$FZX" -m tmux:urls
  [ "$status" -ne 0 ] || [[ "$(cat "$BATS_TEST_TMPDIR/fzf.mode" 2> /dev/null)" != urls ]]
}


@test "snapshot: under fzx the origin pane is read as it was before fzf started; other panes live" {
  fill "echo before-fzf"
  load_libs log session
  fzx::session_create capture "$CAP"
  run bash -c "source '$FZX_REPO/lib/core.sh'; fzx::require log config session; source '$CAP/source.sh'; capture::args; capture::snapshot"
  [ -f "$FZX_SESSION_DIR/state/capture_snapshot" ]
  # the pane changes afterwards (fzf drawing over it): the list still shows what was there
  fill "echo after-fzf"
  run src lines
  [[ "$output" == *before-fzf* && "$output" != *after-fzf* ]]
  # the preview reads the snapshot too
  local y
  y="$(printf '%s\n' "$output" | grep '^before-fzf'$'\t' | cut -f3)"
  run "$CAP/preview.sh" -- before-fzf "$y"
  [[ "$output" == *"▶ before-fzf"* ]]
}

# extract <kind> <line...>: the values of a kind in the lines
extract() {
  printf '0\tvis\t%s\n' "${@:2}" | bash -c "source '$CAP/source.sh'; capture::extract '$1'" | cut -f1
}

@test "extraction: quoted strings, not the apostrophes of words" {
  run extract quoted "say \"hello there\" and 'one two' or \`cmd -x\`" "don't say it isn't 'so'" 'empty "" x'
  [ "$output" = $'hello there\none two\ncmd -x\nso' ]
}

@test "extraction: emails, not user@host:path; git remotes" {
  run extract emails 'From: A B <a.b+c@mail.example.org>, x@y.co.' 'git@github.com:me/repo.git https://me@host.com/x'
  [ "$output" = $'a.b+c@mail.example.org\nx@y.co' ]
  run extract remotes 'origin git@github.com:me/repo.git (fetch)' 'up https://github.com/you/repo (push)' \
    'see https://example.com/page and https://host/a/b.git.' 'ssh://git@host/x me@host:/tmp/file'
  [ "$output" = $'git@github.com:me/repo.git\nhttps://github.com/you/repo\nhttps://host/a/b.git\nssh://git@host/x' ]
}

@test "commands: what follows a prompt, without the right-hand one; FZX_CAPTURE_PROMPT is the prompt" {
  fill "printf '%s\n' '❯ git status' '╰─❯ ls -la                pts/19 ─╯' 'me@host:~/x\$ make  all' '❯ ' 'not a command'"
  run bash -c "FZX_MODE=commands '$CAP/source.sh' | cut -f1"
  [[ "$output" == *$'make  all\nls -la\ngit status'* && "$output" != *"not a command"* ]]
  run bash -c "FZX_CAPTURE_PROMPT='^not a ' FZX_MODE=commands '$CAP/source.sh' | cut -f1"
  [ "$output" = command ]
}

@test "patterns: a kind of the user's is a mode of its own" {
  mkdir -p "$FZX_CONFIG_DIR/modules/capture"
  printf '%s\n' "FZX_CAPTURE_PATTERNS[tickets]='[A-Z]+-[0-9]+\\b?'" "FZX_CAPTURE_PATTERNS[lines]='x'" > "$FZX_CONFIG_DIR/modules/capture/config.sh"
  sed -i 's/\\b?//' "$FZX_CONFIG_DIR/modules/capture/config.sh"
  run "$CAP/components.tsv"
  [[ "$output" == *$'mode\ttickets\t-\t'* ]]
  [ "$(grep -c $'^mode *\t*lines' <<< "$output")" -eq 1 ]
  fill "echo fixes ABC-12 and XY-7"
  run bash -c "FZX_MODE=tickets '$CAP/source.sh' | cut -f1"
  [[ "$output" == *ABC-12* && "$output" == *XY-7* ]]
  FZX_MODE=nope run "$CAP/source.sh"
  [ "$status" -eq 2 ]
}

@test "scope: alt-s reads the whole window, then the session, each row with its pane; paste stays with the origin" {
  local other win
  other="$(tmux split-window -d -t cap -P -F '#{pane_id}' 'bash --noprofile --norc')"
  win="$(tmux new-window -d -t cap -P -F '#{pane_id}' 'bash --noprofile --norc')"
  fill 'echo in-origin' && fill 'echo in-other' "$other" && fill 'echo in-window' "$win"
  load_libs log session
  fzx::session_create capture "$CAP"
  run src lines
  [[ "$output" == *$'in-origin\t'* && "$output" != *$'in-other\t'* ]]
  run "$FZX" _cb transform scope --
  [[ "$output" == 'transform-header('*'reload('* ]]
  [ "$(cat "$FZX_SESSION_DIR/state/capture_scope")" = window ]
  run src lines
  [[ "$output" == *$'\nin-other\t'*'.1 bash'*$'\t'"$other"* && "$output" != *$'\nin-window\t'* ]]
  # a value in both is listed once, at the pane read first
  [ "$(grep -c '^cap-done'$'\t' <<< "$output")" -eq 1 ]
  [[ "$(grep '^cap-done'$'\t' <<< "$output")" == *$'\t'"$PANE" ]]
  run "$FZX" _cb transform header --
  [[ "$output" == "every pane of the window (2)"* ]]
  run "$FZX" _cb transform scope --
  run src lines
  [[ "$output" == *$'\nin-window\t'*$'\t'"$win"* && "$output" == *$'\nin-other\t'* ]]
  # the preview reads the row's pane
  local y
  y="$(grep '^in-window'$'\t' <<< "$output" | cut -f3)"
  run "$CAP/preview.sh" -- in-window "$y" "$win"
  [[ "$output" == "$win in bash"*"▶ in-window"* ]]
  run "$FZX" _cb transform scope --
  [ "$(cat "$FZX_SESSION_DIR/state/capture_scope")" = pane ]
}

@test "snapshot: read anew on a reload in a popup, where fzf does not draw over the pane" {
  fill "echo first-text"
  load_libs log session
  fzx::session_create capture "$CAP"
  cap() { bash -c "source '$FZX_REPO/lib/core.sh'; fzx::require log config session; source '$CAP/source.sh'; capture::args; $1"; }
  cap capture::snapshot
  fill "echo second-text"
  fzx::state_set placement popup
  run src lines
  [[ "$output" == *second-text* ]]
}

# a tmux-fingers whose `matches` prints FINGERS_ROWS, and whose show-match is logged
stub_fingers() {
  export FZX_CAPTURE_FINGERS_CMD="$BATS_TEST_TMPDIR/bin/tmux-fingers"
  cat > "$FZX_CAPTURE_FINGERS_CMD" << STUB
#!/bin/sh
case "\$1" in
  matches) cat "$BATS_TEST_TMPDIR/rows" ;;
  show-match) shift; tmux copy-mode -t "\$1"; echo "\$*" >> "$BATS_TEST_TMPDIR/shown" ;;
  *) echo "  matches  lists the matches" ;;
esac
STUB
  chmod +x "$FZX_CAPTURE_FINGERS_CMD"
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' 2 5 8 0 ip 10.1.2.3 40 0 3 38 sha abc 41 0 3 39 sha abc > "$BATS_TEST_TMPDIR/rows"
}
wait_until() {
  local n
  for n in {1..150}; do "$@" && return 0; sleep 0.02; done
  return 1
}
in_mode() { [[ "$(tmux display-message -p -t "$PANE" '#{pane_in_mode}')" == "$1" ]]; }
shown_last() { [[ "$(tail -n 1 "$BATS_TEST_TMPDIR/shown" 2> /dev/null)" == "$1" ]]; }

@test "fingers: every match with how many lines up it is and its pattern; visible: the screen's" {
  stub_fingers
  run src fingers --pane "$PANE"
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 3 ]
  [ "${lines[0]}" = $'10.1.2.3\t↑0     ip              10.1.2.3\t7\t'"$PANE"$'\t2\t5\t8' ]
  [[ "${lines[1]}" == $'abc\t↑38    sha'*$'\t-31\t'"$PANE"$'\t40\t0\t3' ]]
  FZX_TOGGLES=visible run src fingers --pane "$PANE"
  [ "${#lines[@]}" -eq 1 ]
}

@test "fingers: without a tmux-fingers that lists matches it says so" {
  FZX_CAPTURE_FINGERS_CMD=/nonexistent run src fingers --pane "$PANE"
  [ "$status" -eq 2 ]
  [[ "$output" == *"needs tmux-fingers 2.11.0"* ]]
}

@test "fingers: over the pane it moves to a split, in a split the pane follows; enter stays" {
  stub_fzf
  stub_fingers
  run "$FZX" -m capture:fingers --pane "$PANE"
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *"start:+transform("*"_cb transform split --pane "* ]]
  [[ " ${FZF_ARGS[*]} " != *"focus:+execute-silent(echo"* ]]
  FZX_CAPTURE_SPLIT=1 run "$FZX" -m capture:fingers --pane "$PANE"
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *"focus:+execute-silent(echo {4} {5} {6} {7} > "* ]]
  [[ " ${FZF_ARGS[*]} " != *"transform split"* ]]
  [[ "$(fzf_bind enter)" == *"transform stay {4} {5} {6} {7}"* ]]
}

@test "fingers: the split is made under the pane, with fzx in it" {
  stub_fingers
  printf '#!/bin/sh\necho "$FZX_CAPTURE_SPLIT $FZX_ORIGIN_PANE $*" > "%s/split"; sleep 5\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/fzx-stub"
  chmod +x "$BATS_TEST_TMPDIR/bin/fzx-stub"
  run bash -c "source '$CAP/../../lib/core.sh'; FZX_BIN='$BATS_TEST_TMPDIR/bin/fzx-stub'; source '$CAP/actions.sh'; capture::transform split --pane '$PANE' --"
  [ "$output" = abort ]
  wait_until test -s "$BATS_TEST_TMPDIR/split"
  [ "$(cat "$BATS_TEST_TMPDIR/split")" = "1 $PANE -m capture:fingers --pane $PANE" ]
  [ "$(tmux list-panes -t "$PANE" | wc -l)" -eq 2 ]
}

@test "fingers: the pane shows the last focused match, and leaves copy mode at the end" {
  stub_fingers
  load_libs log session
  fzx::session_create capture "$CAP"
  follow() { bash -c "source '$FZX_REPO/lib/core.sh'; fzx::require log config session; source '$CAP/source.sh'; capture::follow" & }
  local state="$FZX_SESSION_DIR/state"
  follow
  echo "$PANE 2 5 8" > "$state/capture_focus"
  wait_until shown_last "$PANE 2 5 8"
  echo "$PANE 40 0 3" > "$state/capture_focus"
  wait_until shown_last "$PANE 40 0 3"
  wait_until in_mode 1
  kill -TERM $!
  wait_until in_mode 0
}

@test "fingers: in copy mode already, the pane is left in it" {
  stub_fingers
  load_libs log session
  fzx::session_create capture "$CAP"
  tmux copy-mode -t "$PANE"
  bash -c "source '$FZX_REPO/lib/core.sh'; fzx::require log config session; source '$CAP/source.sh'; capture::follow" &
  echo "$PANE 2 5 8" > "$FZX_SESSION_DIR/state/capture_focus"
  wait_until shown_last "$PANE 2 5 8"
  kill -TERM $!
  wait $! || :
  in_mode 1
}

@test "in a popup, the pane it was opened from is read, not the popup's own" {
  fill 'echo see https://example.com/origin'
  TMUX_PANE=%99 FZX_ORIGIN_PANE="$PANE" run src urls
  [ "$status" -eq 0 ]
  [[ "$output" == *https://example.com/origin* ]]
}

@test "fingers: enter ends the job that follows the list and leaves the pane at the match" {
  stub_fingers
  load_libs log session
  fzx::session_create capture "$CAP"
  export FZX_SESSION FZX_SESSION_DIR FZX_CAPTURE_SPLIT=1
  bash -c "source '$FZX_REPO/lib/core.sh'; fzx::require log config session; source '$CAP/source.sh'; FZX_MODULE=capture FZX_MODULE_DIR='$CAP' FZX_BIN='$FZX' capture::follow_start"
  echo "$PANE 40 0 3" > "$FZX_SESSION_DIR/state/capture_focus"
  wait_until shown_last "$PANE 40 0 3"
  local job
  job="$(cat "$FZX_SESSION_DIR/state/bg_pgid")"
  run bash -c "source '$FZX_REPO/lib/core.sh'; fzx::require log config session; source '$CAP/actions.sh'; capture::transform stay '$PANE' 2 5 8"
  [ "$output" = abort ]
  ! kill -0 -- "-$job" 2> /dev/null
  in_mode 1
  shown_last "$PANE 2 5 8"
}

@test "glyphs fzf and the terminal count differently are gone from the shown value and the preview, kept in the copied one" {
  # a heart with its emoji presentation selector, and a family joined by zero-width joiners. What the pane keeps
  # of them depends on tmux's version: every expectation comes from its own text
  fill "printf 'heart-\\xe2\\x9d\\xa4\\xef\\xb8\\x8f\\nfam-\\xf0\\x9f\\x91\\xa8\\xe2\\x80\\x8d\\xf0\\x9f\\x91\\xa9\\n'"
  local name row raw plain y
  for name in heart fam; do
    row="$(NO_COLOR=1 src lines | grep "^$name-")"
    raw="$(tmux capture-pane -p -J -t "$PANE" | grep "^$name-" | head -1)"
    plain="$(LC_ALL=C sed 's/\xef\xb8[\x8e\x8f]//g; s/\xe2\x80\x8d//g' <<< "$raw")"
    [ "$(cut -f1 <<< "$row")" = "$raw" ]
    [[ "$(cut -f2 <<< "$row")" == *"$plain" ]]
    [[ "$(cut -f2 <<< "$row")" != *$'\xef\xb8\x8f'* && "$(cut -f2 <<< "$row")" != *$'\xe2\x80\x8d'* ]]
  done
  y="$(cut -f3 <<< "$row")"
  run "$CAP/preview.sh" --pane "$PANE" -- "$(cut -f1 <<< "$row")" "$y"
  [ "$status" -eq 0 ]
  [[ "$output" == *heart-* && "$output" != *$'\xef\xb8\x8f'* && "$output" != *$'\xe2\x80\x8d'* ]]
}

@test "preview: another pane's hit is marked by the lines the list read, wrapped ones counted as it counts them" {
  local other n hit
  other="$(tmux new-window -d -P -F '#{pane_id}' 'bash --noprofile --norc')"
  # two wrapped lines above, and the same value on lines one apart: a count by screen rows lands on another of them
  fill "printf 'w%.0s' {1..500}; echo; printf 'v%.0s' {1..500}; echo; for i in 1 2 3 4 5 6; do echo same-\$i https://example.com/p; done" "$other"
  export FZX_SESSION=s FZX_SESSION_DIR="$BATS_TEST_TMPDIR/s" FZX_ORIGIN_PANE="$PANE"
  mkdir -p "$FZX_SESSION_DIR/state"
  printf '%s' "$other" > "$FZX_SESSION_DIR/state/capture_pane"
  run src urls
  [ -s "$FZX_SESSION_DIR/capture/${other#%}" ]
  for n in 1 4; do
    hit="$(awk -F'\t' -v w="same-$n " 'index($3, w) == 1 { print $1; exit }' "$FZX_SESSION_DIR/capture/${other#%}")"
    [ -n "$hit" ]
    FZX_MODE=urls run "$CAP/preview.sh" -- https://example.com/p "$hit" "$other"
    [[ "$output" == *"▶ same-$n https"* ]]
  done
}

@test "extraction: a url keeps the closing bracket that opened in it, and loses the sentence's" {
  local out
  out="$(printf '0\tvis\t%s\n' 'see https://a.test/Foo_(bar)' '(https://a.test/Foo_(baz)).' '(https://a.test/plain), ok' \
    '[x](https://a.test/md)' 'https://a.test/q[1]' '{https://a.test/b}!' |
    bash -c "source '$CAP/source.sh'; capture::extract urls" | cut -f1)"
  [ "$out" = "$(printf 'https://a.test/%s\n' 'Foo_(bar)' 'Foo_(baz)' plain md 'q[1]' b)" ]
}

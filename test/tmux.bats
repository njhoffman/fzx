#!/usr/bin/env bats
# Integration tests use a private server and an empty config; never the user's tmux server.
load test_helper

TMUX_MOD_NAME=tmux
load tmux_server

@test "a server an interrupted run left (its test directory gone) is ended by the next run; others are not" {
  local dir="$BATS_RUN_TMPDIR/test/99999" keep="$BATS_RUN_TMPDIR/test/99998" pid other i
  mkdir -p "$dir" "$keep"
  "$TEST_TMUX_BIN" -S "$dir/tmux.sock" -f /dev/null new-session -d -s left 'sleep 300'
  "$TEST_TMUX_BIN" -S "$keep/tmux.sock" -f /dev/null new-session -d -s kept 'sleep 300'
  pid="$("$TEST_TMUX_BIN" -S "$dir/tmux.sock" display-message -p '#{pid}')"
  other="$("$TEST_TMUX_BIN" -S "$keep/tmux.sock" display-message -p '#{pid}')"
  rm -rf "$dir"
  setup_file
  for i in $(seq 30); do kill -0 "$pid" 2> /dev/null || break; sleep 0.1; done
  ! kill -0 "$pid" 2> /dev/null || false
  # a server whose socket is still there is a running test's
  kill -0 "$other"
  "$TEST_TMUX_BIN" -S "$keep/tmux.sock" kill-server
}

@test "tmux: sessions, windows and panes use stable IDs across rename" {
  run src sessions
  [ "$status" -eq 0 ]
  [[ "$output" == *$'$0\tfirst '* && "$output" == *"$SECOND"$'\tsecond '* ]] || { printf '%s\n' "$output"; return 1; }
  run src windows
  [[ "$output" == *$'$0:@0\tfirst:'* ]]
  run src panes
  [[ "$output" == *"$PANE"$'\tfirst:'* ]]
  tmux rename-session -t '$0' 'name with spaces'
  run src sessions
  [[ "$output" == *$'$0\tname with spaces '* ]]
}

@test "tmux: sessions, windows and panes sort by tmux's order, last activity or name; the age shows, the sorted column underlined" {
  run src sessions
  [[ "${lines[0]}" =~ $'\t'.*\ \ [0-9]+[smhd]$'\t' ]] || { printf '%s\n' "$output"; return 1; }
  ! grep -q $'\e\[4m' "$BATS_TEST_TMPDIR/src.out" || false
  tmux rename-session -t '$0' zeta
  FZX_SORT=name run src sessions
  [[ "${lines[0]}" == *$'\tsecond '* && "${lines[1]}" == *$'\tzeta '* ]]
  grep -q $'\e\[4m\e\[[0-9;:]*msecond' "$BATS_TEST_TMPDIR/src.out"
  FZX_SORT=recent run src windows
  grep -q $'\e\[4m\e\[[0-9;:]*m[0-9]*[smhd]\e' "$BATS_TEST_TMPDIR/src.out"
}

@test "tmux: a header row (FZX_SORTED_SHOW=header) over aligned sessions, the sorted column marked, the rows plain" {
  tmux rename-session -t '$0' a-long-session-name
  FZX_SORTED_SHOW=header FZX_SORT_HEADER=1 FZX_SORT=name FZX_SORTED_ARROWS='^ v' run src sessions
  [[ "${lines[0]}" == $'\tSESSION^'*'DETAILS'*'ACTIVITY'$'\t{}\t' ]]
  grep -q $'^\t\e\[1;38;5;45mSESSION^\e\[0m' "$BATS_TEST_TMPDIR/src.out"
  ! grep -q $'\e\[4m' "$BATS_TEST_TMPDIR/src.out" || false
  # the details start under DETAILS on every row
  local head="${lines[0]#$'\t'}" i col
  col="${head%%DETAILS*}"
  for ((i = 1; i < ${#lines[@]}; i++)); do
    local row="${lines[i]#*$'\t'}"
    [[ "${row:${#col}:1}" =~ [0-9] && "${row:${#col}-1:1}" == " " ]]
  done
  # order: nothing marked
  FZX_SORTED_SHOW=header FZX_SORT_HEADER=1 FZX_SORT=order run src windows
  [[ "${lines[0]}" == $'\tWINDOW '*DETAILS*'ACTIVITY'$'\t{}\t' ]]
  ! grep -q '38;5;45' "$BATS_TEST_TMPDIR/src.out" || false
}

@test "tmux: color stays in display fields and metadata never changes accepted IDs" {
  local mode line id display metadata
  tmux set-buffer -b one text
  for mode in sessions windows panes buffers; do
    FZX_MODE="$mode" "$TMUX_MOD/source.sh" > "$BATS_TEST_TMPDIR/color.out"
    IFS=$'\t' read -r id display metadata _ < "$BATS_TEST_TMPDIR/color.out"
    [[ "$id" != *$'\e'* ]]
    [[ "$display" == *$'\e['* ]]
    jq -e 'type == "object"' <<< "$metadata" > /dev/null
  done
}

@test "tmux: cycle sessions with prefix matching and call configured alias helpers" {
  export TEST_TMUX_SWITCH_LOG="$BATS_TEST_TMPDIR/switch"
  tmux rename-session -t first group-one
  tmux rename-session -t second group-two
  TMUX=fake run act sessions next-session --prefix group- --
  [ "$status" -eq 0 ]
  [ "$(tail -n1 "$TEST_TMUX_SWITCH_LOG")" = "$SECOND" ]
  TMUX=fake run act sessions prev-session --prefix group- --
  [ "$status" -eq 0 ]
  [ "$(tail -n1 "$TEST_TMUX_SWITCH_LOG")" = "$SECOND" ]
  run src sessions --prefix group-two
  [[ "$output" == "$SECOND"$'\t'* && "$output" != *group-one* ]]
  export FZX_TMUX_HELPERS="$BATS_TEST_TMPDIR/helpers" HELPER_LOG="$BATS_TEST_TMPDIR/helper.log"
  mkdir -p "$FZX_TMUX_HELPERS"
  local helper
  for helper in apply-theme popup-shell nvim-layout; do
    cat > "$FZX_TMUX_HELPERS/$helper.sh" <<'HELPER'
#!/usr/bin/env bash
printf '%s\n' "${0##*/}" "$@" >> "$HELPER_LOG"
HELPER
    chmod +x "$FZX_TMUX_HELPERS/$helper.sh"
  done
  act sessions theme-float -- "$SECOND"
  [ "$(cat "$HELPER_LOG")" = $'apply-theme.sh\n'"$SECOND"$'\nfloat' ]
  : > "$HELPER_LOG"
  act sessions theme-main -- "$SECOND"
  [ "$(cat "$HELPER_LOG")" = $'apply-theme.sh\n'"$SECOND"$'\nmain' ]
  act sessions nvim-layout --
  [[ "$(cat "$HELPER_LOG")" == *'nvim-layout.sh'* ]]
}

@test "tmux: scratch attaches the float-scratch session in a floating pane where tmux has new-pane, else the popup helper" {
  export FZX_TMUX_HELPERS="$BATS_TEST_TMPDIR/helpers" HELPER_LOG="$BATS_TEST_TMPDIR/helper.log"
  mkdir -p "$FZX_TMUX_HELPERS"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "${0##*/}" >> "$HELPER_LOG"\n' > "$FZX_TMUX_HELPERS/popup-shell.sh"
  chmod +x "$FZX_TMUX_HELPERS/popup-shell.sh"
  # tmux 3.4 answers list-commands for an unknown command with nothing, successfully
  if [[ "$(tmux list-commands new-pane 2> /dev/null)" != new-pane* ]]; then
    act sessions scratch --
    [ "$(cat "$HELPER_LOG")" = popup-shell.sh ]
    return
  fi
  act sessions scratch --
  [ ! -e "$HELPER_LOG" ]
  tmux has-session -t '=float-scratch:'
  [ "$(tmux show-options -v -t '=float-scratch:' status)" = off ]
  run tmux list-panes -t first -F '#{pane_floating_flag} #{pane_modal_flag} #{pane_title}'
  [[ "$output" == *"1 0  scratch "* ]]
  # the pane mode lists it as floating
  run src panes
  [[ "$output" == *"  floating  "* && "$output" != *"  modal  "* ]]
  # a modal pane (a floating one too) says modal
  tmux new-pane -O -t first 'sleep 60'
  run src panes
  [[ "$output" == *"  modal  "* ]]
}

@test "tmux: buffers preview exact contents and delete by name" {
  printf 'literal $HOME; "quotes"\nsecond line' | tmux load-buffer -b 'named buffer' -
  run src buffers
  [[ "$output" == 'named buffer'$'\t'* ]]
  FZX_MODE=buffers run "$TMUX_MOD/preview.sh" -- 'named buffer' ''
  [ "$output" = $'literal $HOME; "quotes"\nsecond line' ]
  run act buffers kill -- 'named buffer'
  [ "$status" -eq 0 ]
  NO_COLOR=1 run src buffers
  [ "$output" = $'\tno paste buffers: tmux keeps one for each copy' ]
}

@test "tmux: buffers edit pastes the edited buffers into the origin pane through a private buffer" {
  printf 'echo one' | tmux load-buffer -b b1 -
  printf ' two' | tmux load-buffer -b b2 -
  printf '#!/usr/bin/env bash\nsed -i s/one/EDITED/ "${@: -1}"\n' > "$BATS_TEST_TMPDIR/ed"
  chmod +x "$BATS_TEST_TMPDIR/ed"
  VISUAL="$BATS_TEST_TMPDIR/ed" FZX_TTY=/dev/null run act buffers edit --pane "$PANE" -- b1 b2
  [ "$status" -eq 0 ]
  wait_pane "$PANE" 'echo EDITED two'
  [[ "$(tmux capture-pane -p -t "$PANE")" == *'echo EDITED two'* ]]
  [ "$(tmux list-buffers -F '#{buffer_name}' | sort | tr '\n' ' ')" = 'b1 b2 ' ]
  # other modes do nothing
  VISUAL=false FZX_TTY=/dev/null run act sessions edit -- "$SECOND"
  [ "$status" -eq 0 ]
}

@test "tmux: rename and move retain spaces and stable targets" {
  source "$TMUX_MOD/actions.sh" || :
  tmux::ask() { printf -v "$2" '%s' "$ANSWER"; }
  export FZX_MODE=windows
  ANSWER='window with spaces'
  tmux::action rename -- '@0'
  [ "$(tmux display-message -p -t '@0' '#{window_name}')" = "$ANSWER" ]
  ANSWER="$SECOND"
  tmux::action move -- '@0'
  [ "$(tmux display-message -p -t '@0' '#{session_id}')" = "$SECOND" ]
}

@test "tmux: link, swap and mark operate on selected objects" {
  source "$TMUX_MOD/actions.sh" || :
  tmux::ask() { printf -v "$2" '%s' "$ANSWER"; }
  FZX_MODE=windows ANSWER="$SECOND" tmux::action link -- '@0'
  [[ "$(tmux list-windows -t "$SECOND" -F '#{window_id}')" == *'@0'* ]]
  [ "$(tmux display-message -p -t "$SECOND:@0" '#{session_id}')" = "$SECOND" ]
  FZX_MODE=windows ANSWER='@1' tmux::action swap -- '@0'
  FZX_MODE=panes tmux::action mark -- "$PANE"
  [ "$(tmux display-message -p -t "$PANE" '#{pane_marked}')" = 1 ]
}

@test "tmux: move, swap and link take targets as the screen shows them (names), ids too; a name that is no target is refused" {
  source "$TMUX_MOD/actions.sh" || :
  tmux::ask() { printf -v "$2" '%s' "$ANSWER"; }
  local w p
  w="$(tmux new-window -d -P -F '#{window_id}' -t "$SECOND" 'sleep 600')"
  # a window moved into the second session by its name, at an index no window has yet
  FZX_MODE=windows ANSWER='second:7' tmux::action move -- "$w"
  [ "$(tmux display-message -p -t "$w" '#{session_name}:#{window_index}')" = second:7 ]
  # a prefix of a name is no target: nothing moves
  w="$(tmux new-window -d -P -F '#{window_id}' -t "$SECOND" 'sleep 600')"
  FZX_MODE=windows ANSWER='seco' run tmux::action move -- "$w"
  [ "$status" -eq 2 ]
  [[ "$output" == *'no such session: seco'* ]]
  [ "$(tmux display-message -p -t "$w" '#{session_name}')" = second ]
  # link by name; swap two windows by SESSION:INDEX
  FZX_MODE=windows ANSWER="$(tmux display-message -p -t "$PANE" '#{session_name}')" tmux::action link -- "$w"
  [[ "$(tmux list-windows -t "$PANE" -F '#{window_id}')" == *"$w"* ]]
  FZX_MODE=windows ANSWER='second:7' tmux::action swap -- "$w"
  [ "$(tmux display-message -p -t second:7 '#{window_id}')" = "$w" ]
  # a pane moved by SESSION:WINDOW.PANE
  p="$(tmux split-window -d -P -F '#{pane_id}' -t second:7 'sleep 600')"
  FZX_MODE=panes ANSWER="$(tmux display-message -p -t "$PANE" '#{session_name}:#{window_index}.#{pane_index}')" tmux::action move -- "$p"
  [ "$(tmux display-message -p -t "$p" '#{window_id}')" = "$(tmux display-message -p -t "$PANE" '#{window_id}')" ]
}

@test "tmux: live fzf opens the capture module on a pane and uses Escape to return and quit" {
  command -v fzf > /dev/null || skip "fzf not installed"
  local picker state sid root n
  printf -v picker '%q -m tmux:panes --pane %q' "$FZX" "$PANE"
  tmux new-window -d -n picker "$picker"
  for n in {1..60}; do
    state="$("$FZX" debug state 2>/dev/null)" || :
    [[ "$state" == *'first:'* ]] && break
    sleep 0.05
  done
  [[ "$state" == *'first:'* ]] || { tmux capture-pane -p -t picker; return 1; }
  "$FZX" debug send 'change-query(first:)+first'
  for n in {1..60}; do
    state="$("$FZX" debug state 2>/dev/null)" || :
    # progress 100: the matches (and the row ctrl-o takes) are this query's
    [[ "$(printf '%s' "$state" | jq -r '"\(.query) \(.progress // 100)"')" == 'first: 100' ]] && break
    sleep 0.05
  done
  "$FZX" debug send 'trigger(ctrl-o)'
  for n in {1..60}; do
    for sid in "$FZX_RUNTIME_DIR"/sessions/*; do
      [[ -f "$sid/meta/module" && -f "$sid/state/mode" && "$(cat "$sid/meta/module")" == capture &&
        "$(cat "$sid/state/mode")" == lines ]] && break 2
    done
    sleep 0.05
  done
  [ "$(cat "$sid/state/mode")" = lines ]
  for n in {1..60}; do
    "$FZX" debug state "${sid##*/}" >/dev/null 2>&1 && break
    sleep 0.05
  done
  "$FZX" debug send 'trigger(alt-0)' "${sid##*/}" || { cat "$LOG"; return 1; }
  for n in {1..60}; do
    [[ "$(cat "$sid/state/mode")" == urls ]] && break
    sleep 0.05
  done
  [ "$(cat "$sid/state/mode")" = urls ]
  root="$(cat "$sid/meta/root")"
  "$FZX" debug send 'trigger(esc)' "${sid##*/}"
  for n in {1..60}; do
    state="$("$FZX" debug state "$root" 2>/dev/null)" || :
    [[ "$(printf '%s' "$state" | jq -r .query)" == first: ]] && break
    sleep 0.05
  done
  [ "$(printf '%s' "$state" | jq -r .query)" = first: ] || { printf '%s\n' "$state"; cat "$LOG"; return 1; }
  "$FZX" debug send 'trigger(esc)' "$root"
  for n in {1..60}; do
    [[ ! -d "$FZX_RUNTIME_DIR/sessions/$root" ]] && break
    sleep 0.05
  done
  [ ! -d "$FZX_RUNTIME_DIR/sessions/$root" ]
}

@test "tmux: switch selects panes across sessions and attaches outside tmux" {
  export TEST_TMUX_SWITCH_LOG="$BATS_TEST_TMPDIR/switch"
  target="$(tmux display-message -p -t "$SECOND" '#{pane_id}')"
  TMUX=fake run act panes switch -- "$target"
  [ "$status" -eq 0 ]
  [ "$(cat "$TEST_TMUX_SWITCH_LOG")" = $'switch-client\n-t\n'"$SECOND" ]
  run act sessions switch -- '$0'
  [ "$status" -eq 0 ]
  [ "$(cat "$TEST_TMUX_SWITCH_LOG")" = $'attach-session\n-t\n$0' ]
}

@test "tmux: invalid arguments and IDs fail before modifying a session" {
  run src sessions --pane bad
  [ "$status" -eq 2 ]
  # the capture modes moved to the capture module
  run src lines
  [ "$status" -eq 2 ]
  run src unknown
  [ "$status" -eq 2 ]
  run act sessions kill -- first
  [ "$status" -eq 2 ]
  run act commands kill -- kill-server
  [ "$status" -eq 2 ]
  tmux has-session -t first
}

@test "tmux: callback mode changes, confirmation and pane arguments are wired into fzf" {
  stub_fzf
  export STUB_FZF_RUN='"$FZX_REPO/bin/fzx" _cb source'
  run "$FZX" -m tmux:panes --pane "$PANE"
  [ "$status" -eq 0 ]
  run fzf_bind ctrl-x
  [[ "$output" == *'_cb action kill --pane '* && "$output" == *'+reload('* ]]
  run fzf_bind ctrl-o
  [[ "$output" == *'_cb transform capture'* ]]
  run fzf_flag --preview
  [[ "$output" == *"--pane $PANE -- {s1} {2} {3} {5}" ]]
}

@test "tmux: ctrl-y copies a session's name and a window's or pane's target, not its \$N" {
  tmux rename-session -t '$0' 'name with spaces'
  run src sessions
  [[ "$output" == *$'\t{}\tname with spaces'* ]]
  run src windows
  [[ "$output" == *$'\t{}\tname with spaces:0'* ]]
  run src panes
  [[ "$output" == *$'\t{}\tname with spaces:0.0'* ]]
  FZX_SORTED_SHOW=header FZX_SORT_HEADER=1 FZX_SORT=name run src windows
  [[ "${lines[0]}" == *$'\t{}\t' && "$output" == *$'\t{}\tname with spaces:0'* ]]
  stub_fzf
  TMUX_PANE="$PANE" run "$FZX" -m tmux
  [[ "$(fzf_bind ctrl-y)" == *"_cb notify copy {+4}"* ]]
}

@test "tmux: the preview shows a session's whole display when --freeze-left split it" {
  run env FZX_MODE=sessions "$TMUX_MOD/preview.sh" --pane "$PANE" -- '$0' first '{}' '1 windows  detached  1s'
  [ "${lines[0]}" = "first 1 windows  detached  1s" ]
  # not split: nothing there
  run env FZX_MODE=sessions "$TMUX_MOD/preview.sh" --pane "$PANE" -- '$0' 'first  1 windows' '{}' ''
  [ "${lines[0]}" = "first  1 windows" ]
}

@test "tmux: a row with bytes that are not UTF-8 (a cut sample, a buffer's name) keeps the list whole" {
  run bash -c 'printf "first\tfirst  5 bytes  plain\ncut\tcut  50 bytes  x\xc3\nname\xff\tname\xff  3 bytes  abc\nlast\tlast  4 bytes  done\n" |
    python3 "$1/reference.py" stream buffers' _ "$TMUX_MOD"
  [ "$status" -eq 0 ]
  [ "$(grep -c $'\t' <<< "$output")" -eq 4 ]
  [[ "$output" == *last$'\t'* ]]
  # the id goes out byte for byte: actions name the buffer
  [[ "$output" == *$'\n'name$'\xff\t'* ]]
}


@test "tmux: rename takes what is typed as it is: no format, no command, a ; at its end kept" {
  source "$TMUX_MOD/actions.sh" || :
  tmux::ask() { printf -v "$2" '%s' "$ANSWER"; }
  ANSWER="#S #(touch $BATS_TEST_TMPDIR/ran) #{pane_id} ##x;"
  FZX_MODE=windows tmux::action rename -- '@0'
  [ "$(tmux display-message -p -t '@0' '#{window_name}')" = "$ANSWER" ]
  FZX_MODE=panes tmux::action rename -- "$PANE"
  [ "$(tmux display-message -p -t "$PANE" '#{pane_title}')" = "$ANSWER" ]
  ANSWER='#{pane_id} a;'
  FZX_MODE=sessions tmux::action rename -- '$0'
  [[ "$(tmux display-message -p -t '$0' '#{session_name}')" == '#{pane_id} a;' ]]
  [ ! -e "$BATS_TEST_TMPDIR/ran" ]
}

@test "sessions: a prefix nothing has is a note under the header row, not a row without a name" {
  FZX_SORT_HEADER=1 run src sessions --prefix nobody-
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[1]}" == $'\t'*"no tmux sessions named nobody-..."* ]]
}

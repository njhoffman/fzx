#!/usr/bin/env bats
# tmux-env: keys, options, variables and commands of a private server with an empty config; never the user's tmux server.
load test_helper
TMUX_MOD_NAME=tmux-env
load tmux_server

@test "tmux-env: reference modes read installed commands, bindings, options and variables" {
  local mode
  # hooks lists only set hooks, and the empty test server has none
  tmux set-hook -g after-new-window 'display-message hook-test'
  for mode in commands keys options variables 'options --kind styles' 'options --kind formats' 'options --kind status' 'options --kind hooks'; do
    # shellcheck disable=SC2086  # a mode and its arguments
    run src $mode
    [ "$status" -eq 0 ]
    [[ "$output" == *$'\t'* ]]
  done
  run src variables
  [[ "$output" == *'#{pane_id}'$'\t'*"$PANE"* ]]
  run src options --kind styles
  [[ "$output" == *'-style'* ]]
}

@test "tmux-env: key notes, repeat/change markers, defaults and free keys" {
  tmux bind-key -r -T prefix -N 'Custom test note' F12 display-message 'literal $HOME; quotes'
  tmux unbind-key -q -T prefix F11
  FZX_TOGGLES=changed run src keys --table prefix
  [ "$status" -eq 0 ]
  [[ "$output" == *'Custom test note'* && "$output" == *'*+'* ]]
  [[ "$output" != *'[root]'* ]]
  local line id display metadata
  line="$(printf '%s\n' "$output" | rg 'Custom test note')"
  IFS=$'\t' read -r id display metadata _ <<< "$line"
  [ "$(jq -r .key <<< "$metadata")" = F12 ]
  FZX_MODE=keys run "$TMUX_MOD/preview.sh" -- "$id" "$metadata"
  [ "$status" -eq 0 ]
  [[ "$output" == *'CURRENT BINDING'* && "$output" == *'DEFAULT BINDING'* && "$output" == *literal*'$HOME'*quotes* ]]
  FZX_TOGGLES=unassigned run src keys --table prefix
  [ "$status" -eq 0 ]
  [[ "$output" == *$'F11\t'* && "$output" != *$'F12\t'* ]]
}

@test "tmux-env: option scopes, overrides, custom filtering and hooks" {
  tmux set-option -g status-left global-value
  tmux set-option -t first status-left local-value
  tmux set-option -t first @test-user 'some value'
  run src options --pane "$PANE" --option-scope session --user-only
  [ "$status" -eq 0 ]
  [[ "$output" == '@test-user'$'\t'* && "$output" != *status-left* ]]
  FZX_TOGGLES=changed run src options --pane "$PANE" --option-scope session --builtin-only
  [ "$status" -eq 0 ]
  [[ "$output" == *'status-left'*'local-value'* && "$output" != *'@test-user'* ]]
  local line id display metadata
  line="$(printf '%s\n' "$output" | rg '^status-left\b')"
  IFS=$'\t' read -r id display metadata _ <<< "$line"
  [ "$(jq -r .inherited <<< "$metadata")" = global-value ]
  FZX_MODE=options run "$TMUX_MOD/preview.sh" -- "$id" "$metadata"
  [ "$status" -eq 0 ]
  [[ "$output" == *'local-value'* && "$output" == *'global-value'* && "$output" == *'OVERRIDDEN'* ]]
  tmux set-hook -t first after-new-window 'display-message hook-test'
  run src options --kind hooks --pane "$PANE" --option-scope session
  [[ "$output" == *'after-new-window'*'hook-test'* ]]
}

@test "tmux-env: styles and formats render actual hex/index colors and expanded values" {
  tmux set-option -t first status-style 'fg=#abcdef,bg=colour17,bold'
  tmux set-option -t first status-left '#[fg=#ff0000]#{session_name}'
  FZX_MODE=options "$TMUX_MOD/source.sh" --kind styles --pane "$PANE" --option-scope session > "$BATS_TEST_TMPDIR/styles"
  [[ "$(cat "$BATS_TEST_TMPDIR/styles")" == *$'\e[38;2;171;205;239m'* && "$(cat "$BATS_TEST_TMPDIR/styles")" == *$'\e[48;5;17m'* ]]
  FZX_MODE=options "$TMUX_MOD/source.sh" --kind formats --pane "$PANE" --option-scope session > "$BATS_TEST_TMPDIR/formats"
  local id display metadata
  IFS=$'\t' read -r id display metadata _ < "$BATS_TEST_TMPDIR/formats"
  [ "$id" = status-left ]
  [[ "$(jq -r .rendered <<< "$metadata")" == *first* ]]
  [[ "$display" == *$'\e[38;2;255;0;0m'* ]]
  FZX_MODE=options run "$TMUX_MOD/preview.sh" --pane "$PANE" -- "$id" "$metadata"
  [ "$status" -eq 0 ]
  [[ "$output" == *'RENDERED'* && "$output" == *first* ]]
}

@test "tmux-env: variables include aliases, descriptions, empty values and full preview values" {
  FZX_TOGGLES=empty run src variables --pane "$PANE"
  [ "$status" -eq 0 ]
  [[ "$output" == *'#{pane_id}'*'#D'*'Unique pane ID'* ]]
  [[ "$output" == *'#{buffer_name}'* ]]
  local line id display metadata
  line="$(printf '%s\n' "$output" | rg '^#\{pane_id\}')"
  IFS=$'\t' read -r id display metadata _ <<< "$line"
  FZX_MODE=variables run "$TMUX_MOD/preview.sh" -- "$id" "$metadata"
  [ "$status" -eq 0 ]
  [[ "$output" == *'CURRENT VALUE'*"$PANE"* && "$output" == *'Unique pane ID'* ]]
}

@test "tmux-env: file-backed format samples and variables work without a live server" {
  cat > "$BATS_TEST_TMPDIR/options" <<'OPTIONS'
status-left '#[fg=#ff0000]#S #{pane_title}'
status-style fg=colour81,bg=colour17
OPTIONS
  cat > "$BATS_TEST_TMPDIR/data" <<'DATA'
session_name="offline session"
pane_title="sample title"
DATA
  tmux kill-server
  run src options --kind formats --options-file "$BATS_TEST_TMPDIR/options" --data-file "$BATS_TEST_TMPDIR/data"
  [ "$status" -eq 0 ]
  [[ "$output" == *'offline session sample title'* ]]
  run src variables --data-file "$BATS_TEST_TMPDIR/data"
  [ "$status" -eq 0 ]
  [[ "$output" == *'#{pane_title}'*'sample title'* ]]
}

@test "tmux-env: live colored key browser previews notes and accepts only the plain binding" {
  command -v fzf > /dev/null || skip "fzf not installed"
  tmux bind-key -r -T prefix -N 'Styled test note UniqueTmuxFzx' F12 display-message 'chosen value'
  local picker state screen n
  printf -v picker '%q -m tmux-env:keys --query %q --table prefix > %q' "$FZX" "'UniqueTmuxFzx" "$BATS_TEST_TMPDIR/accepted"
  tmux new-window -d -n references "$picker"
  # the list and its preview, however loaded the machine (at most 30s)
  SECONDS=0
  while ((SECONDS < 30)); do
    state="$("$FZX" debug state 2>/dev/null)" || :
    screen="$(tmux capture-pane -p -e -t references 2>/dev/null)" || :
    [[ "$screen" == *'DEFAULT BINDING'* && "$screen" == *'Styled test note'* ]] && break
    sleep 0.05
  done
  [[ "$screen" == *'CURRENT BINDING'* && "$screen" == *'DEFAULT BINDING'* && "$screen" == *$'\e['* ]] || {
    printf '%s\n' "$screen"
    printf '%s' "$state" | jq '{query, matchCount, totalCount, current:(.current.text // ""|split("\t")[0]|.[0:100])}' || :
    return 1
  }
  "$FZX" debug send accept
  SECONDS=0
  while ((SECONDS < 15)); do
    [[ -s "$BATS_TEST_TMPDIR/accepted" ]] && break
    sleep 0.05
  done
  local accepted="$(cat "$BATS_TEST_TMPDIR/accepted")"
  [[ "$accepted" == 'bind-key -r -T prefix F12 '* && "$accepted" != *$'\e'* && "$accepted" != *'"changed"'* ]]
}

# key_meta <table> <key>: the keys row's metadata column for that binding
key_meta() { src keys | awk -F'\t' -v t="$1" -v k="$2" '$1 ~ ("-T " t " " k " ") { print $3; exit }'; }

# wait_log <lines>: until the replay log has that many lines
wait_log() {
  local n
  for n in {1..100}; do
    [[ -f "$TEST_TMUX_KEYS_LOG" && "$(wc -l < "$TEST_TMUX_KEYS_LOG")" -ge "$1" ]] && return 0
    sleep 0.02
  done
  return 1
}

@test "tmux-env: run replays the binding's key on the session's client, its table first; root keys directly" {
  export TMUX=fake TEST_TMUX_CLIENT=/dev/pts/77 TEST_TMUX_KEYS_LOG="$BATS_TEST_TMPDIR/keys.log" FZX_TMUX_RUN_DELAY=0
  tmux bind-key -T prefix F7 display-message 'run test'
  tmux bind-key -n F8 display-message 'root test'
  run act keys run --pane "$PANE" -- "$(key_meta prefix F7)"
  [ "$status" -eq 0 ]
  wait_log 2
  [ "$(cat "$TEST_TMUX_KEYS_LOG")" = $'switch-client -c /dev/pts/77 -T prefix\nsend-keys -K -c /dev/pts/77 -- F7' ]
  rm -f "$TEST_TMUX_KEYS_LOG"
  run act keys run --pane "$PANE" -- "$(key_meta root F8)"
  [ "$status" -eq 0 ]
  wait_log 1
  [ "$(cat "$TEST_TMUX_KEYS_LOG")" = 'send-keys -K -c /dev/pts/77 -- F8' ]
}

@test "tmux-env: run refuses copy-mode keys, unassigned keys, other modes, no client and outside tmux" {
  export TMUX=fake TEST_TMUX_KEYS_LOG="$BATS_TEST_TMPDIR/keys.log" FZX_TMUX_RUN_DELAY=0
  tmux bind-key -T prefix F7 display-message 'run test'
  run act keys run --pane "$PANE" -- "$(key_meta copy-mode-vi q)"
  [ "$status" -eq 2 ] && [[ "$output" == *'run only in copy mode'* ]] || false
  run act keys run --pane "$PANE" -- '{"table": "prefix", "key": "F9", "unassigned": true}'
  [ "$status" -eq 2 ] && [[ "$output" == *'nothing is bound'* ]] || false
  # no client attached to the private server
  run act keys run --pane "$PANE" -- "$(key_meta prefix F7)"
  [ "$status" -eq 2 ] && [[ "$output" == *'no client is attached'* ]] || false
  TEST_TMUX_CLIENT=/dev/pts/77 run act options run --pane "$PANE" -- "$(key_meta prefix F7)"
  [ "$status" -eq 0 ]
  TMUX="" TEST_TMUX_CLIENT=/dev/pts/77 run act keys run --pane "$PANE" -- "$(key_meta prefix F7)"
  [ "$status" -eq 2 ] && [[ "$output" == *'inside tmux'* ]] || false
  sleep 0.2
  [ ! -e "$TEST_TMUX_KEYS_LOG" ]
}

@test "tmux-env: run asks before a binding that kills, unless tmux's confirm-before wraps it" {
  export TMUX=fake TEST_TMUX_CLIENT=/dev/pts/77 TEST_TMUX_KEYS_LOG="$BATS_TEST_TMPDIR/keys.log" FZX_TMUX_RUN_DELAY=0
  tmux bind-key -T prefix F5 kill-window
  tmux bind-key -T prefix F6 run-shell 'tmux kill-server'
  tmux bind-key -T prefix F4 confirm-before -p 'kill? ' kill-pane
  source "$FZX_REPO/lib/core.sh"
  fzx::require builtin
  source "$TMUX_MOD/actions.sh" || :
  fzx::confirm() { printf '%s\n' "$*" >> "$BATS_TEST_TMPDIR/asked"; return 1; }
  FZX_MODE=keys tmux-env::action run --pane "$PANE" -- "$(key_meta prefix F5)"
  FZX_MODE=keys tmux-env::action run --pane "$PANE" -- "$(key_meta prefix F6)"
  [ "$(wc -l < "$BATS_TEST_TMPDIR/asked")" -eq 2 ] && [[ "$(head -1 "$BATS_TEST_TMPDIR/asked")" == 'Run prefix F5: kill-window' ]] || false
  sleep 0.2
  [ ! -e "$TEST_TMUX_KEYS_LOG" ]
  FZX_MODE=keys tmux-env::action run --pane "$PANE" -- "$(key_meta prefix F4)"
  wait_log 2
  [ "$(wc -l < "$BATS_TEST_TMPDIR/asked")" -eq 2 ]
}

@test "tmux-env: the menu counts each mode's rows; nothing without a server" {
  source "$TMUX_MOD/manifest.sh"
  local mode n
  for mode in commands options variables; do
    n="$(FZX_MODE="$mode" "$TMUX_MOD/source.sh" | wc -l)"
    [ "$n" -gt 1 ]
    [ "$(tmux-env::summary "tmux-env:$mode")" = "$n $mode" ]
  done
  [[ "$(tmux-env::summary tmux-env)" =~ ^[0-9]+\ bindings\ in\ [0-9]+\ tables$ ]]
  tmux kill-server
  [ "$(tmux-env::summary tmux-env:options)" = "no server running" ]
}

@test "tmux-env: hooks list only set hooks unless the empty toggle is on" {
  tmux set-hook -g after-new-window 'display-message hook-test'
  run src options --kind hooks
  [ "$status" -eq 0 ]
  [[ "$output" == *'after-new-window'*'hook-test'* ]]
  [[ "$output" != *'after-bind-key'* ]]
  FZX_TOGGLES="empty kind=hooks" run src options
  [[ "$output" == *'after-bind-key'* ]]
}

@test "tmux-env: formats render in one tmux call, each row its own value, a trailing ; kept" {
  tmux set-option -t first status-left 'L:#{session_name}'
  tmux set-option -t first status-right '#(sleep 1)R:#{session_name}'
  tmux set-option -t first @a-format 'A:#{session_name}'
  rendered() { FZX_MODE=options "$TMUX_MOD/source.sh" --kind formats --pane "$PANE" --option-scope session |
    while IFS=$'\t' read -r id _ metadata _; do printf '%s=%s\n' "$id" "$(jq -r .rendered <<< "$metadata")"; done | sort; }
  [ "$(rendered)" = $'@a-format=A:first\nstatus-left=L:first\nstatus-right=R:first' ]
  tmux set-option -t first @a-format 'A:#{session_name}\;'
  [ "$(rendered)" = $'@a-format=A:first;\nstatus-left=L:first\nstatus-right=R:first' ]
}

@test "tmux-env: formats leave out keyword options named *-format" {
  tmux set-option -s extended-keys-format csi-u 2> /dev/null || skip "this tmux has no extended-keys-format"
  run src options --kind formats
  [ "$status" -eq 0 ]
  [[ "$output" == *'window-status-format'* && "$output" != *'extended-keys-format'* ]]
}

@test "tmux-env: command reference has no wrapped signature or hyphenation breaks" {
  local line id display metadata
  line="$(src commands | rg '^split-window\t')"
  IFS=$'\t' read -r id display metadata _ <<< "$line"
  FZX_MODE=commands run "$TMUX_MOD/preview.sh" -- "$id" "$metadata"
  [ "$status" -eq 0 ]
  local reference="${output#*REFERENCE}"
  [[ "$reference" == *'Create a new pane'* ]]
  [[ "$reference" != *'(alias:'* && "$reference" != *$'‐ '* ]]
}

@test "tmux-env: nvim opens a reference list as plain text and refuses other screens" {
  export FZX_TMUX_NVIM="$BATS_TEST_TMPDIR/nvim" NVIM_COPY="$BATS_TEST_TMPDIR/nvim.copy"
  cat > "$FZX_TMUX_NVIM" <<'NVIM'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$NVIM_COPY.args"
cp -- "${@: -1}" "$NVIM_COPY"
NVIM
  chmod +x "$FZX_TMUX_NVIM"
  run act commands nvim --
  [ "$status" -eq 0 ]
  grep -q '^split-window ' "$NVIM_COPY"
  ! grep -q $'\e' "$NVIM_COPY" || false
  grep -qx 'setlocal buftype=nofile filetype=tmux' "$NVIM_COPY.args"
  # what the list shows: the kind the toggle has
  FZX_TOGGLES=kind=status run act options nvim --
  [ "$status" -eq 0 ]
  grep -q status-left "$NVIM_COPY"
  ! grep -qv 'status-\(left\|right\)' "$NVIM_COPY" || false
}

@test "tmux-env: the reference modes complete to a command's or an option's name; key bindings to none" {
  load_libs log config
  fzx::config_load "$FZX_REPO/modules/tmux-env" tmux-env
  [ "${FZX_WORD_NTHS[keys]}" = none ]
  local m
  for m in commands options variables; do
    [ -z "${FZX_WORD_NTHS[$m]:-}" ] || { echo "$m: ${FZX_WORD_NTHS[$m]}"; return 1; }
  done
  # unset: the word is the id, field 1 (FZX_ID_NTH)
  [ "$FZX_ID_NTH" = 1 ]
}

@test "tmux-env: options: every one with the hooks last, or one kind by the toggle, over the argument it started from" {
  tmux set-hook -g after-new-window 'display-message hook-test'
  tmux set-option -g status-left 'L:#{session_name}'
  FZX_TOGGLES="" run -0 src options
  [[ "$output" == *$'\n'status-left$'\t'* && "$output" == *$'\n'status-style$'\t'* && "$output" == *$'\n'prefix$'\t'* ]]
  [[ "$output" == *'after-new-window'*'hook-test'* ]]
  # a style has its sample in every list, a format its text and, for the preview, what it renders as
  [[ "$(grep $'^status-style\t' <<< "$output")" == *' Sample '* ]]
  [[ "$(grep $'^status-left\t.*global-session' <<< "$output" | cut -f2)" == *'L:#{session_name}'* ]]
  [ "$(grep $'^status-left\t.*global-session' <<< "$output" | cut -f3 | jq -r .rendered)" = L:first ]
  FZX_TOGGLES=kind=styles run -0 src options --kind hooks
  [[ "$output" == *'status-style'* && "$output" != *hook-test* && "$output" != *$'\nprefix\t'* ]]
  # off again: all, though the argument started it at one
  FZX_TOGGLES="" run -0 src options --kind status
  [[ "$output" == *$'\n'prefix$'\t'* ]]
  run -2 src options --kind nope
}

@test "tmux-env: a list with nothing in it says why" {
  FZX_TOGGLES=kind=hooks run -0 src options
  [[ "${#lines[@]}" -eq 1 && "$output" == $'\t'"no hook is set here"* ]]
  # a list that fails is not an empty one
  run src options --pane %999
  [[ "$status" -ne 0 && "$output" != *"nothing to list"* ]]
}

@test "tmux-env: --kind is where the toggle starts; the reference options are not the tmux module's" {
  stub_fzf
  export STUB_FZF_RUN='echo "$FZX_TOGGLES" > "$BATS_TEST_TMPDIR/toggles"'
  run -0 "$FZX" -m tmux-env:options --kind formats
  [ "$(< "$BATS_TEST_TMPDIR/toggles")" = kind=formats ]
  run -0 "$FZX" -m tmux-env:options
  [ "$(< "$BATS_TEST_TMPDIR/toggles")" = "" ]
  FZX_MODE=sessions run -2 "$FZX_REPO/modules/tmux/source.sh" --table prefix
  [[ "$output" == *tmux-env* ]]
}

@test "tmux-env: the modes tmux had open here: launched, from another screen, as rows and in the help" {
  stub_fzf
  export STUB_FZF_RUN='echo "$FZX_MODE $FZX_TOGGLES" > "$BATS_TEST_TMPDIR/at"'
  run -0 "$FZX" -m tmux:keys --table prefix
  [ "$(< "$BATS_TEST_TMPDIR/at")" = "keys " ]
  read_fzf_args
  [[ "$(fzf_flag --preview)" == *" --table prefix -- {s1} {3}" ]]
  [[ "$(fzf_bind alt-enter)" == 'alt-enter:become('*"_cb action run --table prefix -- {3})" ]]
  run -0 "$FZX" tmux:styles
  [ "$(< "$BATS_TEST_TMPDIR/at")" = "options kind=styles" ]
  run -0 "$FZX" rows tmux:status
  [[ "$output" == *status-left$'\t'* && "$output" != *status-style* ]]
  run -0 "$FZX" help tmux:hooks
  [[ "${lines[0]}" == "fzx tmux-env:options - "* ]]
  load_libs log session nav
  fzx::session_create menu "$FZX_REPO/modules/menu"
  run -0 fzx::nav goto tmux:formats
  [[ "$output" == *" -m :options" ]]
  local child="${output% -m*}"
  mapfile -d '' -t args < "$FZX_RUNTIME_DIR/sessions/${child##* }/meta/args"
  [ "${args[*]}" = "--kind formats" ]
  # every line of a moved.tsv leads somewhere
  local mode to _
  while read -r mode to _; do
    [ -f "$FZX_REPO/modules/${to%%:*}/module.sh" ]
    run -0 "$FZX" -m "tmux:$mode" --dry-run
  done < "$FZX_REPO/modules/tmux/moved.tsv"
}

@test "keybindings:tmux: a row's preview is the binding's, with its metadata" {
  local id display meta _
  tmux bind-key -T prefix -N 'Custom test note' F12 display-message hi
  IFS=$'\t' read -r id display meta _ < <(FZX_MODE=tmux "$FZX_REPO/modules/keybindings/source.sh" | grep -F 'prefix F12')
  [ -n "$meta" ]
  FZX_MODE=tmux run "$FZX_REPO/modules/keybindings/preview.sh" "$id" "$display" "$meta"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Custom test note"* ]]
  [[ "$output" != *"tmux: "* ]]
}

@test "tmux-env: a preview without metadata is no error" {
  FZX_MODE=keys run "$TMUX_MOD/preview.sh" -- "bind-key -T prefix F12 display-message hi"
  [ "$status" -eq 0 ]
  [[ "$output" != *"Expecting"* ]]
}

@test "tmux-env: a tmux without list-keys -F (3.4): a quoted or escaped key is read as its name" {
  # as tmux 3.4 writes them
  cat > "$BATS_TEST_TMPDIR/keys" << 'KEYS'
bind-key    -T prefix \;       last-pane
bind-key -r -T prefix \\       display-message alt
bind-key    -T root   "M-;"    display-message "a b"
bind-key    -T root   'M-"'    display-message alt
bind-key    -T root   M-\\     display-message alt
bind-key    -T root   M-~      display-message alt
bind-key    -T root   C-Left   display-message alt
KEYS
  run python3 -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import reference as r
for k in r.key_lines(open(sys.argv[2]).read()): print(k["table"], k["key"], k["repeat"], k["command"])' \
    "$FZX_REPO/modules/tmux" "$BATS_TEST_TMPDIR/keys"
  [ "$status" -eq 0 ]
  [ "$output" = 'prefix ; False last-pane
prefix \ True display-message alt
root M-; False display-message "a b"
root M-" False display-message alt
root M-\ False display-message alt
root M-~ False display-message alt
root C-Left False display-message alt' ]
}

@test "tmux-env: run replays a binding on ; (and M-;), which tmux would take for the end of its command" {
  export TMUX=fake TEST_TMUX_CLIENT=/dev/pts/77 TEST_TMUX_KEYS_LOG="$BATS_TEST_TMPDIR/keys.log" FZX_TMUX_RUN_DELAY=0
  tmux bind-key -n 'M-\;' display-message 'alt'
  local key meta
  for key in ';' 'M-;'; do
    meta="$(src keys | awk -F'\t' '{ print $3 }' | jq -c --arg k "$key" 'select(.key == $k and (.command // "") != "" and (.table == "prefix" or .table == "root"))' 2> /dev/null | head -1)"
    [ -n "$meta" ]
    rm -f "$TEST_TMUX_KEYS_LOG"
    run act keys run --pane "$PANE" -- "$meta"
    [ "$status" -eq 0 ]
    if [[ "$key" == ';' ]]; then wait_log 2; else wait_log 1; fi
    [ "$(tail -1 "$TEST_TMUX_KEYS_LOG")" = "send-keys -K -c /dev/pts/77 -- ${key%;}\\;" ]
  done
}

@test "tmux-env: the short toggle leaves the commands' arguments out" {
  local long short
  long="$(src commands | grep '^split-window')"
  short="$(FZX_TOGGLES=short src commands | grep '^split-window')"
  [[ "$long" == *'[-'* ]]
  [[ "$(cut -f2 <<< "$short")" == *split-window* && "$(cut -f2 <<< "$short")" != *'[-'* ]]
}

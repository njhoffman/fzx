#!/usr/bin/env bats
# the pass module over a fixture store (empty .gpg files, a .gpg-id per folder), a stub pass that serves
# plaintext fixtures for show and records every call, a file for a clipboard (wl-copy, wl-paste) and a stub
# xdotool

load test_helper

PM="$(readlink -f "$BATS_TEST_DIRNAME/../modules/pass")"
SECRET='hunter2-s3cr3t'

setup() {
  setup_fzx
  export NO_COLOR=1 FZX_ICONS=none TZ=UTC
  STORE="$BATS_TEST_TMPDIR/store" PLAIN="$BATS_TEST_TMPDIR/plain" CALLS="$BATS_TEST_TMPDIR/calls"
  CLIP="$BATS_TEST_TMPDIR/clip"
  export STORE PLAIN CALLS CLIP FZX_PASS_DIR="$BATS_TEST_TMPDIR/store" PASS_NOW=1796212800
  mkdir -p "$STORE/web" "$STORE/.git" "$STORE/.extensions" "$PLAIN/web" "$BATS_TEST_TMPDIR/bin"
  printf 'AAAA1111\n' > "$STORE/.gpg-id"
  printf '# work keys\nBBBB2222\n' > "$STORE/web/.gpg-id"
  : > "$STORE/bank.gpg" > "$STORE/web/mail.gpg" > "$STORE/.git/x.gpg" > "$STORE/.extensions/y.gpg"
  touch -d @1796209200 "$STORE/bank.gpg"
  touch -d @1796040000 "$STORE/web/mail.gpg"
  printf '%s\n' "$SECRET" > "$PLAIN/bank"
  printf '%s\n' "$SECRET" "" "user: alice@example.com" "url: https://mail.example.com" "https://other.example.com" \
    "otpauth://totp/x?secret=ABC" "Security question: what-pet" > "$PLAIN/web/mail"
  cat > "$BATS_TEST_TMPDIR/bin/pass" << 'STUB'
#!/usr/bin/env bash
echo "pass $*" >> "$CALLS"
case "$1" in
  show)
    [[ "$2" == --clip ]] && exit 0
    f="$PLAIN/${*: -1}"
    [[ -f "$f" ]] || { echo "Error: ${*: -1} is not in the password store." >&2; exit 1; }
    cat "$f"
    ;;
  otp) [[ "$3" == --clip ]] || echo 123456 ;;
  generate) echo "The generated password for ${*: -2:1} is: n3w-one" ;;
esac
exit 0
STUB
  printf '#!/usr/bin/env bash\ncat > "$CLIP"\n' > "$BATS_TEST_TMPDIR/bin/wl-copy"
  printf '#!/usr/bin/env bash\ncat "$CLIP" 2> /dev/null\n' > "$BATS_TEST_TMPDIR/bin/wl-paste"
  # xdotool: getactivewindow prints $BATS_TEST_TMPDIR/win (then the next line of it, as the focus moves); type
  # records what it was given
  cat > "$BATS_TEST_TMPDIR/bin/xdotool" << 'STUB'
#!/usr/bin/env bash
case "$1" in
  getactivewindow)
    n="$(cat "$BATS_TEST_TMPDIR/win.n" 2> /dev/null || echo 1)"
    sed -n "${n}p" "$BATS_TEST_TMPDIR/win"
    echo $((n + 1)) > "$BATS_TEST_TMPDIR/win.n"
    ;;
  type) echo "xdotool $*" >> "$CALLS"; cat > "$BATS_TEST_TMPDIR/typed" ;;
esac
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/"*
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH" WAYLAND_DISPLAY=test BATS_TEST_TMPDIR
}

rows() { FZX_MODE="${1:-entries}" "$PM/source.sh" "${@:2}"; }
action() { "$PM/actions.sh" "$@"; }

# a tmux server a test started on $BATS_TEST_TMPDIR/tmux.sock
teardown() {
  [[ -S "$BATS_TEST_TMPDIR/tmux.sock" ]] && tmux -S "$BATS_TEST_TMPDIR/tmux.sock" kill-server 2> /dev/null
  :
}

# wait_for <file>: until it exists (a background step), at most 5s
wait_for() {
  local i
  for ((i = 0; i < 50; i++)); do [[ -s "$1" ]] && return 0; sleep 0.1; done
  return 1
}

@test "entries: by name, the folder dimmed apart, how long ago it changed; .git and .extensions left out" {
  run rows
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[0]}" = $'bank\tbank      1h\tbank' ]
  [ "${lines[1]}" = $'web/mail\tweb/mail  2d\tweb/mail' ]
  FZX_SORT=recent run rows
  [ "$(cut -f1 <<< "$output" | paste -sd' ')" = "bank web/mail" ]
  touch -d @1796212000 "$STORE/web/mail.gpg"
  FZX_SORT=recent run rows
  [ "$(cut -f1 <<< "$output" | paste -sd' ')" = "web/mail bank" ]
  # nothing was decrypted
  [ ! -e "$CALLS" ]
  FZX_PASS_DIR=/nonexistent run rows
  [ "$status" -eq 2 ]
  [[ "$output" == *"no password-store at /nonexistent"* ]]
}

@test "entries: a header row over the names when the view has one, so the first entry stays an entry (fzx rows)" {
  FZX_SORTED_SHOW=header run "$FZX" rows pass < /dev/null
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == $'\tNAME'*"AGE" ]]
  [[ "${lines[1]}" == $'bank\tbank '* && "${lines[2]}" == $'web/mail\tweb/mail '* ]]
  # a store of one entry lists it
  rm "$STORE/web/mail.gpg"
  FZX_SORTED_SHOW=header run "$FZX" rows pass < /dev/null
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ] && [[ "${lines[1]}" == $'bank\t'* ]] || false
}

@test "fields: decrypted once into their names, values masked; blank lines left out; no secret in the rows" {
  run rows fields --entry web/mail
  [ "$status" -eq 0 ]
  [ "$(cut -f1 <<< "$output" | tr '\037' '#' | paste -sd' ')" = "web/mail#1 web/mail#3 web/mail#4 web/mail#5 web/mail#6 web/mail#7" ]
  [ "$(cut -f2 <<< "$output" | sed 's/ *••••••••$//' | paste -sd,)" = "password,user,url,line 5,otp,Security question" ]
  [ "$(cut -f3 <<< "$output" | sort -u)" = "web/mail" ]
  [[ "$output" != *"$SECRET"* && "$output" != *alice* && "$output" != *example* && "$output" != *ABC* && "$output" != *pet* ]]
  [ "$(cat "$CALLS")" = "pass show -- web/mail" ]
  # an entry that does not decrypt fails; without --entry it says how to get there
  run rows fields --entry nope
  [ "$status" -ne 0 ]
  run rows fields
  [ "$status" -eq 2 ]
  [[ "$output" == *"--entry NAME"* ]]
}

@test "preview: file, date and the nearest .gpg-id's keys, nothing decrypted; a field's line and what enter does" {
  run "$PM/preview.sh" web/mail
  [ "${lines[0]}" = "web/mail" ]
  [[ "$output" == *"changed  2026-11-30 12:00"* ]]
  [[ "$output" == *"for      ($STORE/web/.gpg-id)"* && "$output" == *"BBBB2222"* && "$output" != *AAAA1111* ]]
  [[ "$output" != *"work keys"* ]]
  run "$PM/preview.sh" bank
  [[ "$output" == *"AAAA1111"* ]]
  run "$PM/preview.sh" "web/mail"$'\x1f'3
  [ "${lines[0]}" = "web/mail  line 3" ]
  [[ "$output" == *"never shown"* && "$output" != *alice* ]]
  [ ! -e "$CALLS" ]
}

@test "clip: an entry's password, a field's value, a code; given back after the time unless replaced" {
  FZX_PASS_CLIP_TIME=60 run action clip bank
  [ "$status" -eq 0 ]
  [ "$output" = "copied the password of bank; the clipboard is given back in 60s" ]
  [ "$(cat "$CLIP")" = "$SECRET" ]
  [ "$(cat "$CALLS")" = "pass show -- bank" ]
  printf 'before' > "$CLIP"
  FZX_PASS_CLIP_TIME=0.5 run action clip "web/mail"$'\x1f'3
  [ "$status" -eq 0 ]
  [ "$output" = "copied the user of web/mail; the clipboard is given back in 0.5s" ]
  [ "$(cat "$CLIP")" = "alice@example.com" ]
  local i
  for ((i = 0; i < 50; i++)); do [[ "$(cat "$CLIP")" == before ]] && break; sleep 0.1; done
  [ "$(cat "$CLIP")" = before ]
  # something copied meanwhile stays
  FZX_PASS_CLIP_TIME=0.3 action clip "web/mail"$'\x1f'7
  [ "$(cat "$CLIP")" = "what-pet" ]
  printf 'mine' > "$CLIP"
  sleep 1
  [ "$(cat "$CLIP")" = mine ]
  # a line without a key whole; the password line whole
  FZX_PASS_CLIP_TIME=60 action clip "web/mail"$'\x1f'5
  [ "$(cat "$CLIP")" = "https://other.example.com" ]
  # an otpauth line: the code, through pass otp
  rm -f "$CALLS"
  run action clip "web/mail"$'\x1f'6
  [ "$(tail -1 "$CALLS")" = "pass otp code -- web/mail" ]
  [ "$(cat "$CLIP")" = 123456 ]
  run action otp bank
  [ "$(tail -1 "$CALLS")" = "pass otp code -- bank" ]
}

@test "clip: a second secret gives back what was there before the first; neither is left, nor in a file" {
  printf 'before' > "$CLIP"
  FZX_PASS_CLIP_TIME=60 action clip bank
  FZX_PASS_CLIP_TIME=60 action clip "web/mail"$'\x1f'3
  [ "$(cat "$CLIP")" = "alice@example.com" ]
  FZX_PASS_CLIP_TIME=0.5 action otp bank
  [ "$(cat "$CLIP")" = 123456 ]
  ! grep -rqE "$SECRET|alice@|123456|before" "$FZX_RUNTIME_DIR" "$FZX_STATE_DIR" "$FZX_CACHE_DIR" 2> /dev/null || false
  local i
  for ((i = 0; i < 50; i++)); do [[ "$(cat "$CLIP")" == before ]] && break; sleep 0.1; done
  [ "$(cat "$CLIP")" = before ]
  # something copied between two secrets is what the second gives back
  FZX_PASS_CLIP_TIME=60 action clip bank
  printf 'mine' > "$CLIP"
  FZX_PASS_CLIP_TIME=0.3 action clip "web/mail"$'\x1f'3
  for ((i = 0; i < 50; i++)); do [[ "$(cat "$CLIP")" == mine ]] && break; sleep 0.1; done
  [ "$(cat "$CLIP")" = mine ]
  # a timer long gone, its pid another process's now: that one is left alone
  sleep 30 3>&- &
  local other=$!
  printf '%s 1\n' "$other" > "$FZX_RUNTIME_DIR/pass_clip"
  FZX_PASS_CLIP_TIME=0.1 action clip bank
  kill -0 "$other"
  kill "$other"
}

@test "clip: given back though the pane it was copied in closed" {
  local sock="$BATS_TEST_TMPDIR/tmux.sock" i
  printf 'before' > "$CLIP"
  tmux -S "$sock" -f /dev/null new-session -d -x 80 -y 10 cat 3>&-
  tmux -S "$sock" new-window -d "FZX_PASS_CLIP_TIME=2 '$PM/actions.sh' clip bank > '$BATS_TEST_TMPDIR/copied' 2>&1; cat"
  wait_for "$BATS_TEST_TMPDIR/copied"
  [ "$(cat "$CLIP")" = "$SECRET" ]
  tmux -S "$sock" kill-window -t :1
  for ((i = 0; i < 80; i++)); do [[ "$(cat "$CLIP")" == before ]] && break; sleep 0.1; done
  tmux -S "$sock" kill-server
  [ "$(cat "$CLIP")" = before ]
}

@test "type: typed once the focus left this window (X11), from stdin, never an argument; refused when it stayed" {
  unset WAYLAND_DISPLAY
  export DISPLAY=:99 FZX_PASS_TYPE_DELAY=0.1
  printf '1\n2\n' > "$BATS_TEST_TMPDIR/win"
  run action type bank
  [ "$status" -eq 0 ]
  wait_for "$BATS_TEST_TMPDIR/typed"
  [ "$(cat "$BATS_TEST_TMPDIR/typed")" = "$SECRET" ]
  [[ "$(grep xdotool "$CALLS")" != *"$SECRET"* ]]
  # a field's value
  rm -f "$BATS_TEST_TMPDIR/typed" "$BATS_TEST_TMPDIR/win.n"
  run action type "web/mail"$'\x1f'4
  wait_for "$BATS_TEST_TMPDIR/typed"
  [ "$(cat "$BATS_TEST_TMPDIR/typed")" = "https://mail.example.com" ]
  # the focus is still here: nothing typed
  rm -f "$BATS_TEST_TMPDIR/typed" "$BATS_TEST_TMPDIR/win.n"
  printf '1\n1\n' > "$BATS_TEST_TMPDIR/win"
  run action type bank
  [ "$status" -eq 0 ]
  sleep 0.6
  [ ! -e "$BATS_TEST_TMPDIR/typed" ]
  # no tool
  unset DISPLAY
  run action type bank
  [ "$status" -eq 1 ]
  [[ "$output" == *"needs xdotool"* ]]
}

@test "generate: named by the query (trimmed), copied not shown; an existing or bad name refused" {
  printf 'n3w-one\n' > "$PLAIN/web/new"
  run action generate "  web/new  "
  [ "$status" -eq 0 ]
  [ "$(head -1 "$CALLS")" = "pass generate -- web/new 25" ]
  [[ "$output" == "copied the password of web/new;"* && "$output" != *n3w-one* ]]
  [ "$(cat "$CLIP")" = n3w-one ]
  rm -f "$CALLS"
  # no clipboard: the entry is there all the same, and it says so
  rm -f "$BATS_TEST_TMPDIR/norender/pbcopy"
  WAYLAND_DISPLAY= DISPLAY= TMUX= run action generate web/new
  [ "$status" -eq 1 ]
  [[ "$output" == *"web/new is made, but its password was not copied"* ]]
  rm -f "$CALLS"
  run action generate web/mail
  [ "$status" -eq 1 ]
  [[ "$output" == *"web/mail exists"* ]]
  for bad in "" "../x" "/abs" "-f" "dir/"; do
    run action generate "$bad"
    [ "$status" -eq 1 ]
  done
  [ ! -e "$CALLS" ]
}

@test "edit and remove go to pass; edit takes a field for its entry, remove refuses it" {
  action edit "web/mail"$'\x1f'3
  action remove bank
  # a field is not its entry: nothing is removed
  run action remove "web/mail"$'\x1f'1
  [ "$status" -eq 1 ]
  [ "$(cat "$CALLS")" = $'pass edit -- web/mail\npass rm --force -- bank' ]
  run action bogus x
  [ "$status" -eq 2 ]
}

@test "under fzx: enter copies, ctrl-o opens the fields, the actions bound; fields is never cycled to" {
  stub_fzf
  run "$FZX" -m pass
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --accept-nth=3 "* && " ${FZF_ARGS[*]} " == *" --with-nth=2 "* ]]
  [[ "$(fzf_bind enter)" == *"notify clip {+s1}"* ]]
  [[ "$(fzf_bind ctrl-o)" == "ctrl-o:transform:$FZX _cb transform fields {1}" ]]
  [[ "$(fzf_bind alt-c)" == *"otp"* && "$(fzf_bind alt-t)" == "alt-t:become("*"type {+s1})" ]]
  [[ "$(fzf_bind alt-N)" == *"generate {q}"* && "$(fzf_bind alt-x)" == *"remove"* && "$(fzf_bind ctrl-e)" == *"edit"* ]]
  run "$FZX" -m pass:fields --entry web/mail --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"--header=web/mail"* ]]
  load_libs log config components
  fzx::comp_load "$PM"
  fzx::_comp_modes
  [ "${FZX_MODES[*]}" = entries ]
  [ "${FZX_MODES_HIDDEN[*]}" = fields ]
}

@test "menu: applicable with pass and a store; summary counts entries" {
  source "$PM/manifest.sh"
  load_libs log config
  pass::applicable pass
  [ "$(pass::summary pass)" = "2 entries" ]
  FZX_PASS_DIR=/nonexistent run pass::applicable pass
  [ "$status" -ne 0 ]
  FZX_PASS_CMD=nonexistent-pass run pass::applicable pass
  [ "$status" -ne 0 ]
}

@test "clip in tmux's paste buffers (no system clipboard): pasted as any copy, its buffer deleted after the time" {
  local sock="$BATS_TEST_TMPDIR/tmux.sock"
  # no system clipboard: test_helper's pbcopy stub goes too
  rm -f "$BATS_TEST_TMPDIR/norender/pbcopy"
  # the server keeps no bats fd open (bats waits on fd 3); teardown ends it even when the test fails
  tmux -S "$sock" -f /dev/null new-session -d -x 80 -y 10 cat 3>&-
  printf 'older' | tmux -S "$sock" load-buffer -
  FZX_PASS_CLIP_TIME=0.5 WAYLAND_DISPLAY= DISPLAY= TMUX="$sock,1,0" run action clip "web/mail"$'\x1f'3
  [ "$status" -eq 0 ]
  [ "$output" = "copied the user of web/mail; tmux's paste buffer drops it in 0.5s" ]
  # the newest automatic buffer, the one prefix-] pastes
  [ "$(tmux -S "$sock" show-buffer)" = "alice@example.com" ]
  local i
  for ((i = 0; i < 50; i++)); do [[ "$(tmux -S "$sock" show-buffer)" == older ]] && break; sleep 0.1; done
  # gone from the stack, and nothing pushed in its place
  [ "$(tmux -S "$sock" list-buffers -F '#{buffer_sample}')" = older ]
  tmux -S "$sock" kill-server
}

@test "clip without a display: the password and otp codes go to tmux's paste buffers, not pass --clip" {
  local sock="$BATS_TEST_TMPDIR/tmux.sock"
  rm -f "$BATS_TEST_TMPDIR/norender/pbcopy"
  tmux -S "$sock" -f /dev/null new-session -d -x 80 -y 10 cat 3>&-
  export FZX_PASS_CLIP_TIME=30 WAYLAND_DISPLAY= DISPLAY= TMUX="$sock,1,0"
  run action clip bank
  [ "$status" -eq 0 ]
  [ "$output" = "copied the password of bank; tmux's paste buffer drops it in 30s" ]
  [ "$(tmux -S "$sock" show-buffer)" = "$SECRET" ]
  run action otp web/mail
  [ "$status" -eq 0 ]
  [ "$(tmux -S "$sock" show-buffer)" = 123456 ]
  run action clip "web/mail"$'\x1f'6
  [ "$(tmux -S "$sock" show-buffer)" = 123456 ]
  ! grep -q -- '--clip' "$CALLS"
  tmux -S "$sock" kill-server
}

@test "entries: a store that is a link" {
  ln -s "$STORE" "$BATS_TEST_TMPDIR/linked"
  local want
  want="$(FZX_MODE=entries "$FZX_REPO/modules/pass/source.sh" | cut -f1)"
  [ -n "$want" ]
  [ "$(FZX_PASS_DIR="$BATS_TEST_TMPDIR/linked" FZX_MODE=entries "$FZX_REPO/modules/pass/source.sh" | cut -f1)" = "$want" ]
}

@test "rename: asks the entry's new name; the same one, or ctrl-d, moves nothing" {
  export FZX_TTY="$BATS_TEST_TMPDIR/tty"
  printf 'web/post\n' > "$FZX_TTY"
  run action rename web/mail
  [ "$status" -eq 0 ]
  grep -qx 'pass mv -- web/mail web/post' "$CALLS"
  : > "$CALLS"
  printf 'web/mail\n' > "$FZX_TTY"
  run action rename web/mail
  : > "$FZX_TTY"
  run action rename web/mail
  [ ! -s "$CALLS" ]
}

@test "entries: a linked entry and the entries of a linked folder, listed and counted; a link to nothing is not" {
  mkdir -p "$BATS_TEST_TMPDIR/shared"
  echo x > "$BATS_TEST_TMPDIR/shared/wifi.gpg"
  ln -s "$BATS_TEST_TMPDIR/shared" "$STORE/team"
  ln -s bank.gpg "$STORE/bank2.gpg"
  ln -s nowhere.gpg "$STORE/broken.gpg"
  run rows
  [ "$(cut -f1 <<< "$output" | paste -sd' ')" = "bank bank2 team/wifi web/mail" ]
  source "$PM/manifest.sh"
  load_libs log config
  [ "$(pass::summary pass)" = "4 entries" ]
}

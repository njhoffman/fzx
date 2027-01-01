#!/usr/bin/env bats
# the notifications module: rows of notifyd's history and of the open ones, the preview, and the actions, with a stub
# notifyd that serves JSON and records what it is asked to do

load test_helper

NT="$(readlink -f "$BATS_TEST_DIRNAME/../modules/notifications")"

setup() {
  setup_fzx
  command -v jq > /dev/null || skip "jq not installed"
  export NO_COLOR=1 CALLS="$BATS_TEST_TMPDIR/calls" T="$BATS_TEST_TMPDIR"
  mkdir -p "$T/bin"
  : > "$CALLS"
  jq -n --argjson now "$EPOCHSECONDS" '[
    {id: 3, app: "music", summary: "First song", body: "", urgency: "low", received: ($now - 7200.5), closed: "expired", closed_at: ($now - 7190), duplicates: 1, rules: []},
    {id: 5, app: "Build", summary: "a &lt;b&gt; &amp; c", body: "<b>see</b> https://example.com/x?a=1&amp;b=2.<br/>line \u001b[31m2", urgency: "critical", received: ($now - 600.25), closed: "closed", closed_at: ($now - 500), duplicates: 4, rules: ["ci"]},
    {id: 3, app: "music", summary: "Second song", body: "by me", urgency: "low", received: ($now - 60.5), closed: "expired", closed_at: ($now - 50), duplicates: 1, rules: []}]' > "$T/history.json"
  jq -n --argjson now "$EPOCHSECONDS" '[{id: 8, app: "Chat", summary: "Hi", body: "there", urgency: "normal", received: ($now - 5.5), state: "shown", action_labels: {default: "Open"}}]' > "$T/open.json"
  cat > "$T/bin/notifyd" << 'STUB'
#!/usr/bin/env bash
case "$*" in
  "ctl history --json -n 0") cat "$T/history.json" ;;
  "ctl list --json") cat "$T/open.json" ;;
  "ctl list --hidden --json") echo '[]' ;;
  "ctl status") printf 'paused        True\ndisplayed     1\nhistory       3\n' ;;
  *) echo "$*" >> "$CALLS" ;;
esac
STUB
  chmod +x "$T/bin/notifyd"
  export PATH="$T/bin:$PATH"
  OLD="$(jq -r '.[0] | "\(.id)@\(.received)"' "$T/history.json")"
  BUILD="$(jq -r '.[1] | "\(.id)@\(.received)"' "$T/history.json")"
  NEW="$(jq -r '.[2] | "\(.id)@\(.received)"' "$T/history.json")"
}

act() { "$NT/actions.sh" "$@"; }

@test "history: newest first, updates of one apart, markup and escapes gone; by program" {
  run "$NT/source.sh"
  [ "$status" -eq 0 ]
  [ "$(cut -f1 <<< "$output")" = "$NEW"$'\n'"$BUILD"$'\n'"$OLD" ]
  [[ "${lines[0]}" == *"1m music "*"expired"*"Second song  by me"* ]]
  [[ "${lines[1]}" == *"10m Build "*"closed"*"a <b> & c  see https://example.com/x?a=1&b=2. ↵ line "*"[31m2"* ]]
  [[ "$output" != *$'\e'* ]]
  FZX_SORT=app run "$NT/source.sh"
  [ "$(cut -f1 <<< "${lines[0]}")" = "$BUILD" ]
  echo '[]' > "$T/history.json"
  run "$NT/source.sh"
  [[ "$output" == $'\t'*"no notifications kept"* ]]
}

@test "open: with their state; the menu's summaries tell a pause" {
  FZX_MODE=open run "$NT/source.sh"
  [[ "$output" == 8@*"Chat"*"shown"*"Hi  there"* ]]
  FZX_MODE=open run "$NT/preview.sh" "$(cut -f1 <<< "$output")"
  [[ "$output" == "Hi "*"state"*"shown"*"buttons"*"Open"*"there"* ]]
  load_libs log
  source "$NT/manifest.sh"
  [ "$(notifications::summary notifications)" = "3 notifications, paused" ]
  [ "$(notifications::summary notifications:open)" = "1 on screen, paused" ]
}

@test "preview: who, how it ended, the plain text" {
  run "$NT/preview.sh" "$BUILD"
  [[ "${lines[0]}" == "a <b> & c  "* ]]
  [[ "$output" == *"program"*"Build"*"urgency"*"critical"*"ended"*"closed after 1m"*"times"*"4"*"rules"*"ci"*"see https://example.com/x?a=1&b=2."*$'\n'"line "* ]]
  [[ "$output" != *$'\e'* ]]
  run "$NT/preview.sh" 99@1
  [ -z "$output" ]
}

@test "show: the newest version again, an earlier one refused; open: its action; forget and close once per id" {
  act show "$NEW"
  [ "$(cat "$CALLS")" = "ctl pop 3" ]
  run act show "$OLD"
  [ "$status" -ne 0 ]
  [[ "$output" == *"a newer version replaced it"* ]]
  FZX_MODE=open act show 8@1
  [ "$(tail -1 "$CALLS")" = "ctl action 8" ]
  : > "$CALLS"
  act remove "$NEW" "$OLD" "$BUILD"
  [ "$(cat "$CALLS")" = $'ctl forget 3\nctl forget 5' ]
  FZX_MODE=open act remove 8@1
  [ "$(tail -1 "$CALLS")" = "ctl close 8" ]
  run act remove "3; reboot"
  [ "$status" -eq 2 ]
}

@test "hide a program for the time asked, unhide, pause, undo, clear; links; nothing on a note row" {
  echo 2h > "$T/tty"
  FZX_TTY="$T/tty" act hide "$NEW" "$OLD"
  [ "$(cat "$CALLS")" = "ctl hide --app=music --for=2h" ]
  act unhide "$NEW"
  act pause
  act undo
  act clear
  [ "$(tail -4 "$CALLS")" = $'ctl unhide --app=music\nctl toggle\nctl forget --undo\nctl forget --all' ]
  FZX_MODE=open run act clear
  [ "$status" -eq 1 ]
  printf '#!/bin/sh\necho "open $1" >> "$CALLS"\n' > "$T/bin/xdg-open"
  chmod +x "$T/bin/xdg-open"
  act open "$BUILD"
  [ "$(tail -1 "$CALLS")" = "open https://example.com/x?a=1&b=2" ]
  run act open "$NEW"
  [ "$status" -eq 1 ]
  : > "$CALLS"
  act show ""
  [ ! -s "$CALLS" ]
}

@test "copy: one that is gone leaves the clipboard as it is; with others, they are copied and it is said" {
  echo before > "$T/clipboard"
  run act copy 99@1
  [ "$status" -eq 1 ]
  [[ "$output" == *"nothing to copy"* ]]
  [ "$(cat "$T/clipboard")" = before ]
  run act copy "$NEW" 99@1
  [ "$status" -eq 1 ]
  [ "$(cat "$T/clipboard")" = $'Second song\nby me' ]
  act copy "$NEW" "$OLD"
  [ "$(cat "$T/clipboard")" = $'Second song\nby me\nFirst song' ]
}

@test "control characters are blanks in the rows; a bracket opened in an address stays in it" {
  jq --arg b $'a\x01b https://en.test/Foo_(bar)' '.[0].body = $b | .[0].app = "a\u0085b"' "$T/history.json" > "$T/h"
  mv -f "$T/h" "$T/history.json"
  run "$NT/source.sh"
  [[ "$output" == *"a b https://en.test/Foo_(bar)"* ]]
  [[ "$output" != *$'\x01'* && "$output" != *$'\xc2\x85'* ]]
  source "$NT/source.sh" || :
  run jq -nr "$NOTIFICATIONS_JQ"'"https://en.test/Foo_(bar) (https://x.test/y)" | [match(link; "g").string] | join(" ")'
  [ "$output" = "https://en.test/Foo_(bar) https://x.test/y" ]
}

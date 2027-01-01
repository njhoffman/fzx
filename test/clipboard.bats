#!/usr/bin/env bats
# the clipboard module: rows of clipd's history, of what fzx pasted and of the clipboards now, toggles and sorts, the preview, and the
# actions, with a stub clipd that serves JSON and records what it is asked to do

load test_helper

CB="$(readlink -f "$BATS_TEST_DIRNAME/../modules/clipboard")"

setup() {
  setup_fzx
  command -v jq > /dev/null || skip "jq not installed"
  export NO_COLOR=1 CALLS="$BATS_TEST_TMPDIR/calls" T="$BATS_TEST_TMPDIR" FZX_REPO CB
  mkdir -p "$T/bin" "$T/proj/sub"
  : > "$CALLS"
  jq -n --arg proj "$T/proj" --argjson now "$EPOCHSECONDS" '[
    {id: 9, ts: ($now - 120.5), first_ts: ($now - 9000), count: 3, source: "nvim", routes: "clipboard,tmux", size: 31, lines: 2,
     content: "\n  local x = 1\n\treturn x\n", ctx: {file: ($proj + "/sub/a.lua"), lines: "4-5", filetype: "lua"}},
    {id: 7, ts: ($now - 7200), first_ts: ($now - 7200), count: 1, source: "gui", routes: "clipboard", size: 60, lines: 1,
     content: "see https://example.com/a?b=1, and (https://example.org/x).", ctx: {app: "firefox", title: "A \u001b[31mpage"}},
    {id: 3, ts: ($now - 200000), first_ts: ($now - 200000), count: 8, source: "zsh-delete", routes: "", size: 9, lines: 1,
     content: "rm a \u001b]0;x\u0007b", ctx: {cwd: "/elsewhere", branch: "main"}}]' > "$T/history.json"
  jq -n --argjson now "$EPOCHSECONDS" '{slots: {
      clipboard: {text: "same text", concealed: false, targets: [], owner: "xclip", source: "nvim", where: "~/a.lua", age: ($now - 60)},
      primary: {text: "", concealed: true, targets: ["text/plain"], owner: "KeePassXC", source: "", where: "", age: null}},
    tmux: [{name: "buffer1", created: ($now - 60), size: 9, text: "same text"}], in_sync: [["clipboard", "tmux"]]}' > "$T/watch.json"
  cat > "$T/bin/clipd" << 'STUB'
#!/usr/bin/env bash
case "$1 $2" in
  "history --json") cat "$T/history.json" ;;
  "history --show") jq -j --argjson id "$3" '.[] | select(.id == $id) | .content' "$T/history.json" ;;
  "watch --json") cat "$T/watch.json" ;;
  "status --json") echo '{"history": {"entries": 3}, "daemon_pid": 12}' ;;
  yank*) echo "clipd $*" >> "$CALLS"; cat > "$T/clip" ;;
  *) echo "clipd $*" >> "$CALLS" ;;
esac
STUB
  chmod +x "$T/bin/clipd"
  export PATH="$T/bin:$PATH"
}

ids() { cut -f1 <<< "$output" | tr '\n' ' '; }
act() { "$CB/actions.sh" "$@"; }

@test "history: age, source, times, lines, where and the text on one line; no escape gets through; sorts" {
  run "$CB/source.sh"
  [ "$status" -eq 0 ]
  [ "$(ids)" = "9 7 3 " ]
  [[ "${lines[0]}" == *"  2m nvim         3x      2 "*"proj/sub/a.lua:4-5 "*"local x = 1 ↵ return x"* ]]
  [[ "${lines[1]}" == *"  2h gui  "*"firefox: A"*"[31mpage"*"see https://example.com"* ]]
  [[ "${lines[2]}" == *"  2d zsh-dele"*"8x"*"/elsewhere (main)"*"rm a "*"]0;x b"* ]]
  [[ "$output" != *$'\e'* && "$output" != *$'\a'* ]]
  [ "$(cut -f3 <<< "${lines[0]}")" = "local x = 1 ↵ return x" ]
  FZX_SORT=used run "$CB/source.sh"
  [ "$(ids)" = "3 9 7 " ]
  FZX_SORT=lines run "$CB/source.sh"
  [ "$(ids)" = "9 7 3 " ]
  FZX_SORT=source FZX_SORT_HEADER=1 run "$CB/source.sh"
  [ "$(ids | tr -s ' ')" = " 7 9 3 " ]
  [[ "${lines[0]}" == *AGE*SOURCE*USED*LINES*FROM*TEXT* ]]
}

@test "history toggles: copied in this project, several lines, web addresses; an empty list says why" {
  git init -q "$T/proj"
  cd "$T/proj/sub"
  FZX_TOGGLES=here run "$CB/source.sh"
  [ "$(ids)" = "9 " ]
  FZX_TOGGLES=multiline run "$CB/source.sh"
  [ "$(ids)" = "9 " ]
  FZX_TOGGLES=links run "$CB/source.sh"
  [ "$(ids)" = "7 " ]
  FZX_TOGGLES="links multiline" run "$CB/source.sh"
  [[ "$output" == $'\t'*"no copies match"* ]]
  echo '[]' > "$T/history.json"
  run "$CB/source.sh"
  [[ "$output" == $'\t'*"nothing copied yet"* ]]
}

@test "now: what each clipboard holds, the ones that hold the same marked, a secret not shown" {
  FZX_MODE=now run "$CB/source.sh"
  [ "$status" -eq 0 ]
  [ "$(ids)" = "clipboard primary tmux " ]
  [[ "${lines[0]}" == *"clipboard   =   1m nvim ~/a.lua"*"same text"* ]]
  [[ "${lines[1]}" == *"KeePassXC"*"hidden: its program marked it as secret"* ]]
  [[ "${lines[2]}" == *"tmux        ="*"buffer1"*"same text"* ]]
}

@test "without clipd it says so; not in the menu" {
  mkdir "$T/none"
  local t
  for t in bash env dirname readlink jq cat awk sed git tr cut date stdbuf mkdir rm id grep; do ln -s "$(command -v "$t")" "$T/none/$t"; done
  PATH="$T/none" run "$CB/source.sh"
  [ "$status" -ne 0 ]
  [[ "$output" == *"clipd is not installed"* ]]
  source "$CB/manifest.sh"
  clipboard::applicable
  PATH="$T/none" run clipboard::applicable
  [ "$status" -ne 0 ]
  load_libs log
  [ "$(clipboard::summary clipboard)" = "3 copies" ]
  [ "$(clipboard::summary clipboard:now)" = "clipd is recording" ]
}

@test "preview: where and when, then the text as it is, without its escapes" {
  run "$CB/preview.sh" 9
  [[ "${lines[0]}" == "nvim  "* ]]
  [[ "$output" == *"copied"*"3 times, first "*"size"*"2 lines, 31 bytes"*"file"*"/proj/sub/a.lua:4-5"*"  local x = 1"*"return x"* ]]
  run "$CB/preview.sh" 3
  [[ "$output" == *"in"*"/elsewhere"*"branch"*"main"* && "$output" != *$'\e'* && "$output" != *$'\a'* ]]
  FZX_MODE=now run "$CB/preview.sh" primary
  [[ "$output" == "primary"*"holds"*"marked it as secret"* ]]
  FZX_MODE=now run "$CB/preview.sh" tmux
  [[ "$output" == *"same as"*"same text"* ]]
  run "$CB/preview.sh" 55
  [ -z "$output" ]
}

@test "copy: one entry goes back as itself, several are joined, a selection's text is copied to all; one line; edited" {
  act copy 9
  [ "$(cat "$CALLS")" = "clipd history --copy 9" ]
  act pick 7 3
  [ "$(tail -1 "$CALLS")" = "clipd yank --source history" ]
  [ "$(cat "$T/clip")" = $'see https://example.com/a?b=1, and (https://example.org/x).\nrm a \e]0;x\ab' ]
  FZX_MODE=now act copy tmux
  [ "$(cat "$T/clip")" = "same text" ]
  act oneline 9
  [ "$(cat "$T/clip")" = "local x = 1 return x" ]
  printf '#!/bin/sh\necho edited > "$2"\n' > "$T/bin/ed-stub"
  chmod +x "$T/bin/ed-stub"
  EDITOR=ed-stub FZX_TTY=/dev/null act edit 7
  [ "$(cat "$T/clip")" = edited ]
  # a note row has no id
  : > "$CALLS"
  act copy ""
  [ ! -s "$CALLS" ]
}

@test "paste: into the pane fzx was opened from, elsewhere printed" {
  printf '#!/bin/sh\necho "tmux $*" >> "$CALLS"\n[ "$1" = load-buffer ] && cat > "$T/buf"\nexit 0\n' > "$T/bin/tmux"
  chmod +x "$T/bin/tmux"
  TMUX="" run act paste 9
  [ "$output" = $'\n  local x = 1\n\treturn x' ]
  TMUX=/tmp/t,1,0 FZX_ORIGIN_PANE=%4 act paste 7
  [[ "$(cat "$T/buf")" == "see https"* ]]
  grep -q 'paste-buffer -p -d -b fzx-clipboard -t %4' "$CALLS"
}

@test "open: each web address once, what ends the sentence left out; save as a snippet; forget one, all, none in now" {
  printf '#!/bin/sh\necho "open $1" >> "$CALLS"\n' > "$T/bin/xdg-open"
  chmod +x "$T/bin/xdg-open"
  act open 7 7
  [ "$(grep '^open' "$CALLS")" = $'open https://example.com/a?b=1\nopen https://example.org/x' ]
  run act open 9
  [ "$status" -eq 1 ]
  echo mine > "$T/tty"
  FZX_TTY="$T/tty" act save 9
  [[ "$(cat "$FZX_STATE_DIR"/snippets/saved/*/value)" == *"local x = 1"* ]]
  act remove 9 7
  [ "$(tail -2 "$CALLS")" = $'clipd history --delete 9\nclipd history --delete 7' ]
  FZX_MODE=now run act remove tmux
  [ "$status" -eq 1 ]
  FZX_MODE=now run act clear
  [ "$status" -eq 1 ]
  act clear
  [ "$(tail -1 "$CALLS")" = "clipd history --clear" ]
}

@test "under fzx: the keys; the copies stay out of the log and off the disk" {
  stub_fzf
  run "$FZX" -m clipboard
  read_fzf_args
  [[ "$(fzf_bind enter)" == *"action pick {+s1}"* && "$(fzf_bind alt-v)" == *paste* && "$(fzf_bind alt-Y)" == *oneline* ]]
  "$FZX" --keep -m clipboard
  local sid
  sid="$(basename "$(session_dirs)")"
  FZX_SESSION="$sid" run "$FZX" _cb load
  [ "$status" -eq 0 ]
  [[ "$output" == *"local x = 1"* ]]
  FZX_SESSION="$sid" "$FZX" _cb action copy 9 --fzx-confirm-- "local x = 1"
  run grep -rl "local x = 1" "$FZX_STATE_DIR"
  [ -z "$output" ]
}

@test "open: a web address keeps the closing bracket that opened in it" {
  printf '#!/bin/sh\necho "open $1" >> "$CALLS"\n' > "$T/bin/xdg-open"
  chmod +x "$T/bin/xdg-open"
  jq '.[1].content = "https://a.test/Foo_(bar), (https://a.test/Foo_(baz)). [x](https://a.test/md) http://[::1]:80/x {https://a.test/b}"' \
    "$T/history.json" > "$T/h" && mv "$T/h" "$T/history.json"
  act open 7
  [ "$(grep '^open' "$CALLS")" = "$(printf 'open %s\n' 'https://a.test/Foo_(bar)' 'https://a.test/Foo_(baz)' https://a.test/md \
    'http://[::1]:80/x' https://a.test/b)" ]
}

@test "a copy that is gone: nothing is copied, pasted or saved of the others" {
  # clipd's answer to an entry it no longer has
  sed -i 's|^  "history --show").*|  "history --show") jq -ej --argjson id "$3" ".[] \| select(.id == \\$id) \| .content" "$T/history.json" ;;|' "$T/bin/clipd"
  : > "$CALLS"
  local a
  for a in pick copy oneline paste open; do
    run act "$a" 7 99
    [ "$status" -ne 0 ] && [[ "$output" != *example* ]] || false
  done
  [ ! -s "$CALLS" ] && [ ! -e "$T/clip" ] || false
  # both there: as before, the last line break kept
  act pick 7 9
  [ "$(cat "$T/clip"; printf x)" = $'see https://example.com/a?b=1, and (https://example.org/x).\n\n  local x = 1\n\treturn x\nx' ]
}

@test "8-bit control characters reach neither the rows nor the preview's facts; what is not one stays" {
  jq '.[1].content = "a\u009b31mb\u0085c é" | .[1].ctx.title = "t\u009b31m"' "$T/history.json" > "$T/h" && mv "$T/h" "$T/history.json"
  run "$CB/source.sh"
  [[ "${lines[1]}" == *'a 31mb c é'* && "$output" != *$'\u009b'* ]]
  run "$CB/preview.sh" 7
  [[ "$output" == *'31m'* && "$output" != *$'\u009b'* ]]
}

# the pastes: a small one from capture, an older one of three lines with an address from the tmux module
pastes() {
  H="$FZX_STATE_DIR/snippets/history"
  mkdir -p "$H"
  P1="$((EPOCHSECONDS - 60))000000000.capture" P2="$((EPOCHSECONDS - 7200))000000000.tmux"
  printf 'short \e[31mred' > "$H/$P1"
  printf 'see https://example.com/x\n\tb\nc\n' > "$H/$P2"
}

@test "pastes: newest first with age, source, lines and the text; sorts and toggles; files that are no pastes left out" {
  pastes
  printf x > "$H/18.x"
  printf x > "$H/17notes"
  FZX_MODE=pastes run "$CB/source.sh"
  [ "$status" -eq 0 ]
  [ "$(ids)" = "$P1 $P2 " ]
  [[ "${lines[0]}" == *"  1m capture "*"short  [31mred"* ]]
  [[ "${lines[1]}" == *"  2h tmux           3 see https://example.com/x ↵ b ↵ c"* && "$output" != *$'\e'* ]]
  FZX_MODE=pastes FZX_SORT=lines FZX_SORT_HEADER=1 run "$CB/source.sh"
  [ "$(ids | tr -s ' ')" = " $P2 $P1 " ]
  [[ "${lines[0]}" == *AGE*SOURCE*LINES*TEXT* && "${lines[0]}" != *USED* && "${lines[0]}" != *FROM* ]]
  FZX_MODE=pastes FZX_TOGGLES="links multiline here" run "$CB/source.sh"
  [ "$(ids)" = "$P2 " ]
  rm "$H/$P2"
  FZX_MODE=pastes FZX_TOGGLES=links run "$CB/source.sh"
  [[ "$output" == $'\t'*"no pastes match"* ]]
  rm -r "$H"
  FZX_MODE=pastes run "$CB/source.sh"
  [[ "$output" == $'\t'*"nothing pasted yet"* ]]
}

@test "pastes: preview, copy, one line, save, forget one and all; an id cannot leave the directory" {
  pastes
  export FZX_MODE=pastes
  run "$CB/preview.sh" "$P2"
  [[ "${lines[0]}" == "tmux  "* && "$output" == *"size"*"3 lines, 31 bytes"*"see https://example.com/x"* ]]
  act copy "$P2"
  [ "$(tail -1 "$CALLS")" = "clipd yank --source history" ]
  [ "$(cat "$T/clip"; printf x)" = $'see https://example.com/x\n\tb\nc\nx' ]
  act oneline "$P2"
  [ "$(cat "$T/clip")" = "see https://example.com/x b c" ]
  echo mine > "$T/tty"
  FZX_TTY="$T/tty" act save "$P2"
  [[ "$(cat "$FZX_STATE_DIR"/snippets/saved/*/value)" == "see https"* ]]
  echo secret > "$FZX_STATE_DIR/1700000000000000000.x"
  run act copy ../../1700000000000000000.x
  [ "$status" -ne 0 ]
  run act copy 1700000000000000000./../../x
  [ "$status" -ne 0 ]
  : > "$CALLS"
  act remove "$P1"
  [ "$(ls "$H")" = "$P2" ]
  act clear
  [ ! -e "$H" ]
  # clipd's history is not touched, nor the saved snippet
  [ ! -s "$CALLS" ]
  [ -e "$FZX_STATE_DIR"/snippets/saved/*/value ]
}

@test "pastes: alt-v records what it pasted into a pane, not what it printed" {
  printf '#!/bin/sh\n[ "$1" = load-buffer ] && cat > "$T/buf"\nexit 0\n' > "$T/bin/tmux"
  chmod +x "$T/bin/tmux"
  H="$FZX_STATE_DIR/snippets/history"
  TMUX="" run act paste 9
  [ ! -e "$H" ]
  TMUX=/tmp/t,1,0 FZX_ORIGIN_PANE=%4 act paste 9
  [ "$(cat "$H"/*.clipboard; printf x)" = $'\n  local x = 1\n\treturn x\nx' ]
  # pasted again from the pastes: one entry still, now the newest
  local old
  old="$(ls "$H")"
  FZX_MODE=pastes TMUX=/tmp/t,1,0 FZX_ORIGIN_PANE=%4 act paste "$old"
  [ "$(ls "$H" | wc -l)" -eq 1 ]
  [ "$(ls "$H")" != "$old" ]
}

@test "pastes: in the menu once something was pasted, with the count, without clipd too" {
  load_libs log
  source "$CB/manifest.sh"
  run clipboard::applicable clipboard:pastes
  [ "$status" -ne 0 ]
  pastes
  rm "$T/bin/clipd"
  hash -r
  clipboard::applicable clipboard:pastes
  [ "$(clipboard::summary clipboard:pastes)" = "2 pastes" ]
}

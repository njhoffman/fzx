#!/usr/bin/env bats
# the transcript module over a stub claude-log (FZX_TRANSCRIPT_CMD): it records its arguments and prints canned
# entries, sessions and previews, so the tests need no Claude Code transcripts or ~/.shell

load test_helper

TR="$(readlink -f "$BATS_TEST_DIRNAME/../modules/transcript")"

setup() {
  setup_fzx
  export NO_COLOR=1 FZX_ICONS=none TZ=UTC
  CALLS="$BATS_TEST_TMPDIR/calls" TRANS="$BATS_TEST_TMPDIR/s1.jsonl"
  export CALLS TRANS
  : > "$TRANS"
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/claude-log" << 'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$CALLS"
case " $* " in
  *" sessions "*--json*) printf '[{"session": "s1", "live": true, "tmux": "main:@1.%%42"}, {"session": "s2", "live": false}]\n' ;;
  *" sessions "*) printf 's1\t2026-12-05T01:00\t● 12-05 01:00  demo  /src/demo\ns2\t2026-12-04T09:00\t  12-04 09:00  old  /src/old\n' ;;
  *" nope "*) exit 1 ;;
  *" --path "*) printf '%s\n' "$TRANS" ;;
  *" --show "*) a="$*" && printf 'show %s\n' "${a##*--show }" ;;
  *" --plain "*) printf 'conversation of %s\n' "$*" ;;
  *) printf '0\tprompt\t10:00 ❯ first\n1\treply\t10:01 ● answer\n2\trecap\t10:05 ※ recap\n' ;;
esac
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/claude-log"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH" FZX_TRANSCRIPT_CMD=claude-log
  # a session directory of its own for the standalone scripts (no watcher unless a test starts one)
  export FZX_SESSION_DIR="$BATS_TEST_TMPDIR/sess" FZX_TRANSCRIPT_WATCH=0
  mkdir -p "$FZX_SESSION_DIR/state"
}

src() { bash "$TR/source.sh" "$@"; }

@test "log: newest first; the mode and toggles pick the kinds claude-log lists" {
  run src --session s1
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'2\trecap\t10:05 ※ recap' ]
  [ "${lines[2]}" = $'0\tprompt\t10:00 ❯ first' ]
  [[ "$(tail -1 "$CALLS")" == "--file $TRANS --kinds prompt,reply,recap,compact --no-color" ]]
  FZX_TOGGLES="tools turns" src > /dev/null
  [[ "$(tail -1 "$CALLS")" == *"--kinds prompt,reply,recap,compact,tool,turn "* ]]
  FZX_MODE=prompts FZX_TOGGLES=notices src > /dev/null
  [[ "$(tail -1 "$CALLS")" == *"--kinds prompt,notice "* ]]
  FZX_MODE=all FZX_TOGGLES=tools src > /dev/null
  [[ "$(tail -1 "$CALLS")" == *"--kinds prompt,reply,recap,notice,tool,turn,compact "* ]]
}

@test "the first load pins the transcript: later loads read it whatever the args; none found is an error" {
  src --session s1 > /dev/null
  [ "$(cat "$FZX_SESSION_DIR/state/transcript_path")" = "$TRANS" ]
  [ "$(grep -c -- '--path' "$CALLS")" -eq 1 ]
  src --session s2 > /dev/null
  [ "$(grep -c -- '--path' "$CALLS")" -eq 1 ]
  rm "$FZX_SESSION_DIR/state/transcript_path"
  run src --session nope
  [ "$status" -eq 1 ]
  [[ "$output" == *"no Claude Code session found for --session nope"* ]]
}

@test "sessions: one row per session, its id first" {
  FZX_MODE=sessions run src
  [ "${lines[0]}" = $'s1\tsession\t● 12-05 01:00  demo  /src/demo' ]
  [ "${#lines[@]}" -eq 2 ]
}

@test "preview: an entry is claude-log --show on the pinned transcript; a session its id, path and conversation" {
  printf '%s' "$TRANS" > "$FZX_SESSION_DIR/state/transcript_path"
  run bash "$TR/preview.sh" 1 reply
  [ "$output" = "show 1 --no-color" ]
  [[ "$(tail -1 "$CALLS")" == "--file $TRANS --show 1 --no-color" ]]
  run bash "$TR/preview.sh" s2 session
  [ "${lines[0]}" = s2 ]
  [ "${lines[1]}" = "$TRANS" ]
  [[ "${lines[2]}" == "conversation of --file $TRANS --kinds prompt,reply,recap --plain"* ]]
}

@test "actions: view pages the entries, text copies them, pane goes to the running Claude's pane" {
  printf '%s' "$TRANS" > "$FZX_SESSION_DIR/state/transcript_path"
  PAGER=cat run bash "$TR/actions.sh" view -- 1 2
  [ "$output" = "$(printf 'show 1 --no-color\n\nshow 2 --no-color')" ]
  DISPLAY=:0 run bash "$TR/actions.sh" text -- 1
  [ "$output" = "copied 1 entry" ]
  [ "$(cat "$BATS_TEST_TMPDIR/clipboard")" = "show 1 --no-color" ]
  # ctrl-y: the same text, not the entry's place; in sessions the session ids
  : > "$BATS_TEST_TMPDIR/clipboard"
  DISPLAY=:0 run bash "$TR/actions.sh" copy -- 2
  [ "$output" = "copied 1 entry" ]
  [ "$(cat "$BATS_TEST_TMPDIR/clipboard")" = "show 2 --no-color" ]
  FZX_MODE=sessions DISPLAY=:0 run bash "$TR/actions.sh" copy -- s1 s2
  [ "$output" = "copied 2 session ids" ]
  [ "$(cat "$BATS_TEST_TMPDIR/clipboard")" = $'s1\ns2' ]
  printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s/tmux.calls"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/tmux"
  chmod +x "$BATS_TEST_TMPDIR/bin/tmux"
  # the pinned transcript's file name is the session id
  printf '%s' "$BATS_TEST_TMPDIR/s1.jsonl" > "$FZX_SESSION_DIR/state/transcript_path"
  TMUX=/tmp/x run bash "$TR/actions.sh" pane -- 1
  [ "$output" = "went to %42" ]
  [[ "$(cat "$BATS_TEST_TMPDIR/tmux.calls")" == "switch-client -t %42 ; select-window -t %42 ; select-pane -t %42" ]]
  FZX_MODE=sessions TMUX=/tmp/x run bash "$TR/actions.sh" pane -- s2
  [ "$status" -eq 1 ]
  [[ "$output" == *"not running in tmux"* ]]
  run bash "$TR/actions.sh" pane -- 1
  [[ "$output" == *"needs tmux"* ]]
}

@test "actions: view and text write their file through fzx::mktemp, and leave nothing, even with no session" {
  run bash "$TR/actions.sh" text -- 1
  [ "$status" -eq 1 ]
  [[ "$output" == *"no session resolved"* ]]
  printf '%s' "$TRANS" > "$FZX_SESSION_DIR/state/transcript_path"
  PAGER=cat run bash "$TR/actions.sh" view -- 1
  [ "$output" = "show 1 --no-color" ]
  [ -z "$(find "$FZX_SESSION_DIR" /tmp -maxdepth 1 -name 'transcript_view.*' 2> /dev/null)" ]
  [ -z "$(ls -A "$FZX_CACHE_DIR/tmp" 2> /dev/null)" ]
}

@test "under fzx: an entry is its id across reloads; enter, alt-p, alt-c bound; enter on an entry pages it" {
  stub_fzf
  run "$FZX" -m transcript --session s1 --keep
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --id-nth=1 "* && " ${FZF_ARGS[*]} " == *" --accept-nth=1 "* ]]
  [[ "$(fzf_bind enter)" == "enter:transform:$FZX _cb transform enter {1} {2}"* ]]
  [[ "$(fzf_bind alt-t)" == *"pane"* && "$(fzf_bind alt-Y)" == *"text"* && "$(fzf_bind alt-v)" == *"view"* ]]
  # ctrl-y runs this module's copy (the entry's text), not the built-in (its place: "1")
  [[ "$(fzf_bind ctrl-y)" == *"_cb notify copy {+s1}"* ]]
  local sid
  sid="$(basename "$(session_dirs | head -1)")"
  printf '%s' "$TRANS" > "$FZX_RUNTIME_DIR/sessions/$sid/state/transcript_path"
  FZX_SESSION="$sid" DISPLAY=:0 "$FZX" _cb notify copy 1 > /dev/null 2>&1 || true
  [ "$(cat "$BATS_TEST_TMPDIR/clipboard")" = "show 1 --no-color" ]
  source "$FZX_REPO/lib/core.sh"
  fzx::require log config
  source "$TR/actions.sh"
  [ "$(transcript::transform enter 3 reply)" = "execute($FZX _cb action view 3)" ]
  [ -z "$(transcript::transform enter "" reply)" ]
}

# watch_bg: the watcher over $SOCK and the list file, in a process group of its own (WATCH_PID); curl records
# the posts and answers fzf's state with position $BATS_TEST_TMPDIR/pos
watch_bg() {
  export FZX_WATCH_READY="$BATS_TEST_TMPDIR/watch-ready"
  rm -f "$FZX_WATCH_READY"
  cat > "$BATS_TEST_TMPDIR/bin/curl" << STUB
#!/usr/bin/env bash
if [[ " \$* " == *" -X POST "* ]]; then printf '%s\n' "\${@: -1}" >> "$BATS_TEST_TMPDIR/posts"; date +%s.%N >> "$BATS_TEST_TMPDIR/posts_t"
else printf '{"position": %s, "query": ""}\n' "\$(cat "$BATS_TEST_TMPDIR/pos")"; fi
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/curl"
  SOCK="$BATS_TEST_TMPDIR/s.sock"
  /usr/bin/python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$SOCK"
  printf '%s\n' "$TRANS" > "$BATS_TEST_TMPDIR/list"
  setsid bash -c 'source "$1/lib/core.sh"; fzx::require log; source "$2/source.sh"; transcript::watch "$3" "$4"' _ \
    "$FZX_REPO" "$TR" "$SOCK" "$BATS_TEST_TMPDIR/list" 3>&- &
  WATCH_PID=$!
  # until it sees changes
  local i
  for ((i = 0; i < 300; i++)); do [ -e "$FZX_WATCH_READY" ] && return 0; sleep 0.1; done
  return 1
}

posts_reach() {
  local i
  for ((i = 0; i < 200; i++)); do
    (($(cat "$BATS_TEST_TMPDIR/posts" 2> /dev/null | wc -l) >= $1)) && return 0
    sleep 0.1
  done
  return 1
}

@test "watcher: a grown transcript reloads; on the newest entry it moves to the new one, elsewhere it stays" {
  export FZX_TRANSCRIPT_WATCH_INOTIFY=0 FZX_TRANSCRIPT_WATCH_POLL=0.2 FZX_TRANSCRIPT_WATCH_GAP=0.1
  echo 0 > "$BATS_TEST_TMPDIR/pos"
  watch_bg
  printf '{"type": "user"}\n' >> "$TRANS"
  posts_reach 1
  [ "$(sed -n 1p "$BATS_TEST_TMPDIR/posts")" = "reload-sync($FZX _cb source)+first" ]
  echo 4 > "$BATS_TEST_TMPDIR/pos"
  printf '{"type": "assistant"}\n' >> "$TRANS"
  posts_reach 2
  [ "$(sed -n 2p "$BATS_TEST_TMPDIR/posts")" = "track-current+reload-sync($FZX _cb source)" ]
  # fzf gone: the watcher ends by itself
  rm "$SOCK"
  local i
  for ((i = 0; i < 50; i++)); do kill -0 "$WATCH_PID" 2> /dev/null || break; sleep 0.1; done
  ! kill -0 "$WATCH_PID" 2> /dev/null || false
}

@test "watcher: reloads are paced by the last load's time; writes in the wait make one reload after it" {
  command -v inotifywait > /dev/null || skip "no inotifywait"
  export FZX_TRANSCRIPT_WATCH_GAP=0.1
  echo 0 > "$BATS_TEST_TMPDIR/pos"
  # a load took 1.5s: reloads at least 3s apart
  echo 1500000 > "$BATS_TEST_TMPDIR/transcript_load_us"
  watch_bg
  printf '{"type": "user"}\n' >> "$TRANS"
  posts_reach 1
  local i
  for ((i = 0; i < 4; i++)); do printf '{"type": "assistant"}\n' >> "$TRANS"; sleep 0.3; done
  posts_reach 2
  sleep 1
  [ "$(wc -l < "$BATS_TEST_TMPDIR/posts")" -eq 2 ]
  awk 'NR == 1 { a = $1 } NR == 2 { exit !($1 - a >= 2.9) }' "$BATS_TEST_TMPDIR/posts_t"
  rm "$SOCK"
  for ((i = 0; i < 150; i++)); do kill -0 "$WATCH_PID" 2> /dev/null || break; sleep 0.1; done
}

@test "load: its time is kept for the watcher's pace" {
  src --session s1 > /dev/null
  [[ "$(cat "$FZX_SESSION_DIR/state/transcript_load_us")" =~ ^[0-9]+$ ]]
}

@test "preview: an entry is cached while the transcript keeps its size and width" {
  printf '%s' "$TRANS" > "$FZX_SESSION_DIR/state/transcript_path"
  printf 'x\n' > "$TRANS"
  bash "$TR/preview.sh" 1 reply > /dev/null
  run bash "$TR/preview.sh" 1 reply
  [ "$output" = "show 1 --no-color" ]
  [ "$(grep -c -- '--show 1 ' "$CALLS")" -eq 1 ]
  FZF_PREVIEW_COLUMNS=33 bash "$TR/preview.sh" 1 reply > /dev/null
  [ "$(grep -c -- '--show 1 ' "$CALLS")" -eq 2 ]
  printf 'y\n' >> "$TRANS"
  bash "$TR/preview.sh" 1 reply > /dev/null
  [ "$(grep -c -- '--show 1 ' "$CALLS")" -eq 3 ]
  # another entry is its own
  run bash "$TR/preview.sh" 2 reply
  [ "$output" = "show 2 --no-color" ]
}

@test "preview: a long session's conversation comes from the transcript's end, the whole file when that is short" {
  head -c 5000 /dev/zero | tr '\0' 'x' > "$TRANS"
  export FZX_TRANSCRIPT_TAIL_BYTES=1000
  FZF_PREVIEW_LINES=1 run bash "$TR/preview.sh" s1 session
  [[ "${lines[2]}" == "conversation of --file "* && "${lines[2]}" != *"--file $TRANS "* ]]
  [ "$(grep -c -- '--plain' "$CALLS")" -eq 1 ]
  # the stub says one line: fewer than 5, so the whole transcript is read
  : > "$CALLS"
  FZF_PREVIEW_LINES=5 run bash "$TR/preview.sh" s1 session
  [[ "$(grep -- '--plain' "$CALLS" | tail -1)" == "--file $TRANS "* ]]
  [ "$(grep -c -- '--plain' "$CALLS")" -eq 2 ]
  # a short transcript is read once, whole
  : > "$CALLS"
  printf 'x\n' > "$TRANS"
  FZF_PREVIEW_LINES=5 run bash "$TR/preview.sh" s1 session
  [ "$(grep -c -- '--plain' "$CALLS")" -eq 1 ]
  [[ "$(grep -- '--plain' "$CALLS")" == "--file $TRANS "* ]]
}

@test "watcher under fzx: started by a load in a session, kept across reloads, stopped in sessions mode" {
  unset FZX_SESSION_DIR FZX_TRANSCRIPT_WATCH
  stub_fzf
  run "$FZX" -m transcript --keep --session s1
  local sid dir pgid i
  sid="$(basename "$(session_dirs)")" dir="$FZX_RUNTIME_DIR/sessions/$sid"
  /usr/bin/python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$dir/fzf.sock"
  FZX_TRANSCRIPT_WATCH_INOTIFY=0 FZX_SESSION="$sid" "$FZX" _cb source > /dev/null
  pgid="$(cat "$dir/state/bg_pgid")"
  kill -0 -- "-$pgid"
  [ "$(cat "$dir/state/transcript_watch")" = "$TRANS" ]
  FZX_SESSION="$sid" "$FZX" _cb source > /dev/null
  [ "$(cat "$dir/state/bg_pgid")" = "$pgid" ]
  printf sessions > "$dir/state/mode"
  FZX_SESSION="$sid" "$FZX" _cb source > /dev/null
  [ ! -e "$dir/state/bg_pgid" ]
  for ((i = 0; i < 30; i++)); do kill -0 -- "-$pgid" 2> /dev/null || break; sleep 0.1; done
  ! kill -0 -- "-$pgid" 2> /dev/null || false
}

@test "menu: applicable with claude-log; summary counts sessions whose Claude is alive" {
  source "$TR/manifest.sh"
  transcript::applicable transcript
  export CLAUDE_CONFIG_DIR="$BATS_TEST_TMPDIR/claude"
  mkdir -p "$CLAUDE_CONFIG_DIR/sessions"
  printf '{}' > "$CLAUDE_CONFIG_DIR/sessions/$$.json"
  printf '{}' > "$CLAUDE_CONFIG_DIR/sessions/999999999.json"
  [ "$(transcript::summary transcript)" = "1 running" ]
  FZX_TRANSCRIPT_CMD=nonexistent-claude-log run transcript::applicable transcript
  [ "$status" -ne 0 ]
}

@test "completion: session ids in sessions; an entry's number is no word" {
  unset FZX_SESSION_DIR
  run --separate-stderr "$FZX" rows transcript:sessions < /dev/null
  [[ "$output" == *s1*s2* ]]
  local m
  for m in log prompts all; do
    run --separate-stderr "$FZX" rows "transcript:$m" < /dev/null
    [ "$status" -eq 3 ]
    [ -z "$output" ]
  done
}

@test "under fzx: another project's newest session is named in the header; not with one here or above, nor one asked for" {
  stub_fzf
  unset FZX_SESSION_DIR
  export CLAUDE_CONFIG_DIR="$BATS_TEST_TMPDIR/claude"
  mkdir -p "$CLAUDE_CONFIG_DIR/projects" "$BATS_TEST_TMPDIR/here_now/sub"
  cd "$BATS_TEST_TMPDIR/here_now/sub"
  printf '%s\n' '{"type":"mode"}' "{\"type\":\"user\",\"cwd\":\"$HOME/src/other\"}" > "$TRANS"
  "$FZX" -m transcript > /dev/null
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --header=no session in this project: the newest one, of ~/src/other"* ]]
  "$FZX" -m transcript --session s1 > /dev/null
  read_fzf_args
  [[ "${FZF_ARGS[*]}" != *"no session in this project"* ]]
  local key="$BATS_TEST_TMPDIR/here_now"
  mkdir -p "$CLAUDE_CONFIG_DIR/projects/${key//[^A-Za-z0-9]/-}"
  : > "$CLAUDE_CONFIG_DIR/projects/${key//[^A-Za-z0-9]/-}/a.jsonl"
  "$FZX" -m transcript > /dev/null
  read_fzf_args
  [[ "${FZF_ARGS[*]}" != *"no session in this project"* ]]
}

@test "a session without entries: a note says so" {
  printf '#!/bin/sh\ncase " $* " in *" --path "*) echo "$TRANS" ;; esac\n' > "$BATS_TEST_TMPDIR/bin/claude-log"
  run src --session s1
  [ "$status" -eq 0 ]
  [ "$output" = $'\t\tnothing in the session yet of what this mode lists' ]
}

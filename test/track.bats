#!/usr/bin/env bats
# the cursor stays on its item across reloads: FZX_ID_NTH, fzx::reload_action

load test_helper

setup() { setup_fzx; }

TRACK='transform([[ ${FZF_POS:-1} -gt 1 ]] && echo track-current)+'

act() { # act <id nth> <mode> [moved]
  bash -c 'source "$1/lib/core.sh"; fzx::require log session config opts; FZX_PROMPT="" FZX_PROMPT_LOADING=""
    FZX_ID_NTH="$2" FZX_MODE="$3"; declare -A FZX_ID_NTHS=([grep]=1,2 [off]=""); fzx::reload_action CMD out "${4:-}"
    printf "%s\n" "$out"' _ "$FZX_REPO" "$@"
}

@test "reload_action: follows the item in modules that name one, not when the list is another" {
  [ "$(act "" main)" = "reload(CMD)" ]
  [ "$(act 1 main)" = "${TRACK}reload(CMD)" ]
  [ "$(act 1 main moved)" = "reload(CMD)" ]
  # per mode: one with its own, one without
  [ "$(act "" grep)" = "${TRACK}reload(CMD)" ]
  [ "$(act 1 off)" = "reload(CMD)" ]
}

@test "the launch names the fields: the module's, the mode's, none without" {
  run "$FZX" -m systemd --dry-run
  [[ "$output" == *"--id-nth=1 "* ]]
  run "$FZX" -m files:grep --dry-run
  [[ "$output" == *"--id-nth=1,2 "* ]]
  run "$FZX" -m capture --dry-run
  [[ "$output" != *"--id-nth"* ]]
}

@test "the reload key follows the item; a mode switch does not, a sort does" {
  run "$FZX" -m ps --dry-run
  [[ "$output" == *'[[ ${FZF_POS:-1} -gt 1 ]] && echo track-current)+'*"_cb source)"* ]]
  stub_fzf
  "$FZX" --keep -m ps
  local sid
  sid="$(basename "$(session_dirs)")"
  run env FZX_SESSION="$sid" "$FZX" _cb sort mem
  [[ "$output" == *"track-current)+"*"reload("* ]]
  run env FZX_SESSION="$sid" "$FZX" _cb mode all
  [[ "$output" == *"reload("* && "$output" != *track-current* ]]
}

@test "esc ends the wait for a tracked item where it is a callback, in modules that name one" {
  stub_fzf
  "$FZX" --keep -m ps
  [ "$(fzf_bind esc)" = "esc:untrack-current+transform:$FZX _cb nav escape" ]
  "$FZX" -m ps
  [ "$(fzf_bind esc)" = "esc:abort" ]
}

# the real fzf, in a tmux of its own: what the bind does to the cursor
@test "live: a reload keeps the item, the first row stays first, a gone item leaves the row" {
  command -v tmux > /dev/null && command -v curl > /dev/null && command -v jq > /dev/null || skip "needs tmux, curl and jq"
  local d="$BATS_TEST_TMPDIR/t" t="fzxtrack$$" i
  d="$(mktemp -d /tmp/fzxt.XXXX)"
  printf 'id%s\tx\n' 1 2 3 4 5 > "$d/a"
  printf 'id%s\tx\n' 9 8 1 2 4 5 > "$d/b"
  HISTFILE='' tmux -L "$t" -f /dev/null new-session -d -x 80 -y 20 \
    "FZF_DEFAULT_OPTS= FZF_DEFAULT_OPTS_FILE= fzf --listen=$d/s.sock --with-shell='bash -c' --id-nth=1 --delimiter='\t' < $d/a"
  post() { curl -s -m 2 --unix-socket "$d/s.sock" -d "$1" http://x/; sleep 0.4; }
  cur() { curl -s -m 2 --unix-socket "$d/s.sock" http://x/ | jq -r '.current.text' | cut -f1; }
  for ((i = 0; i < 50; i++)); do [[ -S "$d/s.sock" ]] && break; sleep 0.1; done
  sleep 0.3
  post 'pos(4)'; post "${TRACK}reload(cat $d/b)"; local moved; moved="$(cur)"
  post 'pos(1)'; post "${TRACK}reload(cat $d/a)"; local first; first="$(cur)"
  post 'pos(3)'; post "${TRACK}reload(cat $d/b)"; local gone; gone="$(cur)"
  tmux -L "$t" kill-server
  rm -rf -- "$d"
  [ "$moved" = id4 ]
  [ "$first" = id1 ]
  # id3 is gone: the third row of the new list
  [ "$gone" = id1 ]
}

@test "marks: the reload key, a toggle and a sort keep them (reload-sync); a mode switch and an action do not" {
  run "$FZX" -m ps --dry-run
  [[ "$output" == *'[[ ${FZF_SELECT_COUNT:-0} -gt 0 ]] && s=-sync; echo "reload$s"'* ]]
  stub_fzf
  "$FZX" --keep -m ps
  local sid
  sid="$(basename "$(session_dirs)")"
  run env FZF_SELECT_COUNT=2 FZX_SESSION="$sid" "$FZX" _cb sort mem
  [[ "$output" == *"+reload-sync("* ]]
  run env FZF_SELECT_COUNT=0 FZX_SESSION="$sid" "$FZX" _cb sort cpu
  [[ "$output" == *"+reload("* ]]
  run env FZF_SELECT_COUNT=2 FZX_SESSION="$sid" "$FZX" _cb mode all
  [[ "$output" == *"reload("* && "$output" != *reload-sync* ]]
}

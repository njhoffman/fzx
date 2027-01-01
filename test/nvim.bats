#!/usr/bin/env bats
# the nvim module: rows, preview and actions over stubbed ss, ps, tmux and nvim (never the machine's own nvims), and
# the actions once more on a real nvim of the test's own

load test_helper

NV="$(readlink -f "$BATS_TEST_DIRNAME/../modules/nvim")"

setup() {
  setup_fzx
  T="$BATS_TEST_TMPDIR"
  export CALLS="$T/calls" XDG_RUNTIME_DIR="$T/rt" TMPDIR="$T/tmp" HOME="$T/home" FZX_TTY="$T/tty" T
  mkdir -p "$T/bin" "$T/rt" "$T/tmp" "$T/home/src"
  : > "$CALLS"
  printf 'one\ntwo\nthree\n' > "$T/home/src/a.txt"
  printf 'x\n' > "$T/home/b.txt"
  # 4001: in pane %7's shell (4000); 5001: in a popup; 6001: suspended in %8; 7001: headless; 8001: gone
  export SS_TABLE="u_str LISTEN 0 32 $T/s4001 1 * 0 users:((\"nvim\",pid=4001,fd=14))
u_str LISTEN 0 32 $T/s5001 1 * 0 users:((\"nvim\",pid=5001,fd=14))
u_str LISTEN 0 32 $T/s6001 1 * 0 users:((\"nvim\",pid=6001,fd=14))
u_str LISTEN 0 32 $T/s7001 1 * 0 users:((\"nvim\",pid=7001,fd=14))
u_str LISTEN 0 32 $T/s8001 1 * 0 users:((\"nvim\",pid=8001,fd=14))"
  export PS_TABLE=$'4000 1 Ss\n4001 4000 Sl\n5001 1 Sl\n6000 1 Ss\n6001 6000 Tl\n7001 1 Sl'
  stub ss 'printf "%s\n" "$SS_TABLE"'
  stub ps 'printf "%s\n" "$PS_TABLE"'
  stub tmux 'echo "tmux $*" >> "$CALLS"
case "$1" in
  list-panes) printf "%s\n" "%7 4000 main:1 edit" "%8 6000 main:2 zsh" ;;
  display-message) echo "\$3" ;;
esac'
  stub nvim 'echo "nvim $*" >> "$CALLS"
case "$*" in
  *--headless*) cat "$T/shada" 2> /dev/null ;;
  *json_encode*) cat "$2.json" 2> /dev/null || exit 1 ;;
  *getbufline*) printf "unsaved one\nunsaved two\n" ;;
  *modified*) cat "$T/modified" 2> /dev/null || echo 0 ;;
  *bufname*) echo a.txt ;;
  *join*getbufinfo*) cat "$T/names" 2> /dev/null || : ;;
esac'
  cat > "$T/s4001.json" << J
{"cwd":"$T/home/src","uis":1,"old":["$T/home/b.txt","$T/gone.txt"],"bufs":[
 {"n":1,"name":"$T/home/src/a.txt","changed":0,"line":2,"used":100,"type":""},
 {"n":3,"name":"","changed":1,"line":1,"used":300,"type":""},
 {"n":4,"name":"term://zsh","changed":1,"line":9,"used":50,"type":"terminal"}]}
J
  cat > "$T/s5001.json" << J
{"cwd":"$T/home","uis":1,"old":[],"bufs":[{"n":1,"name":"$T/home/b.txt","changed":1,"line":1,"used":200,"type":""}]}
J
  cat > "$T/s7001.json" << J
{"cwd":"/","uis":0,"old":[],"bufs":[{"n":1,"name":"/etc/hosts","changed":0,"line":1,"used":900,"type":""}]}
J
  export PATH="$T/bin:$PATH" TMUX=x
}

stub() { printf '#!/bin/sh\n%s\n' "$2" > "$T/bin/$1"; chmod +x "$T/bin/$1"; }
teardown() { [[ -z "${REAL_PID:-}" ]] || kill "$REAL_PID" 2> /dev/null || :; }
plain() { sed 's/\x1b\[[0-9;:]*m//g'; }
src() { FZX_MODE="$1" "$NV/source.sh" | plain; }
act() { FZX_MODE="$1" "$NV/actions.sh" "${@:2}"; }
ids() { printf '%s\n' "${lines[@]}" | cut -f1 | paste -sd' '; }

@test "buffers: last used first, at their line, unsaved ones marked; one that does not answer last; none headless or gone" {
  run src buffers
  [ "$status" -eq 0 ]
  [ "$(ids)" = "4001:3 5001:1 4001:1 4001:4 6001" ]
  [[ "${lines[0]}" == 4001:3$'\t''● [No Name] '*'main:1 edit'*$'\t\t1\t1' ]]
  [[ "${lines[1]}" == 5001:1$'\t''● b.txt '*'no tmux pane'*' ~'$'\t'"$HOME/b.txt"$'\t1\t1' ]]
  [[ "${lines[2]}" == 4001:1$'\t''  a.txt:2 '*' ~/src'$'\t'"$HOME/src/a.txt"$'\t2\t0' ]]
  # a terminal's changes are nothing to save
  [[ "${lines[3]}" == 4001:4$'\t''  '*terminal*$'\t0' ]]
  [[ "${lines[4]}" == 6001$'\t''  nvim 6001 '*'main:2 zsh'*suspended* ]]
  # the suspended one is never asked
  ! grep -q s6001 "$CALLS" || false
}

@test "buffers: by name, unsaved only, headless ones; one that fails to answer is said so" {
  FZX_SORT=name run src buffers
  [ "$(ids)" = "4001:3 4001:1 5001:1 4001:4 6001" ]
  FZX_TOGGLES=unsaved run src buffers
  [ "$(ids)" = "4001:3 5001:1 6001" ]
  FZX_TOGGLES=headless run src buffers
  [ "${lines[0]%%$'\t'*}" = 7001:1 ]
  rm "$T/s5001.json"
  run src buffers
  [[ "$output" == *$'\n5001\t'*'not answering'* ]]
  # nor does a stuck one hold up the list
  stub nvim 'exec sleep 30'
  FZX_NVIM_TIMEOUT=0.2 run timeout 10 "$NV/source.sh"
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 4 ]
}

@test "instances: in tmux's order, buffers and unsaved ones counted" {
  run src instances
  [ "$(ids)" = "4001 6001 5001" ]
  [[ "${lines[0]}" == 4001$'\t''● ~/src '*'3 buffers, 1 unsaved'$'\t'"$HOME/src"* ]]
  [[ "${lines[2]}" == 5001$'\t''● ~ '*'1 buffer, 1 unsaved'* ]]
}

@test "oldfiles: nvim's own list, then the running ones', once each, only files that exist" {
  printf '["%s","%s","~/b.txt"]' "$HOME/src/a.txt" "$HOME/src" > "$T/shada"
  run src oldfiles
  [ "$(ids)" = "$HOME/src/a.txt $HOME/b.txt" ]
  [[ "${lines[0]}" == *$'\t~/src/a.txt\t'* ]]
}

@test "header row: the buffers' columns named over them, name's marked when sorted by it" {
  FZX_SORT_HEADER=1 FZX_SORT=name FZX_SORTED_ARROWS='^ v' run src buffers
  [[ "${lines[0]}" == $'\t''  NAME^ '*WHERE*DIRECTORY ]]
  local w="${lines[0]%%WHERE*}" r="${lines[2]%%main:1*}"
  w="${w#*$'\t'}" r="${r#*$'\t'}"
  [ "${#w}" -eq "${#r}" ]
  # instances have no sort, and no header
  FZX_MODE=instances run "$FZX" -m nvim:instances --dry-run
  [[ "$output" != *header-lines* ]]
}

@test "no nvim running: a note says so, after the header row" {
  SS_TABLE="" run src buffers
  [ "$status" -eq 0 ]
  [ "$output" = $'\tno nvim is running' ]
  SS_TABLE="" FZX_TOGGLES=unsaved FZX_SORT_HEADER=1 run src buffers
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[1]}" = $'\tno buffer has unsaved changes' ]
}

@test "open: the buffer shown in its nvim, its pane and session focused; a suspended one only its pane; no pane: said so" {
  run act buffers open 4001:1
  [ "$status" -eq 0 ]
  grep -qF "nvim --server $T/s4001 --remote-send <C-\\><C-n>:exe (win_findbuf(1) == [] ? 'buffer 1' : 'call win_gotoid('.win_findbuf(1)[0].')') | echo<CR>" "$CALLS"
  grep -qxF 'tmux select-window -t %7 ; select-pane -t %7' "$CALLS"
  grep -qxF 'tmux switch-client -t $3' "$CALLS"
  : > "$CALLS"
  run act instances open 4001
  ! grep -q remote-send "$CALLS" || false
  grep -q 'select-pane -t %7' "$CALLS"
  : > "$CALLS"
  run act buffers open 6001
  ! grep -q '^nvim' "$CALLS" || false
  grep -q 'select-pane -t %8' "$CALLS"
  run act buffers open 5001:1
  [ "$status" -ne 0 ]
  [[ "$output" == *'in no tmux pane'* ]]
  run act buffers open 8001:1
  [[ "$output" == *'not running any more'* ]]
  run act buffers open '1;x'
  [ "$status" -eq 2 ]
}

@test "oldfiles: open goes through fzx's go, the other actions say no" {
  stub tmux ':'
  stub fake-editor 'echo "edit $*" >> "$CALLS"'
  unset TMUX
  VISUAL=fake-editor EDITOR=fake-editor run act oldfiles open "$HOME/b.txt"
  grep -qx "edit -- $HOME/b.txt" "$CALLS"
  run act oldfiles close "$HOME/b.txt"
  [ "$status" -eq 2 ]
}

@test "close: an unsaved buffer asks first; the error of one that fails is passed on" {
  run act buffers close 4001:1
  grep -qF "execute('bdelete 1')" "$CALLS"
  echo 1 > "$T/modified"
  : > "$CALLS"
  printf n > "$FZX_TTY"
  run act buffers close 4001:1
  ! grep -q bdelete "$CALLS" || false
  printf y > "$FZX_TTY"
  run act buffers close 4001:1
  grep -qF "execute('bdelete! 1')" "$CALLS"
  stub nvim 'echo "E5555: API call: Vim(bdelete):E516: No buffers were deleted" >&2; exit 1'
  run act buffers close 4001:1
  [ "$status" -ne 0 ]
  [[ "$output" == *E516* ]]
}

@test "preview: the file at its line; nvim's text when unsaved; an instance's details" {
  FZX_MODE=buffers run "$NV/preview.sh" 4001:1 "$HOME/src/a.txt" 2 0
  [[ "$(plain <<< "$output")" == *'~/src/a.txt'*two* ]]
  FZX_MODE=buffers run "$NV/preview.sh" 5001:1 "$HOME/b.txt" 1 1
  [[ "$(plain <<< "$output")" == *'~/b.txt  unsaved changes'*'unsaved one'*'unsaved two'* ]]
  # no temporary file stays behind
  [ -z "$(find "$FZX_CACHE_DIR/tmp" -mindepth 1 2> /dev/null)" ]
  FZX_MODE=buffers run "$NV/preview.sh" 4001:3 '' 1 1
  [[ "$output" == *'unsaved one'* ]]
  FZX_MODE=instances run "$NV/preview.sh" 6001
  [[ "$output" == *"$T/s6001"*suspended* ]]
  FZX_MODE=oldfiles run "$NV/preview.sh" "$HOME/b.txt"
  [[ "$(plain <<< "$output")" == *'~/b.txt'* ]]
}

@test "menu: buffers and instances while an nvim runs, the recent files always" {
  load_libs log config menu
  fzx::config_load "$NV" nvim
  fzx::menu_entries nvim "$NV"
  [ "${FZX_ENTRY_TARGETS[*]}" = "nvim nvim:instances nvim:oldfiles" ]
  nvim::applicable nvim
  [[ "$(nvim::summary nvim)" == '3 running, 4 buffers, 2 unsaved' ]]
  unset _NVIM_RUNNING
  export SS_TABLE=""
  ! nvim::applicable nvim || false
  nvim::applicable nvim:oldfiles
}

@test "under fzx: enter opens, ctrl-y copies the path" {
  stub_fzf
  run "$FZX" -m nvim
  [ "$status" -eq 0 ]
  [[ "$(fzf_bind enter)" == *"become("*"_cb action open {+s1})"* ]]
  [[ "$(fzf_bind ctrl-y)" == *"_cb notify copy {+3}"* ]]
  [[ "$(fzf_bind ctrl-x)" == *"_cb action close"*reload* ]]
}

# real: an nvim of the test's own, found through the stubbed ss
real() {
  rm -f "$T/bin/nvim" "$T/bin/ps"
  rm -f "$T/real"
  type -P nvim > /dev/null || skip "needs nvim"
  nvim --clean --headless -n --listen "$T/real" "$HOME/src/a.txt" > /dev/null 2>&1 3>&- < /dev/null &
  REAL_PID=$!
  local i
  for ((i = 0; i < 100; i++)); do [[ ! -S "$T/real" ]] || break; sleep 0.05; done
  export SS_TABLE="u_str LISTEN 0 32 $T/real 1 * 0 users:((\"nvim\",pid=$REAL_PID,fd=14))" FZX_NVIM_TIMEOUT=5 FZX_TOGGLES=headless
}
real_expr() { nvim --server "$T/real" --remote-expr "$1" < /dev/null; }

@test "real nvim: listed, saved, its unsaved text previewed, a buffer closed" {
  real
  run src buffers
  [[ "${lines[0]}" == "$REAL_PID:1"$'\t''  a.txt '*$'\t'"$HOME/src/a.txt"$'\t1\t0' ]]
  real_expr "setline(1, 'changed')" > /dev/null
  run src buffers
  [[ "${lines[0]}" == *$'\t1\t1' ]]
  FZX_MODE=buffers run "$NV/preview.sh" "$REAL_PID:1" "$HOME/src/a.txt" 1 1
  [[ "$output" == *changed*two* ]]
  run act buffers save "$REAL_PID:1"
  [ "$status" -eq 0 ]
  [ "$(head -1 "$HOME/src/a.txt")" = changed ]
  run act buffers close "$REAL_PID:1"
  [ "$status" -eq 0 ]
  [ "$(real_expr 'buflisted(1)')" = 0 ]
}

@test "real nvim: quit asks, about unsaved changes or a clean one, and a no keeps it; a failed save says why" {
  real
  real_expr "setline(1, 'changed')" > /dev/null
  printf n > "$FZX_TTY"
  run act instances close "$REAL_PID"
  kill -0 "$REAL_PID"
  grep -q 'a.txt' "$FZX_TTY"
  real_expr "execute('enew! | call setline(1, \"x\")')" > /dev/null
  run act instances save "$REAL_PID"
  [ "$status" -ne 0 ]
  [[ "$output" == *E141* || "$output" == *E32* ]]
  printf y > "$FZX_TTY"
  run act instances close "$REAL_PID"
  [ "$status" -eq 0 ]
  ! kill -0 "$REAL_PID" 2> /dev/null || false
  # a clean one asks too: a no keeps it
  real
  printf n > "$FZX_TTY"
  run act instances close "$REAL_PID"
  kill -0 "$REAL_PID"
  grep -q 'nothing unsaved' "$FZX_TTY"
  printf y > "$FZX_TTY"
  run act instances close "$REAL_PID"
  ! kill -0 "$REAL_PID" 2> /dev/null || false
}

@test "real nvim: the recent files are read from disk, which is left as it was" {
  real
  export XDG_STATE_HOME="$T/st"
  mkdir -p "$T/st/nvim/shada"
  nvim --headless -u NONE -n "$HOME/b.txt" -c 'wshada!' -c 'qa!' > /dev/null 2>&1 < /dev/null
  touch -d '2020-01-01' "$T/st/nvim/shada/main.shada"
  run src oldfiles
  [[ "$output" == *"$HOME/b.txt"* ]]
  [ "$(stat -c %Y "$T/st/nvim/shada/main.shada")" = "$(date -d '2020-01-01' +%s)" ]
}

@test "preview: a buffer without a file and without changes is not said to have unsaved ones" {
  FZX_MODE=buffers run "$NV/preview.sh" 4001:4 term://zsh 1 0
  output="$(plain <<< "$output")"
  [[ "$output" == *'term://zsh'*'unsaved one'* && "$output" != *'unsaved changes'* ]]
  FZX_MODE=buffers run "$NV/preview.sh" 4001:3 '' 1 0
  [[ "$output" == *'[No Name]'* && "$output" != *'unsaved changes'* ]]
  FZX_MODE=buffers run "$NV/preview.sh" 4001:3 '' 1 1
  [[ "$output" == *'[No Name]'*'unsaved changes'* ]]
}

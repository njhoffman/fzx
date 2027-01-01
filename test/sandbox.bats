#!/usr/bin/env bats
# the sandbox module: its tables against the installed fzf's man page (every live option and its action
# still in fzf), rows per mode and toggle, the target's command, setting options live or by relaunching
# (a stub tmux and a stub curl that records what is POSTed and answers GET with a state), export

load test_helper

SB="$(readlink -f "$BATS_TEST_DIRNAME/../modules/sandbox")"

setup() {
  setup_fzx
  command -v fzf > /dev/null || skip "fzf not installed"
  export NO_COLOR=1 FZX_ICONS=none TMUX=/tmp/t,1,0 TMUX_PANE=%5 CALLS="$BATS_TEST_TMPDIR/calls"
  export FZX_REPO SB STATE_JSON='{"query":"ab","position":3}'
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/tmux" << 'STUB'
#!/usr/bin/env bash
echo "tmux $*" >> "$CALLS"
case "$1" in
  split-window | new-pane) echo %9 ;;
  list-commands) echo "new-pane (newp) [-AbCDdEfhIkKLMOPvWZ]" ;;
  display-message) [[ -f "$BATS_TEST_TMPDIR/pane-alive" ]] && cat "$BATS_TEST_TMPDIR/pane-alive" ;;
esac
exit 0
STUB
  cat > "$BATS_TEST_TMPDIR/bin/curl" << 'STUB'
#!/usr/bin/env bash
if [[ " $* " == *" -X POST "* ]]; then printf 'POST %s\n' "${@: -1}" >> "$CALLS"; else printf '%s\n' "$STATE_JSON"; fi
STUB
  printf '#!/usr/bin/env bash\ncat > "%s/clip"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/wl-copy"
  chmod +x "$BATS_TEST_TMPDIR/bin/"*
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH" WAYLAND_DISPLAY=test
  # a sandbox of its own (no fzx session): $FZX_STATE_DIR/sandbox
  DIR="$FZX_STATE_DIR/sandbox"
  mkdir -p "$DIR"
  export DIR
}

# sb <code>: bash with the module's actions (and source) loaded
sb() {
  bash -c 'source "$FZX_REPO/lib/core.sh"; fzx::require log config; fzx::config_load "$SB" sandbox
    source "$SB/actions.sh"; eval "$1"' _ "$1"
}

# target_up: the target's socket exists (a bound unix socket) and its pane is alive
target_up() {
  /usr/bin/python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$DIR/t.sock"
  printf '%%9' > "$DIR/pane"
  printf '%%9' > "$BATS_TEST_TMPDIR/pane-alive"
}

@test "tables: options, actions and events from fzf --man; every live option and its action are fzf's" {
  run sb 'f="$(sandbox::cache options.tsv)"; wc -l < "$f"; wc -l < "$(sandbox::cache actions.tsv)"; cat "$(sandbox::cache events)"'
  [ "$status" -eq 0 ]
  [ "${lines[0]}" -gt 100 ] && [ "${lines[1]}" -gt 100 ] || false
  [[ " ${lines[*]:2} " == *" start load "* && " ${lines[*]:2} " == *" focus "* ]]
  [[ " ${lines[*]:2} " != *"every"* ]]
  run sb 'o="$(sandbox::cache options.tsv)"; a="$(sandbox::cache actions.tsv)"
    while IFS=$'"'\t'"' read -r opt act kind; do
      grep -q "^$opt	" "$o" || echo "no option --$opt"
      grep -Eq "^$act(\(|	)" "$a" || echo "no action $act"
    done <<< "$SANDBOX_LIVE"'
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { echo "$output"; return 1; }
  # an option's argument as the man page writes it: required, optional, none
  run sb 'awk -F"\t" '"'"'$1 == "prompt" || $1 == "multi" || $1 == "wrap" { print $1 " " $2 }'"'"' "$(sandbox::cache options.tsv)" | sort'
  [ "$output" = $'multi [=MAX]\nprompt =STR\nwrap [=MODE]' ]
}

@test "rows: options with the set ones marked and live ones tagged; toggles set and live; actions; events newest first" {
  printf 'prompt\t1\tX> \nwrap\t0\t\n' > "$DIR/opts"
  run env FZX_MODE=options "$SB/source.sh"
  [ "$status" -eq 0 ]
  [[ "$(grep -P '^prompt\t' <<< "$output" | cut -f2)" == "● prompt"*"=STR"*"live"*"X> " ]]
  [[ "$(grep -P '^wrap\t' <<< "$output" | cut -f2)" == "● wrap"*"live"*"  on" ]]
  [[ "$(grep -P '^layout\t' <<< "$output" | cut -f2)" == "  layout "* && "$(grep -P '^layout\t' <<< "$output")" != *live* ]]
  FZX_TOGGLES=set run env FZX_MODE=options "$SB/source.sh"
  [ "$(cut -f1 <<< "$output" | paste -sd' ')" = "wrap prompt" ] || [ "$(cut -f1 <<< "$output" | sort | paste -sd' ')" = "prompt wrap" ]
  FZX_TOGGLES=live run env FZX_MODE=options "$SB/source.sh"
  [ "${#lines[@]}" -ge 20 ] && [[ "$output" != *$'\tlayout\t'* ]] || false
  run env FZX_MODE=actions "$SB/source.sh"
  [[ "$output" == *$'change-prompt(...)\tchange-prompt(...)'* ]]
  printf '10:00:00.000\tstart\tq=\n10:00:01.000\tsent\tchange-prompt:X\n' > "$DIR/events"
  run env FZX_MODE=events "$SB/source.sh"
  [ "${lines[0]}" = $'2\t10:00:01.000  sent          change-prompt:X\tsent' ]
  [ "${lines[1]}" = $'1\t10:00:00.000  start         q=\tstart' ]
}

@test "options: set in place or last, unset, as fzf's arguments in order" {
  run sb 'sandbox::opt_set layout 1 reverse; sandbox::opt_set wrap 0; sandbox::opt_set layout 1 "default x"
    sandbox::opt_set prompt 1 "a b> "; sandbox::opt_unset wrap; sandbox::opt_args a; printf "[%s]\n" "${a[@]}"
    sandbox::opt_get prompt v && echo "prompt=[$v]"; sandbox::opt_get wrap v || echo "wrap unset"'
  [ "$output" = $'[--layout=default x]\n[--prompt=a b> ]\nprompt=[a b> ]\nwrap unset' ]
}

@test "target: the input into fzf --listen, a logging bind per event (the user's own on one merged), the options" {
  printf 'layout\t1\treverse\nbind\t1\tfocus:transform-header(echo hi)\nread0\t0\t\n' > "$DIR/opts"
  run sb 'sandbox::write_target'
  [ "$status" -eq 0 ]
  local t="$DIR/target.sh"
  grep -q -- "--listen=" "$t"
  grep -qF -- "--layout=reverse" "$t"
  grep -qF -- "--read0" "$t"
  # the sample with --read0, since it is set
  grep -qF "source.sh --sample --read0" "$t"
  # focus: the log first, then the user's action; no --bind=focus of its own is left
  grep -qF 'focus\)+transform-header\(echo\ hi\)' "$t"
  [ "$(grep -o -- '--bind=focus:' "$t" | wc -l)" -eq 1 ]
  grep -qF 'transform\(bash' "$t"
  grep -q '^unset \${!FZX_@}$' "$t"
  ! grep -q 'FZF_DEFAULT_OPTS' "$t" || false
  : > "$DIR/bare"
  sb 'sandbox::write_target'
  grep -q '^unset FZF_DEFAULT_OPTS FZF_DEFAULT_OPTS_FILE$' "$t"
  bash -n "$t"
  # the log script writes the event with fzf's state, and the position to restore once
  FZF_QUERY=q FZF_MATCH_COUNT=3 FZF_TOTAL_COUNT=9 FZF_POS=2 bash "$DIR/log.sh" focus
  [[ "$(tail -1 "$DIR/events")" == *$'\tfocus\tq=q  3/9  pos 2' ]]
  printf 4 > "$DIR/restore"
  [ "$(bash "$DIR/log.sh" restore)" = "pos(4)" ]
  [ -z "$(bash "$DIR/log.sh" restore)" ]
}

@test "target: a --bind on a key named by letters (enter, tab, ctrl-a) is passed on" {
  printf 'bind\t1\tctrl-a:select-all\n' > "$DIR/opts"
  sb 'sandbox::write_target'
  grep -qE -- '--bind=ctrl-a:select-all' "$DIR/target.sh"
}

@test "sample: 120 tab-separated items; with --read0 NUL-terminated, some spanning lines" {
  run "$SB/source.sh" --sample
  [ "${#lines[@]}" -eq 120 ]
  [[ "${lines[0]}" == $'001\tbravo-1\t'* ]]
  [ "$("$SB/source.sh" --sample --read0 | tr -cd '\0' | wc -c)" -eq 120 ]
  [ "$("$SB/source.sh" --sample --read0 | grep -c 'second line of item')" -eq 24 ]
}

@test "set: a live value through its change- action, a toggle flag both ways, anything else relaunches" {
  target_up
  printf 'SBX> \n' > "$BATS_TEST_TMPDIR/tty"
  FZX_TTY="$BATS_TEST_TMPDIR/tty" run sb 'sandbox::set_option prompt'
  [ "$status" -eq 0 ]
  [ "$(cat "$CALLS")" = "POST change-prompt:SBX> " ]
  rm -f "$CALLS"
  sb 'sandbox::set_option no-sort; sandbox::set_option no-sort'
  [ "$(cat "$CALLS")" = $'POST toggle-sort\nPOST toggle-sort' ]
  run sb 'sandbox::opt_get no-sort v'
  [ "$status" -eq 1 ]
  # an optional argument: bare is the live toggle, a value (--wrap=word) relaunches
  rm -f "$CALLS"
  printf '\n' > "$BATS_TEST_TMPDIR/tty"
  FZX_TTY="$BATS_TEST_TMPDIR/tty" sb 'sandbox::set_option wrap'
  [ "$(cat "$CALLS")" = "POST toggle-wrap" ]
  rm -f "$CALLS"
  printf 'word\n' > "$BATS_TEST_TMPDIR/tty"
  FZX_TTY="$BATS_TEST_TMPDIR/tty" sb 'sandbox::set_option wrap'
  [[ "$(cat "$CALLS")" == *"respawn-pane"* && "$(cat "$CALLS")" != *POST* ]]
  grep -qF -- '--wrap=word' "$DIR/target.sh"
  sb 'sandbox::opt_unset wrap'
  rm -f "$CALLS"
  printf 'reverse\n' > "$BATS_TEST_TMPDIR/tty"
  FZX_TTY="$BATS_TEST_TMPDIR/tty" sb 'sandbox::set_option layout'
  [ "$(cat "$CALLS")" = $'tmux display-message -p -t %9 #{pane_id}\ntmux respawn-pane -k -t %9 -- bash '"$DIR/target.sh" ]
  grep -qF -- '--layout=reverse' "$DIR/target.sh"
  # the typed query and the cursor come back; --query is not kept as an option
  grep -qF -- '--query=ab' "$DIR/target.sh"
  [ "$(cat "$DIR/restore")" = 4 ]
  run sb 'sandbox::opt_get query v'
  [ "$status" -eq 1 ]
  # a value option refuses an empty value; an optional one takes it as the flag alone
  printf '\n' > "$BATS_TEST_TMPDIR/tty"
  FZX_TTY="$BATS_TEST_TMPDIR/tty" run sb 'sandbox::set_option layout'
  [ "$status" -eq 1 ]
  [[ "$output" == *"--layout needs a value"* ]]
  rm -f "$CALLS"
  FZX_TTY="$BATS_TEST_TMPDIR/tty" sb 'sandbox::set_option multi'
  [ "$(cat "$CALLS")" = "POST change-multi:" ]
  grep -qP '^multi\t0\t$' "$DIR/opts"
  # unset: a toggle flips back live, a value relaunches
  rm -f "$CALLS"
  sb 'sandbox::opt_set wrap 0; sandbox::action unset wrap layout'
  [[ "$(cat "$CALLS")" == $'POST toggle-wrap\n'*"respawn-pane"* ]]
}

@test "actions: sent as listed, an argument asked for one that takes it; logged as sent" {
  target_up
  FZX_MODE=actions sb 'sandbox::action apply toggle-preview'
  printf 'hello\n' > "$BATS_TEST_TMPDIR/tty"
  FZX_MODE=actions FZX_TTY="$BATS_TEST_TMPDIR/tty" sb 'sandbox::action apply "change-header(...)"'
  [ "$(cat "$CALLS")" = $'POST toggle-preview\nPOST change-header:hello' ]
  [[ "$(cat "$DIR/events")" == *$'\tsent\ttoggle-preview\n'*$'\tsent\tchange-header:hello' ]]
  # every marked action, in turn, each asked for its own argument
  rm -f "$CALLS"
  printf 'one\n' > "$BATS_TEST_TMPDIR/tty"
  FZX_MODE=actions FZX_TTY="$BATS_TEST_TMPDIR/tty" sb 'sandbox::action apply -- toggle-preview "change-prompt(...)" toggle-wrap'
  [ "$(cat "$CALLS")" = $'POST toggle-preview\nPOST change-prompt:one\nPOST toggle-wrap' ]
  # without the target
  rm -f "$DIR/t.sock"
  FZX_MODE=actions run sb 'sandbox::action apply toggle-preview'
  [ "$status" -eq 1 ]
  [[ "$output" == *"not running (alt-l starts it)"* ]]
}

@test "relaunch: a split beside this pane when there is none; refused outside tmux; reset, input, export" {
  run sb 'sandbox::relaunch'
  [ "$status" -eq 0 ]
  [[ "$(cat "$CALLS")" == *"tmux split-window -h -l 50% -t %5 -d -P -F #{pane_id} -- bash $DIR/target.sh" ]]
  [ "$(cat "$DIR/pane")" = %9 ]
  # FZX_SIDE_PANE=float: a floating pane over the same side (the stub's tmux has new-pane)
  rm -f "$DIR/pane" "$CALLS"
  FZX_SIDE_PANE=float run sb 'sandbox::relaunch'
  [[ "$(cat "$CALLS")" == *"tmux new-pane -A -x 50% -y 100% -X 50% -Y 0 -t %5 -d -P -F #{pane_id} -- bash $DIR/target.sh" ]]
  [ "$(cat "$DIR/pane")" = %9 ]
  TMUX="" run sb 'sandbox::relaunch'
  [ "$status" -eq 1 ]
  printf 'ps\n' > "$BATS_TEST_TMPDIR/tty"
  FZX_TTY="$BATS_TEST_TMPDIR/tty" sb 'sandbox::action input'
  [ "$(cat "$DIR/input")" = ps ]
  grep -qF '{ ps -eo' "$DIR/target.sh"
  printf 'printf "a\\nb\\n"\n' > "$BATS_TEST_TMPDIR/tty"
  FZX_TTY="$BATS_TEST_TMPDIR/tty" sb 'sandbox::action input'
  grep -qF '{ printf "a\nb\n"; } | fzf' "$DIR/target.sh"
  sb 'sandbox::opt_set prompt 1 "a b> "; sandbox::opt_set wrap 0'
  run sb 'sandbox::action export'
  [ "$(cat "$BATS_TEST_TMPDIR/clip")" = 'fzf --prompt=a\ b\>\  --wrap' ]
  sb 'sandbox::action reset'
  [ ! -s "$DIR/opts" ]
  run sb 'sandbox::action export'
  [ "$(cat "$BATS_TEST_TMPDIR/clip")" = fzf ]
}

@test "preview: an option's man text, live or not, its value; an action's row; an event's text; the command line" {
  printf 'prompt\t1\tX> \n' > "$DIR/opts"
  run "$SB/preview.sh" prompt
  [ "${lines[0]}" = "--prompt  set: X> " ]
  [ "${lines[1]}" = "live: change-prompt" ]
  [[ "$output" == *"--prompt=STR"*"Input prompt"* ]]
  [ "${lines[-1]}" = 'fzf --prompt=X\>\ ' ]
  run "$SB/preview.sh" layout
  [ "${lines[1]}" = "the target relaunches to apply it" ]
  [[ "$output" == *"--layout=LAYOUT"* && "$output" != *"--border"*"Draw border"* ]]
  FZX_MODE=actions run "$SB/preview.sh" "change-header(...)"
  [ "${lines[0]}" = "change-header(...)" ]
  [[ "$output" == *"(change header to the given string"* && "$output" != *"change-header-label(...)  "* ]]
  printf '10:00:00.000\tfocus\tq=x\n' > "$DIR/events"
  FZX_MODE=events run "$SB/preview.sh" 1
  [ "${lines[0]}" = "focus  10:00:00.000" ]
  [[ "$output" == *"Triggered"*"focus changes"* ]]
}

# changelog: a curl that serves one (any tag), with a stray escape and a fence left open, and says what was asked for
changelog() {
  cat > "$BATS_TEST_TMPDIR/log.md" << 'LOG'
CHANGELOG
=========

99.0.0
------
- Not released here

0.50.0
------
- Added `--one`
    - a detail
      ```sh
      # a comment
      seq 3 |
        fzf --one
      ```
- A key for vim
  ```vim
  let g:x = 1
  ```

### A heading
Text under it
  ```
  never closed

0.49.0
------
- Old entry
LOG
  printf -- '- With \e[31mred\e[0m\n' >> "$BATS_TEST_TMPDIR/log.md"
  cat > "$BATS_TEST_TMPDIR/bin/curl" << 'STUB'
#!/usr/bin/env bash
echo "curl ${*: -1}" >> "$CALLS"
[[ ! -f "$BATS_TEST_TMPDIR/offline" ]] && cat "$BATS_TEST_TMPDIR/log.md"
STUB
  printf '#!/usr/bin/env bash\n[[ "$1" == --version ]] && { echo "0.50 (devel)"; exit; }\nexec %q "$@"\n' "$(command -v fzf)" > "$BATS_TEST_TMPDIR/bin/fzf"
  chmod +x "$BATS_TEST_TMPDIR/bin/"*
}

@test "changes: entries and examples from the installed version back, fetched once from its tag; offline is said, not kept" {
  changelog
  touch "$BATS_TEST_TMPDIR/offline"
  FZX_MODE=changes run "$SB/source.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"no changelog"* ]]
  rm -f "$BATS_TEST_TMPDIR/offline" "$CALLS"
  FZX_MODE=changes run "$SB/source.sh"
  [ "$(cut -f1 <<< "$output" | tr '\n' ' ')" = "0.50.0#1 0.50.0#1.1 0.50.0#2 0.50.0#2.1 0.50.0#3 0.49.0#1 0.49.0#2 " ]
  [[ "${lines[1]}" == *"▶ seq 3 |"* && "${lines[3]}" == *"· let g:x = 1"* ]]
  [[ "$output" != *$'\e'* ]]
  [ "$(cat "$CALLS")" = "curl https://raw.githubusercontent.com/junegunn/fzf/v0.50.0/CHANGELOG.md" ]
  FZX_MODE=changes FZX_TOGGLES=examples run "$SB/source.sh"
  [ "${#lines[@]}" -eq 2 ]
  [ "$(wc -l < "$CALLS")" -eq 1 ]
  FZX_MODE=changes run "$SB/preview.sh" 0.50.0#1
  [[ "$output" == "fzf 0.50.0"*"a detail"*"fzf --one"* && "$output" != *"for vim"* ]]
  FZX_MODE=changes run "$SB/preview.sh" 0.50.0#1.1
  [[ "$output" == *$'\n# a comment\nseq 3 |\n  fzf --one\n'*"enter shows it"* ]]
}

@test "changes: an example is shown and runs in the split on enter alone; entries and other languages do not; copied" {
  changelog
  export FZX_MODE=changes FZX_TTY="$BATS_TEST_TMPDIR/tty"
  echo n > "$FZX_TTY"
  run sb 'sandbox::action apply -- 0.50.0#1.1'
  [ "$status" -eq 0 ]
  [[ "$output" == *$'# a comment\nseq 3 |\n  fzf --one'* ]]
  [ ! -e "$DIR/example.sh" ]
  echo > "$FZX_TTY"
  run sb 'sandbox::action apply -- 0.50.0#1'
  [ "$status" -eq 1 ]
  run sb 'sandbox::action apply -- 0.50.0#2.1'
  [ "$status" -eq 1 ]
  [ ! -e "$DIR/example.sh" ]
  run sb 'sandbox::action apply -- 0.50.0#1.1'
  [ "$status" -eq 0 ]
  [ "$(cat "$DIR/example.sh")" = $'# a comment\nseq 3 |\n  fzf --one' ]
  grep -qx "bash $DIR/example.sh" "$DIR/target.sh"
  bash -n "$DIR/target.sh"
  grep -q "split-window .* -- bash $DIR/target.sh" "$CALLS"
  sb 'sandbox::action export 0.50.0#1.1'
  [ "$(tail -1 "$BATS_TEST_TMPDIR/clip")" = "  fzf --one" ]
  # a relaunch brings the target back
  sb 'sandbox::action relaunch'
  grep -q -- --listen "$DIR/target.sh"
}

@test "under fzx: enter applies, the keys bound; outside tmux not in the menu" {
  stub_fzf
  run "$FZX" -m sandbox --dry-run
  [ "$status" -eq 0 ]
  run "$FZX" -m sandbox
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --accept-nth=3 "* ]]
  [[ "$(fzf_bind enter)" == *"action apply {+s1}"* ]]
  [[ "$(fzf_bind alt-x)" == *unset* && "$(fzf_bind alt-l)" == *relaunch* && "$(fzf_bind alt-e)" == *export* ]]
  [[ "$(fzf_bind alt-D)" == *defaults* && "$(fzf_bind alt-i)" == *input* && "$(fzf_bind alt-X)" == *reset* ]]
  source "$SB/manifest.sh"
  sandbox::applicable sandbox
  [[ "$(sandbox::summary sandbox)" == "fzf "* ]]
  TMUX="" run sandbox::applicable sandbox
  [ "$status" -ne 0 ]
}

@test "options: a value keeps its backslashes, set anew and in place" {
  run sb 'mkdir -p "$(sandbox::dir)"; sandbox::opt_set delimiter 1 "\t|\n"; sandbox::opt_set delimiter 1 "\d+\n"; sandbox::opt_get delimiter v; printf "%s\n" "$v"'
  [ "$status" -eq 0 ]
  [[ "$output" == *'\d+\n'* && "$output" != *'\t|'* ]]
}

@test "clear: the event log is emptied, the options stay" {
  printf '10:00:00.000\tstart\tq=\n' > "$DIR/events"
  printf -- '--border\n' > "$DIR/kept"
  sb 'sandbox::action clear'
  [ -f "$DIR/events" ]
  [ ! -s "$DIR/events" ]
  [ -s "$DIR/kept" ]
}

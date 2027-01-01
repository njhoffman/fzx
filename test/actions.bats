#!/usr/bin/env bats
# actions: bindings from action rows, built-ins, the action callback, the actions menu

load test_helper

setup() {
  setup_fzx
  stub_fzf
  # counter gets its actions through the user's override table
  mkdir -p "$FZX_CONFIG_DIR/modules/counter"
  cat > "$FZX_CONFIG_DIR/modules/counter/components.tsv" << 'EOF2'
action  mark   alt-m  mark the items      silent,reload
action  edit   alt-e  edit the items      foreground,restart
action  pick   alt-u  print a value       print
action  zap    alt-Z  zap the items       silent,reload,confirm
action  open   -      open the item       become,default
EOF2
}

# a kept session, attached in the test shell
kept() {
  "$FZX" --keep -m counter "$@"
  SID="$(basename "$(session_dirs)")"
  load_libs log session components
  fzx::session_attach "$SID"
  DIR="$FZX_SESSION_DIR"
}

# fzf_bind_last <key>: the key's last --bind, the one fzf keeps
fzf_bind_last() {
  local i out=""
  read_fzf_args
  for ((i = 0; i < ${#FZF_ARGS[@]} - 1; i++)); do
    [[ "${FZF_ARGS[i]}" == --bind && "${FZF_ARGS[i + 1]}" == "$1:"* ]] && out="${FZF_ARGS[i + 1]}"
  done
  [[ -n "$out" ]] && printf '%s\n' "$out"
}

# a fake clipboard: wl-copy writes what it gets to $BATS_TEST_TMPDIR/clip
fake_clipboard() {
  printf '#!/usr/bin/env bash\ncat > "%s/clip"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/wl-copy"
  chmod +x "$BATS_TEST_TMPDIR/bin/wl-copy"
  export WAYLAND_DISPLAY=test
}

@test "flags pick the fzf action: silent, foreground, print/become; reload and restart afterwards" {
  run "$FZX" -m counter
  [ "$(fzf_bind alt-m)" = "alt-m:execute-silent($FZX _cb action mark {+1})+reload($FZX _cb source)" ]
  [ "$(fzf_bind alt-e)" = "alt-e:execute($FZX _cb action edit {+1})+transform($FZX _cb nav restart)" ]
  [ "$(fzf_bind alt-u)" = "alt-u:become($FZX _cb action pick {+1})" ]
  # confirm needs the terminal, so it runs in the foreground even when flagged silent
  [ "$(fzf_bind alt-Z)" = "alt-Z:execute($FZX _cb action zap {+1})+reload($FZX _cb source)" ]
  # the default action takes enter; without a key it has no other binding
  [ "$(fzf_bind enter)" = "enter:become($FZX _cb action open {+1})" ]
}

@test "ctrl-] prints the selection on every module's screen, not in the menu" {
  run "$FZX" -m counter
  [ "$(fzf_bind_last 'ctrl-]')" = "ctrl-]:accept" ]
  run "$FZX"
  run fzf_bind 'ctrl-]'
  [ "$status" -eq 1 ]
}

@test "a picker (--print, FZX_PRINT=1) leaves enter printing unless the default action prints" {
  # the default open is a become: a picker's enter is fzf's accept
  run "$FZX" --print -m counter
  run fzf_bind enter
  [ "$status" -eq 1 ]
  FZX_PRINT=1 run "$FZX" -m counter
  run fzf_bind enter
  [ "$status" -eq 1 ]
  # a default action that prints a value (history's insert) is what a picker wants: it keeps enter
  sed -i 's/become,default/print,default/' "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  FZX_PRINT=1 run "$FZX" -m counter
  [ "$(fzf_bind enter)" = "enter:become($FZX _cb action open {+1})" ]
}

@test "ctrl-] is reserved: a module row on it is skipped with a warning" {
  echo 'action  grab  ctrl-]  take the print key  silent' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  run "$FZX" -m counter
  [ "$(fzf_bind_last 'ctrl-]')" = "ctrl-]:accept" ]
  grep -qF 'key ctrl-] is reserved (FZX_RESERVED_KEYS); not bound for counter' "$LOG"
}

@test "without a default action enter is left alone" {
  echo 'action  open  -  =  become' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  run "$FZX" -m counter
  run fzf_bind enter
  [ "$status" -eq 1 ]
}

@test "standalone: actions.sh and fzx builtin directly, the binding asks to confirm, restart reloads" {
  run "$FZX_REPO/test/fixtures/modules/counter/module.sh"
  local dir="$FZX_REPO/test/fixtures/modules/counter"
  [ "$(fzf_bind alt-m)" = "alt-m:execute-silent($dir/actions.sh mark {+1})+reload($dir/source.sh)" ]
  [ "$(fzf_bind alt-e)" = "alt-e:execute($dir/actions.sh edit {+1})+reload($dir/source.sh)" ]
  [ "$(fzf_bind alt-Z)" = "alt-Z:execute($FZX builtin confirm zap {+1} && $dir/actions.sh zap {+1})+reload($dir/source.sh)" ]
  # no actions menu without a session
  run fzf_bind 'ctrl-\'
  [ "$status" -eq 1 ]
}

@test "built-ins: copy, copy-line and view, with arguments; view takes the preview's" {
  echo 'action  copy  alt-c  =  =' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  run "$FZX" -m counter
  # copy reports in the footer, so under fzx it runs through the notify callback
  [ "$(fzf_bind alt-c)" = "alt-c:transform($FZX _cb notify copy {+1})" ]
  local bind
  bind="$(fzf_bind 'ctrl-\')"
  [ "$bind" = "ctrl-\\:transform:$FZX _cb nav goto actions mark,edit,pick,zap,open,copy {+1} --fzx-- copy-line {+} --fzx-- view {1} --fzx--" ]
}

@test "the module's opts hook sets the arguments: FZX_ACTION_ARGS and FZX_ACTION_ARGS_FOR" {
  mkdir -p "$BATS_TEST_TMPDIR/mods/argy"
  cp -r "$FZX_REPO/test/fixtures/modules/counter/." "$BATS_TEST_TMPDIR/mods/argy/"
  sed -i 's/counter::/argy::/g' "$BATS_TEST_TMPDIR"/mods/argy/*.sh
  sed -i "s/^  \[\[ -n \"\${COUNTER_OPTS_FAIL/  FZX_ACTION_ARGS='--x {+2}'; FZX_ACTION_ARGS_FOR[copy]='{+3}'\n&/" "$BATS_TEST_TMPDIR/mods/argy/module.sh"
  mkdir -p "$FZX_CONFIG_DIR/modules/argy"
  echo 'action  mark  alt-m  mark  silent' > "$FZX_CONFIG_DIR/modules/argy/components.tsv"
  FZX_MODULE_PATH="$BATS_TEST_TMPDIR/mods:$FZX_MODULE_PATH" run "$FZX" -m argy
  [ "$(fzf_bind alt-m)" = "alt-m:execute-silent($FZX _cb action mark --x {+2})" ]
  [[ "$(fzf_bind 'ctrl-\')" == *"mark --x {+2} --fzx-- copy {+3} --fzx--"* ]]
}

@test "a user row switches a built-in off" {
  echo 'action  view  -  -  off' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  run "$FZX" -m counter
  [[ "$(fzf_bind 'ctrl-\')" != *view* ]]
}

@test "the menu and the actions menu itself have no actions" {
  run "$FZX" -m menu
  run fzf_bind 'ctrl-\'
  [ "$status" -eq 1 ]
}

@test "callback: module actions get their arguments; built-ins run from lib/builtin.sh" {
  fake_clipboard
  kept
  FZX_SESSION="$SID" run "$FZX" _cb action mark a b
  [ "$status" -eq 0 ]
  [ "$(< "$COUNTER_FILE.actions")" = "mark a b" ]
  FZX_SESSION="$SID" run "$FZX" _cb action copy x y
  [ "$status" -eq 0 ]
  [ "$(< "$BATS_TEST_TMPDIR/clip")" = $'x\ny' ]
  [ "$(< "$COUNTER_FILE.actions")" = "mark a b" ]
}

@test "notify: a row flagged notify runs through the callback; standalone it stays execute-silent" {
  echo 'action  ping  alt-j  ping the items  silent,notify,reload' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  run "$FZX" -m counter
  [ "$(fzf_bind alt-j)" = "alt-j:transform($FZX _cb notify ping {+1})+reload($FZX _cb source)" ]
  run "$FZX_REPO/test/fixtures/modules/counter/module.sh"
  local dir="$FZX_REPO/test/fixtures/modules/counter"
  [ "$(fzf_bind alt-j)" = "alt-j:execute-silent($dir/actions.sh ping {+1})+reload($dir/source.sh)" ]
}

@test "notify callback: copies, then the message and the timed return of the component line" {
  fake_clipboard
  echo 'FZX_NOTIFY_SECONDS=0.5' > "$FZX_CONFIG_DIR/config.sh"
  kept
  FZX_SESSION="$SID" run "$FZX" _cb notify copy 'a (b)'
  [ "$status" -eq 0 ]
  [ "$(< "$BATS_TEST_TMPDIR/clip")" = 'a (b)' ]
  # the clipboard icon and "copied" bold in notify_ok's color, then what was copied as it is
  [[ "$output" == "change-footer["$'\e[1;38;5;80m'"$(printf '\U000F014E') copied"$'\e[0m'"  a (b)]+bg-transform(sleep 0.5; $FZX _cb footer "[0-9]*-[0-9]*")" ]]
  FZX_SESSION="$SID" run "$FZX" _cb notify copy x y z
  [[ "$output" == "change-footer("*"copied"$'\e[0m'"  3 items)+"* ]]
  # NO_COLOR: no escapes; FZX_ICONS=none: no icon
  NO_COLOR=1 FZX_ICONS=none FZX_SESSION="$SID" run "$FZX" _cb notify copy 'a'
  [[ "$output" == "change-footer(copied  a)+"* ]]
}

@test "notify callback: module actions show their description, failures the first stderr line" {
  echo 'action  ping  -  ping the items  silent,notify' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  echo 'action  fail  -  -               silent,notify' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  kept
  FZX_SESSION="$SID" run "$FZX" _cb notify ping a b
  [[ "$output" == "change-footer"?*"✓ ping the items (2)"*"+bg-transform("* && "$output" != *bg-cancel* ]]
  [ "$(< "$COUNTER_FILE.actions")" = "ping a b" ]
  FZX_SESSION="$SID" run "$FZX" _cb notify fail a
  [ "$status" -eq 0 ]
  [[ "$output" == "change-footer"?*"✗ fail failed: action stderr"*"+bg-transform("* ]]
  grep -q "action stderr" "$LOG"
}

@test "footer callback: the component line from the current state; nothing when it is in the header" {
  printf '%s\n' 'toggle  hidden  -  hidden  -' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  kept
  FZX_SESSION="$SID" "$FZX" _cb toggle hidden > /dev/null
  FZX_SESSION="$SID" run "$FZX" _cb footer
  [[ "$output" == *hidden* ]]
  echo 'FZX_HEADER_POSITION=header' > "$FZX_CONFIG_DIR/config.sh"
  FZX_SESSION="$SID" run "$FZX" _cb footer
  [ -z "$output" ]
}

@test "note_ok and note_fail: a module's notes marked and colored as the notify flag's" {
  load_libs log callback
  FZX_COLORS[notify_ok]=32 FZX_COLORS[notify_fail]=31
  local a
  fzx::note_ok "switched" a
  [[ "$a" == "change-footer("$'\e[32m'"✓ switched"$'\e[0m'")+bg-transform(sleep 2; "* ]]
  fzx::note_fail "not a branch name: x" a
  [[ "$a" == "change-footer("$'\e[31m'"✗ not a branch name: x"$'\e[0m'")+"* ]]
  NO_COLOR=1 fzx::note_fail "plain" a
  [[ "$a" == "change-footer(✗ plain)+"* ]]
  # every module note goes through them: none passes the notify colors by hand
  ! grep -rn 'footer_note .*notify_\(ok\|fail\)' "$FZX_REPO/lib" "$FZX_REPO/modules" | grep -v 'fzx::note_\(ok\|fail\)()'
}

@test "footer notes: an id each (time and process); only the latest note's timer puts the line back, an older one does nothing" {
  printf '%s\n' 'toggle  hidden  -  hidden  -' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  fake_clipboard
  kept
  FZX_SESSION="$SID" "$FZX" _cb toggle hidden > /dev/null
  local one two
  FZX_SESSION="$SID" run "$FZX" _cb notify copy a
  [[ "$output" =~ _cb\ footer\ ([0-9]+-[0-9]+)\)$ ]]
  one="${BASH_REMATCH[1]}"
  FZX_SESSION="$SID" run "$FZX" _cb notify copy b
  [[ "$output" =~ _cb\ footer\ ([0-9]+-[0-9]+)\)$ ]]
  two="${BASH_REMATCH[1]}"
  [ "$one" != "$two" ]
  # the first note's timer: replaced, so nothing
  FZX_SESSION="$SID" run "$FZX" _cb footer "$one"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  # the latest: the component line, as an action
  FZX_SESSION="$SID" run "$FZX" _cb footer "$two"
  [[ "$output" == change-footer?*hidden* ]]
}

@test "stderr of an action in the background and of a notify goes into the log capped (FZX_LOG_STDERR_KB)" {
  kept
  echo 'FZX_LOG_STDERR_KB=1' > "$FZX_CONFIG_DIR/config.sh"
  FZX_SESSION="$SID" COUNTER_NOISE=5000 run "$FZX" _cb notify noisy
  local i
  for ((i = 0; i < 50; i++)); do grep -q 'more lines left out' "$LOG" 2> /dev/null && break; sleep 0.1; done
  grep -q 'more lines left out' "$LOG"
  [ "$(grep -c '^noise ' "$LOG")" -lt 200 ]
  : > "$LOG"
  # (an action's stderr is read before the config loads: the default cap, 64 KB)
  FZX_SESSION="$SID" COUNTER_NOISE=12000 run "$FZX" _cb action noisy < /dev/null
  for ((i = 0; i < 50; i++)); do grep -q 'more lines left out' "$LOG" 2> /dev/null && break; sleep 0.1; done
  grep -q 'more lines left out' "$LOG"
  [ "$(grep -c '^noise ' "$LOG")" -lt 7000 ]
}

@test "callback: view pages the module's preview" {
  kept
  PAGER=cat FZX_SESSION="$SID" run "$FZX" _cb action view item
  [ "$output" = "preview:item" ]
}

@test "callback: confirm without an answer does not run the action" {
  kept
  # no terminal here, so the question cannot be answered: treated as no
  FZX_SESSION="$SID" run "$FZX" _cb action zap a < /dev/null
  [ "$status" -eq 0 ]
  [ ! -f "$COUNTER_FILE.actions" ]
  grep -q "action zap: not confirmed" "$LOG"
}

@test "asks: the action asks itself: foreground, no confirm in the binding or the callback; menu shows it asks" {
  echo 'action  ask  alt-k  ask itself  silent,notify,asks' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  run "$FZX" -m counter
  [ "$(fzf_bind alt-k)" = "alt-k:execute($FZX _cb action ask {+1})" ]
  run "$FZX_REPO/test/fixtures/modules/counter/module.sh"
  local dir="$FZX_REPO/test/fixtures/modules/counter"
  [ "$(fzf_bind alt-k)" = "alt-k:execute($dir/actions.sh ask {+1})" ]
  kept
  FZX_SESSION="$SID" run "$FZX" _cb action ask a < /dev/null
  [ "$(< "$COUNTER_FILE.actions")" = "ask a" ]
  ! grep -q "not confirmed" "$LOG" || false
  local out
  out="$(FZX_SESSION="$SID" "$FZX" _cb nav goto actions mark,ask a --fzx--)"
  CHILD="${out#become:"$FZX" --resume }"
  NO_COLOR=1 FZX_ICONS=unicode FZX_SESSION="$CHILD" run "$FZX" _cb source
  [[ "${lines[1]}" == $'ask\t?   ask'* ]]
  NO_COLOR=1 FZX_SESSION="$CHILD" run "$FZX" _cb preview ask
  [[ "$output" == *"asks        asks on the terminal itself, a question per kind of target"* ]]
}

@test "confirm: answers come from FZX_TTY in turn" {
  load_libs builtin
  printf 'yn' > "$BATS_TEST_TMPDIR/tty"
  FZX_TTY="$BATS_TEST_TMPDIR/tty"
  fzx::confirm "first?" a
  ! fzx::confirm "second?" b || false
  grep -q "second?" "$FZX_TTY"
}

@test "builtin: unknown names fail, copy without a clipboard tool fails" {
  run "$FZX" builtin bogus
  [ "$status" -eq 2 ]
  PATH="$BATS_TEST_TMPDIR/bin:/usr/bin:/bin" WAYLAND_DISPLAY= DISPLAY= TMUX= run "$FZX" builtin copy a
  [ "$status" -eq 1 ]
  [[ "$output" == *"no clipboard tool"* ]]
}

@test "nav restart drops the cache: the next load runs the source" {
  kept
  FZX_SESSION="$SID" "$FZX" _cb load > /dev/null
  FZX_SESSION="$SID" "$FZX" _cb load > /dev/null
  [ "$(< "$COUNTER_FILE")" = 1 ]
  FZX_SESSION="$SID" run "$FZX" _cb nav restart
  [[ "$output" == "become:$FZX --resume $SID" ]]
  FZX_SESSION="$SID" "$FZX" _cb load > /dev/null
  [ "$(< "$COUNTER_FILE")" = 2 ]
  [ ! -f "$DIR/state/fresh" ]
  FZX_SESSION="$SID" "$FZX" _cb load > /dev/null
  [ "$(< "$COUNTER_FILE")" = 2 ]
}

# open the actions menu of a kept counter session on a selection: CHILD is the menu's session
menu_open() {
  kept
  local out
  out="$(FZX_SESSION="$SID" "$FZX" _cb nav goto actions mark,edit,pick,open a b --fzx-- copy-line 'a line' --fzx--)"
  [[ "$out" == "become:$FZX --resume "* ]]
  CHILD="${out#become:"$FZX" --resume }"
}

@test "actions menu: lists the parent's actions that came with arguments" {
  menu_open
  FZX_SESSION="$CHILD" run "$FZX" _cb source
  [ "$status" -eq 0 ]
  local names
  names="$(printf '%s\n' "$output" | cut -f1 | tr '\n' ' ')"
  [ "$names" = "mark edit pick open copy-line " ]
  [[ "${lines[0]}" == *"alt-m"*"mark the items"* ]]
  NO_COLOR=1 FZX_SESSION="$CHILD" run "$FZX" _cb preview edit
  [[ "$output" == *$'flags\n  foreground  gets the terminal (editors, sudo, followers)\n  restart     the screen restarts with fresh data afterwards\n'* ]]
  [[ "$output" == *$'runs on:\n  a\n  b'* ]]
}

@test "actions menu: rows show how each runs, the key as a keycap and the default mark; columns line up" {
  menu_open
  NO_COLOR=1 FZX_ICONS=unicode FZX_SESSION="$CHILD" run "$FZX" _cb source
  [ "$status" -eq 0 ]
  # silent+reload, foreground+restart, print, become+default (no key), a built-in (no key)
  [ "${lines[0]}" = $'mark\t↯ ↻ mark          alt-m    mark the items' ]
  [ "${lines[1]}" = $'edit\t▶ ↻ edit          alt-e    edit the items' ]
  [ "${lines[2]}" = $'pick\t⇥   pick          alt-u    print a value' ]
  [ "${lines[3]}" = $'open\t⇥   open                 ⏎ open the item' ]
  [ "${lines[4]}" = $'copy-line\t↯   copy-line     alt-y    copy the whole lines' ]
  # the keys as the user's key style shows them
  echo 'FZX_KEY_STYLE=short' >> "$FZX_CONFIG_DIR/config.sh"
  NO_COLOR=1 FZX_ICONS=unicode FZX_SESSION="$CHILD" run "$FZX" _cb source
  [ "${lines[0]}" = $'mark\t↯ ↻ mark          M-m    mark the items' ]
  sed -i '$d' "$FZX_CONFIG_DIR/config.sh"
  # no icons: the name starts the row
  NO_COLOR=1 FZX_ICONS=none FZX_SESSION="$CHILD" run "$FZX" _cb source
  [ "${lines[0]}" = $'mark\tmark          alt-m    mark the items' ]
}

@test "actions menu: no enter mark on the default action when the module bound enter itself" {
  # a module that leaves enter to the default action: marked
  menu_open
  NO_COLOR=1 FZX_ICONS=unicode FZX_SESSION="$CHILD" run "$FZX" _cb source
  [[ "${lines[3]}" == *"⏎ open the item" ]]
  # one kept session at a time: kept finds it by listing them
  "$FZX" gc --all > /dev/null
  COUNTER_BIND_ENTER=1 kept
  [ "$(< "$DIR/meta/enter")" = "the module's own enter" ]
  local out
  out="$(FZX_SESSION="$SID" "$FZX" _cb nav goto actions mark,open a --fzx--)"
  CHILD="${out#become:"$FZX" --resume }"
  NO_COLOR=1 FZX_ICONS=unicode FZX_SESSION="$CHILD" run "$FZX" _cb source
  # the enter row first says what the module's enter does, and carries the mark instead
  [ "${lines[0]}" = $':enter\t⇥   enter                ⏎ the module\'s own enter' ]
  [[ "${lines[2]}" == $'open\t'* && "${lines[2]}" != *⏎* ]]
}

@test "actions menu: without a default action the enter row says enter prints the selection" {
  menu_open
  sed -i '/^action\topen\t/s/become,default/become/' "$DIR/meta/components"
  # as lib/actions.sh records it for a module with no default row and no enter of its own
  printf 'print the selection' > "$DIR/meta/enter"
  NO_COLOR=1 FZX_ICONS=unicode FZX_SESSION="$CHILD" run "$FZX" _cb source
  [ "${lines[0]}" = $':enter\t⇥   enter                ⏎ print the selection' ]
  [ "$(printf '%s\n' "$output" | grep -c ⏎)" -eq 1 ]
  NO_COLOR=1 FZX_SESSION="$CHILD" run "$FZX" _cb preview :enter
  [[ "$output" == *"enter  print the selection"* && "$output" == *"enter here goes back to it"* ]]
  # enter on it goes back to the screen
  FZX_SESSION="$CHILD" run "$FZX" _cb transform run :enter
  [ "$output" = "transform($FZX _cb nav back)" ]
}

@test "actions menu: a module without a default action records enter's description" {
  kept
  [ -f "$DIR/meta/enter" ] && false
  "$FZX" gc --all > /dev/null
  echo 'action  open  -  =  become' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  FZX_ENTER_DESC="print the counter" kept
  [ "$(< "$DIR/meta/enter")" = "print the counter" ]
}

@test "actions menu: colors from FZX_COLORS[actions_*]; built-ins dimmer; NO_COLOR draws none" {
  menu_open
  FZX_SESSION="$CHILD" run "$FZX" _cb source
  [[ "${lines[0]}" == *$'\e[1;38;5;111mmark '* && "${lines[0]}" == *$'\e[38;5;180;48;5;236m alt-m \e[0m'* ]]
  [[ "${lines[4]}" == *$'\e[38;5;252mcopy-line '* ]]
  [[ "${lines[3]}" == *$'\e[38;5;114m⏎\e[0m'* ]]
  NO_COLOR=1 FZX_SESSION="$CHILD" run "$FZX" _cb source
  [[ "$output" != *$'\e['* ]]
  NO_COLOR=1 FZX_SESSION="$CHILD" run "$FZX" _cb preview pick
  [[ "$output" != *$'\e['* && "$output" == *$'flags\n  print       replaces fzf and prints a value\n\n'* && "$output" == *"key    alt-u"* ]]
}

@test "actions menu: mode-scoped descriptions show the parent's mode's part; idle actions are left out" {
  menu_open
  printf 'mode\tone\t-\t-\tdefault\nmode\ttwo\t-\t-\t-\n' >> "$DIR/meta/components"
  sed -i 's/\tmark the items\t/\tone: mark the items; two: mark them twice\t/; s/\tedit the items\t/\tone: edit the items\t/' "$DIR/meta/components"
  printf two > "$DIR/state/mode"
  FZX_SESSION="$CHILD" run "$FZX" _cb source
  [ "$(printf '%s\n' "$output" | cut -f1 | tr '\n' ' ')" = "mark pick open copy-line " ]
  [[ "${lines[0]}" == *"mark them twice"* && "${lines[0]}" != *"one:"* ]]
  # the preview reads it the same way
  NO_COLOR=1 FZX_SESSION="$CHILD" run "$FZX" _cb preview mark
  [[ "${lines[0]}" == *"mark  mark them twice" ]]
  [[ "$output" != *"one: mark"* ]]
}

@test "actions menu: its own key goes back to the screen it was opened from" {
  menu_open
  FZX_SESSION="$CHILD" "$FZX" --resume > /dev/null
  [ "$(fzf_bind 'ctrl-\')" = "ctrl-\:transform:$FZX _cb nav back" ]
}

@test "actions menu: enter runs the action and goes back, or hands over for print/become" {
  menu_open
  FZX_SESSION="$CHILD" run "$FZX" _cb transform run mark
  [ "$output" = "execute($FZX _cb action run mark)+transform($FZX _cb nav back)" ]
  FZX_SESSION="$CHILD" run "$FZX" _cb transform run pick
  [ "$output" = "become($FZX _cb action run pick)" ]
}

@test "actions menu: run calls the parent's action with the menu's arguments and refreshes it" {
  menu_open
  FZX_SESSION="$CHILD" run "$FZX" _cb action run mark
  [ "$status" -eq 0 ]
  [ "$(< "$COUNTER_FILE.actions")" = "mark a b" ]
  # mark reloads: the parent's next load runs the source
  [ -f "$DIR/state/fresh" ]
  rm -f "$DIR/state/fresh"
  FZX_SESSION="$CHILD" run "$FZX" _cb action run pick
  [ "$(tail -n1 "$COUNTER_FILE.actions")" = "pick a b" ]
  [ ! -f "$DIR/state/fresh" ]
  FZX_SESSION="$CHILD" run "$FZX" _cb action run nope
  [ "$status" -eq 2 ]
}

@test "actions menu: without a parent screen it says so" {
  run "$FZX_REPO/modules/actions/source.sh"
  [ "$status" -eq 2 ]
  [[ "$output" == *"only runs as a child"* ]]
}

# prompt_on_terminal <code>: run it on a real terminal with stderr sent where fzx sends an action's, typing a line
prompt_on_terminal() {
  command -v script > /dev/null || skip "no script command"
  LOG="$BATS_TEST_TMPDIR/action.log"
  : > "$LOG"
  cat > "$BATS_TEST_TMPDIR/prompted.sh" << SCRIPT
source "$FZX_REPO/lib/core.sh"
$1
SCRIPT
  run bash -c "printf 'TYPEDTEXT\n' | timeout 8 script -qec \"bash '$BATS_TEST_TMPDIR/prompted.sh' 2>> '$LOG'\" /dev/null"
}

@test "a prompt under fzx: it and what is typed reach the terminal and stay out of the log" {
  prompt_on_terminal 'fzx::require ask; fzx::ask "'"$BATS_TEST_TMPDIR"'/hist" PROMPTTEXT answer; echo "got=$answer"; echo a-real-error >&2'
  [[ "$output" == *PROMPTTEXT* && "$output" == *TYPEDTEXT* && "$output" == *got=TYPEDTEXT* ]]
  run cat "$LOG"
  [[ "$output" != *PROMPTTEXT* && "$output" != *TYPEDTEXT* ]]
  # real errors still go to the log
  [[ "$output" == *a-real-error* ]]
}

@test "no producer is piped into grep -q: under pipefail its early exit can turn a match into a failure" {
  # one pipe (not ||), in code (not comments)
  run bash -c "cd '$FZX_REPO' && grep -rnE '[^|]\\| *(command )?grep +-[a-zA-Z]*q' lib modules bin | grep -vE '^[^:]+:[0-9]+: *#'"
  [ "$status" -eq 1 ]
}

@test "every prompt goes through fzx::tty_read: a bare read -p would draw into the log" {
  run bash -c "cd '$FZX_REPO' && grep -rnE '(^|[ ;(])read [^|]*-[a-zA-Z]*p[ \"\$]' lib modules bin | grep -vE 'tmux display-message|playerctl|command ps|lib/debug.sh'"
  [ "$status" -eq 1 ]
}

@test "fzx::tty_read without a terminal still reads, for scripts and tests" {
  run bash -c "source '$FZX_REPO/lib/core.sh'; printf 'hello there\n' | setsid bash -c 'source \"$FZX_REPO/lib/core.sh\"; fzx::tty_read -r -p \"no terminal: \" v; echo \"got=\$v\"'"
  [[ "$output" == *'got=hello there'* ]]
}

@test "background: bg-transform through the notify callback, the loading prompt first with reload; standalone silent" {
  echo 'action  scan  alt-s  scan it all  background,reload' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  run "$FZX" -m counter
  [ "$(fzf_bind alt-s)" = "alt-s:bg-transform($FZX _cb notify scan {+1})" ]
  echo 'FZX_ICON=x' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" -m counter
  [[ "$(fzf_bind alt-s)" == "alt-s:change-prompt("*"x"*")+bg-transform($FZX _cb notify scan {+1})" ]]
  rm -- "$FZX_CONFIG_DIR/config.sh"
  run "$FZX_REPO/test/fixtures/modules/counter/module.sh"
  local dir="$FZX_REPO/test/fixtures/modules/counter"
  [ "$(fzf_bind alt-s)" = "alt-s:execute-silent($dir/actions.sh scan {+1})+reload($dir/source.sh)" ]
}

@test "background: the notify callback reloads once the action is done" {
  echo 'action  mark  -  =  background,reload' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  kept
  FZX_SESSION="$SID" run "$FZX" _cb notify mark a
  [ "$status" -eq 0 ]
  [[ "$output" == *"reload($FZX _cb source)+change-footer("*"mark the items"* ]]
}

@test "a reload key: the row takes FZX_KEYS[reload_hard] in place of fzx's reload, listed once, no warning" {
  echo 'action  mark  reload  =  =' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  kept
  [ "$(fzf_bind_last ctrl-r)" = "ctrl-r:execute-silent($FZX _cb action mark {+1})+reload($FZX _cb source)" ]
  grep -q $'^action\tmark\tctrl-r\tmark the items\tsilent,reload,reload-key$' "$DIR/meta/components"
  ! grep -q "ctrl-r is bound twice" "$LOG" || false
  # the user's reload key goes with it
  "$FZX" gc --all > /dev/null
  echo 'FZX_KEYS[reload_hard]=f5' > "$FZX_CONFIG_DIR/config.sh"
  kept
  [ "$(fzf_bind_last f5)" = "f5:execute-silent($FZX _cb action mark {+1})+reload($FZX _cb source)" ]
}

@test "actions menu: an action sees the query and the selection count of the screen it acts on" {
  cat >> "$FZX_CONFIG_DIR/modules/counter/components.tsv" <<< 'action  see  alt-v  see it  foreground'
  kept
  local child out
  out="$(FZX_SESSION="$SID" FZF_SELECT_COUNT=3 FZF_QUERY='typed text' "$FZX" _cb nav goto actions see a --fzx--)"
  child="${out##*--resume }" child="${child%% *}"
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$child/state/parent_select")" = 3 ]
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$child/state/parent_query")" = "typed text" ]
}

@test "ids: an action gets a field's own blanks, a list in columns the trimmed field" {
  "$FZX" -m counter
  [[ "$(fzf_bind alt-m)" == *"action mark {+s1})"* ]] || [[ "$(fzf_bind alt-m)" == *"action mark {+1})"* ]]
  "$FZX" -m ps
  [[ "$(fzf_bind_last ctrl-y)" == *"{+1}"* ]]
  "$FZX" -m dirs
  [[ "$(fzf_bind_last ctrl-y)" == *"{+s1}"* ]]
}

@test "an action whose description has no part for the mode is refused there, saying so" {
  echo 'action  ping  alt-n  one, two: ping the items  silent,notify' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  kept
  FZX_SESSION="$SID" run "$FZX" _cb action ping a
  [ "$status" -eq 0 ]
  [ "$(< "$COUNTER_FILE.actions")" = "ping a" ]
  fzx::state_set mode three
  FZX_SESSION="$SID" run "$FZX" _cb action ping b
  [ "$status" -eq 2 ]
  [ "$(< "$COUNTER_FILE.actions")" = "ping a" ]
  FZX_SESSION="$SID" run "$FZX" _cb notify ping b
  [[ "$output" == *"ping failed: ping: not in three"* ]]
}

@test "--multi on every screen whatever fzf's defaults say, so actions take every marked item; a module's --no-multi wins" {
  stub_fzf
  FZF_DEFAULT_OPTS= FZF_DEFAULT_OPTS_FILE=/dev/null run "$FZX" -m counter
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --multi "* ]]
  # menu picks one: its own --no-multi comes after, which fzf takes
  FZF_DEFAULT_OPTS= FZF_DEFAULT_OPTS_FILE=/dev/null run "$FZX" -m menu
  read_fzf_args
  local i last=""
  for i in "${FZF_ARGS[@]}"; do [[ "$i" == --multi || "$i" == --no-multi ]] && last="$i"; done
  [ "$last" = --no-multi ]
}

@test "alt-n and alt-p mark and move on every screen; a module cannot take them (FZX_RESERVED_KEYS)" {
  echo 'action  ping  alt-n  ping the items  silent' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  run "$FZX" -m counter
  [ "$(fzf_bind alt-n)" = "alt-n:toggle+down" ]
  [ "$(fzf_bind alt-p)" = "alt-p:toggle+up" ]
}

@test "spawn: outlives its caller with ctrl-c at its default, in a session of its own; says what is missing" {
  local out="$BATS_TEST_TMPDIR/spawned" pid i
  run bash -c 'source "$1/lib/core.sh"; fzx::require builtin; fzx::spawn sh -c "echo \$\$ > \"\$1\"; exec sleep 30" _ "$2"' _ "$FZX_REPO" "$out"
  [ "$status" -eq 0 ] && [ -z "$output" ]
  for ((i = 0; i < 50; i++)); do [ -s "$out" ] && break; sleep 0.1; done
  pid="$(< "$out")"
  kill -0 "$pid"
  [ "$(ps -o sid= -p "$pid" | tr -d ' ')" = "$pid" ]
  # bit 2 of SigIgn is SIGINT
  (( (16#$(awk '/^SigIgn/ { print $2 }' "/proc/$pid/status") & 2) == 0 ))
  kill "$pid"
  run -127 bash -c 'source "$1/lib/core.sh"; fzx::require builtin; fzx::spawn no-such-program x' _ "$FZX_REPO"
  [ "$output" = "no-such-program not found" ]
}

@test "confirm: the question names the items' own field, the action gets its arguments alone" {
  kept
  printf 'yyy' > "$BATS_TEST_TMPDIR/tty"
  FZX_TTY="$BATS_TEST_TMPDIR/tty" FZX_SESSION="$SID" run "$FZX" _cb action zap id1 id2 --fzx-confirm-- $'\e[1mthe   first\e[0m' second
  [ "$status" -eq 0 ]
  [ "$(< "$COUNTER_FILE.actions")" = "zap id1 id2" ]
  grep -qx '  the first' "$BATS_TEST_TMPDIR/tty"
  grep -qx '  second' "$BATS_TEST_TMPDIR/tty"
  ! grep -q id1 "$BATS_TEST_TMPDIR/tty" || false
  # rows without the field: the arguments after all; "-": nothing
  printf 'y' > "$BATS_TEST_TMPDIR/tty"
  FZX_TTY="$BATS_TEST_TMPDIR/tty" FZX_SESSION="$SID" run "$FZX" _cb action zap id3 --fzx-confirm-- ''
  grep -q id3 "$BATS_TEST_TMPDIR/tty"
  printf 'y' > "$BATS_TEST_TMPDIR/tty"
  FZX_TTY="$BATS_TEST_TMPDIR/tty" FZX_SESSION="$SID" run "$FZX" _cb action zap id4 --fzx-confirm-- -
  ! grep -q id4 "$BATS_TEST_TMPDIR/tty" || false
  [[ "$(tail -1 "$COUNTER_FILE.actions")" == "zap id4" ]]
}

@test "confirm_items: ten, then how many more; a long one cut" {
  load_libs builtin
  local out long
  fzx::confirm_items out {1..12}
  [ "$(grep -c . <<< "$out")" -eq 11 ]
  [[ "$out" == *$'\n  10\n  and 2 more' ]]
  printf -v long '%0150d' 0
  fzx::confirm_items out "$long"
  [ "${#out}" -eq 100 ]
}

@test "confirm: modules whose arguments are ids name the row; standalone the binding asks with it" {
  local m
  for m in tmux:'{+2}' i3:'{+2}' ps:'{+}' gpg:'{+2}'; do
    run "$FZX" -m "${m%%:*}"
    read_fzf_args
    [[ "${FZF_ARGS[*]}" == *"--fzx-confirm-- ${m#*:}"* ]]
  done
  run "$FZX_REPO/modules/i3/module.sh"
  [[ "$(fzf_bind ctrl-x)" == *"builtin confirm kill {+2} && "*"actions.sh kill {+s1})"* ]]
}

@test "notify: FZX_NOTE_ITEMS_FOR names what was copied; the action gets its arguments only" {
  fake_clipboard
  kept
  export NO_COLOR=1 FZX_ICONS=none
  FZX_SESSION="$SID" run "$FZX" _cb notify copy 3 --fzx-confirm-- '  the   row  '
  [[ "$output" == "change-footer(copied  the row)+"* ]]
  [ "$(< "$BATS_TEST_TMPDIR/clip")" = 3 ]
  FZX_SESSION="$SID" run "$FZX" _cb notify copy 3 4 --fzx-confirm-- one two
  [[ "$output" == "change-footer(copied  2 items)+"* ]]
  [ "$(< "$BATS_TEST_TMPDIR/clip")" = $'3\n4' ]
  stub_fzf
  unset NO_COLOR
  run "$FZX" -m snippets
  [[ "$(fzf_bind ctrl-y)" == *"_cb notify copy "*" --fzx-confirm-- {+2}"* ]]
}

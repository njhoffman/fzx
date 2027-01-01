#!/usr/bin/env bats
# header components: styles, footer vs header placement, in-place refresh

load test_helper

setup() {
  setup_fzx
  stub_fzf
  mkdir -p "$FZX_CONFIG_DIR"
}

conf() { printf '%s\n' "$@" > "$FZX_CONFIG_DIR/config.sh"; }

line_for() {
  load_libs log config opts components
  fzx::config_load
  FZX_COMPONENT_STYLE="$1"
  # the pill shapes are what these tests check, not the toggle markers
  FZX_ICONS="${ICONS:-none}"
  FZX_COMP=($'toggle\tk\t-\t-\t-')
  FZX_MODES=(a b) FZX_MODE=b FZX_TOGGLES=k FZX_SORT=""
  fzx::component_line LINE
}

@test "round: rounded pills, on/off backgrounds from FZX_COLORS" {
  line_for round
  [[ "$LINE" == *$'\e[48;5;237;38;5;248ma\e[0m'* ]]
  [[ "$LINE" == *$'\e[48;5;24;38;5;195mb\e[0m'* ]]
  [[ "$LINE" == *$'\e[48;5;24;38;5;195mk\e[0m'* ]]
}

@test "triangle: one powerline with an arrow between items" {
  line_for triangle
  [[ "$LINE" == *$'\e[48;5;237;38;5;248m a \e[38;5;237;48;5;24m'* ]]
  [[ "$LINE" == *$'\e[0m\e[38;5;24m\e[0m' ]]
}

@test "bubble and FZX_HEADER_STYLE, the older names, still work" {
  line_for bubble
  [[ "$LINE" == *$'\e[48;5;24;38;5;195mk\e[0m'* ]]
  load_libs log config opts components
  FZX_COMPONENT_STYLE="" FZX_HEADER_STYLE=triangle
  fzx::component_style s
  [ "$s" = triangle ]
  FZX_COMPONENT_STYLE=minimal
  fzx::component_style s
  [ "$s" = minimal ]
}

@test "minimal: toggles without markers; icon: switch markers, or dots; the sort keeps its icon in both" {
  local on off sort
  ICONS=nerd line_for minimal
  load_libs icons
  FZX_ICONS=nerd
  fzx::icon toggle_on on
  fzx::icon toggle_off off
  fzx::icon sort sort
  [[ "$LINE" != *"$on"* && "$LINE" == *$'m'"k"$'\e[0m'* ]]
  FZX_COMP=($'toggle\tk\t-\t-\t-' $'toggle\tj\t-\t-\t-') FZX_SORT=name
  fzx::component_line LINE
  [[ "$LINE" == *"$sort name"* ]]
  FZX_COMPONENT_STYLE=icon
  fzx::component_line LINE
  [[ "$LINE" == *"$on k"* && "$LINE" == *"$off j"* && "$LINE" == *"$sort name"* ]]
  FZX_TOGGLE_ICONS=dot
  fzx::component_line LINE
  [[ "$LINE" == *"● k"* && "$LINE" == *"○ j"* ]]
  FZX_ICONS=none
  fzx::component_line LINE
  [[ "$LINE" != *"●"* && "$LINE" == *"↓ name"* ]]
}

@test "none: no line at all, the mode keys still work" {
  line_for none
  [ -z "$LINE" ]
  conf 'FZX_COMPONENT_STYLE=none'
  run "$FZX" -m counter
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " != *" --footer="* ]]
  [ "$(fzf_bind alt-0)" = "alt-0:transform:$FZX _cb mode next" ]
}

@test "footer by default; header position puts the line above the module's header" {
  run "$FZX" -m counter
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --footer="*one*two*three* ]]
  [[ " ${FZF_ARGS[*]} " == *" --header=mode:one "* ]]
  conf 'FZX_HEADER_POSITION=header'
  "$FZX" --keep -m counter
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " != *" --footer="* ]]
  printf '%s\n' "${FZF_ARGS[@]}" | grep -q $'^--header=.*three.*$'
  printf '%s\n' "${FZF_ARGS[@]}" | grep -qx 'mode:one'
  [ "$(< "$(session_dirs)/meta/header")" = "mode:one" ]
}

@test "header position: refreshes fetch the header through the header callback" {
  conf 'FZX_HEADER_POSITION=header'
  "$FZX" --keep -m counter
  local sid
  sid="$(basename "$(session_dirs)")"
  FZX_SESSION="$sid" run "$FZX" _cb mode next
  [ "$output" = "change-border-label( counter:two )+transform-header($FZX _cb header)+reload($FZX _cb load)" ]
  FZX_SESSION="$sid" run "$FZX" _cb header
  [[ "${lines[0]}" == *one*two*three* ]]
  [ "${lines[1]}" = "mode:one" ]
}

@test "refresh hook: the module's header and search follow an in-place switch; a failing hook is skipped" {
  "$FZX" --keep -m counter -- x1
  local sid
  sid="$(basename "$(session_dirs)")"
  COUNTER_REFRESH=off COUNTER_ARGS_IN_HEADER=1 FZX_SESSION="$sid" run "$FZX" _cb mode next
  [[ "$output" == "change-border-label( counter:two )+change-footer("*")+disable-search+change-header(mode:two x1)+reload($FZX _cb load)" ]]
  COUNTER_REFRESH=keep FZX_SESSION="$sid" run "$FZX" _cb mode prev
  [[ "$output" == *")+change-header(mode:one)+reload("* && "$output" != *search* ]]
  # no hook output without the hook's say-so, and a failing hook leaves the refresh as it was
  FZX_SESSION="$sid" run "$FZX" _cb mode next
  [[ "$output" != *change-header* ]]
  COUNTER_REFRESH=fail FZX_SESSION="$sid" run "$FZX" _cb mode prev
  [ "$status" -eq 0 ]
  [[ "$output" != *change-header* && "$output" == *"reload("* ]]
  grep -q "counter::refresh failed" "$LOG"
  # the header position: into meta/header, drawn by the header callback
  conf 'FZX_HEADER_POSITION=header'
  COUNTER_REFRESH=on FZX_SESSION="$sid" run "$FZX" _cb mode next
  [ "$output" = "change-border-label( counter:two )+transform-header($FZX _cb header)+enable-search+reload($FZX _cb load)" ]
  FZX_SESSION="$sid" run "$FZX" _cb header
  [ "${lines[1]}" = "mode:two" ]
}

@test "standalone shows the component line too" {
  run "$(readlink -f "$BATS_TEST_DIRNAME/fixtures/modules/counter")/module.sh"
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --footer="*one*two*three* ]]
}

@test "kill_left_behind: ends a process of this test that blocks every other signal, and no other" {
  local stuck other i
  python3 -c 'import signal, time; signal.pthread_sigmask(signal.SIG_BLOCK, range(1, 65)); print("on", flush=True); time.sleep(60)' > "$BATS_TEST_TMPDIR/on" 3>&- &
  stuck=$!
  FZX_CACHE_DIR=/elsewhere sleep 60 3>&- &
  other=$!
  for ((i = 0; i < 100; i++)); do [[ -s "$BATS_TEST_TMPDIR/on" ]] && break; sleep 0.1; done
  kill_left_behind
  wait "$stuck" || [ "$?" -eq 137 ]
  kill -0 "$other"
  kill "$other"
}

@test "views with a header row print one first (else the first item is lost to --header-lines): every mode listed offline" {
  # the modules FZX_BENCH_NAMED_ONLY names (remote, slow or with side effects) are left out; a mode whose source
  # fails or prints nothing here passes. A header row: no word (or "-"), the sort arrow, or a column title
  local probe="$BATS_TEST_TMPDIR/probe.sh" skip d m targets=()
  cat > "$probe" << 'EOF'
#!/usr/bin/env bash
exec < /dev/null
source "$2/lib/core.sh" && fzx::require log config rows || { echo "$1: fzx did not load"; exit 1; }
if [[ "$1" != *:* ]]; then
  # a module: each of its modes (FZX_MODES, whatever its components.tsv generates)
  (fzx::_rows_load "$1" > /dev/null 2>&1; printf '%s\n' "${FZX_MODES[@]}") | while read -r mode; do
    [[ -n "$mode" ]] && timeout 8 bash "$0" "$1:$mode" "$2"
  done
  exit 0
fi
fzx::_rows_load "$1" 2> /dev/null || exit 0
((${_FZX_ROWS[header]:-0})) || exit 0
line="$(fzx::_rows_source 2> /dev/null | head -1)"
[[ -z "$line" || "$line" == *[↑↓]* ]] && exit 0
w="$(printf '%s\n' "$line" | fzx::_rows_awk '{ print word($0) }')"
[[ -z "$w" || "$w" == - || "$w" =~ ^[A-Z%]+$ ]] && exit 0
printf '%s: the first row is an item (%s)\n' "$1" "$w"
EOF
  skip=" $(bash -c 'source "$1"; echo "${FZX_BENCH_NAMED_ONLY[*]}"' _ "$FZX_REPO/config/defaults.sh") "
  for d in "$FZX_REPO"/modules/*/; do
    m="${d%/}" m="${m##*/}"
    [[ "$skip" == *" $m "* ]] || targets+=("$m")
  done
  ((${#targets[@]} > 20))
  export FZX_SORTED_SHOW=header
  run bash -c 'printf "%s\n" "${@:3}" | xargs -P 8 -I{} timeout 60 bash "$1" {} "$2"' _ "$probe" "$FZX_REPO" "${targets[@]}"
  # a source cut off by its timeout can leave a child
  kill_left_behind
  [ -z "$output" ] || { printf '%s\n' "$output"; return 1; }
}

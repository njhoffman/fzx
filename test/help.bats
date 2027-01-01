#!/usr/bin/env bats
# f1 help: the shortcuts page (fzx keys), from the bindings fzx::bind records and the component rows

load test_helper

setup() {
  setup_fzx
  stub_fzf
}

# run the f1 binding's preview command, as fzf would (bash -c), without colors
help_text() {
  local bind cmd
  bind="$(fzf_bind f1)"
  cmd="$(bash -c "${bind#f1:transform:}")"
  cmd="${cmd#show-preview+preview:}"
  bash -c "$cmd" | sed 's/\x1b\[[0-9;:]*m//g'
}

# one section of the page ("▌ NAME  subtitle" up to the next title), from $output
section() {
  printf '%s\n' "$output" | awk -v t="▌ $1 " 'index($0, t) == 1 { on = 1; next } /^▌ / { on = 0 } on'
}

@test "f1: the components, this screen's keys, then fzx's, the global ones and the free keys" {
  run "$FZX" -m ps
  run help_text
  local titles
  titles="$(printf '%s\n' "$output" | grep '^▌' | cut -d' ' -f2 | tr '\n' ' ')"
  [ "$titles" = "components ps fzx global free " ]
  # the version opens the page, with how long ago it came out
  local v
  v="$(< "$FZX_REPO/VERSION")"
  [[ "${lines[0]}" == "fzx $v" || "${lines[0]}" == "fzx $v ("*")" ]]
  run section ps
  [[ "$output" =~ ctrl-x\ +action:\ send\ SIGTERM ]]
  [[ "$output" =~ ctrl-o\ +open\ the\ children ]]
  [[ "$output" =~ alt-k\ +toggle:\ all,\ top,\ tree:\ show\ kernel\ threads ]]
  [[ "$output" != *ctrl-r* ]]
}

@test "f1: fzx's keys, with what they take over from fzf; components list names and keys" {
  run "$FZX" -m ps
  run help_text
  local all="$output"
  run section fzx
  [[ "$output" =~ ctrl-r\ +reload:\ run\ the\ source\ again ]]
  [[ "$output" =~ alt-left\ +back\ to\ the\ previous\ screen\ +over\ fzf:\ backward-word ]]
  [[ "$output" =~ f1\ +this\ help ]]
  output="$all"
  run section components
  [[ "$output" == *"modes    user  all  top  tree"* ]]
  [[ "$output" == *"toggles  kernel [alt-k]"* ]]
  [[ "$output" == *"actions  term [ctrl-x]  kill"* ]]
}

@test "f1: the line of actions has this mode's only (glyphs: no palette of a block)" {
  run "$FZX" -m glyphs:blocks
  # (the session, which has the mode, ended with the stub)
  FZX_MODE=blocks run help_text
  [[ "$output" == *"actions  copy "* && "$output" != *palette* ]]
  run "$FZX" -m glyphs:nerd
  FZX_MODE=nerd run help_text
  [[ "$output" == *"palette [alt-P]"* ]]
}

@test "rebinding a key changes both the binding and the help" {
  mkdir -p "$FZX_CONFIG_DIR"
  echo 'FZX_KEYS[help]=f3' > "$FZX_CONFIG_DIR/config.sh"
  mkdir -p "$FZX_CONFIG_DIR/modules/ps"
  echo 'action  term  f5  =  =' > "$FZX_CONFIG_DIR/modules/ps/components.tsv"
  run "$FZX" -m ps
  [[ "$(fzf_bind f5)" == "f5:transform($FZX _cb notify term "* ]]
  run fzf_bind f1
  [ "$status" -eq 1 ]
  local bind cmd
  bind="$(fzf_bind f3)"
  cmd="$(bash -c "${bind#f3:transform:}")"
  run bash -c "${cmd#show-preview+preview:}"
  [[ "$output" == *"f5"*"send SIGTERM"* ]]
  [[ "$output" == *"f3"*"this help"* ]]
}

@test "several keys per action: a binding per key, each in f1, checked and reserved one by one" {
  mkdir -p "$FZX_CONFIG_DIR/modules/ps"
  echo 'FZX_KEYS[back]="alt-left,ctrl-bspace"' > "$FZX_CONFIG_DIR/config.sh"
  # ctrl-f is reserved for modules: the action keeps its other key
  echo 'action  term  f5,ctrl-f  =  =' > "$FZX_CONFIG_DIR/modules/ps/components.tsv"
  run "$FZX" -m ps
  [ "$(fzf_bind alt-left)" = "alt-left:transform:$FZX _cb nav back" ]
  [ "$(fzf_bind ctrl-bspace)" = "ctrl-bspace:transform:$FZX _cb nav back" ]
  [[ "$(fzf_bind f5)" == "f5:transform($FZX _cb notify term "* ]]
  run fzf_bind ctrl-f
  [ "$status" -eq 1 ]
  grep -q "key ctrl-f is reserved" "$LOG"
  run help_text
  run section fzx
  [[ "$output" =~ alt-left\ +back\ to ]] && [[ "$output" =~ ctrl-bspace\ +back\ to ]] || false
  # the comma key is a key, not a separator
  load_libs log
  local ks=()
  fzx::split_keys "alt-.,alt-," ks
  [ "${#ks[@]}" -eq 2 ] && [ "${ks[1]}" = "alt-," ] || false
  # the fast paths split as the character walk does
  local s want got
  declare -A cases=([esc]="[esc]" [esc,ctrl-g]="[esc][ctrl-g]" [alt-,,esc]="[alt-,][esc]" [,]="[,]" [a,,]="[a][,]"
    [,,a]="[,][a]" [ctrl-,,b]="[ctrl-,][b]" [a,]="[a]" [f1,f2,f3]="[f1][f2][f3]")
  for s in "${!cases[@]}"; do
    fzx::split_keys "$s" ks
    got="$(printf '[%s]' "${ks[@]}")"
    [ "$got" = "${cases[$s]}" ] || { echo "$s: $got, not ${cases[$s]}"; return 1; }
  done
  # a header cell's width counts characters in any locale, without a fork
  load_libs header
  local w
  LC_ALL=C fzx::header_width "ab↑" w
  [ "$w" = 3 ]
  [ "$(fzx::header_width "↓")" = 1 ]
  # each key of a list is taken, not free
  echo 'FZX_KEYS[back]="alt-left,alt-q"' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" -m ps
  run help_text
  run section free
  [[ " $output " =~ [[:space:]]alt-j[[:space:]] && ! " $output " =~ [[:space:]]alt-q[[:space:]] ]] || false
}

@test "binding one key twice logs a warning" {
  mkdir -p "$FZX_CONFIG_DIR"
  mkdir -p "$FZX_CONFIG_DIR/modules/ps"
  echo 'action  term  ctrl-r  =  =' > "$FZX_CONFIG_DIR/modules/ps/components.tsv"
  run "$FZX" -m ps
  grep -q "key ctrl-r is bound twice (reload: run the source again / action: send SIGTERM to the selected processes (yours; others: sudo-term))" "$LOG"
}

@test "standalone modules have help too, without session-only keys" {
  run "$BATS_TEST_DIRNAME/../modules/ps/module.sh"
  run help_text
  local all="$output"
  run section ps
  [[ "$output" == *"ctrl-x"* && "$output" != *"ctrl-o"* ]]
  output="$all"
  run section fzx
  [[ "$output" != *"alt-left"* ]]
}

@test "a module without modes lists no modes" {
  COUNTER_MODES="" run "$FZX" -m counter
  run help_text
  run section components
  [[ "$output" != *modes* ]]
}

@test "fzx::bind and key_hints: module scope only in hints" {
  load_libs log session opts
  FZX_OPTS=() FZX_HELP=()
  _FZX_BIND_SCOPE=fzx fzx::bind ctrl-r reload:x "core thing"
  _FZX_BIND_SCOPE=m fzx::bind alt-a 'execute(a)' "do a"
  _FZX_BIND_SCOPE=m fzx::bind alt-b 'execute(b)' "do b"
  [ "${FZX_OPTS[*]}" = "--bind ctrl-r:reload:x --bind alt-a:execute(a) --bind alt-b:execute(b)" ]
  local hints
  fzx::key_hints hints
  [ "$hints" = "alt-a do a  alt-b do b" ]
}

@test "f1: global keys are the user's binds, then fzf's defaults; fzx's own win; free keys" {
  printf '%s\n' "# comment --bind 'ctrl-t:nope'" "--bind 'ctrl-t:toggle-all,alt-j:first'" \
    "--bind=\"ctrl-r:change-preview-window(a,b|c)\"" > "$BATS_TEST_TMPDIR/fzfrc"
  FZF_DEFAULT_OPTS_FILE="$BATS_TEST_TMPDIR/fzfrc" FZF_DEFAULT_OPTS="--bind f9:abort" run "$FZX" -m ps
  FZF_DEFAULT_OPTS_FILE="$BATS_TEST_TMPDIR/fzfrc" FZF_DEFAULT_OPTS="--bind f9:abort" run help_text
  local all="$output"
  run section global
  [[ "$output" =~ ctrl-t\ +yours\ +toggle-all ]]
  [[ "$output" =~ alt-j\ +yours\ +first ]]
  [[ "$output" =~ f9\ +yours\ +abort ]]
  [[ "$output" =~ ctrl-a\ +fzf\ +beginning-of-line ]]
  # taken by fzx (ctrl-r) or the module (ctrl-x): not listed as global
  [[ "$output" != *" ctrl-r "* && "$output" != *" ctrl-x "* && "$output" != *nope* && "$output" != *" start "* ]]
  output="$all"
  run section fzx
  [[ "$output" =~ ctrl-r\ +reload:\ run\ the\ source\ again\ +over\ yours:\ change-preview ]]
  output="$all"
  run section free
  local free
  free="$(printf '%s\n' "$output" | grep '^  ctrl  ')"
  [[ " $free " != *" ctrl-t "* && " $free " != *" ctrl-x "* && " $free " != *" ctrl-h "* && " $free " == *" ctrl-v "* ]]
}

@test "free keys: ctrl punctuation, ctrl-alt, alt punctuation and modified navigation; synonyms count as taken" {
  FZF_DEFAULT_OPTS_FILE= FZF_DEFAULT_OPTS= COLUMNS=400 run "$FZX" keys k:$'x\tctrl-_\ta' k:$'x\tctrl-6\ta' k:$'x\tctrl-alt-x\ta' k:$'x\talt-.\ta' k:$'x\tctrl-page-up\ta'
  output="$(printf '%s' "$output" | sed 's/\x1b\[[0-9;:]*m//g')"
  run section free
  local row
  row="$(printf '%s\n' "$output" | grep '^  ctrl  ')"
  [[ " $row " == *" ctrl-space "* && " $row " == *' ctrl-\ '* && " $row " == *" ctrl-] "* ]]
  # bound as ctrl-_ and ctrl-6: their synonyms ctrl-/ and ctrl-^ are taken
  [[ " $row " != *" ctrl-/ "* && " $row " != *" ctrl-^ "* ]]
  row="$(printf '%s\n' "$output" | grep '^  ctrl-alt  ')"
  [[ " $row " == *" ctrl-alt-a "* && " $row " != *" ctrl-alt-x "* && " $row " != *" ctrl-alt-h "* ]]
  row="$(printf '%s\n' "$output" | grep '^  alt  ')"
  [[ " $row " == *" alt-- "* && " $row " == *" alt-, "* && " $row " != *" alt-. "* && " $row " != *" alt-[ "* ]]
  # alt-/ is fzf's toggle-wrap-word
  [[ " $row " != *" alt-/ "* ]]
  row="$(printf '%s\n' "$output" | grep '^  nav  ')"
  [[ " $row " == *" ctrl-page-down "* && " $row " == *" shift-delete "* && " $row " != *" ctrl-page-up "* ]]
  # fzf has no shift-f1..f12
  [[ "$output" != *shift-f1* ]]
}

@test "free keys: rows wrap by characters, not bytes" {
  FZF_DEFAULT_OPTS_FILE= FZF_DEFAULT_OPTS= COLUMNS=60 run "$FZX" keys s:glyph
  output="$(printf '%s' "$output" | sed 's/\x1b\[[0-9;:]*m//g')"
  run section free
  local l longest=0
  while IFS= read -r l; do ((${#l} > longest)) && longest=${#l}; done <<< "$output"
  # 60 columns less the 14 of the label: a byte count would have stopped at about a third of that
  ((longest <= 60 && longest > 50))
}

@test "fzx keys: synonyms fold into one name; continuation lines and double quotes parse" {
  printf '%s\n' "--bind 'return:accept' \\" "  --bind \"bs:kill-line\"" > "$BATS_TEST_TMPDIR/fzfrc"
  FZF_DEFAULT_OPTS_FILE="$BATS_TEST_TMPDIR/fzfrc" FZF_DEFAULT_OPTS= run "$FZX" keys k:$'fzx\tshift-tab\tx'
  output="$(printf '%s' "$output" | sed 's/\x1b\[[0-9;:]*m//g')"
  [[ "$output" =~ enter\ +yours\ +accept ]]
  [[ "$output" =~ bspace\ +yours\ +kill-line ]]
  run section fzx
  [[ "$output" == *"btab"* ]]
}

@test "f1: a --bind per help key; an empty FZX_KEYS[help] binds none and fzf still starts; events are no keys on the page" {
  mkdir -p "$FZX_CONFIG_DIR"
  echo 'FZX_KEYS[help]="f1,alt-,"' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" -m ps
  [[ "$(fzf_bind f1)" == "f1:transform:$FZX keys --toggle "* ]]
  [[ "$(fzf_bind alt-,)" == "alt-,:transform:$FZX keys --toggle "* ]]
  echo 'FZX_KEYS[help]=""' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" -m ps
  [ "$status" -eq 0 ]
  read_fzf_args
  local a
  for a in "${FZF_ARGS[@]}"; do [[ "$a" != ":transform:"* ]]; done
  # click-header (the sort click) is bound, but never offered to fzx keys as a key
  echo 'FZX_KEYS[help]=f1' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" -m ps
  [[ "$(fzf_bind click-header)" == click-header:* ]]
  [[ "$(fzf_bind f1)" != *click-header* ]]
}

@test "f1 again: the grid; a third time off (the regular preview), then the list; FZF_ACTION tells them apart" {
  run "$FZX" -m ps
  local bind
  bind="$(fzf_bind f1)"
  [[ "$bind" == "f1:transform:$FZX keys --toggle s:full m:ps "* ]]
  run bash -c "${bind#f1:transform:}"
  [[ "$output" == "show-preview+preview:$FZX keys s:full m:ps "* && "$output" != *l:grid* ]]
  FZF_ACTION=show-preview run bash -c "${bind#f1:transform:}"
  [[ "$output" == "ignore+preview:$FZX keys s:full m:ps "*" l:grid " ]]
  run bash -c "${output#ignore+preview:} | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == *"▌ keys  by modifier"* && "$output" != *"▌ free"* ]]
  [[ "$output" =~ ctrl-\ +a\ b\ c\ d\ e\ f\ g\ j ]]
  [[ "$output" =~ alt-shift-\ +A\ B ]]
  FZF_ACTION=ignore run bash -c "${bind#f1:transform:}"
  [ "$output" = 'refresh-preview+put()' ]
  FZF_ACTION=put run bash -c "${bind#f1:transform:}"
  [[ "$output" == show-preview+preview:* ]]
}

@test "grid: each key in the color of who binds it, free ones dim" {
  run "$FZX" keys m:ps k:$'ps\tctrl-x\tterm' k:$'fzx\talt-left\tback' l:grid
  [[ "$output" == *$'\e[1;38;5;45mx\e[0m'* ]]
  [[ "$output" == *$'\e[1;38;5;176mleft\e[0m'* ]]
  [[ "$output" == *$'\e[38;5;240mz\e[0m'* ]]
}

@test "key style: full, short or glyph in the page, components and free keys; FZX_KEY_STYLE reaches f1" {
  load_libs keys
  local l
  fzx::key_label ctrl-x l short && [ "$l" = "^X" ]
  fzx::key_label 'ctrl-\' l short && [ "$l" = '^\' ]
  fzx::key_label alt-left l short && [ "$l" = "M-left" ]
  fzx::key_label ctrl-alt-up l short && [ "$l" = "C-M-up" ]
  fzx::key_label shift-tab l short && [ "$l" = "S-tab" ]
  fzx::key_label alt-X l short && [ "$l" = "M-X" ]
  fzx::key_label ctrl-x l glyph && [ "$l" = "⌃X" ]
  fzx::key_label alt-left l glyph && [ "$l" = "⌥←" ]
  fzx::key_label alt-X l glyph && [ "$l" = "⌥⇧X" ]
  fzx::key_label alt-bs l glyph && [ "$l" = "⌥⌫" ]
  fzx::key_label f5 l glyph && [ "$l" = "F5" ]
  fzx::key_label alt-left l full && [ "$l" = "alt-left" ]
  run bash -c "'$FZX' keys s:glyph m:ps k:\$'ps\tctrl-x\tterm' c:\$'action\tterm\tctrl-x,f5\tkill' | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == *"term [⌃X,F5]"* ]]
  [[ "$output" =~ ⌃X\ +term ]]
  [[ "$(printf '%s\n' "$output" | sed -n '/^▌ free/,$p')" =~ ⌃[A-Z] ]]
  mkdir -p "$FZX_CONFIG_DIR"
  echo 'FZX_KEY_STYLE=short' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" -m ps
  [[ "$(fzf_bind f1)" == "f1:transform:$FZX keys --toggle s:short "* ]]
  run help_text
  [[ "$output" =~ \^R\ +reload ]]
}

@test "f1: the version's age: its tag's date, else its CHANGELOG section's day, else nothing" {
  local root="$BATS_TEST_TMPDIR/root" age
  mkdir -p "$root"
  git -C "$root" init -q
  git -C "$root" -c user.name=t -c user.email=t@t commit -q --allow-empty -m one
  GIT_COMMITTER_DATE="@$((EPOCHSECONDS - 4 * 86400 - 60))" git -C "$root" -c user.name=t -c user.email=t@t tag -a v1.2.0 -m v1.2.0
  printf '## [1.3.0] - %s\n\n## [1.1.0] - %s\n\n## [1.0.0] - %s\n' "$(date +%F)" "$(date -d yesterday +%F)" \
    "$(date -d '400 days ago' +%F)" > "$root/CHANGELOG.md"
  load_libs log
  FZX_ROOT="$root" fzx::version_age 1.2.0 age
  [ "$age" = "4 days ago" ]
  FZX_ROOT="$root" fzx::version_age 1.3.0 age
  [ "$age" = today ]
  FZX_ROOT="$root" fzx::version_age 1.1.0 age
  [ "$age" = yesterday ]
  FZX_ROOT="$root" fzx::version_age 1.0.0 age
  [ "$age" = "1 year ago" ]
  FZX_ROOT="$root" fzx::version_age 2.0.0 age
  [ -z "$age" ]
  # a dot in the version matches only a dot
  FZX_ROOT="$root" fzx::version_age 1x3x0 age
  [ -z "$age" ]
  local s w
  for s in "0:just now" "59:just now" "60:1 minute ago" "7200:2 hours ago" "86400:1 day ago" \
    "$((59 * 86400)):59 days ago" "$((90 * 86400)):3 months ago" "$((800 * 86400)):2 years ago"; do
    fzx::_age_words "${s%%:*}" w
    [ "$w" = "${s#*:}" ]
  done
}

@test "fzx keys by hand: fzx's own keys are in use, not free; KEYs show only those; an unknown one or a switch fails" {
  export FZF_DEFAULT_OPTS_FILE= FZF_DEFAULT_OPTS= NO_COLOR=1 COLUMNS=400
  run "$FZX" keys
  [ "$status" -eq 0 ]
  local all="$output"
  run section fzx
  [[ "$output" == *"ctrl-r"*"reload"* && "$output" == *"alt-1"* ]]
  output="$all"
  run section free
  [[ " $output " != *" alt-1 "* ]]
  run "$FZX" keys ctrl-r ctrl-a
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == *"ctrl-r"*"fzx: reload"* && "${lines[1]}" == *"ctrl-a"*"fzf"* ]]
  run "$FZX" keys nope
  [ "$status" -eq 2 ]
  [[ "$output" == *"no such key: nope"* ]]
  run "$FZX" keys --bogus
  [ "$status" -eq 2 ]
}

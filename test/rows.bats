#!/usr/bin/env bats
# fzx rows / fzx preview-item: a module's rows and previews for a shell completion list (fzf-tab), without fzf
# or a terminal

load test_helper

setup() {
  setup_fzx
  make_rowsfix
}

plain() { sed 's/\x1b\[[0-9;:]*m//g'; }

# make_rowsfix: a module in this test's own module dir with a mode for each case:
#   plain   whitespace fields, a colored header, the word padded inside its color (as ps draws its pids)
#   tab     tab fields, --with-nth=2, enter prints field 1, the word is field 3 (FZX_WORD_NTHS); two rows look alike
#   live    rows that follow the query (--disabled)
#   noword  no --accept-nth
#   simple  the word is field 1; ROWSFIX_RUNS counts its runs, ROWSFIX_SLEEP delays it
make_rowsfix() {
  local d="$BATS_TEST_TMPDIR/modules/rowsfix"
  mkdir -p "$d"
  export FZX_MODULE_PATH="$BATS_TEST_TMPDIR/modules:$FZX_MODULE_PATH"
  printf 'mode\t%s\t-\trowsfix %s\t-\n' plain plain tab tab live live noword noword simple simple > "$d/components.tsv"
  printf 'sort\t%s\t-\tsort %s\t%s\n' y y default x x - >> "$d/components.tsv"
  printf 'toggle\tt\t-\ttoggle t\t-\n' >> "$d/components.tsv"
  cat > "$d/config.sh" << 'EOF'
declare -gA FZX_WORD_NTHS
FZX_WORD_NTHS[tab]=3
FZX_ROWS_KIND_NTH=2
EOF
  cat > "$d/module.sh" << 'EOF'
#!/usr/bin/env bash
FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${FZX_ROOT:-$FZX_MODULE_DIR/../../..}/lib/core.sh"
source "$FZX_MODULE_DIR/source.sh"
rowsfix::opts() {
  case "$FZX_MODE" in
    plain) FZX_OPTS+=(--header-lines=1 --accept-nth=1 --preview "$(fzx::cb preview '{1}' '{q}' '{-1}')") ;;
    tab) FZX_OPTS+=(--delimiter=$'\t' --with-nth=2 --accept-nth=1 --header-lines=1 --preview "$(fzx::cb preview '{3}' '{1}' '{n}')") ;;
    live) FZX_OPTS+=(--disabled --accept-nth=1) ;;
    noword) FZX_OPTS+=(--preview "$(fzx::cb preview '{1}')") ;;
    simple) FZX_OPTS+=(--accept-nth=1) ;;
  esac
}
fzx::module_main "$@"
EOF
  cat > "$d/source.sh" << 'EOF'
#!/usr/bin/env bash
rowsfix::source() {
  [[ -t 0 ]] && printf 'stdin is a terminal\n' >&2
  case "$FZX_MODE" in
    plain)
      printf '\e[1m  ID\e[0m NAME\n'
      printf '\e[35m   7\e[0m seven\n'
      printf '\e[35m  42\e[0m forty   two\n'
      printf 'sort=%s toggles=%s\n' "${FZX_SORT:-}" "${FZX_TOGGLES:-}"
      ;;
    tab)
      printf 'id\t\e[2mNAME\e[0m\tword\n'
      printf 'i1\t\e[32mone\e[0m\tw-one\n'
      printf 'i2\ttwo\tw-two\n'
      printf 'i3\t\e[31mtwo\e[0m\tw-dup\n'
      printf 'i4\tfour\t\n'
      printf 'i5\ttrail \ttrail \n'
      # a message row (no word) and an error row (FZX_ROWS_KIND_NTH=2)
      printf -- '-\tnothing more here\t-\n'
      printf 'i6\terror\tw-error\n'
      ;;
    *)
      [[ -n "${ROWSFIX_RUNS:-}" ]] && printf 'run\n' >> "$ROWSFIX_RUNS"
      [[ -n "${ROWSFIX_SLEEP:-}" ]] && sleep "$ROWSFIX_SLEEP"
      printf 'a b\n'
      ;;
  esac
}
[[ "${BASH_SOURCE[0]}" == "$0" ]] && rowsfix::source "$@"
EOF
  cat > "$d/preview.sh" << 'EOF'
#!/usr/bin/env bash
FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
rowsfix::preview() {
  local a
  for a in "$@"; do printf '[%s]' "$a"; done
  printf ' cols=%s stdin=%s\n' "${FZF_PREVIEW_COLUMNS:-}" "$([[ -t 0 ]] && echo tty || echo none)"
}
[[ "${BASH_SOURCE[0]}" == "$0" ]] && rowsfix::preview "$@"
EOF
  chmod +x "$d"/*.sh
}

@test "rows: whitespace fields: the word is the first field without its color or padding, the row as drawn" {
  run --separate-stderr "$FZX" rows rowsfix:plain < /dev/null
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'\t\e[1m  ID\e[0m NAME' ]
  [ "${lines[1]}" = $'7\t\e[35m   7\e[0m seven' ]
  [ "${lines[2]}" = $'42\t\e[35m  42\e[0m forty   two' ]
}

@test "rows: the mode defaults to the module's first" {
  run --separate-stderr "$FZX" rows rowsfix < /dev/null
  [ "$status" -eq 0 ]
  [ "${lines[1]}" = $'7\t\e[35m   7\e[0m seven' ]
}

@test "rows: tab fields: DISPLAY is the --with-nth field, the word FZX_WORD_NTHS' field, a look-alike row left out" {
  run --separate-stderr "$FZX" rows rowsfix:tab < /dev/null
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'\t\e[2mNAME\e[0m' ]
  [ "${lines[1]}" = $'w-one\t\e[32mone\e[0m' ]
  [ "${lines[2]}" = $'w-two\ttwo' ]
  # a blank at the end of a tab field is its own, not padding
  [ "${lines[3]}" = $'trail \ttrail' ]
  # w-dup's row reads "two" without its color, as w-two's does; i4 has no word
  [ "${#lines[@]}" -eq 4 ]
}

@test "rows: no DISPLAY has a tab, every line has exactly one" {
  run --separate-stderr "$FZX" rows rowsfix:tab < /dev/null
  local l
  for l in "${lines[@]}"; do
    [ "$(printf '%s' "$l" | tr -cd '\t' | wc -c)" -eq 1 ]
  done
}

@test "rows: NO_COLOR leaves the colors out" {
  NO_COLOR=1 run --separate-stderr "$FZX" rows rowsfix:plain < /dev/null
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'\t  ID NAME' ]
  [ "${lines[1]}" = $'7\t   7 seven' ]
}

@test "rows: FZX_SORT and FZX_TOGGLES reach the source" {
  FZX_SORT=x FZX_TOGGLES=t run --separate-stderr "$FZX" rows rowsfix:plain < /dev/null
  [ "${lines[3]}" = $'sort=x\tsort=x toggles=t' ]
}

@test "rows: the source gets no terminal on stdin" {
  run --separate-stderr "$FZX" rows rowsfix:plain
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"stdin is a terminal"* ]]
}

@test "rows: a mode whose rows follow the query, or with no word, prints nothing and fails" {
  run --separate-stderr "$FZX" rows rowsfix:live < /dev/null
  [ "$status" -ne 0 ]
  [ -z "$output" ]
  [[ "$stderr" == *"--disabled"* ]]
  run --separate-stderr "$FZX" rows rowsfix:noword < /dev/null
  [ "$status" -ne 0 ]
  [ -z "$output" ]
  [[ "$stderr" == *"no word"* ]]
}

@test "rows: an unknown module or mode, or none, fails with nothing on stdout" {
  run --separate-stderr "$FZX" rows nosuchmodule < /dev/null
  [ "$status" -eq 2 ]
  [ -z "$output" ]
  run --separate-stderr "$FZX" rows rowsfix:nosuchmode < /dev/null
  [ "$status" -eq 2 ]
  [ -z "$output" ]
  run --separate-stderr "$FZX" rows < /dev/null
  [ "$status" -eq 2 ]
}

@test "rows: run from inside an fzx screen, the session is left alone" {
  FZX_SESSION=nosuch FZX_SESSION_DIR="$BATS_TEST_TMPDIR/nosuch" run --separate-stderr "$FZX" rows rowsfix:plain < /dev/null
  [ "$status" -eq 0 ]
  [ ! -e "$BATS_TEST_TMPDIR/nosuch" ]
}

@test "preview-item: the module's preview command with the item's fields, quoted; {q} is empty" {
  FZF_PREVIEW_COLUMNS=33 run --separate-stderr "$FZX" preview-item rowsfix:plain 42 < /dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "[42][][two] cols=33 stdin=none" ]
}

@test "preview-item: tab fields, the item found by its word; {n} is its index" {
  run --separate-stderr "$FZX" preview-item rowsfix:tab w-two < /dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "[w-two][i2][1] cols= stdin=none" ]
}

@test "preview-item: a field with shell syntax reaches the preview as text" {
  printf '%s\n' "printf '\$(touch $BATS_TEST_TMPDIR/pwned)\tx\t\$(touch $BATS_TEST_TMPDIR/pwned)\n'" > "$BATS_TEST_TMPDIR/extra"
  sed -i "s|^      printf 'i4|      source \"$BATS_TEST_TMPDIR/extra\"\n&|" "$BATS_TEST_TMPDIR/modules/rowsfix/source.sh"
  run --separate-stderr "$FZX" preview-item rowsfix:tab "\$(touch $BATS_TEST_TMPDIR/pwned)" < /dev/null
  [ "$status" -eq 0 ]
  [ ! -e "$BATS_TEST_TMPDIR/pwned" ]
  [[ "$output" == "[\$(touch $BATS_TEST_TMPDIR/pwned)]"* ]]
}

@test "preview-item: an item not in the list, or a mode without a preview, fails" {
  run --separate-stderr "$FZX" preview-item rowsfix:plain 999 < /dev/null
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [[ "$stderr" == *"no item 999"* ]]
  run --separate-stderr "$FZX" preview-item rowsfix:live a < /dev/null
  [ "$status" -ne 0 ]
  run --separate-stderr "$FZX" preview-item rowsfix:plain < /dev/null
  [ "$status" -eq 2 ]
}

@test "rows and preview-item: ps lists this shell by its pid and previews it" {
  run --separate-stderr "$FZX" rows ps:user < /dev/null
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "${lines[0]}" | plain)" == $'\t'*PID*PPID*COMMAND* ]]
  printf '%s\n' "${lines[@]}" | grep -q "^$$"$'\t'
  run --separate-stderr "$FZX" preview-item ps:user "$$" < /dev/null
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"pid $$ "* ]]
}

@test "rows and preview-item: systemd lists units by name and previews them (systemctl stubbed)" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/systemctl" << 'EOF'
#!/usr/bin/env bash
case "$*" in
  *--user*list-units*failed*) ;;
  *--user*list-units*) printf "u1.service loaded active running One\nu2.service loaded inactive dead Two\n" ;;
  *list-unit-files*) ;;
  *status*) printf "status of %s\n" "${@: -1}" ;;
esac
EOF
  chmod +x "$BATS_TEST_TMPDIR/bin/systemctl"
  # its header row is the sort's (FZX_SORTED_SHOW; setup_fzx leaves it out)
  export FZX_SORTED_SHOW=header
  PATH="$BATS_TEST_TMPDIR/bin:$PATH" run --separate-stderr "$FZX" rows systemd:user < /dev/null
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "${lines[0]}" | plain)" == $'\t'*UNIT*STATE*DESCRIPTION* ]]
  printf '%s\n' "${lines[@]}" | plain | grep -q $'^u1.service\t.*u1.service.*One'
  printf '%s\n' "${lines[@]}" | plain | grep -q $'^u2.service\t.*u2.service.*Two'
  PATH="$BATS_TEST_TMPDIR/bin:$PATH" run --separate-stderr "$FZX" preview-item systemd:user u2.service < /dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *"u2.service"* ]]
}

@test "rows: message rows (no word, or -) and error rows (FZX_ROWS_KIND_NTH) are left out; FZX_WORD_NTH=none refuses" {
  run --separate-stderr "$FZX" rows rowsfix:tab < /dev/null
  [ "$status" -eq 0 ]
  [[ "$output" != *"nothing more here"* && "$output" != *w-error* ]]
  [[ "$output" == *w-one* ]]
  printf 'FZX_WORD_NTH=none\n' >> "$BATS_TEST_TMPDIR/modules/rowsfix/config.sh"
  run --separate-stderr "$FZX" rows rowsfix:plain < /dev/null
  [ "$status" -eq 3 ] && [ -z "$output" ] || false
  [[ "$stderr" == *"rowsfix:plain lists nothing a shell would take as a word"* ]]
}

@test "rows: a source past FZX_ROWS_TIMEOUT is stopped with what it started, and no rows are given" {
  local s=$SECONDS most
  time_limit most 10 35
  ROWSFIX_SLEEP=37 FZX_ROWS_TIMEOUT=1 run --separate-stderr "$FZX" rows rowsfix:simple < /dev/null
  [ "$status" -eq 124 ] && [ -z "$output" ] || false
  [[ "$stderr" == *"rowsfix:simple took more than 1s (FZX_ROWS_TIMEOUT)"* ]]
  ((SECONDS - s < most))
  sleep 0.5
  ! pgrep -x -f 'sleep 37' > /dev/null
}

@test "rows: a module whose lists persist (cache:TTL) is served from the kept entry, and keeps one" {
  printf 'FZX_PERSIST=cache:1h\n' >> "$BATS_TEST_TMPDIR/modules/rowsfix/config.sh"
  export ROWSFIX_RUNS="$BATS_TEST_TMPDIR/runs"
  run "$FZX" rows rowsfix:simple < /dev/null
  [ "$status" -eq 0 ] && [ "${lines[0]}" = $'a\ta b' ] || false
  run "$FZX" rows rowsfix:simple < /dev/null
  [ "$status" -eq 0 ] && [ "${lines[0]}" = $'a\ta b' ] || false
  [ "$(wc -l < "$ROWSFIX_RUNS")" -eq 1 ]
  [ -n "$(find "$FZX_CACHE_DIR/rowsfix" -type f -name 'simple*')" ]
  [ -z "$(find "$FZX_CACHE_DIR/rowsfix" -type f -name '*.[0-9]*')" ]
  # stale: the source runs again
  find "$FZX_CACHE_DIR/rowsfix" -type f -exec touch -d '-2 hours' {} +
  run "$FZX" rows rowsfix:simple < /dev/null
  [ "$(wc -l < "$ROWSFIX_RUNS")" -eq 2 ]
}

@test "every module's preview and actions run on their own: core loaded by their guard, no missing function" {
  local f out bad=""
  for f in "$FZX_REPO"/modules/*/preview.sh "$FZX_REPO"/modules/*/actions.sh; do
    out="$(cd "$BATS_TEST_TMPDIR" && timeout 10 bash "$f" x 2>&1 < /dev/null)" || :
    # fzx's and the modules' own functions (NAME::...), not the tools a module drives (missing on CI)
    [[ "$out" =~ [a-z_]+::[a-z_:]*:\ command\ not\ found ]] && bad+="${f#"$FZX_REPO"/}: $(grep -m1 '::[a-z_:]*: command not found' <<< "$out")"$'\n'
  done
  [ -z "$bad" ] || { printf '%s' "$bad"; return 1; }
}

@test "rows, preview-item: a module with a second preview (files, git) prints no error" {
  mkdir -p "$BATS_TEST_TMPDIR/d" && echo hello > "$BATS_TEST_TMPDIR/d/f.txt"
  cd "$BATS_TEST_TMPDIR/d"
  git init -q .
  run --separate-stderr "$FZX" rows files < /dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *f.txt* && -z "$stderr" ]]
  run --separate-stderr "$FZX" rows git < /dev/null
  [[ "$output" == *f.txt* && -z "$stderr" ]]
}

@test "NO_COLOR: fzx preview and fzx keys are plain too, and keep their exit status" {
  printf '{"a": [1, 2]}\n' > "$BATS_TEST_TMPDIR/x.json"
  NO_COLOR=1 run "$FZX" preview "$BATS_TEST_TMPDIR/x.json"
  [ "$status" -eq 0 ]
  [[ "$output" == *'"a"'* && "$output" != *$'\e['* ]]
  NO_COLOR=1 run "$FZX" keys m:ps
  [[ "$output" == *"every fzx screen"* || "$output" == *free* ]]
  [[ "$output" != *$'\e['* ]]
  run "$FZX" keys m:ps
  [[ "$output" == *$'\e['* ]]
}

@test "rows, preview-item: a file whose name ends in a blank keeps it" {
  mkdir "$BATS_TEST_TMPDIR/d"
  cd "$BATS_TEST_TMPDIR/d"
  export NO_COLOR=1
  command -v fd > /dev/null || command -v fdfind > /dev/null || skip "fd not installed"
  echo inside > 'trail '
  run --separate-stderr "$FZX" rows files < /dev/null
  [ "${lines[0]}" = "$PWD/trail "$'\ttrail' ]
  run --separate-stderr "$FZX" preview-item files "$PWD/trail " < /dev/null
  [ "$status" -eq 0 ]
  [[ "$output" == *inside* ]]
  run "$FZX" preview-item files "$PWD/trail" < /dev/null
  [ "$status" -ne 0 ]
}

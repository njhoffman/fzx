#!/usr/bin/env bats
# search scopes: scope rows, the columns the query matches (change-nth), the key and the component line

load test_helper

setup() {
  setup_fzx
  stub_fzf
  mkdir -p "$FZX_CONFIG_DIR/modules/counter"
  cat > "$FZX_CONFIG_DIR/modules/counter/components.tsv" << 'EOF2'
mode    one    -      one                     default
mode    two    -      two                     -
scope   all    -      one: every column       -
scope   name   -      one: the name           default,nth=2
scope   ends   alt-v  one: the first and last  nth=1+-1
scope   other  -      two: something else     nth=3..
EOF2
}

kept() {
  "$FZX" --keep -m counter "$@"
  SID="$(basename "$(session_dirs)")"
  DIR="$FZX_RUNTIME_DIR/sessions/$SID"
}

cb() { FZX_SESSION="$SID" run "$FZX" _cb "$@"; }

@test "launch: the default scope's --nth, over the module's own, the key and the rows' keys" {
  run "$FZX" -m counter
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --nth=2 "* ]]
  [ "$(fzf_bind alt-q)" = "alt-q:transform:$FZX _cb scope next" ]
  [ "$(fzf_bind alt-v)" = "alt-v:transform:$FZX _cb scope ends" ]
}

@test "the key cycles the mode's scopes, kept in the session" {
  kept
  cb scope next
  [[ "$output" == "change-nth(1,-1)+change-footer("*ends*")" ]]
  [ "$(< "$DIR/state/scope")" = ends ]
  cb scope next
  [[ "$output" == "change-nth(..)+change-footer("*all*")" ]]
  cb scope prev
  cb scope name
  [[ "$output" == "change-nth(2)+"* ]]
  cb scope nope
  [ "$status" -eq 2 ]
  # the header position redraws the header
  FZX_SESSION="$SID" FZX_HEADER_POSITION=header run "$FZX" _cb scope next
  [[ "$output" == "change-nth(1,-1)+"* ]]
}

@test "a mode with one scope of its own: the key does nothing, a switch sets its columns" {
  kept
  cb scope ends
  cb mode two
  [[ "$output" == *"+change-nth(3..)"*"+reload("* ]]
  cb scope next
  [ "$output" = ignore ]
  cb scope ends
  [ "$output" = ignore ]
  # back: the scope that was chosen
  cb mode one
  [[ "$output" == *"+change-nth(1,-1)"* ]]
  # a toggle or sort leaves them alone; a restart launches with them
  "$FZX" --resume "$SID" > /dev/null 2>&1 || FZX_SESSION="$SID" "$FZX" _cb nav resume > /dev/null
  [ "$(< "$DIR/state/scope")" = ends ]
}

@test "no scopes: no key, no --nth" {
  rm "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  run "$FZX" -m counter
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " != *" --nth"* ]]
  run fzf_bind alt-q
  [ "$status" -ne 0 ]
}

@test "the scope is not part of the cache key" {
  kept
  cb load
  cb scope ends
  cb load
  [ "$(ls "$DIR/data")" = one ]
  [ "$(< "$COUNTER_FILE")" = 1 ]
}

@test "modules: history's command, git log's parts (unsplit rows have none), ps's command" {
  run "$FZX" -m history --dry-run
  [[ "$output" == *"--nth=3 "*"--nth=3 "* ]]
  FZX_FREEZE_LEFT=1 run "$FZX" -m git:log --dry-run
  [[ "$output" == *"_cb scope next"* ]]
  FZX_FREEZE_LEFT=0 run "$FZX" -m git:log --dry-run
  [[ "$output" != *"_cb scope next"* ]]
  run "$FZX" -m ps --dry-run
  [[ "$output" == *"_cb scope next"* ]]
}

@test "freeze: a row splits at the source's no-break space, in an awk of bytes or characters" {
  load_libs log session config callback
  local a
  fzx::meta_get() { printf -v "$2" 2; }
  FZX_FREEZE_COL=nbsp FZX_MODE=x
  declare -gA FZX_FREEZE_COLS=()
  for a in mawk gawk; do
    command -v "$a" > /dev/null || continue
    eval "awk() { command $a \"\$@\"; }"
    [ "$(printf 'id\t\e[34mJos\xc3\xa9 B\e[0m\xc2\xa0\e[1msubject  x\n' | fzx::freeze_rows)" = $'id\t\e[34mJos\xc3\xa9 B\e[0m\t\e[1msubject  x' ]
    [ "$(printf 'id\tno mark\n' | fzx::freeze_rows)" = $'id\tno mark\t' ]
  done
}

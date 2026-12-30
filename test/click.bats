#!/usr/bin/env bats
# a click on a column of the header row sorts by it: the click-header bind, `fzx _cb sort click`

load test_helper

setup() {
  setup_fzx
  stub_fzf
  mkdir -p "$FZX_CONFIG_DIR/modules/counter"
  cat > "$FZX_CONFIG_DIR/modules/counter/components.tsv" << 'EOF2'
sort    name    -  by name    default
sort    recent  -  newest     column=AGE+WHEN
sort    size    -  by size    -
EOF2
  "$FZX" --keep -m counter
  SID="$(basename "$(session_dirs)")"
  DIR="$FZX_RUNTIME_DIR/sessions/$SID"
}

# the header row the view has loaded
header() { printf "$1" > "$DIR/data/one@name"; }

# click <column> <with-nth> <word>
click() {
  FZX_SESSION="$SID" FZF_CLICK_HEADER_COLUMN="$1" FZF_WITH_NTH="$2" FZF_CLICK_HEADER_WORD="$3" run "$FZX" _cb sort click
}
sort_now() { cat "$DIR/state/sort"; }

@test "bound where there are sorts to pick from" {
  [ "$(fzf_bind click-header)" = "click-header:transform:$FZX _cb sort click" ]
  "$FZX" -m capture --dry-run | { ! grep -q click-header; }
}

@test "the word at the click, whatever field fzf names, with colors and the arrow" {
  header 'id\t\033[1mNAME\033[0m↑  AGE SIZE\nrow\n'
  local row='NAME↑  AGE SIZE'
  click 9 2 "$row"
  [[ "$output" == *"+reload($FZX _cb load)" ]]
  [ "$(sort_now)" = recent ]
  mv "$DIR/data/one@name" "$DIR/data/one@recent"
  click 12 2 "$row"
  [ "$(sort_now)" = size ]
  mv "$DIR/data/one@recent" "$DIR/data/one@size"
  # the arrow is the column's too; the one it is sorted by already does nothing
  click 5 2 "$row"
  [ "$(sort_now)" = name ]
  mv "$DIR/data/one@size" "$DIR/data/one@name"
  click 1 2 "$row"
  [ -z "$output" ] && [ "$(sort_now)" = name ] || false
}

@test "between columns, on another header line, past the end, no word: nothing" {
  header 'id\tNAME  AGE SIZE X\n'
  click 5 2 'NAME  AGE SIZE X'
  [ -z "$output" ]
  click 7 2 'my own AGE'
  [ -z "$output" ]
  click 40 2 'NAME  AGE SIZE X'
  [ -z "$output" ]
  click 7 2 ''
  [ -z "$output" ]
  click 16 2 'NAME  AGE SIZE X'
  [ -z "$output" ] && [ "$(sort_now)" = name ] || false
}

@test "fields: split rows, ranges, whitespace fields, an item ending with NUL" {
  # NAME, then the split-off rest, shown as fields 2 and the last
  header 'id\tNAME\thidden\tAGE SIZE\n'
  click 6 2,-1 'AGE SIZE'
  [ "$(sort_now)" = recent ]
  printf name > "$DIR/state/sort"
  header 'id\tNAME\tAGE\n'
  click 6 2.. AGE
  [ "$(sort_now)" = recent ]
  printf name > "$DIR/state/sort"
  header 'NAME  AGE SIZE\n'
  click 11 '' SIZE
  [ "$(sort_now)" = size ]
  printf name > "$DIR/state/sort"
  printf 1 > "$DIR/meta/read0"
  header 'id\tNAME\tAGE\0id\trow\nrow\0'
  click 6 2.. AGE
  [ "$(sort_now)" = recent ]
}

@test "a source that is not cached leaves its first row" {
  printf none > "$DIR/meta/persist"
  FZX_SESSION="$SID" "$FZX" _cb load > "$BATS_TEST_TMPDIR/rows"
  local i
  for ((i = 0; i < 50; i++)); do [[ -s "$DIR/state/header_row" ]] && break; sleep 0.1; done
  [ "$(cat "$DIR/state/header_row")" = "$(head -1 "$BATS_TEST_TMPDIR/rows")" ]
  printf 'id\tNAME  AGE\n' > "$DIR/state/header_row"
  click 7 2 'NAME  AGE'
  [ "$(sort_now)" = recent ]
}

# clicked <column> <word>: a click on the footer
clicked() {
  FZX_SESSION="$SID" FZF_CLICK_FOOTER_LINE=1 FZF_CLICK_FOOTER_COLUMN="$1" FZF_CLICK_FOOTER_WORD="$2" run "$FZX" _cb click
}

@test "footer: a click on a mode, a toggle or the sort; nothing elsewhere; of one name, the one there" {
  [ "$(fzf_bind click-footer)" = "click-footer:transform:$FZX _cb click" ]
  cat > "$FZX_CONFIG_DIR/modules/counter/components.tsv" << 'EOF2'
mode    one     -  the first   default
mode    name    -  the second  -
toggle  hidden  -  dotfiles    -
sort    name    -  by name     default
sort    size    -  by size     -
EOF2
  "$FZX" --keep -m counter
  SID="$(command ls "$FZX_RUNTIME_DIR/sessions" | grep -v "$SID")"
  DIR="$FZX_RUNTIME_DIR/sessions/$SID"
  # one  name  |  hidden  |  ↓ name
  clicked 17 hidden
  [ "$(cat "$DIR/state/toggles")" = hidden ]
  clicked 29 name
  [ "$(sort_now)" = size ]
  [ "$(cat "$DIR/state/mode")" = one ]
  clicked 7 name
  [ "$(cat "$DIR/state/mode")" = name ]
  clicked 1 bogus
  [ "$output" = ignore ]
  FZX_SESSION="$SID" run "$FZX" _cb click
  [ "$output" = ignore ]
}

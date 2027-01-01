#!/usr/bin/env bats
# the trash module: rows, the preview and the actions, with a stub trash-list over a trash made for the test

load test_helper

TR="$(readlink -f "$BATS_TEST_DIRNAME/../modules/trash")"

setup() {
  setup_fzx
  command -v jq > /dev/null || skip "jq not installed"
  export NO_COLOR=1 CALLS="$BATS_TEST_TMPDIR/calls" T="$BATS_TEST_TMPDIR"
  export HOME="$T/home"
  mkdir -p "$T/bin" "$HOME/proj" "$T/Trash/files/dir" "$T/Trash/info" "$T/usb/files" "$T/usb/info"
  : > "$CALLS"
  echo "the note" > "$T/Trash/files/note.txt"
  echo x > "$T/Trash/files/dir/inside"
  echo y > "$T/usb/files/film"
  touch "$T/Trash/info/note.txt.trashinfo" "$T/Trash/info/dir.trashinfo" "$T/usb/info/film.trashinfo"
  NOTE="$T/Trash/info/note.txt.trashinfo" DIR="$T/Trash/info/dir.trashinfo" FILM="$T/usb/info/film.trashinfo"
  export NOTE DIR FILM
  ago() { date -d "@$((EPOCHSECONDS - $1))" +%FT%T; }
  jq -n --arg t "$T" --arg h "$HOME" --arg a "$(ago 7300)" --arg b "$(ago 90000)" --arg c "$(ago 260000)" '{
    volumes: [{name: "home", kind: "home"}, {name: "stick", kind: "usb"}],
    items: [
      {volume: "home", path: ($h + "/proj/note.txt"), deleted: $a, size: 9, type: "file", info: ($t + "/Trash/info/note.txt.trashinfo"), file: ($t + "/Trash/files/note.txt")},
      {volume: "stick", path: "/media/stick/film", deleted: $c, size: 3221225472, type: "file", info: ($t + "/usb/info/film.trashinfo"), file: ($t + "/usb/files/film")},
      {volume: "home", path: ($h + "/a dir"), deleted: $b, size: 204800, type: "dir", info: ($t + "/Trash/info/dir.trashinfo"), file: ($t + "/Trash/files/dir")}]}' > "$T/list.json"
  printf '#!/bin/sh\n# --json\ncat "$T/list.json"\n' > "$T/bin/trash-list"
  printf '#!/bin/sh\necho "restore $*" >> "$CALLS"\n' > "$T/bin/trash-restore"
  printf '#!/bin/sh\necho empty >> "$CALLS"\n' > "$T/bin/trash-empty"
  chmod +x "$T"/bin/*
  export PATH="$T/bin:$PATH"
}

ids() { cut -f1 <<< "$output"; }
act() { "$TR/actions.sh" "$@"; }

@test "rows: deleted last first, size, where from, another volume named; sorts; only this directory's" {
  run "$TR/source.sh"
  [ "$status" -eq 0 ]
  [ "$(ids)" = "$NOTE"$'\n'"$DIR"$'\n'"$FILM" ]
  [[ "${lines[0]}" == *"  2h     9B   ~/proj/note.txt"* ]]
  [[ "${lines[1]}" == *"  1d   200K / ~/a dir"* ]]
  [[ "${lines[2]}" == *"  3d   3.0G   /media/stick/film  on stick"* ]]
  FZX_SORT=size run "$TR/source.sh"
  [ "$(ids | head -1)" = "$FILM" ]
  FZX_SORT=path run "$TR/source.sh"
  [ "$(ids | tail -1)" = "$NOTE" ]
  cd "$HOME/proj"
  FZX_TOGGLES=here run "$TR/source.sh"
  [ "$(ids)" = "$NOTE" ]
  cd "$T/bin"
  FZX_TOGGLES=here run "$TR/source.sh"
  [[ "$output" == $'\t'*"nothing deleted under this directory"* ]]
}

@test "a trash-list without --json, trash-cli's: not in the menu, and it says why" {
  printf '#!/bin/sh\necho plain\n' > "$T/bin/trash-list"
  # its last line, the run-on-its-own guard, is false when sourced
  source "$TR/manifest.sh" || :
  run trash::applicable
  [ "$status" -ne 0 ]
  run "$TR/source.sh"
  [ "$status" -ne 0 ]
  [[ "$output" == *"needs jq and a trash-list with --json"* ]]
}

@test "preview: where from, whether something is there again, and the contents; the summary" {
  run "$TR/preview.sh" "$NOTE"
  [[ "$output" == "note.txt  "*"from"*"/home/proj/"*"size"*"9"*"the note"* ]]
  [[ "$output" != *"there again"* ]]
  touch "$HOME/proj/note.txt"
  run "$TR/preview.sh" "$NOTE"
  [[ "$output" == *"something is there again"* ]]
  run "$TR/preview.sh" "$DIR"
  [[ "$output" == *"inside"* ]]
  load_libs log
  # its last line, the run-on-its-own guard, is false when sourced
  source "$TR/manifest.sh" || :
  [[ "$(trash::summary trash)" == "3 items, 3.1G" ]]
}

@test "restore, into this directory, empty" {
  act restore "$NOTE" "$DIR"
  [ "$(cat "$CALLS")" = "restore --id $NOTE $DIR" ]
  cd "$T/bin"
  act restore-here "$NOTE"
  act empty
  [ "$(tail -2 "$CALLS")" = "restore --to $T/bin --id $NOTE"$'\n'"empty" ]
}

@test "delete: the item and its record, and nothing trash-list does not have or puts elsewhere" {
  act delete "$DIR"
  [ ! -e "$T/Trash/files/dir" ]
  [ ! -e "$DIR" ]
  [ -e "$T/Trash/files/note.txt" ]
  run act delete "$T/Trash/info/gone.trashinfo"
  [ "$status" -ne 0 ]
  [[ "$output" == *"not in the trash"* ]]
  # a list that names a file outside the trash is not believed
  jq --arg f "$HOME/proj" '.items[0].file = $f' "$T/list.json" > "$T/l" && mv "$T/l" "$T/list.json"
  run act delete "$NOTE"
  [ "$status" -ne 0 ]
  [ -d "$HOME/proj" ]
  [ -e "$NOTE" ]
}

@test "copy: the paths of the items still there; with none the clipboard is left alone" {
  echo before > "$T/clipboard"
  run act copy "$T/gone.trashinfo"
  [ "$status" -eq 1 ]
  [[ "$output" == *"nothing to copy"* ]]
  [ "$(< "$T/clipboard")" = before ]
  run act copy "$NOTE" "$T/gone.trashinfo"
  [ "$status" -eq 1 ]
  [ "$(< "$T/clipboard")" = "$HOME/proj/note.txt" ]
}

@test "preview: from what the session's list read, no volume read again; a row from elsewhere is looked up" {
  export FZX_SESSION_DIR="$T/session"
  mkdir -p "$FZX_SESSION_DIR/data"
  "$TR/source.sh" > /dev/null
  [ "$(stat -c %a "$FZX_SESSION_DIR/data/store-trash")" = 600 ]
  printf '#!/bin/sh\n# --json\necho read >> "$CALLS"\ncat "$T/list.json"\n' > "$T/bin/trash-list"
  run "$TR/preview.sh" "$NOTE"
  [[ "$output" == *"the note"* ]]
  [ ! -s "$CALLS" ]
  jq '.items |= map(select(.volume == "home"))' "$T/list.json" > "$FZX_SESSION_DIR/data/store-trash"
  run "$TR/preview.sh" "$FILM"
  [[ "$output" == *film* ]]
  [ "$(cat "$CALLS")" = read ]
}

@test "a list that fails keeps nothing for the previews, and its exit status" {
  export FZX_SESSION_DIR="$T/session"
  mkdir -p "$FZX_SESSION_DIR/data"
  printf '#!/bin/sh\n# --json\necho "{}"\nexit 3\n' > "$T/bin/trash-list"
  load_libs
  source "$TR/source.sh" || :
  run fzx::store_keep trash trash::json
  [ "$status" -eq 3 ]
  [ -z "$(ls -A "$FZX_SESSION_DIR/data")" ]
}

@test "rows: a control character in a name is a blank" {
  jq '.items[0].path += "\u001b[31m\u0001x"' "$T/list.json" > "$T/l"
  mv -f "$T/l" "$T/list.json"
  run "$TR/source.sh"
  [[ "$output" != *$'\e'* && "$output" != *$'\x01'* && "$output" == *"note.txt [31m x"* ]]
}

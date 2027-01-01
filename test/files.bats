#!/usr/bin/env bats
# the files module's listing (order, toggles, excludes, symbolic links), grep through ripgrep or grep, and
# the preview's header

load test_helper

FILES="$(readlink -f "$BATS_TEST_DIRNAME/../modules/files")"

setup() {
  setup_fzx
  command -v fd > /dev/null || command -v fdfind > /dev/null || skip "fd not installed"
  export FZX_PRETTY=0
  B="$BATS_TEST_TMPDIR/.base"
  mkdir -p "$B/a" "$B/a-b" "$B/.hid" "$B/.ruff_cache" "$B/ign" "$BATS_TEST_TMPDIR/elsewhere/deep"
  git init -q "$B"
  printf 'ign/\n' > "$B/.gitignore"
  for f in a/x a-b/y .hid/z .ruff_cache/c ign/i top .dot; do printf 'needle %s\n' "$f" > "$B/$f"; done
  printf 'needle far\n' > "$BATS_TEST_TMPDIR/elsewhere/deep/far"
  ln -s "$BATS_TEST_TMPDIR/elsewhere" "$B/linkdir"
  ln -s "$B/top" "$B/linkfile"
  ln -s "$B/gone" "$B/broken"
  touch -d '2026-01-01' "$B/a/x"
  touch -d '2026-06-01' "$B/top"
}

# the listed paths relative to the base
rel() { (FZX_MODE="$1" "$FILES/source.sh" "$B") | cut -f1 | sed "s:^$B/::"; }

@test "files: sorted by path component by component; hidden on at start; caches and ignored files left out" {
  run rel files
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '%s\n' .dot .gitignore .hid/z a/x a-b/y linkfile top)" ]
}

@test "toggles: hidden off drops dotfiles, ignored on adds what .gitignore excludes" {
  FZX_TOGGLES="" run rel files
  [ "$output" = "$(printf '%s\n' a/x a-b/y linkfile top)" ]
  FZX_TOGGLES="hidden ignored" run rel files
  [[ "$output" == *ign/i* && "$output" != *.ruff_cache* ]]
}

@test "symbolic links: listed by target kind, broken ones dropped, entered only with follow" {
  run rel dirs
  [ "$output" = "$(printf '%s\n' .hid a a-b linkdir)" ]
  FZX_TOGGLES="hidden follow" run rel dirs
  [[ "$output" == *linkdir/deep* ]]
  FZX_TOGGLES="hidden follow" run rel files
  [[ "$output" == *linkdir/deep/far* && "$output" != *broken* ]]
}

@test "recent sort: newest modification first" {
  touch -d '2026-12-01' "$B/a-b/y"
  FZX_SORT=recent FZX_TOGGLES="" run rel files
  [ "${lines[0]}" = a-b/y ]
  [ "${lines[$((${#lines[@]} - 1))]}" = a/x ]
}

@test "grep: ripgrep, else grep, with the same toggles; a dot-named base works without ripgrep" {
  command -v rg > /dev/null || skip "rg not installed"
  local want
  want="$(printf '%s\n' .dot .gitignore .hid/z a-b/y a/x top)"
  run bash -c "FZX_MODE=grep FZF_QUERY=needle '$FILES/source.sh' '$B' | cut -f1 | sed 's:^$B/::' | sort"
  [ "$output" = "$(sort <<< "${want/.gitignore$'\n'/}")" ]
  # no rg on PATH: grep -E; it has no ignore files, so ign/ is searched too. A directory holding rg is
  # replaced by links to everything else in it (rg shares /usr/bin with bash on Debian)
  local norg="" d m n=0
  while read -r d; do
    if [[ -x "$d/rg" ]]; then
      m="$BATS_TEST_TMPDIR/norg/$((n++))"
      mkdir -p "$m"
      find "$d" -maxdepth 1 -mindepth 1 ! -name rg -exec ln -s -t "$m" {} + 2> /dev/null
      d="$m"
    fi
    norg+="$d:"
  done < <(tr : '\n' <<< "$PATH")
  run env PATH="${norg%:}" FZX_TOGGLES="" FZX_MODE=grep FZF_QUERY=NEEDLE bash -c "'$FILES/source.sh' '$B' | cut -f1,2"
  [ "$output" = $'\t' ]  # the note row: no id, no line
  run env PATH="${norg%:}" FZX_TOGGLES="" FZX_MODE=grep FZF_QUERY=needle bash -c "'$FILES/source.sh' '$B' | cut -f1 | sed 's:^$B/::' | sort"
  [ "$output" = "$(printf '%s\n' a-b/y a/x ign/i top)" ]
}

@test "preview: a header with the path under ~ and the size, a directory's entry count, a link's target" {
  run bash -c "HOME='$BATS_TEST_TMPDIR' '$FILES/preview.sh' '$B/top' 2> /dev/null | sed 's/\x1b\[[0-9;:]*m//g'"
  [ "${lines[0]}" = '~/.base/top  11B' ]
  run bash -c "HOME='$BATS_TEST_TMPDIR' '$FILES/preview.sh' '$B/a' 2> /dev/null | sed 's/\x1b\[[0-9;:]*m//g' | head -1"
  [ "$output" = '~/.base/a  1 entry' ]
  run bash -c "HOME='$BATS_TEST_TMPDIR' '$FILES/preview.sh' '$B/linkfile' 2> /dev/null | sed 's/\x1b\[[0-9;:]*m//g' | head -1"
  [ "$output" = "~/.base/linkfile  11B  -> $B/top" ]
}

@test "preview: images go through chafa in the configured format" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/usr/bin/env bash\nprintf "chafa %%s\\n" "$*"\n' > "$BATS_TEST_TMPDIR/bin/chafa"
  chmod +x "$BATS_TEST_TMPDIR/bin/chafa"
  printf 'x' > "$B/pic.PNG"
  run env PATH="$BATS_TEST_TMPDIR/bin:$PATH" FZF_PREVIEW_COLUMNS=40 FZF_PREVIEW_LINES=20 FZX_FILES_IMAGE_FORMAT=sixels \
    "$FILES/preview.sh" "$B/pic.PNG"
  [ "${lines[1]}" = "chafa --format=sixels --size=40x19 --animate=off -- $B/pic.PNG" ]
}

@test "under fzx: toggle keys and the sort are bound" {
  stub_fzf
  run "$FZX" -m files "$B"
  [ "$status" -eq 0 ]
  [[ "$(fzf_bind alt-h)" == *'_cb toggle hidden'* ]]
  [[ "$(fzf_bind alt-i)" == *'_cb toggle ignored'* ]]
  [[ "$(fzf_bind alt-l)" == *'_cb toggle follow'* ]]
}

@test "grep: the multiline toggle matches across lines, each line its own row; without it no rows" {
  command -v rg > /dev/null || skip "ripgrep not installed"
  printf 'one\nfoo bar\nbaz qux\nend\n' > "$B/multi"
  run env FZX_TOGGLES="hidden multiline" FZX_MODE=grep FZF_QUERY='bar\nbaz' "$FILES/source.sh" "$B"
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output" | sed "s:^$B/::" | tr '\t' ':')" = "multi:2
multi:3" ]
  # without it ripgrep refuses \n in the term, as it refuses any half-typed regex: no rows
  run --separate-stderr env FZX_TOGGLES="hidden" FZX_MODE=grep FZF_QUERY='bar\nbaz' "$FILES/source.sh" "$B"
  [[ "$output" == $'\t\t'*"no line matches bar"* ]]
}

@test "locate: plocate's paths under the directory, every word; hidden, excluded and gone ones left out; everywhere" {
  mkdir -p "$BATS_TEST_TMPDIR/stub"
  # plocate: its words logged, the database a fixed list (the gone path is in it but not on disk)
  cat > "$BATS_TEST_TMPDIR/stub/plocate" << STUB
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$BATS_TEST_TMPDIR/plocate.calls"
printf '%s\n' "$B/a/x" "$B/.hid/z" "$B/.ruff_cache/c" "$B/gone" "$B/top" "$BATS_TEST_TMPDIR/elsewhere/deep/far" "$B-sibling/x"
STUB
  chmod +x "$BATS_TEST_TMPDIR/stub/plocate"
  export PATH="$BATS_TEST_TMPDIR/stub:$PATH"
  run env FZX_TOGGLES="" FZX_MODE=locate FZF_QUERY="x  far" "$FILES/source.sh" "$B"
  [ "$status" -eq 0 ]
  [ "$(cut -f1 <<< "$output" | sed "s:^$B/::" | tr '\n' ' ')" = "a/x top " ]
  # every word, then the base, case-insensitive
  [ "$(< "$BATS_TEST_TMPDIR/plocate.calls")" = "-i -- x far $B/" ]
  run env FZX_TOGGLES="hidden" FZX_MODE=locate FZF_QUERY=x "$FILES/source.sh" "$B"
  [ "$(cut -f1 <<< "$output" | sed "s:^$B/::" | tr '\n' ' ')" = ".hid/z a/x top " ]
  # everywhere: outside the base too (a home path shown under ~ when it is one)
  run env FZX_TOGGLES="everywhere" FZX_MODE=locate FZF_QUERY=x "$FILES/source.sh" "$B"
  [[ "$(cut -f1 <<< "$output" | tr '\n' ' ')" == *"$BATS_TEST_TMPDIR/elsewhere/deep/far "* ]]
  [[ "$(tail -1 "$BATS_TEST_TMPDIR/plocate.calls")" == "-i -- x" ]]
  # no query: nothing asked, a note row says to type
  local calls
  calls="$(wc -l < "$BATS_TEST_TMPDIR/plocate.calls")"
  run env NO_COLOR=1 FZX_MODE=locate FZF_QUERY="" "$FILES/source.sh" "$B"
  [ "$output" = $'\ttype a name: the locate database is searched as you type' ]
  [ "$(wc -l < "$BATS_TEST_TMPDIR/plocate.calls")" -eq "$calls" ]
  FZX_FILES_LOCATE_LIMIT=1 run env FZX_TOGGLES="" FZX_MODE=locate FZF_QUERY=x "$FILES/source.sh" "$B"
  [ "${#lines[@]}" -eq 1 ]
}

@test "locate: listed only with plocate or locate; typing asks the database; the header says how old it is" {
  mkdir -p "$BATS_TEST_TMPDIR/stub"
  printf '#!/bin/sh\n' > "$BATS_TEST_TMPDIR/stub/plocate"
  chmod +x "$BATS_TEST_TMPDIR/stub/plocate"
  touch -d '-3 hours' "$BATS_TEST_TMPDIR/db"
  PATH="$BATS_TEST_TMPDIR/stub:$PATH" FZX_FILES_LOCATE_DB="$BATS_TEST_TMPDIR/db" run "$FZX" -m files:locate --dry-run "$B"
  [[ "$output" == *"--disabled"* && "$output" == *"change:reload:sleep 0.1; "*"_cb source"* ]]
  [[ "$output" == *"locate (database 3h old: updatedb refreshes it)"* ]]
  # the menu: listed where locate is; the summary is the database's age
  load_libs log config menu
  PATH="$BATS_TEST_TMPDIR/stub:$PATH" fzx::menu_entries files "$FILES"
  PATH="$BATS_TEST_TMPDIR/stub:$PATH" files::applicable files:locate
  [ "$(PATH="$BATS_TEST_TMPDIR/stub:$PATH" FZX_FILES_LOCATE_DB="$BATS_TEST_TMPDIR/db" files::summary files:locate)" = "database 3h old" ]
  # a PATH with cat alone (/bin is /usr/bin on merged systems)
  mkdir -p "$BATS_TEST_TMPDIR/onlycat"
  ln -s "$(command -v cat)" "$BATS_TEST_TMPDIR/onlycat/cat"
  run env PATH="$BATS_TEST_TMPDIR/onlycat" "$BASH" "$FILES/components.tsv"
  [[ "$output" == *"mode  grep"* && "$output" != *locate* && "$output" != *everywhere* ]]
}

@test "grep: ctrl-t filters the matches with fzf, the term frozen for reloads; again greps the term" {
  load_libs log session
  fzx::session_create files "$FILES" "$B"
  fzx::state_set mode grep
  # the options: the key in grep mode only, and a filter left from an earlier visit dropped
  fzx::state_set files_grep_filter 1
  run "$FZX" -m files:grep --dry-run "$B"
  [[ "$output" == *"ctrl-t:transform:"*"_cb transform filter"* ]]
  run "$FZX" -m files --dry-run "$B"
  [[ "$output" != *"_cb transform filter"* ]]
  fzx::state_set files_grep_filter ""
  FZF_QUERY="needle" run "$FZX" _cb transform filter
  [ "$output" = "unbind(change)+enable-search+change-query()+change-header[~${B#"$HOME"}  grep: needle  (ctrl-t greps again)]" ] ||
    [ "$output" = "unbind(change)+enable-search+change-query()+change-header[$B  grep: needle  (ctrl-t greps again)]" ]
  [ "$(cat "$FZX_SESSION_DIR/state/files_grep_term")" = needle ]
  # alt-a's rg flags lead the header, so a long path cannot push them off the edge
  if command -v rg > /dev/null; then
    fzx::state_set files_flags_rg '-uu'
    fzx::state_set files_grep_filter ""
    FZF_QUERY="needle" run "$FZX" _cb transform filter
    [[ "$output" == *"change-header[rg: -uu  "*"  grep: needle  (ctrl-t greps again)]" ]]
    fzx::state_set files_flags_rg ''
    fzx::state_set files_grep_filter 1
  fi
  # filtering: the source greps the frozen term, whatever fzf's query
  run bash -c "source '$FZX_REPO/lib/core.sh'; fzx::require log session; source '$FILES/source.sh'; FZX_MODE=grep FZF_QUERY=x files::source '$B' | cut -f1 | sed 's:^$B/::' | LC_ALL=C sort"
  [ "${lines[0]}" = .dot ] && [[ "$output" == *top* ]] || false
  FZF_QUERY="top" run "$FZX" _cb transform filter
  [[ "$output" == "rebind(change)+disable-search+change-query(needle)+change-header("*")+"*"reload("*"_cb source)" ]]
  [ -z "$(cat "$FZX_SESSION_DIR/state/files_grep_filter")" ]
  # grepping again: fzf's query is the term
  run bash -c "source '$FZX_REPO/lib/core.sh'; fzx::require log session; source '$FILES/source.sh'; FZX_MODE=grep FZF_QUERY=nomatch files::source '$B'"
  [[ "$output" == $'\t\t'*"no line matches nomatch"* ]]
  # the header position: the text goes to meta/header, which the header callback draws under the components
  mkdir -p "$FZX_CONFIG_DIR"
  echo 'FZX_HEADER_POSITION=header' > "$FZX_CONFIG_DIR/config.sh"
  FZF_QUERY="needle" run "$FZX" _cb transform filter
  [[ "$output" == "unbind(change)+enable-search+change-query()+transform-header("*"_cb header)" ]]
  [[ "$(cat "$FZX_SESSION_DIR/meta/header")" == *"  grep: needle  (ctrl-t greps again)" ]]
  run "$FZX" _cb header
  [[ "$output" == *"grep: needle  (ctrl-t greps again)" ]]
  run "$FZX" _cb transform filter
  [[ "$(cat "$FZX_SESSION_DIR/meta/header")" != *"grep: needle"* ]]
  rm "$FZX_CONFIG_DIR/config.sh"
  # other modes: nothing
  fzx::state_set mode files
  run "$FZX" _cb transform filter
  [ -z "$output" ]
}

# trash_stub <name> <body>: a trash tool on a PATH of its own (with bash and the tools the scripts use),
# recording its args in $BATS_TEST_TMPDIR/calls
trash_path() {
  local d="$BATS_TEST_TMPDIR/tbin" t
  mkdir -p "$d"
  for t in bash dirname readlink cat; do ln -sf "$(command -v "$t")" "$d/$t"; done
  printf '%s' "$d"
}
trash_stub() {
  local d
  d="$(trash_path)"
  printf '#!%s\nprintf "%%s\\n" "${0##*/} $*" >> "%s/calls"\n' "$(command -v bash)" "$BATS_TEST_TMPDIR" > "$d/$1"
  chmod +x "$d/$1"
}

@test "trash: trash-put first, else gio trash; each path once; / and ~ refused" {
  trash_stub trash-put
  trash_stub gio
  local p
  p="$(trash_path)"
  run env PATH="$p" "$FILES/actions.sh" trash "$B/top" "$B/a" "$B/top"
  [ "$status" -eq 0 ]
  rm "$p/trash-put"
  FZX_MODE=grep run env PATH="$p" "$FILES/actions.sh" trash "$B/top"
  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "$(printf '%s\n' "trash-put -- $B/top $B/a" "gio trash -- $B/top")" ]
  run --separate-stderr env PATH="$p" "$FILES/actions.sh" trash "$B/top" "$HOME/"
  [ "$status" -eq 2 ]
  [ "$stderr" = "files: trash: refusing $HOME/" ]
  run env PATH="$p" "$FILES/actions.sh" trash /
  [ "$status" -eq 2 ]
  [ "$(wc -l < "$BATS_TEST_TMPDIR/calls")" -eq 2 ]
  rm "$p/gio"
  run --separate-stderr env PATH="$p" "$FILES/actions.sh" trash "$B/top"
  [ "$status" -eq 1 ]
  [ "$stderr" = "files: trash: neither trash-put nor gio is installed" ]
}

@test "trash: offered only with trash-put or gio; alt-x confirms, then reloads; grep passes every match's file" {
  local p
  p="$(trash_path)"
  run env PATH="$p" "$FILES/components.tsv"
  [ "$status" -eq 0 ]
  [[ "$output" != *trash* && "$output" == *"action  edit"* ]]
  trash_stub gio
  run env PATH="$p" "$FILES/components.tsv"
  [[ "${lines[-1]}" == $'action\ttrash\talt-x\t'*$'\tconfirm,reload' ]]
  command -v trash-put > /dev/null || command -v gio > /dev/null || skip "no trash tool installed"
  stub_fzf
  run "$FZX" -m files "$B"
  [[ "$(fzf_bind alt-x)" == "alt-x:execute($FZX _cb action trash {+s1})+transform("*")+change-prompt("*")+reload($FZX _cb source)" ]]
  command -v rg > /dev/null || skip "rg not installed"
  run "$FZX" -m files:grep "$B"
  [[ "$(fzf_bind alt-x)" == "alt-x:execute($FZX _cb action trash {+s1})+"* ]]
}

# a replace session over $B for the term (its arguments as alt-s makes them)
replace_session() {
  load_libs log session
  fzx::session_create files "$FILES" "$B" --term "$1"
  fzx::state_set mode replace
  export FZX_MODE=replace
}

@test "replace: rows show each match as the replacement leaves it; capture groups; no query: the matches as they are" {
  command -v rg > /dev/null || skip "ripgrep not installed"
  export NO_COLOR=1
  run env FZX_TOGGLES="" FZX_MODE=replace FZF_QUERY='pin' "$FILES/source.sh" "$B" --term needle
  [ "$status" -eq 0 ]
  [ "$(cut -f1,2 <<< "$output" | sed "s:^$B/::" | sort | tr '\t' ':' | tr '\n' ' ')" = "a-b/y:1 a/x:1 top:1 " ]
  [[ "$output" == *$'\ta/x:1: pin a/x'* ]]
  run env FZX_TOGGLES="" FZX_MODE=replace FZF_QUERY='<$1>' "$FILES/source.sh" "$B" --term 'need(le)'
  [[ "$output" == *$'\ttop:1: <le> top'* ]]
  run env FZX_TOGGLES="" FZX_MODE=replace FZF_QUERY= "$FILES/source.sh" "$B" --term needle
  [[ "$output" == *$'\ttop:1: needle top'* ]]
  run env FZX_MODE=replace "$FILES/source.sh" "$B"
  [ "$status" -eq 2 ]
}

@test "replace: the preview shows the line before and after, with context; an empty replacement says it deletes" {
  command -v rg > /dev/null || skip "ripgrep not installed"
  export NO_COLOR=1
  printf 'one\ntwo needle\nthree\n' > "$B/ctx"
  replace_session needle
  run "$FZX" _cb preview "$B/ctx" 2 pin
  [[ "$output" == *"    1   one"* && "$output" == *"    2 - two needle"* && "$output" == *"      + two pin"* && "$output" == *"    3   three"* ]]
  run "$FZX" _cb preview "$B/ctx" 2 ""
  [[ "$output" == *"the replacement is empty"* && "$output" == *"      + two "* ]]
}

@test "replace: apply asks, then changes only the selected lines (every match when none is selected), keeping mode and a missing last newline; undo puts them back" {
  command -v rg > /dev/null || skip "ripgrep not installed"
  printf 'needle 1\nkeep\nneedle 2\n' > "$B/m"
  printf 'needle end' > "$B/nonl"
  chmod 750 "$B/m"
  replace_session needle
  export FZX_TOGGLES="" FZX_TTY="$BATS_TEST_TMPDIR/tty"
  # the selected match only: line 3 of m
  printf 'y' > "$FZX_TTY"
  FZF_SELECT_COUNT=1 run "$FZX" _cb action apply pin "$B/m" -- 3
  [ "$status" -eq 0 ]
  [ "$(< "$B/m")" = $'needle 1\nkeep\npin 2' ]
  [ "$(stat -c %a "$B/m")" = 750 ]
  # nothing selected: every match; a no at the question changes nothing
  printf 'n' > "$FZX_TTY"
  FZF_SELECT_COUNT=0 run "$FZX" _cb action apply pin x -- 1
  [ "$(< "$B/top")" = "needle top" ]
  printf 'y' > "$FZX_TTY"
  FZF_SELECT_COUNT=0 run "$FZX" _cb action apply 'P$0' x -- 1
  [ "$(< "$B/top")" = "Pneedle top" ]
  [ "$(< "$B/m")" = $'Pneedle 1\nkeep\npin 2' ]
  [ "$(head -c 50 "$B/nonl" | od -c | head -1)" = "$(printf 'Pneedle end' | od -c | head -1)" ]
  [[ "$output" == *"replaced "*" lines in "*" files"* ]]
  # undo: the last replacement's files back; then the one before
  printf 'yy' > "$FZX_TTY"
  run "$FZX" _cb action undo
  [ "$(< "$B/top")" = "needle top" ]
  [ "$(< "$B/m")" = $'needle 1\nkeep\npin 2' ]
  [ "$(cat "$B/nonl")" = "needle end" ]
  run "$FZX" _cb action undo
  [ "$(< "$B/m")" = $'needle 1\nkeep\nneedle 2' ]
  run "$FZX" _cb action undo
  [[ "$output" == *"no replacement to undo"* ]]
}

@test "replace: undo leaves a file changed since alone; apply is refused outside the replace screen" {
  command -v rg > /dev/null || skip "ripgrep not installed"
  replace_session needle
  export FZX_TOGGLES="" FZX_TTY="$BATS_TEST_TMPDIR/tty"
  printf 'y' > "$FZX_TTY"
  FZF_SELECT_COUNT=0 run "$FZX" _cb action apply pin x -- 1
  echo edited >> "$B/top"
  printf 'y' > "$FZX_TTY"
  run "$FZX" _cb action undo
  [[ "$output" == *"top changed since the replacement: left as it is"* && "$output" == *"put back 2 files, 1 left alone; their copies from before are kept in "* ]]
  [ "$(< "$B/a/x")" = "needle a/x" ]
  [ "$(head -1 "$B/top")" = "pin top" ]
  # the backup stays, listing only the file left alone, with its copy from before the replacement
  local dir
  dir="$(ls -d "$FZX_STATE_DIR"/files/replace/*/ | tail -1)"
  [ "$(wc -l < "$dir/files")" -eq 1 ]
  [[ "$(cut -f3 "$dir/files")" == *"/top" ]]
  [ "$(cat "$dir/$(cut -f1 "$dir/files")")" = "needle top" ]
  # undone again once it is as the replacement left it: back, and the backup gone
  sed -i '$d' "$B/top"
  printf 'y' > "$FZX_TTY"
  run "$FZX" _cb action undo
  [[ "$output" == *"put back 1 files"* ]]
  [ "$(< "$B/top")" = "needle top" ]
  [ ! -d "$dir" ]
  fzx::state_set mode files
  run env FZX_MODE=files "$FZX" _cb action apply pin x -- 1
  [ "$status" -eq 2 ]
}

@test "replace: alt-s in grep opens the replace screen for the query (or the frozen term) as a child; enter applies there" {
  command -v rg > /dev/null || skip "ripgrep not installed"
  load_libs log session
  fzx::session_create files "$FILES" "$B"
  fzx::state_set mode grep
  FZX_MODE=grep FZF_QUERY=needle run "$FZX" _cb transform replace
  [[ "$output" == "become:$FZX --resume "*" -m :replace" ]]
  local child="${output##*--resume }" args=()
  child="${child%% *}"
  mapfile -d '' -t args < "$FZX_RUNTIME_DIR/sessions/$child/meta/args"
  [ "${args[*]}" = "$B --term needle" ]
  FZX_MODE=grep FZF_QUERY= run "$FZX" _cb transform replace
  [ "$output" = bell ]
  stub_fzf
  run "$FZX" -m files:grep "$B"
  [[ "$(fzf_bind alt-s)" == "alt-s:transform:$FZX _cb transform replace" ]]
  FZX_SESSION="" run "$FZX" -m files:replace "$B" --term needle
  [[ "$(fzf_bind enter)" == "enter:execute($FZX _cb action apply {q} {+s1} -- {+s2})+transform("*"nav restart)" ]]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --disabled "* && " ${FZF_ARGS[*]} " == *"replace: needle  (type the replacement"* ]]
}

# srcs <mode> <args...>: the source in the current session, as the callbacks run it, paths relative to the base
srcs() { bash -c "source '$FZX_REPO/lib/core.sh'; fzx::require log session; source '$FILES/source.sh'; FZX_MODE=$1 FZF_QUERY=needle files::source '$B' ${*:2}" | cut -f1 | sed "s:^$B/::" | sort; }

@test "flags: allowed ones parse, joined and attached forms too; others and missing values are refused" {
  source "$FILES/source.sh" || :
  local w=()
  files::flags_parse rg "-t py -wi --glob=!*.md -m3" w
  [ "${w[*]}" = "-t py -w -i --glob !*.md -m 3" ]
  files::flags_parse fd "-e md -S -1M --changed-within 2weeks" w
  [ "${w[*]}" = "-e md -S -1M --changed-within 2weeks" ]
  files::flags_parse rg "" w && [ "${#w[@]}" -eq 0 ]
  local bad
  for bad in "-e foo" "--json" "-l" "-C 3" "-g" "--fixed-strings=1" "-wl"; do
    run files::flags_parse rg "$bad" w
    [ "$status" -eq 1 ] && [[ "$output" == rg:* ]] || false
  done
  for bad in "-t f" "-g x" "-x ls"; do
    run files::flags_parse fd "$bad" w
    [ "$status" -eq 1 ]
  done
}

@test "flags: a refusal says why: what the flag would break, its toggle, the nearest allowed one, the value" {
  source "$FILES/source.sh" || :
  local e
  ref() { e="$(untraced; w=() m=""; files::flags_parse "$1" "$2" w m || :; printf '%s' "$m")"; }
  ref rg "--json"
  [ "$e" = "rg: --json: it changes the rows rg prints, which fzx reads as path, line and text" ]
  ref rg "-C 3"
  [[ "$e" == "rg: -C: context lines are rows fzx would read as matches"* ]]
  ref rg "-e foo"
  [[ "$e" == "rg: -e: the term is what you type in grep"* ]]
  ref rg "--hidden"
  [ "$e" = "rg: --hidden is the hidden toggle (alt-h)" ]
  ref rg "-uu"
  [ "$e" = "rg: -uu is the ignored toggle (alt-i)" ]
  ref fd "-L"
  [ "$e" = "fd: -L is the follow toggle (alt-l)" ]
  ref fd "-x ls"
  [ "$e" = "fd: -x: it runs a command on every path" ]
  ref rg "--fixd-strings"
  [ "$e" = "rg: not a flag alt-a takes: --fixd-strings (did you mean --fixed-strings?)" ]
  ref fd "--extention md"
  [ "$e" = "fd: not a flag alt-a takes: --extention (did you mean --extension?)" ]
  ref rg "--zzzzzzzzzz"
  [ "$e" = "rg: not a flag alt-a takes: --zzzzzzzzzz" ]
  ref rg "-W"
  [ "$e" = "rg: not a flag alt-a takes: -W (did you mean -w?)" ]
  ref fd "-q"
  [ "$e" = "fd: not a flag alt-a takes: -q (short ones: -e -E -d -S -o)" ]
  ref rg "-wq"
  [[ "$e" == "rg: not a flag alt-a takes: -q (short ones: "*") (in -wq)" ]]
  ref rg "-t"
  [ "$e" = "rg: -t needs a value: only files of this type (rg --type-list)" ]
  ref rg "--fixed-strings=1"
  [ "$e" = "rg: --fixed-strings takes no value (in --fixed-strings=1)" ]
}

@test "flags: the session tree's saved flags reach rg and fd; nothing outside a session" {
  command -v rg > /dev/null || skip "ripgrep not installed"
  load_libs log session
  fzx::session_create files "$FILES" "$B"
  files_all="$(srcs files)"
  [[ "$files_all" == *a/x* && "$files_all" == *top* ]]
  bash -c "source '$FZX_REPO/lib/core.sh'; fzx::require session; source '$FILES/source.sh'; files::flags_set fd '-E a'"
  [ "$(< "$FZX_SESSION_DIR/state/files_flags_fd")" = "-E a" ]
  run srcs files
  [[ "$output" != *a/x* && "$output" == *top* ]]
  bash -c "source '$FZX_REPO/lib/core.sh'; fzx::require session; source '$FILES/source.sh'; files::flags_set rg '-g top'"
  run srcs grep
  [ "$output" = top ]
  # a child of the tree reads the root's
  local root="$FZX_SESSION"
  fzx::session_create files "$FILES" "$B/a"
  fzx::meta_set root "$root"
  run srcs grep
  [ "$output" = top ]
  # standalone: no session, no flags
  run bash -c "unset FZX_SESSION FZX_SESSION_DIR; FZX_MODE=grep FZF_QUERY=needle '$FILES/source.sh' '$B' | wc -l"
  ((output > 1))
}

@test "flags: alt-a opens the args screen for the mode's tool as a child; the header and the cache key follow the flags" {
  command -v rg > /dev/null || skip "ripgrep not installed"
  load_libs log session
  fzx::session_create files "$FILES" "$B"
  fzx::state_set mode grep
  run "$FZX" _cb transform flags
  [[ "$output" == "become:$FZX --resume "*" -m :args" ]]
  local child="${output##*--resume }" args=()
  child="${child%% *}"
  mapfile -d '' -t args < "$FZX_RUNTIME_DIR/sessions/$child/meta/args"
  [ "${args[*]}" = "$B --tool rg" ]
  fzx::state_set mode dirs
  run "$FZX" _cb transform flags
  [[ "$output" == *" -m :args" ]]
  child="${output##*--resume }" child="${child%% *}"
  mapfile -d '' -t args < "$FZX_RUNTIME_DIR/sessions/$child/meta/args"
  [ "${args[*]}" = "$B --tool fd" ]
  fzx::state_set mode locate
  run "$FZX" _cb transform flags
  [ "$output" = bell ]
  # the parent's header names its flags, and its view key changes with them
  stub_fzf
  fzx::state_set mode files
  run "$FZX" --resume "$FZX_SESSION"
  [[ "$(fzf_bind alt-a)" == "alt-a:transform:$FZX _cb transform flags" ]]
  [ -z "$(cat "$FZX_SESSION_DIR/meta/view" 2> /dev/null)" ]
  fzx::state_set files_flags_fd '-E a'
  run "$FZX" --resume "$FZX_SESSION"
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --header=fd: -E a  ${B/#$HOME/\~}"* ]]
  [[ "$(< "$FZX_SESSION_DIR/meta/view")" == fd[0-9]* ]]
}

@test "flags: the args screen lists the allowed flags, starts with the saved ones, checks them as you type; enter saves or refuses" {
  load_libs log session
  stub_fzf
  fzx::session_create files "$FILES" "$B" --tool fd
  fzx::state_set mode args
  fzx::state_set files_flags_fd '-e md'
  run "$FZX" --resume "$FZX_SESSION"
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --disabled "* && " ${FZF_ARGS[*]} " == *" --query=-e md "* ]]
  [[ "$(fzf_bind enter)" == "enter:transform:$FZX _cb transform flags-apply" ]]
  run bash -c "FZX_MODE=args '$FILES/source.sh' '$B' --tool fd | cut -f1"
  [[ "$output" == *"-e|--extension"* && "$output" != *"-t|"* ]]
  # in a child of a files session: the preview and enter
  fzx::session_create files "$FILES" "$B"
  local parent="$FZX_SESSION"
  printf '%s' '-e md' > "$FZX_SESSION_DIR/state/files_flags_fd"
  fzx::session_create files "$FILES" "$B" --tool fd
  fzx::meta_set root "$parent"
  fzx::meta_set parent "$parent"
  fzx::state_set mode args
  run "$FZX" _cb preview "-d 2"
  [[ "$output" == *"adds:"*"fd -d 2"* ]]
  run "$FZX" _cb preview "-t f"
  [[ "$output" == *"refused:"*"-t"* ]]
  FZF_QUERY="-t f" run "$FZX" _cb transform flags-apply
  [[ "$output" == "bell+change-header"*"refused, fd: -t: the type is the mode's: files or dirs"* ]]
  [ "$(< "$FZX_SESSIONS_DIR/$parent/state/files_flags_fd")" = "-e md" ]
  FZF_QUERY="  -d   2  -e sh " run "$FZX" _cb transform flags-apply
  [ "$output" = "become:$FZX --resume $parent" ]
  [ "$(< "$FZX_SESSIONS_DIR/$parent/state/files_flags_fd")" = "-d 2 -e sh" ]
  FZF_QUERY="" run "$FZX" _cb transform flags-apply
  [ -z "$(< "$FZX_SESSIONS_DIR/$parent/state/files_flags_fd")" ]
}

@test "files: alt-up and ctrl-o go back to a session above with that directory instead of stacking a new one" {
  stub_fzf
  local bp root child up other plain
  bp="$(cd "$B" && pwd -P)"
  # started with no directory: matched by the one it resolved to
  (cd "$B" && "$FZX" --keep -m files)
  root="$(< "$BATS_TEST_TMPDIR/fzf.session")"
  [[ "$(fzf_bind alt-up)" == "alt-up:transform:$FZX _cb nav goto --ancestor files:files "* ]]
  [[ "$(fzf_bind ctrl-o)" == "ctrl-o:transform:$FZX _cb nav goto --ancestor files:files {1}" ]]
  child="$(FZX_SESSION="$root" "$FZX" _cb nav goto --ancestor files:files "$bp/a")"
  child="${child#become:$FZX --resume }" child="${child%% *}"
  [ -n "$child" ] && [ "$child" != "$root" ] || false
  up="$(FZX_SESSION="$child" "$FZX" _cb nav goto --ancestor files:files "$bp")"
  [ "$up" = "become:$FZX --resume $root -m :files" ]
  # no session above holds the parent: a new one; without --ancestor always a child
  other="$(FZX_SESSION="$child" "$FZX" _cb nav goto --ancestor files:files "${bp%/*}")"
  other="${other#become:$FZX --resume }" other="${other%% *}"
  [ "$other" != "$root" ] && [ "$other" != "$child" ] || false
  plain="$(FZX_SESSION="$child" "$FZX" _cb nav goto files:files "$bp")"
  [ "$plain" != "become:$FZX --resume $root -m :files" ]
}

@test "grep: a path with colons is whole, with ripgrep and without it" {
  mkdir -p "$BATS_TEST_TMPDIR/colon" && echo findme:x > "$BATS_TEST_TMPDIR/colon/n:1:x.txt"
  local want
  want="$(cd "$BATS_TEST_TMPDIR/colon" && pwd -P)/n:1:x.txt"
  FZX_MODE=grep FZF_QUERY=findme run "$FILES/source.sh" "$BATS_TEST_TMPDIR/colon"
  output="$(sed 's/\x1b\[[0-9;]*m//g' <<< "$output")"
  [ "$output" = "$want"$'\t1\t'"n:1:x.txt:1: findme:x" ]
  PATH="$(path_without rg)" FZX_MODE=grep FZF_QUERY=findme run "$FILES/source.sh" "$BATS_TEST_TMPDIR/colon"
  output="$(sed 's/\x1b\[[0-9;]*m//g' <<< "$output")"
  [ "$output" = "$want"$'\t1\t'"n:1:x.txt:1: findme:x" ]
}

@test "replace: what the term matches is what the flags say (-w, -F), not which files (-g)" {
  load_libs
  source "$FILES/source.sh" || :
  source "$FILES/actions.sh" || :
  local f="$BATS_TEST_TMPDIR/w.txt"
  printf 'foo fooled foo\nxzy x.y\n' > "$f"
  files::flags_get() { printf -v "$2" '%s' "$FLAGS"; }
  FLAGS="-w -g !*.md -m 1" FILES_TERM=foo
  [ "$(files::_replace_file "$f" BAR 1)" = $'BAR fooled BAR\nxzy x.y' ]
  FLAGS="-F" FILES_TERM=x.y
  [ "$(files::_replace_file "$f" ZZ 2)" = $'foo fooled foo\nxzy ZZ' ]
}

@test "move and copy: alt-M and alt-C keep the paths and open the dest screen, which lists ., .. and the directories" {
  load_libs log session
  fzx::session_create files "$FILES" "$B"
  local parent="$FZX_SESSION"
  run "$FZX" _cb transform put move "$B/top" "$B/a/x" "$B/top"
  [[ "$output" == "become:$FZX --resume "*" -m :dest" ]]
  local child="${output##*--resume }" args=()
  child="${child%% *}"
  mapfile -d '' -t args < "$FZX_RUNTIME_DIR/sessions/$child/meta/args"
  [ "${args[*]}" = "$B --op move --from $FZX_SESSION_DIR/state/files_move" ]
  mapfile -d '' -t args < "$FZX_SESSION_DIR/state/files_move"
  [ "${args[*]}" = "$B/top $B/a/x" ]
  FZX_MODE=dest run "$FILES/source.sh" "$B" --op move --from "$FZX_SESSION_DIR/state/files_move"
  [ "$(cut -f1 <<< "$output" | paste -sd' ')" = "$B $BATS_TEST_TMPDIR $B/.hid $B/a $B/a-b $B/linkdir" ]
  stub_fzf
  local from="$FZX_SESSION_DIR/state/files_move"
  FZX_SESSION="" run "$FZX" -m files:dest "$B" --op move --from "$from"
  [ "$(fzf_bind enter)" = "enter:execute($FZX _cb action put {1})+transform($FZX _cb transform put-done)" ]
  [[ "$(fzf_bind ctrl-o)" == "ctrl-o:transform:$FZX _cb nav goto files:dest {1} --op move --from $from" ]]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *"move 2 items to the directory under the cursor"* ]]
  run "$FZX" -m files:files "$B"
  [ "$(fzf_bind alt-M)" = "alt-M:transform:$FZX _cb transform put move {+s1}" ]
  [ "$(fzf_bind alt-C)" = "alt-C:transform:$FZX _cb transform put copy {+s1}" ]
}

@test "move and copy: enter asks, leaves what is there already, goes back to the files read again" {
  load_libs log session
  export FZX_TTY="$BATS_TEST_TMPDIR/tty"
  fzx::session_create files "$FILES" "$B"
  local top="$FZX_SESSION" topdir="$FZX_SESSION_DIR"
  "$FZX" _cb transform put copy "$B/top" "$B/.hid/z" > /dev/null
  fzx::session_create_child files "$FILES" "$B" --op copy --from "$topdir/state/files_copy"
  fzx::state_set mode dest
  export FZX_MODE=dest
  # no: nothing happens, and enter goes nowhere
  printf 'n' > "$FZX_TTY"
  run "$FZX" _cb action put "$B/a"
  [ ! -e "$B/a/top" ]
  run "$FZX" _cb transform put-done
  [ "$output" = ignore ]
  printf 'y' > "$FZX_TTY"
  run "$FZX" _cb action put "$B/a"
  [ "$status" -eq 0 ]
  grep -q 'copy 2 items' "$FZX_TTY"
  cmp "$B/a/top" "$B/top" && cmp "$B/a/z" "$B/.hid/z"
  run "$FZX" _cb transform put-done
  [ "$output" = "become:$FZX --resume $top" ]
  [ -e "$topdir/state/fresh" ]
  # there already: left alone, the other one copied
  rm "$B/a/z"
  echo mine > "$B/a/top"
  printf 'y' > "$FZX_TTY"
  run "$FZX" _cb action put "$B/a"
  [ "$(< "$B/a/top")" = mine ] && [ -e "$B/a/z" ] || false
  [ -e "$topdir/state/files_copy.done" ]
  # a move
  fzx::session_attach "$top"
  FZX_MODE=files "$FZX" _cb transform put move "$B/top" > /dev/null
  fzx::session_create_child files "$FILES" "$B" --op move --from "$topdir/state/files_move"
  fzx::state_set mode dest
  printf 'y' > "$FZX_TTY"
  run "$FZX" _cb action put "$B/a-b"
  [ ! -e "$B/top" ] && [ -e "$B/a-b/top" ] || false
}

@test "move and copy: two of one name: the first goes, the second is named and left" {
  load_libs log session
  export FZX_TTY="$BATS_TEST_TMPDIR/tty" FZX_MODE=dest
  local op top topdir
  mkdir -p "$B/d1" "$B/d2" "$B/to-move" "$B/to-copy"
  for op in copy move; do
    echo one > "$B/d1/same" && echo two > "$B/d2/same"
    fzx::session_create files "$FILES" "$B"
    top="$FZX_SESSION" topdir="$FZX_SESSION_DIR"
    FZX_MODE=files "$FZX" _cb transform put "$op" "$B/d1/same" "$B/d2/same" > /dev/null
    fzx::session_create_child files "$FILES" "$B" --op "$op" --from "$topdir/state/files_$op"
    fzx::state_set mode dest
    printf 'y' > "$FZX_TTY"
    run "$FZX" _cb action put "$B/to-$op"
    [ "$status" -ne 0 ]
    [[ "$output" == *"two of one name, left alone: $B/d2/same"* ]]
    [ "$(< "$B/to-$op/same")" = one ] && [ "$(< "$B/d2/same")" = two ] || false
  done
  [ ! -e "$B/d1/same" ]
}

@test "rename: a name from ~/ is under the home directory, not in a directory called ~" {
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
  run names "$B/top" -- '~/new/top'
  [ "$status" -eq 0 ]
  [ -e "$HOME/new/top" ] && [ ! -e "$B/~" ] && [ ! -e "$B/top" ] || false
  # ~ alone is there already
  run names "$HOME/new/top" -- '~'
  [ "$status" -eq 1 ] && [ -e "$HOME/new/top" ] || false
}

# names <from...> -- <to...>: files::rename_pairs
names() {
  bash -c 'source "$1/actions.sh"; shift; files::rename_pairs "$@"' _ "$FILES" "$@"
}

@test "rename: one or several, exchanged names, a directory and a file in it; a taken name renames nothing" {
  run names "$B/top" -- bottom
  [ "$status" -eq 0 ] && [ -e "$B/bottom" ] && [ ! -e "$B/top" ] || false
  run names "$B/a/x" "$B/bottom" -- "$B/bottom" "$B/a/x"
  [ "$status" -eq 0 ]
  [ "$(< "$B/a/x")" = "needle top" ] && [ "$(< "$B/bottom")" = "needle a/x" ] || false
  run names "$B/a/x" "$B/a/new" -- x2 x2
  [ "$status" -eq 1 ] && [ -e "$B/a/x" ] || false
  # a chain
  echo 1 > "$B/c1" && echo 2 > "$B/c2"
  run names "$B/c1" "$B/c2" -- c2 c3
  [ "$(< "$B/c2")$(< "$B/c3")" = 12 ] && [ ! -e "$B/c1" ] || false
  # the file inside first, then its directory; a new directory on the way
  run names "$B/a" "$B/a/x" -- "$B/deep/a2" "$B/a/y"
  [ "$status" -eq 0 ] && [ -e "$B/deep/a2/y" ] || false
  run names "$B/c2" "$B/c3" -- c9 bottom
  [ "$status" -eq 1 ]
  [[ "$output" == *"already there: $B/bottom: nothing renamed"* ]]
  [ -e "$B/c2" ] && [ -e "$B/c3" ] || false
  run bash -c "ls -A '$B' | grep fzx-rename"
  [ -z "$output" ]
}

@test "rename: alt-R asks one name; several are edited as a list, then asked about" {
  export FZX_TTY="$BATS_TEST_TMPDIR/tty" FZX_MODE=files
  load_libs log session
  fzx::session_create files "$FILES" "$B"
  printf 'newtop\n' > "$FZX_TTY"
  run "$FZX" _cb action rename "$B/top"
  [ -e "$B/newtop" ] && [ ! -e "$B/top" ] || false
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\n[ "$1" = -- ] && shift\nsed -i "s/newtop$/top3/; ${EDIT:-}" "$1"\n' > "$BATS_TEST_TMPDIR/bin/ed1"
  chmod +x "$BATS_TEST_TMPDIR/bin/ed1"
  export VISUAL="$BATS_TEST_TMPDIR/bin/ed1"
  : > "$FZX_TTY"
  printf 'y' > "$FZX_TTY"
  run "$FZX" _cb action rename "$B/newtop" "$B/a/x"
  [ -e "$B/top3" ] && [ -e "$B/a/x" ] || false
  # a line gone: nothing
  EDIT='1d' run "$FZX" _cb action rename "$B/top3" "$B/a/x"
  [ "$status" -ne 0 ] && [ -e "$B/top3" ] || false
  stub_fzf
  run "$FZX" -m files:grep "$B"
  [[ "$(fzf_bind alt-R)" == "alt-R:execute($FZX _cb action rename {+s1})+"* ]]
  [[ "$(fzf_bind alt-N)" == "alt-N:execute($FZX _cb action new {q})+"* ]]
}

@test "new: a file, or a directory for a name ending in /, under the screen's directory; never over one" {
  export FZX_TTY="$BATS_TEST_TMPDIR/tty" FZX_MODE=files
  load_libs log session
  fzx::session_create files "$FILES" "$B"
  printf 'n1/n2/f\n' > "$FZX_TTY"
  run "$FZX" _cb action new ""
  [ -f "$B/n1/n2/f" ]
  printf 'n3/\n' > "$FZX_TTY"
  run "$FZX" _cb action new ""
  [ -d "$B/n3" ]
  printf 'top\n' > "$FZX_TTY"
  run "$FZX" _cb action new ""
  [ "$status" -eq 1 ] && [ "$(< "$B/top")" = "needle top" ] || false
}

@test "rename: a directory and a file moved out of it, or to its new place: the file goes where it was meant to" {
  mkdir "$B/d"; echo 1 > "$B/d/f"; echo 2 > "$B/d/g"
  run names "$B/d" "$B/d/f" -- "$B/e" "$B/e/h"
  [ "$status" -eq 0 ]
  [ "$(< "$B/e/h")" = 1 ] && [ "$(< "$B/e/g")" = 2 ] && [ ! -e "$B/d" ] && [ ! -e "$B/e/f" ] || false
  # the file's new name under the old directory name follows the directory
  run names "$B/e/h" "$B/e" -- "$B/e/k" "$B/m"
  [ "$status" -eq 0 ]
  [ "$(< "$B/m/k")" = 1 ] && [ ! -e "$B/e" ] || false
  # a name that is there already: nothing at all moves
  run names "$B/m" "$B/m/k" -- "$B/n" "$B/n/g"
  [ "$status" -eq 1 ]
  [ "$(< "$B/m/k")" = 1 ] && [ ! -e "$B/n" ] || false
}

@test "replace: a UTF-16 file is left alone and named; a UTF-8 byte order mark stays" {
  command -v rg > /dev/null || skip "ripgrep not installed"
  printf '\xef\xbb\xbfneedle bom\n' > "$B/bom"
  printf 'needle wide\n' | iconv -t UTF-16 > "$B/wide"
  cp "$B/wide" "$BATS_TEST_TMPDIR/wide"
  replace_session needle
  export FZX_TOGGLES="" FZX_TTY="$BATS_TEST_TMPDIR/tty"
  printf 'y' > "$FZX_TTY"
  FZF_SELECT_COUNT=2 run "$FZX" _cb action apply pin "$B/bom" "$B/wide" -- 1 1
  [ "$(< "$B/bom")" = $'\xef\xbb\xbfpin bom' ]
  cmp "$B/wide" "$BATS_TEST_TMPDIR/wide"
  [[ "$output" == *"UTF-16, left as it was"* ]]
}

@test "grep: a matched line's selectors, joiners and skin tones go from the shown text, tabs and all; the path stays" {
  command -v rg > /dev/null || skip "rg not installed"
  local d="$BATS_TEST_TMPDIR/glyphs" heart
  heart="$(printf '\u2764\ufe0f')"
  mkdir -p "$d/x$heart"
  printf 'needle %s\tafter %s\n' "$heart" "$heart" > "$d/x$heart/f"
  run bash -c "FZX_MODE=grep FZF_QUERY=needle '$FILES/source.sh' '$d'"
  [ "$(cut -f1 <<< "$output")" = "$d/x$heart/f" ]
  [[ "$(cut -f3- <<< "$output")" == *"needle $(printf '\u2764')"$'\t'"after $(printf '\u2764')" ]]
}

@test "second preview: the path's commits, hidden until its key; a directory's; outside a repository and untracked it says so" {
  stub_fzf
  "$FZX" -m files "$B"
  [ "$(fzf_flag --preview2)" = "$FZX _cb preview2 {s1}" ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *' --preview2-window=35%,hidden '* ]]
  [[ "$(fzf_bind 'alt-;')" == *toggle-preview2* ]]
  # none of its own: neither the key nor the window
  "$FZX" -m counter
  ! fzf_bind 'alt-;' || false
  load_libs log config
  source "$FILES/preview.sh"
  mkdir "$BATS_TEST_TMPDIR/plain" && : > "$BATS_TEST_TMPDIR/plain/f"
  run files::preview2 "$BATS_TEST_TMPDIR/plain/f"
  [[ "$output" == *"not in a git repository"* ]]
  local r="$BATS_TEST_TMPDIR/repo"
  git init -q "$r" && mkdir "$r/d" && echo 1 > "$r/d/[x].txt" && echo 1 > "$r/d/new"
  git -C "$r" add "d/[x].txt" && git -C "$r" -c user.name=me -c user.email=me@x commit -qm "first one"
  git -C "$r" mv "d/[x].txt" d/y.txt && git -C "$r" -c user.name=me -c user.email=me@x commit -qm "moved it"
  run files::preview2 "$r/d/y.txt"
  [[ "${lines[0]}" == *"moved it"* && "${lines[1]}" == *"first one"* ]]
  run files::preview2 "$r/d"
  [ "${#lines[@]}" -eq 2 ]
  run files::preview2 "$r/d/new"
  [[ "$output" == *"no commits: untracked or ignored"* ]]
}

@test "names with a tab or a line break are left out of every list: no row stands for another file" {
  printf 'needle odd\n' > "$B/$(printf 'top\tx')"
  printf 'needle odd\n' > "$B/$(printf 'a\ntop')"
  run rel files
  [ "$output" = "$(printf '%s\n' .dot .gitignore .hid/z a/x a-b/y linkfile top)" ]
  run bash -c "cd '$B' && FZX_MODE=grep FZF_QUERY=needle '$FILES/source.sh' '$B' needle"
  [[ "$output" != *odd* ]]
}

@test "replace: a file with two names (a hard link, a symlink) is replaced in once, whichever name a line was picked by; undo puts it all back" {
  command -v rg > /dev/null || skip "ripgrep not installed"
  printf 'needle 1\nneedle 2\nneedle 3\n' > "$B/m"
  ln "$B/m" "$B/m2"
  ln -s m "$B/m3"
  replace_session needle
  export FZX_TOGGLES="" FZX_TTY="$BATS_TEST_TMPDIR/tty"
  printf 'yy' > "$FZX_TTY"
  FZF_SELECT_COUNT=4 run "$FZX" _cb action apply needles "$B/m" "$B/m2" "$B/m2" "$B/m3" -- 1 1 2 2
  [ "$status" -eq 0 ]
  [[ "$output" == *"replaced 2 lines in 1 files"* ]]
  [ "$(< "$B/m2")" = $'needles 1\nneedles 2\nneedle 3' ]
  printf 'y' > "$FZX_TTY"
  run "$FZX" _cb action undo
  [ "$(< "$B/m")" = $'needle 1\nneedle 2\nneedle 3' ]
}

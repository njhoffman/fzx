#!/usr/bin/env bats
# the dirs module: every directory under ~ (all; its fd walk is in test/jump.bats) and bookmarks

load test_helper

DIRS="$(readlink -f "$BATS_TEST_DIRNAME/../modules/dirs")"

setup() {
  setup_fzx
  T="$BATS_TEST_TMPDIR/d"
  mkdir -p "$T/alpha" "$T/beta/deep"
}

bookmarks() {
  mkdir -p "$FZX_CONFIG_DIR/modules/dirs"
  echo "FZX_DIRS_BOOKMARKS=([b]='$T/beta' [a]='$T/alpha' [gone]='$T/gone')" > "$FZX_CONFIG_DIR/modules/dirs/config.sh"
}

@test "bookmarks come from config by name, ~ expanded, missing ones dropped; words filter them" {
  bookmarks
  FZX_MODE=bookmarks run bash -c "'$DIRS/source.sh' | sed 's/\x1b\[[0-9;:]*m//g'"
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == "$T/alpha"$'\t'*"a  "*"alpha" ]]
  [[ "${lines[1]}" == "$T/beta"$'\t'*"b  "* ]]
  FZX_MODE=bookmarks run bash -c "'$DIRS/source.sh' bet | cut -f1"
  [ "$output" = "$T/beta" ]
  # the sorted column underlined: the name (default), or the path
  FZX_MODE=bookmarks FZX_SORT=name run bash -c "'$DIRS/source.sh' | sed '1!d' | cut -f2"
  [[ "$output" == *$'\e[4ma\e[0m'* ]]
  FZX_MODE=bookmarks FZX_SORT=path run bash -c "'$DIRS/source.sh' | sed '1!d' | cut -f2"
  [[ "$output" != *$'\e[4ma\e[0m'* && "$output" == *$'\e[4m'*alpha* ]]
}

@test "bookmarks: a header row (FZX_SORTED_SHOW=header) over the name and path, the sorted one marked" {
  bookmarks
  FZX_MODE=bookmarks FZX_SORT=path FZX_SORTED_SHOW=header FZX_SORT_HEADER=1 FZX_SORTED_ARROWS='^ v' run "$DIRS/source.sh"
  [ "${#lines[@]}" -eq 3 ]
  [[ "${lines[0]}" == $'\t   NAME  \e[1;38;5;45mPATH^\e[0m' && "${lines[1]}" != *$'\e[4m'* ]]
  header_aligned 1 "${lines[0]}" PATH "${lines[1]}" /
}

@test "marking: alt-m names a directory, alt-x removes it; the file wins over config, whose own stay" {
  local tty="$BATS_TEST_TMPDIR/tty" file="$FZX_STATE_DIR/dirs/bookmarks"
  export FZX_TTY="$tty" FZX_MODE=bookmarks
  bookmarks
  # the answer typed over the default name; a blank one marks nothing
  printf 'work\n' > "$tty"
  run "$DIRS/actions.sh" mark "$T/beta/deep"
  [ "$status" -eq 0 ]
  [ "$(< "$file")" = "work"$'\t'"$T/beta/deep" ]
  run bash -c "'$DIRS/source.sh' | cut -f1"
  [ "$output" = "$T/alpha"$'\n'"$T/beta"$'\n'"$T/beta/deep" ]
  # the same name moves it, and overrides config's
  printf 'work\n' > "$tty"
  "$DIRS/actions.sh" mark "$T/alpha" > /dev/null
  [ "$(< "$file")" = "work"$'\t'"$T/alpha" ]
  printf 'a\n' > "$tty"
  "$DIRS/actions.sh" mark "$T/beta/deep" > /dev/null
  run bash -c "'$DIRS/source.sh' | cut -f1 | grep -c '^$T/beta/deep\$'"
  [ "$output" = 1 ]
  # unmark: the file's go, by directory; config's stay and say so; a not-a-directory is refused
  run "$DIRS/actions.sh" unmark "$T/beta/deep"
  [ "$status" -eq 0 ]
  [ "$(< "$file")" = "work"$'\t'"$T/alpha" ]
  # alpha is config's too: the file's goes, config's stays and says so
  run "$DIRS/actions.sh" unmark "$T/alpha"
  [ "$status" -eq 1 ]
  [ ! -s "$file" ]
  [[ "$output" == *"a is in FZX_DIRS_BOOKMARKS"* ]]
  run "$DIRS/actions.sh" mark "$T/gone"
  [ "$status" -eq 1 ]
}

@test "marking: a marked directory shows in the menu; the session's old list is dropped" {
  local tty="$BATS_TEST_TMPDIR/tty"
  export FZX_TTY="$tty"
  load_libs log config menu
  fzx::menu_entries dirs "$DIRS"
  run dirs::applicable dirs:bookmarks
  [ "$status" -eq 1 ]
  printf 'here\n' > "$tty"
  "$DIRS/actions.sh" mark "$T/alpha" > /dev/null
  dirs::applicable dirs:bookmarks
  [ "$(dirs::summary dirs:bookmarks)" = "1 bookmark" ]
  local s="$BATS_TEST_TMPDIR/s"
  mkdir -p "$s/data"
  : > "$s/data/bookmarks@name"
  : > "$s/data/all"
  printf 'x\n' > "$tty"
  FZX_SESSION_DIR="$s" "$DIRS/actions.sh" mark "$T/beta" > /dev/null
  [ ! -f "$s/data/bookmarks@name" ] && [ -f "$s/data/all" ] || false
}

@test "modes: all is the default, bookmarks always there; frecent modes are gone" {
  stub_fzf
  run "$FZX" -m dirs
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = all ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *bookmarks* && " ${FZF_ARGS[*]} " != *frecent* ]]
  [[ "$(fzf_bind alt-m)" == *"_cb action mark {+s1}"* ]]
  [[ "$(fzf_bind alt-x)" == *"unmark {+s1}"* ]]
  bookmarks
  run "$FZX" -m dirs:bookmarks
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = bookmarks ]
  FZX_MODE=frecent run "$DIRS/source.sh"
  [ "$status" -eq 2 ]
  [[ "$output" == *"frecent directories are in the recent module"* ]]
}

@test "bookmarks with words: a single match without the picker; all takes them as the query" {
  bookmarks
  stub_fzf
  run "$FZX" -m dirs:bookmarks alpha
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --select-1 --exit-0 "* ]]
  run "$FZX" -m dirs:all alpha
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --query=alpha "* && " ${FZF_ARGS[*]} " != *" --select-1 "* ]]
}

@test "preview: the recent module's (git line, path header, listing); ctrl-o opens the files module" {
  git -C "$T/alpha" init -q -b trunk 2> /dev/null
  run bash -c "'$DIRS/preview.sh' '$T/alpha' 2> /dev/null | sed 's/\x1b\[[0-9;:]*m//g'"
  [ "${lines[0]}" = "git trunk  0 changes" ]
  stub_fzf
  run "$FZX" -m dirs
  [ "$(fzf_bind ctrl-o)" = "ctrl-o:transform:$FZX _cb nav goto files {1}" ]
}

paths() { FZX_MODE="$1" "$DIRS/source.sh" "${@:2}" | cut -f1 | paste -sd' '; }

@test "parents: every directory above this one or --dir's, nearest first; words filter them" {
  cd "$T/beta/deep"
  local want="$T/beta" d="$T/beta"
  while [[ "$d" != / ]]; do d="${d%/*}"; d="${d:-/}"; want+=" $d"; done
  [ "$(paths parents)" = "$want" ]
  cd /
  [ "$(paths parents --dir "$T/beta/deep")" = "$want" ]
  [ "$(paths parents --dir "$T/beta/deep" beta)" = "$T/beta" ]
  [ -z "$(paths parents)" ]
  stub_fzf
  run "$FZX" -m dirs:parents --dir "$T/alpha"
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " != *" --select-1 "* ]]
}

@test "stack: the shell's, handed over or from the last cd's file, in its order; gone directories dropped" {
  [ -z "$(paths stack)" ]
  mkdir -p "$FZX_STATE_DIR/shell"
  printf '%s\n' "$T/beta" "$T/gone" "$T/alpha" > "$FZX_STATE_DIR/shell/dirstack"
  [ "$(paths stack)" = "$T/beta $T/alpha" ]
  FZX_MODE=stack FZX_DIRSTACK="$T/alpha" run bash -c "'$DIRS/source.sh' | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == "$T/alpha"$'\t'*"1  "*alpha ]]
  [ -z "$(FZX_DIRSTACK="" paths stack)" ]
}

@test "named and stack: what zsh writes and passes on" {
  command -v zsh > /dev/null || skip "zsh not installed"
  mkdir -p "$FZX_STATE_DIR/shell"
  printf '#!/bin/sh\nprintf "%%s" "$FZX_DIRSTACK" > "%s/stack"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/fakefzx"
  chmod +x "$BATS_TEST_TMPDIR/fakefzx"
  FZX_ZSH_BIN="$BATS_TEST_TMPDIR/fakefzx" zsh -f -c "
    FZX_ZSH_NO_BIND=1; source '$FZX_REPO/shell/fzx.zsh'
    hash -d al='$T/alpha' be='$T/beta'
    cd '$T'; pushd '$T/alpha' > /dev/null; pushd '$T/beta' > /dev/null
    fzx -m dirs:stack; fzx-shell-dump-file"
  [[ "$(< "$BATS_TEST_TMPDIR/stack")" == "$T/alpha"$'\n'"$T"* ]]
  [[ "$(< "$FZX_STATE_DIR/shell/dirstack")" == "$T/alpha"$'\n'"$T"* ]]
  [ "$(paths named)" = "$T/alpha $T/beta" ]
}

@test "menu: parents, and the stack and named directories once there are some" {
  load_libs log
  source "$DIRS/manifest.sh" || :
  dirs::applicable dirs:parents
  ! dirs::applicable dirs:stack || false
  ! dirs::applicable dirs:named || false
  mkdir -p "$FZX_STATE_DIR/shell"
  printf 'named\tal\t%s\n' "$T/alpha" > "$FZX_STATE_DIR/shell/dump.tsv"
  dirs::applicable dirs:named
}

@test "all: in a session the list kept from last time shows at once; a walk behind it keeps the new one, ctrl-r walks" {
  command -v fd > /dev/null || command -v fdfind > /dev/null || skip "fd not installed"
  export HOME="$T" FZX_PRETTY=0
  load_libs log session
  fzx::session_create dirs "$DIRS"
  fzx::state_set mode all
  ls_all() { "$FZX" _cb source "${1:-}" | cut -f1 | sort | tr '\n' ' '; }
  [ "$(ls_all)" = "$T/alpha $T/beta $T/beta/deep " ]
  mkdir "$T/new"
  # another session: the kept list, though a directory was added
  fzx::session_create dirs "$DIRS"
  fzx::state_set mode all
  [[ "$(ls_all)" != *"$T/new"* ]]
  # what the background walk does
  "$FZX" _cb transform refresh
  grep -q "^$T/new"$'\t' "$FZX_CACHE_DIR"/dirs/all.*[0-9]
  mkdir "$T/newer"
  [[ "$(ls_all)" == *"$T/newer "* ]]
}

@test "all, standalone (fzx rows): the kept list at once, no walk; a stale one is walked again behind it, once" {
  load_libs log config
  source "$DIRS/source.sh" || :
  local file
  fzx::config_load "$DIRS" dirs
  dirs::all_file file
  mkdir -p "${file%/*}"
  printf '%s\t%s\n' "$T/alpha" alpha > "$file"
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\necho walk >> "%s"\nprintf "%%s\\n" "%s/beta/"\n' "$BATS_TEST_TMPDIR/walks" "$T" > "$BATS_TEST_TMPDIR/bin/fd"
  chmod +x "$BATS_TEST_TMPDIR/bin/fd"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH" FZX_PRETTY=0
  FZX_MODE=all run "$DIRS/source.sh"
  [ "$output" = "$T/alpha"$'\talpha' ]
  # stale: the same list now, a walk keeps the new one for the next time (its one walk, counted below, shows the
  # fresh list started none)
  touch -d '-2 hours' "$file"
  FZX_MODE=all run "$DIRS/source.sh"
  [ "$output" = "$T/alpha"$'\talpha' ]
  local i
  for ((i = 0; i < 50; i++)); do grep -q beta "$file" 2> /dev/null && break; sleep 0.1; done
  [ "$(wc -l < "$BATS_TEST_TMPDIR/walks")" -eq 1 ]
  grep -q "^$T/beta"$'\t' "$file"
  [ -z "$(compgen -G "$file.walk.*")" ]
}

@test "all, standalone, nothing kept: one walk, detached, kept even when fzx rows' timeout stops the first call" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  # a walk slower than the rows timeout
  printf '#!/bin/sh\necho walk >> "%s"\nsleep 3\nprintf "%%s\\n" "%s/beta/"\n' "$BATS_TEST_TMPDIR/walks" "$T" > "$BATS_TEST_TMPDIR/bin/fd"
  chmod +x "$BATS_TEST_TMPDIR/bin/fd"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH" FZX_PRETTY=0
  rm -rf "$FZX_CACHE_DIR/dirs"
  FZX_ROWS_TIMEOUT=1 run "$FZX" rows dirs
  [ "$status" -eq 124 ]
  # the walk goes on, and the next call has its list at once
  local i
  for ((i = 0; i < 100; i++)); do compgen -G "$FZX_CACHE_DIR/dirs/all.*[0-9]" > /dev/null && break; sleep 0.1; done
  run "$FZX" rows dirs
  [ "$status" -eq 0 ]
  [[ "$output" == "$T/beta"$'\t'* ]]
  [ "$(wc -l < "$BATS_TEST_TMPDIR/walks")" -eq 1 ]
}

@test "bookmarks: names longer than 7 widen the column for every row; past 24 they are cut" {
  mkdir -p "$FZX_CONFIG_DIR/modules/dirs"
  echo "FZX_DIRS_BOOKMARKS=([b]='$T/beta' [projects]='$T/alpha' [an-extremely-long-bookmark-name]='$T/beta/deep')" > "$FZX_CONFIG_DIR/modules/dirs/config.sh"
  FZX_PRETTY=0 FZX_MODE=bookmarks run bash -c "'$DIRS/source.sh' | sed 's/\x1b\[[0-9;:]*m//g' | cut -f2"
  [ "${#lines[@]}" -eq 3 ]
  # the path starts in one column on every row: 24 for the name, two spaces
  local l
  for l in "${lines[@]}"; do [ "${l:26:1}" = "~" ] || [ "${l:26:1}" = / ] || { echo "$l"; return 1; }; done
  [[ "$output" == *"an-extremely-long-bookm…  "* ]]
  [[ "$output" == *"                b  "* ]]
}

@test "bookmarks: ~ stands for the home directory, not for one whose name starts like it" {
  bookmarks
  HOME="$T/al" FZX_MODE=bookmarks run bash -c "'$DIRS/source.sh' | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "${lines[0]}" == *"$T/alpha" ]]
  HOME="$T/beta" FZX_MODE=bookmarks run bash -c "'$DIRS/source.sh' | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "${lines[1]}" == *'  ~' ]]
}

@test "all: a home without directories says so, in a session and on its own" {
  command -v fd > /dev/null || command -v fdfind > /dev/null || skip "fd not installed"
  export HOME="$BATS_TEST_TMPDIR/bare" FZX_PRETTY=0
  mkdir -p "$HOME"
  FZX_MODE=all run "$DIRS/source.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == $'\t'*"no directories under ~"* ]]
  load_libs log session
  fzx::session_create dirs "$DIRS"
  fzx::state_set mode all
  run "$FZX" _cb source
  [[ "$output" == $'\t'*"no directories under ~"* ]]
}

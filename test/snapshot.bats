#!/usr/bin/env bats
# the fzx module's history and the snapshots behind it (lib/snapshot.sh): what a screen copies as it is left, the
# entry a tree leaves when it ends, the list, opening an entry again and `fzx --resume` with no session

load test_helper

FZM="$(readlink -f "$BATS_TEST_DIRNAME/../modules/fzx")"
COUNTER="$BATS_TEST_DIRNAME/fixtures/modules/counter"

setup() {
  setup_fzx
  export NO_COLOR=1 FZX_ICONS=none FZX_SNAPSHOTS=1
  stub_fzf
  SNAPS="$FZX_STATE_DIR/snapshots"
}

# snap_screen <sid> <at> [n]: the files a screen's leaving key writes (snap_binds), as fzf would write them
snap_screen() {
  local d="$FZX_RUNTIME_DIR/sessions/$1/snap"
  mkdir -p "$d"
  printf 'b\tbee\nc\tsea\n' > "$d/sel"
  printf 'c\tsea\n' > "$d/cur"
  printf 'qq' > "$d/q"
  printf '%s' "${3:-2}" > "$d/n"
  printf '%s\n' "$2" > "$d/at"
}

# entry <name> <module> <mode> <at> [sel lines] [cur line] [n]: a history entry made by hand
entry() {
  local d="$SNAPS/$1"
  mkdir -p "$d/state"
  printf '%s' "$2" > "$d/module"
  printf '%s' "$3" > "$d/state/mode"
  printf '%s' "$4" > "$d/at"
  printf '%s' "$PWD" > "$d/cwd"
  printf '1' > "$d/id_nth"
  printf '%s' "${5:-}" > "$d/sel"
  printf '%s' "${6:-}" > "$d/cur"
  printf '%s' "${7:-0}" > "$d/n"
  : > "$d/args"
}

@test "lib keeps the hook names free: no fzx::<hook> function but the fzx module's" {
  local hook bad=()
  for hook in opts source preview action transform manifest applicable summary summary_global start_mode \
    mode_titles stdin_rows refresh detect debug; do
    grep -qE "^fzx::$hook\(\)" "$FZX_REPO"/lib/*.sh "$FZX_REPO/bin/fzx" && bad+=("$hook")
  done
  [ "${#bad[@]}" -eq 0 ] || { printf 'lib defines fzx::%s\n' "${bad[@]}"; return 1; }
}

@test "a module's actions.sh and preview.sh load lib/core.sh when run on their own (fzx::pause, fzx::in_session)" {
  local f bad=()
  for f in "$FZX_REPO"/modules/*/actions.sh "$FZX_REPO"/modules/*/preview.sh; do
    awk '/BASH_SOURCE\[0\]}" == "\$0"/ { p = 1 } p && /lib\/core\.sh/ { found = 1 } END { exit !found }' "$f" ||
      bad+=("${f#"$FZX_REPO"/}")
  done
  [ "${#bad[@]}" -eq 0 ] || { printf '%s\n' "${bad[@]}"; return 1; }
}

@test "a module's scripts define each <module>::fn once (the last one sourced would win, per entry point)" {
  local d dup=""
  for d in "$FZX_REPO"/modules/*/; do
    dup+="$(grep -hoE '^[A-Za-z0-9_]+::[A-Za-z0-9_]+\(\)' "$d"*.sh | sort | uniq -d | sed "s|^|${d#"$FZX_REPO"/}: |")"
  done
  [ -z "$dup" ] || { printf '%s\n' "$dup"; return 1; }
}

@test "binds: the keys that leave a screen copy it first; escape's untrack-current stays first; none on menus or with FZX_SNAPSHOTS=0" {
  run "$FZX" -m counter
  [ "$status" -eq 0 ]
  local sid
  sid="$(< "$BATS_TEST_TMPDIR/fzf.session")"
  [[ "$(fzf_bind enter)" == "enter:execute-silent(d=$FZX_RUNTIME_DIR/sessions/$sid/snap; cp -- {+f} \$d/sel"*")+accept" ]]
  [[ "$(fzf_bind esc)" == "esc:execute-silent(d="*")+abort" ]]
  [[ "$(fzf_bind 'ctrl-\')" == *"execute-silent(d="*"_cb nav goto actions"* ]]
  [[ "$(fzf_bind alt-o)" == "alt-o:execute-silent(d="* ]]
  [[ "$(fzf_bind ctrl-r)" != *execute-silent* ]]
  # a child screen's escape goes back: untrack-current, then the copy
  load_libs log session
  fzx::session_create counter "$COUNTER"
  fzx::session_create_child counter "$COUNTER"
  FZX_SESSION="$FZX_SESSION" run "$FZX" --resume "$FZX_SESSION"
  [[ "$(fzf_bind esc)" == "esc:untrack-current+execute-silent(d="*")+transform:"*"nav escape"* ]] ||
    [[ "$(fzf_bind esc)" == "esc:execute-silent(d="*")+transform:"*"nav escape"* ]]
  run "$FZX" -m menu
  [[ "$(fzf_bind esc)" != *execute-silent* ]]
  FZX_SNAPSHOTS=0 run "$FZX" -m counter
  [[ "$(fzf_bind esc)" == "esc:abort" ]]
  # a comma list: every key in it copies first
  mkdir -p "$FZX_CONFIG_DIR"
  printf 'FZX_KEYS[escape]="esc,ctrl-g"\n' >> "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" -m counter
  [[ "$(fzf_bind esc)" == "esc:execute-silent(d="*")+abort" ]]
  [[ "$(fzf_bind ctrl-g)" == "ctrl-g:execute-silent(d="*")+abort" ]]
}

@test "save: a tree's newest screen that is not a menu, its state less the running screen's; menus and other trees ignored" {
  load_libs log session snapshot
  fzx::session_create counter "$COUNTER" arg1
  local root="$FZX_SESSION"
  fzx::state_set mode two
  fzx::state_set toggles alpha
  fzx::state_set bg_pgid 123
  fzx::state_set placement popup
  snap_screen "$root" 1000
  # a newer screen of the tree, the actions menu: not it
  fzx::session_create_child actions "$FZX_REPO/modules/actions"
  snap_screen "$FZX_SESSION" 3000
  # another tree's newer screen: not it either
  fzx::session_create counter "$COUNTER"
  snap_screen "$FZX_SESSION" 5000
  fzx::snap_save "$root"
  [ -d "$SNAPS/$root" ]
  [ "$(< "$SNAPS/$root/module")" = counter ]
  [ "$(< "$SNAPS/$root/at")" = 1000 ]
  [ "$(< "$SNAPS/$root/state/mode")" = two ]
  [ "$(< "$SNAPS/$root/state/toggles")" = alpha ]
  [ "$(< "$SNAPS/$root/state/placement")" = popup ]
  [ ! -e "$SNAPS/$root/state/bg_pgid" ]
  [ "$(tr '\0' ' ' < "$SNAPS/$root/args")" = "arg1 " ]
  [ "$(< "$SNAPS/$root/n")" = 2 ]
  # nothing left: an earlier entry stays as it is
  rm -rf "$FZX_RUNTIME_DIR/sessions/$root/snap"
  fzx::snap_save "$root"
  [ "$(< "$SNAPS/$root/at")" = 1000 ]
}

@test "an entry keeps neither the --to pane nor its tree's hooks; one that has them (an older fzx's) does not give them" {
  load_libs log session snapshot
  local f sid
  entry old counter two 3
  fzx::session_create counter "$COUNTER"
  sid="$FZX_SESSION"
  for f in output_pane output_loop output_auto resize_hook float_pane float_geometry parent_select; do
    printf '%%9' > "$SNAPS/old/state/$f"
    printf '%%9' > "$FZX_SESSION_DIR/state/$f"
  done
  printf 'name' > "$FZX_SESSION_DIR/state/sort"
  fzx::_snap_write "$FZX_SESSION_DIR" new 5 "$FZX_SESSION_DIR/state"
  [ "$(ls "$SNAPS/new/state")" = sort ]
  # opened, the running tree's own target stays
  printf '%%2' > "$FZX_SESSION_DIR/state/output_pane"
  rm "$FZX_SESSION_DIR/state/"{output_loop,output_auto,resize_hook,float_pane,float_geometry,parent_select}
  fzx::snap_apply old
  [ "$(< "$FZX_SESSION_DIR/state/output_pane")" = %2 ]
  [ "$(< "$FZX_SESSION_DIR/state/mode")" = two ]
  [ ! -e "$FZX_SESSION_DIR/state/output_loop" ] && [ ! -e "$FZX_SESSION_DIR/state/resize_hook" ] || false
  [ ! -e "$FZX_SESSION_DIR/state/float_pane" ] && [ ! -e "$FZX_SESSION_DIR/state/parent_select" ] || false
}

@test "save: only FZX_SNAPSHOT_MAX entries stay, the newest; FZX_SNAPSHOTS=0 saves none" {
  load_libs log session snapshot
  local i
  for i in 1 2 3 4; do entry "e$i" counter one "$i"; done
  fzx::session_create counter "$COUNTER"
  snap_screen "$FZX_SESSION" 10
  FZX_SNAPSHOT_MAX=3 fzx::snap_save "$FZX_SESSION"
  [ "$(command ls "$SNAPS" | sort | tr '\n' ' ')" = "$FZX_SESSION e3 e4 " ] || [ "$(command ls "$SNAPS" | wc -l)" -eq 3 ]
  local entries
  fzx::snap_entries entries
  [ "${entries[0]}" = "$FZX_SESSION" ] && [ "${entries[1]}" = e4 ] || false
  fzx::session_create counter "$COUNTER"
  snap_screen "$FZX_SESSION" 20
  FZX_SNAPSHOTS=0 fzx::snap_save "$FZX_SESSION"
  [ ! -e "$SNAPS/$FZX_SESSION" ]
}

@test "restore: the selected items selected and the cursor put back by their id fields, once; items gone noted" {
  load_libs log session snapshot
  entry e1 counter one 1 $'b\tbee\nz\tgone\n' $'c\tsea\n' 2
  fzx::session_create counter "$COUNTER"
  fzx::snap_apply e1
  [ "$(< "$FZX_SESSION_DIR/state/restore")" = e1 ]
  [ "$(< "$FZX_SESSION_DIR/state/mode")" = one ]
  # the list now: rows moved, their display changed (ids kept), one of the selected gone
  printf 'a\talpha\nc\tSEA\nb\tBEE\n' > "$BATS_TEST_TMPDIR/list"
  run fzx::snap_restore "$BATS_TEST_TMPDIR/list"
  [[ "$output" == "pos(3)+select+pos(2)+change-footer"*"1 of the selected items are no longer in the list"* ]]
  [ ! -e "$FZX_SESSION_DIR/state/restore" ]
  # once
  run fzx::snap_restore "$BATS_TEST_TMPDIR/list"
  [ -z "$output" ]
  # none selected (n 0): the cursor alone
  entry e2 counter one 2 $'b\tbee\n' $'b\tbee\n' 0
  fzx::snap_apply e2
  run fzx::snap_restore "$BATS_TEST_TMPDIR/list"
  [ "$output" = "pos(3)" ]
}

@test "restore: bound on the first load only while one is pending" {
  load_libs log session snapshot
  entry e1 counter two 1
  fzx::session_create counter "$COUNTER"
  fzx::snap_apply e1
  run "$FZX" --resume "$FZX_SESSION"
  [[ "$(fzf_binds load)" == *"load:+transform("*"_cb snapshot restore {*f})"* ]]
  rm "$FZX_SESSION_DIR/state/restore"
  run "$FZX" --resume "$FZX_SESSION"
  [[ "$(fzf_binds load)" != *"snapshot restore"* ]]
}

@test "--resume with no session opens the newest entry, in its directory; a NAME that is an entry opens that; none: an error" {
  unset FZX_SESSION
  run "$FZX" --resume --dry-run
  [ "$status" -eq 2 ]
  [[ "$output" == *"no history entry yet"* ]]
  mkdir -p "$BATS_TEST_TMPDIR/there"
  entry old counter one 1
  entry new counter two 2
  printf '%s' "$BATS_TEST_TMPDIR/there" > "$SNAPS/new/cwd"
  printf 'x\0y z\0' > "$SNAPS/new/args"
  STUB_FZF_RUN='pwd > "$BATS_TEST_TMPDIR/fzf.pwd"; cp "$FZX_SESSION_DIR/meta/args" "$BATS_TEST_TMPDIR/fzf.margs"; ls "$FZX_SESSION_DIR/state" > "$BATS_TEST_TMPDIR/fzf.state"' \
    run "$FZX" --resume
  [ "$status" -eq 0 ]
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = two ]
  [ "$(< "$BATS_TEST_TMPDIR/fzf.pwd")" = "$BATS_TEST_TMPDIR/there" ]
  [ "$(tr '\0' '|' < "$BATS_TEST_TMPDIR/fzf.margs")" = "x|y z|" ]
  grep -qx restore "$BATS_TEST_TMPDIR/fzf.state"
  run "$FZX" --resume old
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = one ]
  run "$FZX" --resume nosuch
  [ "$status" -eq 2 ]
  [[ "$output" == *"no such session: nosuch"* ]]
}

@test "history source and preview: newest first, module:mode, age, directory, selection, query, cursor item" {
  entry e1 counter one 1000 $'b\tbee\n' $'c\tsea\n' 1
  entry e2 ps user 2000
  printf 'needle' > "$SNAPS/e2/q"
  printf 'cpu' > "$SNAPS/e2/state/sort"
  run "$FZM/source.sh"
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == $'e2\tps:user '*"q: needle" ]]
  [[ "${lines[1]}" == $'e1\tcounter:one '*"[1 selected]"*"> sea" ]]
  run "$FZM/preview.sh" e1
  [ "${lines[0]}" = counter:one ]
  [[ "$output" == *"cursor"*"sea"*"selected (1)"*"bee"* ]]
  run "$FZM/preview.sh" e2
  [[ "$output" == *"query      needle"* && "$output" == *"sort       cpu"* && "$output" == *"placement  inline"* ]]
  run "$FZM/preview.sh" nosuch
  [ "$output" = "history entry nosuch is gone" ]
}

@test "history rows: a multibyte item is cut by characters, never mid-character; names and directories pad by characters" {
  local cjk="" cut="" i
  for ((i = 0; i < 70; i++)); do cjk+="日"; done
  for ((i = 0; i < 60; i++)); do cut+="日"; done
  entry e1 counter 日本 1000 "" $'x\t\e[31m'"$cjk"$'\e[0m\n'
  entry e2 counter one 2000
  # the C locale, where bash counts bytes
  LC_ALL=C run "$FZM/source.sh"
  [ "$status" -eq 0 ]
  local new="${lines[0]}" old="${lines[1]}"
  # valid UTF-8, the escapes gone, 60 characters of the item kept
  iconv -f UTF-8 -t UTF-8 <<< "$old" > /dev/null
  [[ "$old" != *$'\e['* ]]
  [[ "$old" == *"> $cut" ]]
  # the directory starts in the same column on both rows (after the age's "d  ")
  [ "$(col_of "$new" "d  ")" = "$(col_of "$old" "d  ")" ]
}

# col_of <line> <text>: the character column where the text first starts in the line
col_of() { LC_ALL=C.UTF-8 awk -v t="$2" '{ print index($0, t) }' <<< "$1"; }

@test "history: enter opens an entry as a screen of the list, its state applied; delete removes entries" {
  load_libs log session
  entry e1 counter two 1 $'b\tbee\n' $'c\tsea\n' 1
  printf 'alpha' > "$SNAPS/e1/state/toggles"
  fzx::session_create fzx "$FZM"
  fzx::state_set mode history
  run "$FZX" _cb transform open e1
  [[ "$output" == "become:$FZX --resume "*" -m :two" ]]
  local child="${output% -m*}"
  child="${child##* }"
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$child/meta/parent")" = "$FZX_SESSION" ]
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$child/state/toggles")" = alpha ]
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$child/state/restore")" = e1 ]
  run "$FZX" _cb transform open nosuch
  [ "$output" = bell ]
  # a directory that is gone: a note, nothing opened
  printf '/nonexistent/dir' > "$SNAPS/e1/cwd"
  run "$FZX" _cb transform open e1
  [[ "$output" == change-footer*"its directory is gone"* ]]
  entry e2 counter one 2
  run "$FZM/actions.sh" delete e1 ../x e2
  [ ! -e "$SNAPS/e1" ] && [ ! -e "$SNAPS/e2" ] || false
}

@test "menu: listed once there is an entry, with the count and the newest's age" {
  load_libs log config menu
  source "$FZM/manifest.sh"
  run fzx::applicable fzx:history
  [ "$status" -eq 1 ]
  entry e1 counter one "$(($(date +%s) * 1000 - 7200000))"
  fzx::applicable fzx:history
  run fzx::summary fzx:history
  [ "$output" = "1 entries, the newest 2h ago" ]
}

@test "under fzx: a run left by escape leaves its entry, and fzx --resume opens it with the selection" {
  STUB_FZF_RUN='d="$FZX_SESSION_DIR/snap"; [ -d "$d" ] && { printf "b\tbee\n" > "$d/sel"; printf 1 > "$d/n"; printf "%s\n" 5000 > "$d/at"; }; exit 130' \
    run "$FZX" -m counter:two
  [ "$status" -eq 130 ]
  local e
  e="$(command ls "$SNAPS")"
  [ -n "$e" ] && [ "$(< "$SNAPS/$e/state/mode")" = two ] && [ "$(< "$SNAPS/$e/at")" = 5000 ] || false
  [ ! -d "$FZX_RUNTIME_DIR/sessions/$e" ]
  STUB_FZF_RUN='cp "$FZX_SESSION_DIR/state/restore" "$BATS_TEST_TMPDIR/fzf.restore"' run "$FZX" --resume
  [ "$(< "$BATS_TEST_TMPDIR/fzf.restore")" = "$e" ]
  [ "$(< "$BATS_TEST_TMPDIR/fzf.mode")" = two ]
}

@test "history rows: module icon colors in single or double quotes, or none, with a comment after" {
  mkdir -p "$FZX_CONFIG_DIR/modules/tmux" "$FZX_CONFIG_DIR/modules/git"
  printf "FZX_COLORS[tmux_icon]='1;31' # mine\n" > "$FZX_CONFIG_DIR/modules/tmux/config.sh"
  printf 'FZX_ICON=X\nFZX_COLORS[git_icon]=1;32\n' > "$FZX_CONFIG_DIR/modules/git/config.sh"
  FZX_ICONS=nerd run bash -c 'source "$1/lib/core.sh"; source "$1/modules/fzx/source.sh" || :; declare -A m; fzx::_fm_icons m
    printf "%s\n" "${m[tmux]}" "${m[git]}"' _ "$FZX_REPO"
  [[ "${lines[0]}" == $'\e[1;31m'* && "${lines[0]}" != *"'"* ]]
  [ "${lines[1]}" = $'\e[1;32mX\e[0m' ]
}

@test "position: an entry's place as fzx:history lists it (1 the newest); a screen opened from one is marked with it" {
  load_libs log session snapshot
  entry a counter one 3
  entry b counter one 1
  entry c counter one 2
  local p
  fzx::snap_position a p && [ "$p" = 1/3 ]
  fzx::snap_position b p && [ "$p" = 3/3 ]
  ! fzx::snap_position nosuch p || false
  fzx::session_create counter "$COUNTER"
  fzx::snap_mark c
  [ "$(< "$FZX_SESSION_DIR/meta/history_entry")" = c ]
  [ "$(< "$FZX_SESSION_DIR/meta/history_pos")" = 2/3 ]
}

@test "header: a screen opened from an entry starts it with its place, dim, in either header position; others do not" {
  entry a counter one 2
  entry b counter one 1
  run "$FZX" -m counter --dry-run
  [[ "$output" != *"1/2"* ]]
  load_libs log session snapshot
  FZX_COLORS=([history_pos]="2;37")
  fzx::session_create counter "$COUNTER"
  fzx::snap_mark b
  local pre
  fzx::require opts components
  fzx::history_prefix pre
  [ "$pre" = $'\e[2;37m2/2\e[0m ' ]
  FZX_OPTS=(--header=hello)
  fzx::_component_place
  [[ " ${FZX_OPTS[*]} " == *" --header="$'\e[2;37m2/2\e[0m hello '* ]]
  FZX_HEADER_POSITION=header FZX_OPTS=(--header=hello)
  fzx::_component_place
  [[ "${FZX_OPTS[-1]}" == --header=$'\e[2;37m2/2\e[0m '* && "${FZX_OPTS[-1]}" == *hello ]]
}

@test "keys: the history key everywhere but fzx itself; the step keys only on a screen opened from an entry, copying it first" {
  entry a counter one 1
  run "$FZX" -m counter --dry-run
  [[ "$output" == *"alt-H:"*"nav goto fzx:history"* ]]
  [[ "$output" != *"alt-<:"* && "$output" != *"alt->:"* ]]
  run "$FZX" -m fzx:history --dry-run
  [[ "$output" != *"alt-H:"* ]]
  FZX_SESSION="" run "$FZX" --resume a --dry-run
  [[ "$output" == *"alt-<:execute-silent(d="*"snapshot step older"* ]]
  [[ "$output" == *"alt->:execute-silent(d="*"snapshot step newer"* ]]
}

@test "step: the older and newer entries in place, under the same parent; a bell at either end" {
  load_libs log session
  entry e1 counter one 3
  entry e2 counter two 2
  entry e3 counter one 1
  fzx::session_create fzx "$FZM"
  local list="$FZX_SESSION" child
  fzx::state_set mode history
  run "$FZX" _cb transform open e2
  child="${output% -m*}" child="${child##* }"
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$child/meta/history_pos")" = 2/3 ]
  FZX_SESSION="$child" run "$FZX" _cb snapshot step older
  [[ "$output" == "become:$FZX --resume "* ]]
  local older="${output% -m*}" && older="${older##* }"
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$older/meta/history_entry")" = e3 ]
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$older/meta/history_pos")" = 3/3 ]
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$older/meta/parent")" = "$list" ]
  FZX_SESSION="$older" run "$FZX" _cb snapshot step older
  [ "$output" = bell ]
  FZX_SESSION="$child" run "$FZX" _cb snapshot step newer
  [[ "$output" == *" -m :one" ]]
  local newer="${output% -m*}" && newer="${newer##* }"
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$newer/meta/history_pos")" = 1/3 ]
  FZX_SESSION="$newer" run "$FZX" _cb snapshot step newer
  [ "$output" = bell ]
  # a screen not opened from the history
  FZX_SESSION="$list" run "$FZX" _cb snapshot step older
  [ "$output" = bell ]
}

@test "save: a screen opened from an entry writes back into it, keeping its time and place; nothing new is added" {
  load_libs log session snapshot
  entry e1 counter one 5
  entry e2 counter one 3
  fzx::session_create fzx "$FZM"
  local root="$FZX_SESSION"
  fzx::session_create_child counter "$COUNTER"
  fzx::snap_mark e2
  fzx::state_set mode two
  snap_screen "$FZX_SESSION" 9000
  fzx::snap_save "$root"
  [ "$(ls "$SNAPS" | tr '\n' ' ')" = "e1 e2 " ]
  [ "$(< "$SNAPS/e2/at")" = 3 ]
  [ "$(< "$SNAPS/e2/state/mode")" = two ]
  [ "$(< "$SNAPS/e2/q")" = qq ]
  # a screen of the tree not from the history still makes the tree's own entry
  fzx::session_attach "$root"
  fzx::session_create_child counter "$COUNTER"
  snap_screen "$FZX_SESSION" 8000
  fzx::snap_save "$root"
  [ "$(< "$SNAPS/$root/at")" = 8000 ]
  [ "$(< "$SNAPS/e2/at")" = 3 ]
}

@test "a private module's entry keeps no rows and no query, and takes them out of its older entries" {
  load_libs log session snapshot
  entry old counter "" 500 $'secret\n' $'secret\n' 1
  printf 'hidden' > "$SNAPS/old/state/query"
  entry other ps "" 400 $'kept\n'
  fzx::session_create counter "$COUNTER"
  : > "$FZX_SESSION_DIR/meta/private"
  snap_screen "$FZX_SESSION" 1000
  fzx::snap_save "$FZX_SESSION"
  [ -d "$SNAPS/$FZX_SESSION" ]
  ! grep -rlE 'bee|sea|qq|secret|hidden' "$SNAPS" || false
  [ "$(< "$SNAPS/other/sel")" = kept ]
}

@test "history source: an entry with an empty time is listed without an age, and so are the others" {
  entry e1 counter one 1000
  entry e2 ps user ""
  run --separate-stderr "$FZM/source.sh"
  [ "${#lines[@]}" -eq 2 ]
  [ -z "$stderr" ]
}

@test "marks: rows marked as a screen is left for a menu or a placement are marked again in the same mode, once" {
  load_libs log session snapshot nav
  fzx::session_create counter "$COUNTER"
  fzx::state_set mode two
  fzx::meta_set id_nth 1
  snap_screen "$FZX_SESSION" "$(date +%s%3N)" 2
  FZF_SELECT_COUNT=2 fzx::snap_marks
  [ "$(< "$FZX_SESSION_DIR/state/marks")" = two ]
  run "$FZX" --resume "$FZX_SESSION"
  [[ "$(fzf_binds load)" == *"_cb snapshot restore {*f})"* ]]
  # (the stubbed fzf's run took them)
  fzx::meta_set id_nth 1
  FZF_SELECT_COUNT=2 fzx::snap_marks
  printf 'a\talpha\nc\tSEA\nb\tBEE\n' > "$BATS_TEST_TMPDIR/list"
  run fzx::snap_restore "$BATS_TEST_TMPDIR/list"
  [ "$output" = "pos(2)+select+pos(3)+select+pos(2)" ]
  run fzx::snap_restore "$BATS_TEST_TMPDIR/list"
  [ -z "$output" ]
  # one gone: said only where a query may hide it
  printf 'c\tsea\n' > "$BATS_TEST_TMPDIR/list"
  FZF_SELECT_COUNT=2 fzx::snap_marks
  run fzx::snap_restore "$BATS_TEST_TMPDIR/list"
  [ "$output" = "pos(1)+select+pos(1)" ]
  FZF_SELECT_COUNT=2 fzx::snap_marks
  FZF_QUERY=s run fzx::snap_restore "$BATS_TEST_TMPDIR/list"
  [[ "$output" == *"1 of the selected items are not in this list"* ]]
  # another mode
  FZF_SELECT_COUNT=2 fzx::snap_marks
  run "$FZX" --resume "$FZX_SESSION" -m :one
  [[ "$(fzf_binds load)" != *"snapshot restore"* ]]
  [ ! -e "$FZX_SESSION_DIR/state/marks" ]
}

@test "marks: none without a selection, from an older key press, of items that span lines, or after an action's restart" {
  load_libs log session snapshot nav
  fzx::session_create counter "$COUNTER"
  local now m="$FZX_SESSION_DIR/state/marks"
  now="$(date +%s%3N)"
  snap_screen "$FZX_SESSION" "$now" 2
  FZF_SELECT_COUNT=0 fzx::snap_marks
  [ ! -e "$m" ]
  FZF_SELECT_COUNT=1 fzx::snap_marks
  [ ! -e "$m" ]
  snap_screen "$FZX_SESSION" "$((now - 9000))" 2
  FZF_SELECT_COUNT=2 fzx::snap_marks
  [ ! -e "$m" ]
  snap_screen "$FZX_SESSION" "$(date +%s%3N)" 2
  fzx::meta_set read0 1
  FZF_SELECT_COUNT=2 fzx::snap_marks
  [ ! -e "$m" ]
  fzx::meta_set read0 0
  FZX_SESSION="$FZX_SESSION" FZF_SELECT_COUNT=2 run "$FZX" _cb nav restart
  [[ "$output" == *become* ]]
  [ ! -e "$m" ]
}

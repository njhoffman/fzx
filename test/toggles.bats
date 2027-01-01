#!/usr/bin/env bats
# toggles and sort: defaults, session state, cache keys, the toggle/sort callbacks and their keys

load test_helper

setup() {
  setup_fzx
  stub_fzf
  # counter gets toggles and sort keys through the user's override table
  mkdir -p "$FZX_CONFIG_DIR/modules/counter"
  cat > "$FZX_CONFIG_DIR/modules/counter/components.tsv" << 'EOF2'
toggle  hidden  alt-h  show hidden things  -
toggle  big     -      big ones too        on
toggle  slow    alt-s  slow listing        restart
sort    name    -      by name             -
sort    size    f5     by size             default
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

@test "launch resolves the defaults into state and exports them" {
  STUB_FZF_RUN='echo "$FZX_TOGGLES|$FZX_SORT" > "$BATS_TEST_TMPDIR/env"' run "$FZX" --keep -m counter
  [ "$(< "$BATS_TEST_TMPDIR/env")" = "big|size" ]
  local dir
  dir="$(session_dirs)"
  [ "$(< "$dir/state/toggles")" = big ]
  [ "$(< "$dir/state/sort")" = size ]
}

@test "the source sees toggles and sort; each combination has its own cache" {
  kept
  FZX_SESSION="$SID" "$FZX" _cb load > /dev/null
  [ -f "$DIR/data/one+big@size" ]
  FZX_SESSION="$SID" "$FZX" _cb toggle hidden > /dev/null
  FZX_SESSION="$SID" "$FZX" _cb load > /dev/null
  [ -f "$DIR/data/one+hidden,big@size" ]  # table order: the same view however it was reached
  [ "$(< "$COUNTER_FILE")" = 2 ]
  FZX_SESSION="$SID" "$FZX" _cb toggle hidden > /dev/null
  FZX_SESSION="$SID" "$FZX" _cb load > /dev/null
  [ "$(< "$COUNTER_FILE")" = 2 ]
}

@test "toggle flips in place: new footer, reload; unknown toggles fail with 2" {
  kept
  FZX_SESSION="$SID" run "$FZX" _cb toggle big
  [[ "$output" == "change-border-label( counter:one )+change-footer("*")+reload($FZX _cb load)" ]]
  [ "$(< "$DIR/state/toggles")" = "" ]
  FZX_SESSION="$SID" run "$FZX" _cb toggle hidden
  [ "$(< "$DIR/state/toggles")" = hidden ]
  FZX_SESSION="$SID" run "$FZX" _cb toggle nope
  [ "$status" -eq 2 ]
}

@test "a toggle with several values: starts at on=, its key goes through them and off; the view and the footer have the value" {
  printf 'toggle\tshade\t-\thow dark\tvalues=light+mid+dark-er,on=mid\n' >> "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  kept
  [ "$(< "$DIR/state/toggles")" = "big shade=mid" ]
  FZX_SESSION="$SID" "$FZX" _cb load > /dev/null
  [ -f "$DIR/data/one+big,shade=mid@size" ]
  FZX_SESSION="$SID" run "$FZX" _cb toggle shade
  [[ "$output" == *"shade:dark-er"* ]]
  [ "$(< "$DIR/state/toggles")" = "big shade=dark-er" ]
  FZX_SESSION="$SID" run "$FZX" _cb toggle shade
  [ "$(< "$DIR/state/toggles")" = big ]
  # a click on it in the footer, off and then at a value
  local want
  for want in light mid; do
    FZX_SESSION="$SID" FZF_CLICK_FOOTER_WORD="$([[ "$want" == light ]] && echo shade || echo shade:light)" FZF_CLICK_FOOTER_COLUMN=1 \
      run "$FZX" _cb click
    [ "$(< "$DIR/state/toggles")" = "big shade=$want" ]
  done
  # bare: the value alone, and a click on it
  sed -i 's/,on=mid/,on=mid,bare/' "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  rm -rf "$FZX_RUNTIME_DIR/sessions"
  unset FZX_TOGGLES FZX_SESSION FZX_SESSION_DIR
  kept
  FZX_SESSION="$SID" FZF_CLICK_FOOTER_WORD=mid FZF_CLICK_FOOTER_COLUMN=1 run "$FZX" _cb click
  [[ "$output" == *"dark-er"* && "$output" != *"shade"* ]]
  [ "$(< "$DIR/state/toggles")" = "big shade=dark-er" ]
  sed -i 's/,bare//' "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  # without on=, or on alone: off, or the first value
  sed -i 's/,on=mid/,on/' "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  unset FZX_TOGGLES FZX_SESSION FZX_SESSION_DIR
  FZX_MODULE=counter FZX_MODULE_DIR="$FZX_ROOT/modules/counter"
  load_libs log config components
  fzx::comp_load "$DIR" counter
  fzx::comp_current
  [[ " $FZX_TOGGLES " == *" shade=light "* ]]
}

@test "a toggle flagged restart restarts fzf" {
  kept
  FZX_SESSION="$SID" FZF_QUERY=q run "$FZX" _cb toggle slow
  [ "$output" = "become:$FZX --resume $SID" ]
  [ "$(< "$DIR/state/toggles")" = "big slow" ]
  [ "$(< "$DIR/state/query")" = q ]
}

@test "sort next/prev wrap, a name selects; unknown names fail with 2" {
  kept
  FZX_SESSION="$SID" "$FZX" _cb sort next > /dev/null
  [ "$(< "$DIR/state/sort")" = name ]
  FZX_SESSION="$SID" "$FZX" _cb sort prev > /dev/null
  [ "$(< "$DIR/state/sort")" = size ]
  FZX_SESSION="$SID" "$FZX" _cb sort name > /dev/null
  [ "$(< "$DIR/state/sort")" = name ]
  FZX_SESSION="$SID" run "$FZX" _cb sort nope
  [ "$status" -eq 2 ]
  [ "$(< "$DIR/state/sort")" = name ]
}

@test "keys: toggle rows with a key, f11/f12 (and ctrl-_) for sort, a sort row's own key" {
  run "$FZX" -m counter
  [ "$(fzf_bind alt-h)" = "alt-h:transform:$FZX _cb toggle hidden" ]
  [ "$(fzf_bind f12)" = "f12:transform:$FZX _cb sort next" ]
  [ "$(fzf_bind ctrl-_)" = "ctrl-_:transform:$FZX _cb sort next" ]
  [ "$(fzf_bind f11)" = "f11:transform:$FZX _cb sort prev" ]
  [ "$(fzf_bind f5)" = "f5:transform:$FZX _cb sort size" ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --footer="*hidden*big*slow*size* ]]
}

@test "digit keys: alt-N by place, one binding when it is the toggle's own key, skipped when taken" {
  cat > "$FZX_CONFIG_DIR/modules/counter/components.tsv" << 'EOF2'
toggle  a  -      first          -
toggle  b  alt-2  second         -
toggle  c  -      third          -
toggle  d  alt-3  fourth (alt-3)  -
EOF2
  run "$FZX" -m counter
  [ "$(fzf_bind alt-1)" = "alt-1:transform:$FZX _cb toggle +1" ]
  [ "$(fzf_bind alt-2)" = "alt-2:transform:$FZX _cb toggle b" ]
  # alt-3 is d's own key, so c gets none and alt-4 (d's place) still goes to d
  [ "$(fzf_bind alt-3)" = "alt-3:transform:$FZX _cb toggle d" ]
  [ "$(fzf_bind alt-4)" = "alt-4:transform:$FZX _cb toggle +4" ]
  read_fzf_args
  local n=0 a
  for a in "${FZF_ARGS[@]}"; do [[ "$a" == alt-2:* ]] && n=$((n + 1)); done
  [ "$n" -eq 1 ]
}

@test "digit keys: the number counts the toggles of the mode on screen, as the footer shows them" {
  export COUNTER_MODES="one two"
  cat > "$FZX_CONFIG_DIR/modules/counter/components.tsv" << 'EOF2'
toggle  every  -  everywhere                       -
toggle  other  -  two: only in the second mode     -
toggle  last   -  one, two: the third row          -
EOF2
  kept
  FZX_SESSION="$SID" run "$FZX" _cb toggle +2
  [ "$status" -eq 0 ]
  [ "$(< "$DIR/state/toggles")" = last ]
  # no third one in this mode: the key does nothing
  FZX_SESSION="$SID" run "$FZX" _cb toggle +3
  [ "$status" -eq 0 ]
  [ "$output" = ignore ]
  [ "$(< "$DIR/state/toggles")" = last ]
  FZX_SESSION="$SID" "$FZX" _cb mode two > /dev/null
  FZX_SESSION="$SID" run "$FZX" _cb toggle +2
  [[ " $(< "$DIR/state/toggles") " == *" other "* ]]
  FZX_SESSION="$SID" run "$FZX" _cb toggle +3
  [[ " $(< "$DIR/state/toggles") " != *" last "* ]]
}

@test "digit keys: past eight none, an FZX_KEYS key wins, FZX_TOGGLE_DIGIT_KEYS=0 turns them off" {
  local i
  for i in 1 2 3 4 5 6 7 8 9; do echo "toggle  t$i  -  toggle $i  -"; done > "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  echo 'FZX_KEYS[reload_soft]=alt-5' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" -m counter
  [ "$(fzf_bind alt-8)" = "alt-8:transform:$FZX _cb toggle +8" ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " != *" alt-5:transform:$FZX _cb toggle"* ]]
  [[ "$(fzf_bind alt-9)" != *"_cb toggle"* ]]
  echo 'FZX_TOGGLE_DIGIT_KEYS=0' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" -m counter
  run fzf_bind alt-1
  [ "$status" -eq 1 ]
}

@test "digit keys: the shifted symbols too (alt-! .. alt-*: Ctrl+Shift+N), alt-^ left to the popup toggle" {
  local i
  for i in 1 2 3 4 5 6 7 8 9; do echo "toggle  t$i  -  toggle $i  -"; done > "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  run "$FZX" -m counter
  [ "$(fzf_bind 'alt-!')" = "alt-!:transform:$FZX _cb toggle +1" ]
  [ "$(fzf_bind 'alt-$')" = "alt-\$:transform:$FZX _cb toggle +4" ]
  [ "$(fzf_bind 'alt-*')" = "alt-*:transform:$FZX _cb toggle +8" ]
  # alt-^ is FZX_KEYS[popup_toggle]: t6 has alt-6 only
  [[ "$(fzf_bind 'alt-^')" != *"_cb toggle"* ]]
  [ "$(fzf_bind alt-6)" = "alt-6:transform:$FZX _cb toggle +6" ]
  # with the popup toggle elsewhere, alt-^ is t6's too
  echo 'FZX_KEYS[popup_toggle]=f9' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" -m counter
  [ "$(fzf_bind 'alt-^')" = "alt-^:transform:$FZX _cb toggle +6" ]
  echo 'FZX_TOGGLE_DIGIT_KEYS=0' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" -m counter
  run fzf_bind 'alt-!'
  [ "$status" -eq 1 ]
}

@test "one sort key or none: the sort keys do nothing, and never reach fzf's own (ctrl-_ wraps the list)" {
  echo 'toggle  t  -  a toggle  -' > "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  run "$FZX" -m counter
  [ "$(fzf_bind f12)" = "f12:ignore" ]
  [ "$(fzf_bind f11)" = "f11:ignore" ]
  [ "$(fzf_bind ctrl-_)" = "ctrl-_:ignore" ]
  echo 'sort  only  -  the one  -' > "$FZX_CONFIG_DIR/modules/counter/components.tsv"
  run "$FZX" -m counter
  [ "$(fzf_bind ctrl-_)" = "ctrl-_:ignore" ]
  # two rows, one of them in this mode: bound, and next stays put without a reload
  cat > "$FZX_CONFIG_DIR/modules/counter/components.tsv" << 'EOF2'
sort  size  -  one: by size       -
sort  name  -  one, two: by name  -
EOF2
  kept -m counter:two
  [[ "$(fzf_bind ctrl-_)" == "ctrl-_:transform:"*"sort next"* ]]
  FZX_SESSION="$SID" run "$FZX" _cb sort next
  [ -z "$output" ]
  # a module run directly has no session to keep a sort in
  local mod="$FZX_REPO/modules/ps"
  run "$mod/module.sh"
  [ "$(fzf_bind ctrl-_)" = "ctrl-_:ignore" ]
}

@test "wrapping: ctrl-w the list's rows, alt-w (ctrl-shift-w in alacritty) the preview, in and out of a session" {
  run "$FZX" -m counter
  [ "$(fzf_bind ctrl-w)" = "ctrl-w:toggle-wrap-word" ]
  [[ "$(fzf_bind alt-w)" == "alt-w:toggle-preview-wrap+execute-silent("*preview_wrap* ]]
  run "$FZX_REPO/modules/ps/module.sh"
  [ "$(fzf_bind ctrl-w)" = "ctrl-w:toggle-wrap-word" ]
  # modules may not take them
  [[ " $(. "$FZX_REPO/config/defaults.sh"; echo "${FZX_RESERVED_KEYS[*]}") " == *" ctrl-w "*" alt-w "* ]]
}

@test "toggle and sort changes are recorded in stats" {
  kept
  FZX_SESSION="$SID" "$FZX" _cb toggle hidden > /dev/null
  FZX_SESSION="$SID" "$FZX" _cb sort next > /dev/null
  run awk -F'\t' '$6 == "toggle" || $6 == "sort" { print $6, $9 }' "$FZX_STATE_DIR/stats.tsv"
  [ "$output" = $'toggle hidden:on\nsort size>name' ]
}

@test "standalone: FZX_TOGGLES and FZX_SORT from the environment, defaults otherwise" {
  local mod
  mod="$(readlink -f "$BATS_TEST_DIRNAME/fixtures/modules/counter")"
  STUB_FZF_RUN='echo "$FZX_TOGGLES|$FZX_SORT" > "$BATS_TEST_TMPDIR/env"' run "$mod/module.sh"
  [ "$(< "$BATS_TEST_TMPDIR/env")" = "big|size" ]
  FZX_TOGGLES="hidden" FZX_SORT=name STUB_FZF_RUN='echo "$FZX_TOGGLES|$FZX_SORT" > "$BATS_TEST_TMPDIR/env"' run "$mod/module.sh"
  [ "$(< "$BATS_TEST_TMPDIR/env")" = "hidden|name" ]
  FZX_SORT=bogus STUB_FZF_RUN='echo "$FZX_SORT" > "$BATS_TEST_TMPDIR/env"' run "$mod/module.sh"
  [ "$(< "$BATS_TEST_TMPDIR/env")" = size ]
}

@test "ps: kernel threads hidden unless toggled; sort by pid ascends" {
  # the plain table: the right-aligned pid then a space, no color codes
  export NO_COLOR=1
  local pid2=$'\n'' *2 '
  FZX_MODE=all run "$BATS_TEST_DIRNAME/../modules/ps/source.sh"
  [[ ! "$output" =~ $pid2 ]]
  FZX_MODE=all FZX_TOGGLES=kernel run "$BATS_TEST_DIRNAME/../modules/ps/source.sh"
  [[ "$output" =~ $pid2 ]]
  FZX_MODE=all FZX_SORT=pid FZX_TOGGLES=kernel run "$BATS_TEST_DIRNAME/../modules/ps/source.sh"
  [[ "${lines[1]}" =~ ^\ *1\  ]]
}

@test "sort rows scoped by mode: the first that applies starts, other modes have none, another mode's sort is ignored" {
  cat > "$FZX_CONFIG_DIR/modules/counter/components.tsv" << 'EOF2'
sort  size  f5  one: by size        default
sort  name  -   one, two: by name   -
EOF2
  STUB_FZF_RUN='echo "[$FZX_SORT]" > "$BATS_TEST_TMPDIR/env"' run "$FZX" -m counter:two
  [ "$(< "$BATS_TEST_TMPDIR/env")" = "[name]" ]
  STUB_FZF_RUN='echo "[$FZX_SORT]" > "$BATS_TEST_TMPDIR/env"' run "$FZX" -m counter:three
  [ "$(< "$BATS_TEST_TMPDIR/env")" = "[]" ]
  read_fzf_args
  local footer
  footer="$(printf '%s\n' "${FZF_ARGS[@]}" | grep -- '^--footer=')"
  [[ "$footer" == *three* && "$footer" != *name* ]]
  kept
  FZX_SESSION="$SID" "$FZX" _cb mode two > /dev/null
  # size is one's only: f5 does nothing in two, next stays on the one sort two has, which is what it shows
  FZX_SESSION="$SID" run "$FZX" _cb sort size
  [ "$status" -eq 0 ]
  FZX_SESSION="$SID" run "$FZX" _cb sort next
  [ -z "$output" ]
  FZX_SESSION="$SID" "$FZX" _cb load > /dev/null
  [ -f "$DIR/data/two@name" ]
}

@test "header rows (FZX_SORTED_SHOW=header): --header-lines, the sort's direction, a cache of their own; modes without a sort have none" {
  export COUNTER_MODES="one two other"
  cat > "$FZX_CONFIG_DIR/modules/counter/components.tsv" << 'EOF2'
sort  size  f5  one: largest first  default,desc
sort  name  -   one, two: by name   -
EOF2
  echo 'FZX_SORTED_SHOW=header' > "$FZX_CONFIG_DIR/config.sh"
  STUB_FZF_RUN='echo "$FZX_SORT|$FZX_SORT_DESC|$FZX_SORT_HEADER" > "$BATS_TEST_TMPDIR/env"' run "$FZX" -m counter:one
  [ "$(< "$BATS_TEST_TMPDIR/env")" = "size|1|1" ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --header-lines=1 "* ]]
  STUB_FZF_RUN='echo "$FZX_SORT|$FZX_SORT_DESC|$FZX_SORT_HEADER" > "$BATS_TEST_TMPDIR/env"' run "$FZX" -m counter:other
  [ "$(< "$BATS_TEST_TMPDIR/env")" = "|0|0" ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " != *" --header-lines="* ]]
  # a module that sorts without a column (FZX_SORTED_COLUMNS=0) has none
  echo 'FZX_SORTED_COLUMNS=0' > "$FZX_CONFIG_DIR/modules/counter/config.sh"
  STUB_FZF_RUN='echo "$FZX_SORT|$FZX_SORT_HEADER" > "$BATS_TEST_TMPDIR/env"' run "$FZX" -m counter:one
  [ "$(< "$BATS_TEST_TMPDIR/env")" = "size|0" ]
  rm "$FZX_CONFIG_DIR/modules/counter/config.sh"
  kept
  FZX_SESSION="$SID" "$FZX" _cb load > /dev/null
  [ -f "$DIR/data/one@size#header" ]
  # one and two both have a sort: in place; other has none: the header line goes, and comes back
  FZX_SESSION="$SID" run "$FZX" _cb mode two
  [[ "$output" == change-border-label* ]]
  FZX_SESSION="$SID" run "$FZX" _cb mode other
  [[ "$output" == "change-header-lines(0)+change-border-label"* ]]
  FZX_SESSION="$SID" run "$FZX" _cb mode one
  [[ "$output" == "change-header-lines(1)+change-border-label"* ]]
  # rows only: no header rows, so in place
  echo 'FZX_SORTED_SHOW=rows' > "$FZX_CONFIG_DIR/config.sh"
  FZX_SESSION="$SID" run "$FZX" _cb mode other
  [[ "$output" == change-border-label* ]]
}

@test "toggles scoped by mode: only those in the footer, their key does nothing elsewhere, the cache ignores them" {
  export COUNTER_MODES="one two"
  cat > "$FZX_CONFIG_DIR/modules/counter/components.tsv" << 'EOF2'
toggle  all   alt-a  everywhere                     -
toggle  mine  alt-m  one: only the first mode's     -
EOF2
  run "$FZX" -m counter:two
  read_fzf_args
  local footer
  footer="$(printf '%s\n' "${FZF_ARGS[@]}" | grep -- '^--footer=')"
  [[ "$footer" == *all* && "$footer" != *mine* ]]
  # still bound, since a mode switch does not rebind: it does nothing here
  [[ "$(fzf_bind alt-m)" == *"toggle mine"* ]]
  run "$FZX" -m counter:one
  read_fzf_args
  footer="$(printf '%s\n' "${FZF_ARGS[@]}" | grep -- '^--footer=')"
  [[ "$footer" == *all* && "$footer" == *mine* ]]
  kept
  FZX_SESSION="$SID" run "$FZX" _cb toggle mine
  [[ "$output" == change-border-label* ]]
  [ "$(< "$DIR/state/toggles")" = mine ]
  FZX_SESSION="$SID" "$FZX" _cb mode two > /dev/null
  FZX_SESSION="$SID" run "$FZX" _cb toggle mine
  [ "$output" = ignore ]
  [ "$(< "$DIR/state/toggles")" = mine ]
  # two's view is the same with mine on or off
  FZX_SESSION="$SID" "$FZX" _cb load > /dev/null
  [ -f "$DIR/data/two+" ]
  # back in one the toggle is as it was left
  FZX_SESSION="$SID" run "$FZX" _cb mode one
  [[ "$output" == *mine* ]]
}

@test "toggle descriptions name modes that exist, or they would apply everywhere" {
  local f m row names
  for f in "$FZX_REPO"/modules/*/components.tsv; do
    [[ -x "$f" ]] && continue
    names=" $(awk '$1 == "mode" { print $2 }' "$f" | tr '\n' ' ')"
    while IFS= read -r row; do
      # "word, word: text" where a word is not a mode is plain text with a colon
      local scope="${row%%: *}"
      [[ "$row" == *": "* && "$scope" =~ ^[a-z0-9_,\ -]+$ ]] || continue
      local IFS_=, w
      for w in ${scope//,/ }; do
        [[ "$names" == *" $w "* ]] || { printf '%s: %s is not a mode: %s\n' "$f" "$w" "$row"; return 1; }
      done
    done < <(awk '$1 == "toggle" { d = ""; for (i = 4; i <= NF; i++) d = d (i > 4 ? " " : "") $i; print d }' "$f")
  done
}

@test "ps: the sorted column is underlined, header too; tree has no sort" {
  FZX_MODE=all FZX_SORT=mem run "$BATS_TEST_DIRNAME/../modules/ps/source.sh"
  [[ "${lines[0]}" == *$'\e[0;4m%MEM\e[0m'* && "${lines[0]}" != *'4m%CPU'* ]]
  [[ "${lines[1]}" =~ $'\e['[0-9\;]+';4m'[0-9.]+$'\e[0m' ]]
  FZX_MODE=tree FZX_SORT= run "$BATS_TEST_DIRNAME/../modules/ps/source.sh"
  [[ "${lines[0]}" != *';4m'* ]]
  load_libs log session components
  fzx::comp_load "$FZX_REPO/modules/ps" ps
  local names=()
  FZX_MODE=tree fzx::comp_sort_names names
  [ "${#names[@]}" -eq 0 ]
  FZX_MODE=user fzx::comp_sort_names names
  [ "${names[*]}" = "cpu mem age pid" ]
}

#!/usr/bin/env bats
# the quick module: lists from FZX_QUICK in config, a mode each; rows, previews and run with the row filled in

load test_helper

QUICK="$(readlink -f "$BATS_TEST_DIRNAME/../modules/quick")"

setup() {
  setup_fzx
  export NO_COLOR=1
  mkdir -p "$FZX_CONFIG_DIR/modules/quick"
  # the user's own lists, in place of the shipped ones; one needs a tool that is not there
  cat > "$FZX_CONFIG_DIR/modules/quick/config.sh" << 'EOF'
for n in "${!FZX_QUICK[@]}"; do unset "FZX_QUICK[$n]"; done
FZX_QUICK[fruit]='fruit and their colors'
FZX_QUICK_SOURCE[fruit]='printf "NAME COLOR\napple red\nkiwi green\nodd one;rm -rf x\n"'
FZX_QUICK_PREVIEW[fruit]='printf "name=%s color=%s last=%s whole=%s\n" {1} {2} {-1} {}'
FZX_QUICK_RUN[fruit]='printf "ran %s\n" {1} >> "$RAN"'
FZX_QUICK_HEADER_LINES[fruit]=1
FZX_QUICK_ACCEPT[fruit]=2
FZX_QUICK[cells]='tab separated'
FZX_QUICK_SOURCE[cells]='printf "a b\tc d\n"'
FZX_QUICK_PREVIEW[cells]='echo {2}'
FZX_QUICK_DELIM[cells]=tab
FZX_QUICK[ghost]='needs a tool that is not installed'
FZX_QUICK_SOURCE[ghost]='echo never'
FZX_QUICK_NEEDS[ghost]=no-such-tool-fzx
EOF
}

@test "a mode per list, described by it, in name order; the first is the default; run and copy" {
  run "$QUICK/components.tsv"
  [ "$(awk '$1 == "mode" { print $2 }' <<< "$output" | tr '\n' ' ')" = "cells fruit ghost " ]
  [[ "$output" == *$'mode    cells  -  tab separated  default'* ]]
  [[ "$output" == *$'action  run    alt-enter'* ]]
  # the menu: lists whose tools are there
  load_libs log config
  source "$QUICK/manifest.sh" || :
  fzx::config_load "$QUICK" quick
  quick::applicable quick:fruit
  ! quick::applicable quick:ghost
}

@test "rows: the command's output, the header kept apart, the accepted field as the word; a missing tool says so" {
  run "$FZX" rows quick:fruit
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'\tNAME COLOR' ]
  [ "${lines[1]}" = $'red\tapple red' ]
  run "$FZX" rows quick:ghost
  [ "$status" -ne 0 ]
}

@test "preview: {N}, {-N} and {} filled in shell-quoted, so a row runs nothing; tab fields with DELIM tab" {
  cd "$BATS_TEST_TMPDIR"
  run "$FZX" preview-item quick:fruit 'one;rm'
  [ "$output" = 'name=odd color=one;rm last=x whole=odd one;rm -rf x' ]
  [ ! -e x ] || false
  # (no accepted field: the word is the whole row, its tab fields joined by a space)
  run "$FZX" preview-item quick:cells 'a b c d'
  [ "$output" = 'c d' ]
  # an empty field is a field
  source "$QUICK/source.sh" || :
  declare -gA FZX_QUICK_DELIM=([cells]=tab)
  local cmd
  FZX_MODE=cells quick::fill 'printf "<%s>" {1} {2} {3} {-1}' $'a\t\tc\t' cmd
  run quick::exec "$cmd"
  [ "$output" = '<a><><c><>' ]
}

@test "run: once per selected row, the row filled in; a list without a run command says so" {
  export RAN="$BATS_TEST_TMPDIR/ran"
  FZX_MODE=fruit run "$QUICK/actions.sh" run 'apple red' 'kiwi green'
  [ "$status" -eq 0 ]
  [ "$(cat "$RAN")" = $'ran apple\nran kiwi' ]
  FZX_MODE=cells FZX_PAUSE=0 run "$QUICK/actions.sh" run 'a b'
  [ "$status" -eq 1 ]
  [[ "$output" == *'cells has no run command (FZX_QUICK_RUN[cells]'* ]]
}

@test "under fzx: header lines, the accepted field, the preview through the callback" {
  stub_fzf
  run "$FZX" -m quick:fruit
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --header-lines=1 "* && " ${FZF_ARGS[*]} " == *" --accept-nth=2 "* ]]
  [[ "${FZF_ARGS[*]}" == *"_cb preview"* ]]
}

@test "no lists at all: a note row says where they go" {
  printf 'for n in "${!FZX_QUICK[@]}"; do unset "FZX_QUICK[$n]"; done\n' > "$FZX_CONFIG_DIR/modules/quick/config.sh"
  run "$QUICK/components.tsv"
  [[ "$output" == *'mode    none'* ]]
  FZX_MODE=none run "$QUICK/source.sh"
  [[ "$output" == *'no quick lists'* ]]
}

@test "the shipped lists: path, mounts, disks and usb" {
  rm "$FZX_CONFIG_DIR/modules/quick/config.sh"
  run "$QUICK/components.tsv"
  [ "$(awk '$1 == "mode" { print $2 }' <<< "$output" | tr '\n' ' ')" = "disks mounts path usb " ]
  PATH="$BATS_TEST_TMPDIR/p1:$PATH" FZX_MODE=path run "$QUICK/source.sh"
  [[ "${lines[0]}" == "$BATS_TEST_TMPDIR/p1"$'\t'*'0 commands, missing' ]]
}

@test "fill: placeholders inside double and single quotes, \\{ a literal brace, other braces as written; nothing in a row runs" {
  source "$QUICK/source.sh" || true
  local cmd t
  for t in 'echo "<{1}>" x' "echo '<{1}>' x" 'echo {1}' 'printf "%s|" {1} {-1} {9}' 'echo "[0-9]\{2}"' 'awk "{print \$2}" <<< {}'; do
    quick::fill "$t" "it's \$(touch pwned) \"q\"" cmd
    run quick::exec "$cmd"
    echo "$t -> $output"
  done > "$BATS_TEST_TMPDIR/out"
  [ "$(cat "$BATS_TEST_TMPDIR/out")" = "$(cat << 'OUT'
echo "<{1}>" x -> <it's> x
echo '<{1}>' x -> <it's> x
echo {1} -> it's
printf "%s|" {1} {-1} {9} -> it's|"q"||
echo "[0-9]\{2}" -> [0-9]{2}
awk "{print \$2}" <<< {} -> $(touch
OUT
)" ]
  [ ! -e pwned ] || false
}

@test "shipped lists: usb named by bus and device, mounts' raw paths one field each" {
  source "$FZX_REPO/lib/core.sh"; source "$FZX_REPO/config/defaults.sh"; source "$QUICK/source.sh" || true
  source "$QUICK/config.sh"
  [ "${FZX_QUICK_ID[usb]}" = 2,4 ]
  local cmd
  quick::fill "${FZX_QUICK_PREVIEW[usb]}" 'Bus 002 Device 003: ID 1d6b:0003 Linux hub' cmd
  [[ "$cmd" == *'d="${4}"; lsusb -v -s "${2}":${d%:}'* ]]
  [[ "${FZX_QUICK_SOURCE[mounts]}" == *"findmnt "*" -r "*"| column -t" ]]
  quick::fill 't=$(printf %b {1}); echo "$t"' '/mnt/my\x20disk  /dev/sdb1' cmd
  run quick::exec "$cmd"
  [ "$output" = "/mnt/my disk" ]
}

#!/usr/bin/env bats
# fzx doctor against stubbed fzf, zsh and man: a row per check, the installed files compared with what fzx prints

load test_helper

setup() {
  setup_fzx
  STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$STUBS" "$BATS_TEST_TMPDIR/inst"
  # fzf at a version given by the test
  printf '#!/bin/sh\necho "${STUB_FZF_VERSION:-0.75.1} (abc)"\n' > "$STUBS/fzf"
  # zsh's fpath holds the directory the test fills; man finds the page the test installs
  printf '#!/bin/sh\nfor f in %q/_fzx; do [ -e "$f" ] && echo "$f"; done\n' "$BATS_TEST_TMPDIR/inst" > "$STUBS/zsh"
  printf '#!/bin/sh\n[ -e %q ] && echo %q\n' "$BATS_TEST_TMPDIR/inst/fzx.1" "$BATS_TEST_TMPDIR/inst/fzx.1" > "$STUBS/man"
  chmod +x "$STUBS"/*
  export PATH="$STUBS:$FZX_REPO/bin:$PATH" BASH_COMPLETION_USER_DIR="$BATS_TEST_TMPDIR/bc" NO_COLOR=1
}

@test "doctor: up to date, every row fine; stale copies are errors naming the fix; nothing installed only warns" {
  "$FZX" _man > "$BATS_TEST_TMPDIR/inst/fzx.1"
  "$FZX" completion zsh > "$BATS_TEST_TMPDIR/inst/_fzx"
  mkdir -p "$BATS_TEST_TMPDIR/bc/completions"
  "$FZX" completion bash > "$BATS_TEST_TMPDIR/bc/completions/fzx"
  run "$FZX" doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"✓ fzf 0.75.1"* ]]
  [[ "$output" == *"✓ man page: $BATS_TEST_TMPDIR/inst/fzx.1"* ]]
  [[ "$output" == *"✓ zsh completion: $BATS_TEST_TMPDIR/inst/_fzx"* ]]
  [[ "$output" == *"✓ bash completion: $BATS_TEST_TMPDIR/bc/completions/fzx"* ]]
  [[ "$output" != *"✗"* ]]
  # stale: each one an error with the command that fixes it
  echo old >> "$BATS_TEST_TMPDIR/inst/_fzx"
  echo old >> "$BATS_TEST_TMPDIR/bc/completions/fzx"
  run "$FZX" doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"✗ zsh completion: $BATS_TEST_TMPDIR/inst/_fzx is out of date: fzx completion zsh > $BATS_TEST_TMPDIR/inst/_fzx"* ]]
  [[ "$output" == *"✗ bash completion: $BATS_TEST_TMPDIR/bc/completions/fzx is out of date: fzx completion bash > "* ]]
  # none installed: warnings, exit 0
  rm -rf "$BATS_TEST_TMPDIR/inst"/* "$BATS_TEST_TMPDIR/bc"
  run "$FZX" doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"! man page: not installed"* && "$output" == *"! zsh completion: no _fzx"* && "$output" == *"! bash completion: not installed"* ]]
}

@test "doctor: an fzf older than 0.75 is an error; an unknown switch is refused" {
  STUB_FZF_VERSION=0.74.2 run "$FZX" doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *"✗ fzf 0.74.2: fzx needs fzf 0.75 or newer"* ]]
  run "$FZX" doctor --bogus
  [ "$status" -eq 2 ]
  [[ "$output" == *"no such switch: --bogus"* ]]
}

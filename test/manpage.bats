#!/usr/bin/env bats
# the fzx(1) man page (not the man module: test/man.bats): `fzx _man` (lib/man.sh) from the help's table and the modules, committed as man/fzx.1

load test_helper

setup() {
  setup_fzx
}

@test "man: man/fzx.1 is what fzx _man prints (run just man after changing the help or a module)" {
  run "$FZX" _man
  [ "$status" -eq 0 ]
  diff <(printf '%s\n' "$output") "$FZX_REPO/man/fzx.1"
}

# min_path: a PATH of the basic tools alone (none a computed components.tsv checks for), in $BATS_TEST_TMPDIR/bin
min_path() {
  local bin="$BATS_TEST_TMPDIR/bin" c p
  mkdir -p "$bin"
  for c in bash sh env sed awk gawk grep cut sort uniq tr cat head tail dirname basename readlink mkdir rm ls \
    printf wc date jq mktemp tput cmp tee xargs find stat touch python3 git fzf; do
    p="$(command -v "$c")" && [[ "$p" == /* ]] && ln -sf "$p" "$bin/$c"
  done
  printf '%s' "$bin"
}

@test "man: the page lists every mode whatever is installed; completion only the installed ones" {
  local path
  path="$(min_path)"
  run env PATH="$path" "$FZX" _man
  [ "$status" -eq 0 ]
  diff <(printf '%s\n' "$output") "$FZX_REPO/man/fzx.1"
  [[ "$output" == *'\fB:profiles\fR'* && "$output" == *'\fB:locate\fR'* && "$output" == *'\fB:flatpak\fR'* ]]
  run env PATH="$path" "$FZX" _complete targets
  [ "$status" -eq 0 ]
  [[ "$output" == *"files:grep"* && "$output" != *"files:locate"* && "$output" != *"packages:flatpak"* ]]
}

@test "man: the page has the help's sections, every option, and the modules with their modes" {
  run "$FZX" _man
  [ "$status" -eq 0 ]
  [[ "$output" == *".SH SYNOPSIS"* && "$output" == *".SH COMMANDS"* && "$output" == *".SH OPTIONS"* ]]
  [[ "$output" == *".SH MODULES"* && "$output" == *".SH ENVIRONMENT"* && "$output" == *".SH FILES"* ]]
  local opt
  for opt in mode resume popup float split query print to submit loop dry-run keep help version; do
    [[ "$output" == *"\\-\\-${opt//-/\\-}"* ]] || { echo "missing --$opt"; return 1; }
  done
  [[ "$output" == *$'\\fBtodos\\fR\nopen items'* || "$output" == *$'\\fBtodos\\fR\n'* ]]
  [[ "$output" == *'\fB:all\fR'* ]]
}

@test "man: a module of the user's own stays out of the page" {
  mkdir -p "$FZX_CONFIG_DIR/modules/zzprivate"
  printf '#!/usr/bin/env bash\n# zzprivate: a private module\n' > "$FZX_CONFIG_DIR/modules/zzprivate/module.sh"
  export FZX_MODULE_PATH="$FZX_CONFIG_DIR/modules:$FZX_MODULE_PATH"
  run "$FZX" _man
  [ "$status" -eq 0 ]
  [[ "$output" != *zzprivate* ]]
  # while fzx itself still finds it
  run "$FZX" _complete modules
  [[ "$output" == *zzprivate* ]]
}

@test "man: groff renders it without warnings" {
  command -v groff > /dev/null || skip "groff not installed"
  run bash -c "'$FZX' _man | groff -man -Tutf8 -ww -z 2>&1"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

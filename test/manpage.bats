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

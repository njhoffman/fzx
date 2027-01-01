#!/usr/bin/env bats
# the tasks module over fixture repositories (a stub ghq lists them); runners are stubs that log their calls

load test_helper

TASKS="$(readlink -f "$BATS_TEST_DIRNAME/../modules/tasks")"

setup() {
  setup_fzx
  ROOT="$BATS_TEST_TMPDIR/ghq"
  A="$ROOT/github.com/me/alpha"
  B="$ROOT/github.com/me/beta"
  STUBS="$BATS_TEST_TMPDIR/bin"
  CALLS="$BATS_TEST_TMPDIR/calls"
  mkdir -p "$A" "$B/.cargo" "$STUBS"
  git -C "$A" init -q && git -C "$B" init -q
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "%s"\nfind "%s" -mindepth 3 -maxdepth 3 -type d | sort\n' "$CALLS" "$ROOT" > "$STUBS/ghq"
  for runner in make pnpm npm cargo poe; do
    printf '#!/usr/bin/env bash\nprintf "%%s %%s in %%s\\n" "%s" "$*" "$PWD" >> "%s"\n' "$runner" "$CALLS" > "$STUBS/$runner"
  done
  chmod +x "$STUBS"/*
  export PATH="$STUBS:$PATH"

  cat > "$A/Makefile" << 'EOF'
VERSION := 1.0
CC ?= gcc
.PHONY: build test

## compile everything
build: deps
	$(CC) -o app main.c
	@echo built

test: build ## run the tests
	./app --test

%.o: %.c
	$(CC) -c $<

lint fmt:
	true
EOF
  printf '{\n  "dependencies": { "build": "1.0" },\n  "scripts": {\n    "dev": "vite",\n    "build": "vite build"\n  }\n}\n' > "$A/package.json"
  touch "$A/pnpm-lock.yaml"
  cat > "$B/pyproject.toml" << 'EOF'
[project]
name = "beta"

[tool.poe.tasks]
serve = { cmd = "python -m http.server", help = "serve the docs" }
check = "ruff check ."

[tool.pdm.scripts]
_private = "x"
EOF
  printf '[alias]\nxt = "test --workspace"\n' > "$B/.cargo/config.toml"
}

plain() { sed 's/\x1b\[[0-9;:]*m//g'; }
src() { FZX_MODE="$1" "$TASKS/source.sh" | plain; }
act() { FZX_MODE="$1" "$TASKS/actions.sh" "${@:2}"; }

@test "scan: make targets (docs from ## either place; no patterns, specials or variables), npm scripts, toml" {
  run "$TASKS/source.sh" --scan "$A"
  [ "${lines[0]}" = "$A"$'\t'make$'\t'build$'\t'"compile everything" ]
  [ "${lines[1]}" = "$A"$'\t'make$'\t'test$'\t'"run the tests" ]
  [ "${lines[2]}" = "$A"$'\t'make$'\t'lint$'\t' ]
  [ "${lines[3]}" = "$A"$'\t'make$'\t'fmt$'\t' ]
  [ "${lines[4]}" = "$A"$'\t'npm$'\t'dev$'\t'vite ]
  [ "${lines[5]}" = "$A"$'\t'npm$'\t'build$'\t'"vite build" ]
  [ "${#lines[@]}" -eq 6 ]
  run "$TASKS/source.sh" --scan "$B"
  [ "${lines[0]}" = "$B"$'\t'cargo$'\t'xt$'\t'"test --workspace" ]
  [ "${lines[1]}" = "$B"$'\t'poe$'\t'serve$'\t'"serve the docs" ]
  [ "${lines[2]}" = "$B"$'\t'poe$'\t'check$'\t'"ruff check ." ]
  [ "${#lines[@]}" -eq 3 ]
}

@test "scan: just recipes with their docs, private ones left out" {
  command -v just > /dev/null && command -v jq > /dev/null || skip "just or jq not installed"
  printf '# start the server\nserve port="8080":\n    echo {{port}}\n\n_hidden:\n    true\n' > "$B/justfile"
  run "$TASKS/source.sh" --scan "$B"
  [[ "$output" == *"$B"$'\t'just$'\t'serve$'\t'"start the server"* ]]
  [[ "$output" != *_hidden* ]]
}

@test "scan: a just recipe's whole comment block, attributes between; a [doc] attribute wins" {
  command -v just > /dev/null && command -v jq > /dev/null || skip "just or jq not installed"
  # [doc] attributes are just 1.27, one overriding the comment above it 1.37; older ones reject this justfile
  local v
  v="$(just --version | awk '{ print $2 }')"
  [[ "$(printf '%s\n' 1.37.0 "$v" | sort -V | head -1)" == 1.37.0 ]] || skip "just $v is older than 1.37"
  cat > "$B/justfile" << 'EOF2'
# lint every file (the long
# comment goes on)
[no-cd]
@lint *ARGS:
    # a comment in the body is not a doc
    true

# not this one
[doc("from the attribute")]
build:
    true

# separated by a blank line

bare:
    true
EOF2
  run "$TASKS/source.sh" --scan "$B"
  [[ "$output" == *$'\t'just$'\t'lint$'\t'"lint every file (the long comment goes on)"* ]]
  [[ "$output" == *$'\t'just$'\t'build$'\t'"from the attribute"* ]]
  [[ "$output" == *$'\t'just$'\t'bare$'\t'* && "$output" != *"separated"* ]]
}

@test "modes: selected is this repository's tasks and the picks; repos the chosen projects; projects marks" {
  cd "$A"
  run src selected
  [ "${#lines[@]}" -eq 6 ]
  [[ "${lines[0]}" == "$A|make|build"$'\t'"alpha:build"$'\t'"⌂ alpha:build"*" make"*"compile everything" ]]
  [[ "${lines[4]}" == *" npm"* ]]
  # pick a task of beta: it joins selected, marked
  act all pick "$B|poe|serve"
  run src selected
  [[ "${lines[6]}" == "$B|poe|serve"$'\t'"beta:serve"$'\t'"● beta:serve"* ]]
  run src repos
  [[ "$output" == $'\t\t'"no projects chosen"* ]]
  act projects run "$B"
  run src repos
  [ "${#lines[@]}" -eq 3 ]
  run src projects
  [[ "${lines[0]}" == "$A"$'\t'"$A"$'\t'"⌂ alpha"*" 4   2"* ]]
  [[ "${lines[1]}" == "$B"$'\t'"$B"$'\t'"● beta"*" 1   2"* ]]
  # icons pad like the text: the path starts in the same column either way
  local with without
  with="$(src projects | head -1 | cut -f3)"
  FZX_ICONS=unicode run src projects
  [[ "${lines[0]}" == *"⌂ alpha"*"4 make, 2 npm"* ]]
  [[ "${lines[1]}" == *"● beta"*"1 cargo, 2 poe"* ]]
  without="$(printf '%s\n' "${lines[0]}" | cut -f3)"
  with="${with%%/*}" without="${without%%/*}"
  [ -n "$with" ] && [ "${#with}" -eq "${#without}" ] || false
  FZX_ICONS=none run src selected
  [[ "${lines[0]}" == *"alpha:build make"*"compile everything" ]]
  # picking again takes it out
  act all pick "$B|poe|serve"
  act projects pick "$B"
  [ ! -s "$FZX_STATE_DIR/tasks/selected" ] && [ ! -s "$FZX_STATE_DIR/tasks/projects" ] || false
  cd "$BATS_TEST_TMPDIR"
  run src selected
  [[ "$output" == $'\t\t'"no tasks here and none picked"* ]]
}

@test "index: scanned once and served; past the ttl served stale and scanned again in the background" {
  cd "$BATS_TEST_TMPDIR"
  run src all
  [ "${#lines[@]}" -eq 9 ]
  run src all
  [ "$(grep -c '^list' "$CALLS")" -eq 1 ]
  printf 'serve:\n\ttrue\n' > "$B/Makefile"
  touch -d '2 hours ago' "$FZX_CACHE_DIR/tasks/index"
  run src all
  [ "${#lines[@]}" -eq 9 ]
  local i
  for i in $(seq 50); do grep -q $'\tmake\tserve' "$FZX_CACHE_DIR/tasks/index" && break; sleep 0.1; done
  run src all
  [ "${#lines[@]}" -eq 10 ]
  act all rescan
  [ ! -e "$FZX_CACHE_DIR/tasks/index" ]
}

@test "run: from the repository, with the lockfile's package manager; arguments appended, names quoted" {
  act all run "$A|npm|build" < /dev/null
  grep -qx "pnpm run build in $A" "$CALLS"
  act all run "$A|make|test" < /dev/null
  grep -qx "make test in $A" "$CALLS"
  act all run "$B|cargo|xt" < /dev/null
  act all run "$B|poe|check" < /dev/null
  grep -qx "cargo xt in $B" "$CALLS" && grep -qx "poe check in $B" "$CALLS" || false
  rm "$A/pnpm-lock.yaml"
  load_libs log
  source "$TASKS/actions.sh"
  local cmd
  tasks::command "$A" npm 'build:prod; rm -rf x' cmd
  [ "$cmd" = 'npm run build:prod\;\ rm\ -rf\ x' ]
  # the - row of an empty list does nothing
  act selected run - < /dev/null
}

@test "locate and preview: the make rule with its recipe, the script (not the dependency), the toml entry" {
  load_libs log
  source "$TASKS/actions.sh"
  run tasks::locate "$A" make build
  [ "$output" = "$A/Makefile"$'\t'"6" ]
  run tasks::locate "$A" npm build
  [ "$output" = "$A/package.json"$'\t'"5" ]
  run tasks::locate "$B" poe check
  [ "$output" = "$B/pyproject.toml"$'\t'"6" ]
  run env NO_COLOR=1 FZX_MODE=all "$TASKS/preview.sh" "$A|make|build"
  [ "${lines[0]}" = "alpha:build  make" ]
  [ "${lines[2]}" = '$ make build' ]
  [[ "$output" == *$'build: deps\n\t$(CC) -o app main.c\n\t@echo built' ]]
  run env NO_COLOR=1 FZX_MODE=projects "$TASKS/preview.sh" "$A"
  [ "${#lines[@]}" -eq 1 ]
  "$TASKS/source.sh" > /dev/null
  run env NO_COLOR=1 FZX_MODE=projects "$TASKS/preview.sh" "$A"
  [[ "${lines[1]}" == "make  build  compile everything" ]]
}

@test "preview: the definition in its file's language, the command line as bash" {
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "%s/bat.calls"\ncat\n' "$BATS_TEST_TMPDIR" > "$STUBS/bat"
  chmod +x "$STUBS/bat"
  FZX_MODE=all "$TASKS/preview.sh" "$A|make|build" > /dev/null
  FZX_MODE=all "$TASKS/preview.sh" "$A|npm|build" > /dev/null
  FZX_MODE=all "$TASKS/preview.sh" "$B|poe|check" > /dev/null
  run grep -o -- '--language=[A-Za-z]*' "$BATS_TEST_TMPDIR/bat.calls"
  [ "${lines[*]}" = "--language=bash --language=Makefile --language=bash --language=json --language=bash --language=toml" ]
  load_libs log
  # its last line (the run-directly guard) fails when sourced
  source "$TASKS/preview.sh" || :
  local l
  for kind in just task cargo pdm hatch nope; do tasks::language "$kind" l; printf '%s=%s ' "$kind" "$l"; done > "$BATS_TEST_TMPDIR/langs"
  [ "$(< "$BATS_TEST_TMPDIR/langs")" = "just=bash task=yaml cargo=toml pdm=toml hatch=toml nope= " ]
}

@test "paste: the command line for this directory, another repository, several tasks; ~ for HOME" {
  load_libs log
  source "$TASKS/actions.sh"
  local out
  cd "$A"
  tasks::paste_line out "$A|make|build"
  [ "$out" = "make build" ]
  tasks::paste_line out "$B|poe|check"
  [ "$out" = "cd $B && poe check" ]
  tasks::paste_line out "$A|make|test" "$B|cargo|xt"
  [ "$out" = "make test && (cd $B && cargo xt)" ]
  HOME="$ROOT" tasks::paste_line out "$B|poe|check"
  [ "$out" = "cd ~/github.com/me/beta && poe check" ]
  mkdir -p "$ROOT/my dir"
  tasks::paste_line out "$ROOT/my dir|make|x"
  [ "$out" = "cd $ROOT/my\\ dir && make x" ]
}

@test "line: the command line; projects a cd; the - row of an empty list prints nothing" {
  cd "$A"
  run act all line "$A|npm|dev"
  [ "$output" = "pnpm run dev" ]
  run act projects line "$B"
  [ "$output" = "cd $B" ]
  run act all line -
  [ "$status" -eq 0 ] && [ -z "$output" ] || false
}

@test "under fzx with --paste or --to: enter pastes the command line (no newline), alt-x runs here; else enter runs" {
  stub_fzf
  cd "$A"
  run "$FZX" -m tasks -- --paste %3
  [ "$(fzf_binds enter | tail -1)" = "enter:transform($FZX _cb output loop action line {+1})" ]
  [[ "$(fzf_bind alt-x)" == *"_cb action run {+s1}"* ]]
  # fzx's own --to does the same, and --loop stays open
  printf '#!/usr/bin/env bash\n[[ "$1" == display-message ]] && echo %%3\nexit 0\n' > "$STUBS/tmux"
  chmod +x "$STUBS/tmux"
  TMUX=x TMUX_PANE=%1 run "$FZX" -m tasks --to %3 --loop
  [ "$(fzf_binds enter | tail -1)" = "enter:transform($FZX _cb output loop action line {+1})" ]
  run "$FZX" -m tasks
  [[ "$(fzf_bind enter)" == *"_cb action run {+s1}"* ]]
  run fzf_bind alt-x
  [ "$status" -eq 1 ]
}

@test "under fzx with --paste: the callback pastes the line through a buffer of its own, no newline after it" {
  printf '#!/usr/bin/env bash\n{ printf "%%s|" "$@"; echo; if [[ "$1" == load-buffer ]]; then command cat; echo "<END>"; fi; } >> "%s/tmux.calls"; [[ "$1" == display-message ]] && echo "$4"; exit 0\n' \
    "$BATS_TEST_TMPDIR" > "$STUBS/tmux"
  chmod +x "$STUBS/tmux"
  stub_fzf
  cd "$A"
  export STUB_FZF_RUN="FZX_MODE=all '$FZX' _cb output once action line '$A|npm|dev'"
  run "$FZX" -m tasks:all -- --paste %7
  [ "$status" -eq 0 ]
  # after the launch's lookups (the info line's pane and command): the buffer, then the paste
  run sed -n '/^load-buffer/,$p' "$BATS_TEST_TMPDIR/tmux.calls"
  [ "${lines[1]}" = "pnpm run dev<END>" ]
  [[ "${lines[2]}" == "run-shell|-b|-d|0.3|tmux paste-buffer -p -d -b fzx-out-"*" -t %7|" ]]
}

@test "under fzx: enter runs, ctrl-t picks, alt-enter asks for arguments; menu summary" {
  stub_fzf
  cd "$A"
  run "$FZX" -m tasks
  [[ "$(fzf_bind enter)" == *"_cb action run {+s1}"* ]]
  [[ "$(fzf_bind ctrl-t)" == *"_cb notify pick {+s1}"* ]]
  [[ "$(fzf_bind alt-enter)" == *"_cb action args {+s1}"* ]]
  load_libs log config menu
  fzx::menu_entries tasks "$TASKS"
  [ "$(tasks::summary tasks)" = "6 here, 0 picked" ]
}

@test "Taskfile: read with go-task only; a task command that is taskwarrior is never called" {
  command -v jq > /dev/null || skip "jq not installed"
  printf 'version: 3\ntasks:\n  up:\n    desc: start it\n' > "$B/Taskfile.yml"
  # taskwarrior answers --version with a bare number
  printf '#!/usr/bin/env bash\nprintf "taskwarrior %%s\\n" "$*" >> "%s"\n[[ "$1" == --version ]] && echo 3.1.0\n' "$CALLS" > "$STUBS/task"
  chmod +x "$STUBS/task"
  run "$TASKS/source.sh" --scan "$B"
  [[ "$output" != *$'\ttask\t'* ]]
  [ "$(grep -c '^taskwarrior' "$CALLS")" -eq 1 ] && grep -qx 'taskwarrior --version' "$CALLS" || false
  printf '#!/usr/bin/env bash\nprintf "go-task %%s\\n" "$*" >> "%s"\n[[ "$1" == --list-all ]] || [[ "$3" == --list-all ]] && echo %s\n' "$CALLS" "'{\"tasks\":[{\"name\":\"up\",\"desc\":\"start it\"}]}'" > "$STUBS/go-task"
  chmod +x "$STUBS/go-task"
  run "$TASKS/source.sh" --scan "$B"
  [[ "$output" == *"$B"$'\t'task$'\t'up$'\t'"start it"* ]]
  load_libs log
  source "$TASKS/actions.sh"
  local cmd
  tasks::command "$B" task up cmd
  [ "$cmd" = "go-task up" ]
}

@test "edit: a project under a path with spaces" {
  mkdir -p "$BATS_TEST_TMPDIR/my repo" && printf 'x:\n\ttrue\nall:\n\ttrue\n' > "$BATS_TEST_TMPDIR/my repo/Makefile"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" > "%s"\n' "$CALLS" > "$STUBS/ed"
  chmod +x "$STUBS/ed"
  EDITOR=ed "$FZX_REPO/modules/tasks/actions.sh" edit "$BATS_TEST_TMPDIR/my repo|make|all"
  [ "$(cat "$CALLS")" = "+3"$'\n'"$BATS_TEST_TMPDIR/my repo/Makefile" ]
}

@test "run, args and edit: every marked task in turn; a failure stops the rest" {
  local d="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$d" && printf 'a:\n\ttrue\nb:\n\tfalse\nc:\n\ttrue\n' > "$d/Makefile"
  # the make stub logs its calls; target b fails
  printf '#!/usr/bin/env bash\nprintf "make %%s\\n" "$*" >> "%s"\n[[ "$1" != b ]]\n' "$CALLS" > "$STUBS/make"
  run "$FZX_REPO/modules/tasks/actions.sh" run "$d|make|a" "$d|make|c"
  [ "$status" -eq 0 ]
  [ "$(cat "$CALLS")" = $'make a\nmake c' ]
  rm -f "$CALLS"
  run "$FZX_REPO/modules/tasks/actions.sh" run "$d|make|a" "$d|make|b" "$d|make|c"
  [ "$status" -ne 0 ]
  [ "$(cat "$CALLS")" = $'make a\nmake b' ]
  [[ "$output" == *"1 task not run after the failure"* ]]
  # args: asked per task
  rm -f "$CALLS"
  printf 'X=1\nX=2\n' > "$BATS_TEST_TMPDIR/tty"
  FZX_TTY="$BATS_TEST_TMPDIR/tty" run "$FZX_REPO/modules/tasks/actions.sh" args "$d|make|a" "$d|make|c"
  [ "$(cat "$CALLS")" = $'make a X=1\nmake c X=2' ]
  # the answers are a history the next args prompt offers (up and down), newest last
  [ "$(cat "$FZX_STATE_DIR/tasks/args")" = $'X=1\nX=2' ]
  # edit: each definition at its line
  rm -f "$CALLS"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" >> "%s"\n' "$CALLS" > "$STUBS/ed"
  chmod +x "$STUBS/ed"
  EDITOR=ed "$FZX_REPO/modules/tasks/actions.sh" edit "$d|make|a" "$d|make|c"
  [ "$(cat "$CALLS")" = "+1"$'\n'"$d/Makefile"$'\n'"+5"$'\n'"$d/Makefile" ]
}

@test "modes: an empty scan says so in all and projects, with the key that scans again" {
  rm -rf "$ROOT"/github.com
  cd "$BATS_TEST_TMPDIR"
  run src all
  [ "$output" = $'\t\tno repository has tasks (ctrl-r scans again)' ]
  run src projects
  [ "$output" = $'\t\tno repository has tasks (ctrl-r scans again)' ]
  # the key named is the reload key, as the user's key style shows it
  FZX_KEY_STYLE=short run src projects
  [ "$output" = $'\t\tno repository has tasks (^R scans again)' ]
  run src selected
  [[ "$output" == $'\t\t'"no tasks here and none picked"* ]]
}

@test "picks: one of a repository outside the scan is listed; one of this repository is marked; the note row is none" {
  local far="$BATS_TEST_TMPDIR/far"
  mkdir -p "$far"
  git -C "$far" init -q
  printf 'go:\n\techo\nother:\n\techo\n' > "$far/Makefile"
  cd "$A"
  act all pick "$far|make|go" "$A|make|build"
  run src selected
  [[ "$output" == *"$far|make|go"$'\t'*"● far:go"* ]]
  [[ "$output" != *"$far|make|other"* ]]
  [[ "$output" == *"$A|make|build"$'\t'*"● alpha:build"* ]]
  local state="$FZX_STATE_DIR/tasks/selected" n
  n="$(wc -l < "$state")"
  act all pick ""
  [ "$(wc -l < "$state")" -eq "$n" ]
}

@test "scan: make's ::=, grouped targets, escaped colons and define blocks; the files it includes" {
  mkdir -p "$A/mk"
  cat > "$A/Makefile" << 'EOF'
NOW ::= a
THEN :::= b
include mk/*.mk more.mk # the rest
-include $(DEPS) none.mk main.d
define HELP
usage: make this
endef
one two &: dep
	true
ns\:run: dep ## in a namespace
	true
EOF
  printf '## from a file\ninc:\n\ttrue\ninclude Makefile\n' > "$A/mk/a.mk"
  printf 'more:\n\ttrue\n' > "$A/more.mk"
  printf 'main.o: main.c\n' > "$A/main.d"
  rm "$A/package.json"
  run --separate-stderr "$TASKS/source.sh" --scan "$A"
  [ "$(cut -f3 <<< "$output" | tr '\n' ' ')" = "one two ns:run inc more " ]
  [[ "$output" == *$'\tns:run\tin a namespace'* && "$output" == *$'\tinc\tfrom a file'* ]]
  load_libs log
  source "$TASKS/actions.sh"
  [ "$(tasks::locate "$A" make ns:run)" = "$A/Makefile"$'\t10' ]
  [ "$(tasks::locate "$A" make two)" = "$A/Makefile"$'\t8' ]
  [ "$(tasks::locate "$A" make inc)" = "$A/mk/a.mk"$'\t2' ]
  run tasks::locate "$A" make usage
  [ "$status" -ne 0 ]
}

@test "scan: a backslash in a script stays single" {
  command -v jq > /dev/null || skip "jq not installed"
  printf '{"scripts": {"dev": "grep \\"\\\\.js\\" a\\tb"}}\n' > "$A/package.json"
  run "$TASKS/source.sh" --scan "$A"
  [ "${lines[-1]}" = "$A"$'\tnpm\tdev\tgrep "\\.js" a b' ]
}

@test "selected: a file that does not parse is named, not taken for a repository without tasks" {
  command -v jq > /dev/null || skip "jq not installed"
  rm "$A/Makefile" "$A/package.json"
  printf '{"scripts": {"dev": "x",}}\n' > "$A/package.json"
  printf '[tool.poe.tasks\n' > "$A/pyproject.toml"
  cd "$A"
  run src selected
  [[ "${lines[0]}" == $'\t\tpackage.json does not parse: jq: '* && "${lines[1]}" == $'\t\tpyproject.toml does not parse: '* ]]
  [ "${#lines[@]}" -eq 2 ]
  if command -v just > /dev/null; then
    printf 'a:\n  echo\n b\n' > justfile
    run src selected
    [[ "${lines[0]}" == $'\t\tjustfile does not parse: error: '* ]]
  fi
  # the tasks of the other files still list, the note after them
  printf 'up:\n\ttrue\n' > Makefile
  run src selected
  [[ "${lines[0]}" == "$A|make|up"$'\t'* && "${lines[-1]}" == $'\t\tpyproject.toml does not parse: '* ]]
  # another repository's list does not change for it
  run src repos
  [[ "$output" == $'\t\tno projects chosen'* ]]
}

@test "just: recipes of modules, in modules too, as MODULE::RECIPE; where one is defined" {
  command -v just > /dev/null && command -v jq > /dev/null || skip "just or jq not installed"
  printf 'build:\n  true\n\nmod sub\n' > "$B/justfile"
  mkdir -p "$B/sub/deep"
  printf '# run the tests\ntest:\n  true\n\n_hidden:\n  true\n\nmod deep\n' > "$B/sub/mod.just"
  printf '\ngo:\n  true\n' > "$B/sub/deep/mod.just"
  command just --justfile "$B/justfile" --dump --dump-format json > /dev/null 2>&1 || skip "just without modules"
  run "$TASKS/source.sh" --scan "$B"
  [[ "$output" == *$'\tjust\tbuild\t'* && "$output" == *$'\tjust\tsub::test\trun the tests'* && "$output" == *$'\tjust\tsub::deep::go\t'* ]]
  [[ "$output" != *_hidden* ]]
  load_libs
  source "$TASKS/source.sh" || :
  source "$TASKS/actions.sh" || :
  [ "$(tasks::locate "$B" just sub::test)" = "$B/sub/mod.just"$'\t'2 ]
  [ "$(tasks::locate "$B" just sub::deep::go)" = "$B/sub/deep/mod.just"$'\t'2 ]
}

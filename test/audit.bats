#!/usr/bin/env bats
# the audit module: every mode's list from audit's --fzf lines, previews, actions, menu entries; audit stubbed

load test_helper

bats_require_minimum_version 1.5.0

MODS="$(readlink -f "$BATS_TEST_DIRNAME/../modules")"

setup() {
  setup_fzx
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  stub_audit
}

# stub_audit: an audit that logs its arguments to calls and answers what the module asks;
# $BATS_TEST_TMPDIR/audit-fail makes every call fail as without a saved scan
stub_audit() {
  cat > "$BATS_TEST_TMPDIR/bin/audit" << 'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$BATS_TEST_TMPDIR/calls"
[[ -f "$BATS_TEST_TMPDIR/audit-fail" ]] && { echo "audit: no saved results: run it with --rescan first" >&2; exit 1; }
case "$*" in
  "todo --fzf"*) printf '7\t\e[31m7  high  open  files  Disk\e[0m\n9\t9  low  open  repos  a\\b\n' ;;
  "todo --all --fzf"*) printf '7\t7 open\n8\t8 done\n' ;;
  "todo show"*) printf '#7 Disk\n  priority  high\n  hint      free some\n' ;;
  "system --min-severity"*) printf 'system:disk.full:/\terror  disk.full  /  95%% used\n' ;;
  "scripts --min-severity"*) printf 'scripts:s.lint:%s/my file.sh:3\twarning  s.lint\n' "$BATS_TEST_TMPDIR" ;;
  "ai --min-severity"*) echo "audit: broken database" >&2; exit 1 ;;
  *"--min-severity"*) echo "audit: no saved results" >&2; exit 1 ;;
  "system --json"*) printf '{"run":{"findings":[{"command":"system","check":"disk.full","severity":"error","subject":"/","message":"95%% used","hint":"free some","details":["big one"]}]}}' ;;
  "repos --fzf"*) printf '/r/a\ta  main  clean\n' ;;
  "repos info"*) printf 'FIELD   VALUE\npath    /r/a\nbranch  main\n' ;;
  "packages bins --fzf"*) printf 'bat\tbat  elf\n' ;;
  "packages bins --json"*) printf '[{"name":"bat","kind":"elf","ident":"sharkdp/bat","version":"v1","location":"/b/bat","meta":{"latest":"v2"}},{"name":"x","kind":"elf"}]' ;;
  "history runs diff"*) printf 'files: findings since run 1\nNo change.\n' ;;
esac
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/audit"
}

plain() { sed 's/\x1b\[[0-9;:]*m//g'; }
ids() { printf '%s\n' "${lines[@]}" | cut -f1 | tr '\n' ' '; }
calls() { command cat "$BATS_TEST_TMPDIR/calls"; }

@test "audit: each mode lists audit's --fzf lines, its id MODE:REF and the row as audit colored it" {
  run --separate-stderr "$MODS/audit/source.sh"
  [ "$status" -eq 0 ]
  [ "$(ids)" = "tasks:7 tasks:9 " ]
  [ "${lines[0]}" = $'tasks:7\t7\t\e[31m7  high  open  files  Disk\e[0m' ]
  # a backslash in a title stays one
  [ "${lines[1]}" = $'tasks:9\t9\t9  low  open  repos  a\\b' ]
  FZX_TOGGLES=closed run "$MODS/audit/source.sh"
  [ "$(ids)" = "tasks:7 tasks:8 " ]
  FZX_MODE=repos run "$MODS/audit/source.sh"
  [ "$(ids)" = "repos:/r/a " ]
  FZX_MODE=bins run "$MODS/audit/source.sh"
  [ "$(ids)" = "bins:bat " ]
  for m in scripts runtimes configs runs fixes; do FZX_MODE=$m "$MODS/audit/source.sh" > /dev/null; done
  [ "$(calls | tail -n +3)" = "repos --fzf --quiet
packages bins --fzf --quiet
scripts --fzf --quiet
packages runtimes --fzf --quiet
configs --orphans --fzf --quiet
history runs --limit 200 --fzf --quiet
history runs fixes --limit 500 --fzf --quiet" ]
}

@test "audit: findings joins every command's list in order; one never scanned is left out, a failure is logged" {
  FZX_MODE=findings run --separate-stderr "$MODS/audit/source.sh"
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [[ "$(plain <<< "${lines[0]}")" == $'findings:system:disk.full:/\tsystem:disk.full:/\tsystem       error  disk.full'* ]]
  [[ "${lines[1]}" == "findings:scripts:s.lint:$BATS_TEST_TMPDIR/my file.sh:3"* ]]
  [ "$stderr" = "audit: broken database" ]
  [ "$(calls | wc -l)" -eq 11 ]
  FZX_AUDIT_SEVERITY=error FZX_MODE=findings run "$MODS/audit/source.sh"
  grep -qx 'system --min-severity error --fzf --quiet' "$BATS_TEST_TMPDIR/calls"
}

@test "audit: an empty list says so; a failing audit is a note row and an error; without audit it is not installed" {
  FZX_MODE=configs run "$MODS/audit/source.sh"
  [ "$status" -eq 0 ]
  [[ "$(plain <<< "$output")" == $'\t\tno orphaned configs' ]]
  touch "$BATS_TEST_TMPDIR/audit-fail"
  FZX_MODE=repos run --separate-stderr "$MODS/audit/source.sh"
  [ "$status" -eq 1 ]
  [[ "$(plain <<< "$output")" == $'\t\taudit: no saved results: run it with --rescan first' ]]
  [[ "$stderr" == "audit: no saved results"* ]]
  FZX_MODE=nosuch run "$MODS/audit/source.sh"
  [ "$status" -eq 2 ]
  rm "$BATS_TEST_TMPDIR/bin/audit"
  mkdir "$BATS_TEST_TMPDIR/core"
  for t in bash dirname readlink cat awk sed mkdir mktemp rm tr grep stat; do ln -s "$(command -v "$t")" "$BATS_TEST_TMPDIR/core/$t"; done
  PATH="$BATS_TEST_TMPDIR/core" run --separate-stderr "$MODS/audit/source.sh"
  [ "$status" -eq 1 ]
  [ "$stderr" = "audit: audit is not installed" ]
}

@test "audit: previews: a task, a finding with its hint and details, a repository, a binary, a run, a fix" {
  run "$MODS/audit/preview.sh" tasks:7
  [[ "$output" == *$'\e[1m#7 Disk'* && "$output" == *$'\e[38;5;244m  priority  \e[0mhigh'* ]]
  run "$MODS/audit/preview.sh" findings:system:disk.full:/
  [[ "$(plain <<< "$output")" == "/  system"*"severity error"*"message  95% used"*"hint     free some"*"- big one" ]]
  run "$MODS/audit/preview.sh" findings:system:gone:/
  [ "$output" = "not in the last system scan any more" ]
  run "$MODS/audit/preview.sh" repos:/r/a
  [[ "$(plain <<< "$output")" == "a"*"path    /r/a"*"branch  main" && "$output" != *FIELD* ]]
  run "$MODS/audit/preview.sh" bins:bat
  [[ "$(plain <<< "$output")" == "bat"*"from    sharkdp/bat"*"latest  v2"*"path    /b/bat" ]]
  run "$MODS/audit/preview.sh" bins:x
  [[ "$output" == *"untracked"* ]]
  run "$MODS/audit/preview.sh" runs:2
  [[ "$output" == *"No change."* ]]
  run "$MODS/audit/preview.sh" fixes:uv:ruff $'\e[1mruff\e[0m   0.1 -> 0.2'
  [[ "$(plain <<< "$output")" == "uv:ruff"*"ruff 0.1 -> 0.2" ]]
}

@test "audit: the status actions set each marked task; other rows are left alone" {
  run "$MODS/audit/actions.sh" "done" tasks:7 tasks:9 repos:/r/a
  [ "$status" -eq 0 ]
  "$MODS/audit/actions.sh" wip tasks:7
  "$MODS/audit/actions.sh" wont-do tasks:7
  "$MODS/audit/actions.sh" reopen tasks:7
  [ "$(calls)" = "todo set --quiet -- 7 done
todo set --quiet -- 9 done
todo set --quiet -- 7 in-progress
todo set --quiet -- 7 wont-do
todo set --quiet -- 7 open" ]
}

@test "audit: update and clean are one run of audit's own command, never with --yes" {
  "$MODS/audit/actions.sh" update repos:/r/a "repos:/r/b c" < /dev/null
  "$MODS/audit/actions.sh" update bins:bat bins:fd < /dev/null
  "$MODS/audit/actions.sh" update runtimes:python runtimes:python runtimes:go < /dev/null
  "$MODS/audit/actions.sh" clean configs:/c/x < /dev/null
  [ "$(calls)" = "repos sync -- /r/a /r/b c
packages update -- bins:bat bins:fd
packages runtimes update -- python go
configs clean -- /c/x" ]
  run "$MODS/audit/actions.sh" clean repos:/r/a < /dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"clean does not apply to repos"* ]]
  [ "$(calls | wc -l)" -eq 4 ]
  run "$MODS/audit/actions.sh" nosuch tasks:7
  [ "$status" -eq 2 ]
}

@test "audit: edit opens the files the rows name, a finding's PATH:LINE too; rescan scans what the mode lists" {
  : > "$BATS_TEST_TMPDIR/my file.sh"
  printf '#!/usr/bin/env bash\nprintf "[%%s]" "$@"\n' > "$BATS_TEST_TMPDIR/bin/ed1"
  chmod +x "$BATS_TEST_TMPDIR/bin/ed1"
  VISUAL="" EDITOR=ed1 run "$MODS/audit/actions.sh" edit "findings:scripts:s.lint:$BATS_TEST_TMPDIR/my file.sh:3" "configs:$BATS_TEST_TMPDIR" tasks:7
  [ "$output" = "[$BATS_TEST_TMPDIR/my file.sh][$BATS_TEST_TMPDIR]" ]
  VISUAL="" EDITOR=ed1 run "$MODS/audit/actions.sh" edit findings:system:disk.full:kernel tasks:7
  [ "$status" -ne 0 ]
  [[ "$output" == *"no file to edit there"* ]]
  for m in tasks repos bins runtimes runs; do FZX_MODE=$m "$MODS/audit/actions.sh" rescan < /dev/null; done
  [ "$(calls)" = "--rescan
repos --rescan --summary
packages --rescan --summary
packages runtimes --force" ]
}

@test "audit: menu entries only with audit on PATH, with counts of the quick lists" {
  load_libs log config menu
  fzx::menu_entries audit "$FZX_REPO/modules/audit"
  [[ " ${FZX_ENTRY_TARGETS[*]} " == *" audit audit:findings audit:repos "* ]]
  audit::applicable audit
  [ "$(audit::summary audit)" = "2 open tasks" ]
  [ "$(audit::summary audit:repos)" = "1 repository" ]
  [ "$(audit::summary audit:bins)" = "1 binary" ]
  [ "$(audit::summary audit:configs)" = "0 orphans" ]
  # too slow for the menu: every command read, a look at the machine
  : > "$BATS_TEST_TMPDIR/calls"
  [ -z "$(audit::summary audit:findings)$(audit::summary audit:runtimes)" ]
  [ ! -s "$BATS_TEST_TMPDIR/calls" ]
  touch "$BATS_TEST_TMPDIR/audit-fail"
  run audit::summary audit
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "audit: under fzx: every mode resolves, enter prints the refs, the preview gets the id and the row" {
  stub_fzf
  for m in tasks findings repos scripts bins runtimes configs runs fixes; do
    run "$FZX" -m "audit:$m" --dry-run
    [ "$status" -eq 0 ]
  done
  [[ "$output" == *"--accept-nth=2"* && "$output" == *"_cb preview"*"{1}"*"{3}"* ]]
}

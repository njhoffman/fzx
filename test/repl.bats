#!/usr/bin/env bats
# the repl module: a filter typed as the query, run over a file or piped input; rows, preview, actions, sandboxes

load test_helper

REPL="$(readlink -f "$BATS_TEST_DIRNAME/../modules/repl")"

setup() {
  setup_fzx
  export NO_COLOR=1
  printf '%s\n' '{"a":{"b":[1,{"c":2}]},"d":"x"}' > "$BATS_TEST_TMPDIR/t.json"
  printf 'a 1\nb 2\nc 3\n' > "$BATS_TEST_TMPDIR/l.txt"
}

@test "rows: jq lists the document's paths, once each; the line modes the lines, numbered; no input or bad JSON: a note" {
  FZX_MODE=jq run "$REPL/source.sh" "$BATS_TEST_TMPDIR/t.json"
  [ "$output" = $'.a\t.a\n.a.b\t.a.b\n.a.b[]\t.a.b[]\n.a.b[].c\t.a.b[].c\n.d\t.d' ]
  FZX_MODE=awk run "$REPL/source.sh" "$BATS_TEST_TMPDIR/l.txt"
  [ "$output" = $'1\ta 1\n2\tb 2\n3\tc 3' ]
  FZX_MODE=awk run "$REPL/source.sh"
  [[ "$output" == $'\t'*"no input: fzx repl:awk FILE, or cmd | fzx -m repl:awk"* ]]
  FZX_MODE=jq run "$REPL/source.sh" "$BATS_TEST_TMPDIR/l.txt"
  [ "$status" -eq 0 ]
  [[ "$output" == $'\tnot JSON: '* ]]
}

@test "preview: the filter's output, its errors after; jq, awk, sed, grep" {
  run "$REPL/preview.sh" '.a.b[1].c' "$BATS_TEST_TMPDIR/t.json"
  [ "$output" = 2 ]
  FZX_MODE=awk run "$REPL/preview.sh" '{ s += $2 } END { print s }' "$BATS_TEST_TMPDIR/l.txt"
  [ "$output" = 6 ]
  FZX_MODE=sed run "$REPL/preview.sh" 's/([a-z]) ([0-9])/\2\1/' "$BATS_TEST_TMPDIR/l.txt"
  [ "$output" = $'1a\n2b\n3c' ]
  FZX_MODE=grep run "$REPL/preview.sh" '^b|3$' "$BATS_TEST_TMPDIR/l.txt"
  [ "$output" = $'b 2\nc 3' ]
  # an empty pattern passes everything; no match is not an error
  FZX_MODE=grep run "$REPL/preview.sh" '' "$BATS_TEST_TMPDIR/l.txt"
  [ "${#lines[@]}" -eq 3 ]
  FZX_MODE=grep run "$REPL/preview.sh" 'zzz' "$BATS_TEST_TMPDIR/l.txt"
  [ -z "$output" ]
  # a half-typed filter: its error
  run "$REPL/preview.sh" '.a |' "$BATS_TEST_TMPDIR/t.json"
  [[ "$output" == *"error"* ]]
  run "$REPL/preview.sh" '.' ""
  [[ "$output" == "no input"* ]]
}

@test "sandboxes: awk cannot run commands or write files, sed cannot either, as the query is typed" {
  cd "$BATS_TEST_TMPDIR"
  FZX_MODE=awk run "$REPL/preview.sh" '{ system("touch pwned") }' "$BATS_TEST_TMPDIR/l.txt"
  [[ "$output" == *"sandbox"* ]]
  FZX_MODE=awk run "$REPL/preview.sh" '{ print > "pwned" }' "$BATS_TEST_TMPDIR/l.txt"
  FZX_MODE=sed run "$REPL/preview.sh" 'w pwned' "$BATS_TEST_TMPDIR/l.txt"
  [[ "$output" == *"sandbox"* ]]
  FZX_MODE=sed run "$REPL/preview.sh" '1e touch pwned' "$BATS_TEST_TMPDIR/l.txt"
  [ ! -e pwned ] || false
}

@test "sh: nothing runs as it is typed; the run transform runs it, and the preview shows it until the query changes" {
  cd "$BATS_TEST_TMPDIR"
  export FZX_MODE=sh FZX_SESSION_DIR="$BATS_TEST_TMPDIR/s"
  mkdir -p "$FZX_SESSION_DIR"
  run "$REPL/preview.sh" 'touch pwned' "$BATS_TEST_TMPDIR/l.txt"
  [[ "$output" == *"alt-e runs the pipeline"* ]]
  [ ! -e pwned ] || false
  run bash -c "source '$FZX_REPO/lib/core.sh'; fzx::require log config; source '$REPL/actions.sh'; repl::transform run 'sort -r | head -2' '$BATS_TEST_TMPDIR/l.txt'"
  [ "$output" = refresh-preview ]
  run "$REPL/preview.sh" 'sort -r | head -2' "$BATS_TEST_TMPDIR/l.txt"
  [ "$output" = $'c 3\nb 2' ]
  run "$REPL/preview.sh" 'sort' "$BATS_TEST_TMPDIR/l.txt"
  [ "${lines[0]}" = "ran: sort -r | head -2  (alt-e runs the query)" ]
}

@test "actions: result prints the output; command the command line, the query single-quoted, the file only when given" {
  run "$REPL/actions.sh" result '.d' "$BATS_TEST_TMPDIR/t.json"
  [ "$output" = '"x"' ]
  run "$REPL/actions.sh" command ".a | select(.x == \"it's\")" "$BATS_TEST_TMPDIR/t.json" "$BATS_TEST_TMPDIR/t.json"
  [ "$output" = "jq '.a | select(.x == \"it'\\''s\")' $BATS_TEST_TMPDIR/t.json" ]
  FZX_MODE=awk run "$REPL/actions.sh" command '{ print $1 }' "$BATS_TEST_TMPDIR/l.txt" ''
  [ "$output" = "awk '{ print \$1 }'" ]
  FZX_MODE=sh run "$REPL/actions.sh" command 'sort | uniq -c' "$BATS_TEST_TMPDIR/l.txt" "$BATS_TEST_TMPDIR/l.txt"
  [ "$output" = "{ sort | uniq -c; } < $BATS_TEST_TMPDIR/l.txt" ]
  # as it ran, whatever its shape: one command, a comment at the end, a query that looks like a switch
  FZX_MODE=sh run "$REPL/actions.sh" command 'sort -r' "$BATS_TEST_TMPDIR/l.txt" "$BATS_TEST_TMPDIR/l.txt"
  [ "$output" = "sort -r < $BATS_TEST_TMPDIR/l.txt" ]
  FZX_MODE=sh run "$REPL/actions.sh" command 'head -1 | cat # one' "$BATS_TEST_TMPDIR/l.txt" "$BATS_TEST_TMPDIR/l.txt"
  [ "$(bash -c "$output")" = "a 1" ]
  FZX_MODE=grep run "$REPL/actions.sh" command '-v' "$BATS_TEST_TMPDIR/l.txt" "$BATS_TEST_TMPDIR/l.txt"
  [[ "$output" == *" -- '-v' "* || "$output" == *" -- -v "* ]]
  # the transform for tab: the path as the query
  run bash -c "source '$FZX_REPO/lib/core.sh'; source '$REPL/actions.sh'; repl::transform path '.a.b[]'"
  [ "$output" = 'change-query:.a.b[]' ]
}

@test "piped input: the rows of the spool as the stdin machinery takes them (ID, line, shown)" {
  run bash -c "source '$FZX_REPO/lib/core.sh'; source '$REPL/source.sh'; FZX_MODE=jq repl::stdin_rows < '$BATS_TEST_TMPDIR/t.json' | head -2"
  [ "$output" = $'.a\t.a\t.a\n.a.b\t.a.b\t.a.b' ]
  run bash -c "source '$FZX_REPO/lib/core.sh'; source '$REPL/source.sh'; FZX_MODE=awk repl::stdin_rows < '$BATS_TEST_TMPDIR/l.txt' | head -1"
  [ "$output" = $'1\ta 1\ta 1' ]
  # a line with tabs of its own stays whole
  run bash -c "source '$FZX_REPO/lib/core.sh'; source '$REPL/source.sh'; printf 'a\tb\t\tc\n' | FZX_MODE=awk repl::stdin_rows"
  [ "$output" = $'1\ta\tb\t\tc\ta\tb\t\tc' ]
}

@test "under fzx: the mode's starting query, a history per tool, the preview on the query; awk is not filtered by it" {
  stub_fzf
  run "$FZX" -m repl:jq "$BATS_TEST_TMPDIR/t.json"
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --query=. "* ]]
  [[ " ${FZF_ARGS[*]} " == *" --history=$FZX_STATE_DIR/history/repl-jq "* ]]
  [[ " ${FZF_ARGS[*]} " != *" --disabled "* ]]
  [[ "${FZF_ARGS[*]}" == *"_cb preview {q} $BATS_TEST_TMPDIR/t.json"* ]]
  run "$FZX" -m repl:awk "$BATS_TEST_TMPDIR/l.txt"
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --disabled "* && " ${FZF_ARGS[*]} " == *" --query={ print } "* ]]
}

@test "under fzx: a typed query comes back over the mode's starting one, a cleared one too" {
  stub_fzf
  run "$FZX" --keep -m repl:jq "$BATS_TEST_TMPDIR/t.json"
  local sid
  sid="$(< "$BATS_TEST_TMPDIR/fzf.session")"
  last_query() { read_fzf_args; local a q=none; for a in "${FZF_ARGS[@]}"; do [[ "$a" == --query=* ]] && q="${a#--query=}"; done; printf '<%s>' "$q"; }
  [ "$(last_query)" = "<.>" ]
  printf '.a.b' > "$FZX_RUNTIME_DIR/sessions/$sid/state/query"
  run "$FZX" --resume "$sid"
  [ "$(last_query)" = "<.a.b>" ]
  : > "$FZX_RUNTIME_DIR/sessions/$sid/state/query"
  run "$FZX" --resume "$sid"
  [ "$(last_query)" = "<>" ]
  run "$FZX" -m repl:jq --query=.x "$BATS_TEST_TMPDIR/t.json"
  [ "$(last_query)" = "<.x>" ]
}

@test "paths: keys that are not identifiers quoted, so each path runs as a jq filter" {
  printf '%s\n' '{"my-key":1,"a.b":{"0x":[3]},"x":[{"y":1}]}' > "$BATS_TEST_TMPDIR/k.json"
  FZX_MODE=jq run "$REPL/source.sh" "$BATS_TEST_TMPDIR/k.json"
  [ "$(cut -f1 <<< "$output" | tr '\n' ' ')" = '.["my-key"] .["a.b"] .["a.b"]["0x"] .["a.b"]["0x"][] .x .x[] .x[].y ' ]
  while IFS=$'\t' read -r p _; do jq -e "$p" "$BATS_TEST_TMPDIR/k.json" > /dev/null; done <<< "$output"
}

@test "modes: one whose tool is missing is left out; sh runs on alt-e (alt-r is the soft reload); alt-up and alt-down step the history" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  for t in jq gawk sed grep bash dirname; do ln -s "$(command -v "$t")" "$BATS_TEST_TMPDIR/bin/$t"; done
  run env -u FZX_COMPONENTS_ALL PATH="$BATS_TEST_TMPDIR/bin" "$BASH" "$REPL/components.tsv"
  [ "$(awk '$1 == "mode" { print $2 }' <<< "$output" | tr '\n' ' ')" = "jq awk sed grep sh " ]
  # the man page and the completions list every mode
  run env FZX_COMPONENTS_ALL=1 PATH="$BATS_TEST_TMPDIR/bin" "$BASH" "$REPL/components.tsv"
  [ "$(awk '$1 == "mode" { print $2 }' <<< "$output" | tr '\n' ' ')" = "jq yq awk sed grep sh " ]
  stub_fzf
  run "$FZX" -m repl:sh "$BATS_TEST_TMPDIR/l.txt"
  read_fzf_args
  local a run=""
  for a in "${FZF_ARGS[@]}"; do [[ "$a" == *"transform run"* ]] && run+="${a%%:*} "; done
  [ "$run" = "alt-e " ]
  [[ " ${FZF_ARGS[*]} " == *" alt-up:prev-history "* && " ${FZF_ARGS[*]} " == *" alt-down:next-history "* ]] || false
}

@test "a filter that does not end is stopped, its output cut; yq takes a query with a dash as an expression" {
  FZX_MODE=awk FZX_REPL_TIMEOUT=1 run timeout 20 "$REPL/preview.sh" 'BEGIN { while (1); }' "$BATS_TEST_TMPDIR/l.txt"
  [[ "$output" == *"stopped after 1 seconds"* ]]
  FZX_MODE=awk FZX_REPL_MAX_KB=1 run timeout 20 "$REPL/preview.sh" 'BEGIN { while (1) print "y" }' "$BATS_TEST_TMPDIR/l.txt"
  [[ "$output" == *"cut at 1 KB (FZX_REPL_MAX_KB)" && "${#output}" -lt 1200 ]]
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/usr/bin/env bash\nprintf "%%s|" "$@"\n' > "$BATS_TEST_TMPDIR/bin/yq"
  chmod +x "$BATS_TEST_TMPDIR/bin/yq"
  PATH="$BATS_TEST_TMPDIR/bin:$PATH" FZX_MODE=yq run "$REPL/preview.sh" '-i' "$BATS_TEST_TMPDIR/l.txt"
  [[ "$output" == *"eval|--|-i|$BATS_TEST_TMPDIR/l.txt|"* ]]
}

@test "rows: input without paths, or without lines, is a note" {
  echo 5 > "$BATS_TEST_TMPDIR/five.json"
  FZX_MODE=jq run "$REPL/source.sh" "$BATS_TEST_TMPDIR/five.json"
  [ "$output" = $'\tno paths: the input is a single value, or empty' ]
  : > "$BATS_TEST_TMPDIR/none.txt"
  FZX_MODE=sed run "$REPL/source.sh" "$BATS_TEST_TMPDIR/none.txt"
  [ "$output" = $'\tthe input is empty' ]
}

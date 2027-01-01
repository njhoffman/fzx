#!/usr/bin/env bats
# fzx --help in help-format v1 (lib/help.sh): every page's layout, the ways to ask for one, width, color and speed;
# the completion data (summaries, topic pages, examples); the bash completion; the README block

load test_helper

setup() {
  setup_fzx
}

# pages: every command page's words after "fzx" (empty: the top-level page), a line each
pages() { bash -c 'source "$1/lib/core.sh"; fzx::require help; fzx::help_names' _ "$FZX_REPO" | sed 's/^fzx *//'; }

# spec: the help's spec
spec() { bash -c 'source "$1/lib/core.sh"; fzx::require help; fzx::help_spec' _ "$FZX_REPO"; }

@test "every page: line 1 NAME - summary (at most 70, no final period); its sections in order, each after a blank line" {
  local p out bad="" order
  while IFS= read -r p; do
    # shellcheck disable=SC2086
    out="$(NO_COLOR=1 "$FZX" help $p)" || { bad+="[$p: exit $?]"; continue; }
    local first="${out%%$'\n'*}" name="fzx${p:+ $p}"
    [[ "$first" == "$name - "* ]] || bad+="[$p: line 1: $first]"
    local sum="${first#"$name - "}"
    ((${#sum} <= 70)) || bad+="[$p: summary ${#sum} long]"
    [[ "$sum" != *. ]] || bad+="[$p: final period]"
    # the headings: at column 0, ending in a colon, from the list, in its order, each after a blank line
    order="$(awk 'NR > 1 && /^[^ ]/ && /:$/ { print }' <<< "$out" | tr '\n' ' ')"
    awk -v o="$order" 'BEGIN {
      n = split("Usage: Description: Commands: Arguments: Switches: Environment: Files: Examples: See also:", all, " ")
      m = split(o, got, " "); j = 1
      for (i = 1; i <= m; i++) { if (got[i] == "also:") continue; while (j <= n && all[j] != got[i]) j++; if (j > n) exit 1 }
    }' || bad+="[$p: sections $order]"
    [[ "$order" == "Usage: "* ]] || bad+="[$p: no Usage first]"
    awk 'NR > 2 && /^[A-Z][a-z ]*:$/ && prev != "" { exit 1 } { prev = $0 }' <<< "$out" || bad+="[$p: no blank before a heading]"
    # bodies indented 2 (the top-level page ends with its pointer line)
    awk 'NR > 1 && NF && !/^[A-Z][a-z ]*:$/ && !/^  / && !/^Run fzx / { exit 1 }' <<< "$out" || bad+="[$p: body not indented]"
  done < <(pages)
  [ -z "$bad" ] || { echo "$bad"; return 1; }
}

@test "--help, -h and help SUB print the same to stdout and exit 0; for every command and those under it" {
  local p a b c bad=""
  while IFS= read -r p; do
    [[ -n "$p" ]] || continue
    # shellcheck disable=SC2086
    a="$(NO_COLOR=1 "$FZX" $p --help 2> /dev/null)" || bad+="[$p --help]"
    # shellcheck disable=SC2086
    b="$(NO_COLOR=1 "$FZX" $p -h 2> /dev/null)" || bad+="[$p -h]"
    # shellcheck disable=SC2086
    c="$(NO_COLOR=1 "$FZX" help $p 2> /dev/null)" || bad+="[help $p]"
    [[ "$a" == "$b" && "$a" == "$c" && -n "$a" ]] || bad+="[$p differs]"
  done < <(pages | grep -v '^\(left\|right\|up\|down\)$')
  [ -z "$bad" ] || { echo "$bad"; return 1; }
  # the top level, and help after a command's arguments
  [ "$(NO_COLOR=1 "$FZX" --help)" = "$(NO_COLOR=1 "$FZX" help)" ]
  [ "$(NO_COLOR=1 "$FZX" -h)" = "$(NO_COLOR=1 "$FZX" help)" ]
  [ "$(NO_COLOR=1 "$FZX" stats --since 7d --help)" = "$(NO_COLOR=1 "$FZX" help stats)" ]
  [ "$(NO_COLOR=1 "$FZX" debug tail SID -h)" = "$(NO_COLOR=1 "$FZX" help debug tail)" ]
  # after "--" it is an argument, not a request for help
  run "$FZX" jump -- --help
  [[ "$output" != *"Usage:"* ]]
}

@test "help does nothing else: no session, state or cache written, works with a broken config" {
  mkdir -p "$FZX_CONFIG_DIR"
  printf 'this is not bash (\n' > "$FZX_CONFIG_DIR/config.sh"
  run "$FZX" --help
  [ "$status" -eq 0 ]
  run "$FZX" stats --help
  [ "$status" -eq 0 ]
  run "$FZX" git --help
  [ "$status" -eq 0 ]
  [ -z "$(find "$FZX_RUNTIME_DIR" "$FZX_STATE_DIR" "$FZX_CACHE_DIR" -type f 2> /dev/null | grep -v complete-targets)" ]
}

@test "an unknown command, module or mode: an error on stderr, exit non-zero" {
  run --separate-stderr "$FZX" help nope
  [ "$status" -eq 2 ]
  [ -z "$output" ]
  [[ "$stderr" == *"no such command or module: nope"* ]]
  run --separate-stderr "$FZX" help git:nope
  [ "$status" -ne 0 ]
  run --separate-stderr "$FZX" nope --help
  [ "$status" -ne 0 ]
  [ -z "$output" ]
  # a word that names no command of a command that has commands; an operand still gets the command's page
  run --separate-stderr "$FZX" help debug nosuch
  [ "$status" -eq 2 ] && [ -z "$output" ] || false
  [[ "$stderr" == "fzx: debug: no such command: nosuch; fzx debug --help" ]]
  run --separate-stderr "$FZX" debug nosuch --help
  [ "$status" -eq 2 ] && [ -z "$output" ] || false
  run env NO_COLOR=1 "$FZX" help preview some/path
  [ "$status" -eq 0 ] && [[ "${lines[0]}" == "fzx preview - "* ]] || false
  # the commands that check their own words print the spec's page on stderr, after what was wrong
  run --separate-stderr env NO_COLOR=1 "$FZX" debug nosuch
  [ "$status" -eq 2 ] && [ -z "$output" ] || false
  [[ "$stderr" == "fzx: debug: no such command: nosuch"$'\n'"fzx debug - "* ]]
  run --separate-stderr env NO_COLOR=1 "$FZX" stats --bogus
  [ "$status" -eq 2 ] && [[ "$stderr" == *$'\n'"fzx stats - "* ]] || false
  run --separate-stderr env NO_COLOR=1 "$FZX" bench --bogus
  [ "$status" -eq 2 ] && [[ "$stderr" == *$'\n'"fzx bench - "* ]] || false
}

@test "a module's page: fzx MODULE --help, -m MODULE --help, help MODULE; a mode's line 1 is its own and comes first" {
  local a b c
  a="$(NO_COLOR=1 "$FZX" git --help)"
  b="$(NO_COLOR=1 "$FZX" -m git --help)"
  c="$(NO_COLOR=1 "$FZX" help git)"
  [ "$a" = "$b" ] && [ "$a" = "$c" ] || false
  [[ "${a%%$'\n'*}" == "fzx git - "* ]]
  [[ "$a" == *$'Arguments:\n  git:status '* && "$a" == *"Keys:"*"alt-s"* && "$a" == *"Global switches: fzx --help"* ]]
  run env NO_COLOR=1 "$FZX" help git:branches
  [ "${lines[0]}" = "fzx git:branches - local and remote branches" ]
  [[ "$output" == *$'Arguments:\n  git:branches '* ]]
  # a mode's page: a key scoped by mode shows that mode's part, and keys of other modes only are left out
  run env NO_COLOR=1 "$FZX" help git:log
  [[ "$output" == *"alt-k   cherry-pick the selected commits"* ]]
  [[ "$output" != *"log, reflog:"* && "$output" != *"stash:"* && "$output" != *"stage the selected files"* ]]
  run env NO_COLOR=1 "$FZX" help git
  [[ "$output" == *"stage the selected files"* ]]
  # piped into a module the help still wins
  run env NO_COLOR=1 "$FZX" --help git
  [[ "${lines[0]}" == "fzx git - "* ]]
}

@test "width: FZF_PREVIEW_COLUMNS, then COLUMNS, at most 100, 80 unknown; wrapped descriptions keep their column" {
  local w p long
  for w in 50 72 100; do
    while IFS= read -r p; do
      # shellcheck disable=SC2086
      long="$(FZF_PREVIEW_COLUMNS=$w NO_COLOR=1 "$FZX" help $p | awk -v w=$w 'NR > 1 && length($0) > w && $0 !~ /^  [^ ]*[^ ] *$/ && $0 !~ /^      / && $0 !~ /^  fzx /')"
      [ -z "$long" ] || { echo "$p at $w: $long"; return 1; }
    done < <(pages)
  done
  [ "$(FZF_PREVIEW_COLUMNS=60 COLUMNS=120 NO_COLOR=1 "$FZX" help stats)" = "$(COLUMNS=60 NO_COLOR=1 "$FZX" help stats)" ]
  [ "$(COLUMNS=300 NO_COLOR=1 "$FZX" --help)" = "$(COLUMNS=100 NO_COLOR=1 "$FZX" --help)" ]
  [ "$(env -u COLUMNS NO_COLOR=1 "$FZX" --help)" = "$(COLUMNS=80 NO_COLOR=1 "$FZX" --help)" ]
  # a switch's wrapped description continues in its column, never back at column 2
  run bash -c "COLUMNS=60 NO_COLOR=1 '$FZX' --help | sed -n '/^Switches:/,/^\$/p'"
  local col="" line c entry='^(  -[^ ].*[^ ]  +)[^ ]' cont='^( +)[^ ]'
  for line in "${lines[@]:1}"; do
    if [[ "$line" =~ $entry ]] && ((${#BASH_REMATCH[1]} < 30)); then
      c=${#BASH_REMATCH[1]}
    elif [[ "$line" =~ $cont ]]; then
      c=${#BASH_REMATCH[1]}
      ((c > 2)) || { echo "back at column 2: $line"; return 1; }
    fi
    [[ -z "$col" || "$c" == "$col" ]] || { echo "column $c, not $col: $line"; return 1; }
    col="$c"
  done
}

@test "color: on with CLICOLOR_FORCE=1 or a terminal, off with NO_COLOR; the same layout without the escapes" {
  run env CLICOLOR_FORCE=1 "$FZX" --help
  [[ "$output" == *$'\e[1mUsage:'* && "$output" == *$'\e[38;5;73m'* ]]
  local plain
  plain="$(NO_COLOR=1 "$FZX" --help)"
  [ "$(CLICOLOR_FORCE=1 "$FZX" --help | sed 's/\x1b\[[0-9;]*m//g')" = "$plain" ]
  [ "$(CLICOLOR_FORCE=1 "$FZX" git --help | sed 's/\x1b\[[0-9;]*m//g')" = "$(NO_COLOR=1 "$FZX" git --help)" ]
  run env CLICOLOR_FORCE=1 NO_COLOR=1 "$FZX" --help
  [[ "$output" != *$'\e['* ]]
  # piped, by default: plain
  run "$FZX" --help
  [[ "$output" != *$'\e['* ]]
  command -v script > /dev/null || skip "no script command"
  run script -qec "'$FZX' stats --help" /dev/null
  [[ "$output" == *$'\e[1mSwitches:'* ]]
  # no underlines: previews draw none
  [[ "$output" != *$'\e[4m'* && "$output" != *';4m'* ]]
}

@test "speed: every page under 300 ms (a warning), never over 2 s" {
  local p t0 t1 ms slow="" most
  while IFS= read -r p; do
    t0="${EPOCHREALTIME/./}"
    # shellcheck disable=SC2086
    "$FZX" help $p > /dev/null
    t1="${EPOCHREALTIME/./}"
    ms=$(((t1 - t0) / 1000))
    time_limit most 2000 20000
    ((ms <= most)) || { echo "fzx help $p: $ms ms"; return 1; }
    ((ms <= 300)) || slow+=" [$p: ${ms}ms]"
  done < <(pages; echo git; echo files:grep)
  [ -z "$slow" ] || printf '# warning: slow help:%s\n' "$slow" >&3
}

@test "completion data: every command, switch and argument described; every literal value a topic with a page" {
  local out
  out="$(spec | awk -F'\t' '
    $1 == "%" { topic[$2] = 1 }
    $1 == "@" || $1 == "%" { c = $2; if ($3 == "") print "no summary: " c; next }
    ($1 == "s" || $1 == "a" || $1 == "e" || $1 == "f" || $1 == "x") && $3 == "" { print "no description: " c " " $2 }
    $1 == "s" || $1 == "a" { comp[c " " $2] = $4 }
    END {
      for (k in comp) if (comp[k] ~ /^\(/) {
        n = split(substr(comp[k], 2, length(comp[k]) - 2), w, " ")
        for (i = 1; i <= n; i++) if (!(w[i] in topic) && !(("fzx " w[i]) in pagelike)) list[k] = list[k] " " w[i]
      }
      for (k in list) print "literal without a topic: " k ":" list[k]
    }')"
  # the help operand lists commands: each has a page
  local w
  for w in $(spec | awk -F'\t' '$1 == "a" && $2 == "COMMAND" { gsub(/[()]/, "", $4); print $4 }'); do
    "$FZX" help "$w" > /dev/null 2>&1 || out+=$'\n'"no page: $w"
  done
  out="$(grep -v 'literal without a topic: fzx help COMMAND' <<< "$out" || :)"
  [ -z "$out" ] || { echo "$out"; return 1; }
  # topic pages: Usage, Description, Examples
  for w in $(spec | awk -F'\t' '$1 == "%" { print $2 }'); do
    run env NO_COLOR=1 "$FZX" help "$w"
    [ "$status" -eq 0 ]
    [[ "${lines[0]}" == "fzx $w - "* && "$output" == *"Usage:"*"Description:"*"Examples:"* ]]
  done
  # every module and mode the completion offers is described, and has a page
  run bash -c "FZX_COMPONENTS_ALL=1 '$FZX' _complete targets | awk -F'\t' '\$2 == \"\"'"
  [ -z "$output" ]
}

@test "examples: whole fzx commands at indent 2, their explanation at indent 6" {
  local bad
  bad="$(spec | awk -F'\t' '$1 == "x" && $2 !~ /^fzx( |$)/ { print $2 }')"
  [ -z "$bad" ] || { echo "$bad"; return 1; }
  run bash -c "NO_COLOR=1 '$FZX' help debug | sed -n '/^Examples:/,/^\$/p'"
  [ "${lines[1]}" = "  fzx debug tail" ]
  [[ "${lines[2]}" == "      Follow the log"* ]]
}

@test "completion bash: commands and modules, a command's commands, switches, their values and operands" {
  "$FZX" completion bash > "$BATS_TEST_TMPDIR/fzx.bash"
  bash -n "$BATS_TEST_TMPDIR/fzx.bash"
  # comp <words...>: what the completion offers for the last word, the line split as readline splits it (blanks,
  # and a run of COMP_WORDBREAKS characters such as : and = a word of its own); a reply replaces the text after
  # the last break
  cat > "$BATS_TEST_TMPDIR/comp.sh" << 'EOF'
source "$1"
shift
COMP_WORDBREAKS=$' \t\n"\'><=;|&(:'
COMP_LINE="$*"
COMP_POINT=${#COMP_LINE}
COMP_WORDS=()
for w in "$@"; do
  while [[ "$w" =~ ^([^:=]*)([:=]+)(.*)$ ]]; do
    [[ -n "${BASH_REMATCH[1]}" ]] && COMP_WORDS+=("${BASH_REMATCH[1]}")
    COMP_WORDS+=("${BASH_REMATCH[2]}")
    w="${BASH_REMATCH[3]}"
  done
  [[ -n "$w" || "${#COMP_WORDS[@]}" -eq 0 || "$*" == *" " ]] && COMP_WORDS+=("$w")
done
COMP_CWORD=$((${#COMP_WORDS[@]} - 1))
_fzx
printf '%s\n' "${COMPREPLY[@]}" | sort | tr '\n' ' '
EOF
  comp() { PATH="$FZX_REPO/bin:$PATH" bash "$BATS_TEST_TMPDIR/comp.sh" "$BATS_TEST_TMPDIR/fzx.bash" "$@"; }
  [[ "$(comp fzx de)" == "debug " ]]
  [[ " $(comp fzx gi) " == *" git "* ]]
  # after a : or = readline replaces only what follows it
  [[ " $(comp fzx git:) " == *" branches "* ]]
  [ "$(comp fzx git:bran)" = "branches " ]
  [ "$(comp fzx debug t)" = "tail " ]
  [[ " $(comp fzx --sp) " == *" --split= "* ]]
  [ "$(comp fzx --split=l)" = "left " ]
  [[ " $(comp fzx --to=) " == *" left "* && " $(comp fzx --to=) " != *" debug "* ]]
  [[ " $(comp fzx stats --module g) " == *" git "* ]]
  [[ " $(comp fzx stats --) " == *" --since= "* && " $(comp fzx stats --) " == *" --module= "* ]]
  [ "$(comp fzx completion "")" = "bash zsh " ]
  [[ " $(comp fzx help "") " == *" debug "* && " $(comp fzx help "") " == *" git "* ]]
  # a command's own commands after it, no modules
  [ "$(comp fzx help debug "")" = "attach ls send state tail " ]
  [ "$(comp fzx help gc "")" = " " ] || [ -z "$(comp fzx help gc "" | tr -d ' ')" ]
  [[ " $(comp fzx rows fi) " == *" files:grep "* ]]
  [ "$(comp fzx rows files:gr)" = "grep " ]
}

@test "README: its usage block is fzx --help (just readme); the man page from the same spec" {
  run bash -c "awk '/<!-- fzx-help:start -->/ { on = 1; next } /<!-- fzx-help:end -->/ { on = 0 } on' '$FZX_REPO/README.md'"
  [ "$output" = "$("$FZX" _readme)" ]
  run "$FZX" _man
  [[ "$output" == *".SH COMMANDS"* && "$output" == *"fzx debug tail"* && "$output" == *"\\-\\-quiet"* ]]
}

@test "the examples of the commands that only read (config, keys, rows, preview, preview-item, help, stats) run and exit 0" {
  local cmd n=0 bad=""
  while IFS=$'\t' read -r _ cmd _; do
    [[ "$cmd" =~ ^fzx\ (config|keys|rows|preview|preview-item|help|stats)( |$) ]] || continue
    (( ++n ))
    (cd "$FZX_REPO" && PATH="$FZX_REPO/bin:$PATH" bash -c "$cmd" > /dev/null 2>&1) || bad+="$cmd (exit $?)"$'\n'
  done < <(grep $'^x\t' "$FZX_REPO/lib/help.sh")
  [ "$n" -ge 8 ]
  [ -z "$bad" ] || { printf 'examples that fail:\n%s' "$bad"; return 1; }
}

@test "a bad switch or a missing operand: an error naming it, the command's help on stderr, exit 2" {
  local c
  for c in "gc --bogus" "rows" "preview-item ps" "debug send" "stats --bogus" "stats --since" "stats --module --raw"; do
    run --separate-stderr bash -c "\"$FZX\" $c"
    [ "$status" -eq 2 ]
    [[ "${stderr_lines[0]}" == "fzx: ${c%% -*}"* || "${stderr_lines[0]}" == "fzx: ${c%% *}"* ]] || false
    [[ "$stderr" == *$'\nUsage:\n'* && -z "$output" ]] || false
  done
}

@test "--query needs its value: never the next switch; one starting with - goes in --query=" {
  run --separate-stderr "$FZX" -m files --query --dry-run
  [ "$status" -eq 2 ]
  [[ "$stderr" == *"--query requires a value"* ]]
  run "$FZX" -m files --query=-x --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"--query=-x"* ]]
  run "$FZX" -m files --query needle --dry-run
  [[ "$output" == *"--query=needle"* ]]
}

@test "CHANGELOG.md's link references are its version headings' (just changelog-links)" {
  diff <("$FZX_REPO/docs/changelog-links.sh") "$FZX_REPO/CHANGELOG.md"
}

@test "TODO.md's status line lists every module" {
  local listed have
  listed="$(sed -n '/^Status: /,/; zsh widgets/p' "$FZX_REPO/TODO.md" | tr '\n' ' ' | sed 's/.*Modules: //; s/; zsh widgets.*//' |
    tr ',' '\n' | tr -d ' ' | sort)"
  have="$(cd "$FZX_REPO/modules" && ls -d -- */ | tr -d / | sort)"
  diff <(printf '%s\n' "$listed") <(printf '%s\n' "$have")
}

@test "help: a switch it does not have is refused" {
  run "$FZX" help --bogus
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown switch: --bogus"* ]]
}

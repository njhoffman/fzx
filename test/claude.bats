#!/usr/bin/env bats
# the claude module over a stubbed claude-projects, claude and tmux


load test_helper

CLAUDE="$(readlink -f "$BATS_TEST_DIRNAME/../modules/claude")"

setup() {
  setup_fzx
  load_libs # manifests run under the menu, with core (fzx::plural) loaded
  export FZX_ICONS=unicode
  P="$BATS_TEST_TMPDIR/projects"
  mkdir -p "$P/alpha" "$P/beta" "$P/gamma" "$BATS_TEST_TMPDIR/bin"
  printf '## 1. Next\n\n- [ ] **One.** (p3) [bug]: x\n- [x] **Done.** (p1) [bug]: y\n- [ ] **Two.** (p1) [feature]: z\n' > "$P/alpha/TODO.md"
  local now day
  now="$(date +%s)"
  day=86400
  # alpha: own git project, dirty, a session an hour ago; beta: own dotbare, no session; gamma: sessions only,
  # last session 30 days ago
  printf '%s\n' \
    "$P/alpha	alpha	git	0.2.0	main	3	1	0	2	1	0	$((now - 3600))	4	own" \
    "$P/beta	beta	dotbare	1.0.0		0	0	0	0	0	0	0	0	own" \
    "$P/gamma	gamma	plain			0	0	0	0	0	0	$((now - 30 * day))	2	sessions" > "$BATS_TEST_TMPDIR/rows"
  # claude-projects: the rows, counting its runs; show prints a marker card
  cat > "$BATS_TEST_TMPDIR/bin/claude-projects" << STUB
#!/usr/bin/env bash
echo run >> "$BATS_TEST_TMPDIR/scans"
case "\$1" in
  show) printf 'CARD %s\n' "\${@: -1}" ;;
  *) cat "$BATS_TEST_TMPDIR/rows" ;;
esac
STUB
  # claude and tmux record how they were called (and claude where)
  printf '#!/usr/bin/env bash\nprintf "%%s|%%s\\n" "$PWD" "$*" >> "%s/calls"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/claude"
  printf '#!/usr/bin/env bash\nprintf "tmux %%s\\n" "$*" >> "%s/calls"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/tmux"
  chmod +x "$BATS_TEST_TMPDIR/bin/"*
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  export CLAUDE_CONFIG_DIR="$BATS_TEST_TMPDIR/claude-config"
}

plain() { sed 's/\x1b\[[0-9;:]*m//g'; }
src() { FZX_MODE="${1:-all}" "$CLAUDE/source.sh" | plain; }
claude_fn() {
  bash -c 'source "$FZX_REPO/lib/core.sh"; fzx::require log config; fzx::config_load "$1" claude; source "$1/actions.sh"; shift; "$@"' _ "$CLAUDE" "$@"
}

@test "first open: scans into the cache; rows by last session, path first, sessions-only marked" {
  run src
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 3 ]
  [ -s "$FZX_CACHE_DIR/claude/projects" ]
  [[ "${lines[0]}" == "$P/alpha"$'\t''alpha '*'git'*'0.2.0'*'⎇ main'*'1h'*'4'*'● 3 ↑ 1 ☐ 2 !1'* ]]
  [[ "${lines[1]}" == "$P/gamma"$'\t''gamma*'*'plain'*'4w'*'2'* ]]
  [[ "${lines[2]}" == "$P/beta"$'\t''beta '*'dotbare'*'1.0.0'* ]]
}

@test "names are drawn without what misaligns a row; the path keeps them" {
  local vs thumb
  vs="$(printf '\u2764\ufe0f')" thumb="$(printf '\U1F44D\U1F3FB')"
  printf '%s\t%s\tgit\t1.0.0\tmain\t0\t0\t0\t0\t0\t0\t0\t0\town\n' "$P/$vs$thumb" "n$vs$thumb" > "$BATS_TEST_TMPDIR/rows"
  run src
  [ "$(cut -f1 <<< "$output")" = "$P/$vs$thumb" ]
  [[ "$(cut -f2 <<< "$output")" == "n$(printf '\u2764\U1F44D')"* ]]
}

@test "later opens serve the cache without scanning" {
  src > /dev/null
  src > /dev/null
  [ "$(wc -l < "$BATS_TEST_TMPDIR/scans")" -eq 1 ]
}

@test "modes: own drops sessions-only projects, active keeps recent or unfinished work" {
  run src own
  [ "${#lines[@]}" -eq 2 ] && [[ "$output" != *gamma* ]] || false
  run src active
  [ "${#lines[@]}" -eq 1 ] && [[ "${lines[0]}" == "$P/alpha"* ]] || false
  mkdir -p "$FZX_CONFIG_DIR/modules/claude"
  echo 'FZX_CLAUDE_ACTIVE_DAYS=60' > "$FZX_CONFIG_DIR/modules/claude/config.sh"
  run src active
  [ "${#lines[@]}" -eq 2 ]
}

@test "sort by name, the sorted column underlined" {
  FZX_SORT=name run src
  [[ "${lines[0]}" == *alpha* && "${lines[1]}" == *beta* && "${lines[2]}" == *gamma* ]]
  run bash -c "FZX_SORT=name '$CLAUDE/source.sh' | grep alpha"
  [[ "$output" == *$'\e[4malpha\e[0m'* ]]
  run bash -c "'$CLAUDE/source.sh' | grep alpha"
  [[ "$output" == *$'\e[4m1h\e[0m'* ]]
  # a header row (FZX_SORTED_SHOW=header) over the columns, the sorted one marked, the rows plain
  export FZX_SORTED_SHOW=header FZX_SORT_HEADER=1 FZX_SORTED_ARROWS='^ v'
  run "$CLAUDE/source.sh"
  [[ "${lines[0]}" == $'\tPROJECT '*KIND*VERSION*BRANCH*$'\e[1;38;5;45mAGE^\e[0m SESS  STATUS' ]]
  [[ "$output" != *$'\e[4m'* ]]
  local row
  row="$(grep alpha <<< "$output")"
  header_aligned 1 "${lines[0]}" KIND "$row" git
  header_aligned 1 "${lines[0]}" BRANCH "$row" "⎇"
  header_aligned 1 "${lines[0]}" AGE^ "$row" "  1h"
}

@test "refresh: once per TTL, true only when the rows changed; a failed scan keeps the cache" {
  run claude_fn claude::refresh
  [ "$status" -eq 0 ]
  run claude_fn claude::refresh
  [ "$status" -eq 1 ]
  run claude_fn claude::refresh force
  [ "$status" -eq 1 ]
  sed -i 's/0\.2\.0/0.3.0/' "$BATS_TEST_TMPDIR/rows"
  run claude_fn claude::refresh force
  [ "$status" -eq 0 ]
  grep -q 0.3.0 "$FZX_CACHE_DIR/claude/projects"
  : > "$BATS_TEST_TMPDIR/rows"
  run claude_fn claude::refresh force
  [ "$status" -eq 1 ]
  grep -q 0.3.0 "$FZX_CACHE_DIR/claude/projects"
}

@test "no claude-projects: the list fails saying why, and the menu leaves the module out" {
  rm "$BATS_TEST_TMPDIR/bin/claude-projects"
  run --separate-stderr bash -c "PATH='$BATS_TEST_TMPDIR/bin:/usr/bin:/bin' '$CLAUDE/source.sh'"
  [ "$status" -eq 1 ] && [ -z "$output" ] || false
  [ "$stderr" = "claude: claude-projects is not on PATH" ]
  run bash -c "PATH='$BATS_TEST_TMPDIR/bin:/usr/bin:/bin'; source '$CLAUDE/manifest.sh'; claude::applicable"
  [ "$status" -ne 0 ]
}

@test "summary: projects and yours, and the ones in use" {
  src > /dev/null
  run bash -c "source '$FZX_REPO/lib/core.sh'; source '$CLAUDE/manifest.sh'; claude::summary claude"
  [ "$output" = "3 projects, 2 yours" ]
  run bash -c "source '$FZX_REPO/lib/core.sh'; source '$CLAUDE/manifest.sh'; claude::summary claude:active"
  [ "$output" = "1 in use" ]
}

@test "preview: kind, version, TODO items by priority and the recent sessions' titles" {
  src > /dev/null
  local sdir="$CLAUDE_CONFIG_DIR/projects/${P//[^A-Za-z0-9-]/-}-alpha"
  mkdir -p "$sdir"
  printf '%s\n' '{"type":"user","cwd":"x"}' '{"type":"custom-title","customTitle":"alpha-work","sessionId":"s"}' \
    '{"type":"last-prompt","lastPrompt":"fix   the\nthing","sessionId":"s"}' > "$sdir/s1.jsonl"
  printf '%s\n' '{"type":"last-prompt","lastPrompt":"only a prompt","sessionId":"t"}' > "$sdir/s2.jsonl"
  touch -d '2 days ago' "$sdir/s2.jsonl"
  run bash -c "'$CLAUDE/preview.sh' '$P/alpha' | sed 's/\x1b\[[0-9;:]*m//g'"
  [ "$status" -eq 0 ]
  [[ "$output" == *'alpha  git  0.2.0'* ]]
  [[ "$output" == *'TODO (2 open, 1 P1)'*'P1 Two.'*'P3 One.'* ]]
  [[ "$output" == *'Sessions (4)'*'alpha-work'*'fix the thing'*'only a prompt'* ]]
  # an item being worked on ("- [~]") is open too, as repos and workspaces count it
  sed -i 's/^- \[ \] \*\*One/- [~] **One/' "$P/alpha/TODO.md"
  run bash -c "'$CLAUDE/preview.sh' '$P/alpha' | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == *'TODO (2 open, 1 P1)'*'P1 Two.'*'P3 One.'* ]]
}

@test "preview: a status longer than the preview is cut, not reported as too long (under pipefail, as fzx runs it)" {
  git init -q "$P/beta"
  (cd "$P/beta" && touch f{0001..4000}.txt)
  run bash -c "bash -o pipefail '$CLAUDE/preview.sh' '$P/beta' | sed 's/\x1b\[[0-9;:]*m//g'"
  [ "$status" -eq 0 ]
  [[ "$output" != *'took too long'* ]]
  [ "$(grep -c '^?? f' <<< "$output")" -eq 9 ]
}

@test "preview: a sessions-only project with no transcripts here, and a missing directory" {
  src > /dev/null
  run bash -c "'$CLAUDE/preview.sh' '$P/gamma' | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == *'gamma (sessions only)  plain'* && "$output" == *'(started in subdirectories)'* ]]
  run "$CLAUDE/preview.sh" "$P/nope"
  [ "$status" -eq 1 ]
}

# claude_config <line>: a user config for the module
claude_config() {
  mkdir -p "$FZX_CONFIG_DIR/modules/claude"
  printf '%s\n' "$1" > "$FZX_CONFIG_DIR/modules/claude/config.sh"
}

@test "claude action in tmux: workspace claude per project, --continue for resume, nothing on stdout" {
  cat > "$BATS_TEST_TMPDIR/workspace" << STUB
#!/usr/bin/env bash
printf 'workspace %s\n' "\$*" >> "$BATS_TEST_TMPDIR/calls"
echo noise
STUB
  chmod +x "$BATS_TEST_TMPDIR/workspace"
  claude_config "FZX_CLAUDE_WORKSPACE='$BATS_TEST_TMPDIR/workspace'"
  TMUX=1 run --separate-stderr "$CLAUDE/actions.sh" claude "$P/alpha" "$P/beta"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  grep -qxF "workspace claude $P/alpha" "$BATS_TEST_TMPDIR/calls"
  grep -qxF "workspace claude $P/beta" "$BATS_TEST_TMPDIR/calls"
  TMUX=1 run --separate-stderr "$CLAUDE/actions.sh" resume "$P/alpha"
  grep -qxF "workspace claude --continue $P/alpha" "$BATS_TEST_TMPDIR/calls"
  ! grep -q '^tmux new-window' "$BATS_TEST_TMPDIR/calls" || false
  # a failing workspace stops there, with its status
  printf '#!/bin/sh\nexit 3\n' > "$BATS_TEST_TMPDIR/workspace"
  TMUX=1 run "$CLAUDE/actions.sh" claude "$P/alpha"
  [ "$status" -eq 3 ]
}

@test "claude action in tmux without workspace: a window per project, named after it, in its directory" {
  claude_config 'FZX_CLAUDE_WORKSPACE=""'
  TMUX=1 run "$CLAUDE/actions.sh" claude "$P/alpha" "$P/beta"
  [ "$status" -eq 0 ]
  grep -qxF "tmux new-window -c $P/alpha -n alpha -- claude" "$BATS_TEST_TMPDIR/calls"
  grep -qxF "tmux new-window -c $P/beta -n beta -- claude" "$BATS_TEST_TMPDIR/calls"
  TMUX=1 run "$CLAUDE/actions.sh" resume "$P/alpha"
  grep -qxF "tmux new-window -c $P/alpha -n alpha -- claude --continue" "$BATS_TEST_TMPDIR/calls"
  mkdir -p "$P/x#(id)"
  TMUX=1 run "$CLAUDE/actions.sh" claude "$P/x#(id)"
  grep -qxF "tmux new-window -c $P/x##(id) -n x##(id) -- claude" "$BATS_TEST_TMPDIR/calls"
}

@test "claude action outside tmux: runs here in the first project; bad paths are refused" {
  run "$CLAUDE/actions.sh" resume "$P/beta" "$P/alpha"
  [ "$status" -eq 0 ]
  [[ "$output" == *'starting in'* ]]
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "$P/beta|--continue" ]
  run "$CLAUDE/actions.sh" claude "$P/nope"
  [ "$status" -eq 2 ]
}

@test "card action: claude-projects show per project in the pager" {
  PAGER=cat run "$CLAUDE/actions.sh" card "$P/alpha"
  [ "$status" -eq 0 ]
  [[ "$output" == *"CARD $P/alpha"* ]]
}

@test "under fzx: the scan is bound to start, enter goes to Claude (alt-enter resumes), ctrl-o opens git on the project" {
  stub_fzf
  run "$FZX" -m claude
  [ "$status" -eq 0 ]
  fzf_binds start | grep -qxF "start:+bg-transform:$FZX _cb transform refresh"
  [ "$(fzf_bind ctrl-o)" = "ctrl-o:transform:$FZX _cb nav goto git {1}" ]
  [ "$(fzf_bind alt-t)" = "alt-t:transform:$FZX _cb nav goto todos --dir {1}" ]
  [ "$(fzf_bind enter)" = "enter:become($FZX _cb action claude {+s1})" ]
  [ "$(fzf_bind alt-enter)" = "alt-enter:become($FZX _cb action resume {+s1})" ]
  run fzf_bind alt-l
  [ "$status" -ne 0 ]
  run fzf_bind alt-O
  [ "$status" -ne 0 ]
  # a picker (the zsh widget) prints the path on enter
  FZX_PRINT=1 run "$FZX" -m claude
  run fzf_bind enter
  [ "$status" -ne 0 ]
}

@test "preview: a transcript's title and prompt are kept until the file changes" {
  src > /dev/null
  local sdir="$CLAUDE_CONFIG_DIR/projects/${P//[^A-Za-z0-9-]/-}-alpha"
  mkdir -p "$sdir"
  printf '%s\n' '{"type":"custom-title","customTitle":"first-title","sessionId":"s"}' > "$sdir/s1.jsonl"
  run bash -c "'$CLAUDE/preview.sh' '$P/alpha' | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == *first-title* ]]
  [ -f "$FZX_CACHE_DIR/claude/lines/s1.jsonl" ]
  # served from the cache: jq is not asked again
  mkdir -p "$BATS_TEST_TMPDIR/nojq"
  printf '#!/bin/sh\necho jq >> "%s/jq.calls"\nexit 1\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/nojq/jq" && chmod +x "$BATS_TEST_TMPDIR/nojq/jq"
  run bash -c "PATH='$BATS_TEST_TMPDIR/nojq':\$PATH '$CLAUDE/preview.sh' '$P/alpha' | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == *first-title* ]] && [ ! -e "$BATS_TEST_TMPDIR/jq.calls" ] || false
  # the file changed: read again
  printf '%s\n' '{"type":"custom-title","customTitle":"second-title","sessionId":"s"}' >> "$sdir/s1.jsonl"
  run bash -c "'$CLAUDE/preview.sh' '$P/alpha' | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == *second-title* ]]
}

@test "preview: a session without a title shows its prompt cut, as a prompt" {
  src > /dev/null
  local sdir="$CLAUDE_CONFIG_DIR/projects/${P//[^A-Za-z0-9-]/-}-alpha" long
  mkdir -p "$sdir"
  printf -v long '%0200d' 7
  printf '{"type":"last-prompt","lastPrompt":"%s","sessionId":"t"}\n' "$long" > "$sdir/s2.jsonl"
  run bash -c "'$CLAUDE/preview.sh' '$P/alpha' | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == *"  ${long:0:80}"* && "$output" != *"${long:0:81}"* ]]
}

@test "no project in the mode: a note under the header row" {
  sed -i 's/own$/sessions/; s/\t[0-9]\{10\}\t/\t0\t/; s/\(\tmain\)\t3\t1/\1\t0\t0/' "$BATS_TEST_TMPDIR/rows"
  FZX_SORT_HEADER=1 run src own
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[1]}" = $'\tno project of yours has a CLAUDE.md' ]
  run src active
  [[ "$output" == $'\tnothing uncommitted or unpushed, and no session in the last '*' days' ]]
}

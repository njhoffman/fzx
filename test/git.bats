#!/usr/bin/env bats
# the git module, against a throwaway repository with a bare remote

load test_helper

GIT_DIR_MOD="$(readlink -f "$BATS_TEST_DIRNAME/../modules/git")"

setup() {
  setup_fzx
  load_libs # manifests run under the menu, with core (fzx::plural) loaded
  # isolate from the user's git config
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=T GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=T GIT_COMMITTER_EMAIL=t@t
  # raw diffs (delta, when installed, is the default filter)
  export FZX_GIT_DIFF_FILTER=""
  unset FZX_GIT_VIEW
  REMOTE="$BATS_TEST_TMPDIR/remote.git"
  REPO="$BATS_TEST_TMPDIR/repo"
  git init -q --bare -b main "$REMOTE"
  git init -q -b main "$REPO"
  cd "$REPO"
  echo one > a.txt
  git add a.txt && git commit -qm "first"
  git remote add origin "$REMOTE"
  git push -q -u origin main
  echo two >> a.txt && git commit -qam "second"
  git switch -qc feature && echo f > f.txt && git add f.txt && git commit -qm "feature work" && git push -q origin feature
  git switch -q main
  echo staged > s.txt && git add s.txt
  echo changed >> a.txt
  echo new > "u space.txt"
  REAL="$(pwd -P)"
}

# source output without colors; keeps the source's exit status
src() {
  local rc
  FZX_MODE="$1" "$GIT_DIR_MOD/source.sh" "${@:2}" > "$BATS_TEST_TMPDIR/src.out"
  rc=$?
  sed 's/\x1b\[[0-9;:]*m//g' "$BATS_TEST_TMPDIR/src.out"
  return "$rc"
}

@test "status: staged, modified and untracked files with absolute ids and a state icon" {
  FZX_ICONS=unicode run src status
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 3 ]
  [[ "$output" == *"$REAL/a.txt"$'\t'" M ~ a.txt"* ]]
  [[ "$output" == *"$REAL/s.txt"$'\t'"A  + s.txt"* ]]
  [[ "$output" == *"$REAL/u space.txt"$'\t'"?? ? u space.txt"* ]]
  FZX_ICONS=none run src status
  [[ "$output" == *"$REAL/a.txt"$'\t'" M a.txt"* ]]
}

@test "status: renames show the original path" {
  git commit -qm wip
  git mv a.txt b.txt
  FZX_ICONS=unicode run src status
  # a.txt also has an unstaged change, so the worktree column is M; the icon is the rename's
  [[ "$output" == *"$REAL/b.txt"$'\t'"RM > b.txt <- a.txt"* ]]
}

@test "status: works from a subdirectory and with a DIR argument" {
  mkdir sub && cd sub
  run src status
  [[ "$output" == *"$REAL/a.txt"* ]]
  cd /
  run src status "$REPO"
  [[ "$output" == *"$REAL/a.txt"* ]]
}

@test "log: current branch, --all, --rev, and the limit" {
  run src log
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" =~ ^[0-9a-f]{40}$'\t'[0-9a-f]+\ .*second$ ]]
  run src log --all
  [ "${#lines[@]}" -eq 3 ]
  run src log --rev feature
  [[ "${lines[0]}" == *"feature work" ]]
  FZX_GIT_LOG_LIMIT=1 run src log
  [ "${#lines[@]}" -eq 1 ]
}

@test "log: the tree toggle draws git's graph before the rows; a line that is only graph has an empty id" {
  git commit -qm "staged work"
  git merge -q --no-ff -m "merge feature" feature
  FZX_TOGGLES=tree run src log
  [ "$status" -eq 0 ]
  local merge hash
  merge="$(git rev-parse HEAD)"
  [[ "${lines[0]}" == "$merge"$'\t'"*   "*"merge feature" ]]
  # the feature commit on its own line of the graph, the graph's lines between them with no id
  hash="$(git rev-parse feature)"
  printf '%s\n' "${lines[@]}" | grep -q "^$hash"$'\t''| \* .*feature work$'
  printf '%s\n' "${lines[@]}" | grep -q $'^\t|'
  # every commit of the flat list is in the tree, by the same id (the graph orders them by topology)
  FZX_TOGGLES=tree FZX_MODE=log "$GIT_DIR_MOD/source.sh" | cut -f1 | grep . | sort > "$BATS_TEST_TMPDIR/tree.ids"
  FZX_TOGGLES= FZX_MODE=log "$GIT_DIR_MOD/source.sh" | cut -f1 | sort > "$BATS_TEST_TMPDIR/flat.ids"
  diff "$BATS_TEST_TMPDIR/tree.ids" "$BATS_TEST_TMPDIR/flat.ids"
  # off: no graph
  FZX_TOGGLES= run src log
  [[ "${lines[0]}" =~ ^[0-9a-f]{40}$'\t'[0-9a-f]+\ .*merge\ feature$ ]]
}

@test "log: a graph line previews nothing, and the actions and ctrl-o pass it by" {
  run prev log ""
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  local before
  before="$(git rev-parse HEAD)"
  git stash -q
  FZX_MODE=log run "$GIT_DIR_MOD/actions.sh" pick -- "" "" < /dev/null
  [ "$status" -eq 0 ]
  [ "$(git rev-parse HEAD)" = "$before" ]
}

@test "emoji: :name: in log, stash, branches and tags subjects as emoji through emojify; FZX_GIT_EMOJI=0 leaves them" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/usr/bin/env bash\nsed "s/:bug:/BUG/g"\n' > "$BATS_TEST_TMPDIR/bin/emojify"
  chmod +x "$BATS_TEST_TMPDIR/bin/emojify"
  git commit -qm "fix :bug: here"
  git tag -a v1 -m ":bug: tag"
  PATH="$BATS_TEST_TMPDIR/bin:$PATH" run src log
  [[ "${lines[0]}" == *"fix BUG here" ]]
  PATH="$BATS_TEST_TMPDIR/bin:$PATH" run src branches
  [[ "$output" == *"fix BUG here"* ]]
  PATH="$BATS_TEST_TMPDIR/bin:$PATH" run src tags
  [[ "$output" == *"BUG tag"* ]]
  FZX_GIT_EMOJI=0 PATH="$BATS_TEST_TMPDIR/bin:$PATH" run src log
  [[ "${lines[0]}" == *"fix :bug: here" ]]
  # without emojify the text stays
  PATH="/usr/bin:/bin" run src log
  [[ "${lines[0]}" == *"fix :bug: here" ]]
}

@test "diff: unstaged files by default, the work tree against --rev A, two revisions with --rev A..B" {
  # setup: s.txt staged, a.txt changed unstaged, u space.txt untracked
  FZX_ICONS=none run src diff
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 1 ]
  [ "${lines[0]}" = "$REAL/a.txt"$'\t'"M a.txt"$'\t' ]
  FZX_ICONS=none run src diff --rev HEAD
  [ "${#lines[@]}" -eq 2 ]
  [[ "$output" == *"$REAL/s.txt"$'\t'"A s.txt"* ]]
  FZX_ICONS=none run src diff --rev main..feature
  [ "$output" = "$REAL/f.txt"$'\t'"A f.txt"$'\t' ]
  FZX_ICONS=none run src diff --rev main...feature
  [ "$output" = "$REAL/f.txt"$'\t'"A f.txt"$'\t' ]
  run src diff --rev nosuch
  [ "$status" -eq 2 ]
  [[ "$output" == *"not a revision: nosuch"* ]]
}

@test "diff: a rename shows where it came from; the preview is the file's diff, alt-v its blame" {
  git commit -qam wip
  git mv a.txt b.txt && git commit -qm renamed
  FZX_ICONS=none run src diff --rev HEAD~1..HEAD
  [ "$output" = "$REAL/b.txt"$'\t'"R b.txt <- a.txt"$'\t'"a.txt" ]
  run prev_rev diff HEAD~1..HEAD "$REAL/b.txt" a.txt
  [[ "$output" == *"rename from a.txt"* && "$output" == *"rename to b.txt"* ]]
  FZX_GIT_VIEW=blame run prev_rev diff HEAD~1..HEAD "$REAL/b.txt" a.txt
  [[ "$output" == *"one"* && "$output" == *"two"* ]]
  [[ "$output" != *"diff --git"* ]]
  echo three >> b.txt
  run prev diff "$REAL/b.txt"
  [[ "$output" == *"+three"* ]]
}

@test "blame: every tracked file, at --rev too; the preview blames it, lines colored by age" {
  mkdir -p d && echo deep > d/x.txt && git add d/x.txt
  run src blame
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "${lines[@]}" | cut -f1 | tr '\n' ' ')" = "$REAL/a.txt $REAL/d/x.txt $REAL/s.txt " ]
  [[ "$output" == *"$REAL/d/x.txt"$'\t'"d/x.txt"* ]]
  # the directory dim
  grep -q $'\t\e\[38;5;244md/\e\[0mx.txt' "$BATS_TEST_TMPDIR/src.out"
  cd d
  run src blame
  [[ "$output" == *"$REAL/a.txt"* ]]
  run src blame --rev feature
  [ "$(printf '%s\n' "${lines[@]}" | cut -f1 | tr '\n' ' ')" = "$REAL/a.txt $REAL/f.txt " ]
  run src blame --rev nosuch
  [ "$status" -eq 2 ]
  cd "$REPO"
  run prev blame "$REAL/a.txt"
  [[ "${lines[0]}" == *" 1) one" && "$output" == *"Not Committed Yet"*"changed" ]]
  run prev_rev blame feature "$REAL/f.txt"
  [[ "$output" == *"1) f" ]]
}

@test "branches: local and remote, current marked, upstream tracking, no remote HEAD" {
  git -C "$REMOTE" symbolic-ref HEAD refs/heads/main
  git fetch -q origin
  git remote set-head origin main
  run src branches
  local ids
  ids="$(printf '%s\n' "${lines[@]}" | cut -f1 | sort | tr '\n' ' ')"
  [ "$ids" = "feature main origin/feature origin/main " ]
  [[ "$(printf '%s\n' "${lines[@]}" | grep $'^main\t')" == *"* main"*"[ahead 1]"* ]]
  # sorted by name: the name underlined; by last commit (the default): the date
  FZX_SORT=name run src branches
  [ "$(printf '%s\n' "${lines[@]}" | cut -f1 | tr '\n' ' ')" = "feature main origin/feature origin/main " ]
  grep -q $'\e\[32;4mfeature' "$BATS_TEST_TMPDIR/src.out"
  run src branches
  grep -q $'\e\[38;5;244;4m\(now\|[0-9]\+ minutes\?\)' "$BATS_TEST_TMPDIR/src.out"
  # a header row (FZX_SORTED_SHOW=header): the columns named over the rows, the sorted one marked
  FZX_SORTED_SHOW=header FZX_SORT_HEADER=1 FZX_SORT_DESC=1 FZX_SORTED_ARROWS='^ v' run src branches
  [[ "${lines[0]}" == $'\t  BRANCH '*'UPSTREAM '*'COMMITTEDv '*SUBJECT ]]
  grep -q $'\e\[1;38;5;45mCOMMITTEDv' "$BATS_TEST_TMPDIR/src.out"
  ! grep -q ';4m' "$BATS_TEST_TMPDIR/src.out" || false
  header_aligned 1 "${lines[0]}" UPSTREAM "$(printf '%s\n' "${lines[@]}" | grep $'^main\t')" '[ahead'
}

@test "stash: lists stashes, their age short" {
  git stash -q
  run src stash
  [ "${#lines[@]}" -eq 1 ]
  [[ "$output" == "stash@{0}"$'\t'"stash@{0} "* ]]
  [[ "$output" == *"now        WIP on "* ]]
  FZX_TOGGLES=dates=ago-min run src stash
  [[ "$output" == *"} now   WIP on "* ]]
}

@test "subjects and names are drawn without what misaligns a row; a failure keeps its status" {
  local vs thumb
  vs="$(printf '\u2764\ufe0f')" thumb="$(printf '\U1F44D\U1F3FB')"
  local plain="$(printf '\u2764') $(printf '\U1F44D')" m
  git commit -qm "love $vs $thumb"
  git stash -qm "kept $vs $thumb"
  git tag -a v1 -m "tagged $vs $thumb"
  echo "say $vs $thumb" > grep.txt && git add grep.txt
  for m in log branches reflog stash tags; do
    run -0 src "$m"
    [[ "$output" == *"$plain"* ]]
    [[ "$output" != *"$vs"* && "$output" != *"$thumb"* ]]
  done
  FZF_QUERY=say run -0 src grep
  [[ "$output" == *"$plain"* && "$output" != *"$vs"* ]]
  FZX_MODE=log run -2 "$GIT_DIR_MOD/source.sh" --bogus
}

@test "bad arguments fail with 2" {
  cd /
  run src status
  [ "$status" -eq 2 ]
  cd "$REPO"
  run src log --rev
  [ "$status" -eq 2 ]
  run src status --bogus
  [ "$status" -eq 2 ]
  run src status a b
  [ "$status" -eq 2 ]
}

# preview output without colors (diff colors split "+" from the line text)
prev() { FZX_MODE="$1" "$GIT_DIR_MOD/preview.sh" -- "$2" | sed 's/\x1b\[[0-9;:]*m//g'; }
# prev_rev <mode> <rev> <id> [extra]
prev_rev() { FZX_MODE="$1" "$GIT_DIR_MOD/preview.sh" --rev "$2" -- "${@:3}" | sed 's/\x1b\[[0-9;:]*m//g'; }

@test "preview: diff for tracked files, contents for untracked, commits, branches, stashes" {
  run prev status "$REAL/a.txt"
  [[ "$output" == *"+changed"* ]]
  run prev status "$REAL/s.txt"
  [[ "$output" == *"+staged"* ]]
  run prev status "$REAL/u space.txt"
  [[ "$output" == *untracked*new* ]]
  run prev log HEAD
  [[ "$output" == *second* ]]
  run prev branches feature
  [[ "$output" == *"feature work"* ]]
  git stash -q
  run prev stash 'stash@{0}'
  [[ "$output" == *"+changed"* ]]
}

@test "preview: FZX_GIT_DIFF_FILTER is applied to diffs" {
  FZX_GIT_DIFF_FILTER="tr a-z A-Z" FZX_MODE=log run "$GIT_DIR_MOD/preview.sh" -- HEAD
  [[ "$output" == *SECOND* ]]
}

@test "actions: stage and unstage in status, ignored in other modes" {
  FZX_MODE=status run "$GIT_DIR_MOD/actions.sh" stage -- "$REAL/a.txt" "$REAL/u space.txt"
  [ "$status" -eq 0 ]
  [ "$(git diff --cached --name-only | sort | tr '\n' ' ')" = "a.txt s.txt u space.txt " ]
  FZX_MODE=status run "$GIT_DIR_MOD/actions.sh" unstage -- "$REAL/s.txt"
  [ "$(git diff --cached --name-only | sort | tr '\n' ' ')" = "a.txt u space.txt " ]
  FZX_MODE=log run "$GIT_DIR_MOD/actions.sh" stage -- "$REAL/s.txt"
  [ "$status" -eq 0 ]
  [ "$(git diff --cached --name-only | sort | tr '\n' ' ')" = "a.txt u space.txt " ]
}

@test "actions: switch to a local branch, or track a remote one" {
  git stash -q -u
  FZX_MODE=branches run "$GIT_DIR_MOD/actions.sh" switch -- feature
  [ "$(git symbolic-ref --short HEAD)" = feature ]
  git branch -qD main
  FZX_MODE=branches run "$GIT_DIR_MOD/actions.sh" switch -- origin/main
  [ "$(git symbolic-ref --short HEAD)" = main ]
  [ "$(git rev-parse --abbrev-ref main@{upstream})" = origin/main ]
}

@test "actions: the module args select the repository" {
  cd /
  FZX_MODE=status run "$GIT_DIR_MOD/actions.sh" unstage "$REPO" -- "$REAL/s.txt"
  [ "$status" -eq 0 ]
  [ -z "$(git -C "$REPO" diff --cached --name-only)" ]
}

@test "actions: unknown action fails with 2" {
  run "$GIT_DIR_MOD/actions.sh" explode -- x
  [ "$status" -eq 2 ]
}

@test "under fzx: header, binds carrying the module args, modes switch in place" {
  stub_fzf
  run "$FZX" -m git "$REPO"
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --header=repo  main  ↑1 ↓0 origin/main "* ]]
  [ "$(fzf_flag --preview)" = "$FZX _cb preview $REPO -- {s1} {3}" ]
  [[ "$(fzf_bind alt-s)" == "alt-s:execute($FZX _cb action stage $REPO -- {+s1})+transform("*")+change-prompt("*")+reload($FZX _cb source)" ]]
  [ "$(fzf_bind alt-c)" = "alt-c:execute($FZX _cb action switch $REPO -- {+s1})+transform($FZX _cb nav restart)" ]
  load_libs log session
  fzx::session_create git "$GIT_DIR_MOD" "$REPO"
  printf '%s\0' status log branches stash > "$FZX_SESSION_DIR/meta/modes"
  run "$FZX" _cb mode next
  [[ "$output" == change-border-label*reload\(* ]]
}

@test "under fzx: ctrl-o on a branch opens its log as a child; elsewhere it does nothing" {
  load_libs log session
  fzx::session_create git "$GIT_DIR_MOD"
  printf '%s\0' status log branches stash > "$FZX_SESSION_DIR/meta/modes"
  fzx::state_set mode branches
  run "$FZX" _cb transform into -- feature
  [[ "$output" == "become:$FZX --resume "*" -m :log" ]]
  local child="${output% -m*}"
  child="${child##* }"
  mapfile -d '' -t args < "$FZX_RUNTIME_DIR/sessions/$child/meta/args"
  [ "${args[*]}" = "--rev feature $REAL" ]
  fzx::state_set mode status
  run "$FZX" _cb transform into -- "$REAL/a.txt"
  [ -z "$output" ]
}

@test "manifest: applicable only inside a work tree; stash only with stashes" {
  source "$GIT_DIR_MOD/manifest.sh"
  git::applicable git
  run git::applicable git:stash
  [ "$status" -eq 1 ]
  git stash -q
  git::applicable git:stash
  # the work tree is checked once per listing: still known after leaving it, asked again in a new one
  cd /
  git::applicable git
  unset _GIT_WORK_TREE
  run git::applicable git
  [ "$status" -eq 1 ]
}

@test "manifest: summaries count changes, commits vs upstream, branches and stashes" {
  source "$GIT_DIR_MOD/manifest.sh"
  [ "$(git::summary git)" = "1 staged, 1 modified, 1 untracked" ]
  [ "$(git::summary git:log)" = "2 commits, 1 ahead / 0 behind origin/main" ]
  [ "$(git::summary git:log --all)" = "3 commits on all refs" ]
  [ "$(git::summary git:branches)" = "2 local, 2 remote, on main" ]
  # diff counts what differs from the index (the modified file); blame the tracked files
  [ "$(git::summary git:diff)" = "1 file changed" ]
  [ "$(git::summary git:blame)" = "$(fzx::plural "$(git ls-files | wc -l)" 'tracked file')" ]
  # both are menu entries
  fzx::entry() { printf '%s\n' "$1"; }
  [[ "$(git::manifest | tr '\n' ' ')" == *"git:diff git:blame"* ]]
  git stash -q
  [ "$(git::summary git:stash)" = "1 stash" ]
}

@test "manifest: the summary key follows HEAD and the refs; outside a repository it is empty" {
  source "$GIT_DIR_MOD/manifest.sh"
  local k1 k2 k3
  k1="$(git::summary_key)"
  [[ "$k1" == "$(git rev-parse HEAD)"* ]]
  git commit -q --allow-empty -m another
  k2="$(git::summary_key)"
  [ "$k1" != "$k2" ]
  # a stash (refs/stash appears) changes it without a new HEAD
  touch -d '1 minute ago' .git/index .git/HEAD .git/logs/HEAD
  k2="$(git::summary_key)"
  echo change >> "$(git ls-files | head -1)"
  git stash -q
  k3="$(git::summary_key)"
  [ "$k2" != "$k3" ]
  cd "$BATS_TEST_TMPDIR"
  [ -z "$(git::summary_key)" ]
}

@test "tags: newest first, lightweight ones marked; reflog: HEAD's moves, or a ref's with --rev" {
  git tag -a v1 -m "release one" HEAD~1
  git tag light
  run src tags
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "${lines[@]}" | cut -f1 | sort | tr '\n' ' ')" = "light v1 " ]
  [[ "$(printf '%s\n' "${lines[@]}" | grep $'^light\t')" == *lightweight* ]]
  [[ "$(printf '%s\n' "${lines[@]}" | grep $'^v1\t')" == *"release one" ]]
  run src reflog
  [[ "${lines[0]}" =~ ^[0-9a-f]{40}$'\t'[0-9a-f]+\ HEAD@\{0\} ]]
  [[ "$output" == *"checkout: moving from feature to main"* ]]
  run src reflog --rev feature
  [[ "${lines[0]}" == *"feature@{0}"* ]]
}

# at <days ago> <message> [author]: an empty commit made then
at() {
  local when="@$((EPOCHSECONDS - $1 * 86400 - 60)) +0000"
  GIT_AUTHOR_NAME="${3:-T}" GIT_AUTHOR_DATE="$when" GIT_COMMITTER_DATE="$when" git commit -q --allow-empty -m "$2"
}

@test "dates: ago by default, then as the toggle has it: ago-min, the day, or no column; the header row over them" {
  git stash -q
  at 2 "two days"
  GIT_COMMITTER_DATE="@$((EPOCHSECONDS - 86400 - 60)) +0000" git tag -a v1 -m "a day old"
  local day m
  day="$(TZ=UTC date -d "@$((EPOCHSECONDS - 2 * 86400 - 60))" +%F)"
  run -0 src log
  [[ "${lines[0]}" == *" 2 days     T "* ]]
  FZX_TOGGLES=dates=ago run -0 src log
  [[ "${lines[0]}" == *" 2 days     T "* ]]
  FZX_TOGGLES=dates=ago-min run -0 src log
  [[ "${lines[0]}" == *" 2d    T "* ]]
  FZX_TOGGLES=dates=date run -0 src log
  [[ "${lines[0]}" == *" $day T "* ]]
  FZX_TOGGLES="" run -0 src log
  [[ "${lines[0]}" =~ ^[0-9a-f]+$'\t'[0-9a-f]+\ T\  ]]
  FZX_TOGGLES=dates=ago run -0 src tags
  [[ "${lines[0]}" == *" 1 day      a day old" ]]
  FZX_TOGGLES=dates=date run -0 src branches
  [[ "$(printf '%s\n' "${lines[@]}" | grep $'^main\t')" == *" $day two days" ]]
  for m in log tags branches stash reflog; do
    FZX_SORT_HEADER=1 FZX_TOGGLES="" run -0 src "$m"
    [[ "${lines[0]}" != *DATE* && "${lines[0]}" != *COMMITTED* ]]
    FZX_SORT_HEADER=1 FZX_TOGGLES=dates=ago-min run -0 src "$m"
    [[ "${lines[0]}" == *DATE* || "${lines[0]}" == *COMMITTED* ]]
  done
}

@test "reflog: the date is when HEAD moved, not the commit's; a ref@{N} keeps its numbers" {
  git stash -q
  at 40 "old work"
  git switch -q feature && git switch -q main
  FZX_TOGGLES=dates=ago-min run -0 src reflog
  [[ "${lines[0]}" == *" HEAD@{0}     now   checkout: moving from feature to main"* ]]
  [[ "${lines[2]}" == *" HEAD@{2}     40d   commit: old work"* ]]
  FZX_TOGGLES=dates=ago-min run -0 src reflog --rev 'HEAD@{2}'
  [[ "${lines[0]}" == *" HEAD@{2}     40d   commit: old work"* ]]
}

@test "sorts: log by author, flat; tags by version; branches by upstream; stash and worktrees by branch; reflog by action" {
  git stash -q
  at 0 "by zed" Zed
  at 0 "by al" al
  at 0 "zed again" Zed
  FZX_TOGGLES="tree dates=ago" FZX_SORT=author FZX_SORT_HEADER=1 FZX_SORTED_ARROWS='^ v' run -0 src log
  [[ "${lines[0]}" == *AUTHOR^* && "${lines[1]}" == *"by al" && "${lines[1]}" != *'*'* ]]
  [[ "${lines[-2]}" == *"zed again" && "${lines[-1]}" == *"by zed" ]]
  header_aligned 1 "${lines[0]}" AUTHOR^ "${lines[1]}" "al  "
  git tag v1.9 && git tag v1.10 && git tag v1.2
  FZX_SORT=version run -0 src tags
  [ "$(printf '%s\n' "${lines[@]}" | cut -f1 | tr '\n' ' ')" = "v1.10 v1.9 v1.2 " ]
  # made at the same time: the highest first by date too
  FZX_SORT=recent run -0 src tags
  [[ "${lines[0]}" == v1.10* ]]
  FZX_SORT=upstream run -0 src branches
  [[ "${lines[0]}" == main$'\t'*"[ahead"* ]]
  git switch -q feature && echo more >> f.txt && git stash -q
  FZX_SORT=branch run -0 src stash
  [[ "${lines[0]}" == *"WIP on feature"* && "${lines[1]}" == *"WIP on main"* ]]
  git worktree add -q -b aaa "$BATS_TEST_TMPDIR/wt"
  FZX_SORT=branch FZX_SORT_HEADER=1 FZX_SORTED_ARROWS="" run -0 src worktrees
  [[ "${lines[0]}" == *BRANCH && "${lines[1]}" == *" aaa "* && "${lines[2]}" == *" feature "* ]]
  FZX_SORT=action run -0 src reflog
  [ "$(printf '%s\n' "${lines[@]}" | sed -E 's/.*\} +([0-9]+ [a-z]+|now) +//; s/[: ].*//' | uniq | sort | uniq -d)" = "" ]
}

@test "sorts: changed files by state, or by path as git lists them; the header row over the state and the path" {
  FZX_SORT=state FZX_SORT_HEADER=1 FZX_ICONS=unicode FZX_SORTED_ARROWS='^ v' run -0 src status
  [[ "${lines[0]}" == $'\tST^  PATH' ]]
  [[ "${lines[1]}" == *"/s.txt"$'\t'"A  "* && "${lines[2]}" == *"/a.txt"$'\t'" M "* && "${lines[3]}" == *$'\t'"?? "* ]]
  header_aligned 1 "${lines[0]}" PATH "${lines[1]}" s.txt
  FZX_SORT=path FZX_ICONS=unicode run -0 src status
  [[ "${lines[0]}" == *"/a.txt"$'\t'* ]]
  git add -A && git commit -qm three && git rm -q a.txt && echo z > z.txt && echo y >> s.txt && git add -A && git commit -qm mix
  FZX_SORT=state FZX_ICONS=unicode FZX_SORT_HEADER=1 run -0 src commit --rev HEAD
  [ "$(printf '%s\n' "${lines[@]:1}" | cut -f2 | cut -c1 | tr -d '\n')" = ADM ]
  header_aligned 1 "${lines[0]}" PATH "${lines[1]}" z.txt
}

@test "under fzx: alt-d brings the next way to write the dates, only where there are any; the footer names it" {
  load_libs log session
  fzx::session_create git "$GIT_DIR_MOD"
  printf '%s\0' status log branches > "$FZX_SESSION_DIR/meta/modes"
  fzx::state_set mode log
  fzx::state_set toggles "tree dates=ago"
  run -0 "$FZX" _cb toggle dates
  # the value alone (flag bare), then the day, then off: the name
  [[ "$output" == *$'mago-min\e[0m'* && "$output" != *dates* ]]
  [ "$(< "$FZX_SESSION_DIR/state/toggles")" = "tree dates=ago-min" ]
  run -0 "$FZX" _cb toggle dates
  [ "$(< "$FZX_SESSION_DIR/state/toggles")" = "tree dates=date" ]
  run -0 "$FZX" _cb toggle dates
  [[ "$output" == *$'mdates\e[0m'* ]]
  [ "$(< "$FZX_SESSION_DIR/state/toggles")" = tree ]
  fzx::state_set mode status
  run -0 "$FZX" _cb toggle dates
  [ "$output" = ignore ]
}

@test "worktrees: every work tree, the current one marked, its branch" {
  git worktree add -q "$BATS_TEST_TMPDIR/wt" feature
  run src worktrees
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == "$REAL"$'\t'"* "* ]]
  [[ "$output" == *"$(cd "$BATS_TEST_TMPDIR/wt" && pwd -P)"$'\t'*feature* ]]
}

@test "commit: the files a commit changed, renames with their original, a root commit's files" {
  git commit -qam wip
  git mv a.txt moved.txt
  git commit -qm "move"
  FZX_ICONS=none run src commit --rev HEAD
  [ "$status" -eq 0 ]
  [ "$output" = "$REAL/moved.txt"$'\t'"R moved.txt <- a.txt"$'\t'"a.txt" ]
  FZX_ICONS=none run src commit --rev HEAD~1
  [[ "$output" == *"$REAL/s.txt"$'\t'"A s.txt"$'\t'* ]]
  FZX_ICONS=none run src commit --rev "$(git rev-list --max-parents=0 HEAD)"
  [ "$output" = "$REAL/a.txt"$'\t'"A a.txt"$'\t' ]
  run src commit
  [ "$status" -eq 2 ]
  run src commit --rev nope
  [ "$status" -eq 2 ]
}

@test "preview: a commit's file (renames follow the original), blame in status and commit, tags, worktrees" {
  git commit -qam wip
  git mv a.txt moved.txt
  echo more >> moved.txt
  git add moved.txt
  git commit -qm "move"
  run prev_rev commit HEAD "$REAL/moved.txt" a.txt
  [[ "$output" == *"rename from a.txt"* && "$output" == *"+more"* ]]
  FZX_GIT_VIEW=blame run prev_rev commit HEAD "$REAL/moved.txt" a.txt
  [[ "$output" == *"T "*" 4) more"* ]]
  FZX_GIT_VIEW=blame run prev status "$REAL/moved.txt"
  [[ "$output" == *"1) one"* ]]
  git tag -a v1 -m "release one"
  run prev tags v1
  [[ "$output" == *"release one"* ]]
  run prev worktrees "$REAL"
  [[ "$output" == "## main"* ]]
}

@test "preview: auto filter uses delta when installed, at the preview's width; empty is none" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/usr/bin/env bash\necho "delta $*"\n' > "$BATS_TEST_TMPDIR/bin/delta"
  chmod +x "$BATS_TEST_TMPDIR/bin/delta"
  FZX_GIT_DIFF_FILTER=auto FZF_PREVIEW_COLUMNS=70 PATH="$BATS_TEST_TMPDIR/bin:$PATH" run prev log HEAD
  [ "$output" = "delta --paging=never --width=70" ]
  run prev log HEAD
  [[ "$output" == *second* ]]
}

@test "under fzx: ctrl-o opens a commit's files from log, reflog and stash, a tag's log, a work tree's status" {
  load_libs log session
  fzx::session_create git "$GIT_DIR_MOD"
  printf '%s\0' status log branches tags stash reflog worktrees > "$FZX_SESSION_DIR/meta/modes"
  local child args
  for mode in log reflog stash; do
    fzx::state_set mode "$mode"
    run "$FZX" _cb transform into -- abc123
    [[ "$output" == "become:$FZX --resume "*" -m :commit" ]]
    child="${output% -m*}" child="${child##* }"
    mapfile -d '' -t args < "$FZX_RUNTIME_DIR/sessions/$child/meta/args"
    [ "${args[*]}" = "--rev abc123 $REAL" ]
  done
  fzx::state_set mode tags
  run "$FZX" _cb transform into -- v1
  [[ "$output" == *" -m :log" ]]
  fzx::state_set mode worktrees
  run "$FZX" _cb transform into -- /some/tree
  [[ "$output" == *" -m :status" ]]
  child="${output% -m*}" child="${child##* }"
  mapfile -d '' -t args < "$FZX_RUNTIME_DIR/sessions/$child/meta/args"
  [ "${args[*]}" = "/some/tree" ]
}

@test "under fzx: alt-v flips the status, commit and diff previews between diff and blame" {
  load_libs log session
  fzx::session_create git "$GIT_DIR_MOD"
  fzx::state_set mode status
  run "$FZX" _cb transform view
  [ "$output" = "change-preview-label( blame )+refresh-preview" ]
  [ "$(cat "$FZX_SESSION_DIR/state/git_view")" = blame ]
  run bash -c "'$FZX' _cb preview -- '$REAL/a.txt' | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == *"1) one"* ]]
  run "$FZX" _cb transform view
  [ "$output" = "change-preview-label( diff )+refresh-preview" ]
  fzx::state_set mode diff
  run "$FZX" _cb transform view
  [ "$output" = "change-preview-label( blame )+refresh-preview" ]
  fzx::state_set mode log
  run "$FZX" _cb transform view
  [ -z "$output" ]
}

@test "under fzx: commit is a hidden mode: out of the cycle, alone in its session, header names the commit" {
  stub_fzf
  FZX_ICONS=none run "$FZX" -m git "$REPO"
  [ "$status" -eq 0 ]
  [ -n "$(fzf_bind alt-0)" ]
  read_fzf_args
  local footer="" a
  for a in "${FZF_ARGS[@]}"; do [[ "$a" == --footer=* ]] && footer="$a"; done
  [[ "$footer" == *worktrees* && "$footer" != *commit* ]]
  FZX_ICONS=none run "$FZX" -m git:commit --rev HEAD "$REPO"
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --header=repo  main  ↑1 ↓0 origin/main  "*" second "* ]]
  [ -z "$(fzf_bind alt-0)" ]
  footer=""
  for a in "${FZF_ARGS[@]}"; do [[ "$a" == --footer=* ]] && footer="$a"; done
  [[ "$footer" != *status* ]]
}

act() { FZX_MODE="$1" "$GIT_DIR_MOD/actions.sh" "${@:2}"; }
subjects() { git log --format=%s "$@" | tr '\n' ' '; }

@test "patch: add -p stages the hunks answered yes" {
  printf 'y\n' | act status patch -- "$REAL/a.txt"
  [[ "$(git diff --cached -- a.txt)" == *"+changed"* ]]
}

@test "switch: log, reflog and tags check out detached; branches still switch" {
  git stash -q -u
  act log switch -- "$(git rev-parse HEAD~1)"
  ! git symbolic-ref -q HEAD || false
  [ "$(git rev-parse HEAD)" = "$(git rev-parse main~1)" ]
  git tag v1 main
  act tags switch -- v1
  [ "$(git rev-parse HEAD)" = "$(git rev-parse main)" ]
  act branches switch -- main
  [ "$(git symbolic-ref --short HEAD)" = main ]
}

@test "switch in commit mode: files as of the commit, staged; files with local changes or absent are skipped" {
  git commit -qam wip
  echo three >> s.txt && git commit -qam third
  local first
  first="$(git rev-list --max-parents=0 HEAD)"
  echo dirty >> s.txt
  FZX_MODE=commit run "$GIT_DIR_MOD/actions.sh" switch --rev "$first" -- "$REAL/a.txt" "$REAL/s.txt" "$REAL/f.txt"
  [ "$(cat a.txt)" = one ]
  [ "$(git diff --cached --name-only)" = a.txt ]
  [[ "$output" == *"local changes: s.txt"* ]]
  [[ "$(tail -n 1 s.txt)" == dirty ]]
}

@test "pick: cherry-picks oldest first whatever the selection order; stash: apply keeps the stash" {
  git stash -q -u
  git switch -q feature
  echo g > g.txt && git add g.txt && git commit -qm "feature two"
  echo h > h.txt && git add h.txt && git commit -qm "feature three"
  git switch -q main
  act log pick -- "$(git rev-parse feature)" "$(git rev-parse feature~1)"
  [ "$(subjects -2)" = "feature three feature two " ]
  act stash pick -- 'stash@{0}'
  [ "$(git stash list | wc -l)" -eq 1 ]
  [[ "$(cat a.txt)" == *changed* ]]
}

@test "revert: newest first, no editor" {
  git stash -q -u
  echo x >> a.txt && git commit -qam "x"
  echo y >> a.txt && git commit -qam "y"
  act log revert -- "$(git rev-parse HEAD~1)" "$(git rev-parse HEAD)"
  [ "$(subjects -2)" = "Revert \"x\" Revert \"y\" " ]
  [ "$(cat a.txt)" = "$(printf 'one\ntwo')" ]
}

@test "branch: a new branch at the selection, switched to; an empty name cancels" {
  git stash -q -u
  printf 'topic\n' | act log branch -- "$(git rev-parse HEAD~1)"
  [ "$(git symbolic-ref --short HEAD)" = topic ]
  [ "$(git rev-parse HEAD)" = "$(git rev-parse main~1)" ]
  printf '\n' | act branches branch -- main
  [ "$(git symbolic-ref --short HEAD)" = topic ]
}

@test "stash: status stashes the selected files only (untracked too); stash mode pops" {
  act status stash -- "$REAL/a.txt" "$REAL/u space.txt"
  [ "$(git stash list | wc -l)" -eq 1 ]
  [ "$(cat a.txt)" = "$(printf 'one\ntwo')" ]
  [ ! -e "u space.txt" ]
  [ "$(git diff --cached --name-only)" = s.txt ]
  act stash stash -- 'stash@{0}'
  [ "$(git stash list | wc -l)" -eq 0 ]
  [ -e "u space.txt" ]
}

@test "ignore: anchored paths appended once, after a missing final newline" {
  printf 'build' > .gitignore
  act status ignore -- "$REAL/u space.txt"
  act status ignore -- "$REAL/u space.txt"
  [ "$(cat .gitignore)" = "$(printf 'build\n/u space.txt')" ]
  [ -z "$(git status --porcelain -- 'u space.txt')" ]
}

@test "commit, amend (refused once pushed unless FZX_GIT_DESTRUCTIVE=1) and fetch need no selection" {
  GIT_EDITOR="printf 'from editor\n' >" act status commit --
  [ "$(git log -1 --format=%s)" = "from editor" ]
  git add a.txt
  GIT_EDITOR=true act log amend --
  [ "$(git log -1 --format=%s)" = "from editor" ]
  [ -z "$(git diff --cached --name-only)" ]
  git push -q origin main
  echo more >> a.txt && git add a.txt
  run act status amend --
  [ "$status" -ne 0 ]
  [[ "$output" == *"published history"* ]]
  FZX_GIT_DESTRUCTIVE=1 GIT_EDITOR=true act status amend --
  [ -z "$(git diff --cached --name-only)" ]
  git -C "$REMOTE" branch -q newer main
  act branches fetch --
  git rev-parse --verify -q origin/newer
}

@test "verbs outside their modes do nothing" {
  act log stage -- "$REAL/a.txt"
  act status pick -- HEAD
  act branches ignore -- x
  [ ! -e .gitignore ]
  [ "$(git diff --cached --name-only)" = s.txt ]
  [ "$(subjects -1)" = "second " ]
}

@test "help and actions menu: verbs show the current mode's meaning, idle ones are left out" {
  local args=(m:git $'c:mode\tstatus\t-\t' $'c:mode\tlog\t-\t' $'c:mode\tstash\t-\t'
    $'k:git\talt-k\taction: log: cherry-pick the selected commits; stash: apply the stash'
    $'k:git\tctrl-y\taction: copy the selection')
  FZX_MODE=stash run "$FZX" keys "${args[@]}"
  [[ "$output" == *"action: apply the stash"* && "$output" != *cherry-pick* ]]
  FZX_MODE=status run "$FZX" keys "${args[@]}"
  # bound but idle here: neither listed nor offered as free
  [[ ! " $output " =~ [[:space:]]alt-k[[:space:]] ]]
  [[ "$output" != *"apply the stash"* && "$output" == *"copy the selection"* ]]
}

@test "grep: tracked files by the query, at --rev too; no query is a note to type; a bad term is no match" {
  echo 'needle here' > tracked.txt
  git add tracked.txt && git commit -qm 'add tracked'
  echo 'needle untracked' > loose.txt
  [ "$(NO_COLOR=1 FZF_QUERY= src grep)" = $'\t\ttype a pattern: the lines of the tracked files that match it are listed' ]
  FZF_QUERY=NEEDLE run src grep
  [ "$output" = "" ] || [[ "$output" != *loose* ]]
  FZF_QUERY=needle run src grep
  [ "$output" = "$REAL/tracked.txt"$'\t1\ttracked.txt:1: needle here' ]
  # lowercase is any case; an uppercase letter is exact
  echo 'Needle upper' >> tracked.txt
  git add tracked.txt && git commit -qm upper
  FZF_QUERY=needle run src grep
  [ "${#lines[@]}" -eq 2 ]
  FZF_QUERY=Needle run src grep
  [ "${#lines[@]}" -eq 1 ] && [[ "${lines[0]}" == *$'\t2\t'* ]] || false
  # at a commit: its contents, ids in the work tree's paths
  FZF_QUERY=needle run src grep --rev HEAD~1
  [ "$output" = "$REAL/tracked.txt"$'\t1\ttracked.txt:1: needle here' ]
  NO_COLOR=1 FZF_QUERY='(' run src grep
  [ "$status" -eq 0 ] && [ "$output" = $'\t\tno line matches (' ] || false
  # the preview: the work tree's file, or the commit's
  FZX_MODE=grep run "$GIT_DIR_MOD/preview.sh" -- "$REAL/tracked.txt" 2
  [[ "$output" == *"Needle upper"* ]]
  FZX_MODE=grep run "$GIT_DIR_MOD/preview.sh" --rev HEAD~1 -- "$REAL/tracked.txt" 1
  [[ "$output" == *"needle here"* && "$output" != *"Needle upper"* ]]
  # under fzx: the query drives it, a restart in and out, path:line accepted
  stub_fzf
  run "$FZX" -m git:grep
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --with-nth=3 "* && " ${FZF_ARGS[*]} " == *" --disabled "* && " ${FZF_ARGS[*]} " == *" --accept-nth={1}:{2} "* ]]
  [[ "$(fzf_bind change)" == "change:reload:sleep 0.1; $FZX _cb search"* ]]
}

@test "clean: lists what git clean would remove; alt-x asks, naming them, and removes only those; ignored with the toggle" {
  mkdir -p newdir/inner
  echo a > one.tmp; echo b > two.tmp; echo c > newdir/inner/f
  echo '*.log' > .gitignore
  git add .gitignore && git commit -qm ignore
  echo d > skip.log
  run src clean
  [[ "$output" == *"$REAL/one.tmp"$'\t?? one.tmp'* && "$output" == *"$REAL/newdir"$'\t?? newdir/'* && "$output" != *skip.log* ]]
  FZX_TOGGLES=ignored run src clean
  [[ "$output" == *skip.log* ]]
  # the preview, of a file and of a directory
  FZX_MODE=clean run "$GIT_DIR_MOD/preview.sh" -- "$REAL/newdir"
  [[ "$output" == *"removed whole"*"1 files"*"inner/f"* ]]
  # a huge directory is walked once and stops past 10000 files
  mkdir -p "$REAL/big"
  (cd "$REAL/big" && seq -f 'f%05g' 10005 | xargs touch)
  FZX_MODE=clean FZF_PREVIEW_LINES=3 run "$GIT_DIR_MOD/preview.sh" -- "$REAL/big"
  [[ "$output" == *"removed whole"*"10000+ files"* ]]
  [ "${#lines[@]}" -eq 4 ]
  FZX_MODE=clean run "$GIT_DIR_MOD/preview.sh" -- "$REAL/one.tmp"
  [[ "$output" == *a* ]]
  # needs no FZX_GIT_DESTRUCTIVE: a no keeps them, a yes removes the chosen one only
  [ "${FZX_GIT_DESTRUCTIVE:-0}" = 0 ]
  printf n > "$BATS_TEST_TMPDIR/tty"; export FZX_TTY="$BATS_TEST_TMPDIR/tty"
  FZX_MODE=clean run "$GIT_DIR_MOD/actions.sh" drop -- "$REAL/one.tmp"
  [ -f one.tmp ]
  printf y > "$FZX_TTY"
  FZX_MODE=clean run "$GIT_DIR_MOD/actions.sh" drop -- "$REAL/one.tmp" "$REAL/newdir"
  [ ! -e one.tmp ] && [ ! -e newdir ] && [ -f two.tmp ] && [ -f skip.log ] || false
  grep -q 'remove (git clean):.*one.tmp newdir' "$FZX_TTY"
  # the ignored one only with the toggle
  printf y > "$FZX_TTY"
  FZX_MODE=clean run "$GIT_DIR_MOD/actions.sh" drop -- "$REAL/skip.log"
  [ -f skip.log ]
  printf y > "$FZX_TTY"
  FZX_MODE=clean FZX_TOGGLES=ignored run "$GIT_DIR_MOD/actions.sh" drop -- "$REAL/skip.log"
  [ ! -e skip.log ]
  # drop elsewhere still needs the flag
  printf y > "$FZX_TTY"
  FZX_MODE=stash run "$GIT_DIR_MOD/actions.sh" drop -- 'stash@{0}'
  [[ "$output" == *"set FZX_GIT_DESTRUCTIVE=1"* ]]
}

@test "reset: soft and mixed keep the changes, hard needs FZX_GIT_DESTRUCTIVE=1 and a second answer; one commit only" {
  export FZX_TTY="$BATS_TEST_TMPDIR/tty" FZX_MODE=log
  echo one >> a.txt; git add a.txt; git commit -qm c1
  echo two >> a.txt; git add a.txt; git commit -qm c2
  local c0 c1 c2
  c2="$(git rev-parse HEAD)" c1="$(git rev-parse HEAD~1)" c0="$(git rev-parse HEAD~2)"
  printf x > "$FZX_TTY"
  run "$GIT_DIR_MOD/actions.sh" reset -- "$c1"
  [ "$(git rev-parse HEAD)" = "$c2" ]
  printf s > "$FZX_TTY"
  run "$GIT_DIR_MOD/actions.sh" reset -- "$c1"
  [ "$(git rev-parse HEAD)" = "$c1" ] && [ -n "$(git diff --cached --name-only)" ] || false
  grep -q 'reset to.*c1' "$FZX_TTY"
  printf m > "$FZX_TTY"
  run "$GIT_DIR_MOD/actions.sh" reset -- "$c0"
  [ "$(git rev-parse HEAD)" = "$c0" ] && [ -z "$(git diff --cached --name-only)" ] && [ -n "$(git diff --name-only)" ] || false
  # hard: refused without the flag, then asked again
  printf h > "$FZX_TTY"
  run "$GIT_DIR_MOD/actions.sh" reset -- "$c2"
  [ "$(git rev-parse HEAD)" = "$c0" ] && [[ "$output" == *"set FZX_GIT_DESTRUCTIVE=1"* ]] || false
  export FZX_GIT_DESTRUCTIVE=1
  printf hn > "$FZX_TTY"
  run "$GIT_DIR_MOD/actions.sh" reset -- "$c2"
  [ "$(git rev-parse HEAD)" = "$c0" ]
  run "$GIT_DIR_MOD/actions.sh" reset -- "$c1" "$c2"
  [[ "$output" == *"reset takes one commit"* ]]
}

@test "destructive verbs: listed only with FZX_GIT_DESTRUCTIVE=1, confirmed, and refused without it" {
  # without it: drop is clean's only, the rewriting verbs are not listed
  run "$GIT_DIR_MOD/components.tsv"
  [[ "$output" == *$'action\tdrop\talt-x\tclean: remove'* && "$output" != *"status: discard"* && "$output" != *squash* ]]
  FZX_GIT_DESTRUCTIVE=1 run "$GIT_DIR_MOD/components.tsv"
  [[ "$output" == *$'\n''action  drop     alt-x'*"status: discard"*asks* && "$output" == *squash* ]]
  stub_fzf
  run "$FZX" -m git "$REPO"
  [ -z "$(fzf_bind alt-Q)" ]
  FZX_GIT_DESTRUCTIVE=1 run "$FZX" -m git "$REPO"
  [[ "$(fzf_bind alt-x)" == *'_cb action drop'* ]]
  run act status drop -- "$REAL/u space.txt"
  [ "$status" -ne 0 ]
  [[ "$output" == *"set FZX_GIT_DESTRUCTIVE=1"* ]]
  [ -e "u space.txt" ]
}

# answers() <keys>: the terminal fzx::confirm reads, answering its questions in turn
answers() { printf '%s' "$1" > "$BATS_TEST_TMPDIR/tty"; export FZX_TTY="$BATS_TEST_TMPDIR/tty"; }

@test "restore: status files back as HEAD has them, staged and unstaged changes both; asked first; untracked untouched" {
  echo more >> s.txt
  answers n
  run act status restore -- "$REAL/a.txt" "$REAL/u space.txt"
  [ "$status" -eq 0 ]
  [ -n "$(git diff --name-only -- a.txt)" ]
  git add a.txt
  echo again >> a.txt
  answers y
  run act status restore -- "$REAL/a.txt" "$REAL/u space.txt"
  [ "$status" -eq 0 ]
  [ -z "$(git status --porcelain -- a.txt)" ]
  [ "$(cat a.txt)" = $'one\ntwo' ]
  [ -e "u space.txt" ]
  # s.txt is new (staged, not in HEAD): nothing to restore
  run act status restore -- "$REAL/s.txt"
  [ "$status" -ne 0 ]
  [[ "$output" == *"nothing to restore"* ]]
}

@test "under fzx: branches: alt-N makes a branch named by the query at HEAD; alt-H opens the commits HEAD lacks" {
  load_libs log session
  fzx::session_create git "$GIT_DIR_MOD" "$REPO"
  fzx::state_set mode branches
  FZF_QUERY="  topic/new " run "$FZX" _cb transform new-branch "$REPO" --
  [ "$status" -eq 0 ]
  [[ "$output" == clear-query+*reload*"switched to a new branch: topic/new"* ]]
  [ "$(git symbolic-ref --short HEAD)" = topic/new ]
  # an existing name, a bad one, or none: a note, nothing made
  FZF_QUERY="main" run "$FZX" _cb transform new-branch "$REPO" --
  [[ "$output" == change-footer*"already exists"* ]]
  FZF_QUERY="bad..name" run "$FZX" _cb transform new-branch "$REPO" --
  [[ "$output" == change-footer*"not a branch name"* ]]
  FZF_QUERY="" run "$FZX" _cb transform new-branch "$REPO" --
  [[ "$output" == change-footer*"name first"* ]]
  [ "$(git branch --format='%(refname:short)' | sort | tr '\n' ' ')" = "feature main topic/new " ]
  run "$FZX" _cb transform missing "$REPO" -- feature
  [ "$status" -eq 0 ]
  [[ "$output" == "become:$FZX --resume "*" -m :log" ]]
  local child args
  child="${output% -m*}" child="${child##* }"
  mapfile -d '' -t args < "$FZX_RUNTIME_DIR/sessions/$child/meta/args"
  [ "${args[*]}" = "--rev HEAD..feature $REAL" ]
  # elsewhere both do nothing
  fzx::state_set mode status
  FZF_QUERY="x" run "$FZX" _cb transform new-branch "$REPO" --
  [ -z "$output" ]
  run "$FZX" _cb transform missing "$REPO" -- feature
  [ -z "$output" ]
}

@test "drop: status discards unstaged changes (staged kept) and deletes untracked files; asked first" {
  echo more >> s.txt
  answers n
  FZX_GIT_DESTRUCTIVE=1 act status drop -- "$REAL/u space.txt"
  [ -e "u space.txt" ]
  grep -q "discard the unstaged changes" "$FZX_TTY"
  answers y
  FZX_GIT_DESTRUCTIVE=1 act status drop -- "$REAL/a.txt" "$REAL/s.txt" "$REAL/u space.txt"
  [ "$(cat a.txt)" = "$(printf 'one\ntwo')" ]
  [ "$(cat s.txt)" = staged ]
  [ "$(git diff --cached --name-only)" = s.txt ]
  [ ! -e "u space.txt" ]
}

@test "drop: branches ask once per kind: local ones deleted, remote ones deleted on their remote" {
  git push -q origin main:other main:keep
  # yes to the local ones, no to the remote ones
  answers yn
  FZX_GIT_DESTRUCTIVE=1 act branches drop -- feature origin/feature
  ! git show-ref --verify --quiet refs/heads/feature || false
  git show-ref --verify --quiet refs/remotes/origin/feature
  git --git-dir="$REMOTE" show-ref --verify --quiet refs/heads/feature
  grep -q "delete the local branches:.* feature" "$FZX_TTY"
  grep -q "delete on the remote (git push --delete):.* origin/feature" "$FZX_TTY"
  # remote ones only: one question; one push for both; the tracking refs go with it
  answers y
  FZX_GIT_DESTRUCTIVE=1 act branches drop -- origin/feature origin/other
  ! git --git-dir="$REMOTE" show-ref --verify --quiet refs/heads/feature || false
  ! git --git-dir="$REMOTE" show-ref --verify --quiet refs/heads/other || false
  git --git-dir="$REMOTE" show-ref --verify --quiet refs/heads/keep
  ! git show-ref --verify --quiet refs/remotes/origin/feature || false
  [ "$(grep -c '\[y/N\]' "$FZX_TTY")" -eq 1 ]
  ! grep -q "local branches" "$FZX_TTY" || false
}

@test "drop: a remote whose name holds a slash keeps it; other names are skipped" {
  git remote add team/a "$REMOTE"
  git fetch -q team/a
  answers y
  FZX_GIT_DESTRUCTIVE=1 act branches drop -- team/a/feature
  ! git --git-dir="$REMOTE" show-ref --verify --quiet refs/heads/feature || false
  answers y
  FZX_GIT_DESTRUCTIVE=1 run act branches drop -- nothing/here
  [ "$status" -ne 0 ]
  [[ "$output" == *"skipped, not a branch: nothing/here"* ]]
}

@test "drop: stashes dropped highest first, asked first" {
  git stash -q -u
  echo x > x.txt && git stash -q -u
  echo y > y.txt && git stash -q -u
  local keep
  keep="$(git rev-parse 'stash@{1}')"
  answers y
  FZX_GIT_DESTRUCTIVE=1 act stash drop -- 'stash@{0}' 'stash@{2}'
  [ "$(git stash list | wc -l)" -eq 1 ]
  [ "$(git rev-parse 'stash@{0}')" = "$keep" ]
}

# three commits on main above "first": second, c3, c4; local changes kept aside by --autostash
history3() {
  git commit -qam wip
  echo c3 > c3.txt && git add c3.txt && git commit -qm c3
  echo c4 > c4.txt && git add c4.txt && git commit -qm c4
}

@test "fixup: what is staged folds into the commit, local changes survive; nothing staged is refused" {
  history3
  echo fix >> c3.txt && git add c3.txt
  echo loose > loose.txt
  FZX_GIT_DESTRUCTIVE=1 run act log fixup -- "$(git rev-parse HEAD~1)"
  [ "$status" -eq 0 ]
  [ "$(subjects -3)" = "c4 c3 wip " ]
  [ "$(git show HEAD~1:c3.txt)" = "$(printf 'c3\nfix')" ]
  [ -e loose.txt ]
  FZX_GIT_DESTRUCTIVE=1 run act log fixup -- HEAD
  [ "$status" -ne 0 ]
  [[ "$output" == *"nothing staged"* ]]
}

@test "squash and reword rewrite the selected commit; commits off the branch or before merges are refused" {
  history3
  GIT_EDITOR="printf 'c3 and c4\n' >" FZX_GIT_DESTRUCTIVE=1 act log squash -- "$(git rev-parse HEAD)"
  [ "$(subjects -2)" = "c3 and c4 wip " ]
  [ -e c4.txt ]
  GIT_EDITOR="printf 'work\n' >" FZX_GIT_DESTRUCTIVE=1 act log reword -- "$(git rev-parse HEAD~1)"
  [ "$(subjects -3)" = "c3 and c4 work second " ]
  FZX_GIT_DESTRUCTIVE=1 run act log reword -- feature
  [ "$status" -ne 0 ]
  [[ "$output" == *"not in the current branch's history"* ]]
  git merge -q --no-ff --no-edit feature
  FZX_GIT_DESTRUCTIVE=1 run act log reword -- "$(git rev-parse HEAD~1)"
  [[ "$output" == *"merges follow"* ]]
  FZX_GIT_DESTRUCTIVE=1 run act log squash -- "$(git rev-list --max-parents=0 HEAD)"
  [ "$status" -ne 0 ]
}

@test "rebase: rebase -i of the commits after the selected one" {
  history3
  GIT_SEQUENCE_EDITOR="sed -i '/ c3$/d'" FZX_GIT_DESTRUCTIVE=1 act log rebase -- "$(git rev-parse HEAD~2)"
  [ "$(subjects -2)" = "c4 wip " ]
  [ ! -e c3.txt ]
}

# a dotbare-style repository: a bare git directory whose work tree holds untracked files it must never list
dotbare_fixture() {
  HOMETREE="$BATS_TEST_TMPDIR/home" CFG="$BATS_TEST_TMPDIR/home/.cfg"
  mkdir -p "$HOMETREE/.config/app"
  git init -q --bare -b main "$CFG"
  git --git-dir="$CFG" config status.showUntrackedFiles no
  echo rc > "$HOMETREE/.apprc" && echo cfg > "$HOMETREE/.config/app/config"
  git --git-dir="$CFG" --work-tree="$HOMETREE" add .apprc .config/app/config
  git --git-dir="$CFG" --work-tree="$HOMETREE" commit -qm dots
  echo changed >> "$HOMETREE/.apprc"
  echo stray > "$HOMETREE/untracked.txt"
  export FZX_GIT_DOTBARE_DIR="$CFG" FZX_GIT_DOTBARE_TREE="$HOMETREE"
  HOMEREAL="$(cd "$HOMETREE" && pwd -P)"
}

@test "dotfiles: status of the dotbare repository from anywhere, tracked files only" {
  dotbare_fixture
  cd /
  FZX_ICONS=none run src status --dotfiles
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 1 ]
  [[ "$output" == "$HOMEREAL/.apprc"$'\t'" M .apprc" ]]
  FZX_MODE=log run "$GIT_DIR_MOD/source.sh" --dotfiles
  [[ "$output" == *dots* ]]
}

@test "dotfiles: refused with a directory, or when the repository is missing" {
  dotbare_fixture
  run src status --dotfiles "$REPO"
  [ "$status" -eq 2 ] && [[ "$output" == *"takes no directory"* ]] || false
  FZX_GIT_DOTBARE_DIR="$BATS_TEST_TMPDIR/none" run src status --dotfiles
  [ "$status" -eq 2 ] && [[ "$output" == *"no dotbare repository"* ]] || false
}

@test "dotfiles: clean lists nothing and removes nothing, even when asked" {
  dotbare_fixture
  run src clean --dotfiles
  [ "$status" -eq 0 ] && [[ "$output" != *untracked.txt* ]] || false
  printf y > "$BATS_TEST_TMPDIR/tty"; export FZX_TTY="$BATS_TEST_TMPDIR/tty"
  FZX_MODE=clean run "$GIT_DIR_MOD/actions.sh" drop --dotfiles -- "$HOMEREAL/untracked.txt"
  [ "$status" -ne 0 ] && [[ "$output" == *"clean is off"* ]] || false
  [ -f "$HOMETREE/untracked.txt" ]
}

@test "dotfiles: the actions and the preview work on the dotbare repository" {
  dotbare_fixture
  cd /
  FZX_MODE=status run "$GIT_DIR_MOD/actions.sh" stage --dotfiles -- "$HOMEREAL/.apprc"
  [ "$status" -eq 0 ]
  [ "$(git --git-dir="$CFG" --work-tree="$HOMETREE" diff --cached --name-only)" = .apprc ]
  FZX_MODE=status run "$GIT_DIR_MOD/preview.sh" --dotfiles -- "$HOMEREAL/.apprc"
  [[ "$output" == *changed* ]]
}

@test "dotfiles: the menu entry where the repository exists, its summary counting tracked files" {
  dotbare_fixture
  source "$GIT_DIR_MOD/manifest.sh"
  cd /
  unset _GIT_WORK_TREE
  git::applicable git --dotfiles
  run git::applicable git
  [ "$status" -eq 1 ]
  [ "$(git::summary git --dotfiles)" = "0 staged, 1 modified, 0 untracked" ]
  [ "$(git::summary git:log --dotfiles)" = "1 commit, no upstream" ]
  # the plain entries' environment is untouched afterwards
  [ -z "${GIT_DIR:-}" ] && [ -z "${GIT_WORK_TREE:-}" ] || false
  FZX_GIT_DOTBARE_DIR="$BATS_TEST_TMPDIR/none" run git::applicable git --dotfiles
  [ "$status" -eq 1 ]
}

@test "dotfiles: under fzx the header names it and the binds carry --dotfiles" {
  dotbare_fixture
  stub_fzf
  cd /
  run "$FZX" -m git --dotfiles
  [ "$status" -eq 0 ]
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --header=dotfiles  main "* ]]
  [[ "$(fzf_bind alt-s)" == "alt-s:execute($FZX _cb action stage --dotfiles -- {+s1})"* ]]
}

@test "paths are taken as they are, not as globs: drop, stage, stash and clean leave what merely matches" {
  export FZX_GIT_DESTRUCTIVE=1 FZX_TTY="$BATS_TEST_TMPDIR/tty"
  local f
  for f in '[id].tsx' i.tsx d.tsx; do echo a > "$f"; done
  git add -- ':(literal)[id].tsx' i.tsx d.tsx && git commit -qm tsx
  for f in '[id].tsx' i.tsx d.tsx; do echo b >> "$f"; done
  FZX_MODE=status run "$GIT_DIR_MOD/actions.sh" stage -- "$REAL/[id].tsx"
  [ "$(git diff --cached --name-only -- ':(glob)*.tsx')" = '[id].tsx' ]
  FZX_MODE=status run "$GIT_DIR_MOD/actions.sh" unstage -- "$REAL/[id].tsx"
  printf y > "$FZX_TTY"
  FZX_MODE=status run "$GIT_DIR_MOD/actions.sh" drop -- "$REAL/[id].tsx"
  [ "$(cat '[id].tsx')" = a ]
  [ "$(tail -1 i.tsx)" = b ]
  [ "$(tail -1 d.tsx)" = b ]
  echo b >> '[id].tsx'
  FZX_MODE=status run "$GIT_DIR_MOD/actions.sh" stash -- "$REAL/[id].tsx"
  [ "$(git stash show --name-only 'stash@{0}')" = '[id].tsx' ]
  [ "$(tail -1 i.tsx)" = b ]
  touch '*' keep.me
  printf y > "$FZX_TTY"
  FZX_MODE=clean run "$GIT_DIR_MOD/actions.sh" drop -- "$REAL/*"
  [ ! -e '*' ]
  [ -e keep.me ]
}

@test "stash: pop, apply and drop follow the listed stash when another shifts it; a gone one stops them" {
  export FZX_GIT_DESTRUCTIVE=1 FZX_TTY="$BATS_TEST_TMPDIR/tty"
  git stash -q -u -m old
  local old
  old="$(git rev-parse 'stash@{0}')"
  run src stash
  [ "${lines[0]##*$'\t'}" = "$old" ]
  echo newer >> a.txt && git stash -q -m newer
  printf y > "$FZX_TTY"
  FZX_MODE=stash run "$GIT_DIR_MOD/actions.sh" drop -- 'stash@{0}' --stash-commits-- "$old"
  [ "$(git stash list | wc -l)" -eq 1 ]
  [[ "$(git stash list)" == *newer* ]]
  grep -q 'stash@{1} On main: old' "$FZX_TTY"
  FZX_MODE=stash run "$GIT_DIR_MOD/actions.sh" drop -- 'stash@{0}' --stash-commits-- "$old" < /dev/null
  [[ "$output" == *"stash@{0} is no longer there"* ]]
  [ "$(git stash list | wc -l)" -eq 1 ]
  FZX_MODE=stash run "$GIT_DIR_MOD/actions.sh" stash -- 'stash@{0}' --stash-commits-- "$old" < /dev/null
  [ "$(git stash list | wc -l)" -eq 1 ]
  # the separator is not an item elsewhere
  FZX_MODE=status run "$GIT_DIR_MOD/actions.sh" stash -- "$REAL/a.txt" --stash-commits-- ''
  [[ "$output" != *"stash-commits"* ]]
}

@test "grep: a path with colons is whole" {
  echo findme > 'n:1:x.txt' && git add . && git commit -qm colon
  FZF_QUERY=findme run src grep
  [[ "${lines[0]}" == "$REAL/n:1:x.txt"$'\t1\t'"n:1:x.txt:1: findme" ]]
  FZF_QUERY=findme run src grep --rev HEAD
  [[ "${lines[0]}" == "$REAL/n:1:x.txt"$'\t1\t'* ]]
}

@test "a branch named as a directory: its log and its grep" {
  git switch -qc docs && mkdir docs && echo inside > docs/x && git add docs && git commit -qm "docs work" -- docs
  run src log --rev docs
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == *"docs work" ]]
  FZF_QUERY=inside run src grep --rev docs
  [[ "${lines[0]}" == "$REAL/docs/x"$'\t1\t'* ]]
}

@test "clean: names git quotes" {
  touch 'a"b.tmp' 'c\d.tmp'
  run src clean
  [[ "$output" == *"$REAL/a\"b.tmp"$'\t?? a"b.tmp'* && "$output" == *"$REAL/c\\d.tmp"$'\t?? c\\d.tmp'* ]]
}

@test "reflog: entries of one commit are told apart, the same as newer ones come" {
  git checkout -q HEAD~0 && git checkout -q main
  run bash -c "FZX_MODE=reflog '$GIT_DIR_MOD/source.sh' | cut -f1,4"
  [ "$(sort <<< "$output" | uniq -d)" = "" ]
  local before="$output"
  git checkout -q HEAD~0
  run bash -c "FZX_MODE=reflog '$GIT_DIR_MOD/source.sh' | cut -f1,4 | tail -n +2"
  [ "$output" = "$before" ]
}

# stub_gh: GitHub's templates API: Go, C++ and Python; calls in $BATS_TEST_TMPDIR/gh.calls
stub_gh() {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/gh" << 'STUB'
#!/usr/bin/env bash
printf '%s\n' "$2" >> "$BATS_TEST_TMPDIR/gh.calls"
case "$2" in
  /gitignore/templates) printf 'Go\nC++\nPython\n' ;;
  /gitignore/templates/Go) printf '*.test\n' ;;
  /gitignore/templates/C%2B%2B) printf '*.o\n' ;;
  *) exit 1 ;;
esac
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/gh"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "templates: listed from GitHub and kept; added under headers, once each; an unreadable one adds nothing" {
  stub_gh
  run src templates
  [ "$output" = $'Go\tGo\nC++\tC++\nPython\tPython' ]
  run src templates
  [ "$(grep -cx /gitignore/templates "$BATS_TEST_TMPDIR/gh.calls")" -eq 1 ]
  FZX_MODE=templates run bash -c "'$GIT_DIR_MOD/preview.sh' -- C++ | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == *'*.o'* ]]
  printf 'mine' > .gitignore
  FZX_MODE=templates run "$GIT_DIR_MOD/actions.sh" template -- Go C++
  [ "$status" -eq 0 ]
  [ "$(cat .gitignore)" = $'mine\n\n### Go\n*.test\n\n### C++\n*.o' ]
  FZX_MODE=templates run "$GIT_DIR_MOD/actions.sh" template -- Go
  [ "$(grep -c '### Go' .gitignore)" -eq 1 ]
  NO_COLOR=1 run src templates
  [[ "${lines[0]}" == $'Go\tGo  in .gitignore' ]]
  rm .gitignore
  FZX_MODE=templates run "$GIT_DIR_MOD/actions.sh" template -- C++ Python < /dev/null
  [ ! -e .gitignore ]
}

@test "templates: alt-t opens them from status and clean; done goes back to a list read again" {
  stub_gh
  load_libs log session
  fzx::session_create git "$GIT_DIR_MOD"
  local parent="$FZX_SESSION"
  fzx::state_set mode log
  run "$FZX" _cb transform templates --
  [ "$output" = ignore ]
  fzx::state_set mode clean
  run "$FZX" _cb transform templates --
  [[ "$output" == become:*"-m :templates" ]]
  local child
  child="$(sed -n 's/.*--resume \([^ ]*\).*/\1/p' <<< "$output")"
  printf 'templates\0' > "$FZX_RUNTIME_DIR/sessions/$child/meta/modes"
  printf templates > "$FZX_RUNTIME_DIR/sessions/$child/state/mode"
  FZX_SESSION="$child" FZX_SESSION_DIR="$FZX_RUNTIME_DIR/sessions/$child" run "$FZX" _cb transform template-done --
  [ "$output" = ignore ]
  FZX_SESSION="$child" FZX_SESSION_DIR="$FZX_RUNTIME_DIR/sessions/$child" run "$FZX" _cb action template -- Go
  grep -qx '### Go' .gitignore
  FZX_SESSION="$child" FZX_SESSION_DIR="$FZX_RUNTIME_DIR/sessions/$child" run "$FZX" _cb transform template-done --
  [[ "$output" == become:*"--resume $parent" ]]
  [ -e "$FZX_RUNTIME_DIR/sessions/$parent/state/fresh" ]
}

@test "status: a staged rename is unstaged and stashed whole, both its names; a source row carries the original path" {
  sep() { (source "$GIT_DIR_MOD/actions.sh" > /dev/null 2>&1; printf %s "$GIT_STASH_SEP"); }
  git checkout -q -- a.txt
  git mv a.txt b.txt
  run src status
  [[ "$output" == *"$REAL/b.txt"$'\t'*$'\t'"$REAL/a.txt"* ]]
  FZX_MODE=status run "$GIT_DIR_MOD/actions.sh" unstage -- "$REAL/b.txt" "$(sep)" "$REAL/a.txt"
  [ "$status" -eq 0 ]
  [ -z "$(git diff --cached --name-only -- a.txt b.txt)" ]
  git add -A -- a.txt b.txt
  FZX_MODE=status run "$GIT_DIR_MOD/actions.sh" stash -- "$REAL/b.txt" "$(sep)" "$REAL/a.txt"
  [ "$status" -eq 0 ]
  [ -e a.txt ] && [ ! -e b.txt ] || false
  git stash pop -q
  [ ! -e a.txt ] && [ -e b.txt ] || false
}

@test "status preview: an untracked repository inside this one is listed, not called deleted" {
  git init -q nested && touch nested/inner.txt
  run src status
  [[ "$output" == *"$REAL/nested/"* ]]
  FZX_MODE=status run "$GIT_DIR_MOD/preview.sh" -- "$REAL/nested/"
  [[ "$output" == *"a repository of its own"* && "$output" == *inner.txt* && "$output" != *deleted* ]]
}

@test "status preview: a staged rename diffs against its original path, not as a whole new file" {
  seq 40 > long.txt && git add long.txt && git commit -qm long
  git mv long.txt renamed.txt && echo 41 >> renamed.txt && git add renamed.txt
  run src status
  local row
  row="$(grep "^$REAL/renamed.txt" <<< "$output")"
  [ "$(cut -f3 <<< "$row")" = "$REAL/long.txt" ]
  # the row's third field is what the preview gets as {3}
  FZX_MODE=status run "$GIT_DIR_MOD/preview.sh" -- "$REAL/renamed.txt" "$REAL/long.txt"
  [[ "$output" == *long.txt*renamed.txt* ]]
  [ "$(grep -c '^+[0-9]' <<< "$(sed 's/\x1b\[[0-9;:]*m//g' <<< "$output")")" -le 1 ]
  FZX_GIT_DIFF_FILTER=cat FZX_MODE=status run "$GIT_DIR_MOD/preview.sh" -- "$REAL/renamed.txt" "$REAL/long.txt"
  [[ "$(sed 's/\x1b\[[0-9;:]*m//g' <<< "$output")" == *"rename from long.txt"* ]]
}

@test "unstage before the first commit; ignore takes a name with pattern characters as it is; a branch named as a tag" {
  git tag feature
  run src branches
  [[ "$output" == *"feature"$'\t'* && "$output" != *"heads/feature"* ]]
  FZX_MODE=branches run "$GIT_DIR_MOD/actions.sh" switch -- feature
  git init -q -b main "$BATS_TEST_TMPDIR/new" && cd "$BATS_TEST_TMPDIR/new"
  touch '[ab].log' a.log
  git add .
  FZX_MODE=status run "$GIT_DIR_MOD/actions.sh" unstage -- "$(pwd -P)/a.log"
  [ "$status" -eq 0 ]
  [ "$(git diff --cached --name-only)" = "[ab].log" ]
  git rm -q --cached -- '[ab].log'
  FZX_MODE=status run "$GIT_DIR_MOD/actions.sh" ignore -- "$(pwd -P)/[ab].log"
  git check-ignore -q -- '[ab].log'
  ! git check-ignore -q -- a.log
}

@test "dotfiles: ctrl-o on a branch and alt-H open the next screen on the dotbare repository (--dotfiles)" {
  dotbare_fixture
  git --git-dir="$CFG" branch side
  load_libs log session
  fzx::session_create git "$GIT_DIR_MOD" --dotfiles
  fzx::state_set mode branches
  child_args() {
    local child="${1% -m*}"
    child="${child##* }"
    mapfile -d '' -t args < "$FZX_RUNTIME_DIR/sessions/$child/meta/args"
    printf '%s\n' "${args[*]}"
  }
  local args
  run "$FZX" _cb transform missing --dotfiles -- side
  [ "$status" -eq 0 ] && [[ "$output" == "become:"* ]] || false
  [ "$(child_args "$output")" = "--rev HEAD..side --dotfiles" ]
  run "$FZX" _cb transform into --dotfiles -- side
  [ "$status" -eq 0 ] && [[ "$output" == "become:"* ]] || false
  [ "$(child_args "$output")" = "--rev side --dotfiles" ]
}

@test "diff: a range that ends in a name with a dot: blame and the commits are that revision's" {
  local real="$(pwd -P)"
  git commit -qam wip
  git tag v1.0
  echo later >> a.txt && git commit -qam v11 && git tag v1.1
  echo after >> a.txt && git commit -qam after
  local range
  for range in v1.0..v1.1 v1.0...v1.1; do
    FZX_GIT_VIEW=blame run prev_rev diff "$range" "$real/a.txt"
    [[ "$output" == *later* && "$output" != *after* && "$output" != *"deleted in"* ]]
    FZX_MODE=diff run bash -c 'source "$1/../../lib/core.sh"; source "$1/preview.sh"; shift; git::preview2 "$@"' _ "$GIT_DIR_MOD" --rev "$range" -- "$real/a.txt"
    [[ "$output" == *v11* && "$output" != *after* && "$output" != *"no commits"* ]]
  done
}

@test "second preview: the file's commits, up to --rev; other modes say it is for files" {
  p2() { FZX_MODE="$1" run bash -c 'source "$1/../../lib/core.sh"; source "$1/preview.sh"; shift; git::preview2 "$@"' _ "$GIT_DIR_MOD" "${@:2}"; }
  local n real="$(pwd -P)"
  n="$(git -C "$real" log --follow --format=%h -- a.txt | wc -l)"
  p2 status -- "$real/a.txt"
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq "$n" ]
  [[ "$output" == *"$(git -C "$real" log -1 --format=%s -- a.txt)"* ]]
  local first
  first="$(git -C "$real" log --follow --format=%H -- a.txt | tail -n 1)"
  p2 commit --rev "$first" -- "$real/a.txt"
  [ "${#lines[@]}" -eq 1 ]
  p2 branches -- main
  [[ "$output" == *"history: for files"* ]]
}

@test "restore: a staged rename goes back to its original name; its history is the original's" {
  git checkout -q -- a.txt
  git mv a.txt b.txt
  local sep
  sep="$(source "$GIT_DIR_MOD/actions.sh" > /dev/null 2>&1; printf %s "$GIT_STASH_SEP")"
  FZX_MODE=status run bash -c 'source "$1/../../lib/core.sh"; source "$1/preview.sh"; shift; git::preview2 "$@"' _ "$GIT_DIR_MOD" -- "$REAL/b.txt" "$REAL/a.txt"
  [[ "$output" == *second* && "$output" == *first* ]]
  answers y
  run act status restore -- "$REAL/b.txt" "$REAL/s.txt" "$sep" "$REAL/a.txt" ""
  [ "$status" -eq 0 ]
  [ -e a.txt ] && [ ! -e b.txt ] && [ -e s.txt ] || false
  [ "$(git status --porcelain -- a.txt b.txt s.txt)" = "A  s.txt" ]
}

@test "grep: the editor opens at the first match's line, each file once" {
  printf '#!/bin/sh\nprintf "%%s " "$@"\n' > "$BATS_TEST_TMPDIR/ed" && chmod +x "$BATS_TEST_TMPDIR/ed"
  local sep
  sep="$(source "$GIT_DIR_MOD/actions.sh" > /dev/null 2>&1; printf %s "$GIT_STASH_SEP")"
  VISUAL="$BATS_TEST_TMPDIR/ed" run act grep edit -- "$REAL/a.txt" "$REAL/a.txt" "$REAL/s.txt" "$sep" 2 3 1
  [ "$output" = "+2 -- $REAL/a.txt $REAL/s.txt " ]
}

@test "nothing to list: a note, never a blank row (log, reflog, branches, tags), with emojify too" {
  mkdir "$BATS_TEST_TMPDIR/none" "$BATS_TEST_TMPDIR/stub"
  git init -q "$BATS_TEST_TMPDIR/none"
  printf '#!/bin/sh\ncat\necho\n' > "$BATS_TEST_TMPDIR/stub/emojify"
  chmod +x "$BATS_TEST_TMPDIR/stub/emojify"
  cd "$BATS_TEST_TMPDIR/none"
  local mode
  for mode in log reflog branches tags; do
    PATH="$BATS_TEST_TMPDIR/stub:$PATH" run src "$mode"
    [ "${#lines[@]}" -eq 1 ]
    [[ "${lines[0]}" == *"no "* ]]
  done
}

@test "status: a name with a tab is a row without an id, quoted; reading it never writes the index" {
  echo t > "$(printf 'a\tb')"
  run src status
  [[ "$output" == *"only git can act on it"* ]]
  local before
  before="$(stat -c %Y.%i .git/index)"
  touch a.txt
  src status > /dev/null
  FZX_MODE=status "$GIT_DIR_MOD/preview.sh" -- "$REAL/a.txt" > /dev/null
  [ "$(stat -c %Y.%i .git/index)" = "$before" ]
}

@test "squash and reword work with rebase.abbreviateCommands" {
  history3
  git config rebase.abbreviateCommands true
  GIT_EDITOR="printf 'c3 and c4\n' >" FZX_GIT_DESTRUCTIVE=1 act log squash -- "$(git rev-parse HEAD)"
  [ "$(subjects -2)" = "c3 and c4 wip " ]
  GIT_EDITOR="printf 'work\n' >" FZX_GIT_DESTRUCTIVE=1 act log reword -- "$(git rev-parse HEAD~1)"
  [ "$(subjects -3)" = "c3 and c4 work second " ]
}

@test "stash: untracked files are in its preview, and among the commit's files" {
  git reset -q --hard
  git stash push -q -u
  run bash -c "FZX_MODE=stash '$GIT_DIR_MOD/preview.sh' -- 'stash@{0}'"
  [[ "$output" == *"u space.txt"* && "$output" == *new* ]]
  run src commit --rev 'stash@{0}'
  [[ "$output" == *"u space.txt"* ]]
}

@test "log.showSignature: no row without an id in the log, reflog and stash" {
  git stash -q
  # a gpg that signs anything, and says so when it checks
  cat > "$BATS_TEST_TMPDIR/gpg" << 'EOF2'
#!/bin/sh
case "$*" in
  *--verify*) echo "gpg: Good signature from T" >&2; echo "[GNUPG:] GOODSIG 1 T" ;;
  *) cat > /dev/null; echo "[GNUPG:] SIG_CREATED " >&2; printf -- '-----BEGIN PGP SIGNATURE-----\nx\n-----END PGP SIGNATURE-----\n' ;;
esac
EOF2
  chmod +x "$BATS_TEST_TMPDIR/gpg"
  git config gpg.program "$BATS_TEST_TMPDIR/gpg"
  echo s > s2 && git add s2 && git commit -qS -m signed
  git config log.showSignature true
  git log -1 2>&1 | { grep "Good signature" > /dev/null; }
  local m
  for m in log reflog stash; do
    FZX_TOGGLES="" run src "$m"
    [ "$status" -eq 0 ]
    [[ "$output" != *"Good signature"* ]]
  done
}

@test "grep: grep.column set leaves the column out of the text" {
  git config grep.column true
  FZF_QUERY=two NO_COLOR=1 run src grep
  [ "$output" = "$REAL/a.txt"$'\t2\t'"a.txt:2: two" ]
}

@test "a branch with a tag's name: its own commits in the preview, ctrl-o and alt-H, and alt-B branches from it; the tag's in tags" {
  git stash -q
  git tag feature main~1
  FZX_MODE=branches run "$GIT_DIR_MOD/preview.sh" -- feature
  [[ "$output" == *"feature work"* ]]
  FZX_MODE=tags run "$GIT_DIR_MOD/preview.sh" -- feature
  [[ "$output" == *first* && "$output" != *"feature work"* && "$output" != *ambiguous* ]]
  source "$GIT_DIR_MOD/source.sh" || true
  source "$GIT_DIR_MOD/actions.sh" || true
  git::args
  fzx::require nav
  fzx::nav() { printf '%s\n' "$*"; }
  git::ask() { printf -v "$2" '%s' "$NEW"; }
  FZX_MODE=branches run git::transform into -- feature
  [[ "$output" == *"--rev refs/heads/feature "* ]]
  FZX_MODE=branches run git::transform missing -- feature
  [[ "$output" == *"--rev HEAD..refs/heads/feature "* ]]
  FZX_MODE=branches run git::transform into -- main
  [[ "$output" == *"--rev main "* ]]
  NEW=from-branch FZX_MODE=branches git::new_branch feature
  [ "$(git log -1 --format=%s)" = "feature work" ]
  NEW=from-tag FZX_MODE=tags git::new_branch feature
  [ "$(git log -1 --format=%s)" = "first" ]
}

@test "status, clean, stash: a git that fails is a failure, not an empty list" {
  printf 'not an index' > .git/index
  local m
  for m in status clean; do
    run src "$m"
    [ "$status" -ne 0 ]
    [[ "$output" == *"index file"* && "$output" != *"nothing to"* ]]
  done
}

@test "clean: a name with a tab, which its row shows as git quotes it, is previewed and removed" {
  local tab=$'t\tab \e1'
  printf 'inside\n' > "$tab"
  run src clean
  [[ "$output" == *"$REAL/\"t\\tab \\0331\""$'\t'* ]]
  FZX_MODE=clean run "$GIT_DIR_MOD/preview.sh" -- "$REAL/\"t\\tab \\0331\""
  [[ "$output" == *inside* ]]
  export FZX_TTY="$BATS_TEST_TMPDIR/tty"
  printf y > "$FZX_TTY"
  FZX_MODE=clean run "$GIT_DIR_MOD/actions.sh" drop -- "$REAL/\"t\\tab \\0331\""
  [ ! -e "$tab" ] && [ -e "u space.txt" ] || false
}

@test "authors and branches in wide characters keep the columns" {
  git stash -q
  git switch -qc 枝の名前
  echo w > w && git add w && GIT_AUTHOR_NAME=山田太郎 git commit -qm subjectwide
  FZX_TOGGLES="" run src log
  [ "$(cell_of "$(head -1 <<< "$output")" subjectwide)" -ge 0 ]
  local n
  # a %d decoration sits before the subject: the column after the author is the one that counts
  for n in author recent; do
    FZX_SORT="$n" FZX_TOGGLES="" run src log
    [ "$(printf '%s\n' "$output" | sed $'s/\u00a0.*/|/' | while IFS= read -r l; do cell_of "$l" '|'; done | sort -u | wc -l)" = 1 ]
  done
  FZX_TOGGLES="" run src branches
  [ "$(cell_of "$(grep 枝の名前 <<< "$output")" subjectwide)" = "$(cell_of "$(grep $'^feature\t' <<< "$output")" "feature work")" ]
}

@test "nothing to list: the note comes under the header row, which fzf takes off the list" {
  mkdir "$BATS_TEST_TMPDIR/none"
  git init -q "$BATS_TEST_TMPDIR/none"
  cd "$BATS_TEST_TMPDIR/none"
  local mode
  for mode in log reflog branches tags diff; do
    FZX_SORT_HEADER=1 run src "$mode"
    [ "${#lines[@]}" -eq 2 ]
    [[ "${lines[0]}" =~ [A-Z]{2} && "${lines[1]}" == *"no "* ]]
  done
  git commit -q --allow-empty -m nothing
  FZX_SORT_HEADER=1 run src commit --rev HEAD
  [[ "${lines[1]}" == *"the commit changes no files"* ]]
}

# go_act <mode> <action> [args...] -- <ids...>: an action as fzx runs it, its editor one that changes nothing
go_act() { FZX_MODE="$1" GIT_EDITOR=true FZX_TTY="$BATS_TEST_TMPDIR/answer" "$GIT_DIR_MOD/actions.sh" "${@:2}"; }

# answer <y|n>: what the next questions get
answer() { printf '%s' "$1" > "$BATS_TEST_TMPDIR/answer"; }

# clash: a clean tree on main, whose topic branch changes a.txt's line in another way in two commits
clash() {
  git reset -q --hard && git clean -qfd
  git switch -qc topic main~1
  echo topic > a.txt && git commit -qam "topic one"
  echo more > more.txt && git add more.txt && git commit -qm "topic two"
  git switch -q main
}

# operation: what git::operation says of the repository here
operation() { (source "$GIT_DIR_MOD/source.sh" || :; git::args && git::operation op text && printf '%s|%s' "$op" "$text"); }

# the actions listed here for an operation in progress
going_on() { FZX_ARGS_Q="" "$GIT_DIR_MOD/components.tsv" | awk -F'\t' '$1 == "action" && $3 == "-" { printf "%s ", $2 }'; }

@test "operation: none; a merge in conflict, said in the header, its sides, continue" {
  clash
  run operation
  [ "$status" -ne 0 ]
  [ -z "$(going_on)" ]
  ! git merge -q topic || false
  [ "$(operation)" = "merge|merge $(git rev-parse --short topic)" ]
  [ "$(going_on)" = "continue skip abort ours theirs " ]
  run "$FZX" -m git --dry-run
  [[ "$output" == *"in progress"* ]]
  run go_act status skip --
  [ "$status" -ne 0 ]
  [[ "$output" == *"no commit to skip"* ]]
  run go_act status theirs -- "$REAL/a.txt" "$REAL/more.txt"
  [[ "$output" == *"skipped, not in conflict: more.txt"* ]]
  [ "$(cat a.txt)" = topic ]
  [ -z "$(git ls-files --unmerged)" ]
  go_act status continue --
  [ "$(git rev-list --merges --count HEAD~1..HEAD)" -ge 1 ]
  run go_act status continue --
  [[ "$output" == *"no merge, rebase, cherry-pick or revert in progress"* ]]
}

@test "operation: a rebase with its place, branch and base; skip; abort asks; a side that deleted the file" {
  clash
  git switch -q topic
  ! git rebase -q main || false
  [ "$(operation)" = "rebase|rebase 1/2 of topic onto $(git rev-parse --short main)" ]
  answer n
  run go_act status abort --
  [ "$(operation)" != "" ]
  answer y
  go_act status abort --
  run operation
  [ "$status" -ne 0 ]
  [ "$(git symbolic-ref --short HEAD)" = topic ]
  ! git rebase -q main || false
  go_act status skip --
  run operation
  [ "$status" -ne 0 ]
  [ "$(git log -1 --format=%s)" = "topic two" ]
  [ "$(git rev-list --count main..HEAD)" -eq 1 ]
  # deleted here, changed there
  git switch -q main
  git rm -q a.txt && git commit -qm gone
  ! git cherry-pick topic~1 2> /dev/null || false
  git cherry-pick --abort 2> /dev/null || :
  git switch -qc other main~1 && echo o > a.txt && git commit -qam other && git switch -q main
  ! git cherry-pick other || false
  [[ "$(operation)" == "cherry-pick|cherry-pick "* ]]
  go_act status ours -- "$REAL/a.txt"
  [ ! -e a.txt ]
  [ -z "$(git ls-files --unmerged)" ]
}

@test "pick and revert: a merge with -m 1 once agreed to; merges among plain commits are refused" {
  git reset -q --hard && git clean -qfd
  git switch -qc side main && echo s > side.txt && git add side.txt && git commit -qm side
  git switch -qc base main && git merge -q --no-ff -m "merge side" side
  git switch -q main
  local m
  m="$(git rev-parse base)"
  answer n
  go_act log pick -- "$m"
  [ ! -e side.txt ]
  run go_act log pick -- "$m" "$(git rev-parse feature)"
  [[ "$output" == *"cannot be taken together"* ]]
  [ ! -e side.txt ]
  answer y
  go_act log pick -- "$m"
  [ -e side.txt ]
  git reset -q --hard base
  answer y
  go_act log revert -- "$m"
  [ ! -e side.txt ]
}

@test "remotes: address without a password, branches, last fetch, ahead and behind; its branches; fetch takes the chosen" {
  git remote add other https://me:sekret@host.test/o/r.git
  run src remotes
  [ "$status" -eq 0 ]
  [[ "${lines[-2]}" == origin$'\t'origin*"$REMOTE"*" 2 "*"↑1 ↓0"* ]]
  [[ "${lines[-1]}" == other$'\t'other*"https://host.test/o/r.git"*" 0   never"* ]]
  [[ "$output" != *sekret* ]]
  run env FZX_MODE=remotes "$GIT_DIR_MOD/preview.sh" -- other
  [[ "$output" == "https://host.test/o/r.git"* && "$output" != *sekret* ]]
  run env FZX_MODE=remotes "$GIT_DIR_MOD/preview.sh" -- origin
  [[ "$output" == *"feature work"* ]]
  run src branches --remote origin
  [[ "$output" == *$'origin/main\t'* && "$output" == *$'origin/feature\t'* && "$output" != *$'\nmain\t'* ]]
  # other is never asked
  run go_act remotes fetch -- origin
  [ "$status" -eq 0 ]
  git remote remove other && git remote remove origin
  run src remotes
  [[ "$output" == *"no remotes"* ]]
}

@test "remotes: enter opens the branches, in a picker it prints the name" {
  stub_fzf
  run "$FZX" -m git:remotes
  read_fzf_args
  [[ "$(fzf_bind enter)" == *"transform into"* ]]
  run "$FZX" --print -m git:remotes
  read_fzf_args
  [[ "$(fzf_bind enter)" != *"transform into"* ]]
}

@test "bare: the log first, and the modes that need no work tree; the others say what git says" {
  cd "$REMOTE"
  run src log
  [[ "$output" == *first* ]]
  run src branches
  [[ "$output" == *$'feature\t'* ]]
  run src worktrees
  [[ "$output" == *bare* ]]
  run src status
  [ "$status" -ne 0 ]
  [[ "$output" == *"must be run in a work tree"* ]]
  run src templates
  [ "$status" -ne 0 ]
  [ ! -e "$REMOTE/.gitignore" ]
  (source "$GIT_DIR_MOD/source.sh" || :; FZX_ARGS=(); git::start_mode status m; [ "$m" = log ]; git::start_mode tags m; [ "$m" = tags ])
  source "$GIT_DIR_MOD/manifest.sh"
  git::applicable git:log
  ! git::applicable git || false
  ! git::applicable git:remotes || false
  cd "$REPO"
  unset _GIT_WORK_TREE
  git::applicable git
  git::applicable git:remotes
  cd "$BATS_TEST_TMPDIR"
  unset _GIT_WORK_TREE
  ! git::applicable git:log || false
  run src log
  [[ "$output" == *"not inside a git work tree"* ]]
}

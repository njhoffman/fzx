#!/usr/bin/env bats
# the repos module over fixture repositories under a stubbed ghq

load test_helper

REPOS="$(readlink -f "$BATS_TEST_DIRNAME/../modules/repos")"

# git with a fixed identity, quiet
g() { git -c user.name=t -c user.email=t@t -c init.defaultBranch=main "$@" > /dev/null 2>&1; }

setup() {
  setup_fzx
  # the plain Unicode icon set: what the assertions below spell out
  export FZX_ICONS=unicode
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  G="$BATS_TEST_TMPDIR/ghq"
  mkdir -p "$G/github.com/me" "$G/github.com/other" "$G/gitlab.com/team" "$BATS_TEST_TMPDIR/remotes"
  # me/alpha: one commit ahead of its origin, a changed file, a TODO.md with 2 open items
  g init --bare "$BATS_TEST_TMPDIR/remotes/alpha.git"
  g clone "$BATS_TEST_TMPDIR/remotes/alpha.git" "$G/github.com/me/alpha"
  A="$G/github.com/me/alpha"
  printf -- '- [ ] **One** (p1) [bug]: x\n- [x] **Done** (p2) [bug]: y\n- [ ] **Two** (p3) [feature]: z\n' > "$A/TODO.md"
  g -C "$A" add TODO.md && g -C "$A" commit -m first && g -C "$A" push -u origin main
  echo more >> "$A/TODO.md" && g -C "$A" commit -am second
  echo dirty > "$A/new.txt"
  # other/beta: clean, older commit; team/gamma on gitlab
  g init "$G/github.com/other/beta" && g -C "$G/github.com/other/beta" commit --allow-empty -m old --date=2020-01-01T00:00:00
  GIT_COMMITTER_DATE=2020-01-01T00:00:00 g -C "$G/github.com/other/beta" commit --allow-empty --amend -m old --date=2020-01-01T00:00:00
  g init "$G/gitlab.com/team/gamma" && g -C "$G/gitlab.com/team/gamma" commit --allow-empty -m init
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/ghq" << STUB
#!/usr/bin/env bash
case "\$1" in
  root) echo "$G" ;;
  list) printf '%s\n' "$G/github.com/me/alpha" "$G/github.com/other/beta" "$G/gitlab.com/team/gamma" ;;
esac
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/ghq"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  export FZX_REPOS_TTL=120
  conf 'FZX_REPOS_OWNERS=(me)'
}

conf() { mkdir -p "$FZX_CONFIG_DIR/modules/repos"; printf '%s\n' "$@" > "$FZX_CONFIG_DIR/modules/repos/config.sh"; }
plain() { sed 's/\x1b\[[0-9;:]*m//g'; }
src() { FZX_MODE="${1:-all}" "$REPOS/source.sh" | plain; }
# run a repos::function with config loaded
repos_fn() {
  FZX_REPO="$FZX_REPO" bash -c 'source "$FZX_REPO/lib/core.sh"; fzx::require log config; fzx::config_load "$1" repos; source "$1/actions.sh"; shift; "$@"' _ "$REPOS" "$@"
}

@test "before any scan: every repository, owner/name (host when not github), no state" {
  run src
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 3 ]
  [[ "$output" == *$'\t''me/alpha '* && "$output" == *$'\t''other/beta '* && "$output" == *$'\t''gitlab.com/team/gamma '* ]]
  [[ "$output" != *'●'* ]]
}

@test "scan: branch, changed files, ahead/behind, last commit, open TODO items" {
  run "$REPOS/source.sh" --scan "$A"
  [ "$status" -eq 0 ]
  IFS=$'\t' read -r dir branch changed ahead behind last todos <<< "$output"
  [ "$dir" = "$A" ] && [ "$branch" = main ] && [ "$changed" = 1 ] && [ "$ahead" = 1 ] && [ "$behind" = 0 ] || false
  [[ "$last" =~ ^[0-9]+$ ]] && [ "$todos" = 2 ] || false
}

@test "refresh fills the cache once per TTL; the rows then show the state" {
  run repos_fn repos::refresh
  [ "$status" -eq 0 ]
  [ "$(wc -l < "$FZX_CACHE_DIR/repos/status")" -eq 3 ]
  run repos_fn repos::refresh
  [ "$status" -eq 1 ]
  run src
  [[ "$output" == *'me/alpha'*'⎇ main'*'● 1 ↑ 1 ☐ 2'* ]]
  # a forced scan that finds nothing new leaves it alone and says so
  run repos_fn repos::refresh force
  [ "$status" -eq 1 ]
}

@test "modes filter on the scanned state and the owner" {
  repos_fn repos::refresh
  run src changed
  [ "${#lines[@]}" -eq 1 ] && [[ "${lines[0]}" == *alpha* ]] || false
  run src unsynced
  [ "${#lines[@]}" -eq 1 ] && [[ "${lines[0]}" == *alpha* ]] || false
  run src todos
  [ "${#lines[@]}" -eq 1 ]
  run src mine
  [ "${#lines[@]}" -eq 1 ] && [[ "${lines[0]}" == *me/alpha* ]] || false
}

@test "sort: newest commit first, or by name" {
  repos_fn repos::refresh
  run src
  [[ "${lines[2]}" == *other/beta* ]]
  FZX_SORT=name run src
  [[ "${lines[0]}" == *gitlab.com/team/gamma* && "${lines[1]}" == *me/alpha* && "${lines[2]}" == *other/beta* ]]
  # the sorted column underlined: the last commit's age, or the name
  run bash -c "'$REPOS/source.sh' | grep alpha"
  [[ "$output" =~ $'\e[4m'[0-9]+(m|h|d|w|mo|y)$'\e[0m' ]]
  run bash -c "FZX_SORT=name '$REPOS/source.sh' | grep alpha"
  [[ "$output" == *$'\e[4malpha\e[0m'* ]]
  # a header row (FZX_SORTED_SHOW=header) over the columns, the sorted one marked, the rows plain
  export FZX_SORTED_SHOW=header FZX_SORT_HEADER=1 FZX_SORTED_ARROWS='^ v'
  run "$REPOS/source.sh"
  [[ "${lines[0]}" == $'\tREPOSITORY '*'BRANCH '*$'\e[1;38;5;45mAGE^\e[0m  STATUS' && "$output" != *$'\e[4m'* ]]
  # (the unicode icons: the branch's, then the changed files')
  local row
  row="$(grep alpha <<< "$output")"
  header_aligned 1 "${lines[0]}" BRANCH "$row" "⎇"
  header_aligned 1 "${lines[0]}" STATUS "$row" "●"
}

@test "extra roots: their repositories are added, links into ghq collapse" {
  mkdir -p "$BATS_TEST_TMPDIR/git" "$BATS_TEST_TMPDIR/own"
  ln -s "$A" "$BATS_TEST_TMPDIR/git/alpha"
  g init "$BATS_TEST_TMPDIR/own/delta"
  conf 'FZX_REPOS_OWNERS=(me)' "FZX_REPOS_ROOTS=('$BATS_TEST_TMPDIR/git' '$BATS_TEST_TMPDIR/own')"
  run src
  [ "${#lines[@]}" -eq 4 ]
  [[ "$output" == *delta* ]]
}

@test "standalone (fzx rows): no scan yet, one is started; changed waits for it, and it outlives the rows timeout" {
  [ ! -e "$FZX_CACHE_DIR/repos/status" ]
  run "$FZX" rows repos:changed
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 1 ] && [[ "${lines[0]}" == "$A"$'\t'* ]] || false
  # stopped by the timeout: the scan still lands
  rm -rf "$FZX_CACHE_DIR/repos"
  FZX_REPOS_JOBS=1 FZX_ROWS_TIMEOUT=0.01 run "$FZX" rows repos:unsynced
  local i
  for ((i = 0; i < 100; i++)); do [[ -s "$FZX_CACHE_DIR/repos/status" ]] && break; sleep 0.1; done
  [ "$(wc -l < "$FZX_CACHE_DIR/repos/status")" -eq 3 ]
}

@test "rescan replaces only the given repositories' rows" {
  repos_fn repos::refresh
  rm "$A/new.txt"
  run repos_fn repos::rescan "$A"
  [ "$(wc -l < "$FZX_CACHE_DIR/repos/status")" -eq 3 ]
  run src changed
  [ "${#lines[@]}" -eq 1 ]
  [[ "${lines[0]}" == $'\t'*"no repository has uncommitted changes"* ]]
}

@test "fetch picks up new upstream commits; bad paths are refused" {
  repos_fn repos::refresh
  # another clone pushes two commits
  g clone "$BATS_TEST_TMPDIR/remotes/alpha.git" "$BATS_TEST_TMPDIR/elsewhere"
  g -C "$BATS_TEST_TMPDIR/elsewhere" commit --allow-empty -m up1
  g -C "$BATS_TEST_TMPDIR/elsewhere" commit --allow-empty -m up2
  g -C "$BATS_TEST_TMPDIR/elsewhere" push origin main
  run "$REPOS/actions.sh" fetch "$A"
  [ "$status" -eq 0 ]
  [[ "$output" == *fetched* ]]
  # alpha's row by name: its last commit can share a second with gamma's, so the order can vary
  run bash -c "FZX_MODE=all '$REPOS/source.sh' | grep 'me/alpha' | sed 's/\x1b\[[0-9;:]*m//g'"
  [[ "$output" == *'↑ 1 ↓ 2'* ]]
  run "$REPOS/actions.sh" fetch "$BATS_TEST_TMPDIR"
  [ "$status" -eq 2 ]
}

@test "remote web addresses from ssh and https remotes" {
  g -C "$G/github.com/other/beta" remote add origin git@github.com:other/beta.git
  g -C "$G/gitlab.com/team/gamma" remote add origin https://gitlab.com/team/gamma.git
  [ "$(repos_fn repos::url "$G/github.com/other/beta")" = https://github.com/other/beta ]
  [ "$(repos_fn repos::url "$G/gitlab.com/team/gamma")" = https://gitlab.com/team/gamma ]
}

@test "preview: path, status, commits and the open TODO items by priority" {
  run bash -c "'$REPOS/preview.sh' '$A' | sed 's/\x1b\[[0-9;:]*m//g'"
  [ "$status" -eq 0 ]
  [[ "$output" == *'## main...origin/main [ahead 1]'* && "$output" == *'second'* ]]
  [[ "$output" == *'TODO (2 open)'*'P1 One'*'P3 Two'* ]]
}

@test "preview: a status longer than the preview is cut, not reported as too long (under pipefail, as fzx runs it)" {
  local big="$BATS_TEST_TMPDIR/big"
  git init -q "$big"
  (cd "$big" && touch f{0001..4000}.txt)
  run bash -c "bash -o pipefail '$REPOS/preview.sh' '$big' | sed 's/\x1b\[[0-9;:]*m//g'"
  [ "$status" -eq 0 ]
  [[ "$output" != *'took too long'* ]]
  [ "$(grep -c '^?? f' <<< "$output")" -eq 14 ]
}

@test "under fzx: the scan is bound to start, ctrl-o opens git on the repository" {
  stub_fzf
  run "$FZX" -m repos
  [ "$status" -eq 0 ]
  fzf_binds start | grep -qxF "start:+bg-transform:$FZX _cb transform refresh"
  [ "$(fzf_bind ctrl-o)" = "ctrl-o:transform:$FZX _cb nav goto git {1}" ]
}

@test "under fzx: ctrl-r rescans in the background, then reloads; the actions menu says what enter does" {
  stub_fzf
  "$FZX" --keep -m repos
  local sid bind
  sid="$(basename "$(session_dirs)")"
  bind="$(fzf_binds ctrl-r | tail -1)"
  [[ "$bind" == "ctrl-r:"*"bg-transform($FZX _cb notify rescan {+s1})" ]]
  # enter is go, the default action's row says so; a picker (FZX_PRINT=1) prints, and the enter row says that
  [ ! -e "$FZX_RUNTIME_DIR/sessions/$sid/meta/enter" ]
  [ "$(fzf_bind enter)" = "enter:become($FZX _cb action go {+s1})" ]
  local psid
  FZX_PRINT=1 "$FZX" --keep -m repos
  psid="$(basename "$(ls -td "$FZX_RUNTIME_DIR"/sessions/*/ | head -1)")"
  [ "$(< "$FZX_RUNTIME_DIR/sessions/$psid/meta/enter")" = "print the repository's path (the zsh widget cds there)" ]
  # the notify callback scans, then reloads the list and says so in the footer
  FZX_SESSION="$sid" run "$FZX" _cb notify rescan "$A"
  [ "$status" -eq 0 ]
  [[ "$output" == *"reload($FZX _cb source)+change-footer("*"scan every repository again"* ]]
  [ "$(wc -l < "$FZX_CACHE_DIR/repos/status")" -eq 3 ]
}

@test "rescan during a running scan waits for it instead of scanning again" {
  mkdir -p "$FZX_CACHE_DIR/repos"
  # a scan holding the lock (until its fifo is written)
  mkfifo "$BATS_TEST_TMPDIR/go"
  flock "$FZX_CACHE_DIR/repos/scan.lock" -c "read < '$BATS_TEST_TMPDIR/go'" &
  local holder=$!
  sleep 0.3
  repos_fn repos::action rescan > /dev/null &
  local pid=$! i
  # still waiting while the scan holds the lock
  sleep 2
  kill -0 "$pid"
  echo > "$BATS_TEST_TMPDIR/go"
  wait "$holder"
  # done once it is released, without a scan of its own
  for ((i = 0; i < 100; i++)); do kill -0 "$pid" 2> /dev/null || break; sleep 0.1; done
  ! kill -0 "$pid" 2> /dev/null || false
  wait "$pid"
  [ ! -f "$FZX_CACHE_DIR/repos/status" ]
  # no scan running: it scans
  run repos_fn repos::action rescan
  [ "$(wc -l < "$FZX_CACHE_DIR/repos/status")" -eq 3 ]
}

@test "refresh transform: through fzx's callback, a reload of the source when the scan changed the cache" {
  stub_fzf
  "$FZX" --keep -m repos
  local sid
  sid="$(basename "$(session_dirs)")"
  FZX_SESSION="$sid" run "$FZX" _cb transform refresh
  [ "$status" -eq 0 ]
  [ "$output" = "reload:$FZX _cb source" ]
  # within the TTL: no scan, no reload
  FZX_SESSION="$sid" run "$FZX" _cb transform refresh
  [ -z "$output" ]
}

@test "a scan killed mid-way (fzf leaving) holds no lock: the next refresh scans; its partial file is gc's" {
  mkdir -p "$FZX_CACHE_DIR/repos"
  # an older fzx's directory lock is replaced
  mkdir "$FZX_CACHE_DIR/repos/scan.lock"
  # the scan stops in git; SIGKILL to its process group, as fzf does
  mkdir -p "$BATS_TEST_TMPDIR/slow"
  printf '#!/bin/sh\nsleep 30\n' > "$BATS_TEST_TMPDIR/slow/git"
  chmod +x "$BATS_TEST_TMPDIR/slow/git"
  FZX_REPO="$FZX_REPO" REPOS="$REPOS" PATH="$BATS_TEST_TMPDIR/slow:$PATH" setsid bash -c 'echo $$ > "$1/pgid"; shift; "$@"' _ "$BATS_TEST_TMPDIR" \
    bash -c "$(declare -f repos_fn); repos_fn repos::refresh force" &
  local i
  for ((i = 0; i < 50; i++)); do compgen -G "$FZX_CACHE_DIR/tmp/[0-9]*" > /dev/null && break; sleep 0.1; done
  compgen -G "$FZX_CACHE_DIR/tmp/[0-9]*" > /dev/null
  run flock -n "$FZX_CACHE_DIR/repos/scan.lock" true
  [ "$status" -ne 0 ]
  kill -KILL -- "-$(< "$BATS_TEST_TMPDIR/pgid")"
  wait || :
  # free once every killed process has exited (wait reaps only the group's leader; the rest go a moment later)
  for ((i = 0; i < 50; i++)); do flock -n "$FZX_CACHE_DIR/repos/scan.lock" true && break; sleep 0.1; done
  run flock -n "$FZX_CACHE_DIR/repos/scan.lock" true
  [ "$status" -eq 0 ]
  run repos_fn repos::refresh force
  [ "$status" -eq 0 ]
  [ "$(wc -l < "$FZX_CACHE_DIR/repos/status")" -eq 3 ]
  ! compgen -G "$FZX_CACHE_DIR/repos/status.*" || false
  # the killed scan's file names a process that is gone: gc's to remove
  local f
  for f in "$FZX_CACHE_DIR"/tmp/*; do
    [ ! -d "/proc/$(basename "${f%%.*}")" ]
  done
}

@test "remotes: every form git takes as a web address, without a user, a token or ssh's port; a path is none" {
  load_libs remote
  local t u
  for t in 'git@github.com:o/r.git https://github.com/o/r' 'github.com:o/r https://github.com/o/r' \
    'ssh://git@host.test:2222/o/r.git https://host.test/o/r' 'ssh://git@ssh.github.com:443/o/r.git https://github.com/o/r' \
    'https://me:tok@en@github.com/o/r.git/ https://github.com/o/r' 'https://tok@git.test:8443/o/r https://git.test:8443/o/r' \
    'http://git.test/o/r.git http://git.test/o/r' 'git://git.test/o/r.git https://git.test/o/r' \
    'git@[::1]:o/r.git https://[::1]/o/r' 'git@GitHub.com:/o/r.git https://github.com/o/r'; do
    u=""
    fzx::remote_web "${t% *}" u
    [ "$u" = "${t#* }" ]
  done
  for t in /srv/git/r.git ../r.git file:///srv/r.git ./a:b; do ! fzx::remote_web "$t" u || false; done
  g -C "$G/github.com/other/beta" remote add origin ssh://git@git.test:2222/other/beta.git
  g -C "$G/gitlab.com/team/gamma" remote add origin https://oauth2:secret@gitlab.com/team/gamma.git
  [ "$(repos_fn repos::url "$G/github.com/other/beta")" = https://git.test/other/beta ]
  [ "$(repos_fn repos::url "$G/gitlab.com/team/gamma")" = https://gitlab.com/team/gamma ]
}

@test "a remote is shown without its user or password; ssh's user stays" {
  load_libs remote
  local t u
  for t in 'https://tok@host.test/o/r https://host.test/o/r' 'https://me:p@ss@host.test/o/r https://host.test/o/r' \
    'https://host.test/o/@r https://host.test/o/@r' 'ssh://git:pw@host.test:22/o/r ssh://git@host.test:22/o/r' \
    'git@github.com:o/r.git git@github.com:o/r.git' '/srv/a@b/r.git /srv/a@b/r.git'; do
    fzx::remote_shown "${t% *}" u
    [ "$u" = "${t#* }" ]
  done
  git -C "$A" remote set-url origin https://me:sekret@git.test/o/r.git
  run "$REPOS/preview.sh" "$A"
  [[ "$output" == *"https://git.test/o/r.git"* && "$output" != *sekret* ]]
}

@test "browse: each repository's web address; one without a remote is named, the others still open" {
  g -C "$G/github.com/other/beta" remote add origin git@github.com:other/beta.git
  mkdir -p "$BATS_TEST_TMPDIR/xbin"
  printf '#!/usr/bin/env bash\necho "$1" >> "%s/opened"\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/xbin/xdg-open"
  chmod +x "$BATS_TEST_TMPDIR/xbin/xdg-open"
  PATH="$BATS_TEST_TMPDIR/xbin:$PATH" run "$FZX_REPO/modules/repos/actions.sh" browse "$G/gitlab.com/team/gamma" "$G/github.com/other/beta"
  [ "$status" -eq 1 ]
  [[ "$output" == *"no origin remote: $G/gitlab.com/team/gamma"* ]]
  local i
  for ((i = 0; i < 50; i++)); do [[ -s "$BATS_TEST_TMPDIR/opened" ]] && break; sleep 0.1; done
  [ "$(< "$BATS_TEST_TMPDIR/opened")" = https://github.com/other/beta ]
}

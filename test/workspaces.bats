#!/usr/bin/env bats
# the workspaces module against a stub workspace command (its scripts/ directory beside a layouts/ one, as in
# ~/.config/tmux), a stub family-stay.sh and a stub tmux

load test_helper

WS="$(readlink -f "$BATS_TEST_DIRNAME/../modules/workspaces")"

setup() {
  setup_fzx
  export NO_COLOR=1 FZX_ICONS=none TMUX=/tmp/tmux-test,1,0
  local root="$BATS_TEST_TMPDIR/tmux"
  mkdir -p "$root/scripts" "$root/layouts" "$BATS_TEST_TMPDIR/bin" "$HOME_REPO"
  export FZX_WORKSPACE_CMD="$root/scripts/workspace" WS_CALLS="$BATS_TEST_TMPDIR/calls"
  # KEY NAME TYPE ROOT STATE
  printf '%s\n' \
    $'main-nvim\tmain-nvim\tmain-nvim\t'"$HOME"$'/.config/nvim\tclosed' \
    $'main-fzx\tmain-fzx\tclaude\t'"$HOME_REPO"$'\topen' \
    $'main-shell\tmain-shell\tsession\t'"$HOME"$'\topen' \
    "$HOME/src/site"$'\tmain-site\tgit\t'"$HOME/src/site"$'\tclosed' \
    "$HOME/notes"$'\tmain-notes\tgeneric\t'"$HOME/notes"$'\tclosed' > "$BATS_TEST_TMPDIR/list"
  cat > "$FZX_WORKSPACE_CMD" << 'STUB'
#!/usr/bin/env bash
echo "workspace $*" >> "$WS_CALLS"
L="$BATS_TEST_TMPDIR/list"
case "$1" in
  list) cat "$L" ;;
  type) awk -F'\t' -v k="$2" '$1 == k { print $2 "\t" $3 "\t" $4 "\t" $5; f = 1 } END { exit !f }' "$L" ;;
  open) [[ "${*: -1}" != "${WS_FAIL:-}" ]] || { echo "workspace: cannot open ${*: -1}" >&2; exit 1; } ;;
  predefined) [[ "$2" == main-nvim ]] && echo "$BATS_TEST_TMPDIR/tmux/layouts/main-nvim.sh" || exit 1 ;;
esac
exit 0
STUB
  printf '#!/usr/bin/env bash\necho "family-stay $*" >> "$WS_CALLS"\n' > "$root/scripts/family-stay.sh"
  printf '# shellcheck shell=bash\n# main-nvim: the neovim configuration. nvim on the left,\n# the log on the right.\n\nROOT=x\n' > "$root/layouts/main-nvim.sh"
  printf '# shellcheck shell=bash\n# git: any other git work tree. nvim on the left, a shell on the right.\ndetect() { :; }\n' > "$root/layouts/20-git.sh"
  cat > "$BATS_TEST_TMPDIR/bin/tmux" << 'STUB'
#!/usr/bin/env bash
case "$1" in
  show-options) echo main ;;
  list-panes) printf '1\tzsh\t1\tzsh\t%s\t10\n1\tzsh\t2\tclaude\t%s/x\t11\n2\tlogs\t1\ttail\t/var/log\t00\n' "$HOME" "$HOME" ;;
  *) echo "tmux $*" >> "$WS_CALLS" ;;
esac
STUB
  chmod +x "$root/scripts/"* "$BATS_TEST_TMPDIR/bin/tmux"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

# a claude project with a branch, a change and two open TODO items
HOME_REPO="$BATS_TEST_TMPDIR/repo"
repo() {
  git -C "$HOME_REPO" init -q -b main
  printf -- '- [ ] one\n- [x] done\n- [ ] two\n' > "$HOME_REPO/TODO.md"
}

src() { FZX_MODE="$1" "$WS/source.sh"; }

@test "rows: open sessions, then predefined ones, then the rest, a state mark, names without the family prefix, the type, roots under ~" {
  run src all
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 5 ]
  IFS=$'\t' read -r key state type root display <<< "${lines[2]}"
  [ "$key" = main-nvim ] && [ "$state" = closed ] && [ "$type" = main-nvim ] && [ "$root" = "$HOME/.config/nvim" ] || false
  [[ "$display" == *" nvim   main-nvim  ~/.config/nvim" ]]
  [[ "$(printf '%s\n' "${lines[@]}" | cut -f1 | tr '\n' ' ')" == "main-fzx main-shell main-nvim $HOME/src/site $HOME/notes " ]]
  [[ "${lines[3]}" == *" site   git        ~/src/site" ]]
  # a predefined one that is open is among the open ones
  sed -i '/^main-nvim/s/closed$/open/' "$BATS_TEST_TMPDIR/list"
  [ "$(src all | head -3 | cut -f1,2 | tr '\n\t' ' :')" = "main-nvim:open main-fzx:open main-shell:open " ]
}

@test "modes: open sessions, recent directories, predefined sessions" {
  [ "$(src open | cut -f1 | tr '\n' ' ')" = "main-fzx main-shell " ]
  [ "$(src recent | cut -f1 | tr '\n' ' ')" = "$HOME/src/site $HOME/notes " ]
  [ "$(src predefined | cut -f1)" = main-nvim ]
  FZX_WORKSPACE_CMD=/nonexistent run src all
  [ "$status" -eq 2 ] && [[ "$output" == *"no workspace command"* ]] || false
}

@test "preview: an open session's windows and panes; a closed one's layout; a claude root's git and TODO" {
  repo
  run "$WS/preview.sh" main-fzx open claude "$HOME_REPO"
  [ "${lines[0]}" = main-fzx ]
  [[ "$output" == *"state   open"* ]]
  [[ "$output" == *"1: zsh"*"   1 zsh  ~"*"  *2 claude  ~/x"*"2: logs"*"   1 tail  /var/log"* ]]
  [[ "$output" == *"branch  main, 1 changed"*"?? TODO.md"* ]]
  [[ "$output" == *"todo    2 open in TODO.md"* ]]
  run "$WS/preview.sh" main-nvim closed main-nvim "$HOME/.config/nvim"
  [[ "$output" == *"layout  "*"/layouts/main-nvim.sh"* ]]
  [[ "$output" == *"  main-nvim: the neovim configuration. nvim on the left,"$'\n'"  the log on the right." ]]
  [[ "$output" != *shellcheck* && "$output" != *ROOT=* ]]
  run "$WS/preview.sh" "$HOME/src/site" closed git "$HOME/src/site"
  [[ "$output" == *"20-git.sh"*"  git: any other git work tree."* ]]
  # the rows' fields are enough: workspace type only for a piped row that has none
  ! grep -q '^workspace type' "$WS_CALLS" || false
  run "$WS/preview.sh" main-nvim
  [[ "$output" == *"layout  "*"/layouts/main-nvim.sh"* ]]
  grep -q '^workspace type main-nvim' "$WS_CALLS"
}

@test "actions: open one (main: --main; on WORKSPACE_CLIENT), reset and kill open sessions, forget recent directories" {
  "$WS/actions.sh" main -- main-shell
  WORKSPACE_CLIENT=/dev/pts/9 "$WS/actions.sh" main -- main-fzx
  "$WS/actions.sh" open -- main-shell
  WORKSPACE_CLIENT=/dev/pts/9 "$WS/actions.sh" open -- "$HOME/notes"
  "$WS/actions.sh" reset -- main-fzx
  "$WS/actions.sh" kill -- main-fzx main-shell
  "$WS/actions.sh" forget -- "$HOME/notes"
  [ "$(grep -v ' type \| list$' "$WS_CALLS")" = "workspace open --main main-shell
workspace open -c /dev/pts/9 --main main-fzx
workspace open main-shell
workspace open -c /dev/pts/9 $HOME/notes
workspace reset --yes main-fzx
family-stay kill main-fzx
family-stay kill main-shell
workspace forget $HOME/notes" ]
  # closed ones are not killed or reset; sessions are not forgotten
  : > "$WS_CALLS"
  run "$WS/actions.sh" kill -- main-nvim "$HOME/notes"
  [ "$status" -eq 1 ] && [[ "$output" == *"main-nvim is not an open session"* ]] || false
  run "$WS/actions.sh" forget -- main-fzx
  [ "$status" -eq 1 ] && [[ "$output" == *"not a recent directory"* ]] || false
  # nor is a directory the toggles add, which is no workspace yet
  run "$WS/actions.sh" forget -- "$HOME/fresh"
  [ "$status" -eq 1 ] && [[ "$output" == *"$HOME/fresh is not a recent directory"* ]] || false
  [ -z "$(grep -v ' type \| list$' "$WS_CALLS")" ]
  # without family-stay.sh: tmux kill-session
  rm "$BATS_TEST_TMPDIR/tmux/scripts/family-stay.sh"
  "$WS/actions.sh" kill -- main-shell
  grep -qx 'tmux kill-session -t =main-shell' "$WS_CALLS"
}

@test "actions: several are created detached, then the first is shown; one that fails does not stop the rest" {
  WORKSPACE_CLIENT=/dev/pts/9 run "$WS/actions.sh" main -- main-fzx "$HOME/notes" main-nvim
  [ "$status" -eq 0 ] && [ -z "$output" ] || false
  [ "$(cat "$WS_CALLS")" = "workspace open -c /dev/pts/9 --detach main-fzx
workspace open -c /dev/pts/9 --detach $HOME/notes
workspace open -c /dev/pts/9 --detach main-nvim
workspace open -c /dev/pts/9 --main main-fzx" ]
  : > "$WS_CALLS"
  WS_FAIL=main-fzx run "$WS/actions.sh" open -- main-fzx "$HOME/notes" main-nvim
  [ "$status" -eq 2 ] && [[ "$output" == *"cannot open main-fzx"* ]] || false
  [ "$(tail -n 1 "$WS_CALLS")" = "workspace open $HOME/notes" ]
  # none could be
  : > "$WS_CALLS"
  WS_FAIL=x run "$WS/actions.sh" open -- x x
  [ "$status" -eq 2 ] && [ "$(grep -c . "$WS_CALLS")" -eq 2 ] || false
}

# unsaved: directories with Claude sessions and repositories, some of them workspaces already. The list's roots
# are resolved paths, as the workspace command's are.
unsaved() {
  local p now
  p="$(readlink -f "$BATS_TEST_TMPDIR")/p" now="$(date +%s)"
  P="$p"
  mkdir -p "$p"/{old,new,saved/sub,saved/own,solo,both}
  printf '%s\n' $'main-saved\tmain-saved\tclaude\t'"$p/saved"$'\topen' >> "$BATS_TEST_TMPDIR/list"
  # path name mode version branch dirty ahead behind open p1 overdue last sessions source
  local row
  for row in "old 100 2 own" "new 200 1 own" "none 0 0 own" "saved 300 4 own" "saved/sub 250 1 sessions" \
    "saved/own 50 1 own" "gone 400 1 own" "both 150 1 own"; do
    read -r d t n s <<< "$row"
    printf '%s\t%s\tgit\t\t\t0\t0\t0\t0\t0\t0\t%s\t%s\t%s\n' "$p/$d" "${d##*/}" "$t" "$n" "$s"
  done > "$BATS_TEST_TMPDIR/claude-rows"
  mkdir -p "$p/none" "$FZX_CACHE_DIR/claude"
  cp "$BATS_TEST_TMPDIR/claude-rows" "$FZX_CACHE_DIR/claude/projects"
  printf '#!/usr/bin/env bash\necho run >> "%s/scans"\ncat "%s/claude-rows"\n' "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/bin/claude-projects"
  printf '#!/usr/bin/env bash\n[[ "$1" == list ]] && printf "%%s\\n" "%s/solo" "%s/saved" "%s/both" || echo "%s"\n' "$p" "$p" "$p" "$p" > "$BATS_TEST_TMPDIR/bin/ghq"
  chmod +x "$BATS_TEST_TMPDIR/bin/"*
}

@test "toggles: off by default; claude and repos add the directories that are not workspaces, in mode all" {
  unsaved
  [ "$(src all | wc -l)" -eq 6 ]
  # sessions newest first; not those without one, saved, below a saved claude root (unless a project of its
  # own), or gone
  run bash -c 'FZX_TOGGLES=claude "$1/source.sh" | tail -n +7 | cut -f1-4' _ "$WS"
  [ "$output" = "$P/new"$'\tnew\tclaude\t'"$P/new
$P/both"$'\tnew\tclaude\t'"$P/both
$P/old"$'\tnew\tclaude\t'"$P/old
$P/saved/own"$'\tnew\tclaude\t'"$P/saved/own" ]
  [ "$(FZX_TOGGLES=repos src all | tail -n +7 | cut -f1-3)" = "$P/both"$'\tnew\tgit\n'"$P/solo"$'\tnew\tgit' ]
  # a directory both have is there once, as claude
  [ "$(FZX_TOGGLES="claude repos" src all | tail -n +7 | cut -f3 | tr '\n' ' ')" = "claude claude claude claude git " ]
  # a long name is cut: the paths stay in view
  mkdir "$P/a-very-long-repository-name-here"
  printf '#!/usr/bin/env bash\n[[ "$1" == list ]] && echo "%s/a-very-long-repository-name-here"\n' "$P" > "$BATS_TEST_TMPDIR/bin/ghq"
  [[ "$(FZX_TOGGLES=repos src all | tail -n 1 | cut -f5)" == *" a-very-long-repository..  git"* ]]
  # the other modes have a state of their own
  [ "$(FZX_TOGGLES="claude repos" src recent | cut -f1 | tr '\n' ' ')" = "$HOME/src/site $HOME/notes " ]
  [ "$(FZX_TOGGLES="claude repos" src open | wc -l)" -eq 3 ]
}

@test "toggles: claude waits for the first scan and renews an old one behind the list" {
  unsaved
  rm "$FZX_CACHE_DIR/claude/projects"
  [ "$(FZX_TOGGLES=claude src all | tail -n +7 | wc -l)" -eq 4 ]
  [ "$(wc -l < "$BATS_TEST_TMPDIR/scans")" -eq 1 ]
  FZX_TOGGLES=claude src all > /dev/null
  [ "$(wc -l < "$BATS_TEST_TMPDIR/scans")" -eq 1 ]
  touch -d '10 minutes ago' "$FZX_CACHE_DIR/claude/projects"
  FZX_TOGGLES=claude src all > /dev/null
  local i
  for ((i = 0; i < 100; i++)); do
    [ "$(wc -l < "$BATS_TEST_TMPDIR/scans")" -eq 2 ] && return 0
    sleep 0.1
  done
  return 1
}

@test "under fzx: --dry-run exits 0 (workspace pick's check), enter opens in main, the actions bound" {
  run "$FZX" -m workspaces --dry-run
  [ "$status" -eq 0 ]
  stub_fzf
  run "$FZX" -m workspaces
  read_fzf_args
  [[ " ${FZF_ARGS[*]} " == *" --multi "* ]]
  [[ " ${FZF_ARGS[*]} " == *" --accept-nth=1 "* && " ${FZF_ARGS[*]} " == *" --with-nth=5 "* ]]
  [[ "$(fzf_bind alt-enter)" == *"open"* && "$(fzf_bind alt-enter)" == *"become"* ]]
  [[ "$(fzf_bind ctrl-x)" == *"kill"* && "$(fzf_bind alt-d)" == *"forget"* && "$(fzf_bind alt-X)" == *"reset"* ]]
  [ "$(fzf_bind enter)" = "enter:become($FZX _cb action main {+s1})" ]
  # a picker prints the key on enter
  FZX_PRINT=1 run "$FZX" -m workspaces
  run fzf_bind enter
  [ "$status" -ne 0 ]
}

@test "menu: applicable inside tmux with the command; summary counts open sessions and recent directories" {
  source "$WS/manifest.sh"
  workspaces::applicable workspaces
  [ "$(workspaces::summary workspaces)" = "2 open, 2 recent" ]
  TMUX="" run workspaces::applicable workspaces
  [ "$status" -ne 0 ]
  FZX_WORKSPACE_CMD=/nonexistent run workspaces::applicable workspaces
  [ "$status" -ne 0 ]
}

@test "repos and dirs: open as a workspace (alt-O) where the command is, not without it" {
  local m
  for m in repos dirs; do
    run "$FZX_REPO/modules/$m/components.tsv"
    [[ "$output" == *$'action\tworkspace\talt-O\t'* ]]
    FZX_WORKSPACE_CMD=/nonexistent run "$FZX_REPO/modules/$m/components.tsv"
    [[ "$output" != *workspace* ]]
  done
  "$FZX_REPO/modules/dirs/actions.sh" workspace "$HOME/notes"
  repo
  "$FZX_REPO/modules/repos/actions.sh" workspace "$HOME_REPO"
  [ "$(cat "$WS_CALLS")" = "workspace open $HOME/notes
workspace open $HOME_REPO" ]
}

@test "preview: a git status that takes too long is given up, not waited for" {
  local real
  real="$(command -v git)"
  printf '#!/usr/bin/env bash\n[[ " $* " == *" status "* ]] && { sleep 20; exit 0; }\nexec %q "$@"\n' "$real" > "$BATS_TEST_TMPDIR/bin/git"
  chmod +x "$BATS_TEST_TMPDIR/bin/git"
  git init -q "$HOME_REPO" 2> /dev/null || :
  source "$WS/preview.sh" || :
  local t max
  time_limit max 6 18
  t=$SECONDS
  run workspaces::repo "$HOME_REPO" git
  ((SECONDS - t < max))
  [[ "$output" == *"changes not read"* ]]
}

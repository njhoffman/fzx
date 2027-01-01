#!/usr/bin/env bash
# git actions (bound with execute, in the foreground) and the ctrl-o transform.
# Each action applies to one mode and does nothing in the others, so one binding serves every mode.

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# git::ask <prompt> <var>: a line from the terminal (from stdin when that is a pipe or a file)
git::ask() {
  local fd
  if [[ -p /dev/stdin || -f /dev/stdin ]]; then
    IFS= read -r "$2" || :
  elif { exec {fd}< /dev/tty; } 2> /dev/null; then
    IFS= fzx::tty_read -r -p "$1" -u "$fd" "$2" || :
    exec {fd}<&-
  else
    printf -v "$2" ''
  fi
}

# git::ordered <oldest|newest> <commits...>: the commits, deduplicated, in history order whatever order
# they were selected in (cherry-pick wants the oldest first, revert the newest); topological, since
# commit dates tie within a second. The walk stops once every commit has been seen.
git::ordered() {
  local order="$1" h
  local -A want=()
  shift
  for h; do
    h="$(git::g rev-parse --verify --quiet "$h^{commit}")" && want[$h]=1
  done
  ((${#want[@]})) || return 0
  git::g rev-list --topo-order "${!want[@]}" |
    awk -v n="${#want[@]}" 'NR == FNR { w[$1] = 1; next } $1 in w { print; if (++seen == n) exit }' \
      <(printf '%s\n' "${!want[@]}") - |
    if [[ "$order" == oldest ]]; then tac; else command cat; fi
}

# switch in commit mode: the files as they were in --rev, staged; files with local changes, or not in
# that commit, are skipped
git::restore_at() {
  local f rel rc=0 ok=()
  for f; do
    rel="${f#"$GIT_TOP"/}"
    if [[ -n "$(git::paths status --porcelain -- "$rel")" ]]; then
      printf 'skipped, it has local changes: %s\n' "$rel" >&2
      rc=1
    elif ! git::g cat-file -e "$GIT_REV:$rel" 2> /dev/null; then
      printf 'skipped, not in %s: %s\n' "$GIT_REV" "$rel" >&2
      rc=1
    else
      ok+=("$rel")
    fi
  done
  if ((${#ok[@]})); then
    git::paths restore --source="$GIT_REV" --staged --worktree -- "${ok[@]}" || rc=$?
  fi
  return "$rc"
}

# the selected paths, anchored to the work tree's root, appended to its .gitignore unless already there
git::ignore() {
  local f line file="$GIT_TOP/.gitignore"
  for f; do
    line="/${f#"$GIT_TOP"/}"
    # the characters of a pattern, and a blank at the end, as themselves
    line="$(sed 's/[][\\*?]/\\&/g; s/ $/\\ /' <<< "$line")"
    grep -qxF -- "$line" "$file" 2> /dev/null && continue
    [[ -s "$file" && -n "$(tail -c 1 "$file")" ]] && printf '\n' >> "$file"
    printf '%s\n' "$line" >> "$file"
    git::paths ls-files --error-unmatch -- "$f" > /dev/null 2>&1 &&
      printf 'note: %s is tracked; ignoring it does not untrack it (git rm --cached)\n' "$line" >&2
  done
  return 0
}

# git::add_templates <name...>: GitHub's templates appended to .gitignore, each under a "### NAME" header; one that is
# there already is left as it is. Every one is read before anything is written
git::add_templates() {
  local name src file="$GIT_TOP/.gitignore" names=() files=() i
  for name; do
    git::template_there "$name" && { printf 'already in .gitignore: %s\n' "$name"; continue; }
    git::template "$name" src || { printf 'git: cannot read the template: %s\n' "$name" >&2; return 1; }
    names+=("$name") files+=("$src")
  done
  for i in "${!names[@]}"; do
    if [[ -s "$file" ]]; then
      [[ -n "$(tail -c 1 "$file")" ]] && printf '\n' >> "$file"
      printf '\n' >> "$file"
    fi
    { printf '### %s\n' "${names[i]}" && command cat -- "${files[i]}"; } >> "$file" || return
  done
}

# a new branch at the selection, switched to; an empty name cancels
git::new_branch() {
  local name ref
  git::ask "new branch at $1: " name
  [[ -n "$name" ]] || return 0
  git::ref_of "$1" ref
  git::g switch -c "$name" "$ref"
}

# the destructive verbs run only with FZX_GIT_DESTRUCTIVE=1 (their rows are not even listed without it)
git::destructive() {
  [[ "${FZX_GIT_DESTRUCTIVE:-0}" == 1 ]] && return 0
  printf 'git: %s is destructive: set FZX_GIT_DESTRUCTIVE=1 to allow it\n' "$1" >&2
  return 1
}

# git::clean <absolute path...>: remove them with git clean (toggle ignored: ignored ones too), after a question
# naming them
git::clean() {
  local rels=() p args=(clean -f -d)
  git::clean_allowed || return 1
  for p; do
    git::clean_path "$p" p
    rels+=("${p#"$GIT_TOP"/}")
  done
  [[ " ${FZX_TOGGLES:-} " == *" ignored "* ]] && args+=(-x)
  git::confirm "remove (git clean):" "${rels[@]}" || return 0
  git::paths "${args[@]}" -- "${rels[@]}"
}

# git::reset_to <commit>: reset the current branch there, asking how; hard only with FZX_GIT_DESTRUCTIVE=1, and
# then asked again with what it would lose
git::reset_to() {
  local ans="" tty="${FZX_TTY:-/dev/tty}" hard="" subject changed
  (($# == 1)) || { printf 'git: reset takes one commit, got %s\n' "$#" >&2; return 1; }
  [[ "${FZX_GIT_DESTRUCTIVE:-0}" == 1 ]] && hard=", [h]ard"
  subject="$(git::g log -1 --no-show-signature --format='%h %s' "$1" --)"
  printf '\n\e[1mreset to\e[0m %s\n[s]oft (keep the changes staged), [m]ixed (keep them unstaged)%s, anything else cancels: ' \
    "$subject" "$hard" >> "$tty"
  IFS= read -rsn1 ans < "$tty" || :
  printf '\n' >> "$tty"
  case "$ans" in
    s) git::g reset --soft "$1" ;;
    m) git::g reset --mixed "$1" ;;
    h)
      git::destructive "reset --hard" || return 1
      changed="$(git::g status --porcelain | grep -vc '^??')" || :
      git::confirm "reset --hard, losing changes in $changed files, to:" "$subject" || return 0
      git::g reset --hard "$1"
      ;;
    *) return 0 ;;
  esac
}

# drop in status: tracked files lose their unstaged changes (the staged ones stay), untracked ones are
# deleted
git::discard() {
  local f tracked=() untracked=() rc=0
  for f; do
    if git::paths ls-files --error-unmatch -- "$f" > /dev/null 2>&1; then tracked+=("$f"); else untracked+=("$f"); fi
  done
  if ((${#tracked[@]})); then
    git::paths restore --worktree -- "${tracked[@]}" || rc=$?
  fi
  if ((${#untracked[@]})); then
    git::paths clean -f -d -- "${untracked[@]}" || rc=$?
  fi
  return "$rc"
}

# restore in status (forgit's checkout_file): the selected tracked files as HEAD has them, their staged and
# unstaged changes undone, after a question naming them; untracked ones are left alone. Asking is the guard, as for
# clean: it needs no FZX_GIT_DESTRUCTIVE
git::restore_head() {
  local f orig i=0 tracked=() rels=()
  for f; do
    # a staged rename: HEAD has its original path only; restoring both names takes the new one away
    orig="${GIT_STASH_COMMITS[i]:-}"
    i=$((i + 1))
    if [[ -n "$orig" ]]; then
      tracked+=("$f" "$orig")
      rels+=("${f#"$GIT_TOP"/} (back to ${orig#"$GIT_TOP"/})")
      continue
    fi
    git::g cat-file -e "HEAD:${f#"$GIT_TOP"/}" 2> /dev/null && { tracked+=("$f"); rels+=("${f#"$GIT_TOP"/}"); }
  done
  if ((!${#tracked[@]})); then
    printf 'git: none of them is in HEAD: nothing to restore\n' >&2
    return 1
  fi
  git::confirm "restore as HEAD has them (their changes are lost):" "${rels[@]}" || return 0
  git::paths restore --source=HEAD --staged --worktree -- "${tracked[@]}"
}

# git::confirm <question> <items...>: drop is flagged "asks" (components.tsv), so its questions are its own
git::confirm() {
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require builtin
  fzx::confirm "$@"
}

# git::remote_of <ref> <remote var> <branch var>: a remote-tracking branch's short name split at the
# longest remote name it starts with (remote names may hold slashes); fails for anything else
git::remote_of() {
  local _ref="${1#remotes/}" _r _best=""
  git::g show-ref --verify --quiet "refs/remotes/$_ref" || return 1
  while IFS= read -r _r; do
    [[ "$_ref" == "$_r"/* && ${#_r} -gt ${#_best} ]] && _best="$_r"
  done < <(git::g remote)
  [[ -n "$_best" ]] || return 1
  printf -v "$2" '%s' "$_best"
  printf -v "$3" '%s' "${_ref#"$_best"/}"
}

# drop in branches: one question for the local branches (force-deleted), one for the remote-tracking ones
# (the delete pushed, one push per remote; git drops the tracking ref when it succeeds). A no to one kind
# still asks the other.
git::delete_branches() {
  local b r name rc=0 locals=() remotes=() shown=() names=()
  local -A by=()
  for b; do
    if git::g show-ref --verify --quiet "refs/heads/$b"; then
      locals+=("$b")
    elif git::remote_of "$b" r name; then
      [[ -n "${by[$r]:-}" ]] || remotes+=("$r")
      by[$r]+="${by[$r]:+ }$name"
      shown+=("$r/$name")
    else
      printf 'skipped, not a branch: %s\n' "$b" >&2
      rc=1
    fi
  done
  if ((${#locals[@]})) && git::confirm "delete the local branches:" "${locals[@]}"; then
    for b in "${locals[@]}"; do
      git::g branch -D -- "$b" || rc=$?
    done
  fi
  if ((${#remotes[@]})) && git::confirm "delete on the remote (git push --delete):" "${shown[@]}"; then
    for r in "${remotes[@]}"; do
      read -ra names <<< "${by[$r]}"
      git::g push "$r" --delete "${names[@]/#/refs/heads/}" || rc=$?
    done
  fi
  return "$rc"
}

# git::_stash_commits: GIT_IDS cut at GIT_STASH_SEP, what follows (the rows' commits) into GIT_STASH_COMMITS
git::_stash_commits() {
  local i
  GIT_STASH_COMMITS=()
  for ((i = 0; i < ${#GIT_IDS[@]}; i++)); do
    [[ "${GIT_IDS[i]}" == "$GIT_STASH_SEP" ]] || continue
    GIT_STASH_COMMITS=("${GIT_IDS[@]:i+1}")
    GIT_IDS=("${GIT_IDS[@]:0:i}")
    return 0
  done
}

# git::_renamed_from: the original paths of the renamed files among the status rows, into GIT_FROM
git::_renamed_from() {
  local p
  GIT_FROM=()
  for p in "${GIT_STASH_COMMITS[@]}"; do [[ -n "$p" ]] && GIT_FROM+=("$p"); done
  return 0
}

# git::stash_files <path...>: stash the files' changes. A staged rename goes out of the index first, its two halves
# named: git stash refuses a path that is in HEAD alone, and half of one stays behind
git::stash_files() {
  git::_renamed_from
  if ((${#GIT_FROM[@]})); then
    git::paths restore --staged -- "$@" "${GIT_FROM[@]}" || return
  fi
  git::paths stash push --include-untracked -- "$@" "${GIT_FROM[@]}" && return 0
  local rc=$?
  ((${#GIT_FROM[@]} == 0)) || git::paths add -A -- "$@" "${GIT_FROM[@]}"
  return "$rc"
}

# git::_stashes <stash@{n}...>: their names now, into GIT_STASHES: one made or dropped since the list was read
# shifts the others, so each is looked up by its row's commit (GIT_STASH_COMMITS, when given). Fails, naming
# it, when one is gone: nothing is done then
git::_stashes() {
  local i want now rc=0
  local -A at=()
  GIT_STASHES=()
  while read -r now want; do [[ -n "${at[$want]:-}" ]] || at[$want]="$now"; done < <(git::g stash list --format='%gd %H')
  for ((i = 1; i <= $#; i++)); do
    want="${GIT_STASH_COMMITS[i - 1]:-}"
    if [[ -z "$want" ]]; then
      GIT_STASHES+=("${!i}")
    elif [[ -n "${at[$want]:-}" ]]; then
      GIT_STASHES+=("${at[$want]}")
    else
      printf 'git: %s is no longer there\n' "${!i}" >&2
      rc=1
    fi
  done
  return "$rc"
}

# drop in stash: asks, naming each by its subject; highest index first, so the others keep their names until
# their turn
git::drop_stashes() {
  local s rc=0 shown=()
  git::_stashes "$@" || return
  for s in "${GIT_STASHES[@]}"; do shown+=("$(git::g log -1 --no-show-signature --format="$s %s" "$s" --)"); done
  git::confirm "drop the stashes:" "${shown[@]}" || return 0
  while IFS= read -r s; do
    git::g stash drop "$s" || rc=$?
  done < <(printf '%s\n' "${GIT_STASHES[@]}" | sort -t'{' -k2 -rn)
  return "$rc"
}

# git::stash_one <pop|apply> <stash@{n}>
git::stash_one() { git::_stashes "$2" && git::g stash "$1" "${GIT_STASHES[0]}"; }

# git::rewritable <commit>: the commit is in HEAD's history and no merge follows it (rebase would
# flatten the merge)
git::rewritable() {
  if ! git::g merge-base --is-ancestor "$1" HEAD 2> /dev/null; then
    printf 'git: %s is not in the current branch'"'"'s history\n' "$1" >&2
    return 1
  fi
  if [[ -n "$(git::g rev-list --merges "$1..HEAD")" ]]; then
    printf 'git: merges follow %s; rewrite them by hand (git rebase --rebase-merges)\n' "$1" >&2
    return 1
  fi
}

# git::rebase_from <commit> <args...>: rebase -i from the commit's parent (--root for the first commit),
# stashing local changes around it
git::rebase_from() {
  local c="$1"
  shift
  if git::g rev-parse --quiet --verify "$c^" > /dev/null; then
    git::g -c core.abbrev=40 -c rebase.abbreviateCommands=false rebase -i --autostash "$@" "$c^"
  else
    git::g -c core.abbrev=40 -c rebase.abbreviateCommands=false rebase -i --autostash "$@" --root
  fi
}

# git::rewrite <fixup|squash|reword|rebase> <commit>
git::rewrite() {
  local verb="$1" c
  c="$(git::g rev-parse --verify --quiet "$2^{commit}")" || {
    printf 'git: not a commit: %s\n' "$2" >&2
    return 1
  }
  git::rewritable "$c" || return
  case "$verb" in
    fixup)
      if git::g diff --cached --quiet; then
        printf 'git: nothing staged to fold into %s\n' "${c:0:8}" >&2
        return 1
      fi
      git::g commit --quiet --fixup="$c" || return
      GIT_SEQUENCE_EDITOR=: git::rebase_from "$c" --autosquash
      ;;
    reword) GIT_SEQUENCE_EDITOR="sed -i 's/^pick $c /reword $c /'" git::rebase_from "$c" ;;
    squash)
      if ! git::g rev-parse --quiet --verify "$c^" > /dev/null; then
        printf 'git: %s is the first commit: nothing to squash it into\n' "${c:0:8}" >&2
        return 1
      fi
      GIT_SEQUENCE_EDITOR="sed -i 's/^pick $c /squash $c /'" git::rebase_from "$(git::g rev-parse "$c^")"
      ;;
    rebase) git::g rebase -i --autostash "$c" ;;
  esac
}

# amend rewrites the last commit: refused when a remote branch holds it, unless FZX_GIT_DESTRUCTIVE=1
git::amend() {
  if [[ "${FZX_GIT_DESTRUCTIVE:-0}" != 1 && -n "$(git::g branch -r --contains HEAD 2> /dev/null)" ]]; then
    printf 'git: HEAD is on a remote branch; amending would rewrite published history (FZX_GIT_DESTRUCTIVE=1 allows it)\n' >&2
    return 1
  fi
  git::g commit --amend
}

# git::go_on <continue|skip|abort>: the operation in progress (git::operation) goes on, leaves this commit out or is undone
git::go_on() {
  local op
  git::operation op || { printf 'git: no merge, rebase, cherry-pick or revert in progress\n' >&2; return 1; }
  case "$1:$op" in
    skip:merge) printf 'git: a merge has no commit to skip: continue or abort it\n' >&2; return 1 ;;
    # a no is not a failure
    abort:*) git::confirm "abort the $op, undoing what it did and the conflicts solved so far?" || return 0 ;;
  esac
  git::g "$op" "--$1"
}

# git::side <ours|theirs> <files...>: that side's whole file in place of the conflict, staged; deleted where that side
# deleted it
git::side() {
  local side="$1" stage=2 f stages rc=0
  [[ "$side" == theirs ]] && stage=3
  shift
  for f; do
    stages="$(git::paths ls-files --unmerged -- "$f" | awk '{ print $3 }')"
    if [[ -z "$stages" ]]; then
      printf 'skipped, not in conflict: %s\n' "${f#"$GIT_TOP"/}" >&2
      rc=1
    elif [[ $'\n'"$stages"$'\n' == *$'\n'"$stage"$'\n'* ]]; then
      git::paths checkout "--$side" -- "$f" && git::paths add -- "$f" || rc=$?
    else
      git::paths rm --quiet -- "$f" || rc=$?
    fi
  done
  return "$rc"
}

# git::mainline <pick|revert> <commits...>: GIT_MAINLINE, the -m 1 that picking or reverting merges takes, once agreed
# to; empty for plain commits. Fails for a no (1) and for merges among plain commits (2), which git takes in no one call
git::mainline() {
  local verb="$1" n
  shift
  GIT_MAINLINE=()
  n="$(git::g rev-list --no-walk --merges "$@" | wc -l)"
  ((n)) || return 0
  if ((n < $#)); then
    printf 'git: merges and plain commits cannot be taken together: %s the merges on their own\n' "$verb" >&2
    return 2
  fi
  git::confirm "$verb a merge as its changes against its first parent (-m 1):" "$@" || return 1
  GIT_MAINLINE=(-m 1)
}

# git::action <name> [module args...] -- <ids...>: the verbs of components.tsv. commit, amend and fetch
# need no selection; the others act on it, in the modes their description names, and do nothing elsewhere.
git::action() {
  local action="${1:-}" refs=() rc
  shift
  git::split "$@" || return
  git::_stash_commits
  set -- "${GIT_IDS[@]}"
  case "$action" in
    commit) git::g commit; fzx::pause $?; return ;;
    amend) git::amend; fzx::pause $?; return ;;
    fetch)
      if [[ "${FZX_MODE:-}" == remotes ]] && (($#)); then git::g fetch --multiple --prune "$@"; else git::g fetch --all --prune; fi
      fzx::pause $?
      return
      ;;
    continue | skip | abort) git::go_on "$action"; fzx::pause $?; return ;;
    stage | unstage | patch | edit | switch | pick | revert | branch | stash | ignore | reset | template | restore | ours | theirs) ;;
    drop)
      # clean has its own question and needs no flag: it removes only what the list shows, chosen
      [[ "${FZX_MODE:-status}" == clean ]] || git::destructive "$action" || { fzx::pause 1; return; }
      ;;
    fixup | squash | reword | rebase) git::destructive "$action" || { fzx::pause 1; return; } ;;
    *)
      printf 'git: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
  (($#)) || return 0
  case "$action:${FZX_MODE:-status}" in
    stage:status) git::paths add -- "$@" ;;
    unstage:status)
      git::_renamed_from
      if git::g rev-parse --verify --quiet HEAD > /dev/null; then
        git::paths restore --staged -- "$@" "${GIT_FROM[@]}"
      else
        # no commit yet: nothing to restore from
        git::paths rm --cached -r --quiet -- "$@"
      fi
      ;;
    ours:status | theirs:status) git::side "$action" "$@" ;;
    patch:status) git::paths add -p -- "$@" ;;
    edit:status | edit:commit | edit:diff | edit:blame | edit:grep)
      local editor=()
      declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
      fzx::require go
      fzx::go_editor editor
      # grep: a match's file once, the first at its line
      if [[ "${FZX_MODE:-}" == grep ]]; then
        local f files=()
        for f; do [[ $'\n'"$(printf '%s\n' "${files[@]}")"$'\n' == *$'\n'"$f"$'\n'* ]] || files+=("$f"); done
        set -- "${files[@]}"
        [[ "${GIT_STASH_COMMITS[0]:-}" =~ ^[0-9]+$ ]] && editor+=("+${GIT_STASH_COMMITS[0]}")
      fi
      "${editor[@]}" -- "$@"
      ;;
    reset:log | reset:reflog) git::reset_to "$@" ;;
    drop:clean) git::clean "$@" ;;
    switch:branches)
      if git::g show-ref --verify --quiet "refs/heads/$1"; then
        git::g switch -- "$1"
      else
        git::g switch --track -- "$1"
      fi
      ;;
    switch:log | switch:reflog | switch:tags) git::g switch --detach "$1" ;;
    switch:commit) git::restore_at "$@" ;;
    pick:log | pick:reflog)
      mapfile -t refs < <(git::ordered oldest "$@")
      git::mainline pick "${refs[@]}" || { rc=$?; ((rc == 2)) || return 0; fzx::pause 1; return; }
      git::g cherry-pick "${GIT_MAINLINE[@]}" "${refs[@]}"
      ;;
    pick:stash) git::stash_one apply "$1" ;;
    revert:log | revert:reflog)
      mapfile -t refs < <(git::ordered newest "$@")
      git::mainline revert "${refs[@]}" || { rc=$?; ((rc == 2)) || return 0; fzx::pause 1; return; }
      git::g revert --no-edit "${GIT_MAINLINE[@]}" "${refs[@]}"
      ;;
    branch:branches | branch:tags | branch:log | branch:reflog) git::new_branch "$1" ;;
    stash:status) git::stash_files "$@" ;;
    stash:stash) git::stash_one pop "$1" ;;
    ignore:status) git::ignore "$@" ;;
    template:templates)
      # the transform after it goes back only once they are in
      git::add_templates "$@" && { [[ -z "${FZX_SESSION_DIR:-}" ]] || fzx::state_set git_templates_done 1; }
      ;;
    # a no is not a failure
    restore:status) git::restore_head "$@" ;;
    drop:status) ! git::confirm "discard the unstaged changes, delete the untracked files:" "$@" || git::discard "$@" ;;
    drop:branches) git::delete_branches "$@" ;;
    drop:stash) git::drop_stashes "$@" ;;
    fixup:log | squash:log | reword:log | rebase:log) git::rewrite "$action" "$1" ;;
    *) return 0 ;;
  esac
  fzx::pause $?
}

# git::transform <into|view|templates|template-done|new-branch|missing> [module args...] -- <id>
#   into: ctrl-o. Branches and tags open their log, log, reflog and stash entries the files the commit
#         changed, a work tree its status, a remote its branches; each as a child session
#   view: alt-v. Status and commit previews switch between the diff and the blame
#   new-branch: alt-N in branches. A branch named by the query (FZF_QUERY), at HEAD, switched to
#   missing: alt-H in branches. The log of HEAD..BRANCH, the commits to pick from it
git::transform() {
  local name="${1:-}" view=""
  shift
  case "$name" in
    into)
      git::split "$@" || return
      local id="${GIT_IDS[0]:-}"
      [[ -n "$id" ]] || return 0
      fzx::require nav
      case "${FZX_MODE:-}" in
        branches | tags)
          git::ref_of "$id" id
          fzx::nav goto git:log --rev "$id" "${GIT_WHERE[@]}"
          ;;
        log | reflog | stash) fzx::nav goto git:commit --rev "$id" "${GIT_WHERE[@]}" ;;
        worktrees) fzx::nav goto git:status "$id" ;;
        remotes) fzx::nav goto git:branches --remote "$id" "${GIT_WHERE[@]}" ;;
        *) return 0 ;;
      esac
      ;;
    templates)
      [[ "${FZX_MODE:-status}" == status || "${FZX_MODE:-}" == clean ]] || { printf 'ignore'; return 0; }
      git::split "$@" || return
      command -v gh > /dev/null || { printf 'bell'; return 0; }
      fzx::require nav
      fzx::nav goto git:templates "${GIT_WHERE[@]}"
      ;;
    template-done)
      # back to the screen they were asked for on, read again
      local added="" parent=""
      fzx::state_get git_templates_done added 2> /dev/null || added=""
      [[ "$added" == 1 ]] || { printf 'ignore'; return 0; }
      rm -f -- "$FZX_SESSION_DIR/state/git_templates_done"
      # this screen too, when it is opened again: the marks
      fzx::state_set fresh 1
      fzx::meta_get parent parent 2> /dev/null && [[ -d "$FZX_SESSIONS_DIR/$parent/meta" ]] &&
        fzx::_kv_set "$FZX_SESSIONS_DIR/$parent/state/fresh" 1
      fzx::require nav
      fzx::nav escape
      ;;
    new-branch)
      # FZF_QUERY: fzf exports the query to the commands it runs
      [[ "${FZX_MODE:-}" == branches ]] || return 0
      git::split "$@" || return
      local q="${FZF_QUERY:-}" act note reload
      q="${q#"${q%%[![:space:]]*}"}" q="${q%"${q##*[![:space:]]}"}"
      fzx::require opts callback
      if [[ -z "$q" ]]; then
        fzx::note_fail "type the new branch's name first" note
        printf '%s' "$note"
        return 0
      fi
      if ! git::g check-ref-format --branch "$q" > /dev/null 2>&1; then
        fzx::note_fail "not a branch name: $q" note
        printf '%s' "$note"
        return 0
      fi
      if act="$(git::g switch -c "$q" 2>&1)"; then
        fzx::note_ok "switched to a new branch: $q" note
        fzx::reload_action "$(fzx::cb source)" reload moved
        printf 'clear-query+%s+%s' "$reload" "$note"
      else
        fzx::note_fail "${act##*$'\n'}" note
        printf '%s' "$note"
      fi
      ;;
    missing)
      [[ "${FZX_MODE:-}" == branches ]] || return 0
      git::split "$@" || return
      local id="${GIT_IDS[0]:-}"
      [[ -n "$id" ]] || return 0
      fzx::require nav
      git::ref_of "$id" id
      fzx::nav goto git:log --rev "HEAD..$id" "${GIT_WHERE[@]}"
      ;;
    view)
      [[ "${FZX_MODE:-}" == status || "${FZX_MODE:-}" == commit || "${FZX_MODE:-}" == diff ]] || return 0
      fzx::state_get git_view view 2> /dev/null || view=""
      if [[ "$view" == blame ]]; then view="diff"; else view="blame"; fi
      fzx::state_set git_view "$view"
      printf 'change-preview-label( %s )+refresh-preview' "$view"
      ;;
    *)
      printf 'git: unknown transform: %s\n' "$name" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" git
  git::action "$@"
}

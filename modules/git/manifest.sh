#!/usr/bin/env bash
# git menu entries, shown only inside a work tree (in a bare repository those that need none); summaries describe the repository here

git::manifest() {
  fzx::entry git "Changed files: stage, unstage, edit"
  fzx::entry git:log "Commits on the current branch"
  fzx::entry git:log "Commits on all branches" --all
  fzx::entry git:branches "Local and remote branches, newest first"
  fzx::entry git:tags "Tags, newest first"
  fzx::entry git:stash "Stashes"
  fzx::entry git:reflog "Where HEAD has been"
  fzx::entry git:worktrees "Linked work trees"
  fzx::entry git:remotes "Remotes: address, last fetch, ahead and behind"
  fzx::entry git:diff "Changed files, diffed"
  fzx::entry git:blame "Tracked files, blamed in the preview"
  fzx::entry git:grep "Search tracked files as you type"
  fzx::entry git:clean "What git clean would remove"
  fzx::entry git "Dotfiles: changed files (dotbare)" --dotfiles
}

# git::dotbare_env: GIT_DIR and GIT_WORK_TREE for the dotbare repository, local to the caller (local -x)
# when it declares them; for the summaries, whose plain git calls then see that repository
git::dotbare_env() {
  GIT_DIR="${FZX_GIT_DOTBARE_DIR-${DOTBARE_DIR:-$HOME/.cfg}}" GIT_WORK_TREE="${FZX_GIT_DOTBARE_TREE-${DOTBARE_TREE:-$HOME}}"
}

git::applicable() {
  if [[ " ${*:2} " == *" --dotfiles "* ]]; then
    local -x GIT_DIR GIT_WORK_TREE
    git::dotbare_env
    [[ -d "$GIT_DIR" ]] && command git rev-parse --is-inside-work-tree > /dev/null 2>&1
    return
  fi
  # the work tree is checked once per menu listing, not once per entry
  if [[ -z "${_GIT_WORK_TREE:-}" ]]; then
    # inside .git itself it says false, as in a bare repository
    _GIT_WORK_TREE="$(command git rev-parse --is-inside-work-tree --is-bare-repository 2> /dev/null | tr '\n' ' ')"
    _GIT_WORK_TREE="${_GIT_WORK_TREE:-none}"
  fi
  case "$_GIT_WORK_TREE" in
    "true "*) ;;
    "false true ") [[ "$1" =~ ^git:(log|branches|tags|reflog|worktrees|remotes)$ ]] || return 1 ;;
    *) return 1 ;;
  esac
  case "$1" in
    git:stash) command git rev-parse --quiet --verify refs/stash > /dev/null ;;
    git:tags) [[ -n "$(command git for-each-ref --count=1 refs/tags --format=x)" ]] ;;
    git:remotes) [[ -n "$(command git remote)" ]] ;;
    git:worktrees) (($(command git worktree list | wc -l) > 1)) ;;
    *) return 0 ;;
  esac
}

# git::summary_key: what the summaries depend on besides the directory: HEAD's commit, and when the index,
# HEAD, refs, fetches and stashes last changed (a commit, stage, switch, fetch or stash shows at once; edits
# to files not yet staged wait for FZX_SUMMARY_TTL)
git::summary_key() {
  local dir
  dir="$(command git rev-parse --absolute-git-dir 2> /dev/null)" || return 0
  command git rev-parse -q --verify HEAD 2> /dev/null
  stat -c %Y -- "$dir/index" "$dir/HEAD" "$dir/FETCH_HEAD" "$dir/packed-refs" "$dir/refs/heads" \
    "$dir/refs/tags" "$dir/refs/stash" "$dir/logs/HEAD" 2> /dev/null | tr '\n' ' '
}

git::summary() {
  local target="$1" n counts ahead behind upstream untracked=()
  shift
  if [[ " $* " == *" --dotfiles "* ]]; then
    # its git calls below see the dotbare repository; the status counts tracked files only
    local -x GIT_DIR GIT_WORK_TREE
    git::dotbare_env
    untracked=(--untracked-files=no)
  fi
  case "$target" in
    git)
      command git --no-optional-locks status --porcelain=v1 "${untracked[@]}" | awk '
        /^\?\?/ { u++; next } { if (substr($0, 1, 1) != " ") s++; if (substr($0, 2, 1) != " ") m++ }
        END { printf "%d staged, %d modified, %d untracked\n", s, m, u }'
      ;;
    git:grep | git:blame) printf '%s\n' "$(fzx::plural "$(command git ls-files | wc -l)" 'tracked file')" ;;
    git:diff) printf '%s changed\n' "$(fzx::plural "$(command git diff --name-only | wc -l)" file)" ;;
    git:clean) printf '%s to remove\n' "$(command git clean -n -d | wc -l)" ;;
    git:log)
      if [[ "${1:-}" == --all ]]; then
        n="$(command git rev-list --all --count)"
        printf '%s on all refs\n' "$(fzx::plural "$n" commit)"
        return
      fi
      n="$(command git rev-list --count HEAD)" || return 1
      if upstream="$(command git rev-parse --abbrev-ref '@{upstream}' 2> /dev/null)" &&
        counts="$(command git rev-list --left-right --count 'HEAD...@{upstream}' 2> /dev/null)"; then
        read -r ahead behind <<< "$counts"
        printf '%s, %s ahead / %s behind %s\n' "$(fzx::plural "$n" commit)" "$ahead" "$behind" "$upstream"
      else
        printf '%s, no upstream\n' "$(fzx::plural "$n" commit)"
      fi
      ;;
    git:branches)
      printf '%s local, %s remote, on %s\n' \
        "$(command git for-each-ref refs/heads --format=x | wc -l)" \
        "$(command git for-each-ref refs/remotes --format='%(refname)' | grep -vc '/HEAD$')" \
        "$(command git symbolic-ref --quiet --short HEAD || echo detached)"
      ;;
    git:stash) printf '%s\n' "$(fzx::plural "$(command git stash list | wc -l)" stash stashes)" ;;
    git:tags)
      printf '%s, latest %s\n' "$(fzx::plural "$(command git for-each-ref refs/tags --format=x | wc -l)" tag)" \
        "$(command git for-each-ref --sort=-creatordate --count=1 refs/tags --format='%(refname:short)')"
      ;;
    git:reflog) printf '%s\n' "$(fzx::plural "$(command git reflog | wc -l)" entry entries)" ;;
    git:remotes) printf '%s\n' "$(fzx::plural "$(command git remote | wc -l)" remote)" ;;
    git:worktrees) printf '%s\n' "$(fzx::plural "$(command git worktree list | wc -l)" 'work tree')" ;;
    *) return 0 ;;
  esac
}

# git::detect: piped input in a git repository, by its lines:
#   git log: most of the first lines hold a commit (an abbreviated or whole hash first, after a --graph's lines and
#     marks), or the first is the long form's `commit HASH`; the first hash one of this repository's
#   git status --short (or --porcelain): XY and a path, most of the paths here
#   git branch (-a, -v): a mark column and a branch or remote branch of this repository, most of them
git::detect() {
  local l n=0 hit=0 first="" long=0 st=0 br=0 brn=0 name lines=() top
  git rev-parse --git-dir > /dev/null 2>&1 || return 1
  while IFS= read -r l; do
    while [[ "$l" =~ $'\e'\[[0-9\;:]*m ]]; do l="${l/"${BASH_REMATCH[0]}"/}"; done
    [[ -n "$l" ]] || continue
    n=$((n + 1))
    lines+=("$l")
    if [[ "$l" =~ ^[*|/\\\ _]*(commit\ )?([0-9a-f]{7,40})([[:space:]]|$) ]]; then
      hit=$((hit + 1))
      [[ -n "$first" ]] || first="${BASH_REMATCH[2]}"
      ((n == 1)) && [[ -n "${BASH_REMATCH[1]}" ]] && long=1
    fi
  done
  ((n)) || return 1
  if ((long || hit * 4 >= n * 3)) && git rev-parse --verify -q "$first^{commit}" > /dev/null; then
    printf 'log'
    return 0
  fi
  top="$(git rev-parse --show-toplevel 2> /dev/null)"
  for l in "${lines[@]}"; do
    # status: two status letters, a space, a path (a rename's new one) here or under the top
    if [[ "$l" =~ ^[\ MADRCUT?!][\ MADRCUT?!]\ (.+)$ ]]; then
      name="${BASH_REMATCH[1]}"
      name="${name##* -> }"
      name="${name#\"}" name="${name%\"}"
      [[ -e "$name" || -e "$top/$name" || -e "$(dirname -- "$name")" ]] && st=$((st + 1))
    fi
    # branches: "* main", "  feature  1a2b3c4 subject", "  remotes/origin/main", "+ in-a-worktree"
    [[ "$l" == "## "* ]] && continue
    if [[ "$l" =~ ^[*+\ ]\ ([^[:space:]]+) ]]; then
      brn=$((brn + 1))
      name="${BASH_REMATCH[1]}"
      if [[ "$name" == "(HEAD" ]] || git rev-parse --verify -q "refs/heads/$name" > /dev/null ||
        git rev-parse --verify -q "refs/${name}" > /dev/null || git rev-parse --verify -q "refs/remotes/$name" > /dev/null; then
        br=$((br + 1))
      fi
    fi
  done
  if ((st * 4 >= n * 3)); then
    printf 'status'
  elif ((brn && br * 4 >= n * 3)); then
    printf 'branches'
  else
    return 1
  fi
}

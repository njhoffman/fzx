#!/usr/bin/env bash
# git: status, log, branches, tags, stash, reflog and work trees.
# Status, log, branches, tags, stash, reflog, work trees and remotes of a repository.
# `fzx -m git[:log|:branches|:tags|:stash|:reflog|:worktrees] [--all] [--rev REV] [--dotfiles | DIR]`; `git:commit
# --rev REV` (ctrl-o on a commit) lists the files it changed. Enter prints paths, hashes or names.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

# "repo  branch  ↑ahead ↓behind upstream" for the header
git::header() {
  local branch upstream counts ahead behind header text="" bad=$'\e['"${FZX_COLORS[bad]:-38;5;203}m" r=$'\e[0m'
  [[ -z "${NO_COLOR:-}" ]] || bad="" r=""
  branch="$(git::g symbolic-ref --quiet --short HEAD 2> /dev/null || git::g rev-parse --short HEAD)"
  header="${GIT_TOP##*/}  $branch"
  ((GIT_DOTFILES)) && header="dotfiles  $branch"
  if upstream="$(git::g rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2> /dev/null)" &&
    counts="$(git::g rev-list --left-right --count 'HEAD...@{upstream}' 2> /dev/null)"; then
    read -r ahead behind <<< "$counts"
    header+="  ↑$ahead ↓$behind $upstream"
  fi
  # first: what is going on, and that fzx can go on with it
  git::operation _ text && header="$bad$text in progress$r  $header"
  if [[ "${FZX_MODE:-}" == commit ]]; then
    header+="  $(git::g log -1 --no-show-signature --format='%h %s' "$GIT_REV" -- 2> /dev/null)"
  elif [[ "${FZX_MODE:-}" == diff && -z "$GIT_REV" ]]; then
    header+="  diff: unstaged changes"
  elif [[ "${FZX_MODE:-}" == templates ]]; then
    header+="  add templates to .gitignore"
  elif [[ -n "$GIT_REV" ]]; then
    header+="  ${FZX_MODE:-log} of $GIT_REV"
  fi
  ((GIT_ALL)) && header+="  all refs"
  [[ -n "$GIT_REMOTE" && "${FZX_MODE:-}" == branches ]] && header+="  of $GIT_REMOTE"
  printf '%s' "$header"
}

# shellcheck disable=SC2034  # FZX_ACTION_ARGS*: read by lib/actions.sh
git::opts() {
  git::args "${FZX_ARGS[@]}" || return
  # module args travel with every callback, before "--" and the selected ids
  local a=""
  ((${#FZX_ARGS[@]})) && printf -v a '%q ' "${FZX_ARGS[@]}"
  a+="--"
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=2
    --accept-nth=1
    --tiebreak=index
    "--header=$(git::header)"
    --preview "$(fzx::cb preview "$a" '{s1}' '{3}')"
    "--preview-window=right,60%,nohidden"
  )
  # the file's history under its diff (fzx's preview2 key; the modes that list no files say so)
  fzx::in_session && FZX_OPTS+=(--preview2 "$(fzx::cb preview2 "$a" '{s1}' '{3}')" "--preview2-label= history ")
  # the actions (components.tsv) get the module args too
  FZX_ACTION_ARGS="$a {+s1}"
  # these act on stashes too: the commits as well (git::_stash_commits); in status the field is a renamed file's
  # original path
  local name
  for name in drop stash pick unstage restore; do FZX_ACTION_ARGS_FOR["$name"]="$a {+s1} $GIT_STASH_SEP {+s3}"; done
  # grep follows the query, as files:grep does: path, line, display
  if [[ "$FZX_MODE" == grep ]]; then
    FZX_ACTION_ARGS_FOR['edit']="$a {+s1} $GIT_STASH_SEP {+s2}"
    FZX_OPTS+=(
      --with-nth=3
      --accept-nth='{1}:{2}'
      --disabled
      --bind "change:reload:sleep 0.1; $(fzx::cb search)"
      --preview "$(fzx::cb preview "$a" '{s1}' '{2}')"
    )
  fi
  if fzx::in_session; then
    fzx::bind "${FZX_KEYS[git.into]}" "transform:$(fzx::cb transform into "$a" '{1}')" \
      "branches, tags: the log; log, reflog, stash: the commit's files; worktrees: status; remotes: its branches"
    fzx::bind "${FZX_KEYS[git.view]}" "transform:$(fzx::cb transform view)" "status, commit, diff: preview the diff or the blame"
    if [[ "$FZX_MODE" == branches ]]; then
      # no item placeholder: fzf runs it when nothing matches, the case it is for
      fzx::bind "${FZX_KEYS[git.new_branch]}" "transform:$(fzx::cb transform new-branch "$a")" \
        "branches: a new branch named by the query, at HEAD, switched to"
      fzx::bind "${FZX_KEYS[git.missing]}" "transform:$(fzx::cb transform missing "$a" '{1}')" \
        "branches: the commits the branch has that HEAD lacks, to pick from"
    fi
    # (a picker's enter prints the names)
    [[ "$FZX_MODE" == remotes && "${FZX_PRINT:-0}" != 1 ]] &&
      fzx::bind enter "transform:$(fzx::cb transform into "$a" '{1}')" "the remote's branches"
    if [[ "$FZX_MODE" == templates ]]; then
      fzx::bind enter "execute($(fzx::cb action template "$a" '{+s1}'))+transform($(fzx::cb transform template-done "$a"))" \
        "add the selected templates to .gitignore"
    else
      fzx::bind "${FZX_KEYS[git.templates]}" "transform:$(fzx::cb transform templates "$a")" "status, clean: add templates to .gitignore"
    fi
  fi
}

fzx::module_main "$@"

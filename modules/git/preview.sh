#!/usr/bin/env bash
# git preview, by mode: a file's diff against HEAD (untracked files in full), a commit, a branch's
# recent history, a tag, a stash, a work tree's status, or a file's change in a commit. In status and
# commit alt-v switches the file previews to blame (state/git_view, or FZX_GIT_VIEW standalone).

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# diffs go through FZX_GIT_DIFF_FILTER: "auto" (also when unset) is delta when installed, "" none
git::diff_filter() {
  local filter="${FZX_GIT_DIFF_FILTER-auto}"
  if [[ "$filter" == auto ]]; then
    if command -v delta > /dev/null; then
      command delta --paging=never --width="${FZF_PREVIEW_COLUMNS:-80}"
    else
      command cat
    fi
  elif [[ -n "$filter" ]]; then
    eval "$filter"
  else
    command cat
  fi
}

# git::view <var>: diff or blame
git::view() {
  local _v="${FZX_GIT_VIEW:-}"
  if [[ -z "$_v" && -n "${FZX_SESSION_DIR:-}" ]] && declare -F fzx::state_get > /dev/null; then
    fzx::state_get git_view _v 2> /dev/null || _v=""
  fi
  [[ "$_v" == blame ]] || _v="diff"
  printf -v "$1" '%s' "$_v"
}

# git::blame [rev] -- <path>: lines colored by age, newest brightest
git::blame() {
  git::g -c color.ui=always -c color.blame.highlightRecent='244,1 year ago,250,1 month ago,255' \
    blame --date=short --color-by-age "$@"
}

# git::preview_status <path> <view> [orig]: a staged rename or copy (orig: the path it came from) diffs against
# that path, as a rename, not as a whole new file
git::preview_status() {
  local id="$1" view="$2" orig="${3:-}"
  if git::paths ls-files --error-unmatch -- "$id" > /dev/null 2>&1; then
    if [[ "$view" == blame ]]; then
      git::blame -- "$id"
    else
      { git::paths diff --color=always -M --cached -- ${orig:+"$orig"} "$id"; git::paths diff --color=always -- "$id"; } |
        git::diff_filter
    fi
  elif [[ -f "$id" ]]; then
    printf '\e[31muntracked\e[0m\n\n'
    git::_preview_lib
    fzx::preview_body "$id"
  elif [[ -d "$id" ]]; then
    # a repository inside this one: git lists it whole
    if [[ -e "${id%/}/.git" ]]; then
      printf '\e[31muntracked\e[0m  a repository of its own\n\n'
    else
      printf '\e[31muntracked\e[0m\n\n'
    fi
    git::_preview_lib
    fzx::preview_body "$id"
  else
    printf 'deleted: %s\n' "$id"
  fi
}

# a file of the --rev commit (orig: the name before a rename)
git::preview_commit() {
  local id="$1" orig="$2" view="$3" base rel="${1#"$GIT_TOP"/}"
  # a stash's untracked file is in its third parent only
  if git::stash_untracked "$GIT_REV" && git::g cat-file -e "$GIT_REV^3:$rel" 2> /dev/null; then
    git::paths show --color=always --format= "$GIT_REV^3" -- "$rel" | git::diff_filter
    return
  fi
  git::commit_base base
  if [[ "$view" == blame ]]; then
    if git::g cat-file -e "$GIT_REV:$rel" 2> /dev/null; then
      git::blame "$GIT_REV" -- "$rel"
    else
      printf 'deleted in %s: %s\n' "$GIT_REV" "$rel"
    fi
  elif [[ -n "$base" ]]; then
    git::paths diff --color=always -M "$base" "$GIT_REV" -- ${orig:+"$orig"} "$rel" | git::diff_filter
  else
    git::paths show --color=always --format= "$GIT_REV" -- "$rel" | git::diff_filter
  fi
}

# git::preview_diff <absolute path> <original path> <view>: the file's change in the diff mode's comparison
# (git::diff_range), or its blame: at the range's second revision, else the work tree's file
git::preview_diff() {
  local id="$1" orig="$2" view="$3" rel="${1#"$GIT_TOP"/}" range at=""
  git::diff_range range
  if [[ "$view" == blame ]]; then
    [[ "$GIT_REV" == *..* ]] && at="${GIT_REV##*..}"
    if [[ -n "$at" ]]; then
      if git::g cat-file -e "$at:$rel" 2> /dev/null; then git::blame "$at" -- "$rel"; else printf 'deleted in %s: %s\n' "$at" "$rel"; fi
    elif [[ -f "$id" ]]; then
      git::blame -- "$rel"
    else
      printf 'deleted: %s\n' "$rel"
    fi
    return 0
  fi
  git::paths diff --color=always -M "${range[@]}" -- ${orig:+"$orig"} "$rel" | git::diff_filter
}

# git::preview [module args...] -- <id> [extra]
# git::_preview_lib: lib/preview.sh, for a preview run on its own too
git::_preview_lib() {
  declare -F fzx::preview_body > /dev/null && return 0
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require preview
}

# git::preview_grep <absolute path> <line>: the file around the match, as it is at --rev when given
git::preview_grep() {
  local id="$1" line="$2" rel="${1#"$GIT_TOP"/}" tmp rc=0
  [[ -n "$id" ]] || return 0
  git::_preview_lib
  if [[ -z "$GIT_REV" ]]; then
    fzx::preview_body "$id" "$line"
    return
  fi
  fzx::mktemp tmp -d || return
  git::g show "$GIT_REV:$rel" > "$tmp/${rel##*/}" 2> /dev/null || rc=$?
  if ((rc)); then
    printf 'not in %s: %s\n' "$GIT_REV" "$rel"
  else
    fzx::preview_body "$tmp/${rel##*/}" "$line"
  fi
  rm -rf -- "$tmp"
}

# git::preview_clean <absolute path>: what would go: a file's contents, a directory's files (one walk, stopped
# past 10000 files: node_modules runs to hundreds of thousands, and this runs on every move)
git::preview_clean() {
  local id="$1" files n
  [[ -n "$id" ]] || return 0
  git::clean_path "$id" id
  if [[ -d "$id" ]]; then
    files="$(cd -- "$id" && command find . -type f -printf '%P\n' 2> /dev/null | head -n 10001)"
    n=0
    [[ -n "$files" ]] && n="$(wc -l <<< "$files")"
    ((n > 10000)) && n="10000+"
    printf '\e[31mremoved whole:\e[0m %s files\n\n' "$n"
    [[ -n "$files" ]] && sort <<< "$files" | head -n "${FZF_PREVIEW_LINES:-40}"
  elif [[ -f "$id" ]]; then
    git::_preview_lib
    fzx::preview_body "$id"
  else
    printf 'gone: %s\n' "$id"
  fi
}

# git::preview_template <name>
git::preview_template() {
  local file
  [[ -n "$1" ]] || return 0
  if git::template "$1" file; then
    git::_preview_lib
    fzx::require render
    fzx::render_text --language gitignore --style plain -- "$file"
  else
    printf 'cannot read the template: %s\n' "$1"
  fi
}

# git::preview2 [module args...] -- <id> [original path]: under the preview, the commits that changed the file (across renames), newest
# first; in commit, and in grep and blame at a --rev, those up to that revision
git::preview2() {
  git::split "$@" || return
  local id="${GIT_IDS[0]:-}" rel dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" rst=$'\e[0m' out at=()
  case "${FZX_MODE:-status}" in
    status | diff | commit | blame | grep) ;;
    *)
      printf '%shistory: for files (status, diff, commit, blame, grep)%s\n' "$dim" "$rst"
      return 0
      ;;
  esac
  [[ -n "$id" ]] || return 0
  rel="${id#"$GIT_TOP"/}"
  # (a range's second revision, or the work tree's history)
  if [[ "$GIT_REV" == *..* ]]; then
    [[ -n "${GIT_REV##*..}" ]] && at=("${GIT_REV##*..}")
  elif [[ -n "$GIT_REV" && "${FZX_MODE:-}" != diff ]]; then
    at=("$GIT_REV")
  fi
  # a staged rename has no commits yet under its new name
  [[ "${FZX_MODE:-status}" == status && -n "${GIT_IDS[1]:-}" ]] && rel="${GIT_IDS[1]#"$GIT_TOP"/}"
  git::file_log out "$rel" "${at[@]}"
  if [[ -n "$out" ]]; then printf '%s\n' "$out"; else printf '%sno commits yet%s\n' "$dim" "$rst"; fi
}

# git::file_log <var> <path in the work tree> [rev]: its commits, FZX_GIT_HISTORY_MAX (50) at most. --follow takes one
# file, so a directory (or a file it finds nothing for) goes without
git::file_log() {
  local _var="$1" _rel="$2" _commits="" _flags=(--follow)
  shift 2
  [[ -d "$GIT_TOP/$_rel" ]] && _flags=()
  _commits="$(git::paths log "${_flags[@]}" --color=always --no-show-signature --date=short --max-count="${FZX_GIT_HISTORY_MAX:-50}" \
    --format='%C(yellow)%h%C(reset) %C(green)%ad%C(reset) %s %C(blue)%an%C(reset)' "$@" -- "$_rel" 2> /dev/null)"
  printf -v "$_var" '%s' "$_commits"
}

# git::preview_remote <name>: its addresses, without a password, and its branches, the last commit first
git::preview_remote() {
  local url push
  [[ -n "$1" ]] || return 0
  fzx::require remote
  url="$(git::g remote get-url -- "$1")" || return
  push="$(git::g remote get-url --push -- "$1")"
  fzx::remote_shown "$url" url
  fzx::remote_shown "$push" push
  printf '%s\n' "$url"
  [[ "$push" == "$url" ]] || printf 'push: %s\n' "$push"
  printf '\n'
  git::g for-each-ref --color=always --sort=-committerdate --count=40 "refs/remotes/$1" \
    --format='%(color:red)%(refname:lstrip=3)%(color:reset) %(color:green)%(committerdate:relative)%(color:reset) %(subject)'
}

git::preview() {
  git::split "$@" || return
  # (as in git::source: a preview is stopped whenever the cursor moves)
  local -x GIT_OPTIONAL_LOCKS=0
  local id="${GIT_IDS[0]:-}" view
  git::view view
  case "${FZX_MODE:-status}" in
    status) git::preview_status "$id" "$view" "${GIT_IDS[1]:-}" ;;
    grep) git::preview_grep "$id" "${GIT_IDS[1]:-}" ;;
    clean) git::preview_clean "$id" ;;
    templates) git::preview_template "$id" ;;
    commit) git::preview_commit "$id" "${GIT_IDS[1]:-}" "$view" ;;
    diff) git::preview_diff "$id" "${GIT_IDS[1]:-}" "$view" ;;
    blame)
      local rel="${id#"$GIT_TOP"/}"
      if [[ -n "$GIT_REV" ]]; then git::blame "$GIT_REV" -- "$rel"; else git::blame -- "$rel"; fi
      ;;
    log | reflog)
      # a line of the tree that is only graph
      [[ -n "$id" ]] || return 0
      git::g show --color=always --stat --patch "$id" -- | git::diff_filter
      ;;
    branches)
      git::ref_of "$id" id
      git::g log --color=always --graph --oneline --decorate --max-count=40 "$id" --
      ;;
    tags)
      git::ref_of "$id" id
      git::g show --color=always --stat "$id" --
      ;;
    stash) git::g stash show --include-untracked --color=always --stat --patch "$id" | git::diff_filter ;;
    worktrees)
      GIT_TOP="$id" git::g -c color.status=always status --short --branch
      printf '\n'
      GIT_TOP="$id" git::g log --color=always --oneline --decorate --max-count=20 --
      ;;
    remotes) git::preview_remote "$id" ;;
    *)
      printf 'git: unknown mode: %s\n' "$FZX_MODE"
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" git
  git::preview "$@"
}

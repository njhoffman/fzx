#!/usr/bin/env bash
# git source. Lines are "id<TAB>display" in every mode, so modes switch without restarting fzf:
#   status    id: absolute path        log       id: commit hash
#   branches  id: short ref name       tags      id: tag name
#   stash     id: stash@{n}            reflog    id: commit hash
#   worktrees id: the work tree's path commit    id: absolute path, then "<TAB>original path" for renames
# commit (hidden: opened by ctrl-o) lists the files the --rev commit changed against its first parent.
# Mode from $FZX_MODE (default status).

# git::args [--all] [--rev REV] [--dotfiles] [DIR]: GIT_TOP (work tree root), GIT_ALL, GIT_REV, GIT_DOTFILES and
# GIT_REPO_ARGS (--git-dir and --work-tree for git::g), GIT_WHERE (what names this repository to another git
# screen: --dotfiles, or the work tree). --dotfiles is the dotbare repository
# (FZX_GIT_DOTBARE_DIR, a bare one, and its work tree FZX_GIT_DOTBARE_TREE); its git options stay in
# GIT_REPO_ARGS instead of GIT_DIR in the environment, which fzf would hand to every module reached from here.
git::args() {
  local dir=""
  GIT_ALL=0 GIT_REV="" GIT_DOTFILES=0 GIT_REPO_ARGS=() GIT_WHERE=()
  while (($#)); do
    case "$1" in
      --all) GIT_ALL=1 ;;
      --dotfiles) GIT_DOTFILES=1 ;;
      --rev)
        [[ -n "${2:-}" ]] || {
          printf 'git: --rev needs a revision\n' >&2
          return 2
        }
        GIT_REV="$2"
        shift
        ;;
      -*)
        printf 'git: unknown option: %s\n' "$1" >&2
        return 2
        ;;
      *)
        [[ -z "$dir" ]] || {
          printf 'git: at most one directory, got: %s %s\n' "$dir" "$1" >&2
          return 2
        }
        dir="$1"
        ;;
    esac
    shift
  done
  if ((GIT_DOTFILES)); then
    [[ -z "$dir" ]] || {
      printf 'git: --dotfiles takes no directory, got: %s\n' "$dir" >&2
      return 2
    }
    local gd="${FZX_GIT_DOTBARE_DIR-${DOTBARE_DIR:-$HOME/.cfg}}" tree="${FZX_GIT_DOTBARE_TREE-${DOTBARE_TREE:-$HOME}}"
    GIT_REPO_ARGS=("--git-dir=$gd" "--work-tree=$tree")
    GIT_TOP="$(command git -C "$tree" "${GIT_REPO_ARGS[@]}" rev-parse --show-toplevel 2> /dev/null)" || {
      printf 'git: no dotbare repository at %s (work tree %s)\n' "$gd" "$tree" >&2
      return 2
    }
    # shellcheck disable=SC2034  # read by actions.sh
    GIT_WHERE=(--dotfiles)
    return 0
  fi
  GIT_TOP="$(command git -C "${dir:-.}" rev-parse --show-toplevel 2> /dev/null)" || {
    printf 'git: not inside a git work tree: %s\n' "${dir:-$PWD}" >&2
    return 2
  }
  # shellcheck disable=SC2034  # read by actions.sh
  GIT_WHERE=("$GIT_TOP")
}

# between the ids and the rows' third fields in the arguments of actions that act on stashes
# shellcheck disable=SC2034  # read by module.sh and actions.sh
GIT_STASH_SEP=--stash-commits--

# git::g <args...>: git in the work tree, with FZX_GIT_COLOR_CONFIG's color settings over the user's
git::g() {
  local cfg=() kv
  for kv in "${FZX_GIT_COLOR_CONFIG[@]}"; do cfg+=(-c "$kv"); done
  command git -C "$GIT_TOP" "${GIT_REPO_ARGS[@]}" "${cfg[@]}" "$@"
}

# git::paths <args...>: git::g with the paths taken as they are: a pathspec is a glob, and `[id].tsx` would match
# i.tsx too. Not for every call: git passes the setting on to hooks, whose globs it would break
git::paths() { git::g --literal-pathspecs "$@"; }

# git::split [module args...] -- [ids...]: callbacks get the module args explicitly (they are not in the
# environment, and a standalone run has no session to read them from); ids into GIT_IDS
git::split() {
  local args=()
  while (($#)) && [[ "$1" != -- ]]; do
    args+=("$1")
    shift
  done
  [[ "${1:-}" == -- ]] && shift
  # shellcheck disable=SC2034  # read by the caller (preview, actions)
  GIT_IDS=("$@")
  # the log's tree has lines that are only graph: their empty ids name no commit
  if [[ "${FZX_MODE:-}" == log ]]; then
    local _id
    GIT_IDS=()
    for _id in "$@"; do [[ -n "$_id" ]] && GIT_IDS+=("$_id"); done
  fi
  git::args "${args[@]}"
}

# git::status_icon <XY> <var>: the icon for the entry's state, colored by kind (conflict, deleted, renamed,
# added, modified, untracked), with a space after it; empty with FZX_ICONS=none
git::status_icon() {
  local _kind _clr _glyph
  case "$1" in
    '??') _kind=untracked _clr="${FZX_COLORS[dim]:-38;5;244}" ;;
    U? | ?U | AA | DD) _kind=conflict _clr='1;38;5;203' ;;
    *D*) _kind=deleted _clr='38;5;203' ;;
    R* | C*) _kind=renamed _clr='38;5;147' ;;
    A*) _kind=added _clr='38;5;114' ;;
    *) _kind=modified _clr='38;5;81' ;;
  esac
  fzx::icon "$_kind" _glyph
  if [[ -n "$_glyph" ]]; then
    printf -v "$2" '\e[%sm%s\e[0m ' "$_clr" "$_glyph"
  else
    printf -v "$2" ''
  fi
}

# status --porcelain -z: "XY path" entries; renames and copies are followed by the original path, which goes in the
# row's third field: what unstages or stashes a rename names both
git::source_status() {
  local entry xy path orig x y icon
  fzx::require icons
  # the dotbare work tree is the home directory: tracked files only (dotbare's status.showUntrackedFiles no)
  local untracked=all
  ((${GIT_DOTFILES:-0})) && untracked=no
  git::g status --porcelain=v1 -z --untracked-files="$untracked" |
    while IFS= read -r -d '' entry; do
      xy="${entry:0:2}" path="${entry:3}" orig=""
      [[ "$xy" == R* || "$xy" == C* ]] && IFS= read -r -d '' orig
      x="${xy:0:1}" y="${xy:1:1}"
      git::status_icon "$xy" icon
      if [[ "$xy" == '??' ]]; then
        printf '%s/%s\t\e[31m??\e[0m %s%s\n' "$GIT_TOP" "$path" "$icon" "$path"
      else
        printf '%s/%s\t\e[32m%s\e[31m%s\e[0m %s%s%s%s\n' "$GIT_TOP" "$path" "$x" "$y" "$icon" "$path" \
          "${orig:+ $'\e['"${FZX_COLORS[dim]:-38;5;244}m"<- $orig$'\e[0m'}" "${orig:+$'\t'$GIT_TOP/$orig}"
      fi
    done | fzx::or_note 1 "nothing to commit: the work tree matches HEAD"
}

git::source_log() {
  local scope=() fmt=$'%C(white)%h%C(reset) %C(green)%ad%C(reset) %C(blue)%<(14,trunc)%an%C(reset)\xc2\xa0%C(auto)%d%C(reset) %s'
  ((GIT_ALL)) && scope=(--all)
  [[ -n "$GIT_REV" ]] && scope+=("$GIT_REV")
  if [[ " ${FZX_TOGGLES:-} " != *" tree "* ]]; then
    git::g log "${scope[@]}" --max-count="${FZX_GIT_LOG_LIMIT:-1000}" --date=short --color=always \
      --format=$'%H\t'"$fmt" -- | git::emoji
    return "${PIPESTATUS[0]}"
  fi
  # tree: git's graph in front of each row; a commit's row starts its own text with \x1f HASH \t, a line that is
  # only graph has none (an empty id: the actions and the preview pass it by)
  git::g log --graph "${scope[@]}" --max-count="${FZX_GIT_LOG_LIMIT:-1000}" --date=short --color=always \
    --format=$'\x1f%H\t'"$fmt" -- |
    LC_ALL=C.UTF-8 awk '{
      i = index($0, "\037")
      if (!i) { print "\t" $0; fflush(); next }
      rest = substr($0, i + 1); t = index(rest, "\t")
      print substr(rest, 1, t - 1) "\t" substr($0, 1, i - 1) substr(rest, t + 1); fflush()
    }' | git::emoji
  return "${PIPESTATUS[0]}"
}

# git::emoji: rows with gitmoji's :name: notation drawn as emoji (emojify, when it is installed and
# FZX_GIT_EMOJI is not 0); unchanged otherwise
git::emoji() {
  if [[ "${FZX_GIT_EMOJI:-1}" != 0 ]] && command -v emojify > /dev/null; then
    command emojify
  else
    command cat
  fi
}

# FZX_SORT: recent (last commit first, default) or name; the sorted column is drawn in FZX_COLORS[sorted] too,
# and a header row (FZX_SORT_HEADER, lib/header.sh) names the columns
git::source_branches() {
  local sort=-committerdate
  [[ "${FZX_SORT:-recent}" == name ]] && sort=refname
  # filtered on the full ref name: newer git shortens refs/remotes/origin/HEAD to just "origin"
  fzx::require header
  fzx::header_print 1 "$([[ "${FZX_SORT:-recent}" == name ]] && echo BRANCH || echo COMMITTED)" \
    "" 1 0 BRANCH 40 0 UPSTREAM 16 0 COMMITTED 10 0 SUBJECT 0 0
  git::g for-each-ref --sort="$sort" refs/heads refs/remotes \
    --format=$'%(refname)\t%(refname:lstrip=2)\t%(HEAD)\t%(upstream:track)\t%(committerdate:unix)\t%(subject)' |
    awk -F'\t' -v sort="${FZX_SORT:-recent}" -v hl="${FZX_COLORS[sorted]:-4}" -v dimc="${FZX_COLORS[dim]:-38;5;244}" \
      -v now="${EPOCHSECONDS:-$(date +%s)}" "$FZX_AWK_AGE"'
      function cell(color, text, w, on) { return "\033[" color (on ? ";" hl : "") "m" text "\033[0m" sprintf("%" (w - length(text) > 0 ? w - length(text) : 0) "s", "") }
      $1 ~ /\/HEAD$/ { next }
      { cur = $3 == "*" ? "\033[32m*\033[0m" : " "
        clr = $1 ~ /^refs\/remotes\// ? "31" : "32"
        printf "%s\t%s %s \033[36m%-16s\033[0m %s %s\n", $2, cur, cell(clr, $2, 40, sort == "name"), $4,
          cell(dimc, age_short(now - $5), 10, sort == "recent"), $6 }' | git::emoji
  return "${PIPESTATUS[0]}"
}

# stashes: the third field is the commit, which the actions find again wherever the stash has moved to
git::source_stash() {
  git::g stash list --format=$'%gd\t%ct\t%H\t%s' |
    awk -F'\t' -v now="${EPOCHSECONDS:-$(date +%s)}" -v dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" "$FZX_AWK_AGE"'
      { s = substr($0, length($1 $2 $3) + 4)
        printf "%s\t\033['"${FZX_COLORS[white]:-38;5;255}"'m%s\033[0m %s%-4s\033[0m %s\t%s\n", $1, $1, dim, age_short(now - $2), s, $3 }' |
    git::emoji | fzx::or_note 1 "no stashes"
  return "${PIPESTATUS[0]}"
}

git::source_tags() {
  # creatordate: the tagger's date for annotated tags, the commit's for lightweight ones
  git::g for-each-ref --sort=-creatordate refs/tags \
    --format=$'%(refname:lstrip=2)\t%(creatordate:short)\t%(objecttype)\t%(subject)' |
    awk -F'\t' -v dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" '{ kind = $3 == "tag" ? "" : dim "lightweight\033[0m "
      printf "%s\t\033['"${FZX_COLORS[name]:-1;38;5;117}"'m%-24s\033[0m \033[32m%s\033[0m %s%s\n", $1, $1, $2, kind, $4 }' | git::emoji
  return "${PIPESTATUS[0]}"
}

# reflog of HEAD, or of --rev REF
git::source_reflog() {
  git::g reflog show --max-count="${FZX_GIT_LOG_LIMIT:-1000}" --color=always \
    --format=$'%H\t%ct\t%C(white)%h%C(reset) %C(cyan)%<(12)%gd%C(reset)\t%gs' \
    "${GIT_REV:-HEAD}" -- |
    # the age short, newest first as the reflog is; the fourth field tells apart the entries of one commit: which of
    # them it is, from the oldest
    awk -F '\t' -v now="${EPOCHSECONDS:-$(date +%s)}" "$FZX_AWK_AGE"'
      { s = substr($0, length($1 $2 $3) + 4)
        row[NR] = sprintf("%s\t%s \033[32m%-4s\033[0m %s", $1, $3, age_short(now - $2), s); id[NR] = $1 }
      END { for (i = NR; i > 0; i--) nth[i] = ++n[id[i]]
      for (i = 1; i <= NR; i++) print row[i] "\t\t" nth[i] }' | git::emoji
  return "${PIPESTATUS[0]}"
}

# worktree list --porcelain: records of "key value" lines, a blank line after each
git::source_worktrees() {
  git::g worktree list --porcelain |
    awk -v top="$GIT_TOP" -v home="$HOME" -v dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" '
      function flush() {
        if (path == "") return
        shown = path; if (index(shown, home "/") == 1) shown = "~" substr(shown, length(home) + 1)
        cur = path == top ? "\033[32m*\033[0m" : " "
        ref = bare ? dim "bare\033[0m" : branch != "" ? "\033[32m" branch "\033[0m" : dim "detached\033[0m"
        printf "%s\t%s %-50s %s \033['"${FZX_COLORS[text]:-38;5;252}"'m%s\033[0m%s\n", path, cur, shown, ref, substr(head, 1, 8), flags
        path = ""; branch = ""; head = ""; bare = 0; flags = ""
      }
      /^worktree / { flush(); path = substr($0, 10); next }
      /^HEAD / { head = $2; next }
      /^branch / { branch = $2; sub(/^refs\/heads\//, "", branch); next }
      /^bare$/ { bare = 1; next }
      /^(locked|prunable)/ { flags = flags " \033['"${FZX_COLORS[bad]:-38;5;203}"'m" $1 "\033[0m"; next }
      END { flush() }'
}

# git::commit_base <var>: the --rev commit's first parent, or empty for a root commit
git::commit_base() {
  if git::g rev-parse --quiet --verify "$GIT_REV^1" > /dev/null 2>&1; then
    printf -v "$1" '%s' "$GIT_REV^1"
  else
    printf -v "$1" ''
  fi
}

# the files --rev changed, with their state like status: "A", "M", "D", "R" (renames name the original)
git::source_commit() {
  local base
  [[ -n "$GIT_REV" ]] || {
    printf 'git: the commit mode needs --rev\n' >&2
    return 2
  }
  git::g rev-parse --quiet --verify "$GIT_REV^{commit}" > /dev/null || {
    printf 'git: not a commit: %s\n' "$GIT_REV" >&2
    return 2
  }
  git::commit_base base
  if [[ -n "$base" ]]; then
    git::g diff -M --name-status -z "$base" "$GIT_REV" --
  else
    git::g diff-tree --root -r -M --no-commit-id --name-status -z "$GIT_REV" --
  fi | git::name_status_rows
}

# git::name_status_rows: `--name-status -z` on stdin -> "ABSPATH<TAB>display<TAB>ORIG" rows: the change's letter
# and icon, the path, a rename's or copy's original path after it (ORIG, the third field, empty otherwise)
git::name_status_rows() {
  local st path orig icon
  fzx::require icons
  while IFS= read -r -d '' st; do
    orig=""
    if [[ "$st" == R* || "$st" == C* ]]; then
      IFS= read -r -d '' orig
    fi
    IFS= read -r -d '' path
    st="${st:0:1}"
    [[ "$st" == T ]] && st=M
    git::status_icon "$st " icon
    printf '%s/%s\t\e[32m%s\e[0m %s%s%s\t%s\n' "$GIT_TOP" "$path" "$st" "$icon" "$path" \
      "${orig:+ $'\e['"${FZX_COLORS[dim]:-38;5;244}m"<- $orig$'\e[0m'}" "$orig"
  done
}

# git::diff_range <var>: what the diff mode compares, as `git diff` arguments: --rev A..B (or A...B) the two
# revisions, --rev A the work tree against A, none the work tree against the index (unstaged changes)
git::diff_range() {
  local -n __dr="$1"
  __dr=()
  [[ -n "$GIT_REV" ]] && __dr=("$GIT_REV")
  return 0
}

# the blame mode: every tracked file (at --rev when given) as "ABSPATH<TAB>display", its directory dim
git::source_blame() {
  if [[ -n "$GIT_REV" ]]; then
    git::g rev-parse --quiet --verify "$GIT_REV^{commit}" > /dev/null || {
      printf 'git: not a revision: %s\n' "$GIT_REV" >&2
      return 2
    }
    git::g ls-tree -r -z --name-only --full-tree "$GIT_REV"
  else
    git::g ls-files -z --full-name -- "$GIT_TOP"
  fi | LC_ALL=C.UTF-8 awk -v RS='\0' -v top="$GIT_TOP" -v dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" '{
      d = $0; b = $0
      if (sub(/[^\/]*$/, "", d)) b = substr($0, length(d) + 1)
      printf "%s/%s\t" dim "%s\033[0m%s\n", top, $0, d, b
    }'
  return "${PIPESTATUS[0]}"
}

# the diff mode: the files `git diff [--rev ...]` changes
git::source_diff() {
  local range
  git::diff_range range
  if ((${#range[@]})) && ! git::g rev-parse --quiet --verify "${GIT_REV%%..*}^{commit}" > /dev/null; then
    printf 'git: not a revision: %s\n' "$GIT_REV" >&2
    return 2
  fi
  git::g diff -M --name-status -z "${range[@]}" -- | git::name_status_rows
  return "${PIPESTATUS[0]}"
}

# git::source_grep: tracked files holding $FZF_QUERY (fzf exports it to the reload it runs as you type): "absolute
# path<TAB>line<TAB>display", at --rev when given. An uppercase letter in it makes it case-sensitive
git::source_grep() {
  local term="${FZF_QUERY:-}" args=(grep -z -n -I -E --full-name --color=never) dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" rst=$'\e[0m'
  if [[ -z "$term" ]]; then
    fzx::note_row 2 "type a pattern: the lines of the tracked files that match it are listed"
    return 0
  fi
  [[ -n "${NO_COLOR:+x}" ]] && dim="" rst=""
  [[ "$term" == *[[:upper:]]* ]] || args+=(-i)
  args+=(-e "$term")
  [[ -n "$GIT_REV" ]] && args+=("$GIT_REV")
  # a revision even where a file has its name
  args+=(--)
  # a term that is not a regular expression yet (as you type), or no match: nothing to list
  # -z: NUL after the path and the line, since a path may hold a colon
  git::g "${args[@]}" 2> /dev/null | tr '\0' '\037' | awk -v top="$GIT_TOP/" -v rev="${GIT_REV:+$GIT_REV:}" -v dim="$dim" -v rst="$rst" '
    { if (rev != "" && index($0, rev) == 1) $0 = substr($0, length(rev) + 1)
      i = index($0, "\037"); path = substr($0, 1, i - 1); rest = substr($0, i + 1)
      j = index(rest, "\037"); line = substr(rest, 1, j - 1); text = substr(rest, j + 1); gsub(/\t/, " ", text)
      printf "%s%s\t%s\t%s%s:%s:%s %s\n", top, path, line, dim, path, line, rst, text }' |
    fzx::or_note 2 "no line matches $term"
  return 0
}

# git::clean_allowed: not in the dotbare repository, whose work tree is the home directory: everything there
# untracked is "what git clean would remove"
git::clean_allowed() {
  ((${GIT_DOTFILES:-0})) || return 0
  printf 'git: clean is off for the dotbare repository (its work tree is %s)\n' "$GIT_TOP" >&2
  return 1
}

# git::source_clean: what `git clean -d` would remove (toggle ignored: -x too), "absolute path<TAB>display";
# a directory, removed whole, ends in /
git::source_clean() {
  local args=(-c core.quotePath=false clean -n -d) red=$'\e[31m' rst=$'\e[0m'
  git::clean_allowed || return 0
  [[ " ${FZX_TOGGLES:-} " == *" ignored "* ]] && args+=(-x)
  [[ -n "${NO_COLOR:+x}" ]] && red="" rst=""
  # its messages in English; a name with a quote or a backslash comes quoted (one with a tab or a newline, which no
  # row can hold, stays so)
  LC_ALL=C git::g "${args[@]}" | awk -v top="$GIT_TOP/" -v red="$red" -v rst="$rst" '
    function unquoted(p,   t) {
      if (p !~ /^".*"$/) return p
      t = substr(p, 2, length(p) - 2); gsub(/\\\\/, "\001", t)
      if (t ~ /\\[^"]/) return p
      gsub(/\\"/, "\"", t); gsub(/\001/, "\\", t)
      return t
    }
    /^Would remove / { p = unquoted(substr($0, 14)); id = p; sub(/\/$/, "", id); printf "%s%s\t%s??%s %s\n", top, id, red, rst, p }' |
    fzx::or_note 1 "nothing to clean: no untracked files$([[ " ${FZX_TOGGLES:-} " == *" ignored "* ]] || printf ' (the ignored ones are left out)')"
}

# git::template_file <name> <var>: where a template is kept (its name may hold a / or anything else GitHub allows)
git::template_file() {
  local _n="${1//%/%25}"
  printf -v "$2" '%s' "${FZX_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/fzx}/git/gitignore/${_n//\//%2F}"
}

# git::_template_get <path> <jq filter> <file>: a GitHub API answer into the file, kept for FZX_GIT_TEMPLATES_TTL; an
# older one stays when gh fails
git::_template_get() {
  fzx::file_fresh "$3" "${FZX_GIT_TEMPLATES_TTL:-7d}" && return 0
  local tmp
  mkdir -p -- "${3%/*}" || return
  fzx::mktemp tmp || return 1
  if command gh api "$1" --jq "$2" > "$tmp" && [[ -s "$tmp" ]]; then
    mv -f -- "$tmp" "$3"
  else
    rm -f -- "$tmp"
    [[ -f "$3" ]]
  fi
}

# git::template <name> <var>: the template's file
git::template() {
  local _f _enc
  git::template_file "$1" _f
  # C++: the plus is a blank in a URL elsewhere, so it is encoded; a # or a blank would end the path
  _enc="${1//%/%25}" _enc="${_enc//+/%2B}" _enc="${_enc//#/%23}" _enc="${_enc// /%20}" _enc="${_enc//\?/%3F}"
  git::_template_get "/gitignore/templates/$_enc" .source "$_f" 2> /dev/null || return
  printf -v "$2" '%s' "$_f"
}

# git::template_there <name>: the repository's .gitignore has it, under its header
git::template_there() { grep -qxF -- "### $1" "$GIT_TOP/.gitignore" 2> /dev/null; }

# git::source_templates: "name<TAB>display" for GitHub's templates, the ones .gitignore has marked
git::source_templates() {
  local list name dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" rst=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && dim="" rst=""
  command -v gh > /dev/null || { printf 'git: templates needs gh\n' >&2; return 1; }
  git::template_file .list list
  git::_template_get /gitignore/templates '.[]' "$list" || return
  while IFS= read -r name; do
    if git::template_there "$name"; then printf '%s\t%s%s  in .gitignore%s\n' "$name" "$dim" "$name" "$rst"
    else printf '%s\t%s\n' "$name" "$name"; fi
  done < "$list"
}

# git::plain <field> <command...>: its rows with that field, the display, through fzx::glyphs_plain (subjects and
# names are other people's text); the command's status
git::plain() {
  "${@:2}" | fzx::glyphs_plain "$1"
  return "${PIPESTATUS[0]}"
}

# git::source [--all] [--rev REV] [DIR]
git::source() {
  git::args "$@" || return
  case "${FZX_MODE:-status}" in
    status) git::source_status ;;
    log) git::plain 2 git::source_log ;;
    branches) git::plain 2 git::source_branches ;;
    tags) git::plain 2 git::source_tags ;;
    stash) git::plain 2 git::source_stash ;;
    reflog) git::plain 2 git::source_reflog ;;
    worktrees) git::plain 2 git::source_worktrees ;;
    grep) git::plain 3 git::source_grep ;;
    clean) git::source_clean ;;
    commit) git::source_commit ;;
    diff) git::source_diff ;;
    blame) git::source_blame ;;
    templates) git::plain 2 git::source_templates ;;
    *)
      printf 'git: unknown mode: %s\n' "$FZX_MODE" >&2
      return 2
      ;;
  esac
}

# git::stdin_rows: piped lines into rows of the mode their module detected (git::detect):
#   log: "HASH<TAB>line"; a graph line, or no hash, an empty id; in the long form (`commit HASH`) the lines under a
#     commit are its own
#   status: "PATH<TAB><TAB>ORIG<TAB>line", the paths absolute as the status mode's are (ORIG a rename's old path);
#     a path is the current directory's (--short) or, failing that, the top's (--porcelain)
#   branches: "BRANCH<TAB>line" (a remote branch without remotes/)
git::stdin_rows() {
  case "${FZX_MODE:-log}" in
    status) git::_stdin_status ;;
    branches)
      LC_ALL=C.UTF-8 awk '
        {
          whole = $0; raw = $0; gsub(/\t/, "    ", raw)
          s = $0; gsub(/\033\[[0-9;:]*m/, "", s)
          id = ""
          if (s ~ /^[*+ ] \(HEAD/) id = "HEAD"
          else if (match(s, /^[*+ ] [^ \t]+/)) { id = substr(s, 3, RLENGTH - 2); sub(/^remotes\//, "", id) }
          print id "\t" whole "\t" raw; fflush()
        }'
      ;;
    *)
      LC_ALL=C.UTF-8 awk '
        {
          whole = $0; raw = $0; gsub(/\t/, "    ", raw)
          s = $0; gsub(/\033\[[0-9;:]*m/, "", s)
          id = ""
          if (match(s, /^[*|\/\\ _]*(commit )?[0-9a-f]+/)) {
            h = substr(s, 1, RLENGTH); long = (h ~ /commit [0-9a-f]+$/); sub(/^[*|\/\\ _]*(commit )?/, "", h)
            if (length(h) >= 7 && length(h) <= 40) { id = h; cur = long ? h : "" }
          }
          # the long form: the author, date and message lines belong to the commit above them
          if (id == "" && cur != "") id = cur
          print id "\t" whole "\t" raw; fflush()
        }'
      ;;
  esac
}

# git::_stdin_status: `git status --short` (or --porcelain) lines into the status mode's rows
git::_stdin_status() {
  local top l s xy path orig whole
  top="$(command git rev-parse --show-toplevel 2> /dev/null)"
  while IFS= read -r l || [[ -n "$l" ]]; do
    s="$l" whole="$l"
    while [[ "$s" =~ $'\e'\[[0-9\;:]*m ]]; do s="${s/"${BASH_REMATCH[0]}"/}"; done
    l="${l//$'\t'/    }"
    if [[ "$s" =~ ^([\ MADRCUT?!][\ MADRCUT?!])\ (.+)$ ]]; then
      xy="${BASH_REMATCH[1]}" path="${BASH_REMATCH[2]}" orig=""
      if [[ "$path" == *" -> "* ]]; then
        orig="${path%% -> *}" path="${path##* -> }"
      fi
      path="${path#\"}" path="${path%\"}" orig="${orig#\"}" orig="${orig%\"}"
      git::_stdin_abs path "$top"
      [[ -z "$orig" ]] || git::_stdin_abs orig "$top"
      printf '%s\t\t%s\t%s\t%s\n' "$path" "$orig" "$whole" "$l"
    else
      printf '\t\t\t%s\t%s\n' "$whole" "$l"
    fi
  done
}

# git::_stdin_abs <var> <top>: a status path made absolute: the current directory's when it (or its directory) is
# there, else the top's
git::_stdin_abs() {
  local -n _sa="$1"
  local d dir="."
  [[ "$_sa" == */* ]] && dir="${_sa%/*}"
  if [[ -e "$PWD/$_sa" ]]; then
    d="$PWD/$_sa"
  elif [[ -e "$2/$_sa" ]]; then
    d="$2/$_sa"
  elif [[ -d "$PWD/$dir" ]]; then
    d="$PWD/$_sa"
  else
    d="$2/$_sa"
  fi
  # ../ made plain, as the status mode's paths are (realpath -m -s, without a process per line)
  git::_norm d
  _sa="$d"
}

# git::_norm <var>: an absolute path with ".", ".." and repeated or trailing slashes resolved by name (no
# symbolic links followed), as realpath -m -s does
git::_norm() {
  local -n _gn="$1"
  local IFS=/ part
  local -a parts out=()
  read -ra parts <<< "$_gn"
  for part in "${parts[@]}"; do
    case "$part" in
      "" | .) ;;
      ..) ((${#out[@]})) && unset 'out[-1]' ;;
      *) out+=("$part") ;;
    esac
  done
  _gn="/${out[*]}"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" git
  git::source "$@"
}

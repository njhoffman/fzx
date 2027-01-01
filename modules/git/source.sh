#!/usr/bin/env bash
# git source. Lines are "id<TAB>display" in every mode, so modes switch without restarting fzf:
#   status    id: absolute path        log       id: commit hash
#   branches  id: short ref name       tags      id: tag name
#   stash     id: stash@{n}            reflog    id: commit hash
#   worktrees id: the work tree's path remotes   id: the remote's name
#   commit    id: absolute path, then "<TAB>original path" for renames
# commit (hidden: opened by ctrl-o) lists the files the --rev commit changed against its first parent.
# Mode from $FZX_MODE (default status).

# git::args [--all] [--rev REV] [--remote NAME] [--dotfiles] [DIR]: GIT_TOP (work tree root; of a bare repository its
# directory, and GIT_BARE 1: what needs a work tree fails there with git's own words), GIT_ALL, GIT_REV, GIT_REMOTE (the
# branches of that remote alone), GIT_DOTFILES and
# GIT_REPO_ARGS (--git-dir and --work-tree for git::g), GIT_WHERE (what names this repository to another git
# screen: --dotfiles, or the work tree). --dotfiles is the dotbare repository
# (FZX_GIT_DOTBARE_DIR, a bare one, and its work tree FZX_GIT_DOTBARE_TREE); its git options stay in
# GIT_REPO_ARGS instead of GIT_DIR in the environment, which fzf would hand to every module reached from here.
git::args() {
  local dir="" err
  GIT_ALL=0 GIT_BARE=0 GIT_REV="" GIT_REMOTE="" GIT_DOTFILES=0 GIT_REPO_ARGS=() GIT_WHERE=()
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
      --remote)
        [[ -n "${2:-}" ]] || {
          printf 'git: --remote needs the name of a remote\n' >&2
          return 2
        }
        GIT_REMOTE="$2"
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
    if [[ "$(command git -C "${dir:-.}" rev-parse --is-bare-repository 2> /dev/null)" == true ]]; then
      GIT_BARE=1
      GIT_TOP="$(command git -C "${dir:-.}" rev-parse --absolute-git-dir)" || return 2
    else
      # a repository git refuses (another user's: dubious ownership) is told in git's words
      err="$(LC_ALL=C command git -C "${dir:-.}" rev-parse --show-toplevel 2>&1 > /dev/null)"
      case "$err" in
        *"not a git repository"* | *"must be run in a work tree"* | "") printf 'git: not inside a git work tree: %s\n' "${dir:-$PWD}" >&2 ;;
        *) printf '%s\n' "$err" >&2 ;;
      esac
      return 2
    fi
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

# git::start_mode <mode> <var>: a bare repository has no files to show the status of: its log
git::start_mode() {
  local _m="$1"
  git::args "${FZX_ARGS[@]}" 2> /dev/null && ((GIT_BARE)) && [[ "$_m" == status ]] && _m=log
  printf -v "$2" '%s' "$_m"
}

# git::operation <var> [text var]: the operation in progress (merge, rebase, am, cherry-pick, revert), and how far it is:
# "rebase 2/5 of topic onto 1a2b3c4" (var may be _, for the text alone); fails when there is none
git::operation() {
  local _dir _op="" _text="" _n="" _of="" _branch="" _onto=""
  _dir="$(git::g rev-parse --absolute-git-dir 2> /dev/null)" || return 1
  if [[ -d "$_dir/rebase-merge" ]]; then
    _op=rebase
    read -r _n 2> /dev/null < "$_dir/rebase-merge/msgnum"
    read -r _of 2> /dev/null < "$_dir/rebase-merge/end"
    read -r _branch 2> /dev/null < "$_dir/rebase-merge/head-name"
    read -r _onto 2> /dev/null < "$_dir/rebase-merge/onto"
  elif [[ -d "$_dir/rebase-apply" ]]; then
    _op=rebase
    [[ -f "$_dir/rebase-apply/applying" ]] && _op=am
    read -r _n 2> /dev/null < "$_dir/rebase-apply/next"
    read -r _of 2> /dev/null < "$_dir/rebase-apply/last"
    [[ "$_op" == am ]] || { read -r _branch < "$_dir/rebase-apply/head-name"; read -r _onto < "$_dir/rebase-apply/onto"; } 2> /dev/null
  elif [[ -f "$_dir/MERGE_HEAD" ]]; then
    _op=merge
    read -r _onto < "$_dir/MERGE_HEAD"
  elif [[ -f "$_dir/CHERRY_PICK_HEAD" ]]; then
    _op=cherry-pick
    read -r _onto < "$_dir/CHERRY_PICK_HEAD"
  elif [[ -f "$_dir/REVERT_HEAD" ]]; then
    _op=revert
    read -r _onto < "$_dir/REVERT_HEAD"
  elif [[ -f "$_dir/sequencer/todo" ]]; then
    # between two commits: the one that stopped it was committed by hand
    read -r _op _ < "$_dir/sequencer/todo"
    case "$_op" in pick) _op=cherry-pick ;; revert) ;; *) return 1 ;; esac
  else
    return 1
  fi
  _text="$_op${_n:+ $_n${_of:+/$_of}}"
  [[ -z "$_branch" ]] || _text+=" of ${_branch#refs/heads/}"
  if [[ -n "$_onto" ]]; then
    case "$_op" in rebase) _text+=" onto" ;; esac
    _text+=" $(git::g rev-parse --short "$_onto" 2> /dev/null)"
  fi
  printf -v "$1" '%s' "$_op"
  [[ -z "${2:-}" ]] || printf -v "$2" '%s' "$_text"
}

# git::paths <args...>: git::g with the paths taken as they are: a pathspec is a glob, and `[id].tsx` would match
# i.tsx too. Not for every call: git passes the setting on to hooks, whose globs it would break
git::paths() { git::g --literal-pathspecs "$@"; }

# git::kept <var> <git args...>: what git::g writes, kept in a temporary file named in var, for a list that says so when
# it is empty: a git that fails is not an empty list. Fails as git does, the file gone
git::kept() {
  local _kf _krc=0
  fzx::mktemp _kf || return
  git::g "${@:2}" > "$_kf" || _krc=$?
  ((_krc == 0)) || { rm -f -- "$_kf"; return "$_krc"; }
  printf -v "$1" '%s' "$_kf"
}

# git::ref_of <name> <var>: the branch (in branches) or tag (in tags) of that name for git: its full ref where the name
# is both a branch's and a tag's, which git reads as the tag or refuses; the name as it is otherwise
git::ref_of() {
  local _ref
  printf -v "$2" '%s' "$1"
  case "${FZX_MODE:-}" in
    branches)
      git::g show-ref --verify --quiet "refs/tags/$1" || return 0
      for _ref in "refs/heads/$1" "refs/remotes/$1"; do
        git::g show-ref --verify --quiet "$_ref" && { printf -v "$2" '%s' "$_ref"; return 0; }
      done
      ;;
    tags)
      for _ref in "refs/heads/$1" "refs/remotes/$1"; do
        git::g show-ref --verify --quiet "$_ref" && { printf -v "$2" '%s' "refs/tags/$1"; return 0; }
      done
      ;;
  esac
  return 0
}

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

# git::dates: how the rows write their dates, from the dates toggle (FZX_TOGGLES; ago when nothing set it, off when it is
# not on): GIT_DATES (off, ago-min, ago or date), and GIT_DATE_VARS, the awk variables of FZX_AWK_DATE's callers
# (dates, datew: the column's width, now), with the header row's (lib/header.sh), and GIT_DATE_HEAD, the column's cell for
# fzx::header_print
git::dates() {
  fzx::date_style GIT_DATES
  GIT_DATE_HEAD=()
  [[ "$GIT_DATES" == off ]] || GIT_DATE_HEAD=(DATE "${FZX_DATE_WIDTHS[$GIT_DATES]}" 0)
  fzx::require header
  fzx::header_vars
  GIT_DATE_VARS=(-v "dates=$GIT_DATES" -v "datew=${FZX_DATE_WIDTHS[$GIT_DATES]}" -v "now=${EPOCHSECONDS:-$(date +%s)}"
    -v "sort=${FZX_SORT:-}" -v "hl=${FZX_COLORS[sorted]:-4}" -v "dimc=${FZX_COLORS[dim]:-38;5;244}" "${FZX_HEADER_VARS[@]}")
}
# for awk under a UTF-8 locale, after FZX_AWK_AGE, FZX_AWK_DATE, FZX_HEADER_AWK and FZX_AWK_CELLS: cell(color, text, width, on), a padded column, marked when
# the list is sorted by it; date_cell(color, epoch, day, on) and date_head(name, on), the date column with the space after
# it, nothing when dates are off
# shellcheck disable=SC2016  # awk
GIT_AWK_CELLS='
  function cell(color, text, w, on,  n) { n = w - cells(text); return "\033[" color (on ? ";" hl : "") "m" text "\033[0m" sprintf("%" (n > 0 ? n : 0) "s", "") }
  function date_cell(color, at, day, on) { return dates == "off" ? "" : cell(color, date_text(dates, now - at, day), datew, on) " " }
  function date_head(name, on) { return dates == "off" ? "" : hcell(name, datew, 0, on) " " }
'

# git::by_key [KEYED]: "key<TAB>row" lines in the order of their keys, equal ones as they came, a header row (whose key is
# empty) first; without KEYED the lines are rows already and pass as they come
git::by_key() {
  if [[ -n "${1:-}" ]]; then
    LC_ALL=C sort -s -t $'\t' -k1,1 | cut -f2-
  else
    command cat
  fi
}

# git::file_header <width>: the header row of the lists of changed files: the state, <width> wide with its icon, the path
git::file_header() {
  fzx::require header
  fzx::header_print 1 "$([[ "${FZX_SORT:-path}" == state ]] && echo ST || echo PATH)" ST "$1" 0 PATH 0 0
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

# git::_unlistable <names> <path> <state>: a name with a tab or a line break, which no row can hold (what follows it would be
# taken for another file): shown quoted, in a row without an id, so that no action takes it. Uses the caller's keyed
git::_unlistable() {
  local q
  [[ "$1" == *[$'\t\n']* ]] || return 1
  printf -v q '%q' "$2"
  printf '%s\t\e[%sm%s %s (a tab or a line break in its name: only git can act on it)\e[0m\n' "${keyed:+9$'\t'}" "${FZX_COLORS[dim]:-38;5;244}" "$3" "$q"
}

# status --porcelain -z: "XY path" entries; renames and copies are followed by the original path, which goes in the
# row's third field: what unstages or stashes a rename names both
git::source_status() {
  local entry xy path orig x y icon key="" keyed="" clr="" pclr="" rst="" out
  fzx::require icons
  if [[ "${FZX_SORT:-path}" == state ]]; then keyed=1 clr=";${FZX_COLORS[sorted]:-4}"; else pclr=$'\e['"${FZX_COLORS[sorted]:-4}m" rst=$'\e[0m'; fi
  # the dotbare work tree is the home directory: tracked files only (dotbare's status.showUntrackedFiles no)
  local untracked=all
  ((${GIT_DOTFILES:-0})) && untracked=no
  git::kept out status --porcelain=v1 -z --untracked-files="$untracked" || return
  git::status_icon ' M' icon
  git::file_header "$((2 + (${#icon} ? 2 : 0)))"
  while IFS= read -r -d '' entry; do
    xy="${entry:0:2}" path="${entry:3}" orig=""
    [[ "$xy" == R* || "$xy" == C* ]] && IFS= read -r -d '' orig
    x="${xy:0:1}" y="${xy:1:1}"
    git::status_icon "$xy" icon
    git::_unlistable "$path$orig" "$path" "$xy" && continue
    # by state: conflicts, what is staged, what is not, untracked files
    if [[ -n "$keyed" ]]; then
      case "$xy" in
        '??') key=$'4\t' ;;
        U? | ?U | AA | DD) key=$'1\t' ;;
        ' '?) key=$'3\t' ;;
        *) key=$'2\t' ;;
      esac
    fi
    if [[ "$xy" == '??' ]]; then
      printf '%s%s/%s\t\e[31%sm??\e[0m %s%s%s%s\n' "$key" "$GIT_TOP" "$path" "$clr" "$icon" "$pclr" "$path" "$rst"
    else
      printf '%s%s/%s\t\e[32%sm%s\e[31%sm%s\e[0m %s%s%s%s%s%s\n' "$key" "$GIT_TOP" "$path" "$clr" "$x" "$clr" "$y" "$icon" "$pclr" "$path" "$rst" \
        "${orig:+ $'\e['"${FZX_COLORS[dim]:-38;5;244}m"<- $orig$'\e[0m'}" "${orig:+$'\t'$GIT_TOP/$orig}"
    fi
  done < "$out" | git::by_key "$keyed" | fzx::or_note 1 "nothing to commit: the work tree matches HEAD"
  rm -f -- "$out"
}

# git::has_commits: there is something to list: --rev was given (git says what is wrong with it), or a commit; else the
# header row of these titles, a note row, and it fails
git::has_commits() {
  [[ -n "$GIT_REV" ]] && return 0
  git::g rev-parse --quiet --verify HEAD > /dev/null 2>&1 && return 0
  ((GIT_ALL)) && [[ -n "$(git::g rev-list -n 1 --all 2> /dev/null)" ]] && return 0
  git::empty_header "$@"
  fzx::note_row 1 "no commits yet"
  return 1
}

# git::empty_header <title...>: the header row of a list without rows to take the columns' places from
git::empty_header() {
  local t cols=()
  for t; do cols+=("$t" 10 0); done
  fzx::require header
  fzx::header_print 1 "" "${cols[@]}"
}

# the log: hash, date, author, refs and subject. FZX_SORT recent (git's order) or author, whose rows are no graph; the
# header row is made with the first one, whose hash and graph give the columns' places
git::source_log() {
  # log.showSignature writes lines of its own before each commit
  local args=(--max-count="${FZX_GIT_LOG_LIMIT:-1000}" --color=always --no-show-signature) keyed=""
  ((GIT_ALL)) && args+=(--all)
  [[ -n "$GIT_REV" ]] && args+=("$GIT_REV")
  [[ "${FZX_SORT:-recent}" == author ]] && keyed=1
  git::has_commits HASH DATE AUTHOR SUBJECT || return 0
  # tree: git's graph in front of each row; a line that is only graph has none of the fields (an empty id: the actions
  # and the preview pass it by)
  [[ " ${FZX_TOGGLES:-} " == *" tree "* && -z "$keyed" ]] && args+=(--graph)
  git::dates
  git::g log "${args[@]}" --format=$'\x1f%H\x1f%h\x1f%at\x1f%as\x1f%<(14,trunc)%an\x1f%C(auto)%d%C(reset)\x1f%s' -- |
    LC_ALL=C.UTF-8 awk -F '\037' -v keyed="$keyed" "${GIT_DATE_VARS[@]}" "$FZX_AWK_AGE$FZX_AWK_DATE$FZX_HEADER_AWK$FZX_AWK_CELLS$GIT_AWK_CELLS"'
      function head(graph, w) {
        gsub(/\033\[[0-9;:]*m/, "", graph)
        print (keyed ? "\t" : "") "\t" sprintf("%" length(graph) "s", "") hcell("HASH", w, 0, 0) " " date_head("DATE", !keyed) \
          hcell("AUTHOR", 14, 0, keyed) "\302\240 " hcell("SUBJECT", 0, 0, 0)
        hon = 0
      }
      NF < 2 { print "\t" $0; fflush(); next }
      {
        if (hon) head($1, length($3))
        s = $8; for (i = 9; i <= NF; i++) s = s " " $i
        gsub(/\t/, " ", s); gsub(/\t/, " ", $6)
        name = $6; sub(/ +$/, "", name)
        printf "%s%s\t%s\033[37m%s\033[0m %s%s\302\240%s %s\n", keyed ? "k" tolower(name) "\t" : "", $2, $1, $3,
          date_cell("32", $4, $5, !keyed), cell("34", name, 14, keyed), $7, s
        fflush()
      }
      END { if (hon) head("", 7) }' | git::by_key "$keyed" | git::emoji
  return "${PIPESTATUS[0]}"
}

# git::emoji: rows with gitmoji's :name: notation drawn as emoji (emojify, when it is installed and
# FZX_GIT_EMOJI is not 0); unchanged otherwise
git::emoji() {
  local first
  if [[ "${FZX_GIT_EMOJI:-1}" != 0 ]] && command -v emojify > /dev/null; then
    # nothing in, nothing out: emojify answers an empty input with a blank line, which would be a row
    IFS= read -r first || [[ -n "$first" ]] || return 0
    { printf '%s\n' "$first"; command cat; } | command emojify
  else
    command cat
  fi
}

# FZX_SORT: recent (last commit first, default), name or upstream (the ones ahead of, behind or without theirs first)
git::source_branches() {
  local order=-committerdate keyed="" refs=(refs/heads refs/remotes)
  [[ -z "$GIT_REMOTE" ]] || refs=("refs/remotes/$GIT_REMOTE")
  case "${FZX_SORT:-recent}" in
    name) order=refname ;;
    upstream) keyed=1 ;;
  esac
  if [[ -z "$(git::g for-each-ref --count=1 "${refs[@]}")" ]]; then
    git::empty_header BRANCH UPSTREAM COMMITTED SUBJECT
    if [[ -n "$GIT_REMOTE" ]]; then
      fzx::note_row 1 "no branches of $GIT_REMOTE here: fetch it"
    else
      fzx::note_row 1 "no branches yet: the first commit makes one"
    fi
    return 0
  fi
  git::dates
  # filtered on the full ref name: newer git shortens refs/remotes/origin/HEAD to just "origin"
  git::g for-each-ref --sort="$order" "${refs[@]}" \
    --format=$'%(refname)\t%(refname:lstrip=2)\t%(HEAD)\t%(upstream:track)\t%(committerdate:unix)\t%(committerdate:short)\t%(subject)' |
    LC_ALL=C.UTF-8 awk -F'\t' -v keyed="$keyed" "${GIT_DATE_VARS[@]}" "$FZX_AWK_AGE$FZX_AWK_DATE$FZX_HEADER_AWK$FZX_AWK_CELLS$GIT_AWK_CELLS"'
      BEGIN {
        if (sort == "") sort = "recent"
        # COMMITTED and its arrow
        if (dates != "off" && datew < 10) datew = 10
        if (hon) print (keyed ? "\t" : "") "\t  " hcell("BRANCH", 40, 0, sort == "name") " " hcell("UPSTREAM", 16, 0, sort == "upstream") " " \
          date_head("COMMITTED", sort == "recent") hcell("SUBJECT", 0, 0, 0)
      }
      $1 ~ /\/HEAD$/ { next }
      { cur = $3 == "*" ? "\033[32m*\033[0m" : " "
        clr = $1 ~ /^refs\/remotes\// ? "31" : "32"
        printf "%s%s\t%s %s %s %s%s\n", keyed ? ($4 == "" ? "2\t" : "1\t") : "", $2, cur, cell(clr, $2, 40, sort == "name"),
          cell("36", $4, 16, sort == "upstream"), date_cell(dimc, $5, $6, sort == "recent"), $7 }' | git::by_key "$keyed" | git::emoji
  return "${PIPESTATUS[0]}"
}

# stashes: the third field is the commit, which the actions find again wherever the stash has moved to. FZX_SORT: recent
# (git's order) or branch (the one each was made on)
git::source_stash() {
  local keyed="" out
  [[ "${FZX_SORT:-recent}" == branch ]] && keyed=1
  git::kept out stash list --no-show-signature --format=$'%gd\t%ct\t%cs\t%H\t%s' || return
  git::dates
  fzx::header_print 1 "$([[ -n "$keyed" ]] && echo MESSAGE || echo DATE)" STASH 9 0 \
    "${GIT_DATE_HEAD[@]}" MESSAGE 0 0
  LC_ALL=C.UTF-8 awk -F'\t' -v keyed="$keyed" "${GIT_DATE_VARS[@]}" "$FZX_AWK_AGE$FZX_AWK_DATE$FZX_HEADER_AWK$FZX_AWK_CELLS$GIT_AWK_CELLS"'
      { s = substr($0, length($1 $2 $3 $4) + 5); gsub(/\t/, " ", s)
        b = s; sub(/^(WIP on|On) /, "", b); sub(/: .*/, "", b)
        printf "%s%s\t%s %s%s\t%s\n", keyed ? "k" tolower(b) "\t" : "", $1, cell("'"${FZX_COLORS[white]:-38;5;255}"'", $1, 9, 0),
          date_cell(dimc, $2, $3, !keyed), keyed ? cell("0", s, 0, 1) : s, $4 }' "$out" |
    git::by_key "$keyed" | git::emoji | fzx::or_note 1 "no stashes"
  rm -f -- "$out"
}

# FZX_SORT: recent (newest first, default) or version (the highest first: v1.10 over v1.9)
git::source_tags() {
  # creatordate: the tagger's date for annotated tags, the commit's for lightweight ones
  # (made in the same second, as a push of several makes them: the highest version first)
  local by_ref=(--sort=-version:refname --sort=-creatordate) by=DATE
  [[ "${FZX_SORT:-recent}" == version ]] && by_ref=(--sort=-version:refname) by=TAG
  git::dates
  fzx::header_print 1 "$by" TAG 24 0 "${GIT_DATE_HEAD[@]}" SUBJECT 0 0
  git::g for-each-ref "${by_ref[@]}" refs/tags \
    --format=$'%(refname:lstrip=2)\t%(creatordate:unix)\t%(creatordate:short)\t%(objecttype)\t%(subject)' |
    LC_ALL=C.UTF-8 awk -F'\t' "${GIT_DATE_VARS[@]}" "$FZX_AWK_AGE$FZX_AWK_DATE$FZX_HEADER_AWK$FZX_AWK_CELLS$GIT_AWK_CELLS"'
      { kind = $4 == "tag" ? "" : "\033[" dimc "mlightweight\033[0m "
        printf "%s\t%s %s%s%s\n", $1, cell("'"${FZX_COLORS[name]:-1;38;5;117}"'", $1, 24, sort == "version"),
          date_cell("32", $2, $3, sort != "version"), kind, $5 }' | git::emoji | fzx::or_note 1 "no tags"
  return "${PIPESTATUS[0]}"
}

# reflog of HEAD, or of --rev REF: when it moved and what moved it. FZX_SORT: recent (newest first, as the reflog is) or
# action (commit, checkout, rebase, ...)
git::source_reflog() {
  local keyed=""
  [[ "${FZX_SORT:-recent}" == action ]] && keyed=1
  git::has_commits HASH ENTRY DATE ACTION || return 0
  git::dates
  # --date puts the time of the move in the selector (HEAD@{TIME DAY}), in place of its number, which is the line's;
  # a REF@{N} keeps the numbers, and has only its commits' times
  git::g reflog show --max-count="${FZX_GIT_LOG_LIMIT:-1000}" --color=always --no-show-signature --date='format:%s %Y-%m-%d' \
    --format=$'%H\t%ct\t%cs\t%h\t%gd\t%gs' "${GIT_REV:-HEAD}" -- |
    # the fourth field tells apart the entries of one commit: which of them it is, from the oldest
    LC_ALL=C.UTF-8 awk -F '\t' -v keyed="$keyed" "${GIT_DATE_VARS[@]}" "$FZX_AWK_AGE$FZX_AWK_DATE$FZX_HEADER_AWK$FZX_AWK_CELLS$GIT_AWK_CELLS"'
      { id[NR] = $1; at[NR] = $2; day[NR] = $3; hash[NR] = $4; sel = $5
        text[NR] = substr($0, length($1 $2 $3 $4 $5) + 6)
        if (match(sel, /@[{][0-9]+ [0-9-]+[}]$/)) {
          split(substr(sel, RSTART + 2, RLENGTH - 3), when, " "); at[NR] = when[1]; day[NR] = when[2]
          sel = substr(sel, 1, RSTART) "{" (NR - 1) "}"
        }
        name[NR] = sel
        if (length(sel) > sw) sw = length(sel)
        if (length($4) > hw) hw = length($4) }
      END {
        if (sw < 12) sw = 12
        if (hw < 7) hw = 7
        if (hon) print (keyed ? "\t" : "") "\t" hcell("HASH", hw, 0, 0) " " hcell("ENTRY", sw, 0, 0) " " date_head("DATE", !keyed) hcell("ACTION", 0, 0, keyed)
        for (i = NR; i > 0; i--) nth[i] = ++n[id[i]]
        for (i = 1; i <= NR; i++) {
          act = text[i]; sub(/[: ].*/, "", act); rest = substr(text[i], length(act) + 1)
          printf "%s%s\t%s %s %s%s%s\t\t%d\n", keyed ? "k" tolower(act) "\t" : "", id[i], cell("37", hash[i], hw, 0), cell("36", name[i], sw, 0),
            date_cell("32", at[i], day[i], !keyed), keyed ? cell("0", act, 0, 1) : act, rest, nth[i]
        }
      }' | git::by_key "$keyed" | git::emoji
  return "${PIPESTATUS[0]}"
}

# worktree list --porcelain: records of "key value" lines, a blank line after each. FZX_SORT: path (git's order, the main
# one first) or branch
git::source_worktrees() {
  local keyed=""
  [[ "${FZX_SORT:-path}" == branch ]] && keyed=1
  fzx::require header
  fzx::header_print 1 "$([[ -n "$keyed" ]] && echo BRANCH || echo PATH)" "" 1 0 PATH 50 0 BRANCH 0 0
  git::g worktree list --porcelain |
    LC_ALL=C.UTF-8 awk -v top="$GIT_TOP" -v home="$HOME" -v keyed="$keyed" -v hl="${FZX_COLORS[sorted]:-4}" \
      -v dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" "$FZX_AWK_CELLS"'
      function flush(  on) {
        if (path == "") return
        shown = path; if (index(shown, home "/") == 1) shown = "~" substr(shown, length(home) + 1)
        cur = path == top ? "\033[32m*\033[0m" : " "; on = keyed ? ";" hl : ""
        ref = bare ? dim "bare\033[0m" : branch != "" ? "\033[32" on "m" branch "\033[0m" : dim "detached\033[0m"
        pad = sprintf("%" (50 > cells(shown) ? 50 - cells(shown) : 0) "s", "")
        if (!keyed) shown = "\033[" hl "m" shown "\033[0m"
        printf "%s%s\t%s %s%s %s \033['"${FZX_COLORS[text]:-38;5;252}"'m%s\033[0m%s\n", keyed ? (branch == "" ? "2" : "1" tolower(branch)) "\t" : "",
          path, cur, shown, pad, ref, substr(head, 1, 8), flags
        path = ""; branch = ""; head = ""; bare = 0; flags = ""
      }
      /^worktree / { flush(); path = substr($0, 10); next }
      /^HEAD / { head = $2; next }
      /^branch / { branch = $2; sub(/^refs\/heads\//, "", branch); next }
      /^bare$/ { bare = 1; next }
      /^(locked|prunable)/ { flags = flags " \033['"${FZX_COLORS[bad]:-38;5;203}"'m" $1 "\033[0m"; next }
      END { flush() }' | git::by_key "$keyed"
  return "${PIPESTATUS[0]}"
}

# remotes: the address (without its password), its branches here, when it last brought something (its newest ref's
# reflog; with one remote the last fetch, which may have found nothing), and the branch checked out against the remote's of
# the same name
git::source_remotes() {
  local name url dir branch n at now ahead behind to logs=() names=()
  mapfile -t names < <(git::g remote)
  fzx::require header remote
  fzx::header_print 1 "" REMOTE 16 0 URL 50 0 BRANCHES 8 1 FETCHED 7 1 "THIS BRANCH" 0 0
  ((${#names[@]})) || { fzx::note_row 1 "no remotes"; return 0; }
  # shared by linked work trees, unlike FETCH_HEAD
  dir="$(git::g rev-parse --path-format=absolute --git-common-dir)" || return
  branch="$(git::g symbolic-ref --quiet --short HEAD 2> /dev/null)" || branch=""
  printf -v now '%(%s)T' -1
  for name in "${names[@]}"; do
    url="$(git::g remote get-url -- "$name" 2> /dev/null)" || url=""
    fzx::remote_shown "$url" url
    n="$(git::g for-each-ref --format='%(refname)' "refs/remotes/$name" | grep -vc '/HEAD$')"
    logs=()
    mapfile -t logs < <(find "$dir/logs/refs/remotes/$name" -type f 2> /dev/null)
    ((${#names[@]} == 1)) && logs+=("$(git::g rev-parse --path-format=absolute --git-path FETCH_HEAD)")
    at="$(stat -c %Y -- "${logs[@]}" 2> /dev/null | sort -rn | head -n 1)"
    to=""
    if [[ -n "$branch" ]] && read -r ahead behind < <(git::g rev-list --left-right --count "HEAD...refs/remotes/$name/$branch" -- 2> /dev/null); then
      to="↑$ahead ↓$behind"
    fi
    printf '%s\037%s\037%s\037%s\037%s\n' "$name" "$url" "$n" "$at" "$to"
  done | LC_ALL=C.UTF-8 awk -F'\037' -v now="$now" -v d="${FZX_COLORS[dim]:-38;5;244}" "$FZX_AWK_AGE$FZX_AWK_CELLS"'
    function c(code, s) { return "\033[" code "m" s "\033[0m" }
    { gsub(/\t/, " ")
      printf "%s\t%s %s %8s %s %s\n", $1, c("31", cell_pad($1, 16)), cell_pad($2, 50), $3, c(d, sprintf("%7s", $4 == "" ? "never" : age_short(now - $4))), c("36", $5) }'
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
  {
    if [[ -n "$base" ]]; then
      git::g diff -M --name-status -z "$base" "$GIT_REV" --
    else
      git::g diff-tree --root -r -M --no-commit-id --name-status -z "$GIT_REV" --
    fi
    git::stash_untracked "$GIT_REV" && git::g diff-tree --root -r --no-commit-id --name-status -z "$GIT_REV^3" --
  } | git::name_status_rows | fzx::or_note -h "${FZX_SORT_HEADER:-0}" 1 "the commit changes no files"
}

# git::stash_untracked <commit>: it is a stash made with untracked files, which are its third parent: a commit of their own
git::stash_untracked() { [[ "$(git::g log -1 --format=%P%s "$1^3" -- 2> /dev/null)" == "untracked files on "* ]]; }

# git::name_status_rows: `--name-status -z` on stdin -> "ABSPATH<TAB>display<TAB>ORIG" rows: the change's letter
# and icon, the path, a rename's or copy's original path after it (ORIG, the third field, empty otherwise)
git::name_status_rows() {
  local st path orig icon key="" keyed="" clr="" pclr="" rst=""
  fzx::require icons
  if [[ "${FZX_SORT:-path}" == state ]]; then keyed=1 clr=";${FZX_COLORS[sorted]:-4}"; else pclr=$'\e['"${FZX_COLORS[sorted]:-4}m" rst=$'\e[0m'; fi
  git::status_icon 'M ' icon
  git::file_header "$((1 + (${#icon} ? 2 : 0)))"
  while IFS= read -r -d '' st; do
    orig=""
    if [[ "$st" == R* || "$st" == C* ]]; then
      IFS= read -r -d '' orig
    fi
    IFS= read -r -d '' path
    st="${st:0:1}"
    [[ "$st" == T ]] && st=M
    git::status_icon "$st " icon
    git::_unlistable "$path$orig" "$path" "$st" && continue
    [[ -n "$keyed" ]] && key="$st"$'\t'
    printf '%s%s/%s\t\e[32%sm%s\e[0m %s%s%s%s%s\t%s\n' "$key" "$GIT_TOP" "$path" "$clr" "$st" "$icon" "$pclr" "$path" "$rst" \
      "${orig:+ $'\e['"${FZX_COLORS[dim]:-38;5;244}m"<- $orig$'\e[0m'}" "$orig"
  done | git::by_key "$keyed"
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
    }' | fzx::or_note 1 "no tracked files"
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
  git::g diff -M --name-status -z "${range[@]}" -- | git::name_status_rows |
    fzx::or_note -h "${FZX_SORT_HEADER:-0}" 1 "$( ((${#range[@]})) && echo "no differences" || echo "no unstaged changes")"
  return "${PIPESTATUS[0]}"
}

# git::source_grep: tracked files holding $FZF_QUERY (fzf exports it to the reload it runs as you type): "absolute
# path<TAB>line<TAB>display", at --rev when given. An uppercase letter in it makes it case-sensitive
git::source_grep() {
  local term="${FZF_QUERY:-}" args=(grep -z -n -I -E --no-column --full-name --color=never) dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" rst=$'\e[0m'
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
  local out
  local args=(-c core.quotePath=false clean -n -d) red=$'\e[31m' rst=$'\e[0m'
  git::clean_allowed || return 0
  [[ " ${FZX_TOGGLES:-} " == *" ignored "* ]] && args+=(-x)
  [[ -n "${NO_COLOR:+x}" ]] && red="" rst=""
  # its messages in English; a name with a quote or a backslash comes quoted (one with a tab or a newline, which no
  # row can hold, stays so)
  LC_ALL=C git::kept out "${args[@]}" || return
  awk -v top="$GIT_TOP/" -v red="$red" -v rst="$rst" '
    function unquoted(p,   t) {
      if (p !~ /^".*"$/) return p
      t = substr(p, 2, length(p) - 2); gsub(/\\\\/, "\001", t)
      if (t ~ /\\[^"]/) return p
      gsub(/\\"/, "\"", t); gsub(/\001/, "\\", t)
      return t
    }
    /^Would remove / { p = unquoted(substr($0, 14)); id = p; sub(/\/$/, "", id); printf "%s%s\t%s??%s %s\n", top, id, red, rst, p }' "$out" |
    fzx::or_note 1 "nothing to clean: no untracked files$([[ " ${FZX_TOGGLES:-} " == *" ignored "* ]] || printf ' (the ignored ones are left out)')"
  rm -f -- "$out"
}

# git::clean_path <absolute path> <var>: the file a row of the clean mode stands for: a name with a tab or a newline is
# in its row as git quotes it
git::clean_path() {
  local _rel="${1#"$GIT_TOP"/}"
  printf -v "$2" '%s' "$1"
  [[ "$_rel" == \"*\\*\" && ! -e "$1" && ! -L "$1" ]] || return 0
  _rel="${_rel:1:-1}"
  _rel="${_rel@E}"
  printf -v "$2" '%s' "$GIT_TOP/${_rel%/}"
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
  # reading takes no lock: a list stopped half way would leave .git/index.lock behind
  local -x GIT_OPTIONAL_LOCKS=0
  case "${FZX_MODE:-status}" in
    status) git::source_status ;;
    log) git::plain 2 git::source_log ;;
    branches) git::plain 2 git::source_branches ;;
    tags) git::plain 2 git::source_tags ;;
    stash) git::plain 2 git::source_stash ;;
    reflog) git::plain 2 git::source_reflog ;;
    worktrees) git::plain 2 git::source_worktrees ;;
    remotes) git::plain 2 git::source_remotes ;;
    grep) git::plain 3 git::source_grep ;;
    clean) git::source_clean ;;
    commit) git::source_commit ;;
    diff) git::source_diff ;;
    blame) git::source_blame ;;
    templates)
      ((!GIT_BARE)) || { printf 'git: a bare repository has no .gitignore\n' >&2; return 2; }
      git::plain 2 git::source_templates
      ;;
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

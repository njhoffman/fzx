#!/usr/bin/env bash
# todos source: the items of TODO.md files in the format Claude Code keeps (`- [ ] **Title.** (pN)
# [category] text`, `## N. Section` headings, continuation lines indented), the format todo-status reads.
# Rows are "id<TAB>display<TAB>line<TAB>title": id is "file\x1fstart line\x1ftitle" (the done action checks
# the title is still on that line), line the printable "TODO.md:LINE ☐  (Pn) [category] Title" and title
# the plain title.
# Modes: here (the nearest TODO.md in this format, up through the parents to ~), one per TODO.md below its
# project, named for its directory (todos::children: ~/.shell's scripts/tools/test-progress; only in a project,
# todos::in_project), all (the TODO.md
# at the top of every repository under ghq, under FZX_TODOS_ROOTS and directly under ~, the ones the
# dotbare repository tracks, plus FZX_TODOS_FILES). Toggle done: completed
# items too, with those moved to a TODO.done.md beside a file (todos::archives). Sort: urgency (open first, overdue, priority, due date, file order), updated (open, then
# finished since boot, then done; each most recently changed first: todos::updated) or file (file order, a TODO.done.md last).

# todos::fits <file>: a TODO.md in this format (at least one checkbox item; a short one can do without "## " headings)
todos::fits() {
  [[ -r "$1" ]] && awk '/^- \[[ xX~]\] / { i = 1; exit } END { exit !i }' "$1"
}

# todos::here [dir]: the nearest TODO.md in this format from <dir> (default: the current directory) up
# through its parents to ~ (outside ~, to /); files in another format are passed over. todo-status stops at the
# project's top instead: the session hook must not take a parent's list for a project without one
todos::here() {
  local dir top home
  dir="$(cd -- "${1:-.}" 2> /dev/null && pwd -P)" || return 1
  home="$(cd -- "$HOME" 2> /dev/null && pwd -P)" || home=""
  if [[ -n "$home" && ("$dir" == "$home" || "$dir" == "$home"/*) ]]; then top="$home"; else top=/; fi
  while :; do
    todos::fits "$dir/TODO.md" && { printf '%s\n' "$dir/TODO.md"; return; }
    [[ "$dir" == "$top" || "$dir" == / ]] && return 1
    dir="${dir%/*}"
    dir="${dir:-/}"
  done
}

# todos::dotbare: the TODO.md files the dotbare repository tracks (FZX_TODOS_DOTBARE_DIR, its work tree
# FZX_TODOS_DOTBARE_TREE: config directories such as ~/.config/tmux), as paths
todos::dotbare() {
  local dir="${FZX_TODOS_DOTBARE_DIR-${DOTBARE_DIR:-$HOME/.cfg}}" tree="${FZX_TODOS_DOTBARE_TREE:-${DOTBARE_TREE:-$HOME}}"
  [[ -n "$dir" && -d "$dir" ]] || return 0
  command git --git-dir="$dir" --work-tree="$tree" -C "$tree" -c core.quotePath=false ls-files -- 'TODO.md' ':(glob)**/TODO.md' 2> /dev/null |
    while IFS= read -r f; do printf '%s/%s\n' "$tree" "$f"; done
}

# todos::home_repos: the top-level TODO.md of git repositories directly under ~ (~/.shell, ~/notes),
# with FZX_TODOS_HOME_REPOS=1
todos::home_repos() {
  local d
  [[ "${FZX_TODOS_HOME_REPOS:-1}" == 1 ]] || return 0
  for d in "$HOME"/*/ "$HOME"/.*/; do
    d="${d%/}"
    [[ "${d##*/}" == . || "${d##*/}" == .. ]] && continue
    [[ -e "$d/.git" && -f "$d/TODO.md" ]] && printf '%s\n' "$d/TODO.md"
  done
  return 0
}

# todos::tree_root [dir]: the directory the child modes are found below: the here mode's TODO.md's, else the top of the
# git repository <dir> is in, else <dir> itself
todos::tree_root() {
  local f dir
  if f="$(todos::here "${1:-}")"; then
    printf '%s\n' "${f%/TODO.md}"
    return
  fi
  dir="$(cd -- "${1:-.}" 2> /dev/null && pwd -P)" || return 1
  command git -C "$dir" rev-parse --show-toplevel 2> /dev/null || printf '%s\n' "$dir"
}

# todos::tree [dir]: every TODO.md under that directory, its own first: in a git repository the ones
# it tracks or would (git ls-files: .gitignore'd trees such as node_modules skipped, no walk), else a walk
# FZX_TODOS_TREE_DEPTH directories deep (default 4) past hidden directories and node_modules: fd's (parallel,
# .gitignore'd trees skipped; from ~ a tenth of find's time) when installed
todos::tree() {
  local root fd
  root="$(todos::tree_root "${1:-}")" || return 0
  [[ -f "$root/TODO.md" ]] && printf '%s\n' "$root/TODO.md"
  if [[ -e "$root/.git" ]]; then
    command git -C "$root" -c core.quotePath=false ls-files --cached --others --exclude-standard -- ':(glob)*/**/TODO.md' 2> /dev/null |
      awk -v root="$root" 'NF { print root "/" $0 }'
  elif fd="$(type -P fd || type -P fdfind)"; then
    "$fd" -L -t f -g TODO.md --min-depth 2 --max-depth "${FZX_TODOS_TREE_DEPTH:-4}" -E node_modules --absolute-path \
      . "$root" 2> /dev/null
  else
    find -L "$root" -maxdepth "${FZX_TODOS_TREE_DEPTH:-4}" \( -name '.?*' -o -name node_modules \) -prune \
      -o -name TODO.md -type f -print 2> /dev/null
  fi
}

# todos::in_project [dir]: <dir> (default: the current directory) is a project, whose TODO.md files below are worth a
# mode each: it holds a TODO.md, CLAUDE.md or VERSION itself, or is in a git repository other than the dotbare one
# (its git directory FZX_TODOS_DOTBARE_DIR). Not ~ or ~/.config, where they would be every project's
todos::in_project() {
  local dir git bare="${FZX_TODOS_DOTBARE_DIR-${DOTBARE_DIR:-$HOME/.cfg}}"
  dir="$(cd -- "${1:-.}" 2> /dev/null && pwd -P)" || return 1
  [[ -f "$dir/TODO.md" || -f "$dir/CLAUDE.md" || -f "$dir/VERSION" ]] && return 0
  git="$(command git -C "$dir" rev-parse --absolute-git-dir 2> /dev/null)" || return 1
  [[ -z "$bare" || ! "$git" -ef "$bare" ]]
}

# todos::children [dir]: "mode<TAB>file" for each TODO.md below the project (todos::tree, its own left out), none when
# <dir> is not in one (todos::in_project): the mode
# is named for the file's directory (spaces, colons and commas as -); a name taken (here, all, an earlier one) gets
# its parent directory's name in front, then a number
todos::children() {
  local root f d name base n
  local -A taken=([here]=1 [all]=1)
  todos::in_project "${1:-}" || return 0
  root="$(todos::tree_root "${1:-}")" || return 0
  while IFS= read -r f; do
    d="${f%/TODO.md}"
    [[ "$d" == "$root" || -z "$d" ]] && continue
    base="${d##*/}"
    name="${base//[ :,]/-}"
    if [[ -n "${taken[$name]:-}" ]]; then
      d="${d%/*}"
      name="${d##*/}-$name"
      name="${name//[ :,]/-}"
    fi
    base="$name" n=2
    while [[ -n "${taken[$name]:-}" ]]; do name="$base-$((n++))"; done
    taken[$name]=1
    printf '%s\t%s\n' "$name" "$f"
  done < <(todos::tree "${1:-}" | awk 'NF && !seen[$0]++')
}

# todos::files: every TODO.md the mode covers, resolved and deduplicated
todos::files() {
  local root dir
  case "${FZX_MODE:-here}" in
    here) todos::here "${TODOS_DIR:-}" ;;
    all)
      {
        command -v ghq > /dev/null && command ghq list -p 2> /dev/null | while IFS= read -r dir; do
          [[ -f "$dir/TODO.md" ]] && printf '%s\n' "$dir/TODO.md"
        done
        for root in "${FZX_TODOS_ROOTS[@]}"; do
          [[ -d "$root" ]] && find -L "$root" -mindepth 2 -maxdepth 4 -name TODO.md -path '*/TODO.md' 2> /dev/null
        done
        todos::dotbare
        todos::home_repos
        printf '%s\n' "${FZX_TODOS_FILES[@]}"
        # no empty lines for realpath: uutils' (Ubuntu's coreutils) refuses the whole call over one
      } | awk 'NF' | xargs -r -d '\n' realpath -e -- 2> /dev/null | awk '!seen[$0]++'
      ;;
    # a child mode: its own TODO.md
    *) todos::children "${TODOS_DIR:-}" | awk -F'\t' -v m="${FZX_MODE}" '$1 == m { print $2; exit }' ;;
  esac
}

# todos::archives <files...>: the TODO.done.md beside each, where there is one: the finished items that ~/.shell's
# `todo-status --rotate` moved there two weeks after they were done, under the same sections
todos::archives() {
  local f
  for f in "$@"; do [[ -f "${f%/*}/TODO.done.md" ]] && printf '%s\n' "${f%/*}/TODO.done.md"; done
  return 0
}

# todos::archived <file>: the file is such an archive, which no action edits
todos::archived() { [[ "${1##*/}" == TODO.done.md ]]; }

# todos::parse [--with-file] <file>...: "start<TAB>end<TAB>section<TAB>title<TAB>due<TAB>overdue<TAB>priority<TAB>
# category<TAB>done<TAB>wip<TAB>added<TAB>doneat" per item (todo-status -l's fields minus the checkbox, then whether
# it is being worked on: "- [~]", open, its "(added YYYY-MM-DD)" day and, done, its "(done YYYY-MM-DD HH:MM)"
# time); completed items only with the done toggle or --all. --with-file: the file first on each row. One awk
# for all the files (all mode lists dozens: a process each was most of its load time)
todos::parse() {
  local withfile="" today="${TODO_TODAY:-}" all=""
  [[ " ${FZX_TOGGLES:-} " == *" done "* ]] && all=1
  while [[ "${1:-}" == --with-file || "${1:-}" == --all ]]; do
    if [[ "$1" == --all ]]; then all=1; else withfile=1; fi
    shift
  done
  (($#)) || return 0
  [[ -n "$today" ]] || printf -v today '%(%F)T' -1
  awk -v today="$today" -v withfile="$withfile" -v all="$all" '
    BEGIN { ncat = split("bug feature refactor docs test chore perf", cats, " ") }
    # a file with CRLF line ends: the CR is no part of a title, a section or a category
    { sub(/\r$/, "") }
    # each file starts afresh: no open item, fence, sections or categories carried from the one before
    FNR == 1 {
      flush(); cur = FILENAME; nsec = 0; head = ""; top = ""; fence = ""
      delete iscat; for (i = 1; i <= ncat; i++) iscat[cats[i]] = 1
      if (cur ~ /(^|\/)TODO\.done\.md$/) beside(cur)
    }
    # beside(f): an archive has no Categories line of its own: the one of the TODO.md beside it
    function beside(f,  l, a, k, m) {
      sub(/done\.md$/, "md", f)
      while ((getline l < f) > 0) {
        sub(/\r$/, "", l)
        if (l ~ /^## /) break
        if (l ~ /^Categories:/) { m = split(l, a, " "); for (k = 2; k <= m; k++) iscat[a[k]] = 1; break }
      }
      close(f)
    }
    function category(t,  w) {
      while (match(t, /\[[a-z][a-z0-9-]*\]/)) {
        w = substr(t, RSTART + 1, RLENGTH - 2)
        if (w in iscat) return w
        t = substr(t, RSTART + RLENGTH)
      }
      return ""
    }
    # nocat(t): t without the category tag category() finds (the row shows it in its own column)
    function nocat(t,  c, k) {
      c = category(t)
      if (c == "" || !(k = index(t, "[" c "]"))) return t
      return substr(t, 1, k - 1) substr(t, k + length(c) + 2)
    }
    function title(t) {
      if (match(t, /^\*\*([^*]|\*[^*])+\*\*/)) t = substr(t, 3, RLENGTH - 4)
      else t = nocat(t)
      sub(/ *\(p[123]\) */, " ", t); sub(/ *\(added [0-9-]+\) */, " ", t); sub(/ *\(done [0-9-]+[ 0-9:]*\) */, " ", t); sub(/^ +/, "", t); sub(/ +$/, "", t); sub(/\.$/, "", t)
      return t
    }
    function flush(  due, prio, cat, added, doneat) {
      if (item == "") return
      prio = match(body, /\(p[123]\)/) ? substr(body, RSTART + 2, 1) + 0 : 2
      cat = category(body)
      due = match(body, /\(due [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]\)/) ? substr(body, RSTART + 5, 10) : ""
      added = match(body, /\(added [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]\)/) ? substr(body, RSTART + 7, 10) : ""
      doneat = ""
      if (isdone && match(body, /\(done [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]( [0-9][0-9]:[0-9][0-9])?\)/)) doneat = substr(body, RSTART + 6, RLENGTH - 7)
      gsub(/\t/, " ", item)
      if (withfile) printf "%s\t", cur
      printf "%d\t%d\t%s\t%s\t%s\t%d\t%d\t%s\t%d\t%d\t%s\t%s\n", start, end, head, item, due, (due != "" && due < today && !isdone), prio, cat, isdone, wip, added, doneat
      item = ""
    }
    !nsec && /^Categories:/ { for (i = 2; i <= NF; i++) iscat[$i] = 1; next }
    /^ ? ? ?(```+|~~~+)/ {
      if (item != "" && $0 ~ /^[ \t]/) { body = body " " $0; end = FNR } else flush()
      marker = $0; sub(/^ */, "", marker); rest = marker; sub(/^`+|^~+/, "", rest)
      size = length(marker) - length(rest); char = substr(marker, 1, 1)
      if (fence == "") { fence = char; fence_size = size }
      else if (char == fence && size >= fence_size && rest ~ /^[ \t]*$/) fence = ""
      next
    }
    fence != "" { if (item != "") { body = body " " $0; if (NF) end = FNR }; next }
    /^## / { flush(); nsec++; head = substr($0, 4); gsub(/\t/, " ", head); top = head; next }
    # under "## Completed", the "### <section> (completed DATE)" blocks: their items go by that section
    /^### / && top ~ /^Completed/ { flush(); head = substr($0, 5); gsub(/\t/, " ", head); sub(/ *\(completed [0-9-]+\) *$/, "", head); next }
    /^- \[[ ~]\] / { flush(); isdone = 0; wip = ($0 ~ /^- \[~\]/); item = title(substr($0, 7)); body = $0; start = end = FNR; next }
    /^- \[[xX]\] / { flush(); if (all) { isdone = 1; wip = 0; item = title(substr($0, 7)); body = $0; start = end = FNR }; next }
    /^[ \t]/ { if (item != "") { body = body " " $0; if (NF) end = FNR }; next }
    /^[^ \t]/ { flush() }
    END { flush() }' "$@"
}

# for awk: fences(), on every line: `fence` is the character of the code block the line is in, "" outside one. A block
# ends at a fence of its own character at least as long, with nothing after it (as in todos::parse)
# shellcheck disable=SC2016,SC2034  # awk; read by actions.sh
TODOS_AWK_FENCE='
  function fences(  m, rest, size, char) {
    if ($0 !~ /^ ? ? ?(```+|~~~+)/) return
    m = $0; sub(/^ */, "", m); rest = m; sub(/^`+|^~+/, "", rest); size = length(m) - length(rest); char = substr(m, 1, 1)
    if (fence == "") { fence = char; fence_size = size }
    else if (char == fence && size >= fence_size && rest ~ /^[ \t]*$/) fence = ""
  }
'

# todos::_git_dirs <file> <gitdir var> <common dir var> <path var>: the repository a file is in, by the nearest
# .git up (a directory, or a file naming one: a worktree), else the dotbare one when the file is under its work
# tree; and the file's path in it. No process: todos::pushed runs it for every file on every load
todos::_git_dirs() {
  local _f="$1" _dir="${1%/*}" _g="" _top="" _l
  while [[ -n "$_dir" ]]; do
    if [[ -d "$_dir/.git" ]]; then
      _g="$_dir/.git" _top="$_dir"
      break
    elif [[ -f "$_dir/.git" ]]; then
      IFS= read -r _l < "$_dir/.git" || _l=""
      _l="${_l#gitdir: }"
      [[ "$_l" == /* ]] || _l="$_dir/$_l"
      _g="$_l" _top="$_dir"
      break
    fi
    _dir="${_dir%/*}"
  done
  if [[ -z "$_g" ]]; then
    local _cfg="${FZX_TODOS_DOTBARE_DIR-${DOTBARE_DIR:-$HOME/.cfg}}" _tree="${FZX_TODOS_DOTBARE_TREE:-${DOTBARE_TREE:-$HOME}}"
    [[ -n "$_cfg" && -d "$_cfg" && "$_f" == "$_tree"/* ]] || return 1
    _g="$_cfg" _top="$_tree"
  fi
  printf -v "$2" '%s' "$_g"
  # a worktree keeps its refs and config in the main repository's directory
  if [[ -f "$_g/commondir" ]]; then
    IFS= read -r _l < "$_g/commondir" || _l=""
    [[ "$_l" == /* ]] || _l="$_g/$_l"
    printf -v "$3" '%s' "$_l"
  else
    printf -v "$3" '%s' "$_g"
  fi
  printf -v "$4" '%s' "${_f#"$_top"/}"
}

# todos::_upstream <gitdir> <common dir> <commit var> <ref file var>: the current branch's upstream commit, from
# HEAD, the config's [branch "NAME"] remote and merge, and the ref (its loose file, else packed-refs, which goes
# in <ref file var> for the watcher); fails without one (a detached HEAD, a branch with no upstream). No process
todos::_upstream() {
  local _head _branch _l _k _v _sec="" _remote="" _merge="" _ref _sha="" _h
  [[ -f "$1/HEAD" ]] && IFS= read -r _head < "$1/HEAD" || return 1
  [[ "$_head" == "ref: refs/heads/"* ]] || return 1
  _branch="${_head#ref: refs/heads/}"
  [[ -r "$2/config" ]] || return 1
  while IFS= read -r _l || [[ -n "$_l" ]]; do
    _l="${_l#"${_l%%[![:space:]]*}"}"
    if [[ "$_l" == '['* ]]; then
      _sec="$_l"
      continue
    fi
    [[ "$_sec" == "[branch \"$_branch\"]" && "$_l" == *=* ]] || continue
    _k="${_l%%=*}" _v="${_l#*=}"
    _k="${_k%"${_k##*[![:space:]]}"}" _v="${_v#"${_v%%[![:space:]]*}"}"
    _v="${_v%"${_v##*[![:space:]]}"}"
    case "${_k,,}" in
      remote) _remote="$_v" ;;
      merge) _merge="$_v" ;;
    esac
  done < "$2/config"
  [[ -n "$_remote" && "$_merge" == refs/heads/* ]] || return 1
  if [[ "$_remote" == . ]]; then _ref="$_merge"; else _ref="refs/remotes/$_remote/${_merge#refs/heads/}"; fi
  if [[ -f "$2/$_ref" ]]; then
    IFS= read -r _sha < "$2/$_ref" || _sha=""
    printf -v "$4" '%s' "$2/$_ref"
  elif [[ -f "$2/packed-refs" ]]; then
    while read -r _l _h; do
      [[ "$_h" == "$_ref" ]] && { _sha="$_l"; break; }
    done < "$2/packed-refs"
    printf -v "$4" '%s' "$2/packed-refs"
  fi
  [[ "$_sha" =~ ^[0-9a-f]{40,64}$ ]] || return 1
  printf -v "$3" '%s' "$_sha"
}

# todos::pushed <files...>: "file\x1fcache" for each file whose repository has an upstream (dotbare's for the files
# it tracks), the cache holding that upstream commit, then the titles of the items ticked in the file there. A
# ticked item not among them is finished but not pushed. Files with no upstream, or not in it nor in HEAD
# (untracked), are left out: their ticked items are done. A cache is redone only when the upstream moves (a push,
# a fetch), or HEAD does for a file that was in neither: one git show then. TODOS_PUSHED_REFS: the ref files read, which the watcher follows
todos::pushed() {
  local dir="$FZX_CACHE_DIR/todos/pushed" f g c path sha ref cache have head
  TODOS_PUSHED_REFS=()
  mkdir -p "$dir" 2> /dev/null || return 0
  for f in "$@"; do
    todos::_git_dirs "$f" g c path || continue
    ref=""
    todos::_upstream "$g" "$c" sha ref || continue
    [[ -n "$ref" ]] && TODOS_PUSHED_REFS+=("$ref")
    cache="$dir/${f//\//%}"
    have=""
    [[ -f "$cache" ]] && IFS= read -r have < "$cache"
    # "none" is about HEAD too: asked again once a commit or a checkout moved it
    if [[ "$have" == "$sha none" ]]; then
      IFS= read -r head < "$g/HEAD" || head=""
      [[ "$g/HEAD" -nt "$cache" || "$c/${head#ref: }" -nt "$cache" ]] && have=""
    fi
    if [[ "$have" != "$sha" && "$have" != "$sha none" ]]; then
      todos::_pushed_cache "$g" "$path" "$sha" "$cache" || continue
      IFS= read -r have < "$cache" || have=""
    fi
    [[ "$have" == "$sha" ]] && printf '%s\037%s\n' "$f" "$cache"
  done
}

# todos::_pushed_cache <gitdir> <path> <commit> <cache>: todos::pushed's cache for one file: the commit, then the
# titles ticked in the file at it; "<commit> none" when the file is neither there nor in HEAD
todos::_pushed_cache() {
  local tmp out
  fzx::mktemp tmp || return 1
  if out="$(command git --git-dir="$1" show "$3:$2" 2> /dev/null)"; then
    { printf '%s\n' "$3"; printf '%s\n' "$out" | todos::parse --all /dev/stdin | awk -F'\t' '$9 == 1 { print $4 }'; } > "$tmp"
  elif command git --git-dir="$1" cat-file -e "HEAD:$2" 2> /dev/null; then
    # committed since the push: none of its ticks are pushed
    printf '%s\n' "$3" > "$tmp"
  else
    printf '%s none\n' "$3" > "$tmp"
  fi
  mv -f -- "$tmp" "$4"
}

# todos::unpushed <file> <title>: the item of that title in the file is ticked but not pushed (todos::pushed)
todos::unpushed() {
  local _e _c _t
  # (only pushed items are moved there)
  todos::archived "$1" && return 1
  _e="$(todos::pushed "$1")"
  [[ -n "$_e" ]] || return 1
  _c="${_e#*$'\037'}"
  { IFS= read -r _ && while IFS= read -r _t; do [[ "$_t" == "$2" ]] && return 1; done; } < "$_c"
  return 0
}

# todos::label <file> <var>: how a file is named in rows, into <var>: TODO.md (TODO.done.md) in here mode, else its repository's
# name and the file's path in it (the nearest directory up with a .git, file or directory: no process per file;
# outside a repository, the file's own directory)
todos::label() {
  local _top="" _dir="${1%/*}"
  # one file (here, a child mode): TODO.md
  if [[ "${FZX_MODE:-here}" != all ]]; then
    if todos::archived "$1"; then printf -v "$2" 'TODO.done.md'; else printf -v "$2" 'TODO.md'; fi
    return
  fi
  while [[ -n "$_dir" ]]; do
    [[ -e "$_dir/.git" ]] && { _top="$_dir"; break; }
    _dir="${_dir%/*}"
  done
  _top="${_top:-${1%/*}}"
  printf -v "$2" '%s/%s' "${_top##*/}" "${1#"$_top"/}"
}

# todos::args <module args...>: TODOS_DIR from --dir DIR (the here mode's directory: the claude module's
# drill-down); --paste PANE and the query words are the opts hook's
todos::args() {
  TODOS_DIR=""
  while (($#)); do
    case "$1" in
      --dir) TODOS_DIR="${2:-}"; shift ;;
      --paste) shift ;;
    esac
    shift
  done
}

# todos::start_mode <mode> <var>: the mode a launch that names none starts in (lib/run.sh): all when
# here would find no TODO.md; not with --dir, which asks for that directory's
todos::start_mode() {
  local _m="$1"
  todos::args "${FZX_ARGS[@]}"
  [[ "$_m" == here && -z "$TODOS_DIR" ]] && ! todos::here > /dev/null && _m=all
  printf -v "$2" '%s' "$_m"
}

# todos::mode_titles: in the border title the here mode goes by its project: the name of the directory its TODO.md
# is in (~ for the home directory), with none of the one it is looked for from
todos::mode_titles() {
  local _f _d
  todos::args "${FZX_ARGS[@]}"
  if _f="$(todos::here "${TODOS_DIR:-}")"; then _d="${_f%/TODO.md}"; else _d="$(cd -- "${TODOS_DIR:-.}" 2> /dev/null && pwd -P)"; fi
  # (the home directory as todos::here writes it: resolved)
  if [[ -n "$_d" && "$_d" == "$(cd -- "$HOME" 2> /dev/null && pwd -P)" ]]; then _d="~"; fi
  _d="${_d##*/}"
  # shellcheck disable=SC2034  # read by lib/opts.sh
  [[ -z "$_d" ]] || FZX_MODE_TITLES['here']="$_d"
}

# todos::claims [FILE]: the claims on items (FZX_TODOS_CLAIMS list: file, title, session, pid, epoch, live|stale,
# active|queued: the item its session works on now, or one it has still to come to)
todos::claims() {
  [[ -n "${FZX_TODOS_CLAIMS:-}" ]] && command -v "$FZX_TODOS_CLAIMS" > /dev/null || return 0
  "$FZX_TODOS_CLAIMS" list ${1:+"$1"} 2> /dev/null
}

todos::source() {
  todos::_source "$@" | fzx::glyphs_plain 2
  return "${PIPESTATUS[0]}"
}

# the rows as they are; the source drops what misaligns a row from their display (titles are other people's text)
todos::_source() {
  local claims files=() showdone="" doneicon freshicon since sincestr dates
  fzx::date_style dates
  todos::args "$@"
  mapfile -t files < <(todos::files)
  # ticked items not pushed yet: listed with the open ones; their upstreams' ref files are watched too, so a push
  # turns them done
  local pushed
  pushed="$(todos::pushed "${files[@]}")"
  # with the done toggle, the finished items moved to a TODO.done.md too
  if [[ " ${FZX_TOGGLES:-} " == *" done "* ]]; then
    showdone=1
    mapfile -t -O "${#files[@]}" files < <(todos::archives "${files[@]}")
  fi
  todos::watch_start "${files[@]}" "${TODOS_PUSHED_REFS[@]}"
  claims="$(todos::claims "")"
  if [[ "${FZX_ICONS:-nerd}" == nerd ]]; then doneicon=$'\U000f0135' freshicon=$'\U000f0132'; else doneicon="☑" freshicon="☑"; fi
  doneicon="${FZX_TODOS_DONE_ICON:-$doneicon}" freshicon="${FZX_TODOS_FRESH_ICON:-$freshicon}"
  # the category column's icons: the icons toggle (on unless FZX_TOGGLES leaves it out) with Nerd Font icons
  local caticons="" k
  if [[ " ${FZX_TOGGLES-icons} " == *" icons "* && "${FZX_ICONS:-nerd}" == nerd ]]; then
    for k in "${!FZX_TODOS_CATEGORY_ICONS[@]}"; do caticons+="$k"$'\037'"${FZX_TODOS_CATEGORY_ICONS[$k]}"$'\n'; done
  fi
  # and its colors, FZX_COLORS[todos_category_<category>] ("*": todos_category, any other)
  local catcolors="*"$'\037'"${FZX_COLORS[todos_category]:-36}"$'\n'
  for k in "${!FZX_COLORS[@]}"; do
    [[ "$k" == todos_category_?* ]] && catcolors+="${k#todos_category_}"$'\037'"${FZX_COLORS[$k]}"$'\n'
  done
  # a done item finished since the system booted is recent (done 2): first among the done, drawn brighter
  todos::since since
  printf -v sincestr '%(%F %R)T' "$since"
  # per file, its label and its resolved path (claims name files resolved): "file\x1flabel\x1freal" lines
  local meta="" reals=() i label times=""
  if ((!${#files[@]})); then
    if [[ "${FZX_MODE:-here}" == all ]]; then
      fzx::note_row 1 "no TODO.md in ghq's repositories or FZX_TODOS_ROOTS"
    else
      fzx::note_row 1 "no TODO.md here or in a directory above"
    fi
    return 0
  fi
  # per file, its lines' last-change times (todos::updated), "file\x1fcache" lines: the updated sort's, and
  # when a done item without a (done ...) tag was ticked
  if [[ "${FZX_SORT:-urgency}" == updated ]]; then
    times="$(todos::updated "${files[@]}")"
  elif [[ -n "$showdone" ]]; then
    # only the files with such an item
    local untagged=()
    mapfile -t untagged < <(awk 'FNR == 1 { hit = 0 } !hit && /^- \[[xX]\]/ && !/\(done [0-9]/ { hit = 1; print FILENAME }' "${files[@]}")
    ((${#untagged[@]})) && times="$(todos::updated "${untagged[@]}")"
  fi
  [[ -n "$claims" ]] && mapfile -t reals < <(realpath -m -- "${files[@]}")
  for ((i = 0; i < ${#files[@]}; i++)); do
    todos::label "${files[i]}" label
    meta+="${files[i]}"$'\037'"$label"$'\037'"${reals[i]:-${files[i]}}"$'\n'
  done
  todos::parse --with-file --all "${files[@]}" |
    TODOS_META="$meta" TODOS_CLAIMS="$claims" awk -F'\t' -v OFS='\t' '
      BEGIN {
        # (from the environment: -v would read the backslashes in titles and paths)
        n = split(ENVIRON["TODOS_META"], a, "\n")
        for (i = 1; i <= n; i++) if (split(a[i], m, "\037") == 3) { label[m[1]] = m[2]; real[m[1]] = m[3] }
        # the titles of items whose claiming session is gone, by resolved file: wip 2 (left behind); the one a
        # running session works on now: wip 3 (in progress; its other [~] items are queued)
        n = split(ENVIRON["TODOS_CLAIMS"], a, "\n")
        for (i = 1; i <= n; i++) if (split(a[i], c, "\t") >= 6) {
          if (c[6] == "stale") gone[c[1] "\037" c[2]] = 1
          else if (c[7] == "active") now[c[1] "\037" c[2]] = 1
        }
      }
      {
        file = $1
        if ($11 == 1 && ((real[file] "\037" $5) in gone)) $11 = 2
        else if ($11 == 1 && ((real[file] "\037" $5) in now)) $11 = 3
        $1 = file OFS label[file]
        print
      }' | TODOS_PUSHED="$pushed" awk -F'\t' -v showdone="$showdone" -v order="${FZX_SORT:-urgency}" -v mode="${FZX_MODE:-here}" -v nocolor="${NO_COLOR:+x}" \
    -v doneicon="$doneicon" -v freshicon="$freshicon" -v freshcolor="${FZX_COLORS[todos_fresh]:-38;5;36}" -v donecolor="${FZX_COLORS[todos_done]:-2;32}" \
    -v wipicon="${FZX_TODOS_WIP_ICON:-◐}" -v wipcolor="${FZX_COLORS[todos_wip]:-38;5;221}" \
    -v staleicon="${FZX_TODOS_STALE_ICON:-◌}" -v stalecolor="${FZX_COLORS[todos_stale]:-2;38;5;221}" -v times="$times" \
    -v nowicon="${FZX_TODOS_ACTIVE_ICON:-▶}" -v nowcolor="${FZX_COLORS[todos_active]:-1;38;5;214}" \
    -v upicon="${FZX_TODOS_UNPUSHED_ICON:-●}" -v upcolor="${FZX_COLORS[todos_unpushed]:-38;5;78}" \
    -v p1color="${FZX_COLORS[todos_p1]:-1;31}" -v p2color="${FZX_COLORS[todos_p2]:-38;5;255}" \
    -v overcolor="${FZX_COLORS[todos_overdue]:-1;31}" -v duecolor="${FZX_COLORS[todos_due]:-38;5;255}" \
    -v projcolor="${FZX_COLORS[todos_project]:-34}" -v opencolor="${FZX_COLORS[todos_open]:-2;37}" \
    -v dates="$dates" -v now="$(todos::now)" -v datecolor="${FZX_COLORS[dim]:-38;5;244}" \
    -v since="$since" -v sincestr="$sincestr" -v caticons="$caticons" -v catcolors="$catcolors" "$FZX_AWK_AGE$FZX_AWK_DATE"'
    BEGIN {
      today = strftime("%Y-%m-%d", now)
      n = split(caticons, a, "\n")
      for (i = 1; i <= n; i++) if (split(a[i], m, "\037") == 2) caticon[m[1]] = m[2]
      n = split(catcolors, a, "\n")
      for (i = 1; i <= n; i++) if (split(a[i], m, "\037") == 2) catcolor[m[1]] = "\033[" m[2] "m"
      n = split(times, a, "\n")
      for (i = 1; i <= n; i++) if (split(a[i], m, "\037") == 2) cache[m[1]] = m[2]
      R = "\033[0m"; DIM = "\033[2m"; P1 = "\033[" p1color "m"; P2 = "\033[" p2color "m"; OVER = "\033[" overcolor "m"
      DUE = "\033[" duecolor "m"; PROJ = "\033[" projcolor "m"; OPEN = "\033[" opencolor "m"
      WIP = "\033[" wipcolor "m"; STALE = "\033[" stalecolor "m"; FRESH = "\033[" freshcolor "m"; DONE = "\033[" donecolor "m"
      UP = "\033[" upcolor "m"; NOW = "\033[" nowcolor "m"
      DATE = "\033[" datecolor "m"
      if (nocolor != "") R = DATE = DIM = P1 = P2 = OVER = DUE = PROJ = OPEN = WIP = STALE = FRESH = DONE = UP = NOW = ""
      # per file with an upstream, the cache of the titles ticked there (todos::pushed)
      n = split(ENVIRON["TODOS_PUSHED"], a, "\n")
      for (i = 1; i <= n; i++) if (split(a[i], m, "\037") == 2) pcache[m[1]] = m[2]
      if (nocolor != "") for (k in catcolor) catcolor[k] = ""
    }
    # pushedload(f): the titles ticked in f at its upstream (ticked[f, title]); haspush[f] when it has one
    function pushedload(f,  l, c, first) {
      if (f in ploaded) return
      ploaded[f] = 1
      if (!(f in pcache)) return
      c = pcache[f]; first = 1
      while ((getline l < c) > 0) { if (first) first = 0; else ticked[f, l] = 1 }
      close(c); haspush[f] = 1
    }
    # noon of a YYYY-MM-DD day (HH:MM of it, when given)
    function epoch(d, hm) { gsub(/-/, " ", d); sub(/:/, " ", hm); return mktime(d " " (hm == "" ? "12 00" : hm) " 00") }
    # a day alone is counted in calendar days ("today"), a time to the minute
    function day_text(day,  n) {
      n = int((epoch(day) - epoch(today)) / -86400 + 0.5)
      return dates == "date" ? day : n < 1 ? "today" : date_text(dates, n * 86400, day)
    }
    function time_text(t) { return date_text(dates, now - t, strftime("%Y-%m-%d", t)) }
    # the newest change to lines from..to of a file: its cache holds the stamp, then one epoch per line
    function changed(f, from, to,  l, n, t, best) {
      if (!(f in loaded)) {
        loaded[f] = 1; n = 0
        if (f in cache) { getline l < cache[f]; while ((getline l < cache[f]) > 0) at[f, ++n] = l + 0; close(cache[f]) }
      }
      best = 0
      for (l = from; l <= to; l++) if (((f, l) in at) && (t = at[f, l]) > best) best = t
      return best
    }
    {
      file = $1; label = $2; start = $3; section = $5; title = $6; due = $7; over = $8; prio = $9; cat = $10; done = $11; wip = $12
      doneat = $14
      # finished but not pushed: listed first with the open items, done toggle or not; other ticked items only with it
      up = 0
      if (done) { pushedload(file); up = (file in haspush) && !((file, title) in ticked) }
      if (done && !up && !showdone) next
      if (up) done = 0
      # recent: ticked since boot, by its (done ...) tag (a day alone: that whole day), else by when its checkbox line
      # last changed. Drawn as an open item is, but with its own bright box
      if (done) {
        if (since + 0 <= 0) done = 1
        else if (doneat != "") done = ((length(doneat) == 10 ? doneat " 23:59" : doneat) >= sincestr) ? 2 : 1
        else done = changed(file, start, start) >= since + 0 ? 2 : 1
      }
      fresh = done == 2; old = done == 1
      # the project column: the section heading up to its colon (without its number) in here mode, the
      # repository in all mode
      proj = (mode != "all") ? section : label; sub(/:.*/, "", proj); sub(/^[0-9]+\. +/, "", proj); sub(/\/TODO(\.done)?\.md$/, "", proj)
      if (length(proj) > 28) proj = substr(proj, 1, 27) "~"
      mark = old ? DIM "P" prio R : prio == 1 ? P1 "P1" R : prio == 3 ? DIM "P3" R : P2 "P2" R
      # the first column: done, being worked on ("- [~]", FZX_TODOS_WIP_ICON), left behind by a session that is
      # gone (FZX_TODOS_STALE_ICON), or open
      glyph = (done || up) ? "☑" : wip == 2 ? staleicon : wip ? wipicon : "☐"
      box = up ? UP upicon R : fresh ? FRESH freshicon R : old ? DONE doneicon R : wip == 3 ? NOW nowicon R : wip == 2 ? STALE glyph R : wip ? WIP glyph R : OPEN glyph R
      tag = due == "" ? "" : (over ? "  " OVER "[due " due ", OVERDUE]" R : "  " (old ? DIM : DUE) "[due " due "]" R)
      # a left-behind item is always "◌" here: pasted into Claude Code, the submit hook takes it over for the session
      line = label ":" start " " (wip == 2 ? "◌" : glyph) "  (P" prio ")" (cat == "" ? "" : " [" cat "]") " " title (due == "" ? "" : " [due " due "]")
      # whatever the order: finished but not pushed first, then the item in progress, the queued ones, the other
      # open items, the done since boot and the done (file order: the rest as they come)
      rank = up ? 0 : done ? (fresh ? 4 : 5) : wip == 3 ? 1 : wip == 1 ? 2 : 3
      if (order == "file") key = sprintf("%d %s %09d", (rank < 3 ? rank : file ~ /\/TODO\.done\.md$/ ? 4 : 3), file, start)
      else if (order == "updated") key = sprintf("%d %012d %s %09d", rank, 999999999999 - changed(file, start, $4), file, start)
      else key = sprintf("%d %d %d %s %s %09d", rank, !over, prio, (due == "" ? "9999-99-99" : due), file, start)
      # the id: file, line and title, \x1f-separated (titles can hold colons); done checks the title. The file
      # again: with the title (and which of that title it is), what --id-nth follows across a reload (the line moves as items are added)
      # held until the end: the category and project columns are as wide as their longest entry in this list
      c = (cat == "" ? "-" : (cat in caticon) ? caticon[cat] : ("*" in caticon) ? caticon["*"] : cat)
      if (length(c) > cw) cw = length(c)
      if (length(proj) > pw) pw = length(proj)
      # the date: the change the updated sort goes by, when it was done (an untagged tick: its line), else added
      when = ""
      if (dates != "off") {
        if (order == "updated" && (at_ = changed(file, start, $4)) > 0) when = time_text(at_)
        else if (doneat != "") when = length(doneat) > 10 ? time_text(epoch(substr(doneat, 1, 10), substr(doneat, 12))) : day_text(doneat)
        else if (done && (at_ = changed(file, start, start)) > 0) when = time_text(at_)
        else if ($13 != "") when = day_text($13)
      }
      if (length(when) > dw) dw = length(when)
      rows[++nrows] = key "\t" file "\037" start "\037" title "\t" box "  " mark "  " ((cat in catcolor) ? catcolor[cat] : catcolor["*"])
      cols[nrows, 1] = c; cols[nrows, 2] = proj; cols[nrows, 3] = when
      tails[nrows] = (old ? DIM title R : title) tag "\t" line "\t" title "\t" file "\t" ++same[file, title]
    }
    END {
      fmt = "%s%-" cw "s%s  %s%-" pw "s%s  %s%s\n"
      # no date column when they are off, or no item has one
      for (i = 1; i <= nrows; i++)
        printf fmt, rows[i], cols[i, 1], R, PROJ, cols[i, 2], R, dw ? sprintf("%s%-" dw "s%s  ", DATE, cols[i, 3], R) : "", tails[i]
    }' | sort -t $'\t' -k1,1 | cut -f2-
}

# todos::updated <files...>: "file\x1fcache" per file, the cache holding when each of its lines last changed:
# a "mtime size" stamp line (mtime to the nanosecond: an edit within the second that keeps the size), then an epoch per line. git blame (-w -M: whitespace, moved lines and added tags
# are not changes) gives the author time; lines not committed yet, and files outside git, take the file's mtime. A
# file whose own repository does not have it is looked up in the dotbare one. A cache is redone only when its
# file's stamp changes (a commit leaves the file as it was, and its uncommitted lines' mtime is about the
# commit's time); the files that need it are blamed in parallel (FZX_TODOS_BLAME_JOBS, default 8). A second cache
# (.base) holds the same for the file as it was last committed, so that an edit blames nothing further back
todos::updated() {
  local dir="$FZX_CACHE_DIR/todos/updated" f mtime size cache have pids=() jobs=0 max="${FZX_TODOS_BLAME_JOBS:-8}"
  mkdir -p "$dir" 2> /dev/null || return 0
  while IFS=$'\t' read -r f mtime size; do
    cache="$dir/${f//\//%}"
    have=""
    [[ -f "$cache" ]] && IFS= read -r have < "$cache"
    if [[ "$have" != "$mtime $size" ]]; then
      todos::_blame "$f" "$mtime" "$size" "$cache" &
      pids+=($!)
      ((++jobs >= max)) && { wait -n "${pids[@]}" 2> /dev/null; ((jobs--)); }
    fi
    printf '%s\037%s\n' "$f" "$cache"
  done < <(command stat -c $'%n\t%.9Y\t%s' -- "$@" 2> /dev/null)
  ((${#pids[@]} == 0)) || wait "${pids[@]}" 2> /dev/null
}

# todos::_blame <file> <mtime> <size> <cache>: todos::updated's cache for one file
todos::_blame() {
  local f="$1" mtime="$2" size="$3" cache="$4" d="${1%/*}" b="${1##*/}" out
  local cfg="${FZX_TODOS_DOTBARE_DIR-${DOTBARE_DIR:-$HOME/.cfg}}" tree="${FZX_TODOS_DOTBARE_TREE:-${DOTBARE_TREE:-$HOME}}"
  local blame=(blame --line-porcelain -w -M)
  # "(added YYYY-MM-DD)" and "(done YYYY-MM-DD HH:MM)" tags are no change: blamed through a textconv without
  # them, so the commit that tagged every item (todo-status --backfill-added, --backfill-done) leaves each line its
  # own last change (a tick that adds a done tag still changes its line: the box). Only where tags are: the
  # filter runs once per version of the file
  if grep -qE '\((added|done) [0-9]' -- "$f" 2> /dev/null; then
    blame=(-c "core.attributesFile=$FZX_ROOT/modules/todos/blame.gitattributes"
      -c 'diff.fzxtodos.textconv=sed -E "s/ \((added [0-9]{4}-[0-9]{2}-[0-9]{2}|done [0-9]{4}-[0-9]{2}-[0-9]{2}( [0-9]{2}:[0-9]{2})?)\)//g"' \
      "${blame[@]}" --textconv)
  fi
  # the commit that last changed the file, and its lines' times (the base cache): blamed from the base before
  # it when that is an ancestor, so only the commits since are read
  local git=(command git -C "$d") head="" base="$cache.base" had="" since=()
  head="$("${git[@]}" log -1 --no-show-signature --format=%H -- "$b" 2> /dev/null)" || head=""
  if [[ -z "$head" && -n "$cfg" && -d "$cfg" ]]; then
    git=(command git --git-dir="$cfg" --work-tree="$tree" -C "$d")
    head="$("${git[@]}" log -1 --no-show-signature --format=%H -- "$b" 2> /dev/null)" || head=""
  fi
  if [[ -n "$head" ]]; then
    [[ -f "$base" ]] && read -r had < "$base"
    if [[ "$had" != "$head" ]]; then
      [[ "$had" =~ ^[0-9a-f]{40,64}$ ]] && "${git[@]}" merge-base --is-ancestor "$had" "$head" 2> /dev/null && since=("^$had")
      local btmp
      if out="$("${git[@]}" "${blame[@]}" "${since[@]}" "$head" -- "$b" 2> /dev/null)" && fzx::mktemp btmp; then
        { printf '%s\n' "$head"; todos::_blame_times "$had" "$base" 0 <<< "$out"; } > "$btmp" && mv -f -- "$btmp" "$base"
      else
        head=""
      fi
    fi
  fi
  out=""
  [[ -n "$head" ]] && { out="$("${git[@]}" "${blame[@]}" "^$head" -- "$b" 2> /dev/null)" || out=""; }
  local ctmp
  fzx::mktemp ctmp || return 1
  {
    printf '%s %s\n' "$mtime" "$size"
    if [[ -n "$out" ]]; then
      todos::_blame_times "$head" "$base" "${mtime%.*}" <<< "$out"
    else
      awk -v mtime="${mtime%.*}" '{ print mtime }' "$f"
    fi
  } > "$ctmp" && mv -f -- "$ctmp" "$cache"
}

# todos::_blame_times <commit> <base cache> <mtime>: git blame --line-porcelain on stdin -> an epoch per line: the
# commit's own lines from the base cache (its first line the commit, then an epoch per line of the file there),
# uncommitted ones the mtime, the rest their author time
todos::_blame_times() {
  awk -v commit="${1:--}" -v basefile="$2" -v mtime="$3" '
    BEGIN {
      if (commit != "-" && (getline l < basefile) > 0 && l == commit) while ((getline l < basefile) > 0) at[++n] = l
    }
    /^[0-9a-f]{40,64} / { uncommitted = ($1 ~ /^0+$/); known = ($1 == commit && n && ($2 in at)) ? at[$2] : "" }
    /^author-time / { print (uncommitted ? mtime : known != "" ? known : $2) }'
}

# todos::since <var>: since when a done item is recent, an epoch, into <var>: FZX_TODOS_SINCE, else the system's
# boot (/proc/stat's btime), else 0 (nothing is)
todos::since() {
  local _b="" _k _v
  if [[ -n "${FZX_TODOS_SINCE:-}" ]]; then
    _b="$FZX_TODOS_SINCE"
  elif [[ -r /proc/stat ]]; then
    while read -r _k _v _; do [[ "$_k" == btime ]] && { _b="$_v"; break; }; done < /proc/stat
  fi
  [[ "$_b" =~ ^[0-9]+$ ]] || _b=0
  printf -v "$1" '%s' "$_b"
}

# todos::now: the epoch it is now (FZX_TODOS_NOW, "YYYY-MM-DD HH:MM", in its place: the tests' clock)
todos::now() {
  if [[ -n "${FZX_TODOS_NOW:-}" ]]; then date -d "$FZX_TODOS_NOW" +%s; else date +%s; fi
}

# todos::ago <seconds> <var> [1]: how long ago, in words, into <var> (1: hours with a tenth, "3.5 hours ago"): "just now", "12 minutes ago", "5 hours ago",
# "yesterday", "4 days ago", "3 weeks ago", "2 months ago", "1 year ago"
todos::ago() {
  local _s="$1" _n _u
  ((_s < 0)) && _s=0
  if ((_s < 60)); then printf -v "$2" 'just now'; return; fi
  if ((_s < 3600)); then _n=$((_s / 60)) _u=minute
  elif ((_s < 86400)); then
    _n=$((_s / 3600)) _u=hour
    [[ -n "${3:-}" ]] && ((_s % 3600 >= 360)) && _n+=".$((_s % 3600 / 360))"
  elif ((_s < 2 * 86400)); then printf -v "$2" 'yesterday'; return
  elif ((_s < 14 * 86400)); then _n=$((_s / 86400)) _u=day
  elif ((_s < 60 * 86400)); then _n=$((_s / 604800)) _u=week
  elif ((_s < 365 * 86400)); then _n=$((_s / 2592000)) _u=month
  else _n=$((_s / 31536000)) _u=year; fi
  [[ "$_n" == 1 ]] || _u+=s
  printf -v "$2" '%s %s ago' "$_n" "$_u"
}

# todos::item_updated <file> <from> <to> <var>: when lines from..to last changed (epoch), into <var>, from the
# updated sort's cache while it matches the file ("" without one: the preview runs no blame)
todos::item_updated() {
  local _cache="$FZX_CACHE_DIR/todos/updated/${1//\//%}" _stamp _have=""
  printf -v "$4" '%s' ""
  [[ -f "$_cache" ]] || return 0
  _stamp="$(command stat -c '%.9Y %s' -- "$1" 2> /dev/null)" || return 0
  IFS= read -r _have < "$_cache"
  [[ "$_have" == "$_stamp" ]] || return 0
  printf -v "$4" '%s' "$(awk -v from="$2" -v to="$3" 'NR > 1 && NR - 1 >= from && NR - 1 <= to && $1 > best { best = $1 } END { print best + 0 }' "$_cache")"
}

# todos::updated_later <file>: in a session, the file's times read again when its cache is older than the file, in a
# process of its own (fzf ends a preview's), one at a time. After an edit only that is read, so it is waited for, at
# most half a second; the first read of a file's whole history can take seconds and is not
todos::updated_later() {
  local _cache="$FZX_CACHE_DIR/todos/updated/${1//\//%}" _stamp _have="" _i
  [[ -n "${FZX_SESSION_DIR:-}" ]] && command -v setsid > /dev/null && command -v flock > /dev/null || return 0
  _stamp="$(command stat -c '%.9Y %s' -- "$1" 2> /dev/null)" || return 0
  [[ -f "$_cache" ]] && IFS= read -r _have < "$_cache"
  [[ "$_have" == "$_stamp" ]] && return 0
  mkdir -p "${_cache%/*}" 2> /dev/null || return 0
  # shellcheck disable=SC2016  # expanded by the shell it starts
  setsid -f flock -n "${_cache%/*}/.lock" bash -c 'source "$1/lib/core.sh" && fzx::require log config session
    source "$1/modules/todos/source.sh"; todos::updated "$2"' _ "$FZX_ROOT" "$1" > /dev/null 2>&1 < /dev/null
  [[ -f "$_cache.base" ]] || return 0
  for ((_i = 0; _i < 10; _i++)); do
    sleep 0.05
    IFS= read -r _have < "$_cache" 2> /dev/null && [[ "$_have" == "$_stamp" ]] && return 0
  done
}

# todos::watch_start <files...>: in a session, the watcher that reloads the list when one of the files changes
# (todos::watch), in a process group of its own recorded in state/bg_pgid, which leaving the screen ends
# (fzx::bg_stop). One already following the same files is kept; another list (a mode switch) replaces it.
# FZX_TODOS_WATCH=0: none, the list follows only ctrl-r and its own actions
todos::watch_start() {
  [[ "${FZX_TODOS_WATCH:-1}" == 1 && -n "${FZX_SESSION_DIR:-}" && -d "$FZX_SESSION_DIR/state" ]] || return 0
  local list="$FZX_SESSION_DIR/state/todos_watch" want
  want="$(printf '%s\n' "$@")"
  fzx::require session
  if fzx::bg_alive "$FZX_SESSION_DIR" && [[ -f "$list" && "$(< "$list")" == "$want" ]]; then
    return 0
  fi
  fzx::bg_stop "$FZX_SESSION_DIR"
  (($#)) || return 0
  printf '%s\n' "$want" > "$list"
  setsid "$FZX_BIN" _cb transform watch < /dev/null > /dev/null 2>&1 &
  printf '%s' "$!" > "$FZX_SESSION_DIR/state/bg_pgid"
  # out of the job table: a bare wait in a subshell of this one would spin on it (bash 5.3)
  disown
}

# todos::watch <fzf socket> <file list>: until the socket goes, reload the list (keeping the focused item, by
# its title and file: --id-nth) when one of the listed files is written, replaced or removed. inotifywait on
# their directories, since editors replace a file rather than write it (FZX_TODOS_WATCH_INOTIFY=0: skip it);
# without it, their size, inode and modification time every FZX_TODOS_WATCH_POLL seconds
todos::watch() {
  local sock="$1" list="$2" act f path fd inotify sig now dirs=() files=()
  local -A watched=()
  mapfile -t files < "$list" 2> /dev/null
  ((${#files[@]})) || return 0
  for f in "${files[@]}"; do
    watched[$f]=1
    dirs+=("${f%/*}")
  done
  mapfile -t dirs < <(printf '%s\n' "${dirs[@]}" | sort -u)
  fzx::require opts
  fzx::reload_action "$(fzx::cb source)" act moved
  act="track-current+$act"
  if [[ "${FZX_TODOS_WATCH_INOTIFY:-1}" == 1 ]] && command -v inotifywait > /dev/null; then
    exec {fd}< <(exec inotifywait -m -e close_write -e moved_to -e create -e delete --format '%w%f' -- "${dirs[@]}" 2>&1)
    inotify=$!
    # it says when it has set them
    while read -r -t 10 -u "$fd" path && [[ "$path" != "Watches established"* ]]; do :; done
    todos::_watch_ready
    while [[ -S "$sock" ]]; do
      if read -r -t 10 -u "$fd" path; then
        [[ -n "${watched[$path]:-}" ]] || continue
        # one save is several events (a temporary file renamed over it): one reload for the burst
        while read -r -t 0.3 -u "$fd" path; do :; done
        todos::_post "$sock" "$act" || break
      elif (($? <= 128)); then
        break
      fi
    done
    # it ends by itself only when it next has something to say
    kill "$inotify" 2> /dev/null
    exec {fd}<&-
  else
    sig="$(todos::_stamps "${files[@]}")"
    todos::_watch_ready
    while [[ -S "$sock" ]]; do
      sleep "${FZX_TODOS_WATCH_POLL:-2}"
      now="$(todos::_stamps "${files[@]}")"
      [[ "$now" == "$sig" ]] && continue
      sig="$now"
      todos::_post "$sock" "$act" || break
    done
  fi
}

# todos::_watch_ready: the watcher sees changes from now on (FZX_WATCH_READY, a file the tests wait for)
todos::_watch_ready() { [[ -z "${FZX_WATCH_READY:-}" ]] || : > "$FZX_WATCH_READY"; }

# todos::_stamps <files...>: what tells a changed file apart when polling: size, inode and modification time
todos::_stamps() { command stat -c '%n %s %i %Y' -- "$@" 2> /dev/null; }

# todos::_post <socket> <action>: the action to the fzf listening there
todos::_post() { command curl -s -m 2 --unix-socket "$1" -X POST http://localhost --data-binary "$2" > /dev/null 2>&1; }

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" todos
  todos::source "$@"
}

#!/usr/bin/env bash
# github actions on the selected rows' URLs, the enter and ctrl-o transforms, and three that also run on
# their own: `actions.sh fetch [--dest DIR] URL...` (the shell's ghfetch), `actions.sh clone REPO...` (the
# shell's clone) and `actions.sh clone-missing [--dry-run]` (the shell's `repos --clone-missing`).

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# github::_perms <file> <git mode>: what a checkout gives it: executable or not, by the umask (a temporary file is 0600)
github::_perms() {
  local _m=666 _p
  [[ "$2" == 100755 ]] && _m=777
  printf -v _p '%o' "$((8#$_m & ~8#$(umask)))"
  chmod -- "$_p" "$1"
}

# github::download <owner/name> <ref> <path> <target> [git mode]: one file's contents (the contents API, raw)
github::download() {
  local tmp
  mkdir -p -- "${4%/*}" || return
  fzx::mktemp tmp || return 1
  if github::api "repos/$1/contents/$(github::uri "$3")?ref=$(github::uri "$2")" > "$tmp"; then
    github::_perms "$tmp" "${5:-}" && mv -f -- "$tmp" "$4"
  else
    rm -f -- "$tmp"
    return 1
  fi
}

# github::_file_mode <owner/name> <ref> <path> <var>: the file's git mode, from the commit's tree ("" when it cannot be
# read: the contents API does not say)
github::_file_mode() {
  local _fm_sha _fm_tree _fm=""
  github::resolve "$1" "$2" _fm_sha 2> /dev/null && github::tree_file "$1" "$_fm_sha" _fm_tree 2> /dev/null &&
    _fm="$(command jq -r --arg p "$3" '.tree[] | select(.path == $p) | .mode' -- "$_fm_tree" 2> /dev/null)"
  printf -v "$4" '%s' "$_fm"
}

# github::_link <blob file> <target> <root>: a symbolic link of a fetched directory, when it stays inside it; else a file
# holding what it pointed to, as before
github::_link() {
  local to
  to="$(< "$1")"
  if [[ -n "$to" && "$to" != /* && "$(realpath -m -s -- "${2%/*}/$to")" == "$3"/* && "$(realpath -m -- "${2%/*}/$to")" == "$3"/* ]]; then
    ln -s -- "$to" "$2"
  else
    printf 'github: a link out of the directory, kept as a file: %s -> %s\n' "$2" "$to" >&2
    command cp -- "$1" "$2" && github::_perms "$2" ""
  fi
}

# github::clone <owner/name>: through ghq (its root and layout), printing where it is
github::clone() {
  local path ssh=()
  if ! command -v ghq > /dev/null; then
    printf 'github: clone needs ghq\n' >&2
    return 1
  fi
  github::ssh "$1" && ssh=(-p)
  command ghq get "${ssh[@]}" -- "github.com/$1" || return
  path="$(command ghq list -p -e -- "github.com/$1" 2> /dev/null)"
  printf '%s\n' "$path"
  github::link "$path"
}

# github::link <path>: the repository's link in FZX_REPOS_LINKS_DIR (lib/links.sh)
github::link() {
  [[ -n "$1" ]] || return 0
  fzx::require links
  fzx::link_repo "$1" || :
}

# github::ssh <owner/name>: clone over ssh? FZX_GITHUB_CLONE_SSH: mine (your own repositories, which you
# push to), always or never
github::ssh() {
  case "${FZX_GITHUB_CLONE_SSH:-mine}" in
    always) return 0 ;;
    never) return 1 ;;
    *) [[ "${1%%/*}" == "$(github::login)" ]] ;;
  esac
}

# github::clone_any <repo...>: clone (ghq) and link each: a GitHub URL or OWNER/REPO through github::clone,
# anything else ghq takes (bitbucket.org/o/r, git@host:o/r.git) as it is, over ssh
github::clone_any() {
  local repo rc=0 path before
  (($#)) || { printf 'usage: clone REPO...   (OWNER/REPO, a URL, or anything ghq get takes)\n' >&2; return 2; }
  for repo in "$@"; do
    if github::parse_url "$repo" && [[ "$repo" != *@* ]]; then
      github::clone "$GH_REPO" || rc=1
      continue
    fi
    before="$(command ghq list -p)"
    command ghq get -p -- "$repo" || { rc=1; continue; }
    # the new path: the one ghq lists now that it did not before
    path="$(comm -13 <(printf '%s\n' "$before" | sort) <(command ghq list -p | sort) | head -1)"
    [[ -n "$path" ]] && printf '%s\n' "$path" && github::link "$path"
  done
  return "$rc"
}

# github::clone_missing [--dry-run]: clone every repository of yours (github:mine, fetched again) that is not
# cloned yet, sources and forks, private ones included
github::clone_missing() {
  local dry="" file repo n=0 rc=0
  [[ "${1:-}" == --dry-run || "${1:-}" == -n ]] && dry=1
  FZX_GITHUB_CACHE_TTL=0 github::list mine file || { printf 'github: cannot list your repositories: %s\n' "$GITHUB_ERROR" >&2; return 1; }
  while IFS= read -r repo; do
    n=$((n + 1))
    if [[ -n "$dry" ]]; then printf 'would clone %s\n' "$repo"; else github::clone "$repo" || rc=1; fi
  done < <(command jq -r --rawfile have <(command ghq list | tr '[:upper:]' '[:lower:]') '
    ($have | split("\n") | map({key: ., value: true}) | from_entries) as $h |
    .[] | select($h["github.com/" + (.fullName | ascii_downcase)] | not) | .fullName' -- "$file")
  printf '%s%d of your repositories %s\n' "${dry:+dry run: }" "$n" "$([[ -n "$dry" ]] && echo "to clone" || echo cloned)"
  return "$rc"
}

# github::fetch [--dest DIR] [--] <url...>: a repository is cloned (ghq); a file is written into DIR, a
# directory as DIR/<its name>/... (the repository's name for its top). Existing files are kept. Each fetch
# is logged in $FZX_STATE_DIR/github/fetched. Options go anywhere before a "--" (ghfetch URL... --dest DIR)
github::fetch() {
  local dest="${FZX_GITHUB_FETCH_DIR:-$PWD}" url rc=0 sha tree target name n total path blob urls=()
  while (($#)); do
    case "$1" in
      --dest | --dest=*)
        if [[ "$1" == --dest=* ]]; then dest="${1#--dest=}"; shift; else
          (($# >= 2)) || { printf 'github: --dest needs a directory\n' >&2; return 2; }
          dest="$2"
          shift 2
        fi
        [[ -n "$dest" ]] || { printf 'github: --dest needs a directory\n' >&2; return 2; }
        ;;
      --) shift; urls+=("$@"); break ;;
      -*) printf 'github: unknown option: %s\n' "$1" >&2; return 2 ;;
      *) urls+=("$1"); shift ;;
    esac
  done
  set -- "${urls[@]}"
  (($#)) || { printf 'usage: ghfetch URL... [--dest DIR]\n' >&2; return 2; }
  dest="${dest/#\~/$HOME}"
  dest="$(realpath -m -- "$dest")"
  for url in "$@"; do
    if ! github::parse_url "$url"; then
      printf 'github: not a GitHub URL: %s\n' "$url" >&2
      rc=1
      continue
    fi
    if [[ "$GH_KIND" == repo ]]; then
      github::clone "$GH_REPO" || rc=1
      continue
    fi
    github::split_ref "$GH_REPO" "$GH_REST"
    if [[ "$GH_KIND" == blob ]]; then
      target="$dest/${GH_PATH##*/}"
      if [[ -e "$target" ]]; then
        printf 'exists, kept: %s\n' "$target"
        continue
      fi
      github::_file_mode "$GH_REPO" "$GH_REF" "$GH_PATH" mode
      if github::download "$GH_REPO" "$GH_REF" "$GH_PATH" "$target" "$mode"; then
        printf '%s\n' "$target"
      else
        printf 'github: cannot fetch %s\n' "$url" >&2
        rc=1
        continue
      fi
    else
      # a directory: its blobs from the commit's tree, each by its sha
      if ! github::resolve "$GH_REPO" "$GH_REF" sha || ! github::tree_file "$GH_REPO" "$sha" tree; then
        printf 'github: cannot list %s\n' "$url" >&2
        rc=1
        continue
      fi
      name="${GH_PATH##*/}"
      [[ -n "$name" ]] || name="${GH_REPO#*/}"
      n=0
      total="$(command jq --arg p "${GH_PATH:+$GH_PATH/}" '[.tree[] | select(.type == "blob" and (.path | startswith($p)))] | length' -- "$tree")"
      # the links last: nothing is written through one
      while IFS=$'\t' read -r path blob mode; do
        n=$((n + 1))
        target="$dest/$name/${path#"${GH_PATH:+$GH_PATH/}"}"
        if [[ -e "$target" ]]; then
          printf '%d/%d exists, kept: %s\n' "$n" "$total" "$target"
          continue
        fi
        if mkdir -p -- "${target%/*}" && github::blob "$GH_REPO" "$blob" blob &&
          if [[ "$mode" == 120000 ]]; then github::_link "$blob" "$target" "$dest/$name"; else command cp -- "$blob" "$target" && github::_perms "$target" "$mode"; fi; then
          printf '%d/%d %s\n' "$n" "$total" "$target"
        else
          printf 'github: cannot fetch %s\n' "$path" >&2
          rc=1
        fi
      done < <(command jq -r --arg p "${GH_PATH:+$GH_PATH/}" '[.tree[] | select(.type == "blob" and (.path | startswith($p)))] |
        sort_by(.mode == "120000")[] | [.path, .sha, .mode // ""] | join("\t")' -- "$tree")
      target="$dest/$name"
    fi
    mkdir -p -- "$FZX_STATE_DIR/github" &&
      printf '%s\t%s\t%s\n' "$(date '+%F %T')" "$url" "$target" >> "$FZX_STATE_DIR/github/fetched"
  done
  return "$rc"
}

# github::local <url> <var>: a read-only local copy of a file (by its ref: a sha in the module's own URLs)
github::local() {
  local _file
  github::parse_url "$1" && [[ "$GH_KIND" == blob ]] || return 1
  github::split_ref "$GH_REPO" "$GH_REST"
  _file="$FZX_CACHE_DIR/github/files/$GH_REPO/$GH_REF/$GH_PATH"
  if [[ ! -f "$_file" ]]; then
    github::download "$GH_REPO" "$GH_REF" "$GH_PATH" "$_file" || return 1
    chmod a-w -- "$_file"
  fi
  printf -v "$2" '%s' "$_file"
}

# github::open <url...>: in the browser
github::open() {
  fzx::require builtin
  fzx::open_url "$@"
}

# github::item <url>: GH_REPO, GH_ITEM (issue or pr) and GH_NUMBER of an issue or pull request URL
github::item() {
  [[ "$1" =~ ^https://github\.com/([A-Za-z0-9-]+/[A-Za-z0-9_.-]+)/(issues|pull)/([0-9]+)$ ]] || return 1
  declare -g GH_REPO="${BASH_REMATCH[1]}" GH_ITEM=issue GH_NUMBER="${BASH_REMATCH[3]}"
  [[ "${BASH_REMATCH[2]}" == pull ]] && GH_ITEM="pr"
  return 0
}

# github::workdir <owner/name> <var>: where to check out: the repository here when it is that one, else its
# ghq clone; fails when it is neither
github::workdir() {
  local _here="" _dir=""
  github::remote_repo _here && [[ "${_here,,}" == "${1,,}" ]] && _dir="$(command git rev-parse --show-toplevel 2> /dev/null)"
  if [[ -z "$_dir" ]] && command -v ghq > /dev/null; then
    _dir="$(command ghq list -p -e -- "github.com/$1" 2> /dev/null)"
  fi
  [[ -n "$_dir" && -d "$_dir" ]] || return 1
  printf -v "$2" '%s' "$_dir"
}

# github::item_action <checkout|comment|close|reopen> <url...>: issues and pull requests; other rows (a
# notification about a release, a discussion or a run) skipped, and said so when none is one. checkout and
# comment take the first; close and reopen every one. The lists are dropped afterwards
github::item_action() {
  local action="$1" u dir repo rc=0 any=""
  shift
  for u in "$@"; do
    github::item "$u" || continue
    any=1
    case "$action" in
      checkout)
        # (workdir parses the remote here, which sets GH_REPO)
        repo="$GH_REPO"
        if ! github::workdir "$repo" dir; then
          local ck
          fzx::require keys
          fzx::action_hint action clone ck alt-c
          printf 'github: %s is not cloned here (%s clones it)\n' "$repo" "$ck"
          fzx::pause 1
          return
        fi
        printf '%s\n' "$dir"
        if [[ "$GH_ITEM" == pr ]]; then
          (cd -- "$dir" && command gh pr checkout "$GH_NUMBER") || rc=$?
        else
          # gh issue develop makes the branch on GitHub first: ask
          fzx::require builtin
          fzx::confirm "create a branch for issue #$GH_NUMBER on GitHub ($repo), named after the issue, and check it out?" ||
            return 0
          (cd -- "$dir" && command gh issue develop "$GH_NUMBER" --checkout) || rc=$?
        fi
        fzx::pause "$rc" && fzx::pause
        return "$rc"
        ;;
      comment)
        command gh "$GH_ITEM" comment "$u" --editor || rc=$?
        github::issues_drop
        fzx::pause "$rc"
        return
        ;;
      close | reopen)
        command gh "$GH_ITEM" "$action" "$u" || rc=$?
        ;;
    esac
  done
  if [[ -z "$any" ]]; then
    printf 'github: %s: not an issue or pull request\n' "$action"
    fzx::pause 1
    return 1
  fi
  github::issues_drop
  fzx::pause "$rc"
}

# github::run <url> : GH_REPO and GH_RUN of a workflow run's URL
github::run() {
  [[ "$1" =~ ^https://github\.com/([A-Za-z0-9-]+/[A-Za-z0-9_.-]+)/actions/runs/([0-9]+)$ ]] || return 1
  declare -g GH_REPO="${BASH_REMATCH[1]}" GH_RUN="${BASH_REMATCH[2]}"
}

# github::run_action <log|rerun|cancel> <url...>: workflow runs; other rows skipped. log takes the first:
# the failed jobs' log when the run failed, every job's otherwise, and a run still going is watched instead;
# rerun runs a failed run's failed jobs, any other finished run whole (one still going is skipped, and said
# so: gh refuses it); cancel every one. The lists are dropped
# afterwards
github::run_action() {
  local action="$1" u rc=0 info status conclusion
  shift
  for u in "$@"; do
    github::run "$u" || continue
    if [[ "$action" != cancel ]]; then
      info="$(command gh run view "$GH_RUN" -R "$GH_REPO" --json status,conclusion --jq '"\(.status) \(.conclusion)"')" || { fzx::pause $?; return; }
      read -r status conclusion <<< "$info"
    fi
    case "$action" in
      log)
        if [[ "$status" != completed ]]; then
          command gh run watch "$GH_RUN" -R "$GH_REPO" || rc=$?
          fzx::pause "$rc" && fzx::pause
          return "$rc"
        fi
        local flag=--log
        [[ "$(github::run_state "$status" "$conclusion")" == failure ]] && flag=--log-failed
        command gh run view "$GH_RUN" -R "$GH_REPO" "$flag" | ${PAGER:-less -R}
        rc=${PIPESTATUS[0]}
        fzx::pause "$rc"
        return
        ;;
      rerun)
        if [[ "$status" != completed ]]; then
          local lk
          fzx::require keys
          fzx::action_hint action log lk alt-l
          printf 'github: run %s is still running (%s watches it)\n' "$GH_RUN" "$lk" >&2
          rc=1
          continue
        fi
        local failed=()
        [[ "$(github::run_state "$status" "$conclusion")" == failure ]] && failed=(--failed)
        command gh run rerun "$GH_RUN" -R "$GH_REPO" "${failed[@]}" || rc=$?
        ;;
      cancel) command gh run cancel "$GH_RUN" -R "$GH_REPO" || rc=$? ;;
    esac
  done
  github::issues_drop
  fzx::pause "$rc"
}

# github::action <browser|clone|fetch|edit|web|...> [module args...] -- <urls...>: rows without a URL (recent
# searches, errors) are skipped
github::action() {
  local action="${1:-}" urls=() u repos=() file type=repositories
  shift
  # on their own (no "--" before the selection, as fzx passes it)
  if [[ " $* " != *" -- "* ]]; then
    case "$action" in
      fetch) github::fetch "$@"; return ;;
      clone) github::clone_any "$@"; return ;;
      clone-missing) github::clone_missing "$@"; return ;;
    esac
  fi
  # module args (the tree's --repo) are not acted on
  while (($#)) && [[ "$1" != -- ]]; do shift; done
  (($#)) && shift
  for u in "$@"; do
    [[ "$u" == https://* ]] && urls+=("$u")
  done
  case "$action" in
    web)
      [[ "${FZX_MODE:-repos}" == code ]] && type=code
      [[ -n "${FZF_QUERY:-}" ]] || { printf 'github: type a search first\n' >&2; return 1; }
      github::open "https://github.com/search?type=$type&q=$(command jq -rn --arg q "$FZF_QUERY" '$q | @uri')"
      return
      ;;
  esac
  ((${#urls[@]})) || return 0
  case "$action" in
    browser) github::open "${urls[@]}" ;;
    close)
      # runs: cancel them
      if [[ "${FZX_MODE:-}" == runs ]]; then github::run_action cancel "${urls[@]}"; else github::item_action close "${urls[@]}"; fi
      ;;
    checkout | comment | reopen) github::item_action "$action" "${urls[@]}" ;;
    log | rerun) github::run_action "$action" "${urls[@]}" ;;
    read)
      # the notifications about the selected pages, marked read
      local id ids=() rc=0
      mapfile -t ids < <(github::notification_ids "${urls[@]}")
      ((${#ids[@]})) || { printf 'not in the list any more: reload it\n' >&2; return 1; }
      for id in "${ids[@]}"; do
        command gh api -X PATCH "notifications/threads/$id" --silent || rc=$?
      done
      github::issues_drop
      # no question on failure: it runs in the background, and fzf has the keyboard (the footer tells)
      return "$rc"
      ;;
    clone)
      for u in "${urls[@]}"; do
        github::parse_url "$u" && [[ " ${repos[*]} " != *" $GH_REPO "* ]] && repos+=("$GH_REPO")
      done
      for u in "${repos[@]}"; do
        github::clone "$u" || { fzx::pause $?; return; }
      done
      fzx::pause
      ;;
    fetch)
      github::fetch -- "${urls[@]}"
      fzx::pause $? && fzx::pause
      ;;
    star)
      # starred: unstar; elsewhere star. The stars list is fetched again afterwards
      local method=PUT verb=starred
      [[ "${FZX_MODE:-repos}" == starred ]] && method=DELETE verb=unstarred
      for u in "${urls[@]}"; do
        github::parse_url "$u" && [[ " ${repos[*]} " != *" $GH_REPO "* ]] && repos+=("$GH_REPO")
      done
      for u in "${repos[@]}"; do
        command gh api -X "$method" "user/starred/$u" --silent || { fzx::pause $?; return; }
        printf '%s %s\n' "$verb" "$u"
      done
      local list
      github::list_file starred list
      rm -f -- "$list"
      ;;
    fork)
      for u in "${urls[@]}"; do
        github::parse_url "$u" && [[ " ${repos[*]} " != *" $GH_REPO "* ]] && repos+=("$GH_REPO")
      done
      for u in "${repos[@]}"; do
        command gh repo fork "$u" --clone=false || { fzx::pause $?; return; }
      done
      fzx::pause
      ;;
    settings)
      github::parse_url "${urls[0]}" && github::open "https://github.com/$GH_REPO/settings"
      ;;
    edit)
      if ! github::local "${urls[0]}" file; then
        printf 'github: edit opens a file (code and tree rows)\n'
        fzx::pause 1
        return
      fi
      local editor=()
      fzx::require go
      fzx::go_editor editor
      "${editor[@]}" -- "$file"
      ;;
    *)
      printf 'github: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

# github::_arg <action> <text> [var]: fzx::action_arg (lib/opts.sh)
github::_arg() {
  fzx::require opts
  fzx::action_arg "$@"
}

# github::transform <enter|into|narrow|filter> [module args...] -- <first field> <kind> <repo> [field 4]
#   enter:  in the hub (repo), opens the row's list as into does. Elsewhere it searches when the query is new (or reruns the recent search the cursor is on, if nothing new
#           was typed; a cleared query lists the recent searches again), otherwise accepts the row (prints
#           its URL). While filtering, and in mine, starred and tree, it accepts
#   into:   ctrl-o. A repository opens its hub (repo) as a child session, a hub row its list (tree, issues,
#           prs or runs), a code hit the repository's files (tree) at the commit GitHub found it in
#   narrow: FZX_KEYS[github.narrow] (alt-H). In code, the search again within the repository under the cursor (its repo: qualifier
#           replacing any other); elsewhere, code mode searching that repository
#   filter: ctrl-t. In repos and code, fzf filters the results instead of the query searching, and back
#           (the searched query returns). Filtering is per mode; switching modes in place keeps fzf's
#           search as it was, so switch back first
github::transform() {
  local name="${1:-}" mode="${FZX_MODE:-repos}" query last="" reload q text kind repo sha filter="" h
  shift
  while (($#)) && [[ "$1" != -- ]]; do shift; done
  (($#)) && shift
  text="${1:-}" kind="${2:-}" repo="${3:-}"
  local target="${4:-}"
  case "$name" in
    enter)
      # the hub opens the row's list
      [[ "$kind" == hub ]] && { github::transform into -- "$text" "$kind" "$repo" "$target"; return; }
      case "$kind" in search | error) ;; *) [[ "$mode" =~ ^(tree|mine|starred|issues|prs|notifications|runs)$ ]] && { printf 'accept'; return 0; } ;; esac
      github::trim "${FZF_QUERY:-}" query
      fzx::state_get "github_query_$mode" last || last=""
      fzx::state_get "github_filter_$mode" filter 2> /dev/null || filter=""
      fzx::require opts
      fzx::reload_action "$(fzx::cb source)" reload moved
      if [[ -n "$filter" ]]; then
        # filtering: a row is accepted; a recent search is searched again, back in search mode
        if [[ "$kind" == search && -n "$text" ]]; then
          fzx::state_set "github_filter_$mode" ""
          github::search_header h
          github::_arg change-query "$text" q || return 0
          printf 'disable-search+%s+%s+%s' "$q" "$(github::_arg change-header "$h")" "$reload"
        elif [[ "$kind" == repo || "$kind" == code ]]; then
          printf 'accept'
        fi
      elif [[ "$kind" == search && "$query" == "$last" && -n "$text" ]]; then
        github::_arg change-query "$text" q || return 0
        printf '%s+%s' "$q" "$reload"
      elif [[ "$query" != "$last" ]]; then
        # a new search, or back to the recent searches once the query is cleared
        printf '%s' "$reload"
      elif [[ "$kind" == repo || "$kind" == code ]]; then
        printf 'accept'
      fi
      ;;
    into)
      fzx::require nav
      case "$kind" in
        repo) fzx::nav goto github:repo --repo "$repo" ;;
        hub)
          case "$target" in
            tree | issues | prs | runs) fzx::nav goto "github:$target" --repo "$repo" ;;
            *) return 0 ;;
          esac
          ;;
        code)
          sha="${text#*/blob/}" sha="${sha%%/*}"
          fzx::nav goto github:tree --repo "$repo" --ref "$sha"
          ;;
        *) return 0 ;;
      esac
      ;;
    narrow)
      [[ "$kind" == repo || "$kind" == code ]] || return 0
      fzx::require opts
      if [[ "$mode" == code ]]; then
        github::trim "${FZF_QUERY:-}" query
        fzx::state_set github_filter_code ""
        # any repo: qualifier gives way to this one
        q="$(printf '%s' "$query" | sed -E 's/(^| )repo:[^ ]+//g; s/  +/ /g; s/^ +//')"
        q="${q:+$q }repo:$repo"
        fzx::reload_action "$(fzx::cb source)" reload moved
        github::search_header h
        github::_arg change-query "$q" q || return 0
        printf 'disable-search+%s+%s+%s' "$q" "$(github::_arg change-header "$h")" "$reload"
      else
        # code mode, searching the repository: in place from repos (the reload sees the new query), through
        # a restart from mine and starred (which keeps FZF_QUERY as the query)
        q="repo:$repo "
        export FZF_QUERY="$q"
        fzx::require nav
        github::_arg change-query "$q" text || return 0
        # through a file, not $(...): nav_mode records its stats in this shell; nothing (a session without
        # code mode) leaves the query alone
        local out="" file="$FZX_SESSION_DIR/narrow.$BASHPID"
        fzx::nav_mode code > "$file"
        out="$(< "$file")"
        rm -f -- "$file"
        [[ -n "$out" ]] && printf '%s+%s' "$text" "$out"
      fi
      ;;
    filter)
      [[ "$mode" == repos || "$mode" == code ]] || return 0
      fzx::state_get "github_filter_$mode" filter 2> /dev/null || filter=""
      fzx::state_get "github_query_$mode" last || last=""
      if [[ -z "$filter" ]]; then
        fzx::state_set "github_filter_$mode" 1
        printf 'enable-search+change-query()+%s' \
          "$(github::_arg change-header "filtering the results of: ${last:-recent searches} (${FZX_KEYS[github.filter]:-ctrl-t} searches again)")"
      else
        fzx::state_set "github_filter_$mode" ""
        github::search_header h
        github::_arg change-query "$last" q || q="change-query()"
        # fzf keeps the filtered matches when search is turned off: the list again, from the session's cache
        fzx::require opts
        fzx::reload_action "$(fzx::cb load)" reload moved
        printf 'disable-search+%s+%s+%s' "$q" "$(github::_arg change-header "$h")" "$reload"
      fi
      ;;
    *)
      printf 'github: unknown transform: %s\n' "$name" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" github
  github::action "$@"
}

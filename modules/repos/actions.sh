#!/usr/bin/env bash
# repos actions on repository paths, and the background scan (repos::transform refresh). `actions.sh links
# [--dry-run]` runs on its own (the shell's `repos`).

[[ -n "${_FZX_CORE_LOADED:-}" ]] || source "${FZX_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}/lib/core.sh"
# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# repos::lock <cache> <var>: one scan at a time (fzx::lock: a scan fzf kills leaves no lock); a killed
# scan's partial cache files are cleared once the lock is held
repos::lock() {
  fzx::lock "${1%/*}/scan.lock" "$2" || return 1
  rm -f -- "$1".[0-9]*
}

# repos::refresh [force]: scan every repository into the cache unless it is younger than FZX_REPOS_TTL;
# true when the cache changed
repos::refresh() {
  local cache tmp lock
  cache="$(repos::cache_file)"
  if [[ "${1:-}" != force && -f "$cache" ]] && (($(date +%s) - $(stat -c %Y "$cache") < ${FZX_REPOS_TTL:-120})); then
    return 1
  fi
  repos::lock "$cache" lock || return 1
  fzx::mktemp tmp || return 1
  # the scan's commands without the lock's fd (fzx::lock): only this shell holds it
  { repos::scan_all | sort > "$tmp"; } {lock}>&-
  fzx::unlock "$lock"
  if [[ -f "$cache" ]] && cmp -s -- "$tmp" "$cache"; then
    rm -f -- "$tmp"
    touch -- "$cache"
    return 1
  fi
  mv -f -- "$tmp" "$cache"
}

# repos::rescan <dir...>: scan only these repositories and replace their rows in the cache
repos::rescan() {
  local cache tmp lock
  cache="$(repos::cache_file)"
  repos::lock "$cache" lock || return 0
  fzx::mktemp tmp || return 1
  { { repos::scan_all "$@"; [[ -f "$cache" ]] && cat -- "$cache"; } |
    awk -F'\t' '!seen[$1]++' | sort > "$tmp"; } {lock}>&-
  mv -f -- "$tmp" "$cache"
  fzx::unlock "$lock"
}

# repos::scanning: a scan is running (the start's refresh): wait for it, since it is the rescan asked for
# (at most 10 minutes; a killed scan holds no lock)
repos::scanning() {
  local cache
  cache="$(repos::cache_file)"
  fzx::lock_wait "${cache%/*}/scan.lock" 600
}

# repos::url <dir>: the origin remote as a web address
repos::url() {
  local url
  url="$(git -C "$1" remote get-url origin 2> /dev/null)" || return 1
  url="${url%.git}"
  case "$url" in
    git@*:*)
      url="${url#git@}"
      url="https://${url/://}"
      ;;
    ssh://git@*) url="https://${url#ssh://git@}" ;;
  esac
  printf '%s\n' "$url"
}

# repos::transform refresh: bound as start:+bg-transform; a reload when the scan changed the cache
repos::transform() {
  case "${1:-}" in
    refresh)
      # fzx::cb lives in lib/opts.sh, which a callback does not load by itself
      fzx::require opts
      repos::refresh && printf 'reload:%s' "$(fzx::cb source)"
      ;;
    *)
      printf 'repos: unknown transform: %s\n' "${1:-}" >&2
      return 2
      ;;
  esac
  return 0
}

# repos::action <edit|fetch|pull|browse|rescan> <dir...>
repos::action() {
  local action="${1:-}" dir failed=0 url
  shift
  # not on the selection: the scan into the cache when it is stale (repos::source outside fzf starts it)
  [[ "$action" == scan ]] && { repos::refresh || :; return 0; }
  # not on the selection: every ghq repository's link in FZX_REPOS_LINKS_DIR (lib/links.sh)
  if [[ "$action" == links ]]; then
    fzx::require links
    # under fzx the selected paths follow: links takes only --dry-run
    if [[ -n "${FZX_SESSION_DIR:-}" ]]; then
      fzx::link_repos
      fzx::pause
      return 0
    fi
    fzx::link_repos "$@"
    return
  fi
  for dir in "$@"; do
    [[ -d "$dir/.git" || -f "$dir/.git" ]] || { printf 'repos: not a repository: %s\n' "$dir" >&2; return 2; }
  done
  case "$action" in
    edit)
      [[ -n "${1:-}" ]] || return 0
      local editor=()
      fzx::require go
      fzx::go_editor editor
      (cd -- "$1" && "${editor[@]}" .)
      ;;
    workspace)
      [[ -n "${1:-}" ]] || return 0
      "$FZX_WORKSPACE_CMD" open ${WORKSPACE_CLIENT:+-c "$WORKSPACE_CLIENT"} "$1"
      ;;
    fetch)
      local out
      # stdout: the action's stderr goes to fzx's log
      # shellcheck disable=SC2016  # $1 is expanded by the sh -c script
      out="$(printf '%s\n' "$@" | xargs -r -d '\n' -P "${FZX_REPOS_JOBS:-8}" -I{} sh -c \
        'if git -C "$1" fetch --all --prune --quiet 2>&1; then printf "\033[32mfetched\033[0m %s\n" "$1"; else printf "\033[31mfailed\033[0m  %s\n" "$1"; fi' _ {})"
      printf '%s\n' "$out"
      [[ "$out" == *failed* ]] && failed=1
      repos::rescan "$@"
      ((failed)) && fzx::pause
      return 0
      ;;
    pull)
      for dir in "$@"; do
        printf '\e[1m%s\e[0m\n' "${dir/#$HOME/\~}"
        git -C "$dir" pull --ff-only || failed=1
      done
      repos::rescan "$@"
      fzx::pause
      return "$failed"
      ;;
    browse)
      for dir in "$@"; do
        url="$(repos::url "$dir")" || { printf 'repos: no origin remote: %s\n' "$dir" >&2; failed=1; continue; }
        xdg-open "$url" > /dev/null 2>&1 &
      done
      return "$failed"
      ;;
    rescan)
      printf 'scanning every repository...\n'
      repos::scanning && return 0
      repos::refresh force || :
      ;;
    *)
      printf 'repos: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" repos
  repos::action "$@"
}

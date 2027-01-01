#!/usr/bin/env bash
# dirs actions: bookmark directories (alt-m, asks each a name) and remove bookmarks (alt-x). What they change is
# $FZX_STATE_DIR/dirs/bookmarks; FZX_DIRS_BOOKMARKS is the user's config and stays as it is.

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh" || :

# dirs::_write_bookmarks: stdin as the bookmarks file, whole or not at all
dirs::_write_bookmarks() {
  local file tmp
  file="$(dirs::bookmarks_file)"
  mkdir -p -- "${file%/*}"
  fzx::mktemp tmp || return 1
  command cat > "$tmp" && mv -f -- "$tmp" "$file"
}

# dirs::_forget_views: the bookmarks views already read this session: they would show the old list
dirs::_forget_views() {
  [[ -n "${FZX_SESSION_DIR:-}" ]] && rm -f -- "$FZX_SESSION_DIR"/data/bookmarks* 2> /dev/null
  return 0
}

# dirs::mark <path>: ask a name (the directory's by default); the same name again moves the bookmark
dirs::mark() {
  local path="$1" name file
  [[ -d "$path" ]] || { printf 'dirs: not a directory: %s\n' "$path" >&2; return 1; }
  name="${path##*/}"
  fzx::tty_read -r -e -i "$name" -p $'\e[1mbookmark '"$(fzx::tilde "$path")"$' as\e[0m ' name < "${FZX_TTY:-/dev/tty}" || return 0
  name="${name//$'\t'/ }"
  [[ -n "${name// /}" ]] || return 0
  file="$(dirs::bookmarks_file)"
  {
    [[ -f "$file" ]] && awk -F'\t' -v n="$name" '$1 != n' "$file"
    printf '%s\t%s\n' "$name" "$path"
  } | dirs::_write_bookmarks
}

# dirs::unmark <path...>: remove the file's bookmarks of these directories; config's can only go from config
dirs::unmark() {
  local file path name rc=0
  file="$(dirs::bookmarks_file)"
  if [[ -f "$file" ]]; then
    printf '%s\n' "$@" | awk -F'\t' 'NR == FNR { gone[$0] = 1; next } !($2 in gone)' - "$file" | dirs::_write_bookmarks
  fi
  for path; do
    for name in "${!FZX_DIRS_BOOKMARKS[@]}"; do
      if [[ "${FZX_DIRS_BOOKMARKS[$name]/#\~/$HOME}" == "$path" ]]; then
        printf 'dirs: %s is in FZX_DIRS_BOOKMARKS: remove it from your config\n' "$name" >&2
        rc=1
      fi
    done
  done
  return "$rc"
}

# dirs::action <mark|unmark> <path...>
dirs::action() {
  local action="${1:-}" path rc=0
  shift
  case "$action" in
    mark)
      for path; do dirs::mark "$path" || rc=1; done
      ;;
    unmark) dirs::unmark "$@" || rc=1 ;;
    workspace)
      [[ -n "${1:-}" ]] || return 0
      "$FZX_WORKSPACE_CMD" open ${WORKSPACE_CLIENT:+-c "$WORKSPACE_CLIENT"} "$1"
      return
      ;;
    *)
      printf 'dirs: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
  dirs::_forget_views
  return "$rc"
}

# dirs::transform refresh: walk ~ again (dirs::all_listed runs this behind a list kept from last time), and when the
# list has changed, reload the screen if it still shows it
dirs::transform() {
  local file tmp lock mode=""
  [[ "${1:-}" == refresh ]] || { printf 'dirs: unknown transform: %s\n' "${1:-}" >&2; return 2; }
  dirs::all_file file
  # one walk at a time
  fzx::lock "$file.lock" lock || return 0
  fzx::mktemp tmp || return 1
  dirs::all {lock}>&- > "$tmp" 2> /dev/null
  # fd fails for a directory it may not read; a list came all the same
  if (($? > 1)) || [[ ! -s "$tmp" ]]; then
    rm -f -- "$tmp"
  elif cmp -s -- "$tmp" "$file"; then
    rm -f -- "$tmp"
    touch -- "$file"
  else
    mv -f -- "$tmp" "$file"
    fzx::state_get mode mode 2> /dev/null || mode=""
    if [[ "${mode:-all}" == all && -S "$FZX_SESSION_DIR/fzf.sock" ]]; then
      : > "$FZX_SESSION_DIR/state/dirs_fresh"
      fzx::require opts
      command curl -s -m 2 --unix-socket "$FZX_SESSION_DIR/fzf.sock" -X POST http://localhost \
        --data-binary "track-current+reload-sync($(fzx::cb source))" > /dev/null 2>&1 || :
    fi
  fi
  fzx::unlock "$lock"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" dirs
  dirs::action "$@"
}

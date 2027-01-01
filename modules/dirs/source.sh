#!/usr/bin/env bash
# dirs source. Lines are "absolute path<TAB>display".
# Mode from $FZX_MODE: all (every directory under ~, by fd), bookmarks (the ones marked with alt-m, in
# $FZX_STATE_DIR/dirs/bookmarks, and FZX_DIRS_BOOKMARKS from config; by name), parents (the directories above
# $PWD or --dir's, nearest first), stack (zsh's directory stack, as shell/fzx.zsh hands it over) and named
# (zsh's `hash -d` names, from the shell module's dump).
# Frecent and recently visited directories are modes of the recent module. Module args are query words:
# they become the fzf query (all) or filter the names and paths (the other modes).

# dirs::args [--dir DIR] [words...]: DIRS_DIR and the array DIRS_WORDS
dirs::args() {
  declare -g DIRS_DIR="" DIRS_WORDS=()
  while (($#)); do
    if [[ "$1" == --dir ]]; then
      DIRS_DIR="${2:-}"
      shift
      (($#)) && shift
    else
      DIRS_WORDS+=("$1")
      shift
    fi
  done
}

# dirs::parents: "N<TAB>path" for each directory above DIRS_DIR ($PWD), nearest first, N how many levels up
dirs::parents() {
  local d="${DIRS_DIR:-$PWD}" n=0
  d="$(cd -- "$d" 2> /dev/null && pwd)" || { printf 'dirs: not a directory: %s\n' "$DIRS_DIR" >&2; return 2; }
  while [[ "$d" != / ]]; do
    d="${d%/*}"
    d="${d:-/}"
    printf '%s\t%s\n' "$((n += 1))" "$d"
  done
}

# dirs::stack: "N<TAB>path" for each entry of zsh's directory stack, as `dirs -v` numbers them (0, the current
# directory, left out): FZX_DIRSTACK, the one of the shell fzx started from, else the file the last shell to
# change directory wrote (shell/fzx.zsh)
dirs::stack() {
  local file="$FZX_STATE_DIR/shell/dirstack"
  if [[ -n "${FZX_DIRSTACK+x}" ]]; then
    printf '%s\n' "$FZX_DIRSTACK"
  elif [[ -f "$file" ]]; then
    command cat -- "$file"
  fi | awk 'NF { printf "%d\t%s\n", ++n, $0 }'
}

# dirs::named: "name<TAB>path" of zsh's named directories (hash -d), by name, from the shell module's dump
dirs::named() {
  local dump="$FZX_STATE_DIR/shell/dump.tsv"
  [[ -f "$dump" ]] || return 0
  awk -F'\t' '$1 == "named" { print $2 "\t" $3 }' "$dump"
}

# dirs::words_filter: the "name<TAB>path" lines holding every word of DIRS_WORDS, in any case
dirs::words_filter() {
  awk -v words="${DIRS_WORDS[*]}" 'BEGIN { n = split(tolower(words), w, " ") }
    { s = tolower($0); for (i = 1; i <= n; i++) if (!index(s, w[i])) next; print }'
}

# fd is packaged as fdfind on Debian/Ubuntu
dirs::has_fd() { command -v fd > /dev/null || command -v fdfind > /dev/null; }
dirs::fd() {
  if command -v fd > /dev/null; then command fd "$@"; else command fdfind "$@"; fi
}

# what the list of every directory says when it has none
DIRS_NONE="no directories under ~ (FZX_DIRS_ALL_EXCLUDES leaves some out)"

# dirs::all_file <var>: where the list of every directory is kept between opens, by what decides it
dirs::all_file() {
  local _s="$HOME|${FZX_DIRS_ALL_DEPTH:-}|${FZX_DIRS_ALL_EXCLUDES[*]}|${FZX_PRETTY:-}|${FZX_COLORS[dim]:-}"
  _s="$(cksum <<< "$_s")"
  printf -v "$1" '%s' "$FZX_CACHE_DIR/dirs/all.${_s%% *}"
}

# dirs::all_listed: dirs::all in a session: the first listing is the one kept from last time, at once, while a
# process of its own walks ~ again and reloads the list if it changed (dirs::transform refresh); ctrl-r walks
dirs::all_listed() {
  local file st="$FZX_SESSION_DIR/state" tmp ps
  dirs::all_file file
  if [[ -s "$file" ]] && { [[ -f "$st/dirs_fresh" ]] || [[ ! -f "$st/dirs_listed" ]]; }; then
    if [[ -f "$st/dirs_fresh" ]]; then
      rm -f -- "$st/dirs_fresh"
    elif ! fzx::file_fresh "$file" "${FZX_DIRS_ALL_TTL:-60}"; then
      setsid "$FZX_BIN" _cb transform refresh < /dev/null > /dev/null 2>&1 &
      disown
    fi
    : > "$st/dirs_listed"
    command cat -- "$file"
    return
  fi
  : > "$st/dirs_listed"
  mkdir -p -- "${file%/*}"
  fzx::mktemp tmp || return 1
  # -p: kept whole though fzf stops reading
  dirs::all | fzx::tee -p -- "$tmp" 2> /dev/null
  ps=("${PIPESTATUS[@]}")
  # fd fails for a directory it may not read; a list came all the same
  if [[ -s "$tmp" && "${ps[0]}" == [01] ]]; then mv -f -- "$tmp" "$file"; else rm -f -- "$tmp"; fi
  return "${ps[0]}"
}

# dirs::all_kept: dirs::all outside a session (fzx rows, a shell completion): the list kept from the last walk
# when there is one, at once, renewed behind it by a walk of its own once older than FZX_DIRS_ALL_TTL; else a walk
dirs::all_kept() {
  local file i
  dirs::all_file file
  if [[ -s "$file" ]]; then
    command cat -- "$file"
    fzx::file_fresh "$file" "${FZX_DIRS_ALL_TTL:-60}" && return 0
    dirs::_walk_kept "$file"
    return 0
  fi
  # none kept yet: one walk, detached, so it is kept even when fzx rows' timeout stops this first call (a walk of
  # ~ can take longer); the list once it is there (at most 10 minutes, a walk that died: nothing)
  dirs::_walk_kept "$file"
  for ((i = 0; i < 6000; i++)); do
    [[ -s "$file" ]] && { command cat -- "$file"; return 0; }
    if ((i >= 20)) && ! compgen -G "$file.walk.*" > /dev/null; then
      # (one that ended since the look at the list)
      [[ -s "$file" ]] && { command cat -- "$file"; return 0; }
      fzx::note_row 1 "$DIRS_NONE"
      return 0
    fi
    sleep 0.1
  done
  return 1
}

# dirs::_walk_kept <file>: a walk into the kept list, detached (fzx::detach), unless one is under way (its temp file)
dirs::_walk_kept() {
  compgen -G "$1.walk.*" > /dev/null && return 0
  fzx::detach dirs::_walk_into "$1"
}

# dirs::_walk_into <file>: dirs::all into the file, through a temp file beside it (removed however it ends)
dirs::_walk_into() {
  mkdir -p -- "${1%/*}" || return
  trap 'rm -f -- "$1.walk.$BASHPID"' EXIT
  dirs::all > "$1.walk.$BASHPID" && [[ -s "$1.walk.$BASHPID" ]] && mv -f -- "$1.walk.$BASHPID" "$1"
}

# dirs::all: every directory under ~ as "path<TAB>display", streamed (fd found them: no existence check)
dirs::all() {
  local args=(--hidden --follow --one-file-system --type d --color=never) ex dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" rst=$'\e[0m'
  [[ -n "${FZX_DIRS_ALL_DEPTH:-}" ]] && args+=(--max-depth "$FZX_DIRS_ALL_DEPTH")
  for ex in "${FZX_DIRS_ALL_EXCLUDES[@]}"; do args+=(--exclude "$ex"); done
  fzx::require pretty
  if fzx::pretty_on; then
    dirs::fd "${args[@]}" . "$HOME" | fzx::pretty "$HOME"
  else
    dirs::fd "${args[@]}" . "$HOME" | awk -v home="$HOME/" -v dim="$dim" -v rst="$rst" '
      { path = $0; sub(/\/$/, "", path); rel = substr(path, 1, length(home)) == home ? substr(path, length(home) + 1) : path
        n = split(rel, parts, "/"); printf "%s\t%s%s%s%s\n", path, dim, substr(rel, 1, length(rel) - length(parts[n])), rst, parts[n] }'
  fi
  return "${PIPESTATUS[0]}"
}

# dirs::format [note]: "name<TAB>path" lines -> "path<TAB>display" (missing directories dropped; none: the
# note row, after the header); the column
# FZX_SORT orders by (bookmarks: name or path) is drawn in FZX_COLORS[sorted] as well; a header row
# (FZX_SORT_HEADER, lib/header.sh) names the columns first. Names are right-aligned to the widest (7 to 24
# characters; a longer one is cut with an ellipsis)
dirs::format() {
  local dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" rst=$'\e[0m' hl=$'\e['"${FZX_COLORS[sorted]:-4}m" hn="" hp=""
  local input w
  case "${FZX_SORT:-}" in name) hn="$hl" ;; path) hp="$hl" ;; esac
  input="$(cat)"
  w="$(LC_ALL=C.UTF-8 awk -F'\t' '{ if (length($1) > w) w = length($1) } END { print (w < 7 ? 7 : w > 24 ? 24 : w) }' <<< "$input")"
  fzx::require pretty header
  fzx::header_print 1 "$([[ "${FZX_SORT:-}" == path ]] && echo PATH || echo NAME)" NAME "$w" 1 "" 0 0 PATH 0 0
  if [[ -z "$input" ]]; then
    [[ -z "${1:-}" ]] || fzx::note_row 1 "$1"
    return 0
  fi
  if fzx::pretty_on; then
    # prettypath's display of each path, appended as a third column (fzx::pretty_field)
    fzx::pretty_field 2 --dirs <<< "$input" |
      LC_ALL=C.UTF-8 awk -F'\t' -v dim="$dim" -v rst="$rst" -v hn="$hn" -v hp="$hp" -v w="$w" '
        { path = $2; if (path != "/") sub(/\/$/, "", path); disp = $3
          if (hp != "") { gsub(/\033\[0m/, "&" hp, disp); disp = hp disp rst }
          name = length($1) > w ? substr($1, 1, w - 1) "…" : $1
          printf "%s\t%s%*s%s%s  %s\n", path, dim, w - length(name), "", hn name, rst, disp }' |
      while IFS= read -r line; do
        [[ -d "${line%%$'\t'*}" ]] && printf '%s\n' "$line"
      done
    return 0
  fi
  LC_ALL=C.UTF-8 awk -F'\t' -v home="$HOME" -v dim="$dim" -v rst="$rst" -v hn="$hn" -v hp="$hp" -v w="$w" '
    { path = $2; shown = path
      if (shown == home || index(shown, home "/") == 1) shown = "~" substr(shown, length(home) + 1)
      n = split(shown, parts, "/"); name = parts[n]; parent = substr(shown, 1, length(shown) - length(name))
      key = length($1) > w ? substr($1, 1, w - 1) "…" : $1
      printf "%s\t%s%*s%s%s  %s%s%s%s%s\n", path, dim, w - length(key), "", hn key, rst, dim, hp parent, rst, hp name, rst }' <<< "$input" |
    while IFS= read -r line; do
      [[ -d "${line%%$'\t'*}" ]] && printf '%s\n' "$line"
    done
}

# dirs::bookmarks_file: where alt-m keeps them, "name<TAB>path" per line
dirs::bookmarks_file() { printf '%s/dirs/bookmarks' "$FZX_STATE_DIR"; }

# dirs::bookmarks: "name<TAB>path" of config's and the file's, by name; the file's win a name both have, and
# ~ is expanded
dirs::bookmarks() {
  local name path file
  local -A all=()
  for name in "${!FZX_DIRS_BOOKMARKS[@]}"; do all[$name]="${FZX_DIRS_BOOKMARKS[$name]}"; done
  file="$(dirs::bookmarks_file)"
  if [[ -f "$file" ]]; then
    while IFS=$'\t' read -r name path; do
      [[ -n "$name" && -n "$path" ]] && all[$name]="$path"
    done < "$file"
  fi
  for name in "${!all[@]}"; do
    printf '%s\t%s\n' "$name" "${all[$name]/#\~/$HOME}"
  done
}

# dirs::source [--dir DIR] [query words...]
# dirs::_empty <mode>: why the mode lists nothing (the words typed, when any, filtered everything out)
dirs::_empty() {
  local why mk
  case "$1" in
    bookmarks)
      fzx::require keys
      fzx::action_hint action mark mk alt-m
      why="no bookmarks: $mk in the all mode keeps the directories marked (FZX_DIRS_BOOKMARKS for fixed ones)"
      ;;
    named) why="no named directories (zsh's hash -d, from shell/fzx.zsh's dump)" ;;
    stack) why="the directory stack is empty (zsh's pushd, from shell/fzx.zsh)" ;;
    parents) why="no parent directories" ;;
  esac
  ((${#DIRS_WORDS[@]})) && why="no directory matches ${DIRS_WORDS[*]}"
  printf '%s\n' "$why"
}

dirs::source() {
  dirs::args "$@"
  case "${FZX_MODE:-all}" in
    # already "path<TAB>display", and too long for dirs::format's existence check
    all)
      if [[ -n "${FZX_SESSION_DIR:-}" && -d "$FZX_SESSION_DIR/state" ]]; then
        dirs::all_listed | fzx::or_note 1 "$DIRS_NONE"
        return "${PIPESTATUS[0]}"
      fi
      dirs::all_kept
      ;;
    bookmarks | named)
      "dirs::$FZX_MODE" | sort -t $'\t' -k"$([[ "${FZX_SORT:-name}" == path ]] && echo 2 || echo 1)" |
        dirs::words_filter | dirs::format "$(dirs::_empty "$FZX_MODE")"
      ;;
    # in an order of their own: no sort marks a column
    parents | stack) "dirs::$FZX_MODE" | dirs::words_filter | FZX_SORT="" dirs::format "$(dirs::_empty "$FZX_MODE")" ;;
    *)
      printf 'dirs: unknown mode: %s (frecent directories are in the recent module)\n' "$FZX_MODE" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" dirs
  dirs::source "$@"
}

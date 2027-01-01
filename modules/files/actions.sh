#!/usr/bin/env bash
# files actions, and grep mode's filter transform

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# files::trash <path...>: into the trash through trash-put, else gio trash; each path once (grep mode passes
# one per match). / and $HOME are refused.
files::trash() {
  local p tool
  local -a paths=()
  local -A seen=()
  if command -v trash-put > /dev/null; then
    tool=trash-put
  elif command -v gio > /dev/null; then
    tool=gio
  else
    printf 'files: trash: neither trash-put nor gio is installed\n' >&2
    return 1
  fi
  for p in "$@"; do
    [[ -n "$p" && -z "${seen[$p]:-}" ]] || continue
    seen[$p]=1
    if [[ "$p" == / || "${p%/}" == "${HOME%/}" ]]; then
      printf 'files: trash: refusing %s\n' "$p" >&2
      return 2
    fi
    paths+=("$p")
  done
  ((${#paths[@]})) || return 0
  if [[ "$tool" == trash-put ]]; then
    command trash-put -- "${paths[@]}"
  else
    command gio trash -- "${paths[@]}"
  fi
}

# files::_session_term: FILES_DIR and FILES_TERM from the session's arguments (the replace screen's)
files::_session_term() {
  fzx::require session
  fzx::session_args
  files::args "${FZX_ARGS[@]}" || return
  files::base "$FILES_DIR" || return
  [[ -n "$FILES_TERM" ]] || { printf 'files: no term to replace\n'; return 2; }
}

# files::_replace_file <file> <replacement> <lines...>: the file with the term replaced on those lines only,
# on stdout. ripgrep rewrites the whole file (--passthru), so its regex and capture groups ($1) are what the
# rows showed; the given lines come from its output, the others stay. Fails when the line count changed
files::_replace_file() {
  local file="$1" repl="$2" new mflags=()
  shift 2
  files::match_flags mflags
  fzx::mktemp new || return
  command rg --no-config --passthru --no-line-number --no-filename --color=never --smart-case "${mflags[@]}" \
    --replace "$repl" -- "$FILES_TERM" "$file" > "$new"
  awk -v lines="$*" 'BEGIN { n = split(lines, l, " "); for (i = 1; i <= n; i++) want[l[i]] = 1 }
    NR == FNR { new[FNR] = $0; nn = FNR; next }
    { print (FNR in want && FNR <= nn) ? new[FNR] : $0; no = FNR }
    END { if (no != nn) exit 3 }' "$new" "$file"
  local rc=$?
  rm -f -- "$new"
  return "$rc"
}

# files::replace_apply <replacement> <paths...> -- <lines...>: the replacement into the selected matches
# (FZF_SELECT_COUNT 0: every match of the term), after a question naming how many lines in how many files.
# Each changed file is copied first into a new backup under $FZX_STATE_DIR/files/replace (undo puts the
# newest back), then written in place (cat >, so its mode, owner and links stay); a file whose last line had
# no newline keeps it that way
files::replace_apply() {
  local repl="${1-}" paths=() lines=() p i n=0 rc=0
  shift
  files::_session_term || { fzx::pause; return 2; }
  while (($#)) && [[ "$1" != -- ]]; do paths+=("$1"); shift; done
  (($#)) && shift
  lines=("$@")
  if [[ "${FZF_SELECT_COUNT:-0}" == 0 ]]; then
    paths=() lines=()
    while IFS=$'\t' read -r p i; do paths+=("$p") lines+=("$i"); done < <(files::replace_matches "$FILES_TERM")
  fi
  ((${#paths[@]})) || { printf 'files: nothing to replace\n'; fzx::pause; return 0; }
  ((${#paths[@]} == ${#lines[@]})) || { printf 'files: replace: paths and lines do not pair up\n' >&2; return 2; }
  # names of one file (hard links, a symlink and its target) are one entry, under the first: a second pass would
  # replace in what the first wrote
  local -A per=() name=() first=()
  local order=() ino total=0
  for ((i = 0; i < ${#paths[@]}; i++)); do
    p="${paths[i]}"
    if [[ -z "${name[$p]+x}" ]]; then
      ino="$(stat -L -c %d:%i -- "$p" 2> /dev/null)" || ino="$p"
      [[ -n "${first[$ino]+x}" ]] || { first[$ino]="$p"; order+=("$p"); }
      name[$p]="${first[$ino]}"
    fi
    p="${name[$p]}"
    [[ " ${per[$p]:-}" == *" ${lines[i]} "* ]] && continue
    per[$p]+="${lines[i]} "
    total=$((total + 1))
  done
  fzx::require builtin
  local what="replace ${FILES_TERM@Q} with ${repl@Q}"
  [[ -z "$repl" ]] && what="delete ${FILES_TERM@Q} (the replacement is empty)"
  fzx::confirm "$what" "in $total lines of ${#order[@]} files?" || return 0
  local dir out k=0 old bom
  # names sort by time (glob order): the newest is the last
  dir="${FZX_STATE_DIR}/files/replace/$(date +%Y%m%d-%H%M%S.%N)"
  mkdir -p -- "$dir" || return
  printf '%s\t%s\n' "$FILES_TERM" "$repl" > "$dir/what"
  for p in "${order[@]}"; do
    # ripgrep reads UTF-16 and writes UTF-8: its lines cannot go between the file's own
    bom="$(head -c 3 -- "$p" | od -An -tx1 | tr -d ' \n')"
    if [[ "$bom" == fffe* || "$bom" == feff* ]]; then
      printf 'files: %s: UTF-16, left as it was\n' "$p"
      rc=1
      continue
    fi
    fzx::mktemp out || return
    # shellcheck disable=SC2086  # the line numbers as words
    if ! files::_replace_file "$p" "$repl" ${per[$p]} > "$out"; then
      printf 'files: %s: the replacement changes its line count; left as it was\n' "$p"
      rm -f -- "$out"
      rc=1
      continue
    fi
    # ripgrep drops a UTF-8 byte order mark: with a match on line 1 it is put back
    if [[ "$bom" == efbbbf && "$(head -c 3 -- "$out" | od -An -tx1 | tr -d ' \n')" != efbbbf ]]; then
      { printf '\xef\xbb\xbf'; command cat -- "$out"; } > "$out.bom" && mv -f -- "$out.bom" "$out"
    fi
    # the file had no newline at its end: neither does the result
    [[ -s "$p" && -n "$(tail -c1 -- "$p")" ]] && truncate -s -1 -- "$out"
    if cmp -s -- "$out" "$p"; then rm -f -- "$out"; continue; fi
    k=$((k + 1))
    cp -p -- "$p" "$dir/$k" || { rm -f -- "$out"; rc=1; continue; }
    cat -- "$out" > "$p" || rc=1
    rm -f -- "$out"
    printf '%s\t%s\t%s\n' "$k" "$(sha256sum < "$p" | cut -d' ' -f1)" "$p" >> "$dir/files"
    n=$((n + $(wc -w <<< "${per[$p]}")))
  done
  if ((k == 0)); then
    rm -rf -- "$dir"
    printf 'nothing changed\n'
  else
    printf 'replaced %s lines in %s files (the undo action puts them back)\n' "$n" "$k"
    # keep the newest FZX_FILES_REPLACE_KEEP backups
    old=("${FZX_STATE_DIR}"/files/replace/*/)
    while ((${#old[@]} > ${FZX_FILES_REPLACE_KEEP:-20})); do
      rm -rf -- "${old[0]}"
      old=("${old[@]:1}")
    done
  fi
  ((rc)) && fzx::pause
  return "$rc"
}

# files::replace_undo: put back the files the newest replacement changed, after a question naming it, each
# only while it is as the replacement left it (else it is named and left alone); the backup goes once every file
# is back; files left alone (changed since, or a failed write) keep theirs, named in the backup's list
files::replace_undo() {
  local dir k sum p cur put=0 kept=0 line
  local all=() left=()
  shopt -s nullglob
  all=("${FZX_STATE_DIR}"/files/replace/*/)
  shopt -u nullglob
  ((${#all[@]})) && dir="${all[-1]}"
  [[ -n "$dir" && -f "$dir/files" ]] || { printf 'files: no replacement to undo\n'; fzx::pause; return 0; }
  dir="${dir%/}"
  local term="" repl="" n
  IFS=$'\t' read -r term repl < "$dir/what" || :
  n="$(wc -l < "$dir/files")"
  fzx::require builtin
  fzx::confirm "undo: replace ${term@Q} with ${repl@Q}" "put back $n files?" || return 0
  while IFS= read -r line; do
    IFS=$'\t' read -r k sum p <<< "$line"
    cur="$(sha256sum < "$p" 2> /dev/null | cut -d' ' -f1)"
    if [[ "$cur" != "$sum" ]]; then
      printf 'files: %s changed since the replacement: left as it is\n' "$p"
    elif cat -- "$dir/$k" > "$p"; then
      put=$((put + 1))
      continue
    else
      printf 'files: %s could not be written: left as it is\n' "$p"
    fi
    kept=$((kept + 1))
    left+=("$line")
  done < "$dir/files"
  if ((kept)); then
    # the copies of the files left alone stay: their only copy from before the replacement
    printf '%s\n' "${left[@]}" > "$dir/files"
    printf 'put back %s files, %s left alone; their copies from before are kept in %s\n' "$put" "$kept" "$dir"
    fzx::pause
  else
    rm -rf -- "$dir"
    printf 'put back %s files\n' "$put"
  fi
  return 0
}

# files::_unique <array var> <path...>: the paths, each once (grep mode has one per match), in order
files::_unique() {
  local -n _un="$1"
  local _p
  local -A _seen=()
  shift
  _un=()
  for _p; do
    [[ -n "$_p" && -z "${_seen[$_p]:-}" ]] || continue
    _seen[$_p]=1
    _un+=("$_p")
  done
}

# files::put <directory>: the dest screen's enter: its files moved or copied into the directory, after a question.
# One the directory has already is left where it is; FILES_FROM.done says something went (files::transform put-done)
files::put() {
  local dest="${1:-}" p what tool=(mv -n) rc=0
  local paths=() go=()
  local -A named=()
  fzx::require session builtin
  fzx::session_args
  files::args "${FZX_ARGS[@]}" || return
  rm -f -- "$FILES_FROM.done"
  [[ -d "$dest" ]] || { printf 'files: not a directory: %s\n' "$dest"; fzx::pause; return 1; }
  mapfile -d '' -t paths < "$FILES_FROM"
  for p in "${paths[@]}"; do
    if [[ ! -e "$p" && ! -L "$p" ]]; then
      printf 'files: gone: %s\n' "$p"
    elif [[ -e "${dest%/}/${p##*/}" || -L "${dest%/}/${p##*/}" ]]; then
      printf 'files: already there, left alone: %s\n' "${dest%/}/${p##*/}"
    elif [[ -n "${named[${p##*/}]:-}" ]]; then
      # from different directories; mv -n would skip the second and say nothing
      printf 'files: two of one name, left alone: %s\n' "$p"
    else
      named[${p##*/}]=1
      go+=("$p")
      continue
    fi
    rc=1
  done
  ((${#go[@]})) || { fzx::pause; return 1; }
  files::_what what "${go[@]}"
  fzx::confirm "$FILES_OP $what" "to $(fzx::tilde "$dest")?" || return 0
  [[ "$FILES_OP" == copy ]] && tool=(cp -a)
  command "${tool[@]}" -t "$dest" -- "${go[@]}" || rc=1
  if [[ "$FILES_OP" == move ]]; then
    # mv -n says nothing about a name taken meanwhile
    for p in "${go[@]}"; do
      [[ -e "$p" || -L "$p" ]] || continue
      printf 'files: not moved: %s\n' "$p"
      rc=1
    done
  fi
  : > "$FILES_FROM.done"
  ((rc)) && fzx::pause
  return "$rc"
}

# files::rename_pairs <from...> -- <to...>: each path to its new name, or none of them: the new names must be
# different, free (or one of the paths being renamed, as in a swap), and not under one another's path. A name
# without a leading / or ~/ is in the path's own directory; directories missing on the way are made
files::rename_pairs() {
  local from=() to=() f t i j dir tmp n=0 rc=0 chain=""
  local -A was=() taken=()
  while (($#)) && [[ "$1" != -- ]]; do from+=("$1"); shift; done
  shift
  for t; do
    f="${from[n]}"
    n=$((n + 1))
    # shellcheck disable=SC2088  # as typed
    case "$t" in
      /*) ;;
      "~" | "~/"*) t="$HOME${t#\~}" ;;
      *) t="${f%/*}/$t" ;;
    esac
    [[ "$t" == / ]] || t="${t%/}"
    to+=("$t")
  done
  ((${#from[@]} == ${#to[@]})) || { printf 'files: %s paths and %s names: nothing renamed\n' "${#from[@]}" "${#to[@]}"; return 2; }
  # only those that change
  local f2=() t2=()
  for ((i = 0; i < ${#from[@]}; i++)); do
    [[ "${from[i]}" == "${to[i]}" ]] && { taken[${to[i]}]=1; continue; }
    f2+=("${from[i]}") t2+=("${to[i]}")
    was[${from[i]}]=1
  done
  from=("${f2[@]}") to=("${t2[@]}")
  for ((i = 0; i < ${#from[@]}; i++)); do
    f="${from[i]}" t="${to[i]}"
    [[ -e "$f" || -L "$f" ]] || { printf 'files: gone: %s: nothing renamed\n' "$f"; return 1; }
    [[ -z "${taken[$t]:-}" ]] || { printf 'files: two would be %s: nothing renamed\n' "$t"; return 1; }
    taken[$t]=1
    if [[ -n "${was[$t]:-}" ]]; then
      chain=1
    elif [[ -e "$t" || -L "$t" ]]; then
      printf 'files: already there: %s: nothing renamed\n' "$t"
      return 1
    fi
  done
  # a path and one inside it, and names exchanged too: too much at once
  if [[ -n "$chain" ]]; then
    for f in "${from[@]}"; do
      for t in "${from[@]}"; do
        [[ "$t" == "$f"/* ]] || continue
        printf 'files: %s is inside %s, and names are exchanged: rename them in two steps\n' "$t" "$f"
        return 1
      done
    done
  fi
  # a path and one inside it: the outer first, then the inner from where that took it; what its new name has of the
  # outer's old name moved too (foo/a to bar/a and foo/a to foo/b both leave bar with it)
  local order=() temps=() new moved=()
  if [[ -z "$chain" ]]; then
    mapfile -t order < <(for i in "${!from[@]}"; do f="${from[i]//[^\/]/}"; printf '%s\t%s\n' "${#f}" "$i"; done | sort -k1,1n -k2,2n | cut -f2)
    # where each is by the time its turn comes; refused before anything moves when something is there
    local was_at=()
    for i in "${order[@]}"; do
      f="${from[i]}" t="${to[i]}" new="${to[i]}"
      for j in "${moved[@]}"; do
        # in what was there before: to check the name is free
        [[ "$t" != "${to[j]}"/* ]] || was_at[i]="${was_at[j]:-${from[j]}}/${t#"${to[j]}"/}"
        [[ "$f" != "${from[j]}"/* ]] || f="${to[j]}/${f#"${from[j]}"/}"
        [[ "$new" != "${from[j]}"/* ]] || new="${to[j]}/${new#"${from[j]}"/}"
      done
      tmp="${was_at[i]:-}"
      if [[ -n "$tmp" && -z "${was[$tmp]:-}" ]] && [[ -e "$tmp" || -L "$tmp" ]]; then
        printf 'files: already there: %s: nothing renamed\n' "$t"
        return 1
      fi
      from[i]="$f" to[i]="$new"
      moved+=("$i")
    done
    for i in "${order[@]}"; do
      f="${from[i]}" t="${to[i]}"
      [[ "$f" != "$t" ]] || continue
      dir="${t%/*}"
      [[ -d "${dir:-/}" ]] || mkdir -p -- "$dir"
      if ! command mv -nT -- "$f" "$t" || [[ -e "$f" || -L "$f" ]]; then
        printf 'files: not renamed: %s to %s\n' "$f" "$t"
        rc=1
      fi
    done
    return "$rc"
  fi
  # names exchanged: a name another path still has is reached through a temporary one
  mapfile -t order < <(for i in "${!from[@]}"; do f="${from[i]//[^\/]/}"; printf '%s\t%s\n' "${#f}" "$i"; done | sort -k1,1nr -k2,2n | cut -f2)
  for i in "${order[@]}"; do
    [[ -n "${was[${to[i]}]:-}" ]] || continue
    tmp="${from[i]%/*}/.fzx-rename.$BASHPID.$i"
    command mv -nT -- "${from[i]}" "$tmp" || return
    temps+=("$i")
    from[i]="$tmp"
  done
  for j in direct temp; do
    for i in "${order[@]}"; do
      [[ " ${temps[*]} " == *" $i "* ]] && t=temp || t=direct
      [[ "$t" == "$j" ]] || continue
      dir="${to[i]%/*}"
      [[ -d "${dir:-/}" ]] || mkdir -p -- "$dir"
      # mv -n says nothing about a name taken meanwhile
      if ! command mv -nT -- "${from[i]}" "${to[i]}" || [[ -e "${from[i]}" || -L "${from[i]}" ]]; then
        printf 'files: not renamed: %s to %s\n' "${from[i]}" "${to[i]}"
        rc=1
      fi
    done
  done
  return "$rc"
}

# files::rename <path...>: one: its name asked, the old one to edit; several: their paths edited as a list in
# $EDITOR, a line each, then a question
files::rename() {
  local paths=() to=() text="" name p n=0 i
  files::_unique paths "$@"
  ((${#paths[@]})) || return 0
  fzx::require builtin
  for p in "${paths[@]}"; do
    [[ "$p" != / && "$p" != "${HOME%/}" && "$p" != *$'\n'* ]] || { printf 'files: rename: refusing %s\n' "$p"; fzx::pause; return 2; }
  done
  if ((${#paths[@]} == 1)); then
    p="${paths[0]}"
    fzx::tty_read -r -e -i "${p##*/}" -p $'\e[1mrename '"$(fzx::tilde "$p")"$' to\e[0m ' name < "${FZX_TTY:-/dev/tty}" || return 0
    [[ -n "${name// /}" && "$name" != "${p##*/}" ]] || return 0
    to=("$name")
  else
    fzx::edit_text text < <(printf '%s\n' "${paths[@]}") || return 0
    mapfile -t to <<< "${text%$'\n'}"
    if ((${#to[@]} != ${#paths[@]})); then
      printf 'files: %s lines for %s paths (each stays on its line): nothing renamed\n' "${#to[@]}" "${#paths[@]}"
      fzx::pause
      return 2
    fi
    for i in "${!to[@]}"; do
      [[ -n "${to[i]// /}" ]] || { printf 'files: an empty line: nothing renamed\n'; fzx::pause; return 2; }
      [[ "${to[i]}" == "${paths[i]}" ]] && continue
      printf '%s\n  -> %s\n' "$(fzx::tilde "${paths[i]}")" "$(fzx::tilde "${to[i]}")"
      n=$((n + 1))
    done
    ((n)) || return 0
    fzx::confirm "rename" "these $n?" || return 0
  fi
  files::rename_pairs "${paths[@]}" -- "${to[@]}" || { fzx::pause; return 1; }
}

# files::new: a file made under the base directory, or a directory for a name ending in /, with the directories
# on the way
files::new() {
  local name path
  fzx::require session
  if [[ -n "${FZX_SESSION_DIR:-}" ]]; then fzx::session_args; else FZX_ARGS=(); fi
  files::args "${FZX_ARGS[@]}" || return
  files::base "$FILES_DIR" || return
  fzx::tty_read -r -e -p $'\e[1mnew in '"$(fzx::tilde "$FILES_BASE")"$' (a directory ends in /)\e[0m ' name < "${FZX_TTY:-/dev/tty}" || return 0
  [[ -n "${name// /}" ]] || return 0
  # shellcheck disable=SC2088  # as typed
  case "$name" in
    /*) path="$name" ;;
    "~/"*) path="$HOME/${name#\~/}" ;;
    *) path="${FILES_BASE%/}/$name" ;;
  esac
  if [[ -e "$path" || -L "$path" ]]; then
    printf 'files: already there: %s\n' "$path"
    fzx::pause
    return 1
  fi
  if [[ "$path" == */ ]]; then
    mkdir -p -- "$path"
  else
    mkdir -p -- "${path%/*}/" && (set -o noclobber && : > "$path")
  fi || { fzx::pause; return 1; }
}

# files::action edit <path...> | (grep mode) edit <path> <line> | (piped lines) edit <path...> -- <line...>: open
# in $EDITOR (foreground);
# files::action trash <path...>: files::trash
files::action() {
  local action="${1:-}"
  shift
  case "$action:${FZX_MODE:-files}" in
    trash:*) files::trash "$@" ;;
    rename:*) files::rename "$@" ;;
    new:*) files::new ;;
    put:dest) files::put "$@" ;;
    put:*) printf 'files: put is the dest screen'"'"'s (%s, %s)\n' "${FZX_KEYS[files.move]:-alt-M}" "${FZX_KEYS[files.copy]:-alt-C}" >&2; return 2 ;;
    edit:grep | edit:replace)
      local editor=()
      declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
      fzx::require go
      fzx::go_editor editor
      "${editor[@]}" "+${2:-1}" -- "$1"
      ;;
    apply:replace) files::replace_apply "$@" ;;
    apply:*) printf 'files: apply is the replace screen'"'"'s (%s in grep)\n' "${FZX_KEYS[files.replace]:-alt-s}" >&2; return 2 ;;
    undo:grep | undo:replace) files::replace_undo ;;
    undo:*) printf 'files: undo puts back a replacement: from grep or its replace screen\n' >&2; return 2 ;;
    edit:*)
      (($#)) || return 0
      local editor=()
      # piped lines (files::stdin_rows): "paths... -- lines...": one at its line (a grep hit), several opened whole
      local i paths=() lines=() into=paths
      for i in "$@"; do
        if [[ "$i" == -- && "$into" == paths ]]; then into=lines; elif [[ "$into" == paths ]]; then paths+=("$i"); else lines+=("$i"); fi
      done
      if [[ "$into" == lines ]]; then
        ((${#paths[@]})) || return 0
        set -- "${paths[@]}"
        ((${#paths[@]} == 1)) && [[ "${lines[0]:-}" =~ ^[0-9]+$ ]] && set -- "+${lines[0]}" -- "${paths[0]}"
      fi
      declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
      fzx::require go
      fzx::go_editor editor
      if [[ "${1:-}" == +* ]]; then "${editor[@]}" "$@"; else "${editor[@]}" -- "$@"; fi
      ;;
    *)
      printf 'files: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

# files::_header <text> <var>: the action that makes text the module's header. In the footer position
# change-header; in the header position the component line sits above it and in-place refreshes rebuild
# both from meta/header, so the text goes there and the header callback draws them.
files::_header() {
  if [[ "${FZX_HEADER_POSITION:-footer}" == header ]]; then
    fzx::meta_set header "$1"
    printf -v "$2" 'transform-header(%s)' "$(fzx::cb header)"
  else
    fzx::action_arg change-header "$1" "$2" || printf -v "$2" '%s' "change-header()"
  fi
}

# files::transform replace: in grep mode, alt-s: the replace screen for the term (the frozen one while fzf
# filters the matches, else the query), a child session: back returns to grep
files::_transform_replace() {
  local term="${FZF_QUERY:-}"
  [[ "${FZX_MODE:-}" == grep ]] || return 0
  fzx::session_args
  files::args "${FZX_ARGS[@]}" || return
  files::base "$FILES_DIR" || return
  files::grep_term term
  [[ -n "$term" ]] || { printf 'bell'; return 0; }
  fzx::require nav
  fzx::nav goto files:replace "$FILES_BASE" --term "$term"
}

# files::transform flags: alt-a in files, dirs and grep: the args screen for the mode's tool (fd or rg), a
# child session: esc returns to this one unchanged
files::_transform_flags() {
  local tool
  fzx::session_args
  files::args "${FZX_ARGS[@]}" || return
  files::base "$FILES_DIR" || return
  files::mode_tool "${FZX_MODE:-files}" tool
  [[ -n "$tool" ]] || { printf 'bell'; return 0; }
  fzx::require nav
  fzx::nav goto files:args "$FILES_BASE" --tool "$tool"
}

# files::transform flags-apply: enter on the args screen: the query's flags, when every one is allowed, saved
# for the session tree and back to the screen they are for (it starts again, so its rows follow them); a
# refused one rings the bell and says why in the header, the screen staying open
files::_transform_flags_apply() {
  local text="${FZF_QUERY:-}" words=() err header
  fzx::session_args
  files::args "${FZX_ARGS[@]}" || return
  files::base "$FILES_DIR" || return
  [[ -n "$FILES_TOOL" ]] || return 2
  fzx::require opts
  if ! files::flags_parse "$FILES_TOOL" "$text" words err; then
    files::_header "$(fzx::tilde "$FILES_BASE")  refused, $err" header
    printf 'bell+%s' "$header"
    return 0
  fi
  # one blank between words, as they will be shown and keyed
  read -ra words <<< "$text"
  files::flags_set "$FILES_TOOL" "${words[*]}" || return 1
  fzx::require nav
  fzx::nav back
}

# files::transform put <move|copy> <path...>: alt-M and alt-C: the paths kept in this session's state, and the dest
# screen for them, a child session: esc returns with nothing done
files::_transform_put() {
  local op="$1" paths=() from
  shift
  files::_unique paths "$@"
  ((${#paths[@]})) || { printf 'bell'; return 0; }
  fzx::session_args
  files::args "${FZX_ARGS[@]}" || return
  files::base "$FILES_DIR" || return
  from="$FZX_SESSION_DIR/state/files_$op"
  printf '%s\0' "${paths[@]}" > "$from" || return
  rm -f -- "$from.done"
  fzx::require nav
  fzx::nav goto files:dest "$FILES_BASE" --op "$op" --from "$from"
}

# files::transform put-done: after the dest screen's enter: back to the screen the files are on (the session whose
# state FILES_FROM is in, however many dest screens ago), read again; nothing when nothing was moved or copied
files::_transform_put_done() {
  local sid
  fzx::session_args
  files::args "${FZX_ARGS[@]}" || return
  [[ -n "$FILES_FROM" && -e "$FILES_FROM.done" ]] || { printf 'ignore'; return 0; }
  rm -f -- "$FILES_FROM.done"
  sid="${FILES_FROM%/state/*}"
  sid="${sid##*/}"
  [[ -d "$FZX_SESSIONS_DIR/$sid/meta" ]] || return 1
  fzx::_kv_set "$FZX_SESSIONS_DIR/$sid/state/fresh" 1
  fzx::require nav
  fzx::_nav_become "$sid"
}

# files::transform filter: in grep mode, ctrl-t. Grepping, fzf takes over: the query's term is frozen (the
# source keeps grepping it on reloads and toggles) and the header shows it; filtering, the term returns to
# the query and grepping resumes. fzf keeps its filtered matches when search goes off: the reload restores
# them all.
files::transform() {
  local on="" term="" text header q reload
  [[ "${1:-}" == replace ]] && { files::_transform_replace; return; }
  [[ "${1:-}" == flags ]] && { files::_transform_flags; return; }
  [[ "${1:-}" == flags-apply ]] && { files::_transform_flags_apply; return; }
  [[ "${1:-}" == put ]] && { files::_transform_put "${@:2}"; return; }
  [[ "${1:-}" == put-done ]] && { files::_transform_put_done; return; }
  [[ "${1:-}" == filter ]] || {
    printf 'files: unknown transform: %s\n' "${1:-}" >&2
    return 2
  }
  [[ "${FZX_MODE:-}" == grep ]] || return 0
  # the base directory for the header: the session's arguments, which transforms are not given
  fzx::session_args
  files::base "${FZX_ARGS[0]:-}" || return
  fzx::tilde "$FILES_BASE" text
  # alt-a's rg flags stay in the header, in front of the path (files::flags_label)
  local flags="" label
  command -v rg > /dev/null && files::flags_get rg flags
  files::flags_label rg "$flags" label
  text="$label$text"
  fzx::require opts
  fzx::state_get files_grep_filter on 2> /dev/null || on=""
  if [[ -z "$on" ]]; then
    term="${FZF_QUERY:-}"
    fzx::state_set files_grep_term "$term"
    fzx::state_set files_grep_filter 1
    files::_header "$text  grep: $term  (${FZX_KEYS[files.filter]:-ctrl-t} greps again)" header
    printf 'unbind(change)+enable-search+change-query()+%s' "$header"
  else
    fzx::state_get files_grep_term term 2> /dev/null || term=""
    fzx::state_set files_grep_filter ""
    fzx::action_arg change-query "$term" q || q="change-query()"
    files::_header "$text" header
    fzx::reload_action "$(fzx::cb source)" reload moved
    printf 'rebind(change)+disable-search+%s+%s+%s' "$q" "$header" "$reload"
  fi
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" files
  files::action "$@"
}

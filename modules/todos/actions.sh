#!/usr/bin/env bash
# todos actions. edit and done take item ids ("file\x1fstart line\x1ftitle"); paste takes a tmux pane and
# the printable lines.
# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"
# todos::_mark <id> <from regex> <to> <what> [tag]: the item's checkbox changed in its file, from a box the regex
# matches (an ERE on the line's start) to <to> ("- [x] ", "- [~] ", "- [ ] "), after checking the item is still
# the one the id names (its title at that line); the file replaced in one step. [tag] ("done 2026-12-05 09:30")
# goes on the first line in parentheses, replacing one of its kind, after the item's (added ...), else its
# [category] (the first bracketed word after the bold lead), else its (pN), else its bold lead, else at the end
todos::_mark() {
  local file start title found tmp from="$2" to="$3" tag="${5:-}"
  IFS=$'\x1f' read -r file start title <<< "$1"
  [[ -f "$file" && "$start" =~ ^[0-9]+$ ]] || { printf 'todos: not an item id: %s\n' "$1" >&2; return 2; }
  if todos::archived "$file"; then
    printf 'todos: "%s" is finished and in %s, which is not edited here\n' "$title" "$(fzx::tilde "$file")" >&2
    return 1
  fi
  found="$(todos::parse "$file" | awk -F'\t' -v n="$start" '$1 == n { print $4 }')"
  if [[ "$found" != "$title" ]] || ! grep -qE "^- \\[($from)\\] " <<< "$(sed -n "${start}p" "$file")"; then
    printf 'todos: %s:%s is no longer the %s item "%s" (the file changed; reload)\n' "$file" "$start" "$4" "$title" >&2
    return 1
  fi
  # a linked TODO.md: the file itself is replaced, not the link
  file="$(readlink -f -- "$file")" || return
  tmp="$(mktemp "${file%/*}/.todos-mark.XXXXXX")" || return
  if ! awk -v n="$start" -v to="$to" -v tag="$tag" '
    function place(t,  at, kind, rest, off) {
      kind = tag; sub(/ .*/, "", kind)
      gsub("[ ]*[(]" kind " [0-9][0-9: -]*[)]", "", t)
      at = 0
      if (match(t, /\(added [0-9-]+\)/)) at = RSTART + RLENGTH - 1
      if (!at) {
        off = match(t, /^- \[[ ~xX]\] \*\*([^*]|\*[^*])+\*\*/) ? RLENGTH : 6
        rest = substr(t, off + 1)
        if (match(rest, /^[^[]*\[[a-z][a-z0-9-]*\]/)) at = off + RLENGTH
      }
      if (!at && match(t, /\(p[123]\)/)) at = RSTART + RLENGTH - 1
      if (!at && match(t, /^- \[[ ~xX]\] \*\*([^*]|\*[^*])+\*\*/)) at = RLENGTH
      if (!at) return t " (" tag ")"
      return substr(t, 1, at) " (" tag ")" substr(t, at + 1)
    }
    # (the tag goes before the CR of a file with CRLF line ends)
    NR == n { cr = sub(/\r$/, "") ? "\r" : ""; sub(/^- \[[ ~xX]\] /, to); if (tag != "") $0 = place($0); $0 = $0 cr } { print }' "$file" > "$tmp" ||
    ! chmod --reference="$file" -- "$tmp" || ! mv -f -- "$tmp" "$file"; then
    rm -f -- "$tmp"
    return 1
  fi
}

# todos::done <id>: the open item (or the one being worked on) ticked: "- [x] ", with the time it was,
# "(done YYYY-MM-DD HH:MM)" (TODO.md's format: ~/.shell's todo-status; FZX_TODOS_NOW overrides the time)
todos::done() {
  local now
  printf -v now '%(%F %R)T' -1
  todos::_mark "$1" ' |~' '- [x] ' open "done ${FZX_TODOS_NOW:-$now}"
}

# todos::complete_sections <file> <date>: every "## " section whose items are all ticked moved to "## Completed"
# (made at the end when missing) as "### <heading> (completed DATE)" with its body, after the blocks there
# (TODO.md's format); the file replaced in one step. Headings inside a code block are not headings. Lines keep their
# CR in a file with CRLF line ends, and the new ones get one
todos::complete_sections() {
  local file tmp
  file="$(readlink -f -- "$1")" || return
  # nothing to move: the file left alone
  awk "$TODOS_AWK_FENCE"'
    { sub(/\r$/, "") }
    { fences() }
    !fence && /^## / { if (h != "" && h !~ /^Completed[ \t]*$/ && done && !open) found = 1; h = substr($0, 4); done = open = 0; next }
    fence || h == "" { next }
    /^- \[[xX]\] / { done++ } /^- \[[ ~]\] / { open++ }
    END { if (h != "" && h !~ /^Completed[ \t]*$/ && done && !open) found = 1; exit !found }' "$file" || return 0
  tmp="$(mktemp "${file%/*}/.todos-done.XXXXXX")" || return
  if ! awk -v date="$2" "$TODOS_AWK_FENCE"'
    function emit(s) { out[++n] = s }
    function trim() { while (n > 0 && out[n] ~ /^[ \t\r]*$/) n-- }
    function blocks(   k, i, s, e) {
      for (k = 1; k <= nh; k++) {
        if (!move[k]) continue
        trim(); emit(cr); emit("### " name[k] " (completed " date ")" cr); emit(cr)
        s = hl[k] + 1; e = hend[k]
        while (s <= e && line[s] ~ /^[ \t\r]*$/) s++
        while (e >= s && line[e] ~ /^[ \t\r]*$/) e--
        for (i = s; i <= e; i++) emit(line[i])
      }
    }
    { line[NR] = $0; if (sub(/\r$/, "") && NR == 1) cr = "\r" }
    { fences() }
    !fence && /^## / { hl[++nh] = NR; name[nh] = substr($0, 4); next }
    fence || !nh { next }
    /^- \[[xX]\] / { done[nh]++ } /^- \[[ ~]\] / { open[nh]++ }
    END {
      for (k = 1; k <= nh; k++) {
        hend[k] = k < nh ? hl[k + 1] - 1 : NR
        if (name[k] ~ /^Completed[ \t]*$/) comp = k
        else move[k] = done[k] > 0 && !open[k]
      }
      for (i = 1; i <= NR; i++) {
        for (k = 1; k <= nh; k++) if (move[k] && i >= hl[k] && i <= hend[k]) break
        if (k <= nh) continue
        emit(line[i])
        if (comp && i == hend[comp]) { blocks(); if (i < NR) emit(cr) }
      }
      if (!comp) { trim(); emit(cr); emit("## Completed" cr); blocks() }
      trim()
      for (i = 1; i <= n; i++) print out[i]
    }' "$file" > "$tmp" || ! chmod --reference="$file" -- "$tmp" || ! mv -f -- "$tmp" "$file"; then
    rm -f -- "$tmp"
    return 1
  fi
}

# todos::wip <id>: an open item marked as being worked on ("- [~] "), or one that is back to open
todos::wip() {
  local file start _t line
  IFS=$'\x1f' read -r file start _t <<< "$1"
  line="$(sed -n "${start}p" "$file" 2> /dev/null)"
  if [[ "$line" == "- [~] "* ]]; then todos::_mark "$1" '~' '- [ ] ' open; else todos::_mark "$1" ' ' '- [~] ' open; fi
}

# todos::_ask <prompt> <default> <var>: a line from the terminal on TODOS_FD, the default when it is blank; fails on
# end of input (ctrl-d)
todos::_ask() {
  local _a
  fzx::tty_read -r -e -p $'\e[1m'"$1"$'\e[0m ' _a <&"$TODOS_FD" || return 1
  _a="${_a#"${_a%%[![:space:]]*}"}" _a="${_a%"${_a##*[![:space:]]}"}"
  printf -v "$3" '%s' "${_a:-$2}"
}

# todos::_insert <file> <line> <item>: the item (its lines) added at the end of the section the line is in (0: of
# the first section with an item, which a file without headings is as a whole); the file replaced in one step. Fails
# when it has no such section
todos::_insert() {
  local file tmp
  file="$(readlink -f -- "$1")" || return
  tmp="$(mktemp "${file%/*}/.todos-add.XXXXXX")" || return
  # headings inside a code block are not headings (as in todos::parse)
  if ! TODOS_ITEM="$3" awk -v at="$2" "$TODOS_AWK_FENCE"'
    { line[NR] = $0; if (sub(/\r$/, "") && NR == 1) cr = "\r" }
    { fences() }
    # the section ends at the next heading; with no line given, the first section with an item, never Completed
    !fence && /^## / { hd = $0; if (found && end == "") end = NR - 1 }
    end != "" { next }
    at + 0 == 0 ? /^- \[[ xX~]\] / && hd !~ /^## Completed[ \t]*$/ : NR == at + 0 { found = 1 }
    END {
      if (!found) exit 1
      last = end == "" ? NR : end
      while (last > 1 && line[last] ~ /^[ \t\r]*$/) last--
      for (i = 1; i <= last; i++) print line[i]
      if (line[last] ~ /^## /) print cr
      print ENVIRON["TODOS_ITEM"] cr
      for (i = last + 1; i <= NR; i++) print line[i]
    }' "$file" > "$tmp" || ! chmod --reference="$file" -- "$tmp" || ! mv -f -- "$tmp" "$file"; then
    rm -f -- "$tmp"
    return 1
  fi
}

# todos::add: an item, its title, priority and category asked, at the end of the focused item's section (with none
# focused, of the first section with items in the TODO.md here). Ctrl-d, or no title, adds nothing
todos::add() {
  local file="" start=0 title prio cat cats=(bug feature refactor docs test chore perf) more=() today item
  if [[ "${FZF_CURRENT_ITEM:-}" == *$'\x1f'*$'\x1f'* ]]; then
    IFS=$'\x1f' read -r file start _ <<< "${FZF_CURRENT_ITEM%%$'\t'*}"
  else
    todos::args "${FZX_ARGS[@]}"
    file="$(todos::here "${TODOS_DIR:-}")" || file=""
  fi
  [[ -f "$file" && "$start" =~ ^[0-9]+$ ]] || { printf 'todos: no TODO.md to add to\n' >&2; return 1; }
  # focused on a finished item moved to TODO.done.md: the first section of the TODO.md beside it
  todos::archived "$file" && file="${file%/*}/TODO.md" start=0
  # focused on a finished item under Completed (the done toggle): the first open section instead
  [[ "$(awk -v n="$start" 'NR > n { exit } /^## / { h = $0 } END { print h }' "$file")" =~ ^'## Completed'[[:space:]]*$ ]] && start=0
  read -ra more <<< "$(sed -n 's/\r$//;s/^Categories: *//p;/^## /q' "$file")"
  cats+=("${more[@]}")
  exec {TODOS_FD}< "${FZX_TTY:-/dev/tty}" || return
  while :; do
    todos::_ask "new item in $(fzx::tilde "$file"):" "" title && [[ -n "$title" ]] || break
    # the bold lead ends at the first **
    title="${title//\*\*/}"
    while todos::_ask "priority 1-3 (2):" 2 prio && [[ ! "$prio" =~ ^p?[123]$ ]]; do prio=""; done
    [[ -n "$prio" ]] || break
    while todos::_ask "category: ${cats[*]} (feature):" feature cat && [[ " ${cats[*]} " != *" $cat "* ]]; do cat=""; done
    [[ -n "$cat" ]] || break
    printf -v today '%(%F)T' -1
    item="- [ ] **$title** (p${prio#p}) [$cat] (added ${TODO_TODAY:-$today})"
    exec {TODOS_FD}<&-
    todos::_insert "$file" "$start" "$item" || { printf 'todos: no section in %s for it\n' "$file" >&2; return 1; }
    return 0
  done
  exec {TODOS_FD}<&-
  return 0
}

# todos::go_targets <id...>: the go built-in's targets (lib/go.sh), "FILE<tab>LINE" for each item
todos::go_targets() {
  local id file start _title
  for id in "$@"; do
    IFS=$'\x1f' read -r file start _title <<< "$id"
    [[ -n "$file" ]] && printf '%s\t%s\n' "$file" "$start"
  done
}

# todos::action <edit|add|done|wip|send|paste> <args...> (send: the ids, then their lines, as many of each)
todos::action() {
  local action="${1:-}" id file start _title pane editor
  shift
  case "$action" in
    edit)
      IFS=$'\x1f' read -r file start _title <<< "${1:-}"
      [[ -f "$file" ]] || return 0
      # $EDITOR can name a shell function (a script cannot run one): fall back to nvim, then vi
      read -ra editor <<< "${VISUAL:-${EDITOR:-vi}}"
      type -P "${editor[0]}" > /dev/null || editor=("$(type -P nvim || echo vi)")
      "${editor[@]}" "+$start" -- "$file"
      ;;
    done)
      # every box first (a section moved shifts the lines the other ids name), then each file's finished
      # sections to Completed, once
      local -A files=()
      for id in "$@"; do
        todos::done "$id" || return
        files["${id%%$'\x1f'*}"]=1
      done
      local now
      printf -v now '%(%F)T' -1
      now="${FZX_TODOS_NOW:-$now}"
      for file in "${!files[@]}"; do todos::complete_sections "$file" "${now%% *}" || return; done
      ;;
    add)
      if declare -F fzx::session_args > /dev/null && [[ -n "${FZX_SESSION_DIR:-}" ]]; then fzx::session_args; else FZX_ARGS=(); fi
      todos::add
      ;;
    wip)
      for id in "$@"; do todos::wip "$id" || return; done
      ;;
    send)
      # what --to / --paste sends (FZX_OUTPUT_ACTION): the items' lines. They are not marked as being worked
      # on here: a paste can be edited away; ~/.shell's claude-todo-submit-hook marks the ones submitted
      local n=$(($# / 2))
      printf '%s\n' "${@:n+1}"
      ;;
    paste)
      pane="${1:-}"
      shift
      [[ "$pane" =~ ^%[0-9]+$ ]] || { printf 'todos: --paste needs a tmux pane id (%%N): %s\n' "$pane" >&2; return 2; }
      # the ids, then their lines: the lines pasted (marked as being worked on only once submitted to Claude:
      # ~/.shell's claude-todo-submit-hook)
      local n=$(($# / 2))
      set -- "${@:n+1}"
      # bracketed paste: the lines arrive as typed text, nothing is submitted. The tmux server pastes 0.3s
      # later, not this process: in a popup (a pane of its own in tmux 3.9) the target's shell may still be
      # running the command that opened it, and /todo-pop's hook has not returned yet.
      fzx::require output
      fzx::output_send_pane "$pane" 0.3 "$@"
      ;;
    *)
      printf 'todos: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

# todos::transform <watch>
#   watch  the list's file watcher (todos::watch_start runs it in a process group of its own)
todos::transform() {
  case "${1:-}" in
    watch) todos::watch "$FZX_SESSION_DIR/fzf.sock" "$FZX_SESSION_DIR/state/todos_watch" ;;
    *)
      printf 'todos: unknown transform: %s\n' "${1:-}" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" todos
  todos::action "$@"
}

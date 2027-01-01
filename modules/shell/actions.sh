#!/usr/bin/env bash
# shell actions on the selected names: edit (a function's file or a command's script in $EDITOR), help (the
# tldr or man page in the pager; a builtin's zshbuiltins entry, a zstyle's zshcompsys one), value (copy the
# parameters' or zstyles' values);
# completions, problems: recheck, compare, choose, allow and issues (problems.sh);
# completions: rescan (zsh-complete's list again) and status (zsh-complete status in the pager)

# shellcheck source=./preview.sh
source "$(dirname "${BASH_SOURCE[0]}")/preview.sh"

# shell::_say <message>: under fzf, shown until a key is pressed
shell::_say() {
  printf '%s\n' "$1"
  [[ -n "${FZX_SESSION_DIR:-}" ]] || return 0
  fzx::pause
}

# shell::edit_at <file> <name>: the file in $EDITOR, at the name's definition when the editor is a vi
shell::edit_at() {
  local editor=()
  fzx::go_editor editor
  case "${editor[0]##*/}" in
    vi | vim | nvim) command "${editor[@]}" "+/\\v^\\s*(function\\s+)?\\V$2\\v(\\s*\\(\\))?\\s*\\{" -- "$1" ;;
    *) command "${editor[@]}" -- "$1" ;;
  esac
}

# shell::zstyle_find <pattern> <style> <values>: "file:line" of the line that sets it in FZX_SHELL_ZSTYLE_PATHS:
# one with zstyle, the pattern and the style in it, the first with the first value too when there is one.
# Comments are left out
shell::zstyle_find() {
  local paths=() p first
  for p in "${FZX_SHELL_ZSTYLE_PATHS[@]}"; do [[ -e "$p" ]] && paths+=("$p"); done
  ((${#paths[@]})) || return 1
  first="$(shell::zwords "$3" | head -n 1)"
  # -Z: the file ends in a NUL, so any path is read right; the texts through the environment (awk -v reads
  # backslashes). The style is the word after the pattern
  grep -rnIHZF --exclude-dir=.git -e "$1" -- "${paths[@]}" 2> /dev/null |
    ZPAT="$1" ZSTYLE="$2" ZVAL="$first" LC_ALL=C awk '
      { z = index($0, "\0"); file = substr($0, 1, z - 1); rest = substr($0, z + 1)
        c = index(rest, ":"); n = substr(rest, 1, c - 1); text = substr(rest, c + 1)
        if (text ~ /^[ \t]*#/ || text !~ /zstyle/) next
        t = text; found = 0
        while (i = index(t, ENVIRON["ZPAT"])) {
          t = substr(t, i + length(ENVIRON["ZPAT"])); s = t; sub(/^["'\'']?[ \t]+["'\'']?/, "", s)
          if (s != t && index(s, ENVIRON["ZSTYLE"]) == 1 && substr(s, length(ENVIRON["ZSTYLE"]) + 1, 1) !~ /[A-Za-z0-9_-]/) { found = 1; s = substr(s, length(ENVIRON["ZSTYLE"]) + 1); break }
        }
        if (!found) next
        if (any == "") any = file ":" n
        if (ENVIRON["ZVAL"] != "" && index(s, ENVIRON["ZVAL"])) { best = file ":" n; exit } }
      END { if (best != "") any = best; if (any == "") exit 1; print any }'
}

# shell::action <edit|help|value|rescan|status> <names...>
shell::action() {
  local action="${1:-}" name pattern line file kind dir p value values=() _k _n _a _t editor=()
  fzx::require go
  fzx::go_editor editor
  shift
  (($#)) || return 0
  case "$action:${FZX_MODE:-commands}" in
    edit:functions)
      name="$1"
      line="$(shell::dump_line function "$name")" || return 0
      shell::split "$line" _k _n file _a
      if [[ -f "$file" ]]; then
        shell::edit_at "$file" "$name"
      else
        # defined at the prompt or by eval: its definition, read-only (secrets in it are masked)
        shell::dump_dir dir
        fzx::mktemp file --suffix=.zsh || return
        awk -v n="$name" '$0 == n " () {" { on = 1 } on { print } on && $0 == "}" { exit }' "$dir/functions.zsh" > "$file"
        chmod a-w -- "$file"
        "${editor[@]}" -- "$file"
        rm -f -- "$file"
      fi
      ;;
    edit:commands)
      p="$(type -P -- "$1")" || { shell::_say "shell: $1 is no file on PATH"; return 0; }
      if grep -qI . -- "$p" 2> /dev/null; then
        "${editor[@]}" -- "$(readlink -f -- "$p")"
      else
        shell::_say "shell: $p is a binary"
      fi
      ;;
    edit:completions)
      name="$1"
      file="$(shell::completions_rows | awk -F'\t' -v n="$name" '$1 == n { print $4; exit }')"
      [[ -r "$file" ]] || { shell::_say "shell: no completion file for $name"; return 0; }
      shell::edit_completion "$file" "_$name"
      ;;
    edit:problems)
      local file at
      shell::problem_row "$1" "${2:-}" _k _n _a _t _a file at p value || { shell::_say "shell: $1 has no such problem any more"; return 0; }
      [[ -r "$file" ]] || { shell::_say "shell: no completion file known for $1"; return 0; }
      shell::edit_completion "$file" "${file##*/}" "$at"
      ;;
    recheck:* | compare:* | choose:* | allow:* | issues:*) shell::problem_action "$action" "$@" ;;
    edit:matches)
      file="$(awk -F'\t' '$1 == "file" { print $2 }' "${FZX_SHELL_MATCHES:-}/about" 2> /dev/null)"
      name="$(awk -F'\t' '$1 == "function" { print $2 }' "${FZX_SHELL_MATCHES:-}/about" 2> /dev/null)"
      [[ -r "$file" ]] || { shell::_say "shell: no completion file for this line"; return 0; }
      shell::edit_completion "$file" "$name"
      ;;
    edit:zstyles)
      line="$(shell::zstyle_line "$1")"
      [[ -n "$line" ]] || return 0
      shell::split "$line" _k name pattern _n _a value
      name="$(shell::zwords "$name")" pattern="$(shell::zwords "$pattern")"
      if p="$(shell::zstyle_find "$pattern" "$name" "$value")"; then
        "${editor[@]}" "+${p##*:}" -- "${p%:*}"
      else
        local shown=""
        for p in "${FZX_SHELL_ZSTYLE_PATHS[@]}"; do shown+="${shown:+ }$(fzx::tilde "$p")"; done
        shell::_say "shell: no line sets $name for $pattern in $shown (FZX_SHELL_ZSTYLE_PATHS; one set in a loop or through a variable is not found)"
      fi
      ;;
    rescan:completions)
      # in the background: the list stays usable and reloads when zsh-complete is done
      if shell::completions_refresh_bg; then
        printf 'asking zsh-complete again; the list reloads when it is done\n'
      else
        printf 'zsh-complete is already being asked\n'
      fi
      ;;
    status:completions)
      shell::zsh_complete p || { shell::_say "shell: zsh-complete not found"; return 0; }
      printf '\e[2mzsh-complete status %s...\e[0m\n' "$1"
      (cd ~ && "$p" status "$1") 2>&1 | ${PAGER:-less -R}
      ;;
    rescan:* | status:*) shell::_say "shell: $action is the completions mode's" ;;
    edit:*) shell::_say "shell: edit opens functions and scripts (zsh records no file for aliases)" ;;
    help:zstyles)
      line="$(shell::zstyle_line "$1")"
      [[ -n "$line" ]] || return 0
      shell::split "$line" _k name _n
      name="$(shell::zwords "$name")"
      MANPAGER="less -p '^       $name\$'" command man zshcompsys || shell::_say "shell: no zshcompsys man page"
      ;;
    help:*)
      name="$1"
      # an alias: the command it runs
      if [[ "${FZX_MODE:-commands}" == aliases ]] && line="$(shell::dump_line alias "$name")" && [[ -n "$line" ]]; then
        shell::split "$line" _k _t _n value
        value="$(shell::unquote "$value")"
        name="${value%%[[:space:]]*}"
      fi
      if line="$(shell::dump_line builtin "$name")" && [[ -n "$line" ]]; then
        MANPAGER="less -p '^       $name'" command man zshbuiltins
      elif command -v tldr > /dev/null && command tldr --color always -- "$name" > /dev/null 2>&1; then
        command tldr --color always -- "$name" | ${PAGER:-less -R}
      elif ! command man -- "$name" 2> /dev/null; then
        shell::_say "shell: no tldr or man page for $name"
      fi
      ;;
    value:params)
      fzx::require builtin
      for name; do
        shell::split "$(shell::param_rows | awk -F'\t' -v n="$name" '$1 == n { print; exit }')" _n kind value p
        [[ -n "$kind" ]] || continue
        [[ "$p" == 1 ]] && continue
        if [[ "$value" == $'\001'* ]]; then
          values+=("$(printf '%b' "${value#$'\001'}")")
        else
          values+=("$(shell::unquote "$value" "${kind%%-*}")")
        fi
      done
      ((${#values[@]})) && printf '%s\n' "${values[@]}" | fzx::clip
      ;;
    value:zstyles)
      fzx::require builtin
      for name; do
        shell::split "$(shell::zstyle_line "$name")" _k _n pattern _t p value
        [[ "$p" == 0 && -n "$value" ]] && values+=("$(shell::zwords "$value")")
      done
      ((${#values[@]})) && printf '%s\n' "${values[@]}" | fzx::clip
      ;;
    value:*) ;;
    *)
      printf 'shell: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" shell
  shell::action "$@"
}

#!/usr/bin/env bash
# pass actions on the selected ids (an entry's name; a field's: the name, \x1f and its line)
#   clip:     an entry's password, a field's value or an otpauth line's current code through fzx's clipboard,
#             given back to what was there after FZX_PASS_CLIP_TIME unless something else was copied since
#             (in tmux's paste buffers, without a system clipboard: its buffer deleted then). Not pass's own
#             --clip: its timer ends with the popup, and would give back what this one had copied
#   otp:      the entry's one-time code, copied the same way
#   type:     the password (a field: its value) typed with xdotool (X11; wtype on Wayland) once this closes and
#             the focus goes back; on X11 nothing is typed when the focus is still on this window
#   edit, generate, rename, remove: pass edit, generate (named by the query; the password copied), mv, rm -f
# A secret only ever passes through pipes and variables: never an argument, a file, the log or the screen.

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# pass::_paste: the clipboard's text (the tool fzx::clip writes with)
pass::_paste() {
  if [[ -n "${WAYLAND_DISPLAY:-}" ]] && command -v wl-paste > /dev/null; then
    wl-paste -n 2> /dev/null
  elif [[ -n "${DISPLAY:-}" ]] && command -v xclip > /dev/null; then
    xclip -o -selection clipboard 2> /dev/null
  elif [[ -n "${DISPLAY:-}" ]] && command -v xsel > /dev/null; then
    xsel --clipboard --output 2> /dev/null
  elif command -v pbpaste > /dev/null; then
    pbpaste
  elif [[ -n "${TMUX:-}" ]]; then
    tmux show-buffer 2> /dev/null
  fi
}

# pass::clip_secret <what>: stdin to the clipboard; after FZX_PASS_CLIP_TIME seconds, while the clipboard still
# holds it, what it held before goes back. Only a checksum of the secret outlives this call. A copy whose time is
# still running is given back first: its secret would else be what this one gives back.
# In tmux's paste buffers (no system clipboard: ssh), the secret's own buffer is deleted instead, which leaves
# the stack as it was; giving the old text back would push a new buffer and leave the secret in the stack
pass::clip_secret() {
  local v sum="" prev="" buf="" t="${FZX_PASS_CLIP_TIME:-45}" say="the clipboard is given back"
  IFS= read -r -d '' v || :
  [[ -n "$v" ]] || { printf 'pass: %s is empty\n' "$1" >&2; return 1; }
  fzx::require builtin
  pass::_clip_end
  if [[ "$(fzx::clip_tool)" == tmux ]]; then
    printf '%s' "$v" | tmux load-buffer - || return
    # the buffer just made: the newest automatic one (prefix-] pastes it, as it would any copy)
    buf="$(tmux list-buffers -F '#{buffer_name}' 2> /dev/null | grep -m1 '^buffer[0-9]')"
    say="tmux's paste buffer drops it"
  else
    prev="$(pass::_paste | base64 -w0)"
    printf '%s' "$v" | fzx::clip || return
    sum="$(printf '%s' "$v" | sha256sum)"
  fi
  v=""
  # ignored from its start: the popup may close as soon as this returns
  trap '' HUP
  pass::_clip_timer "$t" "$sum" "$prev" "$buf" &
  trap - HUP
  pass::_clip_pending "$!"
  disown
  printf 'copied %s; %s in %ss\n' "$1" "$say" "$t"
}

# pass::_clip_timer <seconds> <checksum> <text before, base64> <tmux buffer>: gives the clipboard back (or deletes the
# buffer) after the time, or at once on TERM. Runs in the background and outlives the popup or pane it was started
# from, whose closing hangs up (HUP) everything in it
pass::_clip_timer() {
  local nap="" over=0
  trap 'over=1; [[ -z "$nap" ]] || kill "$nap" 2> /dev/null' TERM
  exec < /dev/null > /dev/null 2>&1
  sleep "$1" &
  nap=$!
  ((over)) && kill "$nap"
  wait "$nap"
  if [[ -n "$4" ]]; then
    tmux delete-buffer -b "$4"
  elif [[ -n "$2" && "$(pass::_paste | sha256sum)" == "$2" ]]; then
    printf '%s' "$3" | base64 -d | fzx::clip
  fi
}

# pass::_clip_pending <pid>: the timer now running, in the runtime directory: its pid and start time
pass::_clip_pending() {
  local start
  fzx::require session
  fzx::pid_start "$1" start || return 0
  mkdir -p -- "$FZX_RUNTIME_DIR" && printf '%s %s\n' "$1" "$start" > "$FZX_RUNTIME_DIR/pass_clip"
}

# pass::_clip_end: the timer still running, if any, gives the clipboard back now; waits until it has (2 s at most)
pass::_clip_end() {
  local pid="" start="" now i
  [[ -f "$FZX_RUNTIME_DIR/pass_clip" ]] || return 0
  read -r pid start < "$FZX_RUNTIME_DIR/pass_clip" || :
  [[ "$pid" =~ ^[0-9]+$ && -n "$start" ]] || return 0
  fzx::require session
  for ((i = 0; i < 40; i++)); do
    fzx::pid_start "$pid" now && [[ "$now" == "$start" ]] || return 0
    ((i)) || kill -TERM "$pid" 2> /dev/null
    sleep 0.05
  done
}

# pass::type_secret: stdin typed into the window that has the focus after FZX_PASS_TYPE_DELAY seconds, in the
# background (this returns at once, so the popup can close); on X11 only when the focus left this window
pass::type_secret() {
  local v win="" delay="${FZX_PASS_TYPE_DELAY:-0.4}"
  IFS= read -r -d '' v || :
  [[ -n "$v" ]] || { printf 'pass: nothing to type\n' >&2; return 1; }
  if [[ -n "${WAYLAND_DISPLAY:-}" ]] && command -v wtype > /dev/null; then
    # shellcheck disable=SC2016  # expanded by the inner bash
    printf '%s' "$v" | setsid bash -c 'sleep "$1"; exec wtype -' _ "$delay" > /dev/null 2>&1 &
  elif [[ -n "${DISPLAY:-}" ]] && command -v xdotool > /dev/null; then
    win="$(command xdotool getactivewindow 2> /dev/null)"
    # shellcheck disable=SC2016  # expanded by the inner bash
    printf '%s' "$v" | setsid bash -c '
      sleep "$1"
      [[ -n "$2" && "$(xdotool getactivewindow 2> /dev/null)" == "$2" ]] && exit 1
      exec xdotool type --clearmodifiers --delay 12 --file -' _ "$delay" "$win" > /dev/null 2>&1 &
  else
    printf 'pass: type needs xdotool (X11) or wtype (Wayland)\n' >&2
    return 1
  fi
  v=""
  return 0
}

# pass::_exists <entry>
pass::_exists() { [[ -f "$(pass::dir)/$1.gpg" ]]; }

# pass::_name_ok <name>: a name an entry can have (no leading slash or dash, no ..)
pass::_name_ok() {
  [[ -n "$1" && "$1" != /* && "$1" != -* && "/$1/" != */../* && "$1" != */ ]] || {
    printf 'pass: not an entry name: %s\n' "$1" >&2
    return 1
  }
}

# pass::otp_clip <pass> <entry>: the entry's one-time code copied (pass-otp)
pass::otp_clip() {
  local code
  code="$("$1" otp code -- "$2")" || return
  printf '%s' "$code" | pass::clip_secret "the one-time code of $2"
}

# pass::password_clip <entry>
pass::password_clip() { pass::value "$1" 1 | pass::clip_secret "the password of $1"; }

# pass::action <name> <ids...> (generate: the query)
pass::action() {
  local action="${1:-}" cmd id entry line key rc=0 new
  shift
  [[ "${1:-}" == -- ]] && shift
  cmd="$(pass::cmd)" || return
  case "$action" in
    clip)
      [[ -n "${1:-}" ]] || return 0
      entry="${1%%$'\x1f'*}"
      if [[ "$1" != *$'\x1f'* ]]; then
        pass::password_clip "$entry"
        return
      fi
      line="${1#*$'\x1f'}"
      key="$(pass::field_key "$entry" "$line")" || { printf 'pass: %s did not decrypt\n' "$entry" >&2; return 1; }
      if [[ "$key" == otp ]]; then
        pass::otp_clip "$cmd" "$entry"
        return
      fi
      pass::value "$entry" "$line" | pass::clip_secret "the $key of $entry" || return
      ;;
    otp)
      [[ -n "${1:-}" ]] || return 0
      pass::otp_clip "$cmd" "${1%%$'\x1f'*}"
      ;;
    type)
      [[ -n "${1:-}" ]] || return 0
      entry="${1%%$'\x1f'*}" line=1
      [[ "$1" == *$'\x1f'* ]] && line="${1#*$'\x1f'}"
      pass::value "$entry" "$line" | pass::type_secret || return
      ;;
    edit)
      [[ -n "${1:-}" ]] || return 0
      "$cmd" edit -- "${1%%$'\x1f'*}"
      ;;
    generate)
      new="${1:-}"
      new="${new#"${new%%[![:space:]]*}"}" new="${new%"${new##*[![:space:]]}"}"
      [[ -n "$new" ]] || { printf 'pass: type the new entry'\''s name first (the query)\n' >&2; return 1; }
      pass::_name_ok "$new" || return
      if pass::_exists "$new"; then
        local ek
        fzx::require keys
        fzx::action_hint action edit ek ctrl-e
        printf 'pass: %s exists (%s edits it)\n' "$new" "$ek" >&2
        return 1
      fi
      # pass prints the password: never to the terminal
      "$cmd" generate -- "$new" "${FZX_PASS_LENGTH:-25}" > /dev/null || return
      pass::password_clip "$new" || { printf 'pass: %s is made, but its password was not copied\n' "$new" >&2; return 1; }
      ;;
    rename)
      [[ -n "${1:-}" ]] || return 0
      entry="${1%%$'\x1f'*}"
      fzx::tty_read -r -e -i "$entry" -p $'\e[1m'"rename $entry to:"$'\e[0m ' new < "${FZX_TTY:-/dev/tty}" || return 0
      [[ -n "$new" && "$new" != "$entry" ]] || return 0
      pass::_name_ok "$new" || return
      "$cmd" mv -- "$entry" "$new"
      ;;
    remove)
      for id; do
        # a field's row: pass removes entries, and this would take the whole one
        if [[ "$id" == *$'\x1f'* ]]; then
          local ek
          fzx::require keys
          fzx::action_hint action edit ek ctrl-e
          printf 'pass: a field is not removed here (%s edits the entry)\n' "$ek" >&2
          return 1
        fi
        entry="$id"
        "$cmd" rm --force -- "$entry" > /dev/null || rc=1
      done
      ;;
    *)
      printf 'pass: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
  return "$rc"
}

# pass::transform <fields> <id>: ctrl-o opens the entry's fields as a child screen
pass::transform() {
  case "${1:-}" in
    fields)
      [[ -n "${2:-}" ]] || return 0
      fzx::require nav
      fzx::nav goto pass:fields --entry "${2%%$'\x1f'*}"
      ;;
    *)
      printf 'pass: unknown transform: %s\n' "${1:-}" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" pass
  pass::action "$@"
}

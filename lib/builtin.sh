#!/usr/bin/env bash
# builtin: actions every module gets (config/components.tsv), run as `fzx builtin <name> [args...]`.
# They need no session, so they work standalone too.

# fzx::clip_tool: the clipboard fzx::clip writes to: wl-copy, xclip, xsel, pbcopy or tmux (its paste buffers);
# nothing, and false, when there is none
fzx::clip_tool() {
  if [[ -n "${WAYLAND_DISPLAY:-}" ]] && command -v wl-copy > /dev/null; then
    echo wl-copy
  elif [[ -n "${DISPLAY:-}" ]] && command -v xclip > /dev/null; then
    echo xclip
  elif [[ -n "${DISPLAY:-}" ]] && command -v xsel > /dev/null; then
    echo xsel
  elif command -v pbcopy > /dev/null; then
    echo pbcopy
  elif [[ -n "${TMUX:-}" ]]; then
    echo tmux
  else
    return 1
  fi
}

# fzx::clip: stdin to the clipboard (Wayland, X11, macOS, then tmux's paste buffer)
fzx::clip() {
  case "$(fzx::clip_tool)" in
    wl-copy) fzx::_clip_owner wl-copy ;;
    xclip) fzx::_clip_owner xclip -selection clipboard ;;
    xsel) fzx::_clip_owner xsel --clipboard --input ;;
    pbcopy) pbcopy ;;
    tmux) tmux load-buffer - ;;
    *)
      printf 'fzx: no clipboard tool found (wl-copy, xclip, xsel, pbcopy or tmux)\n' >&2
      return 1
      ;;
  esac
}

# fzx::_clip_owner <command...>: the clipboard tool in a session of its own. On X and Wayland the copy lives as long
# as the process that keeps serving it (xclip, xsel and wl-copy stay behind for that); left in fzx's session, it
# died with the popup or terminal fzx ran in (the hangup when it closed), and the clipboard was empty after. Waits
# until the tool has read all of stdin, so a caller's pipe is done when this returns
fzx::_clip_owner() {
  if command -v setsid > /dev/null; then
    # setsid -w: waits for the tool's first process, which reads stdin and forks the one that stays
    setsid -w "$@" > /dev/null 2>&1
  else
    "$@" > /dev/null 2>&1
  fi
}

# fzx::spawn [-w TENTHS] [-n NAME] <command...>: a program detached from fzx and its terminal, so it outlives both.
# Fails, saying why on stderr, when the program is not there or ends with an error within TENTHS of a second (3; more
# for a launcher such as xdg-open, which ends by itself): later than that it is on its own. NAME: what to call it
fzx::spawn() {
  local _tenths=3 _name="" _pid _i _rc=0
  while [[ "${1:-}" == -[wn] ]]; do
    if [[ "$1" == -w ]]; then _tenths="$2"; else _name="$2"; fi
    shift 2
  done
  _name="${_name:-${1##*/}$( (($# > 1)) && printf ' %s' "${@: -1}")}"
  type -P -- "$1" > /dev/null || { printf '%s not found\n' "$1" >&2; return 127; }
  # bash starts a background command with ctrl-c ignored, which a terminal would pass on to all that runs in it
  if command -v setsid > /dev/null && env --default-signal=INT,QUIT true 2> /dev/null; then
    env --default-signal=INT,QUIT setsid "$@" > /dev/null 2>&1 < /dev/null &
  else
    nohup "$@" > /dev/null 2>&1 < /dev/null &
  fi
  _pid=$!
  for ((_i = 0; _i < _tenths * 5; _i++)); do
    kill -0 "$_pid" 2> /dev/null || break
    sleep 0.02
  done
  if kill -0 "$_pid" 2> /dev/null; then
    disown "$_pid" 2> /dev/null
    return 0
  fi
  wait "$_pid" 2> /dev/null || _rc=$?
  ((_rc == 0)) || printf '%s failed (exit %s)\n' "$_name" "$_rc" >&2
  return "$_rc"
}

# fzx::open_url <url...>: each in the default browser (xdg-open, else macOS open); false if one failed
fzx::open_url() {
  local opener u rc=0
  if command -v xdg-open > /dev/null; then
    opener=xdg-open
  elif command -v open > /dev/null; then
    opener=open
  else
    printf 'fzx: no URL opener found (xdg-open or open)\n' >&2
    return 1
  fi
  for u in "$@"; do
    command "$opener" "$u" > /dev/null 2>&1 || rc=$?
  done
  return "$rc"
}

# fzx::edit_text <var>: stdin edited on the terminal in $VISUAL / $EDITOR (a shell function name falls back
# to nvim, then vi), the result into <var>. False, <var> empty, when the editor fails (vim's :cq) or the
# text is emptied: the caller cancels. The newline editors add at the end is dropped when stdin had none.
# FZX_TTY (default /dev/tty): the editor's terminal, for tests.
fzx::edit_text() {
  local _file _nl="" _editor _rc=0
  # fzx::mktemp's: removed here, and by gc when this is killed mid-edit (the popup closed; no trap sees SIGKILL)
  fzx::mktemp _file || return
  command cat > "$_file"
  [[ "$(tail -c1 -- "$_file" | wc -l)" -eq 1 ]] && _nl=1
  read -ra _editor <<< "${VISUAL:-${EDITOR:-vi}}"
  type -P "${_editor[0]}" > /dev/null || _editor=("$(type -P nvim || echo vi)")
  "${_editor[@]}" -- "$_file" <> "${FZX_TTY:-/dev/tty}" >&0 || _rc=$?
  printf -v "$1" '%s' ""
  if ((_rc == 0)); then
    # x keeps the trailing newlines command substitution would strip
    printf -v "$1" '%s' "$(command cat -- "$_file"; printf x)"
    printf -v "$1" '%s' "${!1%x}"
    [[ -n "$_nl" ]] || printf -v "$1" '%s' "${!1%$'\n'}"
  fi
  rm -f -- "$_file"
  ((_rc == 0)) && [[ -n "${!1}" ]]
}

# fzx::confirm <what> [args...]: ask on the terminal (FZX_TTY, default /dev/tty); true on y. The answers
# come through one descriptor per process, so a test's FZX_TTY file of answers ("yn") feeds them in turn.
fzx::confirm() {
  local what="$1" ans="" tty="${FZX_TTY:-/dev/tty}"
  shift
  if [[ -z "${_FZX_CONFIRM_FD:-}" ]]; then
    exec {_FZX_CONFIRM_FD}< "$tty" || return 1
  fi
  printf '\n\e[1m%s\e[0m %s\n[y/N] ' "$what" "$*" >> "$tty"
  IFS= read -rsn1 ans <&"$_FZX_CONFIRM_FD" || :
  printf '\n' >> "$tty"
  [[ "$ans" == [yY] ]]
}

# fzx::confirm_items <var> <items...>: the items as a question names them: one beside it, several a line each (ten, and how
# many more), their colors and the blanks that pad columns taken out, cut at 100 characters. "-" alone: nothing
fzx::confirm_items() {
  local _var="$1" _item _words _out="" _n=0
  shift
  if [[ $# == 1 && "$1" == - ]]; then
    printf -v "$_var" ''
    return 0
  fi
  for _item; do
    _n=$((_n + 1))
    ((_n > 10)) && continue
    while [[ "$_item" =~ $'\e'\[[0-9\;:]*m ]]; do _item="${_item/"${BASH_REMATCH[0]}"/}"; done
    read -ra _words <<< "${_item//$'\n'/ }"
    _item="${_words[*]}"
    ((${#_item} > 100)) && _item="${_item:0:97}..."
    if (($# == 1)); then _out="$_item"; else _out+=$'\n  '"$_item"; fi
  done
  ((_n > 10)) && _out+=$'\n  and '"$((_n - 10)) more"
  printf -v "$_var" '%s' "$_out"
}

# fzx::builtin <copy|copy-line|view|go|confirm> [args...]
fzx::builtin() {
  local name="${1:-}"
  shift
  case "$name" in
    copy-line)
      (($#)) || return 0
      # the line as it shows: the display whole again (split for --freeze-left), no hidden fields, no padding
      local _k=""
      [[ -n "${FZX_SESSION_DIR:-}" ]] && fzx::_kv_get "$FZX_SESSION_DIR/meta/freeze" _k 2> /dev/null
      if [[ -n "$_k" ]]; then
        printf '%s\n' "$@" | awk -F'\t' -v k="$_k" '{ s = $k; if ($NF != "") s = s " " $NF; sub(/ +$/, "", s); print s }' | fzx::clip
      else
        printf '%s\n' "$@" | fzx::clip
      fi
      ;;
    copy)
      (($#)) || return 0
      printf '%s\n' "$@" | fzx::clip
      ;;
    view)
      # the module's preview of the selection, in a pager (under fzx through the preview callback)
      if [[ -n "${FZX_SESSION:-}" ]]; then
        "$FZX_BIN" _cb preview "$@"
      elif [[ -n "${FZX_MODULE_DIR:-}" && -x "$FZX_MODULE_DIR/preview.sh" ]]; then
        "$FZX_MODULE_DIR/preview.sh" "$@"
      else
        printf '%s\n' "$@"
      fi | ${PAGER:-less -R}
      ;;
    go)
      fzx::require go
      fzx::go "$@"
      ;;
    confirm)
      local named=""
      fzx::confirm_items named "${@:2}"
      fzx::confirm "${1:-}" "$named"
      ;;
    *)
      printf 'fzx: unknown builtin action: %s\n' "$name" >&2
      return 2
      ;;
  esac
}

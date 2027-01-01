#!/usr/bin/env bash
# capture actions: paste values into the origin pane (edited first or not), open URLs; the transforms that move to another pane of the
# window and redraw the header
# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# capture::header <var>: which pane is read, its place among the window's panes, how much it holds and the
# keys that move on: "pane 2/3  %14  nvim  ~/src  ·  1840 lines, 41 on screen  ·  alt-. alt-, other panes"
capture::header() {
  local _scope _panes _n=0 _i=0 _p _cmd _path _keys=""
  _panes="$(command tmux list-panes -t "$CAPTURE_PANE" -F '#{pane_id}' 2> /dev/null)"
  while IFS= read -r _p; do
    ((++_n))
    [[ "$_p" == "$CAPTURE_PANE" ]] && _i="$_n"
  done <<< "$_panes"
  IFS=$'\t' read -r _cmd _path < <(command tmux display-message -p -t "$CAPTURE_PANE" $'#{pane_current_command}\t#{pane_current_path}')
  capture::scope _scope
  if [[ "$_scope" != pane ]]; then
    _n="$(capture::panes | wc -l)"
    printf -v "$1" 'every pane of the %s (%s)  ·  %s changes what is read' "$_scope" "${_n// /}" "${FZX_KEYS[capture.scope]:-alt-s}"
    return 0
  fi
  capture::geometry "$CAPTURE_PANE"
  ((_n > 1)) && _keys="  ·  ${FZX_KEYS[capture.next]:-alt-.} ${FZX_KEYS[capture.prev]:-alt-,} other panes"
  printf -v "$1" 'pane %s/%s  %s  %s  %s  ·  %s lines, %s on screen%s' "$_i" "$_n" "$CAPTURE_PANE" "$_cmd" \
    "$(fzx::tilde "$_path")" "$((CAPTURE_HISTORY + CAPTURE_HEIGHT))" "$CAPTURE_HEIGHT" "$_keys"
}

# capture::transform pane <next|prev> [args...] -- : read the window's next/previous pane (wrapping),
# remembered for the session; then redraw the header and reload
# capture::transform scope [args...] -- : the pane, every pane of its window, every pane of its session, in turn
# capture::transform header [args...] -- : the header text (through transform-header)
capture::transform() {
  local verb="${1:-}" dir panes=() i n reload scope
  shift
  case "$verb" in
    pane)
      dir="${1:-next}"
      shift
      capture::args "$@" || return
      mapfile -t panes < <(command tmux list-panes -t "$CAPTURE_PANE" -F '#{pane_id}')
      n="${#panes[@]}"
      ((n > 1)) || return 0
      capture::scope scope
      [[ "$scope" == pane ]] || return 0
      for ((i = 0; i < n; i++)); do [[ "${panes[i]}" == "$CAPTURE_PANE" ]] && break; done
      if [[ "$dir" == prev ]]; then i=$(((i - 1 + n) % n)); else i=$(((i + 1) % n)); fi
      fzx::state_set capture_pane "${panes[i]}"
      fzx::require opts
      fzx::reload_action "$(fzx::cb load)" reload
      printf 'transform-header(%s)+%s' "$(fzx::cb transform header "$@")" "$reload"
      ;;
    scope)
      capture::args "$@" || return
      capture::scope scope
      case "$scope" in pane) scope=window ;; window) scope=session ;; *) scope=pane ;; esac
      fzx::state_set capture_scope "$scope"
      fzx::require opts
      fzx::reload_action "$(fzx::cb load)" reload
      printf 'transform-header(%s)+%s' "$(fzx::cb transform header "$@")" "$reload"
      ;;
    header)
      local h
      capture::args "$@" || return
      capture::header h
      # with the component line in the header, it stays above the module's header
      if [[ "${FZX_HEADER_POSITION:-footer}" == header ]]; then
        fzx::meta_set header "$h"
        fzx::require nav
        fzx::nav_header
      else
        printf '%s\n' "$h"
      fi
      ;;
    split)
      # the fingers mode where fzf covers the pane: the list again in a split under it, this one ends
      capture::args "$@" || return
      capture::split && printf abort
      ;;
    stay)
      # <pane> <up> <column> <length>: leave the pane at the match
      local cmd job="" n
      [[ "${1:-}" =~ ^%[0-9]+$ ]] || return 0
      # the job that follows the list puts the pane back as it ends: the match is shown after that
      fzx::bg_alive "$FZX_SESSION_DIR" job && fzx::bg_stop
      for n in {1..50}; do
        if [[ -z "$job" ]] || ! kill -0 -- "-$job" 2> /dev/null; then break; fi
        sleep 0.02
      done
      if capture::fingers_cmd cmd; then
        "$cmd" show-match "${@:1:4}" > /dev/null 2>&1
        # the split closing resizes the pane, which drops the selection: the server makes it again after that
        command tmux run-shell -b -d 0.3 "$(printf '%q ' "$cmd" show-match "${@:1:4}")"
      fi
      command tmux select-pane -t "$1" 2> /dev/null
      printf abort
      ;;
    follow) capture::follow ;;
    *) return 2 ;;
  esac
}

# capture::split: the fingers mode in a split below CAPTURE_ORIGIN (FZX_CAPTURE_SPLIT_SIZE), with fzx's own places
# (FZX_STATE_DIR and the like) and as if opened from that pane (FZX_ORIGIN_PANE)
capture::split() {
  local env=() v pane cwd
  fzx::tmux_literal "$PWD" cwd
  for v in FZX_RUNTIME_DIR FZX_STATE_DIR FZX_CONFIG_DIR FZX_CACHE_DIR FZX_MODULE_PATH FZX_CAPTURE_FINGERS_CMD \
    FZF_DEFAULT_OPTS_FILE PATH; do
    [[ -n "${!v:-}" ]] && env+=(-e "$v=${!v}")
  done
  pane="$(command tmux split-window -v -P -F '#{pane_id}' -l "${FZX_CAPTURE_SPLIT_SIZE:-40%}" -t "$CAPTURE_ORIGIN" -c "$cwd" "${env[@]}" \
    -e FZX_CAPTURE_SPLIT=1 -e "FZX_ORIGIN_PANE=$CAPTURE_ORIGIN" -e "FZF_DEFAULT_OPTS=${FZF_DEFAULT_OPTS:+$FZF_DEFAULT_OPTS }--height=100%" \
    "$FZX_BIN" -m capture:fingers --pane "$CAPTURE_ORIGIN" 2> /dev/null)" || return
  # a popup that closes gives the keys back to the pane under it: the server selects the split after that
  command tmux run-shell -b -d 0.3 "tmux select-pane -t $pane"
}

# capture::action <paste|edit|open> [args...] -- <values...>
#   paste: the values, one per line, into the origin pane as a bracketed paste through a private buffer
#          (nothing typed as keys, no Enter)
#   edit:  the values in $EDITOR first, then pasted the same way; emptied (or :cq) pastes nothing
#   open:  urls mode: each URL in the browser
capture::action() {
  local action="${1:-}" args=()
  shift
  case "$action" in paste | edit | open) ;; *) printf 'capture: unknown action: %s\n' "$action" >&2; return 2 ;; esac
  while (($#)) && [[ "$1" != -- ]]; do args+=("$1"); shift; done
  shift
  (($#)) || return 0
  capture::args "${args[@]}" || return
  case "$action" in
    paste) capture::paste "$@" ;;
    edit)
      local text
      fzx::require builtin
      fzx::edit_text text < <(
        IFS=$'\n'
        printf '%s' "$*"
      ) || return 0
      capture::paste "$text"
      ;;
    open)
      [[ "${FZX_MODE:-lines}" == urls ]] || { printf 'capture: open applies to urls\n' >&2; return 2; }
      fzx::require builtin
      fzx::open_url "$@"
      ;;
  esac
}

# capture::paste <values...>: into CAPTURE_ORIGIN (see capture::action)
capture::paste() {
  local buffer rc
  buffer="fzx-capture-$BASHPID"
  # one value per line, no newline after the last
  (
    IFS=$'\n'
    printf '%s' "$*"
  ) | command tmux load-buffer -b "$buffer" - || return
  command tmux paste-buffer -p -d -b "$buffer" -t "$CAPTURE_ORIGIN"
  rc=$?
  ((rc == 0)) || command tmux delete-buffer -b "$buffer" 2> /dev/null
  # the clipboard module's paste history (lib/snippets.sh)
  if ((rc == 0)); then
    fzx::require snippets
    fzx::paste_record capture "$(
      IFS=$'\n'
      printf '%s' "$*"
    )"
  fi
  return "$rc"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" capture
  capture::action "$@"
}

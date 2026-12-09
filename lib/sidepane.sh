#!/usr/bin/env bash
# sidepane: the tmux pane a module opens beside fzx for a tool of its own (sandbox's target, tests' watch,
# colors' sample). FZX_SIDE_PANE: split (the default) splits the pane, float lays a floating pane (tmux
# next-3.9's new-pane) over the same right-hand side, where this tmux has new-pane; elsewhere a split.

# fzx::side_pane_float: FZX_SIDE_PANE asks for a float and this tmux can make one
fzx::side_pane_float() {
  [[ "${FZX_SIDE_PANE:-split}" == float ]] && command tmux list-commands new-pane > /dev/null 2>&1
}

# fzx::side_pane <target|""> <size> [split-window options...] [-- command...]: a pane on the right of
# TARGET's window part, SIZE wide (cells or N%), as `split-window -h -l SIZE`; with a float, `new-pane -A` (it
# stays above a zoomed pane) SIZE wide, the window's full height, at its right edge. The options both take
# (-d, -P -F, -c, -e) pass through; its output (-P) is tmux's.
fzx::side_pane() {
  local target="$1" size="$2" at=() ww x
  shift 2
  [[ -n "$target" ]] && at=(-t "$target")
  if ! fzx::side_pane_float; then
    command tmux split-window -h -l "$size" "${at[@]}" "$@"
    return
  fi
  if [[ "$size" == *% ]]; then
    x="$((100 - ${size%\%}))%"
  else
    ww="$(command tmux display-message -p "${at[@]}" '#{window_width}' 2> /dev/null)"
    [[ "$ww" =~ ^[0-9]+$ ]] || ww=0
    x=$((ww > size ? ww - size : 0))
  fi
  command tmux new-pane -A -x "$size" -y 100% -X "$x" -Y 0 "${at[@]}" "$@"
}

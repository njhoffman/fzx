#!/usr/bin/env bash
# capture: URLs, paths, hashes, commands and more out of a tmux pane.
# URLs, paths, words, hashes, IPs, quoted strings, commands, emails, git remotes or lines out of a tmux pane, the visible screen first, then the
# scrollback, or what tmux-fingers would hint (fingers: shown in the pane as you move), each row marked with where it was. `fzx -m capture[:mode] [--pane %N]`. alt-. / alt-, read
# the window's next or previous pane, alt-s the whole window or session; enter prints the values, alt-V pastes them into the origin pane.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"
# shellcheck source=./actions.sh
source "$FZX_MODULE_DIR/actions.sh"

# shellcheck disable=SC2034  # FZX_ACTION_ARGS*: read by lib/actions.sh
capture::opts() {
  # fzf's popup or split changes TMUX_PANE: keep the pane fzx was opened from for the callbacks
  export FZX_TMUX_PANE="${FZX_TMUX_PANE:-${TMUX_PANE:-}}"
  capture::args "${FZX_ARGS[@]}" || return
  local cb_args="" header
  ((${#FZX_ARGS[@]})) && printf -v cb_args '%q ' "${FZX_ARGS[@]}"
  cb_args+="--"
  # the origin pane as it is before fzf draws (inline, fzf takes over that very pane)
  fzx::in_session && capture::snapshot
  capture::header header
  FZX_OPTS+=(
    --delimiter=$'\t' --with-nth=2 --accept-nth=1 --tiebreak=index --multi
    --preview "$(fzx::cb preview "$cb_args" '{s1}' '{3}' '{4}')"
    '--preview-window=right,50%,nohidden'
    "--header=$header"
  )
  if fzx::in_session && [[ "${FZX_MODE:-}" == fingers ]]; then
    # the match is shown in the pane itself: no preview (opts_build puts this in the session)
    FZX_PREVIEW_LAYOUTS=("0:hidden")
    FZX_OPTS+=('--preview-window=hidden')
    if capture::_follows; then
      local focus
      printf -v focus '%q' "$FZX_SESSION_DIR/state/capture_focus"
      FZX_OPTS+=(--bind "focus:+execute-silent(echo {4} {5} {6} {7} > $focus)")
    else
      FZX_OPTS+=(--bind "start:+transform($(fzx::cb transform split "$cb_args"))")
    fi
    fzx::bind enter "transform:$(fzx::cb transform stay '{4} {5} {6} {7}')" "fingers: leave the pane at the match"
  fi
  FZX_ACTION_ARGS="$cb_args {+s1}"
  FZX_ACTION_ARGS_FOR['copy']='{+s1}'
  if fzx::in_session; then
    fzx::bind "${FZX_KEYS[capture.next]}" "transform:$(fzx::cb transform pane next "$cb_args")" "capture the window's next pane"
    fzx::bind "${FZX_KEYS[capture.prev]}" "transform:$(fzx::cb transform pane prev "$cb_args")" "capture the window's previous pane"
    fzx::bind "${FZX_KEYS[capture.scope]}" "transform:$(fzx::cb transform scope "$cb_args")" "capture the pane, its whole window, or its session"
  fi
}

fzx::module_main "$@"

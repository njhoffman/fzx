#!/usr/bin/env bash
# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh" || :

# tmux-env::nvim <mode> [module args...]: the whole list as plain text in nvim with tmux syntax (the tmux.* helpers' --nvim)
tmux-env::nvim() {
  local mode="$1" file
  # (gc removes it when this is killed with nvim open)
  fzx::mktemp file --suffix=".$mode" || return
  tmux-env::source "${@:2}" | cut -f2 | sed $'s/\e\\[[0-9;:]*m//g' > "$file"
  "${FZX_TMUX_NVIM:-nvim}" -c 'setlocal buftype=nofile filetype=tmux' -- "$file"
  rm -f -- "$file"
}

# tmux-env::run_binding <metadata json>: keys mode, the first selection: the binding runs as if its key were
# pressed (send-keys -K on the client, after switch-client -T for a table other than root), so its command
# is parsed and targeted by tmux exactly as from the keyboard. fzx exits first (become): the replay waits
# FZX_TMUX_RUN_DELAY (0.3s) in a detached process, so a popup is gone before the key arrives. Copy-mode
# tables and unassigned keys are refused; a binding that kills something asks first, unless tmux's own
# confirm-before wraps it.
tmux-env::run_binding() {
  local table key command session client
  [[ -n "${TMUX:-}" ]] || { printf 'tmux: run needs to be inside tmux\n' >&2; return 2; }
  IFS=$'\t' read -r table key command < <(python3 -c '
import json, sys
d = json.loads(sys.argv[1])
if d.get("unassigned") or not d.get("command"):
    sys.exit(1)
print(d["table"], d["key"], " ".join(d["command"].split()), sep="\t")' "$1") || {
    printf 'tmux: nothing is bound to that key\n' >&2
    return 2
  }
  case "$table" in
    copy-mode | copy-mode-vi) printf 'tmux: %s bindings run only in copy mode\n' "$table" >&2; return 2 ;;
  esac
  if [[ " $command" =~ [[:space:]\;]kill- && "$command" != confirm-before* ]]; then
    fzx::require builtin
    fzx::confirm "Run $table $key:" "$command" || return 0
  fi
  local origin=() detach=(setsid -f)
  [[ -z "$TMUX_TARGET_PANE" ]] || origin=(-t "$TMUX_TARGET_PANE")
  session="$(command tmux display-message -p "${origin[@]}" '#{session_id}')" || return
  # the session's most recently active client
  client="$(command tmux list-clients -t "$session" -F '#{client_activity} #{client_name}' | sort -rn | head -1)"
  client="${client#* }"
  [[ -n "$client" ]] || { printf 'tmux: no client is attached to %s\n' "$session" >&2; return 2; }
  # a ; at the end of an argument ends tmux's command: the key ; (M-; too) goes escaped
  [[ "$key" != *';' ]] || key="${key%;}\\;"
  command -v setsid > /dev/null || detach=(nohup)
  # shellcheck disable=SC2016  # expanded by the detached bash
  "${detach[@]}" bash -c '
    sleep "$1"
    [[ "$3" == root ]] || command tmux switch-client -c "$2" -T "$3"
    command tmux send-keys -K -c "$2" -- "$4"' _ "${FZX_TMUX_RUN_DELAY:-0.3}" "$client" "$table" "$key" \
    < /dev/null > /dev/null 2>&1 &
}

# tmux-env::action <verb> [module args...] -- [ids...]. No row is run as a tmux command: run replays a key instead
tmux-env::action() {
  local action="${1:-}" mode="${FZX_MODE:-keys}" given=()
  shift
  tmux::args "$@" || return
  while (($#)) && [[ "$1" != -- ]]; do given+=("$1"); shift; done
  case "$action" in
    nvim) tmux-env::nvim "$mode" "${given[@]}" ;;
    run)
      [[ "$mode" == keys && -n "${TMUX_IDS[0]:-}" ]] || return 0
      tmux-env::run_binding "${TMUX_IDS[0]}"
      ;;
    *) printf 'tmux-env: unknown action: %s\n' "$action" >&2; return 2 ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" tmux-env
  tmux-env::action "$@"
}

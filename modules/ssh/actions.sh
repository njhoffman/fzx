#!/usr/bin/env bash
# ssh actions on the selected targets ([user@]host): connect (a tmux window, else this terminal), here (this
# terminal), send and fetch (rsync, else scp; they ask the paths), copy-id (ssh-copy-id), edit (~/.ssh/config)

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# ssh::_here <target>: ssh on the terminal fzx was started from (FZX_TTY in tests)
ssh::_here() {
  local tty="${FZX_TTY:-/dev/tty}"
  command ssh "$1" <> "$tty" >&0 2>&0
}

# a tmux window's command, the target its argument: ssh, and when that fails itself (255: no connection, refused, lost)
# the window stays until a key, so its error can be read. set -m: ssh in a process group of its own, so tmux still names
# ssh as what runs there (pane_current_command)
# shellcheck disable=SC2016  # the window's bash expands it
SSH_WINDOW='set -m; ssh "$1"; rc=$?
  ((rc != 255)) || { printf "\nssh failed (exit 255), press a key "; IFS= read -rsn1; }
  exit "$rc"'

# ssh::connect <target...>: each in a new tmux window named after its host (after the origin pane's window
# from the M-o popup); outside tmux the first one in this terminal
ssh::connect() {
  local t name rc=0
  if [[ -z "${TMUX:-}" ]] || ! command -v tmux > /dev/null; then
    ssh::_here "$1"
    return
  fi
  for t; do
    ssh::_split "$t"
    name="${SSH_DEST#*@}"
    name="${name%%.*}"
    if [[ -n "${FZX_ORIGIN_PANE:-}" ]]; then
      command tmux new-window -a -t "$FZX_ORIGIN_PANE" -n "$name" bash -c "$SSH_WINDOW" ssh "$t" || rc=1
    else
      command tmux new-window -n "$name" bash -c "$SSH_WINDOW" ssh "$t" || rc=1
    fi
  done
  return "$rc"
}

# ssh::_local <path> <var>: a local path as scp and rsync take it: one with a colon before its first slash (a:b.txt)
# would be HOST:PATH to them
ssh::_local() {
  local _p="$1"
  [[ "${_p%%/*}" != *:* ]] || _p="./$_p"
  printf -v "$2" '%s' "$_p"
}

# ssh::_copy <from> <to>: (SSH_PORT: the port of the one that is there) rsync -a with its progress (FZX_SSH_RSYNC, when installed), else scp -r
ssh::_copy() {
  local rsync="${FZX_SSH_RSYNC-rsync}"
  if [[ -n "$rsync" ]] && command -v "$rsync" > /dev/null; then
    command "$rsync" -a --info=progress2 ${SSH_PORT:+-e "ssh -p $SSH_PORT"} -- "$1" "$2"
  else
    command scp -r ${SSH_PORT:+-P "$SSH_PORT"} -- "$1" "$2"
  fi
}

# ssh::send <target>: a local path (asked, tab completes) to a directory there (asked, default ~)
ssh::send() {
  local path dest
  fzx::require ask
  fzx::ask "$FZX_STATE_DIR/ssh/send-paths" "send to $1, local path:" path || return 0
  path="${path/#\~/$HOME}"
  [[ -e "$path" ]] || { printf 'ssh: no such file or directory: %s\n' "$path" >&2; return 1; }
  fzx::ask "$FZX_STATE_DIR/ssh/send-dests" "into the directory on $1 (empty: ~):" dest || { (($? == 1)) || return 0; dest=""; }
  ssh::_split "$1"
  ssh::_local "$path" path
  ssh::_copy "$path" "$SSH_DEST:${dest}"
}

# ssh::_fetch_into <dir> <target> <path...>: those files there into the local directory. Their names are taken as
# they are (rsync -s; scp over sftp does not expand them)
ssh::_fetch_into() {
  local dir="$1" target="$2" rsync="${FZX_SSH_RSYNC-rsync}" p from=()
  shift 2
  ssh::_split "$target"
  for p; do from+=("$SSH_DEST:$p"); done
  mkdir -p -- "$dir" || return
  ssh::_local "$dir" dir
  if [[ -n "$rsync" ]] && command -v "$rsync" > /dev/null; then
    command "$rsync" -a -s --info=progress2 ${SSH_PORT:+-e "ssh -p $SSH_PORT"} -- "${from[@]}" "$dir/"
  else
    command scp ${SSH_PORT:+-P "$SSH_PORT"} -- "${from[@]}" "$dir/"
  fi
}

# ssh::_fetch_ok <dir> <path...>: those files can go into the local directory: no two have one name (2, said on
# the terminal), and a yes when some would replace what is there (1: a no). A path with a pattern in it is
# expanded over there, so what it would replace is not known: asked too
ssh::_fetch_ok() {
  local dir="${1%/}" p name there=()
  local -A seen=()
  shift
  for p; do
    name="${p%/}" name="${name##*/}"
    if [[ -n "${seen[$name]:-}" ]]; then
      printf 'ssh: two of them are named %s: fetch them one at a time\n' "$name"
      return 2
    fi
    seen[$name]=1
    if [[ "$name" == *[\*\?\[]* ]] && (($# == 1)); then
      there+=("what $p matches")
    elif [[ -d "${dir:-/}" ]]; then
      # dir/ copies what it holds into the directory itself
      [[ "$p" == */ || ! -e "$dir/$name" ]] || there+=("$dir/$name")
      [[ "$p" == */ ]] && there+=("what $p holds")
    elif [[ -e "$dir" ]]; then
      there+=("$dir")
    fi
  done
  ((${#there[@]})) || return 0
  fzx::require builtin
  fzx::confirm "replace what is there?" "${there[@]}"
}

# ssh::fetch <target> [path...]: the paths there, or one it asks for, into a local directory (asked, default here)
ssh::fetch() {
  local target="$1" path dest rc
  fzx::require ask
  if (($# > 1)); then
    shift
    fzx::ask "$FZX_STATE_DIR/ssh/fetch-dests" "fetch $# from $target into the local directory (empty: $PWD):" dest ||
      { (($? == 1)) || return 0; dest="."; }
    dest="${dest/#\~/$HOME}"
    rc=0
    if ssh::_fetch_ok "$dest" "$@"; then
      ssh::_fetch_into "$dest" "$target" "$@"
      rc=$?
    else
      rc=$?
      ((rc == 2)) || return 0
    fi
    fzx::pause "$rc"
    return "$rc"
  fi
  fzx::ask "$FZX_STATE_DIR/ssh/fetch-paths" "fetch from $1, remote path:" path || return 0
  fzx::ask "$FZX_STATE_DIR/ssh/fetch-dests" "into the local directory (empty: $PWD):" dest ||
    { (($? == 1)) || return 0; dest="."; }
  dest="${dest/#\~/$HOME}"
  ssh::_fetch_ok "$dest" "$path" || return 0
  ssh::_split "$1"
  ssh::_local "$dest" dest
  ssh::_copy "$SSH_DEST:$path" "$dest"
}

# ssh::edit <target>: the file defining the host (~/.ssh/config or one it Includes) in the editor at its Host
# line; a host none defines: ~/.ssh/config at its end
ssh::edit() {
  local conf="${FZX_SSH_CONFIG:-$HOME/.ssh/config}" host file="" line="" f editor=()
  ssh::_split "$1"
  host="${SSH_DEST#*@}"
  while IFS= read -r f; do
    line="$(awk -v h="$host" 'tolower($1) == "host" { for (i = 2; i <= NF; i++) if ($i == h) { print NR; exit } }' "$f")"
    [[ -n "$line" ]] && file="$f" && break
  done < <(ssh::_config_files)
  if [[ -z "$file" ]]; then
    file="$conf"
    line="$([[ -f "$conf" ]] && wc -l < "$conf" || echo 1)"
    mkdir -p -- "${conf%/*}"
  fi
  fzx::require go
  fzx::go_editor editor
  "${editor[@]}" "+${line:-1}" -- "$file"
}

# ssh::action <name> <targets...>
ssh::action() {
  local action="${1:-}"
  shift
  (($#)) || return 0
  case "$action" in
    connect) ssh::connect "$@" ;;
    here) ssh::_here "$1" ;;
    send) ssh::send "$1" ;;
    fetch) ssh::fetch "$@" ;;
    copy-id)
      ssh::_split "$1"
      command ssh-copy-id ${SSH_PORT:+-p "$SSH_PORT"} "$SSH_DEST"
      ;;
    edit) ssh::edit "$1" ;;
    *)
      printf 'ssh: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" ssh
  ssh::action "$@"
}

#!/usr/bin/env bash
# ssh: hosts from ~/.ssh/config, known_hosts and zsh-histdb's ssh, scp, rsync, mosh and sftp commands,
# last used first. `fzx -m ssh`. Enter connects in a new tmux window (alt-enter here), alt-s sends a path
# there, alt-F fetches one, ctrl-o lists the files there (`fzx -m ssh:files --host HOST [--dir DIR]`, where alt-F
# fetches the selected ones and enter prints HOST:PATH), alt-i installs your key, ctrl-e edits ~/.ssh/config at the host.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

# shellcheck disable=SC2034  # FZX_ACTION_ARGS*: read by lib/actions.sh
ssh::opts() {
  if [[ "$FZX_MODE" == files ]]; then
    ssh::args "${FZX_ARGS[@]}" || return
    [[ -n "$SSH_HOST" ]] || { printf 'ssh: files needs --host HOST\n' >&2; return 2; }
    # the host once, whatever is selected
    FZX_ACTION_ARGS='{1}'
    FZX_ACTION_ARGS_FOR['fetch']='{1} {+s2}'
    FZX_ACTION_ARGS_FOR['copy']='{+s2}'
    FZX_OPTS+=(
      --delimiter=$'\t'
      --with-nth=3
      --accept-nth='{1}:{2}'
      --multi
      --scheme=path
      --preview "$(fzx::cb preview '{s1}' '{2}')"
      "--header=$SSH_HOST:${SSH_DIR:-~}"
    )
    fzx::bind enter accept "print HOST:PATH of the selected files"
    return
  fi
  fzx::in_session && fzx::bind "${FZX_KEYS[ssh.files]}" "transform:$(fzx::cb nav goto ssh:files --host '{1}')" \
    "hosts: the files on the host"
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=3
    --accept-nth=1
    --tiebreak=index
    --preview "$(fzx::cb preview '{s1}' '{2}')"
  )
}

fzx::module_main "$@"

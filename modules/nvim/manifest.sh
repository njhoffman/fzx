#!/usr/bin/env bash
# nvim menu entries: the buffers and instances only while an nvim runs

nvim::manifest() {
  fzx::entry nvim "Neovim buffers"
  fzx::entry nvim:instances "Running Neovims"
  fzx::entry nvim:oldfiles "Neovim's recent files"
}

# nvim::_servers: the running ones, looked up once per menu listing
nvim::_servers() {
  if [[ -z "${_NVIM_RUNNING+x}" ]]; then
    fzx::require nvim
    _NVIM_RUNNING="$(fzx::nvim_panes < /dev/null | wc -l)"
  fi
}

nvim::applicable() {
  command -v nvim > /dev/null && command -v python3 > /dev/null || return 1
  [[ "$1" != nvim:oldfiles ]] || return 0
  nvim::_servers
  ((_NVIM_RUNNING > 0))
}

nvim::summary() {
  case "$1" in
    nvim | nvim:instances)
      # shellcheck source=./source.sh
      source "$(dirname "${BASH_SOURCE[0]}")/source.sh"
      nvim::_python summary
      ;;
  esac
}

# the summaries are cached once for every directory: they describe the machine, not the directory
nvim::summary_global() { :; }

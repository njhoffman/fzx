#!/usr/bin/env bash
# fzftab menu entries

fzftab::manifest() {
  fzx::entry fzftab "fzf-tab's group colors"
  fzx::entry fzftab:cycle "fzf-tab's cycle colors"
  fzx::entry fzftab:colors "fzf-tab's global colors"
  fzx::entry fzftab:settings "fzf-tab's settings"
  fzx::entry fzftab:seen "Group names fzf-tab has met"
  fzx::entry fzftab:sources "Command lines fzx modules draw in fzf-tab"
}

# the colors file is ~/.shell's; the names need fzf-tab's group-log, the sources their file
fzftab::applicable() {
  case "$1" in
    fzftab:seen) [[ -r "${FZX_FZFTAB_GROUP_LOG:-${XDG_STATE_HOME:-$HOME/.local/state}/fzf-tab/groups.tsv}" ]] ;;
    fzftab:sources) [[ -r "${FZX_FZFTAB_SOURCES_FILE:-${SHELL_ROOT:-$HOME/.shell}/zsh/plugin-configs/fzf-tab-sources.tsv}" ]] ;;
    *) [[ -r "${FZX_FZFTAB_COLORS_FILE:-${SHELL_ROOT:-$HOME/.shell}/zsh/plugin-configs/fzf-tab-colors.tsv}" ]] ;;
  esac
}

# fzftab::summary <target>: how many rows the file and the log have
fzftab::summary() {
  local colors="${FZX_FZFTAB_COLORS_FILE:-${SHELL_ROOT:-$HOME/.shell}/zsh/plugin-configs/fzf-tab-colors.tsv}"
  local log="${FZX_FZFTAB_GROUP_LOG:-${XDG_STATE_HOME:-$HOME/.local/state}/fzf-tab/groups.tsv}"
  local sources="${FZX_FZFTAB_SOURCES_FILE:-${SHELL_ROOT:-$HOME/.shell}/zsh/plugin-configs/fzf-tab-sources.tsv}"
  case "$1" in
    fzftab) printf '%s\n' "$(fzx::plural "$(grep -c '^map' "$colors" 2> /dev/null)" pattern)" ;;
    fzftab:cycle) printf '%s\n' "$(fzx::plural "$(grep -c '^cycle' "$colors" 2> /dev/null)" color)" ;;
    fzftab:colors) printf '%s set\n' "$(fzx::plural "$(grep -c $'^color\t' "$colors" 2> /dev/null)" role)" ;;
    fzftab:settings) printf '%s set\n' "$(fzx::plural "$(grep -c $'^set\t' "$colors" 2> /dev/null)" setting)" ;;
    fzftab:seen) printf '%s\n' "$(fzx::plural "$(cut -f1 "$log" 2> /dev/null | sort -u | wc -l)" name)" ;;
    fzftab:sources) printf '%s\n' "$(fzx::plural "$(grep -cv '^#' "$sources" 2> /dev/null)" 'command line')" ;;
  esac
}

# the summaries are cached once for every directory: they describe files in the home directory
fzftab::summary_global() { :; }

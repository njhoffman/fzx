# shellcheck shell=bash
# fzx.bash: bash integration, the counterpart of shell/fzx.zsh (source it from bashrc, after fzf's
# `eval "$(fzf --bash)"` for **<TAB>). Widgets bound with bind -x insert or cd into what a module prints; g, gg
# and v jump through `fzx jump`; `CMD **<TAB>` opens the module shell/complete-target.sh picks. Sourcing it runs
# no process (the jump and completion mapping is in-shell): an interactive bash pays only for what it uses.
# Bash 4.3 or newer (bind -x with READLINE_LINE, declare -g).

[[ $- == *i* ]] || return 0

if [[ "${BASH_SOURCE[0]}" == */* ]]; then _FZX_BASH_DIR="${BASH_SOURCE[0]%/*}"; else _FZX_BASH_DIR=.; fi
# a symlinked fzx.bash (its directory has no complete-target.sh): the real one's directory
[[ -f "$_FZX_BASH_DIR/complete-target.sh" ]] || _FZX_BASH_DIR="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
# shellcheck source=complete-target.sh
source "$_FZX_BASH_DIR/complete-target.sh"

# Keys (readline notation), set before sourcing to change one, or to empty to leave it unbound; none bound with
# FZX_BASH_NO_BIND=1
declare -gA FZX_BASH_KEYS
: "${FZX_BASH_KEYS[files]=\ef}" # insert file paths
: "${FZX_BASH_KEYS[dirs]=\ed}"  # cd into a directory below this one
: "${FZX_BASH_KEYS[jump]=\ej}"  # cd into a frecent directory (recent module, as g picks it)
: "${FZX_BASH_KEYS[git]=\eg}"   # insert paths, a hash or a branch from the git module
: "${FZX_BASH_KEYS[ps]=\ep}"    # insert pids
: "${FZX_BASH_KEYS[menu]=\em}"  # open the menu, insert what it returns
: "${FZX_BASH_KEYS[history]=\C-r}" # history: replace the line
: "${FZX_BASH_KEYS[repos]=\er}" # cd into a git repository (repos module)
: "${FZX_BASH_HISTORY_MODE:=global}" # the history widget's first mode: global, host, directory or session

# fzx-bash-run <fzx args...>: fzx as a picker (FZX_PRINT=1: enter prints the selection rather than acting on it)
fzx-bash-run() {
  FZX_DIRSTACK="$(dirs -l -p 2> /dev/null)" FZX_PRINT=1 command "${FZX_BASH_BIN:-fzx}" "$@"
}

# fzx-bash-format: selection lines on stdin -> one shell-quoted word each, space-separated; paths under the
# current directory relative (the directory itself "."), against both $PWD and its resolved form, since modules
# print resolved paths
fzx-bash-format() {
  local line dir out="" real
  real="$(pwd -P)"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    for dir in "${PWD%/}" "${real%/}"; do
      if [[ "$line" == "$dir" ]]; then
        line=.
        break
      elif [[ "$line" == "$dir/"* ]]; then
        line="${line#"$dir"/}"
        # a name that starts with a dash would be read as a switch
        [[ "$line" == -* ]] && line="./$line"
        break
      fi
    done
    printf -v line '%q' "$line"
    out+="${out:+ }$line"
  done
  printf '%s' "$out"
}

# fzx-bash-insert [fzx args...]: run fzx and insert its formatted output at the cursor (a bind -x widget)
fzx-bash-insert() {
  local words before
  words="$(fzx-bash-run "$@" < /dev/tty | fzx-bash-format)"
  [[ -n "$words" ]] || return 0
  before="${READLINE_LINE:0:READLINE_POINT}"
  [[ -n "$before" && "$before" != *' ' ]] && words=" $words"
  READLINE_LINE="$before$words${READLINE_LINE:READLINE_POINT}"
  READLINE_POINT=$((READLINE_POINT + ${#words}))
}

fzx-files-widget() { fzx-bash-insert -m files; }
fzx-git-widget() { fzx-bash-insert -m git; }
fzx-ps-widget() { fzx-bash-insert -m ps; }
fzx-menu-widget() { fzx-bash-insert; }

# fzx-history-widget: the history module in FZX_BASH_HISTORY_MODE, seeded with the line; the chosen command
# replaces it (a bind -x widget cannot run it: enter does)
fzx-history-widget() {
  local out mode query=()
  case "${FZX_BASH_HISTORY_MODE:-global}" in
    global | host | directory | session) mode="${FZX_BASH_HISTORY_MODE:-global}" ;;
    *) mode=global ;;
  esac
  [[ -n "$READLINE_LINE" ]] && query=(-- "$READLINE_LINE")
  out="$(fzx-bash-run -m "history:$mode" "${query[@]}" < /dev/tty)"
  [[ -n "$out" ]] || return 0
  READLINE_LINE="$out"
  READLINE_POINT=${#out}
}

# __fzx_cd <fzx args...>: the cd command for the directory fzx prints, or nothing. The cd widgets run it from a
# macro, as fzf's alt-c does: the line is set aside, the command typed and run (so it is in history and the
# prompt is redrawn), and the line put back
__fzx_cd() {
  local dir
  dir="$(fzx-bash-run "$@" < /dev/tty | head -n 1)"
  [[ -n "$dir" ]] || return 0
  printf 'builtin cd -- %q' "$dir"
}
__fzx_cd_dirs() { __fzx_cd -m files:dirs; }
__fzx_cd_jump() { __fzx_cd jump; }
__fzx_cd_repos() { __fzx_cd -m repos; }

# fzx-bash-bind <name> <widget function> [cd]: the key FZX_BASH_KEYS[name] runs the widget in emacs and both vi
# keymaps; a cd widget through the macro (vi switches to emacs for it and back, ctrl-z, as fzf's bindings do)
fzx-bash-bind() {
  local key="${FZX_BASH_KEYS[$1]-}" map
  [[ -n "$key" ]] || return 0
  if [[ "${3:-}" == cd ]]; then
    bind -m emacs-standard "\"$key\": \" \\C-b\\C-k \\C-u\`$2\`\\e\\C-e\\C-\\e(\\C-m\\C-y\\C-h\\e \\C-y\\ey\\C-x\\C-x\\C-d\\C-y\\ey\\C-_\""
    bind -m vi-command "\"$key\": \"\\C-z$key\\C-z\""
    bind -m vi-insert "\"$key\": \"\\C-z$key\\C-z\""
    return 0
  fi
  for map in emacs-standard vi-command vi-insert; do
    bind -m "$map" -x "\"$key\": $2"
  done
}

if [[ "${FZX_BASH_NO_BIND:-0}" != 1 ]]; then
  # what the cd macro uses: a redraw, shell-expand-line, and ctrl-z between the vi and emacs keymaps (fzf binds the
  # same)
  bind -m emacs-standard '"\C-\e(": redraw-current-line'
  bind -m emacs-standard '"\e\C-e": shell-expand-line'
  bind -m vi-command '"\C-z": emacs-editing-mode'
  bind -m vi-insert '"\C-z": emacs-editing-mode'
  bind -m emacs-standard '"\C-z": vi-editing-mode'
  fzx-bash-bind files fzx-files-widget
  fzx-bash-bind git fzx-git-widget
  fzx-bash-bind ps fzx-ps-widget
  fzx-bash-bind menu fzx-menu-widget
  fzx-bash-bind history fzx-history-widget
  fzx-bash-bind dirs __fzx_cd_dirs cd
  fzx-bash-bind jump __fzx_cd_jump cd
  fzx-bash-bind repos __fzx_cd_repos cd
fi

# g [words...], gg [words...], v [words...]: as in shell/fzx.zsh (lib/jump.sh), unless FZX_BASH_NO_JUMP=1
if [[ "${FZX_BASH_NO_JUMP:-0}" != 1 ]]; then
  _FZX_JUMP_LAST=()
  # fzx-jump [--pick] [--] [words...]: cd where `fzx jump` says, then show where that is
  fzx-jump() {
    local dir
    dir="$(command "${FZX_BASH_BIN:-fzx}" jump "$@" < /dev/tty)" || return
    [[ -n "$dir" && -d "$dir" ]] || return 1
    builtin cd -- "$dir" || return
    if command -v prettypath > /dev/null; then
      printf '%s\n' "$PWD" | prettypath --format='  %icon% %dir%%name%'
    else
      if [[ "$PWD" == "$HOME" ]]; then printf '  ~\n'; else printf '  %s\n' "${PWD/#$HOME\//\~/}"; fi
    fi
  }
  # the function keyword: an alias of the same name would otherwise break the definition
  function g {
    (($#)) && _FZX_JUMP_LAST=("$@")
    fzx-jump -- "$@"
  }
  function gg {
    (($#)) || set -- "${_FZX_JUMP_LAST[@]}"
    (($#)) && _FZX_JUMP_LAST=("$@")
    fzx-jump --pick -- "$@"
  }
  function v {
    local files=() f
    mapfile -t files < <(command "${FZX_BASH_BIN:-fzx}" jump --files -- "$@" < /dev/tty)
    for f in "${!files[@]}"; do [[ -n "${files[f]}" ]] || unset 'files[f]'; done
    ((${#files[@]})) || return 1
    for f in "${files[@]}"; do
      printf '  \e[38;5;8;3m%s\e[0m\n' "${f/#$HOME\//\~/}"
    done
    printf '  \e[38;5;8m(%s file(s) to edit)\e[0m\n' "${#files[@]}"
    # EDITOR may hold arguments (nvim -p)
    # shellcheck disable=SC2086
    ${EDITOR:-nvim} -- "${files[@]}"
  }
fi

# **<TAB> (fzf's completion.bash, FZF_COMPLETION_TRIGGER) backed by fzx modules, unless FZX_BASH_NO_COMPLETE=1:
# for the commands in FZX_BASH_COMPLETE, the module shell/complete-target.sh picks, the picks replacing the
# trigger, shell-quoted; no target: fzf's path completion. Without the trigger, the command's own completion
# (fzf's _fzf_handle_dynamic_completion). sudo and the like hand over to the command they run themselves
# (bash-completion's _command_offset).
[[ -n "${FZX_BASH_COMPLETE+x}" ]] || FZX_BASH_COMPLETE=(kill ssh docker systemctl git)

# _fzf_complete_fzx: the completion function (its _fzf_ prefix keeps fzf from saving it as the "original")
_fzf_complete_fzx() {
  local cmd="${COMP_WORDS[0]#\\}" cur="${COMP_WORDS[COMP_CWORD]}" trigger="${FZF_COMPLETION_TRIGGER-**}" target words
  # (a command substitution being typed is left to bash: the quotes are literal)
  # shellcheck disable=SC2016
  if [[ -z "$trigger" || "$cur" != *"$trigger" || "$cur" == *'$('* || "$cur" == *'`'* ]]; then
    _fzf_handle_dynamic_completion "$cmd" "$@"
    return
  fi
  if ! target="$(fzx-complete-target "$cmd" "${COMP_WORDS[@]:1:COMP_CWORD-1}")"; then
    _fzf_path_completion "$@"
    return
  fi
  cur="${cur:0:${#cur}-${#trigger}}"
  words="$(fzx-bash-run -m "$target" --query="$cur" < /dev/tty | fzx-bash-format)"
  if [[ -n "$words" ]]; then COMPREPLY=("$words"); else COMPREPLY=("$cur"); fi
  # redraw the line after the picker (fzf's own way)
  bind '"\e[0n": redraw-current-line' 2> /dev/null
  printf '\e[5n'
  return 0
}

# fzx-bash-complete-install: fzx's completion for FZX_BASH_COMPLETE, through fzf's helpers (so the original
# completion stays reachable); fails while fzf's completion is not loaded
fzx-bash-complete-install() {
  local c
  declare -F __fzf_defc > /dev/null && declare -F __fzf_orig_completion > /dev/null || return 1
  __fzf_orig_completion < <(complete -p "${FZX_BASH_COMPLETE[@]}" 2> /dev/null)
  for c in "${FZX_BASH_COMPLETE[@]}"; do
    __fzf_defc "$c" _fzf_complete_fzx "-o default -o bashdefault"
  done
}

# fzf loaded after this file: installed at the first prompt that finds it, then the hook removes itself
_fzx_bash_complete_retry() {
  fzx-bash-complete-install || return 0
  PROMPT_COMMAND="${PROMPT_COMMAND//_fzx_bash_complete_retry;/}"
}

if [[ "${FZX_BASH_NO_COMPLETE:-0}" != 1 ]] && ! fzx-bash-complete-install; then
  PROMPT_COMMAND="_fzx_bash_complete_retry;${PROMPT_COMMAND:-}"
fi

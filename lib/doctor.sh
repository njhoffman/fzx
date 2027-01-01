#!/usr/bin/env bash
# doctor: what fzx needs and what it installed, checked. A row each: "✓" fine, "!" missing but optional (what goes
# without it), "✗" broken (exit 1). The installed man page and completions are compared with what this fzx prints
# now (fzx _man, fzx completion zsh|bash): a stale copy is silent otherwise, and completes or documents what was.

# fzx::_doctor_row <✓|!|✗> <text>: one row, the mark colored on a terminal; ✗ counts toward the exit status
fzx::_doctor_row() {
  local c=""
  case "$1" in
    ✓) c=32 ;;
    !) c=33 ;;
    ✗) c=31 _DOCTOR_FAIL=$((_DOCTOR_FAIL + 1)) ;;
  esac
  if [[ -t 1 && -z "${NO_COLOR:-}" || "${CLICOLOR_FORCE:-}" == 1 ]]; then
    printf '  \e[%sm%s\e[0m %s\n' "$c" "$1" "$2"
  else
    printf '  %s %s\n' "$1" "$2"
  fi
}

# fzx::_doctor_ver <version> <minimum>: true when the dotted version is at least the minimum
fzx::_doctor_ver() {
  [[ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -1)" == "$2" ]]
}

# fzx::_doctor_same <installed file> <generated text file> <what> <fix>: a row comparing the two (gzip'd man pages
# read through zcat)
fzx::_doctor_same() {
  local file="$1" short="${1/#$HOME/\~}" how=""
  [[ -L "$file" ]] && how=" -> $(readlink -f -- "$file" | sed "s|^$HOME|~|")"
  if if [[ "$file" == *.gz ]]; then zcat -- "$file" 2> /dev/null; else command cat -- "$file"; fi | cmp -s - "$2"; then
    fzx::_doctor_row ✓ "$3: $short$how"
  else
    fzx::_doctor_row ✗ "$3: $short$how is out of date: $4"
  fi
}

# fzx::doctor: the checks, in order: bash, fzf, the optional tools, fzx on PATH, the man page, the completions
fzx::doctor() {
  local _DOCTOR_FAIL=0 t tmp found f fzf_v="" tmux_v="" on_path version
  local -a missing=() zfiles=()
  case "${1:-}" in
    "") ;;
    *) printf 'fzx: doctor: no such switch: %s\n' "$1" >&2; return 2 ;;
  esac
  fzx::version version
  printf 'fzx %s (%s)\n' "$version" "${FZX_ROOT/#$HOME/\~}"
  # needed: bash 5.1 (EPOCHREALTIME, wait -n -p, ${array[*]@K}), fzf 0.77 (--preview2, --spinner, toggle-zoom, hl-bg colors, a wait that groups updates)
  if ((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] >= 501)); then
    fzx::_doctor_row ✓ "bash $BASH_VERSION"
  else
    fzx::_doctor_row ✗ "bash $BASH_VERSION: fzx needs bash 5.1 or newer"
  fi
  if type -P fzf > /dev/null; then
    read -r fzf_v _ < <(command fzf --version 2> /dev/null)
    if fzx::_doctor_ver "${fzf_v:-0}" 0.77; then
      fzx::_doctor_row ✓ "fzf $fzf_v"
    else
      fzx::_doctor_row ✗ "fzf ${fzf_v:-?}: fzx needs fzf 0.77 or newer (--preview2, --spinner)"
    fi
  else
    fzx::_doctor_row ✗ "fzf: not found on PATH"
  fi
  # optional: what goes without each
  if type -P tmux > /dev/null; then
    tmux_v="$(command tmux -V 2> /dev/null)"
    tmux_v="${tmux_v#tmux }"
    if command tmux list-commands new-pane > /dev/null 2>&1; then
      fzx::_doctor_row ✓ "tmux $tmux_v (popups, splits, floats)"
    else
      fzx::_doctor_row ! "tmux $tmux_v: no new-pane, so --float runs inline (tmux 3.9 has it)"
    fi
  else
    fzx::_doctor_row ! "tmux: not found; --popup, --split, --float and --to run inline or not at all"
  fi
  for t in jq curl python3 prettypath; do type -P "$t" > /dev/null || missing+=("$t"); done
  if ((${#missing[@]})); then
    fzx::_doctor_row ! "not found: ${missing[*]} (the modules that use them say so; prettypath: paths shown plain)"
  else
    fzx::_doctor_row ✓ "jq, curl, python3, prettypath"
  fi
  if type -P bsdtar > /dev/null || type -P 7z > /dev/null; then
    fzx::_doctor_row ✓ "bsdtar or 7z (archive previews)"
  else
    fzx::_doctor_row ! "bsdtar, 7z: not found; previews list tar archives, and zip with unzip, not 7z, rar or iso"
  fi
  # this fzx is the one on PATH
  on_path="$(type -P fzx)" || on_path=""
  if [[ -z "$on_path" ]]; then
    fzx::_doctor_row ! "fzx is not on PATH: just install links it into ~/.local/bin"
  elif [[ "$(readlink -f -- "$on_path")" == "$(readlink -f -- "$FZX_BIN")" ]]; then
    fzx::_doctor_row ✓ "on PATH: ${on_path/#$HOME/\~}"
  else
    fzx::_doctor_row ✗ "on PATH: ${on_path/#$HOME/\~} is another fzx ($(readlink -f -- "$on_path" | sed "s|^$HOME|~|"))"
  fi
  fzx::mktemp tmp -d || return
  # shellcheck disable=SC2064  # the directory now
  trap "rm -rf -- '$tmp'" RETURN
  # the man page man finds
  "$FZX_BIN" _man > "$tmp/man" 2> /dev/null
  f="$(env MANPAGER=cat man -w fzx 2> /dev/null | head -1)" || f=""
  if [[ -n "$f" && -f "$f" ]]; then
    fzx::_doctor_same "$f" "$tmp/man" "man page" "just install (a link to man/fzx.1 stays current)"
  else
    fzx::_doctor_row ! "man page: not installed (just install)"
  fi
  # zsh: every _fzx in the fpath an interactive zsh has (the user's own setup adds the directories); the first
  # is the one compinit loads, the others are stale copies waiting to be found (a link to one checked: once)
  if type -P zsh > /dev/null; then
    "$FZX_BIN" completion zsh > "$tmp/zsh" 2> /dev/null
    mapfile -t zfiles < <(SHELL_HISTORY=off HISTFILE='' timeout 10 zsh -ic 'print -rl -- $^fpath/_fzx(N)' < /dev/null 2> /dev/null |
      grep -E '^/.*/_fzx$' | while IFS= read -r f; do printf '%s\t%s\n' "$(readlink -f -- "$f")" "$f"; done |
      awk -F'\t' '!seen[$1]++ { print $2 }')
    if ((${#zfiles[@]})); then
      for f in "${zfiles[@]}"; do
        fzx::_doctor_same "$f" "$tmp/zsh" "zsh completion" "fzx completion zsh > ${f/#$HOME/\~}"
      done
    else
      fzx::_doctor_row ! "zsh completion: no _fzx in zsh's fpath (fzx completion zsh > \"\${fpath[1]}/_fzx\")"
    fi
  fi
  # bash: where bash-completion looks for it on demand
  "$FZX_BIN" completion bash > "$tmp/bash" 2> /dev/null
  found=0
  for f in "${BASH_COMPLETION_USER_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion}/completions/fzx" \
    /usr/share/bash-completion/completions/fzx /usr/local/share/bash-completion/completions/fzx /etc/bash_completion.d/fzx; do
    [[ -f "$f" ]] || continue
    found=1
    fzx::_doctor_same "$f" "$tmp/bash" "bash completion" "fzx completion bash > ${f/#$HOME/\~}"
  done
  ((found)) || fzx::_doctor_row ! "bash completion: not installed (README: Install)"
  ((_DOCTOR_FAIL == 0))
}

# fzx zsh integration: widgets that run an fzx module and put the result on the command line.
#
#   source /path/to/fzx/shell/fzx.zsh
#
# Keys (vi insert and command mode, and emacs) are bound unless FZX_ZSH_NO_BIND=1. Override any of them
# before sourcing, e.g. FZX_ZSH_KEYS[files]='^Xf'; an empty value leaves that widget unbound.
# A plain `fzf` (no options, nothing piped in) opens the files module instead, unless FZX_ZSH_NO_FZF=1.
# g and gg cd to frecent directories, v opens frecent files (fzx jump), unless FZX_ZSH_NO_JUMP=1.
# The shell's key bindings are dumped for the keybindings module unless FZX_ZSH_NO_KEYS_DUMP=1.
# Its aliases, functions and parameters are dumped for the shell module unless FZX_ZSH_NO_SHELL_DUMP=1.
# ghs and ghsc search GitHub, ghfetch downloads from a github.com URL, unless FZX_ZSH_NO_GITHUB=1.
# **<TAB> after kill, ssh, docker, systemctl and git opens an fzx module, unless FZX_ZSH_NO_COMPLETE=1.
# clone and repos clone repositories and keep their ~/git links, unless FZX_ZSH_NO_REPOS=1.

typeset -gA FZX_ZSH_KEYS
: ${FZX_ZSH_KEYS[files]=$'\ef'} # insert file paths
: ${FZX_ZSH_KEYS[dirs]=$'\ed'}  # cd into a directory below this one
: ${FZX_ZSH_KEYS[jump]=$'\ej'}  # cd into a frecent directory (recent module, as g picks it)
: ${FZX_ZSH_KEYS[git]=$'\eg'}   # insert paths, a hash or a branch from the git module
: ${FZX_ZSH_KEYS[ps]=$'\ep'}    # insert pids
: ${FZX_ZSH_KEYS[menu]=$'\em'}  # open the menu, insert what it returns
: ${FZX_ZSH_KEYS[menu-popup]=}  # the same in a tmux or Zellij popup (inline elsewhere); unbound by default
: ${FZX_ZSH_KEYS[history]='^R'}  # histdb history: replace the line (alt-enter runs it)
: ${FZX_ZSH_HISTORY_MODE:=global} # the history widget's first mode: global, host, directory or session
: ${FZX_ZSH_KEYS[repos]=$'\er'} # cd into a git repository (repos module)
: ${FZX_ZSH_KEYS[shell]=$'\es'} # insert a command, alias, function or parameter name (shell module)
: ${FZX_ZSH_KEYS[claude]=}       # cd into a Claude Code project (claude module); unbound by default
: ${FZX_ZSH_KEYS[snippets]=}     # insert a snippet's text as it is (snippets module); unbound by default

# keybindings: the shell's bindings for the keybindings module (fzx-keys-dump-file, from the module's
# dump.zsh), written at the first prompt (once the startup files have bound everything) and again, in the
# background, whenever an fzx widget runs
source "${${(%):-%x}:A:h}/../modules/keybindings/dump.zsh"
fzx-keys-refresh() {
  [[ "${FZX_ZSH_NO_KEYS_DUMP:-0}" == 1 ]] && return 0
  { fzx-keys-dump-file > /dev/null 2>&1 } &!
}
_fzx_keys_first_prompt() {
  add-zsh-hook -d precmd _fzx_keys_first_prompt
  fzx-keys-refresh
}
autoload -Uz add-zsh-hook
add-zsh-hook precmd _fzx_keys_first_prompt

# shell: the shell's aliases, functions and parameters for the shell module (fzx-shell-dump-file, from the
# module's dump.zsh, about 0.2s), written in the background at the first prompt, and before the shell
# widget opens the module, so the module shows this shell as it is now
source "${${(%):-%x}:A:h}/../modules/shell/dump.zsh"
_fzx_shell_first_prompt() {
  add-zsh-hook -d precmd _fzx_shell_first_prompt
  [[ "${FZX_ZSH_NO_SHELL_DUMP:-0}" == 1 ]] && return 0
  { fzx-shell-dump-file > /dev/null 2>&1 } &!
}
add-zsh-hook precmd _fzx_shell_first_prompt

# dirs: this shell's directory stack for the dirs module (dirs:stack): a widget and the fzx function pass it on
# (FZX_DIRSTACK, one directory a line), and every cd writes it to a file, for fzx started elsewhere (the tmux popup)
_fzx_dirstack_dump() {
  emulate -L zsh
  [[ "${FZX_ZSH_NO_SHELL_DUMP:-0}" == 1 ]] && return 0
  local dir="${FZX_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/fzx}/shell"
  [[ -d "$dir" ]] || return 0
  { print -r -- "${(F)dirstack}" >| "$dir/dirstack" } 2> /dev/null
  return 0
}
add-zsh-hook chpwd _fzx_dirstack_dump

# A widget runs at the prompt, where a shell's focus reporting may be on (\e[?1004h; ~/.shell's vi mode turns it
# on in precmd and off in preexec, which a widget never reaches): fzf reads the focus sequences as typing, an I or
# O in the query on every pane switch. So it goes off for the fzf or fzx a widget starts, and back on after it, for
# a shell that had it on.
_fzx_focus_off() {
  [[ -w "$TTY" ]] && print -n -- '\e[?1004l' >> "$TTY"
  return 0
}

_fzx_focus_restore() {
  if [[ -w "$TTY" ]] && ((${precmd_functions[(I)__shell_vi_precmd]})) && [[ "${SHELL_VI_FOCUS_INSERT:-always}" != off ]]; then
    print -n -- '\e[?1004h' >> "$TTY"
  fi
  return 0
}

# fzx-run <fzx args...>: fzx from a widget, with focus reporting off. The widgets insert or cd into what
# fzx prints, so it runs as a picker (FZX_PRINT=1): enter prints the selection instead of a default action.
fzx-run() {
  local rc
  _fzx_focus_off
  FZX_DIRSTACK="${(F)dirstack}" FZX_PRINT=1 command "${FZX_ZSH_BIN:-fzx}" "$@"
  rc=$?
  _fzx_focus_restore
  return "$rc"
}

# fzx-format: selection lines on stdin -> one shell-quoted word each, space-separated; paths under the
# current directory become relative (the directory itself becomes "."). Both the logical $PWD and its
# resolved form count, since modules print resolved paths and $PWD may run through a symlink.
fzx-format() {
  emulate -L zsh
  local line dir out=() dirs=("${PWD%/}" "${${PWD:A}%/}")
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    for dir in "${dirs[@]}"; do
      if [[ "$line" == "$dir" ]]; then
        line=.
        break
      elif [[ "$line" == "$dir/"* ]]; then
        line="${line#$dir/}"
        break
      fi
    done
    out+=("${(q-)line}")
  done
  print -rn -- "${(j: :)out}"
}

# fzx-insert [fzx args...]: run fzx and insert its formatted output at the cursor
fzx-insert() {
  emulate -L zsh
  setopt pipefail no_aliases
  local words
  fzx-keys-refresh
  words="$(fzx-run "$@" < /dev/tty | fzx-format)"
  if [[ -n "$words" ]]; then
    [[ -n "$LBUFFER" && "$LBUFFER" != *' ' ]] && words=" $words"
    LBUFFER+="$words"
  fi
  zle reset-prompt
}

fzx-files-widget() { fzx-insert -m files; }
fzx-git-widget() { fzx-insert -m git; }
fzx-ps-widget() { fzx-insert -m ps; }
fzx-menu-widget() { fzx-insert; }
# fzf's --popup hands the selection back to the fzf in this terminal, so insert works as inline
fzx-menu-popup-widget() { fzx-insert --popup; }

# fzx-history-widget: the history module in FZX_ZSH_HISTORY_MODE (global: every host, by default; alt-0
# and alt-9 step through the others), seeded with what is typed. The chosen command replaces the line;
# alt-enter (exit status 10) runs it. HISTDB_SESSION tells the session mode which session this shell is.
fzx-history-widget() {
  emulate -L zsh
  setopt pipefail no_aliases
  local out mode rc query=()
  fzx-keys-refresh
  [[ -n "$LBUFFER" ]] && query=(-- "$LBUFFER")
  case "${FZX_ZSH_HISTORY_MODE:-global}" in
    global | host | directory | session) mode="${FZX_ZSH_HISTORY_MODE:-global}" ;;
    *) mode=global ;;
  esac
  out="$(FZX_HISTDB_SESSION="${HISTDB_SESSION:-}" fzx-run -m "history:$mode" \
    "${query[@]}" < /dev/tty)"
  rc=$?
  if [[ -n "$out" ]]; then
    BUFFER="$out"
    CURSOR=$#BUFFER
  fi
  if ((rc == 10)) && [[ -n "$out" ]]; then
    zle accept-line
  else
    zle reset-prompt
  fi
}

# fzx-cd-widget-run <fzx args...>: cd into the directory fzx prints, through accept-line (like fzf's
# alt-c), so the cd is in history and prompt hooks run
fzx-cd-widget-run() {
  emulate -L zsh
  setopt pipefail no_aliases
  local dir
  fzx-keys-refresh
  dir="$(fzx-run "$@" < /dev/tty | head -n 1)"
  if [[ -z "$dir" ]]; then
    zle reset-prompt
    return 0
  fi
  zle push-line
  BUFFER="builtin cd -- ${(q-)dir}"
  zle accept-line
}

fzx-dirs-widget() { fzx-cd-widget-run -m files:dirs; }
fzx-jump-widget() { fzx-cd-widget-run jump; }
fzx-repos-widget() { fzx-cd-widget-run -m repos; }
fzx-claude-widget() { fzx-cd-widget-run -m claude; }

# fzx-snippets-widget: a saved snippet's text at the cursor as it is (not quoted: it is text to type)
fzx-snippets-widget() {
  emulate -L zsh
  local text
  text="$(fzx-run -m snippets < /dev/tty)"
  [[ -n "$text" ]] && LBUFFER+="$text"
  zle reset-prompt
}
fzx-shell-widget() {
  [[ "${FZX_ZSH_NO_SHELL_DUMP:-0}" == 1 ]] || fzx-shell-dump-file 2> /dev/null
  fzx-insert -m shell
}

# fzx-jump [--pick] [--] [words...]: cd where `fzx jump` says (see lib/jump.sh), then show where that is
fzx-jump() {
  emulate -L zsh
  local dir
  dir="$(command "${FZX_ZSH_BIN:-fzx}" jump "$@" < /dev/tty)" || return
  [[ -n "$dir" && -d "$dir" ]] || return 1
  builtin cd -- "$dir" || return
  if (($+commands[prettypath])); then
    print -r -- "$PWD" | prettypath --format='  %icon% %dir%%name%'
  else
    print -r -- "  ${PWD/#$HOME/~}"
  fi
}

# g [words...]: the best frecent match; again from inside a match, the next one (so repeating `g foo`
# steps through them). No words, or no match: a picker (no match: every directory under ~, words as the
# query). gg [words...]: one match cds, several open a picker over them; no words reuse the last ones.
typeset -ga _FZX_JUMP_LAST
fzx-cd() {
  emulate -L zsh
  (($#)) || set -- "${_FZX_JUMP_LAST[@]}"
  (($#)) && _FZX_JUMP_LAST=("$@")
  fzx-jump --pick -- "$@"
}
if [[ "${FZX_ZSH_NO_JUMP:-0}" != 1 ]]; then
  # the function keyword: an alias of the same name (an older g) would otherwise break the definition
  function g {
    (($#)) && _FZX_JUMP_LAST=("$@")
    fzx-jump -- "$@"
  }
  function gg { fzx-cd "$@"; }

  # v [words...]: open the frecent files matching the words in $EDITOR: all of them up to
  # FZX_RECENT_JUMP_MAX, a picker over more; no words, the picker over every recent file; no match, the
  # files picker on this directory. A path given as is opens straight away.
  function v {
    emulate -L zsh
    local files f
    files=("${(@f)$(command "${FZX_ZSH_BIN:-fzx}" jump --files -- "$@" < /dev/tty)}")
    files=(${files:#})
    ((${#files})) || return 1
    for f in "${files[@]}"; do
      print -r -- $'  \e[38;5;8;3m'"${f/#$HOME/~}"$'\e[0m'
    done
    print -r -- $'  \e[38;5;8m('"${#files}"$' file(s) to edit)\e[0m'
    ${=${EDITOR:-nvim}} -- "${files[@]}"
  }
fi

# fzf: with no options and nothing piped in, the files module (prettypath icons when installed) instead
# of fzf's own walker, as a picker (FZX_PRINT=1: enter prints the paths, as `vim $(fzf)` expects, rather than
# opening them). Anything else is the real fzf. From a widget (a history widget)
# focus reporting goes off around it; that test is ZLE_STATE, since `zle` fails in the $(...) widgets run fzf in.
# Scripts that start fzf themselves are out of reach here, and so is fzf-tab (it runs $commands[fzf]; since
# 1.3.0+nj.17 it turns focus reporting off itself).
if [[ "${FZX_ZSH_NO_FZF:-0}" != 1 ]]; then
  fzf() {
    local rc widget=${+ZLE_STATE}
    ((widget)) && _fzx_focus_off
    if (($# == 0)) && [[ -t 0 ]]; then
      FZX_PRINT=1 command "${FZX_ZSH_BIN:-fzx}" -m files
    else
      command fzf "$@"
    fi
    rc=$?
    ((widget)) && _fzx_focus_restore
    return "$rc"
  }
fi

# GitHub, unless FZX_ZSH_NO_GITHUB=1: ghs [query] searches repositories, ghsc [query] code, both in the
# github module (qualifiers work, quoted for the shell: ghs fzf language:go 'stars:>100'); ghfetch URL...
# [--dest DIR] downloads a file, or a directory under its own name, from a github.com URL into DIR (default
# here), and clones a repository's URL with ghq
_FZX_GITHUB_ACTIONS="${${(%):-%x}:A:h}/../modules/github/actions.sh"
_FZX_REPOS_ACTIONS="${${(%):-%x}:A:h}/../modules/repos/actions.sh"
if [[ "${FZX_ZSH_NO_GITHUB:-0}" != 1 ]]; then
  function ghs { command "${FZX_ZSH_BIN:-fzx}" -m github ${1:+--query} ${1:+"$*"}; }
  function ghsc { command "${FZX_ZSH_BIN:-fzx}" -m github:code ${1:+--query} ${1:+"$*"}; }
  function ghfetch { "$_FZX_GITHUB_ACTIONS" fetch "$@"; }
fi

# Repositories (what ~/.shell's repoman did), unless FZX_ZSH_NO_REPOS=1: clone REPO... clones with ghq
# (OWNER/REPO, a URL or anything ghq takes; your own over ssh) and links each into FZX_REPOS_LINKS_DIR
# (~/git); repos [--dry-run] links every ghq repository there and removes dead links; with --clone-missing
# it first clones your GitHub repositories that are not here yet
if [[ "${FZX_ZSH_NO_REPOS:-0}" != 1 ]]; then
  function clone { "$_FZX_GITHUB_ACTIONS" clone "$@"; }
  function repos {
    emulate -L zsh
    local dry=() missing=0 a
    for a in "$@"; do
      case "$a" in
        -n | -d | --dry-run) dry=(--dry-run) ;;
        -u | --update | --clone-missing) missing=1 ;;
        -h | --help)
          print 'usage: repos [--dry-run] [--clone-missing]   link ghq repositories into ${FZX_REPOS_LINKS_DIR:-~/git}'
          return 0
          ;;
        *) print -u2 "repos: unknown option: $a"; return 2 ;;
      esac
    done
    if ((missing)); then
      "$_FZX_GITHUB_ACTIONS" clone-missing "${dry[@]}" || return
    fi
    "$_FZX_REPOS_ACTIONS" links "${dry[@]}"
  }
fi

# **<TAB> completion (fzf's completion.zsh, FZF_COMPLETION_TRIGGER) backed by fzx modules, unless
# FZX_ZSH_NO_COMPLETE=1: for the commands in FZX_ZSH_COMPLETE, `kill **<TAB>` opens the ps module, `ssh` the
# ssh hosts, `docker`, `systemctl` and `git` the mode their subcommand takes (fzx-complete-target), and the
# picks replace the trigger, shell-quoted. A subcommand with no mode keeps fzf's path completion; after a
# wrapper in FZX_ZSH_COMPLETE_WRAPPERS (sudo kill **, env A=1 git add **), the command it runs. fzf
# defines its own _fzf_complete_kill and _ssh when it loads (often later, deferred by a plugin manager), so
# the functions are put back at each prompt until fzf's widget is there, then the hook removes itself.
typeset -ga FZX_ZSH_COMPLETE
(( ${#FZX_ZSH_COMPLETE} )) || FZX_ZSH_COMPLETE=(kill ssh docker systemctl git)

# fzx-complete-target <command> <words...>: the fzx target for completing after the command's words, or nothing
fzx-complete-target() {
  emulate -L zsh
  local cmd="$1" w sub="" sub2=""
  shift
  # the first two words that are not switches: the subcommand (docker image rm: image, rm)
  for w in "$@"; do
    [[ "$w" == -* ]] && continue
    if [[ -z "$sub" ]]; then sub="$w"; else sub2="$w"; break; fi
  done
  case "$cmd" in
    kill) print -r -- ps:user ;;
    ssh) print -r -- ssh:hosts ;;
    systemctl)
      [[ " $* " == *" --user "* ]] && print -r -- systemd:user || print -r -- systemd:system
      ;;
    docker)
      case "$sub" in
        rmi | history | save | push | tag) print -r -- docker:images ;;
        image) [[ "$sub2" == (rm|inspect|history|push|save|tag) ]] && print -r -- docker:images ;;
        volume) [[ "$sub2" == (rm|inspect) ]] && print -r -- docker:volumes ;;
        network) [[ "$sub2" == (rm|inspect|connect|disconnect) ]] && print -r -- docker:networks ;;
        exec | logs | stop | start | restart | rm | kill | inspect | attach | top | stats | port | pause | unpause | \
          wait | rename | commit | diff | export | update | container)
          print -r -- docker:containers
          ;;
      esac
      ;;
    git)
      case "$sub" in
        add | restore | rm | mv | diff | checkout-index | difftool | mergetool | blame) print -r -- git:status ;;
        checkout | switch | merge | rebase | branch | range-diff) print -r -- git:branches ;;
        # the first operand is a remote (no mode lists them: fzf's own then); the branches after it
        push | pull | fetch) [[ -n "$sub2" ]] && print -r -- git:branches ;;
        show | cherry-pick | revert | reset | log | format-patch | bisect) print -r -- git:log ;;
        # commit takes paths; a commit only after the switches that name one
        commit) [[ "${@[-1]}" == (--fixup|--squash|-c|-C|--reuse-message|--reedit-message) ]] && print -r -- git:log ;;
        tag | describe) print -r -- git:tags ;;
        stash) [[ "$sub2" == (apply|pop|drop|show|branch) ]] && print -r -- git:stash ;;
        worktree) [[ "$sub2" == (remove|move|lock|unlock|repair) ]] && print -r -- git:worktrees ;;
      esac
      ;;
  esac
}

# fzx-complete <command> <lbuf>: fzf's _fzf_complete_<command> contract: lbuf is the line before the word
# being completed, $prefix that word without the trigger. Runs the target's module as a picker with the
# prefix as its query; without a target, fzf's path completion
fzx-complete() {
  emulate -L zsh
  setopt pipefail no_aliases
  local cmd="$1" lbuf="$2" target words args
  args=(${(z)lbuf})
  # the words after the command (sudo, env assignments and the like come before it)
  args=("${(@)args[${args[(i)$cmd]}+1,-1]}")
  target="$(fzx-complete-target "$cmd" "${args[@]}")"
  if [[ -z "$target" ]]; then
    (( $+functions[_fzf_path_completion] )) && _fzf_path_completion "$prefix" "$lbuf"
    return
  fi
  fzx-keys-refresh
  words="$(fzx-run -m "$target" --query="${(Q)prefix}" < /dev/tty | fzx-format)"
  [[ -n "$words" ]] && LBUFFER="$lbuf$words "
  zle reset-prompt
}

# Commands that run the command after them: fzf picks its completion by the line's first word, so
# `sudo kill **` would get sudo's (paths). fzx's handler for each finds the command they run and completes for it
typeset -ga FZX_ZSH_COMPLETE_WRAPPERS
(( ${#FZX_ZSH_COMPLETE_WRAPPERS} )) || FZX_ZSH_COMPLETE_WRAPPERS=(sudo doas env command nohup nice exec)

# fzx-complete-inner <lbuf>: the command a wrapper runs (sudo -u root env A=1 kill -9: kill), or nothing yet
fzx-complete-inner() {
  emulate -L zsh
  local -a args=(${(z)1})
  local w wrapper="" i=1
  while (( i <= ${#args} )); do
    w="${(Q)args[i]}"
    if (( ${FZX_ZSH_COMPLETE_WRAPPERS[(Ie)$w]} )); then
      wrapper="$w"
    elif [[ -n "$wrapper" && "$w" == -* ]]; then
      # a switch with its value apart (sudo -u root, env -C dir, nice -n 5)
      case "$wrapper:$w" in
        (sudo:-[ughpCDrtUT] | doas:-[uC] | env:-[uCS] | nice:-n) (( i++ )) ;;
      esac
    elif [[ "$w" =~ '^[A-Za-z_][A-Za-z0-9_]*=' ]]; then
      :
    else
      print -r -- "$w"
      return
    fi
    (( i++ ))
  done
}

# fzx-complete-wrapped <lbuf>: completion after a wrapper (sudo, env): fzx's for the command it runs when that is
# in FZX_ZSH_COMPLETE, else that command's own fzf completion, else fzf's paths
fzx-complete-wrapped() {
  emulate -L zsh
  local inner="$(fzx-complete-inner "$1")"
  if [[ -n "$inner" ]] && (( ${FZX_ZSH_COMPLETE[(Ie)$inner]} )); then
    fzx-complete "$inner" "$1"
  elif [[ -n "$inner" ]] && (( $+functions[_fzf_complete_$inner] )); then
    "_fzf_complete_$inner" "$1"
  elif (( $+functions[_fzf_path_completion] )); then
    _fzf_path_completion "$prefix" "$1"
  fi
}

# fzx-complete-install: _fzf_complete_<command> for each command in FZX_ZSH_COMPLETE (fzx's own, replacing
# fzf's), and for each wrapper in FZX_ZSH_COMPLETE_WRAPPERS without a completion of its own; at each prompt
# until fzf's completion widget has loaded, then no more
fzx-complete-install() {
  local c
  for c in "${FZX_ZSH_COMPLETE[@]}"; do
    functions[_fzf_complete_$c]="fzx-complete ${(q)c} \"\$@\""
    # fzf's _post filter (kill's: the pid column) would cut fzx's words
    unfunction "_fzf_complete_${c}_post" 2> /dev/null
  done
  for c in "${FZX_ZSH_COMPLETE_WRAPPERS[@]}"; do
    [[ -z "${functions[_fzf_complete_$c]}" || "${functions[_fzf_complete_$c]}" == *fzx-complete-wrapped* ]] &&
      functions[_fzf_complete_$c]='fzx-complete-wrapped "$@"'
  done
  if (( $+functions[fzf-completion] )); then
    add-zsh-hook -d precmd fzx-complete-install
  fi
  return 0
}
# fzx-complete-install-redraw: fzf loaded while a line is typed (zsh-defer, zinit wait: after the first
# prompt) would keep its kill and ssh completion for that line; at each redraw until fzf's widget exists, then
# the functions once more and no more
fzx-complete-install-redraw() {
  (( $+functions[fzf-completion] )) || return 0
  fzx-complete-install
  add-zle-hook-widget -d line-pre-redraw fzx-complete-install-redraw
}
if [[ "${FZX_ZSH_NO_COMPLETE:-0}" != 1 ]]; then
  autoload -Uz add-zsh-hook
  fzx-complete-install
  add-zsh-hook precmd fzx-complete-install
  if (( ! $+functions[fzf-completion] )); then
    autoload -Uz add-zle-hook-widget
    add-zle-hook-widget line-pre-redraw fzx-complete-install-redraw
  fi
fi

# go (lib/go.sh: enter on a screen of paths), unless FZX_ZSH_NO_GO=1. A process cannot change its shell's
# directory, so fzx is a function here: run at the prompt, it goes where fzx's go leaves (FZX_GO_FILE); in a
# command substitution fzx prints that directory as before. In tmux the pane's @fzx_zsh option holds, in hex,
# FZX_ZSH_GO_KEY, a key bound to fzx-go-widget: the M-o popup's go sets @fzx_go to a command line and sends
# the key, and the widget runs it as a cd widget does (what was typed comes back after, push-line).
: ${FZX_ZSH_GO_KEY=$'\e[9271~'}
if [[ "${FZX_ZSH_NO_GO:-0}" != 1 ]]; then
  function fzx {
    emulate -L zsh
    local go dir rc
    if [[ ! -t 1 ]] || ! go="$(command mktemp "${TMPDIR:-/tmp}/fzx-go.XXXXXX")"; then
      FZX_DIRSTACK="${(F)dirstack}" command "${FZX_ZSH_BIN:-fzx}" "$@"
      return
    fi
    FZX_DIRSTACK="${(F)dirstack}" FZX_GO_FILE="$go" command "${FZX_ZSH_BIN:-fzx}" "$@"
    rc=$?
    dir="$(< "$go")"
    command rm -f -- "$go"
    [[ -n "$dir" && -d "$dir" ]] && builtin cd -- "$dir"
    return $rc
  }

  fzx-go-widget() {
    emulate -L zsh
    local line
    [[ -n "$TMUX_PANE" ]] || return 0
    line="$(command tmux show-options -pqv -t "$TMUX_PANE" @fzx_go 2> /dev/null)"
    command tmux set-option -pu -t "$TMUX_PANE" @fzx_go 2> /dev/null
    [[ -n "$line" ]] || return 0
    zle push-line
    BUFFER="$line"
    zle accept-line
  }
  zle -N fzx-go-widget
  if [[ -n "$FZX_ZSH_GO_KEY" ]]; then
    () {
      local map c hex=()
      for map in emacs viins vicmd; do
        bindkey -M "$map" "$FZX_ZSH_GO_KEY" fzx-go-widget
      done
      [[ -n "$TMUX" && -n "$TMUX_PANE" ]] || return 0
      for c in ${(s::)FZX_ZSH_GO_KEY}; do hex+=("$(printf '%02x' "'$c")"); done
      { command tmux set-option -p -t "$TMUX_PANE" @fzx_zsh "${(j: :)hex}" 2> /dev/null } &!
    }
  fi
fi

() {
  local name
  for name in files dirs jump git ps menu menu-popup history repos claude snippets shell; do
    zle -N "fzx-$name-widget"
  done
  [[ "${FZX_ZSH_NO_BIND:-0}" == 1 ]] && return
  local map
  for name in files dirs jump git ps menu menu-popup history repos claude snippets shell; do
    [[ -n "${FZX_ZSH_KEYS[$name]}" ]] || continue
    for map in emacs viins vicmd; do
      bindkey -M "$map" "${FZX_ZSH_KEYS[$name]}" "fzx-$name-widget"
    done
  done
}

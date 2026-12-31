#!/usr/bin/env bash
# sandbox actions on the selected rows (options: their names; actions: theirs; events: line numbers)
#   apply:    options: a flag set or unset, else its value asked (current as the default) and set; live when
#             fzf has an action for it (sandbox::live), else the target relaunches. actions: sent, an argument
#             asked for one that takes it. changes: an example shown, then run in the split on enter
#   unset:    options back to fzf's default: a toggle flipped back, anything else relaunches
#   reset:    every option unset, the target relaunched
#   relaunch: the target started again (its split made again when it was closed)
#   defaults: the target with or without the user's FZF_DEFAULT_OPTS(_FILE)
#   input:    what the target lists: sample, files, ps, or a command
#   export:   the options as an fzf command line, or in the changes mode the example, to the clipboard
#   clear:    the event log emptied

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# sandbox::_ask <prompt> <default> <var>: a line typed on the terminal (readline, the default filled in);
# fails on end of input. FZX_TTY (default /dev/tty): where it is read from, for tests
sandbox::_ask() {
  # IFS= keeps a value's leading and trailing spaces (a prompt's "> ")
  IFS= fzx::tty_read -r -e -i "$2" -p $'\e[1m'"$1"$'\e[0m ' "$3" < "${FZX_TTY:-/dev/tty}"
}

# sandbox::_arg_kind <option>: flag, value or optional (its argument as the man page writes it)
sandbox::_arg_kind() {
  local arg
  arg="$(awk -F'\t' -v o="$1" '$1 == o { print $2; exit }' "$(sandbox::cache options.tsv)")"
  case "$arg" in
    "" | -) printf flag ;;
    \[*) printf optional ;;
    *) printf value ;;
  esac
}

# sandbox::set_option <option>: set (a flag: on/off) on the target, live or by relaunching. A toggle goes
# live only from unset to its bare flag and back; with a value (--wrap=word) the target relaunches
sandbox::set_option() {
  local o="$1" kind live act cur="" v had=0 hint=""
  sandbox::opt_get "$o" cur && had=1
  kind="$(sandbox::_arg_kind "$o")"
  sandbox::live "$o" live || live=""
  act="${live%%$'\t'*}"
  if [[ "$kind" == flag ]]; then
    if ((had)); then sandbox::opt_unset "$o"; else sandbox::opt_set "$o" 0; fi
    if [[ "$live" == *$'\t'toggle ]]; then sandbox::send "$act"; else sandbox::relaunch; fi
    return
  fi
  [[ "$kind" == optional ]] && hint=" (empty: the flag alone)"
  sandbox::_ask "--$o=$hint" "$cur" v || return 0
  if [[ "$kind" == value && -z "$v" ]]; then
    local uk
    fzx::require keys
    fzx::action_hint action unset uk alt-x
    printf 'sandbox: --%s needs a value (%s unsets it)\n' "$o" "$uk" >&2
    return 1
  fi
  if [[ "$kind" == optional && -z "$v" ]]; then sandbox::opt_set "$o" 0; else sandbox::opt_set "$o" 1 "$v"; fi
  if [[ "$live" == *$'\t'value ]]; then
    sandbox::send "$act:$v"
  elif [[ "$live" == *$'\t'toggle && -z "$v" ]] && ((!had)); then
    sandbox::send "$act"
  else
    sandbox::relaunch
  fi
}

# sandbox::unset_option <option>: back to fzf's default (a toggle set bare flips back live)
sandbox::unset_option() {
  local o="$1" live cur
  sandbox::opt_get "$o" cur || return 0
  sandbox::opt_unset "$o"
  if sandbox::live "$o" live && [[ "$live" == *$'\t'toggle && -z "$cur" ]]; then
    sandbox::send "${live%%$'\t'*}"
  else
    sandbox::relaunch
  fi
}

# sandbox::send_action <action as the man page lists it>: sent, its argument asked for when it takes one
sandbox::send_action() {
  local a="$1" v
  case "$a" in
    *"("*")")
      sandbox::_ask "${a%%(*}:" "" v || return 0
      sandbox::send "${a%%(*}:$v"
      ;;
    *) sandbox::send "$a" ;;
  esac
}

# sandbox::ask_example <id>: the example in full, run in the split when enter alone follows: it is code from
# the network, and the preview may be hidden
sandbox::ask_example() {
  local row code v
  sandbox::change "$1" row || return
  case "$(cut -f2 <<< "$row")" in
    sh) ;;
    entry) printf 'sandbox: an entry has nothing to run; the examples are the rows marked ▶ under it\n' >&2; return 1 ;;
    *) printf 'sandbox: this example is not a shell command\n' >&2; return 1 ;;
  esac
  sandbox::example "$1" code || return
  printf '%s\n\n' "$code"
  sandbox::_ask "run it in the split? enter runs it, anything else does not:" "" v || return 0
  [[ -z "$v" ]] || return 0
  sandbox::run_example "$code"
}

sandbox::action() {
  local action="${1:-}" id args=() line rc=0 v
  shift
  [[ "${1:-}" == -- ]] && shift
  case "$action" in
    apply)
      # every marked option or action in turn, each asked for its value; the first failure stops the rest
      for id; do
        [[ -n "$id" ]] || continue
        case "${FZX_MODE:-options}" in
          options) sandbox::set_option "$id" || return ;;
          actions) sandbox::send_action "$id" || return ;;
          # one split: the first
          changes) sandbox::ask_example "$id"; return ;;
          *) return 0 ;;
        esac
      done
      ;;
    unset)
      [[ "${FZX_MODE:-options}" == options ]] || return 0
      for id; do sandbox::unset_option "$id" || rc=1; done
      ;;
    reset)
      : > "$(sandbox::dir)/opts"
      sandbox::relaunch || return
      ;;
    relaunch) sandbox::relaunch || return ;;
    defaults)
      # the user's FZF_DEFAULT_OPTS(_FILE) under the target, or fzf's own defaults
      if [[ -f "$(sandbox::dir)/bare" ]]; then
        rm -f -- "$(sandbox::dir)/bare"
        printf 'the target starts from your FZF_DEFAULT_OPTS again\n'
      else
        : > "$(sandbox::dir)/bare"
        printf 'the target starts from fzf'\''s own defaults (FZF_DEFAULT_OPTS and _FILE left out)\n'
      fi
      sandbox::relaunch
      ;;
    input)
      printf 'what the target lists: %ss%sample, %sf%siles here, %sp%sprocesses, or a command\n' \
        $'\e[1m' $'\e[0m' $'\e[1m' $'\e[0m' $'\e[1m' $'\e[0m'
      sandbox::_ask "input:" "" v || return 0
      case "$v" in
        "" | s | sample) line=sample ;;
        f | files) line=files ;;
        p | ps) line="ps" ;;
        *) line="cmd"$'\t'"$v" ;;
      esac
      printf '%s\n' "$line" > "$(sandbox::dir)/input"
      sandbox::relaunch
      ;;
    export)
      fzx::require builtin
      if [[ "${FZX_MODE:-options}" == changes ]]; then
        sandbox::example "${1:-}" v || { printf 'sandbox: not an example\n' >&2; return 1; }
        printf '%s\n' "$v" | fzx::clip || return
        printf 'copied: %s\n' "${v%%$'\n'*}"
        return 0
      fi
      sandbox::opt_args args
      printf -v line ' %q' "${args[@]}"
      printf 'fzf%s\n' "${args[*]:+$line}" | fzx::clip || return
      printf 'copied: fzf%s\n' "${args[*]:+$line}"
      ;;
    clear) : > "$(sandbox::dir)/events" ;;
    *)
      printf 'sandbox: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
  return "$rc"
}

# sandbox::transform <watch>
#   watch  the session's background job (sandbox::target_ensure starts it)
sandbox::transform() {
  case "${1:-}" in
    watch) sandbox::watch "$FZX_SESSION_DIR/fzf.sock" ;;
    *)
      printf 'sandbox: unknown transform: %s\n' "${1:-}" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$SANDBOX_MODULE_DIR" sandbox
  sandbox::action "$@"
}

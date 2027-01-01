#!/usr/bin/env bash
# Every mode emits id<TAB>display. IDs for tmux objects are stable across renames.

# tmux::args [--pane %N] [--prefix TEXT] [-- IDS...]; the tmux-env module (TMUX_ENV=1) has the reference lists' options too
# shellcheck disable=SC2034  # TMUX_IDS is consumed by preview.sh and actions.sh
tmux::args() {
  declare -ga TMUX_IDS=()
  declare -g TMUX_TARGET_PANE="${FZX_TMUX_PANE:-${TMUX_PANE:-}}"
  declare -ga TMUX_REFERENCE_ARGS=()
  declare -g TMUX_SESSION_PREFIX="${FZX_TMUX_SESSION_PREFIX:-}"
  while (($#)); do
    case "$1" in
      --pane)
        [[ "${2:-}" =~ ^%[0-9]+$ ]] || {
          printf 'tmux: --pane needs a pane id (%%N)\n' >&2
          return 2
        }
        TMUX_TARGET_PANE="$2"
        shift 2
        ;;
      --table | --option-scope | --options-file | --data-file | --kind)
        ((${TMUX_ENV:-0})) || { printf 'tmux: %s is an option of the tmux-env module\n' "$1" >&2; return 2; }
        [[ -n "${2:-}" && "$2" != -* ]] || { printf 'tmux: %s needs a value\n' "$1" >&2; return 2; }
        TMUX_REFERENCE_ARGS+=("$1" "$2"); shift 2
        ;;
      --user-only | --builtin-only)
        ((${TMUX_ENV:-0})) || { printf 'tmux: %s is an option of the tmux-env module\n' "$1" >&2; return 2; }
        TMUX_REFERENCE_ARGS+=("$1"); shift
        ;;
      --prefix)
        [[ -n "${2:-}" ]] || { printf 'tmux: --prefix needs a session-name prefix\n' >&2; return 2; }
        TMUX_SESSION_PREFIX="$2"; shift 2
        ;;
      --) shift; TMUX_IDS=("$@"); return 0 ;;
      *) printf 'tmux: unknown argument: %s\n' "$1" >&2; return 2 ;;
    esac
  done
}

# tmux::reference <args...>: reference.py, which draws this module's rows and is the tmux-env module's lists and previews.
# Colors follow fzx's config layering; the Python helper only receives resolved values.
tmux::reference() {
  local role name
  local -a colors=()
  declare -gA FZX_COLORS
  for role in name value scope key changed dim title flag; do
    name="tmux_$role"
    [[ -z "${FZX_COLORS[$name]:-}" ]] || colors+=("FZX_TMUX_COLOR_${role^^}=${FZX_COLORS[$name]}")
  done
  colors+=("FZX_TMUX_COLOR_SORTED=${FZX_COLORS[sorted]:-4}")
  # a header row (lib/header.sh) over sessions, windows and panes
  if [[ "${FZX_SORT_HEADER:-0}" == 1 ]]; then
    local arrow=""
    fzx::require header
    fzx::header_arrow arrow
    colors+=(FZX_TMUX_HEADER=1 "FZX_TMUX_HEADER_ARROW=$arrow")
    [[ -n "${NO_COLOR:+x}" ]] ||
      colors+=("FZX_TMUX_HEADER_COLUMN=${FZX_COLORS[header_column]:-}" "FZX_TMUX_HEADER_SORTED=${FZX_COLORS[header_sorted]:-1}")
  fi
  command env "${colors[@]}" python3 "$(dirname "${BASH_SOURCE[0]}")/reference.py" "$@" \
    --pane "$TMUX_TARGET_PANE" "${TMUX_REFERENCE_ARGS[@]}"
}

# tmux::capture <pane>: the pane's screen as it shows now (copy mode's view when scrolled), for the
# sessions, windows and panes previews. Extraction from panes is the capture module.
tmux::capture() {
  local target=(-t "${1:-$TMUX_TARGET_PANE}") pos height
  [[ -n "${1:-$TMUX_TARGET_PANE}" ]] || target=()
  read -r height pos < <(command tmux display-message -p "${target[@]}" '#{pane_height} #{scroll_position}')
  [[ "$pos" =~ ^[0-9]+$ ]] || pos=0
  [[ "$height" =~ ^[1-9][0-9]*$ ]] || height=24
  command tmux capture-pane -p -J -S "$((-pos))" -E "$((height - 1 - pos))" "${target[@]}"
}

# tmux::sorted: "id<TAB>activity<TAB>display" rows in FZX_SORT's order (order: tmux's, recent: last active
# first, name: by the display's first word, numbers in order) -> "id<TAB>display  <age>"
tmux::sorted() {
  local now
  printf -v now '%(%s)T' -1
  awk -F'\t' -v now="$now" -v sort="${FZX_SORT:-order}" 'BEGIN { OFS = "\t" }
    function age(s) { s = now - s; return s < 60 ? s "s" : s < 3600 ? int(s / 60) "m" : s < 86400 ? int(s / 3600) "h" : int(s / 86400) "d" }
    { name = $3; sub(/ .*/, "", name)
      print (sort == "recent" ? sprintf("%012d", 1e11 - $2) : sort == "name" ? name : sprintf("%08d", NR)), $1, $3 "  " age($2) }' |
    sort -s -t $'\t' -k1,1V | cut -f2-
}

tmux::_source() {
  tmux::args "$@" || return
  local mode="${FZX_MODE:-sessions}"
  case "$mode" in
    sessions)
      local sessions id display
      sessions="$(command tmux list-sessions -F $'#{session_id}\t#{session_activity}\t#{session_name}  #{session_windows} windows  #{?session_attached,attached,detached}')" || return
      while IFS=$'\t' read -r id display; do
        [[ -n "$id" ]] || continue
        [[ -z "$TMUX_SESSION_PREFIX" || "${display#*$'\t'}" == "$TMUX_SESSION_PREFIX"* ]] && printf '%s\t%s\n' "$id" "$display"
      done <<< "$sessions" | tmux::sorted
      return 0
      ;;
    windows)
      command tmux list-windows -a -F $'#{session_id}:#{window_id}\t#{window_activity}\t#{session_name}:#{window_index} #{window_name}  #{window_panes} panes  #{window_flags}' |
        tmux::sorted
      ;;
    panes)
      command tmux list-panes -a -F $'#{pane_id}\t#{window_activity}\t#{session_name}:#{window_index}.#{pane_index} #{window_name}  #{pane_current_command}  #{pane_current_path}#{?pane_modal_flag,  modal,#{?pane_floating_flag,  floating,}}  #{pane_title}' |
        tmux::sorted
      ;;
    buffers)
      command tmux list-buffers -F $'#{buffer_name}\t#{buffer_name}  #{buffer_size} bytes  #{buffer_sample}'
      ;;
    *) printf 'tmux: unknown mode: %s\n' "$mode" >&2; return 2 ;;
  esac
}

tmux::source() {
  tmux::args "$@" || return
  local mode="${FZX_MODE:-sessions}" none="" head="${FZX_SORT_HEADER:-0}"
  case "$mode" in
    sessions) none="no tmux sessions${TMUX_SESSION_PREFIX:+ named $TMUX_SESSION_PREFIX...}" ;;
    windows) none="no tmux windows" ;;
    panes) none="no tmux panes" ;;
    buffers) none="no paste buffers: tmux keeps one for each copy" head=0 ;;
  esac
  # the note after the stream's own fields (its rows are made over again)
  fzx::noted -h "$head" 1 "$none" tmux::_stream "$mode" "$@"
}

# tmux::_stream <mode> [module args...]: the mode's rows, decorated; fails as tmux does
tmux::_stream() {
  local mode="$1"
  shift
  tmux::_source "$@" | tmux::reference stream "$mode" --sorted "${FZX_SORT:-}"
  local result=("${PIPESTATUS[@]}")
  ((result[0] == 0)) || return "${result[0]}"
  return "${result[1]}"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" tmux
  tmux::source "$@"
}

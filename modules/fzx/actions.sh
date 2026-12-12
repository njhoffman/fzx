#!/usr/bin/env bash
# fzx actions: delete history entries; the enter transform (open an entry again)

# fzx::_fm_entry_ok <entry>: a name of an entry that is there
fzx::_fm_entry_ok() {
  [[ -n "$1" && "$1" != */* && "$1" != .* && -f "$FZX_SNAPSHOT_DIR/$1/module" ]]
}

# fzx::action delete <entry...>
fzx::action() {
  local action="${1:-}" e
  shift
  fzx::require snapshot
  case "$action" in
    delete)
      for e; do
        fzx::_fm_entry_ok "$e" && rm -rf -- "${FZX_SNAPSHOT_DIR:?}/$e"
      done
      ;;
    *)
      printf 'fzx: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

# fzx::transform open <entry>: the entry's screen as a screen of this list (back returns here), in its directory,
# with its state; its first load puts the cursor and the selection back (lib/snapshot.sh)
fzx::transform() {
  local name="${1:-}" e="${2:-}" target cwd="" args=() out child note
  [[ "$name" == open ]] || { printf 'fzx: unknown transform: %s\n' "$name" >&2; return 2; }
  fzx::require snapshot session nav callback
  if [[ "${FZX_MODE:-}" == times || "${FZX_MODE:-}" == stats ]]; then
    if [[ -z "$e" || "$e" == */* ]] || ! fzx::module_find "$e" > /dev/null 2>&1; then
      printf 'bell'
      return 0
    fi
    fzx::nav goto "$e"
    return
  fi
  fzx::_fm_entry_ok "$e" || { printf 'bell'; return 0; }
  fzx::snap_target "$e" target || { printf 'bell'; return 0; }
  fzx::_kv_get "$FZX_SNAPSHOT_DIR/$e/cwd" cwd || :
  if [[ -n "$cwd" ]] && ! cd -- "$cwd" 2> /dev/null; then
    fzx::footer_note "its directory is gone: ${cwd/#$HOME/\~}" "${FZX_COLORS[notify_fail]:-}" note
    printf '%s' "$note"
    return 0
  fi
  [[ -s "$FZX_SNAPSHOT_DIR/$e/args" ]] && mapfile -d '' -t args < "$FZX_SNAPSHOT_DIR/$e/args"
  out="$(fzx::nav goto "$target" "${args[@]}")" || return
  child="${out##*--resume }"
  child="${child%% *}"
  [[ -d "$FZX_SESSIONS_DIR/$child/state" ]] && (fzx::session_attach "$child" && fzx::snap_apply "$e")
  fzx::log info "history: open $e ($target) as $child"
  printf '%s' "$out"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" fzx
  fzx::action "$@"
}

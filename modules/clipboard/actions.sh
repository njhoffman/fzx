#!/usr/bin/env bash
# clipboard actions on the selected ids (clipd's entry numbers, a paste's file name in the pastes mode, or clipboard, primary,
# tmux in the now mode):
#   pick, copy: the text copied again, where clipd's history route says; several joined, a line break between them
#   paste:      into the pane fzx was opened from (kept in the paste history), else printed
#   oneline:    copied as one line        edit: edited in $EDITOR, then copied
#   open:       the web addresses in it   save: kept as a snippet
#   remove, clear: forgotten by clipd, or from the pastes (the clipboard itself keeps what it holds)

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# clipboard::texts <ids...>: the texts, a line break between them
clipboard::texts() {
  local id first=1
  for id; do
    ((first)) || printf '\n'
    first=0
    clipboard::text "$id" || return
  done
}

# clipboard::_read <var> <ids...>: clipboard::texts into the variable, its last line breaks kept; fails when one of the
# ids is gone, before anything is done with the rest
clipboard::_read() {
  local _r_text
  _r_text="$(clipboard::texts "${@:2}" && printf x)" || return 1
  printf -v "$1" '%s' "${_r_text%x}"
}

# clipboard::_detached <clipd args...>: clipd in a session of its own: the tool it leaves serving the clipboard would end
# with the popup (fzx::_clip_owner, lib/builtin.sh)
clipboard::_detached() {
  command -v clipd > /dev/null || { clipboard::clipd; return; }
  if command -v setsid > /dev/null; then setsid -w clipd "$@"; else command clipd "$@"; fi
}

# clipboard::set: stdin copied, as an entry from the history; the pastes work without clipd
clipboard::set() {
  if [[ "${FZX_MODE:-history}" == pastes ]] && ! command -v clipd > /dev/null; then
    fzx::require builtin
    fzx::clip
  else
    clipboard::_detached yank --source history
  fi
}

# clipboard::copy <ids...>
clipboard::copy() {
  local text
  # one entry goes back as itself (clipd counts it); more, or a selection's text, are a new copy
  if (($# == 1)) && [[ "$1" =~ ^[0-9]+$ ]]; then clipboard::_detached history --copy "$1"; return; fi
  clipboard::_read text "$@" && printf '%s' "$text" | clipboard::set
}

# clipboard::action <name> [ids...]
clipboard::action() {
  local action="${1:-}" text name id n=0 urls=()
  shift
  # rows without an id (a note) are none
  local ids=()
  for id; do [[ -n "$id" ]] && ids+=("$id"); done
  set -- "${ids[@]}"
  (($#)) || [[ "$action" == clear ]] || return 0
  case "$action" in
    pick | copy) clipboard::copy "$@" ;;
    paste)
      clipboard::_read text "$@" || return
      if [[ -n "${FZX_ORIGIN_PANE:-}" && -n "${TMUX:-}" ]]; then
        # a bracketed paste the server makes once the popup is gone
        printf '%s' "$text" | command tmux load-buffer -b fzx-clipboard - &&
          command tmux run-shell -b -d 0.3 "tmux paste-buffer -p -d -b fzx-clipboard -t $FZX_ORIGIN_PANE" || return
        fzx::require snippets
        fzx::paste_record clipboard "$text"
      else
        printf '%s' "$text"
      fi
      ;;
    oneline)
      clipboard::_read text "$@" || return
      text="$(tr -s '[:space:]' ' ' <<< "$text")"
      text="${text# }" text="${text% }"
      printf '%s' "$text" | clipboard::set
      ;;
    edit)
      fzx::require builtin
      clipboard::_read text "$@" || return
      fzx::edit_text text < <(printf '%s' "$text") || return 0
      printf '%s' "$text" | clipboard::set
      ;;
    open)
      clipboard::_read text "$@" || return
      mapfile -t urls < <(printf '%s' "$text" | command jq -Rrs "$CLIPBOARD_JQ"'[match(link; "g").string | sub("[.,;:!?]+$"; "")]
        | (reduce .[] as $u ([]; if index($u) then . else . + [$u] end))[]' --arg home "$HOME")
      ((${#urls[@]})) || { printf 'clipboard: no web address in it\n' >&2; return 1; }
      fzx::require builtin
      fzx::open_url "${urls[@]}"
      ;;
    save)
      fzx::require ask snippets builtin
      local value
      clipboard::_read value "$@" || return
      fzx::ask "$FZX_STATE_DIR/snippets/.names" "keep it as the snippet named:" name || return 0
      fzx::snippet_id "$name" id
      fzx::snippets_dir text
      [[ ! -e "$text/saved/$id" ]] || fzx::confirm "replace the snippet:" "$name" || return 0
      fzx::snippet_save "$name" "$value"
      ;;
    remove)
      for id; do
        if [[ "$id" == [0-9]*.* ]]; then
          # one that is gone is forgotten already
          clipboard::paste_file "$id" text && { rm -f -- "$text" || n=1; }
          continue
        fi
        [[ "$id" =~ ^[0-9]+$ ]] || { printf 'clipboard: only the history can be forgotten\n' >&2; return 1; }
        clipboard::clipd history --delete "$id" || n=1
      done
      return "$n"
      ;;
    clear)
      if [[ "${FZX_MODE:-history}" == pastes ]]; then
        fzx::require snippets
        fzx::snippets_dir text
        rm -rf -- "${text:?}/history"
        return
      fi
      [[ "${FZX_MODE:-history}" == history ]] || { printf 'clipboard: only the history can be forgotten\n' >&2; return 1; }
      clipboard::clipd history --clear
      ;;
    *)
      printf 'clipboard: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" clipboard
  clipboard::action "$@"
}

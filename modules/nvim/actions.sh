#!/usr/bin/env bash
# nvim actions, on ids as the source writes them (PID:BUFNR a buffer, PID an nvim, oldfiles: a path). The socket and
# the pane are looked up again each time: the list may be older than the nvim.
# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# nvim::_find <id>: the caller's pid, buf ("" for an nvim), socket, stopped, pane and where
nvim::_find() {
  local line
  pid="${1%%:*}" buf="" socket="" stopped="" pane="" where=""
  [[ "$1" =~ ^[0-9]+(:[0-9]+)?$ ]] || { printf 'nvim: not a buffer or an nvim: %s\n' "$1" >&2; return 2; }
  [[ "$1" == *:* ]] && buf="${1#*:}"
  line="$(nvim::_list | awk -F'\t' -v p="$pid" '$1 == p')"
  [[ -n "$line" ]] || { printf 'nvim: %s is not running any more (reload)\n' "$pid" >&2; return 1; }
  socket="$(cut -f2 <<< "$line")"
  stopped="$(cut -f3 <<< "$line")"
  read -r pane _ where <<< "$(cut -f5 <<< "$line")"
}

# nvim::_expr <expression>: what the nvim at the caller's socket makes of it, its error message on stderr
nvim::_expr() {
  local out rc=0
  [[ "$stopped" != 1 ]] || { printf 'nvim: %s is suspended\n' "$pid" >&2; return 1; }
  out="$(timeout "${FZX_NVIM_TIMEOUT:-2}" nvim --server "$socket" --remote-expr "$1" 2>&1 < /dev/null)" || rc=$?
  if ((rc)); then
    ((rc == 124)) && out="no answer (a prompt on its screen?)"
    # the reason, without nvim's own framing
    printf 'nvim: %s\n' "$(grep -oE 'E[0-9]+: .*' <<< "$out" | head -1 | grep . || printf '%s' "${out%%$'\n'*}")" >&2
    return 1
  fi
  printf '%s' "$out"
}

# nvim::_open <id>: the pane the nvim is in gets the focus, and shows the buffer: in the window that has it, else in
# the current one (the echo clears the command off its last line)
nvim::_open() {
  local pid buf socket stopped pane where session
  nvim::_find "$1" || return
  [[ -n "$pane" ]] || { printf 'nvim: %s is in no tmux pane (a popup, or another terminal)\n' "$pid" >&2; return 1; }
  if [[ -n "$buf" && "$stopped" != 1 ]]; then
    timeout "${FZX_NVIM_TIMEOUT:-2}" nvim --server "$socket" --remote-send \
      "<C-\\><C-n>:exe (win_findbuf($buf) == [] ? 'buffer $buf' : 'call win_gotoid('.win_findbuf($buf)[0].')') | echo<CR>" \
      > /dev/null 2>&1 < /dev/null || printf 'nvim: %s did not take the keys\n' "$pid" >&2
  fi
  session="$(command tmux display-message -p -t "$pane" '#{session_id}')" || return
  command tmux select-window -t "$pane" \; select-pane -t "$pane" || return
  if [[ -n "${TMUX:-}" ]]; then command tmux switch-client -t "$session"; else command tmux attach-session -t "$session"; fi
}

# nvim::_save <id>: the buffer (an nvim: every changed one) written, as :update does
nvim::_save() {
  local pid buf socket stopped pane where
  nvim::_find "$1" || return
  if [[ -n "$buf" ]]; then
    nvim::_expr "luaeval('vim.api.nvim_buf_call(_A, function() vim.cmd(\"silent update\") end)', $buf)" > /dev/null
  else
    nvim::_expr "execute('wall')" > /dev/null
  fi
}

# nvim::_close <id>: the buffer deleted, after a question when it has unsaved changes
nvim::_close() {
  local pid buf socket stopped pane where changed name bang=""
  nvim::_find "$1" || return
  [[ -n "$buf" ]] || { nvim::_quit; return; }
  changed="$(nvim::_expr "getbufvar($buf, '&modified')")" || return
  if [[ "$changed" == 1 ]]; then
    name="$(nvim::_expr "bufname($buf)")" || return
    fzx::confirm "Close it and lose its unsaved changes:" "${name:-[No Name]}" || return 0
    bang='!'
  fi
  nvim::_expr "execute('bdelete$bang $buf')" > /dev/null
}

# nvim::_quit: the caller's nvim quit, after a question: naming what is unsaved, or whether to quit a clean one at
# all (it may be someone's editor in another window)
nvim::_quit() {
  local names bang="" err
  names="$(nvim::_expr "join(map(getbufinfo({'bufmodified':1}),{_,b->b.name==''?'[No Name]':fnamemodify(b.name,':t')}),', ')")" || return
  if [[ -n "$names" ]]; then
    fzx::confirm "Quit nvim${where:+ in $where} and lose the unsaved changes:" "$names" || return 0
    bang='!'
  else
    fzx::confirm "Quit nvim${where:+ in $where} (nothing unsaved):" "pid $pid" || return 0
  fi
  # it goes without an answer; an error is one when it is still there
  err="$(nvim::_expr "execute('qall$bang')" 2>&1 > /dev/null)" || :
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    kill -0 "$pid" 2> /dev/null || return 0
    sleep 0.1
  done
  printf '%s\n' "${err:-nvim: $pid is still running}" >&2
  return 1
}

# nvim::action <open|save|close> <id...>
nvim::action() {
  local action="${1:-}" id rc=0
  shift
  (($#)) || return 0
  if [[ "${FZX_MODE:-buffers}" == oldfiles ]]; then
    [[ "$action" == open ]] || { printf 'nvim: %s does not apply to oldfiles\n' "$action" >&2; return 2; }
    fzx::require go
    fzx::go "$@"
    return
  fi
  case "$action" in
    open) nvim::_open "$1" ;;
    save) for id in "$@"; do nvim::_save "$id" || rc=$?; done ;;
    close)
      fzx::require builtin
      for id in "$@"; do nvim::_close "$id" || rc=$?; done
      ;;
    *)
      printf 'nvim: unknown action: %s\n' "$action" >&2
      return 2
      ;;
  esac || rc=$?
  # the list comes back over what went wrong at once, or the popup closes on it
  [[ "$action" == save ]] || fzx::pause "$rc"
  return "$rc"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "${FZX_ROOT:-$(dirname "${BASH_SOURCE[0]}")/../..}/lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" nvim
  nvim::action "$@"
}

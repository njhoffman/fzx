#!/usr/bin/env bash
# pass: the password-store's entries (`fzx -m pass`), by name or most recently changed. Nothing decrypts
# until an action asks: enter copies the password (pass -c, cleared after PASSWORD_STORE_CLIP_TIME), ctrl-o
# opens the entry's fields (pass:fields --entry NAME: user, url, otp... with their values hidden; enter copies
# one), alt-c the one-time code, alt-t types it into the window the focus goes back to, ctrl-e edits, alt-n
# generates an entry named by the query, alt-m renames, alt-x removes, ctrl-y copies names.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

# shellcheck disable=SC2034  # FZX_ACTION_ARGS_FOR, FZX_ENTER_DESC: read by lib/
pass::opts() {
  pass::args "${FZX_ARGS[@]}" || return
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=2
    --accept-nth=3
    --tiebreak=index
    --multi
    --preview "$(fzx::cb preview '{1}')"
  )
  [[ -n "$PASS_ENTRY" ]] && FZX_OPTS+=("--header=$PASS_ENTRY")
  FZX_ACTION_ARGS_FOR['copy']='{+3}'
  FZX_ACTION_ARGS_FOR['generate']='{q}'
  if fzx::in_session; then
    fzx::bind "${FZX_KEYS[pass.fields]}" "transform:$(fzx::cb transform fields '{1}')" "the entry's fields (decrypts it)"
  fi
}

fzx::module_main "$@"

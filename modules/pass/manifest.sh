#!/usr/bin/env bash
# pass menu entry, where pass and a password-store are

pass::manifest() {
  fzx::entry pass "Password-store entries"
}

pass::applicable() {
  command -v "${FZX_PASS_CMD:-pass}" > /dev/null && [[ -d "${FZX_PASS_DIR:-${PASSWORD_STORE_DIR:-$HOME/.password-store}}" ]]
}

# pass::summary <target>: how many entries
pass::summary() {
  local dir="${FZX_PASS_DIR:-${PASSWORD_STORE_DIR:-$HOME/.password-store}}"
  fzx::plural "$(command find -H "$dir" \( -name .git -o -name .extensions \) -prune -o -name '*.gpg' -type f -print 2> /dev/null |
    wc -l)" entry entries
}

# the summaries are cached once for every directory: they describe the store, not the directory
pass::summary_global() { :; }

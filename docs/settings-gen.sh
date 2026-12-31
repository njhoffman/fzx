#!/usr/bin/env bash
# the settings of config/defaults.sh and of every module's config.sh, with their defaults and their comments, as
# markdown: docs/settings.md (just settings; test/settings.bats fails when it is out of date)

cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit
export LC_ALL=C.UTF-8

# settings <config file>: a list of its FZX_ variables. What every module sets (its icon, colors, keys, layouts...)
# is docs/design.md's
settings() {
  awk -v module="$([[ "$1" == modules/* ]] && echo 1)" '
    function flush(   v) {
      if (name == "") return
      v = value
      # X="${X:-default}": the default
      if (v ~ "^\"?\\$\\{" name ":?-.*\\}\"?$") { sub("^\"?\\$\\{" name ":?-", "", v); sub(/\}"?$/, "", v); if (v == "") v = "\"\"" }
      gsub(/[ \t]+/, " ", v)
      printf "- `%s`%s%s\n", name, (v ~ /`/ ? "" : " = `" v "`"), (text == "" ? "" : (text == shown ? " (as above)" : ": " text))
      shown = text; name = ""
    }
    /^[ \t]*#!/ || /shellcheck/ { next }
    # a comment between the values of an array is no setting'"'"'s text
    open && /^[ \t]*#/ { next }
    /^[ \t]*#/ { flush(); if (!c) text = ""; c = 1; t = $0; sub(/^[ \t]*# ?/, "", t); text = text (text == "" ? "" : " ") t; next }
    /^[ \t]*$/ { flush(); if (open == 0) text = ""; c = 0; next }
    open { value = value " " $0; if ($0 ~ /^[ \t]*\)/) { open = 0; sub(/^[ \t]+/, "", value) } ; next }
    {
      flush(); c = 0
      if (!match($0, /^(declare -gA |export |\[\[.*\{ )?FZX_[A-Z0-9_]+(\[[^]]*\])?\+?=/)) next
      name = substr($0, 1, RLENGTH); value = substr($0, RLENGTH + 1)
      sub(/\+?=$/, "", name); sub(/^.*[ ]/, "", name)
      if (value ~ /^\(/ && value !~ /\)[ \t]*(#.*)?$/) { open = 1 }
      sub(/; \}$/, "", value)
      if (name ~ /^FZX_(KEYS|COLORS)(\[|$)/ || (module && name ~ /^FZX_(ICON|ICON_MODES|MENU_GROUP|ID_NTHS?|PREVIEW_LAYOUTS|POPUP_LAYOUTS|PERSIST|FREEZE_COLS?|SORTED_COLUMNS|LOG_ARGS|SUMMARY_TTL|SUMMARY_TIMEOUT)(\[|$)/)) {
        name = ""; open = (open ? 1 : 0); next }
      if (open) value = value " ..."
    }
    END { flush() }' "$1"
}

cat << 'EOF'
# Settings

Generated from `config/defaults.sh` and the modules' `config.sh` by `just settings`: edit those. Override any of them
in `~/.config/fzx/config.sh`, or for one module in `~/.config/fzx/modules/<module>/config.sh`; `fzx config -m MODULE`
shows what they come to. Keys (`FZX_KEYS`), colors (`FZX_COLORS`) and what every module sets (icon, layouts, persist
policy) are in [design.md](design.md#configuration).

## All modules

EOF
settings config/defaults.sh
for file in modules/*/config.sh; do
  rows="$(settings "$file")"
  [[ -n "$rows" ]] || continue
  name="${file%/config.sh}"
  printf '\n## %s\n\n%s\n' "${name##*/}" "$rows"
done

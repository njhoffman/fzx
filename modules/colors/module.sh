#!/usr/bin/env bash
# colors: the 256-color palette, the terminal's, fzx's and Claude Code's colors.
# The 256-color palette and your own colors, the terminal's 16 colors, fzx's own FZX_COLORS and Claude Code's, with
# swatches and samples; the theme selector over every color setting, fzf's and fzx's.
# `fzx -m colors[:16|:term|:fzx|:fzf|:claude]`. In 256 a typed color (#rrggbb or r,g,b, and a name) is added to yours. Enter prints numbers, names or keys; alt-h/alt-s/alt-e copy codes.
# In fzf (the selector) enter opens a value picker (colors:pick) for the setting; edits wait until alt-s saves them into
# ~/.config/fzx/theme.sh; alt-S shows them in a sample fzf in a tmux split; alt-t lists base16 presets
# (colors:presets), enter there sets fzf's keys to one.

FZX_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/core.sh
source "${FZX_ROOT:-$FZX_MODULE_DIR/../..}/lib/core.sh"
# shellcheck source=./source.sh
source "$FZX_MODULE_DIR/source.sh"

# shellcheck disable=SC2034  # FZX_ACTION_ARGS_FOR: read by lib/actions.sh
colors::opts() {
  # shellcheck disable=SC2034  # what a confirm names (lib/actions.sh)
  FZX_CONFIRM_ITEMS_FOR['revert']=-
  FZX_OPTS+=(
    --delimiter=$'\t'
    --with-nth=2
    --accept-nth=1
    --tiebreak=index
    --preview "$(fzx::cb preview '{s1}' '{3}' '{4}' '{5}' '{6}' '{7}')"
    "--preview-window=right,50%,nohidden"
  )
  FZX_ACTION_ARGS_FOR['hex']='{+3}'
  FZX_ACTION_ARGS_FOR['sgr']='{+4}'
  FZX_ACTION_ARGS_FOR['escape']='{+4}'
  FZX_ACTION_ARGS_FOR['reset']='{+1}'
  fzx::in_session || return 0
  case "${FZX_MODE:-}" in
    # the values on screen, asked while the terminal is still ours; the hex is what is copied
    term)
      colors::term_live
      FZX_ACTION_ARGS_FOR['copy']='{+3}'
      FZX_ACTION_ARGS_FOR['edit']='{1}'
      fzx::bind enter "transform:$(fzx::cb transform edit '{1}' '{3}')" \
        "change the color: choose its new value, written to the terminal's config file at once"
      ;;
    # the third field is the setting's value as it is now
    fzf)
      fzx::bind enter "transform:$(fzx::cb transform edit '{1}' '{3}')" "change the setting: choose its new value"
      fzx::bind alt-t "transform:$(fzx::cb transform presets)" "presets: a base16 color scheme for fzf's keys"
      ;;
    presets)
      if colors::presets_for_palette "${FZX_ARGS[@]}"; then
        fzx::bind enter "transform:$(fzx::cb transform preset '{1}')" "take the palette's hues and grays from this scheme (pending until saved)"
        FZX_OPTS+=("--header=the scheme fzx's palette is taken from")
        return 0
      fi
      fzx::bind enter "transform:$(fzx::cb transform preset '{1}')" \
        "set fzf's keys to this scheme (pending until alt-s saves); the theme's other fzf keys are reset"
      ;;
    # the first row shows what the typed text would add (colors::custom_add: the list is read again on each change); it stays
    # first, so when the text is no color, the cursor goes to the first match below it
    256)
      fzx::bind enter "transform:$(fzx::cb transform custom '{1}')" \
        "on the + row: save the typed color (named by the word after it, else CustomColorN); else print the number or name"
      # shellcheck disable=SC2016  # expanded by the bash fzf runs: once per query, so a moved cursor stays
      FZX_OPTS+=(--bind "change:reload:$(fzx::cb source)" --bind 'load:+transform:f="$FZX_SESSION_DIR/state/colors_query"
        q=""; [[ -f $f ]] && q="$(< "$f")"; [[ $q == "$FZF_QUERY" ]] && exit 0; printf %s "$FZF_QUERY" > "$f"
        c="^:?([#]?[0-9a-fA-F]{6}|[(]? *[0-9]{1,3} *[, ] *[0-9]{1,3} *[, ] *[0-9]{1,3} *[)]?)( .*)?$"
        if [[ -z $FZF_QUERY || $FZF_QUERY =~ $c ]]; then echo first; else echo "pos(2)"; fi')
      ;;
    claude)
      local header
      colors::claude_header header
      FZX_OPTS+=("--header=$header")
      ;;
    pick)
      fzx::bind enter "transform:$(fzx::cb transform pick '{1}')" \
        "set it to this color with the attributes on; with nothing matching, to what you typed"
      colors::_pick_header
      ;;
  esac
}

# colors::_pick_header: the picker's header: the setting and its value, how to give your own
colors::_pick_header() {
  local i id="" value="" name
  for ((i = 0; i < ${#FZX_ARGS[@]}; i++)); do
    case "${FZX_ARGS[i]}" in
      --key) id="${FZX_ARGS[i + 1]:-}" ;;
      --value) value="${FZX_ARGS[i + 1]:-}" ;;
    esac
  done
  # fzf-tab's group colors come from the fzftab module, which names them so
  case "$id" in
    cycle:new) name="a new cycle color" ;;
    map:* | cycle:*) name="group:${id#*:}" ;;
    map2:* | cycle2:*) name="group:${id#*:}, second color" ;;
    term:*) colors::term_label "${id#term:}" name ;;
    *) name="${id#*:}" ;;
  esac
  if [[ "$id" == term:* ]]; then
    FZX_OPTS+=("--header=the terminal's $name: ${value:-(not set)}  type #rrggbb or r,g,b for your own")
    return 0
  fi
  local syntax=SGR
  case "$id" in
    fzf:*) syntax="fzf's syntax" ;;
    pal:*) syntax="@NAME (another palette color)" ;;
  esac
  FZX_OPTS+=("--header=$name: ${value:-(not set)}  type #rrggbb, 0-255 or $syntax for your own")
}

fzx::module_main "$@"

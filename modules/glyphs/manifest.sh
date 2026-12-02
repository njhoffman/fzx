#!/usr/bin/env bash
# glyphs menu entries; the Unicode ones where the Unicode data is installed

glyphs::manifest() {
  fzx::entry glyphs "Nerd Font glyphs"
  fzx::entry glyphs:unicode "Unicode characters by name"
  fzx::entry glyphs:blocks "Unicode blocks"
  fzx::entry glyphs:emoji "Emoji by name"
  fzx::entry glyphs:gitmoji "Gitmoji for commit messages"
}

glyphs::applicable() {
  local dir="${FZX_GLYPHS_UNICODE_DIR:-/usr/share/unicode}"
  case "$1" in
    glyphs:unicode | glyphs:blocks) [[ -r "$dir/UnicodeData.txt" && -r "$dir/Blocks.txt" ]] ;;
    glyphs:emoji) [[ -r "$dir/emoji/emoji-test.txt" ]] ;;
    *) command -v jq > /dev/null ;;
  esac
}

# glyphs::summary <target>: how many the mode lists
glyphs::summary() {
  local mode=nerd word=glyph plural=""
  # shellcheck source=./source.sh
  source "$(dirname "${BASH_SOURCE[0]}")/source.sh" || :
  case "$1" in
    glyphs:unicode) mode=unicode word=character ;;
    glyphs:blocks) mode=blocks word=block ;;
    glyphs:emoji) mode=emoji word=emoji plural=emoji ;;
    glyphs:gitmoji) mode=gitmoji word=gitmoji plural=gitmoji ;;
  esac
  printf '%s\n' "$(fzx::plural "$(FZX_MODE="$mode" glyphs::source 2> /dev/null | wc -l)" "$word" "$plural")"
}

# the summaries are cached once for every directory: they describe the machine, not the directory
glyphs::summary_global() { :; }

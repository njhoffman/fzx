#!/usr/bin/env bash
# pv: the layout most previews share: a bold title (and a dim note after it), a blank line, then labels padded to
# the widest, dim, with their values wrapped to the preview's width (FZF_PREVIEW_COLUMNS) under the value column.
# Colors: FZX_COLORS[pv_title] (bold) and FZX_COLORS[pv_label] (FZX_COLORS[dim]); none under NO_COLOR.

# fzx::pv_width <var>: the preview's width in columns (FZF_PREVIEW_COLUMNS, else COLUMNS, else 80)
fzx::pv_width() {
  local _w="${FZF_PREVIEW_COLUMNS:-${COLUMNS:-80}}"
  [[ "$_w" =~ ^[0-9]+$ ]] || _w=80
  printf -v "$1" '%s' "$_w"
}

# fzx::pv_plain <text> <var>: the text without its SGR escapes (what it takes on screen)
fzx::pv_plain() {
  local _t="$1" _re=$'\e\\[[0-9;:]*m'
  while [[ "$_t" =~ $_re ]]; do _t="${_t/"${BASH_REMATCH[0]}"/}"; done
  printf -v "$2" '%s' "$_t"
}

# fzx::pv_title <text> [note]: the title, bold, cut to the width; the note dim after it (dropped when it does not
# fit); then a blank line
fzx::pv_title() {
  local text="$1" note="${2:-}" w b=$'\e['"${FZX_COLORS[pv_title]:-1}m" d=$'\e['"${FZX_COLORS[pv_label]:-${FZX_COLORS[dim]:-38;5;244}}m" r=$'\e[0m'
  [[ -n "${NO_COLOR:-}" ]] && b="" d="" r=""
  fzx::pv_width w
  local LC_ALL=C.UTF-8
  ((${#text} > w && w > 1)) && text="${text:0:w-1}…"
  if [[ -n "$note" ]] && ((${#text} + 2 + ${#note} <= w)); then
    printf '%s%s%s  %s%s%s\n\n' "$b" "$text" "$r" "$d" "$note" "$r"
  else
    printf '%s%s%s\n\n' "$b" "$text" "$r"
  fi
}

# fzx::pv_kv [-w N] <label> <value> [<label> <value>]...: one line per pair (an empty value: the pair is skipped),
# the labels padded to the widest of the call (-w: to N, for a preview that prints its pairs a few at a time); a value longer than the space left wraps at its spaces, the next lines
# under its start; a value of several lines keeps them, each under the value column
fzx::pv_kv() {
  local d=$'\e['"${FZX_COLORS[pv_label]:-${FZX_COLORS[dim]:-38;5;244}}m" r=$'\e[0m' w lw=0 i avail pad
  [[ -n "${NO_COLOR:-}" ]] && d="" r=""
  [[ "${1:-}" == -w ]] && lw="$2" && shift 2
  local LC_ALL=C.UTF-8
  local args=("$@")
  for ((i = 0; i + 1 < ${#args[@]}; i += 2)); do
    [[ -n "${args[i + 1]}" ]] || continue
    ((${#args[i]} > lw)) && lw="${#args[i]}"
  done
  fzx::pv_width w
  avail=$((w - lw - 1))
  printf -v pad '%*s' "$((lw + 1))" ''
  local label value line plain word wplain out cur first words
  while (($# >= 2)); do
    label="$1" value="$2"
    shift 2
    [[ -n "$value" ]] || continue
    first=1
    while IFS= read -r line; do
      ((first)) && printf '%s%-*s%s ' "$d" "$lw" "$label" "$r" || printf '%s' "$pad"
      first=0
      fzx::pv_plain "$line" plain
      if ((avail < 12 || ${#plain} <= avail)); then
        printf '%s\n' "$line"
        continue
      fi
      # word-wrapped: lengths counted without the escapes
      out="" cur=0
      read -r -a words <<< "$line"
      for word in "${words[@]}"; do
        fzx::pv_plain "$word" wplain
        if ((cur && cur + 1 + ${#wplain} > avail)); then
          printf '%s\n%s' "$out" "$pad"
          out="" cur=0
        fi
        if ((cur)); then out+=" $word" cur=$((cur + 1 + ${#wplain})); else out="$word" cur="${#wplain}"; fi
      done
      printf '%s\n' "$out"
    done <<< "$value"
  done
}

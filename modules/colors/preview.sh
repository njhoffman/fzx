#!/usr/bin/env bash
# colors preview: a swatch the preview's width, sample text in the color on the terminal's background, a
# dark and a light one, and the color's values and codes

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"

# colors::gradient: a rainbow in true color, 1 column per step: banding means the terminal (or tmux) maps it
# to the 256 palette, and your own colors are approximations
colors::gradient() {
  local cols="${FZF_PREVIEW_COLUMNS:-60}"
  awk -v w="$((cols - 12))" -v D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" -v R=$'\e[0m' 'BEGIN {
    if (w < 8) exit
    printf "%strue color%s  ", D, R
    for (i = 0; i < w; i++) {
      h = i * 6 / w; x = int(255 * (1 - (h % 2 - 1 < 0 ? 1 - h % 2 : h % 2 - 1)))
      if (h < 1) { r = 255; g = x; b = 0 } else if (h < 2) { r = x; g = 255; b = 0 } else if (h < 3) { r = 0; g = 255; b = x }
      else if (h < 4) { r = 0; g = x; b = 255 } else if (h < 5) { r = x; g = 0; b = 255 } else { r = 255; g = 0; b = x }
      printf "\033[48;2;%d;%d;%dm \033[0m", r, g, b }
    printf "\n" }'
}

# colors::theme_preview <id> <value> <sgr>: a setting: what it colors, its value, a sample in it, the keys
colors::theme_preview() {
  local id="$1" value="$2" sgr="$3" key="${1#*:}" desc="" parent="" cols="${FZF_PREVIEW_COLUMNS:-60}" line
  local D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m' text="The quick brown fox jumps over the lazy dog"
  if [[ "$id" == pal:* ]]; then
    IFS=$'\t' read -r _ desc < <(printf '%s\n' "$COLORS_PALETTE_NAMES" | awk -F'\t' -v k="$key" '$1 == k')
    if [[ "$key" == THEME ]]; then
      printf "%sfzx%s FZX_THEME\nthe scheme the palette's hues and grays are taken from: the terminal's own colors or a base16 scheme;\nthe palette's rows win over it\n" "$D" "$R"
      printf '\n%svalue%s   %s\n\n%senter chooses it%s\n' "$D" "$R" "${value:-(none: fzx colors)}" "$D" "$R"
      return 0
    fi
    printf '%sfzx%s FZX_PALETTE[%s]\n%s\n' "$D" "$R" "$key" "${desc:-a name of yours}"
  elif [[ "$id" == fzf:* ]]; then
    IFS=$'\t' read -r _ parent desc < <(awk -F'\t' -v k="$key" '$1 == k' <<< "$COLORS_FZF_KEYS")
    printf '%sfzf --color%s %s\n%s\n' "$D" "$R" "$key" "$desc"
    [[ "$parent" != - && -n "$parent" ]] && printf '%swhen unset it is drawn as %s%s\n' "$D" "$parent" "$R"
  else
    printf '%sfzx%s FZX_COLORS[%s]\n' "$D" "$R" "$key"
  fi
  printf '\n%svalue%s   %s\n%ssgr%s     %s\n\n' "$D" "$R" "${value:-(not set)}" "$D" "$R" "${sgr:-}"
  if [[ -n "$sgr" ]]; then
    if [[ "$id" == fzf:* ]] && colors::_is_bg "$key"; then
      printf -v line '%*s' "$cols" ''
      for _ in 1 2 3; do printf '\e[%sm%s\e[0m\n' "$sgr" "$line"; done
      printf '\e[%sm  %s\e[0m\n\n' "$sgr" "$text"
    else
      printf '  \e[%sm%s\e[0m\n' "$sgr" "$text"
      printf '  \e[%s;48;5;236m %s \e[0m\n' "$sgr" "$text"
      printf '  \e[%s;48;5;254m %s \e[0m\n\n' "$sgr" "$text"
    fi
  fi
  if [[ "$id" == pal:* ]]; then
    printf '%susers%s   ' "$D" "$R"
    colors::fzx_table_first | awk -F'\t' -v n="$key" -v w="$((cols - 8))" '
      { s = $4; hit = 0; while (match(s, /@[A-Za-z0-9_]+/)) { if (substr(s, RSTART + 1, RLENGTH - 1) == n) hit = 1; s = substr(s, RSTART + RLENGTH) } }
      hit { c++; if (length(l) + length($1) + 2 < w * 3) l = l (l == "" ? "" : " ") $1; else more++ }
      END { printf "%d of FZX_COLORS%s\n%s%s\n\n", c, (c ? ":" : ""), l, (more ? " and " more " more" : "") }' | fold -s -w "$cols"
  fi
  # (no key names: they can be rebound; f1 lists them)
  printf '%senter changes it; f1 lists the keys to reset, save and sample%s\n' "$D" "$R"
}

# colors::preset_preview <slug>: a preset: its 16 colors, a small fzf drawn in them, the keys it sets
colors::preset_preview() {
  local row slug name author key hex i w="${FZF_PREVIEW_COLUMNS:-60}" D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m'
  local -a c=()
  local -A v=()
  [[ "$1" == terminal ]] && { printf "The terminal's own 16 colors, as its theme sets them.\n"; return 0; }
  colors::preset_row "$1" row || return 0
  IFS=$'\t' read -r slug name author _ <<< "$row"
  IFS=$'\t' read -r -a c <<< "$(cut -f4- <<< "$row")"
  while IFS=$'\t' read -r key hex; do v[$key]="$hex"; done < <(colors::preset_items "$slug")
  # the match backgrounds, which no scheme sets: as the user's fzf options, fzx's config and the theme have them
  local id val org base hb="" hbs="" hbc=""
  while IFS=$'\x1f' read -r id val org base; do
    # (a preset resets what the theme saved for the keys it leaves out)
    [[ "$org" == theme || "$org" == pending ]] && val="$base"
    [[ -n "$val" ]] && colors::fzf_sgr "$val" 1 val
    case "$id" in fzf:hl-bg) hb="$val" ;; fzf:selected-hl-bg) hbs="$val" ;; fzf:hl-bg+) hbc="$val" ;; esac
  done < <(colors::theme_values | awk -F'\t' -v OFS=$'\x1f' '$1 ~ /^fzf:(selected-)?hl-bg\+?$/ { print $1, $2, $3, $5 }')
  hbs="${hbs:-$hb}"
  # one color as SGR: fg or bg (38/48) of a key's value
  _sgr() { local h="${v[$2]:-${2}}"; h="${h#\#}"; printf '%s;2;%d;%d;%d' "$1" "$((16#${h:0:2}))" "$((16#${h:2:2}))" "$((16#${h:4:2}))"; }
  printf '%s\n%s%s%s\n\n' "$name" "$D" "$author" "$R"
  for i in 0 8; do
    local j line=""
    for ((j = i; j < i + 8; j++)); do line+=$'\e['"$(_sgr 48 "${c[j]}")m    $R "; done
    printf ' %s\n' "$line"
    line=""
    for ((j = i; j < i + 8; j++)); do printf -v hex '%02X' "$j" && line+="$D  $hex $R"; done
    printf ' %s\n' "$line"
  done
  # the sample: lines w-2 wide on bg, each part in its key's colors
  ((w > 46)) && w=46
  local bg fill B
  bg=$'\e['"$(_sgr 48 bg)m"
  B=$'\e['"$(_sgr 38 border)m"
  _line() {
    # _line <text with escapes> <visible width>: padded to the sample's width, on bg, inside the border
    printf ' %s%s│%s%s%*s%s%s│%s\n' "$bg" "$B" "$bg" "$1" "$((w - 4 - $2))" '' "$bg" "$B" "$R"
  }
  printf -v fill '%*s' "$((w - 4))" ''
  printf '\n %s%s╭%s╮%s\n' "$bg" "$B" "${fill// /─}" "$R"
  _line $'\e['"$(_sgr 38 prompt)m> "$'\e['"$(_sgr 38 query)man"$'\e['"$(_sgr 38 info)m  3/15"$'\e['"$(_sgr 38 separator)m ───" 14
  _line $'\e['"$(_sgr 38 header)mthe header" 10
  _line $'\e['"$(_sgr 48 bg+);$(_sgr 38 pointer)m▌"$'\e['"$(_sgr 38 fg+)m b"$'\e['"$(_sgr 38 hl+)${hbc:+;$hbc}man"$'\e['"$(_sgr 48 bg+);$(_sgr 38 fg+)mana bread  $bg" 16
  _line $'\e['"$(_sgr 48 gutter);$(_sgr 38 marker)m┃"$'\e['"$(_sgr 48 selected-bg);$(_sgr 38 selected-fg)m c"$'\e['"$(_sgr 38 selected-hl)${hbs:+;$hbs}man"$'\e['"$(_sgr 48 selected-bg);$(_sgr 38 selected-fg)mtaloupe  $bg" 14
  _line $'\e['"$(_sgr 48 gutter)m $bg"$'\e['"$(_sgr 38 fg)m or"$'\e['"$(_sgr 38 hl)${hb:+;$hb}man$bg"$'\e['"$(_sgr 38 fg)mge marmalade" 18
  _line $'\e['"$(_sgr 48 gutter)m $bg"$'\e['"$(_sgr 38 fg)m p"$'\e['"$(_sgr 38 hl)${hb:+;$hb}ma$bg"$'\e['"$(_sgr 38 fg)mp"$'\e['"$(_sgr 38 hl)${hb:+;$hb}ma$bg"$'\e['"$(_sgr 38 fg)mya salsa" 14
  _line $'\e['"$(_sgr 38 spinner)m⠋ "$'\e['"$(_sgr 38 footer)mthe footer" 12
  printf ' %s%s╰%s╯%s\n\n' "$bg" "$B" "${fill// /─}" "$R"
  printf '%sit sets%s\n' "$D" "$R"
  while IFS=$'\t' read -r key _; do
    hex="${v[$key]}"
    if colors::_is_bg "$key"; then
      printf '  \e[%sm      %s %-12s %s\n' "$(_sgr 48 "$key")" "$R" "$key" "$hex"
    else
      printf '  \e[%sm Abc  %s %-12s %s\n' "$(_sgr 38 "$key")" "$R" "$key" "$hex"
    fi
  done < <(colors::preset_items "$slug")
  printf '\n%senter: set these (pending until saved); the theme'"'"'s other fzf keys are reset%s\n' "$D" "$R"
}

# colors::_rgb <hex> <sgr> <var>: the color as "R G B": from the hex, else from a 38;2 or 38;5 SGR (the 256
# palette's values; 0-15 have none, the terminal sets them); empty when there is none
colors::_rgb() {
  local _h="${1#\#}" _v="" _re2='(^|;)38;2;([0-9]+);([0-9]+);([0-9]+)($|;)' _re5='(^|;)38;5;([0-9]+)($|;)'
  if [[ "$_h" =~ ^[0-9a-fA-F]{6}$ ]]; then
    _v="$((16#${_h:0:2})) $((16#${_h:2:2})) $((16#${_h:4:2}))"
  elif [[ "$2" =~ $_re2 ]]; then
    _v="${BASH_REMATCH[2]} ${BASH_REMATCH[3]} ${BASH_REMATCH[4]}"
  elif [[ "$2" =~ $_re5 ]] && ((BASH_REMATCH[2] >= 16 && BASH_REMATCH[2] < 256)); then
    _v="$(awk -v n="${BASH_REMATCH[2]}" "$COLORS_AWK_PALETTE"'BEGIN { palette(); print pr[n], pg[n], pb[n] }')"
  fi
  printf -v "$3" '%s' "$_v"
}

# colors::_on_color <bg sgr> <black fg sgr> <white fg sgr> <text>: the sample in black, then in white, on the color
colors::_on_color() {
  printf '  \e[%s;%sm %s \e[0m\n' "$1" "$2" "$4"
  printf '  \e[%s;%sm %s \e[0m\n' "$1" "$3" "$4"
}

# colors::_icons <sgr>: a row of Nerd Font icons in the color
colors::_icons() {
  local i line=""
  for i in $'\U000F024B' $'\U000F0219' $'\uE702' $'\uF09B' $'\uF013' $'\U000F00E4' $'\uF005' $'\uF004' \
    $'\uF00C' $'\uF00D' $'\uF071' $'\uF05A' $'\uF023' $'\uF120' $'\uF017' $'\uF0F3'; do
    line+="$i "
  done
  printf '  \e[%sm%s\e[0m\n' "$1" "${line% }"
}

# colors::_opacity <R G B>: the color at 0.9 to 0.1 opacity over pure black and pure white: per row a swatch, a
# sample and the blended hex, on black, then on white
colors::_opacity() {
  local D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && D="" R=""
  # narrower than a row (53 columns): the white half on a line of its own
  awk -v rgb="$1" -v D="$D" -v R="$R" -v cols="${FZF_PREVIEW_COLUMNS:-80}" 'BEGIN {
    split(rgb, c, " ")
    narrow = cols < 55
    printf "\n%sopacity  on black%s%s\n", D, narrow ? ", then on white" : "                  on white", R
    for (a = 9; a >= 1; a--) {
      al = a / 10; line = sprintf("  %s0.%d%s  ", D, a, R)
      for (w = 0; w <= 1; w++) {
        if (w && narrow) { print line; line = "       " }
        bgv = w ? 255 : 0
        for (i = 1; i <= 3; i++) m[i] = int(c[i] * al + bgv * (1 - al) + 0.5)
        line = line sprintf("\033[48;2;%d;%d;%dm    \033[0m\033[48;2;%d;%d;%d;38;2;%d;%d;%dm Sample \033[0m %s#%02x%02x%02x%s   ",
          m[1], m[2], m[3], bgv, bgv, bgv, m[1], m[2], m[3], D, m[1], m[2], m[3], R)
      }
      print line
    } }'
}

# colors::preview <id> <hex> <sgr> [<file> <line> <config's value>: term] (fzf: <id> <value> <sgr>)
colors::preview() {
  local id="${1:-}" hex="${2:-}" sgr="${3:-}" cols="${FZF_PREVIEW_COLUMNS:-60}" bg="" line rgb name hsl
  case "${FZX_MODE:-}" in
    fzf) colors::theme_preview "$id" "$hex" "$sgr" && return ;;
    presets) colors::preset_preview "$id" && return ;;
  esac
  local fg_re='(^|;)38;(5;[0-9]+|2;[0-9]+;[0-9]+;[0-9]+)($|;)'
  local D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m' text="The quick brown fox jumps over the lazy dog"
  if [[ "${FZX_MODE:-256}" == 256 && "$id" == + && -z "$sgr" ]]; then
    printf 'Add a color of your own\n\nType it, then a name:\n\n'
    printf '  %-22s %s\n' '#5f22ff violet' "$D"'hex, the # optional'"$R" '95,34,255 violet' "$D"'or (95,34,255)'"$R" '95 34 255' "$D"'without a name: CustomColorN'"$R"
    printf '\nA name you have already is replaced.\n\n%skept in%s %s\n' "$D" "$R" "$(colors::custom_file | sed "s#^$HOME#~#")"
    return 0
  fi
  # a token whose value is not known has no sample
  [[ "${FZX_MODE:-}" == claude && -n "$id" && -z "$sgr" ]] && { colors::claude_info "$id"; return 0; }
  [[ -n "$id" && -n "$sgr" ]] || return 0
  # the background twin of a foreground color: 38;5;N -> 48;5;N, 38;2;R;G;B -> 48;2;R;G;B
  [[ "$sgr" =~ $fg_re ]] && bg="48;${BASH_REMATCH[2]}"
  # the 16: the background is the code + 10
  [[ "${FZX_MODE:-}" == 16 && "$sgr" =~ ^(3|9)[0-7]$ ]] && bg="$((sgr + 10))"
  if [[ -n "$bg" ]]; then
    printf -v line '%*s' "$cols" ''
    for _ in 1 2 3 4; do printf '\e[%sm%s\e[0m\n' "$bg" "$line"; done
  fi
  # the add row: what enter saves it as
  if [[ "${FZX_MODE:-256}" == 256 && "$id" == + ]] && colors::custom_parse "${FZF_QUERY:-}" hex name; then
    printf '%senter saves%s #%s %sas%s %s\n' "$D" "$R" "$hex" "$D" "$R" "$name"
    hex="#$hex"
  fi
  printf '\n  \e[%sm%s\e[0m\n' "$sgr" "$text"
  printf '  \e[%s;48;5;236m %s \e[0m\n' "$sgr" "$text"
  printf '  \e[%s;48;5;254m %s \e[0m\n' "$sgr" "$text"
  printf '  \e[1;%sm%s\e[0m\n' "$sgr" "$text"
  # black and white text on the color, then icons in it
  if [[ -n "$bg" ]]; then
    if [[ "${FZX_MODE:-}" == 16 ]]; then colors::_on_color "$bg" 30 97 "$text"; else colors::_on_color "$bg" "38;2;0;0;0" "38;2;255;255;255" "$text"; fi
  fi
  colors::_icons "$sgr"
  printf '\n'
  local kind="${FZX_MODE:-256}"
  # a color of yours: the palette's id is its name, the picker's its hex (and its codes come after the attributes)
  if [[ ("$kind" == 256 || "$kind" == pick) && "$sgr" == *38\;2\;* ]]; then
    name="$id"
    [[ "$kind" == pick ]] && name="$(colors::custom_list | H="${id#\#}" awk -F'\t' '$1 == ENVIRON["H"] { print $2; exit }')"
    kind=256:own
  fi
  case "$kind" in
    claude) colors::claude_info "$id" ;;
    256 | pick)
      IFS=$'\t' read -r _ name _ rgb hsl < <(awk -F'\t' -v n="$id" '$1 == n' "$COLORS_DIR/xterm-256.tsv")
      printf '%snumber%s  %s\n%sname%s    %s\n%shex%s     %s\n%srgb%s     %s\n%shsl%s     %s\n' \
        "$D" "$R" "$id" "$D" "$R" "$name" "$D" "$R" "$hex" "$D" "$R" "${rgb#rgb}" "$D" "$R" "${hsl#hsl}"
      ;;
    16)
      local a
      printf '%scode%s    %s (%s, 256-color index %s)\n%sbg%s      %s\n\n' "$D" "$R" "$id" \
        "$([[ "$id" == 9* ]] && echo bright || echo normal)" "$(( id < 90 ? id - 30 : id - 82 ))" "$D" "$R" "$bg"
      for a in "0:normal" "1:bold" "2:faint" "3:italic" "4:underline" "7:invert" "9:strike"; do
        printf '  \e[%s;%sm%-10s\e[0m %s\\e[%s;%sm%s\n' "${a%%:*}" "$sgr" "${a#*:}" "$D" "${a%%:*}" "$sgr" "$R"
      done
      printf '\n'
      ;;
    256:own)
      rgb="${sgr##*38;2;}"
      printf '%sname%s    %s\n%shex%s     %s\n%srgb%s     (%s)\n' "$D" "$R" "$name" "$D" "$R" "$hex" "$D" "$R" "${rgb//;/,}"
      awk -v rgb="$rgb" -v D="$D" -v R="$R" "$COLORS_AWK_PALETTE"'
        BEGIN { palette(); split(rgb, c, ";"); n = nearest(c[1], c[2], c[3])
          printf "%snearest%s \033[48;5;%dm    \033[0m %d (%d,%d,%d)\n", D, R, n, n, pr[n], pg[n], pb[n] }'
      colors::gradient
      ;;
    term)
      colors::term_label "${id#term:}" name
      printf '%sname%s    %s\n%shex%s     %s\n' "$D" "$R" "$name" "$D" "$R" "$hex"
      if [[ -n "${4:-}" ]]; then
        printf '%sset in%s  %s, line %s\n' "$D" "$R" "${4/#"$HOME"/\~}" "${5:-}"
        [[ -n "${6:-}" && "$6" != "$hex" ]] &&
          printf '%sthere%s   \e[48;2;%d;%d;%dm    \e[0m %s (the terminal now has another value)\n' "$D" "$R" \
            "$((16#${6:1:2}))" "$((16#${6:3:2}))" "$((16#${6:5:2}))" "$6"
      else
        printf '%sset in%s  no config file fzx reads\n' "$D" "$R"
      fi
      ;;
    fzx) printf '%skey%s     FZX_COLORS[%s]\n%svalue%s   %s\n' "$D" "$R" "$id" "$D" "$R" "$sgr" ;;
  esac
  printf '%ssgr%s     %s\n%sescape%s  \\e[%sm%s\n' "$D" "$R" "$sgr" "$D" "$R" "$sgr" "${bg:+  ${D}background$R \\e[${bg}m}"
  # the 16 have no RGB of their own (the terminal's theme sets them): no opacity table
  colors::_rgb "$hex" "$sgr" rgb
  [[ -n "$rgb" && "${FZX_MODE:-}" != 16 ]] && colors::_opacity "$rgb"
  return 0
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  # shellcheck source=../../lib/core.sh
  declare -F fzx::require > /dev/null || source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" colors
  colors::preview "$@"
}

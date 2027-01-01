#!/usr/bin/env bash
# colors source. Lines are "id<TAB>display<TAB>hex<TAB>sgr": the id is the color number, the name of a color of yours, the
# FZX_COLORS key or Claude Code's token; hex is empty for fzx colors; sgr is the foreground's SGR parameters.
# In the order of $FZX_SORT (colors::sorted). Mode from $FZX_MODE: 256 (a row to add a typed color, your own colors, FZX_COLORS_CUSTOM_FILE, then xterm-256.tsv), 16 (the
# terminal's own 8 colors and their bright twins; no hex: the terminal sets them), term (the terminal's own settings, with the
# config line of each; term.sh), fzx (every config layer), fzf (every color setting, fzf's and fzx's, to change; theme.sh),
# claude (Claude Code's theme; claude.sh), pick (the selector's value picker, `--key ID`) and presets (base16 schemes).

COLORS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./theme.sh
source "$COLORS_DIR/theme.sh"
# shellcheck source=./term.sh
source "$COLORS_DIR/term.sh"
# shellcheck source=./claude.sh
source "$COLORS_DIR/claude.sh"

# awk functions: the 256 palette's rgb (16-231 the 6x6x6 cube, 232-255 the grays) and the nearest of
# 16-255 to an rgb (0-15 are left out: terminals redefine them)
COLORS_AWK_PALETTE='
  function palette(   i, l) {
    split("0 95 135 175 215 255", l, " ")
    for (i = 16; i < 232; i++) { pr[i] = l[int((i - 16) / 36) + 1]; pg[i] = l[int((i - 16) / 6) % 6 + 1]; pb[i] = l[(i - 16) % 6 + 1] }
    for (i = 232; i < 256; i++) pr[i] = pg[i] = pb[i] = 8 + 10 * (i - 232)
  }
  function nearest(r, g, b,   i, d, best, bd) {
    bd = -1
    for (i = 16; i < 256; i++) { d = (r - pr[i]) ^ 2 + (g - pg[i]) ^ 2 + (b - pb[i]) ^ 2; if (bd < 0 || d < bd) { bd = d; best = i } }
    return best
  }'

# colors::palette: the 256, after the row that adds a color and your own (a "-" for the number)
colors::palette() {
  colors::custom_add
  colors::custom_list | colors::_custom_rows palette 0
  awk -F'\t' -v dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" '{
    rgb = $4; sub(/^rgb/, "", rgb)
    printf "%s\t\033[48;5;%sm      \033[0m \033[38;5;%sm%3s %-20s\033[0m %s " dim "%s\033[0m\t%s\t38;5;%s\n", $1, $1, $1, $1, $2, $3, rgb, $3, $1 }' \
    "$COLORS_DIR/xterm-256.tsv"
}

# colors::sixteen: 30-37 and 90-97, each as a background swatch, then normal, bold, faint and on its
# background; the id is the foreground's SGR code
colors::sixteen() {
  local names=(black red green yellow blue magenta cyan white) i c
  for i in 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    if ((i < 8)); then c=$((30 + i)); else c=$((82 + i)); fi
    printf '%s\t\e[%sm    \e[0m %2d %-15s \e[%sm%-6s\e[0m \e[1;%sm%-6s\e[0m \e[2;%sm%-6s\e[0m \e[%s;7m %-6s\e[0m\t\t%s\n' \
      "$c" "$((c + 10))" "$c" "$( ((i < 8)) && echo "${names[i]}" || echo "bright ${names[i - 8]}")" \
      "$c" normal "$c" bold "$c" faint "$c" invert "$c"
  done
}

# colors::custom_file: where your own colors are kept, "#rrggbb<TAB>name" per line (# comments)
colors::custom_file() {
  printf '%s\n' "${FZX_COLORS_CUSTOM_FILE:-$FZX_CONFIG_DIR/colors.tsv}"
}

# colors::custom_list: your own colors, "rrggbb<TAB>name" (lowercase, no #), in the file's order
colors::custom_list() {
  local file
  file="$(colors::custom_file)"
  [[ -r "$file" ]] || return 0
  awk -F'\t' '/^[ \t]*(#[^0-9a-fA-F]|$)/ { next }
    { h = tolower($1); sub(/^#/, "", h) }
    h ~ /^[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]$/ && $2 != "" { print h "\t" $2 }' "$file"
}

# colors::custom_parse <text> <hex var> <name var>: a typed color: an optional ":", then #rrggbb or rrggbb, or
# r,g,b, (r,g,b) or r g b (each 0-255), then an optional name (else the next free CustomColorN). A name is the
# row's id, so it is not one the other rows have: the add row's +, a dash, or a number (the palette's). Fails on anything else
colors::custom_parse() {
  local _t="$1" _h _n _r _g _b
  local _re_hex='^#?([0-9a-fA-F]{6})([[:space:]]+(.*))?$'
  local _re_rgb='^[(]?[[:space:]]*([0-9]{1,3})[[:space:]]*[, ][[:space:]]*([0-9]{1,3})[[:space:]]*[, ][[:space:]]*([0-9]{1,3})[[:space:]]*[)]?([[:space:]]+(.*))?$'
  _t="${_t//[$'\t\n']/ }"
  _t="${_t#"${_t%%[![:space:]]*}"}"
  _t="${_t%"${_t##*[![:space:]]}"}"
  _t="${_t#:}"
  if [[ "$_t" =~ $_re_hex ]]; then
    _h="${BASH_REMATCH[1],,}" _n="${BASH_REMATCH[3]}"
  elif [[ "$_t" =~ $_re_rgb ]]; then
    _r=$((10#${BASH_REMATCH[1]})) _g=$((10#${BASH_REMATCH[2]})) _b=$((10#${BASH_REMATCH[3]})) _n="${BASH_REMATCH[5]}"
    ((_r < 256 && _g < 256 && _b < 256)) || return 1
    printf -v _h '%02x%02x%02x' "$_r" "$_g" "$_b"
  else
    return 1
  fi
  [[ "$_n" =~ ^([-+]|[0-9]+)$ ]] && return 1
  [[ -n "$_n" ]] || colors::custom_next_name _n
  printf -v "$2" '%s' "$_h"
  printf -v "$3" '%s' "$_n"
}

# colors::custom_next_name <var>: CustomColorN, one past the highest N saved
colors::custom_next_name() {
  local _cn
  _cn="$(colors::custom_list | awk -F'\t' '$2 ~ /^CustomColor[0-9]+$/ { n = substr($2, 12) + 0; if (n > m) m = n } END { print m + 1 }')"
  printf -v "$1" 'CustomColor%s' "$_cn"
}

# colors::_custom_rows <layout: palette|pick> <mark: 0|1> [attrs]: "rrggbb<TAB>name" lines as rows. palette: as the 256 rows,
# with a "-" for the number, the id the name. pick: swatch, name, hex and the nearest of the 256, the id "#rrggbb", the sgr
# with the attributes given; mark 1 adds a dim "custom"
colors::_custom_rows() {
  awk -F'\t' -v layout="$1" -v mark="$2" -v A="${3:-}" -v dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" "$COLORS_AWK_PALETTE"'
    function hexv(h,   i, v) { v = 0; for (i = 1; i <= 2; i++) v = v * 16 + index("0123456789abcdef", substr(h, i, 1)) - 1; return v }
    BEGIN { palette() }
    { r = hexv(substr($1, 1, 2)); g = hexv(substr($1, 3, 2)); b = hexv(substr($1, 5, 2)) }
    layout == "palette" {
      printf "%s\t\033[48;2;%d;%d;%dm      \033[0m \033[38;2;%d;%d;%dm%3s %-20s\033[0m %s " dim "(%d,%d,%d)\033[0m\t%s\t38;2;%d;%d;%d\n",
        $2, r, g, b, r, g, b, "-", $2, "#" $1, r, g, b, "#" $1, r, g, b
      next
    }
    { n = nearest(r, g, b)
      printf "%s\t\033[48;2;%d;%d;%dm      \033[0m \033[%s38;2;%d;%d;%dm%-24s\033[0m %s " dim "≈\033[0m \033[38;5;%dm%3d\033[0m%s\t%s\t%s38;2;%d;%d;%d\n",
        "#" $1, r, g, b, A, r, g, b, $2, "#" $1, n, n, (mark ? "  " dim "custom\033[0m" : ""), "#" $1, A, r, g, b }'
}

# colors::custom_add: the row that adds a color, id "+", always first: what enter saves the query as when it is a color
# (colors::custom_parse), else what to type. It ends in the query, so fzf's filter keeps it, and first
colors::custom_add() {
  local hex name rgb D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m' verb=add q="${FZF_QUERY:-}"
  q="${q//[$'\t\n\e']/ }"
  if [[ -n "$q" ]] && colors::custom_parse "$q" hex name; then
    [[ $'\n'"$(colors::custom_list | cut -f2)"$'\n' == *$'\n'"$name"$'\n'* ]] && verb=replace
    rgb="$((16#${hex:0:2}));$((16#${hex:2:2}));$((16#${hex:4:2}))"
    printf '+\t\e[48;2;%sm      \e[0m   + %-20s #%s %s%s%s  %s%s\t#%s\t38;2;%s\n' "$rgb" "$name" "$hex" "$D" "$verb" "$R$D" "$q" "$R" "$hex" "$rgb"
  else
    printf '+\t         + %-20s %s#rrggbb, r,g,b or r g b, then a name  %s%s\t\t\n' "add a color" "$D" "$q" "$R"
  fi
}

# colors::fzx_table: FZX_COLORS of every layer: fzx's (defaults and the user's), then each module's own keys,
# "key<TAB>value<TAB>owner<TAB>the palette colors it is made of" (none: empty). Building it sources every module's config (seconds under load), so it is kept in the
# cache dir, keyed by the layers it reads (path, mtime, size: a layer added, removed or edited builds it again);
# one cache for each FZX_THEME_SKIP
colors::fzx_table() {
  local key line tmp cache="$FZX_CACHE_DIR/colors/fzx_table.${FZX_THEME_SKIP:-0}"
  local files=("$FZX_ROOT/config/defaults.sh" "$FZX_ROOT"/modules/*/config.sh "$FZX_CONFIG_DIR/config.sh"
    "$FZX_CONFIG_DIR"/modules/*/config.sh)
  [[ "${FZX_THEME_SKIP:-0}" == 1 ]] || files+=("$FZX_CONFIG_DIR/theme.sh")
  key="$(stat -L -c '%n %y %s' -- "${files[@]}" 2> /dev/null | cksum)"
  if [[ -f "$cache" ]] && IFS= read -r line < "$cache" && [[ "$line" == "$key" ]]; then
    tail -n +2 -- "$cache"
    return 0
  fi
  if mkdir -p -- "${cache%/*}" 2> /dev/null && fzx::mktemp tmp; then
    { printf '%s\n' "$key"; colors::_fzx_table_build; } > "$tmp" && mv -f -- "$tmp" "$cache"
    rm -f -- "$tmp"
    [[ -f "$cache" ]] && tail -n +2 -- "$cache" && return 0
  fi
  colors::_fzx_table_build
}

# colors::_fzx_table_build: colors::fzx_table, read from the layers
colors::_fzx_table_build() {
  local dir mod
  (
    # this process may have read a theme.sh the table leaves out
    colors::palette_own
    unset FZX_COLORS
    declare -gA FZX_COLORS FZX_COLOR_REFS=()
    _FZX_KEEP_REFS=1
    fzx::config_load "" ""
    for k in "${!FZX_COLORS[@]}"; do printf '%s\t%s\tfzx\t%s\n' "$k" "${FZX_COLORS[$k]}" "${FZX_COLOR_REFS[$k]:-}"; done | LC_ALL=C sort
  )
  for dir in "$FZX_ROOT"/modules/*/; do
    dir="${dir%/}" mod="${dir##*/}"
    [[ -f "$dir/config.sh" ]] || continue
    (
      colors::palette_own
      unset FZX_COLORS
      declare -gA FZX_COLORS FZX_COLOR_REFS=()
      _FZX_KEEP_REFS=1
      fzx::config_load "$dir" "$mod" > /dev/null 2>&1
      for k in "${!FZX_COLORS[@]}"; do printf '%s\t%s\t%s\t%s\n' "$k" "${FZX_COLORS[$k]}" "$mod" "${FZX_COLOR_REFS[$k]:-}"; done | LC_ALL=C sort
    )
  done | awk -F'\t' 'NR == FNR { global[$1] = $2; next } !(($1 in global) && global[$1] == $2)' <(
    colors::palette_own
    unset FZX_COLORS
    declare -gA FZX_COLORS
    fzx::config_load "" ""
    for k in "${!FZX_COLORS[@]}"; do printf '%s\t%s\n' "$k" "${FZX_COLORS[$k]}"; done
  ) -
}

colors::fzx() {
  colors::fzx_table | awk -F'\t' -v dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" '!seen[$1 SUBSEP $3]++ {
    printf "%s\t\033[%sm%-22s\033[0m " dim "%-10s\033[0m %-16s %s\t\t%s\n", $1, $2, $1, $3, $4, $2, $2 }'
}

# colors::theme_sgr <id> <value> <var>: what a setting's swatch is drawn in: fzx values are SGR already,
# fzf's are converted (backgrounds as backgrounds)
colors::theme_sgr() {
  local _k="${1#*:}"
  if [[ "$1" == fzx:* ]]; then
    printf -v "$3" '%s' "$2"
  else
    colors::fzf_sgr "$2" "$(colors::_is_bg "$_k" && echo 1 || echo 0)" "$3"
  fi
}

# colors::theme: one row per setting, "id<TAB>display<TAB>value<TAB>sgr": a mark for an unsaved change, the swatch,
# the key, its value (an fzf key nothing sets: the key it falls back to, drawn in that one's color) and
# where the value comes from
colors::theme() {
  local id val org sgr key parent shown swatch mark D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m' M=""
  local -A eff=() parents=()
  [[ -z "${NO_COLOR:+x}" ]] && M=$'\e['"${FZX_COLORS[title_loop]:-1;38;5;214}m"
  while IFS=$'\t' read -r key parent _; do parents[$key]="$parent"; done <<< "$COLORS_FZF_KEYS"
  # read splits on a separator that is not whitespace, or the empty values would run together
  while IFS=$'\x1f' read -r id val org _ _ sgr; do
    key="${id#*:}" shown="$val"
    [[ "$id" == pal:THEME ]] && key="palette scheme" shown="${val:-(none: fzx colors)}"
    # an unset fzf key shows the one it falls back to, the nearest that is set
    if [[ "$id" == fzf:* && -z "$val" ]]; then
      parent="${parents[$key]:--}" shown="(fzf's default)"
      while [[ "$parent" != - ]]; do
        if [[ -n "${eff[$parent]:-}" ]]; then val="${eff[$parent]}" shown="(as $parent)"; break; fi
        parent="${parents[$parent]:--}"
      done
    fi
    [[ "$id" == fzf:* && -n "$val" ]] && eff[$key]="$val"
    [[ "$id" != pal:* && -n "$val" ]] && colors::theme_sgr "$id" "$val" sgr
    if [[ -z "$sgr" ]]; then
      swatch="      "
    elif [[ "$id" == fzf:* ]] && colors::_is_bg "$key"; then
      swatch=$'\e['"${sgr}m      $R"
    else
      swatch=$'\e['"${sgr}m Abc  $R"
    fi
    mark=" "
    [[ "$org" == pending || "$org" == reset ]] && mark="${M}●$R"
    # the value as set (empty for an fzf key nothing sets), not the one it falls back to
    [[ "$shown" == "(as "* || "$shown" == "(fzf's default)" ]] && val=""
    printf '%s\t%s %s %-22s %-24s %s%s%s\t%s\t%s\n' "$id" "$mark" "$swatch" "$key" "$shown" "$D" "$org" "$R" "$val" "$sgr"
  done < <(colors::theme_values | tr '\t' '\037')
}

# colors::pick [--key ID]: the value picker: a reset row ("-"), then the 256 palette in the attributes the
# toggles have on. The id is the color number; nothing matching the query means the query is the value
colors::pick() {
  local attrs="" a name
  for a in "${COLORS_ATTRS[@]}"; do
    name="${a%%:*}"
    [[ " ${FZX_TOGGLES:-} " == *" $name "* ]] && attrs+="${a#*:};"
  done
  # a terminal's color has no layers below it to go back to
  [[ " $* " == *" --key term:"* ]] ||
    printf -- '-\t\e[%sm%-6s\e[0m reset: back to the value the config layers or fzf give\t\t\n' "${FZX_COLORS[dim]:-38;5;244}" reset
  # your own colors, the id their hex
  colors::custom_list | colors::_custom_rows pick 1 "$attrs"
  awk -F'\t' -v A="$attrs" '{
    printf "%s\t\033[48;5;%sm      \033[0m \033[%s38;5;%sm%3s %-20s\033[0m %s\t%s\t%s38;5;%s\n", $1, $1, A, $1, $1, $2, $3, $3, A, $1 }' \
    "$COLORS_DIR/xterm-256.tsv"
}

# colors::presets_for_palette: the picker's setting is the palette's scheme (--key pal:THEME)
colors::presets_for_palette() { [[ " $* " == *" --key pal:THEME "* ]]; }

# colors::presets: the base16 presets, "slug<TAB>display<TAB><TAB>": the name, its 16 colors, the author
# (without the links and addresses)
colors::presets() {
  colors::presets_for_palette "$@" &&
    printf 'terminal\t%-28s %s\t\t\n' "Terminal" $'\e['"${FZX_COLORS[dim]:-38;5;244}m"$'the terminal\x27s own 16 colors\e[0m'
  awk -F'\t' -v D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" -v R=$'\e[0m' '
    /^#/ || NF < 19 { next }
    {
      a = $3; gsub(/&lt;/, "<", a); gsub(/&gt;/, ">", a); gsub(/ *[(<][^)>]*[)>]/, "", a); gsub(/ *https?:[^ ]*/, "", a)
      s = ""
      for (i = 4; i <= 19; i++) s = s sprintf("\033[48;2;%d;%d;%dm  ", hex(substr($i, 1, 2)), hex(substr($i, 3, 2)), hex(substr($i, 5, 2)))
      printf "%s\t%-28s %s%s %s%s%s\t\t\n", $1, substr($2, 1, 28), s, R, D, a, R
    }
    function hex(h,   i, v) { v = 0; for (i = 1; i <= 2; i++) v = v * 16 + index("0123456789abcdef", substr(h, i, 1)) - 1; return v }' \
    "$(colors::presets_file)"
}

# colors::sort_column <mode> <sort>: the heading of the column the list is sorted by ("" for a mode's own order)
colors::sort_column() {
  case "$2" in
    number) printf NUM ;;
    hue) case "$1" in 256 | pick) printf HEX ;; 16) ;; *) printf VALUE ;; esac ;;
    order) ;;
    *) printf '%s' "${2^^}" ;;
  esac
}

# colors::sorted <mode> <sort>: rows in the order of $FZX_SORT. A mode's rows come in their first order (number, order,
# fzx's by layer, presets by name) and pass as they are. The header row and the rows "+" (add a color) and "-" (reset)
# stay first. The keys are read off the row:
#   name  a color's name, letters' case aside; a terminal color's dim and bright twins beside it
#   hue   by the row's SGR: red to magenta in steps of 15 degrees, each dark to light, then the grays, then no color
#   from  fzx: fzx's own, then by module; fzf: unsaved changes, the theme's, fzf's, fzx's, the modules', the defaults;
#         claude: what a custom theme overrides first; term: by file and line
#   author  presets: by author
colors::sorted() {
  case "$1:$2" in
    *:number | *:order | *: | fzx:from | presets:name) cat; return ;;
  esac
  LC_ALL=C awk -F'\t' -v mode="$1" -v by="$2" -v hon="${FZX_SORT_HEADER:-0}" "$COLORS_AWK_PALETTE"'
    # the foreground or background color an SGR list sets, as R, G, B; false for none (or the terminal default)
    function rgb(sgr,   a, n, i, found) {
      n = split(sgr, a, /[;:]/); found = 0
      for (i = 1; i <= n; i++) {
        if ((a[i] == 38 || a[i] == 48) && a[i + 1] == 5) { index256(a[i + 2] + 0); found = 1; i += 2 }
        else if ((a[i] == 38 || a[i] == 48) && a[i + 1] == 2) { R = a[i + 2]; G = a[i + 3]; B = a[i + 4]; found = 1; i += 4 }
        else if ((a[i] >= 30 && a[i] <= 37) || (a[i] >= 40 && a[i] <= 47)) { index256(a[i] % 10); found = 1 }
        else if ((a[i] >= 90 && a[i] <= 97) || (a[i] >= 100 && a[i] <= 107)) { index256(a[i] % 10 + 8); found = 1 }
      }
      return found
    }
    # 0-15 as xterm has them: the terminal sets its own
    function index256(i) {
      if (i > 15) { R = pr[i]; G = pg[i]; B = pb[i]; return }
      if (i == 7) R = G = B = 192
      else if (i == 8) R = G = B = 128
      else { R = i % 2; G = int(i / 2) % 2; B = int(i / 4) % 2; i = i > 8 ? 255 : 128; R *= i; G *= i; B *= i }
    }
    function hue(sgr,   mx, mn, h, l) {
      if (!rgb(sgr)) return "2"
      mx = R > G ? R : G; if (B > mx) mx = B
      mn = R < G ? R : G; if (B < mn) mn = B
      l = 299 * R + 587 * G + 114 * B
      # too little color in it to see one
      if (mx - mn < 16) return sprintf("1%06d", l)
      if (mx == R) h = 60 * (G - B) / (mx - mn)
      else if (mx == G) h = 120 + 60 * (B - R) / (mx - mn)
      else h = 240 + 60 * (R - G) / (mx - mn)
      return sprintf("0%02d%06d", int((h + 367.5) / 15) % 24, l)
    }
    # the display without its colors and the space before it
    function plain(s) { gsub(/\033\[[0-9;:]*m/, "", s); sub(/^ +/, "", s); return s }
    # a color of the terminal: 0-15 or "dim_red", its name with the plain one first
    function ansi(k) {
      if (k ~ /^dim_/ && k != "dim_foreground") return substr(k, 5) " 2"
      if (k !~ /^[0-9]+$/) return k
      return k < 16 ? names[k % 8 + 1] " " (k > 7) : sprintf("~%03d", k)
    }
    function name(   s) {
      if (mode == "16") return ansi($1 % 10 + ($1 >= 90 ? 8 : 0))
      s = $1; sub(/^(term|fzf|fzx|pal):/, "", s)
      if (mode == "term") return ansi(s)
      if (mode != "256" && mode != "pick") return s
      s = plain($2); sub(/ *#[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f].*/, "", s); sub(/^(-|[0-9]+) +/, "", s)
      return s
    }
    function from(   s, n, w) {
      if (mode == "term") return ($5 == "" ? "1" : "0") $5 sprintf(" %06d", $6)
      s = plain($2)
      if (mode == "claude") return s ~ /  (over |no color of )/ ? "0" : "1"
      n = split(s, w, " "); s = w[n]
      return s in rank ? rank[s] : "5" s
    }
    function author(   s) { s = plain($2); sub(/^.*        +/, "", s); return s == "" ? "~" : s }
    BEGIN {
      palette(); split("black red green yellow blue magenta cyan white", names, " ")
      rank["pending"] = 0; rank["reset"] = 1; rank["theme"] = 2; rank["fzf"] = 3; rank["fzx"] = 4; rank["default"] = 6
    }
    {
      if (hon == 1 && NR == 1) k = "0"
      else if ($1 == "+" || $1 == "-") k = "1"
      else k = "2" tolower(by == "hue" ? hue($4) : by == "name" ? name() : by == "from" ? from() : author())
      print k "\t" $0
    }' | LC_ALL=C sort -s -t $'\t' -k1,1 | cut -f2-
}

# colors::header <mode> <sorted column>: the header row over a mode's columns (term prints its own, once it has rows)
colors::header() {
  case "$1" in
    # NUM and its arrow need a cell wider than the number: it takes the swatch's last column
    256) fzx::header_print 1 "$2" "" 5 0 NUM 4 1 NAME 20 0 HEX 7 0 RGB 0 0 ;;
    pick) fzx::header_print 1 "$2" "" 5 0 NUM 4 1 NAME 20 0 HEX 0 0 ;;
    16) fzx::header_print 1 "$2" "" 2 0 NUM 4 1 NAME 0 0 ;;
    fzx) fzx::header_print 1 "$2" NAME 22 0 FROM 10 0 PALETTE 16 0 VALUE 0 0 ;;
    fzf) fzx::header_print 1 "$2" "" 8 0 NAME 22 0 VALUE 24 0 FROM 0 0 ;;
    claude) fzx::header_print 1 "$2" "" 6 0 NAME 27 0 VALUE 14 0 FROM 0 0 ;;
    presets) fzx::header_print 1 "$2" NAME 28 0 COLORS 32 0 AUTHOR 0 0 ;;
  esac
}

colors::source() {
  local mode="${FZX_MODE:-256}" sort="${FZX_SORT:-}" rows=()
  case "$mode" in
    256) rows=(colors::palette) ;;
    16) rows=(colors::sixteen) ;;
    term) rows=(colors::term) ;;
    fzx) rows=(colors::fzx) ;;
    fzf) rows=(colors::theme) ;;
    claude) rows=(colors::claude) ;;
    pick) rows=(colors::pick "$@") ;;
    presets) rows=(colors::presets "$@") ;;
    *)
      printf 'colors: unknown mode: %s\n' "$FZX_MODE" >&2
      return 2
      ;;
  esac
  fzx::require header
  { colors::header "$mode" "$(colors::sort_column "$mode" "$sort")"; "${rows[@]}"; } | colors::sorted "$mode" "$sort"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$COLORS_DIR" colors
  colors::source "$@"
}

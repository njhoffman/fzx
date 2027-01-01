#!/usr/bin/env bash
# colors claude: the colors of the theme Claude Code uses here (colors:claude): each token with its value and the theme
# it comes from. A custom theme (~/.claude/themes/SLUG.json) is a built-in one, its base, with overrides on top; the
# built-in ones' values are in claude-themes.tsv (claude-gen.py), since Claude Code does not publish them.

# colors::claude_dir: Claude Code's settings directory
colors::claude_dir() { printf '%s' "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"; }

# colors::claude_theme <theme var> <where var>: the theme in use, and what says so: FZX_COLORS_CLAUDE_THEME, the
# --settings of a running claude (in this tmux session first: a theme can be one session's), the user's settings, else dark
colors::claude_theme() {
  local _ct_t="${FZX_COLORS_CLAUDE_THEME:-}" _ct_w="fzx's config" _ct_tty _ct_args _ct_ttys="" _ct_any="" _ct_re='"theme"[[:space:]]*:[[:space:]]*"([^"]+)"' _ct_f
  if [[ -z "$_ct_t" ]]; then
    [[ -n "${TMUX:-}" ]] && _ct_ttys=" $(tmux list-panes -s ${TMUX_PANE:+-t "$TMUX_PANE"} -F '#{s|^/dev/||:pane_tty}' 2> /dev/null | tr '\n' ' ')"
    while read -r _ct_tty _ct_args; do
      [[ "$_ct_args" =~ $_ct_re ]] || continue
      if [[ "$_ct_ttys" == *" $_ct_tty "* ]]; then
        _ct_t="${BASH_REMATCH[1]}" _ct_w="the Claude in this tmux session"
        break
      fi
      _ct_any="${_ct_any:-${BASH_REMATCH[1]}}"
    done < <(ps -C claude -o tty=,args= 2> /dev/null)
    [[ -z "$_ct_t" && -n "$_ct_any" ]] && _ct_t="$_ct_any" _ct_w="a running Claude"
  fi
  if [[ -z "$_ct_t" ]]; then
    for _ct_f in "$(colors::claude_dir)/settings.json" "${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json"; do
      _ct_t="$(jq -r '.theme // empty | strings' "$_ct_f" 2> /dev/null)"
      [[ -n "$_ct_t" ]] && { fzx::tilde "$_ct_f" _ct_w; break; }
    done
  fi
  [[ -n "$_ct_t" ]] || { _ct_t=dark _ct_w="no theme set"; }
  printf -v "$1" '%s' "$_ct_t"
  printf -v "$2" '%s' "$_ct_w"
}

# colors::claude_custom: every custom theme as "slug<TAB>base<TAB>token<TAB>value" lines (token and value empty for the
# theme itself), read by one jq; a file that is no theme is left out
colors::claude_custom() {
  local dir f files=()
  dir="$(colors::claude_dir)/themes"
  for f in "$dir"/*.json; do [[ -r "$f" ]] && files+=("$f"); done
  ((${#files[@]})) || return 0
  # every file's text first, then each as JSON: one that is no JSON is passed by, and the rest are still read
  jq -Rrn 'reduce inputs as $l ({}; .[input_filename] += $l + "\n") | to_entries[]
    | (.key | sub("^.*/"; "") | rtrimstr(".json")) as $s | .value | fromjson? | objects | (.base // "dark") as $b
    | [$s, $b, "", ""], ((.overrides // {}) | objects | to_entries[] | select(.value | type == "string") | [$s, $b, .key, .value])
    | map(gsub("[\t\n]"; " ")) | join("\t")' "${files[@]}" 2> /dev/null
}

# colors::claude_sgr <value> <sgr var> <hex var>: a value in Claude Code's syntax (#rrggbb, #rgb, rgb(r,g,b),
# ansi256(n), ansi:name) as a foreground's SGR and its hex (empty for the terminal's own colors); fails on anything else
colors::claude_sgr() {
  local _v="${1// /}" _s="" _h="" _i _names=(black red green yellow blue magenta cyan white)
  if [[ "$_v" =~ ^#([0-9a-fA-F])([0-9a-fA-F])([0-9a-fA-F])$ ]]; then
    _v="#${BASH_REMATCH[1]}${BASH_REMATCH[1]}${BASH_REMATCH[2]}${BASH_REMATCH[2]}${BASH_REMATCH[3]}${BASH_REMATCH[3]}"
  elif [[ "$_v" =~ ^rgb\(([0-9]{1,3}),([0-9]{1,3}),([0-9]{1,3})\)$ ]]; then
    printf -v _v '#%02x%02x%02x' "$((10#${BASH_REMATCH[1]}))" "$((10#${BASH_REMATCH[2]}))" "$((10#${BASH_REMATCH[3]}))"
  fi
  if [[ "$_v" =~ ^#[0-9a-fA-F]{6}$ ]]; then
    _h="${_v,,}"
    printf -v _s '38;2;%d;%d;%d' "$((16#${_v:1:2}))" "$((16#${_v:3:2}))" "$((16#${_v:5:2}))"
  elif [[ "$_v" =~ ^ansi256\(([0-9]{1,3})\)$ ]] && ((10#${BASH_REMATCH[1]} < 256)); then
    _s="38;5;$((10#${BASH_REMATCH[1]}))"
  elif [[ "$_v" == ansi:* ]]; then
    _v="${_v#ansi:}"
    for _i in "${!_names[@]}"; do
      [[ "$_v" == "${_names[_i]}" ]] && _s=$((30 + _i))
      [[ "$_v" == "${_names[_i]}Bright" ]] && _s=$((90 + _i))
    done
  fi
  printf -v "$2" '%s' "$_s"
  printf -v "$3" '%s' "$_h"
  [[ -n "$_s" ]]
}

# colors::claude_values: the theme in use, a line per token, separated by \x1f: token, description, value ("-": not
# known, a "?" after it: maybe changed since), the theme it is from, the base, the base's value. Overrides of no token
# come last, without a description
colors::claude_values() {
  local theme _ slug=""
  colors::claude_theme theme _
  [[ "$theme" == custom:* ]] && slug="${theme#custom:}"
  colors::claude_custom | awk -F'\t' -v OFS=$'\x1f' -v slug="$slug" -v theme="$theme" '
    own { if ($1 == slug) { base = $2; if ($3 != "") { ov[$3] = $4; order[++n] = $3 } } next }
    /^#token/ { if (base == "") base = slug == "" ? theme : "dark"
      for (i = 3; i <= NF; i++) if ($i == base) c = i
      # auto follows the terminal: shown as dark
      if (!c) { c = 3; base = "dark" }
      next }
    /^#/ { next }
    { seen[$1] = 1
      if ($1 in ov) print $1, $2, ov[$1], slug, base, $c
      else print $1, $2, $c, base, base, $c }
    END { for (i = 1; i <= n; i++) if (!(order[i] in seen)) print order[i], "", ov[order[i]], slug, base, "-" }' own=1 - own=0 "$COLORS_DIR/claude-themes.tsv"
}

# colors::claude: one row per token, "token<TAB>display<TAB>hex<TAB>sgr": the swatch, the token, its value and the theme
# that gives it: the built-in one, dim, or the custom one that overrides it, with the value it replaces
colors::claude() {
  local token desc value from base old hex sgr sw shown owner oh _s
  local D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m' O=$'\e['"${FZX_COLORS[colors_override]:-38;5;214}m"
  while IFS=$'\x1f' read -r token desc value from base old; do
    shown="${value%\?}" sw="      "
    colors::claude_sgr "$shown" sgr hex && sw=$'\e['"${sgr};7m      $R"
    [[ -n "$hex" ]] && shown="$hex"
    [[ "$shown" == - ]] && shown="(not known)"
    if [[ "$from" == "$base" ]]; then
      owner="$D$from$([[ "$value" == *\? ]] && echo '  may have changed')$R"
    else
      colors::claude_sgr "${old%\?}" _s oh || oh=""
      owner="$O$from$R$D  over $base${oh:+ $oh}$R"
      [[ -n "$desc" ]] || owner="$O$from$R$D  no color of Claude Code's$R"
    fi
    printf '%s\t%s %-27s %-14s %s\t%s\t%s\n' "$token" "$sw" "$token" "$shown" "$owner" "$hex" "$sgr"
  done < <(colors::claude_values)
}

# colors::claude_header <var>: the theme in use, its base and how fzx knows
colors::claude_header() {
  local _ch_t _ch_w _ch_b="" _ch_s
  colors::claude_theme _ch_t _ch_w
  _ch_s="$_ch_t"
  if [[ "$_ch_t" == custom:* ]]; then
    _ch_s="${_ch_t#custom:}"
    _ch_b="$(colors::claude_custom | awk -F'\t' -v s="$_ch_s" '$1 == s { print $2; exit }')"
    _ch_b="${_ch_b:+ on $_ch_b}"
    [[ -n "$_ch_b" ]] || _ch_b=" (no such theme file: dark)"
  elif [[ "$_ch_t" == auto ]]; then
    _ch_b=" (light or dark as the terminal is; shown: dark)"
  fi
  printf -v "$1" '%s' "theme: $_ch_s$_ch_b  ($_ch_w)"
}

# colors::claude_info <token>: the preview's lines for a token: what it colors, where its value is from, and its value in
# every built-in theme and in the custom ones that override it
colors::claude_info() {
  local token="$1" t desc="" value="" from="" base="" old="" name sgr hex D=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" R=$'\e[0m'
  while IFS=$'\x1f' read -r t desc value from base old; do [[ "$t" == "$token" ]] && break; done < <(colors::claude_values)
  [[ "$t" == "$token" ]] || return 0
  printf '%stoken%s   %s\n' "$D" "$R" "$token"
  [[ -n "$desc" ]] && printf '%scolors%s  %s\n' "$D" "$R" "$desc"
  printf '%svalue%s   %s\n' "$D" "$R" "${value%\?}"
  if [[ "$from" == "$base" ]]; then
    printf '%sfrom%s    %s, a built-in theme\n' "$D" "$R" "$from"
    [[ "$value" == *\? ]] && printf '        %sits value in Claude Code 2.1.112: not found in the release checked since%s\n' "$D" "$R"
  else
    printf '%sfrom%s    %s, over %s'"'"'s %s\n        %s%s/themes/%s.json%s\n' "$D" "$R" "$from" "$base" "${old%\?}" "$D" \
      "$(fzx::tilde "$(colors::claude_dir)")" "$from" "$R"
  fi
  printf '\n%sin every theme%s\n' "$D" "$R"
  while IFS=$'\t' read -r name value; do
    [[ "$value" == - ]] && continue
    if colors::claude_sgr "${value%\?}" sgr hex; then t=$'\e['"${sgr};7m    $R"; else t="    "; fi
    printf '  %s %-24s %s%s\n' "$t" "$name" "${hex:-${value%\?}}" "$([[ "$name" == "$from" ]] && printf '  %sin use%s' "$D" "$R")"
  done < <(
    awk -F'\t' -v k="$token" '/^#token/ { for (i = 3; i <= NF; i++) h[i] = $i } $1 == k { for (i = 3; i <= NF; i++) print h[i] "\t" $i }' "$COLORS_DIR/claude-themes.tsv"
    colors::claude_custom | awk -F'\t' -v k="$token" '$3 == k { print $1 "\t" $4 }'
  )
  printf '\n'
}

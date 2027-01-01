#!/usr/bin/env bash
# config: source configuration layers in order; later layers override earlier ones.
#   1. <repo>/config/defaults.sh          fzx defaults
#   2. <module dir>/config.sh             the module's own defaults (its keys, colors, persist policy)
#   3. ~/.config/fzx/config.sh            the user, for every module
#   4. ~/.config/fzx/theme.sh             the colors colors:fzf saves (FZX_THEME_SKIP=1: left out)
#   5. ~/.config/fzx/modules/<m>/config.sh the user, for one module
# Module defaults come before the user's config so a global user setting is never undone by a module.

# fzx::_config_numbers <default layers...>: the settings that are whole numbers, by their names: one with a unit (7d, 1M) would
# stop the arithmetic it is used in, so it is said and gets its default back, read anew from these layers
fzx::_config_numbers() {
  local _cn _cd _cl
  for _cn in "${!FZX_@}"; do
    case "$_cn" in
      # awk's alone, which take a fraction
      FZX_MENU_HALF_LIFE_DAYS | FZX_MENU_STATS_DAYS | FZX_CLAUDE_ACTIVE_DAYS | FZX_SHELL_LOAD_MAX)
        [[ "${!_cn}" =~ ^[0-9]*\.[0-9]+$ ]] && continue
        ;;
      *_MS | *_KB | *_DAYS | *_TTL | *_MAX | *_LIMIT | FZX_STATS_PREVIEW_SAMPLE | *_JOBS | *_DEPTH | *_RUNS) ;;
      *) continue ;;
    esac
    _cd="${!_cn}"
    [[ "${_cd#-}" == *[!0-9]* ]] || continue
    # shellcheck source=/dev/null
    _cd="$(unset "$_cn"; for _cl; do [[ -f "$_cl" ]] && source "$_cl"; done > /dev/null 2>&1; printf '%s' "${!_cn-}")"
    # (a default that is no number either: the name only looks like one)
    [[ "$_cd" == "${!_cn}" || "$_cd" == *[!0-9]* ]] && continue
    # a time to keep something is in seconds, or a duration (5m), made seconds here
    [[ "$_cn" == *_TTL ]] && fzx::parse_duration "${!_cn}" "$_cn" 2> /dev/null && continue
    printf 'fzx: %s is a whole number without a unit, not "%s": its default is used%s\n' "$_cn" "${!_cn}" "${_cd:+, $_cd}" >&2
    printf -v "$_cn" '%s' "$_cd"
  done
}

# fzx::_config_env: the settings a launch exports for its callbacks, which read no config (lib/run.sh), as they were when
# the first fzx of this tree started: a module's own value would be the environment of every screen opened from it
fzx::_config_env() {
  local _ce _cs
  for _ce in FZX_STATS FZX_STATS_PREVIEW_SLOW_MS FZX_STATS_PREVIEW_SAMPLE; do
    _cs="_FZX_START_$_ce"
    if [[ -z "${!_cs+x}" ]]; then export "$_cs=${!_ce-}"
    elif [[ -n "${!_cs}" ]]; then printf -v "$_ce" '%s' "${!_cs}"
    else unset "$_ce"; fi
  done
}

# fzx::config_load [module_dir] [module]; records the loaded files in FZX_CONFIG_LOADED
fzx::config_load() {
  local module_dir="${1:-}" module="${2:-}" layer err
  local layers=("$FZX_ROOT/config/defaults.sh")
  [[ -n "$module_dir" ]] && layers+=("$module_dir/config.sh")
  local defaults=("${layers[@]}")
  layers+=("$FZX_CONFIG_DIR/config.sh")
  [[ "${FZX_THEME_SKIP:-0}" == 1 ]] || layers+=("$FZX_CONFIG_DIR/theme.sh")
  [[ -n "$module" ]] && layers+=("$FZX_CONFIG_DIR/modules/$module/config.sh")

  FZX_CONFIG_LOADED=()
  fzx::_config_env
  for layer in "${layers[@]}"; do
    [[ -f "$layer" ]] || continue
    # shellcheck source=/dev/null
    if ! source "$layer"; then
      # a last line that is merely false ([[ ... ]] && X=Y) is no failure: only a file that cannot be read or parsed is
      err=""
      if [[ ! -r "$layer" ]]; then err="it cannot be read"; else err="$(bash -n -- "$layer" 2>&1)" || err="${err:-it does not parse}"; fi
      [[ -z "$err" ]] || fzx::die 1 "config layer failed: $layer: $err"
    fi
    FZX_CONFIG_LOADED+=("$layer")
    fzx::log debug "config loaded $layer"
  done
  fzx::_config_numbers "${defaults[@]}"
  fzx::_palette_apply
  fzx::_sorted_sgr
}

# fzx::config_colors [module dir] [module]: FZX_COLORS alone as the layers give it, for the help and debug pages. The layers
# are read in a subshell: one that fails ends that, and the page keeps the colors it falls back to
fzx::config_colors() {
  local _cc
  _cc="$(fzx::config_load "$@" > /dev/null 2>&1 && printf '%s' "${FZX_COLORS[*]@K}")" || return 0
  [[ -z "$_cc" ]] || eval "FZX_COLORS=($_cc)"
}

# fzx::_palette_theme: FZX_THEME's hues and grays into _FZX_PALETTE_THEME
fzx::_palette_theme() {
  local _pt_line _pt_c _pt_n _pt_v _pt_file="$FZX_ROOT/modules/colors/presets.tsv"
  case "$FZX_THEME" in
    terminal)
      _FZX_PALETTE_THEME=([red]=1 [brown]=3 [orange]=11 [yellow]=11 [gold]=3 [green]=2 [teal]=6 [cyan]=14 [mist]=14
        [sky]=14 [blue]=4 [indigo]=12 [steel]=12 [purple]=5 [pink]=13 [white]=15 [text]=7 [dim]=8 [faint]=8
        [surface]="48;5;0" [accent]=14 [header]=6)
      return 0
      ;;
  esac
  # line by line: cutting the whole file as one string takes half a second
  while IFS= read -r _pt_line; do
    [[ "$_pt_line" == "$FZX_THEME"$'\t'* ]] || continue
    # the last sixteen fields: base00 to base0F (the author may be empty, which read would skip)
    IFS=$'\t' read -r -a _pt_c <<< "$_pt_line"
    _pt_c=("${_pt_c[@]: -16}")
    for _pt_n in red:8 brown:15 orange:9 yellow:10 gold:10 green:11 teal:12 cyan:12 mist:12 sky:12 blue:13 indigo:13 \
      steel:13 purple:14 pink:14 white:6 text:5 dim:4 faint:3 accent:12 header:13; do
      _FZX_PALETTE_THEME[${_pt_n%:*}]="#${_pt_c[${_pt_n#*:}]}"
    done
    _pt_v="${_pt_c[2]}"
    _FZX_PALETTE_THEME[surface]="48;2;$((16#${_pt_v:0:2}));$((16#${_pt_v:2:2}));$((16#${_pt_v:4:2}))"
    return 0
  done < "$_pt_file"
  fzx::log warn "FZX_THEME: not terminal or a base16 scheme: $FZX_THEME (ignored)"
}

# fzx::_palette_value <name> <var>: what a color of the palette is set to, as SGR parameters that may hold @NAME: FZX_PALETTE's,
# else FZX_THEME's, else the default; the default color (39) for a name that is in none and for a value that is no color
fzx::_palette_value() {
  local _pv="${FZX_PALETTE["$1"]:-${_FZX_PALETTE_THEME["$1"]:-${FZX_PALETTE_BASE["$1"]:-}}}"
  case "$_pv" in
    *[@\;]*) ;;
    "#"[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F])
      _pv="38;2;$((16#${_pv:1:2}));$((16#${_pv:3:2}));$((16#${_pv:5:2}))"
      ;;
    "" | *[!0-9]*)
      fzx::log warn "palette: $1: ${_pv:+not #rrggbb, 0-255, @NAME or SGR: }${_pv:-no such color}"
      _pv=39
      ;;
    *) _pv="38;5;$_pv" ;;
  esac
  printf -v "$2" '%s' "$_pv"
}

# fzx::palette_sgr <value> <var>: SGR parameters with each @NAME replaced by that color
fzx::palette_sgr() {
  local _ps_v="$1" _ps_n _ps_c _ps_r _ps_depth=0
  while [[ "$_ps_v" == *@* ]]; do
    _ps_r="${_ps_v#*@}"
    _ps_n="${_ps_r%%[!A-Za-z0-9_]*}"
    if ((++_ps_depth > 32)); then
      fzx::log warn "palette: a color leads back to itself: $1"
      _ps_v=39
      break
    fi
    fzx::_palette_value "${_ps_n:-@}" _ps_c
    _ps_v="${_ps_v%%@*}$_ps_c${_ps_r#"$_ps_n"}"
  done
  printf -v "$2" '%s' "$_ps_v"
}

# fzx::_palette_apply: the @NAMEs in FZX_COLORS replaced, once every layer is read, so that a layer may change the palette
# the ones before it use. With _FZX_KEEP_REFS=1 (modules/colors), FZX_COLOR_REFS keeps what each was. This runs for every
# preview, so not key by key: the table is made one string, each name replaced in it once, and read back
fzx::_palette_apply() {
  # LC_ALL=C: replacing in a UTF-8 string takes twice as long
  local LC_ALL=C
  local _pa_s="${FZX_COLORS[*]@K}" _pa_n _pa_v
  [[ "$_pa_s" == *@* ]] || return 0
  # shellcheck disable=SC2034  # read by modules/colors
  [[ -z "${_FZX_KEEP_REFS:-}" ]] || eval "declare -gA FZX_COLOR_REFS=($_pa_s)"
  declare -gA _FZX_PALETTE_THEME=()
  [[ -z "${FZX_THEME:-}" ]] || fzx::_palette_theme
  # a mark after every parameter, so that @ok is not found in @okay
  _pa_s="${_pa_s//;/@;}"
  _pa_s="${_pa_s//\"/@\"}"
  if ((${#FZX_PALETTE[@]} + ${#_FZX_PALETTE_THEME[@]})); then
    for _pa_n in "${!FZX_PALETTE[@]}" "${!FZX_PALETTE_BASE[@]}"; do
      [[ "$_pa_s" == *"@$_pa_n@"* ]] || continue
      fzx::palette_sgr "@$_pa_n" _pa_v
      _pa_s="${_pa_s//"@$_pa_n@"/$_pa_v}"
    done
  else
    # the roles, then the hues and grays they name
    for _pa_n in ok bad warn busy name label number; do
      _pa_s="${_pa_s//"@$_pa_n@"/"${FZX_PALETTE_BASE["$_pa_n"]}@"}"
    done
    for _pa_n in "${!FZX_PALETTE_BASE[@]}"; do _pa_s="${_pa_s//"@$_pa_n@"/"${FZX_PALETTE_BASE["$_pa_n"]}"}"; done
  fi
  # names the palette lacks
  while [[ "$_pa_s" == *@[A-Za-z0-9_]* ]]; do
    _pa_n="${_pa_s#*@[A-Za-z0-9_]}"
    _pa_v="${_pa_s%"$_pa_n"}"
    _pa_n="${_pa_v##*@}${_pa_n%%@*}"
    fzx::palette_sgr "@$_pa_n" _pa_v
    _pa_s="${_pa_s//"@$_pa_n@"/$_pa_v}"
  done
  eval "FZX_COLORS=(${_pa_s//@/})"
}

# fzx::_sgr_decor <setting> <decorations> <array var>: SGR parameters for decoration names (bold dim italic
# underline blink reverse overline underdouble undercurl underdotted underdashed) appended to the array;
# returns 0 when one of them is an underline
fzx::_sgr_decor() {
  local _d _ul=1
  local -n _sd_out="$3"
  for _d in $2; do
    case "$_d" in
      bold) _sd_out+=(1) ;;
      dim) _sd_out+=(2) ;;
      italic) _sd_out+=(3) ;;
      underline) _sd_out+=(4) _ul=0 ;;
      blink) _sd_out+=(5) ;;
      reverse) _sd_out+=(7) ;;
      overline) _sd_out+=(53) ;;
      underdouble) _sd_out+=(4:2) _ul=0 ;;
      undercurl) _sd_out+=(4:3) _ul=0 ;;
      underdotted) _sd_out+=(4:4) _ul=0 ;;
      underdashed) _sd_out+=(4:5) _ul=0 ;;
      *) fzx::log warn "$1: unknown decoration $_d (skipped)" ;;
    esac
  done
  return "$_ul"
}

# fzx::_sgr_color <setting> <color> <38|58> <array var>: a #rrggbb or 0-255 color as SGR parameters (38: the
# text, 58: the underline), or @NAME of the palette, appended to the array; "" adds nothing, anything else is skipped with a warning
fzx::_sgr_color() {
  local -n _sc_out="$4"
  [[ -n "$2" ]] || return 0
  if [[ "$2" =~ ^#([0-9a-fA-F]{2})([0-9a-fA-F]{2})([0-9a-fA-F]{2})$ ]]; then
    _sc_out+=("$3;2;$((16#${BASH_REMATCH[1]}));$((16#${BASH_REMATCH[2]}));$((16#${BASH_REMATCH[3]}))")
  elif [[ "$2" =~ ^[0-9]+$ ]] && (($2 < 256)); then
    _sc_out+=("$3;5;$2")
  elif [[ "$2" == @* ]]; then
    local _sc_v
    fzx::palette_sgr "$2" _sc_v
    [[ "$3" == 38 ]] || _sc_v="${_sc_v/#38;/$3;}"
    _sc_out+=("$_sc_v")
  else
    fzx::log warn "$1: not #rrggbb, 0-255 or @NAME: $2 (ignored)"
  fi
}

# fzx::_sgr_join <array var> <empty value> <var>: the parameters joined with ";", or the value for none
fzx::_sgr_join() {
  local -n _sj_in="$1"
  local IFS=';'
  printf -v "$3" '%s' "${_sj_in[*]:-$2}"
}

# fzx::_sorted_sgr: the sort marking's colors, unless a layer set them.
#   FZX_COLORS[sorted]         rows: FZX_SORTED_STYLE and FZX_SORTED_UNDERLINE_COLOR; 24 (underline off,
#                              which adds nothing) under FZX_SORTED_SHOW=header, whatever a layer set.
#                              Sources splice it after other parameters ("38;5;45;" hl), so nothing to add
#                              is 24 rather than empty, which would read as a reset.
#   FZX_COLORS[header_column]  a header row's other columns: FZX_HEADER_COLUMN_COLOR; empty leaves fzf's
#                              header color
#   FZX_COLORS[header_sorted]  its sorted column and arrow: FZX_SORTED_HEADER_STYLE and FZX_SORTED_HEADER_COLOR
# and the border title's: FZX_COLORS[title] (FZX_TITLE_COLOR), [title_current] (bold FZX_TITLE_CURRENT_COLOR).
fzx::_sorted_sgr() {
  local _sgr=()
  case "${FZX_SORTED_SHOW:-header}" in
    rows | header | both) ;;
    *)
      fzx::log warn "FZX_SORTED_SHOW: not header, rows or both: $FZX_SORTED_SHOW (header)"
      FZX_SORTED_SHOW=header
      ;;
  esac
  if [[ "${FZX_SORTED_SHOW:-header}" == header ]]; then
    printf -v 'FZX_COLORS[sorted]' '%s' 24
  elif [[ -z "${FZX_COLORS[sorted]:-}" ]]; then
    fzx::_sgr_decor FZX_SORTED_STYLE "${FZX_SORTED_STYLE-underdashed}" _sgr &&
      fzx::_sgr_color FZX_SORTED_UNDERLINE_COLOR "${FZX_SORTED_UNDERLINE_COLOR:-}" 58 _sgr
    fzx::_sgr_join _sgr 24 "FZX_COLORS[sorted]"
  fi
  if [[ -z "${FZX_COLORS[header_column]+set}" ]]; then
    _sgr=()
    fzx::_sgr_color FZX_HEADER_COLUMN_COLOR "${FZX_HEADER_COLUMN_COLOR-@header}" 38 _sgr
    fzx::_sgr_join _sgr "" "FZX_COLORS[header_column]"
  fi
  if [[ -z "${FZX_COLORS[title]+set}" ]]; then
    _sgr=()
    fzx::_sgr_color FZX_TITLE_COLOR "${FZX_TITLE_COLOR-7}" 38 _sgr
    fzx::_sgr_join _sgr "" "FZX_COLORS[title]"
  fi
  if [[ -z "${FZX_COLORS[title_current]+set}" ]]; then
    _sgr=()
    fzx::_sgr_color FZX_TITLE_CURRENT_COLOR "${FZX_TITLE_CURRENT_COLOR-15}" 38 _sgr
    ((${#_sgr[@]})) && _sgr=(1 "${_sgr[@]}")
    fzx::_sgr_join _sgr "" "FZX_COLORS[title_current]"
  fi
  if [[ -z "${FZX_COLORS[header_sorted]:-}" ]]; then
    _sgr=()
    fzx::_sgr_decor FZX_SORTED_HEADER_STYLE "${FZX_SORTED_HEADER_STYLE-bold underline}" _sgr || :
    fzx::_sgr_color FZX_SORTED_HEADER_COLOR "${FZX_SORTED_HEADER_COLOR-@accent}" 38 _sgr
    fzx::_sgr_join _sgr 1 "FZX_COLORS[header_sorted]"
  fi
}

# fzx::config_show [module]: the resolved configuration, for `fzx config`
fzx::config_show() {
  # (the settings are the module's: a mode has none of its own)
  local module="${1%%:*}" dir="" key var
  if (($# > 1)); then
    printf 'fzx: config: one module, not also: %s\n' "${*:2}" >&2
    return 2
  fi
  if [[ -n "$module" ]]; then
    dir="$(fzx::module_find "$module")" || fzx::die 2 "module not found: $module"
  fi
  fzx::config_load "$dir" "$module"

  printf '# layers (later wins)\n'
  printf '  %s\n' "${FZX_CONFIG_LOADED[@]}"
  printf '\n# FZX_KEYS\n'
  for key in $(printf '%s\n' "${!FZX_KEYS[@]}" | sort); do
    printf '  %-20s %s\n' "$key" "${FZX_KEYS[$key]}"
  done
  printf '\n# FZX_COLORS\n'
  for key in $(printf '%s\n' "${!FZX_COLORS[@]}" | sort); do
    printf '  %-20s \e[%sm%s\e[0m\n' "$key" "${FZX_COLORS[$key]}" "${FZX_COLORS[$key]}"
  done
  printf '\n# palette (FZX_PALETTE, FZX_THEME=%s)\n' "${FZX_THEME:-}"
  for key in $(printf '%s\n' "${!FZX_PALETTE_BASE[@]}" "${!FZX_PALETTE[@]}" | sort -u); do
    fzx::palette_sgr "@$key" var
    printf '  %-20s \e[%sm%s\e[0m\n' "$key" "$var" "$var"
  done
  printf '\n# FZX_FZF_OPTS\n'
  printf '  %s\n' "${FZX_FZF_OPTS[@]}"
  printf '\n# settings\n'
  for var in $(compgen -v FZX_ | sort); do
    case "$var" in
      FZX_KEYS | FZX_COLORS | FZX_FZF_OPTS | FZX_CONFIG_LOADED | FZX_SESSIONS_DIR) continue ;;
    esac
    [[ "$(declare -p "$var" 2> /dev/null)" == "declare -"[aA]* ]] && continue
    printf '  %-24s %s\n' "$var" "${!var}"
  done
}

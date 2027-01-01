#!/usr/bin/env bash
# logs source. Lines are "kind<TAB>target<TAB>display", kind being file, unit-user, unit-system or docker.
# Mode from $FZX_MODE: files (default), units, docker.
# $FZX_SORT (files): recent (newest first, default), size (largest first) or name; the sorted column is
# drawn in FZX_COLORS[sorted] as well, and a header row (FZX_SORT_HEADER, lib/header.sh) names the columns.

# logs::age_color <seconds> <var>: the age's color, fading from bright to dim (under a minute, an hour, a
# day, older)
logs::age_color() {
  local _s="$1" _c
  if ((_s < 60)); then _c="38;5;46"
  elif ((_s < 3600)); then _c="38;5;34"
  elif ((_s < 86400)); then _c="38;5;28"
  else _c="38;5;240"; fi
  printf -v "$2" '%s' "$_c"
}

# logs::age <seconds> [SGR]: short age, right-aligned in 4 columns, in its color (and the SGR given, for
# the sorted column)
logs::age() {
  local s="$1" clr text
  logs::age_color "$s" clr
  if ((s < 60)); then text="${s}s"
  elif ((s < 3600)); then text="$((s / 60))m"
  elif ((s < 86400)); then text="$((s / 3600))h"
  else text="$((s / 86400))d"; fi
  printf '%*s\e[%s%sm%s\e[0m' "$((4 - ${#text}))" "" "$clr" "${2:+;$2}" "$text"
}

# logs::size <bytes>: K, M or G
logs::size() {
  local b="$1"
  if ((b < 1024)); then printf '%sB' "$b"
  elif ((b < 1048576)); then printf '%sK' "$((b / 1024))"
  elif ((b < 1073741824)); then printf '%sM' "$((b / 1048576))"
  else printf '%s.%sG' "$((b / 1073741824))" "$((b % 1073741824 * 10 / 1073741824))"; fi
}

logs::source_files() {
  local name path mtime size glob icon key sort="${FZX_SORT:-recent}" hl="${FZX_COLORS[sorted]:-4}" h shown
  local dot="${FZX_LOGS_AGE_DOT-●}" dclr age where
  local -A seen=() files=()
  fzx::require icons
  fzx::icon file icon
  # the header row (lib/header.sh), the dot and the icon one column each
  local cells=(AGE 4 1 "" 0 0) sorted=AGE
  [[ -n "$dot" ]] && cells+=("" 1 0)
  [[ -n "$icon" ]] && cells+=("" 1 0)
  case "$sort" in size) sorted=SIZE ;; name) sorted=NAME ;; esac
  fzx::require header
  fzx::header_print 2 "$sorted" "${cells[@]}" NAME 28 0 SIZE 5 1 PATH 0 0
  for name in "${!FZX_LOGS_FILES[@]}"; do
    files[$name]="${FZX_LOGS_FILES[$name]}"
  done
  for glob in "${FZX_LOGS_GLOBS[@]}"; do
    for path in $glob; do
      [[ -f "$path" ]] || continue
      name="${path##*/}"
      name="${name%.log}"
      [[ -n "${files[$name]:-}" ]] && fzx::tilde "${path%/*}/$name" name
      files[$name]="$path"
    done
  done
  for name in "${!files[@]}"; do
    path="${files[$name]}"
    [[ -f "$path" && -r "$path" && -z "${seen[$path]:-}" ]] || continue
    seen[$path]=1
    read -r mtime size < <(stat -c '%Y %s' -- "$path") || continue
    case "$sort" in
      size) printf -v key '%015d' "$((999999999999999 - size))" ;;
      name) key="${name,,}" ;;
      *) printf -v key '%015d' "$((999999999999999 - mtime))" ;;
    esac
    fzx::cell_pad "$name" 28 shown
    if [[ "$sort" == name ]]; then
      name="${shown%"${shown##*[! ]}"}"
      shown=$'\e['"${hl}m$name"$'\e[0m'"${shown:${#name}}"
    fi
    h="$(logs::size "$size")"
    printf -v h '%*s%s' "$((5 - ${#h}))" "" $'\e['"${FZX_COLORS[logs_path]:-38;5;152}""$([[ "$sort" == size ]] && printf ';%s' "$hl")m$h"$'\e[0m'
    age=$((EPOCHSECONDS - mtime))
    logs::age_color "$age" dclr
    fzx::tilde "$path" where
    printf '%s\tfile\t%s\t%s  %s%s%s %s \e[%sm%s\e[0m\n' "$key" "$path" \
      "$(logs::age "$age" "$([[ "$sort" == recent ]] && printf %s "$hl")")" \
      "${dot:+$'\e['"${dclr}m$dot"$'\e[0m' }" "${icon:+$'\e['"${FZX_COLORS[label]:-38;5;110}m"$icon$'\e[0m' }" "$shown" "$h" "${FZX_COLORS[dim]:-38;5;244}" "$where"
  done | sort -s -t $'\t' -k1,1 | cut -f2-
}

logs::source_units() {
  local manager unit=""
  fzx::require icons
  fzx::icon unit unit
  for manager in user system; do
    SYSTEMD_COLORS=0 command systemctl "--$manager" list-units --type=service --state=running,failed \
      --no-legend --plain --no-pager 2> /dev/null |
      awk -v m="$manager" -v glyph="${unit:-●}" -v dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" '
        { unit = $1; active = $3; desc = ""; for (i = 5; i <= NF; i++) desc = desc (i > 5 ? " " : "") $i
          icon = active == "failed" ? "\033['"${FZX_COLORS[bad]:-38;5;203}"'m" glyph "\033[0m" : "\033['"${FZX_COLORS[ok]:-38;5;114}"'m" glyph "\033[0m"
          printf "unit-%s\t%s\t%s " dim "%-6s\033[0m %-44s " dim "%s\033[0m\n", m, unit, icon, m, unit, desc }'
  done
}

logs::source_docker() {
  command -v docker > /dev/null || { printf 'logs: docker is not installed\n' >&2; return 127; }
  fzx::require icons
  fzx::icon_vars running stopped
  # its errors (no daemon, no permission) are the list's: the footer shows the first; none listed, a note row
  local ps
  ps="$(command docker ps -a --format '{{.ID}}\t{{.Names}}\t{{.Image}}\t{{.Status}}')" || return
  [[ -n "$ps" ]] || { fzx::note_row 2 "no containers (docker ps -a lists none)"; return 0; }
  printf '%s\n' "$ps" |
    awk -F'\t' "${FZX_ICON_VARS[@]}" -v dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" '
      { icon = $4 ~ /^Up/ ? "\033['"${FZX_COLORS[ok]:-38;5;114}"'m" (icon_running == "" ? "●" : icon_running) "\033[0m" : "\033['"${FZX_COLORS[faint]:-38;5;240}"'m" (icon_stopped == "" ? "○" : icon_stopped) "\033[0m"
        printf "docker\t%s\t%s %-30s %-34s " dim "%s\033[0m\n", $1, icon, $2, $3, $4 }'
}

logs::source() {
  logs::_source "$@" | fzx::glyphs_plain 3
  return "${PIPESTATUS[0]}"
}

# the rows as they are; the source drops what misaligns a row from their display (names and descriptions are other people's text)
logs::_source() {
  case "${FZX_MODE:-files}" in
    files)
      fzx::noted -h "${FZX_SORT_HEADER:-0}" 2 "no log files can be read: FZX_LOGS_FILES and FZX_LOGS_GLOBS name them" logs::source_files
      ;;
    units) fzx::noted 2 "no service is running or failed" logs::source_units ;;
    docker) logs::source_docker ;;
    *)
      printf 'logs: unknown mode: %s\n' "$FZX_MODE" >&2
      return 2
      ;;
  esac
}

# logs::stdin_rows: piped journal lines into "ident<TAB>IDENT<TAB>line", the preview following that identifier's
# journal; a line that is none (a "-- Boot" marker) has an empty id
logs::stdin_rows() {
  LC_ALL=C.UTF-8 awk '
    {
      whole = $0; raw = $0; gsub(/\t/, "    ", raw)
      s = $0; gsub(/\033\[[0-9;:]*m/, "", s)
      id = ""
      if (match(s, /^([A-Z][a-z][a-z] [ 0-9][0-9] [0-9:]+(\.[0-9]+)?|[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9:.]+([+-][0-9:]+|Z)?) [^ ]+ [^ []+(\[[0-9]+\])?: /)) {
        h = substr(s, 1, RLENGTH); sub(/(\[[0-9]+\])?: $/, "", h); sub(/.* /, "", h); id = h
      }
      print (id == "" ? "\t" : "ident\t" id) "\t" whole "\t" raw; fflush()
    }'
}

# run directly, the log list comes from the config layers like under fzx
[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" logs
  logs::source "$@"
}

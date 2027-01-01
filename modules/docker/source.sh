#!/usr/bin/env bash
# docker source: "id<TAB>display<TAB>name" per mode, the name being what ctrl-y copies. containers (the running ones; toggle all: every state, running first,
# state colored), images (dangling ones dim), volumes (unused ones dim), networks, compose (projects).
# The id is what docker commands take: container/image/network ID, volume name, compose project name.
# $FZX_SORT: containers by state (running first, default) or name; images by created (newest first,
# default), size or name. The sorted column is drawn in FZX_COLORS[sorted] as well; with a header row
# (FZX_SORT_HEADER, lib/header.sh) containers and images name their columns first.

# docker::color <name> <default SGR>: an escape sequence from FZX_COLORS
docker::color() { printf '\e[%sm' "${FZX_COLORS[$1]:-$2}"; }

# docker::_read <var> <empty note> <docker args...>: the listing into var; a failure (the daemon down, no access)
# or an empty list prints a note row instead (fzx::note_row) and returns 1
docker::_read() {
  local -n __dr="$1"
  local _note="$2" _rc=0
  shift 2
  __dr="$(command docker "$@" 2>&1)" || _rc=$?
  if ((_rc)); then
    __dr="${__dr%%$'\n'*}"
    # a row as well as the footer's note: the note goes after a few seconds, and an empty list says nothing
    fzx::note_row 1 "docker: ${__dr:-exit $_rc} (${FZX_KEYS[reload_hard]:-ctrl-r} tries again)"
    return 1
  fi
  [[ -n "$__dr" ]] && return 0
  fzx::note_row 1 "$_note"
  return 1
}

docker::source() {
  local dim rst=$'\e[0m' run pause stop name hl="${FZX_COLORS[sorted]:-4}" sort="${FZX_SORT:-}" out
  command -v docker > /dev/null || { printf 'docker: the docker command is not installed\n' >&2; return 2; }
  dim="$(docker::color dim '38;5;244')" name="$(docker::color docker_name '1;38;5;111')"
  run="$(docker::color docker_running '38;5;114')" pause="$(docker::color docker_paused '38;5;252')"
  stop="$(docker::color docker_stopped '38;5;203')"
  case "${FZX_MODE:-containers}" in
    containers)
      local all=()
      [[ " ${FZX_TOGGLES:-} " == *" all "* ]] && all=(-a)
      fzx::require icons
      fzx::icon_vars running paused stopped created
      fzx::require header
      fzx::header_print 1 "$([[ "${sort:-state}" == name ]] && echo NAME || echo STATUS)" \
        "" 1 0 NAME 28 0 IMAGE 34 0 STATUS 24 0 PORTS 0 0
      docker::_read out "no $([[ -z "${all[*]}" ]] && printf 'running ')containers" \
        ps "${all[@]}" --format '{{.ID}}\t{{.State}}\t{{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}' || return 0
      printf '%s\n' "$out" |
        awk -F'\t' "${FZX_ICON_VARS[@]}" -v dim="$dim" -v rst="$rst" -v name="$name" -v run="$run" -v pause="$pause" -v stop="$stop" \
          -v sort="${sort:-state}" -v hl=$'\e['"${hl}m" '
          # cell(color, text, width, sorted): text padded to width; the sorted column adds hl to the text
          function cell(color, text, w, on) { return on ? color hl text rst sprintf("%" (w - length(text) > 0 ? w - length(text) : 0) "s", "") : color sprintf("%-" w "s", text) rst }
          # fit(text, w): cut to w characters with an ellipsis, so a long name keeps the columns after it
          function fit(t, w) { return length(t) > w ? substr(t, 1, w - 1) "…" : t }
          { c = ($2 == "running") ? run : ($2 == "paused" || $2 == "restarting") ? pause : stop
            i = ($2 == "running") ? icon_running : ($2 == "paused" || $2 == "restarting") ? icon_paused : ($2 == "created") ? icon_created : icon_stopped
            if (i == "") i = "●"
            # state: running ones first, docker order (newest first) within each group; name: by name
            key = sort == "name" ? tolower($3) : ($2 == "running" ? 0 : 1)
            printf "%s\t%s\t%s%s%s %s %-34s %s %s%s%s\t%s\n", key, $1, c, i, rst, cell(name, fit($3, 28), 28, sort == "name"), fit($4, 34), cell(c, $5, 24, sort == "state"), dim, $6, rst, $3 }' |
        LC_ALL=C sort -s -t $'\t' -k1,1 | cut -f2-
      ;;
    images)
      local dangling
      dangling=" $(command docker images -q --filter dangling=true | tr '\n' ' ') "
      local sorted=CREATED
      case "$sort" in size) sorted=SIZE ;; name) sorted=REPOSITORY:TAG ;; esac
      fzx::require header
      fzx::header_print 1 "$sorted" REPOSITORY:TAG 48 0 "IMAGE ID" 14 0 CREATED 16 0 SIZE 0 0
      docker::_read out "no images" images --format '{{.ID}}\t{{.Repository}}\t{{.Tag}}\t{{.CreatedSince}}\t{{.Size}}' || return 0
      printf '%s\n' "$out" |
        awk -F'\t' -v dim="$dim" -v rst="$rst" -v name="$name" -v dangling="$dangling" -v sort="${sort:-created}" -v hl=$'\e['"${hl}m" '
          function cell(color, text, w, on) { return on ? color hl text rst sprintf("%" (w - length(text) > 0 ? w - length(text) : 0) "s", "") : color sprintf("%-" w "s", text) rst }
          # docker size ("1.2GB", "350MB", "0B") in bytes
          function bytes(s,  n, u) { n = s + 0; u = s; sub(/^[0-9.]+/, "", u)
            return n * (u == "kB" ? 1e3 : u == "MB" ? 1e6 : u == "GB" ? 1e9 : u == "TB" ? 1e12 : 1) }
          { ref = ($2 == "<none>") ? "<none>" : $2 ":" $3
            # what remove and pull take: the tag, or the id of an image without one
            target = ($2 == "<none>" || $3 == "<none>") ? $1 : ref
            # created: docker order (newest first); size: largest first; name: by repository and tag
            key = sort == "size" ? sprintf("%016d", 1e15 - bytes($5)) : sort == "name" ? (ref == "<none>" ? "~" : tolower(ref)) : sprintf("%08d", NR)
            c = index(dangling, " " $1 " ") ? dim : name
            printf "%s\t%s\t%s %s%-14s%s %s %s\t%s\n", key, $1, cell(c, ref, 48, sort == "name"), dim, $1, rst,
              cell(dim, $4, 16, sort == "created"), cell(c == dim ? dim : "", $5, 0, sort == "size"), target }' |
        LC_ALL=C sort -s -t $'\t' -k1,1 | cut -f2-
      ;;
    volumes)
      local unused
      unused=" $(command docker volume ls -q --filter dangling=true | tr '\n' ' ') "
      fzx::require header
      fzx::header_print 1 NAME NAME 44 0 DRIVER 8 0 USE 7 0 MOUNTPOINT 0 0
      docker::_read out "no volumes" volume ls --format '{{.Name}}\t{{.Driver}}\t{{.Mountpoint}}' || return 0
      printf '%s\n' "$out" | LC_ALL=C sort -f -t $'\t' -k1,1 |
        awk -F'\t' -v dim="$dim" -v rst="$rst" -v name="$name" -v unused="$unused" '
          { u = index(unused, " " $1 " ") ? "unused" : "in use"
            shown = length($1) > 44 ? substr($1, 1, 12) "…" substr($1, length($1) - 30) : $1
            printf "%s\t%s%-44s%s %-8s %s%-7s %s%s\t%s\n", $1, (u == "unused" ? dim : name), shown, rst, $2, dim, u, $3, rst, $1 }'
      ;;
    networks)
      fzx::require header
      fzx::header_print 1 NAME NAME 32 0 DRIVER 10 0 SCOPE 6 0 ID 0 0
      docker::_read out "no networks" network ls --format '{{.ID}}\t{{.Name}}\t{{.Driver}}\t{{.Scope}}' || return 0
      printf '%s\n' "$out" | LC_ALL=C sort -f -t $'\t' -k2,2 |
        LC_ALL=C.UTF-8 awk -F'\t' -v dim="$dim" -v rst="$rst" -v name="$name" "$FZX_AWK_CELLS"'
          { printf "%s\t%s%s%s %-10s %s%-6s %s%s\t%s\n", $1, name, cell_pad($2, 32), rst, $3, dim, $4, $1, rst, $2 }'
      ;;
    compose)
      docker compose version > /dev/null 2>&1 || { printf 'docker: docker compose is not installed\n' >&2; return 2; }
      fzx::require header
      fzx::header_print 1 PROJECT PROJECT 28 0 STATUS 20 0 FILES 0 0
      docker::_read out "no compose projects" compose ls -a --format json || return 0
      [[ "$out" == "[]" ]] && { fzx::note_row 1 "no compose projects"; return 0; }
      printf '%s\n' "$out" | docker::compose_rows "$dim" "$rst" "$name" "$run" "$stop"
      ;;
    *)
      printf 'docker: unknown mode: %s\n' "$FZX_MODE" >&2
      return 2
      ;;
  esac
}

# docker::compose_rows <colors...>: `docker compose ls --format json` (one array) -> rows, without jq
docker::compose_rows() {
  python3 -c '
import json, sys
dim, rst, name, run, stop = sys.argv[1:6]
try:
    projects = json.load(sys.stdin) or []
except ValueError:
    projects = []
for p in sorted(projects, key=lambda p: p.get("Name", "").lower()):
    project, status, files = p.get("Name", ""), p.get("Status", ""), p.get("ConfigFiles", "")
    color = run if status.startswith("running") else stop
    print(f"{project}\t{name}{project:<28}{rst} {color}{status:<20}{rst} {dim}{files}{rst}\t{project}")
' "$@"
}

# docker::stdin_rows: piped docker output into "ID<TAB><TAB>NAME<TAB>line" (NAME where the module's rows have it,
# the third field: what copy takes), the header line without an id. By the header: `docker ps` (CONTAINER ID; the
# name its last column), `docker images` (IMAGE ID, REPOSITORY:TAG; docker 25's IMAGE and ID), `docker compose ps`
# (the container's NAME first) and `docker compose ls` (the project's NAME first)
docker::stdin_rows() {
  LC_ALL=C.UTF-8 awk '
    {
      whole = $0; raw = $0; gsub(/\t/, "    ", raw)
      s = $0; gsub(/\033\[[0-9;:]*m/, "", s)
      if (NR == 1) {
        kind = "first"; at = 1
        if ((at = index(s, "CONTAINER ID"))) kind = (s ~ /NAMES[ \t]*$/) ? "ps" : "id"
        else if ((at = index(s, "IMAGE ID"))) kind = "images"
        else if (s ~ /^IMAGE / && match(s, / ID /)) { kind = "images25"; at = RSTART + 1 }
        print "\t\t\t" whole "\t" raw; fflush(); next
      }
      id = substr(s, at); sub(/[[:space:]].*/, "", id)
      n = split(s, f, /[[:space:]]+/)
      name = ""
      if (kind == "ps") name = f[n]
      else if (kind == "images") name = f[1] ":" f[2]
      else if (kind == "images25") name = f[1]
      else name = id
      if (id == "") name = ""
      print id "\t\t" name "\t" whole "\t" raw; fflush()
    }'
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" docker
  docker::source "$@"
}

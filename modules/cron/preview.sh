#!/usr/bin/env bash
# cron preview: an entry's command (highlighted as sh), its schedule, user and file, and its next runs from
# systemd-analyze; an anacron job's period, delay and last run; a script's file

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"
# shellcheck source=../../lib/render.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/render.sh"

# cron::runs <count> <expr...>: the next runs of the expressions together, earliest first, in local time
# (read from systemd-analyze's UTC lines: zone abbreviations such as CST are ambiguous to date -d)
cron::runs() {
  local n="$1" e out
  local -a exprs=()
  shift
  for e in "$@"; do [[ -n "$e" ]] && exprs+=("$e"); done
  ((${#exprs[@]})) || return 0
  # one systemd-analyze for them all; one that fails on an expression, one per expression
  if ! out="$(command systemd-analyze calendar --iterations="$n" "${exprs[@]}" 2> /dev/null)"; then
    out="$(for e in "${exprs[@]}"; do command systemd-analyze calendar --iterations="$n" "$e" 2> /dev/null; done)"
  fi
  # the UTC lines, then two dates: to seconds, and the earliest n back to local time
  awk '/\(in UTC\):/ { sub(/.*\(in UTC\): /, ""); print }' <<< "$out" | cron::_epochs | grep -v '^never$' | sort -n -u | head -n "$n" | sed 's/^/@/' |
    command date -f - '+%a %Y-%m-%d %H:%M' 2> /dev/null
}

# cron::preview <id>
cron::preview() {
  local id="${1:-}" kind file line rec
  local b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" x=$'\e['"${FZX_COLORS[cron_invalid]:-38;5;203}m" r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && b="" d="" x="" r=""
  [[ -n "$id" ]] || return 0
  cron::split "$id" kind file line
  if [[ "$kind" == script ]]; then
    printf '%s%s%s\n' "$b" "$file" "$r"
    local dir="${file%/*}"
    printf '%srun by%s    run-parts %s (%s)\n' "$d" "$r" "$dir" "${dir##*/cron.}"
    cron::_ignored "${file##*/}" && printf '%s%s%s\n' "$x" "skipped: run-parts ignores names outside [A-Za-z0-9_-]" "$r"
    [[ -x "$file" ]] || printf '%s%s%s\n' "$x" "skipped: not executable" "$r"
    echo
    fzx::render_text --language sh --name "$file" -- "$file" 2> /dev/null || cat -- "$file"
    return 0
  fi
  rec="$(cron::record "$id")"
  [[ -n "$rec" ]] || { printf 'the entry is no longer at %s:%s\n' "$file" "$line"; return 0; }
  local _id _k user sched cmd e1 e2 state
  # (a tab is IFS whitespace: empty fields would merge)
  IFS=$'\x1f' read -r _id _k user sched cmd e1 e2 state <<< "${rec//$'\t'/$'\x1f'}"
  printf '%s\n' "$cmd" | fzx::render_text --language sh --style plain --wrap 2> /dev/null || printf '%s\n' "$cmd"
  echo
  if [[ "$state" == anacron* ]]; then
    local period delay job last="" spool="${FZX_CRON_ANACRON_SPOOL:-/var/spool/anacron}"
    IFS=: read -r _ period delay job <<< "$state"
    [[ -e "$spool/$job" ]] && last="$(command date -d "@$(stat -c %Y "$spool/$job")" '+%a %Y-%m-%d %H:%M' 2> /dev/null)"
    printf '%speriod%s    %s\n' "$d" "$r" "$([[ "$period" =~ ^[0-9]+$ ]] && { ((period == 1)) && echo "every day" || echo "every $period days"; } || echo "$period")"
    printf '%sdelay%s     %s minutes after anacron starts\n' "$d" "$r" "$delay"
    printf '%sjob%s       %s\n' "$d" "$r" "$job"
    printf '%slast run%s  %s\n' "$d" "$r" "${last:-never (or unknown)}"
  else
    printf '%sschedule%s  %s\n' "$d" "$r" "$sched"
    printf '%suser%s      %s\n' "$d" "$r" "$user"
  fi
  local where="$file"
  [[ "$file" == - ]] && where="your crontab (crontab -e)"
  [[ "$kind" == spool ]] && where="$user's crontab ($file)"
  printf '%sfile%s      %s\n' "$d" "$r" "$where:$line"
  # a zone set before the entry: honored (cronie), else said to be ignored
  local tz
  tz="$(cron::env "$id" | sed -n 's/^CRON_TZ=//p' | tail -1)"
  if [[ -n "$tz" ]]; then
    if cron::honors_tz; then
      printf '%szone%s      %s (CRON_TZ)\n' "$d" "$r" "$tz"
    else
      printf '%szone%s      %sCRON_TZ=%s is ignored: this cron runs every entry in its own zone%s\n' "$d" "$r" "$x" "$tz" "$r"
    fi
  fi
  case "$state" in
    disabled | anacron-off:*)
      local dk
      fzx::require keys
      fzx::action_hint action disable dk alt-d
      printf '\n%sdisabled: commented out (%s enables it)%s\n' "$d" "$dk" "$r"
      ;;
    reboot) printf '\n%sruns when cron starts (at boot)%s\n' "$d" "$r" ;;
    random) printf '\n%sat a random time in the range (~): cron picked it when it read the crontab, and does not say which%s\n' "$d" "$r" ;;
    invalid) printf '\n%scron rejects this schedule%s\n' "$x" "$r" ;;
    anacron:*) ;;
    *)
      local runs
      runs="$(cron::runs "${FZX_CRON_PREVIEW_RUNS:-5}" "$e1" "$e2")"
      if [[ -n "$runs" ]]; then
        printf '\n%snext runs%s\n' "$d" "$r"
        local runl
        mapfile -t runl <<< "$runs"
        printf '  %s\n' "${runl[@]}"
      else
        printf '\n%snever runs (no such date)%s\n' "$d" "$r"
      fi
      [[ -n "$e2" ]] && printf '\n%sday of month or day of week: cron runs on either%s\n' "$d" "$r"
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" cron
  cron::preview "$@"
}

#!/usr/bin/env bash
# what the completions preview says about a completion's file: how much it completes, when it was updated, and how
# often and how fast it answered (sourced by preview.sh)

# shell::completion_counts <file> <var>: "N subcommands, N switches" as its text has them (distinct names): what it
# makes while it runs is not counted, and one that asks the program itself (cobra's __complete, click, argcomplete)
# says so. Empty for a file that names neither
shell::completion_counts() {
  local _n
  _n="$(LC_ALL=C command awk '
    /^[ \t]*#/ { next }
    /__complete(NoDesc)?([^a-zA-Z_]|$)|_COMPLETE=|_ARGCOMPLETE/ { asks = 1 }
    {
      s = $0
      # a switch: -x or --long where a word can begin
      while (match(s, /(^|[^a-zA-Z0-9_$\/.-])--?[a-zA-Z0-9][a-zA-Z0-9_-]*/)) {
        w = substr(s, RSTART, RLENGTH); sub(/^[^-]+/, "", w); s = substr(s, RSTART + RLENGTH)
        # not the options of the shell commands around them: a spec has its word in quotes, parentheses or braces
        if (spec($0)) sw[w] = 1
      }
      # the values of a switch, --color=:when:((auto\:"..." ...)), are no subcommands
      if (spec($0) && $0 ~ /\(\(/) values = 1
      if (values) { if ($0 ~ /\)\)/) values = 0; next }
      s = $0
      # a subcommand: "name:what it does", as _describe takes them (\: inside a ((...)) list)
      while (match(s, /(^[ \t]*|[ \t(])["\047]?[a-z][a-z0-9_-]*\\?:["\047]?[A-Za-z(]/)) {
        w = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
        q = w ~ /["\047\\]/
        sub(/^[ \t(]*["\047]?/, "", w); sub(/\\?:.*/, "", w)
        if (q) sub_[w] = 1
      }
    }
    function spec(l) { return l ~ /["\047({*]-/ }
    END {
      for (w in sw) a++
      for (w in sub_) b++
      if (asks) print "asks the program itself"
      else if (a || b) printf "%d subcommand%s, %d switch%s\n", b, (b == 1 ? "" : "s"), a, (a == 1 ? "" : "es")
    }' "$1" 2> /dev/null)"
  printf -v "$2" '%s' "$_n"
}

# shell::completion_source_file <source> <command> <var>: the file the source has for the command; fails without one
shell::completion_source_file() {
  local _f _fetched="${FZX_SHELL_COMPLETION_SOURCES:-${XDG_DATA_HOME:-$HOME/.local/share}/zsh/completions/sources}" _c="${2##*/}" _try=()
  case "$1" in
    system) _try=(/usr/share/zsh/functions/Completion/*/"_$_c" /usr/share/zsh/functions/"_$_c" /usr/share/zsh/{vendor-completions,site-functions}/"_$_c" /usr/local/share/zsh/site-functions/"_$_c") ;;
    static) _try=("${FZX_SHELL_COMPLETIONS_OWN:-$HOME/.shell/zsh/completions}/_$_c") ;;
    generated) _try=("${XDG_CACHE_HOME:-$HOME/.cache}/zsh/completions/_$_c") ;;
    bash-completion) _try=("$_fetched/$1/.runtime"/completions{,-core,-fallback}/"$_c"{.bash,}) ;;
    *) _try=("$_fetched/$1/_$_c") ;;
  esac
  for _f in "${_try[@]}"; do
    [[ -r "$_f" ]] && { printf -v "$3" '%s' "$_f"; return 0; }
  done
  return 1
}

# shell::_table_row <first field> <file> <array>: the fields of the first row that begins with it (grep: a source's table
# can have 46,000 rows)
shell::_table_row() {
  local _re
  local -n _fields="$3"
  _re="$(printf '%s\n' "$1" | sed 's/[][\.*^$]/\\&/g')"
  mapfile -d $'\t' -t _fields < <(LC_ALL=C command grep -m1 -- "^$_re"$'\t' "$2" 2> /dev/null)
  _fields=("${_fields[@]%$'\n'}")
}

# shell::completion_upstream <file> <var> [fetched var]: the epoch of a downloaded file's last upstream commit, which zsh-complete
# keeps in its source's .dates.tsv by the path it has there (.provenance.tsv); empty when it has none, with the day it
# was fetched in <fetched var>. Fails for a file that was not downloaded
shell::completion_upstream() {
  local _d="${1%/*}" _at="" _path="" _day=""
  while [[ "$_d" == */* && ! -f "$_d/.provenance.tsv" ]]; do _d="${_d%/*}"; done
  [[ -f "$_d/.provenance.tsv" ]] || return 1
  local _row=()
  shell::_table_row "${1#"$_d"/}" "$_d/.provenance.tsv" _row
  _path="${_row[4]:-}" _day="${_row[6]:-}" _day="${_day:0:10}"
  if [[ -n "$_path" && -f "$_d/.dates.tsv" ]]; then
    shell::_table_row "$_path" "$_d/.dates.tsv" _row
    _at="${_row[1]:-}"
  fi
  [[ "$_at" =~ ^[0-9]+$ ]] || _at=""
  printf -v "$2" '%s' "$_at"
  [[ -z "${3:-}" ]] || printf -v "$3" '%s' "$_day"
}

# shell::completion_facts <file> <counts var> <epoch var> <day var>: shell::completion_counts and shell::completion_upstream of the
# file, kept in $FZX_CACHE_DIR/shell/facts until it or its source's tables change (reading them takes a while, and the
# preview is drawn at every move). Fails for a file that was not downloaded
shell::completion_facts() {
  local _dir="${FZX_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/fzx}/shell/facts" _src="${1%/*}" _sig _kept=() _c="" _u="" _dy="" _k=own _tmp
  while [[ "$_src" == */* && ! -f "$_src/.provenance.tsv" ]]; do _src="${_src%/*}"; done
  # v1: the form of the counts; raise it when they are counted another way
  _sig="v1 $(command stat -L -c '%Y:%s' -- "$1" ${_src:+"$_src/.provenance.tsv" "$_src/.dates.tsv"} 2> /dev/null | tr '\n' ' ')"
  local _file="$_dir/${1//\//%}"
  [[ -r "$_file" ]] && mapfile -t _kept < "$_file"
  if [[ "${_kept[0]:-}" != "$_sig" ]]; then
    shell::completion_counts "$1" _c
    shell::completion_upstream "$1" _u _dy && _k=downloaded
    _kept=("$_sig" "$_k" "$_c" "$_u" "$_dy")
    if mkdir -p -- "$_dir" 2> /dev/null && fzx::mktemp _tmp; then
      printf '%s\n' "${_kept[@]}" > "$_tmp" && mv -f -- "$_tmp" "$_file"
    fi
  fi
  printf -v "$2" '%s' "${_kept[2]:-}"
  printf -v "$3" '%s' "${_kept[3]:-}"
  printf -v "$4" '%s' "${_kept[4]:-}"
  [[ "${_kept[1]}" == downloaded ]]
}

# shell::completion_usage <command>: "tabs<TAB>counted<TAB>average ms<TAB>timed<TAB>left out" from zsh-complete's
# lookups.db: the Tabs, the lookups for the prompt's count, and the mean time of the finished ones that were not kept
# lists. A busy computer makes every completion slow: one at a load per CPU over 1 weighs that much less, and those over
# FZX_SHELL_LOAD_MAX (4) are left out while there are others. One from before the load was recorded weighs as at 1.
# Fails with nothing recorded
shell::completion_usage() {
  local db="${XDG_STATE_HOME:-$HOME/.local/state}/zsh-complete/lookups.db" load=null out
  [[ -s "$db" ]] && command -v sqlite3 > /dev/null || return 1
  [[ "$(command sqlite3 -readonly "$db" "select count(*) from pragma_table_info('lookups') where name = 'load'" 2> /dev/null)" == 1 ]] && load=load
  out="$(command sqlite3 -readonly -separator $'\t' "$db" "select asked, coalesce(raw_ms + coalesce(list_ms, 0), '-'), kept, state, coalesce($load, 1)
    from lookups where command = '${1//\'/\'\'}'" 2> /dev/null | awk -F'\t' -v OFS='\t' -v most="${FZX_SHELL_LOAD_MAX:-4}" '
    { if ($1 == "tab") tabs++; else counted++ }
    $4 != "done" || $3 == 1 || $2 == "-" { next }
    { w = $5 > 1 ? 1 / $5 : 1; if ($5 > most) { bn++; bs += $2 * w; bw += w } else { n++; s += $2 * w; sw += w } }
    END {
      if (!NR) exit
      if (n) print tabs + 0, counted + 0, int(s / sw + 0.5), n, bn + 0
      else print tabs + 0, counted + 0, (bn ? int(bs / bw + 0.5) : "-"), bn + 0, 0
    }')"
  [[ -n "$out" ]] || return 1
  printf '%s\n' "$out"
}

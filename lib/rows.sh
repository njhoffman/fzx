#!/usr/bin/env bash
# rows: a module's rows and previews for a shell completion list (fzf-tab), without fzf or a terminal.
#   fzx rows MODULE[:MODE]                one "WORD<TAB>DISPLAY" line per item, a "<TAB>HEADER" line first
#   fzx preview-item MODULE[:MODE] WORD   the module's preview of the item whose word is WORD
# WORD is what the completion inserts: the field fzf's enter prints (the module's --accept-nth), or
# FZX_WORD_NTHS[mode] / FZX_WORD_NTH where that is not the word (docker and tmux print ids); "none" for a list
# whose items are no word a shell takes (todo lines, cron commands): rows refuses it. Rows without a word ("" or
# "-": a message row) and rows whose FZX_ROWS_KIND_NTH field is "error" are left out. DISPLAY is the row as
# the list shows it (its --with-nth fields, colors kept, tabs made spaces); HEADER the first --header-lines row,
# the same way. The module runs as it does standalone: no session, cache or navigation; FZX_SORT and
# FZX_TOGGLES choose its sort and toggles, NO_COLOR leaves the colors out.

# fzx::_rows_load <MODULE[:MODE]>: the module loaded standalone, its fzf options built (FZX_OPTS) and read into
# _FZX_ROWS (delim, with, word, header, preview); fails, saying why on stderr, for a module or mode whose rows
# cannot be listed this way: no word, rows that follow the query (--disabled) or NUL-separated rows
fzx::_rows_load() {
  local target="$1" module mode="" dir o prev="" accept="" args=()
  fzx::moved target args
  module="${target%%:*}"
  [[ "$target" == *:* ]] && mode="${target#*:}"
  dir="$(fzx::module_find "$module")" || {
    printf 'fzx: module not found: %s\n' "$module" >&2
    return 2
  }
  # a completion run from inside an fzx screen must not reach that session
  unset FZX_SESSION FZX_SESSION_DIR
  # shellcheck disable=SC2034  # read by lib/opts.sh, lib/run.sh and the module's scripts
  FZX_STANDALONE=1 FZX_MODULE_DIR="$dir" FZX_MODULE="$module"
  FZX_ARGS=("${args[@]}")
  fzx::require log config opts run components
  fzx::config_load "$dir" "$module"
  fzx::comp_load "$dir" "$module"
  # shellcheck source=/dev/null
  source "$dir/module.sh" || return 1
  [[ -n "$mode" ]] || mode="$FZX_MODE_DEFAULT"
  fzx::_mode_valid "$mode" || {
    printf 'fzx: unknown mode for %s: %s (modes: %s)\n' "$module" "$mode" "${FZX_MODES[*]}" >&2
    return 2
  }
  export FZX_MODE="$mode"
  fzx::comp_current
  fzx::opts_build "$module" > /dev/null || return 1

  declare -gA _FZX_ROWS=([delim]="" [with]="" [word]="" [header]=0 [preview]="" [kind]="${FZX_ROWS_KIND_NTH:-}")
  for o in "${FZX_OPTS[@]}"; do
    case "$prev" in
      --preview) _FZX_ROWS[preview]="$o" ;;
      --delimiter) _FZX_ROWS[delim]="$o" ;;
      --with-nth) _FZX_ROWS[with]="$o" ;;
      --accept-nth) accept="$o" ;;
    esac
    case "$o" in
      --preview=*) _FZX_ROWS[preview]="${o#--preview=}" ;;
      --delimiter=*) _FZX_ROWS[delim]="${o#--delimiter=}" ;;
      --with-nth=*) _FZX_ROWS[with]="${o#--with-nth=}" ;;
      --accept-nth=*) accept="${o#--accept-nth=}" ;;
      --header-lines=*) _FZX_ROWS[header]="${o#--header-lines=}" ;;
      --no-preview) _FZX_ROWS[preview]="" ;;
      --disabled | --read0)
        printf 'fzx: %s:%s cannot list its rows for a completion (%s)\n' "$module" "$mode" "$o" >&2
        return 3
        ;;
    esac
    prev="$o"
  done
  _FZX_ROWS[word]="${FZX_WORD_NTH:-$accept}"
  [[ -n "${FZX_WORD_NTHS[$mode]+set}" ]] && _FZX_ROWS[word]="${FZX_WORD_NTHS[$mode]}"
  [[ "${_FZX_ROWS[delim]}" == '\t' ]] && _FZX_ROWS[delim]=$'\t'
  if [[ "${_FZX_ROWS[word]}" == none ]]; then
    printf 'fzx: %s:%s lists nothing a shell would take as a word\n' "$module" "$mode" >&2
    return 3
  fi
  if [[ -z "${_FZX_ROWS[word]}" ]]; then
    printf 'fzx: %s:%s has no word for a completion (no --accept-nth or FZX_WORD_NTH)\n' "$module" "$mode" >&2
    return 3
  fi
  # a delimiter other than a tab or fzf's default (whitespace) is a regex: not read here
  if [[ -n "${_FZX_ROWS[delim]}" && "${_FZX_ROWS[delim]}" != $'\t' ]]; then
    printf 'fzx: %s:%s: delimiter %q is not supported for a completion\n' "$module" "$mode" "${_FZX_ROWS[delim]}" >&2
    return 1
  fi
  [[ "${_FZX_ROWS[header]}" =~ ^[0-9]+$ ]] || _FZX_ROWS[header]=0
}

# fzx::_rows_source: the module's source, as its reload runs it (no terminal, no stdin), for at most
# FZX_ROWS_TIMEOUT seconds (its whole process tree stopped then: a completion that never ends is worse than none).
# A module whose lists persist (FZX_PERSIST=cache:TTL) is served from the entry a session or an earlier run kept
# while it is fresh, and a run that succeeds keeps one (lib/callback.sh's keys: module, cwd, args, the view)
fzx::_rows_source() {
  local persist="${FZX_PERSIST:-session}" ttl=0 file="" flags="" key view age rc
  if [[ "$persist" == cache:* ]] && ! { fzx::comp_field mode "$FZX_MODE" flags flags 2> /dev/null &&
    [[ ",$flags," == *,nopersist,* ]]; }; then
    fzx::require session
    fzx::persist_ttl "$persist" ttl
    key="$(printf '%s\0' "$FZX_MODULE" "$PWD" "${FZX_ARGS[@]}" | md5sum)"
    fzx::data_key view
    fzx::no_color && view+="!plain"
    file="$FZX_CACHE_DIR/$FZX_MODULE/${key%% *}/$view"
    if [[ -f "$file" ]]; then
      age=$((EPOCHSECONDS - $(stat -c %Y -- "$file")))
      if ((age < ttl)); then
        command cat -- "$file"
        return
      fi
    fi
  fi
  if [[ -n "$file" ]]; then
    mkdir -p -- "${file%/*}" 2> /dev/null || file=""
  fi
  if [[ -n "$file" ]]; then
    local tmp
    fzx::mktemp tmp || return 1
    fzx::_rows_timed | fzx::tee -- "$tmp"
    rc="${PIPESTATUS[0]}"
    if ((rc == 0)); then mv -f -- "$tmp" "$file"; else rm -f -- "$tmp"; fi
    return "$rc"
  fi
  fzx::_rows_timed
}

# fzx::_rows_timed: the source, stopped with everything it started after FZX_ROWS_TIMEOUT seconds (0: no limit);
# fails 124 then, saying so
fzx::_rows_timed() {
  local limit="${FZX_ROWS_TIMEOUT:-5}" pid dog rc
  if [[ ! "$limit" =~ ^[0-9]+([.][0-9]+)?$ ]] || [[ "$limit" == 0 ]]; then
    "$FZX_MODULE::source" "${FZX_ARGS[@]}" < /dev/null
    return
  fi
  "$FZX_MODULE::source" "${FZX_ARGS[@]}" < /dev/null &
  pid=$!
  # the watchdog holds none of the pipes: the rows end when the source does
  (sleep "$limit" && mkdir -p -- "$FZX_RUNTIME_DIR" && : > "$FZX_RUNTIME_DIR/rows.timeout.$pid" &&
    fzx::kill_tree "$pid") > /dev/null 2>&1 < /dev/null &
  dog=$!
  wait "$pid"
  rc=$?
  fzx::kill_tree "$dog" 2> /dev/null
  if [[ -e "$FZX_RUNTIME_DIR/rows.timeout.$pid" ]]; then
    rm -f -- "$FZX_RUNTIME_DIR/rows.timeout.$pid"
    printf 'fzx: %s:%s took more than %ss (FZX_ROWS_TIMEOUT)\n' "$FZX_MODULE" "$FZX_MODE" "$limit" >&2
    return 124
  fi
  return "$rc"
}

# fzx::_rows_awk <program>: awk with the field functions the rows and the preview share. Variables: delim (a tab,
# or empty for fzf's whitespace fields), and in the program word(), shown() and field(spec); spec lists fzf's
# nth syntax: N, -N, N..M, ..M, N.., comma separated
fzx::_rows_awk() {
  local fs=" " tabfs=0
  [[ "${_FZX_ROWS[delim]}" == $'\t' ]] && fs=$'\t' tabfs=1
  # bytes, not characters: blanks, escape sequences and match offsets are all ASCII (UTF-8 regexes take three times
  # as long over a quarter of a million rows)
  LC_ALL=C awk -F "$fs" -v tabfs="$tabfs" -v delim="${_FZX_ROWS[delim]}" -v with="${_FZX_ROWS[with]}" -v wordnth="${_FZX_ROWS[word]}" \
    -v header="${_FZX_ROWS[header]}" -v kindnth="${_FZX_ROWS[kind]}" -v nocolor="${NO_COLOR:+1}" '
    function plain(s) { if (index(s, "\033")) gsub(/\033\[[0-9;:?]*[A-Za-z]/, "", s); return s }
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
    # split a row into fzf fields, the first lim of them (0: all): tab separated, or runs of non-blanks with
    # the blanks after them (fzf keeps the blanks after a field, and those before the first)
    function split_fields(line, f, lim,   n, rest) {
      if (delim != "") return split(line, f, "\t")
      n = 0; rest = line
      while (rest != "" && (lim == 0 || n < lim)) {
        if (match(rest, n == 0 ? "^[ \t]*[^ \t]+[ \t]*" : "^[^ \t]+[ \t]*")) {
          f[++n] = substr(rest, 1, RLENGTH); rest = substr(rest, RLENGTH + 1)
        } else { f[++n] = rest; rest = "" }
      }
      return n
    }
    # the fields a spec names, joined as fzf shows them: a space between tab fields, as they are otherwise.
    # fzf reads the fields of a row with its colors left out (--ansi): so do whitespace fields here
    # A row is split once, whatever the specs read from it (word, shown, kind), and each spec parsed once: the
    # list can be a quarter of a million rows (dirs). An open end ("2..") is stored as "" and means the last field
    function pick(line, spec,   n, s, ns, i, j, a, b, r, out, sep) {
      # tab fields, one field named (most modules: word 1, shown 2): awk has split the record already
      if (tabfs && line == $0 && spec ~ /^[1-9][0-9]*$/) return $spec
      if (line != cline) { cline = line; cn = split_fields(delim == "" ? plain(line) : line, cf, 0) }
      if (!(spec in sn)) {
        sn[spec] = ns = split(spec, s, ",")
        for (i = 1; i <= ns; i++) {
          if (s[i] ~ /\.\./) { split(s[i], r, /\.\./); sa[spec, i] = r[1] == "" ? 1 : r[1] + 0; sb[spec, i] = r[2] == "" ? "" : r[2] + 0 }
          else sa[spec, i] = sb[spec, i] = s[i] + 0
        }
      }
      n = cn; ns = sn[spec]; out = ""
      sep = delim != "" ? " " : ""
      for (i = 1; i <= ns; i++) {
        a = sa[spec, i]; b = sb[spec, i] == "" ? n : sb[spec, i]
        if (a < 0) a = n + a + 1
        if (b < 0) b = n + b + 1
        for (j = (a < 1 ? 1 : a); j <= b && j <= n; j++) out = out (out == "" ? "" : sep) cf[j]
      }
      return out
    }
    # blanks around a field are part of it between tabs (a file named "trail "); without a delimiter they are padding
    function bare(s) { s = plain(s); return delim == "" ? trim(s) : s }
    function word(line) { return bare(pick(line, wordnth)) }
    function shown(line,   s) {
      s = with == "" ? line : pick(line, with)
      gsub(/\t/, " ", s)
      sub(/[ ]+$/, "", s)
      return nocolor ? plain(s) : s
    }
    function field(line, spec) { return bare(spec == "" ? line : pick(line, spec)) }
  '"$1"
}

# fzx rows <MODULE[:MODE]>: the module's rows for a completion list; fails with nothing printed when it has
# none to give, so the completion keeps its own
fzx::rows() {
  local target="${1:-}" out rc=0
  [[ -n "$target" ]] || {
    printf 'fzx: rows: no MODULE[:MODE]\n' >&2
    fzx::require help
    fzx::help_page "fzx rows" >&2
    return 2
  }
  fzx::_rows_load "$target" || return
  # rows whose display matches an earlier one once the colors are out are left out: the completion maps a pick
  # back by that text. Into a file, not a variable: a list can be tens of megabytes (dirs), and awk tells whether
  # it had an item (exit 3: none, only the header), so nothing scans it again
  fzx::mktemp out || return
  local st=()
  {
    fzx::_rows_listed | fzx::_rows_awk '
    NR <= header { if (NR == 1) print "\t" shown($0); next }
    {
      w = word($0); d = shown($0); k = plain(d)
      if (w ~ /^ *$/ || w == "-" || w ~ /\t/ || (k in seen)) next
      if (kindnth != "" && field($0, kindnth) == "error") next
      seen[k] = 1; items = 1
      print w "\t" d
    }
    END { exit items ? 0 : 3 }' > "$out"
    st=("${PIPESTATUS[@]}")
  } || :
  # a source stopped at FZX_ROWS_TIMEOUT gives no rows: a list cut short is not the list
  if ((st[0] == 124)); then rc=124; elif ((st[1] == 0)); then command cat -- "$out"; else rc=1; fi
  rm -f -- "$out"
  return "$rc"
}

# fzx::_rows_listed: the source's rows as fzx rows reads them: plain under NO_COLOR (fzx::sgr_strip, for every
# module at once), and kept for fzx bench (fzx::_rows_kept)
fzx::_rows_listed() {
  if fzx::no_color; then
    fzx::_rows_kept | fzx::sgr_strip
    return "${PIPESTATUS[0]}"
  fi
  fzx::_rows_kept
}

# fzx::_rows_kept: the source's rows; fzx bench (_FZX_BENCH_RAW, a file) keeps a copy for its previews, so their
# times leave the listing out (fzx rows writes it, fzx preview-item reads it)
fzx::_rows_kept() {
  if [[ -n "${_FZX_BENCH_RAW:-}" ]]; then
    fzx::_rows_source | fzx::tee -- "$_FZX_BENCH_RAW"
    return "${PIPESTATUS[0]}"
  fi
  fzx::_rows_source
}

# fzx preview-item <MODULE[:MODE]> <WORD>: the module's preview of the first row whose word is WORD, with the
# module's own preview command and its placeholders ({}, {N}, {-N}, {N..M}, {+N}, {q}, {n}) filled from that row
fzx::preview_item() {
  local target="${1:-}" want="${2-}" row cmd
  [[ -n "$target" && $# -ge 2 ]] || {
    printf 'fzx: preview-item: %s\n' "$([[ -z "$target" ]] && echo "no MODULE[:MODE] and WORD" || echo "no WORD")" >&2
    fzx::require help
    fzx::help_page "fzx preview-item" >&2
    return 2
  }
  fzx::_rows_load "$target" || return
  [[ -n "${_FZX_ROWS[preview]}" ]] || {
    printf 'fzx: %s has no preview\n' "$target" >&2
    return 1
  }
  # a module that can find one item without listing them all (MODULE::item_row in its source.sh, as man's
  # pages and zsh entries): 0 the row, 1 no such item, 2 not this mode's (the rows are listed)
  local fn="${FZX_MODULE}::item_row" rc=2
  if [[ -z "${_FZX_BENCH_RAW:-}" && -f "$FZX_MODULE_DIR/source.sh" ]] && grep -q "^$fn()" "$FZX_MODULE_DIR/source.sh"; then
    # shellcheck source=/dev/null
    declare -F "$fn" > /dev/null || source "$FZX_MODULE_DIR/source.sh"
    "$fn" "$FZX_MODE" "$want" row && rc=0 || rc=$?
    [[ "$rc" == 0 ]] && row="0"$'\t'"$row"
  fi
  if ((rc == 2)); then
    # read to the end: an early exit would end the source with SIGPIPE, a failure under pipefail
    local src=(fzx::_rows_source)
    [[ -n "${_FZX_BENCH_RAW:-}" && -s "$_FZX_BENCH_RAW" ]] && src=(cat -- "$_FZX_BENCH_RAW")
    row="$("${src[@]}" | _FZX_ROWS_WANT="$want" fzx::_rows_awk '
      NR <= header || found { next }
      word($0) == ENVIRON["_FZX_ROWS_WANT"] { printf "%d\t%s", NR - header - 1, $0; found = 1 }
      END { exit !found }')" && rc=0 || rc=1
  fi
  ((rc == 0)) || {
    printf 'fzx: %s: no item %s\n' "$target" "$want" >&2
    return 1
  }
  fzx::_preview_fill "${_FZX_ROWS[preview]}" "${row%%$'\t'*}" "${row#*$'\t'}" cmd
  # the module's preview command, as fzf runs it: through a shell, its placeholders already quoted
  if fzx::no_color; then
    eval "$cmd" < /dev/null | fzx::sgr_strip
    return "${PIPESTATUS[0]}"
  fi
  eval "$cmd" < /dev/null
}

# fzx::_preview_fill <template> <index> <row> <var>: the preview command with fzf's placeholders replaced by
# the row's fields, each quoted for the shell (the r flag: unquoted); {q} is the empty query
fzx::_preview_fill() {
  local _t="$1" _idx="$2" _row="$3" _out="" _ph _flags _spec _val
  while [[ "$_t" =~ \{([+sfrnq]*)(-?[0-9]*(\.\.-?[0-9]*)?(,-?[0-9]*(\.\.-?[0-9]*)?)*)\} ]]; do
    _ph="${BASH_REMATCH[0]}" _flags="${BASH_REMATCH[1]}" _spec="${BASH_REMATCH[2]}"
    _out+="${_t%%"$_ph"*}"
    _t="${_t#*"$_ph"}"
    if [[ "$_flags" == *q* && -z "$_spec" ]]; then
      _val=""
    elif [[ "$_flags" == *n* && -z "$_spec" ]]; then
      _val="$_idx"
    else
      _val="$(printf '%s\n' "$_row" | _FZX_ROWS_SPEC="$_spec" fzx::_rows_awk '{ printf "%s", field($0, ENVIRON["_FZX_ROWS_SPEC"]) }')"
    fi
    if [[ "$_flags" == *r* ]]; then _out+="$_val"; else _out+="${_val@Q}"; fi
  done
  printf -v "$4" '%s' "$_out$_t"
}

#!/usr/bin/env bash
# ps source: one line per process, header first. PID is right-aligned like the other numeric columns: fzf
# trims the padding from {1} and --accept-nth=1 under its default (whitespace) field splitting.
# Mode from $FZX_MODE: user (default, own processes), all (every process), top (every process; module.sh
# reloads it every FZX_PS_TOP_INTERVAL seconds), tree (forest).
# $FZX_SORT: cpu (default), mem, age, pid (ignored in tree, which keeps input order).
# $FZX_TOGGLES: "kernel" shows kernel threads (pid 2 and its children), hidden otherwise.

# ps::color <kernel 0|1>: ps's table -> aligned, colored rows (cool palette, after grc's conf.ps): pid bold
# purple, parent pid dim, your user blue, other users cyan, root red; %cpu and %mem by load (dim, green,
# white, red); rss as K/M/G; state by kind (running green, sleeping dim, disk wait red, zombie on red,
# stopped blue); the tty cyan; the command's name bold white after its dim directory, options blue, paths
# light grey, kernel threads cyan, the tree's branches dim. Kernel threads (pid 2 and its children) are
# dropped unless kernel is 1. The pid stays first ({1}); NO_COLOR leaves the escapes out.
# The sorted column (the column number given, 0 for none) is also drawn in FZX_COLORS[sorted]; the header
# row is lib/header.sh's (the sorted column marked there under FZX_SORTED_SHOW header or both, else drawn like
# the rows).
ps::color() {
  fzx::require header
  fzx::header_vars
  awk -v kernel="$1" -v scol="${2:-0}" -v hl="${FZX_COLORS[sorted]:-4}" -v dimc="${FZX_COLORS[dim]:-38;5;244}" -v me="${USER:-$(id -un)}" -v nocolor="${NO_COLOR:+x}" \
    "${FZX_HEADER_VARS[@]}" "$FZX_HEADER_AWK"'
    function c(code, text) { return nocolor != "" || text ~ /^ *$/ ? text : "\033[" code "m" text "\033[0m" }
    function pad(text, w, right) { return right ? sprintf("%" w "s", text) : sprintf("%-" w "s", text) }
    # col(i, code, text, right): column i padded to its width; the sorted one adds hl to the text, not the padding
    function col(i, code, text, right,  p) {
      p = pad(text, w[i], right)
      if (i != scol || text == "") return c(code, p)
      return (right ? substr(p, 1, length(p) - length(text)) : "") c(code ";" hl, text) (right ? "" : substr(p, length(text) + 1))
    }
    function human(kb) {
      if (kb !~ /^[0-9]+$/) return kb
      if (kb < 1024) return kb "K"
      if (kb < 1048576) return sprintf("%.0fM", kb / 1024)
      return sprintf("%.1fG", kb / 1048576)
    }
    function load(v) { return v >= 50 ? "1;38;5;203" : v >= 10 ? "1;38;5;255" : v >= 1 ? "38;5;114" : "38;5;240" }
    function state(s,  k) {
      k = substr(s, 1, 1)
      return k == "R" ? "1;38;5;48" : k == "D" ? "1;38;5;203" : k == "Z" ? "1;38;5;255;48;5;124" : k == "T" || k == "t" ? "38;5;117" : k == "I" ? "38;5;240" : dimc
    }
    function command(a,  lead, n, i, w, words, first, dir, name, out) {
      # the forest drawing ("  \_ ") before the command
      match(a, /^[ |\\_]*/); lead = substr(a, 1, RLENGTH); a = substr(a, RLENGTH + 1)
      if (a ~ /^\[.*\]$/) return c("38;5;240", lead) c("38;5;81", a)
      n = split(a, words, " ")
      first = words[1]; name = first; dir = ""
      if (first ~ /\//) { name = first; sub(/.*\//, "", name); dir = substr(first, 1, length(first) - length(name)) }
      out = c("38;5;240", lead) c(dimc, dir) c("1;38;5;255", name)
      for (i = 2; i <= n; i++) {
        w = words[i]
        out = out " " (w ~ /^-/ ? c("38;5;110", w) : w ~ /\// ? c("38;5;252", w) : c("38;5;250", w))
      }
      return out
    }
    NR == 1 { at = index($0, "COMMAND"); head = $0; next }
    {
      split(substr($0, 1, at - 1), f, " ")
      if (!kernel && (f[1] == 2 || f[2] == 2)) next
      f[6] = human(f[6])
      n++
      for (i = 1; i <= 9; i++) { row[n, i] = f[i]; if (length(f[i]) > w[i]) w[i] = length(f[i]) }
      args[n] = substr($0, at)
    }
    END {
      split("PID PPID USER %CPU %MEM RSS ELAPSED STAT TT", h, " ")
      right[1] = right[2] = right[4] = right[5] = right[6] = right[7] = 1
      line = ""
      for (i = 1; i <= 9; i++) if (hwidth(h[i], hon && i == scol) > w[i]) w[i] = hwidth(h[i], hon && i == scol)
      # the header: marked by lib/header.sh with a header row, else the sorted column as the rows draw it
      for (i = 1; i <= 9; i++) {
        if (hon || i != scol || nocolor != "") line = line hcell(h[i], w[i], right[i], hon && i == scol) " "
        else line = line col(i, hcol != "" ? hcol : "0", h[i], right[i]) " "
      }
      print line hcell("COMMAND", 0, 0, 0)
      for (r = 1; r <= n; r++) {
        u = row[r, 3]
        line = col(1, "1;38;5;141", row[r, 1], 1) " " col(2, dimc, row[r, 2], 1) " "
        line = line col(3, u == "root" ? "1;38;5;203" : u == me ? "38;5;110" : "38;5;81", u) " "
        line = line col(4, load(row[r, 4]), row[r, 4], 1) " " col(5, load(row[r, 5]), row[r, 5], 1) " "
        line = line col(6, "38;5;152", row[r, 6], 1) " " col(7, "38;5;245", row[r, 7], 1) " "
        line = line col(8, state(row[r, 8]), row[r, 8]) " " col(9, row[r, 9] == "?" ? "38;5;240" : "38;5;117", row[r, 9]) " "
        print line command(args[r])
      }
    }'
}

# ps::source [--ppid PID]   only the direct children of PID
ps::source() {
  local mode="${FZX_MODE:-user}" scope sort ppid="" kernel=0 scol=0
  case "${FZX_SORT:-cpu}" in
    cpu) sort=(--sort=-%cpu) scol=4 ;;
    mem) sort=(--sort=-%mem) scol=5 ;;
    age) sort=(--sort=etimes) scol=7 ;;
    pid) sort=(--sort=pid) scol=1 ;;
    *)
      printf 'ps: unknown sort: %s\n' "$FZX_SORT" >&2
      return 2
      ;;
  esac
  [[ " ${FZX_TOGGLES:-} " == *" kernel "* ]] && kernel=1
  while (($#)); do
    case "$1" in
      --ppid)
        [[ "${2:-}" =~ ^[0-9]+$ ]] || {
          printf 'ps: --ppid needs a pid, got: %s\n' "${2:-}" >&2
          return 2
        }
        ppid="$2"
        shift
        ;;
      *)
        printf 'ps: unknown argument: %s\n' "$1" >&2
        return 2
        ;;
    esac
    shift
  done

  case "$mode" in
    user) scope=(--user="${USER:-$(id -un)}") ;;
    all | top) scope=(-e) ;;
    tree) scope=(-e) sort=(--forest) scol=0 ;;
    *)
      printf 'ps: unknown mode: %s\n' "$mode" >&2
      return 2
      ;;
  esac
  [[ -n "$ppid" ]] && scope=(--ppid "$ppid")
  # kthreadd's children are all kernel threads: asked for by name, they are shown
  [[ "$ppid" == 2 ]] && kernel=1

  # ps exits 1 both on errors and when nothing matches; only a match-less run still prints the header
  # (user:32: ps cuts a name to 8 otherwise, "systemd+"; the longest name useradd makes)
  local out rc
  out="$(command ps -ww "${scope[@]}" -o pid,ppid,user:32,%cpu,%mem,rss,etime,stat,tty,args "${sort[@]}")"
  rc=$?
  if ((rc != 0)) && [[ "$out" != *PID* ]]; then
    return "$rc"
  fi
  # whole rows: the ids are pids, and a command line is text from elsewhere (fzx::glyphs_plain)
  # shellcheck disable=SC2119  # no fields: the whole text
  # the note's first word is its pid (fields are words here): "-", none
  printf '%s\n' "$out" | ps::color "$kernel" "$scol" | fzx::glyphs_plain |
    fzx::or_note -h 1 0 "- $([[ -n "$ppid" ]] && echo "process $ppid has no children" || echo "no processes")"
}

# ps::stdin_rows: piped lines into "PID<TAB>line": the pid from the PID column of a header line (the header itself
# has none), else the first word
ps::stdin_rows() {
  LC_ALL=C.UTF-8 awk '
    {
      whole = $0; raw = $0; gsub(/\t/, "    ", raw)
      s = $0; gsub(/\033\[[0-9;:]*m/, "", s)
      if (NR == 1 && (" " s " ") ~ / PID /) {
        for (i = 1; i <= NF; i++) if ($i == "PID") col = i
        print "\t" whole "\t" raw; fflush(); next
      }
      n = split(s, f, " ")
      pid = col ? f[col] : f[1]
      if (pid !~ /^[0-9]+$/) pid = ""
      print pid "\t" whole "\t" raw; fflush()
    }'
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" ps
  ps::source "$@"
}

#!/usr/bin/env bash
# man preview: the page at the preview's width in man's own markup, colored (man::style), or the tldr page

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"
# shellcheck source=../../lib/render.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/render.sh"

# man::split <id> <name var> <section var>: "name(section)" apart; a bare name has no section
man::split() {
  local _id="$1"
  if [[ "$_id" =~ ^(.+)\(([^\(\)]+)\)$ ]]; then
    printf -v "$2" '%s' "${BASH_REMATCH[1]}"
    printf -v "$3" '%s' "${BASH_REMATCH[2]}"
  else
    printf -v "$2" '%s' "$_id"
    printf -v "$3" ''
  fi
}

# man::page <id>: the page MANWIDTH wide, with man's own markup (overstruck bold and underline, which man::style
# colors)
man::page() {
  local name sec
  man::split "$1" name sec
  MAN_KEEP_FORMATTING=1 command man ${sec:+"$sec"} -- "$name" 2> /dev/null
}

# man::plain: man's markup on stdin left out (its overstrikes and any SGR), the text alone
man::plain() {
  LC_ALL=C.UTF-8 sed -e 's/.\x08//g' -e 's/\x1b\[[0-9;]*m//g' | command col -bx
}

# man::style [--page] [--no-headings] [--mark N]: man's output on stdin (overstrikes, X^HX bold and _^HX underline,
# or groff's SGR), colored by FZX_COLORS[man_*]: the text, bold words (bold options apart), underlined arguments,
# references name(N); with --page the first and last lines are the header and footer; a line at the left edge is
# a section heading (ruled under, FZX_PREVIEW_COLUMNS wide) and a bold one three columns in a subsection, unless
# --no-headings (an excerpt whose indent was taken off); --mark N gives line N the match's background. NO_COLOR:
# the text alone.
man::style() {
  local page=0 headings=1 mark=0
  while (($#)); do
    case "$1" in
      --page) page=1 ;;
      --no-headings) headings=0 ;;
      --mark) mark="${2:-0}" && shift ;;
    esac
    shift
  done
  if [[ -n "${NO_COLOR:+x}" ]]; then
    man::plain
    return
  fi
  LC_ALL=C.UTF-8 awk -v page="$page" -v headings="$headings" -v mark="$mark" -v width="${FZF_PREVIEW_COLUMNS:-80}" \
    -v c_body="${FZX_COLORS[man_body]-38;2;111;134;159}" -v c_bold="${FZX_COLORS[man_bold]-38;2;170;204;255}" \
    -v c_opt="${FZX_COLORS[man_option]-38;2;81;227;237}" -v c_arg="${FZX_COLORS[man_arg]-3;38;2;143;166;191}" \
    -v c_head="${FZX_COLORS[man_heading]-1;38;2;11;155;255}" -v c_rule="${FZX_COLORS[man_rule]-38;2;13;59;84}" \
    -v c_sub="${FZX_COLORS[man_sub]-38;2;23;169;179}" -v c_hdr="${FZX_COLORS[man_header]-38;2;64;95;136}" \
    -v c_ref="${FZX_COLORS[man_ref]-38;2;23;169;179}" -v c_mark="${FZX_COLORS[man_match]-48;2;24;31;50}" '
    function sgr(c, t) { return (c == "" || t == "") ? t : "\033[" c "m" t "\033[0m" }
    # the plain text of a run, references apart
    function body(t,  out, pre) {
      out = ""
      while (match(t, /[A-Za-z0-9_.+-]+\([0-9][a-z]*\)/)) {
        pre = substr(t, 1, RSTART - 1)
        if (pre != "" && substr(pre, length(pre)) ~ /[A-Za-z0-9_-]/) { out = out sgr(c_body, substr(t, 1, RSTART + RLENGTH - 1)) }
        else out = out sgr(c_body, pre) sgr(c_ref != "" ? c_ref : c_body, substr(t, RSTART, RLENGTH))
        t = substr(t, RSTART + RLENGTH)
      }
      return out sgr(c_body, t)
    }
    # add(a, t): the text t, of attribute a (b bold, u underline, "" plain), to the runs of the line
    function add(a, t) {
      if (t == "") return
      if (nr && RUNA[nr] == a) RUNT[nr] = RUNT[nr] t
      else { nr++; RUNA[nr] = a; RUNT[nr] = t }
      plain = plain t
    }
    # style(s, footer): the line, styled (footer 1: as the header and footer, 2: so if it is at the left edge); the
    # attribute groff SGR sets holds to the end of its line
    function style(s, footer,  i, j, k, p, q, ch, a, b, code, out, rule) {
      nr = 0; plain = ""; cur = ""
      while (s != "") {
        p = index(s, "\b"); q = index(s, "\033")
        if (q && (!p || q < p - 1)) {
          add(cur, substr(s, 1, q - 1)); s = substr(s, q)
          if (match(s, /^\033\[[0-9;]*m/)) {
            code = substr(s, 3, RLENGTH - 3); s = substr(s, RLENGTH + 1)
            if (code == "" || code ~ /^(0|22|23|24)$/) cur = ""
            else if (code ~ /(^|;)1(;|$)/) cur = "b"
            else if (code ~ /(^|;)[34](;|$)/) cur = "u"
          } else { add(cur, "\033"); s = substr(s, 2) }
          continue
        }
        if (p == 1) { add(cur, "\b"); s = substr(s, 2); continue }
        if (!p || p == length(s)) { add(cur, s); break }
        # an overstrike X^HY (repeats X^HY^HY... are one character): bold, or underline when X is _
        add(cur, substr(s, 1, p - 2))
        a = substr(s, p - 1, 1); b = substr(s, p + 1, 1); s = substr(s, p + 2)
        while (substr(s, 1, 1) == "\b" && length(s) >= 2) s = substr(s, 3)
        add((a == "_" && b != "_") ? "u" : "b", b)
      }
      if (footer == 1 || (footer == 2 && plain ~ /^[^ ]/)) return sgr(c_hdr, plain)
      if (headings && plain ~ /^[^ \t]/) {
        out = sgr(c_head, plain)
        if (c_rule != "") { rule = ""; for (k = 0; k < width && k < 400; k++) rule = rule "─"; out = out "\n" sgr(c_rule, rule) }
        return out
      }
      # a subsection: three plain columns, then bold to the end with no underline, and no two-space gap
      if (headings && plain ~ /^   [^ ]/ && nr >= 2 && RUNA[1] == "" && length(RUNT[1]) == 3 && RUNA[nr] == "b" && plain !~ /^   [^ ].*  [^ ]/) {
        for (j = 2; j <= nr && RUNA[j] != "u"; j++);
        if (j > nr) return sgr(c_sub, plain)
      }
      out = ""
      for (j = 1; j <= nr; j++) {
        if (RUNA[j] == "b") out = out sgr(RUNT[j] ~ /^[ \t]*-/ ? c_opt : c_bold, RUNT[j])
        else if (RUNA[j] == "u") out = out sgr(c_arg, RUNT[j])
        else out = out body(RUNT[j])
      }
      return out
    }
    function emit(out, r) {
      if (r == mark && c_mark != "") { gsub(/\033\[0m/, "\033[0;" c_mark "m", out); out = "\033[" c_mark "m" out "\033[K\033[0m" }
      print out
    }
    # streamed: the last line that is not blank may be the footer, so it waits, with the blank lines after it
    function flush(footer,  k) {
      if (!held) return
      emit(style(H, footer), hr)
      for (k = 1; k <= nb; k++) emit(style(B[k], 0), hr + k)
      held = 0; nb = 0
    }
    NR == 1 && page { emit(style($0, 1), 1); next }
    /^[ \t]*$/ { if (held) B[++nb] = $0; else emit(style($0, 0), NR); next }
    { flush(0); held = 1; H = $0; hr = NR }
    END { flush(page && hr > 1 ? 2 : 0) }'
}

# man::zsh_entry <page:name>: the entry's text out of the zsh manual page, MANWIDTH wide, with man's markup: from
# the line at man's 7-column indent whose first word is the name (in the sections the index reads, as
# man::zsh_index finds it) to the next such line once the entry's own text has started
man::zsh_entry() {
  local page="${1%%:*}" name="${1#*:}" file range
  man::zsh_page "$page" file || return 0
  # the entry's first and last line, found in the plain text (the same lines)
  range="$(man::_zsh_range "$name" < "$file.plain")"
  [[ "$range" =~ ^[0-9]+\ [0-9]+$ ]] || return 0
  sed -n "${range% *},${range#* }p" -- "$file"
}

# man::zsh_page <page> <var>: the zsh page MANWIDTH wide with man's markup, rendered once and kept under
# $FZX_CACHE_DIR/man (FILE, and FILE.plain its text alone), keyed by the page's file, its time and the width: a
# preview (fzf-tab's, on every cursor move) reads an entry out of it instead of rendering the page again. A
# page that cannot be kept is rendered into a temporary file
man::zsh_page() {
  local _page="$1" _src _key _dir _f _tmp _plain
  man::where "$_page" _src || return 1
  _key="$(stat -c '%n %Y' -- "$_src" 2> /dev/null | cksum | cut -d' ' -f1)"
  _dir="${FZX_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/fzx}/man"
  _f="$_dir/page-$_page-${MANWIDTH:-80}-$_key"
  if [[ ! -s "$_f" || ! -f "$_f.plain" ]]; then
    fzx::mktemp _tmp || return 1
    fzx::mktemp _plain || return 1
    MAN_KEEP_FORMATTING=1 command man "$_page" > "$_tmp" 2> /dev/null
    man::plain < "$_tmp" > "$_plain"
    if mkdir -p -- "$_dir" 2> /dev/null && mv -f -- "$_plain" "$_f.plain" && mv -f -- "$_tmp" "$_f"; then
      # the page at other widths, or of an older zsh, goes
      find "$_dir" -maxdepth 1 -name "page-$_page-*" ! -name "page-$_page-${MANWIDTH:-80}-*" -mmin +1440 -delete 2> /dev/null
    else
      # not kept: read from the temporary files (gc removes them)
      mv -f -- "$_plain" "$_tmp.plain" 2> /dev/null
      _f="$_tmp"
    fi
  fi
  printf -v "$2" '%s' "$_f"
}

# man::_zsh_range <name>: the plain zsh page on stdin: "FIRST LAST", the line numbers of the entry man::zsh_entry
# prints
man::_zsh_range() {
  local name="$1"
  awk -v name="$name" '
    function emit(k) { if (!first) first = k; lastn = k }
    END { if (first) print first, lastn }
    function inline(l) { return length(l) > 14 && substr(l, 15, 1) != " " && substr(l, 8, 7) ~ /^[^ ]+ +$/ }
    /^[A-Z][A-Z0-9 ()-]+$/ { if (on) exit; sect = $0; cand = ""; next }
    sect !~ /^(DESCRIPTION OF OPTIONS|SHELL BUILTIN COMMANDS|PARAMETERS (SET|USED) BY THE SHELL|STANDARD WIDGETS|ZLE BUILTINS|COMPLEX COMMANDS|PRECOMMAND MODIFIERS)$/ { next }
    on {
      if ($0 ~ /^       [^ ]/ && body) exit
      emit(NR)
      if ($0 ~ /^              [^ ]/) body = 1
      next
    }
    # a line naming the entry is taken once its text follows (a wrapped sentence that starts with the
    # name is not); a short tag with its text on the same line at once
    /^       [^ ]/ {
      if ($1 == name && inline($0)) { emit(NR); on = 1; body = 1; next }
      if ($1 == name && cand == "") { cand = $0; cand_at = NR; next }
      if (cand != "") cand = cand "\n" $0
      next
    }
    { ind = match($0, /[^ ]/) - 1 }
    ind > 7 && ind < 14 && cand != "" { cand = cand "\n" $0; next }
    /^              [^ ]/ && cand != "" { emit(cand_at); emit(NR); on = 1; body = 1; next }
    { cand = "" }'
}

# man::view <var>: what the preview shows: man, tldr or cheat (alt-v); tldr mode starts with its own
man::view() {
  local _v=""
  [[ -n "${FZX_SESSION_DIR:-}" ]] && declare -F fzx::state_get > /dev/null && { fzx::state_get man_view _v 2> /dev/null || _v=""; }
  [[ -n "$_v" ]] || { _v="man"; [[ "${FZX_MODE:-}" == tldr ]] && _v=tldr; }
  printf -v "$1" '%s' "$_v"
}

# man::cheat <name>: the cheat sheet from FZX_MAN_CHEAT_URL, kept for FZX_MAN_CHEAT_TTL; an old one when it cannot be
# reached
man::cheat() {
  local enc file tmp
  # everything but letters, digits and -_. is percent-encoded: the path holds one name, whatever is in it
  enc="$(printf '%s' "$1" | od -An -v -tx1 | tr -d ' \n' | awk '{
    for (i = 1; i < length($0); i += 2) { h = substr($0, i, 2); out = out "%" toupper(h) } print out }')"
  [[ "$1" =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ ]] && enc="$1"
  file="${FZX_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/fzx}/man/cheat/$enc"
  if ! fzx::file_fresh "$file" "${FZX_MAN_CHEAT_TTL:-1d}"; then
    # the cursor may only be passing: fzf kills this when it moves on
    sleep 0.3
    mkdir -p -- "${file%/*}"
    fzx::mktemp tmp || return 1
    if command curl -fsSL --max-time 8 -A curl -- "${FZX_MAN_CHEAT_URL%/}/$enc?T" > "$tmp" 2> /dev/null && [[ -s "$tmp" ]]; then
      mv -f -- "$tmp" "$file"
    else
      rm -f -- "$tmp"
      [[ -f "$file" ]] || { printf 'no cheat sheet: %s (%s)\n' "$1" "${FZX_MAN_CHEAT_URL:-off}"; return 0; }
    fi
  fi
  # shellcheck disable=SC2119  # no field: the whole line
  command cat -- "$file" | fzx::glyphs_plain | fzx::render_text --language bash --style plain --wrap
}

# man::at_match <query>: the page on stdin (man's markup kept) from just above the first line the query matches,
# that line marked; the whole page when none does (man -K reads the source, where a line breaks elsewhere)
man::at_match() {
  local text n=""
  text="$(command cat)"
  [[ -n "$1" ]] && n="$(man::plain <<< "$text" | grep -n -i -m1 -E -e "$1" 2> /dev/null | cut -d: -f1)"
  if [[ -z "$n" ]]; then
    man::style --page <<< "$text"
    return
  fi
  local from=$((n > 4 ? n - 4 : 1))
  local dim=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" rst=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && dim="" rst=""
  printf '%sline %s, the first match%s\n' "$dim" "$n" "$rst"
  tail -n "+$from" <<< "$text" | man::style --mark "$((n - from + 1))"
}

# man::preview <id>
man::preview() {
  local id="${1:-}" cols="${FZF_PREVIEW_COLUMNS:-80}" view name sec
  [[ -n "$id" ]] || return 0
  if [[ "${FZX_MODE:-commands}" != zsh ]]; then
    # (under the callback core is there, but not always the session)
    [[ -z "${FZX_SESSION_DIR:-}" ]] || ! declare -F fzx::require > /dev/null || fzx::require session
    man::view view
    man::split "$id" name sec
  fi
  if [[ "${view:-}" == cheat ]]; then
    man::cheat "$name"
    return 0
  fi
  if [[ "${view:-}" == tldr ]]; then
    id="$name"
    command tldr --color always -- "$id" 2> /dev/null || printf 'no tldr page: %s\n' "$id"
    return 0
  fi
  if [[ "${FZX_MODE:-commands}" == zsh ]]; then
    # the entry's 7 columns of indent go: the text keeps the preview's width
    MANWIDTH="$((cols + 7))" man::zsh_entry "$id" | sed -e 's/^       //' | man::style --no-headings
    return 0
  fi
  if [[ "${FZX_MODE:-commands}" == content ]]; then
    MANWIDTH="$cols" man::page "$id" | man::at_match "${FZF_QUERY:-}"
    return 0
  fi
  MANWIDTH="$cols" man::page "$id" | man::style --page
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config session
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" man
  man::preview "$@"
}

#!/usr/bin/env bash
# man: the fzx(1) man page, in roff, from the help's spec (fzx::help_spec in lib/help.sh) and the modules'
# descriptions (fzx::complete targets), so help, completion and man page share their sources. `just man` writes
# man/fzx.1; test/manpage.bats fails when that file is not what `fzx _man` prints. The header names no version or
# date: a release would otherwise leave the committed page stale.

# fzx::_roff: stdin with roff's special characters escaped: backslashes, hyphens (\- keeps options
# copy-pasteable), and a leading dot or quote, which roff would read as a request
fzx::_roff() {
  sed -e 's/\\/\\e/g' -e 's/-/\\-/g' -e "s/^\\([.']\\)/\\\\\\&\\1/"
}

# fzx::man <spec> <targets>: the page. The spec as fzx::help_spec prints it; targets as `fzx _complete targets`
# ("module<TAB>desc", then "module:mode<TAB>desc")
fzx::man() {
  local spec="$1" targets="$2"
  printf '%s\n' "$spec" | fzx::_roff | awk -F'\t' '
    # what to type: bold, with what to fill in (MODULE, SID: a word in capitals) in italics
    function typed(s) { gsub(/[A-Z][A-Z_]+/, "\\fI&\\fB", s); return "\\fB" s "\\fR" }
    function tp(left, text) { print ".TP"; print typed(left); print text }
    $1 == "@" { cur = $2; order[++np] = cur; sum[cur] = $3; next }
    $1 == "%" { cur = ""; next }
    $1 == "" || cur == "" { next }
    { k = $1; n[cur, k]++; A[cur, k, n[cur, k]] = $2; B[cur, k, n[cur, k]] = $3 }
    function body(c, k,   i, t) {
      t = ""
      for (i = 1; i <= n[c, k]; i++) t = t (i > 1 ? " " : "") A[c, k, i]
      return t
    }
    END {
      top = "fzx"
      print ".TH FZX 1 \"\" \"fzx\" \"fzx manual\""
      print ".SH NAME"; print "fzx \\- " sum[top]
      print ".SH SYNOPSIS"
      for (i = 1; i <= n[top, "u"]; i++) { if (i > 1) print ".br"; print typed(A[top, "u", i]) }
      print ".SH DESCRIPTION"; print body(top, "d")
      print ".SH OPTIONS"
      for (i = 1; i <= n[top, "s"]; i++) tp(A[top, "s", i], B[top, "s", i])
      print ".SH COMMANDS"
      for (p = 1; p <= np; p++) {
        c = order[p]
        if (c == top) continue
        print ".TP"
        for (i = 1; i <= n[c, "u"]; i++) { if (i > 1) print ".br"; print typed(A[c, "u", i]) }
        print sum[c] "."
        if (n[c, "d"]) { print ".IP"; print body(c, "d") }
        if (n[c, "a"] + n[c, "s"]) {
          print ".RS"
          for (i = 1; i <= n[c, "a"]; i++) tp(A[c, "a", i], B[c, "a", i])
          for (i = 1; i <= n[c, "s"]; i++) tp(A[c, "s", i], B[c, "s", i])
          print ".RE"
        }
      }
    }'
  printf '%s\n' "$targets" | fzx::_roff | awk -F'\t' '
    BEGIN { print ".SH MODULES"; print "Each module, then its modes (\\fBfzx \\-m\\fR \\fImodule\\fR\\fB:\\fR\\fImode\\fR); \\fBfzx\\fR \\fImodule\\fR \\fB\\-\\-help\\fR shows its page." }
    {
      split($1, part, ":")
      if (index($1, ":") == 0) {
        if (open) print ".RE"
        open = 0
        print ".TP"; print "\\fB" $1 "\\fR"; print $2
      } else {
        if (!open) { print ".RS"; open = 1 }
        print ".TP"; print "\\fB:" part[2] "\\fR"; print $2
      }
    }
    END { if (open) print ".RE" }'
  printf '%s\n' "$spec" | fzx::_roff | awk -F'\t' '
    function typed(s) { gsub(/[A-Z][A-Z_]+/, "\\fI&\\fB", s); return "\\fB" s "\\fR" }
    $1 == "@" || $1 == "%" { top = ($1 == "@" && $2 == "fzx"); next }
    !top { next }
    $1 == "e" { e[++ne] = $2; ed[ne] = $3 }
    $1 == "f" { f[++nf] = $2; fd[nf] = $3 }
    $1 == "x" { x[++nx] = $2; xd[nx] = $3 }
    $1 == "see" { see = $2 }
    END {
      print ".SH ENVIRONMENT"
      for (i = 1; i <= ne; i++) { print ".TP"; print "\\fB" e[i] "\\fR"; print ed[i] "." }
      print ".SH FILES"
      print "Configuration layers, read in this order, each overriding the ones before:"
      for (i = 1; i <= nf; i++) { print ".TP"; print "\\fI" f[i] "\\fR"; print fd[i] "." }
      print ".PP"; print "\\fBfzx config \\-m\\fR \\fImodule\\fR prints the layers as they resolve."
      print ".SH EXAMPLES"
      for (i = 1; i <= nx; i++) { print ".TP"; print "\\fB" x[i] "\\fR"; print xd[i] "." }
      print ".SH SEE ALSO"
      n = split(see, s, /, */)
      for (i = 1; i <= n; i++) { split(s[i], m, /[()]/); print ".BR " m[1] " (" m[2] ")" (i < n ? "," : "") }
    }'
}

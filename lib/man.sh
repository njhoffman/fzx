#!/usr/bin/env bash
# man: the fzx(1) man page, in roff, from the help's table (fzx::usage_table in bin/fzx) and the modules'
# descriptions (fzx::complete targets), so help, completion and man page share their sources. `just man` writes
# man/fzx.1; test/manpage.bats fails when that file is not what `fzx _man` prints. The header names no version or
# date: a release would otherwise leave the committed page stale.

# fzx::_roff: stdin with roff's special characters escaped: backslashes, hyphens (\- keeps options
# copy-pasteable), and a leading dot or quote, which roff would read as a request
fzx::_roff() {
  sed -e 's/\\/\\e/g' -e 's/-/\\-/g' -e "s/^\\([.']\\)/\\\\\\&\\1/"
}

# fzx::man <usage table> <targets>: the page. Table rows as fzx::usage_table prints them ("#" the usage line,
# "@" a section, else what to type<TAB>what it does); targets as `fzx _complete targets` ("module<TAB>desc",
# then "module:mode<TAB>desc")
fzx::man() {
  local table="$1" targets="$2"
  cat << 'EOF'
.TH FZX 1 "" "fzx" "fzx manual"
.SH NAME
fzx \- an fzf module manager
EOF
  printf '%s\n' "$table" | fzx::_roff | awk -F'\t' '
    # what to type: bold, with what to fill in (MODULE, SID: a word in capitals) in italics
    function typed(s) { gsub(/[A-Z][A-Z_]+/, "\\fI&\\fB", s); return "\\fB" s "\\fR" }
    $1 == "#" { sub(/^usage: /, "", $2); print ".SH SYNOPSIS"; print typed($2); next }
    $1 == "@" {
      if (!described) {
        described = 1
        print ".SH DESCRIPTION"
        print "Each module is a list (processes, git refs, files, GitHub issues, tmux panes, packages, ...) with its"
        print "own modes, toggles, sort orders, previews and actions, and"
        print ".B fzx"
        print "runs them all with one interface: the same keys, help (f1), placements (inline, split, tmux popup or"
        print "float) and navigation between lists, which keeps each screen\\(aqs query and position when you go back."
        print ".PP"
        print "Without arguments it opens the menu of modules. A module runs as"
        print ".BI \"fzx \\-m \" MODULE [: MODE ]\\fR;"
        print "arguments fzx does not recognise are passed to the module."
      }
      print ".SH " toupper($2); next
    }
    { sub(/^ +/, "", $1); print ".TP"; print typed($1); print $2 }'
  printf '%s\n' "$targets" | fzx::_roff | awk -F'\t' '
    BEGIN { print ".SH MODULES"; print "Each module, then its modes (\\fBfzx \\-m\\fR \\fImodule\\fR\\fB:\\fR\\fImode\\fR)." }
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
  cat << 'EOF'
.SH ENVIRONMENT
.TP
.B FZX_MODULE_PATH
Directories searched for modules, colon-separated (default: \fI$FZX_CONFIG_DIR/modules\fR, then the
repository's \fImodules\fR).
.TP
.BR FZX_CONFIG_DIR ", " FZX_STATE_DIR ", " FZX_CACHE_DIR ", " FZX_RUNTIME_DIR
Where fzx reads its configuration and keeps state, caches and sessions (defaults under
\fI$XDG_CONFIG_HOME\fR, \fI$XDG_STATE_HOME\fR, \fI$XDG_CACHE_HOME\fR and \fI$XDG_RUNTIME_DIR\fR, each in
\fIfzx\fR).
.TP
.B FZX_LOG_LEVEL
\fBdebug\fR logs every callback, its duration and the fzf actions it returns (\fBfzx debug tail\fR).
.TP
.B FZX_PREVIEW_DEBUG
\fB1\fR: previews start with a line saying how the file was detected and rendered.
.TP
.B FZX_PRINT
\fB1\fR: the same as \fB\-\-print\fR.
.TP
.B NO_COLOR
Set: the help is printed without colors.
.SH FILES
Configuration layers, read in this order, each overriding the ones before:
.TP
.I <repository>/config/defaults.sh
fzx's defaults.
.TP
.I <module>/config.sh
A module's own defaults: its keys, colors and caching.
.TP
.I ~/.config/fzx/config.sh
Your settings, for every module.
.TP
.I ~/.config/fzx/theme.sh
The colors \fBcolors:theme\fR saves.
.TP
.I ~/.config/fzx/modules/<module>/config.sh
Your settings for one module; modules of your own go in \fI~/.config/fzx/modules\fR too.
.PP
\fBfzx config \-m\fR \fImodule\fR prints the layers as they resolve.
.SH SEE ALSO
.BR fzf (1),
.BR tmux (1)
EOF
}

#!/usr/bin/env bash
# nvim: the Neovim servers running here and the tmux panes they are in (lib/go.sh, the nvim module).

# fzx::nvim_servers: "PID<tab>SOCKET" per nvim listening on a Unix socket. From ss, whatever the socket is called
# (nvim --listen): the first one the process opened, as plugins open more (fzf-lua). Then nvim's default names,
# $XDG_RUNTIME_DIR/nvim.PID.N, for a machine without ss; those can be left over from a process that is gone.
fzx::nvim_servers() {
  local sock pid
  {
    if command -v ss > /dev/null; then
      command ss -lxpH 2> /dev/null | awk '
        {
          line = $0
          if (!sub(/^u_[a-z]+ +LISTEN +[0-9]+ +[0-9]+ +/, "", line) || line !~ /^\//) next
          if (!match(line, / +[0-9]+ +\* +[0-9]+ +users:/)) next
          path = substr(line, 1, RSTART - 1)
          rest = substr(line, RSTART + RLENGTH)
          while (match(rest, /"nvim",pid=[0-9]+,fd=[0-9]+/)) {
            split(substr(rest, RSTART, RLENGTH), f, /[=,]/)
            pid = f[3]; fd = f[5] + 0
            if (!(pid in low) || fd < low[pid]) { low[pid] = fd; sock[pid] = path }
            rest = substr(rest, RSTART + RLENGTH)
          }
        }
        END { for (pid in sock) print pid "\t" sock[pid] }'
    fi
    for sock in "${XDG_RUNTIME_DIR:-/nonexistent}"/nvim.*.* "${TMPDIR:-/tmp}/nvim.${USER:-}"/*/nvim.*.*; do
      [[ -S "$sock" ]] || continue
      pid="${sock##*/nvim.}"
      pid="${pid%%.*}"
      [[ "$pid" =~ ^[0-9]+$ ]] && printf '%s\t%s\n' "$pid" "$sock"
    done
  } | awk -F'\t' '!($1 in seen) { seen[$1] = 1; print }'
}

# fzx::nvim_panes: the running servers, each with its tmux pane. Stdin: tmux list-panes lines, "PANE_ID PANE_PID REST".
# Stdout: "PID<tab>SOCKET<tab>STOPPED<tab>N<tab>PANE LINE": the server's process up through its parents to a pane's;
# STOPPED 1 when it or one of them is suspended (ctrl-z): not on screen, and it does not answer. N is the pane's place
# in the input. One in no pane (a popup, another terminal) has N 0 and no pane line.
fzx::nvim_panes() {
  {
    sed 's/^/W /'
    fzx::nvim_servers | sed 's/^/S\t/'
    ps -e -o pid=,ppid=,stat= | sed 's/^ */T /'
  } | awk '
    $1 == "W" { if ($3 == "") next; n++; pane[$3] = n; line[n] = substr($0, 3); next }
    $1 == "S" { split($0, f, "\t"); s[f[2]] = f[3]; next }
    $1 == "T" { par[$2] = $3; if ($4 ~ /^T/) stopped[$2] = 1; next }
    END {
      for (p in s) {
        if (!(p in par)) continue
        q = p; at = 0; st = 0
        for (k = 0; k < 64 && q != "" && q > 1; k++) {
          if (q in stopped) st = 1
          if (q in pane) { at = pane[q]; break }
          q = par[q]
        }
        print p "\t" s[p] "\t" st "\t" at "\t" (at ? line[at] : "")
      }
    }'
}

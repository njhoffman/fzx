#!/usr/bin/env bash
# capture source: text pulled out of a tmux pane. Rows are "text<TAB>display<TAB>y<TAB>pane": the text is what enter
# prints and paste sends, the display puts where it was in front ("vis" on the screen, "↑N" lines above it,
# "↓N" below it when copy mode has scrolled up), y is its tmux line (0 the screen's top, negative in the
# scrollback) for the preview. Order: the screen first, newest line first, then the scrollback nearest
# first; a value found more than once keeps its nearest place.
# Mode from $FZX_MODE: lines, urls, paths, words, hashes, ips, quoted, commands, emails, remotes, or a name in
# FZX_CAPTURE_PATTERNS. Toggle visible: the screen only.
# The pane: --pane %N (the one fzx was opened from), or the one alt-. / alt-, moved to (state/capture_pane).
# Mode fingers: what tmux-fingers would hint, every match with its pattern (`tmux-fingers matches`); its rows add
# "<TAB>up<TAB>column<TAB>length", the match's place for `tmux-fingers show-match`.
# state/capture_scope (alt-s): pane, or every pane of the window or session, that pane first, each row with its pane.
# Under fzx the origin pane is read before fzf starts (state/capture_snapshot), which may draw over it; again on a
# reload when fzf does not.

declare -gA FZX_CAPTURE_PATTERNS

# capture::args [--pane %N] [--]: the origin pane into CAPTURE_ORIGIN, the pane to read into CAPTURE_PANE
capture::args() {
  # a popup is a pane of its own in tmux 3.9: the one it was opened from comes first
  declare -g CAPTURE_ORIGIN="${FZX_ORIGIN_PANE:-${FZX_TMUX_PANE:-${TMUX_PANE:-}}}" CAPTURE_PANE=""
  while (($#)); do
    case "$1" in
      --pane)
        [[ "${2:-}" =~ ^%[0-9]+$ ]] || {
          printf 'capture: --pane needs a pane id (%%N)\n' >&2
          return 2
        }
        CAPTURE_ORIGIN="$2"
        shift 2
        ;;
      --) shift; break ;;
      *) printf 'capture: unknown argument: %s\n' "$1" >&2; return 2 ;;
    esac
  done
  [[ -n "$CAPTURE_ORIGIN" ]] || CAPTURE_ORIGIN="$(command tmux display-message -p '#{pane_id}' 2> /dev/null)"
  [[ -n "$CAPTURE_ORIGIN" ]] || { printf 'capture: not in tmux and no --pane\n' >&2; return 2; }
  # under fzx the pane alt-. / alt-, chose, while it still exists
  [[ -n "${FZX_SESSION_DIR:-}" ]] && declare -F fzx::require > /dev/null && fzx::require session
  if declare -F fzx::state_get > /dev/null && [[ -n "${FZX_SESSION_DIR:-}" ]] &&
    fzx::state_get capture_pane CAPTURE_PANE 2> /dev/null && [[ -n "$CAPTURE_PANE" ]] &&
    command tmux display-message -p -t "$CAPTURE_PANE" '' > /dev/null 2>&1; then
    :
  else
    CAPTURE_PANE="$CAPTURE_ORIGIN"
  fi
}

# capture::scope <var>: pane, window or session: what alt-s chose
capture::scope() {
  local __s=""
  [[ -n "${FZX_SESSION_DIR:-}" ]] && declare -F fzx::state_get > /dev/null && { fzx::state_get capture_scope __s 2> /dev/null || __s=""; }
  [[ "$__s" == window || "$__s" == session ]] || __s=pane
  printf -v "$1" '%s' "$__s"
}

# capture::panes: the panes to read as "id<TAB>label", CAPTURE_PANE first, then its window's, then its session's. The
# pane fzf itself runs in (a split or a float fzx opened) is left out
capture::panes() {
  local scope opts=() own=""
  capture::scope scope
  [[ "$scope" == pane ]] && { printf '%s\t\n' "$CAPTURE_PANE"; return; }
  [[ "$scope" == session ]] && opts=(-s)
  [[ -n "${FZX_TMUX_PANE:-}" && "${TMUX_PANE:-}" != "$FZX_TMUX_PANE" ]] && own="${TMUX_PANE:-}"
  command tmux list-panes "${opts[@]}" -t "$CAPTURE_PANE" -F $'#{pane_id}\t#{window_index}.#{pane_index} #{pane_current_command}\t#{window_id}' |
    awk -F'\t' -v first="$CAPTURE_PANE" -v own="$own" '
      $1 == own && $1 != first { next }
      { n++; id[n] = $1; label[n] = $2; win[n] = $3; if ($1 == first) w = $3 }
      END {
        for (i = 1; i <= n; i++) if (id[i] == first) print id[i] "\t" label[i]
        for (i = 1; i <= n; i++) if (id[i] != first && win[i] == w) print id[i] "\t" label[i]
        for (i = 1; i <= n; i++) if (win[i] != w) print id[i] "\t" label[i]
      }'
}

# capture::geometry <pane>: "height scroll history" into CAPTURE_HEIGHT, CAPTURE_SCROLL (copy mode's lines
# scrolled up, 0 otherwise) and CAPTURE_HISTORY (lines in the scrollback)
capture::geometry() {
  local h s y
  # ":"-separated: scroll_position is empty outside copy mode, which a space-split read would swallow
  IFS=: read -r h s y < <(command tmux display-message -p -t "$1" '#{pane_height}:#{scroll_position}:#{history_size}')
  [[ "$h" =~ ^[0-9]+$ ]] || h=24
  [[ "$s" =~ ^[0-9]+$ ]] || s=0
  [[ "$y" =~ ^[0-9]+$ ]] || y=0
  declare -g CAPTURE_HEIGHT="$h" CAPTURE_SCROLL="$s" CAPTURE_HISTORY="$y"
}

# capture::lines <pane>: "y<TAB>where<TAB>text" per line, in the order rows are listed: the screen (the
# copy-mode view when scrolled) newest first, the scrollback above it nearest first, then what is below
# the view. Wrapped lines are joined (-J), so a long line counts once, at its last row.
capture::lines() {
  local pane="$1" top bottom above="" limit="${FZX_CAPTURE_LINES:-}"
  capture::geometry "$pane"
  top=$((-CAPTURE_SCROLL)) bottom=$((CAPTURE_HEIGHT - 1 - CAPTURE_SCROLL))
  # the screen: y from its last line up
  command tmux capture-pane -p -J -t "$pane" -S "$top" -E "$bottom" |
    awk -v y="$bottom" '{ l[NR] = $0 } END { for (i = NR; i >= 1; i--) printf "%d\tvis\t%s\n", y - (NR - i), l[i] }'
  [[ " ${FZX_TOGGLES:-} " == *" visible "* ]] && return 0
  # the scrollback above the screen, nearest first; FZX_CAPTURE_LINES bounds how far up
  if ((CAPTURE_HISTORY + top > 0)); then
    above="-"
    [[ "$limit" =~ ^[1-9][0-9]*$ ]] && above=$((top - limit))
    command tmux capture-pane -p -J -t "$pane" -S "$above" -E "$((top - 1))" |
      awk -v y="$((top - 1))" '{ l[NR] = $0 } END { for (i = NR; i >= 1; i--) { d = NR - i; printf "%d\t%s\t%s\n", y - d, "↑" (d + 1), l[i] } }'
  fi
  # below the copy-mode view: nearest first
  if ((CAPTURE_SCROLL > 0)); then
    command tmux capture-pane -p -J -t "$pane" -S "$((bottom + 1))" -E "$((CAPTURE_HEIGHT - 1))" |
      awk -v y="$((bottom + 1))" '{ printf "%d\t%s\t%s\n", y + NR - 1, "↓" NR, $0 }'
  fi
}

# capture::snapshot_file <var>: the session's snapshot of the origin pane (empty outside a session)
capture::snapshot_file() {
  printf -v "$1" '%s' "${FZX_SESSION_DIR:+$FZX_SESSION_DIR/state/capture_snapshot}"
}

# capture::snapshot [again]: under fzx, capture::lines of the origin pane before fzf starts (capture::opts), once
# per session: run inline, fzf draws over that very pane, and reading it afterwards would capture fzf. again: anew,
# when fzf is elsewhere (a popup, a split, a float: the pane is as it was, or has moved on)
capture::snapshot() {
  local file
  capture::snapshot_file file
  [[ -n "$file" ]] || return 0
  if [[ -f "$file" ]]; then
    [[ "${1:-}" == again ]] && ! capture::_inline || return 0
  fi
  mkdir -p -- "${file%/*}"
  local tmp
  fzx::mktemp tmp || return 1
  (FZX_TOGGLES="" capture::lines "$CAPTURE_ORIGIN") > "$tmp" && mv -f -- "$tmp" "$file"
}

# capture::_inline: fzf draws over the origin pane itself: this is that pane (TMUX_PANE), and neither fzf's own
# popup (it keeps the variable) nor the tmux popup fzx was opened in (FZX_ORIGIN_PANE) holds it
capture::_inline() {
  local root="" place=""
  [[ -z "${TMUX_PANE:-}" || "$TMUX_PANE" == "$CAPTURE_ORIGIN" ]] || return 1
  [[ -z "${FZX_ORIGIN_PANE:-}" ]] || return 1
  fzx::meta_get root root 2> /dev/null || root="$FZX_SESSION"
  fzx::_kv_get "$FZX_SESSIONS_DIR/$root/state/placement" place 2> /dev/null || place=inline
  [[ "$place" == inline ]]
}

# capture::read <pane>: capture::lines, from the snapshot for the origin pane when there is one; the
# visible toggle keeps the screen's lines. Another pane's are kept as they were read (capture::pane_file), for the preview
capture::read() {
  local file tmp
  capture::snapshot_file file
  if [[ "$1" == "$CAPTURE_ORIGIN" && -n "$file" && -f "$file" ]]; then
    if [[ " ${FZX_TOGGLES:-} " == *" visible "* ]]; then awk -F'\t' '$2 == "vis"' "$file"; else command cat -- "$file"; fi
  else
    capture::pane_file "$1" file
    if [[ -n "$file" ]] && mkdir -p -- "${file%/*}" && fzx::mktemp tmp; then
      capture::lines "$1" | fzx::tee "$tmp"
      mv -f -- "$tmp" "$file"
    else
      capture::lines "$1"
    fi
  fi
}

# capture::pane_file <pane> <var>: where the session keeps the lines the list read of a pane (empty outside one)
capture::pane_file() { printf -v "$2" '%s' "${FZX_SESSION_DIR:+$FZX_SESSION_DIR/capture/${1#%}}"; }

# capture::extract <mode>: "y<TAB>where<TAB>text" lines -> "value<TAB>where<TAB>y" per value, the first
# (nearest) place of each. Plain text only: nothing is run or pasted. ips: IPv4, then IPv6 (see ipv6()).
capture::extract() {
  # a regex goes through the environment: -v would take its backslashes
  CAPTURE_ERE="${FZX_CAPTURE_PATTERNS[$1]:-}" CAPTURE_PROMPT="${FZX_CAPTURE_PROMPT:-}" awk -F'\t' -v kind="$1" '
    BEGIN { ere = ENVIRON["CAPTURE_ERE"]; prompt = ENVIRON["CAPTURE_PROMPT"] }
    function emit(s) { if (!seen[s]++) print s "\t" where "\t" y }
    # url_end(s): a URL without the punctuation after it; a closing bracket stays when its opening one is in the URL
    function url_end(s,   c, o, a, b) {
      while (s != "") {
        c = substr(s, length(s))
        if (c ~ /[.,;!?]/) { s = substr(s, 1, length(s) - 1); continue }
        o = c == ")" ? "(" : c == "]" ? "[" : c == "}" ? "{" : ""
        if (o == "") break
        a = split(s, parts, "[" o "]"); b = split(s, parts, c == "]" ? "\\]" : "[" c "]")
        if (b <= a) break
        s = substr(s, 1, length(s) - 1)
      }
      return s
    }
    # ipv6(s): s is an IPv6 address: one "::" at most, 1-4 hex digits a group, a dotted IPv4 last counts
    # as two; 8 groups without "::", fewer with it; a digit somewhere, which keeps "::" alone and code
    # such as "a::b" out
    function ipv6(s,   n, g, i, groups, dbl, v4, p) {
      if (s !~ /[0-9]/ || s ~ /:::/) return 0
      dbl = gsub(/::/, "::", s)
      if (dbl > 1) return 0
      if (!dbl && (s ~ /^:/ || s ~ /:$/)) return 0
      if (dbl && (s ~ /^:[^:]/ || s ~ /[^:]:$/)) return 0
      n = split(s, g, ":"); groups = 0
      for (i = 1; i <= n; i++) {
        if (g[i] == "") continue
        if (i == n && g[i] ~ /\./) {
          if (g[i] !~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/) return 0
          split(g[i], v4, "."); for (p = 1; p <= 4; p++) if (v4[p] > 255) return 0
          groups += 2; continue
        }
        if (g[i] !~ /^[[:xdigit:]][[:xdigit:]]?[[:xdigit:]]?[[:xdigit:]]?$/) return 0
        groups++
      }
      return dbl ? groups <= 7 : groups == 8
    }
    {
      y = $1; where = $2; t = $0; sub(/^[^\t]*\t[^\t]*\t/, "", t)
      if (kind == "lines") { gsub(/\t/, "    ", t); if (t ~ /[^ ]/) emit(t); next }
      if (kind == "urls") {
        while (match(t, /(https?|ftp|file):\/\/[^[:space:]<>"\047]+/)) {
          s = substr(t, RSTART, RLENGTH); t = substr(t, RSTART + RLENGTH)
          emit(url_end(s))
        }
        next
      }
      if (kind == "paths") {
        n = split(t, w, /[ \t]+/)
        for (i = 1; i <= n; i++) {
          s = w[i]
          if (s ~ /:\/\//) continue
          sub(/^[\047"(<\[]+/, "", s); sub(/[\047")>\],;]+$/, "", s)
          if ((s ~ /\// || s ~ /^[[:alnum:]_-]+\.[[:alnum:]_.-]+(:[0-9]+)*$/) && s ~ /^[~./[:alnum:]_-]/) emit(s)
        }
        next
      }
      if (kind == "quoted") {
        # a quote opens after a blank or punctuation and closes before one: the apostrophe of a word is neither
        while (match(t, /"[^"]+"|\047[^\047]+\047|`[^`]+`/)) {
          s = substr(t, RSTART + 1, RLENGTH - 2); before = RSTART > 1 ? substr(t, RSTART - 1, 1) : ""
          after = substr(t, RSTART + RLENGTH, 1)
          if (before ~ /[[:alnum:]]/ || (after ~ /[[:alnum:]]/)) { t = substr(t, RSTART + 1); continue }
          t = substr(t, RSTART + RLENGTH)
          if (s ~ /[^ ]/) emit(s)
        }
        next
      }
      if (kind == "commands") {
        if (prompt == "" || !match(t, prompt) || RSTART != 1) next
        s = substr(t, RLENGTH + 1); sub(/   .*/, "", s); sub(/ +$/, "", s)
        if (s != "") emit(s)
        next
      }
      if (kind == "emails") {
        while (match(t, /[[:alnum:]._%+-]+@[[:alnum:]-]+(\.[[:alnum:]-]+)*\.[[:alpha:]][[:alpha:]]+/)) {
          s = substr(t, RSTART, RLENGTH); t = substr(t, RSTART + RLENGTH)
          # user@host:path and //user@host/path are places, not addresses
          if (t ~ /^(:[^ ]|\/)/) continue
          emit(s)
        }
        next
      }
      if (kind == "remotes") {
        n = split(t, w, /[ \t]+/)
        for (i = 1; i <= n; i++) {
          s = w[i]; url = i < n && w[i + 1] ~ /^\((fetch|push)\)/
          sub(/^[\047"(<\[]+/, "", s); sub(/[\047")>\],;.]+$/, "", s)
          if (s ~ /^(git|ssh|git\+ssh):\/\/[^ ]+/ || s ~ /^https?:\/\/[^ ]+\.git$/ || s ~ /^git@[[:alnum:]._-]+:[^ ]+/ ||
            s ~ /^[[:alnum:]._-]+@[[:alnum:]._-]+:[^ ]+\.git$/ || (url && s ~ /[:\/]/)) emit(s)
        }
        next
      }
      if (ere != "") {
        while (match(t, ere) && RLENGTH > 0) { s = substr(t, RSTART, RLENGTH); t = substr(t, RSTART + RLENGTH); gsub(/\t/, " ", s); emit(s) }
        next
      }
      pattern = kind == "words" ? "[[:alnum:]_]+([.-][[:alnum:]_]+)*" : kind == "hashes" ? "[[:xdigit:]]+" : "[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+"
      while (match(t, pattern)) {
        s = substr(t, RSTART, RLENGTH); t = substr(t, RSTART + RLENGTH)
        if (kind == "hashes" && (length(s) < 7 || length(s) > 64 || s !~ /[a-fA-F]/)) continue
        if (kind == "ips") {
          split(s, parts, "."); ok = 1
          for (i = 1; i <= 4; i++) if (parts[i] > 255) ok = 0
          if (!ok) continue
        }
        emit(s)
      }
      if (kind == "ips") {
        # IPv6: runs of hex digits, colons and dots that touch no word character, with a %zone and a
        # /prefix kept; brackets ([::1]:8080) and sentence ends fall outside the run
        t = $0; sub(/^[^\t]*\t[^\t]*\t/, "", t)
        while (match(t, /[[:xdigit:]:.]*:[[:xdigit:]:.]*/)) {
          s = substr(t, RSTART, RLENGTH); before = substr(t, RSTART - 1, 1); t = substr(t, RSTART + RLENGTH)
          if (before ~ /[[:alnum:]_]/) continue
          sub(/\.+$/, "", s)
          if (s ~ /[^:]:$/) sub(/:$/, "", s)
          else if (t ~ /^[[:alnum:]_]/) continue
          if (!ipv6(s)) continue
          if (match(t, /^%[[:alnum:]_.-]+/)) { s = s substr(t, 1, RLENGTH); t = substr(t, RLENGTH + 1) }
          if (match(t, /^\/[0-9][0-9]?[0-9]?/) && substr(t, 2, RLENGTH - 1) + 0 <= 128 && substr(t, RLENGTH + 1, 1) !~ /[[:alnum:]_]/) {
            s = s substr(t, 1, RLENGTH); t = substr(t, RLENGTH + 1)
          }
          emit(s)
        }
      }
    }'
}

# capture::fingers_cmd <var>: the tmux-fingers that lists matches (2.11.0): FZX_CAPTURE_FINGERS_CMD, else the
# one this tmux runs (its option @fingers-cli, a quoted path), else the one in $PATH; fails without one
capture::fingers_cmd() {
  local _c="${FZX_CAPTURE_FINGERS_CMD:-}"
  [[ -n "$_c" ]] || _c="$(command tmux show-options -gqv @fingers-cli 2> /dev/null)"
  [[ "$_c" == \'*\' ]] && _c="${_c:1:-1}"
  _c="$(command -v -- "${_c:-tmux-fingers}")" || return 1
  command grep -qw matches <<< "$("$_c" 2> /dev/null)" || return 1
  printf -v "$1" '%s' "$_c"
}

# capture::fingers [--pane %N] [--]: the fingers mode's rows, the lowest match first
capture::fingers() {
  local cmd pane label vis off dim rst=$'\e[0m'
  capture::args "$@" || return
  capture::fingers_cmd cmd || { printf 'capture: fingers needs tmux-fingers 2.11.0 (FZX_CAPTURE_FINGERS_CMD)\n' >&2; return 2; }
  vis=$'\e['"${FZX_COLORS[capture_visible]:-38;5;81}m" off=$'\e['"${FZX_COLORS[capture_offscreen]:-38;5;244}m"
  dim=$'\e['"${FZX_COLORS[capture_pattern]:-38;5;176}m"
  [[ -n "${NO_COLOR:+x}" ]] && vis="" off="" dim="" rst=""
  capture::follow_start
  while IFS=$'\t' read -r pane label; do
    capture::geometry "$pane"
    "$cmd" matches "$pane" | PANE_LABEL="$label" awk -F'\t' -v OFS='\t' -v pane="$pane" -v h="$CAPTURE_HEIGHT" -v s="$CAPTURE_SCROLL" \
      -v only="$([[ " ${FZX_TOGGLES:-} " == *" visible "* ]] && echo 1)" -v vis="$vis" -v off="$off" -v dim="$dim" -v rst="$rst" '
      {
        y = h - 1 - $1; on = y >= -s && y <= h - 1 - s
        if (only && !on) next
        w = "↑" $4; pad = 6 - length($4)
        l = ENVIRON["PANE_LABEL"] == "" ? "" : sprintf("%-12.12s  ", ENVIRON["PANE_LABEL"])
        print $6, (on ? vis : off) w sprintf("%" (pad > 0 ? pad : 0) "s", "") rst dim sprintf("%-14.14s", $5) rst "  " l $6, y, pane, $1, $2, $3
      }'
  done < <(capture::panes)
}

# capture::_follows: the fzf on screen leaves the pane it lists in view: the split the fingers mode opens
# (FZX_CAPTURE_SPLIT), or a split or float of fzx's own
capture::_follows() {
  local root="" place=""
  [[ -n "${FZX_CAPTURE_SPLIT:-}" ]] && return 0
  fzx::meta_get root root 2> /dev/null || root="$FZX_SESSION"
  fzx::_kv_get "$FZX_SESSIONS_DIR/$root/state/placement" place 2> /dev/null || return 1
  [[ "$place" == split:* || "$place" == float || "$place" == float:* ]]
}

# capture::follow_start: in a session, the job that shows the focused match in its pane (capture::follow), in a
# process group of its own recorded in state/bg_pgid, which leaving the screen ends (fzx::bg_stop)
capture::follow_start() {
  [[ -n "${FZX_SESSION_DIR:-}" && -d "$FZX_SESSION_DIR/state" ]] || return 0
  fzx::require session
  capture::_follows || return 0
  fzx::bg_alive "$FZX_SESSION_DIR" && return 0
  setsid "$FZX_BIN" _cb transform follow < /dev/null > /dev/null 2>&1 &
  printf '%s' "$!" > "$FZX_SESSION_DIR/state/bg_pgid"
  # out of the job table: a bare wait in a subshell of this one would spin on it (bash 5.3)
  disown
}

# capture::follow: until the session goes or this is stopped, show the match that the list writes into
# state/capture_focus ("pane up column length", on focus). Only the last one counts, so moving fast skips those
# in between. A pane that was not in copy mode leaves it at the end
capture::follow() {
  local dir="$FZX_SESSION_DIR/state" cmd last="" want pane up column length mode nap
  capture::fingers_cmd cmd || return
  declare -gA CAPTURE_ENTERED=()
  trap 'capture::follow_end; exit 0' TERM HUP INT
  exec {nap}<> <(:)
  while [[ -d "$dir" ]]; do
    read -rt 0.08 -u "$nap" _ || :
    want=""
    [[ -f "$dir/capture_focus" ]] && { read -r want < "$dir/capture_focus"; } 2> /dev/null
    [[ "$want" != "$last" && "$want" =~ ^%[0-9]+\ [0-9]+\ [0-9]+\ [0-9]+$ ]] || continue
    last="$want"
    read -r pane up column length <<< "$want"
    if [[ -z "${CAPTURE_ENTERED[$pane]:-}" ]]; then
      mode="$(command tmux display-message -p -t "$pane" '#{pane_in_mode}' 2> /dev/null)" || continue
      CAPTURE_ENTERED[$pane]="$mode"
    fi
    "$cmd" show-match "$pane" "$up" "$column" "$length"
  done
  capture::follow_end
}

capture::follow_end() {
  local pane
  for pane in "${!CAPTURE_ENTERED[@]}"; do
    if [[ "${CAPTURE_ENTERED[$pane]}" == 0 ]]; then
      command tmux send-keys -t "$pane" -X cancel 2> /dev/null
    else
      command tmux send-keys -t "$pane" -X clear-selection 2> /dev/null
    fi
  done
  CAPTURE_ENTERED=()
}

# capture::source [--pane %N] [--]
capture::source() {
  local mode="${FZX_MODE:-lines}" vis off rst=$'\e[0m'
  case "$mode" in
    fingers)
      capture::fingers "$@" | fzx::or_note 1 "$(capture::_empty fingers)"
      return "${PIPESTATUS[0]}"
      ;;
    lines | urls | paths | words | hashes | ips | quoted | commands | emails | remotes) ;;
    *) [[ -n "${FZX_CAPTURE_PATTERNS[$mode]:-}" ]] || { printf 'capture: unknown mode: %s\n' "$mode" >&2; return 2; } ;;
  esac
  capture::args "$@" || return
  vis=$'\e['"${FZX_COLORS[capture_visible]:-38;5;81}m" off=$'\e['"${FZX_COLORS[capture_offscreen]:-38;5;244}m"
  [[ -n "${NO_COLOR:+x}" ]] && vis="" off="" rst=""
  capture::snapshot again
  # the values of each pane, the first place of each kept: a value in two panes is listed where it was nearest
  local pane label
  while IFS=$'\t' read -r pane label; do
    capture::read "$pane" | capture::extract "$mode" | PANE_LABEL="$label" awk -v pane="$pane" '{ print $0 "\t" pane "\t" ENVIRON["PANE_LABEL"] }'
  done < <(capture::panes) |
    awk -F'\t' -v vis="$vis" -v off="$off" -v rst="$rst" '
      seen[$1]++ { next }
      # padded by hand: the arrow is one cell but several bytes, which some awks and locales count
      { w = $2; n = w; gsub(/↑|↓/, "x", n); pad = 6 - length(n); if (pad < 0) pad = 0
        l = $5 == "" ? "" : sprintf("  %-12.12s", $5)
        printf "%s\t%s%" (pad ? pad : "") "s%s%s%s  %s\t%s\t%s\n", $1, ($2 == "vis" ? vis : off), "", w, l, rst, $1, $3, $4 }' |
    # what fzf counts and the terminal draws differently goes from the shown value only: the value copied is the pane's
    fzx::glyphs_plain 2 | fzx::or_note 1 "$(capture::_empty "$mode")"
}

# capture::_empty <mode>: why the mode found nothing (outside tmux there are no panes to read)
capture::_empty() {
  local scope
  if [[ -z "${TMUX:-}${CAPTURE_PANE:-}" ]]; then
    printf 'not in tmux: capture reads the panes of the tmux window (or session) it was opened from\n'
    return
  fi
  capture::scope scope
  printf 'no %s in the %s\n' "$([[ "$1" == fingers ]] && echo hints || echo "$1")" \
    "$([[ "$scope" == pane ]] && echo "pane's scrollback" || echo "${scope}'s panes")"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" capture
  capture::source "$@"
}

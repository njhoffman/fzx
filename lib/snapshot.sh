#!/usr/bin/env bash
# snapshot: one history entry per session tree, of the last screen left that is not a menu, to open it again
# (fzx:history, `fzx --resume` with no session). A screen opened from an entry shows its place in the header
# (3/15), steps to the older and newer entries, and saves back into its entry.
#
# While fzf runs, the keys that leave a screen (enter, escape, print, the action keys, the actions menu and menu
# keys) first copy what fzf knows of the screen into its session's snap/ directory, in the shell fzf starts:
#   sel  the selected lines ({+f}: the current one when none are), n their count (FZF_SELECT_COUNT)
#   cur  the line under the cursor ({f}), q the query, at the time (ms)
# When the tree ends (the owner's exit), fzx::snap_save writes the newest of its screens' snapshots, with the
# screen's module, mode, arguments, directory and state (toggles, sort, scope, layout, placement, ...), to
# $FZX_STATE_DIR/snapshots/<root sid>/, and keeps the newest FZX_SNAPSHOT_MAX.
#
# A private screen (FZX_LOG_ARGS=0: clipboard, notifications, kdeconnect) is kept without its rows and query: nothing of
# what it showed outlives it.
#
# A screen opened from an entry (fzx::snap_apply) gets that state, and its first load moves the cursor and the
# selection back onto the same items (fzx::snap_restore), found by the module's id fields (FZX_ID_NTH), else by
# the whole line.

FZX_SNAPSHOT_DIR="${FZX_SNAPSHOT_DIR:-$FZX_STATE_DIR/snapshots}"
# the key-value files of sessions and entries (fzx::_kv_get)
fzx::require session

# fzx::snap_on <module>: snapshots are taken on this screen: under a session, FZX_SNAPSHOTS not 0, and the
# module not one of FZX_SNAPSHOT_SKIP (the menus, and the lists of fzx's own state)
fzx::snap_on() {
  [[ "${FZX_SNAPSHOTS:-1}" != 0 ]] && fzx::in_session && [[ -n "${FZX_SESSION_DIR:-}" ]] || return 1
  [[ " ${FZX_SNAPSHOT_SKIP[*]:-menu actions fzx sessions} " != *" $1 "* ]]
}

# fzx::snap_copy <session dir> <var>: the fzf action that copies what fzf knows of the screen into its snap/
fzx::snap_copy() {
  local _sc_dir _sc
  printf -v _sc_dir '%q' "$1/snap"
  # the shell fzf starts runs it: placeholders come quoted
  _sc="execute-silent(d=$_sc_dir; cp -- {+f} \$d/sel 2> /dev/null; cp -- {f} \$d/cur 2> /dev/null; printf %s {q} > \$d/q;"
  _sc+=" printf %s \"\${FZF_SELECT_COUNT:-0}\" > \$d/n; date +%s%3N > \$d/at)+"
  printf -v "$2" '%s' "$_sc"
}

# fzx::snap_marks: as a screen is left for another of its tree, or started again somewhere else (fzx::nav): whether rows
# are marked, for it to mark them again when it is back (state/marks, the mode they are of). Only with a copy made by the
# same key press: the key of an older one left other marks. Items that span lines cannot be told apart in the copy
fzx::snap_marks() {
  local at="" n="" read0="" mode="" now="${EPOCHREALTIME/[.,]/}"
  rm -f -- "$FZX_SESSION_DIR/state/marks"
  [[ "${FZF_SELECT_COUNT:-0}" =~ ^[1-9][0-9]*$ ]] || return 0
  fzx::_kv_get "$FZX_SESSION_DIR/snap/at" at 2> /dev/null && at="${at%$'\n'}" && [[ "$at" =~ ^[0-9]+$ ]] || return 0
  ((${now:0:-3} - at < 3000)) || return 0
  fzx::_kv_get "$FZX_SESSION_DIR/snap/n" n 2> /dev/null && [[ "$n" == "$FZF_SELECT_COUNT" ]] || return 0
  fzx::meta_get read0 read0 2> /dev/null || :
  [[ "$read0" != 1 ]] || return 0
  fzx::state_get mode mode 2> /dev/null || :
  fzx::state_set marks "$mode"
}

# fzx::snap_binds <module>: FZX_OPTS's bindings of the keys that leave the screen, each with the copy first; an
# enter nothing bound gets accept so. The screen's id fields go to meta/id_nth for the entry.
fzx::snap_binds() {
  local module="$1" dir pre i o key keys=() id="" have_enter=0 _k _n _key _d _f _ks
  fzx::snap_on "$module" || return 0
  dir="$FZX_SESSION_DIR/snap"
  mkdir -p -- "$dir" || return 0
  fzx::id_nth id
  fzx::meta_set id_nth "$id"
  fzx::snap_copy "$FZX_SESSION_DIR" pre
  keys=(enter)
  # each of these may be a comma list (FZX_KEYS[escape]="esc,ctrl-g")
  for _k in "${FZX_KEYS[escape]:-esc}" "${FZX_KEYS[print]:-}" "${FZX_KEYS[actions]:-}" "${FZX_KEYS[menu]:-}" \
    "${FZX_KEYS[popout]:-}" "${FZX_KEYS[popup_toggle]:-}" "${FZX_KEYS[history]:-}" "${FZX_KEYS[history_older]:-}" "${FZX_KEYS[history_newer]:-}"; do
    [[ -n "$_k" ]] || continue
    fzx::split_keys "$_k" _ks
    keys+=("${_ks[@]}")
  done
  while IFS=$'\t' read -r _k _n _key _d _f; do
    [[ -n "$_key" && "$_key" != - ]] || continue
    fzx::split_keys "$_key" _ks
    keys+=("${_ks[@]}")
  done < <(fzx::comp_rows action 2> /dev/null)
  for ((i = 0; i < ${#FZX_OPTS[@]}; i++)); do
    [[ "${FZX_OPTS[i]}" == --bind && $((i + 1)) -lt ${#FZX_OPTS[@]} ]] || continue
    o="${FZX_OPTS[i + 1]}"
    key="${o%%:*}"
    [[ -n "$key" && " ${keys[*]} " == *" $key "* && "$o" == "$key":* ]] || continue
    [[ "$key" == enter ]] && have_enter=1
    o="${o#"$key":}"
    # untrack-current stays first: while fzf waits for a tracked item it runs little else (fzx::reload_action)
    if [[ "$o" == untrack-current+* ]]; then
      FZX_OPTS[i + 1]="$key:untrack-current+$pre${o#untrack-current+}"
    else
      FZX_OPTS[i + 1]="$key:$pre$o"
    fi
  done
  ((have_enter)) || FZX_OPTS+=(--bind "enter:${pre}accept")
}

# fzx::snap_save <root sid>: the tree's newest screen snapshot (a screen that is not a menu, whose snap/ has a
# time) into $FZX_SNAPSHOT_DIR/<root>/; none taken leaves an earlier entry of the tree as it is. A screen opened
# from an entry (meta/history_entry) writes back into that entry instead, keeping its time and so its place
# in the history: stepping through the history adds nothing and moves nothing
fzx::snap_save() {
  local root="$1" d sid r best="" best_at=0 at module e
  [[ "${FZX_SNAPSHOTS:-1}" != 0 && -n "$root" ]] || return 0
  for d in "$FZX_SESSIONS_DIR"/*/; do
    d="${d%/}"
    [[ -f "$d/snap/at" ]] || continue
    sid="${d##*/}" r="$sid"
    fzx::_kv_get "$d/meta/root" r || :
    [[ "$r" == "$root" ]] || continue
    fzx::_kv_get "$d/meta/module" module || continue
    [[ " ${FZX_SNAPSHOT_SKIP[*]:-menu actions fzx sessions} " == *" $module "* ]] && continue
    fzx::_kv_get "$d/snap/at" at || continue
    at="${at//[!0-9]/}"
    [[ -n "$at" ]] || continue
    e=""
    if fzx::_kv_get "$d/meta/history_entry" e && [[ -n "$e" && "$e" != */* && -f "$FZX_SNAPSHOT_DIR/$e/at" ]]; then
      local old_at=""
      fzx::_kv_get "$FZX_SNAPSHOT_DIR/$e/at" old_at || old_at="$at"
      fzx::_snap_write "$d" "$e" "$old_at" "$FZX_SNAPSHOT_DIR/$e/state"
      continue
    fi
    ((at > best_at)) && { best="$d" best_at="$at"; }
  done
  [[ -n "$best" ]] || return 0
  # how the tree was shown is its root's
  fzx::_snap_write "$best" "$root" "$best_at" "$FZX_SESSIONS_DIR/$root/state"
}

# fzx::_snap_write <session dir> <entry> <time> <dir with its placement>: the screen's snapshot as the entry
fzx::_snap_write() {
  local best="$1" out="$FZX_SNAPSHOT_DIR/$2" tmp f
  mkdir -p -- "$FZX_SNAPSHOT_DIR" || return 0
  fzx::mktemp tmp -d || return 0
  mkdir -p -- "$tmp/state" || { rm -rf -- "$tmp"; return 0; }
  for f in module module_dir args cwd id_nth; do
    [[ -f "$best/meta/$f" ]] && cp -- "$best/meta/$f" "$tmp/$f"
  done
  if [[ -f "$best/meta/private" ]]; then
    : > "$tmp/private"
    fzx::_snap_scrub "$best"
  else
    for f in sel cur q n; do
      [[ -f "$best/snap/$f" ]] && cp -- "$best/snap/$f" "$tmp/$f"
    done
  fi
  printf '%s' "$3" > "$tmp/at"
  for f in "$best"/state/*; do
    [[ -f "$tmp/private" && "${f##*/}" == query ]] && continue
    [[ -f "$f" ]] && fzx::_snap_keeps "${f##*/}" && cp -- "$f" "$tmp/state/"
  done
  for f in placement popup_geometry; do
    [[ -f "$4/$f" ]] && cp -- "$4/$f" "$tmp/state/"
  done
  rm -rf -- "$out"
  mv -- "$tmp" "$out" || { rm -rf -- "$tmp"; return 0; }
  fzx::log info "snapshot of ${best##*/} saved as $2"
  fzx::snap_prune
}

# fzx::_snap_scrub <session dir>: the rows and queries an older fzx kept of this private module are removed
fzx::_snap_scrub() {
  local module="" m d
  fzx::_kv_get "$1/meta/module" module || return 0
  for d in "$FZX_SNAPSHOT_DIR"/*/; do
    [[ -f "$d/module" && ! -f "$d/private" ]] && fzx::_kv_get "$d/module" m && [[ "$m" == "$module" ]] || continue
    rm -f -- "$d/sel" "$d/cur" "$d/q" "$d/n" "$d/state/query"
    : > "$d/private"
  done
}

# fzx::_snap_keeps <state file>: a screen's state an entry keeps: what the user set (mode, toggles, sort, scope,
# query, layout, the preview, a module's own view); not what only the running screen needs, nor the panes and hooks
# of the tree it ran in (output_*: where enter sends, resize_hook, float_*)
fzx::_snap_keeps() {
  case "$1" in
    bg_pgid | current | fresh | relaunch | adopt | restore | marks | ready | pos | header_row | capture_pane | *_watch | *_pending | *_done | menu_relist | parent_select | \
      output_* | resize_hook | float_* | *.*) return 1 ;;
  esac
  return 0
}

# fzx::snap_prune: the newest FZX_SNAPSHOT_MAX (200) entries stay
fzx::snap_prune() {
  local max="${FZX_SNAPSHOT_MAX:-200}" e entries=()
  [[ "$max" =~ ^[0-9]+$ ]] || max=200
  fzx::snap_entries entries
  ((${#entries[@]} > max)) || return 0
  for e in "${entries[@]:max}"; do rm -rf -- "${FZX_SNAPSHOT_DIR:?}/$e"; done
}

# fzx::snap_entries <var>: the entries' names, newest first
fzx::snap_entries() {
  local -n __se="$1"
  local d at rows=()
  __se=()
  for d in "$FZX_SNAPSHOT_DIR"/*/; do
    d="${d%/}"
    [[ -f "$d/at" && -f "$d/module" ]] || continue
    at=""
    fzx::_kv_get "$d/at" at || continue
    rows+=("$at ${d##*/}")
  done
  ((${#rows[@]})) || return 0
  mapfile -t __se < <(printf '%s\n' "${rows[@]}" | sort -rn | cut -d' ' -f2)
}

# fzx::snap_target <entry> <var>: "module[:mode]" of an entry
fzx::snap_target() {
  local _m _mode=""
  fzx::_kv_get "$FZX_SNAPSHOT_DIR/$1/module" _m || return 1
  fzx::_kv_get "$FZX_SNAPSHOT_DIR/$1/state/mode" _mode || :
  printf -v "$2" '%s' "$_m${_mode:+:$_mode}"
}

# fzx::snap_apply <entry>: the attached session takes the entry's state, and its first load puts the cursor and
# the selection back (state/restore names the entry)
fzx::snap_apply() {
  local e="$FZX_SNAPSHOT_DIR/$1" f
  [[ -d "$e/state" ]] || return 1
  for f in "$e"/state/*; do
    # asked again here: an entry of an older fzx holds more
    [[ -f "$f" ]] || continue
    fzx::_snap_keeps "${f##*/}" || continue
    # placement is the launch's: a list's screen stays where the list is
    [[ "${f##*/}" == placement || "${f##*/}" == popup_geometry ]] && [[ -z "${_FZX_SNAP_PLACEMENT:-}" ]] && continue
    cp -- "$f" "$FZX_SESSION_DIR/state/"
  done
  rm -f -- "$FZX_SESSION_DIR/state/pos"
  fzx::state_set restore "$1"
}

# fzx::snap_restore_bind: a screen with a restore pending, or with marks of this mode, reads its first list for it (load: the transform has
# every matched line, {*f})
fzx::snap_restore_bind() {
  [[ -n "${FZX_SESSION_DIR:-}" ]] || return 0
  if [[ ! -f "$FZX_SESSION_DIR/state/restore" ]]; then
    local mode=""
    fzx::state_get marks mode 2> /dev/null || return 0
    # another mode's ids are other things
    [[ "$mode" == "${FZX_MODE:-}" ]] || { rm -f -- "$FZX_SESSION_DIR/state/marks"; return 0; }
  fi
  FZX_OPTS+=(--bind "load:+transform($(fzx::cb snapshot restore '{*f}'))")
}

# fzx::snap_restore <file of the matched lines>: the actions that select the entry's selected items and move the
# cursor to its current one, by their id fields (meta id_nth of the entry, tab-separated rows) or whole lines;
# once: the pending restore is dropped. Items gone are counted in a footer note. The same for a screen's own marks
# (fzx::snap_marks), whose copy is its snap/; those gone are noted only when the query may be what hides them (an action
# run from the actions menu takes its rows away)
fzx::snap_restore() {
  local list="$1" e="" n=0 acts missing=0 note nth="" why="are no longer in the list"
  if fzx::state_get restore e 2> /dev/null; then
    e="$FZX_SNAPSHOT_DIR/$e"
    fzx::_kv_get "$e/id_nth" nth 2> /dev/null || nth=""
  elif [[ -f "$FZX_SESSION_DIR/state/marks" ]]; then
    e="$FZX_SESSION_DIR/snap" why="are not in this list"
    fzx::meta_get id_nth nth 2> /dev/null || nth=""
  else
    return 0
  fi
  rm -f -- "$FZX_SESSION_DIR/state/restore" "$FZX_SESSION_DIR/state/marks"
  [[ -d "$e" && -f "$list" ]] || return 0
  fzx::_kv_get "$e/n" n || n=0
  [[ "$n" =~ ^[0-9]+$ ]] || n=0
  acts="$(LC_ALL=C.UTF-8 awk -v nth="$nth" -v want_sel="$n" \
    -v selfile="$e/sel" -v curfile="$e/cur" '
    function plain(s) { gsub(/\033\[[0-9;:?]*[A-Za-z]/, "", s); return s }
    # the key a line is known by: its id fields joined (tab fields), else the whole line
    function key(line,   f, n, s, i, j, r, a, b, out) {
      line = plain(line)
      if (nth == "" || index(line, "\t") == 0) return line
      n = split(line, f, "\t"); ns = split(nth, s, ","); out = ""
      for (i = 1; i <= ns; i++) {
        if (s[i] ~ /\.\./) { split(s[i], r, /\.\./); a = r[1] == "" ? 1 : r[1] + 0; b = r[2] == "" ? n : r[2] + 0 }
        else { a = s[i] + 0; b = a }
        if (a < 0) a = n + a + 1
        if (b < 0) b = n + b + 1
        for (j = a; j <= b && j <= n; j++) out = out "\t" f[j]
      }
      return out
    }
    BEGIN {
      if (want_sel > 0) while ((getline l < selfile) > 0) { sel[key(l)] = 1; nsel++ }
      if ((getline l < curfile) > 0) cur = key(l)
    }
    { k = key($0); if (k in sel && !(k in done)) { done[k] = 1; out = out "+pos(" NR ")+select" } if (k == cur && !curpos) curpos = NR }
    END {
      found = 0; for (k in done) found++
      if (curpos) out = out "+pos(" curpos ")"
      printf "%d\t%s", nsel - found, substr(out, 2)
    }' "$list")"
  missing="${acts%%$'\t'*}" acts="${acts#*$'\t'}"
  if [[ "$missing" =~ ^[1-9][0-9]*$ ]] && [[ "$e" != "$FZX_SESSION_DIR/snap" || -n "${FZF_QUERY:-}" ]]; then
    fzx::require callback
    fzx::note_fail "$missing of the selected items $why" note
    acts+="${acts:++}$note"
  fi
  printf '%s' "$acts"
}

# fzx::snap_resume <entry> <dry_run>: open an entry in this terminal as a new tree: its module, mode and arguments
# in its directory and placement, with its state; the calling process becomes the owner (fzx::run_new)
fzx::snap_resume() {
  local e="$FZX_SNAPSHOT_DIR/$1" target cwd="" args=() placement=""
  fzx::snap_target "$1" target || fzx::die 2 "no such history entry: $1"
  fzx::_kv_get "$e/cwd" cwd || :
  [[ -s "$e/args" ]] && mapfile -d '' -t args < "$e/args"
  fzx::_kv_get "$e/state/placement" placement || :
  if [[ -n "$cwd" ]] && ! cd -- "$cwd" 2> /dev/null; then
    printf 'fzx: the directory of the history entry is gone: %s\n' "$cwd" >&2
  fi
  # fzx::run_new applies it once the session exists
  _FZX_SNAP_ENTRY="$1" _FZX_SNAP_PLACEMENT=1
  fzx::log info "resume history entry $1 ($target)"
  fzx::run_new "$target" "$2" 0 "$placement" "${args[@]}"
}

# fzx::snap_position <entry> <var>: its place in the history as fzx:history lists it, "3/15" (1 the newest)
fzx::snap_position() {
  local _sp_entries _sp_i
  fzx::snap_entries _sp_entries
  for ((_sp_i = 0; _sp_i < ${#_sp_entries[@]}; _sp_i++)); do
    [[ "${_sp_entries[_sp_i]}" == "$1" ]] || continue
    printf -v "$2" '%s/%s' "$((_sp_i + 1))" "${#_sp_entries[@]}"
    return 0
  done
  return 1
}

# fzx::snap_mark <entry>: the attached session was opened from the entry: its header shows the place, the step
# keys move through the history, and its snapshot goes back into the entry (fzx::snap_save)
fzx::snap_mark() {
  local _pos=""
  fzx::meta_set history_entry "$1"
  fzx::snap_position "$1" _pos || :
  fzx::meta_set history_pos "$_pos"
}

# fzx::snap_open <entry> [parent sid]: the actions (from a callback) that open the entry as a new screen under
# the parent (default: this screen, so back returns here), in its directory, with its state; its first load
# puts the cursor and the selection back. A bell when the entry or its module is gone, a note when its
# directory is
fzx::snap_open() {
  local e="$1" parent="${2:-$FZX_SESSION}" here="$FZX_SESSION" target cwd="" args=() module mode="" dir child note
  if [[ -z "$e" || "$e" == */* || "$e" == .* ]] || ! fzx::snap_target "$e" target; then printf 'bell'; return 0; fi
  [[ -s "$FZX_SNAPSHOT_DIR/$e/args" ]] && mapfile -d '' -t args < "$FZX_SNAPSHOT_DIR/$e/args"
  fzx::moved target args
  module="${target%%:*}"
  [[ "$target" == *:* ]] && mode="${target#*:}"
  dir="$(fzx::module_find "$module")" || { printf 'bell'; return 0; }
  fzx::_kv_get "$FZX_SNAPSHOT_DIR/$e/cwd" cwd || :
  if [[ -n "$cwd" ]] && ! cd -- "$cwd" 2> /dev/null; then
    fzx::require callback
    fzx::note_fail "its directory is gone: ${cwd/#$HOME/\~}" note
    printf '%s' "$note"
    return 0
  fi
  fzx::session_attach "$parent" || fzx::session_attach "$here" || return 1
  # a new screen each time: entries of one module and arguments differ in directory and state
  fzx::session_create_child "$module" "$dir" "${args[@]}" || return 1
  child="$FZX_SESSION"
  fzx::snap_apply "$e"
  fzx::snap_mark "$e"
  fzx::session_attach "$here"
  fzx::log info "history: open $e ($target) as $child"
  fzx::require nav
  _FZX_STAT=(nav - "history:$e")
  fzx::_nav_become "$child" "$mode"
}

# fzx::snap_step older|newer: from a screen opened from an entry, the next older or newer entry in its place
# (under the same parent, so back still returns to the history list); a bell at either end
fzx::snap_step() {
  local e="" entries i j parent=""
  fzx::meta_get history_entry e && [[ -n "$e" ]] || { printf 'bell'; return 0; }
  fzx::snap_entries entries
  for ((i = 0; i < ${#entries[@]}; i++)); do [[ "${entries[i]}" == "$e" ]] && break; done
  ((i < ${#entries[@]})) || { printf 'bell'; return 0; }
  case "$1" in
    older) j=$((i + 1)) ;;
    newer) j=$((i - 1)) ;;
    *) printf 'fzx: snapshot step: older or newer, not %s\n' "$1" >&2; return 2 ;;
  esac
  ((j >= 0 && j < ${#entries[@]})) || { printf 'bell'; return 0; }
  fzx::meta_get parent parent || parent="$FZX_SESSION"
  fzx::snap_open "${entries[j]}" "$parent"
}

# fzx::snap_resume_last <dry_run>: the newest entry (`fzx --resume` with no session)
fzx::snap_resume_last() {
  local entries
  fzx::snap_entries entries
  ((${#entries[@]})) || fzx::die 2 "no session to resume (FZX_SESSION unset) and no history entry yet"
  fzx::snap_resume "${entries[0]}" "$1"
}

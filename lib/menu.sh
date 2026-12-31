#!/usr/bin/env bash
# menu: module manifests, menu lines and cached per-directory entry summaries.
#
# A module's manifest.sh defines <module>::manifest, which declares entries with
#   fzx::entry <module[:mode]> <description> [module args...]
# and optionally
#   <module>::applicable <target> [args...]   fast exit-code check, run on every menu open (all modules
#                                             at once; a module over FZX_APPLICABLE_TIMEOUT is left out)
#   <module>::summary <target> [args...]      one short line about the entry here (may be slow);
#                                             cached per directory for FZX_SUMMARY_TTL seconds.
#                                             No output means no summary; a non-zero exit is logged
#   <module>::summary_key                     optional, fast: more to key that cache on (the state the
#                                             summaries depend on beyond the directory), asked once per
#                                             module and listing
#   <module>::summary_global <target>         optional, fast: succeeds for an entry whose summary does not
#                                             depend on the directory (counts of the machine, a server, an
#                                             account): cached once for every directory instead of per one

# fzx::entry <target> <description> [args...]: called from <module>::manifest
fzx::entry() {
  local _args
  FZX_ENTRY_TARGETS+=("$1")
  FZX_ENTRY_DESCS+=("$2")
  shift 2
  _args=""
  (($#)) && printf -v _args '%q ' "$@"
  FZX_ENTRY_ARGS+=("${_args% }")
}

# modules with a manifest, first on FZX_MODULE_PATH wins, as "name<TAB>dir" lines; the menu itself is excluded
fzx::menu_modules() {
  local dir mod name
  local -A seen=()
  local IFS=:
  for dir in $FZX_MODULE_PATH; do
    for mod in "$dir"/*/; do
      mod="${mod%/}"
      name="${mod##*/}"
      [[ "$name" == menu || -n "${seen[$name]:-}" || ! -f "$mod/manifest.sh" ]] && continue
      [[ "$name" =~ ^[A-Za-z0-9_-]+$ ]] || continue
      seen[$name]=1
      printf '%s\t%s\n' "$name" "$mod"
    done
  done | sort
}

# fzx::menu_entries <module> <dir>: load the module's config (its applicable and summary hooks read it, the
# menu shows its icons), source the manifest and fill FZX_ENTRY_TARGETS/DESCS/ARGS. Callers run it in a
# subshell per module, so one module's settings never reach the next.
fzx::menu_entries() {
  FZX_ENTRY_TARGETS=() FZX_ENTRY_DESCS=() FZX_ENTRY_ARGS=()
  fzx::require config
  FZX_ICON="" FZX_MENU_GROUP=""
  fzx::config_load "$2" "$1" 2>> "${FZX_LOG_FILE:-/dev/null}" || return 1
  # shellcheck source=/dev/null
  source "$2/manifest.sh" || return 1
  declare -F "$1::manifest" > /dev/null || return 1
  "$1::manifest"
}

# fzx::menu_entry_args <i>: entry i's args into FZX_ARGS (they were stored %q-quoted, so eval is safe)
fzx::menu_entry_args() {
  eval "FZX_ARGS=(${FZX_ENTRY_ARGS[$1]})"
}

# fzx::menu_entry_id <var> <module> <i>: entry i's id in the menu, MODULE#TARGET [ARGS]: what it opens and not its place,
# so a manifest that changes under an open menu never opens another entry (args are %q-quoted: no tab, no newline)
fzx::menu_entry_id() {
  printf -v "$1" '%s#%s%s' "$2" "${FZX_ENTRY_TARGETS[$3]}" "${FZX_ENTRY_ARGS[$3]:+ ${FZX_ENTRY_ARGS[$3]}}"
}

# fzx::menu_entry_find <var> <module> <id>: the index of the entry with this id among those loaded (fzx::menu_entries)
fzx::menu_entry_find() {
  local _i _id
  for _i in "${!FZX_ENTRY_TARGETS[@]}"; do
    fzx::menu_entry_id _id "$2" "$_i"
    [[ "$_id" == "$3" ]] && { printf -v "$1" '%s' "$_i"; return 0; }
  done
  return 1
}

# fzx::summary_path <var> <module> <n>: summary cache file for the module's entry n (FZX_ENTRY_* loaded) in
# the current directory, or in summary/global when <module>::summary_global says the entry's summary is the
# same everywhere (a new directory then reuses it instead of running it again). Keyed by what the entry opens (target and args), not its position, so a manifest
# that gains, drops or reorders entries never shows one entry's summary on another; plus what the module's
# <module>::summary_key prints, when it has one (git: HEAD and the index; capture: the pane), so a change
# it can see makes a new entry at once instead of after FZX_SUMMARY_TTL. Old entries go with `fzx gc`
# (FZX_CACHE_MAX_AGE_DAYS). The directory's hash and each module's summary_key are kept for the rest of the
# process (a listing), in _FZX_SUMMARY_KEYS: a module's entries share them.
declare -gA _FZX_SUMMARY_KEYS=()
# fzx::_summary_hash <var> <text>: the text's 64-bit FNV-1a hash in hex, made in bash: a listing names ~65 files, and an
# md5sum for each took up to half a second of it
fzx::_summary_hash() {
  local LC_ALL=C _h=-3750763034362895579 _i _c
  for ((_i = 0; _i < ${#2}; _i++)); do
    printf -v _c '%d' "'${2:_i:1}"
    _h=$(((_h ^ (_c & 255)) * 1099511628211))
  done
  printf -v "$1" '%016x' "$_h"
}
fzx::summary_path() {
  local _key _dir="${_FZX_SUMMARY_KEYS[/$PWD]:-}" _extra=""
  if declare -F "$2::summary_global" > /dev/null &&
    "$2::summary_global" "${FZX_ENTRY_TARGETS[$3]}" 2>> "${FZX_LOG_FILE:-/dev/null}"; then
    _dir=global
  elif [[ -z "$_dir" ]]; then
    fzx::_summary_hash _dir "$PWD"
    _FZX_SUMMARY_KEYS[/$PWD]="$_dir"
  fi
  if declare -F "$2::summary_key" > /dev/null; then
    if [[ -z "${_FZX_SUMMARY_KEYS[$2]+x}" ]]; then
      _extra="$("$2::summary_key" 2>> "${FZX_LOG_FILE:-/dev/null}")"
      fzx::_summary_hash _extra "$_extra"
      _FZX_SUMMARY_KEYS[$2]="$_extra"
    fi
    _extra="${_FZX_SUMMARY_KEYS[$2]}"
  fi
  fzx::_summary_hash _key "${FZX_ENTRY_TARGETS[$3]}"$'\n'"${FZX_ENTRY_ARGS[$3]:-}"$'\n'"$_extra"
  printf -v "$1" '%s/summary/%s/%s@%s' "$FZX_CACHE_DIR" "$_dir" "$2" "$_key"
}

# summary file is present and younger than FZX_SUMMARY_TTL
fzx::_summary_fresh() {
  local mtime
  [[ -f "$1" ]] || return 1
  mtime="$(stat -c %Y -- "$1")" || return 1
  ((EPOCHSECONDS - mtime < ${FZX_SUMMARY_TTL:-300}))
}

# print the menu: "id<TAB>display<TAB>header<TAB>target" per line (the target is what ctrl-y copies), arranged by fzx::_menu_arrange for FZX_MODE.
fzx::menu_lines() {
  fzx::_menu_collect | fzx::_menu_arrange "${FZX_MODE:-list}"
}

# every applicable entry as "id<TAB>display<TAB>target<TAB>group", display padded into columns.
# Every module runs at once, each in a subshell writing its own file (so a broken manifest only drops that
# module), and the files are printed in module order. A module whose manifest and applicable checks take
# longer than FZX_APPLICABLE_TIMEOUT seconds is left out of this listing and logged.
# The reload a summary refresh asks for (state/menu_relist, set within the last 30s) only redraws the
# summaries: it lists the entries the session's listing before it found here (state/menu_applicable),
# without their applicable checks, so a busy moment cannot drop modules that were already shown. The flag is
# used once; any other listing (ctrl-r, a mode, reopening) checks again.
# A session's first listing is the one kept from the last menu in this directory (fzx::_menu_kept_path), at once: the
# checks take up to FZX_APPLICABLE_TIMEOUT. state/menu_kept then tells the refresh after it to check
# (fzx::_menu_recheck: "recheck", where a module over the time limit keeps the entries it had).
fzx::_menu_collect() {
  local name dir n=0 tmp pids=() names=() watcher _menu_relist=0 _t="" kept=""
  if [[ -n "${FZX_SESSION_DIR:-}" ]]; then
    fzx::_menu_kept_path kept
    if [[ "${1:-}" != recheck && -s "$kept" && ! -f "$FZX_SESSION_DIR/state/menu_applicable" ]]; then
      fzx::state_set menu_kept 1
      fzx::_menu_applicable_save "$kept"
      command cat -- "$kept"
      return
    fi
    rm -f -- "$FZX_SESSION_DIR/state/menu_kept"
  fi
  local -A _menu_known=()
  if [[ -n "${FZX_SESSION_DIR:-}" && -f "$FZX_SESSION_DIR/state/menu_relist" ]]; then
    _t="$(< "$FZX_SESSION_DIR/state/menu_relist")"
    rm -f -- "$FZX_SESSION_DIR/state/menu_relist"
    [[ "$_t" =~ ^[0-9]+$ ]] && ((EPOCHSECONDS - _t <= 30)) && fzx::_menu_applicable_load _menu_known && _menu_relist=1
  fi
  tmp="$(mktemp -d "${FZX_SESSION_DIR:-${TMPDIR:-/tmp}}/menu.XXXXXX")" || return
  while IFS=$'\t' read -r name dir; do
    # redrawing: a module the listing before showed nothing of stays out, unread
    ((_menu_relist)) && [[ -z "${_menu_known[$name]:-}" ]] && continue
    names+=("$name")
    # its output goes to its file only: a check left running when it is cut off must not hold the
    # source's stdout, which fzf reads until every writer closes it
    fzx::_menu_module "$name" "$dir" "$tmp/$n" < /dev/null > /dev/null 2>> "$FZX_LOG_FILE" &
    pids+=($!)
    n=$((n + 1))
  done < <(fzx::menu_modules)
  (
    exec > /dev/null 2>&1
    sleep "${FZX_APPLICABLE_TIMEOUT:-2}" &
    sp=$!
    trap 'kill "$sp"; exit 0' TERM
    wait "$sp"
    fzx::kill_tree "${pids[@]}"
  ) &
  watcher=$!
  wait "${pids[@]}" 2> /dev/null
  kill "$watcher" 2> /dev/null
  wait "$watcher" 2> /dev/null
  local i
  for i in "${!names[@]}"; do
    [[ -f "$tmp/$i" ]] && continue
    if [[ "${1:-}" == recheck ]]; then
      awk -F'\t' -v m="${names[i]}#" 'index($1, m) == 1' "$kept" > "$tmp/$i" 2> /dev/null
      fzx::log warn "menu: ${names[i]} took over ${FZX_APPLICABLE_TIMEOUT:-2}s, its last entries kept"
    else
      fzx::log warn "menu: ${names[i]} took over ${FZX_APPLICABLE_TIMEOUT:-2}s, left out"
    fi
  done
  for i in "${!names[@]}"; do
    [[ -f "$tmp/$i" ]] && command cat -- "$tmp/$i"
  done > "$tmp/all"
  # the entries that applied, for the summary refresh that follows (it reads them instead of checking
  # again); written before the lines go out, so it is in place when fzf's load event starts the refresh
  if [[ -n "$kept" && -d "$FZX_SESSION_DIR/state" ]]; then
    fzx::_menu_applicable_save "$tmp/all"
    # for the next menu here; whole or not at all, menus open side by side
    mkdir -p -- "${kept%/*}" && fzx::mktemp _t && command cp -- "$tmp/all" "$_t" && mv -f -- "$_t" "$kept"
  fi
  command cat -- "$tmp/all"
  rm -rf -- "$tmp"
}

# fzx::_menu_kept_path <var>: the listing kept for this directory (and module path): fzx::_menu_collect's lines. What
# else they depend on (config, colors, tmux) needs no key: the check behind it redraws the menu when they differ
fzx::_menu_kept_path() {
  local _kept_id
  fzx::_summary_hash _kept_id "$PWD"$'\n'"$FZX_MODULE_PATH"
  printf -v "$1" '%s/menu/%s' "$FZX_CACHE_DIR" "$_kept_id"
}

# fzx::_menu_recheck: behind a kept listing, the entries that apply now. Succeeds when the menu on screen is out of date
fzx::_menu_recheck() {
  local _kept _old _new
  fzx::_menu_kept_path _kept
  _old="$(command cat -- "$_kept" 2> /dev/null)"
  _new="$(fzx::_menu_collect recheck)"
  [[ "$_old" != "$_new" ]]
}

# fzx::_menu_applicable_save <file>: state/menu_applicable from a listing's lines: the directory it was made in,
# then one entry id (fzx::menu_entry_id) per line
fzx::_menu_applicable_save() {
  local f="$FZX_SESSION_DIR/state/menu_applicable"
  {
    printf 'cwd\t%s\n' "$PWD"
    cut -f1 -- "$1"
  } > "$f.$BASHPID" && mv -- "$f.$BASHPID" "$f"
}

# fzx::_menu_applicable_load <var>: the entry ids of the session's last listing into the associative array
# named var (id -> 1, and module -> 1 for each module with one). Fails when there is none, or it was made in
# another directory: the refresh then checks applicable itself.
fzx::_menu_applicable_load() {
  local -n _set="$1"
  local _f="${FZX_SESSION_DIR:-}/state/menu_applicable" _line _first=1
  [[ -n "${FZX_SESSION_DIR:-}" && -f "$_f" ]] || return 1
  while IFS= read -r _line; do
    if ((_first)); then
      [[ "$_line" == "cwd"$'\t'"$PWD" ]] || return 1
      _first=0
      continue
    fi
    [[ -n "$_line" ]] || continue
    _set["$_line"]=1
    _set["${_line%%#*}"]=1
  done < "$_f"
  ((!_first))
}

# fzx::_menu_module <module> <dir> <file>: one module's menu lines into <file>, which appears only once
# they are complete; its time is logged at the debug level
fzx::_menu_module() {
  local name="$1" dir="$2" out="$3" start="$EPOCHREALTIME"
  (
    fzx::menu_entries "$name" "$dir" 2>> "$FZX_LOG_FILE" || {
      fzx::log warn "menu: manifest of $name failed"
      exit 0
    }
    local i id label summary file icon mode color desc group="${FZX_MENU_GROUP:-other}"
    for i in "${!FZX_ENTRY_TARGETS[@]}"; do
      fzx::menu_entry_args "$i"
      fzx::menu_entry_id id "$name" "$i"
      # _menu_relist and _menu_known are fzx::_menu_collect's (a redraw after a refresh)
      if ((${_menu_relist:-0})); then
        [[ -n "${_menu_known["$id"]:-}" ]] || continue
      elif declare -F "$name::applicable" > /dev/null &&
        ! "$name::applicable" "${FZX_ENTRY_TARGETS[i]}" "${FZX_ARGS[@]}" 2>> "$FZX_LOG_FILE"; then
        continue
      fi
      label="${FZX_ENTRY_TARGETS[i]}${FZX_ENTRY_ARGS[i]:+ ${FZX_ENTRY_ARGS[i]}}"
      summary=""
      if declare -F "$name::summary" > /dev/null; then
        fzx::summary_path file "$name" "$i"
        [[ -f "$file" ]] && summary="$(< "$file")"
      fi
      # an icon (a Nerd Font glyph) in front, in the nerd icon style only: the mode's (FZX_ICON_MODES),
      # else the module's prompt icon, in FZX_COLORS[<module>_icon_<mode>] or [<module>_icon]
      icon=""
      if [[ "${FZX_ICONS:-nerd}" == nerd ]]; then
        mode=""
        [[ "${FZX_ENTRY_TARGETS[i]}" == *:* ]] && mode="${FZX_ENTRY_TARGETS[i]#*:}"
        # an entry without a mode has no mode icon (an empty key is an error for an associative array)
        icon=""
        [[ -n "$mode" ]] && icon="${FZX_ICON_MODES[$mode]:-}"
        icon="${icon:-${FZX_ICON:- }}"
        color="${FZX_COLORS[${name}_icon_$mode]:-${FZX_COLORS[${name}_icon]:-${FZX_COLORS[menu_target]:-0}}}"
        icon=$'\e['"${color}m$icon"$'\e[0m '
      fi
      # the description stays in its column: the summary lines up after it
      desc="${FZX_ENTRY_DESCS[i]}"
      ((${#desc} > 42)) && desc="${desc:0:41}…"
      printf '%s\t%s\e[%sm%-24s\e[0m %-42s \e[%sm%s\e[0m\t%s\t%s\n' \
        "$id" "$icon" "${FZX_COLORS[menu_target]:-0}" "$label" "$desc" \
        "${FZX_COLORS[menu_summary]:-0}" "$summary" "${FZX_ENTRY_TARGETS[i]}" "${group//[$'\t\n']/ }"
    done
  ) > "$out.part"
  mv -- "$out.part" "$out"
  local end="$EPOCHREALTIME"
  fzx::log debug "menu: $name listed in $(((${end/./} - ${start/./}) / 1000))ms"
}

# fzx::menu_scores: "target<TAB>score" from the stats file: each use weighs 0.5^(age/half-life), over the
# last FZX_MENU_STATS_DAYS days. A use is a launch (`start`, keyed by its module) or a navigation
# (`nav goto:<target>`, from the menu or a module's own drill-down). The menu's own launches do not count.
fzx::menu_scores() {
  fzx::require stats
  [[ -s "${FZX_STATS_FILE:-}" ]] || return 0
  local now
  fzx::now_ms now
  awk -F'\t' -v now="$now" -v half="${FZX_MENU_HALF_LIFE_DAYS:-7}" -v days="${FZX_MENU_STATS_DAYS:-90}" '
    $6 == "start" { split($9, w, " "); key = w[1]; if (key == "menu" || key == "" || key == "-") next }
    $6 == "nav" { if ($9 !~ /^goto:/) next; key = substr($9, 6) }
    $6 != "start" && $6 != "nav" { next }
    {
      age = (now - $1) / 86400000
      if (age < 0) age = 0
      if (age > days) next
      score[key] += exp(-age * log(2) / half)
    }
    END { for (k in score) printf "%s\t%.6f\n", k, score[k] }
  ' "$FZX_STATS_FILE" 2> /dev/null
}

# fzx::_menu_arrange <groups|list>: fzx::_menu_collect's lines on stdin, the menu's lines out, each
# "id<TAB>display<TAB>header": the header field (shown, not searched: --nth=1 over --with-nth=2,3) is
# empty on entries. list keeps module order. groups puts the FZX_MENU_RECENT most used entries first under
# a "recent" header, then the rest under a header per group (FZX_MENU_GROUPS order, then any other group
# by name), each most used first and otherwise in module order. Headers have the id "@<group>".
fzx::_menu_arrange() {
  if [[ "$1" == list ]]; then
    awk -F'\t' '{ printf "%s\t%s\t\t%s\n", $1, $2, $3 }'
    return 0
  fi
  local scores
  scores="$(fzx::menu_scores)"
  _FZX_MENU_SCORES="$scores" awk -F'\t' -v recent="${FZX_MENU_RECENT:-5}" -v order="${FZX_MENU_GROUPS[*]:-}" \
    -v hc="${FZX_COLORS[menu_group]:-1;38;5;244}" '
    BEGIN {
      ns = split(ENVIRON["_FZX_MENU_SCORES"], sl, "\n")
      for (i = 1; i <= ns; i++) { split(sl[i], kv, "\t"); if (kv[1] != "") score[kv[1]] = kv[2] + 0 }
    }
    { n++; id[n] = $1; disp[n] = $2; tgt[n] = $3; grp[n] = ($4 == "" ? "other" : $4); sc[n] = score[$3] + 0 }
    # indices sorted by score, highest first; equal scores keep their order (insertion sort, stable)
    function ranked(list, cnt,    i, j, t) {
      for (i = 2; i <= cnt; i++) {
        t = list[i]
        for (j = i - 1; j >= 1 && sc[list[j]] < sc[t]; j--) list[j + 1] = list[j]
        list[j + 1] = t
      }
    }
    function header(name) { printf "@%s\t\t\033[%sm── %s\033[0m\n", name, hc, name }
    END {
      if (!n) exit
      for (i = 1; i <= n; i++) all[i] = i
      ranked(all, n)
      shown = 0
      for (i = 1; i <= n && shown < recent; i++) {
        if (sc[all[i]] <= 0) break
        if (!shown) header("recent")
        printf "%s\t%s\t\t%s\n", id[all[i]], disp[all[i]], tgt[all[i]]
        taken[all[i]] = 1
        shown++
      }
      ng = split(order, go, " ")
      for (g = 1; g <= ng; g++) known[go[g]] = 1
      # groups not in FZX_MENU_GROUPS follow by name
      for (i = 1; i <= n; i++) if (!(grp[i] in known) && !(grp[i] in extra)) { extra[grp[i]] = 1; ne++; xs[ne] = grp[i] }
      for (i = 2; i <= ne; i++) { t = xs[i]; for (j = i - 1; j >= 1 && xs[j] > t; j--) xs[j + 1] = xs[j]; xs[j + 1] = t }
      for (i = 1; i <= ne; i++) go[ng + i] = xs[i]
      ng += ne
      for (g = 1; g <= ng; g++) {
        cnt = 0
        delete members
        for (i = 1; i <= n; i++) if (!taken[i] && grp[i] == go[g]) members[++cnt] = i
        if (!cnt) continue
        ranked(members, cnt)
        header(go[g])
        for (i = 1; i <= cnt; i++) printf "%s\t%s\t\t%s\n", id[members[i]], disp[members[i]], tgt[members[i]]
      }
    }
  '
}

# compute stale summaries of applicable entries, at most FZX_SUMMARY_JOBS (default: one per core) at a time,
# each limited to FZX_SUMMARY_TIMEOUT seconds from when it starts. Which entries apply comes from the
# session's last listing in this directory (state/menu_applicable), else from their applicable checks.
# Behind a kept listing (state/menu_kept) the entries are checked first; when they changed it returns at once, and the
# load of the reload that follows comes back for the summaries.
# Returns 0 when the menu should be listed again: at least one summary was written, or the entries changed.
fzx::menu_refresh() {
  [[ -f "$FZX_SESSION_DIR/state/menu_kept" ]] && fzx::_menu_recheck && return 0
  local name dir results="$FZX_SESSION_DIR/summaries.$BASHPID" jobs="${FZX_SUMMARY_JOBS:-}" sem mods=()
  local -A listed=()
  local known=0
  fzx::_menu_applicable_load listed && known=1
  [[ "$jobs" =~ ^[1-9][0-9]*$ ]] || jobs="$(nproc 2> /dev/null)"
  [[ "$jobs" =~ ^[1-9][0-9]*$ ]] || jobs=4
  : > "$results"
  # the slots: one byte each in a pipe every summary shares (read one to start, write it back when done);
  # opened read-write, so neither end blocks on the other
  sem="$FZX_SESSION_DIR/summaries.$BASHPID.sem"
  rm -f -- "$sem"
  mkfifo -- "$sem" || {
    fzx::log error "menu: cannot make the summary slots ($sem)"
    return 1
  }
  exec {_FZX_SUMMARY_SEM}<> "$sem"
  rm -f -- "$sem"
  printf "%${jobs}s" "" >&"$_FZX_SUMMARY_SEM"
  while IFS=$'\t' read -r name dir; do
    # a module the listing showed nothing of has nothing to summarize here
    ((known)) && [[ -z "${listed[$name]:-}" ]] && continue
    (
      fzx::menu_entries "$name" "$dir" 2>> "$FZX_LOG_FILE" || exit 0
      declare -F "$name::summary" > /dev/null || exit 0
      local i id file _slot pids=()
      for i in "${!FZX_ENTRY_TARGETS[@]}"; do
        if ((known)); then
          fzx::menu_entry_id id "$name" "$i"
          [[ -n "${listed["$id"]:-}" ]] || continue
        fi
        fzx::summary_path file "$name" "$i"
        fzx::_summary_fresh "$file" && continue
        fzx::menu_entry_args "$i"
        if ((!known)) && declare -F "$name::applicable" > /dev/null &&
          ! "$name::applicable" "${FZX_ENTRY_TARGETS[i]}" "${FZX_ARGS[@]}" 2>> "$FZX_LOG_FILE"; then
          continue
        fi
        # wait for a slot; the summary gives it back when it ends
        IFS= read -r -n 1 -d '' -u "$_FZX_SUMMARY_SEM" _slot
        fzx::_summary_run "$name" "$i" "$file" "$results" &
        pids+=($!)
      done
      ((${#pids[@]} == 0)) || wait "${pids[@]}"
    ) &
    mods+=($!)
  done < <(fzx::menu_modules)
  # every module at once, their summaries sharing the slots: slow summaries of different modules overlap
  # instead of adding up, without all of them competing for the machine at once
  ((${#mods[@]} == 0)) || wait "${mods[@]}"
  exec {_FZX_SUMMARY_SEM}>&-
  unset _FZX_SUMMARY_SEM
  local n
  n="$(wc -l < "$results")"
  rm -f -- "$results"
  ((${n// /} > 0))
}

# fzx::_summary_run <module> <i> <file> <results>: one summary with a timeout, in a slot of the refresh's
# (given back when it ends). On failure or timeout the last summary is kept, and made fresh again, so it is
# not retried until FZX_SUMMARY_TTL passes; one that never succeeded is cached empty. Only a written summary
# counts toward the reload.
fzx::_summary_run() {
  local name="$1" i="$2" file="$3" results="$4" out rc tmp
  mkdir -p -- "${file%/*}"
  # from fzx::mktemp: a refresh killed part way (the menu closed) leaves it where gc looks
  fzx::mktemp tmp || return 0
  "$name::summary" "${FZX_ENTRY_TARGETS[i]}" "${FZX_ARGS[@]}" > "$tmp" 2>> "$FZX_LOG_FILE" &
  local pid=$!
  # the watcher must not hold the callback's stdout open (fzf waits for every writer to close it), and
  # must not leave its sleep running when it is cancelled
  (
    exec > /dev/null 2>&1
    sleep "${FZX_SUMMARY_TIMEOUT:-3}" &
    sp=$!
    trap 'kill "$sp"; exit 0' TERM
    wait "$sp"
    fzx::kill_tree "$pid"
  ) &
  local watcher=$!
  wait "$pid"
  rc=$?
  kill "$watcher" 2> /dev/null
  wait "$watcher" 2> /dev/null
  out=""
  if ((rc == 0)); then
    IFS= read -r out < "$tmp" || :
  else
    fzx::log warn "menu: summary of ${FZX_ENTRY_TARGETS[i]} failed or timed out rc=$rc"
  fi
  rm -f -- "$tmp"
  if ((rc != 0)) && [[ -s "$file" ]]; then
    touch -- "$file"
  else
    out="${out//[$'\t\r']/ }"
    fzx::_kv_set "$file" "$out"
    printf '%s\n' "${FZX_ENTRY_TARGETS[i]}" >> "$results"
  fi
  [[ -z "${_FZX_SUMMARY_SEM:-}" ]] || printf . >&"$_FZX_SUMMARY_SEM"
}

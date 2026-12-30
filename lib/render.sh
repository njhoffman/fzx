#!/usr/bin/env bash
# render: text and markdown drawn for previews, shared by lib/preview.sh (the files module, `fzx preview`)
# and the modules' own previews, so the renderers and FZX_PREVIEW_VIEWERS work the same everywhere.
# Self-contained (no core.sh): module previews run as scripts of their own; source it by path.
#
#   fzx::render_text [--language L] [--name NAME] [--style S] [--line N] [--mark N]... [--wrap] [FILE]
#   fzx::render_markdown [--width N] [FILE]
#
# FILE absent or "-": stdin. Both honor NO_COLOR and FZF_PREVIEW_COLUMNS, and set _FZX_PV_RENDERER to
# the tool that drew the text. A user's FZX_PREVIEW_VIEWERS command takes over markdown always, and text
# when --name names the file (a glob key on the name, else the text type or FZX_PREVIEW_TEXT); snippets
# with only a --language (commands, man pages, logs) always go to bat, which highlights them by language.
# nvcat (Neovim, Tree-sitter, render-markdown) draws markdown, and the files `nvcat-dispatch --print` claims
# (most languages, and config formats bat has no syntax for), except with a --line (a grep hit), which bat
# highlights. Of a longer file it draws the first FZX_PREVIEW_NVCAT_MAX_LINES source lines (default 300; 0:
# nothing goes to nvcat), at most _FZX_PREVIEW_NVCAT_ROWS screen rows of them, and a dim last line says what is
# left out.
# nvcat starts Neovim, 0.3-1.2s a file, so its output is kept (FZX_PREVIEW_NVCAT_CACHE, default 1) in
# $FZX_CACHE_DIR/preview/nvcat, keyed by the file's path, mtime and size, the width, the filetype and the
# stamp of what nvcat draws with (fzx::nvcat_stamp: Neovim's config, nvcat, nvim), taken once per launch, by
# its first nvcat preview.

# fzx::preview_viewer <path> <type> <var>: the user's command for this file (FZX_PREVIEW_VIEWERS; text also
# FZX_PREVIEW_TEXT), empty when there is none
fzx::preview_viewer() {
  local _name="${1##*/}" _type="$2" _entry _key _glob="" _bytype="" _entries
  IFS=';' read -r -a _entries <<< "${FZX_PREVIEW_VIEWERS:-}"
  for _entry in "${_entries[@]}"; do
    [[ "$_entry" == *=* ]] || continue
    _key="${_entry%%=*}"
    _key="${_key//[[:space:]]/}"
    if [[ "$_key" == *[*?[]* ]]; then
      # shellcheck disable=SC2053  # the key is a glob
      [[ -z "$_glob" && "$_name" == $_key ]] && _glob="${_entry#*=}"
    elif [[ -z "$_bytype" && "$_key" == "$_type" ]]; then
      _bytype="${_entry#*=}"
    fi
  done
  [[ -z "$_glob$_bytype" && "$_type" == text ]] && _bytype="${FZX_PREVIEW_TEXT:-}"
  printf -v "$3" '%s' "${_glob:-$_bytype}"
}

# fzx::_preview_user <command> <path>: a user command, through bash so it may hold options and pipes; the
# path replaces {} or is appended. No stdin: some viewers (glow) read a stdin that is no terminal even when
# given a file, and a preview's open pipe would never end.
fzx::_preview_user() {
  local cmd="$1"
  if [[ "$cmd" == *"{}"* ]]; then
    cmd="${cmd//\{\}/\"\$1\"}"
  else
    # shellcheck disable=SC2016  # $1 is the inner bash's
    cmd+=' "$1"'
  fi
  bash -c "$cmd" fzx-preview "$2" < /dev/null
}

# fzx::_render_spool <suffix> <var>: stdin into a new temporary file (the caller removes it), for the tools
# that open their input by name (nvcat's filetype detection, user viewers). fzf kills a preview the cursor has left
# before it can remove its file, so each one first removes those of the session whose process (the name's) is gone
fzx::_render_spool() {
  local _tmp _f _pid
  if [[ -n "${FZX_SESSION_DIR:-}" && -d /proc/self ]]; then
    for _f in "$FZX_SESSION_DIR"/render.*; do
      _pid="${_f##*/render.}" _pid="${_pid%%.*}"
      [[ "$_pid" =~ ^[0-9]+$ && ! -d "/proc/$_pid" ]] && rm -f -- "$_f"
    done
  fi
  # not in the $( ), where it is that subshell's
  _pid="$BASHPID"
  if [[ -n "${FZX_SESSION_DIR:-}" ]]; then
    _tmp="$(mktemp --suffix="$1" "$FZX_SESSION_DIR/render.$_pid.XXXXXX")" || return
  else
    # outside a session (fzx preview as a plain fzf's --preview): where gc sweeps what killed previews left
    fzx::mktemp _tmp --suffix="$1" || return
  fi
  cat > "$_tmp"
  printf -v "$2" '%s' "$_tmp"
}

fzx::render_text() {
  local language="" name="" style="${FZX_PREVIEW_BAT_STYLE:-}" line="" wrap="" marks=() file="-" viewer tmp=""
  while (($#)); do
    case "$1" in
      --language) language="$2" && shift ;;
      --name) name="$2" && shift ;;
      --style) style="$2" && shift ;;
      --line) line="$2" && shift ;;
      --mark) marks+=(--highlight-line "$2") && shift ;;
      --wrap) wrap=1 ;;
      --) shift && file="${1:--}" && break ;;
      *) file="$1" ;;
    esac
    shift
  done
  if [[ -n "$name" ]]; then
    fzx::preview_viewer "$name" text viewer
    if [[ -n "$viewer" ]]; then
      _FZX_PV_RENDERER="user: $viewer"
      if [[ "$file" == - ]]; then
        fzx::_render_spool ".${name##*.}" tmp || return
        fzx::_preview_user "$viewer" "$tmp"
        local rc=$?
        rm -f -- "$tmp"
        return "$rc"
      fi
      fzx::_preview_user "$viewer" "$file"
      return
    fi
  fi
  # a file nvcat has a filetype for, matched by the name it goes by (a github blob's repository path)
  local ft
  if [[ "$file" != - && -z "$language$line" && -z "${NO_COLOR:+x}" ]] && command -v nvcat-dispatch > /dev/null &&
    command -v nvcat > /dev/null && ((${FZX_PREVIEW_NVCAT_MAX_LINES:-300} > 0)) &&
    ft="$(command nvcat-dispatch --print "${name:-$file}" 2> /dev/null)" && [[ -n "$ft" ]]; then
    _FZX_PV_RENDERER="nvcat:$ft"
    fzx::_render_nvcat "${FZF_PREVIEW_COLUMNS:-80}" "$ft" "$file" && return 0
  fi
  if command -v bat > /dev/null; then
    local args=(--color=always --paging=never)
    [[ -n "${NO_COLOR:+x}" ]] && args[0]=--color=never
    [[ -n "$style" ]] && args+=("--style=$style")
    [[ -n "$language" ]] && args+=("--language=$language")
    [[ -n "$name" ]] && args+=("--file-name=$name")
    [[ -n "${FZF_PREVIEW_COLUMNS:-}" ]] && args+=("--terminal-width=$FZF_PREVIEW_COLUMNS")
    [[ -n "$wrap" ]] && args+=(--wrap=auto)
    [[ "$line" =~ ^[0-9]+$ ]] && args+=(--highlight-line "$line" --line-range "$((line > 10 ? line - 10 : 1)):")
    _FZX_PV_RENDERER=bat
    if [[ "$file" == - ]]; then
      command bat "${args[@]}" "${marks[@]}" && return 0
      # stdin is spent: nothing to fall back with
      return 1
    fi
    command bat "${args[@]}" "${marks[@]}" -- "$file" && return 0
  fi
  _FZX_PV_RENDERER="cat"
  if [[ "$file" == - ]]; then command cat; else command cat -- "$file"; fi
}

# the most screen rows nvcat draws (its own limit is 1000: it draws nothing of a longer document)
_FZX_PREVIEW_NVCAT_ROWS=900

# fzx::nvcat_stamp <var>: what nvcat's output depends on besides the file: the newest mtime under Neovim's
# config ($XDG_CONFIG_HOME/nvim, .git and node_modules left out), then nvcat's and nvim's own
fzx::nvcat_stamp() {
  local _s _bin
  _s="$(find "${XDG_CONFIG_HOME:-$HOME/.config}/nvim" \( -name .git -o -name node_modules \) -prune -o -type f \
    -printf '%T@\n' 2> /dev/null | awk '$1 > m { m = $1 } END { printf "%d", m }')"
  for _bin in nvcat nvim; do
    _bin="$(command -v "$_bin")" && _s+=" $(stat -L -c %Y -- "$_bin" 2> /dev/null)"
  done
  printf -v "$1" '%s' "$_s"
}

# fzx::nvcat_stamp_save <session dir> [var]: the stamp into meta/nvcat_stamp (and [var]), read by the rest of the
# launch's previews. Taken by the first preview nvcat draws, not at the launch: its find over Neovim's config
# (~25ms) is for screens that draw with nvcat only. Written whole (previews run side by side); a launch drops
# the last one's (lib/run.sh), so a config change shows from the next launch on
fzx::nvcat_stamp_save() {
  # its own names: fzx::nvcat_stamp's local _s would take the value
  local _save_stamp _save_file="$1/meta/nvcat_stamp"
  fzx::nvcat_stamp _save_stamp
  [[ -n "${2:-}" ]] && printf -v "$2" '%s' "$_save_stamp"
  printf '%s\n' "$_save_stamp" > "$_save_file.$$" 2> /dev/null && mv -f -- "$_save_file.$$" "$_save_file" 2> /dev/null
  return 0
}

# fzx::_render_nvcat <columns> <filetype> <file> [sum]: the file through nvcat, without its pager or its
# own bat fallback (the callers fall back, and name what drew the preview)
fzx::_render_nvcat() {
  local cols="$1" ft="$2" file="$3" path st stamp="" key="" cache rc
  # the cache needs the file's mtime and size, a key and a directory; without any of them nvcat runs as is
  if [[ "${FZX_PREVIEW_NVCAT_CACHE:-1}" != 1 || -z "${FZX_CACHE_DIR:-}" ]] ||
    ! st="$(stat -L -c '%Y %s' -- "$file" 2> /dev/null)"; then
    fzx::_render_nvcat_run "$cols" "$ft" "$file"
    return
  fi
  if [[ -n "${4:-}" ]]; then
    path="" st="$4"
  else
    [[ "$file" == /* ]] && path="$file" || path="$PWD/$file"
  fi
  if [[ -n "${FZX_SESSION_DIR:-}" && -r "$FZX_SESSION_DIR/meta/nvcat_stamp" ]]; then
    IFS= read -r stamp < "$FZX_SESSION_DIR/meta/nvcat_stamp"
  elif [[ -n "${FZX_SESSION_DIR:-}" && -d "$FZX_SESSION_DIR/meta" ]]; then
    fzx::nvcat_stamp_save "$FZX_SESSION_DIR" stamp
  else
    fzx::nvcat_stamp stamp
  fi
  key="$(printf '%s\0' "$path" "$st" "$cols" "$ft" "$stamp" "${FZX_PREVIEW_NVCAT_MAX_LINES:-300}" | md5sum 2> /dev/null)" || key=""
  cache="$FZX_CACHE_DIR/preview/nvcat/${key%% *}"
  if [[ -z "$key" ]] || ! mkdir -p -- "${cache%/*}" 2> /dev/null; then
    fzx::_render_nvcat_run "$cols" "$ft" "$file"
    return
  fi
  if [[ -s "$cache" ]]; then
    # used: gc removes cache files by age, so an entry in use stays
    touch -- "$cache" 2> /dev/null
    cat -- "$cache"
    return 0
  fi
  local tmp
  fzx::mktemp tmp || { fzx::_render_nvcat_run "$cols" "$ft" "$file"; return; }
  fzx::_render_nvcat_run "$cols" "$ft" "$file" > "$tmp"
  rc=$?
  # a failed render keeps nothing (the caller falls back to bat), nor does an empty one
  if ((rc == 0)) && [[ -s "$tmp" ]] && mv -f -- "$tmp" "$cache" 2> /dev/null; then
    cat -- "$cache"
    return 0
  fi
  ((rc == 0)) && cat -- "$tmp"
  rm -f -- "$tmp"
  return "$rc"
}

# fzx::_render_nvcat_cached <columns> <filetype> <file> <spool>: a spooled stdin (a new temporary file each
# time) is known by its text
fzx::_render_nvcat_cached() {
  local sum=""
  if [[ -n "$4" ]]; then sum="$(md5sum < "$3" 2> /dev/null)" || sum=""; fi
  fzx::_render_nvcat "$1" "$2" "$3" "${sum%% *}"
}

# fzx::_render_nvcat_run <columns> <filetype> <file>: the file's first lines, and what is left out (see the top)
fzx::_render_nvcat_run() {
  local max="${FZX_PREVIEW_NVCAT_MAX_LINES:-300}" rows="$_FZX_PREVIEW_NVCAT_ROWS" file="$3" tmp="" source=() out rc total left=""
  # reads no further than the line that says there are more
  mapfile -n "$((max + 1))" source < "$file" 2> /dev/null
  if ((${#source[@]} > max)); then
    fzx::_render_spool "" tmp < <(printf '%s' "${source[@]:0:max}") || return
    file="$tmp"
  fi
  out="$(command nvcat --columns "$1" --lines "$rows" --cat --fallback none --filetype "$2" -- "$file" 2> /dev/null < /dev/null)"
  rc=$?
  [[ -n "$tmp" ]] && rm -f -- "$tmp"
  ((rc == 0)) || return "$rc"
  printf '%s\n' "$out"
  if [[ -n "$tmp" ]]; then
    # counting the lines of a huge file would hold the preview up
    if (($(stat -L -c %s -- "$3" 2> /dev/null || echo 0) < 20000000)) && total="$(command wc -l < "$3" 2> /dev/null)"; then
      # wc counts newlines: a last line without one is a line too
      [[ -n "$(tail -c 1 -- "$3" 2> /dev/null)" ]] && total=$((total + 1))
      ((total > max)) && left="$((total - max)) more line$( ((total - max > 1)) && echo s)"
    fi
    left="${left:-more lines}"
  fi
  # as many rows as it may draw: some of these lines are below them
  mapfile -t source <<< "$out"
  ((${#source[@]} >= rows)) && left="cut at $rows rows${left:+, then $left}"
  [[ -n "$left" ]] && printf '\e[%sm… %s\e[0m\n' "${FZX_COLORS[dim]:-38;5;244}" "$left"
  return 0
}

# markdown: the user's viewer, else nvcat, else bat as markdown in plain style, else cat; under
# NO_COLOR, or with FZX_PREVIEW_NVCAT_MAX_LINES 0, straight to bat (or cat)
fzx::render_markdown() {
  local width="${FZF_PREVIEW_COLUMNS:-80}" file="-" tmp="" viewer rc=1
  while (($#)); do
    case "$1" in
      --width) width="$2" && shift ;;
      --) shift && file="${1:--}" && break ;;
      *) file="$1" ;;
    esac
    shift
  done
  if [[ "$file" == - ]]; then
    fzx::_render_spool .md tmp || return
    file="$tmp"
  fi
  {
    local draw=1
    [[ -n "${NO_COLOR:+x}" ]] && draw=""
    ((${FZX_PREVIEW_NVCAT_MAX_LINES:-300} > 0)) || draw=""
    fzx::preview_viewer "$file" markdown viewer
    if [[ -n "$viewer" ]]; then
      _FZX_PV_RENDERER="user: $viewer"
      fzx::_preview_user "$viewer" "$file" && rc=0
    elif [[ -n "$draw" ]] && command -v nvcat > /dev/null &&
      _FZX_PV_RENDERER=nvcat && fzx::_render_nvcat_cached "$width" markdown "$file" "$tmp"; then
      rc=0
    else
      FZF_PREVIEW_COLUMNS="$width" fzx::render_text --language markdown --style "${FZX_PREVIEW_BAT_STYLE:-plain}" --wrap "$file" && rc=0
    fi
  }
  [[ -n "$tmp" ]] && rm -f -- "$tmp"
  return "$rc"
}

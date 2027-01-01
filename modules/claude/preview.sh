#!/usr/bin/env bash
# claude preview: the project's directory, kind and version, git state and last commit, its open TODO.md
# items (highest priority first) and its recent Claude Code sessions (title or last prompt, age). Drawn from
# the cached row and cheap reads; `claude-projects show` (the full card, with test totals and CHANGELOG.md's
# Unreleased entries) is the claude-card action, since it takes seconds.

# claude::session_dir <dir>: where Claude Code keeps the transcripts of sessions started in <dir> (the path
# with every character other than letters, digits and - turned into -)
claude::session_dir() {
  local dir="${1//[^A-Za-z0-9-]/-}"
  printf '%s/projects/%s' "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" "$dir"
}

# claude::session_line <transcript>: "title<TAB>last prompt" from its custom-title and last-prompt records
claude::session_line() {
  command -v jq > /dev/null || return 0
  grep -E '^\{"type":"(custom-title|last-prompt)"' -- "$1" 2> /dev/null |
    jq -rs '[(map(select(.type == "custom-title"))[-1].customTitle // ""),
             (map(select(.type == "last-prompt"))[-1].lastPrompt // "" | gsub("\\s+"; " "))] | @tsv' 2> /dev/null
}

# claude::session_kept <file> <mtime> <size> <var>: claude::session_line, kept in $FZX_CACHE_DIR/claude/lines
# under the transcript's name with its mtime and size: a transcript runs to megabytes, and the preview reads
# five on every move. A changed file is read again
claude::session_kept() {
  local _sk_dir="$FZX_CACHE_DIR/claude/lines" _sk_key="$2 $3" _sk_have="" _sk_line="" _sk_tmp
  local _sk_file="$_sk_dir/${1##*/}"
  if [[ -r "$_sk_file" ]]; then
    { IFS= read -r _sk_have && IFS= read -r _sk_line; } < "$_sk_file"
    if [[ "$_sk_have" == "$_sk_key" ]]; then
      printf -v "$4" '%s' "$_sk_line"
      return 0
    fi
  fi
  _sk_line="$(claude::session_line "$1")"
  printf -v "$4" '%s' "$_sk_line"
  mkdir -p -- "$_sk_dir" 2> /dev/null && fzx::mktemp _sk_tmp 2> /dev/null || return 0
  printf '%s\n%s\n' "$_sk_key" "$_sk_line" > "$_sk_tmp" && mv -f -- "$_sk_tmp" "$_sk_file"
}

# claude::preview <dir>
claude::preview() {
  local dir="${1:-}" D=$'\e[2m' R=$'\e[0m' row cache
  [[ -d "$dir" ]] || { printf 'no such directory: %s\n' "$dir"; return 1; }
  local name kind version p1 overdue sessions src
  # the scan's cache (source.sh, which a preview callback does not load)
  cache="$FZX_CACHE_DIR/claude/projects"
  # split on \x1f: read folds runs of tabs (IFS whitespace), which would shift past empty fields
  row="$(awk -F'\t' -v OFS=$'\x1f' -v d="$dir" '$1 == d { $1 = $1; print; exit }' "$cache" 2> /dev/null)"
  IFS=$'\x1f' read -r _ name kind version _ _ _ _ _ p1 overdue _ sessions src <<< "$row"
  local c_text=$'\e['"${FZX_COLORS[claude_name]:-1;38;5;111}m" c_kind
  case "$kind" in
    git) c_kind=$'\e['"${FZX_COLORS[claude_mode_git]:-38;5;110}m" ;;
    dotbare) c_kind=$'\e['"${FZX_COLORS[claude_mode_dotbare]:-38;5;140}m" ;;
    plain) c_kind=$'\e['"${FZX_COLORS[claude_mode_plain]:-38;5;180}m" ;;
    *) c_kind="$D" ;;
  esac
  local l_dir l_remote l_todo l_clock remote
  fzx::require icons
  fzx::icon_label folder "$(fzx::tilde "$dir")" 1 l_dir
  printf '%s\n' "$l_dir"
  printf '  %s%s%s%s  %s%s%s' "$c_text" "${name:-${dir##*/}}" "$R" "$([[ "$src" == own ]] || printf '%s (sessions only)%s' "$D" "$R")" \
    "$c_kind" "${kind:-?}" "$R"
  [[ -n "$version" ]] && printf '  %s%s%s' "$D" "$version" "$R"
  printf '\n'
  if [[ "$kind" == git ]] || git -C "$dir" rev-parse --git-dir > /dev/null 2>&1; then
    if remote="$(git -C "$dir" remote get-url origin 2> /dev/null)"; then
      fzx::require remote
      fzx::remote_shown "$remote" remote
      fzx::icon_label remote "$remote" 2 l_remote
      printf '%s\n' "$l_remote"
    fi
    printf '\n'
    # `-- .`: a sub-project (its own CLAUDE.md inside a repo, ~/.shell's claude-project -p) shows its own
    # changes and commits; at a repository's top level that is the whole repository
    # captured whole, then cut: piped into head, git dies of SIGPIPE on a long status, which reads as a failure
    local status rc
    status="$(timeout 2 git --no-optional-locks -C "$dir" -c color.status=always status -sb -- . 2> /dev/null)" && rc=0 || rc=$?
    if ((rc == 124)); then
      printf '%s(status took too long)%s\n' "$D" "$R"
    elif [[ -n "$status" ]]; then
      head -n 10 <<< "$status"
    fi
    git -C "$dir" -c "color.decorate.tag=bold 117" -c color.diff.commit=252 log --color=always \
      --format='%C(white)%h%C(reset) %s %C(dim)%cr%C(reset)%C(auto)%d' -n 5 -- . 2> /dev/null
  fi
  local todo="$dir/TODO.md"
  if [[ -f "$todo" ]] && grep -q '^- \[[ ~]\]' "$todo"; then
    fzx::icon_label todo TODO 1 l_todo
    printf '\n%s %s(%s open' "$l_todo" "$D" "$(grep -c '^- \[[ ~]\]' "$todo")"
    ((${p1:-0})) && printf ', %s P1' "$p1"
    ((${overdue:-0})) && printf ', %s overdue' "$overdue"
    printf ')%s\n' "$R"
    grep -n '^- \[[ ~]\]' "$todo" | sed -E 's/^([0-9]+):- \[[ ~]\] \*\*(([^*]|\*[^*])+)\*\*.*\((p[123])\).*/\4\t\2\t\1/' |
      grep -E '^p[123]'$'\t' | sort -s -k1,1 | head -n 6 |
      awk -F'\t' -v d="$D" -v r="$R" -v c1=$'\e['"${FZX_COLORS[claude_p1]:-38;5;203}m" '
        { p = ($1 == "p1") ? c1 : ($1 == "p2") ? "\033['"${FZX_COLORS[white]:-38;5;255}"'m" : d; printf "  %s%s%s %s %s:%s%s\n", p, toupper($1), r, $2, d, $3, r }'
  fi
  # the newest transcripts of sessions started in the project's own directory
  local sdir f t title prompt mt size line
  sdir="$(claude::session_dir "$dir")"
  fzx::icon_label clock "Sessions" 1 l_clock
  printf '\n%s %s(%s)%s\n' "$l_clock" "$D" "${sessions:-0}" "$R"
  if [[ -d "$sdir" ]]; then
    while IFS=$'\t' read -r mt size f; do
      claude::session_kept "$f" "${mt%.*}" "$size" line
      # (not read: a tab is IFS whitespace, and a session without a title would have its prompt for one)
      title="${line%%$'\t'*}" prompt="${line#*$'\t'}"
      printf -v t '%(%F %H:%M)T' "${mt%.*}"
      printf '  %s%s%s  %s\n' "$D" "$t" "$R" "${title:-${prompt:0:80}}"
      [[ -n "$title" && -n "$prompt" ]] && printf '  %s%s%s\n' "$D" "${prompt:0:100}" "$R"
    done < <(find "$sdir" -maxdepth 1 -name '*.jsonl' -type f -printf '%T@\t%s\t%p\n' 2> /dev/null | sort -rn | head -n 5)
  elif ((${sessions:-0})); then
    printf '  %s(started in subdirectories)%s\n' "$D" "$R"
  else
    printf '  %snone%s\n' "$D" "$R"
  fi
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" claude
  claude::preview "$@"
}

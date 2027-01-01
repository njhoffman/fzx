#!/usr/bin/env bash
# shell source. Lines are "name<TAB>kind<TAB>display", by mode ($FZX_MODE):
#   commands   kind: command (on PATH, the first of each name), builtin or reserved (zsh's)
#   aliases    kind: alias, galias (global) or salias (suffix)
#   functions  kind: function; completion functions (_*) only with the completion toggle
#   params     kind: param; exported ones only with the exported toggle
#   matches    kind: match; the completions of a command line, from the files FZX_SHELL_MATCHES names (shell::matches)
#   problems   kind: problem:RULE:LINE:WORD; what zsh-complete's lint found wrong with completions (problems.sh)
#   zstyles    kind: zstyle; the name is the whole zstyle command; :completion: contexts only with the compsys toggle;
#              by style or by pattern ($FZX_SORT)
# Aliases, functions, parameters, builtins and reserved words come from the zsh dump (dump.zsh) that
# shell/fzx.zsh writes at the first prompt and its shell widget before it opens the module, used while
# younger than FZX_SHELL_DUMP_TTL (else read again from an interactive zsh). The environment is the one
# fzx started with: $FZX_SESSION_DIR/data/env (module.sh saves it), else this process's. Values of
# parameters whose names match FZX_SHELL_SECRETS, or with a password or a token in a URL, are masked (in aliases and functions only the secret itself); the reveal toggle shows exported ones.

SHELL_MOD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./problems.sh
source "$SHELL_MOD_DIR/problems.sh"

# shell::dump_dir <var>
shell::dump_dir() { printf -v "$1" '%s/shell' "$FZX_STATE_DIR"; }

# shell::dump <var>: the dump's file, fresh enough, or read now from an interactive zsh; fails without one
shell::dump() {
  local _dir _age
  shell::dump_dir _dir
  printf -v "$1" '%s/dump.tsv' "$_dir"
  if [[ -s "$_dir/dump.tsv" ]]; then
    _age=$((EPOCHSECONDS - $(stat -c %Y -- "$_dir/dump.tsv")))
    ((_age < ${FZX_SHELL_DUMP_TTL:-86400})) && return 0
  fi
  command -v zsh > /dev/null || return 1
  # setsid: an interactive zsh takes the terminal (its foreground process group), which would stop fzf
  timeout 20 setsid -w zsh -ic "source ${SHELL_MOD_DIR@Q}/dump.zsh; fzx-shell-dump-file" < /dev/null > /dev/null 2>&1
  [[ -s "$_dir/dump.tsv" ]] || { printf 'shell: could not read the shell from zsh -ic\n' >&2; return 1; }
}

# shell::split <line> <var...>: the line's tab-separated fields into the variables, the last one taking the
# rest; unlike `IFS=$'\t' read`, which merges a run of tabs (tab is IFS whitespace), empty fields are kept
shell::split() {
  local _l="$1" _v
  shift
  for _v; do
    if (($# > 1)) && [[ "$_l" == *$'\t'* ]]; then
      printf -v "$_v" '%s' "${_l%%$'\t'*}"
      _l="${_l#*$'\t'}"
    else
      printf -v "$_v" '%s' "$_l"
      _l=""
    fi
    shift
  done
}

# shell::secret <name> <value>: the name matches FZX_SHELL_SECRETS, or the value has a URL with a password or a token in it
# (both as dump.zsh has them)
shell::secret() {
  local re="${FZX_SHELL_SECRETS:-TOKEN|SECRET|PASSWORD|PASSWD|PASSPHRASE|CREDENTIAL|API_?KEY|_KEY\$|PASS\$|(^|_)PAT\$}"
  local url='://[^/@[:space:]]*:[^/@[:space:]]+@|[Hh][Tt][Tt][Pp][Ss]?://[^/@[:space:]]+@'
  [[ "${1^^}" =~ $re || "$2" =~ $url ]]
}

# shell::env: the environment fzx started with, "name<TAB>value" (tabs, newlines and backslashes in values
# escaped as \t, \n and \\)
shell::env() {
  local file="${FZX_SESSION_DIR:+$FZX_SESSION_DIR/data/env}" n v
  if [[ -n "$file" && -f "$file" ]]; then
    while IFS= read -r -d '' v; do
      n="${v%%=*}" v="${v#*=}"
      v="${v//\\/\\\\}" v="${v//$'\t'/\\t}" v="${v//$'\n'/\\n}"
      printf '%s\t%s\n' "$n" "$v"
    done < "$file"
  else
    for n in $(compgen -e); do
      v="${!n}"
      v="${v//\\/\\\\}" v="${v//$'\t'/\\t}" v="${v//$'\n'/\\n}"
      printf '%s\t%s\n' "$n" "$v"
    done
  fi
}

# shell::save_env <file>: this process's environment (fzx's, before fzf adds its own), NUL-separated and
# owner-only, without the variables fzx itself exports
shell::save_env() {
  local n tmp
  fzx::mktemp tmp || return 1
  (
    umask 077
    for n in $(compgen -e); do
      [[ "$n" =~ ^FZX_(ROOT|RUNTIME_DIR|STATE_DIR|CONFIG_DIR|CACHE_DIR|MODULE_PATH|LOG_LEVEL|LOG_FILE|SESSION|SESSION_DIR|MODE|MODULE|MODULE_DIR|TOGGLES|SORT|STATS|STATS_FILE|SPLIT_PANE|DIRSTACK)$ ]] && continue
      printf '%s=%s\0' "$n" "${!n}"
    done > "$tmp" && mv -f -- "$tmp" "$1"
  )
}

# shell::path_commands: "name<TAB>path" for the first executable of each name on PATH
shell::path_commands() {
  local d dirs=()
  IFS=: read -ra dirs <<< "$PATH"
  for d in "${dirs[@]}"; do
    [[ -n "$d" && -d "$d" ]] && find -L "$d" -maxdepth 1 -type f -executable -printf '%f\t%p\n' 2> /dev/null
  done | awk -F'\t' '!seen[$1]++'
}

# the colors, as awk -v options (empty under NO_COLOR)
shell::colors() {
  local -A c=(
    [name]="${FZX_COLORS[shell_name]:-1;38;5;117}" [kind]="${FZX_COLORS[shell_kind]:-38;5;180}"
    [picon]="${FZX_COLORS[shell_param_icon]:-38;5;66}"
    [value]="${FZX_COLORS[shell_value]:-38;5;250}" [dim]="${FZX_COLORS[dim]:-38;5;244}"
    [export]="${FZX_COLORS[shell_export]:-38;5;75}" [masked]="${FZX_COLORS[shell_masked]:-38;5;203}"
    [context]="${FZX_COLORS[shell_context]:-38;5;109}"
  )
  local k
  for k in "${!c[@]}"; do
    if [[ -n "${NO_COLOR:+x}" ]]; then printf -- '-v\nc_%s=\n' "$k"; else printf -- '-v\nc_%s=\e[%sm\n' "$k" "${c[$k]}"; fi
  done
  if [[ -n "${NO_COLOR:+x}" ]]; then printf -- '-v\nr=\n'; else printf -- '-v\nr=\e[0m\n'; fi
}

# awk helpers shared by the modes: unq (the value without the single quotes zsh's (q+) put around a plain
# one), cut (one line, at most 160 characters)
SHELL_AWK_LIB='
  function unq(v) { if (v ~ /^'"'"'[^'"'"']*'"'"'$/) return substr(v, 2, length(v) - 2); return v }
  function cut(v) { gsub(/\t/, " ", v); return length(v) > 160 ? substr(v, 1, 159) "…" : v }
  function pad(s, w) { return length(s) >= w ? s " " : s sprintf("%" (w - length(s) + 1) "s", "") }
  # padded, the color ending with the text, so the sorted column'"'"'s underline does not run through the padding
  function cell(c, s, w,   p) { p = pad(s, w); return c s r substr(p, length(s) + 1) }'

shell::commands() {
  local dump="" opts=()
  mapfile -t opts < <(shell::colors)
  shell::dump dump 2> /dev/null || dump=""
  {
    shell::path_commands | LC_ALL=C sort -t $'\t' -k1,1 | awk -F'\t' '{ print "command\t" $1 "\t" $2 }'
    [[ -n "$dump" ]] && awk -F'\t' '$1 == "builtin" || $1 == "reserved" { print $1 "\t" $2 "\t" }' "$dump"
  } | awk -F'\t' "${opts[@]}" -v home="$HOME" "$SHELL_AWK_LIB"'
    { p = $3; if (index(p, home "/") == 1) p = "~" substr(p, length(home) + 1)
      kind = $1 == "command" ? "" : $1
      printf "%s\t%s\t%s%s%s %s%s%s%s\n", $2, $1, c_name, pad($2, 28), r, c_kind, (kind != "" ? pad(kind, 9) : ""), r, c_dim p r }'
}

shell::aliases() {
  local dump opts=()
  shell::dump dump || return
  mapfile -t opts < <(shell::colors)
  awk -F'\t' "${opts[@]}" "$SHELL_AWK_LIB"'
    $1 == "alias" { kind = $2 == "global" ? "galias" : $2 == "suffix" ? "salias" : "alias"
      printf "%s\t%s\t%s%s%s %s%s%s%s\n", $3, kind, c_name, pad($3, 20), r,
        (kind != "alias" ? c_kind $2 " " r : ""), c_value, cut(unq($4)), r }' "$dump"
}

shell::functions() {
  local dump opts=() all=0
  shell::dump dump || return
  [[ " ${FZX_TOGGLES:-} " == *" completion "* ]] && all=1
  mapfile -t opts < <(shell::colors)
  awk -F'\t' "${opts[@]}" -v all="$all" -v home="$HOME" "$SHELL_AWK_LIB"'
    $1 == "function" && (all || substr($2, 1, 1) != "_") {
      f = $3; if (index(f, home "/") == 1) f = "~" substr(f, length(home) + 1)
      printf "%s\tfunction\t%s%s%s %s%s%s%s\n", $2, c_name, pad($2, 32), r, ($4 == 1 ? c_kind "autoload " r : ""), c_dim, f, r }' "$dump"
}

# shell::param_rows: "name<TAB>type<TAB>value<TAB>masked" for every parameter: the dump's, with the
# exported ones' values (and any the dump lacks) from the environment fzx started with; secret ones
# (shell::secret) masked ("1") unless reveal is on and the value is exported
shell::param_rows() {
  local dump="" reveal=0 n v masked only="${1:-}"
  shell::dump dump 2> /dev/null || dump=""
  [[ " ${FZX_TOGGLES:-} " == *" reveal "* ]] && reveal=1
  {
    while IFS=$'\t' read -r n v; do
      # one name (any case, so a tied pair's other half comes too): the preview's lookup
      [[ -z "$only" || "${n,,}" == "${only,,}" ]] || continue
      masked=0
      shell::secret "$n" "$v" && masked=1
      ((masked && !reveal)) && v=""
      ((masked && reveal)) && masked=0
      printf 'E\t%s\t%s\t%s\n' "$n" "$v" "$masked"
    done < <(shell::env)
    [[ -n "$dump" ]] && awk -F'\t' -v only="${only,,}" '$1 == "param" && (only == "" || tolower($2) == only) { print "D\t" $2 "\t" $3 "\t" $4 "\t" $5 }' "$dump"
  } | awk -F'\t' 'BEGIN { OFS = "\t" }
      $1 == "E" { env[$2] = 1; ev[$2] = $3; em[$2] = $4; order[++n] = $2; next }
      { if ($2 in env) { if ($3 !~ /export/) $3 = $3 "-export"; seen[$2] = 1; type[$2] = $3; next }
        print $2, $3, $4, $5 }
      END { for (i = 1; i <= n; i++) { k = order[i]; print k, (k in type ? type[k] : "scalar-export"), "\001" ev[k], em[k] } }' |
    LC_ALL=C sort -t $'\t' -k1,1
}

shell::params() {
  local opts=() only=0
  [[ " ${FZX_TOGGLES:-} " == *" exported "* ]] && only=1
  mapfile -t opts < <(shell::colors)
  fzx::require icons
  fzx::icon_vars param_array param_assoc param_int param_float param_scalar
  # environment values are raw (marked by \001), the dump's quoted as zsh reads them back
  # the type as an icon before the name (no icons: the word, after it)
  shell::param_rows | awk -F'\t' "${opts[@]}" "${FZX_ICON_VARS[@]}" -v only="$only" "$SHELL_AWK_LIB"'
    only && $2 !~ /export/ { next }
    { t = $2; ex = t ~ /export/; sub(/-.*/, "", t); if (t == "association") t = "assoc"; if (t == "integer") t = "int"
      i = t == "array" ? icon_param_array : t == "assoc" ? icon_param_assoc : t == "int" ? icon_param_int : t == "float" ? icon_param_float : icon_param_scalar
      v = $3; if (substr(v, 1, 1) == "\001") v = substr(v, 2); else v = unq(v)
      shown = $4 == 1 ? c_masked "(masked)" r : c_value cut(v) r
      printf "%s\tparam\t%s%s%s%s%s%s\n", $1, (i != "" ? c_picon i r " " : ""), (ex ? c_export : c_name), pad($1, 28), r,
        (i != "" ? "" : " " c_kind pad(t, 6) r " "), shown }'
}

# shell::zsh_complete <var>: the zsh-complete command (FZX_SHELL_ZSH_COMPLETE, on PATH, ~/.shell's); fails
# when there is none
shell::zsh_complete() {
  local _z="${FZX_SHELL_ZSH_COMPLETE:-}"
  [[ -n "$_z" ]] || _z="$(command -v zsh-complete 2> /dev/null)" || _z="${SHELL_ROOT:-$HOME/.shell}/scripts/zsh-complete"
  printf -v "$1" '%s' "$_z"
  [[ -x "$_z" ]]
}

# shell::completions_file <var>: where zsh-complete's list is kept
shell::completions_file() { printf -v "$1" '%s/shell/completions.tsv' "${FZX_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/fzx}"; }

# shell::completions_refresh: ask zsh-complete for every binding (`list --tsv`: kind, command, source,
# function, path, upstream, revision, updated, sources) into the cache; the old list stays when it fails
shell::completions_refresh() {
  local z file tmp
  shell::zsh_complete z || { printf 'shell: zsh-complete not found (FZX_SHELL_ZSH_COMPLETE)\n' >&2; return 1; }
  shell::completions_file file
  mkdir -p -- "${file%/*}" || return 1
  fzx::mktemp tmp || return 1
  if (cd ~ && NO_COLOR=1 "$z" list --tsv) > "$tmp" 2> /dev/null && grep -q $'^kind\tcommand\t' <<< "$(head -1 "$tmp")"; then
    mv -f -- "$tmp" "$file"
  else
    rm -f -- "$tmp"
    printf 'shell: zsh-complete list --tsv failed\n' >&2
    return 1
  fi
}

# shell::completions_refresh_bg: shell::completions_refresh detached (a session of its own: fzf ending a reload
# does not end it), once at a time (the lock holds its pid, written a moment after the lock is made: one without a
# pid is a refresh just starting; a dead one's, or one still without after 10s, is taken over); when it is done
# the session's fzf, if it is still there, reloads. False when one is already running
shell::completions_refresh_bg() {
  local file lock pid="" sock="" made
  shell::completions_file file
  lock="$file.lock"
  mkdir -p -- "${file%/*}" || return 1
  if ! mkdir -- "$lock" 2> /dev/null; then
    read -r pid < "$lock/pid" 2> /dev/null
    if [[ -n "$pid" ]]; then
      kill -0 "$pid" 2> /dev/null && return 1
    else
      made="$(stat -c %Y -- "$lock" 2> /dev/null)" && ((EPOCHSECONDS - made < 10)) && return 1
    fi
    rm -rf -- "$lock"
    mkdir -- "$lock" 2> /dev/null || return 1
  fi
  [[ -n "${FZX_SESSION_DIR:-}" ]] && sock="$FZX_SESSION_DIR/fzf.sock"
  # shellcheck disable=SC2016  # the inner script's own variables
  setsid -f bash -c '
    dir="$1" lock="$2" sock="$3"
    printf "%s\n" "$$" > "$lock/pid"
    trap "rm -rf -- \"$lock\"" EXIT
    source "$dir/../../lib/core.sh" && fzx::require log config && fzx::config_load "$dir" shell && source "$dir/source.sh"
    shell::completions_refresh || exit
    [[ -n "$sock" && -S "$sock" ]] || exit 0
    fzx::require opts
    command curl -s -m 2 --unix-socket "$sock" -X POST http://localhost --data-binary "track-current+reload-sync($(fzx::cb source))"
  ' _ "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" "$lock" "$sock" < /dev/null > /dev/null 2>&1
}

# shell::completions_rows: the cached list, one row per command: "name<TAB>provider<TAB>function<TAB>path<TAB>
# upstream<TAB>revision<TAB>bindings<TAB>sources", the main function the command's own (_name) when it has several. Older
# than FZX_SHELL_COMPLETIONS_TTL it is served still and read again in the background (zsh-complete takes
# minutes); only a missing list is waited for
shell::completions_rows() {
  local file mtime
  shell::completions_file file
  if [[ ! -s "$file" ]]; then
    shell::completions_refresh || return 1
  else
    mtime="$(stat -c %Y -- "$file" 2> /dev/null)" || mtime=0
    ((EPOCHSECONDS - mtime < ${FZX_SHELL_COMPLETIONS_TTL:-86400})) || shell::completions_refresh_bg || :
  fi
  awk -F'\t' -v OFS='\t' '
    $1 != "active" { next }
    {
      if (!($2 in n)) order[++k] = $2
      n[$2]++
      if (!($2 in main) || $4 == "_" $2) { main[$2] = $4; prov[$2] = $3; path[$2] = $5; up[$2] = $6; rev[$2] = $7; from[$2] = $9 }
    }
    END { for (i = 1; i <= k; i++) { c = order[i]; print c, prov[c], main[c], path[c], up[c], rev[c], n[c], from[c] } }' "$file"
}

# shell::completions: the rows, the commands you have (on PATH, aliases, functions) unless the all toggle
# is on: name, source (curated ones and the system's in their colors), how many sources have a completion for it
# (this one among them; empty with a zsh-complete before 0.6), how many problems lint knows, file; by name (FZX_SORT=name, the default) or
# by source, or the most problems first, the names of each in order. The function is in the preview
shell::completions() {
  local dump="" opts=() all=0 sort="${FZX_SORT:-name}" by=("-k2,2") own="${FZX_COLORS[shell_provider_own]:-38;5;114}" sys="${FZX_COLORS[shell_provider_system]:-38;5;244}"
  local other="${FZX_COLORS[shell_provider]:-38;5;180}" bad="${FZX_COLORS[shell_problem_error]:-38;5;203}" odd="${FZX_COLORS[shell_problem_format]:-38;5;180}" problems file
  # no list and none to be had is a failure, not an empty list
  shell::completions_file file
  [[ -s "$file" ]] || shell::completions_refresh || return 1
  [[ " ${FZX_TOGGLES:-} " == *" all "* ]] && all=1
  [[ -n "${NO_COLOR:+x}" ]] && own="" sys="" other="" bad="" odd=""
  mapfile -t opts < <(shell::colors)
  [[ "$sort" == source ]] && by=("-k1,1" "-k2,2")
  [[ "$sort" == problems ]] && by=("-k1,1nr" "-k2,2")
  # (without a run of its lint there is no number)
  shell::problems_refresh 2> /dev/null || :
  shell::problems_file problems
  fzx::require header
  fzx::header_print 2 "${sort^^}" NAME 29 0 SOURCE 21 0 SRCS 4 1 PROB 5 1 "" 0 0 FILE 0 0
  ((all)) || shell::dump dump 2> /dev/null || dump=""
  {
    if ((!all)); then
      shell::path_commands | cut -f1 | sed 's/^/H\t/'
      [[ -n "$dump" ]] && awk -F'\t' '$1 == "alias" { print "H\t" $3 } $1 == "function" && substr($2, 1, 1) != "_" { print "H\t" $2 }' "$dump"
    fi
    [[ -s "$problems" ]] && awk -F'\t' 'FNR > 1 { print "P\t" $3 "\t" $1 }' "$problems"
    shell::completions_rows | sed 's/^/R\t/'
  } | awk -F'\t' "${opts[@]}" -v all="$all" -v home="$HOME" -v own="$own" -v sys="$sys" -v other="$other" -v bad="$bad" -v odd="$odd" -v sort="$sort" -v hl="${FZX_COLORS[sorted]:-}" "$SHELL_AWK_LIB"'
    BEGIN { on = hl != "" && r != "" ? "\033[" hl "m" : ""; if (sort == "name") c_name = c_name on }
    $1 == "H" { have[$2] = 1; next }
    $1 == "P" { wrong[$2]++; if ($3 == "error") broken[$2] = 1; next }
    all || ($2 in have) {
      p = $5; if (index(p, home "/") == 1) p = "~" substr(p, length(home) + 1)
      pc = $3 ~ /^(static|generated|local|source)$/ ? own : $3 == "system" ? sys : other
      pc = (pc == "" ? "" : "\033[" pc "m") (sort == "source" ? on : "")
      n = $9 == "" ? "" : split($9, from, ",")
      m = wrong[$2] + 0; mc = $2 in broken ? bad : odd; mc = mc == "" ? "" : "\033[" mc "m"
      printf "%s\t%s\tcompletion\t%s %s %s%4s%s %s%5s%s  %s%s%s\n", (sort == "problems" ? m : $3), $2, cell(c_name, $2, 28), cell(pc, $3, 20),
        (n > 1 ? "" : c_dim), n, (n > 1 ? "" : r), (m ? mc (sort == "problems" ? on : "") : ""), (m ? m : ""), (m ? r : ""), c_dim, p, r
    }' | LC_ALL=C sort -t $'\t' "${by[@]}" | cut -f2-
}

# shell::zstyles_file <var>: the zstyles' dump. shell/fzx.zsh keeps it current (from the second prompt on, and
# whenever fzx starts from the shell), so it is used at any age: an interactive zsh, asked only when there is none,
# lacks what plugins set after the first prompt
shell::zstyles_file() {
  local _dir
  shell::dump_dir _dir
  printf -v "$1" '%s/zstyles.tsv' "$_dir"
  [[ -s "$_dir/zstyles.tsv" ]] && return 0
  command -v zsh > /dev/null || return 1
  # setsid: as in shell::dump
  timeout 20 setsid -w zsh -ic "source ${SHELL_MOD_DIR@Q}/dump.zsh; fzx-zstyles-dump-file" < /dev/null > /dev/null 2>&1
  [[ -f "$_dir/zstyles.tsv" ]] || { printf 'shell: could not read the zstyles from zsh -ic\n' >&2; return 1; }
}

# awk: zcmd(), the zstyle command of a dump line (a masked one without its value), the row's id
# shellcheck disable=SC2016  # awk's fields
SHELL_AWK_ZCMD='function zcmd() { return "zstyle " ($4 == 1 ? "-e " : "") (unq($3) ~ /^-/ ? "- " : "") $3 " " $2 ($6 != "" ? " " $6 : "") }'

# shell::zstyles: sorted by style (FZX_SORT=style, the default), the dump's order, which is the order zsh tries the
# patterns of a style in; or by pattern, the styles of each in order
shell::zstyles() {
  local file opts=() only=0 sort="${FZX_SORT:-style}" by=(cat)
  shell::zstyles_file file || return
  [[ " ${FZX_TOGGLES:-} " == *" compsys "* ]] && only=1
  mapfile -t opts < <(shell::colors)
  [[ "$sort" == pattern ]] && by=(sort -s -t $'\t' "-k1,1")
  fzx::require header
  fzx::header_print 2 "${sort^^}" STYLE 21 0 PATTERN 33 0 VALUE 0 0
  # the sort key (the pattern) goes first, and is cut off after
  awk -F'\t' "${opts[@]}" -v only="$only" -v sort="$sort" -v hl="${FZX_COLORS[sorted]:-}" "$SHELL_AWK_LIB$SHELL_AWK_ZCMD"'
    BEGIN { on = hl != "" && r != "" ? "\033[" hl "m" : ""; if (sort == "pattern") c_context = c_context on; else c_name = c_name on }
    $1 != "zstyle" || (only && unq($3) !~ /^:completion:/) { next }
    { printf "%s\t%s\tzstyle\t%s %s %s%s\n", unq($3), zcmd(), cell(c_name, unq($2), 20), cell(c_context, unq($3), 32),
        ($4 == 1 ? c_kind "eval " r : ""), ($5 == 1 ? c_masked "(masked)" r : c_value cut(unq($6)) r) }' "$file" |
    LC_ALL=C "${by[@]}" | cut -f2- | fzx::or_note 2 "no zstyles set"
}

# shell::matches: the completions a zsh is making of its command line, in the directory FZX_SHELL_MATCHES (~/.shell's
# completion-view makes it, and removes it when fzx ends): about ("key<TAB>value": line, directory, command, function,
# file; when it is done raw, raw_ms, list, list_ms, state), rows ("word<TAB>group<TAB>tag<TAB>text"), before (earlier
# lookups) and done, the last to be written, which is waited for. The word, its group, its description
shell::matches() {
  local dir="${FZX_SHELL_MATCHES:-}" opts=() state="" i
  [[ -d "$dir" ]] || { printf 'shell: no completions to show (FZX_SHELL_MATCHES): this mode opens from the shell\n' >&2; return 1; }
  for ((i = 0; i < 1300; i++)); do
    [[ -e "$dir/done" || ! -d "$dir" ]] && break
    sleep 0.05
  done
  state="$(awk -F'\t' '$1 == "state" { print $2 }' "$dir/about" 2> /dev/null)"
  mapfile -t opts < <(shell::colors)
  fzx::require header
  fzx::header_print 2 "" MATCH 33 0 GROUP 21 0 DESCRIPTION 0 0
  [[ ! -s "$dir/rows" ]] || awk -F'\t' "${opts[@]}" "$SHELL_AWK_LIB"'
    {
      text = $4
      if (index(text, $1) == 1) text = substr(text, length($1) + 1)
      sub(/^[ ]*(--|:)?[ ]+/, "", text)
      printf "%s\tmatch:%s\t%s %s %s\n", $1, NR, cell(c_name, $1, 32), cell(c_kind, $2, 20), text
    }' "$dir/rows"
  [[ -s "$dir/rows" ]] || fzx::or_note 2 "$([[ "$state" == timeout ]] && echo "not done after a minute" || echo "no completions")" < /dev/null
}

shell::source() {
  case "${FZX_MODE:-commands}" in
    commands) shell::commands ;;
    aliases) shell::aliases ;;
    functions) shell::functions ;;
    params) shell::params ;;
    completions)
      fzx::noted -h "${FZX_SORT_HEADER:-0}" 2 "$([[ " ${FZX_TOGGLES:-} " == *" all "* ]] && echo "no completions" || echo "no completions of installed commands")" \
        shell::completions
      ;;
    zstyles) shell::zstyles ;;
    matches) shell::matches ;;
    problems) shell::problems ;;
    *)
      printf 'shell: unknown mode: %s\n' "$FZX_MODE" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" shell
  shell::source "$@"
}

#!/usr/bin/env bash
# shell preview, by kind: a command's locations on PATH, then its tldr page (else its man page); a zsh
# builtin's entry in zshbuiltins(1); an alias's expansion and what its first word is; a function's
# definition (else its source file); a parameter's type and whole value (arrays an element a line,
# associations key -> value, *PATH scalars a directory a line); a zstyle's command, the other patterns its style
# is set for and its entry in zshcompsys(1)

# shellcheck source=./source.sh
source "$(dirname "${BASH_SOURCE[0]}")/source.sh"
# shellcheck source=../../lib/render.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/render.sh"
# shellcheck source=./completion_facts.sh
source "$(dirname "${BASH_SOURCE[0]}")/completion_facts.sh"

# shell::zsh_code: stdin highlighted as zsh (bat), within the preview's width
shell::zsh_code() { FZF_PREVIEW_COLUMNS="${FZF_PREVIEW_COLUMNS:-80}" fzx::render_text --language zsh --style plain; }

# shell::help <name>: the tldr page, else the man page rendered at the preview's width; fails with neither
shell::help() {
  local cols="${FZF_PREVIEW_COLUMNS:-80}" page
  command -v tldr > /dev/null && command tldr --color always -- "$1" 2> /dev/null && return 0
  page="$(MANWIDTH="$cols" command man -- "$1" 2> /dev/null | command col -bx)" || return 1
  [[ -n "$page" ]] || return 1
  fzx::render_text --language man --style plain <<< "$page"
}

# shell::man_page <page> <var>: the file with the man page rendered at the preview's width, kept in
# $FZX_CACHE_DIR/shell (rendering zsh's takes ~0.4s) until zsh changes; fails when there is no such page
shell::man_page() {
  local _w="${FZF_PREVIEW_COLUMNS:-80}" _page _zsh _tmp
  _page="$FZX_CACHE_DIR/shell/$1.$_w"
  _zsh="$(type -P zsh 2> /dev/null)" || _zsh=""
  if [[ ! -s "$_page" || (-n "$_zsh" && "$_zsh" -nt "$_page") ]]; then
    mkdir -p -- "${_page%/*}" && fzx::mktemp _tmp || return 1
    MANWIDTH="$_w" command man "$1" 2> /dev/null | command col -bx > "$_tmp"
    if [[ -s "$_tmp" ]]; then mv -f -- "$_tmp" "$_page"; else rm -f -- "$_tmp"; return 1; fi
  fi
  printf -v "$2" '%s' "$_page"
}

# shell::builtin_doc <name>: the builtin's entry in zshbuiltins(1): from its heading to the next one
shell::builtin_doc() {
  local page
  shell::man_page zshbuiltins page || return 0
  awk -v n="$1" '
    /^       [^ ]/ { if (on && $1 != n) exit; if ($1 == n) on = 1 }
    on { sub(/^       /, ""); print }' "$page"
}

# shell::dump_line <kind> <name>: the dump's line for it
shell::dump_line() {
  local dump
  shell::dump dump 2> /dev/null || return 1
  awk -F'\t' -v k="$1" -v n="$2" '$1 == k && $(k == "alias" ? 3 : 2) == n { print; exit }' "$dump"
}

# shell::unquote <zsh-quoted value>: the value(s) zsh reads back, one per line (an association's as
# "key -> value"); the quoted text itself without zsh
shell::unquote() {
  if ! command -v zsh > /dev/null; then
    printf '%s\n' "$1"
    return 0
  fi
  # the dump is the user's own shell's, written owner-only: zsh reads its quoting back
  command zsh -f -c '
    if [[ "$2" == association ]]; then typeset -A v; eval "v=$1"; for k in ${(ko)v}; do print -r -- "$k -> ${v[$k]}"; done
    elif [[ "$2" == array ]]; then eval "v=$1"; print -rl -- "${v[@]}"
    else eval "v=$1"; print -r -- "$v"; fi' _ "$1" "$2"
}

shell::preview_command() {
  local name="$1" kind="$2" b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m' p t line
  [[ -n "${NO_COLOR:+x}" ]] && b="" d="" r=""
  case "$kind" in
    builtin)
      printf '%s%s%s  %szsh builtin%s\n\n' "$b" "$name" "$r" "$d" "$r"
      shell::builtin_doc "$name"
      return 0
      ;;
    reserved)
      printf '%s%s%s  %szsh reserved word (zshmisc(1))%s\n' "$b" "$name" "$r" "$d" "$r"
      return 0
      ;;
  esac
  printf '%s%s%s\n' "$b" "$name" "$r"
  # every one on PATH (the first one runs), with where a link leads
  while IFS= read -r p; do
    t=""
    [[ -L "$p" ]] && t="  -> $(readlink -f -- "$p")"
    printf '%s%s%s\n' "$p" "$d$t" "$r"
  done < <(type -ap -- "$name" 2> /dev/null | awk '!seen[$0]++')
  # whatis matches any case: the name's own page, section 1 first
  line="$(command man -f -- "$name" 2> /dev/null | awk -v n="$name" 'index($0, n " (") == 1' | sort -t'(' -k2,2 | head -1)"
  [[ -n "$line" ]] && printf '%s%s%s\n' "$d" "$line" "$r"
  printf '\n'
  shell::help "$name" || printf '%sno tldr or man page%s\n' "$d" "$r"
}

shell::preview_alias() {
  local name="$1" kind line value first _k _n b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m' p
  [[ -n "${NO_COLOR:+x}" ]] && b="" d="" r=""
  line="$(shell::dump_line alias "$name")" || return 0
  shell::split "$line" _k kind _n value
  value="$(shell::unquote "$value")"
  # as it would be defined: single-quoted
  printf "alias %s%s%s='%s'\n" "$([[ "$kind" == global ]] && echo '-g ')" "$([[ "$kind" == suffix ]] && echo '-s ')" "$name" \
    "${value//\'/\'\\\'\'}" | shell::zsh_code
  # what the first word is: another alias, a function, a builtin or a command
  first="${value%%[[:space:]]*}"
  [[ -n "$first" && "$first" != "$name" ]] || return 0
  printf '\n%sruns%s %s%s%s' "$d" "$r" "$b" "$first" "$r"
  if line="$(shell::dump_line alias "$first")" && [[ -n "$line" ]]; then
    printf '  %san alias%s\n' "$d" "$r"
  elif line="$(shell::dump_line function "$first")" && [[ -n "$line" ]]; then
    printf '  %sa function%s\n' "$d" "$r"
  elif line="$(shell::dump_line builtin "$first")" && [[ -n "$line" ]]; then
    printf '  %sa zsh builtin%s\n' "$d" "$r"
  elif p="$(type -P -- "$first")"; then
    printf '  %s%s%s\n\n' "$d" "$p" "$r"
    shell::help "$first" || :
  else
    printf '  %snot found%s\n' "$d" "$r"
  fi
}

shell::preview_function() {
  local name="$1" line file auto dir body _k _n d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && d="" r=""
  line="$(shell::dump_line function "$name")" || return 0
  shell::split "$line" _k _n file auto
  [[ -n "$file" ]] && printf '%s%s%s%s\n\n' "$d" "$(fzx::tilde "$file")" "$([[ "$auto" == 1 ]] && echo '  (autoload, not loaded yet)')" "$r"
  shell::dump_dir dir
  # its definition as `functions` printed it (non-completion functions), else its file. It ends where the next one
  # begins: a } alone on its line may be a heredoc's, in the middle of it
  body="$(awk -v n="$name" '(NR == 1 || prev ~ /^}/) && /^[^ \t].* \(\) \{$/ { if (on) exit; on = $0 == n " () {" }
    on { print } { prev = $0 }' "$dir/functions.zsh" 2> /dev/null)"
  if [[ -n "$body" ]]; then
    printf '%s\n' "$body" | shell::zsh_code
  elif [[ -f "$file" ]]; then
    shell::zsh_code < "$file"
  else
    printf '%sno definition saved (completion functions are listed by name only)%s\n' "$d" "$r"
  fi
}

# shell::lines <name>: stdin, a *PATH value a directory a line
shell::lines() {
  if [[ "$1" == *PATH ]]; then tr ':' '\n'; else cat; fi
}

# shell::param_flags <type>: a parameter's ${(t)} words as the attributes they mean, comma-separated (its
# kind, the first word, left out)
shell::param_flags() {
  local -a words out=()
  local w
  IFS=- read -ra words <<< "$1"
  for w in "${words[@]:1}"; do
    case "$w" in
      export) out+=(exported) ;;
      special) out+=("special (zsh's own)") ;;
      hide | hideval) [[ " ${out[*]} " == *" hidden "* ]] || out+=(hidden) ;;
      left | right_blanks | right_zeros) out+=("padded ($w)") ;;
      lower) out+=(lowercased) ;;
      upper) out+=(uppercased) ;;
      tag) out+=(tagged) ;;
      *) out+=("$w") ;;
    esac
  done
  local IFS=,
  w="${out[*]}"
  printf '%s' "${w//,/, }"
}

# shell::param_code <name> <base type> <value quoted as zsh reads it>: its size first ("12 elements"), then the
# assignment that gives the value, one element to a line, a *PATH one directory to a line: what the preview
# highlights as zsh. One zsh for both
shell::param_code() {
  command zsh -f -c '
    n=$1; t=$2
    if [[ $t == association ]]; then typeset -A s; eval "s=$3"; print -r -- "$#s keys"
    elif [[ $t == array ]]; then eval "s=$3"; print -r -- "$#s elements"
    else eval "s=$3"; print -r -- "$#s characters"; fi
    if [[ $t == association ]]; then
      typeset -A v; eval "v=$3"; print -r -- "$n=("
      for k in ${(ko)v}; do print -r -- "  [${(q+)k}]=${(q+)v[$k]}"; done
      print -r -- ")"
    elif [[ $t == array ]]; then
      eval "v=$3"; print -r -- "$n=("
      for e in "${v[@]}"; do print -r -- "  ${(q+)e}"; done
      print -r -- ")"
    else
      eval "v=$3"
      if [[ $n == *PATH && $v == *:* ]]; then
        p=("${(@s/:/)v}"); print -r -- "$n=${(q+)p[1]}:\\"
        for ((i = 2; i < $#p; i++)); do print -r -- "${(q+)p[i]}:\\"; done
        print -r -- "${(q+)p[-1]}"
      else
        print -r -- "$n=${(q+)v}"
      fi
    fi' _ "$1" "$2" "$3"
}

shell::preview_param() {
  local name="$1" b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m' type value hidden base _n flags
  local rows row size="" other from=dump
  [[ -n "${NO_COLOR:+x}" ]] && b="" d="" r=""
  rows="$(shell::param_rows "$name")"
  row="$(awk -F'\t' -v n="$name" '$1 == n { print; exit }' <<< "$rows")"
  shell::split "$row" _n type value hidden
  [[ -n "$type" ]] || return 0
  base="${type%%-*}"
  flags="$(shell::param_flags "$type")"
  printf '%s%s%s\n\n' "$b" "$name" "$r"
  printf '%stype%s      %s\n' "$d" "$r" "$base"
  [[ -n "$flags" ]] && printf '%sflags%s     %s\n' "$d" "$r" "$flags"
  # a tied pair differs by case (PATH and path)
  if [[ "-$type-" == *-tied-* ]]; then
    other="$(awk -F'\t' -v n="$name" 'tolower($1) == tolower(n) && $1 != n { print $1; exit }' <<< "$rows")"
    [[ -n "$other" ]] && printf '%stied to%s   %s\n' "$d" "$r" "$other"
  fi
  if [[ "$hidden" == 1 ]]; then
    printf '\n%smasked: the name matches FZX_SHELL_SECRETS, or the value has a password or a token in a URL; the reveal toggle shows exported values%s\n' "$d" "$r"
    return 0
  fi
  # the environment's values are raw, with tabs, newlines and backslashes escaped; the dump's quoted for zsh
  if [[ "$value" == $'\001'* ]]; then
    from=environment
    printf -v value '%b' "${value#$'\001'}"
    value="$(printf '%s' "$value" | command zsh -f -c 'print -r -- ${(q+)"$(</dev/stdin)"}' 2> /dev/null || printf '%s' "$value")"
  fi
  local code
  code="$(shell::param_code "$name" "$base" "$value" 2> /dev/null)"
  size="${code%%$'\n'*}"
  printf '%ssize%s      %s\n' "$d" "$r" "$size"
  printf '%sfrom%s      %s\n\n' "$d" "$r" "$from"
  [[ "$code" == *$'\n'* ]] && printf '%s\n' "${code#*$'\n'}" | shell::zsh_code
}

# shell::completion_updated <file> <source> <var> [epoch]: when the function itself last changed, "DATE (AGE ago)": the
# epoch when zsh-complete knows it (the last upstream commit of a fetched file), else the last commit for a file git
# tracks, else the file's date (packages keep it). A generated copy's date, or a fetched one's without the epoch, is
# only when it was made, so those say that it is not known
shell::completion_updated() {
  local _f _t="" _age
  _f="$(readlink -f -- "$1")" || _f="$1"
  if [[ "${4:-}" =~ ^[0-9]+$ ]]; then
    _t="$4"
  elif [[ -e "${_f%/*}/.provenance.tsv" || "$2" == zinit ]]; then
    printf -v "$3" 'unknown (a fetched copy)'
    return 0
  elif [[ "$2" == generated ]]; then
    printf -v "$3" 'unknown (generated here)'
    return 0
  fi
  # one with changes not committed yet has the file's date
  if [[ -z "$_t" ]] && command git -C "${_f%/*}" diff --quiet HEAD -- "$_f" 2> /dev/null; then
    _t="$(command git -C "${_f%/*}" log -1 --no-show-signature --format=%ct -- "$_f" 2> /dev/null)"
  fi
  [[ -n "$_t" ]] || _t="$(stat -c %Y -- "$_f" 2> /dev/null)" || { printf -v "$3" unknown; return 0; }
  fzx::age_short $((EPOCHSECONDS - _t)) _age
  if [[ "$_age" == now ]]; then _age="just now"; else _age+=" ago"; fi
  printf -v "$3" '%(%F)T (%s)' "$_t" "$_age"
}

# shell::head_comments <file>: the comment lines it begins with (blank ones between them kept), up to the first code
shell::head_comments() {
  awk '/^[ \t]*$/ { gap = gap "\n"; next } !/^[ \t]*#/ { exit } { printf "%s%s\n", (n++ ? gap : ""), $0; gap = "" }' "$1"
}

# shell::preview_completion <command>: its bindings from zsh-complete's cached list (source, function, file, upstream
# and revision, the file's lines, what it completes, when the function changed), how often it was used and how long it
# took, the other sources that have one, a line each, then the comments the main function's file begins with
shell::preview_completion() {
  local file main="" k c src fn path up rev at from lines updated top counts="" others="" o of width=0 extra day known
  local also=() pids=()
  local r=$'\e[0m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" t=$'\e['"${FZX_COLORS[shell_name]:-1;38;5;117}m" l=$'\e['"${FZX_COLORS[shell_context]:-38;5;110}m"
  local v=$'\e['"${FZX_COLORS[shell_kind]:-38;5;180}m" fc=$'\e['"${FZX_COLORS[shell_provider_own]:-38;5;150}m" sc=$'\e['"${FZX_COLORS[shell_provider]:-38;5;180}m"
  [[ -n "${NO_COLOR:+x}" ]] && r="" d="" t="" l="" v="" fc="" sc=""
  shell::completions_file file
  printf '%s%s%s\n\n' "$t" "$1" "$r"
  while IFS=$'\t' read -r k c src fn path up rev at from; do
    [[ "$k" == active && "$c" == "$1" ]] || continue
    [[ -z "$main" || "$fn" == "_$1" ]] && main="$path"
    printf '%ssource%s    %s%s%s\n%sfunction%s  %s%s%s\n%sfile%s      %s\n' "$l" "$r" "$sc" "$src" "$r" "$l" "$r" "$fc" "$fn" "$r" "$l" "$r" "$(fzx::tilde "$path")"
    [[ -n "$up" && "$up" != unknown && "$up" != - ]] && printf '%supstream%s  %s\n' "$l" "$r" "$up"
    [[ "$rev" != unknown && -n "$rev" ]] && printf '%srevision%s  %s%s%s\n' "$l" "$r" "$d" "$rev" "$r"
    if [[ -r "$path" ]]; then
      lines="$(awk 'END { print NR }' "$path")"
      shell::completion_updated "$path" "$src" updated "$at"
      shell::completion_facts "$path" counts o day || :
      printf '%slines%s     %s%s%s\n' "$l" "$r" "$v" "$lines" "$r"
      [[ -n "$counts" ]] && printf '%scompletes%s %s%s%s\n' "$l" "$r" "$v" "$counts" "$r"
      printf '%supdated%s   %s\n' "$l" "$r" "$updated"
    fi
    [[ "$from" == *,* ]] && others="${from#*,}"
    printf '\n'
  done < <(grep -F $'\t'"$1"$'\t' "$file" 2> /dev/null)
  if [[ -z "$main" ]]; then
    local key
    fzx::require keys
    fzx::key_hint reload_hard key ctrl-r
    printf 'no completion for %s (any more): %s asks zsh-complete again\n' "$1" "$key"
    return 0
  fi
  local tabs counted ms timed busy
  if IFS=$'\t' read -r tabs counted ms timed busy < <(shell::completion_usage "$1"); then
    printf '%sused%s      %s%s%s Tab%s, %s%s%s counted for the prompt\n' "$l" "$r" "$v" "$tabs" "$r" "$( ((tabs == 1)) || echo s)" "$v" "$counted" "$r"
    [[ "$ms" != - ]] && printf '%saverage%s   %s%s ms%s %sover %s, less weight at high load%s%s\n' "$l" "$r" "$v" "$ms" "$r" "$d" "$timed" "$( ((busy)) && printf ', %s left out' "$busy")" "$r"
    printf '\n'
  fi
  known="$(shell::known_problems "$1")"
  [[ -n "$known" ]] && printf '%sproblems%s\n%s\n\n' "$l" "$r" "$known"
  if [[ -n "$others" ]]; then
    printf '%salso in%s\n' "$l" "$r"
    IFS=, read -ra also <<< "$others"
    for o in "${also[@]}"; do
      ((${#o} > width)) && width=${#o}
      # what is not kept yet, all at once
      shell::completion_source_file "$o" "$1" of && { shell::completion_facts "$of" counts at day & pids+=("$!"); }
    done
    ((${#pids[@]})) && wait "${pids[@]}"
    for o in "${also[@]}"; do
      extra="no file of its own found" of="" at="" day=""
      if shell::completion_source_file "$o" "$1" of; then
        if shell::completion_facts "$of" counts at day && [[ -z "$at" ]]; then
          updated="unknown${day:+ (fetched $day)}"
        else
          shell::completion_updated "$of" "$o" updated "$at"
        fi
        extra="$updated${counts:+, $counts}"
      fi
      printf '  %s%-*s%s  %s%s%s\n' "$sc" "$width" "$o" "$r" "$( [[ -n "$of" ]] || printf '%s' "$d")" "$extra" "$r"
    done
    printf '\n'
  fi
  [[ -r "$main" ]] || return 0
  top="$(shell::head_comments "$main")"
  [[ -n "$top" ]] && shell::zsh_code <<< "$top"
  return 0
}

# shell::preview_match <row number>: the match, the line it completes and how long that took (zsh's completers, then
# fzf-tab's list), the earlier lookups of the command, and what completes it (shell::preview_completion)
shell::preview_match() {
  local dir="${FZX_SHELL_MATCHES:-}" b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m' k v word group tag text
  local -A about=()
  [[ -r "$dir/about" ]] || return 0
  [[ -n "${NO_COLOR:+x}" ]] && b="" d="" r=""
  while IFS=$'\t' read -r k v; do [[ -n "$k" ]] && about[$k]="$v"; done < "$dir/about"
  # one tab each: read would join the empty fields
  { IFS= read -r word; IFS= read -r group; IFS= read -r tag; IFS= read -r text; } < <(
    awk -F'\t' -v n="$1" 'NR == n { print $1; print $2; print $3; print $4; exit }' "$dir/rows" 2> /dev/null)
  printf '%s%s%s\n' "$b" "$word" "$r"
  [[ -n "$text" && "$text" != "$word" ]] && printf '%s\n' "$text"
  printf '\n'
  [[ -n "$group" ]] && printf '%sgroup%s     %s\n' "$d" "$r" "$group"
  [[ -n "$tag" ]] && printf '%stag%s       %s\n' "$d" "$r" "$tag"
  printf '\n%sline%s      %s\n' "$d" "$r" "${about[line]:-}"
  printf '%sin%s        %s\n' "$d" "$r" "$(fzx::tilde "${about[directory]}")"
  [[ -n "${about[raw]:-}" ]] && printf '%szsh%s       %s matches in %s ms\n' "$d" "$r" "${about[raw]}" "${about[raw_ms]:--}"
  [[ -n "${about[list]:-}" ]] && printf '%sfzf-tab%s   %s rows, %s ms more\n' "$d" "$r" "${about[list]}" "${about[list_ms]:--}"
  # what zsh-complete knew to be wrong with it when it was asked: rule, line, count, word, detail
  if [[ -s "$dir/problems" ]]; then
    printf '\n%sknown problems%s\n' "$b" "$r"
    awk -F'\t' -v d="$d" -v r="$r" '{ text = $4 == "" ? $5 : $5 == "" ? $4 : $4 ": " $5
      printf "%-12s %s%-10s%s %s\n", $1, d, $2, r, text }' "$dir/problems"
  fi
  if [[ -s "$dir/before" ]]; then
    printf '\n%searlier lookups%s\n' "$b" "$r"
    awk -F'\t' -v home="$HOME" -v d="$d" -v r="$r" '
      function n(x, unit) { return x == "-" ? "-" : x unit }
      { p = $2; if (index(p, home "/") == 1 || p == home) p = "~" substr(p, length(home) + 1)
        sub(/T/, " ", $1)
        printf "%s%s%s  %s  %s matches, %s; %s rows, %s%s%s  %s%s%s\n", d, substr($1, 1, 16), r, $3, $5, n($6, " ms"), $7, n($8, " ms"),
          ($9 == 1 ? ", kept" : ""), ($10 == "done" ? "" : ", " $10), d, p, r }' "$dir/before"
  fi
  printf '\n'
  # with its source and upstream, once shell:completions has made its list (which takes a while)
  shell::completions_file v
  if [[ -s "$v" ]] && grep -qF $'\t'"${about[command]:-}"$'\t' "$v"; then
    shell::preview_completion "${about[command]}"
  elif [[ -n "${about[function]:-}" ]]; then
    printf '%scompleted by%s\n%sfunction%s  %s\n%sfile%s      %s\n\n' "$b" "$r" "$d" "$r" "${about[function]}" "$d" "$r" "$(fzx::tilde "${about[file]}")"
  fi
}

# shell::zstyle_line <command>: the zstyle dump's line whose command (the row's id) it is
shell::zstyle_line() {
  local file
  shell::zstyles_file file 2> /dev/null || return 1
  # through the environment: awk -v would read the backslashes
  ZCMD="$1" awk -F'\t' "$SHELL_AWK_LIB$SHELL_AWK_ZCMD"' zcmd() == ENVIRON["ZCMD"] { print; exit }' "$file"
}

# shell::zwords <zsh words>: each one unquoted, a line
shell::zwords() {
  # shellcheck disable=SC2016  # zsh's own variables
  command zsh -f -c 'print -rl -- "${(@Q)${(@z)1}}"' _ "$1"
}

# shell::style_doc <style>: its entry under Standard Styles in zshcompsys(1); nothing when it has none
shell::style_doc() {
  local page
  shell::man_page zshcompsys page || return 0
  awk -v n="$1" '
    /^   Standard Styles/ { in_styles = 1; next }
    in_styles && /^[A-Z]/ { exit }
    in_styles && /^       [^ ]/ { if (on) exit; if ($1 == n && NF == 1) on = 1 }
    on { sub(/^       /, ""); print }' "$page"
}

shell::preview_zstyle() {
  local line file style pattern ev hidden vals doc _k name b=$'\e[1m' d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m' opts=()
  [[ -n "${NO_COLOR:+x}" ]] && b="" d="" r=""
  line="$(shell::zstyle_line "$1")"
  [[ -n "$line" ]] || return 0
  shell::split "$line" _k style pattern ev hidden vals
  name="$(shell::zwords "$style")"
  printf '%s%s%s\n\n' "$b" "$name" "$r"
  # the command, a value a line
  # shellcheck disable=SC2016  # zsh's own variables
  command zsh -f -c '
    w=("${(@z)2}"); [[ -n "$2" ]] || w=()
    if (($#w < 2)); then print -r -- "$1${2:+ $2}"; else print -r -- "$1 \\"; print -rl -- "  "${^w[1,-2]}" \\" "  $w[-1]"; fi
  ' _ "${1%" $vals"}" "$vals" | shell::zsh_code
  if ((hidden)); then
    printf '\n%smasked: the style matches FZX_SHELL_SECRETS, or a value has a password or a token in a URL%s\n' "$d" "$r"
  elif ((ev)); then
    printf '\n%sevaluated at each lookup:%s\n' "$d" "$r"
    shell::zwords "$vals" | shell::zsh_code
  fi
  shell::zstyles_file file
  mapfile -t opts < <(shell::colors)
  ZCMD="$1" ZSTYLE="$style" awk -F'\t' "${opts[@]}" "$SHELL_AWK_LIB$SHELL_AWK_ZCMD"'
    $2 != ENVIRON["ZSTYLE"] { next }
    { n++; cur = zcmd() == ENVIRON["ZCMD"]
      out = out (cur ? "> " : "  ") c_context pad(unq($3), 40) r " " ($4 == 1 ? c_kind "eval " r : "") ($5 == 1 ? c_masked "(masked)" r : c_value cut(unq($6)) r) "\n" }
    END { if (n > 1) printf "\n%spatterns for this style, the first that matches is used:%s\n%s", c_dim, r, out }' "$file"
  # the completion system reads its styles in its own contexts only (vcs_info has a formats style too)
  case "$(shell::zwords "$pattern")" in
    :completion:* | '*') doc="$(shell::style_doc "$name")" ;;
    *) doc="" ;;
  esac
  [[ -n "$doc" ]] && printf '\n%szshcompsys(1)%s\n%s\n' "$d" "$r" "$doc"
  return 0
}

# shell::preview <name> <kind>
shell::preview() {
  case "${2:-}" in
    problem:*) shell::preview_problem "$1" "$2" ;;
    match:*) shell::preview_match "${2#match:}" ;;
    completion) shell::preview_completion "$1" ;;
    command | builtin | reserved) shell::preview_command "$1" "$2" ;;
    alias | galias | salias) shell::preview_alias "$1" ;;
    function) shell::preview_function "$1" ;;
    zstyle) shell::preview_zstyle "$1" ;;
    param) shell::preview_param "$1" ;;
    *) return 0 ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" shell
  shell::preview "$@"
}

# shell: the zsh side. Sourced by shell/fzx.zsh (and by the module's `zsh -ic` fallback); defines
# fzx-shell-dump, which prints the shell's aliases, functions, parameters, builtins and reserved words as
# tab-separated lines:
#   alias<TAB>regular|global|suffix<TAB>NAME<TAB>VALUE
#   function<TAB>NAME<TAB>FILE (may be empty)<TAB>1 when autoloaded and not loaded yet, else 0
#   param<TAB>NAME<TAB>TYPE (${(t)NAME})<TAB>VALUE<TAB>1 when the value is masked, else 0
#   builtin<TAB>NAME  and  reserved<TAB>NAME
#   named<TAB>NAME<TAB>DIRECTORY (hash -d; the dirs module's)
# Values are quoted as zsh reads them back ((q+): one line, $'...' for tabs and newlines); arrays as
# ( a 'b c' ), associations as ( [k]=v ... ). Parameters whose names match FZX_SHELL_SECRETS (an extended
# regular expression, matched against the upper-cased name), or whose value has a URL with a password in it
# (scheme://user:password@host), are written without their value.
# fzx-shell-dump-functions prints the definitions of the loaded functions that are not completion
# functions (no leading _), as `functions` does. fzx-shell-dump-file writes both, owner-only, to
# $FZX_STATE_DIR/shell/{dump.tsv,functions.zsh}.
# fzx-zstyles-dump prints the zstyles, in the order zsh tries them (by style, the most specific pattern first):
#   zstyle<TAB>STYLE<TAB>PATTERN<TAB>1 when evaluated (zstyle -e), else 0<TAB>1 when masked, else 0<TAB>VALUES
# STYLE, PATTERN and VALUES quoted as zsh reads them back; masked as parameters are, by the style's name with
# its - as _, and by a URL's password, but for fzf-tab's *-key styles (keys to press). fzx-zstyles-dump-file writes them, owner-only, to
# $FZX_STATE_DIR/shell/zstyles.tsv: a file of its own, since plugins loaded after the first prompt set most of them and it is written far more often.

fzx-shell-dump() {
  emulate -L zsh
  zmodload zsh/parameter 2> /dev/null
  local n t v k f secrets="${FZX_SHELL_SECRETS:-TOKEN|SECRET|PASSWORD|PASSWD|PASSPHRASE|CREDENTIAL|API_?KEY|_KEY\$|PASS\$|(^|_)PAT\$}"
  # (a local hides the shell's own of that name, so not plain "url"; =~ sets the others, a password among them)
  local secret_url='://[^/@[:space:]]*:[^/@[:space:]]+@' MATCH MBEGIN MEND
  local -a match mbegin mend
  local -a vals
  for n in ${(ko)aliases}; do print -r -- "alias"$'\t'"regular"$'\t'"$n"$'\t'"${(q+)aliases[$n]}"; done
  for n in ${(ko)galiases}; do print -r -- "alias"$'\t'"global"$'\t'"$n"$'\t'"${(q+)galiases[$n]}"; done
  for n in ${(ko)saliases}; do print -r -- "alias"$'\t'"suffix"$'\t'"$n"$'\t'"${(q+)saliases[$n]}"; done
  for n in ${(ko)functions}; do
    # (no $(...) here: a fork per function takes seconds.) Not loaded yet, its body is only the autoload
    # call; its file is then looked up on fpath (not for the thousands of completion functions). The file
    # is kept when it is one: zsh reports "zsh" for code given to -c, and paths as they were sourced
    k=0 f="${functions_source[$n]:-}"
    if [[ "$functions[$n]" == 'builtin autoload -X'* ]]; then
      k=1
      [[ -z "$f" && "$n" != _* ]] && f=(${^fpath}/$n(N[1]))
    fi
    if [[ -n "$f" && -f "$f" ]]; then f="${f:A}"; else f=""; fi
    print -r -- "function"$'\t'"$n"$'\t'"$f"$'\t'"$k"
  done
  for n in ${(ko)parameters}; do
    t="${parameters[$n]}"
    # zsh/parameter's tables (and mapfile, which would read files) are hidden associations: left out,
    # as are this function's own locals
    [[ "$t" == *hideval* || "$t" == *local* ]] && continue
    # nor the text of a zsh -c, which may hold anything
    [[ "$n" == ZSH_EXECUTION_STRING ]] && continue
    # the positional and punctuation parameters ($0, $#, $-, ...) and the call stack describe this function,
    # not the shell
    [[ "$n" != [[:alpha:]_]* || "$n" == (argv|ARGC|funcstack|funcfiletrace|funcsourcetrace|functrace) ]] && continue
    if [[ "${(U)n}" =~ "$secrets" ]]; then
      print -r -- "param"$'\t'"$n"$'\t'"$t"$'\t'""$'\t'"1"
      continue
    fi
    case "$t" in
      association*)
        vals=()
        for k in ${(ko)${(P)n}}; do vals+=("[${(q+)k}]=${(q+)${${(P)n}[$k]}}"); done
        v="( ${(j: :)vals} )"
        ;;
      array*) v="( ${(j: :)${(@q+)${(P@)n}}} )" ;;
      *) v="${(q+)${(P)n}}" ;;
    esac
    k=0
    [[ "$v" =~ "$secret_url" ]] && k=1 v=""
    print -r -- "param"$'\t'"$n"$'\t'"$t"$'\t'"$v"$'\t'"$k"
  done
  for n in ${(ko)builtins}; do print -r -- "builtin"$'\t'"$n"; done
  for n in ${(ko)reswords}; do print -r -- "reserved"$'\t'"$n"; done
  # one line each: a directory with a tab or a newline in its name is left out
  for n in ${(ko)nameddirs}; do
    [[ "$nameddirs[$n]" == *[$'\t\n']* ]] || print -r -- "named"$'\t'"$n"$'\t'"$nameddirs[$n]"
  done
}

fzx-shell-dump-functions() {
  emulate -L zsh
  zmodload zsh/parameter 2> /dev/null
  local n
  for n in ${(ko)functions}; do
    [[ "$n" == _* || "$functions[$n]" == 'builtin autoload -X'* ]] && continue
    functions -- "$n"
  done
}

# fzx-dump-write <file> <function>: what the function prints, as the file, whole or not at all. Its temporary file is this
# process's own ($$ is the shell's, the same in two dumps of it side by side) and goes with it, a signal's end included
fzx-dump-write() {
  emulate -L zsh
  zmodload zsh/system
  (
    local tmp="$1.${sysparams[pid]}"
    umask 077
    [[ -d "${1:h}" ]] || mkdir -p -- "${1:h}" || exit
    trap 'rm -f -- "$tmp"' EXIT
    trap 'exit 129' HUP INT TERM
    "$2" > "$tmp" && mv -f -- "$tmp" "$1"
  )
}

fzx-shell-dump-file() {
  emulate -L zsh
  local dir="${FZX_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/fzx}/shell"
  fzx-dump-write "$dir/dump.tsv" fzx-shell-dump && fzx-dump-write "$dir/functions.zsh" fzx-shell-dump-functions
}

fzx-zstyles-dump() {
  emulate -L zsh
  local line secrets="${FZX_SHELL_SECRETS:-TOKEN|SECRET|PASSWORD|PASSWD|PASSPHRASE|CREDENTIAL|API_?KEY|_KEY\$|PASS\$|(^|_)PAT\$}"
  local secret_url='://[^/@[:space:]]*:[^/@[:space:]]+@' MATCH MBEGIN MEND
  local -a match mbegin mend
  local -a w
  local -i ev masked
  zstyle -L | while IFS= read -r line; do
    # words as they are quoted: zstyle [-e] [-] PATTERN STYLE VALUES...
    w=("${(@z)line}") ev=0 masked=0
    shift w
    if [[ "$w[1]" == -e ]]; then ev=1; shift w; fi
    [[ "$w[1]" == (-|--) ]] && shift w
    (($#w >= 2)) || continue
    # (fzf-tab's help-key and the like name a key to press)
    if [[ "${${(U)${(Q)w[2]}}//-/_}" =~ "$secrets" && "${(Q)w[1]} ${(Q)w[2]}" != ':fzf-tab:'*' '*-key ]]; then masked=1; fi
    [[ "${(j: :)w[3,-1]}" =~ "$secret_url" ]] && masked=1
    ((masked)) && w=("$w[1]" "$w[2]")
    print -r -- "zstyle"$'\t'"$w[2]"$'\t'"$w[1]"$'\t'"$ev"$'\t'"$masked"$'\t'"${(j: :)w[3,-1]}"
  done
}

fzx-zstyles-dump-file() {
  emulate -L zsh
  local dir="${FZX_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/fzx}/shell"
  fzx-dump-write "$dir/zstyles.tsv" fzx-zstyles-dump
}

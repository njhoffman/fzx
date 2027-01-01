#!/usr/bin/env bash
# complete: shell completion. `fzx completion zsh` prints a zsh completion function (#compdef fzx) whose
# lists come from `fzx _complete` as you complete, so new modules and modes need no new script:
#   fzx _complete targets   "module<TAB>description" and "module:mode<TAB>description" rows (hidden modes
#                           left out), first on FZX_MODULE_PATH wins
#   fzx _complete modules   the module names
#   fzx _complete sessions  "sid<TAB>module" of the live sessions
# Install: `fzx completion zsh > "${fpath[1]}/_fzx"` (before compinit), or ~/.shell's zsh-complete
# (`fzx generated _fzx fzx completion zsh` in its sources.tsv).

# fzx::_complete_dirs: "name<TAB>dir" of every module (a directory with module.sh), first on the path wins
fzx::_complete_dirs() {
  local dir mod name
  local -A seen=()
  local IFS=:
  for dir in $FZX_MODULE_PATH; do
    for mod in "$dir"/*/; do
      mod="${mod%/}"
      name="${mod##*/}"
      [[ -f "$mod/module.sh" && -z "${seen[$name]:-}" && "$name" =~ ^[A-Za-z0-9_-]+$ ]] || continue
      seen[$name]=1
      printf '%s\t%s\n' "$name" "$mod"
    done
  done | LC_ALL=C sort -t $'\t' -k1,1 # by name alone: with the path, the order follows where fzx is and the locale
}

# fzx::_complete_desc <module.sh>: the module's description, from its second line ("# name: what it is.
# ..."), up to the first sentence end, a backquote or a parenthesis
fzx::_complete_desc() {
  sed -n '2{s/^# *[A-Za-z0-9_-]*: *//; s/[.(`].*//; s/[ ,;:]*$//; p; q}' -- "$1" | cut -c1-70
}

# fzx::_complete_cached: the targets, kept for a day (a module's modes may depend on what is installed) or until a module
# is added, removed or changed: reading every components table takes seconds
fzx::_complete_cached() {
  local cache="$FZX_CACHE_DIR/complete-targets" name dir f now made=0 stale="" path="" list
  if [[ -s "$cache" ]]; then
    { IFS=$'\t' read -r made path; } < "$cache"
    printf -v now '%(%s)T' -1
    if ! [[ "$made" =~ ^[0-9]+$ && "$path" == "$FZX_ROOT:$FZX_MODULE_PATH" ]] || ((now - made >= 86400)); then stale=1; fi
    while [[ -z "$stale" ]] && IFS=$'\t' read -r name dir; do
      for f in "${dir%/*}" "$dir" "$dir/module.sh" "$dir/components.tsv" "$FZX_CONFIG_DIR/modules/$name" \
        "$FZX_CONFIG_DIR/modules/$name/components.tsv"; do
        [[ "$f" -nt "$cache" ]] && stale=1
      done
    done < <(fzx::_complete_dirs)
    if [[ -z "$stale" ]]; then
      list="$(< "$cache")"
      printf '%s\n' "${list#*$'\n'}"
      return 0
    fi
  fi
  list="$(fzx::complete _targets)"
  local tmp
  { mkdir -p -- "$FZX_CACHE_DIR" && fzx::mktemp tmp && printf '%(%s)T\t%s\n%s\n' -1 "$FZX_ROOT:$FZX_MODULE_PATH" "$list" > "$tmp" &&
    mv -f -- "$tmp" "$cache"; } 2> /dev/null || :
  printf '%s\n' "$list"
}

# fzx::complete <targets|modules|sessions>
fzx::complete() {
  local name dir kind mode desc flags
  case "${1:-}" in
    # kept, unless every mode is asked for (FZX_COMPONENTS_ALL)
    targets) if [[ -n "${FZX_COMPONENTS_ALL:-}" ]]; then fzx::complete _targets; else fzx::_complete_cached; fi ;;
    _targets)
      fzx::require components
      # each module's table as a launch resolves it, the user's components.tsv overrides included (modes added,
      # turned off); every mode, without them, for the man page (FZX_COMPONENTS_ALL)
      local cfg="$FZX_CONFIG_DIR" row
      [[ -n "${FZX_COMPONENTS_ALL:-}" ]] && cfg=/nonexistent
      while IFS=$'\t' read -r name dir; do
        printf '%s\t%s\n' "$name" "$(fzx::_complete_desc "$dir/module.sh")"
        FZX_MODULE_DIR="$dir" FZX_MODULE="$name" FZX_CONFIG_DIR="$cfg" fzx::comp_load "$dir" "$name" 2> /dev/null
        for row in "${FZX_COMP[@]}"; do
          IFS=$'\t' read -r kind mode _ desc flags <<< "$row"
          [[ "$kind" == mode && ",$flags," != *,hidden,* ]] || continue
          [[ "$desc" == - ]] && desc=""
          printf '%s:%s\t%s\n' "$name" "$mode" "$desc"
        done
      done < <(fzx::_complete_dirs)
      ;;
    modules) fzx::_complete_dirs | cut -f1 ;;
    # the target `CMD WORDS... **<TAB>` opens (shell/complete-target.sh, which the shell integrations source)
    target)
      shift
      ((${#})) || { printf 'usage: fzx _complete target CMD [WORDS...]\n' >&2; return 2; }
      # shellcheck source=../shell/complete-target.sh
      source "$FZX_ROOT/shell/complete-target.sh"
      fzx-complete-target "$@"
      ;;
    sessions)
      for dir in "$FZX_RUNTIME_DIR"/sessions/*/; do
        [[ -f "$dir/meta/module" ]] || continue
        printf '%s\t%s\n' "$(basename -- "$dir")" "$(< "$dir/meta/module")"
      done
      ;;
    *)
      printf 'usage: fzx _complete targets|modules|sessions|target\n' >&2
      return 2
      ;;
  esac
}

# fzx::completion <shell>: the completion script for the shell; its commands, switches and operands come from
# the help's spec (lib/help.sh), the lists from `fzx _complete` as you complete
fzx::completion() {
  fzx::require help
  case "${1:-}" in
    zsh) fzx::_completion_zsh ;;
    bash) fzx::_completion_bash ;;
    *)
      printf 'fzx: completion: zsh or bash, not %s; fzx completion --help\n' "${1:-nothing}" >&2
      return 2
      ;;
  esac
}

fzx::_completion_zsh() {
  command cat << 'ZSH'
#compdef fzx
# zsh completion for fzx, printed by `fzx completion zsh` (lib/complete.sh). Modules, modes and sessions
# are asked of `fzx _complete` while completing.

# The lists are asked of the fzx being completed: _fzx_cmd, which _fzx sets before it shifts its command
# word off words (then words[1] is the subcommand)

# module and module:mode, described
_fzx_targets() {
  local -a targets
  local line
  for line in "${(@f)$(_call_program targets "${_fzx_cmd:-${words[1]}}" _complete targets 2> /dev/null)}"; do
    [[ -n "$line" ]] && targets+=("${${line%%$'\t'*}//:/\\:}:${line#*$'\t'}")
  done
  _describe -t targets 'module[:mode]' targets
}

_fzx_modules() {
  local -a modules
  modules=("${(@f)$(_call_program modules "${_fzx_cmd:-${words[1]}}" _complete modules 2> /dev/null)}")
  _describe -t modules module modules
}

_fzx_sessions() {
  local -a sessions
  local line
  for line in "${(@f)$(_call_program sessions "${_fzx_cmd:-${words[1]}}" _complete sessions 2> /dev/null)}"; do
    [[ -n "$line" ]] && sessions+=("${line%%$'\t'*}:${line#*$'\t'}")
  done
  _describe -t sessions session sessions
}

# --to: a direction from the pane fzx starts in, or a pane of this window by id (what runs in it, its size)
_fzx_panes() {
  local -a dirs=('left:the pane to the left' 'right:the pane to the right' 'up:the pane above' 'down:the pane below')
  local -a panes
  local line
  _describe -t directions direction dirs
  [[ -n "$TMUX" ]] || return 0
  for line in "${(@f)$(_call_program panes tmux list-panes -F "'#{pane_id}:#{pane_current_command} #{pane_width}x#{pane_height}#{?pane_active, (active),}'" 2> /dev/null)}"; do
    [[ -n "$line" ]] && panes+=("$line")
  done
  _describe -t panes pane panes
}

ZSH
  fzx::help_spec | awk -F'\t' -f <(fzx::_completion_awk) -e '
    # zq(s): s inside single quotes
    function zq(s) { gsub(/\047/, "\047\\\047\047", s); return s }
    # zd(s): a description inside an _arguments spec: brackets and colons escaped
    function zd(s) { gsub(/\\/, "\\\\", s); gsub(/\[/, "\\[", s); gsub(/\]/, "\\]", s); gsub(/:/, "\\:", s); return s }
    # zact(a, label): a completion; a list of words each with a topic gets their summaries
    function zact(a, label,   ws, nw, i, out) {
      if (a == "") return ":" label ": "
      if (a ~ /^\(.*\)$/) {
        nw = split(substr(a, 2, length(a) - 2), ws, " ")
        out = ""
        for (i = 1; i <= nw; i++) {
          if (!(ws[i] in TOPIC)) return ":" label ":" a
          out = out (i > 1 ? " " : "") ws[i] "\\:\"" TOPIC[ws[i]] "\""
        }
        return ":" label ":((" out "))"
      }
      return ":" label ":" a
    }
    # zswitch(page, i): the _arguments spec of a switch: its forms exclusive alternatives (with the switches of
    # its group); --help and --version exclude everything
    function zswitch(c, i,   nn, nm, k, excl, out, form, g, j, gn, gm) {
      nn = forms(SW[c, i], nm)
      excl = ""
      for (k = 1; k <= nn; k++) excl = excl (excl == "" ? "" : " ") nm[k]
      g = SG[c, i]
      if (g != "") for (j = 1; j <= NS[c]; j++) if (j != i && SG[c, j] == g) {
        gn = forms(SW[c, j], gm); for (k = 1; k <= gn; k++) excl = excl " " gm[k]
      }
      # (forms() keeps the value in globals, and the group loop read other switches over it)
      nn = forms(SW[c, i], nm)
      if (nm[1] == "-h" || nm[1] == "-V") excl = "- *"
      out = ""
      for (k = 1; k <= nn; k++) {
        form = nm[k]
        if (VAL == "") out = out " \047(" excl ")" form "[" zq(zd(SD[c, i])) "]\047"
        else if (OPTV) out = out " \047(" excl ")" form (substr(form, 1, 2) == "--" ? "=-" : "") "[" zq(zd(SD[c, i])) "]:" zq(zact(SC[c, i], tolower(VAL))) "\047"
        else out = out " \047(" excl ")" form (substr(form, 1, 2) == "--" ? "=" : "") "[" zq(zd(SD[c, i])) "]" zq(zact(SC[c, i], tolower(VAL))) "\047"
      }
      sub(/^ /, "", out)
      return out
    }
    # zm(s): an operand label inside an _arguments spec (module[:mode]): its colons escaped
    function zm(s) { gsub(/:/, "\\:", s); return s }
    # zargs(page): its switches and operands, as _arguments words
    function zargs(c,   i, out, w, pos) {
      out = ""
      for (i = 1; i <= NS[c]; i++) out = out " \\\n          " zswitch(c, i)
      pos = 0
      for (i = 1; i <= NA[c]; i++) {
        w = AW[c, i]
        if (w ~ /\.\.\./) { sub(/ *\.\.\./, "", w); out = out " \\\n          \047*:" zq(zm(tolower(w))) ":" zq(AC[c, i] == "" ? " " : AC[c, i]) "\047" }
        else out = out " \\\n          \047" (++pos) "::" zq(zm(tolower(w))) ":" zq(AC[c, i] == "" ? " " : AC[c, i]) "\047"
      }
      return out
    }
    function zcommands(c, var,   i, k, out) {
      out = "  local -a " var "=("
      for (i = 1; i <= NP; i++) if (PARENT[P[i]] == c) out = out "\n    \047" zq(LEAF[P[i]]) ":" zq(SUM[P[i]]) "\047"
      return out "\n  )"
    }
    END {
      print "_fzx() {"
      print "  local curcontext=\"$curcontext\" state line ret=1"
      print "  typeset -A opt_args"
      print "  local _fzx_cmd=\"${words[1]}\""
      print zcommands("fzx", "commands")
      print "  if ((CURRENT > 2)) && ((${commands[(I)${words[2]}:*]})); then"
      print "    local cmd=\"${words[2]}\""
      print "    shift words"
      print "    ((CURRENT--))"
      print "    curcontext=\"${curcontext%:*:*}:fzx-$cmd:\""
      print "    case \"$cmd\" in"
      for (i = 1; i <= NP; i++) {
        c = P[i]
        if (PARENT[c] != "fzx") continue
        print "      " LEAF[c] ")"
        if (c == "fzx help") {
          # a command, then its own commands; or a module
          print "        if ((CURRENT == 2)); then"
          print "          _describe -t commands \047fzx command\047 commands && ret=0"
          print "          _fzx_targets && ret=0"
          print "        elif ((CURRENT == 3)); then"
          print "          case \"${words[2]}\" in"
          for (j = 1; j <= NP; j++) if (PARENT[P[j]] == "fzx" && KIDS[P[j]])
            print "            " LEAF[P[j]] ")\n" zcommands(P[j], "sub") "\n              _describe -t commands \047" zq(LEAF[P[j]]) " command\047 sub && ret=0 ;;"
          print "          esac"
          print "        fi"
        } else if (KIDS[c]) {
          print "  " zcommands(c, "sub")
          print "        if ((CURRENT == 2)); then"
          print "          _describe -t commands \047" zq(LEAF[c]) " command\047 sub && ret=0"
          print "        else"
          print "          shift words"
          print "          ((CURRENT--))"
          print "          case \"${words[1]}\" in"
          for (j = 1; j <= NP; j++) if (PARENT[P[j]] == c) {
            print "            " LEAF[P[j]] ") _arguments -s -S" zargs(P[j]) " && ret=0 ;;"
          }
          print "          esac"
          print "        fi"
        } else {
          print "        _arguments -s -S" zargs(c) " && ret=0"
        }
        print "        ;;"
      }
      print "    esac"
      print "    return ret"
      print "  fi"
      print "  _arguments -s -S -C" zargs("fzx") " \\\n          \047*:: :->args\047 && ret=0"
      print "  if [[ \"$state\" == args ]]; then"
      print "    # the first word without -m is a command or a module; after it, or with a module, the module\047s arguments"
      print "    if ((CURRENT == 1)) && [[ -z \"${opt_args[-m]-}${opt_args[--mode]-}${opt_args[--resume]-}\" ]]; then"
      print "      _describe -t commands \047fzx command\047 commands && ret=0"
      print "      _fzx_targets && ret=0"
      print "    else"
      print "      _files && ret=0"
      print "    fi"
      print "  fi"
      print "  return ret"
      print "}"
      print ""
    }'
  command cat << 'ZSH'
if [[ "$funcstack[1]" == _fzx ]]; then
  _fzx "$@"
else
  compdef _fzx fzx
fi
ZSH
}

# fzx::_completion_awk: the awk that reads the help's spec into arrays the completion writers use:
#   P[1..NP] the pages, PARENT/LEAF/SUM/KIDS each page's parent page, last word, summary, child count;
#   SW/SD/SC/SG[page, i] its switches (forms, description, completion, group), NS[page];
#   AW/AC[page, i] its operands, NA[page]; forms(sw, names) splits a switch into its names (VAL, OPTV: the value
#   it takes and whether it may be left out)
fzx::_completion_awk() {
  command cat << 'AWK'
function forms(sw, names,   n, parts, i, f) {
  VAL = ""; OPTV = 0
  if (match(sw, /\[=[^]]*\]$/)) { VAL = substr(sw, RSTART + 2, RLENGTH - 3); OPTV = 1; sw = substr(sw, 1, RSTART - 1) }
  else if (match(sw, /=[^ ,]+$/)) { VAL = substr(sw, RSTART + 1); sw = substr(sw, 1, RSTART - 1) }
  gsub(/\[:[A-Z]+\]/, "", VAL)
  n = split(sw, parts, /, */)
  for (i = 1; i <= n; i++) names[i] = parts[i]
  return n
}
$1 == "@" {
  c = $2; P[++NP] = c; SUM[c] = $3; NS[c] = 0; NA[c] = 0
  nw = split(c, w, " "); LEAF[c] = w[nw]
  PARENT[c] = (nw > 1 ? substr(c, 1, length(c) - length(w[nw]) - 1) : "")
  if (PARENT[c] != "") KIDS[PARENT[c]]++
  next
}
$1 == "%" { TOPIC[$2] = $3; c = ""; next }
c == "" { next }
$1 == "s" { NS[c]++; SW[c, NS[c]] = $2; SD[c, NS[c]] = $3; SC[c, NS[c]] = $4; SG[c, NS[c]] = $5 }
$1 == "a" { NA[c]++; AW[c, NA[c]] = $2; AC[c, NA[c]] = $4 }
AWK
}

# fzx::_completion_bash: the bash completion. A table from the spec: per page its commands, switches (=: takes a
# value) and their completions, its operands' completions; the lists come from `fzx _complete`
fzx::_completion_bash() {
  command cat << 'BASH'
# bash completion for fzx, printed by `fzx completion bash` (lib/complete.sh, from the help's spec in lib/help.sh).
# Modules, modes and sessions are asked of `fzx _complete` while completing.

# _fzx_words <completion>: the words a spec completion offers for the current word
_fzx_words() {
  local cur="${COMP_WORDS[COMP_CWORD]}" line
  case "$1" in
    _fzx_targets) COMPREPLY+=($(compgen -W "$(fzx _complete targets 2> /dev/null | cut -f1)" -- "$cur")) ;;
    _fzx_modules) COMPREPLY+=($(compgen -W "$(fzx _complete modules 2> /dev/null)" -- "$cur")) ;;
    _fzx_sessions) COMPREPLY+=($(compgen -W "$(fzx _complete sessions 2> /dev/null | cut -f1)" -- "$cur")) ;;
    _fzx_panes)
      COMPREPLY+=($(compgen -W "left right up down" -- "$cur"))
      [[ -n "${TMUX:-}" ]] && COMPREPLY+=($(compgen -W "$(tmux list-panes -F '#{pane_id}' 2> /dev/null)" -- "$cur"))
      ;;
    _files) COMPREPLY+=($(compgen -f -- "$cur")) ;;
    \(*\)) line="${1#(}" && COMPREPLY+=($(compgen -W "${line%)}" -- "$cur")) ;;
  esac
}

# _fzx: readline splits words at COMP_WORDBREAKS (: and = among them: fzx git:br is three words), so the words are
# taken again from the line, split at blanks only; a reply then replaces just the part of the word after its last
# such break (__ltrim_colon_completions, for = too)
_fzx() {
  local COMP_WORDS=() COMP_CWORD line="${COMP_LINE:0:COMP_POINT}" w brk="" pre
  read -ra COMP_WORDS <<< "$line"
  [[ -z "$line" || "$line" == *[[:blank:]] ]] && COMP_WORDS+=("")
  COMP_CWORD=$((${#COMP_WORDS[@]} - 1))
  # (before _fzx_main, which writes a switch's value over the word)
  w="${COMP_WORDS[COMP_CWORD]}"
  _fzx_main
  [[ "$COMP_WORDBREAKS" == *:* ]] && brk+=":"
  [[ "$COMP_WORDBREAKS" == *=* ]] && brk+="="
  if [[ -n "$brk" && "$w" == *["$brk"]* ]]; then
    pre="${w%["$brk"]*}"
    pre="${w:0:${#pre}+1}"
    COMPREPLY=("${COMPREPLY[@]#"$pre"}")
  fi
  return 0
}

_fzx_main() {
  local cur="${COMP_WORDS[COMP_CWORD]}" prev="${COMP_WORDS[COMP_CWORD - 1]}" page="fzx" i=1 w n=0 comp
  local -A kids=() switches=() swcomp=() opcomp=() oprest=()
BASH
  fzx::help_spec | awk -F'\t' -f <(fzx::_completion_awk) -e '
    function bq(s) { gsub(/\047/, "\047\\\047\047", s); return "\047" s "\047" }
    END {
      for (p = 1; p <= NP; p++) {
        c = P[p]; ks = ""; ss = ""
        for (q = 1; q <= NP; q++) if (PARENT[P[q]] == c) ks = ks " " LEAF[P[q]]
        if (ks != "") print "  kids[" bq(c) "]=" bq(substr(ks, 2))
        for (i = 1; i <= NS[c]; i++) {
          nn = forms(SW[c, i], nm)
          for (k = 1; k <= nn; k++) {
            ss = ss " " nm[k] (VAL != "" && substr(nm[k], 1, 2) == "--" ? "=" : "")
            if (VAL != "") print "  swcomp[" bq(c " " nm[k]) "]=" bq(SC[c, i] == "" ? " " : SC[c, i])
          }
        }
        if (ss != "") print "  switches[" bq(c) "]=" bq(substr(ss, 2))
        pos = 0
        for (i = 1; i <= NA[c]; i++) {
          if (AW[c, i] ~ /\.\.\./) print "  oprest[" bq(c) "]=" bq(AC[c, i] == "" ? " " : AC[c, i])
          else print "  opcomp[" bq(c " " (++pos)) "]=" bq(AC[c, i] == "" ? " " : AC[c, i])
        }
      }
    }'
  command cat << 'BASH'
  # the page the words so far name (fzx debug tail), then the operands after it
  while ((i < COMP_CWORD)); do
    w="${COMP_WORDS[i]}"
    if [[ " ${kids[$page]-} " == *" $w "* ]] && ((n == 0)); then
      page="$page $w"
    elif [[ "$w" != -* ]] && [[ -z "${swcomp[$page $prev]+x}" || "$w" != "${COMP_WORDS[i]}" ]]; then
      [[ -n "${swcomp[$page ${COMP_WORDS[i - 1]}]+x}" && "${COMP_WORDS[i - 1]}" != *=* ]] || ((++n))
    fi
    ((i++))
  done
  COMPREPLY=()
  # fzx help: a command, then its own commands; or a module
  if [[ "$page" == "fzx help" && "$cur" != -* ]]; then
    if ((COMP_CWORD == 2)); then
      COMPREPLY=($(compgen -W "${kids[fzx]}" -- "$cur"))
      _fzx_words _fzx_targets
    elif ((COMP_CWORD == 3)) && [[ -n "${kids[fzx ${COMP_WORDS[2]}]-}" ]]; then
      COMPREPLY=($(compgen -W "${kids[fzx ${COMP_WORDS[2]}]}" -- "$cur"))
    fi
    return 0
  fi
  # a switch's value: --to=left, or --to left
  if [[ "$cur" == --*=* && -n "${swcomp[$page ${cur%%=*}]+x}" ]]; then
    comp="${swcomp[$page ${cur%%=*}]}"
    local pre="${cur%%=*}="
    COMP_WORDS[COMP_CWORD]="${cur#*=}"
    _fzx_words "$comp"
    COMPREPLY=("${COMPREPLY[@]/#/$pre}")
    return 0
  fi
  if [[ -n "${swcomp[$page $prev]+x}" ]]; then
    _fzx_words "${swcomp[$page $prev]}"
    return 0
  fi
  if [[ "$cur" == -* ]]; then
    COMPREPLY=($(compgen -W "${switches[$page]-} -h --help" -- "$cur"))
    [[ "${COMPREPLY[*]}" == *= ]] && compopt -o nospace 2> /dev/null
    return 0
  fi
  if ((n == 0)) && [[ -n "${kids[$page]-}" ]]; then
    COMPREPLY=($(compgen -W "${kids[$page]}" -- "$cur"))
    [[ "$page" == fzx ]] && _fzx_words _fzx_targets
    return 0
  fi
  comp="${opcomp[$page $((n + 1))]-${oprest[$page]-}}"
  [[ -n "$comp" ]] && _fzx_words "$comp"
  [[ "$page" == fzx ]] && _fzx_words _files
  return 0
}
complete -F _fzx fzx
BASH
}


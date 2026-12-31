#!/usr/bin/env bash
# keybindings source. Lines are "id<TAB>display<TAB>data", by mode:
#   zsh   id: a bindkey line (bindkey -M viins "^R" fzx-history-widget); data: the widget
#   tmux  the tmux module's keys rows (id: the bind-key line; data: its metadata)
#   fzf   id: the key; data: where the binding comes from (yours, fzf)
#   keys  every key fzf knows, the id; data: what binds it (yours, fzf, fzx; joined with a comma), or free
# Mode from $FZX_MODE (default zsh).

KEYS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# keybindings::zsh_dump_path <var>
keybindings::zsh_dump_path() {
  printf -v "$1" '%s/keybindings/zsh.tsv' "$FZX_STATE_DIR"
}

# keybindings::zsh_dump: the shell's bindings and user widgets (dump.zsh): the dump shell/fzx.zsh keeps
# while it is younger than FZX_KEYBINDINGS_ZSH_TTL, else a fresh one from an interactive zsh (kept too)
keybindings::zsh_dump() {
  local file age
  keybindings::zsh_dump_path file
  if [[ -s "$file" ]]; then
    age=$(($(date +%s) - $(stat -c %Y -- "$file")))
    ((age < ${FZX_KEYBINDINGS_ZSH_TTL:-86400})) && { command cat -- "$file"; return 0; }
  fi
  command -v zsh > /dev/null || {
    printf 'keybindings: zsh not found\n' >&2
    return 2
  }
  mkdir -p -- "${file%/*}"
  local tmp
  fzx::mktemp tmp || return 1
  # the marker cuts whatever the user's startup files print. setsid: an interactive zsh takes the terminal
  # (its foreground process group), which would stop fzf; in a new session it has no terminal to take
  timeout 20 setsid -w zsh -ic "source ${KEYS_DIR@Q}/dump.zsh; print -r -- @@FZX@@; fzx-keys-dump" < /dev/null 2> /dev/null |
    sed '0,/^@@FZX@@$/d' > "$tmp"
  if [[ -s "$tmp" ]]; then
    mv -f -- "$tmp" "$file"
    command cat -- "$file"
  else
    rm -f -- "$tmp"
    printf 'keybindings: could not read the bindings from zsh -ic\n' >&2
    return 1
  fi
}

# keybindings::zle_docs: "widget<TAB>first sentence<TAB>description" for zsh's standard widgets, from the
# STANDARD WIDGETS section of zshzle(1); cached until the man page changes, which is looked for (man -w, a fork)
# only once the cache is a day old
keybindings::zle_docs() {
  local cache="$FZX_CACHE_DIR/keybindings/zle.tsv" page
  if [[ -s "$cache" ]] && (($(date +%s) - $(stat -c %Y -- "$cache") < 86400)); then
    command cat -- "$cache"
    return 0
  fi
  page="$(command man -w zshzle 2> /dev/null)" || return 0
  if [[ ! -s "$cache" || "$page" -nt "$cache" ]]; then
    mkdir -p -- "${cache%/*}"
    local tmp
    fzx::mktemp tmp || return 0
    MANWIDTH=1000 command man zshzle 2> /dev/null | command col -bx | awk '
      function flush(   first) {
        if (name == "") return
        gsub(/  +/, " ", text); sub(/^ /, "", text)
        first = text; if (match(first, /\. /)) first = substr(first, 1, RSTART)
        print name "\t" first "\t" text; name = ""; text = ""
      }
      /^STANDARD WIDGETS/ { on = 1; next }
      on && /^[A-Z]/ { flush(); on = 0 }
      !on { next }
      /^       [a-z][a-z0-9-]*( |$)/ { flush(); name = $1; next }
      /^              / && name != "" { text = text " " $0 }
      END { flush() }' > "$tmp" && mv -f -- "$tmp" "$cache"
  fi
  command cat -- "$cache"
}

# keybindings::zsh_rows_kept: the zsh rows of the current dump, kept while they are newer than the dump and zle's
# docs (the list and every preview read them; building them takes about half a second)
keybindings::zsh_rows_kept() {
  local dump file docs="$FZX_CACHE_DIR/keybindings/zle.tsv" key text
  text="$(keybindings::zsh_dump)" || return
  keybindings::zsh_dump_path dump
  key="$(printf '%s|%s|%s' "${NO_COLOR:+plain}" "${FZX_KEYBINDINGS_ZSH_SKIP[*]}" "${FZX_COLORS[keys_widget]:-}" | cksum)"
  file="$FZX_CACHE_DIR/keybindings/zsh_rows.${key%% *}"
  if [[ -s "$file" && "$file" -nt "$dump" && (! -e "$docs" || "$file" -nt "$docs") ]]; then
    command cat -- "$file"
    return 0
  fi
  mkdir -p -- "${file%/*}"
  local tmp
  fzx::mktemp tmp || return 1
  keybindings::zsh_rows <<< "$text" > "$tmp" && mv -f -- "$tmp" "$file" && command cat -- "$file"
}

# the zsh rows: dump lines (stdin) with the zle docs and the user widgets' first comment lines
keybindings::zsh_rows() {
  local m=$'\e['"${FZX_COLORS[keys_map]:-38;5;250}m" k=$'\e['"${FZX_COLORS[keys_key]:-1;38;5;255}m"
  local w=$'\e['"${FZX_COLORS[keys_widget]:-38;5;117}m" u=$'\e['"${FZX_COLORS[keys_user]:-38;5;147}m"
  local d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && m="" k="" w="" u="" d="" r=""
  awk -F'\t' -v skip=" ${FZX_KEYBINDINGS_ZSH_SKIP[*]} " -v cm="$m" -v ck="$k" -v cw="$w" -v cu="$u" -v cd="$d" -v r="$r" '
    BEGIN {
      n = split("^[[200~ ^[[1;5A ^[[1;5B ^[[1;5C ^[[1;5D ^[[1;3A ^[[1;3B ^[[1;3C ^[[1;3D ^[[1~ ^[[4~ ^[[3~ ^[[2~ ^[[5~ ^[[6~ ^[[A ^[[B ^[[C ^[[D ^[OA ^[OB ^[OC ^[OD ^[[H ^[[F ^[OH ^[OF ^[[Z", seqs, " ")
      split("paste ctrl-up ctrl-down ctrl-right ctrl-left alt-up alt-down alt-right alt-left home end delete insert pgup pgdn up down right left up down right left home end home end shift-tab", names, " ")
    }
    # a key in bindkey notation ("^X^E", "^[f") -> "ctrl-x ctrl-e", "alt-f"
    function friendly(key,   out, t, alt, i, hit, used) {
      out = ""; alt = 0
      while (key != "") {
        hit = 0
        for (i = 1; i <= n; i++) if (index(key, seqs[i]) == 1) { t = names[i]; key = substr(key, length(seqs[i]) + 1); hit = 1; break }
        if (!hit) {
          if (substr(key, 1, 2) == "^[" && length(key) > 2) { alt = 1; key = substr(key, 3); continue }
          if (substr(key, 1, 3) == "\\M-") { alt = 1; key = substr(key, 4); continue }
          t = substr(key, 1, 2); used = 2
          if (t == "^?") t = "bspace"
          else if (t == "^I") t = "tab"
          else if (t == "^M") t = "enter"
          else if (t == "^[") t = "esc"
          else if (substr(t, 1, 1) == "^" && length(t) == 2) t = "ctrl-" tolower(substr(t, 2, 1))
          else if (substr(t, 1, 1) == "\\" && length(t) == 2) t = substr(t, 2, 1)
          else { t = substr(key, 1, 1); used = 1 }
          key = substr(key, used + 1)
          if (t == " ") t = "space"
        }
        out = out (out == "" ? "" : " ") (alt ? "alt-" : "") t; alt = 0
      }
      return out
    }
    # the comment right above the function definition in its file (or, for a file named after the
    # function, its first comment)
    function comment(fn, file,   line, lines, i, j, def, base, s) {
      if (file == "") return ""
      # each file read once: many widgets come from one plugin file
      if (!(file in nread)) {
        nread[file] = 0
        while ((getline line < file) > 0) text[file, ++nread[file]] = line
        close(file)
      }
      i = nread[file]
      for (j = 1; j <= i; j++) lines[j] = text[file, j]
      for (j = 1; j <= i; j++) {
        s = lines[j]; sub(/^[ \t]+/, "", s); sub(/^function[ \t]+/, "", s)
        if (index(s, fn) == 1 && substr(s, length(fn) + 1, 1) ~ /^([ \t({]|)$/) { def = j; break }
      }
      if (def) {
        # the comment line nearest the definition with words in it (in dotfiles, unrelated comments and
        # section rules often stack up above a function)
        for (j = def - 1; j >= 1 && lines[j] ~ /^[ \t]*#/; j--)
          if (lines[j] ~ /[[:alpha:]]/ && lines[j] !~ /^[ \t]*#+[ \t]*(--|==)/) { s = lines[j]; sub(/^[ \t]*#+[ \t]*/, "", s); return s }
        return ""
      }
      base = file; sub(/.*\//, "", base)
      if (base != fn) return ""
      for (j = 1; j <= i; j++) if (lines[j] ~ /^[ \t]*#/ && lines[j] !~ /^#!|^#compdef|vim:/) { s = lines[j]; sub(/^[ \t]*#+[ \t]*/, "", s); return s }
      return ""
    }
    FILENAME == "-" && $1 == "user" { ufn[$2] = $3; ufile[$2] = $4; next }
    FILENAME == "-" && $1 == "bind" { binds[++nb] = $2 "\t" $3; next }
    FILENAME != "-" { doc[$1] = $2; next }
    END {
      for (b = 1; b <= nb; b++) {
        split(binds[b], f, "\t"); map = f[1]; line = f[2]
        if (!match(line, /^"([^"\\]|\\.)*"/)) continue
        raw = substr(line, 1, RLENGTH); rest = substr(line, RLENGTH + 1)
        if (substr(rest, 1, 1) == "-") continue          # a range ("^@"-"^I" self-insert)
        sub(/^ /, "", rest); widget = rest
        if (index(skip, " " widget " ")) continue
        key = substr(raw, 2, length(raw) - 2)
        if (substr(widget, 1, 1) == "\"") { shown = "send " widget; desc = "types the string"; c = cd }
        # zsh-syntax-highlighting (and fast-) rebind zle widgets to wrappers that call them: still the widget
        else if ((widget in ufn) && ufn[widget] ~ /^_zsh_highlight_widget_/ && (widget in doc)) { shown = widget; c = cw; desc = doc[widget] }
        else if (ufn[widget] ~ /^_zsh_highlight_widget_/) { shown = widget; c = cu; desc = "user widget (wrapped)" }
        else if (widget in ufn) {
          shown = widget; c = cu
          if (!(widget in udesc)) udesc[widget] = comment(ufn[widget], ufile[widget])
          desc = udesc[widget]; if (desc == "") desc = (ufn[widget] != widget ? "-> " ufn[widget] : "user widget")
        } else { shown = widget; c = cw; desc = doc[widget] }
        # rows held until every keymap is seen (nrow: friendly() uses n)
        nrow++; omap[nrow] = map; oraw[nrow] = raw; orest[nrow] = rest; okey[nrow] = friendly(key); oc[nrow] = c
        oshown[nrow] = shown; odesc[nrow] = desc; owidget[nrow] = widget
        if (length(map) > mapw) mapw = length(map)
      }
      # the keymap column as wide as the widest keymap (histdb-isearch, menuselect, listscroll)
      if (mapw < 8) mapw = 8
      for (i = 1; i <= nrow; i++)
        printf "bindkey -M %s %s %s\t%s%-" mapw "s%s %s%-18s%s %s%-32s%s %s%s%s\t%s\n", omap[i], oraw[i], orest[i],
          cm, omap[i], r, ck, okey[i], r, oc[i], oshown[i], r, cd, odesc[i], r, owidget[i]
    }' <(keybindings::zle_docs) -
}

# the fzf rows: your bindings (FZF_DEFAULT_OPTS and its file), then the fzf defaults you leave alone
keybindings::fzf_rows() {
  local k=$'\e['"${FZX_COLORS[keys_key]:-1;38;5;255}m" y=$'\e['"${FZX_COLORS[help_global]:-1;38;5;110}m"
  local d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m'
  [[ -n "${NO_COLOR:+x}" ]] && k="" y="" d="" r=""
  fzx::require keys
  awk -F'\t' -v ck="$k" -v cy="$y" -v cd="$d" -v r="$r" '
    NR == FNR { if ($1 != "" && !seen[$1]++) printf "%s\t%s%-14s%s %syours%s %s\tyours\n", $1, ck, $1, r, cy, r, $2; next }
    !($1 in seen) { printf "%s\t%s%-14s%s %sfzf  %s %s\tfzf\n", $1, ck, $1, r, cd, r, $2 }' \
    <(fzx::user_binds 2> /dev/null) <(printf '%s\n' "$FZX_FZF_DEFAULT_BINDS")
}

# keybindings::fzf_keys: "key<TAB>its other names" for every key fzf knows, from the AVAILABLE KEYS section of its manual
# (`fzf --man`), its patterns (ctrl-[a-z], alt-[*], f[1-12]) spelled out; kept per fzf version
keybindings::fzf_keys() {
  local version cache tmp
  version="$(command fzf --version 2> /dev/null)"
  cache="$FZX_CACHE_DIR/keybindings/fzf-keys-${version//[^A-Za-z0-9.]/_}.tsv"
  if [[ ! -s "$cache" ]]; then
    mkdir -p -- "${cache%/*}" && fzx::mktemp tmp || return 1
    MANWIDTH=100 command fzf --man 2> /dev/null | command col -bx | awk '
      function put(k, also) { if (!(k in seen)) { seen[k] = 1; key[++n] = k; syn[k] = also } }
      /^ *AVAILABLE KEYS/ { on = 1; next }
      !on { next }
      /^ *or any single/ || /^ *AVAILABLE EVENTS/ { exit }
      $1 !~ /^[a-z][a-z0-9-]*([\\\]^\/]|\[[^ ]*\])?$/ { next }
      {
        k = $1; also = ""
        if (match($0, /\([a-z0-9_ -]+\)/)) also = substr($0, RSTART + 1, RLENGTH - 2)
        if (k ~ /\[a-z\]$/) { sub(/\[a-z\]$/, "", k); for (i = 97; i < 123; i++) put(k sprintf("%c", i), "") }
        else if (k == "f[1-12]") for (i = 1; i <= 12; i++) put("f" i, "")
        else if (k == "alt-[*]") { for (i = 97; i < 123; i++) put("alt-" sprintf("%c", i), ""); for (i = 33; i < 127; i++) if (i < 97 || i > 122) put("alt-" sprintf("%c", i), "") }
        else put(k, also)
      }
      END {
        # one key under two names (ctrl-m is enter; ctrl-i, which the manual leaves out, tab): the name of its own
        syn["tab"] = syn["tab"] (syn["tab"] == "" ? "" : " ") "ctrl-i"
        for (i = 1; i <= n; i++) { m = split(syn[key[i]], a, " "); for (j = 1; j <= m; j++) other[a[j]] = 1 }
        for (i = 1; i <= n; i++) if (!(key[i] in other)) print key[i] "\t" syn[key[i]]
      }' > "$tmp"
    if [[ -s "$tmp" ]]; then mv -f -- "$tmp" "$cache"; else rm -f -- "$tmp"; return 1; fi
  fi
  command cat -- "$cache"
}

# keybindings::fzx_binds: "key<TAB>what it does" for the keys fzx takes on every screen (FZX_KEYS without a module's own)
keybindings::fzx_binds() {
  local name key keys=()
  for name in "${!FZX_KEYS[@]}"; do
    [[ "$name" == *.* || -z "${FZX_KEYS[$name]}" ]] && continue
    fzx::split_keys "${FZX_KEYS[$name]}" keys
    for key in "${keys[@]}"; do printf '%s\t%s\n' "$key" "${name//_/ }"; done
  done
  # the toggles' digits, and those digits shifted (lib/opts.sh)
  ((${FZX_TOGGLE_DIGIT_KEYS:-1})) || return 0
  for key in 1 2 3 4 5 6 7 8; do printf 'alt-%s\ttoggle %s\n' "$key" "$key"; done
  name='!@#$%&*' keys=(1 2 3 4 5 7 8)
  for key in 0 1 2 3 4 5 6; do printf 'alt-%s\ttoggle %s\n' "${name:key:1}" "${keys[key]}"; done
}

# keybindings::keys_rows: every key fzf knows with what binds it: fzx (its screens only), yours, fzf's default; the free
# toggle leaves the ones nothing binds
keybindings::keys_rows() {
  local k=$'\e['"${FZX_COLORS[keys_key]:-1;38;5;255}m" y=$'\e['"${FZX_COLORS[help_global]:-1;38;5;110}m"
  local x=$'\e['"${FZX_COLORS[keys_user]:-38;5;147}m" d=$'\e['"${FZX_COLORS[dim]:-38;5;244}m" r=$'\e[0m' keys free=0
  [[ -n "${NO_COLOR:+x}" ]] && k="" y="" x="" d="" r=""
  [[ " ${FZX_TOGGLES:-} " == *" free "* ]] && free=1
  keys="$(keybindings::fzf_keys)" || {
    fzx::note_row 2 "fzf --man lists no keys here (it needs man, and fzf 0.53 or later)"
    return 0
  }
  fzx::require keys
  awk -F'\t' -v ck="$k" -v cy="$y" -v cx="$x" -v cd="$d" -v r="$r" -v free="$free" '
    pass == 1 { order[++n] = $1; names[$1] = $2; m = split($2, a, " "); for (i = 1; i <= m; i++) canon[a[i]] = $1; next }
    {
      key = ($1 in canon) ? canon[$1] : $1
      # a character bound on its own ("?", "j"); events (start, load) are no keys
      if (!(key in names)) { if (length(key) != 1) next; order[++n] = key; names[key] = "" }
      if (!((pass, key) in act)) act[pass, key] = $2
    }
    END {
      for (i = 1; i <= n; i++) {
        key = order[i]; from = ""; shown = ""
        if ((2, key) in act) { from = "fzx"; shown = cx "fzx  " r " " act[2, key] }
        if ((3, key) in act) { from = from (from == "" ? "" : ",") "yours"; shown = shown (shown == "" ? "" : "  ") cy "yours" r " " act[3, key] }
        if ((4, key) in act) { shown = shown (shown == "" ? "" : "  ") (from ~ /yours/ ? cd "over fzf" r : cd "fzf  " r) " " act[4, key]; from = from (from == "" ? "" : ",") "fzf" }
        if (from != "" && free) continue
        if (from == "") { from = "free"; shown = cd "free" r }
        printf "%s\t%s%-22s%s %s%s\t%s\n", key, ck, key, r, shown, (names[key] == "" ? "" : "  " cd "(" names[key] ")" r), from
      }
    }' pass=1 <(printf '%s\n' "$keys") pass=2 <(keybindings::fzx_binds) pass=3 <(fzx::user_binds 2> /dev/null) \
    pass=4 <(printf '%s\n' "$FZX_FZF_DEFAULT_BINDS") | fzx::or_note 2 "no free key"
}

keybindings::source() {
  case "${FZX_MODE:-zsh}" in
    zsh)
      local dump
      keybindings::zsh_rows_kept
      ;;
    tmux) FZX_MODE=keys "$FZX_ROOT/modules/tmux-env/source.sh" ;;
    fzf) keybindings::fzf_rows ;;
    keys) keybindings::keys_rows ;;
    *)
      printf 'keybindings: unknown mode: %s\n' "$FZX_MODE" >&2
      return 2
      ;;
  esac
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] && {
  source "$(dirname "${BASH_SOURCE[0]}")/../../lib/core.sh"
  fzx::require log config
  fzx::config_load "$KEYS_DIR" keybindings
  keybindings::source "$@"
}

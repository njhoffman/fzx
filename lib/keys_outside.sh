#!/usr/bin/env bash
# keys_outside: keys taken before fzf sees them, for the keys page (lib/keys.sh): tmux's root table, i3's
# default-mode bindings and alacritty's key bindings (FZX_KEYS_OUTSIDE names the sources).
#
# fzx::outside_keys prints "key<TAB>source<TAB>state<TAB>what" rows, keys in fzf's names (fzx::key_name):
#   taken   the key never reaches fzf; what: what it does instead
#   passes  it reaches fzf in some cases (a tmux bind that sends the same key on in one of its branches, an
#           alacritty binding limited to a mode); what: what it does otherwise
#   remap   the key reaches fzf as another key; what: that key (alacritty's chars, a tmux bind sending
#           another key)
# Keys fzf cannot see at all (i3's and alacritty's super, mouse keys) are left out, except remaps from them:
# super-p sending f12 is a way to type f12.

# fzx::outside_keys
fzx::outside_keys() {
  local src
  for src in ${FZX_KEYS_OUTSIDE-tmux i3 alacritty}; do
    case "$src" in
      tmux) fzx::_outside_tmux ;;
      i3) fzx::_outside_i3 ;;
      alacritty) fzx::_outside_alacritty ;;
      *) fzx::log warn "FZX_KEYS_OUTSIDE: unknown source $src" ;;
    esac
  done | fzx::_outside_names
}

# fzx::_outside_names: the key and a remap's target in fzf's names, first row per key wins. A terminal's keys
# are physical ones and keep their names (ctrl-m there is not the enter key); tmux's and i3's fold fzf's
# synonyms (fzx::key_name)
fzx::_outside_names() {
  local k s st w fk fw
  local -A seen=()
  while IFS=$'\t' read -r k s st w; do
    [[ -n "$k" ]] || continue
    fzx::key_name "$k" fk
    [[ "$s" == alacritty ]] || k="$fk"
    [[ -n "${seen[$k]:-}" ]] && continue
    if [[ "$st" == remap ]]; then
      fzx::key_name "$w" w
      fw="$w"
      [[ "$fk" == "ctrl-[" ]] && fk=esc
      # sent as itself (CSI u for a key the legacy encoding loses, ctrl-[ as esc): no remap
      [[ "$fw" == "$fk" ]] && continue
    fi
    seen[$k]=1
    printf '%s\t%s\t%s\t%s\n' "$k" "$s" "$st" "$w"
  done
}

# fzx::_outside_tmux: the root table's bindings (inside tmux only), mouse keys left out
fzx::_outside_tmux() {
  [[ -n "${TMUX:-}" ]] || return 0
  tmux list-keys -T root 2> /dev/null | awk '
    # tmux key name -> fzf key name
    function tkey(t,   mods, base, out) {
      mods = ""
      while (t ~ /^[CMS]-./) { mods = mods substr(t, 1, 1); t = substr(t, 3) }
      base = t
      if (base == "Enter") base = "enter"; else if (base == "Tab") base = "tab"; else if (base == "BTab") { base = "tab"; mods = mods "S" }
      else if (base == "Space") base = "space"; else if (base == "BSpace") base = "bspace"; else if (base == "Escape") base = "esc"
      else if (base == "PPage" || base == "PageUp" || base == "PgUp") base = "pgup"
      else if (base == "NPage" || base == "PageDown" || base == "PgDn") base = "pgdn"
      else if (base == "DC") base = "del"; else if (base == "IC") base = "insert"
      else if (base ~ /^(Up|Down|Left|Right|Home|End)$/) base = tolower(base)
      else if (base ~ /^F[0-9]+$/) base = "f" substr(base, 2)
      out = ""
      if (index(mods, "C")) out = out "ctrl-"
      if (index(mods, "M")) out = out "alt-"
      if (base == "tab" && index(mods, "S")) { sub(/tab$/, "", base); base = (out == "" ? "btab" : "shift-tab") }
      else if (index(mods, "S")) out = out "shift-"
      return out base
    }
    # words of a tmux command line: quotes and backslashes resolved, braces and ";" as words of their own
    function words(s, w,   n, i, c, q, cur, have) {
      n = 0; cur = ""; have = 0; q = ""
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (q != "") {
          if (c == "\\" && q == "\"") { i++; cur = cur substr(s, i, 1); continue }
          if (c == q) { q = ""; continue }
          cur = cur c; continue
        }
        if (c == "\"" || c == "\047") { q = c; have = 1; continue }
        if (c == "\\") { i++; cur = cur substr(s, i, 1); have = 1; continue }
        if (c == " " || c == "\t") { if (have) { w[++n] = cur; cur = ""; have = 0 }; continue }
        cur = cur c; have = 1
      }
      if (have) w[++n] = cur
      return n
    }
    # walk a command string: send-keys of the key itself (pass), of another key (sent), the first other
    # command (what); an if-shell branch given as a string is walked as a command of its own
    function walk(s,   w, n, i, cmd, j, a) {
      n = words(s, w)
      i = 1
      while (i <= n) {
        cmd = w[i]
        if (cmd == "{" || cmd == "}" || cmd == ";" || cmd == ";;") { i++; continue }
        sub(/;$/, "", cmd)
        if (cmd == "if-shell" || cmd == "if") {
          i++
          while (i <= n && w[i] ~ /^-/) { if (w[i] == "-t") i++; i++ }
          i++   # the condition
          for (j = 0; j < 2 && i <= n && w[i] != "{"; j++) { walk(w[i]); i++ }
          continue
        }
        if (cmd == "send-keys" || cmd == "send") {
          i++; a = 0
          while (i <= n && w[i] ~ /^-/) {
            if (w[i] ~ /X/ || w[i] ~ /l/) a = 1
            if (w[i] == "-N" || w[i] == "-t" || w[i] == "-c") i++
            i++
          }
          while (i <= n && w[i] != "{" && w[i] != "}" && w[i] != ";" && w[i] != ";;") {
            if (!a) { if (w[i] == key) pass = 1; else if (sent == "") sent = w[i] }
            i++
          }
          continue
        }
        # what it does: the command and the script it runs, else its first plain argument
        if (what == "" && cmd != "") {
          script = ""; plain = ""
          for (j = i + 1; j <= n && w[j] !~ /^[{};]$/ && w[j] != ";;"; j++) {
            a = w[j]
            if (script == "" && a ~ /\//) { split(a, sw, /[ \t]/); a = sw[1]; gsub(/["\047]/, "", a); sub(/^.*\//, "", a); script = a }
            else if (plain == "" && a !~ /^-/ && a !~ /^#\{/ && a !~ /[ \t]/) plain = a
          }
          what = cmd (script != "" ? " " script : plain != "" ? " " plain : "")
        }
        i++
        while (i <= n && w[i] != "{" && w[i] != "}" && w[i] != ";" && w[i] != ";;") i++
      }
    }
    {
      # bind-key [-nr] [-N note] -T root KEY command...: the command is the rest of the line after KEY
      line = $0; n = words(line, f)
      i = 2
      while (i <= n && f[i] ~ /^-/) { if (f[i] == "-T" || f[i] == "-N") i++; i++ }
      key = f[i]
      if (key == "" || key ~ /Mouse|Wheel|Click|Drag/) next
      # the command text: past "-T root" and the key in the raw line
      rest = line; p = index(rest, " root "); if (p) rest = substr(rest, p + 6)
      sub(/^[ \t]+/, "", rest); p = index(rest, " "); rest = (p ? substr(rest, p + 1) : "")
      pass = 0; sent = ""; what = ""
      walk(rest)
      gsub(/\t/, " ", what)
      if (pass) printf "%s\ttmux\tpasses\t%s\n", tkey(key), what
      else if (sent != "" && what == "") printf "%s\ttmux\tremap\t%s\n", tkey(key), tkey(sent)
      else printf "%s\ttmux\ttaken\t%s\n", tkey(key), (what != "" ? what : "sends " tkey(sent))
    }'
}

# fzx::_outside_i3_files <config>: the config and the files it includes, depth first (include's globs, ~ and
# paths relative to the including file's directory); a file already listed is not read again (include cycles)
fzx::_outside_i3_files() {
  local -A _seen=()
  fzx::_outside_i3_walk "$1"
}

# fzx::_outside_i3_walk <file>: fzx::_outside_i3_files's step (its _seen)
fzx::_outside_i3_walk() {
  local cfg="$1" dir line pat f lines=() files=()
  # its path without "." and "dir/.." steps (conf.d/../config is the config), without a fork per file
  [[ "$cfg" == /* ]] || cfg="$PWD/$cfg"
  while [[ "$cfg" == */./* ]]; do cfg="${cfg//\/.\//\/}"; done
  while [[ "$cfg" =~ ^(.*)/[^/]+/\.\./(.*)$ ]]; do cfg="${BASH_REMATCH[1]}/${BASH_REMATCH[2]}"; done
  [[ -r "$cfg" && -z "${_seen[$cfg]:-}" ]] || return 0
  _seen[$cfg]=1
  printf '%s\n' "$cfg"
  dir="${cfg%/*}"
  mapfile -t lines < "$cfg"
  for line in "${lines[@]}"; do
    [[ "$line" =~ ^[[:space:]]*include[[:space:]]+(.+)$ ]] || continue
    pat="${BASH_REMATCH[1]%"${BASH_REMATCH[1]##*[![:space:]]}"}"
    pat="${pat#\"}" pat="${pat%\"}"
    pat="${pat/#\~/$HOME}"
    [[ "$pat" == /* ]] || pat="$dir/$pat"
    # shellcheck disable=SC2206  # the glob is the point
    files=($pat)
    for f in "${files[@]}"; do
      [[ -f "$f" ]] && fzx::_outside_i3_walk "$f"
    done
  done
}

# fzx::_outside_i3: i3's default-mode bindsym lines without super (Mod4), all taken. FZX_KEYS_I3_CONFIG: the
# config (default: i3's own lookup, ~/.config/i3/config first)
fzx::_outside_i3() {
  local cfg="${FZX_KEYS_I3_CONFIG:-}" c
  if [[ -z "$cfg" ]]; then
    for c in "${XDG_CONFIG_HOME:-$HOME/.config}/i3/config" "$HOME/.i3/config"; do
      [[ -r "$c" ]] && { cfg="$c"; break; }
    done
  fi
  [[ -n "$cfg" && -r "$cfg" ]] || return 0
  local files=()
  mapfile -t files < <(fzx::_outside_i3_files "$cfg")
  ((${#files[@]})) || return 0
  awk '
    function ksym(s,   m) {
      if (s ~ /^[A-Za-z]$/) return tolower(s)
      m = s
      if (s == "Return" || s == "KP_Enter") m = "enter"; else if (s == "Escape") m = "esc"; else if (s == "space") m = "space"
      else if (s == "Tab") m = "tab"; else if (s == "BackSpace") m = "bspace"; else if (s == "Delete") m = "del"
      else if (s == "Insert") m = "insert"; else if (s == "Home") m = "home"; else if (s == "End") m = "end"
      else if (s == "Prior" || s == "Page_Up") m = "pgup"; else if (s == "Next" || s == "Page_Down") m = "pgdn"
      else if (s ~ /^(Left|Right|Up|Down)$/) m = tolower(s); else if (s ~ /^F[0-9]+$/) m = "f" substr(s, 2)
      else if (s == "bracketleft") m = "["; else if (s == "bracketright") m = "]"; else if (s == "minus") m = "-"
      else if (s == "equal") m = "="; else if (s == "comma") m = ","; else if (s == "period") m = "."
      else if (s == "slash") m = "/"; else if (s == "semicolon") m = ";"; else if (s == "apostrophe") m = "\047"
      else if (s == "grave") m = "`"; else if (s == "backslash") m = "\\"; else if (s ~ /^[0-9]$/) m = s
      else m = ""
      return m
    }
    # expand(s): its variables, the longest name that fits at each place ($mod before $m), as i3 reads them
    function expand(s,   out, v, best) {
      out = ""
      while (match(s, /\$/)) {
        out = out substr(s, 1, RSTART - 1); s = substr(s, RSTART); best = ""
        for (v in vars) if (length(v) > length(best) && index(s, v) == 1) best = v
        if (best == "") { out = out "$"; s = substr(s, 2) } else { out = out vars[best]; s = substr(s, length(best) + 1) }
      }
      return out s
    }
    # a line continued with a backslash joins the next
    /\\$/ { sub(/\\$/, ""); held = held $0 " "; next }
    {
      line = held $0; held = ""
      sub(/^[ \t]+/, "", line)
      if (line ~ /^#/ || line == "") next
      # blocks: mode "x" { ... }, bar { ... }: only the top level is the default mode
      if (line ~ /\{[ \t]*$/) { depth++; next }
      if (line ~ /^\}/) { if (depth > 0) depth--; next }
      if (line ~ /^set[ \t]+\$/) { split(line, a, /[ \t]+/); v = line; sub(/^set[ \t]+\$[^ \t]+[ \t]+/, "", v); vars[a[2]] = expand(v); next }
      if (depth > 0 || line !~ /^bindsym[ \t]/) next
      n = split(line, w, /[ \t]+/)
      i = 2
      while (i <= n && w[i] ~ /^--/) i++
      combo = expand(w[i])
      cmd = ""
      for (j = i + 1; j <= n; j++) cmd = cmd (cmd == "" ? "" : " ") w[j]
      cmd = expand(cmd)
      sub(/^exec[ \t]+(--no-startup-id[ \t]+)?/, "exec ", cmd)
      if (cmd ~ /^exec /) { c = cmd; sub(/^exec[ \t]+["]?/, "", c); split(c, cw, /[ \t"]/); c = cw[1]; sub(/^.*\//, "", c); cmd = "exec " c }
      m = split(combo, parts, "+")
      mods = ""; skip = 0
      for (j = 1; j < m; j++) {
        p = parts[j]
        if (p == "Mod4" || p == "Super" || p == "Mod2" || p == "Mod3" || p == "Mod5" || p == "Lock") skip = 1
        else if (p == "Mod1") mods = mods "a"; else if (p == "Control" || p == "Ctrl") mods = mods "c"
        else if (p == "Shift") mods = mods "s"
      }
      if (skip) next
      k = ksym(parts[m]); if (k == "") next
      out = (index(mods, "c") ? "ctrl-" : "") (index(mods, "a") ? "alt-" : "")
      if (index(mods, "s")) { if (k ~ /^[a-z]$/ && out == "alt-") k = toupper(k); else out = out "shift-" }
      gsub(/\t/, " ", cmd)
      printf "%s\ti3\ttaken\t%s\n", out k, cmd
    }' "${files[@]}"
}

# fzx::_outside_alacritty: alacritty's [keyboard] bindings (inline tables or [[keyboard.bindings]]), its
# imports' too. chars: the key it types (remap), or taken when that is no single key (a tmux prefix
# sequence); action: taken (passes with a mode); super keys only as remaps. FZX_KEYS_ALACRITTY_CONFIG: the
# config (default: alacritty's own lookup)
fzx::_outside_alacritty() {
  local cfg="${FZX_KEYS_ALACRITTY_CONFIG:-}" c base imp
  if [[ -z "$cfg" ]]; then
    base="${XDG_CONFIG_HOME:-$HOME/.config}"
    for c in "$base/alacritty/alacritty.toml" "$base/alacritty.toml" "$HOME/.config/alacritty/alacritty.toml" \
      "$HOME/.alacritty.toml"; do
      [[ -r "$c" ]] && { cfg="$c"; break; }
    done
  fi
  [[ -n "$cfg" && -r "$cfg" ]] || return 0
  local files=("$cfg")
  # import = ["a.toml", "~/b.toml"] (in [general], or at the top in older configs), relative to the config
  while IFS= read -r imp; do
    imp="${imp/#\~/$HOME}"
    [[ "$imp" == /* ]] || imp="$(dirname -- "$cfg")/$imp"
    [[ -r "$imp" ]] && files+=("$imp")
  done < <(awk '/^[ \t]*import[ \t]*=/ { on = 1 } on { s = $0; while (match(s, /"[^"]*"|\047[^\047]*\047/)) { print substr(s, RSTART + 1, RLENGTH - 2); s = substr(s, RSTART + RLENGTH) } } on && /\]/ { on = 0 }' "$cfg")
  awk '
    function hex(h,   i, v, c) { v = 0; h = tolower(h); for (i = 1; i <= length(h); i++) { c = index("0123456789abcdef", substr(h, i, 1)); v = v * 16 + c - 1 }; return v }
    # a TOML string field of an inline table or key line: name = "..." (escapes kept), or a literal one in single
    # quotes, which has none: its backslashes are doubled, to be read as such
    function field(s, name,   p, i, c, out) {
      if (!match(s, "(^|[{, \t])" name "[ \t]*=[ \t]*[\"\047]")) return ""
      p = RSTART + RLENGTH; out = ""
      if (substr(s, p - 1, 1) == "\047") {
        s = substr(s, p); i = index(s, "\047"); if (!i) return ""
        out = substr(s, 1, i - 1); gsub(/\\/, "&&", out); found = 1
        return out
      }
      for (i = p; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (c == "\\") { out = out c substr(s, i + 1, 1); i++; continue }
        if (c == "\"") { found = 1; return out }
        out = out c
      }
      return out
    }
    # TOML escapes -> code points (space-separated)
    function cps(s,   i, c, out, n) {
      out = ""
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (c == "\\") {
          c = substr(s, i + 1, 1)
          if (c == "u") { n = hex(substr(s, i + 2, 4)); i += 5 }
          else if (c == "U") { n = hex(substr(s, i + 2, 8)); i += 9 }
          else if (c == "x") { n = hex(substr(s, i + 2, 2)); i += 3 }
          else { i++; n = (c == "e" ? 27 : c == "n" ? 10 : c == "t" ? 9 : c == "r" ? 13 : c == "b" ? 8 : ord[c]) }
        } else n = ord[c]
        out = out (out == "" ? "" : " ") n
      }
      return out
    }
    function chr(n) { return n >= 32 && n < 127 ? sprintf("%c", n) : "" }
    function mods_prefix(m,   o) { o = ""; if (m ~ /c/) o = o "ctrl-"; if (m ~ /a/) o = o "alt-"; if (m ~ /s/) o = o "shift-"; return o }
    # a code point as a key: named ones, a letter (uppercase with shift and no ctrl), a character
    function cpkey(n, m,   k) {
      if (n == 13) k = "enter"; else if (n == 9) k = "tab"; else if (n == 32) k = "space"; else if (n == 127) k = "bspace"
      else if (n == 27) k = "esc"; else k = chr(n)
      if (k == "") return ""
      # an uppercase code point is the shifted letter (CSI 80;3u: alt-P)
      if (k ~ /^[A-Z]$/) { sub(/s/, "", m); if (m ~ /c/) { k = tolower(k); m = m "s" } }
      else if (k ~ /^[a-z]$/) { if (m ~ /s/ && m !~ /c/) { k = toupper(k); sub(/s/, "", m) } }
      else if (length(k) == 1 && m ~ /s/ && m !~ /c/) sub(/s/, "", m)
      if (k == "tab" && m == "s") return "btab"
      return mods_prefix(m) k
    }
    # CSI modifier parameter (1 + bits: shift 1, alt 2, ctrl 4) -> "csa" letters
    function csimods(p,   b, m) { b = p - 1; m = ""; if (int(b / 4) % 2) m = m "c"; if (int(b / 2) % 2) m = m "a"; if (b % 2) m = m "s"; return m }
    # the code points as one key, or "" for anything else (two keys, a tmux prefix sequence)
    function bytes2key(s,   n, a, i, last, params, p1, p2, pm, tilde) {
      n = split(s, a, " ")
      if (n == 1) {
        if (a[1] == 127) return "bspace"; if (a[1] == 13) return "enter"; if (a[1] == 9) return "tab"; if (a[1] == 27) return "esc"
        if (a[1] >= 1 && a[1] <= 26) return "ctrl-" sprintf("%c", a[1] + 96)
        return cpkey(a[1], "")
      }
      if (a[1] != 27) return ""
      if (n == 2) {
        if (a[2] == 127) return "alt-bspace"
        if (a[2] >= 1 && a[2] <= 26) return "ctrl-alt-" sprintf("%c", a[2] + 96)
        if (a[2] == 32) return "alt-space"
        return chr(a[2]) == "" ? "" : "alt-" chr(a[2])
      }
      # ESC O P..S: f1..f4
      if (n == 3 && a[2] == 79 && a[3] >= 80 && a[3] <= 83) return "f" (a[3] - 79)
      if (a[2] != 91) return ""
      if (n == 3) { if (a[3] == 65) return "up"; if (a[3] == 66) return "down"; if (a[3] == 67) return "right"; if (a[3] == 68) return "left"; if (a[3] == 72) return "home"; if (a[3] == 70) return "end"; return "" }
      last = a[n]; params = ""
      for (i = 3; i < n; i++) params = params sprintf("%c", a[i])
      if (params !~ /^[0-9;]+$/) return ""
      p1 = params; p2 = 1; if (index(params, ";")) { p1 = substr(params, 1, index(params, ";") - 1); p2 = substr(params, index(params, ";") + 1) }
      pm = csimods(p2 + 0)
      if (last == 117) return cpkey(p1 + 0, pm)   # CSI cp;mods u
      if (last == 126) {                         # CSI n;mods ~
        tilde = ""
        if (p1 == 2) tilde = "insert"; else if (p1 == 3) tilde = "del"; else if (p1 == 5) tilde = "pgup"; else if (p1 == 6) tilde = "pgdn"
        else if (p1 == 1 || p1 == 7) tilde = "home"; else if (p1 == 4 || p1 == 8) tilde = "end"
        else if (p1 == 15) tilde = "f5"; else if (p1 >= 17 && p1 <= 21) tilde = "f" (p1 - 11); else if (p1 == 23) tilde = "f11"; else if (p1 == 24) tilde = "f12"
        return tilde == "" ? "" : mods_prefix(pm) tilde
      }
      return ""
    }
    # alacritty key and mods -> a key name ("super-..." when super is held)
    function origkey(k, mods,   m, base, sup) {
      m = ""; sup = 0
      if (mods ~ /Control/) m = m "c"; if (mods ~ /Alt|Option/) m = m "a"; if (mods ~ /Shift/) m = m "s"; if (mods ~ /Super|Command/) sup = 1
      base = k
      if (k ~ /^Key[0-9]$/) base = substr(k, 4)
      else if (k == "Return" || k == "Enter") base = "enter"; else if (k == "Back") base = "bspace"; else if (k == "Delete") base = "del"
      else if (k == "Space") base = "space"; else if (k == "Tab") base = "tab"; else if (k == "Escape") base = "esc"
      else if (k == "Plus") base = "+"; else if (k == "Minus") base = "-"; else if (k == "Equals") base = "="
      else if (k == "Insert") base = "insert"; else if (k == "PageUp") base = "pgup"; else if (k == "PageDown") base = "pgdn"
      else if (k ~ /^(Left|Right|Up|Down|Home|End)$/) base = tolower(k); else if (k ~ /^F[0-9]+$/) base = "f" substr(k, 2)
      else if (length(k) == 1 && k ~ /[A-Za-z]/) base = tolower(k)
      else if (length(k) > 1 && k !~ /^\\/) return ""
      else if (k ~ /^\\/) { base = cps(k); base = chr(base + 0); if (base == "") return "" }
      # a shifted character typed by its own name (<, ?, @): the shift is in the character
      if (length(base) == 1 && base !~ /[a-z0-9]/ && m ~ /s/) sub(/s/, "", m)
      if (base == "tab" && m == "s") return (sup ? "super-" : "") "btab"
      return (sup ? "super-" : "") mods_prefix(m) base
    }
    BEGIN { for (i = 32; i < 127; i++) ord[sprintf("%c", i)] = i }
    FNR == 1 { flush(); intable = 0; section = "" }
    /^[ \t]*\[\[/ { section = $0; gsub(/[ \t\[\]]/, "", section); if (section == "keyboard.bindings") { flush(); intable = 1 } else { flush(); intable = 0 }; next }
    /^[ \t]*\[/ { flush(); intable = 0; section = $0; gsub(/[ \t\[\]]/, "", section); next }
    function emit(k, mods, ch, act, mode,   ok, tk, st) {
      if (k == "") return
      ok = origkey(k, mods); if (ok == "") return
      if (ch != "") {
        tk = bytes2key(cps(ch))
        if (ok ~ /^super-/ && tk == "") return
        if (tk == "") { printf "%s\talacritty\t%s\ttypes %s\n", ok, (mode != "" ? "passes" : "taken"), "a key sequence"; return }
        if (ok ~ /^super-/) { printf "%s\talacritty\tremap\t%s\n", ok, tk; return }
        printf "%s\talacritty\t%s\t%s\n", ok, (mode != "" ? "passes" : "remap"), (mode != "" ? "sends " tk " (mode " mode ")" : tk)
        return
      }
      if (act == "" || act == "None" || act == "ReceiveChar" || ok ~ /^super-/) return
      printf "%s\talacritty\t%s\t%s\n", ok, (mode != "" ? "passes" : "taken"), act (mode != "" ? " (mode " mode ")" : "")
    }
    function flush() { if (intable) emit(tk_key, tk_mods, tk_chars, tk_action, tk_mode); tk_key = tk_mods = tk_chars = tk_action = tk_mode = "" }
    # [[keyboard.bindings]] tables: one field per line
    intable && /^[ \t]*(key|mods|chars|action|mode)[ \t]*=/ {
      s = $0; sub(/^[ \t]*/, "", s); name = s; sub(/[ \t]*=.*/, "", name)
      v = field(" " s, name)
      if (name == "key") tk_key = v; else if (name == "mods") tk_mods = v; else if (name == "chars") tk_chars = v
      else if (name == "action") tk_action = v; else if (name == "mode") tk_mode = v
      next
    }
    # inline tables in [keyboard] bindings = [ ... ] (or the old top-level key_bindings)
    (section == "keyboard" || section == "") && /\{[^}]*key[ \t]*=/ {
      s = $0; sub(/#[^"\047]*$/, "", s)
      emit(field(s, "key"), field(s, "mods"), field(s, "chars"), field(s, "action"), field(s, "mode"))
    }
    END { flush() }' "${files[@]}"
}
